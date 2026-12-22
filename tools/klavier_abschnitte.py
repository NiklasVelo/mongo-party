#!/usr/bin/env python3
"""Setzt zusammenhängende Abschnitte aus Partituren: Ton (musik/melodie.ogg) und Melodie-Datei.

  V/bin/python tools/klavier_abschnitte.py QUELLORDNER [ID ...] [--nur-noten]
  python3 tools/klavier_karten_neu.py ID ...        # danach immer: macht daraus die Spielkarte

Regel (Josh): Jeder Abschnitt steht genau so am Stück im Original. Nichts zusammenkleben, nichts dazuerfinden;
ausgelassen werden höchstens Wiederholungen, die in den Noten als solche stehen. Er endet dort, wo die Musik
schließt, und dauert höchstens 3 Minuten.

Quellordner (Dateinamen und Herkunft):
  s23-1.krn             github.com/craigsapp/beethoven-piano-sonatas  kern/sonata23-1.krn
  (Die Mozart-Sonaten desselben Autors sind CC BY-NC-SA, also nicht kommerziell: nicht verwenden.)
  be1/*.csv             github.com/iis-mctl/mctl-symphony-dataset (MIT)  symbolic_symphony_set/be1/annotations/note
  beethoven_fifth_op67.mid, LVB_Sonate_57_3.mid, KV331_3_RondoAllaTurca.mid,
  Dans_l_antre_du_roi_de_la_montagne.mid    Mutopia Project (gemeinfrei)
Braucht music21 (für .krn) und ffmpeg.

Gespielt wird der oberste Ton der rechten Hand; schweigt sie, übernimmt die linke. Wie viele Tasten ein Ton
bekommt (0 = nur zu hören), entscheidet keys() je Stück.
"""
import csv
import json
import math
import pathlib
import sys

sys.dont_write_bytecode = True
from klavier_aus_midi import read_midi, write_track
from klavier_stuecke import octaves, parse, shift

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAD = 0.5


def grid(x, step):
    return abs(x / step - round(x / step)) * step < 0.02


# --- Quellen: [(Hand, Beat, Dauer, [Tonhöhen])], Taktanfänge {Taktnummer in der Quelle: Beat} ------------

def from_kern(path, order):
    """order: Indizes der Takte in der Datei, in Spielreihenfolge"""
    from klavier_aus_partitur import load, measures
    bars = measures(load(str(path), 2))
    out, starts, base = [], {}, 0.0
    for i in order:
        number, length, notes = bars[i]
        starts.setdefault(i, base)
        out += [(hand, round(base + at, 4), dur, ps) for hand, at, dur, ps in notes]
        base += length
    return out, starts


def from_midi(path, first, last, step=0.25):
    """Beats first bis last (ausschließlich) der Datei; gezählt wird ab first"""
    tracks, division, _ = read_midi(path.read_bytes())
    out = []
    for hand, (_name, notes) in enumerate(t for t in tracks if t[1]):
        chords = {}
        for tick, dur, pitch, _v, _c in notes:
            beat = tick / division
            if first - 0.01 <= beat < last - 0.01:
                at = round(beat / step) * step if grid(beat, step) else round(beat, 4)
                chords.setdefault((at, round(dur / division, 3)), []).append(pitch)
        out += [(hand, at - first, dur, ps) for (at, dur), ps in chords.items()]
    return out


# --- Melodie und Begleitung ---------------------------------------------------------------------------

def split(events, fill):
    """({Beat: [Ton, Dauer, Hand, Zahl der Töne rechts]}, Begleitung [(Beat, Dauer, Ton, Hand)]).
    fill(beat, ton, letzter Ton): Darf die linke Hand hier übernehmen, wenn die rechte schweigt?"""
    right = {}
    for hand, at, dur, ps in events:
        if hand == 0:
            for p in ps:
                right.setdefault(at, {})[p] = max(dur, right.get(at, {}).get(p, 0))
    line = {at: [max(ps), ps[max(ps)], 0, len(ps)] for at, ps in right.items()}
    spans = sorted((at, at + max(ps.values())) for at, ps in right.items())
    left = {}
    for hand, at, dur, ps in events:
        if hand == 1:
            for p in ps:
                left.setdefault(at, {})[p] = max(dur, left.get(at, {}).get(p, 0))
    for at, ps in sorted(left.items()):
        if at in line or any(a < at < b - 0.02 for a, b in spans):
            continue
        before = [b for b in line if b < at]
        last = line[max(before)][0] if before else None
        if fill(at, max(ps), last):
            line[at] = [max(ps), ps[max(ps)], 1, 0]
    backing = [(at, d, p, 0) for at, ps in right.items() for p, d in ps.items() if p != line[at][0]]
    backing += [(at, d, p, 1) for at, ps in left.items() for p, d in ps.items()
                if not (at in line and line[at][2] == 1 and p == line[at][0])]
    return line, backing


