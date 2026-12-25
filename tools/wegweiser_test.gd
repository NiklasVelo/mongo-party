extends "res://tools/probe_test.gd"
## Test der Führung für Neulinge in der echten Runde (docs/probephase-modi.md, Paket 3), ohne Fenster:
##   godot --headless --path . res://tools/wegweiser_test.tscn
## Je Modus: Sie kommt bei Neulingen, fehlt bei Kennern, verschwindet, sobald der Schritt getan ist, und kommt danach nie wieder.
## Dazu: Zuschauer sehen nichts, der Server erfährt vom Schießstand nichts, und die Runde beginnt mit vollem Magazin.
## Kaiju-Alarm steht in tools/kaiju_melder_test.gd, die Küche in tools/probe_test.gd, der Controller in tools/probe_pad_test.gd.
## Endet mit 0 (alles gut) oder 1.

const Sniper := preload("res://minigames/runner_sniper/runner_sniper.gd")
const Course := preload("res://minigames/runner_sniper/course.gd")
const Tung := preload("res://minigames/tung_sahur/tung_sahur.gd")
const Imbiss := preload("res://minigames/mongo_imbiss/mongo_imbiss.gd")
const ImbissRules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")
const Taktik := preload("res://minigames/mongo_taktik/mongo_taktik.gd")
const TaktikRules := preload("res://minigames/mongo_taktik/taktik_rules.gd")

var _finished := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	await _frames(2)
	await _test_runner()
	await _test_sniper()
	await _test_tung()
	await _test_imbiss()
	await _test_imbiss_rats()
	await _test_taktik()
	_check(_finished == 6, "nicht bis zum Ende gekommen: %d" % _finished)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Neue Runde, in der der Spieler hier (ID 1) schon kennt, was in known steht.
func _round(id: String, known: Array[String] = [], count := 4) -> Minigame:
	_known = known
	var game := _start(id, count, false)
	_known = []
	return game


## Noch keine Führung zu sehen: weder Wegweiser noch Zeiger noch Hinweiszeile?
func _plain(game: Minigame) -> bool:
	return game._help.marker_count() == 0 and not game._help.is_pointing() and game._help.step_text() == ""


# --- Sniper vs Runner ------------------------------------------------------------------------------

## Durchgang, in dem Spieler 1 Sniper ist oder nicht.
func _duel_round(sniper: bool, known: Array[String] = []) -> Minigame:
	_known = known
	var game := _setup("runner_sniper", 4, false)
	_known = []
	game._sniper_turns = { 2: 1, 3: 1, 4: 1 } if sniper else { 1: 1 }
	_go(game)
	_check(game._snipers.has(1) == sniper, "Sniper: Rolle falsch")
	return game


func _test_runner() -> void:
	var game := _duel_round(false)
	await _frames(3)
	_check(game._help.step_text().begins_with("Lauf zum Ziel"), "Runner: Hinweis fehlt")
	_check(game._targets == null, "Runner: sieht Zielscheiben")
	game._timer = 0.0
	await _frames(3)
	_check(game._state == Sniper.State.FIGHT and game._help.has_marker(game._goal_mark), "Runner: Wegweiser fehlt")
	# Raus: kein Wegweiser beim Zuschauen, im nächsten Durchgang wieder
	game._on_killed(1, game._snipers[0], game._points)
	await _frames(2)
	_check(_plain(game), "Runner: Wegweiser beim Zuschauen")
	game._sniper_turns = { 1: 5 }
	game._start_round()
	game._timer = 0.0
	await _frames(3)
	_check(game._help.has_marker(game._goal_mark), "Runner: Wegweiser fehlt im nächsten Durchgang")
	game._on_progress(1, Sniper.Section.GOAL, game._points)
	await _frames(2)
	_check(_plain(game) and not GameHelp.is_new(Sniper.GOAL_KEY), "Runner: Wegweiser nach dem Ziel")
	game._sniper_turns = { 1: 9 }
	game._start_round()
	game._timer = 0.0
	await _frames(3)
	_check(_plain(game), "Runner: Wegweiser, obwohl man schon einmal im Ziel war")
	await _drop(game)
	game = _duel_round(false, [Sniper.GOAL_KEY])
	await _frames(3)
	_check(_plain(game), "Runner: Wegweiser bei Kennern")
	await _drop(game)
	_finished += 1


