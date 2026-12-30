package cjsim

import std.collection.*
import std.fs.*
import std.time.*
import std.env.*
import std.convert.*
import std.math.*

// ---------- 个人报告自动生成（M2-3） ----------
// 模板来源：tools/prepare_templates.py 把 reports/*.docx token 化后打成 build/templates/<exp>.sigpkg
//   （非 media 部件 + media 槽位表，见该脚本头部注释的容器格式）。
// 运行期只做三件事，全部在仓颉内核里完成（spec §15）：
//   1) 取模板部件，把 {{P<i>}}/{{M<i>}}/{{E<i>}}/身份 token 换成学生本次提交的真实值；
//   2) 按 media 槽位顺序把学生截图（或占位图）填进去，图片数量与模板完全一致（spec §8）；
//   3) 用 store 方法重新打 zip —— 段落数、表格、样式一律不动。

public struct TmplPart {
    public var name: String
    public var off: Int64
    public var len: Int64
    public init(name: String, off: Int64, len: Int64) {
        this.name = name
        this.off = off
        this.len = len
    }
}

public struct Tmpl {
    public var exp: String
    public var parts: ArrayList<TmplPart>
    public var slots: ArrayList<String>
    public var blob: Array<UInt8>
    public init(exp: String, blob: Array<UInt8>) {
        this.exp = exp
        this.parts = ArrayList<TmplPart>()
        this.slots = ArrayList<String>()
        this.blob = blob
    }
}

func bytesAt(b: Array<UInt8>, off: Int64, len: Int64): Array<UInt8> {
    let end = if (off + len > Int64(b.size)) { Int64(b.size) } else { off + len }
    if (off >= end) { return Array<UInt8>(0, repeat: 0) }
    return b[off..end]
}

// 在二进制里找 "\nEND\n"，返回标记结尾（含）的下标；找不到返回 -1
func endMarkerEnd(b: Array<UInt8>): Int64 {
    let pat = "\nEND\n".toArray()
    var i: Int64 = 0
    let n = Int64(b.size)
    let m = Int64(pat.size)
    while (i + m <= n) {
        var k: Int64 = 0
        var ok = true
        while (k < m) {
            if (b[i + k] != pat[k]) {
                ok = false
                break
            }
            k += 1
        }
        if (ok) { return i + m }
        i += 1
    }
    return -1
}

// 模板候选目录：显式环境变量 → 包内 templates/ → 仓库开发期 build/templates/
func templateDirs(): ArrayList<String> {
    let out = ArrayList<String>()
    match (getVariable("SIGSYSLAB_TEMPLATES")) {
        case Some(v) => if (v.size > 0) { out.add(v) }
        case None => ()
    }
    out.add("templates")
    out.add("build/templates")
    out.add("../../../build/templates")
    return out
}

public func loadTemplate(exp: String): ?Tmpl {
    for (dir in templateDirs()) {
        let path = dir + "/" + exp + ".sigpkg"
        var raw: Array<UInt8>
        try {
            raw = File.readFrom(path)
        } catch (e: Exception) {
            continue
        }
        let mark = endMarkerEnd(raw)
        if (mark < 0) { continue }
        let head = String.fromUtf8(bytesAt(raw, 0, mark))
        let lines = head.split("\n")
        if (lines.size < 3 || lines[0].trimAscii() != "SIGPKG1") { continue }
        let t = Tmpl(exp, raw)
        for (ln in lines) {
            let s = ln.trimAscii()
            if (s.startsWith("P ")) {
                let f = s.split(" ")
                if (f.size >= 4) {
                    var off: Int64 = 0
                    var len: Int64 = 0
                    try {
                        off = Int64.parse(f[2])
                        len = Int64.parse(f[3])
                    } catch (e: Exception) {
                        continue
                    }
                    t.parts.add(TmplPart(f[1], off, len))
                }
            } else if (s.startsWith("S ")) {
                let f = s.split(" ")
                if (f.size >= 3) { t.slots.add(f[2]) }
            }
        }
        if (t.parts.size == 0) { continue }
        return Some(t)
    }
    return None
}

public func xmlEscape(s: String): String {
    var t = s.replace("&", "&amp;")
    t = t.replace("<", "&lt;")
    t = t.replace(">", "&gt;")
    return t
}

// 指标数值文本：整数就写整数（K = 1），否则沿用 fmtNum 的 6 位小数（0.273224）
public func numText(v: Float64): String {
    if (v != v) { return "0" }
    let r = round(v)
    if (v - r < 1.0e-9 && r - v < 1.0e-9) { return "${Int64(r)}" }
    return fmtNum(v)
}

