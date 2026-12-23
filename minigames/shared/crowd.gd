extends Node3D
## Publikum aus vielen kleinen Leuten: ein MultiMesh, also ein einziger Zeichenaufruf; Hüpfen und Armeheben
## rechnet der Shader, die CPU setzt je Bild nur drei Werte. Nur Optik.
##
##   const Crowd := preload("res://minigames/shared/crowd.gd")
##   _crowd = Crowd.new(); add_child(_crowd)
##   _crowd.add_rows(Vector3(-8, 0, -10), Vector3(8, 0, -10), 4, Vector3(0, 0.5, -1), Color.INDIAN_RED)
##   _crowd.set_mood(0.4)      # 0 = still, 1 = tobt; z. B. aus dem Spielstand
##   _crowd.cheer()            # kurzer Jubel, cheer(2.0, 1) nur Block 1
##
## Jeder Aufruf von add_rows bildet einen eigenen Block (höchstens acht) mit eigener Farbe, z. B. je Team eine
## Kurve. Auf dem dedizierten Server ist alles folgenlos.

const CrowdShader := preload("res://minigames/shared/crowd.gdshader")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const MAX_BLOCKS := 8
const COLORS: Array[Color] = [Color(0.9, 0.3, 0.3), Color(0.25, 0.6, 0.9), Color(0.95, 0.8, 0.25), Color(0.65, 0.4, 0.85),
	Color(0.35, 0.75, 0.45), Color(0.93, 0.93, 0.9), Color(0.95, 0.55, 0.2)]

## Steuert Plätze, Farben und Hauttöne; vor add_rows ändern für ein anderes Publikum.
var rng := RandomNumberGenerator.new()

var _people: Array = [] # [Transform3D, Farbe, Block]
var _blocks := 0
var _node: MultiMeshInstance3D
var _material := ShaderMaterial.new()
var _mood := 0.15
var _mood_goal := 0.15
var _cheer := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _power := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0]) # Jubel je Block, weich ein- und ausgeblendet
var _beat := 0.0
var _waiting := false # _rebuild ist schon bestellt
var _quiet := false

static var _mesh: ArrayMesh


func _init() -> void:
	rng.seed = 77
	_quiet = NetworkManager.is_dedicated_server()
	_material.shader = CrowdShader


func _ready() -> void:
	set_process(not _quiet)


## Reihen von from nach to (vorderste Reihe, Füße), step = Versatz je Reihe nach hinten und oben. Alle schauen
## entgegen step, also nach vorn. color durchsichtig = bunt gemischt, sonst Töne dieser Farbe. filled = Anteil
## besetzter Plätze. stand deckend = Stufen in dieser Farbe darunter. Gibt die Nummer des Blocks zurück.
func add_rows(from: Vector3, to: Vector3, rows := 3, step := Vector3(0, 0.45, -1.0), color := Color.TRANSPARENT,
		filled := 0.88, stand := Color.TRANSPARENT) -> int:
	var block := mini(_blocks, MAX_BLOCKS - 1)
	_blocks += 1
	var along := to - from
	var seats := maxi(1, int(along.length() / 0.78) + 1)
	var facing := Basis.looking_at(Vector3(-step.x, 0, -step.z)) if Vector2(step.x, step.z).length() > 0.01 else Basis.IDENTITY
	for row in rows:
		for seat in seats:
			var there := rng.randf() < filled
			var shift := Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.12, 0.12))
			var turn := rng.randf_range(-0.25, 0.25)
			var size := rng.randf_range(0.9, 1.08)
			var tone := color if color.a > 0.5 else COLORS[rng.randi() % COLORS.size()]
			var shade := rng.randf_range(-0.22, 0.18)
			if there:
				var t := (seat + (0.5 if row % 2 == 1 else 0.0)) / maxf(1.0, seats - 0.5)
				var at := from + along * t + step * row + facing * shift
				_put(Transform3D(facing * Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * size), at),
						tone.lightened(shade) if shade > 0.0 else tone.darkened(-shade), block)
	if stand.a > 0.5 and not _quiet:
		var poly := LowPoly.new()
		var depth := Vector2(step.x, step.z).length()
		for row in rows:
			var height := maxf(0.12, step.y * row + 0.12)
			var middle := from + along / 2.0 + Vector3(step.x, 0, step.z) * row
			poly.box(Vector3(along.length() + 1.0, height, depth),
					Transform3D(facing, middle + Vector3(0, step.y * row - height / 2.0, 0)), stand.darkened(0.07 * (row % 2)))
		poly.commit(self)
	return block


