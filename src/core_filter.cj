package cjsim

import std.math.*

// ---------- 滤波器设计与频率响应 ----------

// H(e^{jw}) = B(w)/A(w)，返回幅频特性（线性增益）
public func freqResponseMags(b: Array<Float64>, a: Array<Float64>, w: Array<Float64>): Array<Float64> {
    let o = Array<Float64>(w.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < w.size) {
        var num = cx(0.0, 0.0)
        var den = cx(0.0, 0.0)
        var k: Int64 = 0
        while (k < b.size) {
            num = num + cx(b[k], 0.0) * cExpNegJ(Float64(k) * w[i])
            k += 1
        }
        k = 0
        while (k < a.size) {
            den = den + cx(a[k], 0.0) * cExpNegJ(Float64(k) * w[i])
            k += 1
        }
        let dm = cAbs(den)
        o[i] = if (dm < 1.0e-12) { 0.0 } else { cAbs(num) / dm }
        i += 1
    }
    return o
}

public func freqResponsePhases(b: Array<Float64>, a: Array<Float64>, w: Array<Float64>): Array<Float64> {
    let o = Array<Float64>(w.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < w.size) {
        var num = cx(0.0, 0.0)
        var den = cx(0.0, 0.0)
        var k: Int64 = 0
        while (k < b.size) {
            num = num + cx(b[k], 0.0) * cExpNegJ(Float64(k) * w[i])
            k += 1
        }
        k = 0
        while (k < a.size) {
            den = den + cx(a[k], 0.0) * cExpNegJ(Float64(k) * w[i])
            k += 1
        }
        let dm = cAbs(den)
        if (dm < 1.0e-12) {
            o[i] = 0.0
        } else {
            let h = num * cx(den.re, -den.im) * (1.0 / (dm * dm))
            o[i] = cArg(h)
        }
        i += 1
    }
    return o
}

public func linW(n: Int64, fs: Float64): Array<Float64> {
    let w = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        w[i] = CJ_PI * Float64(i) / Float64(n - 1) // 数字角频率 0..pi
        i += 1
    }
    return w
}

public func wToHz(w: Array<Float64>, fs: Float64): Array<Float64> {
    let o = Array<Float64>(w.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < w.size) { o[i] = w[i] * fs / CJ_TWO_PI; i += 1 }
    return o
}

// 一阶 RC 低通（IIR）：y[n] = (1-alpha) x[n] + alpha y[n-1]
public func rcLowpassCoeff(alpha: Float64): (Array<Float64>, Array<Float64>) {
    let b = [1.0 - alpha]
    let a = [1.0, -alpha]
    return (b, a)
}

// 一阶高通（差分）
public func rcHighpassCoeff(alpha: Float64): (Array<Float64>, Array<Float64>) {
    let b = [(1.0 + alpha) / 2.0, -(1.0 + alpha) / 2.0]
    let a = [1.0, -alpha]
    return (b, a)
}

// 二阶谐振器（极点半径 r，极点角 theta）
public func resonatorCoeff(r: Float64, theta: Float64): (Array<Float64>, Array<Float64>) {
    let b = [1.0]
    let a = [1.0, -2.0 * r * cos(theta), r * r]
    return (b, a)
}

// FIR 低通：窗函数法（理想 sinc 截断 + 窗），cutoff 为归一化截止频率(0..0.5)
public func firLowpass(taps: Int64, cutoff: Float64, winKind: String): Array<Float64> {
    var m = taps
    if (m % 2 == 0) { m += 1 } // 强制奇数，保证线性相位
    let m2 = (m - 1) / 2
    let h = Array<Float64>(m, repeat: 0.0)
    let w = window(winKind, m)
    let fc = clampF(cutoff, 0.001, 0.499)
    var i: Int64 = 0
    while (i < m) {
        let d = Float64(i - m2)
        if (abs(d) < 1.0e-9) {
            h[i] = 2.0 * fc
        } else {
            h[i] = sin(CJ_TWO_PI * fc * d) / (CJ_PI * d)
        }
        h[i] = h[i] * w[i]
        i += 1
    }
    // 归一化直流增益为 1
    var s = 0.0
    for (v in h) { s += v }
    if (abs(s) > 1.0e-9) {
        i = 0
        while (i < m) { h[i] = h[i] / s; i += 1 }
    }
    return h
}

// FIR 高通 = 全通 - 低通
public func firHighpass(taps: Int64, cutoff: Float64, winKind: String): Array<Float64> {
    let lp = firLowpass(taps, cutoff, winKind)
    let h = Array<Float64>(lp.size, repeat: 0.0)
    let m2 = (lp.size - 1) / 2
    var i: Int64 = 0
    while (i < lp.size) {
        h[i] = -lp[i]
        i += 1
    }
    h[m2] = 1.0 - lp[m2]
    return h
}

// 级联：把两级 FIR 系数卷积成一个等效系统
public func cascade(b1: Array<Float64>, b2: Array<Float64>): Array<Float64> {
    return conv(b1, b2)
}
