-- Schema fuer die dpcc-Vorfuehrung: liegt eine Ebene tiefer, gefunden nur ueber das Muster "dpcc/**/*.sql".
create table AUFTRAG (
  NR integer not null primary key,
  KUNDE_NR integer not null references KUNDE (NR),
  DATUM timestamp,
  BETRAG numeric(15,2),
  STATUS smallint
);
