extends RefCounted
## Karte für „Tung Tung Tung Sahur“: ein Bahnsteig mit Gleisen links und rechts, einem
## stehenden Zug auf der einen Seite, Säulen, Bänken, Automaten und einem Kiosk. Alles aus
## Quadern (Platzhaltergrafik). Das Level hängt nur vom Aufruf ab, nicht vom Zufall, sieht also
## auf jedem Rechner gleich aus.
##
## Maße (Meter): Bahnsteigkante bei z = ±HALF_Z, Oberkante des Bahnsteigs y = 0, Gleisbett
## y = GROUND_Y (gut einen Meter tiefer: Man kommt mit einem Sprung wieder hinauf).

const HALF_X := 32.0
const HALF_Z := 6.0
const TRACK_Z := 9.0
const GROUND_Y := -1.1
const WALL_X := 36.0
const WALL_Z := 15.0

const _STEEL := Color(0.22, 0.26, 0.36)
const _YELLOW := Color(0.95, 0.78, 0.15)

var _world: Node3D


## Baut das ganze Level unter world.
static func build(world: Node3D) -> void:
	var map := new()
	map._world = world
	map._build_ground()
	map._build_tracks()
	map._build_platform()
	map._build_train()
	map._build_furniture()
	map._build_walls()


## Startplätze für count Spieler: gleichmäßig über den Bahnsteig verteilt.
static func spawn_points(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in count:
		var t := 0.5 if count == 1 else float(i) / (count - 1)
		result.append(Vector3(lerpf(-27.0, 27.0, t), 0.05, 1.85 if i % 2 == 0 else -1.85))
	return result


## Mögliche Plätze für versteckte Kisten (Boden-Mitte der Kiste): hinter Aufzugschächten, Automaten,
## Kiosk und Gepäckwagen, zwischen Zugwagen und unten im Gleisbett. Fest, ohne Zufall; welche davon
## in einer Runde benutzt werden, würfelt der Server.
const CRATE_SPOTS: Array[Vector3] = [
	Vector3(-30.5, 0.0, 5.45),   # hinter dem Aufzugschacht links
	Vector3(30.5, 0.0, -5.45),   # hinter dem Aufzugschacht rechts
	Vector3(30.3, 0.0, 0.0),     # hinter dem Kiosk
	Vector3(8.0, 0.0, 5.65),     # hinter dem Automaten
	Vector3(-29.5, 0.0, -5.65),  # hinter dem Automaten am Ende
	Vector3(-11.0, 0.0, 4.15),   # hinter dem Gepäckwagen
	Vector3(-20.8, GROUND_Y, -9.0), # zwischen zwei Zugwagen
	Vector3(18.0, GROUND_Y, 7.4),   # im Gleisbett unter der Kante
]


## Höhe des Bodens an dieser Stelle: Bahnsteig oder Gleisbett (der Zug zählt nicht).
static func ground_height(pos: Vector3) -> float:
	return 0.0 if absf(pos.x) <= HALF_X and absf(pos.z) <= HALF_Z else GROUND_Y


## Liegt die Stelle innerhalb der Karte (für Bots und Tests)?
static func inside(pos: Vector3, margin := 0.0) -> bool:
	return absf(pos.x) <= WALL_X - margin and absf(pos.z) <= WALL_Z - margin


# --- Boden und Gleise ---------------------------------------------------------------------

func _build_ground() -> void:
	# Riesiger Boden unter allem (hier landen auch die weggeschlagenen Spieler)
	_box(Vector3(0, GROUND_Y - 0.5, 0), Vector3(400, 1, 400),
			SurfaceMaterial.make(Color(0.4, 0.4, 0.38), SurfaceMaterial.Kind.DIRT))


func _build_tracks() -> void:
	var ballast := SurfaceMaterial.make(Color(0.5, 0.48, 0.45), SurfaceMaterial.Kind.DIRT)
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.55, 0.55, 0.6)
	rail_mat.metallic = 0.6
	rail_mat.roughness = 0.4
	var sleeper_mat := SurfaceMaterial.make(Color(0.4, 0.3, 0.22), SurfaceMaterial.Kind.WOOD)
	var sleeper_mesh := BoxMesh.new()
	sleeper_mesh.size = Vector3(0.4, 0.14, 2.4)
	for side in [-1.0, 1.0]:
		var z: float = side * TRACK_Z
		# Gleisbett: etwas erhöht, rein optisch
		_mesh(Vector3(0, GROUND_Y + 0.05, z), Vector3(WALL_X * 2.0, 0.1, 4.6), ballast)
		for rail_z in [z - 0.72, z + 0.72]:
			_mesh(Vector3(0, GROUND_Y + 0.26, rail_z), Vector3(WALL_X * 2.0 - 1.0, 0.14, 0.12), rail_mat)
		var x := -WALL_X + 1.0
		while x < WALL_X - 0.5:
			var sleeper := MeshInstance3D.new()
			sleeper.mesh = sleeper_mesh
			sleeper.material_override = sleeper_mat
			sleeper.position = Vector3(x, GROUND_Y + 0.17, z)
			_world.add_child(sleeper)
			x += 1.1
		# Prellböcke an den Enden; das freie Gleis führt in einen Tunnel, dort fährt der Zug durch (tung_zug.gd)
		for end in [-1.0, 1.0]:
			if side > 0.0:
				_mesh(Vector3(end * (WALL_X - 0.33), GROUND_Y + 2.3, z), Vector3(0.08, 4.6, 3.6), _flat_material(Color(0.03, 0.03, 0.04)))
				continue
			_box(Vector3(end * (WALL_X - 1.5), GROUND_Y + 0.5, z), Vector3(0.8, 1.0, 2.4),
					SurfaceMaterial.make(Color(0.75, 0.2, 0.15), SurfaceMaterial.Kind.PLASTER))


