extends RefCounted
## Karte für „Zombie-Seuche“: eine verlassene Kreuzung in einer Kleinstadt bei Nacht. In der Mitte ein
## Brunnen, zwei Straßen mit liegengebliebenen Autos, in den Ecken Häuser, dazu Kisten, Fässer, Bäume,
## Laternen und eine Mauer rundherum (darüber eine unsichtbare hohe Wand, niemand springt hinaus).
## Das Level hängt nur von der Spielerzahl und einer festen Saat ab, sieht also auf jedem Rechner
## gleich aus. Alles aus einfachen Formen (prozedural, keine heruntergeladenen Modelle).
##
## Maße (Meter): Boden y = 0, Mauer bei x, z = ±half(count).

const SEED := 2123
## Halbe Kantenlänge: wächst mit der Spielerzahl (3 Spieler 17,4 m, 12 Spieler 24,6 m)
const HALF_BASE := 15.0
const HALF_PER_PLAYER := 0.8
## Startkreis um den Brunnen; in diesem Umkreis steht nichts
const SPAWN_RADIUS := 5.5
const KEEP_FREE := 8.5
const FOUNTAIN_RADIUS := 1.7
const STREET_HALF := 3.2
const WALL_HEIGHT := 1.3

var _world: Node3D
var _half := 20.0
## Grundrisse aller festen Hindernisse (für Abstände beim Aufbau, Bots und Schlägerplätze)
var footprints: Array[Rect2] = []


static func half(count: int) -> float:
	return HALF_BASE + HALF_PER_PLAYER * maxf(3.0, count)


## Baut das ganze Level unter world und gibt die Karte (mit den Grundrissen) zurück.
static func build(world: Node3D, count: int) -> RefCounted:
	var map := new()
	map._world = world
	map._half = half(count)
	map._build_ground()
	map._build_fountain()
	map._build_walls()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + count
	map._build_houses(rng)
	map._build_cars(rng)
	map._build_clutter(rng)
	map._build_lamps()
	return map


