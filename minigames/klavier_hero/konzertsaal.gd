extends Node3D
## Konzertsaal von Klavier-Hero: Samtbühne, Orgel mit Pfeifen, die zum Stück aufleuchten, goldener Torbogen, aus dem die
## Noten kommen, zwei Ränge mit Logen und Publikum, Kronleuchter und Lichtkegel. Nur Optik, ohne Kollision.
## Über der Notenbahn (x = -2,2 bis 2,2) liegt nichts, damit keine Note verdeckt wird.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const ShowStage := preload("res://minigames/shared/show_stage.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const OrganShader := preload("res://minigames/klavier_hero/orgel.gdshader")

const FLOOR_Y := -0.6
const VELVET := Color(0.26, 0.1, 0.5)
const PLANKS := Color(0.36, 0.17, 0.12)
const GOLD := Color(0.93, 0.66, 0.24)
const CREAM := Color(0.86, 0.78, 0.66)
const WINE := Color(0.5, 0.07, 0.17)
const EBONY := Color(0.1, 0.075, 0.12)
const CANDLE := Color(1.0, 0.8, 0.45)
const LOGE_X := 8.7
const TIER_Y := 3.0
const ORGAN_Z := -40.0

var crowd: Crowd
var stage: ShowStage
var _organ := ShaderMaterial.new()
var _level := Vector4.ZERO
var _beams: Array = [] # [Gelenk, Material, Grundneigung, Lampenfarbe]
var _chandeliers: Array[Node3D] = []
var _mood := Color(1.0, 0.82, 0.5)
var _goal := Color(1.0, 0.82, 0.5)
var _energy := 0.0
var _energy_goal := 0.0
var _flash := 0.0
var _time := 0.0


func build(lane_colors: Array[Color]) -> void:
	stage = ShowStage.new()
	stage.position = Vector3(0, FLOOR_Y, -20.0)
	add_child(stage)
	stage.build(Vector3(26, 9.4, 50), VELVET, PLANKS, 0)
	_build_organ(lane_colors)
	_build_gate()
	crowd = Crowd.new()
	crowd.rng.seed = 1955
	add_child(crowd)
	for side: float in [-1.0, 1.0]:
		_build_loges(side)
		_build_chandelier(Vector3(side * 6.0, 5.5, -16.5))
		for k in 3:
			_build_beam(Vector3(side * (4.4 + 2.3 * k), 7.0, -19.0 + 2.5 * k), side * -0.05 * k, lane_colors[k if side < 0 else 3 - k])
	crowd.set_mood(0.12)


## Eine Note des Stücks ist dran: ihre Pfeifen leuchten auf.
func strike(lane: int) -> void:
	_level[lane] = 1.0


## Farbe und Schwung nach der eigenen Serie (0..1).
func set_mood(color: Color, energy: float) -> void:
	_goal = color
	_energy_goal = energy
	stage.set_mood(color)
	crowd.set_mood(0.12 + 0.5 * energy)


func blink() -> void:
	_flash = 1.0
	stage.blink()


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.0)
	_mood = _mood.lerp(_goal, 1.0 - exp(-4.0 * delta))
	_energy = lerpf(_energy, _energy_goal, 1.0 - exp(-3.0 * delta))
	_level *= exp(-3.6 * delta)
	_organ.set_shader_parameter(&"level", _level)
	for i in _beams.size():
		var beam: Array = _beams[i]
		(beam[0] as Node3D).rotation = Vector3(0.12 + sin(_time * 0.7 + i * 1.9) * 0.1, 0, beam[2] + sin(_time * 0.55 + i * 2.3) * 0.05)
		(beam[1] as ShaderMaterial).set_shader_parameter(&"tint", (beam[3] as Color).lerp(_mood, 0.45))
		(beam[1] as ShaderMaterial).set_shader_parameter(&"power", 0.13 + 0.12 * _energy + 0.25 * _flash)
	for i in _chandeliers.size():
		_chandeliers[i].rotation = Vector3(sin(_time * 0.5 + i) * 0.02, _time * 0.05, cos(_time * 0.43 + i) * 0.02)


# --- Bauteile ------------------------------------------------------------------------------------------

