#!/usr/bin/env python3
"""Erzeugt die synthetischen Soundeffekte (nur Python-Standardbibliothek + ffmpeg).

Aufruf im Projektordner: python3 tools/sounds_erzeugen.py [NAME ...]
Ohne NAME werden alle neu erzeugt. Ergebnis: assets/sounds/NAME.ogg
(die in WAVS ohne ffmpeg als NAME.wav)
"""
import array
import math
import pathlib
import random
import subprocess
import sys
import wave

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


# --- Kritzel-Raten ---------------------------------------------------------------------

def bandpass(samples, freq, q):
    w = 2 * math.pi * freq / R
    a = math.sin(w) / (2 * q)
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for x in samples:
        y = (a * (x - x2) + 2 * math.cos(w) * y1 - (1 - a) * y2) / (1 + a)
        x2, x1, y2, y1 = x1, x, y1, y
        out.append(y)
    return out


def seamless(samples, blend):
    """Anfang und Ende überblenden, damit die Schleife nahtlos läuft."""
    n = int(R * blend)
    out = samples[n:]
    for i in range(n):
        k = i / n * math.pi / 2
        out[len(out) - n + i] = samples[len(samples) - n + i] * math.cos(k) + samples[i] * math.sin(k)
    return out


def friction(seconds, bands, grain, ticks):
    """Reiben auf Papier: gefiltertes Rauschen, dessen Stärke unregelmäßig schwankt (Körnung),
    plus feine Knackser von den Papierfasern. bands: [(Frequenz, Güte, Stärke)]"""
    n = int(R * seconds)
    noise = [random.uniform(-1, 1) for _ in range(n)]
    level = 0.0
    k = 1 - math.exp(-2 * math.pi * grain / R)
    for i in range(n):
        level += k * (random.uniform(-1, 1) - level)
        noise[i] *= 0.35 + min(1.0, abs(level) / math.sqrt(k) * 1.8)
    for _ in range(int(ticks * seconds)):
        noise[random.randrange(n)] += random.choice((-1, 1)) * random.uniform(2.0, 7.0)
    out = [0.0] * n
    for freq, q, amp in bands:
        for i, x in enumerate(bandpass(noise, freq, q)):
            out[i] += x * amp
    return out


def kritzel_stift():
    """Bleistift auf Papier (Schleife); das Spiel regelt Lautstärke und Tonhöhe nach Tempo."""
    return seamless(friction(3.3, [(1500, 0.8, 0.5), (3300, 0.9, 1.0), (6000, 1.0, 0.35)], 70, 120), 0.3)


def kritzel_radierer():
    """Radiergummi (Schleife): dumpfer und weicher."""
    return seamless(friction(3.3, [(450, 0.8, 1.0), (1100, 0.9, 0.5)], 25, 0), 0.3)


def kritzel_richtig():
    """Wort erraten: „ta-ta-daa“ mit Akkord und Glitzern."""
    buf = silence(2.0)
    mix(buf, 0.0, bell(784, 0.5, 0.15), 0.8)
    mix(buf, 0.11, bell(784, 0.5, 0.15), 0.8)
    for f in (523, 1047, 1319, 1568):
        mix(buf, 0.24, bell(f, 1.7, 0.6), 0.7)
    for k in range(6):
        mix(buf, 0.4 + k * 0.07, bell((2093, 2637, 3136)[k % 3], 0.5, 0.12), 0.14)
    return buf


# --- Bausteine für die übrigen Minispiele ------------------------------------------------

def noise(seconds):
    return [random.uniform(-1, 1) for _ in range(int(R * seconds))]


def shape(samples, attack, tau):
    """Schnell da, dann exponentiell leiser."""
    return [x * min(1.0, i / R / attack) * math.exp(-i / R / tau) for i, x in enumerate(samples)]


def sweep(f0, f1, seconds, tau, second=0.25, vibrato=0.0):
    """Ton, der von f0 nach f1 gleitet. second = Stärke des Obertons."""
    phase = 0.0
    out = []
    for i in range(int(R * seconds)):
        t = i / R
        f = f0 * (f1 / f0) ** (t / seconds) * (1 + vibrato * math.sin(2 * math.pi * 7 * t))
        phase += 2 * math.pi * f / R
        out.append((math.sin(phase) + second * math.sin(2 * phase))
                   * min(1.0, t / 0.004) * math.exp(-t / tau) * min(1.0, (seconds - t) / 0.02))
    return out


def whoosh(seconds, f0, f1, q=1.2):
    """Luftzug: Rauschen, dessen Klangfarbe von f0 nach f1 wandert."""
    x1 = x2 = y1 = y2 = 0.0
    out = []
    n = int(R * seconds)
    for i in range(n):
        w = 2 * math.pi * f0 * (f1 / f0) ** (i / n) / R
        a = math.sin(w) / (2 * q)
        x = random.uniform(-1, 1)
        y = (a * (x - x2) + 2 * math.cos(w) * y1 - (1 - a) * y2) / (1 + a)
        x2, x1, y2, y1 = x1, x, y1, y
        out.append(y * math.sin(math.pi * i / n) ** 1.5)
    return out


def thud(freq, tau, seconds=0.4):
    """Dumpfer Schlag."""
    out = sweep(freq * 2.2, freq, seconds, tau, 0.3)
    mix(out, 0, shape(bandpass(noise(seconds), freq * 3, 0.7), 0.001, tau * 0.5), 0.8)
    return out


def rattle(seconds, hits, lo, hi, tau):
    """Viele kleine Schläge, zum Ende hin weniger."""
    buf = silence(seconds + 0.15)
    for _ in range(hits):
        at = seconds * random.random() ** 1.4
        mix(buf, at, click(random.uniform(lo, hi), tau), random.uniform(0.3, 1.0))
    return buf


def bubbles(buf, count, start, end, amp):
    for _ in range(count):
        f = random.uniform(150, 500)
        mix(buf, random.uniform(start, end), sweep(f, f * 1.8, 0.09, 0.04, 0.0), amp * random.uniform(0.4, 1.0))


def notes(seconds, tau, *events):
    """Melodie: events = (Zeit, Frequenz, Frequenz ...)"""
    buf = silence(seconds)
    for at, *freqs in events:
        for f in freqs:
            mix(buf, at, bell(f, seconds - at, tau), 1.0 / math.sqrt(len(freqs)))
    return buf


