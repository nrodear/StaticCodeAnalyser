#!/bin/sh
# Rauchtest der Linux64-ELF von SCA.CLI auf dem Linux-Rechner.
#
# Startet normalerweise tools/linux/build-sca-cli-linux.ps1 per ssh; von Hand:
#   sh tools/linux/remote-smoke.sh <dir> [stamp] [docker|nodocker]
# <dir> enthaelt SCA.CLI, rules/, docker/, examples/ShowcaseDemo und
# tests/fixtures/projectrefs (so legt es das Bauskript ab).
# Mit "docker" (Vorgabe) wird zusaetzlich das Image aus der ELF gebaut und
# docker/smoke-test.sh im Container gefahren; diese Zeilen beginnen mit "docker".
#
# Ergebnis in <dir>/logs/<stamp>/:
#   smoke.log    Umgebung, jeder Aufruf mit Exit-Code, Dauer, Ausgabe-Anfang
#   summary.txt  eine Zeile OK/FAIL je Pruefung
#   *.out        vollstaendige Ausgabe je Aufruf
#   *.sarif      Berichte (showcase, showcase-parallel, pr-<fall>)
#   docker-*     Image-Bau und Rauchtest im Container
# Exit-Code = Zahl der Fehlschlaege (0 = alles gruen).

set -u
DIR=${1:?usage: remote-smoke.sh <dir> [stamp]}
STAMP=${2:-$(date +%Y%m%d-%H%M%S)}
MODE=${3:-docker}
LOG="$DIR/logs/$STAMP"
mkdir -p "$LOG" || exit 90
BIN="$DIR/SCA.CLI"
FAILS=0
RC=0
SECS=0

say() { printf '%s\n' "$*" | tee -a "$LOG/smoke.log"; }
ok()  { say "OK   $*";   printf 'OK   %s\n' "$*" >> "$LOG/summary.txt"; }
bad() { say "FAIL $*";   printf 'FAIL %s\n' "$*" >> "$LOG/summary.txt"; FAILS=$((FAILS + 1)); }
info() { say "INFO $*";  printf 'INFO %s\n' "$*" >> "$LOG/summary.txt"; }

# run <name> <cmd...>: Ausgabe nach <name>.out, Exit-Code in RC, Dauer in SECS.
run() {
  name=$1; shift
  t0=$(date +%s)
  "$@" > "$LOG/$name.out" 2>&1
  RC=$?
  SECS=$(( $(date +%s) - t0 ))
  say "---- $name rc=$RC ${SECS}s"
  head -n 40 "$LOG/$name.out" >> "$LOG/smoke.log"
}

# expect_rc <name> <erlaubte Codes...>
expect_rc() {
  name=$1; shift
  for e in "$@"; do
    if [ "$RC" = "$e" ]; then ok "$name rc=$RC (${SECS}s)"; return; fi
  done
  bad "$name rc=$RC, erwartet: $*"
}

# Zahl der Funde einer SARIF-Datei ("?" ohne python3 oder bei Lesefehler).
count() {
  python3 -c 'import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8-sig"))
print(sum(len(r.get("results",[])) for r in d["runs"]))' "$1" 2>/dev/null || echo "?"
}

say "== SCA.CLI Linux-Rauchtest $STAMP"
{
  date
  uname -a
  head -n 3 /etc/os-release
  ldd --version 2>&1 | head -n 1
  printf 'ulimit -s soft=%s hard=%s\n' "$(ulimit -s)" "$(ulimit -Hs)"
  ls -l "$BIN"
  if command -v file > /dev/null; then file "$BIN"; fi
  ldd "$BIN" 2>&1
} >> "$LOG/smoke.log" 2>&1

if [ ! -f "$BIN" ]; then
  bad "ELF fehlt: $BIN"
  exit "$FAILS"
fi
chmod +x "$BIN"

# Frischer Konfigurationsordner je Lauf (L11), nichts vom Benutzer.
export XDG_CONFIG_HOME="$LOG/xdg"

# L2: mit 8 MB Stapel soll die CLI laufen und warnen.
run version-8mb sh -c 'ulimit -s 8192 && exec "$0" --version' "$BIN"
expect_rc version-8mb 0
if grep -qi stack "$LOG/version-8mb.out"; then info "8-MB-Stapel: Warnung ausgegeben"; else info "8-MB-Stapel: keine Warnung"; fi

