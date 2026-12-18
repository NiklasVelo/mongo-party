extends RefCounted
## Piratenschiffe: alles Sichtbare aus Code (Meer, Inseln, Felsen, große Schiffe mit begehbarem Deck,
## Stationen, Kugeln, Effekte). Nur Optik, keine Spielregeln. Material-Features werden nur beim Bau
## gesetzt (AGENTS.md); zur Laufzeit ändern sich nur Werte (Leuchtstärke, Farbe).

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")

const WOOD := Color(0.5, 0.33, 0.19)
const WOOD_DARK := Color(0.34, 0.22, 0.13)
const DECK := Color(0.66, 0.5, 0.32)
const SAND := Color(0.9, 0.8, 0.55)
const ROCK := Color(0.45, 0.43, 0.42)
const IRON := Color(0.16, 0.16, 0.18)
const GOLD := Color(1.0, 0.78, 0.2)
## Die Zielanzeige glüht leicht (Farbe > 1 über das Glow aus VisualStyle)
const MARKER_COLOR := Color(1.6, 1.25, 0.4, 0.9)
## Leuchten der Stationen: frei und in Reichweite, frei, besetzt
const STATION_COLOR := Color(1.0, 0.8, 0.3)
const STATION_NEAR := 2.4
const STATION_IDLE := 0.35
const STATION_OFF := 0.0


# --- Seegebiet -----------------------------------------------------------------------

## Meer, Inseln (Palmen, Felsen, Leuchtturm auf der großen) und Felsen am Rand.
static func build_world(parent: Node3D, arena: float, island_list: Array) -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(arena * 2.0 + 500.0, arena * 2.0 + 500.0)
	plane.subdivide_width = 180
	plane.subdivide_depth = 180
	sea.mesh = plane
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = preload("res://minigames/flieger/water.gdshader")
	sea_mat.set_shader_parameter("wave_height", 0.3)
	sea_mat.set_shader_parameter("wave_scale", 2.6)
	sea_mat.set_shader_parameter("deep_color", Color(0.07, 0.32, 0.5))
	sea_mat.set_shader_parameter("shallow_color", Color(0.18, 0.58, 0.7))
	sea.material_override = sea_mat
	sea.position.y = -0.15
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)
	for i in island_list.size():
		var island: Array = island_list[i]
		_build_island(parent, island[0], island[1], i)
	_build_rocks(parent, arena)


