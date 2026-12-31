# SigSysLab 开发规范（spec.md）

> 本文件是《信号与系统》课内实验平台的**开发规范与路线基线**。README 面向使用者（怎么装、怎么用），本文件面向开发者（做什么、怎么算做完、不许破坏什么）。
> 二者冲突时，以本文件为准；本文件未覆盖的细节，沿用 README 与 `web/README.md`（前端布局算法说明）。

- 规范版本：spec v3（2026-12-31，M1-4/5/6 落地：检查点、教师看板、局域网与 CORS 受控，新增 §4.5；M2-5 入口门禁落地：先登录、再随堂测验全对才进仿真台，新增 §4.6；分步引导参数改为学生手动设置，写入 §9）
- 代码基线：`v0.4.0`（M1/M2/M3-1~3 全部落地：提交接口、身份登记、参数种子、课中检查点、教师看板、局域网与访问控制、题库与评分、报告与归档、并发压测、回归套件、绿色包与机房分发，另含 M2-5 入口门禁；自检 36 项）
- 许可证：MIT

---

## 1. 产品定位

| 对象 | 场景 | 平台责任 |
| --- | --- | --- |
| 学生 | 课前预习、课内 45–90 分钟实验、课后写报告 | 讲义 + 分步引导 + 实时仿真 + 指标核对 + 个人报告 |
| 教师 | 课内巡视大屏、看进度、判分、归档 | 班级/实验维度的进度看板、成绩导出、批量报告 |
| 助教 | 复核参数与结论 | 每条记录可追溯到「谁、哪一步、什么参数、什么指标」 |

**一句话目标**：从「能演示、能自学」升级到「能上课、能评分、能留痕」。

**明确不做**（见 §12 非目标）：通用多租户 SaaS、云托管、移动端原生 App、论文级自动判卷。

---

## 2. 当前基线（必须知道的既有事实）

能力（已实现，不得回退）：

- 9 个实验、54 个引导步骤，每个实验含讲义（目标/预备/公式/解读/观察/判据/误区/参数速查/思考题）与仿真台（参数面板 + 主图 + 副图 + 4 张指标卡 + 内核提示 + 分步引导）。
- 后端 `GET /api?exp=<key>&<参数…>` 实时返回 `series / metrics / hints / guide`；内核 36 项数值/接口自检全通过（`main.exe selftest`）。
- 前端三视图（总览 / 讲义 / 仿真台）在 1280×720 ~ 2560×1440 一屏无滚动条、无裁切。
- 前端以 Base64 内嵌进 exe，单文件分发；Service Worker 提供离线壳。
- 9 份 docx 实验报告（含 63 张按当前构建重截的截图）。

缺口（本轮迭代要补的，均是结构性的）：

| 缺口 | 现状（代码位置） | 后果 |
| --- | --- | --- |
| 服务端无状态 | `src/app_server.cj` 只处理 `GET`，不读请求体、不落盘 | 学生进度与结果无法离开浏览器 |
| 只有本地进度 | `web/app.js` 写 `localStorage['sigsyslab.progress.v1']` | 换机/清缓存即丢，教师看不见 |
| 无身份 | 无学号/班级/会话概念 | 无法按人归档、无法判分 |
| 无判分 | 思考题只有参考答案，无判分通道；步骤「标记完成」是自证 | 成绩只能人工数 |
| 报告是静态示例 | `reports/*.docx` 为排版模板 + 示例数据 | 学生拿到的是老师的数据，不是自己的 |
| 交付面窄 | 仅 Windows x64；`run.ps1` 依赖 Windows | 机房/跨平台受限制 |
| 回归靠人工 | 截图、零滚动条断言目前手工执行 | 每次发版有视觉回归风险 |

---

## 3. 里程碑与验收标准

编号规则：`M<里程碑>-<序号>`。每条必须**同时**给出「可验收标准」与「影响文件」，无验收标准的条目不得开工。

### M1 能让一节课真正跑起来（P0）

| ID | 工作项 | 验收标准 | 影响文件 |
| --- | --- | --- | --- |
| ✅ M1-1 | `POST /submit` 记录接口（v0.1.0 已实现）| 服务端能收 JSON 并落盘；同一学生同一步重复提交追加为多条（JSONL），不覆盖；坏 JSON 返回 400 且服务不崩 | `src/app_server.cj`、新增 `src/app_records.cj` |
| ✅ M1-2 | 学号/班级标识（v0.1.0 已实现）| 首次进入要求填「班级+学号+姓名」，存本地并可改；所有提交带上；教师端可按班级筛选 | `web/app.js`、`web/index.html` |
| ✅ M1-3 | 参数种子与防抄（v0.1.0 已实现）| 每人每实验一个 `seed`；`seed` 派生参数扰动；同一 `(sid, exp, seed, params)` 结果可复现；导出 JSON 与报告都记录 `seed` | 内核参数入口、`web/app.js` |
| ✅ M1-4 | 课中检查点（v0.1.1 已实现）| 指定步骤必须满足判据才允许「标记完成」，不满足给出重试提示并记录一次失败；判据来自内核指标，不写死在前端 | `web/app.js`、`src/app_guides.cj`、新增 `src/app_check.cj` |
| ✅ M1-5 | 教师看板（v0.1.1 已实现）| `?page=teacher` 可按班级/实验列出：已完成步骤数、指标达标与否、最近提交时间、耗时；可导出 CSV | 新增视图、新增 `src/app_board.cj`、`src/app_server.cj` |
| ✅ M1-6 | 局域网与访问控制（v0.1.1 已实现，二维码待办）| 「教师机起服务 + 学生机访问」可用；给出局域网地址；`Access-Control-Allow-Origin` 由 `*` 改为受控 | `src/app_server.cj`、新增 `src/app_net.cj`、README |

