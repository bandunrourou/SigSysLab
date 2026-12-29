package cjsim

import std.math.*

// ---------- 实验九内核：二阶连续系统的状态空间描述 ----------
// 传递函数 H(s) = (b1·s + b0) / (s² + a1·s + a0)
// 能控标准型：A = [[0,1],[-a0,-a1]], B = [0,1]ᵀ, C = [b0,b1], D = 0
//   ẋ1 = x2
//   ẋ2 = -a0·x1 - a1·x2 + u
//   y  = b0·x1 + b1·x2
// 状态反馈 u = r - k0·x1 - k1·x2  ⇒  A_cl = A - B·K
//   ⇒ 闭环特征多项式 s² + (a1+k1)s + (a0+k0)，极点可任意配置（因能控标准型必能控）。

public struct StateSys {
    public var a1: Float64
    public var a0: Float64
    public var b1: Float64
    public var b0: Float64
    public init(a1: Float64, a0: Float64, b1: Float64, b0: Float64) {
        this.a1 = a1
        this.a0 = a0
        this.b1 = b1
        this.b0 = b0
    }
}

public struct StateRun {
    public var t: Array<Float64>
    public var x1: Array<Float64>
    public var x2: Array<Float64>
    public var y: Array<Float64>
    public var u: Array<Float64>
    public init() {
        this.t = Array<Float64>(0, repeat: 0.0)
        this.x1 = Array<Float64>(0, repeat: 0.0)
        this.x2 = Array<Float64>(0, repeat: 0.0)
        this.y = Array<Float64>(0, repeat: 0.0)
        this.u = Array<Float64>(0, repeat: 0.0)
    }
}

// 状态导数（含状态反馈增益，k0/k1 为 0 即开环）
public func sDeriv(s: StateSys, x1: Float64, x2: Float64,
                   k0: Float64, k1: Float64, r: Float64): (Float64, Float64) {
    return (x2, -(s.a0 + k0) * x1 - (s.a1 + k1) * x2 + r)
}

public func sOutput(s: StateSys, x1: Float64, x2: Float64): Float64 {
    return s.b0 * x1 + s.b1 * x2
}

// 特征多项式 s² + a1·s + a0 的根（A 的特征值 = H(s) 的极点）
public func sEigs(s: StateSys): Array<Cx> {
    let disc = s.a1 * s.a1 - 4.0 * s.a0
    if (disc >= 0.0) {
        let q = sqrt(disc)
        return [cx((-s.a1 + q) / 2.0, 0.0), cx((-s.a1 - q) / 2.0, 0.0)]
    }
    return [cx(-s.a1 / 2.0, sqrt(-disc) / 2.0), cx(-s.a1 / 2.0, -sqrt(-disc) / 2.0)]
}

public func sZeta(s: StateSys): Float64 {
    if (s.a0 <= 0.0) { return 0.0 }
    return s.a1 / (2.0 * sqrt(s.a0))
}

public func sOmegaN(s: StateSys): Float64 {
    if (s.a0 <= 0.0) { return 0.0 }
    return sqrt(s.a0)
}

// 0=过阻尼(两实根) 1=临界阻尼(重根) 2=欠阻尼(共轭根) 3=不稳定(有右半平面根)
public func sDampingKind(s: StateSys): Int64 {
    let e = sEigs(s)
    if (e[0].re > 1.0e-9 || e[1].re > 1.0e-9) { return 3 }
    if (abs(e[0].im) > 1.0e-9) { return 2 }
    if (abs(e[0].re - e[1].re) < 1.0e-6) { return 1 }
    return 0
}

public func sKindLabel(k: Int64): String {
    if (k == 0) { return "过阻尼（两实极点，单调收敛）" }
    if (k == 1) { return "临界阻尼（重极点，最快无超调）" }
    if (k == 2) { return "欠阻尼（共轭极点，衰减振荡）" }
    return "不稳定（右半平面极点，发散）"
}

// 能控性矩阵 Mc = [B, AB] = [[0,1],[1,-a1]]，行列式恒为 -1（能控标准型必能控）
public func sControllability(s: StateSys): Float64 {
    // 按定义算一遍：B = (0,1)ᵀ，AB = (1,-a1)ᵀ，det[B,AB] = 0·(-a1) - 1·1 = -1，与 a0/a1 无关
    let b0 = 0.0
    let b1 = 1.0
    let ab0 = 1.0
    let ab1 = -s.a1
    return b0 * ab1 - ab0 * b1
}

// 能观性矩阵 Mo = [C; CA] = [[b0,b1],[-a0·b1, b0-a1·b1]]
// det = b0² - a1·b0·b1 + a0·b1² = b1²·(s0² + a1·s0 + a0)，s0 = -b0/b1 为 H(s) 零点
// 故 det=0 ⟺ 零点恰好等于某个极点（零极点对消，该模态不可观）
public func sObservability(s: StateSys): Float64 {
    return s.b0 * s.b0 - s.a1 * s.b0 * s.b1 + s.a0 * s.b1 * s.b1
}

public func sZero(s: StateSys): Float64 {
    if (abs(s.b1) < 1.0e-9) { return 0.0 }
    return -s.b0 / s.b1
}

