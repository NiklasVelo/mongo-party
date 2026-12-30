extends Node
## Messreihe für „Sniper vs Runner“: ganze Partien nur mit den Testbots des Spiels, alle Figuren in einem Prozess, ohne Netz und
## ohne Fenster (kein Test). Je Durchgang eine Zeile: wie viele Runner erwischt wurden, wie viele ankamen, ob die Sniper fielen.
##   godot --headless --fixed-fps 60 --path . res://tools/runner_sniper_messreihe.tscn -- --spieler 4 --partien 5 --saat 1 --mode team
##   --mode team   zwei gleich große Teams, sonst jeder für sich
##   --variante alt   zwei gegen zwei wie früher: beide zugleich Sniper, zwei Durchgänge
## Die Bots zielen perfekt und weichen Lasern nicht aus. Zahlen von hier vergleichen also nur zwei Stände der Regeln miteinander,
## über echte Spieler sagen sie nichts.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Course := preload("res://minigames/runner_sniper/course.gd")
const GameScene := preload("res://minigames/runner_sniper/runner_sniper.tscn")


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER
	GameManager.set_process(false)
	var count := CmdLine.get_value("spieler", "4").to_int()
	var first := CmdLine.get_value("saat", "1").to_int()
	var sum := { "runner": 0, "erwischt": 0, "ziel": 0, "durchgaenge": 0, "alle": 0, "sniper_raus": 0 }
	for run in range(first, first + CmdLine.get_value("partien", "3").to_int()):
		for line: Dictionary in await _play(count, run, CmdLine.get_value("mode") == "team"):
			print("DURCHGANG n=%d saat=%d sniper=%d runner=%d erwischt=%d ziel=%d sniper_raus=%d dauer=%.0f punkte=%s" % [count, run, line["sniper"],
					line["runner"], line["hits"], line["goal"], line["shot"], line["time"], line["points"]])
			sum["runner"] += line["runner"]
			sum["erwischt"] += line["hits"]
			sum["ziel"] += line["goal"]
			sum["sniper_raus"] += line["shot"]
			sum["durchgaenge"] += 1
			sum["alle"] += int(line["hits"] == line["runner"])
	print("SNIPER-REIHE n=%d %s" % [count, sum])
	get_tree().quit()


