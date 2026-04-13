**FREE
// ============================================================
// FCCUSMNT - FC Customer Maintenance
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : All CRUD via embedded SQL
// DSPF   : FCCUSD (subfile CUSSFL/CUSSFLC + detail CUSDET)
// Notes  : CUCRD is PACKED(15,2) - carried as Packed(15:2)
//          host var; stored via Decimal(:h,15,2) scalar.
//          CUCDT/CUUDT are PACKED(8,0) - carried as Int(10);
//          stored via Decimal(:h,8,0) scalar.
//          DCCRD on screen is CHAR(18) - parsed with %Dec.
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

//  Display File
Dcl-F FCCUSD WorkStn SFile(CUSSFL : wRRN);

//  Work variables
Dcl-S wRRN    Packed(4:0)  Inz(0);
Dcl-S wOpt    Char(1)      Inz(*Blanks);
Dcl-S wNew    Ind          Inz(*OFF);
Dcl-S wDtN    Int(10)      Inz(0);     // Today YYYYMMDD as integer
Dcl-S wSqlSt  Char(5)      Inz('00000');
Dcl-S wCrdChr Char(18)     Inz(*Blanks); // Credit limit as char for edit

//  SQL host variables
Dcl-S hCUID   Char(8);
Dcl-S hCUNAM  Char(40);
Dcl-S hCUCNT  Char(30);
Dcl-S hCUPH   Char(15);
Dcl-S hCUEM   Char(50);
Dcl-S hCUADR  Char(60);
Dcl-S hCUCRD  Packed(15:2); // Credit limit PACKED(15,2) - native type OK for SELECT
Dcl-S hCUST   Char(1);
Dcl-S hCUCDT  Int(10);      // PACKED(8,0) col as INT to avoid SQL0312
Dcl-S hCUUDT  Int(10);      // PACKED(8,0) col as INT to avoid SQL0312

//
// MAINLINE
//
ExSr SrLoad;

DOW NOT *IN03;
  EXFMT CUSSFLC;

  IF *IN03 OR *IN12;
    LEAVE;
  ENDIF;

  // F6 = Add new customer
  IF *IN06;
    Clear DCUID;
    Clear DCNAM;
    Clear DCCNT;
    Clear DCPH;
    Clear DCEM;
    Clear DCADR;
    DCCRD = '0.00';
    DCST  = 'A';
    Clear DCMSG;
    wNew  = *ON;
    ExSr SrDetail;
    ExSr SrLoad;
    ITER;
  ENDIF;

  // Process subfile options (2=Edit, 4=Delete)
  ReadC CUSSFL;
  DOW NOT %EOF(FCCUSD);
    wOpt = COPT;

    SELECT;
      WHEN wOpt = '2';         // Edit
        hCUID = SCUID;
        ExSr SrFetch;
        IF wSqlSt = '00000';
          DCUID = %TrimR(hCUID);
          DCNAM = %TrimR(hCUNAM);
          DCCNT = %TrimR(hCUCNT);
          DCPH  = %TrimR(hCUPH);
          DCEM  = %TrimR(hCUEM);
          DCADR = %TrimR(hCUADR);
          DCCRD = %Char(hCUCRD);
          DCST  = hCUST;
          Clear DCMSG;
          wNew  = *OFF;
          ExSr SrDetail;
        ENDIF;

      WHEN wOpt = '4';         // Delete
        hCUID = SCUID;
        ExSr SrDelete;
    ENDSL;

    COPT = *Blanks;
    Update CUSSFL;
    ReadC CUSSFL;
  ENDDO;

  ExSr SrLoad;
ENDDO;

*INLR = *ON;

//
// SrLoad  -  Populate subfile via SQL cursor
//
BegSr SrLoad;
  wRRN  = 0;
  *IN90 = *ON;     // SFLDSPCTL without SFLDSP = clear subfile
  Write CUSSFLC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cCusList Cursor For
      Select CUID, CUNAM, CUPH, CUST
      From   SHOLON1/FCCUST
      Order  By CUID;

  Exec Sql Open cCusList;

  Exec Sql
    Fetch Next From cCusList
    Into :hCUID, :hCUNAM, :hCUPH, :hCUST;

  DOW SQLSTATE = '00000';
    wRRN += 1;
    COPT  = *Blanks;
    SCUID = %TrimR(hCUID);
    SCNAM = %TrimR(hCUNAM);
    SCPH  = %TrimR(hCUPH);
    SCST  = hCUST;
    Write CUSSFL;

    Exec Sql
      Fetch Next From cCusList
      Into :hCUID, :hCUNAM, :hCUPH, :hCUST;
  ENDDO;

  Exec Sql Close cCusList;

  IF wRRN > 0;
    *IN91 = *ON;                    // SFLDSP
    *IN89 = (wRRN >= 13);           // SFLEND *MORE
  ENDIF;
