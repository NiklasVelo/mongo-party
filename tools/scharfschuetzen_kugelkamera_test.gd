extends Node3D
## Kugelkamera der Scharfschützen: Die gezeigte Kugel endet auf jedem Rechner in der gezeigten Figur.
##   godot --headless --path . res://tools/scharfschuetzen_kugelkamera_test.tscn
## Je Fall schießt erst ein Server wirklich auf das Ziel, wie er es sieht (_server_shot). Seine Meldung bekommt dann ein
## Client, der dasselbe Ziel woanders und in anderer Haltung zeigt und während des Flugs weiter Netz-Zustände empfängt.
##   - laufend, springend, geduckt, Randtreffer links und rechts, die eigene rutschende Figur als Opfer, auf jeder Karte
##   - die Figur springt dabei nicht mehr, die Entfernung in der Meldung bleibt die des Servers
##   - keine Wand steht zwischen Kamera und Kugel, auch dicht an einer Mauer
##   - danach (neuer Durchgang, Weggang, Abbruch mitten im Flug) ist jede Figur wieder normal; wer im Sprung getroffen
##     wurde, liegt am Boden

const Karten := preload("res://minigames/scharfschuetzen/sniper_karten.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const PARTS := ["Model/Torso", "Model/Head", "Model/ArmL/Mesh", "Model/ArmR/Mesh", "Model/LegL/Mesh", "Model/LegR/Mesh"]
## Name -> [Opfer, Haltung beim Server, Höhe über dem Boden, Zielhöhe, Zielversatz quer (m), Versatz beim Client (m)]
const CASES := {
	"laufend": [2, "run", 0.0, 1.2, 0.0, 1.6],
	"springend": [2, "jump", 1.1, 1.0, 0.0, 1.3],
	"geduckt": [2, "crouch", 0.0, 0.8, 0.0, 0.7],
	"Randtreffer links": [2, "idle", 0.0, 1.0, -0.4, 0.0],
	"Randtreffer rechts": [2, "run", 0.0, 1.6, 0.35, 0.5],
	"Randtreffer oben, geduckt": [2, "crouch", 0.0, 1.45, 0.0, 0.0],
	"eigene Figur": [1, "run", 0.0, 1.2, 0.0, 1.4],
	"eigene Figur geduckt, Rand": [1, "crouch_walk", 0.0, 0.9, 0.38, 0.6],
}

var _failed := 0
var _checks := 0
var _done := 0


func _ready() -> void:
	GameManager.set_process(false)
	for map in Karten.MAPS.size():
		for what: String in CASES:
			await _test_case(map, what)
	await _test_wall()
	await _test_early_end()
	_check(_done == Karten.MAPS.size() * CASES.size() + 2, "nicht alle Prüfungen bis zum Ende gekommen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: " + what)


func _start(mode: NetworkManager.Mode, map: int, count := 3) -> Minigame:
	NetworkManager.mode = mode
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.INTRO # nichts übers Netz schicken
	GameManager.round_seed = map
	seed(map + 1)
	var info := MinigameRegistry.get_info("scharfschuetzen")
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	for id in range(1, count + 1):
		game.players.append(id)
		game.player_names[id] = "Spieler %d" % id
	add_child(game)
	game.setup(game.players, game.teams)
	game.set_process(false)
	game.set_physics_process(false)
	return game


func _fight(game: Minigame, spots: Dictionary) -> void:
	game._on_prepare({ "round": 1, "spawn": spots, "zone": Vector3.ZERO })
	game._on_fight()
	game._time_left = 60.0


## Zwei Plätze mit 24 m freier Sicht und Platz zur Seite: [Schütze, Ziel]
func _open_line(game: Minigame) -> Array:
	for far in 12:
		for i in 24:
			var goal := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * (3.0 * far)
			for j in 24:
				var dir := Vector3(cos(TAU * j / 24.0), 0, sin(TAU * j / 24.0))
				var from := goal + dir * 24.0
				var side := dir.cross(Vector3.UP)
				if game._map.is_free(goal) and game._map.is_free(from) and [-2.0, 0.0, 2.0].all(func(x: float) -> bool:
						return [0.3, 1.6, 3.0].all(func(y: float) -> bool:
							return _free(from + side * x + Vector3.UP * y, goal - dir * 2.0 + side * x + Vector3.UP * y))):
					return [from, goal]
	return []


func _free(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Bau.LEVEL | Bau.VEIL)).is_empty()


