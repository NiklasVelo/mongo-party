extends Node3D
## Prüft die drei Karten der Scharfschützen:
##   godot --headless --path . res://tools/scharfschuetzen_karten_test.tscn
##   - zwölf freie Startplätze, von keinem sieht man einen anderen
##   - jede freie Stelle am Boden ist zu Fuß erreichbar, auch jeder Punkt, auf den sich die Zone zusammenziehen kann
##   - jeder Aufstieg lässt sich mit der echten Figur hinauf- und wieder hinuntergehen, oben ist man von mindestens zwei
##     Seiten zu sehen, und es gibt je Karte zwei davon
##   - was die Wegesuche für frei hält, ist es auch für die Figur
##   - zweimal gebaut ergibt zweimal dasselbe; die Wahl folgt aus der Saat und aus --map
##   - der Dauerwind ist auf jeder Karte leise und dumpf (kein Rauschen, das nervt)
##   - im Spiel: getrennte Startplätze solo und im Team, die Kugelkamera folgt nur dem entscheidenden Schuss, wer das Spiel
##     verlässt, steht nicht als Opfer der Zone da, und nach drei Durchgängen kommt genau eine Rangliste

const Karten := preload("res://minigames/scharfschuetzen/sniper_karten.gd")
const SniperMap := preload("res://minigames/scharfschuetzen/sniper_map.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Klang := preload("res://minigames/scharfschuetzen/sniper_klang.gd")
const EYE := 1.6

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	_test_choice()
	_test_wind()
	for info: Dictionary in Karten.MAPS:
		await _test_map(info["id"])
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	for i in Karten.MAPS.size():
		await _test_team_spawns(i)
	await _test_match()
	_check(_done == 2 * Karten.MAPS.size() + 1, "nicht alle Prüfungen bis zum Ende gekommen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: " + what)


func _test_choice() -> void:
	var seen := {}
	for i in 30:
		seen[Karten.index(i)] = true
	_check(seen.size() == Karten.MAPS.size(), "nicht jede Karte kommt vor")
	_check(Karten.index(-7) >= 0 and Karten.index(7) == Karten.index(7), "Wahl der Karte")
	for i in Karten.MAPS.size():
		_check(Karten.index(5, Karten.MAPS[i]["id"]) == i, "--map %s" % Karten.MAPS[i]["id"])


## Misst die Schleife so, wie sie im Spiel läuft: Pegel und Anteil des Zischelns (Differenz benachbarter Abtastwerte im
## Verhältnis zum Pegel; bei weißem Rauschen 1,4, beim alten Fahrtwind etwa 0,3).
func _test_wind() -> void:
	for info: Dictionary in Karten.MAPS:
		var id: String = info["id"]
		_check(Klang.WIND.has(id), "%s: kein Wind eingetragen" % id)
		var player := Sfx.loop("wind_leise", self)
		_check(player.stream.get("loop") == true, "Wind läuft nicht als Schleife")
		var playback := player.stream.instantiate_playback()
		playback.start()
		var power := 0.0
		var hiss := 0.0
		var last := 0.0
		var frames := playback.mix_audio(Klang.WIND[id][1], int(AudioServer.get_mix_rate() * 8.0))
		for frame in frames:
			power += frame.x * frame.x
			hiss += (frame.x - last) * (frame.x - last)
			last = frame.x
		player.free()
		var level := linear_to_db(sqrt(power / frames.size())) + float(Klang.WIND[id][0])
		_check(power > 0.0 and level < -48.0, "%s: Wind zu laut oder stumm (%.1f dB)" % [id, level])
		_check(sqrt(hiss / power) < 0.08, "%s: Wind zischelt (%.3f)" % [id, sqrt(hiss / power)])


func _test_map(id: String) -> void:
	var root := Node3D.new()
	add_child(root)
	var map := SniperMap.new()
	map.build(root, id)
	var other := Node3D.new()
	var twin := SniperMap.new()
	twin.build(other, id)
	_check(str(map.footprints) == str(twin.footprints) and _shapes(root) == _shapes(other), "%s: zweimal gebaut ist nicht gleich" % id)
	other.free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_test_spawns(id, map)
	_test_ground(id, map)
	_check(map.climbs.size() >= 2, "%s: nur %d erhöhte Stellungen" % [id, map.climbs.size()])
	for climb in map.climbs:
		_test_view(id, climb[-1])
		var back := climb.duplicate()
		back.reverse()
		await _walk("%s: hinauf %s" % [id, climb[-1]], climb)
		await _walk("%s: hinunter %s" % [id, climb[-1]], back)
	root.free()
	_done += 1


func _shapes(root: Node) -> String:
	var list := []
	for node: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
		list.append(node.transform)
	return str(list)


func _blocked(from: Vector3, to: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Bau.LEVEL | Bau.VEIL)).is_empty()


