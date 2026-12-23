extends Node3D
## Kulisse des Pointen-Battles: ein Comedy-Keller mit Ziegelwand, Neonschildern, Klavier, Bar und Publikum. Zu sehen
## ist nur der Streifen unter der Anzeige, deshalb liegt alles Wichtige tief. Bei der Auflösung zeigen zwei
## Lachmeter die Stimmen, und das Publikum lacht. Nur Optik, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const BrickShader := preload("res://minigames/pointen_battle/ziegel.gdshader")

const WALL_Z := -2.6
const PINK := Color(1.0, 0.25, 0.6)
const CYAN := Color(0.2, 0.8, 1.0)
const WOOD := Color(0.5, 0.29, 0.17)
const BULBS := 10
const HA_COUNT := 14

var _brick := ShaderMaterial.new()
var _crowd: Crowd
var _fx: Fx
var _cones: Array[ShaderMaterial] = []
var _cone_goal := 0.0
var _cone_power := 0.0
var _meters: Array = [] # je Seite Array[MeshInstance3D]
var _meter_goal: Array[float] = [0.0, 0.0]
var _meter_now: Array[float] = [0.0, 0.0]
var _bulb_on: Array[StandardMaterial3D] = []
var _bulb_off: StandardMaterial3D
var _boost := 0.0
var _has: Array[Label3D] = []
var _ha_left := 0
var _ha_wait := 0.0
var _ha_next := 0


func build(game: Node, mics: Array[Vector3]) -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(game)
	_room()
	_neon()
	_piano(Vector3(-8.3, 0, -0.9))
	_bar(Vector3(8.2, 0, -1.1))
	for at in mics:
		_microphone(at)
		_cone(at)
	for side in 2:
		_meter(Vector3(-6.3 if side == 0 else 6.3, 0, 1.7), side)
	# Die ersten Reihen von hinten, nur die Köpfe ragen ins Bild
	_crowd = Crowd.new()
	add_child(_crowd)
	_crowd.add_rows(Vector3(-4.2, 0.38, 6.2), Vector3(4.2, 0.38, 6.2), 1, Vector3(0, 0, 1.0), Color(0.3, 0.2, 0.45), 0.95)
	_crowd.set_mood(0.1)
	for i in HA_COUNT:
		var label := Label3D.new()
		label.text = "HA!" if i % 3 else "HAHA!"
		label.font = PartyTheme.TitleFont
		label.font_size = 96
		label.pixel_size = 0.0045
		label.outline_size = 22
		label.outline_modulate = PartyTheme.INK
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.visible = false
		add_child(label)
		_has.append(label)


## Auflösung: Anteil der Stimmen je Seite (0..1) und ob es ein Abräumer ist.
func reveal(shares: Array, sweep: bool, winner_at: Vector3, won: bool) -> void:
	if _crowd == null:
		return
	_cone_goal = 1.0
	for side in 2:
		_meter_goal[side] = shares[side]
	_ha_left = HA_COUNT if sweep else (6 if won else 2)
	_crowd.cheer(3.2 if sweep else 1.8)
	_boost = 1.0
	if won:
		_fx.confetti(winner_at + Vector3.UP * 1.8, [PartyTheme.GOLD, PINK, CYAN], 44 if sweep else 24, 0.8)


func calm() -> void:
	_cone_goal = 0.0
	_meter_goal = [0.0, 0.0]
	_ha_left = 0


func finale(at: Vector3) -> void:
	if _crowd == null:
		return
	_crowd.cheer(4.0)
	_ha_left = 6
	_fx.confetti(at + Vector3.UP * 2.0, [PartyTheme.GOLD, PINK, CYAN, Color.WHITE], 44)


func _process(delta: float) -> void:
	_boost = maxf(0.0, _boost - delta * 0.7)
	_brick.set_shader_parameter(&"boost", _boost)
	_cone_power = move_toward(_cone_power, _cone_goal, delta * 4.0)
	for cone in _cones:
		cone.set_shader_parameter(&"power", 0.4 * _cone_power)
	for side in 2:
		_meter_now[side] = move_toward(_meter_now[side], _meter_goal[side], delta * 1.1)
		for i in _meters[side].size():
			(_meters[side][i] as MeshInstance3D).material_override = \
					_bulb_on[mini(i * 3 / BULBS, 2)] if _meter_now[side] * BULBS > i + 0.05 else _bulb_off
	_ha_wait -= delta
	if _ha_left > 0 and _ha_wait <= 0.0:
		_ha_wait = 0.16
		_ha_left -= 1
		_laugh(_has[_ha_next % HA_COUNT])
		_ha_next += 1


