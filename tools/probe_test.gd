extends Node
## Test der Probephase (minigames/shared/practice.gd) und der Modi, die eine haben, ohne Fenster:
##   godot --headless --path . res://tools/probe_test.tscn
## Prüft: Sie kommt nur, wenn ein Teilnehmer den Modus noch nicht kennt. In der Probe scheidet niemand aus, niemand bekommt
## Punkte oder einen Rekord, und das Zeitlimit der Runde wird um genau ihre Dauer länger. Danach steht alles wie bei einem
## Start ohne Probe. Geht jemand mittendrin, geht es weiter; bleibt nur einer übrig oder endet die Runde von außen, ist
## auch die Probe weg. Dazu, was jede Probe zeigt: richtig gemacht, falsch gemacht.
## Endet mit 0 (alles gut) oder 1.
## Testlauf-Teile: 4

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PirateRules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const KitchenRules := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const Lesson := preload("res://minigames/stichfest/lehrstich.gd")
const UbootRules := preload("res://minigames/uboot_flut/uboot_rules.gd")

const MODES: Array[String] = ["showdown", "mongo_fighters", "woolblock", "uboot_flut", "spelling_bee",
		"hot_potato", "stichfest", "mongo_kueche", "piratenschiffe"]
## Hier beginnt die echte Runde im selben Augenblick, in dem die Probe endet: Verglichen wird ihr erster Stand.
const AT_ONCE: Array[String] = ["showdown", "mongo_fighters", "stichfest", "mongo_kueche", "piratenschiffe"]
## Dieselben Modi mit Mutation, die in die Probe hineinspielt
const MUTATED := [["showdown", "zu_pferd"], ["woolblock", "falsche_farbe"], ["spelling_bee", "gleichzeitig"],
		["spelling_bee", "schwaebisch"], ["spelling_bee", "zeichensalat"],
		["hot_potato", "doppelt_heiss"], ["stichfest", "drehwind"], ["stichfest", "langfinger"], ["piratenschiffe", "ueberlaeufer"]]
const SPEED := 10

var _failed := 0
var _checks := 0
var _results: Array = []
var _mutation := ""
var _seed := 5
var _known: Array[String] = [] # was der Spieler hier schon kennt (GameHelp.mark_seen)
var _world: Node3D


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	# Zeitraffer mit denselben Physikschritten wie im Spiel
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = 60 * SPEED
	# Höchstens 1/6 s Spielzeit je Bild: Auf vollem Rechner läuft der Zeitraffer dann langsamer, statt dass zwischen zwei
	# Bildern eine ganze Sekunde vergeht. Practice zählt je Bild, _until je Physikschritt; mit 64 lagen beide so weit auseinander.
	Engine.max_physics_steps_per_frame = SPEED
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	var jobs: Array[Callable] = [_test_newcomers, _test_early_end]
	for id in MODES:
		jobs.append(func() -> void:
			await _test_mode(id, 4)
			await _test_mode(id, 12)
			await _test_leaving(id)
			await _test_abort(id))
	for entry: Array in MUTATED:
		jobs.append(func() -> void:
			_mutation = entry[1]
			await _test_mode(entry[0], 5)
			_mutation = "")
	jobs.append_array([_test_showdown, _test_fighters, _test_woolblock, _test_uboot, _test_spelling, _test_potato, _test_stichfest,
			_test_kitchen, _test_pirates])
	var part := CmdLine.get_value("teil", "1/1").split("/")
	for i in jobs.size():
		if i % part[1].to_int() == part[0].to_int() - 1:
			await jobs[i].call()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


## Wartet, bis condition gilt; false nach so vielen Sekunden Spielzeit.
func _until(condition: Callable, seconds := 40.0) -> bool:
	var left := seconds
	while left > 0.0:
		if condition.call():
			return true
		await get_tree().physics_frame
		left -= 1.0 / 60.0
	return condition.call()


## Runde wie im GameManager bis kurz vor start(). newcomer: Kennt der Spieler hier (ID 1) den Modus noch nicht?
func _setup(id: String, count: int, newcomer: bool) -> Minigame:
	Practice.test_mode = 1 if newcomer else 0
	GameHelp.forget_all()
	for key in _known:
		GameHelp.mark_seen(key)
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for i in range(1, count + 1):
		NetworkManager.players[i] = { "name": "Spieler %d" % i, "color": i - 1, "ready": true, "order": i, "cosmetics": {} }
		ids.append(i)
	GameManager.phase = GameManager.Phase.INTRO
	GameManager.participants = ids
	GameManager.minigame_id = id
	GameManager.round_seed = _seed
	var info := MinigameRegistry.get_info(id)
	var game: Minigame = load(info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = info
	game.mutation = _mutation
	game.players = ids.duplicate()
	for other in ids:
		game.player_names[other] = "Spieler %d" % other
	_results.clear()
	game.finished.connect(func(ranking: Array) -> void: _results.append(ranking))
	# Nur Team: reihum in zwei Teams
	if not info.supports_solo:
		game.teams = [ids.filter(func(i: int) -> bool: return i % 2 == 1), ids.filter(func(i: int) -> bool: return i % 2 == 0)]
	GameManager.teams = game.teams
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, game.teams)
	return game


func _go(game: Minigame) -> void:
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = game.info.max_duration
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()


func _start(id: String, count := 4, newcomer := true) -> Minigame:
	var game := _setup(id, count, newcomer)
	_go(game)
	return game


