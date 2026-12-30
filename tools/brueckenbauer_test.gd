extends Node
## Test des Minispiels „Brückenbauer“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/brueckenbauer_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/brueckenbauer_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, 16 Karten (Anker, Höhen, Baupläne der Bots, Lösbarkeit, Aussehen, gesperrte Bereiche), Preise und Regeln, Zerlegen gezogener Linien,
## Prüfung durch den Server, Statik (allein bricht die Straße, Dreiecke halten, Seile nur auf Zug, Termiten), eine
## Kolonne (Fahrzeuge, Fahrrad, Rekordname), Rampen (guter und schlechter Sprung, harte Landung, Hinweis, Wertung), freie Sicht auf Figur und Name, ganze Partie bis zur Rangliste, knappes Restgeld, Verlassen, Zeitablauf und 12 Spieler.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/brueckenbauer/brueckenbauer.tscn")
const Game := preload("res://minigames/brueckenbauer/brueckenbauer.gd")
const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Land := preload("res://minigames/brueckenbauer/bruecken_land.gd")
## Je Karte ab der siebten ein Bauplan im Budget, der die ganze Kolonne trägt: [Baustoff, ax, ay, bx, by, …]
const PLANS := "res://tools/bruecken_plaene/plan_%s.txt"
const FIRST_NEW := 6
## Sprungbrücke über die Waldschlucht: Rampe, 3 m Lücke, Landebahn; trägt die ganze Kolonne
const JUMP_PLAN := "res://tools/bruecken_plaene/sprung_wald.txt"
const Statik := preload("res://minigames/brueckenbauer/bruecken_statik.gd")

