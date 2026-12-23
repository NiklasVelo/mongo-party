extends RefCounted
## Emote „Helikopter“ (effect "rotor"): Propellergeräusch und der Luftring am Boden. Beides folgt der Drehung aus der
## Emote-Datei selbst (body, tools/emote_posen/helikopter.py), einen eigenen Zeitplan gibt es nicht: je schneller, desto höher
## und lauter der Ton und desto kräftiger der Wind. Den Ring gibt es nur im Stehen, er wird schwächer, je höher
## die Figur schwebt. Der Ton läuft auch im Sitzen und Laufen und endet mit der Drehung oder beim Abbruch.
## Materialien wie in shader_warmup.gd (unshaded, Vertex-Farbe, durchsichtig), also ohne Ruckler beim ersten Mal.

const Emote := preload("res://core/emotes/emote.gd")
## Bei so vielen Umdrehungen je Sekunde ist der Rotor auf vollem Tempo
const FULL_SPEED := 2.5
## So viel Grad vor dem Ende der letzten Umdrehung ist er aus: Danach schwankt nur noch der Rumpf
const LAST_BIT := 25.0
## Darunter ist er aus
const IDLE := 0.08
const PITCH := Vector2(0.45, 1.35)
const VOLUME := Vector2(-34.0, -13.0)
## Ab dieser Höhe der Füße reicht der Wind nicht mehr bis zum Boden (m)
const REACH := 2.2
const DUST_RADIUS := 0.45
const RING_RADIUS := 1.25
const WIND := Color(0.93, 0.95, 0.97, 0.5)

static var _material: StandardMaterial3D

## Tempo des Rotors, 0 bis 1
var speed := 0.0
var dust: CPUParticles3D
var rings: CPUParticles3D
var _figure: Node3D
var _emote: Emote
var _sound: AudioStreamPlayer3D


func setup(figure: Node3D, effect: Node3D) -> void:
	_figure = figure
	_emote = figure.get("_emote")
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.vertex_color_use_as_albedo = true
	dust = _build_dust()
	rings = _build_rings()
	effect.add_child(dust)
	effect.add_child(rings)
	# Sfx per load wie in emote_effect.gd: tools/emote_test.gd läuft ohne Autoloads
	if figure.get_tree().root.has_node("NetworkManager"):
		_sound = (load("res://core/sfx.gd") as GDScript).attach_loop("propeller", figure, -80.0, 5.0)


## Umdrehungen je Sekunde, geteilt durch FULL_SPEED (0 bis 1)
static func speed_at(emote: Emote, time: float) -> float:
	if emote == null or time < 0.0 or time >= emote.duration:
		return 0.0
	var from := maxf(0.0, time - 0.05)
	var to := minf(emote.duration - 0.001, time + 0.05)
	if emote.sample("body", time).y > emote.sample("body", emote.duration - 0.001).y - LAST_BIT:
		return 0.0
	var turned := (emote.sample("body", to).y - emote.sample("body", from).y) / 360.0 # Ausholen (rückwärts) zählt nicht
	var rate := turned / (to - from) / FULL_SPEED
	return 0.0 if rate < IDLE else minf(rate, 1.0)


func update(time: float) -> void:
	speed = speed_at(_emote, time)
	if _sound:
		var loud := sqrt(speed)
		_sound.pitch_scale = lerpf(PITCH.x, PITCH.y, speed)
		_sound.volume_db = lerpf(VOLUME.x, VOLUME.y, loud) if speed > 0.0 else -80.0
		_sound.max_db = _sound.volume_db
	var standing: bool = _figure.get("anim") in ["idle", "cheer"]
	var wind := speed * clampf(1.0 - (_figure.get_node("Model") as Node3D).position.y / REACH, 0.0, 1.0) if standing else 0.0
	dust.emitting = wind > 0.2
	rings.emitting = wind > 0.3
	dust.initial_velocity_min = 1.0 + 2.0 * wind
	dust.initial_velocity_max = 1.6 + 3.2 * wind


func clear() -> void:
	dust.emitting = false
	rings.emitting = false
	if _sound:
		_sound.stop()
		_sound.queue_free()
		_sound = null


## Staub, der vom Platz aus flach nach allen Seiten weggeblasen wird
func _build_dust() -> CPUParticles3D:
	var p := _particles(40, 0.6, Vector3(0, 0.06, 0))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_DIRECTED_POINTS
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in 24:
		var out := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0))
		points.append(out * DUST_RADIUS)
		normals.append((out + Vector3(0, 0.12, 0)).normalized())
	p.emission_points = points
	p.emission_normals = normals
	p.direction = Vector3(0, 0, 1) # entlang der Normalen
	p.spread = 9.0
	p.damping_min = 3.5
	p.damping_max = 5.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.scale_amount_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.5)])
	p.color_ramp = _fade(Color(0.86, 0.83, 0.77, 0.6))
	var puff := SphereMesh.new()
	puff.radius = 0.08
	puff.height = 0.16
	puff.radial_segments = 6
	puff.rings = 3
	puff.material = _material
	p.mesh = puff
	return p


## Flache Ringe, die über den Boden nach außen laufen und verblassen
func _build_rings() -> CPUParticles3D:
	var p := _particles(3, 0.66, Vector3(0, 0.03, 0))
	p.scale_amount_curve = _curve([Vector2(0, 0.3), Vector2(1, 1.0)])
	p.color_ramp = _fade(WIND)
	p.mesh = ring_mesh()
	(p.mesh as TorusMesh).material = _material
	return p


static func ring_mesh() -> TorusMesh:
	var ring := TorusMesh.new()
	ring.outer_radius = RING_RADIUS
	ring.inner_radius = RING_RADIUS - 0.045
	ring.rings = 40
	ring.ring_segments = 4
	return ring


static func _particles(amount: int, lifetime: float, at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.amount = amount
	p.lifetime = lifetime
	p.position = at
	p.gravity = Vector3.ZERO
	p.spread = 0.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	return p


static func _curve(points: Array[Vector2]) -> Curve:
	var curve := Curve.new()
	for point in points:
		curve.add_point(point)
	return curve


static func _fade(color: Color) -> Gradient:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([color, Color(color, 0.0)])
	return ramp
