# 三视图 × 三档分辨率的布局回归 + 截图比对（M3-2）
#   pwsh -NoProfile -File tools\regress.ps1                 跑到基线比对，输出 docs\regress-report.md
#   pwsh -NoProfile -File tools\regress.ps1 -UpdateBaseline  重拍基线（docs\regress-baseline）
#   pwsh -NoProfile -File tools\regress.ps1 -Only home      只跑某几个状态（逗号分隔）
# 判定：docH == innerHeight、scrollWidth == innerWidth、活动视图内无被裁切的滚动块；
#       截图与基线逐像素比对，差异像素占比 > 0.3% 判失败并输出差异图 tools\regress-out\diff-*.png。
param(
  [int]$Port = 8771,
  [string]$Baseline = 'docs\regress-baseline',
  [switch]$UpdateBaseline,
  [string]$Out = 'tools\regress-out',
  [string]$Report = 'docs\regress-report.md',
  [string]$Only = ''
)
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
$baseUrl = "http://127.0.0.1:$Port/"
$probe = & curl.exe -s -o NUL -w "%{http_code}" "${baseUrl}?page=home&exp=gibbs"
if ($probe -notmatch '^200') { throw "服务不可达（$probe）：请先 main.exe serve $Port" }

if (-not (Test-Path $Out)) { New-Item -ItemType Directory -Path $Out | Out-Null }
if (-not $UpdateBaseline -and -not (Test-Path $Baseline)) {
  throw "基线目录不存在：$Baseline（首次请加 -UpdateBaseline 生成）"
}

$exps = @('signal', 'convolution', 'fourier', 'gibbs', 'filter', 'sampling', 'modulation', 'transform', 'state')
$states = @(@{ name = 'home'; url = "${baseUrl}?page=home&exp=gibbs" })
foreach ($e in $exps) { $states += @{ name = "doc-$e"; url = "${baseUrl}?page=doc&exp=$e" } }
foreach ($e in $exps) { $states += @{ name = "sim-$e"; url = "${baseUrl}?page=sim&exp=$e&step=1&token=teacher" } }
$cls = [Uri]::EscapeDataString('信号2301')
$states += @{ name = 'teacher'; url = "${baseUrl}?page=teacher&token=teacher&class=$cls&exp=gibbs" }
if ($Only -ne '') {
  $keep = $Only -split ','
  $states = @($states | Where-Object { $keep -contains $_.name })
  if ($states.Count -eq 0) { throw "没有匹配的状态：$Only" }
}

$sizes = @(@(1280, 720), @(1440, 900), @(2560, 1440))
$shotW = 1440
$shotH = 900
$diffLimit = 0.003

# ---- 像素比对用 C# 实现（PowerShell 逐像素太慢）----
Add-Type -AssemblyName System.Drawing
# 触发 GDI+ 实现程序集加载（.NET 10 把 System.Drawing.Common 拆成多个程序集）
$tmpBmp = New-Object System.Drawing.Bitmap 4, 4
$tmpBmp.Dispose()
$refs = @([System.AppDomain]::CurrentDomain.GetAssemblies() |
  Where-Object { -not $_.IsDynamic -and $_.Location } |
  ForEach-Object { $_.Location })
