**FREE
// ============================================================
// FCSUPLR - FC Supplier Maintenance
// Type   : SQLRPGLE  (compile: CRTSQLRPGI OBJTYPE(*PGM))
// DB     : All CRUD via embedded SQL
// DSPF   : FCSUPD (subfile SUPSFL/SUPSFLC + detail SUPDET)
// Fix    : Date cols SUCDT/SUUDT are PACKED(8,0) in the PF.
//          Use Dcl-S Int(10) host vars + DECIMAL(h,8,0)
//          scalar in INSERT/UPDATE (avoids SQL0312/SQL0104).
// ============================================================
Ctl-Opt DftActGrp(*No) ActGrp(*Caller)
        Option(*SrcStmt : *NoDebugIO)
        DatFmt(*ISO);

//  Display File
Dcl-F FCSUPD WorkStn SFile(SUPSFL : wRRN);

//  Work variables
Dcl-S wRRN    Packed(4:0) Inz(0);
Dcl-S wOpt    Char(1)     Inz(*Blanks);
Dcl-S wNew    Ind         Inz(*OFF);
Dcl-S wDtN    Int(10)     Inz(0);    // Today as YYYYMMDD integer
Dcl-S wSqlSt  Char(5)     Inz('00000');

//  SQL host variables
Dcl-S hSUID   Char(8);
Dcl-S hSUNAM  Char(40);
Dcl-S hSUCNT  Char(30);
Dcl-S hSUPH   Char(15);
Dcl-S hSUEM   Char(50);
Dcl-S hSUADR  Char(60);
Dcl-S hSUST   Char(1);
Dcl-S hSUCDT  Int(10);   // PACKED(8,0) col stored as INT host var
Dcl-S hSUUDT  Int(10);   // PACKED(8,0) col stored as INT host var

//
// MAINLINE
//
ExSr SrLoad;

DOW NOT *IN03;
  EXFMT SUPSFLC;

  IF *IN03 OR *IN12;
    LEAVE;
  ENDIF;

  // F6 = Add new record
  IF *IN06;
    Clear DSUID;
    Clear DSNAM;
    Clear DSCNT;
    Clear DSPH;
    Clear DSEM;
    Clear DSADR;
    DSST  = 'A';
    Clear DSMSG;
    wNew  = *ON;
    ExSr SrDetail;
    ExSr SrLoad;
    ITER;
  ENDIF;

  // Process subfile options (2=Edit, 4=Delete)
  ReadC SUPSFL;
  DOW NOT %EOF(FCSUPD);
    wOpt = SOPT;

    SELECT;
      WHEN wOpt = '2';
        hSUID = SSUID;
        ExSr SrFetch;
        IF wSqlSt = '00000';
          DSUID = %TrimR(hSUID);
          DSNAM = %TrimR(hSUNAM);
          DSCNT = %TrimR(hSUCNT);
          DSPH  = %TrimR(hSUPH);
          DSEM  = %TrimR(hSUEM);
          DSADR = %TrimR(hSUADR);
          DSST  = hSUST;
          Clear DSMSG;
          wNew  = *OFF;
          ExSr SrDetail;
        ENDIF;

      WHEN wOpt = '4';
        hSUID = SSUID;
        ExSr SrDelete;
    ENDSL;

    SOPT = *Blanks;
    Update SUPSFL;
    ReadC SUPSFL;
  ENDDO;

  ExSr SrLoad;
ENDDO;

*INLR = *ON;

//
// SrLoad  -  Populate subfile via SQL cursor
//
BegSr SrLoad;
  wRRN  = 0;
  *IN90 = *ON;    // SFLDSPCTL without SFLDSP = clear subfile
  Write SUPSFLC;
  *IN90 = *OFF;
  *IN91 = *OFF;

  Exec Sql
    Declare cSupList Cursor For
      Select SUID, SUNAM, SUPH, SUST
      From   SHOLON1/FCSUPPLR
      Order  By SUID;

  Exec Sql Open cSupList;

  Exec Sql
    Fetch Next From cSupList
    Into :hSUID, :hSUNAM, :hSUPH, :hSUST;

  DOW SQLSTATE = '00000';
    wRRN += 1;
    SOPT  = *Blanks;
    SSUID = %TrimR(hSUID);
    SSNAM = %TrimR(hSUNAM);
    SSPH  = %TrimR(hSUPH);
    SSST  = hSUST;
    Write SUPSFL;

    Exec Sql
      Fetch Next From cSupList
      Into :hSUID, :hSUNAM, :hSUPH, :hSUST;
  ENDDO;

  Exec Sql Close cSupList;

  IF wRRN > 0;
    *IN91 = *ON;                   // SFLDSP
    *IN89 = (wRRN >= 13);          // SFLEND *MORE
  ENDIF;