func _laugh(label: Label3D) -> void:
	var from := Vector3(randf_range(-6.4, 6.4), 1.9, 5.0)
	label.position = from
	label.rotation.z = randf_range(-0.2, 0.2)
	label.modulate = [PartyTheme.GOLD, PINK.lightened(0.3), CYAN.lightened(0.3)][randi() % 3]
	label.scale = Vector3.ONE * 0.3
	label.visible = true
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector3.ONE * randf_range(0.5, 0.8), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position", from + Vector3(randf_range(-0.4, 0.4), 1.1, -0.6), 1.1)
	tween.chain().tween_callback(label.hide)


func _room() -> void:
	_brick.shader = BrickShader
	_brick.set_shader_parameter(&"left_color", PINK)
	_brick.set_shader_parameter(&"right_color", CYAN)
	var quad := QuadMesh.new()
	quad.size = Vector2(30, 12)
	_put(quad, Vector3(0, 6, WALL_Z), _brick)
	# Dielen, runder Teppich, Bodenstrahler
	var planks := LowPoly.new(11)
	for i in 44:
		var z := 6.0
		var x := (i - 21.5) * 0.62
		while z > WALL_Z:
			var long := planks.rng.randf_range(1.6, 3.4)
			planks.block(Vector3(0.6, 0.2, long - 0.02), Vector3(x, -0.1, z - long / 2.0), WOOD.darkened(planks.rng.randf() * 0.28))
			z -= long
	planks.commit(self, true)
	var poly := LowPoly.new(12)
	for ring: Array in [[4.9, PartyTheme.GOLD.darkened(0.15)], [4.72, Color(0.42, 0.07, 0.2)], [3.9, PartyTheme.GOLD.darkened(0.25)], [3.8, Color(0.52, 0.1, 0.25)]]:
		_ellipse(poly, Vector3(0, 0.012 + 0.004 * (5.0 - ring[0]), 2.0), ring[0], ring[0] * 0.36, ring[1])
	poly.block(Vector3(30, 0.3, 0.12), Vector3(0, 0.15, WALL_Z + 0.08), WOOD.darkened(0.5))
	for i in 7:
		var x := (i - 3.0) * 3.7
		poly.block(Vector3(0.6, 0.2, 0.3), Vector3(x, 0.1, WALL_Z + 0.4), Color(0.12, 0.1, 0.16))
		poly.block(Vector3(0.48, 0.03, 0.2), Vector3(x, 0.21, WALL_Z + 0.4), Color(1.0, 0.75, 0.4), Vector3.ZERO, true)
	# Plakate: nur bunte Formen
	for i in 6:
		var x: float = [-5.9, -4.3, -1.65, 1.65, 4.3, 5.9][i]
		var paper: Color = [Color(0.95, 0.75, 0.25), Color(0.3, 0.7, 0.75), Color(0.9, 0.4, 0.45)][i % 3]
		var at := Vector3(x, 1.75, WALL_Z + 0.03)
		var tilt := Vector3(0, 0, [0.05, -0.04, 0.03][i % 3])
		poly.block(Vector3(0.82, 1.1, 0.02), at, paper.darkened(0.35), tilt)
		poly.block(Vector3(0.62, 0.1, 0.03), at + Vector3(0, 0.4, 0.01), paper.lightened(0.5), tilt)
		if i % 2:
			poly.rock(Vector3(0.24, 0.24, 0.03), at + Vector3(0, 0, 0.02), paper.lightened(0.2), 0.0, 10)
			poly.block(Vector3(0.26, 0.05, 0.03), at + Vector3(0, -0.08, 0.05), Color(0.1, 0.05, 0.12), tilt)
			for s: float in [-0.09, 0.09]:
				poly.block(Vector3(0.05, 0.08, 0.03), at + Vector3(s, 0.07, 0.05), Color(0.1, 0.05, 0.12), tilt)
		else:
			for k in 4:
				poly.block(Vector3(0.5 - 0.08 * (k % 2), 0.07, 0.03), at + Vector3(0, 0.12 - k * 0.15, 0.01), Color(0.1, 0.05, 0.12), tilt)
	poly.commit(self, false)


func _ellipse(poly: LowPoly, at: Vector3, wide: float, deep: float, color: Color) -> void:
	for i in 36:
		var a := TAU * i / 36.0
		var b := TAU * (i + 1) / 36.0
		poly.tri(at, at + Vector3(cos(a) * wide, 0, sin(a) * deep), at + Vector3(cos(b) * wide, 0, sin(b) * deep), color)
		poly.tri(at, at + Vector3(cos(b) * wide, 0, sin(b) * deep), at + Vector3(cos(a) * wide, 0, sin(a) * deep), color)


