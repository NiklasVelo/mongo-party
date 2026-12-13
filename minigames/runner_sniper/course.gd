extends RefCounted
## Strecke für „Sniper vs Runner“: Die Runner laufen von links (-X) nach rechts (+X),
## der Turm der Sniper steht in der Mitte davor (bei -Z). Markt, Baustelle, dann der
## Rohbau mit den Gewehren.
##
## Jede Deckung wird zum Turm hin gedreht. Zwei Wege: FRONT (näher am Turm, größere
## Lücken, dafür hilft der fahrende Container) und BACK (kürzere Lücken, Umweg).
## Ebene 1 = Level (stoppt Schüsse und Figuren), Ebene FENCE_LAYER = unsichtbare Zäune
## (nur für Figuren).

const FENCE_LAYER := 8

const TOWER := Vector3(0, 6.0, -32.0) # Mitte der Plattform
const TOWER_HALF := Vector2(4.0, 2.0)
const FIELD := Rect2(-45, -1, 89, 18) # x/z, Bereich der Runner

const MARKET_END_X := -5.0
const SITE_END_X := 21.0
## Innenraum des Rohbaus = Ziel
const GOAL := Rect2(29, 2.3, 12.8, 9.5)
## Schießscharten vorn im Rohbau: Mitte (x), Breite, Unter- und Oberkante. Augenhöhe stehend 1,6 m,
## geduckt 1,15 m: Geduckt ist man hinter der Brüstung sicher.
const SLITS: Array[float] = [30.6, 35.0, 39.4]
const SLIT_WIDTH := 1.0
const SLIT_BOTTOM := 1.3
const SLIT_TOP := 1.85

## Deckungen: [x, z, Breite, Höhe]
const FRONT: Array = [
	[-29.0, 4.0, 4.2, 2.4], [-20.0, 4.0, 4.2, 2.4], [-11.0, 4.0, 4.2, 2.4],
	[-1.5, 4.0, 4.2, 2.4], [8.5, 4.0, 4.2, 2.4], [18.0, 4.0, 4.2, 2.4],
]
const BACK: Array = [
	[-30.0, 14.5, 3.4, 2.5], [-22.5, 11.5, 3.4, 2.5], [-15.0, 14.5, 3.4, 2.5], [-7.5, 11.5, 3.4, 2.5],
	[0.5, 14.5, 3.4, 2.5], [8.0, 11.5, 3.4, 2.5], [15.5, 14.5, 3.4, 2.5], [22.5, 11.5, 3.4, 2.5],
]
## Niedrige Deckung zwischen den Wegen (zum Ducken)
const LOW: Array = [
	[-25.5, 8.5, 2.4, 1.3], [-15.5, 8.5, 2.4, 1.3], [-6.0, 8.5, 2.4, 1.3],
	[4.0, 8.5, 2.4, 1.3], [13.0, 8.5, 2.4, 1.3],
]

## Fahrender Container vor der Baustelle
const CONTAINER_SIZE := Vector3(9, 3.4, 2.6)
const CONTAINER_Z := -4.0
const CONTAINER_FROM := -9.0
const CONTAINER_TO := 18.0
const CONTAINER_SPEED := 3.6
const CONTAINER_PAUSE := 1.5

const SAND := Color(0.78, 0.68, 0.48)
const CONCRETE := Color(0.62, 0.62, 0.6)
const WOOD := Color(0.5, 0.35, 0.2)
const PLASTER := Color(0.82, 0.72, 0.56)
const AWNINGS: Array[Color] = [Color(0.8, 0.28, 0.22), Color(0.95, 0.75, 0.25),
		Color(0.25, 0.5, 0.75), Color(0.35, 0.6, 0.35)]
const YELLOW := Color(0.95, 0.7, 0.15)
const ORANGE := Color(0.85, 0.4, 0.15)
const SANDBAG := Color(0.66, 0.6, 0.42)

var container: AnimatableBody3D
## Material der Scheinwerfer am Rohbau (Stärke setzt runner_sniper.gd)
var glare_material: StandardMaterial3D

var _materials: Dictionary = {}
var _parent: Node3D


