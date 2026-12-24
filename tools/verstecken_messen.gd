extends Node
## Messwerkzeug für die Karten von „Verstecken“ (kein Test, ohne Netz und ohne Grafik):
##   godot --headless --fixed-fps 60 --path . res://tools/verstecken_messen.tscn -- [--karten hof,wald,stadt]
##       [--spieler 4,12] [--saaten 12] [--sucher schummelt,sucht] [--suchzeit 90] [--bilder ORDNER]
## Je Karte: Fläche, Objekte, Knoten, Zeichenaufrufe (Flächen der Meshes), Dreiecke und Bauzeit. Dann je Karte,
## Spielerzahl und Saat ein Durchgang mit den Regeln des Spiels, alle Figuren als Bots in einem Prozess:
##   schummelt  Suchen wie die Testbots: Sie kennen jedes Versteck und laufen geradeaus hin
##   sucht      Suchen ohne Wissen: der Reihe nach zum nächsten noch nicht angesehenen Objekt, um Häuser herum. Ein
##              Versteckter in Sicht (5 m, nichts dazwischen) fällt im Schnitt nach 3 s auf; nach dem Pfiff alle 20 s
##              geht es zum lautesten, mit 15 % Peilfehler
## --bilder: statt der Durchgänge je Karte ein Bild von oben, ohne Grafikkarte gerechnet.

const GameScene := preload("res://minigames/verstecken/verstecken.tscn")
const Maps := preload("res://minigames/verstecken/maps.gd")
const CmdLine := preload("res://core/cmdline.gd")
const CELL := 0.5
const SIGHT := 5.0
const NOTICE_PER_SECOND := 0.33
const HEARING_ERROR := 0.15

var _seek_time := 90.0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER # ohne Kamera, Anzeigen und Umland
	GameManager.set_process(false)
	_seek_time = CmdLine.get_value("suchzeit", "90").to_float()
	for map in CmdLine.get_value("karten", ",".join(Maps.IDS)).split(","):
		CmdLine.get_args()["map"] = map
		if CmdLine.has_flag("bilder"):
			await _draw(map)
			continue
		await _content(map)
		for brain in CmdLine.get_value("sucher", "schummelt,sucht").split(","):
			for count in CmdLine.get_value("spieler", "4,12").split(","):
				await _series(map, brain, count.to_int())
	get_tree().quit()


# --- Inhalt ----------------------------------------------------------------------------------

func _content(map: String) -> void:
	var game := GameScene.instantiate()
	add_child(game)
	var began := Time.get_ticks_usec()
	game._build_map(Maps.IDS.find(map))
	var built := (Time.get_ticks_usec() - began) / 1000.0
	NetworkManager.mode = NetworkManager.Mode.OFFLINE # mit Zaunpfosten und Umland, wie beim Spieler
	var full := GameScene.instantiate()
	add_child(full)
	began = Time.get_ticks_usec()
	full._build_map(Maps.IDS.find(map))
	var built_full := (Time.get_ticks_usec() - began) / 1000.0
	NetworkManager.mode = NetworkManager.Mode.SERVER
	var props := game.find_children("*", "StaticBody3D", true, false).filter(
			func(b: Node) -> bool: return b.has_meta("prop_kind")).size()
	var calls := 0
	var triangles := 0
	var meshes := full.find_children("*", "MeshInstance3D", true, false)
	for node: MeshInstance3D in meshes:
		calls += node.mesh.get_surface_count()
		triangles += node.mesh.get_faces().size() / 3
	print("%s: Fläche %.0f m², Objekte %d (davon verteilt %d), Knoten %d, Zeichenaufrufe %d, Dreiecke %d, Bauzeit Server %.0f ms, Spieler %.0f ms" % [
			map, pow(Maps.HALF_SIZE * 2.0, 2.0), props, game._prop_spots.size(), full.find_children("*", "", true, false).size(),
			calls, triangles, built, built_full])
	game.free()
	full.free()
	await get_tree().physics_frame


# --- Durchgänge ------------------------------------------------------------------------------

