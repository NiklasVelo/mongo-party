extends RefCounted
## Emote „Rauchen“ (effect "cigarette"): Zigarette in der rechten Hand, Feuerzeug mit kleiner
## Flamme in der linken, drei Züge mit aufglühender Glut, Rauch aus dem Mund, dann fliegt die
## Kippe auf den Boden (emote_butt.gd). Nur Optik, keine Kollision, keine Spielwirkung.
## Jeder Rechner spielt das selbst ab (das Emote kommt schon übers Netz), also ohne eigene Nachricht.
## Zeiten passen zu den Haltepunkten in assets/emotes/rauchen.json (Dauer 5 s): beide ändern.
## Materialien: nur Varianten aus shader_warmup.gd (beleuchtet ohne Extras, unshaded, unshaded mit
## Vertex-Farbe), zur Laufzeit ändern sich nur Farben.

const LIGHTER_SOUND := preload("res://assets/sounds/feuerzeug.wav")

## Zeitplan in Sekunden ab Start des Emotes
const LIGHT_AT := 0.3 ## Hände am Gesicht: Reibrad, Funken, Flamme
const FLAME_END := 0.9
const LIT_AT := 0.55 ## ab hier glimmt die Zigarette
## Drei Züge (der erste beim Anzünden; die Glut glüht hell auf) und dreimal Ausatmen (Rauch aus
## dem Mund), je [von, bis]
const PUFFS: Array[Vector2] = [Vector2(0.55, 1.0), Vector2(1.8, 2.2), Vector2(3.0, 3.35)]
const EXHALES: Array[Vector2] = [Vector2(1.2, 1.6), Vector2(2.4, 2.8), Vector2(3.55, 3.95)]
## Die Hand schnippt die Kippe nach vorn weg
const THROW_AT := 3.95

## Hand am Ende des Arms (Arm 0,6 m lang, siehe character.tscn)
const HAND := Vector3(0, -0.6, 0)
## Mund in Figur-Koordinaten (Kopf 1,62 m, Vorderseite 0,24 m vor der Mitte)
const MOUTH := Vector3(0, 1.5, -0.27)
## Lage in der Faust (Arm-Koordinaten, Mitte und Drehung): Bei den Zügen liegt der Filter an
## den Lippen und die Glut zeigt nach vorn (aus der Haltung in rauchen.json ausgerechnet, prüft
## tools/emote_rauchen_test.gd).
const HOLD_AT := Vector3(-0.136, -0.509, -0.058)
const HOLD := Vector3(-0.995, -2.369, 0.0)
## Feuerzeug in der linken Faust: ragt nach innen heraus, die Flamme steht beim Anzünden an der Glut
const LIGHTER_AT := Vector3(0.14, -0.609, 0.0)
const LIGHTER_TURN := Vector3(0.0, 0.0, 1.301)
const CIG_LENGTH := 0.2
const CIG_RADIUS := 0.022
const EMBER_DIM := Color(1.1, 0.32, 0.06)
const EMBER_HOT := Color(3.2, 1.1, 0.25)

static var _paper: StandardMaterial3D
static var _filter: StandardMaterial3D
static var _plastic: StandardMaterial3D
static var _metal: StandardMaterial3D

var cigarette: Node3D
var ember_material: StandardMaterial3D
var lighter: Node3D
var flame: CPUParticles3D
var sparks: CPUParticles3D
var tip_smoke: CPUParticles3D
var thrown := false
var _figure: Node3D
var _exhale: CPUParticles3D
var _time := 0.0
var _sound_done := false


