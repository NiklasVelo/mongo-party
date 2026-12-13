#!/usr/bin/env python3
"""Macht aus einer MIDI-Datei einen Track für Klavier-Hero (Ordner in assets/klavier).

  tools/klavier_aus_midi.py lied.mid --liste                     Spuren ansehen
  tools/klavier_aus_midi.py lied.mid mein_lied --ton             Noten + Klavierton aus der MIDI-Datei
  tools/klavier_aus_midi.py lied.mid mein_lied --musik lied.mp3  Noten + eigene Aufnahme

Optionen:
  --spur N            Melodie aus Spur N (siehe --liste); sonst immer der höchste Ton aller Spuren
  --schwierigkeit S   leicht, mittel (Standard) oder schwer: wie dicht die Noten kommen dürfen
  --titel, --komponist, --lizenz, --quelle   kommen in die Notendatei
  --versatz SEK       Aufnahme später (positiv) oder früher (negativ) starten als die MIDI-Datei

Braucht nur Python; --ton zusätzlich ffmpeg. Anleitung: docs/klavier.md
"""
import argparse
import array
import bisect
import json
import math
import pathlib
import random
import re
import shutil
import struct
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "assets/klavier"
R = 44100
LANES = 4
## Mindestabstand zweier Anschläge in Sekunden
MIN_GAP = {"leicht": 0.38, "mittel": 0.2, "schwer": 0.13}


## Ab dieser Tondauer (Sekunden) ist eine Note zu halten; der letzte Rest davon fällt weg, damit
## man vor der nächsten Note Zeit zum Loslassen hat.
MIN_HOLD = {"leicht": 0.7, "mittel": 0.6, "schwer": 0.5}
HOLD_CUT = 0.15
## So lange (Sekunden) kommen am Anfang nur Viertel, danach auch Achtel.
EASY_TIME = 20.0


# --- Töne auf die vier Tasten verteilen ---------------------------------------------

def thin(notes, min_gap):
    """notes: [(Sekunde, Beat, Tonhöhe, Dauer)] nach Zeit. Zu dichte Töne fallen weg, betonte bleiben."""
    def strength(beat):
        near = lambda step: abs(beat / step - round(beat / step)) * step < 0.04
        return 2 if near(1) else 1 if near(0.5) else 0
    kept = []
    for note in notes:
        if not kept or note[0] - kept[-1][0] >= min_gap - 0.002:
            kept.append(note)
        elif strength(note[1]) > strength(kept[-1][1]) and \
                (len(kept) < 2 or note[0] - kept[-2][0] >= min_gap - 0.002):
            kept[-1] = note
    return kept


def lanes(notes):
    """Höherer Ton = weiter rechts, gemessen an den Tönen kurz davor und danach. [[Sekunde, Taste 1..4]]"""
    out, last_pitch, last_lane = [], None, None
    for i, (time, _beat, pitch, _dur) in enumerate(notes):
        around = sorted({n[2] for n in notes[max(0, i - 5):i + 6]})
        rank = around.index(pitch)
        if len(around) >= LANES:
            lane = round(rank * (LANES - 1) / (len(around) - 1))
        else:
            lane = (LANES - len(around)) // 2 + rank
        if pitch == last_pitch:
            lane = last_lane
        elif last_lane is not None and (lane - last_lane) * (pitch - last_pitch) <= 0:
            lane = last_lane + (1 if pitch > last_pitch else -1)
            if not 0 <= lane < LANES: # am Rand: etwas zurück, damit es eine andere Taste ist
                lane = 1 if lane < 0 else LANES - 2
        out.append([round(time, 3), lane + 1])
        last_pitch, last_lane = pitch, lane
    return out


def near_beat(beat, step):
    return abs(beat / step - round(beat / step)) * step < 0.04


def get_harder(notes, quarter, every_note=False):
    """Die ersten EASY_TIME Sekunden nur Viertel, danach Achtel (every_note: danach alle Noten).
    quarter: so viele Beats sind ein Viertel."""
    if sum(near_beat(n[1], quarter / 4) for n in notes) < 0.8 * len(notes):
        print("Nicht genau im Takt eingespielt: Der leichte Anfang (nur Viertel) entfällt.")
        return notes
    kept = [n for n in notes if (every_note and n[0] >= EASY_TIME)
            or near_beat(n[1], quarter if n[0] < EASY_TIME else quarter / 2)]
    return kept if len(kept) >= 10 else notes


