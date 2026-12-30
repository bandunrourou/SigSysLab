@echo off
rem ===================================================================
rem  SigSysLab v@VERSION@ - launcher for the offline green package
rem  Double-click: start the local service (minimized), then open the
rem  UI in the mode fixed at packaging: kiosk full screen (no title bar)
rem  or a titled app window (title bar, no address bar, no tabs).
rem
rem  Optional switches (run from cmd):
rem    /tab         open in a normal browser tab instead
rem    /window      open in an app window (title bar, no address bar, not full screen)
rem    /full        force the kiosk full screen (no title bar); default is set at packaging
rem    /nobrowser   start the service only
rem    /netinfo     print the LAN address for student machines and exit
rem    /probe       print the detected browser and exit
rem ===================================================================
setlocal EnableExtensions
cd /d "%~dp0"

set "MODE=@DEFAULT_MODE@"
if /i "%~1"=="/tab" set "MODE=tab"
if /i "%~1"=="/window" set "MODE=window"
if /i "%~1"=="/nobrowser" set "MODE=none"
if /i "%~1"=="/netinfo" set "MODE=netinfo"
if /i "%~1"=="/probe" set "MODE=probe"
if /i "%~1"=="/full" set "MODE=fullscreen"

set "APP="
if exist "%~dp0SigSysLab.exe" set "APP=%~dp0SigSysLab.exe"
if not defined APP for %%f in ("%~dp0*.exe") do if not defined APP set "APP=%%~ff"
if not defined APP goto :noapp

set "PORT=8771"
set "URL=http://127.0.0.1:%PORT%/"

set "BROWSER="
set "IS_EDGE=0"
call :find_edge
if not defined BROWSER call :find_chrome

if /i "%MODE%"=="probe" goto :probe
if /i "%MODE%"=="netinfo" goto :netinfo

echo SigSysLab - Signals and Systems Virtual Simulation Lab
echo URL : %URL%
echo Teacher board : %URL%?page=teacher^&token=teacher
echo Mode: %MODE%
if defined BROWSER echo UI  : "%BROWSER%"
if not defined BROWSER echo UI  : default browser (Edge/Chrome not found)
echo.

netstat -an | findstr /c:":%PORT% " | findstr /c:"LISTENING" >nul
if not errorlevel 1 (
  echo Service is already running; opening the UI...
  goto :openui
)

start "" /min "%APP%" serve %PORT%

set /a n=0
:wait
set /a n+=1
netstat -an | findstr /c:":%PORT% " | findstr /c:"LISTENING" >nul
if not errorlevel 1 goto :openui
if %n% GEQ 40 goto :timeout
ping -n 2 127.0.0.1 >nul
goto :wait

:openui
if /i "%MODE%"=="none" exit /b 0
if /i "%MODE%"=="tab" goto :opentab
if not defined BROWSER goto :opendefault
if /i "%MODE%"=="window" goto :openwindow
goto :openfull

:opentab
start "" "%URL%"
echo Opened in the default browser tab.
exit /b 0

:openwindow
start "" "%BROWSER%" --app="%URL%" --window-size=1440,900
echo App window opened (title bar, no address bar, no tabs).
exit /b 0

:openfull
set "PROF=%TEMP%\sigsyslab-kiosk"
if "%IS_EDGE%"=="1" (
  start "" "%BROWSER%" --kiosk "%URL%" --edge-kiosk-type=fullscreen --user-data-dir="%PROF%" --no-first-run --no-default-browser-check
) else (
  start "" "%BROWSER%" --kiosk "%URL%" --start-fullscreen --user-data-dir="%PROF%" --no-first-run --no-default-browser-check
)
echo Full-screen window opened (no title bar, no tabs).
echo Press Alt+F4 to leave full screen; close the minimized service window to stop the server.
exit /b 0

:opendefault
start "" "%URL%"
echo Edge/Chrome not found; opened with the default browser. Press F11 for full screen.
exit /b 0

:netinfo
echo Lan address detected by the kernel (students open it in a browser):
"%APP%" netinfo
echo.
echo If the address is wrong, run:  set SIGSYSLAB_LAN=192.168.x.x   then start again.
pause
exit /b 0

:probe
if not defined BROWSER (
  echo No Edge/Chrome found.
) else (
  echo Browser: "%BROWSER%"
  echo engine : edge=%IS_EDGE%
)
exit /b 0

:timeout
echo [ERROR] The server did not start within 40 seconds.
echo Port %PORT% may be in use. Try: netstat -ano ^| findstr :%PORT%
echo You can also open %URL% manually.
pause
exit /b 1

:noapp
echo [ERROR] SigSysLab.exe was not found in this folder.
echo Keep the exe together with libcangjie-runtime.dll and libboundscheck.dll.
pause
exit /b 1

:find_edge
if defined BROWSER exit /b 0
if exist "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe" call :useedge "%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
if not defined BROWSER if exist "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" call :useedge "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
if not defined BROWSER if exist "%LOCALAPPDATA%\Microsoft\Edge\Application\msedge.exe" call :useedge "%LOCALAPPDATA%\Microsoft\Edge\Application\msedge.exe"
exit /b 0

:find_chrome
if defined BROWSER exit /b 0
if exist "%ProgramFiles%\Google\Chrome\Application\chrome.exe" set "BROWSER=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not defined BROWSER if exist "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" set "BROWSER=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
if not defined BROWSER if exist "%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe" set "BROWSER=%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"
exit /b 0

:useedge
set "BROWSER=%~1"
set "IS_EDGE=1"
exit /b 0
