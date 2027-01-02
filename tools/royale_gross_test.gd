extends Node
## Große Insel von Mongo Royale (ab 4 Spielern): Wann sie kommt, ob sie überall gleich ist, ob alles auf begehbarem Boden innerhalb der
## Grenzen liegt, Linie und Fahrplan der U-Bahn, Zone und Namen. Die kleine Insel bleibt dabei, wie sie war.
##   godot --headless --path . res://tools/royale_gross_test.tscn
## Testlauf-Zeit: 600

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrMapBig := preload("res://minigames/battle_royale/br_map_big.gd")
const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const BrMetroView := preload("res://minigames/battle_royale/br_metro_view.gd")
const BrScenery := preload("res://minigames/battle_royale/br_scenery.gd")
const BrMinimap := preload("res://minigames/battle_royale/br_minimap.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrZone := preload("res://minigames/battle_royale/br_zone.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Kollision := preload("res://tools/royale_kollision.gd")
const Sicht := preload("res://tools/battle_royale_sicht.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Line := BrMetro.Line
## Kleine Insel vor dem Umbau (Task 3751): Gelände und Beute. Die Formen prüft royale_optik_test.gd.
const SMALL_SUM := 2923856862
const SMALL_LOOT := "76ddab3dfb496ad8"
## Lauftempo am Boden (PlayerAvatar.SPEED * Rules.RUN_SPEED)
const RUN := 6.5 * Rules.RUN_SPEED

var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_line()
	_test_zone()
	_test_small()
	await _test_big()
	for language: String in ["de", "en"]:
		Languages.apply(language)
		_test_names(language)
		await _test_plates(language)
	Languages.apply(Languages.ORIGINAL)
	await _test_choice()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Linie und Fahrplan ----------------------------------------------------------------------

func _test_line() -> void:
	var small := Line.new()
	_check(small.count == 6 and small.trains == 2 and small.ring == ([0, 1, 2, 3, 4, 5] as Array[int]), "Linie der kleinen Insel geändert")
	var line := Line.new(true)
	_check(line.count == BrPlaces.all(true).size() and line.ring.size() == line.count, "%d Haltestellen" % line.count)
	var seen := {}
	for stop in line.count:
		seen[Line.station(stop)["place"]] = true
		_check((line.at(line.stops[stop])[0] as Vector2).distance_to(Line.station(stop)["at"]) < 0.1, "Haltestelle %d liegt neben der Strecke" % stop)
		_check(line.next(line.next(stop, 1), -1) == stop, "Nachbarn von %d" % stop)
	for place in BrPlaces.all(true):
		_check(seen.has(place["id"]), "keine Haltestelle: " + place["id"])
	# Nirgends kommen sich zwei Stücke der Strecke zu nah (die Tunnel sind bis zu 9 m breit, neben Mittelbahnsteigen 14 m)
	var points: Array = []
	for i in int(line.length / 4.0):
		points.append([i * 4.0, line.at(i * 4.0)[0]])
	var closest := INF
	for a: Array in points:
		for b: Array in points:
			var along := absf(a[0] - b[0])
			if minf(along, line.length - along) > 70.0:
				closest = minf(closest, (a[1] as Vector2).distance_to(b[1]))
	_check(closest > 15.0, "Tunnel nur %.1f m auseinander" % closest)
	# Ein Zug fährt stetig und hält überall; die Wartezeit auf dem Anzeiger stimmt auf die Sekunde
	var held := {}
	var last := line.wagon_transform(3, 0, line.train_at(3, 0.0)["s"])
	var t := 0.0
	var jump := 0.0
	while t < line.period:
		t += 0.1
		var state := line.train_at(3, t)
		var now := line.wagon_transform(3, 0, state["s"])
		jump = maxf(jump, now.origin.distance_to(last.origin))
		last = now
		if state["held"] >= 0.0:
			held[state["stop"]] = true
	_check(held.size() == line.count and jump < Line.SPEED * 0.13, "Zug hält an %d Orten, springt %.1f m" % [held.size(), jump])
	var longest := 0.0
	for stop in line.count:
		for way: int in [1, -1]:
			for start: float in [5.0, 77.0, 190.0]:
				var wait := line.wait_way(way, stop, start)
				longest = maxf(longest, wait)
				var there := range(line.trains).filter(func(train: int) -> bool:
					var state := line.train_at(train, start + wait + 0.05)
					return Line.way_of(train) == way and state["stop"] == stop and state["held"] >= 0.0)
				_check(there.size() == 1, "Anzeiger an %d sagt %.1f s, es steht kein Zug da" % [stop, wait])
	print("U-Bahn klein: %.0f m, Umlauf %.0f s, %d Züge; groß: %.0f m, Umlauf %.0f s, %d Züge, längste Wartezeit %.0f s" % [small.length, small.period, small.trains, line.length,
			line.period, line.trains, longest])
	_check(longest < small.period, "Man wartet länger als auf der kleinen Insel: %.0f s" % longest)


# --- Zone ---------------------------------------------------------------------------------------

func _test_zone() -> void:
	var small := BrZone.new()
	_check(small.circle(0.0)[1] == 182.0 and small.stages.size() == 4, "Zone der kleinen Insel geändert")
	for big: bool in [false, true]:
		var zone := BrZone.new()
		var middle := Vector2.ZERO
		if big:
			middle = BrMapBig.MIDDLE
			zone.use_big(middle)
		var half := 256.0 if big else 128.0
		# Bis zum ersten Schrumpfen: keine Zone, der Startkreis lässt keine Ecke draußen, der erste Kreis ist zunächst geheim
		var begin: float = zone.stages[0][0]
		_check(not zone.is_active(begin - 0.1) and zone.is_active(begin) and zone.dps(begin - 0.1) == 0.0, "Zone ist zu früh da")
		_check(zone.start_radius >= half * sqrt(2.0), "Ecken der Insel liegen beim Start der Zone draußen")
		_check(zone.known_count(0.0) == 1 and zone.known_count(begin - BrZone.WARNING) == 2, "erster Kreis wird falsch verraten")
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		var worst := 0.0
		var slowest := INF
		for i in 400:
			zone.generate(rng, func(p: Vector2) -> bool: return Rect2(middle - Vector2.ONE * half, Vector2.ONE * half * 2.0).has_point(p))
			# Wer bei der Landung am Rand steht und gleich losläuft, kommt vor dem Ende der ersten Stufe an. Umwege: ein Viertel mehr
			var corner := middle + Vector2.from_angle(rng.randf() * TAU) * half * 0.97
			var way: float = corner.distance_to(zone.centers[1]) - float(zone.stages[0][2])
			worst = maxf(worst, way)
			# Der Rand selbst ist nie schneller als ein Läufer
			for s in zone.stages.size():
				var run: float = zone.centers[s].distance_to(zone.centers[s + 1]) + zone.radius_before(s) - float(zone.stages[s][2])
				slowest = minf(slowest, RUN / (run / (zone.stages[s][1] - zone.stages[s][0])))
		var time: float = zone.stages[0][1] - (52.0 if big else 42.0) # Landung bei spätem Absprung
		print("Zone %s: erster Kreis höchstens %.0f m weg = %.0f s zu Fuß, Zeit dafür %.0f s; Rand höchstens %.1f m/s; Ende bei %.0f s" % ["groß" if big else "klein", worst,
				worst * 1.25 / RUN, time, RUN / slowest, zone.stages[-1][1]])
		_check(worst * 1.25 / RUN < time, "Man erreicht den ersten Kreis nicht zu Fuß")
		_check(slowest > 1.25, "Die Zone ist schneller als ein Läufer")


# --- Kleine Insel --------------------------------------------------------------------------------

func _spots_sum(map: BrMap) -> String:
	var lines := PackedStringArray()
	for list: Array in BrLoot.make_spots(map).values():
		for spot: Vector3 in list:
			lines.append("%.3f %.3f %.3f" % [spot.x, spot.y, spot.z])
	return "\n".join(lines).sha256_text().left(16)


func _test_small() -> void:
	var map := BrMap.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, false)
	_check(not map.is_big() and map.area() == Rect2(-128, -128, 256, 256), "Maße der kleinen Insel")
	_check(map.checksum() == SMALL_SUM and _spots_sum(map) == SMALL_LOOT, "Kleine Insel geändert: %d, %s" % [map.checksum(), _spots_sum(map)])
	_check(map.entrances.size() == Line.stairs().size(), "Eingänge der kleinen Insel")
	root.free()


# --- Große Insel ----------------------------------------------------------------------------------

func _test_big() -> void:
	var bare := BrMapBig.new()
	var bare_root := Node3D.new()
	add_child(bare_root)
	bare.build(bare_root, false)
	_check(bare_root.find_children("*", "VisualInstance3D", true, false).is_empty(), "Der Server baut Bilder")
	var lines := Kollision.describe(bare_root)
	var spots := BrLoot.make_spots(bare)
	print("Große Insel ohne Bild: %s" % bare.stats)
	bare_root.free()
	var map := BrMapBig.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, true)
	print("Große Insel mit Bild: %s" % map.stats)
	_check(Kollision.describe(root) == lines and map.checksum() == bare.checksum(), "Server und Client bauen Verschiedenes")
	_check(BrLoot.make_spots(map) == spots, "Plätze der Beute sind nicht überall gleich")
	_check(map.area().size == Vector2(512, 512), "Fläche: %s" % map.area())
	_check(map.stats["meshes"] <= 1600 and map.stats["triangles"] <= 900000, "Große Insel zu teuer: %s" % map.stats)
	for i in 3:
		await get_tree().physics_frame
	var space := root.get_world_3d().direct_space_state
	_test_loot(map, space, spots)
	_test_entrances(map, space)
	# Alles ist zu Fuß zu erreichen: die Beute und die Mitte jedes Ortes
	var reach := Sicht.reachable(map, space)
	_check(reach["reached"] > reach["free"] * 0.985, "nur %d von %d Feldern erreichbar" % [reach["reached"], reach["free"]])
	_check(Sicht.unreachable_spots(map, reach).is_empty(), "Beute nicht erreichbar: %s" % [Sicht.unreachable_spots(map, reach)])
	_test_decoration(map, root)
	_test_empty(map)
	var crops := 0
	for node: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		crops += node.multimesh.instance_count if node.visibility_range_end == 70.0 else 0
	_check(crops > 3000, "Auf den Äckern wachsen nur %d Pflanzen" % crops)
	_test_soil(map, root)
	for place in BrPlaces.all(true):
		_check(map.signs.any(func(s: Array) -> bool: return s[0] == place["id"]), "kein Wahrzeichen: " + place["id"])
		_check(BrMetroView.COLORS.has(place["id"]), "keine Farbe an der Haltestelle: " + place["id"])
	await _test_metro(map, root)
	root.free()


