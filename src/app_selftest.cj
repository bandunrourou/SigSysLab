package cjsim

import std.math.*
import std.collection.*
import std.convert.*
import std.fs.*

// ---------- 数值内核自检：保证仿真结果可信 ----------

public var gPass: Int64 = 0
public var gFail: Int64 = 0

public func check(name: String, ok: Bool, detail: Float64): Unit {
    if (ok) {
        gPass += 1
        println("[PASS] ${name}  (err=${fmtNum(detail)})")
    } else {
        gFail += 1
        println("[FAIL] ${name}  (err=${fmtNum(detail)})")
    }
}

// 二进制里找子串（docx/zip 是二进制，不能整体当 UTF-8 解码）
public func byteContains(hay: Array<UInt8>, needle: Array<UInt8>): Bool {
    let n = Int64(needle.size)
    if (n == 0) { return true }
    var i: Int64 = 0
    while (i + n <= Int64(hay.size)) {
        var k: Int64 = 0
        var ok = true
        while (k < n) {
            if (hay[i + k] != needle[k]) {
                ok = false
                break
            }
            k += 1
        }
        if (ok) { return true }
        i += 1
    }
    return false
}

public func maxErr(a: Array<Cx>, b: Array<Cx>): Float64 {    let n = minI(a.size, b.size)
    var e = 0.0
    var i: Int64 = 0
    while (i < n) {
        let d = cAbs(a[i] - b[i])
        if (d > e) { e = d }
        i += 1
    }
    return e
}

