package cjsim

import std.math.*

// ---------- 实验八：三大变换域（FT / LT / ZT）----------
// 教学主线：同一个信号 → 时域波形 → 傅里叶频谱（虚轴/单位圆切面）
//          → 拉普拉斯 s 平面 / Z 变换 z 平面（|X| 热力图 + 零极点 + ROC）。

public func transformFormula(key: String): String {
    if (key == "exp") {
        return "x(t)=e^{-at}u(t)：X(jω)=1/(a+jω)；X(s)=1/(s+a)，ROC Re(s)>-a；X(z)=z/(z-r)，r=e^{-aT}，ROC |z|>r"
    }
    if (key == "rect") {
        return "x(t)=1 (0≤t≤τ)：X(jω)=τ·sinc(ωτ/2)；X(s)=(1-e^{-sτ})/s（整函数）；X(z)=Σ_{n=0}^{M-1} z^{-n}，零点均匀分布在单位圆上"
    }
    if (key == "dexp") {
        return "x(t)=e^{-a|t|}：X(jω)=2a/(a²+ω²)；X(s)=2a/(a²-s²)，ROC -a<Re(s)<a（带状）；X(z)=z(1-r²)/((z-r)(1-rz))，ROC r<|z|<1/r"
    }
    if (key == "dsin") {
        return "x(t)=e^{-at}sin(ω₀t)u(t)：X(s)=ω₀/((s+a)²+ω₀²)，极点 -a±jω₀；X(z)=(r·sinΩ₀)z/(z²-2r·cosΩ₀·z+r²)，极点 r·e^{±jΩ₀}"
    }
    return ""
}

public func gridPeak(f: Field): Float64 {
    var v = 0.0
    for (g in f.grid) {
        if (g > v) { v = g }
    }
    return v
}

public func curvePeak(a: Array<Float64>): Float64 {
    var v = 0.0
    for (g in a) {
        if (g > v) { v = g }
    }
    return v
}

// 数值 DFT 双边谱 → 连续 FT 口径（f(Hz)→ω(rad/s)，|X|/N 乘 N·T 还原 T·Σx[n]e^{-jωnT}）
public func numericFT(x: Array<Float64>, fs: Float64, wmax: Float64): (Array<Float64>, Array<Float64>) {
    let spc = centeredSpectrum(x, fs)
    let t = 1.0 / fs
    let nn = Float64(nextPow2(x.size))
    var cnt: Int64 = 0
    for (f in spc.freqs) {
        if (abs(CJ_TWO_PI * f) <= wmax) { cnt += 1 }
    }
    if (cnt < 2) { cnt = 2 }
    let xs = Array<Float64>(cnt, repeat: 0.0)
    let ys = Array<Float64>(cnt, repeat: 0.0)
    var k: Int64 = 0
    var i: Int64 = 0
    while (i < spc.freqs.size && k < cnt) {
        let w = CJ_TWO_PI * spc.freqs[i]
        if (abs(w) <= wmax) {
            xs[k] = w
            ys[k] = spc.mags[i] * t * nn
            k += 1
        }
        i += 1
    }
    return (xs, ys)
}