func _test_loot(map: BrMap, space: PhysicsDirectSpaceState3D, spots: Dictionary) -> void:
	_check(spots["chests"].size() == Rules.BIG_CHESTS and spots["ground"].size() == Rules.BIG_GROUND_SPOTS, "%d Kisten, %d Fundstellen" % [spots["chests"].size(), spots["ground"].size()])
	var regions := {}
	for kind: String in spots:
		for pos: Vector3 in spots[kind]:
			_check(map.area().grow(-4.0).has_point(Vector2(pos.x, pos.z)), "%s außerhalb: %s" % [kind, pos])
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.4, pos + Vector3.DOWN * 1.5, 1))
			_check(not hit.is_empty() and absf(hit["position"].y - pos.y) < 0.35, "%s schwebt oder steckt fest: %s" % [kind, pos])
			var free := 0
			for i in 8:
				var side := Vector3.UP + Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * 1.3
				free += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + side, 1)).is_empty())
			_check(free >= 2, "%s eingemauert: %s" % [kind, pos])
			for place in BrPlaces.all(true):
				if (place["at"] as Vector2).distance_to(Vector2(pos.x, pos.z)) < (84.0 if place["id"] == "volcano" else 55.0):
					regions[place["id"]] = int(regions.get(place["id"], 0)) + 1
	for place in BrPlaces.all(true): # überall gibt es etwas zu holen
		_check(int(regions.get(place["id"], 0)) >= 8, "%s: nur %d Fundstellen" % [place["id"], int(regions.get(place["id"], 0))])
	print("Beute im Umkreis von 55 m (Vulkan 84): %s" % regions)