public func runSelfTest(): Int64 {
    gPass = 0
    gFail = 0
    println("=== 仓颉《信号与系统》内核数值自检 ===")

    // 1. FFT 与朴素 DFT 一致性
    let n = 16
    let xr = Array<Float64>(n, repeat: 0.0)
    var i: Int64 = 0
    while (i < n) {
        xr[i] = sin(0.7 * Float64(i)) + 0.3 * cos(1.9 * Float64(i))
        i += 1
    }
    let xc = realToCx(xr)
    let e1 = maxErr(fft(xc), dft(xc))
    check("FFT 与朴素 DFT 一致 (N=16)", e1 < 1.0e-8, e1)

    // 2. IFFT(FFT(x)) 还原
    let back = ifft(fft(xc))
    let e2 = maxErr(back, xc)
    check("IFFT(FFT(x)) = x", e2 < 1.0e-8, e2)

    // 3. Parseval 定理
    let e3 = parsevalCheck(xr)
    check("Parseval 时频能量守恒", e3 < 1.0e-8, e3)

    // 4. 卷积交换律
    let h = [0.5, 0.25, 0.125]
    let y1 = conv(xr, h)
    let y2 = conv(h, xr)
    var e4 = 0.0
    i = 0
    while (i < y1.size) {
        e4 += abs(y1[i] - y2[i])
        i += 1
    }
    check("卷积交换律 conv(x,h)=conv(h,x)", e4 < 1.0e-10, e4)

    // 5. FIR 滤波 = 与冲激响应卷积
    let b = firLowpass(21, 0.12, "hamming")
    let yf = ltiResponse(b, [1.0], xr)
    let yc = conv(xr, b)
    var e5 = 0.0
    i = 0
    while (i < xr.size) {
        e5 += abs(yf[i] - yc[i])
        i += 1
    }
    check("LTI 差分方程等价于卷积", e5 < 1.0e-10, e5)

    // 6. 方波傅里叶级数基波幅度 = 4/pi
    let np = 512
    let tp = linspace(np, 1.0 / Float64(np), 0.0)
    var sq = SigParam()
    sq.kind = "square"
    sq.freq = 1.0
    let sqw = genSignal(sq, tp)
    let cf = fsCoefficients(sqw, 5)
    let e6 = abs(cf[1].mag - 4.0 / CJ_PI)
    check("方波基波幅度 = 4/π", e6 < 1.0e-3, e6)
    let e6b = abs(cf[3].mag - 4.0 / (3.0 * CJ_PI))
    check("方波三次谐波 = 4/(3π), 偶次谐波≈0", e6b < 1.0e-3 && cf[2].mag < 1.0e-3, e6b)

    // 7. 采样定理与混叠频率
    check("奈奎斯特判定 fs>2f", nyquistOK(5.0, 24.0) && !nyquistOK(13.0, 24.0), 0.0)
    let e7 = abs(aliasFrequency(17.0, 24.0) - 7.0)
    check("混叠频率 |17-round(17/24)*24| = 7", e7 < 1.0e-9, e7)

    // 8. 窗函数边界与对称性
    let wh = window("hann", 64)
    let e8 = abs(wh[0]) + abs(wh[63]) + abs(wh[32] - 1.0)
    check("Hann 窗端点为 0、中心为 1", e8 < 0.01, e8)

    // 9. FIR 低通直流增益归一化
    var s9 = 0.0
    for (v in b) { s9 += v }
    let e9 = abs(s9 - 1.0)
    check("FIR 低通直流增益 = 1", e9 < 1.0e-9, e9)

    // 10. 量化位数与 SNR 单调性
    let snr3 = quantizationSnr(xr, quantize(xr, 3, 1.5))
    let snr8 = quantizationSnr(xr, quantize(xr, 8, 1.5))
    check("量化位数提高 SNR 增大", snr8 > snr3, snr8 - snr3)

    // 11. sinc 重建（满足奈奎斯特时误差小）
    let fs = 32.0
    let ns: Int64 = 64
    var ss = SigParam()
    ss.kind = "sine"
    ss.freq = 3.0
    let pair = sampleSignal(ss, fs, ns)
    let tf = linspace(ns * 8, 1.0 / (fs * 8.0), 0.0)
    let orig = genSignal(ss, tf)
    let rec = sincReconstruct(pair[1], fs, tf, 24)
    let e11 = meanAbsErr(orig, rec)
    check("sinc 内插无失真重建 (fs=32, f=3)", e11 < 0.02, e11)

    // 12. 所有实验均可调度
    var e12 = 0.0
    for (name in experimentNames()) {
        let p = Params("")
        let rr = runExperiment(name, p)
        if (rr.series.size == 0) { e12 += 1.0 }
    }
    check("9 个仿真实验默认参数均可运行", e12 < 0.5, e12)

    // 13. 实验引导书完整性
    let gc = guideCheck()
    check("9 个实验引导书齐全且步骤/思考题/参数说明完整", gc[0] == 9 && gc[1] == 0, Float64(gc[1]))

    // 14. 每次实验结果均携带对应引导数据
    var e14 = 0.0
    for (name in experimentNames()) {
        let rr = runExperiment(name, Params(""))
        if (rr.exp != name) { e14 += 1.0 }
        match (guideOf(rr.exp)) {
            case Some(g) => if (g.exp != name) { e14 += 1.0 }
            case None => e14 += 1.0
        }
        if (!resultToJson(rr).contains("\"guide\":{")) { e14 += 1.0 }
    }
    check("所有实验 JSON 均内嵌引导数据", e14 < 0.5, e14)

    // 15. 数值 FFT 谱与解析 FT 的直流值一致（连续 FT 口径：乘采样周期 T）
    let tsig = tSignalTime("exp", 2.0, 0.6, 1.5, 512, 512.0 / 20.0)
    let nf = numericFT(tsig[1], 20.0, 12.0)
    var dcNum = 0.0
    var dcBest = 100.0
    var ki: Int64 = 0
    while (ki < nf[0].size) {
        if (abs(nf[0][ki]) < dcBest) { dcBest = abs(nf[0][ki]); dcNum = nf[1][ki] }
        ki += 1
    }
    let e15 = abs(dcNum - ftMag("exp", 2.0, 0.6, 1.5, 0.0))
    check("数值 FFT 直流 = 解析 FT 直流 1/a", e15 < 0.05, e15)

    // 16. s 平面极点/ROC 与解析式一致
    let pzExp = ltPZ("exp", 2.0, 1.5)
    let pzDexp = ltPZ("dexp", 2.0, 1.5)
    let pzDsin = ltPZ("dsin", 2.0, 1.5)
    let e16 = abs(pzExp.lo + 2.0) + abs(pzDexp.lo + 2.0) + abs(pzDexp.hi - 2.0) + abs(pzDsin.poles[0].re + 2.0) + abs(pzDsin.poles[0].im + CJ_TWO_PI * 1.5)
    check("s 平面极点位置与 ROC 边界正确", e16 < 1.0e-9, e16)

    // 17. z = e^{sT} 映射：z 平面极点半径 = exp(-aT)
    let pzZ = ztPZ("exp", 2.0, 0.6, 1.5, 0.05)
    let e17 = abs(pzZ.poles[0].re - exp(-2.0 * 0.05))
    check("z=e^{sT} 映射极点半径 r=e^{-aT}", e17 < 1.0e-9, e17)

    // 18. 三种视图均可运行且热力图网格完整
    var e18 = 0.0
    for (v in ["ft", "lt", "zt"]) {
        let rr = expTransform(Params("sig=exp&view=${v}&a=2"))
        if (rr.series.size == 0) { e18 += 1.0 }
        if (v != "ft") {
            var found = false
            for (s in rr.series) {
                if (s.style == "heat") {
                    found = true
                    if (s.grid.size != s.nx * s.ny) { e18 += 1.0 }
                    for (q in s.grid) {
                        if (q < 0.0 || q > FIELD_CAP + 0.001) { e18 += 1.0 }
                    }
                }
            }
            if (!found) { e18 += 1.0 }
        }
    }
    check("三大变换域三视图与热力图网格完整", e18 < 0.5, e18)

    // 19. A 的特征值 = H(s) 的极点（a1=7, a0=12 ⇒ λ=-3, -4）
    let ssys = StateSys(7.0, 12.0, 4.0, 10.0)
    let se = sEigs(ssys)
    let e19 = abs(se[0].re + 3.0) + abs(se[1].re + 4.0) + abs(se[0].im) + abs(se[1].im)
    check("A 的特征值 = 传递函数极点 λ=-3,-4", e19 < 1.0e-9, e19)

    // 20. 全响应 = 零输入 + 零状态（线性叠加，误差应为数值积分舍入量级）
    let sf = sSimulate(ssys, 1.0, 0.0, "step", 1.0, 0.5, 0.0, 0.0, 6.0, 512)
    let szi = sSimulate(ssys, 1.0, 0.0, "zero", 1.0, 0.5, 0.0, 0.0, 6.0, 512)
    let szs = sSimulate(ssys, 0.0, 0.0, "step", 1.0, 0.5, 0.0, 0.0, 6.0, 512)
    let e20 = sSuperpositionErr(sf, szi, szs)
    check("状态响应叠加律 全响应=零输入+零状态", e20 < 1.0e-9, e20)

    // 21. 状态反馈极点配置：k0=13 ⇒ a0ᵈ=25 ⇒ ζ=0.7, 极点实部 -3.5
    let gain = sFeedbackGain(ssys, 7.0, 25.0)
    let sclosed = StateSys(ssys.a1 + gain[1], ssys.a0 + gain[0], ssys.b1, ssys.b0)
    let ce = sEigs(sclosed)
    let e21 = abs(gain[0] - 13.0) + abs(gain[1]) + abs(sZeta(sclosed) - 0.7) + abs(ce[0].re + 3.5)
    check("状态反馈可任意配置闭环极点 (ζ=0.7)", e21 < 1.0e-9, e21)

    // 22. 能控/能观判据与零极点对消（隐藏模态）
    let scancel = StateSys(7.0, 12.0, 1.0, 3.0)
    let e22 = abs(sControllability(ssys) + 1.0) + abs(sObservability(ssys) - 12.0) +
        abs(sObservability(scancel)) + abs(sZero(scancel) + 3.0)
    check("能控 det=-1、能观 det=0 对应零极点对消", e22 < 1.0e-9, e22)

    // 23. 状态空间四视图均可运行，相平面热力图网格完整
    var e23 = 0.0
    for (sv in ["traj", "decomp", "modal", "feedback"]) {
        let rr = runExperiment("state", Params("view=${sv}&a1=7&a0=12&b1=4&b0=10&k0=13"))
        if (rr.series.size == 0 || rr.metrics.size < 4) { e23 += 1.0 }
        for (se2 in rr.series) {
            if (se2.style == "heat") {
                if (se2.grid.size != se2.nx * se2.ny) { e23 += 1.0 }
                for (gq in se2.grid) { if (gq < 0.0 || gq > se2.cap + 0.001) { e23 += 1.0 } }
            }
        }
    }
    check("状态空间四视图与相平面速度场完整", e23 < 0.5, e23)

    // 24. 参数种子可复现：同一 (sid, exp) 两次派生完全一致，且扰动幅度 ≤ ±3%（M1-3）
    let sp1 = applySeed("gibbs", Params("duty=0.25&K=20&amp=1&freq=2"), 2023010101)
    let sp2 = applySeed("gibbs", Params("duty=0.25&K=20&amp=1&freq=2"), 2023010101)
    var e24 = 0.0
    if (sp1.items.size != sp2.items.size || sp1.items.size != 4) { e24 += 1.0 }
    var k24: Int64 = 0
    while (k24 < sp1.items.size && k24 < sp2.items.size) {
        if (sp1.items[k24][0] != sp2.items[k24][0] || sp1.items[k24][1] != sp2.items[k24][1]) { e24 += 1.0 }
        k24 += 1
    }
    // 判据参数 duty 不允许被扰动；连续量 amp/freq 允许但幅度受限
    if (sp1.items[0][1] != "0.25") { e24 += 1.0 }
    match (Float64.tryParse(sp1.items[2][1])) {
        case Some(v) => if (v < 0.97 || v > 1.03) { e24 += 1.0 }
        case None => e24 += 1.0
    }
    // 不启用种子（seed=0）时参数原样返回
    let sp0 = applySeed("gibbs", Params("duty=0.25&amp=1"), 0)
    if (sp0.items[1][1] != "1") { e24 += 1.0 }
    // 不同学号必须派生出不同参数（防抄）
    let sp3 = applySeed("gibbs", Params("duty=0.25&K=20&amp=1&freq=2"), 2023010102)
    if (sp3.items[2][1] == sp1.items[2][1] && sp3.items[3][1] == sp1.items[3][1]) { e24 += 1.0 }
    check("参数种子可复现、幅度 ≤3%、判据参数不扰动", e24 < 0.5, e24)

    // 25. 种子随结果下发：runExperiment 回传 seed 与实际生效参数（M1-3）
    let rr25 = runExperiment("gibbs", Params("seed=2023010101&amp=1&freq=2&duty=0.25"))
    var e25 = 0.0
    if (rr25.seed != 2023010101) { e25 += 1.0 }
    if (rr25.params.size < 3) { e25 += 1.0 }
    var hasSeedKey = false
    for (it in rr25.params) {
        if (it[0] == "seed" || it[0] == "exp") { hasSeedKey = true }
    }
    if (hasSeedKey) { e25 += 1.0 }
    check("运行结果回传 seed 与实际参数（不含 seed/exp 自身）", e25 < 0.5, e25)

    // 26. 提交记录校验：缺字段/非法班级返回 400 语义，合法请求可解析（M1-1）
    var e26 = 0.0
    try {
        let bad = parseRecord("{\"sid\":\"\",\"name\":\"张三\",\"class\":\"信号2301\",\"exp\":\"gibbs\",\"seed\":1,\"step\":1,\"verdict\":\"pass\"}")
        if (validateRecord(bad) != "sid") { e26 += 1.0 }
    } catch (e: Exception) {
        e26 += 1.0
    }
    let good = parseRecord("{\"sid\":\"2023010101\",\"name\":\"张三\",\"class\":\"信号2301\",\"exp\":\"gibbs\",\"seed\":2023010101,\"step\":5,\"params\":{\"duty\":\"0.25\"},\"metrics\":[{\"k\":\"最大超调量\",\"v\":0.184}],\"verdict\":\"pass\",\"ts\":\"2026-12-30T09:12:33+08:00\"}")
    if (validateRecord(good) != "") { e26 += 1.0 }
    if (good.params.size != 1 || good.metrics.size != 1 || good.step != 5) { e26 += 1.0 }
    if (abs(good.metrics[0][1] - 0.184) > 1.0e-9) { e26 += 1.0 }
    // 非法实验名、路径穿越的班级名都必须被拒
    let badExp = parseRecord("{\"sid\":\"1\",\"name\":\"a\",\"class\":\"c\",\"exp\":\"nope\",\"seed\":1,\"step\":1,\"verdict\":\"pass\"}")
    if (validateRecord(badExp) != "exp") { e26 += 1.0 }
    let badCls = parseRecord("{\"sid\":\"1\",\"name\":\"a\",\"class\":\"../etc\",\"exp\":\"gibbs\",\"seed\":1,\"step\":1,\"verdict\":\"pass\"}")
    if (validateRecord(badCls) != "class") { e26 += 1.0 }
    var badJson = false
    try {
        let _ = parseRecord("{\"sid\":")
    } catch (e: Exception) {
        badJson = true
    }
    if (!badJson) { e26 += 1.0 }
    check("提交记录解析与校验（坏 JSON / 非法实验 / 路径穿越被拒）", e26 < 0.5, e26)

    // 27. 课中检查点（M1-4）：判据挂在步骤上、由内核指标判定，达标不漏、不达标必拦
    var e27 = 0.0
    var judgedSteps: Int64 = 0
    for (name in experimentNames()) {
        match (guideOf(name)) {
            case Some(g) =>
                var i: Int64 = 1
                while (i <= g.steps.size) {
                    match (judgeOfGuide(g, i)) {
                        case Some(j) =>
                            judgedSteps += 1
                            // 用该步预设参数 + 固定种子，判据必须能复现为「达标」
                            let p = Params(g.steps[i - 1].preset + "&seed=2023010101")
                            let r = runExperiment(name, p)
                            let (ok, actual, _) = judgeOutcome(r, j)
                            if (!ok) {
                                e27 += 1.0
                                println("  [M1-4] ${name} 第 ${i} 步判据未达标：${actual}（${judgeTextOf(j)}）")
                            }
                        case None => ()
                    }
                    i += 1
                }
            case None => e27 += 1.0
        }
    }
    if (judgedSteps != 15) { e27 += 1.0 }        // 15 条判据，漏挂/多挂都要报
    // 反例：吉布斯第 2 步占空比拉到 0.3，超调量 0.25 必须被判为不达标
    match (guideOf("gibbs")) {
        case Some(g) =>
            match (judgeOfGuide(g, 2)) {
                case Some(j) =>
                    let r = runExperiment("gibbs", Params("wave=square&K=7&duty=0.3&seed=2023010101"))
                    let (ok, _, _) = judgeOutcome(r, j)
                    if (ok) { e27 += 1.0 }
                case None => e27 += 1.0
            }
            // 无判据的步骤必须返回 None（前端据此放行「以图上现象为准」）
            match (judgeOfGuide(g, 1)) {
                case Some(_) => e27 += 1.0
                case None => ()
            }
        case None => e27 += 1.0
    }
    println("  判据步骤数：${judgedSteps}")
    check("课中检查点判据可复现达标、不达标必拦（15 条判据）", e27 < 0.5, e27)

    // 28. 教师看板（M1-5）：jsonl → 聚合行 → JSON/CSV（含 BOM 与列序）
    var e28 = 0.0
    let tmpRoot = "selftest_board_tmp"
    let tmpDir2 = tmpRoot + "/信号测试/gibbs"
    try {
        Directory.create(tmpDir2, recursive: true)
        let line = "{\"sid\":\"2023000001\",\"name\":\"李四\",\"class\":\"信号测试\",\"exp\":\"gibbs\",\"seed\":2023000001,\"step\":2,\"params\":{},\"metrics\":[],\"verdict\":\"pass\",\"ts\":\"2026-12-30T09:00:00+08:00\",\"recv\":\"2026-12-30T09:00:01+08:00\"}\n" +
            "{\"sid\":\"2023000001\",\"name\":\"李四\",\"class\":\"信号测试\",\"exp\":\"gibbs\",\"seed\":2023000001,\"step\":2,\"params\":{},\"metrics\":[],\"verdict\":\"pass\",\"ts\":\"2026-12-30T09:05:00+08:00\",\"recv\":\"2026-12-30T09:05:01+08:00\"}\n" +
            "{\"sid\":\"2023000001\",\"name\":\"李四\",\"class\":\"信号测试\",\"exp\":\"gibbs\",\"seed\":2023000001,\"step\":3,\"params\":{},\"metrics\":[],\"verdict\":\"fail\",\"ts\":\"2026-12-30T09:06:00+08:00\",\"recv\":\"2026-12-30T09:06:01+08:00\"}\n" +
            "这不是一条合法记录\n"
        File.writeTo(tmpDir2 + "/2023000001.jsonl", line.toArray())
        let rows = boardRows(tmpRoot, "信号测试", "gibbs")
        if (rows.size != 1) { e28 += 1.0 }
        if (rows.size == 1) {
            let r = rows[0]
            if (r.sid != "2023000001" || r.name != "李四") { e28 += 1.0 }
            if (r.submits != 3 || r.passSteps.size != 1 || r.fail != 1) { e28 += 1.0 }   // 第 2 步去重后只算 1 步达标
            if (abs(r.minutes - 6.0) > 0.1) { e28 += 1.0 }                              // 09:00:01 → 09:06:01 = 6 分钟
        }
        let bj = boardJson(tmpRoot, "信号测试", "gibbs")
        if (!bj.contains("\"students\":1") || !bj.contains("\"stepTotal\":5")) { e28 += 1.0 }
        let csv = String.fromUtf8(boardCsv(tmpRoot, "信号测试", "gibbs"))
        if (!csv.startsWith("\u{FEFF}") && !(csv.toArray()[0] == 239 && csv.toArray()[1] == 187 && csv.toArray()[2] == 191)) {
            e28 += 1.0
        }
        if (!csv.contains("班级,学号,姓名,实验,种子,步骤完成,达标步骤")) { e28 += 1.0 }
        if (!csv.contains("信号测试,2023000001,李四,gibbs,2023000001,1,1/2")) { e28 += 1.0 }
        // 非法班级名不得被拼进路径读到别处
        if (boardRows(tmpRoot, "../etc", "gibbs").size != 0) { e28 += 1.0 }
    } catch (e: Exception) {
        println("  [M1-5] 看板自检异常：${e}")
        e28 += 1.0
    }
    try {
        remove(tmpRoot, recursive: true)
    } catch (e: Exception) {}
    check("教师看板聚合与 CSV 导出（去重达标步 / 坏行跳过 / BOM / 列序）", e28 < 0.5, e28)

    // 29. 单一事实源 rubric（M2-2）：权重合计 100、判据 15 条、归一化可兜底
    var e29 = 0.0
    let rb = loadRubric()
    if (rb.judges.size != 15) { e29 += 1.0 }
    if (abs(rb.wSteps + rb.wMetrics + rb.wQuiz + rb.wReport - 100.0) > 1e-6) { e29 += 1.0 }
    if (rb.quizTotal < 3) { e29 += 1.0 }
    let rbJson = rubricSummaryJson(rb)
    if (!rbJson.contains("\"weights\"") || !rbJson.contains("\"judges\":15")) { e29 += 1.0 }
    println("  评分权重：步骤 ${fmt3(rb.wSteps)} / 指标 ${fmt3(rb.wMetrics)} / 思考题 ${fmt3(rb.wQuiz)} / 报告 ${fmt3(rb.wReport)}，来源 ${rb.source}")
    check("评分与判据单一事实源（rubric.json 15 条判据、权重合计 100）", e29 < 0.5, e29)

    // 30. 可判分题库（M2-1）：三题型判分 / 答案不下发 / 题量守恒
    var e30 = 0.0
    var qTotal = 0
    for (name in experimentNames()) {
        let list = quizOf(name)
        qTotal += Int64(list.size)
        if (list.size < 3) { e30 += 1.0 }
        for (q in list) {
            // 单选：正确项判对、错误项判错
            match (q.kind) {
                case Single =>
                    let okA = ArrayList<Int64>()
                    var right: Int64 = 0
                    for (a in q.ansIdx) { right = a }
                    okA.add(right)
                    if (!gradeItem(q, okA, 0.0, false)) { e30 += 1.0 }
                    let badA = ArrayList<Int64>()
                    badA.add(if (right == 0) { 1 } else { 0 })
                    if (gradeItem(q, badA, 0.0, false)) { e30 += 1.0 }
                case Multi =>
                    let right = ArrayList<Int64>()
                    for (a in q.ansIdx) { right.add(a) }
                    if (!gradeItem(q, right, 0.0, false)) { e30 += 1.0 }
                    let missing = ArrayList<Int64>()
                    if (right.size > 1) {
                        var k: Int64 = 0
                        while (k + 1 < Int64(right.size)) {
                            missing.add(right[k])
                            k += 1
                        }
                        if (gradeItem(q, missing, 0.0, false)) { e30 += 1.0 }
                    }
                case Number =>
                    if (!gradeItem(q, ArrayList<Int64>(), q.ansNum, true)) { e30 += 1.0 }
                    if (gradeItem(q, ArrayList<Int64>(), q.ansNum + q.tol + 1.0, true)) { e30 += 1.0 }
            }
            if (q.stem.size == 0 || q.explain.size == 0) { e30 += 1.0 }
        }
        let pj = quizPublicJson(name)
        if (pj.contains("\"ans\"") || pj.contains("\"explain\"")) { e30 += 1.0 }
    }
    if (qTotal != 28) { e30 += 1.0 }
    println("  题库题量：${qTotal} 题（9 个实验）")
    check("可判分题库三题型判分正确、答案与解析不下发（28 题）", e30 < 0.5, e30)

    // 31. 四维评分（M2-2）：满分口径、缺项扣分、CSV 13 列
    var e31 = 0.0
    let allPass = ArrayList<Int64>()
    for (name in experimentNames()) {
        if (name != "gibbs") { continue }
        let g = guideOf("gibbs")
        match (g) {
            case Some(gg) =>
                var s: Int64 = 1
                while (s <= Int64(gg.steps.size)) {
                    allPass.add(s)
                    s += 1
                }
            case None => e31 += 1.0
        }
    }
    let full = scoreOf(rb, "gibbs", allPass, Float64(quizOf("gibbs").size), Int64(allPass.size))
    if (abs(full.total - 100.0) > 1e-6) { e31 += 1.0 }
    let zero = scoreOf(rb, "gibbs", ArrayList<Int64>(), 0.0, 0)
    if (zero.total > 1e-6) { e31 += 1.0 }
    // 只完成步骤、没有思考题与截图：总分 = 权重×(步骤 100% + 指标 100%) 的一半
    let half = scoreOf(rb, "gibbs", allPass, 0.0, 0)
    let expectHalf = (rb.wSteps * 100.0 + rb.wMetrics * 100.0) / 100.0
    if (abs(half.total - expectHalf) > 0.05) { e31 += 1.0 }
    println("  满分口径：${fmt1(full.total)} 分（步骤 ${fmt1(full.pSteps)}% / 指标 ${fmt1(full.pMetrics)}% / 思考题 ${fmt1(full.pQuiz)}% / 报告 ${fmt1(full.pReport)}%）")
    check("四维加权总分只由 rubric.json 决定（满分 100、全缺 0）", e31 < 0.5, e31)

    // 32. ZIP store 写入器（M2-3/4）：CRC32 标准向量 + 结构头尾
    var e32 = 0.0
    let crc = crc32Of("123456789".toArray())
    if (UInt32(crc) != UInt32(0xCBF43926)) { e32 += 1.0 }
    let zEntries = ArrayList<(String, Array<UInt8>)>()
    zEntries.add(("a/说明.txt", "中文内容".toArray()))
    zEntries.add(("a/b.bin", Array<UInt8>(1024, repeat: UInt8(7))))
    let zbytes = buildStoreZip(zEntries)
    if (Int64(zbytes.size) < 100) { e32 += 1.0 }
    if (zbytes[0] != 80 || zbytes[1] != 75 || zbytes[2] != 3 || zbytes[3] != 4) { e32 += 1.0 }
    let zt = String.fromUtf8(zbytes[Int64(zbytes.size) - 22..])
    if (zt.toArray()[0] != 80 || zt.toArray()[1] != 75 || zt.toArray()[2] != 5 || zt.toArray()[3] != 6) { e32 += 1.0 }
    check("ZIP store 写入器可用于 docx / 归档（CRC32 标准向量）", e32 < 0.5, e32)

    // 33. 个人报告（M2-3）：9 个实验的模板都在、token 全替换、图片槽位不增不减
    var e33 = 0.0
    var tplCount = 0
    for (name in experimentNames()) {
        match (loadTemplate(name)) {
            case Some(t) =>
                tplCount += 1
                if (t.parts.size < 5 || t.slots.size < 2) { e33 += 1.0 }
            case None => e33 += 1.0
        }
    }
    let repRoot = "selftest_report_tmp"
    let repDir = repRoot + "/信号测试/gibbs"
    try {
        Directory.create(repDir, recursive: true)
        let rec = "{\"sid\":\"2023000001\",\"name\":\"李四\",\"class\":\"信号测试\",\"exp\":\"gibbs\",\"seed\":2023000001,\"step\":2,\"params\":{\"wave\":\"square\",\"K\":7,\"duty\":0.5},\"metrics\":[],\"verdict\":\"pass\",\"ts\":\"2026-12-30T09:00:00+08:00\",\"recv\":\"2026-12-30T09:00:01+08:00\"}\n"
        File.writeTo(repDir + "/2023000001.jsonl", rec.toArray())
        if (tplCount == 9) {
            let rep = buildReportDocx(repRoot, "信号测试", "gibbs", "2023000001", "李四", false)
            if (!rep.ok) {
                println("  报告自检失败：${rep.err}")
                e33 += 1.0
            } else {
                if (rep.bytes[0] != 80 || rep.bytes[1] != 75) { e33 += 1.0 }
                // docx 是 store 未压缩，中文 token 值可直接按字节检索（不能整体当 UTF-8 解码：PNG 段不是文本）
                if (!byteContains(rep.bytes, "姓名：李四".toArray())) { e33 += 1.0 }
                if (!byteContains(rep.bytes, "学号：2023000001".toArray())) { e33 += 1.0 }
                if (!byteContains(rep.bytes, "wave=square&amp;K=7".toArray())) { e33 += 1.0 }
                if (rep.missing != Int64(rep.steps)) { e33 += 1.0 }        // 没传截图 → 全部占位
            }
        } else {
            println("  模板缺失：只找到 ${tplCount} / 9 份")
        }
    } catch (e: Exception) {
        println("  [M2-3] 报告自检异常：${e}")
        e33 += 1.0
    }
    try {
        remove(repRoot, recursive: true)
    } catch (e: Exception) {}
    check("个人报告自动生成（9 份模板、token 全替换、槽位守恒）", e33 < 0.5, e33)

    // 34. 并发压测（M3-1）：分位口径正确 + 多 worker 压测能跑通且计数守恒
    var e34 = 0.0
    if (!benchSelfCheckOk()) { e34 += 1.0 }
    let smoke = benchRun(2, 2)
    if (!smoke.contains("\"ok\":true")) { e34 += 1.0 }
    if (!smoke.contains("\"count\":4")) { e34 += 1.0 }
    check("并发压测（分位口径 1..100 自检 + 2 worker 冒烟）", e34 < 0.5, e34)

    println("=== 结果: ${gPass} 通过, ${gFail} 失败 ===")
    return gFail
}
