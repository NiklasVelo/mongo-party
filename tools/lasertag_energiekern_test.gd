extends Node
## Test der Mutation „Energiekern“ von Lasertag ohne Fenster (als Szene, das Spiel braucht die Autoloads):
##   godot --headless --path . res://tools/lasertag_energiekern_test.tscn
## Prüft auch, dass das normale Lasertag ohne die Mutation unverändert bleibt. Endet mit 0 (alles gut) oder 1.
## Der Physikschritt der Runde ist aus (außer beim Laufen der Bots), die Zeit spulen die Prüfungen selbst vor.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/lasertag/lasertag.tscn")
const Lasertag := preload("res://minigames/lasertag/lasertag.gd")
const Energiekern := preload("res://minigames/lasertag/energiekern.gd")
const TOP := Vector3(0, 1.55, 1.4) # auf dem Podest neben der Säule
const AWAY := Vector3(-3, 0.05, 3) # unten daneben

var _failed := 0
var _checks := 0
var _done: Array[String] = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	await get_tree().process_frame
	var tests: Array[Callable] = [_test_info, _test_normal, _test_one_hit, _test_times, _test_power, _test_end_early,
			_test_race, _test_client, _test_bots]
	for test in tests:
		await test.call()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == tests.size(), "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Laufende Runde, alle leben und stehen unten neben dem Podest. Spieler 1 = lokal.
func _start(count: int, mutation: String) -> Lasertag:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	var game: Lasertag = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("lasertag")
	game.mutation = mutation
	add_child(game)
	game.setup(game.players, [])
	game.set_physics_process(false)
	game.set_process(false)
	if game._core:
		game._core.set_physics_process(false)
	game.start()
	game._spawn_all = false
	await _ticks(2) # die Physik kennt jetzt die Karte
	for id in game.players:
		game._on_spawn(id, AWAY, 0.0)
		_put(game, id, AWAY)
	return game


func _put(game: Lasertag, id: int, pos: Vector3) -> void:
	game._spawned.erase(id) # sonst gilt noch der Startplatz
	var avatar := game._avatars.get_avatar(id)
	avatar.set_physics_process(false)
	avatar.set_process(false)
	avatar.global_position = pos


## So viele Treffer braucht shooter, bis victim (volle Leben) aus ist; dazu die Leben nach jedem Treffer.
func _hits_to_kill(game: Lasertag, shooter: int, victim: int) -> Array:
	_put(game, shooter, Vector3(-3, 0.05, 4.6))
	_put(game, victim, Vector3(-3, 0.05, 2.0))
	game._lives[victim] = game._max_lives()
	game._set_hitbox(victim, true)
	await _ticks(2)
	var lives: Array = []
	for i in 5:
		game._next_shot.clear() # die Feuerrate ist hier nicht das Thema
		game._server_shot(shooter, Vector3(-3, 1.5, 4.6), Vector3.FORWARD)
		lives.append(game._lives[victim])
		if not game._alive.has(victim):
			break
	return lives


