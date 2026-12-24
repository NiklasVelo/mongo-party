#!/usr/bin/env python3
"""Prüft die Kosmetik-Dateien in assets/kosmetik und malt auf Wunsch Vorschaubilder.
Autos (slot "kart") werden samt Rädern, Sitz und Fahrer gemalt, Flugzeuge (slot "plane") samt MGs,
Propeller und Pilot, Kleidung (slot "body") am Rumpf, Schuhe (slot "feet") an beiden Beinen.

  tools/kosmetik_pruefen.py                       alle Dateien prüfen
  tools/kosmetik_pruefen.py --bild blatt.png      zusätzlich alle als Bild (vorn, schräg, hinten)
  tools/kosmetik_pruefen.py --bild b.png ID ID    nur diese; mit --zusammen an einer Figur
  --kamera                                        Blick der Third-Person-Kamera (7 m, von hinten)

Braucht nur Python, kein Godot. Die Formen hier müssen denen in core/cosmetics/cosmetic_mesh.gd
entsprechen (gleicher Aufbau, gleiche Namen): Wer dort etwas ändert, ändert es auch hier.
"""
import json, math, pathlib, re, struct, sys, zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets/kosmetik"
SLOTS = ("hair", "face", "beard", "body", "feet", "kart", "plane")
RARITIES = ("common", "rare", "epic", "legendary")
SOURCES = ("start", "pass", "shop", "earned")
COUNT_TYPES = ("rounds", "wins", "matches", "match_wins", "last_places", "win_streak",
               "different_wins", "team_wins", "points", "tung_hits", "pass")
SHAPES = ("box", "ball", "cylinder", "ring", "tube", "drill", "coil", "comb", "brim")
PART_KEYS = {"shape", "color", "color2", "pos", "rot", "scale", "mirror", "outline", "size", "taper",
             "half", "radius", "top_radius", "height", "sides", "thickness", "points", "radii",
             "flat", "length", "tip_radius", "turns", "ridge", "band", "lines", "strands",
             "outer", "folds", "lift", "pull", "dip"}
FILE_KEYS = {"name", "description", "slot", "rarity", "source", "unlock", "with_crown", "full_head", "parts", "groups", "wheels", "exhaust", "lift", "propeller", "price", "sleeves"}
GROUP_KEYS = {"pivot", "swing", "spin", "hang", "mirror", "parts"}
MAX_TRIANGLES = 4000
# Autos: Farben des Spielers, Räder {Feld: (Vorgabe, kleinster, größter Wert)} wie in
# minigames/kartrennen/kart.gd, erlaubte Maße und der freie Raum für Fahrer und Lenkrad
PLAYER_COLORS = {"spieler": "#3372f2", "spieler_hell": "#709cf6", "spieler_dunkel": "#214a9d"}
WHEEL_SIZES = {"front_radius": (0.3, 0.2, 0.6), "rear_radius": (0.34, 0.2, 0.6), "width": (0.32, 0.15, 0.44)}
WHEEL_COLORS = {"tire": "#1f1f21", "rim": "#8c8f99"}
HEAD_BOUNDS = ((-0.95, 0.95), (-1.3, 0.8), (-0.75, 0.75))
KART_BOUNDS = ((-1.02, 1.02), (0.05, 1.8), (-1.75, 1.7))
# Schuhe: Boden unter dem rechten Bein = 0,0,0 (Bein x ±0.12, z ±0.13); links wird gespiegelt.
# Innen nicht über x -0.15 hinaus, sonst stoßen die Schuhe aneinander (Beine 0,32 m auseinander).
FEET_BOUNDS = ((-0.15, 0.3), (-0.01, 0.7), (-0.42, 0.35))
MAX_LIFT, LEG, HIP_TO_HEAD = 0.15, 0.65, 1.62
# Kleidung: Rumpfmitte = 0,0,0 (Rumpf x ±0.31, y ±0.35, z ±0.2, Kopfmitte 0,62 m darüber). Seitlich nicht
# in die Arme (ab x ±0.32), unten nicht weit über die Hüfte (y -0.35), sonst stecken die Beine darin.
BODY_BOUNDS = ((-0.32, 0.32), (-0.5, 0.45), (-0.4, 0.4))
TORSO_IN_HEAD = (0, -0.62, 0)
# Ärmel (nur Kleidung): rechter Arm, Schultergelenk = 0,0,0 (Arm x ±0.09, y 0.03 bis -0.57, z ±0.09); links gespiegelt
SLEEVE_BOUNDS = ((-0.14, 0.14), (-0.6, 0.07), (-0.14, 0.14))
SHOULDER_IN_HEAD = (0.41, -0.32, 0)
KART_FREE = (("Fahrer", (-0.37, 0.37), (0.67, 1.5), (0.1, 0.62)), ("Lenkrad", (-0.2, 0.2), (0.66, 0.96), (-0.45, -0.25)))
# Flugzeuge (minigames/flieger/biplane.gd): erlaubte Maße, Propellerscheibe und was frei bleiben muss
# (Pilot, Blick aus dem Cockpit nach vorn, die zwei MGs, das Instrumentenbrett der Ego-Sicht)
PLANE_BOUNDS = ((-4.6, 4.6), (-1.7, 2.2), (-3.2, 3.65))
# Ausnahmen nach oben (Kennung: höchstes y). Der Zwölfdecker ist absichtlich ein Turm: Trefferzonen wie bei
# allen, die oberen Decks liegen darüber (Wunsch aus dem Discord, Task 2623). Nur Optik, kein Vorteil.
TALL_PLANES = {"flieger_zwoelfdecker": 8.2}
PROP_POS, PROP_SIZE, PROP_SIZE_RANGE = (0, 0, -2.66), 2.7, (1.4, 3.2)
PROP_BOX = ((-0.6, 0.6), (-0.6, 0.6), (-3.1, -2.1))
PLANE_FREE = (("Pilot", (-0.24, 0.24), (0.52, 1.25), (0.1, 0.6)), ("Sicht nach vorn", (-0.2, 0.2), (0.7, 1.45), (-3.2, 0.1)),
              ("MGs", (-0.26, 0.26), (0.5, 0.64), (-1.6, -0.5)), ("Instrumente", (-0.27, 0.27), (0.5, 0.86), (-0.26, 0.1)))
VEHICLES = ("kart", "plane")
OUTLINE = 0.012
COMB_EDGE = 0.04


# --- Vektoren --------------------------------------------------------------------
def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def norm(a):
    l = math.sqrt(dot(a, a))
    return mul(a, 1 / l) if l > 1e-9 else (0.0, 0.0, 0.0)


