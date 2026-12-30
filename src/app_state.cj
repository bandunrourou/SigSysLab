package cjsim

import std.math.*

// ---------- 实验九：状态空间与状态轨迹 ----------
// 教学主线：同一个二阶系统 H(s)=(b1·s+b0)/(s²+a1·s+a0)
//   → 相平面（看见内部状态在运动）
//   → 响应分解（看见线性性）
//   → 模态与极点（看见阻尼比如何决定形状）
//   → 状态反馈（看见极点被"搬"到指定位置）
// 复用实验八的 Field 热力图基础设施绘制相平面速度场与 s 平面散点。

public func stateParams(p: Params): StateSys {
    return StateSys(
        clampF(pNum(p, "a1", 7.0), -6.0, 20.0),
        clampF(pNum(p, "a0", 12.0), 0.5, 60.0),
        clampF(pNum(p, "b1", 4.0), 0.0, 20.0),
        clampF(pNum(p, "b0", 10.0), -20.0, 40.0))
}

public func stateView(p: Params): String {
    let v = pStr(p, "view", "traj")
    if (v == "traj" || v == "decomp" || v == "modal" || v == "feedback") { return v }
    // 兼容 sub=state 之类的深链接写法
    let sub = pStr(p, "sub", "")
    if (sub == "traj" || sub == "decomp" || sub == "modal" || sub == "feedback") { return sub }
    return "traj"
}

public func stateFormula(s: StateSys): String {
    return "H(s)=(${fmt3(s.b1)}s+${fmt3(s.b0)})/(s²+${fmt3(s.a1)}s+${fmt3(s.a0)})；能控标准型 A=[[0,1],[-a₀,-a₁]], B=[0,1]ᵀ, C=[b₀,b₁], D=0"
}

public func stateNote(s: StateSys, view: String): String {
    let base = "【状态空间描述】${stateFormula(s)}。ẋ₁=x₂，ẋ₂=-a₀x₁-a₁x₂+u，y=b₀x₁+b₁x₂。A 的特征值 ${sEigText(s)} 就是 H(s) 的极点；阻尼比 ζ=a₁/(2√a₀)=${fmt3(sZeta(s))}，自然频率 ωₙ=√a₀=${fmt3(sOmegaN(s))}。"
    if (view == "traj") {
        return base + "相平面把时间隐藏掉：每个点是 (x₁,x₂)，整条曲线是状态点的运动轨迹，背景颜色是 |ẋ|（运动快慢），原点是无输入时的平衡点。轨迹形状由特征值决定，与 B、C 无关。"
    }
    if (view == "decomp") {
        return base + "线性系统的响应可拆为「零输入响应（初态引起、输入为零）+ 零状态响应（输入引起、初态为零）」；本视图用三次独立的 RK4 积分分别计算，再用指标校验叠加误差。"
    }
    if (view == "modal") {
        return base + "只改变 a₁（即阻尼比 ζ），保持 a₀ 不变，四条冲激响应展示过阻尼 → 临界阻尼 → 欠阻尼 → 不稳定的形态演变；副图给出四种情形在 s 平面上的极点位置，实部决定衰减、虚部决定振荡。"
    }
    return base + "状态反馈 u=r-k₀x₁-k₁x₂ 使 A_cl=A-BK，闭环特征多项式变为 s²+(a₁+k₁)s+(a₀+k₀)。能控标准型的能控矩阵 det=-1≠0，故极点可任意配置；能观矩阵 det=b₀²-a₁b₀b₁+a₀b₁²，为 0 时对应零极点对消（隐藏模态）。"
}