func build(parent: Node3D) -> void:
	_parent = parent
	_block(Vector3(0, -0.5, -10), Vector3(150, 0.5, 90), SAND)
	_build_tower()
	_build_start()
	for i in FRONT.size():
		_cover(FRONT[i], i)
	for i in BACK.size():
		_cover(BACK[i], i + 1)
	for c: Array in LOW:
		_block(Vector3(c[0], 0, c[1]), Vector3(c[2], c[3], 1.0), WOOD if c[0] < MARKET_END_X else CONCRETE,
				_towards_tower(c[0], c[1]))
	_build_goal()
	_build_container()
	_build_scenery()
	_fence(Vector3(FIELD.get_center().x, 0, FIELD.position.y), Vector3(FIELD.size.x, 8, 0.4))
	_fence(Vector3(FIELD.get_center().x, 0, FIELD.end.y), Vector3(FIELD.size.x, 8, 0.4))
	_fence(Vector3(FIELD.position.x, 0, FIELD.get_center().y), Vector3(0.4, 8, FIELD.size.y))
	_fence(Vector3(FIELD.end.x, 0, FIELD.get_center().y), Vector3(0.4, 8, FIELD.size.y))


# --- Abfragen ----------------------------------------------------------------------

## Startplätze hinter der Mauer, vom Turm aus nicht zu sehen.
static func runner_spawn(index: int) -> Vector3:
	return Vector3(-40.8 if index % 2 == 0 else -42.4, 0.05, 9.7 + floorf(index / 2.0) * 1.15)


static func sniper_spawn(index: int, count: int) -> Vector3:
	return TOWER + Vector3((index - (count - 1) / 2.0) * (4.0 if count <= 2 else 2.8), 0.05, 0.6)


## Sicherer Platz hinter einer Deckung.
static func hide_point(cover: Array) -> Vector3:
	var pos := Vector3(cover[0], 0.05, cover[1])
	var away := (pos - Vector3(TOWER.x, 0.05, TOWER.z)).normalized()
	return pos + away * 1.1


## Wegpunkte für Testbots.
static func route(front: bool) -> Array[Vector3]:
	var result: Array[Vector3] = []
	result.append(Vector3(-41.5, 0, 2.5) if front else Vector3(-41.5, 0, 15.6))
	result.append(Vector3(-36.5, 0, 2.5) if front else Vector3(-36.5, 0, 15.6))
	for c: Array in (FRONT if front else BACK):
		result.append(hide_point(c) + (hide_point(c) - Vector3(c[0], 0.05, c[1])) * 0.5)
	var door_z := 3.9 if front else 10.8
	result.append(Vector3(27, 0, door_z))
	result.append(Vector3(30.5, 0, door_z))
	return result


static func in_goal(pos: Vector3) -> bool:
	return GOAL.has_point(Vector2(pos.x, pos.z)) and pos.y < 3.0


static func on_tower(pos: Vector3) -> bool:
	return absf(pos.x - TOWER.x) < TOWER_HALF.x + 0.6 and absf(pos.z - TOWER.z) < TOWER_HALF.y + 0.6 \
			and pos.y > TOWER.y - 1.0 and pos.y < TOWER.y + 4.0


## Position des Containers t Sekunden nach dem Start (auf allen Rechnern gleich).
static func container_x(t: float) -> float:
	var travel := (CONTAINER_TO - CONTAINER_FROM) / CONTAINER_SPEED
	var leg := travel + CONTAINER_PAUSE
	var phase := fmod(maxf(t, 0.0), leg * 2.0)
	var k := clampf(phase / travel, 0.0, 1.0) if phase < leg else 1.0 - clampf((phase - leg) / travel, 0.0, 1.0)
	return lerpf(CONTAINER_FROM, CONTAINER_TO, k)


# --- Aufbau ------------------------------------------------------------------------

static func _towards_tower(x: float, z: float) -> float:
	return atan2(TOWER.x - x, TOWER.z - z)


func _build_tower() -> void:
	var t := Vector3(TOWER.x, 0, TOWER.z)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_block(t + Vector3(sx * 3.6, 0, sz * 1.6), Vector3(0.6, TOWER.y - 0.3, 0.6), WOOD)
	_block(t + Vector3(0, TOWER.y - 0.3, 0), Vector3(8.4, 0.3, 4.4), WOOD)
	# Brüstung (hält Schüsse auf; geduckt verschwindet man dahinter)
	_block(TOWER + Vector3(0, 0, TOWER_HALF.y), Vector3(8.4, 1.0, 0.3), WOOD)
	_block(TOWER + Vector3(0, 0, -TOWER_HALF.y), Vector3(8.4, 1.0, 0.3), WOOD)
	for sx in [-1, 1]:
		_block(TOWER + Vector3(sx * TOWER_HALF.x, 0, 0), Vector3(0.3, 1.0, 4.4), WOOD)
		_fence(TOWER + Vector3(sx * TOWER_HALF.x, 0, 0), Vector3(0.3, 5, 4.4))
		_fence(TOWER + Vector3(0, 0, sx * TOWER_HALF.y), Vector3(8.4, 5, 0.3))
		_block(TOWER + Vector3(sx * 3.9, 0, -1.9), Vector3(0.25, 3.2, 0.25), WOOD)
	# Schmales Dach hinten
	_block(TOWER + Vector3(0, 3.2, -1.4), Vector3(8.6, 0.2, 2.0), AWNINGS[0])


