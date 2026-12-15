# StaticCodeAnalyser in a container

Stages 2-4 of the Docker concept: the command line in a Linux container,
called from CI pipelines.

> **For teams:** the release image is attached to every GitHub release as
> `static-code-analyser-<version>-docker.tar.gz` (load it with `docker load`).
> How to verify it, put it into your registry and roll it out in your
> pipelines: [docs/docker.md](../docs/docker.md) ([deutsch](../docs/docker_de.md)).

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
a user `sca` without root rights and `WORKDIR /src`.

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
| `docker-publish.yml` | published release, or manually | jobs `windows` (Win64 ZIP of the release, scan of `examples/ShowcaseDemo` with `SCA.CLI.exe`), `linux` (asset `SCA.CLI-linux-x64`, image, version = tag, smoke test, same scan in the container), `parity` (`tools/sarif_parity.py`: same findings, else red), `publish` (only after parity: `ghcr.io/<owner>/static-code-analyser:<version>` and `:latest`) |

## Building a release image

1. Build `SCA.CLI` for Linux64 (RAD Studio Enterprise/Architect, PAServer +
   Linux SDK).
2. Locally: copy the ELF to `docker/bin/sca`, build, run
   `sh docker/smoke-test.sh sca`.
3. For a release: `sh tools/linux/docker-release-image.sh <ELF> <version>`
   builds the image, checks it and writes
   `release-artifacts/static-code-analyser-<version>-docker.tar.gz` plus
   `.sha256` - attach both to the GitHub release. Later, with a registry:
   attach the ELF as asset `SCA.CLI-linux-x64`, `docker-publish.yml` builds
   and publishes the image.

## Parity gate and versioning (stage 5)

- **Linux = Windows.** Before a release image is pushed, `docker-publish.yml` scans the fixed folder `examples/ShowcaseDemo` twice - with `SCA.CLI.exe` from the Win64 ZIP of the same release, and with the Linux image - using `--full --profile strict --min-severity hint`. `tools/sarif_parity.py` compares the findings as a multiset: rule, severity, message, location (path separators, `file:///` prefix and base directory normalised) and fingerprints. Tool version, invocations and timestamps are ignored. Any difference fails the release; nothing is pushed.
- **Version = tag.** Both binaries must report `v<version>` of the release tag; the image is tagged `<version>` (tag without `v`) and `latest`.
- **Locally:** `python tools/sarif_parity.py a.sarif b.sarif [--base-dir-a DIR] [--base-dir-b DIR]`, exit 0 equal, 1 different, 2 usage; `--selftest` runs the embedded cases.
