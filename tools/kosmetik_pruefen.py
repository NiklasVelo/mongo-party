#!/usr/bin/env python3
"""Prüft die Kosmetik-Dateien in assets/kosmetik und malt auf Wunsch Vorschaubilder.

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
SLOTS = ("hair", "face", "beard")
COUNT_TYPES = ("rounds", "wins", "matches", "match_wins", "last_places", "win_streak",
               "different_wins", "team_wins", "points")
SHAPES = ("box", "ball", "cylinder", "ring", "tube", "drill")
PART_KEYS = {"shape", "color", "color2", "pos", "rot", "scale", "mirror", "outline", "size", "taper",
             "half", "radius", "top_radius", "height", "sides", "thickness", "points", "radii",
             "flat", "length", "tip_radius", "turns", "ridge"}
FILE_KEYS = {"name", "description", "slot", "unlock", "with_crown", "full_head", "parts", "groups"}
GROUP_KEYS = {"pivot", "swing", "spin", "mirror", "parts"}
MAX_TRIANGLES = 4000
OUTLINE = 0.012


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


def check_part(p, where, errors):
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
        if (key == "color" or key in p) and not re.fullmatch(r"#[0-9a-fA-F]{6}", str(p.get(key))):
            errors.append(f"{where}: {key} muss wie \"#39c5bb\" aussehen")
    for key in ("pos", "rot", "scale"):
        if key in p and not numbers(p[key], 3):
            errors.append(f"{where}: {key} braucht drei Zahlen")
    for key in ("mirror", "outline", "half"):
        if key in p and not isinstance(p[key], bool):
            errors.append(f"{where}: {key} muss true oder false sein")
    need = {"box": (), "ball": (), "cylinder": ("radius", "height"), "ring": ("radius", "thickness"), "tube": (),
            "drill": ("radius", "tip_radius", "length", "turns")}[shape]
    for key in ("radius", "height", "thickness", "tip_radius", "length", "turns", "top_radius", "sides",
                "ridge", "taper", "flat"):
        if (key in need or key in p) and not numbers([p.get(key)]):
            errors.append(f"{where}: {key} muss eine Zahl sein")
    if isinstance(p.get("sides"), (int, float)) and not (3 <= p["sides"] <= 24 and p["sides"] == int(p["sides"])):
        errors.append(f"{where}: sides muss eine ganze Zahl von 3 bis 24 sein")
    if shape in ("box", "ball") and not numbers(p.get("size"), 3):
        errors.append(f"{where}: size braucht drei Zahlen")
    if shape == "drill" and numbers([p.get("turns")]) and not 1 <= p["turns"] <= 8:
        errors.append(f"{where}: turns muss zwischen 1 und 8 liegen")
    if shape == "tube":
        pts = p.get("points")
        if not isinstance(pts, list) or not 2 <= len(pts) <= 12 or not all(numbers(q, 3) for q in pts):
            errors.append(f"{where}: points braucht 2 bis 12 Punkte mit je drei Zahlen")
        elif not numbers(p.get("radii"), len(pts)):
            errors.append(f"{where}: radii braucht genauso viele Zahlen wie points Punkte hat")
    return len(errors) == before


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
    if "with_crown" in data and not isinstance(data["with_crown"], bool):
        errors.append("with_crown muss true oder false sein")
    if "full_head" in data and not isinstance(data["full_head"], bool):
        errors.append("full_head muss true oder false sein")
    u = data.get("unlock")
    if not isinstance(u, dict):
        errors.append("unlock fehlt")
    else:
        kind, count = u.get("type"), u.get("count", 1)
        if kind not in ("start", "win_minigame") + COUNT_TYPES:
            errors.append(f"unlock: type '{kind}' gibt es nicht")
        if kind == "win_minigame" and u.get("minigame") not in minigames:
            errors.append(f"unlock: Minispiel '{u.get('minigame')}' gibt es nicht")
        if not isinstance(count, int) or isinstance(count, bool) or not 1 <= count <= 1000:
            errors.append("unlock: count muss eine ganze Zahl ab 1 sein")
        for key in set(u) - {"type", "count", "minigame"}:
            errors.append(f"unlock: unbekanntes Feld '{key}'")
    parts, groups = data.get("parts", []), data.get("groups", [])
    if not isinstance(parts, list) or not isinstance(groups, list) or not (parts or groups):
        return data, errors + ["es fehlen Teile (parts oder groups)"]
    for i, p in enumerate(parts):
        check_part(p, f"Teil {i + 1}", errors)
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
        for k, p in enumerate(g["parts"]):
            check_part(p, f"{where}, Teil {k + 1}", errors)
    if errors:
        return data, errors
    # Maße (Kopfmitte = 0,0,0; Kopf 0.52 x 0.50 x 0.48; vorn ist -Z)
    tris = cosmetic_triangles(data)
    if len(tris) > MAX_TRIANGLES:
        errors.append(f"{len(tris)} Dreiecke, höchstens {MAX_TRIANGLES}")
    pts = [q for t in tris for q in t[0]]
    for axis, lo, hi in ((0, -0.95, 0.95), (1, -1.3, 0.8), (2, -0.75, 0.75)):
        a, b = min(q[axis] for q in pts), max(q[axis] for q in pts)
        if a < lo or b > hi:
            errors.append(f"zu groß: {'xyz'[axis]} reicht von {a:.2f} bis {b:.2f}, erlaubt {lo} bis {hi}")
    if data["slot"] != "face" and any(abs(q[0]) < 0.2 and -0.03 < q[1] < 0.12 and q[2] < -0.2 for q in pts):
        errors.append("verdeckt die Augen (das darf nur slot 'face')")
    return data, errors


# --- Vorschau: kleiner Software-Renderer --------------------------------------------
BODY = [ # Maße aus core/character/character.tscn, relativ zur Kopfmitte (y 1.62)
    ("box", (0.62, 0.7, 0.4), (0, -0.62, 0), "#3372f2"), ("box", (0.52, 0.5, 0.48), (0, 0, 0), "#6695f5"),
    ("box", (0.18, 0.6, 0.18), (-0.41, -0.59, 0), "#3372f2"), ("box", (0.18, 0.6, 0.18), (0.41, -0.59, 0), "#3372f2"),
    ("box", (0.24, 0.65, 0.26), (-0.16, -1.295, 0), "#214a9d"), ("box", (0.24, 0.65, 0.26), (0.16, -1.295, 0), "#214a9d"),
    ("ball", (0.17,) * 3, (-0.12, 0.05, -0.22), "#ffffff"), ("ball", (0.17,) * 3, (0.12, 0.05, -0.22), "#ffffff"),
    ("ball", (0.09,) * 3, (-0.12, 0.05, -0.28), "#0d0d0d"), ("ball", (0.09,) * 3, (0.12, 0.05, -0.28), "#0d0d0d")]


def body_triangles():
    return [t for s, size, pos, c in BODY
            for t in part_triangles({"shape": s, "size": size, "pos": pos, "color": c, "outline": s == "box"})]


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
    """Eine Figur je Zelle mit drei Ansichten nebeneinander, per_row Figuren pro Zeile."""
    w, h = 250, 300
    views = [((-1.15, 0.35, -3.1), (0, -0.22, 0), 41), ((2.9, 0.45, -1.0), (0, -0.22, 0), 41),
             ((0.7, 0.5, 3.2), (0, -0.22, 0), 41)]
    if game_camera:
        # ThirdPersonCamera: 7 m Abstand, Blickpunkt 1,6 m hoch, Neigung -0,45, Sichtfeld 70 Grad
        views = [((0, math.sin(0.45) * 7, math.cos(0.45) * 7), (0, 0, 0), 25)]
    rows = -(-len(figures) // per_row)
    width, height = w * len(views) * per_row, h * rows
    out = [(0, 0, 0)] * (width * height)
    body = body_triangles()
    for i, tris in enumerate(figures):
        for k, (eye, target, fov) in enumerate(views):
            img = render(body + tris, eye, target, fov, w, h)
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
        figures = [cosmetic_triangles(good[i]) for i in ids]
        if "--zusammen" in flags:
            figures = [[t for f in figures for t in f]]
        sheet(image, figures, "--kamera" in flags, 1 if len(figures) == 1 else 4 if "--kamera" in flags else 2)
        print("Bild:", image, "| Reihenfolge:", ", ".join(ids))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
