package cjsim

import std.math.*
import std.collection.*

// ---------- 三大变换域内核 ----------
// 傅里叶变换：X(jω) = ∫ x(t) e^{-jωt} dt          （s 平面的虚轴切面）
// 拉普拉斯变换：X(s) = ∫ x(t) e^{-st} dt, s=σ+jω  （整个 s 平面 + ROC）
// Z 变换：X(z) = Σ x[n] z^{-n}, z = r e^{jΩ}      （整个 z 平面 + ROC）
// 关系：s 平面虚轴 → FT；z 平面单位圆 → DTFT；z = e^{sT} 把 s 平面映射为 z 平面。
// 本模块对 4 类常见信号给出解析 X(s)/X(z)，并用 s/z 平面网格求 |X| 供热力图绘制。

public let FIELD_CAP: Float64 = 20.0     // |X| 显示上限（极点处截断，避免无穷大）
public let FIELD_NX: Int64 = 72
public let FIELD_NY: Int64 = 64

// 复数除法（core_base 只重载了 + - *）
public func cDiv(a: Cx, b: Cx): Cx {
    let d = b.re * b.re + b.im * b.im
    if (d < 1.0e-12) { return cx(0.0, 0.0) }
    return cx((a.re * b.re + a.im * b.im) / d,
              (a.im * b.re - a.re * b.im) / d)
}

// |a/b|，分母趋零时返回上限（极点）
public func divMag(a: Cx, b: Cx): Float64 {
    let d = b.re * b.re + b.im * b.im
    if (d < 1.0e-10) { return FIELD_CAP }
    return cAbs(cDiv(a, b))
}

// e^{-s·k}，s = σ + jω
public func cExpS(s: Cx, k: Float64): Cx {
    let m = exp(-s.re * k)
    return cx(m * cos(s.im * k), -m * sin(s.im * k))
}

public func cUnit(): Cx { return cx(1.0, 0.0) }
public func cZero(): Cx { return cx(0.0, 0.0) }

// ---------- 零极点与 ROC ----------

public struct PZ {
    public var poles: Array<Cx>
    public var zeros: Array<Cx>
    public var lo: Float64
    public var hi: Float64
    public var text: String
    public init(poles: Array<Cx>, zeros: Array<Cx>, lo: Float64,
                hi: Float64, text: String) {
        this.poles = poles
        this.zeros = zeros
        this.lo = lo
        this.hi = hi
        this.text = text
    }
}

public func cxArray(items: ArrayList<Cx>): Array<Cx> {
    let a = Array<Cx>(items.size, repeat: cx(0.0, 0.0))
    var i: Int64 = 0
    while (i < items.size) {
        a[i] = items[i]
        i += 1
    }
    return a
}

// 采样周期 T 下的离散域参数：r = e^{-aT}，Ω0 = ω0·T，M = 矩形序列长度
public func discreteR(a: Float64, t: Float64): Float64 {
    return clampF(exp(-a * t), 0.001, 0.999)
}

public func rectLen(tau: Float64, t: Float64): Int64 {
    let m = Int64(round(tau / t))
    if (m < 2) { return 2 }
    if (m > 40) { return 40 }
    return m
}

public func ltPZ(key: String, a: Float64, f0: Float64): PZ {
    let poles = ArrayList<Cx>()
    let zeros = ArrayList<Cx>()
    let w0 = CJ_TWO_PI * f0
    var lo = -6.0
    var hi = 6.0
    var text = ""
    if (key == "exp") {
        poles.add(cx(-a, 0.0))
        lo = -a
        text = "Re(s) > -a = ${fmt3(-a)}"
    } else if (key == "rect") {
        text = "整个 s 平面（有限时长信号，X(s) 为整函数）"
        lo = -6.0
    } else if (key == "dexp") {
        poles.add(cx(-a, 0.0))
        poles.add(cx(a, 0.0))
        lo = -a
        hi = a
        text = "-a < Re(s) < a（带状 ROC，${fmt3(-a)} ~ ${fmt3(a)}）"
    } else if (key == "dsin") {
        poles.add(cx(-a, -w0))
        poles.add(cx(-a, w0))
        lo = -a
        text = "Re(s) > -a = ${fmt3(-a)}"
    }
    return PZ(cxArray(poles), cxArray(zeros), lo, hi, text)
}

