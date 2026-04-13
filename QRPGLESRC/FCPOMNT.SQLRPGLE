**FREE
// ============================================================
// FCPOMNT - FC Purchase Order Entry
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : FCPO (header) + FCPOD (detail lines) via SQL
// DSPF   : FCPOED
//   PODLSFL/PODLSFC - line subfile + ctl (header display flds)
//   POFTR           - message footer (HPMSG)
//   PONOTS          - notes overlay
//
// RNF6043/7416 root causes and fixes:
//   HPOID  in PODLSFC = CHAR(10) output-only -> wPOID Int(10)
//   HPOST  in PODLSFC = CHAR(2)  output-only -> wPOST Char(2)
//   HPTAMT in PODLSFC = CHAR(14) output-only -> wTAmt Char(14) bridge
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

Dcl-F FCPOED WorkStn SFile(PODLSFL : wRRN);

//  Work vars
Dcl-S wRRN     Packed(4:0)  Inz(0);
Dcl-S wOpt     Char(1)      Inz(*Blanks);
Dcl-S wNew     Ind          Inz(*OFF);
Dcl-S wDtN     Int(10)      Inz(0);
Dcl-S wNextPO  Int(10)      Inz(0);
Dcl-S wPoIdChr Char(10)     Inz(*Blanks);
Dcl-S wAddOk   Ind          Inz(*OFF);
Dcl-S wTmpInt  Int(10)      Inz(0);
Dcl-S wPadNam  Char(58)     Inz(*Blanks);
Dcl-S wTAmt    Char(14)     Inz(*Blanks);
Dcl-S wPOID    Int(10)      Inz(0);    // avoids RNF6043 clash with HPOID
Dcl-S wPOST    Char(2)      Inz('DR'); // avoids RNF6043 clash with HPOST

//  FCPO header host vars
Dcl-S hPOSUID Char(8);
Dcl-S hPOODT  Int(10);
Dcl-S hPORQDT Int(10);
Dcl-S hPOTAMT Packed(15:2);
Dcl-S hPONTS  Char(200);
Dcl-S hPOCDT  Int(10);
Dcl-S hPOUDT  Int(10);
Dcl-S hPOAPBY Char(10);

//  FCPOD line host vars
Dcl-S hPDPOID Int(10);
Dcl-S hPDLIN  Packed(3:0);
Dcl-S hPDPRID Char(8);
Dcl-S hPDQTY  Packed(13:3);
Dcl-S hPDQRC  Packed(13:3);
Dcl-S hPDPRC  Packed(11:2);
Dcl-S hPDAMT  Packed(15:2);
Dcl-S hPDST   Char(1);
Dcl-S hPRNAM  Char(40);

//
// MAINLINE
//
wDtN = %Int(%Char(%Date() : *ISO0));

ExSr SrNextPO;
wPOID   = wNextPO;
wPOST   = 'DR';
hPOODT  = wDtN;
hPORQDT = wDtN;
hPOTAMT = 0;
Clear hPONTS;
hPOCDT  = wDtN;
hPOUDT  = wDtN;
Clear hPOSUID;
Clear hPOAPBY;
wNew    = *ON;

ExSr SrLoadLines;
ExSr SrHdrToScr;

DOW NOT *IN03;
  Write POFTR;
  EXFMT PODLSFC;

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

  ReadC PODLSFL;
  DOW NOT %EOF(FCPOED);
    wOpt = DLOPT;
    IF wOpt = '4' AND wPOST = 'DR';
      ExSr SrDeleteLine;
      ExSr SrCalcTotal;
      ExSr SrSaveHeader;
    ENDIF;
    DLOPT = *Blanks;
    Update PODLSFL;
    ReadC PODLSFL;
  ENDDO;

  ExSr SrLoadLines;
  ExSr SrHdrToScr;
ENDDO;

*INLR = *ON;

//
// SrNextPO
//
BegSr SrNextPO;
  Exec Sql
    Select Coalesce(Max(Integer(POID)), 0) + 1
    Into   :wNextPO
    From   SHOLON1/FCPO;
  IF SQLSTATE <> '00000';
    wNextPO = 1;
  ENDIF;
EndSr;