func _build_organ(lane_colors: Array[Color]) -> void:
	var case := LowPoly.new(21)
	var z := ORGAN_Z
	case.block(Vector3(18.6, 1.9, 1.6), Vector3(0, FLOOR_Y + 0.95, z), Color(0.33, 0.17, 0.12))
	for y: float in [FLOOR_Y + 0.12, FLOOR_Y + 1.86]:
		case.block(Vector3(18.9, 0.16, 1.8), Vector3(0, y, z), GOLD.darkened(0.1))
	for i in 12:
		var x := (i - 5.5) * 1.52
		case.block(Vector3(1.1, 1.15, 0.08), Vector3(x, FLOOR_Y + 1.0, z + 0.82), Color(0.45, 0.24, 0.16))
		case.block(Vector3(0.7, 0.75, 0.08), Vector3(x, FLOOR_Y + 1.0, z + 0.87), Color(0.29, 0.14, 0.11))
	# Pfosten mit Goldkugeln teilen die Pfeifen in fünf Felder
	for i in 6:
		var x := -8.75 + i * 3.5
		var tall := 5.6 if i in [2, 3] else 4.7
		case.block(Vector3(0.36, tall, 0.5), Vector3(x, 1.2 + tall / 2.0, z + 0.15), Color(0.36, 0.19, 0.13))
		case.block(Vector3(0.5, 0.14, 0.62), Vector3(x, 1.2 + tall, z + 0.15), GOLD)
		case.rock(Vector3(0.26, 0.3, 0.26), Vector3(x, 1.5 + tall, z + 0.15), GOLD, 0.0, 9)
	case.block(Vector3(46, 14, 0.2), Vector3(0, 6, z - 6.2), VELVET.darkened(0.8)) # Wand hinter dem Samt
	case.commit(self, false)
	var pipes := LowPoly.new(22)
	for field in 5:
		for k in 8:
			var x := -8.75 + field * 3.5 + 0.38 + k * 0.392
			var off := absf(k - 3.5) / 3.5
			# Mitte und Außenfelder als Turm, die übrigen als Tal
			var tall := (5.6 if field == 2 else 4.6) - 1.5 * (off if field % 2 == 0 else 1.0 - off)
			var gold := GOLD.lightened(0.12 * ((k + field) % 3))
			pipes.cone(0.07, 0.17, 0.42, Vector3(x, 1.3, z + 0.3), gold.darkened(0.15), 9)
			pipes.cone(0.17, 0.17, tall - 0.42, Vector3(x, 1.72, z + 0.3), gold, 9)
			pipes.block(Vector3(0.18, 0.16, 0.06), Vector3(x, 1.98, z + 0.46), EBONY)
	_organ.shader = OrganShader
	_organ.set_shader_parameter(&"lane_colors", PackedColorArray(lane_colors))
	pipes.commit(self, false, _organ)


## Goldener Bogen am Anfang der Bahn, dahinter Dunkel: Von hier kommen die Noten.
func _build_gate() -> void:
	var poly := LowPoly.new(23)
	var z := -32.3
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.7, 0.5, 0.9), Vector3(side * 2.75, FLOOR_Y + 0.25, z), EBONY)
		poly.cone(0.27, 0.22, 2.5, Vector3(side * 2.75, FLOOR_Y + 0.5, z), CREAM, 10)
		poly.block(Vector3(0.7, 0.24, 0.8), Vector3(side * 2.75, 2.0, z), GOLD)
	for i in 14:
		var a := PI * (i + 0.5) / 14.0
		var at := Vector3(cos(a) * 2.75, 2.1 + sin(a) * 1.35, z)
		poly.block(Vector3(0.68, 0.34, 0.6), at, GOLD.darkened(0.12 * (i % 2)), Vector3(0, 0, atan2(cos(a) * 1.35, -sin(a) * 2.75)))
		if i % 2 == 0:
			poly.rock(Vector3(0.09, 0.09, 0.09), at + Vector3(0, 0, 0.36), CANDLE, 0.0, 6)
			poly.block(Vector3(0.12, 0.12, 0.05), at + Vector3(0, 0, 0.42), CANDLE, Vector3.ZERO, true)
	# Leier als Schlussstein
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.12, 0.75, 0.12), Vector3(side * 0.3, 3.95, z + 0.1), GOLD.lightened(0.15), Vector3(0, 0, side * 0.22))
		poly.block(Vector3(0.12, 0.35, 0.12), Vector3(side * 0.28, 4.4, z + 0.1), GOLD.lightened(0.15), Vector3(0, 0, side * -0.5))
	poly.block(Vector3(0.8, 0.09, 0.12), Vector3(0, 4.28, z + 0.1), GOLD.lightened(0.15))
	for k in 3:
		poly.block(Vector3(0.03, 0.7, 0.04), Vector3((k - 1) * 0.14, 3.95, z + 0.1), CREAM)
	for k in 5: # Vorhang im Bogen
		poly.block(Vector3(1.02, 4.0, 0.12), Vector3((k - 2) * 1.0, FLOOR_Y + 2.0, z - 0.5 - 0.1 * (k % 2)), VELVET.darkened(0.72 - 0.1 * (k % 2)))
	poly.commit(self, false)


