# syntax=docker/dockerfile:1
# StaticCodeAnalyser command line in a Linux container (stage 2 of
# Konzept_DockerCLI). Build context = repository root:
#
#   docker build -f docker/Dockerfile -t sca:fake .
#   docker build -f docker/Dockerfile --build-arg SCA_BIN=docker/bin/sca -t sca .
#
# SCA_BIN defaults to the FAKE placeholder (docker/fake/sca, no analysis).
# For a real image put the Delphi Linux64 build of SCA.CLI at docker/bin/sca.
FROM ubuntu:24.04

ARG SCA_BIN=docker/fake/sca

RUN useradd --create-home --uid 10001 --shell /usr/sbin/nologin sca \
 && mkdir -p /home/sca/.config \
 && chmod 0755 /home/sca && chmod 1777 /home/sca/.config

COPY --chmod=0755 ${SCA_BIN} /opt/sca/sca
COPY rules/*.json /opt/sca/rules/

# The CLI creates analyser.ini on first use - the config dir must be
# writable. /home/sca/.config is world-writable (sticky), so it also works
# with --user <host uid>; XDG_CONFIG_HOME can still be overridden.
ENV XDG_CONFIG_HOME=/home/sca/.config \
    PATH=/opt/sca:$PATH

USER sca
WORKDIR /src
ENTRYPOINT ["/opt/sca/sca"]
CMD ["--help"]
