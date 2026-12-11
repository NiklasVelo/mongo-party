extends Node3D
## Bühne von Klavier-Hero, nur Optik: Scheinwerfer, Publikum und die Spielfiguren als Band.
## Das Minispiel ruft rock(), stumble() und cheer() auf.

const FLOOR_Y := -0.6
const LIGHT_COLORS: Array[Color] = [Color(1.0, 0.3, 0.4), Color(1.0, 0.85, 0.35), Color(0.35, 0.95, 0.55),
	Color(0.4, 0.65, 1.0)]
const ROCK_TIME := 0.6
const STUMBLE_TIME := 0.55
## Danach stolpert dieselbe Figur kurz nicht wieder, sonst zappelt sie bei jedem Fehler.
const STUMBLE_PAUSE := 0.6
const CHEER_TIME := 6.0
const CHEER_SOUND_PAUSE := 12.0
## Publikum: Reihen links und rechts der Bühne
const ROWS := 4
const SEATS := 13
const GROUPS := 4

var _time := 0.0
var _members: Dictionary = {} # id -> { "node", "pos", "turn", "rock", "stumble" }
var _crowd: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _cheer := 0.0
var _sound_pause := 0.0
var _lights: Array[SpotLight3D] = []
var _targets: Array[Vector3] = []


func _ready() -> void:
	_build_lights()
	_build_crowd()


func _process(delta: float) -> void:
	_time += delta
	_cheer = maxf(0.0, _cheer - delta)
	_sound_pause = maxf(0.0, _sound_pause - delta)
	for id: int in _members:
		_move_member(_members[id], delta)
	var cheering := _cheer > 0.0
	for i in _crowd.size():
		var height := 0.45 if cheering else 0.05
		var tempo := 8.0 if cheering else 3.2
		_crowd[i].position.y = absf(sin(_time * tempo + i * 1.3)) * height
		_arms[i].visible = cheering
	for i in _lights.size():
		var swing := Vector3(sin(_time * 0.8 + i * 1.7) * 1.2, 0.0, sin(_time * 0.6 + i * 2.3) * 2.5)
		_lights[i].look_at(_targets[i] + swing)
		_lights[i].light_energy = 9.0 if cheering else 6.0


# --- Band ------------------------------------------------------------------------------

## Figur aufnehmen, nachdem sie an ihrem Platz steht. number bestimmt das Instrument.
func add_member(id: int, character: Character, number: int) -> void:
	_members[id] = { "node": character, "pos": character.position, "turn": character.rotation,
			"rock": 0.0, "stumble": 0.0 }
	var color := NetworkManager.get_player_color(id)
	match number % 4:
		0:
			_add_guitar(character, color)
		1:
			_add_drums(character, color)
		2:
			_add_keyboard(character, color)
		3:
			_add_microphone(character)


## Treffer: Die Figur rockt ein bisschen.
func rock(id: int) -> void:
	if _members.has(id) and _members[id]["stumble"] <= 0.0:
		_members[id]["rock"] = ROCK_TIME


## Verpasst: Sie stolpert kurz.
func stumble(id: int) -> void:
	if _members.has(id) and _members[id]["stumble"] <= -STUMBLE_PAUSE:
		_members[id]["stumble"] = STUMBLE_TIME
		_members[id]["rock"] = 0.0


func _move_member(member: Dictionary, delta: float) -> void:
	member["rock"] = maxf(0.0, member["rock"] - delta)
	member["stumble"] = maxf(-STUMBLE_PAUSE, member["stumble"] - delta)
	var lift := 0.0
	var tilt := Vector3.ZERO
	if member["stumble"] > 0.0:
		var t: float = 1.0 - member["stumble"] / STUMBLE_TIME
		tilt.x = -sin(t * PI) * 0.55
		tilt.z = sin(t * TAU * 1.5) * 0.2
	elif member["rock"] > 0.0:
		var strength := minf(1.0, member["rock"] / 0.2)
		lift = absf(sin(_time * 9.0)) * 0.15 * strength
		tilt = Vector3(sin(_time * 18.0) * 0.06, 0.0, sin(_time * 9.0) * 0.12) * strength
	var node: Node3D = member["node"]
	node.position = member["pos"] + Vector3(0, lift, 0)
	node.rotation = member["turn"] + tilt


