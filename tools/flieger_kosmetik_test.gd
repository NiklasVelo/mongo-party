extends Node
## Test der Flugzeuge (Kosmetik am Platz "plane") ohne Fenster, als Szene wegen der Autoloads:
##   godot --headless --path . res://tools/flieger_kosmetik_test.tscn
## Jedes Modell ist nur Optik: Trefferzonen, MGs, Pilot und Propellerrahmen bleiben gleich,
## Unbekanntes wird zum Standard-Doppeldecker, das Kosmetik-Fenster zeigt und probiert Flugzeuge.
## Kein Modell gibt einen Vorteil: alle haben dieselbe Trefferform, sind von außen ähnlich gut zu
## sehen wie der Standard-Doppeldecker (und das Sichtbare ist auch zu treffen) und verdecken im
## Cockpit ähnlich viel.
## Endet mit 0 (alles gut) oder 1.

const Biplane := preload("res://minigames/flieger/biplane.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	_test_registry()
	_test_models()
	_test_player()
	_test_same_hit_shape()
	await _test_fair_looks()
	await _test_wardrobe()
	_test_thumbs()
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _planes() -> Array:
	return CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == Cosmetic.PLANE_SLOT)


## Kennungen stehen in Speicherständen: nie umbenennen.
func _test_registry() -> void:
	var ids := _planes().map(func(c: Cosmetic) -> String: return c.id)
	for id: String in ["flieger_rennflieger", "flieger_dreidecker", "flieger_wasserflugzeug", "flieger_duesenflieger",
			"flieger_papierflieger", "flieger_bruchpilot", "flieger_vierdecker", "flieger_zwoelfdecker"]:
		_check(ids.has(id), "Flugzeug %s fehlt" % id)
	# Vierdecker (episch) und Zwölfdecker (legendär) gibt es nur im Shop (Task 2623)
	for want: Array in [["flieger_vierdecker", "epic"], ["flieger_zwoelfdecker", "legendary"]]:
		var c: Cosmetic = CosmeticRegistry.get_cosmetic(want[0])
		if c == null:
			continue
		_check(c.rarity == want[1], "%s ist nicht %s" % want)
		_check(c.source == "shop" and c.unlock_type == "shop" and c.price > 0, want[0] + " gibt es nicht nur im Shop")
	_check(_tower_height("flieger_zwoelfdecker") > 7.0 and _tower_height("flieger_vierdecker") < 2.2,
			"Zwölfdecker nicht turmhoch oder Vierdecker zu hoch")
	_check(_planes().any(func(c: Cosmetic) -> bool: return c.unlock_type == "start"), "kein Flugzeug von Anfang an")
	_check(Cosmetic.SLOT_NAMES.has(Cosmetic.PLANE_SLOT) and Cosmetic.SLOTS.has(Cosmetic.PLANE_SLOT), "Platz der Flugzeuge fehlt")
	var both := { "hair": "partyhut", "kart": "auto_badewanne", "plane": "flieger_dreidecker" }
	_check(CosmeticRegistry.sanitize(both) == both, "Hut, Auto und Flugzeug zusammen abgelehnt")
	_check(CosmeticRegistry.sanitize({ "plane": "auto_badewanne", "kart": "flieger_dreidecker" }).is_empty(),
			"Auto als Flugzeug oder Flugzeug als Auto angenommen")
	_check(CosmeticRegistry.sanitize({ "plane": "flieger_gibtsnicht", "hair": "partyhut" }) == { "hair": "partyhut" },
			"unbekanntes Flugzeug angenommen")
	# Alter Spielstand ohne Flugzeug: fliegt den Standard-Doppeldecker
	var data := CosmeticStats.normalize({ "equipped": { "hair": "partyhut" } })
	_check(not data["equipped"].has(Cosmetic.PLANE_SLOT), "alter Spielstand fliegt nicht den Doppeldecker")


