<#
.SYNOPSIS
  Baut SCA.CLI fuer Linux64, kopiert die ELF auf einen Linux-Rechner, faehrt dort
  den Rauchtest und vergleicht die Funde mit der Win64-Exe. Jeder Schritt schreibt
  ein Protokoll.

.DESCRIPTION
  Voraussetzungen auf diesem PC:
    - RAD Studio Enterprise/Architect mit Linux-Compiler (bin\dcclinux64.exe) und
      importiertem Linux-64-SDK (Tools > Optionen > Bereitstellung > SDK-Manager,
      als Standard-SDK fuer Linux 64-Bit markiert).
    - OpenSSH-Client (ssh/scp) mit Schluessel-Anmeldung am Linux-Rechner
      (ssh <Target> muss ohne Passwortabfrage gehen).
    - optional: Win64-Bau von SCA.CLI und python fuer den Paritaetsvergleich.
  Auf dem Linux-Rechner: sh, tar, optional python3 (Fundzahlen).

  Protokollordner Output\linux-logs\<Zeitstempel>\ :
    summary.txt            eine Zeile je Schritt (OK/FAIL/INFO)
    00-env.txt             Rechner, git-Stand, Delphi, Linux-SDK, ssh
    10-build.log           msbuild ausfuehrlich (Verbosity detailed)
    10-build-console.txt   msbuild Konsolenausgabe
    11-build-summary.txt   nur Fehler, Warnungen, Hinweise
    20-copy.txt            Kopie auf den Linux-Rechner
    30-smoke-console.txt   Rauchtest (Ausgabe von remote-smoke.sh)
    remote\                Protokoll und SARIF-Berichte vom Linux-Rechner
    40-parity.txt          Win64 gegen Linux, je Bericht (tools\sarif_parity.py)
  Am Ende wird der ganze Ordner zusaetzlich nach
  <Target>:<RemoteDir>/logs/<Zeitstempel>/windows kopiert.

.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1
.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1 -Target nico@192.168.178.40
.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1 -SkipBuild
  (vorhandene ELF nur kopieren und testen)
#>
param(
    [string]$Target = 'ubuntu24',      # ssh-Ziel: Host-Alias oder user@host
    [string]$RemoteDir = 'sca.linux',  # Ordner im Home des Linux-Benutzers
    [string]$Config = 'Release',
    [string]$Bds = '',                 # z. B. 37.0; leer = neueste mit Linux-Compiler
    [switch]$SkipBuild,
    [switch]$SkipRemote,
    [switch]$SkipParity
)

$ErrorActionPreference = 'Continue'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
# scp bekommt nur Pfade relativ zum Repo: ein Laufwerksbuchstabe ("D:") saehe
# fuer scp wie ein Hostname aus.
Set-Location $Repo
$LogRel = "Output\linux-logs\$Stamp"
$LogDir = Join-Path $Repo $LogRel
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Fails = 0

function Write-Summary([string]$Kind, [string]$Text) {
    $line = '{0,-4} {1}' -f $Kind, $Text
    Write-Host $line
    Add-Content -Path (Join-Path $LogDir 'summary.txt') -Value $line -Encoding UTF8
}
function Add-Ok([string]$Text)   { Write-Summary 'OK' $Text }
function Add-Info([string]$Text) { Write-Summary 'INFO' $Text }
function Add-Fail([string]$Text) { Write-Summary 'FAIL' $Text; $script:Fails++ }

function Write-Log([string]$File, [object[]]$Lines) {
    Add-Content -Path (Join-Path $LogDir $File) -Value $Lines -Encoding UTF8
}

# Native Programme: stdout+stderr als Textzeilen, Exit-Code in $script:NativeRc.
function Invoke-Native([string]$Exe, [string[]]$ArgList) {
    $out = & $Exe @ArgList 2>&1 | ForEach-Object { "$_" }
    $script:NativeRc = $LASTEXITCODE
    return $out
}

function Find-Bds {
    $roots = 'HKLM:\SOFTWARE\WOW6432Node\Embarcadero\BDS', 'HKLM:\SOFTWARE\Embarcadero\BDS'
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        $versions = Get-ChildItem $root -ErrorAction SilentlyContinue |
            ForEach-Object { $_.PSChildName } |
            Where-Object { $_ -match '^\d+\.\d+$' } |
            Sort-Object { [version]$_ } -Descending
        if ($Bds) { $versions = @($versions | Where-Object { $_ -eq $Bds }) }
        foreach ($v in $versions) {
            $rootDir = (Get-ItemProperty "$root\$v" -ErrorAction SilentlyContinue).RootDir
            if ($rootDir -and (Test-Path (Join-Path $rootDir 'bin\dcclinux64.exe'))) {
                return [pscustomobject]@{ Version = $v; Root = $rootDir }
            }
        }
    }
    return $null
}

