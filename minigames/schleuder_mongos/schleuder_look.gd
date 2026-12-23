extends RefCounted
## Aussehen von „Schleuder-Mongos“, alles aus Code: Boden und Stimmung je Karte (Landschaft: schleuder_kulisse.gd),
## je Bahn eine Astgabel mit Gummiband und ein abgestecktes Feld, Bauteile aus Holz, Stein und Eis, rote
## TNT-Kisten (mit Feuerball beim Explodieren) und goldene Pokale als Ziele.
## Alle Materialien entstehen beim Laden; später werden nur Positionen geändert.

const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Scenery := preload("res://minigames/schleuder_mongos/schleuder_kulisse.gd")

## Zielhilfe: so viele Punkte im Abstand von AIM_DT Sekunden.
const AIM_DOTS := 14
const AIM_DT := 0.09
## Punkte der Flugspur hinter der Figur.
const TRAIL := 18
## Gabel der Schleuder (Spitzen links und rechts der Ruhelage).
const FORK_LEFT := Vector2(-0.35, 2.15)
const FORK_RIGHT := Vector2(0.35, 2.15)

var band: Material
var gold: Material
var stone: Material
var dot: Material
var fire: Material
var core: Material
var ground: Dictionary = {} # Rules.Map -> Material
var _meshes: Dictionary = {} # Aussehen der Bauteile, je Stoff und Größe nur einmal
## Stimmung je Karte: Himmel oben, Horizont, Umgebungslicht, Sonnenfarbe, Sonnenstärke, Nebeldichte.
const MOODS := {
	Rules.Map.MEADOW: [Color(0.26, 0.56, 0.92), Color(0.8, 0.9, 0.95), Color(0.56, 0.58, 0.64), Color(1.0, 0.95, 0.84), 1.0, 0.0028],
	Rules.Map.GLACIER: [Color(0.3, 0.55, 0.92), Color(0.95, 0.87, 0.88), Color(0.56, 0.61, 0.74), Color(1.0, 0.9, 0.82), 0.95, 0.0032],
	Rules.Map.DESERT: [Color(0.25, 0.5, 0.86), Color(0.99, 0.82, 0.6), Color(0.62, 0.55, 0.52), Color(1.0, 0.86, 0.66), 1.05, 0.003],
}


func _init() -> void:
	stone = SurfaceMaterial.make(Color(0.55, 0.55, 0.58), SurfaceMaterial.Kind.STONE)
	var gold_material := StandardMaterial3D.new()
	gold_material.albedo_color = Color(1.0, 0.78, 0.2)
	gold_material.metallic = 0.85
	gold_material.roughness = 0.25
	gold_material.emission_enabled = true
	gold_material.emission = Color(1.0, 0.7, 0.15)
	gold_material.emission_energy_multiplier = 0.55
	gold = gold_material
	var band_material := StandardMaterial3D.new()
	band_material.albedo_color = Color(0.36, 0.12, 0.1)
	band_material.roughness = 0.9
	band = band_material
	dot = _plain(Color.WHITE)
	# Feuerball: wie die Zielpunkte ohne Licht (gleiche Shader-Variante), nur andere Farbe
	fire = _plain(Color(1.6, 0.62, 0.12))
	core = _plain(Color(2.0, 1.6, 0.6))
	ground[Rules.Map.MEADOW] = SurfaceMaterial.make(Color(0.42, 0.64, 0.29), SurfaceMaterial.Kind.GRASS)
	ground[Rules.Map.GLACIER] = SurfaceMaterial.make(Color(0.77, 0.85, 0.95), SurfaceMaterial.Kind.PLASTER)
	ground[Rules.Map.DESERT] = SurfaceMaterial.make(Color(0.86, 0.7, 0.45), SurfaceMaterial.Kind.DIRT)


