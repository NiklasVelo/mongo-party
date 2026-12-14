extends RefCounted
## U-Boot im Dunkeln: alle Klänge aus Code (keine Dateien). Das Spiel hält eine Instanz; jeder Klang
## wird beim ersten Abruf gerechnet und dann wiederverwendet (nicht statisch, sonst hängt er bis zum Beenden).
##   ping()    Sonar-Ping: heller Ton mit Nachhall, wie ein Schlag auf eine Glocke unter Wasser
##   echo()    kurzes, höheres Echo-Piepen, wenn die eigene Welle ein Boot findet
##   hum()     tiefes Brummen eines Motors (Schleife), verrät nahe Boote
##   whirr()   surrender Torpedo-Antrieb (Schleife)

const RATE := 22050

var _cache: Dictionary = {}


func ping() -> AudioStreamWAV:
	if not _cache.has("ping"):
		var samples := PackedFloat32Array()
		samples.resize(int(RATE * 1.6))
		# Ton und zwei leisere Nachhalle (die Welle kommt von weit her zurück)
		for hit: Array in [[0.0, 1.0], [0.32, 0.32], [0.7, 0.12]]:
			_add_tone(samples, hit[0], 1150.0, 0.22, hit[1], 0.9)
		_cache["ping"] = _to_stream(samples, false)
	return _cache["ping"]


func echo() -> AudioStreamWAV:
	if not _cache.has("echo"):
		var samples := PackedFloat32Array()
		samples.resize(int(RATE * 0.3))
		_add_tone(samples, 0.0, 1750.0, 0.05, 0.8, 0.0)
		_add_tone(samples, 0.09, 1750.0, 0.04, 0.4, 0.0)
		_cache["echo"] = _to_stream(samples, false)
	return _cache["echo"]


func hum() -> AudioStreamWAV:
	# Genau eine Sekunde: 55, 110 und 165 Hz passen ganzzahlig hinein, die Schleife knackt nicht
	if not _cache.has("hum"):
		var samples := PackedFloat32Array()
		samples.resize(RATE)
		for i in samples.size():
			var t := float(i) / RATE
			var wobble := 0.75 + 0.25 * sin(TAU * 4.0 * t)
			samples[i] = (0.55 * sin(TAU * 55.0 * t) + 0.3 * sin(TAU * 110.0 * t) + 0.12 * sin(TAU * 165.0 * t)) * wobble * 0.7
		_cache["hum"] = _to_stream(samples, true)
	return _cache["hum"]


func whirr() -> AudioStreamWAV:
	# Eine halbe Sekunde: 260 Hz und 30 Hz passen ganzzahlig hinein
	if not _cache.has("whirr"):
		var samples := PackedFloat32Array()
		samples.resize(int(RATE * 0.5))
		for i in samples.size():
			var t := float(i) / RATE
			var saw := fposmod(t * 260.0, 1.0) * 2.0 - 1.0
			samples[i] = saw * (0.55 + 0.45 * sin(TAU * 30.0 * t)) * 0.45
		_cache["whirr"] = _to_stream(samples, true)
	return _cache["whirr"]


## Lautester Wert eines Klangs (für den Test: nicht stumm, nicht übersteuert).
static func peak(stream: AudioStreamWAV) -> float:
	var data := stream.data
	var best := 0
	for i in range(0, data.size() - 1, 2):
		best = maxi(best, absi(data.decode_s16(i)))
	return best / 32767.0


static func _to_stream(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


## Angeschlagener Ton ab at (s): kurzer Anstieg, dann exponentiell leiser. bend: Tonhöhe fällt
## im Verlauf um diesen Anteil (0.9 = leicht nach unten, typisch für den Sonar-Klang).
static func _add_tone(samples: PackedFloat32Array, at: float, freq: float, tau: float, amp: float, bend: float) -> void:
	var start := int(at * RATE)
	var phase := 0.0
	for i in range(start, samples.size()):
		var t := float(i - start) / RATE
		var env := minf(1.0, t / 0.004) * exp(-t / tau)
		if env < 0.0005 and t > 0.01:
			break
		var f := freq * (1.0 if bend <= 0.0 else lerpf(1.0, bend, minf(1.0, t / 0.6)))
		phase += TAU * f / RATE
		samples[i] += (sin(phase) + 0.18 * sin(phase * 2.01)) * env * amp * 0.8