**M1-1/M1-2/M1-3 验收基线（v0.1.0 实测，回归时按此对齐）**

- 接口：`POST /submit` 同体连发两次写出两行；`{"sid":""}` → `400 {"ok":false,"error":"sid 非法"}`；`../etc` 作班级 → `400 class 非法`；非数字 `exp` → `400 exp 非法`；请求体 >64 KB → `413`；非 POST → `405`；落盘异常 → `500` 且进程存活。
- 落盘：`data/<班级>/<实验>/<学号>.jsonl`，字段顺序固定 `sid/name/class/exp/seed/step/params/metrics/verdict/ts/recv/ip/ua`，只用追加写；`SIGSYSLAB_DATA` 可改根目录；`data/` 必须在 `.gitignore` 内。
- 身份：无 `localStorage['sigsyslab.who.v1']` 时首启强弹登记框（不可 Esc 关闭）；保存后顶栏显示「姓名 / 班级 · 学号」；导出 JSON 带 `student`。
- 种子：`seed` 缺省取学号（非数字则 `FNV-1a` 取模 1e8）；扰动键 `FNV-1a(seed|exp|key)`；连续量最多 2 个、幅度 ≤ ±3%；离散量只有 `K` 挪 1 档；`duty/N/n/fs` 不扰动；`GET /api` 回传 `seed` 与实参 `params`；同一学号任意机器结果一致（自检 #24–#26）。

**M1-4/M1-5/M1-6 验收基线（v0.1.1 实测，回归时按此对齐）**

- 判据：15 条判据按「步号 → 内核指标」挂在 9 个实验上（signal 1/2、convolution 1/2、fourier 1/6、gibbs 2/3、filter 3、sampling 2、modulation 1、transform 3/4、state 2/8）；`GET /check?exp=&step=&<参数>&seed=` 返回 `{ok,exp,step,judged,pass,judge,metric,actual,msg}`。阈值只在内核，`guide.steps[i].judge` 只下发展示文本（如「最大超调量 ∈ [0.140, 0.240]」）。
- 拦截：点「标记完成」先打 `/check`；`pass=false` 时按钮不置完成、判据块转红并给出「实测 0.251 高于上界 0.240」，同时 `POST /submit` 记一条 `verdict:"fail"`；`judged=false` 表示该步无自动判据（以图上现象为准）直接放行；内核不可达时明确提示「未自动核验」后放行，不假装核验过。
- 看板：`/board` 输出 `classes`（data 下班级目录）、`exps`（该班实验目录）、`students/submits/passedSteps/stepTotal` 与 `rows[]{sid,name,pass,fail,submits,seed,steps[],total,first,last,minutes}`；按学号升序；坏行跳过；达标步按 `(sid,step)` 去重。`/export.csv` 列序固定为 §7 定义，带 UTF-8 BOM，班级名/姓名含逗号时按 CSV 规则加引号。
- 访问控制：`detectLanIp()` 优先 `SIGSYSLAB_LAN`，否则扫 `ipconfig` 输出取第一个私有网段 IPv4（跳过 `127.` 与 `169.254.`，实测取到 `192.168.2.32`）；`serve` 启动打印「学生访问」地址与「教师看板」URL；`/board`、`/export.csv` 需 `?token=` 或 `X-SigSysLab-Token`（缺省 `teacher`，`SIGSYSLAB_TOKEN` 可覆盖），错口令 `403`；CORS 只反射 `localhost/127.0.0.1/[::1]` 与私有网段 Origin，其余不发 CORS 头；`OPTIONS` 预检同理，非可信 Origin 返回 403。

M1 完成判据：一节课 40 人，全部能提交、教师能在大屏看到实时进度，课后能导出全班 CSV。

> 遗留：M1-6 的「二维码」未做。纯仓颉实现 QR 编码并本机解码验证的成本高于本轮收益，先以「打印/复制局域网地址 + 学生手输」替代，二维码列入 M3-3「部署包与分发」一起做（届时可复用同一 LAN 探测函数）。



### M2 能自动评分、自动出报告（P1）

| ID | 工作项 | 验收标准 | 影响文件 |
| --- | --- | --- | --- |
| ✅ M2-1 | 可判分题库（v0.2.0 已实现）| 思考题支持「单选 / 多选 / 数值填空」，答案与容差在内核侧，前端只交答案；答错可看解析 | `src/app_quiz.cj`、`src/app_guides.cj`、`web/app.js` |
| ✅ M2-2 | 单一事实源评分（v0.2.0 已实现）| 四项权重（步骤完成度 / 指标达标度 / 思考题正确率 / 报告完整度）写在一个 `rubric.json`；前端、教师端、CSV 读同一份 | 新增 `rubric.json`、`src/app_score.cj`、`src/rubric_asset.cj` |
| ✅ M2-3 | 报告自动生成（v0.2.0 已实现）| 用学生 JSON 填进现有 docx 模板的「参数预设 / 实测指标 / 截图」三处，一键出个人报告；图注与篇幅不变形 | `tools/prepare_templates.py`、`reports/*.docx` 模板、`src/app_report.cj` |
| ✅ M2-4 | 归档导出（v0.2.0 已实现）| 全班 zip：每人 `{报告.docx, 结果.json, 截图.png}`；CSV 列定义见 §7 | `src/app_zip.cj`、`src/app_report.cj`、`src/app_shot.cj` |
| ✅ M2-5 | 入口门禁（2026-12-31 已实现）| 学生**先登录、并答对当前实验全部随堂测验题**才允许进仿真台；判定以服务端记录为准（换浏览器/清缓存仍成立）；教师口令可直接通行 | `src/app_gate.cj`、`src/app_server.cj`、`web/app.js`、`web/index.html` |

