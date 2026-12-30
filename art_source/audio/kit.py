# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""A tiny sound workshop: noise, thumps, bells and slime. Mono floats at 44.1 kHz."""
import numpy as np
from scipy import signal as sg

SR = 44100
TAU = 2.0 * np.pi
_r = np.random.default_rng(7)


def seed(n):
    global _r
    _r = np.random.default_rng(n)


def rand(lo=0.0, hi=1.0):
    return float(_r.uniform(lo, hi))


def j(a=0.06):
    """A small random factor so no two takes are the same."""
    return 1.0 + float(_r.uniform(-a, a))


def count(s):
    return int(round(s * SR))


def times(s):
    return np.arange(count(s)) / SR


# ------------------------------------------------------------------ raw material
def white(s):
    return _r.uniform(-1.0, 1.0, count(s))


def band(s, lo, hi, order=2):
    """Noise between two frequencies at a steady loudness, whatever the width."""
    pre = count(0.05)
    x = _r.uniform(-1.0, 1.0, count(s) + pre)
    if lo and hi:
        f = sg.butter(order, [lo, hi], "band", fs=SR, output="sos")
    elif hi:
        f = sg.butter(order, hi, "low", fs=SR, output="sos")
    else:
        f = sg.butter(order, lo, "high", fs=SR, output="sos")
    y = sg.sosfilt(f, x)[pre:]
    return y / (y.std() + 1e-9) * 0.35


def loop_noise(s, curve):
    """Noise that repeats without a seam: built from whole cycles only."""
    n = count(s)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    x = (_r.normal(size=f.size) + 1j * _r.normal(size=f.size)) * curve(np.maximum(f, 1.0))
    y = np.fft.irfft(x, n)
    return y / y.std() * 0.35


def hump(lo, hi, steep=3.0):
    """Frequency curve for loop_noise: full between lo and hi, fading outside."""
    return lambda f: 1.0 / np.sqrt((1.0 + (lo / f) ** (2 * steep)) * (1.0 + (f / hi) ** (2 * steep)))


def loop_wobble(s, slowest, fastest, n=6):
    """A smooth random curve from 0 to 1 that repeats every s seconds."""
    t = times(s) / s
    y = np.zeros(t.size)
    for _ in range(n):
        k = int(_r.integers(slowest, fastest + 1))
        y += np.sin(TAU * (k * t + _r.uniform())) * _r.uniform(0.5, 1.0)
    return (y - y.min()) / (y.max() - y.min())


# ------------------------------------------------------------------- shapes in time
def hit(s, fall, rise=0.001):
    t = times(s)
    return np.minimum(t / rise, 1.0) * np.exp(-t / fall)


def swell(s, top=0.4, sharp=1.0):
    """Up to the top (a fraction of the length), then back down to nothing."""
    u = np.linspace(0.0, 1.0, count(s))
    y = np.where(u < top, u / top, (1.0 - u) / (1.0 - top))
    return np.sin(np.clip(y, 0.0, 1.0) * np.pi / 2.0) ** (2.0 * sharp)


def line(s, *pts):
    """Values joined by straight lines: (fraction of the length, value)."""
    u = np.linspace(0.0, 1.0, count(s))
    return np.interp(u, [p[0] for p in pts], [p[1] for p in pts])


def glide(s, f0, f1, fall):
    """Phase of a tone sliding from f0 to f1."""
    f = f1 + (f0 - f1) * np.exp(-times(s) / fall)
    return TAU * np.cumsum(f) / SR


def tone(freq, parts=(1.0,)):
    """A tone following an array of frequencies, with overtones."""
    ph = TAU * np.cumsum(freq) / SR
    return sum(a * np.sin((k + 1) * ph) for k, a in enumerate(parts))


