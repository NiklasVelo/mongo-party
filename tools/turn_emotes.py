#!/usr/bin/env python3
"""Rechnet die Bewegung der Turn-Emotes aus: Kopfstand und Salto (assets/emotes/kopfstand.json, salto.json).

  tools/turn_emotes.py            beide Dateien neu schreiben (nur pose, duration, thumb, flow, thuds)

Hier steht der Ablauf (wann liegt der Kopf auf, wo stehen Füße und Hände, wie hoch geht der Sprung). Daraus
werden die Haltepunkte ausgerechnet: Füße und Hände bleiben beim Auf- und Absetzen genau an ihrer Stelle,
der Kopf liegt satt auf, und in der Luft folgt die Körpermitte einer Wurfbahn. Von Hand ginge das nicht, weil
die Figur sich um den Punkt zwischen ihren Füßen dreht und keine Knie und Ellenbogen hat: Statt sie zu beugen,
schieben sich Beine und Arme in den Rumpf (reach_legs, reach_arms). Nur Python nötig, kein Godot. Andere Emotes schreibt man
von Hand (docs/emotes.md).

Achsen wie im Spiel: x nach rechts, y nach oben, vorn ist -z. Winkel in Grad wie in den Emote-Dateien.
"""
import json, math, pathlib, sys

sys.dont_write_bytecode = True
FOLDER = pathlib.Path(__file__).resolve().parent.parent / "assets/emotes"
FPS = 120
# Maße aus core/character/character.tscn
HIP, SHOULDER, HEAD, HEAD_HALF = 0.65, 1.3, 1.62, (0.26, 0.25, 0.24)
LEG_X, ARM_X = 0.16, 0.41
LEG, LEG_HALF = 0.65, (0.12, 0.13)
ARM, ARM_HALF = 0.57, (0.09, 0.09)
# So weit darf das Beschneiden von Haltepunkten danebenliegen (Grad bzw. m)
TOLERANCE = {"arm_l": 0.8, "arm_r": 0.8, "leg_l": 0.6, "leg_r": 0.6, "head": 0.6, "body": 0.3, "height": 0.003,
             "shift": 0.003, "reach_arms": 0.004, "reach_legs": 0.003, "hat_flat": 0.02}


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


# --- Kopfstand -----------------------------------------------------------------------------