$SshOpts = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=15')

# ---------------------------------------------------------------- 00 Umgebung
Write-Log '00-env.txt' @(
    "Zeit       : $(Get-Date -Format s)",
    "Rechner    : $env:COMPUTERNAME / $env:USERNAME",
    "PowerShell : $($PSVersionTable.PSVersion)",
    "Repo       : $Repo")
Push-Location $Repo
Write-Log '00-env.txt' (@('--- git') + (Invoke-Native 'git' @('log', '-1', '--format=%H %ad %s', '--date=iso')))
$dirty = Invoke-Native 'git' @('status', '--short')
Write-Log '00-env.txt' (@("--- git status --short ($(@($dirty).Count) Eintraege)") + $dirty)
Pop-Location
if (@($dirty).Count -gt 0) { Add-Info "Arbeitsbaum nicht sauber ($(@($dirty).Count) Eintraege, siehe 00-env.txt)" }

$bdsInfo = Find-Bds
if ($bdsInfo) {
    Add-Ok "Delphi $($bdsInfo.Version) mit Linux-Compiler: $($bdsInfo.Root)"
    $dccBanner = Invoke-Native (Join-Path $bdsInfo.Root 'bin\dcclinux64.exe') @()
    Write-Log '00-env.txt' (@('--- dcclinux64') + ($dccBanner | Select-Object -First 3))
    $sdkKey = "HKCU:\Software\Embarcadero\BDS\$($bdsInfo.Version)\PlatformSDKs"
    if (Test-Path $sdkKey) {
        $sdk = Get-ChildItem $sdkKey -Recurse -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Name; ($_ | Get-ItemProperty | Out-String -Width 200).Trim() }
        Write-Log '00-env.txt' (@('--- PlatformSDKs') + $sdk + @(((Get-ItemProperty $sdkKey) | Out-String -Width 200).Trim()))
    } else {
        Add-Fail "kein SDK eingetragen ($sdkKey fehlt) - Linux-SDK im SDK-Manager importieren"
    }
    $profKey = "HKCU:\Software\Embarcadero\BDS\$($bdsInfo.Version)\RemoteProfiles"
    if (Test-Path $profKey) {
        Write-Log '00-env.txt' (@('--- RemoteProfiles') + (Get-ChildItem $profKey -Recurse | ForEach-Object { $_.Name }))
    }
} elseif (-not $SkipBuild) {
    Add-Fail 'kein RAD Studio mit bin\dcclinux64.exe gefunden (Enterprise/Architect noetig)'
}

if (-not $SkipRemote) {
    $sshOut = Invoke-Native 'ssh' ($SshOpts + @($Target, 'uname -a; head -n 2 /etc/os-release; ulimit -Hs'))
    Write-Log '00-env.txt' (@("--- ssh $Target (rc=$script:NativeRc)") + $sshOut)
    if ($script:NativeRc -eq 0) { Add-Ok "ssh $Target erreichbar" }
    else { Add-Fail "ssh $Target rc=$script:NativeRc - Schluessel-Anmeldung pruefen (siehe 00-env.txt)"; $SkipRemote = $true }
}