func _build_loges(side: float) -> void:
	var poly := LowPoly.new(24 if side < 0 else 25)
	var near := -4.0
	var far := -22.6
	var long := near - far
	var mid := (near + far) / 2.0
	var outer := side * (LOGE_X + 5.2)
	poly.block(Vector3(0.4, 10.0, long + 6.0), Vector3(outer, 4.2, mid), Color(0.3, 0.1, 0.24))
	for tier in 2:
		var y := FLOOR_Y + (0.0 if tier == 0 else TIER_Y + 0.6)
		var x := side * (LOGE_X + 0.4 * tier)
		if tier == 1:
			poly.block(Vector3(5.0, 0.28, long), Vector3(x + side * 2.4, y - 0.14, mid), CREAM.darkened(0.45))
		# Brüstung: Creme, Goldleisten, Samtbahnen
		poly.block(Vector3(0.22, 0.86, long), Vector3(x, y + 0.43, mid), CREAM.darkened(0.06))
		poly.block(Vector3(0.36, 0.1, long + 0.1), Vector3(x, y + 0.9, mid), GOLD)
		poly.block(Vector3(0.3, 0.1, long + 0.1), Vector3(x, y + 0.04, mid), GOLD.darkened(0.12))
		for k in 8:
			var z := near - (k + 0.5) * long / 8.0
			if k % 2 == 0:
				poly.block(Vector3(0.06, 0.62, 1.5), Vector3(x - side * 0.13, y + 0.52, z), WINE)
				poly.block(Vector3(0.07, 0.08, 1.5), Vector3(x - side * 0.13, y + 0.2, z), GOLD)
			else:
				poly.rock(Vector3(0.06, 0.22, 0.22), Vector3(x - side * 0.12, y + 0.47, z), GOLD, 0.0, 9)
		# Säulen, darüber die nächste Etage
		for k in 5:
			var z := near - k * long / 4.0
			var tall := TIER_Y + 0.32 if tier == 0 else 3.4
			poly.cone(0.19, 0.15, tall, Vector3(x, y, z), CREAM, 8)
			poly.block(Vector3(0.46, 0.2, 0.46), Vector3(x, y + tall - 0.1, z), GOLD)
			poly.block(Vector3(0.4, 0.24, 0.4), Vector3(x, y + 0.12, z), GOLD.darkened(0.2))
			# Wandleuchte: zwei Kerzen
			var lamp := Vector3(x - side * 0.3, y + 1.75, z)
			poly.block(Vector3(0.3, 0.05, 0.4), lamp, GOLD)
			for s: float in [-0.16, 0.16]:
				poly.block(Vector3(0.09, 0.22, 0.09), lamp + Vector3(0, 0.15, s), CANDLE, Vector3.ZERO, true)
		var rows := 3 if tier == 0 else 2
		crowd.add_rows(Vector3(x + side * 0.65, y, near - 0.6), Vector3(x + side * 0.65, y, far + 0.6), rows, Vector3(side * 1.15, 0.42, 0),
				Color.TRANSPARENT, 0.86, Color(0.24, 0.12, 0.2))
	poly.commit(self, false)


func _build_chandelier(at: Vector3) -> void:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	_chandeliers.append(node)
	var poly := LowPoly.new(26)
	poly.cone(0.03, 0.03, 4.0, Vector3(0, 0.3, 0), GOLD.darkened(0.3), 5)
	poly.rock(Vector3(0.2, 0.32, 0.2), Vector3(0, 0.1, 0), GOLD, 0.0, 9)
	poly.cone(0.0, 0.14, 0.3, Vector3(0, -0.5, 0), GOLD, 8)
	for ring: Array in [[1.15, 0.0, 10], [0.65, 0.42, 6]]:
		for k: int in ring[2]:
			var a := TAU * k / float(ring[2])
			var out := Vector3(cos(a), 0, sin(a)) * float(ring[0]) + Vector3(0, ring[1], 0)
			var wide := TAU * float(ring[0]) / float(ring[2])
			poly.block(Vector3(0.05, 0.05, wide + 0.04), out, GOLD, Vector3(0, -a, 0))
			if k % 2 == 0:
				poly.block(Vector3(float(ring[0]), 0.04, 0.04), out / 2.0 + Vector3(0, ring[1] / 2.0, 0), GOLD.darkened(0.15), Vector3(0, -a, 0))
			poly.block(Vector3(0.08, 0.2, 0.08), out + Vector3(0, 0.14, 0), CANDLE, Vector3.ZERO, true)
			poly.cone(0.0, 0.05, 0.16, out + Vector3(0, -0.22, 0), Color(0.75, 0.85, 1.0), 4)
	poly.commit(node, false)


func _build_beam(at: Vector3, tilt: float, color: Color) -> void:
	var joint := Node3D.new()
	joint.position = at
	add_child(joint)
	var can := LowPoly.new()
	can.cone(0.3, 0.19, 0.5, Vector3(0, -0.35, 0), Color(0.12, 0.11, 0.16), 8)
	can.commit(joint, false)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.18
	cone.bottom_radius = 1.25
	cone.height = 7.6
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 18
	cone.rings = 1
	var light := ShaderMaterial.new()
	light.shader = Beam
	var node := MeshInstance3D.new()
	node.mesh = cone
	node.material_override = light
	node.position.y = -3.8
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joint.add_child(node)
	_beams.append([joint, light, tilt, color])
