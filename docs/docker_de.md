# StaticCodeAnalyser in Docker - Anleitung für Entwicklerteams

Diese Anleitung führt ein Team vom Download am Release bis zum Prüftor für
Merge-Requests in der eigenen Git-Pipeline. Das Image enthält den Linux-Bau
der Kommandozeile `SCA.CLI`; er prüft die Delphi-Quellen eines Repositorys
und berichtet als SARIF, HTML, CSV, JSON oder im Sonar-Format. Er findet
dieselben Funde wie `SCA.CLI.exe` unter Windows.

English version: [docker.md](docker.md)

## Was du bekommst

| | |
|---|---|
| Release-Datei | `static-code-analyser-0.9.19.2-docker.tar.gz` (etwa 14 MB) und `.sha256` |
| Docker Hub | `docker.io/ngerlach/static-code-analyser:0.9.19.2` und `:latest` |
| Image-Tags | `static-code-analyser:0.9.19.2` und `static-code-analyser:latest` (im tar.gz) |
| Größe | etwa 40 MB entpackt, Basis `gcr.io/distroless/cc-debian12:debug-nonroot` (glibc und eine Busybox-Shell, kein Paketmanager) |
| Inhalt | `/opt/sca/sca` (die Kommandozeile, zugleich Entrypoint), Regelkatalog in `/opt/sca/rules/`, uid 10001 (kein root), `WORKDIR /src` |
| Plattform | `linux/amd64`; läuft unter Linux und über Docker Desktop unter Windows und macOS |

Das Image liegt auf Docker Hub:

```sh
docker pull ngerlach/static-code-analyser:0.9.19.2
docker run --rm ngerlach/static-code-analyser:0.9.19.2 --version
```

Runner mit Zugang zu Docker Hub nehmen es direkt; Schritt 1 und 2 entfallen.
Jedes Release enthält das Image zusätzlich als tar.gz, für Runner ohne
Internetzugang oder für Teams, die ihre Werkzeuge in der eigenen Registry
halten: einmal laden und dorthin schieben (Schritt 1 und 2).

## Schritt 1 - herunterladen, prüfen, laden

```sh
VERSION=0.9.19.2
BASE=https://github.com/nrodear/StaticCodeAnalyser/releases/download/v$VERSION
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz"
curl -LO "$BASE/static-code-analyser-$VERSION-docker.tar.gz.sha256"
sha256sum -c "static-code-analyser-$VERSION-docker.tar.gz.sha256"
docker load < "static-code-analyser-$VERSION-docker.tar.gz"
docker run --rm static-code-analyser:$VERSION --version
```

`sha256sum -c` muss `OK` melden; `--version` gibt
`StaticCodeAnalyser v0.9.19.2` aus. Mit der GitHub-CLI geht der Download so:
`gh release download v$VERSION -R nrodear/StaticCodeAnalyser -p 'static-code-analyser-*'`.

Windows (PowerShell), den Hash mit dem Inhalt der `.sha256`-Datei
vergleichen:

```powershell
Get-FileHash .\static-code-analyser-0.9.19.2-docker.tar.gz -Algorithm SHA256
docker load -i .\static-code-analyser-0.9.19.2-docker.tar.gz
```

## Schritt 2 - das Image in die Team-Registry stellen (optional)

CI-Runner holen Images aus einer Registry. Das geladene Image einmal in die
Registry schieben, die eure Runner erreichen (GitLab Container Registry,
GitHub Packages, Harbor, Nexus, Azure Container Registry, ...):

```sh
REG=registry.example.com/tools        # eure Registry und euer Namensraum
docker tag static-code-analyser:$VERSION $REG/static-code-analyser:$VERSION
docker push $REG/static-code-analyser:$VERSION
```

In Pipelines das Image über den **Versions-Tag** ansprechen, nicht über
`latest`: Ein Update des Analysers ist dann eine sichtbare Zeile im
Repository, und alte Pipeline-Läufe bleiben nachvollziehbar.

## Schritt 3 - erster Lauf auf dem eigenen Rechner

Im Wurzelordner eines Delphi-Repositorys (Linux, macOS, WSL):

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
echo "Exit-Code $?"
```

Windows mit Docker Desktop (PowerShell; `--user` ist dort nicht nötig):

```powershell
docker run --rm --ulimit stack=33554432 -v "${PWD}:/src" `
  static-code-analyser:0.9.19.2 `
  --path /src --base-dir /src --full --profile default `
  --report-sarif /src/sca.sarif --report-html /src/sca.html --quiet
```

`sca.html` im Browser öffnen, oder `sca.sarif` in einem Editor mit
SARIF-Ansicht. Was die Optionen bewirken:

- `--ulimit stack=33554432`: Die Kommandozeile braucht 32 MB Stack. Mit dem
  Linux-Standard von 8 MB können bei tief verschachtelten Quellen Funde
  fehlen; die Kommandozeile warnt dann auf stderr.
