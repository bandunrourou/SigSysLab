package cjsim

import std.math.*
import std.collection.*

// ---------- 傅里叶分析内核：DFT / FFT / IFFT / FS / 窗函数 ----------

public func isPowerOfTwo(n: Int64): Bool {
    if (n <= 0) { return false }
    return (n & (n - 1)) == 0
}

public func nextPow2(n: Int64): Int64 {
    var p: Int64 = 1
    while (p < n) { p *= 2 }
    return p
}

// 朴素 DFT（O(N^2)，作为 FFT 正确性的参照基准）
public func dft(x: Array<Cx>): Array<Cx> {
    let n = x.size
    let out = Array<Cx>(n, repeat: cx(0.0, 0.0))
    var k: Int64 = 0
    while (k < n) {
        var s = cx(0.0, 0.0)
        var j: Int64 = 0
        while (j < n) {
            s = s + x[j] * cExpNegJ(CJ_TWO_PI * Float64(k * j) / Float64(n))
            j += 1
        }
        out[k] = s
        k += 1
    }
    return out
}

// 迭代式 Cooley-Tukey 基 2 FFT（原位蝶形 + 位反转），非 2 幂长度自动补零
public func fft(xin: Array<Cx>): Array<Cx> {
    let n = nextPow2(xin.size)
    if (n <= 1) { return Array<Cx>(0, repeat: cx(0.0, 0.0)) }
    let a = Array<Cx>(n, repeat: cx(0.0, 0.0))
    var i: Int64 = 0
    while (i < xin.size) { a[i] = xin[i]; i += 1 }

    // 位反转重排
    var j: Int64 = 0
    i = 1
    while (i < n) {
        var bit = n / 2
        while ((j & bit) != 0) {
            j = j ^ bit
            bit = bit / 2
        }
        j = j ^ bit
        if (i < j) {
            let tmp = a[i]
            a[i] = a[j]
            a[j] = tmp
        }
        i += 1
    }

    // 蝶形运算
    var len: Int64 = 2
    while (len <= n) {
        let ang = -CJ_TWO_PI / Float64(len)
        let wl = cx(cos(ang), sin(ang))
        let half = len / 2
        var base: Int64 = 0
        while (base < n) {
            var w = cx(1.0, 0.0)
            var k: Int64 = 0
            while (k < half) {
                let u = a[base + k]
                let v = w * a[base + k + half]
                a[base + k] = u + v
                a[base + k + half] = u - v
                w = w * wl
                k += 1
            }
            base += len
        }
        len *= 2
    }
    return a
}

public func ifft(xin: Array<Cx>): Array<Cx> {
    let n = xin.size
    let conj = Array<Cx>(n, repeat: cx(0.0, 0.0))
    var i: Int64 = 0
    while (i < n) {
        conj[i] = cx(xin[i].re, -xin[i].im)
        i += 1
    }
    let sp = fft(conj)
    let out = Array<Cx>(n, repeat: cx(0.0, 0.0))
    i = 0
    while (i < n) {
        out[i] = cx(sp[i].re / Float64(n), -sp[i].im / Float64(n))
        i += 1
    }
    return out
}

public func realToCx(x: Array<Float64>): Array<Cx> {
    let o = Array<Cx>(x.size, repeat: cx(0.0, 0.0))
    var i: Int64 = 0
    while (i < x.size) { o[i] = cx(x[i], 0.0); i += 1 }
    return o
}

public struct Spectrum {
    public var freqs: Array<Float64>
    public var mags: Array<Float64>
    public var phases: Array<Float64>
    public init(freqs: Array<Float64>, mags: Array<Float64>, phases: Array<Float64>) {
        this.freqs = freqs
        this.mags = mags
        this.phases = phases
    }
}

// 单边幅度谱（含 f=0..fs/2），mags 已按 2/N 归一化（直流不乘 2）
public func amplitudeSpectrum(x: Array<Float64>, fs: Float64): Spectrum {
    let n = nextPow2(x.size)
    let sp = fft(realToCx(x))
    let half = n / 2 + 1
    let f = Array<Float64>(half, repeat: 0.0)
    let m = Array<Float64>(half, repeat: 0.0)
    let ph = Array<Float64>(half, repeat: 0.0)
    var k: Int64 = 0
    while (k < half) {
        f[k] = Float64(k) * fs / Float64(n)
        var v = cAbs(sp[k]) * 2.0 / Float64(n)
        if (k == 0) { v = v / 2.0 }
        m[k] = v
        ph[k] = cArg(sp[k])
        k += 1
    }
    return Spectrum(f, m, ph)
}

