extends RefCounted
## Effekte eines Emotes als feste Formen für Vorschaubilder (ui/cosmetic_thumbs.gd): Dort steht die Figur still,
## Teilchen laufen nicht. Ohne sie sähe Rauchen nach Herumstehen aus und Demon Shot nach Winken.
## Zeiten, Orte und Farben kommen aus den echten Effekten. Materialien: unshaded wie dort.

const Emote := preload("res://core/emotes/emote.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")
const EmoteDemonShot := preload("res://core/emotes/emote_demon_shot.gd")
const EmoteFlare := preload("res://core/emotes/emote_flare.gd")
const EmoteJuggle := preload("res://core/emotes/emote_juggle.gd")
const EmoteHead := preload("res://core/emotes/emote_head.gd")
const EmoteRotor := preload("res://core/emotes/emote_rotor.gd")
const EmotePiano := preload("res://core/emotes/emote_piano.gd")
const HandText := preload("res://core/emotes/hand_text.gd")
const EmoteHeap := preload("res://core/emotes/emote_heap.gd")

const CONFETTI: Array[Color] = [Color(1, 0.3, 0.4), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.5),
	Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 1.0)]
## Im Vorschaubild liegt der Haufen neben der Figur, unter ihr sähe man ihn nicht
const HEAP_AT := Vector3(-0.78, 0, -0.25)


## Hängt an figure (steht schon in der Haltung von emote nach time Sekunden), was zu diesem Augenblick gehört.
static func add_to(figure: Node3D, emote: Emote, time: float) -> void:
	_hand_text(figure, "ArmL", emote.hand_text_l)
	_hand_text(figure, "ArmR", emote.hand_text_r)
	var arm_r := figure.get_node("Model/ArmR") as Node3D
	match emote.effect:
		"tears":
			_tears(figure)
		"confetti":
			_confetti(figure)
		"pee":
			_pee(figure)
		"poop":
			_heap(figure)
		"cigarette":
			_smoke(figure, arm_r)
		"demon_shot":
			_shot(figure, arm_r)
		"flare": # brennende Fackel in der Hand
			arm_r.add_child(EmoteFlare.build_flare(true))
		"piano":
			figure.add_child(EmotePiano.build_ready())
		"head_spin": # Hals, Finger und Schwunglinien
			EmoteHead.place(figure, emote, time, EmoteHead.build(figure))
		"rotor":
			_wind(figure)
		"juggle": # die Bälle in der Luft
			figure.get_node("Model").add_child(EmoteJuggle.build_balls(emote, time))


## Zahl über der Hand wie Character._add_hand_label, aber in fester Größe (die Kamera hier ist orthogonal).
static func _hand_text(figure: Node3D, arm: String, text: String) -> void:
	if text == "":
		return
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.outline_size = 18
	label.pixel_size = 0.0075
	label.modulate = Color(1.0, 0.9, 0.35)
	figure.get_node("Model/" + arm).add_child(label)
	label.position = Vector3(0, -0.85, 0)
	label.scale = Vector3.ONE * HandText.size_at(label.get_parent())


static func _tears(figure: Node3D) -> void:
	for eye in 2:
		var from := EmoteEffect.on_head(figure, EmoteEffect.EYES[eye])
		var side := -1.0 if eye == 0 else 1.0
		var speed := EmoteEffect.TEARS_ARC_DIR.normalized() * Vector3(-side, 1, 1) * EmoteEffect.TEARS_ARC_SPEED
		for i in 15:
			var t := 0.03 + i * 0.055
			var at := from + speed * t + Vector3(0, -0.5 * EmoteEffect.TEARS_GRAVITY, 0) * t * t
			_ball(figure, at, 0.045, EmoteEffect.TEARS_COLOR).scale.y = 1.4


static func _confetti(figure: Node3D) -> void:
	var from := EmoteEffect.on_head(figure, EmoteEffect.HEAD_HOME) + Vector3(0, EmoteEffect.CONFETTI_ABOVE - 0.1, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 # jedes Mal dasselbe Bild
	for i in 26:
		var piece := BoxMesh.new()
		piece.size = Vector3(0.12, 0.02, 0.08)
		var angle := TAU * i / 26.0
		var out := rng.randf_range(0.25, 0.95)
		var node := _add(figure, piece, from + Vector3(cos(angle) * out, rng.randf_range(-0.35, 0.3), sin(angle) * out * 0.5),
				CONFETTI[i % CONFETTI.size()])
		node.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)


