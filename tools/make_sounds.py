"""Génère les sons originaux de Nuagio (aucun son externe) dans assets/sounds/.
Usage : python3 tools/make_sounds.py   (nécessite numpy et soundfile)"""
import os
import numpy as np
import soundfile as sf

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
rng = np.random.default_rng(7)


def t(d):
    return np.arange(int(SR * d)) / SR


def env(n, attack=0.005, decay=0.2):
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    return a * np.exp(-x / max(decay, 1e-4))


def lowpass(x, cutoff):
    # filtre passe-bas simple (1er ordre)
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def bandnoise(d, lo, hi):
    n = rng.standard_normal(int(SR * d))
    return lowpass(n, hi) - lowpass(n, lo)


def note(freq, d, decay=0.4, harmonics=(1, 0.3, 0.12), attack=0.004):
    x = t(d)
    s = sum(a * np.sin(2 * np.pi * freq * (k + 1) * x) for k, a in enumerate(harmonics))
    return s * env(len(x), attack, decay)


def mix(length, *parts):
    out = np.zeros(int(SR * length))
    for start, sig in parts:
        i = int(SR * start)
        j = min(len(out), i + len(sig))
        out[i:j] += sig[: j - i]
    return out


def save(name, sig, peak=0.8):
    sig = sig / (np.max(np.abs(sig)) + 1e-9) * peak
    fade = min(len(sig), int(SR * 0.01))
    sig[-fade:] *= np.linspace(1, 0, fade)
    sf.write(os.path.join(OUT, name + ".ogg"), sig.astype(np.float32), SR, format="OGG", subtype="VORBIS")
    print("ok", name)


os.makedirs(OUT, exist_ok=True)

# Clic d'interface
x = t(0.06)
save("click", np.sin(2 * np.pi * 1800 * x) * env(len(x), 0.001, 0.012) + 0.3 * bandnoise(0.06, 2000, 8000) * env(len(x), 0.001, 0.008), 0.6)

# Retournement de carte : petit « flic » de papier
flick = bandnoise(0.12, 1500, 9000)
save("flip", mix(0.14, (0, flick * env(len(flick), 0.002, 0.018)), (0.035, 0.7 * flick * env(len(flick), 0.002, 0.03))), 0.7)

# Pioche : souffle qui monte et descend
d = 0.32
n = bandnoise(d, 400, 5000)
x = np.linspace(0, 1, len(n))
save("draw", n * np.sin(np.pi * x) ** 2, 0.55)

# Pose d'une carte : petit choc sourd
x = t(0.18)
thud = np.sin(2 * np.pi * (170 - 60 * x / 0.18) * x) * env(len(x), 0.002, 0.05)
save("place", thud + 0.4 * bandnoise(0.18, 800, 6000) * env(len(x), 0.001, 0.01), 0.75)

# Défausse : glissement
d = 0.22
n = bandnoise(d, 1200, 7000)
x = np.linspace(0, 1, len(n))
save("discard", n * (1 - x) ** 2 * np.clip(x * 20, 0, 1), 0.5)

# Colonne alignée : arpège cristallin
C6 = 1046.5
parts = [(i * 0.07, note(C6 * r, 1.1, 0.5, (1, 0.25, 0.1, 0.05))) for i, r in enumerate([1, 1.26, 1.5, 2, 2.52])]
save("column", mix(1.5, *parts), 0.75)

# C'est ton tour : double tintement doux
save("turn", mix(0.8, (0, note(880, 0.6, 0.25)), (0.12, note(1318.5, 0.6, 0.3))), 0.5)

# Dernier tour : trois notes d'alerte
save("finisher", mix(0.9, (0, note(659.3, 0.3, 0.12)), (0.15, note(659.3, 0.3, 0.12)), (0.3, note(987.8, 0.5, 0.25))), 0.6)

# Victoire : petite fanfare
fan = [(0, 523.25, 0.25), (0.14, 659.25, 0.25), (0.28, 783.99, 0.25), (0.45, 1046.5, 0.9)]
parts = [(s, note(f, dd + 0.4, 0.35 if dd < 0.5 else 0.7, (1, 0.5, 0.3, 0.15, 0.08))) for s, f, dd in fan]
parts += [(0.45, 0.5 * note(783.99, 1.3, 0.7)), (0.45, 0.4 * note(659.25, 1.3, 0.7))]
save("win", mix(2.0, *parts), 0.8)

# Défaite : deux notes qui descendent
save("lose", mix(1.2, (0, note(523.25, 0.5, 0.25)), (0.25, note(392, 0.9, 0.45))), 0.55)

# Émote : petit « pop »
x = t(0.09)
save("pop", np.sin(2 * np.pi * (700 - 350 * x / 0.09) * x) * env(len(x), 0.002, 0.03), 0.6)

# Musique d'ambiance en boucle (32 s, 90 bpm), progression douce et rêveuse
bpm = 90
beat = 60 / bpm
bars = 12
length = bars * 4 * beat
music = np.zeros(int(SR * length))
chords = [
    [261.63, 329.63, 392.0, 493.88],  # Do maj7
    [220.0, 261.63, 329.63, 392.0],  # La m7
    [174.61, 220.0, 261.63, 329.63],  # Fa maj7
    [196.0, 246.94, 293.66, 392.0],  # Sol
]
for bar in range(bars):
    chord = chords[bar % 4]
    start = bar * 4 * beat
    # nappe : sinus légèrement désaccordés, attaque lente
    pad_len = 4 * beat + 1.0
    x = t(pad_len)
    pad_env = np.clip(x / 1.2, 0, 1) * np.clip((pad_len - x) / 1.0, 0, 1)
    pad = sum(np.sin(2 * np.pi * f * x) + np.sin(2 * np.pi * f * 1.003 * x) for f in chord) * pad_env * 0.08
    i = int(SR * start)
    j = min(len(music), i + len(pad))
    music[i:j] += pad[: j - i]
    if j - i < len(pad):  # le dépassement revient au début (boucle sans coupure)
        music[: len(pad) - (j - i)] += pad[j - i :]
    # arpège pincé
    pattern = [0, 2, 1, 3, 2, 1, 3, 2]
    for k, p in enumerate(pattern):
        f = chord[p] * 2
        pl = note(f, 1.2, 0.35, (1, 0.2, 0.05)) * 0.18
        s0 = int(SR * (start + k * beat / 2))
        e0 = min(len(music), s0 + len(pl))
        music[s0:e0] += pl[: e0 - s0]
        if e0 - s0 < len(pl):
            music[: len(pl) - (e0 - s0)] += pl[e0 - s0 :]
    # basse douce
    bass = note(chord[0] / 2, 4 * beat, 1.5, (1, 0.15)) * 0.25
    music[i : i + len(bass)] += bass[: len(music) - i]
sig = music / (np.max(np.abs(music)) + 1e-9) * 0.7
sf.write(os.path.join(OUT, "music.ogg"), sig.astype(np.float32), SR, format="OGG", subtype="VORBIS")
print("ok music", round(length, 1), "s")
