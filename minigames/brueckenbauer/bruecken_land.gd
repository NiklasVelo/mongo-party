extends RefCounted
## Landschaften von „Brückenbauer“: je Karte Schlucht, Boden, Licht und Himmel, je Spieler eine Spur mit Straße,
## Ankern, Felssäulen, Eisbogen oder Ballons. Bäume, Berge, Wasserfälle usw. stehen in bruecken_deko.gd und, ab der siebten
## Karte, in bruecken_biome.gd; was dort die Anker trägt (Urwaldriesen, Pilze, Kräne …), in bruecken_anker.gd.
## Alles aus Code mit fester Saat, also auf jedem Rechner gleich.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")
const Deko := preload("res://minigames/brueckenbauer/bruecken_deko.gd")
const Biome := preload("res://minigames/brueckenbauer/bruecken_biome.gd")
const Anker := preload("res://minigames/brueckenbauer/bruecken_anker.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const FluidShader := preload("res://minigames/brueckenbauer/bruecken_fluss.gdshader")

## Farben je Karte: oben auf der Kante, zwei Gesteinsschichten, Boden der Schlucht, Himmel, Horizont, Sonne, Umgebungslicht.
## Dazu, wo nötig: splash (Ton beim Aufprall, sonst „platsch“), fog (Nebeldichte), plain (einfarbiger Himmel ohne Wolken)
## und dry (Boden aus Staub statt Fluss).
const LOOKS := {
	"wald": { "top": Color(0.36, 0.6, 0.24), "rock": [Color(0.52, 0.47, 0.42), Color(0.44, 0.39, 0.35)], "floor": Color(0.45, 0.4, 0.32),
		"sky": Color(0.3, 0.55, 0.9), "horizon": Color(0.78, 0.87, 0.93), "sun": Color(1.0, 0.94, 0.82), "ambient": Color(0.56, 0.6, 0.66),
		"fluid": Color(0.16, 0.48, 0.68), "foam": Color(0.8, 0.94, 1.0), "glow": 0.0 },
	"wasserfall": { "top": Color(0.25, 0.55, 0.32), "rock": [Color(0.4, 0.44, 0.5), Color(0.32, 0.36, 0.42)], "floor": Color(0.32, 0.36, 0.38),
		"sky": Color(0.2, 0.5, 0.75), "horizon": Color(0.75, 0.9, 0.9), "sun": Color(1.0, 0.97, 0.88), "ambient": Color(0.52, 0.62, 0.68),
		"fluid": Color(0.12, 0.5, 0.62), "foam": Color(0.92, 1.0, 1.0), "glow": 0.0 },
	"vulkan": { "top": Color(0.3, 0.25, 0.27), "rock": [Color(0.27, 0.21, 0.24), Color(0.2, 0.15, 0.18)], "floor": Color(0.16, 0.1, 0.11),
		"sky": Color(0.22, 0.08, 0.14), "horizon": Color(0.9, 0.38, 0.2), "sun": Color(1.0, 0.72, 0.5), "ambient": Color(0.62, 0.44, 0.44),
		"fluid": Color(0.85, 0.2, 0.03), "foam": Color(1.0, 0.82, 0.25), "glow": 1.8, "splash": "lava" },
	"eis": { "top": Color(0.92, 0.96, 1.0), "rock": [Color(0.56, 0.76, 0.9), Color(0.42, 0.62, 0.82)], "floor": Color(0.5, 0.68, 0.82),
		"sky": Color(0.24, 0.42, 0.72), "horizon": Color(0.86, 0.9, 1.0), "sun": Color(1.0, 0.95, 0.95), "ambient": Color(0.62, 0.7, 0.82),
		"fluid": Color(0.1, 0.3, 0.5), "foam": Color(0.85, 0.96, 1.0), "glow": 0.0 },
	"wueste": { "top": Color(0.9, 0.68, 0.4), "rock": [Color(0.82, 0.46, 0.27), Color(0.68, 0.35, 0.22)], "floor": Color(0.78, 0.55, 0.34),
		"sky": Color(0.26, 0.56, 0.84), "horizon": Color(1.0, 0.86, 0.66), "sun": Color(1.0, 0.9, 0.7), "ambient": Color(0.66, 0.58, 0.52),
		"fluid": Color(0.2, 0.55, 0.55), "foam": Color(0.85, 1.0, 0.95), "glow": 0.0 },
	"himmel": { "top": Color(0.46, 0.76, 0.4), "rock": [Color(0.62, 0.5, 0.56), Color(0.5, 0.4, 0.5)], "floor": Color(0.5, 0.4, 0.5),
		"sky": Color(0.34, 0.5, 0.92), "horizon": Color(1.0, 0.8, 0.84), "sun": Color(1.0, 0.9, 0.84), "ambient": Color(0.66, 0.62, 0.74),
		"fluid": Color.WHITE, "foam": Color.WHITE, "glow": 0.0, "splash": "faellt" },
	"dschungel": { "top": Color(0.24, 0.52, 0.17), "rock": [Color(0.42, 0.4, 0.27), Color(0.33, 0.33, 0.22)], "floor": Color(0.3, 0.3, 0.18),
		"sky": Color(0.22, 0.55, 0.62), "horizon": Color(0.74, 0.9, 0.72), "sun": Color(1.0, 0.95, 0.74), "ambient": Color(0.52, 0.62, 0.5),
		"fluid": Color(0.24, 0.43, 0.24), "foam": Color(0.5, 0.68, 0.42), "glow": 0.0, "fog": 0.007 },
	"magma": { "top": Color(0.32, 0.29, 0.42), "rock": [Color(0.38, 0.34, 0.5), Color(0.29, 0.25, 0.4)], "floor": Color(0.12, 0.08, 0.1),
		"sky": Color(0.07, 0.03, 0.07), "horizon": Color(0.24, 0.09, 0.09), "sun": Color(1.0, 0.72, 0.46), "ambient": Color(0.74, 0.56, 0.6),
		"fluid": Color(1.0, 0.46, 0.04), "foam": Color(1.0, 0.93, 0.5), "glow": 2.0, "splash": "lava", "plain": true },
	"riff": { "top": Color(0.97, 0.88, 0.65), "rock": [Color(0.9, 0.72, 0.58), Color(0.8, 0.58, 0.52)], "floor": Color(0.9, 0.8, 0.6),
		"sky": Color(0.14, 0.54, 0.94), "horizon": Color(0.8, 0.95, 1.0), "sun": Color(1.0, 0.97, 0.86), "ambient": Color(0.6, 0.66, 0.7),
		"fluid": Color(0.04, 0.64, 0.68), "foam": Color(0.62, 0.95, 0.93), "glow": 0.0 },
	"pilze": { "top": Color(0.2, 0.44, 0.42), "rock": [Color(0.5, 0.42, 0.64), Color(0.4, 0.33, 0.54)], "floor": Color(0.2, 0.18, 0.3),
		"sky": Color(0.13, 0.1, 0.34), "horizon": Color(0.58, 0.38, 0.68), "sun": Color(0.86, 0.78, 1.0), "ambient": Color(0.6, 0.54, 0.8),
		"fluid": Color(0.1, 0.6, 0.62), "foam": Color(0.6, 1.0, 0.95), "glow": 0.5, "fog": 0.006 },
	"kirsch": { "top": Color(0.52, 0.74, 0.38), "rock": [Color(0.62, 0.58, 0.6), Color(0.52, 0.48, 0.52)], "floor": Color(0.5, 0.46, 0.42),
		"sky": Color(0.42, 0.66, 0.95), "horizon": Color(1.0, 0.88, 0.92), "sun": Color(1.0, 0.95, 0.88), "ambient": Color(0.64, 0.6, 0.66),
		"fluid": Color(0.24, 0.58, 0.72), "foam": Color(0.94, 1.0, 1.0), "glow": 0.0 },
	"moor": { "top": Color(0.32, 0.37, 0.21), "rock": [Color(0.42, 0.37, 0.29), Color(0.34, 0.3, 0.25)], "floor": Color(0.2, 0.19, 0.13),
		"sky": Color(0.2, 0.26, 0.3), "horizon": Color(0.52, 0.6, 0.52), "sun": Color(0.86, 0.95, 0.84), "ambient": Color(0.5, 0.57, 0.52),
		"fluid": Color(0.15, 0.24, 0.12), "foam": Color(0.42, 0.56, 0.28), "glow": 0.0, "fog": 0.016 },
	"stadt": { "top": Color(0.44, 0.44, 0.5), "rock": [Color(0.5, 0.36, 0.34), Color(0.4, 0.3, 0.32)], "floor": Color(0.2, 0.2, 0.24),
		"sky": Color(0.22, 0.2, 0.46), "horizon": Color(1.0, 0.62, 0.46), "sun": Color(1.0, 0.78, 0.6), "ambient": Color(0.58, 0.53, 0.68),
		"fluid": Color(1.0, 1.0, 1.0), "foam": Color(0.6, 0.58, 0.6), "glow": 0.0, "splash": "kart_crash" },
	"zucker": { "top": Color(1.0, 0.76, 0.87), "rock": [Color(0.68, 0.44, 0.28), Color(0.98, 0.89, 0.76)], "floor": Color(0.5, 0.3, 0.2),
		"sky": Color(0.5, 0.78, 1.0), "horizon": Color(1.0, 0.9, 0.95), "sun": Color(1.0, 0.96, 0.9), "ambient": Color(0.68, 0.62, 0.66),
		"fluid": Color(0.36, 0.18, 0.09), "foam": Color(0.66, 0.42, 0.26), "glow": 0.0 },
	"mond": { "top": Color(0.68, 0.68, 0.72), "rock": [Color(0.54, 0.54, 0.6), Color(0.44, 0.44, 0.5)], "floor": Color(0.6, 0.6, 0.65),
		"sky": Color(0.012, 0.012, 0.03), "horizon": Color(0.012, 0.012, 0.03), "sun": Color(1.0, 0.98, 0.94), "ambient": Color(0.46, 0.48, 0.58),
		"fluid": Color(0.5, 0.5, 0.5), "foam": Color(0.78, 0.78, 0.82), "glow": 0.0, "splash": "landung", "plain": true, "dry": true, "fog": 0.0 },
	"tempel": { "top": Color(0.66, 0.7, 0.38), "rock": [Color(0.93, 0.88, 0.79), Color(0.82, 0.75, 0.66)], "floor": Color(0.7, 0.66, 0.55),
		"sky": Color(0.16, 0.46, 0.94), "horizon": Color(0.88, 0.95, 1.0), "sun": Color(1.0, 0.96, 0.85), "ambient": Color(0.62, 0.65, 0.7),
		"fluid": Color(0.05, 0.34, 0.72), "foam": Color(0.92, 0.98, 1.0), "glow": 0.0 },
}

var map: Dictionary
var look: Dictionary
var deko: Deko
## Hier liegt die Oberfläche des Flusses bzw. der Lava; hinein fällt alles, was abstürzt.
var fluid_y := 0.0
var back_z := 0.0
var front_z := 0.0


func build(world: Node3D, p_map: Dictionary, lanes: int) -> void:
	map = p_map
	look = LOOKS[map["id"]]
	fluid_y = map["bottom"] * Rules.STEP_Y - 0.4
	front_z = Rules.lane_z(lanes - 1, lanes) + 16.0
	back_z = Rules.lane_z(0, lanes) - 70.0
	if map["id"] == "himmel":
		fluid_y = -16.0
		_build_islands(world, lanes)
	elif map["id"] == "stadt":
		fluid_y = -21.0 # die Straße tief unten; ihre Häuser baut bruecken_biome.gd
	else:
		_build_canyon(world)
		if not look.get("dry", false):
			_build_fluid(world)
	deko = Biome.new()
	deko.build(world, self, lanes)


## Himmel, Sonne und Umgebungslicht der Karte (environment gehört dieser Runde allein, siehe brueckenbauer.gd).
func light(environment: Environment, sun: DirectionalLight3D) -> void:
	var sky: ProceduralSkyMaterial = environment.sky.sky_material
	sky.sky_top_color = look["sky"]
	sky.sky_horizon_color = look["horizon"]
	sky.ground_horizon_color = look["horizon"]
	sky.ground_bottom_color = look["horizon"].lerp(look["sky"], 0.35)
	environment.ambient_light_color = look["ambient"]
	environment.fog_light_color = look["horizon"]
	environment.fog_density = look.get("fog", 0.0045)
	if look.get("plain", false): # Höhle und Weltall: keine Wolken
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = look["sky"]
	sun.light_color = look["sun"]


# --- Schlucht ---------------------------------------------------------------------------

## Querschnitt von links nach rechts: Hochfläche, Felswand, Boden, Felswand, Hochfläche.
func _profile() -> Array[Vector2]:
	var span := Rules.span(map)
	var goal: float = map["goal"] * Rules.STEP_Y
	var low := fluid_y + (0.35 if look.get("dry", false) else -0.9)
	var result: Array[Vector2] = []
	for x: float in [-60.0, -42.0, -28.0, -18.0, -11.0, -6.0, -2.5]:
		result.append(Vector2(x, 0.0))
	result.append(Vector2(0.0, 0.0))
	for i in range(1, 5):
		result.append(Vector2(-0.12, low * i / 5.0))
	result.append(Vector2(0.9, low * 0.93))
	result.append(Vector2(span * 0.35, low - 0.3))
	result.append(Vector2(span * 0.65, low - 0.3))
	result.append(Vector2(span - 0.9, low * 0.93))
	for i in range(4, 0, -1):
		result.append(Vector2(span + 0.12, lerpf(goal, low, i / 5.0)))
	result.append(Vector2(span, goal))
	for x: float in [2.5, 6.0, 11.0, 18.0, 28.0, 42.0, 60.0]:
		result.append(Vector2(span + x, goal))
	return result


func _build_canyon(world: Node3D) -> void:
	var poly := Poly.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 815
	var profile := _profile()
	var span := Rules.span(map)
	var rows := int((front_z - back_z) / 2.6)
	var last: Array[Vector3] = []
	for r in rows + 1:
		var z := lerpf(back_z, front_z, float(r) / rows)
		var line: Array[Vector3] = []
		for p in profile:
			var at := Vector3(p.x, p.y, z)
			var outside := maxf(-p.x, p.x - span)
			if outside > 9.0: # Hügel weit weg von der Straße
				at.y += (outside - 9.0) * 0.09 * (1.0 + sin(z * 0.17 + p.x * 0.3)) + rng.randf_range(-0.4, 0.4)
			elif outside < 0.3 and absf(outside) > 0.01: # Felswand: nur vom Abgrund weg verbeult
				var push := rng.randf_range(0.0, 0.55)
				at.x += -push if p.x < span / 2.0 else push
				at.y += rng.randf_range(-0.25, 0.25)
				if outside < -0.5:
					at.x = p.x + rng.randf_range(-0.6, 0.6)
			at.z += rng.randf_range(-0.7, 0.7) if absf(outside) > 0.01 else 0.0
			line.append(at)
		for i in range(1, line.size()):
			if last.is_empty():
				break
			var middle := (last[i - 1] + last[i] + line[i] + line[i - 1]) / 4.0
			var normal := (line[i] - last[i - 1]).cross(last[i] - last[i - 1]).normalized()
			poly.quad(last[i - 1], last[i], line[i], line[i - 1], _ground_color(middle, normal, rng))
		last = line
	poly.commit(world)


func _ground_color(at: Vector3, normal: Vector3, rng: RandomNumberGenerator) -> Color:
	var color: Color
	if normal.y > 0.62:
		color = look["top"] if at.y > fluid_y + 1.2 else look["floor"]
	else: # waagerechte Gesteinsschichten
		color = look["rock"][posmod(floori(at.y * 0.9), 2)]
	return color.lightened(rng.randf_range(0.0, 0.07)).darkened(rng.randf_range(0.0, 0.07))


func _build_fluid(world: Node3D) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(Rules.span(map) + 2.0, front_z - back_z)
	mesh.subdivide_width = 10
	mesh.subdivide_depth = 60
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = fluid_material(0.0)
	node.position = Vector3(Rules.span(map) / 2.0, fluid_y, (front_z + back_z) / 2.0)
	world.add_child(node)


## fall 0 = Fluss (fließt nach vorn), 1 = Wasserfall (stürzt nach unten).
func fluid_material(fall: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FluidShader
	material.set_shader_parameter(&"deep", look["fluid"])
	material.set_shader_parameter(&"foam", look["foam"])
	material.set_shader_parameter(&"glow", look["glow"])
	material.set_shader_parameter(&"fall", fall)
	return material


## Himmelsinseln: zwei schwebende Klötze aus Wiese und Fels, je Reihe von Spuren verbunden.
func _build_islands(world: Node3D, lanes: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var poly := Poly.new()
	var span := Rules.span(map)
	var goal: float = map["goal"] * Rules.STEP_Y
	var depth := lanes * Rules.LANE_GAP + 6.0
	for side: float in [-1.0, 1.0]:
		var edge := 0.0 if side < 0.0 else span
		var top := 0.0 if side < 0.0 else goal
		poly.block(Vector3(17.0, 0.7, depth), Vector3(edge + side * 8.5, top - 0.35, 0), look["top"])
		poly.block(Vector3(16.6, 2.0, depth - 0.6), Vector3(edge + side * 8.5, top - 1.7, 0), look["rock"][0])
		for i in int(depth / 2.2): # Felszapfen an der Unterseite
			var z := -depth / 2.0 + 1.4 + i * 2.2
			for x: float in [3.0, 7.5, 12.5]:
				var long := rng.randf_range(2.5, 6.5) * (1.2 if x == 7.5 else 0.8)
				poly.cone(0.2, 2.5, long, Vector3(edge + side * x, top - 2.5 - long, z), look["rock"][i % 2], 6)
	poly.commit(world)


# --- Spur eines Spielers ------------------------------------------------------------------

func build_lane(world: Node3D, z: float, color: Color, index: int) -> Node3D:
	var lane := Node3D.new()
	lane.position.z = z
	world.add_child(lane)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + index
	var poly := Poly.new()
	var span := Rules.span(map)
	var road := Color(0.3, 0.29, 0.33)
	for side: float in [-1.0, 1.0]:
		var edge := 0.0 if side < 0.0 else span
		var top: float = 0.0 if side < 0.0 else map["goal"] * Rules.STEP_Y
		poly.block(Vector3(11.0, 0.1, Rules.ROAD_WIDTH), Vector3(edge + side * 5.5, top + 0.03, 0), road)
		for i in 5: # Mittelstreifen
			poly.block(Vector3(0.9, 0.02, 0.14), Vector3(edge + side * (1.6 + i * 2.0), top + 0.09, 0), Color(0.95, 0.9, 0.7))
		poly.block(Vector3(0.5, 0.5, Rules.ROAD_WIDTH + 0.5), Vector3(edge + side * 0.25, top - 0.2, 0), Color(0.62, 0.6, 0.62))
		for s: float in [-1.0, 1.0]: # Pfosten in Spielerfarbe
			poly.block(Vector3(0.22, 1.0, 0.22), Vector3(edge + side * 0.45, top + 0.5, s * (Rules.ROAD_WIDTH / 2.0 + 0.2)), color)
			poly.block(Vector3(0.3, 0.12, 0.3), Vector3(edge + side * 0.45, top + 1.05, s * (Rules.ROAD_WIDTH / 2.0 + 0.2)), Color.WHITE)
	# Zielflagge
	var goal_y: float = map["goal"] * Rules.STEP_Y
	poly.block(Vector3(0.1, 3.2, 0.1), Vector3(span + 1.2, goal_y + 1.6, -1.6), Color(0.85, 0.85, 0.9))
	for i in 8:
		poly.block(Vector3(0.36, 0.3, 0.05), Vector3(span + 1.45 + (i % 4) * 0.36, goal_y + 2.95 - (i / 4) * 0.3, -1.6),
				Color.WHITE if (i + i / 4) % 2 == 0 else Color(0.1, 0.1, 0.12))
	var glow := Poly.new()
	for a: Array in map["anchors"]:
		var point := Vector2i(a[0], a[1])
		if point.x == 0 or point.x == map["cols"] or not Anker.build(poly, glow, self, Rules.world(point), rng):
			_build_anchor(poly, point, rng)
	if map["id"] == "eis":
		_build_arch(poly, rng)
	poly.commit(lane)
	glow.commit(lane, false, LowPoly.glow_material())
	return lane


## Felsen, Säule oder Ballon, an dem der Anker sitzt.
func _build_anchor(poly: Poly, point: Vector2i, rng: RandomNumberGenerator) -> void:
	var at := Rules.world(point)
	if point.x == 0 or point.x == map["cols"]:
		poly.block(Vector3(0.3, 0.6, Rules.ROAD_WIDTH), Vector3(at.x + (-0.2 if point.x == 0 else 0.2), at.y, 0), Color(0.5, 0.48, 0.52))
		return
	if map["id"] == "eis":
		return # hängt am Bogen
	if map["id"] == "himmel":
		if point.y < -5:
			poly.rock(Vector3(2.0, 0.9, 2.1), Vector3(at.x, at.y - 0.95, 0), look["rock"][0], rng, 0.12, 9)
			poly.cone(0.1, 1.5, 3.2, Vector3(at.x, at.y - 4.6, 0), look["rock"][1], 7)
			poly.cone(1.75, 1.6, 0.25, Vector3(at.x, at.y - 0.27, 0), look["top"], 9)
		else:
			_build_balloon(poly, at)
		return
	# Felssäule vom Grund bis zum Anker, in Scheiben
	var y := fluid_y - 1.5
	var layer := 0
	while y < at.y - 0.05:
		var height := minf(rng.randf_range(0.8, 1.3), at.y - y)
		var wide := lerpf(1.7, 0.95, clampf((y - fluid_y) / maxf(at.y - fluid_y, 0.1), 0.0, 1.0)) * rng.randf_range(0.94, 1.08)
		poly.cone(wide, wide * 0.93, height, Vector3(at.x, y, 0), look["rock"][layer % 2], 7, Vector3(0, rng.randf() * TAU, 0))
		y += height
		layer += 1
	poly.cone(0.95, 0.85, 0.12, Vector3(at.x, at.y - 0.1, 0), look["top"], 7)


## Heißluftballon als Aufhängung in der Luft.
func _build_balloon(poly: Poly, at: Vector2) -> void:
	const SIDES := 10
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var color := Color(0.95, 0.35, 0.35) if i % 2 == 0 else Color(1.0, 0.92, 0.75)
		var rings: Array[Vector2] = [Vector2(0.35, 1.5), Vector2(1.25, 2.4), Vector2(1.7, 3.5), Vector2(1.35, 4.6), Vector2(0.0, 5.2)]
		for r in rings.size() - 1:
			var p := rings[r]
			var q := rings[r + 1]
			var base := Vector3(at.x, at.y, 0)
			poly.quad(base + Vector3(cos(a) * q.x, q.y, sin(a) * q.x), base + Vector3(cos(a) * p.x, p.y, sin(a) * p.x),
					base + Vector3(cos(b) * p.x, p.y, sin(b) * p.x), base + Vector3(cos(b) * q.x, q.y, sin(b) * q.x), color)
	poly.block(Vector3(0.75, 0.6, Rules.ROAD_WIDTH), Vector3(at.x, at.y + 0.3, 0), Color(0.62, 0.42, 0.22))
	for x: float in [-0.3, 0.3]:
		for z: float in [-0.4, 0.4]:
			poly.block(Vector3(0.05, 1.2, 0.05), Vector3(at.x + x, at.y + 1.1, z), Color(0.3, 0.2, 0.15))


## Eisbogen über der Schlucht, durch die drei oberen Anker.
func _build_arch(poly: Poly, rng: RandomNumberGenerator) -> void:
	var points: Array[Vector2] = [Vector2(-2.4, -0.3), Vector2(-1.5, 2.2), Vector2(0.4, 3.9), Vector2(3.0, 4.95), Vector2(7.5, 5.95),
			Vector2(12.0, 4.95), Vector2(14.6, 3.9), Vector2(16.5, 2.2), Vector2(17.4, -0.3)]
	for i in points.size() - 1:
		var d := points[i + 1] - points[i]
		var thick := 0.9 + 0.7 * absf(i - 3.5) / 3.5
		poly.box(Vector3(d.length() + 0.5, thick, 2.2 + rng.randf_range(-0.2, 0.3)),
				Transform3D(Basis(Vector3.BACK, d.angle()), Vector3((points[i].x + points[i + 1].x) / 2.0, (points[i].y + points[i + 1].y) / 2.0 + thick / 2.0 - 0.45, 0)),
				look["rock"][i % 2].lightened(0.25))
	for i in 9: # Eiszapfen
		var x := 1.5 + i * 1.5
		var y := 5.75 - pow((x - 7.5) / 7.5, 2.0) * 1.9
		var long := rng.randf_range(0.5, 1.3)
		poly.cone(0.02, 0.17, long, Vector3(x + 0.4, y - long, rng.randf_range(-0.8, 0.8)), Color(0.8, 0.93, 1.0), 5)