## Eine einzelne Person; at.basis bestimmt die Blickrichtung (-z), wie bei den Spielfiguren.
func add_person(at: Transform3D, color: Color, block := 0) -> void:
	_blocks = maxi(_blocks, block + 1)
	_put(at, color, block)


func count() -> int:
	return _people.size()


## Grundstimmung 0 (still) bis 1 (tobt), wechselt weich.
func set_mood(value: float) -> void:
	_mood_goal = clampf(value, 0.0, 1.0)


## Jubel für so viele Sekunden, danach wieder die Grundstimmung. block -1 = alle.
func cheer(seconds := 1.8, block := -1) -> void:
	for i in MAX_BLOCKS:
		if block == -1 or i == block:
			_cheer[i] = maxf(_cheer[i], seconds)


func _put(at: Transform3D, color: Color, block: int) -> void:
	if _quiet:
		return
	_people.append([at, color, clampi(block, 0, MAX_BLOCKS - 1)])
	if not _waiting:
		_waiting = true
		_rebuild.call_deferred() # einmal für alle Aufrufe dieses Bildes


func _process(delta: float) -> void:
	_mood = lerpf(_mood, _mood_goal, 1.0 - exp(-3.0 * delta))
	var loudest := _mood
	for i in MAX_BLOCKS:
		_cheer[i] = maxf(0.0, _cheer[i] - delta)
		_power[i] = move_toward(_power[i], 1.0 if _cheer[i] > 0.0 else 0.0, delta * 4.0)
		loudest = maxf(loudest, _power[i])
	_beat = fposmod(_beat + delta * lerpf(2.2, 9.0, loudest), TAU * 20.0)
	_material.set_shader_parameter(&"beat", _beat)
	_material.set_shader_parameter(&"mood", _mood)
	_material.set_shader_parameter(&"cheer", _power)


func _rebuild() -> void:
	_waiting = false
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = person_mesh()
	multi.instance_count = _people.size()
	var look := RandomNumberGenerator.new()
	look.seed = 5
	for i in _people.size():
		multi.set_instance_transform(i, _people[i][0])
		multi.set_instance_color(i, _people[i][1])
		multi.set_instance_custom_data(i, Color(look.randf(), look.randf(), _people[i][2], look.randf()))
	if _node == null:
		_node = MultiMeshInstance3D.new()
		_node.material_override = _material
		_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_node.extra_cull_margin = 1.0 # der Shader hebt die Leute an
		add_child(_node)
	_node.multimesh = multi


## Eine Person aus vier Quadern, 1,5 m hoch, Füße im Ursprung, Blick nach -z.
static func person_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3(0.46, 1.05, 0.3), Vector3(0, 0.525, 0), 0.0], [Vector3(0.36, 0.36, 0.34), Vector3(0, 1.26, 0), 1.0],
			[Vector3(0.12, 0.52, 0.13), Vector3(-0.3, 0.74, 0), 2.0], [Vector3(0.12, 0.52, 0.13), Vector3(0.3, 0.74, 0), 2.0]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var arrays := box.get_mesh_arrays()
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			tool.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
			tool.set_uv(Vector2(part[2], 0))
			tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] + part[1])
	tool.index()
	_mesh = tool.commit()
	return _mesh
