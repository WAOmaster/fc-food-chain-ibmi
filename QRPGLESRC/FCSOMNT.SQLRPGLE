**FREE
// ============================================================
// FCSOMNT - FC Sales Order Entry
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : FCSO (header) + FCSOD (detail lines) via SQL
// DSPF   : FCSOED
//   SODLSFL/SODLSFC - line subfile + control (header fields)
//   SOFTR           - message footer (HSMSG)
//   SODET           - header detail / notes overlay
//
// RNF6043 prevention:
//   HSOID  CHAR(10) output-only -> wSOID  Int(10)
//   HSOST  CHAR(2)  output-only -> wSOST  Char(2)
//   HSTAMT CHAR(14) output-only -> wTAmt  Char(14) bridge
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

Dcl-F FCSOED WorkStn SFile(SODLSFL : wRRN);

//  Work vars
Dcl-S wRRN     Packed(4:0)  Inz(0);
Dcl-S wOpt     Char(1)      Inz(*Blanks);
Dcl-S wNew     Ind          Inz(*OFF);
Dcl-S wDtN     Int(10)      Inz(0);
Dcl-S wNextSO  Int(10)      Inz(0);
Dcl-S wSoIdChr Char(10)     Inz(*Blanks);
Dcl-S wAddOk   Ind          Inz(*OFF);
Dcl-S wTmpInt  Int(10)      Inz(0);
Dcl-S wPadNam  Char(58)     Inz(*Blanks);
Dcl-S wTAmt    Char(14)     Inz(*Blanks);
Dcl-S wSOID    Int(10)      Inz(0);
Dcl-S wSOST    Char(2)      Inz('DR');

//  FCSO header host vars
Dcl-S hSOCUID Char(8);
Dcl-S hSOODT  Int(10);
Dcl-S hSORVDT Int(10);
Dcl-S hSOTAMT Packed(15:2);
Dcl-S hSONTS  Char(200);
Dcl-S hSOCDT  Int(10);
Dcl-S hSOUDT  Int(10);
Dcl-S hSOCFBY Char(10);

//  FCSOD line host vars
Dcl-S hSDSO   Int(10);
Dcl-S hSDLIN  Packed(3:0);
Dcl-S hSDPRID Char(8);
Dcl-S hSDQTY  Packed(13:3);
Dcl-S hSDQSH  Packed(13:3);
Dcl-S hSDPRC  Packed(11:2);
Dcl-S hSDAMT  Packed(15:2);
Dcl-S hSDWID  Char(5);
Dcl-S hSDST   Char(1);
Dcl-S hPRNAM  Char(40);

//
// MAINLINE
//
wDtN = %Int(%Char(%Date() : *ISO0));

ExSr SrNextSO;
wSOID    = wNextSO;
wSOST    = 'DR';
hSOODT   = wDtN;
hSORVDT  = wDtN;
hSOTAMT  = 0;
Clear hSONTS;
hSOCDT   = wDtN;
hSOUDT   = wDtN;
Clear hSOCUID;
Clear hSOCFBY;
wNew     = *ON;

ExSr SrLoadLines;
ExSr SrHdrToScr;

DOW NOT *IN03;
  Write SOFTR;
  EXFMT SODLSFC;

  IF *IN03 OR *IN12;
    LEAVE;
  ENDIF;

  IF *IN06;
    ExSr SrAddLine;
    IF wAddOk;
      ExSr SrCalcTotal;
      ExSr SrSaveHeader;
      ExSr SrLoadLines;
    ENDIF;
    ExSr SrHdrToScr;
    ITER;
  ENDIF;

  ExSr SrScrToHdr;
  ExSr SrSaveHeader;

  ReadC SODLSFL;
  DOW NOT %EOF(FCSOED);
    wOpt = SLOPT;
    IF wOpt = '4' AND wSOST = 'DR';
      ExSr SrDeleteLine;
      ExSr SrCalcTotal;
      ExSr SrSaveHeader;
    ENDIF;
    SLOPT = *Blanks;
    Update SODLSFL;
    ReadC SODLSFL;
  ENDDO;

  ExSr SrLoadLines;
  ExSr SrHdrToScr;
ENDDO;

*INLR = *ON;

//
// SrNextSO
//
BegSr SrNextSO;
  Exec Sql
    Select Coalesce(Max(Integer(SOID)), 0) + 1
    Into   :wNextSO
    From   SHOLON1/FCSO;
  IF SQLSTATE <> '00000';
    wNextSO = 1;
  ENDIF;
EndSr;

