extends RefCounted
## Besondere Lagen der Mongo-Mechs für tools/modus_schau.tscn. Führung für Neulinge:
##   … -- --modus mongo_mechs --spieler 4 --probe --ohne-bot --lagen bauen,vor_waffe,vor_modul,vor_arm,kampf --zeiten 0.2
##   bauen        am Anfang der Bauzeit                 vor_waffe, vor_modul, vor_arm   das angeklickte Teil wird vorgeführt
##   kampf        die eigenen Tasten stehen da, bis jede benutzt ist
## Arena und Anzeigen (mit --ohne-bot, --zeiten 0.4):
##   oben, rand   ganze Arena von schräg oben bzw. Blick über die Mauer auf den Titanen
##   start        Sicht vom eigenen Startplatz          gefecht      mitten im Kampf, mit Treffer und Schadensrichtung
##   abschuss     kurz nach einem Abschuss              raus         man selbst ist Schrott und schaut zu
##   schluss      Schlussbild
## Bilder für das Menü (menue: Mech vor dem Titanen) und den Lade-Clip (clip: Bot im Gefecht, Abschuss nach gut 2 s), beide mit
## --ohne-text, clip ohne --ohne-bot und mit --zeiten 0.08,0.16,…

const LEGS := ["laeufer", "stampfer", "spinne", "ketten", "raeder"]
const ARMS := ["faust", "schild", "duese", "reparatur", "lader"]
const WEAPONS := ["rakete", "mg", "plasma", "schrot", "hammer"]
const MODULES := ["kuppel", "drohne", "minen", "schock", "turbo"]


static func lage(game: Minigame, name: String) -> void:
	if name in ["oben", "rand", "start", "gefecht", "abschuss", "raus", "schluss", "menue", "clip"]:
		await _fight(game, name)
		return
	game._options["weapon"] = ["mg", "rakete", "hammer"]
	game._options["arm"] = ["faust", "schild", "duese"]
	game._options["module"] = ["kuppel", "drohne", "minen"]
	game._fill_build_panel()
	for i in 10:
		await game.get_tree().process_frame
	if name == "bauen":
		return
	for part: Array in { "vor_waffe": [["weapon", "rakete"]], "vor_modul": [["module", "kuppel"]], "vor_arm": [["arm", "faust"]],
			"kampf": [["weapon", "rakete"], ["arm", "faust"], ["module", "kuppel"]] }[name]:
		game._choose(part[0], part[1])
	if name == "kampf":
		game._timer = 0.0
		for i in 45:
			await game.get_tree().process_frame


static func _fight(game: Minigame, name: String) -> void:
	var tree := game.get_tree()
	for i in game.players.size():
		game._on_loadout(game.players[i], { "legs": LEGS[i % 5], "arm": ARMS[i % 5], "weapon": WEAPONS[i % 5], "module": MODULES[i % 5] })
	game._begin_fight()
	game._timer = 10000.0
	var k: float = game._half / 35.0
	var spots := [Vector3(15, 0.05, 15), Vector3(5.5, 0.05, 7), Vector3(9.5, 0.05, 4.5), Vector3(2.5, 0.05, 12), Vector3(-6, 0.05, 1), Vector3(12, 0.05, -4),
			Vector3(-3, 0.05, -10), Vector3(-14, 0.05, 8), Vector3(20, 0.05, 6), Vector3(5, 0.05, 23), Vector3(-20, 0.05, -14), Vector3(8, 0.05, -20)]
	if name != "start":
		for i in game.players.size():
			var pos: Vector3 = spots[i] * Vector3(k, 1, k)
			var yaw := PI / 4.0 if i == 0 else atan2(-(spots[0].x * k - pos.x), -(spots[0].z * k - pos.z))
			if name in ["oben", "rand"] and i > 0:
				yaw = i * 1.9
			_put(game, game.players[i], pos, yaw, i % 3 == 1)
	for i in game.players.size():
		game._score[game.players[i]] = float([143, 188, 96, 75, 210, 34, 121, 58, 12, 90, 66, 27][i])
		game._hp[game.players[i]] *= [0.62, 0.45, 0.9, 0.2, 1.0, 0.7, 0.33, 0.8, 0.55, 1.0, 0.15, 0.6][i]
	game._time_left = 52.0
	game._center_label.text = ""
	game._new_here = false
	for i in 50:
		await tree.process_frame
	var enemy: PlayerAvatar = game._avatars.get_avatar(game.players[1])
	match name:
		"oben", "rand":
			var eye := Camera3D.new()
			eye.fov = 58.0
			game.add_child(eye)
			if name == "oben":
				eye.look_at_from_position(Vector3(0.35, 1.05, 1.5) * game._half, Vector3(0, 0, -0.15) * game._half)
			else:
				eye.look_at_from_position(Vector3(4.0 * k, 5.5, game._half * 0.75), Vector3(0, 6.5, -game._half))
			eye.make_current()
		"menue":
			_pose_menu(game)
		"clip":
			_play_clip(game)
		"gefecht":
			game._try_fire(PI / 4.0)
			game._arm_cooldown = 0.9
			game._on_shots(900, game.players[2], 3, "plasma", enemy.global_position + Vector3(5, 2.4, -1), 0.9)
			game._on_shots(910, game.players[1], 4, "mg", enemy.global_position + Vector3(1, 2.4, 1), -2.2)
			for i in 6:
				await tree.process_frame
			game._on_damage(game.players[1], 1, 26.0, 40.0, Vector3.ZERO)
			game._on_damage(1, game.players[2], 17.0, 58.0, Vector3.ZERO)
			game._on_shot_hit(900, enemy.global_position + Vector3(0.5, 2.6, 1.2))
		"abschuss":
			game._damage(game.players[2], 1, 1000.0, Vector3.ZERO)
			for i in 9:
				await tree.process_frame
			game._damage(game.players[1], 1, 1000.0, Vector3.ZERO)
		"raus":
			game._damage(1, game.players[2], 1000.0, Vector3.ZERO)
			for i in 80:
				await tree.process_frame
		"schluss":
			for i in range(3, game.players.size()):
				game._damage(game.players[i], 1, 1000.0, Vector3.ZERO)
			for i in 60:
				await tree.process_frame
			game._end_fight()
			game._timer = 0.0
			for i in 50:
				await tree.process_frame


