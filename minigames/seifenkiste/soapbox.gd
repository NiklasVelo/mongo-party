extends Node3D
## Seifenkiste (Karosserie: kisten_look.gd) mit sitzender Spielfigur. Vorne ist -Z. Nur Optik (die Physik steckt
## in seifenkiste.gd): Räder drehen und lenken, Neigen in Kurven, Staub beim Aufsetzen.

const Look := preload("res://minigames/seifenkiste/kisten_look.gd")
const CharacterScene := preload("res://core/character/character.tscn")

var character: Character
var _body: Node3D
var _wheels: Array[Node3D] = []
var _front: Array[Node3D] = []
var _dust: CPUParticles3D
var _roll_sound: AudioStreamPlayer3D # Räderrollen, siehe animate()

const ROLL_VOLUME := -9.0
## Fahrer im Sitzen, und geduckt: über das Lenkseil gebeugt, tief in der Kiste (Hüfte bleibt am Platz)
const SEAT := Vector3(0, 0.4, 0.3)
const DUCK_SEAT := Vector3(0, 0.3, 0.42)
const DUCK_LEAN := -0.85
const DUCK_SPEED := 6.0 # Anteil je Sekunde

var _duck := 0.0 # 0 = aufrecht, 1 = ganz geduckt


## style: Karosserie (kisten_look.gd), auf allen Rechnern gleich.
func build(peer_id: int, color: Color, style := 0) -> void:
	_body = Node3D.new()
	add_child(_body)
	Look.body(_body, style, color)
	var dark := _mat(Color(0.12, 0.12, 0.13))
	var metal := _mat(color.lightened(0.35))
	# Räder mit Speichen
	for z in [-0.75, 0.75]:
		for x in [-0.74, 0.74]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.3, z)
			add_child(pivot)
			var tire := _cyl(0.3, 0.1, dark, pivot)
			tire.rotation.z = PI / 2.0
			var hub := _cyl(0.08, 0.12, metal, pivot)
			hub.rotation.z = PI / 2.0
			for k in 3:
				var spoke := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.11, 0.48, 0.04)
				spoke.mesh = sm
				spoke.material_override = metal
				spoke.rotation.x = k * PI / 3.0
				pivot.add_child(spoke)
			_wheels.append(pivot)
			if z < 0.0:
				_front.append(pivot)
	# Fahrer
	character = CharacterScene.instantiate()
	character.scale = Vector3.ONE * 0.72
	character.position = SEAT
	character.anim = "sit"
	character.holds_item = true # Hände am Lenkseil
	add_child(character)
	if peer_id > 0:
		character.setup_for_player(peer_id)
	# Staub beim Aufsetzen
	_dust = CPUParticles3D.new()
	_dust.one_shot = true
	_dust.emitting = false
	_dust.amount = 18
	_dust.lifetime = 0.7
	_dust.explosiveness = 0.9
	_dust.local_coords = false
	_dust.direction = Vector3.UP
	_dust.spread = 80.0
	_dust.initial_velocity_min = 1.0
	_dust.initial_velocity_max = 3.0
	_dust.gravity = Vector3(0, -3, 0)
	_dust.scale_amount_min = 0.3
	_dust.scale_amount_max = 0.6
	_dust.color = Color(0.75, 0.66, 0.5, 0.8)
	var dm := SphereMesh.new()
	dm.radius = 0.2
	dm.height = 0.4
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.vertex_color_use_as_albedo = true
	dm.material = dmat
	_dust.mesh = dm
	_dust.position = Vector3(0, 0.1, 0)
	add_child(_dust)
	_roll_sound = Sfx.attach_loop("rollen", self, ROLL_VOLUME, 6.0)


## Pro Frame: Räder drehen (speed m/s), lenken (-1..1), Neigen, Rollgeräusch (nicht in der Luft), Fahrer ducken.
func animate(delta: float, speed: float, steer: float, airborne := false, ducked := false) -> void:
	_duck = move_toward(_duck, 1.0 if ducked else 0.0, DUCK_SPEED * delta)
	var bow := smoothstep(0.0, 1.0, _duck)
	character.position = SEAT.lerp(DUCK_SEAT, bow)
	character.rotation.x = DUCK_LEAN * bow
	if _roll_sound:
		var level := 0.0 if airborne else clampf(speed / 20.0, 0.0, 1.0)
		_roll_sound.volume_db = ROLL_VOLUME + linear_to_db(maxf(level, 0.0001))
		_roll_sound.pitch_scale = lerpf(0.7, 1.4, clampf(speed / 30.0, 0.0, 1.0))
	for w in _wheels:
		w.rotation.x -= speed * delta / 0.3
	for w in _front:
		w.rotation.y = steer * 0.4
	_body.rotation.z = lerpf(_body.rotation.z, -steer * clampf(speed / 25.0, 0.0, 1.0) * 0.08, 0.2)


func land_puff() -> void:
	_dust.restart()


func _cyl(radius: float, height: float, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	return mat
