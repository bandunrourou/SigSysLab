# SigSysLab 前端（web/）

前端只做三件事：**把仓颉内核算出来的数组画成图**、**把每个实验的引导讲清楚**、**记住你走到第几步**。

所有数值都在仓颉侧算好，浏览器不碰矩阵和积分，只负责画和讲。



```
web/
├─ index.html            三视图页面骨架（总览 / 讲义 / 仿真台）+ 帮助弹窗 + toast
├─ style.css             设计令牌、布局、组件、响应式断点（1900/1600/1400/1280/1100/1040/780/720）
├─ charts.js             自研 Canvas 2D 绘图引擎（无第三方依赖）
├─ app.js                交互层：视图切换、参数控件、接口调用、引导、进度、导出
├─ labs.js               9 个实验的参数控件定义 + 4 个学习阶段（手工维护）
├─ icon-192/512.png      应用图标
├─ manifest.webmanifest  PWA 清单
└─ sw.js                 Service Worker（离线缓存外壳，`app.js` 启动时注册）
```

## 构建与运行

源文件改完后必须重新打包进仓颉内嵌资源，单靠改 `web/` 不会生效：



```
# web/ → src/web_assets.cj（Base64 常量表）
.\tools\build_assets.ps1
# 停旧进程 → cjpm build → 起服务 → 探活
.\tools\rebuild.ps1 -Port 8771
```

然后访问 `http://127.0.0.1:8771/`。默认端口 8770，`rebuild.ps1 -Port` 可改。

## 页面结构



| 视图        | 内容                                                      | 深链参数                       |
| --------- | ------------------------------------------------------- | -------------------------- |
| 总览 `home` | 首屏 hero（标题 + 4 张 KPI 卡 + 右侧 Lab bench 示意图）、三步用法条与架构条；实验切换走左侧实验栏 | `?page=home`               |
| 讲义 `doc`  | 左列：目标、预备知识、核心公式、原理讲解；右列：观察提示、实验结论・达标判据、常见误区；右栏：参数速查、思考题 | `?exp=xxx&page=doc`        |
| 仿真台 `sim` | 参数栏 / 图表区 / 引导栏 三栏                                      | `?exp=xxx&page=sim&step=N` |
| 教师 `teacher` | 筛选（班级 / 实验）+ 汇总 KPI + 学生明细表（表内滚动）              | `?page=teacher&token=xxx` |

`step=N` 只把引导定位到第 N 步，**不会替学生改参数**：该步要调哪些参数由「参数变更」清单列出，学生在参数面板里自己动手设置。

### 进仿真台的门禁（M2-5）

`sim` 是受控视图：`setView('sim')` 发现 `gate.allow` 为假时不会切过去，而是转 `enterSim()` ——
未登录先弹登录框（`showWho(true, 'gate')`），已登录则直接弹门禁版随堂测验（`openQuiz(true)`，
不可关闭、答对全题才放出「进入仿真台」）。判定来自内核 `GET /gate`（按 `data/<班级>/<实验>/<学号>.jsonl`
里的判分记录，换浏览器/清缓存仍成立），顶栏「仿真台」未解锁时带红色「锁」标记。
新增入口（按钮、深链、快捷键）时不必各自判断，一律走 `setView` / `enterSim` 即可，门禁只有一处。

## 单屏约束（不许出现滚动条）

三个视图都按「一屏装下」设计，页面本身永远不滚动：



* 骨架层：`html, body, .app { height: 100%; overflow: hidden }`，主舞台 `.stage` 是 `flex:1 + min-height:0`，视图内部再用 flex/grid 分配高度，没有任何一屏是「往下接着滚」的。

* 总览（≥1101px）：整页是纵向居中的 flex 列 ——hero 卡（左文案 + 四张 KPI 卡，右 Lab bench 示意图）与底部「①读讲义 / ②跟引导做仿真 / ③用判据核对 + 架构」流程条作为一个整体，上下留白对称；hero 高度取 `clamp(460px, 66vh, 660px)`，宽度越大字号 / 正文行宽同步放大，右图等高铺满，因此宽屏不会出现「内容缩在中间、四周大片空洞」。≤1100 自动退回单列堆叠（文案 → KPI → 示意图 → 流程条）。

