extends SceneTree
## Tests von Klavier-Hero ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/klavier_test.gd
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const Judge := preload("res://minigames/klavier_hero/judge.gd")
const Tracks := preload("res://minigames/klavier_hero/tracks.gd")

## Hier tippt man die ganze Melodie (tools/klavier_karten_neu.py, FULL_PIECES), auch am Anfang.
const FULL_MELODY: Array[String] = ["appassionata", "appassionata_finale", "neunte_sinfonie", "ode_an_die_freude"]

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_tracks()
	_test_broken_tracks()
	_test_judge()
	_test_holds()
	_test_reports()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Alle mitgelieferten Tracks sind gültig, spielbar und so lang wie ihre Aufnahme.
func _test_tracks() -> void:
	_check(Tracks.all().size() >= 3, "weniger als drei Tracks")
	_check(Tracks.all().size() == DirAccess.get_directories_at(Tracks.FOLDER).size(), "ein Track ist ungültig")
	var levels := {}
	for track in Tracks.all():
		levels[track.level] = true
		var music := Tracks.load_music(track)
		_check(music != null, track.id + ": Ton lässt sich nicht laden")
		_check(track.times.size() == track.lanes.size(), track.id + ": Noten unvollständig")
		_check(track.times.size() == track.lengths.size(), track.id + ": Haltedauern unvollständig")
		var holds := 0
		var doubles := 0
		for i in track.times.size():
			holds += int(track.lengths[i] > 0)
			doubles += int(i > 0 and track.times[i] == track.times[i - 1])
		var min_gap := 158 if track.id in FULL_MELODY else 380
		var easy := 0 # Noten in den ersten und (gleich lang) den letzten Sekunden
		var hard := 0
		for i in track.times.size():
			if track.times[i] < 20000:
				easy += 1
				_check(i == 0 or track.times[i] == track.times[i - 1] or track.times[i] - track.times[i - 1] >= min_gap, track.id + ": zu schwer am Anfang")
			hard += int(track.times[i] > track.times[-1] - 19500)
		_check(hard > easy, track.id + ": wird nicht schwerer")
		_check(holds >= 3, track.id + ": keine gehaltenen Noten")
		_check(doubles >= 5, track.id + ": keine Doppelgriffe")
		if music is AudioStreamSynchronized:
			for i in 2:
				var length := (music as AudioStreamSynchronized).get_sync_stream(i).get_length()
				_check(length > track.length_ms() / 1000.0, track.id + ": Ton kürzer als die Noten")
		for i in 3:
			_check(Tracks.pick(i) == Tracks.pick(i), "Auswahl nicht eindeutig")
	_check(levels.size() >= 2, "alle Tracks gleich schwer")
	_check(Tracks.pick(0, "gibt_es_nicht") != null, "unbekannter Track muss einen anderen ergeben")
	_check(Tracks.pick(-5) != null, "negative Zufallszahl")


