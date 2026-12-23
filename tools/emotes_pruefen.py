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
from turn_emotes import hermite, slopes
from kosmetik_pruefen import COUNT_TYPES, RARITIES, ROOT, SOURCES, add, numbers, part_triangles, render, rotation, save_png

FOLDER = ROOT / "assets/emotes"
JOINTS = {"arm_l": 2, "arm_r": 2, "leg_l": 2, "leg_r": 2, "head": 3, "body": 3, "height": 1,
          "shift": 2, "reach_arms": 2, "reach_legs": 2, "hat_flat": 1, "head_shift": 3}
FLOW_ONLY = ("shift", "reach_arms", "reach_legs", "hat_flat", "head_shift") # wirken nur mit "flow": true
EFFECTS = ("", "tears", "confetti", "pee", "poop", "cigarette", "demon_shot", "flare", "piano", "juggle", "rotor", "head_spin")
FILE_KEYS = {"name", "text", "hand_l", "hand_r", "order", "duration", "cycle", "effect", "pose", "description", "rarity",
             "source", "unlock", "price", "thumb", "flow", "thuds", "sounds", "loop_from"}
MAX_THUDS = 10
MAX_SOUNDS = 10
SOUND_ENDINGS = (".wav", ".ogg", "_1.wav", "_1.ogg", "_L1.wav", "_L1.ogg", ".mp3") # wie in emote.gd
MIN_HEIGHT = -0.5 # Hocke: Beine nach vorn, Hüfte tiefer
MAX_HEIGHT = 3.0 # Salto: Drehpunkt sind die Füße, kopfüber sind sie oben
MAX_SHIFT = 1.5
MAX_REACH = 0.35
MAX_HEAD_SHIFT = 1.5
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
    if not numbers([duration]) or not 1 <= duration <= 8:
        errors.append("duration muss zwischen 1 und 8 Sekunden liegen")
    elif not numbers([cycle]) or not 0.2 <= cycle <= duration:
        errors.append("cycle muss zwischen 0.2 und duration liegen")
    if "order" in data and not numbers([data["order"]]):
        errors.append("order muss eine Zahl sein")
    if data.get("effect", "") not in EFFECTS:
        errors.append("effect muss tears, confetti, pee, poop, cigarette, demon_shot, flare, piano, juggle, rotor oder head_spin sein (oder fehlen)")
    loop = data.get("loop_from")
    if "loop_from" in data and ("cycle" in data or not numbers([loop, duration]) or not 0 <= loop <= duration - 0.2):
        errors.append("loop_from (Endlos-Emote, Sekunden) muss vor dem Ende liegen, ohne cycle")
        loop = None
    check_unlock(data, path.stem, errors)
    if not isinstance(data.get("flow", False), bool):
        errors.append("flow muss true oder false sein")
    thuds = data.get("thuds", [])
    if not isinstance(thuds, list) or len(thuds) > MAX_THUDS or not all(numbers(k, 4) for k in thuds):
        errors.append(f"thuds: höchstens {MAX_THUDS} Einträge [Sekunde, Stärke, vor, nach links]")
    elif any(not 0 <= k[0] <= 8 or not 0 <= k[1] <= 1 for k in thuds):
        errors.append("thuds: Sekunde 0 bis 8, Stärke 0 bis 1")
    check_sounds(data.get("sounds", []), duration if numbers([duration]) else 8, errors)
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
        if joint in FLOW_ONLY and data.get("flow") is not True:
            errors.append(f'{joint} geht nur mit "flow": true')
        times = [k[0] for k in track]
        if any(b <= a for a, b in zip(times, times[1:])) or times[0] < 0 or times[-1] > 1:
            errors.append(f"{joint}: Zeitpunkte müssen von 0 bis 1 aufsteigen")
        if loop is not None and any(abs(a - b) > 0.5 for a, b in zip(
                sample(data, joint, loop / duration), sample(data, joint, 1))):
            errors.append(f"{joint}: Haltung bei loop_from und am Ende verschieden, die Schleife ruckt")
        if joint == "height" and any(not MIN_HEIGHT <= k[1] <= MAX_HEIGHT for k in track):
            errors.append(f"height muss zwischen {MIN_HEIGHT} und {MAX_HEIGHT} m liegen")
        for name, limit in (("shift", MAX_SHIFT), ("reach_arms", MAX_REACH), ("reach_legs", MAX_REACH),
                            ("head_shift", MAX_HEAD_SHIFT)):
            if joint == name and any(abs(v) > limit for k in track for v in k[1:]):
                errors.append(f"{joint}: höchstens {limit} m")
        if joint == "hat_flat" and any(not 0 <= k[1] <= 1 for k in track):
            errors.append("hat_flat muss zwischen 0 und 1 liegen")
    if (ROOT / "tools/emote_posen" / path.name).with_suffix(".py").exists() and not errors:
        check_ends(data, errors)
    return data, errors


