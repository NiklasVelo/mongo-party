#!/usr/bin/env python3
"""Schreibt die Noten (noten.json) der Beethoven-Stücke neu, mit gleitend steigender Schwierigkeit.

  python3 tools/klavier_karten_neu.py            alle
  python3 tools/klavier_karten_neu.py ID ...     nur diese

Die Melodien (alle Noten mit Zeit, Beat, Tonhöhe, Dauer) liegen in tools/klavier_melodien/<id>.json. Sie
stammen aus den Partituren, die in docs/klavier.md genannt sind, und passen auf den Ton der Aufnahme
(Zeiten auf die Millisekunde abgeglichen). Der Ton (musik.ogg, melodie.ogg) bleibt unverändert, hier
entsteht nur die Spielkarte. Die Regeln dafür stehen in tools/klavier_karte.py.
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
    "neunte_sinfonie": {"level": "leicht", "double_step": 2},
    "appassionata": {"level": "mittel", "double_step": 3},
    "appassionata_finale": {"level": "schwer", "double_step": 2},
    "bagatelle_h_moll": {"level": "schwer", "double_step": 2},
    "bagatelle_g_dur": {"level": "mittel", "double_step": 3},
}


def build(track_id):
    spec = PIECES[track_id]
    data = json.loads((MELODIES / f"{track_id}.json").read_text(encoding="utf-8"))
    seconds_per_beat = 60.0 / data["tempo"]
    # Abschnitt: ganze Takte, mindestens 1,4 Sekunden lang
    window = data["takt"] * max(1, math.ceil(1.4 / (data["takt"] * seconds_per_beat)))
    notes = [tuple(n) for n in data["noten"]] # (Sekunde, Beat, Tonhöhe, Dauer)
    chart = klavier_karte.make_chart(notes, spec["level"], data["viertel"],
                                     lambda a, b: (b - a) * seconds_per_beat, window, spec["double_step"],
                                     full=spec.get("full", ()))
    old = json.loads((ROOT / "assets/klavier" / track_id / "noten.json").read_text(encoding="utf-8"))
    meta = {key: old[key] for key in ("titel", "komponist", "lizenz", "quelle")}
    meta["schwierigkeit"] = spec["level"]
    write_track(track_id, meta, chart, only_notes=True)


if __name__ == "__main__":
    for name in sys.argv[1:] or PIECES:
        build(name)
