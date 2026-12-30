package cjsim

import std.collection.*

// ---------- 实验指导书：结构化引导数据（由仓颉引擎随 /api 一并返回） ----------
// 设计意图：把「目标 → 预备知识 → 分步操作 → 预期现象 → 思考题 → 结论判据」
// 做成一等数据，而不是散落在网页里的说明文字。前端只负责渲染与交互。

public struct GuideStep {
    public var title: String
    public var text: String
    public var preset: String    // k=v&k=v，可一键应用到参数面板
    public var expect: String    // 该步应当观察到的现象 / 指标判据
    public init(title: String, text: String, preset: String, expect: String) {
        this.title = title
        this.text = text
        this.preset = preset
        this.expect = expect
    }
}

// 检查点判据（M1-4）：某一步必须满足的内核指标区间。判据只在仓颉侧定义，
// 前端只拿到一句可展示的文字，实际比较由 /check 用内核指标完成。
public struct JudgeDef {
    public var step: Int64
    public var metric: String
    public var lo: Float64
    public var hi: Float64
    public var loOn: Bool
    public var hiOn: Bool
    public init(step: Int64, metric: String, lo: Float64, hi: Float64, loOn: Bool, hiOn: Bool) {
        this.step = step
        this.metric = metric
        this.lo = lo
        this.hi = hi
        this.loOn = loOn
        this.hiOn = hiOn
    }
}

// 判据的展示文本，例如「最大超调量 ∈ [0.150, 0.220]」
public func judgeTextOf(j: JudgeDef): String {
    if (j.loOn && j.hiOn) {
        return "${j.metric} ∈ [${fmt3(j.lo)}, ${fmt3(j.hi)}]"
    }
    if (j.loOn) { return "${j.metric} ≥ ${fmt3(j.lo)}" }
    if (j.hiOn) { return "${j.metric} ≤ ${fmt3(j.hi)}" }
    return "${j.metric} 需有数值"
}

public struct Guide {
    public var exp: String
    public var title: String
    public var goal: String
    public var prereq: String
    public var formula: String
    public var level: String
    public var minutes: Int64
    public var steps: ArrayList<GuideStep>
    public var qa: ArrayList<(String, String)>
    public var paramsDoc: ArrayList<(String, String)>
    public var pitfalls: ArrayList<String>
    public var summary: String
    public var track: String            // 课内必做 / 课后选做
    public var core: Int64              // 课内要做的步数（前 core 步），其余为课后拓展
    public var pretest: ArrayList<PreQ> // 课前自测（3 题，单选）
    public var judges: ArrayList<JudgeDef> // 检查点判据（M1-4），可为空
    public init(exp: String, title: String, goal: String, prereq: String,
                formula: String, level: String, minutes: Int64, summary: String) {
        this.exp = exp
        this.title = title
        this.goal = goal
        this.prereq = prereq
        this.formula = formula
        this.level = level
        this.minutes = minutes
        this.summary = summary
        this.steps = ArrayList<GuideStep>()
        this.qa = ArrayList<(String, String)>()
        this.paramsDoc = ArrayList<(String, String)>()
        this.pitfalls = ArrayList<String>()
        this.track = "课后选做"
        this.core = 0
        this.pretest = ArrayList<PreQ>()
        this.judges = ArrayList<JudgeDef>()
    }
}

// 课前自测题：单选，答案存选项下标，答错给一句解析
public struct PreQ {
    public var q: String
    public var opts: ArrayList<String>
    public var ans: Int64
    public var why: String
    public init(q: String, opts: ArrayList<String>, ans: Int64, why: String) {
        this.q = q
        this.opts = opts
        this.ans = ans
        this.why = why
    }
}

// 标记课内/课后与课内步数（Guide 是值类型，需回赋值：g = gPlan(g, …)）
public func gPlan(g: Guide, track: String, core: Int64): Guide {
    var out = g
    out.track = track
    out.core = core
    return out
}

public func gPre(g: Guide, q: String, opts: Array<String>, ans: Int64, why: String): Unit {
    let list = ArrayList<String>()
    for (o in opts) { list.add(o) }
    g.pretest.add(PreQ(q, list, ans, why))
}

public func gStep(g: Guide, title: String, text: String, preset: String, expect: String): Unit {
    g.steps.add(GuideStep(title, text, preset, expect))
}

public func gQA(g: Guide, q: String, a: String): Unit {
    g.qa.add((q, a))
}

public func gParam(g: Guide, k: String, d: String): Unit {
    g.paramsDoc.add((k, d))
}

public func gPit(g: Guide, s: String): Unit {
    g.pitfalls.add(s)
}

// 检查点判据：区间判据（M1-4）。metric 必须与内核 metrics 里的指标名完全一致。
public func gJudge(g: Guide, step: Int64, metric: String, lo: Float64, hi: Float64): Unit {
    g.judges.add(JudgeDef(step, metric, lo, hi, true, true))
}

// 单边判据：只要求不小于 lo（例如「虚轴在 ROC 内 = 1」）
public func gJudgeAtLeast(g: Guide, step: Int64, metric: String, lo: Float64): Unit {
    g.judges.add(JudgeDef(step, metric, lo, 0.0, true, false))
}

// 单边判据：只要求不大于 hi（例如「交换律误差 ≈ 0」）
public func gJudgeAtMost(g: Guide, step: Int64, metric: String, hi: Float64): Unit {
    g.judges.add(JudgeDef(step, metric, 0.0, hi, false, true))
}

public func judgeOfGuide(g: Guide, step: Int64): ?JudgeDef {
    for (j in g.judges) {
        if (j.step == step) { return Some(j) }
    }
    return None
}

// ---------- 实验一 ----------
public func guideSignal(): Guide {
    var g = Guide("signal", "典型信号与基本运算",
        "认识课程中的典型信号，掌握尺度、时移、反转、微积分、叠加与相乘六种基本运算对波形的影响，并能用峰值、RMS、能量三个指标定量描述信号。",
        "连续/离散时间信号的概念；正弦函数与周期、频率的关系；基本的函数图像变换。对应教材第 1 章「信号与系统分析导论」。",
        "峰值 max|x(t)|；RMS = sqrt( (1/T)·∫x²(t)dt )；能量 E = ∫x²(t)dt；尺度变换 x(at+b)",
        "入门", 15,
        "能够说出正弦与方波在 RMS 上的差异，解释 a>1 压缩、a<0 反转的原因，并指出微分运算会放大高频与跳变。")
    gStep(g, "第 1 步 · 从正弦波开始",
        "保持默认参数：2 Hz 正弦、幅度 1、观测 2 秒、512 点。先看主图中灰色原信号，再对照右侧量化指标。",
        "kind=sine&op=gen&freq=2&amp=1&dur=2&n=512",
        "2 秒内正好 4 个完整周期；信号峰值 = 1.0，RMS ≈ 0.7071（即 A/√2），这是正弦波的典型特征。")
    gStep(g, "第 2 步 · 换成方波，比较 RMS",
        "把信号类型改为方波，其余不变。注意峰值不变而 RMS 明显变化。",
        "kind=square&op=gen&freq=2&amp=1&dur=2&n=512",
        "方波幅度恒为 ±1，故 RMS = 1.0 而非 0.7071；能量指标也随之增大。方波含丰富谐波，是实验四的素材。")
    gStep(g, "第 3 步 · 尺度变换 x(at)",
        "选择「尺度变换」，令 a = 2，观察波形在时间轴上的压缩；再把 a 调到 0.5 观察展宽。",
        "kind=sine&op=scale&a=2&freq=2&dur=2&n=512",
        "a=2 时 2 秒内出现 8 个周期（频率加倍、周期减半）；a=0.5 时只出现 2 个周期。频率随 a 成比例变化。")
    gStep(g, "第 4 步 · 时移与时间反转",
        "先选「时移」并令 t0 = 0.25，再选「时间反转」。对比蓝色曲线相对灰色原信号的位置。",
        "kind=sine&op=shift&shift=0.25&freq=2&dur=2&n=512",
        "t0>0 时波形整体右移 0.25 s（延时）；反转后波形关于时间轴镜像，即 x(-t)。")
    gStep(g, "第 5 步 · 微分与积分",
        "把信号换成三角波，分别选「数值微分」和「数值积分」。注意这两条曲线做过幅度归一化。",
        "kind=triangle&op=diff&freq=2&dur=2&n=512",
        "三角波微分近似方波，积分近似平滑的抛物线状曲线；微分会突出波形的折点与跳变，属于高通性质。")
    gStep(g, "第 6 步 · 叠加与相乘",
        "选「叠加第二正弦」，加入 7 Hz 分量；再选「与调制信号相乘」，观察包络的产生。",
        "kind=sine&op=add&f2=7&mix=0.5&freq=2&dur=2&n=512",
        "叠加出现拍频样的起伏；相乘产生幅度随低频变化的波形，这正是实验七 AM 调制的时域原型。")
    gQA(g, "为什么幅度同为 1 的正弦与方波，RMS 相差 √2 倍？",
        "RMS 是平方平均再开方。正弦的 x² 在 0 与 A² 之间变化，平均为 A²/2；方波的 x² 恒为 A²，故 RMS 分别为 A/√2 与 A。")
    gQA(g, "x(at+b) 中 a 与 b 分别起什么作用？先后顺序如何？",
        "a 控制尺度（|a|>1 压缩，|a|<1 展宽，a<0 附加反转），b 控制平移。严格做法是先平移再尺度：x(a(t+b/a))，等价于相位项 ab 的偏移。")
    gQA(g, "对含噪声或跳变的信号做微分，会出现什么问题？",
        "微分在频域相当于乘 jω，会按频率线性放大高频分量，因此噪声与跳变处会出现尖峰；工程上需先平滑或改用有限差分。")
    gParam(g, "kind", "信号类型：正弦、方波、三角、锯齿、矩形脉冲、sinc、指数衰减、chirp、噪声、阶跃、冲激等。")
    gParam(g, "op", "信号运算：仅显示 / 尺度 / 时移 / 反转 / 微分 / 积分 / 叠加 / 相乘。")
    gParam(g, "freq", "基波频率 f (Hz)，决定单位时间内的周期数。")
    gParam(g, "amp", "幅度 A，等比例缩放所有采样值，峰值与 RMS 同比例变化。")
    gParam(g, "duty", "方波占空比或调制度，改变高低电平的时间比例。")
    gParam(g, "a", "尺度因子，仅在尺度变换时生效。")
    gParam(g, "shift", "时移量 t0 (s)，仅在时移运算时生效。")
    gParam(g, "f2 / mix", "第二分量频率与幅度，用于叠加或相乘运算。")
    gParam(g, "dur / n", "观测时长与采样点数，二者共同决定采样间隔 dt = dur/n。")
    gPit(g, "时移 x(t-t0) 中 t0>0 是右移（延时），常被误记成左移。")
    gPit(g, "微分与积分结果做了归一化处理，只能比较形状，不能直接比较绝对幅值。")
    gPit(g, "n 过小时方波与脉冲的跳变会被采样点抹平，看到的是采样效应而非真实波形。")
    g = gPlan(g, "课内必做", 4)
    gPre(g, "正弦 x(t)=sin(2π·2t) 在 2 秒内包含几个完整周期？",
         ["2 个", "4 个", "8 个"], 1,
         "周期 T=1/f=0.5 s，2 秒正好 4 个周期。")
    gPre(g, "幅度为 1 的正弦波，其均方根 RMS 约为多少？",
         ["0.5", "0.707", "1.0"], 1,
         "正弦的 RMS = A/√2 ≈ 0.707A；方波才是 A。")
    gPre(g, "尺度变换 x(2t) 会让波形在时间轴上怎样变化？",
         ["展宽一倍", "压缩一半", "完全不变"], 1,
         "时间轴压缩 2 倍：原来 1 s 的变化被压进 0.5 s，对应频率升高一倍。")
    // M1-4 检查点：正弦波的 RMS 必须落在 A/√2 附近（A 可被种子微调 ±3%）
    gJudge(g, 1, "均方根 RMS", 0.62, 0.80)
    gJudge(g, 2, "均方根 RMS", 0.90, 1.08)
    return g
}