## Vor und über jeder Treppe ist Platz, und sie führt bis auf den Bahnsteig.
func _test_entrances(map: BrMap, space: PhysicsDirectSpaceState3D) -> void:
	_check(map.entrances.size() == Line.stairs(true).size(), "%d Eingänge" % map.entrances.size())
	for entry: Array in map.entrances:
		var area := Line.entrance(entry[0])
		var level: float = entry[1]
		var blocked: Array = []
		for ix in 6:
			for iz in 6:
				var p := area.position + area.size * Vector2((ix + 0.5) / 6.0, (iz + 0.5) / 6.0)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, level + 4.5, p.y), Vector3(p.x, level + 0.35, p.y), 1))
				if not hit.is_empty():
					blocked.append(p)
		_check(blocked.is_empty(), "Eingang bei %s verstellt: %s" % [Line.station(entry[0][0])["place"], blocked.slice(0, 3)])
		_check(level > 0.6, "Eingang bei %s liegt im Wasser: %.1f" % [Line.station(entry[0][0])["place"], level])
		# Nach oben heraus geht es eben weiter
		var out := Line.place(entry[0][0], entry[0][1], entry[0][4] + entry[0][2] * 4.0)
		_check(absf(map.ground_y(out.x, out.y) - level) < 1.2, "Stufe vor dem Eingang bei %s" % Line.station(entry[0][0])["place"])


