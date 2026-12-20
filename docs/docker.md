# StaticCodeAnalyser in Docker - guide for development teams

This guide takes a team from the release download to a merge-request gate
in its Git pipeline. The image contains the Linux build of the command line
`SCA.CLI`; it scans the Delphi sources of a repository and reports in SARIF,
HTML, CSV, JSON or the Sonar format. It finds the same findings as
`SCA.CLI.exe` on Windows.

German version: [docker_de.md](docker_de.md)

## What you get

| | |
|---|---|
| Release asset | `static-code-analyser-0.9.19.2-docker.tar.gz` (about 14 MB) and `.sha256` |
| Docker Hub | `docker.io/ngerlach/static-code-analyser:0.9.19.2` and `:latest` |
| Image tags | `static-code-analyser:0.9.19.2` and `static-code-analyser:latest` (in the tar.gz) |
| Size | about 40 MB unpacked, based on `gcr.io/distroless/cc-debian12:debug-nonroot` (glibc and a busybox shell, no package manager) |
| Inside | `/opt/sca/sca` (the CLI, also the entrypoint), rule catalogue in `/opt/sca/rules/`, uid 10001 (no root), `WORKDIR /src` |
| Platform | `linux/amd64`; runs on Linux, and on Windows and macOS through Docker Desktop |

The image is on Docker Hub:

```sh
docker pull ngerlach/static-code-analyser:0.9.19.2
docker run --rm ngerlach/static-code-analyser:0.9.19.2 --version
```

Runners with access to Docker Hub can use it directly; skip steps 1 and 2.
Every release also carries the image as a tar.gz file, for runners without
internet access or for teams that keep their tools in their own registry:
load it once and push it there (steps 1 and 2).

## Step 1 - download, verify, load

```sh
VERSION=0.9.19.2
BASE=https://github.com/nrodear/StaticCodeAnalyser/releases/download/v$VERSION
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz"
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz.sha256"
sha256sum -c "static-code-analyser-$VERSION-docker.tar.gz.sha256"
docker load < "static-code-analyser-$VERSION-docker.tar.gz"
docker run --rm static-code-analyser:$VERSION --version
```

`sha256sum -c` must print `OK`; `--version` prints
`StaticCodeAnalyser v0.9.19.2`. With the GitHub CLI the download is
`gh release download v$VERSION -R nrodear/StaticCodeAnalyser -p 'static-code-analyser-*'`.

Windows (PowerShell), compare the hash by eye with the `.sha256` file:

```powershell
Get-FileHash .\static-code-analyser-0.9.19.2-docker.tar.gz -Algorithm SHA256
docker load -i .\static-code-analyser-0.9.19.2-docker.tar.gz
```

## Step 2 - put the image into your team registry (optional)

CI runners pull images from a registry. Push the loaded image once into the
registry your runners can reach (GitLab Container Registry, GitHub Packages,
Harbor, Nexus, Azure Container Registry, ...):

```sh
REG=registry.example.com/tools        # your registry and namespace
docker tag static-code-analyser:$VERSION $REG/static-code-analyser:$VERSION
docker push $REG/static-code-analyser:$VERSION
```

Reference the image in pipelines by its **version tag**, not by `latest`:
an update of the analyser then is a visible one-line change in the
repository, and old pipelines stay reproducible.

## Step 3 - first scan on your machine

From the root of a Delphi repository (Linux, macOS, WSL):

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
echo "exit code $?"
```

Windows with Docker Desktop (PowerShell; `--user` is not needed there):

```powershell
docker run --rm --ulimit stack=33554432 -v "${PWD}:/src" `
  static-code-analyser:0.9.19.2 `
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

## Step 4 - roll it out in four phases

Introduce the analyser step by step. A gate that turns red on day one on
hundreds of old findings gets switched off again.

