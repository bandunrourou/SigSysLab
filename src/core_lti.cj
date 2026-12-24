package cjsim

import std.math.*

// ---------- 卷积与 LTI 系统 ----------

// 离散线性卷积 y[n] = sum_k x[k] h[n-k]，长度 nx+nh-1
public func conv(x: Array<Float64>, h: Array<Float64>): Array<Float64> {
    let nx = x.size
    let nh = h.size
    if (nx == 0 || nh == 0) { return Array<Float64>(0, repeat: 0.0) }
    let y = Array<Float64>(nx + nh - 1, repeat: 0.0)
    var n: Int64 = 0
    while (n < y.size) {
        var s = 0.0
        var k: Int64 = 0
        while (k < nx) {
            let j = n - k
            if (j >= 0 && j < nh) { s += x[k] * h[j] }
            k += 1
        }
        y[n] = s
        n += 1
    }
    return y
}

// 连续卷积的数值近似（矩形积分），dt 为积分步长
public func convContinuous(x: Array<Float64>, h: Array<Float64>, dt: Float64): Array<Float64> {
    let y = conv(x, h)
    let o = Array<Float64>(y.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < y.size) { o[i] = y[i] * dt; i += 1 }
    return o
}

// 圆周卷积（长度 N，用于演示 DFT 的时域圆周卷积性质）
public func convCircular(x: Array<Float64>, h: Array<Float64>, nn: Int64): Array<Float64> {
    let o = Array<Float64>(nn, repeat: 0.0)
    var n: Int64 = 0
    while (n < nn) {
        var s = 0.0
        var k: Int64 = 0
        while (k < nn) {
            var j = (n - k) % nn
            if (j < 0) { j += nn }
            if (k < x.size && j < h.size) { s += x[k] * h[j] }
            k += 1
        }
        o[n] = s
        n += 1
    }
    return o
}

// 互相关 r[l] = sum_n x[n] y[n+l]（用于信号检测/匹配滤波演示）
public func correlate(x: Array<Float64>, y: Array<Float64>, maxLag: Int64): Array<Float64> {
    let o = Array<Float64>(2 * maxLag + 1, repeat: 0.0)
    var l: Int64 = -maxLag
    while (l <= maxLag) {
        var s = 0.0
        var n: Int64 = 0
        while (n < x.size) {
            let j = n + l
            if (j >= 0 && j < y.size) { s += x[n] * y[j] }
            n += 1
        }
        o[l + maxLag] = s
        l += 1
    }
    return o
}

// 差分方程 LTI：sum_{k=0}^{na-1} a[k] y[n-k] = sum_{k=0}^{nb-1} b[k] x[n-k]
// a[0] 必须为 1
public func ltiResponse(b: Array<Float64>, a: Array<Float64>, x: Array<Float64>): Array<Float64> {
    let n = x.size
    let y = Array<Float64>(n, repeat: 0.0)
    let a0 = if (a.size > 0) { a[0] } else { 1.0 }
    var i: Int64 = 0
    while (i < n) {
        var s = 0.0
        var k: Int64 = 0
        while (k < b.size) {
            if (i - k >= 0) { s += b[k] * x[i - k] }
            k += 1
        }
        k = 1
        while (k < a.size) {
            if (i - k >= 0) { s -= a[k] * y[i - k] }
            k += 1
        }
        y[i] = s / a0
        i += 1
    }
    return y
}

public func impulseTrain(n: Int64): Array<Float64> {
    let x = Array<Float64>(n, repeat: 0.0)
    if (n > 0) { x[0] = 1.0 }
    return x
}

public func stepTrain(n: Int64): Array<Float64> {
    return Array<Float64>(n, repeat: 1.0)
}

public func impulseResponse(b: Array<Float64>, a: Array<Float64>, n: Int64): Array<Float64> {
    return ltiResponse(b, a, impulseTrain(n))
}

public func stepResponse(b: Array<Float64>, a: Array<Float64>, n: Int64): Array<Float64> {
    return ltiResponse(b, a, stepTrain(n))
}

// 系统是否 BIBO 稳定：对二阶系统 a=[1,a1,a2] 用 Jury 判据近似判定；
// 一般情形用冲激响应绝对和是否收敛来数值判别
public func stableByImpulse(b: Array<Float64>, a: Array<Float64>, n: Int64): Float64 {
    let h = impulseResponse(b, a, n)
    var s = 0.0
    for (v in h) { s += abs(v) }
    // 归一化后的尾部能量：越小越稳定
    let half = n / 2
    var tail = 0.0
    var i: Int64 = half
    while (i < n) { tail += abs(h[i]); i += 1 }
    if (s < 1.0e-9) { return 0.0 }
    return tail / s
}
