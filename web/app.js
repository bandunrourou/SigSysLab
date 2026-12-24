/* 仓颉《信号与系统》虚拟仿真系统 —— 前端可视化层
 * 所有数据来自仓颉引擎 /api，本文件只做参数交互与 Canvas 绘图。 */

const API = location.protocol === 'file:' ? 'http://127.0.0.1:8770' : '';

const SIG_OPTIONS = [
  ['sine', '正弦波'], ['cosine', '余弦波'], ['square', '方波'], ['triangle', '三角波'],
  ['saw', '锯齿波'], ['pulse', '矩形脉冲'], ['sinc', 'Sa(t) / sinc'], ['expdecay', '指数衰减'],
  ['chirp', '线性调频 chirp'], ['noise', '白噪声'], ['step', '阶跃信号'],
  ['impulse', '冲激信号'], ['am', '调幅波']
];
const WIN_OPTIONS = [['rect', '矩形窗'], ['hann', 'Hann 窗'], ['hamming', 'Hamming 窗'],
  ['blackman', 'Blackman 窗'], ['bartlett', 'Bartlett 窗']];
const SELECT_N = [['256', '256'], ['512', '512'], ['1024', '1024'], ['2048', '2048']];

const EXPS = [
  {
    key: 'signal', num: '01', name: '典型信号与基本运算',
    desc: '观察正弦、方波、脉冲、sinc、chirp 等典型信号，以及尺度、时移、反转、微积分、叠加与相乘运算',
    ctl: [
      { k: 'kind', label: '信号类型', type: 'select', options: SIG_OPTIONS, def: 'sine' },
      { k: 'op', label: '信号运算', type: 'select', def: 'gen', options: [
        ['gen', '仅显示原信号'], ['scale', '尺度变换 x(at+b)'], ['shift', '时移 x(t-t0)'],
        ['reverse', '时间反转 x(-t)'], ['diff', '数值微分'], ['integral', '数值积分'],
        ['add', '叠加第二正弦'], ['am', '与调制信号相乘']] },
      { k: 'freq', label: '频率 f (Hz)', type: 'range', min: 0.5, max: 20, step: 0.5, def: 2 },
      { k: 'amp', label: '幅度 A', type: 'range', min: 0.1, max: 2, step: 0.1, def: 1 },
      { k: 'duty', label: '占空比 / 调制度', type: 'range', min: 0.1, max: 0.9, step: 0.05, def: 0.5 },
      { k: 'a', label: '尺度因子 a', type: 'range', min: 0.25, max: 4, step: 0.25, def: 2 },
      { k: 'shift', label: '时移 t0 (s)', type: 'range', min: -1, max: 1, step: 0.05, def: 0.25 },
      { k: 'f2', label: '第二频率 f2 (Hz)', type: 'range', min: 1, max: 30, step: 1, def: 7 },
      { k: 'mix', label: '第二分量幅度', type: 'range', min: 0, max: 1, step: 0.1, def: 0.5 },
      { k: 'dur', label: '观测时长 (s)', type: 'range', min: 0.5, max: 4, step: 0.5, def: 2 },
      { k: 'n', label: '采样点数', type: 'select', options: SELECT_N, def: '512' }
    ]
  },
  {
    key: 'convolution', num: '02', name: '卷积与 LTI 系统响应',
    desc: '翻转—平移—相乘—求和：理解卷积积分/卷积和，以及差分方程描述的 LTI 系统',
    ctl: [
      { k: 'xk', label: '输入信号 x[n]', type: 'select', options: SIG_OPTIONS, def: 'pulse' },
      { k: 'hk', label: '冲激响应 h[n]', type: 'select', options: SIG_OPTIONS, def: 'expdecay' },
      { k: 'mode', label: '卷积模式', type: 'select', def: 'linear', options: [
        ['linear', '线性卷积和'], ['continuous', '连续卷积(乘 dt)'], ['circular', '圆周卷积']] },
      { k: 'nx', label: 'x 长度', type: 'range', min: 8, max: 128, step: 8, def: 64 },
      { k: 'nh', label: 'h 长度', type: 'range', min: 8, max: 128, step: 8, def: 48 },
      { k: 'decay', label: 'h 衰减系数', type: 'range', min: 1, max: 60, step: 1, def: 20 },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'range', min: 20, max: 400, step: 10, def: 100 }
    ]
  },
  {
    key: 'fourier', num: '03', name: 'FFT 频谱分析与窗函数',
    desc: '仓颉实现迭代基 2 FFT；观察频谱泄漏、窗函数作用、相位谱与 Parseval 能量守恒',
    ctl: [
      { k: 'kind', label: '信号类型', type: 'select', options: SIG_OPTIONS, def: 'sine' },
      { k: 'sub', label: '显示内容', type: 'select', def: 'spectrum', options: [
        ['spectrum', '幅度谱'], ['phase', '幅度谱 + 相位谱'], ['window', '窗函数对比']] },
      { k: 'f', label: '主频 f (Hz)', type: 'range', min: 1, max: 40, step: 0.5, def: 5 },
      { k: 'f2', label: '第二频率 f2 (Hz)', type: 'range', min: 1, max: 80, step: 1, def: 13 },
      { k: 'mix', label: '第二分量幅度', type: 'range', min: 0, max: 1, step: 0.1, def: 0 },
      { k: 'noise', label: '噪声强度', type: 'range', min: 0, max: 1, step: 0.05, def: 0 },
      { k: 'win', label: '窗函数', type: 'select', options: WIN_OPTIONS, def: 'rect' },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'select', options: [['32', '32'], ['64', '64'], ['128', '128'], ['256', '256']], def: '64' },
      { k: 'n', label: 'FFT 点数', type: 'select', options: SELECT_N, def: '512' }
    ]
  },
  {
    key: 'gibbs', num: '04', name: '傅里叶级数与吉布斯现象',
    desc: '周期信号的谐波分解：方波只含奇次谐波，有限项截断在跳变处产生约 9% 固定超调',
    ctl: [
      { k: 'wave', label: '周期波形', type: 'select', def: 'square', options: [
        ['square', '方波'], ['triangle', '三角波'], ['saw', '锯齿波']] },
      { k: 'K', label: '谐波项数 K', type: 'range', min: 1, max: 40, step: 1, def: 7 },
      { k: 'duty', label: '方波占空比', type: 'range', min: 0.1, max: 0.9, step: 0.05, def: 0.5 }
    ]
  },
  {
    key: 'filter', num: '05', name: '滤波器与频率响应',
    desc: '窗函数法 FIR 设计与 IIR 差分方程：在单位圆上求 H(z)，观察通带、阻带与相位滞后',
    ctl: [
      { k: 'ftype', label: '滤波器类型', type: 'select', def: 'firlow', options: [
        ['firlow', 'FIR 低通(窗函数法)'], ['firhigh', 'FIR 高通'], ['rclow', '一阶 RC 低通(IIR)'],
        ['rchigh', '一阶高通(IIR)'], ['resonator', '二阶谐振器']] },
      { k: 'taps', label: 'FIR 抽头数', type: 'range', min: 5, max: 101, step: 2, def: 41 },
      { k: 'fc', label: '截止/谐振频率 fc (Hz)', type: 'range', min: 1, max: 30, step: 0.5, def: 8 },
      { k: 'f', label: '输入信号频率 f (Hz)', type: 'range', min: 1, max: 40, step: 0.5, def: 5 },
      { k: 'win', label: 'FIR 窗函数', type: 'select', options: WIN_OPTIONS, def: 'hamming' },
      { k: 'alpha', label: 'IIR 平滑系数 α', type: 'range', min: 0.1, max: 0.98, step: 0.02, def: 0.8 },
      { k: 'r', label: '谐振器极点半径 r', type: 'range', min: 0.5, max: 0.99, step: 0.01, def: 0.9 },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'select', options: [['32', '32'], ['64', '64'], ['128', '128']], def: '64' },
      { k: 'n', label: '信号点数', type: 'select', options: SELECT_N, def: '512' }
    ]
  },
  {
    key: 'sampling', num: '06', name: '采样定理与信号重建',
    desc: '奈奎斯特准则、频谱周期延拓、混叠频率、sinc 理想内插重建与量化信噪比',
    ctl: [
      { k: 'f', label: '信号频率 f (Hz)', type: 'range', min: 1, max: 40, step: 0.5, def: 5 },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'range', min: 4, max: 60, step: 1, def: 24 },
      { k: 'n', label: '采样点数', type: 'range', min: 16, max: 96, step: 8, def: 48 },
      { k: 'recon', label: '重建方式', type: 'select', def: 'sinc', options: [
        ['sinc', '理想 sinc 内插'], ['linear', '线性插值']] },
      { k: 'L', label: 'sinc 截断半宽', type: 'range', min: 4, max: 32, step: 2, def: 12 },
      { k: 'bits', label: '量化位数 (bit)', type: 'range', min: 1, max: 10, step: 1, def: 4 }
    ]
  },
  {
    key: 'modulation', num: '07', name: '幅度调制与频谱搬移',
    desc: 'AM 已调波的包络、载波与双边带频谱，理解频分复用的基本原理',
    ctl: [
      { k: 'fm', label: '调制频率 fm (Hz)', type: 'range', min: 1, max: 30, step: 0.5, def: 4 },
      { k: 'fc', label: '载波频率 fc (Hz)', type: 'range', min: 5, max: 120, step: 1, def: 40 },
      { k: 'mu', label: '调制度 μ', type: 'range', min: 0, max: 1.5, step: 0.05, def: 0.8 },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'select', options: [['128', '128'], ['256', '256'], ['512', '512']], def: '256' },
      { k: 'n', label: 'FFT 点数', type: 'select', options: SELECT_N, def: '512' }
    ]
  },
  {
    key: 'transform', num: '08', name: '三大变换域（FT / LT / ZT）',
    desc: '同一信号的傅里叶频谱、s 平面与 z 平面热力图，观察零极点、ROC 与虚轴/单位圆切面',
    ctl: [
      { k: 'sig', label: '信号类型', type: 'select', def: 'exp', options: [
        ['exp', '单边指数 e^{-at}u(t)'], ['rect', '矩形脉冲 (0≤t≤τ)'],
        ['dexp', '双边指数 e^{-a|t|}'], ['dsin', '衰减正弦 e^{-at}sin(ω₀t)u(t)']] },
      { k: 'view', label: '变换域视图', type: 'select', def: 'ft', options: [
        ['ft', '傅里叶 FT（时域 + 频谱）'], ['lt', '拉普拉斯 LT（s 平面）'],
        ['zt', 'Z 变换 ZT（z 平面）']] },
      { k: 'a', label: '衰减系数 a', type: 'range', min: 0.5, max: 6, step: 0.1, def: 2 },
      { k: 'tau', label: '脉冲宽度 τ (s)', type: 'range', min: 0.1, max: 2, step: 0.1, def: 0.6 },
      { k: 'f0', label: '正弦频率 f₀ (Hz)', type: 'range', min: 0.3, max: 4, step: 0.1, def: 1.5 },
      { k: 'fs', label: '采样率 fs (Hz)', type: 'select', options: [['8', '8'], ['20', '20'], ['32', '32'], ['64', '64']], def: '20' },
      { k: 'n', label: '时域采样点数', type: 'select', options: SELECT_N, def: '256' }
    ]
  },
  {
    key: 'state', num: '09', name: '状态空间与状态轨迹',
    desc: '相平面状态轨迹、响应分解、模态与极点、状态反馈配置，看见矩阵 A 背后的运动',
    ctl: [
      { k: 'view', label: '状态空间视图', type: 'select', def: 'traj', options: [
        ['traj', '相平面状态轨迹'], ['decomp', '零输入 + 零状态分解'],
        ['modal', '模态与 s 平面极点'], ['feedback', '状态反馈与能控能观']] },
      { k: 'a1', label: '一次项 a₁ (=2ζωₙ)', type: 'range', min: -6, max: 20, step: 0.5, def: 7 },
      { k: 'a0', label: '常数项 a₀ (=ωₙ²)', type: 'range', min: 0.5, max: 60, step: 0.5, def: 12 },
      { k: 'b1', label: '输出系数 b₁', type: 'range', min: 0, max: 20, step: 0.5, def: 4 },
      { k: 'b0', label: '输出系数 b₀', type: 'range', min: -20, max: 40, step: 0.5, def: 10 },
      { k: 'x10', label: '初态 x₁(0)', type: 'range', min: -5, max: 5, step: 0.1, def: 1 },
      { k: 'x20', label: '初态 x₂(0)', type: 'range', min: -8, max: 8, step: 0.1, def: 0 },
      { k: 'mode', label: '参考输入 r(t)', type: 'select', def: 'step', options: [
        ['step', '阶跃'], ['sine', '正弦'], ['impulse', '窄脉冲'], ['zero', '无输入']] },
      { k: 'k0', label: '反馈增益 k₀', type: 'range', min: -30, max: 60, step: 0.5, def: 0 },
      { k: 'k1', label: '反馈增益 k₁', type: 'range', min: -10, max: 30, step: 0.5, def: 0 },
      { k: 'n', label: 'RK4 积分步数', type: 'select', options: SELECT_N, def: '512' }
    ]
  }
];

