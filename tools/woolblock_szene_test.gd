extends Node
## Test der Woolblock-Szene ohne Fenster (die reinen Regeln prüft tools/woolblock_test.gd):
##   godot --headless --path . res://tools/woolblock_szene_test.tscn
## Prüft: Wiederkehrende Blöcke tragen ab dem ersten Moment des Countdowns, und wer geht, während
## die Stürze einer Runde laufen, ändert nichts an den Siegern.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")

var _failed := 0
var _checks := 0
var _world: Node3D
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Der Test spielt den Server
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	var main := Node.new()
	main.name = "Main"
	_world = Node3D.new()
	_world.name = "World"
	main.add_child(_world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await _test_restored_blocks()
	await _test_leave_after_all_fell()
	await _test_leave_while_last_falls()
	await _test_leave_while_one_stands()
	await _test_leave_in_countdown()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start(count: int) -> Minigame:
	var info := MinigameRegistry.get_info("woolblock")
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		ids.append(id)
	GameManager.participants = ids
	GameManager.teams = []
	GameManager.phase = GameManager.Phase.PLAYING
	var game: Minigame = load(info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = info
	game.players = ids.duplicate()
	GameManager.minigame = game
	_ranking = []
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_world.add_child(game)
	game.setup(game.players, [])
	game.start()
	game.set_physics_process(false) # den Takt des Servers gibt der Test vor
	return game


func _end(game: Minigame) -> void:
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame


## Runde beginnen und die Blöcke sofort verschwinden lassen.
func _drop(game: Minigame) -> void:
	game._begin_round()
	game._countdown = 0.0
	game._server_tick(0.0)
	_check(game._phase == game.Phase.FALLING, "Blöcke verschwinden nicht")


func _leave(game: Minigame, id: int) -> void:
	NetworkManager.players.erase(id)
	game.on_player_left(id)


## Rest der Wartezeit auf Stürze ablaufen lassen, falls das Spiel nicht schon vorbei ist.
func _finish_falling(game: Minigame) -> void:
	if game._phase == game.Phase.FALLING:
		game._server_tick(game.HOLD_TIME + 0.1)


func _test_restored_blocks() -> void:
	var game := _start(2)
	_drop(game)
	await get_tree().create_timer(2.2).timeout # bis die Blöcke unten und unsichtbar sind
	var gone: Array = range(game._bodies.size()).filter(func(cell: int) -> bool: return not game._bodies[cell].visible)
	_check(not gone.is_empty(), "keine Blöcke verschwunden")
	# Spieler 1 geht im selben Moment, in dem der Countdown beginnt, auf einen wiederkehrenden Block
	var cell: int = gone[gone.size() / 2]
	var own: PlayerAvatar = game._avatars.get_avatar(1)
	own.teleport(game._cell_center(cell) + Vector3(0, 0.05, 0), 0.0)
	game._begin_round()
	_check(game._phase == game.Phase.COUNTDOWN, "Countdown läuft nicht")
	var lowest := 0.0
	for i in 60:
		await get_tree().physics_frame
		game._wobble_warning()
		lowest = minf(lowest, own.global_position.y)
	_check(lowest > -0.1, "Figur sackt auf einem wiederkehrenden Block %.2f m ab" % -lowest)
	for i: int in gone:
		var body: StaticBody3D = game._bodies[i]
		var mesh: Node3D = body.get_child(0)
		if not mesh.global_position.is_equal_approx(game._cell_center(i) + Vector3(0, -game.BLOCK_THICKNESS / 2.0, 0)):
			_check(false, "Block %d steht nicht wieder an seinem Platz: %s" % [i, mesh.global_position])
			break
	# Verschwinden mitten im Hochfahren darf nichts durcheinanderbringen
	_check(gone.all(func(i: int) -> bool: return game._bodies[i].collision_layer == 1), "Block ohne Kollision zurück")
	await _end(game)


## 1, 2 und 3 stürzen in derselben Runde, danach geht einer, bevor gezählt wird.
func _test_leave_after_all_fell() -> void:
	var game := _start(4)
	game._eliminate([4] as Array[int]) # früher raus, schaut zu
	_drop(game)
	game._eliminate([1, 2, 3] as Array[int])
	_leave(game, 3)
	_finish_falling(game)
	_check(game._phase == game.Phase.OVER, "Spiel endet nicht")
	_check("Spieler 1" in game._center_label.text and "Spieler 2" in game._center_label.text,
			"Siegerliste unvollständig: „%s“" % game._center_label.text)
	_check(not "Spieler 4" in game._center_label.text and not "Spieler 3" in game._center_label.text, "falscher Sieger genannt")
	await get_tree().create_timer(game.END_DELAY + 0.3).timeout
	_check(not _ranking.is_empty() and _sorted(_ranking[0]) == [1, 2], "Rangliste: %s" % [_ranking])
	await _end(game)
	# Dasselbe, aber der Zuschauer geht
	game = _start(4)
	game._eliminate([4] as Array[int])
	_drop(game)
	game._eliminate([1, 2, 3] as Array[int])
	_leave(game, 4)
	_finish_falling(game)
	_check("Spieler 1" in game._center_label.text and "Spieler 3" in game._center_label.text,
			"Zuschauer geht, Siegerliste: „%s“" % game._center_label.text)
	await _end(game)


## 1 ist schon gezählt, 2 stürzt noch, ein Zuschauer geht: Beide gewinnen, nicht nur der Langsamere.
func _test_leave_while_last_falls() -> void:
	var game := _start(3)
	game._eliminate([3] as Array[int])
	_drop(game)
	game._eliminate([1] as Array[int])
	_leave(game, 3)
	if game._phase == game.Phase.FALLING:
		game._eliminate([2] as Array[int])
	_finish_falling(game)
	_check("Spieler 1" in game._center_label.text and "Spieler 2" in game._center_label.text,
			"Letzter stürzt noch, Siegerliste: „%s“" % game._center_label.text)
	await _end(game)


## Zu zweit, einer geht während der Stürze, der andere steht: Er gewinnt, statt allein weiterzuspielen.
func _test_leave_while_one_stands() -> void:
	var game := _start(2)
	_drop(game)
	_leave(game, 2)
	_finish_falling(game)
	_check(game._phase == game.Phase.OVER and game._center_label.text == "Spieler 1 gewinnt!",
			"Der Letzte gewinnt nicht: Phase %d, „%s“" % [game._phase, game._center_label.text])
	await _end(game)


func _test_leave_in_countdown() -> void:
	var game := _start(2)
	game._begin_round()
	_leave(game, 2)
	_check(game._phase == game.Phase.OVER and game._center_label.text == "Spieler 1 gewinnt!", "Weggang im Countdown beendet nicht")
	await _end(game)


func _sorted(ids: Array) -> Array:
	var result := ids.duplicate()
	result.sort()
	return result
