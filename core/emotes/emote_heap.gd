extends Node3D
## Der Haufen des Emotes „Haufen“: liegt gut eine Minute, dann sinkt er weg. Nur Optik, keine
## Kollision, keine Spielwirkung. Jeder Rechner legt ihn selbst ab, wenn er das Emote abspielt
## (das Emote kommt ja schon übers Netz), also an der Stelle, an der er die Figur sieht.
## Darüber summen ein paar Fliegen und steigen grünliche Stinkwölkchen auf.

const LIFETIME := 60.0
const FADE_TIME := 1.5
## Obergrenzen: Bei mehr fliegt der älteste Haufen (desselben Spielers bzw. insgesamt) zuerst.
const MAX_PER_OWNER := 3
const MAX_TOTAL := 24
const BROWN := Color(0.36, 0.22, 0.1)
## Wo der Haufen landet: senkrecht unter der Hüfte (Mitte zwischen den Beingelenken), also da,
## wo die Figur in der Hocke sitzt. Die Stelle kommt aus der Figur selbst (ihr Modell samt Drehung,
## Neigung und Elternknoten), nicht aus einem festen Versatz, und ist so in jeder Blickrichtung und
## auf jedem Rechner dieselbe.
const HIP_JOINTS: Array[NodePath] = [^"Model/LegL", ^"Model/LegR"]
## Größe des Haufens (1 = Grundmaß im Mesh: 26 cm hoch, 34 cm breit)
const SIZE := 1.35
## Näher als das an einem anderen Haufen: daneben legen statt hinein
const SPACING := 0.5
const SOUND := preload("res://assets/sounds/haufen.wav")
## So lange vor dem Liegen beginnt der Sound (das „Plopp“ darin fällt auf den Aufprall).
const SOUND_LEAD := 0.75

## Alle liegenden Haufen, älteste zuerst.
static var _heaps: Array[Node3D] = []
static var _mesh: Mesh
static var _particle_material: StandardMaterial3D

var owner_id := 0
var _age := 0.0


## Legt einen Haufen unter die Figur figure (Füße = ihr Ursprung), dorthin, wo sie sich
## hinhockt (spot_under). Liegt dort schon einer, rückt der neue in Schritten zur Seite.
static func drop_under(figure: Node3D, owner_key: int) -> Node3D:
	var yaw := figure.global_rotation.y
	var feet := spot_under(figure)
	var step := Basis(Vector3.UP, yaw) * Vector3(SPACING, 0, 0)
	var spot := feet
	var home := _home(figure)
	for i in 6:
		spot = feet + step * (ceili(i / 2.0) * (1 if i % 2 == 0 else -1))
		if _free_at(home, spot):
			break
	return drop(figure, spot, yaw, owner_key)


## Bodenpunkt senkrecht unter der Hüfte von figure (Mitte der Beingelenke HIP_JOINTS, in Welt-
## Koordinaten), auf Höhe ihrer Füße. Ohne Beine (keine Spielfigur): unter ihrem Ursprung.
static func spot_under(figure: Node3D) -> Vector3:
	var hip := Vector3.ZERO
	var joints := 0
	for path in HIP_JOINTS:
		var joint := figure.get_node_or_null(path) as Node3D
		if joint:
			hip += joint.global_position
			joints += 1
	if joints == 0:
		return figure.global_position
	hip /= joints
	return Vector3(hip.x, figure.global_position.y, hip.z)


## Liegt in home (derselben Szene) kein Haufen näher als SPACING an spot?
static func _free_at(home: Node, spot: Vector3) -> bool:
	_prune()
	for h in _heaps:
		if h.get_parent() == home and h.is_inside_tree() and h.global_position.distance_to(spot) < SPACING * 0.9:
			return false
	return true


## Der nächste Vorfahr von from, der sich nicht selbst bewegt (kein Körper, keine Figur)
static func _home(from: Node) -> Node:
	var parent := from.get_parent()
	while parent != null and (parent is PhysicsBody3D or parent.has_method("play_emote")):
		parent = parent.get_parent()
	return parent


## Legt einen Haufen bei feet ab (Bodenpunkt, Blick yaw). Hängt ihn an den nächsten Vorfahren
## von from, der sich nicht selbst bewegt (also nicht an die laufende Spielfigur), damit er mit
## dem Minispiel oder der Lobby verschwindet und nicht mitläuft.
static func drop(from: Node, feet: Vector3, yaw: float, owner_key: int) -> Node3D:
	var parent := _home(from)
	if parent == null:
		return null
	_prune()
	var mine := _heaps.filter(func(h: Node3D) -> bool: return h.owner_id == owner_key)
	if mine.size() >= MAX_PER_OWNER:
		_remove(mine[0])
	if _heaps.size() >= MAX_TOTAL:
		_remove(_heaps[0])
	var heap: Node3D = (load("res://core/emotes/emote_heap.gd") as GDScript).new()
	heap.owner_id = owner_key
	heap.name = "Haufen"
	parent.add_child(heap)
	heap.global_transform = Transform3D(Basis(Vector3.UP, yaw), feet)
	heap.scale = Vector3.ONE * 0.01
	_heaps.append(heap)
	return heap


## Wie viele Haufen gerade liegen (für Tests).
static func count() -> int:
	_prune()
	return _heaps.size()


## Wirft Haufen aus der Liste, die es nicht mehr gibt (Szene samt Haufen freigegeben, z. B. Ende
## des Minispiels). Der Parameter bleibt ohne Typ: Ein freigegebenes Objekt lässt sich nicht in
## Node3D umwandeln, filter() bräche sonst ab und danach erschiene kein Haufen mehr.
static func _prune() -> void:
	var alive: Array[Node3D] = []
	for h: Variant in _heaps:
		if is_instance_valid(h) and not (h as Node3D).is_queued_for_deletion():
			alive.append(h)
	_heaps = alive


