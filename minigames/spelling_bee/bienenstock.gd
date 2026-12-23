extends Node3D
## Kulisse von Spelling Bee: Bühne in einem Bienenstock. Wabenwand, Wachsboden, Honig, Blüten und Bienen, die bei
## einem richtigen Wort ausschwärmen (cheer) und bei einem falschen kurz stocken (startle). Nur Optik; der
## dedizierte Server baut keine Bühne.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const CombShader := preload("res://minigames/spelling_bee/waben.gdshader")
const Fx := preload("res://minigames/shared/fx.gd")

const WAX := Color(0.86, 0.64, 0.34)
const HONEY := Color(1.0, 0.62, 0.1)
const BARK := Color(0.42, 0.26, 0.15)
const PETALS: Array[Color] = [Color(0.98, 0.52, 0.62), Color(0.98, 0.95, 0.9), Color(0.62, 0.5, 0.95), Color(1.0, 0.72, 0.3)]
const BEES := 13

var _bees: Array = [] # [Knoten, linker Flügel, rechter Flügel, Mitte, Versatz, Tempo]
var _comb := ShaderMaterial.new()
var _joy := 0.0
var _shock := 0.0
var _time := 0.0
var _flight := 0.0
var _fx: Fx


func build(game: Node, spot: Vector3) -> void:
	_fx = Fx.of(game)
	_wall()
	_stage()
	_garland()
	_microphone(spot)
	_swarm()


## Sitzbank aus Wachs, wo die Ausgeschiedenen Platz nehmen.
func bench(size: Vector3, at: Vector3) -> void:
	var poly := LowPoly.new(5)
	poly.block(size, at, WAX.darkened(0.12))
	poly.block(Vector3(size.x + 0.12, 0.08, size.z + 0.1), at + Vector3(0, size.y / 2.0, 0), WAX.lightened(0.15))
	for i in int(size.x / 0.55):
		poly.cone(0.17, 0.17, 0.03, at + Vector3((i + 0.5) * 0.55 - size.x / 2.0 + 0.05, -0.02, size.z / 2.0 - 0.01), HONEY, 6, Vector3(PI / 2.0, 0, 0))
	poly.commit(self)


func cheer(at: Vector3) -> void:
	_joy = 1.0
	_fx.confetti(at + Vector3(0, 2.2, 0.3), [HONEY, PartyTheme.GOLD, Color.WHITE], 34)


func startle() -> void:
	_shock = 1.0


func _process(delta: float) -> void:
	_time += delta
	_joy = maxf(0.0, _joy - delta * 0.4)
	_shock = maxf(0.0, _shock - delta * 1.2)
	_flight += delta * (1.0 + _joy * 3.0) * (1.0 - _shock * 0.85)
	_comb.set_shader_parameter(&"glow", 0.12 + _joy * 0.6)
	for bee: Array in _bees:
		var node: Node3D = bee[0]
		var middle: Vector3 = bee[3]
		var t: float = _flight * bee[5] + bee[4]
		var wide := 1.0 + _joy * 0.8
		var goal := middle + Vector3(sin(t) * 1.3 * wide, sin(t * 2.3) * 0.45 + sin(_time * 5.0 + bee[4]) * 0.06, cos(t * 0.8) * 0.8)
		var way := goal - node.position
		node.position = goal
		if absf(way.x) > 0.0005:
			node.rotation.y = lerp_angle(node.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-6.0 * delta))
		var flap := sin(_time * 55.0 + bee[4]) * 0.7
		(bee[1] as Node3D).rotation.z = 0.35 + flap
		(bee[2] as Node3D).rotation.z = -0.35 - flap


func _wall() -> void:
	_comb.shader = CombShader
	# Leicht gebogene Wand aus sieben Feldern, damit es wie ein Hohlraum wirkt
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	const STEPS := 28
	for s in STEPS + 1:
		var f := float(s) / STEPS
		var a := lerpf(-1.15, 1.15, f)
		for up: float in [0.0, 1.0]:
			strip.set_normal(Vector3(-sin(a), 0, cos(a)))
			strip.set_uv(Vector2(f * 30.0, up * 14.0))
			strip.add_vertex(Vector3(sin(a) * 15.0, up * 14.0 - 2.0, 11.4 - cos(a) * 14.0))
	var wall := MeshInstance3D.new()
	wall.mesh = strip.commit()
	wall.material_override = _comb
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)


