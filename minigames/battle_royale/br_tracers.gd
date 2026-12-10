extends MeshInstance3D
## Leuchtspuren und Mündungsblitze aller Schüsse in einem einzigen Mesh: Bei Dauerfeuer von acht
## Spielern entstehen so keine Hunderte Knoten je Sekunde. Nur Optik.

const LIFE := 0.12
const FLASH_LIFE := 0.05

var _shots: Array = [] # [von, nach, Alter, Blitz?]
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 500.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.4, 2.4, 2.4) # heller als 1: leuchtet
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat


func add_shot(from: Vector3, to: Vector3, flash := true) -> void:
	if _shots.size() < 120:
		_shots.append([from, to, 0.0, flash])


func _process(delta: float) -> void:
	if not _shots.is_empty() or _im.get_surface_count() > 0:
		_im.clear_surfaces()
	_shots = _shots.filter(func(s: Array) -> bool:
		s[2] += delta
		return s[2] < LIFE)
	var camera := get_viewport().get_camera_3d()
	if _shots.is_empty() or camera == null:
		return
	var eye := camera.global_position
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Array in _shots:
		var alpha: float = 1.0 - s[2] / LIFE
		_quad(s[0], s[1], eye, 0.025, Color(1.0, 0.85, 0.45, alpha))
		if s[3] and s[2] < FLASH_LIFE:
			_quad(s[0] - Vector3(0, 0.14, 0), s[0] + Vector3(0, 0.14, 0), eye, 0.14, Color(1.0, 0.75, 0.3, 0.9))
	_im.surface_end()


func _quad(a: Vector3, b: Vector3, eye: Vector3, half: float, color: Color) -> void:
	var side := (b - a).cross(eye - a).normalized() * half
	_im.surface_set_color(color)
	for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
		_im.surface_add_vertex(v)