## Höchster Punkt eines Flugzeugmodells (y über der Rumpfmitte).
func _tower_height(id: String) -> float:
	var plane := Biplane.new()
	add_child(plane)
	plane.build(0, Color.RED)
	plane.set_cosmetics({ "plane": id })
	var top := -INF
	for mesh: MeshInstance3D in plane._frame.find_children("*", "MeshInstance3D", true, false):
		var to_plane := plane.global_transform.affine_inverse() * mesh.global_transform
		for v in mesh.mesh.get_faces():
			top = maxf(top, (to_plane * v).y)
	plane.free()
	return top


## Trefferzonen als Liste [Teil, Lage, Größe], unabhängig vom Modell.
func _hitboxes(plane: Biplane) -> Array:
	var result := []
	for body in plane.find_children("*", "StaticBody3D", true, false):
		var shape: BoxShape3D = (body.get_child(0) as CollisionShape3D).shape
		result.append([body.get_meta("part"), body.get_meta("plane_id"), body.transform, shape.size, body.get_parent() == plane])
	return result


func _test_models() -> void:
	_check(_planes().size() >= 4, "zu wenige Flugzeuge")
	var plane := Biplane.new()
	add_child(plane)
	plane.build(0, Color.RED)
	var hitboxes := _hitboxes(plane)
	var seat := plane.character.transform
	var standard_meshes := plane._frame.get_child_count()
	_check(hitboxes.size() == 6, "Standard-Doppeldecker hat nicht 6 Trefferzonen")
	_check(plane.model == "" and plane._prop.position == Biplane.PROP_POS, "Standard-Propeller falsch")
	for cosmetic: Cosmetic in _planes():
		plane.set_cosmetics({ "hair": "partyhut", "plane": cosmetic.id })
		plane.spin_propeller(1.0 / 60.0, 0.5)
		_check(plane.model == cosmetic.id, cosmetic.id + " wird nicht gezeigt")
		_check(plane._frame.find_children("*", "MeshInstance3D", true, false).size() >= 2, cosmetic.id + " hat kein Modell")
		_check(_hitboxes(plane) == hitboxes, cosmetic.id + " ändert die Trefferzonen")
		_check(plane._frame.find_children("*", "CollisionObject3D", true, false).is_empty(), cosmetic.id + " kollidiert")
		_check(plane.character.transform == seat, cosmetic.id + " verschiebt den Piloten")
		_check(Biplane.PROP_BOX.grow(0.001).has_point(plane._prop.position), cosmetic.id + ": Propeller außerhalb des Rahmens")
		var size: Vector2 = (plane._prop.mesh as QuadMesh).size
		_check(size.x >= Biplane.PROP_SIZE_RANGE.x and size.x <= Biplane.PROP_SIZE_RANGE.y, cosmetic.id + ": Propeller zu groß oder zu klein")
		# Die Lackfarbe gilt: Teile mit "spieler" sind rot
		_check(_has_color(plane._frame, Color.RED), cosmetic.id + " hat nichts in der Spielerfarbe")
	# Unbekanntes, Unsinn und gar nichts: immer der Standard-Doppeldecker
	for ids: Dictionary in [{ "plane": "flieger_gibtsnicht" }, { "plane": "partyhut" }, { "plane": "auto_rakete" }, { "plane": 5 }, {}]:
		plane.set_cosmetics({ "plane": "flieger_dreidecker" })
		plane.set_cosmetics(ids)
		_check(plane.model == "" and plane._frame.get_child_count() == standard_meshes, "kein Doppeldecker bei %s" % ids)
		_check(plane._prop.position == Biplane.PROP_POS and is_equal_approx((plane._prop.mesh as QuadMesh).size.x, Biplane.PROP_SIZE),
				"Propeller nicht zurückgesetzt bei %s" % ids)
	_check(_hitboxes(plane) == hitboxes, "Trefferzonen nach dem Wechsel anders")
	# Abgeschossen: Trefferzonen aus, auch mit Kosmetik
	plane.set_cosmetics({ "plane": "flieger_wasserflugzeug" })
	plane.set_hitboxes(false)
	_check(plane.find_children("*", "StaticBody3D", true, false).all(func(b: StaticBody3D) -> bool: return b.collision_layer == 0),
			"Trefferzonen bleiben nach dem Abschuss an")
	plane.free()


