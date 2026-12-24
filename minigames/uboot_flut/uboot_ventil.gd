extends Node3D
## Ein Ventil in „Leck im U-Boot“: Handrad neben der Luke und eine Leitung mit Pfeilen, die über die Luke durch den
## Gang bis in den Nachbarraum führt. Beim Drehen läuft das Wasser sichtbar hindurch und spritzt drüben heraus. Nur Optik.
## Schild und Pfeile zeigen, ob es geht: benutzbar, nichts zu schieben (nur zu sehen, wenn man davorsteht) oder schon
## benutzt (Sperrbalken).

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const PipeShader := preload("res://minigames/uboot_flut/rohr.gdshader")

## AWAY: man steht nicht im Raum und weiß nichts über das Ventil.
enum State { AWAY, READY, EMPTY, USED }

const RADIUS := 0.12
const LAMP := { State.AWAY: Color(0.12, 0.12, 0.14), State.READY: Color(0.3, 2.2, 0.6), State.EMPTY: Color(0.12, 0.12, 0.14), State.USED: Color(1.9, 0.25, 0.1) }
const LIT := { State.AWAY: 0.25, State.READY: 1.0, State.EMPTY: 0.0, State.USED: 0.0 }
const WARN := Color(1.0, 0.5, 0.42)
## So schnell läuft das Wasser nach dem Drehen hinten aus der Leitung (Anteil je Sekunde).
const RUN_OUT := 1.4

var state := State.AWAY
## Wie weit das Wasser in der Leitung ist (0..1), und wie weit ihr Anfang schon wieder leer ist.
var share := 0.0
var emptied := 0.0
var _finished := false
var _turning := false
var _phase := 0.0
var _length := 0.0
var _to := 0
var _pipe: ShaderMaterial
var _lamp: StandardMaterial3D
var _wheel: Node3D
var _lock: Node3D
var _sign: Label3D
var _spout: CPUParticles3D


## spout: Wasserteilchen für das Ende der Leitung (uboot_druck.gd baut sie).
func build(room: int, to: int, spout: CPUParticles3D) -> void:
	_to = to
	var side := signf(to - room)
	var wall := Rules.room_center(room).x + side * Rules.ROOM_LENGTH / 2.0
	var hub := Rules.valve_position(room, to)
	var x := wall - side * 0.15
	var end := Vector3(wall + side * (Rules.CORRIDOR_LENGTH + 0.45), 2.18, side * 0.84)
	var path: Array[Vector3] = [Vector3(x, 0.0, hub.z), Vector3(x, 2.18, hub.z), Vector3(x, 2.18, end.z), end]
	_pipe = ShaderMaterial.new()
	_pipe.shader = PipeShader
	_pipe.set_shader_parameter(&"tint", Deko.COLORS[to])
	var pipe := MeshInstance3D.new()
	pipe.mesh = _tube(_rounded(path, 0.26))
	pipe.material_override = _pipe
	add_child(pipe)
	# Schellen, Nabe, Fuß und Mündung
	var poly := LowPoly.new(90 + room * 4 + to)
	var across := Vector3(0, 0, PI / 2.0)
	poly.cone(0.2, 0.2, 0.1, Vector3(x, 0.0, hub.z), Deko.BRASS, 12)
	poly.cone(0.16, 0.16, 0.08, Vector3(x, 1.75, hub.z), Deko.BRASS, 12)
	poly.block(Vector3(0.22, 0.2, 0.2), hub + Vector3(side * 0.1, 0, 0), Deko.BRASS)
	for along: float in [0.2, 1.2, 2.2]:
		poly.block(Vector3(0.08, 0.3, 0.3), Vector3(wall + side * along, 2.18, end.z), Deko.BRASS)
	for k in 8: # Kragen, damit man in die Mündung sieht
		var a := TAU * k / 8.0
		poly.block(Vector3(0.22, 0.08, 0.13), end + Vector3(0, cos(a), sin(a)) * 0.15, Deko.BRASS, Vector3(a, 0, 0))
	poly.commit(self)
	# Handrad
	_wheel = Node3D.new()
	_wheel.position = hub
	_wheel.rotation.z = PI / 2.0
	add_child(_wheel)
	var red := SurfaceMaterial.make(Color(0.86, 0.2, 0.16), SurfaceMaterial.Kind.PLASTER)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.43
	ring.rings = 24
	ring.ring_segments = 8
	_mesh(_wheel, ring, Vector3.ZERO, red)
	var spoke := BoxMesh.new()
	spoke.size = Vector3(0.74, 0.06, 0.07)
	for k in 3:
		_mesh(_wheel, spoke, Vector3.ZERO, red).rotation.y = PI * k / 3.0
	# Sperrbalken quer über dem Rad, sobald es benutzt ist
	_lock = Node3D.new()
	_lock.position = hub - Vector3(side * 0.12, 0, 0)
	add_child(_lock)
	var bar := LowPoly.new(1)
	for k in 6:
		bar.block(Vector3(0.05, 0.2, 0.2), Vector3(0, (k - 2.5) * 0.14, (k - 2.5) * 0.14), Color(0.95, 0.75, 0.1) if k % 2 else Deko.DARK, Vector3(PI / 4.0, 0, 0))
	bar.commit(_lock)
	_lock.scale = Vector3.ONE * 0.001 # immer sichtbar, damit nichts erst im Spiel kompiliert
	_lamp = StandardMaterial3D.new()
	_lamp.emission_enabled = true
	_lamp.albedo_color = Color.BLACK
	var bulb := SphereMesh.new()
	bulb.radius = 0.09
	bulb.height = 0.18
	_mesh(self, bulb, Vector3(x - side * 0.14, 1.75, hub.z), _lamp)
	_sign = Label3D.new()
	_sign.font_size = 56
	_sign.pixel_size = 0.0036
	_sign.outline_size = 14
	_sign.double_sided = false # die Kamera steckt manchmal kurz in der Wand
	_sign.font = PartyTheme.TitleFont
	_sign.outline_modulate = PartyTheme.INK
	_sign.position = Vector3(x, 2.78, side * 2.15)
	_sign.rotation.y = -side * PI / 2.0
	add_child(_sign)
	_spout = spout
	_spout.position = end
	_spout.direction = Vector3(side, 0.1, 0)
	set_state(State.AWAY, true)


