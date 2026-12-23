extends Node
## Test „Kochen spüren“ der Mongo-Küche: Hacken, Braten, Klingel, weiterlaufende Balken und Schlussbild:
##   godot --headless --path . res://tools/kueche_kochen_test.tscn
## Endet mit 0 (alles gut) oder 1. Die Regeln prüft tools/mongo_kueche_test.tscn.
## Für die Balken laufen zwei Fassungen des Spiels nebeneinander, Server und Client. Die Pakete gehen als Bytes mit
## Verzögerung und Schwankung hinüber, alles in festen Zeitschritten.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/mongo_kueche/mongo_kueche.tscn")
const Game := preload("res://minigames/mongo_kueche/mongo_kueche.gd")
const CookFx := preload("res://minigames/mongo_kueche/kueche_fx.gd")
const Toene := preload("res://minigames/mongo_kueche/kueche_toene.gd")
const Klang := preload("res://minigames/uboot_sonar/sonar_sounds.gd")
const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const Teams := preload("res://core/teams.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _results: Array = []


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	await _frames(2)
	_test_sounds()
	await _test_chopping()
	await _test_frying()
	await _test_bell()
	await _test_nobody_watching()
	await _test_bars_chop()
	await _test_bars_fry()
	await _test_bars_stall()
	await _test_finale(4, 2, [120, 80], "Team")
	await _test_finale(3, 0, [10, 50, 30], "Spieler 2")
	await _test_finale(12, 2, [90, 140], "Team", 2) # Eisschollen, der Spalt ist am Ende offen
	await _test_tie()
	await _test_time_limit()
	print("kueche_kochen_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Spiel, das nur läuft, wenn der Test es weiterdreht.
func _start(count: int, team_count: int, saat := 1) -> Game:
	GameManager.round_seed = saat
	_results.clear()
	# Genug Zeit bis zum Zeitlimit, sonst entfällt das Schlussbild
	GameManager._phase_end_msec = Time.get_ticks_msec() + 600000
	var game: Game = GameScene.instantiate()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		ids.append(id)
	var teams: Array = []
	for t in team_count:
		teams.append(ids.filter(func(id: int) -> bool: return (id - 1) % team_count == t))
	game.players = ids
	game.teams = teams
	game.info = MinigameRegistry.get_info("mongo_kueche")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _results.append(ranking))
	game.setup(ids, teams)
	game.start()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	return game


func _stop(game: Node) -> void:
	game.queue_free()
	await _frames(2)


func _stations(game: Game, type: int) -> Array[int]:
	var found: Array[int] = []
	for s in game.stations.size():
		if game.stations[s]["type"] == type:
			found.append(s)
	return found


func _stand_at(game: Game, id: int, s: int) -> void:
	var pos := game.station_world(game.kitchen_of[id], s)
	pos.z += -1.0 if game.stations[s]["pos"].z > 0.0 else 1.0
	game._avatars.get_avatar(id).global_position = pos
	game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


# --- Hören und Sehen ------------------------------------------------------------------------------

func _test_sounds() -> void:
	var toene := Toene.new()
	for stream: AudioStreamWAV in [toene.hacken(), toene.brutzeln()]:
		var peak := Klang.peak(stream)
		_check(peak > 0.25 and peak < 0.975, "Klang stumm oder übersteuert (%.2f)" % peak)
	_check(toene.hacken() == toene.hacken(), "Klang wird nur einmal gerechnet")
	_check(toene.hacken().loop_mode == AudioStreamWAV.LOOP_DISABLED and toene.hacken().get_length() < CookFx.BEAT, "Hieb kürzer als der Takt")
	_check(toene.brutzeln().loop_mode == AudioStreamWAV.LOOP_FORWARD, "Brutzeln läuft als Schleife")


func _test_chopping() -> void:
	var game := _start(4, 2)
	var fx: Node = game._cook_fx
	_check(fx != null, "Kochen ist zu hören und zu sehen")
	var k: int = game.kitchen_of[3]
	var board := _stations(game, R.Station.BOARD)[0]
	var arm: Node3D = game._avatars.get_avatar(3).character._arm_r
	game.items[k][board] = "tomate:r"
	fx._process(STEP)
	_check(fx.hits == 0 and arm.get_node_or_null("Messer") == null, "ohne Schneiden kein Hieb")
	# Spieler 3 (nicht man selbst) schneidet
	game.working = { 3: board }
	var lowest := INF
	var highest := -INF
	for i in 120:
		fx._process(STEP)
		if i > 20:
			lowest = minf(lowest, arm.rotation.x)
			highest = maxf(highest, arm.rotation.x)
	_check(absi(fx.hits - int(2.0 / CookFx.BEAT)) <= 1, "Hiebe im Takt (%d in 2 s)" % fx.hits)
	_check(highest - lowest > 0.8, "der Arm hackt (%.2f bis %.2f)" % [lowest, highest])
	_check(arm.get_node("Messer").visible, "Messer in der Hand")
	var parts: Dictionary = fx._boards[Vector2i(k, board)]
	_check(parts["chips"][0].color == game.Look.COLORS["tomate"] and (parts["chips"][0].emitting or parts["chips"][1].emitting),
			"Schnipsel in Zutatfarbe")
	_check(parts["sound"].playing, "Hieb ist zu hören")
	# Fertig geschnitten: sofort Schluss, auch wenn der Server ihn noch als Schneidenden führt
	game.items[k][board] = "tomate:g"
	var before: int = fx.hits
	for i in 40:
		fx._process(STEP)
	_check(fx.hits == before and not arm.get_node("Messer").visible, "fertig geschnitten: Messer weg")
	_check((parts["slot"] as Node3D).scale == Vector3.ONE, "Zutat wieder in Form")
	# Die eigene Figur hackt sofort los und hört sofort auf, ohne auf den Server zu warten
	_stand_at(game, 1, board)
	k = game.kitchen_of[1]
	game.items[k][board] = "salat:r"
	game.working = {}
	game._work(board)
	_check(game.chopping_at(1) == board, "eigene Figur schneidet sofort")
	game.clock += 0.25
	game.working = { 1: board }
	_check(game.chopping_at(1) == -1, "losgelassen: eigene Figur hört sofort auf")
	# Wer geht, schneidet nicht weiter
	game.working = { 3: board }
	fx._process(STEP)
	game.on_player_left(3)
	fx._process(STEP)
	_check(game.chopping_at(3) == -1, "wer geht, schneidet nicht mehr")
	await _stop(game)


func _test_frying() -> void:
	var game := _start(4, 2)
	var fx: Node = game._cook_fx
	var stove := _stations(game, R.Station.STOVE)[1]
	for k: int in 2:
		var parts: Dictionary = fx._stoves[Vector2i(k, stove)]
		var mine: bool = k == game._cam_kitchen
		# Zustand -> [Fett, Dampf, Rauch, Ton]
		for step: Array in [["fleisch:r", true, false, false, true], ["fleisch:b", true, true, false, true],
				["fleisch:v", false, false, true, false], ["", false, false, false, false]]:
			game.items[k][stove] = step[0]
			fx._process(STEP)
			_check(parts["fat"].emitting == step[1] and parts["steam"].emitting == step[2] and parts["smoke"].emitting == step[3],
					"Pfanne „%s“: Fett, Dampf und Rauch passen" % step[0])
			_check(parts["sound"].playing == (step[4] and mine), "Pfanne „%s“ in Küche %d: Brutzeln nur in der eigenen" % [step[0], k])
	# Rundenende: alles aus
	game.items[game._cam_kitchen][stove] = "fleisch:b"
	fx._process(STEP)
	fx.stop()
	var own: Dictionary = fx._stoves[Vector2i(game._cam_kitchen, stove)]
	_check(not own["sound"].playing and not own["steam"].emitting and not own["fat"].emitting, "Rundenende: Herd aus")
	await _stop(game)


func _test_bell() -> void:
	var game := _start(4, 2)
	var serve := _stations(game, R.Station.SERVE)[0]
	var k: int = game.kitchen_of[1]
	_stand_at(game, 1, serve)
	game.held[1] = "teller:salat:g"
	game._rpc_use(serve)
	_check(game._cook_fx.rings == 0, "halbes Gericht: keine Klingel")
	game.orders[k] = [[0, game.clock + 60.0, 60.0]]
	game.held[1] = "teller:salat:g+tomate:g"
	game._rpc_use(serve)
	_check(game.served[k] == 1 and game._cook_fx.rings == 1, "serviert: es klingelt")
	game._on_event("served", 1 - k, 0, 25, 2)
	_check(game._cook_fx.rings == 1, "die Klingel der anderen Küche hört man nicht")
	await _stop(game)


## Dedizierter Server und Bots ohne Fenster bauen nichts davon.
func _test_nobody_watching() -> void:
	for mode: int in [NetworkManager.Mode.SERVER, NetworkManager.Mode.CLIENT]:
		NetworkManager.mode = mode
		var node := Node3D.new()
		add_child(node)
		_check(CookFx.make(node) == null and node.get_child_count() == 0, "Modus %d: keine Effekte ohne Zuschauer" % mode)
		node.free()
	NetworkManager.mode = NetworkManager.Mode.HOST


# --- Balken beim Client ---------------------------------------------------------------------------

## Server und Client nebeneinander laufen lassen. tick(t) steuert den Server vor jedem Schritt.
## Liefert je Schritt [Balken Server, Balken Client, Gegenstand Client, Gegenstand Server] für diese Station.
func _run_pair(server: Game, client: Game, k: int, s: int, seconds: float, tick: Callable, stalled_after := INF) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var wire: Array = [] # [Ankunft, Bytes]
	var result: Array = []
	var t := 0.0
	while t < seconds:
		NetworkManager.mode = NetworkManager.Mode.HOST
		tick.call(t)
		server.clock += STEP
		var waited: float = server._sync_timer
		server._server_tick(STEP)
		if server._sync_timer > waited and t < stalled_after: # gerade verschickt
			var at := t + 0.08 + rng.randf() * 0.04
			wire.append([maxf(at, wire[-1][0]) if not wire.is_empty() else at, var_to_bytes(server._state())])
		NetworkManager.mode = NetworkManager.Mode.CLIENT
		while not wire.is_empty() and wire[0][0] <= t:
			client._rpc_state.callv(bytes_to_var(wire.pop_front()[1]))
		client.clock += STEP
		client._predict(STEP)
		result.append([server.progress[k][s], client.bar_progress(k, s), client.items[k][s], server.items[k][s]])
		t += STEP
	NetworkManager.mode = NetworkManager.Mode.HOST
	return result


func _pair() -> Array[Game]:
	var server := _start(4, 2)
	server.name = "Server"
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	var client := _start(4, 2)
	NetworkManager.mode = NetworkManager.Mode.HOST
	return [server, client]


## Solange der Gegenstand gleich bleibt: Der Balken steigt in jedem Bild ein wenig, nie rückwärts und nie im Sprung.
func _check_smooth(values: Array, rate: float, item: String, what: String) -> void:
	var stands := 0
	var steps := 0
	var biggest := 0.0
	var back := 0.0
	var error := 0.0
	for i in range(1, values.size()):
		if values[i][2] != item or values[i - 1][2] != item or values[i][1] <= 0.0:
			continue
		var change: float = values[i][1] - values[i - 1][1]
		steps += 1
		if change < rate * STEP * 0.2:
			stands += 1
		biggest = maxf(biggest, change)
		back = minf(back, change)
		if values[i][3] == item: # sonst ist das Paket mit dem neuen Zustand noch unterwegs
			error = maxf(error, absf(values[i][0] - values[i][1]))
	_check(steps > 60, "%s: genug Bilder (%d)" % [what, steps])
	_check(stands < steps * 0.12, "%s: der Balken läuft in jedem Bild (%d von %d Bildern steht er)" % [what, stands, steps])
	_check(biggest < rate * STEP * 3.0, "%s: kein Sprung (größter Schritt %.3f, normal %.3f)" % [what, biggest, rate * STEP])
	_check(back >= 0.0, "%s: nie rückwärts (%.4f)" % [what, back])
	_check(error < rate * 0.25, "%s: nah am Server (%.3f)" % [what, error])


func _test_bars_chop() -> void:
	var games := _pair()
	var server := games[0]
	var client := games[1]
	var board := _stations(server, R.Station.BOARD)[0]
	var k: int = server.kitchen_of[1]
	for id: int in [1, 3]:
		_stand_at(server, id, board)
	server.items[k][board] = "tomate:r"
	server._dirty = true
	var values := _run_pair(server, client, k, board, 3.2, func(t: float) -> void:
		if t > 0.3 and t < 3.0:
			server._workers[1] = [board, server.clock + 0.35])
	_check_smooth(values, 1.0 / R.CHOP_TIME, "tomate:r", "Schneiden")
	_check(client.items[k][board] == "tomate:g" and client.bar_progress(k, board) < 0.05, "geschnitten: Balken beim Client leer")
	# Zu zweit am selben Brett geht es doppelt so schnell, auch beim Client
	server.items[k][board] = "kaese:r"
	server.progress[k][board] = 0.0
	server._workers.clear()
	server._dirty = true
	values = _run_pair(server, client, k, board, 1.3, func(_t: float) -> void:
		for id: int in [1, 3]:
			server._workers[id] = [board, server.clock + 0.35])
	_check_smooth(values, 2.0 / R.CHOP_TIME, "kaese:r", "zu zweit schneiden")
	# Losgelassen: Der Balken bleibt beim Stand des Servers stehen
	server.items[k][board] = "salat:r"
	server.progress[k][board] = 0.0
	server._workers.clear()
	server._dirty = true
	values = _run_pair(server, client, k, board, 2.5, func(t: float) -> void:
		if t < 0.8:
			server._workers[1] = [board, server.clock + 0.35])
	_check(client.working.is_empty(), "Client weiß, dass niemand mehr schneidet")
	_check(absf(values[-1][0] - values[-1][1]) < 0.01 and values[-1][0] > 0.3 and values[-1][0] < 0.7,
			"losgelassen: gleicher Stand (%.3f, %.3f)" % [values[-1][0], values[-1][1]])
	await _stop(server)
	await _stop(client)


func _test_bars_fry() -> void:
	var games := _pair()
	var server := games[0]
	var client := games[1]
	var stove := _stations(server, R.Station.STOVE)[0]
	var k: int = server.kitchen_of[1]
	server.items[k][stove] = "fleisch:r"
	server._dirty = true
	var values := _run_pair(server, client, k, stove, R.COOK_TIME + R.BURN_TIME + 0.4, func(_t: float) -> void: pass)
	_check_smooth(values, 1.0, "fleisch:r", "Braten")
	_check_smooth(values, 1.0, "fleisch:b", "Anbrennen")
	_check(client.items[k][stove] == "fleisch:v", "verbrannt kommt an")
	# Neues Fleisch in derselben Pfanne: Der Balken fängt vorn an, statt langsam zurückzulaufen
	server.items[k][stove] = "fleisch:r"
	server.progress[k][stove] = 0.0
	server._dirty = true
	values = _run_pair(server, client, k, stove, 0.5, func(_t: float) -> void: pass)
	_check(values[-1][1] < 0.6 and client.items[k][stove] == "fleisch:r", "neues Fleisch: Balken von vorn (%.2f)" % values[-1][1])
	await _stop(server)
	await _stop(client)


## Kommt lange nichts vom Server, bleibt der Balken kurz vor dem Ende stehen. Gar oder verbrannt entscheidet nur er.
func _test_bars_stall() -> void:
	var games := _pair()
	var server := games[0]
	var client := games[1]
	var stove := _stations(server, R.Station.STOVE)[0]
	var k: int = server.kitchen_of[1]
	server.items[k][stove] = "fleisch:r"
	server._dirty = true
	var values := _run_pair(server, client, k, stove, R.COOK_TIME + 3.0, func(_t: float) -> void: pass, 2.0)
	_check(client.items[k][stove] == "fleisch:r", "Client macht nichts von selbst gar")
	_check(values[-1][1] < R.COOK_TIME and values[-1][1] > R.COOK_TIME - 0.3, "Balken wartet kurz vor gar (%.2f)" % values[-1][1])
	await _stop(server)
	await _stop(client)


# --- Rundenende -----------------------------------------------------------------------------------

func _advance_finale(game: Game, seconds: float) -> void:
	var time := 0.0
	while time < seconds:
		game._finale._process(0.05)
		time += 0.05


func _test_finale(count: int, team_count: int, scores: Array, winner: String, saat := 1) -> void:
	var game := _start(count, team_count, saat)
	game.raw_scores.assign(scores)
	game.served.assign(scores.map(func(points: int) -> int: return points / 10))
	var best := scores.find(scores.max())
	game.clock = R.ROUND_TIME
	game.orders = game.orders.map(func(_o: Array) -> Array: return [[0, 999.0, 60.0]])
	game._server_tick(STEP)
	_check(game._game_over and _results.is_empty(), "Feierabend: die Ergebnistafel wartet")
	_check(game._finale.is_running() and game._finale.is_shown(), "Schlussbild läuft")
	_check(game._finale._banner.big.begins_with(winner), "Schlussbild nennt den Sieger („%s“)" % game._finale._banner.big)
	_check(game._finale._banner.note == "Feierabend! %d Punkte mit %d Gerichten" % [scores[best], scores[best] / 10],
			"Schlussbild nennt Punkte und Gerichte („%s“)" % game._finale._banner.note)
	var winners: Array = game.members[best]
	_check(game._finale._figures.size() == winners.size(), "alle Sieger auf dem Bild (%d)" % game._finale._figures.size())
	for id: int in winners:
		var spot: Vector3 = game._podium[id].global_position - R.kitchen_origin(best, game.members.size())
		_check(absf(spot.x) < R.HALF_W and absf(spot.z) < 4.0, "Sieger steht in seiner Küche %s" % spot)
		if game.variant == R.Kitchen.FLOES:
			_check(spot.x > R.floe_gap(game.clock) / 2.0 + 0.4, "Sieger steht nicht im Wasser (%.1f)" % spot.x)
		for other: int in winners:
			_check(other == id or game._podium[id].global_position.distance_to(game._podium[other].global_position) > 1.0, "Sieger stehen ineinander")
	game._server_tick(STEP)
	_advance_finale(game, 3.5)
	_check(_results.is_empty(), "nach 3,5 s steht das Schlussbild noch")
	_advance_finale(game, 1.0)
	_check(_results.size() == 1, "nach 4 s kommt das Ergebnis genau einmal (%d)" % _results.size())
	if _results.size() == 1:
		_check(_results[0][0] == game.members[best], "Sieger vorn: %s" % [_results[0]])
	game.force_finish()
	_check(_results.size() == 1, "danach nicht noch einmal")
	await _stop(game)


## Gleichstand zweier Teams: Das Schlussbild nennt beide, jedes jubelt in seiner Küche, die Tafel kommt genauso später.
func _test_tie() -> void:
	var game := _start(4, 2)
	game.raw_scores.assign([50, 50])
	game._end_game()
	_check(game._finale.is_running() and game._finale.is_shown() and _results.is_empty(), "Gleichstand: Schlussbild läuft, Tafel wartet")
	var banner: Control = game._finale._banner
	_check(banner.big == "%s & %s" % [Teams.team_name(0), Teams.team_name(1)] and banner.small == "Gleichstand",
			"beide Teams genannt („%s: %s“)" % [banner.small, banner.big])
	_check(banner.note == "Feierabend! 50 Punkte", "Punkte beim Gleichstand („%s“)" % banner.note)
	_check(not game._hand_label.visible and not game._hint_label.visible, "Tastenhinweise liegen unter dem Namensband")
	_check(game._podium.is_empty() and game._finale._camera == null, "Gleichstand: Kamera bleibt bei der eigenen Küche")
	for avatar: PlayerAvatar in game._avatars.avatars.values():
		_check(avatar.forced_anim == "cheer" and not avatar.hide_model, "Gleichstand: alle jubeln")
	_advance_finale(game, 4.5)
	game.force_finish()
	_check(_results.size() == 1 and _results[0].size() == 1 and _results[0][0].size() == 4, "Gleichstand: alle vorn %s" % [_results])
	await _stop(game)


func _test_time_limit() -> void:
	# Zeitlimit mitten im Schlussbild: sofort das Ergebnis
	var game := _start(4, 2)
	game.raw_scores.assign([20, 70])
	game._end_game()
	_advance_finale(game, 1.0)
	_check(_results.is_empty(), "Schlussbild läuft noch")
	game.force_finish()
	_check(_results.size() == 1 and _results[0][0] == [2, 4], "Zeitlimit im Schlussbild: Ergebnis sofort %s" % [_results])
	await _stop(game)
	# Zeitlimit ohne vorheriges Ende
	game = _start(4, 2)
	game.raw_scores.assign([20, 10])
	game.force_finish()
	_check(_results.size() == 1 and _results[0][0] == [1, 3], "Zeitlimit: Ergebnis sofort %s" % [_results])
	await _stop(game)
	# Ein Sieger geht mitten im Schlussbild
	game = _start(4, 2)
	game.raw_scores.assign([20, 10])
	game._end_game()
	_advance_finale(game, 1.0)
	game.on_player_left(1)
	await _frames(2)
	_advance_finale(game, 4.0)
	_check(_results.size() == 1 and _results[0][0].has(3), "Sieger geht im Schlussbild: Ergebnis kommt trotzdem")
	await _stop(game)
