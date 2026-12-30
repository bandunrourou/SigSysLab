package cjsim

import std.env.*
import std.process.*

// ---------- 局域网与访问控制（M1-6） ----------
//   1) 取本机局域网 IPv4，给教师机+学生机场景显示「学生访问地址」
//   2) CORS 由 * 改为受控：只反射本机与私有网段的 Origin

func isPrivateIp(ip: String): Bool {
    let parts = ip.split(".")
    if (parts.size != 4) { return false }
    var a: Int64 = -1
    var b: Int64 = -1
    match (digitsOf(parts[0])) {
        case Some(x) => a = x
        case None => return false
    }
    match (digitsOf(parts[1])) {
        case Some(y) => b = y
        case None => return false
    }
    if (a == 10) { return true }
    if (a == 192 && b == 168) { return true }
    if (a == 172 && b >= 16 && b <= 31) { return true }
    return false
}

// 纯十进制数字串 → 整数（超过 4 位视为非法）
func digitsOf(s: String): ?Int64 {
    if (s.size == 0 || s.size > 4) { return None }
    var v: Int64 = 0
    for (c in s.toArray()) {
        let d = Int64(c)
        if (d < 48 || d > 57) { return None }
        v = v * 10 + (d - 48)
    }
    return Some(v)
}

// 从原始字节流里挑出第一个私有网段 IPv4
// （直接扫字节，不依赖控制台代码页：中文 Windows 的 ipconfig 输出是 GBK）
func pickPrivateIpBytes(b: Array<UInt8>): String {
    let n = Int64(b.size)
    var i: Int64 = 0
    while (i < n) {
        let c = Int64(b[i])
        if (c < 48 || c > 57) {
            i += 1
            continue
        }
        let start = i
        var dots: Int64 = 0
        while (i < n) {
            let d = Int64(b[i])
            if ((d >= 48 && d <= 57) || d == 46) {
                if (d == 46) { dots += 1 }
                i += 1
            } else {
                break
            }
        }
        if (dots != 3) { continue }
        let ip = String.fromUtf8(b[start..i])
        if (ip.startsWith("127.") || ip.startsWith("169.254.")) { continue }
        if (isPrivateIp(ip)) { return ip }
    }
    return ""
}

// 优先环境变量 SIGSYSLAB_LAN，其次读 ipconfig 的第一个私有网段地址
public func detectLanIp(): String {
    match (getVariable("SIGSYSLAB_LAN")) {
        case Some(v) => if (v.size > 0) { return v.trimAscii() }
        case None => ()
    }
    try {
        let (code, out, _) = executeWithOutput("ipconfig", Array<String>())
        if (code == 0) { return pickPrivateIpBytes(out) }
    } catch (e: Exception) {}
    return ""
}

public func teacherToken(): String {
    match (getVariable("SIGSYSLAB_TOKEN")) {
        case Some(v) => if (v.size > 0) { return v.trimAscii() } else { return "teacher" }
        case None => return "teacher"
    }
}

public func lanInfoJson(port: UInt16, lanIp: String): String {
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"port\":${port},\"lan\":\"")
    sb.append(jsonEscape(lanIp))
    sb.append("\",\"urls\":[\"http://127.0.0.1:${port}/\"")
    if (lanIp.size > 0) {
        sb.append(",\"http://${jsonEscape(lanIp)}:${port}/\"")
    }
    sb.append("]}")
    return sb.toString()
}

// 私有网段 / 本机 Origin 才反射，其余不给 CORS 头
public func corsFor(origin: String): String {
    if (origin.size == 0) { return "" }
    var host = origin
    let s = host.indexOf("://")
    match (s) {
        case Some(x) => host = String.fromUtf8(host.toArray()[x + 3..host.toArray().size])
        case None => ()
    }
    // 去掉端口
    let c = host.indexOf(":")
    match (c) {
        case Some(x) => host = String.fromUtf8(host.toArray()[0..x])
        case None => ()
    }
    if (host == "localhost" || host == "127.0.0.1" || host == "[::1]" || host == "::1") { return origin }
    if (isPrivateIp(host)) { return origin }
    return ""
}
