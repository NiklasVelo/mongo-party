extends CPUParticles3D
## Teilchen zu einem Emote: "tears" (Tränen), "confetti", "pee" (Strahl), "poop" (Schweißtropfen,
## dann ein Haufen, siehe emote_heap.gd) oder "cigarette" (Rauch aus dem Mund; Zigarette, Feuerzeug
## und Kippe in emote_cigarette.gd und emote_butt.gd) oder "demon_shot" (Stichflamme aus dem Mund; Glas
## und Zeitplan in emote_demon_shot.gd) oder "flare" (roter Rauch des Bengalos; Fackel, Licht, Funken und
## Zeitplan in emote_flare.gd) oder "piano" (aufsteigende Noten; Flügel, Hocker, Ton und Zeitplan in
## emote_piano.gd) oder "juggle" (keine Teilchen, nur die drei Bälle aus emote_juggle.gd) oder
## "rotor" (Luftring und Propellerton aus emote_rotor.gd) oder "head_spin" (Hals, Finger, fliegende Haare und
## Schwunglinien zum abgenommenen Kopf aus emote_head.gd). Nur Optik.
## Tränen, Rauch, Stichflamme, Schweiß, Konfetti und Strahl hängen am Körper: Jedes Bild rückt der Ursprung an
## die Stelle, an der Auge, Mund, Kopf oder Hüfte gerade sind (_follow_body), auch beim Beugen, Sitzen und Laufen.
## Die Richtung bleibt die der Figur; was schon fliegt, bleibt in der Welt.
## Material wie in shader_warmup.gd (unshaded, Vertex-Farbe), also ohne Ruckler beim ersten Mal.

const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")
const EmoteDemonShot := preload("res://core/emotes/emote_demon_shot.gd")
const EmoteFlare := preload("res://core/emotes/emote_flare.gd")
const EmotePiano := preload("res://core/emotes/emote_piano.gd")
const EmoteJuggle := preload("res://core/emotes/emote_juggle.gd")
const EmoteRotor := preload("res://core/emotes/emote_rotor.gd")
const EmoteHead := preload("res://core/emotes/emote_head.gd")
## "poop": So lange nach dem Start des Emotes liegt der Haufen (Figur hockt da am tiefsten).
const HEAP_AT := 3.0

## Stellen an der ruhig stehenden Figur (Figur-Koordinaten, character.tscn), daraus wird die Lage im Bild
const HEAD_HOME := Vector3(0, 1.62, 0)
const EYES: Array[Vector3] = [Vector3(-0.12, 1.65, -0.31), Vector3(0.12, 1.65, -0.31)]
const CROWN := Vector3(0, 1.87, 0)
## "tears" (Sekunden nach dem Start, passend zu tools/emote_posen/weinen.py): Tropfen zwischen den reibenden Händen, dann je
## Auge ein Bogen, solange der Kopf im Nacken liegt; aus dem, was unten ankommt, wächst die Pfütze unter den Füßen.
const TEARS_FROM := 0.45
const TEARS_WAIL := 1.88
const TEARS_TO := 2.98
const PUDDLE_FROM := 0.85
## Flugrichtung der Tränen am linken Auge (rechts gespiegelt) beim Reiben und beim Heulen
const TEARS_RUB_DIR := Vector3(-0.35, 0.1, -1.0)
const TEARS_ARC_DIR := Vector3(-0.42, 1.0, -0.55)
const TEARS_ARC_SPEED := 2.7
const TEARS_GRAVITY := 9.0
const TEARS_COLOR := Color(0.45, 0.75, 1.0)
## Konfetti so weit über der Kopfmitte
const CONFETTI_ABOVE := 0.48
## "confetti": ein einziger Stoß, so viele Sekunden nach dem Start (höchster Punkt des Sprungs, tools/emote_posen/jubeln.py)
const CONFETTI_AT := 0.74
## "pee": Anfang, Richtung und Tempo des Strahls
const PEE_START := Vector3(0, 0.68, -0.2)
const PEE_VELOCITY := Vector3(0, 1.0669, -2.371) # 2,6 m/s, schräg nach oben
const PEE_GRAVITY := 9.8
const PEE_COLOR := Color(1.0, 0.86, 0.15)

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
## "rotor": Luftring und Propellerton
var _rotor: EmoteRotor
## "head_spin": Hals, Finger, Haare und Schwunglinien
var _head_spin: EmoteHead
var _time := 0.0
## Die Figur, an der es hängt (null in Tests ohne Figur)
var _figure: Node3D
var _fading := false
## "pee": läuft der Strahl, und seit wann (s)
var _flowing := false
var _flow_time := 0.0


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
	if get_parent() is Node3D and get_parent().has_node("Model/Head"):
		_figure = get_parent()
	_follow_body()
	if _kind == "pee":
		_update_pee(0.0)
	if _kind == "tears":
		_update_tears()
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
	if _kind == "rotor" and get_parent() is Node3D:
		_rotor = EmoteRotor.new()
		_rotor.setup(get_parent(), self)
	if _kind == "head_spin" and get_parent() is Node3D:
		_head_spin = EmoteHead.new()
		_head_spin.setup(get_parent())