**M2 验收基线（v0.2.0 实测，回归时按此对齐）**

- 题库：`GET /quiz?exp=` 只下发题干/选项/题型，**不下发答案与容差**；`POST /quiz` 收 `qid` + 答案判分，单选/多选全对才给 1 分、数值填空按容差，答错返回解析。9 个实验合计 28 题（实验六 4 题，其余 3 题）；前端进度存 `localStorage['sigsyslab.quiz.<班级>.<学号>.<实验>']`，同题重答取最高分，不刷分；判分记录以 `verdict:"quiz"` 追加进 jsonl（带 `qid`、`score`）。
- 评分：`rubric.json`（仓库根，1.8 KB）是唯一事实源，`weights{steps:40,metrics:30,quiz:20,report:10}`、`quizTotal:3`、15 条判据；`GET /rubric` 原样回传口径；`scoreOf()` 输出 `ScoreBreak{pSteps,pMetrics,pQuiz,pReport,total}`，前端总览页 KPI、教师看板、CSV、个人报告共用；报告维度口径 = 已采集截图数 ÷ 步骤数；四维缺项按 0 计并整体按 100 归一（`weights` 之和 ≠ 100 时内核按比例归一）。
- 报告：`GET /report?token=&class=&exp=&sid=&name=` 生成 `.docx`（同时落盘 `data/<班级>/<实验>/<学号>/报告.docx`）。替换范围严格限定为五类占位：身份（`{{NAME}}/{{SID}}/{{CLASS}}/{{DATE}}/{{TEACHER}}`）、每步 `{{P<i>}}`（参数预设）/`{{M<i>}}`（实测指标）/`{{E<i>}}`（现象解释）、第五章汇总表同名行、`{{NOTE}}`（自动生成声明）与 `{{ANS}}`（学生版清空第六章答案）。**第三/五/八章的示例文风段落保留**，由 `{{NOTE}}` 声明请学生按本人实测改写。
- 截图：`POST /shot?class=&exp=&sid=&step=` 收原始 PNG 字节（≤ 4 MB，校验 `89 50 4E 47` 签名），落 `data/<班级>/<实验>/<学号>/shot-<步>.png`，先写 tmp 再 rename；前端由 `shotCanvas()` 合成为 1440×900（标题 + 步骤 + 参数串 + 两图等比 contain，不拉伸）。
- 归档：`GET /archive.zip?token=` 一次打包全班，结构 `每人目录/{报告.docx, 结果.json, 截图/shot-N.png}` + 根 `成绩.csv`（13 列、UTF-8 BOM）+ `归档说明.txt`；ZIP 为 store（不压缩）实现，CRC32 按标准向量自检，时间戳固定 1980-01-01 使输出可复现。
- 自检：`main.exe selftest` 36/36（新增 #29–#33：rubric 判据/权重归一、题库三题型判分且答案不下发、四维评分满分 100 与缺项 0、ZIP CRC 标准向量与 PK 头尾、9 份模板与 docx 身份/参数替换）。
- 门禁（M2-5 增量）：`GET /gate?class=&exp=&sid=[&token=]` 返回 `{logged,total,done,missing[],teacher,allow}`；`allow` 只在「班级+学号齐全」且「本实验 `verdict:"quiz"` 且 `score>0` 的题号覆盖全部题目」时为 `true`，令牌正确时 `teacher:true` 且 `allow:true`。前端所有进仿真台的路径（顶栏页签、总览按钮、讲义页按钮、`?page=sim` 深链）都收敛到一个门禁函数：未登录先弹登录框（「登录并继续」），已登录直接弹门禁版测验（不可关闭、答对全题才放出「进入仿真台」）；未解锁时页签带「锁」标记。内核未连时退回本地进度核对并在提示里注明，不静默放行。

### M3 规模化与可持续（P2）

| ID | 工作项 | 验收标准 | 影响文件 |
| --- | --- | --- | --- |
| ✅ M3-1 | 并发压测（v0.3.0 已实现）| 40/80 并发跑 `n=2048` FFT 与 RK4 积分，记录 P50/P95；P95 > 800ms 必须给优化方案 | `src/app_bench.cj`、`src/main.cj`、`tools/bench_http.ps1`、`docs/perf-http.md` |
| ✅ M3-2 | 截图与布局回归自动化（v0.3.0 已实现）| 20 个页面状态 × 三档分辨率的「零滚动条 + 无裁切」断言 + 1440×900 逐像素比对，一条命令跑完并给出差异图 | `tools/regress.ps1`、`docs/regress-baseline/`、`docs/regress-report.md` |
| ✅ M3-3 | 部署包与分发（v0.3.0 已实现）| 绿色包 + 免安装 + 机房批量分发脚本；教师机一键起服务 | `packaging/`、`tools/package.ps1`、`tools/deploy-classroom.ps1`、`dist/` |
| M3-4 | 平台边界（按机房实情决定） | macOS/Linux 构建可行性结论；平板触控与投影模式（大字号/高对比）是否纳入 | `run.ps1`、`web/style.css` |

**M3 验收基线（v0.3.0 实测，回归时按此对齐）**

