#!/usr/bin/env python3
"""Renders yx/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024x1024, opaque sRGB).

A cream tile with a green border and "yeen / yeen" in the foundation red,
set in Nunito Black like the Hello! / Bye! display type. Square and
full-bleed: iOS applies the rounded-corner mask itself.

    python3 tools/make_app_icon.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT / "yx/Fonts/Nunito-Variable.ttf"
OUT = ROOT / "yx/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

GREEN = (0x0F, 0x5B, 0x3F)
TILE = (0xFF, 0xFC, 0xF3)
RED = (0xC8, 0x32, 0x2B)

SIZE = 1024
SCALE = 2
BORDER = 56
INNER_RADIUS = 170
TEXT_WIDTH = 0.74
LINE_GAP = 0.02
WEIGHT = 900


def main() -> None:
    s = SIZE * SCALE
    img = Image.new("RGB", (s, s), GREEN)
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle(
        (BORDER * SCALE, BORDER * SCALE, s - BORDER * SCALE, s - BORDER * SCALE),
        radius=INNER_RADIUS * SCALE,
        fill=TILE,
    )

    font = ImageFont.truetype(str(FONT), 400 * SCALE)
    font.set_variation_by_axes([WEIGHT])
    word = "yeen"
    left, top, right, bottom = draw.textbbox((0, 0), word, font=font)
    scale = (s * TEXT_WIDTH) / (right - left)
    font = ImageFont.truetype(str(FONT), round(400 * SCALE * scale))
    font.set_variation_by_axes([WEIGHT])

    left, top, right, bottom = draw.textbbox((0, 0), word, font=font)
    word_w, word_h = right - left, bottom - top
    gap = round(s * LINE_GAP)
    block_h = word_h * 2 + gap
    x = (s - word_w) / 2 - left
    y0 = (s - block_h) / 2 - top
    draw.text((x, y0), word, font=font, fill=RED)
    draw.text((x, y0 + word_h + gap), word, font=font, fill=RED)

    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, "PNG")
    print(f"wrote {OUT.relative_to(ROOT)} {img.size} {img.mode}")


if __name__ == "__main__":
    main()