# --- Allgemein (mehrere Minispiele) ------------------------------------------------------

def gong():
    """Ende der Zeit."""
    return bell(196, 2.2, 1.1, ((1, 1.0), (2.1, 0.6), (2.76, 0.5), (4.1, 0.3), (5.4, 0.2)))


def ziel():
    """Fanfare beim Zieleinlauf."""
    return notes(1.9, 0.5, (0.0, 523), (0.12, 523), (0.24, 523), (0.38, 523, 659, 784, 1047))


def checkpoint():
    return notes(0.8, 0.25, (0.0, 784), (0.1, 1175))


def runter():
    """Absturz: fallende Lotusflöte."""
    return sweep(1150, 240, 0.9, 1.2, 0.12, 0.012)


def rempler():
    """Zusammenstoß zweier Figuren."""
    buf = silence(0.35)
    mix(buf, 0, sweep(300, 110, 0.3, 0.07, 0.4))
    mix(buf, 0, click(500, 0.015), 0.7)
    return buf


def sprint():
    return whoosh(0.32, 500, 1700)


def broeckeln():
    """Stein bröckelt."""
    buf = rattle(0.65, 45, 250, 1100, 0.012)
    mix(buf, 0, shape(bandpass(noise(0.6), 140, 0.7), 0.02, 0.25), 1.2)
    return buf


def faellt():
    """Platte oder Block fällt weg."""
    buf = silence(0.7)
    mix(buf, 0, whoosh(0.65, 700, 160))
    mix(buf, 0, thud(80, 0.06), 0.35)
    return buf


def platsch():
    """Figur fällt ins Wasser."""
    buf = silence(1.1)
    mix(buf, 0, thud(90, 0.08), 0.5)
    mix(buf, 0.01, shape(bandpass(noise(1.0), 900, 0.5), 0.01, 0.16))
    mix(buf, 0.12, shape(bandpass(noise(0.9), 2200, 0.7), 0.08, 0.22), 0.5)
    bubbles(buf, 16, 0.2, 0.95, 0.12)
    return buf


# --- Tasten-Duell ----------------------------------------------------------------------

def druck():
    """Tastendruck: kurzes Hüpfen nach oben."""
    buf = silence(0.14)
    mix(buf, 0, sweep(330, 620, 0.12, 0.05, 0.2))
    mix(buf, 0, click(1800, 0.004), 0.5)
    return buf


# --- Wissensabfrage --------------------------------------------------------------------

def frage():
    return notes(1.1, 0.3, (0.0, 392, 494), (0.16, 587, 740))


def einloggen():
    buf = silence(0.35)
    mix(buf, 0, click(1100, 0.008))
    mix(buf, 0.02, bell(659, 0.3, 0.08), 0.5)
    return buf


def antwort():
    return bell(1175, 0.2, 0.05)


def richtig():
    return notes(1.2, 0.35, (0.0, 659), (0.09, 784), (0.18, 1047, 1319))


def falsch():
    buf = silence(0.6)
    for at, f, length in ((0.0, 185, 0.16), (0.2, 139, 0.38)):
        for i in range(int(R * length)):
            t = i / R
            x = sum(math.sin(2 * math.pi * f * n * t) / n for n in (1, 3, 5))
            buf[int(at * R) + i] += x * min(1.0, t / 0.008) * min(1.0, (length - t) / 0.05)
    return buf


def versinken():
    """Sessel versinkt (das Spiel lässt ihn erst nach 1,2 s los)."""
    buf = silence(2.6)
    mix(buf, 1.2, sweep(260, 60, 1.3, 1.5, 0.4, 0.02), 0.7)
    mix(buf, 1.2, shape(bandpass(noise(1.3), 130, 0.7), 0.2, 0.8), 1.0)
    return buf


# --- Bodenlava -------------------------------------------------------------------------

def lava():
    """Brodelnde Lava (Schleife)."""
    out = friction(5.5, [(70, 0.7, 2.0), (160, 0.8, 0.8)], 3, 0)
    for _ in range(26):
        f = random.uniform(80, 220)
        mix(out, random.uniform(0.5, 4.9), sweep(f, f * 1.9, 0.14, 0.06, 0.1), random.uniform(0.1, 0.35))
    return seamless(out, 0.4)


def zischen():
    """Figur verbrennt."""
    buf = silence(1.3)
    mix(buf, 0, thud(70, 0.12), 0.6)
    mix(buf, 0, shape(bandpass(noise(1.3), 4200, 0.6), 0.01, 0.35))
    mix(buf, 0, shape(bandpass(noise(1.0), 400, 0.8), 0.02, 0.2), 0.6)
    return buf


# --- Plattform-Fallen --------------------------------------------------------------------

def wackeln():
    """Platte klappert, immer schneller, bis sie fällt."""
    buf = silence(0.95)
    at = 0.0
    gap = 0.12
    while at < 0.85:
        mix(buf, at, click(random.uniform(380, 560), 0.018), 0.5 + at * 0.5)
        at += gap
        gap = max(0.045, gap * 0.9)
    return buf


# --- Sumo-Ring -------------------------------------------------------------------------

def eis_knackt():
    buf = silence(0.6)
    for at, f in ((0.0, 2600), (0.05, 3800), (0.19, 1900), (0.33, 3100)):
        mix(buf, at, click(f, 0.012), random.uniform(0.6, 1.0))
    mix(buf, 0.0, sweep(2600, 420, 0.25, 0.06, 0.0), 0.35) # typisches Eis-"Piu"
    return buf


def eis_bricht():
    buf = silence(1.1)
    mix(buf, 0, thud(95, 0.09), 0.9)
    mix(buf, 0, rattle(0.35, 14, 1500, 3800, 0.012), 0.8)
    mix(buf, 0.25, shape(bandpass(noise(0.8), 800, 0.5), 0.08, 0.2), 0.8)
    return buf


# --- Verstecken --------------------------------------------------------------------------

def verwandeln():
    buf = silence(0.8)
    mix(buf, 0, shape(bandpass(noise(0.5), 700, 0.6), 0.02, 0.1))
    for k, f in enumerate((1047, 1319, 1568, 2093)):
        mix(buf, 0.05 + k * 0.05, bell(f, 0.5, 0.12), 0.25)
    return buf