func _test_sniper() -> void:
	var game := _duel_round(true)
	await _frames(3)
	_check(game._targets != null and game._targets.left().size() == 3 and game._help.step_text().contains("zielen"), "Sniper: Schießstand fehlt")
	_check(not game._help.has_marker(game._goal_mark), "Sniper: sieht den Wegweiser der Runner")
	_check(is_equal_approx(game.Rules.PREP_TIME, 4.0) and game._timer <= game.Rules.PREP_TIME, "Sniper: Schießstand kostet Zeit")
	# Jede Scheibe ist vom Platz aus zu sehen
	await get_tree().physics_frame
	var eye: Vector3 = game._fp_camera.global_position
	for board: Node3D in game._targets.left():
		var way := PhysicsRayQueryParameters3D.create(eye, board.global_position, 1)
		_check(game.get_world_3d().direct_space_state.intersect_ray(way).is_empty(), "Sniper: Scheibe bei %s ist verdeckt" % board.global_position)
	var gun: Dictionary = game._guns[1]
	game._shoot_target(gun)
	_check(gun["bolt"].rounds() == 5, "Sniper: Schuss ohne Zielen")
	game._scoped = true
	game._pitch = 0.6 # in den Himmel
	game._shoot_target(gun)
	_check(game._targets.left().size() == 3 and game._new_sniper and gun["bolt"].rounds() == 4, "Sniper: Fehlschuss zählt")
	gun["bolt"].reset()
	var to: Vector3 = game._targets.left()[1].global_position - eye
	game._yaw = atan2(-to.x, -to.z)
	game._pitch = atan2(to.y, Vector2(to.x, to.z).length())
	game._shoot_target(gun)
	_check(game._targets.left().size() == 2 and not game._new_sniper and not GameHelp.is_new(Sniper.RIFLE_KEY), "Sniper: Treffer zählt nicht")
	_check(game._pending_shots.is_empty() and game._hits.is_empty(), "Sniper: Übungsschuss kommt beim Server an")
	await _frames(2)
	_check(game._help.step_text().begins_with("Genau so"), "Sniper: keine Rückmeldung zum Treffer")
	# Der Durchgang beginnt: Scheiben weg, Magazin voll, wer zielt, muss es dem Server neu melden
	game._scoped = true
	game._on_fight()
	_check(game._targets == null and game._guns[1]["bolt"].rounds() == 5 and game._guns[1]["bolt"].can_fire() and not game._scoped, "Sniper: Gewehr nach dem Schießstand nicht frisch")
	await _frames(2)
	_check(_plain(game), "Sniper: Führung im Durchgang")
	await _drop(game)
	game = _duel_round(true, [Sniper.RIFLE_KEY])
	await _frames(3)
	_check(_plain(game) and game._targets == null, "Sniper: Schießstand bei Kennern")
	await _drop(game)
	# Der andere Sniper geht vor dem Start: neu ausgelost, die Scheiben bleiben nicht stehen
	game = _duel_round(true)
	game._sniper_turns = { 1: 9 }
	game._start_round()
	await _frames(2)
	_check(game._targets == null and game._help.marker_count() == 0 and game._help.step_text().begins_with("Lauf"), "Sniper: Scheiben bleiben nach dem Rollentausch")
	await _drop(game)
	_finished += 1


# --- Tung Tung Tung Sahur ------------------------------------------------------------------------------

func _chase(hunter: int, known: Array[String] = []) -> Minigame:
	_known = known
	var game := _setup("tung_sahur", 4, false)
	_known = []
	game.forced_hunter = hunter
	game.trains = false
	game.forced_crates = 8 # alle Plätze, sonst hinge die Prüfung vom Zufall ab
	_go(game)
	return game