public func ztPZ(key: String, a: Float64, tau: Float64, f0: Float64, t: Float64): PZ {
    let poles = ArrayList<Cx>()
    let zeros = ArrayList<Cx>()
    let r = discreteR(a, t)
    let om0 = CJ_TWO_PI * f0 * t
    let m = rectLen(tau, t)
    var lo = 0.0
    var hi = 3.0
    var text = ""
    if (key == "exp") {
        poles.add(cx(r, 0.0))
        zeros.add(cZero())
        lo = r
        text = "|z| > r = ${fmt3(r)}"
    } else if (key == "rect") {
        var k: Int64 = 1
        while (k < m) {
            let th = CJ_TWO_PI * Float64(k) / Float64(m)
            zeros.add(cPolar(1.0, th))
            k += 1
        }
        lo = 0.0
        text = "|z| > 0（有限长因果序列，仅 z=0 除外）"
    } else if (key == "dexp") {
        poles.add(cx(r, 0.0))
        poles.add(cx(1.0 / r, 0.0))
        zeros.add(cZero())
        lo = r
        hi = 1.0 / r
        text = "r < |z| < 1/r（${fmt3(r)} ~ ${fmt3(1.0 / r)}）"
    } else if (key == "dsin") {
        poles.add(cPolar(r, om0))
        poles.add(cPolar(r, -om0))
        zeros.add(cZero())
        lo = r
        text = "|z| > r = ${fmt3(r)}"
    }
    return PZ(cxArray(poles), cxArray(zeros), lo, hi, text)
}

// ---------- 解析变换表达式 ----------

// 拉普拉斯变换 X(s) 的幅度（s = sig + j·w）
public func ltMag(key: String, a: Float64, tau: Float64, f0: Float64,
                  sig: Float64, w: Float64): Float64 {
    let s = cx(sig, w)
    let w0 = CJ_TWO_PI * f0
    var v = 0.0
    if (key == "exp") {
        // X(s) = 1/(s+a)
        v = divMag(cUnit(), s + cx(a, 0.0))
    } else if (key == "rect") {
        // X(s) = (1 - e^{-sτ})/s，s=0 处可去奇点，值为 τ
        if (cAbs(s) < 1.0e-7) {
            v = tau
        } else {
            v = divMag(cUnit() - cExpS(s, tau), s)
        }
    } else if (key == "dexp") {
        // X(s) = 2a/(a² - s²)
        v = divMag(cx(2.0 * a, 0.0), cx(a * a, 0.0) - s * s)
    } else if (key == "dsin") {
        // X(s) = ω0 / ((s+a)² + ω0²)
        let q = s + cx(a, 0.0)
        v = divMag(cx(w0, 0.0), q * q + cx(w0 * w0, 0.0))
    }
    return clampF(v, 0.0, FIELD_CAP)
}

// 傅里叶变换 = 拉普拉斯变换在虚轴 σ=0 上的取值（ROC 含虚轴时成立）
public func ftMag(key: String, a: Float64, tau: Float64, f0: Float64, w: Float64): Float64 {
    return ltMag(key, a, tau, f0, 0.0, w)
}

// Z 变换 X(z) 的幅度（z = zr + j·zi）
public func ztMag(key: String, a: Float64, tau: Float64, f0: Float64,
                  t: Float64, zr: Float64, zi: Float64): Float64 {
    let z = cx(zr, zi)
    let r = discreteR(a, t)
    let om0 = CJ_TWO_PI * f0 * t
    let m = rectLen(tau, t)
    var v = 0.0
    if (key == "exp") {
        // X(z) = z/(z-r)
        v = divMag(z, z - cx(r, 0.0))
    } else if (key == "rect") {
        // 有限长矩形序列：X(z) = Σ_{n=0}^{M-1} z^{-n}（级数求和，避免 z=1 处 0/0）
        if (cAbs(z) < 0.02) {
            v = FIELD_CAP
        } else {
            var acc = cZero()
            var zn = cUnit()
            let zinv = cDiv(cUnit(), z)
            var k: Int64 = 0
            while (k < m) {
                acc = acc + zn
                zn = zn * zinv
                k += 1
            }
            v = cAbs(acc)
        }
    } else if (key == "dexp") {
        // X(z) = z(1-r²) / ((z-r)(1-rz))
        let num = z * (1.0 - r * r)
        let den = (z - cx(r, 0.0)) * (cUnit() - cx(r, 0.0) * z)
        v = divMag(num, den)
    } else if (key == "dsin") {
        // X(z) = (r sinΩ0)·z / (z² - 2r cosΩ0·z + r²)
        let num = z * (r * sin(om0))
        let den = z * z - z * (2.0 * r * cos(om0)) + cx(r * r, 0.0)
        v = divMag(num, den)
    }
    return clampF(v, 0.0, FIELD_CAP)
}

