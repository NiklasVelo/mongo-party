extends Node
## Test zu kleinen Fehlern quer durch die Minispiele (Fehlerrunde, Task 2805), ohne Fenster, als Szene:
##   godot --headless --path . res://tools/fehlerrunde_test.tscn
## Allein übrig zwischen den Durchgängen, gleichzeitiges Ausscheiden, Weggang mit Spuren (Kartrennen, Flak,
## Plattformen), Wertung bei Überläufern, Mausfang, Abstände, Uhren und Meldungen.
## Weggang vor dem Start: weggang_test.gd, Turnierbaum: freilos_test.gd.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Props := preload("res://minigames/verstecken/props.gd")

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	GameHelp.forget_all()
	await _frames(2)
	var tests: Array[Callable] = [_test_mouse, _test_alone, _test_sniper_prep, _test_billard, _test_same_moment, _test_flieger_same_moment,
			_test_tung, _test_defector, _test_kart_ghost, _test_flak_seat, _test_tap_distance, _test_reading, _test_stichfest_alone,
			_test_double_hot, _test_lava, _test_platforms, _test_imbiss_team, _test_fighters_verdict]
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


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Minispiel mit count Spielern, gleich gestartet; gone: im Ladescreen gegangen. Es läuft nicht von selbst (_process aus), der Test schaltet.
func _start(id: String, count: int, teams: Array = [], mutation := "", gone: Array = []) -> Minigame:
	NetworkManager.players.clear()
	NetworkManager._last_requests.clear()
	for peer in range(1, count + 1):
		NetworkManager.players[peer] = { "name": "Spieler %d" % peer, "color": peer - 1, "ready": true, "order": peer, "cosmetics": {} }
	_rankings.clear()
	GameManager.phase = GameManager.Phase.PLAYING
	var info := MinigameRegistry.get_info(id)
	var game: Minigame = (load(info.scene_path) as PackedScene).instantiate()
	game.info = info
	game.mutation = mutation
	game.teams = teams
	for peer in range(1, count + 1):
		game.players.append(peer)
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, teams)
	game.set_process(false)
	game.set_physics_process(false)
	for peer: int in gone:
		NetworkManager.players.erase(peer)
	game.start()
	return game


func _leave(game: Minigame, id: int) -> void:
	NetworkManager.players.erase(id)
	game.on_player_left(id)


func _stop(game: Minigame) -> void:
	game.free()
	await _frames(1)


## Kein start() fängt die Maus ein, ohne auf das Pausenmenü zu achten.
func _test_mouse() -> void:
	for info in MinigameRegistry.all_infos():
		var path := info.scene_path.get_basename() + ".gd"
		var code := FileAccess.get_file_as_string(path)
		var at := code.find("\nfunc start(")
		_check(at >= 0, "%s: kein start()" % info.id)
		var body := code.substr(at, code.find("\nfunc ", at + 1) - at)
		_check(not body.contains("MOUSE_MODE_CAPTURED") or body.contains("can_capture_mouse()"), "%s: Mausfang trotz Pausenmenü" % info.id)
	_done += 1


## Geht der vorletzte in Vorbereitung oder Pause, ist Schluss. Zu dritt geht es weiter.
func _test_alone() -> void:
	for id: String in ["flieger", "scharfschuetzen", "sumo_ring", "kissenschlacht", "mongo_panzer"]:
		var game := _start(id, 3)
		_leave(game, 3)
		_check(_rankings.is_empty(), "%s: endet, obwohl noch zwei da sind" % id)
		game._begin_fight()
		game._end_round()
		_check(game._state == game.State.END and _rankings.is_empty(), "%s: kein zweiter Durchgang" % id)
		_leave(game, 2)
		game._timer = 0.0
		game._process(0.01)
		game.finish_now()
		_check(_rankings.size() == 1, "%s: Der Letzte spielt nach der Pause allein weiter" % id)
		await _stop(game)
	for id: String in ["flieger", "scharfschuetzen"]:
		# Ganzes Team weg, in der Vorbereitung
		var game := _start(id, 4, [[1, 2], [3, 4]])
		_leave(game, 3)
		_check(_rankings.is_empty(), "%s: endet, obwohl beide Teams da sind" % id)
		_leave(game, 4)
		_check(_rankings.size() == 1, "%s: Ein Team spielt allein weiter" % id)
		await _stop(game)
	_done += 1


