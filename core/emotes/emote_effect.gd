extends CPUParticles3D
## Teilchen zu einem Emote: "tears" (Tränen), "confetti", "pee" (Strahl), "poop" (Schweißtropfen,
## dann ein Haufen, siehe emote_heap.gd) oder "cigarette" (Rauch aus dem Mund; Zigarette, Feuerzeug
## und Kippe in emote_cigarette.gd und emote_butt.gd) oder "demon_shot" (Stichflamme aus dem Mund; Glas
## und Zeitplan in emote_demon_shot.gd) oder "flare" (roter Rauch des Bengalos; Fackel, Licht, Funken und
## Zeitplan in emote_flare.gd) oder "piano" (aufsteigende Noten; Flügel, Hocker, Ton und Zeitplan in
## emote_piano.gd) oder "juggle" (keine Teilchen, nur die drei Bälle aus emote_juggle.gd). Nur Optik.
## Material wie in shader_warmup.gd (unshaded, Vertex-Farbe), also ohne Ruckler beim ersten Mal.

const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")
const EmoteDemonShot := preload("res://core/emotes/emote_demon_shot.gd")
const EmoteFlare := preload("res://core/emotes/emote_flare.gd")
const EmotePiano := preload("res://core/emotes/emote_piano.gd")
const EmoteJuggle := preload("res://core/emotes/emote_juggle.gd")
## "poop": So lange nach dem Start des Emotes liegt der Haufen (Figur hockt da am tiefsten).
const HEAP_AT := 3.0

static var _material: StandardMaterial3D

var _sound: AudioStreamPlayer3D
var _kind := ""
## "cigarette": Zigarette, Feuerzeug, Kippe und Zeitplan
var _cigarette: EmoteCigarette
## "demon_shot": Glas und Zeitplan
var _demon_shot: EmoteDemonShot
## "flare": Fackel, Licht, Funken und Zeitplan
var _flare: EmoteFlare
## "piano": Koffer, Flügel, Hocker, Ton und Zeitplan
var _piano: EmotePiano
## "juggle": drei Bälle und Zeitplan
var _juggle: EmoteJuggle
var _time := 0.0


static func make(kind: String) -> CPUParticles3D:
	var p: CPUParticles3D = (load("res://core/emotes/emote_effect.gd") as GDScript).new()
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
	p._kind = kind
	p.mesh = p._build(kind)
	p.mesh.surface_set_material(0, _material)
	for child in p.get_children():
		(child as CPUParticles3D).mesh.surface_set_material(0, _material)
	return p


func _ready() -> void:
	if _kind == "poop":
		get_tree().create_timer(HEAP_AT - EmoteHeap.SOUND_LEAD).timeout.connect(_poop_sound)
		get_tree().create_timer(HEAP_AT).timeout.connect(_poop_drop)
	if _kind == "cigarette" and get_parent() is Node3D:
		_cigarette = EmoteCigarette.new()
		_cigarette.setup(get_parent(), self, _material)
	if _kind == "demon_shot" and get_parent() is Node3D:
		_demon_shot = EmoteDemonShot.new()
		_demon_shot.setup(get_parent(), self, _material)
	if _kind == "flare" and get_parent() is Node3D:
		_flare = EmoteFlare.new()
		_flare.setup(get_parent(), self, _material)
	if _kind == "piano" and get_parent() is Node3D:
		_piano = EmotePiano.new()
		_piano.setup(get_parent(), self)
	if _kind == "juggle" and get_parent() is Node3D:
		_juggle = EmoteJuggle.new()
		_juggle.setup(get_parent())
	# Plätschern für alle in der Nähe (jeder Client spielt das Emote selbst ab)
	# (Sfx per load: tools/emote_test.gd läuft ohne Autoloads und darf Sfx nicht mitkompilieren.)
	# Am Elternknoten (der Figur), nicht an den Teilchen: Die Kinder hier sind nur Teilchen.
	if _kind == "pee" and get_parent() is Node3D and get_tree().root.has_node("NetworkManager"):
		_sound = (load("res://core/sfx.gd") as GDScript).attach_loop("pissen", get_parent(), -4.0, 6.0)
	# Spritzer und Pfütze erst, wenn der Strahl unten ankommt
	for child in get_children():
		(child as CPUParticles3D).emitting = false
	if get_child_count() > 0:
		await get_tree().create_timer(lifetime).timeout
		if emitting:
			for child in get_children():
				(child as CPUParticles3D).emitting = true