static func _build_island(parent: Node3D, center: Vector2, radius: float, index: int) -> void:
	var root := Node3D.new()
	root.position = Vector3(center.x, 0, center.y)
	parent.add_child(root)
	var sand_mat := SurfaceMaterial.make(SAND, SurfaceMaterial.Kind.DIRT)
	var grass_mat := SurfaceMaterial.make(Color(0.36, 0.62, 0.28), SurfaceMaterial.Kind.GRASS)
	var rock_mat := SurfaceMaterial.make(ROCK, SurfaceMaterial.Kind.STONE)
	var h := Rules.ISLAND_HEIGHT
	# Hügel aus Kegelstümpfen: Sandstrand, Wiese, Kuppe
	_cylinder(root, radius * 0.92, radius + 1.2, 2.2, Vector3(0, -0.4, 0), sand_mat, 16)
	_cylinder(root, radius * 0.45, radius * 0.88, h * 0.6, Vector3(0, 0.7 + h * 0.3, 0), grass_mat, 14)
	_cylinder(root, radius * 0.12, radius * 0.45, h * 0.4, Vector3(0, 0.7 + h * 0.8, 0), grass_mat, 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1720 + index * 37
	var trunk_mat := SurfaceMaterial.make(Color(0.55, 0.4, 0.25), SurfaceMaterial.Kind.WOOD)
	var leaf_mat := SurfaceMaterial.make(Color(0.2, 0.55, 0.22), SurfaceMaterial.Kind.FOLIAGE)
	var palms := clampi(int(radius / 2.5), 2, 9)
	for i in palms:
		var angle := TAU * i / palms + rng.randf_range(-0.3, 0.3)
		var d := rng.randf_range(0.55, 0.8) * radius
		var ground := h * (1.0 - d / radius) * 0.9 + 0.7
		_palm(root, Vector3(sin(angle) * d, ground, cos(angle) * d), rng, trunk_mat, leaf_mat)
	for i in clampi(int(radius / 3.0), 2, 6):
		var angle := rng.randf() * TAU
		var d := rng.randf_range(0.85, 1.05) * radius
		var rock := _cylinder(root, rng.randf_range(0.4, 1.0), rng.randf_range(1.4, 2.4), rng.randf_range(1.5, 3.5),
				Vector3(sin(angle) * d, 0.6, cos(angle) * d), rock_mat, 5)
		rock.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
	if index == 0:
		# Leuchtturm auf der großen Insel: von überall zu sehen, gut zum Orientieren
		var white := SurfaceMaterial.make(Color(0.95, 0.94, 0.9), SurfaceMaterial.Kind.PLASTER)
		var red := SurfaceMaterial.make(Color(0.85, 0.2, 0.16), SurfaceMaterial.Kind.PLASTER)
		for k in 4:
			_cylinder(root, 2.0 - k * 0.3, 2.3 - k * 0.3, 4.0, Vector3(0, h + 2.5 + k * 4.0, 0), red if k % 2 == 0 else white, 12)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(1.0, 0.9, 0.6)
		lamp.emission_enabled = true
		lamp.emission = Color(1.0, 0.85, 0.5)
		lamp.emission_energy_multiplier = 2.5
		_cylinder(root, 1.1, 1.1, 1.6, Vector3(0, h + 19.2, 0), lamp, 10)
		_cylinder(root, 0.2, 1.6, 1.4, Vector3(0, h + 20.7, 0), red, 10)
		var chest := make_chest(1.6)
		chest.position = Vector3(4.0, h * 0.75 + 0.7, 3.0)
		chest.rotation.y = 0.6
		root.add_child(chest)


static func _palm(parent: Node3D, base: Vector3, rng: RandomNumberGenerator, trunk_mat: Material, leaf_mat: Material) -> void:
	var palm := Node3D.new()
	palm.position = base
	palm.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
	var height := rng.randf_range(4.5, 7.0)
	for k in 4:
		_cylinder(palm, 0.24 - k * 0.03, 0.3 - k * 0.03, height / 4.0, Vector3(k * 0.14, height / 8.0 + k * height / 4.0, 0), trunk_mat, 6)
	for k in 6:
		var leaf := Node3D.new()
		leaf.position = Vector3(0.56, height, 0)
		leaf.rotation = Vector3(0, TAU * k / 6.0, -0.45)
		_box(leaf, Vector3(3.0, 0.07, 0.7), Vector3(1.4, 0, 0), leaf_mat)
		palm.add_child(leaf)
	parent.add_child(palm)


## Felsen rund um das Seegebiet (dahinter geht es nicht weiter).
static func _build_rocks(parent: Node3D, arena: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var mat := SurfaceMaterial.make(ROCK, SurfaceMaterial.Kind.STONE)
	var moss := SurfaceMaterial.make(Color(0.35, 0.45, 0.3), SurfaceMaterial.Kind.STONE)
	var mesh_variants: Array[CylinderMesh] = []
	for k in 6:
		var mesh := CylinderMesh.new()
		mesh.top_radius = rng.randf_range(1.0, 2.6)
		mesh.bottom_radius = rng.randf_range(4.5, 6.5)
		mesh.height = rng.randf_range(4.0, 12.0)
		mesh.radial_segments = 5
		mesh.rings = 1
		mesh_variants.append(mesh)
	var count := int(TAU * arena / 9.0)
	for i in count:
		var angle := TAU * i / count + rng.randf_range(-0.01, 0.01)
		var r := arena + rng.randf_range(3.0, 7.0)
		var rock := MeshInstance3D.new()
		var mesh: CylinderMesh = mesh_variants[rng.randi() % mesh_variants.size()]
		rock.mesh = mesh
		rock.material_override = moss if i % 3 == 0 else mat
		rock.position = Vector3(sin(angle) * r, mesh.height / 2.0 - 1.0, cos(angle) * r)
		rock.rotation = Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.15, 0.15))
		parent.add_child(rock)


