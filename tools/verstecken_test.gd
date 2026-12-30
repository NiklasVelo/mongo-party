extends Node
## Test der Regeln von Verstecken ohne Fenster (als Szene, weil das Spiel die Autoloads braucht), jeder für sich:
##   godot --headless --path . res://tools/verstecken_test.tscn
## Bots verwandeln sich nur in das, was um sie herum steht; Vorwarnung vor dem automatischen Pfiff; Auflösung nach jedem Durchgang
## (Angaben, Schilder ohne Überlappung, Kamera, Zeitlimit); Ablauf und Punkte. Die Karten prüft verstecken_karten_test, die
## Team-Variante team_varianten_neu_test. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/verstecken/verstecken.tscn")
const Reveal := preload("res://minigames/verstecken/aufloesung.gd")
const Props := preload("res://minigames/verstecken/props.gd")
const Maps := preload("res://minigames/verstecken/maps.gd")
const Info: MinigameInfo = preload("res://minigames/verstecken/info.tres")

var _failed := 0
var _checks := 0
var _done := 0
var _game: Node
var _ranking: Array = []


func _ready() -> void:
	Languages.apply("de")
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	GameManager.set_process(false)
	var tests: Array[Callable] = [_test_bot_kinds, _test_warning, _test_reveal, _test_reveal_all_found, _test_tags, _test_solo_rules, _test_leave]
	for test in tests:
		await test.call()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == tests.size(), "nur %d von %d Prüfungen bis zum Ende gekommen" % [_done, tests.size()])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _equal(value: Variant, wanted: Variant, what: String) -> void:
	_check(value == wanted, "%s: %s statt %s" % [what, value, wanted])


## Runde mit so vielen Spielern; Spieler 1 ist man selbst. seekers_first: 1 sucht im ersten Durchgang, sonst zuletzt.
func _start(count: int, seek_first := true, map := 0) -> void:
	NetworkManager.players.clear()
	GameManager.round_seed = map
	_game = GameScene.instantiate()
	_game.info = Info
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
		_game.players.append(id)
	add_child(_game)
	_ranking = []
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(_game.players, [])
	_game.set_process(false)
	_game.set_physics_process(false)
	_game.start()
	var order: Array[int] = []
	order.assign(range(1, count + 1) if seek_first else range(count, 0, -1))
	_game._order = order
	_game._round = 0
	_game._start_round()


func _stop() -> void:
	_game.free()
	await get_tree().process_frame


## Bis zur Suche vorspulen.
func _seek() -> void:
	_game._process(_game.PREP_TIME + 0.01)
	_game._process(_game.HIDE_TIME + 0.01)
	_equal(_game._state, _game.State.SEEK, "Suche hat begonnen")


## Länger laufen lassen, in Schritten: Je Takt pfeift der Server höchstens einmal.
func _run(seconds: float) -> void:
	for i in int(seconds):
		_game._process(1.0)
	_game._process(0.0)


## Figur versetzen, auch für den Server.
func _put(id: int, pos: Vector3) -> void:
	_game._avatars.get_avatar(id).global_position = pos
	_game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


func _find(victim: int) -> void:
	_put(1, _game._avatars.get_raw_position(victim) + Vector3(1.5, 0, 0))
	_game._rpc_tap(victim)


# --- Bots --------------------------------------------------------------------------------------

func _test_bot_kinds() -> void:
	for map in Maps.IDS.size():
		_start(4, true, map)
		var there := {}
		for body in _game.get_node("World").get_children():
			if body.has_meta("prop_kind"):
				there[body.get_meta("prop_kind")] = true
		_check(there.size() < Props.count(), "Karte %d hat jede Art, der Test prüft nichts" % map)
		for i in 300:
			var spot: Vector3 = _game._prop_spots.pick_random()
			var kind: int = _game._bot_kind(spot)
			_check(there.has(kind), "%s: Bot wird zu %s, das es hier nicht gibt" % [Maps.IDS[map], Props.info(kind)["name"]])
			var size: Vector3 = Props.info(kind)["size"]
			_check(maxf(size.x, size.z) < 4.0, "%s: Bot wird zum Haus" % Maps.IDS[map])
			var near: Array = _game.get_node("World").get_children().filter(func(b: Node3D) -> bool:
				return b.has_meta("prop_kind") and b.get_meta("prop_kind") == kind and b.position.distance_to(spot) < _game.DISGUISE_RANGE)
			_check(not near.is_empty(), "%s: %s steht nirgends in der Nähe" % [Maps.IDS[map], Props.info(kind)["name"]])
		await _stop()
	# Der Weg über die Bot-Steuerung selbst
	_start(4, false, 1)
	_game._avatars.local_avatar.bot = true
	_seek()
	for i in 40:
		_game._disguise.erase(1)
		_game._bot_wait = 0.0
		NetworkManager._last_requests.clear()
		_game._bot_brain(_game._prop_spots[i * 5])
		var kind: int = _game._disguise.get(1, -1)
		_check(kind >= Props.TREE or kind in [6, 8], "Bot im Wald wird zu %s" % (Props.info(kind)["name"] if kind >= 0 else "nichts"))
	await _stop()
	_done += 1


