extends Node3D
## Läuferin des Pferderennens: Pferdemädchen mit Ohren und Schweif im Anime-Look. Eigene Figuren, je mit
## einem Thema: Kometenpilotin, Meer, Gewitter, Motorsport-Werkstatt, Konditorei.
## Nur Optik. Blick nach -Z, Füße bei y = 0, gut 1,8 m groß (mit Ohren 2,1 m). Alle Teile eines Gelenks mit
## demselben Material werden zu einem Mesh zusammengefasst.
## Shader: cel (Stoff, Haut), haar (Strähnen), gesicht (gemaltes Gesicht), rock (Falten und Muster), umriss.
##   var girl := RaceGirl.new(); add_child(girl); girl.build(0); girl.pose(phase, tempo, delta)

const Outline := preload("res://minigames/pferderennen/umriss.gdshader")
const Cel := preload("res://minigames/pferderennen/cel.gdshader")
const Hair := preload("res://minigames/pferderennen/haar.gdshader")
const Face := preload("res://minigames/pferderennen/gesicht.gdshader")
const Skirt := preload("res://minigames/pferderennen/rock.gdshader")

## hair/tip = Haare und Spitzen, style = Frisur, theme = Outfit und Ohrschmuck; jacket/lining/trim = Jacke, Futter,
## Besatz; shirt = Oberteil darunter; skirt/skirt2/skirt3 = Rockfarben, bow = Schleifen, boot = Stiefel, sock = Strumpf
const LOOKS: Array[Dictionary] = [
	{ "style": "zopf", "theme": "komet", "skin": Color(0.99, 0.83, 0.72), "hair": Color(0.86, 0.17, 0.2),
		"tip": Color(1.0, 0.58, 0.3), "eye": Color(0.2, 0.68, 0.38), "jacket": Color(0.17, 0.15, 0.23),
		"lining": Color(0.8, 0.15, 0.18), "trim": Color(1.0, 0.66, 0.2), "shirt": Color(0.97, 0.94, 0.9),
		"skirt": Color(0.68, 0.1, 0.16), "skirt2": Color(1.0, 0.55, 0.16), "skirt3": Color(1.0, 0.88, 0.42),
		"bow": Color(1.0, 0.55, 0.16), "boot": Color(0.17, 0.15, 0.23), "sock": Color(0.8, 0.15, 0.18) },
	{ "style": "zwei_zoepfe", "theme": "meer", "skin": Color(0.76, 0.51, 0.37), "hair": Color(0.16, 0.55, 0.9),
		"tip": Color(0.62, 0.94, 1.0), "eye": Color(0.98, 0.62, 0.14), "jacket": Color(0.98, 0.45, 0.38),
		"lining": Color(1.0, 0.82, 0.68), "trim": Color(1.0, 0.97, 0.9), "shirt": Color(0.12, 0.33, 0.58),
		"skirt": Color(0.1, 0.27, 0.54), "skirt2": Color(0.16, 0.62, 0.78), "skirt3": Color(0.96, 0.99, 1.0),
		"bow": Color(1.0, 0.97, 0.9), "boot": Color(1.0, 0.97, 0.9), "sock": Color(0.16, 0.62, 0.78) },
	{ "style": "igel", "theme": "gewitter", "skin": Color(1.0, 0.88, 0.78), "hair": Color(0.99, 0.8, 0.18),
		"tip": Color(1.0, 0.97, 0.72), "eye": Color(0.17, 0.45, 0.95), "jacket": Color(0.2, 0.24, 0.5),
		"lining": Color(0.45, 0.55, 0.85), "trim": Color(1.0, 0.87, 0.25), "shirt": Color(0.12, 0.12, 0.2),
		"skirt": Color(0.36, 0.42, 0.62), "skirt2": Color(1.0, 0.87, 0.25), "skirt3": Color(0.2, 0.24, 0.5),
		"bow": Color(1.0, 0.87, 0.25), "boot": Color(1.0, 0.82, 0.2), "sock": Color(0.2, 0.24, 0.5) },
	{ "style": "locken", "theme": "werkstatt", "skin": Color(0.52, 0.34, 0.25), "hair": Color(0.68, 0.42, 0.93),
		"tip": Color(0.96, 0.76, 1.0), "eye": Color(0.1, 0.78, 0.74), "jacket": Color(0.06, 0.52, 0.52),
		"lining": Color(0.98, 0.72, 0.3), "trim": Color(0.98, 0.93, 0.82), "shirt": Color(0.98, 0.93, 0.82),
		"skirt": Color(0.05, 0.4, 0.42), "skirt2": Color(0.15, 0.13, 0.2), "skirt3": Color(0.98, 0.95, 0.88),
		"bow": Color(0.98, 0.62, 0.2), "boot": Color(0.5, 0.29, 0.17), "sock": Color(0.98, 0.93, 0.82) },
	{ "style": "knoten", "theme": "konditorei", "skin": Color(0.97, 0.8, 0.66), "hair": Color(0.25, 0.8, 0.55),
		"tip": Color(0.82, 1.0, 0.76), "eye": Color(0.86, 0.3, 0.55), "jacket": Color(1.0, 0.66, 0.77),
		"lining": Color(1.0, 0.92, 0.85), "trim": Color(1.0, 0.98, 0.93), "shirt": Color(1.0, 0.98, 0.93),
		"skirt": Color(0.42, 0.24, 0.18), "skirt2": Color(1.0, 0.72, 0.8), "skirt3": Color(1.0, 0.98, 0.93),
		"bow": Color(0.88, 0.2, 0.32), "boot": Color(0.42, 0.24, 0.18), "sock": Color(1.0, 0.98, 0.93) },
]
const HIP := 0.88
const METAL := Color(1.0, 0.8, 0.3)

static var _materials: Dictionary = {}
static var _outline: ShaderMaterial

