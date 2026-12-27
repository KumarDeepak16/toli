"""Builds every sound in assets/. Voices: Kokoro (Hindi speakers). Effects: synthesised here.

uv run --python 3.11 --with kokoro-onnx --with soundfile tool/make_audio.py <kokoro.onnx> <voices.bin> assets
"""
import subprocess, sys, tempfile, os
from concurrent.futures import ThreadPoolExecutor
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro

model, voices, out = sys.argv[1:4]
SR = 24000
rng = np.random.default_rng(7)

# --- effects: plucked strings and small hand drums, so taps feel like one instrument set ---
def t(d): return np.arange(int(SR * d)) / SR
def env(n, d): return np.exp(-np.arange(n) / SR / d)

def pluck(f, d=0.7, damp=0.996, buzz=0.25):
    n, p = int(SR * d), int(SR / f)
    row, rows = rng.uniform(-1, 1, p), []
    for _ in range(n // p + 1):
        rows.append(row)
        row = damp * 0.5 * (row + np.roll(row, -1))
    y = np.concatenate(rows)[:n]
    return np.tanh(y * (1 + buzz * 4)) * env(n, d / 2.5) * 0.7

def drum(f0, f1, d, decay, click=0.2):
    x = t(d); f = f1 + (f0 - f1) * np.exp(-x * 40)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(x), decay)
    y[: int(SR * .004)] += click * rng.uniform(-1, 1, int(SR * .004))
    return y

def ring(f, d=0.35):
    x = t(d)
    return sum(a * np.sin(2 * np.pi * f * r * x) for r, a in ((1, .7), (2.0, .35), (3.01, .15))) * env(len(x), d / 4)

def mix(*parts):
    z = np.zeros(max(int(SR * at) + len(y) for at, y in parts))
    for at, y in parts:
        i = int(SR * at); z[i:i + len(y)] += y
    return z

S, R, G, M, P, D, N, S2 = 293.7, 329.6, 370.0, 392.0, 440.0, 493.9, 554.4, 587.3
sfx = {
    "tap": drum(900, 520, .07, .014, .15) * .6,
    "pop": drum(300, 760, .10, .03, .05) * .8,
    "place": mix((0, drum(260, 180, .16, .05)), (0, ring(P * 2, .2) * .25)),
    "tick": drum(1500, 1200, .04, .008, .1) * .5,
    "send": drum(420, 880, .09, .03, 0) * .6,
    "receive": mix((0, ring(P, .18) * .6), (.07, ring(S2, .25) * .6)),
    "turn": mix((0, pluck(P, .5)), (.09, pluck(S2, .6))),
    "join": mix((0, pluck(S, .5)), (.08, pluck(G, .5)), (.16, pluck(P, .7))),
    "leave": mix((0, pluck(P, .4)), (.1, pluck(S, .6))),
    "error": mix((0, drum(170, 120, .16, .05)), (.11, drum(150, 100, .2, .06))),
    "win": mix(*[(i * .09, pluck(f, .9)) for i, f in enumerate((S, G, P, S2, P, S2))],
               *[(i * .18, drum(210, 90, .22, .07) * .8) for i in range(3)], (.54, drum(420, 300, .2, .06))),
    "lose": mix((0, pluck(P, .5)), (.16, pluck(M, .5)), (.32, pluck(R, .5)), (.48, pluck(S / 2, 1.1))),
    "draw": mix((0, pluck(G, .5)), (.14, pluck(G, .7))),
    "roll": mix(*[(i * .055, drum(260 + 14 * i, 150, .14, .04) * (.4 + .06 * i)) for i in range(9)]),
}
LOUD = {"tap": .3, "tick": .3, "send": .4, "pop": .45, "place": .6}

# --- voices ---
A, B, O = "hf_alpha", "hf_beta", "hm_omega"
lines = {
    "oh_no": (A, "en-gb", "Oh no!", 1.0), "arre_yaar": (O, "hi", "अरे यार!", 1.0),
    "shabash": (O, "hi", "शाबाश!", 1.0), "wah": (A, "hi", "वाह, क्या बात है!", 1.0),
    "your_turn": (B, "en-gb", "Your turn!", 1.05), "ready": (B, "en-gb", "Get ready!", 1.05),
    "draw_now": (A, "en-gb", "Start drawing!", 1.05), "times_up": (B, "en-gb", "Time's up!", 1.05),
    "vote": (A, "en-gb", "Pick your favourite!", 1.0), "you_win": (A, "en-gb", "You win!", 1.0),
    "tie": (B, "en-gb", "It's a tie!", 1.0), "bingo": (A, "en-gb", "Bingo!", .95),
    "stone": (O, "en-gb", "Stone!", 1.1), "paper": (O, "en-gb", "Paper!", 1.1), "scissors": (O, "en-gb", "Scissors!", 1.1),
    "higher": (B, "en-gb", "Higher!", 1.0), "lower": (B, "en-gb", "Lower!", 1.0), "last_round": (O, "en-gb", "Final round!", 1.0),
    "welcome": (A, "hi", "आओ, खेलते हैं!", 1.0),
}
words = ("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen "
         "eighteen nineteen twenty twenty-one twenty-two twenty-three twenty-four twenty-five").split()
for i, w in enumerate(words, 1):
    lines[f"n{i}"] = (B if i % 2 else A, "en-gb", w.capitalize() + ".", 1.0)

def save(path, y, peak):
    keep = np.flatnonzero(np.abs(y) > .012 * np.abs(y).max())
    y = y[max(0, keep[0] - 120): keep[-1] + 1200].astype(np.float64)
    n = min(600, len(y)); y[-n:] *= np.linspace(1, 0, n); y *= peak / np.abs(y).max()
    fd, wav = tempfile.mkstemp(".wav"); os.close(fd); sf.write(wav, y, SR)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-ac", "1", "-b:a", "48k", path], check=True)
    os.remove(wav)

for d in ("sfx", "voice"): os.makedirs(f"{out}/{d}", exist_ok=True)
k = Kokoro(model, voices)
clips = [(f"{out}/sfx/{n}.mp3", y, LOUD.get(n, .8)) for n, y in sfx.items()]
clips += [(f"{out}/voice/{n}.mp3", k.create(x, voice=v, speed=s, lang=l)[0], .92) for n, (v, l, x, s) in lines.items()]
with ThreadPoolExecutor(4) as ex: list(ex.map(lambda c: save(*c), clips))
print(len(clips), "clips")
