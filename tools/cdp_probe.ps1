# 用 CDP 在页面里执行 JS 并打印结果：cdp_probe.ps1 -Url <url> -Js "<expression>" [-Width 1440] [-Height 900]
param(
  [Parameter(Mandatory=$true)][string]$Url,
  [Parameter(Mandatory=$true)][string]$Js,
  [int]$Width = 1440,
  [int]$Height = 900,
  [int]$WaitMs = 1600
)
$ErrorActionPreference = 'Stop'
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$port = 0
for ($i = 0; $i -lt 30; $i++) {
  $cand = 9230 + (Get-Random -Maximum 60)
  if (-not (Get-NetTCPConnection -LocalPort $cand -State Listen -ErrorAction SilentlyContinue)) { $port = $cand; break }
}
if ($port -eq 0) { Write-Output 'NO-FREE-CDP-PORT'; exit 1 }
$prof = Join-Path $env:TEMP ('sigcdp-' + [guid]::NewGuid().ToString('N'))
$proc = Start-Process $edge -ArgumentList @(
  "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run", "--user-data-dir=$prof",
  "--remote-debugging-port=$port", "--window-size=$Width,$Height", $Url
) -PassThru
Start-Sleep -Seconds 4

$targets = Invoke-RestMethod "http://127.0.0.1:$port/json"
$page = $targets | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
$ws = [System.Net.WebSockets.ClientWebSocket]::new()
$ws.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).Wait()

$script:cdpId = 0
function Invoke-Cdp([string]$method, $params) {
  $script:cdpId++
  $msg = @{ id = $script:cdpId; method = $method; params = $params } | ConvertTo-Json -Depth 12 -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($msg)
  $ws.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).Wait()
  while ($true) {
    $sb = New-Object System.Text.StringBuilder
    do {
      $buf = New-Object byte[] 131072
      $r = $ws.ReceiveAsync([ArraySegment[byte]]::new($buf), [Threading.CancellationToken]::None).Result
      [void]$sb.Append([Text.Encoding]::UTF8.GetString($buf, 0, $r.Count))
    } while (-not $r.EndOfMessage)
    $obj = $sb.ToString() | ConvertFrom-Json
    if ($obj.id -eq $script:cdpId) { return $obj }
  }
}

Invoke-Cdp "Page.navigate" @{ url = $Url } | Out-Null
Start-Sleep -Milliseconds 900
Invoke-Cdp "Emulation.setDeviceMetricsOverride" @{ width = $Width; height = $Height; deviceScaleFactor = 1; mobile = $false } | Out-Null
Start-Sleep -Milliseconds $WaitMs

$res = Invoke-Cdp "Runtime.evaluate" @{ expression = $Js; returnByValue = $true; awaitPromise = $true }
if ($res.result.exceptionDetails) { Write-Output ("EXCEPTION: " + $res.result.exceptionDetails.text) }
else { Write-Output ($res.result.result.value | ConvertTo-Json -Depth 8) }

$ws.Dispose()
$proc | Stop-Process -Force
try { Remove-Item $prof -Recurse -Force -ErrorAction SilentlyContinue } catch { }