## Stelle am Kopf in Figur-Koordinaten: point ist sie bei der ruhig stehenden Figur, das Ergebnis da, wo sie
## durch Körper- und Kopfhaltung gerade ist.
static func on_head(figure: Node3D, point: Vector3) -> Vector3:
	return (figure.get_node("Model") as Node3D).transform \
			* (figure.get_node("Model/Head") as Node3D).transform * (point - HEAD_HOME)


## Sitzt die Figur (Siegerthron)? Dann gibt es weder Strahl noch Haufen.
static func is_sitting(figure: Node) -> bool:
	return figure != null and figure.get("anim") == "sit"


## Rückt den Ursprung der Teilchen an den Körper. Die Figur ist da schon bewegt (Eltern zuerst).
func _follow_body() -> void:
	if _figure == null:
		return
	match _kind:
		"tears":
			var left := on_head(_figure, EYES[0])
			var right := on_head(_figure, EYES[1])
			position = (left + right) / 2.0
			emission_points = PackedVector3Array([left - position, right - position])
			(get_child(0) as Node3D).position = Vector3(0, 0.012, 0) - position # Pfütze: bleibt an den Füßen
		"cigarette":
			position = on_head(_figure, EmoteCigarette.MOUTH)
		"demon_shot":
			position = on_head(_figure, EmoteDemonShot.MOUTH)
		"poop":
			position = on_head(_figure, CROWN)
		"confetti":
			position = on_head(_figure, HEAD_HOME) + Vector3(0, CONFETTI_ABOVE, 0)
		"pee":
			# Höhe fest, damit die Tropfen genau bis zum Boden leben (_build_pee)
			var hip := (_figure.get_node("Model") as Node3D).transform * PEE_START
			position = Vector3(hip.x, PEE_START.y, hip.z)


## Strahl mit Plätschern, nur im Stehen und Laufen. Spritzer und Pfütze erst, wenn er unten ankommt.
func _update_pee(delta: float) -> void:
	var flowing := not _fading and not is_sitting(_figure)
	if flowing != _flowing:
		_flowing = flowing
		_flow_time = 0.0
		emitting = flowing
		_stop_sound()
		# Plätschern für alle in der Nähe (jeder Client spielt das Emote selbst ab)
		# (Sfx per load: tools/emote_test.gd läuft ohne Autoloads und darf Sfx nicht mitkompilieren.)
		# Am Elternknoten (der Figur), nicht an den Teilchen: Die Kinder hier sind nur Teilchen.
		if flowing and get_parent() is Node3D and get_tree().root.has_node("NetworkManager"):
			_sound = (load("res://core/sfx.gd") as GDScript).attach_loop("pissen", get_parent(), -4.0, 6.0)
	elif flowing:
		_flow_time += delta
	for child in get_children():
		(child as CPUParticles3D).emitting = flowing and _flow_time >= lifetime


## Tränen nach Zeitplan. Die Pfütze gibt es nur im Stehen, nicht im Sitzen und Laufen.
func _update_tears() -> void:
	emitting = not _fading and _time >= TEARS_FROM and _time < TEARS_TO
	if _time >= TEARS_WAIL and spread != 4.0: # gilt nur für neue Tropfen
		emission_normals = PackedVector3Array([TEARS_ARC_DIR.normalized(), (TEARS_ARC_DIR * Vector3(-1, 1, 1)).normalized()])
		spread = 4.0
		initial_velocity_min = TEARS_ARC_SPEED * 0.93
		initial_velocity_max = TEARS_ARC_SPEED
	var standing: bool = _figure != null and _figure.get("anim") in ["idle", "cheer"]
	(get_child(0) as CPUParticles3D).emitting = not _fading and standing and _time >= PUDDLE_FROM and _time < TEARS_TO


func _stop_sound() -> void:
	if _sound:
		_sound.stop()
		_sound.queue_free()
		_sound = null


func _process(delta: float) -> void:
	_follow_body()
	if _kind == "confetti" and _time < CONFETTI_AT:
		_time += delta
		emitting = _time >= CONFETTI_AT and not _fading
	if _kind == "pee":
		_update_pee(delta)
	if _kind == "tears":
		_time += delta
		_update_tears()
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
	if _rotor:
		_time += delta
		_rotor.update(_time)
	if _head_spin:
		_time += delta
		_head_spin.update(_time, delta)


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
	if kind in ["juggle", "rotor", "head_spin"]:
		emitting = false # Bälle und Kopf sind keine Teilchen, der Luftring hat eigene
		amount = 1
		return _drop(0.01)
	if kind == "tears":
		return _build_tears()
	if kind == "pee":
		return _build_pee()
	if kind == "poop":
		# Schweißtropfen vom Kopf der hockenden Figur
		position = CROWN
		amount = 6
		lifetime = 0.6
		direction = Vector3.UP
		spread = 60.0
		initial_velocity_min = 0.8
		initial_velocity_max = 1.4
		gravity = Vector3(0, -7, 0)
		color = Color(0.55, 0.8, 1.0)
		return _drop(0.025)
	emitting = false # Stoß erst bei CONFETTI_AT
	one_shot = true
	position = HEAD_HOME + Vector3(0, CONFETTI_ABOVE, 0)
	amount = 60
	lifetime = 1.5
	explosiveness = 1.0
	direction = Vector3.UP
	spread = 65.0
	initial_velocity_min = 1.6
	initial_velocity_max = 4.2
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


