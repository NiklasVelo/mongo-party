#!/usr/bin/env python3
"""Macht aus einer Notendatei (Humdrum/kern, MusicXML, MIDI, ...) einen Klavier-Hero-Track: genau die
Noten der Partitur, ausgewählte Takte, Klavierton berechnet (wie tools/klavier_stuecke.py).

  python3 tools/klavier_aus_partitur.py QUELLE ORDNER --takte 1-35 --tempo 160 \\
      --titel "..." --komponist "..." --quelle "..." [--halt TAKT:SCHLAG:SEKUNDEN ...]

- Melodie = oberste Stimme der Spur --stimme (Standard 0, meist die rechte Hand), alles andere ist
  Begleitung. Gespielt wird die Melodie.
- --tempo: Viertel pro Minute (das Tempo der Datei zählt nicht, MIDI-Dateien aus Notensatz haben oft
  gar keins). --halt: Fermate, hält die Musik an dieser Stelle so viele Sekunden länger an
  (SCHLAG in Vierteln ab Taktbeginn, ab 0).
- Braucht music21 (nur zum Erzeugen):  python3 -m venv V && V/bin/pip install music21
  und dann V/bin/python tools/klavier_aus_partitur.py ...
Quellen der mitgelieferten Stücke: docs/klavier.md.
"""
import argparse
import sys

sys.dont_write_bytecode = True
from klavier_aus_midi import make_chart, write_track

PAD = 0.5


def read(path, first, last, voice, bar_length):
    """Melodie und Begleitung als [(Viertel ab Takt first, Dauer, [Tonhöhen])]. Die Zeit kommt aus
    Taktnummer und Platz im Takt, nicht aus der Lage in der Datei: MIDI aus Notensatz ist nach
    Fermaten oft um Bruchteile verschoben, dann fiele alles neben das Raster."""
    import music21
    score = music21.converter.parse(path)
    melody, backing = [], []
    for index, part in enumerate(score.parts):
        part = part.stripTies()
        for measure in part.getElementsByClass("Measure"):
            if not first <= measure.number <= last:
                continue
            base = (measure.number - first) * bar_length
            for n in measure.recurse().notes:
                length = float(n.quarterLength)
                if length <= 0: # Vorschlagsnoten
                    continue
                at = base + float(n.getOffsetInHierarchy(measure))
                pitches = [p.midi for p in n.pitches]
                (melody if index == voice else backing).append((at, length, pitches))
    # Melodie: je Anschlag der höchste Ton, die übrigen Töne klingen in der Begleitung
    top = {}
    for at, length, pitches in melody:
        best = top.get(at)
        if best is None or max(pitches) > max(best[1]):
            top[at] = (length, pitches)
    line = []
    for at, (length, pitches) in sorted(top.items()):
        high = max(pitches)
        line.append((at, length, [high]))
        rest = [p for p in pitches if p != high]
        if rest:
            backing.append((at, length, rest))
    for at, length, pitches in melody:
        if top[at][1] is not pitches:
            backing.append((at, length, pitches))
    return line, backing


def clock_for(tempo, holds):
    """Viertel -> Sekunden, mit Fermaten [(Viertel, Sekunden)]."""
    def clock(beat):
        extra = sum(seconds for at, seconds in holds if beat > at + 1e-6)
        return beat * 60.0 / tempo + extra
    return clock


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("quelle")
    parser.add_argument("ordner")
    parser.add_argument("--takte", required=True, help="z. B. 1-35")
    parser.add_argument("--tempo", type=float, required=True, help="Viertel pro Minute")
    parser.add_argument("--stimme", type=int, default=0)
    parser.add_argument("--halt", action="append", default=[], help="TAKT:SCHLAG:SEKUNDEN")
    parser.add_argument("--takt-viertel", type=float, required=True, help="Viertel je Takt, z. B. 2 bei 2/4")
    parser.add_argument("--schwierigkeit", default="mittel", choices=["leicht", "mittel", "schwer"])
    parser.add_argument("--doppel", type=float, default=2.0, help="Doppelgriffe alle so viele Viertel")
    parser.add_argument("--mindestabstand", type=float, default=None,
                        help="Sekunden zwischen zwei Anschlägen (sonst nach Schwierigkeit, schwer = 0.13)")
    parser.add_argument("--alle", action="store_true",
                        help="nach dem leichten Anfang jede Note spielen (sonst nur bis Achtel)")
    parser.add_argument("--raster", type=float, default=1.0,
                        help="in den ersten 20 s nur Noten auf diesem Raster (Viertel), danach halb so fein")
    parser.add_argument("--titel", required=True)
    parser.add_argument("--komponist", required=True)
    parser.add_argument("--quelle-text", required=True)
    args = parser.parse_args()
    first, last = (int(x) for x in args.takte.split("-"))
    melody, backing = read(args.quelle, first, last, args.stimme, args.takt_viertel)
    holds = []
    for spec in args.halt:
        bar, beat, seconds = spec.split(":")
        holds.append(((int(bar) - first) * args.takt_viertel + float(beat), float(seconds)))
    clock = clock_for(args.tempo, holds)
    sound = lambda notes, vel: [(PAD + clock(b), clock(b + d) - clock(b), p, vel if i == 0 else vel * 0.6)
                                for b, d, ps in notes for i, p in enumerate(ps)]
    chart = make_chart([(PAD + clock(b), b, max(ps), clock(b + d) - clock(b)) for b, d, ps in sorted(melody)],
                       args.schwierigkeit, args.doppel, args.mindestabstand, args.raster, args.alle)
    meta = {"titel": args.titel, "komponist": args.komponist, "lizenz": "Komposition gemeinfrei, Ton CC0",
            "quelle": args.quelle_text, "schwierigkeit": args.schwierigkeit}
    write_track(args.ordner, meta, chart, sound(melody, 1.0), sound(backing, 0.55))


if __name__ == "__main__":
    main()