public func metricTextOf(r: SimResult): String {
    var sb = StringBuilder()
    for (m in r.metrics) {
        if (sb.size > 0) { sb.append("；") }
        sb.append(m.k)
        sb.append(" = ")
        if (m.t.size > 0) { sb.append(m.t) } else { sb.append(numText(m.v)) }
    }
    return sb.toString()
}

// 学生该步的实参：取最近一次提交；没有就用讲义预设（见 studentSteps / paramOf）

// 读学生记录：返回 (每步最近一次参数, 每步是否达标)
func studentSteps(dataDir: String, klass: String, exp: String, sid: String):
    (ArrayList<(Int64, String)>, ArrayList<Int64>, String) {
    let paramsL = ArrayList<(Int64, String)>()
    let passL = ArrayList<Int64>()
    var name = ""
    let path = dataDir + "/" + klass + "/" + exp + "/" + sid + ".jsonl"
    let text = readText(path)
    for (ln in text.split("\n")) {
        if (ln.trimAscii().size == 0) { continue }
        var rec: RecordSubmit
        try {
            rec = parseRecord(ln)
        } catch (e: Exception) {
            continue
        }
        if (rec.verdict == "quiz") { continue }
        if (rec.name.size > 0) { name = rec.name }
        var ps = StringBuilder()
        for (p in rec.params) {
            if (ps.size > 0) { ps.append("&") }
            ps.append(p[0])
            ps.append("=")
            ps.append(p[1])
        }
        var replaced = false
        var i: Int64 = 0
        while (i < Int64(paramsL.size)) {
            if (paramsL[i][0] == rec.step) {
                paramsL[i] = (rec.step, ps.toString())
                replaced = true
            }
            i += 1
        }
        if (!replaced) { paramsL.add((rec.step, ps.toString())) }
        if (rec.verdict == "pass") {
            var seen = false
            for (s in passL) {
                if (s == rec.step) { seen = true }
            }
            if (!seen) { passL.add(rec.step) }
        }
    }
    return (paramsL, passL, name)
}

func paramOf(list: ArrayList<(Int64, String)>, step: Int64): String {
    for (p in list) {
        if (p[0] == step) { return p[1] }
    }
    return ""
}

public struct ReportResult {
    public var ok: Bool
    public var err: String
    public var steps: Int64
    public var shots: Int64
    public var missing: Int64
    public var bytes: Array<UInt8>
    public init() {
        this.ok = false
        this.err = ""
        this.steps = 0
        this.shots = 0
        this.missing = 0
        this.bytes = Array<UInt8>(0, repeat: 0)
    }
}

func todayText(): String {
    let s = DateTime.now().toString()
    if (s.size >= 10) { return String.fromUtf8(s.toArray()[0..10]) }
    return s
}

public func teacherName(): String {
    match (getVariable("SIGSYSLAB_TEACHER")) {
        case Some(v) => if (v.size > 0) { return v } else { return "任课教师" }
        case None => return "任课教师"
    }
}

