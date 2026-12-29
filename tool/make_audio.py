"""Builds assets/sfx: soft wooden and glass mallets in one small room, all in one key,
so a tap, a turn and a win belong together. Needs numpy and ffmpeg.

python tool/make_audio.py assets/sfx
"""
import os, subprocess, sys
import numpy as np

out = sys.argv[1]
SR = 44100
rng = np.random.default_rng(5)
NOTE = {n: 440 * 2 ** ((i - 9) / 12) for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def hz(name): return NOTE[name[:-1]] * 2.0 ** (int(name[-1]) - 4)
def t(d): return np.arange(int(SR * d)) / SR


def soften(y, attack=.003):
    """No clicks: every sound fades in and out."""
    a, r = int(SR * attack), min(len(y) // 4, int(SR * .03))
    y[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    y[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return y


def low(y, cut):
    """Gentle low-pass, done on the spectrum so nothing rings."""
    f = np.fft.rfftfreq(len(y), 1 / SR)
    return np.fft.irfft(np.fft.rfft(y) / (1 + (f / cut) ** 4) ** .5, len(y))


def bar(f, d=.9, soft=.5, glass=0.):
    """A marimba bar. Harder hits and glass add the upper partials."""
    x, y = t(d), 0
    for ratio, amp, life in ((1, 1, 1), (3.98, .22 * soft, .28), (9.6, .05 * soft, .10), (2, .25 * glass, .7), (5.4, .10 * glass, .4)):
        if f * ratio < 9000: y = y + amp * np.sin(2 * np.pi * f * ratio * x) * np.exp(-x / (d * .24 * life * (440 / f) ** .3))
    return soften(y)


def tock(f, d=.07, fall=.72, life=.014):
    x = t(d); p = f * (fall + (1 - fall) * np.exp(-x * 70))
    return soften(np.sin(2 * np.pi * np.cumsum(p) / SR) * np.exp(-x / life), .0015)


def air(d, lo, hi, rise=.4):
    """Breath of filtered noise that swells and goes."""
    x = t(d); y = low(rng.normal(size=len(x)), hi) - low(rng.normal(size=len(x)), lo) * .3
    k = np.clip(x / (d * rise), 0, 1) * np.clip((d - x) / (d * (1 - rise)), 0, 1)
    return y / np.abs(y).max() * np.sin(k * np.pi / 2) ** 2


def pad(notes, d):
    x = t(d); y = sum(np.sin(2 * np.pi * hz(n) * (1 + c) * x + i) for i, n in enumerate(notes) for c in (-.0012, .0012))
    return y / len(notes) * np.sin(np.clip(x / d, 0, 1) * np.pi) ** 1.5


def wah(f, d, drop=0.):
    """A muted trombone, sad about something."""
    x = t(d); p = f * (1 - drop * x / d) * (1 + .012 * np.sin(2 * np.pi * 5.5 * x) * np.clip(x * 4, 0, 1))
    ph = 2 * np.pi * np.cumsum(p) / SR; mute = .35 + .65 * np.sin(np.clip(x / d, 0, 1) * np.pi)
    y = sum(np.sin(k * ph) / k * mute ** (k * .55) for k in range(1, 9))
    return soften(y * np.exp(-x / (d * 1.6)), .03)


def boing(d=.75):
    """A spring let go."""
    x = t(d); wob = np.sin(2 * np.pi * (15 - 6 * x / d) * x) * np.exp(-x * 3)
    return soften(np.sin(2 * np.pi * np.cumsum(210 + 260 * x / d + 120 * wob) / SR) * np.exp(-x * 4.5), .004)


def slide(a, b, d):
    """A slide whistle on its way down, trembling a little."""
    x = t(d); p = a * (b / a) ** (x / d) * (1 + .05 * np.sin(2 * np.pi * 9 * x))
    return soften((np.sin(2 * np.pi * np.cumsum(p) / SR) + .18 * np.sin(4 * np.pi * np.cumsum(p) / SR)) * np.sin(np.clip(x / d, 0, 1) * np.pi) ** .5, .02)


def drop(f, d=.075):
    """One bubble: a short tone that jumps up."""
    x = t(d)
    return soften(np.sin(2 * np.pi * np.cumsum(f * (1 + 1.1 * x / d)) / SR) * np.exp(-x * 34), .003)


def mix(*parts):
    z = np.zeros(max(int(SR * at) + len(y) for at, y in parts))
    for at, y in parts: i = int(SR * at); z[i:i + len(y)] += y
    return z


def room(y, wet=.18, size=.5):
    """Stereo tail: two different decaying noises, dark at the end."""
    n = int(SR * size); x = np.arange(n) / SR; total = len(y) + n; f = 2 ** int(np.ceil(np.log2(total)))
    side = []
    for _ in range(2):
        ir = low(rng.normal(size=n) * np.exp(-x / (size * .2)), 3200); ir[: int(SR * .008)] = 0; ir /= np.sqrt((ir ** 2).sum())
        tail = np.fft.irfft(np.fft.rfft(y, f) * np.fft.rfft(ir, f), f)[:total]
        side.append(np.pad(y, (0, n)) + wet * tail)
    return np.stack(side, 1)


def run(notes, step, d=.9, **k): return mix(*[(i * step, bar(hz(n), d, **k)) for i, n in enumerate(notes)])


SFX = {  # sound, loudness, reverb, room size
    "intro": (mix((0, air(.75, 300, 1500, .6) * .10), (0, pad(["D3", "A3", "F#4"], 2.6) * .20),
                  (.16, bar(hz("D4"), 1.0) * .7), (.30, bar(hz("F#4"), 1.0) * .7), (.44, bar(hz("A4"), 1.1) * .75),
                  (.58, bar(hz("D5"), 1.2, glass=.5) * .8), (.86, bar(hz("A5"), 1.6, .3, .8) * .5), (.88, bar(hz("F#5"), 1.6, .3, .8) * .4)), .75, .35, 1.1),
    "tap": (tock(620), .26, .06, .15),
    "pop": (tock(430, .11, 1.7, .026), .36, .10, .2),
    "place": (mix((0, tock(250, .14, .7, .035)), (0, bar(hz("A5"), .35, .2) * .16)), .52, .12, .25),
    "tick": (tock(1050, .045, .85, .007), .20, .05, .12),
    "send": (mix((0, air(.16, 900, 3200) * .22), (.03, tock(520, .10, 1.6, .026))), .34, .12, .25),
    "receive": (mix((0, bar(hz("A5"), .4, .2, .3) * .6), (.085, bar(hz("D6"), .6, .2, .4) * .6)), .42, .2, .4),
    "turn": (mix((0, bar(hz("A4"), .6)), (.10, bar(hz("D5"), .9, .5, .3))), .60, .2, .45),
    "join": (run(["D4", "F#4", "A4", "D5"], .075, .9, glass=.2), .62, .22, .5),
    "leave": (run(["A4", "F#4", "D4"], .10, .7, soft=.2), .48, .22, .5),
    "error": (mix((0, bar(hz("F3"), .30, .2)), (.11, bar(hz("E3"), .42, .2))), .55, .10, .25),
    "win": (mix((0, run(["D4", "F#4", "A4", "D5", "F#5", "A5"], .085, 1.1, glass=.3)), (.54, bar(hz("D6"), 1.6, .3, .8) * .7), (.54, bar(hz("A5"), 1.6, .3, .8) * .5),
                (.50, pad(["D3", "A3", "D4", "F#4"], 1.9) * .30)), .78, .3, .9),
    "lose": (mix((0, bar(hz("A4"), .7, .2)), (.17, bar(hz("G4"), .7, .2)), (.34, bar(hz("F4"), .8, .2)), (.54, bar(hz("D4"), 1.5, .2)), (.5, pad(["D3", "F3"], 1.5) * .18)), .58, .28, .8),
    "draw": (mix((0, bar(hz("F#4"), .7, .3)), (.15, bar(hz("F#4"), .9, .3)), (.15, bar(hz("B4"), .9, .2) * .5)), .55, .22, .5),
    "boing": (boing(), .50, .12, .3),
    "trombone": (mix((0, wah(hz("D4"), .34)), (.36, wah(hz("C#4"), .34)), (.72, wah(hz("C4"), .34)), (1.08, wah(hz("B3"), 1.1, .06))), .55, .22, .6),
    "roll": (mix(*[(i * .055 + .0012 * i * i, tock(260 + 26 * i, .09, .75, .022) * (.45 + .06 * i)) for i in range(9)]), .50, .14, .3),
    # Ludo. A die in a wooden cup, thrown, bouncing out; its last knock comes at .82 s, when the picture lands.
    "dice": (mix(*[(at, tock(f, .06, .8, .011) * g) for at, f, g in ((0, 900, .30), (.045, 1180, .35), (.085, 840, .32), (.13, 1240, .38), (.17, 960, .30))],
                 (.42, tock(330, .12, .7, .028)), (.42, tock(1300, .04, .8, .008) * .4), (.66, tock(360, .10, .7, .022) * .62), (.66, tock(1380, .04, .8, .007) * .25),
                 (.82, tock(300, .12, .7, .026) * .5)), .56, .13, .3),
    # One note higher with every square walked.
    **{f"hop{i + 1}": (mix((0, bar(hz(n), .32, .3)), (0, tock(420, .06, .7, .012) * .35)), .34, .10, .22) for i, n in enumerate("D4 E4 F#4 A4 B4 D5".split())},
    "out": (mix((0, tock(300, .10, 1.9, .03) * .7), (.09, bar(hz("D5"), .6, .3, .4) * .6), (.17, bar(hz("A5"), .9, .3, .6) * .6)), .50, .18, .4),
    "cut": (mix((0, tock(170, .20, .55, .05)), (0, air(.10, 500, 4200, .1) * .5), (.10, air(.42, 500, 2600, .3) * .22), (.12, boing(.5) * .45)), .66, .16, .4),
    "star": (mix((0, bar(hz("A5"), .7, .2, .9) * .6), (.07, bar(hz("D6"), .8, .2, .9) * .6), (.14, bar(hz("F#6"), 1.0, .2, .9) * .5)), .40, .28, .7),
    "home": (mix((0, run(["A4", "D5", "F#5", "A5"], .07, .9, glass=.4)), (.30, bar(hz("D6"), 1.4, .3, .9) * .8), (.28, pad(["D4", "F#4", "A4"], 1.2) * .25)), .62, .28, .8),
    # Snakes and ladders, in time with the pictures: a hiss, the bite at .30 s, the way down, and out at the tail.
    "bite": (mix((0, air(.34, 3200, 9000, .7) * .5), (.30, tock(190, .16, .5, .045)), (.30, air(.07, 700, 5000, .1) * .5), (.42, slide(760, 190, 1.1) * .42),
                 (1.52, tock(300, .16, 1.9, .04) * .8)), .62, .16, .35),
    "climb": (run(["D4", "E4", "F#4", "A4", "B4", "D5", "F#5", "A5"], .115, .5, soft=.3, glass=.3), .46, .20, .4),
    # Sharbat.
    "pour": (mix(*[(i * .042 + (i % 3) * .009, drop(420 + 46 * i + 90 * (i % 2)) * (.55 + .05 * (i % 4))) for i in range(10)], (0, air(.42, 500, 2100, .4) * .14)), .34, .10, .2),
}

os.makedirs(out, exist_ok=True)
for name, (y, peak, wet, size) in SFX.items():
    y = room(np.asarray(y, float), wet, size)
    keep = np.flatnonzero(np.abs(y).max(1) > .002 * np.abs(y).max()); y = y[: keep[-1] + 1]
    fade = min(len(y) // 3, int(SR * .04)); y[-fade:] *= np.linspace(1, 0, fade)[:, None]
    pcm = (y * peak / np.abs(y).max() * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-q:a", "4", f"{out}/{name}.mp3"], input=pcm, check=True)
    print(name, round(len(y) / SR, 2), "s", os.path.getsize(f"{out}/{name}.mp3") // 1024, "KB")