## Strahl im Bogen und die Pfütze, wo er landet.
static func _pee(figure: Node3D) -> void:
	var flight := EmoteEffect.pee_flight()
	for i in 24:
		var t := flight * i / 23.0
		_ball(figure, _pee_point(t), 0.035, EmoteEffect.PEE_COLOR)
	var puddle := CylinderMesh.new()
	puddle.top_radius = 0.24
	puddle.bottom_radius = 0.24
	puddle.height = 0.012
	_add(figure, puddle, _pee_point(flight) + Vector3(0, 0.01, 0), EmoteEffect.PEE_COLOR.darkened(0.1))


static func _pee_point(t: float) -> Vector3:
	return EmoteEffect.PEE_START + EmoteEffect.PEE_VELOCITY * t + Vector3(0, -0.5 * EmoteEffect.PEE_GRAVITY, 0) * t * t


static func _heap(figure: Node3D) -> void:
	var heap: Node3D = EmoteHeap.new()
	figure.add_child(heap)
	heap.position = HEAP_AT
	for particles: Node3D in heap.find_children("*", "CPUParticles3D", true, false):
		particles.visible = false # laufen hier nicht
	for at: Vector3 in [Vector3(-0.2, 0.5, 0), Vector3(0.17, 0.58, 0), Vector3(0.02, 0.7, 0)]:
		_ball(figure, HEAP_AT + at, 0.022, Color(0.05, 0.05, 0.05))


## Glimmende Zigarette in der Hand, Rauchfaden von der Glut und ausgeatmeter Rauch vor dem Mund (zur Seite, sonst
## verdeckt er von vorn die Augen).
static func _smoke(figure: Node3D, arm: Node3D) -> void:
	var cigarette := EmoteCigarette.build_cigarette(null)
	arm.add_child(cigarette)
	cigarette.position = EmoteCigarette.HOLD_AT
	cigarette.rotation = EmoteCigarette.HOLD
	(cigarette.get_node("Rauch") as Node3D).visible = false
	((cigarette.get_node("Glut") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color \
			= EmoteCigarette.EMBER_HOT
	var to_figure := (figure.get_node("Model") as Node3D).transform * arm.transform * cigarette.transform
	var tip := to_figure * Vector3(0, 0, -EmoteCigarette.CIG_LENGTH * 0.5)
	for i in 5:
		_ball(figure, tip + Vector3(0.03 * sin(i * 1.7), 0.07 + 0.09 * i, 0), 0.018 + 0.008 * i, Color(0.78, 0.78, 0.8))
	var mouth := EmoteEffect.on_head(figure, EmoteCigarette.MOUTH)
	for i in 7:
		var f := (i + 1) / 7.0
		_ball(figure, mouth + Vector3(0.95 * f, 0.16 * f + 0.06 * cos(i * 1.9), -0.3 - 0.3 * f), 0.03 + 0.07 * f,
				Color(0.9, 0.9, 0.92).lerp(Color(0.62, 0.63, 0.66), f))


## Shotglas in der erhobenen Hand mit Funken; die Stichflamme gehört schon zum nächsten Augenblick.
static func _shot(figure: Node3D, arm: Node3D) -> void:
	var glass := EmoteDemonShot.build_glass()
	figure.add_child(glass)
	glass.position = (figure.get_node("Model") as Node3D).transform * arm.transform * (EmoteDemonShot.HAND + Vector3(0, -0.06, 0))
	glass.scale = Vector3.ONE * 1.5 # im kleinen Bild sonst kaum zu sehen
	for i in 9:
		var angle := PI * (0.08 + 0.84 * i / 8.0)
		var at := glass.position + Vector3(cos(angle), sin(angle), 0) * (0.24 + 0.08 * (i % 2)) + Vector3(0, 0.06, 0)
		_ball(figure, at, 0.02, EmoteDemonShot.FIRE_RED)


## Luftringe am Boden und weggeblasener Staub unter der schwebenden Figur
static func _wind(figure: Node3D) -> void:
	for size: float in [0.45, 0.7]:
		_add(figure, EmoteRotor.ring_mesh(), Vector3(0, 0.03, 0), Color(0.86, 0.9, 0.95)).scale = Vector3.ONE * size
	for i in 14:
		var angle := TAU * (i + 0.3) / 14.0
		var out := 0.72 + 0.14 * (i % 3)
		_ball(figure, Vector3(cos(angle) * out, 0.08, sin(angle) * out), 0.05 + 0.02 * (i % 2), Color(0.8, 0.78, 0.73))


static func _ball(parent: Node3D, at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 10
	ball.rings = 5
	return _add(parent, ball, at, color)


static func _add(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