## Boden aus sechseckigen Wachsplatten, vorn tropft Honig über die Kante.
func _stage() -> void:
	var poly := LowPoly.new(8)
	var rng := poly.rng
	poly.block(Vector3(26, 0.3, 6.4), Vector3(0, -0.21, -0.2), WAX.darkened(0.45))
	const R := 0.62
	for row in 7:
		for column in 24:
			var x := (column - 11.5) * R * 1.76 + (R * 0.88 if row % 2 else 0.0)
			var z := 2.55 - row * R * 1.53
			if absf(x) < 12.6:
				poly.cone(R * 0.97, R * 0.93, 0.07, Vector3(x, -0.07, z), WAX.darkened(rng.randf() * 0.2), 6, Vector3(0, PI / 6.0, 0))
	poly.block(Vector3(26, 4.2, 0.4), Vector3(0, -2.3, 2.95), BARK)
	poly.block(Vector3(26, 0.26, 0.34), Vector3(0, -0.12, 3.14), HONEY.lightened(0.1))
	for i in 34:
		var x := (i - 16.5) * 0.74 + rng.randf_range(-0.2, 0.2)
		var long := rng.randf_range(0.25, 1.5)
		poly.cone(0.1, 0.16, long, Vector3(x, -0.12 - long, 3.2), HONEY, 6)
		poly.rock(Vector3(0.15, 0.2, 0.14), Vector3(x, -0.16 - long, 3.2), HONEY.lightened(0.12), 0.0, 6)
	poly.commit(self)


## Seiten und oben: Ranken mit Blüten, hängende Honiggläser als Lampen, Tropfen von der Decke.
func _garland() -> void:
	var poly := LowPoly.new(9)
	var rng := poly.rng
	for side: float in [-1.0, 1.0]:
		for i in 9:
			var at := Vector3(side * (8.7 + sin(i * 1.3) * 0.35), i * 0.85 - 0.1, -0.6 - i * 0.08)
			poly.cone(0.12, 0.1, 0.95, at, Color(0.3, 0.52, 0.24), 5, Vector3(0, 0, side * 0.25 * cos(i * 1.3)))
			poly.rock(Vector3(0.42, 0.1, 0.24), at + Vector3(side * -0.4, 0.4, 0.15), Color(0.36, 0.64, 0.28), 0.1, 6)
			if i % 2 == 0:
				_blossom(poly, at + Vector3(-side * 0.35, 0.75, 0.35), PETALS[(i / 2 + int(side > 0.0)) % PETALS.size()], 0.34)
		for i in 5: # Blumen am Bühnenrand
			var foot := Vector3(side * (6.4 + i * 0.95), 0, 2.2 + rng.randf_range(-0.2, 0.25))
			var tall := rng.randf_range(0.5, 1.1)
			poly.cone(0.05, 0.04, tall, foot, Color(0.3, 0.55, 0.25), 5)
			_blossom(poly, foot + Vector3(0, tall, 0.06), PETALS[(i + 1) % PETALS.size()], 0.24)
	for i in 26: # Honig von oben
		var x := (i - 12.5) * 0.82 + rng.randf_range(-0.2, 0.2)
		var long := rng.randf_range(0.5, 2.0)
		poly.cone(0.24, 0.07, long, Vector3(x, 8.9, 0.4), HONEY, 6, Vector3(PI, 0, 0))
		poly.rock(Vector3(0.13, 0.2, 0.13), Vector3(x, 8.9 - long, 0.4), HONEY.lightened(0.1), 0.0, 6)
	poly.block(Vector3(24, 1.2, 1.4), Vector3(0, 9.4, 0.3), WAX.darkened(0.25))
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var jar := Vector3(side * (6.9 + k * 1.5), 5.7 - k * 1.5, 0.7)
			poly.block(Vector3(0.04, 9.0 - jar.y, 0.04), Vector3(jar.x, (9.0 + jar.y) / 2.0 + 0.4, jar.z), BARK)
			poly.cone(0.4, 0.4, 0.16, jar + Vector3(0, 0.42, 0), Color(0.8, 0.3, 0.26), 8)
			poly.cone(0.36, 0.36, 0.1, jar + Vector3(0, 0.34, 0), Color(0.95, 0.95, 0.9), 8)
			poly.block(Vector3(0.62, 0.66, 0.62), jar, Color(1.0, 0.68, 0.2), Vector3(0, 0.6, 0), true)
	poly.commit(self, false)
	for side: float in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(side * 6.5, 4.6, 2.4)
		light.light_color = Color(1.0, 0.74, 0.36)
		light.light_energy = 2.0
		light.omni_range = 9.0
		add_child(light)


