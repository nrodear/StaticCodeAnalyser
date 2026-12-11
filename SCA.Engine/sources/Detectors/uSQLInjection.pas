unit uSQLInjection;

// AST-basierter SQL-Injection-Detektor (Sonar-Regel #4).
//
// AUTOPSIE 2026-08-27 (Scout + Skeptiker, alle 64 rw16-Funde einzeln
// klassifiziert: 7 TP / 55 FP). ERGEBNIS: KEIN weiteres Gate. Wer hier
// die naechste FP-Runde plant, spart sich die Analyse - sie ist gelaufen:
//   * Die am 26.08. offen gelassenen "Klasse 5 (Unit-Literale)" und
//     "Klasse 6 (Mehrzweig-Dedup)" sind ABGELEHNT. Klasse 5 braeuchte eine
//     Unit-Ebenen-Dataflow-Schicht fuer -7 Funde in EINER Korpusdatei;
//     Klasse 6 bringt netto -2 und ist ein UX-/Anker-Argument, kein FP-
//     Argument.
//   * Auch das vermeintlich billige "Hygiene-Paket" ist am Korpus
//     WIDERLEGT (Gegenpruefung, vier Blocker): IsTransparentHelperTerm in
//     IsSafeFormatArgElement zu verdrahten bringt 0 Drops (nur 1 der 64
//     Funde hat ueberhaupt einen Helfer-Term an dieser Stelle, und der
//     hat einen zweiten Blocker); '.ToUpper' als Suffix-Helfer bringt 0
//     (darunter liegt ein unbekanntes Member-Metadatum, das weiterhin
//     blockt); eine UI-Text-Senke in IsNonSqlSink ist strukturell
//     unmoeglich, weil IsAssignRisk diese Funktion NIRGENDS ruft - und
//     waere in einem DB-Admin-Tool ohnehin falsch (dort IST der Memo der
//     Statement-Puffer, HeidiSQL fuehrt SynMemo-Inhalte aus).
//   * Der Rest ist NICHT lexikalisch trennbar: jede verbleibende
//     Fundstelle braucht 2-4 unabhaengige Fakten (Parameter-Konvention +
//     Callee-Rueckgabe-Vertrag + Akkumulator-Dataflow + prozedurale
//     Fuellung per Append). Das ist Taint-Tracking, also K1
//     (Callee-Summary-Index) - kein Gate.
// Die Regel bleibt bewusst warning/fcMedium: sie ist ein Review-Zeiger
// fuer ORM-/Treiber-/Admin-Tool-Code, kein Beweis. Ihre 4-5 echten Funde
// (Klartext-Passwort in ALTER USER, rohe Request-Parameter in REST-
// INSERT/UPDATE, roher Datenbankname zwischen SQL-Quotes) rechtfertigen
// die Restmenge nur in dieser Lesart.
// Messhinweis: 13 der 64 Funde liegen unter /test/ - sie erscheinen NUR,
// weil die Korpus-Serie mit [Detectors] IncludeTests=1 faehrt; im
// Default (IncludeTests=0) filtert TIgnoreList.IsTestPath sie weg.
//
// Erkennt SQL-Befehle, die durch String-Konkatenation (+) aufgebaut werden,
// statt parametrisierte Queries zu verwenden.
//
// Zwei Erkennungs-Heuristiken:
//
//   H1 – SQL-Property-Zuweisung:
//        nkAssign.Name enthält bekannte SQL-Property-Namen
//        (sql, commandtext, sqltext, ...) UND TypeRef enthält '+'
//
//   H2 – SQL-Schlüsselwort in Literal:
//        nkAssign.TypeRef enthält ein SQL-Statement-Schlüsselwort
//        als Stringliteral ('select, 'insert, ...) UND '+'
//
// Schweregrad: lsError (Blocker)
//
// Hinweis: Calls wie Query.SQL.Add('SELECT '+var) werden über die
// nkCall.Name-Prüfung erfasst, da ParsePrimary die Argumente einschließt.
//
// FP-Gates (2026-07-04, Real-World-Audit Sektion 3.1, Prio 1 -
// Const/Literal-Dataflow):
//   * const-derived-variable: konkatenierte Variable wird in der Routine
//     NUR aus String-Literalen zugewiesen -> kein Fund (IsConstDerivedLocal)
//   * int-format-concat: Format()-Maske nur mit %d/%u/%x-Platzhaltern bzw.
//     Format-Familie mit ausschliesslich Integer-/Literal-Argumenten ->
//     kein Fund (IsIntOnlyFormatArg / AreFormatArgsInjectionSafe)
//   * const-concat: Format-Familie mit reinen Literal-Argumenten
//     (Seed-Daten) -> kein Fund (AreFormatArgsInjectionSafe)
//
// FP-Gates (2026-07-05, Real-World-Audit Prio 6 - ORM/SQL-Builder):
//   * orm-sql-builder: mORMot-Inline-Binding ':(%):' im Format-Literal ->
//     Werte werden von ExtractInlineParameters als Parameter GEBUNDEN,
//     nicht roh substituiert -> kein Fund (Gate in IsFormatSqlRisk)
//   * orm-sql-builder / sql-builder-api: Konkat-Term bzw. Format-Argument
//     ist ein ORM-Schema-Metadatum (Table.SqlTableName, TableMap.fTableName,
//     BlobField^.NameUtf8, ...) oder ein kompletter Quoting-Helfer-Aufruf
//     (GetFieldNameForSQL(...)) -> kein Fund (IsOrmMetaIdent / IsOrmMetaPath
//     / IsSafeSqlHelperCall)
//   * sql-builder-api: Folge-Arrays der Format-Familie (FormatSql(Fmt,
//     Args, Params)) sind gebundene ?-Parameter -> nur das ERSTE [..]-Array
//     wird als %-Substitution geprueft (AreFormatArgsInjectionSafe)
//
// FP-Gates (2026-07-31, 30%-Real-World-Audit sca-rw-after119: 87% FP im
// Error-Tier; der Detektor war sanitizer- und taint-blind):
//   * escaped-at-source: die Sanitizer-Whitelist kennt jetzt auch 'esc',
//     ALQuotedStr*/ALEscape*, *ToStrA und get*sql (IsSafeSqlHelperName);
//     zusaetzlich gilt ein Term als sicher, wenn er ein KOMPLETTER
//     Sanitizer-Aufruf inklusive Empfaenger-Pfad ist
//     (FConnection.EscapeString(x), IsSanitizerCallTerm).
//   * escaped-at-source (1-Ebenen-Datenfluss): ein barer Bezeichner ist
//     sicher, wenn JEDE seiner Zuweisungen in der Routine nur aus sicheren
//     Operanden besteht - inkl. Selbst-Akkumulation x := x + Safe
//     (IsSanitizerDerivedLocal/IsSanitizedExpr). Ein Parameter OHNE sichtbare
//     Zuweisung faellt bewusst NICHT darunter (Fremd-Input bleibt Fund).
//   * literal-array-local: Array, das in der Routine nur mit String-
//     Literalen befuellt wird (SoundexValues[i]) - als Konkat-Term und als
//     Format-Argument untainted (IsLiteralArrayLocal).
//   * query-builder-role: in *SQLGenerator*/*QueryBuilder*-Klassen bzw.
//     Create/Build/Make/Get...SQL-Methoden sind MAPPING-Aufrufe als Operand
//     Schema-Fragmente; ebenso Calls auf einem SQL-Generator-Empfaenger
//     (lAR.SQLGenerator.BuildX(...)). Bare Bezeichner/Parameter bleiben
//     unsicher (IsSqlBuilderRoutine/IsSqlBuilderReceiver).
//     Verengung 2026-07-31 (Pre-Build-Review, Fund 'Builder-Rolle
//     whitelistet JEDEN baren Aufruf'): die Rolle allein reicht nicht mehr -
//     der Callee muss nach Metadaten aussehen (IsMappingCalleeName) UND darf
//     keinen Routine-PARAMETER als Argument tragen (CallArgUsesRoutineParam).
//     Sonst waere '+ Trim(AFilter)' in einer Get*SQL-Routine stumm gewesen -
//     die Kern-Injection der Regel.

interface

uses
  System.SysUtils, System.StrUtils, System.Generics.Collections,
  uAstNode, uSCAConsts, uMethodd12, uSQLInjectionScore, uDetectorUtils,
  uFixArgs;   // FA_NAME (Fix-Datenfeld S3b-2)