// 生成某个学生的报告 docx（write=true 时同时落到 data/<班级>/<exp>/<学号>/报告.docx）
public func buildReportDocx(dataDir: String, klass: String, exp: String, sid: String,
                            nameIn: String, write: Bool): ReportResult {
    var out = ReportResult()
    var tmpl: Tmpl
    match (loadTemplate(exp)) {
        case Some(t) => tmpl = t
        case None =>
            out.ok = false
            out.err = "服务端未随包提供 ${exp} 的报告模板（templates/${exp}.sigpkg）"
            return out
    }
    var guideSteps = ArrayList<GuideStep>()
    var judgeDefs = ArrayList<JudgeDef>()
    match (guideOf(exp)) {
        case Some(g) =>
            guideSteps = g.steps
            judgeDefs = g.judges
        case None => ()
    }
    let (paramsL, passL, recordedName) = studentSteps(dataDir, klass, exp, sid)
    var name = nameIn
    if (name.size == 0) { name = recordedName }
    if (name.size == 0) { name = sid }

    let stepTotal = Int64(guideSteps.size)
    var shots: Int64 = 0
    var missing: Int64 = 0

    // ---- token 值表 ----
    let kv = ArrayList<(String, String)>()
    kv.add(("NAME", xmlEscape(name)))
    kv.add(("SID", xmlEscape(sid)))
    kv.add(("CLASS", xmlEscape(klass)))
    kv.add(("DATE", xmlEscape(todayText())))
    kv.add(("TEACHER", xmlEscape(teacherName())))
    kv.add(("NOTE", xmlEscape("本报告由 SigSysLab 仓颉内核自动生成：姓名、学号、日期，各步的「参数预设」「实测指标」「现象解释」与全部截图均取自本次提交；第三、五、八章保留模板的示例文风，其中的示例数值请按本人实测改写。")))
    kv.add(("ANS", xmlEscape("（思考题答案由学生本人作答；可用本报告上表的实测指标与截图作为依据。）")))

    let rb = loadRubric()
    let judges = judgeDefs
    var i: Int64 = 0
    while (i < stepTotal) {
        let step = i + 1
        var preset = ""
        if (i < Int64(guideSteps.size)) { preset = guideSteps[i].preset }
        var ps = paramOf(paramsL, step)
        if (ps.size == 0) { ps = preset }
        kv.add(("P${step}", xmlEscape(ps)))
        var metricsTxt = ""
        var explain = ""
        try {
            let r = runExperiment(exp, Params(ps))
            metricsTxt = metricTextOf(r)
            for (j in judges) {
                if (j.step == step) {
                    let (ok, actual, msg) = judgeOutcome(r, j)
                    explain = "以本次提交的参数运行内核：「${metricTextOf(r)}」。"
                    if (ok) {
                        explain += "内核判据「${judgeTextOf(j)}」核验为达标。"
                    } else {
                        explain += "内核判据「${judgeTextOf(j)}」未达标（${msg}）。"
                    }
                }
            }
            if (explain.size == 0) {
                explain = "以本次提交的参数运行内核：「${metricsTxt}」；本步不设数值判据，现象见图中波形。"
            }
        } catch (e: Exception) {
            metricsTxt = "（本步参数未能复算：${truncUtf8(e.toString(), 80)}）"
            explain = "（本步参数未能复算，请回仿真台重新提交。）"
        }
        kv.add(("M${step}", xmlEscape(metricsTxt)))
        kv.add(("E${step}", xmlEscape(explain)))
        i += 1
    }

    // ---- 部件替换 ----
    let entries = ArrayList<(String, Array<UInt8>)>()
    let placeholder = b64Decode(ASSET_PLACEHOLDER_PNG_B64)
    let overview = b64Decode(ASSET_OVERVIEW_PNG_B64)
    for (p in tmpl.parts) {
        var data = bytesAt(tmpl.blob, p.off, p.len)
        if (p.name == "word/document.xml") {
            var text = String.fromUtf8(data)
            for (t in kv) {
                text = text.replace("{{${t[0]}}}", t[1])
            }
            data = text.toArray()
        }
        entries.add((p.name, data))
    }
    // ---- media 槽位：槽 1 = 总览页，槽 2..N = 第 1..N-1 步 ----
    var s: Int64 = 0
    while (s < Int64(tmpl.slots.size)) {
        let slot = s + 1
        var data = placeholder
        if (slot == 1) {
            data = overview
        } else {
            let step = slot - 1
            let shotFile = shotPathOf(dataDir, klass, exp, sid, step)
            var got = false
            try {
                let b = File.readFrom(shotFile)
                if (Int64(b.size) > 8) {
                    data = b
                    got = true
                    shots += 1
                }
            } catch (e: Exception) {
                got = false
            }
            if (!got) { missing += 1 }
        }
        entries.add((tmpl.slots[s], data))
        s += 1
    }
    out.steps = stepTotal
    out.shots = shots
    out.missing = missing
    out.bytes = buildStoreZip(entries)
    out.ok = true
    if (write) {
        let dir = dataDir + "/" + klass + "/" + exp + "/" + sid
        try {
            try {
                Directory.create(dir, recursive: true)
            } catch (e2: Exception) {}
            File.writeTo(dir + "/报告.docx", out.bytes)
        } catch (e: Exception) {
            out.err = "报告已生成但落盘失败：${truncUtf8(e.toString(), 120)}"
        }
    }
    return out
}

// ---------- 归档导出（M2-4）：全班一个 zip ----------
// 每人一个目录：<学号>_<姓名>/报告.docx、结果.json、截图/shot-<step>.png；
// 根目录再放成绩.csv（与 /export.csv 同口径的 13 列）。
public func buildArchive(dataDir: String, klass: String, exp: String): Array<UInt8> {
    let entries = ArrayList<(String, Array<UInt8>)>()
    let rows = boardRows(dataDir, klass, exp)
    for (row in rows) {
        let dirName = "${row.sid}_${sanitizeName(row.name)}"
        let rep = buildReportDocx(dataDir, klass, exp, row.sid, row.name, true)
        if (rep.ok) {
            entries.add((dirName + "/报告.docx", rep.bytes))
        }
        entries.add((dirName + "/结果.json", studentResultJson(dataDir, klass, exp, row.sid, row.name).toArray()))
        // 截图按步号顺序放入 截图/ 子目录（允许中间缺步，不提前截断）
        let totalStep = stepTotalOf(exp)
        var step: Int64 = 1
        while (step <= totalStep) {
            try {
                let b = File.readFrom(shotPathOf(dataDir, klass, exp, row.sid, step))
                if (Int64(b.size) > 8) {
                    entries.add((dirName + "/截图/shot-${step}.png", b))
                }
            } catch (e: Exception) {}
            step += 1
        }
    }
    entries.add(("成绩.csv", boardCsv(dataDir, klass, exp)))
    entries.add(("归档说明.txt", archiveReadme(klass, exp, rows).toArray()))
    return buildStoreZip(entries)
}

