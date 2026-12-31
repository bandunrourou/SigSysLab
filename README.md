<div align="center">

![alt text](icon-192.png)

# 信号与系统虚拟仿真实验平台


基于 **仓颉编程语言（Cangjie 1.0.6）** 的信号与系统交互式虚拟仿真实验平台

![Cangjie](https://img.shields.io/badge/Cangjie-1.0.6-blue) ![Release](https://img.shields.io/badge/Release-v0.4.0-green) ![Self--test](https://img.shields.io/badge/Self--test-36%2F36-green) ![One--screen](https://img.shields.io/badge/UI-%E4%B8%80%E5%B1%8F%E6%97%A0%E6%BB%9A%E5%8A%A8%E6%9D%A1-9cf) ![License](https://img.shields.io/badge/License-MIT-blue) ![Platform](https://img.shields.io/badge/Platform-Windows%20x64-orange)

</div>

> **最新预发布 v0.4.0 Pre-release** ·
> [下载 Windows x64 绿色包（zip）](https://github.com/bandunrourou/SigSysLab/releases) ·
> [GitCode 镜像](https://gitcode.com/bandun/SigSysLab) ·
> 包内 `SHA256SUMS.txt` 列出每个文件的 SHA-256
>
> 版本编号自 **v0.0.6** 起改用 `0.0.x` 预发布序列；v0.1.0 起新增接口按 `0.1.x` 递增，v0.2.0 补上评分与报告（M2），v0.3.0 补上机房可运维（M3），**v0.4.0 补上入口门禁并把引导参数交回学生手动设置（M2-5）**。上一版预发布为 [v0.3.0](https://github.com/bandunrourou/SigSysLab/releases/tag/v0.3.0)，上一版正式发布仍是 [v1.0.6](https://github.com/bandunrourou/SigSysLab/releases/tag/v1.0.6)。

<p align="center">
  <img src="docs/shot-home.png" alt="SigSysLab 总览页" width="960">
</p>

---

数值内核、HTTP 服务与实验调度全部由仓颉编写，浏览器端只负责 Canvas 绘图与交互：**无第三方前端框架、无数据库、无 CDN、无外部图片文件**。三视图（总览 / 实验讲义 / 仿真台）在 1280×720 至 2560×1440 的常见分辨率下均**一屏显示、无滚动条**。

| 仿真实验 | 分步引导 | 内核自检 | 实验报告 |
| :---: | :---: | :---: | :---: |
| **9 个**（205 分钟学习路径） | **54 步** / 27 道思考题 / 28 道随堂测验题 / 62 条参数说明 / 27 条常见误区 | **36 项**，全部通过 | **9 份** docx，共 63 张运行截图；学生报告可一键生成 |

## 目录

- [v0.4.0 更新要点](#changelog)
- [快速开始](#quick-start)
- [教师：一节课怎么用](#teacher-flow)
- [实验清单](#experiments)
- [系统架构](#architecture)
- [目录结构](#structure)
- [界面与交互](#usage)
- [引导与学习路径](#guides)
- [HTTP API 与命令行](#api)
- [构建与自检](#quality)
- [开发规范（spec.md）](spec.md)
- [已知限制与维护约定](#conventions)
- [许可证](#license)

<a id="changelog"></a>

## v0.4.0 更新要点（M2-5 门禁 + 引导参数交回学生）

这一版只做两件教学上的事：**不让没准备的学生直接进仿真台**，**不让平台替学生把参数调好**。两件事都不引入账号体系、不引数据库，身份仍是学生自填的班级/学号/姓名。

1. **进仿真台的门禁（M2-5）**：学生必须「先登录 → 答对当前实验的全部随堂测验题」才能进仿真台。判定由内核 `GET /gate` 给出，依据是 `data/<班级>/<实验>/<学号>.jsonl` 里的判分记录，所以**换浏览器、清缓存、换机器都不影响结论**；未解锁时顶栏「仿真台」页签带红色「锁」，登录框改标题为「先登录，再进仿真台」，随堂测验换成不可关闭的门禁版（答对全部才出现可点的「进入仿真台」）。所有入口（页签、总览按钮、讲义页按钮、`?page=sim` 深链、左栏切实验）收敛到同一个门禁函数，切实验要按新实验重新核验；顶栏改身份会重新核验，不通过退回讲义页。教师带 `?token=`（口令同看板）直接通行，课上演示不必做题；内核没连时退回本地进度核对，并在提示里注明「未自动核验」，既不静默放行也不静默拦截。
2. **引导参数一律由学生自己设置**：删掉了引导面板的「应用此步参数」和参数面板的「恢复默认」，切步与 `?page=sim&step=N` 深链**只换引导、不改参数**；引导里的清单改写为「本步参数（请自己调到这些值）」，只列目标值。连带变化：点「标记完成」时内核判据按学生**真实设置**的参数判定，没调到本步状态就会判不达标、该步不算完成——这才是「动手调参」这条教学要求真正落地的地方。
3. **修 12 位学号让 `/api` 断流**：学号派生的种子让噪声递推在 Int64 溢出（`OverflowException: mul at lcgNext`），表现为刚进仿真台就「仓颉内核 · 未连接 / Failed to fetch」。现在先把状态折回 `[0, 2147483646]` 再递推，`seed=202308343988`、`202301010101` 均正常；另修浏览器偶发空响应导致的假离线（网络级失败自动重试一次）。
4. **回归与冒烟**：`docs/regress-baseline/` 20 张基线按新行为（门禁锁标记、参数不再被预设）重拍；新增 `tools/gate_smoke.ps1`，用 headless Edge + CDP 跑完「未登录 → 登录 → 答错 → 答对全题 → 进入 → 刷新 → 切实验 → 改身份 → 教师令牌」8 个场景。

## v0.3.0 更新要点（M3：机房可运维）

这一版不谈新功能，只解决「搬进机房之后怎么证明它扛得住、怎么保证没改坏、怎么一次装完一个班」这三件事。对应 [spec.md](spec.md) 的 **M3-1 / M3-2 / M3-3**。

1. **并发压测（M3-1）**：内核自带 `bench` 子命令（纯仓颉，用 `spawn` 起 worker，不引外部压测框架）。`SigSysLab.exe bench 40 20` 让 40 个并发各跑 20 轮**学生真实链路**（参数解析 → `n=2048` FFT / RK4 积分 → 序列与指标组装），输出 `count/p50/p95/p99/max/mean` 与结论。本机 24 逻辑核实测：40 并发 FFT P50 59.5 / P95 367.0 ms，80 并发 FFT P50 130.5 / P95 662.9 ms（P95 全在 800 ms 通过线内，P99 在 80 并发时 1072.3 ms，余量说明见 [docs/perf-http.md](docs/perf-http.md)）。HTTP 层另用系统自带 `curl --parallel` 打 40/80 并发各 200 请求：P95 112.7 / 224.1 ms，吞吐 456.9 / 362.4 req/s。
2. **布局与截图回归（M3-2）**：`tools/regress.ps1` 一条命令跑完 20 个页面状态（总览 + 9 个讲义 + 9 个仿真台 + 教师看板）× 1280×720 / 1440×900 / 2560×1440 三档，断言「无页面滚动条 + 文字不被裁切」，再在 1440×900 逐像素比对 `docs/regress-baseline/`，差异超 0.3% 输出差异图。报告在 [docs/regress-report.md](docs/regress-report.md)。这一轮正是靠它发现 720p 下副图卡被 `overflow:hidden` 静默裁掉 10px，改 CSS 后全绿。
3. **绿色包与分发（M3-3）**：`tools/package.ps1` 从 `cjpm.toml` 取版本，一次产出 `dist/SigSysLab-v<版本>-win64/`（exe + 2 个运行时 DLL + LICENSE + `启动.bat` + `教师看板.bat` + `使用说明.txt` + 9 份模板）、同名 zip 和 `SHA256SUMS.txt`，并内置「恰 1 个 exe / 2 个 DLL / 9 份模板 / 两个 bat 纯 ASCII / 占位符全部替换」断言。加 `-TitleBar` 再出一份「带标题栏」变体（`...-win64-titlebar/` + zip + `SHA256SUMS-titlebar.txt`）：`启动.bat` 的默认窗口模式由打包时注入（`@DEFAULT_MODE@` → `fullscreen` 或 `window`），变体双击后是带标题栏的独立应用窗口，包内 `/full` 仍可切回无边栏全屏。`tools/deploy-classroom.ps1 -MachinesFile lab.csv` 用 robocopy 镜像到各机房机器、逐文件核对 SHA-256、可 `-Start` 让每台机器起服务，输出去 `docs/deploy-report.md`。
4. **自检扩到 36 项**：新增「分位口径 1..100 自检 + 2 worker 冒烟计数守恒」，`selftest` 仍 0 失败。
5. **截图回归为什么可信**：脚本先把固定身份写进 `localStorage`（否则首访「登记班级·学号·姓名」遮罩会带着淡入动画进基线），再等 `document.fonts.ready`、连拍至两帧字节一致才落盘——不这么做，同一个讲义状态会在 0.06% 和 11.7% 之间乱跳，回归就等于没跑。

## v0.2.0 更新要点（M2：能自动评分、自动出报告）

这一版把考核闭环补齐，SigSysLab 从「一节课能跑起来」变成「一节课能判分交差」：随堂测验由内核判分，评分口径收进一份 `rubric.json`，每人的报告和全班的归档都能一键出。对应开发规范 [spec.md](spec.md) 的 **M2-1 / M2-2 / M2-3 / M2-4**。

1. **可判分题库（M2-1）**：9 个实验共 **28 道随堂测验题**（实验六 4 题，其余各 3 题），覆盖单选、多选、数值填空。题干与选项由 `GET /quiz` 下发，**答案与容差只在内核里**，交卷走 `POST /quiz`；答错当题立刻给解析，同题重答取最高分、不刷分，进度存在本地，换机器再答不影响已得分。
2. **单一事实源评分（M2-2）**：仓库根 `rubric.json` 是唯一口径——步骤完成度 40 + 指标达标度 30 + 思考题 20 + 报告完整度 10，15 条指标容差也写在里面（缺失时用内嵌副本兜底）。前端 KPI、教师看板、CSV、个人报告共用同一个 `scoreOf()`，改权重只改这一个文件；删掉某一维时其余按比例归一，不留「不满 100%」的空档。
3. **报告自动生成（M2-3）**：教师看板每行「下载报告」直出 `.docx`（`GET /report`）。内核按该生本次提交的参数重算指标，把**参数预设、实测指标、现象解释、身份信息、全部截图**填进原有模板的对应位置，判据命中的步骤顺带写入「内核判据「…」核验为达标」；图片数量与版式一张不变，缺图的槽位用「此步截图未采集」占位图。模板在交付包里以 `templates/*.sigpkg` 随包分发（9 份，2.2 MB），运行期由纯仓颉完成 token 替换与 ZIP 组装。
4. **归档导出（M2-4）**：看板「归档 ZIP」（`GET /archive.zip`）一次打包全班，每人一个目录 `报告.docx + 结果.json + 截图/shot-N.png`，根目录附 13 列 `成绩.csv`（UTF-8 BOM）和 `归档说明.txt`；ZIP 由仓颉按 store 方式自写（CRC32 按标准向量自检），时间戳固定，同样输入出同样字节。
5. **截图进报告**：仿真台新增「上报截图」，把当前波形合成为 1440×900 PNG 以原始字节上传（`POST /shot`，≤ 4 MB、校验 PNG 签名、先写临时文件再改名），这张图同时进个人报告与全班归档。
6. **自检扩到 36 项**：新增「rubric 判据与权重归一」「三题型判分且答案不下发」「四维评分满分 100 与缺项 0」「ZIP CRC 标准向量与 PK 头尾」「9 份模板 + docx 身份/参数替换」五条断言，`selftest` 仍 0 失败。

<p align="center">
  <img src="docs/shot-teacher.png" alt="教师看板：按班级与实验汇总学生进度" width="960">
</p>

## v0.1.1 更新要点（M1 补完）

这一版把 M1 剩下的三块补齐，SigSysLab 从「能交记录」变成「一节课能真正跑起来」：学生要过判据才能标完成，教师在浏览器里看全班进度并导 CSV，还能让整班学生机连教师机。对应开发规范 [spec.md](spec.md) 的 **M1-4 / M1-5 / M1-6**。

1. **课中检查点（M1-4）**：15 条判据按「步号 → 内核指标」挂在 9 个实验上（例如实验四第 2 步「最大超调量 ∈ [0.140, 0.240]」）。点「标记完成」时前端先请求 `GET /check`，**阈值只在仓颉内核里**，前端只拿到「通过 / 未通过 + 实测值 + 判据文本」。不达标时按钮不置完成、判据块转红写出差异（实测 0.251 高于上界 0.240），并联带一条 `verdict:"fail"` 记录；没有硬判据的步骤按「以图上现象为准」放行。
2. **教师看板（M1-5）**：`?page=teacher` 按「班级 / 实验」两级筛选，列出每人的完成步数、达标率、提交/失败次数、最近提交时间、用时与种子，顶部汇总学生数、达标步骤数、人均达标步、整班完成率；「导出 CSV」直出带 UTF-8 BOM 的表格（列序见 spec §7），Excel 双击即开。
3. **局域网与访问控制（M1-6）**：教师机 `serve` 启动即打印「学生访问 http://192.168.x.x:端口/」，学生机直接输这个地址就能用；`SIGSYSLAB_LAN` 可手工覆盖。`/board`、`/export.csv` 需要教师口令（`?token=` 或 `X-SigSysLab-Token`，缺省 `teacher`，`SIGSYSLAB_TOKEN` 可改，错则 403）；`Access-Control-Allow-Origin` 由 `*` 收紧为「只反射 localhost 与私有网段」，跨站脚本拿不到学生数据。
4. **自检扩到 30 项**：新增「15 条判据用预设参数可复现达标、占空比 0.3 必被拦」与「看板聚合（达标步去重 / 坏行跳过 / 用时 / BOM / 列序 / 路径穿越）」两条断言，`selftest` 仍 0 失败。

上一版 **v0.1.0（M1 前半）** 的内容：`POST /submit` 记录接口、班级/学号/姓名登记、参数种子与防抄、`GET /api` 回传 `seed` 与实参；更早的 v0.0.8（实验四悬停读数「直流分量 D」）、v0.0.7（悬停附带均值、构建脚本 BOM 兼容）、v0.0.6（吉布斯直流分量丢失、绘图拖拽一拖就飞、热力图读数错位、Service Worker 未注册）也全部包含在本包中。

<a id="quick-start"></a>

## 快速开始

### 方式 A：绿色发布包（推荐，零依赖）

适用于未安装仓颉工具链的 Windows x64 电脑，**无需联网**。解压 `SigSysLab-v0.4.0-win64.zip` 后目录内共 7 个文件 + 1 个模板目录（另附 `SHA256SUMS.txt` 供核对）：

```
SigSysLab-v0.4.0-win64/
├─ SigSysLab.exe              主程序（内核 + HTTP + 内嵌前端）
├─ libcangjie-runtime.dll     仓颉运行时，必须与 exe 同目录
├─ libboundscheck.dll         仓颉运行时依赖
├─ 启动.bat                    双击启动：最小化起服务 + 按包内默认模式开界面（可带 /tab /window /full /nobrowser /netinfo）
├─ 教师看板.bat                双击直进教师面板（服务没起就自动起，可带 /class /exp /token /port /start /url）
├─ 使用说明.txt                端口、入口链接、教师口令、局域网学生访问、常见问题
├─ templates/                 9 份报告模板容器（*.sigpkg），缺了「下载报告」会 404
└─ LICENSE
```

双击 **`启动.bat`**，浏览器会自动打开 `http://127.0.0.1:8771/`。首次进入会弹出「登记班级 · 学号 · 姓名」，保存后顶栏常驻显示，随时可点开修改；学号同时用作**参数种子**。关闭服务：在任务管理器中结束 `SigSysLab.exe` 即可。

学生提交的学习记录落在 exe 同目录的 `data\<班级>\<实验>\<学号>.jsonl`（每行一条、只追加），教师直接用记事本或 Excel 打开即可；也可用环境变量 `SIGSYSLAB_DATA` 指到共享盘，例如在启动前 `set SIGSYSLAB_DATA=\\教师机\SigSysLab\data`。`data/` 已在 `.gitignore` 中，不会进仓库。

### 方式 B：源码运行（需仓颉工具链）

```powershell
# 需要 cjc / cjpm 1.0.6 已在 PATH 中
cd D:\wbSpace\SigSysLab

.\run.ps1                       # 增量编译 → 起服务（8771）→ 应用窗口打开
.\run.ps1 -Rebuild              # 强制重打包 web/ → src/web_assets.cj 并完整编译
.\run.ps1 -Port 8780            # 换端口
.\run.ps1 -NoBrowser            # 只起服务
.\run.ps1 -TabMode              # 用普通浏览器标签页打开（默认应用窗口）
.\run.ps1 -Kiosk                # 全屏无边框（连标题栏都没有）
.\run.ps1 -Stop                 # 停止服务
```

双击 `run.cmd` 等价于 `.\run.ps1`。手工构建：`.\tools\build_assets.ps1` 生成 `src/web_assets.cj`，再 `cjpm build`，产物在 `target\release\bin\main.exe`。

> `run.ps1` 必须保存为 **UTF-8 with BOM**：否则 Windows PowerShell 5.1 会按 ANSI 解码中文注释而报“数组索引表达式丢失”。

<a id="teacher-flow"></a>

## 教师：一节课怎么用

1. **教师机起服务**：双击 `启动.bat`（或 `main.exe serve 8771`）。控制台会打印三行地址——本机 `http://127.0.0.1:8771/`、**学生访问 `http://<局域网IP>:8771/`**、教师看板 `http://127.0.0.1:8771/?page=teacher&token=teacher`。IP 是内核扫 `ipconfig` 自动挑出的私有网段地址（跳过 `127.` 与自动分配的 `169.254.`），不对就 `set SIGSYSLAB_LAN=192.168.2.32` 后再启动；也可随时 `main.exe netinfo` 查一次。
2. **学生机进页面**：同一局域网内用浏览器打开「学生访问」地址，按「登录（班级 · 学号 · 姓名）→ 随堂测验 → 仿真台」的顺序走：随堂测验全部答对之前，「仿真台」页签带锁、点不进去。记录落在教师机的 `data\<班级>\<实验>\<学号>.jsonl`。
3. **过判据才准标完成**：仿真台每个有判据的步骤，点「标记完成」会先过内核判据；不达标时判据块转红写明差多少，并记一条失败，避免「一路点完成但没看波形」。讲义页右上角「随堂测验」是内核判分的思考题（单选/多选/数值填空，答错给解析），仿真台的「上报截图」把当前波形合成 1440×900 PNG 存到教师机的 `data` 下，报告与归档都用这张图。
4. **看板看进度**：教师机打开 `?page=teacher`，输入口令（缺省 `teacher`，可用 `set SIGSYSLAB_TOKEN=你的口令` 改；口令会随 URL 保存，刷新免再输），按班级 / 实验筛选，看每人完成步数、达标率、提交与失败次数、最近提交时间、用时。
5. **课后出报告与归档**：看板每行「下载报告」出该生的 `.docx`（参数、指标、截图、判据结论已填好，第三/五/八章的示例文风段落请学生按本人实测改写）；「归档 ZIP」把全班打成一个压缩包——每人 `报告.docx + 结果.json + 截图/`，根目录附 13 列 `成绩.csv` 与 `归档说明.txt`。评分口径与权重见仓库根 `rubric.json`（步骤 40 + 指标 30 + 思考题 20 + 报告 10），改权重只改这一份文件。
6. **访问控制**：`/board` 与 `/export.csv` 必须带口令；跨域只对 `localhost` 与私有网段放行，公网页面拿不到数据。**平台仍无 HTTPS 与账号体系，只在可信校园网内使用**，不要直接映射到公网。
7. **二维码**：本轮未做（纯仓颉 QR 编码 + 本机解码验证成本过高），先用「投屏/口述局域网地址 + 学生手输」；计划随 M3-3 部署包一起补。

<a id="experiments"></a>

## 实验清单

| # | 实验 | 核心算法 | 步骤 | 时长 | 主要可调参数 |
| :--: | --- | --- | :--: | :--: | --- |
| 01 | 典型信号与基本运算 | 阶跃/冲激/正弦/指数、时移/反褶/尺度变换 | 6 | 15 min | 信号类型、幅值、频率、时移、尺度 |
| 02 | 卷积与 LTI 系统响应 | 离散卷积、冲激响应、零状态响应 | 5 | 20 min | 两路信号、系统长度、卷积核 |
| 03 | FFT 频谱分析与窗函数 | FFT/DFT、幅度/相位谱、窗函数旁瓣 | 6 | 25 min | 频率、采样点数、窗型、对数谱 |
| 04 | 傅里叶级数与吉布斯现象 | 傅里叶系数、有限项合成、超调量 | 5 | 20 min | 波形（方波/三角/锯齿）、谐波项数 K、占空比、**显示周期数** |
| 05 | 滤波器与频率响应 | FIR 窗函数法、RC/谐振器 IIR、\|H(f)\| | 6 | 25 min | 滤波类型、阶数、截止频率、窗型、极点半径 |
| 06 | 采样定理与信号重建 | 采样、量化、sinc/零阶保持重建、混叠 | 6 | 25 min | 信号频率、采样率、采样点数、量化位数、重建核半宽 |
| 07 | 幅度调制与频谱搬移 | DSB/AM、载波、频谱搬移、包络检波 | 5 | 20 min | 基带频率、载波频率、调制度、采样率 |
| 08 | 三大变换域（FT / LT / ZT） | 傅里叶/拉普拉斯/Z 变换、零极点、ROC、热力图 | 7 | 25 min | 变换域、阻尼、极点半径、频率/复平面范围 |
| 09 | 状态空间与状态轨迹 | 状态方程、RK4 数值积分、能控/能观、相平面 | 8 | 30 min | A 矩阵元素、输入方式、初值、反馈增益、时间跨度 |

每个实验都有 **实验讲义**（目标 / 预备知识 / 核心公式 / 原理解读 / 观察提示 / 结论判据 / 常见误区 / 参数速查 / 思考题）与 **仿真台**（参数面板 + 主图 + 子图 + 量化指标 + 内核观察提示 + 分步引导）。

配套 **13 页幻灯片教程**：`docs/SigSysLab 使用教程.pptx` —— 从绿色包解压启动走到「选实验 → 读讲义 → 进仿真台 → 应用参数 → 核对完成」，含三个视图分工、引导按钮用法、实验四吉布斯五步示范、图上六种操作与教学部署常见问题，可直接投屏讲解。

<p align="center">
  <img src="docs/shot-sim.png" alt="仿真台：实验 04，K=40，显示周期数=5" width="900">
</p>

<a id="architecture"></a>

## 系统架构

```
┌──────────────────────────── 浏览器（无框架） ────────────────────────────┐
│  index.html   三视图骨架：总览 / 实验讲义 / 仿真台                        │
│  style.css    高度链 + 多栏流 + 分档 clamp + 按比例微缩（零滚动条）        │
│  charts.js    Canvas 2D 绘图：折线 / 散点 / 杆状谱 / 热力图 / 相平面       │
│  labs.js      9 个实验的控件定义、步骤预设、引导文案（前端元数据）        │
│  app.js       视图切换、参数读写、URL 深链、fit 布局算法、进度存储        │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │  GET /api?exp=<key>&<参数>
┌───────────────────────────────▼─────────────────────────────────────────┐
│  仓颉后端（单文件发布，前端以 Base64 内嵌）                              │
│  app_server.cj        HTTP 服务、路由、静态资源、POST /submit、CORS 与口令 │
│  app_experiments.cj   9 个实验的编排：采样点、序列、指标、提示           │
│  app_guides.cj        54 步引导书、思考题、参数说明、误区、15 条判据      │
│  app_check.cj         课中检查点：按步取判据、比对内核指标、给差异说明    │
│  app_board.cj         教师看板：聚合 jsonl → 汇总行 / CSV（带 BOM）       │
│  app_net.cj           局域网 IP 探测、教师口令、CORS 白名单              │
│  app_seed.cj          参数种子：按学号派生个体化扰动（防抄、可复现）      │
│  app_records.cj       提交记录的 JSON 解析、字段校验与 data/ 落盘         │
│  core_*.cj            数值内核：FFT、卷积、FIR/IIR、采样重建、FT/LT/ZT、RK4 │
│  app_bench.cj        并发压测：分位统计、多 worker 压测（bench 命令）      │
│  app_selftest.cj      36 项数值/接口自检（selftest 命令）                 │
└─────────────────────────────────────────────────────────────────────────┘
```

<a id="structure"></a>

## 目录结构

```
SigSysLab/
├─ src/                     仓颉后端（数值内核 + HTTP + 内嵌前端）
│  ├─ main.cj               命令行入口：serve / selftest / netinfo / export / guide …
│  ├─ app_*.cj              服务、实验编排、引导与判据、检查点、看板、局域网、状态空间、种子、提交记录、
│  │                        题库（app_quiz）、评分（app_score）、报告（app_report）、归档（app_zip）、
│  │                        截图（app_shot）、自检
│  ├─ core_*.cj             信号、卷积、傅里叶、滤波、采样、变换、状态
│  ├─ web_assets.cj         由 tools/build_assets.ps1 生成的前端内嵌资源
│  ├─ rubric_asset.cj       rubric.json 的内嵌副本（由 build_assets.ps1 生成，兜底用）
│  └─ report_asset.cj       报告占位图与总览页图的内嵌常量（由 build_assets.ps1 生成）
├─ web/                     前端源码（Canvas，无框架）
│  ├─ index.html            三视图骨架
│  ├─ style.css             布局与响应式分档
│  ├─ charts.js             绘图引擎
│  ├─ labs.js               实验控件与前端元数据
│  ├─ app.js                视图 / 参数 / 布局算法
│  ├─ sw.js                 Service Worker
│  ├─ manifest.webmanifest  PWA 清单（standalone，无浏览器 UI）
│  └─ README.md             前端设计说明（分档策略、fit 算法、隐藏视图守卫）
├─ tools/                   开发脚本
│  ├─ build_assets.ps1      web/ + rubric.json + 报告图 → src/*_asset.cj（Base64 内嵌）
│  ├─ prepare_templates.py  reports/*.docx → build/templates/*.sigpkg（token 化模板容器，改模板后必跑）
│  ├─ rebuild.ps1           编译 + 打包 + 重启
│  ├─ cdp_shot.ps1          CDP 全页截图
│  ├─ cdp_probe.ps1         布局几何探针（溢出量、缩放比）
│  ├─ bench_http.ps1        HTTP 层并发压测（curl --parallel 40/80 并发）
│  ├─ regress.ps1           布局与截图回归（20 状态 × 三档 + 逐像素比对）
│  ├─ package.ps1           绿色包打包（dist + zip + SHA256SUMS）
│  ├─ deploy-classroom.ps1  机房批量分发与逐机哈希核对
│  ├─ 教师看板.bat           一键进教师面板（自检服务、可选班级/实验/口令，随绿色包分发）
│  └─ cdp_smoke.ps1         前端冒烟测试（控制台报错、关键 DOM）
├─ scripts/                 仓库校验：verify_repo.py、社交预览生成
├─ packaging/               打包源文件：启动.bat、使用说明.txt（含 @VERSION@ 占位）
├─ dist/                    绿色发布包（exe + 运行时 DLL + templates/ + 启动.bat + 教师看板.bat + SHA256SUMS.txt）
├─ build/templates/         9 份 .sigpkg 模板容器（由 prepare_templates.py 生成）
├─ assets/                  报告用图：report-overview.png、report-placeholder.png
├─ data/                    学生提交记录（运行时生成，按班级/实验/学号分目录，已忽略）
├─ spec.md                  开发规范：里程碑、接口契约、落盘格式、DoD
├─ docs/                    预览图、界面截图与《SigSysLab 使用教程.pptx》
├─ reports/                 9 份实验报告（docx，含运行截图，同时是报告模板源）
├─ rubric.json              评分口径唯一事实源（权重 40/30/20/10 + 15 条指标容差）
├─ run.ps1 / run.cmd        一键运行
└─ cjpm.toml                仓颉工程定义（version 0.3.0，cjc 1.0.6）
```

<a id="usage"></a>

## 界面与交互

- **三个视图**：顶部导航或 URL 直达——`?page=home`（总览）、`?exp=gibbs&page=doc`（讲义）、`?exp=gibbs&page=sim&step=1`（仿真台第 1 步）；教师端另有 `?page=teacher`（看板，需口令）。
- **拖动即时重算**：参数面板上的滑杆/下拉变更后立刻请求内核并重绘，右上角显示「引擎响应 xx ms」。
- **图表操作**：悬停显示读数，滚轮缩放时间轴，按住拖动平移，双击复位；点图例可临时隐藏曲线；「保存图片」导出当前视图 PNG。
- **分步引导**：仿真台右侧 5–8 步引导，每步给出「这一小步要做什么 / 预期现象 / 内核判据」，并列出一份「参数变更」清单——**参数一律由学生在左侧面板自己动手调到位**（不提供一键套用，页面上也没有「恢复默认」），串成一条完整实验路径。
- **课中检查点**：有判据的步骤「标记完成」前会被内核核验——达标才置完成，不达标则判据块转红写明「实测 0.251 高于上界 0.240」，并记一条失败；无判据的步骤以图上现象为准放行。
- **学生身份**：首次进入弹「登记班级 · 学号 · 姓名」，存 `localStorage`，顶栏常驻显示并可随时修改；学号即参数种子。
- **进仿真台的门禁**：学生必须**先登录、并答对当前实验的全部随堂测验题**才允许进仿真台做实验——未登录先弹登录框（「登录并继续」），登录后直接弹门禁版测验（标题写明「进入仿真台前必须完成」，不可关闭，答对全部才出现可点的「进入仿真台」）；顶栏「仿真台」页签在未解锁时带红色「锁」标记。结论由内核 `/gate` 按 `data/<班级>/<实验>/<学号>.jsonl` 里的判分记录给出，所以换浏览器、清缓存、换机器都不影响判断；顶栏改过身份会重新核验，不通过就退回讲义页。教师带 `?token=`（口令同看板）可直接通行，方便上课演示。
- **记录本步**：点「标记完成」时把当前参数、指标与判定 `POST /submit` 到后端，落 `data/<班级>/<实验>/<学号>.jsonl`；接口失败只提示、不影响仿真。
- **教师看板**：`?page=teacher` 一个页面看全班——班级/实验两级筛选、汇总 KPI、逐人明细，导出 CSV；不需要学生身份，也不需要实验栏。
- **进度本地保存**：完成情况写入 `localStorage`（`sigsyslab.progress.v1`），左侧实验列表与底部进度条同步。
- **课内 / 课后分级**：01、02、03、04 四个实验标记「课内必做」，其余为「课后选做」；课内实验的引导条会把超出的步骤标成虚线并注明「课后」，条上方直接写明「课内完成前 N 步即可」。
- **课前自测**：每个实验的讲义右栏有 3 道单选题，点选项即时判分并给出解析，答对数计入同一份本地进度（`pre` 字段），适合上课前 3 分钟过一遍。
- **随堂测验（判分）**：讲义页右上角「随堂测验 N/3」，弹出内核下发的题目——单选、多选、数值填空三种，答案与容差只在仓颉侧；答错当题给出解析，进度存本地、同题取最高分，交卷记录以 `verdict:"quiz"` 落进同一条 jsonl。
- **上报截图**：仿真台顶部「上报截图」把当前两幅子图合成 1440×900 PNG 上传（`POST /shot`），落 `data/<班级>/<实验>/<学号>/shot-<步>.png`；报告与归档用的就是这张图，缺图时报告里显示「此步截图未采集」占位。
- **个人报告与归档**：教师看板每行「下载报告」出 `.docx`，「归档 ZIP」打包全班（每人 `报告.docx + 结果.json + 截图/`，根目录 `成绩.csv` + `归档说明.txt`）；评分口径与四维权重来自 `rubric.json`，看板 KPI、CSV、报告共用同一份计算。
- **无边框呈现**：`run.ps1` 默认应用窗口；`-Kiosk` 全屏；也可在浏览器里「安装此应用」（manifest 已声明 `display: standalone`）。

<p align="center">
  <img src="docs/shot-doc.png" alt="实验讲义页：实验 04" width="900">
</p>

<a id="guides"></a>

## 引导与学习路径

9 个实验共 **54 步**、**205 分钟**：01→09 由「看波形」到「看变换域」再到「看状态」，每步都列出要调的参数，学生在参数面板里自己设置到位。引导书同时以 JSON 内嵌在 API 响应的 `guide` 字段中，便于二次开发或生成讲义文档。

<a id="api"></a>

## HTTP API 与命令行

### HTTP

```
GET /api?exp=<key>&<参数名>=<值>&...
```

返回：

```jsonc
{
  "ok": true,
  "title": "实验四 · 傅里叶级数与吉布斯现象",
  "xlabel": "时间 t / s", "ylabel": "幅度",
  "xlabel2": "谐波次数 k", "ylabel2": "谐波幅度 |Ck|",
  "note": "……原理解读……",
  "series": [{ "name": "理想周期波形", "style": "line", "color": "#8b93a7", "x": [0, 0.001953], "y": [1, 1], "panel": 0 }],
  "metrics": [{ "k": "最大超调量", "v": 0.184058 }],
  "hints":   ["把 K 从 1 逐步加到 40，观察跳变附近振荡宽度变窄但峰值超调几乎不变。"],
  "seed":    2023010101,                                  // 实际生效的种子（0 表示未启用）
  "params":  { "wave": "square", "K": 6, "duty": 0.5 },   // 实际生效参数（可能已被种子微调）
  "guide":   { "exp": "gibbs", "steps": [], "qa": [], "paramsDoc": [], "pitfalls": [] }
}
```

`exp` 取值：`signal` / `convolution` / `fourier` / `gibbs` / `filter` / `sampling` / `modulation` / `transform` / `state`。

`seed` 缺省时按学号派生：同一组 `seed | exp | 参数名` 得到同一扰动，连续量最多调 2 个（≤ ±3%），`K` 只挪 1 档，`duty / N / n / fs` 不动。

### 学生提交 `POST /submit`

```jsonc
POST /submit
{ "sid": "2023010101", "name": "张三", "class": "信号2301",
  "exp": "gibbs", "seed": 2023010101, "step": 2,
  "params": { "wave": "square", "K": 7 },
  "metrics": [{ "k": "最大超调量", "v": 0.1884 }],
  "verdict": "pass" }
```

- 成功：`200 {"ok":true,"saved":1,"path":"data/信号2301/gibbs/2023010101.jsonl"}`
- 字段校验失败：`400 {"ok":false,"error":"sid 非法"}`（`sid` 1–32 位、`name`/`class` 非空、`exp` 必须是 9 个 key 之一、`step` 1–99、`verdict` ∈ `pass|fail|skip`）
- 非 POST：`405`；请求体超 64 KB：`413`；落盘失败：`500`（服务不中断）

记录行按固定字段顺序写入（`sid/name/class/exp/seed/step/params/metrics/verdict/ts/recv/ip/ua`），`recv` 是服务器接收时间（带时区），`ua` 截断到 120 字节。前端「标记完成」按钮即调此接口，失败时只提示、不影响仿真。

### 课中检查点 `GET /check`

```
GET /check?exp=gibbs&step=2&wave=square&K=7&duty=0.5&seed=2023010101
```

```jsonc
{ "ok": true, "exp": "gibbs", "step": 2, "judged": true, "pass": false,
  "judge": "最大超调量 ∈ [0.140, 0.240]", "metric": "最大超调量", "actual": "0.251",
  "msg": "实测 0.251 高于上界 0.240（判据 最大超调量 ∈ [0.140, 0.240]）" }
```

- 阈值只存在内核（`src/app_guides.cj` 的 `JudgeDef`），`guide.steps[i].judge` 只下发展示文本，前端改源码也伪造不了判据。
- `judged:false` = 该步没有硬判据，前端按「以图上现象为准」放行；`step` 越界或实验未知返回 `{ok:false,error:…}`。
- 共 15 条判据：signal 1/2、convolution 1/2、fourier 1/6、gibbs 2/3、filter 3、sampling 2、modulation 1、transform 3/4、state 2/8。

### 教师看板与导出

```
GET /board?class=信号2301&exp=gibbs&token=teacher        → 每人汇总（JSON）
GET /export.csv?class=信号2301&exp=gibbs&token=teacher   → text/csv; charset=utf-8（带 BOM）
GET /netinfo                                            → {"ok":true,"port":8771,"lan":"192.168.2.32","urls":[…]}
```

- 口令来源：`?token=` 或请求头 `X-SigSysLab-Token`；缺省 `teacher`，可用 `SIGSYSLAB_TOKEN` 覆盖；错误返回 `403`（`/netinfo` 不需要口令）。
- `/board` 返回 `classes`（data 下班级）、`exps`（该班已提交的实验）、`students/submits/passedSteps/stepTotal` 与 `rows[]`（`sid/name/pass/fail/submits/seed/steps[]/total/first/last/minutes`），按学号升序，坏行跳过，达标步按 `(学号, 步号)` 去重。
- 学生机跨域访问时，`Access-Control-Allow-Origin` 只反射 `localhost / 127.0.0.1 / [::1]` 与私有网段（10.x / 172.16–31.x / 192.168.x），其他 Origin 不发 CORS 头，`OPTIONS` 预检直接 403。

### 评测闭环（M2）：题库 / 评分 / 报告 / 归档

```
GET  /quiz?exp=gibbs                      → 题目（题干、选项、题型；不含答案与容差）
POST /quiz                                 → 交卷判分 {"sid","class","exp","qid","answer"} → {ok,score,correct,explain}
GET  /rubric                               → {"weights":{"steps":40,"metrics":30,"quiz":20,"report":10},"quizTotal":3,"judges":15,"rubric":{…}}
POST /shot?class=&exp=&sid=&step=          → 原始 PNG 字节（≤ 4 MB，校验 PNG 签名）→ {"ok":true,"path":…}
GET  /report?token=&class=&exp=&sid=&name= → application/vnd.openxmlformats-officedocument.wordprocessingml.document（个人报告 docx）
GET  /archive.zip?token=&class=&exp=       → application/zip（全班归档）
```

- **题库**：9 个实验共 28 题（实验六 4 题，其余各 3 题），三种题型——`single` / `multi`（全对才得分）/ `number`（带容差）。`GET /quiz` 永不下发 `answer`/`tol`，判分只在内核侧完成，前端改源码也拿不到答案。
- **评分**：`rubric.json` 是唯一口径，`scoreOf()` 输出四维百分比与加权总分（步骤 40 + 指标 30 + 思考题 20 + 报告 10）；报告维度口径 = 已采集截图数 ÷ 步骤数。`weights` 之和 ≠ 100 时内核按比例归一，缺项按 0 计。
- **报告**：填 `参数预设 / 实测指标 / 现象解释 / 身份 / 全部截图` 五类位置，图片数量与版式不变；命中判据的步骤追加「内核判据「…」核验为达标/未达标」。模板来自随包的 `templates/*.sigpkg`（缺失返回 404），生成结果同时落 `data/<班级>/<实验>/<学号>/报告.docx`。
- **归档**：每人 `报告.docx + 结果.json + 截图/shot-N.png`，根目录 13 列 `成绩.csv`（UTF-8 BOM）与 `归档说明.txt`；ZIP 由仓颉自写（store、CRC32、固定 1980-01-01 时间戳，同输入同字节）。
- 口令：`/board`、`/export.csv`、`/report`、`/archive.zip` 需 `?token=` 或 `X-SigSysLab-Token`；`/quiz`、`/rubric`、`/shot` 学生端可直连（`/shot` 只校验班级/学号/实验/步号合法性）。

### 入口门禁 `GET /gate`

```
GET /gate?class=信号2301&exp=gibbs&sid=2023010101        → 学生自身的入口状态
GET /gate?exp=gibbs&token=teacher                         → 教师口令直接放行
```

```jsonc
{ "ok": true, "exp": "gibbs", "logged": true, "total": 3, "done": 2,
  "missing": [3], "teacher": false, "allow": false }
```

- `allow` = 已登录且本实验随堂测验**全部答对**，或口令正确（此时 `teacher:true`）；`missing` 是还没答对的题号，前端直接显示「已答对 2 / 3 题」。
- 判定只读 `verdict:"quiz"` 且 `score > 0` 的记录，同一题重答多次只算一次；`class` / `sid` 缺失或含路径穿越字符一律按未登录处理。
- 这是教学流程门禁，不是账号体系：身份仍是学生自填的班级/学号，只用于把记录归到本人名下。

### 命令行（同一个 exe）

```bash
SigSysLab.exe serve 8771          # 启动 HTTP 服务（默认端口 8770），并打印学生访问地址与教师看板 URL
SigSysLab.exe selftest            # 36 项数值/接口自检
SigSysLab.exe netinfo             # 打印本机局域网 IP 与可访问 URL（排障用）
SigSysLab.exe experiments         # 列出 9 个实验 key
SigSysLab.exe guide gibbs         # 输出某实验的引导书 JSON
SigSysLab.exe guides              # 输出全部实验的学习路径总览
SigSysLab.exe export gibbs "wave=square&K=20&periods=5" out.json   # 导出结果
SigSysLab.exe bench 40 20        # 并发压测：40 个 worker 各 20 轮（n=2048 FFT + RK4），输出 P50/P95/P99 与结论
```

<a id="quality"></a>

## 构建与自检

| 环节 | 命令 | 说明 |
| --- | --- | --- |
| 打包前端 | `.\tools\build_assets.ps1` | 把 `web/`、`rubric.json`、报告用图转成 Base64 常量写入 `src/web_assets.cj` / `rubric_asset.cj` / `report_asset.cj` |
| 打包模板 | `python tools\prepare_templates.py` | `reports/*.docx` → `build/templates/*.sigpkg`（仅在改过报告模板时需要，产物随包进 `dist/.../templates/`） |
| 编译 | `cjpm build` | 产物 `target\release\bin\main.exe`（约 7.5 MB） |
| 一键重建 | `.\run.ps1 -Rebuild` | 打包 + 编译 + 重启服务 |
| 数值自检 | `main.exe selftest` | 36 项：FFT 峰值、卷积结合律、滤波器增益、采样重建、FT/LT/ZT 极点映射、状态叠加律与能控能观，参数种子可复现、结果回传实参、提交记录校验，检查点判据可复现 / 教师看板聚合与 CSV 导出，以及评分口径归一、题库判分不下发答案、四维评分、ZIP CRC、9 份报告模板填充 |
| 仓库校验 | `python scripts/verify_repo.py` | 内嵌资源与 `web/` 内容一致（换行按 LF 归一）、9 份 docx 完整、`dist/` 发布包齐备、总览页自检项数 = `selftest` 实际通过项数 |
| 前端冒烟 | `.\tools\cdp_smoke.ps1` | 三视图切换、控制台报错、关键 DOM 与图表挂载 |
| 布局回归 | `.\tools\cdp_probe.ps1` | 单个页面状态的溢出量、缩放比、列高（改布局时先用它定位） |
| 全量回归 | `.\tools\regress.ps1` | 20 个状态 × 三档分辨率的零滚动条/无裁切断言 + 1440×900 逐像素比对，报告 `docs/regress-report.md`；`-UpdateBaseline` 重拍基线，`-Only doc-gibbs` 单跑 |
| 并发压测 | `main.exe bench 40 20` / `.\tools\bench_http.ps1` | 内核侧走 `spawn` 多 worker，HTTP 侧用 `curl --parallel`；数据记入 `docs/perf-http.md` |
| 打包发布 | `.\tools\package.ps1` | 产出 `dist/SigSysLab-v<版本>-win64/`、同名 zip 与 `SHA256SUMS.txt`，版本取自 `cjpm.toml` |
| 打包（含标题栏变体） | `.\tools\package.ps1 -TitleBar` | 额外产出 `dist/SigSysLab-v<版本>-win64-titlebar/`（双击开有标题栏的应用窗口）与同名 zip，清单 `SHA256SUMS-titlebar.txt`；两份包内容一致，只差 `启动.bat` 的默认窗口模式 |
| 机房分发 | `.\tools\deploy-classroom.ps1 -MachinesFile lab.csv` | robocopy 镜像到 `\\<主机>\C$\SigSysLab`，逐文件核对 SHA-256，`-Start` 远程起服务 |

GitHub Actions（`.github/workflows/ci.yml`）在 Linux 上跑仓库校验，在 Windows 上直接运行 `dist/` 里的 exe 做 `selftest` 与 `experiments` 检查。

<a id="conventions"></a>

## 已知限制与维护约定

- **平台**：发布包仅提供 Windows x64；源码理论上可跨平台编译，但 `run.ps1` 与浏览器应用窗口逻辑依赖 Windows。`tools/deploy-classroom.ps1` 走 `C$` 管理共享，要求当前账号对目标机有管理员权限（未开共享或权限不足会报「拒绝访问」）。
- **零滚动条是硬约束**：新增内容必须先进「高度链」，再靠多栏流与按比例微缩装下，不要用 `overflow:auto` 兜底。`web/README.md` 记录了分档断点与 `fitRail / fitScroll / fitDocMain` 的约定。
- **隐藏视图不做尺寸判定**：视图 `display:none` 时容器高度为 0，布局算法需先判断可见性（`docVisible()`），否则缩放比会被压到下限并残留。
- **技术栈优先仓颉**：新增接口、校验、统计、导出先写在仓颉侧（`core_*.cj` / `app_*.cj`）；不引入运行时旁挂进程，开发期脚本（`scripts/*.py`、`tools/*.ps1`）不进交付包。规范见 [spec.md §15](spec.md)。
- **`tools/gen_labs.js` 会覆盖手改内容**：`web/labs.js` 早期由旧快照生成，现已手工维护，重跑该脚本前请先确认。
- **前端改动后缓存**：`web/sw.js` 的 `CACHE` 名（当前 `sigsyslab-shell-v10`）需随发布递增，否则老用户可能拿到旧壳。
- **报告模板随包**：`templates/*.sigpkg` 必须与 exe 同目录；改过 `reports/*.docx` 就先重跑 `prepare_templates.py` 再打包，否则包里仍是旧模板（`/report` 会 404 或填错位）。模板内部的守恒约束（`P/M/E/表行` 数量相等、媒体数 = 步数 + 1）由 `selftest` 与 `verify_repo.py` 双重守着。
- **编码约定**：`run.ps1` 必须 UTF-8 with BOM；`启动.bat` 必须纯 ASCII + CRLF（避免 cmd 代码页乱码）。
- **字节一致**：`.gitattributes` 把 `web/` 设为 `text eol=lf`、`*.bat` 设为 `-text`。前端资源统一以 LF 入库，`scripts/verify_repo.py` 比较内嵌 Base64 时会先把 CRLF 归一成 LF，所以在 Windows 与 Linux 检出都能通过；`tools/build_assets.ps1` 同样按 LF 编码。改完前端请重跑该脚本。
- **提交记录目录**：`data/` 由 `serve` 进程的工作目录决定，绿色包里在 exe 同目录；被 `SIGSYSLAB_DATA` 覆盖时以该变量为准。仓库内已忽略 `data/`，不要把学生数据提交上来。
- **局域网假设**：只监听 HTTP、只在可信校园网内使用。教师看板与 CSV 已有口令（`SIGSYSLAB_TOKEN`，缺省 `teacher`）、CORS 已收紧到本机与私有网段，但**仍无 HTTPS、无账号体系**；学生提交接口本身不校验口令（「谁都能交」是刻意取舍，保证断网也能留痕），不要把端口直接映射到公网。
- **二维码仍未做**：M3-3 已交付绿色包与机房分发脚本，但「学生机扫码进入」还是没做——纯仓颉实现 QR 编码并本机解码验证的成本高于收益，局域网地址仍靠启动时打印 + `netinfo` 子命令获取，学生手输。

<a id="license"></a>

## 许可证

[MIT License](LICENSE) © 2026 bandun (SigSysLab)