type
  TSQLInjectionDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>);
    class procedure AnalyzeMethod(MethodNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>);
  private
    class function IsAssignRisk(MethodNode: TAstNode;
      const Name, RHS: string): Boolean; static;
    class function IsCallRisk(MethodNode: TAstNode;
      const CallName: string): Boolean; static;
    // Negativ-Gate fuer die LOSEN Heuristiken (Keyword-Substring + Format):
    // True wenn der Call/das Ziel eine bekannte Nicht-SQL-Senke ist -
    // Log-Funktionen (LogMsg/LogMsgError/OutputDebugString), UI-Ausgaben
    // (ShowMessage/MessageDlg/StatusBar.Panels[].Text/.Caption/.Hint),
    // WriteLn, raise. Diese tragen oft englische Prosa, die mit SQL-Verben
    // ('Update '/'Create '/'Exec ') beginnt -> sonst Massen-FP.
    class function IsNonSqlSink(const Text: string): Boolean; static;
    // H3: Format-Familie mit SQL-Keyword im Format-String + %-Placeholder.
    // mORMot-Pattern: ExecuteFmt('SELECT * FROM % WHERE id=%', [tbl, id]) -
    // strukturelle Injection ueber Tabellenname, kein '+' im Code -> H1/H2
    // uebersehen das. Severity = lsError, gleiche Kind wie sonstige SQL-Risks.
    class function IsFormatSqlRisk(MethodNode: TAstNode;
      const CallName: string): Boolean; static;
    // FP-Gate (Doku-Quickwins 2026-07-25, Audit E-1): Positiv-Anker fuer den
    // LOSEN Keyword-Zweig in IsCallRisk. Die SQL_KW-Patterns ankern zwar
    // schon am Literal-ANFANG (fuehrendes Quote = Pos-1-Anker auf Literal-
    // Ebene), aber JEDER Callee qualifizierte sich bisher - Prosa-Literale
    // in beliebigen Helfern ('SomeFn(''SELECT example'' + x)') wurden
    // geflaggt. True wenn der literal-befreite Call-Text die SQL-API-
    // Namenskonvention traegt (sql/query/exec/select als Substring, z.B.
    // Alcinoe SelectData, ExecuteDirect, RunQuery, BuildSQLWhere). Bewusst
    // Substring statt WholeWord: Konventions-Match auf zusammengesetzte
    // Bezeichner. Der Exec-Methoden-Zweig (SQL_CALL_METHODS) bleibt ungated.
    class function HasSqlApiConvention(const LowNoLit: string): Boolean; static;
    // True wenn ein SQL_KW im Text vorkommt. Sonderfall 'call': der Windows-
    // Batch-Befehl  call "pfad"  (z.B. BuildLogStats RunMSBuild:
    // Format('call "%s"', [...])) kollidiert mit dem SQL-Stored-Proc-CALL.
    // Folgt auf 'call ' ein " -> Shell-Befehl (SQL nutzt fuer Werte '...' nie
    // "..."), kein SQL. Echtes  CALL proc  / 'call '+proc bleibt erkannt.
    class function HasSqlKwHit(const Hay: string): Boolean; static;
    // Prosa-Gate fuer prosa-prone SQL-Verben (CREATE/DROP/ALTER/TRUNCATE/
    // DELETE/UPDATE/WITH): englische Saetze beginnen oft mit diesen Verben
    // ('Create file '/'Delete directory '/'update one field'/Check(...,'with
    // spaces')). Echtes SQL hat nach dem Verb IMMER eine rigide Fortsetzung
    // (Objekt-Keyword TABLE/VIEW/FROM..., ' SET ', ' AS ') ODER endet am Verb
    // ('CREATE ' + x) ODER %-Placeholder. True = Prosa, kein SQL. Andere
    // Verben (select/insert/exec/merge/replace/grant/revoke/call) haben
    // Identifier-/flexible Fortsetzung und werden NICHT gegatet.
    class function IsKeywordProse(const Hay, Kw: string;
      KwPos: Integer): Boolean; static;
  public
    // ---- Termpruefer, seit 2026-12-11 public (Entscheid E5 Filter-
    // Injection): SCA218 (uDataSetFilterInjection) bewertet die Terme eines
    // Filter-Ausdrucks mit DERSELBEN Logik. Nur die Sichtbarkeit ist neu,
    // Verhalten und Reihenfolge der Deklarationen bleiben - SCA003 bewegt
    // dadurch keinen Fund. Auslagerung in eine eigene Unit
    // (uInjectionTerms) ist eine spaetere Aufraeum-Charge. ----
    // True wenn der String '+' AUSSERHALB von Stringliteralen enthaelt
    // (also echte Konkatenation mit Bezeichner/Variable). 'x'+'y' allein
    // ist kein Risiko, das ist nur Multi-Line-Stringliteral-Aufbau.
    class function HasNonLiteralPlus(const S: string): Boolean; static;
    // True wenn JEDES '+' im RHS unmittelbar auf ein String-Literal oder
    // einen Aufruf einer safe-cast-Funktion folgt. Whitelist:
    //   IntToStr, Int64ToStr, FormatInt, GetEnumName  (numerisch)
    //   QuotedStr, QuotedSQL, QuotedStrJSON, SQLVarToText  (escape'd)
    // Dann ist die Konkatenation injection-sicher trotz '+'-Operator.
    // MethodNode wird fuer die lokalen Dataflow-Gates gebraucht (const-
    // derived-Variablen, Format-Masken) und darf nil sein (dann greifen
    // nur die kontextfreien Pruefungen).
    // ADepth (K2-Folgerunde 2026-08-26): Rekursionsbremse fuer das
    // Transparente-Helfer-Gate - Argumente eines Helfers werden mit
    // ADepth+1 geprueft, ab Tiefe 2 greift das Gate nicht mehr (bewusste
    // Spiegelung der TermOk-Regel 'rekursionsfrei gegen x := x + y').
    class function AllConcatTermsSafe(MethodNode: TAstNode;
      const RHS: string; ADepth: Integer = 0): Boolean; static;
    // Prueft den FUEHRENDEN Konkat-Term - den einzigen, den
    // AllConcatTermsSafe per Konstruktion nie ansieht (es inspiziert nur
    // Tokens HINTER einem '+'). Voll-Review 2026-09-12, Major 80.
    // AName ist die LHS: stimmt sie mit dem fuehrenden Term ueberein,
    // liegt das Akkumulator-Idiom vor (X := X + '...') und der Term ist
    // per Definition so sauber wie das Ziel selbst.
    class function LeadingConcatTermSafe(MethodNode: TAstNode;
      const AName, RHS: string): Boolean; static;
    // True wenn S ausschliesslich aus String-Literalen, Char-Codes
    // (#13, #$1B), '+'-Konkatenation und Whitespace besteht - also ein
    // zur Compile-Zeit fixer String, den kein Angreifer beeinflussen kann.
    class function IsPureLiteralText(const S: string): Boolean; static;
    // FP-Gate (2026-07-04): const-derived-variable - True wenn der
    // Bezeichner in dieser Routine AUSSCHLIESSLICH aus String-Literalen
    // zugewiesen wird (if/else ueber geschlossene Literalmenge, z.B.
    // lTimestampType := 'DATETIME2'|'DATETIME'|'TIMESTAMP', DMVC
    // activerecord_showcase MainFormU) ODER eine lokale Konstante mit
    // Literal-Wert ist. Solche Werte kann kein externer Input erreichen.
    class function IsConstDerivedLocal(MethodNode: TAstNode;
      const IdentLow: string): Boolean; static;
    // FP-Gate (2026-07-04): int-format-concat - True wenn die Format-
    // Maske ausschliesslich Integer-Platzhalter (%d/%u/%x, inkl. Index/
    // Breite/Praezision wie %0:d, %-8d, %*.2d) enthaelt. Solche Masken
    // koennen nur Ziffern erzeugen - kein Injection-Vektor.
    class function IsIntFormatMask(const Mask: string): Boolean; static;
    // Extrahiert das ERSTE Argument eines Format-Aufrufs (ab der
    // oeffnenden Klammer an Position OpenParen in RHS) und prueft es via
    // IsIntFormatMask. Nur statisch bekannte Masken (reine Literal-/
    // Konkat-Ketten) gelten als sicher; Variablen-Masken -> False.
    class function IsIntOnlyFormatArg(const RHS: string;
      OpenParen: Integer): Boolean; static;
    // FP-Gate (2026-07-04): int-format-concat + const-concat (Format-
    // Familie H3) - True wenn JEDES Element des ERSTEN [..]-Argument-Arrays
    // ab StartAt entweder String-/Zahl-Literal oder ein lokal als Integer
    // deklarierter Bezeichner ist (seit 2026-07-05 auch ORM-Metadaten-
    // Pfade und Quoting-Helfer-Aufrufe; Folge-Arrays = gebundene
    // ?-Parameter werden ignoriert). Integer koennen keine SQL-Syntax
    // injizieren; Literale sind Entwickler-kontrolliert (Seed-INSERTs wie
    // mORMot dmvc-ai server.pas ['ACME', ..., 5]). String-VARIABLEN
    // (RawUtf8-Parameter, api.impl CreateCustomer) bleiben Risiko.
    class function AreFormatArgsInjectionSafe(MethodNode: TAstNode;
      const CallLow: string; StartAt: Integer): Boolean; static;
  private
    class function IsSafeFormatArgElement(MethodNode: TAstNode;
      const ElemLow: string): Boolean; static;
    // FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api - True wenn
    // IdentLow ein bekannter ORM-Schema-Metadaten-Name ist (RTTI-/Mapping-
    // Properties wie SqlTableName/RowIDFieldName/NameUtf8, DMVC
    // TableMap.fTableName/SequenceName). Solche Werte stammen aus Compile-
    // Zeit-Metadaten der ORM-Frameworks, nicht aus externem Input. Bewusst
    // ENGE Whole-Name-Liste aus dem Real-World-Korpus (ORM_META_IDENTS).
    class function IsOrmMetaIdent(const IdentLow: string): Boolean; static;
    // True wenn ElemLow ein reiner Bezeichner-/Member-Pfad ist (a.b^.c,
    // Index-Zugriffe [..] erlaubt, keine Calls/Operatoren) dessen LETZTE
    // Komponente ein ORM-Schema-Metadatum ist - z.B. props.SqlTableName,
    // BlobField^.NameUtf8, Model.TableProps[i].Props.SqlTableName.
    class function IsOrmMetaPath(const ElemLow: string): Boolean; static;
    // True wenn ElemLow ein KOMPLETTER Aufruf eines Quoting-/Escape-/
    // Cast-Helfers ist ('getfieldnameforsql(seq)') - SAFE_CASTS bzw. die
    // quote*/escape*/get*forsql-Konvention (dieselben Regeln wie fuer
    // Konkat-Terme in AllConcatTermsSafe, hier fuer Format-Argumente).
    class function IsSafeSqlHelperCall(const ElemLow: string): Boolean; static;
    // True wenn NameLow der NAME eines Quoting-/Escape-/Cast-Helfers ist:
    // SAFE_CASTS (QuotedStr/...) bzw. die quote*/escape*/get*forsql-Konvention.
    // Zentral fuer bare Calls UND Member-Pfad-Call-Endungen in
    // AllConcatTermsSafe (Recharakterisierung after30 2026-07-12).
    class function IsSafeSqlHelperName(const NameLow: string): Boolean; static;
  public
    // FP-Gate (2026-07-31, 30%-Real-World-Audit, FP-Klasse 'escaped-at-source'):
    // sanitizer-derived-local - 1-Ebenen-Datenfluss. True wenn JEDE Zuweisung
    // an IdentLow in dieser Routine ausschliesslich aus sicheren Operanden
    // besteht (Literale, Sanitizer-Aufrufe, ORM-Metadaten, const-derived
    // Locals, Selbst-Akkumulation). HeidiSQL usermanager baut UserHost aus
    // FConnection.EscapeString(...) und konkateniert ihn erst danach ins SQL -
    // der Detektor sah nur den baren Bezeichner. Kein Fund heisst hier:
    // 'der Wert ist an der Quelle entschaerft'.
    class function IsSanitizerDerivedLocal(MethodNode: TAstNode;
      const IdentLow: string): Boolean; static;
  private
    // Hilfsfunktion zu IsSanitizerDerivedLocal: prueft eine komplette
    // Konkatenations-Expression Term fuer Term. SelfIdentLow (darf '' sein)
    // ist der Akkumulator-Bezeichner, der rechts auftauchen darf
    // (x := x + Safe). Rekursionsfrei: bare Bezeichner werden NUR ueber die
    // nicht-rekursiven Gates (const-derived/ORM-Meta/...) geprueft.
    class function IsSanitizedExpr(MethodNode: TAstNode;
      const Expr, SelfIdentLow: string): Boolean; static;
    // True wenn TermLow KOMPLETT ein Sanitizer-Aufruf ist - inklusive
    // Member-Pfad-Empfaenger (FConnection.EscapeString(x), Conn.QuoteIdent(y)).
    // Ergaenzt IsSafeSqlHelperCall, das nur bare Aufrufe kennt.
    class function IsSanitizerCallTerm(const TermLow: string): Boolean; static;
    // FP-Gate (2026-07-31, FP-Klasse 'Konstanten/Metadaten'): literal-array-
    // local - True wenn BaseIdentLow in dieser Routine ein Array ist, dessen
    // Elemente AUSSCHLIESSLICH aus String-Literalen befuellt werden
    // (SoundexValues[0] := 'bonjour'; ... , mORMot test.orm.sqlite3). Ein
    // solches Array kann kein Angreifer beeinflussen.
    class function IsLiteralArrayLocal(MethodNode: TAstNode;
      const BaseIdentLow: string): Boolean; static;
    // FP-Gate (2026-07-31, FP-Klasse 'ORM/SQL-Generator-Code'): True wenn die
    // umgebende Routine die Query-Builder-Rolle traegt - Klasse/Methode heisst
    // *SQLGenerator*/*QueryBuilder*/*SqlBuilder* ODER die Methode heisst
    // Create/Build/Make/Compose/Gen/Get...SQL. In solchen Routinen sind
    // MAPPING-Aufrufe als Konkat-Term Schema-Fragmente (TableFieldsDelimited,
    // GetTableNameForSQL); bare Bezeichner/Parameter bleiben unsicher.
    // Die Rolle allein gibt seit der Verengung 2026-07-31 NICHTS mehr frei -
    // sie ist nur noch Vorbedingung fuer IsMappingCalleeName +
    // CallArgUsesRoutineParam (s. dort).
    class function IsSqlBuilderRoutine(MethodNode: TAstNode): Boolean; static;
    // Gegenstueck fuer den Empfaenger-Pfad eines Member-Calls: True wenn der
    // Pfad VOR dem Callee auf einen SQL-Generator zeigt
    // (lAR.SQLGenerator.BuildSoftDeleteSetRestored(...), DMVC).
    class function IsSqlBuilderReceiver(const PathLow: string): Boolean; static;
    // Verengung 2026-07-31 (Review-Fund 'Query-Builder-Rolle whitelistet
    // JEDEN baren Aufruf'): True wenn der AUFGERUFENE Name selbst nach
    // Schema-/Mapping-Metadaten aussieht (table/field/column/map/sql/name).
    // Nur solche Callees darf die Builder-Rolle freigeben - Trim/Copy/
    // VarToStr um Fremd-Input bleiben Fund.
    class function IsMappingCalleeName(const NameLow: string): Boolean; static;
    // ---- K2-Folgerunde 2026-08-26 (Voll-Audit-S2-Klassen, 96 % FP) ----
    // Konventions-Erweiterung der ORM-Metadaten (Klasse 'Metadaten hinter
    // nicht gelistetem Namen'): statt die Positiv-Liste zu verlaengern,
    // zaehlen Namens-KONVENTIONEN der letzten Pfad-Komponente (sqltable*,
    // *tablename, *fieldname/-s, tablesimplefields*) sowie Metadaten-
    // EMPFAENGER (vorletzte Komponente props/ormprops/tableprops/ftablemap).
    class function IsOrmMetaConventionName(const LastLow,
      PrevLow: string): Boolean; static;
    // Klasse 'RQL-/SQL-Uebersetzer hinter dem Parameter-Veto': Callee-Namen,
    // die den Parameter PARSEN/UEBERSETZEN statt ihn einzukleben
    // (*byrql/*bysql, compile*/parse*/build*, create*sql). Nur als
    // Ausnahme des CallArgUsesRoutineParam-Vetos in Builder-Kontexten.
    class function IsSqlTranslatorCalleeName(
      const NameLow: string): Boolean; static;
    // Klasse 'transparente Helfer': Funktionen, die die Sicherheit ihrer
    // Argumente DURCHREICHEN statt sie zu setzen (IfThen/Implode/Trim/...).
    class function IsTransparentHelperName(
      const NameLow: string): Boolean; static;
    // Prueft die Top-Level-Argumente eines transparenten Helfers: jedes
    // wird als eigener Konkat-Ausdruck mit ADepth+1 bewertet (ein
    // unsicheres Argument -> False, der Fund bleibt).
    // ASkipFirst: bei IfThen/ALIfThen* ist das ERSTE Argument die
    // Boolean-BEDINGUNG - sie waehlt nur den Zweig und landet nie im
    // String; sie darf die Bewertung nicht kippen (User.IsUser!).
    class function TransparentCallArgsSafe(MethodNode: TAstNode;
      const RHS, Stripped: string; OpenParen, ADepth: Integer;
      ASkipFirst: Boolean): Boolean; static;
    // Klasse 'SQL-Klausel-Klasse': die Klasse selbst IST der Builder
    // (TALUpdateSQLClause.SQLText) - ihre bare self-Felder sind die vom
    // Entwickler gesetzte Bauvorschrift, keine Fremd-Eingabe. Bewusst
    // GETRENNT von IsSqlBuilderRoutine: nur *sqlclause*-Klassennamen, und
    // Routine-PARAMETER bleiben auch hier unsicher.
    class function IsSqlClauseClassRoutine(MethodNode: TAstNode): Boolean; static;
    class function IdentIsRoutineParam(MethodNode: TAstNode;
      const IdentLow: string): Boolean; static;
    // Klasse 'Konkatenation im Parameter-Array': Exec*(<SQL>, [<Params>]) -
    // ist das ERSTE Argument reiner Literaltext, ist der Aufruf per
    // Definition parametrisiert; das '+' im gebundenen Werte-Array ist
    // kein SQL-Aufbau.
    class function ExecCallSqlArgIsPureLiteral(
      const CallName: string): Boolean; static;
    // rw10-Nachverdrahtung (Phase 2, 2026-08-26): die Konventions-Gates
    // muessen auch im SANITIZER-LOCAL-WALK greifen (UserHost :=
    // IfThen(Escape..) und danach '...'+UserHost - der Fund sitzt an der
    // VERWENDUNG, die Sicherheit an der ZUWEISUNG). Quoted*-Property als
    // reiner Member-Pfad; transparenter Helfer als kompletter Term.
    class function IsQuotedPropertyPathLow(const TLow: string): Boolean; static;
    class function IsTransparentHelperTerm(MethodNode: TAstNode;
      const Term: string): Boolean; static;
    // Verengung 2026-07-31 (derselbe Review-Fund): True wenn im Klammer-
    // inhalt des Aufrufs, dessen oeffnende Klammer in S an OpenParen steht,
    // ein Bezeichner vorkommt, der PARAMETER der Routine ist. Solche Terme
    // darf die Builder-Rolle NIE freigeben.
    class function CallArgUsesRoutineParam(MethodNode: TAstNode;
      const S: string; OpenParen: Integer): Boolean; static;
  public
    // True wenn IdentLow als Parameter/lokale Variable der Routine mit
    // Integer-Typ deklariert ist (Modifier out/var/const werden gestrippt).
    class function IsLocalIntegerIdent(MethodNode: TAstNode;
      const IdentLow: string): Boolean; static;
    class function IsIntTypeName(const TypeLow: string): Boolean; static;
  end;

implementation

// noinspection-file BeginEndRequired, ConcatToFormat, ConsecutiveSection, CyclomaticComplexity, DeepNesting, GroupedDeclaration, LongMethod, MultipleExit, TooLongLine, UnsortedUses
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

const
  // Properties/Felder die SQL-Text enthalten. Liste 2026-06-18 erweitert
  // (Audit_ErrorDetectors E-1 P1): Index-Form sql.strings[N] / commandtext.strings[N]
  // war Lücke gegen TStringList-Style-Setup.
  // '.sql:=' stand hier bis zum Voll-Review 2026-09-12 (Major 81) und war
  // toter Code: nkAssign.Name enthaelt nie ein ':='. Das bare '<x>.SQL :='
  // faengt jetzt die Endungs-Pruefung H1b in IsAssignRisk.
  // 'filtersql' (Devart UniDAC/SDAC/ODAC/MyDAC: setzt das WHERE und oeffnet
  // neu) und 'serverfilter' (FPC SQLDB TSQLQuery: WHERE-Bedingung am
  // SELECT) sind woertlich SQL - Entscheid E2 Filter-Injection 2026-12-11.
  // Der client-seitige TDataSet.Filter ist KEIN SQL-Ziel; ihn meldet SCA218.
  SQL_PROPS: array[0..9] of string = (
    'sql.text', '.sql.', 'commandtext', 'sqltext',
    'sqlcommand', 'query.sql',
    'sql.strings[', 'commandtext.strings[',
    'filtersql', 'serverfilter'
  );

  // SQL-DML/DDL-Schlüsselwörter als Stringliteral-Anfang. Quote als erstes
  // Zeichen heisst der Match muss am Literal-Anfang stehen - Doku-Strings
  // wie 'Code: SELECT * ...' bleiben unbeflaggt (kein fuehrendes Quote).
  // 2026-06-18 erweitert (Audit_ErrorDetectors E-1 P1):
  //   * MERGE/TRUNCATE/CREATE/ALTER  - DDL/DML mit gleichem Injection-Vektor
  //   * WITH                          - CTE (Statement startet WITH ... AS SELECT)
  //   * CALL                          - Stored-Procedure-Aufruf
  //   * GRANT/REVOKE                  - DCL, Privilege-Eskalation
  //   * REPLACE                       - MySQL/MariaDB UPSERT-Variante
  SQL_KW: array[0..14] of string = (
    '''select ', '''insert ', '''update ', '''delete ',
    '''exec ',   '''drop ',
    '''merge ',  '''truncate ', '''create ', '''alter ',
    '''with ',   '''call ',
    '''grant ',  '''revoke ',   '''replace '
  );

  // SQL-Aufruf-Methoden die SQL-Text als Argument nehmen. 2026-06-18
  // erweitert um MacroByName().AsRaw fuer TFDQuery-Macros (Audit E-1 P1):
  // Macros werden VOR dem SQL-Parse 1:1 substituiert - gleicher Injection-
  // Vektor wie Concat in SQL.Text.
  SQL_CALL_METHODS: array[0..7] of string = (
    'sql.add(', 'execsql(', 'execquery(', 'execproc(',
    'open(', 'commandtext',
    'macrobyname(', '.asraw'
  );

  // FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api (Real-World-
  // Audit Prio 6). ORM-Schema-Metadaten-Namen: Properties/Felder/Parameter,
  // deren Wert aus Compile-Zeit-Mapping-Metadaten der ORM-Frameworks stammt:
  //   * mORMot TOrmProperties: SqlTableName, SqlTableRetrieveBlobFields,
  //     SqlTableUpdateBlobFields (mormot.orm.sqlite3 RetrieveBlobFields/
  //     UpdateBlobFields, mormot.orm.storage TRestStorage.Create)
  //   * mORMot ExternalDB-Mapping: fTableName, RowIDFieldName,
  //     TableSimpleFields, InsertSet (mormot.orm.sql ComputeSql)
  //   * mORMot RTTI-Props: NameUtf8 (BlobField^.NameUtf8)
  //   * DMVC ActiveRecord: TableMap.fTableName (SQLGenerators.MSSQL),
  //     SequenceName aus [MVCTable]-Attributen (SQLGenerators.PostgreSQL)
  // Match: WHOLE Name der letzten Pfad-Komponente - bewusst eng, damit
  // App-Variablen (code/city/lFilter...) NIE matchen.
  ORM_META_IDENTS: array[0..9] of string = (
    'sqltablename', 'ftablename', 'rowidfieldname',
    'sqltableretrieveblobfields', 'sqltableupdateblobfields',
    'tablesimplefields', 'insertset', 'nameutf8', 'sequencename',
    // rw10-Nachverdrahtung 2026-08-26: FTS-Mapping-Feld der mORMot-
    // TOrmProperties (Klassen-Attribut-Metadatum, mormot.orm.core
    // FTS-Trigger-Generierung). Bewusst WHOLE-NAME statt einer
    // '*fields'-Konvention - Dataset.Fields ist Laufzeitdaten.
    'fftswithoutcontentfields'
  );

  // Safe-cast-/Escape-Funktionen: Output ist garantiert numerisch bzw.
  // SQL-escaped. Genutzt fuer Konkat-Terme (AllConcatTermsSafe) und seit
  // 2026-07-05 auch fuer komplette Format-Argumente (IsSafeSqlHelperCall);
  // dafuer aus AllConcatTermsSafe hierher gehoben (Liste unveraendert).
  SAFE_CASTS: array[0..7] of string = (
    'inttostr', 'int64tostr', 'formatint', 'getenumname',
    'quotedstr', 'quotedsql', 'quotedstrjson', 'sqlvartotext'
  );

  // K2-Folgerunde 2026-08-26 (Voll-Audit-S2, Klasse 'Fragment-/Durchleit-
  // Helfer'): Funktionen, die die Sicherheit ihrer Argumente durchreichen.
  // Ein Aufruf ist sicher, wenn ALLE Top-Level-Argumente sicher sind
  // (TransparentCallArgsSafe, Tiefe-1-Rekursion mit Bremse). Belege:
  // HeidiSQL IfThen(EscapeString..)/Implode(' ', WithClauses)/UpperCase
  // (ObjType), Alcinoe ALIfThenA(<Literale>), mORMot JoinCsv(',', Felder).
  TRANSPARENT_HELPERS: array[0..12] of string = (
    'ifthen', 'alifthena', 'alifthenw', 'implode', 'join', 'joincsv',
    'uppercase', 'lowercase', 'trim', 'trimleft', 'trimright',
    'copy', 'stringreplace'
  );

