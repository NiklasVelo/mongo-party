#!/usr/bin/env python3
"""Erzeugt die Sprachausgabe von Spelling Bee: assets/woerter/spelling_bee.bin.

Jedes Wort aus assets/woerter/spelling_bee.txt wird gesprochen, als Ogg Vorbis gepackt und in EINE
Datei geschrieben (Aufbau siehe minigames/spelling_bee/word_audio.gd). Neue Wörter in der Liste =
Skript neu laufen lassen; bereits vorhandene Wörter bleiben unverändert (--neu spricht alles neu).

Welche Stimme und wie stark gepackt wird, sagt die Fassung (--fassung, Tabelle VERSIONS):
  alt         Piper „thorsten“ medium, auf 16 kHz gerechnet, stark gepackt (im Spiel bis 3.5.1)
  klar        dieselbe Stimme mit ihren vollen 22 kHz und weniger gepackt
  high        Piper „thorsten“ high; NICHT verkaufen: aus der Stimme „lessac“ weitertrainiert,
              deren Aufnahmen nur für Forschung freigegeben sind
  supertonic  Supertonic 3, Stimme M1, auf 24 kHz gerechnet: die Fassung im Spiel. Lizenz OpenRAIL-M,
              Ausgabe frei nutzbar, aber mit Hinweis „künstlich erzeugt“ (core/credits.gd)

Einzelne Wörter, die im ersten Anlauf undeutlich waren, stehen in tools/spelling_bee_aussprache.json mit
eigener Saat, eigenem Tempo oder eigener Schreibweise für die Stimme. Dort nachbessern, dann --wieder.

Nur zum Erzeugen nötig, nicht zum Spielen:
  python3 -m venv V && V/bin/pip install supertonic soundfile     (für Piper: piper-tts soundfile)
  Stimme: Supertonic: Ordner mit onnx/ und voice_styles/ von
          https://huggingface.co/supertone-oss-archive/supertonic-3 (vom Hersteller archiviert)
          Piper: .onnx und .onnx.json aus
          https://huggingface.co/rhasspy/piper-voices/tree/main/de/de_DE/thorsten (medium oder high)
  V/bin/python tools/spelling_bee_sprache.py --stimme PFAD/supertonic-3

  --sprache en  andere Sprache: Wörter aus locale/en/content/spelling_bee.json, Aufnahmen daneben, eigene
                Aussprachen in tools/spelling_bee_aussprache_en.json. Nur mit der Fassung supertonic
  --neu         alle Wörter neu sprechen. Zwischenstand in <Ziel>.teil, ein Abbruch läuft dort weiter
  --wieder W…   nur diese Wörter neu sprechen, der Rest bleibt
  --ziel DATEI  woandershin schreiben (zum Probieren; die Datei im Spiel bleibt, wie sie ist)
  --nur DATEI   nur die Wörter dieser Datei (eines je Zeile), nur zusammen mit --ziel
  --kerne N     höchstens N Prozessorkerne
  --pruefen     nur prüfen, dass jedes Wort der Liste in der Datei steht (braucht keine Stimme).
"""
import argparse
import collections
import io
import json
import pathlib
import struct
import zlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIST = ROOT / "assets/woerter/spelling_bee.txt"
PACK = ROOT / "assets/woerter/spelling_bee.bin"
SPECIAL = ROOT / "tools/spelling_bee_aussprache.json"
GERMAN = "de"
MAGIC = b"SBW1"
# Eine Fassung: Programm, Sprechtempo (Piper: über 1 = langsamer; Supertonic: unter 1 = langsamer),
# Abtastrate und Kompression (Vorbis, 0 bis 1; höher = kleiner und dumpfer).
Version = collections.namedtuple("Version", "engine tempo sample_rate compression")
VERSIONS = {
    "alt": Version("piper", 1.15, 16000, 0.9),
    "klar": Version("piper", 1.15, 22050, 0.5),
    "high": Version("piper", 1.15, 22050, 0.5),
    "supertonic": Version("supertonic", 0.9, 24000, 0.5),
}
DEFAULT_VERSION = "supertonic"
SUPERTONIC_VOICE = "M1"
SUPERTONIC_STEPS = 8
MAX_SECONDS = 4.0


def files(language):
    """(Wörterliste, Aufnahmen, eigene Aussprachen) einer Sprache."""
    if language == GERMAN:
        return LIST, PACK, SPECIAL
    content = ROOT / "locale" / language / "content"
    return content / "spelling_bee.json", content / "spelling_bee.bin", ROOT / f"tools/spelling_bee_aussprache_{language}.json"


def words(path=LIST):
    if path.suffix == ".json":
        return [word for level in json.loads(path.read_text(encoding="utf-8"))["words"].values() for word in level]
    result = []
    for line in path.read_text(encoding="utf-8").split("\n"):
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


def clip_rate(ogg):
    """Abtastrate aus dem Vorbis-Kopf eines Clips."""
    return struct.unpack_from("<I", ogg, ogg.index(b"\x01vorbis") + 12)[0]


def piper_speaker(path, version, threads, _language=GERMAN):
    """Liefert eine Funktion Wort -> (Töne, Abtastrate)."""
    import numpy
    import onnxruntime
    try:
        from piper_tts import PiperVoice, SynthesisConfig
    except ImportError: # vor piper-tts 1.9
        from piper import PiperVoice, SynthesisConfig
    voice = PiperVoice.load(path)
    if threads:
        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads = threads
        voice.session = onnxruntime.InferenceSession(path, options, providers=["CPUExecutionProvider"])
    config = SynthesisConfig(length_scale=version.tempo)

    def speak(word):
        chunks = [c.audio_float_array for c in voice.synthesize(word, config)]
        return numpy.concatenate(chunks), voice.config.sample_rate
    return speak