func sanitizeName(n: String): String {
    // 只处理 ASCII 的 Windows 非法字符，其余字节原样保留（姓名是 UTF-8，不能按字节拆成字符串）
    let out = ArrayList<UInt8>()
    for (b in n.toArray()) {
        let c = Int64(b)
        if (c == 47 || c == 92 || c == 58 || c == 42 || c == 63 || c == 34 || c == 60 || c == 62 || c == 124) {
            out.add(95)
        } else if (c == 10 || c == 13 || c == 9) {
            out.add(95)
        } else {
            out.add(b)
        }
    }
    let s = String.fromUtf8(out.toArray()).trimAscii()
    if (s.size == 0) { return "学生" }
    return truncUtf8(s, 48)
}

func studentResultJson(dataDir: String, klass: String, exp: String, sid: String, name: String): String {
    let (paramsL, passL, _) = studentSteps(dataDir, klass, exp, sid)
    let shots = shotsOf(dataDir, klass, exp, sid)
    let rb = loadRubric()
    let sc = scoreOf(rb, exp, passL, 0.0, shots)
    var sb = StringBuilder()
    sb.append("{\"class\":\"${jsonEscape(klass)}\",\"exp\":\"${exp}\",\"sid\":\"${jsonEscape(sid)}\"")
    sb.append(",\"name\":\"${jsonEscape(name)}\",\"steps\":[")
    var first = true
    let total = stepTotalOf(exp)
    var step: Int64 = 1
    while (step <= total) {
        if (!first) { sb.append(",") }
        first = false
        let ps = paramOf(paramsL, step)
        var metrics = ""
        try {
            metrics = metricTextOf(runExperiment(exp, Params(ps)))
        } catch (e: Exception) {
            metrics = ""
        }
        var passed = false
        for (p in passL) {
            if (p == step) { passed = true }
        }
        sb.append("{\"step\":${step},\"params\":\"${jsonEscape(ps)}\",\"pass\":${passed}")
        sb.append(",\"metrics\":\"${jsonEscape(metrics)}\",\"shot\":")
        var hasShot = false
        try {
            let b = File.readFrom(shotPathOf(dataDir, klass, exp, sid, step))
            hasShot = Int64(b.size) > 8
        } catch (e: Exception) {
            hasShot = false
        }
        sb.append("${hasShot}}")
        step += 1
    }
    sb.append("],\"shots\":${shots},\"stepTotal\":${total}")
    sb.append(",\"score\":{\"total\":${fmt1(sc.total)},\"steps\":${fmt1(sc.pSteps)},\"metrics\":${fmt1(sc.pMetrics)}}")
    sb.append(",\"generatedBy\":\"SigSysLab Cangjie kernel\"}\n")
    return sb.toString()
}

func archiveReadme(klass: String, exp: String, rows: ArrayList<BoardRow>): String {
    var sb = StringBuilder()
    sb.append("SigSysLab 归档导出（M2-4）\n")
    sb.append("班级：${klass}\n")
    sb.append("实验：${exp}\n")
    sb.append("学生数：${rows.size}\n")
    sb.append("导出时间：${DateTime.now().toString()}\n\n")
    sb.append("目录说明：\n")
    sb.append("  <学号>_<姓名>/报告.docx   个人实验报告（参数、指标、截图已按本次提交填入）\n")
    sb.append("  <学号>_<姓名>/结果.json   每步参数、实测指标、判据是否达标、截图有无与分数拆分\n")
    sb.append("  <学号>_<姓名>/截图/       学生自仿真台采集的 1440×900 PNG\n")
    sb.append("  成绩.csv                 全班成绩（13 列，UTF-8 BOM，可直接双击 Excel 打开）\n")
    sb.append("全部计分口径来自 rubric.json（步骤 40 + 指标 30 + 思考题 20 + 报告 10）。\n")
    return sb.toString()
}
