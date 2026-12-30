package cjsim

import std.net.*
import std.fs.*
import std.collection.*
import std.convert.*
import std.env.*

// ---------- 极简 HTTP 服务（仓颉标准库 std.net 实现） ----------

public func contentType(path: String): String {
    if (path.endsWith(".js")) { return "application/javascript; charset=utf-8" }
    if (path.endsWith(".css")) { return "text/css; charset=utf-8" }
    if (path.endsWith(".json")) { return "application/json; charset=utf-8" }
    if (path.endsWith(".webmanifest")) { return "application/manifest+json; charset=utf-8" }
    if (path.endsWith(".svg")) { return "image/svg+xml" }
    if (path.endsWith(".png")) { return "image/png" }
    if (path.endsWith(".ico")) { return "image/x-icon" }
    if (path.endsWith(".html") || path.endsWith(".htm")) { return "text/html; charset=utf-8" }
    return "text/plain; charset=utf-8"
}

public func sendResponse(client: TcpSocket, status: String, ctype: String, body: Array<Byte>): Unit {
    let head = "HTTP/1.1 ${status}\r\nContent-Type: ${ctype}\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Headers: *\r\nCache-Control: no-store\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n"
    client.write(head.toArray())
    if (body.size > 0) { client.write(body) }
}

// 记录落盘目录：可用环境变量 SIGSYSLAB_DATA 覆盖，默认工作目录下的 data/
public func dataDirOf(): String {
    match (getVariable("SIGSYSLAB_DATA")) {
        case Some(v) => if (v.size > 0) { return v } else { return "data" }
        case None => return "data"
    }
}

// 取 "Name: value" 头部的值（头部名按 ASCII 小写比较）
func headerValue(head: String, name: String): String {
    for (ln in head.split("\r\n")) {
        let low = ln.toAsciiLower()
        if (low.startsWith(name)) {
            let raw = ln.toArray()
            if (Int64(raw.size) <= Int64(name.size)) { return "" }
            return String.fromUtf8(raw[name.size..raw.size]).trimAscii()
        }
    }
    return ""
}

func contentLengthOf(head: String): Int64 {
    let v = headerValue(head, "content-length:")
    match (Int64.tryParse(v)) {
        case Some(x) => return x
        case None => return 0
    }
}

// 头部结束位置（\r\n\r\n 的第一个字节下标），未读全返回 -1
func headerEnd(buf: ArrayList<Byte>): Int64 {
    let b = buf.toArray()
    if (Int64(b.size) < 4) { return -1 }
    var i: Int64 = 0
    while (i + 3 < Int64(b.size)) {
        if (b[i] == 13 && b[i + 1] == 10 && b[i + 2] == 13 && b[i + 3] == 10) {
            return i
        }
        i += 1
    }
    return -1
}