// DTFT = Z 变换在单位圆 z = e^{jΩ} 上的取值
public func dtftMag(key: String, a: Float64, tau: Float64, f0: Float64,
                    t: Float64, om: Float64): Float64 {
    return ztMag(key, a, tau, f0, t, cos(om), sin(om))
}

// ---------- 时域波形 ----------

public func tSignalTime(key: String, a: Float64, tau: Float64, f0: Float64,
                        n: Int64, dur: Float64): (Array<Float64>, Array<Float64>) {
    let t = linspace(n, dur / Float64(n), -dur * 0.25)
    let x = Array<Float64>(n, repeat: 0.0)
    let w0 = CJ_TWO_PI * f0
    var i: Int64 = 0
    while (i < n) {
        let ti = t[i]
        var v = 0.0
        if (key == "exp") {
            v = if (ti >= 0.0) { exp(-a * ti) } else { 0.0 }
        } else if (key == "rect") {
            v = if (ti >= 0.0 && ti <= tau) { 1.0 } else { 0.0 }
        } else if (key == "dexp") {
            let at = if (ti < 0.0) { -ti } else { ti }
            v = exp(-a * at)
        } else if (key == "dsin") {
            v = if (ti >= 0.0) { exp(-a * ti) * sin(w0 * ti) } else { 0.0 }
        }
        x[i] = v
        i += 1
    }
    return (t, x)
}

// ---------- 变换域平面网格（热力图数据） ----------
// grid 按「图像行序」存放：row=0 对应 gy1（顶部），col=0 对应 gx0（左侧），
// 前端可直接灌入 ImageData，无需再做行列翻转。

public struct Field {
    public var grid: Array<Float64>
    public var xs: Array<Float64>
    public var ys: Array<Float64>
    public var nx: Int64
    public var ny: Int64
    public var gx0: Float64
    public var gx1: Float64
    public var gy0: Float64
    public var gy1: Float64
    public var cap: Float64
    public init() {
        this.grid = Array<Float64>(0, repeat: 0.0)
        this.xs = Array<Float64>(0, repeat: 0.0)
        this.ys = Array<Float64>(0, repeat: 0.0)
        this.nx = 0
        this.ny = 0
        this.gx0 = -1.0
        this.gx1 = 1.0
        this.gy0 = -1.0
        this.gy1 = 1.0
        this.cap = FIELD_CAP
    }
}

