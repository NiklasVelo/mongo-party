extends RefCounted
## Prüfbilder der Scharfschützen in festen Lagen (tools/modus_schau.gd, --lagen):
##   oben, panorama, hoch1, hoch2, gasse   die Karte ohne Spielerblick
##   ducken, mais                          eigener Blick vom Boden
##   clip                                  kurze Szene für den Lade-Clip (Bergdorf): laufen, zielen, Kugelkamera
##   kugel_lauf, kugel_sprung, kugel_ducken   Kugelkamera auf ein Ziel, das dieser Rechner 1,5 m daneben zeigte (Randtreffer)
##   zone, treffer, erwischt, kugel, pause, finale, zuschauen, nachladen, fernrohr   Anzeigen

const VIEWS := {
	"bauernhof": { "panorama": [Vector3(44, 20, 44), Vector3(0, 0, 0)], "hoch1": [Vector3(16, 6, -8), Vector3(29.9, 5, 8)], "hoch2": [Vector3(-13, 5, 7), Vector3(-29, 3.5, -8)],
		"gasse": [Vector3(1, 1.7, 21), Vector3(-1, 1.6, 0)], "innen": [Vector3(-24.6, 1.7, -2.4), Vector3(-32, 2.4, -14)] },
	"bergdorf": { "panorama": [Vector3(38, 19, 40), Vector3(0, 1, -2)], "hoch1": [Vector3(-20, 9, -30), Vector3(-5, 5, -16)], "hoch2": [Vector3(10, 4.2, 3), Vector3(22, 3.0, -14)],
		"gasse": [Vector3(1, 1.7, 12), Vector3(-6, 4.0, -12)], "innen": [Vector3(-3.7, 6.7, -14), Vector3(14, 2, 6)], "kai": [Vector3(5, 2.5, -12), Vector3(-5, 7, -14)] },
	"hafen": { "panorama": [Vector3(-40, 21, 36), Vector3(2, 0, -12)], "hoch1": [Vector3(-17, 6, -14), Vector3(-3, 5, -29)], "hoch2": [Vector3(2, 4.5, 6), Vector3(20, 3.5, 20)],
		"gasse": [Vector3(-30.5, 1.7, 18), Vector3(-29, 2.4, -6)], "innen": [Vector3(27.5, 5.1, 18), Vector3(16, 1.0, 26)], "kai": [Vector3(-14, 2.4, -34), Vector3(14, 4, -60)] },
}


static func lage(game: Minigame, name: String) -> void:
	var map: String = game._map.id
	var camera: Camera3D = game._camera
	game._help.clear()
	if name == "oben":
		game.set_process(false)
		game._hud_root.hide()
		game.get_node("HudKit").hide()
		game._viewmodel.hide()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 88.0
		camera.position = Vector3(0, 60, 0)
		camera.rotation = Vector3(-PI / 2.0, 0, 0)
		return
	if VIEWS[map].has(name):
		game.set_process(false)
		game._hud_root.hide()
		game.get_node("HudKit").hide()
		game._viewmodel.hide()
		var view: Array = VIEWS[map][name]
		camera.fov = 62.0
		camera.look_at_from_position(view[0], view[1])
		return
	if game._state == game.State.PREP:
		game._begin_fight()
	game._bots = null
	game._avatars.local_avatar.bot = false
	var others: Array = game.players.filter(func(id: int) -> bool: return id != game.local_id())
	var foe: PlayerAvatar = game._avatars.get_avatar(others[0])
	var own: PlayerAvatar = game._avatars.local_avatar
	var spot: Vector3 = { "bauernhof": Vector3(3, 0, -9), "bergdorf": Vector3(2, 0, 7), "hafen": Vector3(0.5, 0, 11) }[map]
	own.global_position = spot
	var ahead: Vector3 = { "bauernhof": Vector3(0.3, 0, -1), "bergdorf": Vector3(-0.75, 0, -1), "hafen": Vector3(0.1, 0, -1) }[map]
	game._yaw = atan2(-ahead.x, -ahead.z)
	_place(game, foe, spot + ahead.normalized() * 13.0)
	await game.get_tree().process_frame
	match name:
		"clip":
			await _clip(game, own, foe, others)
		"zone":
			game._time_left = game.ROUND_TIME - 66.0
			game._zone_center = Vector3(-14, 0, -14)
			game._health[game.local_id()] = 58.0
			own.global_position = Vector3(20, 0, 7.5)
			game._yaw = 0.9
		"treffer":
			_kill(game, others[0], game.local_id())
		"erwischt":
			_kill(game, game.local_id(), others[0])
		"kugel":
			for id: int in others.slice(1):
				_kill(game, id, others[0])
			_kill(game, others[0], game.local_id())
		"kugel_lauf", "kugel_sprung", "kugel_ducken":
			for id: int in others.slice(1):
				_kill(game, id, others[0])
			# Freie Bahn suchen: Durch Wände trifft im Spiel niemand
			var space := game.get_world_3d().direct_space_state
			var way := ahead.normalized()
			for i in 48:
				way = ahead.normalized().rotated(Vector3.UP, TAU * i / 48.0)
				if [-1.0, 0.0, 1.0].all(func(x: float) -> bool:
						var from := spot + way.cross(Vector3.UP) * x + Vector3.UP
						return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 15.0, 33)).is_empty()):
					break
			_place(game, foe, spot + way * 13.0)
			var side := way.cross(Vector3.UP)
			var pose: Array = { "kugel_lauf": [0.0, "run", 1.2], "kugel_sprung": [1.1, "jump", 1.0], "kugel_ducken": [0.0, "crouch", 0.9] }[name]
			var at: Vector3 = foe.global_position + Vector3.UP * pose[0]
			_place(game, foe, foe.global_position + side * 1.5)
			await game.get_tree().process_frame
			game._on_shot(game.local_id(), own.global_position + Vector3.UP * 1.5, at + side * 0.38 + Vector3.UP * pose[2], others[0], [at, atan2(-side.x, -side.z), pose[1]])
			game._eliminate(others[0], game.local_id())
			game._check_round_over()
		"pause":
			for id: int in others:
				_kill(game, id, game.local_id())
			game._effects_node.stop_following()
			game._timer = 0.0
		"finale":
			for id: int in others.slice(1):
				_kill(game, id, others[0])
			game._end_round()
			game._round = 3
			game._timer = 0.0
		"fernrohr":
			own.bot = true # sonst entscheidet die Maus
			game._scoped = true
			game._yaw += 0.02
		"nachladen":
			game._bolt.set_rounds(0)
			game._start_reload()