var _look: Dictionary
var _body: Node3D
var _head: Node3D
var _arms: Array = [] # [Oberarm, Unterarm]
var _legs: Array = [] # [Oberschenkel, Unterschenkel, Fuß]
var _ears: Array[Node3D] = []
var _tail: Node3D
var _locks: Array = [] # wehende Haare und Bänder: [Gelenk, Grundneigung, Versatz]
var _batches: Dictionary = {}
var _time := 0.0
# Eigene Materialien dieser Figur, weil pose() ihre Werte ändert
var _face_mat: ShaderMaterial
var _hair_mat: ShaderMaterial
var _hair_line: ShaderMaterial
var _cloth_mat: ShaderMaterial # wehende Bänder in Schleifenfarbe
var _skirt_mat: ShaderMaterial


func build(index: int) -> void:
	_look = LOOKS[index]
	_time = index * 1.7
	_make_materials()
	_body = _pivot(self, Vector3(0, HIP, 0))
	_build_body(index)
	_build_skirt()
	_build_limbs()
	_head = _pivot(_body, Vector3(0, 0.66, 0))
	_build_head()
	_build_hair()
	_build_ear_ornament()
	_build_tail()
	_commit()
	pose(0.0, 0.0, 0.0)


## phase = Schrittphase (rad), pace = 0 (steht) bis 1 (Sprint)
func pose(phase: float, pace: float, delta: float, cheer := false) -> void:
	_time += delta
	var breath := sin(_time * 2.4) * (1.0 - pace)
	_body.position.y = HIP + absf(sin(phase)) * 0.13 * pace - 0.05 * pace + breath * 0.008
	_body.rotation = Vector3(-0.36 * pace, sin(phase) * 0.14 * pace, 0.0)
	_head.rotation = Vector3(0.28 * pace + breath * 0.02, -sin(phase) * 0.1 * pace, sin(_time * 1.1) * 0.04 * (1.0 - pace))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p := phase + (0.0 if i == 0 else PI)
		var leg: Array = _legs[i]
		leg[0].rotation.x = (0.3 + 0.95 * sin(p)) * pace
		leg[1].rotation.x = -(0.25 + 1.45 * maxf(0.0, cos(p))) * pace
		leg[2].rotation.x = -0.35 * maxf(0.0, -sin(p)) * pace
		_skirt_mat.set_shader_parameter(&"leg_l" if i == 0 else &"leg_r", leg[0].rotation.x - _body.rotation.x)
		var arm: Array = _arms[i]
		if cheer:
			arm[0].rotation = Vector3(0.0, 0.0, side * (2.65 + 0.18 * sin(_time * 9.0 + i)))
			arm[1].rotation.x = 0.25
		else:
			arm[0].rotation = Vector3(-0.95 * sin(p) * pace, 0.0, side * (0.2 + 0.08 * pace))
			arm[1].rotation.x = 0.15 + 1.35 * pace
		_ears[i].rotation = Vector3(0.5 * pace + 0.06 * sin(_time * 3.0 + i), 0.0, -side * (0.2 + 0.05 * sin(_time * 1.7 + i * 2.0)))
	if cheer:
		_body.position.y += absf(sin(_time * 7.0)) * 0.12
	_tail.rotation = Vector3(-0.35 - 0.75 * pace, 0.0, sin(_time * (2.0 + 5.0 * pace)) * 0.12)
	for lock: Array in _locks:
		var sway := sin(_time * (1.8 + 8.0 * pace) + lock[2])
		(lock[0] as Node3D).rotation.x = -lock[1] - 0.95 * pace + sway * (0.03 + 0.05 * pace)
	for material: ShaderMaterial in [_hair_mat, _hair_line, _cloth_mat, _skirt_mat]:
		material.set_shader_parameter(&"flow", snappedf(pace, 0.5)) # Stufen, sonst springt die Welle
	# Alle paar Sekunden ein kurzes Blinzeln
	var blink := fposmod(_time, 3.7)
	_face_mat.set_shader_parameter(&"open", 0.0 if blink < 0.12 and pace < 0.5 else 1.0)
	_face_mat.set_shader_parameter(&"joy", 1.0 if cheer else 0.0)
	_face_mat.set_shader_parameter(&"effort", pace)


# --- Materialien ----------------------------------------------------------------------

func _make_materials() -> void:
	_face_mat = _shader(Face, { "skin": _look["skin"], "iris": _look["eye"], "brow": (_look["hair"] as Color).darkened(0.45) })
	_face_mat.next_pass = _outline_material()
	_hair_line = _shader(Outline, { "sway": 1.0, "color": (_look["hair"] as Color).darkened(0.72) })
	_hair_mat = _shader(Hair, { "hair": _look["hair"], "tip": _look["tip"] })
	_hair_mat.next_pass = _hair_line
	_cloth_mat = _shader(Hair, { "hair": _look["bow"], "tip": _look["bow"] })
	_cloth_mat.next_pass = _hair_line
	_skirt_mat = _shader(Skirt, { "base": _look["skirt"], "accent": _look["skirt2"], "extra": _look["skirt3"],
			"motif": ["komet", "meer", "gewitter", "werkstatt", "konditorei"].find(_look["theme"]) })


