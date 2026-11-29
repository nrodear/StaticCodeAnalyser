#!/bin/sh
# Smoke test for a StaticCodeAnalyser image.
#
#   sh docker/smoke-test.sh <image> fake   # image built from docker/fake/sca
#   sh docker/smoke-test.sh <image> real   # image built from the Linux64 ELF
#
# Run from the repository root (examples/ShowcaseDemo is the scan target).
# Exits non-zero on the first failed check.

IMAGE=${1:?image}
MODE=${2:?fake|real}
OUT=${SMOKE_OUT:-smoke-out}
fail() { printf 'SMOKE FAIL: %s\n' "$1" >&2; exit 1; }

# -e NAME without a value passes the variable only when it is set here: the
# fake's test knobs (docker/fake/sca) reach the container, nothing else.
run() {
  docker run --rm --ulimit stack=33554432 \
    --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
    -e SCA_FAKE_LEVELS -e SCA_FAKE_READ_ERROR \
    -v "$PWD:/src" -w /src "$IMAGE" "$@"
}

mkdir -p "$OUT" || fail "cannot create $OUT"

v=$(run --version) || fail '--version exited non-zero'
printf '%s\n' "$v"
case "$MODE" in
  fake) printf '%s' "$v" | grep -qi fake || fail '--version of a fake image must contain "fake"' ;;
  real) printf '%s' "$v" | grep -qi fake && fail 'real image reports a fake version' ;;
  *) fail "mode must be fake or real, got $MODE" ;;
esac

run --path examples/ShowcaseDemo --base-dir /src --full --profile default \
  --min-severity hint --quiet --report-sarif "$OUT/smoke.sarif"
rc=$?
case "$rc" in
  0|1|2|3|4) ;;
  *) fail "scan exited $rc" ;;
esac
[ "$MODE" = fake ] && [ "$rc" -ne 3 ] && fail "fake scan must exit 3, got $rc"
[ -s "$OUT/smoke.sarif" ] || fail 'SARIF missing or empty'

python3 - "$OUT/smoke.sarif" "$MODE" <<'PY' || fail 'SARIF check failed'
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8-sig'))
assert d.get('version') == '2.1.0', d.get('version')
name = d['runs'][0]['tool']['driver']['name']
assert name.startswith('StaticCodeAnalyser'), name
if sys.argv[2] == 'fake':
    assert 'FAKE' in name, name
else:
    assert 'FAKE' not in name, name
print('SARIF ok:', name, len(d['runs'][0].get('results', [])), 'results')
PY

run --path examples/ShowcaseDemo --quiet --fail-on none >/dev/null
rc=$?; [ "$rc" -eq 0 ] || fail "--fail-on none must exit 0, got $rc"

run --path does/not/exist --quiet >/dev/null 2>&1
rc=$?; [ "$rc" -eq 99 ] || fail "missing path must exit 99, got $rc"

run --no-such-switch >/dev/null 2>&1
rc=$?; [ "$rc" -eq 99 ] || fail "unknown switch must exit 99, got $rc"

# The other graded exit codes, only reachable through the fake's knobs
# (docker/fake/sca): knob <expected rc> <SCA_FAKE_LEVELS> <SCA_FAKE_READ_ERROR> [switches]
knob() {
  want=$1; lv=$2; re=$3; shift 3
  ( export SCA_FAKE_LEVELS="$lv" SCA_FAKE_READ_ERROR="$re"
    run --path examples/ShowcaseDemo --quiet "$@" >/dev/null 2>&1 )
  rc=$?
  [ "$rc" -eq "$want" ] || fail "SCA_FAKE_LEVELS=$lv SCA_FAKE_READ_ERROR=$re $*: want exit $want, got $rc"
}
if [ "$MODE" = fake ]; then
  knob 0 none 0
  knob 1 note 0
  knob 2 warning,note 0
  knob 4 none 1
  knob 4 note 1 --fail-on warning
  knob 0 none 1 --fail-on none
fi

echo 'SMOKE OK'