# --- Formen (wie core/cosmetics/cosmetic_mesh.gd) -----------------------------------
# Ein Flächenstück (Patch) ist (Punkte, Dreiecke, glatt, Farbmischung je Punkt). Dreiecke laufen
# von außen gesehen gegen den Uhrzeigersinn.
def grid(rows, wrap_rows=False):
    """Rohr aus Ringen; die Ringe laufen von oben nach unten, im Ring von +X nach +Z."""
    n, m = len(rows[0]), len(rows)
    pts = [p for row in rows for p in row]
    tris = []
    for r in range(m if wrap_rows else m - 1):
        r2 = (r + 1) % m
        for c in range(n):
            c2 = (c + 1) % n
            a, b, d, e = r * n + c, r * n + c2, r2 * n + c, r2 * n + c2
            tris += [(a, b, d), (b, e, d)]
    return pts, tris


def strip(rows, weights):
    """Offener Streifen aus Reihen (wie grid, aber ohne die Enden zu verbinden), weights je Reihe."""
    n = len(rows[0])
    tris = []
    for r in range(len(rows) - 1):
        for a in range(r * n, r * n + n - 1):
            tris += [(a, a + 1, a + n), (a + 1, a + n + 1, a + n)]
    return [p for row in rows for p in row], tris, True, [w for w in weights for _ in range(n)]


def coil_depth(u):
    """Wie tief (0 bis 1) die offene Locke nach dem Anteil u ihrer Windungen hängt."""
    return 1 - (1 - min(max(u, 0.0), 1.0)) ** 1.3


def cap(ring, top):
    n = len(ring)
    center = mul((sum(p[0] for p in ring), sum(p[1] for p in ring), sum(p[2] for p in ring)), 1 / n)
    pts = [center] + list(ring)
    tris = []
    for c in range(n):
        a, b = 1 + c, 1 + (c + 1) % n
        tris.append((0, b, a) if top else (0, a, b))
    return pts, tris


def circle(radius, y, sides):
    return [(math.cos(math.tau * i / sides) * radius, y, math.sin(math.tau * i / sides) * radius)
            for i in range(sides)]


def spline(values, steps):
    """Catmull-Rom durch alle Werte (Tupel)."""
    out = []
    n = len(values)
    for i in range(n - 1):
        p0, p1, p2, p3 = values[max(i - 1, 0)], values[i], values[i + 1], values[min(i + 2, n - 1)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                    + (3 * b - a - 3 * c + d) * t * t * t)
                             for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(values[-1])
    return out


def on_curve(values, t):
    """Punkt bei t (0 bis 1) auf der Catmull-Rom-Kurve durch alle Werte."""
    n = len(values) - 1
    i = min(int(t * n), n - 1)
    t = t * n - i
    p0, p1, p2, p3 = values[max(i - 1, 0)], values[i], values[i + 1], values[min(i + 2, n)]
    return tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
                 for a, b, c, d in zip(p0, p1, p2, p3))


def comb(p):
    """Gekämmte Fläche durch die Führungslinien, Aufbau siehe _comb in cosmetic_mesh.gd."""
    lines, strands, ridge = p["lines"], p.get("strands", 5), p.get("ridge", 0.012)
    along, across = (len(lines[0]) - 1) * 3, strands * 3
    base = []
    for r in range(across + 1):
        guide = [on_curve([tuple(l[k]) for l in lines], r / across) for k in range(len(lines[0]))]
        base.append([on_curve(guide, c / along) for c in range(along + 1)])
    pts, weights, tris, n = [], [], [], along + 3
    for i in range(across + 3):
        for j in range(n):
            r, c = min(max(i - 1, 0), across), min(max(j - 1, 0), along)
            down = sub(base[min(r + 1, across)][c], base[max(r - 1, 0)][c])
            side = sub(base[r][min(c + 1, along)], base[r][max(c - 1, 0)])
            edge = i in (0, across + 2) or j in (0, along + 2)
            height = -COMB_EDGE if edge else ridge * math.sin(math.pi * (r % 3) / 3)
            pts.append(add(base[r][c], mul(norm(cross(down, side)), height)))
            weights.append(1.0 if edge or r % 3 == 0 else 0.0)
    for i in range(across + 2):
        for a in range(i * n, i * n + n - 1):
            tris += [(a, a + n, a + 1), (a + 1, a + n, a + n + 1)]
    return pts, tris, True, weights


def brim(p):
    """Hutkrempe, Aufbau siehe _brim in cosmetic_mesh.gd."""
    inner, outer, thick, folds = p["radius"], p["outer"], p.get("thickness", 0.03) / 2, p.get("folds", 2)
    sides, tops, bottoms = p.get("sides", 24) * 2, [], []
    for t in (0.0, 0.25, 0.5, 0.75, 0.93, 1.0):
        top, bottom = [], []
        for k in range(sides):
            a = math.tau * k / sides
            fold = 0.5 + 0.5 * math.cos(folds * a) if folds > 0 else 0.0
            reach = outer - p.get("pull", 0) * fold - inner
            lift, dip = p.get("lift", 0) * fold, p.get("dip", 0) * (1 - fold)
            sx, sy = reach, 1.6 * lift * t ** 0.6 - 2 * dip * t
            l = math.hypot(sx, sy)
            sx, sy = sx / l * thick, sy / l * thick
            r, y = inner + reach * t, lift * t ** 1.6 - dip * t * t
            top.append((math.cos(a) * (r - sy), y + sx, math.sin(a) * (r - sy)))
            bottom.append((math.cos(a) * (r + sy), y - sx, math.sin(a) * (r + sy)))
        tops.append(top)
        bottoms.insert(0, bottom)
    edge = grid([tops[4], tops[5], bottoms[0], bottoms[1]])
    return [(*grid(tops[:5]), True, None), (*edge, True, [1.0] * len(edge[0])),
            (*grid(bottoms[1:] + [tops[0]]), True, None)]


