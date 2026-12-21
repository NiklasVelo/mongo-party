#!/usr/bin/env python3
"""Schreibt die Noten (noten.json) der Beethoven-Stücke neu: die ganze Melodie oder gleitend schwerer.

  python3 tools/klavier_karten_neu.py            alle
  python3 tools/klavier_karten_neu.py ID ...     nur diese

Die Melodien (alle Noten mit Zeit, Beat, Tonhöhe, Dauer) liegen in tools/klavier_melodien/<id>.json. Sie
stammen aus den Partituren, die in docs/klavier.md genannt sind, und passen auf den Ton der Aufnahme
(Zeiten auf die Millisekunde abgeglichen). Der Ton (musik.ogg, melodie.ogg) bleibt unverändert, hier
entsteht nur die Spielkarte. Ein fünfter Wert je Note ist die Zahl der Tasten (Akkorde: 2 oder 3). Die Regeln dafür stehen in tools/klavier_karte.py.
Braucht nur Python.
"""
import json
import math
import pathlib
import sys

sys.dont_write_bytecode = True
import klavier_karte
from klavier_aus_midi import write_track

ROOT = pathlib.Path(__file__).resolve().parent.parent
MELODIES = ROOT / "tools/klavier_melodien"

## Schwierigkeit je Stück (Kurve in klavier_karte.KURVE). double_step: Doppelgriffe nur auf jedem so-vielten Viertel.
PIECES = {
    # Das Kopfmotiv (G-G-G-Es, F-F-F-D) kommt Ton für Ton, Beat 0 bis 6,1
    "fuenfte_sinfonie": {"level": "mittel", "double_step": 2, "full": [(0, 2.1), (4.4, 6.1)]},
    "bagatelle_h_moll": {"level": "schwer", "double_step": 2},
    "bagatelle_g_dur": {"level": "mittel", "double_step": 3},
}

## Stücke, bei denen man die ganze Melodie tippt: Schwierigkeit (nur Anzeige) und Zählzeiten in Beats, schwerste zuerst
FULL_PIECES = {
    "ode_an_die_freude": {"level": "leicht", "accents": [2, 1, 0.5]},
    "neunte_sinfonie": {"level": "mittel", "accents": [2, 1, 0.5, 0.25]},
    "appassionata": {"level": "mittel", "accents": [3, 1.5, 0.5, 0.25]},
    "appassionata_finale": {"level": "schwer", "accents": [1, 0.5, 0.25]},
}


def build(track_id):
    if track_id in FULL_PIECES:
        spec = FULL_PIECES[track_id]
        data = json.loads((MELODIES / f"{track_id}.json").read_text(encoding="utf-8"))
        notes = [tuple(n) if len(n) == 5 else (*n, 1) for n in data["noten"]]
        write(track_id, spec["level"], klavier_karte.make_full_chart(notes, spec["accents"]))
        return
    spec = PIECES[track_id]
    data = json.loads((MELODIES / f"{track_id}.json").read_text(encoding="utf-8"))
    seconds_per_beat = 60.0 / data["tempo"]
    # Abschnitt: ganze Takte, mindestens 1,4 Sekunden lang
    window = data["takt"] * max(1, math.ceil(1.4 / (data["takt"] * seconds_per_beat)))
    notes = [tuple(n) for n in data["noten"]] # (Sekunde, Beat, Tonhöhe, Dauer)
    chart = klavier_karte.make_chart(notes, spec["level"], data["viertel"],
                                     lambda a, b: (b - a) * seconds_per_beat, window, spec["double_step"],
                                     full=spec.get("full", ()))
    write(track_id, spec["level"], chart)


def write(track_id, level, chart):
    old = json.loads((ROOT / "assets/klavier" / track_id / "noten.json").read_text(encoding="utf-8"))
    meta = {key: old[key] for key in ("titel", "komponist", "lizenz", "quelle")}
    meta["schwierigkeit"] = level
    write_track(track_id, meta, chart, only_notes=True)


if __name__ == "__main__":
    for name in sys.argv[1:] or [*PIECES, *FULL_PIECES]:
        build(name)