$csSrc = @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class ImgDiff {
    public static double Compare(string aPath, string bPath, string diffPath) {
        using (Bitmap a = new Bitmap(aPath))
        using (Bitmap b = new Bitmap(bPath)) {
            if (a.Width != b.Width || a.Height != b.Height) { return 1.0; }
            Rectangle r = new Rectangle(0, 0, a.Width, a.Height);
            BitmapData da = a.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            BitmapData db = b.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            int len = Math.Abs(da.Stride) * a.Height;
            byte[] ba = new byte[len];
            byte[] bb = new byte[len];
            Marshal.Copy(da.Scan0, ba, 0, len);
            Marshal.Copy(db.Scan0, bb, 0, len);
            Bitmap d = null;
            BitmapData dd = default(BitmapData);
            byte[] dz = null;
            int ds = 0;
            if (diffPath != null) {
                d = new Bitmap(a.Width, a.Height, PixelFormat.Format32bppArgb);
                dd = d.LockBits(r, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
                ds = dd.Stride;
                dz = new byte[Math.Abs(ds) * a.Height];
            }
            long bad = 0;
            for (int y = 0; y < a.Height; y++) {
                int ra = y * da.Stride, rb = y * db.Stride, rd = y * ds;
                for (int x = 0; x < a.Width; x++) {
                    int i = ra + x * 4, j = rb + x * 4;
                    int df = Math.Abs(ba[i] - bb[j]) + Math.Abs(ba[i + 1] - bb[j + 1]) + Math.Abs(ba[i + 2] - bb[j + 2]);
                    if (df > 24) {
                        bad++;
                        if (dz != null) { int k = rd + x * 4; dz[k] = 255; dz[k + 1] = 40; dz[k + 2] = 40; dz[k + 3] = 255; }
                    } else if (dz != null) {
                        int k = rd + x * 4;
                        byte g = (byte)Math.Min(255, (ba[i] * 0.25) + 190);
                        dz[k] = g; dz[k + 1] = g; dz[k + 2] = g; dz[k + 3] = 255;
                    }
                }
            }
            a.UnlockBits(da);
            b.UnlockBits(db);
            if (d != null) {
                Marshal.Copy(dz, 0, dd.Scan0, dz.Length);
                d.UnlockBits(dd);
                d.Save(diffPath, ImageFormat.Png);
                d.Dispose();
            }
            return (double)bad / ((double)a.Width * a.Height);
        }
    }
}
'@
Add-Type -TypeDefinition $csSrc -ReferencedAssemblies $refs

# ---- 起一个 headless Edge，全程复用同一 CDP 会话 ----
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$cport = 0
for ($i = 0; $i -lt 30; $i++) {
  $cand = 9300 + (Get-Random -Maximum 100)
  if (-not (Get-NetTCPConnection -LocalPort $cand -State Listen -ErrorAction SilentlyContinue)) { $cport = $cand; break }
}
if ($cport -eq 0) { throw 'NO-FREE-CDP-PORT' }
$prof = Join-Path $env:TEMP ('sigregress-' + [guid]::NewGuid().ToString('N'))
$proc = Start-Process $edge -ArgumentList @(
  "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
  "--user-data-dir=$prof", "--remote-debugging-port=$cport",
  "--window-size=$shotW,$shotH", "about:blank"
) -PassThru
Start-Sleep -Seconds 4

$targets = Invoke-RestMethod "http://127.0.0.1:$cport/json"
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
      $buf = New-Object byte[] 262144
      $r = $ws.ReceiveAsync([ArraySegment[byte]]::new($buf), [Threading.CancellationToken]::None).Result
      [void]$sb.Append([Text.Encoding]::UTF8.GetString($buf, 0, $r.Count))
    } while (-not $r.EndOfMessage)
    $obj = $sb.ToString() | ConvertFrom-Json
    if ($obj.id -eq $script:cdpId) { return $obj }
  }
}

function Set-Viewport([int]$w, [int]$h) {
  Invoke-Cdp "Emulation.setDeviceMetricsOverride" @{ width = $w; height = $h; deviceScaleFactor = 1; mobile = $false } | Out-Null
}

function Open-State([string]$url) {
  Invoke-Cdp "Page.navigate" @{ url = $url } | Out-Null
  Start-Sleep -Milliseconds 700
  # 等字体就绪：公式块用等宽/数学字体，字体未加载完时换行位置不同（实测 doc-signal 的
  # 核心公式会在 2 行/3 行之间跳，拖动整页文本重排，比对差异 9%~12%）
  Invoke-Cdp "Runtime.evaluate" @{ expression = "document.fonts.ready.then(function(){return 'fonts-ok';})"; awaitPromise = $true; returnByValue = $true } | Out-Null
  # 门禁（M2-5）让 ?page=sim 先过一道 /gate 再切视图：等视图真正到位再量几何，
  # 否则可能量到还没切过去的「总览」，几何断言与截图都会拍错页
  $want = ''
  if ($url -match 'page=([a-z]+)') { $want = $Matches[1] }
  if ($want -ne '') {
    for ($i = 0; $i -lt 10; $i++) {
      $cur = (Invoke-Cdp "Runtime.evaluate" @{ expression = "document.body.dataset.view||''"; returnByValue = $true }).result.result.value
      if ($cur -eq $want) { break }
      Start-Sleep -Milliseconds 200
    }
  }
  Start-Sleep -Milliseconds 150
}

