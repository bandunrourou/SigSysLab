package cjsim

import std.collection.*
import std.convert.*
import std.fs.*
import std.time.*

// ---------- 可判分题库（M2-1）：单选 / 多选 / 数值填空 ----------
//   spec §3 M2-1：答案与容差只在内核侧，前端只交答案，答错可看解析。
//   前端拿到的题型数据不含 ansIdx / ansNum / tol，交卷时由 /quiz 判分并落盘一条
//   verdict="quiz" 的记录（与步骤记录同文件、同形状，教师看板沿用同一套聚合）。

public enum QuestKind {
    | Single
    | Multi
    | Number
}

public struct QuizItem {
    public var qid: Int64
    public var kind: QuestKind
    public var stem: String
    public var opts: ArrayList<String>
    public var ansIdx: ArrayList<Int64>
    public var ansNum: Float64
    public var tol: Float64
    public var explain: String
    public init(qid: Int64, kind: QuestKind, stem: String, explain: String) {
        this.qid = qid
        this.kind = kind
        this.stem = stem
        this.opts = ArrayList<String>()
        this.ansIdx = ArrayList<Int64>()
        this.ansNum = 0.0
        this.tol = 0.0
        this.explain = explain
    }
}

func kindName(k: QuestKind): String {
    match (k) {
        case Single => return "single"
        case Multi => return "multi"
        case Number => return "number"
    }
}

func qAddOpt(q: QuizItem, opts: Array<String>): QuizItem {
    var it = q
    for (o in opts) { it.opts.add(o) }
    return it
}

func qAnsIdx(q: QuizItem, idx: Array<Int64>): QuizItem {
    var it = q
    for (i in idx) { it.ansIdx.add(i) }
    return it
}

func qAnsNum(q: QuizItem, v: Float64, tol: Float64): QuizItem {
    var it = q
    it.ansNum = v
    it.tol = tol
    return it
}

// 一题一个桶：单选（1 个正确项）、多选（≥2 个正确项）、数值（带容差）
func qSingle(qid: Int64, stem: String, opts: Array<String>, ans: Int64, why: String): QuizItem {
    return qAnsIdx(qAddOpt(QuizItem(qid, Single, stem, why), opts), [ans])
}

func qMulti(qid: Int64, stem: String, opts: Array<String>, ans: Array<Int64>, why: String): QuizItem {
    return qAnsIdx(qAddOpt(QuizItem(qid, Multi, stem, why), opts), ans)
}

func qNum(qid: Int64, stem: String, v: Float64, tol: Float64, why: String): QuizItem {
    return qAnsNum(QuizItem(qid, Number, stem, why), v, tol)
}

