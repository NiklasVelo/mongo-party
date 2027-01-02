extends Node
## Ortsnamen auf der Karte von Mongo Royale: Jeder Ort heißt in beiden Sprachen etwas mit Stabreim, die Schilder
## überlappen sich nie und weichen Figuren aus, und die Karte wird im Flug und mit M groß.
##   godot --headless --path . res://tools/royale_orte_test.tscn

const CmdLine := preload("res://core/cmdline.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrMinimap := preload("res://minigames/battle_royale/br_minimap.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const LANGUAGES: Array[String] = ["de", "en"]

var _failed := 0
var _checks := 0
var _done := false


func _ready() -> void:
	PartyTheme.install() # sonst misst der Test eine andere Schrift, als das Spiel zeigt
	for language in LANGUAGES:
		Languages.apply(language)
		_test_names(language)
		await _test_layout(language)
	Languages.apply("de")
	await _test_game()
	_check(_done, "nicht bis zum Ende gekommen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _test_names(language: String) -> void:
	var seen := {}
	for place in BrPlaces.PLACES:
		var text := Loc.t(place["name"])
		_check(text != "" and not seen.has(text), "%s: Ort %s ohne eigenen Namen" % [language, place["id"]])
		seen[text] = true
		if language != "de":
			_check(text != place["name"], "%s: Ort %s ist nicht übersetzt" % [language, place["id"]])
		var words := text.replace("-", " ").split(" ", false)
		_check(words.size() >= 2 and Array(words).all(func(w: String) -> bool: return w[0].to_lower() == words[0][0].to_lower()),
				"%s: „%s“ ist kein Stabreim" % [language, text])
		_check(BrPlaces.lines(text).size() == 2 and "".join(BrPlaces.lines(text)).replace(" ", "") == text.replace(" ", ""),
				"%s: „%s“ falsch umgebrochen: %s" % [language, text, BrPlaces.lines(text)])
	# Jedes Gebiet und jede eingeebnete Fläche der Insel hat ihren Ort
	var map := BrMap.new()
	var covered := {}
	for place in BrPlaces.PLACES:
		covered[map.biome_at(place["at"].x, place["at"].y)] = true
	_check(covered.size() == BrMap.Biome.size(), "Gebiete ohne Ort: %s" % [covered.keys()])
	for pad: Array in BrMap.PADS:
		_check(BrPlaces.PLACES.any(func(p: Dictionary) -> bool: return pad[0].distance_to(p["at"]) < 15.0), "Kein Ort bei %s" % pad[0])


## Viele zufällige Lagen in jeder Schriftgröße, immer mit der Lage davor als Ausgangspunkt.
func _test_layout(language: String) -> void:
	var minimap := BrMinimap.new()
	add_child(minimap)
	minimap.set_process(false)
	await get_tree().process_frame
	_check(minimap.place_plates(BrPlaces.FONT_SIZE).is_empty(), "Namen auf der kleinen Karte")
	minimap.big = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var board := Rect2(Vector2.ZERO, Vector2(BrMinimap.BIG_SIZE, BrMinimap.BIG_SIZE))
	var hidden := 0
	var overlaps := 0
	var outside := 0
	var far := 0
	for font_size in range(BrPlaces.FONT_SIZE, BrPlaces.FONT_MAX + 1):
		# Die Ausgangslage (alle am Ort selbst) ist schon frei von Überlappungen, darauf baut arrange()
		var homes: Array[Rect2] = []
		for i in BrPlaces.PLACES.size():
			var size := BrPlaces.plate_size(minimap.get_theme_default_font(), Loc.t(BrPlaces.PLACES[i]["name"]), font_size)
			homes.append(BrPlaces.plate_rect(BrPlaces.PLACES[i], Vector2.ZERO, size, BrMinimap.BIG_SIZE))
		_check(not BrPlaces._overlapping(homes), "%s: Ausgangslage überlappt bei Schrift %d: %s" % [language, font_size, homes])
		for round_index in 60:
			var spot := func() -> Vector2: return Vector2(rng.randf_range(-120, 120), rng.randf_range(-120, 120))
			var own: Vector2 = spot.call()
			minimap.show_own = true
			minimap.own_pos = Vector3(own.x, 0, own.y)
			minimap.zone = [spot.call() * 0.5, rng.randf_range(0, 125)]
			minimap.next = [spot.call() * 0.5, rng.randf_range(0, 70)]
			minimap.route = [spot.call(), spot.call()] if round_index % 2 else []
			minimap.drops = [spot.call()]
			minimap.mates = [[spot.call(), Color.RED, false], [spot.call(), Color.BLUE, true]]
			var plates := minimap.place_plates(font_size)
			_check(plates.size() == BrPlaces.PLACES.size(), "%s: %d Schilder" % [language, plates.size()])
			for i in plates.size():
				var rect: Rect2 = plates[i]["rect"]
				outside += int(not board.encloses(rect))
				far += int(rect.get_center().distance_to(minimap._to_map(BrPlaces.PLACES[i]["at"])) > 110.0)
				hidden += int(rect.has_point(minimap._to_map(own)))
				for k in i:
					overlaps += int(rect.intersects(plates[k]["rect"]))
	_check(overlaps == 0, "%s: %d Überlappungen von Schildern" % [language, overlaps])
	_check(outside == 0, "%s: %d Schilder ragen aus der Karte" % [language, outside])
	_check(far == 0, "%s: %d Schilder stehen weit weg von ihrem Ort" % [language, far])
	_check(hidden == 0, "%s: %d-mal steht der eigene Pfeil auf einem Namen" % [language, hidden])
	# Ändert sich nichts, bleibt alles stehen
	_check(minimap.place_plates(20) == minimap.place_plates(20), "Schilder zappeln")
	# Kleines Fenster (640 x 360): mindestens MIN_PIXELS auf dem Bildschirm
	_check(BrPlaces.font_size(0.5) * 0.5 >= BrPlaces.MIN_PIXELS and BrPlaces.font_size(1.0) == BrPlaces.FONT_SIZE, "Schriftgröße im kleinen Fenster")
	minimap.free()


## In der echten Runde: im Flug groß, nach der Landung klein, M schaltet um.
func _test_game() -> void:
	# Dieselben Knoten wie im Spiel: Minispiele hängen unter Main/World
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false)
	GameManager.rounds_total = 9
	CmdLine.get_args()["minigame"] = "battle_royale"
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.players.clear()
	for id in [1, 2]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	CmdLine.get_args()["mode"] = "solo"
	CmdLine.get_args()["mutation"] = "aus"
	GameManager._start_round()
	for i in 300:
		if is_instance_valid(GameManager.minigame) and GameManager.minigame.get("_minimap") != null:
			break
		await get_tree().physics_frame
	var game: Node = GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set_process(false)
	game.set_physics_process(false)
	var minimap: Control = game._minimap
	game._process(0.016)
	_check(minimap.big and minimap.size.x == BrMinimap.BIG_SIZE, "Karte ist im Flugzeug nicht groß")
	_check(game._map_note.text == "M: Karte kleiner", "Hinweis: %s" % game._map_note.text)
	var view := minimap.get_viewport_rect()
	_check(view.encloses(minimap.get_global_rect()) and minimap.global_position.x > view.get_center().x, "Karte ragt hinaus oder in die Mitte: %s" % minimap.get_global_rect())
	_check(not minimap.get_global_rect().intersects(Rect2(game._map_note.global_position, game._map_note.size)), "Hinweis liegt auf der Karte")
	game._phase[1] = game.Phase.GROUND
	game._own_air = false
	game._process(0.016)
	_check(not minimap.big and minimap.size.x == BrMinimap.SIZE, "Karte bleibt nach der Landung groß")
	for expected: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_M
		key.pressed = true
		game._unhandled_input(key)
		game._process(0.016)
		_check(minimap.big == expected, "M schaltet die Karte nicht um")
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	_done = true
