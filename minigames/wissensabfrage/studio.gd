extends Node3D
## Kulisse der Wissensabfrage: rundes Fernsehstudio mit Leuchtboden, Publikum ringsum, Lichtkegeln und einem
## schwebenden Fragezeichen über dem Podest. Der Boden zeigt die Restzeit als Lichtring und antwortet auf die
## Auflösung. Nur Optik, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const FloorShader := preload("res://minigames/wissensabfrage/leuchtboden.gdshader")

const DARK_LAYER := 2
const FLOOR_RADIUS := 9.0
const SIDES := 8
const CALM := Color(0.42, 0.34, 1.0)
const GOOD := Color(0.25, 1.0, 0.45)
const BAD := Color(1.0, 0.24, 0.2)
const GOLD := Color(1.0, 0.76, 0.25)

var _floor := ShaderMaterial.new()
var _crowd: Crowd
var _beams: Array[ShaderMaterial] = []
var _joints: Array[Node3D] = []
var _rings: Array[Node3D] = []
var _light: OmniLight3D
var _color := CALM
var _goal := CALM
var _wave := 9.0
var _time := 0.0
var _fx: Fx
var _dim_pending := true


func _ready() -> void:
	set_process(_light != null)


func build(game: Node) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(game)
	var disc := CylinderMesh.new()
	disc.top_radius = FLOOR_RADIUS
	disc.bottom_radius = FLOOR_RADIUS
	disc.height = 0.2
	disc.radial_segments = 64
	_floor.shader = FloorShader
	_floor.set_shader_parameter(&"radius", FLOOR_RADIUS)
	_put(self, disc, Vector3(0, -0.1, 0), _floor)
	_tribune()
	_podium()
	_lamps()
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 5.5, 0)
	_light.omni_range = 16.0
	_light.light_energy = 1.6
	add_child(_light)
	set_process(true)


## Neue Frage: Boden wird ruhig, das Publikum still. double = doppelte Punkte.
func question(double: bool) -> void:
	_goal = GOLD if double else CALM
	if _crowd:
		_crowd.set_mood(0.1)


## Restzeit 0 bis 1 als Lichtring.
func set_time(share: float) -> void:
	_floor.set_shader_parameter(&"time_left", share)


## Auflösung aus Sicht des eigenen Spielers; right = wie viele richtig lagen (Anteil).
func reveal(good: bool, right: float) -> void:
	if _light == null:
		return
	_floor.set_shader_parameter(&"time_left", 0.0)
	_goal = GOOD if good else BAD
	_color = _goal
	_wave = 0.0
	_crowd.set_mood(0.15 + 0.35 * right)
	if right > 0.0:
		_crowd.cheer(1.2 + right)


func finish(winners: Array[Vector3]) -> void:
	if _light == null:
		return
	_goal = GOLD
	_wave = 0.0
	_crowd.set_mood(1.0)
	_crowd.cheer(5.0)
	for at in winners:
		_fx.confetti(at + Vector3(0, 3.0, 0), [], 44)


func _process(delta: float) -> void:
	for people in _crowd.find_children("*", "MultiMeshInstance3D", true, false) if _dim_pending else []:
		(people as MultiMeshInstance3D).layers = DARK_LAYER # das Studiolicht meint die Bühne, nicht die Ränge
		_dim_pending = false
	_time += delta
	_wave += delta * 9.0
	_color = _color.lerp(_goal, 1.0 - exp(-3.0 * delta))
	_floor.set_shader_parameter(&"mood", _color)
	_floor.set_shader_parameter(&"wave", _wave)
	_light.light_color = Color(1.0, 0.94, 0.88).lerp(_color, 0.22)
	for i in _beams.size():
		_joints[i].rotation = Vector3(sin(_time * 0.5 + i * 1.7) * 0.12, 0, cos(_time * 0.42 + i * 2.3) * 0.12)
		_beams[i].set_shader_parameter(&"tint", _color.lerp(GOLD if i % 2 else Color.WHITE, 0.25))
	for i in _rings.size():
		_rings[i].rotation = Vector3(0.35 * sin(_time * 0.7 + i), _time * (0.8 if i else -0.6), 0.3 * cos(_time * 0.6 + i * 2.0))