func _add_guitar(character: Character, color: Color) -> void:
	character.holds_item = true
	var guitar := Node3D.new()
	guitar.position = Vector3(0.05, 1.0, -0.42)
	guitar.rotation.z = 0.45
	character.add_child(guitar)
	_add_box(guitar, Vector3(0.52, 0.4, 0.1), Vector3(-0.15, 0, 0), _flat(color.darkened(0.45)))
	_add_box(guitar, Vector3(0.14, 0.14, 0.11), Vector3(-0.1, 0, 0), _flat(Color(0.08, 0.07, 0.07)))
	_add_box(guitar, Vector3(0.75, 0.08, 0.06), Vector3(0.45, 0, 0), _flat(Color(0.35, 0.22, 0.12)))
	_add_box(guitar, Vector3(0.18, 0.13, 0.06), Vector3(0.9, 0, 0), _flat(Color(0.15, 0.1, 0.08)))


func _add_drums(character: Character, color: Color) -> void:
	var drums := Node3D.new()
	drums.position = Vector3(0, 0, -0.75)
	character.add_child(drums)
	var skin := _flat(Color(0.92, 0.9, 0.85))
	var bass := _add_cylinder(drums, 0.38, 0.4, Vector3(0, 0.38, 0), _flat(color.darkened(0.3)))
	bass.rotation.x = PI / 2.0
	var front := _add_cylinder(drums, 0.34, 0.42, Vector3(0, 0.38, 0), skin)
	front.rotation.x = PI / 2.0
	for side: float in [-1.0, 1.0]:
		_add_cylinder(drums, 0.22, 0.24, Vector3(side * 0.5, 0.75, 0.1), _flat(color.darkened(0.3)))
		_add_cylinder(drums, 0.2, 0.26, Vector3(side * 0.5, 0.75, 0.1), skin)
		_add_cylinder(drums, 0.28, 0.02, Vector3(side * 0.85, 1.15, 0), _flat(Color(0.9, 0.75, 0.3)))
		_add_cylinder(drums, 0.02, 1.15, Vector3(side * 0.85, 0.575, 0), _flat(Color(0.6, 0.6, 0.65)))


func _add_keyboard(character: Character, color: Color) -> void:
	character.holds_item = true
	var board := Node3D.new()
	board.position = Vector3(0, 0, -0.6)
	character.add_child(board)
	_add_box(board, Vector3(1.2, 0.1, 0.4), Vector3(0, 0.95, 0), _flat(color.darkened(0.5)))
	_add_box(board, Vector3(1.1, 0.02, 0.22), Vector3(0, 1.01, 0.07), _flat(Color(0.95, 0.94, 0.9)))
	for side: float in [-1.0, 1.0]:
		_add_box(board, Vector3(0.06, 0.9, 0.3), Vector3(side * 0.5, 0.45, 0), _flat(Color(0.15, 0.15, 0.17)))


func _add_microphone(character: Character) -> void:
	var metal := _flat(Color(0.6, 0.6, 0.65))
	_add_cylinder(character, 0.02, 1.35, Vector3(0.1, 0.675, -0.55), metal)
	_add_cylinder(character, 0.22, 0.04, Vector3(0.1, 0.02, -0.55), metal)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.09
	ball.height = 0.18
	head.mesh = ball
	head.material_override = _flat(Color(0.1, 0.1, 0.12))
	head.position = Vector3(0.1, 1.4, -0.5)
	character.add_child(head)


# --- Scheinwerfer -----------------------------------------------------------------------

