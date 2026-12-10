extends CPUParticles3D
## Teilchen zu einem Emote: "tears" (Tränen) oder "confetti". Nur Optik.
## Material wie in shader_warmup.gd (unshaded, Vertex-Farbe), also ohne Ruckler beim ersten Mal.

static var _material: StandardMaterial3D


static func make(kind: String) -> CPUParticles3D:
	var p: CPUParticles3D = (load("res://core/emotes/emote_effect.gd") as GDScript).new()
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
	p.mesh = p._build(kind)
	p.mesh.surface_set_material(0, _material)
	return p


func _build(kind: String) -> Mesh:
	local_coords = false
	if kind == "tears":
		# Zwei Fontänen aus den Augen
		position = Vector3(0, 1.67, -0.32)
		emission_shape = EMISSION_SHAPE_POINTS
		emission_points = PackedVector3Array([Vector3(-0.14, 0, 0), Vector3(0.14, 0, 0)])
		amount = 36
		lifetime = 0.7
		direction = Vector3(0, 0.6, -1)
		spread = 22.0
		initial_velocity_min = 1.2
		initial_velocity_max = 2.2
		gravity = Vector3(0, -8, 0)
		color = Color(0.45, 0.75, 1.0)
		var drop := SphereMesh.new()
		drop.radius = 0.035
		drop.height = 0.09
		drop.radial_segments = 6
		drop.rings = 3
		return drop
	position = Vector3(0, 2.1, 0)
	amount = 40
	lifetime = 1.3
	explosiveness = 0.5
	direction = Vector3.UP
	spread = 50.0
	initial_velocity_min = 2.0
	initial_velocity_max = 3.8
	gravity = Vector3(0, -5, 0)
	angular_velocity_min = -300.0
	angular_velocity_max = 300.0
	particle_flag_rotate_y = true
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	ramp.colors = PackedColorArray([Color(1, 0.3, 0.4), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.5),
			Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 1.0)])
	color_initial_ramp = ramp
	var piece := BoxMesh.new()
	piece.size = Vector3(0.1, 0.02, 0.06)
	return piece


## Keine neuen Teilchen mehr; verschwindet, wenn die letzten weg sind.
func fade_out() -> void:
	emitting = false
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
