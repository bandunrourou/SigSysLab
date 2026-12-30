package cjsim

import std.collection.*
import std.convert.*
import std.fs.*
import std.time.*

// ---------- 实验记录（M1-1）：POST /submit 的解析、校验与落盘 ----------
//   spec §4.2 / §5：只追加不改写；坏 JSON 返回 400 且服务不崩；
//   落盘失败返回 500 但不中断服务。

public struct RecordSubmit {
    public var sid: String
    public var name: String
    public var klass: String
    public var exp: String
    public var seed: Int64
    public var step: Int64
    public var params: ArrayList<(String, String)>
    public var metrics: ArrayList<(String, Float64)>
    public var verdict: String
    public var ts: String
    public init() {
        this.sid = ""
        this.name = ""
        this.klass = ""
        this.exp = ""
        this.seed = 0
        this.step = 0
        this.params = ArrayList<(String, String)>()
        this.metrics = ArrayList<(String, Float64)>()
        this.verdict = ""
        this.ts = ""
    }
}

// ---------- 极简 JSON 扫描器（只解析本接口需要的形状，零依赖） ----------
class JsonScan {
    var b: Array<Byte>
    var i: Int64
    init(text: String) {
        this.b = text.toArray()
        this.i = 0
    }
    func peek(): Int64 {
        if (i >= b.size) { return -1 }
        return Int64(b[i])
    }
    func ws(): Unit {
        while (i < b.size) {
            let c = Int64(b[i])
            if (c == 32 || c == 9 || c == 10 || c == 13) {
                i += 1
            } else {
                return
            }
        }
    }
    func expect(c: Int64): Bool {
        ws()
        if (peek() != c) { return false }
        i += 1
        return true
    }
    func hex4(): Int64 {
        var v: Int64 = 0
        var k: Int64 = 0
        while (k < 4 && i < b.size) {
            let c = Int64(b[i])
            var d: Int64 = -1
            if (c >= 48 && c <= 57) { d = c - 48 }
            if (c >= 65 && c <= 70) { d = c - 55 }
            if (c >= 97 && c <= 102) { d = c - 87 }
            if (d < 0) { return -1 }
            v = v * 16 + d
            i += 1
            k += 1
        }
        return v
    }
    // 读取一个字符串字面量（支持 \" \\ \/ \b \f \n \r \t \uXXXX）
    func str(): String {
        if (!expect(34)) { throw Exception("json: expect string") }
        let out = ArrayList<Byte>()
        while (i < b.size) {
            let c = b[i]
            if (c == 34) {
                i += 1
                return String.fromUtf8(out.toArray())
            }
            if (c == 92) {
                i += 1
                if (i >= b.size) { break }
                let e = b[i]
                i += 1
                if (e == 110) {
                    out.add(10)
                } else if (e == 116) {
                    out.add(9)
                } else if (e == 114) {
                    out.add(13)
                } else if (e == 98) {
                    out.add(8)
                } else if (e == 102) {
                    out.add(12)
                } else if (e == 117) {
                    var cp = hex4()
                    if (cp < 0) { throw Exception("json: bad \\u") }
                    // 代理对合成
                    if (cp >= 55296 && cp <= 56319 && i + 5 < b.size && b[i] == 92 && b[i + 1] == 117) {
                        i += 2
                        let lo = hex4()
                        if (lo >= 56320 && lo <= 57343) {
                            cp = 65536 + (cp - 55296) * 1024 + (lo - 56320)
                        }
                    }
                    appendUtf8(out, cp)
                } else {
                    out.add(e)
                }
            } else {
                out.add(c)
                i += 1
            }
        }
        throw Exception("json: unterminated string")
    }
    // 读一个标量（数字 / true / false / null）的原文
    func lit(): String {
        ws()
        let start = i
        while (i < b.size) {
            let c = Int64(b[i])
            if (c == 44 || c == 125 || c == 93 || c == 32 || c == 9 || c == 10 || c == 13) { break }
            i += 1
        }
        return String.fromUtf8(b[start..i])
    }
    // 整体跳过一个任意值
    func skip(): Unit {
        ws()
        let c = peek()
        if (c == 34) {
            str()
            return
        }
        if (c == 123) {
            i += 1
            ws()
            if (peek() == 125) {
                i += 1
                return
            }
            while (true) {
                ws()
                str()
                ws()
                if (!expect(58)) { throw Exception("json: expect ':'") }
                skip()
                ws()
                if (peek() == 44) {
                    i += 1
                } else {
                    break
                }
            }
            ws()
            if (!expect(125)) { throw Exception("json: expect '}'") }
            return
        }
        if (c == 91) {
            i += 1
            ws()
            if (peek() == 93) {
                i += 1
                return
            }
            while (true) {
                skip()
                ws()
                if (peek() == 44) {
                    i += 1
                } else {
                    break
                }
            }
            ws()
            if (!expect(93)) { throw Exception("json: expect ']'") }
            return
        }
        lit()
    }
    // params 里的一层标量值 → 文本
    func scalar(): String {
        ws()
        let c = peek()
        if (c == 34) { return str() }
        if (c == 123 || c == 91) {
            skip()
            return ""
        }
        return lit()
    }
}