public func expState(p: Params): SimResult {
    var r = SimResult()
    r.title = "实验九 · 状态空间与状态轨迹"
    let s = stateParams(p)
    let view = stateView(p)
    let x10 = clampF(pNum(p, "x10", 1.0), -5.0, 5.0)
    let x20 = clampF(pNum(p, "x20", 0.0), -8.0, 8.0)
    let mode = pStr(p, "mode", "step")
    let amp = clampF(pNum(p, "amp", 1.0), 0.0, 3.0)
    let freq = clampF(pNum(p, "freq", 0.5), 0.05, 3.0)
    let k0 = clampF(pNum(p, "k0", 0.0), -30.0, 60.0)
    let k1 = clampF(pNum(p, "k1", 0.0), -10.0, 30.0)
    let dur = clampF(pNum(p, "dur", 6.0), 1.0, 20.0)
    let n = clampInt(pInt(p, "n", 512), 128, 2048)
    r.note = stateNote(s, view)
    let e = sEigs(s)
    let z = sZeta(s)
    let wn = sOmegaN(s)
    let kind = sDampingKind(s)

    if (view == "traj") {
        r.xlabel = "时间 t / s"
        r.ylabel = "状态 / 输出幅度"
        r.xlabel2 = "状态 x₁"
        r.ylabel2 = "状态 x₂"
        let run = sSimulate(s, x10, x20, mode, amp, freq, k0, k1, dur, n)
        addSeries(r, "状态 x₁(t)", run.t, run.x1, "line", C_BLUE)
        addSeries(r, "状态 x₂(t)", run.t, run.x2, "line", C_ORANGE)
        addSeries(r, "输出 y(t)=b₀x₁+b₁x₂", run.t, run.y, "line", C_GREEN)
        // 相平面用正方形视窗：前端按 1:1 像素比例绘制，x/y 半径不等会把相图挤成窄条
        let half = maxF(1.5, 1.35 * maxF(maxF(abs(x10), sPeak(run.x1)), maxF(abs(x20), sPeak(run.x2))))
        let halfX = half
        let halfY = half
        let fld = sPhaseField(s, k0, k1, halfX, halfY, maxF(20.0, 8.0 * maxF(halfX, halfY)))
        addHeat(r, "相平面速度场 |ẋ|", fld)
        addSeries(r, "状态轨迹 (x₁,x₂)", run.x1, run.x2, "traj", C_RED, panel: 1)
        let eq = Array<Float64>(1, repeat: 0.0)
        addSeries(r, "平衡点（原点）", eq, eq, "eqpt", C_GRAY, panel: 1)
        addMetric(r, "阻尼比 ζ", z)
        addMetric(r, "自然频率 ωₙ", wn)
        addMetric(r, "特征值实部 Re(λ)", e[0].re)
        addMetric(r, "特征值虚部 |Im(λ)|", abs(e[0].im))
        addMetric(r, "阻尼类型编码 (0过/1临/2欠/3不稳)", Float64(kind))
        addMetric(r, "能控矩阵 det", sControllability(s))
        addMetric(r, "能观矩阵 det", sObservability(s))
        addMetric(r, "终点状态范数", sqrt(run.x1[n - 1] * run.x1[n - 1] + run.x2[n - 1] * run.x2[n - 1]))
        addHint(r, "当前为「${sKindLabel(kind)}」：把 a₁ 调小（ζ<1）轨迹会绕着原点螺旋收敛，调到负值则螺旋发散。")
        addHint(r, "背景颜色表示状态点运动速度 |ẋ|，不是能量；轨迹越靠近原点颜色越冷。改变初态 x₁₀/x₂₀ 只是换一条轨迹，整个向量场（由 A 决定）不变。")
        addHint(r, "状态变量是内部量：B、C 只影响输入如何注入、输出如何读出，不改变相平面向量场与特征值。")
    } else if (view == "decomp") {
        r.xlabel = "时间 t / s"
        r.ylabel = "输出 y(t)"
        r.xlabel2 = "时间 t / s"
        r.ylabel2 = "状态 x₁(t)"
        let full = sSimulate(s, x10, x20, mode, amp, freq, k0, k1, dur, n)
        let zi = sSimulate(s, x10, x20, "zero", amp, freq, k0, k1, dur, n)
        let zs = sSimulate(s, 0.0, 0.0, mode, amp, freq, k0, k1, dur, n)
        addSeries(r, "全响应 y(t)", full.t, full.y, "line", C_BLUE)
        addSeries(r, "零输入响应 y_zi(t)", zi.t, zi.y, "line", C_ORANGE)
        addSeries(r, "零状态响应 y_zs(t)", zs.t, zs.y, "line", C_GREEN)
        addSeries(r, "全响应 x₁(t)", full.t, full.x1, "line", C_BLUE, panel: 1)
        addSeries(r, "零输入 x₁(t)", zi.t, zi.x1, "line", C_ORANGE, panel: 1)
        addSeries(r, "零状态 x₁(t)", zs.t, zs.x1, "line", C_GREEN, panel: 1)
        addMetric(r, "叠加误差 max|y-(y_zi+y_zs)|", sSuperpositionErr(full, zi, zs))
        addMetric(r, "零输入响应峰值", sPeak(zi.y))
        addMetric(r, "零状态响应峰值", sPeak(zs.y))
        addMetric(r, "全响应峰值", sPeak(full.y))
        addMetric(r, "初态范数", sqrt(x10 * x10 + x20 * x20))
        addMetric(r, "阻尼比 ζ", z)
        addHint(r, "三条曲线由三次独立积分产生，蓝线应严丝合缝等于橙+绿；「叠加误差」指标应接近 0（数值积分误差量级）。")
        addHint(r, "把 mode 改成 zero，绿线（零状态响应）消失，蓝线与橙线重合；把初态 x₁₀、x₂₀ 都改为 0，橙线消失。")
        addHint(r, "零输入响应体现系统的「自然模态」（由 A 的特征值决定），零状态响应体现输入与 B、C 的作用，二者物理来源完全不同。")
    } else if (view == "modal") {
        r.xlabel = "时间 t / s"
        r.ylabel = "冲激响应幅度"
        r.xlabel2 = "Re(s)"
        r.ylabel2 = "Im(s)"
        let zetas = [1.5, 1.0, 0.35, -0.25]
        let labels = ["过阻尼 ζ=1.5", "临界阻尼 ζ=1", "欠阻尼 ζ=0.35", "不稳定 ζ=-0.25"]
        let colors = [C_BLUE, C_GREEN, C_ORANGE, C_RED]
        var i: Int64 = 0
        while (i < zetas.size) {
            let a1i = 2.0 * zetas[i] * wn
            let si = StateSys(a1i, s.a0, s.b1, s.b0)
            let ri = sSimulate(si, 0.0, 0.0, "impulse", 1.0, freq, 0.0, 0.0, dur, n)
            addSeries(r, labels[i], ri.t, ri.y, "line", colors[i])
            let ei = sEigs(si)
            let px = Array<Float64>(ei.size, repeat: 0.0)
            let py = Array<Float64>(ei.size, repeat: 0.0)
            var j: Int64 = 0
            while (j < ei.size) { px[j] = ei[j].re; py[j] = ei[j].im; j += 1 }
            addSeries(r, labels[i] + " 极点", px, py, "cross", colors[i], panel: 1)
            i += 1
        }
        let vx = Array<Float64>(2, repeat: 0.0)
        let vy = Array<Float64>(2, repeat: 0.0)
        vy[0] = -1.4 * wn
        vy[1] = 1.4 * wn
        addSeries(r, "虚轴 σ=0", vx, vy, "vline", C_GRAY, panel: 1)
        addMetric(r, "当前系统 ζ", z)
        addMetric(r, "自然频率 ωₙ", wn)
        addMetric(r, "当前极点实部", e[0].re)
        addMetric(r, "当前极点虚部", abs(e[0].im))
        addMetric(r, "当前阻尼类型编码", Float64(kind))
        addHint(r, "四条曲线共用同一个 a₀=ωₙ²，只改 a₁（即 ζ）：极点沿 s 平面从实轴分裂为共轭对，穿过虚轴后系统失稳。")
        addHint(r, "ζ=1 是临界阻尼（重极点，最快无超调）；ζ<1 出现振荡，超调量约 exp(-πζ/√(1-ζ²))；ζ<0 极点进入右半平面。")
        addHint(r, "副图 × 为极点位置：横坐标实部决定衰减/增长速率，纵坐标虚部决定振荡角频率。")
    } else {
        r.xlabel = "时间 t / s"
        r.ylabel = "输出 y(t)"
        r.xlabel2 = "Re(s)"
        r.ylabel2 = "Im(s)"
        // 反馈视图关注零状态阶跃响应：初态归零，避免初态贡献掩盖反馈效果
        let open = sSimulate(s, 0.0, 0.0, mode, amp, freq, 0.0, 0.0, dur, n)
        let close = sSimulate(s, 0.0, 0.0, mode, amp, freq, k0, k1, dur, n)
        addSeries(r, "开环 y(t)（K=0）", open.t, open.y, "line", C_GRAY)
        addSeries(r, "闭环 y(t)（状态反馈）", close.t, close.y, "line", C_BLUE)
        let sc = StateSys(s.a1 + k1, s.a0 + k0, s.b1, s.b0)
        let ec = sEigs(sc)
        let px = Array<Float64>(e.size, repeat: 0.0)
        let py = Array<Float64>(e.size, repeat: 0.0)
        var j: Int64 = 0
        while (j < e.size) { px[j] = e[j].re; py[j] = e[j].im; j += 1 }
        addSeries(r, "开环极点", px, py, "cross", C_RED, panel: 1)
        let cx2 = Array<Float64>(ec.size, repeat: 0.0)
        let cy2 = Array<Float64>(ec.size, repeat: 0.0)
        j = 0
        while (j < ec.size) { cx2[j] = ec[j].re; cy2[j] = ec[j].im; j += 1 }
        addSeries(r, "闭环极点", cx2, cy2, "opencircle", C_GREEN, panel: 1)
        let vx = Array<Float64>(2, repeat: 0.0)
        let vy = Array<Float64>(2, repeat: 0.0)
        vy[0] = -1.5 * maxF(wn, sqrt(abs(s.a0 + k0)))
        vy[1] = 1.5 * maxF(wn, sqrt(abs(s.a0 + k0)))
        addSeries(r, "虚轴 σ=0", vx, vy, "vline", C_GRAY, panel: 1)
        addMetric(r, "能控矩阵 det [B,AB]", sControllability(s))
        addMetric(r, "能观矩阵 det [C;CA]", sObservability(s))
        addMetric(r, "开环 ζ", z)
        addMetric(r, "闭环 ζ", sZeta(sc))
        addMetric(r, "闭环极点实部", ec[0].re)
        addMetric(r, "闭环反馈增益 k₀", k0)
        addMetric(r, "闭环反馈增益 k₁", k1)
        addMetric(r, "开环响应峰值", sPeak(open.y))
        addMetric(r, "闭环响应峰值", sPeak(close.y))
        let detO = sObservability(s)
        if (abs(detO) < 0.5) {
            addHint(r, "能观矩阵行列式≈0：H(s) 的零点 ${fmt3(sZero(s))} 与某个极点对消，该模态被隐藏——输入输出描述会「少一个状态」，正是状态空间描述优于传递函数之处。")
        } else {
            addHint(r, "能控矩阵 det=-1≠0（能控标准型必能控），能观矩阵 det=${fmt3(detO)}≠0，系统既能控又能观；此时状态反馈可任意配置闭环极点。")
        }
        addHint(r, "本视图为初态归零的阶跃响应，专门对比开环/闭环的动态品质（超调、调节时间）；闭环特征多项式为 s²+(a₁+k₁)s+(a₀+k₀)，k₁ 主要调阻尼（实部），k₀ 主要调刚度（虚部/ωₙ）。")
        addHint(r, "由期望多项式 s²+a₁ᵈs+a₀ᵈ 反算 K：k₀=a₀ᵈ-a₀，k₁=a₁ᵈ-a₁；例如想要 ζ=0.7、ωₙ=5，取 a₁ᵈ=7、a₀ᵈ=25。")
        addHint(r, "状态反馈改变 A_cl 但不改变 B、C，且要求全部状态可测量；若某个模态不能观，就无法用输出重构状态。")
    }
    return r
}
