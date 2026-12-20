# StaticCodeAnalyser - static code analysis for Delphi in CI

The command line of [StaticCodeAnalyser](https://github.com/nrodear/StaticCodeAnalyser)
for Linux. It scans the Delphi / Object Pascal sources of a repository
(`.pas`, `.dpr`, `.dpk`, `.dfm`, project files) with more than 200 rules -
memory leaks, unsafe SQL and filters, exception handling, encoding,
dead code, conventions - and writes SARIF, HTML, CSV, JSON or Sonar
reports. Its exit code can be used as a quality gate in merge requests.

It finds the same findings as `SCA.CLI.exe` on Windows: every Linux build is
compared with the Win64 build on the same sources before release.

## Quick start

From the root of a Delphi repository (Linux, macOS, WSL):

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" ngerlach/static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
echo "exit code $?"
```

Windows with Docker Desktop (PowerShell):

```powershell
docker run --rm --ulimit stack=33554432 -v "${PWD}:/src" `
  ngerlach/static-code-analyser:0.9.19.2 `
  --path /src --base-dir /src --full --profile default `
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
```

`--ulimit stack=33554432` matters: with the Linux default of 8 MB, deeply
nested sources can lose findings (the CLI warns on stderr).
`docker run --rm ngerlach/static-code-analyser:0.9.19.2 --help` lists all
options.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | clean |
| 1 | hints only |
| 2 | warnings present |
| 3 | errors present |
| 4 | read errors (a file could not be read or parsed) |
| 99 | tool error (bad option, missing path, unknown profile, ...) |

`--fail-on error|warning|hint|none|graded` decides which tier fails the
job. With `--baseline` only new findings count, so old code does not block
the first merge request.

## In a pipeline

GitLab CI:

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

Set the stack limit once in the runner's `config.toml`
(`[runners.docker.ulimit] "stack" = "33554432:33554432"`).

GitHub Actions (composite action from the repository):

```yaml
      - uses: actions/checkout@v4
      - uses: nrodear/StaticCodeAnalyser/.github/actions/sca@v0.9.19.2
        with:
          image: ngerlach/static-code-analyser:0.9.19.2
          profile: default
          fail-on: warning
          sarif: sca.sarif
```

The full guide - baseline, rollout in four phases, team settings,
troubleshooting - is in
[docs/docker.md](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docs/docker.md)
([deutsch](https://github.com/nrodear/StaticCodeAnalyser/blob/main/docs/docker_de.md)).

## Tags

| Tag | Content |
|---|---|
| `0.9.19.2` | release v0.9.19.2 |
| `latest` | the newest release |

Pin the version tag in pipelines: an update of the analyser then is a
visible one-line change, and old pipelines stay reproducible.

## Image

| | |
|---|---|
| Base | `gcr.io/distroless/cc-debian12:debug-nonroot` (glibc and a busybox shell, no package manager) |
| Size | about 40 MB |
| Platform | `linux/amd64` |
| Entrypoint | `/opt/sca/sca` (the CLI); rule catalogue in `/opt/sca/rules/` |
| User | uid 10001, no root |
| Working dir | `/src` - mount the repository there |
| Network | none needed; the analyser only reads the mounted sources |

The same image is attached to every
[GitHub release](https://github.com/nrodear/StaticCodeAnalyser/releases) as
`static-code-analyser-<version>-docker.tar.gz` (with `.sha256`), for
runners without access to Docker Hub. The release also carries the Linux
binary on its own (`StaticCodeAnalyser-v<version>-Linux64.zip`) and the
Windows builds with the standalone app and the Delphi IDE plugin.

## License

MIT - [LICENSE](https://github.com/nrodear/StaticCodeAnalyser/blob/main/LICENSE)