let current = EXPS[0];
let state = {};
let lastData = null;
let timer = null;
let reqSeq = 0;
let guide = null;          // 仓颉引擎下发的实验指导书
let stepIdx = 0;           // 当前引导步骤
let stepDone = [];         // 已完成步骤（可勾选回看）
let guideReady = false;    // 引导数据是否已随本次实验载入

/* ---------- 导航与参数面板 ---------- */
function buildNav() {
  const nav = document.getElementById('nav');
  nav.innerHTML = EXPS.map(e => `
    <div class="nav-item ${e.key === current.key ? 'active' : ''}" data-k="${e.key}">
      <div class="nav-num">${e.num}</div>
      <div><div class="nav-text">${e.name}</div><div class="nav-desc">${e.desc.slice(0, 22)}…</div></div>
    </div>`).join('');
  nav.querySelectorAll('.nav-item').forEach(el => {
    el.onclick = () => selectExp(el.dataset.k);
  });
}

function defaults() {
  const s = {};
  current.ctl.forEach(c => s[c.k] = c.def);
  return s;
}

function buildControls() {
  const box = document.getElementById('controls');
  box.innerHTML = current.ctl.map(c => {
    const v = state[c.k];
    if (c.type === 'select') {
      return `<div class="ctrl-row"><label>${c.label}</label>
        <select data-k="${c.k}">${c.options.map(o =>
          `<option value="${o[0]}" ${String(o[0]) === String(v) ? 'selected' : ''}>${o[1]}</option>`).join('')}</select></div>`;
    }
    return `<div class="ctrl-row"><label><span>${c.label}</span><span class="val" id="v_${c.k}">${v}</span></label>
      <input type="range" data-k="${c.k}" min="${c.min}" max="${c.max}" step="${c.step}" value="${v}"></div>`;
  }).join('');
  box.querySelectorAll('[data-k]').forEach(el => {
    const handler = () => {
      state[el.dataset.k] = el.value;
      const lab = document.getElementById('v_' + el.dataset.k);
      if (lab) lab.textContent = el.value;
      schedule();
    };
    if (el.tagName === 'SELECT') el.onchange = handler;
    else el.oninput = handler;
  });
}

