# HTTP 层并发压测（M3-1 配套）：用系统自带 curl 的 --parallel 打 40 / 80 并发
#   pwsh -NoProfile -File tools\bench_http.ps1 [-Port 8771] [-Concurrency 40,80] [-Requests 200] [-Exp fourier]
# 说明：这是开发期工具（spec §15.2），不进交付包；引擎侧分位由 `main.exe bench` 给出（纯仓颉实现）。
param(
  [int]$Port = 8771,
  [string]$Concurrency = '40,80',
  [int]$Requests = 200,
  [string]$Exp = 'fourier',
  [string]$Query = 'f=n=2048&win=hann',
  [string]$Out = 'docs/perf-http.md'
)
$ErrorActionPreference = 'Stop'
$base = "http://127.0.0.1:$Port/api?exp=$Exp&$Query"
$probe = & curl.exe -s -o NUL -w "%{http_code}" $base
if ($probe -notmatch '^200') { throw "服务不可达或返回 $probe：请先 main.exe serve $Port" }

function pct($sorted, $p) {
  if ($sorted.Count -eq 0) { return 0 }
  $i = [Math]::Ceiling($p * $sorted.Count) - 1
  if ($i -lt 0) { $i = 0 }
  if ($i -gt $sorted.Count - 1) { $i = $sorted.Count - 1 }
  return $sorted[$i]
}

$levels = @($Concurrency -split ',' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })
if ($levels.Count -eq 0) { $levels = @(40) }
$rows = @()
foreach ($c in $levels) {
  $curlArgs = @('-s', '-w', "%{time_total}\n", '--parallel', '--parallel-max', "$c")
  for ($i = 0; $i -lt $Requests; $i++) { $curlArgs += @('-o', 'NUL', $base) }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $times = & curl.exe @curlArgs
  $sw.Stop()
  $ms = @($times | Where-Object { $_ -match '^\d' } | ForEach-Object { [double]$_ * 1000 } | Sort-Object)
  if ($ms.Count -eq 0) { throw "并发 $c 没有拿到任何计时结果" }
  $rows += [pscustomobject]@{
    Concurrency = $c
    Requests    = $ms.Count
    WallMs      = [Math]::Round($sw.Elapsed.TotalMilliseconds, 1)
    P50         = [Math]::Round((pct $ms 0.50), 1)
    P95         = [Math]::Round((pct $ms 0.95), 1)
    P99         = [Math]::Round((pct $ms 0.99), 1)
    Max         = [Math]::Round($ms[$ms.Count - 1], 1)
    Throughput  = [Math]::Round($ms.Count / $sw.Elapsed.TotalSeconds, 1)
  }
}

$now = Get-Date -Format 'yyyy-MM-dd HH:mm'
$lines = @(
  '# HTTP 并发压测记录（M3-1）',
  '',
  "采集时间：$now　主机：$env:COMPUTERNAME（$([Environment]::ProcessorCount) 逻辑核）",
  '',
  "接口：``GET /api?exp=$Exp&$Query``　请求数：$Requests / 档　工具：curl --parallel（系统自带）",
  '',
  '| 并发 | 请求数 | 墙钟(ms) | P50(ms) | P95(ms) | P99(ms) | 最大(ms) | 吞吐(req/s) |',
  '| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |'
)
foreach ($r in $rows) {
  $lines += "| $($r.Concurrency) | $($r.Requests) | $($r.WallMs) | $($r.P50) | $($r.P95) | $($r.P99) | $($r.Max) | $($r.Throughput) |"
}
$lines += @(
  '',
  '口径：单次请求 = 一次 ``runExperiment`` 全链路（n=2048 FFT + 序列/指标组装）；',
  'P95 ≤ 800ms 为 spec §3 M3-1 的通过线，超过则必须给出优化方案。'
)
[IO.File]::WriteAllText((Join-Path (Get-Location) $Out), (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
$rows | Format-Table -AutoSize
"已写入 $Out"
