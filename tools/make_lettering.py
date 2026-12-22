#!/usr/bin/env python3
"""Makes the game's lettering: the heading font and the title logo.

  python3 tools/make_lettering.py font <AlegreyaSC-Black.ttf>   -> art/fonts/display.ttf   (needs fonttools)
  python3 tools/make_lettering.py logo <NewRocker-Regular.ttf>  -> art/logo.png            (needs Pillow, numpy, scipy)

Both sources are open fonts (SIL OFL 1.1) from github.com/google/fonts: ofl/alegreyasc and ofl/newrocker.
"""
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

# Headings sit next to body text in Godot's built-in font (Open Sans): same capital height, same line height.
CAPS = 0.714
LINE = (1.069, 0.293)
RANGES = [(0x20, 0x7E), (0xA0, 0x17F), (0x1A0, 0x1B0), (0x218, 0x21B), (0x2BB, 0x2BD), (0x300, 0x323), (0x400, 0x45F), (0x490, 0x491),
          (0x1E00, 0x1EF9), (0x2010, 0x2026), (0x2039, 0x203A), (0x20AC, 0x20AC), (0x2212, 0x2212)]


def font(src):
    from fontTools import subset
    from fontTools.ttLib import TTFont
    f = TTFont(src)
    # full-height digits instead of the old-style ones that dip below the line
    gsub = f["GSUB"].table
    swap = {}
    for rec in gsub.FeatureList.FeatureRecord:
        if rec.FeatureTag == "lnum":
            for li in rec.Feature.LookupListIndex:
                for st in gsub.LookupList.Lookup[li].SubTable:
                    st = getattr(st, "ExtSubTable", st)
                    swap.update(getattr(st, "mapping", {}))
    for t in f["cmap"].tables:
        for code in range(ord("0"), ord("9") + 1):
            g = t.cmap.get(code)
            if g in swap:
                t.cmap[code] = swap[g]
    opts = subset.Options()
    opts.layout_features = ["ccmp", "locl", "liga", "kern", "mark", "mkmk", "case"]
    opts.hinting = False
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=[c for a, b in RANGES for c in range(a, b + 1)])
    sub.subset(f)
    for g in ("space", "uni00A0", "nbspace", "nonbreakingspace"):   # a heavy face with an outline needs wider word gaps
        if g in f["hmtx"].metrics:
            f["hmtx"].metrics[g] = (round(f["hmtx"].metrics[g][0] * 1.55), 0)
    upm = round(f["OS/2"].sCapHeight / CAPS)
    f["head"].unitsPerEm = upm
    up, down = round(LINE[0] * upm), round(LINE[1] * upm)
    f["hhea"].ascent, f["hhea"].descent, f["hhea"].lineGap = up, -down, 0
    os2 = f["OS/2"]
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = up, -down, 0
    os2.usWinAscent, os2.usWinDescent = up, down
    for rec in f["name"].names:
        if rec.nameID in (1, 4, 16):
            rec.string = "Emberpit Display"
        elif rec.nameID == 6:
            rec.string = "EmberpitDisplay"
    out = os.path.join(ROOT, "art", "fonts", "display.ttf")
    f.save(out)
    print("%s  %d KB, %d characters, em %d" % (os.path.relpath(out, ROOT), os.path.getsize(out) // 1024, len(f.getBestCmap()), upm))


def logo(src):
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
    from scipy import ndimage as ni
    S = 2                      # drawn at twice the size, scaled down at the end
    W, H = 1280 * S, 400 * S
    base = 268 * S
    rng = np.random.default_rng(7)
    big, mid = ImageFont.truetype(src, 270 * S), ImageFont.truetype(src, 208 * S)
    parts = [("E", big, 14), ("M", mid, 0), ("B", mid, 0), ("E", mid, 0), ("R", mid, 0), ("P", mid, 0), ("I", mid, 0), ("T", big, 14)]
    gap = 3 * S
    width = sum(f.getlength(c) + gap for c, f, _ in parts) - gap
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    x = (W - width) / 2
    for c, f, dy in parts:
        d.text((x, base + dy * S), c, font=f, fill=255, anchor="ls")
        x += f.getlength(c) + gap
    m = np.asarray(im, np.float32) / 255.0
    solid = m > 0.5
    dist = ni.distance_transform_edt(solid)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    def noise(cell, seed):
        r = np.random.default_rng(seed)
        g = r.random((H // cell + 3, W // cell + 3)).astype(np.float32)
        return ni.zoom(g, cell, order=3)[:H, :W]
    grain = 0.55 * noise(64, 1) + 0.3 * noise(24, 2) + 0.15 * noise(8, 3)

    # chiselled metal: a bevel that runs to the spine of every stroke, lit from the upper left
    bevel = 15.0 * S
    hgt = np.sqrt(np.clip(dist / bevel, 0, 1)) * bevel
    hgt = ni.gaussian_filter(hgt + (grain - 0.5) * 5.0 * S * solid, 0.9 * S)
    gy, gx = np.gradient(hgt)
    nz = 1.0 / np.sqrt(gx ** 2 + gy ** 2 + 1.0)
    nx, ny = -gx * nz, -gy * nz
    light = np.array([-0.45, -0.68, 0.58])
    diff = np.clip(nx * light[0] + ny * light[1] + nz * light[2], 0, 1)
    spec = np.clip(nx * -0.30 + ny * -0.52 + nz * 0.80, 0, 1) ** 26
    top, bot = base - 205 * S, base + 26 * S
    v = np.clip((yy - top) / (bot - top), 0, 1)
    stops = [(0.0, (255, 238, 172)), (0.30, (255, 196, 82)), (0.58, (240, 128, 34)), (0.82, (176, 48, 14)), (1.0, (92, 16, 8))]
    face = np.stack([np.interp(v, [s[0] for s in stops], [s[1][c] for s in stops]) for c in range(3)], -1).astype(np.float32)
    shade = (0.34 + 0.98 * diff) * (0.86 + 0.28 * grain)
    face = face * shade[..., None] + spec[..., None] * np.array([255, 236, 190], np.float32) * 0.85

    # embers glowing through cracks in the lower half
    ridge = np.abs(noise(40, 11) - 0.5) + 0.35 * np.abs(noise(16, 12) - 0.5)
    crack = np.clip(1.0 - ridge / 0.045, 0, 1) * np.clip((v - 0.35) / 0.4, 0, 1) * np.clip(dist / (3 * S), 0, 1)
    heat = ni.gaussian_filter(crack, 3.0 * S)
    face = face * (1 - 0.35 * np.clip(crack, 0, 1))[..., None] + crack[..., None] * np.array([255, 214, 120]) + heat[..., None] * np.array([255, 92, 16]) * 0.9

    # dark iron rim with its own lit edge, then a drop shadow and a warm glow
    out = ni.distance_transform_edt(~solid)
    rim_w = 9.0 * S
    rim = np.clip(rim_w - out, 0, 1.0 * S) / S
    rh = np.where(solid, rim_w, np.clip(rim_w - out, 0, rim_w))
    rgy, rgx = np.gradient(ni.gaussian_filter(np.sqrt(rh / rim_w) * rim_w, 1.0 * S))
    rl = np.clip(0.42 + 0.55 * (rgx * 0.45 + rgy * 0.70), 0.05, 1.4)
    rimc = np.stack([64 * rl + 10, 40 * rl + 6, 30 * rl + 6], -1)
    hair = np.clip(2.2 * S - np.abs(out - rim_w + 2.6 * S), 0, 1) * 0.8          # thin gold line round the rim
    rimc = rimc * (1 - hair[..., None] * 0.75) + np.stack([226 * rl, 142 * rl, 58 * rl], -1) * hair[..., None] * 0.75

    rgb = np.zeros((H, W, 3), np.float32)
    a = np.zeros((H, W), np.float32)

    def over(col, al):
        nonlocal rgb, a
        na = al + a * (1 - al)
        rgb = np.where(na[..., None] > 1e-4, (col * al[..., None] + rgb * (a * (1 - al))[..., None]) / np.maximum(na, 1e-4)[..., None], rgb)
        a = na
    body = np.clip(rim, 0, 1)
    glow = ni.gaussian_filter(body, 26 * S) * np.clip(0.35 + 0.95 * v, 0, 1.2)
    over(np.broadcast_to(np.array([255, 96, 20], np.float32), rgb.shape), np.clip(glow * 0.95, 0, 0.75))
    drop = ni.shift(ni.gaussian_filter(body, 5 * S), (9 * S, 3 * S), order=1)
    over(np.zeros_like(rgb) + np.array([10, 4, 2]), np.clip(drop * 0.85, 0, 0.85))
    over(rimc, body)
    over(np.clip(face, 0, 255), m)

    # sparks drifting up from the letters
    sp = np.zeros((H, W), np.float32)
    hot = np.zeros((H, W), np.float32)
    xs = np.nonzero(solid.any(0))[0]
    for _ in range(70):
        sx = rng.uniform(xs[0] - 20 * S, xs[-1] + 20 * S)
        sy = base - rng.uniform(-60, 250) * S
        r = rng.uniform(0.8, 2.6) * S * (0.6 + 0.4 * rng.random())
        y0, y1, x0, x1 = int(max(0, sy - 6 * r)), int(min(H, sy + 6 * r)), int(max(0, sx - 6 * r)), int(min(W, sx + 6 * r))
        if y1 <= y0 or x1 <= x0:
            continue
        rr = np.hypot(xx[y0:y1, x0:x1] - sx, (yy[y0:y1, x0:x1] - sy) * rng.uniform(0.55, 1.0))
        sp[y0:y1, x0:x1] = np.maximum(sp[y0:y1, x0:x1], np.exp(-(rr / (1.9 * r)) ** 2) * 0.8)
        hot[y0:y1, x0:x1] = np.maximum(hot[y0:y1, x0:x1], np.clip(r - rr, 0, 1))
    over(np.broadcast_to(np.array([255, 120, 30], np.float32), rgb.shape), sp * 0.75)
    over(np.broadcast_to(np.array([255, 226, 150], np.float32), rgb.shape), hot)

    img = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8), "RGBA").resize((W // S, H // S), Image.LANCZOS)
    box = Image.fromarray((np.asarray(img)[..., 3] > 6).astype(np.uint8) * 255).getbbox()
    img = img.crop(box)
    out = os.path.join(ROOT, "art", "logo.png")
    img.save(out)
    print("%s  %dx%d, %d KB" % (os.path.relpath(out, ROOT), img.width, img.height, os.path.getsize(out) // 1024))


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] in ("font", "logo"):
        globals()[sys.argv[1]](sys.argv[2])
    else:
        print(__doc__)