public func handleConnection(sock: TcpSocket, webDir: String): Unit {
    try (client = sock) {
        let buf = Array<Byte>(16384, repeat: 0)
        var acc = ArrayList<Byte>()
        var headLen: Int64 = -1
        var need: Int64 = -1
        while (true) {
            let n = client.read(buf)
            if (n <= 0) { break }
            var j = 0
            while (j < n) {
                acc.add(buf[j])
                j += 1
            }
            if (headLen < 0) {
                let idx = headerEnd(acc)
                if (idx >= 0) {
                    headLen = idx + 4
                    let bytes = acc.toArray()
                    let head = String.fromUtf8(bytes[0..headLen])
                    need = headLen + contentLengthOf(head)
                    // 单条提交上限 64 KB，超出直接 413，不读半包
                    if (need - headLen > 65536) {
                        sendResponse(client, "413 Payload Too Large", "application/json; charset=utf-8",
                                     "{\"ok\":false,\"error\":\"请求体超过 64KB\"}".toArray())
                        return
                    }
                }
            }
            if (need >= 0 && Int64(acc.size) >= need) { break }
            if (Int64(acc.size) > 65536 + 8192) {
                sendResponse(client, "413 Payload Too Large", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请求体超过 64KB\"}".toArray())
                return
            }
        }
        if (headLen < 0) { return }
        let all = acc.toArray()
        var req = ""
        try {
            req = String.fromUtf8(all[0..headLen])
        } catch (e: Exception) {
            return
        }
        var body = ""
        if (need > headLen) {
            let end = if (Int64(all.size) < need) { Int64(all.size) } else { need }
            try {
                body = String.fromUtf8(all[headLen..end])
            } catch (e: Exception) {
                body = ""
            }
        }
        let lines = req.split("\r\n")
        if (lines.size == 0) { return }
        let parts = lines[0].split(" ")
        var method = "GET"
        var path = "/"
        if (parts.size >= 1) { method = parts[0] }
        if (parts.size >= 2) { path = parts[1] }
        if (path.size == 0) { path = "/" }

        // 学生提交实验记录（M1-1）
        let routeOnly = path.split("?")[0]
        if (routeOnly == "/submit") {
            if (method != "POST") {
                sendResponse(client, "405 Method Not Allowed", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请用 POST\"}".toArray())
                return
            }
            var ip = "local"
            let fwd = headerValue(req, "x-forwarded-for:")
            if (fwd.size > 0) { ip = fwd }
            let ua = headerValue(req, "user-agent:")
            let (code, out) = submitRecord(body, ip, ua, dataDirOf())
            let status = if (code == 200) { "200 OK" } else if (code == 400) {
                "400 Bad Request"
            } else {
                "500 Internal Server Error"
            }
            sendResponse(client, status, "application/json; charset=utf-8", out.toArray())
            return
        }

        if (path.startsWith("/api")) {
            var query = ""
            let q = path.split("?")
            if (q.size >= 2) { query = q[1] }
            let params = Params(query)
            let exp = pStr(params, "exp", "signal")
            if (exp == "catalog") {
                sendResponse(client, "200 OK", "application/json; charset=utf-8",
                             guideCatalogJson().toArray())
                return
            }
            let result = runExperiment(exp, params)
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         resultToJson(result).toArray())
            return
        }
        let pq = path.split("?")
        if (pq.size >= 2) { path = pq[0] }
        if (path == "/") { path = "/index.html" }
        if (path.contains("..")) {
            sendResponse(client, "403 Forbidden", "text/plain; charset=utf-8",
                         "forbidden".toArray())
            return
        }
        // 优先使用显式指定的外部目录（开发时便于热更新）
        if (webDir.size > 0) {
            try {
                let data = File.readFrom(webDir + path)
                sendResponse(client, "200 OK", contentType(path), data)
                return
            } catch (e: Exception) {}
        }
        // 默认走内嵌资源：单 exe 复制到任意空白电脑即可运行
        var embedded = false
        match (embeddedAsset(path)) {
            case Some(data) =>
                sendResponse(client, "200 OK", contentType(path), data)
                embedded = true
            case None => ()
        }
        if (embedded) { return }
        sendResponse(client, "404 Not Found", "text/plain; charset=utf-8",
                     "404 not found: ${path}".toArray())
    }
}

public func startServer(port: UInt16, webDir: String): Unit {
    try (server = TcpServerSocket(bindAt: port)) {
        server.bind()
        println("仓颉《信号与系统》虚拟仿真系统已启动")
        println("  实验服务: http://127.0.0.1:${port}/")
        println("  仿真接口: http://127.0.0.1:${port}/api?exp=fourier&f=5&n=512")
        if (webDir.size > 0) {
            println("  静态目录: ${webDir}（优先，未命中则用内嵌资源）")
        } else {
            println("  前端资源: 已内嵌于 exe，无需 web 目录")
        }
        while (true) {
            let c = server.accept()
            spawn { handleConnection(c, webDir) }
        }
    }
}
