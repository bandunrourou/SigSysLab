package cjsim

import std.math.*

// ---------- 信号参数模型 ----------

public struct SigParam {
    public var kind: String
    public var amp: Float64
    public var freq: Float64
    public var phase: Float64
    public var duty: Float64
    public var decay: Float64
    public var center: Float64
    public var width: Float64
    public var noiseSeed: Int64
    public init() {
        this.kind = "sine"
        this.amp = 1.0
        this.freq = 2.0
        this.phase = 0.0
        this.duty = 0.5
        this.decay = 2.0
        this.center = 0.0
        this.width = 0.5
        this.noiseSeed = 7
    }
}

public func defaultSig(kind: String, freq: Float64): SigParam {
    var p = SigParam()
    p.kind = kind
    p.freq = freq
    return p
}

// ---------- 连续/离散时间信号发生器 ----------
// 支持：sine / cosine / square / triangle / saw / pulse / sinc / expdecay
//       / chirp / step / impulse / noise / am
public func genSignal(p: SigParam, t: Array<Float64>): Array<Float64> {
    let n = t.size
    let y = Array<Float64>(n, repeat: 0.0)
    var noise = uniformNoise(n, p.noiseSeed)
    var i: Int64 = 0
    while (i < n) {
        let x = t[i]
        let ph = CJ_TWO_PI * p.freq * x + p.phase
        var v = 0.0
        if (p.kind == "sine") {
            v = p.amp * sin(ph)
        } else if (p.kind == "cosine") {
            v = p.amp * cos(ph)
        } else if (p.kind == "square") {
            // 以占空比 duty 决定高电平区间
            let frac = ph / CJ_TWO_PI - floor(ph / CJ_TWO_PI)
            v = if (frac < p.duty) { p.amp } else { -p.amp }
        } else if (p.kind == "triangle") {
            let frac = ph / CJ_TWO_PI - floor(ph / CJ_TWO_PI)
            v = if (frac < 0.5) { p.amp * (4.0 * frac - 1.0) } else { p.amp * (3.0 - 4.0 * frac) }
        } else if (p.kind == "saw") {
            let frac = ph / CJ_TWO_PI - floor(ph / CJ_TWO_PI)
            v = p.amp * (2.0 * frac - 1.0)
        } else if (p.kind == "pulse") {
            let d = abs(x - p.center)
            v = if (d <= p.width / 2.0) { p.amp } else { 0.0 }
        } else if (p.kind == "sinc") {
            v = p.amp * sincF(p.freq * (x - p.center))
        } else if (p.kind == "expdecay") {
            let d = x - p.center
            v = if (d >= 0.0) { p.amp * exp(-p.decay * d) } else { 0.0 }
        } else if (p.kind == "chirp") {
            v = p.amp * sin(CJ_TWO_PI * (p.freq * x + 0.5 * p.decay * x * x) + p.phase)
        } else if (p.kind == "step") {
            v = if (x >= p.center) { p.amp } else { 0.0 }
        } else if (p.kind == "impulse") {
            v = if (abs(x - p.center) < 1.0e-9) { p.amp } else { 0.0 }
        } else if (p.kind == "noise") {
            v = p.amp * noise[i]
        } else if (p.kind == "am") {
            // 调幅：载波 freq，调制频率 decay
            v = p.amp * (1.0 + p.duty * cos(CJ_TWO_PI * p.decay * x)) * cos(ph)
        } else {
            v = p.amp * sin(ph)
        }
        y[i] = v
        i += 1
    }
    return y
}

// ---------- 信号的基本运算 ----------

// 尺度变换 y(t) = x(a t + b)
public func timeTransform(p: SigParam, t: Array<Float64>, a: Float64, b: Float64): Array<Float64> {
    let ts = Array<Float64>(t.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < t.size) {
        ts[i] = a * t[i] + b
        i += 1
    }
    return genSignal(p, ts)
}

public func addSignals(x: Array<Float64>, y: Array<Float64>): Array<Float64> {
    let n = minI(x.size, y.size)
    let o = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) { o[i] = x[i] + y[i]; i += 1 }
    return o
}

public func mulSignals(x: Array<Float64>, y: Array<Float64>): Array<Float64> {
    let n = minI(x.size, y.size)
    let o = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) { o[i] = x[i] * y[i]; i += 1 }
    return o
}

// 数值微分（中心差分），dt 为采样间隔
public func diffSignal(x: Array<Float64>, dt: Float64): Array<Float64> {
    let n = x.size
    let o = Array<Float64>(n, repeat: 0.0)
    if (n < 3) { return o }
    var i: Int64 = 1
    while (i < n - 1) {
        o[i] = (x[i + 1] - x[i - 1]) / (2.0 * dt)
        i += 1
    }
    o[0] = o[1]
    o[n - 1] = o[n - 2]
    return o
}

// 累加（离散积分）
public func cumsum(x: Array<Float64>, dt: Float64): Array<Float64> {
    let o = Array<Float64>(x.size, repeat: 0.0)
    var s = 0.0
    var i: Int64 = 0
    while (i < x.size) {
        s += x[i] * dt
        o[i] = s
        i += 1
    }
    return o
}
