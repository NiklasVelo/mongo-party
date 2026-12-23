extends Node3D
## Luft über dem Flakgelände: ziehende Nebelbänke, heller Schwelrauch aus Kratern und Ruinen, feine Asche.
## Nur Optik mit fester, eigener Saat. Im Gelände bleibt der Nebel dünn und flach und der Schwelrauch niedrig, damit man
## Geschütze findet und beim Zielen nach oben freie Sicht hat.

const Rules := preload("rules.gd")
const HazeShader := preload("dunst.gdshader")
const FireShader := preload("brand.gdshader")

const COLD := Color(0.25, 0.265, 0.31)
const WARM := Color(0.38, 0.2, 0.12)
## Schwelende Ruinen: Ort, Höhe der Rauchfahne (m)
const SMOULDER: Array = [[Vector3(84, 12, -48), 80.0], [Vector3(98, 8, -118), 100.0], [Vector3(-104, 18, -128), 120.0],
	[Vector3(-16, 14, -128), 85.0], [Vector3(156, 8, 92), 110.0], [Vector3(-108, 0, 52), 55.0], [Vector3(-52, 0, 146), 60.0],
	[Vector3(112, 10, 150), 90.0]]

var _rng := RandomNumberGenerator.new()
var _banks: Array = [] # [Transform3D, Farbe mit Dichte]


## ground: schlachtfeld.gd, für Krater und Bodenhöhe
func build(ground: Node3D) -> void:
	_rng.seed = 1889
	var low := Settings.quality == 0
	_plan_banks()
	_build_banks(low)
	for i in SMOULDER.size():
		var height: float = SMOULDER[i][1]
		_smoke(SMOULDER[i][0], Vector2(height * 0.55, height), i * 4.3)
	var smoking := 0
	for c: Array in ground._craters:
		if c[1] < 2.0 or smoking >= (5 if low else 10):
			continue
		var at: Vector3 = c[0]
		at.y = ground.height(at.x, at.z)
		var height := _rng.randf_range(5.0, 9.0)
		_smoke(at, Vector2(height * 0.6, height), smoking * 2.9 + 1.0)
		smoking += 1
	if not low:
		_ash()


func _plan_banks() -> void:
	for i in 22: # im Gelände: flach und dünn
		_bank(Vector3(_rng.randf_range(-1, 1) * Rules.GROUND.x, 0, _rng.randf_range(-1, 1) * Rules.GROUND.y),
				Vector2(_rng.randf_range(24, 38), _rng.randf_range(3.6, 5.8)), 0.9, 0.25)
	for i in 28: # Ring darum herum
		var a := TAU * (i + _rng.randf()) / 28.0
		_bank(Vector3(cos(a) * _rng.randf_range(72, 150), 0, sin(a) * _rng.randf_range(88, 160)),
				Vector2(_rng.randf_range(50, 85), _rng.randf_range(14, 25)), 0.85, _rng.randf_range(0.1, 0.7))
	for i in 10: # Straße nach Norden
		_bank(Vector3(66, 0, -190.0 + i * 42.0), Vector2(46, _rng.randf_range(10, 16)), 0.8, 0.6)
	for i in 14: # Tiergarten
		_bank(Vector3(_rng.randf_range(-320, -60), 0, _rng.randf_range(80, 270)), Vector2(_rng.randf_range(60, 95), _rng.randf_range(14, 24)), 0.9, 0.05)
	for i in 16: # zwischen den nahen Bäumen
		_bank(Vector3(_rng.randf_range(-170, -40), 0, _rng.randf_range(125, 240)), Vector2(_rng.randf_range(30, 50), _rng.randf_range(5, 9)), 0.85, 0.1)
	for i in 12: # über der Spree
		var x := -420.0 + i * 72.0
		_bank(Vector3(x, 0, -275.0 - (x + 30.0) * 0.12), Vector2(120, _rng.randf_range(20, 32)), 0.95, 0.15)


## warm 0..1: vom Mondlicht zum Feuerschein
func _bank(at: Vector3, size: Vector2, density: float, warm: float) -> void:
	var color := COLD.lerp(WARM, warm)
	color.a = density
	_banks.append([Transform3D(Basis.from_scale(Vector3(size.x, size.y, 1.0)), at + Vector3.DOWN * 0.3), color])


func _build_banks(low: bool) -> void:
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0, 0.5, 0)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = quad
	var used := range(0, _banks.size(), 2 if low else 1)
	multi.instance_count = used.size()
	for i in used.size():
		multi.set_instance_transform(i, _banks[used[i]][0])
		multi.set_instance_color(i, _banks[used[i]][1])
		multi.set_instance_custom_data(i, Color(_rng.randf(), 0, 0))
	var material := ShaderMaterial.new()
	material.shader = HazeShader
	material.render_priority = -1 # vor Lichtkegeln und Namensschildern gezeichnet, verdeckt sie also nicht
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 80.0
	add_child(node)


func _smoke(at: Vector3, size: Vector2, seed_value: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0, size.y / 2.0, 0)
	var material := ShaderMaterial.new()
	material.shader = FireShader
	material.set_shader_parameter(&"kind", 2)
	material.set_shader_parameter(&"seed", seed_value)
	material.render_priority = -1
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = size.x
	add_child(node)


## Ascheflocken, die über das Gelände treiben
func _ash() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = material
	var ash := CPUParticles3D.new()
	ash.mesh = quad
	ash.amount = 260
	ash.lifetime = 14.0
	ash.preprocess = 14.0
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(Rules.GROUND.x, 5.0, Rules.GROUND.y)
	ash.position.y = 9.0
	ash.direction = Vector3(1, -0.3, 0.2)
	ash.spread = 25.0
	ash.gravity = Vector3(0, -0.05, 0)
	ash.initial_velocity_min = 0.4
	ash.initial_velocity_max = 1.1
	ash.angle_max = 360.0
	ash.scale_amount_min = 0.5
	ash.scale_amount_max = 1.4
	ash.color = Color(0.42, 0.38, 0.36, 0.75)
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ash)
