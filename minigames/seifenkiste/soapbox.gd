extends Node3D
## Seifenkiste aus Holz mit sitzender Spielfigur. Vorne ist -Z. Nur Optik (die Physik steckt
## in seifenkiste.gd): Räder drehen und lenken, Neigen in Kurven, Staub beim Aufsetzen.

const CharacterScene := preload("res://core/character/character.tscn")

var character: Character
var _body: Node3D
var _wheels: Array[Node3D] = []
var _front: Array[Node3D] = []
var _dust: CPUParticles3D
var _roll_sound: AudioStreamPlayer3D # Räderrollen, siehe animate()

const ROLL_VOLUME := -9.0


func build(peer_id: int, color: Color) -> void:
	_body = Node3D.new()
	add_child(_body)
	var wood := SurfaceMaterial.make(Color(0.72, 0.55, 0.36), SurfaceMaterial.Kind.WOOD)
	var dark_wood := SurfaceMaterial.make(Color(0.5, 0.36, 0.22), SurfaceMaterial.Kind.WOOD)
	var paint := _mat(color)
	var dark := _mat(Color(0.12, 0.12, 0.13))
	var metal := _mat(Color(0.6, 0.6, 0.62))
	_box(Vector3(0.9, 0.12, 2.2), Vector3(0, 0.34, 0), dark_wood)       # Bodenbrett
	_box(Vector3(0.08, 0.32, 1.7), Vector3(-0.45, 0.52, 0.1), wood)     # Seitenwände
	_box(Vector3(0.08, 0.32, 1.7), Vector3(0.45, 0.52, 0.1), wood)
	_box(Vector3(0.9, 0.42, 0.08), Vector3(0, 0.56, 0.95), wood)        # Rückwand
	_box(Vector3(0.82, 0.28, 0.55), Vector3(0, 0.5, -0.9), paint)       # bemalte Nase
	_box(Vector3(0.6, 0.06, 0.3), Vector3(0, 0.66, -0.98), paint)
	_box(Vector3(0.5, 0.18, 0.04), Vector3(0, 0.52, -1.19), _mat(Color(0.95, 0.95, 0.9))) # Startnummer-Schild
	_box(Vector3(1.5, 0.08, 0.08), Vector3(0, 0.3, -0.75), dark_wood)   # Vorderachse
	_box(Vector3(1.5, 0.08, 0.08), Vector3(0, 0.3, 0.75), dark_wood)    # Hinterachse
	# Lenkseil
	_box(Vector3(0.6, 0.03, 0.03), Vector3(0, 0.62, -0.55), _mat(Color(0.8, 0.7, 0.5)))
	# Fähnchen hinten
	_box(Vector3(0.03, 1.1, 0.03), Vector3(0.38, 1.1, 0.95), metal)
	var flag := _box(Vector3(0.03, 0.25, 0.4), Vector3(0.38, 1.5, 1.15), paint)
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	character.position = Vector3(0, 0.4, 0.3)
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


## Pro Frame: Räder drehen (speed m/s), lenken (-1..1), Neigen, Rollgeräusch (nicht in der Luft).
func animate(delta: float, speed: float, steer: float, airborne := false) -> void:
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


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	_body.add_child(mi)
	return mi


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