def shape_patches(p):
    shape = p["shape"]
    flat = []
    if shape == "box":
        x, y, z = (v / 2 for v in p["size"])
        t = p.get("taper", 1.0)
        c = [(-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z),
             (-x * t, y, -z * t), (x * t, y, -z * t), (x * t, y, z * t), (-x * t, y, z * t)]
        # je Seite vier Ecken, von außen gegen den Uhrzeigersinn
        for q in ((0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (2, 6, 7, 3), (1, 5, 6, 2), (3, 7, 4, 0)):
            flat.append(([c[i] for i in q], [(0, 1, 2), (0, 2, 3)], False, None))
    elif shape == "ball":
        x, y, z = (v / 2 for v in p["size"])
        half = p.get("half", False)
        sides = p.get("sides", 14)
        rings = 5 if half else 8
        end = math.pi / 2 if half else math.pi
        rows = []
        for i in range(rings + 1):
            a = end * i / rings
            rows.append([(q[0] * x, math.cos(a) * y, q[2] * z) for q in circle(math.sin(a), 0, sides)])
        flat.append((*grid(rows), True, None))
        if half:
            flat.append((*cap(rows[-1], False), False, None))
    elif shape == "cylinder":
        h = p["height"] / 2
        sides = p.get("sides", 14)
        r, rt = p["radius"], p.get("top_radius", p["radius"])
        rows = [circle(rt, h, sides), circle(r, -h, sides)]
        flat.append((*grid(rows), sides > 8, None))
        if rt > 0.002:
            flat.append((*cap(rows[0], True), False, None))
        flat.append((*cap(rows[1], False), False, None))
    elif shape == "ring":
        sides, tube = p.get("sides", 16), 6
        rows = []
        for j in range(tube):
            a = -math.tau * j / tube
            rows.append(circle(p["radius"] + math.cos(a) * p["thickness"], math.sin(a) * p["thickness"], sides))
        flat.append((*grid(rows, True), True, None))
    elif shape == "tube":
        pts = [tuple(v) for v in p["points"]]
        rad = p["radii"]
        path = spline([(*a, r) for a, r in zip(pts, rad)], 4)
        sides, squash = p.get("sides", 8), p.get("flat", 1.0)
        rows, weights, n = [], [], None
        for i, q in enumerate(path):
            a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
            t = norm(sub(b, a))
            if n is None:
                n = (1.0, 0.0, 0.0) if abs(t[0]) < 0.9 else (0.0, 0.0, 1.0)
            n = norm(sub(n, mul(t, dot(n, t))))
            bi = cross(t, n)
            r = max(q[3], 0.001)
            rows.append([add(q[:3], add(mul(n, math.cos(math.tau * k / sides) * r),
                                        mul(bi, math.sin(math.tau * k / sides) * r * squash)))
                         for k in range(sides)])
            weights += [i / (len(path) - 1)] * sides
        flat.append((*grid(rows), True, weights))
        flat.append((*cap(rows[0], True), False, [0.0] * (sides + 1)))
        flat.append((*cap(rows[-1], False), False, [1.0] * (sides + 1)))
    elif shape == "drill":
        sides, turns, ridge = p.get("sides", 14), p["turns"], p.get("ridge", 0.35)
        n = max(2, round(turns * 8))
        rows, weights = [], []
        for j in range(n + 1):
            t = j / n
            base = (p["radius"] + (p["tip_radius"] - p["radius"]) * t) * min(1.0, 0.6 + t * 4.0)
            row = []
            for k in range(sides):
                s = (turns * t + k / sides) % 1.0
                groove = abs(2 * s - 1) # 1 = Rille, 0 = Grat
                r = base * (1 - ridge * groove)
                a = math.tau * k / sides
                row.append((math.cos(a) * r, -p["length"] * t, math.sin(a) * r))
                weights.append(groove)
            rows.append(row)
        flat.append((*grid(rows), True, weights))
        flat.append((*cap(rows[0], True), False, [0.0] * (sides + 1)))
        flat.append((*cap(rows[-1], False), False, [0.0] * (sides + 1)))
    elif shape == "coil":
        turns, band, thick = p["turns"], p.get("band", 0.7), p.get("thickness", 0.016)
        n = round(turns * p.get("sides", 16))
        lines = [[] for _ in range(6)] # außen oben, Mitte, unten, innen unten, Mitte, oben
        for i in range(n + 1):
            s = turns * i / n
            top = -p["length"] * coil_depth((s - 0.6) / turns)
            height = (top + p["length"] * coil_depth((s + 0.4) / turns)) * band * min(1.0, (turns - s) / 0.9)
            height = max(height, 0.004)
            r = p["radius"] + (p["tip_radius"] - p["radius"]) * s / turns
            bulge, wall = min(height * 0.12, r * 0.3), min(thick, r * 0.5)
            x, z = math.cos(math.tau * s), math.sin(math.tau * s)
            for k in range(3):
                y, q = top - height * k / 2, r + (bulge if k == 1 else 0)
                lines[k].append((x * q, y, z * q))
                lines[5 - k].append((x * (q - wall), y, z * (q - wall)))
        flat.append(strip(lines[0:3], (0.0, 0.0, 0.3)))
        flat.append(strip(lines[2:4], (0.3, 0.3)))
        flat.append(strip(lines[3:6], (1.0, 1.0, 1.0)))
        flat.append(strip([lines[5], lines[0]], (0.0, 0.0)))
        for i in (0, -1): # Enden schließen
            flat.append((*cap([line[i] for line in lines], i != 0), False, [0.0] * 7))
    elif shape == "comb":
        flat.append(comb(p))
    elif shape == "brim":
        flat += brim(p)
    return flat


def rotation(deg):
    """Wie Basis.from_euler in Godot: R = Ry * Rx * Rz."""
    x, y, z = (math.radians(v) for v in deg)
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    def turn(p):
        p = (p[0] * cz - p[1] * sz, p[0] * sz + p[1] * cz, p[2])
        p = (p[0], p[1] * cx - p[2] * sx, p[1] * sx + p[2] * cx)
        return (p[0] * cy + p[2] * sy, p[1], -p[0] * sy + p[2] * cy)
    return turn


def color(text):
    text = PLAYER_COLORS.get(text, text)
    return tuple(int(text[i:i + 2], 16) / 255 for i in (1, 3, 5))


def part_triangles(p):
    """[(Punkte, Normalen, Farben, Umriss-Punkte)] je Dreieck, in Kopf-Koordinaten."""
    turn = rotation(p.get("rot", (0, 0, 0)))
    pos, scale = p.get("pos", (0, 0, 0)), p.get("scale", (1, 1, 1))
    c1 = color(p["color"])
    c2 = color(p.get("color2", p["color"]))
    out = []
    for side in ((1, -1) if p.get("mirror") else (1,)):
        faces, hull = [], {}
        for pts, tris, smooth, weights in shape_patches(p):
            pts = [add(turn((q[0] * scale[0], q[1] * scale[1], q[2] * scale[2])), pos) for q in pts]
            if side < 0:
                pts = [(-q[0], q[1], q[2]) for q in pts]
                tris = [(a, c, b) for a, b, c in tris]
            normals = [(0.0, 0.0, 0.0)] * len(pts)
            for a, b, c in tris:
                face = cross(sub(pts[b], pts[a]), sub(pts[c], pts[a]))
                if dot(face, face) < 1e-14:
                    continue
                for i in (a, b, c):
                    normals[i] = add(normals[i], face)
                    key = tuple(round(v, 4) for v in pts[i])
                    hull[key] = add(hull.get(key, (0.0, 0.0, 0.0)), norm(face))
            for a, b, c in tris:
                face = cross(sub(pts[b], pts[a]), sub(pts[c], pts[a]))
                if dot(face, face) < 1e-14:
                    continue
                cols = [c1 if weights is None else tuple(u + (v - u) * weights[i] for u, v in zip(c1, c2))
                        for i in (a, b, c)]
                faces.append(([pts[i] for i in (a, b, c)],
                              [norm(normals[i]) if smooth else norm(face) for i in (a, b, c)], cols))
        for pts, normals, cols in faces:
            rim = None
            if p.get("outline", True):
                rim = [add(q, mul(norm(hull[tuple(round(v, 4) for v in q)]), OUTLINE)) for q in pts]
            out.append((pts, normals, cols, rim))
    return out


def mirrored(tri):
    pts, normals, cols, rim = tri
    flip = lambda l: None if l is None else [(-l[i][0], l[i][1], l[i][2]) for i in (0, 2, 1)]
    return flip(pts), flip(normals), [cols[i] for i in (0, 2, 1)], flip(rim)


def cosmetic_triangles(data):
    out = []
    for p in data.get("parts", []):
        out += part_triangles(p)
    for g in data.get("groups", []):
        tris = [t for p in g["parts"] for t in part_triangles(p)]
        out += tris
        if g.get("mirror"):
            out += [mirrored(t) for t in tris]
    return out


# --- Prüfung ---------------------------------------------------------------------
def numbers(v, count=None):
    return isinstance(v, list) and (count is None or len(v) == count) and \
        all(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) for x in v)