# --- Bahnsteig ---------------------------------------------------------------------------------

func _build_platform() -> void:
	var concrete := SurfaceMaterial.make(Color(0.66, 0.66, 0.68), SurfaceMaterial.Kind.STONE)
	_box(Vector3(0, GROUND_Y / 2.0, 0), Vector3(HALF_X * 2.0, -GROUND_Y, HALF_Z * 2.0), concrete)
	# Sicherheitslinie und Blindenleitstreifen an den Kanten
	var line := _flat_material(_YELLOW)
	for side in [-1.0, 1.0]:
		_mesh(Vector3(0, 0.02, side * (HALF_Z - 0.9)), Vector3(HALF_X * 2.0 - 0.4, 0.04, 0.25), line)
		_mesh(Vector3(0, 0.02, side * (HALF_Z - 0.4)), Vector3(HALF_X * 2.0 - 0.4, 0.03, 0.4),
				SurfaceMaterial.make(Color(0.85, 0.82, 0.55), SurfaceMaterial.Kind.STONE))
	# Dach in Stücken (nur Optik, man kann nicht hinauf) und Säulen in zwei Reihen
	var roof_mat := SurfaceMaterial.make(Color(0.3, 0.38, 0.5), SurfaceMaterial.Kind.PLASTER)
	var steel := SurfaceMaterial.make(_STEEL, SurfaceMaterial.Kind.PLASTER)
	var band := _flat_material(_YELLOW)
	var lamp := _glow_material(Color(1.0, 0.92, 0.7), 2.2)
	for i in 4:
		var x := -24.0 + i * 16.0
		_mesh(Vector3(x, 5.9, 0), Vector3(12.0, 0.25, 8.4), roof_mat)
		_mesh(Vector3(x, 5.7, 0), Vector3(12.2, 0.15, 8.6), steel)
		for lx in [-3.0, 3.0]:
			_mesh(Vector3(x + lx, 5.55, 0), Vector3(1.4, 0.1, 0.3), lamp)
	for row in [-2.6, 2.6]:
		for i in 7:
			var x := -27.0 + i * 9.0
			_box(Vector3(x, 3.0, row), Vector3(0.7, 6.0, 0.7), steel)
			_mesh(Vector3(x, 1.0, row), Vector3(0.74, 0.3, 0.74), band)
	# Schilder (Beschriftung als Text in der Welt)
	_sign("Gleis 1", Vector3(-14.0, 4.6, -2.6), 0.0)
	_sign("Gleis 2", Vector3(14.0, 4.6, 2.6), PI)
	_sign("MONGO-HBF", Vector3(0.0, 3.4, WALL_Z - 0.2), PI, 2.4)
	_sign("MONGO-HBF", Vector3(0.0, 3.4, -WALL_Z + 0.2), 0.0, 2.4)


# --- Zug ---------------------------------------------------------------------------------------