// ---------- 实验二 ----------
public func guideConvolution(): Guide {
    var g = Guide("convolution", "卷积与 LTI 系统响应",
        "理解「翻转—平移—相乘—求和」四个动作，掌握线性卷积、连续卷积与圆周卷积的区别，并验证卷积交换律与 LTI 系统的零状态响应。",
        "单位冲激信号与筛选性质；LTI 系统的线性与时不变性；离散序列的求和。对应教材第 2 章「LTI 系统时域分析」。",
        "y[n] = Σ x[k]·h[n-k]；连续形式 y(t) = ∫x(τ)h(t-τ)dτ；长度 L = nx + nh - 1",
        "基础", 20,
        "能用指标验证 L = nx+nh-1 与交换律误差为 0，并说明圆周卷积与线性卷积等价所需的长度条件。")
    gStep(g, "第 1 步 · 认识三个波形",
        "默认参数：矩形脉冲输入、指数衰减冲激响应、线性卷积。主图画 x[n] 与 h[n]，副图画输出 y[n]。",
        "xk=pulse&hk=expdecay&mode=linear&nx=64&nh=48&decay=20&fs=100",
        "输出先上升后按指数拖尾衰减；指标「卷积输出长度」= 111，与「nx+nh-1」= 64+48-1 完全一致。")
    gStep(g, "第 2 步 · 验证交换律",
        "保持线性卷积模式，交换 x 与 h 的类型（例如把输入换成指数衰减、h 换成脉冲）。",
        "xk=expdecay&hk=pulse&mode=linear&nx=64&nh=48&decay=20&fs=100",
        "输出波形形状不变；指标「交换律误差」始终为 0，因为仓颉内核同时计算 conv(x,h) 与 conv(h,x) 作对照。")
    gStep(g, "第 3 步 · 连续卷积的尺度",
        "把卷积模式切换为「连续卷积(乘 dt)」，其余不变。",
        "xk=pulse&hk=expdecay&mode=continuous&nx=64&nh=48&decay=20&fs=100",
        "波形形状一致，但输出峰值缩小到约 1/100（dt = 1/fs = 0.01），体现离散卷积和是连续卷积积分的数值近似。")
    gStep(g, "第 4 步 · 圆周卷积的差异",
        "切换为「圆周卷积」，观察副图输出与长度指标的变化。",
        "xk=pulse&hk=expdecay&mode=circular&nx=64&nh=48&decay=20&fs=100",
        "输出长度变为 max(nx,nh) = 64，尾部发生混叠（时域缠绕），与线性卷积的长拖尾明显不同。")
    gStep(g, "第 5 步 · 改变系统记忆长度",
        "回到线性卷积，把 h 衰减系数从 20 调到 5（衰减慢、记忆长），再调到 60（衰减快、记忆短）。",
        "xk=pulse&hk=expdecay&mode=linear&nx=64&nh=48&decay=5&fs=100",
        "decay 越小，h 拖尾越长，输出越平滑且展宽；decay 越大，输出越接近输入形状，系统「记忆」变短。")
    gQA(g, "线性卷积长度为什么是 nx+nh-1？",
        "输出序列的非零支撑区间是两个序列支撑区间之和，索引从 0 到 (nx-1)+(nh-1)，共 nx+nh-1 个点。")
    gQA(g, "圆周卷积何时与线性卷积完全一致？",
        "当圆周卷积长度 N ≥ nx+nh-1 时，时域缠绕不会把非零部分叠到一起；否则尾部会折回到开头造成混叠。这正是用 FFT 做快速卷积必须补零的原因。")
    gQA(g, "若把 h[n] 换成单位冲激 δ[n]，输出会怎样？",
        "y[n] = x[n]（可能有整体延时/幅度缩放），体现 δ 的筛选性质；这说明冲激响应完整刻画了 LTI 系统。")
    gParam(g, "xk / hk", "输入信号与冲激响应的波形类型，二者在交换律验证中可互换。")
    gParam(g, "mode", "linear 离散卷积和；continuous 乘 dt 的连续卷积近似；circular 圆周卷积。")
    gParam(g, "nx / nh", "输入与冲激响应的采样点数，决定线性卷积输出长度。")
    gParam(g, "decay", "指数衰减冲激响应的衰减系数，越大衰减越快、系统记忆越短。")
    gParam(g, "fs", "采样率，dt = 1/fs；只影响连续卷积的尺度与时间轴刻度。")
    gPit(g, "连续卷积模式乘了 dt，幅值与线性卷积差一个采样间隔，不是内核算错。")
    gPit(g, "圆周卷积不是线性卷积的近似，而是 DFT 频域相乘对应的时域运算，需补零才等价。")
    gPit(g, "「交换律误差」指标只在 linear 模式下计算，其他模式下显示为 0 属正常。")
    g = gPlan(g, "课内必做", 3)
    gPre(g, "线性卷积 y[n]=x[n]*h[n] 的长度是多少？",
         ["nx + nh − 1", "max(nx, nh)", "nx × nh"], 0,
         "两个有限长序列线性卷积的长度是各自长度之和减一。")
    gPre(g, "卷积运算的四个动作依次是？",
         ["翻转 · 平移 · 相乘 · 求和", "相加 · 平移 · 采样 · 量化", "微分 · 积分 · 相加 · 相乘"], 0,
         "卷积就是「翻转一个序列，平移它，逐点相乘再累加」。")
    gPre(g, "圆周卷积与线性卷积在什么条件下结果一致？",
         ["任何长度都一致", "补零到 N ≥ nx+nh−1 后一致", "只在频域一致，时域永远不同"], 1,
         "点数足够（≥ nx+nh−1）时圆周卷积才不会发生时域回卷，与线性卷积相同。")
    // M1-4 检查点：线性卷积长度必须等于 nx+nh-1，交换律误差必须为 0
    gJudge(g, 1, "卷积输出长度", 110.5, 111.5)
    gJudgeAtMost(g, 2, "交换律误差 conv(x,h)-conv(h,x)", 0.000001)
    return g
}

