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
    pwsh -NoProfile -File tools\package.ps1                 # 完整打包
    pwsh -NoProfile -File tools\package.ps1 -SkipZip        # 只出目录（调试用）
    pwsh -NoProfile -File tools\package.ps1 -KeepOld        # 保留旧的 dist 版本目录
#>
[CmdletBinding()]
param(
  [switch]$SkipZip,
  [switch]$KeepOld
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
$outDir = Join-Path $distRoot $name
Write-Step "打包 $name"

# 2. 检查构建产物
$exe = Join-Path $root 'target\release\bin\main.exe'
$rtDir = Join-Path $env:CANGJIE_HOME 'runtime\lib\windows_x86_64_cjnative'
if (-not (Test-Path -LiteralPath $rtDir)) { throw "找不到仓颉运行库目录：$rtDir（先设置 CANGJIE_HOME）" }
foreach ($f in @($exe, (Join-Path $rtDir 'libcangjie-runtime.dll'),
                 (Join-Path $rtDir 'libboundscheck.dll'),
                 (Join-Path $root 'build\templates'), (Join-Path $root 'packaging\启动.bat'),
                 (Join-Path $root 'packaging\使用说明.txt'), (Join-Path $root 'LICENSE'))) {
  if (-not (Test-Path -LiteralPath $f)) { throw "缺少打包输入：$f（先跑 cjpm build 与 tools\build_assets.ps1）" }
}
$sigpkg = @(Get-ChildItem (Join-Path $root 'build\templates') -Filter *.sigpkg)
if ($sigpkg.Count -ne 9) { throw "build\templates 里应有 9 份 .sigpkg，实际 $($sigpkg.Count)" }

# 3. 重建目录（默认清掉同名旧目录；-KeepOld 保留其它版本目录）
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
New-Item -ItemType Directory -Path $outDir | Out-Null
if (-not $KeepOld) {
  Get-ChildItem $distRoot -Directory -Filter 'SigSysLab-v*-win64' |
    Where-Object { $_.Name -ne $name } | ForEach-Object {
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

# 启动.bat：纯 ASCII + CRLF；使用说明.txt：UTF-8 无 BOM + CRLF；两者都把 @VERSION@ 换成实际版本
$bat = [IO.File]::ReadAllText((Join-Path $root 'packaging\启动.bat')).Replace('@VERSION@', $ver)
$bat = ($bat -replace "`r`n", "`n") -replace "`n", "`r`n"
[IO.File]::WriteAllText((Join-Path $outDir '启动.bat'), $bat, (New-Object System.Text.ASCIIEncoding))

$readme = [IO.File]::ReadAllText((Join-Path $root 'packaging\使用说明.txt')).Replace('@VERSION@', $ver)
$readme = ($readme -replace "`r`n", "`n") -replace "`n", "`r`n"
[IO.File]::WriteAllText((Join-Path $outDir '使用说明.txt'), $readme, (New-Object System.Text.UTF8Encoding($false)))

# 5. 自检：9 份模板、1 个 exe、2 个 dll、bat 全 ASCII
$files = @(Get-ChildItem $outDir -Recurse -File)
$exeCount = @($files | Where-Object { $_.Extension -eq '.exe' }).Count
$dllCount = @($files | Where-Object { $_.Extension -eq '.dll' }).Count
$tplCount = @(Get-ChildItem (Join-Path $outDir 'templates') -Filter *.sigpkg).Count
if ($exeCount -ne 1) { throw "绿色包应有 1 个 exe，实际 $exeCount" }
if ($dllCount -ne 2) { throw "绿色包应有 2 个 dll，实际 $dllCount" }
if ($tplCount -ne 9) { throw "绿色包应有 9 份 .sigpkg，实际 $tplCount" }
$batBytes = [IO.File]::ReadAllBytes((Join-Path $outDir '启动.bat'))
if (@($batBytes | Where-Object { $_ -gt 127 }).Count -ne 0) { throw '启动.bat 含非 ASCII 字节' }
if (-not [IO.File]::ReadAllText((Join-Path $outDir '启动.bat')).Contains("v$ver")) { throw '启动.bat 版本号未替换' }

# 6. SHA-256 清单
$lines = @("# SigSysLab v$ver win64 - SHA256SUMS", "# 生成时间：" + (Get-Date -Format 'yyyy-MM-dd HH:mm'), '')
foreach ($f in ($files | Sort-Object FullName)) {
  $rel = $f.FullName.Substring($outDir.Length).TrimStart('\') -replace '\\', '/'
  $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
  $lines += "$h  $rel"
}
[IO.File]::WriteAllText((Join-Path $distRoot 'SHA256SUMS.txt'), (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
Write-Step "SHA256SUMS.txt 写入 $($files.Count) 条"

# 7. 压缩包
$zip = Join-Path $distRoot "$name.zip"
if (-not $SkipZip) {
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
  Compress-Archive -Path (Join-Path $outDir '*') -DestinationPath $zip -CompressionLevel Optimal
  $zipHash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
  $zipSize = (Get-Item -LiteralPath $zip).Length
  Add-Content -LiteralPath (Join-Path $distRoot 'SHA256SUMS.txt') -Value ("$zipHash  $name.zip") -Encoding utf8
  Write-Step "压缩包 $name.zip  $zipSize 字节  SHA-256 $zipHash"
}

$totalKb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1KB, 1)
Write-Step "完成：$outDir（$($files.Count) 个文件，$totalKb KB）"
$files | Sort-Object FullName | ForEach-Object { '  {0,-28} {1,10} B' -f $_.Name, $_.Length }