# --- Schiff --------------------------------------------------------------------------

## Ein großes Schiff in Mannschaftsfarbe mit begehbarem Deck. Der Bug zeigt nach -Z.
## Ergebnis: { "root" (Position/Gier), "body" (schaukelt, sinkt; Figuren hängen hier dran),
##   "cannons": Station -> Drehpunkt (Node3D mit Kind "Barrel"), "wheel", "sails", "label" (Label3D),
##   "glow": Station -> StandardMaterial3D (Leuchtring am Boden), "prompt" (Label3D über der Station) }
static func build_ship(color: Color, title: String) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var wood := SurfaceMaterial.make(WOOD, SurfaceMaterial.Kind.WOOD)
	var dark := SurfaceMaterial.make(WOOD_DARK, SurfaceMaterial.Kind.WOOD)
	var paint := SurfaceMaterial.make(color.darkened(0.15), SurfaceMaterial.Kind.WOOD)
	var deck_mat := SurfaceMaterial.make(DECK, SurfaceMaterial.Kind.WOOD)
	var hw := Rules.HALF_WIDTH
	var dy := Rules.DECK_Y
	# Rumpf: Umriss des Decks (spitzer Bug) als Prisma, unten schmaler; darüber Deck und Reling
	var outline := hull_outline()
	_prism(body, outline, -1.4, 0.4, 0.55, 0.85, dark)
	_prism(body, outline, 0.4, dy, 0.85, 1.0, wood)
	_prism(body, _scaled(outline, 0.97), dy - 0.05, dy + 0.02, 1.0, 1.0, deck_mat)
	for k in outline.size():
		var p0 := outline[k]
		var p1 := outline[(k + 1) % outline.size()]
		if absf(p0.y - 11.0) < 0.01 and absf(p1.y - 11.0) < 0.01:
			continue # hinten steht die Heckwand
		var mid := (p0 + p1) / 2.0
		var length := p0.distance_to(p1) + 0.2
		var angle := atan2(p1.x - p0.x, p1.y - p0.y)
		var rail := _box(body, Vector3(0.22, 0.9, length), Vector3(mid.x, dy + 0.45, mid.y), paint)
		rail.rotation.y = angle
		var cap := _box(body, Vector3(0.32, 0.1, length), Vector3(mid.x, dy + 0.92, mid.y), dark)
		cap.rotation.y = angle
	# Heckwand und Laternen hinten, Bugspriet vorn
	_box(body, Vector3(hw * 2.0, 2.2, 0.4), Vector3(0, dy + 0.2, 11.0), paint)
	_box(body, Vector3(hw * 2.0 + 0.2, 0.15, 0.6), Vector3(0, dy + 1.35, 11.0), dark)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.85, 0.5)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.75, 0.35)
	lamp.emission_energy_multiplier = 1.6
	for s in [-1.0, 1.0]:
		_box(body, Vector3(0.35, 0.5, 0.35), Vector3(s * (hw - 0.4), dy + 1.7, 11.0), lamp)
	var bowsprit := _box(body, Vector3(0.35, 0.35, 5.0), Vector3(0, dy + 0.4, -12.5), dark)
	bowsprit.rotation.x = -0.25
	_box(body, Vector3(0.6, 1.2, 0.3), Vector3(0, dy - 0.2, -11.0), paint)
	# Mast mit Rahen, zwei Segeln in Mannschaftsfarbe, Ausguck und Fahne; Leiter hinten am Mast
	var mast_top := Rules.NEST_Y + 4.0
	_cylinder(body, 0.32, 0.42, mast_top - dy, Vector3(0, (mast_top + dy) / 2.0, Rules.MAST_Z), dark, 8)
	var sails: Array = []
	var sail_mat := SurfaceMaterial.make(Color(0.96, 0.93, 0.84), SurfaceMaterial.Kind.PLASTER)
	var stripe := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	for k in 2:
		var bottom := dy + 3.4 + k * 6.0
		var width := 8.4 - k * 2.0
		_box(body, Vector3(width + 0.6, 0.22, 0.22), Vector3(0, bottom + 5.2, Rules.MAST_Z - 0.35), dark)
		var sail := Node3D.new()
		sail.position = Vector3(0, bottom + 5.1, Rules.MAST_Z - 0.45)
		body.add_child(sail)
		_box(sail, Vector3(width, 4.8, 0.08), Vector3(0, -2.4, 0), sail_mat)
		_box(sail, Vector3(width + 0.02, 1.1, 0.1), Vector3(0, -2.2, 0), stripe)
		sails.append(sail)
	# Ausguck: runde Plattform mit Brüstung
	_cylinder(body, 1.3, 1.1, 0.25, Vector3(0, Rules.NEST_Y - 1.1, Rules.MAST_Z), dark, 10)
	var rim := MeshInstance3D.new()
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 1.35
	rim_mesh.bottom_radius = 1.3
	rim_mesh.height = 0.9
	rim_mesh.radial_segments = 10
	rim_mesh.cap_top = false
	rim_mesh.cap_bottom = false
	rim.mesh = rim_mesh
	rim.material_override = paint
	rim.position = Vector3(0, Rules.NEST_Y - 0.55, Rules.MAST_Z)
	body.add_child(rim)
	var flag := _box(body, Vector3(0.06, 1.4, 2.4), Vector3(0, mast_top + 0.2, Rules.MAST_Z + 1.25), stripe)
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in int((Rules.NEST_Y - 1.2 - dy) / 0.55):
		_box(body, Vector3(0.7, 0.07, 0.07), Vector3(0, dy + 0.4 + k * 0.55, Rules.MAST_Z + 0.48), wood)
	for s in [-1.0, 1.0]:
		_box(body, Vector3(0.07, Rules.NEST_Y - 1.2 - dy, 0.07), Vector3(s * 0.35, (Rules.NEST_Y - 1.2 + dy) / 2.0, Rules.MAST_Z + 0.48), dark)
	# Wanten (Seile) vom Ausguck zur Bordwand
	var rope := SurfaceMaterial.make(Color(0.3, 0.25, 0.18), SurfaceMaterial.Kind.WOOD)
	for s in [-1.0, 1.0]:
		for dz in [-2.0, 1.5]:
			var a := Vector3(s * 1.1, Rules.NEST_Y - 1.0, Rules.MAST_Z)
			var b := Vector3(s * (hw - 0.15), dy + 0.9, Rules.MAST_Z + dz)
			_rope(body, a, b, rope)
	# Steuerrad vor dem Platz des Steuermanns
	var helm_pos: Vector3 = Rules.STATIONS[Rules.HELM]["pos"]
	_box(body, Vector3(0.22, 1.0, 0.22), helm_pos + Vector3(0, 0.5, -0.8), dark)
	var wheel := Node3D.new()
	wheel.position = helm_pos + Vector3(0, 1.15, -0.72)
	body.add_child(wheel)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.6
	torus.rings = 12
	torus.ring_segments = 4
	ring.mesh = torus
	ring.rotation.x = PI / 2.0
	ring.material_override = dark
	wheel.add_child(ring)
	for k in 4:
		var spoke := _box(wheel, Vector3(0.07, 1.45, 0.07), Vector3.ZERO, wood)
		spoke.rotation.z = PI * k / 4.0
	# Kanonen an den Kanonen-Stationen, Mündung durch die Reling nach außen
	var cannons := {}
	var iron := SurfaceMaterial.make(IRON, SurfaceMaterial.Kind.STONE)
	for i in Rules.STATIONS.size():
		if Rules.station_kind(i) != Rules.Kind.CANNON:
			continue
		var side := Rules.station_side(i)
		var z: float = (Rules.STATIONS[i]["pos"] as Vector3).z
		var pivot := Node3D.new()
		pivot.position = Vector3(-side * (Rules.deck_half_width(z) - 0.2), dy + 0.75, z)
		pivot.rotation.y = side * PI / 2.0
		body.add_child(pivot)
		_box(pivot, Vector3(0.9, 0.45, 1.1), Vector3(0, -0.45, 0.35), dark) # Lafette
		for wx in [-0.5, 0.5]:
			var wheel_mesh := _cylinder(pivot, 0.28, 0.28, 0.12, Vector3(wx, -0.6, 0.35), dark, 8)
			wheel_mesh.rotation.z = PI / 2.0
		var barrel := Node3D.new()
		barrel.name = "Barrel"
		pivot.add_child(barrel)
		var tube := _cylinder(barrel, 0.2, 0.3, 2.0, Vector3(0, 0, -0.5), iron, 10)
		tube.rotation.x = PI / 2.0
		cannons[i] = pivot
	# Leuchtringe der Stationen am Boden
	var glow := {}
	for i in Rules.STATIONS.size():
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(STATION_COLOR.r, STATION_COLOR.g, STATION_COLOR.b, 0.0)
		var disc := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.55
		t.outer_radius = 0.8
		t.rings = 20
		t.ring_segments = 4
		disc.mesh = t
		disc.scale = Vector3(1, 0.15, 1)
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = (Rules.STATIONS[i]["pos"] as Vector3) + Vector3(0, 0.06, 0)
		body.add_child(disc)
		glow[i] = mat
	var prompt := tag(body, Vector3(0, dy + 2.6, 0), 36)
	prompt.visible = false
	var label := tag(root, Vector3(0, Rules.NEST_Y + 6.5, 0), 40)
	label.text = title
	label.modulate = color.lightened(0.25)
	return { "root": root, "body": body, "cannons": cannons, "wheel": wheel, "sails": sails, "label": label,
			"glow": glow, "prompt": prompt, "paint": paint, "stripe": stripe }


