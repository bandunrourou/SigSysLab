package cjsim

import std.math.*

// ---------- 实验调度：把课程知识点映射为可交互仿真 ----------

public let C_BLUE: String = "#2563eb"
public let C_RED: String = "#dc2626"
public let C_GREEN: String = "#059669"
public let C_ORANGE: String = "#d97706"
public let C_PURPLE: String = "#7c3aed"
public let C_GRAY: String = "#94a3b8"

public func clampInt(x: Int64, lo: Int64, hi: Int64): Int64 {
    if (x < lo) { return lo }
    if (x > hi) { return hi }
    return x
}

public func buildSigFromParams(p: Params, prefix: String): SigParam {
    var sp = SigParam()
    sp.kind = pStr(p, prefix + "kind", "sine")
    sp.amp = pNum(p, prefix + "amp", 1.0)
    sp.freq = pNum(p, prefix + "freq", 2.0)
    sp.phase = pNum(p, prefix + "phase", 0.0)
    sp.duty = clampF(pNum(p, prefix + "duty", 0.5), 0.05, 0.95)
    sp.decay = pNum(p, prefix + "decay", 2.0)
    sp.center = pNum(p, prefix + "center", 0.0)
    sp.width = pNum(p, prefix + "width", 0.4)
    sp.noiseSeed = pInt(p, "seed", 7)
    return sp
}

public func expSignal(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验一 · 典型信号与信号的基本运算"
    let n = clampInt(pInt(p, "n", 512), 64, 2048)
    let dur = clampF(pNum(p, "dur", 2.0), 0.2, 10.0)
    let dt = dur / Float64(n)
    let t = linspace(n, dt, 0.0)
    var sp = SigParam()
    sp.kind = pStr(p, "kind", "sine")
    sp.amp = pNum(p, "amp", 1.0)
    sp.freq = pNum(p, "freq", 2.0)
    sp.phase = pNum(p, "phase", 0.0)
    sp.duty = clampF(pNum(p, "duty", 0.5), 0.05, 0.95)
    sp.decay = pNum(p, "decay", 3.0)
    sp.center = dur * 0.4
    sp.width = dur * 0.2
    sp.noiseSeed = pInt(p, "seed", 7)
    let x = genSignal(sp, t)
    let op = pStr(p, "op", "gen")
    var y = x
    var label = "原信号 x(t)"
    if (op == "scale") {
        y = timeTransform(sp, t, pNum(p, "a", 2.0), pNum(p, "b", 0.0))
        label = "尺度变换 x(at+b)"
    } else if (op == "shift") {
        y = timeTransform(sp, t, 1.0, -pNum(p, "shift", 0.25))
        label = "时移 x(t-t0)"
    } else if (op == "reverse") {
        y = timeTransform(sp, t, -1.0, dur)
        label = "反转 x(-t)"
    } else if (op == "diff") {
        y = normalizeTo(diffSignal(x, dt), maxAbs(x))
        label = "微分 dx/dt（归一）"
    } else if (op == "integral") {
        y = normalizeTo(cumsum(x, dt), maxAbs(x))
        label = "积分 ∫x dt（归一）"
    } else if (op == "add") {
        var sp2 = SigParam()
        sp2.kind = "sine"
        sp2.freq = pNum(p, "f2", 7.0)
        sp2.amp = pNum(p, "mix", 0.5)
        y = addSignals(x, genSignal(sp2, t))
        label = "叠加 x(t)+x2(t)"
    } else if (op == "am") {
        var spm = SigParam()
        spm.kind = "cosine"
        spm.freq = pNum(p, "f2", 1.0)
        y = mulSignals(x, genSignal(spm, t))
        label = "相乘 x(t)·m(t)"
    }
    addSeries(r, "原信号 x(t)", t, x, "line", C_GRAY)
    addSeries(r, label, t, y, "line", C_BLUE)
    addMetric(r, "信号峰值", maxAbs(x))
    addMetric(r, "均方根 RMS", rms(x))
    addMetric(r, "信号能量(离散和)", energy(x))
    addMetric(r, "运算后峰值", maxAbs(y))
    r.note = "信号与系统的起点：先认识典型信号（正弦、方波、三角波、锯齿、矩形脉冲、sinc、指数衰减、chirp、噪声），再观察尺度变换、时移、反转、微积分与相加相乘对波形的影响。"
    addHint(r, "尺度变换 a>1 时波形压缩、a<1 时展宽；a<0 同时发生时间反转。")
    addHint(r, "时移 x(t-t0) 中 t0>0 表示波形整体右移（延时）。")
    addHint(r, "方波/三角波含丰富谐波，是后面傅里叶级数实验的理想素材。")
    return r
}