def check_ends(data, errors):
    """Was tools/turn_emotes.py rechnet, beginnt und endet im ruhigen Stand (sonst ruckt es beim Überblenden)."""
    if data.get("flow") is not True or "cycle" in data:
        errors.append("fließt nicht oder hat cycle: tools/turn_emotes.py laufen lassen")
    for joint in data["pose"]:
        for t in (0, 1):
            values = sample(data, joint, t)
            if joint in ("arm_l", "arm_r"):
                values = [values[0], values[1] - 5] # Arme hängen leicht abgespreizt
            limit = 0.05 if JOINTS[joint] == 1 or joint in FLOW_ONLY else 2
            if any(abs((v + 180) % 360 - 180) > limit for v in values):
                errors.append(f"{joint}: {'Anfang' if t == 0 else 'Ende'} ist nicht der ruhige Stand")


def check_sounds(sounds, duration, errors):
    """Töne zur Bewegung wie in core/emotes/emote.gd; der Name muss in Sfx.SOUNDS stehen und eine Datei haben."""
    if not isinstance(sounds, list) or len(sounds) > MAX_SOUNDS or not all(
            isinstance(s, list) and len(s) == 4 and isinstance(s[1], str) and numbers([s[0], s[2], s[3]]) for s in sounds):
        errors.append(f"sounds: höchstens {MAX_SOUNDS} Einträge [Sekunde, Ton, Lautstärke in dB, Tonhöhe]")
        return
    times = [s[0] for s in sounds]
    if times != sorted(times) or any(not 0 <= t <= duration for t in times):
        errors.append("sounds: nach Sekunden sortiert, von 0 bis duration")
    known = re.findall(r'^\t"(\w+)":', (ROOT / "core/sfx.gd").read_text(encoding="utf-8")
                       .split("const SOUNDS", 1)[1].split("\n}", 1)[0], re.M)
    for _, name, volume, pitch in sounds:
        if name not in known or not any((ROOT / "assets/sounds" / (name + e)).exists() for e in SOUND_ENDINGS):
            errors.append(f"sounds: Ton '{name}' gibt es nicht (Namen aus core/sfx.gd)")
        if not -40 <= volume <= 6 or not 0.25 <= pitch <= 4:
            errors.append("sounds: Lautstärke -40 bis 6 dB, Tonhöhe 0.25 bis 4")


