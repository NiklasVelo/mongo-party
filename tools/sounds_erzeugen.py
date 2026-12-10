#!/usr/bin/env python3
"""Erzeugt die synthetischen Soundeffekte (nur Python-Standardbibliothek + ffmpeg).

Aufruf im Projektordner: python3 tools/sounds_erzeugen.py [NAME ...]
Ohne NAME werden alle neu erzeugt. Ergebnis: assets/sounds/NAME.ogg
"""
import array
import math
import pathlib
import random
import subprocess
import sys

R = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sounds"


def silence(seconds):
    return [0.0] * int(R * seconds)


def mix(buf, at, samples, amp=1.0):
    start = int(at * R)
    for i, x in enumerate(samples):
        if start + i < len(buf):
            buf[start + i] += x * amp


def bell(freq, seconds, tau, partials=((1, 1.0), (2, 0.25), (3.93, 0.18))):
    """Angeschlagener Klang (Glockenspiel/Marimba): hohe Teiltöne klingen schneller ab."""
    out = []
    for i in range(int(R * seconds)):
        t = i / R
        x = sum(a * math.sin(2 * math.pi * freq * m * t) * math.exp(-t * m / tau) for m, a in partials)
        out.append(x * min(1.0, t / 0.003))
    return out


def click(freq, tau, seconds=0.08):
    """Kurzes mechanisches Klicken: gefiltertes Rauschen plus etwas Körper."""
    w = 2 * math.pi * freq / R
    a = math.sin(w) / 2.4
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for i in range(int(R * seconds)):
        t = i / R
        x = random.uniform(-1, 1)
        y = (a * (x - x2) + 2 * math.cos(w) * y1 - (1 - a) * y2) / (1 + a)
        x2, x1, y2, y1 = x1, x, y1, y
        out.append(y * math.exp(-t / tau) + 0.25 * math.sin(2 * math.pi * freq * 0.6 * t) * math.exp(-t / tau))
    return out


# --- Lampenfieber (alle Töne aus der C-Dur-Pentatonik, passend zu den Lampen) ----------

def lampe_ton():
    """Ton a' (440 Hz); das Spiel stimmt ihn für jede Lampe um."""
    buf = silence(1.4)
    mix(buf, 0, bell(440, 1.4, 0.4))
    return buf


def lampe_klick():
    buf = silence(0.12)
    mix(buf, 0, click(2000, 0.005))
    mix(buf, 0.045, click(2800, 0.004), 0.4)
    return buf


def lampe_stufe():
    """Schweres Schalterklacken wie bei einem Bühnenscheinwerfer, danach leises Brummen."""
    buf = silence(0.8)
    mix(buf, 0, click(380, 0.03, 0.2), 1.0)
    mix(buf, 0.01, click(1500, 0.01), 0.6)
    hum = [(math.sin(2 * math.pi * 100 * i / R) + 0.4 * math.sin(2 * math.pi * 200 * i / R))
           * min(1.0, i / R / 0.05) * math.exp(-i / R / 0.2) for i in range(int(R * 0.8))]
    mix(buf, 0, hum, 0.12)
    return buf


def lampe_los():
    buf = silence(0.7)
    mix(buf, 0, bell(784, 0.6, 0.15), 0.8)
    mix(buf, 0.1, bell(1047, 0.6, 0.25))
    return buf


def lampe_richtig():
    """Aufsteigender Dreiklang; beginnt später, damit der letzte Lampenton zu hören ist."""
    buf = silence(1.5)
    for k, f in enumerate((523, 659, 784, 1047)):
        mix(buf, 0.18 + k * 0.08, bell(f, 1.0, 0.35))
    return buf


def lampe_falsch():
    """Tiefer Summer."""
    buf = silence(0.55)
    for i in range(len(buf)):
        t = i / R
        env = min(1.0, t / 0.01) * min(1.0, (0.55 - t) / 0.12)
        x = 0.0
        for f in (110.0, 116.5):
            x += sum(math.sin(2 * math.pi * f * n * t) / n for n in (1, 3, 5, 7))
        buf[i] = x * env
    return buf


def lampe_raus():
    """Absteigend, der letzte Ton sackt ab wie eine Lampe, die ausgeht."""
    buf = silence(1.5)
    for k, f in enumerate((523, 440, 392)):
        mix(buf, k * 0.16, bell(f, 0.6, 0.25))
    phase = 0.0
    for i in range(int(R * 0.9)):
        t = i / R
        phase += 2 * math.pi * 330 * (1 - 0.45 * min(1.0, t / 0.9)) / R
        buf[int(0.48 * R) + i] += (math.sin(phase) + 0.25 * math.sin(2 * phase)) \
            * min(1.0, t / 0.01) * math.exp(-t / 0.3)
    return buf


def lampe_tick():
    buf = silence(0.15)
    mix(buf, 0, bell(880, 0.14, 0.03, ((1, 1.0), (2.7, 0.5))))
    return buf


SOUNDS = [lampe_ton, lampe_klick, lampe_stufe, lampe_los, lampe_richtig, lampe_falsch, lampe_raus, lampe_tick]


def write(make):
    random.seed(1)
    buf = make()
    peak = max(map(abs, buf))
    fade = int(R * 0.01) # am Ende ausblenden, damit nichts knackt
    for i in range(fade):
        buf[-1 - i] *= i / fade
    pcm = array.array("h", [int(x / peak * 0.6 * 32767) for x in buf]).tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(OUT / (make.__name__ + ".ogg"))],
                   input=pcm, check=True)
    print(make.__name__)


wanted = sys.argv[1:]
for make in SOUNDS:
    if not wanted or make.__name__ in wanted:
        write(make)