def make_chart(notes, level, double_step=1.0, min_gap=None, quarter=1.0, every_note=False):
    """Aus Tönen [(Sekunde, Beat, Tonhöhe, Dauer)] die Noten eines Stücks: [[Sekunde, Taste]] oder
    [[Sekunde, Taste, Haltedauer]]. Es wird immer schwerer (get_harder). Lange Töne sind zu halten; im
    letzten Viertel des Stücks kommt alle double_step Beats ein Doppelgriff."""
    notes = thin(get_harder(notes, quarter, every_note), min_gap or MIN_GAP[level])
    chart = lanes(notes)
    start, end = notes[0][0], notes[-1][0]
    doubles = []
    for i, (time, beat, _pitch, dur) in enumerate(notes):
        following = notes[i + 1][0] - time if i + 1 < len(notes) else dur
        hold = round(min(dur, following) - HOLD_CUT, 3)
        if min(dur, following) >= MIN_HOLD[level] - 0.002:
            chart[i].append(hold)
        if time >= start + 0.75 * (end - start) and near_beat(beat, double_step):
            # Zwei Tasten weiter, also eine mit jeder Hand: D+J oder F+K
            partner = chart[i][1] + (2 if chart[i][1] <= 2 else -2)
            doubles.append([chart[i][0], partner] + chart[i][2:])
    return sorted(chart + doubles)


# --- Klavierton -----------------------------------------------------------------------

_cache = {}


def piano_tone(pitch, seconds):
    """Ein Klavierton aus Teiltönen: hohe klingen schneller ab, Bässe länger."""
    n = int(R * seconds)
    old = _cache.get(pitch)
    if old is not None and len(old) >= n:
        return old
    f0 = 440.0 * 2 ** ((pitch - 69) / 12)
    decay = 2.4 * 2 ** ((60 - pitch) / 24)
    buf = [0.0] * n
    for k in range(1, 13):
        f = f0 * k * math.sqrt(1 + 0.0004 * k * k)
        if f > 9000:
            break
        amp = abs(math.sin(math.pi * k / 7.3)) / k ** 1.15
        tau = decay / (1 + 0.35 * (k - 1))
        for detune in (-0.0004, 0.0005): # zwei Saiten: leichte Schwebung
            # Drehung als Rekursion ist viel schneller als sin() und exp() je Wert
            step = complex(math.cos(2 * math.pi * f * (1 + detune) / R),
                           math.sin(2 * math.pi * f * (1 + detune) / R)) * math.exp(-1 / (tau * R))
            z = complex(amp / 2, 0)
            for i in range(n):
                buf[i] += z.imag
                z *= step
    rnd = random.Random(pitch) # Hammeranschlag
    for i in range(min(n, int(R * 0.03))):
        buf[i] += rnd.uniform(-1, 1) * 0.12 * math.exp(-i / (R * 0.006))
    for i in range(min(n, 66)):
        buf[i] *= i / 66
    _cache[pitch] = buf
    return buf


def render(notes, total):
    """notes: [(Sekunde, Dauer, Tonhöhe, Stärke 0..1)] -> Samples"""
    out = [0.0] * int(R * total)
    release = int(R * 0.14)
    longest = {}
    for _t, dur, pitch, _v in notes:
        longest[pitch] = max(longest.get(pitch, 0), min(dur, 4.0) + 0.15)
    for time, dur, pitch, vel in notes:
        tone = piano_tone(pitch, longest[pitch])
        start, hold = int(time * R), int(min(dur, 4.0) * R)
        end = min(hold + release, len(tone), len(out) - start)
        hold = min(hold, end)
        out[start:start + hold] = [a + vel * b for a, b in zip(out[start:start + hold], tone)]
        for i in range(hold, end): # Taste losgelassen: Dämpfer
            out[start + i] += vel * tone[i] * (1 - (i - hold) / release)
    return out


def write_audio(path, samples, gain):
    pcm = array.array("h", [max(-32767, min(32767, int(x * gain))) for x in samples]).tobytes()
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        sys.exit("ffmpeg fehlt (wird nur für den Ton gebraucht).")
    subprocess.run([ffmpeg, "-v", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", "-",
                    "-af", "aecho=0.9:0.9:29|53|83:0.16|0.12|0.09", "-ac", "2", "-map_metadata", "-1",
                    "-c:a", "libvorbis", "-q:a", "4", str(path)], input=pcm, check=True)


