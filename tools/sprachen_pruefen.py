#!/usr/bin/env python3
"""Prüft die Sprachdateien in locale/ (docs/sprachen.md). Läuft im Standardlauf von tools/tests.sh mit.

  tools/sprachen_pruefen.py              alle Sprachen
  tools/sprachen_pruefen.py --fehlend    zusätzlich jeden fehlenden Text nennen

Fehler (Ergebnis 1): kaputtes JSON, falsches Format, Platzhalter anders als im Deutschen, falsche Anzahl
Mehrzahlformen, fertige Sätze in Servernachrichten (Loc.msg fehlt), zwei verschiedene Übersetzungen für denselben Text, locale/ fehlt im Export.
Dazu die Inhalte der Sprachspiele in locale/<Kennung>/content/ (tools/sprachen_inhalte.py): leere, doppelte, zu lange, zu wenige
Einträge, falsche Platzhalter, Zeichen, die niemand tippen oder die Schrift nicht zeigen kann.
Nur gemeldet: fehlende Texte und verwaiste Einträge (den deutschen Text gibt es im Spiel nicht mehr).
"""
import argparse, collections, re, sys
sys.dont_write_bytecode = True
import sprachen_inhalte as inhalte
import sprachen_lib as lib


def check_head(path):
    try:
        head = lib.read_json(path)
    except (OSError, ValueError) as error:
        return {}, [f"{path}: {error}"]
    errors = []
    if head.get("id") != path.parent.name or not re.fullmatch(r"[a-z]{2,3}(_[A-Z]{2})?", path.parent.name):
        errors.append(f"{path}: „id“ muss wie der Ordner heißen, z. B. „en“ oder „pt_BR“")
    if not isinstance(head.get("name"), str) or not head["name"].strip():
        errors.append(f"{path}: „name“ fehlt")
    if not isinstance(head.get("finished", False), bool):
        errors.append(f"{path}: „finished“ muss true oder false sein")
    if not lib.plural_forms(head.get("plural_rules", lib.DEFAULT_PLURAL)):
        errors.append(f"{path}: „plural_rules“ ist keine Mehrzahlregel")
    if head.get("decimal", ".") not in (".", ","):
        errors.append(f"{path}: „decimal“ muss „.“ oder „,“ sein")
    for name in set(head) - {"id", "name", "finished", "plural_rules", "decimal"}:
        errors.append(f"{path}: „{name}“ kennt das Spiel nicht")
    return head, errors


def check_language(folder, project, show_missing=False):
    """(Fehler, Meldungen) einer Sprache."""
    head, errors = check_head(folder / lib.HEAD)
    notes = []
    forms = lib.plural_forms(head.get("plural_rules", lib.DEFAULT_PLURAL)) or 2
    seen, done = {}, set()
    for path in lib.text_files(folder):
        try:
            data = lib.read_json(path)
        except (OSError, ValueError) as error:
            errors.append(f"{path}: {error}")
            continue
        for text, value in lib.entries(data):
            where = f"{path}: „{text.key[:60]}“" + (f" (Kontext {text.context})" if text.context else "")
            if value is None:
                errors.append(f"{where}: Format falsch")
                continue
            parts = value if isinstance(value, list) else [value]
            if isinstance(value, list) and len(value) != forms:
                errors.append(f"{where}: braucht {forms} Mehrzahlformen, hat {len(value)}")
            for part in filter(None, parts):
                if lib.placeholders(part) != lib.placeholders(text.key):
                    errors.append(f"{where}: Platzhalter {lib.placeholders(part)} statt {lib.placeholders(text.key)}")
                strange = inhalte.bad_characters(part, inhalte.DISPLAYABLE | set(text.key) | {"\n"})
                if strange:
                    errors.append(f"{where}: Zeichen „{strange}“ fehlen in den Schriften des Spiels")
            if any(parts) and not all(parts):
                errors.append(f"{where}: Mehrzahlform fehlt")
            if text in seen and seen[text][1] != value:
                errors.append(f"{where}: anders übersetzt als in {seen[text][0].name}")
            seen.setdefault(text, (path, value))
            if all(parts):
                done.add(text)
    if folder.name == lib.ORIGINAL:
        if seen:
            errors.append(f"{folder}: Deutsch steht im Code und braucht keine Texte")
        return errors, notes
    wanted = project.sure()
    known = {t.key for t in wanted} | project.literals
    orphans = [t for t in seen if (t.key not in known if not (t.context or t.plural) else t not in wanted)]
    missing = collections.Counter(a for t, a in wanted.items() if t not in done)
    total = sum(missing.values())
    notes.append(f"{folder.name} ({'fertig' if head.get('finished') else 'nicht fertig'}): {len(wanted) - total} von "
                 f"{len(wanted)} Texten übersetzt, {total} fehlen")
    if total:
        notes.append("  fehlend: " + ", ".join(f"{a} {n}" for a, n in missing.most_common(12)) + (" …" if len(missing) > 12 else ""))
    if show_missing:
        notes += [f"  fehlt in {a}: {t.key!r}" for t, a in wanted.items() if t not in done]
    notes += [f"  verwaist: {seen[t][0].name}: {t.key!r}" + (f" (Kontext {t.context})" if t.context else "") for t in orphans]
    return errors, notes


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--fehlend", action="store_true")
    parser.add_argument("--ordner", default=lib.ROOT, help="Projektordner (für Tests)")
    args = parser.parse_args()
    root = lib.pathlib.Path(args.ordner)
    project = lib.Project(root)
    errors = inhalte.check_export(root)
    errors += [f"{place}: „{text[:60]}“ geht fertig an die Clients. Als Loc.msg(…) schicken und mit Loc.render(…) zeigen"
               for place, text in project.finished_sentences()]
    for folder in lib.language_folders(root):
        found, notes = check_language(folder, project, args.fehlend)
        content_errors, content_notes = inhalte.check_folder(folder, root)
        errors += found + content_errors
        notes += content_notes
        print("\n".join(notes)) if notes else None
    for error in errors:
        print("FEHLER " + error)
    print(f"{len(errors)} Fehler in den Sprachdateien")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
