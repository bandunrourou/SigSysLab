package cjsim

import std.collection.*
import std.fs.*
import std.env.*
import std.convert.*

// ---------- 评分与判据的唯一事实源（M2-2）：rubric.json ----------
//   spec §7：四维权重与指标容差都写在 rubric.json，前端、教师端、CSV、个人报告
//   读同一份；任何一端不得内联权重或阈值。
//   查找顺序：环境变量 SIGSYSLAB_RUBRIC → 工作目录 rubric.json → 内嵌副本。

public struct RubricJudge {
    public var exp: String
    public var step: Int64
    public var metric: String
    public var lo: Float64
    public var hi: Float64
    public var loOn: Bool
    public var hiOn: Bool
    public init(exp: String, step: Int64, metric: String, lo: Float64, hi: Float64, loOn: Bool, hiOn: Bool) {
        this.exp = exp
        this.step = step
        this.metric = metric
        this.lo = lo
        this.hi = hi
        this.loOn = loOn
        this.hiOn = hiOn
    }
}

public struct Rubric {
    public var wSteps: Float64
    public var wMetrics: Float64
    public var wQuiz: Float64
    public var wReport: Float64
    public var quizTotal: Int64
    public var judges: ArrayList<RubricJudge>
    public var json: String
    public var source: String
    public init() {
        this.wSteps = 0.0
        this.wMetrics = 0.0
        this.wQuiz = 0.0
        this.wReport = 0.0
        this.quizTotal = 3
        this.judges = ArrayList<RubricJudge>()
        this.json = ""
        this.source = ""
    }
}

func rbNum(sc: JsonScan): Float64 {
    let s = sc.lit()
    match (Float64.tryParse(s)) {
        case Some(v) => return v
        case None => match (Int64.tryParse(s)) {
            case Some(i) => return Float64(i)
            case None => return 0.0
        }
    }
}

func rbInt(sc: JsonScan): Int64 {
    let s = sc.lit()
    match (Int64.tryParse(s)) {
        case Some(v) => return v
        case None => match (Float64.tryParse(s)) {
            case Some(f) => return Int64(f)
            case None => return 0
        }
    }
}

// 解析 rubric.json。形状固定（本程序自己维护的文件），坏输入抛异常由调用方兜住。
public func parseRubric(text: String): Rubric {
    let sc = JsonScan(text)
    var rub = Rubric()
    sc.ws()
    if (!sc.expect(123)) { throw Exception("rubric: 顶层必须是对象") }
    while (true) {
        sc.ws()
        if (sc.peek() == 125) {
            sc.i += 1
            break
        }
        let key = sc.str()
        sc.ws()
        if (!sc.expect(58)) { throw Exception("rubric: 缺少冒号") }
        if (key == "weights") {
            sc.ws()
            if (!sc.expect(123)) { throw Exception("rubric: weights 必须是对象") }
            while (true) {
                sc.ws()
                if (sc.peek() == 125) {
                    sc.i += 1
                    break
                }
                let wk = sc.str()
                sc.ws()
                if (!sc.expect(58)) { throw Exception("rubric: weights 缺少冒号") }
                let wv = rbNum(sc)
                if (wk == "steps") { rub.wSteps = wv }
                if (wk == "metrics") { rub.wMetrics = wv }
                if (wk == "quiz") { rub.wQuiz = wv }
                if (wk == "report") { rub.wReport = wv }
                sc.ws()
                if (sc.peek() == 44) { sc.i += 1 }
            }
        } else if (key == "quizTotal") {
            rub.quizTotal = rbInt(sc)
        } else if (key == "judges") {
            sc.ws()
            if (!sc.expect(91)) { throw Exception("rubric: judges 必须是数组") }
            while (true) {
                sc.ws()
                if (sc.peek() == 93) {
                    sc.i += 1
                    break
                }
                if (!sc.expect(123)) { throw Exception("rubric: judges 元素必须是对象") }
                var je = ""
                var jstep: Int64 = 0
                var jmetric = ""
                var jlo = 0.0
                var jhi = 0.0
                var jloOn = false
                var jhiOn = false
                while (true) {
                    sc.ws()
                    if (sc.peek() == 125) {
                        sc.i += 1
                        break
                    }
                    let f = sc.str()
                    sc.ws()
                    if (!sc.expect(58)) { throw Exception("rubric: judge 缺少冒号") }
                    if (f == "exp") {
                        je = sc.str()
                    } else if (f == "step") {
                        jstep = rbInt(sc)
                    } else if (f == "metric") {
                        jmetric = sc.str()
                    } else if (f == "min") {
                        jlo = rbNum(sc)
                        jloOn = true
                    } else if (f == "max") {
                        jhi = rbNum(sc)
                        jhiOn = true
                    } else {
                        sc.skip()
                    }
                    sc.ws()
                    if (sc.peek() == 44) { sc.i += 1 }
                }
                rub.judges.add(RubricJudge(je, jstep, jmetric, jlo, jhi, jloOn, jhiOn))
                sc.ws()
                if (sc.peek() == 44) { sc.i += 1 }
            }
        } else {
            sc.skip()
        }
        sc.ws()
        if (sc.peek() == 44) { sc.i += 1 }
    }
    rub.json = text
    return rub
}

