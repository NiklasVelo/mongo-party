class_name VisualStyle
extends RefCounted
## Gemeinsamer Grafik-Stil für alle Szenen. main.gd ruft on_node_added für jeden neuen
## Knoten auf; jedes WorldEnvironment bekommt dann automatisch dieselbe Bildstimmung:
## Filmic-Tonemapping, etwas mehr Sättigung und Kontrast, Umgebungsverdeckung (SSAO) und
## ein Leuchten für sehr helle/emissive Flächen (Lava, Mündungsfeuer, Ziel …) und ein
## Himmel mit ziehenden Wolken statt des einfachen ProceduralSky.
## Im OpenGL-Rückfall (Compatibility) gibt es kein SSAO; der Rest greift so weit möglich.
##
## Eine Szene kann das abschalten: WorldEnvironment mit Meta "keep_style" = true.


static func on_node_added(node: Node) -> void:
	if node is WorldEnvironment and not node.has_meta("keep_style"):
		# Erst nach dem Einhängen: Skripte setzen das Environment oft kurz davor/danach
		(func() -> void:
			if is_instance_valid(node) and node.environment:
				apply(node.environment)).call_deferred()
	elif (node is MeshInstance3D or node is MultiMeshInstance3D) and DisplayServer.get_name() != "headless":
		# Glatte Flächen bekommen feine Struktur; auch hier erst, wenn das Material gesetzt ist
		(func() -> void:
			if is_instance_valid(node):
				SurfaceDetail.on_mesh(node)).call_deferred()
	elif node is CPUParticles3D and not node.emitting:
		# Vor dem ersten Start zeichnet Godot sonst alle Teilchen aus nie beschriebenem Grafikspeicher:
		# riesige bunte Flächen, je nach altem Inhalt. Der Start selbst schaltet sie wieder ein.
		RenderingServer.multimesh_set_visible_instances(node.get_base(), 0)


static func apply(env: Environment) -> void:
	if env.has_meta("styled"):
		return
	env.set_meta("styled", true)
	# Forward+ rechnet den Nebel kräftiger als der alte Compatibility-Renderer, für den die
	# Szenen abgestimmt wurden: Dichte halbieren, damit die Fernsicht klar bleibt.
	env.fog_density *= 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	Settings.apply_quality(env) # SSAO/Leuchten je nach Grafikqualität
	_replace_sky(env)


## ProceduralSky -> eigener Himmel mit ziehenden Wolken (gleiche Farben).
static func _replace_sky(env: Environment) -> void:
	if env.sky == null or not env.sky.sky_material is ProceduralSkyMaterial:
		return
	var old := env.sky.sky_material as ProceduralSkyMaterial
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://core/shaders/sky.gdshader")
	mat.set_shader_parameter("top_color", old.sky_top_color)
	mat.set_shader_parameter("horizon_color", old.sky_horizon_color)
	mat.set_shader_parameter("ground_horizon_color", old.ground_horizon_color)
	mat.set_shader_parameter("ground_bottom_color", old.ground_bottom_color)
	mat.set_shader_parameter("sky_curve", old.sky_curve)
	mat.set_shader_parameter("energy", old.sky_energy_multiplier)
	# Dunkle Himmel (Lava, Nacht): dunklere, rauchige Wolken
	var lum := old.sky_horizon_color.get_luminance()
	mat.set_shader_parameter("cloud_color", Color.WHITE if lum > 0.45 else old.sky_horizon_color.lerp(Color.WHITE, 0.25))
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
