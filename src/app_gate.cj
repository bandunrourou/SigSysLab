package cjsim

import std.collection.*

// ---------- 入口门禁（M2-5）：先登录、再完成随堂测验，才允许进入仿真台 ----------
//   规则：学生必须已登记「班级 / 学号 / 姓名」，且本实验随堂测验全部答对，才可以进仿真台做实验。
//   判定以服务端记录为准（/quiz 判分落盘的那一份 jsonl），因此换浏览器、清缓存、换机器都不影响结论。
//   教师口令与 /board 同一枚：带对令牌的一方直接通行，避免教师被自己设的门禁挡在课上。

public struct GateState {
    public var total: Int64
    public var done: Int64
    public var missing: ArrayList<Int64>
    public init() {
        this.total = 0
        this.done = 0
        this.missing = ArrayList<Int64>()
    }
}

func gateHasId(list: ArrayList<Int64>, qid: Int64): Bool {
    for (x in list) {
        if (x == qid) { return true }
    }
    return false
}

func gateLogged(klass: String, sid: String): Bool {
    if (klass.size == 0 || sid.size == 0) { return false }
    if (klass.size > 96 || sid.size > 32) { return false }
    return !unsafeName(klass) && !unsafeName(sid)
}

// 一个学生一个实验的入口状态：题量取内核题库，答对过的题号取记录文件
public func gateOf(dataDir: String, klass: String, sid: String, exp: String): GateState {
    var gs = GateState()
    let items = quizOf(exp)
    gs.total = Int64(items.size)
    let passed = ArrayList<Int64>()
    if (gateLogged(klass, sid)) {
        let text = readText(dataDir + "/" + klass + "/" + exp + "/" + sid + ".jsonl")
        for (ln in text.split("\n")) {
            if (ln.trimAscii().size == 0) { continue }
            // 只看随堂测验那几行；score > 0 表示这一题答对过（同题重答只算一次）
            if (!ln.contains("\"verdict\":\"quiz\"")) { continue }
            if (numFieldOfLine(ln, "score") <= 0.0) { continue }
            let qid = intFieldOfLine(ln, "qid")
            if (qid > 0 && !gateHasId(passed, qid)) { passed.add(qid) }
        }
    }
    for (q in items) {
        if (gateHasId(passed, q.qid)) {
            gs.done += 1
        } else {
            gs.missing.add(q.qid)
        }
    }
    return gs
}

// 下发给前端的门禁结论：logged（身份是否齐全）、total/done/missing（随堂测验进度）、allow（能否进仿真台）
public func gateJson(dataDir: String, klass: String, sid: String, exp: String, teacher: Bool): String {
    let gs = gateOf(dataDir, klass, sid, exp)
    let logged = gateLogged(klass, sid)
    let allow = teacher || (logged && gs.missing.size == 0)
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"exp\":\"")
    sb.append(jsonEscape(exp))
    sb.append("\",\"logged\":")
    sb.append(if (logged) { "true" } else { "false" })
    sb.append(",\"total\":${gs.total},\"done\":${gs.done},\"missing\":[")
    var i: Int64 = 0
    for (m in gs.missing) {
        if (i > 0) { sb.append(",") }
        sb.append("${m}")
        i += 1
    }
    sb.append("],\"teacher\":")
    sb.append(if (teacher) { "true" } else { "false" })
    sb.append(",\"allow\":")
    sb.append(if (allow) { "true" } else { "false" })
    sb.append("}")
    return sb.toString()
}
