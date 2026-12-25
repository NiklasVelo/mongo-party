extends RefCounted
## Besondere Lagen der Bodenlava für tools/modus_schau.tscn, z. B.:
##   … -- --modus bodenlava --spieler 6 --lagen alle --zeiten 5,30,60,95
##   alle      alle Figuren klettern als Bots (sonst stehen die Mitspieler still)
##   mitte     ebenso, das Feld startet schon in der Kristallgrotte
##   ausbruch  ebenso, kurz vor dem Ausbruch am begrünten Rand
##   geysir    neben der eigenen Figur ist ein Geysir angekündigt, auf sie fliegt ein Brocken
##   sieg      am Rand, nach 2 s verbrennen alle anderen: Schlussbild

const Plan := preload("res://minigames/bodenlava/krater_plan.gd")


static func lage(game: Minigame, name: String) -> void:
	for avatar: PlayerAvatar in game._avatars.avatars.values():
		if avatar.is_local and avatar.bot:
			continue
		avatar.is_local = true
		avatar.collision_layer = 2
		avatar.collision_mask = 1
		avatar.controls_enabled = true
		game.make_bot(avatar)
	if name == "mitte":
		_lift(game, 18, 32.0)
	elif name == "ausbruch":
		_lift(game, 46, 77.0)
	elif name == "sieg":
		_lift(game, 46, 77.0)
		await game.get_tree().create_timer(2.0).timeout
		for id: int in game.players.slice(1):
			game._avatars.get_avatar(id).global_position.y = game._flow.height - 1.0
	elif name == "geysir":
		_lift(game, 18, 32.0)
		var own: PlayerAvatar = game._avatars.get_avatar(game.players[0])
		own.bot_brain = func(_pos: Vector3) -> Vector2: return Vector2.ZERO
		var here: int = game._plan.under(own.global_position, 0.0)
		var ahead: int = game._plan.next[here][0]
		var way: Vector3 = game._plan.top(ahead, 0.0) - own.global_position
		game._camera.yaw = atan2(-way.x, -way.z)
		game._on_geyser(ahead, game._plan.levels[26][0])
		await game.get_tree().create_timer(1.4).timeout
		game._on_boulder(own.global_position + Vector3(3, 6, -4), own.global_position, 0)


## Setzt alle Figuren auf Blöcke um diese Ebene, die Lava knapp darunter
static func _lift(game: Minigame, level: int, time: float) -> void:
	var i := 0
	for id: int in game.players:
		var row: PackedInt32Array = game._plan.levels[level + i % 5]
		game._avatars.get_avatar(id).teleport(game._plan.top(row[i % row.size()], 0.0) + Vector3(0, 0.05, 0), 0.0)
		i += 1
	game._elapsed = time
	game._flow.height = level * Plan.LEVEL_HEIGHT - 4.0
	game._flow.rate = game.Lava.max_rate(time)
	game._build_tick(2000, false)