def headstand():
    """Ausholen, mit halber Drehung nach hinten hüpfen, Hände und Kopf aufsetzen, Beine nacheinander hoch,
    balancieren (kurz freihändig), Beine wieder herunter, hochdrücken und zurückhüpfen."""
    duration = 5.4
    yaw_to = 128.0 # so weit weggedreht, dass man kopfüber ins Gesicht sieht
    down, hands_off, up = 1.2, 4.2, 4.24 # Kopf liegt auf / Hände gehen hoch / Kopf hebt ab
    u = [-math.sin(math.radians(yaw_to)), 0, -math.cos(math.radians(yaw_to))] # Blickrichtung nach der Drehung
    side = [math.cos(math.radians(yaw_to)), 0, -math.sin(math.radians(yaw_to))] # rechts davon
    head_at = [0.42 * c for c in u]
    feet_at = [-0.56 * c for c in u]

    yaw = Curve((0, 0), (0.16, -10), (0.3, 30), (0.5, 122), (0.6, yaw_to), (2.0, yaw_to), (2.6, yaw_to + 9), (3.1, yaw_to - 7),
                (3.5, yaw_to), (4.72, yaw_to), (4.86, 100), (5.04, 8), (5.14, 0), (duration, 0))
    lean = Curve((0, 0), (0.16, 14), (0.36, -6), (0.52, 6), (0.62, 14), (0.76, -8), (down, 120), (1.28, 123), (1.44, 150), (1.62, 176), (1.76, 185),
                 (1.95, 177), (2.2, 182), (2.5, 176), (2.75, 184), (2.95, 175), (3.15, 183), (3.4, 180), (3.6, 178),
                 (3.98, 126), (4.1, 120), (hands_off, 120), (4.56, 20), (4.67, -5), (4.76, 12), (4.9, -5), (5.08, 10), (5.2, -2), (duration, 0))
    tilt = Curve((0, 0), (1.6, 0), (1.9, 3), (2.2, -4), (2.5, 9), (2.75, -11), (3.0, 9), (3.2, -3), (3.45, 0), (duration, 0))
    # Knie: Hüfte über den Füßen (m), solange sie stehen
    knees = Curve((0, 0), (0.16, -0.17), (0.28, 0.0), (0.46, -0.02), (0.6, -0.17), (0.76, 0.0), (down, 0), (hands_off, 0), (4.36, -0.1), (4.56, 0.0),
                  (4.72, -0.15), (4.82, 0.0), (5.0, -0.02), (5.1, -0.15), (5.24, 0.01), (duration, 0))
    hop = Curve((0, 0), (0.28, 0), (0.38, 0.17), (0.48, 0), (4.8, 0), (4.91, 0.17), (5.02, 0), (duration, 0))
    # Beine in der Luft (vor, zur Seite), rechts geht zuerst hoch und kommt zuletzt herunter
    leg_l = Curve((0, 60), (1.3, 62), (1.55, 38), (1.8, -8), (2.05, 24), (2.35, 34), (2.7, -28), (3.0, 20), (3.25, 0), (3.5, 0), (3.8, 40), (4, 62), (duration, 60))
    leg_r = Curve((0, 50), (1.18, 62), (1.4, 8), (1.6, -22), (1.8, -4), (2.05, -24), (2.35, -34), (2.7, 28), (3.0, -18), (3.25, 0), (3.6, -14), (3.85, 14), (4.1, 62), (duration, 50))
    leg_out = Curve((0, 0), (1.5, 0), (1.9, 6), (2.3, 4), (2.6, 24), (3.0, 20), (3.3, 0), (duration, 0))
    # Arme, solange sie nichts berühren
    arm_f = Curve((0, 0), (0.16, -55), (0.4, 120), (0.6, 150), (0.76, 172), (1.05, 150), (1.3, 100), (4.1, 100), (4.45, 165), (4.6, 168), (4.74, 150), (4.92, 168), (5.12, 150), (5.22, 130), (duration, 0))
    arm_s = Curve((0, 5), (0.16, 12), (0.4, 30), (0.6, 22), (0.76, 14), (0.98, 25), (4.1, 30), (4.45, 20), (4.74, 28), (4.92, 30), (5.12, 42), (5.22, 40), (duration, 5))
    free_l = Curve((0, 84), (2.55, 84), (2.7, 98), (2.85, 66), (3.0, 96), (3.1, 84), (duration, 84))
    free_r = Curve((0, 84), (2.55, 84), (2.7, 66), (2.85, 98), (3.0, 68), (3.1, 84), (duration, 84))
    nod = Curve((0, 0), (0.16, 12), (0.4, -5), (0.76, -14), (0.98, 20), (down, 52), (1.34, 40), (1.62, 4), (1.8, 0), (3.6, 0), (3.95, 48), (4.12, 52),
                (hands_off, 52), (4.54, 5), (4.64, -10), (4.75, 8), (4.95, -4), (5.1, 8), (5.2, -8), (duration, 0))

    def balance(t):
        """Anteil „freihändig“: Hände los und wieder aufgesetzt"""
        return smooth(2.42, 2.6, t) * (1 - smooth(3.08, 3.22, t))

    def pose(t):
        rot = turn(lean(t), yaw(t), tilt(t))
        # Stehend: Hüfte senkrecht über den Füßen (beim Vorbeugen etwas dahinter, sonst kippte sie um)
        travel = smooth(0.28, 0.48, t) * (1 - smooth(4.8, 5.02, t))
        ground = [travel * c for c in feet_at]
        ground[1] = hop(t)
        bent = max(0.0, math.sin(math.radians(min(180, max(0, lean(t))))))
        hip = [ground[i] + (0.0 if i == 1 else -0.1 * bent * u[i] * travel) for i in range(3)]
        hip[1] = ground[1] + HIP + knees(t)
        stand = minus(hip, apply(rot, [0, HIP, 0]))
        # Kopf unten: Er liegt an seiner Stelle auf, der Körper dreht sich um ihn
        spot = [head_at[0], head_low(rot, nod(t)), head_at[2]]
        press = -0.02 * smooth(down, down + 0.08, t) * (1 - smooth(down + 0.08, 1.35, t))
        lying = minus(spot, apply(rot, [0, HEAD + press, 0]))
        on_head = smooth(0.8, down, t) * (1 - smooth(up, up + 0.3, t))
        origin = lerp(stand, lying, on_head)
        # Kein Kopf im Boden, während er sich absenkt oder abhebt
        low = plus(origin, apply(rot, [0, HEAD, 0]))[1] - head_low(rot, nod(t))
        if low < 0:
            origin[1] -= low
        # Vorgebeugt Hüfte hoch: Die Beine kämen sonst hinten aus dem Rumpf (fällt mit Kleidung auf)
        sag = ground[1] + HIP + 0.05 - plus(origin, apply(rot, [0, HIP, 0]))[1]
        origin[1] += max(0.0, sag) * smooth(15, 50, lean(t)) * travel
        out = {"origin": origin, "rot": rot, "nod": nod(t), "body": [lean(t), yaw(t), tilt(t)]}
        for name, s, swing, lift, land in (("leg_l", -1, leg_l, 1.34, 3.98), ("leg_r", 1, leg_r, 1.22, 4.1)):
            foot = plus(ground, apply(turn(0, yaw(t), 0), [s * LEG_X, 0, 0]))
            planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], foot, LEG, LEG_HALF, s)
            air = [swing(t), leg_out(t), 0.0]
            w = smooth(lift, lift + 0.2, t) * (1 - smooth(land - 0.2, land, t))
            out[name] = lerp(planted, air, w)
        for name, s, wave in (("arm_l", -1, free_l), ("arm_r", 1, free_r)):
            hand = [head_at[i] - 0.1 * u[i] + s * 0.56 * side[i] for i in range(3)]
            planted = reach_to(rot, origin, [s * ARM_X, SHOULDER, 0], hand, ARM, ARM_HALF, s)
            if planted[0] < -90:
                planted[0] += 360
            w = smooth(0.8, down - 0.06, t) * (1 - smooth(hands_off, hands_off + 0.24, t))
            planted = lerp(planted, [180, wave(t), 0.0], balance(t))
            out[name] = lerp([arm_f(t), arm_s(t), 0.0], planted, w)
            out[name][2] -= 0.24 * w * (1 - w) # angewinkelt, sonst streift die Hand durch den Boden
        return out

    hat = Curve((0, 0), (0.88, 0), (1.12, 1), (4.28, 1), (4.5, 0), (duration, 0))
    def spot(p, *offset):
        return [round(-p[2], 2), round(-p[0], 2)]
    thuds = [[0.28, 0.3, 0, 0], [0.49, 0.6] + spot(feet_at), [down - 0.02, 0.5] + spot(head_at), [3.23, 0.25] + spot(head_at),
             [3.98, 0.35] + spot(feet_at), [4.1, 0.35] + spot(feet_at), [5.03, 0.7, 0, 0]]
    return {"duration": duration, "thumb": 0.415, "thuds": thuds}, pose, hat


