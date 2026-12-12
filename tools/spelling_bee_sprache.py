#!/usr/bin/env python3
"""Erzeugt die Sprachausgabe von Spelling Bee: assets/woerter/spelling_bee.bin.

Jedes Wort aus assets/woerter/spelling_bee.txt wird mit der deutschen Piper-Stimme
„thorsten“ (CC0, https://github.com/rhasspy/piper) gesprochen, als Ogg Vorbis gepackt und in EINE
Datei geschrieben (Aufbau siehe minigames/spelling_bee/word_audio.gd). Neue Wörter in der Liste =
Skript neu laufen lassen; bereits vorhandene Wörter bleiben unverändert (--neu sprach alles neu).

Nur zum Erzeugen nötig, nicht zum Spielen:
  python3 -m venv V && V/bin/pip install piper-tts soundfile
  Stimme: de_DE-thorsten-medium.onnx und .onnx.json von
          https://huggingface.co/rhasspy/piper-voices/tree/main/de/de_DE/thorsten/medium
  V/bin/python tools/spelling_bee_sprache.py --stimme PFAD/de_DE-thorsten-medium.onnx

  --pruefen   nur prüfen, dass jedes Wort der Liste in der Datei steht (braucht kein Piper).
"""
import argparse
import io
import pathlib
import struct
import zlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIST = ROOT / "assets/woerter/spelling_bee.txt"
PACK = ROOT / "assets/woerter/spelling_bee.bin"
MAGIC = b"SBW1"
# Sprechtempo (über 1 = langsamer) und Qualität (Vorbis, 0 bis 1; höher = kleiner)
LENGTH_SCALE = 1.15
COMPRESSION = 0.9
# 16 kHz reichen für Sprache und halbieren die Größe
SAMPLE_RATE = 16000
MAX_SECONDS = 4.0


def words():
    result = []
    for line in LIST.read_text(encoding="utf-8").split("\n"):
        line = line.strip()
        if line and not line.startswith("#") and not line.startswith("["):
            result.append(line)
    return result


def read_pack(path):
    """Wort -> Ogg-Bytes. Gegenstück zu minigames/spelling_bee/word_audio.gd."""
    data = zlib.decompress(path.read_bytes())
    if data[:4] != MAGIC:
        raise ValueError("falsche Kennung")
    count = struct.unpack_from("<I", data, 4)[0]
    pos, entries = 8, []
    for _ in range(count):
        name_len = struct.unpack_from("<H", data, pos)[0]
        name = data[pos + 2:pos + 2 + name_len].decode("utf-8")
        size = struct.unpack_from("<I", data, pos + 2 + name_len)[0]
        entries.append((name, size))
        pos += 6 + name_len
    result = {}
    for name, size in entries:
        result[name] = data[pos:pos + size]
        pos += size
    return result


def write_pack(path, clips):
    head = bytearray(MAGIC + struct.pack("<I", len(clips)))
    body = bytearray()
    for name in sorted(clips):
        raw = name.encode("utf-8")
        head += struct.pack("<H", len(raw)) + raw + struct.pack("<I", len(clips[name]))
        body += clips[name]
    # Alle Clips haben denselben Vorbis-Kopf; das Packen der ganzen Datei spart ihn fast überall
    packer = zlib.compressobj(9)
    path.write_bytes(packer.compress(bytes(head) + bytes(body)) + packer.flush())


def synthesize(voice, config, word):
    import numpy
    import soundfile
    chunks = [c.audio_float_array for c in voice.synthesize(word, config)]
    audio = numpy.concatenate(chunks)
    rate = SAMPLE_RATE
    count = int(len(audio) * rate / voice.config.sample_rate)
    spectrum = numpy.fft.rfft(audio)
    cut = numpy.zeros(count // 2 + 1, complex)
    size = min(len(cut), len(spectrum))
    cut[:size] = spectrum[:size]
    audio = numpy.fft.irfft(cut, count) * count / len(audio)
    # Stille am Anfang und Ende kappen, eine Spur Luft lassen
    loud = numpy.nonzero(numpy.abs(audio) > 0.01)[0]
    if len(loud):
        pad = int(rate * 0.04)
        audio = audio[max(0, loud[0] - pad):loud[-1] + pad]
    peak = float(numpy.abs(audio).max()) or 1.0
    audio = audio / peak * 0.9
    out = io.BytesIO()
    with soundfile.SoundFile(out, "w", samplerate=rate, channels=1, format="OGG", subtype="VORBIS") as f:
        f._set_compression_level(COMPRESSION)
        f.write(audio)
    if len(audio) / rate > MAX_SECONDS:
        raise ValueError(f"{word}: länger als {MAX_SECONDS} s")
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--stimme", help="Pfad zur .onnx-Datei der Stimme")
    parser.add_argument("--neu", action="store_true", help="alle Wörter neu sprechen")
    parser.add_argument("--pruefen", action="store_true", help="nur prüfen")
    args = parser.parse_args()
    wanted = words()
    clips = read_pack(PACK) if PACK.exists() and not args.neu else {}
    if args.pruefen:
        have = read_pack(PACK) if PACK.exists() else {}
        missing = [w for w in wanted if w not in have]
        extra = [w for w in have if w not in set(wanted)]
        for w in missing[:20]:
            print(f"FEHLER: keine Sprachausgabe für '{w}'")
        for w in extra[:20]:
            print(f"FEHLER: Sprachausgabe für '{w}', das nicht mehr in der Liste steht")
        if missing or extra:
            print(f"{len(missing)} fehlen, {len(extra)} überzählig. Neu erzeugen: tools/spelling_bee_sprache.py")
            return 1
        print(f"OK: {len(have)} Wörter, {PACK.stat().st_size / 1e6:.1f} MB")
        return 0
    if not args.stimme:
        parser.error("--stimme fehlt")
    from piper import PiperVoice, SynthesisConfig
    voice = PiperVoice.load(args.stimme)
    config = SynthesisConfig(length_scale=LENGTH_SCALE)
    for name in list(clips):
        if name not in set(wanted):
            del clips[name]
    todo = [w for w in wanted if w not in clips]
    for i, word in enumerate(todo, 1):
        clips[word] = synthesize(voice, config, word)
        if i % 200 == 0:
            print(f"{i}/{len(todo)}", flush=True)
    write_pack(PACK, clips)
    print(f"{len(clips)} Wörter, {PACK.stat().st_size / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
