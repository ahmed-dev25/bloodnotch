#!/usr/bin/env python3
"""Generates the Bloodnotch app icon: assets/bloodnotch.ico and assets/bloodnotch-256.png.

Run from the repository root:  python scripts/make_icon.py
Requires Pillow (PIL). Renders a supersampled oxblood lacquer tile with a glossy blood drop.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT_ICO = ROOT / "assets" / "bloodnotch.ico"
OUT_PNG = ROOT / "assets" / "bloodnotch-256.png"

S = 1024  # supersampled canvas
CX = S // 2
CY = S // 2


def lerp(a, b, t):
    return int(round(a + (b - a) * t))


def make():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    px = img.load()

    # Rounded-square mask.
    radius = int(S * 0.22)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=radius, fill=255)

    # Oxblood lacquer gradient (top #3b0911 -> bottom #0c0103), with a soft top-left sheen.
    top = (62, 10, 20)
    bot = (10, 1, 4)
    for y in range(S):
        t = y / (S - 1)
        # ease-in so the top highlight is richer
        te = t * t * (3 - 2 * t)
        r = lerp(top[0], bot[0], te)
        g = lerp(top[1], bot[1], te)
        b = lerp(top[2], bot[2], te)
        for x in range(S):
            # radial sheen near top-left
            dx = (x - S * 0.30) / (S * 0.75)
            dy = (y - S * 0.14) / (S * 0.55)
            sheen = max(0.0, 1.0 - (dx * dx + dy * dy)) ** 2 * 0.16
            rr = min(255, int(r + 255 * sheen * 0.8))
            gg = min(255, int(g + 140 * sheen * 0.5))
            bb = min(255, int(b + 150 * sheen * 0.5))
            px[x, y] = (rr, gg, bb, 255)

    # Vignette at the bottom for depth.
    vig = Image.new("L", (S, S), 0)
    vd = ImageDraw.Draw(vig)
    for i in range(48):
        alpha = int(90 * (i / 47) ** 1.6)
        vd.rectangle([0, S - int(S * 0.34) + i * 4, S, S], fill=alpha)
    black = Image.new("RGBA", (S, S), (0, 0, 0, 255))
    img = Image.composite(black, img, Image.composite(vig, Image.new("L", (S, S), 0), mask))

    # Inner rim light.
    rim = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rim)
    rd.rounded_rectangle([10, 10, S - 11, S - 11], radius=radius - 8, outline=(255, 96, 112, 118), width=10)
    rim = rim.filter(ImageFilter.GaussianBlur(1.2))
    img = Image.alpha_composite(img, Image.composite(rim, Image.new("RGBA", (S, S), (0, 0, 0, 0)), mask))

    # ---- Blood drop -------------------------------------------------------------------------
    drop = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dd = ImageDraw.Draw(drop)
    # Geometry relative to the 1024 canvas.
    tip = (CX, int(S * 0.155))
    left = (CX - int(S * 0.235), int(S * 0.53))
    right = (CX + int(S * 0.235), int(S * 0.53))
    dd.polygon([tip, left, right], fill=(233, 28, 50, 255))
    # Round belly made from two overlapping circles plus a centre ellipse.
    belly_r = int(S * 0.265)
    belly_cy = int(S * 0.615)
    dd.ellipse([CX - belly_r, belly_cy - belly_r, CX + belly_r, belly_cy + belly_r], fill=(233, 28, 50, 255))
    dd.ellipse([CX - int(S * 0.21), int(S * 0.30), CX + int(S * 0.21), int(S * 0.80)], fill=(233, 28, 50, 255))

    # Clip the drop to a smooth silhouette: draw at 4x via ellipse mask not needed; soften edge.
    drop_soft = drop.filter(ImageFilter.GaussianBlur(1.0))

    # Darker bottom half overlay for volume.
    shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.ellipse([CX - belly_r, belly_cy - belly_r + int(S * 0.10), CX + belly_r, belly_cy + belly_r + int(S * 0.08)], fill=(120, 6, 20, 130))
    shade = shade.filter(ImageFilter.GaussianBlur(int(S * 0.035)))
    drop_comp = Image.alpha_composite(drop_soft, Image.composite(shade, Image.new("RGBA", (S, S), (0, 0, 0, 0)), drop_soft.split()[3]))

    # Soft glow behind drop.
    glow = Image.new("RGBA", (S, S), (255, 40, 60, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([CX - int(S * 0.33), int(S * 0.38), CX + int(S * 0.33), int(S * 0.86)], fill=(255, 42, 62, 110))
    glow = glow.filter(ImageFilter.GaussianBlur(int(S * 0.07)))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, drop_comp)

    # Gloss highlight: curved specular on the upper-left of the belly + tiny dot.
    gloss = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd2 = ImageDraw.Draw(gloss)
    hx = CX - int(S * 0.105)
    hy = int(S * 0.565)
    gd2.ellipse([hx - int(S * 0.058), hy - int(S * 0.105), hx + int(S * 0.058), hy + int(S * 0.105)], fill=(255, 224, 230, 205))
    hx2 = CX - int(S * 0.155)
    hy2 = int(S * 0.40)
    gd2.ellipse([hx2 - int(S * 0.026), hy2 - int(S * 0.055), hx2 + int(S * 0.026), hy2 + int(S * 0.055)], fill=(255, 214, 222, 150))
    gloss = gloss.filter(ImageFilter.GaussianBlur(int(S * 0.012)))
    img = Image.alpha_composite(img, gloss)

    # Crisp outer rim stroke on top.
    edge = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ed = ImageDraw.Draw(edge)
    ed.rounded_rectangle([5, 5, S - 6, S - 6], radius=radius - 4, outline=(255, 120, 134, 150), width=6)
    img = Image.alpha_composite(img, edge)

    # Apply rounded mask to the final icon.
    final_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(final_mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=radius, fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(img, (0, 0), final_mask)

    OUT_ICO.parent.mkdir(parents=True, exist_ok=True)
    out.resize((256, 256), Image.LANCZOS).save(OUT_PNG)
    out.save(OUT_ICO, format="ICO", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("wrote", OUT_ICO, OUT_PNG)


if __name__ == "__main__":
    make()
