class_name VisualStyle
extends RefCounted
## Gemeinsamer Grafik-Stil für alle Szenen. main.gd ruft on_node_added für jeden neuen
## Knoten auf; jedes WorldEnvironment bekommt dann automatisch dieselbe Bildstimmung:
## Filmic-Tonemapping, etwas mehr Sättigung und Kontrast, Umgebungsverdeckung (SSAO) und
## ein Leuchten für sehr helle/emissive Flächen (Lava, Mündungsfeuer, Ziel …).
## Im OpenGL-Rückfall (Compatibility) gibt es kein SSAO; der Rest greift so weit möglich.
##
## Eine Szene kann das abschalten: WorldEnvironment mit Meta "keep_style" = true.


static func on_node_added(node: Node) -> void:
	if node is WorldEnvironment and not node.has_meta("keep_style"):
		# Erst nach dem Einhängen: Skripte setzen das Environment oft kurz davor/danach
		(func() -> void:
			if is_instance_valid(node) and node.environment:
				apply(node.environment)).call_deferred()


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
