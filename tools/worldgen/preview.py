# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Top-down colour map of the island. Doubles as the in-game minimap texture."""
import numpy as np
from scipy import ndimage as ndi
from PIL import Image, ImageDraw


def ground_image(h, splat, size=1024, half=256.0):
    H = ndi.zoom(h, size / h.shape[0], order=1)
    S = ndi.zoom(splat, (size / splat.shape[0], size / splat.shape[1], 1), order=1) if splat.shape[0] != size else splat
    gz, gx = np.gradient(H, 2 * half / size)
    slope = np.hypot(gx, gz)
    c = lambda s: np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], float)
    img = np.zeros((size, size, 3)) + c("8fd653")
    lum = np.sin(np.arange(size)[None] * .05) * 0
    k = lambda m: np.clip(m, 0, 1)[..., None]
    img = img * (1 - k((H - 5) / 14 * .35)) + c("5fb548") * k((H - 5) / 14 * .35)
    sand = np.clip((1.75 - H) / .25, 0, 1)
    img = img * (1 - k(sand)) + c("f6dc9b") * k(sand)
    rock = np.clip((slope - .85) / .25, 0, 1)
    img = img * (1 - k(rock)) + c("a59db8") * k(rock)
    for i, col in enumerate(("cf9a5e", "c9c3d6", "8a5c3c", "6d5f74")):
        img = img * (1 - k(S[..., i])) + c(col) * k(S[..., i])
    img = img * (1 + np.clip((-gx * .5 - gz * .5), -.35, .35))[..., None]
    sea = np.clip((0 - H) / .12, 0, 1)
    deep = np.clip(-H / 4, 0, 1)
    w = c("5fe0dd") * (1 - k(deep)) + c("2f8fd0") * k(deep)
    img = img * (1 - k(sea)) + w * k(sea)
    line = (np.abs(H) < .16) & (slope < 3)
    img[line] = 255
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