def roll(line, backing, at):
    """Gerollter Akkord: vier schnelle Anschläge von unten nach oben, der Melodieton liegt auf dem Schlag."""
    top = line[at]
    chord = sorted((e for e in backing if e[0] == at and e[2] < top[0]), key=lambda e: e[2])
    for e in [e for e in backing if e[0] == at]:
        backing.remove(e)
    groups = [[], [], []]
    for i, e in enumerate(chord):
        groups[i * 3 // len(chord)].append(e)
    for i, group in enumerate(groups):
        start = at - 0.375 + 0.125 * i
        high = group[-1]
        line[start] = [high[2], high[1] + at - start, 1, 0]
        backing += [(start, d + at - start, p, hand) for _a, d, p, hand in group[:-1]]


def build(track_id, spec, only_notes):
    line, backing = split(spec["events"], spec.get("fill", lambda at, p, last: p != last or grid(at, 1)))
    clock, keys = spec["clock"], spec["keys"]
    soft = set()
    for at, pitch in spec.get("extra", ()):               # Töne der Begleitung, die man zusätzlich spielt
        if at in line:
            continue
        if at >= spec.get("soft_extra", math.inf):         # laufende Begleitung bleibt leiser als die Melodie
            soft.add(at)
        found = next(e for e in backing if e[0] == at and e[2] == pitch)
        backing.remove(found)
        line[at] = [pitch, found[1], 1, 0]
    for at in spec.get("rolls", ()):
        roll(line, backing, at)
    rows = []
    for at, (pitch, dur, hand, count) in sorted(line.items()):
        k = keys(at, pitch, dur, hand, count, line)
        for r in spec.get("rolls", ()):
            if -0.01 < r - at < 0.4:
                k = 14 - round((r - at) / 0.125)
        if hand and spec.get("short_left"):              # Tremolo-Puls: anschlagen, nicht halten
            dur = min(dur, 0.5)
        rows.append([round(PAD + clock(at), 3), round(at, 4), pitch, round(clock(at + dur) - clock(at), 3), k])
    text = [json.dumps(r) for r in rows]
    path = ROOT / f"tools/klavier_melodien/{track_id}.json"
    path.write_text('{\n\t"tempo": %g, "viertel": 1, "takt": %g,\n\t"noten": [\n\t\t%s\n\t]\n}\n' % (
        spec["tempo"], spec["takt"], ",\n\t\t".join(", ".join(text[i:i + 6]) for i in range(0, len(text), 6))),
        encoding="utf-8")
    print(track_id, len(rows), "Melodietöne, letzter Anschlag bei", rows[-1][0], "s")
    if only_notes:
        return
    bass = spec.get("bass", lambda at: 0.5)
    sound = [(PAD + clock(at), clock(at + d) - clock(at), p, 0.6 if at in soft else 1.0) for at, (p, d, _h, _c) in sorted(line.items())]
    low = [(PAD + clock(at), clock(at + d) - clock(at), p, bass(at) if hand else 0.55) for at, d, p, hand in sorted(backing)]
    chart = [[float(i), 1] for i in range(12)]  # Platzhalter, die Karte macht klavier_karten_neu.py
    write_track(track_id, dict(spec["meta"], lizenz="Komposition gemeinfrei, Ton CC0"), chart, sound, low)


def steady(tempo, holds=()):
    """Beat -> Sekunden, mit Fermaten [(Beat, Sekunden)]"""
    return lambda beat: beat * 60 / tempo + sum(s for at, s in holds if beat > at + 1e-6)


# --- Die Stücke -------------------------------------------------------------------------------------------

def fuenfte(src):
    """Reprise und Coda: Takt 248 bis zum Ende des Satzes (in der Datei Beat 494,5 bis 1010)"""
    first = 494.5
    events = from_midi(src / "beethoven_fifth_op67.mid", first, 1010)
    events = [(h, at, 8 if at == 1009 - first else d, ps) for h, at, d, ps in events]
    bar = lambda t, at=0.0: 2 * (t - 1) + at - first     # Takt der Datei
    holds = [(bar(249), 1.0), (bar(251), 1.6), (bar(269, 1), 0.8), (bar(482, 1), 1.0), (bar(484, 1), 1.0)]
    whole = [(bar(248), bar(256)), (bar(482, 1.5), bar(494, 1.5))]   # hier kommt das Motiv Ton für Ton

    def keys(at, pitch, _dur, hand, count, line):
        if not grid(at + first, 0.5):
            return 0
        same = lambda b: b in line and line[b][0] == pitch
        if not any(a <= at < b for a, b in whole):
            start = at
            while same(start - 0.5):
                start -= 0.5
            end = at
            while same(end + 0.5):
                end += 0.5
            length = (end - start) * 2 + 1
            if length > 4 and not grid(at + first, 1):
                return 0                                  # langes Pochen auf einem Ton: Viertel
            if 3 <= length <= 4 and at == start and not grid(at + first, 1):
                return 0                                  # da-da-daa: das erste Achtel ist nur zu hören
            if length < 3 and (at + first) % 2 == 0.5 and at - 0.5 in line and at + 0.5 in line:
                return 0                                  # Achtelläufe
        if at in (bar(249), bar(251), bar(505, 1), bar(482, 1), bar(484, 1)):
            return 3
        if count >= 4 and grid(at + first, 2):
            return 3 if at > bar(494) or bar(280) > at else 2
        return 2 if hand == 0 and count >= 3 and grid(at + first, 1) else 1

    return {"events": events, "clock": steady(216, holds), "tempo": 216, "takt": 2, "keys": keys,
            "fill": lambda at, p, last: grid(at + first, 0.5), "bass": lambda at: 0.55,
            "meta": {"titel": "5. Sinfonie, 1. Satz (Reprise)", "komponist": "Ludwig van Beethoven (1770–1827)",
                     "quelle": "Klavierauszug (Augener), Notensatz Mutopia Project (gemeinfrei), Takt 248 bis Schluss, "
                               "umgesetzt mit tools/klavier_abschnitte.py"}}


def appassionata(src):
    """1. Satz: Auftakt bis Takt 65, die ganze Exposition (Schluss in as-Moll, vor dem Wechsel nach E)"""
    events, starts = from_kern(src / "s23-1.krn", range(0, 66))
    end = starts[65] + 4.5
    events = [e for e in events if e[1] < end - 0.01]
    bar = lambda t, at=0.0: starts[t] + at
    where = lambda at: max((t for t in starts if starts[t] <= at + 1e-6))
    holds = [(bar(4, 1), 0.8), (bar(8, 1), 0.8), (bar(16, 0), 0.6)]
    knock = (10, 12, 13)                                  # Des-Des-Des-C in der linken Hand

    def fill(at, pitch, last):
        t = where(at)
        x = at - starts[t]
        return grid(x, 0.5) and (t in knock or pitch != last and t not in range(24, 36) or grid(x, 1.5))

    struck = {}                                           # Beat -> alle Töne, die dort zusammen angeschlagen werden
    for _hand, at, _dur, ps in events:
        struck.setdefault(at, set()).update(ps)

    def keys(at, _pitch, dur, hand, count, line):
        t = where(at)
        x = round(at - starts[t], 3)
        size = len(struck.get(at, ()))
        if t == 0 or t in (1, 5) and x == 0:
            return 1 if t == 0 else 2                     # tiefer Grundton in beiden Händen
        if t in knock and x == 3:
            return 2                                      # das C, auf dem das Klopfen landet
        if t in (53, 57) and 0 < x < 4.5:
            return 1 if grid(x, 0.75) else 0              # Triller Des-E
        if not grid(x, 0.5):                              # Sechzehntel: nur als Auftakt zu einer schweren Zeit
            return 1 if grid(x + 0.25, 1.5) and (at - 0.25 not in line or 24 <= t <= 35) else 0
        if t in (18, 65) and x == 0:
            return 3                                      # Zielakkord des Laufs und Schluss
        if t == 17 and x == 5.5:
            return 1                                      # Auftakt dazu: Platz für den vollen Griff
        if t in (17, 20, 22):                             # Akkordschläge der rechten Hand, dazwischen die linke
            return 1 if hand else 3 if count >= 3 else 2 if count == 2 else 1
        if 24 <= t <= 35 and hand:                        # durchlaufende Achtel, darin die Akkorde des Klopfmotivs
            return 2 if size >= 2 else 1
        if 35 <= t <= 40:
            return 2 if count >= 2 and grid(x, 1.5) and dur > 1 else 1   # Seitenthema in Oktaven
        if 51 <= t <= 60:
            return 2 if size >= 3 and grid(x, 1.5) else 1
        # Sonst so viele Tasten, wie der Akkord im Original Gewicht hat (beide Hände zusammen)
        return 3 if size >= 4 or count >= 3 else 2 if size == 3 or count == 2 else 2 if t >= 61 and hand and size >= 2 else 1

    # Synkopen in Takt 17, 20, 22: Die Schläge der linken Hand dazwischen spielt man mit
    beats = [(bar(t, x), p) for t, p in ((17, 41), (20, 48), (22, 48)) for x in (1, 2, 3, 4, 5)]
    # Takt 24 bis 35: Die Achtel der linken Hand laufen durch, auch unter den langen Akkorden
    for hand, at, _dur, ps in events:
        if hand and bar(24) <= at < bar(35, 4.5):
            beats.append((at, max(ps)))
    spec = {"events": events, "clock": steady(156, holds), "tempo": 156, "takt": 6, "keys": keys, "fill": fill,
            # Die Basstöne tragen den Anfang: Dort und beim Klopfmotiv ist die linke Hand kräftiger.
            "bass": lambda at: 0.95 if where(at) <= 8 or where(at) in (16, 18, 19) else 0.5,
            "extra": beats, "soft_extra": bar(24),
            "meta": {"titel": "Appassionata, 1. Satz (Exposition)", "komponist": "Ludwig van Beethoven (1770–1827)",
                     "quelle": "Klaviersonate Nr. 23 op. 57, Ausgabe Durand 1915 (gemeinfrei), digitalisiert von Craig Sapp "
                               "(github.com/craigsapp/beethoven-piano-sonatas), Takt 1–65, umgesetzt mit "
                               "tools/klavier_abschnitte.py"}}
    return spec


def finale(src):
    """3. Satz: Reprise ab dem Dominantakkord (Takt 206) mit 2. Klammer und das Presto bis zum Schluss"""
    first = 790                                           # Takt 206 im zweiten Durchgang der Datei
    events = from_midi(src / "LVB_Sonate_57_3.mid", first, 1200)
    # Zwei Tippfehler der Datei: Des-Dur-Lauf mit c statt des, Triller mit g statt ges
    fix = {906.5 - first: (84, 85), 923.75 - first: (91, 90)}
    events = [(h, at, d, [fix[at][1] if h == 0 and at in fix and q == fix[at][0] else q for q in ps])
              for h, at, d, ps in events]
    presto = 204
    clock = lambda b: b * 60 / 132 if b <= presto else presto * 60 / 132 + (b - presto) * 60 / 176
    end = max(at for _h, at, _d, _p in events)
    events = [(h, at, 4 if at == end else d, ps) for h, at, d, ps in events]
    solo = 12

    def keys(at, pitch, _dur, hand, count, line):
        x = round(at % 2, 3)
        if not grid(x, 0.5):                              # Sechzehntel nur vor der Eins, wenn sie allein stehen
            return 1 if x == 1.75 and at < presto and at - 0.25 not in line and at + 0.25 in line else 0
        if at < solo and hand == 0 or at >= end - 4.01 and x == 0:
            return 3
        if at >= presto and count >= 3:
            same = at - 0.5 in line and line[at - 0.5][3] >= 3
            return 3 if x == 0 and not same else 2 if x == 0 else 1
        if count >= 4:
            return 3 if x == 0 else 2 if grid(x, 1) else 1
        if count >= 2 and hand == 0 and grid(x, 1):
            return 2
        return 1

    return {"events": events, "clock": clock, "tempo": 132, "takt": 2, "keys": keys,
            "fill": lambda at, p, last: grid(at, 0.5) and (p != last or grid(at, 1)),
            "meta": {"titel": "Appassionata, 3. Satz (Reprise und Presto)", "komponist": "Ludwig van Beethoven (1770–1827)",
                     "quelle": "Klaviersonate Nr. 23 op. 57, Ausgabe Breitkopf & Härtel, Notensatz Stelios Samelis, "
                               "Mutopia Project (gemeinfrei), ab Takt 206 bis Schluss, umgesetzt mit "
                               "tools/klavier_abschnitte.py"}}


# Türkischer Marsch, in Vierteln ab Beginn: Lauf in fis-Moll, gebrochene Oktaven, Schnitt vor der Coda
RUN, OCTAVES, CUT = (64, 112), 176, 191


def marsch(src):
    """Das ganze Stück mit Coda, ohne die Wiederholungen. Die 1. Klammer vor der Coda (ein Viertel) entfällt."""
    path = src / "KV331_3_RondoAllaTurca.mid"
    events = from_midi(path, 0, CUT) + [(h, at + CUT, d, ps) for h, at, d, ps in from_midi(path, CUT + 1, 400)]
    end = max(at for _h, at, _d, _p in events)
    events = [(h, at, 3 if at == end else d, ps) for h, at, d, ps in events]

    def keys(at, _pitch, dur, hand, count, _line):
        x = round((at - 1) % 2, 3)                        # Platz im Takt (das Stück beginnt mit einem Viertel Auftakt)
        if not grid(x, 0.25):
            return 0
        if OCTAVES <= at < CUT and not grid(x, 0.5):
            return 0                                      # gebrochene Oktaven: der untere Ton
        if RUN[0] <= at < RUN[1] and x % 1 == 0.75 or at >= CUT and not grid(x, 0.5) and x != 1.75:
            return 0                                      # Dauerlauf in fis-Moll: drei von vier Sechzehnteln
        if at >= CUT and hand == 0 and count >= 3 and x == 0:
            return 3
        if hand == 0 and count >= 2 and grid(x, 1):
            return 2
        return 2 if hand == 0 and count == 1 and dur >= 1 and x == 0 else 1

    return {"events": events, "clock": steady(112), "tempo": 112, "takt": 2, "keys": keys,
            "fill": lambda at, p, last: grid(at, 0.5),
            "meta": {"titel": "Türkischer Marsch", "komponist": "Wolfgang Amadeus Mozart (1756–1791)",
                     "quelle": "Klaviersonate KV 331, 3. Satz, Notensatz Rune Zedeler und Chris Sawer, "
                               "Mutopia Project (gemeinfrei), ganz, ohne Wiederholungen, umgesetzt mit "
                               "tools/klavier_abschnitte.py"}}


def bergkoenig(src):
    """Das ganze Stück, immer schneller (poco a poco stringendo)"""
    raw = from_midi(src / "Dans_l_antre_du_roi_de_la_montagne.mid", 0, 400)
    # Vorschläge schieben die Schlussakkorde in der Datei: zurück auf den Schlag, sie selbst nur zu hören
    chords = sorted(at for h, at, d, ps in raw if h == 0 and at >= 292 and len(ps) >= 2 and max(ps) >= 90)
    events = []
    for hand, at, dur, ps in raw:
        if hand == 0 and at >= 292 and not grid(at, 0.5) or hand == 0 and at >= 330:
            target = min((c for c in chords if c >= at - 0.01), default=at)
            at = round(at - target + round(target), 3)
        # Zwei Tippfehler der Datei (Takt 43 und 45, vergleiche Takt 27 und 29)
        if hand == 0 and at == 42 * 4 + 3:
            ps = [64 if p == 65 else p for p in ps]
        if hand == 0 and at == 44 * 4 + 1:
            ps = [62 if p == 64 else p for p in ps]
        events.append((hand, at, dur, ps))
    end = max(at for _h, at, _d, _p in events)
    events = [(h, at, 4 if at == end else d, ps) for h, at, d, ps in events]
    slow, fast = 124.0, 182.0
    rise = (fast - slow) / end
    clock = lambda x: 60 / rise * math.log(1 + rise * x / slow)

    def keys(at, pitch, _dur, hand, count, _line):
        if not grid(at, 0.5):
            return 0
        if at >= 292 and hand == 0 and count >= 2 and pitch >= 90 and grid(at, 1):
            return 3
        t = int(at // 4) + 1
        if t >= 26 and hand == 0 and count >= 2 and grid(at, 2 if t >= 50 else 1):
            return 2
        return 1

    return {"events": events, "clock": clock, "tempo": 150, "takt": 4, "keys": keys,
            "fill": lambda at, p, last: grid(at, 1), "bass": lambda at: 0.5,
            "meta": {"titel": "In der Halle des Bergkönigs", "komponist": "Edvard Grieg (1843–1907)",
                     "quelle": "Klavierfassung (The University Society, 1918), Notensatz Coyau, Mutopia Project "
                               "(gemeinfrei), ganz, umgesetzt mit tools/klavier_abschnitte.py"}}


def neunte(src):
    """9. Sinfonie, 1. Satz: Takt 1 bis 67 aus allen Orchesterstimmen. Dort führt die Melodie g-f-e auf den A-Dur-
    Akkord (Dominante); statt weiterzulaufen löst er sich hier in den d-Moll-Akkord mit d in der Oberstimme auf."""
    text = [
        "r:2", "r:1.875 e5:.125", "a4:1 r:.875 a4:.125", "e4:1 r:.875 e4:.125", "a3:1 r:1",               # 1-5
        "r:1.875 a5:.125", "e5:1 r:.875 e5:.125", "a4:1 r:.875 e4:.125", "e4:1 r:1", "r:2",
        "r:.875 a5:.125 e5:.5 r:.375 e5:.125", "a4:.5 r:.375 a4:.125 e4:.5 r:.375 e4:.125",               # 11-12
        "a3:.25 a5 a5 e5 r e5 e5 a4", "r:.25 a4 a4 e4 r e4 e4 a3",                                         # 13-14
        "r:.25 a5 a5 a4 a4 a3 a3 a4", "a4:.25 a5 a5 a4 a4 a5 a4 r:.125 d6",                                # 15-16
        "a5:1.875 f5:.125", "d5:.875 a4:.125 f4:.75 a4:.125 f4", "d4:1.25 f5:.25 e5 d5",                    # 17-19
        "a5:.5 g5 e5 a5", "d5:.75 r:.25 e5:.75 r:.25", "f5:.75 r:1.25", "g5:.75 r:.25 a5:.75 r:.25",         # 20-23
        "bb5:3.5 a5:.5", "g5:.5 f5 eb5 d5", "c#5:.5 a4:.375 a4:.125 a4:.5 a4",                              # 24-27
        "g5:1 e5:.875 f5:.125", "f5:.5 a4:.375 a4:.125 a4:.5 a4", "a5:1 f5:.875 g5:.125",                    # 28-30
        "g5:.5 r:.5 bb5:2 d6:2 f5:.5 r:.5", "a5:1.25 bb5:.125 a5 g5 f5 e5 d5",                              # 31-34
        "c#5:.125 d5 c5 bb4 a4 g4 f4 e4 d4:.5 r:.5", "r:1.875 d5:.125",                                     # 35-36
        "a4:1 r:.875 a4:.125", "d4:1 r:.875 a3:.125", "d3:1 r:1", "r:1.875 a5:.125",                         # 37-40
        "d5:1 r:.875 d5:.125", "a4:1 r:.875 a3:.125", "d3:1 r:1", "r:2",                                     # 41-44
        "r:.875 a5:.125 d5:.5 r:.375 d5:.125", "a4:.5 r:.375 a4:.125 d4:.5 r:.375 a3:.125",                # 45-46
        "d3:.25 a5 a5 d5 r d5 d5 a4", "r:.25 a4 a4 d4 r a3 a3 d3",                                          # 47-48
        "r:.25 d6 d6 d5 d5 d4 d4 d5", "d5:.25 d4 d4 d5 d4 d5 d4 r:.125 bb5",                                # 49-50
        "f5:1.875 d5:.125", "bb4:.875 f4:.125 d4:.75 f4:.125 d4", "bb3:1.25 d5:.25 c5 bb4",                 # 51-53
        "f5:.5 eb5 c5 f5", "d5:.5 r:.75 f5:.25 eb5 d5", "bb5:.25 f6 eb6 d6 bb5:.5 r:.5",                     # 54-56
        "e5:.5 r:.75 g5:.25 f5 e5", "c#6:.25 g6 f6 e6 c#6:.5 r:.5", "f5:.5 r:.75 a5:.25 g5 f5",              # 57-59
        "d6:.25 a6 g6 f6 d6 a5 g5 f#5", "d6:.25 a6 g6 f#6 d6 bb5 a5 g5", "d6:.25 bb4 a4 g4 f5 f5 e5 d5",     # 60-62
        "a5:2", "g5:.5 f5 e5 d5", "c#5:.5 d5 e5 f5", "g5:.75 r:.25 f5:.75 r:.25", "e5:.75 r:.25 d5:5",         # 63-67
    ]
    melody, _end = parse(" | ".join(text))
    bar = lambda t, at=0.0: 2 * (t - 1) + at
    last = bar(67, 1)
    assert melody[-1][0] == last, melody[-1]
    tune = {at: ps[0] for at, _d, ps in melody}
    parts = {}
    for path in sorted((src / "be1").glob("*.csv")):
        for row in csv.DictReader(path.open()):
            at, dur, p = round(float(row["onset"]), 3), float(row["duration"]), int(float(row["midi_number"]))
            if at > bar(67) or dur <= 0 or tune.get(at) == p:
                continue
            dur = min(dur, bar(67, 0.75) - at)
            parts.setdefault(at, {})[p] = max(dur, parts.get(at, {}).get(p, 0))
    events = [(0, at, d, ps) for at, d, ps in melody]
    # Begleitung nie höher als die Melodie (Flöten verdoppeln oft die obere Oktave)
    for at, ps in parts.items():
        sounding = max((m for m in melody if m[0] <= at), key=lambda m: m[0], default=(0, 0, [76]))
        events += [(1, at, d, [p]) for p, d in ps.items() if p < max(sounding[2][0], 69)]
    events += [(1, last, 5, [38, 45, 50, 57, 62, 65, 69])]
    onsets = sorted(tune)
    free = lambda at: min((b - at for b in onsets if b > at), default=9) >= 0.8
    rolls = [bar(22), bar(24), bar(33, 1), bar(67), last]
    big = {bar(21), bar(21, 1), bar(23), bar(23, 1), bar(27), bar(29), bar(31), bar(51), bar(55), bar(57), bar(59),
           bar(60), bar(61), bar(62), bar(63), bar(66), bar(66, 1)}

    def keys(at, _pitch, _dur, hand, _count, line):
        x = round(at % 0.25, 3)
        if x and at - 0.125 in line and int(at // 2) + 1 not in (18, 52):
            return 0                                      # Zweiunddreißigstel-Lauf in Takt 34/35: Sechzehntel
        if at in big or at == bar(17) or at == bar(35, 1):
            return 3
        if bar(54) > at >= bar(17) and grid(at, 1) and hand == 0 and at < bar(20) or bar(20) <= at < bar(21) and grid(at, 1):
            return 2
        if at in (bar(5), bar(9), bar(13), bar(39), bar(43), bar(47), bar(52), bar(53), bar(54), bar(54, 1), bar(56),
                  bar(58), bar(64), bar(65), bar(31, 1), bar(32, 1), bar(34)):
            return 2
        return 2 if int(at // 2) + 1 in (27, 29) and at % 2 == 1 else 1

    return {"events": events, "clock": steady(76), "tempo": 76, "takt": 2, "keys": keys, "rolls": rolls, "short_left": True,
            "fill": lambda at, p, last_p: grid(at, 1) and free(at),
            "bass": lambda at: 0.3 if at < bar(11) else 0.38,
            "meta": {"titel": "9. Sinfonie, 1. Satz (Hauptthema)", "komponist": "Ludwig van Beethoven (1770–1827)",
                     "quelle": "Takt 1–67 aus den Einzelstimmen des S3-Datensatzes (iis-mctl/mctl-symphony-dataset, MIT), "
                               "Schlussakkord d-Moll ergänzt, umgesetzt mit tools/klavier_abschnitte.py"}}


def ode(_src):
    """Das Freudenthema in seiner Originalform (24 Takte: A A' B A' B A') zweimal, wie die 3. und 4. Strophe"""
    line = "f#4:1 f#4 g4 a4 | a4 g4 f#4 e4 | d4 d4 e4 f#4 |"
    close = "e4:1.5 d4:.5 d4:2 |"
    first = line + "f#4:1.5 e4:.5 e4:2 |" + line + close
    # Das letzte f# im 4. Takt von B ist vorgezogen und klingt in den nächsten Takt hinein
    second = ("e4:1 e4 f#4 d4 | e4:1 f#4:.5 g4 f#4:1 d4 | e4:1 f#4:.5 g4 f#4:1 e4 | d4:1 e4 a3 f#4:2"
              "f#4:1 g4 a4 | a4 g4 f#4 e4 | d4 d4 e4 f#4 |").replace("f#4:2f#4", "f#4:2 f#4") + close
    chords = {"D": "d3 f#3 a3", "A": "a2 c#3 e3", "B": "b2 d3 f#3", "E": "e3 g#3 b3"}
    harmony = ("DDDADDAA DDDADDAD" + "ADADABEA DDDADDAD" * 2).replace(" ", "")
    events, extra = [], []
    for verse in range(2):
        start = 96.0 * verse
        notes, end = parse(first + second * 2, start)
        assert end == start + 96, end
        events += [(0, at, 3 if at == 190 else d, ps) for at, d, ps in (octaves(shift(notes, 12)) if verse else notes)]
        struck = {at for at, _d, _ps in notes}
        for i, name in enumerate(harmony):
            root, third, fifth = chords[name].split()
            low = root[:-1] + str(int(root[-1]) - 1)
            at = start + 2 * i
            text = f"{low}+{root}:1 {third}+{fifth}:1" if verse == 0 else f"{low}+{root}:.5 {fifth} {third} {fifth}"
            if at == 190:
                text = f"{low}+{root}+{third}+{fifth}:3"
            events += [(1, a, d, ps) for a, d, ps in parse(text, at)[0]]
            if verse and at + 1.5 not in struck and (i % 2 or i >= 40) and at < 190:
                extra.append((at + 1.5, parse(fifth, 0)[0][0][2][0]))

    def keys(at, _pitch, _dur, hand, _count, _line):
        t, x = int(at // 4) + 1, at % 4
        if hand:
            return 1
        if at == 190 or t in (24, 32, 40) and x == 2 or t in (25, 33, 41) and x == 0:
            return 3
        if t > 24 and (x == 0 or t >= 41 and x == 2):
            return 2
        return 2 if t in (8, 16) and x == 2 else 1

    return {"events": events, "clock": steady(118), "tempo": 118, "takt": 4, "keys": keys, "extra": extra,
            "fill": lambda at, p, last: False,
            "meta": {"titel": "Ode an die Freude", "komponist": "Ludwig van Beethoven (1770–1827)",
                     "quelle": "Thema aus dem 4. Satz der 9. Sinfonie, Begleitung von Hand gesetzt, umgesetzt mit "
                               "tools/klavier_abschnitte.py"}}


PIECES = {"neunte_sinfonie": neunte, "ode_an_die_freude": ode, "fuenfte_sinfonie": fuenfte, "appassionata": appassionata, "appassionata_finale": finale,
          "tuerkischer_marsch": marsch, "bergkoenig": bergkoenig}


def main():
    args = [a for a in sys.argv[1:] if a != "--nur-noten"]
    if not args or any(a not in PIECES for a in args[1:]):
        sys.exit(__doc__)
    for track_id in args[1:] or PIECES:
        spec = PIECES[track_id](pathlib.Path(args[0]))
        build(track_id, spec, "--nur-noten" in sys.argv)


if __name__ == "__main__":
    main()
