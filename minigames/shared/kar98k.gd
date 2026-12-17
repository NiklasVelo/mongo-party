extends Node3D
## Repetiergewehr nach Art des Karabiners 98k mit Zielfernrohr, ganz aus Code: Schaft als
## extrudiertes Seitenprofil (Halbpistolengriff, Kolbenscheibe), Lauf mit Stufen, Handschutz,
## Ober- und Unterring, Kornschutz, Reinigungsstock, Kammer mit abgebogenem Kammerstängel,
## Sicherungsflügel, Abzugsbügel und ein Zielfernrohr mit Höhentrommel auf zwei Montagen.
## Echte Maße (Meter), Mündung zeigt nach -Z, Laufachse bei y = 0.
##
## Beweglich: set_bolt(drehen, zurück) für das Repetieren, set_loading() für die Patrone,
## die beim Nachladen ins Magazin gedrückt wird. Gleiche Waffe für alle Sniper-Modi:
## Ego-Ansicht (Kar98kView) und Figur in der Welt (detail = false spart Kleinteile).

const GunWoodShader := preload("res://minigames/scharfschuetzen/gun_wood.gdshader")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")

## Weg der Kammer beim Zurückziehen und Drehwinkel des Kammerstängels (echt: gut 80°)
const BOLT_TRAVEL := 0.085
const BOLT_TURN := 1.4
## Zielfernrohr: Höhe der Achse über dem Lauf und hinteres Ende (Okular)
const SCOPE_HEIGHT := 0.064
const EYEPIECE_Z := 0.118
## Auswurffenster (Hülsen fliegen hier heraus) und Mündung
const EJECTION_PORT := Vector3(0.012, 0.012, 0.02)
const MUZZLE := Vector3(0, 0.0, -0.67)

const WOOD := Color(0.45, 0.27, 0.13)
const METAL := Color(0.11, 0.11, 0.12)
const DARK := Color(0.05, 0.05, 0.055)
const BRIGHT := Color(0.32, 0.32, 0.34)
const BRASS := Color(0.78, 0.6, 0.28)
const COPPER := Color(0.55, 0.38, 0.25)
const LENS := Color(0.05, 0.1, 0.2, 0.99) # Schlüssel für das Glas

## Materialien dieses Gewehrs je Farbe (alle Gewehre nutzen dieselben Shader-Varianten)
var _materials: Dictionary = {}

var detail := true
## Kammer: verschiebt sich entlang +Z (zurück) ...
var bolt_slide: Node3D
## ... und dreht sich um die Laufachse (Kammerstängel hoch)
var bolt_turn: Node3D
## Kugel am Kammerstängel (für die Hand der Ego-Ansicht)
var knob: Node3D
## Patrone, die beim Nachladen von oben ins Magazin wandert
var loading_round: Node3D
## Oberste Patrone im Magazin, sichtbar bei offener Kammer
var top_round: Node3D

var _cycle: Tween


func _init(p_detail := true) -> void:
	detail = p_detail
	_build_stock()
	_build_barrel()
	_build_receiver()
	_build_bolt()
	_build_scope()
	top_round = make_cartridge()
	top_round.position = Vector3(0, -0.012, 0.005)
	top_round.visible = false
	add_child(top_round)
	loading_round = make_cartridge()
	loading_round.visible = false
	add_child(loading_round)


## Kammer stellen: turn 0 = verriegelt, 1 = Kammerstängel oben; travel 0 = vorn, 1 = hinten.
func set_bolt(turn: float, travel: float) -> void:
	bolt_turn.rotation.z = turn * BOLT_TURN
	bolt_slide.position.z = travel * BOLT_TRAVEL


## Patronen im Magazin sichtbar (nur bei offener Kammer).
func set_magazine(has_rounds: bool, open: bool) -> void:
	top_round.visible = has_rounds and open


## Nachladen: Patrone kommt von oben-rechts (Daumen) und wird ins Magazin gedrückt.
## progress < 0: keine Patrone zu sehen.
func set_loading(progress: float) -> void:
	loading_round.visible = progress >= 0.0
	if progress < 0.0:
		return
	var p := clampf(progress, 0.0, 1.0)
	# erst heranführen, dann senkrecht hinein
	var start := Vector3(0.05, 0.06, 0.03)
	var over := Vector3(0.0, 0.022, 0.012)
	var inside := Vector3(0.0, -0.012, 0.005)
	if p < 0.55:
		loading_round.position = start.lerp(over, p / 0.55)
		loading_round.rotation = Vector3(0.0, 0.0, lerpf(-0.9, 0.0, p / 0.55))
	else:
		loading_round.position = over.lerp(inside, (p - 0.55) / 0.45)
		loading_round.rotation = Vector3.ZERO
	loading_round.visible = p < 0.97