* 讲义：正文区 `.doc-main` 是 **两列语义分区**—— 左列「实验目标 / 预备知识 / 核心公式 / 原理讲解」，右列「观察提示 / 实验结论・达标判据 / 常见误区」；右栏 `.doc-side` 放参数速查与思考题。`app.js` 的 `fitDocMain()` 渲染后量每列「卡片高度之和 ÷ 可用高度」：内容偏多按比例 `zoom` 缩小，略少则最多放大到 1.1 倍，随后 `balanceDocGaps()` 把富余高度均摊成列内间距，做到**两列底边对齐、整页铺满、不裁切不滚动**；窗口 resize 与异步数据到位后会补测一轮；讲义页不可见时（如停在仿真台）`fitDocMain()` 直接跳过并清空 zoom—— 隐藏容器量到的高度是 0，若据此缩放会把正文压成一团，切回讲义时 `setView('doc')` 再补两轮重排测量。

* 仿真台：`.bench` 三栏等高，图表区 `.plots` 用 flex 按权重分高（主图 1.25、副图 1，`field` 类副图 1.7 给相平面 / 热力图更多高度），指标条与提示卡给固定上限，把余量全部让给画布。

* 教师看板：`#viewTeacher.active` 走整页高度链（`.teach-grid` flex 列 → 上排筛选/汇总 → 下方 `.teach-table` `flex:1`），**唯一允许滚动的是表格容器** `.teach-table > .panel-body{overflow:auto}`，`thead th` 用 `position:sticky` 吸顶；教师视图隐藏左侧实验栏与学生身份 chip（`body[data-view="teacher"] .rail/.who-chip{display:none}`），被测分辨率下 `scrollY / body / documentElement` 溢出均为 0。

* 响应式分档（2026-12 rev）：≥1900 画布放宽到 1960px、hero 高 clamp (620px,66vh,900px)、字号再上一档；1600–1900 画布 1760px、hero clamp (560px,68vh,800px)；1101–1366 KPI / 正文字号单独压缩；≤1400 仿真台三栏改两栏并压缩指标与提示卡（覆盖 1366×768 笔记本）；≤1280 收窄参数栏、引导栏；≤1100 总览改单列；≤1040/720 进一步降列（1040 以下参数栏变顶部横条）。

* 矮屏兜底（都不裁切、不出滚动条）：`fitRail()` 按比例微缩左侧实验列表（1280×720 / 1366×768 实测 9 项一屏看全）；`fitScroll(sel)` 统一给参数面板、引导正文、量化指标、内核提示做整体微缩（下限 0.80–0.82），配合 ≤780px 高度档的参数行 / 指标列加密（minmax (96px,1fr) 让 8 个指标排两行），1280×720 下 11 个控件＋8 个指标＋3 条提示全部完整可见；`fitDocCols()` 的放大上限随屏宽 1.10 → 1.14 → 1.24 → 1.34 递增。

* 实测（headless Edge 逐档量 scrollHeight vs innerHeight，三视图 × 1280×720 / 1366×768 / 1440×900 / 1600×900 / 1680×1050 / 1920×1080 / 2560×1440）：页面与各内部容器溢出量均为 0。

* 任何「高度受限」容器都不显示滚动条（`scrollbar-width:none` + `::-webkit-scrollbar{width:0}`），滚轮仍可用作兜底。

## 绘图引擎能力（charts.js）



* 图元语义直接由后端 `series[].style` 驱动：`line / stem / dots / vline / cross / opencircle / pole / zero / traj / eqpt / jaxis / rocline / unitcircle / roccircle / heat`。

* 刻度用 1/2/5 nice ticks，含零线与绘图区裁剪；复平面、相平面走等比例投影，单位圆才是圆。纵向刻度条数按图高自适应（`clamp(round(ph/34), 2, 6)`），矮屏下不会把 y 轴标签叠成一团。