static func _shader(shader: Shader, values: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	return material


static func _outline_material() -> ShaderMaterial:
	if _outline == null:
		_outline = _shader(Outline, {})
	return _outline


static func _mat(color: Color, gloss := 0.0, outlined := true) -> ShaderMaterial:
	var key := "%s|%.1f|%s" % [color.to_html(), gloss, outlined]
	if not _materials.has(key):
		var material := _shader(Cel, { "tint": color, "gloss": gloss, "shade": color.lerp(Color(0.5, 0.35, 0.8), 0.45) })
		if outlined:
			material.next_pass = _outline_material()
		_materials[key] = material
	return _materials[key]


# --- Rumpf und Kleidung ------------------------------------------------------------------

func _build_body(index: int) -> void:
	var skin := _mat(_look["skin"])
	var shirt := _mat(_look["shirt"])
	var jacket := _mat(_look["jacket"])
	var trim := _mat(_look["trim"])
	var metal := _mat(METAL, 0.9)
	_ball(_body, Vector3(0, 0.02, 0), Vector3(0.155, 0.12, 0.125), _mat((_look["skirt"] as Color).darkened(0.35)))
	_lathe(_body, [[0.06, 0.142], [0.16, 0.128], [0.27, 0.15], [0.36, 0.158], [0.43, 0.12], [0.47, 0.06]], 0.0, 0.86, shirt)
	_tube(_body, Vector3(0, 0.44, 0), Vector3(0, 0.56, 0), 0.05, 0.05, skin)
	# Gürtel mit Schnalle
	_lathe(_body, [[0.075, 0.156], [0.125, 0.152]], 0.0, 0.87, _mat(_look["boot"], 0.4))
	_box(_body, Vector3(0, 0.1, -0.14), Vector3(0.06, 0.055, 0.02), metal)
	# Offene, kurze Jacke mit Futter an der Kante; bei Gewitter und Werkstatt länger
	var hem: float = { "komet": 0.2, "meer": 0.25, "gewitter": 0.15, "werkstatt": 0.13, "konditorei": 0.23 }[_look["theme"]]
	var gap := 0.62
	_lathe(_body, [[hem, 0.168], [0.3, 0.172], [0.38, 0.18], [0.44, 0.14], [0.475, 0.085]], gap, 0.86, jacket)
	_lathe(_body, [[hem - 0.012, 0.176], [hem + 0.02, 0.177]], gap, 0.86, trim)
	for side: float in [-1.0, 1.0]:
		var edge := Vector3(sin(gap), 0, -cos(gap) * 0.86)
		_tube(_body, Vector3(side * edge.x * 0.17, hem, edge.z * 0.172), Vector3(side * edge.x * 0.178, 0.39, edge.z * 0.182), 0.011, 0.011, trim)
		# Revers
		var lapel := _pivot(_body, Vector3(side * 0.088, 0.385, -0.142))
		lapel.rotation = Vector3(-0.2, -side * 0.45, side * 0.42)
		_ball(lapel, Vector3.ZERO, Vector3(0.032, 0.07, 0.011), _mat(_look["lining"]))
	_lathe(_body, [[0.45, 0.112], [0.5, 0.098], [0.515, 0.112]], 0.5, 0.95, trim) # Kragen
	_bow(_body, Vector3(0, 0.425, -0.135), 0.075, Vector3.ZERO)
	_ball(_body, Vector3(0, 0.425, -0.16), Vector3.ONE * 0.016, metal)
	# Große Schleife hinten am Bund mit wehenden Enden
	_bow(_body, Vector3(0, 0.17, 0.165), 0.15, Vector3(0, PI, 0))
	for side: float in [-1.0, 1.0]:
		var ribbon := _pivot(_body, Vector3(side * 0.03, 0.15, 0.17))
		_strand(ribbon, [Vector3.ZERO, Vector3(side * 0.05, -0.13, 0.03), Vector3(side * 0.06, -0.27, 0.02), Vector3(side * 0.09, -0.4, 0.04)],
				0.032, 0.006, _cloth_mat, 1.0, 0.75)
		_locks.append([ribbon, 0.12, side])
	# Startnummer auf dem Rücken
	_box(_body, Vector3(0, 0.33, 0.156), Vector3(0.13, 0.11, 0.012), _mat(Color(0.98, 0.98, 0.96), 0.0, false))
	var number := Label3D.new()
	number.text = str(index + 1)
	number.font_size = 64
	number.pixel_size = 0.0016
	number.outline_size = 0
	number.modulate = Color(0.1, 0.1, 0.14)
	number.position = Vector3(0, 0.33, 0.164)
	_body.add_child(number)
	_build_theme_extras(metal)


func _build_theme_extras(metal: Material) -> void:
	match _look["theme"]:
		"komet": # langer Schal wie ein Kometenschweif, Fliegerabzeichen
			_lathe(_body, [[0.475, 0.1], [0.5, 0.118], [0.53, 0.1]], 0.0, 0.95, _mat(_look["bow"]))
			for side: float in [-1.0, 1.0]:
				var scarf := _pivot(_body, Vector3(side * 0.05, 0.5, 0.1))
				_strand(scarf, [Vector3.ZERO, Vector3(side * 0.03, -0.18, 0.05), Vector3(side * 0.04, -0.4, 0.04), Vector3(side * 0.02, -0.62, 0.08)],
						0.045, 0.008, _cloth_mat, 1.0, 0.7)
				_locks.append([scarf, 0.25, side * 2.0])
			_star(_body, Vector3(0.115, 0.33, -0.135), 0.026, Vector3(0, -0.6, 0), metal)
		"meer": # Muschelkette und Perlen am Gürtel
			for i in 7:
				var a := (i - 3) * 0.28
				_ball(_body, Vector3(sin(a) * 0.162, 0.075 - 0.02 * cos(a * 1.8), -cos(a) * 0.142), Vector3.ONE * 0.013, _mat(Color(1.0, 0.98, 0.95), 0.9))
		"gewitter": # Frackschöße, Schulterklappen
			for side: float in [-1.0, 1.0]:
				var tails := _pivot(_body, Vector3(side * 0.085, 0.16, 0.135))
				_strand(tails, [Vector3.ZERO, Vector3(side * 0.03, -0.16, 0.08), Vector3(side * 0.04, -0.34, 0.1), Vector3(side * 0.05, -0.5, 0.1)],
						0.07, 0.01, _mat(_look["jacket"]), 0.0, 0.35)
				_locks.append([tails, 0.0, side])
				_box(_body, Vector3(side * 0.165, 0.45, 0), Vector3(0.09, 0.02, 0.1), metal)
		"werkstatt": # Werkzeugtasche und Schraubenschlüssel am Gürtel, Rennstreifen
			_box(_body, Vector3(0.165, 0.05, -0.02), Vector3(0.05, 0.1, 0.09), _mat(_look["boot"]))
			_box(_body, Vector3(0.168, 0.12, -0.035), Vector3(0.016, 0.1, 0.02), metal)
			_box(_body, Vector3(0.168, 0.175, -0.035), Vector3(0.018, 0.028, 0.045), metal)
		"konditorei": # Rüschenlatz mit Knöpfen
			for i in 3:
				_ball(_body, Vector3(0, 0.33 - i * 0.065, -0.137 + i * 0.006), Vector3.ONE * 0.014, _mat(_look["bow"], 0.6))


func _build_skirt() -> void:
	# Nur ein Gitter aus UV-Werten, die Form macht rock.gdshader
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const AROUND := 96
	const DOWN := 6
	for row in DOWN + 1:
		for column in AROUND + 1:
			tool.set_uv(Vector2(float(column) / AROUND, float(row) / DOWN))
			tool.set_normal(Vector3.UP)
			var a := TAU * column / AROUND
			tool.add_vertex(Vector3(sin(a) * 0.35, 0.1 - 0.3 * row / DOWN, -cos(a) * 0.35)) # für die Umrissbox
	for row in DOWN:
		for column in AROUND:
			var i := row * (AROUND + 1) + column
			for corner: int in [i, i + AROUND + 1, i + 1, i + 1, i + AROUND + 1, i + AROUND + 2]:
				tool.add_index(corner)
	var node := MeshInstance3D.new()
	node.set_meta("glatt", true)
	node.mesh = tool.commit()
	node.material_override = _skirt_mat
	node.extra_cull_margin = 0.3
	_body.add_child(node)


func _build_limbs() -> void:
	var skin := _mat(_look["skin"])
	var jacket := _mat(_look["jacket"])
	var trim := _mat(_look["trim"])
	var boot := _mat(_look["boot"], 0.55)
	var sock := _mat(_look["sock"])
	var puffy: bool = _look["theme"] in ["meer", "konditorei"]
	for side: float in [-1.0, 1.0]:
		var arm := _pivot(_body, Vector3(side * 0.185, 0.4, 0))
		var fore := _pivot(arm, Vector3(0, -0.25, 0))
		if puffy: # Puffärmel, darunter freie Arme mit Manschette
			_ball(arm, Vector3(side * 0.012, -0.03, 0), Vector3(0.09, 0.09, 0.088), jacket)
			_tube(arm, Vector3(0, -0.09, 0), Vector3(0, -0.12, 0), 0.066, 0.06, trim)
			_tube(arm, Vector3(0, -0.1, 0), Vector3(0, -0.25, 0), 0.045, 0.04, skin)
			_ball(fore, Vector3.ZERO, Vector3.ONE * 0.042, skin)
			_tube(fore, Vector3.ZERO, Vector3(0, -0.2, 0), 0.04, 0.033, skin)
			_tube(fore, Vector3(0, -0.14, 0), Vector3(0, -0.2, 0), 0.045, 0.052, jacket)
		else: # langer Ärmel mit ausgestelltem Umschlag
			_ball(arm, Vector3.ZERO, Vector3(0.07, 0.075, 0.07), jacket)
			_tube(arm, Vector3.ZERO, Vector3(0, -0.25, 0), 0.066, 0.052, jacket)
			_tube(arm, Vector3(0, -0.1, 0), Vector3(0, -0.125, 0), 0.066, 0.064, trim)
			_ball(fore, Vector3.ZERO, Vector3.ONE * 0.053, jacket)
			_tube(fore, Vector3.ZERO, Vector3(0, -0.17, 0), 0.052, 0.055, jacket)
			_tube(fore, Vector3(0, -0.15, 0), Vector3(0, -0.205, 0), 0.06, 0.07, _mat(_look["lining"]))
		_tube(fore, Vector3(0, -0.19, 0), Vector3(0, -0.21, 0), 0.056 if puffy else 0.072, 0.056 if puffy else 0.074, trim)
		var glove := skin if puffy else _mat(_look["trim"])
		_ball(fore, Vector3(0, -0.25, 0), Vector3(0.04, 0.052, 0.043), glove)
		_ball(fore, Vector3(-side * 0.032, -0.235, -0.015), Vector3(0.015, 0.03, 0.017), glove)
		_arms.append([arm, fore])

		var thigh := _pivot(self, Vector3(side * 0.08, HIP, 0))
		_tube(thigh, Vector3(0, 0.0, 0), Vector3(0, -0.1, 0), 0.09, 0.086, _mat((_look["skirt"] as Color).darkened(0.35)))
		_tube(thigh, Vector3(0, -0.08, 0), Vector3(0, -0.4, 0), 0.08, 0.06, skin)
		var shin := _pivot(thigh, Vector3(0, -0.4, 0))
		# Strumpf übers Knie, Stiefel mit Umschlag und kleiner Schleife
		_tube(thigh, Vector3(0, -0.29, 0), Vector3(0, -0.4, 0), 0.071, 0.064, sock)
		_tube(thigh, Vector3(0, -0.28, 0), Vector3(0, -0.3, 0), 0.075, 0.074, trim)
		_ball(shin, Vector3.ZERO, Vector3.ONE * 0.064, sock)
		_tube(shin, Vector3.ZERO, Vector3(0, -0.14, 0), 0.062, 0.062, sock)
		_tube(shin, Vector3(0, -0.12, 0), Vector3(0, -0.4, 0), 0.071, 0.052, boot)
		_tube(shin, Vector3(0, -0.1, 0), Vector3(0, -0.155, 0), 0.084, 0.074, trim)
		_bow(shin, Vector3(side * 0.078, -0.13, -0.01), 0.045, Vector3(0, -side * PI / 2.0, 0))
		var foot := _pivot(shin, Vector3(0, -0.4, 0))
		_ball(foot, Vector3(0, -0.015, 0.0), Vector3(0.06, 0.062, 0.07), boot)
		_ball(foot, Vector3(0, -0.032, -0.08), Vector3(0.056, 0.044, 0.095), boot)
		_box(foot, Vector3(0, -0.068, -0.07), Vector3(0.105, 0.022, 0.21), trim)
		_box(foot, Vector3(0, -0.055, 0.045), Vector3(0.075, 0.05, 0.05), trim) # Absatz
		_legs.append([thigh, shin, foot])


# --- Kopf ---------------------------------------------------------------------------------

func _build_head() -> void:
	_ball(_head, Vector3(0, 0.12, 0), Vector3(0.27, 0.26, 0.26), _face_mat, 40)
	_ball(_head, Vector3(0, 0.005, -0.045), Vector3(0.18, 0.125, 0.185), _face_mat, 40) # schmales Kinn
	for side: float in [-1.0, 1.0]:
		var ear := _pivot(_head, Vector3(side * 0.15, 0.36, 0.03))
		_ball(ear, Vector3(0, 0.1, 0), Vector3(0.062, 0.155, 0.042), _mat(_look["hair"]))
		_ball(ear, Vector3(0, 0.09, -0.02), Vector3(0.038, 0.115, 0.03), _mat((_look["skin"] as Color).lerp(Color(1.0, 0.55, 0.6), 0.4), 0.0, false))
		_ball(ear, Vector3(0, 0.225, 0), Vector3(0.026, 0.05, 0.022), _mat(_look["tip"]))
		for i in 3: # Fellbüschel im Ohr
			_strand(ear, [Vector3((i - 1) * 0.02, 0.0, -0.03), Vector3((i - 1) * 0.022, 0.06, -0.05), Vector3((i - 1) * 0.03, 0.12, -0.05)],
					0.014, 0.008, _hair_mat, 0.0)
		_ears.append(ear)


func _build_hair() -> void:
	# Kappe darunter, darauf rundum einzelne Strähnen vom Scheitel nach unten
	_ball(_head, Vector3(0, 0.17, 0.05), Vector3(0.287, 0.275, 0.27), _mat(_look["hair"]), 24)
	var long: bool = _look["style"] in ["locken", "igel"]
	for i in 17:
		var a := PI * 0.42 + PI * 1.16 * i / 16.0
		_scalp(a * 0.9 + PI * 0.1, a, 1.45, -0.72 - 0.14 * (i % 2) - (0.1 if long else 0.0), 0.06)
	match _look["style"]:
		"zopf": # hoher Pferdeschwanz, schräger Pony
			_fringe([[-0.95, -0.5], [-0.68, 0.0], [-0.45, 0.16], [-0.24, 0.2], [-0.05, 0.24], [0.14, 0.24], [0.34, 0.18], [0.56, 0.06], [0.85, -0.3]], -0.3)
			_tube(_head, Vector3(0, 0.36, 0.27), Vector3(0, 0.4, 0.34), 0.06, 0.066, _mat(_look["trim"]))
			_mane(Vector3(0, 0.4, 0.35), 0.72, 0.1, 0.4, 9)
			_bow(_head, Vector3(0, 0.42, 0.29), 0.13, Vector3(-0.5, 0, 0))
		"zwei_zoepfe": # gerader Pony, zwei Zöpfe mit Schleifen
			_fringe([[-0.95, -0.55], [-0.66, 0.06], [-0.44, 0.14], [-0.22, 0.17], [0.0, 0.18], [0.22, 0.17], [0.44, 0.14], [0.66, 0.06], [0.95, -0.55]], 0.0)
			for side: float in [-1.0, 1.0]:
				_mane(Vector3(side * 0.3, 0.25, 0.12), 0.66, 0.075, 0.12, 7)
				_bow(_head, Vector3(side * 0.31, 0.27, 0.09), 0.1, Vector3(0, -side * 1.1, 0))
		"igel": # kurz und wild
			_fringe([[-0.95, -0.4], [-0.7, 0.02], [-0.47, 0.2], [-0.27, 0.1], [-0.06, 0.24], [0.13, 0.08], [0.33, 0.22], [0.55, 0.04], [0.8, -0.1], [1.0, -0.42]], 0.25)
			for i in 15:
				var a := PI * 0.45 + PI * 1.1 * i / 14.0
				var out := Vector3(sin(a), 0, -cos(a))
				var y := 0.02 + 0.13 * (i % 3)
				_strand(_head, [Vector3(0, y + 0.1, 0.05) + out * 0.2, Vector3(0, y + 0.02, 0.05) + out * 0.3, Vector3(0, y - 0.16 + 0.05 * (i % 2), 0.05) + out * 0.39],
						0.062, 0.028, _hair_mat, 0.25)
			for side: float in [-1.0, 1.0]: # Blitz-Antennen
				_strand(_head, [Vector3(side * 0.02, 0.43, 0.0), Vector3(side * 0.05, 0.53, -0.04), Vector3(side * 0.13, 0.56, -0.02)], 0.022, 0.012, _hair_mat, 0.4)
		"locken": # lange, offene Wellen, Schutzbrille im Haar
			_fringe([[-1.0, -0.75], [-0.74, -0.2], [-0.5, 0.1], [-0.28, 0.22], [-0.1, 0.32], [0.1, 0.32], [0.28, 0.22], [0.5, 0.1], [0.74, -0.2], [1.0, -0.75]], 0.0)
			for i in 7:
				var a := (i - 3) * 0.42
				_mane(Vector3(sin(a) * 0.23, 0.08, 0.06 + cos(a) * 0.18), 0.72 - absf(i - 3) * 0.05, 0.055, 0.06, 4, 0.05)
			_goggles()
		"knoten": # zwei Haarknoten, Zopf im Nacken
			_fringe([[-0.95, -0.5], [-0.68, 0.04], [-0.46, 0.18], [-0.27, 0.2], [-0.08, 0.14], [0.11, 0.1], [0.31, 0.06], [0.54, 0.0], [0.88, -0.45]], 0.3)
			for side: float in [-1.0, 1.0]:
				var center := Vector3(side * 0.2, 0.39, 0.2)
				_ball(_head, center, Vector3.ONE * 0.095, _mat(_look["hair"]))
				for i in 6: # gewickelte Strähnen wie Sahne
					var a := TAU * i / 6.0
					var ring: Array = []
					for k in 5:
						var t := k / 4.0
						ring.append(center + Vector3(cos(a + t * 2.4) * 0.1 * (1.0 - t * 0.8), -0.04 + t * 0.16, sin(a + t * 2.4) * 0.1 * (1.0 - t * 0.8)))
					_strand(_head, ring, 0.034, 0.022, _hair_mat, 0.0)
				_bow(_head, center + Vector3(side * 0.02, -0.07, 0.07), 0.075, Vector3(0, PI - side * 0.5, 0))
			_mane(Vector3(0, 0.02, 0.27), 0.5, 0.05, 0.1, 5)


## Pony: [Winkel um den Kopf (0 = vorn), Endhöhe als Winkel]. lean = alle zu einer Seite.
func _fringe(strands: Array, lean: float) -> void:
	for strand: Array in strands:
		var a: float = strand[0]
		_scalp(a * 0.45 - lean * 0.6, a, 1.25, strand[1], 0.052 if absf(a) < 0.9 else 0.046)
		# feine Strähne daneben
		_scalp(a * 0.45 - lean * 0.6 + 0.05, a + 0.1 + lean * 0.15, 1.2, strand[1] + 0.09, 0.022, 1.13)


## Strähne auf der Kopfoberfläche: Winkel a0 bis a1, Höhe el0 (oben) bis el1.
func _scalp(a0: float, a1: float, el0: float, el1: float, width: float, scale_by := 1.09) -> void:
	var points: Array = []
	for i in 7:
		var t := i / 6.0
		var a := lerpf(a0, a1, sqrt(t))
		var el := lerpf(el0, el1, t)
		var r := scale_by + 0.05 * sin(t * PI)
		points.append(Vector3(0, 0.14, 0.025) + Vector3(sin(a) * cos(el) * 0.275, sin(el) * 0.285, -cos(a) * cos(el) * 0.275) * r)
	_strand(_head, points, width, 0.017, _hair_mat, 0.12, 0.0, Vector3(0, 0.14, 0.025))


## Bündel langer Strähnen an einem Gelenk, das beim Laufen nach hinten schwingt.
func _mane(at: Vector3, length: float, radius: float, tilt: float, count: int, curl := 0.02) -> void:
	var node := _pivot(_head, at)
	for i in count:
		var a := TAU * i / count
		var out := Vector3(cos(a), 0, sin(a)) * (0.0 if i == 0 else radius)
		var reach := length * (1.0 - 0.13 * (i % 3))
		var points: Array = []
		for k in 8:
			var t := k / 7.0
			var spread := 0.35 + 0.9 * sin(minf(t * 1.25, 1.0) * PI * 0.62) - 0.75 * t * t
			points.append(out * spread + Vector3(sin(t * 8.0 + a) * curl * t, -reach * t, cos(t * 7.0 + a) * curl * t))
		_strand(node, points, radius * 0.62, radius * 0.4, _hair_mat, 1.0)
	_locks.append([node, tilt, at.x * 6.0 + _locks.size()])


func _goggles() -> void:
	var strap := _mat(_look["boot"])
	var ring := TorusMesh.new()
	ring.inner_radius = 0.3
	ring.outer_radius = 0.325
	ring.rings = 28
	ring.ring_segments = 6
	_add(_head, ring, Transform3D(Basis.from_euler(Vector3(0.38, 0, 0)), Vector3(0, 0.27, 0.05)), strap)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 0.085, 0.375, -0.235)
		var out := Vector3(side * 0.25, 0.55, -1.0).normalized()
		_tube(_head, at - out * 0.03, at + out * 0.025, 0.07, 0.07, _mat(METAL, 0.9))
		_tube(_head, at + out * 0.02, at + out * 0.032, 0.056, 0.05, _mat(Color(0.45, 0.95, 0.95), 1.0, false))