// ---------- 实验三 ----------
public func guideFourier(): Guide {
    var g = Guide("fourier", "FFT 频谱分析与窗函数",
        "掌握 DFT/FFT 的频率栅格与分辨率含义，观察频谱泄漏、窗函数对旁瓣的抑制、相位谱与 Parseval 能量守恒，理解仓颉实现的迭代基 2 Cooley-Tukey FFT。",
        "欧拉公式与复数；周期信号的频谱概念；实验一的正弦信号。对应教材第 3、4 章「傅里叶变换与离散傅里叶变换」。",
        "X[k] = Σ x[n]·e^(-j2πkn/N)；Δf = fs/N；Parseval：Σ|x[n]|² = (1/N)·Σ|X[k]|²",
        "核心", 25,
        "能解释 Δf = fs/N 与观测时长 T = N/fs 的关系，说明补零不等于提高物理分辨率，并用 Parseval 指标验证 FFT 实现的正确性。")
    gStep(g, "第 1 步 · 得到一根干净的谱线",
        "默认参数：5 Hz 正弦、fs=64、N=512、矩形窗。观察副图幅度谱与右侧指标。",
        "kind=sine&sub=spectrum&f=5&f2=13&mix=0&noise=0&win=rect&fs=64&n=512",
        "主频估计 = 5.0 Hz，谱峰幅度 = 1.0（幅度谱按 2/N 归一化，直流不乘 2），频率分辨率 = 64/512 = 0.125 Hz。")
    gStep(g, "第 2 步 · 改变 N 看分辨率",
        "把 FFT 点数依次改为 256、1024、2048，记录「频率分辨率」指标。",
        "kind=sine&sub=spectrum&f=5&mix=0&noise=0&win=rect&fs=64&n=2048",
        "分辨率依次为 0.25、0.0625、0.03125 Hz，即 fs/N；谱线位置不变，只是频率栅格变细。")
    gStep(g, "第 3 步 · 多分量与噪声",
        "加入 13 Hz 第二分量（mix=0.6）并加 0.2 强度噪声。",
        "kind=sine&sub=spectrum&f=5&f2=13&mix=0.6&noise=0.2&win=rect&fs=64&n=512",
        "出现 5 Hz 与 13 Hz 两根谱线，幅度比约 1:0.6；噪声在整个频段抬起一层噪声底，主频仍能被正确估计。")
    gStep(g, "第 4 步 · 相位谱",
        "把「显示内容」改为幅度谱 + 相位谱。",
        "kind=sine&sub=phase&f=5&mix=0&noise=0&win=rect&fs=64&n=512",
        "幅度谱给出各频率分量强度，相位谱给出各分量的初始相位；峰值处相位对应正弦的相位偏移。")
    gStep(g, "第 5 步 · 制造并抑制频谱泄漏",
        "设置 fs=256、n=256、f=5.5、显示内容选「窗函数对比」：此时 Δf=1 Hz，5.5 Hz 落在两根谱线之间。先看矩形窗，再把窗改为 Hann。",
        "kind=sine&sub=window&f=5.5&mix=0&noise=0&win=rect&fs=256&n=256",
        "矩形窗下能量扩散到邻近谱线（旁瓣高）；Hann 窗下旁瓣被明显压低，但主瓣变宽、谱峰幅度下降，这是抑制泄漏付出的代价。")
    gStep(g, "第 6 步 · 用 Parseval 校验内核",
        "任意改变参数，观察「Parseval 能量差」指标是否始终接近 0。",
        "kind=square&sub=spectrum&f=5&mix=0&noise=0&win=hann&fs=64&n=512",
        "该指标恒在 1e-10 量级以内，说明仓颉 FFT 的位反转与原位蝶形运算满足时频能量守恒。")
    gQA(g, "为什么幅度谱的谱峰恰好等于正弦幅度 A？",
        "单边幅度谱对 k>0 的谱线乘 2/N 归一化，把正负频率两半的能量合并，因此单根谱线幅度正好还原为 A。直流分量不乘 2。")
    gQA(g, "增大 FFT 点数 N 是否提高了真实的频率分辨能力？",
        "若 N 增大来自补零，只是把频率栅格 Δf 变细（插值效果），真实分辨率由观测时长 T = N_real/fs 决定，约 1/T；只有延长实际采样时间才能分开两个相近频率。")
    gQA(g, "加窗为什么能压低旁瓣，代价是什么？",
        "窗函数在时域把截断处的突变平滑掉，等价于频域用窗谱做卷积，旁瓣降低；代价是主瓣展宽（分辨率下降）以及相干增益带来的谱峰幅度下降，精确幅度需做增益校正。")
    gParam(g, "kind", "被分析信号类型；换成方波可看到奇次谐波的梳状谱。")
    gParam(g, "sub", "显示内容：幅度谱 / 幅度谱+相位谱 / 窗函数对比。")
    gParam(g, "f / f2 / mix", "主频、第二分量频率与幅度，用于构造多分量信号。")
    gParam(g, "noise", "白噪声强度，用于观察噪声底与抗噪性。")
    gParam(g, "win", "窗函数：矩形、Hann、Hamming、Blackman、Bartlett。")
    gParam(g, "fs", "采样率，决定不混叠的最高分析频率 fs/2。")
    gParam(g, "n", "采样/FFT 点数；非 2 的幂时内核自动补零到 nextPow2。")
    gPit(g, "把补零当成提高物理分辨率是最常见的误解；它只让谱图看起来更细。")
    gPit(g, "加窗后谱峰幅度会下降，这是相干增益造成的，不是信号幅度变小。")
    gPit(g, "单边谱只显示 0..fs/2 且幅度乘 2；实验七的双边谱不乘 2，两者数值不可直接比较。")
    g = gPlan(g, "课内必做", 4)
    gPre(g, "采样率 fs=64 Hz、点数 N=512 时，频率分辨率 Δf 是多少？",
         ["0.125 Hz", "0.5 Hz", "1 Hz"], 0,
         "Δf = fs/N = 64/512 = 0.125 Hz。")
    gPre(g, "与 Hann 窗相比，矩形窗的主瓣和旁瓣有什么特点？",
         ["主瓣窄、旁瓣高", "主瓣宽、旁瓣低", "两者完全相同"], 0,
         "矩形窗主瓣最窄（分辨率最好）但旁瓣最高（泄漏最严重），Hann/Blackman 正好相反。")
    gPre(g, "5.5 Hz 的谱线落在两根谱线之间（Δf=1 Hz），频谱上会看到什么？",
         ["能量泄漏到邻近谱线", "幅度精确减半", "相位翻转 180°"], 0,
         "频率不在谱线中心时能量向邻近谱线扩散，这就是频谱泄漏，需要加窗抑制。")
    // M1-4 检查点：主谱峰必须落在 5 Hz 附近；Parseval 能量差必须为 0 量级
    gJudge(g, 1, "主频估计 (Hz)", 4.5, 5.5)
    gJudgeAtMost(g, 6, "Parseval 能量差", 0.000001)
    return g
}

