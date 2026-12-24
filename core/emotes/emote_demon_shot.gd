extends RefCounted
## Emote „Demon Shot“ (effect "demon_shot"): ein Shotglas mit glühend rotem Inhalt in der rechten Hand.
## Anstoßen (Glas hoch, rote Funken), an den Mund, in zwei Schlucken leeren, Glas wegwerfen (emote_glass.gd), dann
## spuckt die Figur eine rote Stichflamme. Nur Optik, keine Kollision, keine Spielwirkung. Jeder Rechner spielt das
## selbst ab (das Emote kommt schon übers Netz), also ohne eigene Nachricht.
## Zeiten passen zu den Haltepunkten in assets/emotes/demon_shot.json (Dauer 3,6 s) und zum Ton
## demon_shot (tools/sounds_erzeugen.py): alle drei zusammen ändern.
## Materialien: nur Varianten aus shader_warmup.gd (beleuchtet ohne Extras, unshaded, unshaded mit
## Vertex-Farbe), zur Laufzeit ändern sich nur Werte (Größe des Inhalts, Sichtbarkeit).

const SOUND := preload("res://assets/sounds/demon_shot.wav")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteGlass := preload("res://core/emotes/emote_glass.gd")

## Zeitplan in Sekunden ab Start des Emotes
const GROW_TIME := 0.18 ## so lange wächst das Glas in der Hand auf
const TOAST_AT := 0.85 ## Glas oben: Ping und ein Funkenregen
const DRINK_FROM := 1.4 ## am Mund: der Inhalt wird weniger
const DRINK_TO := 1.75
const SLAM_AT := 1.9 ## die Hand schleudert das leere Glas weg
const FIRE_FROM := 1.95 ## Stichflamme aus dem Mund
const FIRE_TO := 2.45
## Glas zum Mund gekippt (Grad, um die Querachse der Figur), solange getrunken wird
const DRINK_TILT := 75.0
## Ansetzen: So lange vor bis nach DRINK_FROM wandert das Glas von der Faust an die Lippen und kippt
const LIPS_BEFORE := 0.15
const LIPS_AFTER := 0.05
## Glasmitte vor den Lippen (Figur-Koordinaten), gekippt liegt der Rand dann auf der Unterlippe
const AT_LIPS := Vector3(0, 0, -0.085)
## Wurf nach rechts zur Seite (Figur-Koordinaten, m/s)
const TOSS := Vector3(2.2, 2.3, -0.5)

## Hand am Ende des Arms (Arm 0,6 m lang, siehe character.tscn)
const HAND := Vector3(0, -0.6, 0)
const IN_HAND := Vector3(0, -0.62, 0)
## Mund in Figur-Koordinaten (Kopf 1,62 m, Vorderseite 0,24 m vor der Mitte)
const MOUTH := Vector3(0, 1.5, -0.27)
const GLASS_RADIUS := 0.075
const GLASS_HEIGHT := 0.16
## Glühendes Rot (Farbe > 1 leuchtet über das Glow aus VisualStyle)
const LIQUID := Color(2.4, 0.12, 0.1)
const FIRE_HOT := Color(2.6, 0.55, 0.25)
const FIRE_RED := Color(2.0, 0.08, 0.06)

static var _glass_mat: StandardMaterial3D
static var _liquid_mat: StandardMaterial3D

var glass: Node3D
## Das geworfene Glas in der Welt (überlebt das Emote um einen Augenblick)
var tossed: Node3D
var liquid: MeshInstance3D
var sparks: CPUParticles3D
var _figure: Node3D
var _fire: CPUParticles3D
var _sound_done := false
var _toasted := false


## figure: die Spielfigur (Character), fire: die Stichflamme (das Effekt-Teilchen selbst).
func setup(figure: Node3D, fire: CPUParticles3D, particle_material: Material) -> void:
	_figure = figure
	_fire = fire
	_make_materials()
	var arm_r := figure.get_node_or_null("Model/ArmR") as Node3D
	if arm_r == null:
		return
	glass = build_glass()
	liquid = glass.get_node("Inhalt")
	glass.position = IN_HAND
	arm_r.add_child(glass)
	sparks = CPUParticles3D.new()
	sparks.emitting = false # sonst pufft es am Ursprung (AGENTS.md)
	sparks.name = "Funken"
	sparks.local_coords = false
	sparks.position = Vector3(0, GLASS_HEIGHT * 0.5, 0)
	sparks.one_shot = true
	sparks.amount = 16
	sparks.lifetime = 0.5
	sparks.explosiveness = 0.7
	sparks.direction = Vector3.UP
	sparks.spread = 60.0
	sparks.initial_velocity_min = 0.5
	sparks.initial_velocity_max = 1.3
	sparks.gravity = Vector3(0, -3, 0)
	sparks.color = Color(2.2, 0.3, 0.2)
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.016
	spark.surface_set_material(0, particle_material)
	sparks.mesh = spark
	glass.add_child(sparks)
	_hold(0.0, 0.0)