func _test_spawns(id: String, map: SniperMap) -> void:
	var spots := SniperMap.spawn_points(12, id)
	_check(spots.size() == 12, "%s: %d Startplätze" % [id, spots.size()])
	for i in spots.size():
		_check(map.is_free(spots[i]), "%s: Startplatz %s ist nicht frei" % [id, spots[i]])
		for j in i:
			_check(spots[i].distance_to(spots[j]) > 8.0, "%s: %s und %s zu nah" % [id, spots[i], spots[j]])
			var seen := 0
			for from: float in [EYE, 1.0]:
				for to: float in [1.75, 1.2, 0.5]:
					for side: float in [-0.35, 0.0, 0.35]:
						var way := (spots[j] - spots[i]).normalized().cross(Vector3.UP) * side
						if not _blocked(spots[i] + Vector3.UP * from, spots[j] + way + Vector3.UP * to):
							seen += 1
			_check(seen == 0, "%s: von %s sieht man %s (%d Strahlen)" % [id, spots[i], spots[j], seen])


## Jede freie Zelle hängt zusammen, und wo die Wegesuche frei sagt, steht die Figur wirklich frei.
func _test_ground(id: String, map: SniperMap) -> void:
	var grid := map.grid()
	var start := map.open_cell(SniperMap.spawn_points(12, id)[0])
	var reached := { start: true }
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if grid.region.has_point(next) and not reached.has(next) and not grid.is_point_solid(next):
				reached[next] = true
				queue.append(next)
	var lost: Array[Vector2] = []
	var tight := 0
	var body := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	body.shape = capsule
	body.collision_mask = Bau.LEVEL
	var space := get_world_3d().direct_space_state
	var free := 0
	for x in range(grid.region.position.x, grid.region.end.x):
		for y in range(grid.region.position.y, grid.region.end.y):
			var cell := Vector2i(x, y)
			if grid.is_point_solid(cell):
				continue
			free += 1
			if not reached.has(cell):
				lost.append(Vector2(cell) * SniperMap.CELL)
			elif (x + y) % 3 == 0:
				body.transform.origin = Vector3(x * SniperMap.CELL, 0.95, y * SniperMap.CELL)
				if not space.intersect_shape(body, 1).is_empty():
					tight += 1
					if tight < 6:
						print("  eng: %s" % (Vector2(cell) * SniperMap.CELL))
	_check(lost.is_empty(), "%s: %d Zellen unerreichbar, z. B. %s" % [id, lost.size(), lost.slice(0, 6)])
	_check(tight == 0, "%s: %d Zellen sind für die Figur zu eng" % [id, tight])
	_check(free > 12000, "%s: nur %d freie Zellen" % [id, free])
	# Zone: Mitte bis 16 m vom Ursprung, am Ende 8 m Radius (scharfschuetzen.gd)
	for i in 24:
		for far: float in [0.0, 8.0, 16.0]:
			var middle := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * far
			var room := 0
			for cell: Vector2i in reached:
				if (Vector2(cell) * SniperMap.CELL).distance_to(Vector2(middle.x, middle.z)) < 8.0:
					room += 1
			_check(room > 250, "%s: Zone um %s hat nur %d freie Zellen" % [id, middle.snappedf(0.1), room])
	for spot in SniperMap.spawn_points(12, id):
		for goal in map.climbs:
			_check(not map.path(spot, goal[0]).is_empty(), "%s: kein Weg von %s nach %s" % [id, spot, goal[0]])


## Von wie vielen der vier Seiten sieht man vom Boden aus jemanden, der oben steht (auch am Fenster)?
func _test_view(id: String, top: Vector3) -> void:
	var sides := {}
	var places: Array[Vector3] = []
	for x: float in [-1.5, 0.0, 1.5]:
		for z: float in [-1.5, 0.0, 1.5]:
			var place := top + Vector3(x, 0, z)
			if _blocked(place + Vector3.UP * 0.5, place - Vector3.UP * 0.4) and not _blocked(top + Vector3.UP, place + Vector3.UP):
				places.append(place + Vector3.UP * 1.55)
	for i in 48:
		var a := TAU * i / 48.0
		for far: float in [12.0, 18.0, 25.0, 34.0]:
			var spot := Vector3(top.x + cos(a) * far, EYE, top.z + sin(a) * far)
			if maxf(absf(spot.x), absf(spot.z)) < 41.0 and places.any(func(place: Vector3) -> bool: return not _blocked(spot, place)):
				sides[int((a + PI / 4.0) / (PI / 2.0)) % 4] = true
	_check(sides.size() >= 2, "%s: Stellung %s ist nur von %d Seiten zu sehen" % [id, top, sides.size()])


## Schickt eine echte Figur die Punkte entlang.
func _walk(what: String, way: PackedVector3Array) -> void:
	var figure: CharacterBody3D = load("res://core/character/player_avatar.tscn").instantiate()
	figure.set_script(null)
	figure.floor_snap_length = 0.2
	add_child(figure)
	figure.global_position = way[0] + Vector3.UP * 0.05
	var at := 1
	var left := 60 * 12
	while at < way.size() and left > 0:
		left -= 1
		var to := way[at] - figure.global_position
		if Vector2(to.x, to.z).length() < 0.35:
			at += 1
			continue
		var dir := Vector2(to.x, to.z).normalized() * 6.5
		figure.velocity = Vector3(dir.x, figure.velocity.y - 24.0 / 60.0 if not figure.is_on_floor() else 0.0, dir.y)
		figure.move_and_slide()
		if left % 60 == 0:
			await get_tree().physics_frame
	_check(at == way.size(), "%s: bleibt bei %s hängen (Punkt %d)" % [what, figure.global_position.snappedf(0.1), at])
	if at == way.size():
		_check(absf(figure.global_position.y - way[-1].y) < 0.6, "%s: endet auf Höhe %.1f statt %.1f" % [what, figure.global_position.y, way[-1].y])
	figure.free()