func _build_start() -> void:
	# Mauer mit zwei Ausgängen: vorn (z 0..4) und hinten (z 14..17)
	_block(Vector3(-37, 0, 9), Vector3(0.6, 4.2, 10), PLASTER)
	_block(Vector3(-40.6, 0, -0.5), Vector3(8, 4.2, 0.6), PLASTER)


func _cover(c: Array, index: int) -> void:
	var pos := Vector3(c[0], 0, c[1])
	var turn := _towards_tower(c[0], c[1])
	var basis := Basis(Vector3.UP, turn)
	if c[0] < MARKET_END_X:
		# Marktstand: Bretterwand mit Vordach zum Turm hin und Kisten davor
		_block(pos, Vector3(c[2], c[3], 0.6), WOOD, turn)
		_block(pos + Vector3(0, c[3], 0) + basis * Vector3(0, 0, 0.3), Vector3(c[2] + 0.4, 0.15, 1.6),
				AWNINGS[index % AWNINGS.size()], turn)
		_block(pos + basis * Vector3(c[2] * 0.25, 0, 0.9), Vector3(0.9, 0.8, 0.9), PLASTER, turn + 0.2)
	else:
		# Baustelle: Betonmauer mit gelber Kante
		_block(pos, Vector3(c[2], c[3] - 0.2, 0.8), CONCRETE, turn)
		_block(pos + Vector3(0, c[3] - 0.2, 0), Vector3(c[2], 0.2, 0.8), YELLOW, turn)


## Rohbau: vorn drei schmale Schießscharten zum Turm (geduckt ist man hinter der Brüstung sicher),
## zwei Eingänge auf der linken Seite. Eine Schutzwand davor verdeckt den vorderen Eingang vom
## Turm aus, der hintere führt in einen Gang, den man vom Turm aus nicht einsehen kann. Über den
## Scharten hängen Scheinwerfer, die den Sniper blenden, solange ein Runner bewaffnet ist.
func _build_goal() -> void:
	var h := 3.2
	_block(Vector3(35, 0, 2), Vector3(14, SLIT_BOTTOM, 0.4), CONCRETE) # Brüstung
	_block(Vector3(35, SLIT_TOP, 2), Vector3(14, h - SLIT_TOP, 0.4), CONCRETE) # Sturz
	# Pfeiler zwischen den Scharten: von x 28 bis 42 alles zu außer den Scharten
	var edges: Array[float] = [28.0]
	for x: float in SLITS:
		edges.append(x - SLIT_WIDTH / 2.0)
		edges.append(x + SLIT_WIDTH / 2.0)
	edges.append(42.0)
	for i in range(0, edges.size(), 2):
		var width := edges[i + 1] - edges[i]
		_block(Vector3((edges[i] + edges[i + 1]) / 2.0, SLIT_BOTTOM, 2), Vector3(width, SLIT_TOP - SLIT_BOTTOM, 0.4), CONCRETE)
	# Sandsäcke unter den Scharten (außen, nur Optik)
	for x: float in SLITS:
		_block(Vector3(x, 0, 1.45), Vector3(SLIT_WIDTH + 0.8, 0.7, 0.6), SANDBAG, 0.0, false)
	_block(Vector3(28, 0, 7.6), Vector3(0.4, h, 4.2), CONCRETE) # zwischen den Eingängen
	_block(Vector3(36.5, 0, 7.5), Vector3(11, h, 0.4), CONCRETE) # Wand vor dem Gang
	_block(Vector3(42, 0, 7), Vector3(0.4, h, 10.4), CONCRETE)
	_block(Vector3(35, 0, 12), Vector3(14, h, 0.4), CONCRETE)
	_block(Vector3(35, h, 7), Vector3(14.4, 0.3, 10.4), YELLOW)
	# Schutzwand vor dem vorderen Eingang (Sichtschutz zum Turm)
	_block(Vector3(25.6, 0, 0.3), Vector3(4.6, h, 0.5), CONCRETE)
	_block(Vector3(25.6, h, 0.3), Vector3(4.6, 0.2, 0.5), YELLOW)
	# Markierungen an den Eingängen
	for z in [3.9, 10.8]:
		_block(Vector3(28, 0, z), Vector3(0.6, 0.03, 2.2), YELLOW, 0.0, false)
	# Scheinwerfer über den Scharten, zum Turm gerichtet (leuchten, solange ein Runner bewaffnet ist)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.95, 0.8)
	lamp_mat.emission_enabled = true # schon beim Laden an, später ändert sich nur die Stärke
	lamp_mat.emission = Color(1.0, 0.92, 0.7)
	lamp_mat.emission_energy_multiplier = 0.0
	glare_material = lamp_mat
	for x: float in SLITS:
		var housing := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.5, 0.5)
		housing.mesh = box
		housing.material_override = _material(CONCRETE.darkened(0.5))
		housing.position = Vector3(x, SLIT_TOP + 0.55, 1.6)
		_parent.add_child(housing)
		var glass := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.2
		disc.bottom_radius = 0.2
		disc.height = 0.05
		glass.mesh = disc
		glass.material_override = lamp_mat
		glass.rotation.x = PI / 2.0
		glass.position = Vector3(x, SLIT_TOP + 0.55, 1.33)
		_parent.add_child(glass)