func _has_color(root: Node, color: Color) -> bool:
	var wanted := color.srgb_to_linear()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var arrays := mesh.mesh.surface_get_arrays(0)
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		if colors is PackedColorArray and (colors as PackedColorArray).has(wanted):
			return true
	return false


## Alle Flieger-Skins haben dieselbe Trefferform: frisch für einen Spieler gebaut, Zone für Zone
## gleich wie beim Standard-Doppeldecker, und das Modell selbst hat keine Kollision.
func _test_same_hit_shape() -> void:
	var standard := Biplane.new()
	add_child(standard)
	standard.build(0, Color.RED)
	var reference := _hitboxes(standard)
	standard.free()
	for cosmetic: Cosmetic in _planes():
		NetworkManager.players[8] = { "name": "S8", "color": 2, "ready": true, "order": 8, "cosmetics": { "plane": cosmetic.id } }
		var plane := Biplane.new()
		add_child(plane)
		plane.build(8, Color.BLUE)
		_check(plane.model == cosmetic.id, cosmetic.id + " wird beim Spieler nicht gezeigt")
		var shape := _hitboxes(plane).map(func(h: Array) -> Array: return [h[0], h[2], h[3], h[4]])
		_check(shape == reference.map(func(h: Array) -> Array: return [h[0], h[2], h[3], h[4]]),
				cosmetic.id + " hat eine andere Trefferform als der Standard-Doppeldecker")
		_check(plane._frame.find_children("*", "CollisionObject3D", true, false).is_empty(), cosmetic.id + " leitet Treffer aus dem Modell ab")
		plane.free()
	NetworkManager.players.erase(8)


## Ebene für die Strahlen gegen das sichtbare Modell (nur in diesem Test)
const LOOK_LAYER := 1 << 12
## Blickrichtungen von außen: von hinten, von vorn, Seite, oben, unten und schräg
const LOOK_DIRS: Array[Vector3] = [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 1, 0),
		Vector3(0.667, -0.333, 0.667), Vector3(-0.64, 0.42, -0.64)]
## Von außen: Sichtfläche mindestens so viel wie beim Standard-Doppeldecker aus derselben Richtung,
## und höchstens so viel davon darf neben den Trefferzonen liegen (dort ginge ein gezielter Schuss vorbei)
const MIN_SILHOUETTE := 0.45
const MAX_SILHOUETTE_MISS := 0.45
## Cockpit: das Modell verdeckt vom Blickfeld (ganz, obere Hälfte und Mitte) mindestens so viel wie der
## Standard. Eindecker brauchen dafür etwas über dem Kopf (Rennflieger, Düsenflieger: Kanzelrahmen).
const MIN_COCKPIT := 0.75
## Absichtlich turmhohe Flugzeuge (Zwölfdecker, Task 2623): Trefferzonen wie alle, die Decks über der
## normalen Höchstgrenze (y 2.2, wie in kosmetik_pruefen.py) liegen gewollt außerhalb und zählen nicht als
## „neben den Trefferzonen“. Alles darunter muss die Regel wie jedes andere Flugzeug erfüllen.
const TALL_PLANES: Array[String] = ["flieger_zwoelfdecker"]
const NORMAL_TOP := 2.2