## Repetieren ohne Logik (Figuren der anderen Spieler nach ihrem Schuss).
func play_cycle() -> void:
	if _cycle:
		_cycle.kill()
	_cycle = create_tween()
	var phase := BoltAction.Phase
	var time: Dictionary = BoltAction.DURATION
	_cycle.tween_interval(time[phase.RECOIL])
	_cycle.tween_method(func(t: float) -> void: set_bolt(t, 0.0), 0.0, 1.0, time[phase.LIFT])
	_cycle.tween_method(func(t: float) -> void: set_bolt(1.0, t), 0.0, 1.0, time[phase.PULL])
	_cycle.tween_method(func(t: float) -> void: set_bolt(1.0, t), 1.0, 0.0, time[phase.PUSH])
	_cycle.tween_method(func(t: float) -> void: set_bolt(t, 0.0), 1.0, 0.0, time[phase.LOWER])


## Eine Patrone 7,92 × 57: Messinghülse mit Rille, Geschoss mit Spitze. Zeigt nach -Z.
static func make_cartridge(spent := false) -> Node3D:
	var root := Node3D.new()
	var case_mat := make_material(BRASS)
	_add_cylinder(root, 0.0059, 0.0059, 0.044, Vector3(0, 0, 0.012), case_mat, 8)  # Hülsenkörper
	_add_cylinder(root, 0.0059, 0.0043, 0.006, Vector3(0, 0, -0.013), case_mat, 8) # Schulter
	_add_cylinder(root, 0.0043, 0.0043, 0.008, Vector3(0, 0, -0.02), case_mat, 8)  # Hals
	_add_cylinder(root, 0.0057, 0.0057, 0.003, Vector3(0, 0, 0.0355), case_mat, 8) # Boden
	if not spent:
		var tip := make_material(COPPER)
		_add_cylinder(root, 0.0041, 0.0041, 0.01, Vector3(0, 0, -0.028), tip, 8)
		_add_cylinder(root, 0.0011, 0.0041, 0.015, Vector3(0, 0, -0.0405), tip, 8)
	return root


## Material je Farbe, einmal pro Gewehr gebaut.
func material(color: Color) -> Material:
	if not _materials.has(color):
		_materials[color] = lens_material() if color == LENS else make_material(color)
	return _materials[color]


## Holz mit Maserung, Metall brüniert, Messing und Kupfer glänzend.
static func make_material(color: Color) -> Material:
	var mat: Material
	if color == WOOD:
		var wood := ShaderMaterial.new()
		wood.shader = GunWoodShader
		wood.set_shader_parameter("albedo", color)
		mat = wood
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = color
		if color == BRASS or color == COPPER:
			std.metallic = 0.85
			std.roughness = 0.32
		elif color == BRIGHT:
			std.metallic = 0.85
			std.roughness = 0.28
		else:
			std.metallic = 0.7
			std.roughness = 0.42 if color == METAL else 0.6
		mat = std
	return mat


## Glas: dunkelblau, spiegelnd, leichter Schimmer (gleiche Variante wie bisher).
static func lens_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.1, 0.2)
	mat.metallic = 0.9
	mat.roughness = 0.05
	mat.rim_enabled = true
	mat.rim = 1.0
	mat.rim_tint = 0.2
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.45, 0.8)
	mat.emission_energy_multiplier = 0.35
	return mat


# --- Bau ---------------------------------------------------------------------------