public func expConvolution(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验二 · 卷积积分与 LTI 系统响应"
    let nx = clampInt(pInt(p, "nx", 64), 8, 256)
    let nh = clampInt(pInt(p, "nh", 48), 8, 256)
    let fs = clampF(pNum(p, "fs", 100.0), 10.0, 1000.0)
    let dt = 1.0 / fs
    let tx = linspace(nx, dt, 0.0)
    let th = linspace(nh, dt, 0.0)
    var sx = SigParam()
    sx.kind = pStr(p, "xk", "pulse")
    sx.amp = 1.0
    sx.center = 8.0 * dt
    sx.width = 16.0 * dt
    sx.decay = 5.0
    sx.freq = 3.0
    var sh = SigParam()
    sh.kind = pStr(p, "hk", "expdecay")
    sh.amp = 1.0
    sh.center = 0.0
    sh.decay = pNum(p, "decay", 20.0)
    sh.freq = 3.0
    sh.width = 10.0 * dt
    let x = genSignal(sx, tx)
    let h = genSignal(sh, th)
    let mode = pStr(p, "mode", "linear")
    var y = conv(x, h)
    if (mode == "continuous") {
        y = convContinuous(x, h, dt)
    } else if (mode == "circular") {
        let nn = maxI(nx, nh)
        y = convCircular(x, h, nn)
    }
    let ty = linspace(y.size, dt, 0.0)
    let yx = conv(h, x)
    var swapErr = 0.0
    if (mode == "linear") {
        var i: Int64 = 0
        while (i < y.size) { swapErr = swapErr + abs(y[i] - yx[i]); i += 1 }
    }
    addSeries(r, "输入 x[n]", tx, x, "line", C_BLUE)
    addSeries(r, "冲激响应 h[n]", th, h, "line", C_RED)
    addSeries(r, "卷积输出 y[n]", ty, y, "line", C_GREEN, panel: 1)
    r.xlabel2 = "时间 t / s"
    r.ylabel2 = "卷积输出幅度"
    addMetric(r, "卷积输出长度", Float64(y.size))
    addMetric(r, "线性卷积长度 nx+nh-1", Float64(nx + nh - 1))
    addMetric(r, "交换律误差 conv(x,h)-conv(h,x)", swapErr)
    addMetric(r, "输出峰值", maxAbs(y))
    r.note = "LTI 系统的零状态响应由卷积给出：y[n] = Σ x[k]·h[n-k]。翻转、平移、相乘、求和是卷积的四个动作；线性卷积长度为 nx+nh-1，圆周卷积则对应 DFT 的频域相乘。"
    addHint(r, "把 h 换成冲激响应，卷积结果就是系统对该输入的零状态响应。")
    addHint(r, "连续卷积模式乘了积分步长 dt，可看到数值积分与离散卷积的尺度差异。")
    addHint(r, "圆周卷积与线性卷积不同：只有当 N ≥ nx+nh-1 时两者才一致。")
    return r
}

