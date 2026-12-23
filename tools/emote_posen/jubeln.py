"""Jubeln (assets/emotes/jubeln.json), gerechnet von tools/turn_emotes.py."""
from turn_emotes import HIP, LEG, LEG_HALF, LEG_X, Curve, apply, lerp, minus, plus, reach_to, smooth, stehen, turn

GRAVITY = 9.8
OFF, LAND = 0.42, 1.06 # Füße verlassen den Boden / setzen auf
CENTRE = 1.0 # Körpermitte (m über den Füßen)


def ablauf():
    """In die Knie, Arme zurück, hoher Sprung mit der Faust voran, tief federnd landen, zwei kleine Hüpfer mit
    offenen Armen, zurück. Am höchsten Punkt fliegt das Konfetti (CONFETTI_AT in core/emotes/emote_effect.gd)."""
    duration = 2.4
    lean = Curve((0, 0), (0.3, 24), (0.35, 23), (OFF, 4), (0.6, -9), (0.86, -7), (LAND, 3), (1.18, 15), (1.4, -4), (1.6, -6), (1.95, -4), (2.2, 3), (duration, 0))
    yaw = Curve((0, 0), (0.3, -10), (0.62, 16), (0.86, 12), (LAND, 2), (1.3, 0), (duration, 0))
    tilt = Curve((0, 0), (0.35, 0), (0.62, 9), (0.86, 8), (LAND, 0), (1.4, 0), (1.49, 4), (1.67, 0), (1.84, -4), (2.05, 0), (duration, 0))
    # Die Werte kurz nach dem Absprung und vor der Landung geben nur das Tempo vor (dort fliegt die Figur)
    knees = Curve((0, 0), (0.29, -0.24), (0.34, -0.24), (OFF, 0.0), (0.47, 0.1), (LAND - 0.05, 0.1), (LAND, -0.01), (1.18, -0.25), (1.24, -0.24), (1.4, 0.0),
                  (1.58, 0.0), (1.66, -0.07), (1.76, 0.0), (1.92, 0.0), (2.0, -0.07), (2.16, 0.0), (duration, 0))
    hops = Curve((0, 0), (1.4, 0), (1.49, 0.1), (1.58, 0), (1.76, 0), (1.84, 0.075), (1.92, 0), (duration, 0))
    # Beine in der Luft (vor): linkes Knie angezogen, rechtes gestreckt nach hinten
    leg_l = Curve((0, 0), (OFF, 0), (0.62, 62), (0.84, 56), (LAND, 6), (duration, 0))
    leg_r = Curve((0, 0), (OFF, -6), (0.62, -26), (0.84, -22), (LAND, 4), (duration, 0))
    tuck = Curve((0, 0), (OFF, 0), (0.62, -0.16), (0.84, -0.14), (LAND, 0), (duration, 0))
    fist_f = Curve((0, 0), (0.3, -58), (0.35, -56), (0.62, 176), (0.88, 178), (LAND, 150), (1.18, 112), (1.42, 166), (1.96, 166), (2.34, 6), (duration, 0))
    fist_s = Curve((0, 5), (0.3, 16), (0.6, 4), (0.88, 4), (LAND, 30), (1.18, 48), (1.49, 28), (1.66, 50), (1.84, 30), (2.0, 44), (2.3, 12), (duration, 5))
    fist_out = Curve((0, 0), (0.35, 0), (0.62, 0.08), (0.86, 0.08), (LAND, 0), (duration, 0))
    arm_f = Curve((0, 0), (0.3, -58), (0.35, -56), (0.62, -20), (0.86, -14), (LAND, 70), (1.18, 108), (1.42, 166), (1.96, 166), (2.34, 6), (duration, 0))
    arm_s = Curve((0, 5), (0.3, 16), (0.62, 48), (0.86, 50), (LAND, 52), (1.18, 48), (1.49, 28), (1.66, 50), (1.84, 30), (2.0, 44), (2.3, 12), (duration, 5))
    nod = Curve((0, 0), (0.3, 6), (0.55, -24), (0.86, -20), (LAND, 4), (1.18, 12), (1.45, -14), (1.95, -12), (2.25, 3), (duration, 0))
    head = Curve((0, 0), (1.3, 0), (1.49, 8), (1.84, -8), (2.05, 0), (duration, 0))

    def standing(t):
        up = hops(t)
        return stehen([0, knees(t) + up, 0.12 * max(0.0, lean(t)) / 57], [lean(t), yaw(t), tilt(t)], ((-LEG_X, up, 0), (LEG_X, up, 0)))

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
            w = smooth(OFF, OFF + 0.1, t) * (1 - smooth(LAND - 0.12, LAND, t))
            for name, s, air in (("leg_l", -1, [leg_l(t), 4, tuck(t)]), ("leg_r", 1, [leg_r(t), 6, 0.0])):
                planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], [s * LEG_X, 0, 0], LEG, LEG_HALF, s)
                planted[2] = min(planted[2], 0.02)
                out[name] = lerp(planted, air, w)
        else:
            out = standing(t)
        out.update(head=[nod(t), 0, head(t)], arm_l=[arm_f(t), arm_s(t), 0.0], arm_r=[fist_f(t), fist_s(t), fist_out(t)])
        return out

    return {"duration": duration, "thumb": 0.31, "thuds": [[OFF, 0.4, 0, 0], [LAND, 0.9, 0, 0]]}, pose, None