## Links ein lachendes Gesicht, rechts ein Mikrofon, aus Leuchtröhren.
func _neon() -> void:
	var tube := func(points: Array, center: Vector3, color: Color, closed: bool) -> void:
		var poly := LowPoly.new(1)
		for i in points.size() - (0 if closed else 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % points.size()]
			var span := b - a
			poly.block(Vector3(span.length() + 0.05, 0.075, 0.075), center + Vector3((a.x + b.x) / 2.0, (a.y + b.y) / 2.0, 0), color, Vector3(0, 0, span.angle()), true)
		poly.commit(self, false)
	var arc := func(r: Vector2, from: float, to: float, at: Vector2, steps: int) -> Array:
		var list: Array = []
		for i in steps + 1:
			var a := lerpf(from, to, float(i) / steps)
			list.append(at + Vector2(cos(a) * r.x, sin(a) * r.y))
		return list
	var face := Vector3(-7.5, 1.75, WALL_Z + 0.15)
	var pink := Color(1.6, 0.5, 1.0)
	tube.call(arc.call(Vector2(0.72, 0.72), 0.0, TAU * 23.0 / 24.0, Vector2.ZERO, 23), face, pink, true)
	tube.call([Vector2(-0.4, -0.08), Vector2(0.4, -0.08)] + arc.call(Vector2(0.4, 0.38), 0.0, -PI, Vector2(0, -0.08), 10), face, Color(1.8, 1.4, 0.5), false)
	for side: float in [-0.27, 0.27]:
		tube.call(arc.call(Vector2(0.14, 0.14), 0.0, PI, Vector2(side, 0.18), 5), face, Color(1.8, 1.4, 0.5), false)
	var mic := Vector3(7.5, 1.75, WALL_Z + 0.15)
	var cyan := Color(0.5, 1.4, 1.8)
	tube.call(arc.call(Vector2(0.3, 0.42), 0.0, TAU * 15.0 / 16.0, Vector2(0, 0.28), 15), mic, cyan, true)
	for y: float in [0.18, 0.38]:
		tube.call([Vector2(-0.27, y), Vector2(0.27, y)], mic, cyan, false)
	tube.call(arc.call(Vector2(0.5, 0.5), 0.0, -PI, Vector2(0, 0.1), 10), mic, Color(1.6, 0.5, 1.0), false)
	tube.call([Vector2(0, -0.4), Vector2(0, -0.72)], mic, Color(1.6, 0.5, 1.0), false)
	tube.call([Vector2(-0.3, -0.72), Vector2(0.3, -0.72)], mic, Color(1.6, 0.5, 1.0), false)
	for side: float in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(side * 7.6, 1.8, 0.2)
		light.light_color = PINK if side < 0 else CYAN
		light.light_energy = 1.6
		light.omni_range = 6.0
		add_child(light)


func _piano(at: Vector3) -> void:
	var poly := LowPoly.new(13)
	var black := Color(0.14, 0.1, 0.17)
	poly.block(Vector3(2.0, 1.25, 0.6), at + Vector3(0, 0.63, -0.2), black)
	poly.block(Vector3(2.1, 0.08, 0.72), at + Vector3(0, 1.28, -0.2), black.lightened(0.12))
	poly.block(Vector3(1.96, 0.12, 0.42), at + Vector3(0, 0.7, 0.24), black.lightened(0.06))
	poly.block(Vector3(1.8, 0.03, 0.3), at + Vector3(0, 0.78, 0.26), Color(0.95, 0.93, 0.88))
	for i in 17:
		if i % 7 not in [2, 6]:
			poly.block(Vector3(0.06, 0.05, 0.17), at + Vector3(-0.82 + i * 0.105, 0.81, 0.2), Color(0.06, 0.05, 0.08))
	for side: float in [-0.88, 0.88]:
		poly.block(Vector3(0.12, 0.66, 0.12), at + Vector3(side, 0.33, 0.36), black)
	poly.block(Vector3(0.6, 0.4, 0.03), at + Vector3(0, 1.05, 0.13), Color(0.95, 0.92, 0.82), Vector3(-0.15, 0, 0)) # Noten
	poly.block(Vector3(0.7, 0.1, 0.4), at + Vector3(0.2, 0.5, 1.0), PINK.darkened(0.4))
	for x: float in [-0.25, 0.25]:
		poly.block(Vector3(0.07, 0.46, 0.3), at + Vector3(0.2 + x, 0.23, 1.0), black)
	_lamp(poly, at + Vector3(0.75, 1.32, -0.2))
	poly.commit(self)


