# 仓颉《信号与系统》虚拟仿真实验平台

基于 **仓颉编程语言（Cangjie 1.0.6）** 实现的《信号与系统》交互式仿真教学平台。数值内核、HTTP 服务与实验调度全部由仓颉编写，浏览器端只负责 Canvas 绘图与交互：无第三方前端框架、无数据库、无 CDN、无外部图片文件。

| 项目   | 数值                                                     |
| ---- | ------------------------------------------------------ |
| 仿真实验 | 9 个（205 分钟学习路径）                                        |
| 引导书  | 54 个步骤、27 道思考题、61 条参数说明、27 条常见误区                       |
| 内核自检 | 25 项，全部通过                                              |
| 前端资源 | `index.html` / `style.css` / `app.js` 已 Base64 内嵌进 exe |
| 校徽   | CSS `data:image/png;base64` 内嵌，运行时不读图片文件               |
| 实验报告 | 9 份独立 docx 示例 + `实验报告合集.zip`，共 63 张内嵌实拍截图              |

---

## 一、快速开始

### 方式 A：绿色发布包（推荐，空白 Windows 电脑直接运行）

把整个目录复制到目标电脑（保持 4 个文件在一起）：

```
dist/信号与系统虚拟仿真实验平台/
├── 信号与系统虚拟仿真实验平台.exe   主程序（前端已内嵌）
├── libcangjie-runtime.dll         仓颉运行时
├── libboundscheck.dll            仓颉运行时
└── 启动.bat                      双击启动
```

双击 `启动.bat`，它会最小化启动服务并自动打开浏览器；也可手动执行并访问 \*\*<http://127.0.0.1:8770/\*\*。>

特点：无需安装仓颉工具链、无需配置 `PATH`、无需 `web/` 目录、无需联网。关闭那个最小化的服务窗口即停止服务。

### 方式 B：从源码构建

前置条件：仓颉 1.0.6 工具链（`CANGJIE_HOME` 与 `cjpm`/`cjc` 可用）；Node.js 仅用于可选的 `node --check web/app.js` 语法检查。

```bash
cjpm build -o cjsim                        # 产物 target/release/bin/cjsim.exe
./target/release/bin/cjsim.exe selftest     # 25 项数值自检
./target/release/bin/cjsim.exe serve 8770   # 启动服务
```

服务启动后打开 <http://127.0.0.1:8770/> 。

> 开发时若希望改动 `web/` 立即生效，可指定外部静态目录：  
> `./target/release/bin/cjsim.exe serve 8770 ./web`（该目录优先于内嵌资源，未命中仍回退内嵌）。

---

## 二、九个实验

| 编号 | `exp`         | 名称                  | 难度 | 时长     | 主要内容                                |
| -- | ------------- | ------------------- | -- | ------ | ----------------------------------- |
| 01 | `signal`      | 典型信号与基本运算           | 入门 | 15 min | 尺度、时移、反转、微积分、叠加、相乘六种运算              |
| 02 | `convolution` | 卷积与 LTI 系统响应        | 基础 | 20 min | 卷积和/卷积积分、冲激响应、线性时不变性                |
| 03 | `fourier`     | FFT 频谱分析与窗函数        | 核心 | 25 min | DFT/FFT、Parseval、加窗与谱泄漏             |
| 04 | `gibbs`       | 傅里叶级数与吉布斯现象         | 进阶 | 20 min | 谐波叠加、截断与吉布斯振铃                       |
| 05 | `filter`      | 滤波器与频率响应            | 进阶 | 25 min | FIR/IIR 设计、零极点、幅频相频                 |
| 06 | `sampling`    | 采样定理与信号重建           | 核心 | 25 min | 采样、混叠、sinc 重建、量化                    |
| 07 | `modulation`  | 幅度调制与频谱搬移           | 综合 | 20 min | AM 调制、载波、频谱搬移与解调                    |
| 08 | `transform`   | 三大变换域（FT / LT / ZT） | 进阶 | 25 min | 常见信号经 FT/LT/ZT 后的变换域图、ROC、s/z 平面热力图 |
| 09 | `state`       | 状态空间与状态轨迹           | 进阶 | 30 min | 相平面轨迹、零输入/零状态分解、模态与特征值、状态反馈极点配置     |

实验九有 4 个视图，通过 `view=traj`、`view=decomp`、`view=modal`、`view=feedback` 切换；内核采用二阶能控标准型 `A=[[0,1],[-a₀,-a₁]]`、`B=[0,1]ᵀ`、`C=[b₀,b₁]`，对应 `H(s)=(b₁s+b₀)/(s²+a₁s+a₀)`，用四阶 RK4 积分求解 `ẋ=Ax+Bu`。

---

