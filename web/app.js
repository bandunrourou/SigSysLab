/* =============================================================================
 * SigSysLab · app.js —— 交互层：视图切换、参数控件、接口调用、引导流程
 * 后端：仓颉内核 HTTP 服务  GET /api?exp=<key>&<参数...>
 * 数据：{ title, xlabel, ylabel, xlabel2, ylabel2, note, series[], metrics[], hints[], guide{} }
 * ============================================================================= */
(function () {
  'use strict';

  var LABS = window.LABS || [];
  var STORE_KEY = 'sigsyslab.progress.v1';
  var WHO_KEY = 'sigsyslab.who.v1';

  var state = {
    view: 'home',
    key: null,
    data: null,
    vals: {},
    step: 0,
    done: {},
    loading: false,
    seq: 0,
    lastMs: 0,
    error: null,
    /* M1-5 教师看板：口令 + 当前筛选 + 最近一次内核聚合结果 */
    teacher: { token: '', cls: '', exp: '', data: null, err: '' }
  };

  var el = {};
  var computeTimer = 0;

  /* ---------------- 小工具 ---------------- */

  function $(id) { return document.getElementById(id); }
  function lab(key) {
    for (var i = 0; i < LABS.length; i++) if (LABS[i].key === key) return LABS[i];
    return LABS[0];
  }
  function idxOf(key) {
    for (var i = 0; i < LABS.length; i++) if (LABS[i].key === key) return i;
    return 0;
  }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }
  function totalSteps() {
    return LABS.reduce(function (a, l) { return a + (l.stepCount || 0); }, 0);
  }

  /* ---------------- 进度持久化 ---------------- */

  function loadStore() {
    var raw = null;
    try { raw = localStorage.getItem(STORE_KEY); } catch (e) { raw = null; }
    var st = {};
    if (raw) { try { st = JSON.parse(raw); } catch (e) { st = {}; } }
    st.exps = st.exps || {};
    return st;
  }

  function saveStore(st) {
    try { localStorage.setItem(STORE_KEY, JSON.stringify(st)); } catch (e) { /* 隐私模式忽略 */ }
  }

  /* ---------------- 身份（M1-2）：班级 / 学号 / 姓名 ---------------- */

  function who() {
    var raw = null;
    try { raw = localStorage.getItem(WHO_KEY); } catch (e) { raw = null; }
    if (!raw) return null;
    var o = null;
    try { o = JSON.parse(raw); } catch (e) { return null; }
    if (!o || !o.sid || !o.cls || !o.name) return null;
    return o;
  }

  function saveWho(o) {
    try { localStorage.setItem(WHO_KEY, JSON.stringify(o)); } catch (e) { /* 忽略 */ }
    paintWho();
    paintSeed();
  }

  function paintWho() {
    var w = who();
    var n = $('whoName'), m = $('whoMeta'), btn = $('btnWho');
    if (!n || !m) return;
    if (w) {
      n.textContent = w.name;
      m.textContent = w.cls + ' · ' + w.sid;
      if (btn) btn.classList.add('on');
    } else {
      n.textContent = '未登记';
      m.textContent = '班级 · 学号';
      if (btn) btn.classList.remove('on');
    }
  }

  // UTF-8 字节序列（与内核 fnv1a32 对同一字符串得到同一结果）
  function utf8Bytes(str) {
    var out = [];
    for (var i = 0; i < str.length; i++) {
      var c = str.charCodeAt(i);
      if (c < 128) out.push(c);
      else if (c < 2048) out.push(192 + (c >> 6), 128 + (c & 63));
      else out.push(224 + (c >> 12), 128 + ((c >> 6) & 63), 128 + (c & 63));
    }
    return out;
  }

  function fnv1a32(str) {
    var b = utf8Bytes(String(str));
    var h = 2166136261;
    for (var i = 0; i < b.length; i++) {
      h = (h ^ b[i]) >>> 0;
      h = Math.imul(h, 16777619) >>> 0;
    }
    return h >>> 0;
  }

  // 学号 → 种子：纯数字直接取，否则按 FNV-1a 折算（与内核 seedOfSid 一致）
  function seedOf(sid) {
    var s = String(sid || '');
    if (!s) return 0;
    if (/^[0-9]+$/.test(s)) {
      var v = Number(s);
      if (isFinite(v) && v > 0) return Math.floor(v);
      return 0;
    }
    return fnv1a32(s) % 100000000;
  }

  function seedNow() {
    var w = who();
    return w ? seedOf(w.sid) : 0;
  }

  // 以服务端回传的种子为准，并把「种子微调了哪几个参数」放进标签提示（不占版面）
  var seedToastKey = '';
  function paintSeedFromData(d) {
    var tag = $('seedTag');
    if (!tag) return;
    var s = (d && typeof d.seed === 'number') ? d.seed : seedNow();
    tag.textContent = s ? ('种子 ' + s) : '种子 —';
    var diffs = seedDiffs(d);
    tag.classList.toggle('adj', diffs.length > 0);
    tag.title = s
      ? (diffs.length
        ? '按学号 ' + (who() || {}).sid + ' 派生：' + diffs.join(' · ') + '（指标与曲线按调整后的值计算，同一学号可复现）'
        : '按学号 ' + (who() || {}).sid + ' 派生：本组参数无需微调，同一学号结果可复现')
      : '登记学号后自动派生，用于个体化参数扰动与结果复现';
    if (diffs.length && state.view === 'sim' && seedToastKey !== state.key + '|' + s) {
      seedToastKey = state.key + '|' + s;
      toast('参数种子微调：' + diffs.join(' · '));
    }
  }

  // 服务端实际生效参数与控件值的差异（排除只影响视图的键）
  function seedDiffs(d) {
    var out = [];
    var p = (d && d.params) || {};
    var skip = { exp: 1, seed: 1, view: 1, sub: 1 };
    for (var k in p) {
      if (!Object.prototype.hasOwnProperty.call(p, k) || skip[k]) continue;
      if (!Object.prototype.hasOwnProperty.call(state.vals, k)) continue;
      var a = String(state.vals[k]);
      var b = String(p[k]);
      if (a === b) continue;
      var na = Number(a), nb = Number(b);
      if (isFinite(na) && isFinite(nb) && Math.abs(na - nb) < 1e-9) continue;
      out.push(k + ' ' + a + '→' + b);
    }
    return out;
  }

  function paintSeed() {
    var tag = $('seedTag');
    if (!tag) return;
    var s = seedNow();
    tag.textContent = s ? ('种子 ' + s) : '种子 —';
    tag.title = s
      ? '按学号 ' + (who() || {}).sid + ' 派生的个体化参数扰动：频率/幅度等连续量 ≤ ±3%，同一学号结果可复现'
      : '登记学号后自动派生，用于个体化参数扰动与结果复现';
  }

  function showWho(force, mode) {
    var mask = $('whoModal');
    if (!mask) return;
    var w = who();
    if (w && !force) { mask.hidden = true; return; }
    gate.whoMode = (mode === 'gate');
    if ($('whoGate')) $('whoGate').hidden = !gate.whoMode;
    if ($('whoTitle')) $('whoTitle').textContent = gate.whoMode ? '先登录，再进仿真台' : '登记班级 · 学号 · 姓名';
    if ($('btnWhoSave')) $('btnWhoSave').textContent = gate.whoMode ? '登录并继续' : '保存并进入';
    $('whoCls').value = w ? w.cls : '';
    $('whoSid').value = w ? w.sid : '';
    $('whoNameInput').value = w ? w.name : '';
    var err = $('whoErr');
    if (err) err.hidden = true;
    mask.hidden = false;
    setTimeout(function () { $('whoCls').focus(); }, 40);
  }

  function submitWho() {
    var cls = ($('whoCls').value || '').trim();
    var sid = ($('whoSid').value || '').trim();
    var name = ($('whoNameInput').value || '').trim();
    var err = $('whoErr');
    var msg = '';
    if (!cls) msg = '请填写班级';
    else if (!sid) msg = '请填写学号';
    else if (!name) msg = '请填写姓名';
    else if (/[\/\\:*?"<>|]/.test(cls + sid)) msg = '班级 / 学号不能包含 \\ / : * ? " < > |';
    if (msg) {
      if (err) { err.textContent = msg; err.hidden = false; }
      return;
    }
    saveWho({ cls: cls, sid: sid, name: name });
    $('whoModal').hidden = true;
    setSubmitTag('');
    toast('已登记：' + name + ' · ' + cls + ' · ' + sid);
    /* 换了身份就等于换了门禁：答对记录按「班级 + 学号」重新核验 */
    gate.checked = false;
    gate.allow = false;
    gate.done = 0;
    gate.total = 0;
    paintGateLock();
    compute();
    if (gate.whoMode) {
      gate.whoMode = false;
      enterSim();              // 登录完成 → 继续核验随堂测验
      return;
    }
    if (state.view === 'sim') recheckGate();
  }

  function expProgress(key) {
    var st = loadStore();
    return st.exps[key] || { step: 0, done: [] };
  }

  function patchProgress(key, patch) {
    var st = loadStore();
    var cur = st.exps[key] || { step: 0, done: [] };
    for (var k in patch) if (Object.prototype.hasOwnProperty.call(patch, k)) cur[k] = patch[k];
    st.exps[key] = cur;
    saveStore(st);
    paintProgress();
    return cur;
  }

  /* ---------------- 参数默认值 ---------------- */

  function defaultsOf(key) {
    var out = {};
    lab(key).ctl.forEach(function (c) { out[c.k] = c.def; });
    var saved = expProgress(key).vals;
    if (saved) {
      for (var k in saved) {
        if (out[k] !== undefined) out[k] = saved[k];
      }
    }
    return out;
  }

  /* 参数一律由学生自己在参数面板里拖动设置：前端不再提供「一键套用本步参数 / 恢复默认」，
     引导里的 preset 只用于展示「参数变更」清单（见 paintGuide），绝不写回控件。 */

  /* ---------------- 顶栏 / 视图 ---------------- */

  function setView(view, force) {
    /* M2-5：仿真台是受控视图——没登录、没做完随堂测验一律先走门禁 */
    if (view === 'sim' && !force && !gate.allow) { enterSim(); return; }
    state.view = view;
    document.body.dataset.view = view;
    document.querySelectorAll('.view').forEach(function (v) {
      v.classList.toggle('active', v.id === 'view' + view.charAt(0).toUpperCase() + view.slice(1));
    });
    document.querySelectorAll('.tab').forEach(function (t) {
      t.classList.toggle('active', t.dataset.view === view);
    });
    if (view === 'home') Charts.demo($('heroChart'));
    if (view === 'doc') {
      /* 视图刚显示时第一帧版式未稳定，补两轮重排测量 */
      requestAnimationFrame(function () { fitDocMain(); });
      setTimeout(fitDocMain, 90);
    }
    if (view === 'sim') {
      setTimeout(function () {
        Charts.redraw($('mainChart'));
        Charts.redraw($('subChart'));
      }, 40);
    }
    if (view === 'teacher') loadBoard();
    syncUrl();
    window.scrollTo({ top: 0, behavior: 'instant' in window ? 'instant' : 'auto' });
  }

  function syncUrl() {
    var q = '?exp=' + encodeURIComponent(state.key || '') + '&page=' + state.view +
      (state.view === 'sim' ? '&step=' + (state.step + 1) : '') +
      /* 教师看板把口令留在地址上，刷新后免再输入（teacher 视图才带） */
      (state.view === 'teacher' && state.teacher.token ? '&token=' + encodeURIComponent(state.teacher.token) : '');
    try { history.replaceState(null, '', q); } catch (e) { /* file:// 下忽略 */ }
  }

  /* ---------------- 左侧实验栏 ---------------- */

  function paintNav() {
    var box = $('nav');
    var st = loadStore();
    box.innerHTML = LABS.map(function (l) {
      var p = st.exps[l.key] || {};
      var dn = (p.done || []).length;
      var pct = l.stepCount ? Math.round(dn / l.stepCount * 100) : 0;
      var active = l.key === state.key ? ' active' : '';
      var tag = /课内/.test(l.track || '') ? '<span class="ni-tag">必做</span>' : '';
      return '<button class="nav-item' + active + '" data-key="' + l.key + '">' +
        '<span class="ni-num">' + l.num + '</span>' +
        '<span class="ni-body"><span class="ni-name">' + tag + esc(l.name) + '</span>' +
        '<span class="ni-meta">' + esc(l.level) + ' · ' + l.minutes + ' 分钟 · ' + dn + '/' + l.stepCount + ' 步</span>' +
        '<span class="ni-bar"><i style="width:' + pct + '%"></i></span></span>' +
        '</button>';
    }).join('');
    box.querySelectorAll('.nav-item').forEach(function (b) {
      b.onclick = function () {
        var key = b.dataset.key;
        if (key === state.key) { setView(state.view === 'home' ? 'doc' : state.view); return; }
        selectExp(key, state.view === 'home' ? 'doc' : state.view);
      };
    });
  }

  function paintProgress() {
    var st = loadStore();
    var done = 0;
    LABS.forEach(function (l) {
      var p = st.exps[l.key];
      if (p && p.done) done += p.done.length;
    });
    var total = totalSteps() || 1;
    var pct = Math.round(done / total * 100);
    $('rpPct').textContent = pct + '%';
    $('rpBar').style.width = pct + '%';
    var navDone = LABS.filter(function (l) {
      var p = st.exps[l.key];
      return p && p.done && p.done.length >= l.stepCount;
    }).length;
    $('railCount').textContent = navDone + '/' + LABS.length;
    $('rpNote').textContent = done === 0
      ? '点开任一实验的讲义，再进仿真台按步操作。'
      : (done < total ? '已经走过 ' + done + ' / ' + total + ' 个引导步骤，继续。' : total + ' 步全部标记完成，可以导出记录交实验报告了。');
    var ps = $('pathStat');
    if (ps) ps.textContent = done + ' / ' + total + ' 步已完成';
  }

  /* ---------------- 讲义页 ---------------- */

  function paintDoc() {
    var d = state.data;
    var l = lab(state.key);
    $('docNum').textContent = l.num;
    $('docTitle').textContent = '实验' + l.num + ' · ' + (d ? d.guide.title : l.name);
    $('docDesc').textContent = l.desc;
    $('docLevel').textContent = '难度：' + l.level;
    $('docMinutes').textContent = '建议时长：' + l.minutes + ' 分钟';
    $('docStepCount').textContent = l.stepCount + ' 个引导步骤';
    var track = (d && d.guide && d.guide.track) || l.track || '课后选做';
    var tk = $('docTrack');
    if (tk) {
      tk.textContent = track + (d && d.guide && d.guide.core && d.guide.core < l.stepCount
        ? ' · 课内前 ' + d.guide.core + ' 步' : '');
      tk.classList.toggle('soft', !/课内/.test(track));
    }
    if (!d || !d.guide) return;

    var g = d.guide;
    $('docGoal').textContent = g.goal || '—';
    $('docPrereq').textContent = g.prereq || '—';
    $('docFormula').textContent = g.formula || '—';
    $('docNote').innerHTML = String(d.note || g.summary || '')
      .split(/\n+/).filter(function (s) { return s.trim(); })
      .map(function (s) { return '<p>' + esc(s) + '</p>'; }).join('');
    $('summary').textContent = g.summary || '—';

    var hints = d.hints || [];
    $('cntHints').textContent = hints.length;
    $('hints').innerHTML = hints.map(function (h) {
      return '<li>' + esc(h) + '</li>';
    }).join('') || '<li class="empty">调整参数后，内核会在这里给出针对性提示。</li>';

    var pit = g.pitfalls || [];
    $('cntPit').textContent = pit.length;
    $('pitfalls').innerHTML = pit.map(function (p) { return '<li>' + esc(p) + '</li>'; }).join('');

    var pd = g.paramsDoc || [];
    $('cntParams').textContent = pd.length;
    $('paramDoc').innerHTML = pd.map(function (p) {
      return '<div class="pd-row"><code>' + esc(p.k) + '</code><span title="' + esc(p.d) + '">' + esc(p.d) + '</span></div>';
    }).join('');

    var qa = g.qa || [];
    $('cntQA').textContent = qa.length;
    $('qa').innerHTML = qa.map(function (q, i) {
      return '<details class="qa-item"><summary>' + esc(q.q) + '</summary><p>' + esc(q.a) + '</p></details>';
    }).join('');

    paintPretest(g);

    fitDocMain();
  }

  /* 课前自测：单选即时判分，答对/答错都给出解析；选择记在本地进度里 */
  function paintPretest(g) {
    var box = $('pretest');
    if (!box) return;
    var pre = g.pretest || [];
    var saved = (expProgress(state.key) || {}).pre || {};
    var okCount = 0;
    box.innerHTML = pre.map(function (q, qi) {
      var picked = saved.hasOwnProperty(qi) ? Number(saved[qi]) : null;
      var solved = picked !== null && picked === Number(q.a);
      if (solved) okCount += 1;
      var opts = (q.o || []).map(function (o, oi) {
        var cls = 'pre-opt';
        if (picked !== null) {
          if (oi === Number(q.a)) cls += ' right';
          else if (oi === picked) cls += ' wrong';
        }
        return '<button type="button" class="' + cls + '" data-q="' + qi + '" data-o="' + oi + '">' + esc(o) + '</button>';
      }).join('');
      return '<div class="pre-q"><p class="pre-t">' + (qi + 1) + '. ' + esc(q.q) + '</p>' +
        '<div class="pre-opts">' + opts + '</div>' +
        '<p class="pre-why"' + (picked !== null ? '' : ' hidden') + '>' + esc(q.why || '') + '</p></div>';
    }).join('') || '<p class="pre-empty">本实验暂无自测题。</p>';
    var sc = $('preScore');
    if (sc) sc.textContent = String(okCount);
    box.querySelectorAll('.pre-opt').forEach(function (b) {
      b.onclick = function () {
        var qi = Number(b.dataset.q), oi = Number(b.dataset.o);
        var cur = {};
        var old = (expProgress(state.key) || {}).pre || {};
        for (var k in old) if (old.hasOwnProperty(k)) cur[k] = old[k];
        cur[qi] = oi;
        patchProgress(state.key, { pre: cur });
        paintDoc();
      };
    });
  }

  /* 讲义正文/侧栏要在一屏内放下：内容偏多时按比例微缩（不裁切、不出滚动条） */
  var docFitTimer = 0;
  var docFontWait = false;
  /* 通用「装不下就整体微缩」：用于仿真台参数面板与引导正文，避免内部滚动/裁切 */
  function fitScroll(sel, minZ) {
    var el = document.querySelector(sel);
    if (!el) return;
    el.style.zoom = '';
    var guard = 0;
    while (guard < 5) {
      var k = el.clientHeight / el.scrollHeight;
      if (k >= 0.995 || k <= 0) break;
      var cur = parseFloat(el.style.zoom) || 1;
      var next = Math.max(minZ, cur * k * 0.998);
      if (Math.abs(next - cur) < 0.004) break;
      el.style.zoom = next.toFixed(3);
      guard++;
    }
    if ((parseFloat(el.style.zoom) || 1) >= 0.999) el.style.zoom = '';
    if (el.scrollHeight > el.clientHeight) {
      var cz = parseFloat(el.style.zoom) || 1;
      el.style.zoom = Math.max(minZ, cz * 0.985).toFixed(3);
    }
  }

  function fitSimPanels() {
    fitScroll('#paramsPanel .panel-body', 0.82);
    fitScroll('#guideCard .step-panel', 0.82);
    fitScroll('#viewSim .metrics .panel-body', 0.80);
    fitScroll('#viewSim .hints .panel-body', 0.80);
  }
  /* 侧栏实验列表自适应：矮屏（如 1280x720）按比例微缩，保证 9 个实验一屏看全、不出现滚动条 */
  function fitRail() {
    var list = document.querySelector('.rail-list');
    if (!list) return;
    list.style.zoom = '';
    var guard = 0;
    while (guard < 5) {
      var k = list.clientHeight / list.scrollHeight;
      if (k >= 0.995 || k <= 0) break;
      var cur = parseFloat(list.style.zoom) || 1;
      var next = Math.max(0.72, cur * k * 0.998);
      if (Math.abs(next - cur) < 0.004) break;
      list.style.zoom = next.toFixed(3);
      guard++;
    }
    if ((parseFloat(list.style.zoom) || 1) >= 0.999) list.style.zoom = '';
    /* 取整可能还差 1–2px，再收一点，确保末项底部不压线 */
    if (list.scrollHeight > list.clientHeight) {
      var cz = parseFloat(list.style.zoom) || 1;
      list.style.zoom = Math.max(0.72, cz * 0.985).toFixed(3);
    }
  }
  function docVisible() {
    var v = document.getElementById('viewDoc');
    return !!v && v.classList.contains('active');
  }

  function fitDocMain() {
    /* 讲义页不可见时高度测量为 0，绝不能据此缩放过——否则从仿真台切回来会缩成一团 */
    if (!docVisible()) {
      var m0 = document.querySelector('.doc-main');
      if (m0) m0.style.zoom = '';
      var s0 = document.querySelector('.doc-side');
      if (s0) s0.style.zoom = '';
      return;
    }
    fitDocCols();
    fitBox('.doc-side');
    /* 字体/数据异步到位后版式会变，补两轮重排测量 */
    clearTimeout(docFitTimer);
    docFitTimer = setTimeout(function () {
      fitDocCols();
      fitBox('.doc-side');
    }, 240);
    /* 字体（等宽/数学字体）没到位时换行位置不同，同一份讲义两次加载的缩放会差几个百分点。
       字体一就绪再收敛一次，缩放才能确定下来——否则回归基线会来回抖。 */
    if (document.fonts && document.fonts.status !== 'loaded' && !docFontWait) {
      docFontWait = true;
      document.fonts.ready.then(function () { docFontWait = false; fitDocMain(); });
    }
  }

  /* 讲义正文最大放大倍数：屏幕越大越允许放大，避免 1920/2560 上正文仍是 11px 小字 */
  function docZoomCap() {
    var w = window.innerWidth;
    if (w >= 1900) return 1.34;
    if (w >= 1600) return 1.24;
    if (w >= 1440) return 1.14;
    return 1.1;
  }

  /* 两列自适应：内容多则整体微缩、略少则轻微放大，始终一屏铺满、不裁切不滚动 */
  function fitDocCols() {
    var main = document.querySelector('.doc-main');
    if (!main) return;
    main.style.zoom = '';
    if (main.getBoundingClientRect().height < 40) return; /* 布局未就绪（隐藏/首帧），不做缩放判定 */
    var cols = main.querySelectorAll('.doc-col');
    for (var c = 0; c < cols.length; c++) cols[c].style.rowGap = '10px';

    /* 每列的“可容纳比”：容器高 ÷（卡片高之和 + 间距）。1 = 刚好铺满 */
    function minRatio() {
      var z = parseFloat(main.style.zoom) || 1, m = 99;
      for (var i = 0; i < cols.length; i++) {
        var col = cols[i], kids = col.children, n = kids.length;
        if (n < 2) continue;
        var H = col.getBoundingClientRect().height / z, sum = 0;
        for (var j = 0; j < n; j++) sum += kids[j].getBoundingClientRect().height / z;
        var gap = parseFloat(getComputedStyle(col).rowGap) || 10;
        var need = sum + gap * (n - 1);
        if (need > 0) {
          var k = H / need;
          if (k < m) m = k;
        }
      }
      return m === 99 ? 1 : m;
    }

    var guard = 0;
    while (guard < 4) {
      var r = minRatio();
      if (r > 0.988 && r < 1.04) break; /* 已经基本铺满 */
      var cur = parseFloat(main.style.zoom) || 1;
      var next = Math.max(0.4, Math.min(docZoomCap(), cur * r));
      if (Math.abs(next - cur) < 0.005) break;
      main.style.zoom = next.toFixed(3);
      guard++;
    }
    balanceDocGaps(cols, main);
    /* 分配间距后若仍溢出（取整/重排误差），按剩余比例再微缩一次，确保零裁切 */
    var r2 = minRatio();
    if (r2 < 0.998) {
      var cur2 = parseFloat(main.style.zoom) || 1;
      main.style.zoom = Math.max(0.4, cur2 * r2 * 0.995).toFixed(3);
      for (var c2 = 0; c2 < cols.length; c2++) cols[c2].style.rowGap = '10px';
      balanceDocGaps(cols, main);
    }
  }

  /* 富余高度均匀分给列内间距，铺满一屏、页面底部不留大片空白 */
  function balanceDocGaps(cols, main) {
    var z = parseFloat(main.style.zoom) || 1;
    for (var i = 0; i < cols.length; i++) {
      var col = cols[i], kids = col.children, n = kids.length;
      if (n < 2) continue;
      var H = col.getBoundingClientRect().height / z, sum = 0;
      for (var j = 0; j < n; j++) sum += kids[j].getBoundingClientRect().height / z;
      var gap = Math.max(10, Math.round((H - sum) / (n - 1)));
      col.style.rowGap = gap + 'px';
    }
  }

  function fitBox(sel) {
    var m = document.querySelector(sel);
    if (!m) return;
    m.style.zoom = '';
    var guard = 0;
    while (guard < 4) {
      var k = m.clientHeight / m.scrollHeight;
      if (k >= 0.996 || k <= 0) break;
      var cur = parseFloat(m.style.zoom) || 1;
      var next = Math.max(0.4, Math.min(1, cur * k * 0.999));
      if (Math.abs(next - cur) < 0.005) break;
      m.style.zoom = next.toFixed(3);
      guard++;
    }
  }

  function pad2(n) { return n < 10 ? '0' + n : String(n); }
  function stripStepNo(t) { return String(t || '').replace(/^第\s*\d+\s*步\s*[·.、:：]?\s*/, ''); }

  /* ---------------- 仿真台：参数控件 ---------------- */

  function buildControls() {
    var l = lab(state.key);
    var box = $('controls');
    box.innerHTML = l.ctl.map(function (c) {
      var v = state.vals[c.k];
      if (c.type === 'select') {
        return '<div class="ctl">' +
          '<label for="c_' + c.k + '">' + esc(c.label) + '</label>' +
          '<div class="sel-wrap"><select id="c_' + c.k + '" data-k="' + c.k + '">' +
          c.options.map(function (o) {
            return '<option value="' + esc(o[0]) + '"' + (String(o[0]) === String(v) ? ' selected' : '') + '>' +
              esc(o[1]) + '</option>';
          }).join('') +
          '</select></div></div>';
      }
      var pct = (Number(v) - c.min) / (c.max - c.min) * 100;
      return '<div class="ctl">' +
        '<label for="c_' + c.k + '">' + esc(c.label) + '<b id="v_' + c.k + '">' + fmtCtl(v) + '</b></label>' +
        '<input type="range" id="c_' + c.k + '" data-k="' + c.k + '" min="' + c.min + '" max="' + c.max +
        '" step="' + c.step + '" value="' + Number(v) + '" style="--p:' + pct + '%">' +
        '</div>';
    }).join('');

    box.querySelectorAll('select').forEach(function (s) {
      s.onchange = function () {
        state.vals[s.dataset.k] = s.value;
        persistVals();
        scheduleCompute();
      };
    });
    box.querySelectorAll('input[type=range]').forEach(function (r) {
      r.oninput = function () {
        var k = r.dataset.k;
        var c = ctlOf(k);
        var v = Number(r.value);
        state.vals[k] = v;
        var lab2 = $('v_' + k);
        if (lab2) lab2.textContent = fmtCtl(v);
        r.style.setProperty('--p', ((v - c.min) / (c.max - c.min) * 100) + '%');
        scheduleCompute();
      };
      r.onchange = function () { persistVals(); };
    });
  }

  function ctlOf(k) {
    var list = lab(state.key).ctl;
    for (var i = 0; i < list.length; i++) if (list[i].k === k) return list[i];
    return { min: 0, max: 1, step: 0.1 };
  }

  function fmtCtl(v) {
    var n = Number(v);
    if (!isFinite(n)) return String(v);
    return Number.isInteger(n) ? String(n) : n.toFixed(2).replace(/0$/, '');
  }

  function syncControls() {
    lab(state.key).ctl.forEach(function (c) {
      var node = $('c_' + c.k);
      if (!node) return;
      var v = state.vals[c.k];
      if (c.type === 'select') node.value = String(v);
      else {
        node.value = Number(v);
        node.style.setProperty('--p', ((Number(v) - c.min) / (c.max - c.min) * 100) + '%');
        var lab2 = $('v_' + c.k);
        if (lab2) lab2.textContent = fmtCtl(v);
      }
    });
    persistVals();
  }

  function persistVals() {
    patchProgress(state.key, { vals: state.vals });
  }

  /* ---------------- 仿真台：接口 ---------------- */

  function queryString() {
    var parts = ['exp=' + encodeURIComponent(state.key)];
    for (var k in state.vals) {
      if (!Object.prototype.hasOwnProperty.call(state.vals, k)) continue;
      parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(state.vals[k]));
    }
    // M1-3：种子随请求下发，内核据此做个体化参数扰动并回传实际生效值
    parts.push('seed=' + seedNow());
    return parts.join('&');
  }

  function scheduleCompute() {
    if (state.loading) { drain = true; }
    clearTimeout(computeTimer);
    computeTimer = setTimeout(compute, 150);
  }
  var drain = false;

  function compute() { computeInner(true); }

  function computeInner(allowRetry) {
    var seq = ++state.seq;
    state.loading = true;
    setStatus('computing');
    var t0 = performance.now();
    fetch('/api?' + queryString(), { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (d) {
        if (seq !== state.seq) return;
        state.lastMs = Math.round(performance.now() - t0);
        state.loading = false;
        if (!d || d.ok === false) {
          state.error = (d && d.error) || '内核返回失败';
          setStatus('error');
          paintSimError();
        } else {
          state.error = null;
          state.data = d;
          setStatus('ok');
          renderPayload();
          paintSeedFromData(d);
        }
        if (drain) { drain = false; scheduleCompute(); }
      })
      .catch(function (e) {
        if (seq !== state.seq) return;
        state.loading = false;
        /* 内核每次响应都带 Connection: close，浏览器偶发拿到空响应（Failed to fetch）；
           网络级失败先静默重试一次，别让刚进仿真台就误报「内核未连接」 */
        if (allowRetry) {
          setTimeout(function () { if (seq === state.seq) computeInner(false); }, 350);
          return;
        }
        state.error = '无法连接仓颉内核：' + (e && e.message ? e.message : e);
        setStatus('offline');
        paintSimError();
      });
  }

  function setStatus(mode) {
    var dot = $('statusDot'), txt = $('statusText');
    dot.className = 'led';
    if (mode === 'ok') { dot.classList.add('ok'); txt.textContent = '仓颉内核 · 已连接'; }
    else if (mode === 'computing') { dot.classList.add('busy'); txt.textContent = '仓颉内核 · 计算中…'; }
    else if (mode === 'error') { dot.classList.add('bad'); txt.textContent = '仓颉内核 · 参数不合法'; }
    else { dot.classList.add('bad'); txt.textContent = '仓颉内核 · 未连接'; }
    var tag = $('engineTag');
    if (tag) {
      tag.hidden = !(mode === 'ok' || mode === 'computing');
      tag.textContent = mode === 'computing' ? '计算中…' : '引擎响应 ' + state.lastMs + ' ms';
    }
  }

  /* ---------------- 仿真台：渲染 ---------------- */

  function renderPayload() {
    var d = state.data;
    var l = lab(state.key);
    $('simNum').textContent = l.num;
    $('expTitle').textContent = '实验' + l.num + ' · ' + (d.guide ? d.guide.title : l.name);
    $('expDesc').textContent = l.desc;

    var main = [], sub = [];
    (d.series || []).forEach(function (s) {
      s.x = s.x || s.xs || [];
      s.y = s.y || s.ys || [];
      if (s.panel === 1) sub.push(s); else main.push(s);
    });

    var mainName = dominantName(main);
    $('mainChartTitle').textContent = mainName || '时域波形';
    $('mainCard').classList.toggle('field', !!heatLabelOf(main));
    $('mainChartAxes').textContent = (d.xlabel || 't') + ' → ' + (d.ylabel || 'x');
    var dbMain = /谱|幅频|相频|\|X\|/.test(mainName || '') && /^(line|stem|dots)$/.test(mainStyle(main));
    $('btnDbMain').hidden = !dbMain;

    Charts.render($('mainChart'), main, {
      key: state.key + '|' + seriesSig(main),
      xlabel: d.xlabel || 't', ylabel: d.ylabel || 'x',
      xUnit: unitOf(d.xlabel), yUnit: '',
      dbable: dbMain, accent: '#2563eb', heatLabel: heatLabelOf(main), aspectEqual: !!heatLabelOf(main),
      meanRows: /^时间/.test(d.xlabel || ''),
      dc: (typeof d.dc === 'number' && isFinite(d.dc)) ? d.dc : null
    });

    if (sub.length) {
      $('subCard').hidden = false;
      $('subCard').classList.toggle('field', !!heatLabelOf(sub));
      var subName = dominantName(sub);
      $('subChartTitle').textContent = subName || '副图';
      $('subChartAxes').textContent = (d.xlabel2 || '') + ' → ' + (d.ylabel2 || '');
      var dbSub = /谱|幅频|相频|\|X\||频率响应/.test(subName || '') && /^(line|stem|dots)$/.test(mainStyle(sub));
      $('btnDbSub').hidden = !dbSub;
      Charts.render($('subChart'), sub, {
        key: state.key + '|' + seriesSig(sub),
        xlabel: d.xlabel2 || '', ylabel: d.ylabel2 || '',
        xUnit: unitOf(d.xlabel2), yUnit: '',
        dbable: dbSub, accent: '#0891b2', heatLabel: heatLabelOf(sub), aspectEqual: !!heatLabelOf(sub),
        meanRows: /^时间/.test(d.xlabel2 || '')
      });
    } else {
      $('subCard').hidden = true;
    }

    paintMetrics(d.metrics || []);
    paintHints(d.hints || []);
    paintGuide(d.guide);
    paintDoc();
    paintProgress();
    paintNav();

    fitSimPanels();
    setTimeout(fitSimPanels, 140);

    // 深链（?page=sim&step=n）只定位到该步的引导，参数由学生自己设置
  }

  function mainStyle(list) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].style !== 'vline') return list[i].style;
    }
    return 'line';
  }

  function dominantName(list) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].style !== 'vline' && list[i].style !== 'pole' && list[i].style !== 'zero') return list[i].name;
    }
    return list[0] ? list[0].name : '';
  }

  function seriesSig(list) {
    return list.map(function (s) { return s.name + ':' + s.style; }).join('|');
  }

  function heatLabelOf(list) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].style === 'heat') {
        if (state.key === 'state') return '速度模长';
        if (/z 平面/.test(list[i].name)) return '|X(z)|';
        if (/s 平面/.test(list[i].name)) return '|X(s)|';
        return '|X|';
      }
    }
    return '';
  }

  function unitOf(label) {
    var m = String(label || '').match(/\(([^)]+)\)/);
    return m ? m[1] : '';
  }

  function paintMetrics(list) {
    var box = $('metrics');
    var names = {};
    box.innerHTML = '';
    list.forEach(function (m) {
      if (names[m.k]) return;
      names[m.k] = 1;
      var card = document.createElement('div');
      card.className = 'metric';
      card.innerHTML = '<span class="m-k">' + esc(m.k) + '</span>' +
        '<b class="m-v">' + (m.t ? esc(m.t) : Charts.fmtValue(m.v)) + '</b>';
      box.appendChild(card);
    });
    if (!list.length) box.innerHTML = '<div class="metric empty">本实验暂无量化指标</div>';
  }

  function paintHints(list) {
    var card = $('hintCard');
    var body = $('hintList');
    if (!card || !body) return;
    if (!list.length) { card.hidden = true; return; }
    card.hidden = false;
    body.innerHTML = list.map(function (h) {
      return '<li>' + esc(h) + '</li>';
    }).join('');
    /* 矮屏（768/720）上提示条高度受限：整体微缩而不是裁切/隐藏滚动 */
    body.style.zoom = '';
    var box = body.parentNode;
    if (box && body.scrollHeight > box.clientHeight && box.clientHeight > 0) {
      var z = Math.max(0.72, (box.clientHeight - 3) / body.scrollHeight);
      body.style.zoom = z.toFixed(3);
      box.style.overflow = 'hidden';
    }
  }

  /* ---------------- 引导 ---------------- */

  function paintGuide(g) {
    if (!g) { $('stepTitle').textContent = '引导数据缺失'; return; }
    var steps = g.steps || [];
    var i = Math.min(state.step, steps.length - 1);
    state.step = i;
    var p = expProgress(state.key);
    var core = (g.core || 0);

    $('guideProgress').textContent = '第 ' + (i + 1) + ' / ' + steps.length + ' 步';
    $('guideBar').style.width = ((i + 1) / steps.length * 100) + '%';

    $('stepStrip').innerHTML = steps.map(function (s, k) {
      var ok = (p.done || []).indexOf(k + 1) >= 0;
      var extra = core > 0 && k + 1 > core ? ' extra' : '';
      return '<button class="step-dot' + (k === i ? ' current' : '') + (ok ? ' done' : '') + extra +
        '" data-i="' + k + '" title="' + esc(stripStepNo(s.title)) + (extra ? '（课后选做）' : '') +
        '">' + (ok ? '✓' : pad2(k + 1)) + '</button>';
    }).join('');
    $('stepStrip').querySelectorAll('.step-dot').forEach(function (b) {
      b.onclick = function () { gotoStep(Number(b.dataset.i)); };
    });
    var ch = $('coreHint');
    if (ch) {
      var gTrack = g.track || '';
      ch.textContent = core > 0 && core < steps.length
        ? gTrack + '：课内完成前 ' + core + ' 步即可，第 ' + (core + 1) + '–' + steps.length + ' 步为课后拓展。'
        : gTrack + '：本实验 ' + steps.length + ' 步建议完整做完。';
    }

    var s = steps[i];
    $('stepNo').textContent = pad2(i + 1);
    var isExtra = core > 0 && i + 1 > core;
    $('stepTitle').innerHTML = esc(stripStepNo(s.title)) + (isExtra ? '<span class="step-tag">课后</span>' : '');
    $('stepText').textContent = s.text;

    var eks = presetKeys(s.preset || '');
    $('stepDo').hidden = !s.expect;
    $('stepDoText').textContent = s.expect ? '把参数调整到本步状态后，先看图、再看指标，最后回到下面这条判据上核对。' : '';
    $('stepExpect').textContent = s.expect || '本步无硬性判据，以图上的现象为准。';

    /* M1-4：判据文本由内核下发（阈值只在后端），前端只负责展示 */
    var jb = $('stepJudge');
    if (jb) {
      var jt = s.judge || '';
      jb.hidden = !jt;
      if (jt) $('stepJudgeText').textContent = jt + '　达标才允许「标记完成」。';
    }

    if (eks.length) {
      $('stepPreset').hidden = false;
      $('presetChips').innerHTML = eks.map(function (kv) {
        var c = ctlOf(kv[0]);
        var label = c.label || kv[0];
        var val = kv[1];
        if (c.type === 'select') {
          (c.options || []).forEach(function (o) { if (String(o[0]) === String(val)) val = o[1]; });
        }
        return '<span class="pchip"><i>' + esc(label) + '</i>' + esc(val) + '</span>';
      }).join('');
    } else {
      $('stepPreset').hidden = true;
    }

    var pset = p.done || [];
    $('btnDone').textContent = pset.indexOf(i + 1) >= 0 ? '已标记 ✓' : '标记完成';
    $('btnDone').classList.toggle('done', pset.indexOf(i + 1) >= 0);
    $('btnPrev').disabled = i === 0;
    $('btnNext').disabled = i === steps.length - 1;
    syncUrl();
  }

  function presetKeys(preset) {
    var out = [];
    String(preset || '').split('&').forEach(function (pair) {
      if (!pair) return;
      var i = pair.indexOf('=');
      if (i < 0) return;
      var k = pair.slice(0, i);
      if (k === 'sub') return;             // sub 只切换后端视图，不当作参数展示
      out.push([k, decodeURIComponent(pair.slice(i + 1))]);
    });
    return out;
  }

  function gotoStep(i) {
    var steps = (state.data && state.data.guide ? state.data.guide.steps : []) || [];
    if (!steps.length) return;
    i = Math.max(0, Math.min(steps.length - 1, i));
    state.step = i;
    if (state.view !== 'sim') setView('sim');
    patchProgress(state.key, { step: i });
    paintGuide(state.data.guide);
    /* 切步只换引导，不动参数：本步要改哪些参数由「参数变更」清单提示，学生自己拖 */
  }

  /* M1-4 课中检查点：标记完成前先问内核，判据不达标就拦下并记一次失败 */
  function checkStep(n) {
    return fetch('/check?' + queryString() + '&step=' + n, { cache: 'no-store' })
      .then(function (r) {
        return r.json().then(function (j) { return j; }, function () { return { ok: false }; });
      })
      .catch(function () { return { ok: false }; });
  }

  function paintJudgeNote(text, bad) {
    var jb = $('stepJudge');
    if (!jb) return;
    if (text) {
      jb.hidden = false;
      $('stepJudgeText').textContent = text;
    }
    jb.classList.toggle('bad', !!bad);
  }

  function markDone() {
    var p = expProgress(state.key);
    var done = (p.done || []).slice();
    var n = state.step + 1;
    var at = done.indexOf(n);
    if (at >= 0) {                       // 取消标记：无需核验
      done.splice(at, 1);
      patchProgress(state.key, { done: done });
      paintGuide(state.data && state.data.guide);
      return;
    }
    var btn = $('btnDone');
    if (btn.classList.contains('checking')) return;
    btn.classList.add('checking');
    btn.disabled = true;
    checkStep(n).then(function (res) {
      btn.classList.remove('checking');
      btn.disabled = false;
      if (!res || res.ok === false) {
        /* 内核不可用时不能假装核验过：明确告知，按人工核对放行 */
        toast('内核未连接，按图核对后已标记（未自动核验）');
        accept(n);
        return;
      }
      if (res.pass || res.judged === false) {
        accept(n);
        if (res.judged === false) {
          toast('本步无自动判据，已按图上现象标记');
        } else {
          toast('判据达标：' + res.metric + ' = ' + res.actual);
        }
        return;
      }
      /* 判据不达标：拦住「标记完成」，表现记一次失败，说清差在哪 */
      var why = res.msg || ('判据 ' + (res.judge || '') + '，当前 ' + res.metric + ' = ' + res.actual);
      paintJudgeNote('未达标：' + why + '。请按本步参数重算后再核。', true);
      toast('判据未达标：' + (res.metric || '') + ' = ' + (res.actual || ''));
      submitRecord('fail');
    });

    function accept(k) {
      var d = (expProgress(state.key).done || []).slice();
      if (d.indexOf(k) < 0) d.push(k);
      patchProgress(state.key, { done: d });
      paintGuide(state.data && state.data.guide);
      submitRecord('pass');            // M1-1：标记完成即上报一条记录
    }
  }

  /* ---------------- 记录提交（M1-1）：POST /submit ---------------- */

  function setSubmitTag(text, mode) {
    var t = $('submitTag');
    if (!t) return;
    if (!text) {
      t.hidden = true;
      t.textContent = '';
      t.className = 'engine-tag submit-tag';
      return;
    }
    t.hidden = false;
    t.textContent = text;
    t.className = 'engine-tag submit-tag' + (mode ? ' ' + mode : '');
  }

  function payloadOf(verdict) {
    var w = who();
    var d = state.data;
    if (!w || !d) return null;
    var params = {};
    if (d.params) {
      for (var k in d.params) {
        if (Object.prototype.hasOwnProperty.call(d.params, k)) params[k] = d.params[k];
      }
    }
    return {
      sid: w.sid,
      name: w.name,
      'class': w.cls,
      exp: state.key,
      seed: (typeof d.seed === 'number' ? d.seed : seedNow()),
      step: state.step + 1,
      params: params,
      metrics: (d.metrics || []).map(function (m) {
        return { k: m.k, v: (typeof m.v === 'number' ? m.v : 0) };
      }),
      verdict: verdict,
      ts: new Date().toISOString()
    };
  }

  function postOnce(p) {
    return fetch('/submit', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
      body: JSON.stringify(p)
    }).then(function (r) {
      return r.json().then(function (j) { return { status: r.status, body: j }; });
    });
  }

  // 失败可见 + 最多 3 次退避重试（spec §4.2）
  function submitRecord(verdict) {
    if (!who()) { showWho(false); return; }
    var p = payloadOf(verdict);
    if (!p) return;
    var delays = [0, 1200, 2400, 4800];
    var tries = 0;
    setSubmitTag('记录提交中…', 'wait');
    function attempt() {
      tries += 1;
      postOnce(p).then(function (res) {
        if (res.body && res.body.ok) {
          setSubmitTag('记录已提交', 'ok');
          return;
        }
        if (res.status === 400) {
          var why = (res.body && res.body.error) || '字段不合法';
          setSubmitTag('记录被拒：' + why, 'bad');
          toast('提交失败：' + why);
          return;
        }
        retry();
      }).catch(retry);
    }
    function retry() {
      if (tries >= 3) {
        setSubmitTag('记录未提交（可重试）', 'bad');
        toast('提交失败：内核未连接，已重试 3 次');
        return;
      }
      setSubmitTag('记录重试中 ' + tries + '/3', 'wait');
      setTimeout(attempt, delays[Math.min(tries, delays.length - 1)]);
    }
    attempt();
  }

  /* ---------------- 提示气泡 ---------------- */

  var toastTimer = 0;
  function toast(msg) {
    var t = $('toast');
    if (!t) return;
    t.textContent = msg;
    t.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.classList.remove('show'); }, 1800);
  }

  /* ---------------- 启动与事件 ---------------- */

  function selectExp(key, view) {
    if (!key) return;
    var prevKey = state.key;
    state.key = key;
    state.vals = defaultsOf(key);
    var p = expProgress(key);
    state.step = Math.min(p.step || 0, (lab(key).stepCount || 1) - 1);
    paintNav();
    buildControls();
    if (key !== prevKey) {
      /* M2-5：门禁按实验各算各的——换实验要重新核验，不能带走上一个实验的解锁状态 */
      gate.allow = false;
      gate.checked = false;
      gate.done = 0;
      gate.total = 0;
      paintGateLock();
    }
    if (view) setView(view);
    compute();
    if (key !== prevKey) checkGate();   // 换实验后刷新「锁」标记（不阻塞视图切换）
    if (view !== 'sim') {
      // 讲义页也依赖 payload（guide）
      state.data = null;
    }
  }

  function paintSimError() {
    var box = $('metrics');
    if (box) {
      box.innerHTML = '<div class="metric error"><span class="m-k">' + esc(state.error || '计算失败') +
        '</span><b class="m-v">检查参数范围</b></div>';
    }
  }

  function bind() {
    document.querySelectorAll('.tab').forEach(function (t) {
      t.onclick = function () { setView(t.dataset.view); };
    });
    $('btnHeroSim').onclick = function () { enterSim(); };
    if ($('btnHeroDoc')) $('btnHeroDoc').onclick = function () { setView('doc'); };
    if ($('btnDocSim')) $('btnDocSim').onclick = function () { enterSim(expProgress(state.key).step || 0); };
    if ($('btnDocSim2')) $('btnDocSim2').onclick = function () { enterSim(expProgress(state.key).step || 0); };
    $('btnSimDoc').onclick = function () { setView('doc'); };
    $('btnDocPrev').onclick = function () { selectExp(LABS[(idxOf(state.key) + LABS.length - 1) % LABS.length].key, 'doc'); };
    $('btnDocNext').onclick = function () { selectExp(LABS[(idxOf(state.key) + 1) % LABS.length].key, 'doc'); };

    $('btnPrev').onclick = function () { gotoStep(state.step - 1); };
    $('btnNext').onclick = function () { gotoStep(state.step + 1); };
    $('btnDone').onclick = markDone;

    $('btnResetMain').onclick = function () { Charts.resetZoom($('mainChart')); };
    $('btnResetSub').onclick = function () { Charts.resetZoom($('subChart')); };
    $('btnDbMain').onclick = function () {
      Charts.setDb($('mainChart'), !Charts.dbEnabled($('mainChart')));
      $('btnDbMain').classList.toggle('on', Charts.dbEnabled($('mainChart')));
    };
    $('btnDbSub').onclick = function () {
      Charts.setDb($('subChart'), !Charts.dbEnabled($('subChart')));
      $('btnDbSub').classList.toggle('on', Charts.dbEnabled($('subChart')));
    };

    $('btnShot').onclick = saveImage;
    if ($('btnShotUp')) $('btnShotUp').onclick = uploadShot;
    $('btnExport').onclick = exportJson;

    $('btnHelp').onclick = function () { showHelp(true); };
    if ($('btnWho')) $('btnWho').onclick = function () { showWho(true); };
    if ($('btnWhoSave')) $('btnWhoSave').onclick = submitWho;
    if ($('whoSid')) {
      $('whoSid').onkeydown = function (e) { if (e.key === 'Enter') submitWho(); };
      $('whoNameInput').onkeydown = function (e) { if (e.key === 'Enter') submitWho(); };
      $('whoCls').onkeydown = function (e) { if (e.key === 'Enter') $('whoSid').focus(); };
    }
    $('btnCloseHelp').onclick = function () { showHelp(false); };
    $('btnStart').onclick = function () {
      if ($('chkNoMore').checked) localStorage.setItem('sigsyslab.helpSeen', '1');
      showHelp(false);
    };
    $('helpModal').addEventListener('click', function (e) {
      if (e.target.id === 'helpModal') showHelp(false);
    });

    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { showHelp(false); return; }
      if (state.view !== 'sim') return;
      if (e.target && /INPUT|SELECT|TEXTAREA/.test(e.target.tagName)) return;
      if (e.key === 'ArrowLeft') { gotoStep(state.step - 1); }
      if (e.key === 'ArrowRight') { gotoStep(state.step + 1); }
      var n = Number(e.key);
      if (n >= 1 && n <= 9 && LABS[n - 1]) selectExp(LABS[n - 1].key, 'sim');
    });

    window.addEventListener('resize', function () {
      Charts.redraw($('mainChart'));
      Charts.redraw($('subChart'));
      fitDocMain();
      fitRail();
      fitSimPanels();
    });
    fitRail();
    setTimeout(fitRail, 260);
  }

  function showHelp(on) {
    var m = $('helpModal');
    m.hidden = !on;
    document.body.classList.toggle('modal-open', on);
  }

  function saveImage() {
    var parts = [];
    var main = $('mainChart'), sub = $('subChart');
    var mimg = Charts.snapshot(main);
    if (!mimg) return;
    var load = function (src) {
      return new Promise(function (res) {
        var im = new Image();
        im.onload = function () { res(im); };
        im.src = src;
      });
    };
    var list = sub && !$('subCard').hidden ? [main, sub] : [main];
    Promise.all(list.map(function (c) { return load(Charts.snapshot(c)); })).then(function (imgs) {
      var pad = 28, head = 34, gap = 18;
      var width = Math.max.apply(null, imgs.map(function (i) { return i.width; })) + pad * 2;
      var height = head + imgs.reduce(function (a, i) { return a + i.height + gap; }, pad);
      var cv = document.createElement('canvas');
      cv.width = width; cv.height = height;
      var ctx = cv.getContext('2d');
      ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, width, height);
      ctx.fillStyle = '#0f172a';
      ctx.font = '600 15px "Segoe UI", "Microsoft YaHei", sans-serif';
      ctx.fillText($('expTitle').textContent, pad, 22);
      var y = head;
      imgs.forEach(function (im) { ctx.drawImage(im, pad, y); y += im.height + gap; });
      var a = document.createElement('a');
      a.href = cv.toDataURL('image/png');
      a.download = 'SigSysLab-' + lab(state.key).num + '-' + lab(state.key).name + '.png';
      a.click();
      toast('已导出当前视图 PNG');
    });
  }

  /* ---------------- 截图上报（M2-3）：1440×900 合成 → POST /shot ---------------- */

  function shotCanvas() {
    var load = function (src) {
      return new Promise(function (res, rej) {
        var im = new Image();
        im.onload = function () { res(im); };
        im.onerror = rej;
        im.src = src;
      });
    };
    var main = $('mainChart'), sub = $('subChart');
    var list = (sub && !$('subCard').hidden) ? [main, sub] : [main];
    return Promise.all(list.map(function (c) { return load(Charts.snapshot(c)); })).then(function (imgs) {
      var W = 1440, H = 900, pad = 48, top = 118;
      var cv = document.createElement('canvas');
      cv.width = W; cv.height = H;
      var ctx = cv.getContext('2d');
      ctx.fillStyle = '#0d1117';
      ctx.fillRect(0, 0, W, H);
      ctx.fillStyle = '#e6edf3';
      ctx.font = '600 28px "Segoe UI", "Microsoft YaHei", sans-serif';
      ctx.fillText($('expTitle').textContent, pad, 56);
      var g = (state.data && state.data.guide) || {};
      var stepNo = '0' + (state.step + 1);
      var sub1 = '第 ' + stepNo.slice(-2) + ' 步 · ' + (g.steps && g.steps[state.step] ? g.steps[state.step].title : '') ;
      ctx.fillStyle = '#8b98a8';
      ctx.font = '18px "Segoe UI", "Microsoft YaHei", sans-serif';
      ctx.fillText(sub1, pad, 88);
      var pstr = Object.keys(state.vals || {}).map(function (k) { return k + '=' + state.vals[k]; }).join('&');
      ctx.fillText(pstr, pad, 110);
      var areaW = W - pad * 2, areaH = H - top - pad;
      var widths = imgs.map(function (i) { return areaW; });
      var heights = imgs.map(function (i, n) { return i.height * (widths[n] / i.width); });
      var gap = 14;
      var sumH = heights.reduce(function (a, b) { return a + b; }, 0) + gap * (imgs.length - 1);
      var k = sumH > areaH ? areaH / sumH : 1;
      var y = top;
      imgs.forEach(function (im, n) {
        var w = widths[n] * k, h = heights[n] * k;
        ctx.drawImage(im, pad, y, w, h);
        y += h + gap * k;
      });
      return cv;
    });
  }

  function setShotTag(text, mode) {
    var t = $('shotTag');
    if (!t) return;
    if (!text) { t.hidden = true; t.textContent = ''; t.className = 'engine-tag shot-tag'; return; }
    t.hidden = false;
    t.textContent = text;
    t.className = 'engine-tag shot-tag' + (mode ? ' ' + mode : '');
  }

  function uploadShot() {
    var w = who();
    if (!w) { showWho(false); return; }
    if (!state.data) { toast('还没算完，稍等一下'); return; }
    setShotTag('截图合成中…', 'wait');
    shotCanvas().then(function (cv) {
      return new Promise(function (res) {
        cv.toBlob(function (b) { res(b); }, 'image/png');
      });
    }).then(function (blob) {
      var q = 'class=' + encodeURIComponent(w.cls) + '&exp=' + encodeURIComponent(state.key) +
        '&sid=' + encodeURIComponent(w.sid) + '&step=' + (state.step + 1);
      return fetch('/shot?' + q, {
        method: 'POST',
        headers: { 'Content-Type': 'image/png' },
        body: blob
      }).then(function (r) { return r.json(); });
    }).then(function (j) {
      if (j && j.ok) {
        setShotTag('截图已上报（第 ' + j.step + ' 步）', 'ok');
        toast('截图已上报：第 ' + j.step + ' 步 · ' + Math.round(j.bytes / 1024) + ' KB');
      } else {
        setShotTag('上报失败：' + ((j && j.error) || '未知原因'), 'bad');
      }
    }).catch(function () {
      setShotTag('上报失败：服务未连接', 'bad');
    });
  }

  /* ---------------- 随堂测验（M2-1）：/quiz 取题 → 内核判分 ---------------- */

  var quizState = { exp: '', items: [], done: {}, gate: false };

  function whoTag() {
    var w = who();
    return w ? w.cls + '.' + w.sid : 'local';
  }

  function quizKey(exp) {
    return 'sigsyslab.quiz.' + whoTag() + '.' + exp;
  }

  function quizTotalKey(exp) {
    return 'sigsyslab.quiztotal.' + whoTag() + '.' + exp;
  }

  function loadQuizProgress(exp) {
    var raw = null;
    try { raw = localStorage.getItem(quizKey(exp)); } catch (e) { raw = null; }
    try { quizState.done = raw ? JSON.parse(raw) : {}; } catch (e) { quizState.done = {}; }
    paintQuizBadge();
  }

  function saveQuizProgress() {
    try { localStorage.setItem(quizKey(quizState.exp), JSON.stringify(quizState.done)); } catch (e) { /* 隐私模式 */ }
    paintQuizBadge();
  }

  function quizCount() {
    var n = 0;
    for (var k in quizState.done) {
      if (Object.prototype.hasOwnProperty.call(quizState.done, k) && quizState.done[k]) n += 1;
    }
    return n;
  }

  // 内核未连时用本地记录兜底：题量在上次取题时记下来，读不到就按 3 题算
  function localQuizDone(exp) {
    var raw = null;
    try { raw = localStorage.getItem(quizKey(exp)); } catch (e) { raw = null; }
    var done = {};
    try { done = raw ? JSON.parse(raw) : {}; } catch (e) { done = {}; }
    var n = 0;
    for (var k in done) {
      if (Object.prototype.hasOwnProperty.call(done, k) && done[k]) n += 1;
    }
    return n;
  }

  function localQuizTotal(exp) {
    var raw = null;
    try { raw = localStorage.getItem(quizTotalKey(exp)); } catch (e) { raw = null; }
    var n = raw ? parseInt(raw, 10) : 0;
    return (isFinite(n) && n > 0) ? n : 3;
  }

  function saveQuizTotal(exp, n) {
    if (!exp || !n) return;
    try { localStorage.setItem(quizTotalKey(exp), String(n)); } catch (e) { /* 忽略 */ }
  }

  function paintQuizBadge() {
    if ($('quizBadge')) $('quizBadge').textContent = quizCount();
    if ($('quizTotal')) $('quizTotal').textContent = quizState.items.length || 3;
  }

  function openQuiz(gateMode) {
    if (!who()) { showWho(true, 'gate'); return; }
    quizState.gate = !!gateMode;
    $('quizModal').hidden = false;
    paintQuizMode();
    loadQuizProgress(state.key);
    fetch('/quiz?exp=' + encodeURIComponent(state.key), { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (j) {
        quizState.exp = state.key;
        quizState.items = (j && j.items) || [];
        saveQuizTotal(quizState.exp, quizState.items.length);
        if (!gate.total) gate.total = quizState.items.length;
        paintQuizBadge();
        paintQuiz();
        paintQuizMode();
      })
      .catch(function () {
        $('quizList').innerHTML = '<p class="body-text">读不到题库：请确认服务在运行（/quiz 由仓颉内核提供）。</p>';
      });
  }

  // 门禁模式：标题、进度条都改成「必须完成」，关闭 / 重做按钮隐藏，露出「进入仿真台」
  function paintQuizMode() {
    var on = !!quizState.gate;
    var card = $('quizModal') ? $('quizModal').querySelector('.modal') : null;
    if (card) card.classList.toggle('gate', on);
    if ($('quizTitle')) $('quizTitle').textContent = on ? '随堂测验 · 进入仿真台前必须完成' : '随堂测验 · 内核判分';
    if ($('quizSub')) $('quizSub').textContent = on
      ? '答对全部题目才解锁仿真台；判分与解析由仓颉内核给出'
      : '作答后由仓颉内核判分，答对计入总分（20 分）';
    if ($('quizGate')) $('quizGate').hidden = !on;
    if ($('btnCloseQuiz')) $('btnCloseQuiz').hidden = on;
    if ($('btnQuizClose2')) $('btnQuizClose2').hidden = on;
    if ($('btnQuizAgain')) $('btnQuizAgain').hidden = on;
    if ($('btnQuizEnter')) $('btnQuizEnter').hidden = !on;
    if ($('quizFoot')) {
      $('quizFoot').textContent = on
        ? '全部答对后才能进入仿真台；答错可重答同一题'
        : '同题可重答，取最高一次计分';
    }
    paintGateLock();
  }

  function paintQuiz() {
    var list = quizState.items;
    if (!list.length) { $('quizList').innerHTML = '<p class="body-text">本实验暂无题库。</p>'; return; }
    $('quizList').innerHTML = list.map(function (q) {
      var body = '';
      if (q.kind === 'number') {
        body = '<div class="q-num"><input type="text" inputmode="decimal" id="qIn' + q.id + '" placeholder="填入数值" autocomplete="off">' +
          '<button class="btn primary sm" data-qid="' + q.id + '" data-kind="number">提交</button></div>';
      } else {
        var type = q.kind === 'multi' ? 'checkbox' : 'radio';
        body = '<div class="q-opts">' + q.opts.map(function (o, i) {
          return '<label class="q-opt"><input type="' + type + '" name="q' + q.id + '" value="' + i + '"><span>' +
            '<b>' + String.fromCharCode(65 + i) + '</b>' + esc(o) + '</span></label>';
        }).join('') + '</div>' +
          '<div class="q-num"><button class="btn primary sm" data-qid="' + q.id + '" data-kind="' + q.kind + '">提交</button></div>';
      }
      return '<article class="q-card" id="qCard' + q.id + '">' +
        '<div class="q-head"><span class="q-no">Q' + q.id + '</span>' +
        '<span class="q-kind">' + (q.kind === 'single' ? '单选' : (q.kind === 'multi' ? '多选' : '数值填空')) + '</span>' +
        '<span class="q-mark" id="qMark' + q.id + '"></span></div>' +
        '<p class="q-stem">' + esc(q.stem) + '</p>' + body +
        '<p class="q-why" id="qWhy' + q.id + '" hidden></p>' +
        '</article>';
    }).join('');
    $('quizList').querySelectorAll('button[data-qid]').forEach(function (b) {
      b.onclick = function () { submitQuizItem(parseInt(b.getAttribute('data-qid'), 10), b.getAttribute('data-kind')); };
    });
    for (var k in quizState.done) {
      if (Object.prototype.hasOwnProperty.call(quizState.done, k) && quizState.done[k]) markQuiz(parseInt(k, 10), true, '');
    }
  }

  function markQuiz(qid, ok, why) {
    var m = $('qMark' + qid);
    if (m) {
      m.textContent = ok ? '已答对' : '答错，可再试';
      m.className = 'q-mark ' + (ok ? 'ok' : 'bad');
    }
    if (why) {
      var w = $('qWhy' + qid);
      if (w) { w.hidden = false; w.textContent = '解析：' + why; }
    }
  }

  function submitQuizItem(qid, kind) {
    var w = who();
    if (!w) { showWho(false); return; }
    var q = null;
    quizState.items.forEach(function (it) { if (it.id === qid) q = it; });
    if (!q) return;
    var p = { sid: w.sid, name: w.name, 'class': w.cls, exp: state.key, qid: qid };
    if (kind === 'number') {
      var box = $('qIn' + qid);
      var v = box ? parseFloat(box.value) : NaN;
      if (!isFinite(v)) { toast('先填一个数值'); return; }
      p.value = v;
    } else {
      var picked = [];
      $('quizList').querySelectorAll('input[name="q' + qid + '"]:checked').forEach(function (el) {
        picked.push(parseInt(el.value, 10));
      });
      if (!picked.length) { toast('先选择答案'); return; }
      p.answer = picked;
    }
    fetch('/quiz', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
      body: JSON.stringify(p)
    }).then(function (r) { return r.json(); }).then(function (j) {
      if (!j || !j.ok) { toast('提交失败：' + ((j && j.error) || '未知原因')); return; }
      quizState.done[qid] = j.score > 0 ? 1 : (quizState.done[qid] || 0);
      saveQuizProgress();
      markQuiz(qid, j.correct, j.explain);
      /* 门禁模式：答对全部题目即解锁仿真台（结论与内核 /gate 一致） */
      var unlocked = false;
      if (quizState.gate && quizState.exp === state.key && who()) {
        gate.total = quizState.items.length || gate.total;
        gate.done = quizCount();
        gate.allow = gate.done >= gate.total;
        paintGateLock();
        unlocked = gate.allow;
      }
      if (unlocked) {
        toast('随堂测验全部答对，仿真台已解锁');
      } else {
        toast(j.correct ? 'Q' + qid + ' 答对 +1' : 'Q' + qid + ' 未答对，看看解析再试');
      }
    }).catch(function () { toast('提交失败：服务未连接'); });
  }

  function bindQuiz() {
    if (!$('btnQuiz')) return;
    $('btnQuiz').onclick = function () { openQuiz(false); };
    if ($('btnCloseQuiz')) $('btnCloseQuiz').onclick = function () {
      if (quizState.gate) return;      // 门禁模式必须做完才能关
      $('quizModal').hidden = true;
      quizState.gate = false;
    };
    if ($('btnQuizClose2')) $('btnQuizClose2').onclick = function () {
      if (quizState.gate) return;
      $('quizModal').hidden = true;
      quizState.gate = false;
    };
    if ($('btnQuizAgain')) $('btnQuizAgain').onclick = function () {
      if (quizState.gate) return;
      quizState.done = {};
      saveQuizProgress();
      paintQuiz();
    };
    if ($('btnQuizEnter')) $('btnQuizEnter').onclick = function () {
      $('quizModal').hidden = true;
      quizState.gate = false;
      enterSim();                      // 再问一次内核，以服务端记录为准
    };
  }

  /* ---------------- 入口门禁（M2-5）：先登录、再完成随堂测验，才进仿真台 ---------------- */
  //   结论以服务端 /gate 为准（换成别的浏览器 / 清了缓存也依然有效）；
  //   内核未连时退回本地进度，并如实标注「未自动核验」，不假装放行也不假装拦截。

  var gate = {
    allow: false, logged: false, teacher: false, offline: false,
    total: 0, done: 0, missing: [],
    checked: false, busy: false, whoMode: false, pendingStep: null
  };

  function gateQuery() {
    var w = who();
    var q = '?exp=' + encodeURIComponent(state.key);
    if (w) {
      q += '&class=' + encodeURIComponent(w.cls) + '&sid=' + encodeURIComponent(w.sid);
    }
    if (state.teacher.token) q += '&token=' + encodeURIComponent(state.teacher.token);
    return q;
  }

  function checkGate() {
    var w = who();
    return fetch('/gate' + gateQuery(), { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (j) {
        if (!j || j.ok === false) throw new Error('gate 返回失败');
        gate.checked = true;
        gate.offline = false;
        gate.logged = !!w;
        gate.teacher = !!j.teacher;
        gate.total = j.total || 0;
        gate.done = j.done || 0;
        gate.missing = j.missing || [];
        gate.allow = !!j.allow;
        paintGateLock();
        return gate;
      })
      .catch(function () {
        gate.checked = true;
        gate.offline = true;
        gate.teacher = false;
        gate.logged = !!w;
        gate.total = localQuizTotal(state.key);
        gate.done = w ? localQuizDone(state.key) : 0;
        gate.missing = [];
        gate.allow = !!w && gate.total > 0 && gate.done >= gate.total;
        paintGateLock();
        return gate;
      });
  }

  function paintGateLock() {
    var on = $('tabLock');
    if (on) on.hidden = gate.allow;
    var tab = document.querySelector('.tab[data-view="sim"]');
    if (tab) {
      tab.classList.toggle('locked', !gate.allow);
      tab.title = gate.allow
        ? '进入仿真台'
        : (gate.logged ? '先完成本实验的随堂测验才能进入' : '先登录（班级 / 学号 / 姓名）才能进入');
    }
    var total = gate.total || quizState.items.length || 3;
    if ($('quizGateDone')) $('quizGateDone').textContent = String(gate.done || 0);
    if ($('quizGateTotal')) $('quizGateTotal').textContent = String(total);
    var enter = $('btnQuizEnter');
    if (enter) enter.disabled = !gate.allow;
  }

  // 所有「去仿真台」的入口（顶栏页签、总览按钮、讲义页按钮、深链）都走这里
  function enterSim(step) {
    if (typeof step === 'number' && isFinite(step)) gate.pendingStep = Math.max(0, step);
    if (gate.busy) return;
    gate.busy = true;
    checkGate().then(function () {
      gate.busy = false;
      if (gate.allow) { commitSimEntry(); return; }
      if (!gate.logged) { showWho(true, 'gate'); return; }
      openQuiz(true);
    });
  }

  function commitSimEntry() {
    var s = gate.pendingStep;
    gate.pendingStep = null;
    if (gate.offline) toast('内核未连接：门禁按本地记录核对放行');
    if (typeof s === 'number') {
      if (state.data && state.data.guide) { gotoStep(s); return; }
      state.step = s;
      setView('sim', true);
      scheduleCompute();
      return;
    }
    setView('sim', true);
  }

  // 身份被改过：重新核验，不通过就退出仿真台，避免沿用上一个人的解锁状态
  function recheckGate() {
    checkGate().then(function () {
      if (state.view === 'sim' && !gate.allow) {
        setView('doc', true);
        toast('身份已更新：完成该学号的随堂测验后才能进入仿真台');
      }
    });
  }

  function exportJson() {    if (!state.data) { toast('还没有可导出的结果'); return; }
    var g = state.data.guide || {};
    var p = expProgress(state.key);
    var w = who();
    var payload = {
      platform: 'SigSysLab',
      exportedAt: new Date().toISOString(),
      student: w ? { sid: w.sid, name: w.name, cls: w.cls } : null,
      experiment: { key: state.key, num: lab(state.key).num, title: g.title || lab(state.key).name },
      seed: (typeof state.data.seed === 'number' ? state.data.seed : seedNow()),
      params: state.data.params || state.vals,
      controls: state.vals,
      metrics: state.data.metrics,
      hints: state.data.hints,
      seriesMeta: (state.data.series || []).map(function (s) {
        return { name: s.name, style: s.style, panel: s.panel, points: (s.x || []).length };
      }),
      guide: { currentStep: state.step + 1, stepsDone: (p.done || []).sort(function (a, b) { return a - b; }) },
      engineResponseMs: state.lastMs
    };
    var blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'SigSysLab-' + lab(state.key).num + '-result.json';
    a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); }, 2000);
    toast('已导出结果 JSON');
  }

  /* ---------------- 教师看板（M1-5，?page=teacher） ---------------- */

  function setTeachStat(text, mode) {
    var s = $('teachStat');
    if (!s) return;
    s.textContent = text || '—';
    s.className = 'engine-tag' + (mode ? ' ' + mode : '');
  }

  function teachEmptyRow(msg) {
    $('teachRows').innerHTML = '<tr><td colspan="9" class="tbl-empty">' + esc(msg) + '</td></tr>';
    $('teachCount').textContent = '—';
  }

  function fmtWhen(iso) {
    if (!iso) return '—';
    var m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(iso);
    return m ? (m[2] + '-' + m[3] + ' ' + m[4] + ':' + m[5]) : iso;
  }

  function paintTeachFilters() {
    var t = state.teacher;
    var d = t.data || {};
    var classes = d.classes || [];
    var exps = d.exps || [];
    var box = $('teachFilters');
    if (!box) return;
    var html = '<div class="ctl"><label for="teachCls">班级</label><div class="sel-wrap"><select id="teachCls">';
    if (classes.length) {
      html += classes.map(function (c) {
        return '<option value="' + esc(c) + '"' + (c === t.cls ? ' selected' : '') + '>' + esc(c) + '</option>';
      }).join('');
    } else {
      html += '<option value="">（data 目录下还没有班级）</option>';
    }
    html += '</select></div></div><div class="ctl"><label for="teachExp">实验</label><div class="sel-wrap"><select id="teachExp">';
    if (exps.length) {
      html += exps.map(function (k) {
        var l = lab(k);
        var label = l ? (l.num + ' · ' + l.name) : k;
        return '<option value="' + esc(k) + '"' + (k === t.exp ? ' selected' : '') + '>' + esc(label) + '</option>';
      }).join('');
    } else {
      html += '<option value="">（该班级还没有实验记录）</option>';
    }
    html += '</select></div></div>';
    box.innerHTML = html;
    if ($('teachCls')) {
      $('teachCls').onchange = function () {
        state.teacher.cls = this.value;
        state.teacher.exp = '';
        loadBoard();
      };
    }
    if ($('teachExp')) {
      $('teachExp').onchange = function () {
        state.teacher.exp = this.value;
        loadBoard();
      };
    }
  }

  function paintTeachKpis() {
    var d = state.teacher.data || {};
    var rows = d.rows || [];
    var done = 0, fail = 0;
    rows.forEach(function (r) { done += (r.steps || []).length; fail += r.fail || 0; });
    var total = d.stepTotal || 0;
    var avg = rows.length ? (done / rows.length).toFixed(1) : '0.0';
    $('teachKpis').innerHTML = [
      ['学生数', rows.length],
      ['达标步骤数', done],
      ['人均达标步', avg],
      ['整班完成率', total > 0 && rows.length ? Math.round(done / (rows.length * total) * 100) + '%' : '—'],
      ['提交记录', d.submits || 0],
      ['判据失败', fail]
    ].map(function (kv) {
      return '<div class="metric"><span class="m-k">' + esc(kv[0]) + '</span><b class="m-v">' + esc(kv[1]) + '</b></div>';
    }).join('');
  }

  function paintTeachRows() {
    var d = state.teacher.data || {};
    var rows = d.rows || [];
    var total = d.stepTotal || 0;
    if (!rows.length) {
      teachEmptyRow('该班级 / 实验还没有学生提交记录（学生点「标记完成」并上报后这里才有数据）');
      return;
    }
    $('teachCount').textContent = rows.length + ' 人 · 跳过 ' + total + ' 步';
    var t = state.teacher;
    var tq = 'class=' + encodeURIComponent(t.cls || '') + '&exp=' + encodeURIComponent(t.exp || '') +
      '&token=' + encodeURIComponent(t.token || '');
    $('teachRows').innerHTML = rows.map(function (r) {
      var pass = (r.steps || []).length;
      var rate = total > 0 ? pass / total : 0;
      var cls = rate >= 1 ? 'ok' : (rate > 0 ? 'warn' : 'bad');
      var sc = r.score || {};
      var quiz = (r.quizTotal || d.quizTotal || 0);
      var shotNeed = total;
      var rep = r.report || '—';
      var repCls = rep.indexOf('齐全') === 0 ? 'ok' : (rep.indexOf('缺') === 0 ? 'warn' : '');
      var repHref = '/report?' + tq + '&sid=' + encodeURIComponent(r.sid) +
        '&name=' + encodeURIComponent(r.name || '');
      return '<tr>' +
        '<td class="sid">' + esc(r.sid) + '</td>' +
        '<td class="name">' + esc(r.name || '—') + '</td>' +
        '<td class="num">' + pass + ' / ' + total + '</td>' +
        '<td class="num ' + cls + '">' + (total > 0 ? Math.round(rate * 100) + '%' : '—') + '</td>' +
        '<td class="num">' + (r.quizScore || 0).toFixed(1) + ' / ' + quiz + '</td>' +
        '<td class="num">' + (r.shots || 0) + ' / ' + shotNeed + '</td>' +
        '<td class="' + repCls + '">' + esc(rep) + '</td>' +
        '<td class="num"><b>' + (typeof sc.total === 'number' ? sc.total.toFixed(1) : '—') + '</b></td>' +
        '<td><a class="rep-link" href="' + repHref + '" target="_blank" rel="noopener">下载报告</a></td>' +
        '<td class="num">' + (r.submits || 0) + '</td>' +
        '<td class="num' + (r.fail ? ' bad' : '') + '">' + (r.fail || 0) + '</td>' +
        '<td>' + esc(fmtWhen(r.last)) + '</td>' +
        '<td class="num">' + (typeof r.minutes === 'number' ? r.minutes.toFixed(1) : '—') + '</td>' +
        '<td class="num">' + (r.seed || '—') + '</td>' +
        '</tr>';
    }).join('');
  }

  function paintTeachDenied(msg) {
    state.teacher.data = null;
    setTeachStat('未授权', 'bad');
    setTeachCsv(false);
    $('teachKpis').innerHTML = '';
    paintTeachFilters();
    teachEmptyRow(msg);
  }

  function setTeachCsv(on) {
    var b = $('btnTeachCsv');
    if (b) b.disabled = !on;
    var z = $('btnTeachZip');
    if (z) z.disabled = !on;
  }

  function loadBoard() {
    var t = state.teacher;
    if (!t.token) {
      setTeachStat('待输入口令', 'wait');
      teachEmptyRow('教师看板需要口令：在右上输入框填口令（默认 teacher，服务端可用 SIGSYSLAB_TOKEN 覆盖），或在地址后加 &token=你的口令。');
      return;
    }
    var q = 'class=' + encodeURIComponent(t.cls || '') + '&exp=' + encodeURIComponent(t.exp || '') +
      '&token=' + encodeURIComponent(t.token);
    setTeachStat('载入中…', 'wait');
    fetch('/board?' + q, { cache: 'no-store' })
      .then(function (r) {
        return r.json().then(function (j) { return { status: r.status, body: j }; }, function () {
          return { status: r.status, body: null };
        });
      })
      .then(function (res) {
        if (res.status === 403) {
          paintTeachDenied('口令不正确（服务端默认 teacher，可用环境变量 SIGSYSLAB_TOKEN 覆盖）。');
          $('teachToken').classList.add('bad');
          return;
        }
        if (!res.body || !res.body.ok) {
          setTeachStat('内核未连接', 'bad');
          teachEmptyRow('读不到看板数据：请确认服务在运行，且 data 目录可读。');
          return;
        }
        $('teachToken').classList.remove('bad');
        var d = res.body;
        /* 两级选择：先自动落到第一个班级，再落到该班第一个有记录的实验 */
        if (!t.cls && (d.classes || []).length) {
          t.cls = d.classes[0];
          loadBoard();
          return;
        }
        var exps = d.exps || [];
        if (t.cls && exps.length && exps.indexOf(t.exp) < 0) {
          t.exp = exps[0];
          loadBoard();
          return;
        }
        t.data = d;
        t.cls = d['class'] || t.cls;
        t.exp = d.exp || t.exp;
        setTeachStat('已更新 ' + new Date().toTimeString().slice(0, 5), 'ok');
        setTeachCsv(true);
        paintTeachFilters();
        paintTeachKpis();
        paintTeachRows();
        syncUrl();
      })
      .catch(function () {
        setTeachStat('内核未连接', 'bad');
        teachEmptyRow('请求失败：请确认 main.exe serve 正在运行。');
      });
  }

  function exportCsv() {
    var t = state.teacher;
    if (!t.token) { toast('先输入教师口令'); return; }
    var q = 'class=' + encodeURIComponent(t.cls || '') + '&exp=' + encodeURIComponent(t.exp || '') +
      '&token=' + encodeURIComponent(t.token);
    var a = document.createElement('a');
    a.href = '/export.csv?' + q;
    a.download = 'SigSysLab-' + (t.cls || 'all') + '-' + (t.exp || 'all') + '.csv';
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    toast('已导出 CSV（UTF-8 BOM，可直接用 Excel 打开）');
  }

  function bindTeacher() {
    var tk = $('teachToken');
    if (!tk) return;
    tk.value = state.teacher.token;
    tk.onchange = function () {
      state.teacher.token = this.value.trim();
      try { localStorage.setItem('sigsyslab.token', state.teacher.token); } catch (e) { /* 隐私模式忽略 */ }
      loadBoard();
    };
    tk.onkeydown = function (e) {
      if (e.key === 'Enter') { this.onchange(); }
    };
    $('btnTeachLoad').onclick = loadBoard;
    $('btnTeachCsv').onclick = exportCsv;
    if ($('btnTeachZip')) $('btnTeachZip').onclick = exportArchive;
  }

  /* 归档导出（M2-4）：全班一个 zip，每人 报告.docx + 结果.json + 截图/ */
  function exportArchive() {
    var t = state.teacher;
    if (!t.token) { toast('先输入教师口令'); return; }
    if (!t.cls || !t.exp) { toast('先选班级与实验'); return; }
    var q = 'class=' + encodeURIComponent(t.cls) + '&exp=' + encodeURIComponent(t.exp) +
      '&token=' + encodeURIComponent(t.token);
    toast('正在打包全班归档…');
    fetch('/archive.zip?' + q, { cache: 'no-store' }).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.blob();
    }).then(function (b) {
      var url = URL.createObjectURL(b);
      var a = document.createElement('a');
      a.href = url;
      a.download = 'SigSysLab-' + t.cls + '-' + t.exp + '.zip';
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      setTimeout(function () { URL.revokeObjectURL(url); }, 4000);
      toast('归档已导出：' + Math.round(b.size / 1048576 * 10) / 10 + ' MB');
    }).catch(function () { toast('归档导出失败：服务未连接或口令不正确'); });
  }

  /* ---------------- 初始化 ---------------- */

  function boot() {
    el.nav = $('nav');
    Charts.mount($('mainChart'), { legend: $('mainLegend'), probe: makeProbe($('mainWrap')) });
    Charts.mount($('subChart'), { legend: $('subLegend'), probe: makeProbe($('subWrap')) });

    var q = new URLSearchParams(location.search);
    var key = q.get('exp');
    if (!LABS.some(function (l) { return l.key === key; })) key = 'signal';
    var view = q.get('page');
    if (['home', 'doc', 'sim', 'teacher'].indexOf(view) < 0) view = 'home';
    var stepQ = parseInt(q.get('step'), 10);

    /* 教师看板口令：地址优先，其次本地记住的（?token= 可手工传给同事） */
    state.teacher.token = q.get('token') || (function () {
      try { return localStorage.getItem('sigsyslab.token') || ''; } catch (e) { return ''; }
    })();
    if (q.get('token')) {
      try { localStorage.setItem('sigsyslab.token', state.teacher.token); } catch (e) { /* 忽略 */ }
    }
    if (view === 'teacher') {
      state.teacher.cls = q.get('class') || '';
      state.teacher.exp = q.get('exp') || '';
    }

    state.key = key;
    state.vals = defaultsOf(key);
    var p = expProgress(key);
    state.step = isFinite(stepQ) ? Math.max(0, stepQ - 1) : (p.step || 0);

    buildControls();
    paintNav();
    paintProgress();
    paintWho();
    paintSeed();
    $('kpiSteps').textContent = totalSteps();
    $('kpiMinutes').textContent = LABS.reduce(function (a, l) { return a + (l.minutes || 0); }, 0);
    bind();
    bindTeacher();
    bindQuiz();
    paintGateLock();               // 未核验前先按「锁定」显示，核验通过后自动解锁
    if (view === 'sim') {
      /* M2-5：仿真台不直接打开——先登录、再做随堂测验，通过了才真正切过去 */
      enterSim(isFinite(stepQ) ? Math.max(0, stepQ - 1) : null);
    } else {
      setView(view);
      checkGate();                 // 只用于刷新页签上的「锁」标记
    }

    if (view !== 'teacher') {
      if (!who() && view !== 'sim') {
        showWho(false);            // 首次进入先登记班级 / 学号 / 姓名（M1-2）；仿真台的登录交给门禁
      } else if (who() && !localStorage.getItem('sigsyslab.helpSeen') && !location.search) {
        showHelp(true);
      }
    }

    compute();

    loadCatalog();

    /* Service Worker：只缓存静态外壳，离线时还能打开页面；端口 / file:// 下失败就静默跳过 */
    if (window.isSecureContext && 'serviceWorker' in navigator) {
      navigator.serviceWorker.register('sw.js').catch(function () { /* 忽略注册失败 */ });
    }
  }

  /* 课内必做 / 课后选做与课内步数由内核下发（/api?exp=catalog），避免前端另抄一份 */
  function loadCatalog() {
    fetch('/api?exp=catalog', { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (d) {
        (d.catalog || []).forEach(function (c) {
          var l = null;
          for (var i = 0; i < LABS.length; i++) if (LABS[i].key === c.key) l = LABS[i];
          if (!l) return;
          l.track = c.track || l.track;
          l.core = c.core || l.core;
        });
        paintNav();
        if (state.view === 'doc') paintDoc();
      })
      .catch(function () { /* 离线时保持 labs.js 里的默认值 */ });
  }

  function makeProbe(wrap) {
    var d = document.createElement('div');
    d.className = 'probe';
    d.hidden = true;
    wrap.appendChild(d);
    return d;
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
