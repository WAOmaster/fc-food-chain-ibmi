**FREE
// ============================================================
// FCMENU - FC Food Chain Workflow Main Menu
// Type  : RPGLE  (compile: CRTBNDRPG)
// DSPF  : FCDSHD  (MAINMNU format, OPTION CHAR(1))
//
// Option Map:
//   1 = Supplier Maintenance      -> FCSUPLR
//   2 = Customer Maintenance      -> FCCUSMNT
//   3 = Product Maintenance       -> FCPRODMNT
//   4 = Purchase Order Entry      -> FCPOMNT
//   5 = Sales Order Entry         -> FCSOMNT
//   6 = Stock Inquiry/Adjustment  -> FCSTKIQ
//   7 = Run Auto PO Batch         -> FCBATCH
//   X = Exit
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*New)
        Option(*SrcStmt : *NoDebugIO);

Dcl-F FCDSHD WorkStn;

//  Program prototypes: each Dcl-PR/End-PR on separate lines
Dcl-PR pSuplr ExtPgm('FCSUPLR');
End-PR;

Dcl-PR pCustmnt ExtPgm('FCCUSMNT');
End-PR;

Dcl-PR pProdmnt ExtPgm('FCPRODMNT');
End-PR;

Dcl-PR pPomnt ExtPgm('FCPOMNT');
End-PR;

Dcl-PR pSomnt ExtPgm('FCSOMNT');
End-PR;

Dcl-PR pStkiq ExtPgm('FCSTKIQ');
End-PR;

Dcl-PR pBatch ExtPgm('FCBATCH');
End-PR;

//
// MAINLINE
//
DOW NOT *IN03;
  EXFMT MAINMNU;

  IF *IN03;
    LEAVE;
  ENDIF;

  SELECT;
    WHEN OPTION = '1';
      pSuplr();
    WHEN OPTION = '2';
      pCustmnt();
    WHEN OPTION = '3';
      pProdmnt();
    WHEN OPTION = '4';
      pPomnt();
    WHEN OPTION = '5';
      pSomnt();
    WHEN OPTION = '6';
      pStkiq();
    WHEN OPTION = '7';
      pBatch();
    WHEN OPTION = 'X' OR OPTION = 'x';
      LEAVE;
  ENDSL;

  OPTION = *Blanks;
ENDDO;

*INLR = *ON;
