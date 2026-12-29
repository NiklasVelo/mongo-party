extends RefCounted
## Besondere Lagen der Liga der Mongos für tools/modus_schau.tscn, z. B.:
##   … -- --modus liga_der_mongos --spieler 12 --lagen wahl,karte,kampf,schluss --zeiten 0.1
## Man selbst ist Spieler 1 im Team Sonne (Zunder).
##   wahl       Champion-Wahl, drei Mitspieler haben schon gewählt
##   karte      die ganze Karte von oben            basis      der Anfang: die eigene Basis
##   kampf      Teamkampf in der Mitte, alle Zauber fliegen gleichzeitig
##   turm       Belagerung des gegnerischen Turms   zauber_ID  die vier Fähigkeiten eines Champions, z. B. zauber_brocken
##   menue      der Teamkampf aus einer tieferen Kamera (Menübild, mit --ohne-text), auch menue_2, _3
##   schluss    der Kern zerbricht                  sieger     das Schlussbild
##   fuehrung   Führung für Neulinge (mit --probe --ohne-bot): laufen; fuehrung_2 angreifen, _3 Fähigkeit, _4 Turm

const TEAM_A := ["zunder", "brocken", "saebel", "schleuder", "pflaster", "brocken"]
const TEAM_B := ["saebel", "zunder", "pflaster", "brocken", "schleuder", "zunder"]


static func lage(game: Minigame, name: String) -> void:
	var arena = game._arena
	if arena._bot:
		arena._bot_pick_in = -1.0
		arena._bot = null # die eigene Figur bleibt, wo sie hingestellt wird
	if name == "wahl":
		arena._rpc_picks({ 3: "brocken", 5: "saebel", 7: "schleuder", 2: "zunder", 4: "pflaster" }, 11.0)
		await wait(game, 0.4)
		return
	deal(game)
	if name.begins_with("fuehrung"):
		await guide(game, int(name.trim_prefix("fuehrung").trim_prefix("_")))
		return
	quiet(game)
	match name:
		"karte":
			await wait(game, 7.0)
			arena.camera.set_process(false)
			arena.camera._focus = Vector3(0, 0, 1.0)
			arena.camera.zoom = 1.95
			arena.camera._place()
			await wait(game, 0.1)
		"basis":
			await wait(game, 1.0)
		"kampf":
			await fight(game)
		"menue", "menue_2", "menue_3":
			await fight(game)
			var view := Camera3D.new()
			game.add_child(view)
			view.fov = 50.0
			var spots := { "menue": [Vector3(-5.5, 5.2, 11.0), Vector3(0.6, 1.2, -1.5)], "menue_2": [Vector3(1.0, 4.4, 9.6), Vector3(1.0, 1.6, -3.0)],
					"menue_3": [Vector3(-12.5, 6.4, 7.5), Vector3(2.0, 0.6, -2.0)] }
			view.look_at_from_position(spots[name][0], spots[name][1])
			view.make_current()
		"turm":
			await siege(game)
		"schluss", "sieger":
			await siege(game)
			arena.server_damage(arena.towers[1].id, 99999.0, 1)
			await wait(game, 1.0)
			put(game, 1, Vector3(19.5, 0, 2.0), Vector3(25, 0, 0))
			for i in 5:
				put(game, 3 + i * 2, Vector3(18.0 + (i % 2) * 1.8, 0, -4.5 + i * 2.1), Vector3(25, 0, 0))
			for i in 6:
				put(game, 2 + i * 2, Vector3(8.0 + (i % 3), 0, -7.0 + i * 2.6), Vector3(20, 0, 0))
			await wait(game, 0.6)
			arena.server_damage(arena.cores[1].id, 99999.0, 1)
			await wait(game, 0.35 if name == "schluss" else 4.0)
		_:
			if name.begins_with("zauber_"):
				await spells(game, name.trim_prefix("zauber_"))


## Champions fest verteilen, damit jedes Bild dieselben zeigt.
static func deal(game: Minigame) -> void:
	var picks := {}
	for team in 2:
		for i in game._split[team].size():
			picks[game._split[team][i]] = (TEAM_A if team == 0 else TEAM_B)[i]
	game._arena.picks = picks
	game._arena.server_finish_pick()


static func guide(game: Minigame, step: int) -> void:
	var help := preload("res://minigames/shared/game_help.gd")
	await wait(game, 0.8)
	if step < 2:
		return
	help.mark_seen("liga_laufen")
	put(game, 1, Vector3(-3.0, 0, 0.8), Vector3(5, 0, 0))
	put(game, 2, Vector3(2.0, 0, -0.6), Vector3(-5, 0, 0))
	await wait(game, 5.0)
	if step >= 3:
		help.mark_seen("liga_angreifen")
	if step >= 4:
		help.mark_seen("liga_faehigkeit")
		put(game, 1, Vector3(6.0, 0, 0.8), Vector3(13, 0, 0))
	await wait(game, 0.3)