- 压测（引擎侧，本机 24 逻辑核）：`SigSysLab.exe bench` 用 `spawn` 起 N 个 worker、每个跑 M 轮 `runExperiment` 全链路（参数解析 → 内核 → 序列/指标组装）。40 并发 × 20 轮：FFT P50 59.5 / P95 367.0 / P99 489.1 ms；RK4 P50 1.69 / P95 32.6 ms。80 并发 × 10 轮：FFT P50 130.5 / P95 662.9 / P99 1072.3 ms；RK4 P50 1.66 / P95 114.7 ms。P95 全在 800 ms 内（通过线），P99 在 80 并发时超线，余量说明写在 `docs/perf-http.md`。
- 压测（HTTP 侧）：`tools/bench_http.ps1` 用系统自带 `curl.exe --parallel`，每档 200 请求打 `GET /api?exp=fourier&f&n=2048&win=hann`。40 并发 P50 47.8 / P95 112.7 / P99 125.9 ms、456.9 req/s；80 并发 P50 110.6 / P95 224.1 / P99 245.7 ms、362.4 req/s。
- 分位口径：最近秩法 `idx = ceil(p·n) − 1` 夹到两端，`benchSelfCheckOk()` 用 1..100 样本校验 P50=50/P95=95/P99=99/max=100/mean≈50.5，作为自检 #34 的一部分。
- 回归套件：`tools/regress.ps1` 一条命令覆盖 20 个状态（home + 9 个讲义 + 9 个仿真台 + 教师看板）× 1280×720 / 1440×900 / 2560×1440 三档几何断言，再在 1440×900 各截一张与 `docs/regress-baseline/` 逐像素比对（阈值 0.3%，单通道差 >24 记差异），输出 `docs/regress-report.md` 与 `tools/regress-out/diff-*.png`。判定口径：页面级（`docH==innerH`、`bodyH≤innerH`、`scrollW==innerW`）与文字类容器被 `overflow:hidden` 裁切 → 失败；图表容器自述高度超出可视区 → 记「提示」不失败（图表按容器重绘）。`-UpdateBaseline` 重拍基线。
- 截图稳定性：脚本先落一次固定身份（`sigsyslab.who.v1` + `helpSeen`），避免首访「登记班级·学号·姓名」遮罩的淡入态进入基线；`Open-State` 等 `document.fonts.ready`，`Save-Shot` 连拍至两帧字节一致（否则公式换行位置不同会让同一状态在 0.06% 与 11.7% 之间跳）。
- 打包：`tools/package.ps1` 从 `cjpm.toml` 取版本，产出 `dist/SigSysLab-v<ver>-win64/`（exe + 2 个运行时 DLL + LICENSE + `启动.bat` + `使用说明.txt` + 9 份 `.sigpkg`）、同名 zip 与 `dist/SHA256SUMS.txt`；脚本内置断言：恰好 1 个 exe、2 个 DLL、9 份模板、`启动.bat` 纯 ASCII、版本号已替换。
- 分发：`tools/deploy-classroom.ps1 -MachinesFile lab.csv` 用 robocopy `/MIR` 镜像到 `\\<主机>\C$\SigSysLab`，逐文件比对源侧 SHA-256，写 `docs/deploy-report.md`；`-Start` 追加远程起服务（`SigSysLab.exe serve 8771`），`-DryRun` 只打印命令。目标机需开 `C$` 管理共享且当前账号有管理员权限。
- 自检：`main.exe selftest` 36/36（新增 #34：分位口径 1..100 自检 + 2 worker 冒烟计数守恒）。

### 内容侧（与里程碑并行，不算版本功能）

- C1 ✅（已落地）：实验四「直流分量 D」补进讲义原理解读，并与「占空比 ≠ 0.5 出现偶次谐波」判据串联——第 5 步 `expect` 同时给出 D = A(2·duty − 1) 的理论值、均值读数的对照与谐波谱偶次谐波不为零的现象；并加了一条「均值 ≠ 直流分量 D」误区。
- C2 ✅（已落地）：9 个实验分级——01 典型信号（课内前 4 步）、02 卷积与 LTI（课内前 3 步）、03 FFT（课内前 4 步）、04 傅里叶与吉布斯（课内 5 步全做）为「课内必做」，其余 5 个为「课后选做」；分级数据由内核 `/api?exp=catalog` 下发（`track` / `core`），前端据此渲染左栏「必做」角标、引导条课后步虚线与提示文案。
- C3 ✅（已落地）：每个实验 3 道课前自测（单选、点选即判分、带解析），答案写入 `localStorage` 的 `pre` 映射，讲义右栏顶端显示「已答对 N/3」。
- 验收基线：9 个实验 `guideCheck()` 强制断言每实验 ≥3 题、`core` 落在 (0, steps] 内、选项 ≥2 且答案下标合法；`main.exe selftest` 25/25 通过；三档分辨率（1280×720 / 1920×1080 / 2560×1440）讲义与仿真台均零滚动条、无裁切。

---

## 4. 接口契约

### 4.1 现有接口（向后兼容，签名不得变更）

```
GET /api?exp=<key>&<参数名>=<值>&…
```

`exp ∈ {signal, convolution, fourier, gibbs, filter, sampling, modulation, transform, state}`，响应字段保持 `ok / title / xlabel / ylabel / xlabel2 / ylabel2 / note / series[] / metrics[] / hints[] / guide{}`。**新增字段只能追加**，不得改名或删除；前端必须容忍未知字段。

### 4.2 新增：提交实验记录

```
POST /submit
Content-Type: application/json; charset=utf-8
```

```jsonc
{
  "sid": "2023010101",        // 学号，必填，1–32 位
  "name": "张三",              // 姓名，必填
  "class": "信号2301",         // 班级，必填
  "exp": "gibbs",            // 实验 key，必填
  "seed": 2023010101,        // 参数种子，必填
  "step": 5,                 // 步骤序号，从 1 开始
  "params": { "wave": "square", "K": 20, "duty": 0.25 },
  "metrics": [ { "k": "最大超调量", "v": 0.184058 } ],
  "verdict": "pass",          // pass / fail / skip，检查点结论
  "ts": "2026-12-30T09:12:33+08:00"
}
```

