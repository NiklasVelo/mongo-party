#!/usr/bin/env python3
"""Erzeugt die mitgelieferten Klavier-Hero-Tracks (nur Python-Standardbibliothek + ffmpeg).

Aufruf: python3 tools/klavier_stuecke.py [NAME ...]      ohne NAME alle neu
        python3 tools/klavier_stuecke.py --nur-noten   nur noten.json, der Ton bleibt (ohne ffmpeg)

Alle Stücke sind gemeinfrei oder eigens für Mongo Party komponiert. Noten und Begleitung sind hier von Hand gesetzt, der Klavierton ist
berechnet (klavier_aus_midi.py). Es steckt also weder eine fremde Aufnahme noch eine fremde
Notenausgabe darin.

Schreibweise: "Ton:Beats", mehrere Töne mit +, r = Pause; die Dauer gilt bis zur nächsten Angabe.
"""
import json
import sys

sys.dont_write_bytecode = True # kein __pycache__ im Projekt
from klavier_aus_midi import ROOT, make_chart, write_track
from klavier_karte import level_of

STEPS = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
PAD = 0.5 # Stille vor dem ersten Ton


def pitch(name):
    """"c4", "f#4" oder "bb4" (b nach dem Tonnamen erniedrigt)"""
    return 12 * (int(name[-1]) + 1) + STEPS[name[0]] + name.count("#") - name[1:].count("b")


def parse(text, start=0.0):
    """[(Beat, Dauer, [Tonhöhen])] und der Beat danach"""
    beat, dur, out = start, 1.0, []
    for token in text.replace("|", " ").split():
        name, _, length = token.partition(":")
        dur = float(length) if length else dur
        if name != "r":
            out.append((beat, dur, [pitch(n) for n in name.split("+")]))
        beat += dur
    return out, beat


def shift(notes, semitones):
    return [(b, d, [p + semitones for p in ps]) for b, d, ps in notes]


def octaves(notes):
    return [(b, d, ps + [p - 12 for p in ps]) for b, d, ps in notes]


# --- Für Elise (Beethoven) ------------------------------------------------------------------

def elise(): # ein Beat = eine Sechzehntel, ein Takt = 6
    start = "e5:1 d#5 e5 b4 d5 c5 | a4:2 r:1 c4 e4 a4 |"
    theme = start + "b4:2 r:1 e4 g#4 b4 | c5:2 r:1 e4 e5 d#5 |" + start + "b4:2 r:1 e4 c5 b4 |"
    first, second = "a4:4 e5:1 d#5 |", "a4:2 r:1 b4 c5 d5 |"
    middle = ("e5:3 g4:1 f5 e5 | d5:3 f4:1 e5 d5 | c5:3 e4:1 d5 c5 | b4:2 r:1 e4 e5:2 |"
              "r:1 e5 e6:2 r:1 d#5 | e5:2 r:1 d#5 e5 d#5 |")
    right = "e5:1 d#5 |" + theme + first + theme + second + middle + theme + second + middle + theme + "a4:6"
    am, e = "a2:1 e3 a3 r:3 |", "e2:1 e3 g#3 r:3 |"
    low = "r:6 |" + am + e + am + "r:6 |" + am + e + am
    low_mid = "c3:1 g3 c4 r:3 | g2:1 g3 b3 r:3 |" + am + "e2:1 e3 e4 r:3 | r:6 | r:6 |"
    left = "r:2 |" + low * 2 + low_mid + low + low_mid + low
    melody, end = parse(right)
    backing, end_left = parse(left)
    assert end == end_left, (end, end_left)
    return melody, backing, lambda beat: beat * 0.205


# --- Mit dem Trecker zum Scheunenfest (eigenes Country-Stück) ----------------------------------