## Schmuck am rechten Ohr, passend zum Thema.
func _build_ear_ornament() -> void:
	var ear := _ears[0]
	var metal := _mat(METAL, 0.9)
	_tube(ear, Vector3(0, 0.005, 0), Vector3(0, 0.035, 0), 0.056, 0.062, _mat(_look["bow"]))
	var at := Vector3(-0.045, 0.03, -0.05)
	match _look["theme"]:
		"komet":
			_star(ear, at, 0.055, Vector3(0, 0.3, 0.2), metal)
			for i in 3:
				_strand(ear, [at, at + Vector3(-0.05 - i * 0.012, -0.05 + i * 0.03, 0.02), at + Vector3(-0.12, -0.08 + i * 0.045, 0.04)], 0.012, 0.006, _cloth_mat, 0.3)
		"meer": # Fächermuschel mit Perle
			for i in 5:
				var a := (i - 2) * 0.42
				_ball(ear, at + Vector3(sin(a) * 0.035, cos(a) * 0.035, 0), Vector3(0.014, 0.042, 0.012), _mat(Color(1.0, 0.78, 0.72), 0.5), 12, a)
			_ball(ear, at + Vector3(0, -0.012, -0.012), Vector3.ONE * 0.017, _mat(Color(1.0, 0.98, 0.95), 0.9))
		"gewitter": # hängender Blitz
			_bolt(ear, at + Vector3(0, -0.02, 0), metal)
		"werkstatt": # Zahnrad
			_tube(ear, at + Vector3(0, 0, 0.012), at - Vector3(0, 0, 0.012), 0.038, 0.038, metal)
			_tube(ear, at, at - Vector3(0, 0, 0.018), 0.016, 0.016, _mat(_look["jacket"]))
			for i in 8:
				var a := TAU * i / 8.0
				_box(ear, at + Vector3(cos(a), sin(a), 0) * 0.043, Vector3(0.018, 0.018, 0.022), metal, Vector3(0, 0, a))
		"konditorei": # Kirschpaar mit Blatt
			for side: float in [-1.0, 1.0]:
				_ball(ear, at + Vector3(side * 0.028, -0.045, 0), Vector3.ONE * 0.027, _mat(_look["bow"], 1.0))
				_tube(ear, at + Vector3(side * 0.028, -0.025, 0), at + Vector3(0, 0.03, 0), 0.005, 0.005, _mat(Color(0.3, 0.55, 0.25), 0.0, false))
			_ball(ear, at + Vector3(0.025, 0.032, 0), Vector3(0.03, 0.013, 0.008), _mat(Color(0.35, 0.72, 0.35)))


