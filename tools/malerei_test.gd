extends Node
## Test der Malerei-Arena ohne Fenster:
##   godot --headless --path . res://tools/malerei_test.tscn
## Prüft: eine Bombe an der Bande färbt den Teil, der auf dem Feld liegt, die Anzeige der Extra-Bomben stimmt
## mit dem Server überein, die Rekordgrenze lässt die ganze Fläche beider Arenen zu, und niemand springt
## über die Bande aus der Arena.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")

var _failed := 0
var _checks := 0
var _world: Node3D


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen landen direkt beim „Server“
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
	await _test_bomb_at_border()
	await _test_extra_bombs()
	await _test_record_limit()
	await _test_jump_over_border()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start(count: int, team_count := 0) -> Minigame:
	var info := MinigameRegistry.get_info("malerei")
	NetworkManager.players.clear()
	var ids: Array[int] = []
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		ids.append(id)
	GameManager.participants = ids
	GameManager.teams = []
	for t in team_count:
		GameManager.teams.append(ids.filter(func(id: int) -> bool: return id % team_count == t))
	GameManager.phase = GameManager.Phase.PLAYING
	var game: Minigame = load(info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = info
	game.players = ids.duplicate()
	game.teams = GameManager.teams.duplicate(true)
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, game.teams)
	game.start()
	game.set_process(false) # Zeit läuft nur, wenn der Test es will
	return game


func _end(game: Minigame) -> void:
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame


## Felder, deren Mitte im Bombenkreis liegt und die kein Hindernis sind.
func _tiles_in_circle(game: Minigame, center: Vector3) -> int:
	var count := 0
	for index: int in game._tiles.size():
		var c: Vector3 = game._tile_center(index)
		if game._tiles[index] != game.BLOCKED and Vector2(c.x - center.x, c.z - center.z).length() <= game.BOMB_RADIUS:
			count += 1
	return count


func _test_bomb_at_border() -> void:
	var game := _start(2)
	# Spieler 1 steht 1 bis 2,7 m vor einer der vier Banden und schaut hinaus: Die Mitte liegt dahinter
	for side in 4:
		for gap: float in [1.0, 1.5, 2.0, 2.7]:
			game._tiles.fill(game.FREE)
			game._last_bomb.clear()
			game._bomb_cooldown = 0.0
			var facing: float = side * PI / 2.0
			var forward := Vector3(-sin(facing), 0, -cos(facing))
			game._avatars.get_avatar(1).teleport(forward * (game._half - gap) + Vector3(0, 0.05, 0), facing)
			var wanted := _tiles_in_circle(game, forward * (game._half - gap + game.BOMB_DISTANCE))
			game._try_bomb()
			_check(wanted > 0 and game._tiles.count(0) == wanted,
					"Bombe an Bande %d aus %.1f m färbt %d statt %d Felder" % [side, gap, game._tiles.count(0), wanted])
	# Ganz weit draußen färbt nichts, auch nicht auf der anderen Seite
	game._tiles.fill(game.FREE)
	game._paint_circle(Vector3(game._half + 5.0, 0, 0), game.BOMB_RADIUS, 0)
	_check(game._tiles.count(0) == 0, "Kreis weit neben dem Feld färbt etwas")
	await _end(game)


func _test_extra_bombs() -> void:
	var game := _start(2)
	game._extra_bombs[1] = 2
	game._on_extra_changed(1, 2)
	# Mitten in der Abklingzeit: kostet eine Extra-Bombe
	game._last_bomb[1] = Time.get_ticks_msec() - 1000
	game._bomb_cooldown = 2.0
	game._try_bomb()
	_check(game._extra_bombs[1] == 1 and game._own_extra == 1, "Extra-Bombe: Server %d, Anzeige %d" % [game._extra_bombs[1], game._own_extra])
	# In den letzten 0,3 s nimmt der Server schon wieder eine normale Bombe: Der Vorrat bleibt, auch in der Anzeige
	game._last_bomb[1] = Time.get_ticks_msec() - 2850
	game._bomb_cooldown = 0.15
	game._try_bomb()
	_check(game._extra_bombs[1] == 1, "Kulanz kostet eine Extra-Bombe")
	_check(game._own_extra == game._extra_bombs[1], "Kulanz: Server hat %d Extra-Bomben, Anzeige %d" % [game._extra_bombs[1], game._own_extra])
	await _end(game)


## Eine Gruppe malt alles an: Auch dieser Wert muss als Rekord zählen.
func _test_record_limit() -> void:
	for count: int in [2, 12]:
		var game := _start(count, 2 if count > 2 else 0)
		for index: int in game._tiles.size():
			if game._tiles[index] != game.BLOCKED:
				game._set_tile(index, 0)
		game._finish_game()
		var values: Array = game._record_entries.map(func(e: Dictionary) -> float: return e["value"])
		print("%d Spieler: %d Felder zu bemalen, Rekordgrenze %d" % [count, game._paintable, game.info.record_max])
		_check(values.has(float(game._paintable)), "%d Spieler: %d Felder zählen nicht als Rekord (Grenze %d)" % [
				count, game._paintable, game.info.record_max])
		_check(game.info.record_max <= game.TILES_MANY * game.TILES_MANY, "Rekordgrenze über der größten Arena")
		await _end(game)


## Mit Anlauf gegen jede Bande springen, auch vom höchsten Punkt eines Sprungs aus geschubst: Man bleibt drin.
func _test_jump_over_border() -> void:
	var game := _start(2)
	var own: PlayerAvatar = game._avatars.get_avatar(1)
	own.bot = true # die Figur steuert der Test
	for pushed: bool in [false, true]:
		for side in 4:
			var facing: float = side * PI / 2.0
			var forward := Vector3(-sin(facing), 0, -cos(facing))
			own.camera_yaw = 0.0
			own.teleport(forward * (game._half - 3.0) + Vector3(3.0 * absf(forward.z), 0.05, 3.0 * absf(forward.x)), facing)
			own.bot_brain = func(_pos: Vector3) -> Vector2:
				own.bot_wants_jump = true
				return Vector2(forward.x, forward.z)
			for i in 120:
				await get_tree().physics_frame
				if pushed and i == 35:
					own.knockback(forward * game.KNOCK_SPEED + Vector3.UP * game.KNOCK_UP)
			var at := own.global_position
			_check(at.y > -0.1 and absf(at.x) < game._half and absf(at.z) < game._half,
					"Bande %d%s: Figur springt aus der Arena, nach 2 s bei %s" % [side, " (geschubst)" if pushed else "", at])
	await _end(game)