// ---------- 题库内容：每个实验 3 题（单选 / 多选 / 数值各一） ----------
public func quizOf(exp: String): ArrayList<QuizItem> {
    let list = ArrayList<QuizItem>()
    if (exp == "signal") {
        list.add(qSingle(1, "幅度为 1、占空比 50% 的理想方波，其均方根值 RMS 约为多少？",
            ["1.000", "0.500", "0.707", "1.414"], 0,
            "方波在 ±1 之间取值，x²(t) ≡ 1，故 RMS = 1；0.707 是幅度 1 的正弦的 RMS。"))
        list.add(qMulti(2, "关于 x(at + b) 的运算，下列说法正确的是：",
            ["a 决定时间尺度（|a|>1 波形被压缩）", "b 决定时间平移", "先平移再尺度与先尺度再平移结果完全相同", "尺度变换会改变信号的持续时长"], [0, 1, 3],
            "先平移 b 再尺度 a 得到 x(at+b)；若先尺度再平移 b，则得到 x(a(t+b)) = x(at+ab)，两者不同。"))
        list.add(qNum(3, "幅度为 1 的正弦信号，其 RMS 是多少？（保留 3 位小数）", 0.707, 0.01,
            "正弦 RMS = A/√2 = 0.7071，与方波 RMS = A 相差 √2 倍。"))
    }
    if (exp == "convolution") {
        list.add(qSingle(1, "x[n] 长度 100、h[n] 长度 12，线性卷积 y[n] 的长度是多少？",
            ["111", "112", "120", "100"], 0,
            "线性卷积长度 = nx + nh − 1 = 100 + 12 − 1 = 111。"))
        list.add(qMulti(2, "关于线性卷积与圆周卷积的关系，正确的有：",
            ["N ≥ nx + nh − 1 时两者结果完全一致", "圆周卷积可看作线性卷积的周期延拓叠加", "线性卷积不满足交换律", "N 小于所需长度时会出现时域混叠"], [0, 1, 3],
            "线性卷积满足交换律，故第三项错误；其余三项都是 DFT 循环卷积的经典结论。"))
        list.add(qNum(3, "x[n] 长度为 37，h[n] = δ[n]，输出 y[n] 的长度是多少？", 37.0, 0.01,
            "与 δ[n] 卷积等于原信号，长度不变：37 + 1 − 1 = 37。"))
    }
    if (exp == "fourier") {
        list.add(qSingle(1, "幅度为 A 的正弦做 FFT，单边幅度谱的谱峰为什么恰好等于 A？",
            ["单边谱把负频率能量折算到正频率，幅值翻倍后再除 2", "FFT 自带增益补偿", "因为加了窗函数", "因为采样率被归一化"], 0,
            "双边谱在 ±f0 各有 A/2，单边谱把两者相加得 A，这正是谱峰等于 A 的原因。"))
        list.add(qMulti(2, "关于频率分辨率与加窗，下列说法正确的是：",
            ["增大 N 只是加密频率栅格，并不提高真实分辨力", "真实分辨力受观测时长 T = N/fs 限制，约为 1/T", "加窗能压低旁瓣，代价是主瓣变宽", "加窗可以突破 1/T 的物理限制"], [0, 1, 2],
            "分辨率由观测时长决定；补零只插值栅格。加窗是旁瓣与主瓣宽度之间的折中。"))
        list.add(qNum(3, "fs = 64 Hz、N = 64 点 FFT，相邻谱线的频率间隔是多少 Hz？", 1.0, 0.01,
            "栅格间隔 = fs / N = 64 / 64 = 1 Hz。"))
    }
    if (exp == "gibbs") {
        list.add(qSingle(1, "对含跳变的周期信号做有限项傅里叶截断，吉布斯超调约为跳变高度的多少？",
            ["8.95%", "4.50%", "13.50%", "18.00%"], 0,
            "跳变处部分和的极限峰值约为跳变幅度的 1.08949 倍，即超调 8.949%，与谐波项数无关。"))
        list.add(qMulti(2, "同时观察「最大超调量」与「与理想波形平均误差」，可以得出：",
            ["K 增大时最大超调趋于固定值", "K 增大时平均误差持续下降", "超调不消失说明级数不收敛", "超调区域宽度随 K 增大而变窄"], [0, 1, 3],
            "这正是均方收敛与一致收敛的区别：整体误差趋零，局部峰值不消失但区域变窄。"))
        list.add(qNum(3, "方波幅度 ±1（跳变高度 2），吉布斯理论超调量约是多少？（保留 3 位小数）", 0.179, 0.01,
            "2 × 0.08949 = 0.17898 ≈ 0.179，与 K=40 的实测 0.1809 一致。"))
    }
    if (exp == "filter") {
        list.add(qSingle(1, "一阶 RC 低通滤波器在截止频率处的幅度增益约为多少？",
            ["0.707", "1.000", "0.500", "0.000"], 0,
            "截止频率定义为增益下降到 1/√2 ≈ 0.707（−3 dB）的频率。"))
        list.add(qMulti(2, "比较 FIR 与 IIR 滤波器，正确的有：",
            ["FIR 可以做到严格线性相位", "IIR 用较低阶数即可获得陡峭过渡带", "IIR 存在稳定性问题（极点需在单位圆内）", "FIR 的运算量一定比 IIR 小"], [0, 1, 2],
            "同样过渡带指标下 IIR 阶数更低、运算量更小，第四项错误。"))
        list.add(qNum(3, "R = 1 kΩ、C = 1 μF 的一阶 RC 低通，截止频率 fc = 1/(2πRC) 约为多少 Hz？（取整数）", 159.0, 3.0,
            "fc = 1/(2π × 1000 × 1e−6) ≈ 159.2 Hz。"))
    }
    if (exp == "sampling") {
        list.add(qSingle(1, "采样率恰好等于 2 倍最高频率（奈奎斯特率）时，能否无失真恢复？",
            ["理想条件下可以，但工程上不可靠，通常取 2.5~4 倍", "可以，且工程上很可靠", "不能，必然发生混叠", "只与信号相位有关"], 0,
            "奈奎斯特率是理论下限，滤波器不理想、时钟抖动都会破坏恢复，工程上要留余量。"))
        list.add(qMulti(2, "关于采样与混叠，正确的有：",
            ["f > fs/2 时，表观频率是 |f − k·fs| 中最小的那个", "提高 fs 可以避免混叠", "抗混叠滤波器必须放在采样之前", "混叠后可用数字滤波还原原始频率"], [0, 1, 2],
            "混叠是频率折叠，一旦发生不可逆，数字滤波无法还原原始频率。"))
        list.add(qNum(3, "f = 13 Hz 的信号用 fs = 10 Hz 采样，看到的表观频率是多少 Hz？", 3.0, 0.1,
            "13 − 10 = 3 Hz，落在 0~fs/2 区间内。"))
        list.add(qSingle(4, "每增加 1 bit 量化位数，量化信噪比约提升多少？",
            ["6 dB", "3 dB", "10 dB", "1 dB"], 0,
            "SNR ≈ 6.02N + 1.76 dB，每 bit 约 6 dB。"))
    }
    if (exp == "modulation") {
        list.add(qSingle(1, "AM（带载波）信号为什么占用 2fm 的带宽？",
            ["载波两侧各出现一个搬移到 fc ± fm 的边带", "因为调幅指数 μ", "因为载波功率", "因为采样率不足"], 0,
            "调制把基带频谱搬到载波两侧，上下边带各占 fm，总带宽 2fm。"))
        list.add(qMulti(2, "关于 AM 与包络检波，正确的有：",
            ["μ > 1 会过调制，包络检波出现失真", "包络检波要求载波频率远高于调制信号频率", "DSB-SC 不能直接用包络检波", "μ 越大传输质量越好"], [0, 1, 2],
            "μ ≤ 1 才能保证包络与调制信号一致；DSB-SC 无载波，包络检波失效。"))
        list.add(qNum(3, "调制信号 fm = 4 kHz 的 AM 信号，占用带宽是多少 kHz？", 8.0, 0.1,
            "带宽 = 2fm = 8 kHz。"))
    }
    if (exp == "transform") {
        list.add(qSingle(1, "傅里叶变换与拉普拉斯变换的关系是：",
            ["傅里叶变换是拉氏变换在虚轴 s = jω 上的取值（收敛域包含虚轴时）", "两者完全等价", "拉氏变换是傅氏变换的特例", "两者没有关系"], 0,
            "把 s 限制在虚轴上即得傅里叶变换，前提是收敛域包含虚轴。"))
        list.add(qMulti(2, "关于 s 平面与 z 平面的映射，正确的有：",
            ["映射关系为 z = e^{sT}", "s 左半平面对应 z 平面单位圆内", "s 平面虚轴对应 z 平面单位圆", "z 平面单位圆内对应连续系统不稳定"], [0, 1, 2],
            "左半平面 → 单位圆内是稳定性的对应关系，第四项正好说反了。"))
        list.add(qNum(3, "已知 z = e^{sT}，当 s = jπ/(2T) 时 |z| 等于多少？", 1.0, 0.01,
            "纯虚轴映射到单位圆上，|z| = 1。"))
    }
    if (exp == "state") {
        list.add(qSingle(1, "状态空间描述比传递函数多表达了什么？",
            ["系统的内部状态，以及能控性、能观性等结构性质", "只有输入输出关系", "只有频率响应", "只有稳定性"], 0,
            "传递函数只反映零状态下的输入输出关系，可能因零极点对消掩盖不可控/不可观模态。"))
        list.add(qMulti(2, "关于能控性与能观性，正确的有：",
            ["能控标准型一定能控", "能观性矩阵 [C; CA; …] 满秩则系统能观", "极点任意配置需要系统能控", "零极点对消不影响能控性判定"], [0, 1, 2],
            "零极点对消会把不可控或不可观模态「藏」进传递函数，因此只看传递函数会误判。"))
        list.add(qNum(3, "阻尼比 ζ = 1 属于哪种阻尼？请填编码：0 过阻尼、1 临界阻尼、2 欠阻尼、3 不稳定。", 1.0, 0.01,
            "ζ = 1 为临界阻尼，阶跃响应无超调且最快到达稳态。"))
    }
    return list
}