def write_track(track_id, meta, chart, melody=None, backing=None, musik=None, versatz=0.0, only_notes=False):
    """Schreibt assets/klavier/<track_id>. melody/backing: [(Sekunde, Dauer, Tonhöhe, Stärke)]
    only_notes: die vorhandene Aufnahme bleibt, nur die Noten werden neu geschrieben."""
    folder = FOLDER / track_id
    folder.mkdir(parents=True, exist_ok=True)
    data = dict(meta)
    if only_notes:
        old = json.loads((folder / "noten.json").read_text(encoding="utf-8"))
        data.update({key: old[key] for key in ("melodie", "musik") if key in old})
        versatz = old.get("versatz", versatz)
    elif musik is not None:
        data["musik"] = "musik" + musik.suffix.lower()
        shutil.copyfile(musik, folder / data["musik"])
    else:
        total = max(t + d for t, d, _p, _v in melody + backing) + 1.5
        voices = {"melodie": render(melody, total)}
        # Ohne Begleitung gibt es nichts, was bei einem Fehler weiterspielen könnte.
        if backing:
            voices["musik"] = render(backing, total)
            peak = max(abs(a + b) for a, b in zip(*voices.values()))
        else:
            voices = {"musik": voices["melodie"]}
            peak = max(map(abs, voices["musik"]))
        for name, samples in voices.items():
            data[name] = name + ".ogg"
            write_audio(folder / data[name], samples, 0.75 * 32767 / peak)
    data["versatz"] = versatz
    head = json.dumps(data, ensure_ascii=False, indent="\t")[:-2]
    rows = [json.dumps(chart[i:i + 8])[1:-1] for i in range(0, len(chart), 8)]
    (folder / "noten.json").write_text(head + ',\n\t"noten": [\n\t\t' + ",\n\t\t".join(rows) + "\n\t]\n}\n",
                                       encoding="utf-8")
    print(f"{folder.relative_to(ROOT)}: {len(chart)} Noten, {max(n[0] for n in chart):.0f} s")


# --- MIDI lesen -------------------------------------------------------------------------

def read_midi(data):
    """(Spuren als [(Name, [(Tick, Dauer, Tonhöhe, Stärke, Kanal)])], Ticks pro Beat, [(Tick, µs pro Beat)])"""
    if data[:4] != b"MThd":
        raise ValueError("keine MIDI-Datei")
    length, _fmt, count, division = struct.unpack(">IHHH", data[4:14])
    if division & 0x8000 or division == 0:
        raise ValueError("MIDI mit SMPTE-Zeit wird nicht unterstützt")
    pos, tracks, tempos = 8 + length, [], []
    while len(tracks) < count and pos + 8 <= len(data):
        kind, size = data[pos:pos + 4], struct.unpack(">I", data[pos + 4:pos + 8])[0]
        body = data[pos + 8:pos + 8 + size]
        pos += 8 + size
        if kind == b"MTrk":
            tracks.append(_read_track(body, tempos))
    return tracks, division, sorted(tempos) or [(0, 500000)]