public func expFourier(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验三 · FFT 频谱分析与窗函数"
    let n = clampInt(pInt(p, "n", 512), 64, 2048)
    let fs = clampF(pNum(p, "fs", 64.0), 8.0, 4096.0)
    let dt = 1.0 / fs
    let t = linspace(n, dt, 0.0)
    var sp = SigParam()
    sp.kind = pStr(p, "kind", "sine")
    sp.freq = pNum(p, "f", 5.0)
    sp.amp = 1.0
    sp.noiseSeed = pInt(p, "seed", 7)
    let x0 = genSignal(sp, t)
    var sp2 = SigParam()
    sp2.kind = "sine"
    sp2.freq = pNum(p, "f2", 13.0)
    sp2.amp = pNum(p, "mix", 0.0)
    let x2 = genSignal(sp2, t)
    let nz = uniformNoise(n, pInt(p, "seed", 7))
    let noiseAmp = pNum(p, "noise", 0.0)
    let x = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        x[i] = x0[i] + x2[i] + noiseAmp * nz[i]
        i += 1
    }
    let wkind = pStr(p, "win", "rect")
    let w = window(wkind, n)
    let xw = applyWindow(x, w)
    let spc = amplitudeSpectrum(xw, fs)
    let sub = pStr(p, "sub", "spectrum")
    r.ylabel2 = "幅度谱 |X(f)|"
    addSeries(r, "时域信号 x[n]", t, x, "line", C_GRAY)
    if (wkind != "rect") {
        addSeries(r, "加窗后 x[n]·w[n]", t, xw, "line", C_BLUE)
    }
    if (sub == "phase") {
        addSeries(r, "幅度谱 |X(f)|", spc.freqs, spc.mags, "line", C_BLUE, panel: 1)
        addSeries(r, "相位谱 ∠X(f) / rad", spc.freqs, spc.phases, "line", C_ORANGE, panel: 1)
        r.ylabel2 = "幅度 / 相位(rad)"
    } else if (sub == "window") {
        addSeries(r, "窗函数 w[n]", t, w, "line", C_GREEN)
        let spRect = amplitudeSpectrum(x, fs)
        addSeries(r, "矩形窗幅度谱", spRect.freqs, spRect.mags, "line", C_GRAY, panel: 1)
        addSeries(r, "加窗后幅度谱", spc.freqs, spc.mags, "line", C_BLUE, panel: 1)
    } else {
        addSeries(r, "幅度谱 |X(f)|", spc.freqs, spc.mags, "stem", C_BLUE, panel: 1)
    }
    // 主频估计（跳过直流）
    var kmax: Int64 = 1
    var i2: Int64 = 1
    while (i2 < spc.mags.size) {
        if (spc.mags[i2] > spc.mags[kmax]) { kmax = i2 }
        i2 += 1
    }
    r.xlabel2 = "频率 f / Hz"
    addMetric(r, "主频估计 (Hz)", spc.freqs[kmax])
    addMetric(r, "谱峰幅度", spc.mags[kmax])
    addMetric(r, "频率分辨率 fs/N (Hz)", fs / Float64(nextPow2(n)))
    addMetric(r, "Parseval 能量差", parsevalCheck(xw))
    r.note = "DFT 把有限长序列映射到频域，FFT 用蝶形运算把复杂度从 O(N²) 降到 O(N log N)。本系统用仓颉实现了迭代式基 2 Cooley-Tukey FFT（位反转 + 原位蝶形），可直接与朴素 DFT 对照。"
    addHint(r, "信号频率若不是 fs/N 的整数倍，会出现频谱泄漏；加 Hann/Hamming 窗可压低旁瓣。")
    addHint(r, "Parseval 定理：时域能量等于频域能量除以 N，指标接近 0 说明 FFT 实现正确。")
    addHint(r, "提高 N 可提高频率分辨率 fs/N，但不会改变物理上的观测时长。")
    return r
}

