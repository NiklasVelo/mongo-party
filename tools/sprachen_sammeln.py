#!/usr/bin/env python3
"""Sammelt die deutschen Texte des Spiels und ergänzt die Sprachdateien (docs/sprachen.md).

  tools/sprachen_sammeln.py                            Übersicht: Texte je Bereich, was schon übersetzt ist
  tools/sprachen_sammeln.py en --schreiben             fehlende Texte in locale/en/ leer ergänzen
  tools/sprachen_sammeln.py en --bereich lobby menue --schreiben     nur diese Bereiche
  tools/sprachen_sammeln.py en --bereich lobby         nur zeigen, was fehlt
  tools/sprachen_sammeln.py --unsicher [--bereich …]   Texte, bei denen unklar ist, ob sie jemand sieht
  tools/sprachen_sammeln.py --neu fr "Français"        neue Sprache anlegen (locale/fr/language.json)

Vorhandene Einträge werden nie geändert oder gelöscht. "" heißt „noch nicht übersetzt“ (im Spiel deutsch).
"""
import argparse, collections, re, sys
sys.dont_write_bytecode = True
import sprachen_lib as lib


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("sprache", nargs="?")
    parser.add_argument("--bereich", nargs="+", default=[])
    parser.add_argument("--schreiben", action="store_true")
    parser.add_argument("--unsicher", action="store_true")
    parser.add_argument("--neu", nargs=2, metavar=("KENNUNG", "NAME"))
    parser.add_argument("--ordner", default=lib.ROOT, help="Projektordner (für Tests)")
    args = parser.parse_args()
    root = lib.pathlib.Path(args.ordner)
    if args.neu:
        return new_language(root, *args.neu)
    project = lib.Project(root)
    wanted = {t: a for t, a in project.sure().items() if not args.bereich or a in args.bereich}
    if args.unsicher:
        for text, found in project.unsure().items():
            if not args.bereich or found.area in args.bereich:
                print(f"{found.place}  {text.key!r}")
        return 0
    if not args.sprache:
        if args.schreiben:
            sys.exit("Welche Sprache? Zum Beispiel: tools/sprachen_sammeln.py en --schreiben")
        return overview(root, project)
    folder = root / "locale" / args.sprache
    if args.sprache == lib.ORIGINAL or not (folder / lib.HEAD).exists():
        sys.exit(f"{folder}/{lib.HEAD} gibt es nicht. Neue Sprache: tools/sprachen_sammeln.py --neu {args.sprache} NAME")
    forms = lib.plural_forms(lib.read_json(folder / lib.HEAD).get("plural_rules", lib.DEFAULT_PLURAL))
    files = {p: lib.read_json(p) for p in lib.text_files(folder)}
    present = {t for data in files.values() for t, _ in lib.entries(data)}
    home = {key: p for p, data in files.items() for key in data}
    missing = [(t, a) for t, a in wanted.items() if t not in present]
    changed = set()
    for text, area in missing:
        path = home.get(text.key, folder / f"{area}.json")
        if args.schreiben:
            lib.insert(files.setdefault(path, {}), text, forms)
            home[text.key] = path
            changed.add(path)
        else:
            print(f"{area}: {text.key!r}" + (f" (Kontext {text.context})" if text.context else ""))
    for path in changed:
        lib.write_json(path, files[path])
    print(f"{len(missing)} Texte fehlen" + (f", ergänzt in {len(changed)} Dateien" if args.schreiben else ""))
    return 0


def new_language(root, code, name):
    folder = root / "locale" / code
    if not re.fullmatch(r"[a-z]{2,3}(_[A-Z]{2})?", code) or folder.exists():
        sys.exit("Die Kennung muss wie „fr“ oder „pt_BR“ aussehen und darf noch nicht vergeben sein.")
    folder.mkdir(parents=True)
    lib.write_json(folder / lib.HEAD, {"id": code, "name": name, "finished": False, "content": [],
                                       "plural_rules": lib.DEFAULT_PLURAL})
    print(f"{folder / lib.HEAD} angelegt. Weiter: tools/sprachen_sammeln.py {code} --schreiben")
    return 0


def overview(root, project):
    composed, sure = collections.Counter(), project.sure()
    for text in {f.text for f in project.found if f.sure and f.composed}:
        composed[sure.get(text, "")] += 1
    unsure = collections.Counter(f.area for f in project.unsure().values())
    count = collections.Counter(sure.values())
    words = collections.Counter()
    for text, area in sure.items():
        words[area] += len(text.key.split())
    print(f"{'Bereich':30} {'Texte':>6} {'Wörter':>7} {'zus.gesetzt':>12} {'unsicher':>9}")
    for area in sorted(count | unsure, key=lambda a: (a.startswith("minispiel_"), a)):
        print(f"{area:30} {count[area]:6} {words[area]:7} {composed[area]:12} {unsure[area]:9}")
    print(f"{'Summe':30} {sum(count.values()):6} {sum(words.values()):7} {sum(composed.values()):12} {sum(unsure.values()):9}")
    print("\nInhalte (je Sprache eigene Dateien, nicht in den Sprachdateien):")
    for name, number in sorted(project.content.items()):
        print(f"  {name:45} {number:6}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