func _test_tung() -> void:
	for kind: int in [Tung.Trap.NET, Tung.Trap.MINE]:
		var game := _chase(2)
		await _frames(3)
		var at: int = game._guide_crate
		_check(at >= 0 and game._help.marker_count() == 1 and game._help.step_text().begins_with("Hol dir die Kiste"), "Tung: Wegweiser zur Kiste fehlt")
		_check(game._hint_label.text == "", "Tung: Regeltext neben der Führung")
		# Schnappt sie ein anderer weg: weiter zur nächsten
		game._crate_taken(at, 3, kind)
		game._crates[at]["active"] = false
		game._crates[at]["wait"] = 100.0
		await _frames(2)
		_check(game._guide_crate >= 0 and game._guide_crate != at and game._help.marker_count() == 1, "Tung: Pfeil bleibt an der leeren Kiste")
		_check(game._new_here, "Tung: fremde Kiste zählt für mich")
		# Steht der Jäger an der Kiste gleich nebenan, zeigt der Pfeil auf eine andere; ins Gleisbett schickt er auch nicht
		var hunter: PlayerAvatar = game._avatars.get_avatar(2)
		var close: int = game._crate_spots.find(0)
		game._crate_active[close] = true
		var from: Vector3 = game._crate_nodes[close].global_position + Vector3(3, 0, 0)
		hunter.global_position = Vector3(0, 0, 0)
		_check(game._best_crate(from) == close, "Tung: nicht die nächste Kiste")
		hunter.global_position = game._crate_nodes[close].global_position
		_check(game._best_crate(from) not in [-1, close], "Tung: Weg in den Jäger")
		hunter.global_position = Vector3(0, 0, 0)
		_check(game._crate_nodes[game._best_crate(Vector3(-20.8, 0, -5))].global_position.y > -0.1, "Tung: Weg ins Gleisbett")
		at = game._guide_crate
		# Gefunden: kein Pfeil mehr, dafür der nächste Schritt
		game._crate_taken(at, 1, kind)
		await _frames(2)
		_check(game._help.marker_count() == 0 and game._help.step_text().contains("Netz" if kind == Tung.Trap.NET else "Falle hinlegen"), "Tung: falscher Schritt mit Falle: " + game._help.step_text())
		NetworkManager._last_requests.clear()
		game._server_use_trap(1, 0.0)
		await _frames(2)
		_check(_plain(game) and not GameHelp.is_new(Tung.TRAP_KEY), "Tung: Führung nach der ersten Falle")
		await _drop(game)
	var game := _chase(2, [Tung.TRAP_KEY])
	await _frames(3)
	_check(_plain(game) and game._hint_label.text != "", "Tung: Führung bei Kennern")
	await _drop(game)
	game = _chase(1)
	await _frames(3)
	_check(_plain(game), "Tung: Jäger wird zu Kisten geschickt")
	await _drop(game)
	# Erwischt: nichts mehr
	game = _chase(2)
	await _frames(3)
	game._eliminate(1, Vector3.FORWARD)
	await _frames(2)
	_check(_plain(game) and game._new_here, "Tung: Führung beim Zuschauen")
	await _drop(game)
	_finished += 1


# --- Mongo-Imbiss --------------------------------------------------------------------------------------------

func _customer(cid: int, order: Array) -> Dictionary:
	return { "cid": cid, "order": PackedInt32Array(order), "done": PackedInt32Array([0, 0, 0]), "patience": ImbissRules.PATIENCE }


## Nur dieser Kunde steht an der eigenen Bude.
func _serve_only(game: Minigame, customer: Dictionary) -> void:
	game._rules.queue[1].clear()
	game._rules.queue[1].append(customer)
	game._apply_state(game._elapsed, game._rules.books())
	game._update_pointer()


func _points_at(game: Minigame, button: Button) -> bool:
	return game._help.is_pointing() and is_equal_approx(game._help.pointed_at().x, button.get_global_rect().get_center().x)


func _test_imbiss() -> void:
	var game := _round("mongo_imbiss")
	game.set_process(false)
	await _frames(2)
	_check(not game._help.is_card_open() and game._help.is_goal_open(), "Imbiss: Regelkarte statt Führung")
	_check(game._help.step_text().begins_with("Klick unten"), "Imbiss: Hinweis für Neulinge fehlt")
	_serve_only(game, _customer(900, [0, 1, 1]))
	_check(_points_at(game, game._hud.serve_buttons[1]), "Imbiss: Zeiger nicht auf den Pommes")
	game._request_action(game.Action.SERVE, 1)
	game._update_pointer()
	_check(_points_at(game, game._hud.serve_buttons[2]), "Imbiss: Zeiger wandert nicht zur Limo")
	_check(game._new_serving, "Imbiss: halb bedient zählt schon")
	game._request_action(game.Action.SERVE, 2)
	game._flush_events()
	game._update_pointer()
	_check(not game._new_serving and not game._help.is_pointing() and not GameHelp.is_new(Imbiss.SERVE_KEY), "Imbiss: Zeiger nach dem ersten Kunden")
	_check(game._help.note_text().contains("Trinkgeld"), "Imbiss: Trinkgeld nicht erklärt")
	_serve_only(game, _customer(901, [1, 0, 0]))
	_check(not game._help.is_pointing(), "Imbiss: Zeiger beim zweiten Kunden")
	await _drop(game)
	game = _round("mongo_imbiss", [Imbiss.SERVE_KEY, Imbiss.RATS_KEY])
	game.set_process(false)
	_serve_only(game, _customer(902, [1, 0, 0]))
	_check(not game._help.is_pointing() and not game._help.step_text().begins_with("Klick unten"), "Imbiss: Führung bei Kennern")
	await _drop(game)
	_finished += 1