static func _remove(heap: Node3D) -> void:
	_heaps.erase(heap)
	heap.queue_free()


## Positionsbezogener Sound des Emotes, an der Figur.
static func play_sound(at: Node3D) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = SOUND
	player.bus = &"Effekte"
	player.unit_size = 10.0
	player.max_db = 3.0
	player.pitch_scale = randf_range(0.93, 1.07)
	player.finished.connect(player.queue_free)
	at.add_child(player)
	player.play()
	return player


func _ready() -> void:
	if _mesh == null:
		_mesh = _build_mesh()
		_particle_material = StandardMaterial3D.new()
		_particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_particle_material.vertex_color_use_as_albedo = true
	var body := MeshInstance3D.new()
	body.name = "Mesh"
	body.mesh = _mesh
	body.material_override = SurfaceMaterial.make(BROWN, SurfaceMaterial.Kind.DIRT)
	add_child(body)
	_add_flies()
	_add_stink()


## Geht die Szene mitsamt Haufen weg (Minispiel vorbei), raus aus der Liste.
func _exit_tree() -> void:
	_heaps.erase(self)


func _process(delta: float) -> void:
	_age += delta
	if _age < 0.3:
		# Plopp: kurz breit gedrückt, dann federt er in Form
		var k := _age / 0.3
		var s := 1.0 + 0.25 * sin(k * PI) * (1.0 - k)
		scale = Vector3(s, maxf(0.01, k * (2.0 - k)) / s, s)
	elif _age < LIFETIME:
		scale = Vector3.ONE
	elif _age < LIFETIME + FADE_TIME:
		# Sinkt in den Boden (ohne Transparenz, siehe AGENTS.md: keine neuen Shader-Varianten)
		var k := (_age - LIFETIME) / FADE_TIME
		scale = Vector3.ONE * maxf(0.01, 1.0 - k * k)
		for child in get_children():
			if child is CPUParticles3D:
				child.emitting = false
	else:
		_heaps.erase(self)
		queue_free()


## Drei gestapelte, nach oben kleiner werdende Wülste und eine Spitze, ein Mesh für alle Haufen.
func _build_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers := [[0.0, 0.17, 0.07], [0.075, 0.13, 0.065], [0.14, 0.085, 0.055], [0.19, 0.045, 0.05]]
	for i in layers.size():
		var y: float = layers[i][0] * SIZE
		var r: float = layers[i][1] * SIZE
		var h: float = layers[i][2] * SIZE
		var lump := SphereMesh.new()
		lump.radius = r
		lump.height = h * 2.0
		lump.radial_segments = 10
		lump.rings = 5
		# Leicht versetzt, damit es gedreht aussieht
		var offset := Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 0.012 * i * SIZE
		st.append_from(lump, 0, Transform3D(Basis(), Vector3(0, y + h * 0.7, 0) + offset))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.035 * SIZE
	tip.height = 0.07 * SIZE
	tip.radial_segments = 8
	tip.rings = 1
	st.append_from(tip, 0, Transform3D(Basis(Vector3.FORWARD, 0.35), Vector3(0.01, 0.26, 0) * SIZE))
	return st.commit()


## Ein paar Fliegen, die um den Haufen kreisen.
func _add_flies() -> void:
	var flies := _particles("Fliegen", Vector3(0, 0.32 * SIZE, 0), Color(0.05, 0.05, 0.05))
	flies.amount = 4
	flies.lifetime = 1.6
	flies.preprocess = 1.6
	flies.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	flies.emission_sphere_radius = 0.22 * SIZE
	flies.direction = Vector3.UP
	flies.spread = 180.0
	flies.initial_velocity_min = 0.3
	flies.initial_velocity_max = 0.6
	# Kreisen: kleine Schwerkraft gibt der Tangentialbeschleunigung eine Achse, die
	# Radialbeschleunigung hält sie beisammen.
	flies.gravity = Vector3(0, -0.05, 0)
	flies.tangential_accel_min = 2.5
	flies.tangential_accel_max = 3.5
	flies.radial_accel_min = -1.6
	flies.radial_accel_max = -1.2
	var body := BoxMesh.new()
	body.size = Vector3(0.025, 0.018, 0.03)
	flies.mesh = body
	flies.mesh.surface_set_material(0, _particle_material)


## Grünliche Wölkchen, die langsam aufsteigen und dabei wachsen.
func _add_stink() -> void:
	var stink := _particles("Gestank", Vector3(0, 0.2 * SIZE, 0), Color(0.62, 0.72, 0.3))
	stink.amount = 3
	stink.lifetime = 2.4
	stink.preprocess = 2.4
	stink.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stink.emission_sphere_radius = 0.08
	stink.direction = Vector3.UP
	stink.spread = 15.0
	stink.initial_velocity_min = 0.25
	stink.initial_velocity_max = 0.4
	stink.gravity = Vector3.ZERO
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(0.7, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	stink.scale_amount_curve = grow
	var puff := SphereMesh.new()
	puff.radius = 0.05
	puff.height = 0.1
	puff.radial_segments = 6
	puff.rings = 3
	stink.mesh = puff
	stink.mesh.surface_set_material(0, _particle_material)


## Teilchen in Haufen-Koordinaten: Der Haufen bewegt sich nicht, also kein Teilchen am Ursprung.
func _particles(node_name: String, pos: Vector3, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.local_coords = true
	p.position = pos
	p.color = tint
	add_child(p)
	return p