## Keine leeren Flächen: Kein Fleck Land ist weiter als 26 m von Haus, Baum, Fels oder Deckung entfernt, und nach höchstens 75 m kommt Beute.
func _test_empty(map: BrMap) -> void:
	var spots := BrLoot.make_spots(map)
	var bare: Array = []
	var poor: Array = []
	for iz in 48:
		for ix in 48:
			var p := map.area().position + Vector2(ix + 0.8, iz + 0.8) * 10.4
			if map.ground_y(p.x, p.y) < 0.8 or BrMapBig.FIELDS.any(func(f: Array) -> bool: return (f[0] as Rect2).grow(6.0).has_point(p)):
				continue
			if not map._footprints.any(func(rect: Rect2) -> bool: return rect.grow(26.0).has_point(p)):
				bare.append(p.round())
			if not (spots["chests"] + spots["ground"]).any(func(s: Vector3) -> bool: return Vector2(s.x, s.z).distance_to(p) < 75.0):
				poor.append(p.round())
	_check(bare.is_empty(), "Leere Flächen bei %s" % [bare.slice(0, 8)])
	_check(poor.is_empty(), "Nichts zu holen bei %s" % [poor.slice(0, 8)])


## Wie in royale_optik_test.gd: Was zwischen Knie und Kopf zu sehen ist, sitzt an etwas Festem.
func _test_decoration(map: BrMap, root: Node3D) -> void:
	var space := root.get_world_3d().direct_space_state
	var probe := SphereShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.collision_mask = 1
	var loose := {}
	var tested := 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if node.material_override != BrScenery.Mesher.material() or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for i in range(0, verts.size(), 3):
			var middle: Vector3 = (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			if not map.area().grow(-2.0).has_point(Vector2(middle.x, middle.z)) or (middle.x > -126.0 and middle.z > -126.0):
				continue # die alte Insel prüft royale_optik_test.gd
			var over := middle.y - map.ground_y(middle.x, middle.z)
			if over < 0.5 or over > 6.5 or roundi(kinds[i].x) == BrScenery.Kind.LEAF:
				continue # höher kommt außer in den Hochhäusern niemand
			tested += 1
			probe.radius = 1.1 if roundi(kinds[i].x) == BrScenery.Kind.BARK else 0.45
			query.transform.origin = middle
			if not space.intersect_shape(query, 1).is_empty():
				continue
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(middle, middle + Vector3.DOWN * 20.0, 1))
			var free: float = middle.y - down["position"].y if not down.is_empty() else 0.0
			var edge := maxf(verts[i].distance_to(verts[i + 1]), maxf(verts[i + 1].distance_to(verts[i + 2]), verts[i].distance_to(verts[i + 2])))
			var thin := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).length() / maxf(edge, 0.001)
			if free < 2.1 and thin > 0.17:
				loose[Vector3i(middle / 12.0)] = [middle.snapped(Vector3.ONE * 0.1), snappedf(free, 0.1), roundi(kinds[i].x)]
	_check(tested > 20000, "nur %d Flächen geprüft" % tested)
	_check(loose.is_empty(), "Zierde ohne etwas Festes dahinter an %d Stellen: %s" % [loose.size(), loose.values().slice(0, 60)])