func _test_broken_tracks() -> void:
	var good := { "titel": "X", "schwierigkeit": "leicht", "musik": "a.ogg", "noten": [] }
	for i in 20:
		good["noten"].append([i * 0.5, 1 + i % 4])
	_check(_read(good) == "", "gültiger Track abgelehnt")
	var in_beats := good.duplicate(true)
	in_beats["bpm"] = 120
	var track := Tracks.Track.new()
	_check(Tracks.read(track, in_beats) == "" and track.times[2] == 500, "bpm wird falsch gerechnet")
	var with_hold := good.duplicate(true)
	with_hold["noten"].append([10, 1, 2])
	track = Tracks.Track.new()
	_check(Tracks.read(track, with_hold) == "" and track.lengths[-1] == 2000 and track.length_ms() == 12000,
			"gehaltene Note wird falsch gelesen")
	for data: Variant in [null, [], "x", 5, {}]:
		_check(_read(data) != "", "Unsinn angenommen: %s" % [data])
	var changes := {
		"titel": ["", 5, null], "schwierigkeit": ["", "irre", 3], "bpm": [0, -5, "x", NAN, INF, 1e9],
		"musik": ["", "../a.ogg", "a/b.ogg", "a.exe", "C:\\a.ogg", 5, null], "melodie": ["../x.ogg"],
		"versatz": ["x", INF, NAN, 99], "noten": [null, {}, [], "x", [[0, 1]]],
	}
	for key: String in changes:
		for value: Variant in changes[key]:
			var bad := good.duplicate(true)
			bad[key] = value
			_check(_read(bad) != "", "angenommen: %s = %s" % [key, value])
	for note: Variant in [null, [], [1], [1, 2, 3, 4], [1, 2, "a"], [1, 2, -1], [1, 2, 0.1], [1, 2, NAN], [149, 2, 5], [0.5, 2, 2], ["a", 1], [1, "a"], [-1, 1], [1e9, 1], [NAN, 1], [1, 0],
			[1, 5], [1, 2.5], [1, INF], [0.05, 1], {}]:
		var bad := good.duplicate(true)
		bad["noten"].append(note)
		_check(_read(bad) != "", "Note angenommen: %s" % [note])
	# Kaputte Dateien auf der Platte: übergehen, nicht abstürzen
	var folder := "user://klavier_test"
	for pair: Array in [["kaputt", "{ \"titel\": "], ["leer", ""], ["liste", "[1, 2]"], ["gut", JSON.stringify(good)]]:
		DirAccess.make_dir_recursive_absolute(folder.path_join(pair[0]))
		FileAccess.open(folder.path_join(pair[0]).path_join("noten.json"), FileAccess.WRITE).store_string(pair[1])
	DirAccess.make_dir_recursive_absolute(folder.path_join("ohne_datei"))
	var found := Tracks.load_folder(folder)
	_check(found.size() == 1 and found[0].id == "gut", "kaputte Ordner nicht übergangen")
	_check(Tracks.load_folder("user://gibt_es_nicht").is_empty(), "fehlender Ordner")
	_check(Tracks.load_music(found[0]) == null, "fehlende Tondatei muss null ergeben")


func _read(data: Variant) -> String:
	return Tracks.read(Tracks.Track.new(), data)


func _judge(holds := false) -> Judge:
	# 30 Noten, alle 500 ms, Taste reihum
	var times := PackedInt32Array()
	var lanes := PackedInt32Array()
	for i in 30:
		times.append(1000 + i * 500)
		lanes.append(i % 4)
	var lengths := PackedInt32Array()
	lengths.resize(30)
	if holds:
		lengths.fill(400)
	return Judge.new(times, lanes, lengths)


func _test_judge() -> void:
	var j := _judge()
	_check(j.press(1000, 0) == 0 and j.last_quality == 0 and j.score == 100, "perfekter Treffer")
	_check(j.press(1001, 0) == -1 and j.streak == 0 and j.score == 100, "dieselbe Note zählt nicht zweimal")
	_check(j.press(1500 - 110, 1) == 1 and j.last_quality == 1, "gut, etwas zu früh")
	_check(j.score == 150, "gut bringt 50 Punkte")
	_check(j.press(2000 + 50, 2) == 2 and j.last_quality == 0, "perfekt bis 50 ms")
	_check(j.press(2500 + 51, 3) == 3 and j.last_quality == 1, "gut ab 51 ms")
	_check(j.press(3000 - 111, 0) == -1, "zu früh ist daneben")
	_check(j.advance(3000 + 110).is_empty(), "noch nicht verpasst")
	_check(j.advance(3000 + 111).size() == 1 and j.missed == 1, "verpasst")
	_check(j.press(5000, 1) == -1, "falsche Taste")
	j = _judge()
	var best := 0
	for i in 30:
		best += 100 * (1 if i < 9 else 2 if i < 24 else 3)
		j.press(1000 + i * 500, i % 4)
	_check(j.score == best and j.best_streak == 30, "Serie vervielfacht")
	_check(j.max_score() == best and best == 900 + 3000 + 1800, "Höchstpunktzahl")
	for pair: Array in [[0, 1], [9, 1], [10, 2], [24, 2], [25, 3], [49, 3], [50, 4], [500, 4]]:
		_check(Judge.multiplier_for(pair[0]) == pair[1], "Faktor bei Serie %d" % pair[0])