func appendUtf8(out: ArrayList<Byte>, cp: Int64): Unit {
    let rb = String(Rune(UInt32(cp))).toArray()
    for (b in rb) {
        out.add(b)
    }
}

// ---------- 解析请求体 ----------
public func parseRecord(body: String): RecordSubmit {
    let sc = JsonScan(body)
    var rec = RecordSubmit()
    sc.ws()
    if (!sc.expect(123)) { throw Exception("json: expect object") }
    sc.ws()
    if (sc.peek() == 125) { throw Exception("empty") }
    while (true) {
        sc.ws()
        let key = sc.str()
        sc.ws()
        if (!sc.expect(58)) { throw Exception("json: expect ':'") }
        if (key == "sid") {
            rec.sid = sc.str()
        } else if (key == "name") {
            rec.name = sc.str()
        } else if (key == "class") {
            rec.klass = sc.str()
        } else if (key == "exp") {
            rec.exp = sc.str()
        } else if (key == "verdict") {
            rec.verdict = sc.str()
        } else if (key == "ts") {
            rec.ts = sc.str()
        } else if (key == "seed") {
            let v = sc.lit()
            match (Int64.tryParse(v)) {
                case Some(x) => rec.seed = x
                case None => rec.seed = -1
            }
        } else if (key == "step") {
            let v = sc.lit()
            match (Int64.tryParse(v)) {
                case Some(x) => rec.step = x
                case None => rec.step = -1
            }
        } else if (key == "params") {
            sc.ws()
            if (!sc.expect(123)) { throw Exception("json: params 必须是对象") }
            sc.ws()
            if (sc.peek() == 125) {
                sc.i += 1
            } else {
                while (true) {
                    sc.ws()
                    let pk = sc.str()
                    sc.ws()
                    if (!sc.expect(58)) { throw Exception("json: expect ':'") }
                    let pv = sc.scalar()
                    if (pv.size > 0) { rec.params.add((pk, pv)) }
                    sc.ws()
                    if (sc.peek() == 44) {
                        sc.i += 1
                    } else {
                        break
                    }
                }
                sc.ws()
                if (!sc.expect(125)) { throw Exception("json: expect '}'") }
            }
        } else if (key == "metrics") {
            sc.ws()
            if (!sc.expect(91)) { throw Exception("json: metrics 必须是数组") }
            sc.ws()
            if (sc.peek() == 93) {
                sc.i += 1
            } else {
                while (true) {
                    sc.ws()
                    var mk = ""
                    var mv = 0.0
                    if (sc.expect(123)) {
                        sc.ws()
                        if (sc.peek() == 125) {
                            sc.i += 1
                        } else {
                            while (true) {
                                sc.ws()
                                let f = sc.str()
                                sc.ws()
                                if (!sc.expect(58)) { throw Exception("json: expect ':'") }
                                if (f == "k") {
                                    mk = sc.str()
                                } else if (f == "v") {
                                    let v = sc.lit()
                                    match (Float64.tryParse(v)) {
                                        case Some(x) => mv = x
                                        case None => mv = 0.0
                                    }
                                } else {
                                    sc.skip()
                                }
                                sc.ws()
                                if (sc.peek() == 44) {
                                    sc.i += 1
                                } else {
                                    break
                                }
                            }
                            sc.ws()
                            if (!sc.expect(125)) { throw Exception("json: expect '}'") }
                        }
                    } else {
                        sc.skip()
                    }
                    if (mk.size > 0) { rec.metrics.add((mk, mv)) }
                    sc.ws()
                    if (sc.peek() == 44) {
                        sc.i += 1
                    } else {
                        break
                    }
                }
                sc.ws()
                if (!sc.expect(93)) { throw Exception("json: expect ']'") }
            }
        } else {
            sc.skip()
        }
        sc.ws()
        if (sc.peek() == 44) {
            sc.i += 1
        } else {
            break
        }
    }
    sc.ws()
    if (!sc.expect(125)) { throw Exception("json: expect '}'") }
    return rec
}

// ---------- 校验 ----------
func unsafeName(s: String): Bool {
    for (b in s.toArray()) {
        let c = Int64(b)
        if (c < 32) { return true }
        if (c == 47 || c == 92 || c == 58 || c == 42 || c == 63 || c == 34 || c == 60 || c == 62 || c == 124) {
            return true
        }
    }
    if (s.contains("..")) { return true }
    return false
}

