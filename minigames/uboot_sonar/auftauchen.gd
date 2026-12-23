extends Node3D
## Schlussbild von „U-Boot im Dunkeln“: Alle Boote sind aufgetaucht und liegen im Mondlicht auf dem Meer, das des Siegers
## vorn, die Figuren stehen in den Luken. Liegt hoch über dem Becken und ist bis zum Ende unsichtbar. Nur Optik.

const Look := preload("res://minigames/uboot_sonar/sonar_look.gd")
const SeaShader := preload("res://minigames/uboot_sonar/nachtmeer.gdshader")
const Fx := preload("res://minigames/shared/fx.gd")
const SkyShader := preload("res://minigames/uboot_sonar/nachthimmel.gdshader")

const HEIGHT := 80.0
## Lage der Boote nach Rang: der Sieger vorn, dahinter abwechselnd links und rechts.
const SPOTS: Array[Vector3] = [Vector3(0, 0, 0), Vector3(-5.6, 0, -4.2), Vector3(5.2, 0, -5.0), Vector3(-1.2, 0, -9.5), Vector3(-11.5, 0, -8.5),
	Vector3(10.8, 0, -10.0), Vector3(5.0, 0, -14.0), Vector3(-7.5, 0, -15.5), Vector3(-17.0, 0, -15.0), Vector3(16.5, 0, -16.5),
	Vector3(-1.5, 0, -20.0), Vector3(10.5, 0, -21.0)]

var _boats: Array = [] # [Wurzel, Körper, Startzeit]
var _time := 0.0
var _bursts := 0
var _color := Color.WHITE # Spielerfarbe des Siegers, fürs Konfetti
var camera := Camera3D.new()


func build() -> void:
	position.y = HEIGHT
	visible = false
	set_process(false)
	var plane := PlaneMesh.new()
	plane.size = Vector2(150, 110)
	plane.subdivide_width = 90
	plane.subdivide_depth = 66
	_put(plane, Vector3(0, 0, -38), SeaShader)
	var backdrop := QuadMesh.new()
	backdrop.size = Vector2(420, 170)
	_put(backdrop, Vector3(0, 75, -92), SkyShader)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.72, 0.82, 1.0)
	moon.light_energy = 0.9
	moon.rotation = Vector3(-0.75, 0.5, 0)
	add_child(moon)
	var glow := OmniLight3D.new() # warmes Licht von vorn auf den Sieger
	glow.light_color = Color(1.0, 0.82, 0.6)
	glow.light_energy = 3.0
	glow.omni_range = 11.0
	glow.position = Vector3(2.5, 3.2, 4.5)
	add_child(glow)
	camera.fov = 52.0
	camera.far = 400.0
	add_child(camera)


## Boote steigen nach Rang an ihren Plätzen auf; looks = je Boot { "look", "character" } wie in uboot_sonar.gd.
func show_boats(boats: Array, color: Color) -> void:
	_color = color
	visible = true
	set_process(true)
	camera.environment = environment()
	camera.make_current()
	for i in mini(boats.size(), SPOTS.size()):
		var look: Dictionary = boats[i]["look"]
		var root: Node3D = look["root"]
		root.reparent(self, false)
		root.position = SPOTS[i]
		root.rotation = Vector3(0, PI + SPOTS[i].x * 0.035, 0)
		root.visible = true
		(look["lights"] as Node3D).visible = false
		(look["windows"] as Node3D).visible = true
		(look["dome"] as Node3D).visible = false # Luke auf, die Figur steht darin
		(look["flash"] as ShaderMaterial).set_shader_parameter(&"power", 0.0)
		var character: Character = boats[i]["character"]
		character.scale = Vector3.ONE * 0.95
		character.position = Vector3(0, -0.05, 0)
		_boats.append([root, look["body"], i * 0.7])
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	# Langsam am Sieger vorbei
	camera.position = Vector3(3.6 - 0.35 * _time, 2.5, 7.4)
	camera.look_at(global_position + Vector3(0, 0.55, -0.6))
	if not _boats.is_empty() and _bursts < 4 and _time > [0.8, 0.95, 1.9, 2.2][_bursts]:
		var side := -1.6 if _bursts % 2 == 0 else 1.6
		Fx.of(get_parent()).confetti(global_position + Vector3(side, 0.8, 0.2), [_color, _color.lightened(0.45), PartyTheme.GOLD, Color.WHITE], 40, 0.8)
		_bursts += 1
	for boat: Array in _boats:
		var t: float = _time + boat[2]
		(boat[0] as Node3D).position.y = 0.02 + sin(t * 1.1) * 0.09 - 3.4 * pow(1.0 - clampf((_time - boat[2] * 0.12) / 0.9, 0.0, 1.0), 2.0)
		(boat[1] as Node3D).rotation = Vector3(sin(t * 0.9) * 0.03, 0, sin(t * 0.7 + 1.0) * 0.05)


## Umgebung für die Kamera des Schlussbilds: Mondnacht ohne den Nebel aus der Tiefe.
static func environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.46, 0.72)
	env.ambient_light_energy = 0.55
	VisualStyle.apply(env)
	return env


func _put(mesh: Mesh, at: Vector3, shader: Shader) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