def pieps():
    buf = silence(0.4)
    mix(buf, 0, sweep(1500, 2100, 0.12, 0.2, 0.1))
    mix(buf, 0.18, sweep(1500, 2100, 0.12, 0.2, 0.1))
    return buf


def fund():
    return notes(1.1, 0.3, (0.0, 523, 659), (0.13, 784, 1047))


def daneben():
    """Klopfen auf Holz."""
    buf = silence(0.4)
    for at in (0.0, 0.13):
        mix(buf, at, thud(170, 0.035, 0.2))
        mix(buf, at, click(750, 0.01), 0.5)
    return buf


def suche():
    """Horn: Die Suche beginnt."""
    buf = silence(1.2)
    for at, f, length in ((0.0, 220, 0.22), (0.28, 293, 0.8)):
        for i in range(int(R * length)):
            t = i / R
            x = sum(math.sin(2 * math.pi * f * n * t) / n for n in range(1, 7))
            buf[int(at * R) + i] += x * min(1.0, t / 0.03) * min(1.0, (length - t) / 0.12)
    return buf


# --- Malerei-Arena -----------------------------------------------------------------------

def farbe():
    """Farbbombe klatscht auf."""
    buf = silence(0.7)
    mix(buf, 0, thud(120, 0.05), 0.7)
    mix(buf, 0, shape(bandpass(noise(0.4), 700, 0.8), 0.004, 0.07))
    mix(buf, 0.05, shape(bandpass(noise(0.4), 1600, 1.0), 0.02, 0.08), 0.5)
    bubbles(buf, 12, 0.08, 0.5, 0.3)
    return buf


def item_da():
    return notes(0.9, 0.2, (0.0, 1319), (0.08, 1568), (0.16, 1976))


def item():
    return notes(0.9, 0.2, (0.0, 784), (0.06, 988), (0.12, 1175), (0.18, 1568))


# --- Seifenkistenrennen -------------------------------------------------------------------

def rollen():
    """Holzräder auf dem Weg (Schleife)."""
    out = friction(3.3, [(110, 0.8, 1.6), (260, 0.9, 1.0), (700, 0.9, 0.35)], 16, 0)
    for _ in range(38):
        mix(out, random.uniform(0.0, 3.2), click(random.uniform(250, 600), 0.015), random.uniform(0.1, 0.35))
    return seamless(out, 0.3)


def wind():
    """Fahrtwind (Schleife)."""
    return seamless(friction(5.5, [(450, 0.6, 1.0), (1000, 0.8, 0.4)], 1.5, 0), 0.5)


def wind_leise():
    """Ferner Wind als Umgebung (Schleife, Scharfschützen): nur tiefe Anteile, schwillt langsam an und ab, kein Zischeln.
    Die Schwankungen gehen in der Schleife glatt auf."""
    seconds, blend = 16.0, 2.0
    noise = [random.uniform(-1, 1) for _ in range(int(R * (seconds + blend)))]
    low = bandpass(bandpass(noise, 170, 0.6), 200, 0.6)
    high = bandpass(bandpass(noise, 330, 0.9), 330, 0.9)
    buf = seamless([a + 0.35 * b for a, b in zip(low, high)], blend)
    k = 1 - math.exp(-2 * math.pi * 700 / R)
    y = z = 0.0
    for start in (True, False): # zweimal, damit der Tiefpass am Anfang schon eingeschwungen ist
        for i, x in enumerate(buf):
            y += k * (x - y)
            z += k * (y - z)
            if not start:
                t = 2 * math.pi * i / len(buf)
                buf[i] = z * (1 + 0.22 * math.sin(2 * t) + 0.16 * math.sin(3 * t + 1.3) + 0.08 * math.sin(5 * t + 0.4))
    return buf


def schieben():
    """Anschieben: Fuß scharrt, Kiste ruckt."""
    buf = silence(0.28)
    mix(buf, 0, shape(bandpass(noise(0.25), 1300, 0.7), 0.02, 0.05))
    mix(buf, 0.02, thud(110, 0.04, 0.2), 0.5)
    return buf


def landung():
    """Kiste setzt nach einer Schanze auf."""
    buf = silence(0.5)
    mix(buf, 0, thud(75, 0.09))
    mix(buf, 0.02, rattle(0.22, 9, 300, 800, 0.015), 0.5)
    return buf


def boost():
    buf = silence(0.8)
    mix(buf, 0, whoosh(0.75, 300, 2200))
    mix(buf, 0, sweep(180, 620, 0.6, 0.35, 0.3), 0.3)
    return buf


def stroh():
    """Rumms in Strohballen, Reifen oder Bande."""
    buf = silence(0.5)
    mix(buf, 0, thud(85, 0.08))
    mix(buf, 0.01, shape(bandpass(noise(0.4), 2600, 0.6), 0.01, 0.09), 0.4)
    return buf


# --- Kartrennen ------------------------------------------------------------------------

def schiffshupe():
    """Nebelhorn eines großen Schiffs: sehr tiefer Akkord, durch die vielen Obertöne auch auf
    kleinen Lautsprechern laut."""
    length = 2.4
    out = []
    air = bandpass(noise(length), 300, 0.7)
    for i in range(int(R * length)):
        t = i / R
        env = min(1.0, t / 0.12) * min(1.0, (length - t) / 0.5)
        bend = 1 - 0.06 * math.exp(-t / 0.07) # läuft von unten an
        x = 0.0
        for f, amp in ((55.0, 1.0), (55.4, 0.6), (82.4, 0.8), (110.3, 0.5)):
            for n in range(1, 13):
                x += amp * math.sin(2 * math.pi * f * n * t * bend + n) / n ** 0.8
        out.append(math.tanh((x * 0.45 + air[i] * 0.6) * env))
    return out


# --- Lasertag --------------------------------------------------------------------------

def laser():
    """„Piu“: Ton, der in einer Zehntelsekunde von hoch nach tief fällt."""
    out = []
    phase = 0.0
    for i in range(int(R * 0.24)):
        t = i / R
        phase += 2 * math.pi * (260 + 2100 * math.exp(-t / 0.05)) / R
        x = math.sin(phase) + 0.35 * math.sin(2 * phase + 0.5) + 0.15 * math.sin(3 * phase)
        out.append(x * min(1.0, t / 0.002) * math.exp(-t / 0.07))
    return out