# --- Im Spiel -----------------------------------------------------------------------------------------

func _start(count: int, team_count: int, map: int) -> Minigame:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	_rankings.clear()
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager.round_seed = map
	seed(map + 1)
	var info := MinigameRegistry.get_info("scharfschuetzen")
	var game: Minigame = load(info.scene_path).instantiate()
	game.info = info
	for id in range(1, count + 1):
		game.players.append(id)
		game.player_names[id] = "Spieler %d" % id
	for t in team_count:
		game.teams.append(game.players.filter(func(id: int) -> bool: return id % team_count == t))
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, game.teams)
	game.set_process(false)
	game.set_physics_process(false)
	game.start()
	return game


## Beim Start sieht kein Team ein anderes, und alle stehen frei und getrennt.
func _test_team_spawns(map: int) -> void:
	for team_count in [2, 3, 4]:
		var game := _start(12, team_count, map)
		_check(game._map.id == Karten.MAPS[map]["id"], "falsche Karte zur Saat")
		await get_tree().physics_frame
		await get_tree().physics_frame
		var seen := 0
		var pairs := 0
		for i in 10:
			var spots: Dictionary = game._choose_spawns(game._alive)
			for a: int in spots:
				_check(game._map.is_free(spots[a][0]), "%s: Teamplatz %s nicht frei" % [game._map.id, spots[a][0]])
				for b: int in spots:
					if a < b:
						_check(spots[a][0].distance_to(spots[b][0]) > 1.0, "%s: Teamplätze zu eng" % game._map.id)
						if game.get_team_of(a) != game.get_team_of(b):
							pairs += 1
							seen += int(not _blocked(spots[a][0] + Vector3.UP * EYE, spots[b][0] + Vector3.UP * 1.2))
		print("%s, %d Teams: %d von %d Gegnerpaaren sehen sich beim Start" % [game._map.id, team_count, seen, pairs])
		_check(seen * 20 < pairs, "%s: Teams sehen sich beim Start zu oft (%d von %d)" % [game._map.id, seen, pairs])
		game.free()
	_done += 1


func _test_match() -> void:
	var game := _start(4, 0, 0)
	game._begin_fight()
	_shoot(game, 1, 2)
	_check(not game._effects_node.is_following(), "Kugelkamera schon beim ersten Treffer")
	_check(game._hud.feed.texts() == ["Spieler 1>Spieler 2"], "Trefferliste: %s" % [game._hud.feed.texts()])
	NetworkManager.players.erase(3)
	game._time_left = 20.0 # die Zone schrumpft schon
	game.on_player_left(3)
	_check(game._hud.feed.texts()[0] == ">Spieler 3", "Wer geht, zählt als Zonenopfer: %s" % [game._hud.feed.texts()])
	_shoot(game, 1, 4)
	_check(game._effects_node.is_following(), "keine Kugelkamera beim letzten Schuss")
	_check(game._hud.feed.texts()[0] == ">Spieler 3", "Das Ziel fällt vor dem Einschlag")
	_check(game._timer <= 1.0, "Durchgang endet nicht")
	game._update_camera(1.6)
	_check(game._hud.feed.texts()[0] == "Spieler 1>Spieler 4", "Das Ziel fällt nicht beim Einschlag")
	game._update_camera(1.0)
	_check(not game._effects_node.is_following(), "Kugelkamera hört nicht auf")
	_check(game._effects_node.FLIGHT + game._effects_node.LINGER < 1.0 + game.END_TIME, "Kugelkamera passt nicht in die Pause")
	game._end_round()
	_check(game._points[1] == 3 or game._points[1] == 4, "Punkte: %s" % game._points)
	for i in 2:
		game._timer = 0.0
		game._process(0.01)
		_check(game._state == game.State.PREP and not game._alive.has(3), "Durchgang %d beginnt nicht" % (i + 2))
		game._begin_fight()
		_shoot(game, 4, 1) # der lokale Spieler wird erwischt, auch mitten in seiner Kugelkamera
		_shoot(game, 4, 2)
		game._end_round()
	game._timer = 0.0
	game._process(0.01)
	game._finale.finish_now()
	_check(_rankings.size() == 1 and _rankings[0][0] == [4], "Rangliste: %s" % [_rankings])
	game.free()
	_done += 1


func _shoot(game: Minigame, killer: int, victim: int) -> void:
	game._on_shot(killer, Vector3(0, 1.6, 20), Vector3(5, 1.2, -20), victim)
	game._eliminate(victim, killer)
	game._check_round_over()