## Eroberung: Bordwand, Segelstreifen, Fahne und Schild in die Farbe der neuen Mannschaft. Die
## Materialien teilen sich Schiffe gleicher Farbe (Cache), deshalb werden sie getauscht, nicht geändert.
static func recolor(ship: Dictionary, color: Color) -> void:
	var paint := SurfaceMaterial.make(color.darkened(0.15), SurfaceMaterial.Kind.WOOD)
	var stripe := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	for node: Node in (ship["body"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.material_override == ship["paint"]:
			mesh.material_override = paint
		elif mesh.material_override == ship["stripe"]:
			mesh.material_override = stripe
	ship["paint"] = paint
	ship["stripe"] = stripe
	(ship["label"] as Label3D).modulate = color.lightened(0.25)


## Leuchtring einer Station: level 0 (aus) … 1 (hell). Ändert nur Werte.
static func set_glow(ship: Dictionary, station: int, level: float, color := STATION_COLOR) -> void:
	var mat: StandardMaterial3D = (ship["glow"] as Dictionary).get(station)
	if mat == null:
		return
	var c := color * (1.0 + level * 1.6)
	c.a = clampf(level, 0.0, 1.0) * 0.9
	mat.albedo_color = c


## Kanone in Zielrichtung drehen (rel_yaw relativ zum Schiff, pitch nach oben).
static func aim_cannon(ship: Dictionary, station: int, rel_yaw: float, pitch: float) -> void:
	var pivot: Node3D = (ship["cannons"] as Dictionary).get(station)
	if pivot == null:
		return
	pivot.rotation.y = rel_yaw
	(pivot.get_node("Barrel") as Node3D).rotation.x = pitch


## Schild im Stil der Namen über den Figuren (gleiche Shader-Variante, gleich groß in jeder
## Entfernung, durch Wände sichtbar).
static func tag(parent: Node3D, pos: Vector3, size := 40, pixel := 0.0011) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.position = pos
	parent.add_child(l)
	return l


## Umriss des Rumpfs (x/z, Schiffskoordinaten) passend zum begehbaren Deck, Bug vorn (-Z) spitz.
static func hull_outline() -> PackedVector2Array:
	var right: Array[Vector2] = []
	for z: float in [11.0, Rules.DECK_TAPER_FROM, -6.5, -8.5, -10.0]:
		right.append(Vector2(Rules.deck_half_width(z) + Rules.DECK_EDGE - 0.1, z))
	var points := PackedVector2Array()
	for p in right:
		points.append(p)
	points.append(Vector2(0, -11.6))
	for k in range(right.size() - 1, -1, -1):
		points.append(Vector2(-right[k].x, right[k].y))
	return points


static func _scaled(points: PackedVector2Array, factor: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p in points:
		result.append(Vector2(p.x * factor, p.y))
	return result


## Senkrechtes Prisma aus einem Umriss (x/z) von y0 bis y1; unten bzw. oben in der Breite skaliert.
static func _prism(parent: Node3D, outline: PackedVector2Array, y0: float, y1: float, scale0: float, scale1: float,
		mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outline.size()
	var bottom: Array[Vector3] = []
	var top: Array[Vector3] = []
	for p in outline:
		bottom.append(Vector3(p.x * scale0, y0, p.y))
		top.append(Vector3(p.x * scale1, y1, p.y))
	# Seiten (Umriss im Uhrzeigersinn von oben gesehen: rechts von hinten nach vorn, dann links zurück)
	for k in n:
		var a := bottom[k]
		var b := bottom[(k + 1) % n]
		var c := top[(k + 1) % n]
		var d := top[k]
		for v: Vector3 in [a, c, b, a, d, c]:
			st.add_vertex(v)
	# Deckel oben und unten
	var tris := Geometry2D.triangulate_polygon(outline)
	for k in range(0, tris.size(), 3):
		for v: int in [tris[k], tris[k + 1], tris[k + 2]]:
			st.add_vertex(top[v])
		for v: int in [tris[k + 2], tris[k + 1], tris[k]]:
			st.add_vertex(bottom[v])
	st.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = mat
	parent.add_child(instance)
	return instance


static func _rope(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var mid := (a + b) / 2.0
	var length := a.distance_to(b)
	var node := _box(parent, Vector3(0.05, length, 0.05), mid, mat)
	var dir := (b - a).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() > 0.001:
		node.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Enterleine zwischen zwei verhakten Schiffen (einmal bauen, mit place_rope jedes Bild spannen).
static func make_rope() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.08
	mesh.bottom_radius = 0.08
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.4, 0.22)
	mat.roughness = 1.0
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Leine von a nach b (Welt) spannen.
static func place_rope(node: Node3D, a: Vector3, b: Vector3) -> void:
	var dir := b - a
	var length := dir.length()
	if length < 0.01:
		node.visible = false
		return
	node.visible = true
	var y := dir / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	node.global_transform = Transform3D(Basis(x, y * length, z), (a + b) / 2.0)


# --- Kugeln, Truhe, Effekte --------------------------------------------------------------

static func make_ball() -> Node3D:
	var root := Node3D.new()
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	mesh.radial_segments = 8
	mesh.rings = 4
	ball.mesh = mesh
	ball.material_override = SurfaceMaterial.make(Color(0.12, 0.12, 0.13), SurfaceMaterial.Kind.STONE)
	root.add_child(ball)
	var trail := CPUParticles3D.new()
	trail.name = "Trail"
	trail.amount = 16
	trail.lifetime = 0.5
	trail.local_coords = false
	trail.direction = Vector3.UP
	trail.spread = 30.0
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.4
	trail.gravity = Vector3.ZERO
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.85, 0.85, 0.82, 0.55), Color(0.9, 0.9, 0.9, 0.0)])
	trail.color_ramp = ramp
	trail.mesh = _puff_mesh(0.16)
	root.add_child(trail)
	return root


## Schatztruhe (auf der Insel und treibend im Wasser).
static func make_chest(size := 1.0) -> Node3D:
	var root := Node3D.new()
	var wood := SurfaceMaterial.make(Color(0.48, 0.28, 0.14), SurfaceMaterial.Kind.WOOD)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = GOLD
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.15)
	gold.emission_energy_multiplier = 0.6
	_box(root, Vector3(1.0, 0.55, 0.65) * size, Vector3(0, 0.27 * size, 0), wood)
	_box(root, Vector3(1.04, 0.28, 0.69) * size, Vector3(0, 0.66 * size, 0), wood)
	_box(root, Vector3(1.08, 0.1, 0.12) * size, Vector3(0, 0.55 * size, 0), gold)
	_box(root, Vector3(0.18, 0.2, 0.05) * size, Vector3(0, 0.5 * size, -0.35 * size), gold)
	# Goldmünzen quellen heraus
	_box(root, Vector3(0.7, 0.12, 0.4) * size, Vector3(0, 0.84 * size, 0.05 * size), gold)
	return root