## Schaft: Seitenprofil (z, y) entlang x extrudiert. Vorderschaft bis zum Oberring,
## Halbpistolengriff, Kolben mit Senkung nach unten.
func _build_stock() -> void:
	var profile := PackedVector2Array([
		Vector2(-0.462, -0.004), Vector2(-0.07, -0.006), Vector2(0.15, -0.008),
		Vector2(0.185, -0.016), Vector2(0.235, -0.03), Vector2(0.3, -0.036),
		Vector2(0.455, -0.048), Vector2(0.462, -0.06), Vector2(0.462, -0.168),
		Vector2(0.45, -0.176), Vector2(0.36, -0.14), Vector2(0.27, -0.1),
		Vector2(0.215, -0.082), Vector2(0.185, -0.08), Vector2(0.16, -0.064),
		Vector2(0.13, -0.05), Vector2(-0.06, -0.05), Vector2(-0.11, -0.036),
		Vector2(-0.462, -0.026),
	])
	var stock := MeshInstance3D.new()
	stock.mesh = _extrude(profile, 0.046, 0.006)
	stock.material_override = material(WOOD)
	_finish(stock)
	add_child(stock)
	# Handschutz oben auf dem Lauf
	var guard := MeshInstance3D.new()
	guard.mesh = _extrude(PackedVector2Array([
		Vector2(-0.0205, -0.012), Vector2(-0.0205, 0.002), Vector2(-0.016, 0.011), Vector2(-0.008, 0.0165),
		Vector2(0.008, 0.0165), Vector2(0.016, 0.011), Vector2(0.0205, 0.002), Vector2(0.0205, -0.012),
	]), 0.31, 0.002)
	guard.position = Vector3(0, 0, -0.28)
	guard.rotation.y = PI / 2.0
	guard.material_override = material(WOOD)
	_finish(guard)
	add_child(guard)
	# Schaftkappe (Stahl) und Kolbenscheibe zum Zerlegen der Kammer
	_box(Vector3(0.047, 0.124, 0.008), Vector3(0, -0.112, 0.464), METAL)
	if detail:
		_cylinder(0.011, 0.011, 0.003, Vector3(0.0235, -0.085, 0.36), METAL, Vector3(0, 0, PI / 2.0))
		_cylinder(0.004, 0.004, 0.004, Vector3(0.025, -0.085, 0.36), DARK, Vector3(0, 0, PI / 2.0))
		# Riemenschlitz im Kolben
		_box(Vector3(0.047, 0.008, 0.03), Vector3(0, -0.12, 0.33), DARK)


func _build_barrel() -> void:
	# Lauf mit Stufen, vorn dünner
	_cylinder(0.0118, 0.0105, 0.33, Vector3(0, 0, -0.235), METAL, Vector3(PI / 2.0, 0, 0))
	_cylinder(0.0098, 0.0088, 0.27, Vector3(0, 0, -0.535), METAL, Vector3(PI / 2.0, 0, 0))
	# Visierfuß mit Klappe vor dem Handschutz
	_box(Vector3(0.024, 0.016, 0.06), Vector3(0, 0.008, -0.095), METAL)
	_box(Vector3(0.02, 0.004, 0.05), Vector3(0, 0.017, -0.1), BRIGHT, Vector3(0.05, 0, 0))
	# Unterring und Oberring (Nase) mit Bajonetthalter
	_cylinder(0.0245, 0.0245, 0.012, Vector3(0, -0.012, -0.33), METAL, Vector3(PI / 2.0, 0, 0))
	_box(Vector3(0.05, 0.05, 0.04), Vector3(0, -0.012, -0.455), METAL)
	_box(Vector3(0.012, 0.012, 0.05), Vector3(0, -0.04, -0.47), METAL)
	# Kornschutz und Korn an der Mündung
	_cylinder(0.0135, 0.0135, 0.026, Vector3(0, 0.004, -0.645), METAL, Vector3(PI / 2.0, 0, 0))
	_cylinder(0.0105, 0.0105, 0.028, Vector3(0, 0.0, -0.645), DARK, Vector3(PI / 2.0, 0, 0))
	_box(Vector3(0.002, 0.012, 0.004), Vector3(0, 0.01, -0.645), BRIGHT)
	if detail:
		# Reinigungsstock unter dem Lauf, Riemenbügel am Unterring
		_cylinder(0.0035, 0.0035, 0.1, Vector3(0, -0.017, -0.53), BRIGHT, Vector3(PI / 2.0, 0, 0))
		_cylinder(0.0055, 0.0055, 0.008, Vector3(0, -0.017, -0.582), BRIGHT, Vector3(PI / 2.0, 0, 0))
		_box(Vector3(0.004, 0.018, 0.022), Vector3(0.026, -0.03, -0.33), METAL)


