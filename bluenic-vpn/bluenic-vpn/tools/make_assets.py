#!/usr/bin/env python3
"""Generates assets/logo.png, assets/icon.png and assets/icon_fg.png (needs Pillow)."""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
S = 2048  # supersampled canvas


def gradient(size, c1, c2):
    g = Image.new("RGB", (256, 256))
    px = g.load()
    for y in range(256):
        for x in range(256):
            t = (x + y) / 510.0
            px[x, y] = tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(3))
    return g.resize((size, size), Image.BICUBIC)


def letter(size, color=(255, 255, 255, 255), scale=0.62):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    f = ImageFont.truetype(FONT, int(size * scale))
    bb = d.textbbox((0, 0), "B", font=f)
    w, h = bb[2] - bb[0], bb[3] - bb[1]
    d.text(((size - w) / 2 - bb[0], (size - h) / 2 - bb[1]), "B", font=f, fill=color)
    return layer


def rounded_logo():
    base = gradient(S, (47, 107, 255), (34, 211, 238)).convert("RGBA")
    # soft shadow under the letter
    sh = letter(S, (6, 20, 80, 120)).filter(ImageFilter.GaussianBlur(28))
    sh = ImageChops.offset(sh, 0, 30)
    base = Image.alpha_composite(base, sh)
    base = Image.alpha_composite(base, letter(S))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=int(S * 0.225), fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(base, (0, 0), mask)
    return out


def main():
    OUT.mkdir(exist_ok=True)
    logo = rounded_logo()
    logo.resize((512, 512), Image.LANCZOS).save(OUT / "logo.png")
    logo.resize((1024, 1024), Image.LANCZOS).save(OUT / "icon.png")
    # adaptive foreground: letter only, kept inside the 66% safe zone
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fg = Image.alpha_composite(fg, letter(S, scale=0.46))
    fg.resize((1024, 1024), Image.LANCZOS).save(OUT / "icon_fg.png")
    print("assets written to", OUT)


if __name__ == "__main__":
    main()
