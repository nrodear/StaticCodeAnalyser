// ==========================================================================
// GENERIERT von tools/gen-rules-inc.py - NICHT VON HAND EDITIEREN.
// Quelle: rules/sca-rules.json  (dort aendern, dann Generator laufen lassen)
//
// Zweck: Katalog-Texte einkompiliert, damit TRuleCatalog auch OHNE gefundene
// rules/sca-rules.json vollstaendige Metadaten liefert. Ohne das zeigten die
// 19 Kinds ohne uFixHint-Hand-Branch (SCA167-SCA184, SCA194) im IDE-Plugin
// GAR KEINEN Vorher/Nachher-Hinweis: die Plugin-BPL liegt im Embarcadero-
// BPL-Verzeichnis, das Repo auf einem anderen Laufwerk - der Aufwaertswalk
// der Pfadsuche erreicht die JSON dort nie.
// ==========================================================================

const
  // Index == Ord(TFindingKind) - die JSON ist positionsgleich zum Enum
  // (Test RuleIDMatchesOrdinal sichert das ab).
  RULE_CATALOG_DATA : array[0..219] of TRuleFallbackData = (
    // SCA001
    (
      RuleID   : 'SCA001';
      Name     : 'Object created without exception-safe release';
      ShortDesc: 'Object created but not reliably freed (potential memory leak)';
      BadEx    : 'list := TStringList.Create;' + #13#10 + 'DoStuff(list);   // <-- exception here leaks list';
      GoodEx   : 'list := TStringList.Create;' + #13#10 + 'try' + #13#10 + '  DoStuff(list);' + #13#10 +
        'finally' + #13#10 + '  list.Free;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA001:changes:free-in-try-finally-block'
    ),
    // SCA002
    (
      RuleID   : 'SCA002';
      Name     : 'Empty except block';
      ShortDesc: 'Empty except block silently swallows every exception';
      BadEx    : 'try DoStuff except end;';
      GoodEx   : 'try DoStuff except on E: Exception do LogError(E.Message); end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA002:changes:add-raise-to-empty-except-block'
    ),
    // SCA003
    (
      RuleID   : 'SCA003';
      Name     : 'SQL string built via concatenation';
      ShortDesc: 'SQL string built by ''+'' concatenation with a non-literal operand (injection risk if that operand is untrusted)';
      BadEx    : 'Query.SQL.Text := ''SELECT * FROM Users WHERE Name='''''' + UserName + '''''''';';
      GoodEx   : 'Query.SQL.Text := ''SELECT * FROM Users WHERE Name=:n'';' + #13#10 +
        'Query.ParamByName(''n'').AsString := UserName;';
      Anchor   : 'assign-or-call';
      FixMode  : 'assisted';
      EditorHelp: True;
      EditorHelps: 'SCA003:template:copy-parameterized-template-to-clipboard'
    ),
    // SCA004
    (
      RuleID   : 'SCA004';
      Name     : 'Hardcoded credential / API token';
      ShortDesc: 'Password / API key / token as string literal in source code';
      BadEx    : 'Password := ''admin123'';';
      GoodEx   : 'Password := GetEnvironmentVariable(''DB_PASSWORD'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA005
    (
      RuleID   : 'SCA005';
      Name     : 'Format() placeholder count mismatch';
      ShortDesc: 'Format() / FormatUtf8() placeholder count does not match argument count';
      BadEx    : 'Format(''%s is %d'', [Name]);   // <-- Age missing';
      GoodEx   : 'Format(''%s is %d'', [Name, Age]);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA006
    (
      RuleID   : 'SCA006';
      Name     : 'File could not be read or parsed';
      ShortDesc: 'Parser/IO error - source file unreadable or syntactically broken';
      BadEx    : '(file is not valid UTF-8 or has lexer-breaking content)';
      GoodEx   : '(check encoding, fix syntax)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA007
    (
      RuleID   : 'SCA007';
      Name     : 'Unused unit in uses clause';
      ShortDesc: 'Uses-entry possibly unused (no identifier from it referenced)';
      BadEx    : 'uses ..., MyUnusedHelper, ...;';
      GoodEx   : 'uses' + #13#10 + '  System.SysUtils, Vcl.Forms;' + #13#10 + #13#10 +
        '// Or, if it must stay (initialization side effect, class registration):' + #13#10 + 'uses' +
        #13#10 + '  System.SysUtils, Vcl.Forms,' + #13#10 +
        '  MyUnusedHelper;   // registers its classes in its initialization section';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA007:changes:remove-unit-from-uses'
    ),
    // SCA008
    (
      RuleID   : 'SCA008';
      Name     : 'Possible nil-dereference';
      ShortDesc: 'Access to a variable that may be nil at this point';
      BadEx    : 'obj := nil;' + #13#10 + '// ... obj is not assigned on this path ...' + #13#10 +
        'obj.DoStuff;   // <-- AV: obj is still nil';
      GoodEx   : 'obj := nil;' + #13#10 + '// ...' + #13#10 + 'if Assigned(obj) then' + #13#10 +
        '  obj.DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA009
    (
      RuleID   : 'SCA009';
      Name     : 'Object created without protective try/finally';
      ShortDesc: '.Create call without surrounding try/finally - leak risk on exception';
      BadEx    : 'obj := TStringList.Create;' + #13#10 + 'LoadNames(obj);' + #13#10 + 'obj.Free;';
      GoodEx   : 'obj := TStringList.Create;' + #13#10 + 'try LoadNames(obj) finally obj.Free end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA009:changes:free-in-try-finally-block'
    ),
    // SCA010
    (
      RuleID   : 'SCA010';
      Name     : 'Possible division by zero';
      ShortDesc: 'Integer division (div / mod) by a variable that may be zero';
      BadEx    : 'function Average(Total, Count: Integer): Integer;' + #13#10 + 'begin' + #13#10 +
        '  Result := Total div Count;   // EDivByZero when Count = 0' + #13#10 + 'end;';
      GoodEx   : 'function Average(Total, Count: Integer): Integer;' + #13#10 + 'begin' + #13#10 +
        '  if Count = 0 then' + #13#10 + '    Exit(0);' + #13#10 + '  Result := Total div Count;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA011
    (
      RuleID   : 'SCA011';
      Name     : 'Code after Exit/Raise is unreachable';
      ShortDesc: 'Statement after Exit, raise, or Halt is dead code';
      BadEx    : 'Exit;' + #13#10 + 'WriteLn(''never reached'');';
      GoodEx   : 'if Failed then' + #13#10 + 'begin' + #13#10 + '  WriteLn(''failed'');' + #13#10 + '  Exit;' +
        #13#10 + 'end;' + #13#10 + 'WriteLn(''reached'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA011:same:delete-unreachable-code-line'
    ),
    // SCA012
    (
      RuleID   : 'SCA012';
      Name     : 'Method exceeds line-count threshold';
      ShortDesc: 'Method body longer than configured maximum (default: more than 50 lines and more than 30 statements)';
      BadEx    : '(procedure with more than 50 body lines and more than 30 statements doing parsing + validation + persistence)';
      GoodEx   : '(extract into ParseInput, Validate, Persist helper methods)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA013
    (
      RuleID   : 'SCA013';
      Name     : 'Too many parameters';
      ShortDesc: 'Method has more parameters than configured maximum (default 5)';
      BadEx    : 'procedure SaveOrder(id, customer, address, city, zip, country, total, tax, shipping: ...);';
      GoodEx   : 'procedure SaveOrder(const Order: TOrder);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA014
    (
      RuleID   : 'SCA014';
      Name     : 'Numeric literal without named constant';
      ShortDesc: 'Numeric literal in expression - extract to a named constant';
      BadEx    : 'if RetryCount > 3 then ...';
      GoodEx   : 'const MAX_RETRIES = 3;' + #13#10 + 'if RetryCount > MAX_RETRIES then ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA014:same:introduce-local-constant-for'
    ),
    // SCA015
    (
      RuleID   : 'SCA015';
      Name     : 'String literal repeated across multiple sites';
      ShortDesc: 'Same string literal appears 3 or more times in a file - extract to constant';
      BadEx    : 'ShowMessage(''File not found'');' + #13#10 + 'LogError(''File not found'');' + #13#10 +
        'StatusBar.SimpleText := ''File not found'';';
      GoodEx   : 'const MSG_FILE_NOT_FOUND = ''File not found'';' + #13#10 +
        'ShowMessage(MSG_FILE_NOT_FOUND);' + #13#10 + 'LogError(MSG_FILE_NOT_FOUND);' + #13#10 +
        'StatusBar.SimpleText := MSG_FILE_NOT_FOUND;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA016
    (
      RuleID   : 'SCA016';
      Name     : 'Filesystem path as string literal';
      ShortDesc: 'Hardcoded C:\ / UNC / Linux path in source';
      BadEx    : 'LogFile := ''C:\Logs\app.log'';';
      GoodEx   : 'LogFile := TPath.Combine(GetEnvironmentVariable(''LOGDIR''), ''app.log'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA017
    (
      RuleID   : 'SCA017';
      Name     : 'WriteLn/ShowMessage in production code';
      ShortDesc: 'Unqualified WriteLn, ShowMessage(Pos) or OutputDebugString call in a non-test unit';
      BadEx    : 'WriteLn(''here #3'');';
      GoodEx   : 'Logger.Debug(''reached step 3'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA017:changes:put-debug-output-in-ifdef-debug,SCA017.2:changes:delete-debug-output'
    ),
    // SCA018
    (
      RuleID   : 'SCA018';
      Name     : 'Block nesting exceeds threshold';
      ShortDesc: 'Nested if/for/while depth higher than configured maximum (default 4); an else-if chain counts as ONE level, like a case';
      BadEx    : 'if a then' + #13#10 + '  if b then' + #13#10 + '    if c then' + #13#10 + '      if d then' +
        #13#10 + '        if e then DoStuff;';
      GoodEx   : 'if not a then Exit;' + #13#10 + 'if not b then Exit;' + #13#10 + 'if not c then Exit;' +
        #13#10 + 'if not d then Exit;' + #13#10 + 'if e then DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA018:same:turn-last-if-into-guard-clause-with-exit'
    ),
    // SCA019
    (
      RuleID   : 'SCA019';
      Name     : 'TODO/FIXME marker in comment';
      ShortDesc: 'Open TODO / FIXME / HACK / XXX marker - resolve before release';
      BadEx    : '// TODO: handle the case where input is empty';
      GoodEx   : 'if Input = '''' then' + #13#10 +
        '  raise EArgumentException.Create(''Input must not be empty'');' + #13#10 +
        'Result := Parse(Input);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA020
    (
      RuleID   : 'SCA020';
      Name     : 'Empty method body';
      ShortDesc: 'Method body has no statements';
      BadEx    : 'procedure DoStuff;' + #13#10 + 'begin' + #13#10 + 'end;';
      GoodEx   : 'procedure DoStuff;' + #13#10 + 'begin' + #13#10 +
        '  raise ENotImplemented.Create(''...'');' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA020:same:mark-empty-body-as-intentional,SCA020.2:changes:raise-enotimplemented-in-empty-body'
    ),
    // SCA021
    (
      RuleID   : 'SCA021';
      Name     : 'Duplicated code block';
      ShortDesc: 'Multiple identical code blocks (>= configured minimum lines)';
      BadEx    : '(the same 20 lines of validation code copy-pasted into 3 methods of one unit)';
      GoodEx   : '(extract into a single ValidateXxx procedure)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA022
    (
      RuleID   : 'SCA022';
      Name     : 'Method exceeds McCabe complexity threshold';
      ShortDesc: 'Cyclomatic Complexity > configured threshold (default 10)';
      BadEx    : '(method with 15+ if/case/for branches in one body)';
      GoodEx   : '(extract decision groups into named helper methods)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA023
    (
      RuleID   : 'SCA023';
      Name     : 'User-defined custom rule';
      ShortDesc: 'Pattern matched by a rule loaded from analyser-rules.yml';
      BadEx    : '(pattern from analyser-rules.yml matches)';
      GoodEx   : '(fix per the custom rule''s fix-hint, shown with the finding, or its message)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA024
    (
      RuleID   : 'SCA024';
      Name     : 'Component with default name';
      ShortDesc: 'Component left at wizard-default name (Button1, Edit3, Panel2 ...)';
      BadEx    : 'object Button1: TButton' + #13#10 + '  Caption = ''Save''' + #13#10 + 'end';
      GoodEx   : 'object btnSave: TButton' + #13#10 + '  Caption = ''Save''' + #13#10 + 'end';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA025
    (
      RuleID   : 'SCA025';
      Name     : 'Hardcoded UI text in DFM';
      ShortDesc: 'Caption / Hint / Text property as literal in DFM, not via i18n layer';
      BadEx    : 'object btnSave: TButton' + #13#10 + '  Caption = ''Speichern''' + #13#10 + 'end';
      GoodEx   : 'btnSave.Caption := _(''btn.save'');  // i18n at runtime';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA026
    (
      RuleID   : 'SCA026';
      Name     : 'Hardcoded DB credentials in DFM';
      ShortDesc: 'Plaintext Password / ConnectionString with Pwd= on a DB component';
      BadEx    : 'object FDConnection1: TFDConnection' + #13#10 +
        '  Params.Strings = (''Password=admin123'' ''User_Name=sa'')' + #13#10 + 'end';
      GoodEx   : 'FDConnection1.Params.Values[''Password''] := GetEnvironmentVariable(''DB_PWD'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA027
    (
      RuleID   : 'SCA027';
      Name     : 'Duplicate (DataSource, DataField) binding';
      ShortDesc: 'Two or more controls bind the same (DataSource, DataField) pair';
      BadEx    : 'DBEdit1.DataField = ''NAME''' + #13#10 +
        'DBEdit2.DataField = ''NAME''   // same DataSource';
      GoodEx   : 'DBEdit1.DataField = ''NAME''' + #13#10 + 'DBEdit2.DataField = ''FIRSTNAME''';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA028
    (
      RuleID   : 'SCA028';
      Name     : 'DFM event handler references missing method';
      ShortDesc: 'OnClick / On... points to a method that does not exist in the form class';
      BadEx    : 'object btnSave: TButton' + #13#10 + '  OnClick = btnSaveClick   // method removed in .pas' +
        #13#10 + 'end';
      GoodEx   : 'object btnSave: TButton' + #13#10 + '  OnClick = btnSaveClick' + #13#10 + 'end' + #13#10 +
        #13#10 + '// and in the .pas, published:' + #13#10 +
        'procedure btnSaveClick(Sender: TObject);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA028:same:delete-dead-event-binding'
    ),
    // SCA029
    (
      RuleID   : 'SCA029';
      Name     : 'Orphan event handler';
      ShortDesc: 'Published TNotifyEvent-shaped method has no DFM binding';
      BadEx    : 'procedure TForm1.btnOldClick(Sender: TObject);  // nothing binds this' + #13#10 + 'begin' +
        #13#10 + '  ...' + #13#10 + 'end;';
      GoodEx   : 'object btnOld: TButton' + #13#10 + '  OnClick = btnOldClick' + #13#10 + 'end' + #13#10 +
        #13#10 + '// or delete the method - an unbound handler is never called';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA030
    (
      RuleID   : 'SCA030';
      Name     : 'Empty bound event handler';
      ShortDesc: 'Event is wired in DFM, method exists, body is empty';
      BadEx    : 'procedure TForm1.btnSaveClick(Sender: TObject);' + #13#10 + 'begin' + #13#10 + 'end;';
      GoodEx   : 'procedure TForm1.btnSaveClick(Sender: TObject);' + #13#10 + 'begin' + #13#10 +
        '  SaveDocument;' + #13#10 + 'end;' + #13#10 + #13#10 +
        '// or clear OnClick in the designer and delete the method';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA031
    (
      RuleID   : 'SCA031';
      Name     : 'DFM component without published field';
      ShortDesc: 'Component in DFM has no matching published field in the form class - stale DFM entry (schema drift)';
      BadEx    : '// .dfm contains object btnSave: TButton, but TForm1 has no btnSave: TButton field';
      GoodEx   : 'TForm1 = class(TForm)' + #13#10 + '  edtName: TEdit;' + #13#10 +
        '  btnSave: TButton;   // the .dfm creates it - the field must exist' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA032
    (
      RuleID   : 'SCA032';
      Name     : 'Circular DataSource / Master-Detail loop';
      ShortDesc: 'Cycle in DataSource.DataSet / DataSet.MasterSource edges';
      BadEx    : 'QA.MasterSource = dsB   QB.MasterSource = dsA   // cycle';
      GoodEx   : 'QB.MasterSource = dsA   // A is the parent, B the detail' + #13#10 +
        '// QA has no MasterSource';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA033
    (
      RuleID   : 'SCA033';
      Name     : 'SQL property built from UI input';
      ShortDesc: 'Query.SQL assembled from form-control Text / Caption properties';
      BadEx    : 'FDQuery1.SQL.Text := ''SELECT * FROM U WHERE Name='''''' + EdName.Text + '''''''';';
      GoodEx   : 'FDQuery1.SQL.Text := ''SELECT * FROM U WHERE Name=:n'';' + #13#10 +
        'FDQuery1.ParamByName(''n'').AsString := EdName.Text;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA034
    (
      RuleID   : 'SCA034';
      Name     : 'Required field has no UI binding';
      ShortDesc: 'TField with Required=True has no bound input control';
      BadEx    : 'FieldDefs: Email Required=True   // no DBEdit / DBLookup bound to it';
      GoodEx   : 'object edtEmail: TDBEdit' + #13#10 + '  DataSource = dsPerson' + #13#10 +
        '  DataField = ''Email''' + #13#10 + 'end';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA035
    (
      RuleID   : 'SCA035';
      Name     : 'Required field only on hidden controls';
      ShortDesc: 'TField with Required=True is bound only to Visible=False controls';
      BadEx    : 'DBEdit1.DataField = ''Email''   DBEdit1.Visible = False';
      GoodEx   : 'object DBEdit1: TDBEdit' + #13#10 + '  DataField = ''Email''' + #13#10 + '  Visible = True' +
        #13#10 + 'end' + #13#10 + #13#10 +
        '// or drop Required = True if the field really is optional';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA036
    (
      RuleID   : 'SCA036';
      Name     : 'UI control type mismatched with TField';
      ShortDesc: 'DB control class does not match TField.DataType (TDBEdit for TBooleanField)';
      BadEx    : 'DBEdit1.DataField = ''IsActive''   // TBooleanField';
      GoodEx   : 'DBCheckBox1.DataField = ''IsActive''';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA037
    (
      RuleID   : 'SCA037';
      Name     : 'Duplicate TabOrder among siblings';
      ShortDesc: 'Two sibling controls in the same parent share the same TabOrder value';
      BadEx    : 'EdA.TabOrder = 0' + #13#10 + 'EdB.TabOrder = 0   // same parent';
      GoodEx   : 'EdA.TabOrder = 0' + #13#10 + 'EdB.TabOrder = 1';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA037:same:assign-free-taborder-value'
    ),
    // SCA038
    (
      RuleID   : 'SCA038';
      Name     : 'Component uses forbidden class';
      ShortDesc: 'Component class is in the project''s ForbiddenClasses list';
      BadEx    : 'object Query1: TQuery   // ForbiddenClasses=TQuery';
      GoodEx   : 'object FDQuery1: TFDQuery';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA039
    (
      RuleID   : 'SCA039';
      Name     : 'DB component on UI form';
      ShortDesc: 'TFDQuery / TFDConnection directly on a TForm/TFrame instead of a DataModule';
      BadEx    : 'object frmInvoice: TForm' + #13#10 + '  object FDQuery1: TFDQuery ...';
      GoodEx   : 'object dmInvoice: TDataModule' + #13#10 + '  object FDQuery1: TFDQuery ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA040
    (
      RuleID   : 'SCA040';
      Name     : 'Cross-form field access';
      ShortDesc: 'Code in Form1 reads / writes Form2.<published_field> directly';
      BadEx    : 'Form2.EdName.Text := ''x'';';
      GoodEx   : 'Form2.UserName := ''x'';   // property on Form2';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA041
    (
      RuleID   : 'SCA041';
      Name     : 'Input control directly on TForm';
      ShortDesc: 'Input control sits on the form instead of being embedded in a TPanel / TGroupBox';
      BadEx    : 'object frmEdit: TForm' + #13#10 + '  object EdName: TEdit  // direct child of form';
      GoodEx   : 'object frmEdit: TForm' + #13#10 + '  object pnlBody: TPanel' + #13#10 +
        '    object EdName: TEdit';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA042
    (
      RuleID   : 'SCA042';
      Name     : 'God event handler';
      ShortDesc: 'Single method wired to >= N component events (default N=5)';
      BadEx    : 'object Form1: TForm1' + #13#10 + '  object btnSave: TButton' + #13#10 +
        '    OnClick = HandleEverything' + #13#10 + '  end' + #13#10 + '  object btnOpen: TButton' +
        #13#10 + '    OnClick = HandleEverything' + #13#10 + '  end' + #13#10 +
        '  object btnClose: TButton' + #13#10 + '    OnClick = HandleEverything' + #13#10 + '  end' +
        #13#10 + '  object edtName: TEdit' + #13#10 + '    OnChange = HandleEverything' + #13#10 +
        '  end' + #13#10 + '  object edtCity: TEdit' + #13#10 + '    OnChange = HandleEverything' +
        #13#10 + '  end' + #13#10 + 'end';
      GoodEx   : 'object Form1: TForm1' + #13#10 + '  object btnSave: TButton' + #13#10 +
        '    OnClick = btnSaveClick' + #13#10 + '  end' + #13#10 + '  object btnOpen: TButton' +
        #13#10 + '    OnClick = btnOpenClick' + #13#10 + '  end' + #13#10 +
        '  object btnClose: TButton' + #13#10 + '    OnClick = btnCloseClick' + #13#10 + '  end' +
        #13#10 + '  object edtName: TEdit' + #13#10 + '    OnChange = edtNameChange' + #13#10 +
        '  end' + #13#10 + '  object edtCity: TEdit' + #13#10 + '    OnChange = edtCityChange' +
        #13#10 + '  end' + #13#10 + 'end';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA043
    (
      RuleID   : 'SCA043';
      Name     : 'Component has Action + OnClick';
      ShortDesc: 'Action and OnClick both set - the explicit OnClick wins, the TAction glue is dead';
      BadEx    : 'object btnSave: TButton' + #13#10 + '  Action = actSave   // its OnExecute never fires' +
        #13#10 + '  OnClick = btnSaveClick   // THIS one fires' + #13#10 + 'end';
      GoodEx   : 'object btnSave: TButton' + #13#10 +
        '  Action = actSave   // the action carries the handler' + #13#10 + 'end' + #13#10 + #13#10 +
        '// or drop Action and keep OnClick - but not both';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA044
    (
      RuleID   : 'SCA044';
      Name     : 'Long string concat - prefer Format()';
      ShortDesc: 'Multi-segment string concatenation - extract to a Format() call';
      BadEx    : 'Msg := ''User '' + Name + '' has '' + IntToStr(N) + '' open tickets'';';
      GoodEx   : 'Msg := Format(''User %s has %d open tickets'', [Name, N]);';
      Anchor   : 'assign';
      FixMode  : 'auto';
      EditorHelp: True;
      EditorHelps: 'SCA044:same:build-format-from-concatenation'
    ),
    // SCA045
    (
      RuleID   : 'SCA045';
      Name     : 'with X do ...';
      ShortDesc: 'with statement - scope-shadowing trap the compiler does not warn about';
      BadEx    : 'with Customer do' + #13#10 + 'begin' + #13#10 +
        '  Name := SomeName;   // Customer.Name? or local Name?' + #13#10 + 'end;';
      GoodEx   : 'C := Customer;' + #13#10 + 'C.Name := SomeName;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA046
    (
      RuleID   : 'SCA046';
      Name     : 'for i := High to Low - missing downto';
      ShortDesc: 'for i := 10 to 1 do - loop body never executes';
      BadEx    : 'for i := 10 to 1 do DoStuff(i);';
      GoodEx   : 'for i := 10 downto 1 do DoStuff(i);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA046:changes:replace-to-with-downto,SCA046.2:changes:swap-loop-bounds'
    ),
    // SCA047
    (
      RuleID   : 'SCA047';
      Name     : 'x := x';
      ShortDesc: 'Self-assignment - no-op or copy-paste typo';
      BadEx    : 'FCount := FCount;';
      GoodEx   : 'FCount := ACount;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA047:same:remove-self-assignment-of'
    ),
    // SCA048
    (
      RuleID   : 'SCA048';
      Name     : 'Virtual call in constructor';
      ShortDesc: 'Virtual method invoked from constructor - subclass override sees half-initialised Self';
      BadEx    : 'constructor TBase.Create;' + #13#10 + 'begin' + #13#10 + '  Configure;   // virtual' +
        #13#10 + 'end;';
      GoodEx   : 'constructor TBase.Create;' + #13#10 + 'begin' + #13#10 + '  // skip virtual call' + #13#10 +
        'end;' + #13#10 + 'procedure TBase.AfterConstruction;' + #13#10 + 'begin' + #13#10 +
        '  Configure;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA049
    (
      RuleID   : 'SCA049';
      Name     : 'Length(s) - N without guard';
      ShortDesc: '`Length(s) - K` / `.Count - K` with K >= 2 without guard - negative index or count when the input is shorter than K';
      BadEx    : 'if s[Length(s) - 3] = ''.'' then   // 3-letter extension? Index below 1 when s has fewer than 4 chars' +
        #13#10 + '  DoStuff;';
      GoodEx   : 'if Length(ExtractFileExt(s)) = 4 then   // the RTL handles short strings' + #13#10 +
        '  DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA050
    (
      RuleID   : 'SCA050';
      Name     : 'Public member could be unit-private';
      ShortDesc: 'Public member is referenced only within the current unit - Delphi-classic `private` (unit-scope) suffices';
      BadEx    : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  public' + #13#10 + '    procedure Helper;' +
        #13#10 + '  end;' + #13#10 + '  TBar = class' + #13#10 +
        '    procedure Run;  // calls Foo.Helper - same unit' + #13#10 + '  end;';
      GoodEx   : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  private' + #13#10 + '    procedure Helper;' +
        #13#10 + '  end;' + #13#10 +
        '// Same-unit access stays legal under Delphi-classic `private`.';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA050:same:move-declaration-to-private-section'
    ),
    // SCA051
    (
      RuleID   : 'SCA051';
      Name     : 'Public member could be protected';
      ShortDesc: 'Public member referenced only from subclasses, never externally';
      BadEx    : 'type' + #13#10 + '  TBase = class' + #13#10 + '  public' + #13#10 +
        '    procedure Hook;          // only called from TSub' + #13#10 + '  end;' + #13#10 +
        '  TSub = class(TBase)' + #13#10 + '  public' + #13#10 + '    procedure Run;' + #13#10 +
        '  end;' + #13#10 + #13#10 + 'procedure TBase.Hook;' + #13#10 + 'begin' + #13#10 + 'end;' +
        #13#10 + #13#10 + 'procedure TSub.Run;' + #13#10 + 'begin' + #13#10 + '  Hook;' + #13#10 +
        'end;';
      GoodEx   : 'type' + #13#10 + '  TBase = class' + #13#10 + '  protected' + #13#10 +
        '    procedure Hook;' + #13#10 + '  end;' + #13#10 + '  TSub = class(TBase)' + #13#10 +
        '  public' + #13#10 + '    procedure Run;' + #13#10 + '  end;' + #13#10 + #13#10 +
        'procedure TBase.Hook;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + #13#10 +
        'procedure TSub.Run;' + #13#10 + 'begin' + #13#10 + '  Hook;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA051:same:move-declaration-to-protected-section'
    ),
    // SCA052
    (
      RuleID   : 'SCA052';
      Name     : 'Unused public member (dead API)';
      ShortDesc: 'Public member is never referenced from any subclass or cross-unit path';
      BadEx    : 'public' + #13#10 + '  procedure NeverCalled;';
      GoodEx   : 'type' + #13#10 + '  TParser = class' + #13#10 + '  public' + #13#10 +
        '    procedure Parse(const AText: string);' + #13#10 + '  end;' + #13#10 + #13#10 +
        '// Or say why it stays - a public API is used from outside the scan:' + #13#10 +
        '//   procedure NeverCalled;   // part of the published plugin API';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA053
    (
      RuleID   : 'SCA053';
      Name     : 'Unused local variable';
      ShortDesc: 'Local var declared but never referenced in method body';
      BadEx    : 'var' + #13#10 + '  Tmp: Integer;   // never used' + #13#10 + 'begin' + #13#10 +
        '  DoStuff;' + #13#10 + 'end;';
      GoodEx   : 'begin' + #13#10 + '  DoStuff;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA053:same:remove-unused-variable'
    ),
    // SCA054
    (
      RuleID   : 'SCA054';
      Name     : 'Unused method parameter';
      ShortDesc: 'Method parameter is never used in the body';
      BadEx    : 'procedure Process(const Data: TData; Mode: Integer);  // Mode never referenced';
      GoodEx   : 'procedure Process(const Data: TData);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA054:same:prefix-parameter-with-intentionally-unused'
    ),
    // SCA055
    (
      RuleID   : 'SCA055';
      Name     : 'Tautological boolean expression';
      ShortDesc: 'Binary operator with identical LHS and RHS: x = x, a and a, (p <> p)';
      BadEx    : 'if (a = a) then ...';
      GoodEx   : 'if (a = b) then ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA056
    (
      RuleID   : 'SCA056';
      Name     : 'Master-Detail without MasterFields';
      ShortDesc: 'TDataSet has MasterSource set but no MasterFields / IndexFieldNames';
      BadEx    : 'QDetail.MasterSource = dsMaster   // MasterFields = '''' (empty)';
      GoodEx   : 'QDetail.MasterSource = dsMaster   QDetail.MasterFields = ''OrderID''';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA057
    (
      RuleID   : 'SCA057';
      Name     : 'Form has many DB components - split DataModule';
      ShortDesc: 'Aggregated hint: form holds >= N DB components';
      BadEx    : '(TForm with 5+ TFDQuery/TFDConnection components)';
      GoodEx   : '(move all DB components to a TDataModule)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA058
    (
      RuleID   : 'SCA058';
      Name     : 'UPDATE / DELETE / TRUNCATE without WHERE';
      ShortDesc: 'SQL statement modifies every row - missing WHERE clause';
      BadEx    : 'Q.SQL.Text := ''UPDATE Users SET Active=0'';';
      GoodEx   : 'Q.SQL.Text := ''UPDATE Users SET Active=0 WHERE Id=:id'';';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA059
    (
      RuleID   : 'SCA059';
      Name     : 'Format() float spec without TFormatSettings';
      ShortDesc: '%.2f / %.3f without explicit TFormatSettings - comma vs dot decimal trap';
      BadEx    : 'S := Format(''%.2f'', [Price]);';
      GoodEx   : 'S := Format(''%.2f'', [Price], TFormatSettings.Invariant);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA059:same:pass-formatsettings-explicitly,SCA059.2:changes:pass-tformatsettings-invariant'
    ),
    // SCA060
    (
      RuleID   : 'SCA060';
      Name     : 'goto statement';
      ShortDesc: '`goto` weakens structured control flow';
      BadEx    : 'label MyExit;' + #13#10 + 'begin' + #13#10 + '  if Failed then goto MyExit;' + #13#10 +
        '  ...' + #13#10 + '  MyExit:' + #13#10 + 'end;';
      GoodEx   : 'if Failed then Exit;' + #13#10 + '...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA060:same:replace-goto-with-exit'
    ),
    // SCA061
    (
      RuleID   : 'SCA061';
      Name     : 'Tab character in source';
      ShortDesc: 'Tab characters render inconsistently across editors - use spaces';
      BadEx    : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '<TAB>DoStuff;' + #13#10 + 'end;';
      GoodEx   : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  DoStuff;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA061:same:replace-tabs-in-this-line-with-spaces,SCA061.2:same:replace-all-tabs-in-this-file'
    ),
    // SCA062
    (
      RuleID   : 'SCA062';
      Name     : 'Source line too long';
      ShortDesc: 'Line exceeds 120 characters - wrap or extract subexpression';
      BadEx    : 'Result := SomeReallyLongFunction(ArgumentOne, ArgumentTwo, ArgumentThree, ArgumentFour, ArgumentFive, ArgumentSix, ArgumentSeven);';
      GoodEx   : 'Result := SomeReallyLongFunction(' + #13#10 +
        '  ArgumentOne, ArgumentTwo, ArgumentThree, ArgumentFour,' + #13#10 +
        '  ArgumentFive, ArgumentSix, ArgumentSeven);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA063
    (
      RuleID   : 'SCA063';
      Name     : 'Trailing whitespace';
      ShortDesc: 'Line ends with space or tab - hygiene for diffs';
      BadEx    : '  DoStuff;   <-- trailing spaces';
      GoodEx   : '  DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA063:same:remove-trailing-whitespace'
    ),
    // SCA064
    (
      RuleID   : 'SCA064';
      Name     : 'Pascal keyword not lowercase';
      ShortDesc: 'Pascal keywords (`begin`/`end`/`procedure`/...) should be lowercase';
      BadEx    : 'Procedure Foo;' + #13#10 + 'Begin' + #13#10 + '  If X then DoStuff;' + #13#10 + 'End;';
      GoodEx   : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  if X then DoStuff;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA064:same:write-in-lowercase'
    ),
    // SCA065
    (
      RuleID   : 'SCA065';
      Name     : 'NOSONAR suppression marker';
      ShortDesc: '`// NOSONAR` marker should not silence findings - audit usage';
      BadEx    : 'Dispose(P); // NOSONAR - we know about this';
      GoodEx   : '// noinspection - covered by integration test' + #13#10 + 'Dispose(P);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA065:changes:replace-nosonar-with-noinspection-all-marker'
    ),
    // SCA066
    (
      RuleID   : 'SCA066';
      Name     : 'Empty argument list';
      ShortDesc: '`Foo()` should be `Foo;` - drop empty parens';
      BadEx    : 'MyProc();' + #13#10 + 'Result := MyFunc();';
      GoodEx   : 'MyProc;' + #13#10 + 'Result := MyFunc;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA066:same:remove-empty-parentheses'
    ),
    // SCA067
    (
      RuleID   : 'SCA067';
      Name     : 'Inline assembly block';
      ShortDesc: '`asm...end` block - prefer Pascal + compiler intrinsics';
      BadEx    : 'function Cpuid: Cardinal;' + #13#10 + 'asm' + #13#10 + '  XOR EAX, EAX' + #13#10 +
        '  CPUID' + #13#10 + 'end;';
      GoodEx   : 'function Cpuid: Cardinal;' + #13#10 + 'begin' + #13#10 + '  Result := GetCpuFeatures;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA068
    (
      RuleID   : 'SCA068';
      Name     : 'Trailing comma in argument list';
      ShortDesc: '`Foo(A, B,)` - drop the comma or add the missing argument';
      BadEx    : 'Excel.Workbooks.Open(FileName,);   // Excel: Variant' + #13#10 +
        'Excel.ActiveWorkbook.SaveAs(NewName, );';
      GoodEx   : 'Excel.Workbooks.Open(FileName);   // Excel: Variant' + #13#10 +
        'Excel.ActiveWorkbook.SaveAs(NewName);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA068:same:remove-trailing-comma'
    ),
    // SCA069
    (
      RuleID   : 'SCA069';
      Name     : 'Integer literal without digit grouping';
      ShortDesc: 'Large integer literals should use `_` separator';
      BadEx    : 'const TIMEOUT_MS = 1800000;' + #13#10 + 'const MAX_BYTES = 10485760;';
      GoodEx   : 'const TIMEOUT_MS = 1_800_000;' + #13#10 + 'const MAX_BYTES = 10_485_760;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA069:same:group-digits-with'
    ),
    // SCA070
    (
      RuleID   : 'SCA070';
      Name     : 'Commented-out code';
      ShortDesc: 'Comment looks like Pascal code - delete or document';
      BadEx    : 'LoadSettings;' + #13#10 + '// FCacheSize := 42;' + #13#10 + 'ApplySettings;';
      GoodEx   : 'LoadSettings;' + #13#10 + '// TODO: re-enable once issue #123 is fixed - see history' +
        #13#10 + 'ApplySettings;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA070:same:delete-commented-out-code'
    ),
    // SCA071
    (
      RuleID   : 'SCA071';
      Name     : 'Unit-level keyword not at column 1';
      ShortDesc: '`unit`/`interface`/`uses`/`implementation`/`initialization`/`finalization` should start at column 1';
      BadEx    : '  implementation' + #13#10 + #13#10 + '  procedure Foo; ...';
      GoodEx   : 'implementation' + #13#10 + #13#10 + 'procedure Foo; ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA071:same:move-keyword-to-column-1'
    ),
    // SCA072
    (
      RuleID   : 'SCA072';
      Name     : 'Redundant boolean comparison';
      ShortDesc: '`X = True` should be `X` (and `X <> False` likewise)';
      BadEx    : 'if Active = True then ...' + #13#10 + 'if Disabled <> False then ...';
      GoodEx   : 'if Active then ...' + #13#10 + 'if Disabled then ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA072:same:remove-redundant-comparison-with-true-false'
    ),
    // SCA073
    (
      RuleID   : 'SCA073';
      Name     : 'Empty interface declaration';
      ShortDesc: 'Interface with no methods/properties carries no contract';
      BadEx    : 'type IServiceMarker = interface end;';
      GoodEx   : 'type ServiceMarkerAttribute = class(TCustomAttribute) end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA074
    (
      RuleID   : 'SCA074';
      Name     : 'Assert without message';
      ShortDesc: '`Assert(cond);` - add a `''why''` message for diagnosis';
      BadEx    : 'Assert(Items.Count > 0);';
      GoodEx   : 'Assert(Items.Count > 0, ''caller must ensure non-empty Items'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA074:same:use-condition-as-assert-message'
    ),
    // SCA075
    (
      RuleID   : 'SCA075';
      Name     : 'Explicit TObject inheritance';
      ShortDesc: '`class(TObject)` is redundant - drop the parens';
      BadEx    : 'type TFoo = class(TObject) ... end;';
      GoodEx   : 'type TFoo = class ... end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA075:same:remove-tobject-from-class-declaration'
    ),
    // SCA076
    (
      RuleID   : 'SCA076';
      Name     : 'Grouped variable / field / parameter declaration';
      ShortDesc: 'Split `A, B: Type` into one declaration per line';
      BadEx    : 'var A, B, C: Integer;' + #13#10 + 'field FX, FY: TPoint;';
      GoodEx   : 'var A: Integer;' + #13#10 + '    B: Integer;' + #13#10 + '    C: Integer;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA076:same:split-grouped-declaration'
    ),
    // SCA077
    (
      RuleID   : 'SCA077';
      Name     : 'Empty begin..end block';
      ShortDesc: 'Empty `begin..end` - delete it or fill in the statement';
      BadEx    : 'if Active then begin end;';
      GoodEx   : 'if Active then Activate;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA077:same:replace-empty-with-do-begin-end-by-call'
    ),
    // SCA078
    (
      RuleID   : 'SCA078';
      Name     : 'Catch-all on root Exception class';
      ShortDesc: '`on E: Exception do` swallows everything including AV/OOM';
      BadEx    : 'try Foo; except on E: Exception do Log(E.Message); end;';
      GoodEx   : 'try Foo; except on E: EDatabaseError do Log(E.Message); end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA079
    (
      RuleID   : 'SCA079';
      Name     : 'Consecutive const/type/var section';
      ShortDesc: 'Two `const`/`type`/`var` blocks in a row should be merged';
      BadEx    : 'const A = 1;' + #13#10 + 'const B = 2;';
      GoodEx   : 'const' + #13#10 + '  A = 1;' + #13#10 + '  B = 2;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA079:same:merge-with-previous-section'
    ),
    // SCA080
    (
      RuleID   : 'SCA080';
      Name     : 'Redundant Exit/Continue before end';
      ShortDesc: '`Exit;` / `Continue;` directly before `end` is a no-op';
      BadEx    : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  DoStuff;' + #13#10 + '  Exit;' + #13#10 +
        'end;';
      GoodEx   : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  DoStuff;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA080:same:remove-redundant'
    ),
    // SCA081
    (
      RuleID   : 'SCA081';
      Name     : 'Multiple class declarations in one file';
      ShortDesc: 'One class per unit makes refactoring easier';
      BadEx    : 'type' + #13#10 + '  TFoo = class ... end;' + #13#10 + '  TBar = class ... end;';
      GoodEx   : '// uFoo.pas' + #13#10 + 'type TFoo = class ... end;' + #13#10 + '// uBar.pas' + #13#10 +
        'type TBar = class ... end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA082
    (
      RuleID   : 'SCA082';
      Name     : 'Double semicolon';
      ShortDesc: '`;;` - drop the extra semicolon';
      BadEx    : 'DoStuff;;';
      GoodEx   : 'DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA082:same:remove-extra-semicolon'
    ),
    // SCA083
    (
      RuleID   : 'SCA083';
      Name     : 'Empty finally block';
      ShortDesc: '`try ... finally end;` has no cleanup - either add it or drop the finally';
      BadEx    : 'Stream := TFileStream.Create(P);' + #13#10 + 'try' + #13#10 + '  ...' + #13#10 + 'finally' +
        #13#10 + 'end;';
      GoodEx   : 'Stream := TFileStream.Create(P);' + #13#10 + 'try' + #13#10 + '  ...' + #13#10 + 'finally' +
        #13#10 + '  Stream.Free;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA083:same:remove-empty-try-finally'
    ),
    // SCA084
    (
      RuleID   : 'SCA084';
      Name     : 'Redundant Assigned + nil check';
      ShortDesc: '`Assigned(X) and (X <> nil)` - drop the nil check';
      BadEx    : 'if Assigned(Obj) and (Obj <> nil) then ...';
      GoodEx   : 'if Assigned(Obj) then ...';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA084:same:remove-redundant-comparison-with-nil'
    ),
    // SCA085
    (
      RuleID   : 'SCA085';
      Name     : 'X.Free; X := nil; should be FreeAndNil(X)';
      ShortDesc: 'Use `FreeAndNil(X)` instead of `X.Free; X := nil;`';
      BadEx    : 'Obj.Free;' + #13#10 + 'Obj := nil;';
      GoodEx   : 'FreeAndNil(Obj);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA085:same:use-freeandnil'
    ),
    // SCA086
    (
      RuleID   : 'SCA086';
      Name     : 'Avoid out parameter modifier';
      ShortDesc: 'Prefer `var` over `out` (out has surprising semantics)';
      BadEx    : 'procedure Foo(out S: string);';
      GoodEx   : 'procedure Foo(var S: string);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA086:depends:replace-out-with-var-for'
    ),
    // SCA087
    (
      RuleID   : 'SCA087';
      Name     : 'Empty visibility section in class';
      ShortDesc: '`public`/`private`/... section header with no members';
      BadEx    : 'type TFoo = class' + #13#10 + '  public' + #13#10 + '  private' + #13#10 +
        '    FX: Integer;' + #13#10 + '  end;';
      GoodEx   : 'type TFoo = class' + #13#10 + '  private' + #13#10 + '    FX: Integer;' + #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA087:same:remove-empty-visibility-section'
    ),
    // SCA088
    (
      RuleID   : 'SCA088';
      Name     : 'Legacy unit-init begin..end.';
      ShortDesc: 'Use `initialization..end.` instead of legacy `begin..end.`';
      BadEx    : '// at end of unit:' + #13#10 + 'begin' + #13#10 + '  RegisterClass(TFoo);' + #13#10 +
        'end.';
      GoodEx   : 'initialization' + #13#10 + '  RegisterClass(TFoo);' + #13#10 + 'end.';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA088:same:replace-begin-with-initialization'
    ),
    // SCA089
    (
      RuleID   : 'SCA089';
      Name     : 'Public field in class';
      ShortDesc: 'Public field breaks encapsulation - use a property';
      BadEx    : 'type TFoo = class' + #13#10 + '  public' + #13#10 + '    Count: Integer;' + #13#10 +
        '  end;';
      GoodEx   : 'type TFoo = class' + #13#10 + '  private' + #13#10 + '    FCount: Integer;' + #13#10 +
        '  public' + #13#10 + '    property Count: Integer read FCount write FCount;' + #13#10 +
        '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA090
    (
      RuleID   : 'SCA090';
      Name     : 'Nested try block';
      ShortDesc: 'Nested `try..end` - consider extracting inner try into a method';
      BadEx    : 'try' + #13#10 + '  try' + #13#10 + '    DoStuff;' + #13#10 + '  finally' + #13#10 +
        '    Cleanup;' + #13#10 + '  end;' + #13#10 + 'except' + #13#10 + '  Log;' + #13#10 + 'end;';
      GoodEx   : 'ProtectedDoStuff;  // helper wraps the inner try';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA091
    (
      RuleID   : 'SCA091';
      Name     : 'Large case statement';
      ShortDesc: '`case` with >= 10 branches - consider polymorphism / dispatch table';
      BadEx    : 'case Op of' + #13#10 + '  opA: ...; opB: ...; opC: ...; opD: ...; opE: ...;' + #13#10 +
        '  opF: ...; opG: ...; opH: ...; opI: ...; opJ: ...;' + #13#10 + 'end;';
      GoodEx   : 'FOperations[Op].Execute;  // dispatch table';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA092
    (
      RuleID   : 'SCA092';
      Name     : 'Unit contains no declarations';
      ShortDesc: 'Unit has no type/const/var/procedure/function - delete or fill in';
      BadEx    : 'unit X;' + #13#10 + 'interface' + #13#10 + 'implementation' + #13#10 + 'end.';
      GoodEx   : '// delete the file';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA093
    (
      RuleID   : 'SCA093';
      Name     : 'Multiple inherited calls in one method';
      ShortDesc: 'Two or more `inherited;` in the same method - parent side-effects run twice';
      BadEx    : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  inherited;' + #13#10 + '  DoStuff;' +
        #13#10 + '  inherited;' + #13#10 + 'end;';
      GoodEx   : 'procedure Foo;' + #13#10 + 'begin' + #13#10 + '  inherited;' + #13#10 + '  DoStuff;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA093:changes:remove-second-duplicate-inherited-call,SCA093.2:changes:remove-first-duplicate-inherited-call'
    ),
    // SCA094
    (
      RuleID   : 'SCA094';
      Name     : 'Redundant double parentheses';
      ShortDesc: '`((Ident))` - drop the inner parens';
      BadEx    : 'if ((Active)) then ...' + #13#10 + 'Result := ((42));';
      GoodEx   : 'if Active then ...' + #13#10 + 'Result := 42;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA094:same:remove-redundant-inner-parentheses'
    ),
    // SCA095
    (
      RuleID   : 'SCA095';
      Name     : 'Consecutive visibility section';
      ShortDesc: 'Same `public`/`private`/etc. section appears twice in one class';
      BadEx    : 'type TFoo = class' + #13#10 + '  private FX: Integer;' + #13#10 + '  public procedure A;' +
        #13#10 + '  private FY: Integer;' + #13#10 + '  end;';
      GoodEx   : 'type TFoo = class' + #13#10 + '  private' + #13#10 + '    FX, FY: Integer;' + #13#10 +
        '  public procedure A;' + #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA096
    (
      RuleID   : 'SCA096';
      Name     : 'Constructor without inherited call';
      ShortDesc: 'Constructor missing `inherited Create` - parent stays uninitialized';
      BadEx    : 'constructor TFoo.Create;' + #13#10 + 'begin' + #13#10 + '  FX := 0;' + #13#10 + 'end;';
      GoodEx   : 'constructor TFoo.Create;' + #13#10 + 'begin' + #13#10 + '  inherited;' + #13#10 +
        '  FX := 0;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA096:depends:call-first-in-constructor'
    ),
    // SCA097
    (
      RuleID   : 'SCA097';
      Name     : 'Destructor without inherited call';
      ShortDesc: 'Destructor missing `inherited Destroy` - parent cleanup is skipped (leak risk)';
      BadEx    : 'destructor TFoo.Destroy;' + #13#10 + 'begin' + #13#10 + '  FreeAndNil(FBar);' + #13#10 +
        'end;';
      GoodEx   : 'destructor TFoo.Destroy;' + #13#10 + 'begin' + #13#10 + '  FreeAndNil(FBar);' + #13#10 +
        '  inherited;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA097:depends:call-inherited-last-in-destructor'
    ),
    // SCA098
    (
      RuleID   : 'SCA098';
      Name     : 'Redundant conditional assignment';
      ShortDesc: '`if Cond then X := True else X := False` should be `X := Cond`';
      BadEx    : 'if Active then Result := True else Result := False;';
      GoodEx   : 'Result := Active;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA098:same:assign-condition-to-directly'
    ),
    // SCA099
    (
      RuleID   : 'SCA099';
      Name     : 'Asymmetric begin/end in if/else';
      ShortDesc: 'then-branch uses `begin..end` but else-branch is a single statement';
      BadEx    : 'if Active then' + #13#10 + 'begin' + #13#10 + '  DoA;' + #13#10 + '  DoB;' + #13#10 + 'end' +
        #13#10 + 'else' + #13#10 + '  DoC;';
      GoodEx   : 'if Active then' + #13#10 + 'begin' + #13#10 + '  DoA;' + #13#10 + '  DoB;' + #13#10 + 'end' +
        #13#10 + 'else' + #13#10 + 'begin' + #13#10 + '  DoC;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA099:same:put-branch-in-begin-end'
    ),
    // SCA100
    (
      RuleID   : 'SCA100';
      Name     : 'Pointer type alias not prefixed with P';
      ShortDesc: '`Foo = ^Bar` should be `PBar = ^Bar` (P-prefix convention)';
      BadEx    : 'type TIntPtr = ^Integer;';
      GoodEx   : 'type PInteger = ^Integer;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA101
    (
      RuleID   : 'SCA101';
      Name     : 'Branch without begin..end block';
      ShortDesc: '`then`/`else`/`do <stmt>` - prefer explicit `begin..end`';
      BadEx    : 'if Active then DoStuff;';
      GoodEx   : 'if Active then' + #13#10 + 'begin' + #13#10 + '  DoStuff;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA101:same:put-branch-in-begin-end'
    ),
    // SCA102
    (
      RuleID   : 'SCA102';
      Name     : 'Nested routine inside another method';
      ShortDesc: 'Local nested procedure/function - extract to unit-level';
      BadEx    : 'procedure Outer;' + #13#10 + '  procedure Inner; begin DoX; end;' + #13#10 + 'begin' +
        #13#10 + '  Inner;' + #13#10 + 'end;';
      GoodEx   : 'procedure Inner; begin DoX; end;' + #13#10 + 'procedure Outer;' + #13#10 + 'begin' + #13#10 +
        '  Inner;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA103
    (
      RuleID   : 'SCA103';
      Name     : 'Class field not prefixed with F';
      ShortDesc: 'Class fields should follow `F<Name>` convention';
      BadEx    : 'type TFoo = class' + #13#10 + '  private' + #13#10 + '    Counter: Integer;' + #13#10 +
        '  end;';
      GoodEx   : 'type TFoo = class' + #13#10 + '  private' + #13#10 + '    FCounter: Integer;' + #13#10 +
        '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA104
    (
      RuleID   : 'SCA104';
      Name     : 'Class/record type not prefixed with T';
      ShortDesc: 'Class and record type aliases should start with `T`';
      BadEx    : 'type Counter = class' + #13#10 + '  ...' + #13#10 + '  end;';
      GoodEx   : 'type TCounter = class' + #13#10 + '  ...' + #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA105
    (
      RuleID   : 'SCA105';
      Name     : 'Interface type not prefixed with I';
      ShortDesc: 'Interface aliases should start with `I` (`IFoo = interface`)';
      BadEx    : 'type Service = interface [''{...}''] end;';
      GoodEx   : 'type IService = interface [''{...}''] end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA106
    (
      RuleID   : 'SCA106';
      Name     : 'Method not in PascalCase';
      ShortDesc: 'Methods should start with an uppercase letter (PascalCase)';
      BadEx    : 'procedure doStuff;';
      GoodEx   : 'procedure DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA106:same:write-method-name-as'
    ),
    // SCA107
    (
      RuleID   : 'SCA107';
      Name     : 'Public member could be strict private';
      ShortDesc: 'Public member is referenced ONLY by methods of its declaring class - `strict private` reaches the strongest encapsulation';
      BadEx    : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  public' + #13#10 +
        '    procedure Helper;       // only TFoo.Run calls it' + #13#10 + '    procedure Run;' +
        #13#10 + '  end;';
      GoodEx   : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  strict private' + #13#10 +
        '    procedure Helper;' + #13#10 + '  public' + #13#10 + '    procedure Run;' + #13#10 +
        '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA107:same:move-declaration-to-strict-private-section'
    ),
    // SCA108
    (
      RuleID   : 'SCA108';
      Name     : 'TThread.Synchronize from destructor';
      ShortDesc: 'Synchronize() called from destructor Destroy - a self-freeing thread blocks there until the main thread runs the call, and hangs if the main thread does not';
      BadEx    : 'destructor TWorker.Destroy;' + #13#10 + 'begin' + #13#10 +
        '  Synchronize(procedure begin Form1.Log(''done'') end);  // worker blocks until the main thread runs this' +
        #13#10 + '  inherited;' + #13#10 + 'end;';
      GoodEx   : 'procedure TWorker.WorkerTerminated(Sender: TObject);  // in the constructor:' + #13#10 +
        'begin                                                 //   OnTerminate := WorkerTerminated;' +
        #13#10 + '  Form1.Log(''done'');   // OnTerminate runs in the main thread, before Destroy' +
        #13#10 + 'end;' + #13#10 + #13#10 + 'destructor TWorker.Destroy;' + #13#10 + 'begin' +
        #13#10 + '  inherited;   // no Synchronize here' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA109
    (
      RuleID   : 'SCA109';
      Name     : 'Lock acquired without try/finally release';
      ShortDesc: 'TCriticalSection / Monitor / WinAPI lock taken without enclosing try..finally - exception leaves the lock held';
      BadEx    : 'FLock.Enter;' + #13#10 + 'DoWork;     // exception here leaves FLock held forever' + #13#10 +
        'FLock.Leave;';
      GoodEx   : 'FLock.Enter;' + #13#10 + 'try' + #13#10 + '  DoWork;' + #13#10 + 'finally' + #13#10 +
        '  FLock.Leave;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA109:changes:release-lock-in-try-finally-block'
    ),
    // SCA110
    (
      RuleID   : 'SCA110';
      Name     : 'String concatenation in loop';
      ShortDesc: '`s := s + x` inside for/while/repeat - quadratic reallocations';
      BadEx    : 'for i := 0 to High(Names) do' + #13#10 + '  s := s + Names[i] + '', '';';
      GoodEx   : 'var SB := TStringBuilder.Create;' + #13#10 + 'try' + #13#10 +
        '  for i := 0 to High(Names) do' + #13#10 + '    SB.Append(Names[i]).Append('', '');' +
        #13#10 + '  s := SB.ToString;' + #13#10 + 'finally SB.Free; end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA111
    (
      RuleID   : 'SCA111';
      Name     : 'ParamByName(...) called in loop';
      ShortDesc: '`Query.ParamByName(''x'').AsXxx := ...` inside a loop - linear lookup per iteration';
      BadEx    : 'for i := 0 to High(Ids) do begin' + #13#10 + '  Q.ParamByName(''id'').AsInteger := Ids[i];' +
        #13#10 + '  Q.ExecSQL;' + #13#10 + 'end;';
      GoodEx   : 'var P := Q.ParamByName(''id'');' + #13#10 + 'for i := 0 to High(Ids) do begin' + #13#10 +
        '  P.AsInteger := Ids[i];' + #13#10 + '  Q.ExecSQL;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA111:changes:move-before-loop'
    ),
    // SCA112
    (
      RuleID   : 'SCA112';
      Name     : 'FieldByName(...) called in loop';
      ShortDesc: '`DataSet.FieldByName(''x'').AsXxx` inside a loop - linear lookup per row';
      BadEx    : 'while not Q.Eof do begin' + #13#10 +
        '  Total := Total + Q.FieldByName(''Amount'').AsCurrency;' + #13#10 + '  Q.Next;' + #13#10 +
        'end;';
      GoodEx   : 'var Amt := Q.FieldByName(''Amount'');' + #13#10 + 'while not Q.Eof do begin' + #13#10 +
        '  Total := Total + Amt.AsCurrency;' + #13#10 + '  Q.Next;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA112:changes:move-before-loop'
    ),
    // SCA113
    (
      RuleID   : 'SCA113';
      Name     : 'TThread.Resume is deprecated';
      ShortDesc: '`MyThread.Resume` - use `MyThread.Start` (since Delphi 2010)';
      BadEx    : 'MyThread := TWorkerThread.Create(True);' + #13#10 + 'MyThread.Resume;';
      GoodEx   : 'MyThread := TWorkerThread.Create(True);' + #13#10 + 'MyThread.Start;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA113:same:use-start-instead-of-resume'
    ),
    // SCA114
    (
      RuleID   : 'SCA114';
      Name     : 'TThread freed with FreeAndNil - review shutdown';
      ShortDesc: '`FreeAndNil(MyThread)` with no nearby `Terminate` - a review hint, not a proven defect: `TThread.Destroy` ends the thread itself; check `Execute`, the thread''s destructor and `FreeOnTerminate`';
      BadEx    : 'type' + #13#10 + '  TWorkerThread = class(TThread)' + #13#10 + '  protected' + #13#10 +
        '    procedure Execute; override;' + #13#10 + '  end;' + #13#10 + #13#10 + 'var' + #13#10 +
        '  FWorkerThread: TWorkerThread;' + #13#10 + #13#10 + 'procedure TWorkerThread.Execute;' +
        #13#10 + 'begin' + #13#10 + '  RunLongJob;                 // never looks at Terminated' +
        #13#10 + 'end;' + #13#10 + #13#10 + 'procedure TMainForm.BtnStopClick(Sender: TObject);' +
        #13#10 + 'begin' + #13#10 +
        '  FreeAndNil(FWorkerThread);  // waits until RunLongJob has returned' + #13#10 + 'end;';
      GoodEx   : 'type' + #13#10 + '  TWorkerThread = class(TThread)' + #13#10 + '  private' + #13#10 +
        '    FQueue: TList;' + #13#10 + '  protected' + #13#10 + '    procedure Execute; override;' +
        #13#10 + '  public' + #13#10 + '    destructor Destroy; override;' + #13#10 + '  end;' +
        #13#10 + #13#10 + 'var' + #13#10 + '  FWorkerThread: TWorkerThread;' + #13#10 + #13#10 +
        'procedure TWorkerThread.Execute;' + #13#10 + 'begin' + #13#10 + '  while not Terminated do' +
        #13#10 + '    DoStep;' + #13#10 + 'end;' + #13#10 + #13#10 +
        'destructor TWorkerThread.Destroy;' + #13#10 + 'begin' + #13#10 +
        '  inherited;                  // ends the thread first' + #13#10 +
        '  FreeAndNil(FQueue);         // Execute no longer runs' + #13#10 + 'end;' + #13#10 +
        #13#10 + 'procedure TMainForm.BtnStopClick(Sender: TObject);' + #13#10 + 'begin' + #13#10 +
        '  FreeAndNil(FWorkerThread);  // Destroy ends the thread itself' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA115
    (
      RuleID   : 'SCA115';
      Name     : 'Plaintext HTTP URL';
      ShortDesc: '`''http://...''` literal for a remote endpoint - MITM-vulnerable';
      BadEx    : 'Url := ''http://api.contoso-shop.de/v1/users'';';
      GoodEx   : 'Url := ''https://api.contoso-shop.de/v1/users'';';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA115:changes:use-https-instead-of-http'
    ),
    // SCA116
    (
      RuleID   : 'SCA116';
      Name     : 'TLS verification disabled';
      ShortDesc: 'Empty `SecureProtocols`, `IgnoreCertificateErrors := True`, or `OnVerifyPeer := nil`';
      BadEx    : 'Client.SecureProtocols := [];' + #13#10 + 'Client.IgnoreCertificateErrors := True;';
      GoodEx   : 'Client.SecureProtocols := [TLSv1_2, TLSv1_3];' + #13#10 +
        'Client.OnVerifyPeer := VerifyPinnedFingerprint;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA117
    (
      RuleID   : 'SCA117';
      Name     : 'Public member missing doc comment';
      ShortDesc: 'Public method or property in `interface` section with no doc comment directly above';
      BadEx    : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  public' + #13#10 + '    procedure Run;' +
        #13#10 + '  end;';
      GoodEx   : 'type' + #13#10 + '  TFoo = class' + #13#10 + '  public' + #13#10 +
        '    /// <summary>Starts the worker.</summary>' + #13#10 + '    procedure Run;' + #13#10 +
        '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA117:same:insert-documentation-skeleton'
    ),
    // SCA118
    (
      RuleID   : 'SCA118';
      Name     : 'Exception class without `E` prefix';
      ShortDesc: '`class(Exception)`-Descendant should follow Delphi-RTL `E<Name>` convention';
      BadEx    : 'type' + #13#10 + '  MyError = class(Exception);';
      GoodEx   : 'type' + #13#10 + '  EMyError = class(Exception);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA118:same:rename-exception-class-to'
    ),
    // SCA119
    (
      RuleID   : 'SCA119';
      Name     : 'Local constant not in UPPER_SNAKE_CASE';
      ShortDesc: '`const X = 42;` inside a method - prefer UPPER_SNAKE_CASE for numeric constants';
      BadEx    : 'procedure Foo;' + #13#10 + 'const' + #13#10 + '  MaxRetries = 3;' + #13#10 +
        'begin ... end;';
      GoodEx   : 'procedure Foo;' + #13#10 + 'const' + #13#10 + '  MAX_RETRIES = 3;' + #13#10 +
        'begin ... end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA119:same:rename-constant-to'
    ),
    // SCA120
    (
      RuleID   : 'SCA120';
      Name     : 'Exception constructed but never raised';
      ShortDesc: '`EFoo.Create(''msg'');` allocates an exception object without `raise` - the error path is silently skipped';
      BadEx    : 'procedure Validate(x: Integer);' + #13#10 + 'begin' + #13#10 + '  if x < 0 then' + #13#10 +
        '    EArgumentOutOfRangeException.Create(''x negative'');  // never raised!' + #13#10 +
        'end;';
      GoodEx   : 'procedure Validate(x: Integer);' + #13#10 + 'begin' + #13#10 + '  if x < 0 then' + #13#10 +
        '    raise EArgumentOutOfRangeException.Create(''x negative'');' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA120:changes:raise-exception'
    ),
    // SCA121
    (
      RuleID   : 'SCA121';
      Name     : 'Function never assigns Result';
      ShortDesc: 'Function body finishes without writing `Result` (or `<FunctionName> := ...`) - return value is undefined';
      BadEx    : 'function GetCount(L: TList): Integer;' + #13#10 + 'begin' + #13#10 + '  if L = nil then' +
        #13#10 + '    LogMessage(''nil list'');' + #13#10 + '  // Result never set -> garbage' +
        #13#10 + 'end;';
      GoodEx   : 'function GetCount(L: TList): Integer;' + #13#10 + 'begin' + #13#10 + '  Result := 0;' +
        #13#10 + '  if L <> nil then' + #13#10 + '    Result := L.Count;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA121:changes:initialize-result-with'
    ),
    // SCA122
    (
      RuleID   : 'SCA122';
      Name     : 'Re-raise of bound exception variable';
      ShortDesc: '`on E: T do ... raise E;` discards the original stack trace - use bare `raise;` to keep it';
      BadEx    : 'try' + #13#10 + '  RiskyCall;' + #13#10 + 'except' + #13#10 + '  on E: EDivByZero do' +
        #13#10 + '  begin' + #13#10 + '    Log(E.Message);' + #13#10 +
        '    raise E;          // loses original trace' + #13#10 + '  end;' + #13#10 + 'end;';
      GoodEx   : 'try' + #13#10 + '  RiskyCall;' + #13#10 + 'except' + #13#10 + '  on E: EDivByZero do' +
        #13#10 + '  begin' + #13#10 + '    Log(E.Message);' + #13#10 +
        '    raise;            // preserves trace' + #13#10 + '  end;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA122:same:use-raise-to-keep-original-stack-trace'
    ),
    // SCA123
    (
      RuleID   : 'SCA123';
      Name     : 'Type-cast immediately before Free / Destroy';
      ShortDesc: '`TFoo(x).Free` - the type-cast has no effect on which Destroy runs (Destroy is virtual)';
      BadEx    : 'procedure Cleanup(L: TObject);' + #13#10 + 'begin' + #13#10 +
        '  TStringList(L).Free;     // cast has no effect on dispatch' + #13#10 + 'end;';
      GoodEx   : 'procedure Cleanup(L: TObject);' + #13#10 + 'begin' + #13#10 +
        '  L.Free;                  // virtual Destroy resolves at runtime' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA123:same:remove-cast-to-before-free'
    ),
    // SCA124
    (
      RuleID   : 'SCA124';
      Name     : 'Constructor invoked on instance instead of class';
      ShortDesc: '`obj.Create` - invokes constructor as method on an existing instance, skips allocation and re-runs field initialisation over live data';
      BadEx    : 'procedure Reset;' + #13#10 + 'var list: TStringList;' + #13#10 + 'begin' + #13#10 +
        '  list := TStringList.Create;' + #13#10 + '  ...' + #13#10 +
        '  list.Create;            // no allocation, re-initialises the existing object' + #13#10 +
        'end;';
      GoodEx   : 'procedure Reset;' + #13#10 + 'var list: TStringList;' + #13#10 + 'begin' + #13#10 +
        '  list := TStringList.Create;' + #13#10 + '  ...' + #13#10 +
        '  list.Clear;             // or FreeAndNil + new TStringList.Create' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA125
    (
      RuleID   : 'SCA125';
      Name     : 'Override whose entire body is `inherited;`';
      ShortDesc: 'An override that only forwards to the parent serves no purpose - remove it';
      BadEx    : 'type' + #13#10 + '  TFooSubclass = class(TFoo)' + #13#10 + '  protected' + #13#10 +
        '    procedure Paint; override;' + #13#10 + '  end;' + #13#10 + #13#10 +
        'procedure TFooSubclass.Paint;' + #13#10 + 'begin' + #13#10 +
        '  inherited;     // adds nothing - drop this whole override' + #13#10 + 'end;';
      GoodEx   : '// Remove both the declaration and the implementation. The' + #13#10 +
        '// parent''s Paint is reached by normal virtual dispatch.';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA125:same:remove-empty-override'
    ),
    // SCA126
    (
      RuleID   : 'SCA126';
      Name     : 'Use Assigned() instead of `= nil` / `<> nil`';
      ShortDesc: 'Pascal convention: `Assigned(x)` and `not Assigned(x)` are the canonical nil-checks';
      BadEx    : 'if Obj = nil then' + #13#10 + '  Exit;' + #13#10 + 'if Obj <> nil then' + #13#10 +
        '  Obj.DoStuff;';
      GoodEx   : 'if not Assigned(Obj) then' + #13#10 + '  Exit;' + #13#10 + 'if Assigned(Obj) then' + #13#10 +
        '  Obj.DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA126:same:use-assigned-instead-of-comparing-with-nil'
    ),
    // SCA127
    (
      RuleID   : 'SCA127';
      Name     : 'Raise the bare `Exception` base class instead of a specific subclass';
      ShortDesc: '`raise Exception.Create(''...'')` - the base class carries no semantic information, callers cannot filter selectively';
      BadEx    : 'if x < 0 then' + #13#10 + '  raise Exception.Create(''x is negative'');';
      GoodEx   : 'if x < 0 then' + #13#10 +
        '  raise EArgumentOutOfRangeException.CreateFmt(''x = %d'', [x]);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA127:changes:raise-eargumentexception-instead-wrong-argument,SCA127.2:changes:raise-einvalidopexception-instead-invalid-state'
    ),
    // SCA128
    (
      RuleID   : 'SCA128';
      Name     : 'Locale-dependent format call without explicit TFormatSettings';
      ShortDesc: '`StrToDate(s)`, `FormatFloat(...)` etc. without TFormatSettings depend on the system locale - breaks across machines / users';
      BadEx    : 'var d := StrToDate(UserInput);     // breaks under EN locale' + #13#10 +
        'WriteLn(DateToStr(Now));';
      GoodEx   : 'var LFormatSettings := TFormatSettings.Invariant;' + #13#10 +
        'var d := StrToDate(UserInput, LFormatSettings);' + #13#10 +
        'WriteLn(DateToStr(Now, LFormatSettings));';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA128:same:pass-formatsettings-explicitly,SCA128.2:changes:pass-tformatsettings-invariant'
    ),
    // SCA129
    (
      RuleID   : 'SCA129';
      Name     : 'Cast from string to 8-bit string type without explicit encoding';
      ShortDesc: '`AnsiString(s)` / `RawByteString(s)` / `ShortString(s)` silently drops characters outside the active code page';
      BadEx    : 'var u: UnicodeString;' + #13#10 + 'var a: AnsiString;' + #13#10 +
        'u := ''Smiley: '' + #$1F600;' + #13#10 +
        'a := AnsiString(u);          // smiley becomes ''?''' + #13#10 +
        'logStream.WriteString(a);';
      GoodEx   : 'var u: UnicodeString;' + #13#10 + 'u := ''Smiley: '' + #$1F600;' + #13#10 +
        'logStream.WriteString(UTF8Encode(u));   // explicit, full Unicode';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA130
    (
      RuleID   : 'SCA130';
      Name     : 'Cast of Char value to PChar reinterprets codepoint as pointer';
      ShortDesc: '`PChar(''A'')` is not `PChar("A")` - the cast treats the 16-bit codepoint as a raw memory address';
      BadEx    : 'var p: PChar;' + #13#10 + 'p := PChar(''A'');           // p = $00000041 (not a string)' +
        #13#10 + 'ShowMessage(p);              // access violation';
      GoodEx   : 'var p: PChar;' + #13#10 + 'p := PChar(string(''A''));    // explicit string wrap' + #13#10 +
        'ShowMessage(p);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA131
    (
      RuleID   : 'SCA131';
      Name     : 'IfThen() evaluates both branches - no short-circuit';
      ShortDesc: '`Math.IfThen(cond, A(), B())` / `StrUtils.IfThen` are normal functions - both arms run before the function is called';
      BadEx    : 'x := Math.IfThen(IsCacheHit, FetchFromCache(Key), FetchFromDb(Key));' + #13#10 +
        '//                            both calls run every time';
      GoodEx   : 'if IsCacheHit then' + #13#10 + '  x := FetchFromCache(Key)' + #13#10 + 'else' + #13#10 +
        '  x := FetchFromDb(Key);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA131:changes:replace-ifthen-with-if-then-else'
    ),
    // SCA132
    (
      RuleID   : 'SCA132';
      Name     : 'except on E: Exception catches every error';
      ShortDesc: '`on E: Exception do ...` catches the base class and therefore every descendant, including system exceptions that should not be silenced (EOutOfMemory, EAccessViolation, EAbort)';
      BadEx    : 'try' + #13#10 + '  ParseConfig(s);' + #13#10 + 'except' + #13#10 +
        '  on E: Exception do        // swallows EOutOfMemory / EAbort / ...' + #13#10 +
        '    Log(E.Message);' + #13#10 + 'end;';
      GoodEx   : 'try' + #13#10 + '  ParseConfig(s);' + #13#10 + 'except' + #13#10 +
        '  on E: EConvertError do' + #13#10 + '    Log(E.Message);' + #13#10 +
        '  on E: EFileNotFoundException do' + #13#10 + '    Log(E.Message);' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA133
    (
      RuleID   : 'SCA133';
      Name     : 'Bare raise outside an except/on handler';
      ShortDesc: '`raise;` without an exception expression is only valid *inside* an except handler (re-raise) - Delphi (E2145) and FPC reject it anywhere else';
      BadEx    : 'procedure Foo(x: Integer);' + #13#10 + 'begin' + #13#10 + '  if x < 0 then' + #13#10 +
        '    raise;             // <- not inside a handler: compiler error E2145' + #13#10 + 'end;';
      GoodEx   : 'procedure Foo(x: Integer);' + #13#10 + 'begin' + #13#10 + '  if x < 0 then' + #13#10 +
        '    raise EArgumentException.CreateFmt(''x = %d (must be >= 0)'', [x]);' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA134
    (
      RuleID   : 'SCA134';
      Name     : 'Variable used after Free / FreeAndNil';
      ShortDesc: 'Dereferencing a variable after `Free` or `FreeAndNil` reads a dangling pointer and produces an Access Violation';
      BadEx    : 'L := TStringList.Create;' + #13#10 + 'L.Free;' + #13#10 +
        'L.Add(''x'');           // <- dangling pointer';
      GoodEx   : 'L := TStringList.Create;' + #13#10 + 'try' + #13#10 + '  L.Add(''x'');' + #13#10 +
        'finally' + #13#10 + '  FreeAndNil(L);     // any subsequent L.Method crashes loudly' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA135
    (
      RuleID   : 'SCA135';
      Name     : 'Concrete subclass inherits an abstract method without override';
      ShortDesc: 'Class derives from a base with an `abstract` method but does not override it - calling the method on the subclass instance raises EAbstractError at runtime';
      BadEx    : 'type' + #13#10 + '  TBase = class' + #13#10 + '    procedure DoWork; virtual; abstract;' +
        #13#10 + '  end;' + #13#10 + '  TDerived = class(TBase)' + #13#10 +
        '    // DoWork not overridden -> EAbstractError on call' + #13#10 + '  end;';
      GoodEx   : 'type' + #13#10 + '  TDerived = class(TBase)' + #13#10 + '    procedure DoWork; override;' +
        #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA136
    (
      RuleID   : 'SCA136';
      Name     : 'Constructor allocates fields and raises without try/except';
      ShortDesc: 'Constructor assigns fields with `<Class>.Create` and raises later without try/except - the fields leak unless the destructor frees them';
      BadEx    : 'constructor TFoo.Create;' + #13#10 + 'begin' + #13#10 + '  FList := TStringList.Create;' +
        #13#10 + '  FOther := TOther.Create;' + #13#10 + '  if not Valid then' + #13#10 +
        '    raise EInvalidOp.Create(''bad'');     // <- FList/FOther leak unless Destroy frees them' +
        #13#10 + 'end;';
      GoodEx   : 'constructor TFoo.Create;' + #13#10 + 'begin' + #13#10 + '  FList := TStringList.Create;' +
        #13#10 + '  try' + #13#10 + '    FOther := TOther.Create;' + #13#10 +
        '    if not Valid then' + #13#10 + '      raise EInvalidOp.Create(''bad'');' + #13#10 +
        '  except' + #13#10 + '    FreeAndNil(FOther);' + #13#10 + '    FreeAndNil(FList);' + #13#10 +
        '    raise;' + #13#10 + '  end;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA137
    (
      RuleID   : 'SCA137';
      Name     : 'Int64 target receives product of two 32-bit operands';
      ShortDesc: '`<Int64-var> := <a> * <b>` evaluates the multiplication in 32-bit before widening - overflow truncates silently';
      BadEx    : 'var' + #13#10 + '  BytesTotal: Int64;' + #13#10 + '  SectorCount, SectorSize: Integer;' +
        #13#10 + 'begin' + #13#10 +
        '  BytesTotal := SectorCount * SectorSize;   // <- 32-bit overflow, then widen';
      GoodEx   : 'BytesTotal := Int64(SectorCount) * SectorSize;' + #13#10 +
        '// Cast one operand; the other is auto-promoted; multiplication is 64-bit.';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA137:changes:cast-to-int64-before-multiplying'
    ),
    // SCA138
    (
      RuleID   : 'SCA138';
      Name     : 'Class has too many methods or fields';
      ShortDesc: 'A class with more than 20 methods or more than 15 instance fields concentrates too many responsibilities - hard to test, hard to evolve, hard to review';
      BadEx    : 'TUiController = class             // 60 methods, 80 fields' + #13#10 +
        '  FToolbar, FFilters, FGrid, ...: ...;' + #13#10 + '  procedure BuildToolbar;' + #13#10 +
        '  procedure FilterChange(...);' + #13#10 + '  procedure GridDrawCell(...);' + #13#10 +
        '  // 50 more methods mixing concerns' + #13#10 + 'end;';
      GoodEx   : 'TToolbarSlots    = record ... end;' + #13#10 + 'TFilterController = class ... end;' +
        #13#10 + 'TGridRenderer    = class ... end;' + #13#10 + #13#10 +
        'TUiController = class                // ~10 methods, ~5 fields' + #13#10 +
        '  FToolbar: TToolbarSlots;' + #13#10 + '  FFilter:  TFilterController;' + #13#10 +
        '  FGrid:    TGridRenderer;' + #13#10 + '  procedure Setup;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA139
    (
      RuleID   : 'SCA139';
      Name     : 'Free without subsequent nil-out';
      ShortDesc: '`obj.Free;` without `obj := nil;` (or using FreeAndNil) leaves a dangling pointer - any subsequent use is Use-After-Free';
      BadEx    : 'L := TStringList.Create;' + #13#10 + 'try' + #13#10 + '  L.Add(''x'');' + #13#10 +
        'finally' + #13#10 + '  L.Free;             // <- L still points at freed memory' + #13#10 +
        'end;' + #13#10 + 'WriteLn(L.Count);     // Use-After-Free';
      GoodEx   : 'L := TStringList.Create;' + #13#10 + 'try' + #13#10 + '  L.Add(''x'');' + #13#10 +
        'finally' + #13#10 + '  FreeAndNil(L);      // L is nil; further use raises loudly' + #13#10 +
        'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA139:same:use-freeandnil'
    ),
    // SCA140
    (
      RuleID   : 'SCA140';
      Name     : 'Method has too many Exit statements';
      ShortDesc: 'A method with more than 6 Exit calls has too many return paths - hard to read, hard to test, easy to miss one';
      BadEx    : 'function Find(Id: Integer): TUser;' + #13#10 + 'begin' + #13#10 +
        '  if Id < 0 then begin Result := nil; Exit; end;' + #13#10 +
        '  if not Db.Connected then begin Result := nil; Exit; end;' + #13#10 +
        '  if Db.IsLocked(Id) then begin Result := nil; Exit; end;' + #13#10 +
        '  if Db.IsDeleted(Id) then begin Result := nil; Exit; end;' + #13#10 +
        '  if Db.IsArchived(Id) then begin Result := nil; Exit; end;' + #13#10 +
        '  if not Cache.Has(Id) then begin Result := DbLoad(Id); Exit; end;' + #13#10 +
        '  Result := Cache.Get(Id);' + #13#10 + '  Exit;                              // 7th Exit' +
        #13#10 + 'end;';
      GoodEx   : 'function Find(Id: Integer): TUser;' + #13#10 + 'begin' + #13#10 + '  Result := nil;' +
        #13#10 + '  if (Id < 0) or not Db.Connected then Exit;' + #13#10 +
        '  if Db.IsLocked(Id) or Db.IsDeleted(Id) or Db.IsArchived(Id) then Exit;' + #13#10 +
        '  if Cache.Has(Id) then' + #13#10 + '    Result := Cache.Get(Id)' + #13#10 + '  else' +
        #13#10 + '    Result := DbLoad(Id);' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA141
    (
      RuleID   : 'SCA141';
      Name     : 'Class implementation exceeds 500 lines';
      ShortDesc: 'A class whose declaration + implementation methods span more than 500 lines has too many responsibilities';
      BadEx    : '// TMainForm with 800 lines of business logic mixed with UI handlers,' + #13#10 +
        '// database calls and report generation.';
      GoodEx   : '// Extract verticals into focused classes:' + #13#10 +
        'TReportRunner   = class ... end;     // own unit' + #13#10 +
        'TDataController = class ... end;     // own unit' + #13#10 + #13#10 +
        'TMainForm = class(TForm)' + #13#10 + '  FReport: TReportRunner;' + #13#10 +
        '  FData:   TDataController;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA142
    (
      RuleID   : 'SCA142';
      Name     : 'uses clause is not in alphabetical order';
      ShortDesc: 'Entries in a `uses` clause are not in alphabetical order - merges become non-deterministic and review harder';
      BadEx    : 'uses' + #13#10 + '  System.SysUtils,' + #13#10 + '  System.Classes,' + #13#10 +
        '  System.IOUtils,                    // <- order broken' + #13#10 + '  System.JSON;';
      GoodEx   : 'uses' + #13#10 + '  System.Classes,' + #13#10 + '  System.IOUtils,' + #13#10 +
        '  System.JSON,' + #13#10 + '  System.SysUtils;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA143
    (
      RuleID   : 'SCA143';
      Name     : 'Unit has no descriptive header comment';
      ShortDesc: 'Unit starts with `interface` directly, without an explaining comment block between `unit ...;` and `interface`';
      BadEx    : 'unit MyUnit;' + #13#10 + #13#10 + 'interface' + #13#10 + #13#10 + 'uses ...;';
      GoodEx   : 'unit MyUnit;' + #13#10 + #13#10 +
        '// Database-connection pool: wraps FireDAC TFDConnection setup' + #13#10 +
        '// for the report subsystem. Thread-safe; single instance per app.' + #13#10 + #13#10 +
        'interface' + #13#10 + #13#10 + 'uses ...;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA143:same:insert-header-comment-placeholder'
    ),
    // SCA144
    (
      RuleID   : 'SCA144';
      Name     : 'Float equality / inequality comparison';
      ShortDesc: '`a = b` or `a <> b` between Single/Double/Extended operands is unreliable due to IEEE-754 rounding - use SameValue/Math.IsZero';
      BadEx    : 'var Ratio: Double;' + #13#10 + '...' + #13#10 +
        'if Ratio = 0.5 then DoStuff;     // <- IEEE-754: almost never true after arithmetic';
      GoodEx   : 'uses System.Math;' + #13#10 + '...' + #13#10 +
        'if SameValue(Ratio, 0.5, 1e-9) then DoStuff;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA144:changes:use-instead-of-exact-comparison'
    ),
    // SCA145
    (
      RuleID   : 'SCA145';
      Name     : 'Raise inside destructor without try/except';
      ShortDesc: 'An unprotected `raise` in a destructor aborts the cleanup chain - inherited Destroy and subsequent FreeAndNil calls are skipped, state stays inconsistent';
      BadEx    : 'destructor TFoo.Destroy;' + #13#10 + 'begin' + #13#10 + '  FList.Free;' + #13#10 +
        '  if Bad then raise EInvalidOp.Create(''oops'');   // <- inherited never runs' + #13#10 +
        '  inherited;' + #13#10 + 'end;';
      GoodEx   : 'destructor TFoo.Destroy;' + #13#10 + 'begin' + #13#10 + '  try' + #13#10 +
        '    FList.Free;' + #13#10 + '    if Bad then raise EInvalidOp.Create(''oops'');' + #13#10 +
        '  except' + #13#10 + '    Log(''cleanup error'');' + #13#10 + '  end;' + #13#10 +
        '  inherited;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA146
    (
      RuleID   : 'SCA146';
      Name     : 'Boolean parameter used as internal branching flag';
      ShortDesc: 'A Boolean parameter whose value selects between two completely different code paths is a hidden Strategy - prefer two methods with descriptive names';
      BadEx    : 'procedure SendNotification(const Msg: string; IsError: Boolean);' + #13#10 + 'begin' +
        #13#10 + '  if IsError then Notify(Msg, clRed) else Notify(Msg, clBlack);' + #13#10 + 'end;' +
        #13#10 + '// Caller: SendNotification(s, True);     // True = ???';
      GoodEx   : 'procedure SendErrorNotification(const Msg: string);' + #13#10 +
        'begin Notify(Msg, clRed); end;' + #13#10 + #13#10 +
        'procedure SendInfoNotification(const Msg: string);' + #13#10 +
        'begin Notify(Msg, clBlack); end;' + #13#10 + '// Caller: SendErrorNotification(s);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA147
    (
      RuleID   : 'SCA147';
      Name     : 'Private method has no caller in the unit';
      ShortDesc: 'A private method that is never referenced from any other method in the same unit is dead code - delete it or wire it up';
      BadEx    : 'TFoo = class' + #13#10 + 'private' + #13#10 +
        '  procedure HelperA;            // <- never called' + #13#10 + 'public' + #13#10 +
        '  procedure DoStuff;' + #13#10 + 'end;';
      GoodEx   : 'TFoo = class' + #13#10 + 'public' + #13#10 + '  procedure DoStuff;' + #13#10 + 'end;' +
        #13#10 + '// or call HelperA from DoStuff to make the dependency explicit';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA147:same:delete-unused-private-method'
    ),
    // SCA148
    (
      RuleID   : 'SCA148';
      Name     : 'Instance method never accesses Self - could be a class method';
      ShortDesc: 'A method that uses only its parameters (no Self, no instance fields, no virtual chain) is functionally a class method - mark it as such to express the stateless intent';
      BadEx    : 'function TMath.Add(A, B: Integer): Integer;' + #13#10 + 'begin' + #13#10 +
        '  Result := A + B;          // only uses params, no Self' + #13#10 + 'end;';
      GoodEx   : 'class function TMath.Add(A, B: Integer): Integer;' + #13#10 + 'begin' + #13#10 +
        '  Result := A + B;' + #13#10 + 'end;' + #13#10 +
        '// Caller: TMath.Add(1, 2)   // no instance needed';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA148:same:make-static-class-method'
    ),
    // SCA149
    (
      RuleID   : 'SCA149';
      Name     : 'Method shadows a virtual parent method without `override`';
      ShortDesc: 'A method redeclared in a subclass with the same name as a virtual/dynamic parent method, but without the `override` directive, breaks polymorphism - the compiler issues warning W1010';
      BadEx    : 'TBase = class' + #13#10 + '  procedure DoWork; virtual;' + #13#10 + 'end;' + #13#10 +
        #13#10 + 'TDerived = class(TBase)' + #13#10 +
        '  procedure DoWork;          // <- shadows TBase.DoWork (W1010)' + #13#10 + 'end;';
      GoodEx   : 'TDerived = class(TBase)' + #13#10 + '  procedure DoWork; override;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA149:depends:add-to-declaration'
    ),
    // SCA150
    (
      RuleID   : 'SCA150';
      Name     : 'Boolean comparison is always true / always false';
      ShortDesc: 'Comparisons like `Length(s) >= 0` are tautologies - the Length result is never negative, so the condition can never be false';
      BadEx    : 'if Length(s) >= 0 then DoStuff;   // <- always True' + #13#10 +
        'if Length(s) < 0 then DoOther;    // <- always False';
      GoodEx   : 'if Length(s) > 0 then DoStuff;    // non-empty check' + #13#10 +
        'if Length(s) = 0 then DoOther;    // empty check';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA150:same:remove-always-true-condition'
    ),
    // SCA151
    (
      RuleID   : 'SCA151';
      Name     : 'Function always returns the same literal';
      ShortDesc: 'All paths in the function assign the same literal value to Result - the conditional logic adds no behavioural difference, replace the function with a constant';
      BadEx    : 'function GetTimeout: Integer;' + #13#10 + 'begin' + #13#10 + '  if SlowMode then' + #13#10 +
        '    Result := 30' + #13#10 + '  else' + #13#10 + '    Result := 30;       // <- always 30' +
        #13#10 + 'end;';
      GoodEx   : 'const DEFAULT_TIMEOUT = 30;' + #13#10 + #13#10 + 'function GetTimeout: Integer;' + #13#10 +
        'begin' + #13#10 + '  Result := DEFAULT_TIMEOUT;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA152
    (
      RuleID   : 'SCA152';
      Name     : 'User-visible string assigned as literal';
      ShortDesc: 'Caption/Hint/Text assignments and ShowMessage/MessageDlg calls with literal text bypass resourcestring / i18n - the string cannot be translated or replaced for localisation';
      BadEx    : 'Form1.Caption := ''Mein Programm'';' + #13#10 + 'Button1.Hint  := ''Klick mich'';' + #13#10 +
        'ShowMessage(''Daten gespeichert'');';
      GoodEx   : 'resourcestring' + #13#10 + '  SAppCaption = ''Mein Programm'';' + #13#10 +
        '  SBtnHint    = ''Klick mich'';' + #13#10 + '  SSavedMsg   = ''Daten gespeichert'';' +
        #13#10 + #13#10 + 'Form1.Caption := SAppCaption;' + #13#10 + 'Button1.Hint  := SBtnHint;' +
        #13#10 + 'ShowMessage(SSavedMsg);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA153
    (
      RuleID   : 'SCA153';
      Name     : 'Lock/Unlock pair without try/finally';
      ShortDesc: 'Lock / EnterCriticalSection / TMonitor.Enter with its matching release in the same routine but no try/finally - the exception path leaks the lock and deadlocks the next caller';
      BadEx    : 'FLocker.Lock;' + #13#10 + 'DoStuff;' + #13#10 + 'FLocker.UnLock;';
      GoodEx   : 'FLocker.Lock;' + #13#10 + 'try' + #13#10 + '  DoStuff;' + #13#10 + 'finally' + #13#10 +
        '  FLocker.UnLock;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA153:changes:release-lock-in-try-finally-block'
    ),
    // SCA154
    (
      RuleID   : 'SCA154';
      Name     : 'Move/FillChar with SizeOf(pointer-type)';
      ShortDesc: 'Move, FillChar, CopyMemory, or ZeroMemory called with SizeOf(PXxx) where PXxx is a pointer type - copies only 4/8 bytes (the pointer size) instead of the intended buffer';
      BadEx    : 'var Buf: array[0..255] of Byte; P: PByte;' + #13#10 +
        'Move(Src^, P^, SizeOf(PByte));        // copies 8 bytes (pointer), not the buffer' + #13#10 +
        'FillChar(P^, SizeOf(PInteger), 0);    // zeroes 8 bytes, not the integer';
      GoodEx   : 'Move(Src^, P^, SizeOf(Byte) * Count);  // explicit element count' + #13#10 +
        'FillChar(V, SizeOf(V), 0);             // matches the variable''s size';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA154:changes:use-sizeof-instead-of-pointer-size'
    ),
    // SCA155
    (
      RuleID   : 'SCA155';
      Name     : 'with statement on multiple targets';
      ShortDesc: '`with A, B do` (two or more comma-separated receivers) makes member lookup ambiguous - adding a method to either A or B silently changes the meaning of the body';
      BadEx    : 'with Form1, List1 do' + #13#10 + '  DoStuff;     // From Form1 or List1?';
      GoodEx   : 'Form1.DoStuff;' + #13#10 + 'List1.Sort;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA156
    (
      RuleID   : 'SCA156';
      Name     : 'GetMem / AllocMem without try/finally';
      ShortDesc: 'GetMem / AllocMem / ReallocMem followed by a matching FreeMem in the same routine without an enclosing try/finally - exception path leaks the buffer permanently';
      BadEx    : 'GetMem(P, 1024);' + #13#10 + 'DoStuff(P);' + #13#10 + 'FreeMem(P);';
      GoodEx   : 'GetMem(P, 1024);' + #13#10 + 'try' + #13#10 + '  DoStuff(P);' + #13#10 + 'finally' + #13#10 +
        '  FreeMem(P);' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA156:changes:free-buffer-in-try-finally-block'
    ),
    // SCA157
    (
      RuleID   : 'SCA157';
      Name     : 'SetLength(arr, Length(arr) + N) inside a loop';
      ShortDesc: 'Dynamic-array grow-by-one (or grow-by-N) inside a for/while/repeat loop - quadratic reallocation cost; grow once before the loop or use a block-grow strategy';
      BadEx    : 'for i := 0 to Source.Count - 1 do' + #13#10 + 'begin' + #13#10 +
        '  SetLength(Dest, Length(Dest) + 1);  // O(n*n)' + #13#10 +
        '  Dest[High(Dest)] := Source[i];' + #13#10 + 'end;';
      GoodEx   : 'SetLength(Dest, Source.Count);' + #13#10 + 'for i := 0 to Source.Count - 1 do' + #13#10 +
        '  Dest[i] := Source[i];';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA158
    (
      RuleID   : 'SCA158';
      Name     : 'PChar(s) +/- offset without empty-check';
      ShortDesc: '`PChar(s) + n`, `PAnsiChar(s) + n`, or `PWideChar(s) + n` without a prior empty-check on `s` - on a string shorter than n the pointer lands behind the terminator';
      BadEx    : 'p := PChar(s) + 5;       // s shorter than 5 chars -> p points behind the terminator';
      GoodEx   : 'if Length(s) >= 5 then' + #13#10 + '  p := PChar(s) + 5;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA159
    (
      RuleID   : 'SCA159';
      Name     : 'Typed exception handler with empty body';
      ShortDesc: '`on E: SomeException do ;` (or `on E: ... do begin end;`) silently swallows a specific exception class - worse than a bare `except end` because the typed annotation looks intentional';
      BadEx    : 'try DoStuff; except' + #13#10 + '  on E: EDatabaseError do ;' + #13#10 + 'end;';
      GoodEx   : 'try DoStuff; except' + #13#10 + '  on E: EDatabaseError do' + #13#10 + '  begin' + #13#10 +
        '    Logger.Error(E.Message);' + #13#10 + '    raise;' + #13#10 + '  end;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA159:changes:add-raise-to-empty-exception-handler'
    ),
    // SCA160
    (
      RuleID   : 'SCA160';
      Name     : 'String cast from raw pointer';
      ShortDesc: '`string(P)` / `AnsiString(P)` / `UTF8String(P)` / `RawByteString(P)` cast from a P-prefixed pointer assumes a null-terminator that may not exist - heap overread';
      BadEx    : 'PText := PChar(Buf);' + #13#10 +
        's := string(PText);   // reads up to the next #0 - overread if Buf has no terminator';
      GoodEx   : 'SetString(s, PChar(Buf), Len);   // explicit length, no terminator needed';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA161
    (
      RuleID   : 'SCA161';
      Name     : 'Pointer subtraction via 32-bit cast';
      ShortDesc: '`Cardinal(P1) - Cardinal(P2)` (or Integer / LongWord / LongInt variants) truncates the upper 32 bits of a 64-bit pointer on Win64 - difference is intermittently wrong';
      BadEx    : 'Diff := Cardinal(P1) - Cardinal(P2);   // upper 32 bits lost on Win64';
      GoodEx   : 'Diff := NativeUInt(P1) - NativeUInt(P2);   // pointer-wide cast';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA161:changes:replace-32-bit-casts-with-nativeint-nativeuint'
    ),
    // SCA162
    (
      RuleID   : 'SCA162';
      Name     : 'Use of weak / deprecated cryptographic algorithm';
      ShortDesc: 'Algorithm name (''MD5'', ''SHA1'', ''DES'', ''RC4'', ''TLS1.0'', ''SSLv3'') or wrapper class (THashMD5, TIdHashSHA1, ...) referenced - vulnerable to collision / known-plaintext attacks';
      BadEx    : 'algo := ''MD5'';' + #13#10 + 'Hash := THashMD5.GetHashString(Input);';
      GoodEx   : 'algo := ''SHA256'';' + #13#10 + 'Hash := THashSHA2.GetHashString(Input);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA163
    (
      RuleID   : 'SCA163';
      Name     : 'Shell API called with string concatenation in argument';
      ShortDesc: 'ShellExecute / CreateProcess / WinExec with `+` in the arguments - if any operand is user-controlled it becomes a command-injection vector';
      BadEx    : 'ShellExecute(0, ''open'', PChar(''cmd /c '' + UserInput), nil, nil, SW_SHOW);';
      GoodEx   : '// Validate UserInput against a strict whitelist, then:' + #13#10 +
        'ShellExecute(0, ''open'', ''cmd.exe'', PChar(''/c safe_command''), nil, SW_SHOW);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA164
    (
      RuleID   : 'SCA164';
      Name     : 'Top-level routine never called';
      ShortDesc: 'Standalone procedure/function in the implementation section is never called from anywhere in the unit and is not exported via the interface section - dead code';
      BadEx    : 'implementation' + #13#10 + 'procedure InternalHelper;     // never called' + #13#10 +
        'begin' + #13#10 + '  WriteLn(''hi'');' + #13#10 + 'end;' + #13#10 + 'end.';
      GoodEx   : 'implementation' + #13#10 + '// remove InternalHelper, or call it from somewhere,' + #13#10 +
        '// or move it to interface if it should be exported';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA164:same:delete-unused-routine'
    ),
    // SCA165
    (
      RuleID   : 'SCA165';
      Name     : 'Unused noinspection marker';
      ShortDesc: 'A `// noinspection X` marker does not suppress any finding at its target line - either the detector improved (suppression no longer needed) or the suppression target was wrong';
      BadEx    : '// noinspection MemoryLeak' + #13#10 +
        'WriteLn(''hello'');   // no leak here - suppression never fires';
      GoodEx   : '// (Marker entfernt - das Tool flaggt diese Zeile nicht mehr.)' + #13#10 +
        'WriteLn(''hello'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA165:same:remove-ineffective-suppression-marker'
    ),
    // SCA166
    (
      RuleID   : 'SCA166';
      Name     : 'Uninitialised local variable';
      ShortDesc: 'Local variable read before its first assignment in source order, or never assigned at all';
      BadEx    : 'function MaxOf(const A: array of Integer): Integer;' + #13#10 + 'var' + #13#10 +
        '  I, Best: Integer;' + #13#10 + 'begin' + #13#10 + '  for I := Low(A) to High(A) do' +
        #13#10 + '    if A[I] > Best then      // Best is read before its first assignment' + #13#10 +
        '      Best := A[I];' + #13#10 + '  Result := Best;' + #13#10 + 'end;';
      GoodEx   : 'function MaxOf(const A: array of Integer): Integer;' + #13#10 + 'var' + #13#10 +
        '  I, Best: Integer;' + #13#10 + 'begin' + #13#10 + '  Best := Low(Integer);' + #13#10 +
        '  for I := Low(A) to High(A) do' + #13#10 + '    if A[I] > Best then' + #13#10 +
        '      Best := A[I];' + #13#10 + '  Result := Best;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA167
    (
      RuleID   : 'SCA167';
      Name     : 'Random call without prior Randomize';
      ShortDesc: 'Random / RandomRange / RandomFrom used without Randomize - Seed=0 yields a deterministic sequence on every run';
      BadEx    : 'procedure DealCards;' + #13#10 + 'var i: Integer;' + #13#10 + 'begin' + #13#10 +
        '  for i := 1 to 5 do' + #13#10 + '    Players[i].Card := Random(52);' + #13#10 + 'end;';
      GoodEx   : 'procedure DealCards;' + #13#10 + 'var i: Integer;' + #13#10 + 'begin' + #13#10 +
        '  Randomize;   // once, at startup' + #13#10 + '  for i := 1 to 5 do' + #13#10 +
        '    Players[i].Card := Random(52);' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA167:changes:call-randomize-in-initialization-section'
    ),
    // SCA168
    (
      RuleID   : 'SCA168';
      Name     : 'case statement without else branch';
      ShortDesc: 'case statement has no else branch - unhandled values fall through silently; an else after an if in the last arm counts as the case''s else';
      BadEx    : 'case Status of' + #13#10 + '  stNew    : DoNew;' + #13#10 + '  stActive : DoActive;' +
        #13#10 + 'end;';
      GoodEx   : 'case Status of' + #13#10 + '  stNew    : DoNew;' + #13#10 + '  stActive : DoActive;' +
        #13#10 + 'else' + #13#10 + '  raise EInvalidOpException.Create(''Unhandled status'');' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA168:same:add-empty-else-branch,SCA168.2:changes:add-else-branch-that-raises-exception'
    ),
    // SCA169
    (
      RuleID   : 'SCA169';
      Name     : 'Assert argument contains a function call with side effects';
      ShortDesc: 'Assert(SomeCall) - the call disappears in Release builds and its side effect is silently lost';
      BadEx    : 'Assert(InitializeSubsystem);   // Release build skips Init entirely';
      GoodEx   : 'var Ok := InitializeSubsystem;' + #13#10 + 'Assert(Ok, ''subsystem init failed'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA169:changes:evaluate-condition-outside-assert'
    ),
    // SCA170
    (
      RuleID   : 'SCA170';
      Name     : 'string parameter without const modifier';
      ShortDesc: 'string parameter declared without const - causes refcount bump on every call';
      BadEx    : 'function Hash(s: string): Integer;';
      GoodEx   : 'function Hash(const s: string): Integer;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA170:same:declare-parameter-as-const'
    ),
    // SCA171
    (
      RuleID   : 'SCA171';
      Name     : 'Compiler switch OFF without matching ON in same file';
      ShortDesc: '{$WARNINGS OFF} (or HINTS/RANGECHECKS/...) without a closing ON - leaks into following units';
      BadEx    : '{$WARNINGS OFF}' + #13#10 + 'procedure Foo;' + #13#10 + 'begin' + #13#10 + 'end;';
      GoodEx   : '{$WARNINGS OFF}' + #13#10 + 'procedure Foo;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 +
        '{$WARNINGS ON}';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA172
    (
      RuleID   : 'SCA172';
      Name     : 'Boolean property without Is / Has / Can / Should prefix';
      ShortDesc: 'Boolean property name reads as a noun - prefer a verb prefix that scans as a question';
      BadEx    : 'property Ready: Boolean;';
      GoodEx   : 'property IsReady: Boolean;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA173
    (
      RuleID   : 'SCA173';
      Name     : 'Variant in performance-sensitive method (contains a loop)';
      ShortDesc: 'Variant variable inside a method that contains a loop - each Variant operation pays a 10-100x COM dispatch tax';
      BadEx    : 'procedure SumRows;' + #13#10 + 'var v: Variant; i: Integer;' + #13#10 + 'begin' + #13#10 +
        '  for i := 0 to N do v := v + Rows[i];' + #13#10 + 'end;';
      GoodEx   : 'procedure SumRows;' + #13#10 + 'var s: Double; i: Integer;' + #13#10 + 'begin' + #13#10 +
        '  s := 0;' + #13#10 + '  for i := 0 to N do s := s + Rows[i];' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA174
    (
      RuleID   : 'SCA174';
      Name     : 'TList<T> filled with T.Create - items leak when list is freed';
      ShortDesc: 'TList<TFoo>.Create + Add(TFoo.Create) - the list does not own its items, every TFoo instance leaks';
      BadEx    : 'L := TList<TFoo>.Create;' + #13#10 + 'L.Add(TFoo.Create);' + #13#10 +
        'L.Free; // TFoo instance leaks';
      GoodEx   : 'L := TObjectList<TFoo>.Create; // OwnsObjects=True default' + #13#10 +
        'L.Add(TFoo.Create);' + #13#10 + 'L.Free; // item freed';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA174:changes:use-tobjectlist-so-list-frees-its-items'
    ),
    // SCA175
    (
      RuleID   : 'SCA175';
      Name     : 'Anonymous method captures for-loop variable by reference';
      ShortDesc: 'Anonymous method inside `for i := ... do` references i - all closures see the same final value';
      BadEx    : 'for i := 0 to 9 do' + #13#10 + '  TThread.CreateAnonymousThread(procedure' + #13#10 +
        '  begin WriteLn(i); end).Start;';
      GoodEx   : 'for i := 0 to 9 do' + #13#10 + 'begin' + #13#10 + '  var Captured := i;' + #13#10 +
        '  TThread.CreateAnonymousThread(procedure' + #13#10 +
        '  begin WriteLn(Captured); end).Start;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA176
    (
      RuleID   : 'SCA176';
      Name     : 'Method has high cognitive complexity (nested control flow)';
      ShortDesc: 'Sonar-style cognitive-complexity exceeds 15 - nested if/for/while/case is hard to follow mentally';
      BadEx    : 'procedure ProcessOrder(const AOrder: TOrder);' + #13#10 + 'begin' + #13#10 +
        '  if AOrder.IsValid and AOrder.HasItems then        // +1 (depth 0), +1 ''and''  = 2' +
        #13#10 +
        '    for var I := 0 to AOrder.Count - 1 do           // +1+1 (depth 1)          = 2' +
        #13#10 +
        '      while AOrder[I].NeedsRetry do                 // +1+2 (depth 2)          = 3' +
        #13#10 +
        '        if AOrder[I].InStock or AllowBackorder then // +1+3 (depth 3), +1 ''or'' = 5' +
        #13#10 +
        '          case AOrder[I].Kind of                    // +1+4 (depth 4)          = 5' +
        #13#10 + '            ikPhysical:' + #13#10 +
        '              if AOrder[I].Weight > 0 then          // +1+5 (depth 5)          = 6' +
        #13#10 + '                Ship(AOrder[I]);' + #13#10 + '          end;' + #13#10 + 'end;' +
        #13#10 + '// Cognitive complexity = 2+2+3+5+5+6 = 23 (limit 15)';
      GoodEx   : 'procedure ShipItem(const AItem: TOrderItem);' + #13#10 + 'begin' + #13#10 +
        '  if not (AItem.InStock or AllowBackorder) then Exit;  // +1, +1 ''or'' = 2' + #13#10 +
        '  if AItem.Kind <> ikPhysical then Exit;               // +1' + #13#10 +
        '  if AItem.Weight <= 0 then Exit;                      // +1' + #13#10 + '  Ship(AItem);' +
        #13#10 + 'end;' + #13#10 + #13#10 + 'procedure ProcessOrder(const AOrder: TOrder);' + #13#10 +
        'begin' + #13#10 + '  if not AOrder.IsValid then Exit;                     // +1' + #13#10 +
        '  if not AOrder.HasItems then Exit;                    // +1' + #13#10 +
        '  for var I := 0 to AOrder.Count - 1 do                // +1 (depth 0)' + #13#10 +
        '    while AOrder[I].NeedsRetry do                      // +1+1 (depth 1)' + #13#10 +
        '      ShipItem(AOrder[I]);' + #13#10 + 'end;' + #13#10 +
        '// ShipItem = 4, ProcessOrder = 5 - both well below 15';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA177
    (
      RuleID   : 'SCA177';
      Name     : 'Thread variable accessed after FreeOnTerminate := True';
      ShortDesc: 'After T.FreeOnTerminate := True, any subsequent T.Field/T.Method access risks Access-Violation if the thread has already self-destructed';
      BadEx    : 'T := TMyThread.Create(True);' + #13#10 + 'T.FreeOnTerminate := True;' + #13#10 + 'T.Start;' +
        #13#10 + 'T.WaitFor;   // T may already be freed -> AV';
      GoodEx   : 'T := TMyThread.Create(True);' + #13#10 + 'T.FreeOnTerminate := True;' + #13#10 + 'T.Start;' +
        #13#10 + 'T := nil;   // drop the reference';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA178
    (
      RuleID   : 'SCA178';
      Name     : 'File-open API receives concatenated user input';
      ShortDesc: 'File-open call (TFileStream.Create, AssignFile, ...) with a path expression that concatenates user input (Edit.Text, Request.Params, ...) - path-traversal risk';
      BadEx    : 'Stream := TFileStream.Create(BaseDir + edPath.Text, fmOpenRead);';
      GoodEx   : 'var SafePath := TPath.Combine(BaseDir, TPath.GetFileName(edPath.Text));' + #13#10 +
        'Stream := TFileStream.Create(SafePath, fmOpenRead);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA179
    (
      RuleID   : 'SCA179';
      Name     : 'DUnitX [Ignore] attribute without reason argument';
      ShortDesc: '[Ignore] (no string arg) skips the test silently - add a message explaining why the test is disabled';
      BadEx    : '[Ignore]' + #13#10 + 'procedure SomeTest;';
      GoodEx   : '[Ignore(''TBD ticket #1234 - flaky on CI'')]' + #13#10 + 'procedure SomeTest;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA179:same:add-reason-to-ignore'
    ),
    // SCA180
    (
      RuleID   : 'SCA180';
      Name     : 'Same attribute applied twice to one member';
      ShortDesc: 'Two identical [X] attributes on the same member - copy-paste leftover, no effect';
      BadEx    : '[Test]' + #13#10 + '[Test]' + #13#10 + 'procedure Foo;';
      GoodEx   : '[Test]' + #13#10 + 'procedure Foo;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA180:same:remove-duplicate-attribute'
    ),
    // SCA181
    (
      RuleID   : 'SCA181';
      Name     : 'DUnitX [Category] without category-name string';
      ShortDesc: '[Category] (no arg) is a compile-time error in DUnitX - always pass a category name';
      BadEx    : '[Category]' + #13#10 + 'procedure Foo;';
      GoodEx   : '[Category(''Slow'')]' + #13#10 + 'procedure Foo;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA181:same:add-category-name-to-attribute'
    ),
    // SCA182
    (
      RuleID   : 'SCA182';
      Name     : '[TestFixture] class without any [Test] method';
      ShortDesc: 'Class is marked [TestFixture] but contains no [Test] methods - zombie fixture visible in TestInsight but executes nothing';
      BadEx    : '[TestFixture]' + #13#10 + 'TFooTests = class' + #13#10 + '  procedure Helper;' + #13#10 +
        'end;';
      GoodEx   : '[TestFixture]' + #13#10 + 'TFooTests = class' + #13#10 + '  [Test] procedure DoesX;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA183
    (
      RuleID   : 'SCA183';
      Name     : 'Attribute with blank line before target member';
      ShortDesc: 'Attribute line followed by a blank line - visually loose, often a refactoring leftover';
      BadEx    : '[Test]' + #13#10 + #13#10 + 'procedure Foo;';
      GoodEx   : '[Test]' + #13#10 + 'procedure Foo;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA183:same:remove-blank-line-after-attribute'
    ),
    // SCA184
    (
      RuleID   : 'SCA184';
      Name     : 'Unused DFM component';
      ShortDesc: 'DFM component is never referenced in code, other units, or the DFM itself - possibly a refactoring leftover';
      BadEx    : 'object btnOld: TButton  // removed from code, left in the DFM' + #13#10 + 'end';
      GoodEx   : '// remove the object block from the .dfm and the field from the' + #13#10 +
        '// published section:' + #13#10 + 'TForm1 = class(TForm)' + #13#10 + '  btnSave: TButton;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA184:same:delete-unused-component'
    ),
    // SCA185
    (
      RuleID   : 'SCA185';
      Name     : 'UTF-8 source file without BOM';
      ShortDesc: 'UTF-8 file without BOM + non-ASCII - compiler reads it as ANSI (mojibake)';
      BadEx    : '// file saved as UTF-8 WITHOUT BOM, with non-ASCII text' + #13#10 +
        'ShowMessage(''...non-ASCII...'');  // compiler reads ANSI -> mojibake at runtime';
      GoodEx   : '// same file saved as UTF-8 WITH BOM (EF BB BF), or build --codepage:65001' + #13#10 +
        'ShowMessage(''...non-ASCII...'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA186
    (
      RuleID   : 'SCA186';
      Name     : 'Invalid UTF-8 sequence in source file';
      ShortDesc: 'Malformed UTF-8 (overlong / surrogate / out-of-range) under a UTF-8 BOM';
      BadEx    : '(UTF-8 BOM present, but bytes contain an overlong or surrogate sequence)';
      GoodEx   : '(re-encode the file as valid UTF-8)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA187
    (
      RuleID   : 'SCA187';
      Name     : 'NUL or control byte in source file';
      ShortDesc: 'NUL / disallowed control byte - binary file or mis-detected encoding';
      BadEx    : '(file contains 0x00 bytes - e.g. BOM-less UTF-16)';
      GoodEx   : '(save the file as UTF-8 with BOM)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA188
    (
      RuleID   : 'SCA188';
      Name     : 'Bidirectional override control character (Trojan Source)';
      ShortDesc: 'Bidi override/isolate control char - source reads differently than it compiles';
      BadEx    : '// a comment containing U+202E can visually reorder the code that follows';
      GoodEx   : '// no bidirectional control characters anywhere in source';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA188:same:remove-bidi-control-characters-as-code-in-strings'
    ),
    // SCA189
    (
      RuleID   : 'SCA189';
      Name     : 'ANSI source file with non-ASCII content';
      ShortDesc: '8-bit source (no BOM, not valid UTF-8) - code-page-dependent, non-portable';
      BadEx    : '// file saved as Windows-1252 (ANSI) with non-ASCII text, no BOM';
      GoodEx   : '// save the file as UTF-8 with BOM (EF BB BF)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA190
    (
      RuleID   : 'SCA190';
      Name     : 'UTF-16 source file';
      ShortDesc: 'UTF-16 source - compiles, but unusual and text-tool-unfriendly';
      BadEx    : '(file saved as UTF-16 LE / BE)';
      GoodEx   : '(save the file as UTF-8 with BOM)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA191
    (
      RuleID   : 'SCA191';
      Name     : 'UTF-32 / UCS-4 source file';
      ShortDesc: 'UTF-32 source - Delphi compiler rejects it with fatal error F2438';
      BadEx    : '(file saved as UTF-32 LE / BE - will not compile, F2438)';
      GoodEx   : '(convert to UTF-8 with BOM)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA192
    (
      RuleID   : 'SCA192';
      Name     : 'Invisible / zero-width character in source';
      ShortDesc: 'Zero-width/invisible Unicode char - hidden-text / homoglyph abuse vector';
      BadEx    : '// an identifier or string with an embedded U+200B is not what it looks like';
      GoodEx   : '// no zero-width / invisible characters in source';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA192:same:remove-invisible-characters-as-code-in-strings'
    ),
    // SCA193
    (
      RuleID   : 'SCA193';
      Name     : 'Look-alike (homoglyph) letter in identifier';
      ShortDesc: 'Identifier contains a Cyrillic or Greek letter that looks like a Latin one - homoglyph / confusable risk';
      BadEx    : 'var Login: string;  // one letter is a Cyrillic homoglyph (U+043E), not Latin ''o''';
      GoodEx   : 'var Login: string;  // all-ASCII identifier';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA193:same:write-name-in-ascii-letters'
    ),
    // SCA194
    (
      RuleID   : 'SCA194';
      Name     : 'Source file not part of the project';
      ShortDesc: 'A .pas/.dfm file lies in the project folder but is not referenced by the project (.dproj/.groupproj) - likely an orphaned / dead source file';
      BadEx    : 'MyProject.dproj references uMain, uData - but the folder also contains uOldHelper.pas (not referenced) -> flagged';
      GoodEx   : 'Remove uOldHelper.pas or move it out of the project folder - since the SCA194/SCA195 split this finding means the file is not referenced by any uses; a unit that IS used but unlisted is reported as SCA195 (add it to the project) instead';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA195
    (
      RuleID   : 'SCA195';
      Name     : 'Unit used by the project but not included in it';
      ShortDesc: 'A .pas file is referenced via uses by project units (it compiles through the search path) but is not listed in the project file (.dproj/.groupproj) - add it to the project';
      BadEx    : 'MyProject.dproj references uMain - uMain uses uHelper, but uHelper.pas is not in the .dproj -> flagged: add uHelper.pas to the project';
      GoodEx   : 'Every unit reachable via uses from project units is listed as a DCCReference in the .dproj';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA196
    (
      RuleID   : 'SCA196';
      Name     : 'Result of managed type is read before it is assigned';
      ShortDesc: 'Result of a managed return type is read before the first assignment - Result aliases the caller''s target variable and starts with its OLD value, not empty. Initialize Result first (nil / [] / '''')';
      BadEx    : 'function CollectNames(const L: TStrings): TArray<string>;' + #13#10 + 'var i: Integer;' +
        #13#10 + 'begin' + #13#10 + '  for i := 0 to L.Count - 1 do' + #13#10 +
        '    Result := Result + [L[i]];  // reads the CALLER''s old array on first iteration' +
        #13#10 + 'end;';
      GoodEx   : 'function CollectNames(const L: TStrings): TArray<string>;' + #13#10 + 'var i: Integer;' +
        #13#10 + 'begin' + #13#10 + '  Result := [];  // or: Result := nil; / SetLength(Result, 0);' +
        #13#10 + '  for i := 0 to L.Count - 1 do' + #13#10 + '    Result := Result + [L[i]];' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA196:changes:initialize-result-first'
    ),
    // SCA197
    (
      RuleID   : 'SCA197';
      Name     : 'Interface declared without a GUID';
      ShortDesc: 'Interface has no GUID - Supports() and QueryInterface() cannot ask for it at run time. Add one with Ctrl+Shift+G';
      BadEx    : 'type' + #13#10 + '  IReportWriter = interface' + #13#10 +
        '    procedure Write(const AText: string);' + #13#10 + '  end;' + #13#10 + #13#10 +
        '// elsewhere - does not compile:' + #13#10 + 'if Supports(Obj, IReportWriter, W) then';
      GoodEx   : 'type' + #13#10 + '  IReportWriter = interface' + #13#10 +
        '    [''{4F2C1A80-91D3-4E7B-B0A6-6C3E1D9F2B54}'']' + #13#10 +
        '    procedure Write(const AText: string);' + #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA197:same:insert-new-guid'
    ),
    // SCA198
    (
      RuleID   : 'SCA198';
      Name     : 'Two interfaces share the same GUID';
      ShortDesc: 'The same GUID is on more than one interface - Supports() returns whichever was registered first, with no compiler error. Generate a new GUID with Ctrl+Shift+G';
      BadEx    : 'type' + #13#10 + '  IReader = interface' + #13#10 +
        '    [''{4F2C1A80-91D3-4E7B-B0A6-6C3E1D9F2B54}'']' + #13#10 + '    function Read: string;' +
        #13#10 + '  end;' + #13#10 + #13#10 + '  IWriter = interface' + #13#10 +
        '    [''{4F2C1A80-91D3-4E7B-B0A6-6C3E1D9F2B54}'']  // copied, not regenerated' + #13#10 +
        '    procedure Write(const S: string);' + #13#10 + '  end;' + #13#10 + #13#10 +
        '// succeeds and yields an IReader:' + #13#10 +
        'if Supports(Obj, IWriter, W) then W.Write(''x'');';
      GoodEx   : 'type' + #13#10 + '  IReader = interface' + #13#10 +
        '    [''{4F2C1A80-91D3-4E7B-B0A6-6C3E1D9F2B54}'']' + #13#10 + '    function Read: string;' +
        #13#10 + '  end;' + #13#10 + #13#10 + '  IWriter = interface' + #13#10 +
        '    [''{9B7E30C4-2D18-4A55-8F61-70E5C2A4193D}'']  // Ctrl+Shift+G' + #13#10 +
        '    procedure Write(const S: string);' + #13#10 + '  end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA198:same:generate-new-guid'
    ),
    // SCA199
    (
      RuleID   : 'SCA199';
      Name     : 'ParamByName name does not match the SQL placeholders';
      ShortDesc: 'ParamByName(''x'') on a query whose SQL has no :x (raises ''parameter not found'' at run time), or a :y in the SQL that the routine never assigns while it sets the query''s other parameters';
      BadEx    : 'Q := TFDQuery.Create(nil);' + #13#10 + 'Q.SQL.Add(''SELECT name FROM customer'');' + #13#10 +
        'Q.SQL.Add(''WHERE customer_id = :customer_id'');' + #13#10 +
        'Q.ParamByName(''custid'').AsInteger := Id;   // no :custid - raises at Open' + #13#10 +
        'Q.Open;';
      GoodEx   : 'Q := TFDQuery.Create(nil);' + #13#10 + 'Q.SQL.Add(''SELECT name FROM customer'');' + #13#10 +
        'Q.SQL.Add(''WHERE customer_id = :customer_id'');' + #13#10 +
        'Q.ParamByName(''customer_id'').AsInteger := Id;' + #13#10 + 'Q.Open;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA199:changes:use-parameter-name-from-sql'
    ),
    // SCA200
    (
      RuleID   : 'SCA200';
      Name     : 'IP address as string literal';
      ShortDesc: 'Hardcoded IPv4 or IPv6 address (private, shared or public) in a string literal - move it to the configuration or use a host name';
      BadEx    : 'Client.Host := ''10.20.30.40'';';
      GoodEx   : 'Client.Host := Settings.ReadString(''Server'', ''Host'', ''localhost'');';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA201
    (
      RuleID   : 'SCA201';
      Name     : 'IP address in a versioned configuration file';
      ShortDesc: 'IPv4 or IPv6 address (private, shared or public) as a value in an .ini file of the source tree';
      BadEx    : '[Database]' + #13#10 + 'Server=10.20.30.40';
      GoodEx   : '[Database]' + #13#10 + 'Server=db.example.internal';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA202
    (
      RuleID   : 'SCA202';
      Name     : 'not, and, or or xor binds before the comparison';
      ShortDesc: '''not Count > 0'' or ''A = True or B = False'' - not/and/or/xor bind tighter than comparisons, so the expression compiles but tests something else';
      BadEx    : 'if not List.Count > 0 then   // (not List.Count) > 0 - false for every Count' + #13#10 +
        '  Exit;' + #13#10 +
        'if Ready = True or Busy = False then   // (Ready = (True or Busy)) = False' + #13#10 +
        '  Start;';
      GoodEx   : 'if not (List.Count > 0) then' + #13#10 + '  Exit;' + #13#10 + 'if Ready or not Busy then' +
        #13#10 + '  Start;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA203
    (
      RuleID   : 'SCA203';
      Name     : 'for loop runs one index past the end';
      ShortDesc: 'for loop runs to Count, Length() or High() + 1 and indexes the same collection with the loop variable - the last pass is out of range';
      BadEx    : 'for i := 0 to Names.Count do' + #13#10 +
        '  WriteLn(Names[i]);   // Names[Names.Count] raises';
      GoodEx   : 'for i := 0 to Names.Count - 1 do' + #13#10 + '  WriteLn(Names[i]);';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA203:changes:let-loop-run'
    ),
    // SCA204
    (
      RuleID   : 'SCA204';
      Name     : 'Result assigned through the function name';
      ShortDesc: 'Function result set by assigning to the function name (''GetCount := ...'') - the old Pascal form; Delphi writes Result';
      BadEx    : 'function TList.GetCount: Integer;' + #13#10 + 'begin' + #13#10 + '  GetCount := FCount;' +
        #13#10 + 'end;';
      GoodEx   : 'function TList.GetCount: Integer;' + #13#10 + 'begin' + #13#10 + '  Result := FCount;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA204:same:write-result-instead-of'
    ),
    // SCA205
    (
      RuleID   : 'SCA205';
      Name     : 'Function name read in its own body is a recursive call';
      ShortDesc: '''Total := Total + X'' inside function Total: on the right the name is a recursive call, not the current result';
      BadEx    : 'function Total: Integer;' + #13#10 + 'var' + #13#10 + '  I: Integer;' + #13#10 + 'begin' +
        #13#10 + '  Total := 0;' + #13#10 + '  for I := 1 to 3 do' + #13#10 +
        '    Total := Total + I;   // recursive call, not the sum' + #13#10 + 'end;';
      GoodEx   : 'function Total: Integer;' + #13#10 + 'var' + #13#10 + '  I: Integer;' + #13#10 + 'begin' +
        #13#10 + '  Result := 0;' + #13#10 + '  for I := 1 to 3 do' + #13#10 +
        '    Result := Result + I;' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA206
    (
      RuleID   : 'SCA206';
      Name     : 'Formatter off/on marker malformed or unpaired';
      ShortDesc: '`{(*}` / `{*)}` formatter marker is malformed or unpaired - GExperts, CnWizards and JCF then format the region anyway or stop formatting for the rest of the file';
      BadEx    : '{ (*}' + #13#10 + 'const Table: array[0..3] of Integer = (' + #13#10 + '  1, 2,' + #13#10 +
        '  3, 4);' + #13#10 + '{*)}';
      GoodEx   : '{(*}' + #13#10 + 'const Table: array[0..3] of Integer = (' + #13#10 + '  1, 2,' + #13#10 +
        '  3, 4);' + #13#10 + '{*)}';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: True;
      EditorHelps: 'SCA206:same:write-formatter-marker-exactly'
    ),
    // SCA207
    (
      RuleID   : 'SCA207';
      Name     : 'Non-ASCII identifier that tools break';
      ShortDesc: 'Identifier with non-ASCII letters in a UTF-8 file without BOM (the Delphi formatter splits it) or under Free Pascal (does not compile)';
      BadEx    : '// file saved as UTF-8 WITHOUT BOM' + #13#10 + 'var' + #13#10 +
        '  Groesse: Integer;  // written with o-umlaut and sharp s - the formatter inserts blanks into the name';
      GoodEx   : '// the same file saved as UTF-8 WITH BOM - or an ASCII name' + #13#10 + 'var' + #13#10 +
        '  Groesse: Integer;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA208
    (
      RuleID   : 'SCA208';
      Name     : 'Interface uses entry needed only by the implementation (reserved)';
      ShortDesc: 'Reserved rule number: a unit in the interface uses clause that only the implementation needs - not reported yet';
      BadEx    : 'unit A;' + #13#10 + 'interface' + #13#10 +
        'uses B;  // B is used only in the implementation' + #13#10 + '...';
      GoodEx   : 'unit A;' + #13#10 + 'interface' + #13#10 + '...' + #13#10 + 'implementation' + #13#10 +
        'uses B;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA209
    (
      RuleID   : 'SCA209';
      Name     : 'Designer comment in the .dpr missing or wrong';
      ShortDesc: 'A form, frame or data module unit in the project .dpr/.dpk lacks its designer comment ({Form2}, {Frame2: TFrame}, {DataModule1: TDataModule}) or names the wrong root or kind';
      BadEx    : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 + '  Unit1 in ''Unit1.pas'' {Form1},' + #13#10 +
        '  Unit2 in ''Unit2.pas'';  // Unit2.dfm holds the frame Frame2 - comment missing';
      GoodEx   : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 + '  Unit1 in ''Unit1.pas'' {Form1},' + #13#10 +
        '  Unit2 in ''Unit2.pas'' {Frame2: TFrame};';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA210
    (
      RuleID   : 'SCA210';
      Name     : 'Superfluous designer comment in the .dpr';
      ShortDesc: 'A unit in the project .dpr/.dpk carries a designer comment although it has no form file (.dfm/.fmx)';
      BadEx    : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 +
        '  Unit4 in ''Unit4.pas'' {Form4};  // there is no Unit4.dfm';
      GoodEx   : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 + '  Unit4 in ''Unit4.pas'';';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA211
    (
      RuleID   : 'SCA211';
      Name     : 'Designer entry in the .dproj missing or contradicting';
      ShortDesc: 'A <DCCReference> of a form, frame or data module in the .dproj lacks <Form>/<DesignClass>, names another root or form type, or its <DesignClass> contradicts the unit';
      BadEx    : '<DCCReference Include="Unit2.pas">' + #13#10 + '    <Form>Frame2</Form>' + #13#10 +
        '    <DesignClass>TDataModule</DesignClass>  <!-- Unit2 is a frame -->' + #13#10 +
        '</DCCReference>';
      GoodEx   : '<DCCReference Include="Unit2.pas">' + #13#10 + '    <Form>Frame2</Form>' + #13#10 +
        '    <FormType>dfm</FormType>' + #13#10 + '    <DesignClass>TFrame</DesignClass>' + #13#10 +
        '</DCCReference>';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA212
    (
      RuleID   : 'SCA212';
      Name     : 'Superfluous designer entry in the .dproj';
      ShortDesc: 'A <DCCReference> in the .dproj carries <Form>, <FormType> or <DesignClass> although the unit has no form file (.dfm/.fmx)';
      BadEx    : '<DCCReference Include="Unit4.pas">' + #13#10 +
        '    <Form>Form4</Form>  <!-- there is no Unit4.dfm -->' + #13#10 + '</DCCReference>';
      GoodEx   : '<DCCReference Include="Unit4.pas"/>';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA213
    (
      RuleID   : 'SCA213';
      Name     : 'Form unit without {$R *.dfm}';
      ShortDesc: 'A unit declares the root class of its .dfm/.fmx but does not link the form file with {$R *.dfm} / {$R *.fmx} - creating the form raises EResNotFound';
      BadEx    : 'type' + #13#10 + '  TForm5 = class(TForm)' + #13#10 + '  end;' + #13#10 + #13#10 +
        'implementation' + #13#10 + #13#10 +
        'end.  // Unit5.dfm belongs to TForm5 - EResNotFound when the form is created';
      GoodEx   : 'type' + #13#10 + '  TForm5 = class(TForm)' + #13#10 + '  end;' + #13#10 + #13#10 +
        'implementation' + #13#10 + #13#10 + '{$R *.dfm}' + #13#10 + #13#10 + 'end.';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA214
    (
      RuleID   : 'SCA214';
      Name     : 'Embedded frame without project entry';
      ShortDesc: 'A form embeds a frame (inline in the .dfm) whose unit is not in the project or has no {Name: TFrame} entry in the .dpr - the IDE cannot open the form';
      BadEx    : '// Unit1.dfm: inline Frame21: TFrame2' + #13#10 + 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 +
        '  Unit1 in ''Unit1.pas'' {Form1};  // Unit2 (TFrame2) is not in the project';
      GoodEx   : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 + '  Unit1 in ''Unit1.pas'' {Form1},' + #13#10 +
        '  Unit2 in ''Unit2.pas'' {Frame2: TFrame};';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA215
    (
      RuleID   : 'SCA215';
      Name     : 'Inherited form whose ancestor is not in the project';
      ShortDesc: 'A form inherits from a form or frame (inherited in the .dfm) whose unit is not in the project or has no designer comment in the .dpr - the IDE cannot open the form';
      BadEx    : '// Unit6.dfm: inherited Form6: TForm6   (TForm6 = class(TForm5))' + #13#10 + 'uses' +
        #13#10 + '  Vcl.Forms,' + #13#10 +
        '  Unit6 in ''Unit6.pas'' {Form6};  // Unit5 (TForm5) is not in the project';
      GoodEx   : 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 + '  Unit5 in ''Unit5.pas'' {Form5},' + #13#10 +
        '  Unit6 in ''Unit6.pas'' {Form6};';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA216
    (
      RuleID   : 'SCA216';
      Name     : 'Unit listed in only one of .dpr and .dproj';
      ShortDesc: 'A unit is in the .dproj but not in the uses clause of the .dpr (the IDE drops it on save), or in the .dpr but not in the .dproj';
      BadEx    : '<!-- Project1.dproj -->' + #13#10 + '<DCCReference Include="Unit4.pas"/>' + #13#10 +
        '// Project1.dpr: uses Vcl.Forms, Unit1 in ''Unit1.pas'' {Form1};  - Unit4 missing';
      GoodEx   : '// Project1.dpr' + #13#10 + 'uses' + #13#10 + '  Vcl.Forms,' + #13#10 +
        '  Unit1 in ''Unit1.pas'' {Form1},' + #13#10 + '  Unit4 in ''Unit4.pas'';';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA217
    (
      RuleID   : 'SCA217';
      Name     : 'Application.CreateForm for a frame or a class without designer entry';
      ShortDesc: 'Application.CreateForm in the .dpr creates a frame, or a form or data module whose unit has no designer comment in the uses clause';
      BadEx    : 'Application.Initialize;' + #13#10 + 'Application.CreateForm(TForm1, Form1);' + #13#10 +
        'Application.CreateForm(TFrame2, Frame2);  // TFrame2 is a frame' + #13#10 +
        'Application.Run;';
      GoodEx   : 'Application.Initialize;' + #13#10 + 'Application.CreateForm(TForm1, Form1);' + #13#10 +
        'Application.Run;' + #13#10 +
        '// the frame sits on Form1 or is created with TFrame2.Create(Form1)';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA218
    (
      RuleID   : 'SCA218';
      Name     : 'Dataset filter built from unescaped input';
      ShortDesc: 'TDataSet.Filter is built by concatenation or Format with an operand that is not escaped (filter expression injection)';
      BadEx    : 'FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + #13#10 +
        'FDQuery1.Filtered := True;';
      GoodEx   : 'FDQuery1.Filter := ''Name = '' + QuotedStr(Edit1.Text);' + #13#10 +
        'FDQuery1.Filtered := True;';
      Anchor   : 'assign';
      FixMode  : 'assisted';
      EditorHelp: True;
      EditorHelps: 'SCA218:changes:mask-with-quotedstr,SCA218.2:changes:force-number-inttostr-strtoint,SCA218.3:template:copy-onfilterrecord-template-to-clipboard,SCA218.4:template:copy-locate-call-to-clipboard'
    ),
    // SCA219
    (
      RuleID   : 'SCA219';
      Name     : 'Exception can leave an IDE notifier callback';
      ShortDesc: 'A method of a ToolsAPI notifier class (AfterCompile, ProjectCompileFinished, FileNotification, PaintLine ...) contains code that can raise, and no try..except catches it';
      BadEx    : 'procedure TBuildNotifier.ProjectCompileFinished(const Project: IOTAProject;' + #13#10 +
        '  Result: TOTACompileResult);' + #13#10 + 'begin' + #13#10 +
        '  FLines.LoadFromFile(FindNewestLog, TEncoding.UTF8);  // EEncodingError leaves the IDE' +
        #13#10 + 'end;';
      GoodEx   : 'procedure TBuildNotifier.ProjectCompileFinished(const Project: IOTAProject;' + #13#10 +
        '  Result: TOTACompileResult);' + #13#10 + 'begin' + #13#10 + '  try' + #13#10 +
        '    FLines.LoadFromFile(FindNewestLog, TEncoding.UTF8);' + #13#10 + '  except' + #13#10 +
        '    on E: Exception do' + #13#10 + '      LogToMessages(E.Message);' + #13#10 + '  end;' +
        #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    ),
    // SCA220
    (
      RuleID   : 'SCA220';
      Name     : 'File read strictly as UTF-8 without try..except';
      ShortDesc: 'LoadFromFile/LoadFromStream, TFile.ReadAllText/ReadAllLines, TStreamReader.Create or TMemIniFile.Create with TEncoding.UTF8 outside try..except - a UTF-16 or ANSI file raises EEncodingError';
      BadEx    : 'Lines.LoadFromFile(LogFile, TEncoding.UTF8);  // EEncodingError on a UTF-16 or ANSI file';
      GoodEx   : 'try' + #13#10 + '  Lines.LoadFromFile(LogFile, TEncoding.UTF8);' + #13#10 + 'except' +
        #13#10 + '  on E: EEncodingError do' + #13#10 +
        '    Lines.LoadFromFile(LogFile);  // BOM detection, else ANSI' + #13#10 + 'end;';
      Anchor   : '';
      FixMode  : '';
      EditorHelp: False;
      EditorHelps: ''
    )
  );

