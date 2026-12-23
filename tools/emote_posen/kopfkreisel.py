"""Kopfkreisel (assets/emotes/kopfkreisel.json), gerechnet von tools/turn_emotes.py."""
import math

from turn_emotes import ARM_X, HEAD, SHOULDER, Curve, apply, lerp, plus, reach_to, smooth, stehen, turn

PALM = 0.5 # Mitte der Hand ab der Schulter (core/emotes/emote_head.gd)
FINGER = 0.2 # von dort bis zur Fingerspitze, ebenfalls wie dort
BOTTOM = 0.258 # Kopfmitte bis zur Scheibe an seiner Unterseite
ONE = turn(0, 0, 0)
GRAB, POP = 0.4, 0.74 # Hände am Kopf / er springt ab
TOSS, CATCH = 1.38, 1.84 # hochgeworfen / landet auf dem Finger (FINGER_FROM in emote_head.gd passt dazu)
SLAPS = (3.12, 3.5) # nachschubsen
DROP, HOLD = 4.62, 4.92 # vom Finger geworfen / beide Hände fangen ihn (FINGER_TO)
STOP = 5.12 # dreht nicht mehr, Gesicht nach hinten
DOWN = 5.36 # sitzt auf dem Hals, falsch herum
FLIP, SEAT = 5.68, 6.02 # hüpft vom Hals und dreht sich nach vorn / sitzt richtig
WIND_UP = 24 # Schwung holen vor dem Wurf (Grad)
TURNS = 7
SIDE = 0.36 # Hand neben der Kopfmitte
GRAVITY = 9.8


def spin(fps=480):
    """Drehwinkel (Grad, nach rechts herum negativ): Tempo aufsummiert und so gestreckt, dass das Gesicht am Ende genau
    nach hinten zeigt."""
    speed = Curve((TOSS - 0.14, 0), (TOSS, 1.5), (TOSS + 0.12, 2.4), (CATCH, 2.35), (2.4, 2.0), (SLAPS[0] - 0.05, 1.05), (SLAPS[0] + 0.05, 1.9), (SLAPS[1] - 0.04, 1.75), (SLAPS[1] + 0.07, 2.9),
                  (4.2, 2.6), (HOLD, 2.0), (STOP, 0))
    start = TOSS - 0.14
    angle = [0.0]
    for i in range(round((STOP - start) * fps)):
        angle.append(angle[-1] + speed(start + (i + 0.5) / fps) / fps)
    scale = (360 * TURNS + 180 + WIND_UP) / angle[-1]
    return lambda t: WIND_UP - scale * angle[min(len(angle) - 1, max(0, round((t - start) * fps)))]


def flight(a, b, start, end, t):
    """Wurfbahn von a (bei start) nach b (bei end)"""
    f = (t - start) / (end - start)
    p = lerp(a, b, f)
    p[1] += GRAVITY / 2 * (t - start) * (end - t)
    return p


def arm(side, target):
    """Arm von der Schulter zu einer Stelle für die Mitte der Hand (in Koordinaten des Rumpfs)"""
    front, spread, reach = reach_to(ONE, [0, 0, 0], [side * ARM_X, SHOULDER, 0], target, PALM, (0, 0), side)
    return [front + 360 if front < -90 else front, spread, reach] # hinter dem Kopf hochgestreckt: über 180, nicht von hinten