响应：

```jsonc
{ "ok": true, "saved": 1, "path": "data/信号2301/gibbs/2023010101.jsonl" }
```

约束：

- 校验失败返回 `400` + `{"ok":false,"error":"<字段> 非法"}`；
- 服务端只追加、不改写历史；同一 `(sid, exp, step)` 允许多条（重试留痕）；
- 落盘失败返回 `500`，但**不得**让服务中断；
- 前端提交失败必须可见（角标/提示），并进入重试队列（最多 3 次，间隔退避）。

### 4.3 新增：教师看板与导出

```
GET /board?class=<班级>&exp=<key>&token=<教师口令>       → 每人每步的完成/达标/时间摘要
GET /export.csv?class=<班级>&exp=<key>&token=<教师口令>  → text/csv; charset=utf-8（带 BOM）
GET /netinfo                                            → 本机局域网地址与可访问 URL（不需口令）
```

看板只读取记录，不写库；教师口令通过 `?token=` 或请求头 `X-SigSysLab-Token` 传入，缺省 `teacher`，可用环境变量 `SIGSYSLAB_TOKEN` 覆盖，不改动学生侧。

`/board` 响应（字段只增不减）：

```jsonc
{
  "ok": true, "class": "信号2301", "exp": "gibbs", "stepTotal": 5,
  "classes": ["信号2301"], "exps": ["gibbs"],
  "students": 1, "submits": 3, "passedSteps": 1,
  "rows": [{ "sid": "2023010101", "name": "张三", "pass": 1, "fail": 1, "submits": 3,
             "seed": 2023010101, "steps": [2], "total": 5,
             "first": "2026-12-30T12:25:12+08:00", "last": "2026-12-30T12:25:29+08:00", "minutes": 0.3 }]
}
```

### 4.5 新增：课中检查点

```
GET /check?exp=<key>&step=<n>&<参数名>=<值>&…&seed=<seed>
```

```jsonc
{ "ok": true, "exp": "gibbs", "step": 2, "judged": true, "pass": false,
  "judge": "最大超调量 ∈ [0.140, 0.240]", "metric": "最大超调量", "actual": "0.251",
  "msg": "实测 0.251 高于上界 0.240（判据 最大超调量 ∈ [0.140, 0.240]）" }
```

- `judged=false` 表示该步没有硬判据（`pass` 恒为 `true`），前端按「以图上现象为准」放行。
- 判据定义（阈值）只在 `src/app_guides.cj`，绝不下发到前端；前端只能用 `pass/actual/msg` 做提示。
- `step` 越界返回 `{ok:false,error:"步骤超出范围"}`，未知实验返回 `{ok:false,error:"未知实验：…"}`。

### 4.6 新增：入口门禁

```
GET /gate?class=<班级>&exp=<key>&sid=<学号>[&token=<教师口令>]
```

```jsonc
{ "ok": true, "exp": "gibbs", "logged": true, "total": 3, "done": 2,
  "missing": [3], "teacher": false, "allow": false }
```

- 规则：学生**只有登录（班级 / 学号 / 姓名齐全）并且完成随堂测验**，才允许进仿真台做实验；门槛落到接口上，前端换一套 UI 也绕不过去。
- 「完成」= 本实验题库的每一题都答对过：只认 `verdict:"quiz"` 且 `score > 0` 的记录，同题重答多次只算一次；`missing` 给出还没答对的题号。
- `class` / `sid` 缺失、超长或含路径穿越字符时按未登录处理（`logged:false`，全部题算未做），不读任何文件。
- 令牌（`?token=` 或 `X-SigSysLab-Token`，缺省 `teacher`）正确时 `teacher:true`、`allow:true`，供教师课上演示；学生侧不新增账号、密码、会话。
- 未知 `exp` 返回 `400` + `{"ok":false,"error":"exp 非法"}`；响应字段只增不减。
- 前端约定：`allow:false` 时不得渲染仿真台（页签点不动、深链停在总栏）；内核不可达时按本地进度表核对并在 UI 上注明「未自动核验」。

### 4.4 不引入的东西

- 不做账号体系、不做 JWT、不引入数据库服务；登录态最小化为「班级口令 + 学号」。
- 不引入任何第三方运行时依赖（仓颉工程保持零依赖，前端保持零框架零构建）。

---

## 5. 数据落盘规范

```
data/
└─ <班级>/<exp>/<学号>.jsonl     每条提交一行 JSON（与 §4.2 请求体同构 + server 字段）
```

- 追加字段：`recv`（服务器接收时间）、`ip`（仅内网，用于排查）、`ua`（截断 120 字符）。
- 写入必须**原子追加**（`open append` 后整行写入 + `\n`），禁止读-改-写整文件。
- 目录按需创建；`data/` 不纳入 git（写进 `.gitignore`）。
- 隐私：只存学号、姓名、班级与实验数据，不采集设备指纹等额外信息。
- 备份：教师一键导出 zip 即视为归档，平台不做后台自动备份。

---

## 6. 参数种子与可复现

- `seed` 默认取学号（可手工改），作用域 `(sid, exp)`。
- 派生规则必须**纯函数、可跨平台复现**：`h = FNV-1a(seed + exp)`；扰动只作用于连续量（频率、幅度、时延、衰减系数），范围 ≤ ±3% 或参数步长的 1 档，不得让判据失效。
- 派生后的实际参数**回写到** `params` 一起提交，教师复核看到的是真实值。
- 同一 `seed` 在任何机器上必须给出同一 `series` 与 `metrics`（自检项覆盖：抽 3 个实验断言复现一致）。
- 种子取值必须**不设位数假设**：学号可能是 10 位也可能 12 位。噪声发生器（`lcgNext`）先把状态折回 `[0, 2147483646]` 再递推，避免 12 位学号导致 Int64 乘法溢出——曾表现为 `/api` 连接被异常打断、前端只看到 `Failed to fetch`。

