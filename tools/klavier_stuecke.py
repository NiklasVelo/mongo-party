#!/usr/bin/env python3
"""Erzeugt die mitgelieferten Klavier-Hero-Tracks (nur Python-Standardbibliothek + ffmpeg).

Aufruf: python3 tools/klavier_stuecke.py [NAME ...]      ohne NAME alle neu
        python3 tools/klavier_stuecke.py --nur-noten   nur noten.json, der Ton bleibt (ohne ffmpeg)

Alle Stücke sind gemeinfrei. Noten und Begleitung sind hier von Hand gesetzt, der Klavierton ist
berechnet (klavier_aus_midi.py). Es steckt also weder eine fremde Aufnahme noch eine fremde
Notenausgabe darin.

Schreibweise: "Ton:Beats", mehrere Töne mit +, r = Pause; die Dauer gilt bis zur nächsten Angabe.
"""
import sys

sys.dont_write_bytecode = True # kein __pycache__ im Projekt
from klavier_aus_midi import make_chart, write_track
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


PIECES = {
    "fuer_elise": (elise, "Für Elise", "Ludwig van Beethoven (1770–1827)"),
}


def build(track_id, only_notes=False):
    make, title, composer = PIECES[track_id]
    melody, backing, clock = make()
    sound = lambda notes, vel: [(PAD + clock(b), clock(b + d) - clock(b), p, vel if i == 0 else vel * 0.6)
                                for b, d, ps in notes for i, p in enumerate(ps)]
    chart = make_chart([(PAD + clock(b), b, max(ps), clock(b + d) - clock(b), 1) for b, d, ps in sorted(melody)])
    meta = {"titel": title, "komponist": composer, "lizenz": "Komposition gemeinfrei, Noten und Ton CC0",
            "quelle": "Von Hand gesetzt und berechnet mit tools/klavier_stuecke.py", "schwierigkeit": level_of(chart)}
    write_track(track_id, meta, chart, sound(melody, 1.0), sound(backing, 0.5),
                only_notes=only_notes)


if __name__ == "__main__":
    names = [arg for arg in sys.argv[1:] if arg != "--nur-noten"]
    for name in names or PIECES:
        build(name, "--nur-noten" in sys.argv)