def laser_treffer():
    """Elektrisches Brutzeln mit absackendem Ton (die Weste geht aus)."""
    out = []
    phase = 0.0
    crackle = bandpass(noise(0.6), 2600, 1.2)
    for i in range(int(R * 0.6)):
        t = i / R
        phase += 2 * math.pi * (120 + 520 * math.exp(-t / 0.18)) / R
        buzz = math.tanh(3 * math.sin(phase)) * (0.6 + 0.4 * math.sin(2 * math.pi * 31 * t))
        out.append((0.6 * buzz + 1.2 * crackle[i] * math.exp(-t / 0.09)) * min(1.0, t / 0.003) * math.exp(-t / 0.2))
    return out


def laser_laden():
    """Energiezelle lädt 2 s lang auf (so lange dauert das Nachladen), am Ende ein Bestätigungston."""
    buf = silence(2.25)
    mix(buf, 0, click(1400, 0.008), 0.5)
    phase = 0.0
    for i in range(int(R * 1.9)):
        t = i / R
        k = t / 1.9
        phase += 2 * math.pi * (180 + 620 * k * k) / R
        pulse = 0.6 + 0.4 * math.sin(2 * math.pi * (6 * t + 2.5 * t * t))
        buf[i] += 0.3 * (math.sin(phase) + 0.3 * math.sin(2 * phase)) * pulse * min(1.0, t / 0.1) * min(1.0, (1.9 - t) / 0.05)
    mix(buf, 1.92, bell(1047, 0.3, 0.07), 0.5)
    mix(buf, 2.0, bell(1568, 0.25, 0.08), 0.6)
    return buf


# --- Mutationen --------------------------------------------------------------------------

def mutation():
    """Ansage einer Mutation: Anlauf mit Vibrato nach oben, Blubbern wie im Labor, dann ein
    Schlag mit schrägem Akkord."""
    buf = silence(3.0)
    mix(buf, 0.0, sweep(70, 420, 1.0, 9.0, 0.6, 0.05), 0.55)
    mix(buf, 0.0, sweep(106, 630, 1.0, 9.0, 0.4, 0.07), 0.3)
    mix(buf, 0.1, whoosh(0.95, 300, 4500), 0.6)
    bubbles(buf, 16, 0.1, 0.95, 0.5)
    mix(buf, 1.0, thud(55, 0.35, 1.2), 1.3)
    for f in (147, 208, 294, 416):
        tone = [math.tanh(2.2 * math.sin(2 * math.pi * f * i / R + 2.5 * math.sin(2 * math.pi * 5.5 * i / R)))
                * min(1.0, i / R / 0.01) * math.exp(-i / R / 0.6) for i in range(int(R * 1.9))]
        mix(buf, 1.0, tone, 0.3)
    for k in range(7):
        mix(buf, 1.25 + k * 0.11, bell((1245, 1760, 1480)[k % 3], 0.5, 0.12), 0.16)
    bubbles(buf, 14, 1.2, 2.5, 0.3)
    return buf


# --- Tung Tung Tung Sahur -------------------------------------------------------------

def tung_trommel():
    """Drei dumpfe Holztrommel-Schläge, „Tung Tung Tung“, der letzte etwas tiefer."""
    buf = silence(1.5)
    for k, f in enumerate((150, 150, 118)):
        mix(buf, 0.1 + k * 0.38, thud(f, 0.16, 0.5), 1.0)
        mix(buf, 0.1 + k * 0.38, click(900, 0.006, 0.05), 0.5)
    return buf


def tung_schlag():
    """Baseballschläger trifft: hartes Knacken, dumpfer Schlag, kurzes Pfeifen nach oben."""
    buf = silence(0.9)
    mix(buf, 0.0, click(2400, 0.01, 0.1), 1.0)
    mix(buf, 0.0, thud(95, 0.18, 0.5), 1.2)
    mix(buf, 0.05, sweep(500, 1900, 0.7, 0.3, 0.1), 0.25)
    return buf


def tung_wurf():
    """Schläger fliegt durch die Luft: Wuuusch."""
    buf = silence(0.7)
    mix(buf, 0.0, whoosh(0.65, 500, 2500, 2.0), 1.0)
    return buf


def pissen():
    """Plätschernder Strahl auf den Boden (Schleife): Rauschen mit Zischen, dazu viele kleine
    Blasen und Tropfen, die hell aufploppen."""
    seconds = 3.2
    flow = bandpass(noise(seconds), 2400, 0.5)
    level = 0.0
    for i in range(len(flow)):
        level += 0.002 * (random.uniform(-1, 1) - level)  # der Strahl schwankt leicht
        flow[i] *= 0.7 + 5.0 * abs(level)
    buf = [x * 0.5 for x in flow]
    mix(buf, 0, bandpass(noise(seconds), 700, 0.7), 0.35)  # Pfütze, dumpfes Gluckern
    for _ in range(70):
        f = random.uniform(500, 1800)
        mix(buf, random.uniform(0, seconds), sweep(f, f * 1.6, 0.05, 0.02, 0.0), random.uniform(0.15, 0.5))
    return seamless(buf, 0.3)


# --- Flugabwehr (2-cm-Flak, Flakscheinwerfer, Bomber) ------------------------------------

def lowpass(samples, freq):
    """Einfacher Tiefpass (eine Stufe)."""
    k = 1 - math.exp(-2 * math.pi * freq / R)
    y = 0.0
    out = []
    for x in samples:
        y += k * (x - y)
        out.append(y)
    return out


def flak_nachladen():
    """Magazin raus, neues Magazin rein, Verschluss spannen (dauert 3 s wie im Spiel)."""
    buf = silence(3.0)
    mix(buf, 0.05, click(1300, 0.012, 0.1), 0.8)            # Magazinhalter
    mix(buf, 0.12, thud(160, 0.05, 0.25), 0.5)              # leeres Magazin fällt
    mix(buf, 0.18, rattle(0.2, 6, 1800, 3500, 0.004), 0.35) # klappert
    mix(buf, 1.3, click(700, 0.02, 0.15), 0.9)              # neues Magazin setzt an
    mix(buf, 1.42, thud(220, 0.04, 0.2), 0.8)
    mix(buf, 1.45, click(2400, 0.006, 0.06), 0.8)           # rastet ein
    mix(buf, 2.25, shape(bandpass(noise(0.18), 2600, 1.2), 0.01, 0.05), 0.5)  # Spannhebel gleitet
    mix(buf, 2.38, click(1600, 0.01, 0.1), 1.0)             # Verschluss schnappt vor
    mix(buf, 2.4, thud(300, 0.03, 0.15), 0.7)
    return buf


