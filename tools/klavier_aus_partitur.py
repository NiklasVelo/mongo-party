#!/usr/bin/env python3
"""Macht aus einer Notendatei (Humdrum/kern, MusicXML, MIDI, ...) einen Klavier-Hero-Track: genau die
Noten der Partitur, ausgewählte Takte, Klavierton berechnet (wie tools/klavier_stuecke.py).

  python3 tools/klavier_aus_partitur.py QUELLE ORDNER --takte 1-35 --takt-viertel 2 --tempo 160 \\
      --titel "..." --komponist "..." --quelle-text "..." [--halt TAKT:SCHLAG:SEKUNDEN ...]
  python3 tools/klavier_aus_partitur.py QUELLE --liste         # Takte mit Index zeigen
  python3 tools/klavier_aus_partitur.py QUELLE ORDNER --folge 0-8,0-50 --tempo 160 ...

- --folge: Takt-Indizes (aus --liste) in Spielreihenfolge, also mit Wiederholungen; die Zeit kommt
  dann aus der echten Länge jedes Takts (Auftakte, geteilte Takte). MEI: --klammer wählt 1./2. Klammer.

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


def load(path, ending):
    """Partitur laden. MEI: von 1./2. Klammer bleibt nur Nummer `ending` (music21 lässt Klammern sonst weg)."""
    import music21
    if path.endswith(".mei"):
        import re
        import tempfile
        text = open(path, encoding="utf-8").read()
        def keep(match):
            return match.group(2) if match.group(1).startswith(str(ending)) else ""
        text = re.sub(r'<ending\b[^>]*\bn="([^"]*)"[^>]*>(.*?)</ending>', keep, text, flags=re.S)
        with tempfile.NamedTemporaryFile("w", suffix=".mei", delete=False, encoding="utf-8") as out:
            out.write(text)
            path = out.name
    return music21.converter.parse(path)


def measures(score):
    """Je Takt (Reihenfolge in der Datei): Länge in Vierteln und die Noten aller Spuren
    [(Spur, Platz im Takt, Dauer, [Tonhöhen])]."""
    parts = [list(part.stripTies().getElementsByClass("Measure")) for part in score.parts]
    out = []
    for i, first in enumerate(parts[0]):
        length, notes = 0.0, []
        for index, part in enumerate(parts):
            measure = part[i]
            length = max(length, min(float(measure.highestTime), float(measure.barDuration.quarterLength)))
            for n in measure.recurse().notes:
                if float(n.quarterLength) <= 0: # Vorschlagsnoten
                    continue
                notes.append((index, float(n.getOffsetInHierarchy(measure)), float(n.quarterLength),
                              [p.midi for p in n.pitches]))
        out.append((first.number, length, notes))
    return out


def read(scores, order, voice, bar_length=None):
    """Melodie und Begleitung als [(Viertel ab Beginn, Dauer, [Tonhöhen])] und je Takt-Index der erste
    Beginn. order: Takt-Indizes in Spielreihenfolge. bar_length: feste Taktlänge statt der echten (MIDI
    aus Notensatz ist nach Fermaten oft um Bruchteile verschoben, dann fiele alles neben das Raster).
    scores: Klammer -> Partitur; order: [(Takt-Index, Klammer)]."""
    bars = {ending: measures(score) for ending, score in scores.items()}
    melody, backing, starts = [], [], {}
    base = 0.0
    for i, ending in order:
        _number, length, notes = bars[ending][i]
        starts.setdefault(i, base)
        for index, at, dur, pitches in notes:
            (melody if index == voice else backing).append((base + at, dur, pitches))
        base += bar_length or length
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
    return line, backing, starts


def clock_for(tempo, holds):
    """Viertel -> Sekunden, mit Fermaten [(Viertel, Sekunden)]."""
    def clock(beat):
        extra = sum(seconds for at, seconds in holds if beat > at + 1e-6)
        return beat * 60.0 / tempo + extra
    return clock


def ranges(text, ending):
    """"0-8,0-15/1" -> [(Index, Klammer)]"""
    out = []
    for part in text.split(","):
        part, _, which = part.partition("/")
        a, _, b = part.partition("-")
        out += [(i, int(which or ending)) for i in range(int(a), int(b or a) + 1)]
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("quelle")
    parser.add_argument("ordner", nargs="?")
    parser.add_argument("--liste", action="store_true", help="Takte mit Index, Nummer und Länge zeigen")
    parser.add_argument("--takte", help="Taktnummern, z. B. 1-35 (mit --takt-viertel)")
    parser.add_argument("--folge", help="Takt-Indizes in Spielreihenfolge (siehe --liste), z. B. 0-8,0-50;"
                        " 0-15/1 nimmt für diesen Abschnitt die 1. Klammer")
    parser.add_argument("--klammer", type=int, default=2, help="MEI: welche Klammer (1./2.) gilt")
    parser.add_argument("--tempo", type=float, help="Viertel pro Minute")
    parser.add_argument("--stimme", type=int, default=0)
    parser.add_argument("--halt", action="append", default=[],
                        help="TAKT:SCHLAG:SEKUNDEN (bei --folge: Takt-Index)")
    parser.add_argument("--takt-viertel", type=float, help="feste Viertel je Takt, z. B. 2 bei 2/4")
    parser.add_argument("--schwierigkeit", default="mittel", choices=["leicht", "mittel", "schwer"])
    parser.add_argument("--doppel", type=float, default=2.0, help="Doppelgriffe alle so viele Viertel")
    parser.add_argument("--mindestabstand", type=float, default=None,
                        help="Sekunden zwischen zwei Anschlägen (sonst nach Schwierigkeit, schwer = 0.13)")
    parser.add_argument("--alle", action="store_true",
                        help="nach dem leichten Anfang jede Note spielen (sonst nur bis Achtel)")
    parser.add_argument("--raster", type=float, default=1.0,
                        help="in den ersten 20 s nur Noten auf diesem Raster (Viertel), danach halb so fein")
    parser.add_argument("--titel")
    parser.add_argument("--komponist")
    parser.add_argument("--quelle-text")
    parser.add_argument("--lizenz", default="Komposition gemeinfrei, Ton CC0")
    args = parser.parse_args()
    score = load(args.quelle, args.klammer)
    if args.liste:
        for i, (number, length, notes) in enumerate(measures(score)):
            top = [n for n in notes if n[0] == args.stimme]
            print(f"{i:4d}  Takt {number:4d}  {length:g} Viertel  " +
                  " ".join(f"{at:g}:{max(ps)}" for _s, at, _d, ps in sorted(top, key=lambda n: n[1])[:8]))
        return
    if args.folge:
        order = ranges(args.folge, args.klammer)
    else:
        first, last = (int(x) for x in args.takte.split("-"))
        numbers = [m[0] for m in measures(score)]
        order = [(i, args.klammer) for i, number in enumerate(numbers) if first <= number <= last]
        if args.takt_viertel is None:
            parser.error("--takte braucht --takt-viertel")
    scores = {ending: score if ending == args.klammer else load(args.quelle, ending)
              for ending in {e for _i, e in order}}
    melody, backing, starts = read(scores, order, args.stimme, None if args.folge else args.takt_viertel)
    holds = []
    for spec in args.halt:
        bar, beat, seconds = spec.split(":")
        if args.folge:
            holds.append((starts[int(bar)] + float(beat), float(seconds)))
        else:
            holds.append(((int(bar) - first) * args.takt_viertel + float(beat), float(seconds)))
    clock = clock_for(args.tempo, holds)
    sound = lambda notes, vel: [(PAD + clock(b), clock(b + d) - clock(b), p, vel if i == 0 else vel * 0.6)
                                for b, d, ps in notes for i, p in enumerate(ps)]
    chart = make_chart([(PAD + clock(b), b, max(ps), clock(b + d) - clock(b)) for b, d, ps in sorted(melody)],
                       args.schwierigkeit, args.doppel, args.mindestabstand, args.raster, args.alle)
    meta = {"titel": args.titel, "komponist": args.komponist, "lizenz": args.lizenz,
            "quelle": args.quelle_text, "schwierigkeit": args.schwierigkeit}
    write_track(args.ordner, meta, chart, sound(melody, 1.0), sound(backing, 0.55))


if __name__ == "__main__":
    main()
