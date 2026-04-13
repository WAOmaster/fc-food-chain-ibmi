**FREE
// ============================================================
// FCPRODMNT - FC Product Maintenance
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : All CRUD via embedded SQL
// DSPF   : FCPRDD (subfile PRDSFL/PRDSFLC + detail PRDDET)
// Notes  : PRCST/PRPRC PACKED(11,2) and PRWT PACKED(9,3)
//          carried as Packed host vars (SQL accepts these).
//          PRCDT/PRUDT PACKED(8,0) carried as Int(10) with
//          Decimal(:h,8,0) scalar on INSERT/UPDATE.
//          All numeric screen fields are CHAR - parsed with
//          MONITOR/%Dec before SQL DML.
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

//  Display File
Dcl-F FCPRDD WorkStn SFile(PRDSFL : wRRN);

//  Work variables
Dcl-S wRRN    Packed(4:0)  Inz(0);
Dcl-S wOpt    Char(1)      Inz(*Blanks);
Dcl-S wNew    Ind          Inz(*OFF);
Dcl-S wDtN    Int(10)      Inz(0);
Dcl-S wSqlSt  Char(5)      Inz('00000');

//  SQL host variables
Dcl-S hPRID   Char(8);
Dcl-S hPRNAM  Char(40);
Dcl-S hPRCAT  Char(15);
Dcl-S hPRUOM  Char(5);
Dcl-S hPRCST  Packed(11:2);
Dcl-S hPRPRC  Packed(11:2);
Dcl-S hPRWT   Packed(9:3);
Dcl-S hPRDSC  Char(100);
Dcl-S hPRST   Char(1);
Dcl-S hPRCDT  Int(10);
Dcl-S hPRUDT  Int(10);

//
// MAINLINE
//
ExSr SrLoad;

DOW NOT *IN03;
  EXFMT PRDSFLC;

  IF *IN03 OR *IN12;
    LEAVE;
  ENDIF;

  IF *IN06;
    Clear DPRID;
    Clear DPNAM;
    Clear DPCAT;
    Clear DPUOM;
    DPCST = '0.00';
    DPPRC = '0.00';
    DPWT  = '0.000';
    Clear DPDSC;
    DPST  = 'A';
    Clear DPMSG;
    wNew  = *ON;
    ExSr SrDetail;
    ExSr SrLoad;
    ITER;
  ENDIF;

  ReadC PRDSFL;
  DOW NOT %EOF(FCPRDD);
    wOpt = POPT;

    SELECT;
      WHEN wOpt = '2';
        hPRID = SPRID;
        ExSr SrFetch;
        IF wSqlSt = '00000';
          DPRID = %TrimR(hPRID);
          DPNAM = %TrimR(hPRNAM);
          DPCAT = %TrimR(hPRCAT);
          DPUOM = %TrimR(hPRUOM);
          DPCST = %Char(hPRCST);
          DPPRC = %Char(hPRPRC);
          DPWT  = %Char(hPRWT);
          DPDSC = %TrimR(hPRDSC);
          DPST  = hPRST;
          Clear DPMSG;
          wNew  = *OFF;
          ExSr SrDetail;
        ENDIF;

      WHEN wOpt = '4';
        hPRID = SPRID;
        ExSr SrDelete;
    ENDSL;

    POPT = *Blanks;
    Update PRDSFL;
    ReadC PRDSFL;
  ENDDO;

  ExSr SrLoad;
ENDDO;

*INLR = *ON;

//
// SrLoad
//
BegSr SrLoad;
  wRRN  = 0;
  *IN90 = *ON;
  Write PRDSFLC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cPrdList Cursor For
      Select PRID, PRNAM, PRCAT, PRPRC, PRST
      From   SHOLON1/FCPROD
      Order  By PRCAT, PRID;

  Exec Sql Open cPrdList;

  Exec Sql
    Fetch Next From cPrdList
    Into :hPRID, :hPRNAM, :hPRCAT, :hPRPRC, :hPRST;

  DOW SQLSTATE = '00000';
    wRRN += 1;
    POPT  = *Blanks;
    SPRID = %TrimR(hPRID);
    SPNAM = %TrimR(hPRNAM);
    SPCAT = %TrimR(hPRCAT);
    SPPRC = %Char(hPRPRC);
    SPST  = hPRST;
    Write PRDSFL;

    Exec Sql
      Fetch Next From cPrdList
      Into :hPRID, :hPRNAM, :hPRCAT, :hPRPRC, :hPRST;
  ENDDO;

  Exec Sql Close cPrdList;

  IF wRRN > 0;
    *IN91 = *ON;
    *IN89 = (wRRN >= 13);
  ENDIF;