## Linke Hand je Takt: Wechselbass (Grundton, Akkord, Quinte, Akkord)
BOOM_CHICK = {"G": "g2:1 g3+b3+d4 d2 g3+b3+d4", "C": "c3:1 g3+c4+e4 g2 g3+c4+e4",
              "D": "d3:1 f#3+a3+d4 a2 f#3+a3+d4", "E": "e3:1 g#3+b3+d4 b2 g#3+b3+d4"}
## Basslauf statt der zweiten Takthälfte, wenn danach ein anderer Akkord kommt
WALK = {"GC": "a2:1 b2", "CG": "b2:1 a2", "GD": "b2:1 c#3", "DG": "e3:1 f#3", "CD": "c3:1 c#3", "DE": "d3:1 d#3"}
TRECKER_TEMPO = 132


def trecker(): # ein Beat = eine Viertel, ein Takt = 4
    intro = "d4:.5 e4 g4 a4 b4:1 d5 | e5:.5 d5 b4 a4 g4:2 | a4:.5 b4 a4 f#4 e4:1 f#4 | g4:3 r:1 |"
    verse = ("d4:.5 g4 g4 a4 b4:1 g4 | d5:1.5 e5:.5 d5:2 | c5:1 c5:.5 b4 a4:1 c5 | b4:1.5 a4:.5 g4:2 |"
             "d4:.5 g4 g4 a4 b4:1 d5 | e5:1.5 d5:.5 c5:2 | a4:1 a4:.5 b4 c5:1 a4 | g4:3 r:1 |")
    chorus = ("d5:.5 d5 e5 d5 b4:1 d5 | e5:.5 e5 g5 e5 c5:2 | d5:.5 b4 d5 b4 a4 g4 b4:1 | a4:2 d5:.5 c5 b4 a4 |"
              "b4:.5 d5 e5 d5 b4:1 d5 | e5:.5 e5 g5 e5 c5:1 e5 | d5:.5 c5 b4 a4 f#4:1 a4 | g4:3 r:1 |")
    verse_2 = ("d4:.5 g4 g4 a4 b4 a4 g4 b4 | d5:1.5 e5:.5 d5 b4 d5:1 | c5:.5 c5 d5 c5 a4 g4 a4 c5 | b4:1.5 a4:.5 g4:2 |"
               "d4:.5 g4 g4 a4 b4 a4 b4 d5 | e5:1.5 d5:.5 c5 d5 e5:1 | d5:.5 c5 a4 f#4 a4 b4 c5 a4 | g4:3 r:1 |")
    # Zerlegte Akkorde wie auf dem Banjo; der letzte Takt führt nach A-Dur
    banjo = ("g4:.5 b4 d5 g5 b4 d5 g5 d5 | g4 b4 d5 g5 e5 d5 b4:1 | g4:.5 c5 e5 g5 c5 e5 g5 e5 | b4 d5 g5 d5 b4 a4 g4:1 |"
             "g4:.5 b4 d5 g5 b4 d5 g5 d5 | g4 c5 e5 g5 e5 d5 c5 e5 | a4 d5 f#5 a5 f#5 d5 a4 c5 | b4 g#4 b4 d5 e5:2 |")
    # Schlussrefrain: durchgehende Achtel, einen Ton höher
    final = ("d5:.5 d5 e5 d5 b4 a4 b4 d5 | e5 e5 g5 e5 c5 d5 e5 g5 | d5 b4 d5 b4 a4 g4 a4 b4 | a4 b4 a4 f#4 d5 c5 b4 a4 |"
             "b4 d5 e5 d5 b4 a4 b4 d5 | e5 e5 g5 e5 c5 d5 e5 g5 | f#5 e5 d5 c5 b4 a4 f#4 a4 | g4 b4 d5 b4 g4 a4 b4 g4 |"
             "f#5 e5 d5 c5 b4 a4 f#4 a4 | g4+b4+d5+g5:1 r d4+f#4+a4+d5:1 r | g4+b4+d5+g5:3 r:1")
    melody, backing, beat = [], [], 0.0
    for right, chords in ((intro, "GGDG"), (verse, "GGCGGCDG"), (chorus, "GCGDGCDG"), (verse_2, "GGCGGCDG"),
                          (chorus, "GCGDGCDG"), (banjo, "GGCGGCDE"), (final, "GCGDGCDGD")):
        notes, end = parse(right, beat)
        low = []
        for i, chord in enumerate(chords):
            at, bar = beat + 4 * i, parse(BOOM_CHICK[chord], 0)[0]
            walk = WALK.get(chords[i:i + 2]) if i % 2 else None
            if walk:
                bar = bar[:2] + parse(walk, 2)[0]
            if right in (banjo, final): # Nachschläge auf den Achteln treiben an
                bar += [(b + 0.5, 0.4, ps) for b, _d, ps in bar if len(ps) > 1]
            low += [(at + b, min(d, 0.9), ps) for b, d, ps in bar]
        if right is final:
            stop = beat + 4 * len(chords)
            low += parse("g1+g2:1 r d2+d3:1 r | g1+g2+d3:3 r:1", stop)[0]
            notes = [(b, d, ps + [ps[0] - 12] if len(ps) == 1 and b % 1 == 0 else ps) for b, d, ps in notes]
            notes, low = shift(notes, 2), shift(low, 2)
        else:
            assert end == beat + 4 * len(chords), (beat, end)
        melody += notes
        backing += low
        beat = end
    # Griffe: Akkorde drei Tasten; die langen Zieltöne und im Schlussrefrain die Zählzeiten 1 und 3 zwei
    start = beat - 44
    keys = lambda b, d, ps: 3 if len(ps) > 2 else 2 if b >= 16 and d >= 2 or b >= start and b % 2 == 0 else 1
    write_melody("trecker_scheunenfest", TRECKER_TEMPO, melody, keys)
    return melody, backing, lambda b: b * 60 / TRECKER_TEMPO


