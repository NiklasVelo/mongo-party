extends Node3D
## Go-Kart mit sitzender Spielfigur. Vorne ist -Z. Nur Optik (die Fahrphysik steckt in
## kartrennen.gd): Räder drehen und lenken, Driftfunken, Boost-Flamme.

const CharacterScene := preload("res://core/character/character.tscn")

var character: Character
var _wheels: Array[Node3D] = []
var _front: Array[Node3D] = []
var _sparks: Array[CPUParticles3D] = []
var _spark_mat: StandardMaterial3D
var _flame: MeshInstance3D
var _body: Node3D
# Motor aus zwei Schichten: knatternder Leerlauf und Gas (siehe _update_engine)
var _idle_sound: AudioStreamPlayer3D
var _run_sound: AudioStreamPlayer3D
var _tire_sound: AudioStreamPlayer3D # Reifenquietschen beim Driften
var _squeal := 0.0 # 0 = still, 1 = voll
var _firing := IDLE_RATE # Zündungen pro Sekunde

## So viele Zündungen pro Sekunde sind in den beiden Aufnahmen zu hören.
const IDLE_RATE := 32.0
const RUN_RATE := 43.0
## Zündungen pro Sekunde bei Höchsttempo
const TOP_RATE := 95.0
const ENGINE_VOLUME := -12.0
## Leerlauf leiser als Gas: Am Start stehen alle Karts beisammen und knattern gleichzeitig.
const IDLE_VOLUME := -18.0
const SQUEAL_VOLUME := -16.0


func build(peer_id: int, color: Color) -> void:
	_body = Node3D.new()
	add_child(_body)
	var light := color.lightened(0.3)
	var dark := Color(0.12, 0.12, 0.13)
	var metal := Color(0.55, 0.56, 0.6)
	_box(Vector3(1.25, 0.22, 2.1), Vector3(0, 0.3, 0), color)         # Wanne
	_box(Vector3(0.95, 0.2, 0.6), Vector3(0, 0.36, -1.2), light)      # Nase
	_box(Vector3(1.5, 0.12, 0.35), Vector3(0, 0.3, -1.45), dark)      # Frontstoßstange
	_box(Vector3(0.28, 0.26, 1.2), Vector3(-0.72, 0.36, 0.05), light) # Seitenkästen
	_box(Vector3(0.28, 0.26, 1.2), Vector3(0.72, 0.36, 0.05), light)
	_box(Vector3(0.7, 0.12, 0.6), Vector3(0, 0.5, 0.45), dark)        # Sitz
	_box(Vector3(0.7, 0.32, 0.12), Vector3(0, 0.64, 0.8), dark)       # Lehne (niedrig: Fahrer sichtbar)
	_box(Vector3(0.75, 0.3, 0.45), Vector3(0, 0.5, 1.12), metal)      # Motor
	for x in [-0.2, 0.2]:
		var pipe := _cyl(0.06, 0.35, Vector3(x, 0.55, 1.42), dark)
		pipe.rotation.x = PI / 2.0
	_box(Vector3(1.4, 0.08, 0.3), Vector3(0, 1.05, 1.25), color)      # Heckflügel
	_box(Vector3(0.06, 0.4, 0.06), Vector3(-0.45, 0.85, 1.2), dark)
	_box(Vector3(0.06, 0.4, 0.06), Vector3(0.45, 0.85, 1.2), dark)
	# Lenkrad
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.13
	torus.outer_radius = 0.17
	torus.rings = 16
	torus.ring_segments = 6
	wheel.mesh = torus
	wheel.position = Vector3(0, 0.78, -0.35)
	wheel.rotation.x = 1.1
	wheel.material_override = _mat(dark)
	_body.add_child(wheel)
	# Räder
	for z in [-0.85, 0.8]:
		for x in [-0.78, 0.78]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.3, z)
			add_child(pivot)
			var r := 0.3 if z < 0.0 else 0.34
			var tire := _cyl(r, 0.32, Vector3.ZERO, dark, pivot)
			tire.rotation.z = PI / 2.0
			var rim := _cyl(r * 0.55, 0.34, Vector3.ZERO, metal, pivot)
			rim.rotation.z = PI / 2.0
			_wheels.append(pivot)
			if z < 0.0:
				_front.append(pivot)
	# Fahrer
	character = CharacterScene.instantiate()
	character.scale = Vector3.ONE * 0.72
	character.position = Vector3(0, 0.42, 0.42)
	character.anim = "sit"
	add_child(character)
	if peer_id > 0:
		character.setup_for_player(peer_id)
	# Driftfunken an den Hinterrädern
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(2.5, 1.4, 0.3)
	for x in [-0.78, 0.78]:
		var p := CPUParticles3D.new()
		p.position = Vector3(x, 0.08, 1.0)
		p.amount = 16
		p.lifetime = 0.35
		p.emitting = false
		p.local_coords = false
		p.direction = Vector3(0, 0.6, 1)
		p.spread = 35.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 6.0
		p.gravity = Vector3(0, -12, 0)
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * 0.06
		mesh.material = _spark_mat
		p.mesh = mesh
		add_child(p)
		_sparks.append(p)
	# Boost-Flamme hinter dem Auspuff
	_flame = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.18
	cone.height = 0.8
	_flame.mesh = cone
	_flame.rotation.x = PI / 2.0
	_flame.position = Vector3(0, 0.55, 1.95)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(3.0, 1.6, 0.4)
	_flame.material_override = fm
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.visible = false
	add_child(_flame)


