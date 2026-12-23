extends Node3D
## Kulisse von Fast Typers: ein riesiger Schreibtisch am Abend. Die Bahn ist ein liniertes Blatt, dahinter stehen
## Lampe, Bücher, Stifte und eine Tasse, und eine Katze schläft. key_hit() lässt den getippten Buchstaben aus
## der Tastatur aufsteigen. Nur Optik; der dedizierte Server baut sie gar nicht erst.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const PaperShader := preload("res://minigames/fast_typers/papier.gdshader")
const Beam := preload("res://minigames/shared/light_cone.gdshader")

const DESK_Y := -0.1
const PAPER := Color(0.97, 0.94, 0.86)
const LETTERS := 10

var _letters: Array[Label3D] = []
var _next := 0
var _cat: Node3D
var _tail: Node3D
var _time := 0.0


## Bahn: from/to = Anfang und Ende in x, front = vordere Kante in z, start/finish = Linien in x.
func build(from: float, to: float, front: float, depth: float, lanes: int, start: float, finish: float) -> void:
	_desk()
	_paper(from, to, front, depth, lanes, start, finish)
	_gate(finish, front, depth)
	_lamp()
	_things()
	_build_cat()
	for i in LETTERS:
		var letter := Label3D.new()
		letter.font = PartyTheme.TitleFont
		letter.font_size = 110
		letter.pixel_size = 0.011
		letter.outline_size = 26
		letter.outline_modulate = PartyTheme.INK
		letter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		letter.no_depth_test = true
		letter.visible = false
		add_child(letter)
		_letters.append(letter)


func key_hit(character: String, at: Vector3, good: bool) -> void:
	if character == " " or _letters.is_empty():
		return
	var letter := _letters[_next]
	_next = (_next + 1) % _letters.size()
	letter.text = character
	letter.modulate = PartyTheme.GOLD if good else Color(1.0, 0.35, 0.3)
	letter.position = at + Vector3(0, 0.5, 0)
	letter.visible = true
	letter.scale = Vector3.ONE * 0.5
	var tween := letter.create_tween().set_parallel()
	tween.tween_property(letter, "position", letter.position + Vector3(randf_range(-0.5, 0.5), 2.6, 0.3), 0.6).set_ease(Tween.EASE_OUT)
	tween.tween_property(letter, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(letter, "modulate:a", 0.0, 0.3).set_delay(0.32)
	tween.chain().tween_callback(letter.hide)


func _process(delta: float) -> void:
	_time += delta
	if _cat:
		_cat.scale = Vector3(1.0, 1.0 + sin(_time * 1.5) * 0.025, 1.0) # atmet
		_tail.rotation.y = 0.25 + sin(_time * 0.8) * 0.18


func _desk() -> void:
	var poly := LowPoly.new(6)
	for i in 14: # Bohlen quer
		var z := 14.0 - i * 4.4
		poly.block(Vector3(110, 1.0, 4.36), Vector3(0, DESK_Y - 0.5, z), Color(0.44, 0.26, 0.17).lightened(poly.rng.randf() * 0.06))
	poly.commit(self, false, SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.WOOD, -10000.0, true))
	# Schreibunterlage unter Blatt und Tastatur
	var mat := LowPoly.new(7)
	mat.block(Vector3(27.0, 0.05, 19.5), Vector3(-1.4, DESK_Y + 0.02, -2.6), Color(0.13, 0.3, 0.3))
	mat.block(Vector3(26.4, 0.06, 18.9), Vector3(-1.4, DESK_Y + 0.02, -2.6), Color(0.17, 0.38, 0.37))
	mat.commit(self, false)


func _paper(from: float, to: float, front: float, depth: float, lanes: int, start: float, finish: float) -> void:
	var sheet := BoxMesh.new()
	sheet.size = Vector3(to - from, 0.1, depth)
	var ink := ShaderMaterial.new()
	ink.shader = PaperShader
	ink.set_shader_parameter(&"front", front)
	ink.set_shader_parameter(&"lane", depth / lanes)
	ink.set_shader_parameter(&"start", start)
	ink.set_shader_parameter(&"finish", finish)
	ink.set_shader_parameter(&"left", from)
	_put(sheet, Vector3((from + to) / 2.0, -0.05, front - depth / 2.0), ink)
	# Weitere Blätter schräg darunter
	var poly := LowPoly.new(8)
	poly.block(Vector3(15, 0.03, 9), Vector3(-3, DESK_Y + 0.06, front - depth / 2.0 + 1.4), PAPER.darkened(0.12), Vector3(0, 0.1, 0))
	poly.block(Vector3(14, 0.03, 9), Vector3(1.6, DESK_Y + 0.05, front - depth / 2.0 + 0.8), PAPER.darkened(0.2), Vector3(0, -0.14, 0))
	poly.commit(self, false)


