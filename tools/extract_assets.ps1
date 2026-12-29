param(
  [string]$Src = "D:\wbSpace\SigSysLab\src\web_assets.cj",
  [string]$Out = "D:\wbSpace\SigSysLab\tools\_extracted"
)

$text = Get-Content -LiteralPath $Src -Raw
$map = @{ 'INDEX_HTML' = 'index.html'; 'STYLE_CSS' = 'style.css'; 'APP_JS' = 'app.js';
          'MANIFEST' = 'manifest.webmanifest'; 'SW_JS' = 'sw.js';
          'ICON_192' = 'icon-192.png'; 'ICON_512' = 'icon-512.png' }
New-Item -ItemType Directory -Force -Path $Out | Out-Null

$decls = [regex]::Matches($text, 'public let ASSET_([A-Z0-9_]+): String =')
for ($k = 0; $k -lt $decls.Count; $k++) {
  $name = $decls[$k].Groups[1].Value
  $from = $decls[$k].Index + $decls[$k].Length
  $to = if ($k + 1 -lt $decls.Count) { $decls[$k + 1].Index } else { $text.Length }
  $region = $text.Substring($from, $to - $from)
  # 最后一个声明可能后面还有 public func，截到第一个 public func / public let 处
  $stop = $region.IndexOf('public func')
  if ($stop -ge 0) { $region = $region.Substring(0, $stop) }
  $chunks = [regex]::Matches($region, '"([A-Za-z0-9+/=]+)"')
  $b64 = ($chunks | ForEach-Object { $_.Groups[1].Value }) -join ''
  $file = if ($map.ContainsKey($name)) { $map[$name] } else { $name.ToLower() }
  try {
    $bytes = [Convert]::FromBase64String($b64)
    [IO.File]::WriteAllBytes((Join-Path $Out $file), $bytes)
    Write-Output ("{0} -> {1} ({2} bytes, {3} chunks)" -f $name, $file, $bytes.Length, $chunks.Count)
  } catch {
    Write-Output ("{0}: FAILED ({1} chars) {2}" -f $name, $b64.Length, $_.Exception.Message)
  }
}
