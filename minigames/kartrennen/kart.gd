extends Node3D
## Go-Kart mit sitzender Spielfigur. Vorne ist -Z. Nur Optik (die Fahrphysik steckt in
## kartrennen.gd): Räder drehen und lenken, Driftfunken, Boost-Flamme.
##
## Welches Auto man sieht, bestimmt die Kosmetik des Spielers am Platz "kart" (docs/kosmetik.md).
## Sitz, Lenkrad und Fahrer sind bei allen Autos gleich.

const CharacterScene := preload("res://core/character/character.tscn")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")

const DARK := Color(0.12, 0.12, 0.13)
const METAL := Color(0.55, 0.56, 0.6)

var character: Character
## Kennung des gezeigten Autos ("" = Standard-Kart)
var car := ""
var _color := Color.WHITE
var _peer_id := 0
var _chassis: Node3D # Aufbau des Autos, neigt sich mit _body
var _axles: Node3D # Räder
var _wheel_radius: Array[float] = [] # zum Abrollen, je Rad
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
var _exhaust: Array[CPUParticles3D] = [] # Abgase aus der Kosmetik ("exhaust")
static var _exhaust_mat: StandardMaterial3D

## So viele Zündungen pro Sekunde sind in den beiden Aufnahmen zu hören.
const IDLE_RATE := 32.0
const RUN_RATE := 43.0
## Zündungen pro Sekunde bei Höchsttempo
const TOP_RATE := 95.0
const ENGINE_VOLUME := -16.4
const SQUEAL_VOLUME := -16.0


## Kart eines Spielers mit seinem Auto; peer_id 0 = ohne Spieler (Vorschau).
func build(peer_id: int, color: Color) -> void:
	_peer_id = peer_id
	_color = color
	_body = Node3D.new()
	add_child(_body)
	_box(Vector3(0.7, 0.12, 0.6), Vector3(0, 0.5, 0.45), DARK, _body)  # Sitz
	_box(Vector3(0.7, 0.32, 0.12), Vector3(0, 0.64, 0.8), DARK, _body) # Lehne (niedrig: Fahrer sichtbar)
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
	wheel.material_override = _mat(DARK)
	_body.add_child(wheel)
	set_cosmetics(NetworkManager.get_player_cosmetics(peer_id) if peer_id > 0 else {})
	# Fahrer
	character = CharacterScene.instantiate()
	character.scale = Vector3.ONE * 0.72
	character.position = Vector3(0, 0.42, 0.42)
	character.anim = "sit"
	add_child(character)
	if peer_id > 0:
		character.setup_for_player(peer_id)
		NetworkManager.players_changed.connect(_on_players_changed)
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


func _on_players_changed() -> void:
	if NetworkManager.players.has(_peer_id):
		set_cosmetics(NetworkManager.get_player_cosmetics(_peer_id))


## Auto aus der Kosmetik { Platz: Kennung } zeigen. Ohne Auto, bei einer unbekannten Kennung
## (andere Version) oder Unsinn bleibt es beim Standard-Kart.
func set_cosmetics(ids: Dictionary) -> void:
	var id: String = CosmeticRegistry.sanitize(ids).get(Cosmetic.KART_SLOT, "")
	if _chassis and id == car:
		return
	car = id
	for old: Node3D in [_chassis, _axles]:
		if old:
			old.get_parent().remove_child(old)
			old.queue_free()
	_wheels.clear()
	_front.clear()
	_wheel_radius.clear()
	_exhaust.clear()
	_chassis = Node3D.new()
	_body.add_child(_chassis)
	_axles = Node3D.new()
	add_child(_axles)
	if id == "":
		_build_standard()
		return
	_chassis.add_child(CosmeticMesh.make_node({ Cosmetic.KART_SLOT: id }, _color))
	var data := CosmeticRegistry.get_cosmetic(id).wheels
	var width := _wheel_size(data, "width", 0.32, 0.15, 0.44)
	var tire := Color.from_string(str(data.get("tire", "")), DARK)
	var rim := Color.from_string(str(data.get("rim", "")), METAL)
	var front := _wheel_size(data, "front_radius", 0.3, 0.2, 0.6)
	var rear := _wheel_size(data, "rear_radius", 0.34, 0.2, 0.6)
	_add_axle(-0.85, front, front, width, tire, rim, front)
	_add_axle(0.8, rear, rear, width, tire, rim, rear)
	_build_exhaust(CosmeticRegistry.get_cosmetic(id).exhaust)


