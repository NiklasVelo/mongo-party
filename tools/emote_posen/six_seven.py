"""Six Seven (assets/emotes/six_seven.json), gerechnet von tools/turn_emotes.py."""
from turn_emotes import Curve, stehen


def ablauf():
    """Kurz einsinken, dann wiegen die Hände gegeneinander: 6 hoch, 7 hoch (weit), zweimal schnell und klein, noch
    einmal weit und mit Nachdruck, zum Schluss beide gleich hoch. Schultern, Hüfte und Knie gehen mit. Je höher eine
    Hand, desto größer ihre Zahl (core/emotes/hand_text.gd)."""
    duration = 3.0
    # swing: 1 = rechte Hand (6) oben, -1 = linke (7)
    swing = Curve((0, 0), (0.16, -0.12), (0.46, 1.0), (0.54, 0.98), (0.88, -1.0), (0.96, -0.98), (1.19, 0.5), (1.41, -0.5), (1.76, 1.1), (1.86, 1.06), (2.18, -1.05), (2.26, -1.0), (2.48, 0), (duration, 0))
    # so weit sind die Arme angehoben
    raised = Curve((0, 0), (0.1, 3), (0.46, 78), (1.3, 82), (2.2, 80), (2.36, 72), (2.5, 98), (2.62, 94), (2.95, 2), (duration, 0))
    spread = Curve((0, 5), (0.4, 22), (2.2, 24), (2.5, 16), (2.65, 16), (duration, 5))
    # Schwung kommt aus den Knien: zwischen den Schlägen tief, oben gestreckt
    knees = Curve((0, 0), (0.17, -0.085), (0.46, -0.005), (0.7, -0.075), (0.9, -0.005), (1.07, -0.04), (1.2, -0.01), (1.3, -0.04), (1.42, -0.01), (1.58, -0.095), (1.78, 0.0),
                  (2.02, -0.085), (2.2, -0.005), (2.36, -0.09), (2.52, 0.0), (2.62, -0.02), (2.8, -0.025), (duration, 0))
    lean = Curve((0, 0), (0.17, 7), (0.46, -3), (0.7, 3), (0.9, -3), (1.3, 2), (1.58, 6), (1.78, -5), (2.02, 4), (2.2, -4), (2.36, 7), (2.52, -6), (2.65, -4), (duration, 0))
    nod = Curve((0, 0), (0.18, 8), (0.48, -7), (0.7, 6), (0.92, -7), (1.09, 5), (1.21, -3), (1.32, 5), (1.44, -3), (1.6, 11), (1.8, -11), (2.04, 7), (2.22, -9), (2.38, 13), (2.55, -10), (2.68, -8), (duration, 0))

    def pose(t):
        w = swing(t)
        late = swing(max(0.0, t - 0.06)) # Kopf und Hüfte laufen etwas nach
        # Die Schulter der oberen Hand steigt mit, die Hüfte schiebt dagegen
        out = stehen([0.055 * late, knees(t), 0.1 * lean(t) / 57], [lean(t), 9 * w, 8 * w])
        up, side = raised(t), spread(t)
        out.update(head=[nod(t), 0, -13 * late],
                   arm_l=[up - 34 * w, side + 3 * w, -0.03 * w], arm_r=[up + 34 * w, side - 3 * w, 0.03 * w])
        return out

    return {"duration": duration, "thumb": 0.84}, pose, None
