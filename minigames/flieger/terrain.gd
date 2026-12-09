extends RefCounted
## Low-Poly-Landschaft für den Flieger: sanfte Hügel, ein Fluss, Seen, Felder,
## Wälder und ein Ring aus Bergen am Rand. Alles ist aus festen Zufallswerten
## berechnet und deshalb auf allen Rechnern gleich.
##
## height(x, z) liefert die Bodenhöhe (auch für die Absturz-Prüfung).
## Bäume liegen in einem Raster (tree_grid), damit die Prüfung schnell ist.

const HALF_SIZE := 1100.0
const CELLS := 88
## Hier beginnt der Bergring (Spielbereich endet vorher, siehe Flieger.PLAY_RADIUS).
const MOUNTAIN_START := 720.0
const MOUNTAIN_FULL := 1000.0
const WATER_Y := 0.0
const TREE_CELL := 50.0

const GRASS := Color(0.42, 0.62, 0.3)
const GRASS2 := Color(0.5, 0.68, 0.32)
const FIELD_COLORS: Array[Color] = [
	Color(0.86, 0.76, 0.36), Color(0.62, 0.74, 0.3), Color(0.55, 0.42, 0.28), Color(0.74, 0.8, 0.4),
]
const FOREST_FLOOR := Color(0.24, 0.42, 0.2)
const ROCK := Color(0.5, 0.47, 0.44)
const SNOW := Color(0.95, 0.96, 0.98)
const SAND := Color(0.78, 0.72, 0.52)

## Bäume: [Vector3 Fuß, Höhe, Kronenradius]
var trees: Array = []
## Rasterzelle "x,z" -> Liste von Baum-Indizes
var tree_grid: Dictionary = {}

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
## Wald-Mittelpunkte [Vector2, Radius]
var _forests: Array = []
var landmarks: Landmarks


func _init() -> void:
	_noise.seed = 1917
	_noise.frequency = 0.0022
	_noise.fractal_octaves = 3
	_detail.seed = 1918
	_detail.frequency = 0.01
	var rng := RandomNumberGenerator.new()
	rng.seed = 1914
	while _forests.size() < 26:
		var p := Vector2(rng.randf_range(-650, 650), rng.randf_range(-650, 650))
		var r := rng.randf_range(45, 110)
		if height(p.x, p.y) > 3.0:
			_forests.append([p, r])


## Bodenhöhe an einer Stelle.
func height(x: float, z: float) -> float:
	var h := 6.0 + _noise.get_noise_2d(x, z) * 22.0
	# Fluss: schlängelt sich in z-Richtung durch die Karte
	var river_x := 140.0 * sin(z / 210.0) + 60.0 * sin(z / 77.0 + 1.3)
	var d := absf(x - river_x)
	h = lerpf(h, -5.0, 1.0 - smoothstep(18.0, 55.0, d))
	# Bergring am Rand
	var edge := maxf(absf(x), absf(z))
	var m := smoothstep(MOUNTAIN_START, MOUNTAIN_FULL, edge)
	h += m * (170.0 + _detail.get_noise_2d(x, z) * 90.0)
	return h


func build(parent: Node3D) -> void:
	_build_ground(parent)
	_build_water(parent)
	landmarks = Landmarks.new(self)
	landmarks.build(parent)
	_place_trees()
	_build_trees(parent)


func _ground_color(x: float, z: float, h: float) -> Color:
	var edge := maxf(absf(x), absf(z))
	if edge > MOUNTAIN_START + 60.0:
		if h > 150.0:
			return SNOW
		if h > 35.0:
			return ROCK
	if h < 1.2:
		return SAND
	for f: Array in _forests:
		if Vector2(x, z).distance_to(f[0]) < f[1]:
			return FOREST_FLOOR
	# Felder: Rechtecke im 90-m-Raster, manche Zellen sind Wiese
	var fx := floori((x + 3000.0) / 90.0)
	var fz := floori((z + 3000.0) / 70.0)
	var hash := (fx * 73856093) ^ (fz * 19349663)
	if posmod(hash, 5) < 3:
		return FIELD_COLORS[posmod(hash >> 3, FIELD_COLORS.size())]
	return GRASS if posmod(hash >> 5, 2) == 0 else GRASS2