public func expGibbs(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验四 · 傅里叶级数与吉布斯现象"
    let per = 512
    let periods = clampInt(pInt(p, "periods", 2), 1, 10)
    let n = per * periods
    let kmax = clampInt(pInt(p, "K", 7), 1, 60)
    let wave = pStr(p, "wave", "square")
    let t = linspace(n, 1.0 / Float64(per), 0.0)
    var sp = SigParam()
    sp.kind = wave
    sp.freq = 1.0
    sp.amp = 1.0
    sp.duty = clampF(pNum(p, "duty", 0.5), 0.1, 0.9)
    let ideal = genSignal(sp, t)
    // 用第一个周期的采样做数值积分求 C_k（周期 = 1 s，每周期 per 点）
    let one = Array<Float64>(per, repeat: 0.0)
    var s: Int64 = 0
    while (s < per) {
        one[s] = ideal[s]
        s += 1
    }
    let coeffs = fsCoefficients(one, kmax)
    // 占空比 ≠ 0.5 时波形有非零均值，合成必须把直流分量单独加回去，否则整条曲线会整体偏移
    var dc = 0.0
    var di: Int64 = 0
    while (di < per) { dc += one[di]; di += 1 }
    dc = dc / Float64(per)
    // 先合成一个周期（512 点，快），再按周期平铺到 P 个周期——谐波都是整数倍频，平铺与原式完全等价
    let synOne = fsSynthesize(coeffs, per, dc)
    let syn = Array<Float64>(n, repeat: 0.0)
    var j: Int64 = 0
    while (j < n) {
        syn[j] = synOne[j % per]
        j += 1
    }
    // 谐波幅度谱（stem）
    let hx = Array<Float64>(kmax, repeat: 0.0)
    let hy = Array<Float64>(kmax, repeat: 0.0)
    var i: Int64 = 0
    while (i < kmax) {
        hx[i] = Float64(i + 1)
        hy[i] = coeffs[i + 1].mag
        i += 1
    }
    var overshoot = 0.0
    let idealPeak = maxAbs(ideal)
    i = 0
    while (i < n) {
        let d = syn[i] - idealPeak
        if (d > overshoot) { overshoot = d }
        i += 1
    }
    addSeries(r, "理想周期波形", t, ideal, "line", C_GRAY)
    addSeries(r, "前 ${kmax} 项谐波合成", t, syn, "line", C_RED)
    addSeries(r, "谐波幅度 |Ck|", hx, hy, "stem", C_PURPLE, panel: 1)
    r.xlabel2 = "谐波次数 k"
    r.ylabel2 = "谐波幅度 |Ck|"
    addMetric(r, "谐波项数 K", Float64(kmax))
    addMetric(r, "最大超调量", overshoot)
    addMetric(r, "合成峰值", maxAbs(syn))
    addMetric(r, "与理想波形平均误差", meanAbsErr(ideal, syn))
    // 理论直流分量：方波为 A(2·duty−1)，三角波/锯齿波一个周期上下对称，均值为 0
    // 随结果一起下发给前端，悬停读数底部会显示「直流分量 D」，与各曲线的采样均值对照
    var dcTheo = 0.0
    if (wave == "square") {
        dcTheo = sp.amp * (2.0 * sp.duty - 1.0)
    }
    r.dc = dcTheo
    r.hasDc = true
    r.note = "周期信号可分解为傅里叶级数：方波只含奇次谐波，幅度按 1/k 衰减；三角波按 1/k² 衰减。有限项截断会在跳变处产生约 9% 的固定超调——吉布斯现象，增加谐波数只能让振荡变窄，不能让超调消失。占空比偏离 0.5 时波形出现直流分量 D = 2·duty − 1（占空比 0.25 时 D = −0.5），合成时必须把这一直流项加回去，否则整条曲线会整体偏移。"
    addHint(r, "把 K 从 1 逐步加到 40，观察跳变附近振荡宽度变窄但峰值超调几乎不变。")
    addHint(r, "把鼠标停在主图曲线上：每条曲线的「均值」是按采样算出的直流分量，读数底部另给一行理论值「直流分量 D = A(2·duty−1)」；占空比 0.25 时两者都是 −0.500，占空比 0.3 时理论 −0.400、采样约 −0.398（差的是边沿量化，约 1/512）。")
    addHint(r, "切换方波/三角波，比较谐波幅度衰减速度（1/k 与 1/k²）。")
    return r
}

