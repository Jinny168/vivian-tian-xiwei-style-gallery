@echo off
setlocal
cd /d "%~dp0"
set "MAIN="
for %%F in ("*_v2.ps1") do if not defined MAIN set "MAIN=%%~fF"
if not defined MAIN (
  echo [TianXiwei Style Gallery] Main script not found next to this launcher.
  pause
  exit /b 1
)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%MAIN%"
exit /b 0
