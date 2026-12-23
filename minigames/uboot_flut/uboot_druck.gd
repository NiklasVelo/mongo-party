extends Node3D
## Woran man in „Leck im U-Boot“ den Druck erkennt, ohne Zahl und ohne Messgerät:
##   0  trocken und still
##   1  Tropfen von den Rohren, einzelne Pfützen mit Ringen
##   2  dazu Rinnsale an den Seitenwänden, große Pfützen, leicht gewölbte Platten an den Stirnwänden, Knarzen
##   3  dazu Wasserstrahlen aus aufgerissenen Platten, zitternde Rohre, der Boden steht unter Wasser, das Licht zuckt
## Jede Stufe ist auch ohne Ton zu erkennen. Den Druck kennt es nur für den einen Raum, den show_reading() nennt (dort
## steht man selbst). In den Luken aller anderen Räume steht Dunst: Von außen sieht man nichts. Erst wenn die Luken zu
## sind, zeigt reveal() alle Räume. Dazu gehören die Ventile (uboot_ventil.gd). Nur Optik und Ton.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Valve := preload("res://minigames/uboot_flut/uboot_ventil.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const RillShader := preload("res://minigames/uboot_flut/rinnsal.gdshader")
const PuddleShader := preload("res://minigames/uboot_flut/pfuetzen.gdshader")
const BulgeShader := preload("res://minigames/uboot_flut/beule.gdshader")
const HazeShader := preload("res://minigames/uboot_flut/dunst.gdshader")
const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const WATER := Color(0.62, 0.88, 1.0)

## Wie stark ein Anzeichen bei Druck 0, 1, 2, 3 ist.
const WET: Array[float] = [0.0, 0.31, 0.56, 0.95]
const RILLS: Array[float] = [0.0, 0.0, 0.5, 1.0]
const BULGE: Array[float] = [0.0, 0.0, 0.42, 1.0]
const SHAKE: Array[float] = [0.0, 0.0, 0.006, 0.035]
## So schnell (Stufen je Sekunde) zeigt sich ein Raum beim Betreten, und so langsam ändert er sich danach.
const ENTER_SPEED := 9.0
const CHANGE_SPEED := 0.8

var _room := -1
var _goal: Array[int] = [0, 0, 0, 0]
## Gezeigte Stufe je Raum, läuft der echten nach.
var _shown: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _entering := false
var _fog_on := false
var _puddles: Array[ShaderMaterial] = []
var _rills: Array[ShaderMaterial] = []
var _plates: Array[ShaderMaterial] = []
var _hazes: Array[ShaderMaterial] = []
var _haze: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _pipes: Array = [] # je Raum die zitternden Rohre
var _drops: Array[CPUParticles3D] = []
var _jets: Array = [] # je Raum zwei Strahlen
var _valves: Dictionary = {} # "raum>nach" -> Valve
var _hiss: AudioStreamPlayer
var _drip_wait := 0.0
var _creak_wait := 0.0
var _time := 0.0


func build() -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	for i in Rules.ROOMS.size():
		_build_walls(i)
		_build_leak(i)
		_build_haze(i)
		for to in Rules.neighbors(i):
			var spout := _water_particles(70, 0.7, Vector3(0.03, 0.2, 0.03))
			spout.one_shot = true
			spout.explosiveness = 0.35
			spout.spread = 14.0
			spout.initial_velocity_min = 3.0
			spout.initial_velocity_max = 5.0
			spout.gravity = Vector3(0, -9.8, 0)
			var valve := Valve.new()
			add_child(valve)
			valve.build(i, to, spout)
			_valves["%d>%d" % [i, to]] = valve
	_hiss = Sfx.loop("zischen", self)


## Neue Runde: Dunst in den Luken, Ventile frei, alles trocken.
func begin_round() -> void:
	_fog_on = true
	_goal.fill(0)
	_room = -1
	for valve: Valve in _valves.values():
		valve.reset()
	_update_emitters()


