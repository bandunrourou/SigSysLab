<#
  机房批量分发 SigSysLab（M3-3）

  把绿色包镜像到多台机器，逐机核对 SHA-256，可选让每台机器起服务。

  前置：
    * 目标机开启 C$ 管理共享（默认开启），当前账号对目标机有管理员权限（域账号或同名管理员）；
      若只共享目录，用 -RemoteRoot 'LabShare\SigSysLab' 指向可写共享的子路径。
    * 分发前先用 tools\package.ps1 生成 dist\SigSysLab-v<版本>-win64 与 dist\SHA256SUMS.txt。

  用法：
    pwsh -NoProfile -File tools\deploy-classroom.ps1 -MachinesFile lab.csv
    pwsh -NoProfile -File tools\deploy-classroom.ps1 -Machines PC01,PC02 -Start
    pwsh -NoProfile -File tools\deploy-classroom.ps1 -Machines PC01 -WhatIf
    pwsh -NoProfile -File tools\deploy-classroom.ps1 -Machines PC01 -DryRun

  机器清单：一行一台，写主机名或 IP；# 开头为注释；空行忽略。
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [string[]]$Machines,
  [string]$MachinesFile,
  [string]$Source,
  [string]$RemoteRoot = 'C$\SigSysLab',
  [int]$Port = 8771,
  [switch]$Start,
  [switch]$DryRun,
  [string]$Report = 'docs\deploy-report.md'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Write-Step($text) { Write-Host "== $text" }

# 1. 机器清单
$list = @()
if ($Machines) { $list += $Machines }
if ($MachinesFile) {
  $path = if ([IO.Path]::IsPathRooted($MachinesFile)) { $MachinesFile } else { Join-Path $root $MachinesFile }
  if (-not (Test-Path -LiteralPath $path)) { throw "机器清单不存在：$path" }
  foreach ($line in (Get-Content -LiteralPath $path)) {
    $t = $line.Trim()
    if ($t -eq '' -or $t.StartsWith('#')) { continue }
    $list += ($t -split '[,;\s]+')[0]
  }
}
$list = @($list | Where-Object { $_ } | Select-Object -Unique)
if ($list.Count -eq 0) { throw '没有目标机器：用 -Machines 或 -MachinesFile 指定' }

# 2. 源目录
if (-not $Source) {
  $toml = Get-Content (Join-Path $root 'cjpm.toml') -Raw
  $ver = [regex]::Match($toml, '(?m)^\s*version\s*=\s*"([^"]+)"').Groups[1].Value
  $Source = "dist\SigSysLab-v$ver-win64"
}
$srcDir = if ([IO.Path]::IsPathRooted($Source)) { $Source } else { Join-Path $root $Source }
if (-not (Test-Path -LiteralPath $srcDir)) { throw "源目录不存在：$srcDir（先跑 tools\package.ps1）" }
$srcDir = (Resolve-Path -LiteralPath $srcDir).Path
$ver2 = Split-Path $srcDir -Leaf
Write-Step "源：$srcDir"
Write-Step "目标：$($list.Count) 台 → \\<主机>\$RemoteRoot"

# 3. 源侧基线哈希（与 package.ps1 产出的清单同源）
$baseline = @{}
foreach ($f in (Get-ChildItem $srcDir -Recurse -File)) {
  $rel = $f.FullName.Substring($srcDir.Length).TrimStart('\')
  $baseline[$rel] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
}
Write-Step "基线 $($baseline.Count) 个文件"

if ($DryRun) {
  Write-Host '  [DryRun] 将执行：'
  foreach ($m in $list) { Write-Host "  robocopy `"$srcDir`" `"\\$m\$RemoteRoot`" /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS" }
  return
}

# 4. 逐机分发 + 校验
$results = @()
foreach ($m in $list) {
  $dest = "\\$m\$RemoteRoot"
  $row = [pscustomobject]@{ host = $m; copy = '失败'; hash = '未校验'; files = 0; note = '' }
  Write-Step "→ $m"
  try {
    if ($WhatIfPreference) {
      $row.copy = 'WhatIf'
    } else {
      $rc = Start-Process -FilePath 'robocopy.exe' -ArgumentList @($srcDir, $dest, '/MIR', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS') -Wait -PassThru -NoNewWindow
      # robocopy: 0-7 为成功码（1=有复制，0=无变化）
      if ($rc.ExitCode -ge 8) { throw "robocopy 退出码 $($rc.ExitCode)" }
      $row.copy = if ($rc.ExitCode -eq 0) { '无变化' } else { '已复制' }
    }
    # 逐文件核对
    $bad = @()
    $miss = @()
    foreach ($rel in $baseline.Keys) {
      $remote = Join-Path $dest $rel
      if (-not (Test-Path -LiteralPath $remote)) { $miss += $rel; continue }
      $h = (Get-FileHash -LiteralPath $remote -Algorithm SHA256).Hash.ToLower()
      if ($h -ne $baseline[$rel]) { $bad += $rel }
    }
    $row.files = $baseline.Count - $miss.Count - $bad.Count
    if ($miss.Count -gt 0 -or $bad.Count -gt 0) {
      $row.hash = '不一致'
      $row.note = ('缺 {0} 个，哈希不符 {1} 个' -f $miss.Count, $bad.Count)
    } else {
      $row.hash = '一致'
    }
    # 可选起服务
    if ($Start -and -not $WhatIfPreference) {
      try {
        Invoke-Command -ComputerName $m -ErrorAction Stop -ScriptBlock {
          param($dir, $port)
          $exe = Join-Path $dir 'SigSysLab.exe'
          if (-not (Get-Process SigSysLab -ErrorAction SilentlyContinue)) {
            Start-Process -FilePath $exe -ArgumentList 'serve', $port -WorkingDirectory $dir -WindowStyle Hidden
          }
        } -ArgumentList "C:\SigSysLab", $Port | Out-Null
        $row.note = ($row.note + ' 已起服务').Trim()
      } catch {
        $row.note = ($row.note + ' 起服务失败：' + $_.Exception.Message).Trim()
      }
    }
  } catch {
    $row.note = $_.Exception.Message
  }
  $results += $row
}

# 5. 汇总与报告
$results | Format-Table -AutoSize
$okCount = @($results | Where-Object { $_.hash -eq '一致' }).Count
$lines = @(
  '# 机房分发核对报告（M3-3）',
  '',
  ("生成时间：" + (Get-Date -Format 'yyyy-MM-dd HH:mm') + "　源：``$ver2``　目标根：``$RemoteRoot``　端口：$Port"),
  '',
  '| 主机 | 复制 | 校验 | 一致文件数 | 备注 |',
  '| --- | --- | --- | ---: | --- |'
)
foreach ($r in $results) { $lines += "| $($r.host) | $($r.copy) | $($r.hash) | $($r.files) | $($r.note) |" }
$lines += ''
$lines += "**结论：$okCount / $($results.Count) 台与源包 SHA-256 完全一致。**"
[IO.File]::WriteAllText((Join-Path $root $Report), (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
Write-Step "报告：$Report"
if ($okCount -ne $results.Count) { exit 1 }