## Zieltor aus zwei Bleistiften mit kariertem Klebeband.
func _gate(finish: float, front: float, depth: float) -> void:
	var poly := LowPoly.new(9)
	for z: float in [front, front - depth]:
		var foot := Vector3(finish + 0.55, 0, z)
		poly.cone(0.17, 0.17, 0.35, foot, Color(0.95, 0.5, 0.55), 6)
		poly.cone(0.19, 0.19, 0.25, foot + Vector3(0, 0.35, 0), Color(0.75, 0.76, 0.8), 6)
		poly.cone(0.17, 0.17, 2.7, foot + Vector3(0, 0.6, 0), Color(0.95, 0.72, 0.16), 6)
		poly.cone(0.17, 0.05, 0.42, foot + Vector3(0, 3.3, 0), Color(0.93, 0.78, 0.58), 6)
		poly.cone(0.055, 0.0, 0.16, foot + Vector3(0, 3.7, 0), Color(0.15, 0.15, 0.2), 6)
	var parts := 20
	for i in parts:
		for row in 2:
			poly.block(Vector3(0.06, 0.3, depth / parts), Vector3(finish + 0.55, 3.0 + row * 0.3, front - (i + 0.5) * depth / parts),
					Color(0.1, 0.09, 0.14) if (i + row) % 2 == 0 else Color(0.97, 0.96, 0.95))
	poly.commit(self)


func _lamp() -> void:
	var poly := LowPoly.new(10)
	var foot := Vector3(-19.6, DESK_Y, -14.5)
	var teal := Color(0.85, 0.3, 0.26)
	poly.cone(2.3, 2.0, 0.45, foot, teal, 14)
	poly.cone(0.2, 0.2, 7.0, foot + Vector3(0, 0.4, 0), Color(0.75, 0.72, 0.68), 7, Vector3(0, 0, 0.12))
	var elbow := foot + Vector3(-0.85, 7.3, 0)
	poly.rock(Vector3.ONE * 0.42, elbow, teal, 0.0, 8)
	poly.cone(0.2, 0.2, 5.0, elbow, Color(0.75, 0.72, 0.68), 7, Vector3(0.2, 0, -1.05))
	poly.commit(self)
	var head := Vector3(-11.0, 9.4, -9.6)
	var light := SpotLight3D.new()
	light.position = head
	light.spot_range = 34.0
	light.spot_angle = 58.0
	light.spot_attenuation = 0.6
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = 5.0
	add_child(light)
	light.look_at_from_position(head, Vector3(-1.0, 0, 0.5))


