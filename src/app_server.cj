package cjsim

import std.net.*
import std.fs.*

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

public func handleConnection(sock: TcpSocket, webDir: String): Unit {
    try (client = sock) {
        let buf = Array<Byte>(16384, repeat: 0)
        let n = client.read(buf)
        if (n <= 0) { return }
        var req = ""
        try {
            req = String.fromUtf8(buf[0..n])
        } catch (e: Exception) {
            return
        }
        let lines = req.split("\r\n")
        if (lines.size == 0) { return }
        let parts = lines[0].split(" ")
        var path = "/"
        if (parts.size >= 2) { path = parts[1] }
        if (path.size == 0) { path = "/" }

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
