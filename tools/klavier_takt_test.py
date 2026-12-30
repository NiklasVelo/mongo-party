#!/usr/bin/env python3
"""Prüft, dass jede Note der Klavier-Hero-Karten auf einen Ton der Musik fällt. Braucht nur Python.

Für jedes Stück mit Melodie-Datei (tools/klavier_melodien/<id>.json, Zeiten auf den Ton abgeglichen) liegt jede Note
der Karte auf dem Anschlag eines Melodietons (höchstens 3 ms daneben). Bei Stücken mit festem Tempo, deren Ton
tools/klavier_stuecke.py berechnet (STEADY), liegt sie zudem genau auf dem Achtelraster, und es wird zum Ende hin schwerer.
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOLERANCE = 0.003
PAD = 0.5 # Stille vor dem ersten Ton (klavier_stuecke.py)
STEADY = {"trecker_scheunenfest"}


def check(path):
    melody = json.loads(path.read_text(encoding="utf-8"))
    chart = json.loads((ROOT / "assets/klavier" / path.stem / "noten.json").read_text(encoding="utf-8"))
    onsets = [note[0] for note in melody["noten"]]
    times = sorted({row[0] for row in chart["noten"]})
    errors = [f"Note bei {time} s liegt auf keinem Ton der Musik" for time in times
              if min(abs(time - onset) for onset in onsets) > TOLERANCE]
    if path.stem in STEADY:
        eighth = 30 / melody["tempo"]
        for time in times:
            off = (time - PAD) / eighth
            if abs(off - round(off)) * eighth > TOLERANCE:
                errors.append(f"Note bei {time} s liegt neben dem Takt")
        third = times[-1] / 3
        counts = [sum(part * third <= time < (part + 1) * third for time in times) for part in range(3)]
        if not counts[0] < counts[1] < counts[2]:
            errors.append(f"wird zum Ende hin nicht schwerer: {counts} Anschläge je Drittel")
    return errors


def main():
    paths = sorted((ROOT / "tools/klavier_melodien").glob("*.json"))
    failed = 0 if STEADY <= {path.stem for path in paths} else 1
    for path in paths:
        errors = check(path)
        print("FEHLER" if errors else "ok    ", path.stem, *errors[:10], sep="\n    " if errors else " ")
        failed += bool(errors)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
