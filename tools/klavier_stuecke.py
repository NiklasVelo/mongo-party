#!/usr/bin/env python3
"""Erzeugt die mitgelieferten Klavier-Hero-Tracks (nur Python-Standardbibliothek + ffmpeg).

Aufruf: python3 tools/klavier_stuecke.py [NAME ...]      ohne NAME alle neu
        python3 tools/klavier_stuecke.py --nur-noten   nur noten.json, der Ton bleibt (ohne ffmpeg)

Alle Stücke sind gemeinfrei. Noten und Begleitung sind hier von Hand gesetzt, der Klavierton ist
berechnet (klavier_aus_midi.py). Es steckt also weder eine fremde Aufnahme noch eine fremde
Notenausgabe darin.

Schreibweise: "Ton:Beats", mehrere Töne mit +, r = Pause; die Dauer gilt bis zur nächsten Angabe.
"""
import math
import sys

sys.dont_write_bytecode = True # kein __pycache__ im Projekt
from klavier_aus_midi import make_chart, write_track

STEPS = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
PAD = 0.5 # Stille vor dem ersten Ton


def pitch(name):
    return 12 * (int(name[-1]) + 1) + STEPS[name[0]] + name.count("#")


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


# --- Ode an die Freude (Beethoven, 9. Sinfonie) -------------------------------------------

def ode():
    line = "f#4:1 f#4 g4 a4 | a4 g4 f#4 e4 | d4 d4 e4 f#4 |"
    theme = (line + "f#4:1.5 e4:.5 e4:2 |" + line + "e4:1.5 d4:.5 d4:2 |"
             "e4:1 e4 f#4 d4 | e4:1 f#4:.5 g4 f#4:1 d4 | e4:1 f#4:.5 g4 f#4:1 e4 | d4:1 e4 a3 f#4:2"
             "g4:1 a4 | a4 g4 f#4 e4 | d4 d4 e4 f#4 | e4:1.5 d4:.5 d4:2")
    # Die vorgezogene Note (Takt 12) klingt in Takt 13 hinein, danach kommt das zweite f#.
    theme = theme.replace("f#4:2g4:1", "f#4:2 f#4:1 g4")
    chords = {"D": "d3 f#3 a3", "A": "a2 c#3 e3", "B": "b2 d3 f#3", "E": "e3 g#3 b3"}
    harmony = "DDDADDAA DDDADDAD ADADABEA DDDADDAD"
    melody, backing = [], []
    for round_index in range(2):
        start = 64.0 * round_index
        notes, end = parse(theme, start)
        assert end == start + 64
        melody += octaves(shift(notes, 12)) if round_index else notes
        for i, name in enumerate(harmony.replace(" ", "")):
            root, third, fifth = chords[name].split()
            at = start + 2 * i
            low = root[:-1] + str(int(root[-1]) - 1)
            text = f"{low}+{root}:1 {third}+{fifth}:1" if round_index == 0 else \
                f"{low}+{root}:.5 {fifth} {third} {fifth}"
            backing += parse(text, at)[0]
    backing += parse("d2+d3+a3:3", 128)[0]
    melody += parse("d4+f#4+d5:3", 128)[0]
    return melody, backing, lambda beat: beat * 60 / 118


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


# --- Türkischer Marsch (Mozart, Sonate KV 331) -----------------------------------------------