## Ring auf dem Wasser, wo die Kugel landen würde, und Punkte entlang der Flugbahn.
static func make_marker() -> Dictionary:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = MARKER_COLOR
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 2.0
	torus.rings = 24
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale = Vector3(1, 0.2, 1)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var dots: Array[MeshInstance3D] = []
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.12
	dot_mesh.height = 0.24
	dot_mesh.radial_segments = 6
	dot_mesh.rings = 3
	for i in 14:
		var dot := MeshInstance3D.new()
		dot.mesh = dot_mesh
		dot.material_override = mat
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(dot)
		dots.append(dot)
	return { "root": root, "ring": ring, "dots": dots, "mat": mat }


## Wasserfontäne (Kugel ins Wasser, Figur über Bord).
static func splash(parent: Node3D, pos: Vector3, size := 1.0) -> void:
	burst(parent, Vector3(pos.x, 0.1, pos.z), Color(0.85, 0.95, 1.0), int(22 * size), 7.0 * size, 0.22 * size, 0.9)


## Rauch aus der Mündung.
static func muzzle_smoke(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.9
	p.amount = 20
	p.lifetime = 1.8
	p.local_coords = false
	p.direction = dir
	p.spread = 22.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 2.5
	p.damping_max = 3.5
	p.scale_amount_min = 1.8
	p.scale_amount_max = 3.6
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.95, 0.95, 0.92, 0.85), Color(0.7, 0.7, 0.7, 0.0)])
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.3)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := parent.create_tween()
	tween.tween_interval(2.5)
	tween.tween_callback(p.queue_free)
	burst(parent, pos, Color(2.0, 1.4, 0.5), 10, 6.0, 0.25, 0.25)


## Rauch über einem sinkenden Schiff.
static func make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 2.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0.4, 0.5, 0)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.4
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.2, 0.2, 0.2, 0.75), Color(0.4, 0.4, 0.4, 0.0)])
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.35)
	p.position.y = 1.6
	p.emitting = false
	return p


static func burst(parent: Node3D, pos: Vector3, color: Color, amount: int, speed: float, size: float,
		lifetime := 0.5) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	p.mesh = mesh
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := parent.create_tween()
	tween.tween_interval(lifetime + 0.5)
	tween.tween_callback(p.queue_free)


static func _puff_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	return mesh


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance


static func _cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		segments := 10) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)
	return instance
