#!/usr/bin/env python3
"""Erzeugt die Platz-Geräusche (Resources/Sounds/pop1–3.wav).

Ein Seifenblasen-Plopp ist sehr kurz und weich: ein feiner Knack beim Reißen der Haut,
ein kurzer, nach unten gleitender Ton und ein paar winzige Tröpfchen-Ticks.
Drei leicht verschiedene Varianten, damit es nicht mechanisch klingt.
Aufruf: python3 Tools/make_pop_sounds.py
"""
import math, random, struct, wave, os

RATE = 44100

def pop(seed, f0, f1, length=0.11):
    rnd = random.Random(seed)
    n = int(RATE * length)
    out = [0.0] * n
    # 1) Knack: kurzes, hochfrequentes Rauschen (Haut reißt)
    prev = 0.0
    for i in range(int(RATE * 0.004)):
        t = i / RATE
        noise = rnd.uniform(-1, 1)
        hp = noise - prev          # einfacher Hochpass, macht es feiner
        prev = noise
        out[i] += 0.35 * hp * math.exp(-t / 0.0012)
    # 2) Plopp: Ton gleitet schnell nach unten
    phase = 0.0
    for i in range(n):
        t = i / RATE
        freq = f1 + (f0 - f1) * math.exp(-t / 0.018)
        phase += 2 * math.pi * freq / RATE
        attack = min(1.0, t / 0.0015)
        env = attack * math.exp(-t / 0.022)
        out[i] += 0.55 * env * math.sin(phase)
    # 3) Tröpfchen: winzige Ticks danach
    for _ in range(4):
        start = int(RATE * rnd.uniform(0.012, 0.05))
        f = rnd.uniform(2500, 4200)
        amp = rnd.uniform(0.04, 0.09)
        for j in range(int(RATE * 0.006)):
            if start + j >= n: break
            t = j / RATE
            out[start + j] += amp * math.sin(2 * math.pi * f * t) * math.exp(-t / 0.0015)
    # weiches Ausblenden am Ende, normalisieren
    fade = int(RATE * 0.02)
    for i in range(fade):
        out[n - 1 - i] *= i / fade
    peak = max(abs(x) for x in out) or 1
    return [x / peak * 0.8 for x in out]

def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))

if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    target = os.path.join(here, "..", "Resources", "Sounds")
    os.makedirs(target, exist_ok=True)
    for k, (f0, f1) in enumerate([(1150, 480), (1000, 430), (1300, 540)], start=1):
        write(os.path.join(target, f"pop{k}.wav"), pop(k, f0, f1))
    print("Platz-Geräusche geschrieben:", os.path.normpath(target))