// ---------- 实验四 ----------
public func guideGibbs(): Guide {
    var g = Guide("gibbs", "傅里叶级数与吉布斯现象",
        "理解周期信号的谐波分解，比较方波与三角波的谐波衰减速度，并验证有限项截断在跳变处产生约 9% 的固定超调（吉布斯现象）。",
        "三角函数正交性；傅里叶级数系数；收敛与均方误差。对应教材第 3 章「周期信号的傅里叶级数」。",
        "C_k = (1/T)∫x(t)e^(-jkω₀t)dt；方波奇次谐波幅度 4/(kπ)；三角波按 1/k² 衰减",
        "进阶", 20,
        "能说明增加谐波数 K 只会让振荡变窄、不会让超调消失，并用「最大超调量」与「平均误差」两个指标区分局部与整体收敛。")
    gStep(g, "第 1 步 · 只保留基波",
        "令 K=1，波形选方波。",
        "wave=square&K=1&duty=0.5",
        "红色合成曲线就是一条正弦（方波基波），与灰色理想方波相差很大；谐波幅度谱上只有 k=1 一根杆。")
    gStep(g, "第 2 步 · 增加谐波项数",
        "把 K 逐步加到 7，观察波形逼近过程与谐波幅度谱。",
        "wave=square&K=7&duty=0.5",
        "合成波形明显接近方波，跳变附近出现振荡；幅度谱显示只有奇次谐波，且按 1/k 衰减；最大超调量约 0.18。")
    gStep(g, "第 3 步 · 验证超调不消失",
        "把 K 加到 40，重点看跳变附近的振荡宽度与「最大超调量」指标。",
        "wave=square&K=40&duty=0.5",
        "振荡被压缩到跳变附近极窄区域，但最大超调量仍约 0.18（约跳变幅度的 9%）；把「显示周期数」拉到 5，能看到每一个跳变处的超调几乎一模一样；同时「平均误差」继续下降，说明是均方收敛而非一致收敛。")
    gStep(g, "第 4 步 · 换成三角波",
        "波形改为三角波，K 保持 40，比较谐波幅度谱的衰减速度。",
        "wave=triangle&K=40&duty=0.5",
        "三角波谐波按 1/k² 快速衰减，高次谐波幅度远小于方波，因此截断误差与跳变超调都小得多（三角波本身连续）。")
    gStep(g, "第 5 步 · 改变占空比",
        "回到方波，把占空比改为 0.25，观察谐波结构变化。",
        "wave=square&K=20&duty=0.25",
        "对称性被破坏：偶次谐波不再为零，并出现直流分量 D = A(2·duty − 1) = −0.500。悬停读数底部给出这个理论值，上方各曲线的「均值」读出来同样是 −0.500（差在边沿量化，约 ±0.002）；谐波幅度谱上 k=2、4… 的杆不再为零，包络形状随之改变。")
    gQA(g, "吉布斯超调随 K 增大为什么会收敛到一个固定值？",
        "截断相当于用 Dirichlet 核与信号卷积，跳变处积分的极限给出约 0.08949 倍跳变幅度的固定过冲；K 增大只压缩核的主瓣宽度，不改变其积分峰值。")
    gQA(g, "方波与三角波的谐波衰减速度为何不同？",
        "方波有跳变（不连续），系数按 1/k 衰减；三角波连续但一阶导不连续，系数按 1/k² 衰减。信号越光滑，高次谐波衰减越快。")
    gQA(g, "「最大超调量」不下降，能说合成没有变好吗？",
        "不能。局部超调不消失，但超调区域宽度随 K 缩小，整体「与理想波形平均误差」持续下降，这正是不连续点处一致收敛与均方收敛的区别。")
    gParam(g, "wave", "周期波形：方波 / 三角波 / 锯齿波，决定谐波衰减速度。")
    gParam(g, "K", "参与合成的谐波项数，1..60；用于观察截断效应与吉布斯现象。")
    gParam(g, "duty", "方波占空比，改变波形对称性与偶次谐波含量。")
    gParam(g, "periods", "显示周期数，1..10；只改变时间轴铺开的周期个数，不影响谐波系数与量化指标。")
    gPit(g, "把吉布斯超调当成数值计算误差；它是有限项截断固有的数学现象。")
    gPit(g, "只看跳变处就得出「K 越大越差」的结论；应同时看平均误差指标。")
    gPit(g, "谐波幅度谱是离散杆状图，不要把它与连续信号的频谱密度混为一谈。")
    gPit(g, "把「均值」和「直流分量 D」当成两回事：对称信号（占空比 0.5 的方波、三角波）两者都是 0；占空比偏离 0.5 时，均值就是直流分量的采样值，两者只差边沿量化。")
    g = gPlan(g, "课内必做", 5)
    gPre(g, "占空比 0.5 的方波，其傅里叶级数中缺少哪类谐波？",
         ["偶次谐波", "奇次谐波", "基波"], 0,
         "占空比 0.5 的方波是半波对称的（x(t+T/2) = −x(t)），偶次谐波与直流分量都为零。")
    gPre(g, "幅度 A=1、占空比 0.25 的方波，其直流分量 D 是多少？",
         ["−0.5", "0", "+0.5"], 0,
         "D = A(2·duty − 1) = 1×(2×0.25 − 1) = −0.5：低电平占比大，波形整体偏负。")
    gPre(g, "把谐波项数 K 从 7 增加到 40，跳变处的最大超调量会怎样？",
         ["趋近于 0", "稳定在约跳变幅度的 9%", "随 K 线性增大"], 1,
         "吉布斯超调是截断固有的：K 增大只让振荡区域变窄，峰值固定约 0.08949 倍跳变幅度。")
    // M1-4 检查点：吉布斯超调必须停在约 9%（0.18），K 被种子挪 1 档仍应落区间内
    gJudge(g, 2, "最大超调量", 0.14, 0.24)
    gJudge(g, 3, "最大超调量", 0.14, 0.24)
    return g
}

// ---------- 实验五 ----------
public func guideFilter(): Guide {
    var g = Guide("filter", "滤波器与频率响应",
        "掌握窗函数法 FIR 设计与 IIR 差分方程，理解 H(z) 在单位圆上求值得到频率响应，并观察通带、过渡带、阻带与输出相位滞后。",
        "Z 变换与差分方程；冲激响应与频率响应的关系；实验二卷积、实验三频谱。对应教材第 5、6 章「离散时间系统与滤波器设计」。",
        "H(e^{jω}) = B(e^{jω})/A(e^{jω})；Y(e^{jω}) = H(e^{jω})·X(e^{jω})；y[n] = Σb_k x[n-k] - Σa_k y[n-k]",
        "进阶", 25,
        "能通过 |H(f)| 解释输入频率穿越截止频率时输出幅度的变化，并说出 FIR 线性相位与 IIR 低阶数之间的权衡。")
    gStep(g, "第 1 步 · 通带内几乎不衰减",
        "默认 FIR 低通：fc=8 Hz，输入 f=5 Hz，41 抽头 Hamming 窗。",
        "ftype=firlow&taps=41&fc=8&f=5&win=hamming&alpha=0.8&r=0.9&fs=64&n=512",
        "主图 |H(f)| 在 0..8 Hz 接近 1；副图中输出 y(t) 与输入 x(t) 幅度接近，仅有少量延时与纹波。")
    gStep(g, "第 2 步 · 把输入推到阻带",
        "把输入频率 f 提高到 20 Hz（远高于 fc=8）。",
        "ftype=firlow&taps=41&fc=8&f=20&win=hamming&alpha=0.8&r=0.9&fs=64&n=512",
        "|H(20)| 接近 0，输出 RMS 显著下降，副图输出几乎被压平；这就是频域相乘 Y=H·X 的直接体现。")
    gStep(g, "第 3 步 · 检查截止处增益",
        "把 f 调到 8 Hz 附近，读取「截止频率处增益」指标。",
        "ftype=firlow&taps=41&fc=8&f=8&win=hamming&alpha=0.8&r=0.9&fs=64&n=512",
        "截止处增益约 0.45~0.5（窗函数法设计的 -6 dB 点），并非理想的陡峭 1→0 跳变，说明存在过渡带。")
    gStep(g, "第 4 步 · 抽头数与窗函数",
        "把 taps 提高到 101，再把窗换成 Blackman，观察过渡带与阻带旁瓣。",
        "ftype=firlow&taps=101&fc=8&f=20&win=blackman&alpha=0.8&r=0.9&fs=64&n=512",
        "抽头数增加使过渡带变窄；Blackman 窗压低阻带旁瓣，但过渡带略宽，体现「旁瓣抑制」与「分辨率」的取舍。")
    gStep(g, "第 5 步 · 换到 IIR 与谐振器",
        "先选一阶 RC 低通（α=0.8），再选二阶谐振器（r=0.95）。",
        "ftype=resonator&taps=41&fc=8&f=8&win=hamming&alpha=0.8&r=0.95&fs=64&n=512",
        "IIR 用很少的系数实现陡峭滚降但相位非线性；谐振器在 fc 附近出现尖锐增益峰，r 越接近 1 选择性越强、拖尾越长。")
    gStep(g, "第 6 步 · 高通对照",
        "切换为 FIR 高通，把 f 设回 5 Hz 再调到 20 Hz。",
        "ftype=firhigh&taps=41&fc=8&f=20&win=hamming&alpha=0.8&r=0.9&fs=64&n=512",
        "与低通相反：5 Hz 被抑制、20 Hz 通过，验证频谱成型的可设计性。")
    gQA(g, "FIR 与 IIR 各有什么取舍？",
        "FIR 可做到严格线性相位且始终稳定（无反馈），但需要较多抽头；IIR 用反馈以低阶数获得陡峭滚降，代价是相位非线性，且极点必须落在单位圆内才稳定。")
    gQA(g, "为什么截止频率处增益不是 1 也不是 0？",
        "窗函数法是对理想 sinc 冲激响应的截断与加窗，频域相当于与窗谱卷积，因此形成过渡带；在标称截止点通常落在 -6 dB 附近，而非理想 -3 dB 或陡峭边界。")
    gQA(g, "谐振器极点半径 r → 1 会发生什么？",
        "极点在单位圆附近，频率选择性极强、增益峰很尖，但冲激响应衰减极慢（拖尾长）；r ≥ 1 时系统不再稳定。")
    gParam(g, "ftype", "滤波器类型：FIR 低通/高通、一阶 RC 低通/高通 IIR、二阶谐振器。")
    gParam(g, "taps", "FIR 抽头数（系数个数），越大过渡带越窄、计算量越大。")
    gParam(g, "fc", "截止/谐振频率，需小于 fs/2 才有意义。")
    gParam(g, "f", "输入单频信号频率，用于测量该频点的增益与相位滞后。")
    gParam(g, "win", "FIR 设计窗函数，控制阻带旁瓣与过渡带宽度的取舍。")
    gParam(g, "alpha", "一阶 IIR 平滑系数，越大越平滑、截止越低。")
    gParam(g, "r", "谐振器极点半径，越接近 1 选择性越强。")
    gParam(g, "fs / n", "采样率与仿真点数，决定频率轴范围与时间轴长度。")
    gPit(g, "FIR 加窗会同时压低旁瓣并展宽过渡带，不能只追求旁瓣指标。")
    gPit(g, "fc 必须小于 fs/2；超过奈奎斯特频率后频响曲线会失去物理意义。")
    gPit(g, "输出相对输入的相位滞后来自滤波器的群延时，不是绘图或计算错位。")
    g = gPlan(g, "课后选做", 6)
    gPre(g, "窗函数法设计 FIR 时，增大抽头数 taps 会带来什么变化？",
         ["过渡带变窄、阻带衰减更陡", "阻带变得更差", "频率响应完全不变"], 0,
         "taps 越大等效窗越长，过渡带越窄；但阻带衰减主要由窗型决定，不随 taps 改善。")
    gPre(g, "FIR 低通的截止频率 fc 处，|H(f)| 大约是多少？",
         ["0 dB（不衰减）", "−6 dB（约 0.5）", "−40 dB"], 1,
         "理想低通在 fc 处幅度为 0.5，即约 −6 dB；加窗后会在这个值附近过渡。")
    gPre(g, "二阶谐振器的极点半径 r 越接近 1，频率响应会怎样？",
         ["谐振峰更尖、衰减更慢", "曲线更平坦", "立即发散不稳定"], 0,
         "r→1 时极点贴近单位圆，谐振峰变高变尖；r>1 才发散，r=1 处于临界。")
    // M1-4 检查点：截止频率处增益应接近 -6 dB 点（约 0.5）
    gJudge(g, 3, "截止频率处增益", 0.30, 0.70)
    return g
}

