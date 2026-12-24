#!/usr/bin/env python3
"""Prüft die Fragen der Wissensabfrage: die deutschen (gleiche Regeln wie das Spiel) und jede Übersetzung daneben.

  tools/fragen_pruefen.py [ORDNER/assets/fragen/wissensabfrage.json]

Übersetzungen (locale/<Kennung>/content/wissensabfrage.json) brauchen dieselben Kennungen, gleich viele Antworten und
passende Längen; Regeln: check_question in tools/sprachen_inhalte.py. Fehlt eine Frage oder hat sich ihr deutscher Text
geändert, ist das nur ein Hinweis: Das Spiel nimmt für Fehlendes die Serversprache oder Deutsch.
"""
import json, re, sys, pathlib
sys.dont_write_bytecode = True
import sprachen_inhalte
import sprachen_lib

path = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else \
    pathlib.Path(__file__).resolve().parent.parent / "assets/fragen/wissensabfrage.json"
data = json.loads(path.read_text(encoding="utf-8"))
errors, ids, counts = [], set(), {"choice": 0, "estimate": 0}
for i, q in enumerate(data.get("questions", [])):
    where = f"Frage {i} ({q.get('id', '?')})"
    for key in ("id", "type", "category", "difficulty", "question"):
        if key not in q:
            errors.append(f"{where}: Feld '{key}' fehlt")
    if q.get("id") in ids:
        errors.append(f"{where}: doppelte id")
    ids.add(q.get("id"))
    if q.get("difficulty") not in (1, 2, 3):
        errors.append(f"{where}: difficulty muss 1, 2 oder 3 sein")
    t = q.get("type")
    if t == "choice":
        wrong = q.get("wrong")
        if not isinstance(q.get("correct"), str) or not q["correct"]:
            errors.append(f"{where}: 'correct' muss ein Text sein")
        if not isinstance(wrong, list) or len(wrong) != 3 or not all(isinstance(w, str) and w for w in wrong):
            errors.append(f"{where}: 'wrong' braucht genau 3 Texte")
        elif q.get("correct") in wrong or len(set(wrong)) != 3:
            errors.append(f"{where}: Antworten müssen verschieden sein")
    elif t == "estimate":
        try:
            a, lo, hi = float(q["answer"]), float(q["min"]), float(q["max"])
        except (KeyError, TypeError, ValueError):
            errors.append(f"{where}: answer/min/max müssen Zahlen sein")
            continue
        scale = q.get("scale", "linear")
        if scale not in ("linear", "log"):
            errors.append(f"{where}: scale muss 'linear' oder 'log' sein")
        if not lo < hi or not lo <= a <= hi:
            errors.append(f"{where}: es muss min < max und min <= answer <= max gelten")
        if scale == "log" and lo <= 0:
            errors.append(f"{where}: bei 'log' muss min > 0 sein")
        if not isinstance(q.get("unit", ""), str):
            errors.append(f"{where}: unit muss ein Text sein")
    else:
        errors.append(f"{where}: type muss 'choice' oder 'estimate' sein")
    if t in counts:
        counts[t] += 1
german_errors = len(errors)


def check_language(folder, questions):
    """Fehler und Hinweise zu den Fragen einer Sprache, folder = locale/<Kennung>."""
    name = folder.name
    try:
        data = sprachen_lib.read_json(folder / "content/wissensabfrage.json")
        head = sprachen_lib.read_json(folder / "language.json")
    except (OSError, ValueError) as error:
        return [f"{name}: {error}"], [], 0
    entries, texts = data.get("entries", {}), data.get("texts", {})
    if not isinstance(entries, dict) or not isinstance(texts, dict):
        return [f"{name}: „entries“ und „texts“ müssen mit {{ beginnen"], [], 0
    found, missing, changed, done = [], [], [], 0
    # 3,5 statt 3.5 (nur in Sprachen mit Dezimalpunkt)
    comma = re.compile(r"\d,\d(?!\d\d(?!\d))") if head.get("decimal", ".") == "." else None
    for key, question in questions.items():
        if key not in entries:
            missing.append(key)
            continue
        problem, complete, old = sprachen_inhalte.check_question(entries[key], question)
        if problem:
            found.append(f"{name}, {key}: {problem}")
        elif not complete:
            missing.append(key)
        else:
            done += 1
            shown = [entries[key]["question"], entries[key].get("correct", ""), *entries[key].get("wrong", [])]
            found += [f"{name}, {key}: „{t}“: Dezimalzeichen ist der Punkt" for t in shown if comma and comma.search(t)]
        changed += [key] if old else []
    found += [f"{name}, {key}: diese Kennung gibt es im Deutschen nicht" for key in entries if key not in questions]
    for german in {q[f]: 0 for q in questions.values() for f in ("category", "unit") if q.get(f)}:
        if not texts.get(german):
            missing.append(german)
        elif sprachen_inhalte.text_problem(texts[german], 60):
            found.append(f"{name}, „{german}“: {sprachen_inhalte.text_problem(texts[german], 60)}")
    notes = [f"{name}: {what}: {', '.join(keys)}" for what, keys in
             (("nicht übersetzt", missing), ("deutsche Frage seitdem geändert, Übersetzung nachsehen", changed)) if keys]
    return found, notes, done


summary = [f"{len(ids)} Fragen: {counts['choice']} Auswahl, {counts['estimate']} Schätzung, {german_errors} Fehler"]
if not errors: # auf kaputte deutsche Fragen lässt sich nichts beziehen
    questions = {q["id"]: q for q in data["questions"]}
    for file in sorted(path.parents[2].glob("locale/*/content/wissensabfrage.json")) if len(path.parents) > 2 else []:
        found, notes, done = check_language(file.parents[1], questions)
        errors += found
        summary += [f"{file.parents[1].name}: {done} von {len(ids)} übersetzt, {len(found)} Fehler", *("  Hinweis: " + n for n in notes)]
for e in errors:
    print("FEHLER:", e)
print("\n".join(summary))
sys.exit(1 if errors else 0)
