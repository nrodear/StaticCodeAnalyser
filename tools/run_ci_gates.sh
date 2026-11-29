#!/usr/bin/env bash
# run_ci_gates.sh - die CI-Gates lokal fahren, bevor ein Zweig gemergt wird.
#
# Die Schrittliste steht NICHT in diesem Skript: es liest jeden 'run:'-
# Schritt aus .github/workflows/*.yml und fuehrt ihn so aus, wie GitHub es
# auf ubuntu-latest tut (bash -e, Arbeitsordner = Repo-Wurzel). Ein neuer
# Workflow oder ein neuer Schritt laeuft damit ohne Pflege mit.
#
# Nicht ausgefuehrt werden:
#   - Schritte mit 'if: failure()' - das sind die Erklaerungen bei Rot;
#   - 'uses: actions/checkout' - der Arbeitsbaum IST der Checkout;
#   - die Workflows in SKIP (unten), mit Grund: sie brauchen einen
#     Docker-Daemon, docker-publish.yml zusaetzlich Registry-Login und
#     Release-Tag. Ihre dockerfreien Teile lassen sich direkt aufrufen:
#     'sh docker/fake/sca --version'.
#
# Selbsttest: was der Leser NICHT nachbilden kann (ein Schritt mit 'env:',
# 'shell:' oder 'working-directory:', ein anderes 'if:' als failure(), ein
# 'uses:' ausser actions/checkout, Job-'strategy'/'defaults', ein Workflow
# ganz ohne run:-Schritt), bricht den Lauf mit Exit 2 ab, statt den Schritt
# still auszulassen. Vor jeder Lese-Runde prueft er sich ausserdem an einem
# eingebauten Muster-Workflow.
#
# python3: auf Windows ist 'python3' oft nur der Store-Stub. Dann legt das
# Skript im Logordner einen Shim 'python3' an, der das echte 'python' ueber
# seinen ABSOLUTEN Pfad startet (ein relativer Shim-Pfad zerbricht, sobald
# ein Schritt das Verzeichnis wechselt).
#
# Aufruf:
#   bash tools/run_ci_gates.sh <logordner> [repo]   # alle Gates, je Schritt ein Log
#   bash tools/run_ci_gates.sh --list [repo]        # nur die Schrittliste
#
# EXIT-CODE: 0 alle Schritte gruen, 1 mindestens einer rot,
#            2 Aufruf-/Lesefehler (Workflow nicht nachbildbar, kein Python).

set -u

if [ $# -lt 1 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
  sed -n '2,36p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
fi

MODE=run
if [ "$1" = "--list" ]; then
  MODE=list
  LOG=$(mktemp -d 2>/dev/null || echo "${TMPDIR:-/tmp}/run_ci_gates.$$")
else
  LOG=$1
fi
REPO=${2:-$(cd "$(dirname "$0")/.." && pwd)}

mkdir -p "$LOG" || { echo "Logordner nicht anlegbar: $LOG" >&2; exit 2; }
LOG=$(cd "$LOG" && pwd)
REPO=$(cd "$REPO" 2>/dev/null && pwd) || { echo "Repo nicht gefunden: ${2:-}" >&2; exit 2; }
[ -d "$REPO/.github/workflows" ] || { echo "Kein .github/workflows in $REPO" >&2; exit 2; }

# Windows-Python versteht /c/...-Pfade nicht; cygpath gibt es in Git Bash.
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }

ist_python3() { "$1" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1; }

if ist_python3 python3; then
  PY=$(command -v python3)
else
  PY=
  for kandidat in python py; do
    pfad=$(command -v "$kandidat" 2>/dev/null) || continue
    if ist_python3 "$pfad"; then PY=$pfad; break; fi
  done
  [ -n "$PY" ] || { echo "Kein Python 3 gefunden (python3/python/py)" >&2; exit 2; }
  mkdir -p "$LOG/.shim"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$PY" > "$LOG/.shim/python3"
  chmod +x "$LOG/.shim/python3"
  export PATH="$LOG/.shim:$PATH"
fi
export PYTHONUTF8=1

rm -rf "$LOG/steps"
mkdir -p "$LOG/steps"