## Shotglas: dicker Boden, glühender Inhalt, dünner Rand oben. Achse Y, Boden bei -GLASS_HEIGHT/2.
static func build_glass() -> Node3D:
	_make_materials()
	var root := Node3D.new()
	root.name = "Shotglas"
	var base := CylinderMesh.new()
	base.top_radius = GLASS_RADIUS * 0.92
	base.bottom_radius = GLASS_RADIUS * 0.8
	base.height = GLASS_HEIGHT * 0.25
	base.radial_segments = 10
	base.rings = 1
	_add(root, base, Vector3(0, -GLASS_HEIGHT * 0.375, 0), _glass_mat, "Boden")
	var drink := CylinderMesh.new()
	drink.top_radius = GLASS_RADIUS * 0.97
	drink.bottom_radius = GLASS_RADIUS * 0.9
	drink.height = GLASS_HEIGHT * 0.65
	drink.radial_segments = 10
	drink.rings = 1
	_add(root, drink, Vector3(0, GLASS_HEIGHT * 0.075, 0), _liquid_mat, "Inhalt")
	var rim := TorusMesh.new()
	rim.inner_radius = GLASS_RADIUS * 0.95
	rim.outer_radius = GLASS_RADIUS * 1.12
	rim.rings = 12
	rim.ring_segments = 4
	_add(root, rim, Vector3(0, GLASS_HEIGHT * 0.45, 0), _glass_mat, "Rand")
	for i in 4: # dünne Kanten, damit es nach Glas aussieht und nicht nach einem roten Klotz
		var edge := BoxMesh.new()
		edge.size = Vector3(0.008, GLASS_HEIGHT * 0.9, 0.008)
		var angle := TAU * i / 4.0 + PI / 4.0
		_add(root, edge, Vector3(cos(angle), 0, sin(angle)) * GLASS_RADIUS * 1.02, _glass_mat, "Kante%d" % i)
	return root


## Läuft jedes Bild, t = Sekunden seit Start des Emotes.
func update(t: float) -> void:
	if not _sound_done:
		_sound_done = true
		_play_sound()
	_fire.emitting = t >= FIRE_FROM and t < FIRE_TO
	if glass == null:
		return
	if t >= SLAM_AT:
		_toss()
		return
	if not _toasted and t >= TOAST_AT:
		_toasted = true
		sparks.restart() # one_shot: einmal sprühen
	_hold(smoothstep(0.0, GROW_TIME, t), smoothstep(DRINK_FROM - LIPS_BEFORE, DRINK_FROM + LIPS_AFTER, t)
			* (1.0 - smoothstep(DRINK_TO, SLAM_AT, t)))
	liquid.scale.y = maxf(0.02, 1.0 - drunk(t))
	liquid.position.y = GLASS_HEIGHT * (0.075 - 0.325 * (1.0 - liquid.scale.y))


## 0 (voll) bis 1 (leer).
static func drunk(t: float) -> float:
	return smoothstep(DRINK_FROM, DRINK_TO, t)


## Das Glas steht in der Welt aufrecht, egal wie der Arm steht. sip 0 bis 1: von der Faust an die Lippen und zum Mund
## gekippt (die Faust kommt nicht ganz heran, ohne im Gesicht zu stecken, sie hält es dann seitlich).
func _hold(size: float, sip: float) -> void:
	if not glass.is_inside_tree():
		return
	var yaw := _figure.global_basis.get_euler().y
	glass.position = IN_HAND
	if sip > 0.0:
		var lips := _figure.global_transform * (EmoteEffect.on_head(_figure, MOUTH) + AT_LIPS)
		glass.global_position = glass.global_position.lerp(lips, sip)
	glass.global_basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(DRINK_TILT) * sip)).scaled(
			Vector3.ONE * maxf(size, 0.01))


## Leeres Glas aus der Hand in die Welt.
func _toss() -> void:
	liquid.visible = false
	tossed = EmoteGlass.toss(_figure, glass, Basis(Vector3.UP, _figure.global_rotation.y) * TOSS, GLASS_RADIUS)
	glass = null


## Emote vorbei oder abgebrochen: Glas weg (ein schon geworfenes fliegt weiter).
func clear() -> void:
	if is_instance_valid(glass):
		glass.queue_free()
	glass = null


func _play_sound() -> void:
	if _figure == null or not _figure.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = SOUND
	player.bus = &"Effekte"
	player.unit_size = 6.0
	player.max_db = 0.0
	player.volume_db = -3.0
	player.finished.connect(player.queue_free)
	_figure.add_child(player)
	player.position = MOUTH
	player.play()


static func _make_materials() -> void:
	if _glass_mat != null:
		return
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.78, 0.84, 0.9)
	_glass_mat.roughness = 0.15
	_liquid_mat = StandardMaterial3D.new()
	_liquid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_liquid_mat.albedo_color = LIQUID


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