# --- Pfiff ---------------------------------------------------------------------------------------

func _test_warning() -> void:
	_start(4, false)
	_check(_game._hiders.has(1), "man versteckt sich")
	_seek()
	_check(not _game._warning.visible, "Vorwarnung gleich zu Beginn")
	_game._process(14.5)
	_check(not _game._warning.visible, "Vorwarnung zu früh")
	_game._process(1.0) # noch 4,5 s
	_check(_game._warning.visible, "keine Vorwarnung")
	_equal(_game._warning.text(), "Du pfeifst gleich: 5 s", "Vorwarnung")
	_game._process(3.0)
	_equal(_game._warning.text(), "Du pfeifst gleich: 2 s", "Vorwarnung zählt herunter")
	var before: int = _game._points[1]
	_game._process(1.6)
	_game._process(0.0)
	_equal(_game._points[1], before + 1, "der Pfiff kommt, wenn die Vorwarnung abläuft")
	_check(not _game._warning.visible, "Vorwarnung bleibt nach dem Pfiff stehen")
	for i in 3:
		_game._process(16.0)
		_check(_game._warning.visible, "keine Vorwarnung vor Pfiff %d" % (i + 2))
		_game._process(4.1)
	_equal(_game._points[1], before + 4, "Pfiffe je Durchgang")
	_game._process(7.0) # danach ist die Zeit vorher um: kein Pfiff mehr, keine Vorwarnung
	_check(not _game._warning.visible and _game._state == _game.State.SEEK, "Vorwarnung ohne Pfiff")
	await _stop()
	# Sucher bekommen sie nie zu sehen
	_start(4, true)
	_seek()
	_game._process(17.0)
	_check(not _game._warning.visible, "Sucher sieht die Vorwarnung")
	await _stop()
	_done += 1


# --- Auflösung -------------------------------------------------------------------------------------

func _test_reveal() -> void:
	_check(3 * (_game_time() + 90.0) + 20.0 <= Info.max_duration, "drei Durchgänge passen nicht ins Zeitlimit")
	_start(5, true)
	_seek()
	_put(2, Vector3(12, 0, -20))
	_put(3, Vector3(-30, 0, 30))
	_put(4, Vector3(13, 0, -20))
	_put(5, Vector3(35, 0, 5))
	_game._on_disguise(2, 1)
	_game._on_disguise(3, 3)
	_game._process(33.0)
	_find(2)
	_equal(_game._finds, [{ "id": 2, "kind": 1, "pos": Vector3(12, 0, -20), "by": 1, "time": _game._seek_clock }], "gemerkter Fund")
	_put(2, Vector3(0, 0, 0)) # läuft danach als Sucher weiter: zählt nicht
	_game._process(60.0)
	_equal(_game._state, _game.State.END, "Durchgang zu Ende")
	var finds: Array = _game._finds
	_equal(finds.map(func(f: Dictionary) -> int: return f["id"]), [2, 3, 4, 5], "alle Versteckten in der Auflösung")
	_equal([finds[1]["kind"], finds[1]["pos"], finds[1]["by"], finds[2]["kind"]], [3, Vector3(-30, 0, 30), -1, -1], "nicht Gefundene")
	var tags: Node = _game._reveal._tags
	_equal(tags.headline, "Durchgang 1: 3 von 4 nicht gefunden (+4)", "Überschrift")
	_equal(tags.entries.map(func(t: Dictionary) -> String: return "%s: %s, %s" % [t["name"], t["what"], t["note"]]),
			["Spieler 2: Fass, nach 33 s", "Spieler 3: Kürbis, unentdeckt", "Spieler 4: nicht verwandelt, unentdeckt",
			"Spieler 5: nicht verwandelt, unentdeckt"], "Schilder")
	_equal(_game._center_label.text, "", "Text über der Auflösung")
	# Kamera: am Ende liegt die ganze Karte neben der Tafel, die Punkte zeigen auf die Verstecke
	for i in 90:
		_game._reveal._process(1.0 / 60.0)
	var camera: Camera3D = _game._reveal._camera
	_check(camera.current, "Kamera der Auflösung nicht an")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := camera.unproject_position(Vector3(x, 0, z) * Maps.HALF_SIZE)
			_check(at.x > 0 and at.x < _game._board.position.x and at.y > 100 and at.y < 660, "Ecke der Karte nicht im Bild: %s" % at)
	for i in 4:
		_check(camera.unproject_position(finds[i]["pos"]).distance_to(tags.spots[i]) < 2.0, "Punkt %d neben dem Versteck" % i)
	# Nächster Durchgang: alles weg, eigene Kamera wieder an
	_game._process(_game.END_TIME + 0.1)
	_equal([_game._round, _game._reveal._camera, _game._camera.camera.current], [2, null, true], "nach der Auflösung")
	await _stop()
	_done += 1


## Dauer eines Durchgangs ohne die Suche.
func _game_time() -> float:
	var script: Script = preload("res://minigames/verstecken/verstecken.gd")
	var constants := script.get_script_constant_map()
	return constants["PREP_TIME"] + constants["HIDE_TIME"] + constants["END_TIME"]


