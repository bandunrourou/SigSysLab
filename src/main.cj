package cjsim

import std.fs.*
import std.convert.*

// 仓颉《信号与系统》虚拟仿真系统 —— 命令行入口
//   cjsim serve [port] [webDir]        启动仿真服务（默认 8770）
//   cjsim selftest                    数值内核自检
//   cjsim export <exp> [query] [out]  导出实验结果 JSON
//   cjsim guide <exp>                输出该实验的分步引导书 JSON
//   cjsim guides                     输出全部实验的学习路径总览
//   cjsim help                       帮助

public func printHelp(): Unit {
    println("仓颉《信号与系统》虚拟仿真系统 (Cangjie Signals & Systems Lab)")
    println("")
    println("  serve [port] [webDir]        启动 HTTP 仿真服务，浏览器打开 http://127.0.0.1:port/")
    println("  selftest                     运行内核数值自检（FFT/Parseval/卷积/采样定理等）")
    println("  export <exp> [query] [out]   导出某次仿真的 JSON 数据，便于离线分析")
    println("  guide <exp>                  输出该实验的分步引导书（目标/步骤/思考题/误区）")
    println("  guides                       输出全部实验的学习路径总览")
    println("  experiments                  列出全部实验名")
    println("  bench [workers] [iters]      并发压测：workers 线程各跑 iters 次 FFT/RK4，输出 P50/P95/P99（ms）")
    println("")
    println("实验：signal / convolution / fourier / gibbs / filter / sampling / modulation")
    println("      transform / state（共 9 个）")
    println("说明：前端页面已内嵌于 exe，无需 web 目录，可直接复制到空白电脑运行。")
    println("示例：export fourier f=5&n=512&win=hann spectrum.json")
}

main(args: Array<String>): Int64 {
    let cmd = if (args.size > 0) { args[0] } else { "serve" }
    if (cmd == "serve") {
        var portI: Int64 = 8770
        if (args.size > 1) {
            match (Int64.tryParse(args[1])) {
                case Some(v) => portI = v
                case None => portI = 8770
            }
        }
        portI = clampInt(portI, 1, 65535)
        // 默认空串 = 使用 exe 内嵌的前端资源（零外部依赖）
        var webDir = ""
        if (args.size > 2) { webDir = args[2] }
        startServer(UInt16(portI), webDir)
        return 0
    } else if (cmd == "netinfo") {
        // 教师排障用：打印局域网访问地址与端口
        println(lanInfoJson(UInt16(8770), detectLanIp()))
        return 0
    } else if (cmd == "bench") {
        // M3-1 并发压测：bench [workers] [iters]，输出各场景时延分位 JSON（ms）
        var workers: Int64 = 40
        var iters: Int64 = 20
        if (args.size > 1) {
            match (Int64.tryParse(args[1])) {
                case Some(v) => workers = v
                case None => ()
            }
        }
        if (args.size > 2) {
            match (Int64.tryParse(args[2])) {
                case Some(v) => iters = v
                case None => ()
            }
        }
        println(benchRun(workers, iters))
        return 0
    } else if (cmd == "selftest") {
        return runSelfTest()
    } else if (cmd == "experiments") {
        for (name in experimentNames()) { println(name) }
        return 0
    } else if (cmd == "guides") {
        println(guideCatalogJson())
        return 0
    } else if (cmd == "guide") {
        if (args.size < 2) { printHelp(); return 1 }
        match (guideOf(args[1])) {
            case Some(g) => println(guideToJson(g))
            case None => println("未知实验：${args[1]}")
        }
        return 0
    } else if (cmd == "export") {
        if (args.size < 2) {
            printHelp()
            return 1
        }
        let exp = args[1]
        var query = ""
        if (args.size > 2) { query = args[2] }
        let params = Params(query)
        let result = runExperiment(exp, params)
        let js = resultToJson(result)
        if (args.size > 3) {
            File.writeTo(args[3], js.toArray())
            println("已导出 ${args[3]}")
        } else {
            println(js)
        }
        return 0
    }
    printHelp()
    return 0
}
