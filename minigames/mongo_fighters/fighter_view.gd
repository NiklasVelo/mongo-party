extends Node3D
## Darstellung eines Kämpfers: die Spielfigur (Character, in Spielerfarbe mit Namen) mit den
## Zierteilen des Helden und den Kampfhaltungen (Schlag, Tritt, Blocken …). Nur Optik.
##
## Die Grundanimationen (stehen, laufen, springen, hocken) macht Character selbst. Für die
## Kampfhaltungen werden danach (process_priority) Arme, Beine und Rumpf überschrieben; Character
## blendet beim Ende von selbst zurück.

const CharacterScene := preload("res://core/character/character.tscn")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterPart := preload("res://minigames/mongo_fighters/fighter_part.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")

## Zur Kamera gedreht (Bogenmaß), damit man Gesicht und Fäuste sieht.
const TURN_TO_CAMERA := 0.35
const ATTACH_PATHS := { "head": "Model/Head", "torso": "Model/Torso", "arm_l": "Model/ArmL", "arm_r": "Model/ArmR",
		"leg_l": "Model/LegL", "leg_r": "Model/LegR", "root": "Model" }

var character: Character
var hero: FighterHero
var peer_id := 0

## Was gezeigt wird (setzt das Minispiel jedes Bild).
var feet := Vector2.ZERO
var facing := 1
var flags := FighterSim.FLAG_GROUND
var move_key := ""
var move_time := 0.0
var move_crouched := false
## Sitzt auf der Zuschauerbank (statt zu kämpfen).
var seated := false
var cheering := false
## Steigt (> 0) oder fällt die Figur? Für Sprung- bzw. Fallhaltung.
var vertical_speed := 0.0

var _parts: Array[Node3D] = []
var _model: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _outline: ShaderMaterial
var _overriding := false
var _turn := 0.0
var _ko_tilt := 0.0


func _ready() -> void:
	process_priority = 10 # nach Character, dessen Pose hier überschrieben wird


func setup(p_peer_id: int, p_hero: FighterHero) -> void:
	peer_id = p_peer_id
	character = CharacterScene.instantiate()
	add_child(character)
	character.setup_for_player(peer_id)
	_model = character.get_node("Model")
	_arms = [character.get_node("Model/ArmL"), character.get_node("Model/ArmR")]
	_legs = [character.get_node("Model/LegL"), character.get_node("Model/LegR")]
	_outline = ShaderMaterial.new()
	_outline.shader = preload("res://core/character/outline.gdshader")
	# Nach Character (der bei Änderungen die ganze Kosmetik neu anzieht) den Hut wieder abnehmen
	NetworkManager.players_changed.connect(_fit_cosmetics, CONNECT_DEFERRED)
	set_hero(p_hero)


## Helden wechseln (Heldenauswahl): Zierteile und Größe neu.
func set_hero(p_hero: FighterHero) -> void:
	if p_hero == hero or p_hero == null:
		return
	hero = p_hero
	for part in _parts:
		part.queue_free()
	_parts.clear()
	character.scale = hero.body_scale
	_fit_cosmetics()
	var player_color := NetworkManager.get_player_color(peer_id)
	for part: FighterPart in hero.parts:
		var holder := character.get_node_or_null(ATTACH_PATHS.get(part.attach, "Model")) as Node3D
		if holder == null:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = _make_mesh(part)
		mesh.position = part.offset
		mesh.rotation_degrees = part.rotation_deg
		var mat := StandardMaterial3D.new()
		var color := part.color
		if part.player_color:
			color = player_color.lightened(part.tint) if part.tint >= 0.0 else player_color.darkened(-part.tint)
		mat.albedo_color = color
		mat.roughness = 0.7
		mat.rim_enabled = true
		mat.rim = 0.3
		mat.emission_enabled = true # immer an (Shader-Variante), Stärke über die Farbe
		mat.emission = color if part.glow > 0.0 else Color.BLACK
		mat.emission_energy_multiplier = part.glow
		mat.next_pass = _outline
		mesh.material_override = mat
		holder.add_child(mesh)
		_parts.append(mesh)


## Kosmetik des Spielers, ohne Hut, wenn der Held selbst einen Kopfschmuck hat.
func _fit_cosmetics() -> void:
	if character == null or hero == null or not NetworkManager.players.has(peer_id):
		return
	var ids: Dictionary = NetworkManager.get_player_cosmetics(peer_id).duplicate()
	if hero.hides_hat:
		ids.erase("hair")
	character.set_cosmetics(ids)