## 三、架构

```mermaid
flowchart LR
  A[浏览器<br/>Canvas 2D 前端] -->|GET /api?exp=...| B[HTTP 服务<br/>app_server.cj / std.net]
  B --> C[实验调度<br/>app_experiments.cj]
  C --> D[数值内核<br/>core_*.cj]
  D --> E[SimResult]
  E --> F[resultToJson]
  F -->|JSON| A
  B -->|/ /index.html /style.css /app.js| G[内嵌资源<br/>web_assets.cj]
  G --> A
```

| 层     | 文件                                                                                                                                                   | 职责                                                                   |
| ----- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| 数值内核  | `src/core_base.cj`, `core_signals.cj`, `core_lti.cj`, `core_fourier.cj`, `core_filter.cj`, `core_sampling.cj`, `core_transforms.cj`, `core_state.cj` | 复数 `Cx`、FFT/DFT/IFFT、卷积、窗函数、滤波、采样重建、FT/LT/ZT 与 s/z 平面场、状态空间 RK4 与特征值 |
| 应用调度  | `src/app_model.cj`, `app_experiments.cj`, `app_transform.cj`, `app_state.cj`, `app_guides.cj`, `app_selftest.cj`                                     | `SimResult`/`Series`、JSON 序列化、9 实验分发、引导书、自检                          |
| 服务与入口 | `src/app_server.cj`, `src/main.cj`, `src/web_assets.cj`                                                                                              | 极简 HTTP（`TcpServerSocket` + `spawn` 每连接一协程）、CLI、内嵌静态资源               |
| 前端    | `web/index.html`, `web/style.css`, `web/app.js`                                                                                                      | 实验导航、参数控件、Canvas 折线/茎叶/热力图绘制、引导弹窗与学习路径                               |

一次请求的流程：`Params(query)` → `runExperiment(exp, params)` → `SimResult` → `resultToJson` → 前端 `drawChart` / `drawField`。所有波形、频谱、指标与引导文本都在仓颉侧实时计算，前端不做数值运算。

---

## 四、目录结构

```
.
├── cjpm.toml                 构建配置（cjc-version 1.0.6，compile-option = --static-std）
├── cjpm.lock
├── README.md
├── src/                      仓颉源码（17 个 .cj，约 3900 行）
├── web/                      前端源文件（开发用；发布时内嵌进 exe）
│   ├── index.html
│   ├── style.css
│   ├── app.js
│   └── njupt_logo.png        校徽源图（CSS 使用其 base64 版本）
├── dist/信号与系统虚拟仿真实验平台/   绿色发布包
├── target/release/bin/cjsim.exe      构建产物
├── 实验一.docx ~ 实验九.docx           9 份独立实验报告示例（统一模板）
├── 实验报告合集.zip                  9 份报告打包合集 + 目录说明
├── report_assets/exp1/               实验一初版报告截图与采集脚本
└── output/
    ├── 实验报告合集/                 9 份报告归档副本
    ├── exp1_report_20261224/         实验一初版报告中间稿
    └── exp_reports_2_9/              实验一~九统一报告中间稿、截图与可复现脚本
```

---

## 五、命令行

```bash
cjsim serve [port] [webDir]          启动 HTTP 服务（默认 8770，默认使用内嵌资源）
cjsim selftest                      运行内核数值自检（25 项）
cjsim experiments                   列出全部实验名
cjsim guides                        输出全部实验的学习路径总览 JSON
cjsim guide <exp>                   输出某实验的分步引导书 JSON
cjsim export <exp> [query] [out]    导出某次仿真的 JSON 数据
cjsim help                          帮助
```

示例：

```bash
cjsim export fourier "f=5&n=512&win=hann" spectrum.json
cjsim guide state
```

---

## 六、HTTP API

| 路径                                           | 说明                                     |
| -------------------------------------------- | -------------------------------------- |
| `GET /api?exp=catalog`                       | 9 个实验的学习路径总览（key / 标题 / 难度 / 分钟 / 步骤数） |
| `GET /api?exp=<exp>&<参数>`                    | 运行实验，返回绘图数据与引导书                        |
| `GET /`、`/index.html`、`/style.css`、`/app.js` | 内嵌静态资源                                 |
| 其他路径                                         | 404；含 `..` 的路径返回 403                   |

响应头带 `Access-Control-Allow-Origin: *` 与 `Cache-Control: no-store`。

**响应字段**