func _advance(game: Lasertag, seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		game._core._physics_process(0.1)


func _test_info() -> void:
	var info := MinigameRegistry.get_info("lasertag")
	var core := info.get_mutation("energiekern")
	_check(core != null and core.chance == 20 and info.get_mutation("ein_treffer") != null, "Mutation nicht angemeldet")
	_check(Lasertag.CORE == "energiekern", "Kennung im Skript und in der info.tres verschieden")
	_done.append("info")


# --- Ohne die Mutation bleibt alles, wie es war -------------------------------------------------------

func _test_normal() -> void:
	var game := await _start(3, "")
	_check(game._core == null and not game.has_node("Energiekern"), "Kern im normalen Lasertag")
	_check(await _hits_to_kill(game, 1, 2) == [2, 1, 0], "normal: drei Treffer, je ein Leben")
	_check(game._points == { 1: 1, 2: 0, 3: 0 }, "normal: ein Punkt fürs Ausschalten, %s" % game._points)
	# Auf dem Podest zu stehen bringt nichts, auch nicht zu den Zeiten des Kerns
	_put(game, 1, TOP)
	for i in 700: # 70 s
		game._physics_process(0.1)
	_check(not game.has_node("Energiekern"), "Kern taucht im normalen Lasertag auf")
	_check(await _hits_to_kill(game, 1, 3) == [2, 1, 0], "normal: Podest macht stärker")
	game._update_hud()
	_check(not game._hint_label.text.contains("Energiekern"), "Hinweis im normalen Lasertag")
	game.free()
	_done.append("normal")


func _test_one_hit() -> void:
	var game := await _start(2, "ein_treffer")
	_check(game._core == null and await _hits_to_kill(game, 1, 2) == [0], "„Ein Treffer“ verändert")
	game.free()
	_done.append("ein_treffer")


# --- Regeln --------------------------------------------------------------------------------------

func _test_times() -> void:
	var game := await _start(3, "energiekern")
	var core := game._core
	_put(game, 1, TOP)
	_advance(game, 29.8)
	_check(not core.up and core.holder == -1 and not core._display.visible, "Kern vor 30 s")
	_put(game, 1, AWAY)
	_advance(game, 0.4)
	_check(core.up and core._display.visible, "kein Kern nach 30 s")
	# Neben dem Podest, auf halber Rampe und im Sprung daneben gibt es nichts, und er bleibt liegen
	for pos: Vector3 in [AWAY, Vector3(0, 0.8, 3.6), Vector3(2.4, 1.4, 0)]:
		_put(game, 1, pos)
		_advance(game, 0.2)
		_check(core.up and core.holder == -1, "Kern von %s aus geholt" % pos)
	_put(game, 1, AWAY)
	_advance(game, 40.0)
	_check(core.up, "Kern verschwindet von selbst")
	_put(game, 2, TOP)
	_advance(game, 0.1)
	_check(not core.up and core.holder == 2 and not core._display.visible and is_instance_valid(core._badge), "Kern nicht geholt")
	_advance(game, 4.7)
	_check(core.holder == 2, "wirkt keine 5 s")
	_advance(game, 0.4)
	_check(core.holder == -1 and core._badge == null, "wirkt länger als 5 s")
	_put(game, 2, AWAY)
	_advance(game, 19.6)
	_check(not core.up, "nächster Kern zu früh")
	_advance(game, 0.6)
	_check(core.up, "kein Kern 25 s nach dem Einsammeln")
	# Hinweis nur für den Träger selbst
	_check(core.hint() == "", "Hinweis ohne Kern")
	_put(game, 1, TOP)
	_advance(game, 0.1)
	_check(core.hint().contains("2 Leben (5)"), "Hinweis des Trägers: " + core.hint())
	game.free()
	_done.append("zeiten")


func _test_power() -> void:
	var game := await _start(3, "energiekern")
	_check(await _hits_to_kill(game, 1, 2) == [2, 1, 0], "ohne Kern nimmt ein Treffer mehr als ein Leben")
	game._on_spawn(2, AWAY, 0.0)
	game._core._apply(false, 1)
	_check(await _hits_to_kill(game, 1, 2) == [1, 0], "mit Kern nimmt ein Treffer nicht zwei Leben")
	_check(game._points[1] == 2, "Punkte mit Kern: %s" % game._points)
	_check(await _hits_to_kill(game, 3, 1) == [2, 1, 0], "auch andere schießen stärker")
	game.free()
	_done.append("staerke")


func _test_end_early() -> void:
	# Ausgeschaltet
	var game := await _start(3, "energiekern")
	game._core._apply(false, 2)
	game._on_hit(2, 1, game._points)
	_advance(game, 0.1)
	_check(game._core.holder == -1, "Kern überlebt den Träger")
	# Gegangen
	game._core._apply(false, 3)
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_advance(game, 0.1)
	_check(game._core.holder == -1, "Kern gehört jemandem, der weg ist")
	# Rundenende
	game._core._apply(true, 1)
	game._finish_game()
	_check(not game._core.up and game._core.holder == -1, "Kern nach dem Rundenende")
	_advance(game, 60.0)
	_check(not game._core.up, "Kern erscheint nach dem Rundenende")
	game.free()
	_done.append("ende")


## Gleichzeitig oben: genau einer bekommt ihn, und nicht immer derselbe.
func _test_race() -> void:
	var game := await _start(3, "energiekern")
	var winners := {}
	for id in [2, 3]:
		_put(game, id, TOP)
	for i in 60:
		game._core._apply(true, -1)
		_advance(game, 0.1)
		winners[game._core.holder] = true
	_check(winners.size() == 2 and winners.has(2) and winners.has(3), "Träger: %s" % [winners.keys()])
	game.free()
	_done.append("wettlauf")


## Ein Client entscheidet nichts selbst, er zeigt nur, was der Server schickt.
func _test_client() -> void:
	var game := await _start(3, "energiekern")
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	_check(not game.is_server(), "Test läuft nicht als Client")
	_put(game, 2, TOP)
	_advance(game, 60.0)
	_check(not game._core.up and game._core.holder == -1, "Client lässt den Kern selbst erscheinen")
	game._core._rpc_state(true, -1)
	_advance(game, 1.0)
	_check(game._core.up and game._core.holder == -1, "Client verteilt den Kern selbst")
	game._core._rpc_state(false, 2)
	_advance(game, 8.0)
	_check(game._core.holder == 2, "Client beendet die Wirkung selbst")
	game._core._rpc_state(false, -1)
	_check(game._core.holder == -1 and not game._core.up, "Ende kommt beim Client nicht an")
	NetworkManager.mode = NetworkManager.Mode.HOST
	game.free()
	_done.append("client")


# --- Bots ---------------------------------------------------------------------------------------

## Ein Bot, der niemanden sieht, läuft auf jeder Kartengröße zum Kern und kommt danach wieder herunter.
func _test_bots() -> void:
	# Achtfach vorspulen, jeder Schritt bleibt 1/60 s lang; gezählt werden Schritte, nicht Sekunden
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	for count: int in [2, 5, 9]:
		var game := await _start(count, "energiekern")
		var avatar := game._avatars.local_avatar
		avatar.bot_brain = game._bot_brain
		avatar.bot = true
		avatar.set_physics_process(true)
		avatar.set_process(true)
		var spots: Array = game._map.spawn_points
		for spot: Vector3 in [spots[0], spots[spots.size() / 3], spots[spots.size() / 2 + 3], Vector3(3, 0.05, -1), Vector3(-3, 0.05, 1)]:
			avatar.global_position = spot
			avatar.velocity = Vector3.ZERO
			game._spawned.erase(1)
			game._core._apply(true, -1)
			var ticks := 0
			while game._core.up and ticks < 60 * 40:
				await get_tree().physics_frame
				game._core._physics_process(1.0 / 60.0)
				ticks += 1
			_check(game._core.holder == 1, "%d Spieler: Bot von %s holt den Kern nicht, steht bei %s" % [count, spot, avatar.global_position])
			ticks = 0
			while avatar.global_position.y > 0.3 and ticks < 60 * 10:
				await get_tree().physics_frame
				ticks += 1
			_check(avatar.global_position.y <= 0.3, "%d Spieler: Bot bleibt auf dem Podest, %s" % [count, avatar.global_position])
		game.free()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	_done.append("bots")