def marsch():
    run = "b4:.25 a4 g#4 a4 |"
    start = "c5:.5 r d5:.25 c5 b4 c5 | e5:.5 r f5:.25 e5 d#5 e5 | b5:.25 a5 g#5 a5 b5 a5 g#5 a5 |"
    one = start + "c6:1 a5:.5 c6 | b5:.5 a5 g5 a5 | b5 a5 g5 a5 | b5 a5 g5 f#5 | e5:1"
    turn = "g5:.5 g5 a5:.25 g5 f5 e5 | d5:1 "
    turn_low = "e5:.5 e5 f5:.25 e5 d5 c5 | b4:1 "
    two = ("e5:.5 f5 |" + turn + "e5:.5 f5 |" + turn + "c5:.5 d5 |" + turn_low + "c5:.5 d5 |" + turn_low + run)
    three = start + "c6:1 a5:.5 b5 | c6 b5 a5 g#5 | a5 e5 f5 d5 | c5:1 b4:.75 a4:.25 | a4:1"
    major = ("a5:.5 b5 | c#6:1 a5:.5 b5 | c#6 b5 a5 g#5 | f#5 g#5 a5 b5 | g#5 e5 a5 b5 |"
             "c#6:1 a5:.5 b5 | c#6 b5 a5 g#5 | f#5 b5 g#5 e5 | a5:1")
    am = "a3:.5 c4+e4 c4+e4 c4+e4 |"
    em = "e3:.5 b3+e4 b3+e4 b3+e4 |"
    l_start = am + am + "a3:.5 c4+e4 a3 c4+e4 |"
    l_one = l_start + am + em + em + "e3:.5 b3+e4 b2 a3+d#4 | e3:1"
    l_c, l_a = "c3:.5 c4 e3 c4 | g3 b3 g3 b3 |", "a2:.5 a3 c3 a3 | e3 g#3 e3 g#3 |"
    l_two = l_c * 2 + l_a + "a2:.5 a3 c3 a3 | e3:1 r:1 |"
    l_three = l_start + am + "f3:.5 a3+c4 e3 b3+d4 | a3 c4+e4 d3 f3+b3 | e3 a3+c4 e3 g#3+d4 | a2:1"
    a, d, e = "a2:.5 c#4+e4 a2 c#4+e4 |", "d3:.5 f#3+a3 d3 f#3+b3 |", "e3:.5 g#3+b3 e3 g#3+b3 |"
    l_major = a + a + d + e + a + a + "d3:.5 f#3+b3 e3 g#3+d4 | a2:1"
    parts = [(run + one, l_one), (run + one, l_one), (two, l_two), (three, l_three), (major, l_major),
             (major, l_major), (two, l_two), (three, l_three)]
    melody, backing, beat = [], [], 0.0
    for i, (right, left) in enumerate(parts):
        notes, end = parse(right, beat)
        melody += octaves(notes) if right is major else notes
        # Teil "two" endet mit dem Auftakt zu "three", das deshalb ohne Auftakt beginnt.
        offset = 0.0 if right is three else 1.0
        low, end_left = parse(left, beat + offset)
        assert abs(end - end_left) < 1e-6, (i, end, end_left)
        backing += low
        beat = end
    return melody, backing, lambda beat: beat * 60 / 112


# --- In der Halle des Bergkönigs (Grieg, Peer Gynt) --------------------------------------------

def bergkoenig():
    a = ("b3:.5 c#4 d4 e4 f#4 d4 f#4:1 | f4:.5 c#4 f4:1 e4:.5 c4 e4:1 | b3:.5 c#4 d4 e4 f#4 d4 f#4 b4 |"
         "a4 f#4 d4 f#4 a4:2 |")
    up = "f#4:.5 g#4 a#4 b4 c#5 a#4 c#5:1 | d5:.5 a#4 d5:1 "
    b = up + "c#5:.5 a#4 c#5:1 |" + up + "c#5:2 |"
    l_a = "b2:1 f#3 b2 f#3 |" * 3 + "d3 a3 d3 a3 |"
    l_b = "f#2:1 c#3 f#2 c#3 |" * 4
    melody, backing, beat = [], [], 0.0
    for octave in (0, 12):
        for right, left in ((a, l_a), (a, l_a), (b, l_b), (b, l_b), (a, l_a), (a, l_a)):
            notes, end = parse(right, beat)
            melody += octaves(shift(notes, 12)) if octave else notes
            low, end_left = parse(left, beat)
            assert end == end_left == beat + 16
            if octave: # zweite Hälfte: Nachschläge dazu
                low += [(x + 0.5, 0.4, [p + 12 for p in ps]) for x, _d, ps in low]
            backing += low
            beat = end
    ending = "b3+b4:1 r b3+b4:1 r b3+d4+f#4+b4:3"
    melody += parse(ending, beat)[0]
    backing += parse("b1+b2+f#3:1 r b1+b2+f#3:1 r b1+b2+f#3:3", beat)[0]
    # Wird immer schneller: von 108 auf 184 Schläge pro Minute.
    slow, rise = 108.0, (184.0 - 108.0) / beat
    return melody, backing, lambda x: 60 / rise * math.log(1 + rise * x / slow)