func _things() -> void:
	var poly := LowPoly.new(11)
	var rng := poly.rng
	# Bücherstapel links hinten, einer rechts
	var covers: Array[Color] = [Color(0.72, 0.24, 0.26), Color(0.22, 0.42, 0.66), Color(0.86, 0.62, 0.22), Color(0.3, 0.55, 0.38), Color(0.5, 0.34, 0.62)]
	for stack in 2:
		var at: Vector3 = [Vector3(-9.0, DESK_Y, -17.5), Vector3(19.5, DESK_Y, -11.5)][stack]
		var y := 0.0
		for i in 5 - stack:
			var thick := rng.randf_range(0.9, 1.4)
			var wide := Vector3(rng.randf_range(7.0, 8.6), thick, rng.randf_range(5.0, 6.0))
			var turn := Vector3(0, rng.randf_range(-0.16, 0.16) + stack * 0.3, 0)
			var frame := Transform3D(Basis.from_euler(turn), at + Vector3(0, y + thick / 2.0, 0))
			var cover := covers[(i + stack * 2) % covers.size()]
			poly.box(wide * Vector3(0.95, 0.76, 0.95), frame.translated_local(Vector3(0.15, 0, 0)), PAPER.darkened(0.08))
			for side: float in [-1.0, 1.0]:
				poly.box(Vector3(wide.x, thick * 0.12, wide.z), frame.translated_local(Vector3(0, side * thick * 0.44, 0)), cover)
			poly.box(Vector3(wide.x, thick, 0.14), frame.translated_local(Vector3(0, 0, wide.z / 2.0)), cover)
			for x: float in [-0.36, 0.36]:
				poly.box(Vector3(0.3, thick * 1.02, 0.16), frame.translated_local(Vector3(x * wide.x, 0, wide.z / 2.0 + 0.01)), Color(0.95, 0.8, 0.4))
			y += thick
	# Tasse
	var mug := Vector3(10.6, DESK_Y, -9.4)
	poly.cone(1.7, 1.9, 3.3, mug, Color(0.35, 0.62, 0.78), 14)
	poly.cone(1.93, 1.93, 0.25, mug + Vector3(0, 1.3, 0), PAPER, 14)
	poly.cone(1.6, 1.6, 0.04, mug + Vector3(0, 3.28, 0), Color(0.3, 0.17, 0.1), 14)
	for k in 7:
		var a := -PI / 2.0 + PI * k / 6.0
		poly.rock(Vector3(0.3, 0.32, 0.3), mug + Vector3(1.75 + cos(a) * 1.0, 1.7 + sin(a) * 0.95, 0), Color(0.35, 0.62, 0.78), 0.0, 6)
	# Stiftebecher
	var cup := Vector3(2.8, DESK_Y, -16.0)
	poly.cone(1.7, 1.7, 3.6, cup, Color(0.5, 0.36, 0.66), 8)
	poly.cone(1.78, 1.78, 0.3, cup + Vector3(0, 3.4, 0), PartyTheme.GOLD, 8)
	for i in 6:
		var lean := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.22, 0.22))
		var foot := cup + Vector3(cos(i) * 0.7, 2.6, sin(i) * 0.7)
		var tone: Color = [Color(0.95, 0.72, 0.16), Color(0.85, 0.28, 0.3), Color(0.3, 0.65, 0.4), Color(0.25, 0.5, 0.85)][i % 4]
		var tip := Basis.from_euler(lean)
		poly.cone(0.24, 0.24, 3.4 + i % 3, foot, tone, 6, lean)
		poly.cone(0.24, 0.06, 0.6, foot + tip * Vector3(0, 3.4 + i % 3, 0), Color(0.93, 0.78, 0.58), 6, lean)
	# Zettel, Radiergummi, Büroklammern, zerknülltes Papier
	var notes: Array[Color] = [Color(0.98, 0.86, 0.35), Color(0.98, 0.6, 0.7), Color(0.55, 0.85, 0.9)]
	for i in 6:
		var spot: Vector3 = [Vector3(15.0, 0, -2.0), Vector3(17.2, 0, 1.6), Vector3(-15.4, 0, -2.2), Vector3(-18.4, 0, 1.0), Vector3(14.4, 0, 4.4), Vector3(-15.8, 0, 3.6)][i]
		var frame := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), spot + Vector3(0, DESK_Y + 0.03, 0))
		poly.box(Vector3(2.7, 0.05, 2.7), frame, notes[i % 3])
		for line in 3:
			poly.box(Vector3(1.9 - line * 0.35, 0.02, 0.12), frame.translated_local(Vector3(-0.1, 0.04, -0.6 + line * 0.6)), notes[i % 3].darkened(0.45))
	poly.block(Vector3(2.4, 0.9, 1.3), Vector3(12.0, DESK_Y + 0.45, -4.2), Color(0.95, 0.94, 0.96), Vector3(0, 0.5, 0))
	poly.block(Vector3(1.5, 0.94, 1.34), Vector3(12.45, DESK_Y + 0.45, -4.45), Color(0.3, 0.45, 0.8), Vector3(0, 0.5, 0))
	for i in 7:
		var spot := Vector3([-13.4, -12.6, 11.4, 13.0, -18.0, 9.4, 18.6][i], DESK_Y, [-1.2, 5.4, 1.4, -6.8, -7.4, 5.8, -4.6][i])
		if i % 2 == 0:
			poly.rock(Vector3(0.75, 0.65, 0.7), spot + Vector3(0, 0.5, 0), PAPER, 0.3, 7)
		else:
			var clip := Transform3D(Basis(Vector3.UP, i * 1.3), spot + Vector3(0, 0.08, 0))
			for x: float in [-0.25, 0.0, 0.25]:
				poly.box(Vector3(0.07, 0.07, 1.3 - absf(x)), clip.translated_local(Vector3(x, 0, 0)), Color(0.75, 0.78, 0.85))
	poly.commit(self)
	# Dampf über der Tasse
	var steam := CPUParticles3D.new()
	steam.amount = 9
	steam.lifetime = 3.0
	steam.preprocess = 3.0
	steam.position = mug + Vector3(0, 3.5, 0)
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = 0.7
	steam.direction = Vector3.UP
	steam.spread = 12.0
	steam.gravity = Vector3.ZERO
	steam.initial_velocity_min = 0.6
	steam.initial_velocity_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	steam.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	steam.color_ramp = ramp
	var puff := SphereMesh.new()
	puff.radius = 0.42
	puff.height = 0.84
	puff.radial_segments = 8
	puff.rings = 4
	var fog := StandardMaterial3D.new()
	fog.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fog.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog.vertex_color_use_as_albedo = true
	puff.material = fog
	steam.mesh = puff
	add_child(steam)


