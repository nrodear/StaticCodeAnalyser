# StaticCodeAnalyser in a container

Stages 2-4 of the Docker concept: the command line in a Linux container,
called from CI pipelines.

> **For teams:** the image is on Docker Hub as
> `docker.io/ngerlach/static-code-analyser:<version>` (and `:latest`), and it
> is attached to every GitHub release as
> `static-code-analyser-<version>-docker.tar.gz` (load it with `docker load`).
> How to verify it, put it into your registry and roll it out in your
> pipelines: [docs/docker.md](../docs/docker.md) ([deutsch](../docs/docker_de.md)).
>
> The overview text of the Docker Hub page is [DOCKERHUB.md](DOCKERHUB.md);
> paste it there by hand after each release and update the version tags in it.

The image contains the Delphi Linux64 build of `SCA.CLI`; that binary is
not tracked in the repository.

## Build

From the repository root, with the Linux64 build of SCA.CLI at
`docker/bin/sca`:

```sh
docker build -f docker/Dockerfile -t sca .
sh docker/smoke-test.sh sca
```

The image contains `/opt/sca/sca`, the rule catalogue in `/opt/sca/rules/`,
runs as uid 10001 without root rights, `WORKDIR /src`.

## Base image

The Linux64 build of `SCA.CLI` is a dynamically linked ELF (about 16 MB). At
runtime it needs only glibc 2.34 or newer (`libc`, `libm`, the loader),
`libgcc_s` and the glibc **gconv modules** (character set conversion). Without
the gconv modules the CLI crashes on start (exit 139) - that is why
`busybox:glibc` does not work. A full distribution is not needed.

Measured on 2026-12-15 with `jvcl/run` (66812 findings, 1595 source files that
are not UTF-8), `--full --profile strict --min-severity hint`:

| Base | Image | Shell | Findings vs. `ubuntu:24.04` |
|---|---|---|---|
| `gcr.io/distroless/cc-debian12:debug-nonroot` (**recommended, used**) | 41 MB | busybox `sh` | identical |
| `gcr.io/distroless/cc-debian12:nonroot` | 40 MB | none | identical |
| `scratch` + libraries from `debian:12-slim` | 28 MB | none | identical |
| `ubuntu:24.04` (until 0.9.19.1 development) | 94 MB | bash, apt | reference |
| `busybox:glibc` | - | - | crashes (no gconv) |

**Why distroless debug:**

- **GitLab needs a shell.** The GitLab docker executor always runs `script:`
  through `sh`; with an image without a shell the job fails with
  `exec: "sh": executable file not found`. The debug variant brings a busybox
  shell under `/busybox` and nothing else - so the template
  `docker/gitlab-ci-sca.yml` works.
- **Security updates without our own library list.** Google rebuilds the
  distroless images when Debian ships glibc fixes; a rebuild of our image
  picks them up. With `scratch` we would copy glibc ourselves and have to
  track its updates.
- **Small enough.** 41 MB instead of 94 MB, the release archive shrinks from
  33 MB to 14 MB. `scratch` saves another 13 MB, which does not outweigh the
  two points above.

**`scratch` + libraries also works** - for teams that only use `docker run`
or the GitHub Action (no GitLab) and want the smallest image. The library
paths are the ones of Debian 12; the gconv modules are mandatory:

```dockerfile
FROM debian:12-slim AS libs
RUN mkdir -p /out/tmp && chmod 1777 /out/tmp

FROM scratch
COPY --from=libs /lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 /lib/x86_64-linux-gnu/
COPY --from=libs /lib64/ld-linux-x86-64.so.2 /lib64/
COPY --from=libs /lib/x86_64-linux-gnu/libc.so.6 /lib/x86_64-linux-gnu/
COPY --from=libs /lib/x86_64-linux-gnu/libm.so.6 /lib/x86_64-linux-gnu/
COPY --from=libs /lib/x86_64-linux-gnu/libgcc_s.so.1 /lib/x86_64-linux-gnu/
COPY --from=libs /usr/lib/x86_64-linux-gnu/gconv /usr/lib/x86_64-linux-gnu/gconv
COPY --from=libs /out/tmp /tmp
COPY --chmod=0755 docker/bin/sca /opt/sca/sca
COPY rules/*.json /opt/sca/rules/
ENV XDG_CONFIG_HOME=/tmp/.config
USER 10001:10001
WORKDIR /src
ENTRYPOINT ["/opt/sca/sca"]
```