def flak_leer():
    buf = silence(0.15)
    mix(buf, 0, click(2200, 0.004), 0.8)
    mix(buf, 0.02, click(1200, 0.006), 0.4)
    return buf


def flak_detonation():
    """2-cm-Sprenggranate platzt in der Luft (Treffer oder Selbstzerlegung): trockenes Krachen."""
    buf = silence(0.9)
    mix(buf, 0, shape(bandpass(noise(0.4), 900, 0.5), 0.0005, 0.04), 2.0)
    mix(buf, 0, shape(lowpass(noise(0.9), 300), 0.002, 0.2), 3.0)
    mix(buf, 0.0, sweep(220, 70, 0.4, 0.1, 0.3), 0.5)
    return buf


def flak_treffer():
    """Treffer im Flugzeug: Explosion plus metallisches Reißen."""
    buf = flak_detonation()
    mix(buf, 0.01, rattle(0.3, 14, 2500, 5000, 0.006), 0.6)
    mix(buf, 0.0, bell(1700, 0.4, 0.06, ((1, 1.0), (1.33, 0.7), (2.71, 0.4))), 0.25)
    return buf


def kurbel():
    """Handrad mit Zahnradgetriebe (Schleife): feines Rattern und ein leises Surren."""
    seconds = 2.0
    buf = silence(seconds)
    teeth = 36  # Zahneingriffe pro Sekunde
    for k in range(int(seconds * teeth)):
        mix(buf, k / teeth + random.uniform(-0.002, 0.002), click(random.uniform(2600, 3400), 0.003, 0.03), 0.5)
    for i in range(len(buf)):
        t = i / R
        buf[i] += 0.12 * (math.sin(2 * math.pi * 360 * t) + 0.5 * math.sin(2 * math.pi * 720 * t))
    mix(buf, 0, bandpass(noise(seconds), 900, 1.5), 0.6)
    return buf


def scheinwerfer_an():
    """Schütz schlägt zu, der Lichtbogen zündet knisternd, dann brummt und zischt er."""
    buf = silence(1.6)
    mix(buf, 0, thud(120, 0.06, 0.3), 1.0)
    mix(buf, 0, click(1100, 0.015, 0.12), 1.0)
    mix(buf, 0.08, rattle(0.35, 40, 3000, 7000, 0.003), 0.9)   # Bogen zündet
    hum = []
    for i in range(int(R * 1.5)):
        t = i / R
        env = min(1.0, t / 0.3) * min(1.0, (1.5 - t) / 0.4)
        hum.append(env * (math.sin(2 * math.pi * 100 * t) + 0.5 * math.sin(2 * math.pi * 200 * t)))
    mix(buf, 0.1, hum, 0.3)
    mix(buf, 0.1, shape(bandpass(noise(1.5), 5000, 0.7), 0.2, 0.8), 0.5)
    return buf


def scheinwerfer():
    """Laufender Bogenscheinwerfer (Schleife): Zischen des Kohlebogens, Netzbrummen, Lüfter."""
    seconds = 3.0
    hiss = bandpass(noise(seconds), 5200, 0.6)
    level = 0.0
    for i in range(len(hiss)):
        level += 0.0004 * (random.uniform(-1, 1) - level)  # der Bogen flackert hörbar
        hiss[i] *= 0.8 + 6.0 * abs(level)
    buf = [x * 0.6 for x in hiss]
    for i in range(len(buf)):
        t = i / R
        buf[i] += 0.25 * math.sin(2 * math.pi * 100 * t) + 0.12 * math.sin(2 * math.pi * 300 * t)
    mix(buf, 0, bandpass(noise(seconds), 220, 1.2), 0.5)  # Lüfter
    return seamless(buf, 0.25)


def engine_drone(seconds, freqs, blades, rough):
    """Kolbenmotoren: je Motor Zündgrundton mit Obertönen, Propellerschlag und Auspuffrauschen."""
    n = int(R * seconds)
    buf = [0.0] * n
    for f in freqs:
        for i in range(n):
            t = i / R
            ph = 2 * math.pi * f * t
            x = math.sin(ph) + 0.6 * math.sin(2 * ph + 0.3) + 0.35 * math.sin(3 * ph + 1.1) + 0.2 * math.sin(5 * ph)
            x *= 0.75 + 0.25 * math.sin(2 * math.pi * f / blades * t)  # Propellerblätter
            buf[i] += x
    rumble = lowpass(lowpass(noise(seconds), 400), 400)
    for i in range(n):
        buf[i] += rumble[i] * rough * 40
    return buf


def bomber():
    """Zweimotoriger Bomber (Schleife): zwei leicht verstimmte Motoren, daher das typische
    Wummern (3,5 Schwebungen pro Sekunde). Ganzzahlige Perioden auf 4 s, damit nichts springt."""
    return seamless(engine_drone(4.25, (85.0, 88.5), 4.0, 0.6), 0.25)


def jaeger():
    """Einmotoriges, schnelles Flugzeug (Schleife): höher und rauer."""
    return seamless(engine_drone(2.25, (128.0,), 3.0, 0.9), 0.25)


# --- Todesklang (geteilte Todesanimation, core/character/death_pose.gd) ---------------

def todesklang():
    """Kurzes, tiefer werdendes „Uff“: Stimmbandimpulse (Grundton 250 → 140 Hz) durch zwei
    Vokalformanten von „u“ nach „o“, mit etwas Hauch am Anfang. Eigene Synthese."""
    seconds = 0.34
    buf = []
    phase = 0.0
    for i in range(int(R * seconds)):
        t = i / R
        p = t / seconds
        f0 = 250.0 * (140.0 / 250.0) ** min(1.0, p * 1.3) * (1.0 + 0.012 * math.sin(2 * math.pi * 23 * t))
        phase += 2 * math.pi * f0 / R
        k = min(1.0, p * 2.0)
        formants = ((380 + 140 * k, 90, 1.0), (820 + 120 * k, 120, 0.55), (2500, 200, 0.12))
        x = 0.0
        h = 1
        while h * f0 < 5000:
            gain = sum(a / (1.0 + ((h * f0 - fc) / bw) ** 2) for fc, bw, a in formants)
            x += gain / h ** 0.7 * math.sin(h * phase)
            h += 1
        x += random.uniform(-1, 1) * 0.25 * math.exp(-t / 0.03)
        env = min(1.0, t / 0.008)
        if t > 0.09:
            env *= math.exp(-(t - 0.09) / 0.07)
        buf.append(x * env)
    return lowpass(buf, 6000)