var _failed := 0
var _checks := 0
var _ranking: Array = []
var _finished_count := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST # ohne Netzwerk: Spieler 1 ist man selbst
	get_window().size = Vector2i(1280, 720)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await get_tree().process_frame
	_test_info()
	_test_maps()
	_test_new_maps()
	_test_rules()
	_test_statics()
	_test_convoy()
	_test_jumps()
	_test_jump_drive()
	await _test_jump_hint()
	await _test_nothing_hidden()
	await _test_jump_game()
	await _test_game()
	await _test_close_money()
	await _test_leaving()
	await _test_twelve()
	await _test_scenes()
	print("brueckenbauer_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _run(map: Dictionary, plan: PackedInt32Array, termites := false) -> Dictionary:
	return Statik.new().run(map, plan, termites)


func _road(map: Dictionary) -> PackedInt32Array:
	var plan := PackedInt32Array()
	for piece: Array in Rules.chain(Rules.Kind.ROAD, Rules.start_point(), Rules.goal_point(map)):
		plan = Rules.with(plan, Rules.Kind.ROAD, piece[0], piece[1])
	return plan


func _test_info() -> void:
	var info := MinigameRegistry.get_info("brueckenbauer")
	_check(info != null and info.supports_solo and not info.supports_teams, "nicht angemeldet oder nicht nur solo")
	_check(info.get_mutation("termiten") != null, "Mutation Termiten fehlt")
	var longest := 0.0
	for map: Dictionary in Rules.MAPS:
		longest = maxf(longest, Game.Spur.leg(map) * Rules.CONVOY.size())
	_check(info.max_duration > Rules.BUILD_TIME + Game.GRACE + Game.PREP + longest + Game.END_DELAY, "Zeitlimit zu knapp")


func _test_maps() -> void:
	_check(Rules.MAPS.size() == 16, "16 Karten")
	_check(Rules.MAPS.filter(func(m: Dictionary) -> bool: return m["goal"] != 0).size() >= 4, "zu wenige Karten mit Höhenunterschied")
	for map: Dictionary in Rules.MAPS:
		for a in Rules.anchors(map):
			_check(Rules.inside(map, a), "%s: Anker %s liegt falsch" % [map["id"], a])
		for level in 3:
			var plan := Rules.bot_plan(map, level)
			_check(Rules.clean(map, plan) == plan, "%s: Bauplan %d verstößt gegen die Regeln" % [map["id"], level])
			var result := _run(map, plan)
			_check(result["crossed"] >= 1, "%s: Bauplan %d trägt nicht einmal den Roller" % [map["id"], level])
			_check(_run(map, plan)["crossed"] == result["crossed"], "%s: Rechnung nicht wiederholbar" % map["id"])
	_check(Rules.map_index(17) == 1 and Rules.map_index(15) == 15 and Rules.map_index(0, "eis") == 3, "Kartenwahl")


## Die Karten ab der siebten: lösbar, aber nicht mit der einfachsten Bot-Brücke; Name, Aussehen und Sperren stimmen.
func _test_new_maps() -> void:
	var names := {}
	for map: Dictionary in Rules.MAPS:
		names[map["name"]] = true
		_check(Land.LOOKS.has(map["id"]), "%s: kein Aussehen" % map["id"])
		_check(map["name"].length() <= 13, "%s: Name zu lang für die Anzeigen" % map["id"])
	_check(names.size() == Rules.MAPS.size(), "Kartennamen doppelt")
	for map: Dictionary in Rules.MAPS.slice(FIRST_NEW):
		var plan := PackedInt32Array(JSON.parse_string(FileAccess.get_file_as_string(PLANS % map["id"])))
		_check(Rules.count(plan) > 0 and Rules.clean(map, plan) == plan, "%s: Musterplan ungültig oder zu teuer" % map["id"])
		_check(_run(map, plan)["crossed"] == Rules.CONVOY.size(), "%s: Musterplan trägt nicht die ganze Kolonne" % map["id"])
		_check(_run(map, Rules.bot_plan(map, 0))["crossed"] < Rules.CONVOY.size(), "%s: zu leicht, einfachste Brücke trägt alles" % map["id"])
	# Gesperrter Bereich [3, -11, 7, -2]: hindurch nicht, am Rand entlang schon, auf den alten Karten ohne Wirkung
	var garden: Dictionary = Rules.MAPS[Rules.map_index(0, "kirsch")]
	var wood := Rules.Kind.WOOD
	_check(Rules.problem(garden, wood, Vector2i(4, -2), Vector2i(4, -5)) == garden["blocked_text"], "Teil ragt in den gesperrten Bereich")
	_check(Rules.problem(garden, Rules.Kind.STEEL, Vector2i(2, -5), Vector2i(4, -1)) != "", "Teil schneidet eine Ecke")
	_check(Rules.problem(garden, wood, Vector2i(4, -2), Vector2i(6, -2)) == "" and Rules.problem(garden, wood, Vector2i(3, -2), Vector2i(3, -6)) == "", "Rand ist erlaubt")
	_check(Rules.in_blocked(garden, Vector2i(5, -5)) and not Rules.in_blocked(garden, Vector2i(3, -5)), "Punkt im gesperrten Bereich")
	_check(Rules.clean(garden, PackedInt32Array([wood, 4, -2, 4, -5])).is_empty(), "der Server nimmt ein gesperrtes Teil an")
	_check(not Rules.blocked(Rules.MAPS[0], Vector2i(4, 0), Vector2i(4, -6)), "alte Karte gesperrt")


func _test_rules() -> void:
	var map: Dictionary = Rules.MAPS[0]
	var a := Vector2i(0, 0)
	_check(Rules.price(Rules.Kind.ROAD, a, Vector2i(2, 0)) == 300, "Straße: 100 € je Meter")
	_check(Rules.price(Rules.Kind.STEEL, a, Vector2i(2, 0), true) < Rules.price(Rules.Kind.STEEL, a, Vector2i(2, 0)), "Termiten: Stahl billiger")
	_check(Rules.problem(map, Rules.Kind.ROAD, a, Vector2i(1, 3)) == "zu steil", "zu steile Straße")
	_check(Rules.problem(map, Rules.Kind.WOOD, a, Vector2i(4, 0)) == "zu lang", "zu langes Holz")
	_check(Rules.problem(map, Rules.Kind.WOOD, a, Vector2i(1, -20)) != "", "Punkt im Fels")
	_check(Rules.chain(Rules.Kind.ROAD, a, Vector2i(8, 0)).size() == 8, "lange Linie wird geteilt")
	_check(Rules.chain(Rules.Kind.ROPE, a, Vector2i(4, 4)).size() == 1, "Seil bleibt ein Stück")
	var plan := Rules.with(PackedInt32Array(), Rules.Kind.WOOD, Vector2i(1, 0), a)
	_check(Rules.part(plan, 0)[1] == a, "a liegt links")
	plan = Rules.with(plan, Rules.Kind.STEEL, a, Vector2i(1, 0))
	_check(Rules.count(plan) == 1 and Rules.part(plan, 0)[0] == Rules.Kind.STEEL, "Baustoff tauschen")
	_check(Rules.count(Rules.without(plan, 0)) == 0, "abreißen")
	# Der Server nimmt nur, was bezahlt und erlaubt ist
	var greedy := PackedInt32Array()
	for x in range(1, 7):
		for y in range(-8, 6):
			greedy.append_array(PackedInt32Array([Rules.Kind.STEEL, x, y, x + 1, y]))
	_check(Rules.cost(Rules.clean(map, greedy)) <= map["budget"], "Budget überzogen")
	_check(Rules.clean(map, PackedInt32Array([9, 0, 0, 1, 0, 0, 0, 0, 5, 0])).is_empty(), "Unsinn angenommen")
	_check(Rules.score(3, 0.0, 0, true) > Rules.score(2, 0.99, 9000, true), "Fahrzeuge zählen zuerst")
	_check(Rules.score(3, 0.2, 500, true) > Rules.score(3, 0.2, 400, true), "dann das Geld")
	_check(Rules.score(0, 0.0, 3000, false) == 0, "nichts gebaut")


func _test_statics() -> void:
	var map: Dictionary = Rules.MAPS[0]
	var road := _road(map)
	_check(_run(map, road)["crossed"] == 0, "Straße allein darf nicht halten")
	_check(_run(map, PackedInt32Array())["reason"] == "loch", "ohne Straße: Loch")
	_check(_run(map, Rules.without(road, 5))["crossed"] == 0, "Lücke in der Straße")
	var braced := Rules.bot_plan(map, 0)
	_check(_run(map, braced)["crossed"] >= 3, "Stützen tragen den Laster")
	_check(_run(map, braced, true)["crossed"] < _run(map, braced)["crossed"], "Termiten schwächen Holz")
	# Ein Seil von oben trägt, dasselbe von unten nicht
	var ice: Dictionary = Rules.MAPS[3]
	var hung := _road(ice)
	for link: Array in [[Vector2i(2, 9), Vector2i(2, 0)], [Vector2i(5, 11), Vector2i(5, 0)], [Vector2i(8, 9), Vector2i(8, 0)]]:
		hung = Rules.with(hung, Rules.Kind.ROPE, link[0], link[1])
	_check(_run(ice, hung)["broken_first"].is_empty(), "Seile halten die Straße")
	var propped := _road(map)
	propped = Rules.with(propped, Rules.Kind.ROPE, Vector2i(4, -6), Vector2i(4, 0))
	_check(_run(map, propped)["crossed"] == 0, "Seil von unten stützt nicht")


func _test_convoy() -> void:
	for i in range(1, Rules.CONVOY.size()):
		_check(Rules.CONVOY[i]["weight"] > Rules.CONVOY[i - 1]["weight"], "%s ist nicht schwerer als sein Vorgänger" % Rules.CONVOY[i]["name"])
	_check(Rules.BIKE["weight"] < Rules.SCOOTER["weight"], "Fahrrad leichter als der Roller")
	# Auch wer gerade nicht mitfährt, muss sich bauen lassen: Die Kolonne ist an einer Zeile umzustellen
	for vehicle: Dictionary in Rules.VEHICLES:
		var node := Game.Spur.Vehicles.make(vehicle, Color.RED)
		_check(node.find_children("*", "MeshInstance3D", true, false).size() > 0, "%s hat kein Modell" % vehicle["name"])
		node.free()
	var bike: Game.Spur.Bike = Game.Spur.Vehicles.make(Rules.BIKE, Color.RED)
	var turn := bike._wheels[0].rotation.z
	var knee: Vector3 = bike._legs[0][1].position
	bike.roll(0.8)
	_check(bike._wheels[0].rotation.z < turn - 1.0, "Räder drehen nach vorn")
	_check(bike._legs[0][1].position.distance_to(knee) > 0.05, "der Fahrer tritt in die Pedale")
	bike.free()
	# Rekorde ohne Elefant getrennt von den alten
	var map: Dictionary = Rules.MAPS[0]
	_check((Rules.record_variant(map) == map["name"]) == Rules.CONVOY.has(Rules.ELEPHANT), "Rekordname: %s" % Rules.record_variant(map))
	# Eine Fahrt abspielen: Jedes Fahrzeug meldet sich einmal, danach sind alle drüben
	var world := Node3D.new()
	add_child(world)
	var spur := Game.Spur.new()
	spur.setup(map, world, Color.RED, -9.0)
	spur.set_plan(Rules.bot_plan(map, 0))
	spur.result = _run(map, spur.plan)
	var seen: Array = []
	spur.started.connect(func(k: int) -> void: seen.append(k))
	var t := -1.0
	while t < spur.duration():
		spur.animate(t)
		t += 0.1
	_check(seen == range(mini(spur.result["crossed"] + 1, Rules.CONVOY.size())), "losgefahren: %s" % [seen])
	_check(spur.crossed == spur.result["crossed"], "drüben: %d statt %d" % [spur.crossed, spur.result["crossed"]])
	world.free()


func _jump_plan() -> PackedInt32Array:
	return PackedInt32Array(JSON.parse_string(FileAccess.get_file_as_string(JUMP_PLAN)))


## Straßenstück anders legen: [Baustoff, ax, ay, bx, by] ersetzt das zwischen a und b.
func _without(plan: PackedInt32Array, a: Vector2i, b: Vector2i) -> PackedInt32Array:
	return Rules.without(plan, Rules.find(plan, a, b))


func _test_jumps() -> void:
	var map: Dictionary = Rules.MAPS[0]
	var good := _jump_plan()
	_check(Rules.clean(map, good) == good, "Sprungbrücke verstößt gegen die Regeln")
	var result := _run(map, good)
	_check(result["jump"] and result["jumps"].size() == 1 and result["crossed"] == Rules.CONVOY.size() and result["reason"] == "",
			"guter Sprung kommt nicht an: %d, %s" % [result["crossed"], result["reason"]])
	_check(var_to_bytes(_run(map, good)) == var_to_bytes(result), "Sprung nicht wiederholbar")
	var jump: Dictionary = result["jumps"][0]
	_check(jump["from"] == Vector2(3.0, 0.5) and jump["to"].x > 6.0 and jump["to"].x < 7.5 and is_zero_approx(jump["to"].y), "Landung: %s" % jump["to"])
	# Lücke zu breit: prallt gegen das nächste Stück; ohne Landebahn: fällt in die Schlucht
	for bad: PackedInt32Array in [_without(good, Vector2i(4, 0), Vector2i(5, 0)), good.slice(0, 4 * Rules.FIELDS)]:
		result = _run(map, bad)
		_check(result["crossed"] == 0 and result["reason"] == "sprung" and result["jump"], "schlechter Sprung: %d, %s" % [result["crossed"], result["reason"]])
		_check(result["progress"] == 0.25, "verfehlter Sprung zählt nur bis zur Rampe")
	# Flache Lücke, fehlendes Stück, nichts gebaut: weiter ein Loch, keine Sprungbrücke
	for hole: PackedInt32Array in [_without(_road(map), Vector2i(4, 0), Vector2i(5, 0)), _road(map).slice(0, 3 * Rules.FIELDS), PackedInt32Array()]:
		var route := Rules.route(map, hole)
		_check(not route["jump"] and not route["whole"] and route["jumps"].is_empty(), "flache Lücke gilt als Sprung")
	_check(_run(map, PackedInt32Array())["reason"] == "loch" and not _run(map, PackedInt32Array())["jump"], "nichts gebaut ist ein Loch")
	# Durchgehende Brücken: kein Sprung, auch wenn daneben etwas nach oben ragt
	for any: Dictionary in Rules.MAPS:
		for level in 3:
			var plan := Rules.bot_plan(any, level)
			var route := Rules.route(any, plan)
			_check(route["whole"] and not route["jump"] and route["path"] == Rules.road_path(any, plan), "%s: Bot-Brücke %d gilt als Sprung" % [any["id"], level])
	_check(not _run(map, Rules.with(Rules.bot_plan(map, 0), Rules.Kind.ROAD, Vector2i(4, 0), Vector2i(5, 2)))["jump"], "Rampe neben durchgehender Straße")
	# Steiler heißt weiter, aber auch härter; die Kante drüben verzeiht wenig
	_check(is_equal_approx(Rules.reach(2.0 / 3.0, 0.0), 2.0 * Rules.reach(1.0 / 3.0, 0.0)), "doppelt so steil, doppelt so weit")
	var free := PackedByteArray()
	var ledge := PackedInt32Array([Rules.Kind.ROAD, 4, 0, 5, 0])
	var from := Vector2(6.0 - Rules.reach(1.0 / 3.0, 0.0), 0.0)
	_check(Rules.flight(map, ledge, free, from - Vector2(0.4, 0.0), 1.0 / 3.0)["lands"], "knapp unter der Kante hüpft das Rad hoch")
	_check(not Rules.flight(map, ledge, free, from - Vector2(0.9, 0.0), 1.0 / 3.0)["lands"], "tiefer prallt es ab")
	_check(not Rules.flight(map, ledge, free, Vector2(3.0, -1.0), 2.0 / 3.0)["lands"], "von unten durch die Straße")
	# Zu harte Landung: auf der Straße bricht das Stück, am Ziel ist das Fahrzeug hin
	var high := good.duplicate()
	high[1 * Rules.FIELDS + 4] = 2
	high[2 * Rules.FIELDS + 4] = 2
	result = _run(map, high)
	_check(result["crossed"] == 0 and result["reason"] == "bruch" and Rules.too_hard(map, result["jumps"][0]), "harte Landung hält: %s" % result["reason"])
	var deep: Dictionary = Rules.MAPS[Rules.map_index(0, "himmel")]
	var far := PackedInt32Array([Rules.Kind.ROAD, 0, 0, 1, 0, Rules.Kind.WOOD, 0, -3, 1, 0])
	for x in range(1, 5):
		far.append_array(PackedInt32Array([Rules.Kind.ROAD, x, 0, x + 1, 0]))
	far.append_array(PackedInt32Array([Rules.Kind.ROPE, 3, 4, 3, 0, Rules.Kind.ROPE, 3, 4, 5, 0, Rules.Kind.ROPE, 3, 4, 2, 0, Rules.Kind.ROPE, 3, 4, 4, 0]))
	far.append_array(PackedInt32Array([Rules.Kind.ROAD, 5, 0, 6, 1, Rules.Kind.ROPE, 7, 1, 6, 1]))
	result = _run(deep, far)
	_check(result["crossed"] == 0 and result["reason"] == "hart", "Sturz auf den Boden am Ziel: %s" % result["reason"])
	# Beim Aufkommen drückt die Achse stärker
	var soft := Statik.new()
	soft._prepare(map, good, false)
	var route := Rules.route(map, good)
	soft._jumps = route["jumps"]
	var weights: Array = []
	for x: float in [5.0, jump["to"].x + 0.1, jump["to"].x + Rules.JUMP_IMPACT_LENGTH + 0.1]:
		var loads := {}
		soft._load(loads, route["path"], x, 1.0)
		weights.append(loads.values().reduce(func(sum: float, w: float) -> float: return sum + w, 0.0))
	_check(weights[0] == 0.0 and weights[1] > 1.5 and is_equal_approx(weights[2], 1.0), "Last im Flug, bei der Landung, danach: %s" % [weights])


## Die Fahrt zeigt, was gerechnet wurde: fliegen, landen, abstürzen.
func _test_jump_drive() -> void:
	var map: Dictionary = Rules.MAPS[0]
	var good := _jump_plan()
	for plan: PackedInt32Array in [good, _without(good, Vector2i(4, 0), Vector2i(5, 0)), good.slice(0, 4 * Rules.FIELDS)]:
		var world := Node3D.new()
		add_child(world)
		var spur := Game.Spur.new()
		spur.setup(map, world, Color.RED, -6.0)
		spur.set_plan(plan)
		spur.result = _run(map, plan)
		var seen := { "jumped": 0, "landed": 0, "crashed": 0, "passed": 0, "splashed": 0 }
		spur.jumped.connect(func(_at: Vector3) -> void: seen["jumped"] += 1)
		spur.landed.connect(func(_at: Vector3, _k: int) -> void: seen["landed"] += 1)
		spur.crashed.connect(func(_at: Vector3) -> void: seen["crashed"] += 1)
		spur.passed.connect(func(_k: int) -> void: seen["passed"] += 1)
		spur.splashed.connect(func(_at: Vector3) -> void: seen["splashed"] += 1)
		var t := -1.0
		var last := Vector3.ZERO
		var steady := true
		while t < spur.duration():
			spur.animate(t)
			var bike: Node3D = spur.vehicles[0]
			if t > 0.0 and bike.visible and last != Vector3.ZERO:
				steady = steady and bike.position.distance_to(last) < 1.0
			last = bike.position if bike.visible else Vector3.ZERO
			t += 0.05
		var all: int = Rules.CONVOY.size() if spur.result["crossed"] > 0 else 0
		_check(seen["jumped"] == maxi(all, 1) and seen["landed"] == all and seen["passed"] == all, "Flug: %s" % seen)
		_check(seen["crashed"] == (0 if all > 0 else 1) and seen["splashed"] == seen["crashed"] and spur.down == (all == 0), "Absturz: %s" % seen)
		_check(steady, "das Fahrrad springt im Bild")
		world.free()


## Der Hinweis „ohne Garantie“ steht beim Bauen und vor der Kolonne, aber nur bei Sprungbrücken.
func _test_jump_hint() -> void:
	var good := _jump_plan()
	var cases := [[good, true], [_without(good, Vector2i(4, 0), Vector2i(5, 0)), true], [Rules.bot_plan(Rules.MAPS[0], 1), false],
			[_road(Rules.MAPS[0]).slice(0, 3 * Rules.FIELDS), false], [_road(Rules.MAPS[0]), false]]
	for i in cases.size():
		var game := _start(2, "wald")
		await _physics(1)
		game._bau.use_plan(cases[i][0])
		for wait in 300:
			await get_tree().process_frame
			if not game._bau._checked.is_empty():
				break
		await get_tree().process_frame
		var warned: bool = game._bau._money.verdict == tr("Rampe: Sprung ohne Garantie!")
		_check(warned == cases[i][1], "Hinweis beim Bauen, Fall %d: %s" % [i, game._bau._money.verdict])
		if warned: # keine Zusage: weder Haken noch Kreuz
			_check(game.convoy_bar().states.all(func(s: int) -> bool: return s == 0), "Fall %d: Fahrzeuge schon abgehakt" % i)
		game.server_plan(1, cases[i][0])
		game._server_end_build()
		game._update_hud()
		_check((game._title.text == "Sprungbrücke: keine Garantie!") == cases[i][1], "Hinweis vor der Fahrt, Fall %d: %s" % [i, game._title.text])
		game.queue_free()
		await _physics(1)


## Beim Bauen liegt auf keiner Karte und in keinem Bildformat eine Anzeige auf der eigenen Figur, ihrem Namen oder einem Ankerpunkt.
func _test_nothing_hidden() -> void:
	var old: String = NetworkManager.players[1]["name"]
	NetworkManager.players[1]["name"] = "Alexandra Mey 01" # länger darf ein Name nicht sein
	for language: String in ["de", "en"]:
		Languages.apply(language)
		for canvas: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1280, 960), Vector2i(1280, 1024), Vector2i(1720, 720), Vector2i(2560, 720)]:
			get_window().size = canvas
			await get_tree().process_frame
			for map: Dictionary in Rules.MAPS:
				var game := _start(3, map["id"], "", true) # die eigene Bahn vorn, die anderen sind dahinter zu sehen
				game.help.clear()
				await _physics(1)
				game._place_camera(1.0)
				game._bau._update_hud()
				var what := "%s, %s, %dx%d" % [map["id"], language, canvas.x, canvas.y]
				var screen := get_viewport().get_visible_rect()
				var boards := { "Geld": game._bau._money, "Baustoffe": game._bau._tools, "Probefahrt": game._bau._test_button, "Kolonne": game._convoy }
				var names := boards.keys()
				for i in names.size():
					var rect: Rect2 = boards[names[i]].get_global_rect()
					_check(screen.encloses(rect), "%s: %s ragt aus dem Bild" % [what, names[i]])
					for j in i:
						_check(not rect.intersects(boards[names[j]].get_global_rect()), "%s: %s liegt auf %s" % [what, names[i], names[j]])
				for id: int in game.spuren:
					var shown: bool = game.spuren[id].characters[id].get_node("Model/NameTag").visible
					_check(shown == (id == 1), "%s: Name an Bahn %d %s" % [what, id, "liegt auf dem eigenen" if shown else "fehlt"])
				var camera: Camera3D = game.camera()
				var figure: Character = game.spuren[1].characters[1]
				var body := Rect2(camera.unproject_position(figure.global_position), Vector2.ZERO)
				for x: float in [-0.45, 0.45]:
					body = body.expand(camera.unproject_position(figure.global_position + Vector3(x, 2.0, 0)))
				var tag: Label3D = figure.get_node("Model/NameTag")
				var letter := tag.pixel_size * screen.size.y / (2.0 * tan(deg_to_rad(camera.fov / 2.0)))
				var size := ThemeDB.fallback_font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size) * letter
				var plate := Rect2(camera.unproject_position(tag.global_position) - size / 2.0 + Vector2(tag.offset.x, -tag.offset.y) * letter, size)
				_check(screen.encloses(plate) and screen.encloses(body), "%s: Name oder Figur ragt aus dem Bild (%s, %s)" % [what, plate, body])
				for board: String in boards:
					var rect: Rect2 = boards[board].get_global_rect()
					_check(not rect.intersects(plate) and not rect.intersects(body), "%s: %s liegt auf der eigenen Figur" % [what, board])
					for point: Vector2i in Rules.anchors(map):
						_check(not rect.has_point(game._bau._screen(Rules.world(point))), "%s: %s liegt auf Anker %s" % [what, board, point])
				# Die längste Meldung passt in die Tafel
				if canvas.y == 720 and map["id"] == "wald":
					for text: String in ["Zieh eine Straße zur anderen Seite!", "Rampe: Sprung ohne Garantie!", "Die Straße ist noch nicht durchgehend",
							"Hält sich nicht einmal selbst!", "Trägt alles! Jetzt noch sparen"]:
						var letters: int = game._bau._money.verdict_size(tr(text))
						var wide := ThemeDB.fallback_font.get_string_size(tr(text), HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
						_check(letters >= 13 and wide <= game._bau._money.size.x - 28.0, "%s: „%s“ passt nicht in die Geld-Tafel (Schrift %d, %.0f breit)" % [what, tr(text), letters, wide])
				game.queue_free()
				await get_tree().process_frame
	Languages.apply("de")
	get_window().size = Vector2i(1280, 720)
	NetworkManager.players[1]["name"] = old
	await _physics(1)


## Gewertet wie immer: Der gelungene Sprung gewinnt über das gesparte Geld, der verfehlte verliert gegen jede stehende Brücke.
func _test_jump_game() -> void:
	var game := _start(4, "wald")
	var good := _jump_plan()
	game.server_plan(1, Rules.bot_plan(game.map, 1))
	game.server_plan(2, good)
	game.server_plan(3, _without(good, Vector2i(4, 0), Vector2i(5, 0)))
	game.server_plan(4, good)
	game.time_left = 0.0
	for i in 60:
		await get_tree().physics_frame
	_check(game.spuren[1].result["crossed"] == Rules.CONVOY.size(), "Vergleichsbrücke trägt nicht")
	game._drive_time = game._drive_end + Game.END_DELAY
	await _physics(3)
	_check(_ranking == [[2, 4], [1], [3]], "Wertung mit Sprung: %s" % [_ranking])
	game.queue_free()
	await _physics(2)


func _start(count: int, map: String, mutation := "", own_front := false) -> Game:
	_ranking = []
	_finished_count = 0
	for i in Rules.MAPS.size():
		if Rules.MAPS[i]["id"] == map:
			GameManager.round_seed = i
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	if own_front:
		game.players.reverse()
	game.info = MinigameRegistry.get_info("brueckenbauer")
	game.mutation = mutation
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finished_count += 1)
	game.setup(game.players, [])
	game.start()
	return game