EndSr;

//
// SrFetch  -  SELECT one supplier row into host vars
//
BegSr SrFetch;
  // Caller must pre-load hSUID before calling
  Exec Sql
    Select SUID, SUNAM, SUCNT, SUPH, SUEM, SUADR, SUST,
           Integer(SUCDT), Integer(SUUDT)
    Into   :hSUID,  :hSUNAM, :hSUCNT, :hSUPH, :hSUEM,
           :hSUADR, :hSUST,  :hSUCDT, :hSUUDT
    From   SHOLON1/FCSUPPLR
    Where  SUID = :hSUID;
  wSqlSt = SQLSTATE;
EndSr;

//
// SrDetail  -  Add / Edit detail screen handler
//
BegSr SrDetail;
  EXFMT SUPDET;

  DOW NOT *IN03 AND NOT *IN12;
    Clear DSMSG;

    IF %TrimR(DSUID) = *Blanks;
      DSMSG = 'Supplier ID is required.';
      EXFMT SUPDET;
      ITER;
    ENDIF;

    // Today as YYYYMMDD integer  e.g. 20260401
    wDtN = %Int(%Char(%Date() : *ISO0));

    hSUID  = %TrimR(DSUID);
    hSUNAM = DSNAM;
    hSUCNT = DSCNT;
    hSUPH  = DSPH;
    hSUEM  = DSEM;
    hSUADR = DSADR;
    hSUST  = DSST;

    IF wNew;
      // INSERT  -  use DECIMAL() scalar to write PACKED(8,0) cols
      hSUCDT = wDtN;
      hSUUDT = wDtN;

      Exec Sql
        Insert Into SHOLON1/FCSUPPLR
          (SUID, SUNAM, SUCNT, SUPH, SUEM, SUADR, SUST, SUCDT, SUUDT)
        Values
          (:hSUID, :hSUNAM, :hSUCNT, :hSUPH,
           :hSUEM, :hSUADR, :hSUST,
           Decimal(:hSUCDT, 8, 0),
           Decimal(:hSUUDT, 8, 0));

      SELECT;
        WHEN SQLSTATE = '00000';
          DSMSG = 'Supplier added successfully.';
          LEAVE;
        WHEN SQLSTATE = '23000';
          DSMSG = 'Supplier ID already exists.';
          EXFMT SUPDET;
          ITER;
        OTHER;
          DSMSG = 'Insert error ' + SQLSTATE;
          EXFMT SUPDET;
          ITER;
      ENDSL;

    ELSE;
      // UPDATE
      hSUUDT = wDtN;

      Exec Sql
        Update SHOLON1/FCSUPPLR
        Set    SUNAM = :hSUNAM,
               SUCNT = :hSUCNT,
               SUPH  = :hSUPH,
               SUEM  = :hSUEM,
               SUADR = :hSUADR,
               SUST  = :hSUST,
               SUUDT = Decimal(:hSUUDT, 8, 0)
        Where  SUID  = :hSUID;

      IF SQLSTATE = '00000';
        DSMSG = 'Supplier updated successfully.';
        LEAVE;
      ELSE;
        DSMSG = 'Update error ' + SQLSTATE;
        EXFMT SUPDET;
        ITER;
      ENDIF;

    ENDIF;

  ENDDO;
EndSr;

//
// SrDelete  -  DELETE one row
//
BegSr SrDelete;
  Exec Sql
    Delete From SHOLON1/FCSUPPLR
    Where  SUID = :hSUID;
  // Refresh via SrLoad will remove row from screen
EndSr;
