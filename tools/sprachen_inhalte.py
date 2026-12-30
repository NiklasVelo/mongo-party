#!/usr/bin/env python3
"""Inhalte der Sprachspiele je Sprache (locale/<Kennung>/content/, docs/sprachen.md): Stand zeigen und Vorlagen schreiben.
Geprüft werden sie von tools/sprachen_pruefen.py.

  tools/sprachen_inhalte.py                              Stand aller Sprachen
  tools/sprachen_inhalte.py en mongo_date                was fehlt
  tools/sprachen_inhalte.py en mongo_date --schreiben    Vorlage anlegen bzw. Fehlendes leer ergänzen ("" = Ersatzsprache)

Vorhandene Einträge werden nie geändert oder gelöscht.
"""
import argparse, ast, json, re, sys
sys.dont_write_bytecode = True
import sprachen_lib as lib

FOLDER = "content"
# Zeichen, die beide Schriften des Spiels haben; tools/sprachen_test.gd prüft die Liste an den Schriften
LETTERS = "".join(map(chr, [*range(0x41, 0x5B), *range(0x61, 0x7B), *range(0xC0, 0xD7), *range(0xD8, 0xF7), *range(0xF8, 0x180)])) + "ȘșȚțẞ"
SIGNS = "".join(map(chr, range(0x20, 0x7F))) + "¡¿§°²³·«»×÷€£–—…•‘’‚“”„"
DISPLAYABLE = set(LETTERS + SIGNS)
TYPED = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

QUESTION, ANSWER, REACTION, LINE = 150, 72, 130, 175 # wie in minigames/mongo_date/dates.gd
SPELLING_LEVELS = 6
# Listen, die alle gemeinsam benutzen: Feld -> (mindestens so viele, kürzeste, längste, zusätzlich tippbar);
# tippbar None = wird nur gelesen
SHARED = {
    "kritzel_raten": {"words": (100, 2, 18, " -'")},
    "fast_typers": {"texts": (30, 140, 170, " .,!?:;-'")},
    "spelling_bee": {"words": (30, 3, 22, "")}, # je Stufe
    "pointen_battle": {"prompts": (50, 4, 110, None), "fallbacks": (5, 1, 60, None), "bot_answers": (8, 1, 60, None)},
    "dateinamen_raten": {"files": (40, 5, 40, None), "spares": (12, 4, 60, None)}, # files: check_files, die Längen gelten dem Namen
}
FILE_BLUFFS, FILE_TEXT = 5, 60 # wie in minigames/dateinamen_raten/rules.gd
# Jeder liest für sich, Fehlendes kommt aus der Ersatzsprache
OWN = ("wissensabfrage", "mongo_date")
EXTRA_FILES = {"spelling_bee.bin"} # Aufnahmen


def bad_characters(text, allowed=DISPLAYABLE):
    return "".join(dict.fromkeys(c for c in text if c not in allowed))


def text_problem(text, longest=None):
    """Was an einem angezeigten Text nicht stimmt, "" = nichts."""
    if not isinstance(text, str):
        return "ist kein Text"
    if text != text.strip() or "  " in text:
        return "überflüssiges Leerzeichen"
    if bad_characters(text):
        return f"Zeichen „{bad_characters(text)}“ fehlen in den Schriften des Spiels"
    if longest and len(text) > longest:
        return f"{len(text)} Zeichen, höchstens {longest}"
    return ""


# --- Deutsche Vorlagen ------------------------------------------------------------------------------

def quiz_questions(root):
    """Fragen der Wissensabfrage: Kennung -> Frage."""
    path = root / "assets/fragen/wissensabfrage.json"
    return {q["id"]: q for q in json.loads(path.read_text(encoding="utf-8"))["questions"]} if path.exists() else {}


def quiz_names(root):
    """Kategorien und Einheiten, sie wiederholen sich und stehen deshalb einmal unter "texts"."""
    questions = quiz_questions(root).values()
    return {q[f]: 60 for f in ("category", "unit") for q in questions if q.get(f)}