func _test_game() -> void:
	var game := _start(4, "wald")
	await _physics(2)
	_check(game.map["id"] == "wald" and game.spuren.size() == 4, "Karte und Spuren")
	game.server_plan(1, Rules.bot_plan(game.map, 1))
	game.server_plan(2, _road(game.map))
	game.server_plan(3, Rules.bot_plan(game.map, 0))
	game.server_plan(3, PackedInt32Array([1, 2, 3])) # kaputte Daten ändern nichts
	game.time_left = 0.0
	for i in 60:
		await get_tree().physics_frame
	_check(game.phase == Game.Phase.DRIVE, "Fahrt beginnt")
	_check(game.spuren[1].result["crossed"] >= 3 and game.spuren[2].result["crossed"] == 0, "Ergebnisse")
	game.server_plan(2, Rules.bot_plan(game.map, 1))
	_check(game._plans[2] == _road(game.map), "nach der Bauzeit kein Bau")
	game._drive_time = game._drive_end + Game.END_DELAY
	await _physics(3)
	_check(_finished_count == 1 and _ranking.size() >= 3, "Partie beendet: %s" % [_ranking])
	_check(_ranking[-1] == [4], "wer nichts baut, ist Letzter: %s" % [_ranking])
	game.queue_free()
	await _physics(2)