# --- Salto ---------------------------------------------------------------------------------

def somersault():
    """Ausholen, abspringen, gehockt rückwärts um die Körpermitte drehen, strecken, federnd landen, Arme hoch."""
    duration = 2.8
    off, land = 0.62, 1.46 # Füße verlassen den Boden / setzen auf
    centre = 1.0 # Körpermitte (m über den Füßen)
    lean = Curve((0, 0), (0.18, -4), (0.44, 30), (0.5, 28), (off, -14), (0.72, -46), (0.8, -92), (0.94, -186), (1.08, -278), (1.2, -330), (1.32, -347), (land, -347),
                 (1.6, -328), (1.78, -350), (1.92, -365), (2.08, -358), (2.25, -361), (duration, -360))
    knees = Curve((0, 0), (0.18, 0.0), (0.42, -0.24), (0.49, -0.24), (off, 0.0), (1.3, 0), (land, -0.03), (1.6, -0.27), (1.68, -0.26), (1.9, 0.0), (1.98, 0.0), (2.1, -0.05), (2.26, 0), (duration, 0))
    legs = Curve((0, 0), (off, -8), (0.7, 5), (0.82, 98), (0.92, 112), (1.08, 108), (1.2, 40), (1.32, 14), (duration, 0))
    tuck = Curve((0, 0), (off, 0), (0.7, 0), (0.86, -0.2), (1.08, -0.2), (1.22, 0), (duration, 0))
    arm_f = Curve((0, 0), (0.18, 70), (0.44, -65), (0.5, -60), (off, 165), (0.7, 172), (0.84, 92), (0.94, 74), (1.08, 78), (1.22, 150), (1.34, 140), (land, 110), (1.6, 48), (1.7, 40), (1.92, 160), (2.05, 172), (2.35, 168), (duration, 0))
    arm_s = Curve((0, 5), (0.18, 10), (0.44, 14), (off, 10), (0.84, 2), (1.08, 2), (1.22, 35), (land, 55), (1.6, 45), (1.92, 35), (2.05, 32), (2.35, 34), (duration, 5))
    nod = Curve((0, 0), (0.18, -8), (0.46, 6), (off, -22), (0.76, -20), (0.9, 28), (1.08, 26), (1.22, -10), (land, 8), (1.6, 16), (1.92, -14), (2.3, -10), (duration, 0))

    def standing(t):
        rot = turn(lean(t), 0, 0)
        forward = math.sin(math.radians(lean(t)))
        # Hüfte weicht nach hinten aus, wenn sich der Rumpf vorbeugt
        hip = [0, HIP + knees(t), 0.16 * forward]
        return minus(hip, apply(rot, [0, HIP, 0]))

    def middle(t):
        return plus(standing(t), apply(turn(lean(t), 0, 0), [0, centre, 0]))

    a, b = middle(off), middle(land)
    air = land - off
    gravity = 9.8

    def pose(t):
        rot = turn(lean(t), 0, 0)
        flying = off < t < land
        if flying: # Wurfbahn der Körpermitte
            f = (t - off) / air
            m = lerp(a, b, f)
            m[1] += 0.5 * gravity * (t - off) * (land - t)
            origin = minus(m, apply(rot, [0, centre, 0]))
        else:
            origin = standing(t)
        out = {"origin": origin, "rot": rot, "nod": nod(t), "body": [lean(t), 0, 0]}
        for name, s in (("leg_l", -1), ("leg_r", 1)):
            planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], [s * LEG_X, 0, 0], LEG, LEG_HALF, s)
            w = smooth(off, off + 0.08, t) * (1 - smooth(land - 0.1, land, t))
            planted[2] = min(planted[2], 0.02) if flying else planted[2]
            out[name] = lerp(planted, [legs(t), 3 * w, tuck(t)], w)
        for name in ("arm_l", "arm_r"):
            out[name] = [arm_f(t), arm_s(t), 0.0]
        return out

    thuds = [[off, 0.5, 0, 0], [land, 1.0, 0, 0]]
    return {"duration": duration, "thumb": 0.25, "thuds": thuds}, pose, None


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
        rows["head"].append([p["nod"], 0, 0])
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
    for key in ("pose", "flow", "thuds", "duration", "thumb"):
        data.pop(key, None)
    data.update(duration=extra["duration"], thumb=extra["thumb"], flow=True, thuds=extra["thuds"])
    lines = [f"\t{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}," for k, v in data.items()]
    joints = tracks(extra["duration"], pose, hat)
    rows = [f"\t\t{json.dumps(j)}: [" + ", ".join("[" + ", ".join(map(number, k)) + "]" for k in keys) + "]"
            for j, keys in joints.items()]
    path.write_text("{\n" + "\n".join(lines) + '\n\t"pose": {\n' + ",\n".join(rows) + "\n\t}\n}\n", encoding="utf-8")
    print(f"{path.name}: {sum(map(len, joints.values()))} Haltepunkte, {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    write("kopfstand", *headstand())
    write("salto", *somersault())