func _test_sniper_prep() -> void:
	var game := _start("runner_sniper", 3)
	var sniper: int = game._snipers[0]
	if sniper == 1: # Spieler 1 bleibt, er ist der lokale
		game._sniper_turns[1] = 5
		game._round -= 1
		game._start_round()
		sniper = game._snipers[0]
	_leave(game, sniper)
	_check(game._state == game.State.PREP and game._round == 1 and _rankings.is_empty(), "Sniper weg: Durchgang wird nicht neu ausgelost")
	_check(game._snipers.size() == 1 and game._snipers[0] != sniper and game._runners.size() == 1, "Sniper weg: Rollen %s / %s" % [game._snipers, game._runners])
	_leave(game, 2 if sniper == 3 else 3)
	_check(_rankings.size() == 1, "Sniper vs Runner: Der Letzte spielt allein")
	await _stop(game)
	_done += 1


func _test_billard() -> void:
	var game := _start("schwerkraft_billard", 3)
	_leave(game, 3)
	_check(_rankings.is_empty(), "Billard endet zu zweit")
	_leave(game, 2)
	_check(_rankings.size() == 1, "Billard: Der Letzte stößt allein weiter")
	await _stop(game)
	game = _start("schwerkraft_billard", 4, [[1, 2], [3, 4]])
	_leave(game, 2)
	_leave(game, 3)
	_check(_rankings.is_empty(), "Billard endet, obwohl beide Teams da sind")
	_leave(game, 4)
	_check(_rankings.size() == 1, "Billard: Ein Team stößt allein weiter")
	await _stop(game)
	_done += 1


## Zwei fallen im selben Augenblick: gleicher Platz, gleiche Punkte.
func _test_same_moment() -> void:
	for id: String in ["sumo_ring", "kissenschlacht"]:
		var game := _start(id, 4)
		game._begin_fight()
		_fall(game, [4])
		_fall(game, [2, 3])
		_check(game._out_order.size() == 2 and game._out_order[1].size() == 2, "%s: Reihenfolge %s" % [id, game._out_order])
		game._end_round()
		_check(game._points[2] == game._points[3] and game._points[1] > game._points[2] and game._points[2] > game._points[4],
				"%s: Punkte %s" % [id, game._points])
		await _stop(game)
	_done += 1


func _fall(game: Minigame, ids: Array) -> void:
	for id: int in ids:
		game._avatars.get_avatar(id).global_position.y = game.OUT_Y - 1.0
	game._server_fight_tick(0.01)


## Flieger im Team: Die Letzten beider Teams stoßen zusammen.
func _test_flieger_same_moment() -> void:
	var game := _start("flieger", 4, [[1, 2], [3, 4]])
	game._begin_fight()
	game._eliminate(2, -1, "Test")
	game._eliminate(4, -1, "Test")
	for id in [1, 3]:
		game._store_state(id, Vector3(0, 200, 0), Quaternion.IDENTITY, 40.0, 0.5, false)
	game._server_tick(0.01)
	game._end_round()
	_check(game._alive.is_empty() and game._points.get(0, 0) == game._points.get(1, 0) and game._points.get(0, 0) > 0,
			"Zusammenstoß der Letzten: %s" % game._points)
	await _stop(game)
	_done += 1


## Jäger wird nur, wer noch da ist.
func _test_tung() -> void:
	for k in 12:
		var game := _start("tung_sahur", 4, [], "", [3, 4])
		_check(game._hunter in [1, 2], "Gegangener (%d) ist Jäger" % game._hunter)
		game.on_player_left(3)
		game.on_player_left(4)
		_check(_rankings.is_empty(), "Tung Sahur endet zu zweit")
		await _stop(game)
	_check(InputMap.has_action(&"drum"), "keine Taste zum Trommeln")
	_done += 1


## Überläufer: Die größere Mannschaft gewinnt nicht wegen ihrer Größe, und ein leeres Schiff lebt wieder.
func _test_defector() -> void:
	var game := _start("piratenschiffe", 5, [[1, 2, 3], [4, 5]], "ueberlaeufer")
	game._ships[0]["hp"] = float(game._ships[0]["max_hp"]) * 0.5
	game.force_finish()
	_check(_rankings[0][0] == [4, 5], "größere Mannschaft gewinnt mit dem schlechteren Schiff: %s" % [_rankings])
	await _stop(game)
	game = _start("piratenschiffe", 6, [[1, 2], [3, 4], [5, 6]], "ueberlaeufer")
	game._on_killed(1, "schwert", 3)
	game._on_killed(2, "schwert", 3)
	_check(game._crews_left() == 2, "Mannschaft ohne Lebende ist noch dabei")
	game._on_board(3, 0, 0.0, 0.0)
	_check(game._crews_left() == 3 and game._crews[0]["out"] < 0, "Überläufer auf dem leeren Schiff zählt als raus")
	await _stop(game)
	_done += 1


