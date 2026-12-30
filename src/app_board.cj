package cjsim

import std.collection.*
import std.fs.*

// ---------- 教师看板与导出（M1-5）：GET /board、GET /export.csv ----------
//   spec §4.3 / §5：只读 data/<班级>/<exp>/<学号>.jsonl，不改写、不建库。

public struct BoardRow {
    public var sid: String
    public var name: String
    public var passSteps: ArrayList<Int64>
    public var fail: Int64
    public var submits: Int64
    public var seed: Int64
    public var first: String
    public var last: String
    public var minutes: Float64
    public var quiz: ArrayList<(Int64, Float64)>   // 思考题：题号 → 最好一次得分
    public var quizScore: Float64
    public var shots: Int64
    public init(sid: String) {
        this.sid = sid
        this.name = ""
        this.passSteps = ArrayList<Int64>()
        this.fail = 0
        this.submits = 0
        this.seed = 0
        this.first = ""
        this.last = ""
        this.minutes = 0.0
        this.quiz = ArrayList<(Int64, Float64)>()
        this.quizScore = 0.0
        this.shots = 0
    }
}

// "2026-12-30T09:12:33+08:00" -> 秒（同一天内比较用；解析失败返回 0）
func isoSeconds(s: String): Float64 {
    if (s.size < 19) { return 0.0 }
    let b = s.toArray()
    func num(from: Int64, len: Int64): Int64 {
        var v: Int64 = 0
        var i = from
        while (i < from + len && i < Int64(b.size)) {
            let c = Int64(b[i])
            if (c < 48 || c > 57) { return -1 }
            v = v * 10 + (c - 48)
            i += 1
        }
        return v
    }
    let y = num(0, 4)
    let mo = num(5, 2)
    let d = num(8, 2)
    let hh = num(11, 2)
    let mi = num(14, 2)
    let ss = num(17, 2)
    if (y < 0 || mo < 0 || d < 0 || hh < 0 || mi < 0 || ss < 0) { return 0.0 }
    // 简化：按 30 天/月累计，只用于同一学期内求差值，精度足够
    return Float64((y * 372 + mo * 31 + d) * 86400 + hh * 3600 + mi * 60 + ss)
}

func dirNames(dir: String): ArrayList<String> {
    let out = ArrayList<String>()
    try {
        for (it in Directory.readFrom(dir)) {
            if (it.isDirectory()) { out.add(it.name) }
        }
    } catch (e: Exception) {}
    return out
}

func fileNames(dir: String): ArrayList<String> {
    let out = ArrayList<String>()
    try {
        for (it in Directory.readFrom(dir)) {
            if (it.isRegular()) { out.add(it.name) }
        }
    } catch (e: Exception) {}
    return out
}

func readText(path: String): String {
    try {
        return String.fromUtf8(File.readFrom(path))
    } catch (e: Exception) {
        return ""
    }
}

// 从一行 JSON 里取出某个字符串字段的原文（记录行由本程序写出，形状固定）
func fieldOfLine(ln: String, key: String): String {
    let needle = "\"" + key + "\":\""
    var at: Int64 = -1
    match (ln.indexOf(needle)) {
        case Some(x) => at = x
        case None => at = -1
    }
    if (at < 0) { return "" }
    let nb = needle.toArray()
    let b = ln.toArray()
    var i = at + Int64(nb.size)
    let out = ArrayList<Byte>()
    while (i < Int64(b.size)) {
        let c = b[i]
        if (c == 34) { break }
        out.add(c)
        i += 1
    }
    return String.fromUtf8(out.toArray())
}

func addPassStep(row: BoardRow, step: Int64): Unit {
    for (s in row.passSteps) {
        if (s == step) { return }
    }
    row.passSteps.add(step)
}

// 思考题作答：原样收进列表，最终按题号取最高分（见 quizSummary）
func addQuizScore(row: BoardRow, qid: Int64, score: Float64): Unit {
    row.quiz.add((qid, score))
}

// 按题号去重并取最好一次，返回 (得分合计, 已答题数, 去重后的列表)
func quizSummary(raw: ArrayList<(Int64, Float64)>): (Float64, Int64, ArrayList<(Int64, Float64)>) {
    let pick = ArrayList<(Int64, Float64)>()
    let arr = raw.toArray()
    var i: Int64 = 0
    while (i < Int64(arr.size)) {
        let qid = arr[i][0]
        var seen = false
        for (p in pick) {
            if (p[0] == qid) { seen = true }
        }
        if (!seen) {
            var best = arr[i][1]
            var j: Int64 = i + 1
            while (j < Int64(arr.size)) {
                if (arr[j][0] == qid && arr[j][1] > best) { best = arr[j][1] }
                j += 1
            }
            pick.add((qid, best))
        }
        i += 1
    }
    var sum = 0.0
    for (p in pick) { sum += p[1] }
    return (sum, Int64(pick.size), pick)
}