def check_part(p, where, errors, vehicle=False):
    before = len(errors)
    if not isinstance(p, dict):
        errors.append(f"{where}: ein Teil muss in {{ }} stehen")
        return
    for key in set(p) - PART_KEYS:
        errors.append(f"{where}: unbekanntes Feld '{key}'")
    shape = p.get("shape")
    if shape not in SHAPES:
        errors.append(f"{where}: shape muss eines von {', '.join(SHAPES)} sein")
        return
    for key in ("color", "color2"):
        if vehicle and p.get(key) in PLAYER_COLORS:
            continue
        if (key == "color" or key in p) and not re.fullmatch(r"#[0-9a-fA-F]{6}", str(p.get(key))):
            errors.append(f"{where}: {key} muss wie \"#39c5bb\" aussehen")
    for key in ("pos", "rot", "scale"):
        if key in p and not numbers(p[key], 3):
            errors.append(f"{where}: {key} braucht drei Zahlen")
    for key in ("mirror", "outline", "half"):
        if key in p and not isinstance(p[key], bool):
            errors.append(f"{where}: {key} muss true oder false sein")
    need = {"box": (), "ball": (), "cylinder": ("radius", "height"), "ring": ("radius", "thickness"), "tube": (),
            "drill": ("radius", "tip_radius", "length", "turns"),
            "coil": ("radius", "tip_radius", "length", "turns"), "comb": (), "brim": ("radius", "outer")}[shape]
    for key in ("radius", "height", "thickness", "tip_radius", "length", "turns", "top_radius", "sides",
                "ridge", "taper", "flat", "band", "outer", "lift", "pull", "dip"):
        if (key in need or key in p) and not numbers([p.get(key)]):
            errors.append(f"{where}: {key} muss eine Zahl sein")
    if isinstance(p.get("sides"), (int, float)) and not (3 <= p["sides"] <= 24 and p["sides"] == int(p["sides"])):
        errors.append(f"{where}: sides muss eine ganze Zahl von 3 bis 24 sein")
    if shape in ("box", "ball") and not numbers(p.get("size"), 3):
        errors.append(f"{where}: size braucht drei Zahlen")
    if shape == "drill" and numbers([p.get("turns")]) and not 1 <= p["turns"] <= 8:
        errors.append(f"{where}: turns muss zwischen 1 und 8 liegen")
    if shape == "coil" and numbers([p.get("turns")]) and not 1.5 <= p["turns"] <= 8:
        errors.append(f"{where}: turns muss bei coil zwischen 1.5 und 8 liegen")
    if shape == "coil" and "band" in p and numbers([p["band"]]) and not 0.1 <= p["band"] <= 1:
        errors.append(f"{where}: band muss zwischen 0.1 und 1 liegen")
    if shape == "brim":
        if "folds" in p and not (isinstance(p["folds"], int) and 0 <= p["folds"] <= 6):
            errors.append(f"{where}: folds muss eine ganze Zahl von 0 bis 6 sein")
        if numbers([p.get("radius"), p.get("outer"), p.get("pull", 0)]) and p["outer"] - max(p.get("pull", 0), 0) <= p["radius"]:
            errors.append(f"{where}: outer minus pull muss größer als radius sein")
    if shape == "tube":
        pts = p.get("points")
        if not isinstance(pts, list) or not 2 <= len(pts) <= 12 or not all(numbers(q, 3) for q in pts):
            errors.append(f"{where}: points braucht 2 bis 12 Punkte mit je drei Zahlen")
        elif not numbers(p.get("radii"), len(pts)):
            errors.append(f"{where}: radii braucht genauso viele Zahlen wie points Punkte hat")
    if shape == "comb":
        lines = p.get("lines")
        if not isinstance(lines, list) or not 2 <= len(lines) <= 12 or not all(
                isinstance(l, list) and 2 <= len(l) <= 6 and len(l) == len(lines[0]) and all(numbers(q, 3) for q in l) for l in lines):
            errors.append(f"{where}: lines braucht 2 bis 12 Linien mit gleich vielen (2 bis 6) Punkten")
        if "strands" in p and not (isinstance(p["strands"], int) and 1 <= p["strands"] <= 12):
            errors.append(f"{where}: strands muss eine ganze Zahl von 1 bis 12 sein")
    return len(errors) == before


def check_wheels(data, kart, errors):
    if "wheels" not in data:
        return
    w = data["wheels"]
    if not kart or not isinstance(w, dict):
        errors.append("wheels gibt es nur bei Autos (slot 'kart') und muss in { } stehen")
        return
    for key, value in w.items():
        if key in WHEEL_SIZES:
            _, lo, hi = WHEEL_SIZES[key]
            if not numbers([value]) or not lo <= value <= hi:
                errors.append(f"wheels: {key} muss zwischen {lo} und {hi} liegen")
        elif key in WHEEL_COLORS:
            if not re.fullmatch(r"#[0-9a-fA-F]{6}", str(value)):
                errors.append(f"wheels: {key} muss wie \"#39c5bb\" aussehen")
        else:
            errors.append(f"wheels: unbekanntes Feld '{key}'")



def check_exhaust(data, kart, errors):
    """Abgase (nur Autos): pos = 1 bis 4 Öffnungen im erlaubten Raum, strength 0.5 bis 3, color."""
    if "exhaust" not in data:
        return
    e = data["exhaust"]
    if not kart or not isinstance(e, dict):
        errors.append("exhaust gibt es nur bei Autos (slot 'kart') und muss in { } stehen")
        return
    pts = e.get("pos")
    if not isinstance(pts, list) or not 1 <= len(pts) <= 4 or not all(numbers(q, 3) for q in pts):
        errors.append("exhaust: pos braucht 1 bis 4 Punkte mit je drei Zahlen")
    elif not all(lo <= q[i] <= hi for q in pts for i, (lo, hi) in enumerate(KART_BOUNDS)):
        errors.append("exhaust: ein Punkt liegt außerhalb des erlaubten Raums")
    if "strength" in e and (not numbers([e["strength"]]) or not 0.5 <= e["strength"] <= 3):
        errors.append("exhaust: strength muss zwischen 0.5 und 3 liegen")
    if "color" in e and not re.fullmatch(r"#[0-9a-fA-F]{6}", str(e["color"])):
        errors.append("exhaust: color muss wie \"#39c5bb\" aussehen")
    for key in e:
        if key not in ("pos", "strength", "color"):
            errors.append(f"exhaust: unbekanntes Feld '{key}'")