func _make_mesh(part: FighterPart) -> Mesh:
	match part.shape:
		FighterPart.Shape.SPHERE:
			var sphere := SphereMesh.new()
			sphere.radius = part.size.x / 2.0
			sphere.height = part.size.y
			sphere.radial_segments = 12
			sphere.rings = 6
			return sphere
		FighterPart.Shape.CYLINDER, FighterPart.Shape.CONE:
			var cylinder := CylinderMesh.new()
			cylinder.bottom_radius = part.size.x / 2.0
			cylinder.top_radius = 0.0 if part.shape == FighterPart.Shape.CONE else part.size.z / 2.0
			cylinder.height = part.size.y
			cylinder.radial_segments = 10
			return cylinder
	var box := BoxMesh.new()
	box.size = part.size
	return box


## Position in der Arena (Füße, y nach oben; origin = Mitte der Arena) und Blickrichtung übernehmen.
func show_at(origin: Vector3, p_feet: Vector2, p_facing: int, p_flags: int) -> void:
	feet = p_feet
	facing = p_facing
	flags = p_flags
	seated = false
	position = origin + Vector3(feet.x, feet.y, 0.0)


## Auf die Bank setzen (Zuschauer).
func sit_at(pos: Vector3) -> void:
	seated = true
	flags = FighterSim.FLAG_GROUND
	move_key = ""
	position = pos


func _process(delta: float) -> void:
	if character == null:
		return
	var ko := flags & FighterSim.FLAG_KO != 0
	if seated:
		character.rotation.y = PI
		character.anim = "cheer" if cheering else "sit"
		_end_override()
		return
	# Blickrichtung: seitlich, leicht zur Kamera gedreht
	var target_turn := -PI / 2.0 - TURN_TO_CAMERA if facing > 0 else PI / 2.0 + TURN_TO_CAMERA
	_turn = lerp_angle(_turn, target_turn, 1.0 - exp(-18.0 * delta))
	character.rotation.y = _turn
	if delta > 0.0:
		vertical_speed = lerpf(vertical_speed, (position.y - _last_y) / delta, 0.4)
	_last_y = position.y
	var on_ground := flags & FighterSim.FLAG_GROUND != 0
	var crouch := flags & FighterSim.FLAG_CROUCH != 0
	if cheering:
		character.anim = "cheer"
	elif not on_ground:
		character.anim = "jump" if vertical_speed > -1.0 or ko else "fall"
	elif crouch:
		character.anim = "crouch"
	elif absf(_speed_estimate(delta)) > 0.4:
		character.anim = "run"
	else:
		character.anim = "idle"
	var pose := _pose()
	_ko_tilt = lerpf(_ko_tilt, 1.0 if ko else 0.0, 1.0 - exp(-10.0 * delta))
	if pose.is_empty() and _ko_tilt < 0.01:
		_end_override()
		return
	if ko:
		pose = { "arm_l": Vector2(2.6, -0.9), "arm_r": Vector2(2.6, 0.9), "leg_l": 0.25, "leg_r": -0.1, "lean": 0.0 }
	_overriding = true
	var k := 1.0 - exp(-30.0 * delta)
	_arms[0].rotation.x = lerpf(_arms[0].rotation.x, pose.get("arm_l", Vector2.ZERO).x, k)
	_arms[0].rotation.z = lerpf(_arms[0].rotation.z, pose.get("arm_l", Vector2.ZERO).y, k)
	_arms[1].rotation.x = lerpf(_arms[1].rotation.x, pose.get("arm_r", Vector2.ZERO).x, k)
	_arms[1].rotation.z = lerpf(_arms[1].rotation.z, pose.get("arm_r", Vector2.ZERO).y, k)
	if pose.has("leg_l"):
		_legs[0].rotation.x = lerpf(_legs[0].rotation.x, pose["leg_l"], k)
	if pose.has("leg_r"):
		_legs[1].rotation.x = lerpf(_legs[1].rotation.x, pose["leg_r"], k)
	var lean: float = pose.get("lean", 0.0)
	# K.o.: nach hinten umkippen und liegen bleiben
	_model.rotation.x = lerpf(_model.rotation.x, lerpf(lean, 1.45, _ko_tilt), k)
	_model.position.y = lerpf(_model.position.y, 0.22 * _ko_tilt + float(pose.get("y", 0.0)), k)
	_model.rotation.y = lerpf(_model.rotation.y, float(pose.get("twist", 0.0)), k)


func _end_override() -> void:
	if not _overriding:
		return
	_model.rotation.y = wrapf(_model.rotation.y, -PI, PI)
	_model.rotation.y = lerpf(_model.rotation.y, 0.0, 0.3)
	if absf(_model.rotation.y) < 0.01:
		_model.rotation.y = 0.0
		_overriding = false


var _last_x := 0.0
var _last_y := 0.0
var _speed := 0.0