func _play(count: int, run: int, team_mode: bool) -> Array:
	seed(run * 7919)
	NetworkManager.players.clear()
	var ids: Array[int] = []
	var teams: Array = [[], []] if team_mode else []
	for id in range(1, count + 1):
		ids.append(id)
		NetworkManager.players[id] = { "name": "Bot %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
		if team_mode:
			teams[int(id > count / 2)].append(id)
	var game: Minigame = GameScene.instantiate()
	game.set_script(BotGame)
	game.info = MinigameRegistry.get_info("runner_sniper")
	game.players = ids
	game.teams = teams
	GameManager.participants = ids
	GameManager.minigame = game
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	add_child(game)
	game.variant = CmdLine.get_value("variante")
	game.setup(ids, teams)
	game.prepare_bots()
	game.start()
	while game._state != game.State.DONE:
		await get_tree().physics_frame
	var lines: Array = game.lines
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.free()
	await get_tree().physics_frame
	return lines


## Das Spiel mit allen Figuren als Bots auf diesem Rechner: Vor jedem Zug eines Bots kommen seine Werte an die Stelle der eigenen.
class BotGame extends "res://minigames/runner_sniper/runner_sniper.gd":
	const MIND: Array[StringName] = [&"_yaw", &"_pitch", &"_scoped", &"_aim_retry", &"_dash_wait", &"_dash_left", &"_dash_dir", &"_bot_route",
			&"_bot_step", &"_bot_wait", &"_bot_aim", &"_bot_delay"]
	var lines: Array = []
	var variant := ""
	var _me := 0
	var _minds: Dictionary = {}
	var _snipers_shot := 0

	func _team_snipers() -> int:
		return Rules.TEAM_SNIPERS if variant == "alt" else super()

	func _round_count() -> int:
		return 2 if variant == "alt" else super()

	func local_id() -> int:
		return _me

	func prepare_bots() -> void:
		_avatars.lag_fair = null # geschossen wird auf die Figuren, wie sie hier stehen
		for id in players:
			var avatar := _avatars.get_avatar(id)
			avatar.is_local = true
			avatar.bot = true
			avatar.collision_layer = 2
			avatar.collision_mask = 1 | Course.FENCE_LAYER
			avatar.bot_brain = func(pos: Vector3) -> Vector2: return _as(id, _bot_brain.bind(pos))

	func _as(id: int, action: Callable) -> Variant:
		_me = id
		_avatars.local_avatar = _avatars.get_avatar(id)
		var mind: Dictionary = _minds[id]
		for key in MIND:
			set(key, mind[key])
		var result: Variant = action.call()
		for key in MIND:
			mind[key] = get(key)
		_avatars.local_avatar = null
		_me = 0
		return result

	func _reported(id: int) -> Array:
		var avatar := _avatars.get_avatar(id)
		return [avatar.global_position, avatar.facing, avatar.character.anim]

	func _on_prepare(data: Dictionary) -> void:
		for id in players:
			_avatars.get_avatar(id).is_local = false
		super(data)
		_snipers_shot = 0
		for id in players:
			var avatar := _avatars.get_avatar(id)
			avatar.is_local = true
			if not data["spawn"].has(id):
				continue
			avatar.teleport(data["spawn"][id][0], data["spawn"][id][1])
			_minds[id] = { &"_yaw": data["spawn"][id][1], &"_pitch": -0.1, &"_scoped": false, &"_aim_retry": 0.0, &"_dash_wait": 0.0,
					&"_dash_left": 0.0, &"_dash_dir": Vector3.ZERO, &"_bot_route": Course.route(randi() % 3), &"_bot_step": 0,
					&"_bot_wait": randf_range(0.0, 2.0), &"_bot_aim": false, &"_bot_delay": 0.0 }

	func _on_fight() -> void:
		super()
		for id in _alive:
			_avatars.get_avatar(id).controls_enabled = true

	func _on_killed(victim: int, killer: int, points: Dictionary) -> void:
		_snipers_shot += int(_snipers.has(victim))
		super(victim, killer, points)

	func _on_progress(id: int, section: int, points: Dictionary) -> void:
		super(id, section, points)
		if section == Section.GOAL:
			_minds[id][&"_yaw"] = atan2(Course.GOAL.x - Course.TOWER.x, Course.GOAL.z - Course.TOWER.z)
			_minds[id][&"_pitch"] = 0.05

	func _on_dash(id: int) -> void: # läuft immer im Zug dieses Bots
		var avatar := _avatars.get_avatar(id)
		var dir := Vector3(avatar.velocity.x, 0, avatar.velocity.z)
		_dash_wait = Rules.DASH_COOLDOWN
		_dash_left = Rules.DASH_TIME
		_dash_dir = dir.normalized() if dir.length() > 0.5 else Vector3(-sin(avatar.facing), 0, -cos(avatar.facing))

	func _end_round() -> void:
		lines.append({ "sniper": _snipers.size(), "runner": _runners.size(), "hits": _hits.size(), "shot": _snipers_shot, "time": _elapsed,
				"goal": _runners.filter(func(id: int) -> bool: return _progress.get(id, 0) == Section.GOAL).size() })
		super()
		lines[-1]["points"] = _team_scores if is_team_mode() else _points.values()
		_timer = 0.1

	func _process(delta: float) -> void:
		if _state == State.FIGHT:
			_time_left = maxf(0.0, _time_left - delta)
		for id: int in _guns:
			_tick_gun(id, _guns[id], delta)
		if _state not in [State.WAITING, State.DONE]:
			_server_tick(delta)

	func _physics_process(delta: float) -> void:
		super(delta) # Uhr, Strecke, Prüfungen, Schüsse
		if _state != State.FIGHT:
			return
		for id: int in _alive.duplicate():
			_as(id, _turn.bind(delta))

	func _turn(delta: float) -> void:
		var own := _avatars.local_avatar
		_apply_dash(delta)
		_bot_sniper(delta)
		_update_aim(_own_gun(), delta)
		own.speed_factor = SCOPED_SPEED if _scoped else (Course.MUD_SPEED if Course.in_mud(own.global_position) else 1.0)

	func _try_shoot() -> void:
		var gun := _own_gun()
		if gun.is_empty() or _state != State.FIGHT or not gun["aiming"] or not (gun["bolt"] as BoltAction).can_fire():
			return
		_rpc_shoot(_avatars.local_avatar.global_position + Vector3.UP * EYE_HEIGHT, _aim_dir(_yaw, _pitch), [])
		_pitch = clampf(_pitch + 0.03, -1.45, 1.45)