func _series(map: String, brain: String, count: int) -> void:
	var found := 0
	var hiders := 0
	var all_found := 0
	var time_sum := 0.0 # je Verstecktem die Zeit bis zum Fund, sonst die volle Suchzeit
	var length_sum := 0.0
	var runs := CmdLine.get_value("saaten", "12").to_int()
	for run in runs:
		var result := await _round(count, brain, 1000 + run)
		found += result["times"].size()
		hiders += count - 1
		var left: int = count - 1 - result["times"].size()
		all_found += 1 if left == 0 else 0
		for t: float in result["times"]:
			time_sum += t
		time_sum += left * _seek_time
		length_sum += result["times"].max() if left == 0 else _seek_time
	print("%s, %d Spieler, %s: %d von %d gefunden (%.0f %%), im Schnitt nach %.1f s, alle gefunden in %d von %d Durchgängen, Suche im Schnitt %.1f s" % [
			map, count, brain, found, hiders, 100.0 * found / hiders, time_sum / hiders, all_found, runs, length_sum / runs])


func _round(count: int, brain: String, random: int) -> Dictionary:
	seed(random)
	var ids: Array[int] = []
	NetworkManager.players.clear()
	for i in count:
		ids.append(i + 1)
		NetworkManager.players[i + 1] = { "name": "Bot %d" % (i + 1), "color": i, "ready": true, "order": i + 1, "cosmetics": {} }
	var game: Minigame = GameScene.instantiate()
	game.set_script(BotGame)
	game.players = ids
	GameManager.participants = ids
	GameManager.minigame = game
	GameManager.phase = GameManager.Phase.PLAYING
	add_child(game)
	game.brain = brain
	game.seek_time = _seek_time
	game.setup(ids, [])
	game._rounds_total = 1
	for i in 2:
		await get_tree().physics_frame
	game.prepare_bots()
	game.start()
	while game._state != game.State.END and game._state != game.State.DONE:
		await get_tree().physics_frame
	var result := { "times": game.found_at.duplicate() }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.free()
	await get_tree().physics_frame
	return result