// 权重归一：合计不为 100 时按比例归一化，绝不留下不满 100% 的空档（spec §7）
func normalizeWeights(src: Rubric): Rubric {
    var rb = src
    let sum = rb.wSteps + rb.wMetrics + rb.wQuiz + rb.wReport
    if (sum <= 0.0) {
        rb.wSteps = 40.0
        rb.wMetrics = 30.0
        rb.wQuiz = 20.0
        rb.wReport = 10.0
        return rb
    }
    if (sum == 100.0) { return rb }
    rb.wSteps = rb.wSteps * 100.0 / sum
    rb.wMetrics = rb.wMetrics * 100.0 / sum
    rb.wQuiz = rb.wQuiz * 100.0 / sum
    rb.wReport = rb.wReport * 100.0 / sum
    return rb
}

func rubricFromDisk(): ?String {
    match (getVariable("SIGSYSLAB_RUBRIC")) {
        case Some(p) =>
            if (p.size > 0) {
                try {
                    return Some(String.fromUtf8(File.readFrom(p)))
                } catch (e: Exception) {
                    return None
                }
            }
        case None => ()
    }
    try {
        return Some(String.fromUtf8(File.readFrom("rubric.json")))
    } catch (e: Exception) {}
    return None
}

// 读入评分口径：磁盘优先，失败退回内嵌副本（保证绿色包任何情况下都能算分）
public func loadRubric(): Rubric {
    var text = ""
    var src = ""
    match (rubricFromDisk()) {
        case Some(t) =>
            text = t
            src = "rubric.json"
        case None =>
            text = String.fromUtf8(b64Decode(ASSET_RUBRIC_JSON))
            src = "embedded"
    }
    var rb: Rubric
    try {
        rb = parseRubric(text)
    } catch (e: Exception) {
        rb = parseRubric(String.fromUtf8(b64Decode(ASSET_RUBRIC_JSON)))
        rb.source = "embedded"
        return normalizeWeights(rb)
    }
    rb.source = src
    return normalizeWeights(rb)
}

public func judgesOfExp(rb: Rubric, exp: String): ArrayList<RubricJudge> {
    let out = ArrayList<RubricJudge>()
    for (j in rb.judges) {
        if (j.exp == exp) { out.add(j) }
    }
    return out
}

// 把 rubric 里的判据挂到指导书（值类型，回赋值使用）
public func attachJudges(g: Guide, rb: Rubric): Guide {
    var out = g
    out.judges = ArrayList<JudgeDef>()
    for (j in rb.judges) {
        if (j.exp == g.exp) {
            out.judges.add(JudgeDef(j.step, j.metric, j.lo, j.hi, j.loOn, j.hiOn))
        }
    }
    return out
}