if ! ulimit -s 32768 2>/dev/null; then
  info "ulimit -s 32768 nicht moeglich (hard=$(ulimit -Hs)) - Rest laeuft mit $(ulimit -s) KB"
fi

run version "$BIN" --version
expect_rc version 0
if grep -q 'StaticCodeAnalyser v' "$LOG/version.out"; then ok "Versionstext: $(head -n 1 "$LOG/version.out")"; else bad "Versionstext fehlt"; fi

run help "$BIN" --help
expect_rc help 0

run badopt "$BIN" --gibtsnicht
expect_rc badopt 99

SHOW="$DIR/examples/ShowcaseDemo"
TIMEV=
if [ -x /usr/bin/time ]; then TIMEV="/usr/bin/time -v"; fi
run showcase $TIMEV "$BIN" --path "$SHOW" --base-dir "$SHOW" --full --profile strict \
  --min-severity hint --quiet --report-sarif "$LOG/showcase.sarif"
expect_rc showcase 3
info "showcase: $(count "$LOG/showcase.sarif") Funde, ${SECS}s"
if [ -n "$TIMEV" ]; then
  info "showcase: Spitzenspeicher $(sed -n 's/.*Maximum resident set size (kbytes): //p' "$LOG/showcase.out") KB"
fi

run showcase-failnone "$BIN" --path "$SHOW" --base-dir "$SHOW" --full --profile strict \
  --min-severity hint --quiet --fail-on none
expect_rc showcase-failnone 0

# L3: parallel = seriell.
run showcase-parallel "$BIN" --path "$SHOW" --base-dir "$SHOW" --full --profile strict \
  --min-severity hint --quiet --parallel --report-sarif "$LOG/showcase-parallel.sarif"
expect_rc showcase-parallel 3
A=$(count "$LOG/showcase.sarif"); B=$(count "$LOG/showcase-parallel.sarif")
if [ "$A" = "$B" ]; then ok "parallel = seriell ($A)"; else bad "parallel $B != seriell $A"; fi

if [ -f "$XDG_CONFIG_HOME/StaticCodeAnalyser/analyser.ini" ]; then
  ok "analyser.ini unter XDG_CONFIG_HOME angelegt"
else
  info "keine analyser.ini unter $XDG_CONFIG_HOME/StaticCodeAnalyser"
fi

# L22/L23: Projektdatei-Regeln SCA209-217 je Testprojekt.
PR="$DIR/tests/fixtures/projectrefs"
for d in "$PR"/*/; do
  c=$(basename "$d")
  [ -f "$d/Project1.dproj" ] || continue
  run "pr-$c" "$BIN" --project "$d/Project1.dproj" --base-dir "$d" --profile strict \
    --min-severity hint --quiet --report-sarif "$LOG/pr-$c.sarif"
  expect_rc "pr-$c" 0 1 2 3
  printf '%s %s\n' "$c" "$(count "$LOG/pr-$c.sarif")" >> "$LOG/pr-counts.txt"
done

# Docker: Image aus der ELF bauen, Rauchtest im Container (Stufe 2).
if [ "$MODE" = docker ]; then
  IMG="sca-linux-test:$STAMP"
  mkdir -p "$DIR/docker/bin" && cp "$BIN" "$DIR/docker/bin/sca"
  # Kleiner Build-Kontext: das Dockerfile braucht nur docker/bin/sca und rules/.
  printf '%s\n' logs examples tests tools SCA.CLI > "$DIR/.dockerignore"
  run docker-build docker build -f "$DIR/docker/Dockerfile" --build-arg SCA_BIN=docker/bin/sca -t "$IMG" "$DIR"
  expect_rc docker-build 0
  if [ "$RC" = 0 ]; then
    info "docker-image $(docker image inspect -f '{{.Size}}' "$IMG" 2>/dev/null) Bytes"
    # smoke-test.sh mountet das Arbeitsverzeichnis als /src: SMOKE_OUT relativ dazu.
    run docker-smoke sh -c 'cd "$1" && SMOKE_OUT="$2" sh docker/smoke-test.sh "$3" real' sh "$DIR" "logs/$STAMP/docker-smoke" "$IMG"
    expect_rc docker-smoke 0
    docker tag "$IMG" sca-linux-test:latest > /dev/null 2>&1
    docker rmi "$IMG" > /dev/null 2>&1
  fi
fi

say "== Ergebnis: $FAILS Fehlschlaege (Protokoll $LOG)"
exit "$FAILS"
