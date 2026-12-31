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

// cors 为空串时不发 CORS 头（同源请求本来不需要）；只有本机/私有网段 Origin 会被反射
public func sendResponse(client: TcpSocket, status: String, ctype: String, body: Array<Byte>,
                         cors!: String = "", extraHead!: String = ""): Unit {
    var head = "HTTP/1.1 ${status}\r\nContent-Type: ${ctype}\r\n"
    if (cors.size > 0) {
        head += "Access-Control-Allow-Origin: ${cors}\r\nAccess-Control-Allow-Headers: Content-Type, X-SigSysLab-Token\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
    }
    if (extraHead.size > 0) { head += extraHead }
    head += "Cache-Control: no-store\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n"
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

public func handleConnection(sock: TcpSocket, webDir: String, lanIp: String, port: UInt16,
                             token: String): Unit {
    try (client = sock) {
        let buf = Array<Byte>(16384, repeat: 0)
        var acc = ArrayList<Byte>()
        var headLen: Int64 = -1
        var need: Int64 = -1
        var limit: Int64 = 65536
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
                    // 截图上传放宽到 4 MB；其余接口（/submit、/quiz）仍是 64 KB
                    let hint = head.split("\r\n")[0]
                    if (hint.contains("/shot")) { limit = 4194304 }
                    if (need - headLen > limit) {
                        sendResponse(client, "413 Payload Too Large", "application/json; charset=utf-8",
                                     "{\"ok\":false,\"error\":\"请求体超过上限\"}".toArray())
                        return
                    }
                }
            }
            if (need >= 0 && Int64(acc.size) >= need) { break }
            if (Int64(acc.size) > limit + 8192) {
                sendResponse(client, "413 Payload Too Large", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请求体超过上限\"}".toArray())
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
        var bodyBytes = Array<Byte>(0, repeat: UInt8(0))
        if (need > headLen) {
            let end = if (Int64(all.size) < need) { Int64(all.size) } else { need }
            bodyBytes = all[headLen..end]
            try {
                body = String.fromUtf8(bodyBytes)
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
        let cors = corsFor(headerValue(req, "origin:"))

        // CORS 预检（M1-6）：必须排在所有路由之前，否则 /board 的口令校验会先把它挡成 403
        if (method == "OPTIONS") {
            if (cors.size > 0) {
                sendResponse(client, "204 No Content", "text/plain; charset=utf-8",
                             Array<Byte>(0, repeat: UInt8(0)), cors: cors)
            } else {
                sendResponse(client, "403 Forbidden", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"跨域来源未授权\"}".toArray())
            }
            return
        }

        if (routeOnly == "/submit") {
            if (method != "POST") {
                sendResponse(client, "405 Method Not Allowed", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请用 POST\"}".toArray(), cors: cors)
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
            sendResponse(client, status, "application/json; charset=utf-8", out.toArray(), cors: cors)
            return
        }

        // 课中检查点（M1-4）：判据在仓颉侧，前端只拿结论
        if (routeOnly == "/check") {
            var cq = ""
            let cparts = path.split("?")
            if (cparts.size >= 2) { cq = cparts[1] }
            let cparams = Params(cq)
            let cexp = pStr(cparams, "exp", "signal")
            let cstep = pInt(cparams, "step", 0)
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         checkStepJson(cexp, cparams, cstep).toArray(), cors: cors)
            return
        }

        // 局域网访问信息（M1-6）
        if (routeOnly == "/netinfo") {
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         lanInfoJson(port, lanIp).toArray(), cors: cors)
            return
        }

        // 评分口径（M2-2）：单一事实源 rubric.json，前端与教师端都读这一份
        if (routeOnly == "/rubric") {
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         rubricSummaryJson(loadRubric()).toArray(), cors: cors)
            return
        }

        // 可判分题库（M2-1）：GET 取题（不含答案），POST 交卷
        if (routeOnly == "/quiz") {
            var qq = ""
            let qparts = path.split("?")
            if (qparts.size >= 2) { qq = qparts[1] }
            if (method == "GET") {
                let qexp = pStr(Params(qq), "exp", "signal")
                sendResponse(client, "200 OK", "application/json; charset=utf-8",
                             quizPublicJson(qexp).toArray(), cors: cors)
                return
            }
            if (method != "POST") {
                sendResponse(client, "405 Method Not Allowed", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请用 GET 或 POST\"}".toArray(), cors: cors)
                return
            }
            var qip = "local"
            let qfwd = headerValue(req, "x-forwarded-for:")
            if (qfwd.size > 0) { qip = qfwd }
            let (code, out) = submitQuiz(body, qip, headerValue(req, "user-agent:"), dataDirOf())
            let status = if (code == 200) { "200 OK" } else if (code == 400) {
                "400 Bad Request"
            } else {
                "500 Internal Server Error"
            }
            sendResponse(client, status, "application/json; charset=utf-8", out.toArray(), cors: cors)
            return
        }

        // 入口门禁（M2-5）：GET /gate?class=&exp=&sid=[&token=] → 登录 + 随堂测验是否齐全
        if (routeOnly == "/gate") {
            var gq = ""
            let gparts = path.split("?")
            if (gparts.size >= 2) { gq = gparts[1] }
            let gp = Params(gq)
            let gexp = pStr(gp, "exp", "signal")
            if (!expKnown(gexp)) {
                sendResponse(client, "400 Bad Request", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"exp 非法\"}".toArray(), cors: cors)
                return
            }
            let gklass = pStr(gp, "class", "")
            let gsid = pStr(gp, "sid", "")
            var gtk = pStr(gp, "token", "")
            if (gtk.size == 0) { gtk = headerValue(req, "x-sigsyslab-token:") }
            let gteacher = gtk.size > 0 && gtk == token
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         gateJson(dataDirOf(), gklass, gsid, gexp, gteacher).toArray(), cors: cors)
            return
        }

        // 截图上传（M2-3）：POST /shot?class=&exp=&sid=&step=，body 为 PNG 原始字节
        if (routeOnly == "/shot") {
            if (method != "POST") {
                sendResponse(client, "405 Method Not Allowed", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"请用 POST\"}".toArray(), cors: cors)
                return
            }
            var sq = ""
            let sparts = path.split("?")
            if (sparts.size >= 2) { sq = sparts[1] }
            let (code, out) = saveShot(Params(sq), bodyBytes, dataDirOf())
            let status = if (code == 200) { "200 OK" } else if (code == 400) {
                "400 Bad Request"
            } else {
                "500 Internal Server Error"
            }
            sendResponse(client, status, "application/json; charset=utf-8", out.toArray(), cors: cors)
            return
        }

        // 教师看板与导出（M1-5）：需要教师口令（?token= 或 X-SigSysLab-Token 头）
        if (routeOnly == "/board" || routeOnly == "/export.csv" || routeOnly == "/report"
            || routeOnly == "/archive.zip") {
            var bq = ""
            let bparts = path.split("?")
            if (bparts.size >= 2) { bq = bparts[1] }
            let bp = Params(bq)
            var tk = pStr(bp, "token", "")
            if (tk.size == 0) { tk = headerValue(req, "x-sigsyslab-token:") }
            if (tk != token) {
                sendResponse(client, "403 Forbidden", "application/json; charset=utf-8",
                             "{\"ok\":false,\"error\":\"教师口令不正确\"}".toArray(), cors: cors)
                return
            }
            let klass = pStr(bp, "class", "")
            let bexp = pStr(bp, "exp", "")
            if (routeOnly == "/board") {
                sendResponse(client, "200 OK", "application/json; charset=utf-8",
                             boardJson(dataDirOf(), klass, bexp).toArray(), cors: cors)
            } else if (routeOnly == "/export.csv") {
                sendResponse(client, "200 OK", "text/csv; charset=utf-8",
                             boardCsv(dataDirOf(), klass, bexp), cors: cors)
            } else if (routeOnly == "/report") {
                // 个人报告（M2-3）：返回 docx 原始字节
                let sid = pStr(bp, "sid", "")
                if (sid.size == 0 || unsafeName(sid) || !expKnown(bexp)) {
                    sendResponse(client, "400 Bad Request", "application/json; charset=utf-8",
                                 "{\"ok\":false,\"error\":\"需要 class / exp / sid\"}".toArray(), cors: cors)
                    return
                }
                let rep = buildReportDocx(dataDirOf(), klass, bexp, sid, pStr(bp, "name", ""), true)
                if (!rep.ok) {
                    sendResponse(client, "404 Not Found", "application/json; charset=utf-8",
                                 "{\"ok\":false,\"error\":\"${jsonEscape(rep.err)}\"}".toArray(), cors: cors)
                    return
                }
                let fname = "SigSysLab-" + sid + "-report.docx"
                sendResponse(client, "200 OK",
                             "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                             rep.bytes, cors: cors,
                             extraHead: "Content-Disposition: inline; filename=\"${fname}\"\r\n")
            } else {
                // 归档（M2-4）：全班 zip
                if (klass.size == 0 || !expKnown(bexp)) {
                    sendResponse(client, "400 Bad Request", "application/json; charset=utf-8",
                                 "{\"ok\":false,\"error\":\"需要 class / exp\"}".toArray(), cors: cors)
                    return
                }
                let zip = buildArchive(dataDirOf(), klass, bexp)
                sendResponse(client, "200 OK", "application/zip", zip, cors: cors,
                             extraHead: "Content-Disposition: attachment; filename=\"SigSysLab-${klass}-${bexp}.zip\"\r\n")
            }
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
                             guideCatalogJson().toArray(), cors: cors)
                return
            }
            let result = runExperiment(exp, params)
            sendResponse(client, "200 OK", "application/json; charset=utf-8",
                         resultToJson(result).toArray(), cors: cors)
            return
        }
        let pq = path.split("?")
        if (pq.size >= 2) { path = pq[0] }
        if (path == "/") { path = "/index.html" }
        if (path.contains("..")) {
            sendResponse(client, "403 Forbidden", "text/plain; charset=utf-8",
                         "forbidden".toArray(), cors: cors)
            return
        }
        // 优先使用显式指定的外部目录（开发时便于热更新）
        if (webDir.size > 0) {
            try {
                let data = File.readFrom(webDir + path)
                sendResponse(client, "200 OK", contentType(path), data, cors: cors)
                return
            } catch (e: Exception) {}
        }
        // 默认走内嵌资源：单 exe 复制到任意空白电脑即可运行
        var embedded = false
        match (embeddedAsset(path)) {
            case Some(data) =>
                sendResponse(client, "200 OK", contentType(path), data, cors: cors)
                embedded = true
            case None => ()
        }
        if (embedded) { return }
        sendResponse(client, "404 Not Found", "text/plain; charset=utf-8",
                     "404 not found: ${path}".toArray())
    }
}

public func startServer(port: UInt16, webDir: String): Unit {    try (server = TcpServerSocket(bindAt: port)) {
        server.bind()
        let lanIp = detectLanIp()
        let token = teacherToken()
        println("仓颉《信号与系统》虚拟仿真系统已启动")
        println("  实验服务: http://127.0.0.1:${port}/")
        if (lanIp.size > 0) {
            println("  学生访问: http://${lanIp}:${port}/（局域网内学生机打开此地址；可在 启动.bat 用 set SIGSYSLAB_LAN= 覆盖）")
        }
        println("  仿真接口: http://127.0.0.1:${port}/api?exp=fourier&f=5&n=512")
        println("  教师看板: http://127.0.0.1:${port}/?page=teacher&token=${token}")
        if (webDir.size > 0) {
            println("  静态目录: ${webDir}（优先，未命中则用内嵌资源）")
        } else {
            println("  前端资源: 已内嵌于 exe，无需 web 目录")
        }
        while (true) {
            let c = server.accept()
            spawn { handleConnection(c, webDir, lanIp, port, token) }
        }
    }
}
