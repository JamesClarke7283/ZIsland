#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Draws the ZISLAND logo as an SVG from the title font, plus slime, a palm for the I and a peeking zombie.
   python make_logo.py ../../assets/fonts/LuckiestGuy-Regular.ttf logo.svg"""
import sys, math, random
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

f = TTFont(sys.argv[1]); gs = f.getGlyphSet(); cmap = f.getBestCmap(); upm = f['head'].unitsPerEm
INK, CREAM = "#1f1235", "#fff3d9"
W, H = 1720, 640
random.seed(4)

def glyph(ch, cx, base, size, rot, sx=1.0):
    """path data for one letter, centred on cx, standing on base, turned by rot degrees"""
    g = gs[cmap[ord(ch)]]; b = BoundsPen(gs); g.draw(b); x0, y0, x1, y1 = b.bounds
    s = size / (y1 - y0); a = math.radians(rot); c, d = math.cos(a), math.sin(a)
    mx, my = (x0 + x1) / 2, y0
    # flip y, scale, centre, rotate about the foot
    def m(px, py): return ((px - mx) * s * sx, -(py - my) * s)
    t = (s * sx * c, s * sx * d, s * d, -s * c, cx - mx * s * sx * c - my * s * d, base - mx * s * sx * d + my * s * c)
    p = SVGPathPen(gs, ntos=lambda v: ("%.1f" % v).rstrip("0").rstrip("."))
    g.draw(TransformPen(p, t))
    return p.getCommands(), (x1 - x0) * s * sx

letters = [("Z", 214, 452, 400, -7, 1.02), ("S", 640, 430, 292, 4, 1.0), ("L", 846, 424, 300, -4, 1.0),
           ("A", 1056, 426, 300, 5, 1.0), ("N", 1290, 430, 300, -4, 1.0), ("D", 1524, 444, 316, 6, 1.0)]
paths = [glyph(*l)[0] for l in letters]
allp = " ".join(paths)

def drip(x, y, w, l):
    r = w / 2
    return (f"M{x-r-w*.7:.1f} {y:.1f} Q{x-r:.1f} {y:.1f} {x-r:.1f} {y+w*.8:.1f} L{x-r*.86:.1f} {y+l-r:.1f} "
            f"A{r*1.12:.1f} {r*1.12:.1f} 0 1 0 {x+r*.86:.1f} {y+l-r:.1f} L{x+r:.1f} {y+w*.8:.1f} Q{x+r:.1f} {y:.1f} {x+r+w*.7:.1f} {y:.1f} Z")
drips = [(122, 432, 32, 88), (206, 430, 40, 146), (300, 414, 28, 78), (606, 404, 28, 84), (668, 404, 34, 122), (806, 396, 32, 112), (904, 388, 26, 70),
         (980, 404, 26, 80), (1134, 412, 32, 118), (1214, 400, 28, 82), (1362, 396, 32, 112), (1470, 416, 36, 136), (1560, 408, 28, 82)]
def owner(d): return min(range(len(letters)), key=lambda i: abs(letters[i][1] - d[0]))
drip_p = " ".join(drip(*d) for d in drips)

# the I: a palm tree on its own bit of beach
trunk = "M418 470 C424 380 428 330 410 236 L452 226 C478 322 474 392 474 470 Z"
rings = "".join(f'<path d="M{420+i*1.6:.0f} {438-i*40} q26 12 {50-i*1.5:.0f} -2" fill="none" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>' for i in range(5))
def frond(ang, l, droop, w, ox=434, oy=226):
    """one palm leaf: a drooping curve with a notched lower edge. Returns (outline, midrib)."""
    a = math.radians(ang); sgn = 1 if math.cos(a) >= 0 else -1
    tx, ty = ox + math.cos(a) * l, oy - math.sin(a) * l + droop
    cx, cy = ox + math.cos(a) * l * .5, oy - math.sin(a) * l * .62 - 52
    q = lambda t: ((1-t)**2*ox + 2*t*(1-t)*cx + t*t*tx, (1-t)**2*oy + 2*t*(1-t)*cy + t*t*ty)
    up, low = [], []
    n = 14
    for i in range(n + 1):
        t = i / n; x, y = q(t); x2, y2 = q(min(t + .01, 1)); x1, y1 = q(max(t - .01, 0))
        dx, dy = x2 - x1, y2 - y1; d = math.hypot(dx, dy) or 1; nx, ny = -dy / d, dx / d
        if ny > 0 or (abs(ny) < .2 and nx * sgn < 0): nx, ny = -nx, -ny     # up side
        k = w * (math.sin(math.pi * min(t * .93 + .05, 1)) ** .75)
        up.append((x + nx * k * .8, y + ny * k * .8))
        cut = .45 if i % 3 == 2 and 1 < i < n - 1 else 1.0
        low.append((x - nx * k * cut, y - ny * k * cut))
    pts = up + low[::-1]
    path = "M" + " L".join("%.1f %.1f" % p for p in pts) + " Z"
    mid = "M" + " L".join("%.1f %.1f" % q(i / 10) for i in range(10))
    return path, mid
fr = [(196, 134, 92, 27), (-16, 138, 92, 27), (164, 196, 74, 32), (14, 200, 74, 32), (134, 178, 8, 32), (44, 182, 8, 32), (92, 132, 0, 34)]
made = [frond(*x) for x in fr]
fronds = [m[0] for m in made]
leaf_all = " ".join(fronds)
veins = [f'<path d="{m[1]}" fill="none" stroke="#1d7c49" stroke-width="6" stroke-linecap="round"/>' for m in made]
sand = "M352 486 Q384 440 434 442 Q492 440 528 486 Q440 506 352 486 Z"
nuts = "".join(f'<circle cx="{x}" cy="{y}" r="17" fill="#8a5a34" stroke="{INK}" stroke-width="9"/><circle cx="{x-5}" cy="{y-6}" r="4" fill="#d9a873"/>' for x, y in [(414, 256), (450, 258), (432, 270)])

halo = f'stroke-linejoin="round" stroke-linecap="round"'
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
<linearGradient id="slime" x1="0" y1="70" x2="0" y2="540" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#f2ff9a"/><stop offset=".32" stop-color="#b6ee55"/><stop offset=".72" stop-color="#5fc443"/><stop offset="1" stop-color="#2f9a45"/></linearGradient>
<linearGradient id="leaf" x1="0" y1="40" x2="0" y2="330" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#7ee06a"/><stop offset="1" stop-color="#23994f"/></linearGradient>
<linearGradient id="bark" x1="410" y1="0" x2="476" y2="0" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#e2a765"/><stop offset="1" stop-color="#a5672f"/></linearGradient>
<linearGradient id="sea" x1="0" y1="500" x2="0" y2="620" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#5be0e6"/><stop offset="1" stop-color="#1687b5"/></linearGradient>
</defs>
<g {halo}>
<g fill="{CREAM}" stroke="{CREAM}" stroke-width="74"><path d="{allp}"/><path d="{drip_p}"/><path d="{trunk}"/><path d="{sand}"/><path d="{leaf_all}"/></g>
<g fill="{INK}" stroke="{INK}" stroke-width="46" ><path d="{allp}"/><path d="{drip_p}"/><path d="{trunk}"/><path d="{sand}"/><path d="{leaf_all}"/></g>
<g fill="{INK}" stroke="{INK}" stroke-width="40" transform="translate(0 14)"><path d="{allp}"/><path d="{trunk}"/></g>
</g>
<g fill="url(#slime)"><path d="{drip_p}"/></g>
{"".join(f'<path d="{paths[i]}" fill="{INK}" stroke="{INK}" stroke-width="26" stroke-linejoin="round"/><path d="{paths[i]}" fill="url(#slime)"/>' + "".join(f'<path d="{drip(*d)}" fill="url(#slime)"/>' for d in drips if owner(d) == i) for i in (5, 4, 3, 2, 1, 0))}
<g fill="none" stroke="#ffffff" stroke-opacity=".75" stroke-width="11" stroke-linecap="round">
{"".join(f'<path d="M{x-w*.12:.0f} {y+w*.9:.0f} v{max(l-w*1.9,4):.0f}" stroke-width="{w*.2:.0f}"/>' for x,y,w,l in drips)}
</g>
<path d="{trunk}" fill="url(#bark)" stroke="{INK}" stroke-width="14" stroke-linejoin="round"/>{rings}
<path d="{sand}" fill="#ffd98a" stroke="{INK}" stroke-width="14" stroke-linejoin="round"/><path d="M392 466 q18 -10 40 -10" fill="none" stroke="#fff3d9" stroke-width="8" stroke-linecap="round"/>
{"".join(f'<path d="{x}" fill="url(#leaf)" stroke="{INK}" stroke-width="13" stroke-linejoin="round"/>{v}' for x, v in zip(fronds, veins))}{nuts}
SHINE
</svg>'''
# glossy strokes along the tops of the letters
shine = '<g fill="none" stroke="#ffffff" stroke-width="14" stroke-linecap="round" stroke-opacity=".9">' \
  '<path d="M92 118 L196 104"/><path d="M226 101 L238 100"/>' \
  '<path d="M612 164 q22 -14 44 -10"/><path d="M806 150 l4 74"/><path d="M1040 152 q12 -8 24 0"/><path d="M1206 158 l-6 90"/><path d="M1448 146 l40 -2"/></g>'
open(sys.argv[2], "w").write(svg.replace("SHINE", shine))
