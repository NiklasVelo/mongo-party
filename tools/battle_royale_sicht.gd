extends Node
## Misst auf der Mongo-Royale-Karte, wie weit man schießen kann (Strahlen zwischen einem Raster
## von Punkten in Augenhöhe, Dächer und Schiffsdeck dazu) und ob alles zu Fuß erreichbar ist:
##   godot --headless --path . res://tools/battle_royale_sicht.tscn [-- --bild DATEI.png]
## Das Bild zeigt je Rasterpunkt, wie viele über 100 m entfernte Punkte er sieht (schwarz keine,
## rot viele). battle_royale_test.gd prüft mit denselben Funktionen die Grenzwerte.

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const GRID := 8.0
## Auge des Schützen und Brust des Ziels über dem Boden
const EYE := 1.6
const CHEST := 1.2
const BINS: Array = [0, 40, 80, 100, 120, 160, 400]
const CELL := 0.5
## Wo der Schütze steht: überall, im Schneegebiet, oben am Schneeberg (25 m um den Gipfel)
const KEYS: Array = ["alle", "schnee", "berg"]


func _ready() -> void:
	var map := BrMap.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, false)
	for i in 3:
		await get_tree().physics_frame
	var space := root.get_world_3d().direct_space_state
	var points := stand_points(map, space)
	var result := measure(map, space, points)
	print("%d Punkte, davon %d im Schnee; Karte: %s" % [points.size(), result["snow_points"], map.stats])
	for key: String in KEYS:
		print("Sichtlinien ab %s (frei / geprüft):" % key)
		for b in BINS.size() - 1:
			var free: int = result[key]["free"][b]
			var total: int = result[key]["total"][b]
			print("  %3d bis %3d m: %6d / %6d = %5.2f %%" % [BINS[b], BINS[b + 1], free, total, 100.0 * free / maxi(1, total)])
		print("  über 100 m: %.2f %%, längste %.0f m von %s nach %s" % [share(result[key], 100), result[key]["longest"],
				result[key]["from"], result[key]["to"]])
	print("Anteil der Punkte mit mindestens einem Ziel über 100 m: %.1f %%" % result["far_points"])
	var reach := reachable(map, space)
	print("Zu Fuß erreichbar: %d von %d freien Feldern" % [reach["reached"], reach["free"]])
	var lost := unreachable_spots(map, reach)
	print("Beute nicht erreichbar: %s" % [lost])
	var args := OS.get_cmdline_user_args()
	if args.has("--bild"):
		_heat_map(map, points, result["counts"]).save_png(args[args.find("--bild") + 1])
	get_tree().quit(0 if lost.is_empty() else 1)