def check_propeller(data, plane, errors):
    """Propellerscheibe (nur Flugzeuge): pos im Rahmen um die Nase, size im erlaubten Bereich."""
    if "propeller" not in data:
        return
    e = data["propeller"]
    if not plane or not isinstance(e, dict):
        errors.append("propeller gibt es nur bei Flugzeugen (slot 'plane') und muss in { } stehen")
        return
    if "pos" in e and (not numbers(e["pos"], 3) or not all(lo <= v <= hi for v, (lo, hi) in zip(e["pos"], PROP_BOX))):
        errors.append(f"propeller: pos braucht drei Zahlen in x {PROP_BOX[0]}, y {PROP_BOX[1]}, z {PROP_BOX[2]}")
    if "size" in e and (not numbers([e["size"]]) or not PROP_SIZE_RANGE[0] <= e["size"] <= PROP_SIZE_RANGE[1]):
        errors.append(f"propeller: size muss zwischen {PROP_SIZE_RANGE[0]} und {PROP_SIZE_RANGE[1]} liegen")
    for key in e:
        if key not in ("pos", "size"):
            errors.append(f"propeller: unbekanntes Feld '{key}'")


def blocked(tris, rooms=KART_FREE):
    """Welche freizuhaltenden Räume eines Autos oder Flugzeugs verstellt sind (Dreiecke fein abgetastet)."""
    hit = set()
    for tri in tris:
        a, b, c = tri[0]
        for name, *room in rooms:
            if any(max(q[k] for q in (a, b, c)) < lo or min(q[k] for q in (a, b, c)) > hi
                   for k, (lo, hi) in enumerate(room)):
                continue
            n = 1 + int(max(math.dist(a, b), math.dist(b, c), math.dist(a, c)) / 0.02)
            for i in range(n + 1):
                for j in range(n + 1 - i):
                    q = [a[k] + (b[k] - a[k]) * i / n + (c[k] - a[k]) * j / n for k in range(3)]
                    if all(lo < v < hi for v, (lo, hi) in zip(q, room)):
                        hit.add(name)
                        break
                if name in hit:
                    break
    return hit


def check(path, minigames):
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
    for key, limit in (("name", 28), ("description", 120)):
        v = data.get(key)
        if not isinstance(v, str) or not v.strip() or len(v) > limit:
            errors.append(f"{key} muss ein Text mit höchstens {limit} Zeichen sein")
    if data.get("slot") not in SLOTS:
        errors.append(f"slot muss eines von {', '.join(SLOTS)} sein")
    if data.get("rarity") not in RARITIES:
        errors.append(f"rarity muss eines von {', '.join(RARITIES)} sein")
    if data.get("source") not in SOURCES:
        errors.append(f"source muss eines von {', '.join(SOURCES)} sein")
    if "with_crown" in data and not isinstance(data["with_crown"], bool):
        errors.append("with_crown muss true oder false sein")
    if "full_head" in data and not isinstance(data["full_head"], bool):
        errors.append("full_head muss true oder false sein")
    kart = data.get("slot") == "kart"
    plane = data.get("slot") == "plane"
    feet = data.get("slot") == "feet"
    body = data.get("slot") == "body"
    if "lift" in data and (not feet or not numbers([data["lift"]]) or not 0 <= data["lift"] <= MAX_LIFT):
        errors.append(f"lift gibt es nur bei Schuhen (slot 'feet'), Zahl von 0 bis {MAX_LIFT}")
    check_wheels(data, kart, errors)
    check_exhaust(data, kart, errors)
    check_propeller(data, plane, errors)
    u = data.get("unlock")
    if not isinstance(u, dict):
        errors.append("unlock fehlt")
    else:
        kind, count = u.get("type"), u.get("count", 1)
        if kind not in ("start", "win_minigame", "shop") + COUNT_TYPES:
            errors.append(f"unlock: type '{kind}' gibt es nicht")
        if kind == "win_minigame" and u.get("minigame") not in minigames:
            errors.append(f"unlock: Minispiel '{u.get('minigame')}' gibt es nicht")
        if not isinstance(count, int) or isinstance(count, bool) or not 1 <= count <= 1000:
            errors.append("unlock: count muss eine ganze Zahl ab 1 sein")
        for fixed in ("start", "pass", "shop"):
            if (data.get("source") == fixed) != (kind == fixed):
                errors.append(f"source '{data.get('source')}' passt nicht zu unlock type '{kind}'")
        for key in set(u) - {"type", "count", "minigame"}:
            errors.append(f"unlock: unbekanntes Feld '{key}'")
    price = data.get("price")
    if data.get("source") == "shop":
        if not isinstance(price, int) or isinstance(price, bool) or not 1 <= price <= 100000:
            errors.append("price (Mongo-Münzen, ganze Zahl ab 1) ist bei source 'shop' Pflicht")
    elif "price" in data:
        errors.append("price gibt es nur bei source 'shop'")
    parts, groups = data.get("parts", []), data.get("groups", [])
    if not isinstance(parts, list) or not isinstance(groups, list) or not (parts or groups):
        return data, errors + ["es fehlen Teile (parts oder groups)"]
    for i, p in enumerate(parts):
        check_part(p, f"Teil {i + 1}", errors, kart or plane)
    sleeves = data.get("sleeves", [])
    if "sleeves" in data and (not body or not isinstance(sleeves, list) or not sleeves):
        errors.append("sleeves (Ärmel) gibt es nur bei Kleidung (slot 'body'), als Liste von Teilen")
        sleeves = []
    for i, p in enumerate(sleeves):
        check_part(p, f"Ärmel, Teil {i + 1}", errors)
    for i, g in enumerate(groups):
        where = f"Gruppe {i + 1}"
        if not isinstance(g, dict) or not isinstance(g.get("parts"), list) or not g["parts"]:
            errors.append(f"{where}: braucht parts")
            continue
        for key in set(g) - GROUP_KEYS:
            errors.append(f"{where}: unbekanntes Feld '{key}'")
        if not numbers(g.get("pivot"), 3):
            errors.append(f"{where}: pivot braucht drei Zahlen")
        for key in ("swing", "spin"):
            if key in g and not numbers([g[key]]):
                errors.append(f"{where}: {key} muss eine Zahl sein")
        if "hang" in g:
            if not numbers([g["hang"]]) or not 0 <= g["hang"] <= 1:
                errors.append(f"{where}: hang muss eine Zahl von 0 bis 1 sein")
            elif g.get("spin"):
                errors.append(f"{where}: hang geht nicht zusammen mit spin")
            elif data.get("slot") not in ("hair", "face", "beard"):
                errors.append(f"{where}: hang gibt es nur am Kopf (hair, face, beard)")
        for k, p in enumerate(g["parts"]):
            check_part(p, f"{where}, Teil {k + 1}", errors, kart or plane)
    if errors:
        return data, errors
    # Maße (Kopfmitte = 0,0,0; Kopf 0.52 x 0.50 x 0.48; vorn ist -Z)
    tris = cosmetic_triangles(data)
    arm = sleeve_triangles(data)
    if len(tris) + 2 * len(arm) > MAX_TRIANGLES:
        errors.append(f"{len(tris) + 2 * len(arm)} Dreiecke, höchstens {MAX_TRIANGLES}")
    for axis, (lo, hi) in enumerate(SLEEVE_BOUNDS if arm else ()):
        a, b = min(q[axis] for t in arm for q in t[0]), max(q[axis] for t in arm for q in t[0])
        if a < lo or b > hi:
            errors.append(f"Ärmel zu groß: {'xyz'[axis]} reicht von {a:.2f} bis {b:.2f}, erlaubt {lo} bis {hi}")
    pts = [q for t in tris for q in t[0]]
    for axis, (lo, hi) in enumerate(KART_BOUNDS if kart else PLANE_BOUNDS if plane else FEET_BOUNDS if feet
                                    else BODY_BOUNDS if body else HEAD_BOUNDS):
        if plane and axis == 1:
            hi = TALL_PLANES.get(path.stem, hi)
        a, b = min(q[axis] for q in pts), max(q[axis] for q in pts)
        if a < lo or b > hi:
            errors.append(f"zu groß: {'xyz'[axis]} reicht von {a:.2f} bis {b:.2f}, erlaubt {lo} bis {hi}")
    if kart or plane:
        for name in sorted(blocked(tris, KART_FREE if kart else PLANE_FREE)):
            errors.append(f"kein Platz für: {name}")
    if feet and not any(q[1] < 0.03 for q in pts):
        errors.append("Schuh steht nicht auf dem Boden (kein Teil unter y = 0.03)")
    if feet and data.get("lift", 0) > 0 and not any(abs(q[0]) < 0.1 and abs(q[2]) < 0.1 and q[1] > data["lift"] - 0.01 for q in pts):
        errors.append("lift: unter dem gekürzten Bein ist nichts (Bein endet bei y = lift)")
    if data["slot"] not in ("face", "feet", "body") + VEHICLES and any(abs(q[0]) < 0.2 and -0.03 < q[1] < 0.12 and q[2] < -0.2 for q in pts):
        errors.append("verdeckt die Augen (das darf nur slot 'face')")
    return data, errors