def ablauf():
    """Hände an den Kopf, ruckeln, mit einem Plopp herunter, über den Kopf gehoben hochwerfen und andrehen, auf dem Finger fangen,
    balancieren, zweimal nachschubsen, hochrecken, mit beiden Händen fangen, falsch herum aufsetzen,
    stutzen, mit einem Ruck nach vorn drehen und zurechtrücken."""
    duration = 6.6
    spinning = spin()
    back = -(360 * TURNS + 180)
    wind = Curve((0, 0), (0.95, 0), (TOSS - 0.14, WIND_UP), (duration, WIND_UP))
    flip = Curve((0, back), (FLIP - 0.16, back), (FLIP, back + 14), (FLIP + 0.07, back), (SEAT - 0.07, back - 184), (SEAT, back - 194), (SEAT + 0.12, back - 176), (SEAT + 0.22, back - 180), (duration, back - 180))
    # Kopf in den Händen: Höhe der Mitte
    lift = Curve((0, HEAD), (GRAB, HEAD), (0.5, HEAD + 0.012), (0.58, HEAD), (0.68, HEAD + 0.018), (POP, HEAD + 0.02), (POP + 0.13, 2.1), (POP + 0.26, 2.04), (1.05, 2.06), (1.24, 2.0), (TOSS, 2.12),
                 (HOLD, 2.14), (STOP - 0.06, 2.0), (STOP + 0.04, 2.03), (DOWN - 0.02, HEAD + 0.02), (DOWN, HEAD), (FLIP - 0.02, HEAD), ((FLIP + SEAT) / 2, HEAD + 0.27), (SEAT, HEAD), (duration, HEAD))
    # Ruckeln vor dem Abnehmen, schief nach dem Aufsetzen, nach dem Klaps pendelt er aus
    tilt = Curve((0, 0), (GRAB - 0.02, 0), (0.48, 9), (0.6, -10), (0.7, 5), (POP, 0), (STOP, 0), (DOWN, -5), (FLIP, -4), (SEAT, 8), (SEAT + 0.12, -5), (SEAT + 0.24, 0), (duration, 0))
    nod = Curve((0, 0), (0.3, 8), (GRAB, 0), (0.92, 0), (1.06, -2), (TOSS - 0.05, 4), (TOSS + 0.1, 0), (SEAT + 0.14, 0), (6.34, 6), (duration, 0))
    # Auf dem Finger kippelt er, kurz vor dem Nachschubsen am meisten
    wobble = Curve((0, 0), (CATCH, 0), (CATCH + 0.15, 6), (2.3, 3), (2.7, 6), (SLAPS[0], 13), (SLAPS[0] + 0.12, 6), (SLAPS[1], 7), (SLAPS[1] + 0.15, 2.5), (DROP - 0.1, 2.5), (DROP + 0.05, 0), (duration, 0))
    # Fingerspitze: über dem Kopf fangen, balancieren, zum Schubsen vor die Brust, stolz hochrecken
    tip_x = Curve((0, 0.2), (CATCH, 0.2), (2.1, 0.27), (2.4, 0.16), (2.7, 0.27), (3.0, 0.25), (3.66, 0.26), (3.95, 0.27), (4.3, 0.22), (DROP, 0.2), (duration, 0.2))
    tip_y = Curve((0, 1.95), (CATCH, 1.99), (CATCH + 0.12, 1.87), (2.15, 1.98), (2.7, 1.97), (3.0, 1.86), (SLAPS[0], 1.85), (SLAPS[1] + 0.05, 1.84), (3.62, 1.86), (3.92, 2.08), (4.3, 2.05), (4.5, 1.96), (DROP, 2.03), (duration, 2.03))
    tip_z = Curve((0, -0.08), (CATCH, -0.08), (2.3, -0.14), (2.7, -0.1), (3.0, -0.32), (3.6, -0.34), (3.92, -0.08), (duration, -0.06))
    # Körper: Hüfte, Knie, Rumpf
    knees = Curve((0, 0), (0.3, -0.03), (GRAB, -0.05), (0.56, -0.03), (POP - 0.04, -0.11), (POP + 0.1, 0.0), (0.98, -0.02), (1.24, -0.13), (TOSS, 0.0), (1.6, -0.01), (CATCH, -0.02), (CATCH + 0.14, -0.12), (2.2, -0.03), (2.45, -0.06), (2.7, -0.02), (3.0, -0.08),
                  (SLAPS[0], -0.05), (SLAPS[0] + 0.12, -0.08), (SLAPS[1], -0.05), (3.64, -0.14), (3.92, 0.0), (4.15, -0.03), (4.4, 0.0), (4.52, -0.07), (DROP, 0.0), (HOLD, -0.01), (STOP, -0.06), (DOWN - 0.08, -0.02), (DOWN + 0.07, -0.13), (5.5, -0.02),
                  (FLIP - 0.02, -0.1), (FLIP + 0.12, 0.0), (SEAT, -0.01), (SEAT + 0.1, -0.08), (6.3, -0.02), (duration, 0))
    lean = Curve((0, 0), (0.35, 4), (POP - 0.05, 9), (POP + 0.12, -6), (1.0, 0), (1.24, 5), (TOSS + 0.05, -4), (CATCH + 0.12, 3), (2.4, -3), (2.9, 3), (3.5, 3), (3.64, 7), (3.92, -5), (4.4, -3), (HOLD, -2), (DOWN, 4), (5.6, 2), (FLIP + 0.1, -4), (SEAT + 0.08, 5), (6.3, 1), (duration, 0))
    sway = Curve((0, 0), (GRAB, 0), (0.48, -3), (0.6, 4), (0.72, 0), (CATCH, 0), (2.1, -4), (2.42, 4), (2.75, -5), (3.05, 4), (3.5, 2), (3.92, -6), (4.3, -3), (DROP, 0), (DOWN, 0), (5.55, 4), (FLIP + 0.1, 0), (duration, 0))
    twist = Curve((0, 0), (0.95, 0), (1.24, 8), (TOSS + 0.1, -10), (CATCH, 0), (2.9, 0), (SLAPS[0] - 0.12, 12), (SLAPS[0] + 0.06, -8), (SLAPS[1] - 0.12, 14), (SLAPS[1] + 0.08, -12), (3.9, 0), (DOWN, 0), (FLIP - 0.03, 12), (FLIP + 0.14, -12), (6.2, 0), (duration, 0))
    side = Curve((0, 0), (CATCH, 0), (2.1, 0.05), (2.42, -0.04), (2.75, 0.06), (3.05, -0.03), (3.92, 0.06), (4.3, 0.03), (DROP, 0), (duration, 0))

    def tip(t):
        return [tip_x(t), tip_y(t), tip_z(t)]

    def angles(t):
        """Kopf: Nicken, Drehen, Neigen"""
        if t >= STOP:
            yaw = flip(t)
        elif t >= TOSS - 0.14:
            yaw = spinning(t)
        else:
            yaw = wind(t)
        # Die Achse kippelt langsamer als der Kopf dreht
        a = math.radians(yaw) - 2 * math.pi * 0.9 * (t - CATCH)
        return [nod(t) + wobble(t) * math.cos(a), yaw, tilt(t) + wobble(t) * math.sin(a)]

    def on_finger(t):
        return plus(tip(t), apply(turn(*angles(t)), [0, BOTTOM, 0]))

    def held(t):
        return [0, lift(t), -0.02 * smooth(POP, POP + 0.15, t) * (1 - smooth(DOWN - 0.15, DOWN, t))]

    def centre(t):
        if t <= TOSS:
            return held(t)
        if t < CATCH:
            return flight(held(TOSS), on_finger(CATCH), TOSS, CATCH, t)
        if t <= DROP:
            return on_finger(t)
        if t < HOLD:
            return flight(on_finger(DROP), held(HOLD), DROP, HOLD, t)
        return held(t)

    def grip(s, t):
        """Hand seitlich am Kopf: auf dem Hals weiter oben, über dem Körper weiter unten, der Arm reicht nicht höher"""
        c = held(t)
        low = 0.05 - 0.14 * smooth(HEAD, 2.05, c[1])
        if t > DOWN: # die Hände hüpfen nicht mit
            # und sinken, solange Haare und Bart über sie hinwegfliegen
            c, low = [0, HEAD, 0], 0.05 - 0.17 * smooth(FLIP - 0.04, FLIP + 0.1, t) * (1 - smooth(SEAT - 0.08, SEAT + 0.04, t))
        # beim Loslassen sofort nach unten weg, die rechte Hand kommt auch von unten zurück: Ein Bart fliegt dort vorbei
        low -= 0.2 * smooth(TOSS - 0.03, TOSS + 0.06, t) * (t < CATCH)
        if s > 0 and t > CATCH:
            low -= 0.2 * (1 - smooth(STOP - 0.04, STOP + 0.08, t))
        # Hände vor den Zöpfen: am verkehrten Kopf sind die auf der anderen Seite
        ahead = -0.15 + 0.27 * (t > CATCH) * (1 - smooth(FLIP + 0.04, SEAT - 0.06, t))
        a = math.radians(wind(t) if t < TOSS else flip(t) - back if DOWN < t < FLIP + 0.06 else 0.0) # drehen mit
        # Hände auf beim Schwungholen (die Ecken stehen weiter vor) und beim Loslassen
        wide = SIDE + 0.04 * abs(math.sin(a)) + 0.14 * smooth(TOSS - 0.08, TOSS + 0.03, t) * (t < CATCH)
        if HOLD - 0.1 < t < STOP: # dreht noch zwischen den Händen: Platz für die Ecken
            b = math.radians(spinning(t))
            wide = max(wide, 0.09 + 0.26 * abs(math.cos(b)) + 0.24 * abs(math.sin(b)))
        return arm(s, [c[0] + s * wide * math.cos(a) + ahead * math.sin(a), c[1] + low, c[2] + ahead * math.cos(a) - s * wide * math.sin(a)])

    REST = [0.0, 5.0, 0.0]
    # linke Hand am kreiselnden Kopf: ausholen, an seiner linken Seite nach vorn streichen, ausschwingen
    slap = [Curve(*[(t + d, v) for t in SLAPS for d, v in keys]) for keys in (
        ((-0.15, -0.62), (0.0, -0.25), (0.09, -0.23)), ((-0.15, 1.66), (0.0, 1.82), (0.09, 1.84)), ((-0.15, -0.08), (0.0, -0.32), (0.09, -0.52)))]

    def chain(t, steps):
        """Von Haltung zu Haltung überblenden: (von, bis, Haltung(t)), die erste gilt von Anfang an"""
        out = steps[0][2](t)
        for start, end, pose_at in steps[1:]:
            if t > start:
                out = lerp(out, pose_at(t), smooth(start, end, t))
        return out

    def balance(t):
        return [16 + 10 * math.sin(2 * math.pi * 1.2 * t), 92 + 12 * math.sin(2 * math.pi * 1.7 * t + 1), 0.0]

    def right(t):
        return chain(t, [(0, 0, lambda t: REST), (0.02, GRAB, lambda t: grip(1, max(t, GRAB))), (TOSS + 0.11, TOSS + 0.32, lambda t: arm(1, plus(tip(max(t, CATCH - 0.1)), [0, -FINGER, 0]))),
                         (DROP + 0.08, HOLD + 0.13, lambda t: grip(1, max(t, HOLD))), (SEAT + 0.14, 6.52, lambda t: REST)])

    def left(t):
        return chain(t, [(0, 0, lambda t: REST), (0.02, GRAB, lambda t: grip(-1, max(t, GRAB))), (TOSS + 0.02, TOSS + 0.3, balance),
                         (SLAPS[0] - 0.36, SLAPS[0] - 0.12, lambda t: arm(-1, [c(t) for c in slap])), (SLAPS[1] + 0.09, SLAPS[1] + 0.36, lambda t: [150.0, 34.0, 0.0]),
                         (4.35, HOLD, lambda t: grip(-1, max(t, HOLD))), (SEAT + 0.14, 6.52, lambda t: REST)])

    def pose(t):
        out = stehen([side(t), knees(t), 0.1 * lean(t) / 57], [lean(t), twist(t), sway(t)])
        out["head"] = angles(t)
        out["head_at"] = centre(t)
        out["arm_l"], out["arm_r"] = left(t), right(t)
        return out

    sounds = [[POP, "plopp", -6, 1.0], [TOSS - 0.03, "wusch", -12, 1.0], [CATCH, "landung", -20, 1.8], [SLAPS[0] - 0.03, "wusch", -11, 1.15], [SLAPS[1] - 0.03, "wusch", -9, 1.35],
              [HOLD, "landung", -16, 1.6], [DOWN - 0.02, "plopp", -8, 0.75], [FLIP - 0.02, "wusch", -11, 1.0], [SEAT - 0.01, "plopp", -8, 1.0]]
    # Vorschaubild: hochgereckt, Gesicht zur Kamera (steht 21 Grad links von der Figur)
    thumb = min((t / 200 for t in range(790, 890)), key=lambda t: abs((spinning(t) - 21 + 180) % 360 - 180))
    return {"duration": duration, "thumb": round(thumb / duration, 4), "sounds": sounds}, pose, None
