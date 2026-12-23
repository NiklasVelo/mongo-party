extends Node3D
## Alles, was in „Leck im U-Boot“ den Druck verrät: Druckmesser, Ventile, Tropfen,
## Rinnsale, Strahl und Knarzen. Nur Optik und Ton; den Druck kennt es nur für den
## einen Raum, den show_reading() nennt (der Raum, in dem man selbst steht). Alle anderen Druckmesser sind
## beschlagen, dort tropft und knarzt nichts.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const GaugeShader := preload("res://minigames/uboot_flut/manometer.gdshader")
const RillShader := preload("res://minigames/uboot_flut/rinnsal.gdshader")
const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const BRASS := Deko.BRASS
const FREE := Color(0.3, 2.2, 0.6)
const LOCKED := Color(1.6, 0.25, 0.1)
const WATER := Color(0.62, 0.88, 1.0)

var _room := -1
var _pressure := 0
var _needle: Array[float] = [] # gezeigter Zeigerstand je Raum, unter 0 = beschlagen
var _gauges: Array[ShaderMaterial] = []
var _rills: Array[ShaderMaterial] = []
var _flow: Array[float] = []
var _drops: Array[CPUParticles3D] = []
var _jets: Array[CPUParticles3D] = []
var _wheels: Dictionary = {} # "raum>nach" -> Node3D
var _lamps: Array[StandardMaterial3D] = [] # je Raum: Ventil frei (grün) oder schon gedreht (rot)
var _hiss: AudioStreamPlayer
var _drip_wait := 0.0
var _creak_wait := 0.0
var _time := 0.0


func build() -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	for i in Rules.ROOMS.size():
		_needle.append(-1.0)
		_flow.append(0.0)
		_build_gauges(i)
		_build_leak(i)
		var lamp := StandardMaterial3D.new()
		lamp.emission_enabled = true
		lamp.albedo_color = Color.BLACK
		lamp.emission = FREE
		_lamps.append(lamp)
		for to in Rules.neighbors(i):
			_build_valve(i, to, lamp)
	_hiss = Sfx.loop("zischen", self)


## Druck in dem Raum, in dem man steht. room = -1: in keinem (nichts zu sehen, nichts zu hören).
func show_reading(room: int, pressure := 0, valve_used := false) -> void:
	if _lamps.is_empty():
		return
	if room != _room:
		_drip_wait = 0.3
		_creak_wait = 0.8
	_room = room
	_pressure = pressure if room >= 0 else 0
	for i in _lamps.size():
		_lamps[i].emission = LOCKED if i == room and valve_used else FREE
		_drops[i].emitting = i == room and _pressure >= 1
		_drops[i].speed_scale = 1.0 if _pressure == 1 else 1.7
		_jets[i].emitting = i == room and _pressure >= 3


## Handrad drehen, solange jemand daran steht (jedes Bild aufrufen).
func turn_wheel(room: int, to: int, delta: float) -> void:
	var wheel: Node3D = _wheels.get("%d>%d" % [room, to])
	if wheel:
		wheel.rotate_object_local(Vector3.UP, delta * 5.0)


## Wie stark zittert das weiße Licht in diesem Raum? 1 = ruhig.
func light_factor(room: int) -> float:
	if room != _room or _pressure < 3:
		return 1.0
	return 0.55 + 0.45 * absf(sin(_time * 23.0) * sin(_time * 7.3))


func _process(delta: float) -> void:
	_time += delta
	for i in _gauges.size():
		var goal := float(_pressure) if i == _room else -1.0
		if goal < 0.0:
			_needle[i] = -1.0
		elif _needle[i] < 0.0:
			_needle[i] = 0.0
		_needle[i] = lerpf(_needle[i], goal, 1.0 - exp(-7.0 * delta))
		var shiver := sin(_time * 31.0) * 0.07 * _pressure if goal >= 2.0 else 0.0
		_gauges[i].set_shader_parameter(&"value", _needle[i] + shiver if goal >= 0.0 else -1.0)
		var flow := [0.0, 0.0, 0.55, 1.0][_pressure] as float if i == _room else 0.0
		_flow[i] = move_toward(_flow[i], flow, delta * 1.5)
		_rills[i].set_shader_parameter(&"flow", _flow[i])
	if _hiss:
		var loud := [-80.0, -80.0, -30.0, -15.0][_pressure] as float
		_hiss.volume_db = move_toward(_hiss.volume_db, loud, delta * 90.0)
		_hiss.pitch_scale = 0.8 if _pressure < 3 else 1.1
	if _room < 0:
		return
	if _pressure >= 1:
		_drip_wait -= delta
		if _drip_wait <= 0.0:
			_drip_wait = randf_range(0.7, 1.2) / _pressure
			Sfx.play("platsch", -23.0, 0.25, self, 2.8)
	if _pressure >= 2:
		_creak_wait -= delta
		if _creak_wait <= 0.0:
			_creak_wait = randf_range(1.6, 2.8) / (_pressure - 1.0)
			Sfx.play("eis_knackt", -13.0 if _pressure == 2 else -9.0, 0.2, self, 0.45)


# --- Aufbau ---------------------------------------------------------------------------------------

