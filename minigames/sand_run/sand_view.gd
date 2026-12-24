extends Node3D
## Zeigt das Spielfeld von Sand Run und macht es begehbar. Alle Felder einer Ebene sind ein MultiMesh, das Absacken und
## Zerbröseln rechnet sand.gdshader; auch über 2000 Felder kosten so nur eine Handvoll Zeichenaufrufe. Die Kollision
## liegt ohne Knoten direkt im PhysicsServer3D, ein Körper je Feld.

const Field := preload("res://minigames/sand_run/sand_field.gd")
const SandShader := preload("res://minigames/sand_run/sand.gdshader")
const THICKNESS := 0.45
## So viele Felder zerbröseln höchstens zugleich (eines braucht dafür 1,3 s).
const CRUMBS := 160

var _field: Field
var _layers: Array[MultiMesh] = []
var _crumbs: MultiMesh
var _next_crumb := 0
var _bodies: Array[RID] = [] # je Feld, ungültig außerhalb der runden Ebene
var _shape := RID()
var _solid: ShaderMaterial
var _loose: ShaderMaterial
var _clock := 0.0
var _seeds := PackedFloat32Array()
var _pressed := PackedFloat32Array() # Zeitpunkt des Betretens, -1 = heil


func build(field: Field) -> void:
	_field = field
	_bodies.resize(field.states.size())
	if NetworkManager.is_dedicated_server():
		return # der Server rechnet nur mit Feldern, seine Figuren haben keine Physik
	_build_bodies()
	_solid = _material(false)
	_loose = _material(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2965
	_seeds.resize(field.states.size())
	_pressed.resize(field.states.size())
	_pressed.fill(-1.0)
	for i in _seeds.size():
		_seeds[i] = rng.randf()
	var tile := BoxMesh.new()
	tile.size = Vector3(Field.TILE, THICKNESS, Field.TILE)
	var tool := SurfaceTool.new()
	tool.append_from(tile, 0, Transform3D(Basis.IDENTITY, Vector3(0, -THICKNESS / 2.0, 0))) # Oberseite auf y = 0
	var mesh := tool.commit()
	for layer in Field.LAYERS:
		var multi := _multi(mesh, field.per_layer, _solid)
		for i in field.per_layer:
			var index := layer * field.per_layer + i
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, field.center(index)))
			multi.set_instance_custom_data(i, _data(index))
		_layers.append(multi)
	_crumbs = _multi(_lumps(), CRUMBS, _loose)
	for i in CRUMBS:
		_crumbs.set_instance_transform(i, Transform3D.IDENTITY)
		_crumbs.set_instance_custom_data(i, Color(-100, 0, 0, 0))


func _material(crumble: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SandShader
	material.set_shader_parameter(&"crumble", crumble)
	material.set_shader_parameter(&"sink_time", Field.SINK_TIME)
	return material


func _multi(mesh: Mesh, count: int, material: Material) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	var reach := _field.radius(Field.LAYERS - 1) + 2.0
	var tall := Field.LAYER_SPACING * Field.LAYERS + 10.0
	multi.custom_aabb = AABB(Vector3(-reach, 2.0 - tall, -reach), Vector3(reach * 2.0, tall, reach * 2.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)
	return multi


## Ein Feld aus 3 × 3 Klumpen; die Farbe trägt Lage und Zufall für den Shader.
func _lumps() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var part := Field.TILE / 3.0
	var box := BoxMesh.new()
	box.size = Vector3(part, THICKNESS, part)
	var arrays := box.get_mesh_arrays()
	for i in 9:
		var at := Vector3((i % 3 - 1) * part, -THICKNESS / 2.0, (i / 3 - 1) * part)
		var tint := Color(at.x / Field.TILE + 0.5, at.z / Field.TILE + 0.5, rng.randf())
		for k: int in arrays[Mesh.ARRAY_INDEX]:
			tool.set_color(tint)
			tool.set_normal(arrays[Mesh.ARRAY_NORMAL][k])
			tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][k] + at)
	return tool.commit()


func _data(index: int) -> Color:
	var standing := _field.states[index] <= Field.State.SINKING
	return Color(_pressed[index], 0.0 if standing else 1.0, _seeds[index], index / _field.per_layer)


func _process(delta: float) -> void:
	_clock += delta
	if _solid:
		_solid.set_shader_parameter(&"now", _clock)
		_loose.set_shader_parameter(&"now", _clock)


## Von wo aus die Kamera auf wen schaut: Sand höherer Ebenen dazwischen macht Platz.
func look(eye: Vector3, focus: Vector3) -> void:
	for material in [_solid, _loose]:
		material.set_shader_parameter(&"eye", eye)
		material.set_shader_parameter(&"focus", focus)
		material.set_shader_parameter(&"focus_layer", float(Field.layer_below(focus.y)))


# --- Zustand zeigen (das Feld selbst ist schon geändert) ----------------------------------------------

func show_pressed(index: int) -> void:
	if _solid:
		_pressed[index] = _clock
		_refresh(index)


func show_dropped(index: int) -> void:
	_set_solid(index, false)
	if _solid:
		_refresh(index)
		_crumbs.set_instance_transform(_next_crumb, Transform3D(Basis.IDENTITY, _field.center(index)))
		_crumbs.set_instance_custom_data(_next_crumb, Color(_clock, 0, _seeds[index], index / _field.per_layer))
		_next_crumb = (_next_crumb + 1) % CRUMBS


func show_restored(index: int) -> void:
	_set_solid(index, true)
	if _solid:
		_pressed[index] = -1.0
		_refresh(index)


func _refresh(index: int) -> void:
	_layers[index / _field.per_layer].set_instance_custom_data(index % _field.per_layer, _data(index))


# --- Kollision ----------------------------------------------------------------------------------------

func _build_bodies() -> void:
	_shape = PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(_shape, Vector3(Field.TILE, THICKNESS, Field.TILE) / 2.0)
	var space := get_world_3d().space
	for i in _bodies.size():
		if _field.states[i] == Field.State.OUTSIDE:
			continue
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, _shape)
		PhysicsServer3D.body_set_collision_layer(body, 1)
		PhysicsServer3D.body_set_collision_mask(body, 0)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM,
				Transform3D(Basis.IDENTITY, _field.center(i) + Vector3(0, -THICKNESS / 2.0, 0)))
		PhysicsServer3D.body_set_space(body, space)
		_bodies[i] = body


func is_solid(index: int) -> bool:
	return _bodies[index].is_valid() and PhysicsServer3D.body_get_collision_layer(_bodies[index]) != 0


func _set_solid(index: int, solid: bool) -> void:
	if _bodies[index].is_valid():
		PhysicsServer3D.body_set_collision_layer(_bodies[index], 1 if solid else 0)


func _exit_tree() -> void:
	for body in _bodies:
		if body.is_valid():
			PhysicsServer3D.free_rid(body)
	_bodies.clear()
	if _shape.is_valid():
		PhysicsServer3D.free_rid(_shape)
		_shape = RID()