public func expTransform(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验八 · 三大变换域（FT / LT / ZT）"
    let key = pStr(p, "sig", "exp")
    let view = pStr(p, "view", "ft")
    let a = clampF(pNum(p, "a", 2.0), 0.5, 6.0)
    let tau = clampF(pNum(p, "tau", 0.6), 0.1, 2.0)
    let f0 = clampF(pNum(p, "f0", 1.5), 0.3, 4.0)
    let fs = clampF(pNum(p, "fs", 20.0), 8.0, 64.0)
    let t = 1.0 / fs
    let n = clampInt(pInt(p, "n", 256), 64, 1024)
    let dur = Float64(n) / fs     // 观测时长由 n 与 fs 决定，保证时域采样间隔恰为 T=1/fs
    let tmp = tSignalTime(key, a, tau, f0, n, dur)
    let tt = tmp[0]
    let x = tmp[1]
    let w0 = CJ_TWO_PI * f0
    let wmax = maxF(12.0, 1.6 * w0)
    let ltpz = ltPZ(key, a, f0)
    let ztpz = ztPZ(key, a, tau, f0, t)
    let rval = discreteR(a, t)

    r.note = "【${signalLabel(key)}】${transformFormula(key)}。三大变换的关系：令 s=σ+jω，σ=0 即傅里叶变换；令 z=e^{sT}=e^{σT}e^{jΩ}，单位圆 |z|=1 对应 s 平面虚轴，其上的 X(z) 就是 DTFT。ROC 决定变换是否存在、系统是否因果稳定。"

    if (view == "lt") {
        // 主图：s 平面虚轴切面 = 傅里叶变换幅度谱
        r.xlabel = "角频率 ω / (rad/s)（s 平面虚轴 σ=0 切面）"
        r.ylabel = "|X(jω)|"
        r.xlabel2 = "σ = Re(s)"
        r.ylabel2 = "ω = Im(s)"
        let cv = analyticCurve("ft", key, a, tau, f0, t, -wmax, wmax, 256)
        addSeries(r, "傅里叶变换 |X(jω)|", cv[0], cv[1], "line", C_BLUE)
        let fld = sPlaneField(key, a, tau, f0)
        addHeat(r, "|X(s)| 热力图（s 平面）", fld)
        addPoles(r, ltpz.poles)
        addZeros(r, ltpz.zeros)
        // 虚轴与 ROC 边界
        let zline = Array<Float64>(2, repeat: 0.0)
        let yr = Array<Float64>(2, repeat: 0.0)
        yr[0] = fld.gy0
        yr[1] = fld.gy1
        addSeries(r, "虚轴 jω（FT 切面）", zline, yr, "jaxis", C_GRAY, panel: 1)
        if (ltpz.lo > fld.gx0 + 0.01 && ltpz.lo > -5.99) {
            let xl = Array<Float64>(2, repeat: ltpz.lo)
            addSeries(r, "ROC 边界 σ=${fmt3(ltpz.lo)}", xl, yr, "rocline", C_GREEN, panel: 1)
        }
        if (ltpz.hi < fld.gx1 - 0.01 && ltpz.hi < 5.99) {
            let xh = Array<Float64>(2, repeat: ltpz.hi)
            addSeries(r, "ROC 边界 σ=${fmt3(ltpz.hi)}", xh, yr, "rocline", C_GREEN, panel: 1)
        }
        addMetric(r, "极点个数", Float64(ltpz.poles.size))
        // ±6 是内核里 ±∞ 的哨兵值：不要当成真实的 ROC 边界画出来或写成数字
        if (ltpz.lo <= -5.99) {
            addMetricText(r, "ROC 下界 σ", "−∞")
        } else {
            addMetric(r, "ROC 下界 σ", ltpz.lo)
        }
        if (ltpz.hi >= 5.99) {
            addMetricText(r, "ROC 上界 σ", "+∞")
        } else {
            addMetric(r, "ROC 上界 σ", ltpz.hi)
        }
        addMetric(r, "虚轴在 ROC 内 (1=是)", if (ltpz.lo < 0.0 && ltpz.hi > 0.0) { 1.0 } else { 0.0 })
        addMetric(r, "s 平面 |X| 峰值", gridPeak(fld))
        addMetric(r, "解析谱峰值 |X(jω)|", curvePeak(cv[1]))
        addHint(r, "热力图颜色越暖表示 |X(s)| 越大；极点处被截断为上限 ${fmt3(FIELD_CAP)}，形成亮斑。")
        addHint(r, "绿色虚线是 ROC 边界。只有 ROC 包含虚轴 σ=0，傅里叶变换才作为普通函数存在（否则需引入冲激函数）。")
        addHint(r, "s 平面左半平面的极点对应衰减，右半平面对应增长；极点的虚部决定振荡频率。")
        addHint(r, "ROC：${ltpz.text}")
    } else if (view == "zt") {
        // 主图：单位圆切面 = DTFT
        r.xlabel = "数字角频率 Ω / rad（单位圆 z=e^{jΩ} 切面）"
        r.ylabel = "|X(e^{jΩ})|"
        r.xlabel2 = "Re(z)"
        r.ylabel2 = "Im(z)"
        let cv = analyticCurve("dtft", key, a, tau, f0, t, -CJ_PI, CJ_PI, 256)
        addSeries(r, "DTFT |X(e^{jΩ})|", cv[0], cv[1], "line", C_BLUE)
        let fld = zPlaneField(key, a, tau, f0, t)
        addHeat(r, "|X(z)| 热力图（z 平面）", fld)
        addPoles(r, ztpz.poles)
        addZeros(r, ztpz.zeros)
        let dummy = Array<Float64>(1, repeat: 0.0)
        addSeries(r, "单位圆 |z|=1", dummy, dummy, "unitcircle", C_GRAY, panel: 1)
        let rr = Array<Float64>(2, repeat: 0.0)
        rr[0] = ztpz.lo
        // 3.0 是内核里「外半径 = ∞」的哨兵值：不外画第二道边界圆
        rr[1] = if (ztpz.hi < 2.99) { ztpz.hi } else { 0.0 }
        addSeries(r, "ROC ${ztpz.text}", rr, dummy, "roccircle", C_GREEN, panel: 1)
        addMetric(r, "极点个数", Float64(ztpz.poles.size))
        addMetric(r, "零点个数", Float64(ztpz.zeros.size))
        // 只有含指数衰减的信号才有衰减因子 r = e^{-aT}
        if (key == "exp" || key == "dexp" || key == "dsin") {
            addMetric(r, "衰减因子 r = e^{-aT}", rval)
        }
        addMetric(r, "ROC 内半径", ztpz.lo)
        if (ztpz.hi >= 2.99) {
            addMetricText(r, "ROC 外半径", "+∞")
        } else {
            addMetric(r, "ROC 外半径", ztpz.hi)
        }
        addMetric(r, "单位圆在 ROC 内 (1=是)", if (ztpz.lo < 1.0 && ztpz.hi > 1.0) { 1.0 } else { 0.0 })
        addMetric(r, "DTFT 峰值", curvePeak(cv[1]))
        addHint(r, "z = e^{sT}：s 平面虚轴映射为 z 平面单位圆，左半平面映射到单位圆内部。")
        addHint(r, "绿色虚线圆是 ROC 边界；单位圆落在 ROC 内时 DTFT（与频谱）才存在，系统才稳定。")
        addHint(r, "z 平面极点靠近单位圆会形成谱峰；矩形序列的零点等间隔分布在单位圆上，对应频谱的零点。")
        addHint(r, "ROC：${ztpz.text}")
    } else {
        // 傅里叶视图：时域波形 + 数值 FFT 谱 vs 解析 |X(jω)|
        r.xlabel = "时间 t / s"
        r.ylabel = "幅度 x(t)"
        r.xlabel2 = "角频率 ω / (rad/s)"
        r.ylabel2 = "幅度 |X(jω)|"
        addSeries(r, "时域波形 x(t)", tt, x, "line", C_BLUE)
        let nf = numericFT(x, fs, wmax)
        addSeries(r, "数值 FFT 谱（乘 T 对齐连续 FT）", nf[0], nf[1], "line", C_ORANGE, panel: 1)
        let cv = analyticCurve("ft", key, a, tau, f0, t, -wmax, wmax, 256)
        addSeries(r, "解析 |X(jω)|", cv[0], cv[1], "line", C_BLUE, panel: 1)
        addMetric(r, "解析谱峰值", curvePeak(cv[1]))
        addMetric(r, "数值谱峰值", curvePeak(nf[1]))
        addMetric(r, "时域能量 E", energy(x) * dur / Float64(n))
        addMetric(r, "虚轴在 ROC 内 (1=是)", if (ltpz.lo < 0.0 && ltpz.hi > 0.0) { 1.0 } else { 0.0 })
        addMetric(r, "衰减因子 r = e^{-aT}", rval)
        addHint(r, "橙线是仓颉 FFT 对时域采样做 DFT 后乘采样周期 T 的结果，蓝线是解析式；两者吻合说明数值内核正确。")
        addHint(r, "傅里叶变换是拉普拉斯变换在 σ=0 的切面，也是 Z 变换在单位圆 |z|=1 的切面，并非彼此独立的三种计算。")
        addHint(r, "有限长信号（矩形脉冲）的频谱是 sinc 型，零点等间隔；衰减越慢（a 越小），频谱越尖锐。")
    }
    return r
}
