#!/usr/bin/env python3
"""Prüft assets/woerter/spelling_bee.txt: genug Wörter, keine doppelten, nur tippbare Zeichen,
passende Länge je Stufe. Rechtschreibung kann das Skript nicht prüfen."""
import pathlib
import re
import sys

# Stufe -> kürzestes und längstes Wort
LENGTHS = {1: (3, 5), 2: (5, 8), 3: (6, 9), 4: (9, 13), 5: (8, 15), 6: (12, 22)}
MIN_TOTAL = 2000
MIN_PER_LEVEL = 200


def check(text):
    """Liefert (Fehler, Wörter je Stufe)."""
    errors, seen = [], {}
    words = {level: [] for level in LENGTHS}
    level = None
    for number, line in enumerate(text.split("\n"), 1):
        where = f"Zeile {number}: '{line}'"
        if line.strip() == "" or line.startswith("#"):
            continue
        if line.startswith("["):
            match = re.fullmatch(r"\[(\d)\]", line)
            level = int(match[1]) if match else None
            if level not in LENGTHS:
                errors.append(f"{where}: unbekannte Stufe")
                level = None
            continue
        if not re.fullmatch(r"[A-ZÄÖÜa-zäöü][a-zäöüß]*", line):
            errors.append(f"{where}: nur a-z, ä, ö, ü, ß, ein Wort je Zeile, groß nur am Anfang")
            continue
        if level is None:
            errors.append(f"{where}: steht unter keiner Stufe")
            continue
        low, high = LENGTHS[level]
        if not low <= len(line) <= high:
            errors.append(f"{where}: Stufe {level} braucht {low} bis {high} Buchstaben, das Wort hat {len(line)}")
        if line.lower() in seen:
            errors.append(f"{where}: doppelt, steht schon in Zeile {seen[line.lower()]}")
        seen[line.lower()] = number
        words[level].append(line)
    for level, found in words.items():
        if len(found) < MIN_PER_LEVEL:
            errors.append(f"Stufe {level}: nur {len(found)} Wörter, nötig sind {MIN_PER_LEVEL}")
    if len(seen) < MIN_TOTAL:
        errors.append(f"nur {len(seen)} Wörter, nötig sind {MIN_TOTAL}")
    return errors, words


SWABIAN_LENGTHS = {1: (2, 4), 2: (5, 6), 3: (7, 8), 4: (9, 10), 5: (11, 13), 6: (14, 22)}
SWABIAN_MIN_TOTAL = 150


def check_swabian(text):
    """assets/woerter/schwaebisch.txt: Zeilen „Wort = Bedeutung“. Liefert (Fehler, Anzahl)."""
    errors, seen, level = [], {}, None
    for number, line in enumerate(text.split("\n"), 1):
        where = f"Zeile {number}: '{line}'"
        if line.strip() == "" or line.startswith("#"):
            continue
        if line.startswith("["):
            match = re.fullmatch(r"\[(\d)\]", line)
            level = int(match[1]) if match else None
            if level not in SWABIAN_LENGTHS:
                errors.append(f"{where}: unbekannte Stufe")
                level = None
            continue
        word, sep, meaning = line.partition(" = ")
        if not sep or not meaning.strip():
            errors.append(f"{where}: Aufbau „Wort = Bedeutung“")
            continue
        if not re.fullmatch(r"[A-ZÄÖÜa-zäöü][a-zäöüß]*", word):
            errors.append(f"{where}: nur a-z, ä, ö, ü, ß, groß nur am Anfang")
            continue
        if level is None:
            errors.append(f"{where}: steht unter keiner Stufe")
            continue
        low, high = SWABIAN_LENGTHS[level]
        if not low <= len(word) <= high:
            errors.append(f"{where}: Stufe {level} braucht {low} bis {high} Buchstaben")
        if word.lower() in seen:
            errors.append(f"{where}: doppelt, steht schon in Zeile {seen[word.lower()]}")
        seen[word.lower()] = number
    if len(seen) < SWABIAN_MIN_TOTAL:
        errors.append(f"nur {len(seen)} Wörter, nötig sind {SWABIAN_MIN_TOTAL}")
    return errors, len(seen)


if __name__ == "__main__" and "--schwaebisch" in sys.argv:
    path = pathlib.Path(__file__).resolve().parent.parent / "assets/woerter/schwaebisch.txt"
    errors, count = check_swabian(path.read_text(encoding="utf-8"))
    for e in errors:
        print("FEHLER:", e)
    print(f"{count} schwäbische Wörter, {len(errors)} Fehler")
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else \
        pathlib.Path(__file__).resolve().parent.parent / "assets/woerter/spelling_bee.txt"
    errors, words = check(path.read_text(encoding="utf-8"))
    for e in errors:
        print("FEHLER:", e)
    per_level = ", ".join(f"Stufe {level}: {len(found)}" for level, found in words.items())
    print(f"{sum(map(len, words.values()))} Wörter ({per_level}), {len(errors)} Fehler")
    sys.exit(1 if errors else 0)