func _test_imbiss_rats() -> void:
	for known: bool in [false, true]:
		var keys: Array[String] = [Imbiss.SERVE_KEY]
		if known:
			keys.append(Imbiss.RATS_KEY)
		var game := _round("mongo_imbiss", keys)
		game.set_process(false)
		game._rules.rats[1] = ImbissRules.RAT_COUNT
		game._apply_state(game._elapsed, game._rules.books())
		await _frames(1)
		game._update_pointer()
		_check(_points_at(game, game._hud.chase_button) != known, "Imbiss: Zeiger auf „Ratten verjagen“ %s" % ("bei Kennern" if known else "fehlt"))
		for i in ImbissRules.RAT_COUNT:
			game._budget[1] = 5.0
			game._request_action(game.Action.CHASE, 0)
		game._update_pointer()
		_check(game._rules.rats[1] == 0 and not game._help.is_pointing(), "Imbiss: Zeiger, obwohl die Ratten weg sind")
		_check(not game._new_rats and not GameHelp.is_new(Imbiss.RATS_KEY), "Imbiss: verjagte Ratten nicht gemerkt")
		await _drop(game)
	_finished += 1


# --- Mongo-Taktik -----------------------------------------------------------------------------------------------

func _test_taktik() -> void:
	var game := _round("mongo_taktik")
	await _frames(3)
	var steps: Control = game._hud.steps
	_check(steps.visible and steps.current() == 0, "Taktik: Schritte fehlen")
	_check(game._help.is_pointing(), "Taktik: kein Zeiger auf den Laden")
	var clicks := 0
	while steps.current() == 0 and clicks < 12:
		clicks += 1
		var card: Button = game._hud.affordable_card()
		_check(is_equal_approx(game._help.pointed_at().x, card.get_global_rect().get_center().x), "Taktik: Zeiger nicht auf einer Karte, die man sich leisten kann")
		card.pressed.emit()
		await _frames(2)
	_check(steps.current() == 1 and game._my["units"].size() >= 2, "Taktik: Schritt 1 nach %d Käufen offen" % clicks)
	var bench: Vector2 = game._camera.unproject_position(game._slot_position(0))
	_check(game._help._pointer._from.distance_to(bench) < 2.0, "Taktik: Punktelinie beginnt nicht beim Helden")
	_check(game._slot_at(game._help.pointed_at()) == game._my["boost"], "Taktik: Zeiger nicht auf dem Kraftfeld")
	game._request(&"_rpc_move", game._unit_at(0), game._my["boost"])
	await _frames(2)
	_check(steps.current() == 2 and is_equal_approx(game._help.pointed_at().x, game._hud.ready_button().get_global_rect().get_center().x), "Taktik: „Bereit“ ist nicht dran")
	_check(GameHelp.is_new(Taktik.GUIDE_KEY), "Taktik: zu früh gemerkt")
	game._hud.ready_button().pressed.emit()
	await _frames(2)
	_check(not steps.visible and _plain(game) and not GameHelp.is_new(Taktik.GUIDE_KEY), "Taktik: Führung nach „Bereit“")
	await _drop(game)
	game = _round("mongo_taktik", [Taktik.GUIDE_KEY])
	await _frames(3)
	_check(not game._hud.steps.visible and _plain(game), "Taktik: Führung bei Kennern")
	await _drop(game)
	# Zeit um, ohne „Bereit“: im Kampf nichts, in Runde 2 erst das Fundstück, dann wieder die Schritte
	game = _round("mongo_taktik")
	await _frames(2)
	game._server_begin_battle()
	await _frames(2)
	_check(not game._hud.steps.visible and not game._help.is_pointing(), "Taktik: Führung im Kampf")
	game._server_begin_shop(1)
	await _frames(2)
	_check(not game._hud.steps.visible, "Taktik: Schritte über der Auswahl der Fundstücke")
	game._request(&"_rpc_perk", 0)
	await _frames(2)
	_check(game._hud.steps.visible, "Taktik: Schritte fehlen in Runde 2")
	await _drop(game)
	_finished += 1
