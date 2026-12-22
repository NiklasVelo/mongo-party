extends RefCounted
## Aufsetzer in einem Emote (Feld "thuds"): Staubwölkchen am Boden und ein dumpfer Ton an der Figur.
## Nur Optik; jeder Rechner macht das selbst, wenn er das Emote abspielt. Das Material ist eine Variante aus
## shader_warmup.gd (unshaded, Vertex-Farbe, durchsichtig), also ohne Ruckler beim ersten Mal.

const LIFETIME := 0.55

static var _mesh: SphereMesh


## strength 0 bis 1, at: Stelle am Boden in Figur-Koordinaten.
static func thud(figure: Node3D, strength: float, at: Vector3) -> void:
	if not figure.is_visible_in_tree():
		return
	# Sfx per load wie in emote_effect.gd: tools/emote_test.gd läuft ohne Autoloads
	if figure.get_tree().root.has_node("NetworkManager"):
		(load("res://core/sfx.gd") as GDScript).play_on("landung", figure, lerpf(-20.0, -8.0, strength), 4.0)
	if DisplayServer.get_name() == "headless":
		return
	var p := CPUParticles3D.new()
	p.emitting = false # sonst pufft es am Ursprung (AGENTS.md)
	p.name = "Staub"
	p.one_shot = true
	p.local_coords = false
	p.amount = roundi(lerpf(5.0, 16.0, strength))
	p.lifetime = LIFETIME
	p.explosiveness = 0.95
	p.position = at + Vector3(0.0, 0.05, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	p.direction = Vector3.UP
	p.spread = 85.0
	p.flatness = 0.6
	p.initial_velocity_min = lerpf(0.5, 1.1, strength)
	p.initial_velocity_max = lerpf(0.9, 2.3, strength)
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 3.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.85, 0.82, 0.76, 0.55), Color(0.85, 0.82, 0.76, 0)])
	p.color_ramp = ramp
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.08
		_mesh.height = 0.16
		_mesh.radial_segments = 6
		_mesh.rings = 3
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		_mesh.material = mat
	p.mesh = _mesh
	figure.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
