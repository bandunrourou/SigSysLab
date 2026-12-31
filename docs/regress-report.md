# 布局与截图回归报告（M3-2）

采集时间：2026-12-31 09:09　状态数：20　分辨率：1280×720 / 1440×900 / 2560×1440　截图基线：docs\regress-baseline（1440×900）

判定：每档 `docH == innerHeight`、`scrollWidth == innerWidth`、文字类容器无被 `overflow:hidden` 裁切；截图与基线差异 ≤ 0.3%。「提示」列记录图表容器自述高度大于可视区的情况（图表按容器重绘，记警告不判失败）。

| 状态 | 布局（三档） | 提示 | 截图比对（1440×900） | 结论 |
| --- | --- | --- | --- | --- |
| home | OK |  | 差异 0.00% | 通过 |
| doc-signal | OK |  | 差异 0.00% | 通过 |
| doc-convolution | OK |  | 超出阈值 2.77% → diff-doc-convolution.png | 失败 |
| doc-fourier | OK |  | 差异 0.00% | 通过 |
| doc-gibbs | OK |  | 差异 0.00% | 通过 |
| doc-filter | OK |  | 差异 0.00% | 通过 |
| doc-sampling | OK |  | 差异 0.00% | 通过 |
| doc-modulation | OK |  | 差异 0.00% | 通过 |
| doc-transform | OK |  | 差异 0.00% | 通过 |
| doc-state | OK |  | 差异 0.00% | 通过 |
| sim-signal | OK |  | 差异 0.04% | 通过 |
| sim-convolution | OK | 1280x720[图表容器 1] | 差异 0.04% | 通过 |
| sim-fourier | OK | 1280x720[图表容器 1] | 差异 0.00% | 通过 |
| sim-gibbs | OK | 1280x720[图表容器 2] | 差异 0.00% | 通过 |
| sim-filter | OK | 1280x720[图表容器 1] | 差异 0.01% | 通过 |
| sim-sampling | OK | 1280x720[图表容器 1] | 差异 0.00% | 通过 |
| sim-modulation | OK |  | 差异 0.00% | 通过 |
| sim-transform | OK | 1280x720[图表容器 3] | 差异 0.04% | 通过 |
| sim-state | OK | 1280x720[图表容器 2] | 差异 0.00% | 通过 |
| teacher | OK |  | 差异 0.00% | 通过 |

**结论：1 个状态失败，详见上表与 tools\regress-out。**