## Wo man stehen kann: Raster auf Land (nicht in einem Hindernis), Flachdächer und Schiffsdeck.
static func stand_points(map: BrMap, space: PhysicsDirectSpaceState3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	var body := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.4
	body.shape = shape
	body.collision_mask = 1
	var area := map.area().grow(-8.0)
	var x := area.position.x
	while x <= area.end.x:
		var z := area.position.y
		while z <= area.end.y:
			var y := map.ground_y(x, z)
			if y > 0.5:
				body.transform.origin = Vector3(x, y + 1.3, z)
				if space.intersect_shape(body, 1).is_empty():
					points.append(Vector3(x, y, z))
			z += GRID
		x += GRID
	for house: Array in map.house_spots:
		if house[3] >= 2:
			for s: Vector2 in [Vector2(0, 0), Vector2(0.4, 0.4), Vector2(-0.4, 0.4)]:
				points.append(house[0] + Vector3(s.x * house[1], house[3] * (BrMap.WALL_H + 0.2), s.y * house[2]))
	points.append(Vector3(80, 2.6, 112))
	return points


## Jeder gegen jeden, gezählt je Gruppe von Schützen (KEYS) und Entfernung (BINS).
static func measure(map: BrMap, space: PhysicsDirectSpaceState3D, points: PackedVector3Array) -> Dictionary:
	var result := { "snow_points": 0, "counts": PackedInt32Array(), "far_points": 0.0 }
	for key: String in KEYS:
		result[key] = { "free": [], "total": [], "longest": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO }
		for b in BINS.size() - 1:
			result[key]["free"].append(0)
			result[key]["total"].append(0)
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	for a in points:
		var snow: bool = map.biome_at(a.x, a.z) == BrMap.Biome.SNOW
		result["snow_points"] += int(snow)
		var keys: Array = ["alle", "schnee"] if snow else ["alle"]
		if Vector2(a.x, a.z).distance_to(BrMap.MOUNTAIN) < 25.0:
			keys.append("berg")
		var far := 0
		query.from = a + Vector3.UP * EYE
		for b in points:
			if a == b:
				continue
			var distance := a.distance_to(b)
			query.to = b + Vector3.UP * CHEST
			var free := space.intersect_ray(query).is_empty()
			var bin := 0
			while distance >= BINS[bin + 1]:
				bin += 1
			far += int(free and distance > 100.0)
			for key: String in keys:
				var r: Dictionary = result[key]
				r["total"][bin] += 1
				if free:
					r["free"][bin] += 1
					if distance > r["longest"]:
						r["longest"] = distance
						r["from"] = a.round()
						r["to"] = b.round()
		result["counts"].append(far)
		result["far_points"] += 100.0 / points.size() * int(far > 0)
	return result


## Anteil (%) freier Sichtlinien, die länger als from m sind (from aus BINS).
static func share(part: Dictionary, from: int) -> float:
	var free := 0
	var total := 0
	for b in range(BINS.find(from), BINS.size() - 1):
		free += part["free"][b]
		total += part["total"][b]
	return 100.0 * free / maxi(1, total)


## Wohin man von der Stadtmitte aus kommt (Raster von CELL m, ohne Springen über Hindernisse).
static func reachable(map: BrMap, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var area := map.area().grow(-8.0)
	var n := roundi(area.size.x / CELL)
	var state := PackedByteArray() # 0 = frei, 1 = belegt, 2 = erreicht
	state.resize(n * n)
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var body := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.2
	body.shape = shape
	body.collision_mask = 1
	var free := 0
	for iz in n:
		for ix in n:
			var p := Vector2(ix, iz) * CELL + area.position
			var y := map.ground_y(p.x, p.y)
			heights[iz * n + ix] = y
			body.transform.origin = Vector3(p.x, y + 1.2, p.y)
			if y < 0.3 or not space.intersect_shape(body, 1).is_empty():
				state[iz * n + ix] = 1
			else:
				free += 1
	var start := roundi((6.0 - area.position.y) / CELL) * n + roundi(-area.position.x / CELL)
	var open: Array[int] = [start]
	state[start] = 2
	var reached := 1
	while not open.is_empty():
		var i: int = open.pop_back()
		for step: int in [-1, 1, -n, n]:
			var k := i + step
			if k < 0 or k >= n * n or state[k] != 0 or (absi(step) == 1 and k / n != i / n):
				continue
			if absf(heights[k] - heights[i]) > CELL: # steiler als 45 Grad
				continue
			state[k] = 2
			reached += 1
			open.append(k)
	return { "state": state, "n": n, "free": free, "reached": reached }


## Beute am Boden, an die man nicht auf 2 m herankommt.
static func unreachable_spots(map: BrMap, reach: Dictionary) -> Array:
	var lost: Array = []
	var n: int = reach["n"]
	var spots := BrLoot.make_spots(map)
	for pos: Vector3 in spots["chests"] + spots["ground"]:
		if pos.y > map.ground_y(pos.x, pos.z) + 1.0:
			continue # oberes Stockwerk, Deck
		var found := false
		var c := Vector2i(((Vector2(pos.x, pos.z) - map.area().grow(-8.0).position) / CELL).round())
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var at := c + Vector2i(dx, dz)
				if at.x >= 0 and at.y >= 0 and at.x < n and at.y < n and reach["state"][at.y * n + at.x] == 2:
					found = true
		if not found:
			lost.append(pos)
	return lost


static func _heat_map(map: BrMap, points: PackedVector3Array, counts: PackedInt32Array) -> Image:
	var image := map.make_image(768)
	for i in points.size():
		var at := Vector2i((Vector2(points[i].x, points[i].z) - map.area().position) / map.area().size * 768.0)
		image.fill_rect(Rect2i(at - Vector2i(6, 6), Vector2i(12, 12)), Color(clampf(counts[i] / 60.0, 0.0, 1.0), 0, 0))
	return image
