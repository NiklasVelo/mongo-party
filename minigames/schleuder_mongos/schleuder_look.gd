extends RefCounted
## Aussehen von „Schleuder-Mongos“, alles aus Code: Gelände und Stimmung je Karte (Wiese, Gletscher, Wüste),
## je Bahn eine Holzschleuder mit Gummiband, Bauteile aus Holz, Stein und Eis, rote TNT-Kisten (mit
## Feuerball beim Explodieren) und goldene Pokale als Ziele.
## Alle Materialien entstehen beim Laden; später werden nur Positionen geändert.

const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")

## Zielhilfe: so viele Punkte im Abstand von AIM_DT Sekunden.
const AIM_DOTS := 14
const AIM_DT := 0.09
## Gabel der Schleuder (Spitzen links und rechts der Ruhelage).
const FORK_LEFT := Vector2(-0.35, 2.15)
const FORK_RIGHT := Vector2(0.35, 2.15)

var materials: Dictionary = {} # Rules.Mat -> Material
var wood: Material
var band: Material
var gold: Material
var dot: Material
var tnt_band: Material
var fire: Material
var grass: Material
var dirt: Material
var rock: Material
## Je Karte: Boden, Hügel, Stamm/Sockel, Krone/Spitze (Rules.Map -> Array[Material])
var scenery: Dictionary = {}
## Stimmung je Karte: Himmel oben, Horizont, Umgebungslicht, Sonnenfarbe, Sonnenstärke, Nebeldichte.
const MOODS := {
	Rules.Map.MEADOW: [Color(0.36, 0.6, 0.9), Color(0.78, 0.86, 0.92), Color(0.55, 0.57, 0.62), Color(1.0, 0.97, 0.9), 0.9, 0.005],
	Rules.Map.GLACIER: [Color(0.5, 0.68, 0.9), Color(0.88, 0.93, 0.98), Color(0.62, 0.68, 0.78), Color(0.85, 0.92, 1.0), 0.8, 0.012],
	Rules.Map.DESERT: [Color(0.3, 0.52, 0.85), Color(0.96, 0.82, 0.6), Color(0.66, 0.58, 0.5), Color(1.0, 0.86, 0.66), 1.1, 0.004],
}


func _init() -> void:
	wood = SurfaceMaterial.make(Color(0.58, 0.4, 0.22), SurfaceMaterial.Kind.WOOD)
	materials[Rules.Mat.WOOD] = SurfaceMaterial.make(Color(0.72, 0.52, 0.3), SurfaceMaterial.Kind.WOOD)
	materials[Rules.Mat.STONE] = SurfaceMaterial.make(Color(0.55, 0.55, 0.58), SurfaceMaterial.Kind.STONE)
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.62, 0.85, 1.0)
	ice.roughness = 0.15
	ice.metallic_specular = 0.9
	materials[Rules.Mat.ICE] = ice
	var gold_material := StandardMaterial3D.new()
	gold_material.albedo_color = Color(1.0, 0.78, 0.2)
	gold_material.metallic = 0.85
	gold_material.roughness = 0.25
	gold_material.emission_enabled = true
	gold_material.emission = Color(1.0, 0.7, 0.15)
	gold_material.emission_energy_multiplier = 0.35
	gold = gold_material
	materials[Rules.Mat.TARGET] = gold
	var band_material := StandardMaterial3D.new()
	band_material.albedo_color = Color(0.25, 0.12, 0.08)
	band_material.roughness = 0.9
	band = band_material
	var dot_material := StandardMaterial3D.new()
	dot_material.albedo_color = Color(1.0, 1.0, 1.0)
	dot_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot = dot_material
	var tnt := StandardMaterial3D.new()
	tnt.albedo_color = Color(0.82, 0.12, 0.08)
	tnt.roughness = 0.7
	materials[Rules.Mat.TNT] = tnt
	var tnt_band_material := StandardMaterial3D.new()
	tnt_band_material.albedo_color = Color(0.95, 0.85, 0.55)
	tnt_band_material.roughness = 0.8
	tnt_band = tnt_band_material
	# Feuerball: wie die Zielpunkte ohne Licht (gleiche Shader-Variante), nur andere Farbe
	var fire_material := StandardMaterial3D.new()
	fire_material.albedo_color = Color(1.0, 0.55, 0.1)
	fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire = fire_material
	grass = SurfaceMaterial.make(Color(0.4, 0.62, 0.28), SurfaceMaterial.Kind.GRASS)
	dirt = SurfaceMaterial.make(Color(0.45, 0.36, 0.25), SurfaceMaterial.Kind.DIRT)
	var snow := SurfaceMaterial.make(Color(0.9, 0.93, 0.97), SurfaceMaterial.Kind.PLASTER)
	var sand := SurfaceMaterial.make(Color(0.86, 0.72, 0.47), SurfaceMaterial.Kind.DIRT)
	rock = SurfaceMaterial.make(Color(0.5, 0.5, 0.52), SurfaceMaterial.Kind.STONE)
	scenery[Rules.Map.MEADOW] = [grass, SurfaceMaterial.make(Color(0.34, 0.55, 0.26), SurfaceMaterial.Kind.GRASS),
			wood, SurfaceMaterial.make(Color(0.25, 0.5, 0.22), SurfaceMaterial.Kind.FOLIAGE)]
	scenery[Rules.Map.GLACIER] = [snow, SurfaceMaterial.make(Color(0.78, 0.86, 0.95), SurfaceMaterial.Kind.PLASTER),
			wood, SurfaceMaterial.make(Color(0.16, 0.34, 0.24), SurfaceMaterial.Kind.FOLIAGE)]
	scenery[Rules.Map.DESERT] = [sand, SurfaceMaterial.make(Color(0.8, 0.64, 0.4), SurfaceMaterial.Kind.DIRT),
			SurfaceMaterial.make(Color(0.3, 0.55, 0.28), SurfaceMaterial.Kind.FOLIAGE), sand]