func _test_reveal_all_found() -> void:
	_start(4, true)
	_seek()
	for id in [2, 3, 4]:
		_put(id, Vector3(id * 6.0, 0, 10))
	for id in [2, 3, 4]:
		_find(id)
	_game._process(0.01)
	_game._process(1.1)
	_equal(_game._state, _game.State.END, "zu Ende, wenn alle gefunden sind")
	_equal(_game._reveal._tags.headline, "Durchgang 1: Alle gefunden!", "Überschrift")
	_check(_game._reveal._tags.entries.all(func(t: Dictionary) -> bool: return t["found"]), "gefunden markiert")
	await _stop()
	_done += 1


## Elf Verstecke, auch dicht beieinander und am Rand: Schilder im Feld, keins über einem anderen oder über einem Punkt.
func _test_tags() -> void:
	var area := Rect2(20, 132, 960, 504)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for run in 200:
		var spots := PackedVector2Array()
		var center := Vector2(rng.randf_range(area.position.x + 200, area.end.x - 200), rng.randf_range(area.position.y, area.end.y))
		for i in 11:
			spots.append(Vector2(rng.randf_range(250, 750), rng.randf_range(area.position.y, area.end.y)) if run % 2 == 0
					else (center + Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 70))).clamp(area.position, area.end))
		var sizes := PackedVector2Array()
		for i in 11:
			sizes.append(Reveal.tag_size("Alexandra-Marie W" if i % 3 == 0 else "Tim", "Verkehrshütchen · unentdeckt" if i % 2 == 0 else "Fass · nach 3 s"))
		var rects: Array[Rect2] = Reveal.place_tags(spots, sizes, area)
		for i in rects.size():
			_check(area.encloses(rects[i]), "Lage %d: Schild %d ragt hinaus" % [run, i])
			for j in i:
				_check(not rects[i].intersects(rects[j]), "Lage %d: Schilder %d und %d übereinander" % [run, i, j])
			if run % 2 == 0:
				_check(rects[i].get_center().distance_to(spots[i]) < 300.0, "Lage %d: Schild %d weit weg" % [run, i])
	# Ganze Texte statt „…“
	var wide := Reveal.tag_size("Tim", "Verkehrshütchen · unentdeckt").x - 40.0
	_check(ThemeDB.fallback_font.get_string_size("Verkehrshütchen · unentdeckt", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= wide, "Schild zu schmal")
	_done += 1


# --- Ablauf ----------------------------------------------------------------------------------------

## Ohne Team-Modus bleibt alles wie vorher: ein Sucher, drei Durchgänge, wer gefunden ist, sucht mit, Punkte wie gehabt.
func _test_solo_rules() -> void:
	_start(5, true)
	_equal([_game._rounds_total, _game._seekers, _game._seek_time()], [3, [1] as Array[int], 90.0], "Ablauf")
	_seek()
	_put(2, Vector3(10, 0, 0))
	_run(35.0)
	_equal(_game._points[2], 1, "Punkt für den Pfiff")
	_find(2)
	_equal([_game._points[1], _game._points[2]], [2, 1 + 2], "Punkte für Fund und Versteck")
	_equal([_game._seekers, _game._avatars.get_avatar(2).visible], [[1, 2] as Array[int], true], "wer gefunden ist, sucht mit")
	_run(56.0)
	_equal(_game._points[3], 4 + 4, "bis zum Schluss versteckt")
	_check(_game._team_scores.is_empty() and _game._board._teams.is_empty(), "Teams ohne Team-Modus")
	for i in 2:
		_game._process(_game.END_TIME + 0.1)
		_equal(_game._seekers, [i + 2] as Array[int], "nächster Sucher")
		_seek()
		_game._process(90.1)
	_game._process(_game.END_TIME + 0.1)
	_equal(_game._state, _game.State.DONE, "Ende nach drei Durchgängen")
	_equal(_ranking.size() > 0 and _ranking[0].has(5), true, "Rangliste %s" % [_ranking])
	await _stop()
	_done += 1


## Geht jemand mitten in der Suche: Gefundene bleiben in der Auflösung, wer versteckt ging, fehlt darin.
func _test_leave() -> void:
	_start(5, true)
	_seek()
	_put(2, Vector3(10, 0, 0))
	_find(2)
	for id in [2, 3]:
		_game.player_names[id] = "Weg %d" % id
		NetworkManager.players.erase(id)
		_game.on_player_left(id)
	_game._process(90.1)
	_equal(_game._reveal._tags.entries.map(func(t: Dictionary) -> String: return t["name"]), ["Weg 2", "Spieler 4", "Spieler 5"], "Auflösung nach Weggang")
	await _stop()
	# Alle Versteckten weg: kurze Meldung statt eines leeren Bilds
	_start(4, true)
	_seek()
	for id in [2, 3, 4]:
		NetworkManager.players.erase(id)
		_game.on_player_left(id)
	_game._process(0.01)
	_game._process(1.1)
	_equal(_game._reveal._tags.headline, "Durchgang 1: Niemand mehr versteckt", "niemand mehr da")
	await _stop()
	_done += 1