func _build_receiver() -> void:
	# Hülsenkopf vorn, Seitenwände um das Auswurffenster, Hülsenbrücke hinten
	_cylinder(0.0165, 0.0165, 0.06, Vector3(0, 0, -0.04), METAL, Vector3(PI / 2.0, 0, 0))
	_box(Vector3(0.005, 0.026, 0.075), Vector3(-0.0135, -0.002, 0.0275), METAL) # links (Daumenkerbe)
	_box(Vector3(0.005, 0.016, 0.075), Vector3(0.0135, -0.007, 0.0275), METAL)  # rechts, tiefer
	_cylinder(0.0165, 0.0165, 0.035, Vector3(0, 0, 0.0825), METAL, Vector3(PI / 2.0, 0, 0))
	_box(Vector3(0.026, 0.012, 0.11), Vector3(0, -0.014, 0.03), METAL) # Boden der Hülse
	# Kastenmagazin mit Bodenblech, Abzugsbügel, Abzug
	_box(Vector3(0.03, 0.022, 0.085), Vector3(0, -0.048, 0.0), METAL)
	_box(Vector3(0.034, 0.004, 0.09), Vector3(0, -0.06, 0.0), BRIGHT)
	_box(Vector3(0.008, 0.005, 0.08), Vector3(0, -0.085, 0.09), METAL)
	_box(Vector3(0.008, 0.044, 0.005), Vector3(0, -0.0655, 0.13), METAL)
	_box(Vector3(0.008, 0.044, 0.005), Vector3(0, -0.0655, 0.05), METAL)
	_box(Vector3(0.004, 0.034, 0.006), Vector3(0, -0.062, 0.092), BRIGHT, Vector3(-0.3, 0, 0))
	if detail:
		# Schrauben und Auswerfer
		_cylinder(0.004, 0.004, 0.048, Vector3(0, -0.04, -0.06), BRIGHT, Vector3(0, 0, PI / 2.0))
		_cylinder(0.004, 0.004, 0.048, Vector3(0, -0.04, 0.12), BRIGHT, Vector3(0, 0, PI / 2.0))


func _build_bolt() -> void:
	bolt_slide = Node3D.new()
	add_child(bolt_slide)
	bolt_turn = Node3D.new()
	bolt_slide.add_child(bolt_turn)
	# Kammer (blank poliert, typisch für den 98er), dreht sich mit dem Kammerstängel
	_cylinder(0.0095, 0.0095, 0.17, Vector3(0, 0, 0.035), BRIGHT, Vector3(PI / 2.0, 0, 0), bolt_turn)
	_box(Vector3(0.004, 0.004, 0.08), Vector3(0, 0.0095, 0.01), BRIGHT, Vector3.ZERO, bolt_turn) # Führungsleiste
	# Kammerstängel: nach rechts, dann nach unten abgebogen (Scharfschützen-Ausführung)
	_box(Vector3(0.046, 0.009, 0.009), Vector3(0.03, 0, 0.1), BRIGHT, Vector3.ZERO, bolt_turn)
	_box(Vector3(0.009, 0.026, 0.009), Vector3(0.05, -0.012, 0.1), BRIGHT, Vector3(0, 0, -0.35), bolt_turn)
	knob = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0105
	sphere.height = 0.021
	sphere.radial_segments = 12
	sphere.rings = 6
	(knob as MeshInstance3D).mesh = sphere
	(knob as MeshInstance3D).material_override = material(BRIGHT)
	knob.position = Vector3(0.056, -0.027, 0.1)
	_finish(knob as MeshInstance3D)
	bolt_turn.add_child(knob)
	# Schlösschen mit Sicherungsflügel dreht nicht mit
	_cylinder(0.0115, 0.0105, 0.032, Vector3(0, 0, 0.136), METAL, Vector3(PI / 2.0, 0, 0), bolt_slide)
	_box(Vector3(0.004, 0.016, 0.014), Vector3(0, 0.014, 0.142), BRIGHT, Vector3.ZERO, bolt_slide)
	_cylinder(0.006, 0.006, 0.012, Vector3(0, -0.002, 0.157), METAL, Vector3(PI / 2.0, 0, 0), bolt_slide)


## Zielfernrohr (vierfach) mit Höhentrommel auf zwei Montagen über der Hülse.
func _build_scope() -> void:
	var y := SCOPE_HEIGHT
	_cylinder(0.0125, 0.0125, 0.2, Vector3(0, y, -0.035), DARK, Vector3(PI / 2.0, 0, 0))
	_cylinder(0.0125, 0.02, 0.04, Vector3(0, y, -0.155), DARK, Vector3(-PI / 2.0, 0, 0)) # Objektivglocke
	_cylinder(0.02, 0.02, 0.022, Vector3(0, y, -0.186), DARK, Vector3(PI / 2.0, 0, 0))
	_cylinder(0.0125, 0.0165, 0.035, Vector3(0, y, 0.08), DARK, Vector3(PI / 2.0, 0, 0)) # Okular
	_cylinder(0.0165, 0.0165, 0.022, Vector3(0, y, 0.107), DARK, Vector3(PI / 2.0, 0, 0))
	# Montagen: Ringe mit Füßen auf der Hülse
	for z: float in [-0.065, 0.06]:
		_cylinder(0.0148, 0.0148, 0.014, Vector3(0, y, z), METAL, Vector3(PI / 2.0, 0, 0))
		_box(Vector3(0.014, y - 0.012, 0.014), Vector3(0, (y + 0.012) / 2.0 - 0.004, z), METAL)
	# Höhentrommel oben, Seitenverstellung rechts
	_cylinder(0.011, 0.011, 0.018, Vector3(0, y + 0.018, -0.01), METAL)
	if detail:
		_cylinder(0.0115, 0.0115, 0.004, Vector3(0, y + 0.028, -0.01), BRIGHT)
		_cylinder(0.008, 0.008, 0.014, Vector3(0.018, y, -0.01), METAL, Vector3(0, 0, PI / 2.0))
	var lens := _cylinder(0.018, 0.018, 0.002, Vector3(0, y, -0.198), DARK, Vector3(PI / 2.0, 0, 0))
	lens.material_override = material(LENS)
	var eye := _cylinder(0.0145, 0.0145, 0.002, Vector3(0, y, EYEPIECE_Z), DARK, Vector3(PI / 2.0, 0, 0))
	eye.material_override = material(LENS)