func _drop(game: Minigame) -> void:
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.free()
	await _frames(1)


func _leave(game: Minigame, id: int) -> void:
	NetworkManager.players.erase(id)
	game.on_player_left(id)


## Bei Mongo Fighters kommt die Probe nach der Heldenwahl: gleich alle bestätigen.
func _choose_heroes(game: Minigame) -> void:
	if game.info.id == "mongo_fighters":
		for id in game.players:
			game._locked[id] = true


# --- Der Baustein ----------------------------------------------------------------------------------

func _test_newcomers() -> void:
	# Alle kennen es: nichts, auch kein längeres Zeitlimit
	var game := _start("woolblock", 4, false)
	_check(not game._practice.wanted() and not game._practice.running, "Probe, obwohl alle den Modus kennen")
	_check(GameManager._phase_time_left == game.info.max_duration, "Zeitlimit ohne Probe verändert")
	await _drop(game)
	# Ohne Bildschirm und ohne Schalter nie (Tests anderer Modi)
	Practice.test_mode = -1
	_check(not Practice.is_newcomer("gibt_es_nicht"), "Probe in einem Test ohne Bildschirm")
	# Einer von vielen ist neu
	game = _setup("woolblock", 4, true)
	_check(game._practice.is_new_here and game._practice._newcomers.keys() == [1], "Meldung des Neulings fehlt")
	_go(game)
	_check(game._practice.running, "keine Probe für einen Neuling")
	_check(not GameHelp.is_new("woolblock"), "nach der Probe immer noch Neuling")
	_check(game._practice._tape.visible and game._practice._sign.visible and game._practice.visible, "Absperrband oder Schild fehlt")
	_check(is_equal_approx(GameManager._phase_time_left, game.info.max_duration + game._practice.left + Practice.GO_TIME),
			"Zeitlimit nicht um die Probe verlängert")
	# Wer sich erst jetzt meldet, ändert nichts mehr
	game._practice._newcomers.clear()
	game._practice._rpc_newcomer()
	_check(game._practice._newcomers.is_empty(), "Meldung nach dem Start zählt noch")
	await _drop(game)
	# Der Neuling geht noch im Ladescreen: keine Probe
	game = _setup("woolblock", 4, false)
	game._practice._newcomers[3] = true
	_check(game._practice.wanted(), "Neuling auf einem anderen Rechner zählt nicht")
	NetworkManager.players.erase(3)
	_go(game)
	_check(not game._practice.running, "Probe, obwohl der einzige Neuling weg ist")
	await _drop(game)
	# Zuschauer melden sich nicht
	game = _setup("woolblock", 3, false)
	game.players = [2, 3] as Array[int]
	game._practice._rpc_newcomer()
	_check(game._practice._newcomers.is_empty(), "Zuschauer löst eine Probe aus")
	await _drop(game)


func _test_early_end() -> void:
	var game := _start("showdown", 3)
	game._practice.done()
	await _frames(3)
	_check(game._practice.running and game._practice.left > 5.0, "endet, bevor alle fertig sind")
	game._practice._done[2] = true
	_leave(game, 3) # Wer weg ist, auf den wartet keiner
	_check(await _until(func() -> bool: return not game._practice.running, Practice.DONE_TIME + 0.5), "wartet, obwohl alle fertig sind")
	await _drop(game)


# --- Jeder Modus mit Probe ---------------------------------------------------------------------------

## Womit man sieht, ob die Runde noch unberührt ist.
func _snapshot(game: Minigame) -> Dictionary:
	var state := { "finished": _results.size(), "record": game._record_entries.size(), "board": game._board_entries.size() }
	match game.info.id:
		"showdown":
			state["score"] = game._score.duplicate()
			state["next"] = game._next_round.duplicate()
			state["byes"] = game._byes.duplicate()
		"mongo_fighters":
			state["score"] = game._score.duplicate()
			state["round"] = game._round_no
			state["out"] = game._out.duplicate()
			state["heroes"] = game._heroes.duplicate()
			state["shots"] = game._shots.size()
			state["counts"] = game.event_counts.duplicate()
		"woolblock":
			state["alive"] = game._alive.duplicate()
			state["out"] = game._out_round.duplicate()
			state["round"] = game._round
			state["layout"] = game._layout.duplicate()
			state["last"] = game._last_color
			state["blocks"] = game._bodies.all(func(b: Node3D) -> bool: return b.visible and b.collision_layer == 1)
		"uboot_flut":
			state["alive"] = game._alive.duplicate()
			state["out"] = game._out_round.duplicate()
			state["round"] = game._round
			state["flooded"] = game._flooded.duplicate()
			state["used"] = game._valve_used.duplicate()
		"spelling_bee":
			state["alive"] = game._rules.alive.duplicate()
			state["round"] = game._rules.round_no
			state["scores"] = game._rules.scores()
			state["out"] = game._out.duplicate()
		"hot_potato":
			state["alive"] = game._alive.duplicate()
			state["out"] = game._out_order.duplicate()
			state["spuds"] = game._spuds.map(func(s: RefCounted) -> Array: return [s.holder, s.last_giver, s.heat, s.node.visible])
			state["stamina"] = game._stamina
			state["time"] = game._elapsed
			state["home"] = _place(game._avatars.local_avatar.global_position)
		"stichfest":
			state["round"] = game._round
			state["scores"] = game._scores.duplicate()
			state["hands"] = game._hands.duplicate(true)
			state["own"] = game._my_hand.duplicate(true)
			state["bids"] = game._bids.duplicate()
			state["tricks"] = game._tricks.duplicate()
			state["table"] = game._table_entries.duplicate(true)
			state["trump"] = game._trump
		"mongo_kueche":
			state["items"] = game.items.duplicate(true)
			state["held"] = game.held.duplicate()
			state["orders"] = game.orders.duplicate(true)
			state["scores"] = game.raw_scores.duplicate()
			state["served"] = game.served.duplicate()
			state["home"] = _place(game._avatars.local_avatar.global_position)
		"piratenschiffe":
			state["people"] = game._people.keys().map(func(p: int) -> Array:
				var one: Dictionary = game._people[p]
				return [p, one["home"], one["ship"], one["deck"], one["station"], one["hp"], one["alive"]])
			state["ships"] = game._ships.map(func(s: Dictionary) -> Array: return [s["pos"], s["yaw"], s["hp"], s["owner"], s["reload"].duplicate()])
			state["hits"] = game._hits.duplicate()
			state["balls"] = game._balls.size()
			state["counts"] = game.event_counts.duplicate()
	return state