## Server: 1 oder 3 schießt auf victim. ground bekommt die Plätze. Ergebnis: was der Server meldet [Schütze, Start, Ende, Haltung …].
func _server_line(map: int, what: String, victim: int, case: Array, ground: Array) -> Array:
	var game := _start(NetworkManager.Mode.HOST, map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ground.append_array(_open_line(game))
	_check(not ground.is_empty(), "%s: keine freie Bahn" % what)
	var line := [ground[0], ground[1] + Vector3.UP * case[2]]
	var killer := 4 - victim if victim == 1 else 1
	var facing := atan2(line[1].x - line[0].x, line[1].z - line[0].z)
	_fight(game, { killer: [line[0], facing + PI], victim: [line[1], facing] })
	for id: int in [killer, victim]:
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		avatar.set_physics_process(false)
		avatar.global_position = line[0] if id == killer else line[1]
		avatar.facing = facing
		avatar.character.anim = case[1] if id == victim else "idle"
	game._update_hitbox_heights()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var eye: Vector3 = line[0] + Vector3.UP * game.EYE_HEIGHT
	var across: Vector3 = (line[1] - line[0]).cross(Vector3.UP).normalized()
	game._server_shot(killer, eye, (line[1] + Vector3.UP * case[3] + across * case[4] - eye).normalized())
	var result: Array = game._last_line.duplicate()
	_check(not game._alive.has(victim) and not result.is_empty(), "%s: der Server trifft nicht" % what)
	game.free()
	return result


## Client bekommt die Meldung des Servers.
func _receive(game: Minigame, line: Array, victim: int) -> void:
	var data := [line[0], line[1], line[2], victim]
	if line.size() > 3:
		data.append(line[3])
	game.callv("_rpc_shot", data)
	game._rpc_killed(victim, line[0])


## Ein Schritt: Netz-Zustand des Ziels kommt an, Figuren rechnen, dann das Bild.
func _step(game: Minigame, victim: int, pos: Vector3, facing: float, count: int) -> void:
	var avatar: PlayerAvatar = game._avatars.get_avatar(victim)
	if avatar and not avatar.is_local:
		avatar.apply_remote(pos, facing, "run", count / 60.0)
	await get_tree().physics_frame
	await get_tree().process_frame


## Steckt der Punkt in einem sichtbaren Körperteil?
func _inside(figure: Character, point: Vector3) -> bool:
	return PARTS.any(func(path: String) -> bool:
		var part: MeshInstance3D = figure.get_node(path)
		return part.mesh.get_aabb().grow(0.01).has_point(part.global_transform.affine_inverse() * point))


func _gap(figure: Character, point: Vector3) -> float:
	var best := INF
	for path: String in PARTS:
		var part: MeshInstance3D = figure.get_node(path)
		var box := part.mesh.get_aabb()
		best = minf(best, (part.global_transform * (part.global_transform.affine_inverse() * point).clamp(box.position, box.end)).distance_to(point))
	return best


func _test_case(map: int, what: String) -> void:
	var case: Array = CASES[what]
	var victim: int = case[0]
	what = "%s, %s" % [Karten.MAPS[map]["id"], what]
	var ground: Array = [] # [Schütze, Ziel], beide am Boden
	var hit := await _server_line(map, what, victim, case, ground)
	var game := _start(NetworkManager.Mode.CLIENT, map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var side: Vector3 = (ground[1] - ground[0]).cross(Vector3.UP).normalized()
	var shown: Vector3 = ground[1] + side * case[5]
	var killer: int = hit[0]
	_fight(game, { killer: [ground[0], 0.0], victim: [shown, 1.0] })
	var avatar: PlayerAvatar = game._avatars.get_avatar(victim)
	avatar.global_position = shown
	var count := 0
	for i in 12: # läuft beim Client quer weiter
		count += 1
		await _step(game, victim, shown + side * (0.1 * i), 1.0, count)
	if avatar.is_local:
		avatar.velocity = side * 6.0
		avatar.accel_factor = game.ICE_GRIP # rutscht nach
	_receive(game, hit, victim)
	var effects: Node3D = game._effects_node
	_check(effects.is_following(), "%s: keine Kugelkamera" % what)
	var stand := avatar.character.global_transform
	var blocked := 0
	while effects._flight >= 0.0 and effects._flight + 0.034 < effects.FLIGHT:
		game._update_camera(1.0 / 30.0)
		blocked += int(not _free(game._camera.global_position, effects._bullet.global_position))
		count += 1
		# Bis das Ziel von seinem Tod weiß, kommen noch Zustände aus dem Lauf
		await _step(game, victim, shown + side * (0.1 * mini(count, 18)), 1.0, count)
	_check(avatar.character.visible and avatar.visible, "%s: das Ziel ist nicht zu sehen" % what)
	_check(_inside(avatar.character, effects._to), "%s: Kugel endet %.2f m neben der Figur" % [what, _gap(avatar.character, effects._to)])
	_check(stand.is_equal_approx(avatar.character.global_transform), "%s: das Ziel bewegt sich im Flug" % what)
	_check(blocked == 0, "%s: %d Bilder ohne Blick auf die Kugel" % [what, blocked])
	_check(_free(game._camera.global_position, effects._to), "%s: Wand vor dem Einschlag" % what)
	_check(game._last_line[1] == hit[1] and game._last_line[2] == hit[2], "%s: gemeldete Entfernung geändert" % what)
	game._update_camera(0.1)
	var corpse: Node3D = game.get_node_or_null("Leiche")
	_check(corpse != null and Vector2(corpse.global_position.x - avatar.global_position.x, corpse.global_position.z - avatar.global_position.z).length() < 0.01,
			"%s: das Ziel fällt nicht dort um, wo es stand" % what)
	if case[2] > 0.0 and corpse:
		for i in 60:
			await get_tree().physics_frame
		_check(absf(corpse.global_position.y - ground[1].y) < 0.1, "%s: liegt %.2f m hoch in der Luft" % [what, corpse.global_position.y - ground[1].y])
	await _check_normal_again(game, what, victim, shown, count)
	game.free()
	_done += 1


## Neuer Durchgang: Das Ziel ist wieder da und bewegt sich.
func _check_normal_again(game: Minigame, what: String, victim: int, spot: Vector3, count: int) -> void:
	_fight(game, { 1: [spot, 0.0], 2: [spot, 0.0], 3: [spot, 0.0] })
	var avatar: PlayerAvatar = game._avatars.get_avatar(victim)
	for i in 30:
		count += 1
		await _step(game, victim, spot, 0.4, count)
	_check(avatar.visible and avatar.forced_anim == "" and avatar.is_physics_processing() and avatar.character.is_processing(),
			"%s: im nächsten Durchgang nicht wieder normal" % what)
	_check(avatar.character.visible == not avatar.is_local, "%s: Sichtbarkeit im nächsten Durchgang" % what)
	_check(avatar.global_position.distance_to(spot) < 0.5, "%s: im nächsten Durchgang nicht am Platz" % what)


## Mauern dicht links, rechts und über der Schussbahn: Die Kamera findet überall einen Platz mit Blick auf Kugel und Ziel.
func _test_wall() -> void:
	for side: Array in [[1.0], [-1.0], [1.0, -1.0]]:
		var game := _start(NetworkManager.Mode.CLIENT, 0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var ground := _open_line(game)
		var way: Vector3 = (ground[1] - ground[0]).normalized()
		for s: float in side:
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.2, 4.0, 30.0)
			shape.shape = box
			wall.add_child(shape)
			game.add_child(wall)
			wall.look_at_from_position((ground[0] + ground[1]) / 2.0 + way.cross(Vector3.UP) * (s * 0.36) + Vector3.UP * 2.0, ground[1] + way.cross(Vector3.UP) * (s * 0.36) + Vector3.UP * 2.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_fight(game, { 1: [ground[0], 0.0], 2: [ground[1], 0.0] })
		var target: Vector3 = ground[1] + Vector3.UP * 1.2
		_receive(game, [1, ground[0] + Vector3.UP * 1.6, target, [ground[1], 0.0, "idle"]], 2)
		var effects: Node3D = game._effects_node
		var blocked := 0
		while effects.is_following() and effects._flight < effects.FLIGHT + 0.5:
			game._update_camera(1.0 / 30.0)
			var bullet: Vector3 = effects._bullet_at(clampf(effects._flight / effects.FLIGHT, 0.0, 1.0))
			blocked += int(not _free(game._camera.global_position, bullet))
		_check(blocked == 0 and _free(game._camera.global_position, effects._to), "Mauer %s: %d Bilder verdeckt" % [side, blocked])
		game.free()
	_done += 1


## Die Kamera endet vorzeitig: neuer Durchgang, Opfer geht, Schütze geht, Spiel abgebrochen.
func _test_early_end() -> void:
	for how in ["Durchgang", "Opfer geht", "Schütze geht", "Abbruch"]:
		var game := _start(NetworkManager.Mode.CLIENT, 1)
		await get_tree().physics_frame
		var spots := { 3: [Vector3(2, 0, 20), 0.0], 2: [Vector3(2, 0, 7), 0.0] }
		_fight(game, spots)
		_receive(game, [3, Vector3(2, 1.6, 20), Vector3(2, 1.2, 7.4), [Vector3(2, 0, 7), 0.0, "run"]], 2)
		game._update_camera(0.5)
		_check(game._effects_node.is_following(), "%s: keine Kugelkamera" % how)
		match how:
			"Durchgang":
				await _check_normal_again(game, how, 2, Vector3(2, 0, 7), 0)
			"Opfer geht":
				game._rpc_player_left(2)
				_check(game._avatars.get_avatar(2) == null, "Opfer noch da")
			"Schütze geht":
				game._rpc_player_left(3)
				game._update_camera(3.0)
			"Abbruch":
				game._rpc_game_over([3])
				var avatar: PlayerAvatar = game._avatars.get_avatar(2)
				_check(avatar.visible and avatar.is_physics_processing() and avatar.character.is_processing(), "Abbruch: Figur nicht frei")
		_check(not game._effects_node.is_following(), "%s: Kugelkamera läuft weiter" % how)
		await get_tree().process_frame
		game.free()
	_done += 1