// 汇总一个班一个实验的所有记录，按学号升序
public func boardRows(dataDir: String, klass: String, exp: String): ArrayList<BoardRow> {
    let rows = ArrayList<BoardRow>()
    let dir = dataDir + "/" + klass + "/" + exp
    for (fn in fileNames(dir)) {
        if (!fn.endsWith(".jsonl")) { continue }
        let sid = String.fromUtf8(fn.toArray()[0..(fn.toArray().size - 6)])
        var row = BoardRow(sid)
        let text = readText(dir + "/" + fn)
        for (ln in text.split("\n")) {
            if (ln.trimAscii().size == 0) { continue }
            var rec: RecordSubmit
            try {
                rec = parseRecord(ln)
            } catch (e: Exception) {
                continue
            }
            row.submits += 1
            if (rec.name.size > 0) { row.name = rec.name }
            if (rec.seed > 0) { row.seed = rec.seed }
            if (rec.verdict == "pass") { addPassStep(row, rec.step) }
            if (rec.verdict == "fail") { row.fail += 1 }
            if (rec.verdict == "quiz") {
                // 思考题：同一题多次作答只记最好一次（不允许刷分也不倒扣）
                var qid = intFieldOfLine(ln, "qid")
                if (qid <= 0) { qid = rec.step }
                var sc = numFieldOfLine(ln, "score")
                if (sc <= 0.0) {
                    for (m in rec.metrics) {
                        if (m[0] == "得分") { sc = m[1] }
                    }
                }
                addQuizScore(row, qid, sc)
            }
            let t = if (fieldOfLine(ln, "recv").size > 0) { fieldOfLine(ln, "recv") } else { rec.ts }
            if (row.first.size == 0) { row.first = t }
            row.last = t
        }
        let qs = quizSummary(row.quiz)
        row.quizScore = qs[0]
        row.quiz = qs[2]
        row.shots = shotsOf(dataDir, klass, exp, sid)
        let d = isoSeconds(row.last) - isoSeconds(row.first)
        row.minutes = if (d > 0.0) { d / 60.0 } else { 0.0 }
        rows.add(row)
    }
    // 按学号排序（选择排序，班级规模 ≤ 百人；Array 支持下标赋值）
    let arr = rows.toArray()
    var a: Int64 = 0
    while (a < Int64(arr.size)) {
        var m = a
        var b = a + 1
        while (b < Int64(arr.size)) {
            if (arr[b].sid < arr[m].sid) { m = b }
            b += 1
        }
        if (m != a) {
            let tmp = arr[a]
            arr[a] = arr[m]
            arr[m] = tmp
        }
        a += 1
    }
    let sorted = ArrayList<BoardRow>()
    for (r in arr) {
        sorted.add(r)
    }
    return sorted
}

func rowsJson(rows: ArrayList<BoardRow>, stepTotal: Int64, rb: Rubric, exp: String): String {
    var sb = StringBuilder()
    sb.append("[")
    var i: Int64 = 0
    for (r in rows) {
        if (i > 0) { sb.append(",") }
        let sc = scoreOf(rb, exp, r.passSteps, r.quizScore, r.shots)
        sb.append("{\"sid\":\"")
        sb.append(jsonEscape(r.sid))
        sb.append("\",\"name\":\"")
        sb.append(jsonEscape(r.name))
        sb.append("\",\"pass\":")
        sb.append("${r.passSteps.size}")
        sb.append(",\"fail\":${r.fail},\"submits\":${r.submits},\"seed\":${r.seed}")
        sb.append(",\"steps\":[")
        var k: Int64 = 0
        for (s in r.passSteps) {
            if (k > 0) { sb.append(",") }
            sb.append("${s}")
            k += 1
        }
        sb.append("],\"total\":${stepTotal}")
        sb.append(",\"quizScore\":")
        sb.append(fmt1(r.quizScore))
        sb.append(",\"quizAnswered\":${r.quiz.size},\"shots\":${r.shots}")
        sb.append(",\"report\":\"")
        sb.append(jsonEscape(reportStatusOf(sc)))
        sb.append("\",\"score\":{\"total\":")
        sb.append(fmt1(sc.total))
        sb.append(",\"steps\":")
        sb.append(fmt1(sc.pSteps))
        sb.append(",\"metrics\":")
        sb.append(fmt1(sc.pMetrics))
        sb.append(",\"quiz\":")
        sb.append(fmt1(sc.pQuiz))
        sb.append(",\"report\":")
        sb.append(fmt1(sc.pReport))
        sb.append("}")
        sb.append(",\"first\":\"")
        sb.append(jsonEscape(r.first))
        sb.append("\",\"last\":\"")
        sb.append(jsonEscape(r.last))
        sb.append("\",\"minutes\":")
        sb.append(fmt3(r.minutes))
        sb.append("}")
        i += 1
    }
    sb.append("]")
    return sb.toString()
}