func _place(at: Vector3) -> Vector2:
	return Vector2(snappedf(at.x, 0.1), snappedf(at.z, 0.1))


## Hat die echte Runde begonnen?
func _is_real(game: Minigame) -> bool:
	match game.info.id:
		"showdown":
			return game._state == game.State.INTRO and game._duel.size() == 2
		"mongo_fighters":
			return game._phase == game.Phase.INTRO and game._round_no == 1
		"spelling_bee":
			return game._rules.round_no == 1
		"hot_potato":
			return not game._practice.running and game._spuds[0].holder >= 0
		"stichfest":
			return game._round == 1
		"mongo_kueche":
			return game._running
		"piratenschiffe":
			return game._state == game.State.FIGHT
	return game._round == 1


func _test_mode(id: String, count: int) -> void:
	# Ohne Neuling: So sieht der Start aus
	var game := _setup(id, count, false)
	_choose_heroes(game)
	var fresh := _snapshot(game)
	_go(game)
	_check(await _until(_is_real.bind(game), 12.0) and not game._practice.running, "%s/%d%s: ohne Neuling kein direkter Start" % [id, count, _mutation])
	var first := _snapshot(game)
	await _drop(game)
	# Mit Neuling: erst die Probe, dann dieselbe Ausgangslage
	game = _setup(id, count, true)
	_choose_heroes(game)
	var at_end: Array = []
	game._practice.ended.connect(func(real: bool) -> void: at_end.append(real))
	_go(game)
	_check(await _until(func() -> bool: return game._practice.running, 5.0), "%s/%d%s: keine Probe" % [id, count, _mutation])
	var before := _snapshot(game)
	var time := 0.0
	while game._practice.running and time < 40.0:
		await get_tree().physics_frame
		time += 1.0 / 60.0
		if _is_real(game):
			_check(not game._practice.running, "%s/%d%s: echte Runde läuft schon in der Probe" % [id, count, _mutation])
			break
	_check(at_end == [true] and time > 5.0 and time < 30.0, "%s/%d%s: Probe endet falsch (%s nach %.1f s)" % [id, count, _mutation, at_end, time])
	_check(not game._practice._tape.visible and game._practice._go.visible, "%s/%d%s: „Jetzt gilt's!“ fehlt" % [id, count, _mutation])
	if not id in AT_ONCE:
		var after := _snapshot(game)
		for key: String in fresh:
			_check(after[key] == fresh[key], "%s/%d%s: nach der Probe anders als beim Start, %s: %s statt %s" % [id, count, _mutation, key, after[key], fresh[key]])
	else:
		# Stichfest und Küche üben auf dem eigenen Tisch bzw. in der eigenen Küche; dort zählt der erste Stand
		_check(before == fresh or id in ["stichfest", "mongo_kueche"], "%s/%d%s: Probe beginnt verändert" % [id, count, _mutation])
		_check(game._record_entries.is_empty() and (not "_score" in game or game._score.values().all(func(v: int) -> bool: return v <= 1)), "%s/%d%s: Punkte aus der Probe" % [id, count, _mutation])
		if id != "showdown" and id != "mongo_fighters": # deren erste Paarung ist ausgelost
			var after := _snapshot(game)
			for key: String in first:
				_check(after[key] == first[key], "%s/%d%s: erster Stand anders als ohne Probe, %s: %s statt %s" % [id, count, _mutation, key, after[key], first[key]])
	_check(await _until(_is_real.bind(game), 6.0), "%s/%d%s: nach der Probe beginnt die Runde nicht" % [id, count, _mutation])
	_check(_results.is_empty(), "%s/%d%s: Runde ist schon zu Ende" % [id, count, _mutation])
	await _drop(game)


