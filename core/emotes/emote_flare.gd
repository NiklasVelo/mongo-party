extends RefCounted
## Emote „Bengalo“ (effect "flare"): eine Leuchtfackel in der rechten Hand. Die linke Hand reißt die
## Kappe ab, die Fackel zündet mit einem Funkenstoß, dann brennt sie grell rot (Licht, Funkenregen,
## roter Rauch), während die Figur sie wie ein Ultra in der Kurve über dem Kopf hin und her schwenkt.
## Kurz vor Schluss geht sie aus. Nur Optik, keine Kollision, keine Spielwirkung. Jeder Rechner spielt
## das selbst ab (das Emote kommt schon übers Netz), also ohne eigene Nachricht.
## Zeiten passen zu den Haltepunkten in assets/emotes/bengalo.json (Dauer 5 s) und zum Ton bengalo
## (tools/sounds_erzeugen.py): alle drei zusammen ändern.
## Materialien: nur Varianten aus shader_warmup.gd (beleuchtet ohne Extras, unshaded, unshaded mit
## Vertex-Farbe), zur Laufzeit ändern sich nur Werte (Größe, Sichtbarkeit, Lichtstärke).

const SOUND := preload("res://assets/sounds/bengalo.wav")

## Zeitplan in Sekunden ab Start des Emotes
const IGNITE_AT := 0.9 ## linke Hand reißt die Kappe ab: Funkenstoß, ab jetzt brennt es
const OUT_AT := 4.6 ## ausgebrannt: kein Licht, keine Funken, kein Rauch mehr

## Hand am Ende des Arms (Arm 0,6 m lang, siehe character.tscn). Die Fackel verlängert den Arm:
## Sie zeigt wie der Arm von der Schulter weg (-Y im Arm), über dem Kopf also nach oben.
const HAND := Vector3(0, -0.6, 0)
const STICK_FROM := -0.5 ## Griff steckt in der Faust
const STICK_TO := -0.88
const RADIUS := 0.03
## Brennende Spitze in Arm-Koordinaten
const TIP := Vector3(0, -0.92, 0)
## Grelles Rot (Farbe > 1 leuchtet über das Glow aus VisualStyle)
const FLAME := Color(3.2, 0.45, 0.3)
const LIGHT_COLOR := Color(1.0, 0.16, 0.1)
const LIGHT_ENERGY := 3.0
const LIGHT_RANGE := 5.5

static var _paper_mat: StandardMaterial3D
static var _cap_mat: StandardMaterial3D
static var _flame_mat: StandardMaterial3D

var flare: Node3D
var flame: MeshInstance3D
var cap: MeshInstance3D
var light: OmniLight3D
var sparks: CPUParticles3D
var burst: CPUParticles3D
var _figure: Node3D
var _smoke: CPUParticles3D
var _sound_done := false
var _ignited := false


## figure: die Spielfigur (Character), smoke: der Rauch (das Effekt-Teilchen selbst).
func setup(figure: Node3D, smoke: CPUParticles3D, particle_material: Material) -> void:
	_figure = figure
	_smoke = smoke
	var arm_r := figure.get_node_or_null("Model/ArmR") as Node3D
	if arm_r == null:
		return
	flare = build_flare(false)
	flame = flare.get_node("Flamme")
	cap = flare.get_node("Kappe")
	arm_r.add_child(flare)
	light = OmniLight3D.new()
	light.name = "Licht"
	light.light_color = LIGHT_COLOR
	light.light_energy = 0.0
	light.omni_range = LIGHT_RANGE
	light.shadow_enabled = false
	light.position = TIP
	flare.add_child(light)
	sparks = _spark_emitter(particle_material, false)
	burst = _spark_emitter(particle_material, true)
	_place_smoke()


## Die Fackel allein: rote Papphülse, dunkle Kappe an der Spitze, Flamme (lit = brennt schon, für
## Vorschaubilder). In Arm-Koordinaten: Ursprung an der Schulter, Spitze bei TIP.
static func build_flare(lit: bool) -> Node3D:
	_make_materials()
	var root := Node3D.new()
	root.name = "Bengalo"
	var stick := CylinderMesh.new()
	stick.top_radius = RADIUS
	stick.bottom_radius = RADIUS
	stick.height = STICK_FROM - STICK_TO
	stick.radial_segments = 8
	stick.rings = 1
	_add(root, stick, Vector3(0, (STICK_FROM + STICK_TO) * 0.5, 0), _paper_mat, "Huelse")
	for i in 2: # zwei helle Ringe auf der Hülse, damit es nach Fackel aussieht und nicht nach einem Stab
		var band := CylinderMesh.new()
		band.top_radius = RADIUS * 1.08
		band.bottom_radius = RADIUS * 1.08
		band.height = 0.025
		band.radial_segments = 8
		band.rings = 1
		_add(root, band, Vector3(0, -0.66 - 0.1 * i, 0), _cap_mat, "Ring%d" % i)
	var top := CylinderMesh.new()
	top.top_radius = RADIUS * 0.9
	top.bottom_radius = RADIUS * 1.1
	top.height = 0.05
	top.radial_segments = 8
	top.rings = 1
	var cap_node := _add(root, top, Vector3(0, STICK_TO - 0.02, 0), _cap_mat, "Kappe")
	var core := SphereMesh.new()
	core.radius = 0.06
	core.height = 0.12
	core.radial_segments = 8
	core.rings = 4
	var flame_node := _add(root, core, TIP, _flame_mat, "Flamme")
	flame_node.scale = Vector3(1.0, 1.4, 1.0)
	cap_node.visible = not lit
	flame_node.visible = lit
	return root