# --- Vorschau: kleiner Software-Renderer --------------------------------------------
BODY = [ # Maße aus core/character/character.tscn, relativ zur Kopfmitte (y 1.62)
    ("box", (0.62, 0.7, 0.4), (0, -0.62, 0), "#3372f2"), ("box", (0.52, 0.5, 0.48), (0, 0, 0), "#6695f5"),
    ("box", (0.18, 0.6, 0.18), (-0.41, -0.59, 0), "#3372f2"), ("box", (0.18, 0.6, 0.18), (0.41, -0.59, 0), "#3372f2"),
    ("box", (0.24, 0.65, 0.26), (-0.16, -1.295, 0), "#214a9d"), ("box", (0.24, 0.65, 0.26), (0.16, -1.295, 0), "#214a9d"),
    ("ball", (0.17,) * 3, (-0.12, 0.05, -0.22), "#ffffff"), ("ball", (0.17,) * 3, (0.12, 0.05, -0.22), "#ffffff"),
    ("ball", (0.09,) * 3, (-0.12, 0.05, -0.28), "#0d0d0d"), ("ball", (0.09,) * 3, (0.12, 0.05, -0.28), "#0d0d0d")]


def body_triangles(lift=0):
    """Figur; mit Absatz (lift) sind die Beine so viel kürzer, wie in core/character/character.gd."""
    out = []
    for s, size, pos, c in BODY:
        if size == (0.24, 0.65, 0.26):
            size, pos = (0.24, LEG - lift, 0.26), (pos[0], -HIP_TO_HEAD + lift + (LEG - lift) / 2, 0)
        out += part_triangles({"shape": s, "size": size, "pos": pos, "color": c, "outline": s == "box"})
    return out


def on_torso(tris):
    """Kleidung an den Rumpf der Figur (Kopfmitte = 0,0,0)."""
    move = lambda l: l and [add(q, TORSO_IN_HEAD) for q in l]
    return [(move(pts), normals, cols, move(rim)) for pts, normals, cols, rim in tris]


def sleeve_triangles(data):
    """Ärmel am rechten Arm (Schultergelenk = 0,0,0)."""
    return [t for p in data.get("sleeves", []) for t in part_triangles(p)]


def on_arms(tris):
    """Ärmel an beide Arme der Figur (Kopfmitte = 0,0,0), links gespiegelt."""
    move = lambda l, x: l and [add(q, (x, SHOULDER_IN_HEAD[1], 0)) for q in l]
    right = [(move(pts, SHOULDER_IN_HEAD[0]), normals, cols, move(rim, SHOULDER_IN_HEAD[0])) for pts, normals, cols, rim in tris]
    left = [mirrored(t) for t in tris]
    return right + [(move(pts, -SHOULDER_IN_HEAD[0]), normals, cols, move(rim, -SHOULDER_IN_HEAD[0]))
                    for pts, normals, cols, rim in left]


def on_feet(tris):
    """Schuh an beide Beine der Figur (Kopfmitte = 0,0,0), links gespiegelt."""
    move = lambda l, x: l and [add(q, (x, -HIP_TO_HEAD, 0)) for q in l]
    right = [(move(pts, 0.16), normals, cols, move(rim, 0.16)) for pts, normals, cols, rim in tris]
    left = [mirrored(t) for t in tris]
    return right + [(move(pts, -0.16), normals, cols, move(rim, -0.16)) for pts, normals, cols, rim in left]


