#!/usr/bin/env python3
"""生成 SigSysLab 仓库社交预览图 docs/social_preview.png（1280x640）。

用法：python scripts/make_social_preview.py [截图路径] [输出路径]
默认截图：output/wechat_article/assets/01_overview.jpg
依赖：Pillow + Windows 自带微软雅黑字体。
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1280, 640
ROOT = Path(__file__).resolve().parent.parent
SHOT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "output/wechat_article/assets/01_overview.jpg"
OUT = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "docs/social_preview.png"

BG_TOP, BG_BOT = (10, 23, 51), (18, 43, 96)
ACCENT = (96, 165, 250)
TEXT_MAIN = (255, 255, 255)
TEXT_SUB = (203, 213, 225)


def cn(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    name = "msyhbd.ttc" if bold else "msyh.ttc"
    return ImageFont.truetype(f"C:/Windows/Fonts/{name}", size)


def fit_font(draw: ImageDraw.ImageDraw, text: str, size: int, max_w: int, bold: bool = True):
    """字号过大时逐级缩小，保证单行不溢出。"""
    while size > 12:
        f = cn(size, bold)
        if draw.textlength(text, font=f) <= max_w:
            return f
        size -= 2
    return cn(12, bold)


def built_gradient(w: int, h: int) -> Image.Image:
    img = Image.new("RGB", (w, h), BG_TOP)
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(round(BG_TOP[i] + (BG_BOT[i] - BG_TOP[i]) * t) for i in range(3))
        for x in range(w):
            px[x, y] = c
    return img


def main() -> None:
    base = built_gradient(W, H).convert("RGBA")

    # 柔光：右上角一团蓝色光晕，避免纯色背景发闷
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((700, -180, 1500, 520), fill=(37, 99, 235, 110))
    gd.ellipse((-200, 380, 420, 900), fill=(124, 58, 237, 70))
    base = Image.alpha_composite(base, glow.filter(ImageFilter.GaussianBlur(150)))

    # 点阵纹理
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for yy in range(0, H, 28):
        for xx in range(0, W, 28):
            ld.ellipse((xx, yy, xx + 2, yy + 2), fill=(255, 255, 255, 16))
    base = Image.alpha_composite(base, layer)

    draw = ImageDraw.Draw(base)
    left, max_w = 72, 590

    # 徽标胶囊
    pill_text = "CANGJIE 1.0.6  ·  离线绿色版  ·  开源"
    pf = cn(19, True)
    tw = draw.textlength(pill_text, font=pf)
    px, py, ph = left, 86, 44
    draw.rounded_rectangle((px, py, px + tw + 40, py + ph), radius=22, outline=(59, 130, 246), width=2, fill=(23, 55, 130, 90))
    draw.text((px + 20, py + (ph - 21) // 2), pill_text, font=pf, fill=(147, 197, 253))

    # 主标题
    title_f = fit_font(draw, "SigSysLab", 100, max_w)
    draw.text((left - 4, 142), "SigSysLab", font=title_f, fill=TEXT_MAIN)

    # 中文副标题
    sub = "信号与系统虚拟仿真实验系统"
    sub_f = fit_font(draw, sub, 42, max_w)
    draw.text((left, 286), sub, font=sub_f, fill=TEXT_MAIN)

    # 强调短线
    draw.rounded_rectangle((left, 362, left + 112, 368), radius=3, fill=(96, 165, 250))

    # 要点两行
    lines = [
        "仓颉数值内核  ·  9 个交互式实验  ·  54 步引导",
        "25 项数值自检  ·  63 张实拍截图  ·  4 文件绿色包",
    ]
    y = 392
    for ln in lines:
        lf = fit_font(draw, ln, 24, max_w, bold=False)
        draw.text((left, y), ln, font=lf, fill=TEXT_SUB)
        y += 46

    # 左下角地址
    draw.text((left, 560), "gitcode.com/bandun/SigSysLab", font=cn(24, True), fill=ACCENT)

    # 右侧截图卡片（圆角 + 阴影 + 细描边）
    shot = Image.open(SHOT).convert("RGB")
    card_w = 540
    card_h = round(shot.height * card_w / shot.width)
    card_x, card_y = W - card_w - 56, (H - card_h) // 2 - 6
    card = shot.resize((card_w, card_h), Image.LANCZOS).convert("RGBA")

    mask = Image.new("L", (card_w, card_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, card_w - 1, card_h - 1), radius=18, fill=255)
    card.putalpha(mask)

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (card_x + 6, card_y + 18, card_x + card_w + 6, card_y + card_h + 18), radius=22, fill=(0, 0, 0, 170)
    )
    base = Image.alpha_composite(base, shadow.filter(ImageFilter.GaussianBlur(26)))
    base.alpha_composite(card, (card_x, card_y))

    # 描边高光
    hi = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(hi).rounded_rectangle(
        (card_x - 1, card_y - 1, card_x + card_w, card_y + card_h), radius=19, outline=(148, 163, 184, 150), width=2
    )
    base = Image.alpha_composite(base, hi)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    base.convert("RGB").save(OUT, optimize=True)
    print(f"SAVED {OUT} {base.size} {OUT.stat().st_size} bytes")


if __name__ == "__main__":
    main()