## Startmeldung weg, sie liegt sonst über allem.
static func quiet(game: Minigame) -> void:
	game._arena.hud.big_text_left = 0.0
	game._arena.hud.sheet.close()
	game._introduced = true
	if game._guide:
		game._guide.clear()
		game._guide = null
	game._help.clear()


static func fight(game: Minigame) -> void:
	var arena = game._arena
	await wait(game, 6.4)
	var spots_a := [Vector3(-5.0, 0, 1.6), Vector3(-1.6, 0, -0.6), Vector3(-1.2, 0, 1.6), Vector3(-6.2, 0, -1.6), Vector3(-7.4, 0, 0.6),
			Vector3(-2.4, 0, -2.6)]
	var spots_b := [Vector3(1.0, 0, 1.4), Vector3(6.0, 0, 2.2), Vector3(7.6, 0, 0.2), Vector3(1.2, 0, -1.2), Vector3(6.4, 0, -2.0),
			Vector3(4.4, 0, -3.2)]
	for i in game._split[0].size():
		put(game, game._split[0][i], spots_a[i], spots_a[i] + Vector3.RIGHT)
	for i in game._split[1].size():
		put(game, game._split[1][i], spots_b[i], spots_b[i] + Vector3.LEFT)
	var share := 1.0
	for unit in arena.champions():
		unit.hp = unit.max_hp * share
		share = 0.35 if share < 0.5 else share - 0.13
	await wait(game, 0.3)
	# Flächen mit Warnung zuerst, damit sie im Bild noch stehen
	arena._server_cast(4, 3, Vector3(-3.6, 0, 0.6)) # Meteor des Gegners
	await wait(game, 0.3)
	arena._server_cast(1, 1, Vector3(4.6, 0, 0.0)) # eigenes Glutfeld
	arena._server_cast(9, 1, Vector3(-3.8, 0, 0.2)) # Schutzkuppel
	arena._server_cast(8, 1, Vector3(1.2, 0, -1.2)) # Steinhaut
	await wait(game, 0.12)
	arena._server_cast(5, 0, Vector3.ZERO) # Wirbel
	arena._server_cast(3, 2, Vector3.ZERO) # Stampfer
	arena._server_cast(7, 0, Vector3(8, 0, -1.6)) # Durchschlag
	arena._server_cast(10, 0, Vector3(-8, 0, -1.6))
	arena._server_attack(1, 2)
	arena._server_attack(2, 5)
	arena._server_attack(8, 3)
	arena._server_attack(12, 3)
	arena._server_cast(1, 0, Vector3(6.0, 0, 2.2)) # Feuerball
	await wait(game, 0.1)


static func siege(game: Minigame) -> void:
	var arena = game._arena
	await wait(game, 5.0)
	for i in game._split[0].size():
		put(game, game._split[0][i], Vector3(4.5 + (i % 3) * 1.6, 0, -3.0 + i * 1.3), Vector3(13, 0, 0))
	for i in game._split[1].size():
		put(game, game._split[1][i], Vector3(15.6 + (i % 2) * 1.4, 0, -4.6 + i * 1.8), Vector3(5, 0, 0))
	arena.towers[1].hp = arena.towers[1].max_hp * 0.55
	await wait(game, 1.2)
	for id in [1, 3, 5, 7]:
		arena._server_attack(id, arena.towers[1].id)
	await wait(game, 0.15)


## Alle vier Fähigkeiten eines Champions kurz hintereinander, die eigene Figur steht in der Mitte.
static func spells(game: Minigame, champion: String) -> void:
	var arena = game._arena
	arena.units[1].assign(load("res://minigames/liga_der_mongos/moba/champions.gd").get_def(champion))
	load("res://minigames/liga_der_mongos/moba/moba_gear.gd").attach(arena.avatars.get_avatar(1).character, champion)
	await wait(game, 1.0)
	for slot in 4:
		put(game, 1, Vector3(-4.5, 0, -2.4 + slot * 1.6), Vector3(5, 0, 0))
		for i in game._split[1].size():
			put(game, game._split[1][i], Vector3(1.0 + i * 1.3, 0, -3.0 + i * 1.2), Vector3(-5, 0, 0))
		await wait(game, 0.15)
		arena._server_cast(1, slot, Vector3(-1.5 if arena.units[1].def.abilities[slot].is_jump() else 1.5, 0, 0))
		arena._server_attack(1, 2)
		await wait(game, 0.22)
	await wait(game, 0.02)


static func put(game: Minigame, id: int, pos: Vector3, look: Vector3) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	if avatar == null:
		return
	var facing := atan2(pos.x - look.x, pos.z - look.z)
	avatar.teleport(pos, facing)
	game._avatars._latest[id] = [pos, facing, "idle", 0.0]
	if avatar.is_local:
		game._arena.camera.snap()
	else:
		avatar.remote_motion = null
		avatar._snapshots.clear()
		avatar.apply_remote(pos, facing, "idle")


static func wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()