# --- 5. Sinfonie, 1. Satz (Beethoven): Schicksalsmotiv ----------------------------------------

def fuenfte(): # ein Beat = eine Achtel
    motif = "r:1 g4 g4 g4 | eb4:6 r:2 | r:1 f4 f4 f4 | d4:10 r:2 |"
    rise = ("r:1 g4 g4 g4 | ab4 ab4 ab4 g4 | eb5 eb5 eb5 c5 | r:1 g4 g4 g4 | ab4 ab4 ab4 g4 |"
            "f5 f5 f5 d5 | r:1 g5 g5 g5 | ab5 ab5 ab5 g5 | eb6:2 c6:2 | g5:2 eb5:2 | c5:2 g4:2 |"
            "d5:4 | g4:4 |")
    horn = "r:1 bb4 bb4 bb4 | eb5:4 | f5:4 | bb4:6 r:2 |"
    answer = ("r:1 eb5 eb5 eb5 | f5 f5 f5 eb5 | g5:4 | r:1 ab5 ab5 ab5 | g5 g5 g5 f5 | eb5:4 |"
              "r:1 f5 f5 f5 | d5:4 | bb4:4 r:4 |")
    ending = "r:1 g4 g4 g4 | c5:2 g4:2 | c5:2 g4:2 | c5:2 r:2 | c4+eb4+g4+c5:8"
    parts = [(motif, False), (rise, False), (motif, True), (rise, True), (horn, False), (answer, False),
             (horn, True), (motif, True), (rise, True), (ending, True)]
    melody, backing, beat = [], [], 0.0
    for text, loud in parts:
        notes, beat = parse(text, beat)
        melody += octaves(notes) if loud else notes
        backing += shift(notes, -24 if loud else -12)
    return melody, backing, lambda beat: beat * 60 / 380


# --- 9. Sinfonie, 1. Satz (Beethoven): leere Quinten, dann das Hauptthema --------------------------

def neunte(): # ein Beat = eine Viertel
    fall = "r:2 | e5:.5 a4:1.5 | r:2 | a4:.5 e4:1.5 | r:2 | e4:.5 a3:1.5 | r:2 |"
    push = ("e5:.5 a4:1.5 | a4:.5 e4:1.5 | e4:.5 a3:1.5 | e5:.25 a4 a4 e4 e4 a3 a3 e3 |"
            "e5:.25 a4 a4 e4 e4 a3 a3 e3 | a3:.5 e4 a4 e5 |")
    theme = ("d5:1 a4:.75 f4:.25 | d4:1 a3:.75 f3:.25 | d3:2 | r:1 d4:.75 e4:.25 |"
             "f4:.75 g4:.25 a4:.75 bb4:.25 | c#5:1 d5:1 | bb5:1.5 a5:.5 | g5:1 f5:1 | e5:1 d5:1 |"
             "c#5:2 | d5:1 a4:1 | f4:1 d4:1 |")
    tremolo = lambda beats: " ".join(["a2+e3:.25"] * int(beats * 4))
    melody, backing, beat = [], [], 0.0
    for text, loud in [(fall, False), (push, False), (theme, True), (fall, False), (push, False),
                       (theme, True)]:
        start = beat
        notes, beat = parse(text, beat)
        melody += octaves(notes) if loud else notes
        if loud:
            backing += shift(notes, -24)
        else:
            backing += parse(tremolo(beat - start), start)[0]
    melody += parse("d4+a4+d5:1 r:1 d4+f4+a4+d5:3", beat)[0]
    backing += parse("d2+d3:1 r:1 d2+d3+a3:3", beat)[0]
    return melody, backing, lambda beat: beat * 60 / 92