| 字段                                       | 含义                                                                                                                                                                             |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `ok`, `title`, `note`                    | 状态、标题、结论提示                                                                                                                                                                     |
| `xlabel`, `ylabel`, `xlabel2`, `ylabel2` | 主/副坐标轴标签                                                                                                                                                                       |
| `series[]`                               | 曲线：`name`, `style`, `color`, `x`, `y`, `panel`；`style` 含 `line`/`stem`/`heat`/`traj`/`dots`/`cross`/`pole`/`zero`/`eqpt`/`opencircle`/`vline`/`jaxis`/`unitcircle`/`rocline` 等 |
| `metrics[]`                              | 指标卡 `{k, v}`                                                                                                                                                                   |
| `hints[]`                                | 随参数联动的教学提示                                                                                                                                                                     |
| `guide`                                  | 引导书：`goal`, `prereq`, `formula`, `steps`, `qa`, `paramsDoc`, `pitfalls`, `stepCount` 等                                                                                         |

**各实验参数键**（均为 URL query，缺省值见 `web/app.js` 的 `EXPS`）

| `exp`         | 参数                                                     |
| ------------- | ------------------------------------------------------ |
| `signal`      | `kind, op, freq, amp, duty, a, shift, f2, mix, dur, n` |
| `convolution` | `xk, hk, mode, nx, nh, decay, fs`                      |
| `fourier`     | `kind, sub, f, f2, mix, noise, win, fs, n`             |
| `gibbs`       | `wave, K, duty`                                        |
| `filter`      | `ftype, taps, fc, f, win, alpha, r, fs, n`             |
| `sampling`    | `f, fs, n, recon, L, bits`                             |
| `modulation`  | `fm, fc, mu, fs, n`                                    |
| `transform`   | `sig, view, a, tau, f0, fs, n`                         |
| `state`       | `view, a1, a0, b1, b0, x10, x20, mode, k0, k1, n`      |

**示例 URL**

```
http://127.0.0.1:8770/index.html?exp=fourier&f=5&n=512&win=hann
http://127.0.0.1:8770/index.html?exp=transform&view=lt&sig=exp
http://127.0.0.1:8770/index.html?exp=state&view=traj&a1=2&a0=12&b1=4&b0=10
http://127.0.0.1:8770/index.html?exp=state&view=feedback&a1=7&a0=12&b1=4&b0=10&k0=13
```

URL 末尾加 `&help=0` 可跳过首次欢迎弹窗，便于演示与截图。

---

## 七、引导与学习路径

每个实验的引导书包含目标、预备知识、公式、分步操作（含可一键套用的参数 preset）、思考题、参数说明与常见误区。页面左侧「学习路径」按钮展示 9 个实验的难度与推荐顺序（合计 205 分钟）。引导书内容由 `src/app_guides.cj` 生成，与数值内核用同一套参数口径，实测引导中的数值断言（如 λ=-3、ζ=0.7、能观 det=12/0）与引擎输出一致。

---


## 八、实验报告示例与合集

工作区根目录提供 **实验一.docx ~ 实验九.docx** 共 9 份独立实验报告示例，并打包为 **`实验报告合集.zip`**（含 9 份 docx 与一份目录说明）；同一批 docx 也归档在 `output/实验报告合集/`。

| 文件 | 实验 | 引导步骤 / 内嵌截图 | 核心定量核对举例 |
| -- | -- | -- | -- |
| `实验一.docx` | 典型信号与基本运算 | 6 步 / 7 图 | 正弦 RMS 0.707107 = 1/√2；方波 1.000000；三角波 0.577491 |
| `实验二.docx` | 卷积与 LTI 系统响应 | 5 步 / 6 图 | 输出长度 111 = 64+48−1；交换律误差 0 |
| `实验三.docx` | FFT 频谱分析与窗函数 | 6 步 / 7 图 | Δf=0.125→0.03125 Hz；Parseval 能量差 0 |
| `实验四.docx` | 傅里叶级数与吉布斯现象 | 5 步 / 6 图 | K=40 超调 0.180924 ≈ 0.08949×2 |
| `实验五.docx` | 滤波器与频率响应 | 6 步 / 7 图 | 输出 RMS 0.692193→0.347341→0.007609 |
| `实验六.docx` | 采样定理与信号重建 | 6 步 / 7 图 | 15 Hz/24 Hz 混叠为 9 Hz；4→8 bit SNR 29.78→50.79 dB |
| `实验七.docx` | 幅度调制与频谱搬移 | 5 步 / 6 图 | 带宽 2fm=8→24 Hz；μ=1.3 过调制 |
| `实验八.docx` | 三大变换域（FT/LT/ZT） | 7 步 / 8 图 | s 极点 −2 ↔ z 半径 0.904837 |
| `实验九.docx` | 状态空间与状态轨迹 | 8 步 / 9 图 | 阻尼形态与极点；叠加误差 0；零极点对消使能观 det=0 |

