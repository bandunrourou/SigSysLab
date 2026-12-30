package cjsim

import std.collection.*
import std.fs.*
import std.convert.*

// ---------- 截图上传（M2-3 / M2-4）：POST /shot ----------
//   spec §8：报告截图口径 1440×900 PNG；学生端在仿真台点「采集截图」，
//   前端把画布合成成 1440×900 PNG 后原样上传，服务端只校验 PNG 头与大小，不做二次编码。
//   落盘位置：data/<班级>/<exp>/<学号>/shot-<step>.png（与 jsonl 同目录，便于整班归档）。

public func shotPathOf(dataDir: String, klass: String, exp: String, sid: String, step: Int64): String {
    return dataDir + "/" + klass + "/" + exp + "/" + sid + "/shot-${step}.png"
}

func pngSignatureOk(b: Array<Byte>): Bool {
    if (Int64(b.size) < 8) { return false }
    if (b[0] != 137 || b[1] != 80 || b[2] != 78 || b[3] != 71) { return false }
    if (b[4] != 13 || b[5] != 10 || b[6] != 26 || b[7] != 10) { return false }
    return true
}

public func saveShot(p: Params, body: Array<Byte>, dataDir: String): (Int64, String) {
    let klass = pStr(p, "class", "")
    let sid = pStr(p, "sid", "")
    let exp = pStr(p, "exp", "")
    let step = pInt(p, "step", 0)
    if (klass.size == 0 || klass.size > 96 || unsafeName(klass)) {
        return (400, "{\"ok\":false,\"error\":\"class 非法\"}")
    }
    if (sid.size == 0 || sid.size > 32 || unsafeName(sid)) {
        return (400, "{\"ok\":false,\"error\":\"sid 非法\"}")
    }
    if (!expKnown(exp)) { return (400, "{\"ok\":false,\"error\":\"exp 非法\"}") }
    if (step < 1 || step > 99) { return (400, "{\"ok\":false,\"error\":\"step 非法\"}") }
    if (!pngSignatureOk(body)) {
        return (400, "{\"ok\":false,\"error\":\"只接受 PNG（Content-Type: image/png）\"}")
    }
    if (Int64(body.size) > 4194304) {
        return (400, "{\"ok\":false,\"error\":\"单张截图不得超过 4 MB\"}")
    }
    let dir = dataDir + "/" + klass + "/" + exp + "/" + sid
    let path = shotPathOf(dataDir, klass, exp, sid, step)
    try {
        try {
            Directory.create(dir, recursive: true)
        } catch (e2: Exception) {}
        // 先写临时文件再改名，避免学生狂点时读到半个 PNG
        let tmp = path + ".tmp"
        File.writeTo(tmp, body)
        try {
            remove(path)
        } catch (e2: Exception) {}
        try {
            rename(tmp, to: path)
        } catch (e3: Exception) {
            File.writeTo(path, body)
            try {
                remove(tmp)
            } catch (e4: Exception) {}
        }
    } catch (e: Exception) {
        return (500, "{\"ok\":false,\"error\":\"截图落盘失败：${jsonEscape(truncUtf8(e.toString(), 160))}\"}")
    }
    return (200, "{\"ok\":true,\"step\":${step},\"bytes\":${body.size},\"file\":\"shot-${step}.png\"}")
}
