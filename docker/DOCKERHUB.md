# StaticCodeAnalyser - static code analysis for Delphi in CI

The command line of [StaticCodeAnalyser](https://github.com/nrodear/StaticCodeAnalyser)
for Linux. It scans the Delphi / Object Pascal sources of a repository
(`.pas`, `.dpr`, `.dpk`, `.dfm`, project files) with more than 200 rules -
memory leaks, unsafe SQL and filters, exception handling, encoding,
dead code, conventions - and writes SARIF, HTML, CSV, JSON or Sonar
reports. Its exit code can be used as a quality gate in merge requests.

It finds the same findings as `SCA.CLI.exe` on Windows: every Linux build is
compared with the Win64 build on the same sources before release.

- Source, issues, Windows app and Delphi IDE plugin:
  [github.com/nrodear/StaticCodeAnalyser](https://github.com/nrodear/StaticCodeAnalyser)
- Releases: [github.com/nrodear/StaticCodeAnalyser/releases](https://github.com/nrodear/StaticCodeAnalyser/releases)
- Full guide: [docs/docker.md](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docs/docker.md)
  ([deutsch](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docs/docker_de.md))

## Tags

| Tag | Content |
|---|---|
| `0.9.19.2` | release v0.9.19.2 |
| `latest` | the newest release |

Reference the image in pipelines by its **version tag**, not by `latest`:
an update of the analyser then is a visible one-line change in the
repository, and old pipelines stay reproducible.

## Image

| | |
|---|---|
| Base | `gcr.io/distroless/cc-debian12:debug-nonroot` (glibc and a busybox shell, no package manager) |
| Size | about 40 MB unpacked |
| Platform | `linux/amd64`; runs on Linux, and on Windows and macOS through Docker Desktop |
| Entrypoint | `/opt/sca/sca` (the CLI); rule catalogue in `/opt/sca/rules/` |
| User | uid 10001, no root |
| Working dir | `/src` - mount the repository there |
| Network | none needed; the analyser only reads the mounted sources |

## First scan on your machine

From the root of a Delphi repository (Linux, macOS, WSL):

```sh
docker pull ngerlach/static-code-analyser:0.9.19.2
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" ngerlach/static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
echo "exit code $?"
```

Windows with Docker Desktop (PowerShell; `--user` is not needed there):

```powershell
docker run --rm --ulimit stack=33554432 -v "${PWD}:/src" `
  ngerlach/static-code-analyser:0.9.19.2 `
  --path /src --base-dir /src --full --profile default `
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
```

Open `sca.html` in a browser, or `sca.sarif` in an editor with a SARIF
viewer. What the options do:

- `--ulimit stack=33554432`: the CLI needs a 32 MB stack. With the Linux
  default of 8 MB deeply nested sources can lose findings; the CLI then
  prints a warning on stderr.
- `--user` and `XDG_CONFIG_HOME`: reports belong to your user, and the CLI
  can create its `analyser.ini` in a writable directory.
- `--base-dir /src`: paths in the reports are relative to the repository.
  Use the same value everywhere - baselines depend on it.
- `--profile`: `default` (all rules except pure conventions), `strict`
  (everything), `security`, `bugs-only`, `code-quality`, `style`, ...
- Reports: `--report-sarif`, `--report-html`, `--report-csv`,
  `--report-json`, `--sonar-export` (Sonar Generic Issue Format).

`docker run --rm ngerlach/static-code-analyser:0.9.19.2 --help` lists all
options.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | clean |
| 1 | hints only |
| 2 | warnings present |
| 3 | errors present |
| 4 | read errors (a file could not be read or parsed), no higher tier |
| 99 | tool error (bad option, missing path, unknown profile, ...) |

`--fail-on error|warning|hint|none|graded` decides which tier fails the
job. A run with read errors never reports success (it returns 4 instead of
0), unless `--fail-on none`. Tool errors (99) always fail.

## Roll it out in four phases

Introduce the analyser step by step. A gate that turns red on day one on
hundreds of old findings gets switched off again.

| Phase | Goal | What to do | Done when |
|---|---|---|---|
| 1 Pilot | see the findings, block nothing | one repository; pipeline job with `--fail-on none`, SARIF/HTML as job artifacts | the team has read the report and chosen a profile |
| 2 Baseline | freeze the old findings | write a baseline, commit it in `.sca/` | the job reports only new findings |
| 3 Gate | no new problems | `--baseline` plus `--fail-on warning`; make the job a required check for merge requests | merge requests with new warnings or errors cannot be merged |
| 4 Pay down | fewer old findings | fix old findings in normal work, rewrite the baseline in a separate commit; next repositories | the baseline shrinks from release to release |

### The baseline

Write the baseline **with the same image and the same options** the
pipeline uses, and commit it:

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" ngerlach/static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --baseline-path-fingerprint y \
  --write-baseline /src/.sca/sca.baseline.json --fail-on none --quiet
git add .sca/sca.baseline.json
git commit -m "SCA baseline"
```

The pipeline then scans with
`--baseline /src/.sca/sca.baseline.json --baseline-path-fingerprint y`:
only findings that are not in the file remain in the report and in the exit
code. `--baseline-path-fingerprint y` makes the fingerprint use the relative
path, so a unit name that exists in several folders is not suppressed
everywhere by one accepted finding. Use it for writing and for scanning, or
for neither.

### Team settings in the repository

| File | Purpose |
|---|---|
| `.sca/sca.baseline.json` | accepted old findings (phase 2) |
| `.sca/profiles.json` | the team's own profiles; `--profile <name>` finds them under `<path>/.sca/` ([format](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docs/profiles.md)) |
| pipeline file | image version, profile, `--fail-on` policy |

## Pipeline integration

### GitLab CI

The repository has a job template,
[docker/gitlab-ci-sca.yml](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docker/gitlab-ci-sca.yml)
(`.sca`). Copy it into your repository and set the image:

```yaml
include:
  - local: ci/gitlab-ci-sca.yml       # copy of docker/gitlab-ci-sca.yml

sca:
  extends: .sca
  variables:
    SCA_IMAGE: docker.io/ngerlach/static-code-analyser:0.9.19.2
    SCA_PROFILE: default
    SCA_FAIL_ON: warning
  script:
    - /opt/sca/sca --path "$CI_PROJECT_DIR/$SCA_PATH" --base-dir "$CI_PROJECT_DIR" --full
      --profile "$SCA_PROFILE" --min-severity "$SCA_MIN_SEVERITY" --fail-on "$SCA_FAIL_ON"
      --baseline "$CI_PROJECT_DIR/.sca/sca.baseline.json" --baseline-path-fingerprint y
      --report-sarif "$CI_PROJECT_DIR/$SCA_SARIF"
```

Without the template:

```yaml
sca:
  image:
    name: ngerlach/static-code-analyser:0.9.19.2
    entrypoint: [""]
  script:
    - /opt/sca/sca --path "$CI_PROJECT_DIR" --base-dir "$CI_PROJECT_DIR" --full
      --profile default --fail-on warning --report-sarif "$CI_PROJECT_DIR/sca.sarif"
  artifacts:
    when: always
    paths: [sca.sarif]
```

GitLab cannot set the stack limit per job. Set it once in the runner's
`config.toml`:

```toml
[runners.docker]
  [runners.docker.ulimit]
    "stack" = "33554432:33554432"
```

The image runs as uid 10001; the build directory must be writable for it
(the runner default is).

### GitHub Actions

The repository ships a composite action. Its default image is
`docker.io/ngerlach/static-code-analyser:latest`; pin the version tag:

```yaml
jobs:
  sca:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: nrodear/StaticCodeAnalyser/.github/actions/sca@v0.9.19.2
        with:
          image: docker.io/ngerlach/static-code-analyser:0.9.19.2
          profile: default
          fail-on: warning
          baseline: .sca/sca.baseline.json
          sarif: sca.sarif
      - uses: actions/upload-artifact@v4
        if: always()
        with: { name: sca-report, path: sca.sarif }
```

The action passes `--baseline` but not `--baseline-path-fingerprint`; write
baselines for it without that switch.

### Other CI systems (Jenkins, Azure DevOps, Bitbucket, TeamCity)

Any job that can run Docker uses the command from "First scan". Mount the
checkout as `/src`, keep `--base-dir /src`, archive the report files, and
let the exit code decide.

## Without access to Docker Hub

Every [GitHub release](https://github.com/nrodear/StaticCodeAnalyser/releases)
carries the same image as `static-code-analyser-<version>-docker.tar.gz`
with a `.sha256` file. Load it and push it into the registry your runners
can reach (GitLab Container Registry, GitHub Packages, Harbor, Nexus,
Azure Container Registry, ...):

```sh
VERSION=0.9.19.2
BASE=https://github.com/nrodear/StaticCodeAnalyser/releases/download/v$VERSION
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz"
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz.sha256"
sha256sum -c "static-code-analyser-$VERSION-docker.tar.gz.sha256"
docker load < "static-code-analyser-$VERSION-docker.tar.gz"     # tag static-code-analyser:$VERSION

REG=registry.example.com/tools        # your registry and namespace
docker tag static-code-analyser:$VERSION $REG/static-code-analyser:$VERSION
docker push $REG/static-code-analyser:$VERSION
```

The release also carries the Linux binary on its own
(`StaticCodeAnalyser-v<version>-Linux64.zip`: the same `sca` as in the
image, the rule catalogue and a README) for hosts without Docker, and the
Windows builds with the standalone app and the Delphi IDE plugin.

## Updating to a new release

1. Change the image version in the pipeline in a merge request of its own.
2. If that merge request shows new findings, these come from new or
   sharper rules: fix them, or rewrite the baseline in the same merge
   request and say so in its description.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `WARNING: stack reserve is 8 MB` on stderr | `--ulimit stack=33554432` missing (GitLab: runner `config.toml`) |
| exit 4, `FileReadError` | a file could not be read or parsed; the report names it. Check its encoding and whether it is a Pascal unit at all |
| exit 99 | wrong option or unknown profile; the message on stderr says which |
| `permission denied` on the report file | the container user cannot write to `/src`: pass `--user "$(id -u):$(id -g)"` |
| a baseline does not match in CI | written with other options: same image version, `--base-dir /src`, same `--baseline-path-fingerprint` |
| `.dproj`/`.dpk`/`.dpr` not found | Linux file names are case-sensitive; project files need lower-case extensions |
| `--branch`/`--diff` fail with exit 99 | the image has no `git` yet; use `--full` (with a baseline only new findings count anyway) |

Bugs and questions: [GitHub issues](https://github.com/nrodear/StaticCodeAnalyser/issues).

## Building the image yourself

Build `SCA.CLI` for Linux64 (RAD Studio Enterprise or Architect with the
Linux SDK), then on a Linux host with Docker, from the repository root:

```sh
sh tools/linux/docker-release-image.sh path/to/SCA.CLI 0.9.19.2
```

The script refuses a binary whose `--version` is not the given version,
builds the image from
[docker/Dockerfile](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docker/Dockerfile)
in a clean context, runs the smoke test and writes the tar.gz and its
`.sha256`. Details: [docker/README.md](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docker/README.md).

## License

MIT - [LICENSE](https://github.com/nrodear/StaticCodeAnalyser/blob/main/LICENSE)
