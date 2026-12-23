#!/usr/bin/env python3
"""Rechnet die Bewegung von Emotes aus und schreibt sie in assets/emotes/<KENNUNG>.json.

  tools/turn_emotes.py                 alle neu schreiben, die es in tools/emote_posen/ gibt
  tools/turn_emotes.py winken salto    nur diese

Den Ablauf (wann steht die Figur wie, wie hoch geht der Sprung) beschreibt je Emote eine Datei
tools/emote_posen/<KENNUNG>.py mit der Funktion ablauf(). Sie liefert:
  - Angaben: duration, thumb, dazu nach Bedarf thuds und sounds (docs/emotes.md)
  - pose(t): Haltung nach t Sekunden (origin, rot, body, nod oder head, arm_l, arm_r, leg_l, leg_r, dazu head_at = Kopfmitte, wenn er
    abgenommen ist, in Koordinaten des Rumpfs)
  - hat(t): Hut platt 0 bis 1, oder None
Hier stehen die Rechnung und das Schreiben: Füße und Hände bleiben beim Auf- und Absetzen genau an ihrer Stelle.
Von Hand ginge das nicht, weil die Figur sich um den Punkt zwischen ihren Füßen dreht und keine Knie und Ellenbogen
hat: Statt sie zu beugen, schieben sich Beine und Arme in den Rumpf (reach_legs, reach_arms).
In der Emote-Datei ersetzt das Skript nur duration, thumb, flow, thuds, sounds und pose (cycle fällt weg); Name, Texte,
Preis und Freischaltung bleiben stehen. Nur Python nötig, kein Godot.

Achsen wie im Spiel: x nach rechts, y nach oben, vorn ist -z. Winkel in Grad wie in den Emote-Dateien.
"""
import importlib, json, math, pathlib, sys

sys.dont_write_bytecode = True
FOLDER = pathlib.Path(__file__).resolve().parent.parent / "assets/emotes"
POSES = pathlib.Path(__file__).resolve().parent / "emote_posen"
FPS = 120
# Maße aus core/character/character.tscn
HIP, SHOULDER, HEAD, HEAD_HALF = 0.65, 1.3, 1.62, (0.26, 0.25, 0.24)
LEG_X, ARM_X = 0.16, 0.41
LEG, LEG_HALF = 0.65, (0.12, 0.13)
ARM, ARM_HALF = 0.57, (0.09, 0.09)
# So weit darf das Beschneiden von Haltepunkten danebenliegen (Grad bzw. m)
TOLERANCE = {"arm_l": 0.8, "arm_r": 0.8, "leg_l": 0.6, "leg_r": 0.6, "head": 0.6, "body": 0.3, "height": 0.003,
             "shift": 0.003, "reach_arms": 0.004, "reach_legs": 0.003, "hat_flat": 0.02, "head_shift": 0.004}


# --- Rechnen ---------------------------------------------------------------------------

def mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def apply(m, v):
    return [sum(m[i][k] * v[k] for k in range(3)) for i in range(3)]


def back(m, v):
    """Umkehrung einer Drehung"""
    return [sum(m[k][i] * v[k] for k in range(3)) for i in range(3)]


def plus(a, b):
    return [u + v for u, v in zip(a, b)]


def minus(a, b):
    return [u - v for u, v in zip(a, b)]


def euler(x, y, z):
    """Drehung wie in Godot: erst z, dann x, dann y (Bogenmaß)"""
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    return mul([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]],
               mul([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]))


def turn(lean, yaw, tilt):
    return euler(math.radians(-lean), math.radians(yaw), math.radians(tilt))


def slopes(times, values):
    out = [0.0] * len(times)
    for i in range(1, len(times) - 1):
        a, b = times[i] - times[i - 1], times[i + 1] - times[i]
        d0, d1 = (values[i] - values[i - 1]) / a, (values[i + 1] - values[i]) / b
        if d0 * d1 > 0:
            w0, w1 = 2 * b + a, b + 2 * a
            out[i] = (w0 + w1) / (w0 / d0 + w1 / d1)
    return out


