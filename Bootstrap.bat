@echo off
rem Bootstrap: downloads Start-Gfn.ps1 + config.json from BASE and runs them.
rem Set BASE to the folder URL where you host both files (must end without a slash).
set "BASE=https://raw.githubusercontent.com/GTAcrime/gfn-desktop/main"
set "DIR=I:\GFNData\boot"
if not exist I:\ set "DIR=%TEMP%\gfnboot"
if not exist "%DIR%" mkdir "%DIR%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iwr '%BASE%/Start-Gfn.ps1' -OutFile '%DIR%\Start-Gfn.ps1' -UseBasicParsing; if (-not (Test-Path '%DIR%\config.json')) { iwr '%BASE%/config.json' -OutFile '%DIR%\config.json' -UseBasicParsing }" || goto :fail
powershell -NoProfile -ExecutionPolicy Bypass -File "%DIR%\Start-Gfn.ps1" -Config "%DIR%\config.json"
echo.
echo Script ended. Boot log: %TEMP%\gfn-boot.log
pause
goto :eof
:fail
echo Download failed. Check BASE in this file.
pause