// 外部参考输入 r(t)
public func sRef(mode: String, amp: Float64, freq: Float64, t: Float64, dt: Float64): Float64 {
    if (mode == "step") { return amp }
    if (mode == "sine") { return amp * sin(CJ_TWO_PI * freq * t) }
    if (mode == "impulse") {
        if (t < 2.0 * dt) { return amp / (2.0 * dt) }
        return 0.0
    }
    return 0.0
}

// 四阶 Runge-Kutta 积分（步长内 r 取步首值，dt 足够小时误差可忽略）
public func sSimulate(s: StateSys, x10: Float64, x20: Float64,
                      mode: String, amp: Float64, freq: Float64,
                      k0: Float64, k1: Float64, dur: Float64, n: Int64): StateRun {
    var run = StateRun()
    run.t = Array<Float64>(n, repeat: 0.0)
    run.x1 = Array<Float64>(n, repeat: 0.0)
    run.x2 = Array<Float64>(n, repeat: 0.0)
    run.y = Array<Float64>(n, repeat: 0.0)
    run.u = Array<Float64>(n, repeat: 0.0)
    let dt = dur / Float64(n)
    var v1 = x10
    var v2 = x20
    var i: Int64 = 0
    while (i < n) {
        let ti = Float64(i) * dt
        let r = sRef(mode, amp, freq, ti, dt)
        run.t[i] = ti
        run.x1[i] = v1
        run.x2[i] = v2
        run.y[i] = sOutput(s, v1, v2)
        run.u[i] = r - k0 * v1 - k1 * v2
        let f1 = sDeriv(s, v1, v2, k0, k1, r)
        let f2 = sDeriv(s, v1 + dt * f1[0] / 2.0, v2 + dt * f1[1] / 2.0, k0, k1, r)
        let f3 = sDeriv(s, v1 + dt * f2[0] / 2.0, v2 + dt * f2[1] / 2.0, k0, k1, r)
        let f4 = sDeriv(s, v1 + dt * f3[0], v2 + dt * f3[1], k0, k1, r)
        v1 = v1 + dt * (f1[0] + 2.0 * f2[0] + 2.0 * f3[0] + f4[0]) / 6.0
        v2 = v2 + dt * (f1[1] + 2.0 * f2[1] + 2.0 * f3[1] + f4[1]) / 6.0
        // 防御数值发散（如右半平面极点长时间积分）
        if (abs(v1) > 1.0e8) { v1 = 1.0e8 }
        if (abs(v2) > 1.0e8) { v2 = 1.0e8 }
        i += 1
    }
    return run
}

// 相平面速度场：颜色 = |ẋ| = √(x2² + ẋ2²)，即状态点运动的快慢
// grid 按图像行序存放（row=0 对应 gy1），与 drawField 的 ImageData 直接对应
public func sPhaseField(s: StateSys, k0: Float64, k1: Float64,
                        halfX: Float64, halfY: Float64, cap: Float64): Field {
    var f = Field()
    let nx: Int64 = 72
    let ny: Int64 = 64
    f.nx = nx
    f.ny = ny
    f.gx0 = -halfX
    f.gx1 = halfX
    f.gy0 = -halfY
    f.gy1 = halfY
    f.cap = cap
    f.xs = Array<Float64>(2, repeat: 0.0)
    f.ys = Array<Float64>(2, repeat: 0.0)
    f.grid = Array<Float64>(nx * ny, repeat: 0.0)
    var row: Int64 = 0
    while (row < ny) {
        let x2 = f.gy1 - (f.gy1 - f.gy0) * Float64(row) / Float64(ny - 1)
        var col: Int64 = 0
        while (col < nx) {
            let x1 = f.gx0 + (f.gx1 - f.gx0) * Float64(col) / Float64(nx - 1)
            let d2 = -(s.a0 + k0) * x1 - (s.a1 + k1) * x2
            let v = sqrt(x2 * x2 + d2 * d2)
            f.grid[row * nx + col] = clampF(v, 0.0, cap)
            col += 1
        }
        row += 1
    }
    return f
}

// 全响应 = 零输入响应 + 零状态响应：返回最大绝对偏差
public func sSuperpositionErr(full: StateRun, zi: StateRun, zs: StateRun): Float64 {
    var e = 0.0
    let n = minI(full.y.size, minI(zi.y.size, zs.y.size))
    var i: Int64 = 0
    while (i < n) {
        let d = abs(full.y[i] - (zi.y[i] + zs.y[i]))
        if (d > e) { e = d }
        i += 1
    }
    return e
}

public func sPeak(a: Array<Float64>): Float64 {
    var m = 0.0
    for (v in a) { if (abs(v) > m) { m = abs(v) } }
    return m
}

// 由期望闭环极点多项式 s² + a1d·s + a0d 反算状态反馈增益
public func sFeedbackGain(s: StateSys, a1d: Float64, a0d: Float64): (Float64, Float64) {
    return (a0d - s.a0, a1d - s.a1)
}

public func sEigText(s: StateSys): String {
    let e = sEigs(s)
    if (abs(e[0].im) < 1.0e-9) {
        return "λ1=${fmtNum(e[0].re)}, λ2=${fmtNum(e[1].re)}（实极点）"
    }
    return "λ=${fmtNum(e[0].re)}±j${fmtNum(abs(e[0].im))}（共轭极点）"
}
