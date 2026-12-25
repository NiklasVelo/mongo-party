extends RefCounted
## Besondere Lagen von „Tung Tung Tung Sahur“ für tools/modus_schau.tscn, am besten mit --ohne-bot, z. B.:
##   … -- --modus tung_sahur --spieler 12 --ohne-bot --lagen fern,nah,jaeger,finale_jaeger --zeiten 0.6
## fern, mittel, nah: gejagt, der Jäger 12, 8 bzw. 4 m entfernt · trommel: verlangsamt, Boost verbraucht
## jaeger, jaeger_wurf, jaeger_fest: selbst Jäger, mit laufenden Abklingzeiten, ohne Schläger, festgesetzt
## clip: gestellte Jagd für den Lade-Clip (Zeiten 0.1, 0.2 … 4.9 bei --fixed-fps 60 gibt 12 Bilder/s) · start: so, wie die Runde beginnt · finale_jaeger, finale_gejagte: Schlussbild
## fuehrung_kiste, fuehrung_netz, fuehrung_falle: was ein Neuling sieht (mit --probe --ohne-bot)
## zug_warnung, zug_durch: der Zug ist angekündigt bzw. fährt gerade ein
## zug_clip: gestellte Szene mit eigener Kamera für Lade-Clip, Menübild und Vorschauvideo (6 s): Verfolgung ins Gleisbett,
## der Gejagte springt rechtzeitig hoch, der Zug schleudert den Jäger auf den Bahnsteig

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
		"fuehrung_kiste":
			var at: Vector3 = game._crate_nodes[0].global_position
			_put(game, 1, Vector3(at.x * 0.6, 0.05, at.z * 0.5), 0.0)
			await game.get_tree().process_frame
			var to: Vector3 = game._crate_nodes[maxi(0, game._guide_crate)].global_position - game._avatars.local_avatar.global_position
			game._camera.yaw = atan2(-to.x, -to.z) + 0.35
		"fuehrung_netz", "fuehrung_falle":
			game._carry[1] = Tung.Trap.NET if name == "fuehrung_netz" else Tung.Trap.MINE
		"clip":
			_chase(game)
		"zug_clip":
			_train_scene(game)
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


## Weg je Figur: [Sekunde, x, y, z, Haltung], dazwischen gleichmäßig. Trifft der Zug den Jäger, fliegt er im Bogen.
static func _train_scene(game: Minigame) -> void:
	const BED := -0.72 # Füße auf den Schwellen
	const HOP := 2.75 # der Gejagte springt aus dem Gleisbett
	var ways := {
		2: [[0.0, -14.0, BED, 8.7, "run"], [3.3, -1.2, BED, 8.7, "run"], [3.6, -0.4, BED, 8.5, "idle"]],
		3: [[0.0, -9.5, BED, 8.5, "run"], [HOP, 1.6, BED, 7.6, "jump"], [HOP + 0.25, 2.4, 0.9, 6.4, "fall"],
				[HOP + 0.5, 3.1, 0.05, 5.0, "run"], [HOP + 1.1, 3.4, 0.05, 2.5, "cheer"]],
		4: [[0.0, -6.0, 0.05, 4.9, "run"], [1.9, 0.9, 0.05, 4.4, "run"], [2.6, 1.7, 0.05, 1.9, "cheer"]],
		5: [[0.0, 0.5, 0.05, 3.6, "run"], [1.7, 10.0, 0.05, 0.3, "idle"]],
		6: [[0.0, -13.0, 0.05, 4.6, "run"], [4.2, -4.6, 0.05, 4.4, "idle"]],
		1: [[0.0, 24.0, 0.05, -2.0, "idle"]], # hinter der Kamera, sonst färbt die Nähe zum Jäger das Bild rot
	}
	game._next_train = INF # nur der Zug aus dem Drehbuch
	game._avatars.local_avatar.set_physics_process(false) # auch die eigene Figur folgt dem Drehbuch
	var camera := Camera3D.new()
	camera.fov = 62.0
	game.add_child(camera)
	camera.look_at_from_position(Vector3(7.6, 2.9, 3.5), Vector3(-3.0, 0.1, 7.4))
	camera.make_current()
	var flight := { "since": -1.0, "came": false }
	var step := func(t: float) -> void:
		if t > 0.25 and not flight["came"]:
			flight["came"] = true
			game._train_comes(1.0)
		for id: int in ways:
			if not game.players.has(id):
				continue
			var way: Array = ways[id]
			var now: Array = way[-1]
			var at := Vector3(now[1], now[2], now[3])
			var ahead := Vector3.RIGHT
			for i in way.size() - 1:
				if t >= way[i][0] and t < way[i + 1][0]:
					now = way[i]
					var to := Vector3(way[i + 1][1], way[i + 1][2], way[i + 1][3])
					at = Vector3(now[1], now[2], now[3])
					ahead = to - at
					at = at.lerp(to, (t - now[0]) / (way[i + 1][0] - now[0]))
			var anim: String = now[4]
			var facing := atan2(-ahead.x, -ahead.z)
			if anim in ["idle", "cheer"]:
				facing = -0.75 * PI if id != 2 else -PI / 2.0 # zum Gleis und halb zur Kamera
			if id == 2:
				if flight["since"] < 0.0 and game.event_counts["geschleudert"] > 0:
					flight["since"] = t
				if flight["since"] >= 0.0:
					var f := minf(t - flight["since"], 0.88)
					at = Vector3(-0.4 + 1.4 * f, BED + 11.0 * f - 11.5 * f * f, lerpf(8.5, 4.6, f / 0.88))
					anim = "fall" if f < 0.88 else "idle"
					facing = -PI / 2.0 + (f / 0.88) * TAU
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar.global_position = at
			avatar.facing = facing
			avatar.apply_remote(at, facing, anim)
			if avatar.is_local:
				avatar.character.rotation.y = facing
				avatar.character.anim = anim
	step.call(0.0)
	game.create_tween().tween_method(step, 0.0, 12.0, 12.0)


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