## Einer geht während der Probe (auch der Neuling selbst): Es geht mit den anderen weiter. Bleibt einer übrig, gewinnt er.
func _test_leaving(id: String) -> void:
	var game := _setup(id, 4, true)
	game._practice._newcomers[3] = true
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._practice.running, 5.0)
	await _until(func() -> bool: return false, 0.5) # Spielzeit, nicht Bilder: Auf einem langsamen Rechner sind 20 Bilder im Zeitraffer die ganze Probe
	_leave(game, 3)
	_check(game._practice.running, id + ": Abgang beendet die Probe")
	_check(await _until(_is_real.bind(game), 45.0), id + ": nach einem Abgang beginnt die Runde nicht")
	match id:
		"showdown":
			_check(not game._bracket.has(3) and not game._characters.has(3), id + ": Gegangener ist im Turnier")
		"mongo_fighters":
			_check(not game._alive.has(3) and not game._views[3].visible, id + ": Gegangener kämpft mit")
		"spelling_bee":
			_check(not game._rules.alive.has(3), id + ": Gegangener ist noch dabei")
		"stichfest":
			_check(not game._active.has(3) and not game._hands.has(3), id + ": Gegangener ist noch dabei")
		"mongo_kueche":
			_check(not game.kitchen_of.has(3) and not game.held.has(3), id + ": Gegangener ist noch dabei")
		"piratenschiffe":
			_check(not game._people.has(3), id + ": Gegangener ist noch dabei")
		_:
			_check(not game._alive.has(3), id + ": Gegangener ist noch dabei")
	await _drop(game)
	# Alle anderen gehen
	game = _setup(id, 3, true)
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._practice.running, 5.0)
	await _until(func() -> bool: return false, 0.5)
	_leave(game, 2)
	_leave(game, 3)
	if id == "mongo_kueche": # dort kocht der Letzte weiter
		_check(await _until(_is_real.bind(game), 5.0), id + ": allein übrig, aber die Runde beginnt nicht")
		game.raw_scores[0] = 10
		game.force_finish()
	_check(await _until(func() -> bool: return not _results.is_empty(), 20.0), id + ": allein übrig, aber kein Ende")
	_check(not game._practice.running and not game._practice._tape.visible, id + ": Probe läuft nach dem Ende weiter")
	if not _results.is_empty():
		_check(_results.size() == 1 and _results[0][0].has(1), id + ": falsche Rangliste: %s" % [_results])
	await _drop(game)


## Das Framework bricht mitten in der Probe ab.
func _test_abort(id: String) -> void:
	var game := _setup(id, 4, true)
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._practice.running, 5.0)
	await _until(func() -> bool: return false, 0.5)
	game.force_finish()
	game.finish_now()
	_check(_results.size() == 1 and _results[0].reduce(func(sum: int, place: Array) -> int: return sum + place.size(), 0) == 4,
			id + ": Abbruch ohne vollständige Rangliste: %s" % [_results])
	_check(not game._practice.running and not game._practice._go.visible, id + ": Probe überlebt den Abbruch")
	await _until(func() -> bool: return false, 0.5)
	_check(_results.size() == 1, id + ": Rangliste doppelt")
	await _drop(game)


# --- Showdown: Schießbude -----------------------------------------------------------------------------

func _test_showdown() -> void:
	var game := _start("showdown")
	var practice: CanvasLayer = game._practice
	_check(game._viewmodel.visible and game._range != null and game._duel.is_empty(), "Showdown: keine Schießbude")
	# Zu früh
	await _until(func() -> bool: return game._range.is_open())
	game._try_draw()
	_check(practice.verdict_text().begins_with("Zu früh"), "Showdown: Fehlstart ohne Rückmeldung: " + practice.verdict_text())
	_check(game._state == game.State.PRACTICE and game._next_round.is_empty(), "Showdown: Fehlstart in der Probe zählt")
	# Rechtzeitig: erst daneben, dann getroffen
	for i in game.PRACTICE_HITS:
		_check(await _until(func() -> bool: return game._range.is_fight()), "Showdown: kein „ZIEH!“ in der Probe")
		_check(not game._drawn_local, "Showdown: Revolver nach dem neuen Anlauf schon gezogen")
		game._try_draw()
		_check(game._range.is_fight() and game._drawn_local, "Showdown: Ziehen nach dem Signal gilt als Fehlstart")
		await _until(func() -> bool: return game._draw_left <= 0.0)
		game._try_shoot()
		_check(game._range.hits == i, "Showdown: Schuss mit versetztem Blick trifft")
		await _until(func() -> bool: return game._cooldown <= 0.0)
		game._yaw = game._center_yaw(0)
		game._pitch = -0.05
		await _frames(2) # erst dann steht die Kamera
		game._try_shoot()
		_check(game._range.hits == i + 1 and practice.verdict_text().begins_with("Genau so"), "Showdown: Treffer zählt in der Probe nicht")
	_check(practice._done.has(1) and game._record_entries.is_empty(), "Showdown: nach den Treffern nicht fertig oder Rekord gemeldet")
	practice.left = 0.0
	await _frames(2)
	_check(game._range == null and game._sheet.visible and game._duel.size() == 2, "Showdown: Schießbude bleibt stehen")
	_check(game._viewmodel.visible == game._duel.has(1) and not game._drawn_local, "Showdown: Revolver aus der Probe noch in der Hand")
	await _drop(game)


# --- Mongo Fighters: Sandsack ----------------------------------------------------------------------------