func _build_lights() -> void:
	var metal := _flat(Color(0.12, 0.12, 0.14))
	_add_box(self, Vector3(22, 0.2, 0.2), Vector3(0, 6.4, -16), metal)
	for i in 4:
		var x := -7.5 + 5.0 * i
		var side := -1.0 if i < 2 else 1.0
		var light := _add_spot(Vector3(x, 6.2, -16), LIGHT_COLORS[i])
		_lights.append(light)
		_targets.append(Vector3(side * 5.0, FLOOR_Y, -5.0 if i % 3 == 0 else -9.0))
		# Gehäuse und sichtbarer Lichtkegel (Spitze am Scheinwerfer)
		_add_box(light, Vector3(0.45, 0.45, 0.6), Vector3(0, 0, 0.1), metal)
		var beam := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.2
		cone.bottom_radius = 1.9
		cone.height = 11.0
		cone.cap_top = false
		cone.cap_bottom = false
		beam.mesh = cone
		# Dieselbe Shader-Variante wie in core/shader_warmup.gd (durchsichtige Wände)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(LIGHT_COLORS[i], 0.05)
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.rotation.x = PI / 2.0
		beam.position.z = -5.7
		light.add_child(beam)
	# Von vorn, damit man die Band auch sieht
	for side: float in [-1.0, 1.0]:
		var front := _add_spot(Vector3(side * 9.0, 7.0, 5.0), Color(1.0, 0.92, 0.8))
		front.light_energy = 4.0
		front.look_at_from_position(front.position, Vector3(side * 4.8, 0.5, -7.0))


func _add_spot(pos: Vector3, color: Color) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.position = pos
	light.light_color = color
	light.spot_range = 24.0
	light.spot_angle = 18.0
	light.shadow_enabled = false
	add_child(light)
	return light


# --- Publikum ------------------------------------------------------------------------------

## Das Publikum jubelt eine Weile.
func cheer() -> void:
	_cheer = CHEER_TIME
	if _sound_pause <= 0.0:
		_sound_pause = CHEER_SOUND_PAUSE
		Sfx.play("jubel", -11.0, 0.0, self)


func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new() # überall dasselbe Publikum
	rng.seed = 1955
	var places: Array = []
	for group in GROUPS:
		places.append([])
	var wood := SurfaceMaterial.make(Color(0.16, 0.11, 0.1), SurfaceMaterial.Kind.WOOD)
	for side: float in [-1.0, 1.0]:
		for row in ROWS:
			var x := side * (8.8 + 1.15 * row)
			var y := FLOOR_Y + 0.45 * row
			if row > 0:
				_add_box(self, Vector3(1.15, 0.45 * row, SEATS * 1.5 + 1.0),
						Vector3(x, FLOOR_Y + 0.225 * row, -5.0 - SEATS * 0.75), wood)
			for seat in SEATS:
				var pos := Vector3(x + rng.randf_range(-0.15, 0.15), y,
						-5.5 - 1.5 * seat + rng.randf_range(-0.35, 0.35))
				places[rng.randi() % GROUPS].append([pos, Color.from_hsv(rng.randf(),
						rng.randf_range(0.3, 0.6), rng.randf_range(0.3, 0.6))])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	for group: Array in places:
		var node := Node3D.new()
		add_child(node)
		_crowd.append(node)
		node.add_child(_make_crowd_part(group, Vector3(0.6, 1.0, 0.4), [Vector3(0, 0.5, 0)], mat, 1.0))
		node.add_child(_make_crowd_part(group, Vector3(0.46, 0.46, 0.42), [Vector3(0, 1.27, 0)], mat, 1.35))
		var arms := _make_crowd_part(group, Vector3(0.15, 0.7, 0.15),
				[Vector3(-0.4, 1.3, 0), Vector3(0.4, 1.3, 0)], mat, 1.1)
		arms.visible = false
		node.add_child(arms)
		_arms.append(arms)


## Ein Körperteil für alle Leute einer Gruppe auf einmal.
func _make_crowd_part(group: Array, size: Vector3, offsets: Array, mat: Material, light: float) -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = group.size() * offsets.size()
	var i := 0
	for person: Array in group:
		for offset: Vector3 in offsets:
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, person[0] + offset))
			var color: Color = person[1]
			multi.set_instance_color(i, Color(color.r * light, color.g * light, color.b * light))
			i += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# --- Bauteile ---------------------------------------------------------------------------------

func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	return mat


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(parent, mesh, pos, mat)


func _add_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	return _add_mesh(parent, mesh, pos, mat)


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node
