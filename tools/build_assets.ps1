param(
  [string]$WebDir = "D:\wbSpace\SigSysLab\web",
  [string]$OutFile = "D:\wbSpace\SigSysLab\src\web_assets.cj",
  [int]$Chunk = 120
)

# 把 web/ 下的前端资源打成一个仓颉源文件：Base64 常量 + 静态资源查表。
$files = Get-ChildItem -LiteralPath $WebDir -File | Sort-Object Name
if ($files.Count -eq 0) { throw "web 目录为空：$WebDir" }

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('package cjsim')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('// 由 tools/build_assets.ps1 从 web/ 目录生成，请勿直接手改。')
[void]$sb.AppendLine('// 前端资源以 Base64 形式内嵌，exe 运行时不依赖任何外部文件。')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('public func b64Val(c: Byte): Int64 {')
[void]$sb.AppendLine('    if (c >= 65 && c <= 90) { return Int64(c) - 65 }')
[void]$sb.AppendLine('    if (c >= 97 && c <= 122) { return Int64(c) - 97 + 26 }')
[void]$sb.AppendLine('    if (c >= 48 && c <= 57) { return Int64(c) - 48 + 52 }')
[void]$sb.AppendLine('    if (c == 43) { return 62 }')
[void]$sb.AppendLine('    if (c == 47) { return 63 }')
[void]$sb.AppendLine('    return -1')
[void]$sb.AppendLine('}')
[void]$sb.AppendLine('')

$map = @()
foreach ($f in $files) {
  # 统一按 LF 入库：同一份资源在 Windows/Linux 检出后换行不同，只有归一化才能保证内嵌字节稳定
  $raw = [IO.File]::ReadAllBytes($f.FullName)
  $text = [Text.Encoding]::UTF8.GetString($raw)
  $bytes = [Text.Encoding]::UTF8.GetBytes(($text -replace "`r`n", "`n"))
  $b64 = [Convert]::ToBase64String($bytes)
  $const = 'ASSET_' + ($f.Name.ToUpper() -replace '[^A-Z0-9]', '_')
  [void]$sb.AppendLine('public let ' + $const + ': String =')
  for ($i = 0; $i -lt $b64.Length; $i += $Chunk) {
    $len = [Math]::Min($Chunk, $b64.Length - $i)
    $piece = $b64.Substring($i, $len)
    if ($i + $len -ge $b64.Length) {
      [void]$sb.AppendLine('    "' + $piece + '"')
    } else {
      [void]$sb.AppendLine('    "' + $piece + '" +')
    }
  }
  [void]$sb.AppendLine('')
  $map += [pscustomobject]@{ Path = '/' + $f.Name; Const = $const; Size = $bytes.Length }
}

[void]$sb.AppendLine('public func b64Decode(s: String): Array<Byte> {')
[void]$sb.AppendLine('    let src = s.toArray()')
[void]$sb.AppendLine('    let out = Array<Byte>(src.size * 3 / 4 + 4, repeat: 0)')
[void]$sb.AppendLine('    var k: Int64 = 0')
[void]$sb.AppendLine('    var acc: Int64 = 0')
[void]$sb.AppendLine('    var bits: Int64 = 0')
[void]$sb.AppendLine('    for (c in src) {')
[void]$sb.AppendLine('        let v = b64Val(c)')
[void]$sb.AppendLine('        if (v < 0) { continue }')
[void]$sb.AppendLine('        acc = (acc << 6) | v')
[void]$sb.AppendLine('        bits += 6')
[void]$sb.AppendLine('        if (bits >= 8) {')
[void]$sb.AppendLine('            bits -= 8')
[void]$sb.AppendLine('            out[k] = UInt8((acc >> bits) & 255)')
[void]$sb.AppendLine('            k += 1')
[void]$sb.AppendLine('        }')
[void]$sb.AppendLine('    }')
[void]$sb.AppendLine('    return out[0..k]')
[void]$sb.AppendLine('}')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('public func embeddedAsset(path: String): ?Array<Byte> {')
$indexConst = ($map | Where-Object { $_.Path -eq '/index.html' }).Const
[void]$sb.AppendLine('    if (path == "/" || path == "/index.html") { return Some(b64Decode(' + $indexConst + ')) }')
foreach ($m in $map) {
  if ($m.Path -eq '/index.html') { continue }
  [void]$sb.AppendLine('    if (path == "' + $m.Path + '") { return Some(b64Decode(' + $m.Const + ')) }')
}
[void]$sb.AppendLine('    return None')
[void]$sb.AppendLine('}')

[IO.File]::WriteAllText($OutFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
$total = ($map | Measure-Object -Property Size -Sum).Sum
Write-Output ('web_assets.cj 已生成：{0} 个资源，{1:N0} 字节原始数据，{2:N0} 字节源码' -f $map.Count, $total, $sb.Length)
$map | ForEach-Object { Write-Output ('  {0,-24} {1,8:N0} 字节  ->  {2}' -f $_.Path, $_.Size, $_.Const) }