def hermite(times, values, m, t):
    """Wie Emote._sample_flow"""
    if t <= times[0]:
        return values[0]
    if t >= times[-1]:
        return values[-1]
    low, high = 0, len(times) - 1
    while high - low > 1:
        mid = (low + high) // 2
        low, high = (low, mid) if t < times[mid] else (mid, high)
    w = times[high] - times[low]
    f = (t - times[low]) / w
    f2, f3 = f * f, f * f * f
    return values[low] * (2 * f3 - 3 * f2 + 1) + m[low] * w * (f3 - 2 * f2 + f) \
        + values[high] * (3 * f2 - 2 * f3) + m[high] * w * (f3 - f2)


class Curve:
    """Weiche Kurve durch (Sekunde, Wert)"""
    def __init__(self, *keys):
        self.t, self.v = [k[0] for k in keys], [k[1] for k in keys]
        self.m = slopes(self.t, self.v)

    def __call__(self, t):
        return hermite(self.t, self.v, self.m, t)


def smooth(a, b, t):
    f = min(1.0, max(0.0, (t - a) / (b - a)))
    return f * f * (3 - 2 * f)


def reach_to(rot, origin, joint, target, length, half, side):
    """Gliedmaße vom Gelenk zu einer Stelle am Boden: (vor, zur Seite, weiter heraus). Die Stelle ist die Mitte
    der Sohle bzw. Hand; steht sie schräg, liegt nur die Kante auf, die Mitte also etwas höher."""
    start = plus(origin, apply(rot, joint))
    goal = list(target)
    for _ in range(4):
        d = back(rot, minus(goal, start))
        n = math.sqrt(sum(c * c for c in d))
        d = [c / n for c in d]
        spread = math.asin(max(-1.0, min(1.0, d[0])))
        front = math.atan2(-d[2], -d[1])
        limb = mul(rot, euler(front, 0, spread))
        goal[1] = target[1] + abs(limb[1][0]) * half[0] + abs(limb[1][2]) * half[1]
    return [math.degrees(front), math.degrees(spread) * side, n - length]


def head_low(rot, nod):
    """So tief liegt die unterste Kopfecke unter der Kopfmitte."""
    m = mul(rot, turn(nod, 0, 0))
    return sum(abs(m[1][i]) * HEAD_HALF[i] for i in range(3))


def lerp(a, b, f):
    return [u + (v - u) * f for u, v in zip(a, b)]


def stehen(hip, torso, feet=((-LEG_X, 0, 0), (LEG_X, 0, 0))):
    """Haltung mit beiden Füßen am Boden: Nur der Rumpf beugt sich (in der Hüfte), die Füße bleiben, wo sie sind.
    hip: Hüfte gegenüber dem ruhigen Stand versetzt (m: rechts, hoch, zurück; hoch < 0 = in die Knie)
    torso: Rumpf nach vorn lehnen, nach links drehen, nach links neigen (Grad)
    feet: Mitte der linken und rechten Sohle"""
    rot = turn(*torso)
    origin = minus(plus([0, HIP, 0], hip), apply(rot, [0, HIP, 0]))
    out = {"origin": origin, "rot": rot, "body": list(torso)}
    for name, s, foot in (("leg_l", -1, feet[0]), ("leg_r", 1, feet[1])):
        out[name] = reach_to(rot, origin, [s * LEG_X, HIP, 0], foot, LEG, LEG_HALF, s)
    return out


# --- Haltepunkte ausdünnen ---------------------------------------------------------------