## Wenige Euro Unterschied entscheiden, geteilt wird der Platz nur bei gleichem Ergebnis.
func _test_close_money() -> void:
	var game := _start(5, "wald")
	var plan := Rules.bot_plan(game.map, 0)
	# Dieselbe Brücke mit einem Holz ohne Last: das kürzere kostet 10 € weniger
	var short_wood := Rules.with(plan, Rules.Kind.WOOD, Rules.start_point(), Vector2i(1, 1))
	var long_wood := Rules.with(plan, Rules.Kind.WOOD, Rules.start_point(), Vector2i(1, 2))
	game.server_plan(1, long_wood)
	game.server_plan(2, short_wood)
	game.server_plan(3, long_wood)
	game.server_plan(4, _road(game.map))
	game.time_left = 0.0
	for i in 60:
		await get_tree().physics_frame
	var results: Array = [1, 2, 3].map(func(id: int) -> Dictionary: return game.spuren[id].result)
	_check(results.all(func(r: Dictionary) -> bool: return r["crossed"] >= 3 and r["crossed"] == results[0]["crossed"] and r["progress"] == results[0]["progress"]),
			"knapp: Brücken tragen verschieden viel")
	_check(results[0]["cost"] - results[1]["cost"] == 10 and results[0]["cost"] == results[2]["cost"],
			"knapp: Kosten %s" % [results.map(func(r: Dictionary) -> int: return r["cost"])])
	game._drive_time = game._drive_end + Game.END_DELAY
	await _physics(3)
	_check(_ranking == [[2], [1, 3], [4], [5]], "knapp: Wertung %s" % [_ranking])
	game.queue_free()
	await _physics(2)


