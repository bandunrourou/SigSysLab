<#
  打包 SigSysLab 绿色版（M3-3）

  产出：
    dist/SigSysLab-v<版本>-win64/          绿色包目录（免安装，双击 启动.bat 即用）
    dist/SigSysLab-v<版本>-win64.zip      同名压缩包
    dist/SHA256SUMS.txt                    各文件 SHA-256 清单

  版本号取自 cjpm.toml 的 version 字段，目录与压缩包名自动跟随。
  组成：target/release/bin/main.exe（改名 SigSysLab.exe）+ 两个运行时 DLL + LICENSE
        + packaging/启动.bat + packaging/使用说明.txt + build/templates/*.sigpkg

  用法：
    pwsh -NoProfile -File tools\package.ps1                 # 完整打包（启动.bat 默认全屏）
    pwsh -NoProfile -File tools\package.ps1 -TitleBar       # 额外再出一份「带标题栏」变体包
    pwsh -NoProfile -File tools\package.ps1 -SkipZip        # 只出目录（调试用）
    pwsh -NoProfile -File tools\package.ps1 -KeepOld        # 保留旧的 dist 版本目录

  -TitleBar 变体：dist/SigSysLab-v<版本>-win64-titlebar/ 与同名 zip，
  两份包的差异只在 启动.bat 的默认窗口模式（window = 有标题栏的应用窗口，
  不带地址栏、不占全屏；包内仍可用 /full 切回全屏），代码与模板完全一致。
#>
[CmdletBinding()]
param(
  [switch]$SkipZip,
  [switch]$KeepOld,
  [switch]$TitleBar
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Write-Step($text) { Write-Host "== $text" }

# 1. 读版本号
$toml = Get-Content (Join-Path $root 'cjpm.toml') -Raw
$m = [regex]::Match($toml, '(?m)^\s*version\s*=\s*"([^"]+)"')
if (-not $m.Success) { throw 'cjpm.toml 里找不到 version' }
$ver = $m.Groups[1].Value
$name = "SigSysLab-v$ver-win64"
$distRoot = Join-Path $root 'dist'

# 2. 检查构建产物（两个包共用同一批输入）
$exe = Join-Path $root 'target\release\bin\main.exe'
$rtDir = Join-Path $env:CANGJIE_HOME 'runtime\lib\windows_x86_64_cjnative'
if (-not (Test-Path -LiteralPath $rtDir)) { throw "找不到仓颉运行库目录：$rtDir（先设置 CANGJIE_HOME）" }
foreach ($f in @($exe, (Join-Path $rtDir 'libcangjie-runtime.dll'),
                 (Join-Path $rtDir 'libboundscheck.dll'),
                 (Join-Path $root 'build\templates'), (Join-Path $root 'packaging\启动.bat'),
                 (Join-Path $root 'packaging\使用说明.txt'), (Join-Path $root 'tools\教师看板.bat'),
                 (Join-Path $root 'LICENSE'))) {
  if (-not (Test-Path -LiteralPath $f)) { throw "缺少打包输入：$f（先跑 cjpm build 与 tools\build_assets.ps1）" }
}
$sigpkg = @(Get-ChildItem (Join-Path $root 'build\templates') -Filter *.sigpkg)
if ($sigpkg.Count -ne 9) { throw "build\templates 里应有 9 份 .sigpkg，实际 $($sigpkg.Count)" }

function Build-Package {
  param(
    [string]$Suffix,
    [string]$DefaultMode,
    [string]$SumsFile,
    [string]$ReadmeNote
  )

  $dirName = "$name$Suffix"
  $outDir = Join-Path $distRoot $dirName
  Write-Step "打包 $dirName（启动默认 $DefaultMode）"

  # 3. 重建目录（默认清掉同名旧目录；-KeepOld 保留其它版本目录）
  if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
  New-Item -ItemType Directory -Path $outDir | Out-Null
  if (-not $KeepOld) {
    $keep = @($name, "$name-titlebar")
    Get-ChildItem $distRoot -Directory -Filter "SigSysLab-v*-win64*" |
      Where-Object { $keep -notcontains $_.Name } | ForEach-Object {
        Write-Step "清理旧版本目录 $($_.Name)"
        Remove-Item -LiteralPath $_.FullName -Recurse -Force
      }
  }

  # 4. 铺文件
  Copy-Item -LiteralPath $exe -Destination (Join-Path $outDir 'SigSysLab.exe')
  Copy-Item -LiteralPath (Join-Path $rtDir 'libcangjie-runtime.dll') -Destination $outDir
  Copy-Item -LiteralPath (Join-Path $rtDir 'libboundscheck.dll') -Destination $outDir
  Copy-Item -LiteralPath (Join-Path $root 'LICENSE') -Destination $outDir
  New-Item -ItemType Directory -Path (Join-Path $outDir 'templates') | Out-Null
  foreach ($p in $sigpkg) { Copy-Item -LiteralPath $p.FullName -Destination (Join-Path $outDir 'templates') }

  # 启动.bat：纯 ASCII + CRLF；@VERSION@ 与 @DEFAULT_MODE@ 都在打包时替换
  $bat = [IO.File]::ReadAllText((Join-Path $root 'packaging\启动.bat')).
    Replace('@VERSION@', $ver).Replace('@DEFAULT_MODE@', $DefaultMode)
  $bat = ($bat -replace "`r`n", "`n") -replace "`n", "`r`n"
  [IO.File]::WriteAllText((Join-Path $outDir '启动.bat'), $bat, (New-Object System.Text.ASCIIEncoding))

  $readme = [IO.File]::ReadAllText((Join-Path $root 'packaging\使用说明.txt')).Replace('@VERSION@', $ver)
  $readme = ($readme -replace "`r`n", "`n") -replace "`n", "`r`n"
  if ($ReadmeNote) { $readme = $readme + ($ReadmeNote -replace "`r`n", "`n") + "`r`n" }
  [IO.File]::WriteAllText((Join-Path $outDir '使用说明.txt'), $readme, (New-Object System.Text.UTF8Encoding($false)))

  # 教师看板.bat：与 tools\ 下同一份，纯 ASCII + CRLF，一键进教师面板
  $teach = [IO.File]::ReadAllText((Join-Path $root 'tools\教师看板.bat'))
  $teach = ($teach -replace "`r`n", "`n") -replace "`n", "`r`n"
  [IO.File]::WriteAllText((Join-Path $outDir '教师看板.bat'), $teach, (New-Object System.Text.ASCIIEncoding))

  # 5. 自检：9 份模板、1 个 exe、2 个 dll、bat 全 ASCII 且占位符已替换
  $files = @(Get-ChildItem $outDir -Recurse -File)
  $exeCount = @($files | Where-Object { $_.Extension -eq '.exe' }).Count
  $dllCount = @($files | Where-Object { $_.Extension -eq '.dll' }).Count
  $tplCount = @(Get-ChildItem (Join-Path $outDir 'templates') -Filter *.sigpkg).Count
  if ($exeCount -ne 1) { throw "绿色包应有 1 个 exe，实际 $exeCount" }
  if ($dllCount -ne 2) { throw "绿色包应有 2 个 dll，实际 $dllCount" }
  if ($tplCount -ne 9) { throw "绿色包应有 9 份 .sigpkg，实际 $tplCount" }
  $batPath = Join-Path $outDir '启动.bat'
  $batBytes = [IO.File]::ReadAllBytes($batPath)
  if (@($batBytes | Where-Object { $_ -gt 127 }).Count -ne 0) { throw '启动.bat 含非 ASCII 字节' }
  $batText = [IO.File]::ReadAllText($batPath)
  if (-not $batText.Contains("v$ver")) { throw '启动.bat 版本号未替换' }
  if ($batText.Contains('@VERSION@') -or $batText.Contains('@DEFAULT_MODE@')) { throw '启动.bat 还有未替换的 @占位符' }
  if (-not $batText.Contains("set `"MODE=$DefaultMode`"")) { throw "启动.bat 默认模式不是 $DefaultMode" }

  $teachPath = Join-Path $outDir '教师看板.bat'
  $teachBytes = [IO.File]::ReadAllBytes($teachPath)
  if (@($teachBytes | Where-Object { $_ -gt 127 }).Count -ne 0) { throw '教师看板.bat 含非 ASCII 字节' }
  if (-not [IO.File]::ReadAllText($teachPath).Contains('page=teacher')) { throw '教师看板.bat 未指向教师看板' }

  # 6. SHA-256 清单
  $lines = @("# $dirName - SHA256SUMS", "# 生成时间：" + (Get-Date -Format 'yyyy-MM-dd HH:mm'), '')
  foreach ($f in ($files | Sort-Object FullName)) {
    $rel = $f.FullName.Substring($outDir.Length).TrimStart('\') -replace '\\', '/'
    $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
    $lines += "$h  $rel"
  }
  $sumsPath = Join-Path $distRoot $SumsFile
  [IO.File]::WriteAllText($sumsPath, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
  Write-Step "$SumsFile 写入 $($files.Count) 条"

  # 7. 压缩包
  $zip = Join-Path $distRoot "$dirName.zip"
  if (-not $SkipZip) {
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    Compress-Archive -Path (Join-Path $outDir '*') -DestinationPath $zip -CompressionLevel Optimal
    $zipHash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    $zipSize = (Get-Item -LiteralPath $zip).Length
    Add-Content -LiteralPath $sumsPath -Value ("$zipHash  $dirName.zip") -Encoding utf8
    Write-Step "压缩包 $dirName.zip  $zipSize 字节  SHA-256 $zipHash"
  }

  $totalKb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1KB, 1)
  Write-Step "完成：$outDir（$($files.Count) 个文件，$totalKb KB）"
  $files | Sort-Object FullName | ForEach-Object { Write-Host ('  {0,-28} {1,10} B' -f $_.Name, $_.Length) }

  [pscustomobject]@{ Dir = $outDir; Zip = $zip; Files = $files.Count; Mode = $DefaultMode }
}

$built = @()
$built += Build-Package -Suffix '' -DefaultMode 'fullscreen' -SumsFile 'SHA256SUMS.txt' -ReadmeNote ''
if ($TitleBar) {
  $note = "`r`n附：本包为「带标题栏」变体`r`n  双击 启动.bat 后打开独立应用窗口：有标题栏、无地址栏、无标签栏，不占全屏。`r`n  需要无边栏全屏时运行：启动.bat /full；只想普通浏览器标签页运行：启动.bat /tab。"
  $built += Build-Package -Suffix '-titlebar' -DefaultMode 'window' -SumsFile 'SHA256SUMS-titlebar.txt' -ReadmeNote $note
}
Write-Step ("本轮产出：" + (($built | ForEach-Object { (Split-Path $_.Dir -Leaf) + '(' + $_.Mode + ')' }) -join '、'))
