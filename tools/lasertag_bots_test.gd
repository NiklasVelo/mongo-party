extends Node
## Test der Lasertag-Bots ohne Fenster (als Szene, das Spiel braucht die Autoloads):
##   godot --headless --path . res://tools/lasertag_bots_test.tscn
## Ein Bot, der niemanden sieht, läuft auf jeder Kartengröße 40 Sekunden lang von Startplatz zu Startplatz und bleibt
## dabei nirgends hängen, auch nicht an Kisten, Säulen und Mauerwinkeln in den Zellen. Danach stehen Startpunkte direkt
## an jedem Hindernis (dort steht er nach einem Kampf). Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/lasertag/lasertag.tscn")
const Lasertag := preload("res://minigames/lasertag/lasertag.gd")
const SECONDS := 40
## Festhängen: nach einer Sekunde und nach einer halben noch am selben Fleck (normal läuft er 6,5 m/s)
const SPOT := 0.6

var _failed := 0
var _checks := 0


func _ready() -> void:
	seed(2858)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	GameManager.phase = GameManager.Phase.PLAYING
	await get_tree().process_frame
	# Achtfach vorspulen, jeder Schritt bleibt 1/60 s lang; gezählt werden Schritte, nicht Sekunden
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	var done := 0
	for count: int in [4, 8, 12]:
		await _test_walk(count)
		done += 1
	_check(done == 3, "nicht bis zum Ende gekommen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Laufende Runde, in der nur der lokale Bot (Spieler 1) lebt.
func _start(count: int) -> Lasertag:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	var game: Lasertag = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("lasertag")
	add_child(game)
	game.setup(game.players, [])
	game.set_physics_process(false)
	game.set_process(false)
	game.start()
	game._spawn_all = false
	game._on_spawn(1, game._map.spawn_points[0], 0.0)
	var avatar := game._avatars.local_avatar
	avatar.bot_brain = game._bot_brain
	avatar.bot = true
	return game


func _test_walk(count: int) -> void:
	var game := await _start(count)
	var avatar := game._avatars.local_avatar
	var trail: Array[Vector3] = []
	var goals := {}
	var way := 0.0
	var stuck := 0
	for i in 60 * SECONDS:
		await get_tree().physics_frame
		avatar.camera_yaw = game._yaw # macht sonst _process
		goals[game._bot_goal] = true
		if not trail.is_empty():
			way += trail[-1].distance_to(avatar.global_position)
		trail.append(avatar.global_position)
		if trail.size() > 60:
			var before: Vector3 = trail.pop_front()
			if before.distance_to(trail[-1]) < SPOT and trail[30].distance_to(trail[-1]) < SPOT:
				stuck += 1
				if stuck == 1:
					_check(false, "%d Spieler: Bot hängt bei %s auf dem Weg nach %s" % [count, trail[-1], game._bot_goal])
	_check(stuck == 0, "%d Spieler: Bot hängt %.1f von %d s" % [count, stuck / 60.0, SECONDS])
	_check(way > SECONDS * PlayerAvatar.SPEED * 0.85, "%d Spieler: Bot läuft nur %d m" % [count, way])
	_check(goals.size() >= 3, "%d Spieler: Bot kommt nur zu %d Zielen" % [count, goals.size()])
	# Von jeder Stelle direkt an einem Hindernis kommt er wieder weg
	var home := Vector2(game._map.spawn_points[0].x, game._map.spawn_points[0].z)
	for cell: Vector2i in game._map._props:
		if cell.x >= game._map.cells / 2:
			continue # Spiegelbild
		var center := game._map.cell_center(cell)
		for angle in 4:
			var spot := center + Vector3(2.0, 0.05, 0).rotated(Vector3.UP, angle * PI / 2.0)
			if game._map.bot_paths().find(home, Vector2(spot.x, spot.z))[-1].distance_to(Vector2(spot.x, spot.z)) > 0.5:
				continue # abgeschlossen, da kommt kein Bot hin
			avatar.global_position = spot
			avatar.velocity = Vector3.ZERO
			game._bot_path.clear()
			game._bot_has_goal = false
			var away := 0.0
			for i in 40:
				await get_tree().physics_frame
				avatar.camera_yaw = game._yaw
				away = maxf(away, avatar.global_position.distance_to(spot))
			_check(away > 1.0, "%d Spieler: Bot kommt von %s nicht weg" % [count, spot])
	# Ziel in einer abgeschlossenen Ecke (ein Spieler ist hineingesprungen): so nah wie möglich, dann woanders hin
	if count == 12:
		avatar.global_position = game._map.spawn_points[0]
		game._bot_goal = Vector3(-27, 0.05, -29)
		game._bot_has_goal = true
		_check(game._map.bot_paths().find(home, Vector2(-27, -29))[-1].distance_to(Vector2(-27, -29)) > 0.5, "Ecke ist gar nicht abgeschlossen")
		for i in 60 * 6:
			await get_tree().physics_frame
			avatar.camera_yaw = game._yaw
		_check(game._bot_goal != Vector3(-27, 0.05, -29), "Bot wartet ewig vor einer Ecke, in die er nicht kommt")
	game.free()