# Auto: Fahrer in Sitzhaltung, Sitz und Lenkrad (Maße aus minigames/kartrennen/kart.gd). Die Figur
# ist dort 0,72-mal so groß, ihre Kopfmitte liegt bei HEAD_IN_KART.
HEAD_IN_KART, KART_FIGURE = (0, 1.226, 0.42), 0.72
KART_BODY = [
    ("box", (0.45, 0.5, 0.29), (0, 0.78, 0.42), "#3372f2", 0), ("box", (0.37, 0.36, 0.35), HEAD_IN_KART, "#6695f5", 0),
    ("box", (0.13, 0.43, 0.13), (-0.295, 0.82, 0.34), "#3372f2", 23), ("box", (0.13, 0.43, 0.13), (0.295, 0.82, 0.34), "#3372f2", 23),
    ("box", (0.17, 0.19, 0.47), (-0.115, 0.53, 0.19), "#214a9d", 0), ("box", (0.17, 0.19, 0.47), (0.115, 0.53, 0.19), "#214a9d", 0),
    ("ball", (0.12,) * 3, (-0.086, 1.26, 0.26), "#ffffff", 0), ("ball", (0.12,) * 3, (0.086, 1.26, 0.26), "#ffffff", 0),
    ("box", (0.7, 0.12, 0.6), (0, 0.5, 0.45), "#1f1f21", 0), ("box", (0.7, 0.32, 0.12), (0, 0.64, 0.8), "#1f1f21", 0)]


def kart_body(wheels):
    parts = [{"shape": s, "size": size, "pos": pos, "color": c, "rot": (rx, 0, 0), "outline": s == "box"}
             for s, size, pos, c, rx in KART_BODY]
    parts.append({"shape": "ring", "radius": 0.15, "thickness": 0.02, "pos": (0, 0.78, -0.35), "rot": (63, 0, 0),
                  "color": "#1f1f21", "outline": False})
    size = {k: wheels.get(k, v[0]) for k, v in WHEEL_SIZES.items()}
    look = {k: wheels.get(k, v) for k, v in WHEEL_COLORS.items()}
    for z, r in ((-0.85, size["front_radius"]), (0.8, size["rear_radius"])):
        for radius, width, c in ((r, size["width"], look["tire"]), (r * 0.55, size["width"] + 0.02, look["rim"])):
            parts.append({"shape": "cylinder", "radius": radius, "height": width, "pos": (0.78, r, z), "rot": (0, 0, 90),
                          "sides": 12, "color": c, "mirror": True, "outline": False})
    return [t for p in parts for t in part_triangles(p)]


# Flugzeug: Pilot in Sitzhaltung (0,6-mal so groß, Kopfmitte bei HEAD_IN_PLANE), die zwei MGs und die
# Propellerscheibe als dünner Ring (Maße aus minigames/flieger/biplane.gd)
HEAD_IN_PLANE, PLANE_FIGURE = (0, 0.751, 0.35), 0.6


def plane_body(propeller, pilot=True):
    """pilot False: ohne Figur, wie in der Ego-Sicht (dort ist die eigene Figur unsichtbar)."""
    k = PLANE_FIGURE / KART_FIGURE # Pilot: wie der Fahrer im Kart, nur kleiner und anders gesetzt
    figure = [(s, tuple(v * k for v in size), add(mul(sub(pos, HEAD_IN_KART), k), HEAD_IN_PLANE), c, rx)
             for s, size, pos, c, rx in KART_BODY[:8]]
    parts = [{"shape": s, "size": size, "pos": pos, "color": c, "rot": (rx, 0, 0), "outline": s == "box"}
             for s, size, pos, c, rx in figure] if pilot else []
    for x in (-0.18, 0.18):
        parts.append({"shape": "box", "size": (0.12, 0.14, 0.85), "pos": (x, 0.53, -0.95), "color": "#1a1a1c"})
        parts.append({"shape": "cylinder", "radius": 0.035, "height": 0.25, "pos": (x, 0.56, -1.45), "rot": (90, 0, 0),
                      "color": "#1a1a1c", "outline": False})
    size = propeller.get("size", PROP_SIZE)
    parts.append({"shape": "ring", "radius": size / 2 - 0.03, "thickness": 0.03, "pos": propeller.get("pos", PROP_POS),
                  "rot": (90, 0, 0), "color": "#c8c8c8", "outline": False, "sides": 24})
    return [t for p in parts for t in part_triangles(p)]


def on_pilot(tris):
    """Kopfsachen auf den Kopf des Piloten setzen."""
    move = lambda l: l and [add(mul(q, PLANE_FIGURE), HEAD_IN_PLANE) for q in l]
    return [(move(pts), normals, cols, move(rim)) for pts, normals, cols, rim in tris]


def on_driver(tris):
    """Kopfsachen auf den Kopf des Fahrers setzen."""
    move = lambda l: l and [add(mul(q, KART_FIGURE), HEAD_IN_KART) for q in l]
    return [(move(pts), normals, cols, move(rim)) for pts, normals, cols, rim in tris]


def render(tris, eye, target, fov, w, h):
    back = norm(sub(eye, target))
    right = norm(cross((0, 1, 0), back))
    up = cross(back, right)
    f = (h / 2) / math.tan(math.radians(fov) / 2)
    buf = [(0.20, 0.17, 0.28)] * (w * h)
    depth = [0.0] * (w * h)
    sun, fill = norm((-0.5, 1.0, 0.45 if eye[2] > 0 else -0.7)), norm(sub(eye, target))

    def draw(pts, cols):
        s = []
        for q in pts:
            d = sub(q, eye)
            z = -dot(d, back)
            if z < 0.05:
                return
            s.append((w / 2 + dot(d, right) * f / z, h / 2 - dot(d, up) * f / z, 1 / z))
        (x0, y0, z0), (x1, y1, z1), (x2, y2, z2) = s
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if area >= -1e-9:
            return # Rückseite (Bild-y läuft nach unten)
        for y in range(max(0, int(min(y0, y1, y2))), min(h - 1, int(max(y0, y1, y2)) + 1) + 1):
            for x in range(max(0, int(min(x0, x1, x2))), min(w - 1, int(max(x0, x1, x2)) + 1) + 1):
                px, py = x + 0.5, y + 0.5
                a = ((x1 - px) * (y2 - py) - (x2 - px) * (y1 - py)) / area
                b = ((x2 - px) * (y0 - py) - (x0 - px) * (y2 - py)) / area
                c = 1 - a - b
                if a < 0 or b < 0 or c < 0:
                    continue
                z = a * z0 + b * z1 + c * z2
                i = y * w + x
                if z > depth[i]:
                    depth[i] = z
                    buf[i] = tuple(a * u + b * v + c * t for u, v, t in zip(*cols))
    for pts, normals, cols, rim in tris:
        lit = []
        for n, c in zip(normals, cols):
            l = 0.42 + 0.5 * max(0.0, dot(n, sun)) + 0.18 * max(0.0, dot(n, fill))
            lit.append(tuple(min(1.0, v * l) for v in c))
        draw(pts, lit)
        if rim:
            draw(rim[::-1], [(0.07, 0.05, 0.1)] * 3)
    return buf