{ ---- Heuristiken ---- }

class function TSQLInjectionDetector.HasNonLiteralPlus(
  const S: string): Boolean;
// Findet ein '+' welches NICHT zwischen zwei Stringliteralen steht.
//
//   'a'+'b'    -> reine Literal-Konkat, kein Risiko (False)
//   'a'+x      -> Variable-Konkat, Risiko (True)
//   x+'a'      -> Variable-Konkat, Risiko (True)
//   'a'+f()    -> Funktionsaufruf-Konkat, Risiko (True)
//
// Algorithmus: zeichenweise durch S, '+' nur ausserhalb von Stringliteralen
// melden, und dabei pruefen ob unmittelbar davor UND danach (ignorierend
// Whitespace) ein "'" steht. Wenn beide Seiten Quote -> reine Literal-Konkat
// (kein Risiko). Sonst Variable-Konkat -> Risiko.
var
  i, j     : Integer;
  inStr    : Boolean;
  c        : Char;
  prev, nxt: Char;
begin
  Result := False;
  inStr  := False;
  i := 1;
  while i <= Length(S) do
  begin
    c := S[i];
    if c = '''' then
    begin
      // Doppeltes '' innerhalb eines Strings = escaped Quote, weiter im String
      if inStr and (i < Length(S)) and (S[i + 1] = '''') then
      begin
        Inc(i, 2);
        Continue;
      end;
      inStr := not inStr;
    end
    else if (not inStr) and (c = '+') then
    begin
      // Pruefe Nachbarn (Whitespace ueberspringen)
      prev := #0;
      for j := i - 1 downto 1 do
        if S[j] > ' ' then begin prev := S[j]; Break; end;
      nxt := #0;
      for j := i + 1 to Length(S) do
        if S[j] > ' ' then begin nxt := S[j]; Break; end;

      // Beide Seiten Quote -> Literal-Konkat ueberspringen.
      // Sonst -> Variable-Konkat erkannt.
      if (prev <> '''') or (nxt <> '''') then
        Exit(True);
    end;
    Inc(i);
  end;
end;

function IsScreamingSnakeConst(const S: string): Boolean;
// SCREAMING_SNAKE_CASE-Bezeichner (TEST_TABLE_REFRESHABLE, MAX_ROWS) sind per
// Delphi-Konvention Compile-Zeit-Konstanten - kein extern beeinflussbarer Wert,
// also injection-sicher als Konkat-Term. Verlangt mind. einen Unterstrich +
// ausschliesslich Grossbuchstaben/Ziffern/Unterstriche + mind. einen Buchstaben.
// FP-Klasse 'constant-concat' (Real-World-FP-Audit 2026-07-10, EntGen-Tests).
var
  i : Integer;
  hasUnderscore, hasAlpha : Boolean;
begin
  Result := False;
  if Length(S) < 2 then Exit;
  hasUnderscore := False;
  hasAlpha      := False;
  for i := 1 to Length(S) do
    case S[i] of
      'A'..'Z': hasAlpha := True;
      '0'..'9': ;
      '_':      hasUnderscore := True;
    else
      Exit;  // Kleinbuchstabe/anderes Zeichen -> kein SCREAMING_SNAKE_CASE
    end;
  Result := hasUnderscore and hasAlpha;
end;

function IsWellKnownEolConst(const IdentLow: string): Boolean;
// RTL-/Konvention-EOL-Konstanten (System.sLineBreak, sCRLF, CRLF) sind Compile-
// Zeit-Zeilenumbruch-Strings - kein extern beeinflussbarer Wert -> injection-
// sicher als Konkat-Term ('SELECT ...' + sLineBreak + Indent + ...). Konservativ:
// nur eindeutige Namen; kurze 'cr'/'lf'/'eol' bewusst NICHT (koennten lokale
// Variablen sein). FP-Klasse 'eol-const-concat' (Recharakterisierung after30).
begin
  Result := (IdentLow = 'slinebreak') or (IdentLow = 'scrlf') or
            (IdentLow = 'crlf');
end;

class function TSQLInjectionDetector.IsSafeSqlHelperName(
  const NameLow: string): Boolean;
// Sanitizer-Namenskonvention (DMVC/mORMot): SAFE_CASTS (QuotedStr/QuotedSQL/...)
// bzw. quote*/escape*/get*forsql. NUR der NAME (nicht der volle Call) - fuer
// bare Calls und Member-Pfad-Endungen in AllConcatTermsSafe wiederverwendet.
//
// FP-Gate-Erweiterung (2026-07-31, 30%-Real-World-Audit, FP-Klasse
// 'escaped-at-source' - 11 von 24 Sample-Funden):
//   * 'esc'          - HeidiSQL-Kurzform des Escapers (tabletools esc(...)).
//   * al*quote*/     - Alcinoe-Konvention: ALQuotedStr/ALQuotedStrA sind die
//     al*escape*       ANSI-Pendants zu QuotedStr/EscapeString.
//   * *tostra        - Alcinoe-Zahl-/Wert-Casts (ALIntToStrA, ALFloatToStrA):
//                      Output ist eine Zahl bzw. ein fest formatierter Wert.
//   * get*sql        - Mapping-/Provider-Getter, die ein FERTIGES SQL-Fragment
//                      aus Compile-Zeit-Metadaten liefern (HeidiSQL
//                      SqlProvider.GetSql(qFuncCeil), DMVC GetTableNameForSQL).
//                      Erweitert die bisherige get*forsql-Regel.
// Bewusst NICHT per Contains('quote') o.ae. - 'UnquotedStr' waere das
// Gegenteil eines Sanitizers.
var
  s : string;
begin
  Result := False;
  if NameLow = '' then Exit;
  for s in SAFE_CASTS do
    if NameLow = s then Exit(True);
  if (NameLow = 'esc') or (NameLow = 'uinttostr') or (NameLow = 'inttohex') then
    Exit(True);
  Result := NameLow.StartsWith('quote')
         or NameLow.StartsWith('escape')
         or NameLow.StartsWith('alquote')
         or NameLow.StartsWith('alescape')
         or NameLow.EndsWith('tostra')
         or (NameLow.StartsWith('get') and NameLow.EndsWith('sql'));
end;

class function TSQLInjectionDetector.AllConcatTermsSafe(MethodNode: TAstNode;
  const RHS: string; ADepth: Integer): Boolean;
// Strippt alle String-Literale (mit ''-Escape-Handling) raus, dann an
// jedem '+' den nachfolgenden Token (Identifier/Whitespace) extrahieren.
// Wenn der Token entweder leer (Literal-Position) oder Aufruf einer
// safe-cast-Funktion ist -> sicher. Sonst (bare Identifier oder anderer
// Funktionsaufruf) -> unsicher.
//
// Beispiele:
//   ' WHERE ID=' + IntToStr(aID)            -> True
//   ' WHERE NAME=' + QuotedStr(s) + ' OR'   -> True
//   ' WHERE NAME=' + name                   -> False (bare Identifier)
//   ' WHERE NAME=' + Format('%s',[name])    -> False (kein safe-cast)
//   ' WHERE NAME=' + (Sender as TEdit).Text -> False (Klammergruppe)
//
// SAFE_CASTS steht seit 2026-07-05 im Unit-const-Block (auch von
// IsSafeSqlHelperCall genutzt).
var
  Stripped : string;
  i, j, p  : Integer;
  inStr    : Boolean;
  c        : Char;
  ident    : string;
  IdentOrig: string;
  isSafe   : Boolean;
  LastComp : string;
  PathOk   : Boolean;
  Depth    : Integer;
  TermStart: Integer;   // Start des Terms hinter '+' (fuer Empfaenger-Pfad)
  Builder  : Boolean;   // umgebende Routine hat Query-Builder-Rolle
  BuilderCls: Boolean;  // K2 2026-08-26: Klasse ist SQL-Klausel (*sqlclause*)
  PrevComp : string;    // vorletzte Pfad-Komponente (Metadaten-Empfaenger)
begin
  // FP-Gate (2026-07-31): Query-Builder-Rolle einmal pro Ausdruck bestimmen.
  Builder := IsSqlBuilderRoutine(MethodNode);
  // K2-Folgerunde 2026-08-26 (Klasse 'SQL-Klausel-Klasse'): eng getrennt
  // von der Builder-Rolle, gibt NUR bare Nicht-Parameter-Bezeichner frei.
  BuilderCls := IsSqlClauseClassRoutine(MethodNode);

  // 1) String-Literale durch Leerzeichen ersetzen (Position erhalten).
  //    '' innerhalb eines Strings ist Escape-Quote, weiter im String.
  Stripped := RHS;
  inStr := False;
  i := 1;
  while i <= Length(Stripped) do
  begin
    c := Stripped[i];
    if c = '''' then
    begin
      if inStr and (i < Length(Stripped)) and (Stripped[i + 1] = '''') then
      begin
        Stripped[i] := ' ';
        Stripped[i + 1] := ' ';
        Inc(i, 2);
        Continue;
      end;
      Stripped[i] := ' ';
      inStr := not inStr;
    end
    else if inStr then
      Stripped[i] := ' ';
    Inc(i);
  end;
  Stripped := Stripped.ToLower;

  // 2) An jedem '+' den nachfolgenden Token extrahieren und pruefen.
  i := 1;
  while i <= Length(Stripped) do
  begin
    if Stripped[i] = '+' then
    begin
      // Whitespace nach '+' skippen.
      j := i + 1;
      while (j <= Length(Stripped)) and (Stripped[j] <= ' ') do Inc(j);
      // Identifier extrahieren.
      p := j;
      while (j <= Length(Stripped)) and
            CharInSet(Stripped[j], ['a'..'z', 'A'..'Z', '_', '0'..'9']) do
        Inc(j);
      ident := LowerCase(Copy(Stripped, p, j - p));
      // Original-Case fuer die SCREAMING_SNAKE-Const-Heuristik (Stripped ist
      // positionsgleich zu RHS, nur ge-lowert / Literale geleert).
      IdentOrig := Copy(RHS, p, j - p);
      // Term-Anfang merken: das Empfaenger-Pfad-Gate (2026-07-31) braucht den
      // Pfad VOR dem Callee (lAR.SQLGenerator. ...).
      TermStart := p;
      if ident = '' then
      begin
        // Klammergruppe statt geblanktes Literal? Ein geblanktes
        // Literal laesst j auf Blank/Operator/Ende stehen, NIE auf
        // '(' (Voll-Review 2026-09-12, Blocker): '+ (Sender as
        // TEdit).Text' lief hier als 'Literal-Position' durch und
        // unterdrueckte den Fund - die Klammer der Standard-Cast-
        // Syntax schaltete den Detektor ab, waehrend '+ Edit1.Text'
        // ohne Klammern gemeldet wurde. Ist der balancierte
        // Klammerinhalt nach dem Blanken leer (verklammertes
        // Literal), bleibt die Position sicher; jeder andere Inhalt
        // ist ein hier nicht bewerteter Ausdruck -> konservativ
        // unsicher (bekannte Restgrenze: auch '+ (IntToStr(x))'
        // meldet - die verklammerte Form eines safe-casts ist im
        // Korpus kein gaengiges Idiom).
        if (j <= Length(Stripped)) and (Stripped[j] = '(') then
        begin
          Depth := 1;
          p := j + 1;
          while (p <= Length(Stripped)) and (Depth > 0) do
          begin
            if Stripped[p] = '(' then Inc(Depth)
            else if Stripped[p] = ')' then Dec(Depth);
            Inc(p);
          end;
          if Trim(Copy(Stripped, j + 1, p - j - 2)) <> '' then
            Exit(False);
          i := p;
          Continue;
        end;
        // Position war ein gestripptes Literal -> ok.
        Inc(i);
        Continue;
      end;
      // Identifier vorhanden - muss safe-cast-Funktionsaufruf sein.
      // Pflicht: '(' direkt nach (ggf. Whitespace) dem Identifier.
      while (j <= Length(Stripped)) and (Stripped[j] <= ' ') do Inc(j);
      // FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api - Member-
      // Pfad hinter '+', dessen LETZTE Komponente ein ORM-Schema-Metadatum
      // ist ('select rowid from ' + Table.SqlTableName, mormot.orm.sqlite3
      // TableMaxID; 'INSERT INTO ' + TableMap.fTableName, DMVC
      // SQLGenerators.MSSQL). Metadaten stammen aus Compile-Zeit-Mapping,
      // kein externer Input. Pfad ohne Metadaten-Endung bleibt unsicher.
      if (j <= Length(Stripped)) and CharInSet(Stripped[j], ['.', '^', '[']) then
      begin
        LastComp := ident;
        PrevComp := '';
        PathOk   := True;
        while (j <= Length(Stripped)) and PathOk do
        begin
          case Stripped[j] of
            '^':
              Inc(j);
            '.':
              begin
                Inc(j);
                p := j;
                while (j <= Length(Stripped)) and
                      CharInSet(Stripped[j], ['a'..'z', '0'..'9', '_']) do
                  Inc(j);
                if j = p then
                  PathOk := False // '.' ohne Identifier -> kein Member-Pfad
                else
                begin
                  PrevComp := LastComp;
                  LastComp := Copy(Stripped, p, j - p);
                end;
              end;
            '[':
              begin
                // Index-Zugriff: Inhalt irrelevant (der SELEKTIERTE Wert
                // bleibt das durch den Property-Namen bestimmte Metadatum),
                // nur balanciert konsumieren.
                Depth := 1;
                Inc(j);
                while (j <= Length(Stripped)) and (Depth > 0) do
                begin
                  if Stripped[j] = '[' then
                    Inc(Depth)
                  else if Stripped[j] = ']' then
                    Dec(Depth);
                  Inc(j);
                end;
                if Depth > 0 then
                  PathOk := False; // unbalanciert -> unklar, kein Gate
              end;
          else
            Break; // Pfad-Ende (Whitespace/Operator/Klammer)
          end;
        end;
        if PathOk and (IsOrmMetaIdent(LastComp)
                       or IsOrmMetaConventionName(LastComp, PrevComp)) then
        begin
          i := j; // Pfad (inkl. Index-Inhalt) ueberspringen
          Continue;
        end;
        // K2-Folgerunde 2026-08-26 (Klasse 'Quoted*-Property'): HeidiSQL
        // liefert gequotete Bezeichner als PROPERTY (DBObj.QuotedName/
        // .QuotedDatabase/.QuotedDbAndTableName/.QuotedColumn) - der Name
        // traegt die quote*-Konvention, nur die Klammern fehlen. Nur fuer
        // reine Member-Pfade OHNE folgendes '(' (der Getter quotet selbst);
        // ein CALL laeuft weiter ueber IsSafeSqlHelperName unten.
        if PathOk and LastComp.StartsWith('quoted')
           and ((j > Length(Stripped)) or (Stripped[j] <> '(')) then
        begin
          i := j;
          Continue;
        end;
        // Kein Metadaten-Pfad: wie vor 2026-07-05 zaehlt der FUEHRENDE
        // Identifier - const-derived-Gate (2026-07-04) bleibt fuer Formen
        // wie lVar[i] / lVar.ToLower einer Literal-Variablen erhalten.
        if PathOk and IsConstDerivedLocal(MethodNode, ident) then
        begin
          i := j;
          Continue;
        end;
        // FP-Gate (2026-07-31, FP-Klasse 'Konstanten/Metadaten'):
        // literal-array-local - 'SoundexValues[i1]' zeigt auf ein Array, das
        // in dieser Routine nur mit String-Literalen befuellt wurde. Der
        // '['-Vorfilter haelt den Assign-Walk aus allen reinen Member-Pfaden
        // raus (Perf).
        if PathOk and (Pos('[', Copy(Stripped, TermStart, j - TermStart)) > 0)
           and IsLiteralArrayLocal(MethodNode, ident) then
        begin
          i := j;
          Continue;
        end;
        // Recharakterisierung after30 (2026-07-12): Sanitizer-Helfer-CALL als
        // LETZTE Pfad-Komponente (Conn.QuoteIdent(x) / Obj.GetTableNameForSQL(..))
        // ist ebenso sicher wie ein barer Sanitizer-Call (unten) - der Helfer
        // escaped den Input. Pflicht: '(' folgt direkt -> Aufruf, keine Property.
        // TP-Risiko identisch zur bereits vertrauten bare-Call-Konvention.
        if PathOk and (j <= Length(Stripped)) and (Stripped[j] = '(')
           and IsSafeSqlHelperName(LastComp) then
        begin
          i := j;
          Continue;
        end;
        // FP-Gate (2026-07-31, FP-Klasse 'ORM/SQL-Generator-Code'):
        // Query-Builder-Rolle. Ein Member-CALL zaehlt als Mapping-Fragment,
        // wenn (a) der Empfaenger-Pfad auf einen SQL-Generator zeigt
        // (lAR.SQLGenerator.BuildSoftDeleteSetRestored(...), DMVC
        // MVCFramework.ActiveRecord) oder (b) die umgebende Routine selbst
        // die Builder-Rolle traegt (TMVCSQLGenerator.CreateSelectSQL) UND
        // der Callee nach Schema-/Mapping-Metadaten aussieht.
        // Pflicht bleibt das '(' - eine blosse Property (Obj.UserText) ist
        // weiterhin unsicher, damit echte Laufzeitdaten Fund bleiben.
        //
        // Verengung 2026-07-31 (Review-Fund 'Query-Builder-Rolle whitelistet
        // JEDEN baren Aufruf'): Zweig (b) verlangt jetzt IsMappingCalleeName,
        // und BEIDE Zweige sind gesperrt, sobald ein Routine-PARAMETER im
        // Argument steht - 'GetOrderSQL(const AFilter)' mit
        // '+ Obj.Fetch(AFilter)' ist genau die Kern-Injection der Regel.
        // K2-Folgerunde 2026-08-26 (Klasse 'RQL-Uebersetzer'): das
        // Parameter-Veto bleibt die Regel, aber ein UEBERSETZER-Callee
        // (CreateSQLWhereByRQL) PARST den Parameter statt ihn einzukleben -
        // sein Ergebnis ist erzeugtes SQL. Ausnahme gilt NUR in den beiden
        // Builder-Kontexten dieser Bedingung.
        if PathOk and (j <= Length(Stripped)) and (Stripped[j] = '(')
           and (IsSqlBuilderReceiver(Copy(Stripped, TermStart, j - TermStart))
                or (Builder and IsMappingCalleeName(LastComp)))
           and (not CallArgUsesRoutineParam(MethodNode, Stripped, j)
                or IsSqlTranslatorCalleeName(LastComp)) then
        begin
          i := j;
          Continue;
        end;
        Exit(False); // Member-Pfad ohne Metadaten-Endung -> unsicher
      end;
      if (j > Length(Stripped)) or (Stripped[j] <> '(') then
      begin
        // FP-Gate (2026-07-04): const-derived-variable - bare Identifier
        // ist doch sicher, wenn er in dieser Routine ausschliesslich aus
        // String-Literalen zugewiesen wird bzw. lokale Literal-Konstante
        // ist (geschlossene Wertemenge, kein externer Input erreichbar).
        // FP-Gate (2026-07-05): orm-sql-builder - ODER der Identifier ist
        // ein bares ORM-Schema-Metadatum (with-Scope: 'FROM ' + SqlTableName).
        // FP-Gate (Recharakterisierung after30 2026-07-13): ODER eine bekannte
        // EOL-Konstante (sLineBreak/CRLF) - Compile-Zeit-Zeilenumbruch, kein Input.
        // FP-Gate (2026-07-31, FP-Klasse 'escaped-at-source'): ODER die
        // Variable wird in dieser Routine ausschliesslich aus Sanitizer-
        // Aufrufen/Literalen gefuellt (HeidiSQL usermanager: UserHost :=
        // FConnection.EscapeString(...) + '@' + FConnection.EscapeString(...),
        // danach 'CREATE USER ' + UserHost). Ein Parameter ohne sichtbare
        // Zuweisung faellt NICHT darunter -> echter Fremd-Input bleibt Fund.
        // K2-Folgerunde 2026-08-26 (Klasse 'SQL-Klausel-Klasse'): in einer
        // *sqlclause*-Klasse (TALUpdateSQLClause.SQLText) sind bare
        // self-Felder (Table/Value/Where) die vom Entwickler gesetzte
        // Bauvorschrift - Routine-PARAMETER bleiben auch dort unsicher.
        if not (IsConstDerivedLocal(MethodNode, ident)
                or IsOrmMetaIdent(ident)
                or IsWellKnownEolConst(ident)
                or IsScreamingSnakeConst(IdentOrig)
                or IsSanitizerDerivedLocal(MethodNode, ident)
                or (BuilderCls
                    and not IdentIsRoutineParam(MethodNode, ident))) then
          Exit(False); // bare Identifier -> Variable, unsicher
        Inc(i);
        Continue;
      end;
      // SAFE_CASTS bzw. Schema-Sanitizer-Konvention (Get<X>ForSql / Quote<X> /
      // Escape<X>) - DMVC/mORMot Schema-Builder, kein User-Input-Concat. Seit
      // 2026-07-12 in IsSafeSqlHelperName zentralisiert (verhaltensidentisch,
      // auch vom Member-Pfad-Zweig oben genutzt).
      isSafe := IsSafeSqlHelperName(ident);
      // FP-Gate (2026-07-04): int-format-concat - Format(...) dessen Maske
      // nur Integer-Platzhalter (%d/%u/%x) traegt, kann nur Ziffern
      // erzeugen (DMVC PeopleModuleU: 'ORDER BY ... ' +
      // Format('ROWS %d to %d', [StartRec, EndRec])) -> injection-sicher.
      // Stripped ist positionsgleich zu RHS, j zeigt auf das '(' des Calls.
      if (not isSafe) and (ident = 'format') then
        isSafe := IsIntOnlyFormatArg(RHS, j);
      // FP-Gate (2026-07-31, FP-Klasse 'ORM/SQL-Generator-Code'): in einer
      // Query-Builder-Routine (TMVCSQLGenerator.CreateSelectSQL) liefern
      // MAPPING-Aufrufe Schema-Fragmente (TableFieldsDelimited) -
      // konstruktiv nicht parametrisierbar. Bare Bezeichner/Parameter der
      // Routine bleiben davon unberuehrt und unsicher.
      //
      // Verengung 2026-07-31 (Review-Fund 'Query-Builder-Rolle whitelistet
      // JEDEN baren Aufruf - Trim(AFilter) in einer Get*SQL-Routine ist
      // stumm'): frueher galt hier JEDER Aufruf als sicher, sobald die
      // Routine die Builder-Rolle trug. Jetzt zwei Pflichtbedingungen -
      // (1) der Callee sieht selbst nach Metadaten/Mapping aus, (2) im
      // Argument steht kein Routine-PARAMETER. Damit bleibt
      // 'SELECT ... note=' + Trim(AFilter) ein Error-Tier-Fund.
      if (not isSafe) and Builder and IsMappingCalleeName(ident)
         and (not CallArgUsesRoutineParam(MethodNode, Stripped, j)
              or IsSqlTranslatorCalleeName(ident)) then
        isSafe := True;
      // K2-Folgerunde 2026-08-26 (Klasse 'transparente Helfer'): IfThen/
      // Implode/Trim/UpperCase & Co. REICHEN die Sicherheit ihrer
      // Argumente durch - der Aufruf ist sicher, wenn ALLE Top-Level-
      // Argumente sicher sind (rekursiv mit Tiefenbremse; ein unsicheres
      // Argument erhaelt den Fund). HeidiSQL: 'REVOKE ... FROM '+UserHost
      // via IfThen(EscapeString..+..EscapeString) war die zweitgroesste
      // FP-Klasse des S2-Audits.
      if (not isSafe) and (ADepth < 2)
         and IsTransparentHelperName(ident) then
        isSafe := TransparentCallArgsSafe(MethodNode, RHS, Stripped, j, ADepth,
          ident.StartsWith('ifthen') or ident.StartsWith('alifthen'));
      if not isSafe then Exit(False); // andere Funktion -> unsicher
    end;
    Inc(i);
  end;
  Result := True;
end;

class function TSQLInjectionDetector.IsPureLiteralText(
  const S: string): Boolean;
// True wenn S nur aus String-Literalen, Char-Codes (#13 / #$1B), '+' und
// Whitespace besteht. Bezeichner, Aufrufe oder andere Operatoren -> False.
var
  i, L : Integer;
  c    : Char;
begin
  Result := False;
  L := Length(S);
  i := 1;
  while i <= L do
  begin
    c := S[i];
    if c = '''' then
    begin
      // String-Literal bis zum schliessenden Quote konsumieren ('' = Escape).
      Inc(i);
      while i <= L do
      begin
        if S[i] = '''' then
        begin
          if (i < L) and (S[i + 1] = '''') then
            Inc(i, 2)
          else
            Break;
        end
        else
          Inc(i);
      end;
      if i > L then Exit; // unterminiertes Literal -> unklar, kein Gate
      Inc(i);             // schliessendes Quote
    end
    else if c = '#' then
    begin
      Inc(i);
      if (i <= L) and (S[i] = '$') then Inc(i);
      while (i <= L) and CharInSet(S[i], ['0'..'9', 'a'..'f', 'A'..'F']) do
        Inc(i);
    end
    else if (c = '+') or (c <= ' ') then
      Inc(i)
    else
      Exit; // Bezeichner/Call/sonstiger Operator -> nicht rein literal
  end;
  Result := True;
end;

class function TSQLInjectionDetector.IsConstDerivedLocal(MethodNode: TAstNode;
  const IdentLow: string): Boolean;
// FP-Gate (2026-07-04): const-derived-variable (Real-World-Audit 3.1).
// Lokaler Definitions-Walk: sind ALLE Zuweisungen an den Bezeichner in
// dieser Routine reine Literal-Expressions (bzw. ist er eine lokale
// Konstante mit Literal-Wert), kann kein Angreifer den Wert beeinflussen
// -> die Konkatenation ist injection-sicher. Konservativ: eine einzige
// nicht-literale Zuweisung (oder gar keine sichtbare Definition, z.B.
// Parameter/Feld) schaltet das Gate ab.
var
  Nodes : TList<TAstNode>;
  N     : TAstNode;
  Sec   : TAstNode;
  i     : Integer;
  Found : Boolean;
  eqPos : Integer;
begin
  Result := False;
  if (MethodNode = nil) or (IdentLow = '') then Exit;
  Found := False;

  // 1) Lokale const-Deklaration mit Literal-Wert. Der Parser emittiert
  //    nkConstSection mit nkField-Kindern, TypeRef = 'TypeName=Wert' bzw.
  //    '=Wert' (s. ParseVarLikeSection / uFormatMismatch-Konsument).
  Nodes := MethodNode.FindAll(nkConstSection);
  try
    for Sec in Nodes do
      for i := 0 to Sec.Children.Count - 1 do
      begin
        N := Sec.Children[i];
        if N.Kind <> nkField then Continue;
        if not SameText(Trim(N.Name), IdentLow) then Continue;
        eqPos := Pos('=', N.TypeRef);
        if (eqPos > 0)
           and IsPureLiteralText(Copy(N.TypeRef, eqPos + 1, MaxInt)) then
          Found := True
        else
          Exit; // Konstante mit nicht-literalem/unbekanntem Wert
      end;
  finally
    Nodes.Free;
  end;

  // 2) Alle Zuweisungen an den Bezeichner muessen reine Literal-RHS sein
  //    (if/else ueber geschlossene Literalmenge zaehlt: jede Branch-
  //    Zuweisung ist ein eigener nkAssign-Knoten).
  Nodes := MethodNode.FindAll(nkAssign);
  try
    for N in Nodes do
    begin
      if not SameText(Trim(N.Name), IdentLow) then Continue;
      if not IsPureLiteralText(N.TypeRef) then
        Exit; // mind. eine nicht-literale Zuweisung -> Gate greift nicht
      Found := True;
    end;
  finally
    Nodes.Free;
  end;

  Result := Found;
end;

class function TSQLInjectionDetector.IsOrmMetaIdent(
  const IdentLow: string): Boolean;
// FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api - WHOLE-Name-
// Match gegen die enge Korpus-Liste ORM_META_IDENTS (s. const-Block).
var
  S : string;
begin
  Result := False;
  for S in ORM_META_IDENTS do
    if IdentLow = S then
      Exit(True);
end;

class function TSQLInjectionDetector.IsOrmMetaPath(
  const ElemLow: string): Boolean;
// FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api - Format-Argument
// als reiner Bezeichner-/Member-Pfad: fuehrender Identifier, danach nur
// '.'-Member, '^'-Deref und balancierte [..]-Indizes. Die LETZTE Komponente
// entscheidet (props.SqlTableName, BlobField^.NameUtf8,
// Model.TableProps[i].Props.SqlTableName). Alles andere (Calls, Operatoren,
// Whitespace auf Top-Level) -> False, Fund bleibt.
var
  i, L, p : Integer;
  Depth   : Integer;
  LastComp: string;
  PrevComp: string;   // K2 2026-08-26: Metadaten-Empfaenger (props/...)
begin
  Result := False;
  L := Length(ElemLow);
  if (L = 0) or not CharInSet(ElemLow[1], ['a'..'z', '_']) then Exit;
  i := 1;
  p := i;
  while (i <= L) and CharInSet(ElemLow[i], ['a'..'z', '0'..'9', '_']) do
    Inc(i);
  LastComp := Copy(ElemLow, p, i - p);
  PrevComp := '';
  while i <= L do
  begin
    case ElemLow[i] of
      '^':
        Inc(i);
      '.':
        begin
          Inc(i);
          p := i;
          while (i <= L) and
                CharInSet(ElemLow[i], ['a'..'z', '0'..'9', '_']) do
            Inc(i);
          if i = p then Exit; // '.' ohne Identifier -> kein Member-Pfad
          PrevComp := LastComp;
          LastComp := Copy(ElemLow, p, i - p);
        end;
      '[':
        begin
          // Index-Inhalt irrelevant (Property-Name bestimmt den Wert),
          // nur balanciert konsumieren.
          Depth := 1;
          Inc(i);
          while (i <= L) and (Depth > 0) do
          begin
            if ElemLow[i] = '[' then
              Inc(Depth)
            else if ElemLow[i] = ']' then
              Dec(Depth);
            Inc(i);
          end;
          if Depth > 0 then Exit; // unbalanciert -> unklar, kein Gate
        end;
    else
      Exit; // Operator/Call/Whitespace -> kein reiner Member-Pfad
    end;
  end;
  Result := IsOrmMetaIdent(LastComp)
         or IsOrmMetaConventionName(LastComp, PrevComp);
end;

class function TSQLInjectionDetector.IsSafeSqlHelperCall(
  const ElemLow: string): Boolean;
// FP-Gate (2026-07-05): sql-builder-api - Format-Argument ist KOMPLETT ein
// Aufruf eines Quoting-/Escape-/Cast-Helfers, z.B. DMVC SQLGenerators
// Format('SELECT %s.NEXTVAL...', [GetFieldNameForSQL(SequenceName), ...]).
// Der Helfer sanitisiert beliebigen Input -> Argumentinhalt irrelevant
// (gleiche Konvention wie fuer Konkat-Terme in AllConcatTermsSafe:
// SAFE_CASTS bzw. quote*/escape*/get*forsql).
var
  i, L, j : Integer;
  Depth   : Integer;
  InStr   : Boolean;
  ident   : string;
begin
  Result := False;
  L := Length(ElemLow);
  i := 1;
  while (i <= L) and CharInSet(ElemLow[i], ['a'..'z', '0'..'9', '_']) do
    Inc(i);
  ident := Copy(ElemLow, 1, i - 1);
  if (ident = '') or (i > L) or (ElemLow[i] <> '(')
     or (ElemLow[L] <> ')') then
    Exit;
  // Review-Fix (2026-07-05, tp-loss): die schliessende Klammer am Element-
  // Ende muss die des HELFER-Aufrufs sein. Ohne Balance-Check galt auch
  // 'quotedstr(a) + userinput + inttostr(b)' als komplett-safe, weil das
  // Element mit 'quotedstr(' beginnt und zufaellig auf ')' endet.
  // Depth-Scan (string-aware): faellt die Tiefe VOR dem letzten Zeichen
  // auf 0, folgt nach dem Helfer-Call noch etwas -> kein reiner Call.
  Depth := 0;
  InStr := False;
  for j := i to L do
  begin
    if ElemLow[j] = '''' then InStr := not InStr;
    if InStr then Continue;
    if ElemLow[j] = '(' then Inc(Depth)
    else if ElemLow[j] = ')' then
    begin
      Dec(Depth);
      if (Depth = 0) and (j < L) then Exit;   // Call endet vor Element-Ende
    end;
  end;
  if Depth <> 0 then Exit;                    // unbalanciert -> nicht safe
  // 2026-07-31: die Konventions-Pruefung war hier byte-gleich dupliziert.
  // Jetzt ueber IsSafeSqlHelperName - eine Quelle, und die Sanitizer-
  // Erweiterungen (esc/alquote*/*tostra/get*sql) gelten auch fuer
  // Format-Argumente.
  Result := IsSafeSqlHelperName(ident);
end;

function IsPlainIdentLow(const S: string): Boolean;
// True wenn S ein reiner Bezeichner ist (a..z, 0..9, _) - kein Pfad, kein
// Aufruf, kein Operator. Hilfsfunktion der 2026-07-31-Gates.
var
  i : Integer;
begin
  Result := False;
  if S = '' then Exit;
  if not CharInSet(S[1], ['a'..'z', '_']) then Exit;
  for i := 2 to Length(S) do
    if not CharInSet(S[i], ['a'..'z', '0'..'9', '_']) then Exit;
  Result := True;
end;

function IsPlainMemberPrefix(const S: string): Boolean;
// True wenn S ein reiner Member-Pfad-PRAEFIX ist ('fconnection.',
// 'lar.sqlgenerator.', 'model.tableprops[i].'): nur Bezeichner-Zeichen,
// '.', '^' und balancierte Indizes, und er endet auf '.'. Damit ist
// sichergestellt, dass vor dem Callee kein Operator/Ausdruck steht.
var
  i, Depth : Integer;
begin
  Result := False;
  if (S = '') or (S[Length(S)] <> '.') then Exit;
  Depth := 0;
  for i := 1 to Length(S) do
  begin
    case S[i] of
      'a'..'z', '0'..'9', '_', '.', '^': ;
      '[': Inc(Depth);
      ']': Dec(Depth);
    else
      Exit;
    end;
    if Depth < 0 then Exit;
  end;
  Result := Depth = 0;
end;

class function TSQLInjectionDetector.IsSanitizerCallTerm(
  const TermLow: string): Boolean;
// FP-Gate (2026-07-31, FP-Klasse 'escaped-at-source'): der ganze Term ist ein
// Sanitizer-AUFRUF, auch mit Empfaenger-Pfad - FConnection.EscapeString(x),
// DBObj.Connection.QuoteIdent(y), esc(z). Bedingungen: Term endet auf ')',
// die Klammer-Tiefe faellt erst am Term-ENDE auf 0 (sonst folgt nach dem Call
// noch ein Ausdruck), das Praefix vor dem Callee ist ein reiner Member-Pfad
// und der Callee traegt die Sanitizer-Konvention.
var
  L, p, q, k, Depth : Integer;
  InStr             : Boolean;
  Callee, Prefix    : string;
begin
  Result := False;
  L := Length(TermLow);
  if (L < 3) or (TermLow[L] <> ')') then Exit;
  p := Pos('(', TermLow);
  if p < 2 then Exit;

  Depth := 0;
  InStr := False;
  for k := p to L do
  begin
    if TermLow[k] = '''' then InStr := not InStr;
    if InStr then Continue;
    if TermLow[k] = '(' then
      Inc(Depth)
    else if TermLow[k] = ')' then
    begin
      Dec(Depth);
      if (Depth = 0) and (k < L) then Exit;  // Call endet vor Term-Ende
    end;
  end;
  if Depth <> 0 then Exit;

  q := p - 1;
  while (q >= 1) and CharInSet(TermLow[q], ['a'..'z', '0'..'9', '_']) do Dec(q);
  Callee := Copy(TermLow, q + 1, p - 1 - q);
  if Callee = '' then Exit;
  Prefix := Copy(TermLow, 1, q);
  if (Prefix <> '') and not IsPlainMemberPrefix(Prefix) then Exit;
  Result := IsSafeSqlHelperName(Callee);
end;

threadvar
  // Reentranz-Bremse fuer IsTransparentHelperTerm: der Term-Walk laeuft
  // ueber IsSanitizerDerivedLocal wieder in TermOk hinein (A := IfThen(_,B),
  // B := IfThen(_,A) waere sonst endlos). threadvar wegen Parallel-Scan.
  // MUSS vor IsSanitizedExpr stehen - TermOk liest sie (dcc64 E2003,
  // Nutzer-Build 2026-08-26).
  GTransparentTermDepth: Integer;

class function TSQLInjectionDetector.IsSanitizedExpr(MethodNode: TAstNode;
  const Expr, SelfIdentLow: string): Boolean;
// FP-Gate (2026-07-31): zerlegt Expr an den '+' der OBERSTEN Ebene (ausserhalb
// von Stringliteralen und Klammern/Indizes) und prueft jeden Term. Anders als
// AllConcatTermsSafe wird auch der FUEHRENDE Term geprueft - hier geht es um
// die Frage 'ist der WERT der Variablen sauber', nicht 'ist die Konkatenation
// an dieser Stelle sauber'. Rekursionsfrei (bare Bezeichner nur ueber die
// nicht-rekursiven Gates), damit x := x + y keine Endlosschleife baut.
var
  i, L, Depth, Start : Integer;
  InStr              : Boolean;
  c                  : Char;

  function TermOk(const RawTerm: string): Boolean;
  var
    T, TLow : string;
  begin
    Result := True;
    T := Trim(RawTerm);
    if T = '' then Exit;
    TLow := T.ToLower;
    if IsPureLiteralText(T) then Exit;
    // Selbst-Akkumulation: sqlCols := sqlCols + QuoteIdent(x)
    if (SelfIdentLow <> '') and (TLow = SelfIdentLow) then Exit;
    if IsSanitizerCallTerm(TLow) then Exit;
    if IsOrmMetaPath(TLow) then Exit;
    if IsScreamingSnakeConst(T) then Exit;
    if IsWellKnownEolConst(TLow) then Exit;
    if IsPlainIdentLow(TLow) and IsConstDerivedLocal(MethodNode, TLow) then Exit;
    // rw10-Nachverdrahtung (Phase 2, 2026-08-26): dieselben Konventionen
    // wie im Konkat-Pfad auch hier, wo die SICHERHEIT DER ZUWEISUNG
    // entschieden wird (UserHost := IfThen(EscapeString.., ..)). Die
    // threadvar-Bremse verhindert Endlos-Walks ueber wechselseitig
    // zugewiesene Locals; Tiefe 2 deckt den Audit-Bestand.
    if IsQuotedPropertyPathLow(TLow) then Exit;
    if GTransparentTermDepth < 2 then
    begin
      Inc(GTransparentTermDepth);
      try
        if IsTransparentHelperTerm(MethodNode, T) then Exit;
      finally
        Dec(GTransparentTermDepth);
      end;
    end;
    Result := False;
  end;

begin
  Result := False;
  L := Length(Expr);
  if L = 0 then Exit;
  Depth := 0;
  InStr := False;
  Start := 1;
  for i := 1 to L do
  begin
    c := Expr[i];
    if InStr then
    begin
      // Verdoppeltes Apostroph: erstes schliesst, zweites oeffnet wieder -
      // fuer die Term-Trennung unschaedlich.
      if c = '''' then InStr := False;
      Continue;
    end;
    case c of
      '''': InStr := True;
      '(', '[': Inc(Depth);
      ')', ']': Dec(Depth);
      '+':
        if Depth = 0 then
        begin
          if not TermOk(Copy(Expr, Start, i - Start)) then Exit;
          Start := i + 1;
        end;
    end;
  end;
  Result := TermOk(Copy(Expr, Start, L - Start + 1));
end;

class function TSQLInjectionDetector.IsSanitizerDerivedLocal(
  MethodNode: TAstNode; const IdentLow: string): Boolean;
// FP-Gate (2026-07-31, FP-Klasse 'escaped-at-source'): alle Zuweisungen an
// IdentLow in dieser Routine bestehen nur aus sicheren Operanden. Konservativ:
// KEINE sichtbare Zuweisung (Parameter, Feld, Property) -> False, der Fund
// bleibt. Eine einzige unsichere Zuweisung schaltet das Gate ab.
var
  Nodes : TList<TAstNode>;
  N     : TAstNode;
  Found : Boolean;
begin
  Result := False;
  if (MethodNode = nil) or (IdentLow = '') then Exit;
  Found := False;
  Nodes := MethodNode.FindAll(nkAssign);
  try
    for N in Nodes do
    begin
      if not SameText(Trim(N.Name), IdentLow) then Continue;
      if not IsSanitizedExpr(MethodNode, N.TypeRef, IdentLow) then Exit;
      Found := True;
    end;
  finally
    Nodes.Free;
  end;
  Result := Found;
end;

class function TSQLInjectionDetector.IsLiteralArrayLocal(MethodNode: TAstNode;
  const BaseIdentLow: string): Boolean;
// FP-Gate (2026-07-31, FP-Klasse 'Konstanten/Metadaten'): das Array wird in
// dieser Routine ausschliesslich mit String-/Zahl-Literalen befuellt
// (SoundexValues[0] := 'bonjour'; ...). Eine einzige nicht-literale
// Element-Zuweisung ODER eine nicht-literale Ganz-Array-Zuweisung schaltet
// das Gate ab. Ohne jede sichtbare Zuweisung -> False (Fund bleibt).
var
  Nodes   : TList<TAstNode>;
  N       : TAstNode;
  NameLow : string;
  Found   : Boolean;
begin
  Result := False;
  if (MethodNode = nil) or (BaseIdentLow = '') then Exit;
  Found := False;
  Nodes := MethodNode.FindAll(nkAssign);
  try
    for N in Nodes do
    begin
      NameLow := Trim(N.Name).ToLower;
      if (NameLow <> BaseIdentLow)
         and not NameLow.StartsWith(BaseIdentLow + '[') then Continue;
      if not IsPureLiteralText(N.TypeRef) then Exit;
      Found := True;
    end;
  finally
    Nodes.Free;
  end;
  Result := Found;
end;

class function TSQLInjectionDetector.IsSqlBuilderRoutine(
  MethodNode: TAstNode): Boolean;
// FP-Gate (2026-07-31, FP-Klasse 'ORM/SQL-Generator-Code'): der Generator,
// der parametrisierte Queries BAUT, wurde selbst als Injection gemeldet
// (DMVC TMVCSQLGenerator.CreateSelectSQL: 'SELECT ' +
// TableFieldsDelimited(Map,...) + ' FROM ' + GetTableNameForSQL(TableName)).
// Rollen-Erkennung ueber den (ggf. qualifizierten) Routine-Namen. Bewusst
// eng: nur *SQLGenerator*/*QueryBuilder*/*SqlBuilder* bzw. die
// Create/Build/Make/Compose/Gen/Get...SQL-Namenskonvention.
var
  NameLow, LastComp : string;
  p                 : Integer;
begin
  Result := False;
  if MethodNode = nil then Exit;
  NameLow := MethodNode.Name.ToLower;
  if NameLow = '' then Exit;
  if (Pos('sqlgenerator', NameLow) > 0) or (Pos('querybuilder', NameLow) > 0)
     or (Pos('sqlbuilder', NameLow) > 0) then Exit(True);
  p := LastDelimiter('.', NameLow);
  if p > 0 then
    LastComp := Copy(NameLow, p + 1, MaxInt)
  else
    LastComp := NameLow;
  Result := LastComp.EndsWith('sql')
        and (LastComp.StartsWith('create') or LastComp.StartsWith('build')
          or LastComp.StartsWith('make')   or LastComp.StartsWith('compose')
          or LastComp.StartsWith('gen')    or LastComp.StartsWith('get'));
end;

class function TSQLInjectionDetector.IsSqlBuilderReceiver(
  const PathLow: string): Boolean;
// FP-Gate (2026-07-31): der Empfaenger-Pfad eines Member-Calls zeigt auf einen
// SQL-Generator (DMVC lAR.SQLGenerator.BuildSoftDeleteSetRestored(...)). Der
// Rueckgabewert solcher Aufrufe ist ein Mapping-Fragment, kein Fremd-Input.
begin
  Result := (Pos('sqlgenerator', PathLow) > 0)
         or (Pos('querybuilder', PathLow) > 0)
         or (Pos('sqlbuilder', PathLow) > 0);
end;

class function TSQLInjectionDetector.IsMappingCalleeName(
  const NameLow: string): Boolean;
// Verengung 2026-07-31 (Review-Fund 'Query-Builder-Rolle whitelistet JEDEN
// baren Aufruf: in einer Get*SQL-Routine wird + Trim(AFilter) stumm'):
// Die Builder-Rolle darf nur Callees freigeben, deren NAME selbst nach
// Schema-/Mapping-Metadaten aussieht. Positive Belege aus dem Korpus:
// TableFieldsDelimited, GetTableNameForSQL, FieldsForInsert, ColumnList,
// SqlFragmentFor, MapToSql. Negativ und damit weiterhin Fund: Trim, Copy,
// VarToStr, Normalize - beliebige Wrapper um Fremd-Input.
//
// Ausgenommen bleiben Laufzeit-DATEN-Zugriffe, deren Name zwar 'field'/
// 'name' traegt, deren Rueckgabewert aber ein Zeilen-/Eingabewert der
// Datenbank ist (Query.FieldByName('n').AsString, FindField(..),
// FieldValues[..]). Ohne diese Ausnahme liesse ausgerechnet die Verengung
// den zweiten im Review genannten Injection-Vektor durch.
const
  MAPPING_TOKENS : array[0..5] of string = (
    'table', 'field', 'column', 'map', 'sql', 'name');
  DATA_ACCESSORS : array[0..3] of string = (
    'byname', 'bynumber', 'findfield', 'fieldvalues');
var
  s : string;
begin
  Result := False;
  if NameLow = '' then Exit;
  for s in DATA_ACCESSORS do
    if Pos(s, NameLow) > 0 then Exit;
  for s in MAPPING_TOKENS do
    if Pos(s, NameLow) > 0 then Exit(True);
end;

class function TSQLInjectionDetector.IsOrmMetaConventionName(
  const LastLow, PrevLow: string): Boolean;
// K2-Folgerunde 2026-08-26: Konventions-Regel statt Listenpflege. Die
// Audit-Belege (mormot.orm.core 9204ff SqlTableSimpleFieldsNoRowID/
// fFtsWithoutContentFields, orm.sqlite3 RecordVersionField.Name,
// TableSimpleFieldsNoRowID) fielen alle durch die enge Positivliste.
// BEWUSST NICHT dabei: blosse '*fields'-Endung (Dataset.Fields ist ein
// LAUFZEIT-Datencontainer) und '*name' allein (User.Name ist Eingabe) -
// 'name' zaehlt nur hinter einem *field/*fields-Empfaenger.
begin
  Result :=
    LastLow.StartsWith('sqltable')
    or LastLow.StartsWith('tablesimplefields')
    or LastLow.EndsWith('tablename')
    or LastLow.EndsWith('fieldname')
    or LastLow.EndsWith('fieldnames')
    or ((LastLow = 'name') and
        (PrevLow.EndsWith('field') or PrevLow.EndsWith('fields')))
    or (PrevLow = 'props') or (PrevLow = 'ormprops')
    or (PrevLow = 'tableprops') or (PrevLow = 'ftablemap');
end;

class function TSQLInjectionDetector.IsSqlTranslatorCalleeName(
  const NameLow: string): Boolean;
// K2-Folgerunde 2026-08-26: das Parameter-Veto (CallArgUsesRoutineParam)
// kann 'Parameter wird eingeklebt' nicht von 'Parameter wird GEPARST'
// unterscheiden - DMVC CreateSQLWhereByRQL(RQL, ...) uebersetzt RQL per
// Compiler (GetRQLParser.Execute), der Rueckgabewert ist ERZEUGTES SQL.
// Diese Namen duerfen das Veto in Builder-Kontexten aufheben; Trim/Copy/
// Fetch u.ae. matchen nicht und bleiben Fund (Verengung 2026-07-31).
begin
  Result :=
    NameLow.EndsWith('byrql') or NameLow.EndsWith('bysql')
    or NameLow.StartsWith('compile') or NameLow.StartsWith('parse')
    or NameLow.StartsWith('build')
    or (NameLow.StartsWith('create') and NameLow.EndsWith('sql'));
end;

class function TSQLInjectionDetector.IsTransparentHelperName(
  const NameLow: string): Boolean;
var
  S : string;
begin
  Result := False;
  for S in TRANSPARENT_HELPERS do
    if NameLow = S then Exit(True);
end;

class function TSQLInjectionDetector.TransparentCallArgsSafe(
  MethodNode: TAstNode; const RHS, Stripped: string;
  OpenParen, ADepth: Integer; ASkipFirst: Boolean): Boolean;
// Top-Level-Argumente des Helfers bestimmen (Stripped ist literal-geblankt
// und positionsgleich zu RHS -> reine Klammer-/Komma-Zaehlung) und jedes
// als eigenen Konkat-Ausdruck bewerten. Der '''_''+'-Praefix zwingt die
// Term-Schleife, auch den ERSTEN Term des Arguments zu pruefen (die
// Schleife prueft nur Tokens HINTER einem '+'). Ein unsicheres Argument
// -> False, der Fund bleibt.
var
  L, k, Depth, ArgStart : Integer;
  Part : string;

  function PartSafe(AFrom, ATo: Integer): Boolean;
  begin
    if ASkipFirst then
    begin
      // Boolean-Bedingung von IfThen/ALIfThen*: waehlt nur den Zweig,
      // ihr Wert erreicht den String nie.
      ASkipFirst := False;
      Exit(True);
    end;
    Part := Trim(Copy(RHS, AFrom, ATo - AFrom + 1));
    if Part = '' then Exit(True);
    Result := AllConcatTermsSafe(MethodNode, '''_'' + ' + Part, ADepth + 1);
  end;

begin
  Result := False;
  L := Length(Stripped);
  if (OpenParen < 1) or (OpenParen > L) or (Stripped[OpenParen] <> '(') then
    Exit;
  Depth    := 0;
  ArgStart := OpenParen + 1;
  for k := OpenParen to L do
  begin
    case Stripped[k] of
      '(', '[': Inc(Depth);
      ')', ']':
        begin
          Dec(Depth);
          if Depth = 0 then
            Exit(PartSafe(ArgStart, k - 1));   // letztes Argument
        end;
      ',':
        if Depth = 1 then
        begin
          if not PartSafe(ArgStart, k - 1) then Exit(False);
          ArgStart := k + 1;
        end;
    end;
  end;
  // unbalanciert -> kein Gate (Fund bleibt)
end;

class function TSQLInjectionDetector.IsQuotedPropertyPathLow(
  const TLow: string): Boolean;
// Reiner Member-Pfad (mind. ein '.'), dessen LETZTE Komponente die
// quote*-Konvention traegt und der KEIN Call ist (DBObj.QuotedName).
// Spiegel des Quoted-Gates in AllConcatTermsSafe fuer den Term-Walk.
var
  i, L, p  : Integer;
  Depth    : Integer;
  LastComp : string;
  Dots     : Integer;
begin
  Result := False;
  L := Length(TLow);
  if (L = 0) or not CharInSet(TLow[1], ['a'..'z', '_']) then Exit;
  i := 1; p := 1; Dots := 0;
  while (i <= L) and CharInSet(TLow[i], ['a'..'z', '0'..'9', '_']) do Inc(i);
  LastComp := Copy(TLow, p, i - p);
  while i <= L do
  begin
    case TLow[i] of
      '^': Inc(i);
      '.':
        begin
          Inc(i); p := i; Inc(Dots);
          while (i <= L) and CharInSet(TLow[i], ['a'..'z', '0'..'9', '_']) do
            Inc(i);
          if i = p then Exit;
          LastComp := Copy(TLow, p, i - p);
        end;
      '[':
        begin
          Depth := 1; Inc(i);
          while (i <= L) and (Depth > 0) do
          begin
            if TLow[i] = '[' then Inc(Depth)
            else if TLow[i] = ']' then Dec(Depth);
            Inc(i);
          end;
          if Depth > 0 then Exit;
        end;
    else
      Exit; // Call/Operator/Whitespace -> kein reiner Pfad
    end;
  end;
  Result := (Dots > 0) and LastComp.StartsWith('quoted');
end;

class function TSQLInjectionDetector.IsTransparentHelperTerm(
  MethodNode: TAstNode; const Term: string): Boolean;
// Term ist KOMPLETT ein Aufruf eines transparenten Helfers, dessen
// Argumente alle sicher sind. Position/Struktur ueber die positions-
// erhaltend geblankte Fassung, Inhalte aus dem Original.
var
  TStr    : string;
  Blank   : string;
  i, L    : Integer;
  ident   : string;
begin
  Result := False;
  TStr := Trim(Term);
  L := Length(TStr);
  if (L < 4) or (TStr[L] <> ')') then Exit;
  Blank := TDetectorUtils.BlankStringLiterals(TStr).ToLower;
  i := 1;
  while (i <= L) and CharInSet(Blank[i], ['a'..'z', '0'..'9', '_']) do Inc(i);
  ident := Copy(Blank, 1, i - 1);
  if (ident = '') or (i > L) or (Blank[i] <> '(') then Exit;
  if not IsTransparentHelperName(ident) then Exit;
  Result := TransparentCallArgsSafe(MethodNode, TStr, Blank, i, 0,
    ident.StartsWith('ifthen') or ident.StartsWith('alifthen'));
end;

class function TSQLInjectionDetector.IsSqlClauseClassRoutine(
  MethodNode: TAstNode): Boolean;
begin
  Result := (MethodNode <> nil) and
            (Pos('sqlclause', MethodNode.Name.ToLower) > 0);
end;

class function TSQLInjectionDetector.IdentIsRoutineParam(
  MethodNode: TAstNode; const IdentLow: string): Boolean;
// Wie der Parameter-Abgleich in CallArgUsesRoutineParam, nur fuer einen
// EINZELNEN Bezeichner (bare-Feld-Freigabe der Klausel-Klassen darf nie
// einen Routine-Parameter erfassen).
var
  Lst     : TList<TAstNode>;
  N       : TAstNode;
  NameLow : string;
begin
  Result := False;
  if (MethodNode = nil) or (IdentLow = '') then Exit;
  Lst := MethodNode.FindAll(nkParam);
  try
    for N in Lst do
    begin
      NameLow := N.Name.ToLower;
      for var Mod_ in ['out ', 'var ', 'const '] do
        if NameLow.StartsWith(Mod_) then
          NameLow := Copy(NameLow, Length(Mod_) + 1, MaxInt);
      if Trim(NameLow) = IdentLow then Exit(True);
    end;
  finally
    Lst.Free;
  end;
end;

class function TSQLInjectionDetector.ExecCallSqlArgIsPureLiteral(
  const CallName: string): Boolean;
// K2-Folgerunde 2026-08-26 (Klasse 'Konkat im Parameter-Array', DMVC
// StreamedArrayWriterConfigU): LConn.ExecSQL('INSERT ... VALUES(?,?,?)',
// [FIRST[Random(10)] + ' ' + LAST[..], ...]) - der SQL-Text ist rein
// literal, das '+' liegt im GEBUNDENEN Werte-Array. Bedingungen: nach
// einer bekannten Exec-Methode folgt als ERSTES Argument reiner
// Literaltext, und das naechste Top-Level-Argument beginnt mit '['
// (Array-Bindung). Positionsarbeit auf BlankStringLiterals (erhaltend).
var
  Blank    : string;
  Kw       : string;
  p, q, L  : Integer;
  Depth    : Integer;
  FirstArg : string;
begin
  Result := False;
  Blank := TDetectorUtils.BlankStringLiterals(CallName).ToLower;
  L := Length(Blank);
  for Kw in SQL_CALL_METHODS do
  begin
    p := Pos(Kw, Blank);
    while p > 0 do
    begin
      // linke Wortgrenze (dieselbe Regel wie ContainsWholeWordLower)
      if (p = 1) or not CharInSet(Blank[p - 1],
        ['a'..'z', '0'..'9', '_']) then
      begin
        q := p + Length(Kw) - 1;          // Position des '(' im Pattern
        if (q <= L) and (Blank[q] = '(') then
        begin
          Depth := 0;
          for var k := q to L do
          begin
            case Blank[k] of
              '(', '[': Inc(Depth);
              ')', ']':
                begin
                  Dec(Depth);
                  if Depth = 0 then Exit;   // nur EIN Argument -> kein Gate
                end;
              ',':
                if Depth = 1 then
                begin
                  FirstArg := Trim(Copy(CallName, q + 1, k - q - 1));
                  // naechstes Argument muss die [..]-Bindung sein
                  var r := k + 1;
                  while (r <= L) and (Blank[r] <= ' ') do Inc(r);
                  if (r <= L) and (Blank[r] = '[') and
                     IsPureLiteralText(FirstArg) then
                    Exit(True);
                  Break;                    // erstes ',' entscheidet
                end;
            end;
          end;
        end;
      end;
      p := PosEx(Kw, Blank, p + 1);
    end;
  end;
end;

class function TSQLInjectionDetector.CallArgUsesRoutineParam(
  MethodNode: TAstNode; const S: string; OpenParen: Integer): Boolean;
// Verengung 2026-07-31 (derselbe Review-Fund): True wenn im Klammerinhalt
// des Aufrufs, dessen oeffnende Klammer in S an OpenParen steht, ein
// Bezeichner vorkommt, der als PARAMETER der Routine deklariert ist. Ein
// solcher Term darf NIE ueber die Builder-Rolle freigegeben werden - der
// Parameter ist genau der Fremd-Input, den SCA003 meldet.
//
// S ist die literal-geleerte, ge-lowerte Fassung des RHS (AllConcatTermsSafe
// Schritt 1), deshalb reicht eine reine Klammerzaehlung ohne String-State.
// Konservativ: unbalanciert -> True (Gate aus, Fund bleibt); JEDER Bezeichner
// im Argumenttext zaehlt, auch Komponenten eines Member-Pfads.
var
  Lst            : TList<TAstNode>;
  N              : TAstNode;
  NameLow, Ident : string;
  k, p, L, Depth, ArgEnd : Integer;
begin
  Result := False;
  if (MethodNode = nil) or (OpenParen < 1) or (OpenParen > Length(S))
     or (S[OpenParen] <> '(') then Exit;

  // 1) Argument-Bereich balanciert bestimmen.
  L      := Length(S);
  Depth  := 0;
  ArgEnd := 0;
  for k := OpenParen to L do
  begin
    if S[k] = '(' then
      Inc(Depth)
    else if S[k] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        ArgEnd := k - 1;
        Break;
      end;
    end;
  end;
  if ArgEnd = 0 then Exit(True);         // unbalanciert -> kein Gate
  if ArgEnd < OpenParen + 1 then Exit;   // leere Argumentliste

  // 2) Jeden Bezeichner im Argumenttext gegen die Parameter-Deklarationen
  //    pruefen. nkParam.Name traegt den Modifier als Praefix ('const afilter',
  //    s. uParser2.ParseMethodSignature) - deshalb abstreifen.
  Lst := MethodNode.FindAll(nkParam);
  try
    if Lst.Count = 0 then Exit;
    k := OpenParen + 1;
    while k <= ArgEnd do
    begin
      if CharInSet(S[k], ['a'..'z', '_']) then
      begin
        p := k;
        while (k <= ArgEnd) and CharInSet(S[k], ['a'..'z', '0'..'9', '_']) do
          Inc(k);
        Ident := Copy(S, p, k - p);
        for N in Lst do
        begin
          NameLow := N.Name.ToLower;
          for var Mod_ in ['out ', 'var ', 'const '] do
            if NameLow.StartsWith(Mod_) then
              NameLow := Copy(NameLow, Length(Mod_) + 1, MaxInt);
          if Trim(NameLow) = Ident then Exit(True);
        end;
      end
      else
        Inc(k);
    end;
  finally
    Lst.Free;
  end;
end;

class function TSQLInjectionDetector.IsIntFormatMask(
  const Mask: string): Boolean;
// FP-Gate (2026-07-04): int-format-concat - Maske mit ausschliesslich
// %d/%u/%x-Platzhaltern (inkl. Index-/Breiten-/Praezisions-Spezifikation)
// kann nur Ziffern/Hex-Ziffern erzeugen. '%%' ist Escape (fixes '%').
// Bare '%' (mORMot FormatUtf8-Generic) oder %s/%f/%g etc. -> False.
var
  i, L : Integer;
begin
  Result := False;
  L := Length(Mask);
  i := 1;
  while i <= L do
  begin
    if Mask[i] = '%' then
    begin
      Inc(i);
      if i > L then Exit; // '%' am Maskenende -> unklar
      if Mask[i] = '%' then
      begin
        Inc(i);
        Continue; // '%%' -> literales Prozentzeichen
      end;
      // Index/Breite/Praezision: [0-9 : - . *]
      while (i <= L) and CharInSet(Mask[i], ['0'..'9', ':', '-', '.', '*']) do
        Inc(i);
      if i > L then Exit;
      if not CharInSet(Mask[i], ['d', 'D', 'u', 'U', 'x', 'X']) then Exit;
      Inc(i);
    end
    else
      Inc(i);
  end;
  Result := True;
end;

class function TSQLInjectionDetector.IsIntOnlyFormatArg(const RHS: string;
  OpenParen: Integer): Boolean;
// Sammelt das ERSTE Argument des Format-Aufrufs (Literal-Konkat-Kette) ab
// der oeffnenden Klammer ein und prueft es via IsIntFormatMask. Sobald ein
// Nicht-Literal-Anteil (Variable, Call) in der Maske steckt, ist sie nicht
// statisch bekannt -> False (konservativ, Fund bleibt).
var
  i     : Integer;
  inStr : Boolean;
  Mask  : string;
  c     : Char;
begin
  Result := False;
  if (OpenParen < 1) or (OpenParen > Length(RHS))
     or (RHS[OpenParen] <> '(') then Exit;
  Mask  := '';
  inStr := False;
  i := OpenParen + 1;
  while i <= Length(RHS) do
  begin
    c := RHS[i];
    if inStr then
    begin
      if c = '''' then
      begin
        if (i < Length(RHS)) and (RHS[i + 1] = '''') then
        begin
          // Kurz-Akkumulator (<100 Zeichen) - Concat schlaegt hier den
          // TStringBuilder-Objekt-Overhead (Review-HIGH-Nachlese 2026-08-08).
          // noinspection StringConcatInLoop
          Mask := Mask + '''';
          Inc(i, 2);
          Continue;
        end;
        inStr := False;
      end
      else
        Mask := Mask + c;
    end
    else if c = '''' then
      inStr := True
    else if (c = ',') or (c = ')') then
      Break // Ende des ersten Arguments
    else if c = '#' then
    begin
      // Char-Code-Literal (#13, #$1B): fester Text, platzhalter-neutral.
      Inc(i);
      if (i <= Length(RHS)) and (RHS[i] = '$') then Inc(i);
      while (i <= Length(RHS))
            and CharInSet(RHS[i], ['0'..'9', 'a'..'f', 'A'..'F']) do
        Inc(i);
      Continue;
    end
    else if (c <> '+') and (c > ' ') then
      Exit; // Nicht-Literal-Anteil -> Maske nicht statisch bekannt
    Inc(i);
  end;
  Result := (Mask <> '') and IsIntFormatMask(Mask);
end;

class function TSQLInjectionDetector.IsIntTypeName(
  const TypeLow: string): Boolean;
// Integer-artige Typnamen (inkl. mORMot TID = Int64-Alias). Bewusst nur
// exakte Matches - 'TMyIntegerList' o.ae. darf NICHT als Integer gelten.
begin
  Result :=
    (TypeLow = 'integer') or (TypeLow = 'cardinal') or
    (TypeLow = 'int64') or (TypeLow = 'longint') or
    (TypeLow = 'longword') or (TypeLow = 'smallint') or
    (TypeLow = 'shortint') or (TypeLow = 'byte') or
    (TypeLow = 'word') or (TypeLow = 'nativeint') or
    (TypeLow = 'nativeuint') or (TypeLow = 'uint64') or
    (TypeLow = 'uint32') or (TypeLow = 'int32') or
    (TypeLow = 'dword') or (TypeLow = 'tid') or
    (TypeLow = 'ptrint') or (TypeLow = 'ptruint');
end;

class function TSQLInjectionDetector.IsLocalIntegerIdent(
  MethodNode: TAstNode; const IdentLow: string): Boolean;
// Loest IdentLow gegen die Parameter-/LocalVar-Deklarationen der Routine
// auf. Nicht gefunden oder Nicht-Integer-Typ -> False (konservativ).
var
  Lst     : TList<TAstNode>;
  N       : TAstNode;
  NameLow : string;
  Kind    : TNodeKind;
begin
  Result := False;
  if (MethodNode = nil) or (IdentLow = '') then Exit;
  for Kind in [nkParam, nkLocalVar] do
  begin
    Lst := MethodNode.FindAll(Kind);
    try
      for N in Lst do
      begin
        NameLow := N.Name.ToLower;
        // Parameter-Modifier abstreifen ('const code' -> 'code')
        for var Mod_ in ['out ', 'var ', 'const '] do
          if NameLow.StartsWith(Mod_) then
            NameLow := Copy(NameLow, Length(Mod_) + 1, MaxInt);
        if Trim(NameLow) = IdentLow then
          Exit(IsIntTypeName(Trim(N.TypeRef.ToLower)));
      end;
    finally
      Lst.Free;
    end;
  end;
end;

class function TSQLInjectionDetector.IsSafeFormatArgElement(
  MethodNode: TAstNode; const ElemLow: string): Boolean;
// Element eines Format-Argument-Arrays (lowercase, getrimmt):
//   * String-/Char-Literal  -> sicher (Entwickler-kontrolliert, Seed-Daten)
//   * Zahlen-Literal        -> sicher (nur Ziffern im Output)
//   * true/false            -> sicher
//   * reiner Bezeichner     -> nur sicher wenn lokal als Integer deklariert
//                              bzw. sanitizer-derived (2026-07-31)
//   * alles andere (Calls, Member-Zugriffe, Ausdruecke) -> unsicher
var
  i          : Integer;
  BracketPos : Integer;
begin
  Result := False;
  if ElemLow = '' then Exit(True); // leeres Array [] ist trivial sicher

  if (ElemLow[1] = '''') or (ElemLow[1] = '#') then
    Exit(IsPureLiteralText(ElemLow));

  if CharInSet(ElemLow[1], ['0'..'9', '-', '$']) then
  begin
    for i := 2 to Length(ElemLow) do
      if not CharInSet(ElemLow[i], ['0'..'9', '.', '$', '+', '-',
                                    'a'..'f', 'x']) then
        Exit;
    Exit(True);
  end;

  if (ElemLow = 'true') or (ElemLow = 'false') then Exit(True);

  // FP-Gate (2026-07-05): sql-builder-api - kompletter Quoting-/Escape-
  // Helfer-Aufruf als Element (GetFieldNameForSQL(Seq), QuotedStr(x)).
  if IsSafeSqlHelperCall(ElemLow) then Exit(True);
  // FP-Gate (2026-07-05): orm-sql-builder / sql-builder-api - Bezeichner/
  // Member-Pfad dessen letzte Komponente ein ORM-Schema-Metadatum ist
  // (props.SqlTableName, BlobField^.NameUtf8, bare SqlTableName im
  // with-Scope). Enge Whole-Name-Liste, s. ORM_META_IDENTS.
  if IsOrmMetaPath(ElemLow) then Exit(True);
  // FP-Gate (2026-07-31, FP-Klasse 'Konstanten/Metadaten'): Element ist ein
  // Zugriff auf ein Array, das in dieser Routine nur mit String-Literalen
  // befuellt wurde (mORMot test.orm.sqlite3: SoundexValues[i1]).
  BracketPos := Pos('[', ElemLow);
  if (BracketPos > 1) and ElemLow.EndsWith(']')
     and IsPlainIdentLow(Copy(ElemLow, 1, BracketPos - 1))
     and IsLiteralArrayLocal(MethodNode, Copy(ElemLow, 1, BracketPos - 1)) then
    Exit(True);
  // FP-Gate (2026-07-31, FP-Klasse 'escaped-at-source'): sanitizer-derived-
  // local als Format-Argument - gleiche 1-Ebenen-Datenfluss-Regel wie fuer
  // Konkat-Terme. Parameter ohne sichtbare Zuweisung bleiben unsicher.
  if IsPlainIdentLow(ElemLow)
     and IsSanitizerDerivedLocal(MethodNode, ElemLow) then Exit(True);

  for i := 1 to Length(ElemLow) do
    if not CharInSet(ElemLow[i], ['a'..'z', '0'..'9', '_']) then Exit;
  Result := IsLocalIntegerIdent(MethodNode, ElemLow);
end;

class function TSQLInjectionDetector.AreFormatArgsInjectionSafe(
  MethodNode: TAstNode; const CallLow: string; StartAt: Integer): Boolean;
// FP-Gate (2026-07-04): int-format-concat / const-concat fuer die Format-
// Familie (H3): scannt ab StartAt (hinter dem '(' der Format-Funktion)
// das ERSTE [..]-Argument-Array und prueft jedes Element via
// IsSafeFormatArgElement. Kein Array gefunden -> False (Fund bleibt).
// Seit 2026-07-05 (sql-builder-api) werden Folge-Arrays ignoriert -
// FormatSql(Fmt, Args, Params)-Params sind gebundene ?-Parameter.
var
  i, L     : Integer;
  inStr    : Boolean;
  Depth    : Integer;
  IdxDepth : Integer;
  Elem     : string;
  FoundArr : Boolean;
  InArr    : Boolean;
  c        : Char;

  // Review-Fix (2026-07-05, tp-loss): '[' zaehlt nur dann als Beginn des
  // Argument-Arrays, wenn das letzte Nicht-Whitespace-Zeichen davor '('
  // oder ',' ist (Scan-Beginn zaehlt als '('). Alles andere - z.B.
  // 'Tables[i]' in einer konkat-gebauten Maske - ist ein INDEX-Ausdruck;
  // der wurde vorher faelschlich als Args-Array konsumiert, wodurch der
  // Folge-Array-Break das ECHTE [..]-Array nie mehr prueft (Fund weg).
  function IsArgsArrayStart(APos: Integer): Boolean;
  var
    k: Integer;
  begin
    k := APos - 1;
    while (k >= StartAt) and CharInSet(CallLow[k], [' ', #9]) do
      Dec(k);
    Result := (k < StartAt) or CharInSet(CallLow[k], ['(', ',']);
  end;

  function FlushElem: Boolean;
  begin
    Result := IsSafeFormatArgElement(MethodNode, Trim(Elem));
    Elem := '';
  end;

begin
  Result := False;
  L := Length(CallLow);
  if (StartAt < 1) or (StartAt > L) then Exit;
  inStr    := False;
  InArr    := False;
  Depth    := 0;
  IdxDepth := 0;
  FoundArr := False;
  Elem     := '';
  i := StartAt;
  while i <= L do
  begin
    c := CallLow[i];
    if inStr then
    begin
      // ''-Escape toggelt zweimal - fuer das Scannen unschaedlich.
      if c = '''' then inStr := False;
      // Kurz-Akkumulator (<100 Zeichen) - Concat schlaegt hier den
      // TStringBuilder-Objekt-Overhead (Review-HIGH-Nachlese 2026-08-08).
      // noinspection StringConcatInLoop
      if InArr then Elem := Elem + c;
      Inc(i);
      Continue;
    end;
    if IdxDepth > 0 then
    begin
      // Index-Ausdruck (kein Args-Array) balanciert ueberspringen.
      case c of
        '''': inStr := True;
        '[' : Inc(IdxDepth);
        ']' : Dec(IdxDepth);
      end;
      Inc(i);
      Continue;
    end;
    case c of
      '''':
        begin
          inStr := True;
          if InArr then Elem := Elem + c;
        end;
      '[':
        if not InArr then
        begin
          if IsArgsArrayStart(i) then
          begin
            InArr    := True;
            FoundArr := True;
            Depth    := 0;
            Elem     := '';
          end
          else
            IdxDepth := 1;   // z.B. Tables[i] im Masken-Konkat
        end
        else
        begin
          Inc(Depth);
          Elem := Elem + c;
        end;
      ']':
        if InArr then
        begin
          if Depth > 0 then
          begin
            Dec(Depth);
            Elem := Elem + c;
          end
          else
          begin
            if (Trim(Elem) <> '') and (not FlushElem) then Exit;
            // Elem/InArr-Reset hier entfernt: FlushElem leert Elem bereits und
            // das folgende Break beendet die Schleife -> tote Zuweisungen (H2077).
            // FP-Gate (2026-07-05): sql-builder-api - nur das ERSTE
            // [..]-Array traegt %-Substitutions-Argumente; Folge-Arrays
            // der mORMot-APIs (FormatSql(Fmt, Args, Params) in
            // mormot.orm.sqlite3 RetrieveBlobFields) sind gebundene
            // ?-Parameter und landen NIE im SQL-Text.
            Break;
          end;
        end;
      '(':
        if InArr then
        begin
          Inc(Depth);
          Elem := Elem + c;
        end;
      ')':
        if InArr then
        begin
          if Depth > 0 then Dec(Depth);
          Elem := Elem + c;
        end;
      ',':
        if InArr then
        begin
          if Depth = 0 then
          begin
            if not FlushElem then Exit;
          end
          else
            Elem := Elem + c;
        end;
    else
      if InArr then Elem := Elem + c;
    end;
    Inc(i);
  end;
  Result := FoundArr;
end;

class function TSQLInjectionDetector.IsNonSqlSink(const Text: string): Boolean;
// Real-World 2026-06-26: 10 FPs durch SQL-Verb-Prosa in Nicht-SQL-Aufrufen
// (cnwizards CnDebugger.LogMsg('Update Feed...'), ShowMessage(Format('Create
// %d...')), ALWebSpider StatusBar2.Panels[0].Text := 'Update Href...').
// SINK_NAMES per WholeWord (callee-Identifier), SINK_TOKENS per Substring
// (haben natuerliche Grenzen '.'/'[' bzw. matchen 'StatusBar2').
const
  SINK_NAMES : array[0..15] of string = (
    'logmsg', 'logmsgerror', 'logmsgwarning', 'logfmt',
    'logwarning', 'logerror', 'loginfo', 'logdebug',
    'showmessage', 'showmessagefmt', 'messagedlg', 'messagebox',
    'outputdebugstring', 'writeln', 'codesite', 'raise'
  );
  SINK_TOKENS : array[0..3] of string = (
    '.caption', '.hint', 'statusbar', '.panels['
  );
var
  Low : string;
  S   : string;
begin
  Result := True;
  Low := Text.ToLower;
  for S in SINK_NAMES do
    if TDetectorUtils.ContainsWholeWordLower(S, Low) then Exit;
  for S in SINK_TOKENS do
    if Pos(S, Low) > 0 then Exit;
  Result := False;
end;

// Position des ERSTEN '+' auf oberster Ebene - ausserhalb von
// String-Literalen, Klammern und Indizes. 0, wenn es keines gibt.
// Eigene Routine, damit LeadingConcatTermSafe eine Aussage bleibt und
// nicht zwei (der Selbstscan hat die zusammengeschriebene Fassung
// prompt mit SCA176=18 gemeldet).
function TopLevelPlusPos(const S: string): Integer;
var
  i, L, Depth : Integer;
  InStr       : Boolean;
  c           : Char;
begin
  Result := 0;
  L      := Length(S);
  Depth  := 0;
  InStr  := False;
  for i := 1 to L do
  begin
    c := S[i];
    if c = '''' then
      InStr := not InStr
    else if InStr then
      Continue
    else if CharInSet(c, ['(', '[']) then
      Inc(Depth)
    else if CharInSet(c, [')', ']']) then
      Dec(Depth)
    else if (c = '+') and (Depth = 0) then
      Exit(i);
  end;
end;

class function TSQLInjectionDetector.LeadingConcatTermSafe(MethodNode: TAstNode;
  const AName, RHS: string): Boolean;
// Vertrag siehe interface.
//
// Der Term wird NICHT mit einem zweiten Regelsatz bewertet, sondern durch
// dieselbe Maschine geschickt: ein vorangestelltes '''_'' + ' macht ihn zu
// einem Token HINTER einem '+'. Genau dieses Idiom nutzt die Unit schon in
// IsTransparentHelperTerm (Argument-Pruefung) - eine Regelquelle, kein
// Drift.
//
// Bewusst nur der FUEHRENDE Term und nichts sonst: die Bewertung aller
// uebrigen Terme bleibt Wort fuer Wort die alte.
var
  PlusPos : Integer;
  Lead    : string;
begin
  Result  := True;
  PlusPos := TopLevelPlusPos(RHS);
  if PlusPos = 0 then Exit;               // gar keine Konkatenation
  Lead := Trim(Copy(RHS, 1, PlusPos - 1));
  if Lead = '' then Exit;

  // Akkumulator-Idiom: Query.SQL.Text := Query.SQL.Text + ' ORDER BY 1'.
  // Ohne diese Ausnahme wuerde der Bestandsfall zum FP - er ist heute
  // korrekt stumm (an der Bestands-Exe nachgemessen).
  if SameText(Lead, Trim(AName)) then Exit;

  Result := AllConcatTermsSafe(MethodNode, '''_'' + ' + Lead);
end;

class function TSQLInjectionDetector.IsAssignRisk(MethodNode: TAstNode;
  const Name, RHS: string): Boolean;
var
  NameLow, RHSLow : string;
  Kw              : string;
begin
  Result  := False;
  NameLow := Name.ToLower;
  RHSLow  := RHS.ToLower;

  // Konkatenation ist Pflicht - aber NUR ausserhalb von Stringliteralen.
  // 'CREATE TABLE...'+'(...)' ist reine Literal-Konkatenation, kein Risiko.
  if not HasNonLiteralPlus(RHS) then Exit;

  // Whitelist: alle Konkat-Terme sind String-Literale oder safe-cast-Calls
  // (IntToStr, QuotedStr, ...) -> injection-sicher trotz '+'.
  //
  // Der FUEHRENDE Term kommt seit Voll-Review 2026-09-12 (Major 80)
  // dazu: AllConcatTermsSafe inspiziert per Konstruktion nur Tokens
  // HINTER einem '+', also blieb 'SQL.Text := Edit1.Text + '' ORDER BY
  // 1''' stumm, waehrend derselbe Taint hinter dem '+' gemeldet wurde
  // (an der Bestands-Exe nachgemessen). Das Akkumulator-Idiom bleibt
  // ausgenommen - s. LeadingConcatTermSafe.
  if AllConcatTermsSafe(MethodNode, RHS)
     and LeadingConcatTermSafe(MethodNode, Name, RHS) then Exit;

  // H1: bekannte SQL-Property im Ziel-Namen.
  // Wortgrenzen-Pruefung: 'commandtext' soll nicht 'mycommandtextra' matchen.
  // Patterns mit '.'/':' enthalten haben durch die Trennzeichen schon natuerliche
  // Grenzen, fuer die anderen brauchen wir den WholeWord-Helper.
  for Kw in SQL_PROPS do
    if TDetectorUtils.ContainsWholeWordLower(Kw, NameLow) then Exit(True);

  // H1b: BARES SQL-Ziel - 'DM.Query1.SQL := ...'. Hierfuer stand in
  // SQL_PROPS ein Eintrag '.sql:=', der nie matchen konnte: nkAssign.Name
  // traegt ausschliesslich die LHS, das ':=' landet dort nirgends (alle
  // drei nkAssign-Erzeuger in uParser2 legen nur die linke Seite ab).
  // Der tote Eintrag ist entfernt, die Absicht dahinter steht jetzt als
  // Endungs-Pruefung hier - der Punkt ist die Wortgrenze, analog zum
  // '.sql.'-Muster (Voll-Review 2026-09-12, Major 81).
  if (NameLow = 'sql') or NameLow.EndsWith('.sql') then Exit(True);

  // H2: SQL-Schlüsselwort als ERSTES Literal im RHS (Position 1).
  // Nur wenn der RHS direkt mit dem SQL-Keyword beginnt – verhindert
  // false positives wenn SQL-Code als Dokumentations-String vorkommt.
  // Prosa-Gate: 'Create file '/'Delete directory ' = englische Prosa, kein
  // SQL (jcl makedist FP, s. IsKeywordProse).
  for Kw in SQL_KW do
    if (Pos(Kw, RHSLow) = 1) and not IsKeywordProse(RHSLow, Kw, 1) then
      Exit(True);
end;

class function TSQLInjectionDetector.IsKeywordProse(const Hay, Kw: string;
  KwPos: Integer): Boolean;
// Hay ist lower-case. Kw = getroffenes SQL_KW inkl. fuehrendem Quote
// ('''create '). KwPos = 1-basierte Pos von Kw in Hay (zeigt auf das Quote).
const
  OBJ_KW : array[0..27] of string = (
    'table', 'view', 'index', 'database', 'schema', 'procedure', 'proc',
    'function', 'trigger', 'sequence', 'domain', 'role', 'user', 'type',
    'tablespace', 'synonym', 'package', 'event', 'aggregate', 'operator',
    'column', 'constraint', 'temporary', 'temp', 'unique', 'materialized',
    'global', 'from'
  );
var
  i, p    : Integer;
  RestLit : string;
  Lead    : string;
  FirstW  : string;
  Obj     : string;
begin
  Result := False;
  // Nur prosa-prone Verben gaten - alle anderen unveraendert als SQL werten.
  if not ((Kw = '''create ') or (Kw = '''drop ') or (Kw = '''alter ')
       or (Kw = '''truncate ') or (Kw = '''delete ') or (Kw = '''update ')
       or (Kw = '''with ')) then
    Exit;

  // Rest des aktuellen String-Literals nach dem Verb (bis schliessendem ').
  i := KwPos + Length(Kw);
  p := i;
  while (i <= Length(Hay)) and (Hay[i] <> '''') do Inc(i);
  RestLit := Copy(Hay, p, i - p);

  Lead := TrimLeft(RestLit);
  // Verb war letztes Literal-Token ('CREATE ' + x) -> echtes SQL (Concat-Risk).
  if Lead = '' then Exit;
  // Direkt %-Placeholder ('CREATE %INDEX ...', mORMot FormatUtf8) -> SQL.
  if Lead[1] = '%' then Exit;

  // Verb-spezifische rigide Fortsetzung.
  if Kw = '''with ' then
  begin
    // CTE: WITH <name> AS ( ... ). Ohne ' as '/' as(' -> Prosa ('with spaces').
    if (Pos(' as ', ' ' + RestLit + ' ') > 0)
       or (Pos(' as(', ' ' + RestLit) > 0) then Exit;
    Exit(True);
  end;
  if Kw = '''update ' then
  begin
    // UPDATE <table> SET ... Ohne ' set ' -> Prosa ('update one field ...').
    if Pos(' set ', ' ' + RestLit + ' ') > 0 then Exit;
    Exit(True);
  end;

  // create/drop/alter/truncate/delete: erstes Wort muss SQL-Objekt-Keyword
  // sein (delete -> 'from' ist enthalten). Sonst Prosa ('Create file ').
  p := 1;
  while (p <= Length(Lead))
        and CharInSet(Lead[p], ['a'..'z', '0'..'9', '_']) do Inc(p);
  FirstW := Copy(Lead, 1, p - 1);
  for Obj in OBJ_KW do
    if FirstW = Obj then Exit;
  Result := True;
end;

class function TSQLInjectionDetector.HasSqlApiConvention(
  const LowNoLit: string): Boolean;
// FP-Gate (Doku-Quickwins 2026-07-25, Audit E-1): der lose Keyword-Zweig
// darf nur noch feuern, wenn der Call-Code selbst (Callee-Name/Argument-
// Ausdruecke, String-Literale bereits gestrippt) nach SQL-API aussieht.
// Konventions-Token aus dem Real-World-Korpus: 'sql' (ExecSQL/BuildSQL...),
// 'query' (RunQuery/OpenQuery), 'exec' (Execute/ExecuteDirect), 'select'
// (Alcinoe SelectData). Reine Log-/Util-Helfer (Log, SomeFn, Check) tragen
// keins davon -> Prosa-Literal mit fuehrendem SQL-Verb bleibt unbeflaggt.
begin
  Result := (Pos('sql', LowNoLit) > 0) or (Pos('query', LowNoLit) > 0)
         or (Pos('exec', LowNoLit) > 0) or (Pos('select', LowNoLit) > 0);
end;

class function TSQLInjectionDetector.HasSqlKwHit(const Hay: string): Boolean;
var
  Kw : string;
  P  : Integer;
begin
  Result := False;
  for Kw in SQL_KW do
  begin
    P := Pos(Kw, Hay);
    if P <= 0 then Continue;
    // Sonder-Gate 'call': Windows-Batch  call "pfad"  ist KEIN SQL. Signal:
    // direkt auf 'call ' folgt " (SQL nutzt fuer Werte '...' nie "..."). Echtes
    // SQL  CALL proc  (Identifier folgt) / 'call '+proc bleiben erkannt.
    if (Kw = '''call ') and (P + Length(Kw) <= Length(Hay))
       and (Hay[P + Length(Kw)] = '"') then
      Continue;
    // Prosa-Gate: 'Create file '/'Delete directory '/'with spaces'/'update
    // one field' sind englische Saetze, kein SQL (s. IsKeywordProse).
    if IsKeywordProse(Hay, Kw, P) then Continue;
    Exit(True);
  end;
end;

class function TSQLInjectionDetector.IsCallRisk(MethodNode: TAstNode;
  const CallName: string): Boolean;
var
  Low      : string;
  LowNoLit : string;
  Kw       : string;
begin
  Result := False;
  Low    := CallName.ToLower;

  // Konkatenation muss ausserhalb Literalen sein (s. IsAssignRisk).
  if not HasNonLiteralPlus(CallName) then Exit;

  // Whitelist: alle Konkat-Terme sind String-Literale oder safe-cast-Calls
  // (IntToStr, QuotedStr, ...) -> injection-sicher trotz '+'.
  if AllConcatTermsSafe(MethodNode, CallName) then Exit;

  // SQL-Aufruf-Methode im Call-Namen. Patterns enden auf '(' was natuerliche
  // rechte Grenze ist; links muss aber Wortgrenze her - 'open(' soll nicht
  // 'reopen(' matchen. Match auf String-Literal-BEFREITEM Text: eine echte
  // Methode steht nie IN einem Literal. Sonst matcht z.B. Dev-Cpp
  // RegisterDDEServer(...,'[Open("%1")]') faelschlich 'open(' im DDE-Kommando.
  LowNoLit := TDetectorUtils.StripStringLiterals(CallName).ToLower;
  for Kw in SQL_CALL_METHODS do
    if TDetectorUtils.ContainsWholeWordLower(Kw, LowNoLit) then
    begin
      // K2-Folgerunde 2026-08-26 (Klasse 'Konkat im Parameter-Array'):
      // Exec*(<rein literales SQL>, [<Werte>]) ist per Definition
      // parametrisiert - das '+' liegt im gebundenen Array, nicht im SQL.
      if ExecCallSqlArgIsPureLiteral(CallName) then Exit;
      Exit(True);
    end;

  // Keyword-Substring-Zweig: faengt SQL-Builder OHNE bekannte Exec-Methode
  // (z.B. Alcinoe SelectData('SELECT '+...)). ABER Log-/UI-Aufrufe tragen
  // dieselben fuehrenden Verben -> Nicht-SQL-Senke hier ausschliessen
  // (LogMsg/ShowMessage/...). Der Exec-Methoden-Zweig oben bleibt ungated,
  // damit ein echtes ExecSQL mit Sink-Wort im Text nicht verloren geht.
  if IsNonSqlSink(CallName) then Exit;
  // FP-Gate (Doku-Quickwins 2026-07-25, Audit E-1): zusaetzlicher Positiv-
  // Anker - ohne SQL-API-Namenskonvention im literal-befreiten Call-Text
  // (SelectData/ExecuteDirect/RunQuery/...) ist ein fuehrendes SQL-Verb im
  // Argument-Literal Prosa ('Log(''SELECT something'' + x)'), kein SQL-Aufbau.
  // Die Sink-Blockliste oben bleibt als zweite Verteidigungslinie bestehen.
  if not HasSqlApiConvention(LowNoLit) then Exit;
  // SQL-Schlüsselwort als Stringliteral im Argument (Patterns mit fuehrendem '
  // sind selbst-abgrenzend, brauchen kein WholeWord). 'call'-Sonder-Gate s.
  // HasSqlKwHit (Batch call "pfad" != SQL).
  if HasSqlKwHit(Low) then Exit(True);
end;

class function TSQLInjectionDetector.IsFormatSqlRisk(MethodNode: TAstNode;
  const CallName: string): Boolean;
// Pattern: <FormatFn>(<SqlKeyword-Literal mit %>, [args])
// FormatFn ist eine der bekannten Format-/Exec-Familien (Format, FormatUtf8,
// FormatSQL, ExecuteFmt, RunSQL, QuerySingle, QueryInt). SQL_KW (', select,
// 'insert, ...) muss im Call-Name vorkommen UND mindestens ein '%' (Format-
// Placeholder) - reiner statischer SQL-String ohne Placeholder waere safe.
const
  FORMAT_FNS: array[0..6] of string = (
    'format(', 'formatutf8(', 'formatsql(', 'executefmt(',
    'runsql(', 'querysingle(', 'queryint('
  );
var
  Low : string;
  Fn  : string;
  FnIdx : Integer;
begin
  Result := False;
  // Nicht-SQL-Senke (ShowMessage(Format('Create %d ...')), LogFmt(...)) raus:
  // gleiche Verb-Prosa-Kollision wie im Keyword-Zweig.
  if IsNonSqlSink(CallName) then Exit;
  Low := CallName.ToLower;
  for Fn in FORMAT_FNS do
  begin
    FnIdx := Pos(Fn, Low);
    if FnIdx <= 0 then Continue;
    // Argument-Bereich = alles nach dem '(' der Format-Funktion
    var ArgsLow := Copy(Low, FnIdx + Length(Fn), MaxInt);
    // Mindestens ein SQL-Keyword als Literal PLUS ein '%' (Placeholder; ohne ->
    // statischer SQL-String ohne Substitution -> kein Risiko). 'call'-Sonder-
    // Gate (Batch call "pfad" != SQL) s. HasSqlKwHit.
    if HasSqlKwHit(ArgsLow) and (Pos('%', ArgsLow) > 0) then
    begin
      // FP-Gate (2026-07-05): orm-sql-builder - mORMot-Inline-Binding: das
      // Muster ':(%):' im Format-Literal kennzeichnet Werte, die von
      // ExtractInlineParameters als GEBUNDENE Parameter extrahiert werden
      // ('UPDATE % SET %=:(%): WHERE RowID=:(%):', mormot.orm.sqlite3
      // MainEngineUpdateField u.v.a.); die uebrigen %-Platzhalter dieser
      // Framework-Statements sind RTTI-Tabellen-/Feldnamen (vertrauenswuerdig).
      // Bewusst PAUSCHAL (jeder ':(%):'-Site gated den Call): ein bare '%'
      // fuer einen RawUtf8-Feldnamen ist lexikalisch NICHT von einem rohen
      // User-Wert unterscheidbar - eine positionale Auswertung erzeugte FPs
      // auf legitimem ORM-Code (Test SQL_ExecuteFmtInlineBoundValue). Rohe
      // %-Substitution OHNE ':(...):' (api.impl.pas CreateCustomer/Update-
      // Customer, echter Korpus-TP) bleibt ein Fund. Bekannte, bewusst
      // akzeptierte Luecke: ':(%):' gemischt mit einem rohen User-Wert an
      // einem bare '%' - im Korpus ohne Beleg.
      if Pos(':(%):', ArgsLow) > 0 then
        Continue;
      // FP-Gate (2026-07-04): int-format-concat / const-concat - wenn ALLE
      // Argument-Array-Elemente Literale oder lokal deklarierte Integer-
      // Bezeichner sind (ExecuteFmt('...RowID=%', [id]) bzw. Seed-INSERT
      // mit ['ACME', ..., 5]), kann die %-Substitution keine SQL-Syntax
      // injizieren -> kein Fund. String-VARIABLEN (RawUtf8-Parameter wie
      // api.impl CreateCustomer/UpdateCustomer) bleiben als Risiko stehen.
      if not AreFormatArgsInjectionSafe(MethodNode, Low,
        FnIdx + Length(Fn)) then
        Exit(True);
    end;
  end;
end;

{ ---- Öffentliche API ---- }

class procedure TSQLInjectionDetector.AnalyzeMethod(MethodNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>);

  procedure Report(const Target, RHS: string; Line: Integer);
  var
    Estimate      : TFixEstimate;
    DisplayTarget : string;
    ParenPos      : Integer;
  begin
    // Aufrufe wie Query.SQL.Add('SELECT '+x) → nur 'Query.SQL.Add()' zeigen
    ParenPos := Pos('(', Target);
    if ParenPos > 0 then
      DisplayTarget := Copy(Target, 1, ParenPos - 1) + '()'
    else
      DisplayTarget := Target;

    Estimate := TSQLFixScorer.Estimate(RHS);
    // Factory statt Feld-fuer-Feld (Voll-Review 2026-09-12) -
    // identische Feldfolge, siehe TLeakFinding.New.
    Results.Add(TLeakFinding.New(FileName, MethodNode.Name, Line,
      DisplayTarget + '  [' + TSQLFixScorer.FormatShort(Estimate) + ']',
      fkSQLInjection).WithFixArg(FA_NAME, DisplayTarget));
  end;

var
  Assigns : TList<TAstNode>;
  Calls   : TList<TAstNode>;
  N       : TAstNode;
begin
  // nkAssign: SQL.Text := 'SELECT * FROM ' + VarName ODER
  //           s := FormatUtf8('SELECT * FROM %', [tbl])  (H3 / mORMot-Style)
  Assigns := MethodNode.FindAll(nkAssign);
  try
    for N in Assigns do
      // Zuweisungs-ZIEL als Nicht-SQL-Senke ausschliessen (StatusBar.Panels[]
      // .Text / Label.Caption := 'Update ...' + x). Echte SQL-Ziele
      // (SQL.Text/CommandText) tragen keinen Sink-Token -> H1 feuert weiter.
      if not IsNonSqlSink(N.Name) then
        if IsAssignRisk(MethodNode, N.Name, N.TypeRef)
           or IsFormatSqlRisk(MethodNode, N.TypeRef) then
          Report(N.Name, N.TypeRef, N.Line);
  finally
    Assigns.Free;
  end;

  // nkCall: Query.SQL.Add('SELECT ' + VarName) ODER
  //         ExecuteFmt('SELECT * FROM %', [tbl])  (H3 / mORMot-Style)
  Calls := MethodNode.FindAll(nkCall);
  try
    for N in Calls do
      if IsCallRisk(MethodNode, N.Name)
         or IsFormatSqlRisk(MethodNode, N.Name) then
        Report(N.Name, N.Name, N.Line);
  finally
    Calls.Free;
  end;
end;

class procedure TSQLInjectionDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>);
var
  Methods : TList<TAstNode>;
  M       : TAstNode;
begin
  Methods := UnitNode.FindAll(nkMethod);
  try
    for M in Methods do
      AnalyzeMethod(M, FileName, Results);
  finally
    Methods.Free;
  end;
end;

end.
