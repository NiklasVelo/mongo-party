extends SceneTree
## Tests von Klavier-Hero ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/klavier_test.gd
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const Judge := preload("res://minigames/klavier_hero/judge.gd")
const Tracks := preload("res://minigames/klavier_hero/tracks.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_tracks()
	_test_broken_tracks()
	_test_judge()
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
	for note: Variant in [null, [], [1], [1, 2, 3], ["a", 1], [1, "a"], [-1, 1], [1e9, 1], [NAN, 1], [1, 0],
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


func _judge() -> Judge:
	# 30 Noten, alle 500 ms, Taste reihum
	var times := PackedInt32Array()
	var lanes := PackedInt32Array()
	for i in 30:
		times.append(1000 + i * 500)
		lanes.append(i % 4)
	return Judge.new(times, lanes)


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


func _test_reports() -> void:
	# Beim Spieler und auf dem Server kommt dasselbe heraus.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var client := _judge()
	var server := _judge()
	var report := PackedInt32Array()
	for ms in range(0, 18000, 16):
		client.advance(ms)
		if rng.randf() < 0.1:
			var lane := rng.randi() % 4
			client.advance(ms)
			client.press(ms, lane)
			report.append_array([ms, lane])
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
	bad.call([1000, 1000, 4], 1000, "Taste 4")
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
