package cjsim

import std.collection.*
import std.time.*
import std.convert.*

// ---------------- M3-1 并发压测：引擎侧时延分位 ----------------
//   spec §3 M3-1：模拟 40/80 并发跑 n=2048 的 FFT 与 RK4 积分，记录 P50/P95。
//   这里跑的是 `runExperiment()` 全链路（参数解析 → 数值内核 → 序列/指标组装），
//   也就是学生每拖一次滑杆真实发生的计算，而不是裸调 fft()。
//   计时用 std.time.MonoTime（单调时钟），Duration.toNanoseconds() 取纳秒。

public class BenchPair {
    public var fft = ArrayList<Float64>()
    public var rk = ArrayList<Float64>()
}

public struct BenchStat {
    public var count: Int64
    public var p50: Float64
    public var p95: Float64
    public var p99: Float64
    public var max: Float64
    public var mean: Float64
    public init() {
        this.count = 0
        this.p50 = 0.0
        this.p95 = 0.0
        this.p99 = 0.0
        this.max = 0.0
        this.mean = 0.0
    }
}

// 最近秩法分位（p ∈ (0,1]）：index = ceil(p*n) - 1，越界夹到两端
public func pctileOf(sorted: Array<Float64>, p: Float64): Float64 {
    let n = sorted.size
    if (n == 0) { return 0.0 }
    var idx = Int64(ceilingOf(p * Float64(n))) - 1
    if (idx < 0) { idx = 0 }
    if (idx > n - 1) { idx = n - 1 }
    return sorted[idx]
}

func ceilingOf(x: Float64): Float64 {
    let i = Int64(x)
    if (Float64(i) < x) { return Float64(i + 1) }
    return Float64(i)
}

func sortedOf(src: ArrayList<Float64>): Array<Float64> {
    let out = Array<Float64>(src.size, { _ => 0.0 })
    var i = 0
    for (v in src) { out[i] = v; i += 1 }
    // 插入排序足够：样本量在千级，且已在时间序上近似有序
    for (k in 1..out.size) {
        let cur = out[k]
        var j = k - 1
        while (j >= 0 && out[j] > cur) {
            out[j + 1] = out[j]
            j -= 1
        }
        out[j + 1] = cur
    }
    return out
}

public func statOf(src: ArrayList<Float64>): BenchStat {
    var s = BenchStat()
    s.count = Int64(src.size)
    if (src.size == 0) { return s }
    let sorted = sortedOf(src)
    var sum = 0.0
    for (v in sorted) { sum += v }
    s.p50 = pctileOf(sorted, 0.50)
    s.p95 = pctileOf(sorted, 0.95)
    s.p99 = pctileOf(sorted, 0.99)
    s.max = sorted[sorted.size - 1]
    s.mean = sum / Float64(sorted.size)
    return s
}

func msBetween(t0: MonoTime, t1: MonoTime): Float64 {
    let ns: Int64 = (t1 - t0).toNanoseconds()
    return Float64(ns) / 1000000.0
}

// 两个压测场景：实验三 n=2048 的 FFT；实验九 8 步 RK4 状态积分
func benchFftOnce(): Unit {
    let r = runExperiment("fourier", Params("f=5&n=2048&win=hann"))
    // 读一下结果，避免被优化掉（仓颉不做死代码消除，但保留语义上的消费）
    let k = r.metrics.size
    if (k < 0) { println("") }
}

func benchRkOnce(): Unit {
    let r = runExperiment("state", Params("mode=step&amp=1&x10=1&dur=4&n=512"))
    let k = r.metrics.size
    if (k < 0) { println("") }
}

func benchWorker(iters: Int64): BenchPair {
    let p = BenchPair()
    var i: Int64 = 0
    while (i < iters) {
        let t0 = MonoTime.now()
        benchFftOnce()
        let t1 = MonoTime.now()
        p.fft.add(msBetween(t0, t1))
        let t2 = MonoTime.now()
        benchRkOnce()
        let t3 = MonoTime.now()
        p.rk.add(msBetween(t2, t3))
        i += 1
    }
    return p
}

func fmtMs(x: Float64): String {
    let n = Int64(x * 1000.0 + 0.5)
    return "${n / 1000}.${n % 1000}"
}

func caseJson(name: String, s: BenchStat): String {
    return "{\"name\":\"" + name + "\",\"count\":" + s.count.toString() +
        ",\"p50\":" + fmtMs(s.p50) + ",\"p95\":" + fmtMs(s.p95) +
        ",\"p99\":" + fmtMs(s.p99) + ",\"max\":" + fmtMs(s.max) +
        ",\"mean\":" + fmtMs(s.mean) + "}"
}

// workers 个线程各跑 iters 次；返回 JSON（单位 ms）
public func benchRun(workers: Int64, iters: Int64): String {
    var w = workers
    if (w < 1) { w = 1 }
    if (w > 256) { w = 256 }
    var it = iters
    if (it < 1) { it = 1 }
    if (it > 10000) { it = 10000 }

    // 预热一次：把首次分配、JIT 之外的冷启动成本排除在分位之外
    benchFftOnce()
    benchRkOnce()

    let allFft = ArrayList<Float64>()
    let allRk = ArrayList<Float64>()
    let t0 = MonoTime.now()
    let futs = ArrayList<Future<BenchPair>>()
    let itersPerWorker = it
    var i: Int64 = 0
    while (i < w) {
        futs.add(spawn { benchWorker(itersPerWorker) })
        i += 1
    }
    for (f in futs) {
        let p = f.get()
        for (v in p.fft) { allFft.add(v) }
        for (v in p.rk) { allRk.add(v) }
    }
    let wall = msBetween(t0, MonoTime.now())

    let fs = statOf(allFft)
    let rs = statOf(allRk)
    var sb = StringBuilder()
    sb.append("{\"ok\":true,\"workers\":${w},\"iters\":${it},\"wallMs\":")
    sb.append(fmtMs(wall))
    sb.append(",\"unit\":\"ms\",\"cases\":[")
    sb.append(caseJson("fourier n=2048 win=hann", fs))
    sb.append(",")
    sb.append(caseJson("state RK4 dur=4 n=512", rs))
    sb.append("],\"verdict\":\"")
    sb.append(if (fs.p95 > 800.0 || rs.p95 > 800.0) { "超过 800ms 阈值，需要优化" } else { "P95 均在 800ms 以内" })
    sb.append("\"}")
    return sb.toString()
}

// selftest 用：分位数的已知样本校验（1..100）
public func benchSelfCheckOk(): Bool {
    let src = ArrayList<Float64>()
    var i: Int64 = 1
    while (i <= 100) {
        src.add(Float64(i))
        i += 1
    }
    let s = statOf(src)
    let ok50 = s.p50 == 50.0
    let ok95 = s.p95 == 95.0
    let ok99 = s.p99 == 99.0
    let okMax = s.max == 100.0
    let okMean = s.mean > 50.4 && s.mean < 50.6
    return ok50 && ok95 && ok99 && okMax && okMean
}

public func benchSmokeJson(): String {
    let js = benchRun(2, 2)
    return js
}
