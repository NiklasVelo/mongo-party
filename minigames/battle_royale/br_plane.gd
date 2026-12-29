extends Node3D
## Das Flugzeug von Mongo Royale: dreimotoriger Transporter der 1930er, liebevoll geflickt. Vorne ist -Z. Die Spieler sitzen auf den
## Tragflächen (SEATS). Alles Feste steckt in einem Netz, dazu je Motor eine Propeller-Scheibe (aus dem Flieger).

const PropellerShader := preload("res://minigames/flieger/propeller.gdshader")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Kind := Mesher.Kind

## Sitzplätze (Füße der Figur), je sechs links und rechts.
const SEATS: Array[Vector3] = [
	Vector3(-2.6, 0.45, -0.4), Vector3(2.6, 0.45, -0.4), Vector3(-5.4, 0.55, -0.3), Vector3(5.4, 0.55, -0.3),
	Vector3(-7.0, 0.6, -0.2), Vector3(7.0, 0.6, -0.2), Vector3(-8.6, 0.65, -0.1), Vector3(8.6, 0.65, -0.1),
	Vector3(-4.0, 0.5, -0.35), Vector3(4.0, 0.5, -0.35), Vector3(-10.2, 0.7, 0.0), Vector3(10.2, 0.7, 0.0),
]

const BODY := Color(0.9, 0.55, 0.2)
const CREAM := Color(0.96, 0.92, 0.82)
const DARK := Color(0.18, 0.19, 0.23)
const TRIM := Color(0.72, 0.2, 0.16)
const GLASS := Color(0.32, 0.55, 0.68)
const STEEL := Color(0.62, 0.64, 0.68)
const FAR := -9.0

var _props: Array[ShaderMaterial] = []
var _phase := 0.0
var _part := Mesher.Part.new()


func build() -> void:
	# Rumpf aus Ringen: [z, halbe Breite, halbe Höhe, Mitte y]
	var rings := [[-6.6, 0.45, 0.45, -0.1], [-6.0, 0.95, 0.95, -0.05], [-4.6, 1.2, 1.25, 0.0], [-1.0, 1.25, 1.3, 0.0], [3.0, 1.2, 1.25, 0.05], [6.4, 0.85, 0.95, 0.3], [9.2, 0.3, 0.5, 0.65]]
	var sides := 12
	for r in rings.size() - 1:
		for i in sides:
			var a := _ring_point(rings[r], TAU * i / sides)
			var b := _ring_point(rings[r], TAU * (i + 1) / sides)
			var c := _ring_point(rings[r + 1], TAU * (i + 1) / sides)
			var d := _ring_point(rings[r + 1], TAU * i / sides)
			var middle := Vector3(0, rings[r][3], (a.z + c.z) / 2.0)
			var up := sin(TAU * (i + 0.5) / sides)
			var tone := CREAM if up < -0.2 else (TRIM if up < 0.1 else BODY)
			_part.tri_out(a, b, c, middle, tone, Kind.RIBS if tone == BODY else Kind.METAL, FAR)
			_part.tri_out(a, c, d, middle, tone, Kind.RIBS if tone == BODY else Kind.METAL, FAR)
	# Kanzel und Fenster
	_box(Vector3(1.5, 0.75, 1.5), Vector3(0, 1.35, -4.2), GLASS)
	for x: float in [-0.76, -0.25, 0.25, 0.76]:
		_box(Vector3(0.07, 0.8, 1.56), Vector3(x, 1.36, -4.2), CREAM)
	_box(Vector3(1.6, 0.1, 1.7), Vector3(0, 1.76, -4.15), BODY)
	for i in 6:
		for s: float in [-1.0, 1.0]:
			_part.cone(0.3, 0.3, 0.06, Vector3(s * 1.2, 0.42, -2.6 + i * 1.15), CREAM, Kind.PLAIN, 10, Vector3(0, 0, -s * PI / 2.0), FAR)
			_part.cone(0.22, 0.22, 0.08, Vector3(s * 1.2, 0.42, -2.6 + i * 1.15), GLASS, Kind.METAL, 10, Vector3(0, 0, -s * PI / 2.0), FAR)
	for s: float in [-1.0, 1.0]:
		var tilt := Vector3(0, s * -0.06, s * 0.04)
		_box(Vector3(9.0, 0.35, 3.2), Vector3(s * 5.6, 0.0, -1.0), BODY, tilt, Kind.RIBS)
		_part.cone(0.19, 0.19, 9.0, Vector3(s * 1.1, 0.0 - s * 0.0, -2.55 + 0.27), CREAM, Kind.METAL, 8, Vector3(0, 0, -s * (PI / 2.0 - 0.04)), FAR) # Vorderkante
		_box(Vector3(2.2, 0.3, 2.3), Vector3(s * 10.8, 0.3, -0.6), TRIM, tilt)
		_part.cone(0.15, 0.1, 0.24, Vector3(s * 11.95, 0.36, -0.7), Color(1.0, 0.25, 0.2) if s < 0.0 else Color(0.3, 1.0, 0.45), Kind.GLOW, 6, Vector3(0, 0, -s * PI / 2.0), FAR)
		for i in 6: # Sitzkissen auf der Tragfläche
			var seat := SEATS[i * 2 + (0 if s < 0.0 else 1)]
			_box(Vector3(0.9, 0.08, 0.8), seat + Vector3(0, -0.27, 0.05), [TRIM, Color(0.24, 0.46, 0.6), Color(0.95, 0.78, 0.3)][i % 3], Vector3(0, 0, s * 0.04), Kind.PLAIN)
		_box(Vector3(9.6, 0.07, 0.07), Vector3(s * 6.0, 0.62, 0.85), STEEL, tilt) # Haltestange hinter den Sitzen
		for i in 5:
			_box(Vector3(0.06, 0.62, 0.06), Vector3(s * (1.9 + i * 2.1), 0.34 + i * 0.04, 0.85), STEEL)
		_engine(Vector3(s * 4.0, -0.1, -2.6))
		# Fahrwerk mit Verkleidung
		_box(Vector3(0.16, 1.4, 0.16), Vector3(s * 2.2, -1.1, -1.6), STEEL)
		_box(Vector3(0.12, 1.3, 0.12), Vector3(s * 1.75, -1.0, -1.1), STEEL, Vector3(0.4, 0, s * 0.45))
		_part.cone(0.55, 0.55, 0.36, Vector3(s * 2.38, -1.9, -1.6), DARK, Kind.PLAIN, 14, Vector3(0, 0, PI / 2.0), FAR)
		_part.cone(0.24, 0.24, 0.4, Vector3(s * 2.4, -1.9, -1.6), CREAM, Kind.METAL, 10, Vector3(0, 0, PI / 2.0), FAR)
		_box(Vector3(0.44, 0.5, 1.25), Vector3(s * 2.2, -1.5, -1.6), TRIM)
		# Höhenleitwerk mit Streifen
		_box(Vector3(3.4, 0.18, 1.7), Vector3(s * 1.9, 0.85, 8.4), BODY, Vector3(0, s * -0.12, 0), Kind.RIBS)
		_box(Vector3(0.7, 0.2, 1.6), Vector3(s * 3.4, 0.85, 8.6), CREAM, Vector3(0, s * -0.12, 0))
	_engine(Vector3(0, -0.1, -6.3))
	# Seitenleitwerk: großes M, darunter ein Pflaster
	_box(Vector3(0.2, 2.7, 1.9), Vector3(0, 2.0, 8.5), TRIM, Vector3(-0.16, 0, 0))
	for s: float in [-1.0, 1.0]:
		for bar: Array in [[-0.5, 0.0, 1.2, 0.0], [0.5, 0.0, 1.2, 0.0], [-0.24, 0.17, 0.85, 0.55], [0.24, 0.17, 0.85, -0.55]]:
			_box(Vector3(0.05, bar[2], 0.2), Vector3(s * 0.11, 2.1 + bar[1], 8.5 + bar[0]), CREAM, Vector3(-bar[3], 0, 0), Kind.PLAIN)
		for k: float in [-1.0, 1.0]: # Pflaster auf dem Rumpf
			_box(Vector3(0.05, 0.9, 0.3), Vector3(s * 1.2, -0.35, 2.4), CREAM.darkened(0.12), Vector3(k * 0.8, 0, 0), Kind.PLAIN)
	add_child(_part.node())
	_part = null
	Sfx.attach_loop("propeller", self, -6.0, 25.0)