EndSr;

//
// SrFetch
//
BegSr SrFetch;
  Exec Sql
    Select PRID, PRNAM, PRCAT, PRUOM, PRCST, PRPRC, PRWT,
           PRDSC, PRST,
           Integer(PRCDT), Integer(PRUDT)
    Into   :hPRID,  :hPRNAM, :hPRCAT, :hPRUOM,
           :hPRCST, :hPRPRC, :hPRWT,
           :hPRDSC, :hPRST,
           :hPRCDT, :hPRUDT
    From   SHOLON1/FCPROD
    Where  PRID = :hPRID;
  wSqlSt = SQLSTATE;
EndSr;

//
// SrDetail
//
BegSr SrDetail;
  EXFMT PRDDET;

  DOW NOT *IN03 AND NOT *IN12;
    Clear DPMSG;

    IF %TrimR(DPRID) = *Blanks;
      DPMSG = 'Product ID is required.';
      EXFMT PRDDET;
      ITER;
    ENDIF;

    Monitor;
      hPRCST = %Dec(%TrimR(DPCST) : 11 : 2);
    On-Error;
      DPMSG = 'Unit Cost must be a valid number (e.g. 150.00).';
      EXFMT PRDDET;
      ITER;
    EndMon;

    Monitor;
      hPRPRC = %Dec(%TrimR(DPPRC) : 11 : 2);
    On-Error;
      DPMSG = 'Selling Price must be a valid number (e.g. 200.00).';
      EXFMT PRDDET;
      ITER;
    EndMon;

    Monitor;
      hPRWT = %Dec(%TrimR(DPWT) : 9 : 3);
    On-Error;
      DPMSG = 'Weight must be a valid number (e.g. 1.500).';
      EXFMT PRDDET;
      ITER;
    EndMon;

    IF hPRPRC < hPRCST;
      DPMSG = 'Selling Price cannot be less than Unit Cost.';
      EXFMT PRDDET;
      ITER;
    ENDIF;

    wDtN = %Int(%Char(%Date() : *ISO0));

    hPRID  = %TrimR(DPRID);
    hPRNAM = DPNAM;
    hPRCAT = DPCAT;
    hPRUOM = DPUOM;
    hPRDSC = DPDSC;
    hPRST  = DPST;

    IF wNew;
      hPRCDT = wDtN;
      hPRUDT = wDtN;

      Exec Sql
        Insert Into SHOLON1/FCPROD
          (PRID, PRNAM, PRCAT, PRUOM, PRCST, PRPRC, PRWT,
           PRDSC, PRST, PRCDT, PRUDT)
        Values
          (:hPRID, :hPRNAM, :hPRCAT, :hPRUOM,
           :hPRCST, :hPRPRC, :hPRWT,
           :hPRDSC, :hPRST,
           Decimal(:hPRCDT, 8, 0),
           Decimal(:hPRUDT, 8, 0));

      SELECT;
        WHEN SQLSTATE = '00000';
          DPMSG = 'Product added successfully.';
          LEAVE;
        WHEN SQLSTATE = '23000';
          DPMSG = 'Product ID already exists.';
          EXFMT PRDDET;
          ITER;
        OTHER;
          DPMSG = 'Insert error: ' + SQLSTATE;
          EXFMT PRDDET;
          ITER;
      ENDSL;

    ELSE;
      hPRUDT = wDtN;

      Exec Sql
        Update SHOLON1/FCPROD
        Set    PRNAM = :hPRNAM,
               PRCAT = :hPRCAT,
               PRUOM = :hPRUOM,
               PRCST = :hPRCST,
               PRPRC = :hPRPRC,
               PRWT  = :hPRWT,
               PRDSC = :hPRDSC,
               PRST  = :hPRST,
               PRUDT = Decimal(:hPRUDT, 8, 0)
        Where  PRID  = :hPRID;

      IF SQLSTATE = '00000';
        DPMSG = 'Product updated successfully.';
        LEAVE;
      ELSE;
        DPMSG = 'Update error: ' + SQLSTATE;
        EXFMT PRDDET;
        ITER;
      ENDIF;

    ENDIF;

  ENDDO;
EndSr;

//
// SrDelete
//
BegSr SrDelete;
  Exec Sql
    Delete From SHOLON1/FCPROD
    Where  PRID = :hPRID;
EndSr;