//
// SrHdrToScr
//
BegSr SrHdrToScr;
  wSoIdChr = %Char(wSOID);
  HSOID    = %Left(%TrimR(wSoIdChr) + '          ' : 10);
  HSOST    = wSOST;
  HSCUID   = %Left(%TrimR(hSOCUID)  + '        '  : 8);
  HSODT    = %Left(%Char(hSOODT)    + '        '  : 8);
  HSRVDT   = %Left(%Char(hSORVDT)   + '        '  : 8);
  wTAmt    = %Left(%Char(hSOTAMT)   + '              ' : 14);
  HSTAMT   = wTAmt;
  Clear HSMSG;
EndSr;

//
// SrScrToHdr
//
BegSr SrScrToHdr;
  hSOCUID = %TrimR(HSCUID);
  Monitor;
    hSOODT = %Int(%TrimR(HSODT));
  On-Error;
    hSOODT = wDtN;
  EndMon;
  Monitor;
    hSORVDT = %Int(%TrimR(HSRVDT));
  On-Error;
    hSORVDT = wDtN;
  EndMon;
  hSOUDT = wDtN;
EndSr;

//
// SrSaveHeader
//
BegSr SrSaveHeader;
  IF wNew;
    Exec Sql
      Insert Into SHOLON1/FCSO
        (SOID, SOCUID, SOST, SOODT, SORVDT,
         SOTAMT, SONTS, SOCDT, SOUDT, SOCFBY)
      Values
        (Decimal(:wSOID,   8, 0),
         :hSOCUID, :wSOST,
         Decimal(:hSOODT,  8, 0),
         Decimal(:hSORVDT, 8, 0),
         :hSOTAMT, :hSONTS,
         Decimal(:hSOCDT,  8, 0),
         Decimal(:hSOUDT,  8, 0),
         :hSOCFBY);
    IF SQLSTATE = '00000';
      wNew = *OFF;
    ELSE;
      HSMSG = 'Header save error: ' + SQLSTATE;
    ENDIF;
  ELSE;
    Exec Sql
      Update SHOLON1/FCSO
      Set    SOCUID = :hSOCUID,
             SOST   = :wSOST,
             SOODT  = Decimal(:hSOODT,  8, 0),
             SORVDT = Decimal(:hSORVDT, 8, 0),
             SOTAMT = :hSOTAMT,
             SONTS  = :hSONTS,
             SOUDT  = Decimal(:hSOUDT,  8, 0),
             SOCFBY = :hSOCFBY
      Where  SOID   = Decimal(:wSOID, 8, 0);
    IF SQLSTATE <> '00000';
      HSMSG = 'Header update error: ' + SQLSTATE;
    ENDIF;
  ENDIF;
EndSr;

//
// SrLoadLines
//
BegSr SrLoadLines;
  wRRN  = 0;
  *IN90 = *ON;
  Write SODLSFC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cSOLines Cursor For
      Select D.SDLIN, D.SDPRID,
             Coalesce(P.PRNAM, '        '),
             D.SDQTY, D.SDPRC, D.SDAMT
      From   SHOLON1/FCSOD   D
      Left Join SHOLON1/FCPROD P On P.PRID = D.SDPRID
      Where  D.SDSO = Decimal(:wSOID, 8, 0)
      Order  By D.SDLIN;

  Exec Sql Open cSOLines;

  Exec Sql
    Fetch Next From cSOLines
    Into :hSDLIN, :hSDPRID, :hPRNAM, :hSDQTY, :hSDPRC, :hSDAMT;

  DOW SQLSTATE = '00000';
    wRRN  += 1;
    SLOPT  = *Blanks;
    SLLIN  = %Left(%Char(hSDLIN)   + '   '  : 3);
    SLPRID = %Left(%TrimR(hSDPRID) + '        ' : 8);
    wPadNam = %TrimR(hPRNAM);
    SLPNAM  = %SubSt(wPadNam : 1 : 18);
    SLQTY   = %Left(%Char(hSDQTY)  + '          ' : 10);
    SLPRC   = %Left(%Char(hSDPRC)  + '          ' : 10);
    SLAMT   = %Left(%Char(hSDAMT)  + '            ' : 12);
    Write SODLSFL;

    Exec Sql
      Fetch Next From cSOLines
      Into :hSDLIN, :hSDPRID, :hPRNAM, :hSDQTY, :hSDPRC, :hSDAMT;
  ENDDO;

  Exec Sql Close cSOLines;

  IF wRRN > 0;
    *IN91 = *ON;
    *IN89 = (wRRN >= 10);
  ENDIF;
EndSr;

