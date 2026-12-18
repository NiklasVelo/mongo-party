extends Node3D
## Die Kippe des Emotes „Rauchen“: fliegt aus der Hand im Bogen nach vorn, springt beim Aufprall
## kurz Funken, liegt dann ein paar Sekunden glimmend mit dünnem Rauchfaden am Boden und
## schrumpft weg. Nur Optik, keine Kollision, keine Spielwirkung. Jeder Rechner wirft sie selbst
## (das Emote kommt schon übers Netz). Hängt wie der Haufen (emote_heap.gd) am nächsten Vorfahren
## der Figur, der kein Körper ist: läuft also nicht mit und verschwindet mit Minispiel bzw. Lobby.

const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")

## So lange liegt sie glimmend am Boden, dann schrumpft sie in FADE_TIME weg.
const LIFETIME := 6.0
const FADE_TIME := 1.0
## Höchstens so lange in der Luft (fällt sie z. B. in einen Abgrund, verschwindet sie danach).
const MAX_FLIGHT := 2.5
const GRAVITY := 9.8
## Kippe kürzer als die frische Zigarette
const LENGTH := 0.13
const MAX_PER_OWNER := 3
const MAX_TOTAL := 24

static var _butts: Array[Node3D] = []
static var _particle_material: StandardMaterial3D

var owner_id := 0
var velocity := Vector3.ZERO
## Bodenhöhe am Landepunkt
var ground_y := 0.0
var landed := false
var _flight := 0.0
var _age := 0.0
var _spin := Vector3.ZERO
var _ember: StandardMaterial3D
var _smoke: CPUParticles3D
var _sparks: CPUParticles3D


## Wirft eine Kippe von from (Lage der Zigarette in der Hand) mit velocity ab. figure ist die
## Spielfigur: Ihre Vorfahren bestimmen den Elternknoten, ihr Körper zählt nicht als Boden.
static func drop(figure: Node3D, from: Transform3D, start_velocity: Vector3, owner_key: int) -> Node3D:
	var parent := figure.get_parent()
	while parent != null and (parent is PhysicsBody3D or parent.has_method("play_emote")):
		parent = parent.get_parent()
	if parent == null:
		return null
	_butts = _butts.filter(func(b: Node3D) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion())
	var mine := _butts.filter(func(b: Node3D) -> bool: return b.owner_id == owner_key)
	if mine.size() >= MAX_PER_OWNER:
		_remove(mine[0])
	if _butts.size() >= MAX_TOTAL:
		_remove(_butts[0])
	var butt: Node3D = (load("res://core/emotes/emote_butt.gd") as GDScript).new()
	butt.name = "Kippe"
	butt.owner_id = owner_key
	butt.velocity = start_velocity
	butt.ground_y = find_ground(figure, from.origin, start_velocity)
	parent.add_child(butt)
	butt.global_transform = Transform3D(from.basis.orthonormalized(), from.origin)
	_butts.append(butt)
	return butt


## Wie viele Kippen gerade liegen oder fliegen (für Tests).
static func count() -> int:
	return _butts.filter(func(b: Node3D) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion()).size()


## Bodenhöhe unter dem Landepunkt (auf flachem Boden gerechnet): Strahl nach unten, ohne den
## Körper der Figur. Trifft er nichts, gilt die Höhe der Füße.
static func find_ground(figure: Node3D, start: Vector3, v: Vector3) -> float:
	var feet := figure.global_position.y
	var dy := start.y - feet
	var t := (v.y + sqrt(v.y * v.y + 2.0 * GRAVITY * maxf(0.0, dy))) / GRAVITY
	var land := start + Vector3(v.x, 0, v.z) * t
	if not figure.is_inside_tree():
		return feet
	var space := figure.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(land.x, start.y + 0.5, land.z),
			Vector3(land.x, feet - 3.0, land.z))
	var exclude: Array[RID] = []
	var node: Node = figure
	while node != null:
		if node is CollisionObject3D:
			exclude.append((node as CollisionObject3D).get_rid())
		node = node.get_parent()
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	return hit.position.y if not hit.is_empty() else feet


static func _remove(butt: Node3D) -> void:
	_butts.erase(butt)
	butt.queue_free()


func _ready() -> void:
	if _particle_material == null:
		_particle_material = StandardMaterial3D.new()
		_particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_particle_material.vertex_color_use_as_albedo = true
	var body := EmoteCigarette.build_cigarette(_particle_material, LENGTH)
	body.name = "Zigarette"
	add_child(body)
	var ember := body.get_node("Glut") as MeshInstance3D
	_ember = ember.material_override
	_ember.albedo_color = EmoteCigarette.EMBER_DIM
	_smoke = body.get_node("Rauch")
	_smoke.amount = 6
	_smoke.lifetime = 1.6
	_smoke.emitting = true
	# Funken beim Aufprall (einmalig, erst beim Landen an)
	_sparks = CPUParticles3D.new()
	_sparks.name = "Funken"
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.local_coords = false
	_sparks.amount = 12
	_sparks.lifetime = 0.45
	_sparks.direction = Vector3.UP
	_sparks.spread = 75.0
	_sparks.initial_velocity_min = 0.8
	_sparks.initial_velocity_max = 1.8
	_sparks.gravity = Vector3(0, -7, 0)
	_sparks.color = Color(2.2, 1.0, 0.25)
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.014
	spark.surface_set_material(0, _particle_material)
	_sparks.mesh = spark
	ember.add_child(_sparks)
	_spin = Vector3(randf_range(-14, -8), randf_range(-4, 4), randf_range(-3, 3))


func _process(delta: float) -> void:
	if not landed:
		_fly(delta)
		return
	_age += delta
	# Glimmt unruhig vor sich hin und wird zum Ende hin dunkler
	var dim := clampf(1.0 - (_age - LIFETIME * 0.6) / (LIFETIME * 0.4), 0.15, 1.0)
	var flicker := 0.75 + 0.25 * sin(_age * 9.0) * sin(_age * 3.7 + 1.0)
	_ember.albedo_color = Color(0.35, 0.3, 0.28).lerp(EmoteCigarette.EMBER_DIM, dim * flicker)
	if _age >= LIFETIME * 0.8:
		_smoke.emitting = false
	if _age >= LIFETIME:
		# Schrumpft weg (Größe statt Transparenz: keine neue Shader-Variante)
		var k := (_age - LIFETIME) / FADE_TIME
		scale = Vector3.ONE * maxf(0.01, 1.0 - k)
		if k >= 1.0:
			_butts.erase(self)
			queue_free()


func _fly(delta: float) -> void:
	_flight += delta
	velocity.y -= GRAVITY * delta
	var pos := global_position + velocity * delta
	rotate_object_local(Vector3.RIGHT, _spin.x * delta)
	rotate_y(_spin.y * delta)
	if pos.y <= ground_y + 0.022:
		_land(Vector3(pos.x, ground_y + 0.022, pos.z))
		return
	global_position = pos
	if _flight > MAX_FLIGHT:
		_butts.erase(self)
		queue_free()


## Flach hinlegen (Achse waagrecht, in Flugrichtung leicht verdreht), Funken sprühen.
func _land(pos: Vector3) -> void:
	landed = true
	var along := Vector3(velocity.x, 0, velocity.z)
	if along.length() < 0.01:
		along = Vector3.FORWARD
	var yaw := atan2(along.x, along.z) + randf_range(-0.6, 0.6)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	_sparks.emitting = true