public func expFilter(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验五 · 滤波器设计与频率响应"
    let fs = clampF(pNum(p, "fs", 64.0), 8.0, 2048.0)
    let n = clampInt(pInt(p, "n", 512), 64, 2048)
    let dt = 1.0 / fs
    let t = linspace(n, dt, 0.0)
    let ftype = pStr(p, "ftype", "firlow")
    let taps = clampInt(pInt(p, "taps", 41), 5, 201)
    let fc = clampF(pNum(p, "fc", 8.0), 0.1, fs * 0.49)
    let wkind = pStr(p, "win", "hamming")
    var b = Array<Float64>(0, repeat: 0.0)
    var a = [1.0]
    if (ftype == "firlow") {
        b = firLowpass(taps, fc / fs, wkind)
    } else if (ftype == "firhigh") {
        b = firHighpass(taps, fc / fs, wkind)
    } else if (ftype == "rclow") {
        let alpha = clampF(pNum(p, "alpha", 0.8), 0.0, 0.98)
        let c = rcLowpassCoeff(alpha)
        b = c[0]
        a = c[1]
    } else if (ftype == "rchigh") {
        let alpha = clampF(pNum(p, "alpha", 0.8), 0.0, 0.98)
        let c = rcHighpassCoeff(alpha)
        b = c[0]
        a = c[1]
    } else {
        let rr = clampF(pNum(p, "r", 0.9), 0.1, 0.99)
        let th = CJ_TWO_PI * fc / fs
        let c = resonatorCoeff(rr, th)
        b = c[0]
        a = c[1]
    }
    let w = linW(256)
    let fHz = wToHz(w, fs)
    let magH = freqResponseMags(b, a, w)
    var sp = SigParam()
    sp.kind = "sine"
    sp.freq = pNum(p, "f", 5.0)
    sp.amp = 1.0
    let x = genSignal(sp, t)
    let y = ltiResponse(b, a, x)
    r.xlabel = "频率 f / Hz"
    r.ylabel = "|H(f)| 增益"
    r.xlabel2 = "时间 t / s"
    r.ylabel2 = "信号幅度"
    addSeries(r, "幅频响应 |H(f)|", fHz, magH, "line", C_BLUE)
    addSeries(r, "输入 x(t)", t, x, "line", C_GRAY, panel: 1)
    addSeries(r, "输出 y(t)", t, y, "line", C_GREEN, panel: 1)
    // 截止频率处增益
    var gAtFc = 0.0
    var i: Int64 = 0
    while (i < fHz.size) {
        if (abs(fHz[i] - fc) < fs / 256.0) { gAtFc = magH[i] }
        i += 1
    }
    addMetric(r, "截止频率处增益", gAtFc)
    addMetric(r, "通带最大增益", maxAbs(magH))
    addMetric(r, "输出 RMS", rms(y))
    addMetric(r, "滤波器阶数(系数个数)", Float64(b.size))
    r.note = "滤波本质是频域相乘：Y(e^{jω}) = H(e^{jω})X(e^{jω})。FIR 用窗函数法截断理想 sinc 获得线性相位；IIR 用差分方程递归实现，阶数低但需注意稳定性。|H(f)| 由 H(z) 在单位圆上求值得到。"
    addHint(r, "FIR 加 Hamming/Blackman 窗可压低阻带旁瓣，代价是过渡带变宽。")
    addHint(r, "改变输入频率 f 越过截止频率 fc，观察输出幅度衰减与相位滞后。")
    addHint(r, "谐振器极点半径 r 越接近 1，选择性越强、冲激响应拖尾越长。")
    return r
}

public func expSampling(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验六 · 采样定理、混叠与信号重建"
    let f = clampF(pNum(p, "f", 5.0), 0.5, 200.0)
    let fs = clampF(pNum(p, "fs", 24.0), 2.0, 400.0)
    let ns = clampInt(pInt(p, "n", 48), 8, 128)
    let bits = clampInt(pInt(p, "bits", 4), 1, 12)
    let halfW = clampInt(pInt(p, "L", 12), 2, 40)
    let reconMode = pStr(p, "recon", "sinc")
    let dur = Float64(ns) / fs
    let fineN = ns * 8
    let tFine = linspace(fineN, dur / Float64(fineN), 0.0)
    var sp = SigParam()
    sp.kind = "sine"
    sp.freq = f
    sp.amp = 1.0
    let xCont = genSignal(sp, tFine)
    let pair = sampleSignal(sp, fs, ns)
    let ts = pair[0]
    let samples = pair[1]
    var recon = sincReconstruct(samples, fs, tFine, halfW)
    if (reconMode == "linear") {
        recon = linearReconstruct(samples, fs, tFine)
    }
    let q = quantize(samples, bits, 1.0)
    addSeries(r, "原始连续信号", tFine, xCont, "line", C_GRAY)
    addSeries(r, "采样点 x[n]", ts, samples, "stem", C_RED)
    addSeries(r, "重建信号", tFine, recon, "line", C_BLUE)
    let ssp = samplingSpectrum(samples, fs, 1)
    addSeries(r, "采样后频谱周期延拓", ssp.freqs, ssp.mags, "stem", C_PURPLE, panel: 1)
    r.xlabel2 = "频率 f / Hz"
    r.ylabel2 = "幅度谱"
    addMetric(r, "是否满足奈奎斯特 (1=是)", if (nyquistOK(f, fs)) { 1.0 } else { 0.0 })
    addMetric(r, "奈奎斯特频率 fs/2 (Hz)", fs / 2.0)
    addMetric(r, "混叠表观频率 (Hz)", aliasFrequency(f, fs))
    addMetric(r, "重建平均绝对误差", meanAbsErr(xCont, recon))
    addMetric(r, "量化信噪比 (dB)", quantizationSnr(samples, q))
    r.note = "采样定理：当 fs > 2f_max 时，理想低通（sinc 内插）可无失真恢复原信号。采样在频域表现为频谱以 fs 为周期延拓；欠采样时频谱重叠即产生混叠，恢复出的频率是 alias = |f - round(f/fs)·fs|。"
    addHint(r, "把 fs 调低到 2f 以下，重建波形会变成另一条低频正弦，这就是混叠。")
    addHint(r, "量化位数每增加 1 bit，量化 SNR 约提升 6 dB（6.02N+1.76 dB 规则）。")
    addHint(r, "sinc 重建是理想低通；线性插值在采样率不足时误差明显更大。")
    return r
}