## Mech an eine Stelle setzen; fremde ohne Netz-Sync, sonst rutschen sie zurück.
static func _put(game: Minigame, id: int, pos: Vector3, yaw: float, running: bool) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	if avatar.is_local:
		avatar.teleport(pos, yaw)
		avatar.camera_yaw = yaw
		game._camera.yaw = yaw
		game._camera.snap_to_target()
		return
	avatar.global_position = pos
	avatar.remote_motion = null
	avatar._snapshots.clear()
	avatar.apply_remote(pos, yaw, "run" if running else "idle")
	game._avatars._latest[id] = [pos, yaw, "idle", 0.0]


## Drei Mechs vor dem Titanen, der eigene vorn.
static func _pose_menu(game: Minigame) -> void:
	var h: float = game._half
	var spots := [[Vector3(-1.6, 0.05, h * 0.1), PI + 0.35], [Vector3(-6.4, 0.05, -h * 0.12), PI + 0.2], [Vector3(4.2, 0.05, -h * 0.16), PI - 0.45], [Vector3(9.0, 0.05, -h * 0.42), PI]]
	for i in mini(4, game.players.size()):
		_put(game, game.players[i], spots[i][0], spots[i][1], false)
		game._avatars.get_avatar(game.players[i]).camera_yaw = spots[i][1]
	var eye := Camera3D.new()
	eye.fov = 50.0
	game.add_child(eye)
	eye.look_at_from_position(Vector3(1.0, 1.5, h * 0.1 + 9.5), Vector3(0.6, 5.0, -h * 0.4))
	eye.make_current()
	game._scenery.cheer(Vector3(0, 0, h * 0.3))


## Kurzes Gefecht: Der eigene Mech spielt als Bot, die anderen fahren Kreise und schießen auf ihn.
static func _play_clip(game: Minigame) -> void:
	game._on_loadout(1, { "legs": "laeufer", "arm": "faust", "weapon": "mg", "module": "kuppel" })
	_put(game, 1, Vector3(0.34, 0, 0.34) * game._half + Vector3(0, 0.05, 0), PI / 4.0, false)
	game._hp[1] = 900.0
	game._max_hp[1] = 900.0
	game._hp[game.players[1]] = 60.0
	game._after(2.3, func() -> void: game._damage(game.players[1], 1, 1000.0, Vector3.ZERO))
	var starts := {}
	for id: int in game.players.slice(1):
		starts[id] = game._avatars.get_avatar(id).global_position - Vector3(0.18, 0, 0.18) * game._half
	var ticks := [0]
	var drive := func() -> void:
		if not is_instance_valid(game):
			return
		ticks[0] += 1
		var time: float = ticks[0] / 60.0
		var own: Vector3 = game._avatars.local_avatar.global_position
		for id: int in starts:
			if not game._alive.has(id):
				continue
			var turn := time * (0.8 if id % 2 == 0 else -0.8) + id
			var pos: Vector3 = starts[id] + Vector3(cos(turn) - cos(float(id)), 0, sin(turn) - sin(float(id))) * 2.2
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar._snapshots.clear()
			avatar.apply_remote(pos, atan2(-(own.x - pos.x), -(own.z - pos.z)), "run")
			game._avatars._latest[id] = [pos, avatar.facing, "run", 0.0]
			if ticks[0] % 40 == id * 7 % 40:
				var stats: Dictionary = game.Parts.stats(game._loadouts[id])
				if not stats["weapon"]["melee"]:
					game._server_fire(id, ticks[0], game.muzzle(pos, game.aim_yaw(pos, own, stats), stats), game.aim_yaw(pos, own, stats))
	game.get_tree().physics_frame.connect(drive)
