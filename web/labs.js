/* 由 tools/gen_labs.js 依据仓颉内核的讲义数据生成：实验目录、控件定义、学习路径阶段 */
(function (g) {
  g.LABS = [
    {
      "key": "signal",
      "num": "01",
      "name": "典型信号与基本运算",
      "desc": "观察正弦、方波、脉冲、sinc、chirp 等典型信号，以及尺度、时移、反转、微积分、叠加与相乘运算",
      "level": "入门",
      "minutes": 15,
      "stepCount": 6,
      "track": "课内必做",
      "core": 4,
      "goal": "认识课程中的典型信号，掌握尺度、时移、反转、微积分、叠加与相乘六种基本运算对波形的影响，并能用峰值、RMS、能量三个指标定量描述信号。",
      "stage": "",
      "ctl": [
        {
          "k": "kind",
          "label": "信号类型",
          "type": "select",
          "options": [
            [
              "sine",
              "正弦波"
            ],
            [
              "cosine",
              "余弦波"
            ],
            [
              "square",
              "方波"
            ],
            [
              "triangle",
              "三角波"
            ],
            [
              "saw",
              "锯齿波"
            ],
            [
              "pulse",
              "矩形脉冲"
            ],
            [
              "sinc",
              "Sa(t) / sinc"
            ],
            [
              "expdecay",
              "指数衰减"
            ],
            [
              "chirp",
              "线性调频 chirp"
            ],
            [
              "noise",
              "白噪声"
            ],
            [
              "step",
              "阶跃信号"
            ],
            [
              "impulse",
              "冲激信号"
            ],
            [
              "am",
              "调幅波"
            ]
          ],
          "def": "sine"
        },
        {
          "k": "op",
          "label": "信号运算",
          "type": "select",
          "def": "gen",
          "options": [
            [
              "gen",
              "仅显示原信号"
            ],
            [
              "scale",
              "尺度变换 x(at+b)"
            ],
            [
              "shift",
              "时移 x(t-t0)"
            ],
            [
              "reverse",
              "时间反转 x(-t)"
            ],
            [
              "diff",
              "数值微分"
            ],
            [
              "integral",
              "数值积分"
            ],
            [
              "add",
              "叠加第二正弦"
            ],
            [
              "am",
              "与调制信号相乘"
            ]
          ]
        },
        {
          "k": "freq",
          "label": "频率 f (Hz)",
          "type": "range",
          "min": 0.5,
          "max": 20,
          "step": 0.5,
          "def": 2
        },
        {
          "k": "amp",
          "label": "幅度 A",
          "type": "range",
          "min": 0.1,
          "max": 2,
          "step": 0.1,
          "def": 1
        },
        {
          "k": "duty",
          "label": "占空比 / 调制度",
          "type": "range",
          "min": 0.1,
          "max": 0.9,
          "step": 0.05,
          "def": 0.5
        },
        {
          "k": "a",
          "label": "尺度因子 a",
          "type": "range",
          "min": 0.25,
          "max": 4,
          "step": 0.25,
          "def": 2
        },
        {
          "k": "shift",
          "label": "时移 t0 (s)",
          "type": "range",
          "min": -1,
          "max": 1,
          "step": 0.05,
          "def": 0.25
        },
        {
          "k": "f2",
          "label": "第二频率 f2 (Hz)",
          "type": "range",
          "min": 1,
          "max": 30,
          "step": 1,
          "def": 7
        },
        {
          "k": "mix",
          "label": "第二分量幅度",
          "type": "range",
          "min": 0,
          "max": 1,
          "step": 0.1,
          "def": 0.5
        },
        {
          "k": "dur",
          "label": "观测时长 (s)",
          "type": "range",
          "min": 0.5,
          "max": 4,
          "step": 0.5,
          "def": 2
        },
        {
          "k": "n",
          "label": "采样点数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "512"
        }
      ]
    },
    {
      "key": "convolution",
      "num": "02",
      "name": "卷积与 LTI 系统响应",
      "desc": "翻转—平移—相乘—求和：理解卷积积分/卷积和，以及差分方程描述的 LTI 系统",
      "level": "基础",
      "minutes": 20,
      "stepCount": 5,
      "track": "课后选做",
      "core": 5,
      "goal": "理解「翻转—平移—相乘—求和」四个动作，掌握线性卷积、连续卷积与圆周卷积的区别，并验证卷积交换律与 LTI 系统的零状态响应。",
      "stage": "",
      "ctl": [
        {
          "k": "xk",
          "label": "输入信号 x[n]",
          "type": "select",
          "options": [
            [
              "sine",
              "正弦波"
            ],
            [
              "cosine",
              "余弦波"
            ],
            [
              "square",
              "方波"
            ],
            [
              "triangle",
              "三角波"
            ],
            [
              "saw",
              "锯齿波"
            ],
            [
              "pulse",
              "矩形脉冲"
            ],
            [
              "sinc",
              "Sa(t) / sinc"
            ],
            [
              "expdecay",
              "指数衰减"
            ],
            [
              "chirp",
              "线性调频 chirp"
            ],
            [
              "noise",
              "白噪声"
            ],
            [
              "step",
              "阶跃信号"
            ],
            [
              "impulse",
              "冲激信号"
            ],
            [
              "am",
              "调幅波"
            ]
          ],
          "def": "pulse"
        },
        {
          "k": "hk",
          "label": "冲激响应 h[n]",
          "type": "select",
          "options": [
            [
              "sine",
              "正弦波"
            ],
            [
              "cosine",
              "余弦波"
            ],
            [
              "square",
              "方波"
            ],
            [
              "triangle",
              "三角波"
            ],
            [
              "saw",
              "锯齿波"
            ],
            [
              "pulse",
              "矩形脉冲"
            ],
            [
              "sinc",
              "Sa(t) / sinc"
            ],
            [
              "expdecay",
              "指数衰减"
            ],
            [
              "chirp",
              "线性调频 chirp"
            ],
            [
              "noise",
              "白噪声"
            ],
            [
              "step",
              "阶跃信号"
            ],
            [
              "impulse",
              "冲激信号"
            ],
            [
              "am",
              "调幅波"
            ]
          ],
          "def": "expdecay"
        },
        {
          "k": "mode",
          "label": "卷积模式",
          "type": "select",
          "def": "linear",
          "options": [
            [
              "linear",
              "线性卷积和"
            ],
            [
              "continuous",
              "连续卷积(乘 dt)"
            ],
            [
              "circular",
              "圆周卷积"
            ]
          ]
        },
        {
          "k": "nx",
          "label": "x 长度",
          "type": "range",
          "min": 8,
          "max": 128,
          "step": 8,
          "def": 64
        },
        {
          "k": "nh",
          "label": "h 长度",
          "type": "range",
          "min": 8,
          "max": 128,
          "step": 8,
          "def": 48
        },
        {
          "k": "decay",
          "label": "h 衰减系数",
          "type": "range",
          "min": 1,
          "max": 60,
          "step": 1,
          "def": 20
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "range",
          "min": 20,
          "max": 400,
          "step": 10,
          "def": 100
        }
      ]
    },
    {
      "key": "fourier",
      "num": "03",
      "name": "FFT 频谱分析与窗函数",
      "desc": "仓颉实现迭代基 2 FFT；观察频谱泄漏、窗函数作用、相位谱与 Parseval 能量守恒",
      "level": "核心",
      "minutes": 25,
      "stepCount": 6,
      "track": "课内必做",
      "core": 4,
      "goal": "掌握 DFT/FFT 的频率栅格与分辨率含义，观察频谱泄漏、窗函数对旁瓣的抑制、相位谱与 Parseval 能量守恒，理解仓颉实现的迭代基 2 Cooley-Tukey FFT。",
      "stage": "",
      "ctl": [
        {
          "k": "kind",
          "label": "信号类型",
          "type": "select",
          "options": [
            [
              "sine",
              "正弦波"
            ],
            [
              "cosine",
              "余弦波"
            ],
            [
              "square",
              "方波"
            ],
            [
              "triangle",
              "三角波"
            ],
            [
              "saw",
              "锯齿波"
            ],
            [
              "pulse",
              "矩形脉冲"
            ],
            [
              "sinc",
              "Sa(t) / sinc"
            ],
            [
              "expdecay",
              "指数衰减"
            ],
            [
              "chirp",
              "线性调频 chirp"
            ],
            [
              "noise",
              "白噪声"
            ],
            [
              "step",
              "阶跃信号"
            ],
            [
              "impulse",
              "冲激信号"
            ],
            [
              "am",
              "调幅波"
            ]
          ],
          "def": "sine"
        },
        {
          "k": "sub",
          "label": "显示内容",
          "type": "select",
          "def": "spectrum",
          "options": [
            [
              "spectrum",
              "幅度谱"
            ],
            [
              "phase",
              "幅度谱 + 相位谱"
            ],
            [
              "window",
              "窗函数对比"
            ]
          ]
        },
        {
          "k": "f",
          "label": "主频 f (Hz)",
          "type": "range",
          "min": 1,
          "max": 40,
          "step": 0.5,
          "def": 5
        },
        {
          "k": "f2",
          "label": "第二频率 f2 (Hz)",
          "type": "range",
          "min": 1,
          "max": 80,
          "step": 1,
          "def": 13
        },
        {
          "k": "mix",
          "label": "第二分量幅度",
          "type": "range",
          "min": 0,
          "max": 1,
          "step": 0.1,
          "def": 0
        },
        {
          "k": "noise",
          "label": "噪声强度",
          "type": "range",
          "min": 0,
          "max": 1,
          "step": 0.05,
          "def": 0
        },
        {
          "k": "win",
          "label": "窗函数",
          "type": "select",
          "options": [
            [
              "rect",
              "矩形窗"
            ],
            [
              "hann",
              "Hann 窗"
            ],
            [
              "hamming",
              "Hamming 窗"
            ],
            [
              "blackman",
              "Blackman 窗"
            ],
            [
              "bartlett",
              "Bartlett 窗"
            ]
          ],
          "def": "rect"
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "select",
          "options": [
            [
              "32",
              "32"
            ],
            [
              "64",
              "64"
            ],
            [
              "128",
              "128"
            ],
            [
              "256",
              "256"
            ]
          ],
          "def": "64"
        },
        {
          "k": "n",
          "label": "FFT 点数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "512"
        }
      ]
    },
    {
      "key": "gibbs",
      "num": "04",
      "name": "傅里叶级数与吉布斯现象",
      "desc": "周期信号的谐波分解：方波只含奇次谐波，有限项截断在跳变处产生约 9% 固定超调",
      "level": "进阶",
      "minutes": 20,
      "stepCount": 5,
      "track": "课内必做",
      "core": 5,
      "goal": "理解周期信号的谐波分解，比较方波与三角波的谐波衰减速度，并验证有限项截断在跳变处产生约 9% 的固定超调（吉布斯现象）。",
      "stage": "",
      "ctl": [
        {
          "k": "wave",
          "label": "周期波形",
          "type": "select",
          "def": "square",
          "options": [
            [
              "square",
              "方波"
            ],
            [
              "triangle",
              "三角波"
            ],
            [
              "saw",
              "锯齿波"
            ]
          ]
        },
        {
          "k": "K",
          "label": "谐波项数 K",
          "type": "range",
          "min": 1,
          "max": 40,
          "step": 1,
          "def": 7
        },
        {
          "k": "duty",
          "label": "方波占空比",
          "type": "range",
          "min": 0.1,
          "max": 0.9,
          "step": 0.05,
          "def": 0.5
        },
        {
          "k": "periods",
          "label": "显示周期数",
          "type": "range",
          "min": 1,
          "max": 10,
          "step": 1,
          "def": 2
        }
      ]
    },
    {
      "key": "filter",
      "num": "05",
      "name": "滤波器与频率响应",
      "desc": "窗函数法 FIR 设计与 IIR 差分方程：在单位圆上求 H(z)，观察通带、阻带与相位滞后",
      "level": "进阶",
      "minutes": 25,
      "stepCount": 6,
      "track": "课后选做",
      "core": 6,
      "goal": "掌握窗函数法 FIR 设计与 IIR 差分方程，理解 H(z) 在单位圆上求值得到频率响应，并观察通带、过渡带、阻带与输出相位滞后。",
      "stage": "",
      "ctl": [
        {
          "k": "ftype",
          "label": "滤波器类型",
          "type": "select",
          "def": "firlow",
          "options": [
            [
              "firlow",
              "FIR 低通(窗函数法)"
            ],
            [
              "firhigh",
              "FIR 高通"
            ],
            [
              "rclow",
              "一阶 RC 低通(IIR)"
            ],
            [
              "rchigh",
              "一阶高通(IIR)"
            ],
            [
              "resonator",
              "二阶谐振器"
            ]
          ]
        },
        {
          "k": "taps",
          "label": "FIR 抽头数",
          "type": "range",
          "min": 5,
          "max": 101,
          "step": 2,
          "def": 41
        },
        {
          "k": "fc",
          "label": "截止/谐振频率 fc (Hz)",
          "type": "range",
          "min": 1,
          "max": 30,
          "step": 0.5,
          "def": 8
        },
        {
          "k": "f",
          "label": "输入信号频率 f (Hz)",
          "type": "range",
          "min": 1,
          "max": 40,
          "step": 0.5,
          "def": 5
        },
        {
          "k": "win",
          "label": "FIR 窗函数",
          "type": "select",
          "options": [
            [
              "rect",
              "矩形窗"
            ],
            [
              "hann",
              "Hann 窗"
            ],
            [
              "hamming",
              "Hamming 窗"
            ],
            [
              "blackman",
              "Blackman 窗"
            ],
            [
              "bartlett",
              "Bartlett 窗"
            ]
          ],
          "def": "hamming"
        },
        {
          "k": "alpha",
          "label": "IIR 平滑系数 α",
          "type": "range",
          "min": 0.1,
          "max": 0.98,
          "step": 0.02,
          "def": 0.8
        },
        {
          "k": "r",
          "label": "谐振器极点半径 r",
          "type": "range",
          "min": 0.5,
          "max": 0.99,
          "step": 0.01,
          "def": 0.9
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "select",
          "options": [
            [
              "32",
              "32"
            ],
            [
              "64",
              "64"
            ],
            [
              "128",
              "128"
            ]
          ],
          "def": "64"
        },
        {
          "k": "n",
          "label": "信号点数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "512"
        }
      ]
    },
    {
      "key": "sampling",
      "num": "06",
      "name": "采样定理与信号重建",
      "desc": "奈奎斯特准则、频谱周期延拓、混叠频率、sinc 理想内插重建与量化信噪比",
      "level": "核心",
      "minutes": 25,
      "stepCount": 6,
      "track": "课后选做",
      "core": 6,
      "goal": "验证奈奎斯特准则，观察欠采样引起的混叠与频谱周期延拓，比较 sinc 理想内插与线性插值，并量化位数对信噪比的影响。",
      "stage": "",
      "ctl": [
        {
          "k": "f",
          "label": "信号频率 f (Hz)",
          "type": "range",
          "min": 1,
          "max": 40,
          "step": 0.5,
          "def": 5
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "range",
          "min": 4,
          "max": 60,
          "step": 1,
          "def": 24
        },
        {
          "k": "n",
          "label": "采样点数",
          "type": "range",
          "min": 16,
          "max": 96,
          "step": 8,
          "def": 48
        },
        {
          "k": "recon",
          "label": "重建方式",
          "type": "select",
          "def": "sinc",
          "options": [
            [
              "sinc",
              "理想 sinc 内插"
            ],
            [
              "linear",
              "线性插值"
            ]
          ]
        },
        {
          "k": "L",
          "label": "sinc 截断半宽",
          "type": "range",
          "min": 4,
          "max": 32,
          "step": 2,
          "def": 12
        },
        {
          "k": "bits",
          "label": "量化位数 (bit)",
          "type": "range",
          "min": 1,
          "max": 10,
          "step": 1,
          "def": 4
        }
      ]
    },
    {
      "key": "modulation",
      "num": "07",
      "name": "幅度调制与频谱搬移",
      "desc": "AM 已调波的包络、载波与双边带频谱，理解频分复用的基本原理",
      "level": "综合",
      "minutes": 20,
      "stepCount": 5,
      "track": "课后选做",
      "core": 5,
      "goal": "理解 AM 已调波的时域包络与双边带频谱，掌握调制频率、载波频率、调制度的作用，认识过调制失真与频分复用的基本原理。",
      "stage": "",
      "ctl": [
        {
          "k": "fm",
          "label": "调制频率 fm (Hz)",
          "type": "range",
          "min": 1,
          "max": 30,
          "step": 0.5,
          "def": 4
        },
        {
          "k": "fc",
          "label": "载波频率 fc (Hz)",
          "type": "range",
          "min": 5,
          "max": 120,
          "step": 1,
          "def": 40
        },
        {
          "k": "mu",
          "label": "调制度 μ",
          "type": "range",
          "min": 0,
          "max": 1.5,
          "step": 0.05,
          "def": 0.8
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "select",
          "options": [
            [
              "128",
              "128"
            ],
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ]
          ],
          "def": "256"
        },
        {
          "k": "n",
          "label": "FFT 点数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "512"
        }
      ]
    },
    {
      "key": "transform",
      "num": "08",
      "name": "三大变换域（FT / LT / ZT）",
      "desc": "同一信号的傅里叶频谱、s 平面与 z 平面热力图，观察零极点、ROC 与虚轴/单位圆切面",
      "level": "进阶",
      "minutes": 25,
      "stepCount": 7,
      "track": "课后选做",
      "core": 7,
      "goal": "把同一个常见信号分别放到傅里叶、拉普拉斯、Z 三个变换域中观察，理解虚轴切面、单位圆切面、零极点与 ROC 之间的对应关系。",
      "stage": "",
      "ctl": [
        {
          "k": "sig",
          "label": "信号类型",
          "type": "select",
          "def": "exp",
          "options": [
            [
              "exp",
              "单边指数 e^{-at}u(t)"
            ],
            [
              "rect",
              "矩形脉冲 (0≤t≤τ)"
            ],
            [
              "dexp",
              "双边指数 e^{-a|t|}"
            ],
            [
              "dsin",
              "衰减正弦 e^{-at}sin(ω₀t)u(t)"
            ]
          ]
        },
        {
          "k": "view",
          "label": "变换域视图",
          "type": "select",
          "def": "ft",
          "options": [
            [
              "ft",
              "傅里叶 FT（时域 + 频谱）"
            ],
            [
              "lt",
              "拉普拉斯 LT（s 平面）"
            ],
            [
              "zt",
              "Z 变换 ZT（z 平面）"
            ]
          ]
        },
        {
          "k": "a",
          "label": "衰减系数 a",
          "type": "range",
          "min": 0.5,
          "max": 6,
          "step": 0.1,
          "def": 2
        },
        {
          "k": "tau",
          "label": "脉冲宽度 τ (s)",
          "type": "range",
          "min": 0.1,
          "max": 2,
          "step": 0.1,
          "def": 0.6
        },
        {
          "k": "f0",
          "label": "正弦频率 f₀ (Hz)",
          "type": "range",
          "min": 0.3,
          "max": 4,
          "step": 0.1,
          "def": 1.5
        },
        {
          "k": "fs",
          "label": "采样率 fs (Hz)",
          "type": "select",
          "options": [
            [
              "8",
              "8"
            ],
            [
              "20",
              "20"
            ],
            [
              "32",
              "32"
            ],
            [
              "64",
              "64"
            ]
          ],
          "def": "20"
        },
        {
          "k": "n",
          "label": "时域采样点数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "256"
        }
      ]
    },
    {
      "key": "state",
      "num": "09",
      "name": "状态空间与状态轨迹",
      "desc": "相平面状态轨迹、响应分解、模态与极点、状态反馈配置，看见矩阵 A 背后的运动",
      "level": "进阶",
      "minutes": 30,
      "stepCount": 8,
      "track": "课后选做",
      "core": 8,
      "goal": "把「矩阵 A、B、C」变成看得见的相平面运动、响应分解与极点搬移，理解内部状态这一层比输入输出描述多出来的信息。",
      "stage": "",
      "ctl": [
        {
          "k": "view",
          "label": "状态空间视图",
          "type": "select",
          "def": "traj",
          "options": [
            [
              "traj",
              "相平面状态轨迹"
            ],
            [
              "decomp",
              "零输入 + 零状态分解"
            ],
            [
              "modal",
              "模态与 s 平面极点"
            ],
            [
              "feedback",
              "状态反馈与能控能观"
            ]
          ]
        },
        {
          "k": "a1",
          "label": "一次项 a₁ (=2ζωₙ)",
          "type": "range",
          "min": -6,
          "max": 20,
          "step": 0.5,
          "def": 7
        },
        {
          "k": "a0",
          "label": "常数项 a₀ (=ωₙ²)",
          "type": "range",
          "min": 0.5,
          "max": 60,
          "step": 0.5,
          "def": 12
        },
        {
          "k": "b1",
          "label": "输出系数 b₁",
          "type": "range",
          "min": 0,
          "max": 20,
          "step": 0.5,
          "def": 4
        },
        {
          "k": "b0",
          "label": "输出系数 b₀",
          "type": "range",
          "min": -20,
          "max": 40,
          "step": 0.5,
          "def": 10
        },
        {
          "k": "x10",
          "label": "初态 x₁(0)",
          "type": "range",
          "min": -5,
          "max": 5,
          "step": 0.1,
          "def": 1
        },
        {
          "k": "x20",
          "label": "初态 x₂(0)",
          "type": "range",
          "min": -8,
          "max": 8,
          "step": 0.1,
          "def": 0
        },
        {
          "k": "mode",
          "label": "参考输入 r(t)",
          "type": "select",
          "def": "step",
          "options": [
            [
              "step",
              "阶跃"
            ],
            [
              "sine",
              "正弦"
            ],
            [
              "impulse",
              "窄脉冲"
            ],
            [
              "zero",
              "无输入"
            ]
          ]
        },
        {
          "k": "k0",
          "label": "反馈增益 k₀",
          "type": "range",
          "min": -30,
          "max": 60,
          "step": 0.5,
          "def": 0
        },
        {
          "k": "k1",
          "label": "反馈增益 k₁",
          "type": "range",
          "min": -10,
          "max": 30,
          "step": 0.5,
          "def": 0
        },
        {
          "k": "n",
          "label": "RK4 积分步数",
          "type": "select",
          "options": [
            [
              "256",
              "256"
            ],
            [
              "512",
              "512"
            ],
            [
              "1024",
              "1024"
            ],
            [
              "2048",
              "2048"
            ]
          ],
          "def": "512"
        }
      ]
    }
  ];

  g.STAGES = [
    {
      "name": "阶段一 · 时域基础",
      "note": "信号的描述与 LTI 系统的时域分析",
      "keys": [
        "signal",
        "convolution"
      ]
    },
    {
      "name": "阶段二 · 频域分析",
      "note": "傅里叶级数、FFT、泄漏与吉布斯现象",
      "keys": [
        "fourier",
        "gibbs"
      ]
    },
    {
      "name": "阶段三 · 系统设计",
      "note": "滤波器、采样重建与幅度调制",
      "keys": [
        "filter",
        "sampling",
        "modulation"
      ]
    },
    {
      "name": "阶段四 · 变换与状态",
      "note": "三大变换域与状态空间收束成体系",
      "keys": [
        "transform",
        "state"
      ]
    }
  ];
})(window);