## Das Spiel mit allen Figuren als Bots auf diesem Rechner.
class BotGame extends "res://minigames/verstecken/verstecken.gd":
	var brain := "schummelt"
	var seek_time := 90.0
	var found_at: Array[float] = []
	var _grid: AStarGrid2D
	var _me := 0 # wer gerade denkt
	var _minds: Dictionary = {} # ID -> { goal, wait, tap, path, seen, aim }
	var _hint_seen := 0.0

	func local_id() -> int:
		return _me

	func prepare_bots() -> void:
		_grid = make_grid(self)
		for id in players:
			var avatar := _avatars.get_avatar(id)
			avatar.is_local = true
			avatar.bot = true
			avatar.collision_layer = 2
			avatar.collision_mask = 1
			avatar.bot_brain = _think.bind(id)
			_minds[id] = { "goal": Vector3.ZERO, "wait": 0.0, "tap": 0.0, "path": PackedVector2Array(), "seen": {}, "aim": Vector3.INF }

	func _set_state(state: State, duration: float) -> void:
		super(state, seek_time if state == State.SEEK else duration)

	func _on_prepare(data: Dictionary) -> void:
		super(data)
		for id: int in _minds:
			_minds[id]["goal"] = _prop_spots.pick_random()
			_minds[id]["wait"] = randf_range(0.5, 2.0)

	func _on_state(state: int, duration: float) -> void:
		super(state, duration)
		_hint_seen = HINT_INTERVAL
		for id in players:
			_avatars.get_avatar(id).controls_enabled = state == State.SEEK or (state == State.HIDE and _hiders.has(id))

	func _on_caught(victim: int, catcher: int, points: Dictionary) -> void:
		super(victim, catcher, points)
		found_at.append(_seek_clock)

	func _think(pos: Vector3, id: int) -> Vector2:
		_me = id
		var mind: Dictionary = _minds[id]
		_avatars.local_avatar = _avatars.get_avatar(id)
		var delta := get_physics_process_delta_time()
		if brain == "sucht" and _seekers.has(id):
			return _search(pos, mind, delta) if _state == State.SEEK else Vector2.ZERO
		if brain == "sucht" and not _disguise.has(id) and _state == State.HIDE:
			var spot: Vector3 = mind["goal"]
			if Vector2(spot.x - pos.x, spot.z - pos.z).length() > 1.6:
				return _walk(pos, spot, mind)
		_bot_goal = mind["goal"]
		_bot_wait = mind["wait"]
		_tap_cooldown = maxf(0.0, mind["tap"] - delta)
		_whistle_left = 999.0
		var dir := _bot_brain(pos)
		mind["wait"] = _bot_wait
		mind["tap"] = _tap_cooldown
		return dir

	## Suchen ohne Wissen, siehe Kopf.
	func _search(pos: Vector3, mind: Dictionary, delta: float) -> Vector2:
		mind["tap"] = maxf(0.0, mind["tap"] - delta)
		var target := -1
		var space := get_world_3d().direct_space_state
		for id in _hiders:
			var there := _avatars.get_avatar(id).global_position
			if there.distance_to(pos) > SIGHT:
				continue
			var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.7, there + Vector3.UP * 0.4, 1)
			if space.intersect_ray(ray).is_empty():
				target = id
		if target >= 0 and mind["tap"] <= 0.0 and randf() < NOTICE_PER_SECOND * delta:
			mind["tap"] = 1.0
			# Aufgefallen: hinlaufen und antippen dauert hier so lange wie der Weg
			mind["aim"] = _avatars.get_avatar(target).global_position
		for id in _hiders:
			var there := _avatars.get_avatar(id).global_position
			if mind["aim"] != Vector3.INF and there.distance_to(mind["aim"]) < 0.5 and there.distance_to(pos) < TAP_RANGE:
				mind["aim"] = Vector3.INF
				rpc_server(&"_rpc_tap", id)
				return Vector2.ZERO
		# Pfiff: zum nächsten, ungefähr
		var hint := int(_seek_clock / HINT_INTERVAL)
		if hint > 0 and mind.get("hint", 0) != hint and not _hiders.is_empty():
			mind["hint"] = hint
			var nearest := Vector3.INF
			for id in _hiders:
				var there := _avatars.get_avatar(id).global_position
				if there.distance_to(pos) < nearest.distance_to(pos) or nearest == Vector3.INF:
					nearest = there
			var off := nearest.distance_to(pos) * HEARING_ERROR
			mind["aim"] = nearest + Vector3(randfn(0.0, off), 0, randfn(0.0, off))
			mind["path"] = PackedVector2Array()
			mind["seen"].clear() # noch einmal genau hinsehen
		for spot in _prop_spots:
			if spot.distance_to(pos) < 3.0:
				mind["seen"][spot] = true
		if mind["aim"] != Vector3.INF:
			if Vector2(mind["aim"].x - pos.x, mind["aim"].z - pos.z).length() > 1.5:
				var dir := _walk(pos, mind["aim"], mind)
				if dir != Vector2.ZERO:
					return dir
			mind["aim"] = Vector3.INF
		if mind["seen"].has(mind["goal"]) or mind["path"].is_empty():
			var best := INF
			for spot in _prop_spots:
				var far := spot.distance_to(pos)
				if not mind["seen"].has(spot) and far < best:
					best = far
					mind["goal"] = spot
			if best == INF:
				mind["seen"].clear()
			mind["path"] = PackedVector2Array()
		var step := _walk(pos, mind["goal"], mind)
		if step == Vector2.ZERO:
			mind["seen"][mind["goal"]] = true
		return step

	## Um Hindernisse herum zum Ziel, ZERO = angekommen.
	func _walk(pos: Vector3, goal: Vector3, mind: Dictionary) -> Vector2:
		var path: PackedVector2Array = mind["path"]
		if path.is_empty() or mind.get("path_to") != goal:
			var from := free_cell(_grid, _cell(pos))
			var to := free_cell(_grid, _cell(goal))
			path = _grid.get_point_path(from, to, true)
			mind["path_to"] = goal
		var here := Vector2(pos.x, pos.z)
		while not path.is_empty() and path[0].distance_to(here) < 0.45:
			path.remove_at(0)
		mind["path"] = path
		return Vector2.ZERO if path.is_empty() else (path[0] - here).normalized()

	func _cell(pos: Vector3) -> Vector2i:
		return Vector2i(roundi(pos.x / CELL), roundi(pos.z / CELL)).clamp(_grid.region.position, _grid.region.end - Vector2i.ONE)

	## Begehbare Zellen einer Karte (Figur steht frei).
	static func make_grid(game: Node3D) -> AStarGrid2D:
		var reach := int(Maps.HALF_SIZE / CELL)
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(-reach, -reach, reach * 2 + 1, reach * 2 + 1)
		grid.cell_size = Vector2(CELL, CELL)
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.update()
		var query := PhysicsShapeQueryParameters3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = 1.85
		query.shape = capsule
		query.collision_mask = 1
		var space := game.get_world_3d().direct_space_state
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				query.transform.origin = Vector3(x * CELL, 0.98, z * CELL)
				grid.set_point_solid(Vector2i(x, z), not space.intersect_shape(query, 1).is_empty())
		return grid

	static func free_cell(grid: AStarGrid2D, cell: Vector2i) -> Vector2i:
		for ring in 12:
			var best := Vector2i.MAX
			for x in range(-ring, ring + 1):
				for z in range(-ring, ring + 1):
					var at := cell + Vector2i(x, z)
					if maxi(absi(x), absi(z)) == ring and grid.is_in_boundsv(at) and not grid.is_point_solid(at) \
							and (best == Vector2i.MAX or (at - cell).length_squared() < (best - cell).length_squared()):
						best = at
			if best != Vector2i.MAX:
				return best
		return cell


