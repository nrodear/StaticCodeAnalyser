<#
.SYNOPSIS
  Baut SCA.CLI fuer Linux64 und Win64, testet die Linux-Exe auf einem Linux-Rechner
  (nativ und im Docker-Image) und vergleicht die Funde mit Win64. Laeuft ohne
  Rueckfragen; jeder Schritt schreibt ein Protokoll.

.DESCRIPTION
  Gedacht fuer einen PC ohne weitere Hilfe vor Ort: Das Skript prueft seine
  Voraussetzungen selbst, sagt bei jedem Fehler unter "WAS TUN", was zu tun ist,
  und legt das ganze Protokoll auf dem Linux-Rechner ab - auch wenn der Bau
  scheitert. Am Ende steht EINE Zeile "WEITERGEBEN: ..." (Zeitstempel + Kurzcode);
  mehr braucht die Auswertung nicht.

  Voraussetzungen auf diesem PC:
    - RAD Studio Enterprise/Architect mit Linux-Plattform (bin\dcclinux64.exe)
      und importiertem Linux-64-SDK (Tools > Optionen > Bereitstellung > SDK-Manager).
    - OpenSSH-Client mit Schluessel-Anmeldung am Linux-Rechner (ssh ohne Passwort).
    - optional python (Paritaetsvergleich).
  Auf dem Linux-Rechner: sh, tar; optional python3 und docker.

  Kurzcode, je Schritt "+" gruen, "-" Fehler, "0" uebersprungen:
    V Voraussetzungen (Delphi, SDK)   S ssh                L Bau Linux64
    W Bau Win64                       K Kopie              R Rauchtest nativ
    D Docker-Image + Rauchtest        P Paritaet Win64 = Linux

  Protokollordner Output\linux-logs\<Zeitstempel>\ (summary.txt zuerst lesen),
  zusaetzlich als <Zeitstempel>.zip daneben und auf dem Linux-Rechner unter
  ~/<RemoteDir>/logs/<Zeitstempel>/ (Windows-Teil in windows/, Verweis logs/latest).

.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1
.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1 -Target nico@192.168.178.40
.EXAMPLE
  powershell -NoProfile -File tools\linux\build-sca-cli-linux.ps1 -MsbuildArgs "/p:Foo=Bar"
#>
param(
    [string]$Target = 'ubuntu24',      # ssh-Ziel: Host-Alias oder user@host
    [string]$RemoteDir = 'sca.linux',  # Ordner im Home des Linux-Benutzers
    [string]$Config = 'Release',
    [string]$Bds = '',                 # z. B. 37.0; leer = neueste mit Linux-Compiler
    [string]$MsbuildArgs = '',         # zusaetzliche msbuild-Argumente (beide Plattformen)
    [switch]$SkipBuild,                # vorhandene Exes verwenden
    [switch]$SkipWin64,
    [switch]$SkipDocker,
    [switch]$SkipParity
)

$ErrorActionPreference = 'Continue'
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
# scp bekommt nur Pfade relativ zum Repo: ein Laufwerksbuchstabe ("D:") saehe
# fuer scp wie ein Hostname aus.
Set-Location $Repo
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogRel = "Output\linux-logs\$Stamp"
$LogDir = Join-Path $Repo $LogRel
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

$Fails = 0
$Code = [ordered]@{ V = '0'; S = '0'; L = '0'; W = '0'; K = '0'; R = '0'; D = '0'; P = '0' }
$Todo = New-Object System.Collections.Generic.List[string]
$SshOk = $false
$SshOpts = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=15', '-o', 'StrictHostKeyChecking=accept-new')