## Kartrennen: Der gegangene Führende verschwindet auch aus dem Fortschritt des Servers.
func _test_kart_ghost() -> void:
	var game := _start("kartrennen", 3)
	for id in [1, 2, 3]:
		var at: Vector3 = game._karts[id].global_position
		game._net[id] = { "pos": at, "heading": 0.0, "speed": 0.0, "steer": 0.0, "drift": 0, "boost": false, "t": 0.0, "vel": Vector3.ZERO }
	game._server_tick(1.0)
	game._sv_progress[3] = 900.0
	_leave(game, 3)
	game._server_tick(1.0)
	_check(not game._progress.has(3) and not game._sv_progress.has(3), "Gegangener fährt als Geist mit: %s" % game._progress)
	_check(game._comeback_gap(1) < 100.0 and not game._sv_comeback_race.has(1), "Aufholbonus gegen einen Geist")
	game._apply_progress({ 3: 900.0 }, {})
	_check(not game._progress.has(3), "verspätetes Paket holt den Geist zurück")
	await _stop(game)
	_done += 1


## Flak: Das Gerät eines Gegangenen wird frei, und nach der Vorbereitung setzt sich kein Geist mehr hin.
func _test_flak_seat() -> void:
	var game := _start("flugabwehr", 6, [[1, 2, 3], [4, 5, 6]])
	var station: int = game._rules.home_of(2)
	game._seat_everywhere(2, station)
	_check(game._rules.stations[station]["id"] == 2, "sitzt nicht")
	_leave(game, 2)
	_check(game._rules.stations[station]["id"] < 0 and not game._is_seated(2), "Gerät des Gegangenen bleibt besetzt")
	_leave(game, 5)
	game._server_tick(0.01, game.Rules.PREP_TIME + 0.1)
	_check(game._rules.station_of(5) < 0 and game._rules.station_of(3) >= 0, "Gegangener wird noch hingesetzt")
	await _stop(game)
	_done += 1


## Verstecken: Der Server misst wie der Client bis zur Oberfläche.
func _test_tap_distance() -> void:
	var game := _start("verstecken", 4)
	var seeker: int = game._seekers[0]
	var hider: int = game._hiders[0]
	game._on_state(game.State.SEEK, 100.0)
	var big := 0
	for k in Props.count():
		if maxf(Props.info(k)["size"].x, Props.info(k)["size"].z) > maxf(Props.info(big)["size"].x, Props.info(big)["size"].z):
			big = k
	game._disguise[hider] = big
	var size: Vector3 = Props.info(big)["size"]
	var half := maxf(size.x, size.z) / 2.0
	var a: PlayerAvatar = game._avatars.get_avatar(seeker)
	var v: PlayerAvatar = game._avatars.get_avatar(hider)
	v.global_position = Vector3(0, 0, 0)
	a.global_position = Vector3(half + 2.5, 0, half + 0.5) # an der Ecke, nah an der Wand
	_check(game._tap_distance(a.global_position, hider, v) < game.TAP_RANGE, "%s: Ecke zu weit weg" % Props.info(big)["name"])
	a.global_position = Vector3(half + 9.0, 0, 0)
	_check(game._tap_distance(a.global_position, hider, v) > game.TAP_RANGE + game.TAP_SLACK, "Antippen aus der Ferne")
	await _stop(game)
	_done += 1


## Stichfest: Solange einer die Erklärkarte liest, steht die Uhr der ersten Ansage.
func _test_reading() -> void:
	GameHelp.forget_all()
	var game := _start("stichfest", 3)
	_check(game._reading.has(1), "Karte offen, aber der Server weiß nichts davon")
	game._server_tick(5.0)
	_check(is_equal_approx(game._timer, game.BID_TIME), "Uhr läuft unter der Karte: %.1f" % game._timer)
	game._server_tick(GameHelp.CARD_TIME - 5.5)
	_check(is_equal_approx(game._timer, game.BID_TIME), "Uhr läuft unter der Karte")
	game._server_tick(1.0)
	_check(game._timer < game.BID_TIME and game._phase == game.Phase.BIDDING, "Uhr startet nach der Karte nicht")
	game._rpc_reading(true)
	_check(game._reading.is_empty(), "Lesezeit gibt es zweimal")
	await _stop(game)
	# Kennt man das Spiel, läuft die Uhr sofort
	game = _start("stichfest", 3)
	game._server_tick(1.0)
	_check(game._timer < game.BID_TIME, "Uhr steht ohne Karte")
	await _stop(game)
	_done += 1


func _test_stichfest_alone() -> void:
	var game := _start("stichfest", 3)
	_leave(game, 2)
	_check(_rankings.is_empty(), "Stichfest endet zu zweit")
	_leave(game, 3)
	game.finish_now()
	_check(_rankings.size() == 1, "Stichfest: Der Letzte spielt allein weiter")
	await _stop(game)
	_done += 1