func set_state(p_state: State, force := false) -> void:
	if state == p_state and not force:
		return
	state = p_state
	_lamp.emission = LAMP[state]
	_lock.scale = Vector3.ONE * (1.0 if state == State.USED else 0.001)
	match state:
		State.USED:
			_sign.text = "SCHON BENUTZT"
		State.EMPTY:
			_sign.text = "NICHTS ZU SCHIEBEN"
		_:
			_sign.text = tr("DRUCK GEHT\n%s") % tr(Rules.ROOMS_TO[_to]).to_upper()
	_sign.modulate = WARN if state in [State.USED, State.EMPTY] else Deko.COLORS[_to].lightened(0.35)


## Jemand dreht gerade (jedes Bild aufrufen, solange es so ist).
func turn() -> void:
	_turning = true


## Fertig gedreht: Der Rest läuft durch und spritzt im Nachbarraum heraus.
func finish() -> void:
	share = 1.0
	emptied = 0.0
	_finished = true
	_spout.restart()
	_spout.emitting = true


func reset() -> void:
	share = 0.0
	emptied = 0.0
	_finished = false
	set_state(State.AWAY)


func _process(delta: float) -> void:
	if _finished:
		emptied += delta * RUN_OUT
		if emptied >= 1.0:
			share = 0.0
			emptied = 0.0
			_finished = false
	elif _turning:
		share = minf(1.0, share + delta / Rules.VALVE_TIME)
	else:
		share = maxf(0.0, share - delta * 2.0)
	if _turning:
		_wheel.rotate_object_local(Vector3.UP, delta * 5.0)
	_turning = false
	if state == State.READY:
		_phase = fmod(_phase + delta * 0.45, 0.5)
	_pipe.set_shader_parameter(&"phase", _phase)
	_pipe.set_shader_parameter(&"lit", LIT[state])
	_pipe.set_shader_parameter(&"front", share * (_length + 0.1))
	_pipe.set_shader_parameter(&"back", emptied * _length)


# --- Aufbau ---------------------------------------------------------------------------------------

## Ecken eines Wegs abrunden.
func _rounded(path: Array[Vector3], radius: float) -> Array[Vector3]:
	var result: Array[Vector3] = [path[0]]
	for i in range(1, path.size() - 1):
		var from := path[i] + (path[i - 1] - path[i]).normalized() * radius
		var to := path[i] + (path[i + 1] - path[i]).normalized() * radius
		for k in 6:
			var t := k / 5.0
			result.append(from.lerp(path[i], t).lerp(path[i].lerp(to, t), t))
	result.append(path[-1])
	return result


## Rohr entlang eines Wegs; UV.x = Meter ab dem Anfang, UV.y = einmal rundherum.
func _tube(path: Array[Vector3]) -> ArrayMesh:
	const SIDES := 12
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.RIGHT
	_length = 0.0
	for i in path.size():
		var ahead := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		up = (up - ahead * up.dot(ahead)).normalized() if absf(up.dot(ahead)) < 0.99 else ahead.cross(Vector3.UP).normalized()
		var right := ahead.cross(up)
		if i > 0:
			_length += path[i].distance_to(path[i - 1])
		for k in SIDES + 1:
			var a := TAU * k / SIDES
			var out := up * cos(a) + right * sin(a)
			tool.set_normal(out)
			tool.set_uv(Vector2(_length, float(k) / SIDES))
			tool.add_vertex(path[i] + out * RADIUS)
	for i in path.size() - 1:
		for k in SIDES:
			var a := i * (SIDES + 1) + k
			var b := a + SIDES + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				tool.add_index(index)
	return tool.commit()


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
