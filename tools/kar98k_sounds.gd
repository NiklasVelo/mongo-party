extends SceneTree
## Schneidet die Geräusche des Kar98k aus der echten Aufnahme assets/sounds/repetieren.ogg
## („Gun reload sounds“, CC0, Quelle in assets/sounds/QUELLEN.md) und speichert sie als WAV:
##   kammer_auf  Kammerstängel hoch und Kammer zurück (Auswerfen)
##   kammer_zu   Kammer vor und Kammerstängel runter (Verriegeln)
##   patrone     erster Klick, etwas tiefer: Patrone wird ins Magazin gedrückt
##   huelse      erster Klick, gut eine Oktave höher, mit zwei leiseren Nachsprüngen:
##               Messinghülse fällt auf den Boden
## Aufruf (im Projektordner): godot --headless --path . --script tools/kar98k_sounds.gd

const SOURCE := "res://assets/sounds/repetieren.ogg"
const RATE := 44100


func _init() -> void:
	var stream := AudioStreamOggVorbis.load_from_file(SOURCE)
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var frames: PackedVector2Array = playback.mix_audio(1.0, int(stream.get_length() * RATE))
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
	_save("kammer_auf", _fade(_cut(mono, 0.043, 0.215), 0.004, 0.025))
	_save("kammer_zu", _fade(_cut(mono, 0.212, 0.47), 0.003, 0.08))
	var click := _fade(_cut(mono, 0.046, 0.1), 0.002, 0.02)
	_save("patrone", _resample(click, 0.85))
	var tink := _fade(_cut(mono, 0.046, 0.068), 0.001, 0.008)
	tink = _resample(tink, 2.4)
	var land := PackedFloat32Array()
	land.resize(int(0.26 * RATE))
	_mix(land, tink, 0.0, 1.0)
	_mix(land, _resample(tink, 1.1), 0.085, 0.45)
	_mix(land, _resample(tink, 1.2), 0.15, 0.2)
	_save("huelse", land)
	quit()


func _cut(data: PackedFloat32Array, from: float, to: float) -> PackedFloat32Array:
	return data.slice(int(from * RATE), int(to * RATE))


func _fade(data: PackedFloat32Array, fade_in: float, fade_out: float) -> PackedFloat32Array:
	var n := data.size()
	var a := int(fade_in * RATE)
	var b := int(fade_out * RATE)
	for i in n:
		var gain := 1.0
		if i < a:
			gain = float(i) / a
		if i > n - b:
			gain = minf(gain, float(n - i) / b)
		data[i] *= gain
	return data


## Schneller abspielen (Faktor > 1 = höher und kürzer), lineare Interpolation.
func _resample(data: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(data.size() / factor))
	for i in out.size():
		var pos := i * factor
		var k := int(pos)
		var t := pos - k
		out[i] = lerpf(data[k], data[mini(k + 1, data.size() - 1)], t)
	return out


func _mix(into: PackedFloat32Array, data: PackedFloat32Array, at: float, gain: float) -> void:
	var start := int(at * RATE)
	for i in data.size():
		if start + i < into.size():
			into[start + i] += data[i] * gain


## Auf -1 dBFS normieren und als 16-Bit-Mono-WAV speichern.
func _save(name: String, data: PackedFloat32Array) -> void:
	var peak := 0.0001
	for v in data:
		peak = maxf(peak, absf(v))
	var gain := 0.89 / peak
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	var path := "res://assets/sounds/%s.wav" % name
	wav.save_to_wav(path)
	print("%s: %.3f s" % [path, data.size() / float(RATE)])