func _test_fighters() -> void:
	for hero: String in ["ruediger", "brummbaer", "wiesel", "funkel"]:
		var game := _setup("mongo_fighters", 3, true)
		game._heroes[1] = hero
		_choose_heroes(game)
		game._apply_hero(1)
		_go(game)
		await _until(func() -> bool: return game._training != null, 5.0)
		_check(game._training != null and not game._hud.is_select_visible(), hero + ": kein Übungskampf")
		if game._training == null:
			await _drop(game)
			continue
		_check(game._views[1].visible and not game._views[2].visible, hero + ": nicht allein in der Arena")
		game.set_physics_process(false) # Eingaben kommen von hier
		for key: String in ["light", "heavy", "special"]:
			_check(game._training.next_step() == key, "%s: Schritt %s ist nicht dran" % [hero, key])
			_drive(game, key, func() -> bool: return game._training.done.has(key), 6.0)
			_check(game._training.done.has(key), "%s: %s trifft den Sandsack nicht" % [hero, key])
		_check(game._moves.is_empty() and game._latest.is_empty() and game._pending.is_empty(), hero + ": Übung kommt beim Server an")
		# Blocken: ohne Deckung ein Treffer, mit Deckung geschafft
		var swings: Array = []
		game._training.swung.connect(func(blocked: bool) -> void: swings.append(blocked))
		_drive(game, "", func() -> bool: return not swings.is_empty(), 8.0)
		_check(swings == [false] and not game._training.done.has("block"), "%s: Sack trifft nicht: %s" % [hero, swings])
		_drive(game, "block", func() -> bool: return game._training.done.has("block"), 8.0)
		_check(game._training.done.has("block") and game._practice._done.has(1), hero + ": Blocken wird nicht erkannt")
		game.set_physics_process(true)
		game._practice.left = 0.0
		await _frames(2)
		_check(game._training == null and game._phase == game.Phase.INTRO and game._shots.is_empty(), hero + ": Übungskampf bleibt stehen")
		_check(game._views[2].visible and game._views[3].visible, hero + ": Gegner bleiben unsichtbar")
		_check(game._sim.cooldown_left("special") == 0.0 and absf(game._sim.pos.x) == game.START_X or game._bye == 1, hero + ": Abklingzeit oder Ort aus der Probe")
		await _drop(game)


## Steuert den eigenen Kämpfer an den Sack und drückt key ("block": halten).
func _drive(game: Minigame, key: String, ready: Callable, seconds: float) -> void:
	var time := 0.0
	while time < seconds and not ready.call():
		var sim: RefCounted = game._sim
		var near: bool = absf(sim.pos.x - game._training.spot) < 1.25
		var input := { "x": 0.0 if near else 1.0, "block": key == "block" and near, "attack": key if key != "block" and near else "" }
		var p0: Vector2 = sim.pos
		var v0: Vector2 = sim.vel
		var started: String = sim.tick(1.0 / 60.0, input, Vector2(game._training.spot, 0.0))
		game._training.step(1.0 / 60.0, sim, started, p0, v0, sim.crouching)
		game._update_shots_visual(1.0 / 60.0)
		game._practice_shots()
		time += 1.0 / 60.0




# --- Woolblock ---------------------------------------------------------------------------------------------

func _test_woolblock() -> void:
	# Daneben: Kreuz, zurück auf einen passenden Block, noch dabei
	var game := _start("woolblock")
	var own: PlayerAvatar = game._avatars.local_avatar
	await _until(func() -> bool: return game._phase == game.Phase.COUNTDOWN)
	_check(game._help.marker_count() == 1, "Woolblock: kein Wegweiser zur Farbe")
	own.teleport(game._cell_center(_cell(game, false)) + Vector3.UP * 0.1, 0.0)
	await _until(func() -> bool: return game._judged)
	_check(game._practice.verdict_text().begins_with("Runter"), "Woolblock: Sturz ohne Rückmeldung")
	await _until(func() -> bool: return own.global_position.y > -0.5 and own.is_on_floor(), 5.0)
	_check(game._layout[game._cell_at(own.global_position)] == game._target, "Woolblock: nicht auf die Farbe zurückgeholt")
	_check(game._alive.size() == 4 and own.controls_enabled, "Woolblock: in der Probe ausgeschieden")
	await _until(func() -> bool: return not game._practice.running)
	await get_tree().physics_frame
	_check(own.global_position.distance_to(game._home[0]) < 0.5, "Woolblock: nach der Probe nicht am Startplatz")
	_check(game._help.marker_count() == 0 and not game._color_panel.visible or game._target == -1, "Woolblock: Reste der Probe")
	await _drop(game)
	# Richtig: Haken
	game = _start("woolblock")
	own = game._avatars.local_avatar
	await _until(func() -> bool: return game._phase == game.Phase.COUNTDOWN)
	own.teleport(game._cell_center(_cell(game, true)) + Vector3.UP * 0.1, 0.0)
	await _until(func() -> bool: return game._judged)
	_check(game._practice.verdict_text().begins_with("Genau so"), "Woolblock: richtig gestanden ohne Haken: " + game._practice.verdict_text())
	# Danach zählt es: Wer fällt, ist raus
	await _until(func() -> bool: return game._round == 1)
	own.teleport(game._cell_center(_cell(game, false)) + Vector3.UP * 0.1, 0.0)
	_check(await _until(func() -> bool: return not game._alive.has(1), 15.0) and game._out_round[1] == 1, "Woolblock: in der echten Runde zählt der Sturz nicht")
	await _drop(game)


func _cell(game: Minigame, right: bool) -> int:
	for cell in game._layout.size():
		if (game._layout[cell] == game._target) == right:
			return cell
	return -1