def write_melody(track_id, tempo, melody, keys):
    """Melodie-Datei für klavier_karten_neu.py: [Sekunde, Beat, Tonhöhe, Dauer, Tasten] je Anschlag"""
    rows = [json.dumps([round(PAD + b * 60 / tempo, 3), b, max(ps), round(d * 60 / tempo, 3), keys(b, d, ps)])
            for b, d, ps in melody]
    (ROOT / f"tools/klavier_melodien/{track_id}.json").write_text(
        '{"tempo": %g, "viertel": 1, "takt": 4,\n "noten": [\n  %s\n ]}\n' % (tempo, ",\n  ".join(rows)), encoding="utf-8")


PIECES = {
    "fuer_elise": (elise, "Für Elise", "Ludwig van Beethoven (1770–1827)", "Komposition gemeinfrei, Noten und Ton CC0"),
    "trecker_scheunenfest": (trecker, "Mit dem Trecker zum Scheunenfest", "Mongo Party", "eigene Komposition"),
}


def build(track_id, only_notes=False):
    make, title, composer, license_text = PIECES[track_id]
    melody, backing, clock = make()
    sound = lambda notes, vel: [(PAD + clock(b), clock(b + d) - clock(b), p, vel if i == 0 else vel * 0.6)
                                for b, d, ps in notes for i, p in enumerate(ps)]
    chart = make_chart([(PAD + clock(b), b, max(ps), clock(b + d) - clock(b), 1) for b, d, ps in sorted(melody)])
    meta = {"titel": title, "komponist": composer, "lizenz": license_text,
            "quelle": "Von Hand gesetzt und berechnet mit tools/klavier_stuecke.py", "schwierigkeit": level_of(chart)}
    write_track(track_id, meta, chart, sound(melody, 1.0), sound(backing, 0.5),
                only_notes=only_notes)


if __name__ == "__main__":
    names = [arg for arg in sys.argv[1:] if arg != "--nur-noten"]
    for name in names or PIECES:
        build(name, "--nur-noten" in sys.argv)
