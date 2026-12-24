package cjsim

import std.math.*
import std.collection.*

// ---------- 数学常数与复数（仓颉运算符重载演示） ----------

public let CJ_PI: Float64 = 3.14159265358979323846
public let CJ_TWO_PI: Float64 = 6.28318530717958647692

public struct Cx {
    public var re: Float64
    public var im: Float64
    public init(r: Float64, i: Float64) {
        this.re = r
        this.im = i
    }
}

public func cx(r: Float64, i: Float64): Cx {
    return Cx(r, i)
}

extend Cx {
    public operator func +(rhs: Cx): Cx {
        return cx(this.re + rhs.re, this.im + rhs.im)
    }
    public operator func -(rhs: Cx): Cx {
        return cx(this.re - rhs.re, this.im - rhs.im)
    }
    public operator func *(rhs: Cx): Cx {
        return cx(this.re * rhs.re - this.im * rhs.im,
                  this.re * rhs.im + this.im * rhs.re)
    }
    public operator func *(rhs: Float64): Cx {
        return cx(this.re * rhs, this.im * rhs)
    }
}

public func cAbs(a: Cx): Float64 {
    return sqrt(a.re * a.re + a.im * a.im)
}

public func cArg(a: Cx): Float64 {
    return atan2(a.im, a.re)
}

public func cConj(a: Cx): Float64 {
    return a.im
}

public func cPolar(r: Float64, th: Float64): Cx {
    return cx(r * cos(th), r * sin(th))
}

// e^{-j theta}
public func cExpNegJ(theta: Float64): Cx {
    return cx(cos(theta), -sin(theta))
}

// ---------- 数组工具 ----------

public func linspace(n: Int64, dt: Float64, t0: Float64): Array<Float64> {
    let a = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        a[i] = t0 + Float64(i) * dt
        i += 1
    }
    return a
}

public func maxAbs(a: Array<Float64>): Float64 {
    var m = 0.0
    for (v in a) {
        let t = abs(v)
        if (t > m) { m = t }
    }
    return m
}

public func energy(a: Array<Float64>): Float64 {
    var s = 0.0
    for (v in a) { s += v * v }
    return s
}

public func rms(a: Array<Float64>): Float64 {
    if (a.size == 0) { return 0.0 }
    return sqrt(energy(a) / Float64(a.size))
}

public func meanAbsErr(a: Array<Float64>, b: Array<Float64>): Float64 {
    let n = minI(a.size, b.size)
    if (n == 0) { return 0.0 }
    var s = 0.0
    var i: Int64 = 0
    while (i < n) {
        s += abs(a[i] - b[i])
        i += 1
    }
    return s / Float64(n)
}

public func minI(a: Int64, b: Int64): Int64 {
    if (a < b) { return a }
    return b
}

public func maxI(a: Int64, b: Int64): Int64 {
    if (a > b) { return a }
    return b
}

public func clampF(x: Float64, lo: Float64, hi: Float64): Float64 {
    if (x < lo) { return lo }
    if (x > hi) { return hi }
    return x
}

public func sincF(x: Float64): Float64 {
    if (abs(x) < 1.0e-12) { return 1.0 }
    let z = CJ_PI * x
    return sin(z) / z
}

// sin(pi x)/(pi x) 的归一化 sinc：sincF(x) = sin(pi x)/(pi x)
public func normalizeTo(a: Array<Float64>, peak: Float64): Array<Float64> {
    let m = maxAbs(a)
    if (m < 1.0e-12) { return a }
    let out = Array<Float64>(a.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < a.size) {
        out[i] = a[i] * peak / m
        i += 1
    }
    return out
}

// 确定性伪随机（线性同余），保证实验可复现
public func lcgNext(state: Int64): Int64 {
    return (1103515245 * state + 12345) % 2147483647
}

public func uniformNoise(n: Int64, seed: Int64): Array<Float64> {
    let out = Array<Float64>(n, repeat: 0.0)
    var s = seed
    var i: Int64 = 0
    while (i < n) {
        s = lcgNext(s)
        out[i] = 2.0 * Float64(s) / 2147483647.0 - 1.0
        i += 1
    }
    return out
}

// ---------- JSON 输出辅助 ----------

// 防御 NaN / Inf：仓颉插值默认 6 位小数，足够绘图精度
public func fmtNum(x: Float64): String {
    if (x != x) { return "0" }
    if (x > 1.0e15) { return "1e15" }
    if (x < -1.0e15) { return "-1e15" }
    return "${x}"
}

public func jsonEscape(s: String): String {
    let out = Array<Byte>(s.size * 6 + 8, repeat: 0)
    var k: Int64 = 0
    for (b in s) {
        if (b == 34 || b == 92) {
            out[k] = 92
            k += 1
            out[k] = b
            k += 1
        } else if (b == 10) {
            out[k] = 92
            k += 1
            out[k] = 110
            k += 1
        } else if (b == 13) {
            out[k] = 92
            k += 1
            out[k] = 114
            k += 1
        } else {
            out[k] = b
            k += 1
        }
    }
    return String.fromUtf8(out[0..k])
}

public func jsonArray(a: Array<Float64>): String {
    var sb = StringBuilder()
    sb.append("[")
    var i: Int64 = 0
    while (i < a.size) {
        if (i > 0) { sb.append(",") }
        sb.append(fmtNum(a[i]))
        i += 1
    }
    sb.append("]")
    return sb.toString()
}

public func jsonStringArray(a: ArrayList<String>): String {
    var sb = StringBuilder()
    sb.append("[")
    var i: Int64 = 0
    while (i < a.size) {
        if (i > 0) { sb.append(",") }
        sb.append("\"")
        sb.append(jsonEscape(a[i]))
        sb.append("\"")
        i += 1
    }
    sb.append("]")
    return sb.toString()
}