// 双边谱（居中显示，频率 -fs/2 .. fs/2），用于演示频谱搬移
public func centeredSpectrum(x: Array<Float64>, fs: Float64): Spectrum {
    let n = nextPow2(x.size)
    let sp = fft(realToCx(x))
    let f = Array<Float64>(n, repeat: 0.0)
    let m = Array<Float64>(n, repeat: 0.0)
    let ph = Array<Float64>(n, repeat: 0.0)
    var k: Int64 = 0
    while (k < n) {
        var idx = (k + n / 2) % n
        var fv = Float64(k - n / 2) * fs / Float64(n)
        f[k] = fv
        m[k] = cAbs(sp[idx]) / Float64(n)
        ph[k] = cArg(sp[idx])
        k += 1
    }
    return Spectrum(f, m, ph)
}

// ---------- 窗函数 ----------
public func window(kind: String, n: Int64): Array<Float64> {
    let w = Array<Float64>(n, repeat: 1.0)
    if (n <= 1) { return w }
    let d = Float64(n - 1)
    var i: Int64 = 0
    while (i < n) {
        let x = Float64(i) / d
        if (kind == "hann") {
            w[i] = 0.5 - 0.5 * cos(CJ_TWO_PI * x)
        } else if (kind == "hamming") {
            w[i] = 0.54 - 0.46 * cos(CJ_TWO_PI * x)
        } else if (kind == "blackman") {
            w[i] = 0.42 - 0.5 * cos(CJ_TWO_PI * x) + 0.08 * cos(2.0 * CJ_TWO_PI * x)
        } else if (kind == "bartlett") {
            w[i] = 1.0 - abs(2.0 * x - 1.0)
        } else {
            w[i] = 1.0 // rect
        }
        i += 1
    }
    return w
}

public func applyWindow(x: Array<Float64>, w: Array<Float64>): Array<Float64> {
    let n = minI(x.size, w.size)
    let o = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) { o[i] = x[i] * w[i]; i += 1 }
    return o
}

// ---------- 傅里叶级数（三角形式合成，复系数数值积分） ----------

public struct FSCoeff {
    public var k: Int64
    public var mag: Float64
    public var phase: Float64
    public init(k: Int64, mag: Float64, phase: Float64) {
        this.k = k
        this.mag = mag
        this.phase = phase
    }
}

// 对一个周期内的采样信号做数值积分，求前 K 项复指数 FS 系数 C_k
public func fsCoefficients(onePeriod: Array<Float64>, harmonics: Int64): Array<FSCoeff> {
    let n = onePeriod.size
    let out = ArrayList<FSCoeff>()
    if (n == 0) { return out.toArray() }
    var k: Int64 = 0
    while (k <= harmonics) {
        var re = 0.0
        var im = 0.0
        var i: Int64 = 0
        while (i < n) {
            let th = CJ_TWO_PI * Float64(k * i) / Float64(n)
            re += onePeriod[i] * cos(th)
            im -= onePeriod[i] * sin(th)
            i += 1
        }
        re = re / Float64(n)
        im = im / Float64(n)
        // k=0 是直流分量本身；k≥1 的三角形式幅度为 2|C_k|
        let mag = sqrt(re * re + im * im)
        let amp = if (k == 0) { mag } else { mag * 2.0 }
        out.add(FSCoeff(k, amp, atan2(im, re)))
        k += 1
    }
    return out.toArray()
}

// 由前 K 项谐波合成一个周期的波形（吉布斯现象演示）
public func fsSynthesize(coeffs: Array<FSCoeff>, n: Int64, dc: Float64): Array<Float64> {
    let y = Array<Float64>(n, repeat: dc)
    var c: Int64 = 1
    while (c < coeffs.size) {
        let cf = coeffs[c]
        var i: Int64 = 0
        while (i < n) {
            y[i] += cf.mag * cos(CJ_TWO_PI * Float64(cf.k * i) / Float64(n) + cf.phase)
            i += 1
        }
        c += 1
    }
    return y
}

// Parseval 校验用：时域能量 与 频域能量
public func parsevalCheck(x: Array<Float64>): Float64 {
    let n = nextPow2(x.size)
    let sp = fft(realToCx(x))
    var eT = 0.0
    for (v in x) { eT += v * v }
    var eF = 0.0
    for (c in sp) { eF += cAbs(c) * cAbs(c) }
    eF = eF / Float64(n)
    return abs(eT - eF)
}
