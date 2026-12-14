extends Node
## Test der unsichtbaren Wand rund um jede Karte im Verstecken (Hof, Wald, Stadt) ohne Fenster (als Szene, weil das
## Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/verstecken_wand_test.tscn
## Prüft: Wand ohne Mesh, rundum geschlossen, höher als jeder Sprung, und Strahlen von innen nach
## außen (über dem Zaun, in der Ecke, hoch oben) treffen sie. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/verstecken/verstecken.tscn")
const Maps := preload("res://minigames/verstecken/maps.gd")

var _failed := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	for index in Maps.IDS.size():
		var game := GameScene.instantiate()
		add_child(game)
		game._build_map(index)
		for i in 3:
			await get_tree().physics_frame
		_check_map(game, Maps.IDS[index])
		game.free()
	print("verstecken_wand_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check_map(game: Node, map_id: String) -> void:
	var half: float = Maps.HALF_SIZE
	var boundary := game.get_node("World/Boundary") as Node3D
	_check(boundary != null, "Knoten Boundary fehlt")
	if boundary == null:
		return
	_check(boundary.get_child_count() == 4, "vier Wände erwartet")
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for wall in boundary.get_children():
		_check(wall is StaticBody3D, "Wand ist kein StaticBody3D")
		_check(wall.find_children("*", "MeshInstance3D", true, false).is_empty(), "Wand darf kein Mesh haben")
		var box := (wall.get_child(0) as CollisionShape3D).shape as BoxShape3D
		_check(box.size.y >= 20.0, "Wand zu niedrig: %s" % box.size.y)
		var p := (wall as Node3D).position
		min_x = minf(min_x, p.x - box.size.x / 2.0)
		max_x = maxf(max_x, p.x + box.size.x / 2.0)
		min_z = minf(min_z, p.z - box.size.z / 2.0)
		max_z = maxf(max_z, p.z + box.size.z / 2.0)
	_check(min_x < -half and max_x > half and min_z < -half and max_z > half, "Wand deckt den Kartenrand nicht ab")
	# Strahlen von innen nach außen: Seitenmitten, Ecken und mehrere Höhen
	var space := (game as Node3D).get_world_3d().direct_space_state
	var spots: Array[Vector2] = []
	for t in [-0.95, -0.5, 0.0, 0.5, 0.95]:
		for e in [-1.0, 1.0]:
			spots.append(Vector2(t * half, e * (half - 1.0)))
			spots.append(Vector2(e * (half - 1.0), t * half))
	for s in spots:
		var dir := Vector2(s.x, s.y).normalized()
		if absf(s.x) > absf(s.y):
			dir = Vector2(signf(s.x), 0)
		else:
			dir = Vector2(0, signf(s.y))
		for h in [0.5, 3.0, 15.0, 35.0]:
			var from := Vector3(s.x, h, s.y)
			var to := from + Vector3(dir.x, 0, dir.y) * (half + 10.0)
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			var hit := space.intersect_ray(q)
			var is_wall: bool = not hit.is_empty() and (hit["collider"] as Node).get_parent() == boundary
			# Auf niedriger Höhe kann zuerst ein Haus oder der Zaun im Weg sein; dann zählt der Rest nicht.
			if not is_wall and h >= 15.0:
				_check(false, "%s: Strahl bei %s Höhe %s trifft die Wand nicht" % [map_id, s, h])
	# Ein Strahl senkrecht über dem Zaun darf nicht frei durchgehen
	var diag := PhysicsRayQueryParameters3D.create(Vector3(half - 1, 20, half - 1), Vector3(half + 6, 20, half + 6), 1)
	_check(not space.intersect_ray(diag).is_empty(), "%s: Ecke ist offen" % map_id)