static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


## Himmel, Licht und Nebel passend zur Karte (nur Werte, keine neuen Material-Features).
static func apply_mood(env: Environment, sun: DirectionalLight3D, map: int) -> void:
	var mood: Array = MOODS[map]
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	if sky:
		sky.sky_top_color = mood[0]
		sky.sky_horizon_color = mood[1]
		sky.ground_horizon_color = mood[1]
	env.ambient_light_color = mood[2]
	env.fog_light_color = mood[1]
	env.fog_density = mood[5]
	sun.light_color = mood[3]
	sun.light_energy = mood[4]


## Gelände einer Karte: Boden, Hügel im Hintergrund und Bäume (Wiese), Tannen und Felsen (Gletscher)
## oder Kakteen und Felsen (Wüste). lanes: Anzahl der Bahnen.
func build(world: Node3D, lanes: int, map := Rules.Map.MEADOW) -> Node3D:
	var root := Node3D.new()
	root.name = "Gelaende%d" % map
	world.add_child(root)
	var mats: Array = scenery[map]
	var depth := maxf(lanes, 1) * Rules.LANE_GAP + 100.0
	var center_z := Rules.lane_z(lanes - 1) / 2.0
	box(root, Vector3(220.0, 1.0, depth), Vector3(25.0, -0.5, center_z), mats[0]) # breit genug für den Überblick
	var rng := RandomNumberGenerator.new()
	rng.seed = 2128 + map
	var back_z := Rules.lane_z(lanes - 1) - 18.0
	for i in 9:
		var mesh := SphereMesh.new()
		var r := rng.randf_range(10.0, 18.0)
		mesh.radius = r
		mesh.height = r * (0.7 if map == Rules.Map.DESERT else 1.6 if map == Rules.Map.GLACIER else 1.2)
		mesh.radial_segments = 10
		mesh.rings = 5
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mats[1]
		node.position = Vector3(-20.0 + i * 11.0 + rng.randf_range(-3.0, 3.0), -r * 0.25, back_z - rng.randf_range(0.0, 12.0))
		root.add_child(node)
	for i in 14:
		var spot := Node3D.new()
		spot.position = Vector3(rng.randf_range(-15.0, 65.0), 0.0, back_z + rng.randf_range(2.0, 9.0))
		root.add_child(spot)
		match map:
			Rules.Map.GLACIER when i % 4 == 3: # Fels mit Schneehaube
				var size := rng.randf_range(1.0, 2.2)
				box(spot, Vector3(size * 1.3, size, size), Vector3(0.0, size / 2.0, 0.0), rock).rotation.y = rng.randf_range(0.0, PI)
				box(spot, Vector3(size * 1.1, 0.25, size * 0.9), Vector3(0.0, size + 0.1, 0.0), mats[0])
			Rules.Map.DESERT when i % 3 == 0: # Felsbrocken
				var size := rng.randf_range(0.8, 2.0)
				box(spot, Vector3(size * 1.5, size * 0.8, size), Vector3(0.0, size * 0.4, 0.0), rock).rotation.y = rng.randf_range(0.0, PI)
			Rules.Map.GLACIER: # Tanne: Stamm und drei Kegel
				box(spot, Vector3(0.3, 1.2, 0.3), Vector3(0.0, 0.6, 0.0), mats[2])
				for k in 3:
					var cone := CylinderMesh.new()
					cone.top_radius = 0.0
					cone.bottom_radius = 1.5 - k * 0.4
					cone.height = 1.6
					cone.radial_segments = 8
					var layer := MeshInstance3D.new()
					layer.mesh = cone
					layer.material_override = mats[3]
					layer.position = Vector3(0.0, 1.6 + k * 0.9, 0.0)
					spot.add_child(layer)
			Rules.Map.DESERT: # Kaktus mit zwei Armen
				var height := rng.randf_range(1.6, 3.2)
				box(spot, Vector3(0.45, height, 0.45), Vector3(0.0, height / 2.0, 0.0), mats[2])
				for side: float in [-1.0, 1.0]:
					var arm_y := height * rng.randf_range(0.4, 0.7)
					box(spot, Vector3(0.6, 0.3, 0.3), Vector3(side * 0.5, arm_y, 0.0), mats[2])
					box(spot, Vector3(0.3, 0.9, 0.3), Vector3(side * 0.7, arm_y + 0.45, 0.0), mats[2])
			_: # Laubbaum
				box(spot, Vector3(0.4, 2.0, 0.4), Vector3(0.0, 1.0, 0.0), mats[2])
				var crown := SphereMesh.new()
				crown.radius = rng.randf_range(1.1, 1.7)
				crown.height = crown.radius * 2.2
				crown.radial_segments = 8
				crown.rings = 4
				var leaves := MeshInstance3D.new()
				leaves.mesh = crown
				leaves.material_override = mats[3]
				leaves.position = Vector3(0.0, 2.6 + crown.radius * 0.6, 0.0)
				spot.add_child(leaves)
	return root