EndSr;

//
// SrFetch  -  SELECT single customer row into host vars
//
BegSr SrFetch;
  Exec Sql
    Select CUID, CUNAM, CUCNT, CUPH, CUEM, CUADR, CUCRD, CUST,
           Integer(CUCDT), Integer(CUUDT)
    Into   :hCUID,  :hCUNAM, :hCUCNT, :hCUPH, :hCUEM,
           :hCUADR, :hCUCRD, :hCUST,  :hCUCDT, :hCUUDT
    From   SHOLON1/FCCUST
    Where  CUID = :hCUID;
  wSqlSt = SQLSTATE;
EndSr;

//
// SrDetail  -  Add / Edit detail screen handler
//
BegSr SrDetail;
  EXFMT CUSDET;

  DOW NOT *IN03 AND NOT *IN12;
    Clear DCMSG;

    IF %TrimR(DCUID) = *Blanks;
      DCMSG = 'Customer ID is required.';
      EXFMT CUSDET;
      ITER;
    ENDIF;

    Monitor;
      hCUCRD = %Dec(%TrimR(DCCRD) : 15 : 2);
    On-Error;
      DCMSG = 'Credit Limit must be a valid number (e.g. 50000.00).';
      EXFMT CUSDET;
      ITER;
    EndMon;

    IF hCUCRD < 0;
      DCMSG = 'Credit Limit cannot be negative.';
      EXFMT CUSDET;
      ITER;
    ENDIF;

    wDtN = %Int(%Char(%Date() : *ISO0));

    hCUID  = %TrimR(DCUID);
    hCUNAM = DCNAM;
    hCUCNT = DCCNT;
    hCUPH  = DCPH;
    hCUEM  = DCEM;
    hCUADR = DCADR;
    hCUST  = DCST;

    IF wNew;
      hCUCDT = wDtN;
      hCUUDT = wDtN;

      Exec Sql
        Insert Into SHOLON1/FCCUST
          (CUID, CUNAM, CUCNT, CUPH, CUEM, CUADR,
           CUCRD, CUST, CUCDT, CUUDT)
        Values
          (:hCUID, :hCUNAM, :hCUCNT, :hCUPH, :hCUEM, :hCUADR,
           :hCUCRD, :hCUST,
           Decimal(:hCUCDT, 8, 0),
           Decimal(:hCUUDT, 8, 0));

      SELECT;
        WHEN SQLSTATE = '00000';
          DCMSG = 'Customer added successfully.';
          LEAVE;
        WHEN SQLSTATE = '23000';
          DCMSG = 'Customer ID already exists.';
          EXFMT CUSDET;
          ITER;
        OTHER;
          DCMSG = 'Insert error: ' + SQLSTATE;
          EXFMT CUSDET;
          ITER;
      ENDSL;

    ELSE;
      hCUUDT = wDtN;

      Exec Sql
        Update SHOLON1/FCCUST
        Set    CUNAM = :hCUNAM,
               CUCNT = :hCUCNT,
               CUPH  = :hCUPH,
               CUEM  = :hCUEM,
               CUADR = :hCUADR,
               CUCRD = :hCUCRD,
               CUST  = :hCUST,
               CUUDT = Decimal(:hCUUDT, 8, 0)
        Where  CUID  = :hCUID;

      IF SQLSTATE = '00000';
        DCMSG = 'Customer updated successfully.';
        LEAVE;
      ELSE;
        DCMSG = 'Update error: ' + SQLSTATE;
        EXFMT CUSDET;
        ITER;
      ENDIF;

    ENDIF;

  ENDDO;
EndSr;

//
// SrDelete  -  DELETE one customer row
//
BegSr SrDelete;
  Exec Sql
    Delete From SHOLON1/FCCUST
    Where  CUID = :hCUID;
EndSr;
