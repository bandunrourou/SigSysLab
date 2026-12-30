@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem ============================================================
rem  SigSysLab classroom rollout - 4 steps to cover a lab room
rem  Wrapper for tools\package.ps1 and tools\deploy-classroom.ps1
rem  Messages are ASCII on purpose: a .bat with Chinese text breaks
rem  on cp936/cp65001 mismatch (same rule as packaging\start.bat).
rem ============================================================
cd /d "%~dp0.."
set "ROOT=%CD%"
set "LIST=%ROOT%\lab-machines.txt"
set "STARTFLAG="
set "DRYRUN="
set "ASKMODE=1"
set "PAUSE=0"
echo %cmdcmdline% | find /i "%~nx0" >nul && set "PAUSE=1"

:parse
if "%~1"=="" goto :afterparse
if /i "%~1"=="/?" goto :help
if /i "%~1"=="-h" goto :help
if /i "%~1"=="/help" goto :help
if /i "%~1"=="/start" (
  set "STARTFLAG=-Start"
  set "ASKMODE=0"
  shift
  goto :parse
)
if /i "%~1"=="/no-start" (
  set "ASKMODE=0"
  shift
  goto :parse
)
if /i "%~1"=="/dry" (
  set "DRYRUN=-DryRun"
  shift
  goto :parse
)
if /i "%~1"=="/yes" (
  set "PAUSE=0"
  shift
  goto :parse
)
if /i "%~1"=="/list" (
  if "%~2"=="" goto :badarg
  set "LIST=%~2"
  shift
  shift
  goto :parse
)
echo [x] unknown option: %~1
goto :help

:badarg
echo [x] /list needs a file path
goto :fail

:afterparse
where /q pwsh.exe
if errorlevel 1 (
  set "PS=powershell.exe -NoProfile -ExecutionPolicy Bypass -File"
  set "PSNAME=Windows PowerShell 5.1"
  set "PSX=powershell.exe -NoProfile -Command"
) else (
  set "PS=pwsh.exe -NoProfile -ExecutionPolicy Bypass -File"
  set "PSNAME=pwsh"
  set "PSX=pwsh.exe -NoProfile -Command"
)

set "DISTNAME="
for /f "delims=" %%d in ('%PSX% "$t=Get-Content ($env:ROOT+'\cjpm.toml') -Raw; $m=[regex]::Match($t,'(?m)^\s*version\s*=\s*\x22([^\x22]+)\x22'); if($m.Success){'SigSysLab-v'+$m.Groups[1].Value+'-win64'}"') do set "DISTNAME=%%d"
if not defined DISTNAME (
  echo [x] cannot read version from cjpm.toml
  goto :fail
)
set "VER=%DISTNAME:SigSysLab-v=%"
set "VER=%VER:-win64=%"
set "SRC=%ROOT%\dist\%DISTNAME%"

echo ============================================================
echo  SigSysLab classroom rollout  v%VER%
echo  shell : %PSNAME%
echo  source: dist\SigSysLab-v%VER%-win64
echo  list  : %LIST%
echo ============================================================
echo.

rem ---------- step 1: package ----------
echo [1/4] package
if exist "%SRC%\SigSysLab.exe" (
  echo       ready: %SRC%
) else (
  echo       not found, calling tools\package.ps1 ...
  %PS% "%ROOT%\tools\package.ps1"
  if errorlevel 1 (
    echo [x] package failed. build first:
    echo       cjpm build
    echo       pwsh -NoProfile -File tools\build_assets.ps1
    echo     and make sure CANGJIE_HOME points to the Cangjie SDK.
    goto :fail
  )
)
if not exist "%SRC%\templates" (
  echo [x] %SRC%\templates is missing - report export will return 404
  goto :fail
)
echo.

rem ---------- step 2: machine list ----------
echo [2/4] machine list
if not exist "%LIST%" (
  call :mklist
  echo       created template: %LIST%
  echo [x] edit the file, replace PC01/PC02 with real hosts, then run again.
  goto :fail
)
set /a HOSTS=0
for /f "usebackq eol=# delims=" %%h in ("%LIST%") do (
  if not "%%~h"=="" set /a HOSTS+=1
)
if %HOSTS%==0 (
  echo [x] no host in %LIST%
  goto :fail
)
echo       %HOSTS% host^(s^) queued
echo.

rem ---------- step 3: copy + verify ----------
echo [3/4] copy and SHA-256 verify
if defined STARTFLAG echo       service start is included in this pass
%PS% "%ROOT%\tools\deploy-classroom.ps1" -MachinesFile "%LIST%" %DRYRUN% %STARTFLAG%
if errorlevel 1 (
  echo.
  echo [x] at least one host does not match the source package.
  echo     open docs\deploy-report.md, fix the host, run again.
  goto :fail
)
if defined DRYRUN (
  echo       dry run complete - nothing was copied
) else (
  echo       every host matches the source package
)
echo.

rem ---------- step 4: start service ----------
if defined DRYRUN goto :done
if defined STARTFLAG goto :done
if "%ASKMODE%"=="0" goto :done
echo [4/4] start service on every host?
set "ANS="
set /p "ANS=      Y = start now, N = skip : "
if /i "%ANS%"=="Y" (
  echo       starting service, port 8771 ...
  %PS% "%ROOT%\tools\deploy-classroom.ps1" -MachinesFile "%LIST%" -Start
  if errorlevel 1 echo [!] some hosts failed to start - see docs\deploy-report.md
) else (
  echo       skipped. students can double-click the packaged start.bat instead.
)

:done
echo.
echo done.
if defined DRYRUN (
  echo   dry run only: no package copied, no report written.
) else (
  echo   report : docs\deploy-report.md
)
echo   entry  : http://^<teacher-ip^>:8771/   (get the IP from start.bat /netinfo)
if "%PAUSE%"=="1" pause
exit /b 0

:fail
echo.
echo aborted - nothing else was changed.
if "%PAUSE%"=="1" pause
exit /b 1

:help
echo.
echo  SigSysLab classroom rollout
echo.
echo  Usage: this file [options]
echo.
echo    /list ^<file^>   machine list, default lab-machines.txt in repo root
echo    /start         start service on every host during step 3
echo    /no-start      never ask about starting the service
echo    /dry           print the robocopy plan only, touch nothing
echo    /yes           never pause at the end
echo    -h or /?, use this help
echo.
echo  Four steps: package -^> machine list -^> copy+verify -^> start service
echo  Needs: administrator rights on target PCs, C$ admin share open,
echo         PowerShell on this machine (pwsh 7 or Windows PowerShell 5.1).
echo.
if "%PAUSE%"=="1" pause
exit /b 0

:mklist
> "%LIST%" (
  echo # SigSysLab classroom machine list
  echo # one host per line, hostname or IP: PC01 / 192.168.2.101
  echo # lines starting with # are ignored
  echo PC01
  echo PC02
)
goto :eof