func _blossom(poly: LowPoly, at: Vector3, color: Color, size: float) -> void:
	for i in 6:
		var a := TAU * i / 6.0
		poly.rock(Vector3(0.52, 0.52, 0.2) * size, at + Vector3(cos(a), sin(a), 0) * size * 0.72, color.darkened(0.05 * (i % 2)), 0.0, 6)
	poly.rock(Vector3(0.5, 0.5, 0.42) * size, at + Vector3(0, 0, size * 0.12), HONEY, 0.0, 6)


func _microphone(spot: Vector3) -> void:
	var poly := LowPoly.new(10)
	var foot := spot + Vector3(0, 0, 0.7)
	poly.cone(0.3, 0.24, 0.07, foot, PartyTheme.GOLD.darkened(0.2), 6)
	poly.cone(0.035, 0.035, 1.1, foot, Color(0.25, 0.22, 0.24), 6)
	poly.rock(Vector3(0.11, 0.15, 0.11), foot + Vector3(0, 1.22, 0), Color(0.25, 0.22, 0.24), 0.0, 8)
	poly.cone(0.115, 0.115, 0.04, foot + Vector3(0, 1.17, 0), PartyTheme.GOLD, 8)
	poly.commit(self)


func _swarm() -> void:
	var body := LowPoly.new(11)
	var dark := Color(0.16, 0.11, 0.1)
	body.rock(Vector3(0.26, 0.25, 0.34), Vector3.ZERO, Color(1.0, 0.78, 0.18), 0.0, 8)
	for z: float in [-0.02, 0.17]:
		body.cone(0.262 - absf(z) * 0.22, 0.262 - absf(z) * 0.22, 0.09, Vector3(0, 0, z), dark, 8, Vector3(PI / 2.0, 0, 0))
	body.cone(0.05, 0.0, 0.14, Vector3(0, 0, 0.31), dark, 5, Vector3(PI / 2.0, 0, 0))
	body.rock(Vector3(0.19, 0.19, 0.17), Vector3(0, 0.05, -0.33), dark.lightened(0.1), 0.0, 8)
	for side: float in [-1.0, 1.0]:
		body.rock(Vector3(0.065, 0.085, 0.05), Vector3(side * 0.09, 0.09, -0.47), Color.WHITE, 0.0, 6)
		body.rock(Vector3(0.03, 0.045, 0.03), Vector3(side * 0.085, 0.09, -0.51), Color(0.05, 0.04, 0.05), 0.0, 5)
		body.cone(0.014, 0.014, 0.18, Vector3(side * 0.06, 0.2, -0.38), dark, 4, Vector3(-0.5, 0, -side * 0.4))
		body.rock(Vector3(0.035, 0.035, 0.035), Vector3(side * 0.13, 0.36, -0.46), HONEY, 0.0, 5)
	var model := body.commit(self, false)
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.9, 0.97, 1.0, 0.55)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wing_mesh := SphereMesh.new()
	wing_mesh.radius = 0.19
	wing_mesh.height = 0.03
	wing_mesh.radial_segments = 10
	wing_mesh.rings = 3
	wing_mesh.material = glass
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in BEES:
		var bee := Node3D.new()
		var shape := MeshInstance3D.new()
		shape.mesh = model.mesh
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bee.add_child(shape)
		var wings: Array[Node3D] = []
		for side: float in [-1.0, 1.0]:
			var joint := Node3D.new()
			joint.position = Vector3(side * 0.1, 0.2, -0.02)
			var wing := MeshInstance3D.new()
			wing.mesh = wing_mesh
			wing.position = Vector3(side * 0.19, 0, 0.04)
			joint.add_child(wing)
			bee.add_child(joint)
			wings.append(joint)
		# Neben der Tafel und über den Köpfen, nie vor dem Text (der liegt ohnehin auf dem Bildschirm)
		var side_x := -1.0 if i % 2 else 1.0
		var middle := Vector3(side_x * rng.randf_range(5.4, 8.6), rng.randf_range(1.6, 6.2), rng.randf_range(0.2, 2.4))
		if i % 5 == 0:
			middle = Vector3(rng.randf_range(-3.5, 3.5), rng.randf_range(2.7, 3.3), -1.9)
		add_child(bee)
		bee.position = middle
		bee.scale = Vector3.ONE * rng.randf_range(0.85, 1.25)
		_bees.append([bee, wings[1], wings[0], middle, rng.randf() * TAU, rng.randf_range(0.5, 1.0)])
	model.queue_free()