## Unter jedem Acker liegt auch Ackerboden (UV2.x im Netz des Bodens), sonst stünde das Getreide im Gras.
func _test_soil(map: BrMap, root: Node3D) -> void:
	var points := 0
	var bare := 0
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if node.material_override != map.ground_material:
			continue
		var arrays := node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			if BrMapBig.FIELDS.any(func(field: Array) -> bool: return (field[0] as Rect2).has_point(Vector2(verts[i].x, verts[i].z))):
				points += 1
				bare += int(arrays[Mesh.ARRAY_TEX_UV2][i].x < 0.5)
	_check(points > 400 and bare == 0, "%d von %d Ecken der Äcker ohne Ackerboden" % [bare, points])


## Treppen, Hallen und Anzeiger der neuen Haltestellen
func _test_metro(map: BrMap, root: Node3D) -> void:
	var world := Node3D.new()
	add_child(world)
	var metro := BrMetro.new()
	world.add_child(metro)
	metro.setup(map)
	_check(metro.frames.size() == Line.BIG_TRAINS * Line.WAGONS and metro.frame_of(metro.to_net(metro.frames[17].origin, 17)) == 17, "%d Wagen" % metro.frames.size())
	for i in 3:
		await get_tree().physics_frame
	var space := metro.get_world_3d().direct_space_state
	for i in metro.stairs.size():
		var stair: Array = metro.stairs[i]
		var last := INF
		var steepest := 0.0
		for k in 27: # von oben bis auf den Bahnsteig
			var v: float = lerpf(stair[4] + stair[2] * 1.0, stair[3] - stair[2] * 1.0, k / 26.0)
			var p := Line.place(stair[0], stair[1], v)
			var under: bool = (v - stair[4]) * stair[2] < -Line.HOLE_LONG + 0.5
			var from := Vector3(p.x, Line.CEILING - 0.1 if under else metro.levels[i] + 2.5, p.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 14.0, 1))
			var y: float = hit["position"].y if not hit.is_empty() else -99.0
			if last < INF:
				steepest = maxf(steepest, absf(last - y) / 0.54)
			last = y
		_check(absf(last - Line.PLATFORM) < 0.05 and steepest < 1.05, "Treppe %d (%s): endet bei %.2f, Steigung %.2f" % [i, Line.station(stair[0])["place"], last, steepest])
	# Die Decken der Hallen und Tunnel bleiben überall unter dem Gelände
	for stop in metro.line.count:
		for u: float in [-8.0, 0.0, 8.0]:
			for v: float in [-17.0, -8.0, 0.0, 8.0, 17.0]:
				var p := Line.place(stop, u, v)
				_check(map.ground_y(p.x, p.y) > Line.CEILING + 0.9, "Halle %s schaut aus dem Boden" % Line.station(stop)["place"])
	for rings: Array in metro.tunnels:
		for ring: Array in rings:
			_check(map.ground_y(ring[1].x, ring[1].y) > Line.TUNNEL_TOP + 0.8, "Tunnel schaut bei %s aus dem Boden" % ring[1])
	var start := Time.get_ticks_usec()
	for i in 60:
		metro.step(1.0 / 60.0, i / 60.0, null, null, -1)
	print("U-Bahn groß: %.2f ms je Schritt" % ((Time.get_ticks_usec() - start) / 60000.0))
	var view := BrMetroView.new()
	world.add_child(view)
	view.setup(metro, root, map)
	for stop in range(Line.STATIONS.size(), metro.line.count):
		metro._place(12.0)
		metro.time = 12.0
		var eye := Line.place(stop, 5.0 if Line.station(stop)["kind"] == Line.Kind.SIDE else 2.4, 2.0)
		var at := Vector3(eye.x, Line.PLATFORM + 1.6, eye.y)
		view._board_wait = 0.0
		view.update(0.5, at, -1)
		_check(view._halls[stop].visible and view._halls.filter(func(hall: Node3D) -> bool: return hall.visible).size() <= 4, "Halle %d nicht zu sehen oder zu viele" % stop)
		var read := 0
		for entry: Array in view._boards:
			if entry[0] != stop or not entry[2].is_visible_in_tree():
				continue
			read += 1
			var goals: PackedStringArray = entry[2].text.split("\n")
			var waits: PackedStringArray = entry[3].text.split("\n")
			for k in entry[1].size():
				var way := Line.way_of(entry[1][k])
				_check(goals[k] == Loc.t(view._places[Line.station(metro.line.next(stop, way))["place"]]), "Anzeiger %d nennt %s" % [stop, goals[k]])
				_check(waits[k] == BrMetroView.wait_text(metro.line.wait_way(way, stop, 12.0)), "Anzeiger %d: %s" % [stop, waits[k]])
		_check(read > 0, "kein Anzeiger zu lesen an %s" % Line.station(stop)["place"])
	_check(view._heads.size() == 2, "%d Scheinwerfer im Shader" % view._heads.size())
	world.free()


