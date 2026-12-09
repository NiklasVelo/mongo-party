#!/usr/bin/env python3
"""Prüft assets/fragen/wissensabfrage.json (gleiche Regeln wie das Spiel)."""
import json, sys, pathlib

path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else \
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
for e in errors:
    print("FEHLER:", e)
print(f"{len(ids)} Fragen: {counts['choice']} Auswahl, {counts['estimate']} Schätzung, {len(errors)} Fehler")
sys.exit(1 if errors else 0)
