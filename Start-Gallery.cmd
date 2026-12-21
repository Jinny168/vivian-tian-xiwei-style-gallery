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
if defined LOCALAPPDATA (set "LOG=%LOCALAPPDATA%\TianXiweiStyleGallery\launcher.log") else (set "LOG=%TEMP%\txw-launcher.log")
>>"%LOG%" 2>&1 echo ==== %DATE% %TIME% ====
>>"%LOG%" 2>&1 powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%MAIN%"
if errorlevel 1 (
  echo [TianXiwei Style Gallery] Launch failed. Details in log:
  echo %LOG%
  pause
)
exit /b 0