func _test_holds() -> void:
	# Note 0: Taste 0, 1000 bis 2000 ms gehalten; Note 1: Taste 1, 1500 ms; Note 2: Taste 0, 2300 ms
	var make := func() -> Judge:
		return Judge.new(PackedInt32Array([1000, 1500, 2300]), PackedInt32Array([0, 1, 0]), PackedInt32Array([1000, 0, 0]))
	var j: Judge = make.call()
	_check(j.max_score() == 400, "Höchstpunktzahl mit gehaltener Note")
	_check(j.release(1000, 0) == -1 and j.score == 0, "loslassen ohne Anschlag")
	j.press(1000, 0)
	_check(j.held_note(0) == 0 and j.score == 100, "Anschlag hält")
	j.press(1500, 1)
	_check(j.held_note(0) == 0 and j.held_note(1) == -1 and j.score == 200, "andere Taste löst das Halten nicht")
	_check(j.release(2000 + 110, 0) == 0 and j.score == 300 and j.streak == 2, "am Ende losgelassen")
	_check(j.release(2000, 0) == -1 and j.score == 300, "zweimal loslassen zählt nicht doppelt")
	for time: int in [2000 - 111, 2000 + 111]:
		j = make.call()
		j.press(1000 + 60, 0)
		j.press(1500, 1)
		j.advance(time)
		_check(j.release(time, 0) == -1 and j.score == 150 and j.streak == 2, "falsch losgelassen bei %d" % time)
	j = make.call()
	j.press(1000 + 60, 0)
	_check(j.release(2000, 0) == 0 and j.score == 100, "dieselben Punkte noch einmal")
	j = make.call()
	j.press(1000, 0)
	j.press(1200, 0)
	_check(j.release(2000, 0) == -1 and j.score == 100, "neu angeschlagen ist losgelassen")
	j = make.call()
	_check(j.apply_report(PackedInt32Array([2000, 1000, 0, 1500, 1, 1990, 4]), 2000) == "" and j.score == 300,
			"Server wertet das Loslassen")


func _test_reports() -> void:
	# Beim Spieler und auf dem Server kommt dasselbe heraus.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var client := _judge(true)
	var server := _judge(true)
	var report := PackedInt32Array()
	for ms in range(0, 18000, 16):
		client.advance(ms)
		if rng.randf() < 0.1:
			var code := rng.randi() % 8
			client.handle(ms, code)
			report.append_array([ms, code])
		if ms % 112 == 0:
			_check(server.apply_report(PackedInt32Array([ms]) + report, ms + 80) == "", "ehrliche Meldung abgelehnt")
			report.clear()
	_check(client.score > 0 and client.score == server.score and client.missed == server.missed,
			"Spieler und Server sind uneins")
	# Unmögliches
	var bad := func(data: Array, server_ms: int, what: String) -> void:
		var j := _judge()
		j.apply_report(PackedInt32Array([900]), 900)
		_check(j.apply_report(PackedInt32Array(data), server_ms) != "" and j.score == 0 and j.missed == 0, what)
	bad.call([], 1000, "leer")
	bad.call([1000, 1000], 1000, "gerade Länge")
	bad.call([800], 1000, "rückwärts")
	bad.call([9000, 1000, 0, 1500, 1], 1000, "Zukunft")
	bad.call([1000, 1000, 8], 1000, "Taste 8")
	bad.call([1000, 1000, -1], 1000, "Taste -1")
	bad.call([1000, 1001, 0], 1000, "Anschlag nach jetzt")
	bad.call([1000, 899, 0], 1000, "Anschlag vor der letzten Meldung")
	bad.call([1000, 1000, 0, 950, 1], 1000, "Anschläge nicht aufsteigend")
	bad.call([1000, 1000, 0], 10000, "viel zu spät")
	var spam := [1000]
	for i in 40:
		spam.append_array([1000, i % 4])
	bad.call(spam, 1000, "zu viele Anschläge")
	bad.call([2147483647], 1000, "größte Zahl")
	bad.call([-2147483648], 1000, "kleinste Zahl")
