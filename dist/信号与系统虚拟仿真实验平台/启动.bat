@echo off
setlocal
cd /d "%~dp0"

set "APP="
for %%f in ("%~dp0*.exe") do if not defined APP set "APP=%%~ff"
if not defined APP (
  echo [ERROR] Main executable not found in this folder.
  pause
  exit /b 1
)
set "URL=http://127.0.0.1:8770/"

echo Starting Signals and Systems Virtual Simulation Lab ...
echo URL: %URL%
echo Service window is minimized; close it to stop the server.
echo.

netstat -an | findstr /c:":8770 " | findstr /c:"LISTENING" >nul
if not errorlevel 1 (
  echo Service is already running; opening browser...
  start "" "%URL%"
  exit /b 0
)

start "" /min "%APP%" serve 8770

set /a n=0
:wait
set /a n+=1
netstat -an | findstr /c:":8770 " | findstr /c:"LISTENING" >nul
if not errorlevel 1 goto ready
if %n% GEQ 40 goto timeout
ping -n 2 127.0.0.1 >nul
goto wait

:ready
start "" "%URL%"
exit /b 0

:timeout
echo [ERROR] Server did not start within 40 seconds. Port 8770 may be in use.
echo You can also open %URL% manually.
pause
