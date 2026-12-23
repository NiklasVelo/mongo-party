"""Wurm (assets/emotes/wurm.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import ARM, ARM_HALF, ARM_X, HEAD, HEAD_HALF, HIP, LEG, LEG_HALF, LEG_X, SHOULDER, Curve, apply, lerp, minus, mul, plus, reach_to, smooth, stehen, turn

DOWN, WAVE, WAVES = 0.95, 0.68, 4 # liegt / Dauer einer Welle / Anzahl
POSE = DOWN + WAVE * WAVES # Schlusspose
RISE = 4.55 # steht wieder auf
TORSO = SHOULDER - HIP
LAG = 0.24 # so viel einer Welle später kommt sie an der Hüfte und noch einmal an den Füßen an
CHEST, HIPS, FEET = 0.52, 0.48, 0.58 # so hoch hebt die Welle Brust, Hüfte und Füße
# Platz für Bärte und Masken (am Kopf): Diese Stellen bleiben über dem Boden, dafür stemmt sich die Brust höher
BEARD = ((0, -0.64, -0.2), (0, -0.6, -0.05), (0, -0.3, -0.4), (0, 0.05, -0.36))
TRAVEL = (0, 0.25, 0, -0.25, 0) # Körpermitte nach jeder Welle (m vor dem Platz)


def ablauf():
    """Erst ein Knie, dann das andere, auf die Hände fallen lassen, auf dem Bauch: Vier Wellen laufen vom Kopf über Brust und Hüfte
    zu den Füßen (die schlagen hinten hoch), dabei geht es 25 cm vor, 50 cm zurück und wieder vor. Schlusspose: hochgestemmt, Kopf
    hoch, Füße in der Luft. Beine einzeln heranziehen, aufstehen."""
    duration = 5.4
    # Hüfte (hoch, hinter dem Platz), Rumpf nach vorn, Füße (hinter dem Platz, über dem Boden)
    hip_y = Curve((0, HIP), (0.14, 0.62), (0.4, 0.4), (0.55, 0.28), (0.72, 0.25), (DOWN, 0.215), (RISE - 0.05, 0.215), (4.68, 0.4), (4.9, 0.46), (5.14, 0.655), (5.26, 0.64), (duration, HIP))
    hip_z = Curve((0, 0), (0.14, 0.05), (0.5, 0.06), (DOWN, 0.33), (POSE - 0.1, 0.33), (POSE + 0.2, 0.2), (RISE - 0.1, 0.2), (RISE + 0.1, 0.24), (4.76, 0.22), (4.95, 0.08), (5.15, 0), (duration, 0))
    lean = Curve((0, 0), (0.14, 12), (0.42, 26), (0.55, 31), (0.86, 84), (DOWN, 82), (POSE - 0.1, 82), (POSE + 0.2, 25), (POSE + 0.4, 31), (POSE + 0.58, 25), (RISE - 0.1, 28), (RISE + 0.08, 60), (4.76, 62), (4.95, 38), (5.17, -3), (5.3, 1), (duration, 0))
    feet_z = {"leg_l": Curve((0, 0), (0.14, 0), (0.42, 0.52), (0.55, 0.6), (DOWN, 0.98), (RISE, 0.98), (4.62, 0.95), (4.82, 0), (duration, 0)),
              "leg_r": Curve((0, 0), (0.26, 0), (0.54, 0.6), (DOWN, 0.98), (4.7, 0.95), (4.94, 0), (duration, 0))}
    lift = {"leg_l": Curve((0, 0), (0.14, 0), (0.28, 0.07), (0.42, 0), (4.6, 0), (4.71, 0.08), (4.82, 0), (duration, 0)),
            "leg_r": Curve((0, 0), (0.26, 0), (0.4, 0.07), (0.54, 0), (4.7, 0), (4.82, 0.08), (4.94, 0), (duration, 0))}
    kick = {"leg_l": Curve((0, 0), (POSE - 0.05, 0), (POSE + 0.22, 0.5), (POSE + 0.42, 0.26), (POSE + 0.6, 0.48), (RISE, 0), (duration, 0)),
            "leg_r": Curve((0, 0), (POSE - 0.05, 0), (POSE + 0.22, 0.36), (POSE + 0.42, 0.52), (POSE + 0.6, 0.3), (RISE, 0), (duration, 0))}
    # Größe der Wellen: groß, groß, klein, groß
    big = Curve((0, 0), (DOWN - 0.12, 0), (DOWN + 0.34, 1), (DOWN + 1.0, 1.05), (DOWN + 1.75, 0.72), (DOWN + 2.35, 1.12), (POSE - 0.12, 0.8), (POSE + 0.2, 0), (duration, 0))
    # Hände: auf dem Boden (0) oder frei, dort im Stehen
    grip = Curve((0, 0), (0.3, 0), (0.66, 1), (4.62, 1), (4.92, 0), (duration, 0))
    free_f = Curve((0, 0), (0.16, -14), (0.5, 66), (0.7, 100), (4.6, 100), (4.95, 30), (5.2, -8), (duration, 0))
    free_s = Curve((0, 5), (0.16, 14), (0.5, 14), (0.7, 14), (4.95, 14), (5.2, 9), (duration, 5))
    ahead = Curve((0, 0.5), (0.7, 0.5), (DOWN, 0.44), (POSE - 0.2, 0.44), (POSE + 0.1, 0.16), (RISE - 0.1, 0.16), (RISE + 0.1, 0.4), (4.9, 0.4), (duration, 0.4)) # Hand vor der Brust
    nod = Curve((0, 0), (0.16, 8), (0.42, 6), (0.6, -4), (0.74, -30), (DOWN, -47), (POSE - 0.1, -47), (POSE + 0.2, -58), (POSE + 0.36, -66), (POSE + 0.52, -58), (RISE - 0.1, -60), (RISE + 0.08, -30), (4.78, -24), (5.0, 8), (5.2, -5), (duration, 0))
    look = Curve((0, 0), (POSE, 0), (POSE + 0.24, 15), (POSE + 0.5, -15), (RISE, 0), (duration, 0))

    def wave(t, part):
        """0 bis 1: So hoch ist die Welle an der Stelle part (0 = Brust, 1 = Hüfte, 2 = Füße, -1 = Kopf)"""
        u = (t - DOWN) / WAVE - part * LAG
        end = WAVES - 0.15 * max(0, part)
        rise = smooth(0.0, 0.3, u + 0.12) * (1 - smooth(end - 0.25, end + 0.05, u))
        return big(t) * rise * (0.5 - 0.5 * math.cos(2 * math.pi * u))

    def travel(t, late=0.0):
        u = min(WAVES - 1e-6, max(0.0, (t - DOWN) / WAVE - late))
        k = int(u)
        return TRAVEL[k] + (TRAVEL[k + 1] - TRAVEL[k]) * smooth(0.15, 0.95, u - k)

    def hands(t):
        """Die Hände setzen um, solange die Brust tief ist, sonst stehen sie fest"""
        u = min(WAVES - 1e-6, max(0.0, (t - DOWN) / WAVE))
        k = int(u)
        spot = TRAVEL[k] + (TRAVEL[k + 1] - TRAVEL[k]) * 0.5
        after = TRAVEL[k + 1] + (TRAVEL[min(WAVES, k + 2)] - TRAVEL[k + 1]) * 0.5
        return spot + (after - spot) * smooth(0.78, 1.0, u - k), 0.05 * math.sin(math.pi * min(1.0, max(0.0, (u - k - 0.78) / 0.22)))

    def face(t, a):
        """Kopf: Das Gesicht bleibt vorn, auch wenn der Rumpf (a Grad geneigt) sich in der Welle hebt und senkt"""
        return [nod(t) - (a - lean(t)) * 0.95 - 18 * (wave(t, -0.7) - 0.4) * min(1.0, big(t)), look(t), 0]

    def pose(t):
        a = lean(t)
        y, z = hip_y(t) + HIPS * wave(t, 1), hip_z(t) - travel(t)
        if big(t) > 0: # Neigung aus der Höhe von Brust und Hüfte
            up = TORSO * math.cos(math.radians(a)) + CHEST * wave(t, 0) - HIPS * wave(t, 1)
            a = math.degrees(math.acos(max(-0.85, min(1.0, up / TORSO))))
            z += 0.5 * TORSO * (math.sin(math.radians(a)) - 1) * smooth(DOWN - 0.12, DOWN, t) * (1 - smooth(POSE - 0.15, POSE + 0.18, t)) # Mitte bleibt, die Enden rücken heran
        for _ in range(8):
            rot = turn(a, 0, 0)
            head = face(t, a)
            hip_at = minus([0, y, z], apply(rot, [0, HIP, 0]))
            deep = max(-plus(hip_at, apply(rot, plus([0, HEAD, 0], apply(turn(*head), p))))[1] for p in BEARD)
            if deep <= 0.001:
                break
            a -= math.degrees(deep) / (HEAD - HIP)
        head = face(t, a)
        rot = turn(a, 0, 0)
        origin = minus([0, y, z], apply(rot, [0, HIP, 0]))
        # Rumpf und Kopf nicht in den Boden
        low = 0.0
        for middle, half, m in ((1.0, (0.31, 0.35, 0.21), rot), (HEAD, HEAD_HALF, mul(rot, turn(*head)))):
            low = min(low, plus(origin, apply(rot, [0, middle, 0]))[1] - sum(abs(m[1][i]) * half[i] for i in range(3)))
        origin[1] -= low
        out = {"origin": origin, "rot": rot, "body": [a, 0, 0], "head": head}
        for name, s in (("leg_l", -1), ("leg_r", 1)):
            foot = [s * (LEG_X + 0.05 * smooth(0.5, 0.98, feet_z[name](t))), lift[name](t) + kick[name](t) + FEET * wave(t, 2), feet_z[name](t) - travel(t, 0.15)]
            leg = reach_to(rot, origin, [s * LEG_X, HIP, 0], foot, LEG, LEG_HALF, s)
            lying = smooth(0.55, 0.9, feet_z[name](t))
            leg[2] *= 1 - lying # Beine sind ausgestreckt, der Fuß rückt eben heran
            out[name] = leg
        chest = plus(origin, apply(rot, [0, SHOULDER, 0]))
        spot, step = hands(t)
        for name, s in (("arm_l", -1), ("arm_r", 1)):
            at = [s * 0.53, step, 0]
            at[2] = (-ahead(t) - 0.32 - spot) if DOWN < t < POSE else chest[2] - ahead(t)
            edge = smooth(DOWN - 0.1, DOWN + 0.05, t) * (1 - smooth(POSE - 0.15, POSE + 0.05, t))
            at[2] = lerp([chest[2] - ahead(t)], [-ahead(t) - 0.32 - spot], edge)[0]
            planted = reach_to(rot, origin, [s * ARM_X, SHOULDER, 0], at, ARM, ARM_HALF, s)
            planted[2] = max(-0.2, min(0.16, planted[2]))
            out[name] = lerp([free_f(t), free_s(t), 0.0], planted, grip(t))
        return out

    scrape = [[0.62, "scharren", -21, 1.0]] + [[round(DOWN + WAVE * (k + 0.12), 2), "scharren", -19, p] for k, p in enumerate((0.95, 1.1, 0.9, 1.05))] + [[4.62, "scharren", -22, 1.2]]
    thuds = [[0.42, 0.3, -0.35, 0.16], [0.54, 0.3, -0.35, -0.16], [0.86, 0.5, 0.4, 0]] \
        + [[round(DOWN + WAVE * (k + 1) + 0.33, 2), 0.2, TRAVEL[k + 1] - 0.95, 0] for k in range(3)] + [[RISE - 0.02, 0.3, -0.95, 0], [4.94, 0.25, 0, 0]]
    return {"duration": duration, "thumb": 0.26, "thuds": thuds, "sounds": scrape}, pose, None