# --- Emote „Haufen“ (core/emotes/emote_heap.gd) -------------------------------------------

def haufen():
    """Emote „Haufen“: ein knatterndes, zum Ende hin abflauendes Pupsen (rauer Impulszug um
    75 Hz mit Zittern, durch einen breiten Tiefton-Filter), kurze Pause, dann ein weiches
    „Plopp“ auf dem Boden mit einem kleinen nassen Blubb. Eigene Synthese, keine Aufnahme.
    Im Spiel beginnt es 0,75 s, bevor der Haufen liegt (das Plopp sitzt dann genau darauf)."""
    seconds = 0.62
    raw = []
    phase = 0.0
    for i in range(int(R * seconds)):
        t = i / R
        p = t / seconds
        f0 = 78.0 * (1.0 - 0.3 * p) * (1.0 + 0.18 * math.sin(2 * math.pi * 9 * t) + 0.06 * random.uniform(-1, 1))
        phase += f0 / R
        frac = phase % 1.0
        pulse = 1.0 if frac < 0.22 + 0.1 * math.sin(2 * math.pi * 5 * t) else -0.28
        x = pulse + 0.35 * random.uniform(-1, 1)
        env = min(1.0, t / 0.015) * (1.0 - p) ** 0.6 * (0.75 + 0.25 * math.sin(2 * math.pi * 6.5 * t))
        raw.append(x * env)
    fart = [a + 0.6 * b for a, b in zip(bandpass(raw, 220, 0.9), bandpass(raw, 520, 1.4))]
    buf = silence(1.25)
    mix(buf, 0, lowpass(fart, 2500), 1.6)
    plop = 0.75
    mix(buf, plop, sweep(170, 70, 0.22, 0.06, 0.2), 0.9)
    mix(buf, plop, shape(bandpass(noise(0.2), 650, 0.8), 0.002, 0.035), 0.7)
    mix(buf, plop + 0.07, sweep(260, 520, 0.08, 0.04, 0.0), 0.25)
    return buf


# --- Emote „Rauchen“ (core/emotes/emote_cigarette.gd) -------------------------------------

def feuerzeug():
    """Emote „Rauchen“: Reibrad eines Feuerzeugs (kurzes, raues Kratzen mit Knacksern am
    Feuerstein), dann fängt das Gas mit einem weichen „Wuff“ Feuer und rauscht leise, bis die
    Flamme ausgeht. Eigene Synthese, keine Aufnahme. Im Spiel beginnt es mit dem Anzünden."""
    buf = silence(1.0)
    scratch = shape(bandpass(noise(0.09), 3200, 0.7), 0.004, 0.04)
    mix(buf, 0.0, scratch, 0.9)
    for _ in range(7):
        mix(buf, random.uniform(0.005, 0.07), click(random.uniform(3500, 6000), 0.002, 0.02), random.uniform(0.3, 0.6))
    whoosh = [x * min(1.0, i / R / 0.03) * math.exp(-i / R / 0.12) for i, x in enumerate(lowpass(noise(0.5), 900))]
    mix(buf, 0.08, whoosh, 2.2)
    hiss = bandpass(noise(0.8), 1800, 0.6)
    hiss = [x * min(1.0, i / R / 0.08) * min(1.0, (0.8 - i / R) / 0.25) for i, x in enumerate(hiss)]
    mix(buf, 0.12, hiss, 0.18)
    return buf


# --- Emote „Demon Shot“ (core/emotes/emote_demon_shot.gd) ------------------------------------

def demon_shot():
    """Emote „Demon Shot“: Anstoßen (helles Glas-Ping), zwei Schlucke (tiefes „Gluck“), das leere Glas
    knallt weg, dann faucht eine Stichflamme mit Knistern und ein tiefes, dämonisches Grollen. Eigene
    Synthese, keine Aufnahme. Zeiten passen zu DemonShot (TOAST_AT, GULPS, SLAM_AT) und demon_shot.json."""
    buf = silence(3.1)
    mix(buf, 0.9, bell(2350, 0.9, 0.25, ((1, 1.0), (2.76, 0.4), (5.4, 0.2))), 0.55)   # Ping
    for at in (1.47, 1.66):                                                       # Schlucke
        mix(buf, at, sweep(190, 120, 0.13, 0.06, 0.4), 0.7)
        mix(buf, at, shape(bandpass(noise(0.1), 420, 2.5), 0.004, 0.03), 0.5)
    mix(buf, 1.9, thud(160, 0.05, 0.3), 1.0)                                      # Glas weg
    mix(buf, 1.9, click(3800, 0.01, 0.06), 0.5)
    flame = whoosh(0.75, 500, 2400, 0.8)                                          # Stichflamme
    mix(buf, 1.95, flame, 2.6)
    for _ in range(16):
        mix(buf, random.uniform(1.98, 2.6), click(random.uniform(1500, 4000), 0.004, 0.03), random.uniform(0.2, 0.5))
    growl = sweep(110, 55, 0.9, 0.5, 0.6, vibrato=0.08)                            # Grollen
    mix(buf, 2.0, lowpass(growl, 700), 0.9)
    return buf


# --- Emote „Bengalo“ (core/emotes/emote_flare.gd) -------------------------------------------