function selectExp(key) {
  current = EXPS.find(e => e.key === key) || EXPS[0];
  state = defaults();
  resetGuidePanel();
  docExp = '';
  document.getElementById('expTitle').textContent = `实验${current.num} · ${current.name}`;
  document.getElementById('expDesc').textContent = current.desc;
  buildNav();
  buildControls();
  load();
}

/* ---------- 数据请求 ---------- */
function schedule() {
  clearTimeout(timer);
  timer = setTimeout(load, 130);
}

function setStatus(kind, text) {
  document.getElementById('statusDot').className = 'dot' + (kind ? ' ' + kind : '');
  document.getElementById('statusText').textContent = text;
}

async function load() {
  const q = new URLSearchParams();
  q.set('exp', current.key);
  current.ctl.forEach(c => q.set(c.k, state[c.k]));
  const seq = ++reqSeq;
  const t0 = performance.now();
  setStatus('', '正在请求仓颉引擎…');
  try {
    const res = await fetch(API + '/api?' + q.toString());
    if (!res.ok) throw new Error('HTTP ' + res.status);
    const data = await res.json();
    if (seq !== reqSeq) return;
    lastData = data;
    const ms = Math.round(performance.now() - t0);
    setStatus('ok', '仓颉引擎已连接');
    document.getElementById('engineTag').textContent = `引擎响应：${ms} ms · ${data.series.length} 组曲线`;
    render(data);
  } catch (e) {
    setStatus('bad', '引擎未连接：请先运行 cjsim serve');
    document.getElementById('engineTag').textContent = '引擎响应：失败';
    document.getElementById('metrics').innerHTML =
      `<div class="err-box">无法连接仓颉仿真服务。请在项目目录执行 <b>cjpm build</b> 后运行 <b>./target/release/bin/cjsim.exe serve</b>，再刷新本页。(${e.message})</div>`;
  }
}