## Eingerollte, schlafende Katze links neben der Tastatur (rechts läge sie hinter der Rangliste).
func _build_cat() -> void:
	var fur := Color(0.9, 0.55, 0.25)
	var pale := Color(0.98, 0.88, 0.74)
	var poly := LowPoly.new(13)
	poly.rock(Vector3(3.3, 1.9, 2.4), Vector3(0, 1.5, 0), fur, 0.05, 10)
	poly.rock(Vector3(1.9, 1.0, 1.6), Vector3(-0.6, 0.8, 1.5), pale, 0.05, 8)
	for i in 3:
		poly.block(Vector3(0.28, 0.12, 2.6), Vector3(0.2 + i * 0.9, 3.16 - i * i * 0.2, 0), fur.darkened(0.3), Vector3(0, 0, -0.18 * i))
	var head := Vector3(-2.7, 1.45, 1.3)
	poly.rock(Vector3(1.35, 1.15, 1.2), head, fur, 0.03, 9)
	poly.rock(Vector3(0.62, 0.42, 0.4), head + Vector3(-0.1, -0.35, 1.0), pale, 0.0, 7)
	poly.block(Vector3(0.22, 0.14, 0.12), head + Vector3(-0.1, -0.14, 1.36), Color(0.95, 0.5, 0.55))
	for side: float in [-1.0, 1.0]:
		poly.cone(0.46, 0.0, 0.85, head + Vector3(side * 0.7, 0.8, 0.1), fur, 4, Vector3(0, 0.6, -side * 0.25))
		poly.cone(0.26, 0.0, 0.55, head + Vector3(side * 0.68, 0.88, 0.3), Color(0.95, 0.65, 0.6), 4, Vector3(0, 0.6, -side * 0.25))
		poly.block(Vector3(0.42, 0.07, 0.08), head + Vector3(side * 0.5 - 0.1, 0.08, 1.12), Color(0.25, 0.14, 0.1), Vector3(0, side * 0.35, side * 0.2))
		poly.rock(Vector3(0.5, 0.32, 0.75), Vector3(-1.4 + side * 0.6, 0.3, 2.7), pale, 0.0, 7)
	_cat = poly.commit(self)
	_cat.position = Vector3(-14.4, DESK_Y, -7.6)
	_cat.rotation.y = 0.5
	var brush := LowPoly.new(14)
	for i in 6:
		var a := i * 0.34
		brush.rock(Vector3(0.62, 0.55, 0.62) * (1.0 - i * 0.06), Vector3(sin(a) * 2.6 - 0.4, 0.5, cos(a) * 2.6 - 2.6), fur if i < 5 else pale, 0.04, 7)
	_tail = brush.commit(self)
	_tail.position = _cat.position + Vector3(2.0, 0, 1.0)


func _put(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
