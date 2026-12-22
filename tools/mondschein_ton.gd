extends SceneTree
## Setzt den Ton des Emotes „Klavier“ (assets/sounds/mondschein.wav) aus echten Klaviertönen zusammen:
## Beethoven, Sonate cis-Moll op. 27 Nr. 2 („Mondscheinsonate“), 3. Satz (Presto agitato), Takt 1 bis 4
## und als Schluss der cis-Moll-Akkord. Die Noten sind gemeinfrei. Die Töne sind einzelne Aufnahmen
## eines Steinway-Flügels, alle CC0 (Quellen in assets/sounds/QUELLEN.md). Sie liegen nicht im Repo:
## Vorschauen <ID>_5374584-hq.mp3 (IDs in SAMPLES) in einen Ordner laden und aufrufen:
##   godot --headless --path . --script tools/mondschein_ton.gd -- ORDNER
## Der Zeitplan (Landung, Musikbeginn, Tempo) steht in core/emotes/emote_piano.gd. Wer dort etwas
## ändert, erzeugt den Ton neu.

const Piano := preload("res://core/emotes/emote_piano.gd")
const RATE := 44100
const USER := 5374584
const OUT := "res://assets/sounds/mondschein.wav"
## MIDI-Nummer -> Kennung bei freesound (feelander, „Piano.mf.<Ton>.aiff“)
const SAMPLES := {
	36: 316081, 37: 316034, 44: 316013, 48: 316080, 49: 316035, 56: 316012, 60: 316083, 61: 316036,
	63: 316050, 64: 316053, 68: 316062, 72: 316082, 73: 316054, 75: 316070, 76: 316058, 80: 316061,
	84: 316085, 85: 316056, 87: 316051, 88: 316016, 92: 316060,
}
## Lautestes 50-ms-Fenster (dBFS)
const LOUDNESS := -15.0

var _dir := ""
var _tones := {}
var _mix := PackedFloat32Array()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Ordner mit den Tönen fehlt: ... --script tools/mondschein_ton.gd -- ORDNER")
		quit(1)
		return
	_dir = args[0]
	for note: int in SAMPLES:
		var tone := _load(SAMPLES[note])
		if tone.is_empty():
			quit(1)
			return
		_tones[note] = tone
	_mix.resize(int(Piano.SOUND_LENGTH * RATE))
	# Das Klavier landet: die tiefen Saiten scheppern kurz nach
	for note: int in [36, 37, 44, 48]:
		_note(note, Piano.LAND_AT, 0.3, 0.32)
	var beat := Piano.BEAT
	# Zwei Wellen zu je zwei Takten: cis-Moll, dann Gis-Dur mit His im Bass
	_wave(Piano.MUSIC_AT, [56, 61, 64], [37, 44])
	_wave(Piano.MUSIC_AT + 8.0 * beat, [56, 60, 63], [36, 44])
	# Schlussakkord auf der Eins von Takt 5
	for note: int in [37, 49, 56, 61, 64, 68, 73, 76, 80]:
		_note(note, Piano.END_AT, 0.8, 1.0)
	_save()
	quit()


## Zwei Takte: rechts steigen Sechzehntel durch die Lagen (erste ist eine Pause), auf der Vier des
## zweiten Taktes zwei Achtel-Akkorde sforzando; links laufen Achtel im Bass.
func _wave(start: float, chord: Array, bass: Array) -> void:
	var beat := Piano.BEAT
	var ladder: Array[int] = [] # Akkordtöne aufwärts
	for octave in 4:
		for note: int in chord:
			ladder.append(note + 12 * octave)
	for quarter in 7:
		# Erstes Viertel: Pause und drei Töne aufwärts; dann immer oben ansetzen und neu ausholen
		var top := quarter + 2
		var figure: Array = [-1, ladder[0], ladder[1], ladder[2]] if quarter == 0 \
				else [ladder[top], ladder[top - 2], ladder[top - 1], ladder[top]]
		for i in 4:
			if figure[i] >= 0:
				var gain := 0.34 + 0.05 * quarter + (0.1 if i == 0 else 0.0)
				_note(figure[i], start + (quarter + i * 0.25) * beat, beat * 0.42, gain)
		for i in 2:
			_note(bass[i], start + (quarter + i * 0.5) * beat, beat * 0.4, 0.5 if i == 0 else 0.4)
	for i in 2:
		var at := start + (7.0 + i * 0.5) * beat
		for note: int in [ladder[7], ladder[8], ladder[9], bass[0], bass[0] + 12]:
			_note(note, at, beat * (0.42 if i == 0 else 0.55), 0.95 if i == 0 else 0.7)


## Ein Ton: Anschlag aus der Aufnahme, nach length Sekunden legt sich der Dämpfer auf die Saite.
func _note(note: int, at: float, length: float, gain: float) -> void:
	var tone: PackedFloat32Array = _tones[note]
	var start := int(at * RATE)
	var hold := int(length * RATE)
	var fade := 0.09 * RATE
	for i in mini(tone.size(), hold + int(fade * 5.0)):
		if start + i >= _mix.size():
			return
		var damp := 1.0 if i < hold else exp(-(i - hold) / fade)
		_mix[start + i] += tone[i] * gain * damp


## Aufnahme laden, mono, ohne die Stille vor dem Anschlag, auf einheitliche Lautstärke.
func _load(id: int) -> PackedFloat32Array:
	var path := _dir.path_join("%d_%d-hq.mp3" % [id, USER])
	var stream := AudioStreamMP3.load_from_file(path)
	if stream == null:
		push_error("Ton fehlt: " + path)
		return PackedFloat32Array()
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var frames: PackedVector2Array = playback.mix_audio(1.0, 4 * RATE)
	var peak := 0.0001
	for f in frames:
		peak = maxf(peak, absf(f.x + f.y))
	var first := 0
	while absf(frames[first].x + frames[first].y) < peak * 0.04:
		first += 1
	first = maxi(first - 60, 0)
	var tone := PackedFloat32Array()
	tone.resize(frames.size() - first)
	var sum := 0.0
	for i in tone.size():
		tone[i] = frames[first + i].x + frames[first + i].y
		if i < RATE / 4:
			sum += tone[i] * tone[i]
	var gain := 0.1 / sqrt(sum / (RATE / 4.0))
	for i in tone.size():
		tone[i] *= gain * minf(1.0, i / 40.0)
	print("%d: Anschlag bei %.3f s" % [id, first / float(RATE)])
	return tone


func _save() -> void:
	var window := RATE / 20
	var best := 0.0001
	for w in _mix.size() / window:
		var sum := 0.0
		for i in window:
			sum += _mix[w * window + i] * _mix[w * window + i]
		best = maxf(best, sqrt(sum / window))
	var gain := db_to_linear(LOUDNESS) / best
	var bytes := PackedByteArray()
	bytes.resize(_mix.size() * 2)
	var peak := 0.0
	for i in _mix.size():
		var end := clampf((_mix.size() - i) / (0.35 * RATE), 0.0, 1.0)
		var v := _mix[i] * gain * end
		peak = maxf(peak, absf(v))
		if absf(v) > 0.7: # Spitzen weich abfangen
			v = signf(v) * (0.7 + 0.28 * tanh((absf(v) - 0.7) / 0.28))
		bytes.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.save_to_wav(OUT)
	print("%s: %.2f s, Spitze %.2f" % [OUT, _mix.size() / float(RATE), peak])