## Acht Tribünen im Achteck, dazwischen Leuchtsäulen.
func _tribune() -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	var poly := LowPoly.new(21)
	var middle := FLOOR_RADIUS + 1.3
	var half := middle * tan(PI / SIDES) - 0.55
	for i in SIDES:
		var turn := Basis(Vector3.UP, TAU * i / SIDES)
		var out := turn * Vector3(0, 0, 1)
		var side := turn * Vector3(1, 0, 0)
		_crowd.add_rows(out * middle - side * half + Vector3(0, 0.75, 0), out * middle + side * half + Vector3(0, 0.75, 0), 6,
				out * 1.05 + Vector3(0, 0.72, 0), Color.TRANSPARENT, 0.9, Color(0.17, 0.12, 0.3))
		# Bande mit Lichtleiste
		var wall := Transform3D(turn, out * (FLOOR_RADIUS + 0.35))
		poly.box(Vector3(half * 2.0 + 0.9, 1.0, 0.3), wall.translated(Vector3(0, 0.45, 0)), Color(0.13, 0.09, 0.24))
		poly.box(Vector3(half * 2.0 + 0.9, 0.09, 0.36), wall.translated(Vector3(0, 0.98, 0)), Color(0.75, 0.55, 1.0), true)
		for k in 7:
			var x := (k - 3) * half / 3.4
			poly.box(Vector3(0.62, 0.42, 0.06), wall.translated(side * x + Vector3(0, 0.48, 0) - out * 0.16),
					[Color(0.32, 0.2, 0.62), Color(0.55, 0.3, 0.7)][k % 2])
		# Säule in der Ecke
		var corner := Basis(Vector3.UP, TAU * (i + 0.5) / SIDES) * Vector3(0, 0, FLOOR_RADIUS + 1.0)
		poly.cone(0.55, 0.45, 6.5, corner, Color(0.14, 0.1, 0.26), 8)
		for k in 6:
			poly.cone(0.62, 0.62, 0.16, corner + Vector3(0, 0.9 + k * 1.0, 0), [PartyTheme.GOLD, PartyTheme.VIOLET][k % 2], 8)
		poly.cone(0.75, 0.75, 0.3, corner + Vector3(0, 6.5, 0), PartyTheme.GOLD, 8)
	# Rückwand hinter den Rängen und Traverse im Kreis
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		var at := Transform3D(Basis(Vector3.UP, a), Basis(Vector3.UP, a) * Vector3(0, 6.0, 18.5))
		poly.box(Vector3(5.0, 14.0, 0.3), at, Color(0.1, 0.06, 0.2) if i % 2 else Color(0.13, 0.08, 0.25))
		poly.box(Vector3(0.12, 13.0, 0.1), at.translated_local(Vector3(2.3, 0, -0.22)), Color(0.5, 0.35, 1.0).darkened(0.3 * (i % 2)), true)
	poly.commit(self, false)


## Podest mit Goldkanten, darüber das Symbol in zwei drehenden Ringen und einem Lichtschein.
func _podium() -> void:
	var poly := LowPoly.new(22)
	poly.cone(1.5, 1.4, 0.22, Vector3.ZERO, Color(0.2, 0.13, 0.38), 12)
	poly.cone(1.42, 1.42, 0.05, Vector3(0, 0.22, 0), PartyTheme.GOLD, 12)
	poly.cone(1.3, 1.3, 0.06, Vector3(0, 0.22, 0), Color(0.22, 0.15, 0.42), 12)
	poly.cone(1.1, 0.95, 0.4, Vector3(0, 0.27, 0), Color(0.27, 0.18, 0.5), 12)
	poly.cone(0.97, 0.97, 0.05, Vector3(0, 0.67, 0), PartyTheme.GOLD, 12)
	poly.cone(0.84, 0.84, 0.06, Vector3(0, 0.67, 0), Color(0.3, 0.2, 0.62), 12)
	poly.commit(self)
	var glow := ShaderMaterial.new()
	glow.shader = Beam
	glow.set_shader_parameter(&"tint", Color(0.6, 0.75, 1.0))
	glow.set_shader_parameter(&"power", 0.35)
	var cone := CylinderMesh.new()
	cone.top_radius = 1.1
	cone.bottom_radius = 0.6
	cone.height = 2.2
	cone.cap_top = false
	cone.cap_bottom = false
	_put(self, cone, Vector3(0, 1.8, 0), glow)
	for i in 2:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.92 + i * 0.16
		ring.outer_radius = 0.98 + i * 0.16
		ring.rings = 40
		ring.ring_segments = 4
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color(1.9, 1.45, 0.5) if i == 0 else Color(1.1, 0.75, 2.0)
		var node := _put(self, ring, Vector3(0, 1.85, 0), paint)
		_rings.append(node)


func _lamps() -> void:
	for i in SIDES:
		var a := TAU * i / SIDES
		var joint := Node3D.new()
		joint.position = Vector3(sin(a) * 8.2, 9.5, cos(a) * 8.2)
		add_child(joint)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.18
		cone.bottom_radius = 1.5
		cone.height = 9.6
		cone.cap_top = false
		cone.cap_bottom = false
		var light := ShaderMaterial.new()
		light.shader = Beam
		light.set_shader_parameter(&"power", 0.22)
		_put(joint, cone, Vector3(0, -4.8, 0), light)
		_joints.append(joint)
		_beams.append(light)


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