public func quizItemOf(exp: String, qid: Int64): ?QuizItem {
    for (q in quizOf(exp)) {
        if (q.qid == qid) { return Some(q) }
    }
    return None
}

// 下发给前端的题库：只有题干与选项，绝不含答案、容差与解析
public func quizPublicJson(exp: String): String {
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"exp\":\"")
    sb.append(jsonEscape(exp))
    sb.append("\",\"items\":[")
    var i: Int64 = 0
    for (q in quizOf(exp)) {
        if (i > 0) { sb.append(",") }
        sb.append("{\"id\":${q.qid},\"kind\":\"")
        sb.append(kindName(q.kind))
        sb.append("\",\"stem\":\"")
        sb.append(jsonEscape(q.stem))
        sb.append("\",\"opts\":[")
        var k: Int64 = 0
        for (o in q.opts) {
            if (k > 0) { sb.append(",") }
            sb.append("\"")
            sb.append(jsonEscape(o))
            sb.append("\"")
            k += 1
        }
        sb.append("]}")
        i += 1
    }
    sb.append("],\"count\":${i}}")
    return sb.toString()
}

// ---------- 判分 ----------
// 单选题：选中下标与答案一致即得分
// 多选题：所选集合与答案集合完全相同才得分（少选、多选都不得分）
// 数值题：|值 − 答案| ≤ 容差即得分
public func gradeItem(q: QuizItem, picked: ArrayList<Int64>, value: Float64, hasValue: Bool): Bool {
    match (q.kind) {
        case Single =>
            if (picked.size != 1) { return false }
            if (q.ansIdx.size < 1) { return false }
            return picked[0] == q.ansIdx[0]
        case Multi =>
            if (picked.size != q.ansIdx.size) { return false }
            for (a in q.ansIdx) {
                var hit = false
                for (p in picked) {
                    if (p == a) { hit = true }
                }
                if (!hit) { return false }
            }
            return true
        case Number =>
            if (!hasValue) { return false }
            let d = if (value >= q.ansNum) { value - q.ansNum } else { q.ansNum - value }
            return d <= q.tol + 1.0e-12
    }
}

