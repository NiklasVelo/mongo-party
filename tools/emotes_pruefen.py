#!/usr/bin/env python3
"""Prüft die Emote-Dateien in assets/emotes und malt auf Wunsch Vorschaubilder.

  tools/emotes_pruefen.py                      alle Dateien prüfen
  tools/emotes_pruefen.py --bild b.png         zusätzlich alle als Bild, je Emote eine Reihe
  tools/emotes_pruefen.py --bild b.png ID ID   nur diese
  --seite                                      von der Seite statt von vorn

Jede Reihe zeigt acht gleichmäßig verteilte Augenblicke eines Durchgangs (cycle). Braucht nur
Python, kein Godot. Die Rechnung entspricht core/emotes/emote.gd und core/character/character.gd:
Wer dort etwas ändert, ändert es auch hier.
"""
import json, math, pathlib, re, sys

sys.dont_write_bytecode = True # kein __pycache__ im Projekt
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from kosmetik_pruefen import ROOT, add, numbers, part_triangles, render, rotation, save_png

FOLDER = ROOT / "assets/emotes"
JOINTS = {"arm_l": 2, "arm_r": 2, "leg_l": 2, "leg_r": 2, "head": 3, "body": 3, "height": 1}
EFFECTS = ("", "tears", "confetti", "pee", "poop", "cigarette")
FILE_KEYS = {"name", "text", "hand_l", "hand_r", "order", "duration", "cycle", "effect", "pose"}
MIN_HEIGHT = -0.5 # Hocke: Beine nach vorn, Hüfte tiefer
MAX_HEIGHT = 2.0
FRAMES = 8


def check(path):
    """(Daten oder None, Liste der Fehler)"""
    errors = []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as e:
        return None, [f"kein gültiges JSON: {e}"]
    if not isinstance(data, dict):
        return None, ["muss mit { anfangen"]
    if not re.fullmatch(r"[a-z0-9_]{1,32}", path.stem):
        errors.append("Dateiname: nur a-z, 0-9 und _, höchstens 32 Zeichen")
    for key in set(data) - FILE_KEYS:
        errors.append(f"unbekanntes Feld '{key}'")
    name = data.get("name")
    if not isinstance(name, str) or not 1 <= len(name.strip()) <= 11 or len(name) > 11:
        errors.append("name muss ein Text mit höchstens 11 Zeichen sein (passt sonst nicht ins Rad)")
    if not isinstance(data.get("text", ""), str) or len(data.get("text", "")) > 18:
        errors.append("text darf höchstens 18 Zeichen haben")
    for key in ("hand_l", "hand_r"):
        if not isinstance(data.get(key, ""), str) or len(data.get(key, "")) > 3:
            errors.append(f"{key} darf höchstens 3 Zeichen haben")
    duration, cycle = data.get("duration"), data.get("cycle", data.get("duration"))
    if not numbers([duration]) or not 1 <= duration <= 5:
        errors.append("duration muss zwischen 1 und 5 Sekunden liegen")
    elif not numbers([cycle]) or not 0.2 <= cycle <= duration:
        errors.append("cycle muss zwischen 0.2 und duration liegen")
    if "order" in data and not numbers([data["order"]]):
        errors.append("order muss eine Zahl sein")
    if data.get("effect", "") not in EFFECTS:
        errors.append("effect muss tears, confetti, pee, poop oder cigarette sein (oder fehlen)")
    pose = data.get("pose")
    if not isinstance(pose, dict) or not pose:
        return data, errors + ["pose fehlt"]
    for joint, track in pose.items():
        if joint not in JOINTS:
            errors.append(f"Körperteil '{joint}' gibt es nicht, nur {', '.join(JOINTS)}")
            continue
        count = JOINTS[joint]
        if not isinstance(track, list) or not track or not all(numbers(k, count + 1) for k in track):
            errors.append(f"{joint}: jeder Eintrag braucht {count + 1} Zahlen (Zeitpunkt und {count} Werte)")
            continue
        times = [k[0] for k in track]
        if any(b <= a for a, b in zip(times, times[1:])) or times[0] < 0 or times[-1] > 1:
            errors.append(f"{joint}: Zeitpunkte müssen von 0 bis 1 aufsteigen")
        if joint == "height" and any(not MIN_HEIGHT <= k[1] <= MAX_HEIGHT for k in track):
            errors.append(f"height muss zwischen {MIN_HEIGHT} und {MAX_HEIGHT} m liegen")
    return data, errors