// ---------- 实验六 ----------
public func guideSampling(): Guide {
    var g = Guide("sampling", "采样定理与信号重建",
        "验证奈奎斯特准则，观察欠采样引起的混叠与频谱周期延拓，比较 sinc 理想内插与线性插值，并量化位数对信噪比的影响。",
        "冲激串采样与频谱周期延拓；低通重建；均匀量化。对应教材第 7 章「采样定理」与实验三频谱。",
        "fs > 2f_max；alias = |f - round(f/fs)·fs|；重建 x(t) = Σx[n]·sinc((t-nTs)/Ts)；SNR ≈ 6.02B + 1.76 dB",
        "核心", 25,
        "能用混叠频率公式预测欠采样后看到的表观频率，解释 6 dB/bit 规则，并说明 sinc 截断半宽 L 对重建误差的影响。")
    gStep(g, "第 1 步 · 满足奈奎斯特",
        "默认参数：f=5 Hz、fs=24 Hz（fs > 2f = 10）、sinc 重建、4 bit 量化、L=12。",
        "f=5&fs=24&n=48&recon=sinc&L=12&bits=4",
        "「是否满足奈奎斯特」= 1，奈奎斯特频率 = 12 Hz；蓝色重建曲线与灰色原始曲线基本重合，重建平均绝对误差很小。")
    gStep(g, "第 2 步 · 制造混叠",
        "把 f 提高到 15 Hz，保持 fs=24 Hz（此时 fs < 2f）。",
        "f=15&fs=24&n=48&recon=sinc&L=12&bits=4",
        "「是否满足奈奎斯特」= 0，「混叠表观频率」= 9 Hz（即 |15-24|）；重建出来的不是 15 Hz，而是一条 9 Hz 的低频正弦。")
    gStep(g, "第 3 步 · 看频谱周期延拓",
        "把 fs 调低到 16 Hz、f 设为 10 Hz，观察副图采样后频谱。",
        "f=10&fs=16&n=48&recon=sinc&L=12&bits=4",
        "副图出现以 fs 为周期重复的谱线；当 f > fs/2 时相邻周期的谱线互相重叠，这就是混叠在频域的成因。")
    gStep(g, "第 4 步 · 换成线性插值",
        "回到 f=5、fs=24，把重建方式改为线性插值。",
        "f=5&fs=24&n=48&recon=linear&L=12&bits=4",
        "重建曲线变成折线，在峰值处明显削顶，「重建平均绝对误差」大幅上升；线性插值相当于低质量低通。")
    gStep(g, "第 5 步 · 量化位数与 SNR",
        "保持重建方式不变，把 bits 从 1 逐步加到 10，记录「量化信噪比」。",
        "f=5&fs=24&n=48&recon=sinc&L=12&bits=8",
        "SNR 随位数近似线性提升，每增加 1 bit 约 +6 dB；8 bit 时约 50 dB，符合 6.02B+1.76 dB 规则。")
    gStep(g, "第 6 步 · sinc 截断半宽",
        "把 L 从 12 降到 4，再升到 32，比较重建误差。",
        "f=5&fs=24&n=48&recon=sinc&L=4&bits=4",
        "L 太小相当于截断理想内插核，误差增大并在边界出现波动；L 增大后误差收敛，但计算量上升。")
    gQA(g, "fs 恰好等于 2f_max 时能否无失真恢复？",
        "理论临界，实际不可靠：相位与带宽若含 fs/2 分量，正弦可能采在过零点而全部丢失；工程上需留保护带并配合抗混叠滤波器，故表述通常用 fs > 2f_max。")
    gQA(g, "如何从 f 与 fs 直接算出混叠后看到的频率？",
        "先按 fs 做周期折叠：alias = |f - round(f/fs)·fs|，再限制到 0..fs/2 内。例如 f=15、fs=24 得 9 Hz；f=17、fs=24 得 7 Hz。")
    gQA(g, "为什么每增加 1 bit，量化 SNR 约提升 6 dB？",
        "量化级数翻倍使量化步长减半，噪声功率降为 1/4，即 -6.02 dB 噪声；对满幅正弦得到 SNR ≈ 6.02B + 1.76 dB。")
    gParam(g, "f", "原始连续信号频率，与 fs 共同决定是否混叠。")
    gParam(g, "fs", "采样率，奈奎斯特频率为 fs/2。")
    gParam(g, "n", "采样点数，决定观测时长 n/fs 与频谱延拓图的可视范围。")
    gParam(g, "recon", "重建方式：理想 sinc 内插 / 线性插值。")
    gParam(g, "L", "sinc 内插核的截断半宽（用到的邻近采样点数）。")
    gParam(g, "bits", "均匀量化位数，影响量化信噪比指标。")
    gPit(g, "混叠产生的是真实的低频假信号，不能靠提高重建算法质量消除，只能靠提高 fs 或加抗混叠滤波器。")
    gPit(g, "量化位数影响的是量化噪声，与采样率是否混叠是两个独立问题。")
    gPit(g, "sinc 重建假设带限且无限长支撑；截断半宽 L 过小会引入额外误差，这不是采样定理失效。")
    g = gPlan(g, "课后选做", 6)
    gPre(g, "对 f=5 Hz 的正弦采样，采样率至少要到多少才不混叠？",
         ["5 Hz", "10 Hz", "20 Hz"], 1,
         "奈奎斯特要求 fs > 2f = 10 Hz（工程上常取 2.5–5 倍）。")
    gPre(g, "fs=24 Hz 下观测 15 Hz 信号，会看到什么频率？",
         ["15 Hz", "9 Hz", "24 Hz"], 1,
         "混叠频率 alias = |f − round(f/fs)·fs| = |15 − 24| = 9 Hz，看到的是假的 9 Hz 正弦。")
    gPre(g, "量化位数每增加 1 bit，量化信噪比大约提高多少？",
         ["3 dB", "6 dB", "12 dB"], 1,
         "SQNR ≈ 6.02·bits + 1.76 dB，每多 1 bit 约提高 6 dB。")
    // M1-4 检查点：欠采样后表观频率应为 |15-24| = 9 Hz
    gJudge(g, 2, "混叠表观频率 (Hz)", 7.5, 10.5)
    return g
}