func add_engine_sound() -> void:
	_idle_sound = Sfx.attach_loop("kart_leerlauf", self, IDLE_VOLUME, 6.0)
	_run_sound = Sfx.attach_loop("kart_gas", self, ENGINE_VOLUME, 6.0)
	_tire_sound = Sfx.attach_loop("reifen", self, SQUEAL_VOLUME, 6.0)
	_update_engine(1.0, 0.0, false)
	_update_squeal(1.0, 0.0, false)


## Drehzahl folgt dem Tempo. Beide Aufnahmen werden auf dieselbe Zündfrequenz gestimmt
## und mit steigender Drehzahl vom Leerlauf zum Gas überblendet.
func _update_engine(delta: float, speed: float, boosting: bool) -> void:
	if _idle_sound == null:
		return
	var wanted := lerpf(IDLE_RATE, TOP_RATE, clampf(absf(speed) / 26.0, 0.0, 1.3)) + (8.0 if boosting else 0.0)
	_firing = lerpf(_firing, wanted, 1.0 - exp(-8.0 * delta))
	_idle_sound.pitch_scale = _firing / IDLE_RATE
	_run_sound.pitch_scale = _firing / RUN_RATE
	var mix := smoothstep(38.0, 58.0, _firing) * PI / 2.0
	_idle_sound.volume_db = IDLE_VOLUME + linear_to_db(maxf(cos(mix), 0.001))
	_run_sound.volume_db = ENGINE_VOLUME + linear_to_db(maxf(sin(mix), 0.001))


## Reifenquietschen beim Driften, weich ein- und ausgeblendet, bei Tempo etwas höher.
func _update_squeal(delta: float, speed: float, drifting: bool) -> void:
	if _tire_sound == null:
		return
	_squeal = move_toward(_squeal, 1.0 if drifting else 0.0, delta * 8.0)
	_tire_sound.volume_db = SQUEAL_VOLUME + linear_to_db(maxf(_squeal, 0.0001))
	_tire_sound.pitch_scale = lerpf(0.85, 1.1, clampf(absf(speed) / 26.0, 0.0, 1.0))


## Optik pro Frame: Räder drehen (speed m/s), lenken (-1..1), Drift-Stufe (0 aus, 1 gelb,
## 2 blau = Boost bereit), Boost an/aus.
func animate(delta: float, speed: float, steer: float, drift: int, boosting: bool) -> void:
	for w in _wheels:
		w.rotation.x -= speed * delta / 0.32
	for w in _front:
		w.rotation.y = steer * 0.45
	for p in _sparks:
		p.emitting = drift > 0
	_spark_mat.albedo_color = Color(0.6, 1.4, 3.0) if drift >= 2 else Color(2.5, 1.4, 0.3)
	_flame.visible = boosting
	_update_engine(delta, speed, boosting)
	_update_squeal(delta, speed, drift > 0)
	if boosting:
		_flame.scale = Vector3.ONE * randf_range(0.8, 1.25)
	# Leichtes Neigen in Kurven
	_body.rotation.z = lerpf(_body.rotation.z, -steer * clampf(absf(speed) / 25.0, 0.0, 1.0) * 0.06, 0.2)


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mat(color)
	_body.add_child(mi)
	return mi


func _cyl(radius: float, height: float, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mat(color)
	(parent if parent else _body).add_child(mi)
	return mi


func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	mat.rim_enabled = true
	mat.rim = 0.25
	return mat