# --- Bild von oben ---------------------------------------------------------------------------

## Dreiecke senkrecht von oben mit Tiefenpuffer, 12 Punkte je Meter; Häuser zeigen ihr Dach. Der Rahmen ist auf allen
## Bildern 84 m breit, der Zaun lässt sich also vergleichen.
func _draw(map: String) -> void:
	const SCALE := 12.0
	const SPAN := 84.0
	var size := int(SPAN * SCALE)
	var game := GameScene.instantiate()
	add_child(game)
	game._build_map(Maps.IDS.find(map))
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.22, 0.25))
	var depth := PackedFloat32Array()
	depth.resize(size * size)
	depth.fill(-10.0)
	var light := Vector3(-0.35, 0.8, -0.45).normalized()
	for node: MeshInstance3D in game.get_node("World").find_children("*", "MeshInstance3D", true, false):
		var where := node.global_transform
		for surface in node.mesh.get_surface_count():
			var look: Material = node.material_override if node.material_override else node.mesh.surface_get_material(surface)
			var color := Color.GRAY
			if look is StandardMaterial3D:
				color = look.albedo_color
			elif look is ShaderMaterial:
				for key in ["albedo", "base_color", "color"]:
					if look.get_shader_parameter(key) != null:
						color = look.get_shader_parameter(key)
						break
			var arrays := node.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
			for i in range(0, index.size(), 3):
				var a := where * points[index[i]]
				var b := where * points[index[i + 1]]
				var c := where * points[index[i + 2]]
				var normal := (c - a).cross(b - a).normalized()
				if normal.y < 0.02:
					continue
				var shade := color * (0.55 + 0.5 * maxf(0.0, normal.dot(light)))
				var pa := (Vector2(a.x, a.z) + Vector2.ONE * SPAN / 2.0) * SCALE
				var pb := (Vector2(b.x, b.z) + Vector2.ONE * SPAN / 2.0) * SCALE
				var pc := (Vector2(c.x, c.z) + Vector2.ONE * SPAN / 2.0) * SCALE
				var area := (pb - pa).cross(pc - pa)
				if absf(area) < 0.0001:
					continue
				for y in range(maxi(0, floori(minf(pa.y, minf(pb.y, pc.y)))), mini(size, ceili(maxf(pa.y, maxf(pb.y, pc.y))) + 1)):
					for x in range(maxi(0, floori(minf(pa.x, minf(pb.x, pc.x)))), mini(size, ceili(maxf(pa.x, maxf(pb.x, pc.x))) + 1)):
						var p := Vector2(x + 0.5, y + 0.5)
						var u := (p - pa).cross(pc - pa) / area
						var v := (pb - pa).cross(p - pa) / area
						if u < 0.0 or v < 0.0 or u + v > 1.0:
							continue
						var h := a.y + (b.y - a.y) * u + (c.y - a.y) * v
						if h > depth[y * size + x]:
							depth[y * size + x] = h
							image.set_pixel(x, y, shade)
	DirAccess.make_dir_recursive_absolute(CmdLine.get_value("bilder"))
	var file := "%s/%s.png" % [CmdLine.get_value("bilder"), map]
	image.save_png(file)
	print("Bild ", file)
	game.free()
	await get_tree().process_frame
