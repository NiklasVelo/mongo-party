"""Weinen (assets/emotes/weinen.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import ARM, ARM_X, HEAD, SHOULDER, Curve, apply, lerp, plus, reach_to, smooth, stehen, turn

UPRIGHT = turn(0, 0, 0)
EYE = (0.12, 0.05, -0.31) # Vorderseite des Auges, von der Kopfmitte aus


def hand(s, target):
    """Arm so, dass die Hand an target ist (Koordinaten der Figur: Kopf und Arme hängen am selben Rumpf)"""
    return reach_to(UPRIGHT, [0, 0, 0], [s * ARM_X, SHOULDER, 0], target, ARM, (0, 0), s)


def ablauf():
    """Kopf sinkt, beide Hände reiben vor den Augen, dabei schluchzen Schultern und Knie dreimal (groß, klein, groß). Luft
    holen, Kopf in den Nacken und mit geballten Fäusten lauthals heulen (zwei Tränenbögen, TEARS_WAIL in
    core/emotes/emote_effect.gd). In sich zusammensinken, mit dem Handrücken die Nase wischen, noch ein Schluchzer."""
    duration = 4.4
    sobs = 0.55, 0.92, 1.3 # jeder Schluchzer: Schultern hoch, dann sackt alles
    lean = Curve((0, 0), (0.12, -3), (0.4, 9), (0.55, 6), (0.68, 14), (0.92, 9), (1.03, 14), (1.3, 7), (1.45, 17), (1.6, 14), (1.95, -13), (2.15, -9), (2.35, -14), (2.55, -9),
                 (2.75, -13), (2.95, -8), (3.25, 13), (3.5, 10), (3.72, 7), (3.84, 13), (4.05, 6), (duration, 0))
    tilt = Curve((0, 0), (0.4, 3), (0.8, -3), (1.2, 3), (1.6, 0), (1.95, 0), (2.2, 4), (2.55, -4), (2.9, 3), (3.25, 0), (duration, 0))
    knees = Curve((0, 0), (0.4, -0.05), (0.55, -0.02), (0.68, -0.09), (0.92, -0.04), (1.03, -0.08), (1.3, -0.02), (1.45, -0.12), (1.6, -0.11), (1.95, 0.0), (2.08, -0.04), (2.22, -0.005),
                  (2.35, -0.045), (2.5, -0.005), (2.63, -0.045), (2.78, -0.005), (3.0, -0.03), (3.25, -0.09), (3.72, -0.05), (3.84, -0.09), (4.1, -0.02), (duration, 0))
    # Schultern zucken: Arme rutschen in den Rumpf (hoch), beim Ausatmen wieder heraus
    shrug = Curve((0, 0), (0.4, 0), (sobs[0], -0.06), (0.68, 0.01), (0.8, 0), (sobs[1], -0.045), (1.03, 0.005), (1.15, 0), (sobs[2], -0.075), (1.45, 0.01), (1.7, 0), (1.95, -0.07), (2.08, -0.01),
                  (2.22, -0.06), (2.35, -0.01), (2.5, -0.055), (2.63, -0.01), (2.78, -0.05), (3.0, 0), (3.6, 0), (3.72, -0.06), (3.84, 0), (duration, 0))
    nod = Curve((0, 0), (0.12, -8), (0.42, 24), (0.55, 15), (0.68, 24), (0.92, 18), (1.03, 23), (1.3, 14), (1.45, 26), (1.6, 23), (1.95, -40), (2.08, -33), (2.22, -42), (2.35, -34), (2.5, -42),
                (2.63, -34), (2.78, -40), (2.95, -30), (3.25, 20), (3.5, 12), (3.72, 6), (3.84, 20), (4.1, 6), (duration, 0))
    look = Curve((0, 0), (0.42, 17), (0.58, 19), (0.8, -19), (0.96, -19), (1.18, 14), (1.34, 13), (1.6, -3), (1.7, 0), (1.98, 7), (2.2, -10), (2.45, 10), (2.7, -9), (2.95, 0), (3.2, -30), (3.56, -34), (3.84, 9), (3.98, 5), (4.2, 0), (duration, 0))
    head = Curve((0, 0), (0.45, 7), (0.72, -7), (1.0, 7), (1.3, -6), (1.6, 0), (3.2, 0), (3.4, -6), (3.65, 5), (4.0, 0), (duration, 0))
    # Fäuste beim Heulen: steif schräg nach unten, sie pumpen mit
    fist_f = Curve((0, 0), (1.6, 60), (1.95, 8), (2.08, 24), (2.22, 6), (2.35, 24), (2.5, 6), (2.63, 22), (2.78, 8), (3.0, 12), (3.5, 14), (3.72, 10), (4.0, 6), (duration, 0))
    fist_s = Curve((0, 5), (1.6, 20), (1.95, 42), (2.08, 34), (2.22, 44), (2.35, 34), (2.5, 44), (2.63, 34), (2.78, 40), (3.05, 20), (3.5, 10), (3.72, 16), (3.84, 8), (duration, 5))
    # Nase wischen: Der Kopf dreht sich zur rechten Hand, die streicht unter der Nase nach innen und wieder heraus
    # (weiter nach innen käme der Arm durch das Gesicht)
    wipe = Curve((0, 0.3), (3.18, 0.3), (3.4, 0.16), (3.48, 0.17), (3.7, 0.34), (duration, 0.34))

    def rub(s, t):
        """Hand vor dem Auge, kreist dort (links und rechts gegengleich). Näher zur Mitte käme der Arm durch den Kopf,
        deshalb dreht der Kopf abwechselnd ein Auge in die Hand."""
        eye = plus([0, HEAD, 0], apply(turn(nod(t), 0, 0), [s * EYE[0], EYE[1], EYE[2]]))
        a = 2 * math.pi * (t - 0.4) / 0.37
        return hand(s, plus(eye, [s * (0.16 + 0.015 * math.cos(a)), 0.055 + 0.05 * math.sin(a) * s, -0.21]))

    def pose(t):
        out = stehen([0, knees(t), 0.16 * lean(t) / 57], [lean(t), 0, tilt(t)])
        eyes = smooth(0.08, 0.42, t) * (1 - smooth(1.52, 1.86, t))
        nose = smooth(2.92, 3.2, t) * (1 - smooth(3.62, 3.98, t))
        for name, s in (("arm_l", -1), ("arm_r", 1)):
            arm = lerp([fist_f(t), fist_s(t), 0.0], rub(s, t), eyes)
            if s > 0:
                arm = lerp(arm, hand(s, [wipe(t), 1.6, -0.58 + 0.25 * max(0.0, wipe(t) - 0.12)]), nose)
            arm[2] += shrug(t) * (1 - 0.95 * eyes)
            out[name] = arm
        out["head"] = [nod(t), look(t), head(t)]
        return out

    drops = [[0.7, -23, 1.0], [1.06, -25, 1.2], [1.47, -22, 0.9], [2.0, -21, 1.15], [2.27, -23, 0.95], [2.5, -21, 1.25], [2.77, -23, 1.05], [3.05, -24, 0.85], [3.9, -26, 1.1]]
    return {"duration": duration, "thumb": 0.5,
            "sounds": [[at, "tropfen", volume, pitch] for at, volume, pitch in drops]}, pose, None
