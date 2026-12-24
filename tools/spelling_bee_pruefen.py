#!/usr/bin/env python3
"""Prüft assets/woerter/spelling_bee.txt: genug Wörter, keine doppelten, nur tippbare Zeichen,
passende Länge je Stufe. Rechtschreibung kann das Skript nicht prüfen.
Dazu die englischen Wörter (locale/en/content/spelling_bee.json); für alle Sprachen: tools/sprachen_pruefen.py."""
import json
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


# Stufe -> kürzestes und längstes Wort. Kürzere als vier Buchstaben liest das Spiel nicht vor.
ENGLISH_LENGTHS = {1: (4, 6), 2: (5, 9), 3: (6, 11), 4: (8, 14), 5: (5, 13), 6: (10, 17)}
ENGLISH_MIN_PER_LEVEL = 100
# Gleich gesprochene Wörter und Wörter mit zwei Schreibweisen (meist amerikanisch/britisch) werfen zu Unrecht raus
ENGLISH_TRAPS = set("""
air aisle ate aunt bare bear beach beech berry block bloc board bored brake break bread bred buy by bye carat carrot cell cellar
sell seller cent scent sent cereal serial chews choose chord cord cite sight site coarse course complement compliment dear deer
desert dessert dew due die dye fair fare feat feet flea flee flour flower for four fourth forth genes jeans gorilla guerrilla grate
great groan grown guest guessed hair hare hall haul heal heel hear here heard herd higher hire hoarse horse hole whole hour our
idle idol knight night knot not know no knew new kernel colonel lead led lessen lesson loan lone made maid mail male main mane
medal metal meat meet miner minor missed mist morning mourning muscle mussel naval navel none nun oar ore one won pail pale pain
pane pair pear peace piece peak peek pedal petal peer pier pigeon pidgin plain plane plate plait plum plumb pole poll pond pawned
poor pour pray prey principal principle profit prophet queue cue rain reign rap wrap read red real reel right write ring wring road
rode role roll root route rose rows sail sale sauce source scene seen sea see seam seem serial shoe shoo sleigh slay soar sore sole
soul some sum son sun stair stare stake steak stationary stationery steal steel story storey straight strait suite sweet sunny sonny
tail tale tea tee team teem their there threw through throne thrown tide tied toe tow vain vein waist waste wait weight war wore
ware wear way weigh weak week weather whether which witch whine wine whirled world wood would calendar meteor appetite gentleman
guarantee
aeroplane airplane aluminum aluminium analog analyze armor ax axe behavior caliber catalog center centre check cheque cigaret color
colour cozy defense defence dialog disc disk doughnut donut draft encyclopedia encyclopaedia endeavor favor favorite fiber flavor
fulfill gauge gray grey harbor honor humor jewelry jewellery judgment judgement kilometer labor license licence licorice liter maneuver
meager mold mom mustache moustache neighbor odor offense organize pajamas pyjamas paleontologist parlor plow practice practise program
pretense program realize recognize rumor savior skeptic skillful specter story sulfur theater theatre tire traveler tumor vapor vigor
wagon whiskey woolen yogurt yoghurt adviser advisor archaeology barbecue hiccup memento omelet orangutan raccoon eerie
""".split())


def check_english(data):
    """Inhalt von locale/en/content/spelling_bee.json. Liefert (Fehler, Wörter je Stufe)."""
    errors, seen, words = [], set(), {}
    for level, (low, high) in ENGLISH_LENGTHS.items():
        words[level] = data.get("words", {}).get(str(level), [])
        for word in words[level]:
            where = f"Englisch, Stufe {level}: „{word}“"
            if not re.fullmatch(r"[a-z]+", word):
                errors.append(f"{where}: nur Kleinbuchstaben a bis z")
            elif not low <= len(word) <= high:
                errors.append(f"{where}: {low} bis {high} Buchstaben, das Wort hat {len(word)}")
            if word in seen:
                errors.append(f"{where}: doppelt")
            if word in ENGLISH_TRAPS:
                errors.append(f"{where}: klingt wie ein anderes Wort oder hat zwei Schreibweisen")
            seen.add(word)
        if len(words[level]) < ENGLISH_MIN_PER_LEVEL:
            errors.append(f"Englisch, Stufe {level}: nur {len(words[level])} Wörter, nötig sind {ENGLISH_MIN_PER_LEVEL}")
    return errors, words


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
    english = path.parent.parent.parent / "locale/en/content/spelling_bee.json"
    if len(sys.argv) == 1 and english.exists():
        found, words = check_english(json.loads(english.read_text(encoding="utf-8")))
        for e in found:
            print("FEHLER:", e)
        per_level = ", ".join(f"Stufe {level}: {len(some)}" for level, some in words.items())
        print(f"Englisch: {sum(map(len, words.values()))} Wörter ({per_level}), {len(found)} Fehler")
        errors += found
    sys.exit(1 if errors else 0)