## Kein Modell ist schwerer zu sehen, zu treffen oder sieht aus dem Cockpit mehr (Task 2312, Papierflieger).
func _test_fair_looks() -> void:
	var plane := Biplane.new()
	add_child(plane)
	plane.build(0, Color.RED)
	var reference := await _measure_looks(plane)
	for cosmetic: Cosmetic in _planes():
		plane.set_cosmetics({ "plane": cosmetic.id })
		var looks := await _measure_looks(plane, NORMAL_TOP if TALL_PLANES.has(cosmetic.id) else INF)
		for i in LOOK_DIRS.size():
			var area: float = looks["areas"][i]
			_check(area >= MIN_SILHOUETTE * reference["areas"][i],
					"%s ist aus Richtung %s schwerer zu sehen (%.1f statt %.1f m²)" % [cosmetic.id, LOOK_DIRS[i], area, reference["areas"][i]])
			_check(looks["misses"][i] <= MAX_SILHOUETTE_MISS * area,
					"%s: aus Richtung %s liegt zu viel Sichtbares neben den Trefferzonen (%.1f von %.1f m²)" % [cosmetic.id, LOOK_DIRS[i], looks["misses"][i], area])
		for key: String in ["cockpit", "cockpit_top", "cockpit_center"]:
			_check(looks[key] >= MIN_COCKPIT * reference[key],
					"%s: aus dem Cockpit freiere Sicht (%s %.0f %% statt %.0f %% verdeckt)" % [cosmetic.id, key, looks[key] * 100, reference[key] * 100])
		if not OS.get_environment("FLIEGER_MESSWERTE").is_empty():
			_print_looks(cosmetic.id, looks)
	if not OS.get_environment("FLIEGER_MESSWERTE").is_empty():
		_print_looks("Standard-Doppeldecker", reference)
	plane.free()


## Messwerte zum Abstimmen neuer Modelle: FLIEGER_MESSWERTE=1 godot --headless --path . res://tools/flieger_kosmetik_test.tscn
func _print_looks(id: String, looks: Dictionary) -> void:
	print("%-24s Cockpit verdeckt: ganz %4.1f %%, oben %4.1f %%, unten %4.1f %%, Mitte %4.1f %%" % [id, looks["cockpit"] * 100,
			looks["cockpit_top"] * 100, looks["cockpit_bottom"] * 100, looks["cockpit_center"] * 100])


## Misst das sichtbare Modell (_frame) gegen die Trefferzonen per Strahlen: Sichtfläche je Richtung,
## Sichtfläche ohne Trefferzone dahinter, Anteil des Cockpit-Blickfelds (75°, 16:9), den das Modell verdeckt
## (ganz, obere und untere Hälfte, Mitte).
## Sichtbares über miss_top (y in Flugzeugkoordinaten) zählt nicht als daneben (nur TALL_PLANES).
func _measure_looks(plane: Biplane, miss_top := INF) -> Dictionary:
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in plane._frame.find_children("*", "MeshInstance3D", true, false):
		var to_plane := plane.global_transform.affine_inverse() * mesh.global_transform
		for v in mesh.mesh.get_faces():
			faces.append(to_plane * v)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_layer = LOOK_LAYER
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	plane.add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := plane.get_world_3d().direct_space_state
	var result := { "areas": [], "misses": [] }
	var step := 0.1
	for dir: Vector3 in LOOK_DIRS:
		dir = dir.normalized()
		var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.FORWARD).normalized()
		var v := dir.cross(u).normalized()
		var area := 0.0
		var miss := 0.0
		for i in range(-50, 51):
			for j in range(-30, 31):
				var p := plane.global_transform * (u * i * step + v * j * step)
				var from := p - plane.global_basis * dir * 10.0
				var to := p + plane.global_basis * dir * 10.0
				var seen := _ray_hit(space, from, to, LOOK_LAYER)
				if not seen.is_empty():
					area += step * step
					var high: bool = (plane.global_transform.affine_inverse() * (seen["position"] as Vector3)).y > miss_top
					if not high and not _ray(space, from, to, Biplane.HITBOX_LAYER):
						miss += step * step
		result["areas"].append(area)
		result["misses"].append(miss)
	var all := 0
	var blocked := 0
	var top := 0
	var top_blocked := 0
	var center := 0
	var center_blocked := 0
	var half := tan(deg_to_rad(75.0) / 2.0)
	for i in range(-48, 49):
		for j in range(-27, 28):
			var dir := Vector3(half * 16.0 / 9.0 * i / 48.0, half * j / 27.0, -1.0).normalized()
			var hit := _ray(space, plane.global_transform * Biplane.EYE, plane.global_transform * (Biplane.EYE + dir * 12.0), LOOK_LAYER)
			all += 1
			blocked += int(hit)
			if j >= 0:
				top += 1
				top_blocked += int(hit)
			if absi(i) <= 16 and absi(j) <= 14:
				center += 1
				center_blocked += int(hit)
	result["cockpit"] = float(blocked) / all
	# Obere Hälfte (über dem Horizont): dort verdeckt beim Doppeldecker die obere Fläche
	result["cockpit_top"] = float(top_blocked) / top
	result["cockpit_bottom"] = float(blocked - top_blocked) / (all - top)
	result["cockpit_center"] = float(center_blocked) / center
	body.free()
	return result


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int) -> bool:
	return not _ray_hit(space, from, to, mask).is_empty()