# ---- Workflows lesen -------------------------------------------------
# Kleiner Leser fuer die YAML-Teilmenge der Workflows (Mappings, Listen,
# Block-Skalare '|', Skalare); PyYAML ist nicht vorausgesetzt.
(cd "$REPO" && "$PY" - "$(winpath "$LOG/steps")" <<'PY'
import os
import re
import sys

SKIP = {
    'docker.yml': 'braucht einen Docker-Daemon (docker build/run des Fake-Images)',
    'docker-publish.yml': 'braucht Docker, Registry-Login und einen Release-Tag',
}
TOP_OK = {'name', 'on', 'jobs', 'permissions', 'concurrency'}
JOB_OK = {'name', 'runs-on', 'steps', 'timeout-minutes', 'permissions'}
STEP_OK = {'name', 'run', 'if', 'uses', 'id', 'with', 'timeout-minutes'}


class Fehler(Exception):
    pass


def einzug(zeile):
    return len(zeile) - len(zeile.lstrip(' '))


KEY = re.compile(r'''^("[^"]*"|'[^']*'|[^\s"'#\-][^:]*?|-[^\s][^:]*?):(?:\s+(.*))?$''')


def skalar(text):
    text = text.strip()
    if text.startswith('"') and text.endswith('"') and len(text) >= 2:
        return text[1:-1].replace('\\"', '"').replace('\\\\', '\\')
    if text.startswith("'") and text.endswith("'") and len(text) >= 2:
        return text[1:-1].replace("''", "'")
    return re.sub(r'\s+#.*$', '', text)


class Leser:
    def __init__(self, text):
        self.z = text.split('\n')
        self.i = 0

    def leer(self):
        while self.i < len(self.z):
            s = self.z[self.i].strip()
            if s and not s.startswith('#'):
                return False
            self.i += 1
        return True

    def knoten(self):
        if self.leer():
            return None
        zeile = self.z[self.i]
        if zeile.lstrip().startswith('-'):
            return self.liste(einzug(zeile))
        return self.mapping(einzug(zeile))

    def mapping(self, ind):
        d = {}
        while not self.leer():
            zeile = self.z[self.i]
            k = einzug(zeile)
            if k < ind or (k == ind and zeile.lstrip().startswith('- ')):
                break
            if k > ind:
                raise Fehler('Zeile %d: unerwarteter Einzug' % (self.i + 1))
            m = KEY.match(zeile.strip())
            if not m:
                raise Fehler('Zeile %d: kein Schluessel: %s' % (self.i + 1, zeile.strip()))
            key = skalar(m.group(1))
            rest = (m.group(2) or '').strip()
            self.i += 1
            d[key] = self.wert(rest, ind)
        return d

    def wert(self, rest, ind):
        if rest[:1] in ('|', '>'):
            if rest not in ('|', '|-'):
                raise Fehler('Zeile %d: Block-Skalar %r nicht unterstuetzt' % (self.i, rest))
            zeilen = []
            while self.i < len(self.z):
                zeile = self.z[self.i]
                if zeile.strip() and einzug(zeile) <= ind:
                    break
                zeilen.append(zeile)
                self.i += 1
            while zeilen and not zeilen[-1].strip():
                zeilen.pop()
            tief = min((einzug(z) for z in zeilen if z.strip()), default=0)
            return '\n'.join(z[tief:] for z in zeilen) + '\n'
        if rest and not rest.startswith('#'):
            return skalar(rest)
        if self.leer():
            return None
        zeile = self.z[self.i]
        k = einzug(zeile)
        if k > ind or (k == ind and zeile.lstrip().startswith('- ')):
            return self.knoten()
        return None

    def liste(self, ind):
        werte = []
        while not self.leer():
            zeile = self.z[self.i]
            if einzug(zeile) != ind or not zeile.lstrip().startswith('-'):
                break
            inhalt = zeile.strip()[1:].lstrip()
            if not inhalt:
                self.i += 1
                werte.append(self.knoten())
                continue
            if KEY.match(inhalt):
                spalte = len(zeile) - len(inhalt)
                self.z[self.i] = ' ' * spalte + inhalt
                werte.append(self.mapping(spalte))
            else:
                self.i += 1
                werte.append(skalar(inhalt))
        return werte


def schritte(datei, text):
    doc = Leser(text).knoten()
    if not isinstance(doc, dict) or not isinstance(doc.get('jobs'), dict):
        raise Fehler('%s: kein jobs-Abschnitt' % datei)
    fremd = set(doc) - TOP_OK
    if fremd:
        raise Fehler('%s: nicht nachgebildet: %s' % (datei, ', '.join(sorted(fremd))))
    aus = []
    for job, inhalt in doc['jobs'].items():
        if not isinstance(inhalt, dict) or not isinstance(inhalt.get('steps'), list):
            raise Fehler('%s/%s: keine steps-Liste' % (datei, job))
        fremd = set(inhalt) - JOB_OK
        if fremd:
            raise Fehler('%s/%s: nicht nachgebildet: %s' % (datei, job, ', '.join(sorted(fremd))))
        for nr, st in enumerate(inhalt['steps'], 1):
            ort = '%s/%s Schritt %d' % (datei, job, nr)
            if not isinstance(st, dict):
                raise Fehler('%s: kein Mapping' % ort)
            fremd = set(st) - STEP_OK
            if fremd:
                raise Fehler('%s: nicht nachgebildet: %s' % (ort, ', '.join(sorted(fremd))))
            if 'uses' in st:
                if not str(st['uses']).startswith('actions/checkout@'):
                    raise Fehler('%s: uses %s nicht nachgebildet' % (ort, st['uses']))
                continue
            if 'if' in st:
                bedingung = str(st['if']).replace('${{', '').replace('}}', '').strip()
                if bedingung == 'failure()':
                    continue
                raise Fehler('%s: if: %s nicht nachgebildet' % (ort, st['if']))
            if not isinstance(st.get('run'), str) or not st['run'].strip():
                raise Fehler('%s: weder run noch uses' % ort)
            aus.append((job, nr, st.get('name') or st['run'].split('\n')[0], st['run']))
    if not aus:
        raise Fehler('%s: kein einziger run:-Schritt gelesen' % datei)
    return aus


MUSTER = '''# Kommentar
name: Muster
on:
  push:
    branches: [ main ]
jobs:
  a:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Eins
        run: python3 x.py --selftest  # Kommentar
      - name: "Zwei: mit Doppelpunkt"
        run: |
          echo eins
          # kein Kommentar, sondern Inhalt

          echo zwei
      - name: Erklaerung
        if: failure()
        run: echo nie
  b:
    runs-on: ubuntu-latest
    steps:
      - run: echo b
'''


def selbsttest():
    soll = [('a', 2, 'Eins', 'python3 x.py --selftest'),
            ('a', 3, 'Zwei: mit Doppelpunkt',
             'echo eins\n# kein Kommentar, sondern Inhalt\n\necho zwei\n'),
            ('b', 1, 'echo b', 'echo b')]
    ist = schritte('muster.yml', MUSTER)
    if ist != soll:
        raise Fehler('Selbsttest des Lesers: %r != %r' % (ist, soll))
    for falsch in ('        env:\n          X: 1\n', '        if: success()\n',
                   '        working-directory: sub\n', '        uses: ./lokal\n'):
        try:
            schritte('muster.yml', MUSTER.replace(
                '      - run: echo b\n', '      - name: b\n        run: echo b\n' + falsch))
        except Fehler:
            continue
        raise Fehler('Selbsttest des Lesers: %r nicht abgelehnt' % falsch.strip())


def main():
    ziel = sys.argv[1]
    selbsttest()
    wf = '.github/workflows'
    dateien = sorted(f for f in os.listdir(wf) if f.endswith(('.yml', '.yaml')))
    for f in sorted(SKIP):
        if f not in dateien:
            print('WARNUNG: SKIP nennt %s, das es nicht mehr gibt' % f, file=sys.stderr)
    lfd = 0
    with open(os.path.join(ziel, 'manifest.tsv'), 'w', encoding='utf-8', newline='\n') as man:
        for f in dateien:
            if f in SKIP:
                man.write('SKIP\t%s\t%s\n' % (f, SKIP[f]))
                continue
            with open(os.path.join(wf, f), encoding='utf-8-sig') as h:
                text = h.read()
            for job, nr, name, run in schritte(f, text):
                lfd += 1
                sid = '%02d-%s-%s-%d' % (lfd, os.path.splitext(f)[0], job, nr)
                with open(os.path.join(ziel, sid + '.sh'), 'w', encoding='utf-8', newline='\n') as h:
                    h.write(run)
                man.write('RUN\t%s\t%s\n' % (sid, ' '.join(name.split())))


try:
    main()
except Fehler as e:
    print('FEHLER: %s' % e, file=sys.stderr)
    sys.exit(2)
PY
) || { echo "Workflows nicht lesbar - siehe Meldung oben (Exit 2)" >&2; exit 2; }