## Abgase aus der Kosmetik: { "pos": [[x, y, z], ...], "strength": 0.5 bis 3, "color": "#rrggbb" }.
## Rauchwolken steigen aus jeder Öffnung, wachsen und verblassen; sie bleiben in der Welt zurück
## (local_coords aus), so zieht das Auto eine Fahne hinter sich her. Beim Boost qualmt es schneller.
func _build_exhaust(data: Dictionary) -> void:
	var points: Variant = data.get("pos", [])
	if not points is Array or NetworkManager.is_dedicated_server():
		return
	var raw: Variant = data.get("strength", 1.0)
	var strength := clampf(float(raw), 0.5, 3.0) if raw is float or raw is int else 1.0
	var color := Color.from_string(str(data.get("color", "")), Color(0.25, 0.25, 0.27))
	if _exhaust_mat == null:
		_exhaust_mat = StandardMaterial3D.new()
		_exhaust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_exhaust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_exhaust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_exhaust_mat.vertex_color_use_as_albedo = true
		_exhaust_mat.albedo_texture = Biplane.soft_circle()
	for point: Variant in (points as Array).slice(0, 4):
		if not point is Array or point.size() != 3:
			continue
		var smoke := CPUParticles3D.new()
		smoke.position = Vector3(float(point[0]), float(point[1]), float(point[2]))
		smoke.local_coords = false
		smoke.amount = roundi(40.0 * strength) # im Rennen fährt man 20 bis 30 m/s: sonst reißt die Fahne
		smoke.lifetime = 1.4 + 0.5 * strength
		# Gleich eine volle Fahne: Noch nie ausgestoßene Teilchen zeichnet Godot bei
		# BILLBOARD_PARTICLES als schwarze Scheibe in voller Quad-Größe an der Öffnung (beim Tiger
		# die ersten ~3 s nach dem Aufbau zwei große schwarze Punkte am Auspuff)
		smoke.preprocess = smoke.lifetime
		smoke.direction = Vector3(0, 1, 0.25)
		smoke.spread = 14.0
		smoke.gravity = Vector3(0, 1.6, 0) # steigt schnell über die Kamera dahinter
		smoke.initial_velocity_min = 2.4
		smoke.initial_velocity_max = 3.6
		smoke.damping_min = 0.6
		smoke.damping_max = 1.0
		smoke.scale_amount_min = 0.35 * (0.7 + 0.3 * strength)
		smoke.scale_amount_max = 0.6 * (0.7 + 0.3 * strength)
		var grow := Curve.new()
		grow.max_value = 3.0
		grow.add_point(Vector2(0, 0.9))
		grow.add_point(Vector2(1, 3.0))
		smoke.scale_amount_curve = grow
		var fade := Gradient.new()
		# Der eigene Rauch ist dünner: Die Kamera fährt durch die Fahne, man soll die Strecke noch sehen
		var alpha := 0.35 if _peer_id > 0 and _peer_id == NetworkManager.local_id() else 0.9
		fade.colors = PackedColorArray([Color(color, alpha), Color(color.lightened(0.35), 0.0)])
		smoke.color_ramp = fade
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.9
		quad.material = _exhaust_mat
		smoke.mesh = quad
		smoke.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 14, 16))
		_chassis.add_child(smoke)
		_exhaust.append(smoke)


func _wheel_size(data: Dictionary, key: String, default: float, low: float, high: float) -> float:
	var value: Variant = data.get(key)
	return clampf(float(value), low, high) if value is float or value is int else default


