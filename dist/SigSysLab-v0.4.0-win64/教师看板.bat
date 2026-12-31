@echo off
setlocal EnableExtensions
set "HERE=%~dp0"
cd /d "%HERE%"

rem ===================================================================
rem  Teacher board launcher for SigSysLab
rem  Starts the local service if it is not running, then opens:
rem    http://127.0.0.1:<port>/?page=teacher^&token=<token>[^&class=..][^&exp=..]
rem
rem  Usage: this file [options]
rem    /token <t>     teacher token (default: env SIGSYSLAB_TOKEN, else teacher)
rem    /class <name>  pre-select a class id (default: first class with records)
rem    /exp <id>      pre-select an experiment (e.g. gibbs, sampling, lowpass)
rem    /port <n>      service port (default 8771, env SIGSYSLAB_PORT also works)
rem    /start         only make sure the service runs, do not open a browser
rem    /url           print the board URL and exit
rem    -h or /?       this help
rem  Chinese class names: open the board without /class and pick it in the
rem  dropdown, cmd passes non-ASCII arguments through the console code page.
rem ===================================================================

set "PORT=8771"
if defined SIGSYSLAB_PORT set "PORT=%SIGSYSLAB_PORT%"
set "TOKEN=teacher"
if defined SIGSYSLAB_TOKEN set "TOKEN=%SIGSYSLAB_TOKEN%"
set "CLASS="
set "EXP="
set "MODE=open"

:args
if "%~1"=="" goto :resolve
if /i "%~1"=="/token" goto :opt_token
if /i "%~1"=="/class" goto :opt_class
if /i "%~1"=="/exp" goto :opt_exp
if /i "%~1"=="/port" goto :opt_port
if /i "%~1"=="/start" goto :opt_start
if /i "%~1"=="/url" goto :opt_url
if /i "%~1"=="/?" goto :help
if /i "%~1"=="-h" goto :help
if /i "%~1"=="--help" goto :help
echo Unknown option: %~1
echo.
goto :help

:opt_token
set "TOKEN=%~2"
shift
shift
goto :args

:opt_class
set "CLASS=%~2"
shift
shift
goto :args

:opt_exp
set "EXP=%~2"
shift
shift
goto :args

:opt_port
set "PORT=%~2"
shift
shift
goto :args

:opt_start
set "MODE=start"
shift
goto :args

:opt_url
set "MODE=url"
shift
goto :args

:resolve
set "URL=http://127.0.0.1:%PORT%/?page=teacher&token=%TOKEN%"
if defined CLASS set "URL=%URL%&class=%CLASS%"
if defined EXP set "URL=%URL%&exp=%EXP%"

set "APP="
if exist "%HERE%SigSysLab.exe" set "APP=%HERE%SigSysLab.exe"
if not defined APP for /d %%d in ("%HERE%..\dist\SigSysLab-v*-win64") do if not defined APP set "APP=%%~fd\SigSysLab.exe"
if not defined APP if exist "%HERE%..\target\release\bin\main.exe" set "APP=%HERE%..\target\release\bin\main.exe"
if not defined APP goto :noapp

if /i "%MODE%"=="url" (
  echo Board URL : "%URL%"
  exit /b 0
)

netstat -an | findstr /c:":%PORT% " | findstr /c:"LISTENING" >nul
if not errorlevel 1 goto :ready

echo Service is not running on port %PORT%; starting it minimized...
start "" /min "%APP%" serve %PORT%
set /a n=0
:wait
set /a n+=1
netstat -an | findstr /c:":%PORT% " | findstr /c:"LISTENING" >nul
if not errorlevel 1 goto :ready
if %n% GEQ 40 goto :timeout
ping -n 2 127.0.0.1 >nul
goto :wait

:timeout
echo.
echo The service did not open port %PORT% within about 80 seconds.
echo Check that SigSysLab.exe and templates run correctly, or change the port:
echo     this file /port 8788
echo.
pause
exit /b 1

:ready
if /i "%MODE%"=="start" (
  echo Service is ready on port %PORT%.
  echo Board URL : "%URL%"
  exit /b 0
)

echo SigSysLab teacher board
echo Service : http://127.0.0.1:%PORT%/  ^(running^)
echo Board   : "%URL%"
echo.
start "" "%URL%"
echo Opened in the default browser.
echo Token is %TOKEN%; students do not need it. Close the minimized service window to stop the server.
exit /b 0

:noapp
echo.
echo SigSysLab.exe not found. Looked in:
echo   %HERE%SigSysLab.exe
echo   %HERE%..\dist\SigSysLab-v*-win64\SigSysLab.exe
echo   %HERE%..\target\release\bin\main.exe
echo Unzip the green package next to this script, or build with cjpm first.
echo.
pause
exit /b 1

:help
echo SigSysLab teacher board launcher
echo.
echo   this file                     start the service if needed, open the board
echo   this file /class 2301 /exp gibbs
echo   this file /token teacher      custom token
echo   this file /port 8788          custom port
echo   this file /start              only make sure the service runs
echo   this file /url                print the board URL and exit
echo   -h or /?, use this help
echo.
echo The board pre-selects the first class with records; switch class or
echo experiment in the page. Token defaults to teacher, override with the
echo environment variable SIGSYSLAB_TOKEN on the server side.
exit /b 0