// ---------- 实验七 ----------
public func guideModulation(): Guide {
    var g = Guide("modulation", "幅度调制与频谱搬移",
        "理解 AM 已调波的时域包络与双边带频谱，掌握调制频率、载波频率、调制度的作用，认识过调制失真与频分复用的基本原理。",
        "傅里叶变换的频移性质；余弦信号频谱；带宽概念。对应教材第 8 章「调制与频分复用」及实验三频谱。",
        "s_AM(t) = (1 + μ·m(t))·cos(2πf_c t)；频谱在 f_c 与 f_c±f_m 处；占用带宽 B = 2f_m",
        "综合", 20,
        "能从双边幅度谱读出载波与上下边带位置，解释带宽 2fm 的来历，并说明 μ>1 时包络检波为何失效。")
    gStep(g, "第 1 步 · 标准 AM 波形",
        "默认参数：fm=4 Hz、fc=40 Hz、μ=0.8、fs=256。",
        "fm=4&fc=40&mu=0.8&fs=256&n=512",
        "主图中蓝色已调波的高频振荡被绿色调制信号包络包住；副图双边谱在 ±40 Hz 有载波谱线，在 ±36、±44 Hz 有边带；占用带宽 = 8 Hz。")
    gStep(g, "第 2 步 · 关掉调制看纯载波",
        "把调制度 μ 调为 0。",
        "fm=4&fc=40&mu=0&fs=256&n=512",
        "时域变成等幅余弦，包络为常数；频谱只剩 ±fc 两根载波谱线，边带消失。")
    gStep(g, "第 3 步 · 过调制",
        "把 μ 提高到 1.3（>1）。",
        "fm=4&fc=40&mu=1.3&fs=256&n=512",
        "包络穿过零点并出现相位反转，包络不再等于 1+μ·m(t)，简单包络检波会严重失真；频谱上载波与边带幅度仍按公式变化。")
    gStep(g, "第 4 步 · 增大调制频率",
        "把 fm 提高到 12 Hz，观察边带张开。",
        "fm=12&fc=40&mu=0.8&fs=256&n=512",
        "边带从 ±28、±52 Hz 处展开，占用带宽指标变为 24 Hz；时域包络起伏变快。")
    gStep(g, "第 5 步 · 载波频率与采样率约束",
        "把 fc 提高到 110 Hz，同时保持 fs=256，观察谱线位置；再换 fs=128 对比。",
        "fm=4&fc=110&mu=0.8&fs=256&n=512",
        "fc+fm=114 < fs/2=128，边带完整可见；若把 fs 降到 128，则 fc+fm 越过 64 Hz 奈奎斯特边界，频谱发生折返混叠。")
    gQA(g, "AM 信号为什么占用 2fm 的带宽？",
        "调制把基带频谱搬移到 ±fc，实数信号频谱共轭对称，上边带占 fc..fc+fm、下边带占 fc-fm..fc，因此以载频为中心的总宽度为 2fm。")
    gQA(g, "μ>1 时为什么包络检波会失真？",
        "包络为 |1+μ·m(t)|，μ>1 时该量会变负并取绝对值，出现包络过零与相位反转，检波器输出不再是原调制信号，需改用相干解调。")
    gQA(g, "如果抑制载波只发两个边带（DSB-SC），频谱会怎样？",
        "fc 处的载波谱线消失，只剩 fc±fm 两边带，节省发射功率但解调需要恢复载波相位；这正是把 μ 项中的直流 1 去掉的结果。")
    gParam(g, "fm", "调制（基带）频率，决定边带偏移量与占用带宽 2fm。")
    gParam(g, "fc", "载波频率，决定频谱搬移的中心位置。")
    gParam(g, "mu", "调制度，μ≤1 时可无失真包络检波，μ>1 为过调制。")
    gParam(g, "fs", "采样率，必须满足 fs > 2(fc+fm) 才能避免边带混叠。")
    gParam(g, "n", "FFT 点数，决定双边谱的频率栅格细度。")
    gPit(g, "这里的双边幅度谱按 1/N 归一化且不乘 2，与实验三的单边谱数值口径不同。")
    gPit(g, "把过调制引起的包络失真误认为噪声或数值误差；它是确定的非线性失真。")
    gPit(g, "只检查 fc < fs/2 不够，需保证最高边带 fc+fm < fs/2。")
    g = gPlan(g, "课后选做", 5)
    gPre(g, "调幅（AM）信号的带宽是多少？",
         ["fm", "2fm", "fc"], 1,
         "载频两侧各有一条相距 fm 的边带，总带宽 2fm。")
    gPre(g, "调制度 μ > 1 会出现什么现象？",
         ["过调制，包络失真", "载波幅度变小", "频谱整体搬移"], 0,
         "μ>1 时包络在过零点反相，包络检波会失真，这就是过调制。")
    gPre(g, "fc=40 Hz、fm=4 Hz 的 AM 信号，采样率至少要多少才不混叠？",
         ["40 Hz", "88 Hz", "256 Hz"], 1,
         "最高频率成分是 fc+fm=44 Hz，按奈奎斯特定理 fs > 88 Hz；只看 fc 是不够的。")
    // M1-4 检查点：占用带宽必须为 2·fm
    gJudge(g, 1, "占用带宽 2fm (Hz)", 7.0, 8.6)
    return g
}

// ---------- 实验八：三大变换域 ----------
public func guideTransform(): Guide {
    var g = Guide("transform", "三大变换域（FT / LT / ZT）",
        "把同一个常见信号分别放到傅里叶、拉普拉斯、Z 三个变换域中观察，理解虚轴切面、单位圆切面、零极点与 ROC 之间的对应关系。",
        "连续时间傅里叶变换与拉普拉斯变换的定义；Z 变换与 DTFT 的关系；收敛域 ROC 与因果/稳定性的判定。对应教材第 3~5、7~8 章。",
        "X(jω)=∫x(t)e^{-jωt}dt；X(s)=∫x(t)e^{-st}dt (s=σ+jω)；X(z)=Σx[n]z^{-n}；z=e^{sT}，单位圆 |z|=1 ⇔ σ=0",
        "进阶", 25,
        "能画出三类变换域的对应关系图，说明 ROC 如何决定傅里叶变换是否存在，并由 s/z 平面极点位置判断衰减、振荡与稳定性。")

    gStep(g, "第 1 步 · 单边指数的时域与频谱",
        "默认参数：单边指数 e^{-at}u(t)，a=2。先看时域波形在 t<0 为 0（因果），再看虚轴切面得到的洛伦兹型幅度谱 |X(jω)|=1/√(a²+ω²)。橙色数值 FFT 谱与蓝色解析谱应基本重合。",
        "sig=exp&view=ft&a=2&tau=0.6&f0=1.5&fs=20&n=256",
        "数值谱与解析谱形状一致，解析谱峰值约 1/a=0.5，虚轴在 ROC 内指标为 1。")
    gStep(g, "第 2 步 · 进入 s 平面（拉普拉斯）",
        "切到 view=lt：主图仍是虚轴切面 |X(jω)|，副图变成整个 s 平面的 |X(s)| 热力图。红色 × 是极点，绿色虚线是 ROC 边界。",
        "sig=exp&view=lt&a=2",
        "极点在 σ=-a=-2 处；ROC 为 Re(s)>-2，绿色边界线在 σ=-2；极点处出现亮斑（|X| 被截断到上限 20）。")
    gStep(g, "第 3 步 · 进入 z 平面（Z 变换）",
        "切到 view=zt：主图为 DTFT |X(e^{jΩ})|（单位圆切面），副图为 z 平面热力图，灰色实线圆是单位圆，绿色虚线圆是 ROC 边界。",
        "sig=exp&view=zt&a=2&fs=20",
        "极点半径 r=e^{-aT}=e^{-0.1}≈0.9048 在单位圆内；「单位圆在 ROC 内」指标为 1，说明系统稳定且 DTFT 存在。")
    gStep(g, "第 4 步 · 双边指数的带状 ROC",
        "换成非因果的双边指数 e^{-a|t|}，观察 s 平面两极点 ±a 与带状 ROC。",
        "sig=dexp&view=lt&a=2",
        "极点出现在 σ=-2 与 σ=+2；ROC 为 -2<Re(s)<2 的竖条带，绿色边界有两条；此时虚轴仍在 ROC 内。")
    gStep(g, "第 5 步 · 矩形脉冲的单位圆零点",
        "有限长矩形序列的 X(z) 是多项式，没有极点，零点等间隔分布在单位圆上——这正是频谱 sinc 零点的来源。",
        "sig=rect&view=zt&tau=0.6&fs=20",
        "副图无红色 ×（极点个数 0），蓝色 ○ 沿单位圆均匀排列；ROC 为 |z|>0。")
    gStep(g, "第 6 步 · 衰减正弦的共轭极点",
        "换成 e^{-at}sin(ω₀t)u(t)，观察极点的虚部如何编码振荡频率，以及 s 平面与 z 平面的映射 z=e^{sT}。",
        "sig=dsin&view=lt&a=2&f0=1.5",
        "s 平面出现一对共轭极点 -a±jω₀（-2±j9.42）；把 a 调小可看到极点靠近虚轴、谱峰变尖锐。")
    gStep(g, "第 7 步 · 回到频谱看双峰",
        "切回 ft 视图，理解共轭极点在虚轴切面留下的痕迹，并用数值 FFT 再次交叉验证解析式。",
        "sig=dsin&view=ft&a=2&f0=1.5&fs=20",
        "谱在 ω≈±ω₀ 附近出现峰；橙线（FFT）与蓝线（解析）走势一致；提高 fs 可让数值谱覆盖更高的 ω。")

    gQA(g, "为什么说傅里叶变换是拉普拉斯变换的特例？",
        "令 s=σ+jω 且取 σ=0，X(s) 就退化为 X(jω)。但只有当 ROC 包含虚轴时这个代入才给出普通函数；否则傅里叶变换需借助冲激函数（如阶跃、纯正弦）以广义函数形式存在。")
    gQA(g, "z 平面单位圆和 s 平面虚轴是什么关系？",
        "由 z=e^{sT}=e^{σT}e^{jΩ} 可知：σ=0 ⇔ |z|=1，Ω=ωT。左半平面 σ<0 映射到单位圆内部，右半平面映射到外部；s 平面沿虚轴以 2π/T 为周期重复映射，这正是采样带来的周期延拓。")
    gQA(g, "怎样由极点位置判断系统的因果与稳定？",
        "因果系统（右边信号）的 ROC 是最外极点之外；稳定要求 ROC 包含虚轴（连续）或单位圆（离散）。两者同时满足时，连续系统全部极点在左半平面，离散系统全部极点在单位圆内。")
    gParam(g, "sig", "信号类型：exp 单边指数 / rect 矩形脉冲 / dexp 双边指数 / dsin 衰减正弦。")
    gParam(g, "view", "变换域视图：ft 傅里叶（时域+频谱）/ lt 拉普拉斯 s 平面 / zt Z 变换 z 平面。")
    gParam(g, "a", "衰减系数 a，同时决定 s 平面极点实部 -a 与 z 平面极点半径 r=e^{-aT}。")
    gParam(g, "tau", "矩形脉冲宽度 τ（秒），决定 sinc 主瓣宽度与离散零点个数 M=round(τ/T)。")
    gParam(g, "f0", "衰减正弦的频率 f₀ (Hz)，ω₀=2πf₀ 是 s 平面极点的虚部。")
    gParam(g, "fs", "采样率 fs (Hz)，T=1/fs；影响 z 平面映射与数值谱的 ω 覆盖范围。")
    gParam(g, "n", "时域采样点数，用于数值 FFT 谱（仅 ft 视图）。")
    gPit(g, "把热力图的亮斑当成「能量集中」：它其实是 |X(s)| 在极点处发散，已截断到显示上限，不代表时域能量。")
    gPit(g, "误以为 FT/LT/ZT 是三种互不相关的计算；它们通过 σ=0 与 |z|=1 两个切面紧密联系。")
    gPit(g, "只看极点不看 ROC：同一组极点在不同 ROC 下对应完全不同的时域信号（因果/反因果/双边）。")
    g = gPlan(g, "课后选做", 7)
    gPre(g, "单边指数 e^(−at)u(t) 的拉普拉斯变换极点在哪里？",
         ["s = −a（左半平面）", "s = +a（右半平面）", "s = ±ja（虚轴上）"], 0,
         "L{e^(−at)u(t)} = 1/(s+a)，极点 s=−a，ROC: Re(s) > −a。")
    gPre(g, "双边指数 e^(−a|t|) 的 ROC 是什么形状？",
         ["带状 −a < Re(s) < a", "整个右半平面", "全 s 平面"], 0,
         "因果部分给出 Re(s)>−a，反因果部分给出 Re(s)<a，交集是宽度 2a 的带状区域。")
    gPre(g, "映射 z = e^{sT} 把 s 左半平面映射到 z 平面的哪里？",
         ["单位圆内", "单位圆外", "单位圆上"], 0,
         "Re(s)<0 对应 |z|<1；这正是「s 稳定 ⇔ z 稳定」的几何解释。")
    // M1-4 检查点：单边指数在 z 平面的单位圆必须在 ROC 内；双边指数有两个极点
    gJudge(g, 3, "单位圆在 ROC 内 (1=是)", 1.0, 1.0)
    gJudge(g, 4, "极点个数", 1.5, 2.5)
    return g
}