//
// SrHdrToScr
//
BegSr SrHdrToScr;
  wPoIdChr = %Char(wPOID);
  HPOID    = %Left(%TrimR(wPoIdChr) + '          ' : 10);
  HPOST    = wPOST;
  HPSUID   = %Left(%TrimR(hPOSUID)  + '        '  : 8);
  HPODT    = %Left(%Char(hPOODT)    + '        '  : 8);
  HPRQDT   = %Left(%Char(hPORQDT)   + '        '  : 8);
  wTAmt    = %Left(%Char(hPOTAMT)   + '              ' : 14);
  HPTAMT   = wTAmt;
  Clear HPMSG;
EndSr;

//
// SrScrToHdr
//
BegSr SrScrToHdr;
  hPOSUID = %TrimR(HPSUID);
  Monitor;
    hPOODT = %Int(%TrimR(HPODT));
  On-Error;
    hPOODT = wDtN;
  EndMon;
  Monitor;
    hPORQDT = %Int(%TrimR(HPRQDT));
  On-Error;
    hPORQDT = wDtN;
  EndMon;
  hPOUDT = wDtN;
EndSr;

//
// SrSaveHeader
//
BegSr SrSaveHeader;
  IF wNew;
    Exec Sql
      Insert Into SHOLON1/FCPO
        (POID, POSUID, POST, POODT, PORQDT,
         POTAMT, PONTS, POCDT, POUDT, POAPBY)
      Values
        (Decimal(:wPOID,   8, 0),
         :hPOSUID, :wPOST,
         Decimal(:hPOODT,  8, 0),
         Decimal(:hPORQDT, 8, 0),
         :hPOTAMT, :hPONTS,
         Decimal(:hPOCDT,  8, 0),
         Decimal(:hPOUDT,  8, 0),
         :hPOAPBY);
    IF SQLSTATE = '00000';
      wNew = *OFF;
    ELSE;
      HPMSG = 'Header save error: ' + SQLSTATE;
    ENDIF;
  ELSE;
    Exec Sql
      Update SHOLON1/FCPO
      Set    POSUID = :hPOSUID,
             POST   = :wPOST,
             POODT  = Decimal(:hPOODT,  8, 0),
             PORQDT = Decimal(:hPORQDT, 8, 0),
             POTAMT = :hPOTAMT,
             PONTS  = :hPONTS,
             POUDT  = Decimal(:hPOUDT,  8, 0),
             POAPBY = :hPOAPBY
      Where  POID   = Decimal(:wPOID, 8, 0);
    IF SQLSTATE <> '00000';
      HPMSG = 'Header update error: ' + SQLSTATE;
    ENDIF;
  ENDIF;
EndSr;

