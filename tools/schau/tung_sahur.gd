extends RefCounted
## Besondere Lagen von „Tung Tung Tung Sahur“ für tools/modus_schau.tscn, am besten mit --ohne-bot, z. B.:
##   … -- --modus tung_sahur --spieler 12 --ohne-bot --lagen fern,nah,jaeger,finale_jaeger --zeiten 0.6
## fern, mittel, nah: gejagt, der Jäger 12, 8 bzw. 4 m entfernt · trommel: verlangsamt, Boost verbraucht
## jaeger, jaeger_wurf, jaeger_fest: selbst Jäger, mit laufenden Abklingzeiten, ohne Schläger, festgesetzt
## clip: gestellte Jagd für den Lade-Clip (Zeiten 0.1, 0.2 … 4.9 bei --fixed-fps 60 gibt 12 Bilder/s) · start: so, wie die Runde beginnt · finale_jaeger, finale_gejagte: Schlussbild
## zug_warnung, zug_durch: der Zug ist angekündigt bzw. fährt gerade ein

const TungLook := preload("res://minigames/tung_sahur/tung_look.gd")
const Tung := preload("res://minigames/tung_sahur/tung_sahur.gd")


static func lage(game: Minigame, name: String) -> void:
	if name == "start":
		return
	var hunting := name.begins_with("jaeger")
	_make_hunter(game, 1 if hunting else 2)
	game._grace_left = 0.0
	game._elapsed = 15.0
	game._message_time = 0.0
	var me := Vector3(-4.5, 0.05, 0.6)
	var other := 0
	for id in game.players:
		if id != 1 and id != game._hunter:
			_put(game, id, Vector3(4.0 + other * 2.6, 0.05, -1.4 if other % 2 == 0 else 1.0), PI / 2.0)
			other += 1
	_put(game, 1, me, 0.0)
	if not hunting:
		var far: float = { "fern": 12.0, "mittel": 8.0, "trommel": 8.0 }.get(name, 4.0)
		_put(game, 2, me + Vector3(0.7, 0.0, 0.0) + Vector3(0.35, 0.0, -1.0).normalized() * minf(far, 5.0) \
				+ Vector3(maxf(0.0, far - 5.0), 0.0, 0.0), PI)
	game._camera.yaw = -0.3
	if name.begins_with("finale"): # erst drehen lassen, das Schlussbild sucht sich den Platz vor dem Gesicht
		for i in 6:
			await game.get_tree().physics_frame
	match name:
		"clip":
			_chase(game)
		"nah":
			game._carry[1] = Tung.Trap.MINE
			game._cd_boost = 3.4
		"mittel":
			game._carry[1] = Tung.Trap.NET
		"trommel":
			game._drum_fx()
			game._cd_boost = 3.4
		"jaeger":
			_put(game, 3, me + Vector3(0.4, 0.0, -2.3), 0.0)
			game._cd_drum = 13.0
			game._cd_throw = 4.2
		"jaeger_wurf":
			game._server_throw(1, -0.3)
		"jaeger_fest":
			game._server_stun("Prüfbild")
		"zug_warnung", "zug_durch":
			_put(game, 1, Vector3(-4.5, 0.05, 3.4), PI)
			game._camera.yaw = PI + 0.5
			game._camera.snap_to_target()
			game._train_comes(1.0)
			if name == "zug_durch":
				game._zug._time = game._zug.WARN + 0.35
				game._message_time = 0.0
		"finale_jaeger":
			for id: int in game._alive.duplicate():
				game._eliminate(id, Vector3(0.3, 0.0, 1.0))
			game._check_end()
		"finale_gejagte":
			game._eliminate(3, Vector3(0.3, 0.0, 1.0))
			game._end(false)


## Man läuft auf die Kamera zu, der Jäger holt auf und schlägt unterwegs Spieler 3 weg.
static func _chase(game: Minigame) -> void:
	const LANE := 1.72 # zwischen Bänken und Säulen
	var own: PlayerAvatar = game._avatars.local_avatar
	_put(game, 1, Vector3(-12.5, 0.05, LANE), -PI / 2.0)
	for i in range(4, game.players.size() + 1): # die Übrigen stehen auf der anderen Seite
		_put(game, i, Vector3(-9.0 + i * 3.0, 0.05, -3.6), PI)
	own.bot = true
	own.bot_brain = func(pos: Vector3) -> Vector2: return Vector2(1.0, clampf(LANE - pos.z, -0.5, 0.5)).normalized()
	game._cd_boost = 1.2
	game._elapsed = 15.0
	game._camera.yaw = PI / 2.0 + 0.3
	game._camera.snap_to_target()
	game.create_tween().tween_method(func(t: float) -> void:
		var gap := lerpf(9.0, 3.6, minf(t / 3.2, 1.0))
		var hunter: PlayerAvatar = game._avatars.get_avatar(2)
		var at := Vector3(own.global_position.x - gap, 0.05, LANE - 0.3)
		hunter.global_position = at
		hunter.apply_remote(at, -PI / 2.0, "run")
		if game._alive.has(3):
			at = Vector3(own.global_position.x - lerpf(2.2, 4.4, minf(t / 2.3, 1.0)), 0.05, LANE)
			var victim: PlayerAvatar = game._avatars.get_avatar(3)
			victim.global_position = at
			victim.apply_remote(at, -PI / 2.0, "run")
			if t > 2.3:
				game._swing_fx(2, 0.0)
				game._eliminate(3, Vector3(0.6, 0.0, 0.5)), 0.0, 8.0, 8.0)


static func _make_hunter(game: Minigame, id: int) -> void:
	var old: PlayerAvatar = game._avatars.get_avatar(game._hunter)
	if game._hunter == id:
		return
	TungLook.revert(old.character, NetworkManager.get_player_color(game._hunter))
	old.face_camera = false
	old.speed_factor = 1.0
	old.character.holds_item = false
	game._bat_held.get_parent().remove_child(game._bat_held)
	game._bat_pivot.queue_free()
	game._alive.append(game._hunter)
	for line: Node in game._feed.get_children():
		line.queue_free()
	game._begin(id, game._time_total)


static func _put(game: Minigame, id: int, pos: Vector3, facing: float) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.velocity = Vector3.ZERO
	avatar.facing = facing
	if not avatar.is_local:
		avatar.apply_remote(pos, facing, "idle")
