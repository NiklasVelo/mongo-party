#!/usr/bin/env python3
"""Schreibt die Noten (noten.json) aller mitgelieferten Stücke neu: Man tippt die ganze Melodie.

  python3 tools/klavier_karten_neu.py            alle
  python3 tools/klavier_karten_neu.py ID ...     nur diese

Die Melodien (alle Noten mit Zeit, Beat, Tonhöhe, Dauer, Tasten) liegen in tools/klavier_melodien/<id>.json. Sie
stammen aus den Partituren, die in docs/klavier.md genannt sind, und passen auf den Ton der Aufnahme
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

## Je Stück: Schwierigkeit (nur Anzeige), Zählzeiten in Beats, schwerste zuerst, und gap = kleinster Abstand
## zweier Anschläge, hold = ab dieser Tondauer zu halten, beides in Sekunden (sonst FULL_GAP, FULL_HOLD in klavier_karte)
PIECES = {
    "ode_an_die_freude": {"level": "leicht", "accents": [2, 1, 0.5]},
    "neunte_sinfonie": {"level": "mittel", "accents": [2, 1, 0.5, 0.25]},
    "appassionata": {"level": "mittel", "accents": [3, 1.5, 0.5, 0.25]},
    "appassionata_finale": {"level": "schwer", "accents": [1, 0.5, 0.25], "gap": 0.11},
    "fuenfte_sinfonie": {"level": "schwer", "accents": [2, 1, 0.5], "gap": 0.13},
    "bagatelle_h_moll": {"level": "schwer", "accents": [2, 1, 0.5], "gap": 0.12, "hold": 0.5},
    "bagatelle_g_dur": {"level": "mittel", "accents": [1.5, 0.5]},
    "fuer_elise": {"level": "mittel", "accents": [6, 2, 1]},
    "tuerkischer_marsch": {"level": "schwer", "accents": [1, 0.5, 0.25], "gap": 0.13, "hold": 0.5},
    "bergkoenig": {"level": "schwer", "accents": [2, 1, 0.5]},
}


def build(track_id):
    spec = PIECES[track_id]
    notes = json.loads((MELODIES / f"{track_id}.json").read_text(encoding="utf-8"))["noten"]
    chart = klavier_karte.make_full_chart([tuple(n) for n in notes], spec["accents"],
                                          spec.get("gap", klavier_karte.FULL_GAP),
                                          spec.get("hold", klavier_karte.FULL_HOLD))
    old = json.loads((ROOT / "assets/klavier" / track_id / "noten.json").read_text(encoding="utf-8"))
    meta = {key: old[key] for key in ("titel", "komponist", "lizenz", "quelle")}
    meta["schwierigkeit"] = spec["level"]
    write_track(track_id, meta, chart, only_notes=True)


if __name__ == "__main__":
    for name in sys.argv[1:] or PIECES:
        build(name)
