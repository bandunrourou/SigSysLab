package cjsim

import std.collection.*
import std.convert.*
import std.math.*

// ---------- 请求参数 ----------

public struct Params {
    public var items: ArrayList<(String, String)>
    public init() {
        this.items = ArrayList<(String, String)>()
    }
    public init(query: String) {
        this.items = ArrayList<(String, String)>()
        if (query.size == 0) { return }
        for (pair in query.split("&")) {
            let kv = pair.split("=")
            if (kv.size >= 2) {
                this.items.add((urlDecode(kv[0]), urlDecode(kv[1])))
            } else if (kv.size == 1) {
                this.items.add((urlDecode(kv[0]), ""))
            }
        }
    }
}

public func paramRaw(p: Params, key: String): ?String {
    for (it in p.items) {
        if (it[0] == key) { return Some(it[1]) }
    }
    return None
}

public func pStr(p: Params, key: String, def: String): String {
    match (paramRaw(p, key)) {
        case Some(v) => if (v.size > 0) { return v } else { return def }
        case None => return def
    }
}

public func pNum(p: Params, key: String, def: Float64): Float64 {
    match (paramRaw(p, key)) {
        case Some(v) =>
            match (Float64.tryParse(v)) {
                case Some(x) => return x
                case None => return def
            }
        case None => return def
    }
}

public func pInt(p: Params, key: String, def: Int64): Int64 {
    return Int64(round(pNum(p, key, Float64(def))))
}

public func urlDecode(s: String): String {
    let b = s.toArray()
    let out = Array<Byte>(b.size + 4, repeat: 0)
    var k: Int64 = 0
    var i: Int64 = 0
    while (i < b.size) {
        if (b[i] == 43) {
            out[k] = 32
            k += 1
        } else if (b[i] == 37 && i + 2 < b.size) {
            let h = hexVal(b[i + 1])
            let l = hexVal(b[i + 2])
            if (h >= 0 && l >= 0) {
                out[k] = UInt8(h * 16 + l)
                k += 1
                i += 2
            } else {
                out[k] = b[i]
                k += 1
            }
        } else {
            out[k] = b[i]
            k += 1
        }
        i += 1
    }
    return String.fromUtf8(out[0..k])
}

public func hexVal(c: Byte): Int64 {
    if (c >= 48 && c <= 57) { return Int64(c) - 48 }
    if (c >= 65 && c <= 70) { return Int64(c) - 55 }
    if (c >= 97 && c <= 102) { return Int64(c) - 87 }
    return -1
}

// ---------- 仿真结果模型 ----------

// 量化指标：t 非空时前端直接用文本显示（用于 −∞ / +∞ 这类数值表达不了的边界）
public struct Metric {
    public var k: String
    public var v: Float64
    public var t: String
    public init(k: String, v: Float64, t!: String = "") {
        this.k = k
        this.v = v
        this.t = t
    }
}

public struct Series {
    public var name: String
    public var xs: Array<Float64>
    public var ys: Array<Float64>
    public var style: String   // line | stem | dots | heat | pole | zero | vline | circle
    public var color: String
    public var panel: Int64    // 0=主图, 1=副图
    // 变换域热力图专用字段（style == "heat" 时有效，按图像行序存放）
    public var grid: Array<Float64>
    public var nx: Int64
    public var ny: Int64
    public var gx0: Float64
    public var gx1: Float64
    public var gy0: Float64
    public var gy1: Float64
    public var cap: Float64
    public init(name: String, xs: Array<Float64>, ys: Array<Float64>,
                style: String, color: String, panel: Int64) {
        this.name = name
        this.xs = xs
        this.ys = ys
        this.style = style
        this.color = color
        this.panel = panel
        this.grid = Array<Float64>(0, repeat: 0.0)
        this.nx = 0
        this.ny = 0
        this.gx0 = -1.0
        this.gx1 = 1.0
        this.gy0 = -1.0
        this.gy1 = 1.0
        this.cap = 20.0
    }
}

public struct SimResult {
    public var exp: String
    public var title: String
    public var xlabel: String
    public var ylabel: String
    public var xlabel2: String
    public var ylabel2: String
    public var note: String
    // 理论直流分量（周期波形的周期均值 A·(2·duty−1)；hasDc 为 false 时不下发该字段）
    public var dc: Float64
    public var hasDc: Bool
    public var series: ArrayList<Series>
    public var metrics: ArrayList<Metric>
    public var hints: ArrayList<String>
    // 参数种子与该次仿真实际生效的参数（M1-3：seed 派生扰动后的真实值，随结果下发与提交）
    public var seed: Int64
    public var params: ArrayList<(String, String)>
    public init() {
        this.exp = ""
        this.title = ""
        this.xlabel = "时间 t / s"
        this.ylabel = "幅度"
        this.xlabel2 = "频率 f / Hz"
        this.ylabel2 = "幅度"
        this.note = ""
        this.dc = 0.0
        this.hasDc = false
        this.series = ArrayList<Series>()
        this.metrics = ArrayList<Metric>()
        this.hints = ArrayList<String>()
        this.seed = 0
        this.params = ArrayList<(String, String)>()
    }
}

public func addSeries(r: SimResult, name: String, xs: Array<Float64>,
                      ys: Array<Float64>, style: String, color: String,
                      panel!: Int64 = 0): Unit {
    r.series.add(Series(name, xs, ys, style, color, panel))
}

