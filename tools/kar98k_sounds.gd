extends SceneTree
## Schneidet die Geräusche des Kar98k aus echten CC0-Aufnahmen von freesound.org (Quellen mit
## URL und Urheber in assets/sounds/QUELLEN.md) und speichert sie als 16-Bit-Mono-WAV:
##   kar98k_schuss  Mauser 98k, ein Schuss mit Nachhall (Sound 802675)
##   kammer_auf     Mauser 98k: Kammerstängel hoch, Kammer zurück (Sound 802673, gekürzt)
##   kammer_zu      Mauser 98k: Kammer vor, Kammerstängel runter (Sound 802673, gekürzt)
##   patrone        eine 8-mm-Mauser-Patrone wird ins Magazin gedrückt (Sound 505201)
##   huelse         Messinghülse fällt auf Beton und springt nach (Sound 210102)
## Die Aufnahmen liegen nicht im Repo. Ihre HQ-Vorschauen (OGG, Dateinamen wie auf freesound:
## <ID>_<Nutzer-ID>-hq.ogg, siehe Konstanten unten) in einen Ordner laden und aufrufen:
##   godot --headless --path . --script tools/kar98k_sounds.gd -- ORDNER
## Pegel: der Schuss wie gewehr_1 (lautestes 50-ms-Fenster etwa -18 dBFS), die kurzen
## Geräusche wie bisher auf -1 dBFS Spitze.

const RATE := 44100
const SHOT := "802675_4835746-hq.ogg"
const BOLT := "802673_4835746-hq.ogg"
const LOADING := "505201_8644110-hq.ogg"
const CASES := "210102_3278936-hq.ogg"
## Lautestes 50-ms-Fenster des Schusses (dBFS), wie gewehr_1.ogg
const SHOT_LOUDNESS := -18.0

var _dir := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Ordner mit den Aufnahmen fehlt: ... --script tools/kar98k_sounds.gd -- ORDNER")
		quit(1)
		return
	_dir = args[0]
	var shot := _load(SHOT)
	_save_loudness("kar98k_schuss", _fade(_cut(shot, 0.047, 1.75), 0.002, 0.7), SHOT_LOUDNESS)
	# Der Verschluss in der Aufnahme ist langsamer als im Spiel (je 0,3 s für auf und zu):
	# die Pausen zwischen den Teilgeräuschen fallen weg.
	var bolt := _load(BOLT)
	_save("kammer_auf", _join([_cut(bolt, 0.208, 0.305), _cut(bolt, 0.488, 0.668)]))
	_save("kammer_zu", _join([_cut(bolt, 1.065, 1.268), _cut(bolt, 1.326, 1.372),
			_cut(bolt, 1.472, 1.515)]))
	var loading := _load(LOADING)
	_save("patrone", _fade(_cut(loading, 12.325, 12.47), 0.002, 0.04))
	var cases := _load(CASES)
	_save("huelse", _fade(_cut(cases, 9.925, 10.76), 0.001, 0.12))
	quit()


func _load(file: String) -> PackedFloat32Array:
	var path := _dir.path_join(file)
	var stream := AudioStreamOggVorbis.load_from_file(path)
	if stream == null:
		push_error("Aufnahme fehlt: " + path)
		quit(1)
		return PackedFloat32Array()
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var frames: PackedVector2Array = playback.mix_audio(1.0, int(stream.get_length() * RATE))
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
	return mono


func _cut(data: PackedFloat32Array, from: float, to: float) -> PackedFloat32Array:
	return data.slice(int(from * RATE), int(to * RATE))


## Teilstücke aneinanderhängen, an den Nähten 3 ms überblenden.
func _join(parts: Array) -> PackedFloat32Array:
	var xf := int(0.003 * RATE)
	var out := PackedFloat32Array()
	for part: PackedFloat32Array in parts:
		var p := _fade(part.duplicate(), 0.003, 0.003)
		if out.is_empty():
			out = p
			continue
		var start := out.size() - xf
		out.resize(start + p.size())
		for i in p.size():
			if i < xf:
				out[start + i] += p[i]
			else:
				out[start + i] = p[i]
	return out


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


## Auf -1 dBFS Spitze normieren und speichern.
func _save(name: String, data: PackedFloat32Array) -> void:
	var peak := 0.0001
	for v in data:
		peak = maxf(peak, absf(v))
	_write(name, data, 0.89 / peak)


## So normieren, dass das lauteste 50-ms-Fenster `loudness` dBFS hat, und speichern.
func _save_loudness(name: String, data: PackedFloat32Array, loudness: float) -> void:
	var window := int(0.05 * RATE)
	var best := 0.0001
	var i := 0
	while i + window <= data.size():
		var sum := 0.0
		for k in window:
			sum += data[i + k] * data[i + k]
		best = maxf(best, sqrt(sum / window))
		i += window / 4
	_write(name, data, db_to_linear(loudness) / best)


func _write(name: String, data: PackedFloat32Array, gain: float) -> void:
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
