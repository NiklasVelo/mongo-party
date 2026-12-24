extends RefCounted
## Alle Tracks von Klavier-Hero: Jeder Ordner assets/klavier/<id>/ mit einer noten.json wird
## automatisch gefunden, auch im exportierten Spiel (die JSON-Dateien stehen im include_filter
## von export_presets.cfg). Kaputte Tracks werden mit einer Warnung übergangen.
## Anleitung: docs/klavier.md. Dieselben Regeln prüft tools/klavier_pruefen.py.

const FOLDER := "res://assets/klavier"
const FILE := "noten.json"
const LEVELS: Array[String] = ["leicht", "mittel", "schwer"]
const AUDIO_TYPES: Array[String] = ["ogg", "mp3", "wav"]
const LANES := 4
const MIN_NOTES := 10
const MAX_NOTES := 2000
## So lang darf ein Track höchstens sein (Sekunden, letzte Note).
const MAX_LENGTH := 185.0
## Zwei Noten auf derselben Taste brauchen mindestens diesen Abstand (Sekunden).
const MIN_SAME_LANE := 0.1
## Gehaltene Noten sind mindestens so lang (Sekunden).
const MIN_HOLD := 0.3

class Track:
	extends RefCounted
	var id := ""
	var title := ""
	var composer := ""
	var level := "mittel"
	## Dateien im Track-Ordner; melody ist leer, wenn es nur eine Aufnahme gibt.
	var music := ""
	var melody := ""
	## So viel später (Sekunden) als die Notenzeiten beginnt die Aufnahme.
	var offset := 0.0
	## Noten, nach Zeit sortiert: Zeitpunkt in ms, Taste 0..3 und Haltedauer.
	var times: PackedInt32Array = []
	var lanes: PackedInt32Array = []
	## Wie lange die Note zu halten ist (ms), 0 = nur anschlagen.
	var lengths: PackedInt32Array = []

	func length_ms() -> int:
		var end := 0
		for i in times.size():
			end = maxi(end, times[i] + lengths[i])
		return end


static var _all: Array[Track] = []
static var _loaded := false


static func all() -> Array[Track]:
	if not _loaded:
		_loaded = true
		_all = load_folder(FOLDER)
	return _all


## Alle gültigen Tracks eines Ordners, nach Kennung sortiert (auf allen Rechnern gleich).
static func load_folder(folder: String) -> Array[Track]:
	var found: Array[Track] = []
	var ids := Array(DirAccess.get_directories_at(folder))
	ids.sort()
	for id: String in ids:
		var path := folder.path_join(id).path_join(FILE)
		if not FileAccess.file_exists(path):
			continue
		var json := JSON.new()
		var track := Track.new()
		track.id = id
		var error := "kein gültiges JSON" # noloc
		if json.parse(FileAccess.get_file_as_string(path)) == OK:
			error = read(track, json.data)
		if error != "":
			push_warning("Klavier-Track %s wird übergangen: %s" % [id, error])
			continue
		found.append(track)
	return found


## Track für diese Runde; bei gleicher Zufallszahl auf allen Rechnern derselbe.
## Lässt sich seine Tondatei nicht laden, kommt der nächste dran. null = keiner spielbar.
static func pick(random: int, forced := "") -> Track:
	var tracks := all()
	for track in tracks:
		if track.id == forced and load_music(track) != null:
			return track
	for i in tracks.size():
		var track := tracks[posmod(random + i, tracks.size())]
		if load_music(track) != null:
			return track
		push_warning("Klavier-Track %s wird übergangen: Tondatei lässt sich nicht laden" % track.id)
	return null


## Klang des Tracks; mit eigener Melodie-Datei laufen beide Aufnahmen genau gleichzeitig
## (Strom 0 = Musik, 1 = Melodie), und die Melodie lässt sich einzeln stumm schalten.
static func load_music(track: Track) -> AudioStream:
	var music := _load_audio(track.id, track.music)
	if music == null or track.melody == "":
		return music
	var melody := _load_audio(track.id, track.melody)
	if melody == null:
		return music
	var both := AudioStreamSynchronized.new()
	both.stream_count = 2
	both.set_sync_stream(0, music)
	both.set_sync_stream(1, melody)
	return both


