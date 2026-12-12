extends Node3D
## Anzeige der Bahn auf Clients (und im Host-Modus): Vasallen als kleine Blockwesen in Teamfarbe,
## deren Weg aus den Server-Paketen mit StateBuffer geglättet wird, und die Heilpakete.
## Alles Meshes und Materialien entstehen beim Aufbau oder beim Auftauchen eines Vasallen mit
## immer denselben Eigenschaften (keine neuen Shader-Varianten zur Laufzeit).

const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")
const StateBuffer := preload("res://core/state_buffer.gd")

var team_colors: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
var arena: Node3D

var _body_material: Array[Material] = []
var _dark_material: Material
var _pack_nodes: Array[Node3D] = []
var _time := 0.0


func setup(p_arena: Node3D, colors: Array[Color], pack_points: Array[Vector3]) -> void:
	arena = p_arena
	team_colors = colors
	for team in 2:
		_body_material.append(SurfaceMaterial.make(colors[team], SurfaceMaterial.Kind.PLASTER))
	_dark_material = SurfaceMaterial.make(Color(0.25, 0.22, 0.2), SurfaceMaterial.Kind.WOOD)
	for point in pack_points:
		_pack_nodes.append(_make_pack(point))


## Packs ein- und ausblenden.
func set_pack(index: int, active: bool) -> void:
	if index >= 0 and index < _pack_nodes.size():
		_pack_nodes[index].visible = active


func add_minion(unit: MobaUnit) -> void:
	var node := Node3D.new()
	node.name = "Minion_%d" % -unit.id
	add_child(node)
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.7, 0.8, 0.5)
	body_mesh.material = _body_material[unit.team]
	body.mesh = body_mesh
	body.position = Vector3(0.0, 0.7, 0.0)
	node.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.28
	head_mesh.height = 0.56
	head_mesh.radial_segments = 10
	head_mesh.rings = 5
	head_mesh.material = _body_material[unit.team]
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.35, 0.0)
	node.add_child(head)
	var spear := MeshInstance3D.new()
	var spear_mesh := BoxMesh.new()
	spear_mesh.size = Vector3(0.08, 0.08, 1.1)
	spear_mesh.material = _dark_material
	spear.mesh = spear_mesh
	spear.position = Vector3(0.45, 0.8, 0.5)
	node.add_child(spear)
	node.position = unit.pos
	node.scale = Vector3.ONE * (0.9 + 0.2 * clampf((unit.max_hp - 170.0) / 170.0, 0.0, 1.0))
	unit.node = node
	unit.buffer.push(StateBuffer.clock(), unit.pos, unit.yaw)


func remove_minion(unit: MobaUnit) -> void:
	if unit.node:
		unit.node.queue_free()
		unit.node = null


## Neue Zustände vom Server (Absenderuhr stamp).
func push_states(stamp: float, states: Dictionary) -> void:
	for id: int in states:
		var unit: MobaUnit = arena.units.get(id)
		if unit == null or unit.buffer == null:
			continue
		var s: Array = states[id]
		unit.pos = Vector3(s[0], 0.0, s[1])
		unit.yaw = s[2]
		unit.buffer.push(stamp, unit.pos, unit.yaw)


## Stoß beim Angriff.
func lunge(unit: MobaUnit) -> void:
	unit.hit_flash = 0.18


func _process(delta: float) -> void:
	_time += delta
	for unit: MobaUnit in arena.units.values():
		if unit.kind != MobaUnit.Kind.MINION or unit.node == null:
			continue
		var shown := unit.buffer.sample()
		if shown.is_empty():
			continue
		var node := unit.node
		node.position = shown[0] + Vector3(0.0, absf(sin(_time * 9.0 + unit.id)) * 0.08, 0.0)
		node.rotation.y = shown[1]
		node.rotation.x = -0.35 * clampf(unit.hit_flash / 0.18, 0.0, 1.0)
	for node in _pack_nodes:
		node.rotation.y += delta * 1.5
		node.position.y = 0.8 + sin(_time * 3.0) * 0.12


func _make_pack(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "Heilpaket"
	add_child(node)
	node.position = Vector3(at.x, 0.8, at.z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 1.0, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(0.3, 1.0, 0.45)
	mat.emission_energy_multiplier = 2.0
	for size: Vector3 in [Vector3(0.9, 0.3, 0.3), Vector3(0.3, 0.9, 0.3)]:
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = mat
		bar.mesh = mesh
		node.add_child(bar)
	return node