# --- Bausteine ---------------------------------------------------------------------

func _box(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(mesh, pos, rot, material(color), parent if parent else self)


## Zylinder entlang y; rot = (PI/2, 0, 0) legt ihn entlang z.
func _cylinder(top: float, bottom: float, height: float, pos: Vector3, color: Color,
		rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 14 if detail else 8
	mesh.rings = 1
	return _part(mesh, pos, rot, material(color), parent if parent else self)


static func _add_cylinder(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3,
		mat: Material, segments: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	part.rotation.x = -PI / 2.0 # Oberseite (top) zeigt nach -Z
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


func _part(mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	part.rotation = rot
	part.material_override = mat
	_finish(part)
	parent.add_child(part)
	return part


func _finish(part: MeshInstance3D) -> void:
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Seitenprofil (x = z-Koordinate, y = Höhe) mit Breite width entlang x extrudieren, Kanten um
## bevel gebrochen. Jede Fläche wird einzeln nach außen gedreht (_face), sonst sieht man hinein.
static func _extrude(profile: PackedVector2Array, width: float, bevel: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # kantige Flächen
	var half := width / 2.0
	var n := profile.size()
	var turn := 1.0 if Geometry2D.is_polygon_clockwise(profile) else -1.0
	# Normale jeder Kante nach außen, daraus das eingerückte Profil der Seitenflächen
	var normals := PackedVector2Array()
	for i in n:
		var edge := (profile[(i + 1) % n] - profile[i]).normalized()
		normals.append(Vector2(-edge.y, edge.x) * turn)
	if not Geometry2D.is_point_in_polygon((profile[0] + profile[1]) / 2.0 - normals[0] * 0.0005, profile):
		for i in n:
			normals[i] = -normals[i]
	var inner := PackedVector2Array()
	for i in n:
		var miter := (normals[i] + normals[posmod(i - 1, n)]).normalized()
		inner.append(profile[i] - miter * bevel / maxf(0.5, miter.dot(normals[i])))
	var tris := Geometry2D.triangulate_polygon(inner)
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side, 0, 0)
		for i in range(0, tris.size(), 3):
			var p: Array[Vector3] = []
			for k in 3:
				var v := inner[tris[i + k]]
				p.append(Vector3(side * half, v.y, v.x))
			_face(st, p[0], p[1], p[2], out)
		# gebrochene Kante zwischen Seitenfläche und Mantel
		for i in n:
			var j := (i + 1) % n
			var a := Vector3(side * half, inner[i].y, inner[i].x)
			var b := Vector3(side * half, inner[j].y, inner[j].x)
			var c := Vector3(side * (half - bevel), profile[j].y, profile[j].x)
			var d := Vector3(side * (half - bevel), profile[i].y, profile[i].x)
			var slope := out + Vector3(0, normals[i].y, normals[i].x)
			_face(st, a, b, c, slope)
			_face(st, a, c, d, slope)
	# Mantel rundherum
	var flat := half - bevel
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		var out := Vector3(0, normals[i].y, normals[i].x)
		_face(st, Vector3(-flat, a.y, a.x), Vector3(flat, a.y, a.x), Vector3(flat, b.y, b.x), out)
		_face(st, Vector3(-flat, a.y, a.x), Vector3(flat, b.y, b.x), Vector3(-flat, b.y, b.x), out)
	st.generate_normals()
	return st.commit()


## Dreieck, dessen Vorderseite nach out zeigt (Godot: Vorderseite im Uhrzeigersinn).
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var front := (c - a).cross(b - a).dot(out) > 0.0
	for v: Vector3 in ([a, b, c] if front else [a, c, b]):
		st.add_vertex(v)
