package cjsim

import std.collection.*
import std.fs.*

// ---------- 单一事实源评分（M2-2）：四维加权总分 ----------
//   spec §7：权重与指标容差都来自 rubric.json；这里只做「按口径算数」，
//   不出现任何硬编码权重。前端、教师看板、CSV、个人报告共用本文件的 scoreOf()。

public struct ScoreBreak {
    public var steps: Int64          // 已完成步骤数
    public var stepTotal: Int64
    public var metricPass: Int64     // 判据步骤达标数
    public var metricTotal: Int64    // 有判据的步骤数
    public var quizScore: Float64    // 思考题得分（答对题数）
    public var quizTotal: Int64      // 思考题总题数
    public var shots: Int64          // 已采集截图数
    public var shotsNeed: Int64      // 应有截图数（= 步骤数）
    public var pSteps: Float64
    public var pMetrics: Float64
    public var pQuiz: Float64
    public var pReport: Float64
    public var total: Float64
    public init() {
        this.steps = 0
        this.stepTotal = 0
        this.metricPass = 0
        this.metricTotal = 0
        this.quizScore = 0.0
        this.quizTotal = 0
        this.shots = 0
        this.shotsNeed = 0
        this.pSteps = 0.0
        this.pMetrics = 0.0
        this.pQuiz = 0.0
        this.pReport = 0.0
        this.total = 0.0
    }
}

// 一位小数（总分、权重、百分比展示用）
public func fmt1(x: Float64): String {
    var v = x
    if (v < 0.0) { v = 0.0 }
    let n = Int64(v * 10.0 + 0.5)
    return "${n / 10}.${n % 10}"
}

func pctOf(hit: Float64, all: Float64): Float64 {    if (all <= 0.0) { return 0.0 }
    let v = hit * 100.0 / all
    if (v > 100.0) { return 100.0 }
    if (v < 0.0) { return 0.0 }
    return v
}

// 某实验有判据的步骤号
public func judgedStepsOf(rb: Rubric, exp: String): ArrayList<Int64> {
    let out = ArrayList<Int64>()
    for (j in rb.judges) {
        if (j.exp == exp) {
            var dup = false
            for (s in out) {
                if (s == j.step) { dup = true }
            }
            if (!dup) { out.add(j.step) }
        }
    }
    return out
}

// 学生某个实验已采集的截图数量：data/<班级>/<exp>/<学号>/*.png
public func shotsOf(dataDir: String, klass: String, exp: String, sid: String): Int64 {
    let dir = dataDir + "/" + klass + "/" + exp + "/" + sid
    var n: Int64 = 0
    try {
        for (it in Directory.readFrom(dir)) {
            if (it.isRegular() && it.name.endsWith(".png")) { n += 1 }
        }
    } catch (e: Exception) {}
    return n
}

public func scoreOf(rb: Rubric, exp: String, passSteps: ArrayList<Int64>, quizScore: Float64,
                    shots: Int64): ScoreBreak {
    var s = ScoreBreak()
    s.stepTotal = stepTotalOf(exp)
    s.steps = Int64(passSteps.size)
    let judged = judgedStepsOf(rb, exp)
    s.metricTotal = Int64(judged.size)
    var mp: Int64 = 0
    for (j in judged) {
        for (p in passSteps) {
            if (p == j) { mp += 1 }
        }
    }
    s.metricPass = mp
    s.quizTotal = Int64(quizOf(exp).size)
    s.quizScore = quizScore
    s.shots = shots
    s.shotsNeed = s.stepTotal
    s.pSteps = pctOf(Float64(s.steps), Float64(s.stepTotal))
    s.pMetrics = pctOf(Float64(s.metricPass), Float64(s.metricTotal))
    s.pQuiz = pctOf(quizScore, Float64(s.quizTotal))
    s.pReport = pctOf(Float64(shots), Float64(s.shotsNeed))
    let t = (rb.wSteps * s.pSteps + rb.wMetrics * s.pMetrics + rb.wQuiz * s.pQuiz + rb.wReport * s.pReport) / 100.0
    s.total = t
    return s
}

// 报告状态（教师看板 / CSV 用同一句话）
public func reportStatusOf(s: ScoreBreak): String {
    if (s.shotsNeed <= 0) { return "无模板" }
    if (s.shots >= s.shotsNeed) { return "截图齐全" }
    if (s.shots == 0) { return "未采集" }
    return "缺 ${s.shotsNeed - s.shots} 张"
}

// 评分口径说明（前端展示用，数字全部来自 rubric.json）
public func rubricSummaryJson(rb: Rubric): String {
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"source\":\"")
    sb.append(jsonEscape(rb.source))
    sb.append("\",\"weights\":{\"steps\":")
    sb.append(fmt3(rb.wSteps))
    sb.append(",\"metrics\":")
    sb.append(fmt3(rb.wMetrics))
    sb.append(",\"quiz\":")
    sb.append(fmt3(rb.wQuiz))
    sb.append(",\"report\":")
    sb.append(fmt3(rb.wReport))
    sb.append("},\"quizTotal\":${rb.quizTotal}")
    sb.append(",\"judges\":")
    sb.append("${rb.judges.size}")
    sb.append(",\"rubric\":")
    sb.append(rb.json)
    sb.append("}")
    return sb.toString()
}
