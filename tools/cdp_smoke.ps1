# CDP 交互冒烟测试：在 headless Edge 中真实点击/悬浮/缩放，断言前端行为
$ErrorActionPreference = 'Stop'
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$url  = "http://127.0.0.1:8771/?exp=fourier&page=sim&step=2&token=teacher"
$proc = Start-Process $edge -ArgumentList @(
  "--headless=new", "--disable-gpu", "--no-first-run", "--remote-debugging-port=9223",
  "--window-size=1440,1000", $url
) -PassThru
Start-Sleep -Seconds 4

$targets = Invoke-RestMethod "http://127.0.0.1:9223/json"
$page = $targets | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
$ws = [System.Net.WebSockets.ClientWebSocket]::new()
$ws.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).Wait()

$script:cdpId = 0
function Invoke-Cdp([string]$method, $params) {
  $script:cdpId++
  $msg = @{ id = $script:cdpId; method = $method; params = $params } | ConvertTo-Json -Depth 10 -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($msg)
  $ws.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).Wait()
  while ($true) {
    $sb = New-Object System.Text.StringBuilder
    do {
      $buf = New-Object byte[] 65536
      $r = $ws.ReceiveAsync([ArraySegment[byte]]::new($buf), [Threading.CancellationToken]::None).Result
      [void]$sb.Append([Text.Encoding]::UTF8.GetString($buf, 0, $r.Count))
    } while (-not $r.EndOfMessage)
    $obj = $sb.ToString() | ConvertFrom-Json
    if ($obj.id -eq $script:cdpId) { return $obj }
  }
}
function Eval([string]$expr) {
  $r = Invoke-Cdp "Runtime.evaluate" @{ expression = $expr; returnByValue = $true; awaitPromise = $true }
  if ($r.result.exceptionDetails) { return "JS-ERROR: " + $r.result.exceptionDetails.text }
  return $r.result.result.value
}
function Log([string]$k, $v) { Write-Output ("[{0}] {1}" -f $k, $v) }

# 注入错误收集后重载，确保捕获初始加载错误
Invoke-Cdp "Page.addScriptToEvaluateOnNewDocument" @{ source = "window.__errs=[];addEventListener('error',function(e){window.__errs.push(String(e.message))});addEventListener('unhandledrejection',function(e){window.__errs.push('reject:'+e.reason)});" } | Out-Null
Invoke-Cdp "Page.reload" @{} | Out-Null
Start-Sleep -Seconds 3

Log "title" (Eval "document.title")
Log "rail" (Eval "document.querySelectorAll('.rail-item').length")
Log "steps" (Eval "document.querySelectorAll('#stepStrip .step-dot, #stepStrip button, #stepStrip > *').length")
Log "canvasMainPainted" (Eval "(function(){var c=document.getElementById('mainChart'),g=c.getContext('2d').getImageData(0,0,c.width,c.height).data,n=0;for(var i=0;i<g.length;i+=4000){if(g[i+3]>0)n++;}return n;})()")
Log "canvasSubPainted" (Eval "(function(){var c=document.getElementById('subChart'),g=c.getContext('2d').getImageData(0,0,c.width,c.height).data,n=0;for(var i=0;i<g.length;i+=4000){if(g[i+3]>0)n++;}return n;})()")
Log "subTitle" (Eval "document.getElementById('subChartTitle').textContent")
Log "metrics" (Eval "document.querySelectorAll('#metrics .metric').length")
Log "hints" (Eval "document.querySelectorAll('#hintList li').length")

# dB 切换
Log "dbBefore" (Eval "document.getElementById('btnDbSub').classList.contains('on')")
Eval "document.getElementById('btnDbSub').click()" | Out-Null
Start-Sleep -Milliseconds 900
Log "dbAfter" (Eval "document.getElementById('btnDbSub').classList.contains('on')")
Log "dbSubTitle" (Eval "document.getElementById('subChartTitle').textContent + ' | ' + document.getElementById('subChartAxes').textContent")

# hover 读数
Log "hover" (Eval "(function(){var c=document.getElementById('subChart'),r=c.getBoundingClientRect();c.dispatchEvent(new MouseEvent('mousemove',{clientX:r.left+r.width*0.55,clientY:r.top+r.height*0.5,bubbles:true}));var p=c.parentNode.querySelector('.probe');return p?((p.hidden?'hidden':'shown')+' :: '+p.textContent.slice(0,60)):'noprobe';})()")

# 滚轮缩放 + 双击复位
Log "zoom" (Eval "(function(){var c=document.getElementById('subChart');c.dispatchEvent(new WheelEvent('wheel',{deltaY:-240,clientX:300,clientY:150,bubbles:true,cancelable:true}));return 'wheel-ok';})()")
Start-Sleep -Milliseconds 500
Log "zoomPainted" (Eval "(function(){var c=document.getElementById('subChart'),g=c.getContext('2d').getImageData(0,0,c.width,c.height).data,n=0;for(var i=0;i<g.length;i+=4000){if(g[i+3]>0)n++;}return n;})()")
Log "reset" (Eval "(function(){var c=document.getElementById('subChart');c.dispatchEvent(new MouseEvent('dblclick',{bubbles:true}));return 'dbl-ok';})()")

# 步骤与进度
Log "markDone" (Eval "document.getElementById('btnDone').click(), JSON.stringify(JSON.parse(localStorage.getItem('sigsyslab.progress.v1')||'{}'))")
Log "guidePct" (Eval "document.getElementById('rpPct').textContent")
Log "nextStep" (Eval "document.getElementById('btnNext').click(), document.getElementById('stepTitle').textContent")
# 参数只由学生自己设置：一键套用 / 恢复默认两个入口必须不存在，且切步不得改动参数
Log "noOneClick" (Eval "(!document.getElementById('btnApply') && !document.getElementById('btnReset')) ? 'gone' : 'still-there'")
Log "paramUntouched" (Eval "(function(){var g=function(){var o={};document.querySelectorAll('#controls input[type=range],#controls select').forEach(function(e){o[e.id]=e.value});return JSON.stringify(o)};var a=g();document.getElementById('btnNext').click();return a===g()?'same':'changed';})()")

# 导出能力
Log "exportApi" (Eval "typeof Charts.snapshot + '/' + typeof Charts.toPNG + '/' + !!document.getElementById('btnExport')")

# 讲义页
Eval "location.href='http://127.0.0.1:8771/?exp=state&page=doc'" | Out-Null
Start-Sleep -Seconds 3
Log "docTitle" (Eval "document.getElementById('docTitle').textContent")
Log "docRoute" (Eval "document.querySelectorAll('#route > *').length")
Log "docQA" (Eval "document.querySelectorAll('#qa > *').length")
Log "docParams" (Eval "document.querySelectorAll('#paramDoc > *').length")
Log "docPitfalls" (Eval "document.querySelectorAll('#pitfalls li').length")
Log "errors" (Eval "JSON.stringify(window.__errs)")

Set-Content -LiteralPath "D:\wbSpace\SigSysLab\tools\shots\cdp-final.png" -Value "" -NoNewline
Invoke-Cdp "Page.captureScreenshot" @{ format = 'png' } | Out-Null
$proc | Stop-Process -Force
Write-Output "== done =="
