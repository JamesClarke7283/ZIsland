# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Turns the pictures made by tools/make_icons.gd into stickers with a white rim and an ink line.
    python stickers.py <folder with raw pictures> <assets/ui/icons>
Burger, handyman and the rest that have no model are drawn as SVG below."""
import sys, os, subprocess
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd

RAW, OUT = sys.argv[1], sys.argv[2]
WHITE, INK = (255, 250, 240), (36, 18, 63)


def sticker(im, size, rim, line):
    """im: RGBA picture. Returns it cropped, scaled so its long side fits, with rim and outline."""
    a = np.asarray(im.convert("RGBA")).astype(np.float32) / 255
    ys, xs = np.where(a[..., 3] > .03)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    pad = rim + line + 2
    S = 2                                            # work large, shrink at the end
    inner = size - 2 * pad
    k = inner * S / max(a.shape[:2])
    pre = a.copy(); pre[..., :3] *= pre[..., 3:]
    big = np.stack([np.asarray(Image.fromarray((pre[..., c] * 255).clip(0, 255).astype(np.uint8)).resize((max(1, round(a.shape[1] * k)), max(1, round(a.shape[0] * k))), Image.LANCZOS)) for c in range(4)], -1).astype(np.float32) / 255
    p = pad * S
    big = np.pad(big, ((p, p), (p, p), (0, 0)))
    al = big[..., 3]
    d = nd.distance_transform_edt(al <= .35)
    white = np.clip(rim * S - d + .5, 0, 1)
    ink = np.clip((rim + line) * S - d + .5, 0, 1)
    out = np.zeros_like(big)
    out[..., :3] = np.array(INK) / 255 * ink[..., None]; out[..., 3] = ink
    w = white[..., None]
    out[..., :3] = out[..., :3] * (1 - w) + np.array(WHITE) / 255 * w; out[..., 3:] = np.maximum(out[..., 3:], w)
    out[..., :3] = out[..., :3] * (1 - al[..., None]) + big[..., :3]
    out[..., 3] = np.maximum(out[..., 3], al)
    h, wd = out.shape[:2]
    res = np.stack([np.asarray(Image.fromarray((out[..., c] * 255).clip(0, 255).astype(np.uint8)).resize((round(wd / S), round(h / S)), Image.LANCZOS)) for c in range(4)], -1).astype(np.float32)
    al = np.maximum(res[..., 3:], 1e-3) / 255
    res[..., :3] = np.clip(res[..., :3] / al, 0, 255)
    return Image.fromarray(res.astype(np.uint8), "RGBA")


SVG = {}
SVG["burger"] = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200"><g stroke="#3a1c14" stroke-width="5" stroke-linejoin="round">
<path d="M24 146h152c0 24-16 34-40 34H64c-24 0-40-10-40-34z" fill="#e39a3f"/>
<path d="M20 128c0-10 8-14 18-14h124c10 0 18 4 18 14s-8 18-18 18H38c-10 0-18-8-18-18z" fill="#7a3d22"/>
<path d="M18 112c10-10 22-6 30 2s16 8 24 0 18-8 26 0 16 8 26 0 18-8 26 0 22 6 32-4l4 14c-10 10-22 12-32 4s-18-8-26 0-18 8-26 0-18-8-26 0-18 8-26 0-20-4-28 0z" fill="#74c93f"/>
<path d="M40 98h120l-26 24-14-14-24 24-22-20-14 8z" fill="#ffd23f"/>
<path d="M22 96c0-44 32-70 78-70s78 26 78 70c0 6-4 10-10 10H32c-6 0-10-4-10-10z" fill="#f0ab4c"/></g>
<path d="M40 80c4-22 22-38 48-42" stroke="#ffd694" stroke-width="9" stroke-linecap="round" fill="none"/>
<g fill="#fff3d0"><ellipse cx="92" cy="58" rx="7" ry="4.5" transform="rotate(-20 92 58)"/><ellipse cx="124" cy="52" rx="7" ry="4.5" transform="rotate(20 124 52)"/><ellipse cx="146" cy="76" rx="7" ry="4.5" transform="rotate(50 146 76)"/><ellipse cx="66" cy="80" rx="7" ry="4.5" transform="rotate(-40 66 80)"/><ellipse cx="112" cy="82" rx="7" ry="4.5"/></g>
<g stroke="#8c2f55" stroke-width="4" fill="#ff9cc2"><path d="M66 34c-6-14 6-26 18-22 4-10 20-12 26-2 10-8 26 0 22 14 8 6 6 18-4 20-10 4-18-2-20-6-6 6-18 6-22-2-8 6-18 4-20-2z"/></g>
<path d="M84 20c2 6 8 8 12 6m14-12c-2 6 2 12 8 12m-22 6c4-4 10-2 12 2" stroke="#d95c93" stroke-width="4" fill="none" stroke-linecap="round"/></svg>'''
SVG["andy"] = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200"><g stroke="#33203a" stroke-width="5" stroke-linejoin="round" stroke-linecap="round">
<path d="M30 200c0-34 28-48 70-48s70 14 70 48z" fill="#3f7fd6"/><path d="M76 150h48v18c-10 12-38 12-48 0z" fill="#e9a777"/>
<path d="M70 156l-8 44M130 156l8 44" stroke="#f2c94c" stroke-width="12"/>
<path d="M50 88c0-34 20-50 50-50s50 16 50 50c0 44-22 72-50 72s-50-28-50-72z" fill="#f4bb8c"/>
<circle cx="47" cy="98" r="11" fill="#f4bb8c"/><circle cx="153" cy="98" r="11" fill="#f4bb8c"/>
<path d="M62 118c12-14 26-10 38-2 12-8 26-12 38 2 6 18-14 26-38 16-24 10-44 2-38-16z" fill="#7a4a26"/>
<path d="M84 138c8 8 24 8 32 0z" fill="#fff"/>
<ellipse cx="100" cy="108" rx="13" ry="11" fill="#ee9a78"/></g>
<g fill="#fff" stroke="#33203a" stroke-width="4"><ellipse cx="78" cy="88" rx="13" ry="15"/><ellipse cx="122" cy="88" rx="13" ry="15"/></g><g fill="#33203a"><circle cx="82" cy="90" r="6"/><circle cx="118" cy="90" r="6"/></g>
<path d="M62 68l26 4M138 68l-26 4" stroke="#7a4a26" stroke-width="9" stroke-linecap="round"/>
<g stroke="#33203a" stroke-width="5" stroke-linejoin="round"><path d="M40 62c0-36 26-54 60-54s60 18 60 54z" fill="#ffc83d"/><path d="M84 10h32v44H84z" fill="#ffdc7a"/><path d="M26 60h148c4 0 6 3 6 7s-3 7-8 7H28c-5 0-8-3-8-7s2-7 6-7z" fill="#ffc83d"/></g>
<path d="M56 48c2-14 10-22 20-26" stroke="#fff0b8" stroke-width="7" fill="none" stroke-linecap="round"/>
<g transform="translate(150 118) rotate(24)" stroke="#33203a" stroke-width="5" stroke-linejoin="round"><rect x="-6" y="-8" width="14" height="78" rx="5" fill="#c9803f"/><path d="M-26-30h40c12 0 18 6 20 16H8v10H-26c-4 0-6-3-6-7v-12c0-4 2-7 6-7z" fill="#aab4cc"/></g></svg>'''

def make(f):
    n = f[:-4]
    wide = n.startswith("w_") and n != "w_grenade"
    sticker(Image.open(os.path.join(RAW, f)), 384 if wide else 224, 7 if wide else 6, 4 if wide else 3).save(os.path.join(OUT, f))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for n, s in SVG.items():
        f = os.path.join(RAW, n + ".svg")
        open(f, "w").write(s)
        subprocess.run(["rsvg-convert", "-w", "640", f, "-o", os.path.join(RAW, n + ".png")], check=True)
    todo = [f for f in sorted(os.listdir(RAW)) if f.endswith(".png") and f[:-4] not in ("w_bat", "crate", "chest")]
    with Pool(4) as p:
        p.map(make, todo)
    made = [os.path.join(OUT, x) for x in os.listdir(OUT) if x.endswith(".png")]
    print(len(made), "icons,", sum(map(os.path.getsize, made)) // 1024, "KB")