//
// SrAddLine
//
BegSr SrAddLine;
  wAddOk = *OFF;
  Clear SLPRID;
  Clear SLQTY;
  Clear SLPRC;
  Clear SLAMT;
  HSMSG = 'Enter Product ID, Qty and Price then Enter.';
  Write SOFTR;
  EXFMT SODLSFC;

  hSDPRID = %TrimR(SLPRID);
  IF %TrimR(hSDPRID) = *Blanks;
    HSMSG = 'Product ID is required.';
    RETURN;
  ENDIF;

  Exec Sql
    Select Count(*)
    Into   :wTmpInt
    From   SHOLON1/FCPROD
    Where  PRID = :hSDPRID;
  IF wTmpInt = 0;
    HSMSG = 'Product ' + %TrimR(hSDPRID) + ' not found.';
    RETURN;
  ENDIF;

  Monitor;
    hSDQTY = %Dec(%TrimR(SLQTY) : 13 : 3);
  On-Error;
    HSMSG = 'Quantity must be a valid number.';
    RETURN;
  EndMon;
  IF hSDQTY <= 0;
    HSMSG = 'Quantity must be greater than zero.';
    RETURN;
  ENDIF;

  Monitor;
    hSDPRC = %Dec(%TrimR(SLPRC) : 11 : 2);
  On-Error;
    HSMSG = 'Unit Price must be a valid number.';
    RETURN;
  EndMon;

  hSDAMT = %Dec(hSDQTY * hSDPRC : 15 : 2);
  hSDST  = 'O';
  hSDWID = *Blanks;
  hSDQSH = 0;

  Exec Sql
    Select Coalesce(Max(Integer(SDLIN)), 0) + 1
    Into   :wTmpInt
    From   SHOLON1/FCSOD
    Where  SDSO = Decimal(:wSOID, 8, 0);

  hSDLIN = wTmpInt;
  hSDSO  = wSOID;

  Exec Sql
    Insert Into SHOLON1/FCSOD
      (SDSO, SDLIN, SDPRID, SDQTY, SDQSH, SDPRC, SDAMT, SDWID, SDST)
    Values
      (Decimal(:hSDSO,   8, 0),
       Decimal(:hSDLIN,  3, 0),
       :hSDPRID, :hSDQTY, :hSDQSH,
       :hSDPRC, :hSDAMT, :hSDWID, :hSDST);

  IF SQLSTATE = '00000';
    wAddOk = *ON;
    HSMSG  = 'Line ' + %Char(hSDLIN) + ' added successfully.';
  ELSE;
    HSMSG = 'Line insert error: ' + SQLSTATE;
  ENDIF;
EndSr;

//
// SrDeleteLine
//
BegSr SrDeleteLine;
  Monitor;
    hSDLIN = %Dec(%TrimR(SLLIN) : 3 : 0);
  On-Error;
    RETURN;
  EndMon;
  Exec Sql
    Delete From SHOLON1/FCSOD
    Where  SDSO  = Decimal(:wSOID,  8, 0)
    And    SDLIN = Decimal(:hSDLIN, 3, 0);
  IF SQLSTATE = '00000';
    HSMSG = 'Line ' + %TrimR(SLLIN) + ' deleted.';
  ELSE;
    HSMSG = 'Delete error: ' + SQLSTATE;
  ENDIF;
EndSr;

//
// SrCalcTotal
//
BegSr SrCalcTotal;
  Exec Sql
    Select Coalesce(Sum(SDAMT), 0)
    Into   :hSOTAMT
    From   SHOLON1/FCSOD
    Where  SDSO = Decimal(:wSOID, 8, 0);
  IF SQLSTATE <> '00000';
    hSOTAMT = 0;
  ENDIF;
EndSr;

//
// SrNotes
//
BegSr SrNotes;
  DSSOID = %Left(%TrimR(wSoIdChr) + '          ' : 10);
  DSCUID = %Left(%TrimR(hSOCUID)  + '        '  : 8);
  DSODT  = %Left(%Char(hSOODT)    + '        '  : 8);
  DSRVDT = %Left(%Char(hSORVDT)   + '        '  : 8);
  DSNTS1 = %SubSt(hSONTS :   1 : 76);
  DSNTS2 = %SubSt(hSONTS :  77 : 62);
  DSSOST = wSOST;
  Clear DSMSG;
  EXFMT SODET;
  IF NOT *IN03 AND NOT *IN12;
    hSONTS  = DSNTS1 + DSNTS2;
    hSOCUID = %TrimR(DSCUID);
    Monitor;
      hSOODT = %Int(%TrimR(DSODT));
    On-Error;
      hSOODT = wDtN;
    EndMon;
    Monitor;
      hSORVDT = %Int(%TrimR(DSRVDT));
    On-Error;
      hSORVDT = wDtN;
    EndMon;
    hSOUDT = wDtN;
  ENDIF;
EndSr;
