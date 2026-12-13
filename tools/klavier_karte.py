#!/usr/bin/env python3
"""Baut aus einer Melodie die Noten eines Klavier-Hero-Stücks, mit gleitend steigender Schwierigkeit.

Wird von tools/klavier_karten_neu.py benutzt (kein eigener Aufruf). Gegenüber make_chart() in
klavier_aus_midi.py gilt:

- Die Dichte steigt gleichmäßig von einem ruhigen Anfang bis zu einem Höhepunkt kurz vor dem Ende
  (Kurve je Schwierigkeit in KURVE), statt in zwei Stufen (20 s Viertel, danach alles).
- Gespielt wird immer ein festes Raster (Halbe, Viertel, Achtel, Sechzehntel): Je Abschnitt das
  feinste Raster, dessen Dichte noch unter der Kurve liegt. So bleibt der Rhythmus der Musik
  erhalten und fällt nie ungleichmäßig aus.
- Die Tasten folgen der Tonhöhe (hoch = rechts), Sprünge in der Melodie bleiben Sprünge, Tonschritte
  bleiben Nachbartasten, und es wird nie ein Ton auf dieselbe Taste gelegt wie der davor,
  wenn er höher oder tiefer liegt.
- Doppelgriffe (D+J oder F+K) nur im Schlussabschnitt, auf den Zählzeiten, und nur, wo es nicht zu dicht ist.
"""
import sys

sys.dont_write_bytecode = True

LANES = 4
## Notendichte (Noten pro Sekunde) am Anfang und am Höhepunkt, danach bleibt sie
KURVE = {"leicht": (1.5, 3.4), "mittel": (1.8, 4.8), "schwer": (2.0, 6.0)}
## Mindestabstand zweier Anschläge in Sekunden
MIN_GAP = {"leicht": 0.38, "mittel": 0.2, "schwer": 0.15}
MIN_HOLD = {"leicht": 0.7, "mittel": 0.6, "schwer": 0.5}
HOLD_CUT = 0.15
## Die ersten EASY_TIME Sekunden: höchstens so dicht (Regel aus tools/klavier_test.gd, _test_tracks)
EASY_TIME = 20.0
EASY_GAP = 0.385
## Ab wann (Anteil der Stücklänge) der Höhepunkt erreicht ist und ab wann Doppelgriffe kommen
PEAK_AT = 0.9
DOUBLES_FROM = 0.78
## Wie viele Noten ein Abschnitt über den Vorrat hinaus bekommen darf
SLACK = 1.5
## So viele Noten darf der Vorrat höchstens anwachsen (sonst käme nach einer Pause ein Ansturm)
MAX_SAVED = 8.0


def on_grid(beat, step):
    return abs(beat / step - round(beat / step)) * step < 0.03


def target(progress, level):
    """Soll-Dichte (Noten pro Sekunde) bei Fortschritt 0..1"""
    low, high = KURVE[level]
    ramp = min(1.0, progress / PEAK_AT)
    return low + (high - low) * ramp ** 1.35