static func _load_audio(id: String, file: String) -> AudioStream:
	var path := FOLDER.path_join(id).path_join(file)
	if not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.set("loop", false)
	if stream == null or stream.get_length() <= 0.0:
		return null
	return stream


## Füllt track aus dem Inhalt einer noten.json. Liefert "" oder den Fehler.
static func read(track: Track, data: Variant) -> String: # noloc
	if not data is Dictionary:
		return "muss mit { anfangen"
	track.title = _text(data, "titel")
	if track.title == "":
		return "titel fehlt"
	track.composer = _text(data, "komponist")
	track.level = _text(data, "schwierigkeit")
	if not track.level in LEVELS:
		return "schwierigkeit muss leicht, mittel oder schwer sein"
	track.music = _text(data, "musik")
	track.melody = _text(data, "melodie")
	if not _is_audio(track.music):
		return "musik muss eine OGG-, MP3- oder WAV-Datei im selben Ordner sein"
	if track.melody != "" and not _is_audio(track.melody):
		return "melodie muss eine OGG-, MP3- oder WAV-Datei im selben Ordner sein"
	var offset: Variant = data.get("versatz", 0.0)
	if not _is_number(offset) or absf(offset) > 10.0:
		return "versatz muss zwischen -10 und 10 Sekunden liegen"
	track.offset = offset
	# Mit bpm stehen die Zeiten in Schlägen, sonst in Sekunden.
	var unit := 1.0
	if data.has("bpm"):
		if not _is_number(data["bpm"]) or data["bpm"] < 20.0 or data["bpm"] > 400.0:
			return "bpm muss zwischen 20 und 400 liegen"
		unit = 60.0 / float(data["bpm"])
	var notes: Variant = data.get("noten")
	if not notes is Array or notes.size() < MIN_NOTES or notes.size() > MAX_NOTES:
		return "noten braucht %d bis %d Einträge" % [MIN_NOTES, MAX_NOTES]
	var sorted: Array = []
	for note: Variant in notes:
		if not note is Array or note.size() < 2 or note.size() > 3 or not note.all(_is_number):
			return "jede Note braucht zwei oder drei Zahlen: [Zeit, Taste] oder [Zeit, Taste, Haltedauer]"
		var time := float(note[0]) * unit
		var lane := float(note[1])
		var hold := float(note[2]) * unit if note.size() == 3 else 0.0
		if hold != 0.0 and (hold < MIN_HOLD or time + hold > MAX_LENGTH):
			return "Haltedauer muss 0 oder mindestens %.1f s sein und vor %d s enden" % [MIN_HOLD, int(MAX_LENGTH)]
		if time < 0.0 or time > MAX_LENGTH:
			return "Notenzeiten müssen zwischen 0 und %d Sekunden liegen" % int(MAX_LENGTH)
		if lane != floorf(lane) or lane < 1.0 or lane > LANES:
			return "Tasten gehen von 1 bis %d" % LANES
		sorted.append([roundi(time * 1000.0), int(lane) - 1, roundi(hold * 1000.0)])
	sorted.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var last: Array[int] = []
	last.resize(LANES)
	last.fill(-1000000)
	for note: Array in sorted:
		if note[0] - last[note[1]] < int(MIN_SAME_LANE * 1000.0):
			return "Noten auf Taste %d liegen bei %.2f s zu dicht" % [note[1] + 1, note[0] / 1000.0]
		last[note[1]] = note[0] + note[2]
		track.times.append(note[0])
		track.lanes.append(note[1])
		track.lengths.append(note[2])
	return ""


static func _text(data: Dictionary, key: String) -> String:
	var value: Variant = data.get(key, "")
	return value.strip_edges().left(48) if value is String else ""


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _is_audio(file: String) -> bool:
	return file.is_valid_filename() and file.get_extension().to_lower() in AUDIO_TYPES
