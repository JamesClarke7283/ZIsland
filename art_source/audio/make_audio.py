# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
"""Builds every sound and song in assets/audio.

    python -I make_audio.py [voices] [music] [effects] [only=name,name]

Zombie voices, reload clicks and music are cut from the CC0 recordings in raw/ (see CREDITS.md).
Everything else is synthesised here. Needs numpy, scipy and ffmpeg.
"""
import os, struct, subprocess, sys, wave, zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import numpy as np
import kit
from kit import *

RAW = HERE / "raw"
OUT = HERE.parent.parent / "assets" / "audio"
ONLY = [a[5:].split(",") for a in sys.argv if a.startswith("only=")]
report = []


# ------------------------------------------------------------------- reading, writing
def read(path, channels=1):
    b = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"],
        capture_output=True, check=True).stdout
    x = np.frombuffer(b, np.float32).astype(float)
    return x if channels == 1 else x.reshape(-1, channels)


def loudness(x):
    """The loudest 40 ms, in dB, weighed the way an ear hears a small speaker: little bass, more bite."""
    w = count(0.04)
    x = highpass(x, 180, 1) + 0.5 * highpass(x, 2000, 1)
    p = np.convolve(x * x, np.ones(w) / w, "same") if len(x) > w else np.array([(x * x).mean()])
    return 10.0 * np.log10(p.max() + 1e-12)


def level(x, loud, top=0.84):
    """Sets the loudness, then rounds off anything that would stick out."""
    x = x - x.mean()
    x = x * 10.0 ** ((loud - loudness(x)) / 20.0)
    knee = top * 0.7
    over = np.abs(x) > knee
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (top - knee) * np.tanh((np.abs(x[over]) - knee) / (top - knee)))
    return y