//
// SrLoadLines
//
BegSr SrLoadLines;
  wRRN  = 0;
  *IN90 = *ON;
  Write PODLSFC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cLines Cursor For
      Select D.PDLIN, D.PDPRID,
             Coalesce(P.PRNAM, '        '),
             D.PDQTY, D.PDPRC, D.PDAMT
      From   SHOLON1/FCPOD  D
      Left Join SHOLON1/FCPROD P On P.PRID = D.PDPRID
      Where  D.PDPOID = Decimal(:wPOID, 8, 0)
      Order  By D.PDLIN;

  Exec Sql Open cLines;

  Exec Sql
    Fetch Next From cLines
    Into :hPDLIN, :hPDPRID, :hPRNAM, :hPDQTY, :hPDPRC, :hPDAMT;

  DOW SQLSTATE = '00000';
    wRRN  += 1;
    DLOPT  = *Blanks;
    DLLIN  = %Left(%Char(hPDLIN)   + '   '  : 3);
    DLPRID = %Left(%TrimR(hPDPRID) + '        ' : 8);
    wPadNam = %TrimR(hPRNAM);
    DLPNAM  = %SubSt(wPadNam : 1 : 18);
    DLQTY   = %Left(%Char(hPDQTY)  + '          ' : 10);
    DLPRC   = %Left(%Char(hPDPRC)  + '          ' : 10);
    DLAMT   = %Left(%Char(hPDAMT)  + '            ' : 12);
    Write PODLSFL;

    Exec Sql
      Fetch Next From cLines
      Into :hPDLIN, :hPDPRID, :hPRNAM, :hPDQTY, :hPDPRC, :hPDAMT;
  ENDDO;

  Exec Sql Close cLines;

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
  Clear DLPRID;
  Clear DLQTY;
  Clear DLPRC;
  Clear DLAMT;
  HPMSG = 'Enter Product ID, Quantity and Price then Enter.';
  Write POFTR;
  EXFMT PODLSFC;

  hPDPRID = %TrimR(DLPRID);
  IF %TrimR(hPDPRID) = *Blanks;
    HPMSG = 'Product ID is required.';
    RETURN;
  ENDIF;

  Exec Sql
    Select Count(*)
    Into   :wTmpInt
    From   SHOLON1/FCPROD
    Where  PRID = :hPDPRID;
  IF wTmpInt = 0;
    HPMSG = 'Product ' + %TrimR(hPDPRID) + ' not found.';
    RETURN;
  ENDIF;

  Monitor;
    hPDQTY = %Dec(%TrimR(DLQTY) : 13 : 3);
  On-Error;
    HPMSG = 'Quantity must be a valid number.';
    RETURN;
  EndMon;
  IF hPDQTY <= 0;
    HPMSG = 'Quantity must be greater than zero.';
    RETURN;
  ENDIF;

  Monitor;
    hPDPRC = %Dec(%TrimR(DLPRC) : 11 : 2);
  On-Error;
    HPMSG = 'Unit Price must be a valid number.';
    RETURN;
  EndMon;

  hPDAMT = %Dec(hPDQTY * hPDPRC : 15 : 2);
  hPDST  = 'O';

  Exec Sql
    Select Coalesce(Max(Integer(PDLIN)), 0) + 1
    Into   :wTmpInt
    From   SHOLON1/FCPOD
    Where  PDPOID = Decimal(:wPOID, 8, 0);

  hPDLIN  = wTmpInt;
  hPDPOID = wPOID;
  hPDQRC  = 0;

  Exec Sql
    Insert Into SHOLON1/FCPOD
      (PDPOID, PDLIN, PDPRID, PDQTY, PDQRC, PDPRC, PDAMT, PDST)
    Values
      (Decimal(:hPDPOID, 8, 0),
       Decimal(:hPDLIN,  3, 0),
       :hPDPRID, :hPDQTY, :hPDQRC,
       :hPDPRC, :hPDAMT, :hPDST);

  IF SQLSTATE = '00000';
    wAddOk = *ON;
    HPMSG  = 'Line ' + %Char(hPDLIN) + ' added successfully.';
  ELSE;
    HPMSG = 'Line insert error: ' + SQLSTATE;
  ENDIF;
EndSr;

//
// SrDeleteLine
//
BegSr SrDeleteLine;
  Monitor;
    hPDLIN = %Dec(%TrimR(DLLIN) : 3 : 0);
  On-Error;
    RETURN;
  EndMon;
  Exec Sql
    Delete From SHOLON1/FCPOD
    Where  PDPOID = Decimal(:wPOID,  8, 0)
    And    PDLIN  = Decimal(:hPDLIN, 3, 0);
  IF SQLSTATE = '00000';
    HPMSG = 'Line ' + %TrimR(DLLIN) + ' deleted.';
  ELSE;
    HPMSG = 'Delete error: ' + SQLSTATE;
  ENDIF;
EndSr;

//
// SrCalcTotal
//
BegSr SrCalcTotal;
  Exec Sql
    Select Coalesce(Sum(PDAMT), 0)
    Into   :hPOTAMT
    From   SHOLON1/FCPOD
    Where  PDPOID = Decimal(:wPOID, 8, 0);
  IF SQLSTATE <> '00000';
    hPOTAMT = 0;
  ENDIF;
EndSr;

//
// SrNotes
//
BegSr SrNotes;
  NNPOID = %Left(%TrimR(wPoIdChr) + '          ' : 10);
  HPNT1  = %SubSt(hPONTS :   1 : 76);
  HPNT2  = %SubSt(hPONTS :  77 : 76);
  HPNT3  = %SubSt(hPONTS : 153 : 48);
  Clear NNMSG;
  EXFMT PONOTS;
  IF NOT *IN03 AND NOT *IN12;
    hPONTS = HPNT1 + HPNT2 + HPNT3;
    hPOUDT = wDtN;
  ENDIF;
EndSr;