func _build_tail() -> void:
	_tail = _pivot(_body, Vector3(0, 0.09, 0.15))
	for i in 9:
		var a := TAU * i / 9.0
		var out := Vector3(cos(a), 0, sin(a) * 0.8) * (0.0 if i == 0 else 0.06)
		var reach := 0.74 * (1.0 - 0.1 * (i % 3))
		var points: Array = []
		for k in 8:
			var t := k / 7.0
			points.append(out * (0.3 + 1.3 * sin(t * PI * 0.7)) * (1.0 - 0.45 * t * t) + Vector3(0, -reach * t, 0.1 * sin(t * PI)))
		_strand(_tail, points, 0.045, 0.03, _hair_mat, 1.0)


# --- Bausteine ------------------------------------------------------------------------

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _ball(parent: Node3D, at: Vector3, radii: Vector3, material: Material, segments := 16, roll := 0.0) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = segments
	mesh.rings = segments / 2
	_add(parent, mesh, Transform3D(Basis(Vector3.BACK, -roll) * Basis.from_scale(radii), at), material)


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material, turn := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, Transform3D(Basis.from_euler(turn), at), material)


## Rohr von a nach b mit eigenem Radius an beiden Enden.
func _tube(parent: Node3D, a: Vector3, b: Vector3, radius_a: float, radius_b: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius_a
	mesh.top_radius = radius_b
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 16
	mesh.rings = 1
	_add(parent, mesh, Transform3D(_basis_along(b - a), (a + b) / 2.0), material)


## Schleife: zwei Schlaufen, zwei kurze Enden, Knoten. Schaut nach -Z, turn dreht sie.
func _bow(parent: Node3D, at: Vector3, size: float, turn: Vector3) -> void:
	var material := _mat(_look["bow"])
	var dark := _mat((_look["bow"] as Color).darkened(0.22))
	var basis := Basis.from_euler(turn)
	for side: float in [-1.0, 1.0]:
		for part: Array in [[Vector3(side * 0.62, 0.12, 0), Vector3(0.52, 0.36, 0.17), side * 0.25, material],
				[Vector3(side * 0.6, 0.12, -0.1), Vector3(0.26, 0.17, 0.1), side * 0.25, dark],
				[Vector3(side * 0.34, -0.48, 0.04), Vector3(0.17, 0.46, 0.07), side * 0.5, material]]:
			var mesh := SphereMesh.new()
			mesh.radius = 1.0
			mesh.height = 2.0
			mesh.radial_segments = 12
			mesh.rings = 6
			_add(parent, mesh, Transform3D(basis * Basis(Vector3.BACK, part[2]) * Basis.from_scale(part[1] * size), at + basis * (part[0] * size)), part[3])
	_ball(parent, at + basis * Vector3(0, 0, -0.08 * size), Vector3(0.17, 0.2, 0.17) * size, dark, 12)


func _star(parent: Node3D, at: Vector3, radius: float, turn: Vector3, material: Material) -> void:
	var outline: Array[Vector2] = []
	for i in 10:
		var a := TAU * i / 10.0
		outline.append(Vector2(sin(a), cos(a)) * (radius if i % 2 == 0 else radius * 0.45))
	_plate(parent, outline, 0.018, Transform3D(Basis.from_euler(turn), at), material)


func _bolt(parent: Node3D, at: Vector3, material: Material) -> void:
	for part: Array in [[Vector2(0.012, 0.035), 0.5], [Vector2(-0.012, -0.035), 0.5]]:
		var center := Vector3(part[0].x, part[0].y, 0)
		_box(parent, at + center, Vector3(0.026, 0.085, 0.016), material, Vector3(0, 0, -0.45))
	_box(parent, at, Vector3(0.065, 0.02, 0.016), material, Vector3(0, 0, 0.25))


## Flache Platte aus einem Umriss um den Ursprung (Stern).
func _plate(parent: Node3D, outline: Array[Vector2], depth: float, at: Transform3D, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		for side: float in [-1.0, 1.0]: # Mitte steht vor, das gibt Facetten
			var a := Vector3(p.x, p.y, 0)
			var b := Vector3(q.x, q.y, 0)
			_triangle(tool, Vector3(0, 0, side * depth), a, b, Vector3(0, 0, side))
	_add(parent, _indexed(tool), at, material)


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized() # Godot: im Uhrzeigersinn = Vorderseite
	var corners: Array = [a, b, c]
	if normal.dot(outward) < 0.0:
		normal = -normal
		corners = [a, c, b]
	for corner: Vector3 in corners:
		tool.set_uv(Vector2.ZERO)
		tool.set_normal(normal)
		tool.add_vertex(corner)


static func _indexed(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	return tool.commit()


## Drehkörper um die Y-Achse aus [Höhe, Radius]. gap = halber Öffnungswinkel vorn (rad), squash = Tiefe zu Breite.
func _lathe(parent: Node3D, profile: Array, gap: float, squash: float, material: Material) -> void:
	const AROUND := 28
	var rows: Array = []
	for point: Array in profile:
		var row: Array = []
		for i in AROUND + 1:
			var a := lerpf(gap, TAU - gap, float(i) / AROUND)
			row.append(Vector3(sin(a) * point[1], point[0], -cos(a) * point[1] * squash))
		rows.append(row)
	_sheet(parent, rows, func(p: Vector3) -> Vector3: return Vector3(p.x, 0, p.z), material)


## Strähne oder Band entlang von Punkten: flacher Querschnitt, zur Spitze schmaler (blunt = Restbreite am Ende).
## sway = wie stark sie weht, center = davon weg zeigt die flache Seite (Kopfmitte).
func _strand(parent: Node3D, points: Array, width: float, thick: float, material: Material, sway: float, blunt := 0.0,
		center := Vector3(INF, 0, 0)) -> void:
	const AROUND := 8
	# Weiche Kurve durch die Stützpunkte
	var curve := Curve3D.new()
	for i in points.size():
		var before: Vector3 = points[maxi(0, i - 1)]
		var after: Vector3 = points[mini(points.size() - 1, i + 1)]
		var tangent := (after - before) / 6.0
		curve.add_point(points[i], -tangent, tangent)
	var steps := 11
	var length := curve.get_baked_length()
	var seed := fposmod(absf((points[0] as Vector3).x * 7.3 + (points[-1] as Vector3).x * 13.7 + (points[-1] as Vector3).z * 5.1), 1.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in steps + 1:
		var t := float(k) / steps
		var at := curve.sample_baked(length * t)
		var along := (curve.sample_baked(minf(length, length * t + 0.01)) - curve.sample_baked(maxf(0.0, length * t - 0.01))).normalized()
		var out := (at - center).normalized() if is_finite(center.x) else Vector3.BACK
		var across := along.cross(out)
		across = across.normalized() if across.length() > 0.05 else along.cross(Vector3.RIGHT).normalized()
		out = across.cross(along).normalized()
		var taper := (0.55 + 0.45 * sin(minf(t * 2.2, 1.0) * PI / 2.0)) * maxf(blunt, sqrt(maxf(0.0, 1.0 - pow(t, 2.6))))
		taper = maxf(taper, 0.02)
		for i in AROUND + 1:
			var a := TAU * i / AROUND
			tool.set_uv(Vector2(float(i) / AROUND, t))
			tool.set_color(Color(sway, seed, 0))
			tool.set_normal((across * cos(a) * thick + out * sin(a) * width).normalized())
			tool.add_vertex(at + across * cos(a) * width * taper + out * sin(a) * thick * taper)
	_grid_indices(tool, steps, AROUND, 1)
	_add(parent, tool.commit(), Transform3D.IDENTITY, material)


func _sheet(parent: Node3D, rows: Array, outward: Callable, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns: int = rows[0].size() - 1
	for r in rows.size():
		for i in columns + 1:
			var p: Vector3 = rows[r][i]
			var du: Vector3 = rows[r][mini(i + 1, columns)] - rows[r][maxi(i - 1, 0)]
			var dv: Vector3 = rows[mini(r + 1, rows.size() - 1)][i] - rows[maxi(r - 1, 0)][i]
			var normal := du.cross(dv).normalized()
			if normal.dot(outward.call(p)) < 0.0:
				normal = -normal
			tool.set_uv(Vector2(float(i) / columns, float(r) / (rows.size() - 1)))
			tool.set_normal(normal)
			tool.add_vertex(p)
	_grid_indices(tool, rows.size() - 1, columns, 1)
	_add(parent, tool.commit(), Transform3D.IDENTITY, material)


## Dreiecke für ein Gitter; winding dreht die Vorderseite um.
static func _grid_indices(tool: SurfaceTool, down: int, across: int, winding: int) -> void:
	for r in down:
		for i in across:
			var a := r * (across + 1) + i
			var b := a + across + 1
			var corners: Array = [a, a + 1, b, a + 1, b + 1, b] if winding > 0 else [a, b, a + 1, a + 1, b, b + 1]
			for corner: int in corners:
				tool.add_index(corner)


static func _basis_along(direction: Vector3) -> Basis:
	var up := direction.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(side, up, side.cross(up))


func _add(parent: Node3D, mesh: Mesh, at: Transform3D, material: Material) -> void:
	if not _batches.has(parent):
		_batches[parent] = {}
	var tools: Dictionary = _batches[parent]
	if not tools.has(material):
		tools[material] = SurfaceTool.new()
		tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
	(tools[material] as SurfaceTool).append_from(mesh, 0, at)


func _commit() -> void:
	for parent: Node3D in _batches:
		for material: Material in _batches[parent]:
			var node := MeshInstance3D.new()
			node.set_meta("glatt", true) # keine Struktur auf Haut und Haaren
			node.mesh = (_batches[parent][material] as SurfaceTool).commit()
			node.material_override = material
			node.extra_cull_margin = 0.2
			parent.add_child(node)
	_batches.clear()