def bengalo():
    """Emote „Bengalo“: Die Kappe wird abgerissen (kurzes, raues Ratschen), die Fackel zündet mit einem
    dumpfen „Plopp“ und einem Fauchen, dann brennt sie grell: lautes, flatterndes Zischen mit dichtem
    Knistern und einem tiefen Rauschen darunter, am Ende stottert sie aus. Eigene Synthese, keine
    Aufnahme. Zeiten passen zu EmoteFlare (IGNITE_AT 0,9 s, OUT_AT 4,6 s) und bengalo.json."""
    ignite, out = 0.9, 4.6
    buf = silence(4.9)
    mix(buf, ignite - 0.14, shape(friction(0.14, [(2600, 0.9, 1.0), (5200, 1.0, 0.5)], 90, 300), 0.005, 0.08), 0.3)
    mix(buf, ignite, thud(120, 0.06, 0.3), 0.9)
    mix(buf, ignite, whoosh(0.4, 700, 3500, 0.9), 2.2)
    burn = out - ignite
    n = int(R * burn)
    hiss = friction(burn, [(2400, 0.7, 0.8), (4800, 0.9, 0.6), (900, 0.8, 0.3)], 18, 0)
    roar = lowpass(noise(burn), 350)
    for i in range(n):
        t = i / R
        env = min(1.0, t / 0.12) * min(1.0, (burn - t) / 0.25)
        if burn - t < 0.35: # Stottern zum Schluss
            env *= 0.55 + 0.45 * math.sin(2 * math.pi * 14 * t)
        hiss[i] = (hiss[i] * 0.55 + roar[i] * 1.6) * env
    mix(buf, ignite + 0.05, hiss, 1.0)
    for _ in range(170):
        at = random.uniform(ignite + 0.1, out - 0.1)
        mix(buf, at, click(random.uniform(1800, 6000), 0.002, 0.015), random.uniform(0.15, 0.45))
    return buf


# --- Emote „Tanzen“ (assets/emotes/tanzen.json) ----------------------------------------------

def tanzbeat():
    """Emote „Tanzen“: kurzer trockener Beat, 120 Schläge je Minute, passend zu den Schritten in
    tools/emote_posen/tanzen.py: Bassdrum auf jedem aufsetzenden Fuß (0,5 bis 2,0 s), Klatschen auf dem Schließen,
    Hi-Hat dazwischen, ein anschwellendes Rauschen zur Drehung, Schlag zur Landung (3,0 s) und zur
    Schlusspose (3,3 s). Nur Rhythmus, keine Melodie. Eigene Synthese, keine Aufnahme."""
    buf = silence(3.75)
    kick = sweep(125, 48, 0.2, 0.09, 0.15)
    clap = silence(0.2)
    for k, at in enumerate((0.0, 0.011, 0.024)):
        mix(clap, at, shape(bandpass(noise(0.16), 1500, 1.1), 0.001, 0.012 if k < 2 else 0.05), 1.0)
    hat = shape(bandpass(noise(0.06), 7500, 0.8), 0.001, 0.016)
    mix(buf, 0.25, hat, 0.35)
    for k in range(4):
        at = 0.5 + 0.5 * k
        mix(buf, at, kick, 1.0)
        if k % 2:
            mix(buf, at, clap, 0.9)
        mix(buf, at + 0.25, hat, 0.5)
        if k < 3:
            mix(buf, at + 0.375, hat, 0.25)
    mix(buf, 2.35, whoosh(0.6, 400, 2200, 0.8), 0.7)
    mix(buf, 3.0, kick, 1.1)
    for at in (3.15, 3.225):
        mix(buf, at, hat, 0.4)
    mix(buf, 3.3, kick, 0.8)
    mix(buf, 3.3, clap, 1.0)
    return buf


def tropfen():
    """Eine Träne tropft in die Pfütze (Emote „Weinen“): kurzes, nach oben rutschendes „Plipp“, dahinter ein leiseres zweites."""
    buf = silence(0.3)
    for at, low, high, amp in ((0.0, 620, 1500, 1.0), (0.09, 900, 1900, 0.35)):
        phase = 0.0
        drop = []
        for i in range(int(R * 0.12)):
            t = i / R
            phase += 2 * math.pi * (low + (high - low) * min(1.0, t / 0.05) ** 2) / R
            drop.append(math.sin(phase) * min(1.0, t / 0.002) * math.exp(-t / 0.022))
        mix(buf, at, drop, amp)
    return buf


def scharren():
    """Der Bauch rutscht über den Boden (Emote „Wurm“): weiches Rauschen, das an- und abschwillt, mit etwas Körnung."""
    buf = silence(0.42)
    low = deep = grain = 0.0
    for i in range(len(buf)):
        t = i / R
        x = random.uniform(-1, 1)
        low += (x - low) * 0.22  # dumpf (Stoff), darunter der Rumpelanteil weg
        deep += (low - deep) * 0.035
        if i % 180 == 0:
            grain = random.uniform(0.55, 1.0)
        swell = math.sin(math.pi * min(1.0, t / 0.4)) ** 1.5 * (0.75 + 0.25 * math.sin(2 * math.pi * 11 * t))
        buf[i] = (low - deep) * swell * grain
    return buf


def sand_rieseln():
    """Ein Sandfeld bricht weg (Sand Run): dumpfer Ruck, dann rieselt es, zum Ende hin feiner und leiser."""
    buf = silence(0.55)
    low = body = 0.0
    for i in range(len(buf)):
        t = i / R
        x = random.uniform(-1, 1)
        low += (x - low) * (0.42 - 0.2 * min(1.0, t / 0.5))
        body += (x - body) * 0.03
        grain = 1.0 if random.random() < 0.35 else 0.45  # einzelne Körner statt glattem Rauschen
        buf[i] = (low - body) * grain * min(1.0, t / 0.012) * math.exp(-t / 0.17) + 2.6 * body * math.exp(-t / 0.05)
    return buf


def sprung_bereit():
    """Der Sprung ist wieder geladen (Sand Run): zwei kurze helle Töne nach oben, weich angeschlagen und schnell weg."""
    return notes(0.3, 0.07, (0.0, 1319), (0.06, 1976))


def sprung_gesperrt():
    """Der Sprung lädt noch (Sand Run): ein dumpfes, kurzes „Bup“ nach unten, mit etwas Oberton für kleine Lautsprecher."""
    buf = silence(0.2)
    phase = 0.0
    for i in range(len(buf)):
        t = i / R
        phase += 2 * math.pi * (195 + 150 * math.exp(-t / 0.03)) / R
        tone = math.sin(phase) + 0.55 * math.sin(2 * phase) + 0.3 * math.sin(3 * phase)
        buf[i] = tone * min(1.0, t / 0.003) * math.exp(-t / 0.055)
    return buf


def plopp():
    """Der Kopf geht ab oder rastet ein (Emote „Kopfkreisel“): ein Korken, kurz und hohl, mit etwas Luft dahinter."""
    buf = silence(0.26)
    phase = 0.0
    air = 0.0
    for i in range(len(buf)):
        t = i / R
        phase += 2 * math.pi * (190 + 620 * min(1.0, t / 0.045) ** 1.5) / R
        body = (math.sin(phase) + 0.3 * math.sin(2 * phase)) * min(1.0, t / 0.0015) * math.exp(-t / 0.032)
        air += (random.uniform(-1, 1) - air) * 0.3
        buf[i] = body + 0.35 * air * math.exp(-t / 0.018)
    return buf


