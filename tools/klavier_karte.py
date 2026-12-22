#!/usr/bin/env python3
"""Baut aus einer Melodie die Noten eines Klavier-Hero-Stücks: Man tippt die ganze Melodie.

Wird von tools/klavier_karten_neu.py benutzt (kein eigener Aufruf). Jeder Ton ist zu tippen, im Rhythmus der
Partitur; nur wo Töne schneller als der Mindestabstand des Stücks kommen, bleiben die auf den schwereren
Zählzeiten. Keine Dichtekurve. Wie viele Tasten ein Ton bekommt (1 bis 3, 0 = nur zu hören), steht in der
Melodie-Datei. Die Tasten folgen der Tonhöhe (hoch = rechts).
"""
import itertools
import sys

sys.dont_write_bytecode = True

LANES = 4
HOLD_CUT = 0.15


def level_of(chart):
    """leicht, mittel oder schwer: nur eine Angabe für die Spieler, abgeleitet aus der fertigen Karte (Anschläge pro
    Sekunde in den dichtesten 20 Sekunden). Nie umgekehrt: Die Notendichte kommt immer aus dem Original."""
    hits = sorted({row[0] for row in chart})
    busiest = max(sum(a <= t < a + 20 for t in hits) for a in hits) / 20
    return "leicht" if busiest < 2.8 else "mittel" if busiest < 4 else "schwer"


def on_grid(beat, step):
    return abs(beat / step - round(beat / step)) * step < 0.03


## Schneller hintereinander (Sekunden) muss man nicht tippen (je Stück änderbar): Der Rest ist nur zu hören.
FULL_GAP = 0.16
## Ab dieser Tondauer (Sekunden) ist ein Ton zu halten (je Stück änderbar)
FULL_HOLD = 0.6
## So viel Platz (Sekunden) braucht ein Griff mit 2 oder 3 Tasten bis zum nächsten Griff (nicht zu einzelnen Tönen)
CHORD_GAP = {2: 0.22, 3: 0.4}
## Griffe von tief nach hoch: je höher der Melodieton, desto weiter rechts
SHAPES = {1: [(1,), (2,), (3,), (4,)], 2: [(1, 2), (1, 3), (2, 4), (3, 4)],
          3: [(1, 2, 3), (1, 2, 4), (1, 3, 4), (2, 3, 4)]}


def thin_full(notes, accents, gap):
    """Behält jeden Ton, der mindestens gap Sekunden Abstand hat; bei Streit gewinnt die schwerere Zählzeit
    (accents: Raster in Beats, schwerstes zuerst), dann der frühere Ton."""
    def weight(note):
        return next((i for i, step in enumerate(accents) if on_grid(note[1], step)), len(accents))
    kept = []
    for note in sorted(notes, key=lambda n: (weight(n), n[0])):
        if all(abs(note[0] - other[0]) >= gap - 0.002 for other in kept):
            kept.append(note)
    return sorted(kept)


def contour_lanes(notes):
    """Tonhöhe -> Platz 0..3. Wunschplatz ist der Rang des Tons unter den Tönen der Umgebung; dann sucht ein
    Durchlauf über alle Töne (Viterbi) die Folge mit den geringsten Strafen: höher = weiter rechts, gleicher Ton =
    gleiche Taste, Tonschritte bleiben Nachbartasten. Reichen die Tasten für einen Lauf nicht, springt die
    Hand einmal zurück und läuft weiter, statt auf einer Taste zu kleben oder rückwärts zu gehen."""
    wish = []
    for i, note in enumerate(notes):
        around = sorted({n[2] for n in notes[max(0, i - 5):i + 6] if abs(n[0] - note[0]) < 3.0})
        rank = around.index(note[2])
        wish.append(rank * (LANES - 1) / (len(around) - 1) if len(around) >= LANES
                    else (LANES - len(around)) / 2 + rank)

    def move(interval, step):
        if interval == 0:
            return 0 if step == 0 else 9
        if step == 0:
            return 10
        if step * interval < 0:
            return 5 if abs(step) >= 2 else 12
        reach = 1 if abs(interval) <= 2 else 2 if abs(interval) <= 7 else 3
        return 2 * max(0, abs(step) - reach)

    cost, back = [[(wish[0] - lane) ** 2 for lane in range(LANES)]], []
    for i in range(1, len(notes)):
        interval = notes[i][2] - notes[i - 1][2]
        # Nach einer Pause oder beim Wechsel zwischen linker und rechter Hand darf man neu ansetzen.
        loose = 0.3 if notes[i][0] - notes[i - 1][0] > 1.5 or abs(interval) >= 24 else 1.0
        row, ptr = [], []
        for lane in range(LANES):
            best = min(range(LANES), key=lambda prev: cost[-1][prev] + loose * move(interval, lane - prev))
            row.append(cost[-1][best] + loose * move(interval, lane - best) + (wish[i] - lane) ** 2)
            ptr.append(best)
        cost.append(row)
        back.append(ptr)
    lane = min(range(LANES), key=lambda k: cost[-1][k])
    out = [lane]
    for ptr in reversed(back):
        lane = ptr[lane]
        out.append(lane)
    return out[::-1]


def shape_for(keys, place, blocked):
    """Griff mit keys Tasten für den Platz 0..3; blocked: Taste, die gerade erst angeschlagen wurde (Auftakt)."""
    wanted = SHAPES[keys][place]
    if blocked not in wanted:
        return wanted
    middle = sum(wanted) / keys
    options = [s for s in itertools.combinations(range(1, LANES + 1), keys) if blocked not in s]
    return min(options, key=lambda s: abs(sum(s) / keys - middle))


def make_full_chart(notes, accents=(1, 0.5, 0.25), gap=FULL_GAP, min_hold=FULL_HOLD, chord_gap=None):
    """notes: [(Sekunde, Beat, Tonhöhe, Dauer, Tasten 0..3 oder 11..14)] -> [[Sekunde, Taste 1..4(, Haltedauer)]]
    11 bis 14: genau diese Taste (gerollte Akkorde laufen immer D F J K)."""
    chord_gap = chord_gap or CHORD_GAP
    notes = thin_full([n for n in notes if n[4] > 0], accents, gap)
    lanes = contour_lanes(notes)
    chart = []
    last_chord = -9.0
    for i, (time, _beat, _pitch, dur, keys) in enumerate(notes):
        following = notes[i + 1][0] - time if i + 1 < len(notes) else dur
        if keys > 10:
            chart.append([round(time, 3), keys - 10])
            if min(dur, following) >= min_hold - 0.002:
                chart[-1].append(round(min(dur, following) - HOLD_CUT, 3))
            continue
        while keys > 1 and time - last_chord < chord_gap[keys] - 0.002:
            keys -= 1
        if keys > 1:
            last_chord = time
        hold = min(dur, following)
        close = i > 0 and time - notes[i - 1][0] < 0.13
        for lane in shape_for(keys, lanes[i], chart[-1][1] if close else 0):
            chart.append([round(time, 3), lane] + ([round(hold - HOLD_CUT, 3)] if hold >= min_hold - 0.002 else []))
    return sorted(chart)