# --- Namen und Karte ---------------------------------------------------------------------------------

func _test_names(language: String) -> void:
	var seen := {}
	for place in BrPlaces.all(true):
		var text := Loc.t(place["name"])
		_check(text != "" and not seen.has(text), "%s: Ort %s ohne eigenen Namen" % [language, place["id"]])
		seen[text] = true
		_check(language == "de" or text != place["name"], "%s: Ort %s ist nicht übersetzt" % [language, place["id"]])
		var words := text.replace("-", " ").split(" ", false)
		_check(words.size() >= 2 and Array(words).all(func(w: String) -> bool: return w[0].to_lower() == words[0][0].to_lower()), "%s: „%s“ ist kein Stabreim" % [language, text])
	var holder := Node3D.new()
	add_child(holder)
	var scenery := BrScenery.new(null, holder)
	for place in BrPlaces.MORE_PLACES:
		scenery.landmark(place["id"], Vector3.ZERO, 3.0, 0.0)
	for sign: Array in scenery._signs:
		scenery._label(sign)
		var label: Label3D = holder.get_child(-1)
		_check(label.pixel_size * 96.0 >= float(sign[3]) * 0.55, "%s: „%s“ auf der Tafel winzig" % [language, label.text])
	holder.free()


func _test_plates(language: String) -> void:
	var minimap := BrMinimap.new()
	minimap.area = Rect2(BrMapBig.MIDDLE - Vector2(256, 256), Vector2(512, 512))
	minimap.places = BrPlaces.all(true)
	add_child(minimap)
	minimap.set_process(false)
	await get_tree().process_frame
	minimap.big = true
	_check(minimap._to_map(BrMapBig.MIDDLE).is_equal_approx(Vector2.ONE * BrMinimap.BIG_SIZE / 2.0) and minimap._to_map(Vector2(128, -384)).is_equal_approx(Vector2(BrMinimap.BIG_SIZE, 0)),
			"Karte zeigt nicht die ganze Insel")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var board := Rect2(Vector2.ZERO, Vector2.ONE * BrMinimap.BIG_SIZE)
	var bad := { "Überlappungen": 0, "ragen hinaus": 0, "weit weg": 0, "verdecken den Pfeil": 0 }
	var strange := 0 # näher an einem anderen Ort als am eigenen
	for font_size in range(BrPlaces.FONT_SIZE, BrPlaces.FONT_MAX_BIG + 1):
		for round_index in 12:
			var spot := func() -> Vector2: return BrMapBig.MIDDLE + Vector2(rng.randf_range(-240, 240), rng.randf_range(-240, 240))
			var own: Vector2 = spot.call()
			minimap.show_own = true
			minimap.own_pos = Vector3(own.x, 0, own.y)
			minimap.zone = [spot.call(), rng.randf_range(0, 250)]
			minimap.next = [spot.call(), rng.randf_range(0, 140)]
			minimap.route = [spot.call(), spot.call()] if round_index % 2 else []
			var plates := minimap.place_plates(font_size)
			_check(plates.size() == 16, "%d Schilder" % plates.size())
			for i in plates.size():
				var rect: Rect2 = plates[i]["rect"]
				bad["ragen hinaus"] += int(not board.encloses(rect))
				bad["weit weg"] += int(rect.get_center().distance_to(minimap._to_map(minimap.places[i]["at"])) > 110.0)
				var far := func(place: Dictionary) -> float: return rect.get_center().distance_to(minimap._to_map(place["at"]))
				var home: float = far.call(minimap.places[i])
				strange += int(minimap.places.any(func(place: Dictionary) -> bool: return far.call(place) < home - 1.0))
				bad["verdecken den Pfeil"] += int(rect.has_point(minimap._to_map(own)))
				for k in i:
					bad["Überlappungen"] += int(rect.intersects(plates[k]["rect"]))
	bad["verdecken den Pfeil"] = maxi(0, bad["verdecken den Pfeil"] - 1) # bei 16 Schildern ist einmal in 48 Lagen ringsum kein Platz
	_check(strange <= 5, "%s: %d Ortsnamen stehen näher an einem fremden Ort als am eigenen" % [language, strange]) # von 768
	_check(bad.values().all(func(n: int) -> bool: return n == 0), "%s: Ortsnamen auf der Karte: %s" % [language, bad])
	minimap.free()