// 从 body 里读 class/sid/name/exp/seed/qid，以及答案（answer 数组或 value 数值）
public func submitQuiz(body: String, ip: String, ua: String, dataDir: String): (Int64, String) {
    var klass = ""
    var sid = ""
    var name = ""
    var exp = ""
    var qid: Int64 = 0
    var answerSet = false
    let picked = ArrayList<Int64>()
    var value = 0.0
    var hasValue = false
    try {
        let sc = JsonScan(body)
        sc.ws()
        if (!sc.expect(123)) { throw Exception("json: expect object") }
        while (true) {
            sc.ws()
            if (sc.peek() == 125) {
                sc.i += 1
                break
            }
            let key = sc.str()
            sc.ws()
            if (!sc.expect(58)) { throw Exception("json: expect ':'") }
            if (key == "class") {
                klass = sc.str()
            } else if (key == "sid") {
                sid = sc.str()
            } else if (key == "name") {
                name = sc.str()
            } else if (key == "exp") {
                exp = sc.str()
            } else if (key == "qid") {
                let v = sc.lit()
                match (Int64.tryParse(v)) {
                    case Some(x) => qid = x
                    case None => qid = 0
                }
            } else if (key == "answer") {
                sc.ws()
                if (!sc.expect(91)) { throw Exception("json: answer 必须是数组") }
                while (true) {
                    sc.ws()
                    if (sc.peek() == 93) {
                        sc.i += 1
                        break
                    }
                    let lit = sc.lit()
                    match (Int64.tryParse(lit)) {
                        case Some(x) => picked.add(x)
                        case None => ()
                    }
                    sc.ws()
                    if (sc.peek() == 44) { sc.i += 1 }
                }
                answerSet = true
            } else if (key == "value") {
                let lit = sc.lit()
                match (Float64.tryParse(lit)) {
                    case Some(x) =>
                        value = x
                        hasValue = true
                    case None => hasValue = false
                }
            } else {
                sc.skip()
            }
            sc.ws()
            if (sc.peek() == 44) { sc.i += 1 }
        }
    } catch (e: Exception) {
        return (400, "{\"ok\":false,\"error\":\"JSON 非法\"}")
    }
    if (sid.size == 0 || sid.size > 32 || unsafeName(sid)) {
        return (400, "{\"ok\":false,\"error\":\"sid 非法\"}")
    }
    if (name.size == 0 || name.size > 96) { return (400, "{\"ok\":false,\"error\":\"name 非法\"}") }
    if (klass.size == 0 || klass.size > 96 || unsafeName(klass)) {
        return (400, "{\"ok\":false,\"error\":\"class 非法\"}")
    }
    if (!expKnown(exp)) { return (400, "{\"ok\":false,\"error\":\"exp 非法\"}") }
    let q = match (quizItemOf(exp, qid)) {
        case Some(x) => x
        case None => return (400, "{\"ok\":false,\"error\":\"题号超出范围\"}")
    }
    if (!answerSet && !hasValue) { return (400, "{\"ok\":false,\"error\":\"缺少答案\"}") }
    let ok = gradeItem(q, picked, value, hasValue)
    let score = if (ok) { 1.0 } else { 0.0 }
    let recv = DateTime.now().toString()
    var sb = StringBuilder()
    sb.append("{\"sid\":\"")
    sb.append(jsonEscape(sid))
    sb.append("\",\"name\":\"")
    sb.append(jsonEscape(name))
    sb.append("\",\"class\":\"")
    sb.append(jsonEscape(klass))
    sb.append("\",\"exp\":\"")
    sb.append(jsonEscape(exp))
    sb.append("\",\"seed\":0,\"step\":${qid},\"params\":{},\"metrics\":[{\"k\":\"得分\",\"v\":")
    sb.append(fmt3(score))
    sb.append("}],\"verdict\":\"quiz\",\"ts\":\"")
    sb.append(jsonEscape(recv))
    sb.append("\",\"recv\":\"")
    sb.append(jsonEscape(recv))
    sb.append("\",\"ip\":\"")
    sb.append(jsonEscape(ip))
    sb.append("\",\"ua\":\"")
    sb.append(jsonEscape(truncUtf8(ua, 120)))
    sb.append("\",\"qid\":${qid},\"score\":")
    sb.append(fmt3(score))
    sb.append("}\n")
    let dir = dataDir + "/" + klass + "/" + exp
    let path = dir + "/" + sid + ".jsonl"
    try {
        try {
            Directory.create(dir, recursive: true)
        } catch (e2: Exception) {}
        File.appendTo(path, sb.toString().toArray())
    } catch (e: Exception) {
        return (500, "{\"ok\":false,\"error\":\"落盘失败：${jsonEscape(truncUtf8(e.toString(), 200))}\"}")
    }
    var out = StringBuilder()
    out.append("{\"ok\":true,\"qid\":${qid},\"kind\":\"")
    out.append(kindName(q.kind))
    out.append("\",\"correct\":")
    out.append(if (ok) { "true" } else { "false" })
    out.append(",\"score\":")
    out.append(fmt3(score))
    out.append(",\"explain\":\"")
    out.append(jsonEscape(q.explain))
    out.append("\"}")
    return (200, out.toString())
}

// 从一行记录里读数值字段（"key":123.4）
public func numFieldOfLine(ln: String, key: String): Float64 {
    let needle = "\"" + key + "\":"
    var at: Int64 = -1
    match (ln.indexOf(needle)) {
        case Some(x) => at = x
        case None => at = -1
    }
    if (at < 0) { return 0.0 }
    let nb = needle.toArray()
    let b = ln.toArray()
    var i = at + Int64(nb.size)
    let out = ArrayList<Byte>()
    while (i < Int64(b.size)) {
        let c = b[i]
        if (c == 44 || c == 125 || c == 93) { break }
        out.add(c)
        i += 1
    }
    match (Float64.tryParse(String.fromUtf8(out.toArray()))) {
        case Some(v) => return v
        case None => return 0.0
    }
}

// 从一行记录里读整数字段（"key":12）
public func intFieldOfLine(ln: String, key: String): Int64 {
    let v = numFieldOfLine(ln, key)
    return Int64(v)
}
