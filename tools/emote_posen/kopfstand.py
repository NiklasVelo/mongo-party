"""Kopfstand (assets/emotes/kopfstand.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import (ARM, ARM_HALF, ARM_X, HEAD, HIP, LEG, LEG_HALF, LEG_X, SHOULDER, Curve, apply, head_low, lerp,
                         minus, plus, reach_to, smooth, turn)


def ablauf():
    """Ausholen, mit halber Drehung nach hinten hüpfen, Hände und Kopf aufsetzen, Beine nacheinander hoch,
    balancieren (kurz freihändig), Beine wieder herunter, hochdrücken und zurückhüpfen."""
    duration = 5.4
    yaw_to = 128.0 # so weit weggedreht, dass man kopfüber ins Gesicht sieht
    down, hands_off, up = 1.2, 4.2, 4.24 # Kopf liegt auf / Hände gehen hoch / Kopf hebt ab
    u = [-math.sin(math.radians(yaw_to)), 0, -math.cos(math.radians(yaw_to))] # Blickrichtung nach der Drehung
    side = [math.cos(math.radians(yaw_to)), 0, -math.sin(math.radians(yaw_to))] # rechts davon
    head_at = [0.42 * c for c in u]
    feet_at = [-0.56 * c for c in u]

    yaw = Curve((0, 0), (0.16, -10), (0.3, 30), (0.5, 122), (0.6, yaw_to), (2.0, yaw_to), (2.6, yaw_to + 9), (3.1, yaw_to - 7),
                (3.5, yaw_to), (4.72, yaw_to), (4.86, 100), (5.04, 8), (5.14, 0), (duration, 0))
    lean = Curve((0, 0), (0.16, 14), (0.36, -6), (0.52, 6), (0.62, 14), (0.76, -8), (down, 120), (1.28, 123), (1.44, 150), (1.62, 176), (1.76, 185),
                 (1.95, 177), (2.2, 182), (2.5, 176), (2.75, 184), (2.95, 175), (3.15, 183), (3.4, 180), (3.6, 178),
                 (3.98, 126), (4.1, 120), (hands_off, 120), (4.56, 20), (4.67, -5), (4.76, 12), (4.9, -5), (5.08, 10), (5.2, -2), (duration, 0))
    tilt = Curve((0, 0), (1.6, 0), (1.9, 3), (2.2, -4), (2.5, 9), (2.75, -11), (3.0, 9), (3.2, -3), (3.45, 0), (duration, 0))
    # Knie: Hüfte über den Füßen (m), solange sie stehen
    knees = Curve((0, 0), (0.16, -0.17), (0.28, 0.0), (0.46, -0.02), (0.6, -0.17), (0.76, 0.0), (down, 0), (hands_off, 0), (4.36, -0.1), (4.56, 0.0),
                  (4.72, -0.15), (4.82, 0.0), (5.0, -0.02), (5.1, -0.15), (5.24, 0.01), (duration, 0))
    hop = Curve((0, 0), (0.28, 0), (0.38, 0.17), (0.48, 0), (4.8, 0), (4.91, 0.17), (5.02, 0), (duration, 0))
    # Beine in der Luft (vor, zur Seite), rechts geht zuerst hoch und kommt zuletzt herunter
    leg_l = Curve((0, 60), (1.3, 62), (1.55, 38), (1.8, -8), (2.05, 24), (2.35, 34), (2.7, -28), (3.0, 20), (3.25, 0), (3.5, 0), (3.8, 40), (4, 62), (duration, 60))
    leg_r = Curve((0, 50), (1.18, 62), (1.4, 8), (1.6, -22), (1.8, -4), (2.05, -24), (2.35, -34), (2.7, 28), (3.0, -18), (3.25, 0), (3.6, -14), (3.85, 14), (4.1, 62), (duration, 50))
    leg_out = Curve((0, 0), (1.5, 0), (1.9, 6), (2.3, 4), (2.6, 24), (3.0, 20), (3.3, 0), (duration, 0))
    # Arme, solange sie nichts berühren
    arm_f = Curve((0, 0), (0.16, -55), (0.4, 120), (0.6, 150), (0.76, 172), (1.05, 150), (1.3, 100), (4.1, 100), (4.45, 165), (4.6, 168), (4.74, 150), (4.92, 168), (5.12, 150), (5.22, 130), (duration, 0))
    arm_s = Curve((0, 5), (0.16, 12), (0.4, 30), (0.6, 22), (0.76, 14), (0.98, 25), (4.1, 30), (4.45, 20), (4.74, 28), (4.92, 30), (5.12, 42), (5.22, 40), (duration, 5))
    free_l = Curve((0, 84), (2.55, 84), (2.7, 98), (2.85, 66), (3.0, 96), (3.1, 84), (duration, 84))
    free_r = Curve((0, 84), (2.55, 84), (2.7, 66), (2.85, 98), (3.0, 68), (3.1, 84), (duration, 84))
    nod = Curve((0, 0), (0.16, 12), (0.4, -5), (0.76, -14), (0.98, 20), (down, 52), (1.34, 40), (1.62, 4), (1.8, 0), (3.6, 0), (3.95, 48), (4.12, 52),
                (hands_off, 52), (4.54, 5), (4.64, -10), (4.75, 8), (4.95, -4), (5.1, 8), (5.2, -8), (duration, 0))

    def balance(t):
        """Anteil „freihändig“: Hände los und wieder aufgesetzt"""
        return smooth(2.42, 2.6, t) * (1 - smooth(3.08, 3.22, t))

    def pose(t):
        rot = turn(lean(t), yaw(t), tilt(t))
        # Stehend: Hüfte senkrecht über den Füßen (beim Vorbeugen etwas dahinter, sonst kippte sie um)
        travel = smooth(0.28, 0.48, t) * (1 - smooth(4.8, 5.02, t))
        ground = [travel * c for c in feet_at]
        ground[1] = hop(t)
        bent = max(0.0, math.sin(math.radians(min(180, max(0, lean(t))))))
        hip = [ground[i] + (0.0 if i == 1 else -0.1 * bent * u[i] * travel) for i in range(3)]
        hip[1] = ground[1] + HIP + knees(t)
        stand = minus(hip, apply(rot, [0, HIP, 0]))
        # Kopf unten: Er liegt an seiner Stelle auf, der Körper dreht sich um ihn
        spot = [head_at[0], head_low(rot, nod(t)), head_at[2]]
        press = -0.02 * smooth(down, down + 0.08, t) * (1 - smooth(down + 0.08, 1.35, t))
        lying = minus(spot, apply(rot, [0, HEAD + press, 0]))
        on_head = smooth(0.8, down, t) * (1 - smooth(up, up + 0.3, t))
        origin = lerp(stand, lying, on_head)
        # Kein Kopf im Boden, während er sich absenkt oder abhebt
        low = plus(origin, apply(rot, [0, HEAD, 0]))[1] - head_low(rot, nod(t))
        if low < 0:
            origin[1] -= low
        # Vorgebeugt Hüfte hoch: Die Beine kämen sonst hinten aus dem Rumpf (fällt mit Kleidung auf)
        sag = ground[1] + HIP + 0.05 - plus(origin, apply(rot, [0, HIP, 0]))[1]
        origin[1] += max(0.0, sag) * smooth(15, 50, lean(t)) * travel
        out = {"origin": origin, "rot": rot, "nod": nod(t), "body": [lean(t), yaw(t), tilt(t)]}
        for name, s, swing, lift, land in (("leg_l", -1, leg_l, 1.34, 3.98), ("leg_r", 1, leg_r, 1.22, 4.1)):
            foot = plus(ground, apply(turn(0, yaw(t), 0), [s * LEG_X, 0, 0]))
            planted = reach_to(rot, origin, [s * LEG_X, HIP, 0], foot, LEG, LEG_HALF, s)
            air = [swing(t), leg_out(t), 0.0]
            w = smooth(lift, lift + 0.2, t) * (1 - smooth(land - 0.2, land, t))
            out[name] = lerp(planted, air, w)
        for name, s, wave in (("arm_l", -1, free_l), ("arm_r", 1, free_r)):
            hand = [head_at[i] - 0.1 * u[i] + s * 0.56 * side[i] for i in range(3)]
            planted = reach_to(rot, origin, [s * ARM_X, SHOULDER, 0], hand, ARM, ARM_HALF, s)
            if planted[0] < -90:
                planted[0] += 360
            w = smooth(0.8, down - 0.06, t) * (1 - smooth(hands_off, hands_off + 0.24, t))
            planted = lerp(planted, [180, wave(t), 0.0], balance(t))
            out[name] = lerp([arm_f(t), arm_s(t), 0.0], planted, w)
            out[name][2] -= 0.24 * w * (1 - w) # angewinkelt, sonst streift die Hand durch den Boden
        return out

    hat = Curve((0, 0), (0.88, 0), (1.12, 1), (4.28, 1), (4.5, 0), (duration, 0))
    def spot(p, *offset):
        return [round(-p[2], 2), round(-p[0], 2)]
    thuds = [[0.28, 0.3, 0, 0], [0.49, 0.6] + spot(feet_at), [down - 0.02, 0.5] + spot(head_at), [3.23, 0.25] + spot(head_at),
             [3.98, 0.35] + spot(feet_at), [4.1, 0.35] + spot(feet_at), [5.03, 0.7, 0, 0]]
    return {"duration": duration, "thumb": 0.415, "thuds": thuds}, pose, hat