---

## 7. 评分规则（M2）

- 单一事实源：`rubric.json`，任何一端不得内联权重。
- 四维权重默认：步骤完成度 40%、指标达标度 30%、思考题 20%、报告完整度 10%（合计 100%；若删减某一维，其余按比例归一化，不得留下「不满 100%」的空档）。
- 指标达标度用「容差判据」表达：`{ "metric": "最大超调量", "min": 0.15, "max": 0.20 }`，容差写在 rubic 中，不写在前端。
- CSV 列（固定顺序）：`班级, 学号, 姓名, 实验, 种子, 步骤完成, 达标步骤, 思考题得分, 报告状态, 总分, 首次提交, 末次提交, 用时(分钟)`。
- 落地口径（v0.2.0）：每维先算百分比再按权重加权，`total = Σ(wᵢ·pᵢ)/100`；步骤完成度 = 达标步数 ÷ 步骤总数，指标达标度 = 有判据步骤的达标数 ÷ 有判据步骤数，思考题 = 答对题数 ÷ 题数（每题 1 分），报告完整度 = 已采集截图数 ÷ 步骤数。缺项按 0 计；`weights` 之和 ≠ 100 时内核先按比例归一（`normalizeWeights`），绝不留下「不满 100%」的空档。
- 判据容差与题库答案一律放在 `rubric.json` / `app_quiz.cj`，前端只展示 `guide.steps[i].judge` 的文本、只上传答案；教师口令缺失时 `/rubric` 可读（口径公开），`/board`、`/export.csv`、`/report`、`/archive.zip` 仍需口令。

---

## 8. 报告自动生成规范（M2-3）

- 模板来源：`reports/*.docx`（现有 9 份即模板，版式不动）。
- 占位约定：模板中已有「操作路径 / 参数预设 / 预期现象 / 实测指标 / 现象解释」段落与「图 N」图注，填充时**只替换同类段落文本与 `word/media/*.png` 字节**，不新增/删除段落，保持每份报告的图片数量不变。
- 截图口径：1440×900，PNG；显示尺寸 5.83 in × 3.64 in（`5334000×3333750` EMU），比例 16:10，不得拉伸。
- 校验：生成后必须通过 `scripts/verify_repo.py`（内嵌图数量、docx 完整性）；抽样用 Word 导出 PDF 目测排版。
- 学生个人报告不得包含教师版答案与评分细则。
- 落地实现（v0.2.0，踩坑后固定，不要换另一种做法）：
  - **构建期**：`python tools/prepare_templates.py`（Python 仅开发期，见 §15.2）把 9 份 `reports/*.docx` token 化并打包成 `.sigpkg` 自定义容器（放 `build/templates/`，随交付包进 `templates/`）；**运行期**由纯仓颉做 token 替换 + store（不压缩）ZIP 组装（仓颉标准库无 zip/zlib，见 `src/app_zip.cj`）。
  - **容器格式**（纯 ASCII 头 + 二进制体，偏移为**文件绝对偏移**，改这里必须同步自检）：`SIGPKG1\n` / `F <部件数>\n` / `P <部件名> <偏移10位补零> <长度10位补零>\n` × F / `M <槽位数>\n` / `S <序号> <media 名>\n` × M / `END\n` + blob。
  - **token 规则**：每步四段按出现顺序编号——`参数预设：` → `{{P<i>}}`、`实测指标：` → `{{M<i>}}`、`现象解释：` → `{{E<i>}}`；第五章汇总表（表头含「参数预设」「实测指标（逐项）」）第 i 行填 `{{P<i>}}/{{M<i>}}`；身份 `姓名/学号/班级/实验日期/指导教师` 与表内 `【待填：…】` → `{{NAME}}/{{SID}}/{{CLASS}}/{{DATE}}/{{TEACHER}}`；`本报告为实验报告撰写示例…` 段 → `{{NOTE}}`；第六章「题 N：」后的答案段 → `{{ANS}}`（学生版清空）。
  - **槽位映射**：槽 1 固定为平台总览页图 `assets/report-overview.png`；槽 2..N 为第 1..N-1 步学生截图，缺失用 `assets/report-placeholder.png` 兜底——**图片数量恒等于模板原值**，一张不增一张不减。
  - **token 值**：`P<i>` 取该生该步最近一次提交的 params（无则回落 guide 的 preset）；`M<i>` 由内核按同一参数重算 metrics 拼成 `k = v`；`E<i>` = 「以本次提交的参数运行内核：「…」。」+ 命中判据时追加「内核判据「…」核验为达标/未达标（msg）」；`DATE` 取当天、`TEACHER` 取 `SIGSYSLAB_TEACHER`（缺省「任课教师」）；所有值做 XML 转义。
  - **守恒校验**：每份模板必须满足 `P 数 == M 数 == E 数 == 汇总表行数`，媒体数 == 步数 + 1（9 份合计 54 步、63 张图，逐份 7/6/7/6/7/7/6/8/9）；`verify_repo.py` 的媒体数下限按此写死，动模板必须同步改这两处。

---

## 9. 前端规范