func _build_ground(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := HALF_SIZE * 2.0 / CELLS
	var faces := PackedVector3Array()
	for iz in CELLS:
		for ix in CELLS:
			var x0 := -HALF_SIZE + ix * step
			var z0 := -HALF_SIZE + iz * step
			var a := Vector3(x0, height(x0, z0), z0)
			var b := Vector3(x0 + step, height(x0 + step, z0), z0)
			var c := Vector3(x0, height(x0, z0 + step), z0 + step)
			var d := Vector3(x0 + step, height(x0 + step, z0 + step), z0 + step)
			for tri: Array in [[a, b, c], [b, d, c]]:
				var center: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				var color := _ground_color(center.x, center.z, center.y)
				var normal: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				for v: Vector3 in tri:
					st.set_color(color)
					st.set_normal(normal)
					st.add_vertex(v)
					faces.append(v)
	var mesh := st.commit()
	# Oberflächen-Shader mit den Vertexfarben; grober Maßstab, man sieht es von weit oben
	var mat := SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.GRASS, -10000.0, true).duplicate()
	mat.set_shader_parameter("scale", 0.12)
	mat.set_shader_parameter("variation", 0.2)
	mat.set_shader_parameter("roughness", 1.0)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	parent.add_child(instance)
	# Kollision für Schüsse (Strahlen sollen am Boden enden)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


func _build_water(parent: Node3D) -> void:
	var water := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(HALF_SIZE * 2.0, HALF_SIZE * 2.0)
	# Unterteilt, damit der Shader Wellen in die Fläche heben kann
	mesh.subdivide_width = 150
	mesh.subdivide_depth = 150
	water.mesh = mesh
	water.position.y = WATER_Y
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://minigames/flieger/water.gdshader")
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)


func _place_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1916
	for f: Array in _forests:
		var center: Vector2 = f[0]
		var radius: float = f[1]
		var count := int(radius * radius / 110.0)
		for i in count:
			var p := center + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius
			_add_tree(p, rng.randf_range(9, 15), rng.randf_range(2.5, 3.6))
	# Einzelne Bäume in der Landschaft
	for i in 260:
		var p := Vector2(rng.randf_range(-700, 700), rng.randf_range(-700, 700))
		_add_tree(p, rng.randf_range(8, 13), rng.randf_range(2.2, 3.2))


func _add_tree(p: Vector2, tree_height: float, radius: float) -> void:
	var h := height(p.x, p.y)
	if h < 1.5 or maxf(absf(p.x), absf(p.y)) > MOUNTAIN_START:
		return
	if landmarks and landmarks.hits(Vector3(p.x, h + 4.0, p.y), radius + 3.0):
		return
	var index := trees.size()
	trees.append([Vector3(p.x, h, p.y), tree_height, radius])
	var key := _cell_key(p.x, p.y)
	if not tree_grid.has(key):
		tree_grid[key] = []
	tree_grid[key].append(index)


func _cell_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / TREE_CELL), floori(z / TREE_CELL))


## Berührt ein Punkt (z. B. das Flugzeug) einen Baum?
func hits_tree(pos: Vector3, margin: float) -> bool:
	var cell := _cell_key(pos.x, pos.z)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for index: int in tree_grid.get(cell + Vector2i(dx, dz), []):
				var t: Array = trees[index]
				var foot: Vector3 = t[0]
				if pos.y > foot.y + t[1] + margin:
					continue
				if Vector2(pos.x - foot.x, pos.z - foot.z).length() < t[2] + margin:
					return true
	return false


func _build_trees(parent: Node3D) -> void:
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.0
	crown.height = 1.0
	crown.radial_segments = 6
	crown.rings = 1
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25
	trunk.bottom_radius = 0.3
	trunk.height = 1.0
	trunk.radial_segments = 5
	trunk.rings = 1
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.use_colors = true
	crowns.mesh = crown
	crowns.instance_count = trees.size()
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk
	trunks.instance_count = trees.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1915
	for i in trees.size():
		var t: Array = trees[i]
		var foot: Vector3 = t[0]
		var h: float = t[1]
		var r: float = t[2]
		var trunk_h := h * 0.3
		trunks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1, trunk_h, 1)), foot + Vector3(0, trunk_h / 2.0, 0)))
		var crown_h := h - trunk_h * 0.6
		crowns.set_instance_transform(i, Transform3D(
				Basis.from_scale(Vector3(r, crown_h, r)).rotated(Vector3.UP, rng.randf() * TAU),
				foot + Vector3(0, trunk_h * 0.6 + crown_h / 2.0, 0)))
		crowns.set_instance_color(i, Color(0.16, 0.38, 0.18).lerp(Color(0.3, 0.5, 0.2), rng.randf()))
	var crown_mat := SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.FOLIAGE, -10000.0, true).duplicate()
	crown_mat.set_shader_parameter("scale", 0.6)
	var crown_instance := MultiMeshInstance3D.new()
	crown_instance.multimesh = crowns
	crown_instance.material_override = crown_mat
	parent.add_child(crown_instance)
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.25, 0.16)
	var trunk_instance := MultiMeshInstance3D.new()
	trunk_instance.multimesh = trunks
	trunk_instance.material_override = trunk_mat
	trunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trunk_instance)