## An beiden Stirnwänden einer, damit man ihn in jeder Blickrichtung sieht.
func _build_gauges(room: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = GaugeShader
	_gauges.append(material)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	for end: float in [-1.0, 1.0]:
		var at := Rules.room_center(room) + Vector3(end * (Rules.ROOM_LENGTH / 2.0 - 0.13), 2.7, -end * 2.25)
		var dial := _mesh(self, quad, at, material)
		dial.rotation.y = -end * PI / 2.0
		var pipe := CylinderMesh.new()
		pipe.top_radius = 0.07
		pipe.bottom_radius = 0.07
		pipe.height = 1.3
		_mesh(self, pipe, at + Vector3(end * 0.06, 1.15, 0), _paint(BRASS))


## Handrad neben der Luke, darunter das Schild, wohin es drückt, daneben die Lampe (grün = noch zu drehen).
func _build_valve(room: int, to: int, lamp: Material) -> void:
	var side := signf(to - room)
	var root := Node3D.new()
	root.position = Rules.valve_position(room, to)
	add_child(root)
	var stand := CylinderMesh.new()
	stand.top_radius = 0.1
	stand.bottom_radius = 0.1
	stand.height = 2.3
	_mesh(root, stand, Vector3(side * 0.18, 0.05, 0), _paint(BRASS.darkened(0.25)))
	var hub := CylinderMesh.new()
	hub.top_radius = 0.17
	hub.bottom_radius = 0.17
	hub.height = 0.3
	_mesh(root, hub, Vector3(side * 0.12, 0, 0), _paint(BRASS)).rotation.z = PI / 2.0
	var wheel := Node3D.new()
	wheel.rotation.z = PI / 2.0
	root.add_child(wheel)
	var red := _paint(Color(0.86, 0.2, 0.16))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.43
	ring.rings = 24
	ring.ring_segments = 8
	_mesh(wheel, ring, Vector3.ZERO, red)
	var spoke := BoxMesh.new()
	spoke.size = Vector3(0.74, 0.06, 0.07)
	for k in 3:
		_mesh(wheel, spoke, Vector3.ZERO, red).rotation.y = PI * k / 3.0
	_wheels["%d>%d" % [room, to]] = wheel
	var bulb := SphereMesh.new()
	bulb.radius = 0.08
	bulb.height = 0.16
	_mesh(root, bulb, Vector3(side * 0.05, 0.62, 0), lamp)
	var sign_text := Label3D.new()
	sign_text.text = "DRUCK NACH NEBENAN\n%s" % Rules.ROOMS[to].to_upper()
	sign_text.font_size = 40
	sign_text.pixel_size = 0.0032
	sign_text.outline_size = 10
	sign_text.double_sided = false # die Kamera steckt manchmal kurz in der Wand
	sign_text.font = PartyTheme.TitleFont
	sign_text.modulate = Deko.COLORS[to].lightened(0.35) # Farbe des Raums, in den es drückt
	sign_text.outline_modulate = PartyTheme.INK
	sign_text.position = Vector3(side * 0.02, 0.92, 0)
	sign_text.rotation.y = -side * PI / 2.0
	root.add_child(sign_text)


func _build_leak(room: int) -> void:
	var c := Rules.room_center(room)
	var half_w := Rules.ROOM_WIDTH / 2.0
	# Tropfen von den Rohren unter der Decke
	var drops := _water_particles(26, 0.95, Vector3(0.018, 0.13, 0.018))
	drops.position = c + Vector3(0, Rules.ROOM_HEIGHT - 0.45, 0)
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(3.6, 0.02, 2.4)
	drops.gravity = Vector3(0, -9.5, 0)
	drops.initial_velocity_max = 0.0
	drops.initial_velocity_min = 0.0
	_drops.append(drops)
	# Rinnsale an beiden Seitenwänden
	var rill := ShaderMaterial.new()
	rill.shader = RillShader
	_rills.append(rill)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(Rules.ROOM_LENGTH - 1.0, Rules.ROOM_HEIGHT - 0.5)
	for side: float in [-1.0, 1.0]:
		var wall := _mesh(self, sheet, c + Vector3(0, Rules.ROOM_HEIGHT / 2.0 - 0.2, side * (half_w - 0.16)), rill)
		wall.rotation.y = 0.0 if side < 0.0 else PI
	# Strahl aus der Wand quer durch den Raum
	var jet := _water_particles(150, 0.85, Vector3(0.03, 0.3, 0.03))
	jet.position = c + Vector3(-1.2, 3.1, -half_w + 0.2)
	jet.direction = Vector3(0.25, 0.1, 1.0)
	jet.spread = 5.0
	jet.initial_velocity_min = 7.0
	jet.initial_velocity_max = 8.5
	jet.gravity = Vector3(0, -9.8, 0)
	_jets.append(jet)


## Wasserteilchen: längliche Tropfen in Flugrichtung.
func _water_particles(amount: int, lifetime: float, size: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount if Settings.quality > 0 else amount / 2
	p.lifetime = lifetime
	p.local_coords = false
	p.color = WATER
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	# Unbeleuchtet mit Farbe je Teilchen: diese Variante kennt core/shader_warmup.gd
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	p.particle_flag_align_y = true
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	p.mesh = box
	add_child(p)
	return p


func _paint(color: Color) -> Material:
	return SurfaceMaterial.make(color, SurfaceMaterial.Kind.PLASTER)


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