def date_texts(root):
    """Texte von Mongo Date: deutscher Text -> höchste Länge. Liest die Tabelle DATES aus dates.gd."""
    path = root / "minigames/mongo_date/dates.gd"
    if not path.exists():
        return {}
    result = {}

    def add(text, longest):
        result[text] = min(longest, result.get(text, longest))
    for date in read_table(path, "DATES"):
        add(date["name"], 24)
        add(date["title"], 60)
        for line in [date["greeting"], *date["farewell"]]:
            add(line, LINE)
        for question in [*date["questions"], date["last"]]:
            add(question["q"], QUESTION)
            for answer, _, reaction in question["a"]:
                add(answer, ANSWER)
                add(reaction, REACTION)
    return result


def read_table(path, name):
    """Eine Konstante aus einer .gd-Datei, die nur aus Texten, Zahlen, Listen und Wörterbüchern besteht."""
    tokens = [t for t in lib.tokenize(path.read_text(encoding="utf-8")) if t.kind not in ("comment", "newline")]
    start = next(i for i, t in enumerate(tokens) if t.value == name and tokens[i - 1].value == "const")
    while tokens[start].value not in ("=", ":="):
        start += 1
    parts = []
    for t in tokens[start + 1:]:
        parts.append(repr(t.value) if t.kind == "string" else {"true": "True", "false": "False"}.get(t.value, t.value))
        if t.kind == "close" and t.depth == 0:
            break
    return ast.literal_eval(" ".join(parts))


def wanted_texts(root, game):
    return quiz_names(root) if game == "wissensabfrage" else date_texts(root)


def quiz_fields(question):
    return {"question": "", "correct": "", "wrong": ["", "", ""]} if question["type"] == "choice" else {"question": ""}


# --- Prüfen -------------------------------------------------------------------------------------------

def check_folder(folder, root):
    """(Fehler, Meldungen) der Inhalte einer Sprache, folder = locale/<Kennung>."""
    errors, notes = [], []
    content = folder / FOLDER
    for path in sorted(content.iterdir()) if content.is_dir() else []:
        game = path.stem
        if path.name in EXTRA_FILES:
            continue
        if path.suffix != ".json" or game not in SHARED and game not in OWN:
            errors.append(f"{path}: gehört zu keinem Sprachspiel ({', '.join([*OWN, *SHARED])})")
            continue
        if folder.name == lib.ORIGINAL:
            errors.append(f"{path}: Die deutschen Inhalte stehen beim Minispiel selbst")
            continue
        try:
            data = lib.read_json(path)
        except (OSError, ValueError) as error:
            errors.append(f"{path}: {error}")
            continue
        found, note = check_own(game, data, root) if game in OWN else check_shared(game, data)
        errors += [f"{path}: {e}" for e in found]
        notes.append(f"  {FOLDER}/{path.name}: {note}")
    return errors, notes


def check_own(game, data, root):
    errors, done, total = [], 0, 0
    wanted = wanted_texts(root, game)
    texts = data.get("texts", {})
    allowed = {"texts", "entries"} if game == "wissensabfrage" else {"texts"}
    errors += [f"„{name}“ kennt das Spiel nicht" for name in sorted(set(data) - allowed)]
    if not isinstance(texts, dict) or not isinstance(data.get("entries", {}), dict):
        return errors + ["„texts“ und „entries“ müssen mit { beginnen"], "Format falsch"
    orphans = sum(1 for german in texts if german not in wanted)
    for german, text in texts.items():
        where, problem = f"„{str(german)[:50]}“", text_problem(text, wanted.get(german))
        if not problem and text and lib.placeholders(text) != lib.placeholders(german):
            problem = "andere Platzhalter als im Deutschen"
        errors += [f"{where}: {problem}"] if problem else []
        done += bool(text) and german in wanted
    total += len(wanted)
    if game == "wissensabfrage":
        questions = quiz_questions(root)
        for name, entry in data.get("entries", {}).items():
            if name not in questions:
                orphans += 1
                continue
            problem, complete, changed = check_question(entry, questions[name])
            errors += [f"{name}: {problem}"] if problem else []
            orphans += changed
            done += complete
        total += len(questions)
    return errors, f"{done} von {total} übersetzt" + (f", {orphans} verwaist (deutscher Text geändert oder gelöscht)" if orphans else "")