## Eine Bahn: Schleuder und Erdhügel, auf dem sie steht. Gibt [Bahn, Band links, Band rechts, Zielpunkte] zurück.
func build_lane(world: Node3D, z: float, color: Color) -> Array:
	var lane := Node3D.new()
	lane.position = Vector3(0.0, 0.0, z)
	world.add_child(lane)
	box(lane, Vector3(4.0, 0.25, 2.4), Vector3(-0.8, 0.12, 0.0), dirt)
	# Holzgabel: Stamm und zwei Arme
	box(lane, Vector3(0.28, 1.4, 0.28), Vector3(0.0, 0.7, -0.3), wood)
	var left := box(lane, Vector3(0.22, 1.0, 0.22), Vector3(-0.2, 1.75, -0.3), wood)
	left.rotation.z = 0.35
	var right := box(lane, Vector3(0.22, 1.0, 0.22), Vector3(0.2, 1.75, -0.3), wood)
	right.rotation.z = -0.35
	# Fähnchen in Spielerfarbe hinter der Schleuder
	box(lane, Vector3(0.06, 2.6, 0.06), Vector3(-2.4, 1.3, -0.6), wood)
	var flag_material := SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)
	box(lane, Vector3(0.7, 0.45, 0.04), Vector3(-2.05, 2.35, -0.6), flag_material)
	var band_left := box(lane, Vector3(0.08, 0.08, 1.0), Vector3.ZERO, band)
	var band_right := box(lane, Vector3(0.08, 0.08, 1.0), Vector3.ZERO, band)
	var dots: Array = []
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	sphere.radial_segments = 6
	sphere.rings = 3
	for i in AIM_DOTS:
		var node := MeshInstance3D.new()
		node.mesh = sphere
		node.material_override = dot
		node.visible = false
		lane.add_child(node)
		dots.append(node)
	set_band([lane, band_left, band_right, dots], Rules.POUCH)
	return [lane, band_left, band_right, dots]


