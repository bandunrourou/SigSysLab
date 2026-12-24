package cjsim

import std.math.*

// ---------- 采样定理、混叠、重建与量化 ----------

// 采样：在 t = n/fs 处取连续信号值
public func sampleSignal(p: SigParam, fs: Float64, n: Int64): (Array<Float64>, Array<Float64>) {
    let t = linspace(n, 1.0 / fs, 0.0)
    return (t, genSignal(p, t))
}

// 混叠后的表观频率：f_alias = |f - round(f/fs)*fs|
public func aliasFrequency(f: Float64, fs: Float64): Float64 {
    let k = round(f / fs)
    return abs(f - k * fs)
}

// 是否满足奈奎斯特准则
public func nyquistOK(f: Float64, fs: Float64): Bool {
    return fs > 2.0 * f + 1.0e-9
}

// Whittaker-Shannon 理想重建（截断到邻近 L 个样点）
public func sincReconstruct(samples: Array<Float64>, fs: Float64,
                           tGrid: Array<Float64>, halfWidth: Int64): Array<Float64> {
    let y = Array<Float64>(tGrid.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < tGrid.size) {
        var s = 0.0
        let center = tGrid[i] * fs
        let c = Int64(floor(center))
        var k = c - halfWidth
        while (k <= c + halfWidth) {
            if (k >= 0 && k < samples.size) {
                s += samples[k] * sincF(center - Float64(k))
            }
            k += 1
        }
        y[i] = s
        i += 1
    }
    return y
}

// 线性插值重建（对照实验）
public func linearReconstruct(samples: Array<Float64>, fs: Float64,
                             tGrid: Array<Float64>): Array<Float64> {
    let y = Array<Float64>(tGrid.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < tGrid.size) {
        let u = tGrid[i] * fs
        let k = Int64(floor(u))
        let frac = u - Float64(k)
        if (k >= 0 && k + 1 < samples.size) {
            y[i] = samples[k] * (1.0 - frac) + samples[k + 1] * frac
        } else if (k >= 0 && k < samples.size) {
            y[i] = samples[k]
        }
        i += 1
    }
    return y
}

// 均匀量化（bits 位，幅度范围 [-amp, amp]）
public func quantize(x: Array<Float64>, bits: Int64, amp: Float64): Array<Float64> {
    let levels = pow(2.0, Float64(bits))
    let step = 2.0 * amp / levels
    let y = Array<Float64>(x.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < x.size) {
        var v = clampF(x[i], -amp, amp)
        let q = floor((v + amp) / step + 0.5)
        y[i] = clampF(q * step - amp, -amp, amp)
        i += 1
    }
    return y
}

// 量化信噪比（dB）
public func quantizationSnr(x: Array<Float64>, q: Array<Float64>): Float64 {
    var sig = 0.0
    var err = 0.0
    var i: Int64 = 0
    while (i < x.size) {
        sig += x[i] * x[i]
        let e = x[i] - q[i]
        err += e * e
        i += 1
    }
    if (err < 1.0e-15) { return 120.0 }
    return 10.0 * log10(sig / err)
}

// 均匀采样脉冲序列（用于频域解释：采样导致频谱周期延拓）
public func samplingSpectrum(x: Array<Float64>, fs: Float64, repeats: Int64): Spectrum {
    let sp = amplitudeSpectrum(x, fs)
    let n = sp.freqs.size
    let nf = n * (2 * repeats + 1)
    let f = Array<Float64>(nf, repeat: 0.0)
    let m = Array<Float64>(nf, repeat: 0.0)
    let ph = Array<Float64>(nf, repeat: 0.0)
    var r: Int64 = -repeats
    var idx: Int64 = 0
    while (r <= repeats) {
        var k: Int64 = 0
        while (k < n) {
            f[idx] = sp.freqs[k] + Float64(r) * fs
            m[idx] = sp.mags[k]
            ph[idx] = 0.0
            idx += 1
            k += 1
        }
        r += 1
    }
    return Spectrum(f, m, ph)
}