def save_png(path, w, h, buf):
    raw = b"".join(b"\0" + bytes(int(max(0.0, min(1.0, v)) * 255) for px in buf[y * w:(y + 1) * w] for v in px)
                   for y in range(h))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    pathlib.Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                                   + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def sheet(path, figures, game_camera, per_row=2):
    """Eine Figur (Dreiecke samt Körper, Art "kopf", "rumpf", "schuhe", "auto", "flugzeug" oder "ganz") je Zelle mit drei Ansichten
    nebeneinander, per_row Figuren pro Zeile."""
    w, h = 250, 300
    views = [((-1.15, 0.35, -3.1), (0, -0.22, 0), 41), ((2.9, 0.45, -1.0), (0, -0.22, 0), 41),
             ((0.7, 0.5, 3.2), (0, -0.22, 0), 41)]
    if game_camera:
        # ThirdPersonCamera: 7 m Abstand, Blickpunkt 1,6 m hoch, Neigung -0,45, Sichtfeld 70 Grad
        views = [((0, math.sin(0.45) * 7, math.cos(0.45) * 7), (0, 0, 0), 25)]
    kart_views = [((-2.6, 1.9, -4.3), (0, 0.65, 0), 52), ((5.2, 1.2, -0.4), (0, 0.65, 0), 52), ((1.7, 2.1, 4.7), (0, 0.65, 0), 52)]
    if game_camera:
        kart_views = [((0, 2.7, 6.5), (0, 0.8, 0), 25)] # Kamera des Kartrennens
    plane_views = [((-6.5, 3.6, -9.5), (0, 0.2, 0), 46), ((11.0, 2.0, -0.8), (0, 0.2, 0), 46), ((4.0, 4.5, 10.5), (0, 0.2, 0), 46)]
    if game_camera:
        plane_views = [((0, 0.86, 0.35), (0, 0.86, -10), 75)] # Ego-Sicht aus dem Cockpit
    feet = (0, -1.45, 0)
    feet_views = [((-0.9, -0.7, -1.9), feet, 36), ((2.0, -1.0, -0.5), feet, 36), ((0.6, -0.6, 2.1), feet, 36)]
    whole = (0, -0.75, 0)
    whole_views = [((-1.5, 0.0, -4.2), whole, 41), ((4.0, -0.2, -1.3), whole, 41), ((1.0, 0.1, 4.3), whole, 41)]
    if game_camera:
        feet_views = whole_views = views
    torso = (0, -0.55, 0)
    torso_views = [((-1.0, -0.1, -3.2), torso, 36), ((3.1, -0.2, -1.0), torso, 36), ((0.7, -0.1, 3.3), torso, 36)]
    if game_camera:
        torso_views = views
    choose = {"rumpf": torso_views, "auto": kart_views, "flugzeug": plane_views, "schuhe": feet_views, "ganz": whole_views, "kopf": views}
    rows = -(-len(figures) // per_row)
    width, height = w * len(views) * per_row, h * rows
    out = [(0, 0, 0)] * (width * height)
    for i, (tris, kind) in enumerate(figures):
        for k, (eye, target, fov) in enumerate(choose[kind]):
            img = render(tris, eye, target, fov, w, h)
            x0, y0 = (i % per_row * len(views) + k) * w, i // per_row * h
            for y in range(h):
                out[(y0 + y) * width + x0:(y0 + y) * width + x0 + w] = img[y * w:(y + 1) * w]
    save_png(path, width, height, out)


def main():
    args = sys.argv[1:]
    image = None
    if "--bild" in args:
        i = args.index("--bild")
        if i + 1 >= len(args):
            sys.exit("--bild braucht einen Dateinamen")
        image = args[i + 1]
        del args[i:i + 2]
    flags = {a for a in args if a.startswith("--")}
    wanted = [a for a in args if not a.startswith("--")]
    minigames = set()
    for info in ROOT.glob("minigames/*/info.tres"):
        # Erst ab [resource]: Davor stehen die Mutationen mit eigenen Kennungen
        text = info.read_text(encoding="utf-8").split("\n[resource]", 1)[-1]
        m = re.search(r'^id = "(.+)"', text, re.M)
        if m:
            minigames.add(m.group(1))
    good, failed, names = {}, 0, {}
    for path in sorted(FOLDER.glob("*.json")):
        data, errors = check(path, minigames)
        if data and data.get("name") in names:
            errors.append(f"gleicher Name wie {names[data['name']]}")
        if data:
            names[data.get("name")] = path.name
        for e in errors:
            print(f"FEHLER: {path.name}: {e}")
        failed += bool(errors)
        if not errors:
            good[path.stem] = data
    for w in wanted:
        if w not in good:
            sys.exit(f"'{w}' gibt es nicht oder hat Fehler")
    print(f"{len(good) + failed} Kosmetiks: {len(good)} in Ordnung, {failed} mit Fehlern")
    if image:
        ids = wanted or list(good)
        cars = [i for i in ids if good[i]["slot"] == "kart"]
        shoes = [i for i in ids if good[i]["slot"] == "feet"]
        planes = [i for i in ids if good[i]["slot"] == "plane"]
        clothes = [i for i in ids if good[i]["slot"] == "body"]

        def figure(i):
            if i in cars:
                return cosmetic_triangles(good[i]) + kart_body(good[i].get("wheels", {})), "auto"
            if i in planes:
                return cosmetic_triangles(good[i]) + plane_body(good[i].get("propeller", {}), "--kamera" not in flags), "flugzeug"
            if i in shoes:
                return body_triangles(good[i].get("lift", 0)) + on_feet(cosmetic_triangles(good[i])), "schuhe"
            if i in clothes:
                return body_triangles() + on_torso(cosmetic_triangles(good[i])) + on_arms(sleeve_triangles(good[i])), "rumpf"
            return cosmetic_triangles(good[i]) + body_triangles(), "kopf"
        figures = [figure(i) for i in ids]
        if "--zusammen" in flags:
            # Mit einem Auto dabei sitzen die Kopfsachen auf dem Fahrer (ohne Schuhe, die Beine stecken im Kart)
            worn = [t for i in ids if i not in cars + shoes + planes + clothes for t in cosmetic_triangles(good[i])]
            worn += [t for i in clothes for t in on_torso(cosmetic_triangles(good[i])) + on_arms(sleeve_triangles(good[i]))]
            if planes:
                figures = [(cosmetic_triangles(good[c]) + plane_body(good[c].get("propeller", {})) + on_pilot(worn), "flugzeug")
                           for c in planes]
            elif cars:
                figures = [(cosmetic_triangles(good[c]) + kart_body(good[c].get("wheels", {})) + on_driver(worn), "auto") for c in cars]
            else:
                lift = good[shoes[0]].get("lift", 0) if shoes else 0
                feet = on_feet(cosmetic_triangles(good[shoes[0]])) if shoes else []
                figures = [(body_triangles(lift) + worn + feet, "ganz" if shoes else "kopf")]
        sheet(image, figures, "--kamera" in flags, 1 if len(figures) == 1 else 4 if "--kamera" in flags else 2)
        print("Bild:", image, "| Reihenfolge:", ", ".join(ids))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
