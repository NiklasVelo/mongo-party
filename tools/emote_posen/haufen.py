"""Haufen (assets/emotes/haufen.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import LEG_X, Curve, smooth, stehen

PLOP = 3.0 # hier liegt der Haufen (gleich HEAP_AT in core/emotes/emote_effect.gd)
WIDE = 0.22 # so breit stehen die Füße in der Hocke (m neben der Mitte)
AHEAD = 0.1 # und so weit vor dem Platz: Beim Aufrichten tritt sie zurück, der Haufen liegt dann sichtbar vor ihr
SHAKES = 8.5 # Zittern je Sekunde


def ablauf():
    """Zwei kleine Schritte vor in den breiten Stand, in die Hocke, einmal kurz drücken, Luft holen, dann drücken und immer stärker
    zittern bis zum Plopp. Ein Ruck nach oben, Schultern fallen, Kopf in den Nacken, erleichtert aufrichten, durchstrecken,
    zwei Schritte zurück auf den Platz."""
    duration = 5.0
    down = Curve((0, 0), (0.18, 0.01), (0.75, -0.27), (0.95, -0.255), (1.3, -0.275), (1.8, -0.275), (2.0, -0.255), (2.9, -0.29), (PLOP, -0.288), (3.13, -0.21), (3.32, -0.255),
                 (3.65, -0.245), (4.2, 0.012), (4.4, -0.012), (4.7, 0), (duration, 0))
    back = Curve((0, 0), (0.16, -0.01), (0.6, -0.13), (3.6, -0.135), (4.1, -0.11), (4.22, -0.09), (4.62, 0.01), (duration, 0))
    lean = Curve((0, 0), (0.18, -2), (0.75, 11), (1.3, 14), (1.8, 14), (2.0, 9), (2.5, 14), (2.95, 17), (3.15, 5), (3.35, 9), (3.65, 8), (4.15, -7), (4.45, -5), (4.8, 0), (duration, 0))
    # (weiter vorgebeugt ragten die in den Rumpf geschobenen Beine hinten heraus, der Rest kommt vom Kopf)
    # Wie stark sie zittert: erst ein Probelauf, dann bis zum Plopp immer mehr, dann schlagartig Ruhe
    strain = Curve((0, 0), (1.15, 0), (1.4, 0.45), (1.75, 0.45), (1.95, 0.0), (2.1, 0.1), (2.5, 0.75), (2.85, 1.0), (PLOP - 0.05, 1.0), (PLOP + 0.04, 0), (duration, 0))
    # Fäuste: vor den Knien, beim Drücken fest an den Körper, danach baumeln sie, zum Schluss kurz recken
    arm_f = Curve((0, 0), (0.2, -6), (0.75, 62), (1.3, 76), (1.8, 76), (2.0, 64), (2.5, 80), (2.95, 86), (3.2, 34), (3.6, 30), (4.15, -24), (4.4, -20), (4.8, 3), (duration, 0))
    arm_s = Curve((0, 5), (0.2, 10), (0.75, 18), (1.3, 8), (1.8, 8), (2.0, 17), (2.5, 6), (2.95, 4), (3.2, 30), (3.6, 20), (4.15, 30), (4.4, 27), (4.8, 7), (duration, 5))
    nod = Curve((0, 0), (0.75, 8), (1.3, 22), (1.8, 22), (2.0, 2), (2.5, 24), (2.95, 31), (3.17, -26), (3.5, -20), (3.7, -16), (4.15, -14), (4.45, -8), (4.7, 3), (duration, 0))
    sway = Curve((0, 0), (3.1, 0), (3.4, 9), (3.75, -8), (4.1, 4), (4.5, 0), (duration, 0)) # wohlig den Kopf wiegen

    def step(t, out, home):
        """Fuß in die Hocke und zurück, je (hebt ab, setzt auf): (wie weit draußen 0 bis 1, wie hoch)"""
        lift = 0.0
        for a, b in (out, home):
            if a < t < b:
                lift = 0.06 * math.sin(math.pi * (t - a) / (b - a)) ** 2
        return smooth(*out, t) - smooth(*home, t), lift

    def pose(t):
        a = strain(t)
        shake = a * math.sin(2 * math.pi * SHAKES * t)
        late = a * math.sin(2 * math.pi * SHAKES * t - 1.3) # Arme und Kopf laufen dem Rumpf nach
        right, up_r = step(t, (0.16, 0.36), (4.22, 4.42))
        left, up_l = step(t, (0.36, 0.56), (4.42, 4.62))
        wide = WIDE - LEG_X
        feet = (-LEG_X - wide * left, up_l, -AHEAD * left), (LEG_X + wide * right, up_r, -AHEAD * right)
        shift = 0.05 * (up_r - up_l) / 0.06 # Gewicht auf den stehenden Fuß
        out = stehen([-shift, down(t) + 0.008 * shake, back(t)], [lean(t), 0, 2.4 * shake], feet)
        out.update(head=[nod(t) + 2.0 * late, 0, sway(t) - 4.0 * late],
                   arm_l=[arm_f(t) + 5.0 * late, arm_s(t) + 2.0 * late, 0], arm_r=[arm_f(t) - 5.0 * late, arm_s(t) + 2.0 * late, 0])
        return out

    return {"duration": duration, "thumb": 0.56}, pose, None