func _build_container() -> void:
	container = AnimatableBody3D.new()
	container.sync_to_physics = false
	container.collision_layer = 1
	container.collision_mask = 0
	container.position = Vector3(CONTAINER_FROM, 0, CONTAINER_Z)
	_parent.add_child(container)
	_mesh_and_shape(container, CONTAINER_SIZE, ORANGE, Vector3(0, CONTAINER_SIZE.y / 2.0, 0), true)
	# Streifen und Räder (nur Optik)
	_mesh_and_shape(container, Vector3(9.1, 0.4, 2.7), PLASTER, Vector3(0, 2.6, 0), false)
	# Schienen
	for dz in [-0.9, 0.9]:
		_block(Vector3((CONTAINER_FROM + CONTAINER_TO) / 2.0, 0, CONTAINER_Z + dz),
				Vector3(CONTAINER_TO - CONTAINER_FROM + 10.0, 0.06, 0.15), CONCRETE, 0.0, false)


## Kulisse hinter der Strecke (nur Optik).
func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1915
	for i in 10:
		var x := -44.0 + i * 9.5
		var height := rng.randf_range(4.0, 8.0)
		_block(Vector3(x, 0, 23), Vector3(8.0, height, 6.0),
				PLASTER.lerp(AWNINGS[i % AWNINGS.size()], 0.25) if x < MARKET_END_X else CONCRETE, 0.0, false)
	# Baukran
	_block(Vector3(16, 0, 21), Vector3(1.0, 16, 1.0), YELLOW, 0.0, false)
	_block(Vector3(11, 16, 21), Vector3(18, 0.8, 0.8), YELLOW, 0.0, false)


func _block(bottom: Vector3, size: Vector3, color: Color, rot_y := 0.0, solid := true) -> void:
	var body: Node3D = StaticBody3D.new() if solid else Node3D.new()
	if solid:
		(body as StaticBody3D).collision_layer = 1
		(body as StaticBody3D).collision_mask = 0
	body.position = bottom + Vector3(0, size.y / 2.0, 0)
	body.rotation.y = rot_y
	_parent.add_child(body)
	_mesh_and_shape(body, size, color, Vector3.ZERO, solid)


func _mesh_and_shape(body: Node3D, size: Vector3, color: Color, offset: Vector3, solid: bool) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = offset
	mesh_instance.material_override = _material(color)
	body.add_child(mesh_instance)
	if solid:
		_shape(body, size, offset)


func _shape(body: Node3D, size: Vector3, offset: Vector3) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = offset
	body.add_child(collision)


func _fence(bottom: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = FENCE_LAYER
	body.collision_mask = 0
	body.position = bottom + Vector3(0, size.y / 2.0, 0)
	_parent.add_child(body)
	_shape(body, size, Vector3.ZERO)


func _material(color: Color) -> Material:
	if not _materials.has(color):
		var kinds := {
			SAND: SurfaceMaterial.Kind.DIRT, CONCRETE: SurfaceMaterial.Kind.STONE,
			WOOD: SurfaceMaterial.Kind.WOOD, PLASTER: SurfaceMaterial.Kind.PLASTER,
		}
		if kinds.has(color):
			_materials[color] = SurfaceMaterial.make(color, kinds[color], 0.0)
		else:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.roughness = 0.9
			_materials[color] = mat
	return _materials[color]
