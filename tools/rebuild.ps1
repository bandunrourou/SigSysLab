param([int]$Port = 8771)
$ErrorActionPreference = 'Stop'
$root = 'D:\wbSpace\SigSysLab'
Get-Process main -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 500
& "$root\tools\build_assets.ps1" | Select-Object -First 1
Push-Location $root
try {
  $out = & cjpm build 2>&1
  if ($out -match 'cjpm build success') { Write-Output 'cjpm build success' }
  else { $out | Select-Object -Last 12; throw 'build failed' }
} finally { Pop-Location }
Start-Process -FilePath "$root\target\release\bin\main.exe" -ArgumentList 'serve', "$Port" -WorkingDirectory "$root\target\release\bin" -WindowStyle Hidden
Start-Sleep -Seconds 2
$code = (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/" -TimeoutSec 5).StatusCode
Write-Output "server http $code on :$Port"