- **三视图**：`?page=home` / `?page=doc&exp=` / `?page=sim&exp=&step=`。新增视图（如 `?page=teacher`）不得破坏既有深链。
- **零滚动条是硬约束**：新增内容先接进「高度链」，再靠多栏流与按比例微缩装下；**禁止**用 `overflow:auto` 兜底；隐藏视图（`display:none`）不做尺寸判定。
- **控件约定**：参数控件 id 一律 `#c_<参数键>`，带 `data-k`；`range` 变更派发 `input`、`select` 派发 `change`，否则不触发重算。
- **参数只由学生动手设置**：分步引导里的 `preset` 只用于渲染「参数变更」清单，**不得写回控件**——切步（含 `?page=sim&step=N` 深链）只换引导内容，不改参数；前端不提供「一键套用本步参数」，也不提供「恢复默认」。教学中「调到本步状态」这一步必须由学生完成。
- **判据展示**：比较类结论必须同时给出「实测值 / 理论值 / 相对误差」，不得只给「对/错」。
- **提示与错误**：内核离线、参数非法、提交失败三种状态都要有可见反馈；控制台零报错是发布前置条件。
- **埋点最小化**：只记录 §4.2 约定的字段，不做行为流埋点。

---

## 10. 后端规范（仓颉）

- **技术栈优先仓颉（见 §15）**：新增的接口、校验、统计、导出先落在仓颉侧，不引入其他语言的运行时。
- 路由集中在 `app_server.cj`；业务分文件（`app_records.cj` 负责记录，`app_experiments.cj` 负责编排）。
- `POST` 必须完整读取 `Content-Length` 指定的字节数，超过 64 KB 直接 `413`，避免半包/挂住。
- 单连接一个 `spawn` 线程的模型保持不变；新增落盘不得加全局锁（按人按文件追加，天然无冲突）。
- 数值计算不进 HTTP 层；所有绘图序列由 `core_*.cj` 产生，`app_*.cj` 只做编排与格式化。
- 自检每新增一条规则就加一个 `selftest` 断言；`selftest` 必须保持 0 失败，失败即视为构建不通过。

---

## 11. 构建、校验与发布（DoD）

### 11.1 发布前必跑（顺序固定，任何一步失败即停止）

| # | 命令 | 通过标准 |
| --- | --- | --- |
| 1 | `.\tools\build_assets.ps1` | 输出 `web_assets.cj 已生成：N 个资源` |
| 2 | `cjpm build` | `cjpm build success`，0 warning |
| 3 | `main.exe selftest` | `35 通过, 0 失败`（新增断言后数量同步增长；总览页 KPI 与之一致） |
| 4 | `python scripts/verify_repo.py` | 全部 `[ OK ]`，末行「全部校验通过」（含「总览页自检项数 = `selftest` 实际通过项数」） |
| 5 | `.\tools\cdp_smoke.ps1` | 三视图切换无控制台报错 |
| 6 | `.\tools\cdp_probe.ps1` | 1280×720 / 1920×1080 / 2560×1440 溢出量 = 0 |
| 7 | 截图口径抽查 | 至少 3 个实验的仿真台截图与图注一致 |

### 11.2 版本与发布

- 版本号：`0.0.x` 递增，`cjpm.toml` 与 README 标题同步；功能型改动（新增接口、视图、评分）才升 `0.1.0`。
- 每次发布：commit → 双远端 push（`origin` = GitHub、`gitcode` = GitCode）→ `tag v0.0.x` → GitHub 发 **pre-release**（附 zip）→ GitCode 发 release 正文（该平台不支持 prerelease 与二进制附件）。
- commit message 用中文、首行 `scope: 摘要`（如 `reports:` / `web:` / `core:` / `release:`）。
- 发布包与 `SHA-256` 必须写进 release 正文。
- 交付包结构（v0.2.0 起）：`SigSysLab.exe` + `libcangjie-runtime.dll` + `libboundscheck.dll` + `启动.bat` + `使用说明.txt` + `LICENSE` + `templates/*.sigpkg`（9 份，约 2.2 MB）。`templates/` 必须与 exe 同目录随包分发，缺了 `/report` 直接 404；如果改过 `reports/*.docx`，必须先重跑 `python tools/prepare_templates.py` 再打包。
- 包里 exe 只允许一份（`verify_repo.py` 会断言），`dist/` 下同时存在多版本目录会导致校验失败，发新版时删除旧目录。

### 11.3 编码与资源约定（踩过坑，必须遵守）

- `*.ps1` 一律 **UTF-8 with BOM**（兼容 Windows PowerShell 5.1），并至少在 pwsh 7 下实测一次。
- `启动.bat` 纯 ASCII + CRLF；`web/` 一律 LF（`.gitattributes` 已声明）。
- 改前端后必须重跑 `build_assets.ps1`，否则 exe 里仍是旧壳。
- 改前端后必须递增 `web/sw.js` 的 `CACHE` 名，否则老用户拿到旧缓存。
- `tools/gen_labs.js` 会覆盖手改的 `web/labs.js`，重跑前先确认。
- 编译前先结束正在运行的 `main.exe` / `SigSysLab.exe`，否则链接报 `Permission denied`。

---

## 12. 非目标（本轮不做）

- 多租户、云端部署、跨校共享；账号密码体系与找回。
- 移动端原生 App、iOS/Android 打包。
- 论文级自动判卷（自然语言答案评分）。
- 与教务系统/学习通的深度对接（导出 CSV/zip 供导入即可）。
- 第三方前端框架、打包器、数据库服务。
- 任何语言的旁挂运行时进程（技术栈约束见 §15，例外须在 §15.3 登记）。

---

## 13. 变更流程

1. 提需求 → 在 §3 增加/修改条目（含验收标准与影响文件）。
2. 先改本规范，再改代码；代码与规范不一致视为缺陷。
3. 实现后按 §11.1 逐条跑通，附验证记录（截图/日志/CSV 样例）。
4. 发版按 §11.2 执行；规范本身随版本更新「规范版本」与「代码基线」两行。
5. 任何「非仓颉」实现先对照 §15：能改仓颉就改，确实要例外就补 §15.3 登记表。