* 画布尺寸跟随容器：`.canvas-wrap canvas { width:100%; height:100% }` + `overflow:hidden`，三栏挤压时画布跟着变矮，不会溢出盖在下面的量化指标卡上；`charts.js` 的 `setup()` 仍以 wrap 的 `getBoundingClientRect()` 为准设定位图，`ResizeObserver` 负责重绘。

* 热力图：对数色阶 + 右侧竖向色标（不压数据），`aspectEqual` 时按数据纵横比收缩，避免把 s/z 平面拉成椭圆。

* 交互：悬停十字准星 + 读数气泡、滚轮按 x 轴缩放、拖拽平移、双击复位、图例按名称分组点选显隐。
* 悬停读数在时域图上多给一个「均值」：按当前整段采样求平均，即该曲线的直流分量（实验四占空比 ≠ 0.5 时就是那条曲线的直流电平）。由 `app.js` 判断 x 轴是否以「时间」开头，决定是否给 `Charts.render` 传 `meanRows`；dB 视图下不显示（单位不一致），stem（谐波幅度）不显示（无周期均值语义）。
* 读数底部还有一行「直流分量 D」：后端 `SimResult.dc`（`hasDc` 才下发，目前只有实验四设置，值为 `A·(2·duty−1)`，三角/锯齿为 0）由 `app.js` 透传成 `cfg.dc`，`charts.js` 的 `dcLine()` 渲染，与上面的采样均值并排对照；dB 视图下同样不显示。

* 频谱专用 dB 开关（20lg|X|）：竖线从坐标轴底部起算并丢弃地板附近的分量，1025 点频谱不会糊成色块。

* 快照：`Charts.snapshot(canvas)` 按物理像素 1:1 复制，导出 PNG 不糊。

## 引导数据流（app.js）



```
GET /api?exp=<key>&<参数>  →  { series[], metrics[], hints[], guide{} }
                                   │            │        │        └ 步骤/判据/参数速查/思考题/误区
                                   │            │        └ 观察提示（讲义页、仿真台提示卡）
                                   │            └ 量化指标条
                                   └ 图表数据（panel 0 主图，1 副图）
```



* 引导步骤条：点任一步只切换引导内容，**不改参数**——`preset` 仅用于渲染「参数变更」清单（`presetKeys` → `#presetChips`），每一步的参数都由学生在左侧参数面板里自己动手调；深链 `?page=sim&step=N` 同样只定位到第 N 步的引导。前端不提供「一键套用本步参数 / 恢复默认」，`applyPreset` 已移除，避免绕过动手调参这一步。

* 课中检查点（M1-4）：`markDone()` 先 `GET /check?exp&step&<参数>&seed`，`pass=false` 时不置完成、把 `#stepJudge` 转红写入 `msg`（实测值与上下界差），并联带 `POST /submit` 记一条 `fail`；`judged=false` 直接放行；内核不可达时明确提示「未自动核验」再放行。前端只消费 `pass / actual / msg`，**判据阈值一律留在内核**。

* 教师看板（M1-5）：`?page=teacher` 时 `boot()` 不弹身份登记，`loadBoard()` 依次读 `/board`（先自动落到第一个班级、再落到该班第一个有实验记录的 key），渲染筛选 / KPI / 明细；口令存 `localStorage['sigsyslab.token']` 并回写 `?token=`，`403` 时把输入框标红并给出口令来源说明；「导出 CSV」直接用 `<a href="/export.csv?...">` 交给浏览器下载。

* 随堂测验（M2-1）：讲义页「随堂测验 N/3」由 `openQuiz()` 拉 `GET /quiz` 渲染，三种题型（单选 / 多选 / 数值填空）统一交 `POST /quiz` 判分，答案与容差只在仓颉侧；进度存 `localStorage['sigsyslab.quiz.<班级>.<学号>.<实验>']`，同题取最高分；答错就地给解析。