# --- Heiße Kartoffel ---------------------------------------------------------------------------------------

func _test_potato() -> void:
	for count in [5, 12]:
		var game := _start("hot_potato", count)
		var had := {}
		var most := 0
		while game._practice.running:
			var holders: Array = game._spuds.map(func(s: RefCounted) -> int: return s.holder).filter(func(h: int) -> bool: return h >= 0)
			most = maxi(most, holders.size())
			for h: int in holders:
				had[h] = true
			_check(game._alive.size() == count and holders.size() < count, "Kartoffel/%d: ausgeschieden oder keiner frei" % count)
			await get_tree().physics_frame
		_check(had.size() == count and most >= count / 2, "Kartoffel/%d: nicht jeder hatte eine: %s, höchstens %d zugleich" % [count, had.keys(), most])
		_check(game._spuds.size() == 1, "Kartoffel/%d: Übungskartoffeln übrig" % count)
		await _drop(game)
	# Der Neuling fängt mit einer an, wird sie los (Haken) und bekommt sie zurück, bis sie verpufft (Kreuz)
	var game := _start("hot_potato", 5)
	await _until(func() -> bool: return game._spud_of(1) >= 0, 4.0)
	_check(game._spud_of(1) >= 0 and game._wave == 1, "Kartoffel: Neuling nicht zuerst dran")
	_check(game._warn_label.visible, "Kartoffel: Träger sieht keinen Hinweis")
	await _frames(2)
	_check(game._marked != null and game._help.marker_count() == 1, "Kartoffel: kein Pfeil auf jemanden")
	var own: PlayerAvatar = game._avatars.local_avatar
	await _until(func() -> bool: return game._spuds[game._spud_of(1)].pass_time > 0.3)
	own.teleport(game._marked.global_position + Vector3(0.8, 0.1, 0), 0.0)
	_check(await _until(func() -> bool: return game._spud_of(1) < 0, 2.0), "Kartoffel: Berühren gibt sie nicht weiter")
	_check(game._practice.verdict_text().begins_with("Losgeworden"), "Kartoffel: Weitergeben ohne Haken: " + game._practice.verdict_text())
	var k := 0
	while game._spuds[k].holder < 0:
		k += 1
	game._set_holder(k, 1, -1)
	own.teleport(Vector3(0, 6.0, 17.0), 0.0) # weit weg von allen
	game._spuds[k].fuse = 0.05
	await _until(func() -> bool: return game._spuds[k].holder < 0, 2.0)
	_check(game._practice.verdict_text().begins_with("Pfff") and game._alive.has(1) and not own.hide_model, "Kartoffel: Verpuffen ohne Kreuz oder mit Folgen: " + game._practice.verdict_text())
	await _until(func() -> bool: return not game._practice.running, 20.0)
	# Danach platzt sie richtig
	await _until(func() -> bool: return game._spuds[0].holder >= 0, 4.0)
	game._spuds[0].fuse = 0.05
	_check(await _until(func() -> bool: return game._alive.size() == 4, 2.0), "Kartoffel: in der echten Runde scheidet keiner aus")
	await _drop(game)


# --- Stichfest: Übungsdurchgang --------------------------------------------------------------------------------

func _test_stichfest() -> void:
	for count in [2, 4, 12]:
		for trump: String in ["", "drehwind"]:
			for bid in [0, 1, 2]:
				_mutation = trump
				var game := _start("stichfest", count)
				var what := "Stichfest/%d%s/%d: " % [count, trump, bid]
				var lesson: Lesson = game._lesson
				_check(lesson != null and game._my_hand.size() == 2 and game._bid_box.visible and game._bid_box.get_child_count() == 3, what + "keine Ansage")
				_check(not game._help.is_card_open() and not game._help.is_goal_open(), what + "Karte statt Probe")
				game._bid_box.get_child(bid).pressed.emit()
				_check(await _until(func() -> bool: return lesson._step == Lesson.Step.PLAY), what + "erster Stich kommt nicht")
				_check(game._table_entries.size() == count - 1, what + "die anderen haben nicht gelegt")
				_check(not game._card_box.get_child(0).disabled and game._card_box.get_child(1).disabled, what + "Bedienpflicht ist nicht zu sehen")
				lesson.play(game._my_hand[1])
				_check(lesson.hand.size() == 2, what + "Bedienpflicht gilt nicht")
				game._card_box.get_child(0).pressed.emit()
				_check(lesson._tricks[1] == 0, what + "niedrige Karte gewinnt")
				_check(await _until(func() -> bool: return lesson._step == Lesson.Step.PLAY), what + "zweiter Stich kommt nicht")
				_check(game._card_box.get_child(0).get_node("Glow").visible, what + "Trumpf leuchtet nicht")
				game._card_box.get_child(0).pressed.emit()
				_check(lesson._tricks[1] == 1, what + "Trumpf gewinnt nicht")
				await _until(func() -> bool: return lesson._step == Lesson.Step.END)
				_check(game._practice.verdict_text().begins_with("Genau 1" if bid == 1 else "%d angesagt" % bid), what + "falsche Rückmeldung: " + game._practice.verdict_text())
				_check(game._scores.values().all(func(v: int) -> bool: return v == 0) and game._bids.is_empty() and game._round == 0, what + "Übung kommt beim Server an")
				_check(await _until(func() -> bool: return game._practice._done.has(1), 3.0), what + "nicht fertig")
				await _drop(game)
	_mutation = ""