## Läuft jedes Bild, t = Sekunden seit Start des Emotes.
func update(t: float) -> void:
	if not _sound_done:
		_sound_done = true
		_play_sound()
	var burning := burning_at(t)
	_smoke.emitting = burning
	if flare == null:
		return
	_place_smoke()
	if not _ignited and t >= IGNITE_AT:
		_ignited = true
		burst.restart() # one_shot: einmal sprühen
	sparks.emitting = burning
	flame.visible = burning
	cap.visible = t < IGNITE_AT
	if burning:
		# Flackern aus zwei Sinus (gleich auf allen Rechnern, ohne Zufall), am Anfang ein greller Blitz
		var flicker := 0.5 * sin(t * 37.0) + 0.5 * sin(t * 23.3 + 1.3)
		var flash := 1.0 + 1.5 * (1.0 - smoothstep(IGNITE_AT, IGNITE_AT + 0.35, t))
		light.light_energy = LIGHT_ENERGY * flash * (1.0 + 0.22 * flicker)
		var s := 1.0 + 0.18 * flicker
		flame.scale = Vector3(s, 1.4 * s, s)
	else:
		light.light_energy = 0.0


## Brennt die Fackel zum Zeitpunkt t?
static func burning_at(t: float) -> bool:
	return t >= IGNITE_AT and t < OUT_AT


## Der Rauch (Weltkoordinaten) quillt immer an der Spitze heraus, egal wie der Arm steht.
func _place_smoke() -> void:
	if flare.is_inside_tree() and _smoke.is_inside_tree():
		_smoke.global_position = flare.global_transform * TIP


## Emote vorbei oder abgebrochen: Fackel weg (mit Licht, Funken und Ton).
func clear() -> void:
	if is_instance_valid(flare):
		flare.queue_free()
	flare = null


## Funken an der Spitze, in Weltkoordinaten (ziehen beim Schwenken eine Spur). once = Zündstoß.
func _spark_emitter(particle_material: Material, once: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false # sonst pufft es am Ursprung (AGENTS.md)
	p.name = "Zuendung" if once else "Funken"
	p.local_coords = false
	p.position = TIP
	p.one_shot = once
	p.amount = 28 if once else 40
	p.lifetime = 0.5 if once else 0.4
	p.explosiveness = 0.9 if once else 0.0
	p.direction = Vector3.DOWN # -Y im Arm: aus der Spitze heraus
	p.spread = 75.0 if once else 35.0
	p.initial_velocity_min = 1.8 if once else 1.0
	p.initial_velocity_max = 3.6 if once else 2.4
	p.gravity = Vector3(0, -6, 0)
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(3.0, 2.3, 1.5), Color(2.8, 0.35, 0.2), Color(0.5, 0.05, 0.03)])
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	p.color_ramp = ramp
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.02
	spark.surface_set_material(0, particle_material)
	p.mesh = spark
	flare.add_child(p)
	return p


func _play_sound() -> void:
	if flare == null or not flare.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = SOUND
	player.bus = &"Effekte"
	player.unit_size = 6.0
	player.max_db = 0.0
	player.volume_db = -5.0
	player.finished.connect(player.queue_free)
	flare.add_child(player) # an der Fackel: wandert mit der Hand, endet mit ihr bei Abbruch
	player.position = TIP
	player.play()


static func _make_materials() -> void:
	if _paper_mat != null:
		return
	_paper_mat = StandardMaterial3D.new()
	_paper_mat.albedo_color = Color(0.78, 0.07, 0.06)
	_paper_mat.roughness = 0.8
	_cap_mat = StandardMaterial3D.new()
	_cap_mat.albedo_color = Color(0.92, 0.9, 0.85)
	_cap_mat.roughness = 0.7
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = FLAME


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