def voice(freq, formants, bright=1.0):
    """A throat: a buzz at freq pushed through resonances (centre, width, gain)."""
    ph = TAU * np.cumsum(freq) / SR
    y = np.zeros(len(freq))
    top = int(9000.0 / freq.min())
    for k in range(1, min(top, 60)):
        f = freq * k
        a = sum(g * np.exp(-0.5 * ((f - c) / w) ** 2) for c, w, g in formants) + 0.02
        y += np.sin(k * ph) * a / k ** (1.0 / (1.0 + bright)) * (f < 15000.0)
    return y


def modes(s, f, parts):
    """Something solid being struck: (ratio, gain, fall time)."""
    t = times(s)
    return sum(a * np.sin(TAU * f * r * t + _r.uniform(0.0, 0.6)) * np.exp(-t / d) for r, a, d in parts)


# ------------------------------------------------------------------------ treatment
def sat(x, k=2.0):
    return np.tanh(x * k) / np.tanh(k)


def lowpass(x, f, order=2):
    return sg.sosfilt(sg.butter(order, f, "low", fs=SR, output="sos"), x)


def highpass(x, f, order=2):
    return sg.sosfilt(sg.butter(order, f, "high", fs=SR, output="sos"), x)


def sweep_band(x, freq, q=4.0):
    """A band filter whose centre moves: freq is one value per sample."""
    g = np.tan(np.pi * np.minimum(freq, SR * 0.45) / SR)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    s1 = s2 = 0.0
    y = np.empty(len(x))
    for i, (v, p, r, w) in enumerate(zip(x.tolist(), a1.tolist(), a2.tolist(), a3.tolist())):
        u = v - s2
        v1 = p * s1 + r * u
        v2 = s2 + r * s1 + w * u
        s1 = 2.0 * v1 - s1
        s2 = 2.0 * v2 - s2
        y[i] = v1
    return y


def add(into, at, x, gain=1.0):
    """Mixes x in at a time in seconds, making room if needed. Returns the mix."""
    a = count(at)
    if a + len(x) > len(into):
        into = np.concatenate([into, np.zeros(a + len(x) - len(into))])
    into[a:a + len(x)] += x * gain
    return into


def ring(into, at, x, gain=1.0):
    """Like add, but wraps round the end so loops stay seamless."""
    i = (count(at) + np.arange(len(x))) % len(into)
    np.add.at(into, i, x * gain)
    return into


def stack(*layers):
    y = np.zeros(1)
    for at, x, gain in layers:
        y = add(y, at, x, gain)
    return y


def space(x, secs=0.6, wet=0.3, lo=250.0, hi=4500.0, gap=0.014):
    """Open-air echo: the sound smeared through a fading cloud of noise."""
    tail = band(secs, lo, hi) * np.exp(-times(secs) / (secs * 0.28))
    tail /= np.sqrt((tail ** 2).sum()) + 1e-9
    y = np.concatenate([x, np.zeros(count(secs + gap))])
    w = sg.fftconvolve(x, tail)
    a = count(gap)
    y[a:a + len(w)] += w[: len(y) - a] * wet
    return y


def soft_ends(x, rise=0.0015, fall=0.012):
    y = x.copy()
    a, b = count(rise), count(fall)
    if a:
        y[:a] *= np.linspace(0.0, 1.0, a)
    if b:
        y[-b:] *= np.linspace(1.0, 0.0, b)
    return y


# --------------------------------------------------------------------- wet and gooey
def drop(f=None):
    f = f or rand(480.0, 1500.0)
    s = rand(0.022, 0.05)
    return np.sin(TAU * np.cumsum(line(s, (0, f), (1, f * rand(1.5, 2.3)))) / SR) * swell(s, 0.18)


def squelch(s, lo=330.0, hi=1700.0, rate=24.0, q=5.0):
    """Slime: noise through a mouth that keeps changing shape."""
    n = int(s * rate) + 3
    at = np.linspace(0.0, 1.0, n)
    u = np.linspace(0.0, 1.0, count(s))
    f = np.exp(np.interp(u, at, _r.uniform(np.log(lo), np.log(hi), n)))
    gate = np.interp(u, at, _r.uniform(0.05, 1.0, n)) ** 1.6
    y = sweep_band(white(s), f, q) * gate
    return y / (y.std() + 1e-9) * 0.35