# --- Appassionata (Klaviersonate Nr. 23 f-Moll), 1. Satz: der Anfang -------------------------------

def appassionata(): # ein Beat = eine Achtel, ein Takt = 12
    theme = "c5:2 ab4:1 f4:6 f4:1 ab4 c5 | f5:3 e5:1.5 f5:1.5 g5:1 f5 e5 f5:3 | c5:9 r:3 |"
    bridge = "c5:3 db5:3 c5:3 b4:3 | c5:6 g4:3 c5:3 |"
    knock = "r:1 db4:1 db4 db4 c4:8 | r:1 db4:1 db4 db4 c4:8 |"
    run = "c6:1 ab5 f5 c5 ab4 f4 c4 ab3 f3 c3:3 | c4+e4+g4+bb4:3 r:3 c4+e4+g4+bb4:3 r:3 |"
    ending = "f4+ab4+c5:3 r:3 f3+ab3+c4+f4:6"
    parts = [(theme, 0, False), (theme, 1, False), (bridge, 0, False), (knock, 0, False), (run, 0, True),
             (theme, 0, True), (theme, 1, True), (knock, 0, True), (run, 0, True), (ending, 0, True)]
    melody, backing, beat = [], [], 0.0
    for text, up, loud in parts:
        notes, beat = parse(text, beat)
        notes = shift(notes, up)
        melody += octaves(notes) if loud and text is theme else notes
        backing += shift(notes, -24) if text is not knock else \
            [(b + k * 0.5, 0.45, [53, 56, 60]) for b, d, _ps in notes for k in range(int(d * 2))]
    return melody, backing, lambda beat: beat * 60 / 300


# --- Appassionata, 3. Satz: Sturm aus Sechzehnteln -------------------------------------------------

def appassionata_finale(): # ein Beat = eine Sechzehntel, ein Takt = 8
    chord = "e4+g4+bb4+db5"
    intro = (f"{chord}:2 r:2 {chord}:2 r:2 | {chord}:2 r:2 {chord}:2 r:2 | {chord}:1 r:1 {chord}:1 r:1 "
             f"{chord}:1 r:1 {chord}:1 r:1 | db6:1 bb5 g5 e5 db5 bb4 g4 e4 | db4 bb3 g3 e3 c3:4 |")
    a = ("c5:1 ab4 g4 ab4 c5 ab4 g4 ab4 | db5 bb4 ab4 bb4 db5 bb4 ab4 bb4 | c5 ab4 g4 ab4 f5 c5 ab4 c5 |"
         "e4 g4 c5 e5 g5:4 |")
    b = ("ab5:1 g5 f5 g5 ab5 g5 f5 e5 | f5 e5 db5 e5 f5 e5 db5 c5 | db5 c5 bb4 c5 db5 bb4 g4 e4 |"
         "f4:4 r:4 |")
    left_a = "f2:1 c3 f3 ab3 c4 ab3 f3 c3 | bb2 f3 bb3 db4 f4 db4 bb3 f3 | f2 c3 f3 ab3 c4 ab3 f3 c3 |" \
             "c2 g2 c3 e3 g3 e3 c3 g2 |"
    left_b = "f2:1 c3 f3 ab3 c4 ab3 f3 c3 | db2 ab2 db3 f3 ab3 f3 db3 ab2 | bb1 f2 bb2 db3 c2 g2 c3 e3 |" \
             "f2:4 r:4 |"
    melody, backing, beat = [], [], 0.0
    notes, beat = parse(intro)
    melody += notes
    backing += shift(notes, -24)
    for up, right, left in [(0, a, left_a), (0, b, left_b), (0, a, left_a), (12, b, left_b),
                            (12, a, left_a), (12, b, left_b), (0, a, left_a), (0, b, left_b),
                            (12, a, left_a), (12, b, left_b)]:
        start = beat
        notes, beat = parse(right, beat)
        melody += octaves(shift(notes, up)) if up and right is a else shift(notes, up)
        low, end = parse(left, start)
        assert end == beat, (start, end, beat)
        backing += low
    notes, beat = parse(intro, beat)
    melody += notes
    backing += shift(notes, -24)
    melody += parse("f4+ab4+c5+f5:4 r:4 f4+c5+f5:8", beat)[0]
    backing += parse("f2+c3+f3:4 r:4 f1+f2:8", beat)[0]
    return melody, backing, lambda beat: beat * 60 / 480


