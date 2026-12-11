#!/usr/bin/env python3
"""Prüft alle Tracks von Klavier-Hero in assets/klavier. Braucht nur Python.

  tools/klavier_pruefen.py              alle Tracks
  tools/klavier_pruefen.py ID ID        nur diese

Endet mit 0 (alles gut) oder 1. Die Regeln entsprechen minigames/klavier_hero/tracks.gd:
Wer dort etwas ändert, ändert es auch hier. Dazu kommen Hinweise, die das Spiel nicht prüft.
"""
import json
import math
import pathlib
import re
import sys

FOLDER = pathlib.Path(__file__).resolve().parent.parent / "assets/klavier"
LEVELS = ("leicht", "mittel", "schwer")
TYPES = (".ogg", ".mp3", ".wav")
KEYS = {"titel", "komponist", "lizenz", "quelle", "schwierigkeit", "musik", "melodie", "versatz", "bpm", "noten"}
MAX_LENGTH = 150
MIN_HOLD = 0.3


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def audio_error(path):
    """Grobe Prüfung am Dateianfang: Steckt drin, was die Endung verspricht?"""
    if not path.is_file():
        return f"{path.name} fehlt im Ordner"
    head = path.read_bytes()[:12]
    ok = {".ogg": head[:4] == b"OggS", ".wav": head[:4] == b"RIFF" and head[8:] == b"WAVE",
          ".mp3": head[:3] == b"ID3" or len(head) > 1 and head[0] == 0xFF and head[1] & 0xE0 == 0xE0}
    if not ok[path.suffix.lower()]:
        return f"{path.name} ist keine echte {path.suffix[1:].upper()}-Datei"
    if path.suffix.lower() == ".ogg" and b"vorbis" not in path.read_bytes()[:64]:
        return f"{path.name} muss OGG Vorbis sein (nicht Opus oder FLAC)"
    return ""


def check(folder):
    """(Fehler, Hinweise, Zusammenfassung)"""
    errors, hints = [], []
    if not re.fullmatch(r"[a-z0-9_]{1,32}", folder.name):
        errors.append("Ordnername: nur a-z, 0-9 und _, höchstens 32 Zeichen")
    path = folder / "noten.json"
    if not path.is_file():
        return errors + ["noten.json fehlt"], hints, ""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as e:
        return errors + [f"noten.json ist kein gültiges JSON: {e}"], hints, ""
    if not isinstance(data, dict):
        return errors + ["noten.json muss mit { anfangen"], hints, ""
    for key in sorted(set(data) - KEYS):
        hints.append(f"unbekanntes Feld '{key}'")
    title = data.get("titel")
    if not isinstance(title, str) or not title.strip():
        errors.append("titel fehlt")
    elif len(title) > 48:
        hints.append("titel ist länger als 48 Zeichen und wird abgeschnitten")
    if data.get("schwierigkeit") not in LEVELS:
        errors.append("schwierigkeit muss leicht, mittel oder schwer sein")
    for key in ("komponist", "lizenz", "quelle"):
        if not isinstance(data.get(key), str) or not data[key].strip():
            hints.append(f"{key} fehlt: bitte eintragen, damit klar ist, dass wir das Stück benutzen dürfen")
    for key in ("musik", "melodie"):
        name = data.get(key, "")
        if key == "melodie" and name == "":
            continue
        if not isinstance(name, str) or not name or re.search(r'[:/\\?*"|%<>]', name) or \
                pathlib.Path(name).suffix.lower() not in TYPES:
            errors.append(f"{key} muss eine OGG-, MP3- oder WAV-Datei im selben Ordner sein")
        elif audio_error(folder / name):
            errors.append(audio_error(folder / name))
    offset = data.get("versatz", 0)
    if not is_number(offset) or abs(offset) > 10:
        errors.append("versatz muss zwischen -10 und 10 Sekunden liegen")
    unit = 1.0
    if "bpm" in data:
        if not is_number(data["bpm"]) or not 20 <= data["bpm"] <= 400:
            return errors + ["bpm muss zwischen 20 und 400 liegen"], hints, ""
        unit = 60 / data["bpm"]
    notes = data.get("noten")
    if not isinstance(notes, list) or not 10 <= len(notes) <= 2000:
        return errors + ["noten braucht 10 bis 2000 Einträge"], hints, ""
    clean = []
    for i, note in enumerate(notes, 1):
        if not isinstance(note, list) or len(note) not in (2, 3) or not all(map(is_number, note)):
            errors.append(f"Note {i}: braucht [Zeit, Taste] oder [Zeit, Taste, Haltedauer], nicht {json.dumps(note)}")
            continue
        hold = note[2] * unit if len(note) == 3 else 0
        if not 0 <= note[0] * unit <= MAX_LENGTH:
            errors.append(f"Note {i}: Zeit muss zwischen 0 und {MAX_LENGTH} Sekunden liegen")
        elif hold != 0 and (hold < MIN_HOLD or note[0] * unit + hold > MAX_LENGTH):
            errors.append(f"Note {i}: Haltedauer muss 0 oder mindestens {MIN_HOLD} s sein und vor {MAX_LENGTH} s enden")
        elif note[1] not in (1, 2, 3, 4):
            errors.append(f"Note {i}: Tasten gehen von 1 bis 4")
        else:
            clean.append((note[0] * unit, int(note[1]), hold))
    clean.sort()
    last = {}
    for time, lane, hold in clean:
        if time - last.get(lane, -99) < 0.1 - 0.0005:
            errors.append(f"Taste {lane} kommt bei {time:.2f} s zweimal innerhalb von 0,1 s")
        last[lane] = time + hold
    if errors or not clean:
        return errors[:12], hints, ""
    length = max(time + hold for time, _lane, hold in clean)
    if not 45 <= length <= 90:
        hints.append(f"{length:.0f} s lang; am besten sind 45 bis 90")
    per_second = max(sum(t <= u < t + 2 for u, _, _ in clean) for t, _, _ in clean) / 2
    if per_second > 9:
        hints.append(f"bis zu {per_second:.0f} Noten pro Sekunde sind kaum zu schaffen")
    for size in range(3, 5):
        if any(sum(abs(t - u) < 0.02 for u, _, _ in clean) >= size for t, _, _ in clean):
            hints.append("drei oder mehr Tasten gleichzeitig sind sehr schwer")
            break
    text = f"{title} ({data['schwierigkeit']}): {len(clean)} Noten ({sum(h > 0 for _, _, h in clean)} gehalten, " \
        f"{len(clean) - len({t for t, _, _ in clean})} Doppelgriffe), {length:.0f} s, dichteste Stelle {per_second:.1f}/s"
    return errors, hints, text


def main():
    wanted = sys.argv[1:]
    folders = [FOLDER / name for name in wanted] if wanted else sorted(p for p in FOLDER.iterdir() if p.is_dir())
    failed = 0
    for folder in folders:
        errors, hints, text = check(folder)
        print(f"{'FEHLER' if errors else 'ok    '} {folder.name}  {text}")
        for error in errors:
            print("   ✗", error)
        for hint in hints:
            print("   ·", hint)
        failed += bool(errors)
    print(f"{len(folders)} Tracks, {failed} fehlerhaft")
    sys.exit(1 if failed or not folders else 0)


if __name__ == "__main__":
    main()