## "tears": aus jedem Auge in eine eigene Richtung (Normalen je Punkt; Ort: _follow_body, Zeitplan: _update_tears), dazu
## die Pfütze: flache Scheiben um die Füße, die wachsen, liegen bleiben und wieder schrumpfen.
func _build_tears() -> Mesh:
	emitting = false
	position = (EYES[0] + EYES[1]) / 2.0
	emission_shape = EMISSION_SHAPE_DIRECTED_POINTS
	emission_points = PackedVector3Array([EYES[0] - position, EYES[1] - position])
	emission_normals = PackedVector3Array([TEARS_RUB_DIR.normalized(), (TEARS_RUB_DIR * Vector3(-1, 1, 1)).normalized()])
	amount = 72
	lifetime = 0.88 # so lange fliegen die Bögen ungefähr bis zum Boden
	direction = Vector3(0, 0, 1) # entlang der Normalen
	spread = 24.0
	initial_velocity_min = 0.4
	initial_velocity_max = 1.0
	gravity = Vector3(0, -TEARS_GRAVITY, 0)
	color = TEARS_COLOR
	var puddle := _child_particles(-position + Vector3(0, 0.012, 0), TEARS_COLOR.darkened(0.12))
	puddle.amount = 9
	puddle.lifetime = 2.6
	puddle.direction = Vector3.ZERO
	puddle.spread = 0.0
	puddle.initial_velocity_min = 0.0
	puddle.initial_velocity_max = 0.0
	puddle.gravity = Vector3.ZERO
	puddle.emission_shape = EMISSION_SHAPE_BOX
	puddle.emission_box_extents = Vector3(0.28, 0.0, 0.2)
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.1))
	grow.add_point(Vector2(0.35, 1.0))
	grow.add_point(Vector2(0.8, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	puddle.scale_amount_curve = grow
	puddle.mesh = _disc(0.28)
	var drop := _drop(0.035)
	drop.height = 0.09
	return drop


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
	emitting = false # schaltet _update_pee ein (nicht im Sitzen)
	var speed := PEE_VELOCITY.length()
	var yellow := PEE_COLOR
	position = PEE_START
	amount = 90
	direction = PEE_VELOCITY / speed
	spread = 2.5
	initial_velocity_min = speed * 0.97
	initial_velocity_max = speed
	gravity = Vector3(0, -PEE_GRAVITY, 0)
	color = yellow
	lifetime = pee_flight()
	var land := Vector3(0, -PEE_START.y, PEE_VELOCITY.z * lifetime)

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
	puddle.mesh = _disc(0.16)
	return _drop(0.03)


## Flugzeit des Strahls bis zum Boden: y0 + vy*t - g/2*t² = 0
static func pee_flight() -> float:
	var vy := PEE_VELOCITY.y
	return (vy + sqrt(vy * vy + 2.0 * PEE_GRAVITY * PEE_START.y)) / PEE_GRAVITY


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
	position = EmotePiano.NOTES_AT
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
	emission_box_extents = EmotePiano.NOTES_BOX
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
	p.emitting = false # sonst liegen Spritzer und Pfütze schon da, bevor der Strahl ankommt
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


## Flache Scheibe für eine Pfütze
func _disc(radius: float) -> CylinderMesh:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.01
	disc.radial_segments = 12
	disc.rings = 1
	return disc


## Wird das Emote vorher abgebrochen (fade_out) oder sitzt die Figur, gibt es weder Sound noch Haufen.
func _poop_sound() -> void:
	if emitting and get_parent() is Node3D and not is_sitting(get_parent()):
		EmoteHeap.play_sound(get_parent())


## Unter die Figur, dorthin, wo sie hockt (EmoteHeap.spot_under).
func _poop_drop() -> void:
	var figure := get_parent() as Node3D
	if not emitting or figure == null or not figure.is_inside_tree() or is_sitting(figure):
		return
	EmoteHeap.drop_under(figure, figure.get_instance_id())


## Keine neuen Teilchen mehr; verschwindet, wenn die letzten weg sind.
func fade_out() -> void:
	_fading = true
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
	if _rotor:
		_rotor.clear()
		_rotor = null
	if _head_spin:
		_head_spin.clear()
		_head_spin = null
	_stop_sound()
	for child in get_children():
		if child is CPUParticles3D:
			child.emitting = false
	if get_child_count() > 0:
		get_tree().create_timer(2.7).timeout.connect(queue_free)
		return
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