def save(name, x, loops=False):
    if not wanted(name.rstrip("0123456789").rstrip("_") if name[-1].isdigit() else name):
        return
    d = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    path = OUT / (name + ".wav")
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(d.tobytes())
    if loops:       # a "smpl" chunk tells Godot to loop the whole file
        b = path.read_bytes()
        body = struct.pack("<9I6I", 0, 0, 1000000000 // SR, 60, 0, 0, 0, 1, 0, 0, 0, 0, len(d) - 1, 0, 0)
        b += b"smpl" + struct.pack("<I", len(body)) + body
        path.write_bytes(b[:4] + struct.pack("<I", len(b) - 8) + b[8:])
    report.append((name, len(d) / SR, loudness(x), np.abs(x).max()))


def wanted(name):
    return not ONLY or name in ONLY[0]


def takes(name, n, make, loud, ends=(0.0008, 0.012)):
    """Saves n different versions of one sound."""
    if not wanted(name):
        return
    for i in range(n):
        kit.seed(zlib.crc32(f"{name}{i}".encode()))
        x = soft_ends(level(make(), loud), *ends)
        save(name if n == 1 else f"{name}_{i + 1}", x)


# ---------------------------------------------------------------------------- voices
def pieces(x, gap=0.22, floor=0.03, least=0.25):
    """Cuts a long recording at its silences."""
    e = np.convolve(np.abs(x), np.ones(2205) / 2205, "same")
    on = e > floor * np.abs(x).max()
    out, i, n = [], 0, len(x)
    while i < n:
        if not on[i]:
            i += 1
            continue
        k = last = i
        while k < n and k - last < gap * SR:
            if on[k]:
                last = k
            k += 1
        if last - i > least * SR:
            out.append(x[max(0, i - 600):min(n, last + 1800)])
        i = k
    return out


def tidy(x, hush=9000.0, lead=0.02):
    """Starts right on the voice, without rumble or hiss."""
    x = lowpass(highpass(x, 70.0), hush)
    e = np.sqrt(np.convolve(x * x, np.ones(441) / 441, "same"))
    a = np.argmax(e > 0.16 * e.max())
    b = len(e) - np.argmax(e[::-1] > 0.03 * e.max())
    return x[max(0, a - count(lead)):min(len(x), b + count(0.05))]


def bend(x, start, end):
    """Plays x at a changing speed: 1 is normal, 0.5 is an octave down."""
    n = int(len(x) / ((start + end) / 2.0))
    at = np.cumsum(np.linspace(start, end, n))
    return np.interp(at[at < len(x) - 1], np.arange(len(x)), x)


def voices():
    z = {i: read(RAW / f"zombie-{i}.wav") for i in range(1, 25)}
    n = {i: read(RAW / f"zombienoise{i}.ogg") for i in (1, 2, 3)}
    fast = read(RAW / "fastzombie1.ogg")
    s = {i: read(RAW / f"zombey{i}.mp3") for i in (1, 2, 3, 7)}
    m = pieces(read(RAW / "moans.ogg"))
    g = pieces(read(RAW / "ghoul.ogg"))

    def cut(name, clips, loud, hush=9000.0):
        for i, x in enumerate(clips):
            save(f"{name}_{i + 1}", soft_ends(level(tidy(x, hush), loud), 0.004, 0.04))

    # Short, sharp barks for bites and swipes.
    cut("zombie_attack", [z[5], z[6], z[7], z[8], z[10], z[11], z[12], z[13], z[14], g[1], g[8], g[10]], -11.5)
    # Short yelps for being hit: pitched up, cut off, gone.
    hurt = []
    for x, a, b in ((z[24], 1.0, 0.95), (z[5], 1.3, 1.05), (z[11], 1.2, 0.95), (z[13], 1.15, 0.95), (z[6], 1.35, 1.1), (z[7], 1.4, 1.0), (z[3], 1.3, 1.0), (fast, 0.95, 0.85), (n[3], 1.0, 0.85), (g[1], 1.15, 0.9)):
        y = bend(tidy(x, lead=0.006), a, b)[:count(0.36)]
        hurt.append(soft_ends(y, 0.003, 0.1))
    for i, x in enumerate(hurt):
        save(f"zombie_hurt_{i + 1}", soft_ends(level(x, -14.0), 0.002, 0.03))
    # Last words slide down like a record being stopped.
    cut("zombie_die", [bend(x, 1.12, 0.62) for x in (z[3], z[4], z[9], z[23], z[22], g[9], g[11], m[6])], -13.0)
    cut("groan", [z[15], z[16], z[17], z[18], z[19], z[20], z[21], m[1], m[3], m[4], s[1], s[2], s[3], s[7]], -16.0, 7500.0)
    cut("groan_fast", [n[1], n[3], fast, z[2], g[0], g[2], g[3]], -15.5)
    # The captain: two moans an octave down on top of each other, in a big cave.
    roars = []
    for a, b in ((g[12], m[5]), (g[5], s[7])):
        kit.seed(len(roars) + 40)
        x = bend(tidy(a), 0.72, 0.5)
        y = bend(tidy(b), 0.6, 0.46)
        k = min(len(x), len(y))
        y = sat(y[:k] / np.abs(y).max() * 1.4, 2.0)
        x = x / np.abs(x).max()
        x[:k] += 0.8 * y
        x = soft_ends(x[:count(2.3)], 0.01, 0.5)
        roars.append(space(sat(x, 1.8), 1.0, 0.5, 120, 2600))
    for i, x in enumerate(roars):
        save(f"boss_roar_{i + 1}", soft_ends(level(x, -9.0), 0.01, 0.25))


def reloads():
    clip1, clip2, shell = (read(RAW / f"{n}.wav") for n in ("clipload1", "clipload2", "singlebullet1"))
    gun, rifle, cock = (read(RAW / f"{n}.wav") for n in ("gunreload1", "assaultriflereload1", "shotguncock"))
    sec = lambda x, a, b: soft_ends(x[count(a):count(b)], 0.004, 0.03)
    for name, x in {
        "reload_out_1": sec(gun, 0.09, 0.29), "reload_out_2": sec(clip2, 0.04, 0.2),
        "reload_in_1": sec(gun, 1.26, 1.55), "reload_in_2": sec(rifle, 1.03, 1.5), "reload_in_3": sec(clip1, 0.06, 0.25),
        "reload_shell_1": sec(shell, 0.09, 0.3), "reload_shell_2": sec(bend(shell, 0.9, 0.9), 0.1, 0.3), "reload_shell_3": sec(clip2, 0.05, 0.2),
        "pump_1": sec(cock, 0.03, 0.45), "pump_2": sec(bend(cock, 0.92, 0.92), 0.03, 0.48),
    }.items():
        save(name, level(highpass(x, 90.0), -17.0, 0.6))


# ----------------------------------------------------------------------------- music
def music():
    songs = {"music_menu": "happy.mp3", "music_day_1": "island.ogg", "music_day_2": "hawaii.mp3", "music_night_1": "hallow.ogg", "music_night_2": "spook.ogg",
        "music_night_3": "fight.ogg", "music_boss": "rock.mp3", "music_over": "void.ogg"}
    for name, src in songs.items():
        if not wanted(name.rstrip("_123")):
            continue
        x = read(RAW / src, 2)
        loud = np.abs(x).max(1) > 10.0 ** (-55.0 / 20.0) * np.abs(x).max()
        x = x[np.argmax(loud):len(x) - np.argmax(loud[::-1])]       # silence at the ends would break the beat
        ends = np.ones(len(x))
        ends[:130] = np.linspace(0.0, 1.0, 130)
        ends[-130:] = np.linspace(1.0, 0.0, 130)
        x = (x * ends[:, None]).astype("<f4")
        pcm = ["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-"]
        r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", *pcm, "-af", "ebur128", "-f", "null", "-"], input=x.tobytes(), capture_output=True).stderr.decode()
        lufs = float(r.rsplit("I:", 1)[1].split()[0])
        gain = -17.0 - lufs
        subprocess.run(["ffmpeg", "-v", "error", "-y", *pcm, "-af", f"volume={gain}dB", "-c:a", "libvorbis", "-q:a", "4", str(OUT / (name + ".ogg"))],
            input=x.tobytes(), check=True)
        report.append((name, len(x) / SR, -17.0, np.abs(x).max() * 10 ** (gain / 20)))


# ------------------------------------------------------------------------------ guns
def gun(s, lo, hi, body, f0, f1, thump, tail, air=0.3, crack=0.9, low=1.0, mid=1.0, drive=2.2, pop=0.0, clank=0.0, echo=()):
    x = crack * 1.8 * band(s, 3000, 12000) * hit(s, 0.004, 0.0002)
    x += mid * 2.4 * band(s, lo, hi) * hit(s, body * j(), 0.0004)
    x += low * np.sin(glide(s, f0 * j(), f1, thump * 0.4)) * hit(s, thump, 0.0008)
    if pop:
        x += pop * np.sin(glide(s, 1500 * j(), 260, 0.012)) * hit(s, 0.022, 0.0005)
    x = sat(x, drive)
    if clank:
        x += clank * modes(s, 1700 * j(), [(1, 1, 0.07), (1.47, 0.7, 0.055), (2.09, 0.5, 0.04), (2.9, 0.35, 0.025)])
    dry = x.copy()
    x += air * 1.5 * band(s, 180, 1800) * hit(s, tail, 0.006) + air * 0.6 * band(s, 1800, 6000) * hit(s, tail * 0.45, 0.003)
    for at, g in echo:
        x = add(x, at, lowpass(dry, 1500), g)
    return x


def zapper():
    s = 0.55
    t = times(s)
    n = int(s / 0.003) + 2
    jump = np.repeat(np.array([rand(-1, 1) for _ in range(n)]), count(0.003))[:t.size]
    f = 260 + 2600 * np.exp(-t / 0.05) + jump * (180 + 900 * np.exp(-t / 0.1))
    ph = np.cumsum(np.maximum(f, 60)) / SR
    x = (2 * (ph % 1.0) - 1) * hit(s, 0.13, 0.001) * 0.9
    sparks = (white(s) > 0.985 - 0.03 * np.exp(-t / 0.1)) * white(s) * 3.0
    x += highpass(sparks, 1800) * hit(s, 0.22, 0.001) * 2.0
    x += np.sign(np.sin(TAU * 100 * t)) * hit(s, 0.09, 0.002) * 0.4
    x = sat(highpass(x, 160), 1.8)
    return x + 0.8 * np.sin(glide(s, 240, 60, 0.03)) * hit(s, 0.08)


def launcher():
    s = 0.8
    x = 1.3 * np.sin(glide(s, 330 * j(), 62, 0.05)) * hit(s, 0.13, 0.002) + 1.6 * band(s, 200, 1600) * hit(s, 0.045, 0.001)
    x = sat(x, 1.8)
    w = 0.7
    return add(x, 0.03, sweep_band(white(w), line(w, (0, 900), (0.25, 2600), (1, 700)), 1.2) * swell(w, 0.12), 0.5)


def flamer(s, whole):
    x = 1.0 * loop_noise(s, hump(70, 420)) * (0.55 + 0.45 * loop_wobble(s, 9, 30, 8))
    x += 0.55 * loop_noise(s, hump(700, 2600)) * (0.35 + 0.65 * loop_wobble(s, 14, 44, 8))
    x += 0.28 * loop_noise(s, hump(3000, 9000)) * (0.4 + 0.6 * loop_wobble(s, 10, 50, 8))
    return sat(x, 1.6) if whole else sat(x, 1.6) * swell(s, 0.2)


def spin():
    s = 1.0
    t = times(s)
    x = sum(a * np.sin(TAU * 118 * k * t + k) for k, a in ((1, 0.8), (2, 0.6), (3, 0.5), (5, 0.35), (6, 0.3), (9, 0.18), (14, 0.1)))
    chop = (0.5 + 0.5 * np.sin(TAU * 24 * t)) ** 4
    return 0.45 * x * (0.8 + 0.2 * np.sin(TAU * 12 * t)) + 1.3 * loop_noise(s, hump(1200, 5000)) * chop


# ------------------------------------------------------------------------ booms, slime
def boom(size=1.0, s=2.0):
    x = 1.4 * np.sin(glide(s, 125 / size, 31 / size, 0.12 * size)) * hit(s, 0.3 * size, 0.002)
    x += 2.6 * band(s, 60, 900) * hit(s, 0.2 * size, 0.002) + 1.6 * band(s, 900, 6000) * hit(s, 0.06 * size, 0.001)
    x = sat(x, 2.4)
    x += 0.9 * band(s, 50, 420) * hit(s, 0.5 * size, 0.03)
    for _ in range(int(26 * size)):         # bits of island coming down again
        at = 0.07 + rand() ** 2 * (s - 0.3)
        x = add(x, at, band(0.05, 700, 5000) * hit(0.05, 0.008, 0.0004), 0.9 * np.exp(-at / 0.45))
    return x[:count(s)]


def splat(s=0.45, wet=1.0):
    x = 1.9 * band(s, 300, 3500) * hit(s, 0.024, 0.0008) + 0.8 * np.sin(glide(s, 260 * j(), 80, 0.03)) * hit(s, 0.05)
    x = sat(x, 1.5) + wet * 1.5 * squelch(s) * hit(s, 0.12, 0.006)
    for _ in range(8):
        at = rand(0.06, s - 0.1)
        x = add(x, at, drop(), 0.45 * np.exp(-at / 0.2))
    return x[:count(s)]


def squish():
    s = rand(0.18, 0.26)
    x = 1.5 * squelch(s, 280, 1300, 30, 6) * swell(s, 0.2)
    for _ in range(4):
        x = add(x, rand(0.02, s - 0.06), drop(rand(420, 1100)), 0.5)
    return x


def headshot():
    s = 0.55
    x = 1.2 * np.sin(glide(s, 1250 * j(), 190, 0.016)) * hit(s, 0.035, 0.0004)
    x += 1.6 * band(s, 900, 7000) * hit(s, 0.011, 0.0003) + 0.9 * np.sin(glide(s, 180, 55, 0.03)) * hit(s, 0.08)
    return add(sat(x, 1.8), 0.018, splat(0.45, 1.1), 0.75)


def limb():
    s = 0.4
    x = 1.1 * tone(line(0.05, (0, 360 * j()), (1, 1150 * j())), (1, 0.2)) * swell(0.05, 0.3)
    x = add(x, 0.012, 1.5 * band(0.09, 1200, 6500) * hit(0.09, 0.02, 0.001) * (np.sin(TAU * 95 * times(0.09)) > -0.2), 1.0)
    return add(x, 0.03, squelch(s, 260, 1500) * hit(s, 0.1, 0.004), 1.3)


def slam():
    s = 1.3
    x = 1.6 * np.sin(glide(s, 100, 33, 0.08)) * hit(s, 0.3, 0.002) + 2.2 * band(s, 60, 600) * hit(s, 0.12, 0.001)
    x = sat(x, 2.2) + 0.6 * band(s, 50, 300) * hit(s, 0.4, 0.02)
    for _ in range(16):
        at = rand(0.08, 0.8)
        x = add(x, at, stone(0.16, rand(300, 700)), 0.35 * np.exp(-at / 0.35))
    return x


def spit():
    s = 0.42
    x = sweep_band(white(s), line(s, (0, 900), (0.2, 2700), (1, 520)), 2.5) * swell(s, 0.16) * (0.6 + 0.4 * np.sin(TAU * 41 * times(s)))
    return add(x * 1.6, 0.02, squelch(0.3, 300, 1500) * swell(0.3, 0.2), 0.8)


def rise():
    s = 1.1
    x = 0.7 * band(s, 45, 260) * swell(s, 0.35)
    for _ in range(52):
        at = rand(0.0, 0.92)
        x = add(x, at, band(0.07, rand(140, 500), rand(1200, 4200)) * hit(0.07, rand(0.006, 0.02), 0.0006), rand(0.25, 1.0) * np.sin(np.pi * min(at + 0.12, 1.0)))
    return add(x, 0.45, squelch(0.4, 200, 800) * swell(0.4), 0.5)


def bubbles(n, s):
    x = np.zeros(count(s))
    for _ in range(n):
        x = add(x, rand(0.0, s - 0.06), drop(rand(380, 1300)), rand(0.3, 1.0))
    return x


def flesh():
    """A bullet, spike or boot meeting a zombie."""
    s = 0.2
    x = 2.0 * band(s, 280, 2600) * hit(s, 0.012, 0.0004) + 1.0 * np.sin(glide(s, 250 * j(0.12), 85, 0.025)) * hit(s, 0.04, 0.0006)
    x = add(sat(x, 1.7), 0.01, squelch(0.16, 380, 1800, 34) * hit(0.16, 0.045, 0.003), 0.9)
    return add(x, rand(0.05, 0.1), drop(), 0.35)


def sizzle():
    s = 0.36
    x = 0.5 * band(s, 3500, 11000) * swell(s, 0.2)
    for _ in range(26):
        x = add(x, rand(0.0, s - 0.03), band(0.02, 1500, 9000) * hit(0.02, rand(0.001, 0.004), 0.0002), rand(0.3, 1.2))
    return x


# ------------------------------------------------------------------------- stray bullets
def impact():
    s = 0.16
    x = 1.6 * band(s, 350, 3600) * hit(s, 0.013, 0.0004) + 0.5 * np.sin(glide(s, 240, 110, 0.02)) * hit(s, 0.025)
    for _ in range(5):
        x = add(x, rand(0.02, 0.11), band(0.03, 1200, 6500) * hit(0.03, 0.004, 0.0003), 0.35)
    return x


def ricochet():
    s = 0.42
    t = times(s)
    f = line(s, (0, 3300 * j(0.15)), (0.3, 2500), (1, 1100 * j(0.15))) * (1 + 0.012 * np.sin(TAU * 38 * t))
    return tone(f, (1, 0.25, 0.1)) * hit(s, 0.13, 0.004) + 0.5 * band(s, 1500, 8000) * hit(s, 0.012, 0.0004)


def casing(f, long):
    at, gap, x = 0.0, rand(0.09, 0.13), np.zeros(1)
    for i in range(int(rand(3, 5))):
        x = add(x, at, modes(0.16, f * j(0.04), [(1, 1, 0.03 * long), (1.62, 0.8, 0.024 * long), (2.7, 0.5, 0.015 * long)]) + 0.5 * band(0.16, 3000, 11000) * hit(0.16, 0.0015, 0.0002), 0.62 ** i)
        at += gap
        gap *= 0.68
    return x


# --------------------------------------------------------------------------- heavy feet
def shuffle():
    s = rand(0.26, 0.36)
    return 0.7 * band(s, 700, 4500) * swell(s, 0.55) + 0.9 * band(s, 90, 380) * swell(s, 0.7, 2.0)


def stomp():
    s = 0.5
    x = 1.3 * np.sin(glide(s, 125, 40, 0.05)) * hit(s, 0.12, 0.002) + 1.8 * band(s, 90, 800) * hit(s, 0.035, 0.001)
    return add(sat(x, 2.0), 0.02, crumble(0.3, 7, lambda: band(0.04, 700, 4500) * hit(0.04, 0.006, 0.0004), 0.12), 0.4)


# --------------------------------------------------------------------------- building
def crumble(s, n, bit, fade=0.25):
    x = np.zeros(count(s))
    for i in range(n):
        at = 0.0 if i == 0 else rand() ** 1.5 * (s * 0.75)
        x = add(x, at, bit(), np.exp(-at / fade) * rand(0.5, 1.0))
    return x


def crack():
    s = 0.07
    return 2.0 * band(s, 900, 7000) * hit(s, rand(0.004, 0.014), 0.0003) + 0.6 * modes(s, rand(420, 1100), [(1, 1, 0.012), (2.4, 0.6, 0.008)])


def put_down(knock, pop):
    """Two taps and a cheerful pop: something new is standing there."""
    x = stack((0.0, knock(), 0.75), (0.085 * j(), knock(), 1.0))
    return add(x, 0.15, blip(pop * j(), pop * 1.9), 0.55)


def creak(s, a, b, c):
    rate = line(s, (0, a), (0.55, b), (1, c)) * (1 + 0.05 * np.interp(times(s), np.linspace(0, s, 30), [rand(-1, 1) for _ in range(30)]))
    ph = np.cumsum(rate) / SR
    teeth = np.diff(np.floor(ph), prepend=0.0)
    teeth *= np.array([rand(0.5, 1.0) if v else 0.0 for v in teeth])
    box = modes(0.07, 560 * j(), [(1, 1, 0.016), (1.87, 0.8, 0.012), (3.2, 0.7, 0.008), (5.3, 0.4, 0.005)])
    return kit.sg.fftconvolve(teeth, box)[:count(s)] * swell(s, 0.35, 0.5)


def door_open():
    return stack((0.0, snap(1500), 0.7), (0.03, creak(0.5, 34, 84, 52), 0.9), (0.02, wood(0.2, 150, 0.4), 0.4))


def door_shut():
    return stack((0.0, creak(0.14, 60, 90, 90), 0.4), (0.11, wood(0.34, 120, 1.1), 1.0), (0.14, snap(1300), 0.6))


def plank_on():
    tap = lambda f: stack((0.0, wood(0.2, f, 1.2), 1.0), (0.0, metal(0.16, 1450, 0.25, 0.4), 0.28))
    return stack((0.0, tap(210), 0.7), (0.12 * j(), tap(225), 0.85), (0.24 * j(), tap(240), 1.0))


def plank_off():
    x = stack((0.0, creak(0.16, 70, 160, 220), 0.7), (0.14, crumble(0.2, 6, crack, 0.08), 0.9), (0.15, wood(0.3, 170), 0.8))
    return add(add(x, 0.4, wood(0.2, 260, 0.8), 0.45), 0.5, wood(0.2, 300, 0.8), 0.3)


def hammer():
    return stack((0.0, wood(0.2, 200, 1.0), 0.9), (0.0, metal(0.3, 1650, 0.35, 0.6), 0.5))


def scrap():
    x = crumble(0.45, 7, lambda: wood(0.18, rand(190, 380), 0.9), 0.3)
    return add(x, 0.26, glock(91, 0.5, 0.6), 0.35)


# --------------------------------------------------------------- gathering and crafting
def chip():
    s = 0.05
    return 1.2 * band(s, 1300, 7500) * hit(s, rand(0.003, 0.008), 0.0003) + 0.5 * modes(s, rand(700, 1500), [(1, 1, 0.010), (2.2, 0.5, 0.006)])


def chop():
    """An axe biting into a trunk: a fat knock, a bright edge, and chips flying off."""
    x = stack((0.0, wood(0.3, rand(150, 195), 1.4), 1.0), (0.0, crack(), 0.8), (0.0, metal(0.14, rand(1700, 2100), 0.12, 0.4), 0.2))
    return add(sat(x, 1.5), 0.05, crumble(0.26, 5, chip, 0.12), 0.4)


def mine():
    """A pickaxe on rock: tink, crunch, pebbles."""
    x = stack((0.0, stone(0.3, rand(290, 380), 1.3), 1.0), (0.0, metal(0.6, rand(1150, 1450), 0.7, 0.5), 0.42))
    return add(x, 0.06, crumble(0.4, 7, lambda: stone(0.1, rand(500, 1100), 0.6), 0.16), 0.42)


def timber():
    """Fibres give way, the trunk groans, leaves rush down. The thud comes from the ground."""
    x = stack((0.0, creak(0.95, 26, 62, 190), 1.0), (0.05, crumble(0.85, 16, crack, 0.6), 0.55), (0.0, wood(0.4, 95, 0.5), 0.6))
    s = 0.95
    leaves = band(s, 1800, 9000) * swell(s, 0.78, 1.4) * (0.7 + 0.3 * np.sin(TAU * 13 * times(s) + 1.0))
    return add(x, 0.35, leaves, 0.75)


def rubble():
    x = stack((0.0, stone(0.42, 120, 1.0), 1.2), (0.0, band(0.8, 60, 380) * hit(0.8, 0.14), 0.7), (0.03, crumble(0.8, 15, lambda: stone(0.2, rand(210, 700)), 0.3), 0.8))
    return add(x, 0.3, glock(86, 0.6, 0.6), 0.25)


def regrow():
    """Bwoop! Something green pops up again."""
    s = 0.42
    x = tone(line(s, (0, 170), (0.55, 620), (0.75, 690), (1, 600)), (1.0, 0.3, 0.1)) * swell(s, 0.55)
    x = add(x, 0.05, band(0.4, 2200, 9000) * swell(0.4, 0.5), 0.45)
    return add(x, 0.34, glock(88, 0.5, 0.5), 0.35)


def clang():
    x = metal(0.9, rand(260, 330), 1.1, 0.9)
    return add(x, 0.0, 1.2 * np.sin(glide(0.2, 160, 80, 0.03)) * hit(0.2, 0.06), 0.8)


def craft():
    """Saw, tap, tap, ding."""
    s = 0.2
    saw = band(s, 1400, 6500) * swell(s, 0.6) * (0.45 + 0.55 * (np.sin(TAU * 58 * times(s)) > 0.0))
    x = stack((0.0, saw, 0.6), (0.21, wood(0.16, 250, 1.1), 0.8), (0.31, stack((0.0, wood(0.16, 285, 1.1), 1.0), (0.0, metal(0.2, 1500, 0.3, 0.5), 0.3)), 0.95))
    return add(add(x, 0.42, glock(84, 0.7), 0.4), 0.49, glock(91, 0.8), 0.45)


def trade():
    """Two people shaking on it: three happy notes and a handful of coins."""
    x = tune(lambda n: marimba(n, 0.6) + 0.35 * glock(n + 12, 0.6, 0.5), (0, 72, 0.7), (0.1, 76, 0.8), (0.2, 79, 0.9), (0.34, 84, 1.0))
    for at in (0.36, 0.43, 0.49, 0.57):
        x = add(x, at, modes(0.16, rand(3300, 4600), [(1, 1, 0.03), (1.6, 0.7, 0.022), (2.7, 0.4, 0.014)]), 0.14)
    return x


def snooze():
    """The alarm rings, gets slapped, and the day goes back to sleep."""
    x = np.zeros(count(0.42))
    for i in range(11):
        x = add(x, i * 0.036, modes(0.12, 1480 if i % 2 else 1760, [(1, 1, 0.03), (2.71, 0.5, 0.02), (5.1, 0.25, 0.01)]), 0.5)
    x = add(x, 0.41, stack((0.0, wood(0.24, 170, 1.2), 1.0), (0.0, snap(1500), 0.6)), 1.1)
    return add(x, 0.62, whistle(0.95, (0, 620), (0.18, 900), (0.45, 780), (1, 300)), 0.5)


def broken():
    """A tool gives up: crack, then the bits hit the ground."""
    x = stack((0.0, crack(), 1.5), (0.0, wood(0.26, 235, 1.6), 1.0), (0.025, crack(), 1.0))
    x = add(x, 0.09, tone(line(0.2, (0, 520), (1, 210)), (1.0, 0.3)) * swell(0.2, 0.1), 0.35)
    return add(x, 0.2, crumble(0.4, 5, lambda: wood(0.14, rand(330, 620), 0.8), 0.2), 0.55)


# ---------------------------------------------------------------------------- survivor
def puff_of(lo, hi, s, top=0.3):
    return band(s, lo, hi) * swell(s, top)


def step_grass():
    return stack((0.0, puff_of(1500, 6500, 0.075), 0.8), (0.045 * j(0.3), puff_of(2200, 8000, 0.07), 0.6), (0.0, band(0.08, 80, 300) * hit(0.08, 0.018), 0.9))


def step_wood():
    return stack((0.0, wood(0.16, rand(120, 165), 0.45), 1.0), (0.03, puff_of(1500, 5000, 0.04), 0.15))


def step_water():
    s = 0.3
    x = 1.2 * band(s, 700, 5500) * swell(s, 0.12, 1.6)
    return add(x, 0.03, bubbles(7, 0.24), 0.6)


def jump():
    s = 0.22
    return 0.8 * band(s, 500, 2600) * swell(s, 0.35) + 0.5 * tone(line(s, (0, 210), (1, 520)), (1, 0.15)) * swell(s, 0.3)


def land():
    s = 0.2
    return 1.5 * band(s, 70, 420) * hit(s, 0.035, 0.002) + 0.7 * band(s, 1200, 5000) * hit(s, 0.03, 0.002) + 0.7 * np.sin(glide(s, 130, 62, 0.03)) * hit(s, 0.05)


def hurt():
    s = 0.34
    x = 1.1 * np.sin(glide(s, 620 * j(), 210, 0.05)) * hit(s, 0.06, 0.0006)
    x += 1.6 * band(s, 500, 3200) * hit(s, 0.016, 0.0005) + 0.9 * np.sin(glide(s, 170, 60, 0.03)) * hit(s, 0.09)
    return add(sat(x, 1.6), 0.03, voice(line(0.2, (0, 235 * j()), (1, 150)), [(480, 110, 1.0), (900, 160, 0.6), (2500, 300, 0.15)]) * swell(0.2, 0.2), 0.28)


def heart():
    beat = lambda p, g: g * sat(np.sin(glide(0.2, 150 * p, 62 * p, 0.03)) * hit(0.2, 0.055, 0.004) + 0.5 * band(0.2, 120, 500) * hit(0.2, 0.02, 0.002), 3.0)
    return stack((0.0, beat(1.0, 0.8), 1.0), (0.19, beat(1.12, 1.0), 1.0))


def whistle(s, *f):
    t = times(s)
    y = tone(line(s, *f) * (1 + 0.018 * np.sin(TAU * 7.5 * t)), (1.0, 0.22, 0.06))
    return y * np.minimum(t / 0.03, 1) * np.minimum((s - t) / 0.04, 1) + 0.12 * band(s, 1500, 6000) * swell(s, 0.2)


def down():
    x = whistle(0.85, (0, 1250), (0.15, 1180), (1, 230))
    return stack((0.0, x, 0.6), (0.84, land(), 1.2), (0.84, wood(0.3, 210, 0.5), 0.8), (1.02, wood(0.2, 260, 0.4), 0.3))


def revive():
    x = stack((0.0, whistle(0.34, (0, 300), (1, 1150)), 0.5))
    for i, n in enumerate((72, 76, 79, 84, 88)):
        x = add(x, 0.26 + i * 0.065, glock(n + 12, 0.9), 0.42)
    return x


def swap():
    return stack((0.0, puff_of(700, 4000, 0.13, 0.4), 0.8), (0.085, snap(rand(1700, 2500)), 0.8), (0.115, snap(rand(1200, 1700)), 0.5))


def swing():
    s = 0.27
    return sweep_band(white(s), line(s, (0, 380), (0.5, 1750 * j()), (1, 420)), 1.8) * swell(s, 0.5, 1.4)


def whack():
    s = 0.4
    x = modes(s, 470 * j(), [(1, 1, 0.045), (2.35, 0.7, 0.03), (4.1, 0.4, 0.016)]) + 2.0 * band(s, 600, 6000) * hit(s, 0.012, 0.0003)
    x += 1.2 * np.sin(glide(s, 210, 58, 0.03)) * hit(s, 0.1)
    return add(sat(x, 2.0), 0.025, squelch(0.2, 300, 1400) * hit(0.2, 0.06), 0.5)


def bounce():
    s = 0.3
    t = times(s)
    return tone(240 * j() * (1 + 0.28 * np.sin(TAU * 17 * t) * np.exp(-t / 0.1)) * (1 + 0.4 * np.exp(-t / 0.02)), (1, 0.3, 0.12)) * hit(s, 0.09, 0.002) + 0.8 * band(s, 100, 700) * hit(s, 0.02)


def quack(p=1.0):
    s = 0.2
    f = line(s, (0, 300), (0.18, 345), (0.6, 300), (1, 215)) * p
    x = voice(f, [(950 * p, 170, 0.7), (1650 * p, 230, 1.0), (2900 * p, 330, 0.5)], 2.0) * (0.7 + 0.3 * np.sin(TAU * 62 * times(s)))
    return x * swell(s, 0.2, 0.5)


# ----------------------------------------------------------------------- menus and news
def tune(voice_of, *notes):
    x = np.zeros(1)
    for at, n, g in notes:
        x = add(x, at, voice_of(n), g)
    return x


def nope():
    f = lambda a: sat(voice(np.full(count(0.12), a), [(500, 260, 1.0), (1300, 350, 0.5)]) * swell(0.12, 0.15, 0.4), 1.4)
    return stack((0.0, f(155.0), 1.0), (0.14, f(116.0), 1.0))


def tick():
    return modes(0.05, 1900, [(1, 1, 0.006), (1.7, 0.5, 0.004)]) + 0.4 * band(0.05, 3000, 9000) * hit(0.05, 0.0015, 0.0002)


def click():
    return stack((0.0, wood(0.1, 420, 0.6), 0.8), (0.006, blip(620 * j(0.03), 1100, 0.05), 0.7))


def crate():
    x = stack((0.0, creak(0.12, 90, 190, 240), 0.5), (0.09, crumble(0.2, 7, crack, 0.08), 1.0), (0.1, wood(0.3, 150), 0.9))
    return add(x, 0.26, tune(lambda n: glock(n, 0.7, 0.7), (0, 79, 0.5), (0.07, 84, 0.5), (0.14, 88, 0.55)), 0.7)


def chest():
    x = stack((0.0, snap(1200), 0.8), (0.04, creak(0.4, 30, 70, 90), 0.7), (0.4, wood(0.25, 130), 0.6))
    for i, n in enumerate((67, 71, 74, 79, 83, 86, 91)):
        x = add(x, 0.36 + i * 0.055, glock(n + 5, 1.1), 0.4)
    for _ in range(9):
        x = add(x, rand(0.5, 1.0), glock(rand(98, 106), 0.25, 0.3), 0.18)
    return x


def coin(base=None):
    b = base or 83 + int(rand(0, 3))
    return stack((0.0, glock(b, 0.35, 0.45), 0.7), (0.07, glock(b + 5, 0.7, 0.8), 1.0))


def airdrop():
    s = 3.0
    t = times(s)
    f = line(s, (0, 92), (0.45, 90), (0.6, 82), (1, 78))
    ph = np.cumsum(f) / SR
    engine = sum(np.sin(TAU * ph * k + k) / k ** 0.7 for k in range(1, 9)) * (0.6 + 0.4 * np.sin(TAU * ph / 3.0))
    x = 0.32 * sat(engine, 0.8) * swell(s, 0.5) + 0.35 * band(s, 300, 2400) * swell(s, 0.5) * (0.5 + 0.5 * np.sin(TAU * ph / 3.0))
    return add(x, 0.05, tune(lambda n: glock(n, 0.9), (0, 76, 0.6), (0.16, 81, 0.6), (0.32, 85, 0.6), (0.64, 81, 0.5), (0.8, 85, 0.6)), 0.8)


def power_up():
    x = np.zeros(1)
    for i, n in enumerate((60, 62, 64, 67, 69, 72, 74, 76, 79, 81, 84)):
        x = add(x, i * 0.042, glock(n + 12, 0.8, 0.8), 0.35 + i * 0.03)
    return space(x, 0.6, 0.35, 900, 9000)


def power():
    x = np.zeros(1)
    for i, chord in enumerate(((60, 64, 67), (65, 69, 72), (67, 71, 74, 79))):
        for n in chord:
            x = add(x, i * 0.13, brass(n, 0.13 if i < 2 else 0.62), 0.3)
    x = add(x, 0.26, drum(43), 0.5)
    for i in range(12):
        x = add(x, 0.3 + i * 0.045, glock((84, 88, 91, 96)[i % 4] + 12 * (i // 6), 0.5, 0.5), 0.16)
    return space(x, 0.6, 0.3, 500, 7000)


def nuke():
    x = boom(1.7, 3.6)
    x = add(x, 0.0, whistle(0.0 + 0.4, (0, 1900), (1, 700)) * 0.0, 1.0)
    return space(add(x, 0.05, cymbal(3.0, 0.9), 0.35), 1.2, 0.4, 80, 1800)


def pick_health():
    s = 0.7
    warm = lambda n: tone(np.full(count(s), hz(n)), (1, 0.35, 0.1)) * hit(s, 0.2, 0.02)
    return stack((0.0, warm(69), 0.6), (0.1, warm(73), 0.6), (0.2, warm(76), 0.7), (0.2, glock(93, 0.8, 0.7), 0.3))


def pick_ammo():
    x = stack((0.0, snap(1500), 0.9), (0.055, snap(2100), 0.9))
    for i in range(4):
        x = add(x, 0.02 + i * 0.035 * j(0.3), metal(0.2, rand(1900, 2700), 0.25, 0.3), 0.4)
    return add(x, 0.14, blip(520, 900, 0.07), 0.5)


def buy():
    x = stack((0.0, snap(900), 1.0), (0.05, snap(1300), 0.8), (0.085, metal(0.2, 700, 0.3), 0.5))
    ding = lambda f: modes(1.1, f, [(1, 1, 0.3), (2.0, 0.5, 0.2), (3.01, 0.35, 0.12), (4.2, 0.2, 0.07)])
    x = add(add(x, 0.15, ding(2093), 0.55), 0.158, ding(2637), 0.45)
    for _ in range(7):
        x = add(x, rand(0.22, 0.55), glock(rand(100, 108), 0.2, 0.25), 0.14)
    return x


def shop():
    return space(tune(lambda n: glock(n, 1.1, 0.9), (0, 88, 0.8), (0.17, 84, 0.8)), 0.5, 0.25, 900, 8000)


def bird(f=None):
    """Two or three quick whistled notes."""
    f = f or rand(2600, 4300)
    x = np.zeros(1)
    at = 0.0
    for _ in range(int(rand(2, 5))):
        s = rand(0.05, 0.11)
        a, b = f * j(0.14), f * j(0.2)
        x = add(x, at, tone(line(s, (0, a), (0.5, b), (1, a * j(0.1))), (1, 0.08)) * swell(s, 0.3), 1.0)
        at += s + rand(0.015, 0.05)
    return x


def day():
    x = tune(lambda n: marimba(n, 0.6), (0, 72, 0.7), (0.13, 76, 0.7), (0.26, 79, 0.75), (0.39, 84, 0.9), (0.65, 79, 0.6), (0.78, 84, 1.0), (0.78, 76, 0.5))
    x = add(x, 0.78, glock(96, 1.2), 0.25)
    for at in (0.2, 0.62, 1.1, 1.35):
        x = add(x, at, bird(), 0.16)
    return space(x, 0.6, 0.25, 500, 7000)


def howl(s=1.9, p=1.0):
    t = times(s)
    f = line(s, (0, 300), (0.18, 560), (0.3, 640), (0.62, 655), (0.85, 560), (1, 400)) * p * (1 + 0.011 * np.sin(TAU * 5.2 * t))
    return tone(f, (1, 0.42, 0.16, 0.05)) * swell(s, 0.32, 0.8) + 0.05 * band(s, 500, 1800) * swell(s, 0.4)


def wave_call():
    b = lambda: modes(2.6, 174, [(0.5, 0.6, 1.1), (1, 1, 0.9), (1.19, 0.7, 0.8), (1.5, 0.5, 0.6), (2, 0.7, 0.5), (2.51, 0.4, 0.35), (3.01, 0.35, 0.25), (4.1, 0.25, 0.15)]) + 0.8 * band(2.6, 500, 3000) * hit(2.6, 0.01)
    x = stack((0.0, b(), 0.6), (0.0, drum(33), 0.7), (0.75, b(), 0.42), (0.55, howl(), 0.5), (1.15, howl(1.6, 0.83), 0.22))
    return space(x, 1.5, 0.55, 200, 3000)


def win():
    x = np.zeros(1)
    for at, s, chord in ((0, 0.13, (67, 72)), (0.15, 0.13, (67, 72)), (0.3, 0.13, (67, 72)), (0.45, 0.3, (72, 76, 79)), (0.78, 0.17, (69, 74, 77)), (0.97, 0.95, (72, 76, 79, 84))):
        for n in chord:
            x = add(x, at, brass(n, s, 1.2), 0.3)
    x = add(add(add(x, 0.45, drum(36), 0.6), 0.97, drum(36), 0.9), 0.97, cymbal(1.8), 0.3)
    return space(x, 0.8, 0.35, 300, 6000)


def combo():
    x = np.zeros(1)
    for at, s, chord in ((0, 0.09, (72, 76)), (0.1, 0.09, (74, 77)), (0.2, 0.42, (76, 79, 84))):
        for n in chord:
            x = add(x, at, brass(n, s, 1.3), 0.3)
    return space(add(add(x, 0.2, cymbal(0.9, 0.2), 0.3), 0.2, drum(43, 0.5), 0.6), 0.5, 0.3, 500, 7000)


def build_mode():
    return stack((0.0, hammer(), 0.6), (0.1, blip(480, 760, 0.06), 0.5), (0.17, blip(720, 1180, 0.07), 0.6))


def effects():
    # guns
    takes("pistol", 4, lambda: gun(0.36, 600, 5200, 0.026, 420, 100, 0.05, 0.10, 0.28, pop=0.7), -13)
    takes("revolver", 3, lambda: gun(0.75, 350, 4200, 0.05, 260, 52, 0.12, 0.2, 0.36, clank=0.12, drive=2.8, echo=((0.17, 0.16),)), -10.5)
    takes("smg", 5, lambda: gun(0.2, 800, 6000, 0.017, 380, 120, 0.035, 0.06, 0.22, pop=0.35), -14)
    takes("shotgun", 3, lambda: gun(1.0, 220, 4500, 0.085, 190, 40, 0.18, 0.26, 0.42, drive=3.2, echo=((0.21, 0.2),)), -9.5)
    takes("rifle", 5, lambda: gun(0.36, 500, 6000, 0.026, 300, 75, 0.06, 0.11, 0.3, drive=2.6), -13)
    takes("sniper", 2, lambda: gun(1.9, 400, 7000, 0.045, 260, 45, 0.15, 0.3, 0.4, crack=1.3, drive=3.0, echo=((0.26, 0.3), (0.52, 0.18), (0.86, 0.1))), -10)
    takes("minigun", 5, lambda: gun(0.17, 450, 4800, 0.015, 280, 85, 0.034, 0.05, 0.24, drive=2.6), -15)
    takes("turret", 4, lambda: gun(0.22, 900, 6500, 0.014, 560, 190, 0.03, 0.06, 0.2, pop=1.0), -15)
    takes("launcher", 2, launcher, -11.5)
    takes("zapper", 3, zapper, -13)
    takes("flamer_puff", 3, lambda: flamer(0.34, False), -16, (0.01, 0.05))
    for name, make, loud in (("flamer", lambda: flamer(2.6, True), -15), ("spin", spin, -16)):
        if wanted(name):
            kit.seed(zlib.crc32(name.encode()))
            save(name, level(make(), loud), True)
    # booms and slime
    takes("boom", 3, boom, -8.5)
    takes("nuke", 1, nuke, -7.5, (0.001, 0.4))
    takes("burst", 3, lambda: stack((0.0, boom(0.55, 0.9), 0.8), (0.015, splat(0.6, 1.3), 1.0)), -10)
    takes("slam", 2, slam, -9)
    takes("splat", 5, splat, -14)
    takes("squish", 6, squish, -17)
    takes("headshot", 5, headshot, -11.5)
    takes("limb", 4, limb, -13)
    takes("spit", 3, spit, -14)
    takes("rise", 4, rise, -16)
    takes("flesh", 7, flesh, -12.5)
    takes("sizzle", 4, sizzle, -18)
    takes("impact", 5, impact, -17)
    takes("ricochet", 4, ricochet, -18)
    takes("casing", 5, lambda: casing(rand(3600, 4700), 1.0), -21)
    takes("shell_drop", 3, lambda: casing(rand(900, 1200), 0.6), -21)
    takes("shuffle", 6, shuffle, -20)
    takes("stomp", 4, stomp, -12)
    takes("clock", 2, lambda: modes(0.09, 1150, [(1, 1, 0.016), (2.6, 0.5, 0.008)]) + 0.5 * band(0.09, 2500, 8000) * hit(0.09, 0.002, 0.0002), -15)
    takes("combo", 1, combo, -13, (0.001, 0.12))
    takes("fuse", 1, lambda: tone(line(0.05, (0, 1450), (1, 1700)), (1, 0.3)) * swell(0.05, 0.15), -17)
    # building
    takes("thump_wood", 5, lambda: wood(0.28, rand(120, 175), 1.0), -13)
    takes("thump_stone", 4, lambda: stone(0.28, rand(200, 260)), -14)
    takes("thump_metal", 4, lambda: metal(0.55, rand(190, 260), 0.8), -14.5)
    takes("break_wood", 4, lambda: stack((0.0, wood(0.35, 110, 1.4), 1.0), (0.0, crumble(0.5, 16, crack), 0.9), (0.16, crumble(0.5, 5, lambda: wood(0.2, rand(170, 340), 0.9), 0.3), 0.5)), -11)
    takes("break_stone", 3, lambda: stack((0.0, stone(0.4, 130), 1.2), (0.0, crumble(0.9, 24, lambda: stone(0.2, rand(180, 620)), 0.35), 0.8), (0.0, band(0.9, 60, 400) * hit(0.9, 0.2), 0.7)), -11)
    takes("break_metal", 3, lambda: stack((0.0, metal(0.9, 170, 1.2), 1.0), (0.0, crumble(0.9, 8, lambda: metal(0.4, rand(240, 700), 0.6), 0.4), 0.55), (0.0, band(0.5, 80, 500) * hit(0.5, 0.07), 0.9)), -12)
    takes("build_wood", 3, lambda: put_down(lambda: wood(0.22, rand(180, 220)), 520), -14)
    takes("build_stone", 3, lambda: put_down(lambda: stone(0.24, rand(260, 330)), 460), -14)
    takes("build_metal", 3, lambda: put_down(lambda: metal(0.4, rand(420, 520), 0.5), 580), -15)
    takes("door_open", 2, door_open, -17)
    takes("door_shut", 2, door_shut, -14)
    takes("plank_on", 3, plank_on, -14)
    takes("plank_off", 3, plank_off, -14)
    takes("hammer", 4, hammer, -15)
    takes("scrap", 2, scrap, -15)
    takes("build_mode", 1, build_mode, -15)
    # gathering, crafting and trading
    takes("chop", 5, chop, -12.5)
    takes("mine", 5, mine, -13)
    takes("timber", 2, timber, -13.5, (0.002, 0.06))
    takes("rubble", 3, rubble, -11.5, (0.0008, 0.06))
    takes("regrow", 1, regrow, -16, (0.002, 0.08))
    takes("clang", 3, clang, -14, (0.0008, 0.06))
    takes("craft", 2, craft, -14, (0.002, 0.1))
    takes("trade", 1, trade, -14, (0.001, 0.12))
    takes("snooze", 1, snooze, -14, (0.001, 0.1))
    takes("snap", 2, broken, -11.5, (0.0008, 0.05))
    # survivor
    takes("step_grass", 6, step_grass, -18)
    takes("step_wood", 5, step_wood, -16)
    takes("step_water", 5, step_water, -17)
    takes("jump", 2, jump, -17)
    takes("land", 3, land, -15)
    takes("hurt", 4, hurt, -12)
    takes("heart", 1, heart, -13)
    takes("down", 1, down, -13)
    takes("revive", 1, revive, -14, (0.001, 0.1))
    takes("swap", 3, swap, -17)
    takes("empty", 2, lambda: stack((0.0, snap(1900), 1.0), (0.03, snap(1300), 0.5)), -19)
    takes("swing", 4, swing, -14)
    takes("whack", 4, whack, -10.5)
    takes("bounce", 3, bounce, -15)
    takes("hit", 3, lambda: stack((0.0, tick(), 1.0), (0.0, blip(1500, 1050, 0.035), 0.5)), -17)
    takes("kill", 2, lambda: stack((0.0, blip(520, 840, 0.05), 0.8), (0.05, glock(88, 0.3, 0.4), 0.7)), -16)
    # menus, shopping and news
    takes("nope", 1, nope, -16)
    takes("tick", 1, tick, -14)
    takes("click", 2, click, -13)
    takes("crate", 2, crate, -14, (0.001, 0.08))
    takes("chest", 1, chest, -14, (0.001, 0.1))
    takes("airdrop", 1, airdrop, -14, (0.02, 0.2))
    takes("power_up", 1, power_up, -15, (0.001, 0.15))
    takes("power", 1, power, -13, (0.001, 0.15))
    takes("pick_ammo", 2, pick_ammo, -15)
    takes("pick_health", 1, pick_health, -15, (0.001, 0.08))
    takes("pick_coin", 3, coin, -15, (0.001, 0.06))
    takes("quack", 3, lambda: stack((0.0, quack(j(0.05)), 1.0), (0.24, quack(0.94), 0.8)), -14)
    takes("buy", 1, buy, -14, (0.001, 0.1))
    takes("shop", 1, shop, -15, (0.001, 0.12))
    takes("join", 1, lambda: tune(lambda n: glock(n, 0.9), (0, 79, 0.7), (0.1, 84, 0.7), (0.2, 88, 0.8)), -15, (0.001, 0.1))
    takes("day", 1, day, -14, (0.001, 0.15))
    takes("wave", 1, wave_call, -11, (0.002, 0.4))
    takes("win", 1, win, -12, (0.001, 0.2))


# ----------------------------------------------------------------------- the island itself
def stereo_loop(name, left, right, loud):
    if not wanted(name):
        return
    x = np.stack([left, right], 1)
    x *= 10.0 ** ((loud - max(loudness(left), loudness(right))) / 20.0)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "3", str(OUT / (name + ".ogg"))],
        input=x.astype("<f4").tobytes(), check=True)
    report.append((name, len(x) / SR, loudness(x[:, 0]), np.abs(x).max()))


def scatter(s, sounds):
    """Places sounds left to right on a loop: (time, sound, gain, side -1..1)."""
    l, r = np.zeros(count(s)), np.zeros(count(s))
    for at, x, g, side in sounds:
        a = (side + 1.0) * np.pi / 4.0
        ring(l, at, x, g * np.cos(a))
        ring(r, at, x, g * np.sin(a))
    return l, r


def gull():
    s = rand(0.28, 0.42)
    x = voice(line(s, (0, 900), (0.2, 1180), (1, 760)) * j(0.05), [(1900, 500, 1.0), (3300, 700, 0.6)], 1.5) * swell(s, 0.2, 0.7)
    return x


def cricket(f, chirps, gap):
    s = 0.017
    one = np.sin(TAU * f * times(s)) * swell(s, 0.35)
    x = np.zeros(1)
    for i in range(chirps):
        x = add(x, i * gap, one, 0.7 + 0.3 * np.sin(np.pi * (i + 0.5) / chirps))
    return x


def owl():
    hoo = lambda s, p: tone(line(s, (0, 330 * p), (0.3, 385 * p), (1, 345 * p)), (1, 0.12)) * swell(s, 0.35)
    return stack((0.0, hoo(0.2, 1.0), 0.8), (0.32, hoo(0.14, 1.03), 0.6), (0.52, hoo(0.46, 0.97), 1.0))


def ambience():
    # Waves rolling in: a slow tide on each side, not quite together.
    kit.seed(90)
    s = 16.0
    t = times(s) / s
    side = []
    for shift in (0.0, 0.09):
        tide = (0.5 + 0.5 * np.sin(TAU * (3 * t + shift))) ** 2 * 0.75 + (0.5 + 0.5 * np.sin(TAU * (5 * t + shift * 2 + 0.4))) ** 3 * 0.4
        side.append(loop_noise(s, hump(90, 700, 1.4)) * (0.35 + tide) + loop_noise(s, hump(1200, 5200, 1.2)) * tide * 0.55)
    stereo_loop("amb_sea", side[0], side[1], -20.0)
    # Campfires.
    kit.seed(93)
    s = 7.0
    ears = []
    for _ in range(2):
        x = 0.5 * loop_noise(s, hump(90, 500, 1.5)) * (0.4 + 0.6 * loop_wobble(s, 5, 24)) + 0.12 * loop_noise(s, hump(2500, 8000)) * loop_wobble(s, 6, 30)
        ears.append(x)
    for _ in range(95):
        at, g, side_ = rand(0, s), rand() ** 3 * 1.6 + 0.1, rand(0.2, 0.8)
        pop = band(0.03, rand(700, 2500), rand(4000, 10000)) * hit(0.03, rand(0.001, 0.005), 0.0002)
        ring(ears[0], at, pop, g * side_)
        ring(ears[1], at, pop, g * (1 - side_))
    stereo_loop("amb_fire", ears[0], ears[1], -20.0)
    # Daytime: a breeze in the palms, birds and the odd gull.
    kit.seed(91)
    s = 24.0
    songs = []
    for _ in range(11):
        f, at, side_, g = rand(2500, 4400), rand(0, s), rand(-0.9, 0.9), rand(0.25, 0.8)
        for k in range(int(rand(1, 4))):
            songs.append((at + k * rand(0.45, 0.8), bird(f), g, side_))
    for at, side_ in ((5.0, -0.7), (16.5, 0.6)):
        for k in range(3):
            songs.append((at + k * 0.52, gull(), 0.5 - k * 0.1, side_))
    l, r = scatter(s, songs)
    for ear, x in enumerate((l, r)):
        x += 0.42 * loop_noise(s, hump(250, 900, 1.5)) * loop_wobble(s, 2, 7) + 0.16 * loop_noise(s, hump(2500, 6500)) * loop_wobble(s, 3, 10)
    stereo_loop("amb_day", l, r, -23.0)
    # Night: crickets keep time, an owl keeps watch.
    kit.seed(92)
    s = 20.0
    songs = []
    for f, every, chirps, gap, side_, g in ((4150, 0.8, 4, 0.03, -0.6, 0.6), (4620, 1.0, 3, 0.034, 0.7, 0.5), (3850, 1.25, 5, 0.028, 0.1, 0.35), (5100, 2.0, 9, 0.022, -0.2, 0.22)):
        for k in range(int(round(s / every))):
            if rand() < 0.9:
                songs.append((k * every + rand(0, 0.03), cricket(f, chirps, gap), g, side_))
    songs += [(6.5, owl(), 0.8, -0.8), (15.2, owl(), 0.5, 0.8)]
    l, r = scatter(s, songs)
    for x in (l, r):
        x += 0.5 * loop_noise(s, hump(120, 480, 1.5)) * (0.2 + 0.8 * loop_wobble(s, 1, 5))
    stereo_loop("amb_night", l, r, -23.0)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = {"voices": lambda: (voices(), reloads()), "music": music, "effects": effects, "ambience": ambience}
    for n in [a for a in sys.argv[1:] if a in jobs] or list(jobs):
        jobs[n]()
    for n, s, l, p in report:
        print(f"{n:18s} {s:6.2f}s  loud {l:6.1f} dB  peak {p:.2f}")
    print(len(report), "files")