## Gummiband von den Gabelspitzen zur Figur (Position in der Bahn).
func set_band(parts: Array, pouch: Vector2) -> void:
	for i in 2:
		var node: MeshInstance3D = parts[1 + i]
		var tip := FORK_LEFT if i == 0 else FORK_RIGHT
		var from := Vector3(tip.x, tip.y, -0.3 + (0.25 if i == 0 else -0.25))
		var to := Vector3(pouch.x, pouch.y, 0.0)
		var length := maxf(0.05, from.distance_to(to))
		node.position = (from + to) / 2.0
		node.scale = Vector3(1.0, 1.0, length)
		if length > 0.06:
			node.look_at_from_position(node.position, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)


## Zielhilfe zeigen (points in Bahn-Koordinaten) oder ausblenden (leer).
func show_aim(parts: Array, points: PackedVector2Array) -> void:
	var dots: Array = parts[3]
	for i in dots.size():
		var node: MeshInstance3D = dots[i]
		node.visible = i < points.size()
		if node.visible:
			node.position = Vector3(points[i].x, points[i].y, 0.0)
			node.scale = Vector3.ONE * (1.0 - 0.04 * i)


## Feuerball einer Explosion an pos (in parent): bläht sich auf und fällt wieder zusammen.
func explode(parent: Node3D, pos: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var ball := MeshInstance3D.new()
	ball.mesh = mesh
	ball.material_override = fire
	ball.position = pos
	ball.scale = Vector3.ONE * 0.2
	parent.add_child(ball)
	var tween := ball.create_tween()
	tween.tween_property(ball, "scale", Vector3.ONE * Rules.TNT_RADIUS * 0.7, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_property(ball, "scale", Vector3.ONE * 0.05, 0.35).set_ease(Tween.EASE_IN)
	tween.tween_callback(ball.queue_free)


## Ein Bauteil als Bild (Mitte im Ursprung). Pokale bekommen Fuß, Kelch und Henkel.
func make_piece(piece: Dictionary) -> Node3D:
	var size: Vector2 = piece["size"]
	var node := Node3D.new()
	if piece["mat"] == Rules.Mat.TNT: # rote Kiste mit hellen Banderolen und Zündschnur
		box(node, Vector3(size.x, size.y, 1.0), Vector3.ZERO, materials[Rules.Mat.TNT])
		for y: float in [-size.y * 0.28, size.y * 0.28]:
			box(node, Vector3(size.x + 0.02, size.y * 0.12, 1.02), Vector3(0.0, y, 0.0), tnt_band)
		box(node, Vector3(0.05, 0.25, 0.05), Vector3(0.1, size.y / 2.0 + 0.12, 0.0), band)
		return node
	if piece["mat"] != Rules.Mat.TARGET:
		box(node, Vector3(size.x, size.y, 1.0), Vector3.ZERO, materials[piece["mat"]])
		return node
	var h := size.y
	box(node, Vector3(0.55, 0.12, 0.55), Vector3(0.0, -h / 2.0 + 0.06, 0.0), materials[Rules.Mat.STONE])
	var stem := CylinderMesh.new()
	stem.top_radius = 0.07
	stem.bottom_radius = 0.12
	stem.height = 0.3
	stem.radial_segments = 8
	var stem_node := MeshInstance3D.new()
	stem_node.mesh = stem
	stem_node.material_override = gold
	stem_node.position = Vector3(0.0, -h / 2.0 + 0.27, 0.0)
	node.add_child(stem_node)
	var cup := CylinderMesh.new()
	cup.top_radius = 0.3
	cup.bottom_radius = 0.12
	cup.height = 0.42
	cup.radial_segments = 10
	var cup_node := MeshInstance3D.new()
	cup_node.mesh = cup
	cup_node.material_override = gold
	cup_node.position = Vector3(0.0, h / 2.0 - 0.21, 0.0)
	node.add_child(cup_node)
	for side: float in [-1.0, 1.0]:
		var handle := TorusMesh.new()
		handle.inner_radius = 0.06
		handle.outer_radius = 0.12
		handle.rings = 8
		handle.ring_segments = 6
		var handle_node := MeshInstance3D.new()
		handle_node.mesh = handle
		handle_node.material_override = gold
		handle_node.position = Vector3(side * 0.31, h / 2.0 - 0.2, 0.0)
		handle_node.rotation.x = PI / 2.0
		node.add_child(handle_node)
	return node