# --- Mongo-Küche: Probegericht ------------------------------------------------------------------------------------

func _test_kitchen() -> void:
	for wrong_start: bool in [false, true]:
		var game := _start("mongo_kueche")
		var own: PlayerAvatar = game._avatars.local_avatar
		_check(own.controls_enabled and game.orders[0].size() == 1 and game.clock == 0.0 and not game._help.is_card_open(), "Küche: Probegericht fehlt")
		await _frames(2)
		if wrong_start: # erst etwas ganz anderes: Der Wegweiser findet zurück
			_use(game, 0)
			_check(game.held[1] == "tomate:r", "Küche: Tomate nicht genommen")
		var steps := 0
		while steps < 14 and not game._practice._done.has(1):
			steps += 1
			var next: Array = game._practice_next()
			await _frames(2)
			_check(next[0] >= 0 and (game._help.marker_count() == 1) == (game._target != next[0]), "Küche: kein Pfeil zu: " + str(next))
			if str(next[1]).contains("schneiden"):
				_stand(game, next[0])
				await _until(func() -> bool: return game._target == next[0], 1.0)
				await _frames(2)
				_check(game._help.step_text() == "" and game._prompt.text.contains("schneiden") and not game._prompt.text.contains("\n"),
						"Küche: am Brett steht der Hinweis doppelt: %s / %s" % [game._help.step_text(), game._prompt.text])
				game._practice_chop(next[0], KitchenRules.CHOP_TIME + 0.1)
			else:
				_use(game, next[0])
		_check(game._practice._done.has(1) and steps == (8 if wrong_start else 7), "Küche: nach %d Schritten nicht serviert" % steps)
		_check(game._practice.verdict_text().begins_with("Serviert"), "Küche: Servieren ohne Haken")
		await _frames(2)
		_check(game._help.marker_count() == 0 and game._help.step_text() == "", "Küche: nach dem Servieren steht schon der nächste Schritt da")
		_check(game.raw_scores[0] == 0 and game.served[0] == 0 and game.clock == 0.0, "Küche: Probegericht zählt")
		await _until(func() -> bool: return game._running, 25.0)
		_check(not game.items[0].any(func(i: String) -> bool: return i != "") and game._help.marker_count() == 0, "Küche: Reste vom Probegericht")
		await _drop(game)


## Vor die Station, Blick auf sie.
func _stand(game: Minigame, s: int) -> void:
	var back: bool = game.stations[s]["pos"].z < 0.0
	game._avatars.local_avatar.teleport(game.station_world(game.kitchen_of[1], s) + Vector3(0, 0.1, 1.1 if back else -1.1), 0.0 if back else PI)


func _use(game: Minigame, s: int) -> void:
	_stand(game, s)
	game._practice_use(s)


# --- Piratenschiffe: Hafenmanöver ------------------------------------------------------------------------------------

func _test_pirates() -> void:
	# Von jeder Kanone aus lässt sich ein Floß treffen, geradeaus ohne Zielen aber nie, und keine Insel ist im Weg
	for ships in [2, 3, 4]:
		var targets := preload("res://minigames/piratenschiffe/hafenziele.gd").new()
		for i in ships:
			targets.add_ship(PirateRules.spawn(i, ships)[0], PirateRules.spawn(i, ships)[1], false)
		for i in ships:
			var spawn := PirateRules.spawn(i, ships)
			for k in range(i * 6, i * 6 + 6):
				for saat in 40:
					_check(not PirateRules.island_between(spawn[0], targets.spot(k), PirateRules.islands(ships, saat)), "Piraten: Insel zwischen Schiff und Floß (Saat %d)" % saat)
			for station in range(2, 8):
				var hits := 0
				for step in range(-12, 13):
					var rel := PirateRules.station_side(station) * PI / 2.0 + step * 0.05
					var hit := _ball_hits(targets, spawn, station, rel)
					hits += int(hit)
					_check(step != 0 or not hit, "Piraten: Kanone %d trifft ohne Zielen" % station)
				_check(hits >= 3, "Piraten: Kanone %d trifft kaum (%d von 25 Richtungen)" % [station, hits])
		targets.free()
	var game := _start("piratenschiffe")
	var person: Dictionary = game._people[1]
	_check(game._targets != null and game._state == game.State.WAITING and not game._help.is_card_open(), "Piraten: kein Hafenmanöver")
	# Über Bord: nass, aber dabei
	person["deck"] = Vector2(3.15, 8.0)
	await _frames(2)
	_check(not game._jump.is_empty() and game._try_jump() and person["alive"] and absf(person["deck"].x) < 2.0, "Piraten: Sprung über Bord in der Probe")
	_check(game._practice.verdict_text().begins_with("Platsch"), "Piraten: über Bord ohne Kreuz")
	_check(not game._server_jump(1, game.JUMP_WATER, -1), "Piraten: Server lässt in der Probe springen")
	# Steuer und Mast sind gesperrt, die Kanone geht
	person["deck"] = PirateRules.station_spot(PirateRules.HELM)
	_check(not game._server_use(1, PirateRules.HELM), "Piraten: Steuer in der Probe")
	person["deck"] = PirateRules.station_spot(3)
	await _frames(2)
	_check(game._near_station == 3 and game._help.marker_count() == 1, "Piraten: Kanone nicht in Reichweite oder ohne Pfeil")
	_check(await _until(func() -> bool: return game._try_interact(), 1.0) and person["station"] == 3, "Piraten: Kanone nicht genommen")
	# Zielen und treffen
	for step in range(-12, 13):
		game._rel = -PI / 2.0 + step * 0.05
		if _ball_hits(game._targets, [game._ships[0]["pos"], game._ships[0]["yaw"]], 3, game._rel):
			break
	await _until(func() -> bool: return game._try_fire(), 2.0)
	_check(await _until(func() -> bool: return game._practice._done.has(1), 4.0), "Piraten: Treffer zählt in der Probe nicht")
	_check(game._practice.verdict_text().begins_with("Versenkt") and game._hits.is_empty(), "Piraten: Treffer ohne Haken oder im Rekord")
	await _until(func() -> bool: return game._state == game.State.FIGHT, 25.0)
	_check(game._targets == null and person["station"] == -1 and game._balls.is_empty(), "Piraten: Reste vom Hafenmanöver")
	person["deck"] = Vector2(3.15, 8.0)
	_check(game._server_jump(1, game.JUMP_WATER, -1) and not person["alive"], "Piraten: im Kampf ist Wasser nicht mehr tödlich")
	await _drop(game)