/* ---------- 实验引导：分步向导（数据来自仓颉引擎 /api 的 guide 字段） ---------- */
function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, c =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function resetGuidePanel() {
  guide = null; stepIdx = 0; stepDone = []; guideReady = false;
  document.getElementById('guideCard').style.display = '';
  document.getElementById('guideGoal').textContent = '正在载入仓颉引擎下发的实验指导书…';
  document.getElementById('guidePrereq').textContent = '—';
  document.getElementById('guideFormula').textContent = '—';
  document.getElementById('guideLevel').textContent = '难度：—';
  document.getElementById('guideMinutes').textContent = '建议时长：—';
  document.getElementById('guideSteps').textContent = '— 个引导步骤';
  document.getElementById('guideProgress').textContent = '第 1 / — 步';
  document.getElementById('stepStrip').innerHTML = '';
  document.getElementById('stepNo').textContent = '—';
  document.getElementById('stepTitle').textContent = '载入中…';
  document.getElementById('stepText').textContent = '';
  document.getElementById('stepExpect').textContent = '';
}

function renderGuide(g) {
  if (!g) { document.getElementById('guideCard').style.display = 'none'; return; }
  guide = g;
  guideReady = true;
  document.getElementById('guideCard').style.display = '';
  document.getElementById('guideGoal').textContent = g.goal || '';
  document.getElementById('guidePrereq').textContent = g.prereq || '';
  document.getElementById('guideFormula').textContent = g.formula || '';
  document.getElementById('guideLevel').textContent = '难度：' + (g.level || '—');
  document.getElementById('guideMinutes').textContent = '建议时长：' + (g.minutes || '—') + ' 分钟';
  document.getElementById('guideSteps').textContent = (g.steps || []).length + ' 个引导步骤';
  if (stepIdx >= (g.steps || []).length) stepIdx = 0;
  renderStep();
}

function renderStep() {
  if (!guide || !guide.steps || !guide.steps.length) return;
  const n = guide.steps.length;
  stepIdx = Math.max(0, Math.min(stepIdx, n - 1));
  const s = guide.steps[stepIdx];
  document.getElementById('guideProgress').textContent = `第 ${stepIdx + 1} / ${n} 步 · 已完成 ${stepDone.filter(Boolean).length} 步`;
  document.getElementById('stepStrip').innerHTML = guide.steps.map((t, i) =>
    `<div class="step-chip ${i === stepIdx ? 'active' : ''} ${stepDone[i] ? 'done' : ''}" data-i="${i}">
       <span class="c">${stepDone[i] && i !== stepIdx ? '✓' : i + 1}</span>${esc(t.title.split('·').pop().trim())}
     </div>`).join('');
  document.getElementById('stepStrip').querySelectorAll('.step-chip').forEach(el => {
    el.onclick = () => gotoStep(Number(el.dataset.i), true);
  });
  document.getElementById('stepNo').textContent = String(stepIdx + 1).padStart(2, '0');
  document.getElementById('stepTitle').textContent = s.title || '';
  document.getElementById('stepText').textContent = s.text || '';
  document.getElementById('stepExpect').textContent = s.expect || '';
  document.getElementById('btnPrev').disabled = stepIdx === 0;
  document.getElementById('btnNext').disabled = stepIdx === n - 1;
  document.getElementById('btnApply').disabled = !s.preset;
}

function gotoStep(i, applyPreset) {
  if (!guide) return;
  stepIdx = Math.max(0, Math.min(i, guide.steps.length - 1));
  stepDone[stepIdx] = true;
  renderStep();
  if (applyPreset) applyStep();
}

function applyStep() {
  if (!guide || !guide.steps[stepIdx]) return;
  const preset = guide.steps[stepIdx].preset;
  if (!preset) return;
  preset.split('&').forEach(pair => {
    const kv = pair.split('=');
    if (kv.length === 2 && Object.prototype.hasOwnProperty.call(state, kv[0])) {
      state[kv[0]] = kv[1];
    }
  });
  stepDone[stepIdx] = true;
  buildControls();
  renderStep();
  load();
}

/* ---------- 实验说明：讲义 / 参数 / 思考题 / 误区 / 结论 ---------- */
let docExp = '';

function renderDoc(g) {
  if (g && docExp === g.exp) return;   // 避免拖动参数时收起已展开的答案
  docExp = g ? g.exp : '';
  const set = (id, txt) => { document.getElementById(id).textContent = txt; };
  const list = (id, arr, cls) => {
    document.getElementById(id).innerHTML = (arr || []).map(x => `<li>${esc(x)}</li>`).join('');
    if (cls) document.getElementById(id).className = cls;
  };
  if (!g) {
    set('cntHints', 0); set('cntParams', 0); set('cntQA', 0); set('cntPit', 0);
    list('hints', []); list('pitfalls', []);
    set('paramDoc', ''); set('qa', ''); set('summary', '');
    return;
  }
  set('cntParams', (g.paramsDoc || []).length);
  set('cntQA', (g.qa || []).length);
  set('cntPit', (g.pitfalls || []).length);
  document.getElementById('paramDoc').innerHTML = (g.paramsDoc || []).map(p =>
    `<div class="pdoc-row"><code>${esc(p.k)}</code><span>${esc(p.d)}</span></div>`).join('');
  document.getElementById('qa').innerHTML = (g.qa || []).map(q =>
    `<details class="qa-item"><summary>${esc(q.q)}</summary><div class="ans">${esc(q.a)}</div></details>`).join('');
  list('pitfalls', g.pitfalls, 'pitfalls');
  document.getElementById('summary').textContent = g.summary || '';
}

/* ---------- 弹窗：使用帮助 / 学习路径 ---------- */
function openModal(id) { document.getElementById(id).hidden = false; }
function closeModal(id) { document.getElementById(id).hidden = true; }

function showHelp(force) {
  if (!force && localStorage.getItem('cjsim_help_v2') === 'off') return;
  openModal('helpModal');
}

