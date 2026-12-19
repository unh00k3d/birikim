"""Draws the Birikim app icon and splash mark into android/app/src/main/res.

The icon is the S1 brand mark: a Newsreader "B" in the light surface colour
on the gold accent (docs/design/tokens.json). Run from the repo root:

    python3 tool/app_icon/generate.py

Needs Pillow. Writes:
- mipmap-*/ic_launcher.png         legacy round icon (API < 26)
- mipmap-*/ic_launcher_foreground.png  adaptive icon foreground (108 dp)
- drawable-*/splash_mark.png       the mark on the pre-Android 12 splash
- /tmp/birikim-preview/703/icon-preview.png  a preview sheet
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

RES = "android/app/src/main/res"
FONT = "assets/fonts/Newsreader-Regular.ttf"
GOLD = (0xB0, 0x83, 0x2F, 255)  # color.light.gold
SURFACE = (0xFF, 0xFD, 0xF8, 255)  # color.light.surface
PAPER = (0xF6, 0xF3, 0xEC, 255)  # color.light.bg
DARK_BG = (0x15, 0x14, 0x0F, 255)  # color.dark.bg

DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}

# The S1 mark draws a 24 sp "B" in a 44 dp circle.
B_TO_CIRCLE = 24 / 44
# A little larger than on S1, so the letter reads at launcher size.
B_BOOST = 1.3
SS = 4  # supersampling for smooth edges


def _b(draw, box, size, color):
    """Draws "B" optically centred in [box] (x0, y0, x1, y1)."""
    font = ImageFont.truetype(FONT, size)
    l, t, r, b = draw.textbbox((0, 0), "B", font=font)
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    draw.text((cx - (l + r) / 2, cy - (t + b) / 2), "B", font=font, fill=color)


def mark(px, circle_frac=1.0, b_scale=1.0, background=None):
    """A [px] square: a gold circle [circle_frac] of its width with the B."""
    n = px * SS
    img = Image.new("RGBA", (n, n), background or (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    dia = n * circle_frac
    o = (n - dia) / 2
    d.ellipse((o, o, o + dia, o + dia), fill=GOLD)
    _b(d, (o, o, o + dia, o + dia), round(dia * B_TO_CIRCLE * B_BOOST * b_scale), SURFACE)
    return img.resize((px, px), Image.LANCZOS)


def foreground(px):
    """Adaptive foreground: the B alone on 108 dp, sized for the 72 dp mask."""
    n = px * SS
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    visible = n * 72 / 108
    o = (n - visible) / 2
    _b(d, (o, o, o + visible, o + visible), round(visible * B_TO_CIRCLE * B_BOOST), SURFACE)
    return img.resize((px, px), Image.LANCZOS)


def main():
    if not os.path.isfile(FONT):
        sys.exit("Run from the repo root.")
    for name, k in DENSITIES.items():
        mip = f"{RES}/mipmap-{name}"
        os.makedirs(mip, exist_ok=True)
        mark(round(48 * k), circle_frac=44 / 48).save(f"{mip}/ic_launcher.png")
        foreground(round(108 * k)).save(f"{mip}/ic_launcher_foreground.png")
        dr = f"{RES}/drawable-{name}"
        os.makedirs(dr, exist_ok=True)
        mark(round(96 * k)).save(f"{dr}/splash_mark.png")

    # Preview: adaptive icon (circle mask) and legacy icon at 4x, and the
    # splash on paper and on the dark background.
    out = "/tmp/birikim-preview/703"
    os.makedirs(out, exist_ok=True)
    fg = foreground(432)
    adaptive = Image.new("RGBA", (432, 432), GOLD)
    adaptive.alpha_composite(fg)
    mask = Image.new("L", (432, 432), 0)
    ImageDraw.Draw(mask).ellipse((36, 36, 396, 396), fill=255)
    adaptive = adaptive.crop((36, 36, 396, 396))
    adaptive.putalpha(mask.crop((36, 36, 396, 396)))
    sheet = Image.new("RGBA", (660, 760), PAPER)
    sheet.alpha_composite(adaptive, (20, 20))
    sheet.alpha_composite(mark(192, circle_frac=44 / 48), (400, 20))
    for i, bg in enumerate([PAPER, DARK_BG]):
        panel = Image.new("RGBA", (300, 340), bg)
        panel.alpha_composite(mark(96 * 3 // 2), (78, 98))
        sheet.alpha_composite(panel, (20 + i * 320, 400))
    sheet.save(f"{out}/icon-preview.png")


if __name__ == "__main__":
    main()
