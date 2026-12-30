/* =============================================================================
 * SigSysLab · charts.js —— 前端绘图引擎（Canvas 2D，无第三方依赖）
 *
 * 后端 /api 只下发「数据 + 语义」：
 *   series[] = {name, style, color, x[], y[], panel, grid?, nx?, ny?, gx0..gy1, cap?}
 *   样式语义：line 折线 / stem 火柴杆 / dots 散点 / vline 参考竖线 / cross ×标记
 *             opencircle ○标记 / pole 极点 / zero 零点 / traj 相轨迹 / eqpt 平衡点
 *             heat 变换域热力图 / jaxis 虚轴 / rocline ROC 边界 / unitcircle 单位圆
 *             roccircle ROC 圆环
 *
 * 本文件负责：坐标/刻度自适应、网格与坐标轴、各类序列样式、变换域热力图与色阶、
 *            悬停读数、滚轮缩放时间轴、拖动平移、图例显隐、导出 PNG、首页示意图。
 * ============================================================================= */
(function (global) {
  'use strict';

  var FONT = '"Segoe UI", "PingFang SC", "Microsoft YaHei", system-ui, sans-serif';
  var PALETTE = {
    ink: '#0f172a', sub: '#64748b', faint: '#94a3b8',
    grid: '#eef2f7', gridStrong: '#dbe3ee', axis: '#9aa8bd',
    panel: '#ffffff'
  };

  /* ---------------- 工具函数 ---------------- */

  function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }

  function isFiniteNum(v) { return typeof v === 'number' && isFinite(v); }

  /** 1/2/5 × 10^k 自适应刻度 */
  function niceTicks(lo, hi, target) {
    target = target || 6;
    var span = hi - lo;
    if (!isFinite(span) || span <= 0) return { ticks: [lo], step: 1 };
    var raw = span / target;
    var mag = Math.pow(10, Math.floor(Math.log(raw) / Math.LN10));
    var norm = raw / mag;
    var mult = norm <= 1 ? 1 : norm <= 2 ? 2 : norm <= 5 ? 5 : 10;
    var step = mag * mult;
    var first = Math.ceil(lo / step - 1e-9) * step;
    var out = [];
    for (var v = first; v <= hi + step * 1e-9; v += step) {
      out.push(Math.abs(v) < step * 1e-9 ? 0 : v);
    }
    if (out.length === 0) out.push(lo);
    return { ticks: out, step: step };
  }

  function decimalsFor(step) {
    if (!isFinite(step) || step <= 0) return 2;
    var d = Math.ceil(-Math.log(step) / Math.LN10);
    return clamp(d, 0, 4);
  }

  function fmtTick(v, step) {
    var d = decimalsFor(step);
    if (Math.abs(v) >= 10000) return v.toExponential(0);
    var s = v.toFixed(d);
    if (parseFloat(s) === 0) s = (0).toFixed(d);
    return s;
  }

  /** 统一的数值格式（指标卡、悬停读数） */
  function fmtValue(v, digits) {
    if (!isFiniteNum(v)) return '—';
    var a = Math.abs(v);
    if (a === 0) return '0';
    if (a >= 1e5 || a < 1e-4) return v.toExponential(2);
    if (typeof digits === 'number') return v.toFixed(digits);
    if (a >= 100) return v.toFixed(2);
    if (a >= 1) return v.toFixed(3);
    if (a >= 0.01) return v.toFixed(4);
    return v.toFixed(5);
  }

  /* ---------------- 每个 canvas 一份状态 ---------------- */

  var charts = new Map();

  function chartOf(canvas) {
    var st = charts.get(canvas);
    if (st) return st;
    st = {
      canvas: canvas,
      wrap: canvas.parentElement,
      series: [],
      cfg: {},
      hidden: new Set(),
      db: false,
      view: null,          // {xmin,xmax} 缩放窗口
      hover: null,
      dragging: null,
      probe: null,
      legend: null,
      geo: null,
      raf: 0
    };
    charts.set(canvas, st);
    bindEvents(st);
    observeSize(st);
    return st;
  }

  function observeSize(st) {
    if (typeof ResizeObserver === 'undefined') return;
    var ro = new ResizeObserver(function () { schedule(st); });
    ro.observe(st.wrap);
  }

  function schedule(st) {
    if (st.raf) return;
    st.raf = requestAnimationFrame(function () {
      st.raf = 0;
      draw(st);
    });
  }

  /* ---------------- 对外 API ---------------- */

  function mount(canvas, opts) {
    var st = chartOf(canvas);
    if (opts) {
      if (opts.legend) st.legend = opts.legend;
      if (opts.probe) st.probe = opts.probe;
    }
    return st;
  }

  function render(canvas, series, cfg) {
    var st = chartOf(canvas);
    var prevKey = st.key;
    st.series = series || [];
    st.cfg = cfg || {};
    st.key = st.cfg.key || '';

    // 换实验/换视图时复位缩放和隐藏状态
    if (prevKey !== st.key) {
      st.view = null;
      st.hidden = new Set();
      st.db = false;
      st.hover = null;
    }
    if (!st.cfg.dbable && st.db) st.db = false;
    st.legend = st.legend || document.getElementById('mainLegend');
    draw(st);
    paintLegend(st);
  }

  function redraw(canvas) { var st = charts.get(canvas); if (st) draw(st); }

  function resetZoom(canvas) {
    var st = charts.get(canvas);
    if (!st) return;
    st.view = null;
    st.hover = null;
    draw(st);
  }

  function setDb(canvas, on) {
    var st = charts.get(canvas);
    if (!st) return;
    st.db = !!on;
    draw(st);
  }

  function dbEnabled(canvas) {
    var st = charts.get(canvas);
    return !!(st && st.db);
  }

  function hiddenNames(canvas) {
    var st = charts.get(canvas);
    if (!st) return [];
    return st.series.filter(function (s, i) { return st.hidden.has(i); }).map(function (s) { return s.name; });
  }

  /** 导出当前 canvas 为 PNG dataURL（白底，按物理像素输出） */
  function snapshot(canvas) {
    var src = canvas;
    var out = document.createElement('canvas');
    out.width = src.width;
    out.height = src.height;
    var ctx = out.getContext('2d');
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, out.width, out.height);
    ctx.drawImage(src, 0, 0);
    return out.toDataURL('image/png');
  }

  /* ---------------- 尺寸与基础环境 ---------------- */

  function setup(st) {
    var canvas = st.canvas;
    var dpr = window.devicePixelRatio || 1;
    var rect = st.wrap.getBoundingClientRect();
    var W = Math.max(160, Math.round(rect.width));
    // 下限只保证「坐标轴 + 几条刻度」画得下（纵向留白共 66px）；wrap 被 flex 压矮时让画布跟着变矮，而不是溢出被裁
    var H = Math.max(84, Math.round(rect.height));
    if (canvas.width !== Math.round(W * dpr) || canvas.height !== Math.round(H * dpr)) {
      canvas.width = Math.round(W * dpr);
      canvas.height = Math.round(H * dpr);
    }
    canvas.style.width = W + 'px';
    canvas.style.height = H + 'px';
    var ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, W, H);
    return { ctx: ctx, W: W, H: H };
  }

  function draw(st) {
    var env = setup(st);
    var heat = null;
    for (var i = 0; i < st.series.length; i++) {
      if (st.series[i] && st.series[i].style === 'heat') { heat = st.series[i]; break; }
    }
    if (heat) drawField(st, env, heat);
    else drawCartesian(st, env);
  }

  /* ---------------- 变换域平面（热力图） ---------------- */

  var FIELD_STOPS = [
    [0.00, 244, 247, 252],
    [0.14, 43, 108, 235],
    [0.34, 8, 145, 178],
    [0.54, 16, 185, 129],
    [0.74, 245, 190, 60],
    [0.88, 244, 114, 60],
    [1.00, 190, 34, 42]
  ];

  function fieldColor(t) {
    t = clamp(t, 0, 1);
    for (var i = 1; i < FIELD_STOPS.length; i++) {
      if (t <= FIELD_STOPS[i][0]) {
        var a = FIELD_STOPS[i - 1], b = FIELD_STOPS[i];
        var u = (t - a[0]) / Math.max(1e-9, b[0] - a[0]);
        return [
          Math.round(a[1] + (b[1] - a[1]) * u),
          Math.round(a[2] + (b[2] - a[2]) * u),
          Math.round(a[3] + (b[3] - a[3]) * u)
        ];
      }
    }
    return [190, 34, 42];
  }

  function drawField(st, env, heat) {
    var ctx = env.ctx, W = env.W, H = env.H;
    // 画布越矮，留给刻度的边距越小，否则矮屏（1280×720）会把绘图区压到 0
    var pad = { l: 58, r: 18, t: 12, b: 42 };
    if (H < 190) pad = { l: 42, r: 10, t: 6, b: 32 };
    else if (H < 250) pad = { l: 50, r: 14, t: 10, b: 34 };
    var pw = W - pad.l - pad.r, ph = H - pad.t - pad.b;
    if (pw < 24 || ph < 24) return;

    // 右侧固定留出色阶条的排水沟，避免色阶压在数据上
    var GUT = 80;
    if (pw > GUT + 130) pw -= GUT;

    var cap = heat.cap || 20;
    var den = Math.log1p(cap);
    var gx0 = heat.gx0, gx1 = heat.gx1, gy0 = heat.gy0, gy1 = heat.gy1;

    // 复平面/相平面：x、y 用同一个像素/单位比例，单位圆与 ROC 圆才是正圆。
    // 做法是“取较小的缩放比、把绘图区缩成等比方框并居中”，宁可两侧留白，也不拉伸坐标。
    if (st.cfg.aspectEqual && gy1 > gy0 && gx1 > gx0) {
      var spanX = gx1 - gx0, spanY = gy1 - gy0;
      var s = Math.min(pw / spanX, ph / spanY);
      var bw = spanX * s, bh = spanY * s;
      pad.l += (pw - bw) / 2;
      pad.t += (ph - bh) / 2;
      pw = bw; ph = bh;
    }

    // 离屏逐像素生成热力图（grid 按图像行序：row=0 对应 gy1）
    if (heat.grid && heat.nx && heat.ny) {
      var off = document.createElement('canvas');
      off.width = heat.nx; off.height = heat.ny;
      var octx = off.getContext('2d');
      var img = octx.createImageData(heat.nx, heat.ny);
      for (var row = 0; row < heat.ny; row++) {
        for (var col = 0; col < heat.nx; col++) {
          var val = heat.grid[row * heat.nx + col] || 0;
          var c = fieldColor(Math.log1p(val) / den);
          var o = (row * heat.nx + col) * 4;
          img.data[o] = c[0]; img.data[o + 1] = c[1]; img.data[o + 2] = c[2]; img.data[o + 3] = 255;
        }
      }
      octx.putImageData(img, 0, 0);
      ctx.imageSmoothingEnabled = true;
      ctx.drawImage(off, pad.l, pad.t, pw, ph);
    } else {
      ctx.fillStyle = '#f8fafc';
      ctx.fillRect(pad.l, pad.t, pw, ph);
    }

    var X = function (v) { return pad.l + (v - gx0) / (gx1 - gx0) * pw; };
    var Y = function (v) { return pad.t + (gy1 - v) / (gy1 - gy0) * ph; };
    var rx = function (r) { return Math.abs(r / (gx1 - gx0) * pw); };
    var ry = function (r) { return Math.abs(r / (gy1 - gy0) * ph); };
    var axisX = (gx0 <= 0 && gx1 >= 0) ? X(0) : pad.l;

    // 参考网格（白色半透明，叠在热力图上可读）
    // 等比例绘制后绘图区可能很窄，刻度数必须跟着宽度走，否则标签会叠在一起
    var tx = niceTicks(gx0, gx1, Math.max(3, Math.min(7, Math.round(pw / 44))));
    var ty = niceTicks(gy0, gy1, Math.max(2, Math.min(6, Math.round(ph / 34))));
    ctx.font = '11px ' + FONT;
    ctx.lineWidth = 1;

    ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
    ty.ticks.forEach(function (v) {
      var yy = Y(v);
      if (yy < pad.t - 1 || yy > H - pad.b + 1) return;
      ctx.strokeStyle = 'rgba(255,255,255,.34)';
      ctx.beginPath(); ctx.moveTo(pad.l, yy); ctx.lineTo(pad.l + pw, yy); ctx.stroke();
      var label = fmtTick(v, ty.step);
      ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.9)'; ctx.strokeText(label, pad.l - 8, yy);
      ctx.lineWidth = 1; ctx.fillStyle = '#0b1220'; ctx.fillText(label, pad.l - 8, yy);
    });

    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    tx.ticks.forEach(function (v) {
      var xx = X(v);
      if (xx < pad.l - 1 || xx > W - pad.r + 1) return;
      ctx.strokeStyle = 'rgba(255,255,255,.26)';
      ctx.beginPath(); ctx.moveTo(xx, pad.t); ctx.lineTo(xx, H - pad.b); ctx.stroke();
      var label = fmtTick(v, tx.step);
      ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.9)'; ctx.strokeText(label, xx, H - pad.b + 4);
      ctx.lineWidth = 1; ctx.fillStyle = '#0b1220'; ctx.fillText(label, xx, H - pad.b + 4);
    });

    // 轴
    ctx.strokeStyle = 'rgba(15,23,42,.45)'; ctx.lineWidth = 1.4;
    ctx.beginPath(); ctx.moveTo(axisX, pad.t); ctx.lineTo(axisX, H - pad.b); ctx.stroke();
    ctx.strokeStyle = 'rgba(15,23,42,.28)'; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(pad.l, H - pad.b); ctx.lineTo(pad.l + pw, H - pad.b); ctx.stroke();
    ctx.strokeStyle = 'rgba(15,23,42,.22)';
    ctx.strokeRect(pad.l + .5, pad.t + .5, pw - 1, ph - 1);

    // 叠层（裁剪在绘图区内）
    ctx.save();
    ctx.beginPath();
    ctx.rect(pad.l, pad.t, pw, ph);
    ctx.clip();
    st.series.forEach(function (s, idx) {
      if (!s || s.style === 'heat') return;
      if (st.hidden.has(idx)) return;
      var color = s.color || '#dc2626';
      if (s.style === 'traj') {
        ctx.strokeStyle = color; ctx.lineWidth = 2.2; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
        ctx.setLineDash([]);
        var step = Math.max(1, Math.floor(s.x.length / 2400));
        ctx.beginPath();
        for (var i = 0; i < s.x.length; i += step) {
          var xx = X(s.x[i]), yy = Y(s.y[i]);
          if (i === 0) ctx.moveTo(xx, yy); else ctx.lineTo(xx, yy);
        }
        ctx.lineTo(X(s.x[s.x.length - 1]), Y(s.y[s.y.length - 1]));
        ctx.stroke();
        ctx.fillStyle = color;
        ctx.beginPath(); ctx.arc(X(s.x[0]), Y(s.y[0]), 4.2, 0, 6.2832); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.strokeStyle = color; ctx.lineWidth = 1.8;
        ctx.beginPath(); ctx.arc(X(s.x[s.x.length - 1]), Y(s.y[s.y.length - 1]), 3.4, 0, 6.2832);
        ctx.fill(); ctx.stroke();
      } else if (s.style === 'eqpt') {
        var ex = X(0), ey = Y(0);
        ctx.setLineDash([]); ctx.strokeStyle = '#0f172a'; ctx.lineWidth = 1.6;
        ctx.strokeRect(ex - 4, ey - 4, 8, 8);
        ctx.font = '11px ' + FONT; ctx.textAlign = 'left'; ctx.textBaseline = 'top';
        ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.85)';
        ctx.strokeText('平衡点', ex + 8, ey + 5);
        ctx.fillStyle = '#0f172a'; ctx.fillText('平衡点', ex + 8, ey + 5);
      } else if (s.style === 'jaxis') {
        ctx.setLineDash([6, 4]); ctx.strokeStyle = '#0f172a'; ctx.lineWidth = 1.4;
        ctx.beginPath(); ctx.moveTo(X(0), pad.t); ctx.lineTo(X(0), H - pad.b); ctx.stroke();
        ctx.setLineDash([]);
        labelOnField(ctx, 'jω  σ=0', X(0) + 6, pad.t + 6, 'left');
      } else if (s.style === 'rocline') {
        ctx.setLineDash([5, 4]); ctx.strokeStyle = '#059669'; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.moveTo(X(s.x[0]), pad.t); ctx.lineTo(X(s.x[0]), H - pad.b); ctx.stroke();
        ctx.setLineDash([]);
        labelOnField(ctx, 'ROC', X(s.x[0]) + 5, H - pad.b - 16, 'left');
      } else if (s.style === 'unitcircle') {
        ctx.setLineDash([]); ctx.strokeStyle = '#0f172a'; ctx.lineWidth = 1.6;
        ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(1), ry(1), 0, 0, 6.2832); ctx.stroke();
        labelOnField(ctx, '|z|=1', X(0) + 6, Y(1) - 9, 'left');
      } else if (s.style === 'roccircle') {
        var rr = s.x[0];
        var rr2 = (s.x.length > 1 ? s.x[1] : 0);
        var maxR = Math.max(gx1 - gx0, gy1 - gy0);
        var band = rr2 > rr + 0.002 && rr2 < maxR;   // 环带 ROC：r < |z| < 1/r
        if (band) {
          // 环带 ROC：两层圆之间填浅绿，两条边界都描虚线
          ctx.beginPath();
          ctx.ellipse(X(0), Y(0), rx(rr2), ry(rr2), 0, 0, 6.2832, false);
          ctx.ellipse(X(0), Y(0), rx(rr), ry(rr), 0, 0, 6.2832, true);
          ctx.fillStyle = 'rgba(5,150,105,.13)';
          ctx.fill('evenodd');
          ctx.setLineDash([5, 4]); ctx.strokeStyle = '#059669'; ctx.lineWidth = 1.8;
          ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(rr2), ry(rr2), 0, 0, 6.2832); ctx.stroke();
          ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(rr), ry(rr), 0, 0, 6.2832); ctx.stroke();
          ctx.setLineDash([]);
        } else if (rr > 0.001 && rr < maxR) {
          // ROC = 圆外区域：先铺一层浅绿（环形填充），再画边界圆
          ctx.beginPath();
          ctx.rect(pad.l, pad.t, pw, ph);
          ctx.ellipse(X(0), Y(0), rx(rr), ry(rr), 0, 0, 6.2832, true);
          ctx.fillStyle = 'rgba(5,150,105,.13)';
          ctx.fill('evenodd');
          ctx.setLineDash([5, 4]); ctx.strokeStyle = '#059669'; ctx.lineWidth = 1.8;
          ctx.beginPath(); ctx.ellipse(X(0), Y(0), rx(rr), ry(rr), 0, 0, 6.2832); ctx.stroke();
          ctx.setLineDash([]);
        }
      } else if (s.style === 'pole') {
        ctx.setLineDash([]); ctx.strokeStyle = '#b91c1c'; ctx.lineWidth = 2.4;
        for (var p = 0; p < s.x.length; p++) {
          var px = X(s.x[p]), py = Y(s.y[p]);
          ctx.beginPath(); ctx.moveTo(px - 5, py - 5); ctx.lineTo(px + 5, py + 5);
          ctx.moveTo(px + 5, py - 5); ctx.lineTo(px - 5, py + 5); ctx.stroke();
        }
      } else if (s.style === 'zero') {
        ctx.setLineDash([]); ctx.strokeStyle = '#ffffff'; ctx.lineWidth = 2.2;
        ctx.shadowColor = 'rgba(15,23,42,.55)'; ctx.shadowBlur = 3;
        for (var z = 0; z < s.x.length; z++) {
          ctx.beginPath(); ctx.arc(X(s.x[z]), Y(s.y[z]), 4.6, 0, 6.2832); ctx.stroke();
        }
        ctx.shadowBlur = 0;
      }
    });
    ctx.restore();

    // 轴名（白描边 + 深色字，保证压在任何热力图上都能读）
    ctx.font = '11.5px ' + FONT;
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.92)';
    ctx.fillStyle = 'rgba(11,18,32,.92)';
    ctx.textAlign = 'center'; ctx.textBaseline = 'bottom';
    var xlab = st.cfg.xlabel || '';
    ctx.strokeText(xlab, pad.l + pw / 2, H - 2);
    ctx.fillText(xlab, pad.l + pw / 2, H - 2);
    ctx.save();
    ctx.translate(13, H - pad.b - 6);
    ctx.rotate(-Math.PI / 2);
    ctx.textAlign = 'left'; ctx.textBaseline = 'top';
    var ylab = st.cfg.ylabel || '';
    ctx.strokeText(ylab, 0, 0);
    ctx.fillText(ylab, 0, 0);
    ctx.restore();

    var cLabel = st.cfg.heatLabel || '数值';
    if ((W - pad.r) - (pad.l + pw) >= 58) {
      var cbx = Math.min(pad.l + pw + 16, W - pad.r - 88);
      var cby = Math.max(pad.t + 26, 44);
      drawColorbarV(ctx, cbx, cby, Math.min(Math.max(48, ph - 40), H - cby - 12), cap, cLabel);
    } else {
      drawColorbar(ctx, pad.l + pw - 106, pad.t + 26, 96, cap, cLabel);
    }

    st.geo = {
      kind: 'field', pad: pad, W: W, H: H, pw: pw, ph: ph,
      gx0: gx0, gx1: gx1, gy0: gy0, gy1: gy1, heat: heat, cap: cap
    };
  }

  function labelOnField(ctx, text, x, y, align) {
    ctx.save();
    ctx.font = '10.5px ' + FONT;
    ctx.textAlign = align || 'left'; ctx.textBaseline = 'middle';
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(255,255,255,.9)';
    ctx.strokeText(text, x, y);
    ctx.fillStyle = '#0f172a';
    ctx.fillText(text, x, y);
    ctx.restore();
  }

  function drawColorbar(ctx, bx, by, bw, cap, label) {
    var bh = 7;
    ctx.save();
    ctx.fillStyle = 'rgba(255,255,255,.93)';
    ctx.strokeStyle = 'rgba(15,23,42,.14)';
    ctx.beginPath();
    if (ctx.roundRect) ctx.roundRect(bx - 8, by - 20, bw + 16, 46, 7);
    else ctx.rect(bx - 8, by - 20, bw + 16, 46);
    ctx.fill(); ctx.stroke();

    ctx.font = '9.5px ' + FONT;
    ctx.fillStyle = '#475569';
    ctx.textAlign = 'left'; ctx.textBaseline = 'top';
    ctx.fillText(label + ' · 对数色阶', bx - 2, by - 16);

    for (var i = 0; i < bw; i++) {
      var c = fieldColor(i / (bw - 1));
      ctx.fillStyle = 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')';
      ctx.fillRect(bx + i, by, 1, bh);
    }
    ctx.font = '9.5px ' + FONT;
    ctx.fillStyle = '#334155';
    ctx.textAlign = 'left';
    ctx.fillText('0', bx, by + bh + 4);
    ctx.textAlign = 'right';
    ctx.fillText(cap.toFixed(1) + ' (截断)', bx + bw, by + bh + 4);
    ctx.restore();
  }

  /** 竖向色阶条（画在图的右侧留白处） */
  function drawColorbarV(ctx, bx, by, bh, cap, label) {
    var bw = 9;
    ctx.save();
    ctx.fillStyle = 'rgba(255,255,255,.94)';
    ctx.strokeStyle = 'rgba(15,23,42,.14)';
    ctx.beginPath();
    if (ctx.roundRect) ctx.roundRect(bx - 7, by - 34, 78, bh + 46, 7);
    else ctx.rect(bx - 7, by - 34, 78, bh + 46);
    ctx.fill(); ctx.stroke();

    ctx.font = '9.5px ' + FONT;
    ctx.fillStyle = '#334155';
    ctx.textAlign = 'left'; ctx.textBaseline = 'top';
    ctx.fillText(label, bx - 1, by - 30);
    ctx.fillStyle = '#94a3b8';
    ctx.fillText('对数色阶', bx - 1, by - 18);

    for (var i = 0; i < bh; i++) {
      var c = fieldColor(1 - i / Math.max(1, bh - 1));
      ctx.fillStyle = 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')';
      ctx.fillRect(bx, by + i, bw, 1);
    }
    ctx.strokeStyle = 'rgba(15,23,42,.18)';
    ctx.strokeRect(bx + .5, by + .5, bw - 1, bh - 1);

    ctx.font = '9px ' + FONT;
    ctx.fillStyle = '#334155';
    ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
    ctx.fillText(cap.toFixed(0), bx + bw + 5, by + 5);
    ctx.fillText((cap / 2).toFixed(0), bx + bw + 5, by + bh / 2);
    ctx.fillText('0', bx + bw + 5, by + bh - 5);
    ctx.restore();
  }

  /* ---------------- 直角坐标图 ---------------- */

  function valueRange(st) {
    var lo = Infinity, hi = -Infinity, hasBar = false;
    st.series.forEach(function (s, idx) {
      if (!s || st.hidden.has(idx)) return;
      if (s.style === 'pole' || s.style === 'zero') return;
      if (s.style === 'heat') return;
      var n = Math.min(s.x.length, s.y.length);
      for (var i = 0; i < n; i++) {
        var y = s.y[i];
        if (!isFiniteNum(y)) continue;
        var v = st.db ? toDb(y, st.dbFloor) : y;
        if (v < lo) lo = v;
        if (v > hi) hi = v;
      }
      if (s.style === 'stem' || s.style === 'vline') hasBar = true;
    });
    return { lo: lo, hi: hi, hasBar: hasBar };
  }

  function toDb(v, floor) {
    if (!(v > 0)) return floor;
    return 20 * Math.log(v) / Math.LN10;
  }

  function drawCartesian(st, env) {
    var ctx = env.ctx, W = env.W, H = env.H;
    /* 卡片被压矮时（指标卡 + 提示条挤占高度）按可用高度收紧留白：
       原来固定留白 56px，绘图区不足 30px 就整块空白，极点散点图会凭空消失 */
    var pad = { l: 56, r: 18, t: 16, b: 40 };
    if (H < 150) pad = { l: 44, r: 12, t: 9, b: 24 };
    if (H < 108) pad = { l: 38, r: 8, t: 6, b: 18 };
    var pw = W - pad.l - pad.r, ph = H - pad.t - pad.b;
    if (pw < 24 || ph < 12) return;

    // dB 模式：频谱幅度 → 20lg|X|
    if (st.cfg.dbable) {
      var maxV = 0;
      st.series.forEach(function (s) {
        if (!s || s.style === 'pole' || s.style === 'zero' || s.style === 'heat') return;
        for (var i = 0; i < s.y.length; i++) {
          if (isFiniteNum(s.y[i]) && s.y[i] > maxV) maxV = s.y[i];
        }
      });
      st.dbFloor = maxV > 0 ? 20 * Math.log(Math.max(maxV * 1e-4, 1e-12)) / Math.LN10 : -120;
    }

    var rng = valueRange(st);
    if (!isFinite(rng.lo)) { rng.lo = 0; rng.hi = 1; }

    // X 轴范围
    var xmin = Infinity, xmax = -Infinity;
    st.series.forEach(function (s, idx) {
      if (!s || st.hidden.has(idx)) return;
      if (s.style === 'pole' || s.style === 'zero') return;
      var n = Math.min(s.x.length, s.y.length);
      for (var i = 0; i < n; i++) {
        var x = s.x[i];
        if (!isFiniteNum(x)) continue;
        if (x < xmin) xmin = x;
        if (x > xmax) xmax = x;
      }
    });
    if (!isFinite(xmin)) { xmin = 0; xmax = 1; }
    if (xmax - xmin < 1e-9) xmax = xmin + 1;

    var ymin = st.db ? rng.lo : Math.min(rng.lo, rng.hasBar ? 0 : rng.lo);
    var ymax = st.db ? rng.hi : Math.max(rng.hi, rng.hasBar ? 0 : rng.hi);
    if (ymax - ymin < 1e-9) { ymax += 1; ymin -= 1; }
    var dy = ymax - ymin;
    ymin -= dy * 0.12; ymax += dy * 0.12;

    var ax = xmin, bx = xmax;
    if (st.view) {
      ax = Math.max(xmin, st.view.xmin);
      bx = Math.min(xmax, st.view.xmax);
      if (bx - ax < (xmax - xmin) * 0.005) { ax = st.view.xmin; bx = st.view.xmax; }
    }
    // 视野外扩一点点，曲线不贴边
    var dxr = bx - ax;
    var vx0 = ax - dxr * 0.01, vx1 = bx + dxr * 0.01;

    var X = function (v) { return pad.l + (v - vx0) / (vx1 - vx0) * pw; };
    var Y = function (v) { return pad.t + (ymax - v) / (ymax - ymin) * ph; };
    var axisX = (vx0 <= 0 && vx1 >= 0) ? X(0) : pad.l;

    // 图被压矮时（矮屏 / 三栏挤压）减少纵向刻度，否则标签会叠在一起
    var ty = niceTicks(ymin, ymax, Math.max(2, Math.min(6, Math.round(ph / 34))));
    var tx = niceTicks(vx0, vx1, 7);

    // 网格
    ctx.lineWidth = 1;
    ctx.font = '11px ' + FONT;
    ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
    ty.ticks.forEach(function (v) {
      var yy = Y(v);
      if (yy < pad.t - .5 || yy > H - pad.b + .5) return;
      ctx.strokeStyle = v === 0 ? PALETTE.gridStrong : PALETTE.grid;
      ctx.beginPath(); ctx.moveTo(pad.l, yy); ctx.lineTo(W - pad.r, yy); ctx.stroke();
      ctx.fillStyle = '#8b9bb4';
      ctx.fillText(fmtTick(v, ty.step), axisX - 8, yy);
    });
    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    tx.ticks.forEach(function (v) {
      var xx = X(v);
      if (xx < pad.l - .5 || xx > W - pad.r + .5) return;
      ctx.strokeStyle = PALETTE.grid;
      ctx.beginPath(); ctx.moveTo(xx, pad.t); ctx.lineTo(xx, H - pad.b); ctx.stroke();
      ctx.fillStyle = '#8b9bb4';
      ctx.fillText(fmtTick(v, tx.step), xx, H - pad.b + 7);
    });

    // 轴线
    ctx.strokeStyle = PALETTE.axis; ctx.lineWidth = 1.2;
    ctx.beginPath(); ctx.moveTo(pad.l, H - pad.b + .5); ctx.lineTo(W - pad.r, H - pad.b + .5); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(axisX + .5, pad.t); ctx.lineTo(axisX + .5, H - pad.b); ctx.stroke();
    if (ymin < 0 && ymax > 0) {
      ctx.setLineDash([4, 4]); ctx.strokeStyle = '#c7d2e0';
      ctx.beginPath(); ctx.moveTo(pad.l, Y(0)); ctx.lineTo(W - pad.r, Y(0)); ctx.stroke();
      ctx.setLineDash([]);
    }

    // 数据序列（裁剪在绘图区内，超出部分不画）
    ctx.save();
    ctx.beginPath();
    ctx.rect(pad.l, pad.t, pw, ph);
    ctx.clip();

    st.series.forEach(function (s, idx) {
      if (!s || st.hidden.has(idx)) return;
      if (s.style === 'pole' || s.style === 'zero' || s.style === 'heat') return;
      var n = Math.min(s.x.length, s.y.length);
      if (!n) return;
      var color = s.color || '#2563eb';
      var yv = function (i) {
        var v = s.y[i];
        return st.db ? toDb(v, st.dbFloor) : v;
      };
      if (s.style === 'vline') {
        ctx.setLineDash([5, 4]); ctx.strokeStyle = color; ctx.lineWidth = 1.3;
        ctx.beginPath(); ctx.moveTo(X(s.x[0]), pad.t); ctx.lineTo(X(s.x[0]), H - pad.b); ctx.stroke();
        ctx.setLineDash([]);
        ctx.fillStyle = '#475569'; ctx.font = '10.5px ' + FONT;
        ctx.textAlign = 'left'; ctx.textBaseline = 'top';
        ctx.fillText('σ=0', X(s.x[0]) + 4, pad.t + 3);
        return;
      }
      if (s.style === 'cross') {
        ctx.setLineDash([]); ctx.strokeStyle = color; ctx.lineWidth = 2.2;
        for (var ci = 0; ci < n; ci++) {
          var cx = X(s.x[ci]), cy = Y(yv(ci));
          ctx.beginPath(); ctx.moveTo(cx - 5, cy - 5); ctx.lineTo(cx + 5, cy + 5);
          ctx.moveTo(cx + 5, cy - 5); ctx.lineTo(cx - 5, cy + 5); ctx.stroke();
        }
        return;
      }
      if (s.style === 'opencircle') {
        ctx.setLineDash([]); ctx.strokeStyle = color; ctx.lineWidth = 2.2;
        for (var oi = 0; oi < n; oi++) {
          ctx.beginPath(); ctx.arc(X(s.x[oi]), Y(yv(oi)), 5, 0, 6.2832); ctx.stroke();
        }
        return;
      }
      if (s.style === 'stem') {
        ctx.strokeStyle = color; ctx.fillStyle = color;
        ctx.lineWidth = n > 160 ? 1 : 1.4;
        // dB 模式下竖线从坐标轴底部起算，避免 1000+ 根从 0 dB 拉到底的线糊成色块
        var stemBase = st.db ? ymin : 0;
        var zeroY = (ymin < 0 && ymax > 0 && !st.db) ? Y(0) : Y(clamp(stemBase, ymin, ymax));
        var withDots = n <= 160;
        for (var si = 0; si < n; si++) {
          var sx = X(s.x[si]), sy = Y(yv(si));
          if (sy < pad.t - 2 || sy > H - pad.b + 2) continue;
          if (st.db && Math.abs(zeroY - sy) < 1.2) continue;
          if (st.db && yv(si) <= st.dbFloor + 1.5) continue;
          ctx.beginPath(); ctx.moveTo(sx, zeroY); ctx.lineTo(sx, sy); ctx.stroke();
          if (withDots) { ctx.beginPath(); ctx.arc(sx, sy, 2.2, 0, 6.2832); ctx.fill(); }
        }
        return;
      }
      if (s.style === 'dots') {
        ctx.fillStyle = color;
        for (var di = 0; di < n; di++) {
          ctx.beginPath(); ctx.arc(X(s.x[di]), Y(yv(di)), 2.4, 0, 6.2832); ctx.fill();
        }
        return;
      }
      // 折线：按屏幕像素抽稀，避免超长数组拖慢绘制
      ctx.setLineDash([]); ctx.strokeStyle = color; ctx.lineWidth = 1.9;
      ctx.lineJoin = 'round'; ctx.lineCap = 'round';
      ctx.beginPath();
      var prevX = -1e9, started = false, minPx = n > 1200 ? 0.5 : 0;
      for (var li = 0; li < n; li++) {
        var lx = X(s.x[li]), ly = Y(yv(li));
        if (!started) { ctx.moveTo(lx, ly); started = true; prevX = lx; continue; }
        if (minPx && li < n - 1 && Math.abs(lx - prevX) < minPx) continue;
        ctx.lineTo(lx, ly);
        prevX = lx;
      }
      ctx.stroke();
    });
    ctx.restore();

    // 轴名（矮卡片上省掉，避免与刻度叠在一起）
    if (H >= 120) {
      ctx.font = '11.5px ' + FONT;
      ctx.fillStyle = '#7a8aa3';
      ctx.textAlign = 'right'; ctx.textBaseline = 'bottom';
      ctx.fillText(st.cfg.xlabel || '', W - pad.r - 2, H - 6);
      ctx.save();
      ctx.translate(13, H - pad.b - 6);
      ctx.rotate(-Math.PI / 2);
      ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText(st.cfg.ylabel || '', 0, 0);
      ctx.restore();
    }

    st.geo = {
      kind: 'cart', pad: pad, W: W, H: H, pw: pw, ph: ph,
      vx0: vx0, vx1: vx1, ymin: ymin, ymax: ymax,
      X: X, Y: Y, db: st.db
    };

    if (st.hover) drawCrosshair(st, ctx, st.hover);
  }

  /* ---------------- 悬停读数 ---------------- */

  function nearestIndex(arr, v) {
    if (!arr || !arr.length) return -1;
    var lo = 0, hi = arr.length - 1;
    while (hi - lo > 1) {
      var mid = (lo + hi) >> 1;
      if (arr[mid] < v) lo = mid; else hi = mid;
    }
    return Math.abs(arr[lo] - v) <= Math.abs(arr[hi] - v) ? lo : hi;
  }

  /** 整段采样均值（时域曲线就是它的直流分量），少于 8 点不显示 */
  function seriesMean(arr) {
    if (!arr || arr.length < 8) return null;
    var sum = 0, n = 0;
    for (var i = 0; i < arr.length; i++) {
      if (isFiniteNum(arr[i])) { sum += arr[i]; n++; }
    }
    if (n < 8) return null;
    var avg = sum / n;
    return Math.abs(avg) < 5e-4 ? 0 : avg; // 对称信号的浮点残差归零，避免出现 1.8e-18
  }

  function drawCrosshair(st, ctx, hover) {
    var g = st.geo;
    if (!g || g.kind !== 'cart') return;
    var xVal = hover.x, px = g.X(xVal);
    ctx.save();
    ctx.setLineDash([3, 3]); ctx.strokeStyle = 'rgba(37,99,235,.55)'; ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(px, g.pad.t); ctx.lineTo(px, g.H - g.pad.b); ctx.stroke();
    ctx.setLineDash([]);
    var rows = [];
    var k = 0;
    // 时域图（cfg.meanRows）额外给出每条的整段均值；dB 视图下均值与显示单位不一致，不显示
    var wantMean = !!st.cfg.meanRows && !st.db;
    st.series.forEach(function (s, idx) {
      if (!s || st.hidden.has(idx)) return;
      if (s.style === 'pole' || s.style === 'zero' || s.style === 'heat' || s.style === 'vline') return;
      var i = nearestIndex(s.x, xVal);
      if (i < 0) return;
      var yv = st.db ? toDb(s.y[i], st.dbFloor) : s.y[i];
      if (!isFiniteNum(yv)) return;
      var color = s.color || '#2563eb';
      var py = g.Y(yv);
      if (py > g.pad.t - 2 && py < g.H - g.pad.b + 2) {
        ctx.fillStyle = '#fff'; ctx.strokeStyle = color; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.arc(g.X(s.x[i]), py, 3.4, 0, 6.2832); ctx.fill(); ctx.stroke();
      }
      rows.push({
        name: s.name, color: color,
        x: s.x[i], y: s.y[i], shown: yv,
        db: st.db,
        mean: wantMean && s.style !== 'stem' ? seriesMean(s.y) : null
      });
      void k;
    });
    ctx.restore();
    paintProbe(st, hover.px, rows);

    // 图例中同步显示读数
  }

  function paintProbe(st, px, rows) {
    var probe = st.probe;
    if (!probe) return;
    if (!rows.length) { probe.hidden = true; return; }
    probe.hidden = false;
    var unitX = st.cfg.xUnit || '';
    var unitY = st.cfg.yUnit || '';
    var head = '<div class="pr-x">x = ' + fmtValue(rows[0].x) + (unitX ? ' ' + unitX : '') + '</div>';
    var body = rows.map(function (r) {
      var val = r.db
        ? fmtValue(r.shown) + ' dB'
        : fmtValue(r.y) + (unitY ? ' ' + unitY : '');
      var meanTxt = (r.mean != null && isFiniteNum(r.mean))
        ? '<span class="pr-mean" title="整段采样均值，即时域曲线的直流分量">均值 ' + fmtValue(r.mean, 3) + '</span>'
        : '';
      return '<div class="pr-row"><i style="background:' + r.color + '"></i>' +
        '<span class="pr-name">' + escapeHtml(r.name) + '</span>' +
        meanTxt +
        '<b>' + val + '</b></div>';
    }).join('');
    probe.innerHTML = head + body + dcLine(st);
    var wrapW = st.wrap.clientWidth;
    var left = px + 14;
    var need = probe.offsetWidth || 170;
    if (left + need > wrapW - 6) left = px - need - 14;
    probe.style.left = Math.max(6, left) + 'px';
    probe.style.top = '10px';
  }

  /** 理论直流分量（后端 dc 字段，目前只有实验四给）：与上面各行的采样均值互为对照 */
  function dcLine(st) {
    var v = st.cfg.dc;
    if (v == null || !isFiniteNum(v) || st.db) return '';
    var note = st.cfg.dcNote || '理论值 A·(2·duty − 1)，与上方采样均值互为对照';
    var txt = (Math.abs(v) < 5e-4 ? 0 : v).toFixed(3);
    return '<div class="pr-dc" title="' + escapeHtml(note) + '">直流分量 D = ' + txt + '</div>';
  }

  function escapeHtml(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }

  function paintFieldProbe(st, px, py) {
    var probe = st.probe;
    var g = st.geo;
    if (!probe || !g || g.kind !== 'field') return;
    if (px < g.pad.l || px > g.pad.l + (g.pw || 0) || py < g.pad.t || py > g.pad.t + (g.ph || 0)) {
      probe.hidden = true; return;
    }
    var heat = g.heat;
    var fx = g.gx0 + (px - g.pad.l) / Math.max(1, g.pw) * (g.gx1 - g.gx0);
    var fy = g.gy1 - (py - g.pad.t) / Math.max(1, g.ph) * (g.gy1 - g.gy0);
    var col = clamp(Math.round((fx - heat.gx0) / (heat.gx1 - heat.gx0) * (heat.nx - 1)), 0, heat.nx - 1);
    var row = clamp(Math.round((heat.gy1 - fy) / (heat.gy1 - heat.gy0) * (heat.ny - 1)), 0, heat.ny - 1);
    var v = heat.grid && heat.grid[row * heat.nx + col] || 0;
    probe.hidden = false;
    probe.innerHTML =
      '<div class="pr-x">(' + fmtValue(fx, 2) + ', ' + fmtValue(fy, 2) + ')</div>' +
      '<div class="pr-row"><i style="background:' + (st.cfg.accent || '#2563eb') + '"></i>' +
      '<span class="pr-name">' + escapeHtml(st.cfg.heatLabel || '数值') + '</span><b>' + fmtValue(v, 2) + '</b></div>';
    var wrapW = st.wrap.clientWidth;
    var left = px + 14;
    var need = probe.offsetWidth || 150;
    if (left + need > wrapW - 6) left = px - need - 14;
    probe.style.left = Math.max(6, left) + 'px';
    probe.style.top = Math.max(6, py - 40) + 'px';
  }

  /* ---------------- 图例 ---------------- */

  function paintLegend(st) {
    var box = st.legend;
    if (!box) return;
    var groups = [];
    st.series.forEach(function (s, i) {
      if (!s || s.style === 'heat') return;
      var g = null;
      for (var k = 0; k < groups.length; k++) {
        if (groups[k].name === s.name) { g = groups[k]; break; }
      }
      if (!g) { g = { name: s.name, idxs: [], color: s.color }; groups.push(g); }
      g.idxs.push(i);
      if (s.color) g.color = s.color;
    });
    if (!groups.length) { box.innerHTML = ''; box.hidden = true; return; }
    box.hidden = false;
    box.innerHTML = groups.map(function (g, gi) {
      var allHidden = g.idxs.every(function (i) { return st.hidden.has(i); });
      return '<button class="lg' + (allHidden ? ' off' : '') + '" data-g="' + gi + '" title="点击显示/隐藏">' +
        '<i style="background:' + (g.color || '#2563eb') + '"></i>' +
        '<span>' + escapeHtml(g.name) + '</span></button>';
    }).join('');
    box.querySelectorAll('.lg').forEach(function (b) {
      b.onclick = function () {
        var g = groups[Number(b.dataset.g)];
        var allHidden = g.idxs.every(function (i) { return st.hidden.has(i); });
        g.idxs.forEach(function (i) {
          if (allHidden) st.hidden.delete(i); else st.hidden.add(i);
        });
        draw(st);
        paintLegend(st);
      };
    });
  }

  /* ---------------- 交互 ---------------- */

  function bindEvents(st) {
    var canvas = st.canvas;

    canvas.addEventListener('mousemove', function (e) {
      var rect = canvas.getBoundingClientRect();
      var px = e.clientX - rect.left, py = e.clientY - rect.top;
      if (st.dragging) {
        var g0 = st.geo;
        if (g0 && g0.kind === 'cart') {
          // 平移量按「绘图区宽度」换算：1px 位移对应 pw 份的取值宽度，否则会一拖就飞
          var dxv = (st.dragging.px - px) / (g0.pw || 1) * (g0.vx1 - g0.vx0);
          if (st.dragging.base) {
            st.view = {
              xmin: st.dragging.base.xmin + dxv,
              xmax: st.dragging.base.xmax + dxv
            };
            draw(st);
          }
        }
        return;
      }
      var g = st.geo;
      if (!g) return;
      if (g.kind === 'cart') {
        if (px < g.pad.l || px > g.W - g.pad.r || py < g.pad.t || py > g.H - g.pad.b) {
          if (st.hover) { st.hover = null; if (st.probe) st.probe.hidden = true; draw(st); }
          return;
        }
        var xv = g.vx0 + (px - g.pad.l) / (g.W - g.pad.l - g.pad.r) * (g.vx1 - g.vx0);
        st.hover = { x: xv, px: px, py: py };
        draw(st);
      } else {
        paintFieldProbe(st, px, py);
      }
    });

    canvas.addEventListener('mouseleave', function () {
      st.hover = null;
      if (st.probe) st.probe.hidden = true;
      draw(st);
    });

    canvas.addEventListener('wheel', function (e) {
      var g = st.geo;
      if (!g || g.kind !== 'cart') return;
      e.preventDefault();
      var rect = canvas.getBoundingClientRect();
      var px = e.clientX - rect.left;
      var xv = g.vx0 + (px - g.pad.l) / (g.W - g.pad.l - g.pad.r) * (g.vx1 - g.vx0);
      var factor = e.deltaY > 0 ? 1.22 : 0.82;
      var base = st.view || { xmin: g.vx0, xmax: g.vx1 };
      var span = (base.xmax - base.xmin) * factor;
      var ratio = (xv - base.xmin) / (base.xmax - base.xmin);
      var nx0 = xv - span * ratio;
      var nx1 = xv + span * (1 - ratio);
      // 限制最大外扩 6 倍
      var full = st.fullSpan || (g.vx1 - g.vx0);
      if (span > full * 6) { st.view = null; draw(st); return; }
      st.view = { xmin: nx0, xmax: nx1 };
      draw(st);
    }, { passive: false });

    canvas.addEventListener('mousedown', function (e) {
      var g = st.geo;
      if (!g || g.kind !== 'cart' || e.button !== 0) return;
      st.dragging = {
        px: e.clientX - canvas.getBoundingClientRect().left,
        base: st.view ? { xmin: st.view.xmin, xmax: st.view.xmax } : null,
        notDragged: true
      };
      canvas.style.cursor = 'grabbing';
    });

    window.addEventListener('mouseup', function () {
      if (st.dragging) {
        st.dragging = null;
        canvas.style.cursor = '';
      }
    });

    canvas.addEventListener('dblclick', function () {
      st.view = null;
      draw(st);
    });
  }

  /* ---------------- 首页示意图 ---------------- */

  function demo(canvas) {
    var wrap = canvas.parentElement;
    function paint() {
      var dpr = window.devicePixelRatio || 1;
      var crect = canvas.getBoundingClientRect();
      var W = Math.max(200, Math.round(crect.width));
      var H = Math.max(140, Math.round(crect.height || 320));
      canvas.width = Math.round(W * dpr);
      canvas.height = Math.round(H * dpr);
      var ctx = canvas.getContext('2d');
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, W, H);

      var padL = 14, padR = 14;
      var topH = H * 0.38, midH = H * 0.25;
      var gap = H * 0.05;
      var pw = W - padL - padR;

      // 面板 1：时域正弦 + 谐波
      var y0 = H * 0.04, h1 = topH;
      roundPanel(ctx, padL, y0, pw, h1);
      ctx.strokeStyle = 'rgba(148,163,184,.22)';
      ctx.lineWidth = 1;
      for (var g = 1; g < 4; g++) {
        var gy = y0 + h1 * g / 4;
        ctx.beginPath(); ctx.moveTo(padL + 8, gy); ctx.lineTo(padL + pw - 8, gy); ctx.stroke();
      }
      ctx.strokeStyle = '#60a5fa';
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      for (var i = 0; i <= 200; i++) {
        var t = i / 200;
        var v = Math.sin(t * Math.PI * 4) * 0.72 + Math.sin(t * Math.PI * 12) * 0.16;
        var xx = padL + 10 + t * (pw - 20);
        var yy = y0 + h1 / 2 - v * (h1 / 2 - 12);
        if (i === 0) ctx.moveTo(xx, yy); else ctx.lineTo(xx, yy);
      }
      ctx.stroke();
      ctx.fillStyle = 'rgba(226,232,240,.75)';
      ctx.font = '10.5px ' + FONT;
      ctx.textAlign = 'left'; ctx.textBaseline = 'top';
      ctx.fillText('时域 x(t)', padL + 10, y0 + 8);

      // 面板 2：幅度谱
      var y1 = y0 + h1 + gap, h2 = midH;
      roundPanel(ctx, padL, y1, pw, h2);
      var bars = [0.12, 0.18, 0.34, 0.9, 0.34, 0.18, 0.12, 0.07, 0.05];
      var bw = (pw - 24) / bars.length;
      bars.forEach(function (v, k) {
        var bx = padL + 12 + k * bw + bw * 0.18;
        var bh = v * (h2 - 24);
        var grd = ctx.createLinearGradient(0, y1 + h2 - bh, 0, y1 + h2);
        grd.addColorStop(0, '#38bdf8'); grd.addColorStop(1, '#2563eb');
        ctx.fillStyle = grd;
        ctx.fillRect(bx, y1 + h2 - 10 - bh, bw * 0.64, bh);
      });
      ctx.fillStyle = 'rgba(226,232,240,.75)';
      ctx.fillText('幅度谱 |X(f)|', padL + 10, y1 + 6);

      // 面板 3：s 平面零极点
      var y2 = y1 + h2 + gap, h3 = H - y2 - H * 0.04;
      if (h3 > 26) {
        roundPanel(ctx, padL, y2, pw, h3);
        var cx = padL + pw / 2, cy = y2 + h3 / 2;
        ctx.strokeStyle = 'rgba(148,163,184,.5)';
        ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(padL + 10, cy); ctx.lineTo(padL + pw - 10, cy); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(cx, y2 + 6); ctx.lineTo(cx, y2 + h3 - 6); ctx.stroke();
        ctx.strokeStyle = '#34d399'; ctx.lineWidth = 1.4;
        ctx.beginPath(); ctx.arc(cx, cy, Math.min(h3, pw) * 0.3, 0, 6.2832); ctx.stroke();
        ctx.strokeStyle = '#f87171'; ctx.lineWidth = 2;
        [-1, 1].forEach(function (sgn) {
          var px2 = cx - Math.min(h3, pw) * 0.22, py2 = cy + sgn * Math.min(h3, pw) * 0.17;
          ctx.beginPath();
          ctx.moveTo(px2 - 4, py2 - 4); ctx.lineTo(px2 + 4, py2 + 4);
          ctx.moveTo(px2 + 4, py2 - 4); ctx.lineTo(px2 - 4, py2 + 4);
          ctx.stroke();
        });
        ctx.strokeStyle = '#93c5fd'; ctx.lineWidth = 1.6;
        ctx.beginPath(); ctx.arc(cx + Math.min(h3, pw) * 0.3, cy + Math.min(h3, pw) * 0.2, 3.4, 0, 6.2832); ctx.stroke();
        ctx.fillStyle = 'rgba(226,232,240,.75)';
        ctx.fillText('s 平面 极点 × / 零点 ○', padL + 10, y2 + 6);
      }
    }
    function roundPanel(ctx, x, y, w, h) {
      ctx.save();
      ctx.fillStyle = 'rgba(148,163,184,.07)';
      ctx.strokeStyle = 'rgba(148,163,184,.24)';
      ctx.beginPath();
      if (ctx.roundRect) ctx.roundRect(x, y, w, h, 10);
      else ctx.rect(x, y, w, h);
      ctx.fill(); ctx.stroke();
      ctx.restore();
    }
    paint();
    // 总览视图每次切回都会调用 demo()，重复 new ResizeObserver 会一直叠加，这里只注册一次
    if (canvas.__demoWatched) return;
    canvas.__demoWatched = true;
    if (typeof ResizeObserver !== 'undefined') {
      new ResizeObserver(paint).observe(wrap);
    } else {
      window.addEventListener('resize', paint);
    }
  }

  global.Charts = {
    mount: mount,
    render: render,
    redraw: redraw,
    resetZoom: resetZoom,
    setDb: setDb,
    dbEnabled: dbEnabled,
    hiddenNames: hiddenNames,
    snapshot: snapshot,
    demo: demo,
    fmtValue: fmtValue
  };
})(window);