def check_question(entry, question):
    """(Fehler, fertig?, deutsche Frage seitdem geändert?)"""
    fields = quiz_fields(question)
    if not isinstance(entry, dict) or set(entry) != {*fields, "de"}:
        return f"braucht genau die Felder {', '.join(['de', *fields])}", False, False
    changed = entry["de"] != question["question"]
    wrong = entry.get("wrong", [])
    if not isinstance(wrong, list) or len(wrong) != len(fields.get("wrong", [])):
        return "„wrong“ braucht drei Antworten", False, changed
    answers = [entry["correct"], *wrong] if "correct" in fields else []
    texts = [entry["question"], *answers]
    for text, longest in zip(texts, [QUESTION, 60, 60, 60, 60]):
        if text_problem(text, longest):
            return f"„{str(text)[:50]}“: {text_problem(text, longest)}", False, changed
    german = [question["question"], *([question["correct"], *question["wrong"]] if answers else [])]
    if all(texts) and any(lib.placeholders(a) != lib.placeholders(b) for a, b in zip(texts, german)):
        return "andere Platzhalter als im Deutschen", False, changed
    if any(texts) and not all(texts):
        return "nur zum Teil übersetzt", False, changed
    if all(texts) and len({a.casefold() for a in answers}) != len(answers):
        return "Antwort doppelt", False, changed
    return "", all(texts), changed


def check_shared(game, data):
    errors, counts = [], []
    fields = SHARED[game]
    letters = data.get("letters", "")
    if not isinstance(letters, str) or bad_characters(letters, set(LETTERS)):
        return ["„letters“ sind die Buchstaben, die es zusätzlich zu a bis z gibt, z. B. \"éèç\""], "Format falsch"
    errors += [f"„{name}“ kennt das Spiel nicht" for name in sorted(set(data) - {*fields, "letters"})]
    seen = set()
    for field, (least, shortest, longest, typed) in fields.items():
        value = data.get(field, {} if game == "spelling_bee" else [])
        if game == "spelling_bee":
            levels = [str(n) for n in range(1, SPELLING_LEVELS + 1)]
            if not isinstance(value, dict) or set(value) - set(levels):
                errors.append(f"„{field}“ braucht die Stufen \"1\" bis \"{SPELLING_LEVELS}\"")
                continue
            lists = {f"{field}, Stufe {n}": value.get(n, []) for n in levels}
            if not any(value.values()):
                lists = {field: []}
        else:
            lists = {field: value}
        allowed = None if typed is None else set(TYPED + letters + letters.upper() + letters.lower() + typed)
        for name, items in lists.items():
            if not isinstance(items, list):
                errors.append(f"„{name}“ muss eine Liste sein")
                continue
            if field == "files":
                found, items = check_files(items)
                errors += found
            for item in items:
                problem = text_problem(item, longest)
                if not problem and len(item) < shortest:
                    problem = f"{len(item)} Zeichen, mindestens {shortest}" if item else "leerer Eintrag"
                if not problem and allowed and bad_characters(item, allowed):
                    problem = f"Zeichen „{bad_characters(item, allowed)}“ sind nicht tippbar (eigene Buchstaben in „letters“)"
                if not problem and field == "prompts" and item.count("___") != 1:
                    problem = "braucht genau eine Lücke ___"
                same = re.sub(r"[\s\-'.!?]", "", item).casefold() if isinstance(item, str) else ""
                if not problem and (field, same) in seen:
                    problem = "doppelt"
                seen.add((field, same))
                errors += [f"{name}: „{str(item)[:50]}“: {problem}"] if problem else []
            counts.append((name, len(items), least))
    if any(n for _, n, _ in counts): # eine leere Vorlage sperrt das Spiel nur weiter, eine halbe liefe schon
        errors += [f"„{name}“ hat {n} Einträge, mindestens {least}" for name, n, least in counts if n < least]
    return errors, ", ".join(f"{name} {n}" for name, n, _ in counts)