| Phase | Goal | What to do | Done when |
|---|---|---|---|
| 1 Pilot | see the findings, block nothing | one repository; pipeline job with `--fail-on none`, SARIF/HTML as job artifacts | the team has read the report and chosen a profile |
| 2 Baseline | freeze the old findings | write a baseline, commit it in `.sca/` | the job reports only new findings |
| 3 Gate | no new problems | `--baseline` plus `--fail-on warning`; make the job a required check for merge requests | merge requests with new warnings or errors cannot be merged |
| 4 Pay down | fewer old findings | fix old findings in normal work, rewrite the baseline in a separate commit; next repositories | the baseline shrinks from release to release |

### Phase 2 in detail: the baseline

Write the baseline **with the same image and the same options** the
pipeline uses, and commit it:

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" static-code-analyser:0.9.19.2 \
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

Everything a team decides belongs into the repository, next to the code:

| File | Purpose |
|---|---|
| `.sca/sca.baseline.json` | accepted old findings (phase 2) |
| `.sca/profiles.json` | the team's own profiles; `--profile <name>` finds them under `<path>/.sca/` (format: [profiles.md](profiles.md)) |
| pipeline file | image version, profile, `--fail-on` policy |

## Step 5 - pipeline integration

### GitLab CI

`docker/gitlab-ci-sca.yml` is a job template (`.sca`). Copy it into your
repository (or `include` it from a release tag) and set the image from
step 2:

```yaml
include:
  - local: ci/gitlab-ci-sca.yml       # copy of docker/gitlab-ci-sca.yml

sca:
  extends: .sca
  variables:
    SCA_IMAGE: docker.io/ngerlach/static-code-analyser:0.9.19.2   # or your registry from step 2
    SCA_PROFILE: default
    SCA_FAIL_ON: warning
  script:
    - /opt/sca/sca --path "$CI_PROJECT_DIR/$SCA_PATH" --base-dir "$CI_PROJECT_DIR" --full
      --profile "$SCA_PROFILE" --min-severity "$SCA_MIN_SEVERITY" --fail-on "$SCA_FAIL_ON"
      --baseline "$CI_PROJECT_DIR/.sca/sca.baseline.json" --baseline-path-fingerprint y
      --report-sarif "$CI_PROJECT_DIR/$SCA_SARIF"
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
`docker.io/ngerlach/static-code-analyser:latest`; pin the version tag, or
point `image` at your registry from step 2:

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

Without Docker Hub or a registry, load the image from the release in the job before the
action step and pass `image: static-code-analyser:0.9.19.2`:

```yaml
      - run: |
          gh release download v0.9.19.2 -R nrodear/StaticCodeAnalyser -p 'static-code-analyser-*'
          sha256sum -c static-code-analyser-0.9.19.2-docker.tar.gz.sha256
          docker load < static-code-analyser-0.9.19.2-docker.tar.gz
        env: { GH_TOKEN: "${{ github.token }}" }
```

The action passes `--baseline` but not `--baseline-path-fingerprint`; write
baselines for it without that switch.

### Other CI systems (Jenkins, Azure DevOps, Bitbucket, TeamCity)

Any job that can run Docker uses the command from step 3. Mount the
checkout as `/src`, keep `--base-dir /src`, archive the report files, and
let the exit code decide.

## Updating to a new release

1. With Docker Hub: nothing to do, the new version tag is there. With your
   own registry: download, verify and load the new tar.gz (step 1), push it
   with its version tag (step 2).
2. Change the image version in the pipeline in a merge request of its own.
3. If that merge request shows new findings, these come from new or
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

## Building the image yourself

For maintainers, and for teams that want to build from source: build
`SCA.CLI` for Linux64 (RAD Studio Enterprise or Architect with the Linux
SDK), then on a Linux host with Docker, from the repository root:

```sh
sh tools/linux/docker-release-image.sh path/to/SCA.CLI 0.9.19.2
```

The script refuses a binary whose `--version` is not the given version,
builds the image from `docker/Dockerfile` in a clean context, runs
`docker/smoke-test.sh` against it and writes the tar.gz and its `.sha256`
to `release-artifacts/`. More about the image and the parity
check Linux = Windows: [docker/README.md](../docker/README.md).
