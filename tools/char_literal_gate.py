#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Char-Literal-Gate: kein AnsiChar-Zeichenliteral im eigenen Pascal-Code.

WARUM (gemessen 2026-11-15 per Sonde): Unter {$HIGHCHARUNICODE OFF} - der
Delphi-Voreinstellung - sind

  * dezimale Zeichenliterale #128..#255 und
  * hexadezimale Zeichenliterale mit weniger als vier Ziffern #$80..#$FF

AnsiChar, nicht WideChar. Trifft ein solches Literal auf einen Char
(Vergleich, Zuweisung, Verkettung mit einem string), wandelt der Compiler
es ueber die ANSI-Codepage (cp1252): #128 wird U+20AC (Euro), NICHT U+0080.
`if C < #128 then <ASCII-Pfad>` gilt damit fuer jedes Zeichen unter U+20AC
- Umlaute, Akzente, Griechisch, Kyrillisch laufen in den ASCII-Zweig.
Zwei Faelle davon standen jahrelang unbemerkt auf main (FoldLower,
LowerCharBmp); kein Test fing sie, weil keiner ein Zeichen zwischen
U+0080 und U+20AC pruefte.

RICHTIG ist die numerische Grenze `Ord(C) < $80` oder ein vierstelliges
Hex-Literal `#$0080` (vierstellig ist immer WideChar).

GEMEINT kann die cp1252-Bedeutung trotzdem sein - im AnsiString-,
AnsiChar- oder Byte-Kontext ist das Literal korrekt. Solche Zeilen tragen
in einem Kommentar DERSELBEN Zeile den Marker

    // char-literal-gate: ansi <Begruendung>

GEPRUEFT werden getrackte .pas/.inc/.dpr ausserhalb der Kundencode-
Verzeichnisse (KUNDENCODE unten: Eingaben fuer den Analyser, nicht unser
Code). Kommentare und String-Inhalte zaehlen nicht.

Aufruf:
  python tools/char_literal_gate.py            # ganzes Repo
  python tools/char_literal_gate.py A.pas ...  # nur diese Dateien
  python tools/char_literal_gate.py --selftest # eingebettete Faelle