func _speed_estimate(delta: float) -> float:
	if delta > 0.0:
		_speed = lerpf(_speed, (position.x - _last_x) / delta, 0.3)
	_last_x = position.x
	return _speed


## Zielhaltung: arm_l/arm_r (vor, seitlich), leg_l/leg_r, lean (+ = zurück), twist, y. Leer = keine.
func _pose() -> Dictionary:
	var stun := flags & FighterSim.FLAG_STUN != 0
	var block := flags & FighterSim.FLAG_BLOCK != 0
	var move: FighterMove = hero.move(move_key) if hero and move_key != "" else null
	if move and move_time < move.total():
		return attack_pose(move.pose, move, move_time)
	if block:
		return { "arm_l": Vector2(2.1, 0.5), "arm_r": Vector2(2.1, -0.5), "lean": 0.08 }
	if stun:
		return { "arm_l": Vector2(0.6, -0.7), "arm_r": Vector2(0.6, 0.7), "lean": 0.35 }
	return {}


## Haltung eines Angriffs zum Zeitpunkt t: Ausholen bis startup, Zuschlagen in active, danach zurück.
static func attack_pose(pose_name: String, move: FighterMove, t: float) -> Dictionary:
	var wind := {}
	var hit := {}
	match pose_name:
		"hook":
			wind = { "arm_r": Vector2(1.2, 0.9), "arm_l": Vector2(1.6, -0.3), "twist": -0.45 }
			hit = { "arm_r": Vector2(1.55, -0.7), "arm_l": Vector2(1.2, -0.3), "twist": 0.55, "lean": -0.15 }
		"kick":
			wind = { "leg_r": 0.7, "arm_l": Vector2(1.0, -0.6), "arm_r": Vector2(0.6, 0.6), "lean": 0.15 }
			hit = { "leg_r": 1.6, "leg_l": -0.15, "arm_l": Vector2(1.3, -0.9), "arm_r": Vector2(0.4, 0.9), "lean": 0.4 }
		"uppercut":
			wind = { "arm_r": Vector2(0.1, 0.2), "arm_l": Vector2(1.5, -0.3), "y": -0.2, "lean": -0.2 }
			hit = { "arm_r": Vector2(3.0, -0.1), "arm_l": Vector2(0.5, -0.4), "y": 0.15, "lean": 0.12, "twist": 0.3 }
		"slam":
			wind = { "arm_l": Vector2(3.0, -0.35), "arm_r": Vector2(3.0, 0.35), "lean": 0.2 }
			hit = { "arm_l": Vector2(0.9, -0.1), "arm_r": Vector2(0.9, 0.1), "lean": -0.45, "y": -0.15 }
		"cast":
			wind = { "arm_l": Vector2(0.9, 0.5), "arm_r": Vector2(0.9, -0.5), "twist": -0.3, "lean": 0.1 }
			hit = { "arm_l": Vector2(1.57, 0.15), "arm_r": Vector2(1.57, -0.15), "twist": 0.2, "lean": -0.12 }
		"slash":
			wind = { "arm_r": Vector2(2.95, 0.55), "arm_l": Vector2(0.8, -0.4), "twist": -0.45 }
			hit = { "arm_r": Vector2(0.95, -0.75), "arm_l": Vector2(0.4, -0.4), "twist": 0.55, "lean": -0.18 }
		"dash":
			wind = { "arm_r": Vector2(0.4, 0.3), "arm_l": Vector2(0.4, -0.3), "lean": -0.2, "y": -0.15 }
			hit = { "arm_r": Vector2(1.57, 0.0), "arm_l": Vector2(-0.8, -0.2), "leg_l": 0.7, "leg_r": -0.7, "lean": -0.5 }
		"spin":
			wind = { "arm_l": Vector2(1.57, -1.3), "arm_r": Vector2(1.57, 1.3), "y": -0.1 }
			hit = { "arm_l": Vector2(1.57, -1.5), "arm_r": Vector2(1.57, 1.5), "twist": TAU * 0.98 }
		_: # jab
			wind = { "arm_r": Vector2(0.7, 0.1), "arm_l": Vector2(1.6, -0.2), "twist": -0.2 }
			hit = { "arm_r": Vector2(1.57, 0.0), "arm_l": Vector2(1.3, -0.2), "twist": 0.25, "lean": -0.1 }
	if t < move.startup:
		return wind
	if t < move.startup + move.active:
		if pose_name == "spin":
			var f := (t - move.startup) / maxf(move.active, 0.01)
			var spun := hit.duplicate()
			spun["twist"] = TAU * f
			return spun
		return hit
	# Zurücknehmen: zur Hälfte noch in der Schlaghaltung, dann loslassen
	return hit if t < move.startup + move.active + move.recovery * 0.5 else {}