# ---------------------------------------------------------------- 10 Bau
$ElfRel = "Output\Linux64 $Config\SCA.CLI"
$Elf = Join-Path $Repo $ElfRel
if (-not $SkipBuild -and $bdsInfo) {
    $rsvars = Join-Path $bdsInfo.Root 'bin\rsvars.bat'
    $proj = Join-Path $Repo 'SCA.CLI\SCA.CLI.dproj'
    $buildLog = Join-Path $LogDir '10-build.log'
    $console = Join-Path $LogDir '10-build-console.txt'
    $bat = Join-Path $LogDir 'build.cmd'
    Set-Content -Path $bat -Encoding ASCII -Value @(
        '@echo off',
        "call `"$rsvars`"",
        "msbuild `"$proj`" /t:Build /p:Config=$Config /p:Platform=Linux64 /nologo /v:normal `"/flp:logfile=$buildLog;verbosity=detailed;encoding=utf-8`" > `"$console`" 2>&1",
        'exit /b %ERRORLEVEL%')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & cmd.exe /d /c $bat
    $buildRc = $LASTEXITCODE
    $secs = [int]$sw.Elapsed.TotalSeconds

    $diag = @()
    if (Test-Path $buildLog) {
        $diag = Get-Content $buildLog -Encoding UTF8 |
            Where-Object { $_ -match '\)\s*:\s*(error|fatal|warning|hint)\s+[EFWH]\d+' -or $_ -match '\b(error|warning)\s+MSB\d+' } |
            ForEach-Object { $_.Trim() } | Select-Object -Unique
    }
    $nErr  = @($diag | Where-Object { $_ -match ':\s*(error|fatal)\s' }).Count
    $nWarn = @($diag | Where-Object { $_ -match ':\s*warning\s' }).Count
    $nHint = @($diag | Where-Object { $_ -match ':\s*hint\s' }).Count
    Write-Log '11-build-summary.txt' (@("msbuild rc=$buildRc, ${secs}s, Fehler $nErr, Warnungen $nWarn, Hinweise $nHint", '') + $diag)
    if ($buildRc -eq 0 -and (Test-Path $Elf)) {
        Add-Ok "Bau Linux64 $Config (${secs}s): Fehler $nErr, Warnungen $nWarn, Hinweise $nHint"
    } else {
        Add-Fail "Bau Linux64 rc=${buildRc}: Fehler $nErr, Warnungen $nWarn, Hinweise $nHint (11-build-summary.txt)"
    }
}

if (Test-Path $Elf) {
    $head = [IO.File]::ReadAllBytes($Elf)[0..3]
    if ($head[0] -eq 0x7F -and $head[1] -eq 0x45 -and $head[2] -eq 0x4C -and $head[3] -eq 0x46) {
        Add-Ok "ELF vorhanden: $Elf ($((Get-Item $Elf).Length) Bytes, $((Get-Item $Elf).LastWriteTime.ToString('s')))"
    } else {
        Add-Fail "$Elf ist keine ELF-Datei"
    }
} else {
    Add-Fail "keine ELF unter $Elf"
    $SkipRemote = $true
}

# ---------------------------------------------------------------- 20 Kopie
# Testdaten per git archive: dieselben Bytes (inkl. Zeilenenden) fuer Linux und
# den Windows-Vergleich.
$payloadRel = "$LogRel\payload.tar"
$payload = Join-Path $Repo $payloadRel
Push-Location $Repo
$null = Invoke-Native 'git' @('archive', '--format=tar', '-o', $payload, 'HEAD',
    'examples/ShowcaseDemo', 'tests/fixtures/projectrefs', 'rules', 'tools/linux/remote-smoke.sh')
Pop-Location
if (-not (Test-Path $payload)) { Add-Fail 'git archive fehlgeschlagen'; $SkipRemote = $true; $SkipParity = $true }

if (-not $SkipRemote) {
    $copy = @()
    $copy += Invoke-Native 'ssh' ($SshOpts + @($Target, "mkdir -p $RemoteDir/logs && rm -rf $RemoteDir/examples $RemoteDir/tests $RemoteDir/rules $RemoteDir/tools"))
    $copy += Invoke-Native 'scp' ($SshOpts + @('-q', $payloadRel, "${Target}:$RemoteDir/payload.tar"))
    $rc1 = $script:NativeRc
    $copy += Invoke-Native 'scp' ($SshOpts + @('-q', $ElfRel, "${Target}:$RemoteDir/SCA.CLI"))
    $rc2 = $script:NativeRc
    $copy += Invoke-Native 'ssh' ($SshOpts + @($Target, "cd $RemoteDir && tar xf payload.tar && rm payload.tar && chmod +x SCA.CLI && ls -l SCA.CLI"))
    $rc3 = $script:NativeRc
    Write-Log '20-copy.txt' $copy
    if ($rc1 -eq 0 -and $rc2 -eq 0 -and $rc3 -eq 0) { Add-Ok "Kopie nach ${Target}:$RemoteDir" }
    else { Add-Fail "Kopie rc=$rc1/$rc2/$rc3 (20-copy.txt)"; $SkipRemote = $true }
}

# ---------------------------------------------------------------- 30 Rauchtest
$remoteRel = "$LogRel\remote"
$remoteLocal = Join-Path $Repo $remoteRel
if (-not $SkipRemote) {
    $smoke = Invoke-Native 'ssh' ($SshOpts + @($Target, "cd $RemoteDir && sh tools/linux/remote-smoke.sh ~/$RemoteDir $Stamp"))
    $smokeRc = $script:NativeRc
    Write-Log '30-smoke-console.txt' $smoke
    $null = Invoke-Native 'scp' ($SshOpts + @('-q', '-r', "${Target}:$RemoteDir/logs/$Stamp", $remoteRel))
    if ($smokeRc -eq 0) { Add-Ok 'Rauchtest Linux: alle Pruefungen gruen' }
    else { Add-Fail "Rauchtest Linux: $smokeRc Fehlschlaege (remote\summary.txt)" }
}

# ---------------------------------------------------------------- 40 Paritaet
$win = Join-Path $Repo 'Output\Win64 Release\SCA.CLI.exe'
$python = Get-Command python -ErrorAction SilentlyContinue
if ($SkipParity -or $SkipRemote) {
    Add-Info 'Paritaet uebersprungen'
} elseif (-not (Test-Path $win) -or -not $python) {
    Add-Info "Paritaet uebersprungen (Win64-Exe: $(Test-Path $win), python: $([bool]$python))"
} else {
    $work = Join-Path $LogDir 'payload'
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $null = Invoke-Native 'tar' @('-xf', $payload, '-C', $work)
    $winOut = Join-Path $LogDir 'windows'
    New-Item -ItemType Directory -Force -Path $winOut | Out-Null
    $savedAppData = $env:APPDATA
    $env:APPDATA = Join-Path $LogDir 'appdata'   # frische Konfiguration wie XDG unter Linux
    $patch = Join-Path $Repo 'tools\patch-stack-size.ps1'
    if (Test-Path $patch) { $null = & $patch $win *>&1 }

    $jobs = @()
    $show = Join-Path $work 'examples\ShowcaseDemo'
    $jobs += [pscustomobject]@{ Name = 'showcase'; Args = @('--path', $show, '--base-dir', $show, '--full') }
    Get-ChildItem (Join-Path $work 'tests\fixtures\projectrefs') -Directory | ForEach-Object {
        $p = Join-Path $_.FullName 'Project1.dproj'
        if (Test-Path $p) {
            $jobs += [pscustomobject]@{ Name = "pr-$($_.Name)"; Args = @('--project', $p, '--base-dir', $_.FullName) }
        }
    }
    $parity = @()
    $same = 0; $diff = 0
    foreach ($j in $jobs) {
        $sarifWin = Join-Path $winOut "$($j.Name).sarif"
        $null = Invoke-Native $win ($j.Args + @('--profile', 'strict', '--min-severity', 'hint', '--quiet', '--report-sarif', $sarifWin))
        $sarifLin = Join-Path $remoteLocal "$($j.Name).sarif"
        if (-not (Test-Path $sarifLin)) { $parity += "== $($j.Name): Linux-Bericht fehlt"; $diff++; continue }
        $res = Invoke-Native $python.Source @((Join-Path $Repo 'tools\sarif_parity.py'), $sarifWin, $sarifLin, '--max-diff', '20')
        $parity += "== $($j.Name): rc=$script:NativeRc"
        $parity += $res
        if ($script:NativeRc -eq 0) { $same++ } else { $diff++ }
    }
    $env:APPDATA = $savedAppData
    Write-Log '40-parity.txt' $parity
    if ($diff -eq 0) { Add-Ok "Paritaet Win64 = Linux: $same Berichte gleich" }
    else { Add-Fail "Paritaet: $diff von $($jobs.Count) Berichten weichen ab (40-parity.txt)" }
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}

# ---------------------------------------------------------------- Ablage
Remove-Item $payload -ErrorAction SilentlyContinue
Write-Summary 'END' "$Fails Fehlschlaege - Protokoll: $LogDir"
if (-not $SkipRemote) {
    $null = Invoke-Native 'ssh' ($SshOpts + @($Target, "mkdir -p $RemoteDir/logs/$Stamp"))
    $null = Invoke-Native 'scp' ($SshOpts + @('-q', '-r', $LogRel, "${Target}:$RemoteDir/logs/$Stamp/windows"))
    if ($script:NativeRc -eq 0) { Write-Host "Protokoll auch auf ${Target}:$RemoteDir/logs/$Stamp/windows" }
}
exit $Fails