def pick_notes(notes, quarter, level, clock_span, window_beats):
    """notes: [(Sekunde, Beat, Tonhöhe, Dauer)] nach Zeit. quarter: so viele Beats sind ein Viertel.
    Teilt in Abschnitte von window_beats Beats. Je Abschnitt gilt das feinste Raster, das in den
    Notenvorrat passt: Der Vorrat wächst mit der Kurve, was ein Abschnitt nicht braucht, bleibt für
    den nächsten. So liegt die Dichte im Mittel genau auf der Kurve, obwohl die Raster nur
    in Zweierschritten fein werden."""
    start, end = notes[0][0], notes[-1][0]
    span = max(end - start, 1e-6)
    steps = [quarter * 2, quarter, quarter / 2, quarter / 4]
    kept = []
    budget = 0.0
    index = 0
    while index < len(notes):
        w_beat = (notes[index][1] // window_beats) * window_beats
        group = []
        while index < len(notes) and notes[index][1] < w_beat + window_beats - 1e-6:
            group.append(notes[index])
            index += 1
        seconds = clock_span(w_beat, w_beat + window_beats)
        progress = (group[0][0] - start) / span
        budget += target(progress, level) * seconds
        choice = None
        for step in reversed(steps): # vom feinsten zum gröbsten
            chosen = [n for n in group if on_grid(n[1], step)]
            if chosen and len(chosen) <= budget + SLACK:
                choice = chosen
                break
        if choice is None: # selbst das gröbste Raster ist zu dicht, oder nichts liegt darauf
            for step in steps:
                chosen = [n for n in group if on_grid(n[1], step)]
                if chosen:
                    choice = chosen
                    break
            else:
                choice = group[:1]
        budget = max(-1.0, min(budget - len(choice), MAX_SAVED))
        kept += choice
    return kept


def thin(notes, min_gap, easy_until=0.0):
    """Zu dichte Anschläge fallen weg (bei Streit gewinnt die viel längere Note, sonst die frühere): mindestens min_gap Sekunden Abstand, in den ersten easy_until
    Sekunden (nach dem Beginn) mindestens EASY_GAP."""
    kept = []
    for note in notes:
        gap = EASY_GAP if note[0] < easy_until else min_gap
        if not kept or note[0] - kept[-1][0] >= gap - 0.002:
            kept.append(note)
        elif note[3] >= 2 * kept[-1][3] and (len(kept) < 2 or note[0] - kept[-2][0] >= gap - 0.002):
            kept[-1] = note # die viel längere Note gewinnt (sie trägt die Melodie)
    return kept


def assign_lanes(notes):
    """Tonhöhe -> Taste 0..3. Wunschtaste ist der Rang des Tons unter den Tönen der Umgebung; dann sucht
    ein Durchlauf über alle Töne (Viterbi) die Tastenfolge mit den geringsten Strafen: Richtung wie in der
    Melodie (höher = weiter rechts), gleicher Ton = gleiche Taste, anderer Ton = andere Taste, Tonschritte
    bleiben Nachbartasten, große Sprünge dürfen springen."""
    wish = []
    for i, (_time, _beat, pitch, _dur) in enumerate(notes):
        around = sorted({n[2] for n in notes[max(0, i - 6):i + 7]})
        rank = around.index(pitch)
        if len(around) >= LANES:
            wish.append(rank * (LANES - 1) / (len(around) - 1))
        else:
            wish.append((LANES - len(around)) / 2 + rank)

    def move(interval, step):
        """Strafe für einen Tastenwechsel um step bei Tonschritt interval (Halbtöne)"""
        if interval == 0:
            return 0 if step == 0 else 6
        if step == 0:
            return 5
        if step * interval < 0:
            return 8
        reach = 1 if abs(interval) <= 2 else 2 if abs(interval) <= 6 else 3
        return 2 * max(0, abs(step) - reach)

    cost = [[(wish[0] - lane) ** 2 for lane in range(LANES)]]
    back = []
    for i in range(1, len(notes)):
        interval = notes[i][2] - notes[i - 1][2]
        row, ptr = [], []
        for lane in range(LANES):
            best = min(range(LANES), key=lambda prev: cost[-1][prev] + move(interval, lane - prev))
            row.append(cost[-1][best] + move(interval, lane - best) + (wish[i] - lane) ** 2)
            ptr.append(best)
        cost.append(row)
        back.append(ptr)
    lane = min(range(LANES), key=lambda k: cost[-1][k])
    out = [lane]
    for ptr in reversed(back):
        lane = ptr[lane]
        out.append(lane)
    return out[::-1]


def make_chart(notes, level, quarter, clock_span, window_beats, double_step=1.0, min_gap=None, full=()):
    """notes: [(Sekunde, Beat, Tonhöhe, Dauer)] -> [[Sekunde, Taste 1..4(, Haltedauer)]]
    full: [(Beat von, Beat bis)]: dort kommt jede Note der Melodie dran (für ein Kennmotiv), soweit der
    Mindestabstand es zulässt."""
    picked = pick_notes(notes, quarter, level, clock_span, window_beats)
    notes = thin(sorted(set(picked) | {n for n in notes if any(lo - 1e-6 <= n[1] <= hi + 1e-6 for lo, hi in full)}),
                 min_gap or MIN_GAP[level], EASY_TIME)
    lanes = assign_lanes(notes)
    start, end = notes[0][0], notes[-1][0]
    chart, doubles = [], []
    for i, (time, beat, _pitch, dur) in enumerate(notes):
        following = notes[i + 1][0] - time if i + 1 < len(notes) else dur
        row = [round(time, 3), lanes[i] + 1]
        hold = min(dur, following)
        if hold >= MIN_HOLD[level] - 0.002:
            row.append(round(hold - HOLD_CUT, 3))
        chart.append(row)
        gap_before = time - notes[i - 1][0] if i else 9
        gap_after = following if i + 1 < len(notes) else 9
        if time >= start + DOUBLES_FROM * (end - start) and on_grid(beat, double_step * quarter) \
                and gap_before >= 0.22 and gap_after >= 0.22:
            partner = row[1] + (2 if row[1] <= 2 else -2)
            doubles.append([row[0], partner] + row[2:])
    return sorted(chart + doubles)