# --- Wann kommt welche Insel? ---------------------------------------------------------------------------

func _test_choice() -> void:
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false)
	CmdLine.get_args()["minigame"] = "battle_royale"
	CmdLine.get_args()["mode"] = "solo"
	CmdLine.get_args()["mutation"] = "aus"
	for count: int in [3, 4]:
		NetworkManager.mode = NetworkManager.Mode.HOST
		NetworkManager.players.clear()
		for id in range(1, count + 1):
			NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
		GameManager._start_round()
		for i in 300:
			await get_tree().process_frame
			if is_instance_valid(GameManager.minigame) and GameManager.minigame.has_node("Finale"):
				break
		var game: Minigame = GameManager.minigame
		var big := count == 4
		_check(game._map.is_big() == big, "%d Spieler: falsche Insel" % count)
		_check(game._zone.start_radius == (363.0 if big else 182.0) and game._metro.line.trains == (6 if big else 2), "%d Spieler: Zone oder Züge passen nicht" % count)
		_check(game._minimap.area == game._map.area() and game._minimap.places.size() == (16 if big else 6), "%d Spieler: Karte passt nicht" % count)
		_check(game._loot.chests.size() - game._loot._ride_list().size() == (Rules.BIG_CHESTS if big else Rules.CHESTS), "%d Spieler: %d Kisten" % [count, game._loot.chests.size()])
		# Flugroute ganz über der Insel, von Küste zu Küste
		var from := Vector2(game._route_from.x, game._route_from.z)
		var to := Vector2(game._route_to.x, game._route_to.z)
		_check(game._map.area().has_point(from) and game._map.area().has_point(to) and from.distance_to(to) > game._map.half * 1.5, "Route: %s bis %s" % [from, to])
		print("%d Spieler: Flug %.0f m in %.0f s, Schluss spätestens nach %.0f s" % [count, from.distance_to(to), game._flight_time, game._time_limit])
		GameManager._set_phase(GameManager.Phase.PLAYING)
		# Wer geht oder dazukommt, ändert nichts mehr
		NetworkManager.players.erase(count)
		game.on_player_left(count)
		NetworkManager.players[20] = { "name": "Neu", "color": 3, "ready": true, "order": 20, "cosmetics": {} }
		game._process(0.016)
		_check(game._map.is_big() == big and game.players.size() == count and game._minimap.area == game._map.area(), "Insel wechselt mitten in der Runde")
		_check(game._time_limit + game.END_DELAY + game.FINALE_TIME + 5.0 < game.info.max_duration, "Schlussbild passt nicht in max_duration")
		GameManager._on_disconnected("")
		NetworkManager.mode = NetworkManager.Mode.OFFLINE
		await get_tree().process_frame