func _process(delta: float) -> void:
	if _cigarette:
		_time += delta
		_cigarette.update(_time)
	if _demon_shot:
		_time += delta
		_demon_shot.update(_time)
	if _flare:
		_time += delta
		_flare.update(_time)
	if _piano:
		_time += delta
		_piano.update(_time)
	if _juggle:
		_time += delta
		_juggle.update(_time)


func _build(kind: String) -> Mesh:
	local_coords = false
	if kind == "cigarette":
		return _build_exhale()
	if kind == "demon_shot":
		return _build_fire()
	if kind == "flare":
		return _build_flare_smoke()
	if kind == "piano":
		return _build_notes()
	if kind == "juggle":
		emitting = false # die Bälle sind keine Teilchen
		amount = 1
		return _drop(0.01)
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
	if kind == "pee":
		return _build_pee()
	if kind == "poop":
		# Schweißtropfen vom Kopf der hockenden Figur
		position = Vector3(0, 1.3, -0.05)
		amount = 6
		lifetime = 0.6
		direction = Vector3.UP
		spread = 60.0
		initial_velocity_min = 0.8
		initial_velocity_max = 1.4
		gravity = Vector3(0, -7, 0)
		color = Color(0.55, 0.8, 1.0)
		return _drop(0.025)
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


## "demon_shot": rote Stichflamme aus dem Mund, schräg nach vorn oben; erst an, wenn
## EmoteDemonShot.update es sagt (FIRE_FROM bis FIRE_TO).
func _build_fire() -> Mesh:
	emitting = false
	position = EmoteDemonShot.MOUTH
	amount = 48
	lifetime = 0.55
	direction = Vector3(0, 0.45, -1)
	spread = 16.0
	initial_velocity_min = 2.4
	initial_velocity_max = 3.6
	gravity = Vector3(0, 2.5, 0)
	damping_min = 1.5
	damping_max = 2.5
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([EmoteDemonShot.FIRE_HOT, EmoteDemonShot.FIRE_RED, Color(0.25, 0.02, 0.03)])
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(0.4, 1.0))
	grow.add_point(Vector2(1.0, 0.2))
	scale_amount_curve = grow
	var puff := SphereMesh.new()
	puff.radius = 0.06
	puff.height = 0.12
	puff.radial_segments = 6
	puff.rings = 3
	return puff


## Gelber Strahl im Bogen nach vorn. Die Tropfen leben genau bis zum Boden (Füße der Figur,
## flacher Boden angenommen); dort spritzt es und eine Pfütze wächst.
func _build_pee() -> Mesh:
	const START := Vector3(0, 0.68, -0.2)
	const SPEED := 2.6
	const GRAVITY := 9.8
	var dir := Vector3(0, 0.45, -1).normalized()
	var yellow := Color(1.0, 0.86, 0.15)
	position = START
	amount = 90
	direction = dir
	spread = 2.5
	initial_velocity_min = SPEED * 0.97
	initial_velocity_max = SPEED
	gravity = Vector3(0, -GRAVITY, 0)
	color = yellow
	# Flugzeit bis zum Boden: y0 + vy*t - g/2*t² = 0
	var vy := dir.y * SPEED
	var t := (vy + sqrt(vy * vy + 2.0 * GRAVITY * START.y)) / GRAVITY
	lifetime = t
	var land := Vector3(0, -START.y, dir.z * SPEED * t)

	var splash := _child_particles(land + Vector3(0, 0.03, 0), yellow.lightened(0.2))
	splash.amount = 28
	splash.lifetime = 0.35
	splash.direction = Vector3.UP
	splash.spread = 65.0
	splash.initial_velocity_min = 0.6
	splash.initial_velocity_max = 1.5
	splash.gravity = Vector3(0, -9.0, 0)
	splash.emission_shape = EMISSION_SHAPE_SPHERE
	splash.emission_sphere_radius = 0.04
	splash.mesh = _drop(0.022)

	# Pfütze: wenige flache Scheiben, die langsam wachsen und lange liegen bleiben
	var puddle := _child_particles(land + Vector3(0, 0.015, 0), yellow.darkened(0.1))
	puddle.amount = 5
	puddle.lifetime = 2.5
	puddle.direction = Vector3.ZERO
	puddle.spread = 0.0
	puddle.initial_velocity_min = 0.0
	puddle.initial_velocity_max = 0.0
	puddle.gravity = Vector3.ZERO
	puddle.emission_shape = EMISSION_SHAPE_SPHERE
	puddle.emission_sphere_radius = 0.08
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(0.6, 1.0))
	grow.add_point(Vector2(1.0, 1.0))
	puddle.scale_amount_curve = grow
	var disc := CylinderMesh.new()
	disc.top_radius = 0.16
	disc.bottom_radius = 0.16
	disc.height = 0.01
	disc.radial_segments = 12
	disc.rings = 1
	puddle.mesh = disc
	return _drop(0.03)


