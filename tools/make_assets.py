"""Generates the recoloured scenery textures and every sound effect used by the game.
Run from the project root:  python3 tools/make_assets.py   (needs numpy, pillow, ffmpeg)"""
import subprocess, wave, os
import numpy as np
from PIL import Image

def ramp(cell, r, strength=1.0):
    h, w, _ = cell.shape
    t = np.linspace(0, 1, h)
    a = np.array([[np.interp(x, [0, .5, 1], [c[i] for c in r]) for i in range(3)] for x in t])
    return cell * (1 - strength) + np.repeat(a[:, None, :], w, 1) * strength


# scenery atlas for the snow and desert maps
im = np.asarray(Image.open("assets/nature/hexagons_medieval.png").convert("RGB")).astype(float)
ch, cw = im.shape[0] // 4, im.shape[1] // 8
for name, green, stone in (("snow", [(250, 252, 255), (196, 214, 232), (120, 148, 170)], None),
                           ("sand", [(196, 178, 96), (150, 128, 58), (92, 74, 34)], [(236, 200, 148), (200, 156, 104), (132, 92, 58)])):
    o = im.copy()
    for cx, cy in [(4, 1), (0, 2), (1, 2), (3, 3)]:
        sl = np.s_[cy * ch:(cy + 1) * ch, cx * cw:(cx + 1) * cw]
        o[sl] = ramp(o[sl], green, .8)
    if stone:
        for cx, cy in [(2, 0), (3, 0), (6, 1), (7, 1), (2, 2)]:
            sl = np.s_[cy * ch:(cy + 1) * ch, cx * cw:(cx + 1) * cw]
            o[sl] = ramp(o[sl], stone, .8)
    Image.fromarray(o.clip(0, 255).astype("u1")).save(f"assets/nature/scenery_{name}.png")

SR = 44100
rng = np.random.default_rng(7)


def t_(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def env(d, a, k): t = t_(d); return np.minimum(t / a, 1) * np.exp(-t * k)


def band(x, lo, hi):
    f = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f * (1 / (1 + (lo / np.maximum(q, 1)) ** 4)) * (1 / (1 + (q / hi) ** 4)), len(x))


def save(name, x, vol=.85):
    x = np.asarray(x); x = x / (np.abs(x).max() + 1e-9) * vol
    n = min(200, len(x) // 4); x[-n:] *= np.linspace(1, 0, n)
    with wave.open(f"assets/audio/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())


def add(*xs):
    o = np.zeros(max(map(len, xs)))
    for x in xs: o[:len(x)] += x
    return o


def swept(d, f0, f1, k, a=.002): t = t_(d); f = f1 + (f0 - f1) * np.exp(-t * 30); return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(d, a, k)
def metal(d, base, k):
    t = t_(d); return sum(np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6)) * np.exp(-t * k * (1 + i * .35)) / (1 + i * .3) for i, r in enumerate([1, 1.48, 2.09, 2.76, 3.61, 4.4, 5.43]))
def whoosh(d, lo, hi): t = t_(d); return band(noise(d), lo, hi) * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 2.2


save("swing_light", whoosh(.24, 700, 3200), .5)
save("swing_heavy", whoosh(.42, 250, 1500), .7)
save("swing_fist", whoosh(.18, 350, 1400), .4)
for i in range(3):
    save(f"punch{i+1}", add(swept(.2, 210 - 20 * i, 60, 22), band(noise(.07), 300, 2600) * env(.07, .001, 60) * 1.3))
    save(f"slash{i+1}", add(band(noise(.2), 1200, 6500) * env(.2, .002, 24), swept(.2, 170, 65, 24) * .8, metal(.25, 1700 + 160 * i, 28) * .08))
    save(f"clang{i+1}", add(metal(.8, 640 + 90 * i, 8), band(noise(.05), 2000, 9000) * env(.05, .001, 80) * 2), .7)
    save(f"step{i+1}", band(noise(.11), 120, 750 + 120 * i) * env(.11, .004, 42), .5)
    save(f"shield{i+1}", add(swept(.28, 230 + 25 * i, 100, 16), metal(.35, 330 + 30 * i, 16) * .25, band(noise(.06), 400, 3000) * env(.06, .001, 60)))
