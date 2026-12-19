unit uDpccKnowledgeContract;

// KOPIE - Quelle dpcc (Code Completion, Repo DelphiCodeCompletion:
// Packages/dpcc.IDE/Source/Core/Knowledge/dpcc.Knowledge.Contract.pas),
// Vertrag V1, NICHT AENDERN. Eigener Unit-Name, weil derselbe Unit-Name in
// zwei Packages das Laden des zweiten verhindert (O2-Probe 2026-12-18,
// EPackageError); der Teil ab 'interface' ist byte-gleich mit der Quelle
// (Kommentare darin auf Deutsch mit Umlauten - so steht es in dpcc).
// Gate tools/dpcc_contract_gate.py: vergleicht diesen Teil mit der Quelle,
// wenn sie auf dem Rechner liegt, und immer mit der Pruefsumme unten.
// Nur uIDEDpccKnowledge benutzt die Unit (Konzept_DpccWissensdienst).
// Vertrag-SHA256: 85ea341ac5e7dd18f70008d0846631dc525a806e87fd0ceae65546eccd72b663

interface

const
  /// <summary>Name der Komponente unter Application.</summary>
  DPCC_KNOWLEDGE_COMPONENT = 'DpccKnowledgeService';
  /// <summary>Stand des Vertrags (ContractVersion).</summary>
  DPCC_KNOWLEDGE_CONTRACT = 1;

  // Fähigkeiten (Capabilities, Bits).
  DPCC_CAP_DECLARING_UNITS = $0001;
  /// <summary>Spalten 5 und 6 der Antwort (Kurzform).</summary>
  DPCC_CAP_SHORT_FORM = $0002;

  // Zustand (State).
  /// <summary>Abgeschaltet, Sprachserver nicht gestartet oder nicht erreichbar.</summary>
  DPCC_STATE_OFF = 0;
  /// <summary>Antworten möglich, aber der Index wird noch aufgebaut (Listen evtl. unvollständig).</summary>
  DPCC_STATE_INDEXING = 1;
  DPCC_STATE_READY = 2;

  // Ergebnis einer Abfrage.
  /// <summary>Nicht verfügbar (Zustand OFF, Fähigkeit fehlt, Fehler); AResult leer.</summary>
  DPCC_ANSWER_NONE = -1;
  /// <summary>Läuft noch; später noch einmal fragen (die Antwort landet im Zwischenspeicher von dpcc).</summary>
  DPCC_ANSWER_PENDING = 0;
  /// <summary>AResult gilt, auch leer (dpcc kennt keine Unit, die den Namen deklariert).</summary>
  DPCC_ANSWER_READY = 1;

  /// <summary>Höchste Wartezeit einer Abfrage im Hauptthread; größere Werte werden gekappt.</summary>
  DPCC_MAX_WAIT_MS = 250;
  /// <summary>Zusatzzeile: Der Index wird noch aufgebaut, die Liste kann unvollständig sein.</summary>
  DPCC_LINE_INDEXING = '#indexing';

type
  IDpccKnowledge1 = interface
    ['{DA1D5481-C0F5-4ACB-AF0C-8D80D154BBA2}']
    /// <summary>= DPCC_KNOWLEDGE_CONTRACT.</summary>
    function ContractVersion: Integer;
    /// <summary>DPCC_CAP_*.</summary>
    function Capabilities: Cardinal;
    /// <summary>DPCC_STATE_*.</summary>
    function State: Integer;
    /// <summary>Ändert sich, wenn sich das Wissen ändert (Index neu, Server neu, Zustand gewechselt). Wer etwas aus
    /// früheren Antworten ableitet (etwa ob eine Hilfe angeboten wird), rechnet bei einer neuen Zahl neu.</summary>
    function Generation: Int64;
    /// <summary>Welche Units deklarieren AName (genau, ohne Groß/Klein) als importierbares Symbol (interface,
    /// oberste Ebene)? AFileName ist die Datei, in der AName fehlt: Sie wählt das Projekt, und ihre eigene Unit fällt
    /// weg. Wartet höchstens AWaitMs (gekappt auf DPCC_MAX_WAIT_MS); 0 = nur anstoßen bzw. Zwischenspeicher lesen.
    /// Liefert DPCC_ANSWER_*; AResult in Zeilenform (siehe Kopf der Unit).</summary>
    function DeclaringUnits(const AFileName, AName: string; AWaitMs: Cardinal; out AResult: string): Integer;
  end;

implementation

end.