## Laufen, anlegen, schießen; das Ziel steht auf dem Podest des Kirchturms.
static func _clip(game: Minigame, own: PlayerAvatar, foe: PlayerAvatar, others: Array) -> void:
	for id: int in others.slice(1):
		_kill(game, id, others[0])
	game._hud.center.hush()
	var goal := Vector3(-3.0, 5.0, -18.6)
	_place(game, foe, goal)
	foe.apply_remote(goal, atan2(-19.0, 6.0), "idle")
	own.global_position = Vector3(21.5, 0, -24.6)
	own.bot = true
	var walk := [Vector2.LEFT]
	own.bot_brain = func(_pos: Vector3) -> Vector2: return walk[0]
	game._time_left = 71.0
	var aim := func(strength: float) -> void:
		var to: Vector3 = goal + Vector3.UP * 1.68 - game._camera.global_position
		game._yaw = lerp_angle(game._yaw, atan2(-to.x, -to.z), strength)
		game._pitch = lerpf(game._pitch, atan2(to.y, Vector2(to.x, to.z).length()), strength)
	await game.get_tree().process_frame
	await game.get_tree().process_frame
	aim.call(1.0)
	game._yaw += 0.3
	var tween := game.create_tween()
	tween.tween_method(aim, 0.0, 0.12, 0.6)
	tween.tween_callback(func() -> void:
		walk[0] = Vector2.ZERO
		game._scoped = true)
	tween.tween_method(aim, 0.12, 0.6, 0.65)
	tween.tween_callback(func() -> void:
		game._try_shoot()
		game._scoped = false
		if not game._effects_node.is_following(): # der Server prüft Schüsse nur im laufenden Spiel
			_kill(game, others[0], game.local_id(), 1.62))


static func _place(game: Minigame, avatar: PlayerAvatar, pos: Vector3) -> void:
	avatar.remote_motion = null
	avatar._snapshots.clear()
	avatar.global_position = pos
	avatar.apply_remote(pos, atan2(pos.x, pos.z), "idle")
	game._avatars._latest[avatar.player_id] = [pos, 0.0, "idle", 0.0]


static func _kill(game: Minigame, victim: int, killer: int, height := 1.2) -> void:
	var from: Vector3 = game._avatars.get_avatar(killer).global_position + Vector3.UP * 1.5
	var to: Vector3 = game._avatars.get_avatar(victim).global_position + Vector3.UP * height
	game._on_shot(killer, from, to, victim)
	game._eliminate(victim, killer)
	game._check_round_over()