func _ball_hits(targets: Node3D, ship: Array, station: int, rel: float) -> bool:
	var ball := { "pos": PirateRules.muzzle(ship[0], ship[1], station), "vel": PirateRules.ball_velocity(ship[1], rel, 0.08) }
	while ball["pos"].y > 0.0:
		PirateRules.ball_step(ball, 1.0 / 60.0)
		if targets.hit_by(ball["last"], ball["pos"]) >= 0:
			return true
	return false


# --- Leck im U-Boot -------------------------------------------------------------------------------------------

func _test_uboot() -> void:
	for wet: bool in [true, false]:
		var game := _start("uboot_flut")
		_check(not game._help.is_card_open() and game._help.is_goal_open(), "U-Boot: Karte statt Probealarm")
		await _until(func() -> bool: return game._phase == game.Phase.COUNTDOWN)
		var sorted: Array = game._pressure.duplicate()
		sorted.sort()
		_check(sorted == [0, 1, 2, 3], "U-Boot: Probealarm zeigt nicht alle Stufen: %s" % [sorted])
		_check(game._title_label.text.begins_with("PROBEALARM"), "U-Boot: Probealarm nicht zu erkennen")
		var worst: int = game._pressure.find(3)
		var room: int = worst if wet else game._pressure.find(0)
		var own: PlayerAvatar = game._avatars.local_avatar
		own.teleport(UbootRules.room_center(room) + Vector3.UP * 0.05, 0.0)
		await _until(func() -> bool: return game._phase == game.Phase.FLOODING, 15.0)
		_check(game._flooded.size() == 1 and game._flooded[0] == worst, "U-Boot: nicht der schlimmste Raum läuft voll")
		_check(game._practice.verdict_text().begins_with("Erwischt" if wet else "Trocken"), "U-Boot: falsche Rückmeldung: " + game._practice.verdict_text())
		_check(game._alive.size() == 4 and own.controls_enabled and own.visible, "U-Boot: im Probealarm ausgeschieden")
		await _until(func() -> bool: return not game._practice.running)
		await get_tree().physics_frame
		_check(own.global_position.distance_to(game._home[0]) < 0.5, "U-Boot: nach dem Probealarm nicht am Startplatz")
		await _until(func() -> bool: return game._round == 1)
		_check(game._hatch_open > 0.9 and game._water_level.all(func(v: float) -> bool: return v < 0.05), "U-Boot: Wasser oder Luken aus dem Probealarm")
		await _drop(game)


# --- Spelling Bee ----------------------------------------------------------------------------------------------

func _test_spelling() -> void:
	for typed: String in ["richtig", "klein", "falsch", ""]:
		var game := _start("spelling_bee")
		# Im Zeitraffer sind Anzeige und Server bis zu ein (langes) Bild auseinander; zu früh nimmt der Server nichts an
		await _until(func() -> bool: return game._state == game.State.TYPE and game._server_state == game.State.TYPE)
		_check(game._active.size() == 4 and game._word.left(1) != game._word.left(1).to_lower(), "Spelling Bee: Probewort nicht für alle oder klein: " + game._word)
		_check(game._status_label.text == "Probewort", "Spelling Bee: Probewort nicht zu erkennen")
		var word: String = { "richtig": game._word, "klein": game._word.to_lower(), "falsch": "Xx", "": "" }[typed]
		for letter in word:
			game._type_letter(letter)
		game._submit()
		await _until(func() -> bool: return game._state == game.State.RESULT, 25.0)
		_check(game._practice.verdict_text().begins_with({ "richtig": "Richtig", "klein": "Groß", "falsch": "Ab gleich", "": "Ab gleich" }[typed]),
				"Spelling Bee: falsche Rückmeldung bei „%s“: %s" % [typed, game._practice.verdict_text()])
		_check(game._rules.alive.size() == 4 and game._out.is_empty(), "Spelling Bee: am Probewort ausgeschieden")
		await _until(func() -> bool: return game._rules.round_no == 1, 15.0)
		_check(game._active.size() == 1 and not game._data.has("practice"), "Spelling Bee: nach dem Probewort nicht der erste Zug")
		await _drop(game)