PIECES = {
    "ode_an_die_freude": (ode, "Ode an die Freude", "Ludwig van Beethoven (1770–1827)", "leicht"),
    "fuer_elise": (elise, "Für Elise", "Ludwig van Beethoven (1770–1827)", "mittel"),
    "bergkoenig": (bergkoenig, "In der Halle des Bergkönigs", "Edvard Grieg (1843–1907)", "schwer"),
    "tuerkischer_marsch": (marsch, "Türkischer Marsch", "Wolfgang Amadeus Mozart (1756–1791)", "schwer"),
    "fuenfte_sinfonie": (fuenfte, "5. Sinfonie, 1. Satz", "Ludwig van Beethoven (1770–1827)", "mittel"),
    "neunte_sinfonie": (neunte, "9. Sinfonie, 1. Satz", "Ludwig van Beethoven (1770–1827)", "mittel"),
    "appassionata": (appassionata, "Appassionata, 1. Satz (Anfang)", "Ludwig van Beethoven (1770–1827)", "mittel"),
    "appassionata_finale": (appassionata_finale, "Appassionata, 3. Satz", "Ludwig van Beethoven (1770–1827)",
                            "schwer"),
}


def build(track_id, only_notes=False):
    make, title, composer, level = PIECES[track_id]
    melody, backing, clock = make()
    gap = 0.155 if track_id == "bergkoenig" else None
    # Beim einen sind die Beats Sechzehntel, das andere ist am Ende sehr schnell.
    quarter = {"fuer_elise": 2, "fuenfte_sinfonie": 4, "appassionata": 2, "appassionata_finale": 4}.get(track_id, 1)
    double_step = {"fuer_elise": 2, "bergkoenig": 2, "fuenfte_sinfonie": 2, "appassionata": 3,
                   "appassionata_finale": 4}.get(track_id, 1)
    sound = lambda notes, vel: [(PAD + clock(b), clock(b + d) - clock(b), p, vel if i == 0 else vel * 0.6)
                                for b, d, ps in notes for i, p in enumerate(ps)]
    chart = make_chart([(PAD + clock(b), b, max(ps), clock(b + d) - clock(b)) for b, d, ps in sorted(melody)],
                       level, double_step, gap, quarter)
    meta = {"titel": title, "komponist": composer, "lizenz": "Komposition gemeinfrei, Noten und Ton CC0",
            "quelle": "Von Hand gesetzt und berechnet mit tools/klavier_stuecke.py", "schwierigkeit": level}
    write_track(track_id, meta, chart, sound(melody, 1.0), sound(backing, 0.5),
                only_notes=only_notes)


if __name__ == "__main__":
    names = [arg for arg in sys.argv[1:] if arg != "--nur-noten"]
    for name in names or PIECES:
        build(name, "--nur-noten" in sys.argv)