## figure: die Spielfigur (Character), exhale: der Rauch aus dem Mund (das Effekt-Teilchen selbst).
func setup(figure: Node3D, exhale: CPUParticles3D, particle_material: Material) -> void:
	_figure = figure
	_exhale = exhale
	_make_materials()
	var arm_r := figure.get_node_or_null("Model/ArmR") as Node3D
	var arm_l := figure.get_node_or_null("Model/ArmL") as Node3D
	if arm_r == null or arm_l == null:
		return
	cigarette = build_cigarette(particle_material)
	ember_material = (cigarette.get_node("Glut") as MeshInstance3D).material_override
	tip_smoke = cigarette.get_node("Rauch")
	cigarette.rotation = HOLD
	cigarette.position = HOLD_AT
	cigarette.visible = true
	arm_r.add_child(cigarette)

	lighter = Node3D.new()
	lighter.name = "Feuerzeug"
	lighter.position = LIGHTER_AT
	lighter.rotation = LIGHTER_TURN
	_add_box(lighter, Vector3(0.075, 0.12, 0.045), Vector3.ZERO, _plastic)
	_add_box(lighter, Vector3(0.06, 0.03, 0.04), Vector3(0, -0.075, 0), _metal)
	flame = _particles(particle_material, Vector3(0, -0.1, 0), Color(1.6, 0.85, 0.25))
	flame.name = "Flamme"
	flame.amount = 14
	flame.lifetime = 0.2
	flame.initial_velocity_min = 0.05
	flame.initial_velocity_max = 0.15
	flame.spread = 20.0
	flame.gravity = Vector3(0, 2.6, 0)
	var flame_ramp := Gradient.new()
	flame_ramp.colors = PackedColorArray([Color(2.4, 2.0, 0.9), Color(1.8, 0.6, 0.1)])
	flame.color_ramp = flame_ramp
	flame.scale_amount_curve = _curve(1.0, 0.2)
	flame.mesh = _sphere(0.028, particle_material)
	lighter.add_child(flame)
	sparks = _particles(particle_material, Vector3(0, -0.09, 0), Color(2.0, 1.5, 0.5))
	sparks.name = "Funken"
	sparks.amount = 10
	sparks.lifetime = 0.3
	sparks.explosiveness = 0.8
	sparks.spread = 70.0
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.4
	sparks.gravity = Vector3(0, -6, 0)
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.012
	spark.surface_set_material(0, particle_material)
	sparks.mesh = spark
	lighter.add_child(sparks)
	lighter.visible = false
	arm_l.add_child(lighter)


## Eine Zigarette: Papier, Filter und Glut (eigenes Material, nur die Farbe ändert sich), dazu
## ein dünner Rauchfaden von der Glut. Achse Z, Filter bei +Z. Auch für die Kippe am Boden.
static func build_cigarette(particle_material: Material, length := CIG_LENGTH) -> Node3D:
	_make_materials()
	var root := Node3D.new()
	root.name = "Zigarette"
	var paper_len := length * 0.72
	var filter_len := length * 0.28
	_add_rod(root, paper_len, -length * 0.5 + paper_len * 0.5, _paper)
	_add_rod(root, filter_len, length * 0.5 - filter_len * 0.5, _filter)
	var ember := MeshInstance3D.new()
	ember.name = "Glut"
	var tip := CylinderMesh.new()
	tip.top_radius = CIG_RADIUS * 1.02
	tip.bottom_radius = CIG_RADIUS * 1.02
	tip.height = 0.018
	tip.radial_segments = 8
	tip.rings = 1
	ember.mesh = tip
	ember.rotation.x = PI / 2
	ember.position = Vector3(0, 0, -length * 0.5 - 0.006)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.42, 0.4) # Asche, noch nicht angezündet
	ember.material_override = mat
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ember)
	var smoke := _particles(particle_material, Vector3(0, 0, -length * 0.5 - 0.02), Color(0.78, 0.78, 0.8))
	smoke.name = "Rauch"
	smoke.amount = 10
	smoke.lifetime = 1.4
	smoke.initial_velocity_min = 0.02
	smoke.initial_velocity_max = 0.06
	smoke.spread = 30.0
	smoke.gravity = Vector3(0, 0.35, 0)
	smoke.damping_min = 0.1
	smoke.damping_max = 0.2
	smoke.scale_amount_curve = _curve(0.35, 1.0, 0.0)
	smoke.mesh = _sphere(0.025, particle_material)
	root.add_child(smoke)
	return root