## Druck in dem Raum, in dem man steht. room = -1: in keinem (nichts zu sehen, nichts zu hören).
func show_reading(room: int, pressure := 0, valve_used := false) -> void:
	if room != _room:
		_drip_wait = 0.3
		_creak_wait = 0.8
		_entering = room >= 0
	_room = room
	_goal.fill(0)
	if room >= 0:
		_goal[room] = pressure
	for key: String in _valves:
		if not key.begins_with("%d>" % room):
			_valves[key].set_state(Valve.State.AWAY)
		elif valve_used:
			_valves[key].set_state(Valve.State.USED)
		elif _valves[key].state != Valve.State.EMPTY or pressure > 0:
			_valves[key].set_state(Valve.State.READY)
	_update_emitters()


## Luken zu: In jedem Raum zeigt sich sein Druck, der Dunst ist weg.
func reveal(pressure: Array) -> void:
	_room = -1
	_fog_on = false
	_goal.assign(pressure)
	_entering = true
	_update_emitters()


func dry() -> void:
	reveal([0, 0, 0, 0])


## Am Handrad (nach to) oder an keinem (-1): Erst davor zeigt das Schild, dass nichts zu schieben ist.
func stand_at(to: int) -> void:
	for key: String in _valves:
		var valve: Valve = _valves[key]
		if _room < 0 or not key.begins_with("%d>" % _room) or valve.state == Valve.State.USED:
			continue
		valve.set_state(Valve.State.EMPTY if key.ends_with(">%d" % to) and _goal[_room] == 0 else Valve.State.READY)


func valve(room: int, to: int) -> Valve:
	return _valves.get("%d>%d" % [room, to])


## Wie hell ist das weiße Licht in diesem Raum? 1 = ruhig.
func light_factor(room: int) -> float:
	if _shown[room] < 2.5:
		return 1.0
	return 0.45 + 0.55 * absf(sin(_time * 23.0) * sin(_time * 7.3))


func _update_emitters() -> void:
	for i in _drops.size():
		_drops[i].emitting = _goal[i] >= 1
		_drops[i].speed_scale = 1.0 if _goal[i] == 1 else 1.6
		for jet: CPUParticles3D in _jets[i]:
			jet.emitting = _goal[i] >= 3


func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	var watched := Rules.room_at(camera.global_position) if camera else -1
	var settled := true
	for i in _puddles.size():
		var quick := _entering or i != _room
		_shown[i] = move_toward(_shown[i], float(_goal[i]), delta * (ENTER_SPEED if quick else CHANGE_SPEED))
		settled = settled and _shown[i] == float(_goal[i])
		var level := _shown[i]
		_puddles[i].set_shader_parameter(&"wet", _between(WET, level))
		_rills[i].set_shader_parameter(&"flow", _between(RILLS, level))
		var shake := _between(SHAKE, level)
		_plates[i].set_shader_parameter(&"bulge", _between(BULGE, level) + shake * 1.5 * sin(_time * 37.0))
		for pipe: Node3D in _pipes[i]:
			pipe.position = Vector3(0, sin(_time * 53.0), sin(_time * 41.0 + 1.0)) * shake
		_haze[i] = move_toward(_haze[i], 1.0 if _fog_on and i != _room and i != watched else 0.0, delta * 4.0)
		_hazes[i].set_shader_parameter(&"amount", _haze[i])
	if settled:
		_entering = false
	var pressure := _goal[_room] if _room >= 0 else 0
	if _hiss:
		var loud := [-80.0, -80.0, -30.0, -15.0][pressure] as float
		_hiss.volume_db = move_toward(_hiss.volume_db, loud, delta * 90.0)
		_hiss.pitch_scale = 0.8 if pressure < 3 else 1.1
	if pressure >= 1:
		_drip_wait -= delta
		if _drip_wait <= 0.0:
			_drip_wait = randf_range(0.7, 1.2) / pressure
			Sfx.play("platsch", -23.0, 0.25, self, 2.8)
	if pressure >= 2:
		_creak_wait -= delta
		if _creak_wait <= 0.0:
			_creak_wait = randf_range(1.6, 2.8) / (pressure - 1.0)
			Sfx.play("eis_knackt", -13.0 if pressure == 2 else -9.0, 0.2, self, 0.45)


