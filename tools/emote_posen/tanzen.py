"""Tanzen (assets/emotes/tanzen.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import HIP, LEG, LEG_HALF, LEG_X, Curve, apply, lerp, minus, plus, reach_to, smooth, stehen, turn

GRAVITY = 9.8
OFF, LAND = 2.4, 3.0 # Füße verlassen den Boden / setzen auf
CENTRE = 1.0 # Körpermitte (m über den Füßen)
# Schritte: (Fuß hebt ab, setzt auf, von x nach x, so hoch). Aufgesetzt wird auf den Schlägen des Beats (alle 0,5 s,
# tools/sounds_erzeugen.py, tanzbeat); dazwischen steht der Fuß fest.
STEPS = {
    "leg_r": [(0.22, 0.5, LEG_X, 0.44, 0.08), (1.7, 2.0, 0.44, 0.02, 0.09)],
    "leg_l": [(0.7, 1.0, -LEG_X, 0.12, 0.09), (1.2, 1.5, 0.12, -0.42, 0.08)],
}
MIDDLE = -0.2 # hier stehen die Füße nach den Schritten, der Sprung bringt die Figur zurück auf ihren Platz


def foot(leg, t):
    s = -1 if leg == "leg_l" else 1
    if t >= LAND:
        return [s * LEG_X, 0, 0]
    x, y = s * LEG_X, 0.0
    for up, down, a, b, height in STEPS[leg]:
        if t >= up:
            f = smooth(up, down, t)
            x = a + (b - a) * f
            y = height * math.sin(math.pi * min(1.0, (t - up) / (down - up)))
    return [x, y, 0]


def ablauf():
    """Zwei Takte Seitschritt (rechts, schließen, links, schließen), die Hüfte schiebt gegen die Schultern, die Arme
    schwingen im Takt hoch und
    schieben beim Schließen beide nach vorn. In die Knie, eine ganze Drehung im Sprung, federnd landen, Schlusspose: ein Arm hoch, Hüfte
    heraus. Ruhig zurück."""
    duration = 4.0
    hip = Curve((0, 0), (0.22, -0.07), (0.5, 0.2), (0.62, 0.23), (1.0, 0.26), (1.12, 0.29), (1.5, -0.12), (1.62, -0.17), (2.0, MIDDLE), (2.3, MIDDLE), (OFF, MIDDLE),
                (LAND, 0), (3.28, 0.1), (3.6, 0.09), (duration, 0))
    # auf jedem Schlag kurz nachgeben
    knees = Curve((0, 0), (0.2, -0.05), (0.36, -0.03), (0.55, -0.1), (0.78, -0.04), (1.05, -0.08), (1.25, -0.03), (1.55, -0.11), (1.78, -0.04), (2.0, -0.07), (2.27, -0.26),
                  (2.32, -0.25), (OFF, 0.0), (2.45, 0.1), (LAND - 0.05, 0.1), (LAND, -0.01), (3.11, -0.23), (3.3, -0.03), (3.42, -0.045), (3.6, -0.03), (duration, 0))
    # Schultern gegen die Hüfte
    tilt = Curve((0, 0), (0.22, -5), (0.55, 13), (0.8, 2), (1.05, -9), (1.25, 0), (1.55, -13), (1.8, -2), (2.03, 9), (2.27, 0), (LAND, 0), (3.28, 10), (3.6, 9), (duration, 0))
    lean = Curve((0, 0), (0.22, 5), (0.5, -3), (0.8, 5), (1.05, 9), (1.5, -3), (1.8, 5), (2.03, 9), (2.27, 23), (2.32, 22), (OFF, 4), (2.7, -4), (LAND, 4), (3.11, 16), (3.3, -7), (3.6, -5), (duration, 0))
    # Drehung im Sprung: ausholen nach rechts, einmal links herum, etwas darüber hinaus und zurück
    yaw = Curve((0, 0), (0.22, 8), (0.55, -18), (1.05, 12), (1.55, 18), (2.0, -10), (2.29, -32), (OFF, -4), (2.7, 180), (LAND, 354), (3.12, 372), (3.32, 352), (3.6, 353), (duration, 360))
    arm_r_f = Curve((0, 0), (0.22, -25), (0.55, 142), (0.68, 138), (1.05, 86), (1.3, 14), (1.55, -32), (1.7, -28), (2.03, 86), (2.29, -40), (2.6, 95), (2.85, 95), (3.1, 60), (3.3, 172), (3.58, 172), (3.97, 1), (duration, 0))
    arm_r_s = Curve((0, 5), (0.22, 14), (0.55, 36), (0.68, 34), (1.05, -11), (1.3, 14), (1.55, 40), (1.7, 36), (2.03, -11), (2.29, 18), (2.6, 38), (2.85, 45), (3.1, 48), (3.3, 25), (3.58, 24), (duration, 5))
    arm_l_f = Curve((0, 0), (0.22, 18), (0.55, -32), (0.7, -28), (1.05, 86), (1.25, 60), (1.55, 142), (1.68, 138), (2.03, 86), (2.29, 62), (2.6, 95), (2.85, 95), (3.1, 45), (3.3, -28), (3.6, -26), (3.95, 0), (duration, 0))
    arm_l_s = Curve((0, 5), (0.22, 10), (0.55, 40), (0.7, 36), (1.05, -11), (1.25, 8), (1.55, 36), (1.68, 34), (2.03, -11), (2.29, 5), (2.6, 38), (2.85, 45), (3.1, 48), (3.3, 46), (3.6, 44), (3.95, 7), (duration, 5))
    # Der Kopf nickt auf jeden Schlag und läuft dem Rumpf etwas nach
    nod = Curve((0, 0), (0.25, -6), (0.55, 13), (0.8, -7), (1.05, 14), (1.3, -7), (1.55, 13), (1.8, -7), (2.05, 14), (2.29, 6), (2.6, -12), (LAND, 2), (3.12, 14), (3.32, -16), (3.6, -13), (duration, 0))
    look = Curve((0, 0), (0.3, 0), (0.6, -16), (1.1, 0), (1.6, 16), (2.05, 0), (2.29, 20), (OFF, 26), (2.7, 12), (LAND, 0), (3.32, -8), (3.6, -7), (duration, 0))
    head = Curve((0, 0), (0.25, 5), (0.6, -14), (1.1, 11), (1.6, 14), (2.08, -11), (2.35, 0), (LAND, 0), (3.34, -14), (3.6, -11), (duration, 0))

    def standing(t):
        return stehen([hip(t), knees(t), 0.14 * max(0.0, lean(t)) / 57], [lean(t), yaw(t), tilt(t)], (foot("leg_l", t), foot("leg_r", t)))

    def middle(t):
        p = standing(t)
        return plus(p["origin"], apply(p["rot"], [0, CENTRE, 0]))

    a, b = middle(OFF), middle(LAND)

    def pose(t):
        if OFF < t < LAND: # Wurfbahn der Körpermitte
            m = lerp(a, b, (t - OFF) / (LAND - OFF))
            m[1] += 0.5 * GRAVITY * (t - OFF) * (LAND - t)
            rot = turn(lean(t), yaw(t), tilt(t))
            origin = minus(m, apply(rot, [0, CENTRE, 0]))
            out = {"origin": origin, "rot": rot, "body": [lean(t), yaw(t), tilt(t)]}
            w = smooth(OFF, OFF + 0.1, t) * (1 - smooth(LAND - 0.1, LAND, t))
            for name, s, air in (("leg_l", -1, [14, 3, -0.03]), ("leg_r", 1, [-34, 6, -0.05])):
                target = foot(name, OFF if t < (OFF + LAND) / 2 else LAND)
                planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], target, LEG, LEG_HALF, s)
                planted[2] = min(planted[2], 0.02)
                out[name] = lerp(planted, air, w)
        else:
            out = standing(t)
        out.update(head=[nod(t), look(t), head(t)], arm_l=[arm_l_f(t), arm_l_s(t), 0.0], arm_r=[arm_r_f(t), arm_r_s(t), 0.0])
        return out

    return {"duration": duration, "thumb": 0.39, "thuds": [[OFF, 0.4, 0, -MIDDLE], [LAND, 0.8, 0, 0]],
            "sounds": [[0.0, "tanzbeat", -15, 1.0]]}, pose, None