async function showPath() {
  openModal('pathModal');
  const box = document.getElementById('pathList');
  box.innerHTML = '<p class="lead">正在向仓颉引擎请求实验指导书目录…</p>';
  try {
    const res = await fetch(API + '/api?exp=catalog');
    const d = await res.json();
    const c = d.catalog || [];
    document.getElementById('pathLead').textContent =
      `共 ${c.length} 个实验、合计约 ${d.totalMinutes} 分钟。建议按下列顺序推进：先认识信号与 LTI 时域分析，再进入傅里叶分析、滤波器设计与采样调制，用三大变换域把知识点串成体系，最后以状态空间收束到内部状态与极点配置。点击任一卡片可直接跳转。`;
    box.innerHTML = c.map((x, i) => `
      <div class="path-card" data-k="${esc(x.key)}">
        <div class="pc-top"><span class="pc-num">${String(i + 1).padStart(2, '0')}</span><span class="pc-title">${esc(x.title)}</span></div>
        <div class="pc-meta">${esc(x.level)} · ${x.minutes} 分钟 · ${x.stepCount} 个引导步骤</div>
        <div class="pc-goal">${esc(x.goal)}</div>
        <div class="pc-prereq"><b>预备：</b>${esc(x.prereq)}</div>
      </div>`).join('');
    box.querySelectorAll('.path-card').forEach(el => {
      el.onclick = () => { closeModal('pathModal'); selectExp(el.dataset.k); window.scrollTo({ top: 0, behavior: 'smooth' }); };
    });
  } catch (e) {
    box.innerHTML = `<div class="err-box">无法读取实验指导书目录：${esc(e.message)}。请确认仓颉服务已运行。</div>`;
  }
}

/* ---------- 结果渲染 ---------- */
function render(d) {
  document.getElementById('note').textContent = d.note || '';
  const hints = d.hints || [];
  document.getElementById('hints').innerHTML = hints.map(h => `<li>${esc(h)}</li>`).join('');
  document.getElementById('cntHints').textContent = hints.length;
  renderGuide(d.guide);
  renderDoc(d.guide);

  const main = (d.series || []).filter(s => (s.panel || 0) === 0);
  const sub = (d.series || []).filter(s => (s.panel || 0) === 1);
  document.getElementById('mainChartTitle').textContent = d.title || '时域波形';
  document.getElementById('mainChartAxes').textContent = `${d.xlabel || ''} / ${d.ylabel || ''}`;
  document.getElementById('subChartAxes').textContent = `${d.xlabel2 || ''} / ${d.ylabel2 || ''}`;
  document.getElementById('subChartCard').style.display = sub.length ? '' : 'none';
  document.getElementById('mainLegend').innerHTML = legend(main);
  document.getElementById('subLegend').innerHTML = legend(sub);
  drawChart(document.getElementById('mainChart'), main);
  if (sub.length) drawChart(document.getElementById('subChart'), sub);

  const fmt = v => {
    if (!isFinite(v)) return '—';
    const a = Math.abs(v);
    if (a >= 10000) return v.toExponential(2);
    if (a >= 100) return v.toFixed(2);
    if (a >= 1) return v.toFixed(4);
    return v.toFixed(6);
  };
  document.getElementById('metrics').innerHTML = (d.metrics || []).map(m =>
    `<div class="metric"><div class="k">${m.k}</div><div class="v">${fmt(m.v)}</div></div>`).join('');
}

function legend(list) {
  return list.map(s => `<span><i style="display:inline-block;width:10px;height:10px;border-radius:2px;background:${s.color};margin-right:6px"></i>${s.name}</span>`).join('');
}

/* ---------- Canvas 绘图 ---------- */

/* 变换域热力图色阶：|X| 经 log1p 压缩后的蓝→青→绿→黄→红 */
function fieldColor(t) {
  const stops = [
    [0.00, 239, 246, 255], [0.18, 37, 99, 235], [0.40, 6, 182, 212],
    [0.62, 16, 185, 129], [0.80, 251, 191, 36], [1.00, 220, 38, 38]
  ];
  const v = Math.max(0, Math.min(1, t));
  for (let i = 1; i < stops.length; i++) {
    if (v <= stops[i][0]) {
      const a = stops[i - 1], b = stops[i];
      const u = (v - a[0]) / (b[0] - a[0]);
      return [Math.round(a[1] + (b[1] - a[1]) * u),
              Math.round(a[2] + (b[2] - a[2]) * u),
              Math.round(a[3] + (b[3] - a[3]) * u)];
    }
  }
  return [220, 38, 38];
}