- `--user` und `XDG_CONFIG_HOME`: Die Berichte gehören deinem Benutzer, und
  die Kommandozeile kann ihre `analyser.ini` in einem beschreibbaren Ordner
  anlegen.
- `--base-dir /src`: Pfade in den Berichten sind relativ zum Repository.
  Überall denselben Wert nehmen - die Baseline hängt davon ab.
- `--profile`: `default` (alle Regeln außer reinen Konventionen), `strict`
  (alles), `security`, `bugs-only`, `code-quality`, `style`, ...

## Exit-Codes

| Code | Bedeutung |
|---|---|
| 0 | sauber |
| 1 | nur Hinweise |
| 2 | Warnungen vorhanden |
| 3 | Fehler vorhanden |
| 4 | Lesefehler (eine Datei war nicht lesbar oder nicht parsebar), keine höhere Stufe |
| 99 | Werkzeugfehler (falsche Option, fehlender Pfad, unbekanntes Profil, ...) |

`--fail-on error|warning|hint|none|graded` legt fest, ab welcher Stufe der
Job scheitert. Ein Lauf mit Lesefehlern meldet nie Erfolg (statt 0 kommt
4), außer mit `--fail-on none`. Werkzeugfehler (99) scheitern immer.

## Schritt 4 - Einführung in vier Phasen

Den Analyser schrittweise einführen. Ein Prüftor, das am ersten Tag wegen
Hunderter alter Funde rot wird, wird wieder abgeschaltet.

| Phase | Ziel | Was tun | Fertig, wenn |
|---|---|---|---|
| 1 Pilot | Funde sehen, nichts blockieren | ein Repository; Pipeline-Job mit `--fail-on none`, SARIF/HTML als Job-Artefakte | das Team den Bericht gelesen und ein Profil gewählt hat |
| 2 Baseline | alte Funde einfrieren | Baseline schreiben, in `.sca/` einchecken | der Job nur noch neue Funde meldet |
| 3 Prüftor | keine neuen Probleme | `--baseline` plus `--fail-on warning`; Job als Pflicht-Prüfung für Merge-Requests | Merge-Requests mit neuen Warnungen oder Fehlern nicht mehr mergebar sind |
| 4 Abbauen | weniger alte Funde | alte Funde in der normalen Arbeit beheben, Baseline in einem eigenen Commit neu schreiben; weitere Repositorys anbinden | die Baseline von Release zu Release kleiner wird |

### Phase 2 im Detail: die Baseline

Die Baseline **mit demselben Image und denselben Optionen** schreiben, die
die Pipeline benutzt, und einchecken:

```sh
docker run --rm --ulimit stack=33554432 \
  --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config \
  -v "$PWD:/src" static-code-analyser:0.9.19.2 \
  --path /src --base-dir /src --full --profile default \
  --baseline-path-fingerprint y \
  --write-baseline /src/.sca/sca.baseline.json --fail-on none --quiet
git add .sca/sca.baseline.json
git commit -m "SCA-Baseline"
```

Die Pipeline prüft danach mit
`--baseline /src/.sca/sca.baseline.json --baseline-path-fingerprint y`:
Nur Funde, die nicht in der Datei stehen, bleiben im Bericht und im
Exit-Code. `--baseline-path-fingerprint y` nimmt den relativen Pfad in den
Fingerabdruck; so unterdrückt ein akzeptierter Fund nicht dieselbe
Unit-Bezeichnung in allen anderen Ordnern. Beim Schreiben und beim Prüfen
gleich setzen - oder bei beiden weglassen.

### Team-Einstellungen im Repository

Alles, was ein Team festlegt, gehört ins Repository, neben den Code:

| Datei | Zweck |
|---|---|
| `.sca/sca.baseline.json` | akzeptierte alte Funde (Phase 2) |
| `.sca/profiles.json` | eigene Profile des Teams; `--profile <name>` findet sie unter `<path>/.sca/` (Format: [profiles_de.md](profiles_de.md)) |
| Pipeline-Datei | Image-Version, Profil, `--fail-on`-Regel |

## Schritt 5 - Einbindung in die Pipeline

### GitLab CI

`docker/gitlab-ci-sca.yml` ist eine Job-Vorlage (`.sca`). In das eigene
Repository kopieren (oder per `include` von einem Release-Tag holen) und das
Image aus Schritt 2 eintragen:

