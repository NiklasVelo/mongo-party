"""Salto (assets/emotes/salto.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import HIP, LEG, LEG_HALF, LEG_X, Curve, apply, lerp, minus, plus, reach_to, smooth, turn


def ablauf():
    """Ausholen, abspringen, gehockt rückwärts um die Körpermitte drehen, strecken, federnd landen, Arme hoch."""
    duration = 2.8
    off, land = 0.62, 1.46 # Füße verlassen den Boden / setzen auf
    centre = 1.0 # Körpermitte (m über den Füßen)
    lean = Curve((0, 0), (0.18, -4), (0.44, 30), (0.5, 28), (off, -14), (0.72, -46), (0.8, -92), (0.94, -186), (1.08, -278), (1.2, -330), (1.32, -347), (land, -347),
                 (1.6, -328), (1.78, -350), (1.92, -365), (2.08, -358), (2.25, -361), (duration, -360))
    knees = Curve((0, 0), (0.18, 0.0), (0.42, -0.24), (0.49, -0.24), (off, 0.0), (1.3, 0), (land, -0.03), (1.6, -0.27), (1.68, -0.26), (1.9, 0.0), (1.98, 0.0), (2.1, -0.05), (2.26, 0), (duration, 0))
    legs = Curve((0, 0), (off, -8), (0.7, 5), (0.82, 98), (0.92, 112), (1.08, 108), (1.2, 40), (1.32, 14), (duration, 0))
    tuck = Curve((0, 0), (off, 0), (0.7, 0), (0.86, -0.2), (1.08, -0.2), (1.22, 0), (duration, 0))
    arm_f = Curve((0, 0), (0.18, 70), (0.44, -65), (0.5, -60), (off, 165), (0.7, 172), (0.84, 92), (0.94, 74), (1.08, 78), (1.22, 150), (1.34, 140), (land, 110), (1.6, 48), (1.7, 40), (1.92, 160), (2.05, 172), (2.35, 168), (duration, 0))
    arm_s = Curve((0, 5), (0.18, 10), (0.44, 14), (off, 10), (0.84, 2), (1.08, 2), (1.22, 35), (land, 55), (1.6, 45), (1.92, 35), (2.05, 32), (2.35, 34), (duration, 5))
    nod = Curve((0, 0), (0.18, -8), (0.46, 6), (off, -22), (0.76, -20), (0.9, 28), (1.08, 26), (1.22, -10), (land, 8), (1.6, 16), (1.92, -14), (2.3, -10), (duration, 0))

    def standing(t):
        rot = turn(lean(t), 0, 0)
        forward = math.sin(math.radians(lean(t)))
        # Hüfte weicht nach hinten aus, wenn sich der Rumpf vorbeugt
        hip = [0, HIP + knees(t), 0.16 * forward]
        return minus(hip, apply(rot, [0, HIP, 0]))

    def middle(t):
        return plus(standing(t), apply(turn(lean(t), 0, 0), [0, centre, 0]))

    a, b = middle(off), middle(land)
    air = land - off
    gravity = 9.8

    def pose(t):
        rot = turn(lean(t), 0, 0)
        flying = off < t < land
        if flying: # Wurfbahn der Körpermitte
            f = (t - off) / air
            m = lerp(a, b, f)
            m[1] += 0.5 * gravity * (t - off) * (land - t)
            origin = minus(m, apply(rot, [0, centre, 0]))
        else:
            origin = standing(t)
        out = {"origin": origin, "rot": rot, "nod": nod(t), "body": [lean(t), 0, 0]}
        for name, s in (("leg_l", -1), ("leg_r", 1)):
            planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], [s * LEG_X, 0, 0], LEG, LEG_HALF, s)
            w = smooth(off, off + 0.08, t) * (1 - smooth(land - 0.1, land, t))
            planted[2] = min(planted[2], 0.02) if flying else planted[2]
            out[name] = lerp(planted, [legs(t), 3 * w, tuck(t)], w)
        for name in ("arm_l", "arm_r"):
            out[name] = [arm_f(t), arm_s(t), 0.0]
        return out

    thuds = [[off, 0.5, 0, 0], [land, 1.0, 0, 0]]
    return {"duration": duration, "thumb": 0.25, "thuds": thuds}, pose, None