func _ray_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.hit_back_faces = true
	return space.intersect_ray(query)


## Das Flugzeug eines Spielers, auch wenn es sich ändert.
func _test_player() -> void:
	NetworkManager.players[7] = { "name": "S7", "color": 1, "ready": true, "order": 7,
			"cosmetics": { "plane": "flieger_duesenflieger", "kart": "auto_haifisch", "hair": "partyhut" } }
	var plane := Biplane.new()
	add_child(plane)
	plane.build(7, Color.RED)
	_check(plane.model == "flieger_duesenflieger", "Flugzeug des Spielers fehlt")
	_check(plane.plane_id == 7 and _hitboxes(plane).all(func(h: Array) -> bool: return h[1] == 7), "Trefferzonen gehören nicht dem Spieler")
	NetworkManager.players[7]["cosmetics"] = { "plane": "flieger_dreidecker" }
	NetworkManager.players_changed.emit()
	_check(plane.model == "flieger_dreidecker", "Wechsel des Flugzeugs kommt nicht an")
	NetworkManager.players[7]["cosmetics"] = { "plane": "flieger_gibtsnicht" }
	NetworkManager.players_changed.emit()
	_check(plane.model == "", "unbekanntes Flugzeug eines Spielers")
	NetworkManager.players.erase(7)
	NetworkManager.players_changed.emit()
	plane.free()


## Kosmetik-Fenster: Flugzeuge haben einen eigenen Platz und lassen sich anprobieren.
func _test_wardrobe() -> void:
	var wardrobe := Wardrobe.new()
	add_child(wardrobe)
	await get_tree().process_frame
	wardrobe._show_slot(Cosmetic.PLANE_SLOT)
	_check(wardrobe._list.find_children("*", "Button", true, false).size() == _planes().size() + 1, "Karten der Flugzeuge fehlen")
	_check(wardrobe._plane.visible and not wardrobe._character.visible and not wardrobe._kart.visible, "Figur sitzt nicht im Flieger")
	var labels := wardrobe._list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check(labels.has("Doppeldecker"), "Karte des Standard-Doppeldeckers fehlt")
	var locked := _planes().filter(func(c: Cosmetic) -> bool: return not CosmeticProgress.is_unlocked(c))
	if not locked.is_empty():
		wardrobe._on_pressed(locked[0].id)
		await get_tree().process_frame
		_check(wardrobe._plane.model == locked[0].id, "Anprobe zeigt das Flugzeug nicht")
	_check(wardrobe._plane.find_children("*", "StaticBody3D", true, false).all(func(b: StaticBody3D) -> bool: return b.collision_layer == 0),
			"Vorschau hat Trefferzonen")
	wardrobe._process(0.1)
	wardrobe._show_slot("kart")
	_check(wardrobe._kart.visible and not wardrobe._plane.visible, "Kart fehlt")
	wardrobe._show_slot("hair")
	_check(wardrobe._character.visible and not wardrobe._plane.visible, "Figur fehlt")
	wardrobe.free()


## Vorschaubilder: Standard-Kart und Standard-Doppeldecker haben verschiedene Schlüssel.
func _test_thumbs() -> void:
	var thumbs := CosmeticThumbs.new()
	_check(thumbs._key(null, Cosmetic.PLANE_SLOT) != thumbs._key(null, Cosmetic.KART_SLOT), "gleiches Bild für Kart und Doppeldecker")
	_check(thumbs._key(CosmeticRegistry.get_cosmetic("flieger_dreidecker"), Cosmetic.PLANE_SLOT) == "flieger_dreidecker",
			"Schlüssel eines Flugzeugs")
	thumbs.free()