def check_files(files):
    """(Fehler, Namen) der erfundenen Dateien von Dateinamen-Raten: je { "name", "truth", "art", "bluffs" }."""
    errors, names, seen = [], [], set()
    for file in files:
        if not isinstance(file, dict) or set(file) != {"name", "truth", "art", "bluffs"} or not isinstance(file["bluffs"], list):
            errors.append(f"files: „{str(file)[:50]}“: braucht genau die Felder name, truth, art und bluffs (Liste)")
            continue
        names.append(file["name"])
        where = f"files, {file['name']}"
        if len(file["bluffs"]) < FILE_BLUFFS:
            errors.append(f"{where}: {len(file['bluffs'])} Bluffs, mindestens {FILE_BLUFFS}")
        for text in [file["truth"], *file["bluffs"]]:
            problem = text_problem(text, FILE_TEXT) or ("leerer Eintrag" if not text else "doppelt" if text.casefold() in seen else "")
            seen.add(str(text).casefold())
            errors += [f"{where}: „{str(text)[:50]}“: {problem}"] if problem else []
    return errors, names


def check_export(root):
    path = root / "export_presets.cfg"
    filters = re.findall(r'^include_filter="(.*)"$', path.read_text(encoding="utf-8"), re.M) if path.exists() else []
    return [f"{path}: „{want}“ fehlt in einem include_filter" for f in filters for want in ("locale/*.json", "locale/*.bin")
            if want not in f.split(", ")]


# --- Vorlagen -----------------------------------------------------------------------------------------

def fill(game, data, root):
    """Ergänzt Fehlendes leer und liefert, wie viel dazukam."""
    if game in SHARED:
        added = 0
        for field in SHARED[game]:
            empty = {str(n): [] for n in range(1, SPELLING_LEVELS + 1)} if game == "spelling_bee" else []
            added += field not in data
            data.setdefault(field, empty)
        return added
    texts = data.setdefault("texts", {})
    new = [german for german in wanted_texts(root, game) if german not in texts]
    texts.update(dict.fromkeys(new, ""))
    if game == "wissensabfrage":
        entries = data.setdefault("entries", {})
        for name, question in quiz_questions(root).items():
            if name not in entries:
                entries[name] = {"de": question["question"], **quiz_fields(question)}
                new.append(name)
    return len(new)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("sprache", nargs="?")
    parser.add_argument("minispiel", nargs="?", choices=[*OWN, *SHARED])
    parser.add_argument("--schreiben", action="store_true")
    parser.add_argument("--ordner", default=lib.ROOT, help="Projektordner (für Tests)")
    args = parser.parse_args()
    root = lib.pathlib.Path(args.ordner)
    if not args.minispiel:
        for folder in lib.language_folders(root):
            if folder.name != lib.ORIGINAL and args.sprache in (None, folder.name):
                print("\n".join([folder.name, *(check_folder(folder, root)[1] or ["  noch keine Inhalte"])]))
        return 0
    folder = root / "locale" / args.sprache
    if args.sprache == lib.ORIGINAL or not (folder / lib.HEAD).exists():
        sys.exit(f"{folder}/{lib.HEAD} gibt es nicht. Neue Sprache: tools/sprachen_sammeln.py --neu {args.sprache} NAME")
    path = folder / FOLDER / f"{args.minispiel}.json"
    data = lib.read_json(path) if path.exists() else {}
    added = fill(args.minispiel, data, root)
    if args.schreiben and added:
        path.parent.mkdir(exist_ok=True)
        lib.write_json(path, data)
    print(f"{path}: {added} Einträge " + ("leer ergänzt" if args.schreiben else "fehlen"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
