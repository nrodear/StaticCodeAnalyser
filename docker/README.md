# StaticCodeAnalyser in a container

Stages 2-4 of the Docker concept: the command line in a Linux container,
called from CI pipelines.

> **For teams:** the release image is attached to every GitHub release as
> `static-code-analyser-<version>-docker.tar.gz` (load it with `docker load`).
> How to verify it, put it into your registry and roll it out in your
> pipelines: [docs/docker.md](../docs/docker.md) ([deutsch](../docs/docker_de.md)).

Without the Linux64 build the image is built with a **FAKE** CLI
(`docker/fake/sca`). It does not analyse anything: it accepts the same
switches and returns the same exit codes as the real CLI, but reports three
fixed dummy findings. `--version` prints `StaticCodeAnalyser v0.0.0-fake`,
the SARIF driver is called `StaticCodeAnalyser (FAKE)`. Fake images are
never published. For tests, `SCA_FAKE_LEVELS=error,warning,note` (any
subset, or `none`) and `SCA_FAKE_READ_ERROR=1` make it return the other exit
codes 0, 1, 2 and 4; `docker/smoke-test.sh` checks them (documented in the
header of `docker/fake/sca`).

## Build

From the repository root:

```sh
# fake (default)
docker build -f docker/Dockerfile -t sca:fake .

# real: put the Linux64 build of SCA.CLI at docker/bin/sca first
docker build -f docker/Dockerfile --build-arg SCA_BIN=docker/bin/sca -t sca .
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
| `docker.yml` | push / pull request on main | builds the FAKE image, runs `docker/smoke-test.sh`, runs the action against it - never pushes |
| `docker.yml` (cont.) | same | `tools/sarif_parity.py --selftest`, and the comparator against the fake CLI run natively and in the container (must refuse a fake run, and match with `--allow-fake`) |
| `docker-publish.yml` | published release, or manually | jobs `windows` (Win64 ZIP of the release, scan of `examples/ShowcaseDemo` with `SCA.CLI.exe`), `linux` (asset `SCA.CLI-linux-x64`, image, version = tag and never fake, smoke test, same scan in the container), `parity` (`tools/sarif_parity.py`: same findings, else red), `publish` (only after parity: `ghcr.io/<owner>/static-code-analyser:<version>` and `:latest`) |

## Replacing the fake with the real CLI

1. Build `SCA.CLI` for Linux64 (RAD Studio Enterprise/Architect, PAServer +
   Linux SDK).
2. Locally: copy the ELF to `docker/bin/sca`, build with
   `--build-arg SCA_BIN=docker/bin/sca`, run `sh docker/smoke-test.sh sca real`.
3. For a release: `sh tools/linux/docker-release-image.sh <ELF> <version>`
   builds the image, checks it and writes
   `release-artifacts/static-code-analyser-<version>-docker.tar.gz` plus
   `.sha256` - attach both to the GitHub release. Later, with a registry:
   attach the ELF as asset `SCA.CLI-linux-x64`, `docker-publish.yml` builds
   and publishes the image.

## Parity gate and versioning (stage 5)

- **Linux = Windows.** Before a release image is pushed, `docker-publish.yml` scans the fixed folder `examples/ShowcaseDemo` twice - with `SCA.CLI.exe` from the Win64 ZIP of the same release, and with the Linux image - using `--full --profile strict --min-severity hint`. `tools/sarif_parity.py` compares the findings as a multiset: rule, severity, message, location (path separators, `file:///` prefix and base directory normalised) and fingerprints. Tool version, invocations and timestamps are ignored. Any difference fails the release; nothing is pushed.
- **Never the fake.** The gate refuses a SARIF whose driver name or version contains `fake` (exit 3); only the repository's own test passes `--allow-fake`.
- **Version = tag.** Both binaries must report `v<version>` of the release tag; the image is tagged `<version>` (tag without `v`) and `latest`.
- **Locally:** `python tools/sarif_parity.py a.sarif b.sarif [--base-dir-a DIR] [--base-dir-b DIR]`, exit 0 equal, 1 different, 2 usage, 3 fake refused; `--selftest` runs the embedded cases.