Check such an image with `sh docker/smoke-test.sh <image>` and compare its
findings with the release image (`tools/sarif_parity.py`) before you use it.

## Run

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" sca \
  --path /src --base-dir /src --full --profile strict \
  --min-severity hint --report-sarif /src/sca.sarif
```

- `--ulimit stack=33554432`: the CLI needs a 32 MB stack; with the Linux
  default of 8 MB deep sources can lose findings silently.
- `--user` + `XDG_CONFIG_HOME`: reports are written into the mounted
  workspace with your user id; the CLI creates `analyser.ini` in the config
  directory, which must be writable.
- `--base-dir /src`: file paths in the reports are relative to the repo.
- The container's exit code is the CLI's (0 clean, 1 hints, 2 warnings,
  3 errors, 4 read errors, 99 tool error); `--fail-on` lowers it.

## GitHub Actions

```yaml
jobs:
  sca:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: nrodear/StaticCodeAnalyser/.github/actions/sca@main
        with:
          profile: strict
          fail-on: warning
          sarif: sca.sarif
```

Inputs: `image`, `path`, `profile`, `min-severity`, `fail-on`, `baseline`,
`sarif`; output `exit-code`.

## GitLab CI

See `docker/gitlab-ci-sca.yml` (`extends: .sca`).

## Workflows in this repository

| Workflow | When | What |
|---|---|---|
| `docker.yml` | push / pull request on main | docker-free checks: `tools/sarif_parity.py --selftest`, shell syntax of the Docker scripts - the CI cannot build the Linux64 binary |
| `docker-publish.yml` | published release, or manually | jobs `windows` (Win64 ZIP of the release, scan of `examples/ShowcaseDemo` with `SCA.CLI.exe`), `linux` (asset `SCA.CLI-linux-x64`, image, version = tag, smoke test, same scan in the container), `parity` (`tools/sarif_parity.py`: same findings, else red), `publish` (only after parity: `docker.io/ngerlach/static-code-analyser:<version>` and `:latest` on Docker Hub) |

## Building a release image

1. Build `SCA.CLI` for Linux64 (RAD Studio Enterprise/Architect, PAServer +
   Linux SDK).
2. Locally: copy the ELF to `docker/bin/sca`, build, run
   `sh docker/smoke-test.sh sca`.
3. For a release: `sh tools/linux/docker-release-image.sh <ELF> <version>`
   builds the image, checks it and writes
   `release-artifacts/static-code-analyser-<version>-docker.tar.gz` plus
   `.sha256` - attach both to the GitHub release. Then push the image to
   Docker Hub as `docker.io/ngerlach/static-code-analyser:<version>` and
   `:latest` (by hand with `docker push`, or attach the ELF as asset
   `SCA.CLI-linux-x64` and let `docker-publish.yml` build and publish it;
   it needs the secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`).

## Parity gate and versioning (stage 5)

- **Linux = Windows.** Before a release image is pushed, `docker-publish.yml` scans the fixed folder `examples/ShowcaseDemo` twice - with `SCA.CLI.exe` from the Win64 ZIP of the same release, and with the Linux image - using `--full --profile strict --min-severity hint`. `tools/sarif_parity.py` compares the findings as a multiset: rule, severity, message, location (path separators, `file:///` prefix and base directory normalised) and fingerprints. Tool version, invocations and timestamps are ignored. Any difference fails the release; nothing is pushed.
- **Version = tag.** Both binaries must report `v<version>` of the release tag; the image is tagged `<version>` (tag without `v`) and `latest`.
- **Locally:** `python tools/sarif_parity.py a.sarif b.sarif [--base-dir-a DIR] [--base-dir-b DIR]`, exit 0 equal, 1 different, 2 usage; `--selftest` runs the embedded cases.