function Write-Summary([string]$Kind, [string]$Text) {
    $line = '{0,-4} {1}' -f $Kind, $Text
    Write-Host $line
    Add-Content -Path (Join-Path $LogDir 'summary.txt') -Value $line -Encoding UTF8
}
function Add-Ok([string]$Text)   { Write-Summary 'OK' $Text }
function Add-Info([string]$Text) { Write-Summary 'INFO' $Text }
function Add-Fail([string]$Text, [string]$WhatToDo) {
    Write-Summary 'FAIL' $Text
    $script:Fails++
    if ($WhatToDo) { $script:Todo.Add($WhatToDo) }
}
function Write-Log([string]$File, [object[]]$Lines) {
    Add-Content -Path (Join-Path $LogDir $File) -Value $Lines -Encoding UTF8
}
# Native Programme: stdout+stderr als Textzeilen, Exit-Code in $script:NativeRc.
function Invoke-Native([string]$Exe, [string[]]$ArgList) {
    $out = & $Exe @ArgList 2>&1 | ForEach-Object { "$_" }
    $script:NativeRc = $LASTEXITCODE
    return $out
}
function Invoke-Remote([string]$Command) {
    return Invoke-Native 'ssh' ($SshOpts + @($Target, $Command))
}

function Find-Bds {
    $roots = 'HKLM:\SOFTWARE\WOW6432Node\Embarcadero\BDS', 'HKLM:\SOFTWARE\Embarcadero\BDS'
    $seen = @()
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        $versions = Get-ChildItem $root -ErrorAction SilentlyContinue |
            ForEach-Object { $_.PSChildName } |
            Where-Object { $_ -match '^\d+\.\d+$' } |
            Sort-Object { [version]$_ } -Descending
        if ($Bds) { $versions = @($versions | Where-Object { $_ -eq $Bds }) }
        foreach ($v in $versions) {
            $rootDir = (Get-ItemProperty "$root\$v" -ErrorAction SilentlyContinue).RootDir
            if (-not $rootDir) { continue }
            $hasLinux = Test-Path (Join-Path $rootDir 'bin\dcclinux64.exe')
            $script:BdsSeen += "$v $rootDir dcclinux64=$hasLinux"
            if ($hasLinux) { return [pscustomobject]@{ Version = $v; Root = $rootDir } }
        }
    }
    return $null
}