# -------------------------------------------------------------------------- knocks
def wood(s=0.24, f=185.0, hard=1.0):
    x = modes(s, f * j(), [(1, 1, 0.055), (1.83, 0.65, 0.04), (2.91, 0.5, 0.028), (4.3, 0.35, 0.018), (6.7, 0.25, 0.01)])
    x += hard * 1.3 * band(s, 800, 5000) * hit(s, 0.006, 0.0003)
    return x + 0.5 * np.sin(glide(s, 150, 70, 0.02)) * hit(s, 0.05)


def stone(s=0.28, f=240.0, hard=1.0):
    x = 1.7 * band(s, 150, 1400) * hit(s, 0.03, 0.0006)
    x += modes(s, f * j(), [(1, 0.6, 0.03), (2.3, 0.4, 0.02), (3.7, 0.4, 0.012)])
    return x + hard * band(s, 2000, 7000) * hit(s, 0.008, 0.0003)


def metal(s=0.6, f=310.0, long=1.0, hard=1.0):
    x = modes(s, f * j(), [(1, 0.7, 0.22 * long), (2.39, 0.8, 0.2 * long), (3.9, 0.6, 0.15 * long),
        (5.9, 0.5, 0.11 * long), (8.55, 0.35, 0.07 * long), (11.3, 0.25, 0.04 * long)])
    return 0.6 * x + hard * 1.2 * band(s, 3000, 11000) * hit(s, 0.005, 0.0002)


def snap(f=2300.0):
    """A small mechanical click."""
    s = 0.06
    return 1.4 * band(s, 2000, 9000) * hit(s, 0.0025, 0.0002) + modes(s, f * j(), [(1, 0.5, 0.009), (1.6, 0.4, 0.006)])


def blip(f0, f1, s=0.07):
    """The round little pop of a cartoon."""
    f = line(s, (0, f0), (1, f1))
    return tone(f, (1.0, 0.18)) * swell(s, 0.12)


# --------------------------------------------------------------------------- music
def hz(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def marimba(note, s=0.5):
    return modes(s, hz(note), [(1, 1, 0.16), (3.93, 0.4, 0.05), (9.2, 0.15, 0.02)]) + 0.25 * band(s, 900, 4000) * hit(s, 0.004)


def glock(note, s=1.0, long=1.0):
    return modes(s, hz(note), [(1, 1, 0.32 * long), (2.76, 0.35, 0.15 * long), (5.4, 0.18, 0.07 * long), (8.9, 0.1, 0.03 * long)])


def brass(note, s=0.4, bright=1.0):
    """A toy trumpet: overtones open up with the breath."""
    t = times(s)
    e = np.minimum(t / 0.022, 1.0) * np.minimum((s - t) / 0.06, 1.0) * (0.82 + 0.18 * np.exp(-t / 0.09))
    e = np.clip(e, 0.0, 1.0)
    f = hz(note) * (1.0 - 0.03 * np.exp(-t / 0.012)) * (1.0 + 0.005 * np.sin(TAU * 5.6 * t) * np.clip(t * 4.0 - 0.6, 0.0, 1.0))
    ph = TAU * np.cumsum(f) / SR
    y = np.zeros(t.size)
    for k in range(1, 16):
        if hz(note) * k > 13000.0:
            break
        y += np.sin(k * ph) / k * e ** (1.0 + 0.32 * k / bright)
    return y


def drum(note=38, s=0.9):
    f = hz(note)
    return np.sin(glide(s, f * 1.5, f, 0.03)) * hit(s, 0.3, 0.002) + 0.8 * band(s, 90, 700) * hit(s, 0.03, 0.001)


def cymbal(s=1.6, fall=0.45):
    return band(s, 4500, 13000) * hit(s, fall, 0.004) + 0.4 * modes(s, 3170, [(1, 0.4, fall), (1.34, 0.4, fall), (1.79, 0.3, fall * 0.7)])