/* 绘制 s/z 变换域平面：热力图 + 虚轴/单位圆 + 零极点 + ROC 边界 */
function drawField(canvas, series) {
  const heat = series.find(s => s.style === 'heat');
  if (!heat || !heat.grid || !heat.nx || !heat.ny) return;
  const dpr = window.devicePixelRatio || 1;
  const rect = canvas.getBoundingClientRect();
  const W = rect.width || 600, H = rect.height || 300;
  canvas.width = Math.round(W * dpr);
  canvas.height = Math.round(H * dpr);
  const ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, W, H);

  const P = { l: 62, r: 16, t: 14, b: 34 };
  const pw = W - P.l - P.r, ph = H - P.t - P.b;
  const cap = heat.cap || 20;
  const den = Math.log1p(cap);

  // 离屏生成 nx×ny 像素（grid 已按图像行序：row=0 对应 gy1）
  const off = document.createElement('canvas');
  off.width = heat.nx; off.height = heat.ny;
  const octx = off.getContext('2d');
  const img = octx.createImageData(heat.nx, heat.ny);
  for (let row = 0; row < heat.ny; row++) {
    for (let col = 0; col < heat.nx; col++) {
      const v = heat.grid[row * heat.nx + col] || 0;
      const c = fieldColor(Math.log1p(v) / den);
      const o = (row * heat.nx + col) * 4;
      img.data[o] = c[0]; img.data[o + 1] = c[1]; img.data[o + 2] = c[2]; img.data[o + 3] = 255;
    }
  }
  octx.putImageData(img, 0, 0);
  ctx.imageSmoothingEnabled = true;
  ctx.drawImage(off, P.l, P.t, pw, ph);

  const X = v => P.l + (v - heat.gx0) / (heat.gx1 - heat.gx0) * pw;
  const Y = v => P.t + (heat.gy1 - v) / (heat.gy1 - heat.gy0) * ph;
  const yAxisX = (heat.gx0 <= 0 && heat.gx1 >= 0) ? X(0) : P.l;  // 纵轴落在横轴 0.0 处
  const rx = r => Math.abs(r / (heat.gx1 - heat.gx0) * pw);   // 半径在屏幕上的横轴长度
  const ry = r => Math.abs(r / (heat.gy1 - heat.gy0) * ph);   // 半径在屏幕上的纵轴长度

  // 网格与刻度（半透明白线，保证叠在热力图上可读）
  ctx.font = '11px "Segoe UI", sans-serif';
  ctx.lineWidth = 1;
  ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
  for (const v of intTicks(heat.gy0, heat.gy1)) {
    const yy = Y(v);
    ctx.strokeStyle = 'rgba(255,255,255,.28)';
    ctx.beginPath(); ctx.moveTo(P.l, yy); ctx.lineTo(W - P.r, yy); ctx.stroke();
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.85)';
    ctx.strokeText(v.toFixed(1), yAxisX - 8, yy);
    ctx.lineWidth = 1;
    ctx.fillStyle = '#334155';
    ctx.fillText(v.toFixed(1), yAxisX - 8, yy);
  }
  ctx.textAlign = 'center'; ctx.textBaseline = 'top';
  for (const v of intTicks(heat.gx0, heat.gx1)) {
    const xx = X(v);
    ctx.strokeStyle = 'rgba(255,255,255,.28)';
    ctx.beginPath(); ctx.moveTo(xx, P.t); ctx.lineTo(xx, H - P.b); ctx.stroke();
    ctx.fillStyle = '#334155';
    ctx.fillText(v.toFixed(1), xx, H - P.b + 6);
  }
  ctx.strokeStyle = '#64748b'; ctx.lineWidth = 1.4;
  ctx.beginPath(); ctx.moveTo(yAxisX, P.t); ctx.lineTo(yAxisX, H - P.b); ctx.stroke();
  ctx.strokeStyle = '#94a3b8'; ctx.lineWidth = 1;
  ctx.strokeRect(P.l, P.t, pw, ph);

  // 叠加：虚轴 / ROC 边界 / 单位圆 / ROC 圆 / 极点 / 零点
  const dash = (color, width) => { ctx.strokeStyle = color; ctx.lineWidth = width || 1.5; ctx.setLineDash([5, 4]); };
  series.filter(s => s !== heat).forEach(s => {
    if (s.style === 'traj') {
      ctx.strokeStyle = s.color || '#dc2626'; ctx.lineWidth = 2.2;
      ctx.setLineDash([]); ctx.lineJoin = 'round'; ctx.lineCap = 'round';
      const step = Math.max(1, Math.floor(s.x.length / 3000));
      ctx.beginPath();
      for (let i = 0; i < s.x.length; i += step) {
        if (i === 0) ctx.moveTo(X(s.x[i]), Y(s.y[i])); else ctx.lineTo(X(s.x[i]), Y(s.y[i]));
      }
      ctx.lineTo(X(s.x[s.x.length - 1]), Y(s.y[s.y.length - 1]));
      ctx.stroke();
      ctx.fillStyle = s.color || '#dc2626';
      ctx.beginPath(); ctx.arc(X(s.x[0]), Y(s.y[0]), 4.2, 0, 6.2832); ctx.fill();
      const ex = X(s.x[s.x.length - 1]), ey = Y(s.y[s.y.length - 1]);
      ctx.fillStyle = '#fff'; ctx.strokeStyle = s.color || '#dc2626'; ctx.lineWidth = 1.8;
      ctx.beginPath(); ctx.arc(ex, ey, 3.6, 0, 6.2832); ctx.fill(); ctx.stroke();
    } else if (s.style === 'eqpt') {
      ctx.strokeStyle = s.color || '#475569'; ctx.lineWidth = 2; ctx.setLineDash([]);
      const ex = X(0), ey = Y(0);
      ctx.strokeRect(ex - 4, ey - 4, 8, 8);
      ctx.fillStyle = '#1e293b'; ctx.font = '11px "Segoe UI", sans-serif';
      ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText('平衡点 (0,0)', ex + 7, ey + 4);
    } else if (s.style === 'jaxis') {
      dash('#475569', 1.2);
      ctx.beginPath(); ctx.moveTo(X(0), P.t); ctx.lineTo(X(0), H - P.b); ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = '#1e293b'; ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText('jω (σ=0)', X(0) + 4, P.t + 4);
    } else if (s.style === 'rocline') {
      dash('#059669', 2);
      ctx.beginPath(); ctx.moveTo(X(s.x[0]), P.t); ctx.lineTo(X(s.x[0]), H - P.b); ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = '#047857'; ctx.textAlign = 'left'; ctx.textBaseline = 'bottom';
      ctx.fillText('ROC', X(s.x[0]) + 4, H - P.b - 4);
    } else if (s.style === 'unitcircle') {
      ctx.strokeStyle = '#334155'; ctx.lineWidth = 1.6; ctx.setLineDash([]);
      ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(1), ry(1), 0, 0, 6.2832); ctx.stroke();
      ctx.fillStyle = '#1e293b'; ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText('|z|=1', X(1) + 3, Y(0) - 14);
    } else if (s.style === 'roccircle') {
      [s.x[0], s.x[1]].forEach(r => {
        if (!(r > 0.001 && r < 4)) return;
        dash('#059669', 2);
        ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(r), ry(r), 0, 0, 6.2832); ctx.stroke();
        ctx.setLineDash([]);
      });
    } else if (s.style === 'pole') {
      ctx.strokeStyle = '#dc2626'; ctx.lineWidth = 2.4; ctx.setLineDash([]);
      for (let i = 0; i < s.x.length; i++) {
        const xx = X(s.x[i]), yy = Y(s.y[i]);
        ctx.beginPath(); ctx.moveTo(xx - 5, yy - 5); ctx.lineTo(xx + 5, yy + 5);
        ctx.moveTo(xx + 5, yy - 5); ctx.lineTo(xx - 5, yy + 5); ctx.stroke();
      }
    } else if (s.style === 'zero') {
      ctx.strokeStyle = '#ffffff'; ctx.lineWidth = 2.2; ctx.setLineDash([]);
      ctx.shadowColor = '#0f172a'; ctx.shadowBlur = 3;
      for (let i = 0; i < s.x.length; i++) {
        ctx.beginPath(); ctx.arc(X(s.x[i]), Y(s.y[i]), 4.5, 0, 6.2832); ctx.stroke();
      }
      ctx.shadowBlur = 0;
    }
  });

  // 色阶条
  const bw = 96, bh = 9, bx = W - P.r - bw - 6, by = P.t + 8;
  ctx.fillStyle = 'rgba(255,255,255,.82)';
  ctx.fillRect(bx - 6, by - 14, bw + 12, bh + 26);
  for (let i = 0; i < bw; i++) {
    const c = fieldColor(i / (bw - 1));
    ctx.fillStyle = `rgb(${c[0]},${c[1]},${c[2]})`;
    ctx.fillRect(bx + i, by, 1, bh);
  }
  ctx.strokeStyle = '#cbd5e1'; ctx.lineWidth = 1; ctx.strokeRect(bx, by, bw, bh);
  ctx.fillStyle = '#475569'; ctx.font = '10px "Segoe UI", sans-serif';
  ctx.textAlign = 'left'; ctx.textBaseline = 'top';
  ctx.fillText('场强低 → 高（log 色阶）', bx, by + bh + 2);
}