static func _ring_point(ring: Array, angle: float) -> Vector3:
	return Vector3(cos(angle) * ring[1], ring[3] + sin(angle) * ring[2], ring[0])


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 45.0, TAU * 100.0)
	for mat in _props:
		mat.set_shader_parameter("phase", _phase)


func _engine(pos: Vector3) -> void:
	var turn := Vector3(-PI / 2.0, 0, 0)
	_part.cone(0.62, 0.8, 1.0, pos + Vector3(0, 0, 0.9), BODY, Kind.METAL, 12, turn, FAR)
	_part.cone(0.82, 0.74, 0.5, pos + Vector3(0, 0, -0.1), CREAM, Kind.METAL, 12, turn, FAR)
	_part.cone(0.66, 0.66, 0.04, pos + Vector3(0, 0, -0.58), DARK, Kind.PLAIN, 12, turn, FAR)
	for i in 7: # Zylinder
		var a := TAU * i / 7.0
		_box(Vector3(0.16, 0.3, 0.1), pos + Vector3(cos(a) * 0.42, sin(a) * 0.42, -0.64), STEEL, Vector3(0, 0, a - PI / 2.0))
	_part.cone(0.2, 0.02, 0.38, pos + Vector3(0, 0, -0.66), TRIM, Kind.METAL, 10, turn, FAR)
	for s: float in [-1.0, 1.0]: # Auspuff
		_box(Vector3(0.14, 0.14, 0.7), pos + Vector3(s * 0.62, -0.45, 0.3), DARK)
	var disc := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 3.0)
	disc.mesh = quad
	disc.position = pos + Vector3(0, 0, -0.85)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = PropellerShader
	mat.set_shader_parameter("blur", 0.9)
	disc.material_override = mat
	_props.append(mat)
	add_child(disc)


func _box(size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO, kind := Kind.METAL) -> void:
	_part.block(size, pos, color, kind, rot, FAR)
