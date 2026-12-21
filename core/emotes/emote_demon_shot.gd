extends RefCounted
## Emote „Demon Shot“ (effect "demon_shot"): ein Shotglas mit glühend rotem Inhalt in der rechten Hand.
## Anstoßen (Glas hoch, rote Funken), an den Mund, in zwei Schlucken leeren, Glas weg, dann spuckt die
## Figur eine rote Stichflamme. Nur Optik, keine Kollision, keine Spielwirkung. Jeder Rechner spielt das
## selbst ab (das Emote kommt schon übers Netz), also ohne eigene Nachricht.
## Zeiten passen zu den Haltepunkten in assets/emotes/demon_shot.json (Dauer 3,6 s) und zum Ton
## demon_shot (tools/sounds_erzeugen.py): alle drei zusammen ändern.
## Materialien: nur Varianten aus shader_warmup.gd (beleuchtet ohne Extras, unshaded, unshaded mit
## Vertex-Farbe), zur Laufzeit ändern sich nur Werte (Größe des Inhalts, Sichtbarkeit).

const SOUND := preload("res://assets/sounds/demon_shot.wav")

## Zeitplan in Sekunden ab Start des Emotes
const TOAST_AT := 0.85 ## Glas oben: Ping und ein Funkenregen
const DRINK_FROM := 1.4 ## am Mund: der Inhalt wird weniger
const DRINK_TO := 1.75
const SLAM_AT := 1.9 ## Glas weg
const FIRE_FROM := 1.95 ## Stichflamme aus dem Mund
const FIRE_TO := 2.45
## Glas zum Mund gekippt (Grad, um die Querachse der Figur), solange getrunken wird
const DRINK_TILT := 75.0

## Hand am Ende des Arms (Arm 0,6 m lang, siehe character.tscn)
const HAND := Vector3(0, -0.6, 0)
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
	glass.position = HAND + Vector3(0, -0.02, 0)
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
	_keep_upright(0.0)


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
		clear()
		return
	if not _toasted and t >= TOAST_AT:
		_toasted = true
		sparks.restart() # one_shot: einmal sprühen
	var tilt := 0.0
	if t >= DRINK_FROM - 0.15 and t < SLAM_AT:
		tilt = deg_to_rad(DRINK_TILT) * smoothstep(DRINK_FROM - 0.15, DRINK_FROM + 0.05, t)
	_keep_upright(tilt)
	liquid.scale.y = maxf(0.02, 1.0 - drunk(t))
	liquid.position.y = GLASS_HEIGHT * (0.075 - 0.325 * (1.0 - liquid.scale.y))


## 0 (voll) bis 1 (leer).
static func drunk(t: float) -> float:
	return smoothstep(DRINK_FROM, DRINK_TO, t)


## Das Glas steht in der Welt aufrecht (nur zum Trinken zum Mund gekippt), egal wie der Arm steht.
func _keep_upright(tilt: float) -> void:
	if not glass.is_inside_tree():
		return
	var yaw := _figure.global_basis.get_euler().y
	glass.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)


## Emote vorbei oder abgebrochen: Glas weg.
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