## „Doppelt heiß“: Von den letzten beiden trägt höchstens einer eine Kartoffel.
func _test_double_hot() -> void:
	var game := _start("hot_potato", 5, [], "doppelt_heiss")
	for id in [5, 4]:
		game._alive.erase(id)
	game._set_holder(1, 1, -1)
	game._spuds[1].fuse = 20.0
	game._alive.erase(3) # die erste ist gerade geplatzt
	game._spuds[0].pause = 0.0
	game._server_spud(0, 0.01)
	var held: int = game._spuds.filter(func(s: Variant) -> bool: return s.holder >= 0).size()
	_check(held == 1, "die letzten beiden tragen %d Kartoffeln" % held)
	await _stop(game)
	_done += 1


## Bodenlava: Die bewegten Blöcke laufen erst ab dem Start, und die Meldung verschwindet wieder.
func _test_lava() -> void:
	var game := _start("bodenlava", 3)
	game._running = false
	game._clock = 0.0
	game._physics_process(3.0)
	_check(game._clock == 0.0, "Uhr der Blöcke läuft schon beim Laden")
	game._running = true
	game._physics_process(0.5)
	_check(game._clock == 0.5, "Uhr der Blöcke steht")
	game._eliminate([1] as Array[int])
	_check(game._center_label.text.begins_with("Verbrannt"), "keine Meldung")
	Engine.time_scale = 10.0
	await get_tree().create_timer(4.5).timeout
	Engine.time_scale = 1.0
	_check(game._center_label.text == "", "„Verbrannt!“ bleibt stehen")
	await _stop(game)
	_done += 1


## Plattformen: Wer in Durchgang 1 geht, zählt in Durchgang 2 nicht als Überlebender.
func _test_platforms() -> void:
	var game := _start("plattform_fallen", 4, [[1, 2], [3, 4]])
	_leave(game, 4)
	_leave(game, 3)
	game._add_round_points()
	var before: int = game._totals[3]
	game._on_new_round(2)
	game._eliminate([1] as Array[int])
	game._elapsed = 5.0
	game._eliminate([2] as Array[int])
	game._add_round_points()
	_check(game._totals[3] == before and game._totals[4] == 0, "Gegangene bekommen Punkte: %s" % game._totals)
	game._end_game()
	game.finish_now()
	_check(_rankings[0][0] == [1, 2], "Team der Gegangenen gewinnt: %s" % [_rankings])
	await _stop(game)
	# Solo: Geht der Führende, steht trotzdem ein Sieger da
	game = _start("plattform_fallen", 3)
	game._totals = { 1: 1, 2: 0, 3: 5 }
	NetworkManager.players.erase(3)
	game._end_game()
	_check(game._center_label.text.contains("Spieler 1"), "kein Siegername: %s" % game._center_label.text)
	await _stop(game)
	_done += 1


## Imbiss im Team: Nach dem Kassensturz (vorher niemand) jubelt das Siegerteam, nicht die vollste einzelne Kasse.
func _test_imbiss_team() -> void:
	var game := _start("mongo_imbiss", 4, [[1, 2], [3, 4]])
	game._on_game_over({ 1: [100.0, 0.0, 0.0, 100.0], 2: [0.0, 0.0, 0.0, 0.0], 3: [70.0, 0.0, 0.0, 70.0], 4: [60.0, 0.0, 0.0, 60.0] })
	var jubilant := func(id: int) -> bool: return game._characters[id].anim == "cheer"
	_check(not game._characters.keys().any(jubilant), "Jubel vor dem Ende des Kassensturzes")
	game._count._process(game._count.TIME)
	var cheering: Array = game._characters.keys().filter(jubilant)
	cheering.sort()
	_check(cheering == [3, 4], "Es jubeln %s" % [cheering])
	await _stop(game)
	_done += 1


## Mongo Fighters: Das Urteil des letzten Kampfs steht erst eine Weile, dann kommt „Runde vorbei“.
func _test_fighters_verdict() -> void:
	var game := _start("mongo_fighters", 4)
	game._begin_round()
	game._phase = game.Phase.FIGHT
	var own: int = game._fight_index_of(1)
	var other: int = 1 - own
	game._end_fight(other, game._fights[other]["a"], game._fights[other]["b"], "K.O.!")
	var enemy: int = game._fights[own]["b"] if game._fights[own]["a"] == 1 else game._fights[own]["a"]
	game._end_fight(own, 1, enemy, "K.O.!")
	_check(game._hud._message.text == "SIEG!", "Urteil sofort überschrieben: %s" % game._hud._message.text)
	game._process(1.0)
	_check(game._hud._message.text == "SIEG!", "Urteil zu kurz")
	game._process(1.2)
	_check(game._hud._message.text == "Runde vorbei", "„Runde vorbei“ fehlt")
	await _stop(game)
	_done += 1