def _read_track(body, tempos):
    pos, tick, status, name, open_notes, notes = 0, 0, 0, "", {}, []

    def varlen():
        nonlocal pos
        value = 0
        while True:
            byte = body[pos]
            pos += 1
            value = value << 7 | byte & 0x7F
            if byte < 0x80:
                return value

    while pos < len(body):
        tick += varlen()
        if body[pos] >= 0x80:
            status = body[pos]
            pos += 1
        if status == 0xFF:
            kind = body[pos]
            pos += 1
            size = varlen()
            payload = body[pos:pos + size]
            pos += size
            if kind == 0x51 and size == 3:
                tempos.append((tick, max(1, int.from_bytes(payload, "big"))))
            elif kind == 0x03 and not name:
                name = payload.decode("utf-8", "replace")
            elif kind == 0x2F:
                break
        elif status in (0xF0, 0xF7):
            pos += varlen() # SysEx
        elif status >= 0x80:
            kind, channel = status & 0xF0, status & 0x0F
            a = body[pos]
            b = 0 if kind in (0xC0, 0xD0) else body[pos + 1]
            pos += 1 if kind in (0xC0, 0xD0) else 2
            if kind in (0x80, 0x90):
                started = open_notes.pop((channel, a), None)
                if started:
                    notes.append((started[0], max(1, tick - started[0]), a, started[1], channel))
                if kind == 0x90 and b > 0:
                    open_notes[(channel, a)] = (tick, b / 127)
        else:
            raise ValueError("MIDI-Datei ist beschädigt")
    return name, sorted(notes)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("midi", type=pathlib.Path)
    parser.add_argument("ordner", nargs="?", help="Name des neuen Ordners in assets/klavier (a-z, 0-9, _)")
    parser.add_argument("--liste", action="store_true")
    parser.add_argument("--spur", type=int)
    parser.add_argument("--ton", action="store_true")
    parser.add_argument("--musik", type=pathlib.Path)
    parser.add_argument("--schwierigkeit", choices=MIN_GAP, default="mittel")
    parser.add_argument("--versatz", type=float, default=0.0)
    parser.add_argument("--titel")
    for key in ("komponist", "lizenz", "quelle"):
        parser.add_argument("--" + key, default="")
    args = parser.parse_args()
    try:
        tracks, division, tempos = read_midi(args.midi.read_bytes())
    except (IndexError, struct.error):
        sys.exit(f"{args.midi}: MIDI-Datei ist beschädigt")
    except (OSError, ValueError) as e:
        sys.exit(f"{args.midi}: {e}")
    if args.liste or not args.ordner:
        for i, (name, notes) in enumerate(tracks):
            drums = " (Schlagzeug)" if notes and all(n[4] == 9 for n in notes) else ""
            print(f"Spur {i}: {len(notes):4} Noten  {name}{drums}")
        return
    if not re.fullmatch(r"[a-z0-9_]{1,32}", args.ordner):
        sys.exit("Ordnername: nur a-z, 0-9 und _, höchstens 32 Zeichen")
    if args.ton == bool(args.musik):
        sys.exit("Entweder --ton (Klavierton erzeugen) oder --musik DATEI (eigene Aufnahme) angeben.")
    if args.musik and (args.musik.suffix.lower() not in (".ogg", ".mp3", ".wav") or not args.musik.is_file()):
        sys.exit("--musik muss eine OGG-, MP3- oder WAV-Datei sein")
    if args.spur is not None and not 0 <= args.spur < len(tracks):
        sys.exit("Diese Spur gibt es nicht (siehe --liste)")

    # Ticks -> Sekunden (Tempowechsel mitgerechnet)
    marks, seconds, last_tick, last_tempo = [], 0.0, 0, 500000
    for tick, tempo in tempos:
        seconds += (tick - last_tick) * last_tempo / division / 1e6
        marks.append((tick, seconds, tempo))
        last_tick, last_tempo = tick, tempo
    if marks[0][0] > 0:
        marks.insert(0, (0, 0.0, 500000))
    starts = [m[0] for m in marks]

    def to_sec(tick):
        base, sec, tempo = marks[bisect.bisect_right(starts, tick) - 1]
        return sec + (tick - base) * tempo / division / 1e6

    every = sorted((n + (i,) for i, (_name, notes) in enumerate(tracks) for n in notes if n[4] != 9),
                   key=lambda n: (n[0], -n[2]))
    pool = [n for n in every if n[5] == args.spur] if args.spur is not None else every
    melody = []
    for note in pool: # gleichzeitig oder fast gleichzeitig: nur der höchste Ton
        if melody and note[0] - melody[-1][0] < division / 16:
            continue
        melody.append(note)
    if len(melody) < 10:
        sys.exit("Zu wenig Noten für einen Track (siehe --liste und --spur).")
    chart = make_chart([(to_sec(n[0]), n[0] / division, n[2], to_sec(n[0] + n[1]) - to_sec(n[0])) for n in melody],
                       args.schwierigkeit)
    chosen = set(melody)
    sound = lambda notes: [(to_sec(t), to_sec(t + d) - to_sec(t), p, 0.3 + 0.7 * v) for t, d, p, v, _c, _i in notes]
    meta = {"titel": args.titel or args.ordner.replace("_", " ").title(), "komponist": args.komponist,
            "lizenz": args.lizenz, "quelle": args.quelle, "schwierigkeit": args.schwierigkeit}
    write_track(args.ordner, meta, chart, sound(melody), sound([n for n in every if n not in chosen]),
                args.musik, args.versatz)
    print("Jetzt prüfen: python3 tools/klavier_pruefen.py")


if __name__ == "__main__":
    main()