func _bar(at: Vector3) -> void:
	var poly := LowPoly.new(14)
	poly.block(Vector3(2.4, 1.0, 0.6), at + Vector3(0, 0.5, 0.2), WOOD.darkened(0.25))
	for i in 5:
		poly.block(Vector3(0.36, 0.7, 0.04), at + Vector3(-0.92 + i * 0.46, 0.5, 0.51), WOOD.darkened(0.05))
	poly.block(Vector3(2.6, 0.09, 0.8), at + Vector3(0, 1.04, 0.2), WOOD.lightened(0.18))
	var colors: Array[Color] = [Color(0.3, 0.75, 0.45), Color(0.95, 0.6, 0.2), Color(0.4, 0.6, 0.95), Color(0.9, 0.35, 0.45), Color(0.8, 0.8, 0.9)]
	for i in 5: # Limo und Gläser
		var x := -1.0 + i * 0.27
		poly.cone(0.075, 0.075, 0.26, at + Vector3(x, 1.08, 0.05), colors[i], 7)
		poly.cone(0.07, 0.03, 0.12, at + Vector3(x, 1.34, 0.05), colors[i].lightened(0.2), 7)
	for x: float in [0.45, 0.68]:
		poly.cone(0.07, 0.09, 0.2, at + Vector3(x, 1.08, 0.35), Color(1.0, 0.8, 0.35), 7)
		poly.block(Vector3(0.02, 0.24, 0.02), at + Vector3(x + 0.03, 1.28, 0.35), PINK, Vector3(0, 0, -0.25))
	_lamp(poly, at + Vector3(1.0, 1.08, 0.1))
	for x: float in [-0.7, 0.3]: # Hocker
		poly.cone(0.24, 0.24, 0.1, at + Vector3(x, 0.62, 1.05), CYAN.darkened(0.45), 10)
		poly.cone(0.04, 0.04, 0.62, at + Vector3(x, 0, 1.05), Color(0.5, 0.5, 0.58), 6)
		poly.cone(0.2, 0.05, 0.05, at + Vector3(x, 0, 1.05), Color(0.5, 0.5, 0.58), 8)
	poly.commit(self)


func _lamp(poly: LowPoly, at: Vector3) -> void:
	poly.cone(0.12, 0.04, 0.08, at, PartyTheme.GOLD.darkened(0.2), 8)
	poly.cone(0.02, 0.02, 0.2, at + Vector3.UP * 0.06, PartyTheme.GOLD.darkened(0.2), 5)
	poly.block(Vector3(0.24, 0.2, 0.24), at + Vector3.UP * 0.34, Color(1.0, 0.72, 0.38), Vector3.ZERO, true)


func _microphone(at: Vector3) -> void:
	var poly := LowPoly.new(15)
	var metal := Color(0.32, 0.32, 0.4)
	poly.cone(0.26, 0.2, 0.05, at, metal.darkened(0.3), 14)
	poly.cone(0.028, 0.028, 1.2, at + Vector3.UP * 0.05, metal, 6)
	poly.cone(0.045, 0.06, 0.2, at + Vector3(0, 1.22, 0.02), metal.darkened(0.45), 8, Vector3(-0.5, 0, 0))
	poly.rock(Vector3(0.1, 0.12, 0.1), at + Vector3(0, 1.47, -0.1), Color(0.75, 0.75, 0.82), 0.0, 9)
	poly.cone(0.105, 0.105, 0.03, at + Vector3(0, 1.43, -0.085), PartyTheme.GOLD, 9, Vector3(-0.5, 0, 0))
	poly.commit(self)


func _cone(at: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.16
	mesh.bottom_radius = 1.2
	mesh.height = 6.0
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 20
	var light := ShaderMaterial.new()
	light.shader = Beam
	light.set_shader_parameter(&"power", 0.0)
	_put(mesh, at + Vector3(0, 3.0, -0.4), light)
	_cones.append(light)


## Lachmeter: Säule mit Lämpchen, die bei der Auflösung nach den Stimmen angehen.
func _meter(at: Vector3, side: int) -> void:
	var poly := LowPoly.new(16)
	poly.block(Vector3(0.62, 0.12, 0.5), at + Vector3(0, 0.06, 0), Color(0.12, 0.09, 0.16))
	poly.block(Vector3(0.42, 2.0, 0.22), at + Vector3(0, 1.1, 0), Color(0.2, 0.13, 0.3))
	for x: float in [-0.23, 0.23]:
		poly.block(Vector3(0.05, 2.06, 0.26), at + Vector3(x, 1.1, 0), PartyTheme.GOLD.darkened(0.12))
	for y: float in [0.1, 2.12]:
		poly.block(Vector3(0.52, 0.06, 0.28), at + Vector3(0, y, 0), PartyTheme.GOLD.darkened(0.12))
	poly.commit(self)
	if _bulb_off == null:
		_bulb_off = _bulb(Color(0.24, 0.2, 0.32))
		_bulb_on = [_bulb(Color(0.4, 1.6, 0.6)), _bulb(Color(1.8, 1.4, 0.35)), _bulb(Color(2.0, 0.55, 0.7))]
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 0.13, 0.06)
	var list: Array = []
	for i in BULBS:
		list.append(_put(mesh, at + Vector3(0, 0.25 + i * 0.19, 0.13), _bulb_off))
	_meters.append(list)


func _bulb(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _put(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
