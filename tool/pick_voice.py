"""Second half of make_voice.py: listens to every take with Whisper, keeps the
clearest one, trims and levels it, and writes assets/voice.

python tool/pick_voice.py <takes dir> <assets/voice> <kokoro.onnx> <voices.bin> [only,these,names]
Lines without a good take are read by Kokoro instead.
"""
import glob, json, os, re, subprocess, sys
from difflib import SequenceMatcher
import numpy as np, soundfile as sf
from faster_whisper import WhisperModel
from kokoro_onnx import Kokoro

takes, out, model, voices = sys.argv[1:5]
only = set(sys.argv[5].split(",")) if len(sys.argv) > 5 else None
lines = json.load(open(f"{takes}/lines.json", encoding="utf8"))
ear, mouth = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=6), Kokoro(model, voices)
hindi = lambda s: bool(re.search("[\u0900-\u097f]", s))
words = {w: str(i) for i, w in enumerate("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty".split())}
words |= {f"twenty{w}": str(20 + i) for i, w in enumerate("one two three four five".split(), 1)}


def plain(s):
    s = re.sub(r"[^\w\u0900-\u097f ]", "", s.lower().replace("twenty-", "twenty"))
    # "Number 3" often comes back as just "3" or "no 3", which is just as right.
    return " ".join(words.get(w, w) for w in s.split() if w not in ("number", "no"))


def trim(y, sr):
    loud = np.flatnonzero(np.abs(y) > .02 * np.abs(y).max())
    y = y[max(0, loud[0] - sr // 40): loud[-1] + sr // 12].astype(float)
    n = sr // 50; y[:n // 2] *= np.linspace(0, 1, n // 2); y[-n:] *= np.linspace(1, 0, n)
    return y


def hear(path, text):
    """0..1: how much of the text comes back, and how sure the listener is."""
    segs, _ = ear.transcribe(path, language="hi" if hindi(text) else "en", beam_size=5, temperature=0, condition_on_previous_text=False)
    segs = list(segs)
    got = plain(" ".join(s.text for s in segs))
    sure = float(np.exp(np.mean([s.avg_logprob for s in segs]))) if segs else 0
    return SequenceMatcher(None, plain(text), got).ratio(), sure, got


for name, text in lines.items():
    if only and name not in only: continue
    best = (0, None, "")
    for f in glob.glob(f"{takes}/{name}.*.wav"):
        same, sure, got = hear(f, text)
        if same * .7 + sure * .3 > best[0]: best = (same * .7 + sure * .3, f, got)
        if best[0] >= .93: break  # clear enough, no need to hear the rest
    if best[0] >= .8: y, sr = sf.read(best[1]); who = "svara"
    else:
        y, sr = mouth.create(text.replace("Number ", "") if re.fullmatch(r"n\d+", name) else text, voice="hf_alpha" if hindi(text) else "af_heart", speed=.95, lang="hi" if hindi(text) else "en-us"); who = "kokoro"
    y = trim(y, sr)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", "-", "-af",
                    "highpass=f=70,deesser,acompressor=threshold=-20dB:ratio=2.5:attack=6:release=90,loudnorm=I=-16:TP=-1.5,aresample=44100", "-c:a", "libmp3lame", "-b:a", "56k", f"{out}/{name}.mp3"],
                   input=y.astype("<f4").tobytes(), check=True)
    print(f"{name:14}{who:8}{best[0]:.2f}  {best[2]}", flush=True)