save("bow", add(swept(.35, 320, 95, 14), band(noise(.05), 500, 4000) * env(.05, .001, 70), whoosh(.3, 900, 4200) * .35), .7)
save("arrow_hit", add(swept(.16, 260, 80, 30), band(noise(.05), 600, 3500) * env(.05, .001, 80) * .8), .7)
save("heal", add(*[np.concatenate([np.zeros(int(SR * .09 * i)), np.sin(2 * np.pi * f * t_(.7)) * env(.7, .01, 6)]) for i, f in enumerate((523.3, 659.3, 784, 1046.5))]), .45)
save("parry", add(metal(1.3, 1250, 4.5), metal(1.0, 1890, 6) * .5, band(noise(.04), 3000, 12000) * env(.04, .001, 90) * 2), .75)
save("guardbreak", add(swept(.5, 180, 45, 9), band(noise(.4), 200, 3200) * env(.4, .001, 12)))
save("death", add(swept(.6, 150, 40, 8), band(noise(.35), 80, 700) * env(.35, .004, 10)))
save("pickup", add(metal(.35, 980, 12) * .5, whoosh(.2, 900, 4000)), .5)
save("click", add(swept(.06, 900, 600, 70)), .35)
t = t_(.12); save("hitmark", np.sin(2 * np.pi * 1500 * t) * np.exp(-t * 50) + np.sin(2 * np.pi * 2250 * t) * np.exp(-t * 60) * .5, .4)
save("jump", whoosh(.16, 250, 900), .3)
save("dodge", whoosh(.3, 200, 1200), .45)


def horn(f, d):
    t = t_(d); v = f * (1 + .004 * np.sin(2 * np.pi * 5 * t)); p = 2 * np.pi * np.cumsum(v) / SR
    e = np.minimum(t / .12, 1) * np.minimum((d - t) / .3, 1).clip(0)
    return sum(np.sin(p * k) / k ** 1.1 for k in range(1, 9)) * e


save("horn_start", np.concatenate([horn(146.8, .5), horn(220, 1.4)]), .6)
save("horn_win", np.concatenate([horn(196, .3), horn(246.9, .3), horn(293.7, .3), horn(392, 1.5)]), .6)
save("horn_lose", np.concatenate([horn(196, .5), horn(174.6, .5), horn(146.8, 1.6)]), .55)
save("capture", np.concatenate([horn(293.7, .18), horn(440, .6)]), .5)

# Looping war-drum music, 96 bpm, 8 bars.
beat = 60 / 96; L = int(SR * beat * 32); mus = np.zeros(L)


def put(x, at, g):
    i = np.arange(len(x)) + int(at * beat * SR); np.add.at(mus, i % L, x * g)


low = lambda: add(swept(.9, 110, 48, 5), band(noise(.08), 100, 900) * env(.08, .001, 40) * .5)
mid = lambda: add(swept(.35, 230, 110, 13), band(noise(.05), 300, 2500) * env(.05, .001, 60) * .5)
for bar in range(8):
    b = bar * 4
    for q, g in [(0, 1), (1.5, .6), (2, .9), (3.5, .5)]: put(low(), b + q, g)
    for q, g in [(.5, .25), (1, .4), (2.5, .3), (2.75, .2), (3, .45)]: put(mid(), b + q, g)
    if bar % 4 == 3:
        for q in np.arange(2, 4, .25): put(mid(), b + q, .2 + .12 * (q - 2))
for i, (r, f) in enumerate([(73.4, 110), (73.4, 116.5), (65.4, 98), (73.4, 110)]):
    d = beat * 8 + .8; t = t_(d); e = np.minimum(t / .8, 1) * np.minimum((d - t) / .8, 1)
    put(sum(np.sin(2 * np.pi * fr * m * t + rng.uniform(0, 6)) * w for fr in (r, f, r * 1.003) for m, w in ((1, 1), (2, .5), (3, .25), (4, .1))) * e, i * 8, .11)
save("music", np.tanh(mus * .8), .7)
wind = band(noise(12), 120, 650); lf = np.sin(2 * np.pi * np.arange(len(wind)) / len(wind) * 2) * .3 + .7
save("wind", wind * lf, .5)
for n in ("music", "wind"):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f"assets/audio/{n}.wav", "-q:a", "4", f"assets/audio/{n}.ogg"], check=True)
    os.remove(f"assets/audio/{n}.wav")
