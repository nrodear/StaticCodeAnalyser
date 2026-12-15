#!/bin/sh
# Builds the release image of the StaticCodeAnalyser command line and saves
# it as a tar.gz for the GitHub release (docker load on the team side).
#
#   sh tools/linux/docker-release-image.sh <SCA.CLI-ELF> <version> [outdir]
#   sh tools/linux/docker-release-image.sh ~/sca.linux/SCA.CLI 0.9.19.2
#
# Run from the repository root on a Linux host with Docker. Needs
# docker/Dockerfile, docker/smoke-test.sh, rules/*.json and
# examples/ShowcaseDemo (the smoke test scans it).
#
# Result in <outdir> (default release-artifacts):
#   static-code-analyser-<version>-docker.tar.gz         image, two tags:
#       static-code-analyser:<version> and static-code-analyser:latest
#   static-code-analyser-<version>-docker.tar.gz.sha256  sha256sum format
#   smoke/                                               smoke test output
#
# Stops with a message on the first failed check; nothing is written to a
# registry.

set -u

ELF=${1:?usage: docker-release-image.sh <SCA.CLI-ELF> <version> [outdir]}
VERSION=${2:?usage: docker-release-image.sh <SCA.CLI-ELF> <version> [outdir]}
OUT=${3:-release-artifacts}
NAME=static-code-analyser
IMG="$NAME:$VERSION"
TGZ="$NAME-$VERSION-docker.tar.gz"

fail() { printf 'RELEASE-IMAGE FAIL: %s\n' "$1" >&2; exit 1; }
step() { printf '== %s\n' "$1"; }

# --- preconditions ----------------------------------------------------------
step "checks"
case "$VERSION" in
  *[!0-9.]*|.*|*.|*..*) fail "version must look like 0.9.19.2, got $VERSION" ;;
esac
# smoke-test.sh mounts the current directory as /src and writes its SARIF
# below it - an absolute outdir does not exist inside the container.
case "$OUT" in
  /*|*..*) fail "outdir must be a relative path below the repository root, got $OUT" ;;
esac
[ -f docker/Dockerfile ] && [ -f docker/smoke-test.sh ] && [ -d examples/ShowcaseDemo ] \
  || fail "run from the repository root (docker/, rules/, examples/ShowcaseDemo needed)"
ls rules/*.json > /dev/null 2>&1 || fail "rules/*.json missing"
[ -f "$ELF" ] || fail "ELF not found: $ELF"
magic=$(head -c 4 "$ELF" | od -An -c | tr -d ' ')
[ "$magic" = '177ELF' ] || fail "$ELF is not an ELF file (Windows build copied by mistake?)"
command -v docker > /dev/null || fail "docker not installed"
docker info > /dev/null 2>&1 || fail "docker daemon not reachable (user in group docker?)"

# The binary must carry the release version - a stale build would ship an
# image whose --version and SARIF driver.version lie.
chmod +x "$ELF" 2> /dev/null
v=$("$ELF" --version 2>&1) || fail "$ELF --version exited non-zero"
printf '%s\n' "$v" | head -n 1
printf '%s' "$v" | grep -q "v$VERSION" || fail "ELF reports '$(printf '%s' "$v" | head -n 1)', expected v$VERSION"
printf '%s' "$v" | grep -qi fake && fail "ELF is the fake CLI"

# --- build in a clean context (only Dockerfile, rules, binary) --------------
step "build $IMG"
CTX=$(mktemp -d) || fail "mktemp"
trap 'rm -rf "$CTX"' EXIT
mkdir -p "$CTX/docker/bin" "$CTX/rules"
cp docker/Dockerfile "$CTX/docker/Dockerfile"
cp rules/*.json "$CTX/rules/"
cp "$ELF" "$CTX/docker/bin/sca"
REV=$(git rev-parse --short HEAD 2> /dev/null || echo unknown)
docker build -q -f "$CTX/docker/Dockerfile" --build-arg SCA_BIN=docker/bin/sca \
  --label "org.opencontainers.image.title=StaticCodeAnalyser CLI" \
  --label "org.opencontainers.image.version=$VERSION" \
  --label "org.opencontainers.image.revision=$REV" \
  -t "$IMG" -t "$NAME:latest" "$CTX" || fail "docker build"

# --- check the image --------------------------------------------------------
step "smoke test"
cv=$(docker run --rm "$IMG" --version 2>&1) || fail "container --version exited non-zero"
printf '%s' "$cv" | grep -q "v$VERSION" || fail "container reports '$cv', expected v$VERSION"
mkdir -p "$OUT" || fail "cannot create $OUT"
SMOKE_OUT="$OUT/smoke" sh docker/smoke-test.sh "$IMG" real || fail "docker/smoke-test.sh"

# --- save --------------------------------------------------------------------
step "save $OUT/$TGZ"
docker save "$IMG" "$NAME:latest" | gzip -9 > "$OUT/$TGZ" || fail "docker save"
gzip -t "$OUT/$TGZ" || fail "archive is damaged"
tar -tzf "$OUT/$TGZ" | grep -q '^manifest.json$' || fail "archive has no manifest.json"
(cd "$OUT" && sha256sum "$TGZ" > "$TGZ.sha256") || fail "sha256sum"

SIZE=$(docker image inspect "$IMG" --format '{{.Size}}')
printf '\nimage   %s (%s MB unpacked)\n' "$IMG" "$((SIZE / 1048576))"
printf 'archive %s (%s)\n' "$OUT/$TGZ" "$(du -h "$OUT/$TGZ" | cut -f1)"
printf 'sha256  %s\n' "$(cut -d' ' -f1 "$OUT/$TGZ.sha256")"
printf 'RELEASE-IMAGE OK\n'