func _test_leaving() -> void:
	var game := _start(3, "vulkan")
	game.server_plan(2, Rules.bot_plan(game.map, 1))
	game.on_player_left(2)
	game.force_finish()
	_check(_finished_count == 1 and _ranking[-1] == [2], "Gegangener ist Letzter: %s" % [_ranking])
	game.force_finish()
	_check(_finished_count == 1, "doppelt beendet")
	game.queue_free()
	await _physics(2)
	game = _start(2, "eis")
	game.on_player_left(1)
	game.on_player_left(2)
	_check(_finished_count == 1, "alle weg: Ende")
	game.queue_free()
	await _physics(2)


func _test_twelve() -> void:
	var game := _start(12, "himmel", "termiten")
	for id in range(1, 13):
		game.server_plan(id, Rules.bot_plan(game.map, id % 3, true))
	game.time_left = 0.0
	for i in 60:
		await get_tree().physics_frame
	game._drive_time = game._drive_end + Game.END_DELAY
	await _physics(3)
	var all: Array = []
	for place: Array in _ranking:
		all.append_array(place)
	all.sort()
	_check(all == range(1, 13), "alle zwölf gewertet")
	game.queue_free()
	await _physics(2)


## Jede neue Karte einmal mit zwölf Spielern aufbauen und Bild für Bild bewegen (Boote, Bahnen, Geysire).
func _test_scenes() -> void:
	for map: Dictionary in Rules.MAPS.slice(FIRST_NEW):
		var game := _start(12, map["id"])
		await _physics(2)
		_check(game.map["id"] == map["id"] and game.spuren.size() == 12, "%s: Aufbau" % map["id"])
		_check(game._land.deko is Land.Biome, "%s: keine Deko" % map["id"])
		game._land.deko.animate(5.0)
		if map.has("blocked"):
			var moving: Array = game._land.deko._riders + game._land.deko._jets
			_check(not moving.is_empty(), "%s: im gesperrten Bereich bewegt sich nichts" % map["id"])
		game.queue_free()
		await _physics(2)
