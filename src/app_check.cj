package cjsim

import std.collection.*

// ---------- 课中检查点（M1-4）：GET /check ----------
//   spec §3 M1-4：指定步骤必须满足判据才允许「标记完成」。
//   判据定义在 app_guides.cj（仓颉侧），比较对象是内核 metrics，
//   前端拿不到阈值，只能拿到「通过 / 未通过 + 实测值 + 判据文本」。

// 在结果里按名字取指标；文本型指标（如 ±∞）视为不可比较
func metricOf(r: SimResult, key: String): ?Metric {
    for (m in r.metrics) {
        if (m.k == key) { return Some(m) }
    }
    return None
}

// 返回 (是否通过, 实测值文本, 说明)
func judgeOutcome(r: SimResult, j: JudgeDef): (Bool, String, String) {
    match (metricOf(r, j.metric)) {
        case Some(m) =>
            if (m.t.size > 0) {
                return (false, m.t, "「${j.metric}」当前是文本值，无法与数值判据比较")
            }
            let okLo = if (j.loOn) { m.v >= j.lo - 1.0e-9 } else { true }
            let okHi = if (j.hiOn) { m.v <= j.hi + 1.0e-9 } else { true }
            let ok = okLo && okHi
            if (ok) {
                return (true, fmt3(m.v), "判据满足：${judgeTextOf(j)}")
            }
            var why = ""
            if (!okLo) { why = "低于下界 ${fmt3(j.lo)}" }
            if (!okHi) {
                if (why.size > 0) { why += "、" }
                why += "高于上界 ${fmt3(j.hi)}"
            }
            return (false, fmt3(m.v), "实测 ${fmt3(m.v)} ${why}（判据 ${judgeTextOf(j)}）")
        case None =>
            return (false, "", "本次结果里没有指标「${j.metric}」")
    }
}

// 检查点接口的响应：{"ok":true,"exp":…,"step":n,"pass":true,…}
public func checkStepJson(exp: String, params: Params, step: Int64): String {
    var sb = StringBuilder()
    let g = match (guideOf(exp)) {
        case Some(x) => x
        case None => return "{\"ok\":false,\"error\":\"未知实验：${jsonEscape(exp)}\"}"
    }
    if (step < 1 || step > g.steps.size) {
        return "{\"ok\":false,\"error\":\"步骤超出范围\"}"
    }
    sb.append("{\"ok\":true,\"exp\":\"")
    sb.append(jsonEscape(exp))
    sb.append("\",\"step\":${step}")
    match (judgeOfGuide(g, step)) {
        case Some(j) =>
            let r = runExperiment(exp, params)
            let (pass, actual, msg) = judgeOutcome(r, j)
            sb.append(",\"judged\":true,\"pass\":")
            sb.append(if (pass) { "true" } else { "false" })
            sb.append(",\"judge\":\"")
            sb.append(jsonEscape(judgeTextOf(j)))
            sb.append("\",\"metric\":\"")
            sb.append(jsonEscape(j.metric))
            sb.append("\",\"actual\":\"")
            sb.append(jsonEscape(actual))
            sb.append("\",\"msg\":\"")
            sb.append(jsonEscape(msg))
            sb.append("\"}")
        case None =>
            // 该步没有硬性指标判据：按现象自评，直接放行
            sb.append(",\"judged\":false,\"pass\":true,\"judge\":\"\",\"actual\":\"\"")
            sb.append(",\"msg\":\"本步无指标判据，以图上现象为准\"}")
    }
    return sb.toString()
}