## Wert zwischen zwei Stufen.
static func _between(values: Array[float], level: float) -> float:
	var low := clampi(floori(level), 0, Rules.MAX_PRESSURE - 1)
	return lerpf(values[low], values[low + 1], level - low)


# --- Aufbau ---------------------------------------------------------------------------------------

## An beiden Stirnwänden eine Platte, die sich wölbt, daneben Rohre: So sieht man es in jeder Blickrichtung.
func _build_walls(room: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = BulgeShader
	_plates.append(material)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
	quad.subdivide_width = 14
	quad.subdivide_depth = 14
	var pipes: Array[Node3D] = []
	var frame := LowPoly.new(120 + room)
	for end: float in [-1.0, 1.0]:
		var at := Rules.room_center(room) + Vector3(end * (Rules.ROOM_LENGTH / 2.0 - 0.07), 2.45, -end * 2.65)
		var plate := MeshInstance3D.new()
		plate.mesh = quad
		plate.material_override = material
		plate.position = at
		plate.rotation.y = -end * PI / 2.0
		add_child(plate)
		for k: float in [-1.0, 1.0]:
			frame.block(Vector3(0.1, 0.1, 1.7), at + Vector3(0, k * 0.8, 0), Deko.BRASS.darkened(0.2))
			frame.block(Vector3(0.1, 1.7, 0.1), at + Vector3(0, 0, k * 0.8), Deko.BRASS.darkened(0.2))
		var pipe := Node3D.new()
		add_child(pipe)
		var poly := LowPoly.new(130 + room)
		for k in 2:
			var foot := at + Vector3(-end * 0.05, 0.85, (k - 0.5) * 0.7)
			poly.cone(0.075, 0.075, 1.2, foot, Deko.BRASS if k else Deko.STEEL, 10)
			poly.cone(0.12, 0.12, 0.1, foot + Vector3(0, 0.25, 0), Deko.DARK, 10)
		poly.commit(pipe)
		pipes.append(pipe)
	frame.commit(self)
	_pipes.append(pipes)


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
	# Pfützen auf dem Boden
	var puddle := ShaderMaterial.new()
	puddle.shader = PuddleShader
	_puddles.append(puddle)
	var floor_quad := PlaneMesh.new()
	floor_quad.size = Vector2(Rules.ROOM_LENGTH, Rules.ROOM_WIDTH)
	_sheet(floor_quad, c + Vector3(0, 0.045, 0), puddle)
	# Rinnsale an beiden Seitenwänden
	var rill := ShaderMaterial.new()
	rill.shader = RillShader
	_rills.append(rill)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(Rules.ROOM_LENGTH - 1.0, Rules.ROOM_HEIGHT - 0.5)
	for side: float in [-1.0, 1.0]:
		var wall := _sheet(sheet, c + Vector3(0, Rules.ROOM_HEIGHT / 2.0 - 0.2, side * (half_w - 0.16)), rill)
		wall.rotation.y = 0.0 if side < 0.0 else PI
	# Strahlen aus den Rissen der beiden Platten
	var jets: Array[CPUParticles3D] = []
	for end: float in [-1.0, 1.0]:
		var jet := _water_particles(110, 0.8, Vector3(0.03, 0.26, 0.03))
		jet.position = c + Vector3(end * (Rules.ROOM_LENGTH / 2.0 - 0.45), 2.45, -end * 2.65)
		jet.direction = Vector3(-end, 0.18, end * 0.22)
		jet.spread = 8.0
		jet.initial_velocity_min = 3.6
		jet.initial_velocity_max = 5.2
		jet.gravity = Vector3(0, -9.8, 0)
		jets.append(jet)
	_jets.append(jets)


## Dunst in den Luken dieses Raums.
func _build_haze(room: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = HazeShader
	_hazes.append(material)
	var quad := QuadMesh.new()
	quad.size = Vector2(Rules.CORRIDOR_WIDTH, 2.4)
	for to in Rules.neighbors(room):
		var side := signf(to - room)
		var sheet := _sheet(quad, Rules.room_center(room) + Vector3(side * (Rules.ROOM_LENGTH / 2.0 + 0.03), 1.2, 0), material)
		sheet.rotation.y = PI / 2.0


func _sheet(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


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