# Baut SCA.CLI.dproj fuer eine Plattform; Protokolle <Prefix>-build.log/-console.txt/-summary.txt.
function Invoke-Build([string]$Platform, [string]$Prefix) {
    $rsvars = Join-Path $script:BdsInfo.Root 'bin\rsvars.bat'
    $proj = Join-Path $Repo 'SCA.CLI\SCA.CLI.dproj'
    $buildLog = Join-Path $LogDir "$Prefix-build.log"
    $console = Join-Path $LogDir "$Prefix-console.txt"
    $bat = Join-Path $LogDir "$Prefix-build.cmd"
    Set-Content -Path $bat -Encoding ASCII -Value @(
        '@echo off',
        "call `"$rsvars`"",
        "msbuild `"$proj`" /t:Build /p:Config=$Config /p:Platform=$Platform $MsbuildArgs /nologo /v:normal `"/flp:logfile=$buildLog;verbosity=detailed;encoding=utf-8`" > `"$console`" 2>&1",
        'exit /b %ERRORLEVEL%')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & cmd.exe /d /c $bat
    $rc = $LASTEXITCODE
    $secs = [int]$sw.Elapsed.TotalSeconds
    $diag = @()
    foreach ($f in $buildLog, $console) {
        if (Test-Path $f) {
            $diag += Get-Content $f -Encoding UTF8 |
                Where-Object { $_ -match '\)\s*:\s*(error|fatal|warning|hint)\s+[EFWH]\d+' -or $_ -match '\b(error|warning)\s+MSB\d+' -or $_ -match ':\s*error\s*:' } |
                ForEach-Object { $_.Trim() }
        }
    }
    $diag = @($diag | Select-Object -Unique)
    $r = [pscustomobject]@{
        Rc    = $rc
        Secs  = $secs
        Err   = @($diag | Where-Object { $_ -match ':\s*(error|fatal)\b' }).Count
        Warn  = @($diag | Where-Object { $_ -match ':\s*warning\b' }).Count
        Hint  = @($diag | Where-Object { $_ -match ':\s*hint\b' }).Count
        First = @($diag | Where-Object { $_ -match ':\s*(error|fatal)\b' } | Select-Object -First 8)
    }
    Write-Log "$Prefix-summary.txt" (@("msbuild $Platform rc=$rc, ${secs}s, Fehler $($r.Err), Warnungen $($r.Warn), Hinweise $($r.Hint)", '') + $diag)
    return $r
}

try {
    # ============================================================ V Voraussetzungen
    Write-Log '00-env.txt' @(
        "Zeit       : $(Get-Date -Format s)",
        "Rechner    : $env:COMPUTERNAME / $env:USERNAME",
        "Windows    : $([Environment]::OSVersion.VersionString)",
        "PowerShell : $($PSVersionTable.PSVersion)",
        "Repo       : $Repo",
        "Parameter  : Target=$Target RemoteDir=$RemoteDir Config=$Config Bds=$Bds MsbuildArgs=$MsbuildArgs SkipBuild=$SkipBuild SkipWin64=$SkipWin64 SkipDocker=$SkipDocker SkipParity=$SkipParity")
    $head = Invoke-Native 'git' @('log', '-1', '--format=%H %ad %s', '--date=iso')
    Write-Log '00-env.txt' (@('--- git HEAD') + $head)
    Add-Info "Stand: $(($head | Select-Object -First 1))"
    $dirty = @(Invoke-Native 'git' @('status', '--short'))
    Write-Log '00-env.txt' (@("--- git status --short ($($dirty.Count) Eintraege)") + $dirty)
    if ($dirty.Count -gt 0) {
        Add-Info "Arbeitsbaum nicht sauber ($($dirty.Count) Eintraege) - Aenderungen in 01-git-diff.txt"
        Write-Log '01-git-diff.txt' (Invoke-Native 'git' @('diff'))
    }

    $script:BdsSeen = @()
    $script:BdsInfo = Find-Bds
    Write-Log '00-env.txt' (@('--- RAD Studio') + $script:BdsSeen)
    $vOk = $true
    if ($script:BdsInfo) {
        Add-Ok "Delphi $($script:BdsInfo.Version) mit Linux-Compiler: $($script:BdsInfo.Root)"
        Write-Log '00-env.txt' (@('--- dcclinux64') + (Invoke-Native (Join-Path $script:BdsInfo.Root 'bin\dcclinux64.exe') @() | Select-Object -First 3))
        $sdkKey = "HKCU:\Software\Embarcadero\BDS\$($script:BdsInfo.Version)\PlatformSDKs"
        $sdkDump = @()
        if (Test-Path $sdkKey) {
            $sdkDump += (Get-ItemProperty $sdkKey | Out-String -Width 300).Trim()
            $sdkDump += Get-ChildItem $sdkKey -Recurse -ErrorAction SilentlyContinue |
                ForEach-Object { $_.Name; ($_ | Get-ItemProperty | Out-String -Width 300).Trim() }
        }
        Write-Log '00-env.txt' (@('--- PlatformSDKs') + $sdkDump)
        if (-not ($sdkDump -match '(?i)linux')) {
            $vOk = $false
            Add-Fail 'kein Linux-SDK in der IDE eingetragen' ('Linux-SDK importieren: PAServer auf dem Linux-Rechner starten; in RAD Studio ' +
                'Tools > Optionen > Bereitstellung > Verbindungsprofil-Manager: Profil fuer Linux 64-Bit (Host des Linux-Rechners, Port 64211), "Verbindung testen"; ' +
                'dann SDK-Manager > Hinzufuegen > Linux 64-Bit > dieses Profil, als Standard markieren.')
        }
        $profKey = "HKCU:\Software\Embarcadero\BDS\$($script:BdsInfo.Version)\RemoteProfiles"
        if (Test-Path $profKey) {
            Write-Log '00-env.txt' (@('--- RemoteProfiles') + (Get-ChildItem $profKey -Recurse | ForEach-Object { $_.Name }))
        }
    } elseif (-not $SkipBuild) {
        $vOk = $false
        Add-Fail 'kein RAD Studio mit Linux-Compiler (bin\dcclinux64.exe) gefunden' ('RAD Studio Enterprise/Architect installieren und im Installer ' +
            '(Tools > Plattformen verwalten) "Linux" auswaehlen. Gefunden wurde: ' + ($script:BdsSeen -join '; '))
    }
    if (-not $script:BdsInfo -and $SkipBuild) { $Code.V = '0' }
    else { $Code.V = $(if ($vOk) { '+' } else { '-' }) }

    # ============================================================ S ssh
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
        $Code.S = '-'
        Add-Fail 'ssh nicht gefunden' 'OpenSSH-Client installieren: Einstellungen > System > Optionale Features > OpenSSH-Client.'
    } else {
        $probe = Invoke-Remote 'uname -a; head -n 2 /etc/os-release; id; ulimit -Hs; command -v docker python3 tar; docker info > /dev/null 2>&1 && echo DOCKER_OK; ss -ltn 2> /dev/null | grep -q :64211 && echo PASERVER_OK; echo PROBE_DONE'
        Write-Log '00-env.txt' (@("--- ssh $Target (rc=$($script:NativeRc))") + $probe)
        # Erfolg = die Gegenseite lief bis zum Ende; der Exit-Code des letzten
        # Pruefbefehls sagt nichts ueber die Verbindung.
        if ($probe -match 'PROBE_DONE') {
            $SshOk = $true
            $Code.S = '+'
            Add-Ok "ssh $Target erreichbar"
            if ($probe -match 'PASERVER_OK') { Add-Info 'PAServer lauscht auf Port 64211' } else { Add-Info 'PAServer lauscht nicht auf Port 64211 (nur fuer SDK-Import noetig)' }
            if (-not ($probe -match 'DOCKER_OK')) { Add-Info 'docker auf dem Linux-Rechner nicht nutzbar - Docker-Schritt entfaellt'; $SkipDocker = $true }
        } else {
            $Code.S = '-'
            $why = "$(($probe | Select-Object -Last 1))"
            if ($why -match '(?i)timed out|no route|unreachable|could not resolve|name or service') {
                $hint = "Linux-Rechner nicht erreichbar: eingeschaltet, im selben Netz, Name $Target aufloesbar? Test: ping $Target. Sonst Skript mit -Target user@IP-Adresse starten."
            } elseif ($why -match '(?i)host key verification|REMOTE HOST IDENTIFICATION') {
                $hint = "Hostschluessel hat sich geaendert: ssh-keygen -R $Target, danach einmal ssh $Target von Hand und die Frage mit yes beantworten."
            } else {
                $hint = ('Schluessel-Anmeldung einrichten: ssh-keygen -t ed25519 (Eingaben leer lassen), dann ' +
                    "type `$env:USERPROFILE\.ssh\id_ed25519.pub | ssh $Target `"mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys`" (einmal Passwort). " +
                    "Test: ssh $Target uname -a (ohne Passwortfrage). Anderer Name/Benutzer: Skript mit -Target user@host starten.")
            }
            Add-Fail "ssh $Target rc=$($script:NativeRc): $why" $hint
        }
    }

    # ============================================================ L/W Bau
    $ElfRel = "Output\Linux64 $Config\SCA.CLI"
    $Elf = Join-Path $Repo $ElfRel
    $WinExe = Join-Path $Repo "Output\Win64 $Config\SCA.CLI.exe"
    if ($SkipBuild) {
        Add-Info 'Bau uebersprungen (-SkipBuild)'
    } elseif ($script:BdsInfo) {
        $b = Invoke-Build 'Linux64' '10-linux64'
        if ($b.Rc -eq 0 -and (Test-Path $Elf)) {
            $Code.L = '+'
            Add-Ok "Bau Linux64 $Config ($($b.Secs)s): Fehler $($b.Err), Warnungen $($b.Warn), Hinweise $($b.Hint)"
        } else {
            $Code.L = '-'
            Add-Fail "Bau Linux64 rc=$($b.Rc): Fehler $($b.Err), Warnungen $($b.Warn), Hinweise $($b.Hint) (10-linux64-summary.txt)" ''
            foreach ($e in $b.First) { Write-Summary '  >' ($e.Substring(0, [Math]::Min(220, $e.Length))) }
        }
        if (-not $SkipWin64) {
            $w = Invoke-Build 'Win64' '12-win64'
            if ($w.Rc -eq 0 -and (Test-Path $WinExe)) {
                $Code.W = '+'
                Add-Ok "Bau Win64 $Config ($($w.Secs)s): Fehler $($w.Err), Warnungen $($w.Warn), Hinweise $($w.Hint)"
                $patch = Join-Path $Repo 'tools\patch-stack-size.ps1'
                if (Test-Path $patch) { Write-Log '12-win64-summary.txt' (& $patch $WinExe *>&1 | ForEach-Object { "$_" }) }
            } else {
                $Code.W = '-'
                Add-Fail "Bau Win64 rc=$($w.Rc): Fehler $($w.Err) (12-win64-summary.txt)" ''
            }
        }
    }

    $elfOk = $false
    if (Test-Path $Elf) {
        $magic = [IO.File]::ReadAllBytes($Elf)[0..3]
        if ($magic[0] -eq 0x7F -and $magic[1] -eq 0x45 -and $magic[2] -eq 0x4C -and $magic[3] -eq 0x46) {
            $elfOk = $true
            $it = Get-Item $Elf
            Add-Info "ELF: $ElfRel, $($it.Length) Bytes, $($it.LastWriteTime.ToString('s'))"
        } else {
            Add-Fail "$ElfRel ist keine ELF-Datei" ''
        }
    } elseif ($Code.L -ne '-') {
        Add-Fail "keine ELF unter $ElfRel" ''
    }

    # ============================================================ K Kopie
    # Testdaten per git archive: dieselben Bytes (inkl. Zeilenenden) fuer Linux
    # und den Windows-Vergleich.
    $payloadRel = "$LogRel\payload.tar"
    $payload = Join-Path $Repo $payloadRel
    $null = Invoke-Native 'git' @('archive', '--format=tar', '-o', $payload, 'HEAD',
        'examples/ShowcaseDemo', 'tests/fixtures/projectrefs', 'rules', 'docker', 'tools/linux/remote-smoke.sh')
    if (-not (Test-Path $payload)) { Add-Fail 'git archive fehlgeschlagen' '' }

    if ($SshOk -and $elfOk -and (Test-Path $payload)) {
        $copy = @()
        $copy += Invoke-Remote "mkdir -p $RemoteDir/logs && cd $RemoteDir && rm -rf examples tests rules tools docker SCA.CLI"
        $copy += Invoke-Native 'scp' ($SshOpts + @('-q', $payloadRel, "${Target}:$RemoteDir/payload.tar"))
        $rc1 = $script:NativeRc
        $copy += Invoke-Native 'scp' ($SshOpts + @('-q', $ElfRel, "${Target}:$RemoteDir/SCA.CLI"))
        $rc2 = $script:NativeRc
        $copy += Invoke-Remote "cd $RemoteDir && tar xf payload.tar && rm payload.tar && chmod +x SCA.CLI && ls -l SCA.CLI"
        $rc3 = $script:NativeRc
        Write-Log '20-copy.txt' $copy
        if ($rc1 -eq 0 -and $rc2 -eq 0 -and $rc3 -eq 0) { $Code.K = '+'; Add-Ok "Kopie nach ${Target}:$RemoteDir" }
        else { $Code.K = '-'; Add-Fail "Kopie rc=$rc1/$rc2/$rc3 (20-copy.txt)" "Freien Platz und Rechte von ~/$RemoteDir auf $Target pruefen." }
    }

    # ============================================================ R/D Rauchtest
    $remoteRel = "$LogRel\remote"
    if ($Code.K -eq '+') {
        $mode = $(if ($SkipDocker) { 'nodocker' } else { 'docker' })
        $smoke = Invoke-Remote "cd $RemoteDir && sh tools/linux/remote-smoke.sh ~/$RemoteDir $Stamp $mode"
        Write-Log '30-smoke-console.txt' $smoke
        $null = Invoke-Native 'scp' ($SshOpts + @('-q', '-r', "${Target}:$RemoteDir/logs/$Stamp", $remoteRel))
        $sum = Join-Path $Repo "$remoteRel\summary.txt"
        $lines = @()
        if (Test-Path $sum) { $lines = @(Get-Content $sum) }
        $nat = @($lines | Where-Object { $_ -notmatch '^\S+\s+docker' })
        $dock = @($lines | Where-Object { $_ -match '^\S+\s+docker' })
        $natFail = @($nat | Where-Object { $_ -like 'FAIL*' }).Count
        $dockFail = @($dock | Where-Object { $_ -like 'FAIL*' }).Count
        if ($lines.Count -eq 0) {
            $Code.R = '-'
            Add-Fail 'Rauchtest lieferte kein Protokoll (30-smoke-console.txt)' ''
        } else {
            $Code.R = $(if ($natFail -eq 0) { '+' } else { '-' })
            if ($natFail -eq 0) { Add-Ok "Rauchtest nativ: $($nat.Count) Zeilen, keine Fehlschlaege" }
            else { Add-Fail "Rauchtest nativ: $natFail Fehlschlaege" ''; $nat | Where-Object { $_ -like 'FAIL*' } | Select-Object -First 8 | ForEach-Object { Write-Summary '  >' $_ } }
            if ($SkipDocker) { $Code.D = '0' }
            elseif ($dock.Count -eq 0) { $Code.D = '-'; Add-Fail 'Docker-Schritt lieferte nichts' '' }
            else {
                $Code.D = $(if ($dockFail -eq 0) { '+' } else { '-' })
                if ($dockFail -eq 0) { Add-Ok 'Docker-Image gebaut, Rauchtest im Container gruen' }
                else { Add-Fail "Docker: $dockFail Fehlschlaege" ''; $dock | Where-Object { $_ -like 'FAIL*' } | ForEach-Object { Write-Summary '  >' $_ } }
            }
        }
    }

    # ============================================================ P Paritaet
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($SkipParity -or $Code.R -eq '0') {
        Add-Info 'Paritaet uebersprungen'
    } elseif (-not (Test-Path $WinExe) -or -not $python) {
        Add-Info "Paritaet uebersprungen (Win64-Exe da: $(Test-Path $WinExe), python da: $([bool]$python)) - wird spaeter auf dem Linux-Rechner nachgeholt"
    } else {
        if ($Code.W -ne '+') { Add-Info "Paritaet mit vorhandener Win64-Exe vom $((Get-Item $WinExe).LastWriteTime.ToString('s')) - evtl. nicht derselbe Stand" }
        $work = Join-Path $LogDir 'payload'
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        $null = Invoke-Native 'tar' @('-xf', $payload, '-C', $work)
        $winOut = Join-Path $LogDir 'windows-sarif'
        New-Item -ItemType Directory -Force -Path $winOut | Out-Null
        $savedAppData = $env:APPDATA
        $env:APPDATA = Join-Path $LogDir 'appdata'   # frische Konfiguration wie XDG unter Linux
        $jobs = @()
        $show = Join-Path $work 'examples\ShowcaseDemo'
        $jobs += [pscustomobject]@{ Name = 'showcase'; Args = @('--path', $show, '--base-dir', $show, '--full') }
        Get-ChildItem (Join-Path $work 'tests\fixtures\projectrefs') -Directory | ForEach-Object {
            $p = Join-Path $_.FullName 'Project1.dproj'
            if (Test-Path $p) { $jobs += [pscustomobject]@{ Name = "pr-$($_.Name)"; Args = @('--project', $p, '--base-dir', $_.FullName) } }
        }
        $parity = @()
        $same = 0
        $diffNames = @()
        foreach ($j in $jobs) {
            $sarifWin = Join-Path $winOut "$($j.Name).sarif"
            $null = Invoke-Native $WinExe ($j.Args + @('--profile', 'strict', '--min-severity', 'hint', '--quiet', '--report-sarif', $sarifWin))
            $sarifLin = Join-Path $Repo "$remoteRel\$($j.Name).sarif"
            if (-not (Test-Path $sarifLin)) { $parity += "== $($j.Name): Linux-Bericht fehlt"; $diffNames += $j.Name; continue }
            $res = Invoke-Native $python.Source @((Join-Path $Repo 'tools\sarif_parity.py'), $sarifWin, $sarifLin, '--max-diff', '20')
            $parity += "== $($j.Name): rc=$($script:NativeRc)"
            $parity += $res
            if ($script:NativeRc -eq 0) { $same++ } else { $diffNames += $j.Name }
        }
        $env:APPDATA = $savedAppData
        Write-Log '40-parity.txt' $parity
        Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
        if ($diffNames.Count -eq 0) { $Code.P = '+'; Add-Ok "Paritaet Win64 = Linux: $same Berichte gleich" }
        else { $Code.P = '-'; Add-Fail "Paritaet: $($diffNames.Count) von $($jobs.Count) weichen ab: $($diffNames -join ', ') (40-parity.txt)" '' }
    }
} catch {
    Add-Fail "Skriptfehler: $($_.Exception.Message) (Zeile $($_.InvocationInfo.ScriptLineNumber))" ''
} finally {
    # ============================================================ Abschluss
    Remove-Item (Join-Path $LogDir 'payload.tar') -ErrorAction SilentlyContinue
    $kurz = ($Code.GetEnumerator() | ForEach-Object { "$($_.Key)$($_.Value)" }) -join ' '
    Write-Summary 'END' "$Fails Fehlschlaege, Kurzcode $kurz"
    foreach ($t in $Todo) { Write-Summary 'TUN' $t }
    $zip = Join-Path $Repo "Output\linux-logs\$Stamp.zip"
    Compress-Archive -Path (Join-Path $LogDir '*') -DestinationPath $zip -Force -ErrorAction SilentlyContinue
    $uploaded = $false
    if ($SshOk) {
        $null = Invoke-Remote "mkdir -p $RemoteDir/logs/$Stamp"
        $null = Invoke-Native 'scp' ($SshOpts + @('-q', '-r', $LogRel, "${Target}:$RemoteDir/logs/$Stamp/windows"))
        if ($script:NativeRc -eq 0) {
            $uploaded = $true
            $null = Invoke-Remote "cd $RemoteDir/logs && ln -sfn $Stamp latest"
        }
    }
    Write-Host ''
    Write-Host '=================================================================='
    if ($Todo.Count -gt 0) {
        Write-Host 'WAS TUN:'
        foreach ($t in $Todo) { Write-Host "  - $t" }
        Write-Host ''
    }
    if ($uploaded) {
        Write-Host "Protokoll liegt auf ${Target}:~/$RemoteDir/logs/$Stamp"
        Write-Host "Holen (auf jedem PC mit ssh-Zugang): tools\linux\fetch-linux-log.bat $Stamp $Target"
        Write-Host "WEITERGEBEN: $Stamp $kurz"
    } else {
        Write-Host 'Protokoll konnte NICHT auf den Linux-Rechner kopiert werden.'
        Write-Host "WEITERGEBEN: $Stamp $kurz  +  Inhalt von $LogRel\summary.txt"
        Write-Host "(vollstaendig: Output\linux-logs\$Stamp.zip)"
    }
    Write-Host "Alles zusammen (Windows + Linux) auch hier: Output\linux-logs\$Stamp.zip"
    Write-Host '=================================================================='
}
exit $Fails