/* 横纵轴统一使用整数刻度（1/2/5×10^k 自适应步长），标签固定一位小数：0.0 / 1.0 / 2.0 */
function intTicks(lo, hi) {
  const span = Math.max(1e-9, hi - lo);
  let step = 1, best = Infinity;
  for (let k = 0; k <= 12; k++) {
    for (const m of [1, 2, 5]) {
      const cand = m * Math.pow(10, k);
      const cnt = span / cand;
      if (cnt > 9) continue;
      const score = Math.abs(cnt - 6) + k * 0.001 + (m === 2 ? 0.0002 : m === 5 ? 0.0004 : 0);
      if (score < best) { best = score; step = cand; }
    }
  }
  const first = Math.ceil(lo / step - 1e-9) * step;
  const out = [];
  for (let v = first; v <= hi + 1e-9; v += step) out.push(v + 0);
  if (!out.length) out.push(Math.round((lo + hi) / 2) + 0);
  return out;
}

function drawChart(canvas, series) {
  if (series.some(s => s.style === 'heat')) { drawField(canvas, series); return; }
  const dpr = window.devicePixelRatio || 1;
  const rect = canvas.getBoundingClientRect();
  const W = rect.width || 600, H = rect.height || 300;
  canvas.width = Math.round(W * dpr);
  canvas.height = Math.round(H * dpr);
  const ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, W, H);
  if (!series.length) return;

  const P = { l: 62, r: 16, t: 14, b: 34 };
  const pw = W - P.l - P.r, ph = H - P.t - P.b;
  let xmin = Infinity, xmax = -Infinity, ymin = Infinity, ymax = -Infinity;
  series.forEach(s => {
    const n = Math.min(s.x.length, s.y.length);
    for (let i = 0; i < n; i++) {
      const x = s.x[i], y = s.y[i];
      if (!isFinite(x) || !isFinite(y)) continue;
      if (x < xmin) xmin = x; if (x > xmax) xmax = x;
      if (y < ymin) ymin = y; if (y > ymax) ymax = y;
    }
  });
  if (!isFinite(xmin)) return;
  if (xmax - xmin < 1e-9) { xmax = xmin + 1; }
  if (ymin > 0) ymin = 0;
  if (ymax < 0) ymax = 0;
  const dy = (ymax - ymin) || 1;
  ymin -= dy * 0.10; ymax += dy * 0.10;
  const dx = xmax - xmin;
  xmin -= dx * 0.015; xmax += dx * 0.015;

  const X = v => P.l + (v - xmin) / (xmax - xmin) * pw;
  const Y = v => P.t + (ymax - v) / (ymax - ymin) * ph;
  const yAxisX = (xmin <= 0 && xmax >= 0) ? X(0) : P.l;  // 纵轴落在横轴 0.0 处

  // 网格
  ctx.lineWidth = 1;
  ctx.font = '11px "Segoe UI", sans-serif';
  ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
  for (const v of intTicks(ymin, ymax)) {
    const yy = Y(v);
    ctx.strokeStyle = v === 0 ? '#cbd5e1' : '#eef2f7';
    ctx.beginPath(); ctx.moveTo(P.l, yy); ctx.lineTo(W - P.r, yy); ctx.stroke();
    ctx.fillStyle = '#94a3b8';
    ctx.fillText(v.toFixed(1), yAxisX - 8, yy);
  }
  ctx.textAlign = 'center'; ctx.textBaseline = 'top';
  for (const v of intTicks(xmin, xmax)) {
    const xx = X(v);
    ctx.strokeStyle = '#f1f5f9';
    ctx.beginPath(); ctx.moveTo(xx, P.t); ctx.lineTo(xx, H - P.b); ctx.stroke();
    ctx.fillStyle = '#94a3b8';
    ctx.fillText(v.toFixed(1), xx, H - P.b + 6);
  }
  // 坐标轴：纵轴穿过横轴 0.0，横轴保留在底边
  ctx.strokeStyle = '#cbd5e1'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.moveTo(P.l, H - P.b); ctx.lineTo(W - P.r, H - P.b); ctx.stroke();
  ctx.strokeStyle = '#94a3b8'; ctx.lineWidth = 1.2;
  ctx.beginPath(); ctx.moveTo(yAxisX, P.t); ctx.lineTo(yAxisX, H - P.b); ctx.stroke();
  ctx.lineWidth = 1;
  // 零线
  if (ymin < 0 && ymax > 0) {
    ctx.strokeStyle = '#94a3b8'; ctx.setLineDash([4, 4]);
    ctx.beginPath(); ctx.moveTo(P.l, Y(0)); ctx.lineTo(W - P.r, Y(0)); ctx.stroke();
    ctx.setLineDash([]);
  }

  series.forEach(s => {
    const n = Math.min(s.x.length, s.y.length);
    if (!n) return;
    ctx.strokeStyle = s.color || '#2563eb';
    ctx.fillStyle = s.color || '#2563eb';
    if (s.style === 'vline') {
      ctx.strokeStyle = s.color || '#94a3b8'; ctx.lineWidth = 1.2; ctx.setLineDash([5, 4]);
      ctx.beginPath(); ctx.moveTo(X(s.x[0]), P.t); ctx.lineTo(X(s.x[0]), H - P.b); ctx.stroke();
      ctx.setLineDash([]);
      ctx.fillStyle = '#475569'; ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText('σ=0', X(s.x[0]) + 4, P.t + 3);
    } else if (s.style === 'cross') {
      ctx.strokeStyle = s.color || '#dc2626'; ctx.lineWidth = 2.2; ctx.setLineDash([]);
      for (let i = 0; i < n; i++) {
        const xx = X(s.x[i]), yy = Y(s.y[i]);
        ctx.beginPath(); ctx.moveTo(xx - 5, yy - 5); ctx.lineTo(xx + 5, yy + 5);
        ctx.moveTo(xx + 5, yy - 5); ctx.lineTo(xx - 5, yy + 5); ctx.stroke();
      }
    } else if (s.style === 'opencircle') {
      ctx.strokeStyle = s.color || '#059669'; ctx.lineWidth = 2.2; ctx.setLineDash([]);
      for (let i = 0; i < n; i++) {
        ctx.beginPath(); ctx.arc(X(s.x[i]), Y(s.y[i]), 5, 0, 6.2832); ctx.stroke();
      }
    } else if (s.style === 'stem') {
      ctx.lineWidth = n > 200 ? 1 : 1.5;
      const withDots = n <= 200;
      for (let i = 0; i < n; i++) {
        const xx = X(s.x[i]), yy = Y(s.y[i]);
        ctx.beginPath(); ctx.moveTo(xx, Y(0)); ctx.lineTo(xx, yy); ctx.stroke();
        if (withDots) { ctx.beginPath(); ctx.arc(xx, yy, 2.1, 0, 6.2832); ctx.fill(); }
      }
    } else if (s.style === 'dots') {
      for (let i = 0; i < n; i++) {
        ctx.beginPath(); ctx.arc(X(s.x[i]), Y(s.y[i]), 2.4, 0, 6.2832); ctx.fill();
      }
    } else {
      ctx.lineWidth = 2; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
      ctx.beginPath();
      // 下采样，避免超长数组造成绘制卡顿
      const step = Math.max(1, Math.floor(n / 3000));
      let started = false;
      for (let i = 0; i < n; i += step) {
        const xx = X(s.x[i]), yy = Y(s.y[i]);
        if (!started) { ctx.moveTo(xx, yy); started = true; } else ctx.lineTo(xx, yy);
      }
      if (step > 1) ctx.lineTo(X(s.x[n - 1]), Y(s.y[n - 1]));
      ctx.stroke();
    }
  });
}