## Läuft jedes Bild, t = Sekunden seit Start des Emotes.
func update(t: float) -> void:
	_time = t
	if cigarette == null:
		return
	var lighting := t >= LIGHT_AT and t < FLAME_END
	lighter.visible = t >= LIGHT_AT - 0.15 and t < FLAME_END + 0.1
	flame.emitting = lighting and t >= LIGHT_AT + 0.08
	sparks.emitting = t >= LIGHT_AT and t < LIGHT_AT + 0.1
	if lighting and not _sound_done:
		_sound_done = true
		_play_sound()
	var lit := t >= LIT_AT
	tip_smoke.emitting = lit and not thrown
	if lit:
		ember_material.albedo_color = EMBER_DIM.lerp(EMBER_HOT, puff_strength(t))
	_exhale.emitting = is_exhaling(t)
	if not thrown and t >= THROW_AT:
		_throw()


## 0 (glimmt) bis 1 (Zug, hell): weich an und aus.
static func puff_strength(t: float) -> float:
	for p in PUFFS:
		if t >= p.x and t <= p.y:
			var k := (t - p.x) / maxf(0.01, p.y - p.x)
			return sin(k * PI)
	return 0.0


static func is_exhaling(t: float) -> bool:
	for e in EXHALES:
		if t >= e.x and t < e.y:
			return true
	return false


## Kippe aus der Hand in die Welt: fliegt im Bogen nach vorn und bleibt liegen.
func _throw() -> void:
	thrown = true
	var from := cigarette.global_transform
	cigarette.queue_free()
	cigarette = null
	var yaw := _figure.global_rotation.y
	var forward := Basis(Vector3.UP, yaw) * Vector3(0.15, 0, -1).normalized()
	var velocity := forward * 2.4 + Vector3.UP * 1.6
	# per load: emote_butt.gd lädt dieses Skript selbst vor
	(load("res://core/emotes/emote_butt.gd") as GDScript).drop(_figure, from, velocity, _figure.get_instance_id())


## Emote vorbei oder abgebrochen: Zigarette und Feuerzeug weg (die geworfene Kippe bleibt liegen).
func clear() -> void:
	if is_instance_valid(cigarette):
		cigarette.queue_free()
	if is_instance_valid(lighter):
		lighter.queue_free()
	cigarette = null
	lighter = null


func _play_sound() -> void:
	if _figure == null or not _figure.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = LIGHTER_SOUND
	player.bus = &"Effekte"
	player.unit_size = 6.0
	player.max_db = 0.0
	player.volume_db = -3.0
	player.pitch_scale = randf_range(0.95, 1.05)
	player.finished.connect(player.queue_free)
	_figure.add_child(player)
	player.position = MOUTH
	player.play()


static func _make_materials() -> void:
	if _paper != null:
		return
	_paper = StandardMaterial3D.new()
	_paper.albedo_color = Color(0.95, 0.94, 0.9)
	_paper.roughness = 0.9
	_filter = StandardMaterial3D.new()
	_filter.albedo_color = Color(0.85, 0.5, 0.2)
	_filter.roughness = 0.8
	_plastic = StandardMaterial3D.new()
	_plastic.albedo_color = Color(0.85, 0.12, 0.1)
	_plastic.roughness = 0.35
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.75, 0.75, 0.78)
	_metal.metallic = 0.8
	_metal.roughness = 0.3


static func _add_rod(parent: Node3D, length: float, z: float, mat: Material) -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = CIG_RADIUS
	rod.bottom_radius = CIG_RADIUS
	rod.height = length
	rod.radial_segments = 8
	rod.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = rod
	mi.material_override = mat
	mi.rotation.x = PI / 2
	mi.position.z = z
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


## Teilchen in Weltkoordinaten (Rauch bleibt hinter der bewegten Hand zurück). Stehen still, bis
## update() sie einschaltet: CPUParticles3D.new() steht auf emitting = true (AGENTS.md).
static func _particles(particle_material: Material, pos: Vector3, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.position = pos
	p.color = tint
	p.direction = Vector3.UP
	if particle_material == null:
		p.mesh = BoxMesh.new()
	return p


static func _sphere(radius: float, mat: Material) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 6
	s.rings = 3
	s.surface_set_material(0, mat)
	return s


## Größe über die Lebenszeit: start -> mid (-> end, falls angegeben)
static func _curve(start: float, mid: float, end := -1.0) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, start))
	if end < 0.0:
		c.add_point(Vector2(1.0, mid))
	else:
		c.add_point(Vector2(0.6, mid))
		c.add_point(Vector2(1.0, end))
	return c
