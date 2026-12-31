# M2-5 入口门禁冒烟：在 headless Edge 里走一遍「登录 → 随堂测验 → 仿真台」
# 断言：未登录进不去；登录后先出测验；答错不解锁；全对才进得去；换身份会被请出仿真台；教师令牌直接通行
$ErrorActionPreference = 'Stop'
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$base = "http://127.0.0.1:8771"
$shotDir = "D:\wbSpace\SigSysLab\tools\shots"
$sidA = "2023" + (Get-Date -Format "HHmmss") + "51"
$sidB = "2023" + (Get-Date -Format "HHmmss") + "62"

$proc = Start-Process $edge -ArgumentList @(
  "--headless=new", "--disable-gpu", "--no-first-run", "--remote-debugging-port=9224",
  "--window-size=1440,900", "about:blank"
) -PassThru
Start-Sleep -Seconds 2

$page = (Invoke-RestMethod "http://127.0.0.1:9224/json") | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
$ws = [System.Net.WebSockets.ClientWebSocket]::new()
$ws.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).Wait()

$script:cdpId = 0
function Cdp([string]$method, $params) {
  $script:cdpId++
  $msg = @{ id = $script:cdpId; method = $method; params = $params } | ConvertTo-Json -Depth 10 -Compress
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
function Eval([string]$expr) {
  $r = Cdp "Runtime.evaluate" @{ expression = $expr; returnByValue = $true; awaitPromise = $true }
  if ($r.result.exceptionDetails) { return "JS-ERROR: " + $r.result.exceptionDetails.text }
  return $r.result.result.value
}
function Log([string]$k, $v) { Write-Output ("[{0}] {1}" -f $k, $v) }
function Shot([string]$name) {
  $r = Cdp "Page.captureScreenshot" @{ format = 'png' }
  [IO.File]::WriteAllBytes((Join-Path $shotDir $name), [Convert]::FromBase64String($r.result.data))
}
function Nav([string]$url) {
  Cdp "Page.navigate" @{ url = $url } | Out-Null
  Start-Sleep -Seconds 3
}

Cdp "Page.addScriptToEvaluateOnNewDocument" @{ source = "window.__errs=[];addEventListener('error',function(e){window.__errs.push(String(e.message))});addEventListener('unhandledrejection',function(e){window.__errs.push('reject:'+e.reason)});" } | Out-Null
Cdp "Emulation.setDeviceMetricsOverride" @{ width = 1440; height = 900; deviceScaleFactor = 1; mobile = $false } | Out-Null

# ---------- 1. 深链进仿真台：未登录应停在「先登录」弹窗 ----------
Nav "$base/?exp=signal&page=sim"
Log "view1" (Eval 'document.body.dataset.view')
Log "lockBadge" (Eval '!document.getElementById("tabLock").hidden')
Log "whoModalOpen" (Eval '!document.getElementById("whoModal").hidden')
Log "whoGateMode" (Eval '!document.getElementById("whoGate").hidden')
Log "whoTitle" (Eval 'document.getElementById("whoTitle").textContent')
Log "whoBtn" (Eval 'document.getElementById("btnWhoSave").textContent')
Shot 'gate-1-login.png'

# ---------- 2. 登录后应弹出门禁版随堂测验（不可关闭、有「进入仿真台」按钮） ----------
Eval ('document.getElementById("whoCls").value="门禁自测";document.getElementById("whoSid").value="' + $sidA + '";document.getElementById("whoNameInput").value="赵六";document.getElementById("btnWhoSave").click()') | Out-Null
Start-Sleep -Milliseconds 2200
Log "quizModalOpen" (Eval '!document.getElementById("quizModal").hidden')
Log "quizGateMode" (Eval 'document.querySelector("#quizModal .modal").classList.contains("gate")')
Log "quizGateBanner" (Eval '!document.getElementById("quizGate").hidden')
Log "closeBtnHidden" (Eval 'document.getElementById("btnCloseQuiz").hidden && document.getElementById("btnQuizClose2").hidden')
Log "enterBtnShown" (Eval '!document.getElementById("btnQuizEnter").hidden')
Log "enterBtnDisabled" (Eval 'document.getElementById("btnQuizEnter").disabled')
Log "quizCount" (Eval 'document.querySelectorAll("#quizList .q-card").length')
Shot 'gate-2-quiz.png'

# ---------- 3. 答错一题：不解锁；再答对两题：仍不解锁 ----------
Eval '(function(){var e=document.getElementsByName("q1");for(var i=0;i<e.length;i++){if(e[i].value==="1"){e[i].click()}}document.querySelector("button[data-qid=\"1\"]").click()})()' | Out-Null
Start-Sleep -Milliseconds 900
Log "wrongAnswer" (Eval 'document.getElementById("quizGateDone").textContent + " disabled=" + document.getElementById("btnQuizEnter").disabled')
Eval '(function(){var e=document.getElementsByName("q1");for(var i=0;i<e.length;i++){if(e[i].value==="0"){e[i].click()}}document.querySelector("button[data-qid=\"1\"]").click()})()' | Out-Null
Start-Sleep -Milliseconds 900
Eval '(function(){var e=document.getElementsByName("q2");var want={0:1,1:1,3:1};for(var i=0;i<e.length;i++){if(want[e[i].value]){e[i].click()}}document.querySelector("button[data-qid=\"2\"]").click()})()' | Out-Null
Start-Sleep -Milliseconds 900
Log "afterTwo" (Eval 'document.getElementById("quizGateDone").textContent + "/" + document.getElementById("quizGateTotal").textContent + " disabled=" + document.getElementById("btnQuizEnter").disabled')
Log "stillBlocked" (Eval 'document.body.dataset.view')

# ---------- 4. 答对第三题：解锁并可进入 ----------
Eval 'document.getElementById("qIn3").value="0.707";document.querySelector("button[data-qid=\"3\"]").click()' | Out-Null
Start-Sleep -Milliseconds 1200
Log "afterThree" (Eval 'document.getElementById("quizGateDone").textContent + "/" + document.getElementById("quizGateTotal").textContent + " disabled=" + document.getElementById("btnQuizEnter").disabled')
Shot 'gate-3-unlocked.png'
Eval 'document.getElementById("btnQuizEnter").click()' | Out-Null
Start-Sleep -Seconds 2
Log "viewAfterEnter" (Eval 'document.body.dataset.view')
Log "lockAfterEnter" (Eval '!document.getElementById("tabLock").hidden')
Log "simTitle" (Eval 'document.getElementById("expTitle").textContent')
Log "simPainted" (Eval '(function(){var c=document.getElementById("mainChart"),g=c.getContext("2d").getImageData(0,0,c.width,c.height).data,n=0;for(var i=0;i<g.length;i+=4000){if(g[i+3]>0)n++;}return n;})()')
Log "simMetrics" (Eval 'document.querySelectorAll("#metrics .metric").length')
Shot 'gate-4-sim.png'

# ---------- 5. 同一身份重新打开深链：应直接进仿真台（记录在内核里） ----------
Nav "$base/?exp=signal&page=sim"
Log "viewAfterReload" (Eval 'document.body.dataset.view')
Log "lockAfterReload" (Eval '!document.getElementById("tabLock").hidden')

# ---------- 6. 换实验：门禁按实验各算各的，不能带走上一个实验的解锁状态 ----------
Eval 'document.querySelectorAll(".nav-item")[3].click()' | Out-Null
Start-Sleep -Milliseconds 2000
Log "switchExpView" (Eval 'document.body.dataset.view')
Log "switchExpQuizOpen" (Eval '!document.getElementById("quizModal").hidden')
Log "switchExpQuizTitle" (Eval 'document.getElementById("quizTitle").textContent')
Log "switchExpLock" (Eval '!document.getElementById("tabLock").hidden')
Shot 'gate-5-switch-exp.png'

# ---------- 7. 换成没做题的身份：应被请出仿真台，再点页签回到测验 ----------
Nav "$base/?exp=signal&page=sim"
Log "backToSignal" (Eval 'document.body.dataset.view')
Eval 'document.getElementById("btnWho").click()' | Out-Null
Start-Sleep -Milliseconds 600
Eval ('document.getElementById("whoCls").value="门禁自测";document.getElementById("whoSid").value="' + $sidB + '";document.getElementById("whoNameInput").value="钱七";document.getElementById("btnWhoSave").click()') | Out-Null
Start-Sleep -Milliseconds 2000
Log "viewAfterSwitch" (Eval 'document.body.dataset.view')
Log "lockAfterSwitch" (Eval '!document.getElementById("tabLock").hidden')
Eval 'document.querySelectorAll(".tab")[2].click()' | Out-Null
Start-Sleep -Milliseconds 1800
Log "blockedAgain" (Eval 'document.body.dataset.view + " / quizOpen=" + !document.getElementById("quizModal").hidden + " / gate=" + document.querySelector("#quizModal .modal").classList.contains("gate")')

# ---------- 8. 教师令牌：不登记、不做题也能进（教师看课不被自己的门禁挡住） ----------
Nav "$base/?exp=signal&page=sim&token=teacher"
Log "viewTeacherToken" (Eval 'document.body.dataset.view')
Log "lockTeacherToken" (Eval '!document.getElementById("tabLock").hidden')
Log "errors" (Eval 'JSON.stringify(window.__errs)')

$proc | Stop-Process -Force
Write-Output "== done =="
