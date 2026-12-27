"""Spoken lines with an Indian accent. Svara (an Orpheus-style speech model) makes
several takes of every line; tool/pick_voice.py keeps the one Whisper hears best.

python tool/make_voice.py <svara dir> <snac dir> <out dir> [only,these,names]
"""
import json, os, sys, time, wave
import torch
from snac import SNAC
from transformers import AutoModelForCausalLM, AutoTokenizer

src, snac_dir, out = sys.argv[1:4]
only = set(sys.argv[4].split(",")) if len(sys.argv) > 4 else None
F, M, HF, HM = "English (Female)", "English (Male)", "Hindi (Female)", "Hindi (Male)"
LINES = {
    "oh_no": (F, "Oh no!"), "arre_yaar": (HM, "अरे यार!"), "shabash": (HM, "शाबाश!"), "wah": (HF, "वाह! क्या बात है!"), "welcome": (HF, "आओ, खेलते हैं!"),
    # Everyday sayings for wins, losses and ties. Our own recordings, no film or meme clips.
    "bhains": (HM, "गई भैंस पानी में!"), "khatam": (HM, "खेल खत्म!"), "baap_re": (HF, "अरे बाप रे!"), "kya_tha": (HM, "भाई, ये क्या था?"),
    "aag": (HM, "आग लगा दी भाई!"), "maza": (HF, "मज़ा आ गया!"), "king": (HM, "भाई तो किंग निकला!"),
    "barabar": (HF, "बराबर की टक्कर!"), "hosh": (HM, "होश उड़ा दिए!"), "phir_se": (HF, "चलो, फिर से!"), "kismat": (HM, "आज किस्मत खराब है!"),
    "your_turn": (F, "Your turn!"), "ready": (F, "Get ready!"), "draw_now": (F, "Start drawing!"), "times_up": (F, "Time's up!"), "vote": (F, "Pick your favourite!"),
    "you_win": (F, "You win!"), "tie": (F, "It's a tie!"), "bingo": (F, "Bingo!"), "stone": (M, "Stone!"), "paper": (M, "Paper!"), "scissors": (M, "Scissors!"),
    "higher": (F, "Higher!"), "lower": (F, "Lower!"), "last_round": (M, "Final round!"), "level_up": (F, "Level up!"),
    "rules_doodle": (F, "One player picks a word. Everybody draws it before the timer runs out. Then the room votes, and the best drawing takes the round."),
    "rules_bingo": (F, "Shuffle your card, or swap numbers, then lock it. Take turns calling a number. Finish five lines first, and it's bingo!"),
    "rules_ttt": (F, "One player is X, the other is O. Take turns to claim a square. Three in a row takes the round."),
    "rules_rps": (F, "Pick stone, paper or scissors, before time runs out. With more players, losing hands drop out, until one is left."),
    "rules_guess": (F, "Everyone hides a secret number. Take turns to guess the next player's number. You hear higher or lower. Crack it first to win."),
}
WORDS = ("One Two Three Four Five Six Seven Eight Nine Ten Eleven Twelve Thirteen Fourteen Fifteen Sixteen Seventeen Eighteen Nineteen Twenty "
         "Twenty-one Twenty-two Twenty-three Twenty-four Twenty-five").split()
for i, w in enumerate(WORDS, 1): LINES[f"n{i}"] = (F, f"Number {w.lower()}." )

os.makedirs(out, exist_ok=True)
json.dump({k: v[1] for k, v in LINES.items()}, open(f"{out}/lines.json", "w", encoding="utf8"), ensure_ascii=False)
tok = AutoTokenizer.from_pretrained(src)
lm = AutoModelForCausalLM.from_pretrained(src, device_map={"": 0}).eval()
snac = SNAC.from_pretrained(snac_dir).eval()
print("loaded", flush=True)

def decode(ids):
    ids = [i - 128266 for i in ids if i >= 128266]; n = len(ids) // 7
    if n < 3: return None
    a, b, c = [], [], []
    for k in range(n):
        f = [ids[7 * k + j] - 4096 * j for j in range(7)]
        if any(x < 0 or x > 4095 for x in f): return None
        a.append(f[0]); b += [f[1], f[4]]; c += [f[2], f[3], f[5], f[6]]
    with torch.inference_mode(): return snac.decode([torch.tensor(x)[None] for x in (a, b, c)])[0, 0].numpy()

def save(path, y):
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000)
        w.writeframes((y.clip(-1, 1) * 32767).astype("<i2").tobytes())

torch.manual_seed(11)
for name, (voice, text) in LINES.items():
    if only and name not in only: continue
    t = time.time(); long = name.startswith("rules")
    ids = torch.tensor([[128259] + tok(f"<|audio|>{voice}: {text}").input_ids + [128009, 128260]]).cuda()
    with torch.inference_mode():
        g = lm.generate(ids, attention_mask=torch.ones_like(ids), max_new_tokens=1150 if long else 260, do_sample=True, temperature=.55 if long else .65, top_p=.9,
                        repetition_penalty=1.1, num_return_sequences=2 if long else 6, eos_token_id=128258, pad_token_id=128263)
    made = 0
    for k, row in enumerate(g[:, ids.shape[1]:].tolist()):
        if 128258 not in row: continue
        y = decode(row[:row.index(128258)])
        if y is not None: save(f"{out}/{name}.{k}.wav", y); made += 1
    print(name, made, round(time.time() - t, 1), "s", flush=True)
