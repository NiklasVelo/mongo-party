"""Winken (assets/emotes/winken.json), gerechnet von tools/turn_emotes.py."""
from turn_emotes import Curve, stehen


def ablauf():
    """Kurz ausholen, Arm mit Schwung hoch (kleiner Hüpfer), Gewicht aufs linke Bein, dreimal winken (weit, weit,
    klein), der Kopf läuft nach, ruhig senken."""
    duration = 2.4
    off, land = 0.46, 0.64 # der Hüpfer
    side = Curve((0, 0), (0.2, 0.02), (off, -0.01), (0.9, -0.085), (1.65, -0.08), (2.15, 0), (duration, 0))
    knees = Curve((0, 0), (0.24, -0.07), (off, 0.0), (land, 0.0), (0.74, -0.055), (0.92, -0.01), (1.12, -0.02), (1.32, -0.005), (1.65, -0.012), (2.1, -0.02), (duration, 0))
    hop = Curve((0, 0), (off, 0), ((off + land) / 2, 0.055), (land, 0), (duration, 0))
    lean = Curve((0, 0), (0.22, 7), (0.5, -4), (0.75, 3), (1.0, 0), (1.7, 0), (2.05, 4), (duration, 0))
    yaw = Curve((0, 0), (0.22, -9), (0.55, 8), (0.9, 5), (1.65, 5), (2.2, 0), (duration, 0))
    tilt = Curve((0, 0), (0.22, -3), (0.6, 5), (0.82, 8), (1.02, 4), (1.22, 8), (1.42, 5), (1.65, 6), (2.15, 0), (duration, 0))
    arm_f = Curve((0, 0), (0.22, -26), (0.6, 166), (1.62, 166), (2.18, 8), (duration, 0))
    arm_s = Curve((0, 5), (0.22, 12), (0.5, 20), (0.7, 56), (0.92, 6), (1.13, 56), (1.34, 10), (1.5, 36), (1.66, 18), (2.0, 14), (duration, 5))
    other_f = Curve((0, 0), (0.24, 14), (0.55, -14), (0.8, 6), (1.05, -3), (1.7, 0), (2.1, 5), (duration, 0))
    other_s = Curve((0, 5), (0.24, 6), (0.6, 24), (0.9, 13), (1.65, 14), (duration, 5))
    nod = Curve((0, 0), (0.22, 9), (0.55, -10), (0.8, -4), (1.6, -5), (2.05, 6), (duration, 0))
    # läuft der Hand um knapp eine Zehntelsekunde nach
    head = Curve((0, 0), (0.24, 4), (0.55, -2), (0.8, -15), (1.02, -2), (1.23, -15), (1.44, -4), (1.6, -10), (2.1, 0), (duration, 0))

    def pose(t):
        up = hop(t)
        out = stehen([side(t), knees(t) + up, 0.1 * lean(t) / 57], [lean(t), yaw(t), tilt(t)],
                     ((-0.16, up, 0), (0.16, up, 0)))
        out.update(head=[nod(t), 0, head(t)], arm_l=[other_f(t), other_s(t), 0.0], arm_r=[arm_f(t), arm_s(t), 0.0])
        return out

    return {"duration": duration, "thumb": 0.29}, pose, None
