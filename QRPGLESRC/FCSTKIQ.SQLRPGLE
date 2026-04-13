**FREE
// ============================================================
// FCSTKIQ - FC Stock Inquiry + Adjustment
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : FCSTOCK + FCPROD + FCWHS via SQL
// DSPF   : FCSTKD
//   STKSFL/STKSFLC - stock subfile + control
//   STKHDR         - filter bar (product, warehouse, low-stock)
//   STKFTR         - message footer
//   STKADJ         - stock adjustment overlay
//
// Indicators in STKSFLC: IN03/IN05(Refresh)/IN12/IN89/IN90/IN91
//
// TYPE MAP:
//   FCSTOCK: SKQOH/SKQRS/SKMIN/SKMAX PACKED(13,3) -> Packed(13:3)
//            SKUDT PACKED(8,0)  -> Int(10) + Decimal(:h,8,0)
//            SKUTM PACKED(6,0)  -> Int(10) + Decimal(:h,6,0)
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

Dcl-F FCSTKD WorkStn SFile(STKSFL : wRRN);

//  Work vars
Dcl-S wRRN     Packed(4:0)  Inz(0);
Dcl-S wOpt     Char(1)      Inz(*Blanks);
Dcl-S wDtN     Int(10)      Inz(0);
Dcl-S wTmN     Int(10)      Inz(0);
Dcl-S wTmpInt  Int(10)      Inz(0);
Dcl-S wPadNam  Char(40)     Inz(*Blanks);
Dcl-S wPadWNm  Char(30)     Inz(*Blanks);

//  FCSTOCK host vars
Dcl-S hSKPID  Char(8);
Dcl-S hSKWID  Char(5);
Dcl-S hSKQOH  Packed(13:3);
Dcl-S hSKQRS  Packed(13:3);
Dcl-S hSKMIN  Packed(13:3);
Dcl-S hSKMAX  Packed(13:3);
Dcl-S hSKUDT  Int(10);
Dcl-S hSKUTM  Int(10);

//  Cursor fetch vars
Dcl-S hPRNAM  Char(40);
Dcl-S hWHNAM  Char(30);

//  Adjustment work vars
Dcl-S wAdjQty  Packed(13:3);
Dcl-S wNewQOH  Packed(13:3);

//
// MAINLINE
//
wDtN = %Int(%Char(%Date() : *ISO0));

ExSr SrLoadStock;

DOW NOT *IN03;
  Write STKFTR;
  EXFMT STKSFLC;

  IF *IN03 OR *IN12;
    LEAVE;
  ENDIF;

  IF *IN05;
    ExSr SrLoadStock;
    ITER;
  ENDIF;

  ReadC STKSFL;
  DOW NOT %EOF(FCSTKD);
    ReadC STKSFL;
  ENDDO;

  ExSr SrLoadStock;
ENDDO;

*INLR = *ON;

//
// SrLoadStock
//
BegSr SrLoadStock;
  wRRN  = 0;
  *IN90 = *ON;
  Write STKSFLC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cStock Cursor For
      Select S.SKPID,
             Coalesce(P.PRNAM, '        '),
             S.SKWID,
             Coalesce(W.WHNAM, '     '),
             S.SKQOH, S.SKMIN
      From   SHOLON1/FCSTOCK S
      Left Join SHOLON1/FCPROD  P On P.PRID = S.SKPID
      Left Join SHOLON1/FCWHS   W On W.WHID = S.SKWID
      Where  (S.SKPID = :SFPRID Or :SFPRID = '        ')
      And    (S.SKWID = :SFWID  Or :SFWID  = '     ')
      And    (S.SKQOH <= S.SKMIN Or :SFLOW <> 'Y')
      Order  By S.SKPID, S.SKWID;

  Exec Sql Open cStock;

  Exec Sql
    Fetch Next From cStock
    Into :hSKPID, :hPRNAM, :hSKWID, :hWHNAM, :hSKQOH, :hSKMIN;

  DOW SQLSTATE = '00000';
    wRRN  += 1;
    TKPRID = %Left(%TrimR(hSKPID) + '        ' : 8);
    wPadNam = %TrimR(hPRNAM);
    TKPNAM  = %SubSt(wPadNam : 1 : 20);
    TKWID  = %Left(%TrimR(hSKWID) + '     ' : 5);
    wPadWNm = %TrimR(hWHNAM);
    TKWNAM  = %SubSt(wPadWNm : 1 : 15);
    TKQOH  = %Left(%Char(hSKQOH) + '            ' : 12);
    TKMIN  = %Left(%Char(hSKMIN) + '          '  : 10);
    Write STKSFL;

    Exec Sql
      Fetch Next From cStock
      Into :hSKPID, :hPRNAM, :hSKWID, :hWHNAM, :hSKQOH, :hSKMIN;
  ENDDO;

  Exec Sql Close cStock;

  IF wRRN > 0;
    *IN91 = *ON;
    *IN89 = (wRRN >= 13);
  ENDIF;

  IF wRRN = 0;
    STMSG = 'No stock records found matching filter criteria.';
  ELSE;
    STMSG = %Char(wRRN) + ' record(s) displayed.';
  ENDIF;
EndSr;

//
// SrAdjust
//
BegSr SrAdjust;
  Exec Sql
    Select Integer(SKUDT), Integer(SKUTM), SKQOH
    Into   :hSKUDT, :hSKUTM, :hSKQOH
    From   SHOLON1/FCSTOCK
    Where  SKPID = :hSKPID
    And    SKWID = :hSKWID;

  IF SQLSTATE <> '00000';
    STMSG = 'Stock record not found.';
    RETURN;
  ENDIF;

  ADAPRID = %Left(%TrimR(hSKPID) + '        ' : 8);
  ADAWID  = %Left(%TrimR(hSKWID) + '     ' : 5);
  ADAQOH  = %Left(%Char(hSKQOH) + '            ' : 12);
  Clear ADAADJ;
  Clear ADAREAS;
  Clear ADAMSG;

  EXFMT STKADJ;

  IF *IN03 OR *IN12;
    RETURN;
  ENDIF;

  Monitor;
    wAdjQty = %Dec(%TrimR(ADAADJ) : 13 : 3);
  On-Error;
    ADAMSG = 'Adjustment must be a valid number (e.g. 10.000 or -5.000).';
    EXFMT STKADJ;
    RETURN;
  EndMon;

  wNewQOH = hSKQOH + wAdjQty;
  IF wNewQOH < 0;
    ADAMSG = 'Adjustment would result in negative stock. Not allowed.';
    EXFMT STKADJ;
    RETURN;
  ENDIF;

  wDtN = %Int(%Char(%Date() : *ISO0));
  wTmN = %Int(%Char(%Time() : *HMS0));

  Exec Sql
    Update SHOLON1/FCSTOCK
    Set    SKQOH = :wNewQOH,
           SKUDT = Decimal(:wDtN, 8, 0),
           SKUTM = Decimal(:wTmN, 6, 0)
    Where  SKPID = :hSKPID
    And    SKWID = :hSKWID;

  IF SQLSTATE = '00000';
    STMSG = 'Stock adjusted: ' + %TrimR(hSKPID) +
            '/' + %TrimR(hSKWID) +
            ' new QOH=' + %Char(wNewQOH);
  ELSE;
    STMSG = 'Adjustment error: ' + SQLSTATE;
  ENDIF;
EndSr;