// 添加一个变换域平面热力图系列（数据由 core_transforms 生成）
public func addHeat(r: SimResult, name: String, f: Field, panel!: Int64 = 1): Unit {
    var s = Series(name, f.xs, f.ys, "heat", "#2563eb", panel)
    s.grid = f.grid
    s.nx = f.nx
    s.ny = f.ny
    s.gx0 = f.gx0
    s.gx1 = f.gx1
    s.gy0 = f.gy0
    s.gy1 = f.gy1
    s.cap = f.cap
    r.series.add(s)
}

// 零极点标记：xs 存实部、ys 存虚部
public func addPoles(r: SimResult, poles: Array<Cx>, panel!: Int64 = 1): Unit {
    if (poles.size == 0) { return }
    let xs = Array<Float64>(poles.size, repeat: 0.0)
    let ys = Array<Float64>(poles.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < poles.size) {
        xs[i] = poles[i].re
        ys[i] = poles[i].im
        i += 1
    }
    addSeries(r, "极点 ×", xs, ys, "pole", "#dc2626", panel: panel)
}

public func addZeros(r: SimResult, zeros: Array<Cx>, panel!: Int64 = 1): Unit {
    if (zeros.size == 0) { return }
    let xs = Array<Float64>(zeros.size, repeat: 0.0)
    let ys = Array<Float64>(zeros.size, repeat: 0.0)
    var i: Int64 = 0
    while (i < zeros.size) {
        xs[i] = zeros[i].re
        ys[i] = zeros[i].im
        i += 1
    }
    addSeries(r, "零点 ○", xs, ys, "zero", "#2563eb", panel: panel)
}

public func addMetric(r: SimResult, key: String, v: Float64): Unit {
    r.metrics.add(Metric(key, v))
}

// 文本型指标：边界为 ±∞ 等无法用数字表达时使用
public func addMetricText(r: SimResult, key: String, text: String): Unit {
    r.metrics.add(Metric(key, 0.0, t: text))
}

public func addHint(r: SimResult, s: String): Unit {
    r.hints.add(s)
}

public func resultToJson(r: SimResult): String {
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"title\":\"")
    sb.append(jsonEscape(r.title))
    sb.append("\",\"xlabel\":\"")
    sb.append(jsonEscape(r.xlabel))
    sb.append("\",\"ylabel\":\"")
    sb.append(jsonEscape(r.ylabel))
    sb.append("\",\"xlabel2\":\"")
    sb.append(jsonEscape(r.xlabel2))
    sb.append("\",\"ylabel2\":\"")
    sb.append(jsonEscape(r.ylabel2))
    sb.append("\",\"note\":\"")
    sb.append(jsonEscape(r.note))
    sb.append("\"")
    if (r.hasDc) {
        sb.append(",\"dc\":")
        sb.append(fmtNum(r.dc))
    }
    sb.append(",\"series\":[")
    var i: Int64 = 0
    while (i < r.series.size) {
        let s = r.series[i]
        if (i > 0) { sb.append(",") }
        sb.append("{\"name\":\"")
        sb.append(jsonEscape(s.name))
        sb.append("\",\"style\":\"")
        sb.append(jsonEscape(s.style))
        sb.append("\",\"color\":\"")
        sb.append(jsonEscape(s.color))
        sb.append("\",\"x\":")
        sb.append(jsonArray(s.xs))
        sb.append(",\"y\":")
        sb.append(jsonArray(s.ys))
        sb.append(",\"panel\":")
        sb.append("${s.panel}")
        if (s.style == "heat") {
            sb.append(",\"grid\":")
            sb.append(jsonArray(s.grid))
            sb.append(",\"nx\":${s.nx}")
            sb.append(",\"ny\":${s.ny}")
            sb.append(",\"gx0\":")
            sb.append(fmtNum(s.gx0))
            sb.append(",\"gx1\":")
            sb.append(fmtNum(s.gx1))
            sb.append(",\"gy0\":")
            sb.append(fmtNum(s.gy0))
            sb.append(",\"gy1\":")
            sb.append(fmtNum(s.gy1))
            sb.append(",\"cap\":")
            sb.append(fmtNum(s.cap))
        }
        sb.append("}")
        i += 1
    }
    sb.append("],\"metrics\":[")
    i = 0
    while (i < r.metrics.size) {
        if (i > 0) { sb.append(",") }
        sb.append("{\"k\":\"")
        sb.append(jsonEscape(r.metrics[i].k))
        sb.append("\",\"v\":")
        sb.append(fmtNum(r.metrics[i].v))
        if (r.metrics[i].t.size > 0) {
            sb.append(",\"t\":\"")
            sb.append(jsonEscape(r.metrics[i].t))
            sb.append("\"")
        }
        sb.append("}")
        i += 1
    }
    sb.append("],\"hints\":")
    sb.append(jsonStringArray(r.hints))
    // 实验指导书随结果一起下发，前端可据此渲染分步引导与说明
    sb.append(",\"guide\":")
    match (guideOf(r.exp)) {
        case Some(g) => sb.append(guideToJson(g))
        case None => sb.append("null")
    }
    // 参数种子与实际生效参数（追加字段，老前端忽略即可）
    sb.append(",\"seed\":")
    sb.append("${r.seed}")
    sb.append(",\"params\":{")
    var pi: Int64 = 0
    for (it in r.params) {
        if (pi > 0) { sb.append(",") }
        sb.append("\"")
        sb.append(jsonEscape(it[0]))
        sb.append("\":\"")
        sb.append(jsonEscape(it[1]))
        sb.append("\"")
        pi += 1
    }
    sb.append("}")
    sb.append("}")
    return sb.toString()
}

public func errorJson(msg: String): String {
    return "{\"ok\":false,\"note\":\"${jsonEscape(msg)}\",\"series\":[],\"metrics\":[],\"hints\":[],\"guide\":null}"
}
