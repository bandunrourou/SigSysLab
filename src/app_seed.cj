package cjsim

import std.collection.*
import std.convert.*

// ---------- 参数种子（M1-3）：可复现的个体化参数扰动 ----------
//   spec §6：h = FNV-1a(seed + exp)；扰动只作用于连续量，范围 ≤ ±3%；
//   派生后的实际参数回写到 params 一起下发与提交，教师复核看到的是真实值。

// FNV-1a 32 位（用 Int64 承载，不会溢出）：同一字符串在任何平台结果一致
public func fnv1a32(s: String): Int64 {
    var h: Int64 = 2166136261
    for (b in s.toArray()) {
        h = h ^ Int64(b)
        h = (h * 16777619) % 4294967296
    }
    return h
}

// 单个参数的扰动系数：落在 [-0.03, +0.03]
public func seedDelta(seed: Int64, exp: String, key: String): Float64 {
    let h = fnv1a32("${seed}|${exp}|${key}")
    let q = (h / 7) % 61
    return (Float64(q) - 30.0) / 1000.0
}

// 允许被扰动的连续量：频率、幅度、时延、衰减系数、阻尼、初值。
// duty / N / n / fs 等直接决定判据的参数一律不动，避免把判据搅乱。
public func seedPerturbable(key: String): Bool {
    if (key == "freq" || key == "f0" || key == "f" || key == "fm" || key == "fc") { return true }
    if (key == "amp" || key == "a" || key == "alpha" || key == "decay") { return true }
    if (key == "tau" || key == "phase" || key == "mu" || key == "zeta") { return true }
    if (key == "x10" || key == "x20" || key == "shift" || key == "delay") { return true }
    if (key == "b" || key == "a0" || key == "a1" || key == "b0" || key == "b1") { return true }
    return false
}

// 允许被扰动 1 档的离散量（spec §6：扰动不超过参数步长的 1 档）
public func seedStepwise(key: String): Bool {
    return key == "K"
}

// 按 seed 派生一份实际生效的参数（seed == 0 时原样返回，等价于不启用）
// 连续量最多扰动 2 个（够防抄，又不会让控件与指标差异太多），离散量只挪 1 档
public func applySeed(exp: String, p: Params, seed: Int64): Params {
    var out = Params()
    var nCont: Int64 = 0
    for (it in p.items) {
        let k = it[0]
        var v = it[1]
        if (seed != 0 && seedPerturbable(k) && nCont < 2) {
            match (Float64.tryParse(v)) {
                case Some(x) =>
                    if (x > 1.0e-9 || x < -1.0e-9) {
                        v = fmt3(x * (1.0 + seedDelta(seed, exp, k)))
                        nCont += 1
                    }
                case None => ()
            }
        } else if (seed != 0 && seedStepwise(k)) {
            // 离散量只挪 1 档，方向由种子决定（同一学号恒定）
            match (Int64.tryParse(v)) {
                case Some(x) =>
                    let dir: Int64 = if (fnv1a32("${seed}|${exp}|${k}") % 2 == 0) { 1 } else { -1 }
                    var nv = x + dir
                    if (nv < 1) { nv = 1 }
                    v = "${nv}"
                case None => ()
            }
        }
        out.items.add((k, v))
    }
    return out
}

// 学号 → 种子：纯数字直接取，非数字按 FNV-1a 折算（与前端同一算法）
public func seedOfSid(sid: String): Int64 {
    match (Int64.tryParse(sid)) {
        case Some(v) => return v
        case None => return fnv1a32(sid) % 100000000
    }
}