function Get-LayoutMetrics {
  # clippedText：文字类容器被 overflow:hidden 静默裁掉 → 硬失败
  # clippedBox ：图表/画布类容器自述高度大于可视高度 → 记警告（图表会按容器重绘）
  $js = "(function(){var de=document.documentElement;var txt=0;var box=0;" +
        "document.querySelectorAll('.view.active *').forEach(function(el){var cs=getComputedStyle(el);" +
        "if(cs.position==='fixed'||el.offsetParent===null)return;" +
        "if(el.scrollHeight<=el.clientHeight+4||cs.overflowY==='visible')return;" +
        "var t=(el.classList.contains('body-text')||el.classList.contains('hint-list')||" +
        "el.classList.contains('qa-list')||el.classList.contains('q-stem')||" +
        "el.classList.contains('step-panel')||el.classList.contains('panel-body'));" +
        "if(t){txt+=1;}else{box+=1;}});" +
        "return JSON.stringify({view:document.body.dataset.view||'',docH:de.scrollHeight,bodyH:document.body.scrollHeight," +
        "innerH:window.innerHeight,scrollW:de.scrollWidth,innerW:window.innerWidth,clippedText:txt,clippedBox:box});})()"
  $res = Invoke-Cdp "Runtime.evaluate" @{ expression = $js; returnByValue = $true; awaitPromise = $true }
  if ($res.result.exceptionDetails) { return $null }
  return ($res.result.result.value | ConvertFrom-Json)
}

function Save-Shot([string]$path, [int]$w, [int]$h) {
  # 连拍直到两帧字节一致：字体替换、图表重绘、遮罩淡出都可能落在首帧之后，
  # 单拍会拍到中间态（实测同一状态差异在 0.06%~11.7% 之间跳）
  $prev = $null
  for ($i = 0; $i -lt 6; $i++) {
    $shot = Invoke-Cdp "Page.captureScreenshot" @{ format = 'png'; captureBeyondViewport = $true; clip = @{ x = 0; y = 0; width = $w; height = $h; scale = 1 } }
    $bytes = [Convert]::FromBase64String($shot.result.data)
    if ($null -ne $prev -and $bytes.Length -eq $prev.Length) {
      $sha = [Security.Cryptography.SHA256]::Create()
      $h1 = [BitConverter]::ToString($sha.ComputeHash($bytes))
      $h2 = [BitConverter]::ToString($sha.ComputeHash($prev))
      if ($h1 -eq $h2) { [IO.File]::WriteAllBytes($path, $bytes); return $true }
    }
    $prev = $bytes
    Start-Sleep -Milliseconds 250
  }
  [IO.File]::WriteAllBytes($path, $prev)
  return $false
}

$results = @()

# 先落一次固定身份：否则首访会弹「登记班级·学号·姓名」遮罩，截图既有动画又带模糊层，
# 导致同一状态两次比对差异忽大忽小（实测 doc-state 在 0.06% 与 8.30% 之间跳）。
Set-Viewport $shotW $shotH
Open-State "http://127.0.0.1:$Port/"
$seedJs = "localStorage.setItem('sigsyslab.who.v1', JSON.stringify({cls:'信号2301',sid:'2023010101',name:'李知遥'}));" +
          "localStorage.setItem('sigsyslab.helpSeen','1');'seeded'"