func _build_train() -> void:
	var z := -TRACK_Z
	var white := SurfaceMaterial.make(Color(0.9, 0.9, 0.92), SurfaceMaterial.Kind.PLASTER)
	var red := SurfaceMaterial.make(Color(0.8, 0.15, 0.12), SurfaceMaterial.Kind.PLASTER)
	var dark := _flat_material(Color(0.1, 0.12, 0.16))
	var door := _flat_material(Color(0.55, 0.6, 0.68))
	var wagons := 4
	for i in wagons + 1:
		var x := -26.0 + i * 10.4
		var is_loco := i == wagons
		var size := Vector3(9.0, 3.6, 2.8)
		# Fahrgestell bis zum Boden mit Kollision, damit niemand unter den Zug schlüpft
		_box(Vector3(x, GROUND_Y + (size.y + 0.55) / 2.0, z), Vector3(size.x, size.y + 0.55, size.z),
				red if is_loco else white)
		# Streifen und Fenster auf der Bahnsteigseite (und der anderen)
		for side in [-1.0, 1.0]:
			var face_z: float = z + side * (size.z / 2.0 + 0.02)
			_mesh(Vector3(x, 0.4, face_z), Vector3(size.x, 0.35, 0.05), red)
			for k in 4:
				var wx := x - 3.2 + k * 2.15
				if is_loco and k < 2:
					continue
				_mesh(Vector3(wx, 1.9, face_z), Vector3(1.4, 1.0, 0.05), dark)
			_mesh(Vector3(x + (3.0 if not is_loco else -1.0), 1.2, face_z), Vector3(1.2, 2.2, 0.06), door)
		if is_loco:
			_mesh(Vector3(x, 3.75, z), Vector3(size.x, 0.15, size.z - 0.3), _flat_material(Color(0.3, 0.3, 0.33)))
			_mesh(Vector3(x - size.x / 2.0 - 0.02, 1.9, z), Vector3(0.06, 1.2, 2.0), dark)
			for lz in [-0.9, 0.9]:
				_mesh(Vector3(x - size.x / 2.0 - 0.04, 0.6, z + lz), Vector3(0.08, 0.3, 0.3),
						_glow_material(Color(1.0, 0.95, 0.7), 3.0))
		else:
			_mesh(Vector3(x, 3.7, z), Vector3(size.x - 0.3, 0.1, size.z - 0.4), _flat_material(Color(0.7, 0.7, 0.74)))


# --- Bänke, Automaten, Kiosk ----------------------------------------------------------------------

func _build_furniture() -> void:
	var wood := SurfaceMaterial.make(Color(0.6, 0.42, 0.26), SurfaceMaterial.Kind.WOOD)
	var steel := SurfaceMaterial.make(_STEEL, SurfaceMaterial.Kind.PLASTER)
	# Bänke: [x, z, Drehung]
	for b in [[-22.0, -4.3, 0.0], [-6.0, 4.3, 0.0], [10.0, -4.3, 0.0], [24.0, 4.3, 0.0],
			[-14.0, 0.0, PI / 2.0], [4.0, 0.0, PI / 2.0], [-28.5, 3.5, PI / 2.0]]:
		var bench := Node3D.new()
		bench.position = Vector3(b[0], 0.0, b[1])
		bench.rotation.y = b[2]
		_world.add_child(bench)
		_mesh_in(bench, Vector3(0, 0.45, 0), Vector3(2.4, 0.1, 0.55), wood)
		_mesh_in(bench, Vector3(0, 0.85, -0.25), Vector3(2.4, 0.5, 0.08), wood)
		for lx in [-1.0, 1.0]:
			_mesh_in(bench, Vector3(lx, 0.22, 0), Vector3(0.1, 0.44, 0.5), steel)
		_collider_in(bench, Vector3(0, 0.45, 0), Vector3(2.4, 0.9, 0.6))
	# Automaten: [x, z, Farbe]
	for a in [[-17.0, 5.0, Color(0.2, 0.45, 0.85)], [-1.0, -5.0, Color(0.85, 0.2, 0.2)],
			[8.0, 5.0, Color(0.2, 0.7, 0.4)], [19.0, -5.0, Color(0.9, 0.6, 0.15)],
			[-29.5, -5.0, Color(0.5, 0.3, 0.7)]]:
		var machine := SurfaceMaterial.make(a[2], SurfaceMaterial.Kind.PLASTER)
		_box(Vector3(a[0], 1.05, a[1]), Vector3(1.1, 2.1, 0.9), machine)
		var face_z: float = a[1] + (-0.46 if a[1] > 0.0 else 0.46) # Anzeige zur Bahnsteigmitte
		_mesh(Vector3(a[0], 1.4, face_z), Vector3(0.7, 0.9, 0.05), _glow_material(Color(0.8, 0.95, 1.0), 1.6))
	# Kiosk mit Vordach
	var kiosk := SurfaceMaterial.make(Color(0.88, 0.8, 0.55), SurfaceMaterial.Kind.PLASTER)
	_box(Vector3(26.0, 1.5, 0.0), Vector3(5.0, 3.0, 3.0), kiosk)
	_mesh(Vector3(26.0, 3.1, 0.0), Vector3(5.6, 0.2, 3.6), SurfaceMaterial.make(Color(0.8, 0.2, 0.2), SurfaceMaterial.Kind.PLASTER))
	_sign("KIOSK", Vector3(26.0, 2.5, 1.55), 0.0, 1.2)
	_sign("KIOSK", Vector3(26.0, 2.5, -1.55), PI, 1.2)
	# Mülleimer und Gepäckwagen
	var bin_mat := SurfaceMaterial.make(Color(0.25, 0.5, 0.3), SurfaceMaterial.Kind.PLASTER)
	for p in [Vector2(-9.0, -5.2), Vector2(14.0, 5.2), Vector2(-25.0, 5.2), Vector2(30.0, -5.0)]:
		_cylinder(Vector3(p.x, 0.5, p.y), 0.32, 1.0, bin_mat)
	var cart := SurfaceMaterial.make(Color(0.7, 0.55, 0.2), SurfaceMaterial.Kind.WOOD)
	for p in [Vector3(-11.0, 0.0, 3.0), Vector3(17.0, 0.0, -3.0)]:
		_box(p + Vector3(0, 0.5, 0), Vector3(1.6, 1.0, 0.9), cart)
		_box(p + Vector3(0, 1.2, 0), Vector3(1.0, 0.4, 0.7), cart)
	# Aufzugschacht und Treppenabgang an den Enden
	_box(Vector3(-30.5, 2.0, 4.0), Vector3(2.4, 4.0, 2.4), SurfaceMaterial.make(Color(0.7, 0.75, 0.8), SurfaceMaterial.Kind.PLASTER))
	_box(Vector3(30.5, 2.0, -4.0), Vector3(2.4, 4.0, 2.4), SurfaceMaterial.make(Color(0.7, 0.75, 0.8), SurfaceMaterial.Kind.PLASTER))