/* ---------- 操作 ---------- */
document.getElementById('btnReset').onclick = () => { state = defaults(); buildControls(); load(); };
document.getElementById('btnExport').onclick = () => {
  if (!lastData) return;
  const blob = new Blob([JSON.stringify(lastData, null, 2)], { type: 'application/json' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = `cjsim_${current.key}.json`;
  a.click();
  URL.revokeObjectURL(a.href);
};
window.addEventListener('resize', () => { if (lastData) render(lastData); });

/* ---------- 引导与说明相关交互 ---------- */
document.getElementById('btnApply').onclick = () => applyStep();
document.getElementById('btnNext').onclick = () => gotoStep(stepIdx + 1, true);
document.getElementById('btnPrev').onclick = () => gotoStep(stepIdx - 1, true);
document.getElementById('btnHelp').onclick = () => showHelp(true);
document.getElementById('btnCloseHelp').onclick = () => closeModal('helpModal');
document.getElementById('btnStart').onclick = () => {
  if (document.getElementById('chkNoMore').checked) localStorage.setItem('cjsim_help_v2', 'off');
  closeModal('helpModal');
};
document.getElementById('btnPath').onclick = () => showPath();
document.getElementById('btnClosePath').onclick = () => closeModal('pathModal');
document.getElementById('btnClosePath2').onclick = () => closeModal('pathModal');
document.addEventListener('keydown', e => {
  if (e.key === 'Escape') { closeModal('helpModal'); closeModal('pathModal'); }
});

buildNav();
resetGuidePanel();
// 支持深链接：?exp=transform&view=lt&sig=dsin 可直接打开指定实验与参数
const initU = new URLSearchParams(location.search);
const initExp = initU.get('exp');
if (initExp && EXPS.some(e => e.key === initExp)) current = EXPS.find(e => e.key === initExp);
state = defaults();
current.ctl.forEach(c => { if (initU.has(c.k)) state[c.k] = initU.get(c.k); });
buildNav();
document.getElementById('expTitle').textContent = `实验${current.num} · ${current.name}`;
document.getElementById('expDesc').textContent = current.desc;
buildControls();
load();
// 首次进入自动展示三步上手引导；深链接带 help=0 时直接进实验（便于答辩/截图）
if (initU.get('help') !== '0') showHelp(false);