Exit 0 = gruen, 1 = Verstoss (bzw. Selbsttest rot).
"""
import io
import os
import re
import subprocess
import sys

if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENDUNGEN = ('.pas', '.inc', '.dpr')
MARKER = 'char-literal-gate: ansi'

# Verzeichnisse mit absichtlichem Kundencode (Eingaben des Analysers,
# Demo-/Showcase-Quellen, Goldkorpus) - je mit Grund.
KUNDENCODE = {
    'examples/':                      'Showcase-/Demo-Kundencode',
    'docs/samples/':                  'Doku-Beispiele fuer Detektoren',
    'tests/golden-corpus/':           'Goldkorpus (FP-Reproducer)',
    'StaticCodeAnalyserForm/resources/': 'Beispiel-Units der Form-Demo',
    'VarNameProject/demo/':           'Demo-Eingaben des VarName-Projekts',
}

# Bekannte Stellen, die ein ANDERER Zweig behebt (Datei, Zeileninhalt ohne
# Rand-Leerraum) - sie werden genannt, machen das Gate aber nicht rot. Nur
# genau diese Zeile: jede neue Stelle derselben Datei ist rot. Steht die
# Zeile nicht mehr da (Zweig gemergt), meldet das Gate den Eintrag als
# entfernbar; rot wird es davon nicht, damit die Merge-Reihenfolge der
# Zweige frei bleibt.
BEKANNT = {
    ('SCA.SharedUI/sources/uFindingFilter.pas', 'else if AChar < #128 then'):
        'LowerCharBmp - behoben auf p/hauptgrid-angleichen (e8ca5ed4), '
        'hier bewusst nicht angefasst',
}


def ist_ausgeschlossen(rel):
    rel = rel.replace('\\', '/')
    if '__history/' in rel or '__recovery/' in rel:
        return True
    return any(rel.startswith(p) for p in KUNDENCODE)


def finde(text):
    """Liefert [(zeile, literal)] fuer jedes AnsiChar-Literal ausserhalb
    von Kommentaren/Strings, dessen Zeile keinen Marker im Kommentar hat."""
    funde = []          # (zeile, literal)
    marker_zeilen = set()
    i = 0
    n = len(text)
    zeile = 1

    def kommentar(von, bis, startzeile):
        # Marker gilt fuer jede Zeile, die der Kommentar beruehrt.
        stueck = text[von:bis]
        z = startzeile
        for teil in stueck.split('\n'):
            if MARKER in teil:
                marker_zeilen.add(z)
            z += 1

    while i < n:
        c = text[i]
        if c == '\n':
            zeile += 1
            i += 1
        elif c == '/' and text.startswith('//', i):
            j = text.find('\n', i)
            j = n if j < 0 else j
            kommentar(i, j, zeile)
            i = j
        elif c == '{':
            j = text.find('}', i + 1)
            j = n if j < 0 else j + 1
            kommentar(i, j, zeile)
            zeile += text.count('\n', i, j)
            i = j
        elif c == '(' and text.startswith('(*', i):
            j = text.find('*)', i + 2)
            j = n if j < 0 else j + 2
            kommentar(i, j, zeile)
            zeile += text.count('\n', i, j)
            i = j
        elif c == "'":
            # Mehrzeiliger Textblock (Delphi 12): ''' am Zeilenende.
            rest = text[i + 3:text.find('\n', i) if '\n' in text[i:] else n]
            if text.startswith("'''", i) and rest.strip() == '':
                m = re.compile(r"\n[ \t]*'''").search(text, i + 3)
                j = n if m is None else m.end()
                zeile += text.count('\n', i, j)
                i = j
                continue
            j = i + 1
            while j < n:
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    j += 1
                    break
                if text[j] == '\n':     # unterminiert: an der Zeile enden
                    break
                j += 1
            i = j
        elif c == '#':
            m = re.compile(r'#(\$[0-9A-Fa-f]+|[0-9]+)').match(text, i)
            if m is None:
                i += 1
                continue
            lit = m.group(0)
            ziff = m.group(1)
            if ziff.startswith('$'):
                wert = int(ziff[1:], 16)
                ansi = len(ziff) - 1 < 4 and 0x80 <= wert <= 0xFF
            else:
                wert = int(ziff)
                ansi = 128 <= wert <= 255
            if ansi:
                funde.append((zeile, lit))
            i = m.end()
        elif c.isalpha() or c == '_' or c == '&':
            # Bezeichner (auch &Escaped) am Stueck ueberspringen.
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == '_'):
                j += 1
            i = j
        else:
            i += 1
    return [(z, l) for z, l in funde if z not in marker_zeilen]


def lies(pfad):
    roh = io.open(pfad, 'rb').read()
    try:
        return roh.decode('utf-8-sig')
    except UnicodeDecodeError:
        return roh.decode('cp1252', errors='replace')


def getrackte_dateien():
    aus = subprocess.run(['git', 'ls-files'], cwd=REPO, capture_output=True,
                         text=True, encoding='utf-8').stdout
    return [z.strip() for z in aus.split('\n') if z.strip()]


SELBSTTEST = [
    # (Name, Quelltext, erwartete Zeilen)
    ('dezimal 128 im Vergleich', "if C < #128 then", [1]),
    ('dezimal 127 ist ASCII', "if C < #127 then", []),
    ('dezimal 255', "X := #255;", [1]),
    ('dezimal 256 ist WideChar', "X := #256;", []),
    ('hex zweistellig', "Result := #$80;", [1]),
    ('hex zweistellig klein', "Result := #$ff;", [1]),
    ('hex vierstellig ist WideChar', "Result := #$0080;", []),
    ('hex 7F', "Result := #$7F;", []),
    ('hex dreistellig (Doku schweigt, vorsichtshalber rot)', "Result := #$0FF;", [1]),
    ('Kommentar //', "X := 1; // if C < #128", []),
    ('Kommentar { }', "{ #$80 }\nX := #$A0;", [2]),
    ('Kommentar (* *)', "(* #200\n #201 *) Y := #202;", [2]),
    ('String-Inhalt', "S := 'Preis #128 Euro';", []),
    ('String mit Doppelapostroph', "S := 'it''s #200'; T := #200;", [1]),
    ('Verkettung', "S := 'a'#$FC'b';", [1]),
    ('Marker gleiche Zeile', "B := #$80; // char-literal-gate: ansi Byte", []),
    ('Marker in Klammerkommentar',
     "B := #$80; { char-literal-gate: ansi cp1252 }", []),
    ('Marker gilt nicht fuer Folgezeile',
     "// char-literal-gate: ansi\nB := #$80;", [2]),
    ('mehrere je Zeile', "if (C = #$A0) or (C = #160) then", [1, 1]),
    ('Textblock', "S := '''\n  #200\n  ''';\nT := #200;", [4]),
    ('Bezeichner mit Ziffern', "X128 := 1; Y := X128;", []),
    ('Direktive', "{$IF CompilerVersion >= 128}", []),
]


def selbsttest():
    rot = 0
    for name, quelle, erwartet in SELBSTTEST:
        ist = [z for z, _l in finde(quelle)]
        if ist != erwartet:
            rot += 1
            print('SELBSTTEST ROT: %s - erwartet %r, ist %r'
                  % (name, erwartet, ist))
    if rot:
        print('SELBSTTEST: %d von %d Faellen rot.' % (rot, len(SELBSTTEST)))
        return 1
    print('SELBSTTEST GRUEN: %d Faelle.' % len(SELBSTTEST))
    return 0


def main(argv):
    if '--selftest' in argv:
        return selbsttest()
    if argv:
        dateien = []
        for a in argv:
            p = os.path.abspath(a)
            rel = os.path.relpath(p, REPO).replace('\\', '/')
            dateien.append((rel, p))
    else:
        dateien = [(r, os.path.join(REPO, r)) for r in getrackte_dateien()]
    verstoesse = []
    bekannt = []
    gesehen = set()
    geprueft = 0
    for rel, pfad in dateien:
        if os.path.splitext(rel)[1].lower() not in ENDUNGEN:
            continue
        if ist_ausgeschlossen(rel) or not os.path.isfile(pfad):
            continue
        geprueft += 1
        text = lies(pfad)
        zeilen = text.split('\n')
        for z, lit in finde(text):
            quelle = zeilen[z - 1].strip()
            if (rel, quelle) in BEKANNT:
                gesehen.add((rel, quelle))
                bekannt.append((rel, z, lit, BEKANNT[(rel, quelle)]))
            else:
                verstoesse.append((rel, z, lit, quelle))

    for rel, z, lit, warum in bekannt:
        print('BEKANNT (nicht rot): %s:%d  %s  - %s' % (rel, z, lit, warum))
    geprueft_rel = {r for r, _p in dateien}
    for schluessel in sorted(BEKANNT):
        if schluessel[0] in geprueft_rel and schluessel not in gesehen:
            print('HINWEIS: BEKANNT-Eintrag ohne Treffer, entfernbar: %s | %s'
                  % schluessel)
    if not verstoesse:
        print('GATE GRUEN: %d Pascal-Dateien geprueft, kein AnsiChar-'
              'Zeichenliteral ohne Marker.' % geprueft)
        return 0
    print('ANSICHAR-ZEICHENLITERALE (%d):' % len(verstoesse))
    for rel, z, lit, quelle in verstoesse:
        print('  %s:%d  %s  | %s' % (rel, z, lit, quelle[:90]))
    print('')
    print('Unter {$HIGHCHARUNICODE OFF} sind #128..#255 und #$80..#$FF')
    print('AnsiChar; im Char-Kontext wandelt der Compiler sie ueber cp1252')
    print('(#128 = U+20AC Euro, nicht U+0080).')
    print('Beheben: numerisch vergleichen (Ord(C) < $80) oder vierstellig')
    print('schreiben (#$0080, #$00FC). Ist cp1252/AnsiChar/Byte WIRKLICH')
    print('gemeint, die Zeile mit "// %s <Grund>" markieren.' % MARKER)
    print('')
    print('NICHT geprueft (Kundencode, je mit Grund):')
    for p in sorted(KUNDENCODE):
        print('  %-36s %s' % (p, KUNDENCODE[p]))
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
