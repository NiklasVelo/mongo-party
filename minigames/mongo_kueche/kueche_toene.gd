extends RefCounted
## Mongo-Küche: die zwei Klänge, für die es in assets/sounds/ nichts Passendes gibt, aus Code (keine Dateien).
## Jeder wird beim ersten Abruf gerechnet und dann wiederverwendet; das Spiel hält eine Instanz.
##   hacken()     Messer trifft aufs Holzbrett: heller Klick, darunter das dumpfe Brett
##   brutzeln()   Fett in der Pfanne (Schleife): Zischen mit vielen kleinen Spritzern

const Klang := preload("res://minigames/uboot_sonar/sonar_sounds.gd")
const RATE := Klang.RATE

var _cache: Dictionary = {}


func hacken() -> AudioStreamWAV:
	if not _cache.has("hacken"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var samples := PackedFloat32Array()
		samples.resize(int(RATE * 0.16))
		for i in samples.size():
			var t := float(i) / RATE
			var wood := sin(TAU * 210.0 * t) * exp(-t / 0.028) * 0.6 + sin(TAU * 530.0 * t) * exp(-t / 0.014) * 0.35
			var blade := rng.randf_range(-1.0, 1.0) * exp(-t / 0.004) * 0.45
			samples[i] = (wood + blade) * minf(1.0, t / 0.0008)
		_cache["hacken"] = Klang._to_stream(samples, false)
	return _cache["hacken"]


func brutzeln() -> AudioStreamWAV:
	if not _cache.has("brutzeln"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 23
		var count := int(RATE * 1.7)
		var fade := int(RATE * 0.2)
		var raw := PackedFloat32Array()
		raw.resize(count + fade)
		var low := 0.0
		for i in raw.size(): # helles Rauschen: alles Tiefe abziehen
			var white := rng.randf_range(-1.0, 1.0)
			low += 0.45 * (white - low)
			raw[i] = (white - low) * 0.3
		for n in 60: # Spritzer
			var start := rng.randi_range(0, raw.size() - 400)
			var loud := rng.randf_range(0.2, 0.65)
			for i in 400:
				raw[start + i] += rng.randf_range(-1.0, 1.0) * loud * exp(-i / 70.0)
		# Ende in den Anfang blenden, damit die Schleife nicht knackt
		var samples := raw.slice(0, count)
		for i in fade:
			var part := float(i) / fade
			samples[i] = raw[i] * sqrt(part) + raw[count + i] * sqrt(1.0 - part)
		_cache["brutzeln"] = Klang._to_stream(samples, true)
	return _cache["brutzeln"]
