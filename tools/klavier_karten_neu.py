#!/usr/bin/env python3
"""Schreibt die Noten (noten.json) aller mitgelieferten Stücke neu: Man tippt die ganze Melodie.

  python3 tools/klavier_karten_neu.py            alle
  python3 tools/klavier_karten_neu.py ID ...     nur diese

Die Melodien (alle Noten mit Zeit, Beat, Tonhöhe, Dauer, Tasten) liegen in tools/klavier_melodien/<id>.json. Sie
stammen aus den Partituren, die in docs/klavier.md genannt sind (das eigene Stück aus klavier_stuecke.py), und passen auf den Ton der Aufnahme
(Zeiten auf die Millisekunde abgeglichen). Der Ton (musik.ogg, melodie.ogg) bleibt unverändert, hier
entsteht nur die Spielkarte. Tasten: 1, bei Akkorden 2 oder 3, 0 = nur zu hören. Die Regeln für die Karte
stehen in tools/klavier_karte.py. Braucht nur Python.
"""
import json
import pathlib
import sys

sys.dont_write_bytecode = True
import klavier_karte
from klavier_aus_midi import write_track

ROOT = pathlib.Path(__file__).resolve().parent.parent
MELODIES = ROOT / "tools/klavier_melodien"

## Je Stück: Zählzeiten in Beats, schwerste zuerst, und gap = kleinster Abstand
## zweier Anschläge, hold = ab dieser Tondauer zu halten, beides in Sekunden (sonst FULL_GAP, FULL_HOLD in klavier_karte)
PIECES = {
    "ode_an_die_freude": {"accents": [2, 1, 0.5]},
    "neunte_sinfonie": {"accents": [2, 1, 0.5, 0.25, 0.125], "gap": 0.095},
    "appassionata": {"accents": [3, 1.5, 0.5, 0.25], "gap": 0.09, "chord_gap": {2: 0.19, 3: 0.38}},
    "appassionata_finale": {"accents": [2, 1, 0.5, 0.25], "gap": 0.11},
    "fuenfte_sinfonie": {"accents": [2, 1, 0.5], "gap": 0.13},
    "bagatelle_h_moll": {"accents": [2, 1, 0.5], "gap": 0.12, "hold": 0.5},
    "bagatelle_g_dur": {"accents": [1.5, 0.5]},
    "fuer_elise": {"accents": [6, 2, 1]},
    "tuerkischer_marsch": {"accents": [1, 0.5, 0.25], "gap": 0.13, "hold": 0.5},
    "bergkoenig": {"accents": [2, 1, 0.5], "gap": 0.155},
    "trecker_scheunenfest": {"accents": [2, 1, 0.5]},
}


def build(track_id):
    spec = PIECES[track_id]
    notes = json.loads((MELODIES / f"{track_id}.json").read_text(encoding="utf-8"))["noten"]
    chart = klavier_karte.make_full_chart([tuple(n) for n in notes], spec["accents"],
                                          spec.get("gap", klavier_karte.FULL_GAP),
                                          spec.get("hold", klavier_karte.FULL_HOLD), spec.get("chord_gap"))
    old = json.loads((ROOT / "assets/klavier" / track_id / "noten.json").read_text(encoding="utf-8"))
    meta = {key: old[key] for key in ("titel", "komponist", "lizenz", "quelle")}
    meta["schwierigkeit"] = klavier_karte.level_of(chart)
    write_track(track_id, meta, chart, only_notes=True)


if __name__ == "__main__":
    for name in sys.argv[1:] or PIECES:
        build(name)