def check_unlock(data, stem, errors):
    """Seltenheit, Quelle und Bedingung wie bei der Kosmetik (core/unlockable.gd); im Battle Pass muss
    die Stufe (count) genau dieses Emote vergeben. Kennungen dürfen nicht wie eine Kosmetik heißen (gemeinsame Liste „unlocked“ im Konto)."""
    if not isinstance(data.get("description", ""), str) or len(data.get("description", "")) > 120:
        errors.append("description darf höchstens 120 Zeichen haben")
    if "thumb" in data and (not numbers([data["thumb"]]) or not 0 <= data["thumb"] <= 1):
        errors.append("thumb muss zwischen 0 und 1 liegen (Augenblick fürs Vorschaubild)")
    if data.get("rarity") not in RARITIES:
        errors.append(f"rarity muss eines von {', '.join(RARITIES)} sein")
    if data.get("source") not in SOURCES + ("worn",):
        errors.append(f"source muss eines von {', '.join(SOURCES)} oder worn sein")
    u = data.get("unlock")
    if not isinstance(u, dict):
        errors.append("unlock fehlt")
    else:
        kind, count = u.get("type"), u.get("count", 1)
        if kind not in ("start", "win_minigame", "shop", "worn") + COUNT_TYPES:
            errors.append(f"unlock: type '{kind}' gibt es nicht")
        if kind == "win_minigame" and u.get("minigame") not in minigame_ids():
            errors.append(f"unlock: Minispiel '{u.get('minigame')}' gibt es nicht")
        if not isinstance(count, int) or isinstance(count, bool) or not 1 <= count <= 1000:
            errors.append("unlock: count muss eine ganze Zahl ab 1 sein")
        if kind == "worn" and not (ROOT / "assets/kosmetik" / f"{u.get('cosmetic')}.json").exists():
            errors.append(f"unlock: Kosmetik '{u.get('cosmetic')}' gibt es nicht")
        if "cosmetic" in u and kind != "worn":
            errors.append("unlock: cosmetic gibt es nur bei type 'worn'")
        for fixed in ("start", "pass", "shop", "worn"):
            if (data.get("source") == fixed) != (kind == fixed):
                errors.append(f"source '{data.get('source')}' passt nicht zu unlock type '{kind}'")
        rewards = json.loads((ROOT / "assets/battle_pass.json").read_text(encoding="utf-8"))["rewards"]
        if kind == "pass" and rewards.get(str(count)) != stem:
            errors.append(f"assets/battle_pass.json vergibt auf Stufe {count} nicht dieses Emote")
        for key in set(u) - {"type", "count", "minigame", "cosmetic"}:
            errors.append(f"unlock: unbekanntes Feld '{key}'")
    price = data.get("price")
    if data.get("source") == "shop":
        if not isinstance(price, int) or isinstance(price, bool) or not 1 <= price <= 100000:
            errors.append("price (Mongo-Münzen, ganze Zahl ab 1) ist bei source 'shop' Pflicht")
    elif "price" in data:
        errors.append("price gibt es nur bei source 'shop'")
    if (ROOT / "assets/kosmetik" / f"{stem}.json").exists():
        errors.append("eine Kosmetik heißt schon so (Kennungen müssen über Kosmetik und Emotes eindeutig sein)")


def minigame_ids():
    """Kennungen der Minispiele wie in kosmetik_pruefen.py (id aus info.tres, ab [resource])."""
    ids = set()
    for info in ROOT.glob("minigames/*/info.tres"):
        m = re.search(r'^id = "(.+)"', info.read_text(encoding="utf-8").split("\n[resource]", 1)[-1], re.M)
        if m:
            ids.add(m.group(1))
    return ids


def sample(data, joint, t):
    track = data["pose"].get(joint)
    if not track:
        return [0.0] * JOINTS[joint]
    if data.get("flow"):
        times = [k[0] for k in track]
        columns = [[k[c + 1] for k in track] for c in range(JOINTS[joint])]
        return [hermite(times, v, slopes(times, v), t) for v in columns]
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
    shift = sample(data, "shift", t)
    lift = (-shift[1], sample(data, "height", t)[0], -shift[0])
    arms, legs = sample(data, "reach_arms", t), sample(data, "reach_legs", t)
    reach = {"arm_l": arms[0], "arm_r": arms[1], "leg_l": legs[0], "leg_r": legs[1]}
    out = part_triangles(GROUND)
    for joint, pivot, parts in PARTS:
        v = sample(data, joint, t) if joint else None
        if v is None:
            local = rotation((0, 0, 0))
        elif len(v) == 3:
            local = rotation((-v[0], v[1], v[2]))
        else:
            local = rotation((v[0], 0, -v[1] if joint.endswith("_l") else v[1]))
        if joint == "head": # abgenommen
            off = sample(data, "head_shift", t)
            pivot = (pivot[0] - off[1], pivot[1] + off[2], pivot[2] - off[0])
        place = lambda q: add(body(add(local(q), pivot)), lift)
        for shape, size, pos, color in parts:
            pos = (pos[0], pos[1] - reach.get(joint, 0.0), pos[2])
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
