"""Oink (assets/emotes/oink.json), gerechnet von tools/turn_emotes.py."""
from turn_emotes import Curve, stehen


def ablauf():
    """Rüssel vor, erst links, dann rechts schnüffeln (kurze Zucker mit dem Kopf), dann dreimal grunzen: zum Ton federn die
    Knie, der Kopf wippt hoch, die Hände wackeln wie Pfoten vor der Brust, der Po schwenkt mit. Ruhig aufrichten."""
    duration = 2.7
    one, two, three = oinks = 1.12, 1.5, 1.96
    lean = Curve((0, 0), (0.14, -4), (0.42, 28), (0.98, 31), (one + 0.1, 17), (two - 0.08, 28), (two + 0.1, 16),
                 (three - 0.12, 34), (three + 0.12, 8), (2.3, 9), (2.55, 1), (duration, 0))
    yaw = Curve((0, 0), (0.42, 9), (0.62, 9), (0.8, -9), (0.98, -8), (one + 0.1, 5), (two + 0.1, -5), (three, 0), (duration, 0))
    # Po-Wackeln
    tilt = Curve((0, 0), (0.42, 2), (0.8, -2), (one + 0.1, 6), (two + 0.1, -6), (three + 0.1, 5), (2.24, -3), (2.45, 0), (duration, 0))
    knees = Curve((0, 0), (0.14, 0.0), (0.42, -0.07), (0.98, -0.1), (one + 0.1, -0.005), (two - 0.08, -0.1), (two + 0.1, -0.005),
                  (three - 0.12, -0.13), (three + 0.12, 0.0), (2.3, -0.03), (2.55, 0), (duration, 0))
    paw_f = Curve((0, 0), (0.12, -8), (0.46, 68), (0.98, 66), (one + 0.1, 84), (two - 0.08, 64), (two + 0.1, 84),
                  (three - 0.12, 60), (three + 0.12, 92), (2.25, 62), (2.58, 6), (duration, 0))
    paw_s = Curve((0, 5), (0.2, 6), (0.46, -4), (2.2, -4), (2.45, 5), (duration, 5))
    # Schnüffeln: kleine schnelle Zucker nach oben, dann je Grunzer ein Schwung mit dem Rüssel
    nod = Curve((0, 0), (0.14, 6), (0.36, -8), (0.44, 3), (0.52, -9), (0.6, 3), (0.72, -8), (0.8, 3), (0.88, -9), (one - 0.12, 8),
                (one + 0.1, -24), (two - 0.1, 8), (two + 0.1, -25), (three - 0.14, 14), (three + 0.12, -34), (2.3, -10), (2.52, 4), (duration, 0))
    turn = Curve((0, 0), (0.4, 20), (0.6, 20), (0.78, -20), (0.94, -18), (one + 0.1, 0), (duration, 0))
    head = Curve((0, 0), (0.42, 5), (0.8, -5), (one + 0.1, -8), (two + 0.1, 8), (three + 0.12, 0), (duration, 0))

    def pose(t):
        out = stehen([0.25 * tilt(t) / 57, knees(t), 0.2 * lean(t) / 57], [lean(t), yaw(t), tilt(t)])
        out.update(head=[nod(t), turn(t), head(t)], arm_l=[paw_f(t), paw_s(t), 0.0], arm_r=[paw_f(t), paw_s(t), 0.0])
        return out

    return {"duration": duration, "thumb": 0.77,
            "sounds": [[oinks[0], "oink", -9, 1.0], [oinks[1], "oink", -10, 1.08], [oinks[2], "oink", -7, 0.92]]}, pose, None