static func _plain(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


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


## Boden und Landschaft einer Karte. lanes: Anzahl der Bahnen. Gibt die Kulisse zurück.
func build(world: Node3D, lanes: int, map := Rules.Map.MEADOW) -> Scenery:
	var last := Rules.lane_z(lanes - 1)
	box(world, Vector3(620.0, 1.0, 620.0), Vector3(25.0, -0.5, last / 2.0), ground[map]) # reicht bis hinter die Berge
	var scenery := Scenery.new()
	world.add_child(scenery)
	scenery.build_valley(map, last - 12.0, lanes)
	return scenery


## Eine Bahn: Podest mit Astgabel, Fahne in Spielerfarbe und abgestecktes Feld bis hinter das Bauwerk.
## Gibt [Bahn, Band links, Band rechts, Zielpunkte, Flugspur] zurück.
func build_lane(world: Node3D, z: float, color: Color, map := Rules.Map.MEADOW) -> Array:
	var lane := Node3D.new()
	lane.position = Vector3(0.0, 0.0, z)
	world.add_child(lane)
	var poly := LowPoly.new(3)
	var bark := Color(0.5, 0.33, 0.2)
	var plank := Color(0.72, 0.52, 0.32)
	var path: Color = [Color(0.66, 0.6, 0.36), Color(0.64, 0.75, 0.9), Color(0.76, 0.56, 0.36)][map]
	# Podest aus Bohlen, Rand in Spielerfarbe (Oberkante bei 0,25 m, dort steht die Figur)
	for k in 8:
		poly.block(Vector3(0.47, 0.16, 2.3), Vector3(-2.55 + k * 0.5, 0.165, 0.0), plank.darkened(0.08 * (k % 2)))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(4.1, 0.22, 0.16), Vector3(-0.8, 0.11, side * 1.2), color)
		poly.block(Vector3(0.16, 0.22, 2.5), Vector3(-0.8 + side * 2.05, 0.11, 0.0), color)
	# Astgabel: knorriger Stamm und zwei Arme mit Wicklung
	poly.cone(0.26, 0.17, 1.35, Vector3(0.0, 0.2, -0.3), bark, 8)
	poly.cone(0.42, 0.24, 0.3, Vector3(0.0, 0.2, -0.3), bark.darkened(0.15), 8)
	for side: float in [-1.0, 1.0]:
		poly.cone(0.17, 0.11, 0.95, Vector3(side * 0.03, 1.42, -0.3), bark.lightened(0.05), 8, Vector3(0.0, 0.0, -side * 0.38))
		poly.cone(0.15, 0.15, 0.2, Vector3(side * 0.31, 2.06, -0.3), color, 8, Vector3(0.0, 0.0, -side * 0.38))
	poly.cone(0.21, 0.21, 0.22, Vector3(0.0, 1.22, -0.3), color, 8)
	# Fahne
	poly.cone(0.06, 0.04, 3.1, Vector3(-2.4, 0.2, -0.9), plank, 6)
	poly.rock(Vector3.ONE * 0.11, Vector3(-2.4, 3.35, -0.9), Color(1.0, 0.8, 0.3), 0.0, 7)
	for k in 3:
		poly.block(Vector3(0.36, 0.62 - k * 0.1, 0.05), Vector3(-2.2 + k * 0.34, 2.88, -0.9 + 0.07 * sin(k * 1.7)), color.lightened(0.07 * (k % 2)))
	# Feld: flacher Weg, dahinter niedrige Pflöcke mit Seil
	poly.block(Vector3(27.5, 0.02, 1.7), Vector3(15.2, 0.0, 0.0), path)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(27.5, 0.03, 0.12), Vector3(15.2, 0.0, side * 0.9), color)
	for k in 10:
		var x := 2.0 + k * 3.0
		poly.cone(0.09, 0.07, 0.6, Vector3(x, 0.0, -1.7), plank, 5)
		poly.block(Vector3(0.2, 0.14, 0.2), Vector3(x, 0.62, -1.7), color)
		if k < 9:
			poly.block(Vector3(3.0, 0.05, 0.05), Vector3(x + 1.5, 0.47, -1.7), Color(0.93, 0.86, 0.7))
	poly.commit(lane)
	var band_left := box(lane, Vector3(0.08, 0.08, 1.0), Vector3.ZERO, band)
	var band_right := box(lane, Vector3(0.08, 0.08, 1.0), Vector3.ZERO, band)
	var dots := _spheres(lane, AIM_DOTS, 0.1, dot)
	var trail := _spheres(lane, TRAIL, 0.17, _plain(color.lerp(Color.WHITE, 0.45)))
	set_band([lane, band_left, band_right, dots], Rules.POUCH)
	return [lane, band_left, band_right, dots, trail]