def thin(rows, tolerance):
    """Möglichst wenige Haltepunkte, deren weiche Kurve (hermite) überall höchstens tolerance danebenliegt."""
    n = len(rows) - 1
    count = len(rows[0])
    keep = [0, n]
    while True:
        t = [k / n for k in keep]
        curves = []
        for c in range(count):
            v = [rows[k][c] for k in keep]
            curves.append((v, slopes(t, v)))
        worst = []
        for a, b in zip(keep, keep[1:]): # je Abschnitt die schlimmste Stelle dazunehmen
            best, at = tolerance, None
            for k in range(a + 1, b):
                e = max(abs(hermite(t, v, m, k / n) - rows[k][c]) for c, (v, m) in enumerate(curves))
                if e > best:
                    best, at = e, k
            if at is not None:
                worst.append(at)
        if not worst:
            return [[round(k / n, 4)] + [round(x, 3 if tolerance < 0.1 else 1) + 0.0 for x in rows[k]] for k in keep]
        keep = sorted(keep + worst)


def unwrap(rows):
    """Winkel ohne Sprünge um 360 Grad (nur die erste Spalte läuft herum)."""
    for a, b in zip(rows, rows[1:]):
        while b[0] - a[0] > 180:
            b[0] -= 360
        while b[0] - a[0] < -180:
            b[0] += 360
    return rows


# --- Schreiben -----------------------------------------------------------------------------

def tracks(duration, pose, hat):
    n = round(duration * FPS)
    rows = {name: [] for name in TOLERANCE}
    for i in range(n + 1):
        t = i / FPS
        p = pose(t)
        rows["height"].append([p["origin"][1]])
        rows["shift"].append([-p["origin"][2], -p["origin"][0]])
        rows["body"].append(list(p["body"]))
        rows["head"].append(p["head"] if "head" in p else [p["nod"], 0, 0])
        at = p.get("head_at", (0, HEAD, 0))
        rows["head_shift"].append([-at[2], -at[0], at[1] - HEAD])
        for limb in ("arm_l", "arm_r", "leg_l", "leg_r"):
            rows[limb].append(p[limb][:2])
        rows["reach_arms"].append([p["arm_l"][2], p["arm_r"][2]])
        rows["reach_legs"].append([p["leg_l"][2], p["leg_r"][2]])
        rows["hat_flat"].append([hat(t) if hat else 0.0])
    for limb in ("arm_l", "arm_r", "leg_l", "leg_r"):
        unwrap(rows[limb])
    return {name: thin(r, TOLERANCE[name]) for name, r in rows.items() if any(any(abs(x) > 1e-6 for x in v) for v in r)}


def number(x):
    return str(int(x)) if x == int(x) else repr(x)


def write(name, extra, pose, hat):
    path = FOLDER / f"{name}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    for key in ("pose", "flow", "thuds", "sounds", "duration", "thumb", "cycle"):
        data.pop(key, None)
    data.update(duration=extra["duration"], thumb=extra["thumb"], flow=True)
    data.update({key: extra[key] for key in ("thuds", "sounds") if extra.get(key)})
    lines = [f"\t{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}," for k, v in data.items()]
    joints = tracks(extra["duration"], pose, hat)
    rows = [f"\t\t{json.dumps(j)}: [" + ", ".join("[" + ", ".join(map(number, k)) + "]" for k in keys) + "]"
            for j, keys in joints.items()]
    path.write_text("{\n" + "\n".join(lines) + '\n\t"pose": {\n' + ",\n".join(rows) + "\n\t}\n}\n", encoding="utf-8")
    print(f"{path.name}: {sum(map(len, joints.values()))} Haltepunkte, {path.stat().st_size // 1024} KB")


def main(names):
    known = sorted(p.stem for p in POSES.glob("*.py"))
    for name in names:
        if name not in known:
            sys.exit(f"'{name}' gibt es nicht in {POSES.name}/, nur: {', '.join(known)}")
    sys.modules.setdefault("turn_emotes", sys.modules[__name__]) # die Abläufe holen sich hier ihre Rechnung
    sys.path.insert(0, str(POSES.parent))
    for name in names or known:
        write(name, *importlib.import_module(f"emote_posen.{name}").ablauf())


if __name__ == "__main__":
    main(sys.argv[1:])