---

## 14. 待确认事项（需要教学侧决策）

- 班级口令的强度与是否需要按实验轮换（当前实现：单一口令，缺省 `teacher`，可用 `SIGSYSLAB_TOKEN` 覆盖，请求头 `X-SigSysLab-Token` 或 `?token=` 传递；按实验轮换只需在 `/board`、`/export.csv` 前加一层「实验级口令」校验）。
- 教师看板是否需要「学生视角的历史记录回看」（当前看板只能汇总统计，不能点开某个学生看每步参数与截图）。
- 课内必做/选做划分已按建议落地（见 §3 C2），如教学侧调整，只需改 `src/app_guides.cj` 里对应实验的 `gPlan` 与课内步数，前端无需改动。
- 报告是否必须由平台生成（而非学生自己写），这决定 M2-3 的优先级。→ **已定（v0.2.0）**：平台生成个人报告骨架（身份、参数、指标、截图、判据核验结论），第三/五/八章的示例文风段落保留，由 `{{NOTE}}` 声明请学生按本人实测改写；完全交由学生撰写的版本不另做。
- 学生报告是否落盘到 `data/`（当前 `GET /report` 会写 `data/<班级>/<实验>/<学号>/报告.docx`，教师下载即可拿到）→ 待教学侧确认是否需要「学生自己下载」入口（当前只有教师端按钮与直链）。
- 机房实际环境：Windows 版本、屏幕分辨率、是否有局域网与投影。

---

## 15. 技术选型原则：优先仓颉技术栈

本项目的立身点之一是「国产编程语言赋能电子信息实验软件」。因此**任何新增能力，默认先用仓颉实现**；换用其他语言必须走本节例外流程，并在 §15.3 登记。

### 15.1 必须遵守

- **运行时只用仓颉**：交付包内只允许 `SigSysLab.exe`（仓颉编译产物）+ 仓颉运行时 DLL（`libcangjie-runtime.dll`、`libboundscheck.dll`）+ 静态资源与文档。不得在运行时旁挂 Python / Node / JVM 进程，也不得为某个功能单独起一个别的语言的本地服务。
- **能进内核的不要放前端**：数值、判据、校验、参数派生、记录解析、统计聚合一律先写在 `core_*.cj` / `app_*.cj`。前端只做绘图、交互与展示（浏览器里只能跑 JS，这是唯一默认例外）。
- **能做成子命令的不要做成外部脚本**：批量导出、报告填充、批量校验类需求，优先加 `main.exe` 子命令（现有 `serve / selftest / experiments / guide / guides / export`），而不是新增一个 `.py` 或 `.ps1`。
- **依赖先看仓颉生态**：引入依赖前先确认仓颉标准库与 CJPM 生态是否已有等价实现（如 `std.collection`、`std.convert`、`std.env`）；不要为了省事把一个「非仓颉方案」当默认解。评估结论（用了什么、为什么没用仓颉）记入提交信息。
- **不引入前端框架/打包器**：这是既有约束（见 §12），也属于本节范围——`web/` 保持零构建原生 HTML/CSS/JS。

### 15.2 允许的例外（仅限开发期，不得进交付包）

| 场景 | 允许做法 | 边界 |
| --- | --- | --- |
| 仓库静态校验、截图/图像批处理、社交预览图生成 | 可用 Python / PowerShell 脚本（现为 `scripts/verify_repo.py`、`scripts/make_social_preview.py`、`tools/*.ps1`） | 只在开发机跑，不进 `dist/`，不参与学生端任何流程 |
| 文档格式处理（docx 结构替换、PDF 预览） | 可用现成 Python 库 | 产物是 `reports/*.docx` 等静态文件，运行时不依赖 |
| 前端资源打包 | `tools/build_assets.ps1` 把 `web/` 编成 Base64 内嵌 | 只是构建胶水，编译产物仍是纯仓颉 exe |
| 仓颉生态暂时缺失、且自研成本明显过高的单点工具 | 可临时用其他语言，但必须在 §15.3 登记 | 需要给出「何时迁回仓颉」的判断条件 |

### 15.3 例外登记表（新增例外必须补一行）

| 名称 | 语言 | 用途 | 为什么不写成仓颉 | 迁回条件 |
| --- | --- | --- | --- | --- |
| `scripts/verify_repo.py` | Python | 校验内嵌资源与 `web/` 字节一致、9 份 docx 完整性、`dist/` 齐备 | 需要遍历 zip/docx 结构与 sha256，Python 现成库最省事 | 出现「仓颉一键校验」诉求或 CI 需要单二进制时，改为 `main.exe verify` |
| `scripts/make_social_preview.py` | Python | 生成社交预览图 | 图像合成属一次性素材生产 | 若仓颉侧有图像编解码库可用则迁移 |
| `tools/build_assets.ps1`、`cdp_*.ps1`、`rebuild.ps1` | PowerShell | 资源打包、CDP 截图与布局探针、一键重建 | 构建与浏览器自动化胶水，依赖 Edge CDP | 保持现状（不进交付包） |
| `tools/gen_labs.js` | Node.js | 早期生成 `web/labs.js` 初稿 | 一次性脚手架，现已手工维护 | 不再运行；若需重新生成，改为 `main.exe` 子命令或直接手写 |

### 15.4 验收

- 新增功能提交时，代码审查先问一句「这段为什么不是仓颉」，答案写进 commit 正文。
- 交付包解压后若不是「1 个 exe + 2 个仓颉 DLL + 静态资源/文档」，视为不合规。
- `spec.md` 与本节的例外表不一致（出现未登记的外部运行时依赖）视为缺陷，按 §13 流程修正。