func _spheres(lane: Node3D, count: int, radius: float, material: Material) -> Array:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var nodes: Array = []
	for i in count:
		var node := MeshInstance3D.new()
		node.mesh = sphere
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		lane.add_child(node)
		nodes.append(node)
	return nodes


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


## Flugspur: points sind die letzten Lagen der Figur (Vector2), die neueste zuletzt; leer = aus.
func show_trail(parts: Array, points: Array) -> void:
	var trail: Array = parts[4]
	for i in trail.size():
		var node: MeshInstance3D = trail[i]
		var k := points.size() - 2 - i # nicht direkt auf der Figur
		node.visible = k >= 0
		if node.visible:
			node.position = Vector3(points[k].x, points[k].y, -0.1)
			node.scale = Vector3.ONE * (1.0 - float(i) / TRAIL)


## Feuerball einer Explosion an pos (in parent): bläht sich auf und fällt wieder zusammen.
func explode(parent: Node3D, pos: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var ball := Node3D.new()
	ball.position = pos
	ball.scale = Vector3.ONE * 0.2
	parent.add_child(ball)
	for k in 9: # außen orange Ballen, davor ein heller Kern
		var puff := MeshInstance3D.new()
		puff.mesh = mesh
		puff.material_override = fire if k < 6 else core
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * k / (6.0 if k < 6 else 3.0) + 0.3
		puff.position = Vector3(cos(a) * 0.62, sin(a) * 0.62, 0.0) if k < 6 else Vector3(cos(a) * 0.24, sin(a) * 0.24, 0.5)
		puff.scale = Vector3.ONE * (0.42 + 0.1 * (k % 2))
		ball.add_child(puff)
	var tween := ball.create_tween()
	tween.tween_property(ball, "scale", Vector3.ONE * Rules.TNT_RADIUS * 0.7, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_property(ball, "scale", Vector3.ONE * 0.05, 0.35).set_ease(Tween.EASE_IN)
	tween.tween_callback(ball.queue_free)


## Ein Bauteil als Bild (Mitte im Ursprung). Pokale bekommen Fuß, Kelch, Henkel und Stern.
func make_piece(piece: Dictionary) -> Node3D:
	var size: Vector2 = piece["size"]
	var node := Node3D.new()
	if piece["mat"] != Rules.Mat.TARGET:
		var key := [piece["mat"], size]
		if not _meshes.has(key):
			_meshes[key] = _piece_mesh(piece["mat"], size)
		var body := MeshInstance3D.new()
		body.mesh = _meshes[key]
		node.add_child(body)
		return node
	var h := size.y
	box(node, Vector3(0.55, 0.12, 0.55), Vector3(0.0, -h / 2.0 + 0.06, 0.0), stone)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.07
	stem.bottom_radius = 0.12
	stem.height = 0.3
	stem.radial_segments = 8
	_golden(node, stem, Vector3(0.0, -h / 2.0 + 0.27, 0.0))
	var cup := CylinderMesh.new()
	cup.top_radius = 0.3
	cup.bottom_radius = 0.12
	cup.height = 0.42
	cup.radial_segments = 10
	_golden(node, cup, Vector3(0.0, h / 2.0 - 0.21, 0.0))
	for side: float in [-1.0, 1.0]:
		var handle := TorusMesh.new()
		handle.inner_radius = 0.06
		handle.outer_radius = 0.12
		handle.rings = 8
		handle.ring_segments = 6
		_golden(node, handle, Vector3(side * 0.31, h / 2.0 - 0.2, 0.0)).rotation.x = PI / 2.0
	for k in 2: # achtzackiger Stern vorn auf dem Kelch
		box(node, Vector3(0.17, 0.17, 0.05), Vector3(0.0, h / 2.0 - 0.18, 0.25), dot).rotation.z = k * PI / 4.0
	return node


func _golden(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = gold
	node.position = pos
	parent.add_child(node)
	return node


## Bauteil mit Rahmen, Fugen oder Schliff. Der Umriss von vorn bleibt genau size (so groß wie der Körper auf dem
## Server); Verzierungen stehen nur nach vorn und hinten ein wenig vor.
func _piece_mesh(mat: int, size: Vector2) -> Mesh:
	var holder := Node3D.new()
	var poly := LowPoly.new(int(size.x * 100.0) + int(size.y * 10.0))
	var rim := minf(0.13, minf(size.x, size.y) * 0.24)
	var tones: Array = { Rules.Mat.WOOD: [Color(0.76, 0.54, 0.31), Color(0.56, 0.37, 0.2)],
			Rules.Mat.STONE: [Color(0.56, 0.57, 0.63), Color(0.72, 0.73, 0.78)],
			Rules.Mat.ICE: [Color(0.46, 0.78, 0.98), Color(0.86, 0.97, 1.0)],
			Rules.Mat.TNT: [Color(0.84, 0.16, 0.12), Color(0.98, 0.85, 0.5)] }[mat]
	var face: Color = tones[0]
	var edge: Color = tones[1]
	poly.block(Vector3(size.x, size.y, 0.96), Vector3.ZERO, face)
	for z: float in [-0.485, 0.485]: # Rahmen vorn und hinten
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(rim, size.y, 0.05), Vector3(side * (size.x - rim) / 2.0, 0.0, z), edge)
			poly.block(Vector3(size.x - rim * 2.0, rim, 0.05), Vector3(0.0, side * (size.y - rim) / 2.0, z), edge.darkened(0.06))
	var inner := size - Vector2.ONE * rim * 2.0
	var thin := minf(inner.x, inner.y)
	var flat := inner.x >= inner.y
	match mat:
		Rules.Mat.WOOD: # Maserung längs, Nägel in den Ecken; große Kisten mit Strebe
			if thin > 0.5:
				poly.block(Vector3(inner.length() * 0.92, rim, 0.03), Vector3(0, 0, 0.485), edge.lightened(0.08), Vector3(0, 0, atan2(inner.y, inner.x)))
			else:
				for k in 2:
					var shift := (k - 0.5) * thin * 0.45
					var grain := maxf(inner.x, inner.y) * (0.8 - 0.2 * k)
					poly.block(Vector3(grain, 0.025, 0.02) if flat else Vector3(0.025, grain, 0.02),
							Vector3(0, shift, 0.48) if flat else Vector3(shift, 0, 0.48), face.darkened(0.2))
			for x: float in [-1.0, 1.0]:
				for y: float in [-1.0, 1.0]:
					poly.block(Vector3(0.05, 0.05, 0.02), Vector3(x * (size.x - rim) / 2.0, y * (size.y - rim) / 2.0, 0.515), Color(0.3, 0.27, 0.27))
		Rules.Mat.STONE: # hellere und dunklere Flecken
			for k in 3:
				poly.block(Vector3(inner.x * 0.24, minf(0.12, inner.y * 0.2), 0.02),
						Vector3(poly.rng.randf_range(-0.3, 0.3) * inner.x, (k - 1) * 0.3 * inner.y, 0.48), face.darkened(0.12) if k % 2 else face.lightened(0.1))
		Rules.Mat.ICE: # schräge Glanzstreifen
			var center := Vector3(-inner.x * 0.2, 0, 0.48) if flat else Vector3(0, inner.y * 0.2, 0.48)
			for k in 2:
				var shift := (k * 0.22 - 0.1) * thin
				poly.block(Vector3(thin * (0.75 - 0.25 * k), 0.05, 0.02), center + Vector3(shift, -shift, 0), Color(0.95, 1.0, 1.0), Vector3(0, 0, PI / 4.0))
		Rules.Mat.TNT: # Flammenzeichen und Zündschnur mit Glut
			poly.block(Vector3(thin * 0.44, thin * 0.44, 0.03), Vector3(0, 0, 0.485), Color(1.0, 0.72, 0.2), Vector3(0, 0, PI / 4.0))
			poly.block(Vector3(thin * 0.22, thin * 0.22, 0.04), Vector3(0, -thin * 0.05, 0.49), Color(1.0, 0.95, 0.7), Vector3(0, 0, PI / 4.0))
			poly.block(Vector3(0.05, 0.22, 0.05), Vector3(0.1, size.y / 2.0 + 0.1, 0.0), Color(0.3, 0.2, 0.14), Vector3(0, 0, -0.25))
			poly.block(Vector3.ONE * 0.11, Vector3(0.13, size.y / 2.0 + 0.24, 0.0), Color(2.2, 1.1, 0.3), Vector3(0.6, 0.6, 0), true)
	var mesh := poly.commit(holder).mesh
	holder.free()
	return mesh
