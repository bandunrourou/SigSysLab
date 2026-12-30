<div align="center">

![alt text](icon-192.png)

# 信号与系统虚拟仿真实验平台


基于 **仓颉编程语言（Cangjie 1.0.6）** 的信号与系统交互式虚拟仿真实验平台

![Cangjie](https://img.shields.io/badge/Cangjie-1.0.6-blue) ![Release](https://img.shields.io/badge/Release-v0.1.0%20pre-orange) ![Self--test](https://img.shields.io/badge/Self--test-28%2F28-green) ![One--screen](https://img.shields.io/badge/UI-%E4%B8%80%E5%B1%8F%E6%97%A0%E6%BB%9A%E5%8A%A8%E6%9D%A1-9cf) ![License](https://img.shields.io/badge/License-MIT-blue) ![Platform](https://img.shields.io/badge/Platform-Windows%20x64-orange)

</div>

> **最新预发布 [v0.1.0 Pre-release](https://github.com/bandunrourou/SigSysLab/releases/tag/v0.1.0)** ·
> [下载 Windows x64 绿色包（zip，2.5 MB）](https://github.com/bandunrourou/SigSysLab/releases/download/v0.1.0/SigSysLab-v0.1.0-win64.zip) ·
> [GitCode 镜像](https://gitcode.com/bandun/SigSysLab) ·
> SHA-256 `2cdde5b753a4ca68766f8f48bdbc3571f5d8e5826e8c7689a96235c025c3793c`
>
> 版本编号自 **v0.0.6** 起改用 `0.0.x` 预发布序列；**v0.1.0 起新增接口（`POST /submit`、参数种子），按 spec §11.2 升到 `0.1.x`**。上一版正式发布仍是 [v1.0.6](https://github.com/bandunrourou/SigSysLab/releases/tag/v1.0.6)，上一预发布为 [v0.0.8](https://github.com/bandunrourou/SigSysLab/releases/tag/v0.0.8)。

<p align="center">
  <img src="docs/shot-home.png" alt="SigSysLab 总览页" width="960">
</p>

---

数值内核、HTTP 服务与实验调度全部由仓颉编写，浏览器端只负责 Canvas 绘图与交互：**无第三方前端框架、无数据库、无 CDN、无外部图片文件**。三视图（总览 / 实验讲义 / 仿真台）在 1280×720 至 2560×1440 的常见分辨率下均**一屏显示、无滚动条**。

| 仿真实验 | 分步引导 | 内核自检 | 实验报告 |
| :---: | :---: | :---: | :---: |
| **9 个**（205 分钟学习路径） | **54 步** / 27 道思考题 / 62 条参数说明 / 27 条常见误区 | **28 项**，全部通过 | **9 份** docx，共 63 张运行截图 |

## 目录

- [v0.1.0 更新要点](#changelog)
- [快速开始](#quick-start)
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

## v0.1.0 预发布更新要点（M1 前半）

这一版开始把 SigSysLab 从「单机演示」推向「课内平台」：学生有身份、有种子、有记录，教师的班级数据落到一个可直接读取的目录里。对应开发规范 [spec.md](spec.md) 的 **M1-1 / M1-2 / M1-3**。

1. **学生提交接口 `POST /submit`（M1-1）**：服务端收 JSON 落 `data/<班级>/<实验>/<学号>.jsonl`，每行一条、只追加不改写（同一人同一步重试留痕）；坏 JSON 与非法字段返回 `400` 且服务不崩，落盘失败返回 `500`；请求体超 64 KB 直接 `413`。实测同体连发两次写出两行，`{"sid":""}` 返回 `400 sid 非法`。
2. **班级 / 学号 / 姓名登记（M1-2）**：首次进入弹出登记框，存 `localStorage`，顶栏常驻「姓名 + 班级 · 学号」可随时改；导出的 JSON 与提交记录都带这三项，为教师端按班级筛选备好字段。
3. **参数种子与防抄（M1-3）**：`seed` 默认取学号，内核用 `FNV-1a(seed|exp|key)` 派生扰动——连续量（频率、幅度、衰减、初始状态等）最多调 2 个且幅度 ≤ ±3%，离散量（吉布斯项数 `K`）只挪 1 档；`duty / N / n / fs` 这类决定判据的参数**不动**。同一学号在任意机器结果一致，不同学号参数不同（`K 7→6` 与 `K 7→8` 的超调分别 0.1884 / 0.1841），自检新增 3 项断言覆盖。
4. **实际参数随结果下发**：`GET /api` 响应新增 `seed` 与 `params` 两个追加字段（老前端可忽略），仿真台头部据此显示「种子 学号」标签；被微调时标签转琥珀色并带 `*`，悬停看得到「K 7→6」这类差异，导出的 JSON 用真实参数，避免控件值与指标对不上。

上一版 v0.0.8 的内容（实验四悬停读数「直流分量 D」），以及 v0.0.7（悬停附带均值、构建脚本 BOM 兼容）与 v0.0.6 的修复（吉布斯直流分量丢失、绘图拖拽一拖就飞、热力图读数错位、Service Worker 未注册）仍全部包含在本包中。

> M1 尚未做的三项：课中检查点（M1-4）、教师看板（M1-5）、局域网访问控制（M1-6）。

<a id="quick-start"></a>

## 快速开始

### 方式 A：绿色发布包（推荐，零依赖）

适用于未安装仓颉工具链的 Windows x64 电脑，**无需联网**。解压 `SigSysLab-v0.1.0-win64.zip` 后目录内共 6 个文件：

```
SigSysLab-v0.1.0-win64/
├─ SigSysLab.exe              主程序（内核 + HTTP + 内嵌前端）
├─ libcangjie-runtime.dll     仓颉运行时，必须与 exe 同目录
├─ libboundscheck.dll         仓颉运行时依赖
├─ 启动.bat                    双击启动：最小化起服务 + 自动开浏览器
├─ 使用说明.txt                端口、入口链接、常见问题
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
│  app_server.cj        HTTP 服务、路由、静态资源、POST /submit 与内嵌资源  │
│  app_experiments.cj   9 个实验的编排：采样点、序列、指标、提示           │
│  app_guides.cj        54 步引导书、思考题、参数说明、误区（JSON）         │
│  app_seed.cj          参数种子：按学号派生个体化扰动（防抄、可复现）      │
│  app_records.cj       提交记录的 JSON 解析、字段校验与 data/ 落盘         │
│  core_*.cj            数值内核：FFT、卷积、FIR/IIR、采样重建、FT/LT/ZT、RK4 │
│  app_selftest.cj      28 项数值/接口自检（selftest 命令）                 │
└─────────────────────────────────────────────────────────────────────────┘
```

<a id="structure"></a>

## 目录结构

```
SigSysLab/
├─ src/                     仓颉后端（数值内核 + HTTP + 内嵌前端）
│  ├─ main.cj               命令行入口：serve / selftest / export / guide …
│  ├─ app_*.cj              服务、实验编排、引导数据、状态空间、种子、提交记录、自检
│  ├─ core_*.cj             信号、卷积、傅里叶、滤波、采样、变换、状态
│  └─ web_assets.cj         由 tools/build_assets.ps1 生成的前端内嵌资源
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
│  ├─ build_assets.ps1      web/ → src/web_assets.cj（Base64 内嵌）
│  ├─ rebuild.ps1           编译 + 打包 + 重启
│  ├─ cdp_shot.ps1          CDP 全页截图
│  ├─ cdp_probe.ps1         布局几何探针（溢出量、缩放比）
│  └─ cdp_smoke.ps1         前端冒烟测试（控制台报错、关键 DOM）
├─ scripts/                 仓库校验：verify_repo.py、社交预览生成
├─ dist/                    绿色发布包（exe + 运行时 DLL + 启动.bat）
├─ data/                    学生提交记录（运行时生成，按班级/实验/学号分目录，已忽略）
├─ spec.md                  开发规范：里程碑、接口契约、落盘格式、DoD
├─ docs/                    预览图、界面截图与《SigSysLab 使用教程.pptx》
├─ reports/                 9 份实验报告（docx，含运行截图）
├─ run.ps1 / run.cmd        一键运行
└─ cjpm.toml                仓颉工程定义（version 0.1.0，cjc 1.0.6）
```

<a id="usage"></a>

## 界面与交互

- **三个视图**：顶部导航或 URL 直达——`?page=home`（总览）、`?exp=gibbs&page=doc`（讲义）、`?exp=gibbs&page=sim&step=1`（仿真台第 1 步）。
- **拖动即时重算**：参数面板上的滑杆/下拉变更后立刻请求内核并重绘，右上角显示「引擎响应 xx ms」。
- **图表操作**：悬停显示读数，滚轮缩放时间轴，按住拖动平移，双击复位；点图例可临时隐藏曲线；「保存图片」导出当前视图 PNG。
- **分步引导**：仿真台右侧 5–8 步引导，每步给出「这一小步要做什么 / 预期现象 / 判据」，可用「应用此步参数」一键对齐参数，串成一条完整实验路径。
- **学生身份**：首次进入弹「登记班级 · 学号 · 姓名」，存 `localStorage`，顶栏常驻显示并可随时修改；学号即参数种子。
- **记录本步**：仿真台「记录本步」把当前参数、指标与判定 `POST /submit` 到后端，落 `data/<班级>/<实验>/<学号>.jsonl`；接口失败只提示、不影响仿真。
- **进度本地保存**：完成情况写入 `localStorage`（`sigsyslab.progress.v1`），左侧实验列表与底部进度条同步。
- **课内 / 课后分级**：01、02、03、04 四个实验标记「课内必做」，其余为「课后选做」；课内实验的引导条会把超出的步骤标成虚线并注明「课后」，条上方直接写明「课内完成前 N 步即可」。
- **课前自测**：每个实验的讲义右栏有 3 道单选题，点选项即时判分并给出解析，答对数计入同一份本地进度（`pre` 字段），适合上课前 3 分钟过一遍。
- **无边框呈现**：`run.ps1` 默认应用窗口；`-Kiosk` 全屏；也可在浏览器里「安装此应用」（manifest 已声明 `display: standalone`）。

<p align="center">
  <img src="docs/shot-doc.png" alt="实验讲义页：实验 04" width="900">
</p>

<a id="guides"></a>

## 引导与学习路径

9 个实验共 **54 步**、**205 分钟**：01→09 由「看波形」到「看变换域」再到「看状态」，每步都可在仿真台点「应用此步参数」直接复现。引导书同时以 JSON 内嵌在 API 响应的 `guide` 字段中，便于二次开发或生成讲义文档。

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

记录行按固定字段顺序写入（`sid/name/class/exp/seed/step/params/metrics/verdict/ts/recv/ip/ua`），`recv` 是服务器接收时间（带时区），`ua` 截断到 120 字节。前端「记录本步」按钮即调此接口，失败时只提示、不影响仿真。

### 命令行（同一个 exe）

```bash
SigSysLab.exe serve 8771          # 启动 HTTP 服务（默认端口 8770）
SigSysLab.exe selftest            # 28 项数值/接口自检
SigSysLab.exe experiments         # 列出 9 个实验 key
SigSysLab.exe guide gibbs         # 输出某实验的引导书 JSON
SigSysLab.exe guides              # 输出全部实验的学习路径总览
SigSysLab.exe export gibbs "wave=square&K=20&periods=5" out.json   # 导出结果
```

<a id="quality"></a>

## 构建与自检

| 环节 | 命令 | 说明 |
| --- | --- | --- |
| 打包前端 | `.\tools\build_assets.ps1` | 把 `web/` 全部文件转成 Base64 常量写入 `src/web_assets.cj` |
| 编译 | `cjpm build` | 产物 `target\release\bin\main.exe`（约 5.7 MB） |
| 一键重建 | `.\run.ps1 -Rebuild` | 打包 + 编译 + 重启服务 |
| 数值自检 | `main.exe selftest` | 28 项：FFT 峰值、卷积结合律、滤波器增益、采样重建、FT/LT/ZT 极点映射、状态叠加律与能控能观，以及参数种子可复现、结果回传实参、提交记录校验 |
| 仓库校验 | `python scripts/verify_repo.py` | 内嵌资源与 `web/` 内容一致（换行按 LF 归一）、9 份 docx 完整、`dist/` 发布包齐备 |
| 前端冒烟 | `.\tools\cdp_smoke.ps1` | 三视图切换、控制台报错、关键 DOM 与图表挂载 |
| 布局回归 | `.\tools\cdp_probe.ps1` | 各分辨率下的溢出量、缩放比、列高，用于守住「一屏无滚动条」 |

GitHub Actions（`.github/workflows/ci.yml`）在 Linux 上跑仓库校验，在 Windows 上直接运行 `dist/` 里的 exe 做 `selftest` 与 `experiments` 检查。

<a id="conventions"></a>

## 已知限制与维护约定

- **平台**：发布包仅提供 Windows x64；源码理论上可跨平台编译，但 `run.ps1` 与浏览器应用窗口逻辑依赖 Windows。
- **零滚动条是硬约束**：新增内容必须先进「高度链」，再靠多栏流与按比例微缩装下，不要用 `overflow:auto` 兜底。`web/README.md` 记录了分档断点与 `fitRail / fitScroll / fitDocMain` 的约定。
- **隐藏视图不做尺寸判定**：视图 `display:none` 时容器高度为 0，布局算法需先判断可见性（`docVisible()`），否则缩放比会被压到下限并残留。
- **技术栈优先仓颉**：新增接口、校验、统计、导出先写在仓颉侧（`core_*.cj` / `app_*.cj`）；不引入运行时旁挂进程，开发期脚本（`scripts/*.py`、`tools/*.ps1`）不进交付包。规范见 [spec.md §15](spec.md)。
- **`tools/gen_labs.js` 会覆盖手改内容**：`web/labs.js` 早期由旧快照生成，现已手工维护，重跑该脚本前请先确认。
- **前端改动后缓存**：`web/sw.js` 的 `CACHE` 名（当前 `sigsyslab-shell-v7`）需随发布递增，否则老用户可能拿到旧壳。
- **编码约定**：`run.ps1` 必须 UTF-8 with BOM；`启动.bat` 必须纯 ASCII + CRLF（避免 cmd 代码页乱码）。
- **字节一致**：`.gitattributes` 把 `web/` 设为 `text eol=lf`、`*.bat` 设为 `-text`。前端资源统一以 LF 入库，`scripts/verify_repo.py` 比较内嵌 Base64 时会先把 CRLF 归一成 LF，所以在 Windows 与 Linux 检出都能通过；`tools/build_assets.ps1` 同样按 LF 编码。改完前端请重跑该脚本。
- **提交记录目录**：`data/` 由 `serve` 进程的工作目录决定，绿色包里在 exe 同目录；被 `SIGSYSLAB_DATA` 覆盖时以该变量为准。仓库内已忽略 `data/`，不要把学生数据提交上来。
- **单机假设**：当前只监听本机/局域网 HTTP，**没有班级口令、没有鉴权、没有 HTTPS**（spec M1-6 尚未做）。真要给整班用，请只在可信校园网内开端口，并接受「谁都能提交」的现状；不要直接暴露到公网。

<a id="license"></a>

## 许可证

[MIT License](LICENSE) © 2026 bandun (SigSysLab)