def sample(data, joint, t):
    track = data["pose"].get(joint)
    if not track:
        return [0.0] * JOINTS[joint]
    for i, key in enumerate(track):
        if t < key[0]:
            if i == 0:
                return key[1:]
            a = track[i - 1]
            f = (t - a[0]) / (key[0] - a[0])
            f = f * f * (3 - 2 * f)
            return [u + (v - u) * f for u, v in zip(a[1:], key[1:])]
    return track[-1][1:]


# Maße aus core/character/character.tscn: (Gelenk, Drehpunkt, Teile relativ dazu)
PARTS = [
    (None, (0, 1.0, 0), [("box", (0.62, 0.7, 0.4), (0, 0, 0), "#3372f2")]),
    ("arm_l", (-0.41, 1.3, 0), [("box", (0.18, 0.6, 0.18), (0, -0.27, 0), "#3372f2")]),
    ("arm_r", (0.41, 1.3, 0), [("box", (0.18, 0.6, 0.18), (0, -0.27, 0), "#5b8ff7")]),
    ("leg_l", (-0.16, 0.65, 0), [("box", (0.24, 0.65, 0.26), (0, -0.325, 0), "#214a9d")]),
    ("leg_r", (0.16, 0.65, 0), [("box", (0.24, 0.65, 0.26), (0, -0.325, 0), "#2d60c8")]),
    ("head", (0, 1.62, 0), [("box", (0.52, 0.5, 0.48), (0, 0, 0), "#6695f5"),
        ("ball", (0.17,) * 3, (-0.12, 0.05, -0.22), "#ffffff"), ("ball", (0.17,) * 3, (0.12, 0.05, -0.22), "#ffffff"),
        ("ball", (0.09,) * 3, (-0.12, 0.05, -0.28), "#0d0d0d"), ("ball", (0.09,) * 3, (0.12, 0.05, -0.28), "#0d0d0d")]),
]
GROUND = {"shape": "box", "size": [3.0, 0.04, 3.0], "pos": [0, -0.02, 0], "color": "#5a7a4a", "outline": False}


def figure(data, t):
    """Dreiecke der Figur zum Zeitpunkt t (0..1) eines Durchgangs."""
    lean, turn, tilt = sample(data, "body", t)
    body = rotation((-lean, turn, tilt))
    lift = (0, sample(data, "height", t)[0], 0)
    out = part_triangles(GROUND)
    for joint, pivot, parts in PARTS:
        v = sample(data, joint, t) if joint else None
        if v is None:
            local = rotation((0, 0, 0))
        elif len(v) == 3:
            local = rotation((-v[0], v[1], v[2]))
        else:
            local = rotation((v[0], 0, -v[1] if joint.endswith("_l") else v[1]))
        place = lambda q: add(body(add(local(q), pivot)), lift)
        for shape, size, pos, color in parts:
            for pts, normals, cols, rim in part_triangles(
                    {"shape": shape, "size": size, "pos": pos, "color": color, "outline": shape == "box"}):
                out.append(([place(q) for q in pts], [body(local(n)) for n in normals], cols,
                            [place(q) for q in rim] if rim else None))
    return out


def sheet(path, emotes, side):
    w, h = 190, 230
    eye = (5.2, 1.9, -1.6) if side else (0.9, 1.9, -5.4)
    out = [(0, 0, 0)] * (w * FRAMES * h * len(emotes))
    for row, data in enumerate(emotes):
        for k in range(FRAMES):
            img = render(figure(data, k / FRAMES), eye, (0, 1.35, 0), 40, w, h)
            for y in range(h):
                start = (row * h + y) * w * FRAMES + k * w
                out[start:start + w] = img[y * w:(y + 1) * w]
    save_png(path, w * FRAMES, h * len(emotes), out)


def main():
    args = sys.argv[1:]
    image = None
    if "--bild" in args:
        i = args.index("--bild")
        if i + 1 >= len(args):
            sys.exit("--bild braucht einen Dateinamen")
        image = args[i + 1]
        del args[i:i + 2]
    wanted = [a for a in args if not a.startswith("--")]
    good, failed = {}, 0
    for path in sorted(FOLDER.glob("*.json")):
        data, errors = check(path)
        for e in errors:
            print(f"FEHLER: {path.name}: {e}")
        failed += bool(errors)
        if not errors:
            good[path.stem] = data
    for name in wanted:
        if name not in good:
            sys.exit(f"'{name}' gibt es nicht oder hat Fehler")
    print(f"{len(good) + failed} Emotes: {len(good)} in Ordnung, {failed} mit Fehlern")
    if image:
        ids = wanted or sorted(good, key=lambda i: good[i].get("order", 1000))
        sheet(image, [good[i] for i in ids], "--seite" in args)
        print("Bild:", image, "| Reihen:", ", ".join(ids))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
