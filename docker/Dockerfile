# syntax=docker/dockerfile:1
# StaticCodeAnalyser command line in a Linux container (stage 2 of
# Konzept_DockerCLI). Build context = repository root:
#
#   docker build -f docker/Dockerfile -t sca .
#
# Put the Delphi Linux64 build of SCA.CLI at docker/bin/sca first (not
# tracked). SCA_BIN can point elsewhere inside the build context.
#
# Base: distroless/cc-debian12 - glibc, libm, libgcc_s and the glibc gconv
# modules, which is all the ELF needs (without gconv it crashes on start).
# The debug variant adds a busybox shell under /busybox: the GitLab
# template needs it, because GitLab runs 'script:' through sh.
# Measured 2026-12-15 on jvcl/run: same 66812 findings as on ubuntu:24.04,
# image 41 MB instead of 94 MB.
FROM gcr.io/distroless/cc-debian12:debug-nonroot

ARG SCA_BIN=docker/bin/sca

COPY --chmod=0755 ${SCA_BIN} /opt/sca/sca
COPY rules/*.json /opt/sca/rules/

# The CLI creates analyser.ini on first use - the config dir must be
# writable for any --user: /tmp is world-writable (sticky).
# XDG_CONFIG_HOME can still be overridden.
ENV XDG_CONFIG_HOME=/tmp/.config \
    PATH=/opt/sca:/busybox:/usr/local/bin:/usr/bin:/bin

# uid 10001 without root rights (no passwd entry needed by the CLI).
USER 10001:10001
WORKDIR /src
ENTRYPOINT ["/opt/sca/sca"]
CMD ["--help"]