def supertonic_speaker(path, version, threads, language=GERMAN):
    import numpy
    from supertonic import TTS
    tts = TTS(model="supertonic-3", model_dir=path, auto_download=False, intra_op_num_threads=threads or None)
    style = tts.get_voice_style(voice_name=SUPERTONIC_VOICE)

    file = files(language)[2]
    special = json.loads(file.read_text(encoding="utf-8")) if file.exists() else {}

    def speak(word):
        own = special.get(word, {})
        # Feste Saat je Wort: Jeder Lauf klingt gleich
        numpy.random.seed(zlib.crc32(word.encode("utf-8")) + own.get("saat", 0) & 0xFFFFFFFF)
        audio, _ = tts.synthesize(own.get("text", word), voice_style=style, lang=language,
                                  speed=own.get("tempo", version.tempo), total_steps=SUPERTONIC_STEPS)
        return audio.reshape(-1).astype(float), tts.sample_rate
    return speak


SPEAKERS = {"piper": piper_speaker, "supertonic": supertonic_speaker}


def resample(audio, source, rate):
    import numpy
    if source == rate:
        return audio
    count = int(len(audio) * rate / source)
    spectrum = numpy.fft.rfft(audio)
    cut = numpy.zeros(count // 2 + 1, complex)
    size = min(len(cut), len(spectrum))
    cut[:size] = spectrum[:size]
    return numpy.fft.irfft(cut, count) * count / len(audio)


def make_clip(audio, source, version, word):
    import numpy
    import soundfile
    rate = version.sample_rate
    audio = resample(audio, source, rate)
    # Stille am Anfang und Ende kappen, eine Spur Luft lassen
    loud = numpy.nonzero(numpy.abs(audio) > 0.01)[0]
    if len(loud):
        pad = int(rate * 0.04)
        audio = audio[max(0, loud[0] - pad):loud[-1] + pad]
    peak = float(numpy.abs(audio).max()) or 1.0
    audio = audio / peak * 0.9
    out = io.BytesIO()
    with soundfile.SoundFile(out, "w", samplerate=rate, channels=1, format="OGG", subtype="VORBIS") as f:
        f._set_compression_level(version.compression)
        f.write(audio)
    if len(audio) / rate > MAX_SECONDS:
        raise ValueError(f"{word}: länger als {MAX_SECONDS} s")
    return out.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--fassung", choices=list(VERSIONS), default=DEFAULT_VERSION)
    parser.add_argument("--sprache", default=GERMAN, help="Kennung der Sprache (Standard: de)")
    parser.add_argument("--stimme", help="Pfad zur .onnx-Datei (Piper) oder zum Modellordner (Supertonic)")
    parser.add_argument("--ziel", type=pathlib.Path, help="Zieldatei (Standard: die im Spiel)")
    parser.add_argument("--nur", type=pathlib.Path, help="nur die Wörter dieser Datei, braucht --ziel")
    parser.add_argument("--kerne", type=int, default=0, help="höchstens so viele Prozessorkerne")
    parser.add_argument("--neu", action="store_true", help="alle Wörter neu sprechen")
    parser.add_argument("--wieder", nargs="+", default=[], metavar="WORT", help="nur diese Wörter neu sprechen")
    parser.add_argument("--pruefen", action="store_true", help="nur prüfen")
    args = parser.parse_args()
    if args.sprache != GERMAN and VERSIONS[args.fassung].engine != "supertonic":
        parser.error("--sprache geht nur mit der Fassung supertonic")
    word_list, own_pack, _ = files(args.sprache)
    args.ziel = args.ziel or own_pack
    if args.nur and args.ziel.resolve() == own_pack:
        parser.error("--nur würde die Datei im Spiel kürzen, bitte --ziel angeben")
    pack = args.ziel
    version = VERSIONS[args.fassung]
    wanted = words(args.nur or word_list)
    clips = read_pack(pack) if pack.exists() and not args.neu else {}
    if args.pruefen:
        have = read_pack(pack) if pack.exists() else {}
        missing = [w for w in wanted if w not in have]
        extra = [w for w in have if w not in set(wanted)]
        for w in missing[:20]:
            print(f"FEHLER: keine Sprachausgabe für '{w}'")
        for w in extra[:20]:
            print(f"FEHLER: Sprachausgabe für '{w}', das nicht mehr in der Liste steht")
        if missing or extra:
            print(f"{len(missing)} fehlen, {len(extra)} überzählig. Neu erzeugen: tools/spelling_bee_sprache.py")
            return 1
        print(f"OK: {len(have)} Wörter, {pack.stat().st_size / 1e6:.1f} MB")
        return 0
    if not args.stimme:
        parser.error("--stimme fehlt")
    if any(clip_rate(clip) != version.sample_rate for clip in clips.values()):
        parser.error(f"{pack.name} stammt aus einer anderen Fassung als „{args.fassung}“: mit --neu alles neu sprechen")
    speak = SPEAKERS[version.engine](args.stimme, version, args.kerne, args.sprache)
    part = pack.with_name(f"{pack.name}.{args.fassung}.teil")
    if args.neu and part.exists():
        clips = read_pack(part)
        print(f"Weiter ab {len(clips)} Wörtern aus {part.name}")
    for name in list(clips):
        if name not in set(wanted) or name in args.wieder:
            del clips[name]
    todo = [w for w in wanted if w not in clips]
    for i, word in enumerate(todo, 1):
        clips[word] = make_clip(*speak(word), version, word)
        if i % 200 == 0:
            write_pack(part, clips)
            print(f"{i}/{len(todo)}", flush=True)
    write_pack(pack, clips)
    part.unlink(missing_ok=True)
    print(f"{len(clips)} Wörter, {pack.stat().st_size / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
