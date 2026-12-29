<#
  SigSysLab 一键运行脚本
  ---------------------------------------------------------------
  用法（在项目根目录或任意位置）：
    .\run.ps1                  # 按需增量编译 + 启动服务 + 打开浏览器（默认 8771）
    .\run.ps1 -Port 8770      # 指定端口
    .\run.ps1 -Rebuild        # 强制重新打包 web/ 并完整编译后再启动
    .\run.ps1 -NoBrowser      # 只起服务，不自动开浏览器
    .\run.ps1 -TabMode        # 用普通浏览器标签页打开（默认是应用窗口）
    .\run.ps1 -Kiosk          # 全屏无边框（连标题栏都没有，Esc 退出）
    .\run.ps1 -Stop           # 停止正在运行的服务
  双击 run.cmd 等同于 .\run.ps1
#>
param(
  [int]$Port = 8771,
  [switch]$Rebuild,
  [switch]$NoBrowser,
  [switch]$TabMode,
  [switch]$Kiosk,
  [switch]$Stop
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe  = Join-Path $root 'target\release\bin\main.exe'
$url  = "http://127.0.0.1:$Port/"

function Write-Step($msg) { Write-Host "[SigSysLab] $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "[SigSysLab] $msg" -ForegroundColor Green }

# ---------- 打开界面：默认用 Edge/Chrome 应用窗口，去掉地址栏、标签栏、收藏栏 ----------
function Open-UI($u) {
  if ($TabMode) { Start-Process $u; return }
  $dirs = @()
  if ($env:ProgramFiles) { $dirs += $env:ProgramFiles }
  if (${env:ProgramFiles(x86)}) { $dirs += ${env:ProgramFiles(x86)} }
  if ($env:LOCALAPPDATA) { $dirs += $env:LOCALAPPDATA }
  $browsers = @()
  foreach ($d in $dirs) {
    $browsers += (Join-Path $d 'Microsoft\Edge\Application\msedge.exe')
    $browsers += (Join-Path $d 'Google\Chrome\Application\chrome.exe')
  }
  foreach ($b in $browsers) {
    if (Test-Path -LiteralPath $b) {
      try {
        if ($Kiosk) {
          $prof = Join-Path $env:TEMP 'sigsyslab-kiosk'
          if ($b -like '*msedge.exe') { $arg = @("--kiosk", $u, "--user-data-dir=$prof", "--no-first-run", "--edge-kiosk-type=fullscreen") }
          else { $arg = @("--kiosk", $u, "--user-data-dir=$prof", "--no-first-run", "--start-fullscreen") }
          Start-Process -FilePath $b -ArgumentList $arg
          Write-Ok "已全屏启动（无标题栏 / 无收藏栏；Alt+F4 或关闭窗口即退出）"
        } else {
          Start-Process -FilePath $b -ArgumentList "--app=$u", "--window-size=1440,900"
          Write-Ok "已用应用窗口打开（无地址栏 / 标签栏 / 收藏栏）"
        }
        return
      } catch { }
    }
  }
  Start-Process $u
  Write-Host "[SigSysLab] 未找到 Edge/Chrome，已用默认浏览器打开；也可在浏览器菜单里「安装应用」获得无边框窗口。" -ForegroundColor Yellow
}
# ---------- 停止 ----------
if ($Stop) {
  $p = Get-Process main -ErrorAction SilentlyContinue
  if ($p) { $p | Stop-Process -Force; Write-Ok "已停止 main.exe（PID $($p.Id -join ',')）" }
  else { Write-Host "[SigSysLab] 没有正在运行的 main.exe" }
  return
}

# ---------- 是否已有服务在跑 ----------
$running = Get-Process main -ErrorAction SilentlyContinue
if ($running -and -not $Rebuild) {
  try {
    $probe = Invoke-WebRequest -Uri "${url}api?exp=catalog" -TimeoutSec 3 -UseBasicParsing
    if ($probe.StatusCode -eq 200) {
      Write-Ok "检测到服务已在运行：$url （PID $($running.Id -join ',')）"
      if (-not $NoBrowser) { Open-UI $url }
      Write-Host "[SigSysLab] 如需重新编译，请执行： .\run.ps1 -Rebuild"
      return
    }
  } catch { }
  Write-Step "端口上有旧进程但无响应，重启服务…"
  $running | Stop-Process -Force
  Start-Sleep -Milliseconds 500
}

# ---------- 判断是否需要编译 ----------
$needBuild = $Rebuild -or (-not (Test-Path $exe))
if (-not $needBuild) {
  $exeTime = (Get-Item $exe).LastWriteTimeUtc
  $newer = @()
  $newer += Get-ChildItem -Path (Join-Path $root 'src') -Filter *.cj -Recurse -ErrorAction SilentlyContinue
  $newer += Get-ChildItem -Path (Join-Path $root 'web') -Recurse -File -ErrorAction SilentlyContinue
  $newer += Get-ChildItem -Path (Join-Path $root 'cjpm.toml') -ErrorAction SilentlyContinue
  if (($newer | Where-Object { $_.LastWriteTimeUtc -gt $exeTime }).Count -gt 0) {
    Write-Step "检测到 src/ 或 web/ 有改动，需要重新编译"
    $needBuild = $true
  }
}

if ($needBuild) {
  if (-not (Get-Command cjpm -ErrorAction SilentlyContinue)) {
    throw "找不到 cjpm（仓颉包管理器），请先把仓颉工具链加入 PATH，或用已编译好的 $exe 启动。"
  }
  Get-Process main -ErrorAction SilentlyContinue | Stop-Process -Force
  Write-Step "1/4 打包前端资源 web/ → src/web_assets.cj"
  & (Join-Path $root 'tools\build_assets.ps1') | Select-Object -First 1
  Write-Step "2/4 编译仓颉内核（增量）"
  Push-Location $root
  try {
    $out = & cjpm build 2>&1
    if ($out -match 'cjpm build success') { Write-Ok 'cjpm build success' }
    else { $out | Select-Object -Last 15; throw 'cjpm build 失败' }
  } finally { Pop-Location }
} else {
  Write-Step "未检测到源码改动，直接使用已编译的 main.exe"
}

if (-not (Test-Path $exe)) { throw "找不到可执行文件：$exe" }

# ---------- 启动 ----------
Get-Process main -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 400
Write-Step "启动服务 :$Port"
Start-Process -FilePath $exe -ArgumentList 'serve', "$Port" -WorkingDirectory (Split-Path -Parent $exe) -WindowStyle Hidden

$ok = $false
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Milliseconds 500
  try {
    $r = Invoke-WebRequest -Uri "${url}api?exp=catalog" -TimeoutSec 2 -UseBasicParsing
    if ($r.StatusCode -eq 200) { $ok = $true; break }
  } catch { }
}
if (-not $ok) {
  Write-Host "[SigSysLab] 服务启动失败，以下是 main.exe 的直接输出：" -ForegroundColor Red
  & $exe serve $Port
  throw '服务未在 15 秒内响应'
}

Write-Ok "服务就绪：$url"
Write-Host ""
Write-Host "  总览      $url" -NoNewline; Write-Host "?page=home"
Write-Host "  讲义      $url" -NoNewline; Write-Host "?exp=fourier&page=doc"
Write-Host "  仿真台    $url" -NoNewline; Write-Host "?exp=state&page=sim&step=3"
Write-Host ""
Write-Host "  停止服务： .\run.ps1 -Stop    重新编译启动： .\run.ps1 -Rebuild"
Write-Host "  无边框窗口：默认应用模式（想用普通标签页请加 -TabMode）"
if (-not $NoBrowser) { Open-UI $url }