def wusch():
    """Luft an der drehenden Kugel (Emote „Kopfkreisel“): Rauschen, das heller und wieder dunkler wird."""
    buf = silence(0.36)
    low = deep = 0.0
    for i in range(len(buf)):
        f = min(1.0, i / R / 0.34)
        k = 0.05 + 0.3 * math.sin(math.pi * f ** 0.7) ** 2
        low += (random.uniform(-1, 1) - low) * k
        deep += (low - deep) * 0.05
        buf[i] = (low - deep) * math.sin(math.pi * f ** 0.6) ** 2
    return buf


def grunzen(pitch, seconds, snort):
    """Ein „Oink“ (Emote „Oink“): raue Stimme (Impulszug mit Zittern) und Schnauben, geformt von drei Resonanzen, die von
    „o“ nach „i“ wandern, am Ende geht der Mund zu („nk“). pitch: Grundton in Hz, snort: Anteil Schnauben."""
    states = [[0.0, 0.0] for _ in range(3)]
    # Resonanzen (Hz) am Anfang und Ende, Breite (Hz), Stärke
    formants = ((480, 330, 90, 1.0), (850, 2000, 150, 0.8), (2350, 2800, 260, 0.3))
    out = []
    phase = 0.0
    wobble = 0.0
    last = 0.0
    for i in range(int(R * seconds)):
        t = i / R
        p = t / seconds
        wobble += 0.004 * (random.uniform(-1, 1) - wobble)
        f0 = pitch * (0.85 + 0.45 * math.sin(math.pi * min(1.0, p * 1.15)) ** 1.5) * (1 + 2.5 * wobble)
        phase += f0 / R
        cycle = int(phase)
        rasp = 1.0 if cycle % 2 else 0.6  # jeder zweite Impuls schwächer: das macht die Stimme schweinisch rau
        x = rasp * math.exp(-(phase - cycle) * 7) - 0.14 + snort * random.uniform(-1, 1) * (0.35 + 0.65 * math.exp(-(phase - cycle) * 3))
        glide = min(1.0, max(0.0, (p - 0.3) / 0.4))
        glide = glide * glide * (3 - 2 * glide)
        y = 0.0
        for state, (a, b, width, amp) in zip(states, formants):
            f = a * (b / a) ** glide
            r = math.exp(-math.pi * width / R)
            v = x * (1 - r) * 2 + 2 * r * math.cos(2 * math.pi * f / R) * state[0] - r * r * state[1]
            state[1], state[0] = state[0], v
            y += amp * v * math.sin(2 * math.pi * f / R) * 4
        lips = y - 0.95 * last  # Abstrahlung am Mund: heller, kein Gleichanteil
        last = y
        out.append(lips * min(1.0, t / 0.012) * min(1.0, (1 - p) / 0.22) ** 1.3)
    return out


def oink_1():
    return grunzen(118, 0.36, 0.5)


def oink_2():
    return grunzen(126, 0.33, 0.6)


def oink_3():
    return grunzen(110, 0.39, 0.55)


def fahrradklingel():
    """Fahrradklingel: zweimal „Rrring“. Der Klöppel schlägt je Hebeldruck schnell hintereinander an die Glocke."""
    buf = silence(1.0)
    for start in (0.0, 0.3):
        for i in range(7):
            hit = bell(2350 + 15 * (i % 2), 0.45, 0.16, ((1, 1.0), (1.51, 0.45), (2.32, 0.3), (3.4, 0.12)))
            mix(buf, start + i * 0.026, hit, 0.45 + 0.55 * math.sin(math.pi * (i + 1) / 8))
    return buf


SOUNDS = [mutation, laser, laser_treffer, laser_laden, schiffshupe, lampe_ton, lampe_klick, lampe_stufe, lampe_los, lampe_richtig, lampe_falsch, lampe_raus, lampe_tick,
          kritzel_stift, kritzel_radierer, kritzel_richtig,
          gong, ziel, checkpoint, runter, rempler, sprint, broeckeln, faellt, platsch, druck,
          frage, einloggen, antwort, richtig, falsch, versinken, lava, zischen, wackeln,
          eis_knackt, eis_bricht, verwandeln, pieps, fund, daneben, suche, farbe, item_da, item,
          rollen, wind, wind_leise, schieben, landung, boost, stroh, tung_trommel, tung_schlag, tung_wurf,
          flak_nachladen, flak_leer, flak_detonation, flak_treffer, kurbel,
          scheinwerfer_an, scheinwerfer, bomber, jaeger, todesklang, pissen, haufen, feuerzeug, demon_shot, bengalo, tanzbeat, tropfen, scharren, plopp, wusch, fahrradklingel, sand_rieseln, sprung_bereit, sprung_gesperrt, oink_1, oink_2, oink_3]
WAVS = [mutation, tung_trommel, tung_schlag, tung_wurf, todesklang, pissen, haufen, feuerzeug, demon_shot, bengalo, tanzbeat, tropfen, scharren, plopp, wusch, fahrradklingel, sand_rieseln, sprung_bereit, sprung_gesperrt, oink_1, oink_2, oink_3]
LOOPS = [pissen, kritzel_stift, kritzel_radierer, lava, rollen, wind, wind_leise, kurbel, scheinwerfer, bomber, jaeger]


def write(make):
    random.seed(1)
    buf = make()
    peak = max(map(abs, buf))
    fade = 0 if make in LOOPS else int(R * 0.01) # am Ende ausblenden, damit nichts knackt
    for i in range(fade):
        buf[-1 - i] *= i / fade
    pcm = array.array("h", [int(x / peak * 0.6 * 32767) for x in buf]).tobytes()
    if make in WAVS:
        with wave.open(str(OUT / (make.__name__ + ".wav")), "wb") as f:
            f.setparams((1, 2, R, 0, "NONE", ""))
            f.writeframes(pcm)
        print(make.__name__)
        return
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(OUT / (make.__name__ + ".ogg"))],
                   input=pcm, check=True)
    print(make.__name__)


wanted = sys.argv[1:]
for make in SOUNDS:
    if not wanted or make.__name__ in wanted:
        write(make)