```yaml
include:
  - local: ci/gitlab-ci-sca.yml       # Kopie von docker/gitlab-ci-sca.yml

sca:
  extends: .sca
  variables:
    SCA_IMAGE: docker.io/ngerlach/static-code-analyser:0.9.19.2   # oder eure Registry aus Schritt 2
    SCA_PROFILE: default
    SCA_FAIL_ON: warning
  script:
    - /opt/sca/sca --path "$CI_PROJECT_DIR/$SCA_PATH" --base-dir "$CI_PROJECT_DIR" --full
      --profile "$SCA_PROFILE" --min-severity "$SCA_MIN_SEVERITY" --fail-on "$SCA_FAIL_ON"
      --baseline "$CI_PROJECT_DIR/.sca/sca.baseline.json" --baseline-path-fingerprint y
      --report-sarif "$CI_PROJECT_DIR/$SCA_SARIF"
```

GitLab kann das Stack-Limit nicht je Job setzen. Einmal in der
`config.toml` des Runners eintragen:

```toml
[runners.docker]
  [runners.docker.ulimit]
    "stack" = "33554432:33554432"
```

Das Image läuft als uid 10001; der Build-Ordner muss für diese uid
beschreibbar sein (beim Runner-Standard ist er das).

### GitHub Actions

Das Repository bringt eine Composite-Action mit. Ihr Standard-Image ist
`docker.io/ngerlach/static-code-analyser:latest`; den Versions-Tag festlegen
oder `image` auf die eigene Registry aus Schritt 2 zeigen lassen:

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

Ohne Docker Hub und Registry das Image im Job vor dem Action-Schritt aus dem Release laden
und `image: static-code-analyser:0.9.19.2` übergeben:

```yaml
      - run: |
          gh release download v0.9.19.2 -R nrodear/StaticCodeAnalyser -p 'static-code-analyser-*'
          sha256sum -c static-code-analyser-0.9.19.2-docker.tar.gz.sha256
          docker load < static-code-analyser-0.9.19.2-docker.tar.gz
        env: { GH_TOKEN: "${{ github.token }}" }
```

Die Action reicht `--baseline` weiter, aber nicht
`--baseline-path-fingerprint`; Baselines für sie ohne diesen Schalter
schreiben.

### Andere CI-Systeme (Jenkins, Azure DevOps, Bitbucket, TeamCity)

Jeder Job, der Docker starten kann, nimmt den Befehl aus Schritt 3: den
Checkout als `/src` einhängen, `--base-dir /src` beibehalten, die
Berichtsdateien archivieren und den Exit-Code entscheiden lassen.

## Update auf ein neues Release

1. Mit Docker Hub: nichts zu tun, der neue Versions-Tag liegt dort. Mit
   eigener Registry: das neue tar.gz herunterladen, prüfen und laden
   (Schritt 1), mit seinem Versions-Tag in die Registry schieben (Schritt 2).
2. Die Image-Version in der Pipeline in einem eigenen Merge-Request ändern.
3. Zeigt dieser Merge-Request neue Funde, stammen sie aus neuen oder
   schärferen Regeln: beheben, oder die Baseline im selben Merge-Request neu
   schreiben und das in der Beschreibung sagen.

## Fehlersuche

| Symptom | Ursache und Abhilfe |
|---|---|
| `WARNING: stack reserve is 8 MB` auf stderr | `--ulimit stack=33554432` fehlt (GitLab: `config.toml` des Runners) |
| Exit 4, `FileReadError` | eine Datei war nicht lesbar oder nicht parsebar; der Bericht nennt sie. Kodierung prüfen und ob es überhaupt eine Pascal-Unit ist |
| Exit 99 | falsche Option oder unbekanntes Profil; die Meldung auf stderr sagt, welche |
| `permission denied` beim Bericht | der Container-Benutzer darf nicht nach `/src` schreiben: `--user "$(id -u):$(id -g)"` mitgeben |
| Baseline greift in der CI nicht | mit anderen Optionen geschrieben: gleiche Image-Version, `--base-dir /src`, gleiches `--baseline-path-fingerprint` |
| `.dproj`/`.dpk`/`.dpr` wird nicht gefunden | Linux unterscheidet Groß- und Kleinschreibung; Projektdateien brauchen kleingeschriebene Endungen |
| `--branch`/`--diff` enden mit Exit 99 | im Image ist noch kein `git`; `--full` nehmen (mit Baseline zählen ohnehin nur neue Funde) |

## Das Image selbst bauen

Für Maintainer und für Teams, die aus den Quellen bauen wollen: `SCA.CLI`
für Linux64 bauen (RAD Studio Enterprise oder Architect mit Linux-SDK),
dann auf einem Linux-Rechner mit Docker im Wurzelordner des Repositorys:

```sh
sh tools/linux/docker-release-image.sh pfad/zu/SCA.CLI 0.9.19.2
```

Das Skript weist ein Binary ab, dessen `--version` nicht die angegebene
Version meldet, baut das Image aus `docker/Dockerfile` in einem sauberen
Kontext, prüft es mit `docker/smoke-test.sh` und schreibt das tar.gz samt
`.sha256` nach `release-artifacts/`. Mehr zum Image und zur
Paritätsprüfung Linux = Windows: [docker/README.md](../docker/README.md).
