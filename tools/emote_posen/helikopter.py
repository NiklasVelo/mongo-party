"""Helikopter (assets/emotes/helikopter.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import HIP, LEG, LEG_HALF, LEG_X, Curve, apply, lerp, minus, plus, reach_to, smooth, stehen, turn

OFF, LAND = 1.45, 3.3 # hebt ab / setzt auf
CENTRE = 1.0 # Körpermitte (m über den Füßen), um sie wackelt es in der Luft
WIND_UP = -38 # so weit holt der Rumpf vorher aus (Grad)
TURNS = 5
LAND_YAW = -20 # so weit fehlt beim Aufsetzen noch bis nach vorn, der Rumpf schwingt darüber hinaus
STEP_ANGLE = 90 # beim Anlaufen setzt jeder Fuß alle so viele Grad neu auf
# Torkeln: (Fuß hebt ab, setzt auf, nach (x, zurück))
STAGGER = {
    "leg_r": [(3.62, 3.82, (0.42, -0.06)), (4.6, 4.78, (LEG_X, 0.0))],
    "leg_l": [(3.86, 4.06, (0.08, 0.05)), (4.22, 4.44, (-0.32, -0.04)), (4.82, 4.98, (-LEG_X, 0.0))],
}


def spin(duration, fps=240):
    """Drehwinkel nach der Zeit: Tempo wie ein Rotor (langsam an, schnell, trudelt aus), aufsummiert und so gestreckt, dass
    es genau TURNS Umdrehungen werden."""
    speed = Curve((0, 0), (0.36, 0), (0.7, 0.5), (1.05, 1.05), (OFF, 1.9), (1.9, 2.4), (2.45, 2.4), (2.85, 1.35), (3.1, 0.75), (LAND, 0.6), (duration, 0.6))
    angle = [0.0]
    for i in range(round(LAND * fps)):
        angle.append(angle[-1] + speed((i + 0.5) / fps) / fps)
    scale = (360 * TURNS + LAND_YAW - WIND_UP) / angle[-1]
    return lambda t: WIND_UP + scale * angle[min(len(angle) - 1, round(t * fps))] if t < LAND else 360 * TURNS + LAND_YAW


def ablauf():
    """Rumpf ausholen, mit Trippelschritten andrehen (die Arme hängen erst durch und steigen mit dem Tempo), abheben, leicht
    wackelnd schweben, austrudeln und absacken, schwer in die Knie, dann schwindelig nach rechts und links torkeln."""
    duration = 5.4
    turning = spin(duration)
    wind = Curve((0, 0), (0.36, WIND_UP), (duration, WIND_UP))
    over = Curve((0, 0), (LAND, LAND_YAW), (3.48, 24), (3.78, -14), (4.15, 12), (4.6, -10), (5.05, 0), (duration, 0))
    # Schweben: Höhe der Füße, dazu treibt die Körpermitte langsam im Kreis
    high = Curve((0, 0), (OFF, 0), (1.62, 0.1), (2.0, 0.78), (2.3, 0.98), (2.55, 0.86), (2.72, 0.95), (2.95, 0.72), (3.12, 0.42), (LAND - 0.02, 0.03), (LAND, 0), (duration, 0))
    drift = Curve((0, 0), (OFF, 0), (2.1, 0.13), (2.7, 0.13), (LAND, 0), (duration, 0))
    wobble = Curve((0, 0), (0.7, 0), (OFF, 3), (2.0, 7), (2.6, 9), (3.05, 11), (LAND, 3), (LAND + 0.15, 0), (duration, 0))
    knees = Curve((0, 0), (0.36, -0.12), (0.7, -0.05), (1.05, -0.05), (1.28, -0.16), (OFF, 0.0), (LAND, -0.02), (3.44, -0.29), (3.62, -0.08), (3.84, -0.12), (4.0, -0.05), (4.25, -0.1), (4.44, -0.05),
                  (4.62, -0.09), (4.8, -0.04), (4.98, -0.06), (5.2, 0), (duration, 0))
    # nach der Landung: vorbeugen, dann kreist der Rumpf
    lean = Curve((0, 0), (0.36, 8), (0.7, 2), (LAND, 4), (3.44, 27), (3.66, -7), (3.95, 11), (4.25, -9), (4.6, 9), (4.9, -4), (5.15, 2), (duration, 0))
    tilt = Curve((0, 0), (LAND, 0), (3.5, 5), (3.82, -15), (4.02, -12), (4.42, 15), (4.6, 11), (4.92, -6), (5.18, 2), (duration, 0))
    hip = Curve((0, 0), (LAND, 0), (3.6, -0.02), (3.86, 0.24), (4.06, 0.25), (4.42, -0.1), (4.58, -0.11), (4.95, 0.03), (5.2, 0), (duration, 0))
    # Arme: Rotorblätter. Langsam hängen sie durch und schleppen nach, schnell stehen sie waagerecht und federn
    out = Curve((0, 5), (0.36, 34), (0.7, 46), (1.05, 66), (OFF, 88), (1.8, 97), (2.5, 97), (2.9, 84), (LAND - 0.05, 98), (3.44, 24), (3.64, 58), (3.9, 84), (4.3, 80), (4.65, 66), (4.95, 32), (5.25, 6), (duration, 5))
    swing = Curve((0, 0), (0.36, 42), (0.7, -26), (1.05, -20), (OFF, -4), (2.5, 0), (2.9, 8), (LAND, 6), (3.44, -34), (3.64, 20), (4.9, 14), (5.2, 0), (duration, 0))
    flex = Curve((0, 0), (0.6, 0), (OFF, 6), (1.9, 11), (2.6, 13), (LAND - 0.1, 5), (LAND, 0), (duration, 0))
    grope = Curve((0, 0), (3.6, 0), (3.85, 26), (4.55, 26), (5.05, 0), (duration, 0)) # tastet beim Torkeln nach Halt
    nod = Curve((0, 0), (0.36, 6), (0.9, -8), (1.25, 10), (1.6, -12), (2.4, -8), (2.8, 8), (3.15, 16), (LAND, 6), (3.46, 24), (3.7, -14), (3.95, 14), (4.25, -16), (4.55, 14), (4.85, -10), (5.1, 4), (duration, 0))
    head = Curve((0, 0), (LAND, 0), (3.6, 10), (3.92, -19), (4.12, -15), (4.5, 19), (4.7, 13), (5.0, -8), (5.2, 0), (duration, 0))
    dizzy = Curve((0, 0), (LAND, 0), (3.6, -20), (3.95, 22), (4.3, -22), (4.7, 18), (5.05, -4), (duration, 0))
    # Kopf wie beim Pirouettendrehen: bleibt nach vorn gerichtet, solange es geht, und fliegt dann herum. So sieht man das Gesicht öfter
    gaze = Curve((-180, 0), (-115, 62), (-70, 66), (0, 0), (70, -66), (115, -62), (180, 0))
    spot = Curve((0, 0), (0.36, 0.5), (0.6, 1), (OFF, 0.95), (1.9, 0.75), (2.5, 0.75), (3.0, 1), (LAND, 1), (3.45, 0), (duration, 0))

    def yaw(t):
        return wind(t) if t < 0.36 else turning(t) if t < LAND else over(t) + 360 * TURNS

    def tripple(leg, t):
        """Füße beim Andrehen: Einer steht fest, der andere setzt einen halben Schritt weiter wieder auf"""
        s, at = (-1, yaw(t)) if leg == "leg_l" else (1, yaw(t) - STEP_ANGLE / 2)
        half = STEP_ANGLE / 4
        k = max(0, math.floor(at / STEP_ANGLE))
        u = min(1.0, max(0.0, at / STEP_ANGLE - k) * 2)
        shift = 0 if leg == "leg_l" else STEP_ANGLE / 2
        before = k * STEP_ANGLE - half + shift if k else 0
        a = math.radians(before + ((k * STEP_ANGLE + 3 * half + shift) - before) * smooth(0, 1, u))
        return [s * LEG_X * math.cos(a), 0.055 * math.sin(math.pi * u), -s * LEG_X * math.sin(a)]

    def stagger(leg, t):
        s = -1 if leg == "leg_l" else 1
        at, lift = (s * LEG_X, 0.0), 0.0
        for up, down, to in STAGGER[leg]:
            if t >= up:
                at = lerp(at, to, smooth(up, down, t))
                lift = 0.07 * math.sin(math.pi * min(1.0, (t - up) / (down - up)))
        return [at[0], lift, at[1]]

    def shaky(t):
        """Wackeln in der Luft: Die Achse kreist langsam in der Welt, nicht mit der Figur"""
        a = 2 * math.pi * 1.15 * (t - OFF) - math.radians(yaw(t))
        return [lean(t) + wobble(t) * math.cos(a), yaw(t), tilt(t) + wobble(t) * math.sin(a)]

    def standing(t):
        torso = shaky(t)
        a = math.radians(yaw(t))
        back = 0.14 * lean(t) / 57
        feet = [(tripple if t < (OFF + LAND) / 2 else stagger)(leg, t) for leg in ("leg_l", "leg_r")]
        return stehen([hip(t) + back * math.sin(a), knees(t), back * math.cos(a)], torso, feet)

    def flying(t):
        a = 2 * math.pi * 0.55 * (t - OFF)
        torso = shaky(t)
        rot = turn(*torso)
        middle = [drift(t) * math.sin(a), CENTRE + high(t), -drift(t) * math.cos(a) * 0.7]
        return {"origin": minus(middle, apply(rot, [0, CENTRE, 0])), "rot": rot, "body": torso}

    def pose(t):
        if OFF < t < LAND:
            out_ = flying(t)
            near = standing(OFF if t < (OFF + LAND) / 2 else LAND)
            w = smooth(OFF, OFF + 0.3, t) * (1 - smooth(LAND - 0.16, LAND, t))
            if w < 1: # Übergang: genau vom Boden weg und wieder darauf
                edge = flying(OFF if t < (OFF + LAND) / 2 else LAND)
                out_["origin"] = plus(out_["origin"], [(p - q) * (1 - w) for p, q in zip(near["origin"], edge["origin"])])
            paddle = 20 * math.sin(2 * math.pi * 1.7 * (t - OFF))
            wide = 12 + 4 * math.sin(2 * math.pi * 1.1 * t)
            for name, s in (("leg_l", -1), ("leg_r", 1)):
                out_[name] = lerp(near[name], [paddle * s, wide, 0.0], w)
        else:
            out_ = standing(t)
        p = (yaw(t) + 180) % 360 - 180
        beat = 2 * math.pi * 2.6 * (t - OFF)
        for name, s in (("arm_l", -1), ("arm_r", 1)):
            wave = flex(t) * math.sin(beat) * s
            feel = grope(t) * math.sin(2 * math.pi * 1.5 * (t - 3.6)) * s
            # beim Ausholen schwingen die Arme gegengleich, sonst schleppen beide Blätter hinterher
            forward = swing(t) * (s if t < LAND else 1) + feel
            out_[name] = [forward, out(t) + wave - 0.5 * feel, 0.0]
        out_["head"] = [nod(t), gaze(p) * spot(t) + dizzy(t), head(t)]
        return out_

    return {"duration": duration, "thumb": 0.349, "thuds": [[OFF + 0.02, 0.3, 0, 0], [LAND, 1.0, 0, 0], [3.82, 0.2, 0.06, -0.42], [4.06, 0.15, -0.05, -0.08], [4.44, 0.2, 0.04, 0.32]]}, pose, None