// ---------- 实验九：状态空间与状态轨迹 ----------
public func guideState(): Guide {
    var g = Guide("state", "状态空间与状态轨迹",
        "把「矩阵 A、B、C」变成看得见的相平面运动、响应分解与极点搬移，理解内部状态这一层比输入输出描述多出来的信息。",
        "状态变量与状态方程的建立；能控标准型；矩阵指数与特征值；能控性/能观性判据；状态反馈极点配置。对应教材第 8~9 章。",
        "ẋ=Ax+Bu, y=Cx+Du；A=[[0,1],[-a₀,-a₁]], B=[0,1]ᵀ, C=[b₀,b₁]；H(s)=C(sI-A)⁻¹B=(b₁s+b₀)/(s²+a₁s+a₀)；A_cl=A-BK",
        "进阶", 30,
        "能由相平面轨迹判断阻尼形态，用叠加误差验证线性性，说明 A 的特征值即 H(s) 的极点，并用状态反馈把闭环极点配置到期望位置、解释零极点对消造成的隐藏模态。")

    gStep(g, "第 1 步 · 相平面上看见「状态」",
        "默认 view=traj：主图是 x₁(t)、x₂(t)、y(t) 三条时程，副图是相平面——横轴 x₁、纵轴 x₂，红色曲线是状态点的运动轨迹，背景颜色是速度 |ẋ|，灰色方块是平衡点（原点）。当前 a₁=7、a₀=12，极点为 -3 与 -4（过阻尼）。",
        "view=traj&a1=7&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "轨迹从 (1,0) 出发单调收敛到原点、不绕圈；阻尼类型编码为 0，ζ≈1.01，能控 det=-1、能观 det=100-280+192=12≠0。")
    gStep(g, "第 2 步 · 把 a₁ 调小，轨迹开始螺旋",
        "保持 a₀=12 不变，把 a₁ 从 7 降到 2：ζ 降到约 0.29，极点分裂为共轭对 -1±j3.32。观察相平面轨迹由单调收敛变为绕原点螺旋收敛。",
        "view=traj&a1=2&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "阻尼类型编码变为 2，特征值虚部≈3.32；主图出现衰减振荡，副图轨迹盘旋向内。")
    gStep(g, "第 3 步 · a₁ 取负，系统失稳",
        "把 a₁ 调到 -1：极点实部变正，轨迹由收敛变为螺旋发散。注意背景向量场（由 A 决定）与初态无关。",
        "view=traj&a1=-1&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "阻尼类型编码变为 3，Re(λ)=+0.5；终点状态范数显著大于初态范数。")
    gStep(g, "第 4 步 · 响应分解与线性性校验",
        "切到 view=decomp 并恢复稳定参数。引擎做三次独立 RK4 积分：全响应、零输入（有初态无输入）、零状态（有输入无初态）。",
        "view=decomp&a1=7&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "蓝线 = 橙线 + 绿线；「叠加误差」指标应在 1e-6 量级（仅数值积分误差）。")
    gStep(g, "第 5 步 · 关掉输入，只留自然模态",
        "保持 view=decomp，把 mode 改成 zero：零状态响应消失，蓝线与橙线重合，剩下的完全是初态激发的自然模态。",
        "view=decomp&a1=7&a0=12&b1=4&b0=10&x10=1&x20=0&mode=zero&k0=0&k1=0&n=512",
        "零状态响应峰值指标为 0；零输入响应峰值仍非零，且衰减速率由极点实部 -3 决定。")
    gStep(g, "第 6 步 · 四种阻尼形态与 s 平面极点",
        "切到 view=modal：固定 a₀（即 ωₙ），扫描 ζ=1.5/1/0.35/-0.25，四条冲激响应同图对比；副图 × 标出各自极点。",
        "view=modal&a1=7&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "ζ=1.5 单调、ζ=1 最快无超调、ζ=0.35 振荡、ζ=-0.25 发散；副图可见极点从实轴分裂并穿过虚轴（灰色虚线）。")
    gStep(g, "第 7 步 · 状态反馈把极点搬到指定位置",
        "切到 view=feedback。闭环多项式为 s²+(a₁+k₁)s+(a₀+k₀)；取 k₀=13、k₁=0 即 a₀ᵈ=25、a₁ᵈ=7，对应 ζ=0.7、ωₙ=5。",
        "view=feedback&a1=7&a0=12&b1=4&b0=10&x10=1&x20=0&mode=step&k0=13&k1=0&n=512",
        "副图红色 ×（开环极点 -3,-4）与绿色 ○（闭环极点 -3.5±j3.57）分离；闭环 ζ≈0.7，闭环响应峰值与开环不同。")
    gStep(g, "第 8 步 · 制造零极点对消，看见隐藏模态",
        "仍在 view=feedback，把 b₁=1、b₀=3：H(s)=(s+3)/[(s+3)(s+4)]=1/(s+4)，零点 -3 与极点 -3 对消。",
        "view=feedback&a1=7&a0=12&b1=1&b0=3&x10=1&x20=0&mode=step&k0=0&k1=0&n=512",
        "「能观矩阵 det」指标为 0，观察提示出现隐藏模态说明；传递函数降为一阶，但状态空间仍有两个状态。")

    gQA(g, "状态空间描述比传递函数「多」了什么？",
        "传递函数只描述输入到输出的外部行为，且默认初态为零；状态空间还描述内部状态 x(t) 的演化，能处理非零初态、多输入多输出，并揭示能控/能观结构。零极点对消时传递函数会降阶、丢掉被对消的模态，而 A 的特征值仍保留该模态——这就是隐藏模态。")
    gQA(g, "为什么能控标准型一定能控，状态反馈能任意配置极点？",
        "能控矩阵 [B,AB]=[[0,1],[1,-a₁]] 的行列式恒为 -1，与 a₀、a₁ 无关，故秩恒为 2。由 Ackermann/能控标准型性质，A-BK 的特征多项式系数可被 K 逐项指定：这里 k₀ 改 a₀ᵈ、k₁ 改 a₁ᵈ，于是两个闭环极点可放到 s 平面任意位置（共轭成对）。")
    gQA(g, "相平面轨迹的形状由哪些参数决定？",
        "只由 A（即 a₁、a₀）决定：实部决定收敛/发散，虚部决定旋转（振荡）。B 决定输入如何注入状态、C 决定输出如何读出，都不改变向量场；初态 x₁₀、x₂₀ 只决定从哪条轨迹出发。")
    gParam(g, "view", "视图：traj 相平面轨迹 / decomp 响应分解 / modal 模态与极点 / feedback 状态反馈与能控能观。")
    gParam(g, "a1", "特征多项式一次项系数，a₁=2ζωₙ；主要决定阻尼（极点实部）。")
    gParam(g, "a0", "特征多项式常数项，a₀=ωₙ²；主要决定自然频率（极点虚部）。")
    gParam(g, "b1", "输出矩阵 C 的第二个分量，与 b₀ 共同决定 H(s) 的零点 -b₀/b₁。")
    gParam(g, "b0", "输出矩阵 C 的第一个分量；取 b₁=1、b₀=3 可制造与极点 -3 的对消。")
    gParam(g, "x10", "初始状态 x₁(0)，相平面轨迹的起点横坐标。")
    gParam(g, "x20", "初始状态 x₂(0)，相平面轨迹的起点纵坐标。")
    gParam(g, "mode", "外部参考输入 r(t)：step 阶跃 / sine 正弦 / impulse 窄脉冲 / zero 无输入。")
    gParam(g, "k0", "状态反馈增益 k₀（作用在 x₁ 上），使闭环 a₀ᵈ=a₀+k₀。")
    gParam(g, "k1", "状态反馈增益 k₁（作用在 x₂ 上），使闭环 a₁ᵈ=a₁+k₁。")
    gParam(g, "n", "RK4 积分步数，越大时域曲线越精细。")
    gPit(g, "把相平面当成 s 平面：相平面坐标是状态 (x₁,x₂)，s 平面坐标是复频率 (σ,ω)，二者不是同一个平面；只有 modal/feedback 视图的副图才是 s 平面。")
    gPit(g, "以为状态反馈改变 B、C 或传递函数的零点；实际上 u=r-Kx 只把 A 换成 A-BK，移动的是极点。")
    gPit(g, "只看 det(能观矩阵) 的数值大小判断「能观程度」：判据是秩是否为满（det 是否为 0），接近 0 只说明数值上接近奇异，并非部分能观。")
    g = gPlan(g, "课后选做", 8)
    gPre(g, "状态方程 ẋ = Ax + Bu 对应的系统极点由什么决定？",
         ["矩阵 A 的特征值", "矩阵 B 的元素", "矩阵 C 的元素"], 0,
         "极点就是 A 的特征值；B 只决定输入如何接入，C 只决定输出如何取出。")
    gPre(g, "阻尼比 ζ < 1 时，相平面上的轨迹是什么形态？",
         ["绕原点螺旋收敛", "沿直线单调收敛", "直接发散到无穷"], 0,
         "ζ<1 是一对共轭极点，状态绕平衡点转圈同时幅值衰减，形成螺旋。")
    gPre(g, "状态反馈 u = r − Kx 会改变系统的什么？",
         ["A−BK 的特征值（极点）", "输入矩阵 B", "初始状态 x(0)"], 0,
         "反馈把 A 换成 A−BK，通过选 K 可把闭环极点配置到指定位置。")
    // M1-4 检查点：a1=2 时阻尼类型编码为 2（欠阻尼）；k0=0 时能观矩阵 det 非零
    gJudge(g, 2, "阻尼类型编码 (0过/1临/2欠/3不稳)", 1.5, 2.5)
    gJudgeAtMost(g, 8, "能观矩阵 det [C;CA]", 0.000001)
    return g
}

// ---------- 查询与序列化 ----------

public func guideOf(exp: String): ?Guide {
    if (exp == "signal") { return Some(guideSignal()) }
    if (exp == "convolution") { return Some(guideConvolution()) }
    if (exp == "fourier") { return Some(guideFourier()) }
    if (exp == "gibbs") { return Some(guideGibbs()) }
    if (exp == "filter") { return Some(guideFilter()) }
    if (exp == "sampling") { return Some(guideSampling()) }
    if (exp == "modulation") { return Some(guideModulation()) }
    if (exp == "transform") { return Some(guideTransform()) }
    if (exp == "state") { return Some(guideState()) }
    return None
}

public func guideToJson(g: Guide): String {
    var sb = StringBuilder()
    sb.append("{\"exp\":\"")
    sb.append(jsonEscape(g.exp))
    sb.append("\",\"title\":\"")
    sb.append(jsonEscape(g.title))
    sb.append("\",\"goal\":\"")
    sb.append(jsonEscape(g.goal))
    sb.append("\",\"prereq\":\"")
    sb.append(jsonEscape(g.prereq))
    sb.append("\",\"formula\":\"")
    sb.append(jsonEscape(g.formula))
    sb.append("\",\"level\":\"")
    sb.append(jsonEscape(g.level))
    sb.append("\",\"minutes\":${g.minutes}")
    sb.append(",\"summary\":\"")
    sb.append(jsonEscape(g.summary))
    sb.append("\",\"steps\":[")
    var i: Int64 = 0
    while (i < g.steps.size) {
        let s = g.steps[i]
        if (i > 0) { sb.append(",") }
        sb.append("{\"title\":\"")
        sb.append(jsonEscape(s.title))
        sb.append("\",\"text\":\"")
        sb.append(jsonEscape(s.text))
        sb.append("\",\"preset\":\"")
        sb.append(jsonEscape(s.preset))
        sb.append("\",\"expect\":\"")
        sb.append(jsonEscape(s.expect))
        sb.append("\"")
        // 检查点判据（M1-4）：只下发展示文本，比较在内核侧完成
        match (judgeOfGuide(g, i + 1)) {
            case Some(j) =>
                sb.append(",\"judge\":\"")
                sb.append(jsonEscape(judgeTextOf(j)))
                sb.append("\"")
            case None => ()
        }
        sb.append("}")
        i += 1
    }
    sb.append("],\"qa\":[")
    i = 0
    while (i < g.qa.size) {
        if (i > 0) { sb.append(",") }
        sb.append("{\"q\":\"")
        sb.append(jsonEscape(g.qa[i][0]))
        sb.append("\",\"a\":\"")
        sb.append(jsonEscape(g.qa[i][1]))
        sb.append("\"}")
        i += 1
    }
    sb.append("],\"paramsDoc\":[")
    i = 0
    while (i < g.paramsDoc.size) {
        if (i > 0) { sb.append(",") }
        sb.append("{\"k\":\"")
        sb.append(jsonEscape(g.paramsDoc[i][0]))
        sb.append("\",\"d\":\"")
        sb.append(jsonEscape(g.paramsDoc[i][1]))
        sb.append("\"}")
        i += 1
    }
    sb.append("],\"pitfalls\":")
    sb.append(jsonStringArray(g.pitfalls))
    sb.append(",\"track\":\"")
    sb.append(jsonEscape(g.track))
    sb.append("\",\"core\":${g.core}")
    sb.append(",\"pretest\":[")
    i = 0
    while (i < g.pretest.size) {
        let pq = g.pretest[i]
        if (i > 0) { sb.append(",") }
        sb.append("{\"q\":\"")
        sb.append(jsonEscape(pq.q))
        sb.append("\",\"o\":[")
        var j = 0
        while (j < pq.opts.size) {
            if (j > 0) { sb.append(",") }
            sb.append("\"")
            sb.append(jsonEscape(pq.opts[j]))
            sb.append("\"")
            j += 1
        }
        sb.append("],\"a\":${pq.ans},\"why\":\"")
        sb.append(jsonEscape(pq.why))
        sb.append("\"}")
        i += 1
    }
    sb.append("],\"stepCount\":${g.steps.size}}")
    return sb.toString()
}

// 学习路径总览：一次性给出全部实验的目标、难度、时长与衔接关系
public func guideCatalogJson(): String {
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"catalog\":[")
    var i: Int64 = 0
    for (name in experimentNames()) {
        match (guideOf(name)) {
            case Some(g) =>
                if (i > 0) { sb.append(",") }
                sb.append("{\"key\":\"")
                sb.append(jsonEscape(g.exp))
                sb.append("\",\"title\":\"")
                sb.append(jsonEscape(g.title))
                sb.append("\",\"goal\":\"")
                sb.append(jsonEscape(g.goal))
                sb.append("\",\"prereq\":\"")
                sb.append(jsonEscape(g.prereq))
                sb.append("\",\"level\":\"")
                sb.append(jsonEscape(g.level))
                sb.append("\",\"minutes\":${g.minutes}")
                sb.append(",\"stepCount\":${g.steps.size}")
                sb.append(",\"track\":\"")
                sb.append(jsonEscape(g.track))
                sb.append("\",\"core\":${g.core}")
                sb.append(",\"summary\":\"")
                sb.append(jsonEscape(g.summary))
                sb.append("\"}")
                i += 1
            case None => ()
        }
    }
    sb.append("],\"count\":${i},\"totalMinutes\":")
    var tm: Int64 = 0
    for (name2 in experimentNames()) {
        match (guideOf(name2)) {
            case Some(g2) => tm += g2.minutes
            case None => ()
        }
    }
    sb.append("${tm}}")
    return sb.toString()
}

// 引导数据完整性自检（供 selftest 调用）
public func guideCheck(): (Int64, Int64) {
    var bad: Int64 = 0
    var total: Int64 = 0
    for (name in experimentNames()) {
        match (guideOf(name)) {
            case Some(g) =>
                total += 1
                if (g.steps.size < 4) { bad += 1 }
                if (g.qa.size < 2) { bad += 1 }
                if (g.paramsDoc.size < 3) { bad += 1 }
                if (g.pitfalls.size < 2) { bad += 1 }
                if (g.pretest.size < 3) { bad += 1 }
                if (g.core <= 0 || g.core > g.steps.size) { bad += 1 }
                if (g.track.size == 0) { bad += 1 }
                for (pq in g.pretest) {
                    if (pq.opts.size < 2 || pq.ans < 0 || pq.ans >= pq.opts.size || pq.why.size == 0) {
                        bad += 1
                    }
                }
                if (g.title.size == 0 || g.goal.size == 0 || g.summary.size == 0) { bad += 1 }
                for (s in g.steps) {
                    if (s.preset.size == 0 || s.expect.size == 0) { bad += 1 }
                }
                // M1-4：判据的步骤号必须在范围内，且指标名非空
                for (j in g.judges) {
                    if (j.step < 1 || j.step > g.steps.size || j.metric.size == 0) { bad += 1 }
                    if (!j.loOn && !j.hiOn) { bad += 1 }
                }
            case None => bad += 1
        }
    }
    return (total, bad)
}