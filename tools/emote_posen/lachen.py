"""Lachen (assets/emotes/lachen.json), gerechnet von tools/turn_emotes.py."""
from turn_emotes import Curve, stehen


def ablauf():
    """Losprusten (drei Zucker der Schultern), sich krümmen und zweimal auf den Schenkel schlagen, dann den Kopf in den
    Nacken und mit den Händen vor dem Bauch weiterlachen, ausklingen."""
    duration = 2.8
    slaps = 1.14, 1.42
    lean = Curve((0, 0), (0.14, -5), (0.3, 9), (0.4, 6), (0.52, 12), (0.62, 9), (0.74, 16), (0.84, 14), (slaps[0], 47), (1.27, 38), (slaps[1], 49), (1.52, 44),
                 (1.8, -14), (1.9, -10), (2.0, -16), (2.1, -11), (2.2, -14), (2.3, -9), (2.55, 3), (duration, 0))
    yaw = Curve((0, 0), (0.8, 0), (slaps[0], 20), (1.5, 21), (1.8, 0), (duration, 0))
    tilt = Curve((0, 0), (0.3, 3), (0.52, -3), (0.74, 3), (1.0, 0), (1.8, 0), (2.0, 3), (2.2, -2), (2.5, 0), (duration, 0))
    knees = Curve((0, 0), (0.14, 0.01), (0.3, -0.045), (0.4, 0.0), (0.52, -0.045), (0.62, 0.0), (0.74, -0.05), (0.84, -0.01), (slaps[0], -0.06), (1.27, 0.0), (slaps[1], -0.07),
                  (1.55, -0.02), (1.8, 0.0), (1.9, -0.05), (2.0, 0.0), (2.1, -0.045), (2.2, 0.0), (2.32, -0.03), (2.5, 0.0), (duration, 0))
    # Schultern zucken: Arme rutschen kurz in den Rumpf
    shrug = Curve((0, 0), (0.2, 0), (0.3, -0.07), (0.4, 0), (0.52, -0.07), (0.62, 0), (0.74, -0.08), (0.86, 0), (1.72, 0), (1.8, -0.05), (1.9, 0), (2.0, -0.05), (2.1, 0),
                  (2.2, -0.04), (2.32, 0), (duration, 0))
    # links hält den Bauch, rechts erst auch, dann schlägt sie
    hold_f = Curve((0, 0), (0.3, 50), (0.86, 52), (1.14, 60), (1.5, 58), (1.8, 46), (2.3, 46), (2.66, 6), (duration, 0))
    hold_s = Curve((0, 5), (0.18, 1), (0.34, -7), (0.86, -7), (1.14, -9), (1.5, -8), (1.7, -5), (2.3, -5), (2.46, 2), (2.66, 6), (duration, 5))
    slap_f = Curve((0, 0), (0.3, 50), (0.8, 52), (0.98, 112), (slaps[0], 36), (1.18, 36), (1.3, 104), (slaps[1], 36), (1.47, 37), (1.6, 42), (1.8, 46), (2.3, 46), (2.66, 6), (duration, 0))
    slap_s = Curve((0, 5), (0.18, 1), (0.34, -7), (0.8, -7), (0.98, 8), (slaps[0], -4), (1.18, -4), (1.3, 6), (slaps[1], -4), (1.6, -4), (1.8, -5), (2.3, -5), (2.46, 2), (2.66, 6), (duration, 5))
    nod = Curve((0, 0), (0.14, -10), (0.3, 20), (0.4, 8), (0.52, 22), (0.62, 10), (0.74, 25), (0.86, 14), (slaps[0], 16), (1.27, -4), (slaps[1], 18), (1.55, 5),
                (1.8, -42), (1.9, -25), (2.0, -43), (2.1, -26), (2.2, -40), (2.32, -23), (2.58, 5), (duration, 0))
    head = Curve((0, 0), (0.8, 0), (1.0, 6), (1.27, -6), (1.5, 4), (1.8, 0), (2.0, 10), (2.2, -9), (2.45, 0), (duration, 0))

    def pose(t):
        # Vorgebeugt weicht die Hüfte nach hinten aus, zurückgelehnt nach vorn
        out = stehen([0, knees(t), 0.2 * lean(t) / 57], [lean(t), yaw(t), tilt(t)])
        out.update(head=[nod(t), 0, head(t)], arm_l=[hold_f(t), hold_s(t), shrug(t)], arm_r=[slap_f(t), slap_s(t), shrug(t)])
        return out

    return {"duration": duration, "thumb": 0.71,
            "sounds": [[slaps[0], "landung", -17, 1.7], [slaps[1], "landung", -19, 1.85]]}, pose, None
