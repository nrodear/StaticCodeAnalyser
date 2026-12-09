-- Schema fuer die dpcc-Vorfuehrung (completion.schemaFiles, DPCC.md Marken D60 bis D63).
-- dpcc liest die Datei ohne Datenbankverbindung.
create table KUNDE (
  NR integer not null primary key,
  NAME varchar(40) not null,
  ORT varchar(40),
  PLZ varchar(10),
  UMSATZ numeric(15,2),
  SEIT date,
  AKTIV boolean
);

alter table KUNDE add column MAIL varchar(80);