func expKnown(key: String): Bool {
    for (name in experimentNames()) {
        if (name == key) { return true }
    }
    return false
}

// 返回空串表示通过，否则返回出错字段名
public func validateRecord(rec: RecordSubmit): String {
    if (rec.sid.size == 0 || rec.sid.size > 32 || unsafeName(rec.sid)) { return "sid" }
    if (rec.name.size == 0 || rec.name.size > 96) { return "name" }
    if (rec.klass.size == 0 || rec.klass.size > 96 || unsafeName(rec.klass)) { return "class" }
    if (!expKnown(rec.exp)) { return "exp" }
    if (rec.seed < 0) { return "seed" }
    if (rec.step < 1 || rec.step > 99) { return "step" }
    if (rec.verdict != "pass" && rec.verdict != "fail" && rec.verdict != "skip") { return "verdict" }
    return ""
}

// ---------- 序列化一行 ----------
func recordLine(rec: RecordSubmit, ip: String, ua: String, recv: String): String {
    var sb = StringBuilder()
    sb.append("{\"sid\":\"")
    sb.append(jsonEscape(rec.sid))
    sb.append("\",\"name\":\"")
    sb.append(jsonEscape(rec.name))
    sb.append("\",\"class\":\"")
    sb.append(jsonEscape(rec.klass))
    sb.append("\",\"exp\":\"")
    sb.append(jsonEscape(rec.exp))
    sb.append("\",\"seed\":")
    sb.append("${rec.seed}")
    sb.append(",\"step\":")
    sb.append("${rec.step}")
    sb.append(",\"params\":{")
    var i: Int64 = 0
    for (it in rec.params) {
        if (i > 0) { sb.append(",") }
        sb.append("\"")
        sb.append(jsonEscape(it[0]))
        sb.append("\":\"")
        sb.append(jsonEscape(it[1]))
        sb.append("\"")
        i += 1
    }
    sb.append("},\"metrics\":[")
    i = 0
    for (m in rec.metrics) {
        if (i > 0) { sb.append(",") }
        sb.append("{\"k\":\"")
        sb.append(jsonEscape(m[0]))
        sb.append("\",\"v\":")
        sb.append(fmt3(m[1]))
        sb.append("}")
        i += 1
    }
    sb.append("],\"verdict\":\"")
    sb.append(jsonEscape(rec.verdict))
    sb.append("\",\"ts\":\"")
    sb.append(jsonEscape(if (rec.ts.size > 0) { rec.ts } else { recv }))
    sb.append("\",\"recv\":\"")
    sb.append(jsonEscape(recv))
    sb.append("\",\"ip\":\"")
    sb.append(jsonEscape(ip))
    sb.append("\",\"ua\":\"")
    sb.append(jsonEscape(ua))
    sb.append("\"}\n")
    return sb.toString()
}

// UA 截断到 120 字节且不切断 UTF-8 字符
public func truncUtf8(s: String, maxBytes: Int64): String {
    let b = s.toArray()
    if (Int64(b.size) <= maxBytes) { return s }
    var cut = maxBytes
    while (cut > 0 && (Int64(b[cut]) & 192) == 128) {
        cut -= 1
    }
    return String.fromUtf8(b[0..cut])
}

// ---------- 落盘：data/<班级>/<exp>/<学号>.jsonl ----------
// 返回 (HTTP 状态码, 响应 JSON)
public func submitRecord(body: String, ip: String, ua: String, dataDir: String): (Int64, String) {
    var rec: RecordSubmit
    try {
        rec = parseRecord(body)
    } catch (e: Exception) {
        return (400, "{\"ok\":false,\"error\":\"JSON 非法\"}")
    }
    let bad = validateRecord(rec)
    if (bad.size > 0) {
        return (400, "{\"ok\":false,\"error\":\"${bad} 非法\"}")
    }
    let recv = DateTime.now().toString()
    let line = recordLine(rec, ip, truncUtf8(ua, 120), recv)
    let dir = dataDir + "/" + rec.klass + "/" + rec.exp
    let path = dir + "/" + rec.sid + ".jsonl"
    try {
        try {
            Directory.create(dir, recursive: true)
        } catch (e2: Exception) {}
        File.appendTo(path, line.toArray())
    } catch (e: Exception) {
        return (500, "{\"ok\":false,\"error\":\"落盘失败：${jsonEscape(truncUtf8(e.toString(), 200))}\"}")
    }
    return (200, "{\"ok\":true,\"saved\":1,\"path\":\"${jsonEscape(dataDir)}/${jsonEscape(rec.klass)}/${jsonEscape(rec.exp)}/${jsonEscape(rec.sid)}.jsonl\"}")
}