## "flare": dichter Rauch aus der Spitze des Bengalos, nah an der Flamme rot angeleuchtet, dann grau.
## Weltkoordinaten: Beim Schwenken bleibt eine Rauchfahne in der Luft hängen. Ort und An/Aus setzt
## EmoteFlare.update (von IGNITE_AT bis OUT_AT, immer an der Spitze).
func _build_flare_smoke() -> Mesh:
	emitting = false
	position = Vector3(0, 2.2, 0)
	amount = 64
	lifetime = 2.2
	direction = Vector3.UP
	spread = 30.0
	initial_velocity_min = 0.3
	initial_velocity_max = 0.7
	damping_min = 0.3
	damping_max = 0.6
	gravity = Vector3(0, 0.7, 0)
	scale_amount_min = 1.0
	scale_amount_max = 1.6
	emission_shape = EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 0.04
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1.9, 0.3, 0.25), Color(0.95, 0.42, 0.42), Color(0.6, 0.55, 0.57)])
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(0.45, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	scale_amount_curve = grow
	return _drop(0.09)


## "piano": bunte Achtelnoten steigen aus dem Flügel auf und wiegen sich; an, solange gespielt wird.
func _build_notes() -> Mesh:
	emitting = false
	position = Vector3(0, 0.95, -1.15)
	amount = 9
	lifetime = 1.5
	direction = Vector3.UP
	spread = 28.0
	initial_velocity_min = 0.55
	initial_velocity_max = 0.95
	gravity = Vector3(0, 0.1, 0)
	angular_velocity_min = -70.0
	angular_velocity_max = 70.0
	particle_flag_rotate_y = true
	emission_shape = EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(0.45, 0.02, 0.2)
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 0.7])
	ramp.colors = PackedColorArray([Color(0.12, 0.1, 0.16), Color(1.0, 0.78, 0.25), Color(0.75, 0.15, 0.2)])
	color_initial_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.2))
	grow.add_point(Vector2(0.2, 1.0))
	grow.add_point(Vector2(0.75, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	scale_amount_curve = grow
	return EmotePiano.note_mesh()


## Rauch aus dem Mund: graue Wölkchen nach vorn oben, die wachsen und vergehen. Ein- und
## ausgeschaltet von emote_cigarette.gd (beim Ausatmen).
func _build_exhale() -> Mesh:
	emitting = false
	position = EmoteCigarette.MOUTH
	amount = 24
	lifetime = 1.5
	direction = Vector3(0, 0.3, -1)
	spread = 14.0
	initial_velocity_min = 0.7
	initial_velocity_max = 1.1
	damping_min = 0.6
	damping_max = 0.9
	gravity = Vector3(0, 0.35, 0)
	emission_shape = EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 0.03
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.9, 0.9, 0.92), Color(0.62, 0.63, 0.66)])
	color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(0.5, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	scale_amount_curve = grow
	var puff := _drop(0.06)
	return puff


func _child_particles(pos: Vector3, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.position = pos
	p.color = tint
	add_child(p)
	return p


func _drop(radius: float) -> SphereMesh:
	var drop := SphereMesh.new()
	drop.radius = radius
	drop.height = radius * 2.0
	drop.radial_segments = 6
	drop.rings = 3
	return drop


## Wird das Emote vorher abgebrochen (fade_out), gibt es weder Sound noch Haufen.
func _poop_sound() -> void:
	if emitting and get_parent() is Node3D:
		EmoteHeap.play_sound(get_parent())


## Unter die Figur, dorthin, wo sie hockt (EmoteHeap.spot_under).
func _poop_drop() -> void:
	var figure := get_parent() as Node3D
	if not emitting or figure == null or not figure.is_inside_tree():
		return
	EmoteHeap.drop_under(figure, figure.get_instance_id())


## Keine neuen Teilchen mehr; verschwindet, wenn die letzten weg sind.
func fade_out() -> void:
	emitting = false
	if _cigarette:
		_cigarette.clear()
		_cigarette = null
	if _demon_shot:
		_demon_shot.clear()
		_demon_shot = null
	if _flare:
		_flare.clear()
		_flare = null
	if _piano:
		_piano.clear()
		_piano = null
	if _juggle:
		_juggle.clear()
		_juggle = null
	if _sound:
		_sound.stop()
		_sound.queue_free()
		_sound = null
	for child in get_children():
		if child is CPUParticles3D:
			child.emitting = false
	if get_child_count() > 0:
		get_tree().create_timer(2.7).timeout.connect(queue_free)
		return
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