# --- Außenwände --------------------------------------------------------------------------------------

func _build_walls() -> void:
	var brick := SurfaceMaterial.make(Color(0.6, 0.35, 0.3), SurfaceMaterial.Kind.STONE)
	var poster_colors := [Color(0.9, 0.7, 0.2), Color(0.3, 0.6, 0.85), Color(0.85, 0.35, 0.5), Color(0.4, 0.75, 0.45)]
	for side in [-1.0, 1.0]:
		# Sichtbare niedrige Mauer (4 m) mit Plakaten, darüber unsichtbare hohe Wand
		_mesh(Vector3(0, 1.45, side * WALL_Z), Vector3(WALL_X * 2.0 + 1.0, 5.1, 0.6), brick)
		_wall_collider(Vector3(0, 5.0, side * (WALL_Z + 0.3)), Vector3(WALL_X * 2.0 + 2.0, 12.0, 0.6))
		for i in 8:
			var x := -30.0 + i * 8.5
			_mesh(Vector3(x, 2.0, side * (WALL_Z - 0.33)), Vector3(3.0, 2.0, 0.05),
					_flat_material(poster_colors[i % poster_colors.size()]))
		var end_x: float = side * WALL_X
		_mesh(Vector3(end_x, 1.45, 0), Vector3(0.6, 5.1, WALL_Z * 2.0), brick)
		_wall_collider(Vector3(end_x + side * 0.3, 5.0, 0), Vector3(0.6, 12.0, WALL_Z * 2.0 + 2.0))


# --- Bausteine ------------------------------------------------------------------------------------------

func _box(center: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	_collider_in(body, Vector3.ZERO, size)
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


func _collider_in(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	if parent is StaticBody3D:
		parent.add_child(col)
		return
	var body := StaticBody3D.new()
	body.add_child(col)
	parent.add_child(body)


func _wall_collider(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	_collider_in(body, Vector3.ZERO, size)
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


func _sign(text: String, pos: Vector3, yaw: float, size := 1.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = int(120 * size)
	label.pixel_size = 0.01
	label.outline_size = 24
	label.modulate = Color(1, 1, 1)
	label.outline_modulate = Color(0.1, 0.2, 0.45)
	label.position = pos
	label.rotation.y = yaw
	label.double_sided = false
	_world.add_child(label)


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