public func sPlaneField(key: String, a: Float64, tau: Float64, f0: Float64): Field {
    var f = Field()
    let pz = ltPZ(key, a, f0)
    // s 平面取正方形视窗：前端按 1:1 像素比例绘制，坐标范围不等比会把极点圈压成细条。
    // 半宽取极点坐标极值的 1.25 倍，保证共轭极点（如衰减正弦的 ω=±2πf₀）始终落在视窗内。
    var ext = maxF(3.0, a + 1.6)
    for (p in pz.poles) {
        ext = maxF(ext, 1.25 * maxF(abs(p.re), abs(p.im)))
    }
    let gx1 = ext
    f.gx0 = -gx1
    f.gx1 = gx1
    let gy1 = gx1
    f.gy0 = -gy1
    f.gy1 = gy1
    f.nx = FIELD_NX
    f.ny = FIELD_NY
    f.xs = linspace(f.nx, (f.gx1 - f.gx0) / Float64(f.nx - 1), f.gx0)
    f.ys = linspace(f.ny, (f.gy1 - f.gy0) / Float64(f.ny - 1), f.gy0)
    f.grid = Array<Float64>(f.nx * f.ny, repeat: 0.0)
    var row: Int64 = 0
    while (row < f.ny) {
        let w = f.gy1 - Float64(row) * (f.gy1 - f.gy0) / Float64(f.ny - 1)
        var col: Int64 = 0
        while (col < f.nx) {
            let sig = f.gx0 + Float64(col) * (f.gx1 - f.gx0) / Float64(f.nx - 1)
            f.grid[row * f.nx + col] = ltMag(key, a, tau, f0, sig, w)
            col += 1
        }
        row += 1
    }
    // 极点处 |X|→∞：把最近的网格单元直接标为上限，形成清晰亮斑
    for (p in pz.poles) {
        let col = Int64(round((p.re - f.gx0) / (f.gx1 - f.gx0) * Float64(f.nx - 1)))
        let row2 = Int64(round((f.gy1 - p.im) / (f.gy1 - f.gy0) * Float64(f.ny - 1)))
        if (col >= 0 && col < f.nx && row2 >= 0 && row2 < f.ny) {
            f.grid[row2 * f.nx + col] = FIELD_CAP
        }
    }
    return f
}

public func zPlaneField(key: String, a: Float64, tau: Float64, f0: Float64, t: Float64): Field {
    var f = Field()
    let pz = ztPZ(key, a, tau, f0, t)
    let ext = clampF(pz.hi * 1.15, 1.5, 2.6)
    f.gx0 = -ext
    f.gx1 = ext
    f.gy0 = -ext
    f.gy1 = ext
    f.nx = FIELD_NX
    f.ny = FIELD_NY
    f.xs = linspace(f.nx, (f.gx1 - f.gx0) / Float64(f.nx - 1), f.gx0)
    f.ys = linspace(f.ny, (f.gy1 - f.gy0) / Float64(f.ny - 1), f.gy0)
    f.grid = Array<Float64>(f.nx * f.ny, repeat: 0.0)
    var row: Int64 = 0
    while (row < f.ny) {
        let zi = f.gy1 - Float64(row) * (f.gy1 - f.gy0) / Float64(f.ny - 1)
        var col: Int64 = 0
        while (col < f.nx) {
            let zr = f.gx0 + Float64(col) * (f.gx1 - f.gx0) / Float64(f.nx - 1)
            f.grid[row * f.nx + col] = ztMag(key, a, tau, f0, t, zr, zi)
            col += 1
        }
        row += 1
    }
    for (p in pz.poles) {
        let col = Int64(round((p.re - f.gx0) / (f.gx1 - f.gx0) * Float64(f.nx - 1)))
        let row2 = Int64(round((f.gy1 - p.im) / (f.gy1 - f.gy0) * Float64(f.ny - 1)))
        if (col >= 0 && col < f.nx && row2 >= 0 && row2 < f.ny) {
            f.grid[row2 * f.nx + col] = FIELD_CAP
        }
    }
    return f
}

public func maxF(a: Float64, b: Float64): Float64 {
    if (a > b) { return a }
    return b
}

// 解析曲线：在 [lo, hi] 上均匀取 n 点求 |X|
public func analyticCurve(mode: String, key: String, a: Float64, tau: Float64,
                          f0: Float64, t: Float64, lo: Float64, hi: Float64,
                          n: Int64): (Array<Float64>, Array<Float64>) {
    let xs = Array<Float64>(n, repeat: 0.0)
    let ys = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        let v = lo + (hi - lo) * Float64(i) / Float64(n - 1)
        xs[i] = v
        if (mode == "ft") {
            ys[i] = ftMag(key, a, tau, f0, v)
        } else {
            ys[i] = dtftMag(key, a, tau, f0, t, v)
        }
        i += 1
    }
    return (xs, ys)
}

public func signalLabel(key: String): String {
    if (key == "exp") { return "单边指数 e^{-at}u(t)" }
    if (key == "rect") { return "矩形脉冲（0 ≤ t ≤ τ）" }
    if (key == "dexp") { return "双边指数 e^{-a|t|}" }
    if (key == "dsin") { return "衰减正弦 e^{-at}sin(ω₀t)u(t)" }
    return "未知信号"
}