## Startplätze: gleichmäßig im Kreis um den Brunnen, mit Blick nach außen.
static func spawn_points(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in count:
		var angle := TAU * i / maxf(1.0, count) + 0.3
		result.append(Vector3(cos(angle) * SPAWN_RADIUS, 0.05, sin(angle) * SPAWN_RADIUS))
	return result


## Ist an dieser Stelle (Boden) Platz für eine Figur oder einen Schläger?
func is_free(pos: Vector3, margin := 0.8) -> bool:
	if absf(pos.x) > _half - 1.5 or absf(pos.z) > _half - 1.5:
		return false
	if Vector2(pos.x, pos.z).length() < FOUNTAIN_RADIUS + margin:
		return false
	for rect in footprints:
		if rect.grow(margin).has_point(Vector2(pos.x, pos.z)):
			return false
	return true


## Zufällige freie Stelle (für Schläger), bevorzugt nicht direkt am Brunnen.
func random_free_spot(rng: RandomNumberGenerator) -> Vector3:
	for attempt in 60:
		var pos := Vector3(rng.randf_range(-_half + 2.5, _half - 2.5), 0.0, rng.randf_range(-_half + 2.5, _half - 2.5))
		if is_free(pos, 1.0) and Vector2(pos.x, pos.z).length() > 4.0:
			return pos
	return Vector3(SPAWN_RADIUS + 1.5, 0.0, 0.0)


func get_half() -> float:
	return _half


# --- Boden, Straßen, Brunnen ----------------------------------------------------------------

func _build_ground() -> void:
	var size := _half * 2.0 + 30.0
	_box(Vector3(0, -0.5, 0), Vector3(size, 1.0, size), SurfaceMaterial.make(Color(0.25, 0.3, 0.2), SurfaceMaterial.Kind.GRASS))
	var asphalt := SurfaceMaterial.make(Color(0.2, 0.2, 0.22), SurfaceMaterial.Kind.STONE)
	var stripe := _flat_material(Color(0.75, 0.7, 0.45))
	for along_x in [true, false]:
		var size_v := Vector3(_half * 2.0, 0.04, STREET_HALF * 2.0) if along_x else Vector3(STREET_HALF * 2.0, 0.04, _half * 2.0)
		_mesh(Vector3(0, 0.02, 0), size_v, asphalt)
		# Mittelstreifen, gestrichelt (nicht über den Platz in der Mitte)
		var d := 4.0
		while d < _half - 1.0:
			for side in [-1.0, 1.0]:
				var center := Vector3(side * d, 0.045, 0) if along_x else Vector3(0, 0.045, side * d)
				_mesh(center, Vector3(1.6, 0.01, 0.15) if along_x else Vector3(0.15, 0.01, 1.6), stripe)
			d += 3.0
	# Platz um den Brunnen aus Pflaster
	var plaza := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = KEEP_FREE - 1.0
	disc.bottom_radius = KEEP_FREE - 1.0
	disc.height = 0.06
	disc.radial_segments = 32
	plaza.mesh = disc
	plaza.material_override = SurfaceMaterial.make(Color(0.42, 0.4, 0.38), SurfaceMaterial.Kind.STONE)
	plaza.position.y = 0.03
	_world.add_child(plaza)


func _build_fountain() -> void:
	var stone := SurfaceMaterial.make(Color(0.5, 0.5, 0.52), SurfaceMaterial.Kind.STONE)
	_cylinder(Vector3(0, 0.35, 0), FOUNTAIN_RADIUS, 0.7, stone)
	var water := _glow_material(Color(0.25, 0.9, 0.45), 1.3) # grünlich schimmerndes Wasser
	var surface := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = FOUNTAIN_RADIUS - 0.2
	disc.bottom_radius = FOUNTAIN_RADIUS - 0.2
	disc.height = 0.04
	disc.radial_segments = 20
	surface.mesh = disc
	surface.material_override = water
	surface.position.y = 0.71
	_world.add_child(surface)
	_cylinder(Vector3(0, 1.2, 0), 0.25, 1.0, stone)
	_cylinder(Vector3(0, 1.75, 0), 0.6, 0.15, stone)


## Niedrige Mauer rundherum, darüber unsichtbar hoch (niemand springt von der Karte).
func _build_walls() -> void:
	var brick := SurfaceMaterial.make(Color(0.45, 0.28, 0.24), SurfaceMaterial.Kind.STONE)
	var reach := _half + 0.3
	for i in 4:
		var along_x := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var length := reach * 2.0 + 0.6
		var center := Vector3(0, WALL_HEIGHT / 2.0, side * reach) if along_x else Vector3(side * reach, WALL_HEIGHT / 2.0, 0)
		var size := Vector3(length, WALL_HEIGHT, 0.6) if along_x else Vector3(0.6, WALL_HEIGHT, length)
		_mesh(center, size, brick)
		var high := Vector3(length + 2.0, 40.0, 0.6) if along_x else Vector3(0.6, 40.0, length + 2.0)
		_wall_collider(Vector3(center.x, 20.0, center.z), high)


# --- Häuser, Autos, Kram ------------------------------------------------------------------

func _build_houses(rng: RandomNumberGenerator) -> void:
	var walls := [Color(0.62, 0.55, 0.45), Color(0.5, 0.52, 0.55), Color(0.6, 0.42, 0.36), Color(0.48, 0.5, 0.4)]
	var roofs := [Color(0.35, 0.18, 0.15), Color(0.22, 0.24, 0.3), Color(0.3, 0.25, 0.2)]
	# Ein Haus je Ecke zwischen den Straßen, bei großen Karten zwei
	for qx in [-1.0, 1.0]:
		for qz in [-1.0, 1.0]:
			var spots := [0.62] if _half < 21.0 else [0.45, 0.78]
			for k in spots.size():
				var t: float = spots[k]
				var w := rng.randf_range(5.0, 7.0)
				var d := rng.randf_range(4.0, 5.5)
				var h := rng.randf_range(3.0, 4.2)
				var along := k == 1
				var cx: float = qx * (_half * (0.78 if along else t))
				var cz: float = qz * (_half * (t if along else 0.78))
				var size := Vector3(w, h, d) if (k % 2 == 0) else Vector3(d, h, w)
				var rect := Rect2(cx - size.x / 2.0, cz - size.z / 2.0, size.x, size.z)
				if not _fits(rect, 1.5):
					continue
				_house(Vector3(cx, 0, cz), size, walls[rng.randi() % walls.size()], roofs[rng.randi() % roofs.size()])
				footprints.append(rect)


func _house(base: Vector3, size: Vector3, wall: Color, roof: Color) -> void:
	_box(base + Vector3(0, size.y / 2.0, 0), size, SurfaceMaterial.make(wall, SurfaceMaterial.Kind.PLASTER))
	var roof_mat := SurfaceMaterial.make(roof, SurfaceMaterial.Kind.WOOD)
	# Satteldach aus zwei schrägen Platten (nur Optik)
	var long_x := size.x >= size.z
	var span := (size.z if long_x else size.x) / 2.0 + 0.3
	for side in [-1.0, 1.0]:
		var plate := _mesh(Vector3.ZERO, Vector3(size.x + 0.4, 0.15, span * 1.18) if long_x else Vector3(span * 1.18, 0.15, size.z + 0.4), roof_mat)
		plate.position = base + Vector3(0, size.y + span * 0.32, 0) + (Vector3(0, 0, side * span * 0.5) if long_x else Vector3(side * span * 0.5, 0, 0))
		if long_x:
			plate.rotation.x = side * 0.55
		else:
			plate.rotation.z = -side * 0.55
	# Fenster: dunkel, ein paar flackern schwach gelb; Tür
	var dark := _flat_material(Color(0.08, 0.09, 0.1))
	var lit := _glow_material(Color(1.0, 0.75, 0.35), 1.2)
	var n := 0
	for side in [-1.0, 1.0]:
		for f in [-0.25, 0.25]:
			n += 1
			var mat := lit if n % 3 == 0 else dark
			if long_x:
				_mesh(base + Vector3(f * size.x, size.y * 0.6, side * (size.z / 2.0 + 0.02)), Vector3(0.9, 0.8, 0.04), mat)
			else:
				_mesh(base + Vector3(side * (size.x / 2.0 + 0.02), size.y * 0.6, f * size.z), Vector3(0.04, 0.8, 0.9), mat)
	var door := _flat_material(Color(0.3, 0.2, 0.12))
	if long_x:
		_mesh(base + Vector3(0, 1.0, -signf(base.z) * (size.z / 2.0 + 0.03)), Vector3(1.0, 2.0, 0.05), door)
	else:
		_mesh(base + Vector3(-signf(base.x) * (size.x / 2.0 + 0.03), 1.0, 0), Vector3(0.05, 2.0, 1.0), door)


func _build_cars(rng: RandomNumberGenerator) -> void:
	var colors := [Color(0.55, 0.12, 0.1), Color(0.15, 0.3, 0.5), Color(0.6, 0.6, 0.55), Color(0.2, 0.35, 0.2), Color(0.5, 0.42, 0.15)]
	var count := 3 + int(_half / 7.0)
	var placed := 0
	for attempt in 80:
		if placed >= count:
			break
		var along_x := rng.randf() < 0.5
		var d := rng.randf_range(KEEP_FREE + 2.0, _half - 3.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		var lane := rng.randf_range(-1.6, 1.6)
		var pos := Vector3(d, 0, lane) if along_x else Vector3(lane, 0, d)
		var yaw := (0.0 if along_x else PI / 2.0) + rng.randf_range(-0.5, 0.5)
		var ext := Vector2(2.3, 1.2).rotated(yaw).abs().max(Vector2(1.2, 2.3).rotated(yaw).abs())
		var rect := Rect2(pos.x - ext.x, pos.z - ext.y, ext.x * 2.0, ext.y * 2.0)
		if not _fits(rect, 1.6):
			continue
		_car(pos, yaw, colors[rng.randi() % colors.size()])
		footprints.append(rect)
		placed += 1


## Liegengebliebenes Auto (Kasten mit Kabine und Rädern), Kollision als ein Quader.
func _car(pos: Vector3, yaw: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	_world.add_child(body)
	var paint := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	var glass := _flat_material(Color(0.12, 0.16, 0.2))
	var tire := _flat_material(Color(0.07, 0.07, 0.07))
	_mesh_in(body, Vector3(0, 0.65, 0), Vector3(4.0, 0.8, 1.8), paint)
	_mesh_in(body, Vector3(-0.3, 1.35, 0), Vector3(2.2, 0.65, 1.6), paint)
	_mesh_in(body, Vector3(-0.3, 1.35, 0), Vector3(2.25, 0.45, 1.65), glass)
	for x in [-1.3, 1.3]:
		for z in [-0.85, 0.85]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.36
			cyl.bottom_radius = 0.36
			cyl.height = 0.25
			cyl.radial_segments = 10
			wheel.mesh = cyl
			wheel.material_override = tire
			wheel.position = Vector3(x, 0.36, z)
			wheel.rotation.x = PI / 2.0
			body.add_child(wheel)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 1.7, 1.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.85
	body.add_child(col)


func _build_clutter(rng: RandomNumberGenerator) -> void:
	var wood := SurfaceMaterial.make(Color(0.45, 0.32, 0.18), SurfaceMaterial.Kind.WOOD)
	var barrel := SurfaceMaterial.make(Color(0.3, 0.38, 0.28), SurfaceMaterial.Kind.STONE)
	var bark := SurfaceMaterial.make(Color(0.3, 0.22, 0.15), SurfaceMaterial.Kind.WOOD)
	var leaves := SurfaceMaterial.make(Color(0.16, 0.26, 0.14), SurfaceMaterial.Kind.FOLIAGE)
	var count := 8 + int(_half * 0.6)
	var placed := 0
	for attempt in 200:
		if placed >= count:
			break
		var pos := Vector3(rng.randf_range(-_half + 2.0, _half - 2.0), 0, rng.randf_range(-_half + 2.0, _half - 2.0))
		var kind := rng.randi() % 3
		var r := [0.6, 0.45, 0.5][kind] as float
		var rect := Rect2(pos.x - r, pos.z - r, r * 2.0, r * 2.0)
		if not _fits(rect, 1.8):
			continue
		match kind:
			0: # Kistenstapel
				var s := rng.randf_range(0.9, 1.2)
				_box(pos + Vector3(0, s / 2.0, 0), Vector3(s, s, s), wood)
				if rng.randf() < 0.5:
					_mesh(pos + Vector3(0.05, s + 0.35, -0.05), Vector3(0.7, 0.7, 0.7), wood)
			1: # Fass
				_cylinder(pos + Vector3(0, 0.55, 0), 0.45, 1.1, barrel)
			2: # Baum (Stamm fest, Krone nur Optik)
				_cylinder(pos + Vector3(0, 1.2, 0), 0.3, 2.4, bark)
				var crown := MeshInstance3D.new()
				var sphere := SphereMesh.new()
				sphere.radius = 1.5
				sphere.height = 2.6
				sphere.radial_segments = 10
				sphere.rings = 6
				crown.mesh = sphere
				crown.material_override = leaves
				crown.position = pos + Vector3(0, 3.2, 0)
				_world.add_child(crown)
		footprints.append(rect)
		placed += 1


## Laternen an den Straßenecken (leuchtende Köpfe, eine echte Lichtquelle je Ecke).
func _build_lamps() -> void:
	var pole := _flat_material(Color(0.15, 0.15, 0.17))
	var bulb := _glow_material(Color(1.0, 0.85, 0.55), 2.2)
	for qx in [-1.0, 1.0]:
		for qz in [-1.0, 1.0]:
			var pos := Vector3(qx * (STREET_HALF + 0.8), 0, qz * (KEEP_FREE + 1.0))
			_cylinder(pos + Vector3(0, 1.8, 0), 0.1, 3.6, pole)
			_mesh(pos + Vector3(0, 3.7, 0), Vector3(0.45, 0.3, 0.45), bulb)
			footprints.append(Rect2(pos.x - 0.15, pos.z - 0.15, 0.3, 0.3))
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.8, 0.5)
			light.light_energy = 1.6
			light.omni_range = 11.0
			light.position = pos + Vector3(0, 3.4, 0)
			_world.add_child(light)


## Passt ein Grundriss hin (innerhalb, nicht am Startkreis, Abstand zu allem anderen)?
func _fits(rect: Rect2, gap: float) -> bool:
	var inner := Rect2(-_half + 1.0, -_half + 1.0, _half * 2.0 - 2.0, _half * 2.0 - 2.0)
	if not inner.encloses(rect):
		return false
	var center := rect.get_center()
	var reach := rect.size.length() / 2.0
	if center.length() - reach < KEEP_FREE:
		return false
	for other in footprints:
		if other.grow(gap).intersects(rect):
			return false
	return true


# --- Bausteine ---------------------------------------------------------------------------------

func _box(center: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	_mesh_in(body, Vector3.ZERO, size, mat)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	return body


## Nur Optik, ohne Kollision.
func _mesh(center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = center
	_world.add_child(mi)
	return mi


func _mesh_in(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)


func _wall_collider(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)


func _cylinder(center: Vector3, radius: float, height: float, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)


func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


## Leuchtend (Farben über 1 glühen): ungeschattet, wie die anderen Leuchten im Spiel.
func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy)
	return mat
