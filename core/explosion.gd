extends RefCounted
## Explosion (Feuerball, Lichtblitz, Knall), z. B. für Heiße Kartoffel und Battle Royale. Nur Optik.


## size: 1.0 = etwa 4 m Feuerball. reach: bis dahin ist der Knall voll zu hören (m).
static func spawn(parent: Node3D, pos: Vector3, size := 1.0, reach := 25.0) -> void:
	Sfx.play_at("explosion", pos, 0.0, reach)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = 50
	p.lifetime = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 4.0 * size
	p.initial_velocity_max = 9.0 * size
	p.gravity = Vector3(0, -10, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.15 * size
	mesh.height = 0.3 * size
	mesh.radial_segments = 6
	mesh.rings = 3
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.9, 0.5), Color(1, 0.4, 0.1), Color(0.25, 0.22, 0.2)])
	p.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.0, 2.0, 2.0)
	mesh.material = mat
	p.mesh = mesh
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.6, 0.2)
	light.light_energy = 8.0
	light.omni_range = 10.0 * size
	parent.add_child(light)
	light.global_position = pos
	var tween := parent.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.4)
	tween.tween_interval(1.2)
	tween.tween_callback(func() -> void:
		p.queue_free()
		light.queue_free())