// 教师看板 JSON：{"ok":true,"class":…,"exp":…,"classes":[…],"exps":[…],"rows":[…]}
public func boardJson(dataDir: String, klass: String, exp: String): String {
    var sb = StringBuilder()
    let rb = loadRubric()
    let classes = dirNames(dataDir)
    let exps = if (klass.size > 0) { dirNames(dataDir + "/" + klass) } else { ArrayList<String>() }
    var stepTotal: Int64 = 0
    if (exp.size > 0) {
        match (guideOf(exp)) {
            case Some(g) => stepTotal = g.steps.size
            case None => stepTotal = 0
        }
    }
    let rows = if (klass.size > 0 && exp.size > 0) { boardRows(dataDir, klass, exp) } else { ArrayList<BoardRow>() }
    var submits: Int64 = 0
    var passed: Int64 = 0
    var scoreSum = 0.0
    var quizHit = 0.0
    var shotsSum: Int64 = 0
    for (r in rows) {
        submits += r.submits
        passed += r.passSteps.size
        quizHit += r.quizScore
        shotsSum += r.shots
        scoreSum += scoreOf(rb, exp, r.passSteps, r.quizScore, r.shots).total
    }
    let avg = if (rows.size > 0) { scoreSum / Float64(rows.size) } else { 0.0 }
    sb.append("{\"ok\":true,\"class\":\"")
    sb.append(jsonEscape(klass))
    sb.append("\",\"exp\":\"")
    sb.append(jsonEscape(exp))
    sb.append("\",\"stepTotal\":${stepTotal}")
    sb.append(",\"classes\":")
    sb.append(jsonStringArray(classes))
    sb.append(",\"exps\":")
    sb.append(jsonStringArray(exps))
    sb.append(",\"students\":${rows.size},\"submits\":${submits},\"passedSteps\":${passed}")
    sb.append(",\"quizTotal\":${quizOf(exp).size},\"shots\":${shotsSum}")
    sb.append(",\"avgScore\":")
    sb.append(fmt1(avg))
    sb.append(",\"weights\":{\"steps\":")
    sb.append(fmt1(rb.wSteps))
    sb.append(",\"metrics\":")
    sb.append(fmt1(rb.wMetrics))
    sb.append(",\"quiz\":")
    sb.append(fmt1(rb.wQuiz))
    sb.append(",\"report\":")
    sb.append(fmt1(rb.wReport))
    sb.append("},\"rubricSource\":\"")
    sb.append(jsonEscape(rb.source))
    sb.append("\",\"rows\":")
    sb.append(rowsJson(rows, stepTotal, rb, exp))
    sb.append("}")
    return sb.toString()
}

func csvCell(s: String): String {
    var need = false
    for (c in s.toArray()) {
        if (c == 44 || c == 34 || c == 10 || c == 13) { need = true }
    }
    if (!need) { return s }
    return "\"" + s.replace("\"", "\"\"") + "\""
}

// CSV（§7 列序）：班级,学号,姓名,实验,种子,步骤完成,达标步骤,思考题得分,报告状态,总分,首次提交,末次提交,用时(分钟)
public func boardCsv(dataDir: String, klass: String, exp: String): Array<Byte> {
    var sb = StringBuilder()
    let rb = loadRubric()
    sb.append("班级,学号,姓名,实验,种子,步骤完成,达标步骤,思考题得分,报告状态,总分,首次提交,末次提交,用时(分钟)\n")
    for (r in boardRows(dataDir, klass, exp)) {
        let steps = r.passSteps.size
        let sc = scoreOf(rb, exp, r.passSteps, r.quizScore, r.shots)
        sb.append(csvCell(klass))
        sb.append(",")
        sb.append(csvCell(r.sid))
        sb.append(",")
        sb.append(csvCell(r.name))
        sb.append(",")
        sb.append(csvCell(exp))
        sb.append(",")
        sb.append("${r.seed}")
        sb.append(",")
        sb.append("${steps}")
        sb.append(",")
        sb.append("${sc.metricPass}/")
        sb.append("${sc.metricTotal}")
        sb.append(",")
        sb.append(fmt1(r.quizScore))
        sb.append("/${sc.quizTotal}")
        sb.append(",")
        sb.append(csvCell(reportStatusOf(sc)))
        sb.append(",")
        sb.append(fmt1(sc.total))
        sb.append(",")
        sb.append(csvCell(r.first))
        sb.append(",")
        sb.append(csvCell(r.last))
        sb.append(",")
        sb.append(fmt3(r.minutes))
        sb.append("\n")
    }
    // 带 BOM，Excel 直接双击不乱码
    let bom = [UInt8(239), UInt8(187), UInt8(191)]
    let body = sb.toString().toArray()
    let out = Array<Byte>(body.size + 3, repeat: 0)
    out[0] = bom[0]
    out[1] = bom[1]
    out[2] = bom[2]
    var i: Int64 = 0
    while (i < body.size) {
        out[i + 3] = body[i]
        i += 1
    }
    return out
}

func stepTotalOf(exp: String): Int64 {
    match (guideOf(exp)) {
        case Some(g) => return g.steps.size
        case None => return 0
    }
}
