extends Node
## Große Insel von Mongo Royale im Spiel: Der Testbot läuft von den entlegensten Stellen zu Fuß rechtzeitig in die Zone, und eine ganze
## Runde mit Bots geht vor dem Zeitlimit zu Ende. Ohne Netz und schneller als Echtzeit.
##   godot --headless --path . res://tools/royale_gross_runde_test.tscn
## Testlauf-Zeit: 900

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Partie := preload("res://tools/schau/royale_partie.gd")
const DT := 1.0 / 60.0
## Start: [Name, x, z, Ziel (Mitte des ersten Kreises)]
const WALKS: Array = [
	["Krater", Vector2(-310, -306), Vector2(-36, -36)], ["Burghof", Vector2(-306, 48), Vector2(-60, -200)], ["Kühlturm", Vector2(98, -227), Vector2(-200, -60)],
	["Südweststrand", Vector2(-352, 104), Vector2(-60, -190)], ["Hafen", Vector2(100, 84), Vector2(-200, -200)], ["Hochhaus", Vector2(-338, -152), Vector2(-40, -80)],
	["Tempel", Vector2(20, -294), Vector2(-180, -50)], ["Camping", Vector2(-206, 100), Vector2(-120, -230)],
]

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	for id in range(1, 7):
		NetworkManager.players[id] = { "name": "Bot%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await get_tree().process_frame
	CmdLine.get_args()["bot"] = ""
	await _test_walks()
	await _test_round()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start(count: int) -> Minigame:
	seed(5)
	var info := MinigameRegistry.get_info("battle_royale")
	var ids: Array[int] = []
	ids.assign(range(1, count + 1))
	GameManager.participants = ids
	GameManager.teams = []
	GameManager.minigame_id = info.id
	GameManager.round_seed = 5
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	game.players = ids.duplicate()
	for id in ids:
		game.player_names[id] = NetworkManager.get_player_name(id)
	GameManager.minigame = game
	add_child(game)
	game.setup(game.players, [])
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	game.set_process(false)
	game.set_physics_process(false)
	return game


func _stop(game: Minigame) -> void:
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame


func _test_walks() -> void:
	var game := _start(5)
	_check(game._map.is_big(), "5 Spieler ohne große Insel")
	for id: int in game._avatars.avatars:
		game._avatars.get_avatar(id).set_physics_process(false)
	var own: PlayerAvatar = game._avatars.local_avatar
	game._phase[1] = game.Phase.GROUND
	game._own_air = false
	own.controls_enabled = true
	var land: float = game._flight_time + 22.0 # als Letzter gesprungen
	for walk: Array in WALKS:
		var at: Vector2 = walk[1]
		own.teleport(Vector3(at.x, game._map.ground_y(at.x, at.y) + 0.1, at.y), 0.0)
		own.velocity = Vector3.ZERO
		game._metro.ride = -1
		game._zone.centers.assign([game._map.center, walk[2]])
		game._clock = land
		var radius: float = game._zone.stages[0][2]
		var way: float = at.distance_to(walk[2]) - radius
		while game._clock < game._zone.stages[0][1]:
			await get_tree().physics_frame
			for i in 30:
				game._clock += DT
				game._metro.step(DT, game._clock, own, null, -1)
				own._physics_process(DT)
			if Vector2(own.global_position.x, own.global_position.z).distance_to(walk[2]) < radius - 1.0:
				break
		var far := Vector2(own.global_position.x, own.global_position.z).distance_to(walk[2])
		print("Lauf %s: %.0f m bis zum Kreis in %.0f s (%.1f m/s Luftlinie), fertig bei %.0f s" % [walk[0], way, game._clock - land, way / (game._clock - land), game._clock])
		_check(far < radius, "%s: Bot kommt nicht in die Zone, steht %.0f m davor bei %.1v" % [walk[0], far - radius, own.global_position])
	await _stop(game)


func _test_round() -> void:
	var game := _start(6)
	var done: Array = []
	game.finished.connect(func(ranking: Array) -> void: done.append(ranking))
	var partie := Partie.new()
	game.add_child(partie)
	partie.setup(game, 5)
	partie.running = false # nur vorspulen
	var inside := {}
	while game._state == game.State.RUNNING and game._clock < 430.0:
		partie.skip(0.5)
		for stage: Array in game._zone.stages:
			if absf(game._clock - float(stage[1])) < 0.3:
				for id: int in game._alive:
					inside[stage[1]] = int(inside.get(stage[1], 0)) + int(not game._zone.is_outside(game._avatars.position_of(id), game._clock))
		if fmod(game._clock, 10.0) < 0.5:
			await get_tree().process_frame
	var end: float = game._clock
	game.set_process(true)
	for i in 1500:
		if not done.is_empty():
			break
		await get_tree().process_frame
	_check(done.size() == 1 and end < game._time_limit, "Runde endet nicht vor dem Zeitlimit: %.0f s, %s" % [end, done])
	_check(int(inside.get(game._zone.stages[0][1], 2)) >= 2, "Kaum ein Bot in der Zone: %s" % inside)
	print("Runde mit 6 Bots: %.0f s, in der Zone am Ende der Stufen %s, %s" % [end, inside, game._combat.summary()])
	await _stop(game)