## Das Standard-Kart.
func _build_standard() -> void:
	var color := _color
	var light := color.lightened(0.3)
	_box(Vector3(1.25, 0.22, 2.1), Vector3(0, 0.3, 0), color)         # Wanne
	_box(Vector3(0.95, 0.2, 0.6), Vector3(0, 0.36, -1.2), light)      # Nase
	_box(Vector3(1.5, 0.12, 0.35), Vector3(0, 0.3, -1.45), DARK)      # Frontstoßstange
	_box(Vector3(0.28, 0.26, 1.2), Vector3(-0.72, 0.36, 0.05), light) # Seitenkästen
	_box(Vector3(0.28, 0.26, 1.2), Vector3(0.72, 0.36, 0.05), light)
	_box(Vector3(0.75, 0.3, 0.45), Vector3(0, 0.5, 1.12), METAL)      # Motor
	for x in [-0.2, 0.2]:
		var pipe := _cyl(0.06, 0.35, Vector3(x, 0.55, 1.42), DARK)
		pipe.rotation.x = PI / 2.0
	_box(Vector3(1.4, 0.08, 0.3), Vector3(0, 1.05, 1.25), color)      # Heckflügel
	_box(Vector3(0.06, 0.4, 0.06), Vector3(-0.45, 0.85, 1.2), DARK)
	_box(Vector3(0.06, 0.4, 0.06), Vector3(0.45, 0.85, 1.2), DARK)
	_add_axle(-0.85, 0.3, 0.3, 0.32, DARK, METAL, 0.32)
	_add_axle(0.8, 0.3, 0.34, 0.32, DARK, METAL, 0.32)


## Zwei Räder bei z, ihre Mitte auf Höhe y. roll: Radius, mit dem sie abrollen.
func _add_axle(z: float, y: float, r: float, width: float, tire_color: Color, rim_color: Color, roll: float) -> void:
	for x in [-0.78, 0.78]:
		var pivot := Node3D.new()
		pivot.position = Vector3(x, y, z)
		_axles.add_child(pivot)
		var tire := _cyl(r, width, Vector3.ZERO, tire_color, pivot)
		tire.rotation.z = PI / 2.0
		var rim := _cyl(r * 0.55, width + 0.02, Vector3.ZERO, rim_color, pivot)
		rim.rotation.z = PI / 2.0
		_wheels.append(pivot)
		_wheel_radius.append(roll)
		if z < 0.0:
			_front.append(pivot)


func add_engine_sound() -> void:
	_idle_sound = Sfx.attach_loop("kart_leerlauf", self, ENGINE_VOLUME, 6.0)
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
	_idle_sound.volume_db = ENGINE_VOLUME + linear_to_db(maxf(cos(mix), 0.001))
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
	for i in _wheels.size():
		_wheels[i].rotation.x -= speed * delta / _wheel_radius[i]
	for w in _front:
		w.rotation.y = steer * 0.45
	for p in _sparks:
		p.emitting = drift > 0
	_spark_mat.albedo_color = Color(0.6, 1.4, 3.0) if drift >= 2 else Color(2.5, 1.4, 0.3)
	_flame.visible = boosting
	for smoke in _exhaust:
		smoke.speed_scale = 1.8 if boosting else 1.0
	_update_engine(delta, speed, boosting)
	_update_squeal(delta, speed, drift > 0)
	if boosting:
		_flame.scale = Vector3.ONE * randf_range(0.8, 1.25)
	# Leichtes Neigen in Kurven
	_body.rotation.z = lerpf(_body.rotation.z, -steer * clampf(absf(speed) / 25.0, 0.0, 1.0) * 0.06, 0.2)


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mat(color)
	(parent if parent else _chassis).add_child(mi)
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
	(parent if parent else _chassis).add_child(mi)
	return mi


func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	mat.rim_enabled = true
	mat.rim = 0.25
	return mat