# ---- Ausfuehren ------------------------------------------------------
gesamt=0; anzahl=0; rot=0
vorher=$(cd "$REPO" && git status --porcelain 2>/dev/null)
while IFS=$'\t' read -r art sid name; do
  if [ "$art" = "SKIP" ]; then
    echo "SKIP   $sid ($name)"
    continue
  fi
  anzahl=$((anzahl + 1))
  if [ "$MODE" = "list" ]; then
    echo "RUN    $sid  $name"
    continue
  fi
  (cd "$REPO" && bash --noprofile --norc -e "$LOG/steps/$sid.sh") > "$LOG/$sid.log" 2>&1
  rc=$?
  if [ $rc -ne 0 ]; then gesamt=1; rot=$((rot + 1)); fi
  printf 'rc=%-3s %s  %s\n' "$rc" "$sid" "$name"
done < "$LOG/steps/manifest.tsv"

if [ "$MODE" = "list" ]; then
  echo "$anzahl Schritte"
  rm -rf "$LOG"
  exit 0
fi

nachher=$(cd "$REPO" && git status --porcelain 2>/dev/null)
if [ "$vorher" != "$nachher" ]; then
  echo "WARNUNG: die Gates haben den Arbeitsbaum veraendert (git status vorher/nachher verschieden)"
fi
echo "GESAMT rc=$gesamt ($anzahl Schritte, $rot rot; Logs in $LOG)"
exit $gesamt