public func expModulation(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验七 · 幅度调制与频谱搬移"
    let fs = clampF(pNum(p, "fs", 256.0), 32.0, 4096.0)
    let n = clampInt(pInt(p, "n", 512), 64, 2048)
    let fm = clampF(pNum(p, "fm", 4.0), 0.5, 100.0)
    let fc = clampF(pNum(p, "fc", 40.0), 1.0, fs * 0.45)
    let mu = clampF(pNum(p, "mu", 0.8), 0.0, 1.5)
    let t = linspace(n, 1.0 / fs, 0.0)
    let m = Array<Float64>(n, repeat: 0.0)
    let carrier = Array<Float64>(n, repeat: 0.0)
    let am = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        m[i] = cos(CJ_TWO_PI * fm * t[i])
        carrier[i] = cos(CJ_TWO_PI * fc * t[i])
        am[i] = (1.0 + mu * m[i]) * carrier[i]
        i += 1
    }
    let spc = centeredSpectrum(am, fs)
    addSeries(r, "调制信号 m(t)", t, m, "line", C_GREEN)
    addSeries(r, "已调波 AM(t)", t, am, "line", C_BLUE)
    addSeries(r, "双边幅度谱", spc.freqs, spc.mags, "stem", C_PURPLE, panel: 1)
    r.xlabel2 = "频率 f / Hz"
    r.ylabel2 = "双边幅度谱"
    addMetric(r, "载波频率 (Hz)", fc)
    addMetric(r, "调制频率 (Hz)", fm)
    addMetric(r, "占用带宽 2fm (Hz)", 2.0 * fm)
    addMetric(r, "调制度 mu", mu)
    r.note = "调制把低频基带频谱搬移到载频两侧：AM 信号在 fc 处有载波谱线，在 fc±fm 处有上下边带，占用带宽 2fm。频分复用正是把不同信号搬到不同载频上实现的。"
    addHint(r, "调制度 mu>1 会过调制，包络检波将失真。")
    addHint(r, "把 fm 增大，观察双边谱中边带谱线向两侧张开。")
    return r
}

public func runExperiment(exp: String, p: Params): SimResult {
    // M1-3：按 seed 派生个体化参数（纯函数，可复现），再把实际生效值写回结果
    let seed = pInt(p, "seed", 0)
    let actual = applySeed(exp, p, seed)
    var r = dispatchExperiment(exp, actual)
    r.exp = exp
    r.seed = seed
    for (it in actual.items) {
        if (it[0] != "exp" && it[0] != "seed") {
            r.params.add(it)
        }
    }
    return r
}

public func dispatchExperiment(exp: String, p: Params): SimResult {
    if (exp == "signal") {
        return expSignal(p)
    } else if (exp == "convolution") {
        return expConvolution(p)
    } else if (exp == "fourier") {
        return expFourier(p)
    } else if (exp == "gibbs") {
        return expGibbs(p)
    } else if (exp == "filter") {
        return expFilter(p)
    } else if (exp == "sampling") {
        return expSampling(p)
    } else if (exp == "modulation") {
        return expModulation(p)
    } else if (exp == "transform") {
        return expTransform(p)
    } else if (exp == "state") {
        return expState(p)
    }
    var r = SimResult()
    r.title = "未知实验：${exp}"
    r.note = "请使用 signal / convolution / fourier / gibbs / filter / sampling / modulation / transform / state 之一。"
    return r
}

public func experimentNames(): Array<String> {
    return ["signal", "convolution", "fourier", "gibbs", "filter", "sampling", "modulation", "transform", "state"]
}