每份报告采用完全统一的模板：封面、自动目录、实验基本信息、实验介绍（背景/目的/环境/任务）、知识点讲解与 Word 原生可编辑公式、逐步骤操作与真实截图、量化指标汇总与理论核对、规律与误差来源分析、思考题详解、常见误区与排错表、结论心得、参数速查表与截图索引。全部 **63 张截图**均取自运行中的仓颉引擎页面，包含当前引导步骤、参数面板、波形与指标卡片，已 100% 内嵌（0 跳过、0 警告）；9 份 HTML 质量门禁均为 100 分。

报告中的波形、参数与指标均来自 `/api?exp=<exp>&<preset>` 的真实响应，未作人工改写。封面与基本信息表中的姓名、学号、班级、实验日期、指导教师保留【待填】占位，提交时补充即可。

复现脚本与中间稿位于 `output/exp_reports_2_9/`：`sources/guides.json`（引导书与各步实测指标）、`sources/report_content.py`（逐实验领域内容）、`sources/capture_all.mjs` 与 `capture_signal.mjs`（无头 Edge + CDP 截图）、`sources/render_reports.py`（统一渲染 Markdown/HTML）、`stage1/` 与 `stage2/`。HTML 转 docx 时需用 `--trust-root sources/images` 放行截图目录，以保证图片全部内嵌。

---

## 九、自检与审核结论

`selftest` 覆盖 FFT/Parseval、卷积与 LTI、窗函数与谱泄漏、滤波器、采样定理、调制、变换域网格、状态空间特征值/叠加律/极点配置/零极点对消等 **25 项**，当前 **25 通过 / 0 失败**。

最近一次全项目审核结果：

- 编译 `cjpm build` 通过，0 error；仅 3 个 `unused variable` 警告（`linW` 的 `fs`、`ltPZ` 的 `tau`、`sControllability` 的 `s`），属有意保留的接口一致性形参
- 9 个实验 API、实验九 4 个视图、**54 个引导预设** 全部合法且数值有限
- 内嵌的 3 个前端文件与 `web/` 源文件 sha256 完全一致
- 交付包在**无 `web/` 目录 + 精简 `PATH`** 的环境下启动正常；静态资源、CLI 全命令、无头浏览器渲染均验证通过
- 前端 `node --check` 通过，页面与 CSS 无外部资源引用

---

## 十、已知限制与维护约定

1. **Windows 下无法生成纯单文件 exe。** 仓颉编译器明确提示 `--static` 仅对 Linux 生效，工具链只有 `libcangjie-runtime.dll.a` 导入库而没有静态运行时库。PE 导入表为 `libcangjie-runtime.dll`、`libboundscheck.dll` 及 3 个 Windows 系统 DLL（`msvcrt.dll`、`KERNEL32.dll`、`WS2_32.dll`）。因此发布包采用「主 exe + 同目录 2 个运行时 DLL」的绿色形态，Windows 会自动从 exe 所在目录加载它们。
2. **改动 `web/` 后必须重新生成内嵌资源**，否则发布版 exe 仍提供旧页面。生成方式（把三个文件按 Base64 分段写入 `src/web_assets.cj`）：
   ```python
   import base64, textwrap
   files = [('ASSET_INDEX_HTML','web/index.html'),
            ('ASSET_STYLE_CSS','web/style.css'),
            ('ASSET_APP_JS','web/app.js')]
   for name, path in files:
       b64 = base64.b64encode(open(path,'rb').read()).decode('ascii')
       print(name, textwrap.wrap(b64, 4000))
   ```
   按 `src/web_assets.cj` 现有格式替换对应常量，然后 `cjpm build -o cjsim`，再用新产物覆盖 `dist/信号与系统虚拟仿真实验平台/` 里的 exe（覆盖前先停止正在运行的服务）。
3. 服务是单进程、默认端口 8770；`serve` 的第二个参数为端口，第三个参数为可选的外部静态目录。
4. `web/njupt_logo.png` 仅作为校徽源图保留，页面通过 CSS base64 引用，运行时不读取该文件。
5. **坐标系统一约定**：`web/app.js` 的 `intTicks(lo, hi)` 统一生成横/纵轴整数刻度，标签一律固定一位小数（`0.0`、`1.0`、`2.0`）；纵轴置于横轴 `0.0` 处（横轴不含 0 时回退到左边界）。改动绘图逻辑后须同步重生成 `src/web_assets.cj` 并重编译发布版 exe。
6. **报告与引擎同步**：实验报告的指标与截图取自发布版服务；若改动实验内核或前端坐标/界面，需用 `output/exp_reports_2_9/sources/` 下的脚本重新采集截图、重渲染并重新转换 9 份 docx 与合集 zip。

---

*南京邮电大学 · 信号与系统虚拟仿真实验平台*
