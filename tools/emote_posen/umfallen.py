"""Umfallen (assets/emotes/umfallen.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import HEAD, HEAD_HALF, HIP, LEG, LEG_HALF, LEG_X, Curve, apply, lerp, minus, mul, plus, reach_to, smooth, stehen, turn

FALL, HIT, REST = 1.08, 1.55, 1.85 # kippt um / schlägt auf / liegt nach dem Nachfedern
SIT, UP = 2.8, 3.55 # setzt sich auf / kommt auf die Füße
STEP_TO = 0.3 # so weit stolpert sie nach vorn (m)
FEET = 0.93 # hier liegen die Füße (m vor dem Platz), die Körpermitte also über dem Platz
LEGS_OUT = 9 # so breit liegen die Beine (Grad)
FLAT = -88.1 # auf Po und Hinterkopf
TORSO, TORSO_HALF = 1.0, (0.31, 0.35, 0.2)


def ablauf():
    """Schwanken mit rudernden Armen, zwei Stolperschritte vor, kurz in der Schwebe, dann steif wie ein Brett nach
    hinten, die Füße rutschen dabei nach vorn weg. Aufschlag, einmal nachfedern, Arme und Beine fliegen auseinander. Ein Bein
    zuckt zweimal. Aufsetzen, Kopf schütteln, mit Schwung auf die Füße."""
    duration = 4.4
    lean = Curve((0, 0), (0.18, 11), (0.42, -7), (0.66, 9), (0.92, -9), (FALL, -12), (1.24, -23), (1.4, -50), (HIT, FLAT), (1.7, -84), (REST, FLAT), (SIT, FLAT), (3.14, 12), (3.3, 5), (3.44, -14),
                 (3.66, 36), (3.78, 34), (4.02, -5), (4.2, 1), (duration, 0))
    tilt = Curve((0, 0), (0.2, -5), (0.45, 9), (0.7, -9), (0.95, 5), (FALL, 1), (1.24, 0), (3.66, 0), (3.9, 3), (4.1, -2), (duration, 0))
    knees = Curve((0, 0), (0.2, -0.06), (0.42, -0.02), (0.68, -0.06), (0.92, 0.0), (duration, 0))
    # Aufschlag: das Brett springt noch einmal hoch
    hop = Curve((0, 0), (HIT, 0), (1.59, 0.05), (1.7, 0.1), (1.81, 0.05), (REST, 0), (duration, 0))
    slide = Curve((0, STEP_TO), (FALL, STEP_TO), (1.24, STEP_TO + 0.07), (1.4, 0.66), (HIT, FEET), (duration, FEET))
    # Beine gegenüber dem Rumpf (vor): beim Aufschlag fliegen sie hoch, dann zuckt das rechte
    leg_l = Curve((0, 0), (HIT - 0.02, 0), (1.7, 30), (REST + 0.02, -4), (duration, -4))
    leg_r = Curve((0, 0), (HIT - 0.02, 0), (1.68, 38), (REST + 0.02, -4), (2.12, -4), (2.2, 34), (2.26, 24), (2.32, 32), (2.42, -4), (2.5, -4), (2.56, 13), (2.64, -4), (duration, -4))
    legs_out = Curve((0, 0), (HIT, 0), (1.72, LEGS_OUT), (duration, LEGS_OUT))
    # Arme: rudern gegengleich, liegen beim Kippen stramm an, fliegen beim Aufschlag zur Seite
    arm_f_l = Curve((0, 0), (0.2, 35), (0.45, -10), (0.7, 30), (0.92, 14), (1.1, 0), (HIT, 0), (1.7, 26), (REST, -34), (SIT, -34), (3.12, 62), (3.3, 26), (3.46, -34), (3.68, 86), (3.86, 58), (4.15, 6), (duration, 0))
    arm_f_r = Curve((0, 0), (0.2, -10), (0.45, 35), (0.7, -10), (0.92, 14), (1.1, 0), (HIT, 0), (1.7, 26), (REST, -34), (SIT, -34), (3.12, 62), (3.3, 26), (3.46, -34), (3.68, 86), (3.86, 58), (4.15, 6), (duration, 0))
    arm_s_l = Curve((0, 5), (0.2, 100), (0.45, 48), (0.7, 118), (0.92, 82), (1.12, 2), (HIT, 2), (1.7, 58), (REST, 76), (SIT, 74), (3.12, 8), (3.46, 20), (3.68, 14), (3.88, 34), (4.15, 14), (duration, 5))
    arm_s_r = Curve((0, 5), (0.2, 48), (0.45, 118), (0.7, 52), (0.92, 88), (1.12, 2), (HIT, 2), (1.7, 58), (REST, 76), (SIT, 74), (3.12, 8), (3.46, 20), (3.68, 14), (3.88, 34), (4.15, 14), (duration, 5))
    nod = Curve((0, 0), (0.2, 10), (0.45, -8), (0.7, 12), (0.95, -6), (1.12, -4), (1.32, -22), (HIT, 0), (1.67, 28), (REST, 0), (2.86, 0), (3.06, 20), (3.2, 12), (3.6, 10), (3.78, -8), (4.05, 6), (duration, 0))
    look = Curve((0, 0), (3.08, 0), (3.17, 20), (3.27, -20), (3.37, 16), (3.47, -8), (3.56, 0), (duration, 0))
    # Liegend kippt der Kopf zur Seite, er bleibt dabei am Boden
    head = Curve((0, 0), (0.24, 8), (0.5, -12), (0.75, 12), (0.95, -5), (1.12, 0), (HIT, 0), (1.72, -3), (2.0, 5), (2.7, 5), (2.95, 3), (3.2, 0), (duration, 0))
    # Aufstehen: Hüfte (vor, hoch) und Füße (vor)
    hip_f = Curve((0, FEET - HIP), (3.36, FEET - HIP), (3.6, 0.06), (3.7, 0.0), (3.8, -0.03), (4.05, 0), (duration, 0))
    hip_y = Curve((0, 0.155), (3.36, 0.155), (3.5, 0.27), (3.66, 0.42), (3.78, 0.44), (4.02, 0.655), (4.14, 0.625), (4.28, HIP), (duration, HIP))
    pull = {"leg_l": Curve((0, FEET), (3.4, FEET), (3.68, 0), (duration, 0)), "leg_r": Curve((0, FEET), (3.42, FEET), (3.75, 0), (duration, 0))}

    def stumble(name, t):
        """Zwei Stolperschritte: rechts, dann links nach"""
        start, end = (0.16, 0.4) if name == "leg_r" else (0.46, 0.7)
        s = 1 if name == "leg_r" else -1
        f = min(1.0, max(0.0, (t - start) / (end - start)))
        return [s * LEG_X, 0.09 * math.sin(math.pi * f), -STEP_TO * smooth(start, end, t)]

    def above(rot, origin, t):
        """Rumpf und Kopf nicht in den Boden: Ursprung so weit wie nötig anheben"""
        low = 0.0
        for middle, half, m in ((TORSO, TORSO_HALF, rot), (HEAD, HEAD_HALF, mul(rot, turn(nod(t), look(t), head(t))))):
            low = min(low, plus(origin, apply(rot, [0, middle, 0]))[1] - sum(abs(m[1][i]) * half[i] for i in range(3)))
        return plus(origin, [0, -low, 0])

    def standing(t):
        ahead = STEP_TO * smooth(0.12, 0.68, t)
        return stehen([0, knees(t), -ahead + 0.12 * lean(t) / 57], [lean(t), 0, tilt(t)], (stumble("leg_l", t), stumble("leg_r", t)))

    def plank(t):
        """Steif um die Fersen gekippt, sie rutschen dabei nach vorn"""
        rot = turn(lean(t), 0, tilt(t))
        heel = LEG_HALF[1] * max(0.0, math.sin(math.radians(-lean(t))))
        origin = above(rot, [0, heel, -slide(t)], t)
        origin[1] += hop(t)
        return {"origin": origin, "rot": rot, "leg_l": [leg_l(t), legs_out(t), 0.0], "leg_r": [leg_r(t), legs_out(t), 0.0]}

    def rising(t):
        """Der Rumpf richtet sich um die Hüfte auf, dann kommen die Füße heran und die Hüfte hoch"""
        rot = turn(lean(t), 0, tilt(t))
        origin = minus([0, hip_y(t), -hip_f(t)], apply(rot, [0, HIP, 0]))
        origin = above(rot, lerp(plank(t)["origin"], origin, smooth(SIT, SIT + 0.25, t)), t)
        out = {"origin": origin, "rot": rot}
        for name, s in (("leg_l", -1), ("leg_r", 1)):
            ahead = pull[name](t)
            wide = LEG_X + LEG * math.sin(math.radians(LEGS_OUT)) * smooth(0.1, FEET, ahead)
            lift = 0.05 * math.sin(math.pi * min(1.0, max(0.0, 1 - ahead / FEET)))
            out[name] = reach_to(rot, origin, [s * LEG_X, HIP, 0], [s * wide, lift, -ahead], LEG, LEG_HALF, s)
        return out

    def blend(a, b, f):
        rot = a["rot"]
        return {"rot": rot, **{key: lerp(a[key], b[key], f) for key in ("origin", "leg_l", "leg_r")}}

    def pose(t):
        if t < FALL:
            out = standing(t)
        elif t < SIT:
            out = blend(standing(t), plank(t), smooth(FALL, FALL + 0.12, t)) if t < FALL + 0.12 else plank(t)
        else:
            out = rising(t)
        out.update(body=[lean(t), 0, tilt(t)], head=[nod(t), look(t), head(t)], arm_l=[arm_f_l(t), arm_s_l(t), 0.0], arm_r=[arm_f_r(t), arm_s_r(t), 0.0])
        return out

    thuds = [[0.4, 0.2, STEP_TO, -0.16], [0.7, 0.2, STEP_TO, 0.16], [HIT, 1.0, -0.2, 0], [HIT + 0.02, 0.4, -0.45, 0.4], [HIT + 0.03, 0.4, -0.45, -0.4], [REST, 0.45, -0.1, 0], [2.42, 0.2, FEET, -0.25], [3.74, 0.3, 0, 0]]
    return {"duration": duration, "thumb": 0.385, "thuds": thuds}, pose, None