Invoke-Cdp "Runtime.evaluate" @{ expression = $seedJs; returnByValue = $true } | Out-Null
$fails = 0
foreach ($s in $states) {
  $layoutBad = @()
  $warns = @()
  foreach ($sz in $sizes) {
    Set-Viewport $sz[0] $sz[1]
    Open-State $s.url
    $L = Get-LayoutMetrics
    if ($null -eq $L) { $layoutBad += "$($sz[0])x$($sz[1]):eval-fail"; continue }
    $okH = ($L.docH -eq $L.innerH) -and ($L.bodyH -le $L.innerH)
    $okW = ($L.scrollW -eq $L.innerW)
    $okC = ($L.clippedText -eq 0)
    if (-not ($okH -and $okW -and $okC)) {
      $layoutBad += ("{0}x{1}[docH={2}/{3} scrollW={4}/{5} clippedText={6}]" -f $sz[0], $sz[1], $L.docH, $L.innerH, $L.scrollW, $L.innerW, $L.clippedText)
    }
    if ($L.clippedBox -gt 0) { $warns += ("{0}x{1}[图表容器 {2}]" -f $sz[0], $sz[1], $L.clippedBox) }
  }

  Set-Viewport $shotW $shotH
  Open-State $s.url
  $cur = Join-Path $Out ($s.name + '.png')
  Save-Shot $cur $shotW $shotH

  $note = ''
  $basePng = Join-Path $Baseline ($s.name + '.png')
  if ($UpdateBaseline) {
    if (-not (Test-Path $Baseline)) { New-Item -ItemType Directory -Path $Baseline | Out-Null }
    Copy-Item $cur $basePng -Force
    $note = '基线已更新'
  } elseif (Test-Path $basePng) {
    $diffPng = Join-Path $Out ('diff-' + $s.name + '.png')
    if (Test-Path $diffPng) { Remove-Item $diffPng -Force }
    $ratio = [ImgDiff]::Compare($cur, $basePng, $diffPng)
    if ($ratio -le $diffLimit) {
      $note = ('差异 {0:P2}' -f $ratio)
      if (Test-Path $diffPng) { Remove-Item $diffPng -Force }
    } else {
      $note = ('超出阈值 {0:P2} → diff-{1}.png' -f $ratio, $s.name)
    }
  } else {
    $note = '基线缺失'
  }

  $stateFail = $false
  if ($layoutBad.Count -gt 0) { $stateFail = $true }
  if ($note -like '超出阈值*') { $stateFail = $true }
  if ($note -eq '基线缺失') { $stateFail = $true }
  if ($stateFail) { $fails++ }

  $layoutText = 'OK'
  if ($layoutBad.Count -gt 0) { $layoutText = ($layoutBad -join '; ') }
  $passText = '失败'
  if (-not $stateFail) { $passText = '通过' }
  $warnText = '' 
  if ($warns.Count -gt 0) { $warnText = ($warns -join '; ') }
  $results += [pscustomobject]@{ state = $s.name; layout = $layoutText; warn = $warnText; shot = $note; pass = $passText }
}

$ws.Dispose()
$proc | Stop-Process -Force
try { Remove-Item $prof -Recurse -Force -ErrorAction SilentlyContinue } catch { }

$now = Get-Date -Format 'yyyy-MM-dd HH:mm'
$lines = @(
  '# 布局与截图回归报告（M3-2）',
  '',
  "采集时间：$now　状态数：$($results.Count)　分辨率：1280×720 / 1440×900 / 2560×1440　截图基线：$Baseline（1440×900）",
  '',
  '判定：每档 `docH == innerHeight`、`scrollWidth == innerWidth`、文字类容器无被 `overflow:hidden` 裁切；截图与基线差异 ≤ 0.3%。「提示」列记录图表容器自述高度大于可视区的情况（图表按容器重绘，记警告不判失败）。',
  '',
  '| 状态 | 布局（三档） | 提示 | 截图比对（1440×900） | 结论 |',
  '| --- | --- | --- | --- | --- |'
)
foreach ($r in $results) {
  $lines += "| $($r.state) | $($r.layout) | $($r.warn) | $($r.shot) | $($r.pass) |"
}
$lines += ''
if ($fails -eq 0) {
  $lines += "**结论：$($results.Count) 个状态全部通过。**"
} else {
  $lines += "**结论：$fails 个状态失败，详见上表与 $Out。**"
}
[IO.File]::WriteAllText((Join-Path $root $Report), (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

$results | Format-Table -AutoSize
"失败状态：$fails；报告：$Report"
if ($fails -gt 0) { exit 1 }