* 上报截图（M2-3）：`shotCanvas()` 把当前主图 / 副图等比 contain 进 1440×900 深色画布（标题 + 步骤 + 参数串），`toBlob` 后以原始 PNG 字节 `POST /shot`，失败只提示、不影响仿真。

* 报告与归档（M2-3 / M2-4）：教师看板每行「下载报告」是 `/report?token&class&exp&sid&name` 的直链，「归档 ZIP」走 `exportArchive()` 拉 `/archive.zip` 后触发下载；两者与「导出 CSV」共用同一套口令门槛，未给口令时按钮同时禁用。

* 进度存储键 `sigsyslab.progress.v1`：`{exps:{key:{step,done:[],vals:{}}}}`，刷新不丢、可「导出 JSON」交给实验报告。

* 键盘：`←/→` 切上 / 下一步，`1–9` 切实验，`Esc` 关弹窗。

* 首次访问且无 query 时自动弹帮助；勾「不再自动显示」后不再打扰。

## 独立窗口 / PWA



* `manifest.webmanifest` 声明 `display: standalone`（`display_override: standalone → fullscreen → minimal-ui`），并带 3 个快捷入口（总览 / 讲义 / 仿真台）、any + maskable 两种图标；安装为应用后启动的是**没有地址栏、标签栏、收藏栏**的独立窗口。

* `index.html` 同步补了 `application-name`、`mobile-web-app-capable`、`apple-mobile-web-app-capable`/`-status-bar-style`、`apple-touch-icon`、`color-scheme`、`viewport-fit=cover`，Edge/Chrome/Safari 都能按应用模式识别。

* `sw.js` 只缓存静态外壳（`/`、`index.html`、`style.css`、三个脚本、`manifest`、两张图标），`/api` 一律走网络；`app.js` 在 boot 末尾按 `isSecureContext && 'serviceWorker' in navigator` 注册，注册失败静默跳过。**清单里的文件必须真实存在**：`cache.addAll()` 只要有一个 404 就会整批 reject；改了前端还要把 `CACHE` 名（当前 `sigsyslab-shell-v9`）一起递增。

* 不想安装也可以：`run.ps1` 默认用 `Edge/Chrome --app=<url>` 打开（无标签栏 / 地址栏 / 收藏栏）；要连 Windows 标题栏一起去掉，用 `.\run.ps1 -Kiosk`（全屏 `--kiosk` + 独立临时配置目录，绕开已开着的浏览器实例；Alt+F4 退出）；`.\run.ps1 -TabMode` 回到普通标签页。

## 加一个新实验



1. 仓颉侧：在 `src/app_experiments.cj` 里加分支，返回 `series/metrics/hints/guide`（参照已有实验的结构）。

2. 前端：直接在 `web/labs.js` 的 `LABS` 数组里补一条（控件 `ctl`、步骤 `steps`、参数默认值）；`labs.js` 现在**手工维护**，`tools/gen_labs.js` 是早期快照生成器，重跑会覆盖手改内容，务必先备份比对。

3. 重新打包编译（见上），无需改 `charts.js`—— 只要 style 取值在已支持的集合里。

## 自检脚本



* `tools\cdp_smoke.ps1`：起 headless Edge + CDP，真实点击 dB、悬浮读数、滚轮缩放、标记完成、切讲义页，断言控制台无报错。

* `tools\cdp_shot.ps1 -Url <url> -Out <png> [-Full] [-Js <脚本>]`：全页 / 交互态截图，用于回归比对。

* `tools\cdp_probe.ps1 -Url <url> -Js "<表达式>"`：在页面里执行 JS 并打印结果，用来量 `scrollHeight / clientHeight`、核对「有没有溢出 / 滚动条」。

* `tools\selftest`：`main.exe selftest` 跑 36 项内核自检（含评分口径、题库判分、ZIP、报告模板填充、压测分位口径）。
* `tools\regress.ps1`：20 个页面状态 × 1280×720 / 1440×900 / 2560×1440 的「零滚动条 + 文字不裁切」断言，外加 1440×900 逐像素比对；改过 CSS 先看它，别只看单页探针。