**FREE
Ctl-Opt DftActGrp(*No) ActGrp(*New);

Dcl-F FCSUPPLR Usage(*UPDATE) Keyed;

Dcl-S wKey Char(8);

wKey = 'TEST0001';
Chain wKey FCSUPPLR;
IF NOT %Found(FCSUPPLR);
  SUID  = 'TEST0001';
  SUNAM = 'Test Supplier';
  SUPH  = '0000000000';
  SUST  = 'A';
  SUCDT = 20260101;
  SUUDT = 20260101;
  Write FCSUREC;
ENDIF;

*INLR = *ON;
