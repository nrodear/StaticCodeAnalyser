@echo off
rem Holt das Protokoll eines Linux-Laufs (tools\linux\build-sca-cli-linux.ps1)
rem vom Linux-Rechner und packt es als ZIP.
rem
rem Aufruf:  tools\linux\fetch-linux-log.bat [Zeitstempel^|latest] [user@host]
rem   ohne Angaben: der letzte Lauf (latest) von ubuntu24
rem Ergebnis: Output\linux-logs\fetched\<Zeitstempel>\ und <Zeitstempel>.zip
rem Fragt ssh nach einem Passwort, einfach eingeben.

setlocal
set "STAMP=%~1"
if "%STAMP%"=="" set "STAMP=latest"
set "TARGET=%~2"
if "%TARGET%"=="" set "TARGET=ubuntu24"

cd /d "%~dp0..\.."
set "DEST=Output\linux-logs\fetched"
if not exist "%DEST%" mkdir "%DEST%"

where scp >nul 2>&1
if errorlevel 1 (
  echo FEHLER: scp nicht gefunden - OpenSSH-Client installieren:
  echo   Einstellungen ^> System ^> Optionale Features ^> OpenSSH-Client
  exit /b 2
)

if /i "%STAMP%"=="latest" (
  for /f "delims=" %%s in ('ssh -o ConnectTimeout^=15 %TARGET% "readlink sca.linux/logs/latest"') do set "STAMP=%%s"
)
if /i "%STAMP%"=="latest" (
  echo FEHLER: kein letzter Lauf auf %TARGET% gefunden ^(sca.linux/logs/latest^).
  echo Ist %TARGET% erreichbar? Test: ssh %TARGET% uname -a
  exit /b 3
)

echo Hole %TARGET%:sca.linux/logs/%STAMP% ...
if exist "%DEST%\%STAMP%" rmdir /s /q "%DEST%\%STAMP%"
scp -r -o ConnectTimeout=15 "%TARGET%:sca.linux/logs/%STAMP%" "%DEST%\%STAMP%"
if errorlevel 1 (
  echo FEHLER: scp fehlgeschlagen.
  exit /b 4
)

if exist "%DEST%\%STAMP%.zip" del "%DEST%\%STAMP%.zip"
tar -a -c -f "%DEST%\%STAMP%.zip" -C "%DEST%" "%STAMP%"

echo.
echo Fertig:
echo   Ordner: %CD%\%DEST%\%STAMP%
echo   ZIP   : %CD%\%DEST%\%STAMP%.zip
if exist "%DEST%\%STAMP%\summary.txt" (
  echo.
  echo --- summary.txt ^(Linux^)
  type "%DEST%\%STAMP%\summary.txt"
)
if exist "%DEST%\%STAMP%\windows\summary.txt" (
  echo.
  echo --- summary.txt ^(Windows^)
  type "%DEST%\%STAMP%\windows\summary.txt"
)
endlocal
