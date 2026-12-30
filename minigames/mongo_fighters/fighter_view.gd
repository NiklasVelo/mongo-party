extends Node3D
## Darstellung eines Kämpfers: die Spielfigur (Character, in Spielerfarbe mit Namen) mit den
## Zierteilen des Helden und den Kampfhaltungen (Schlag, Tritt, Blocken …). Nur Optik.
##
## Die Grundanimationen (stehen, laufen, springen, hocken) macht Character selbst. Für die
## Kampfhaltungen werden danach (process_priority) Arme, Beine und Rumpf überschrieben; Character
## blendet beim Ende von selbst zurück.
##
## feet, flags und facing sind immer der wahre Stand aus der Rechnung (Server und Bots lesen sie).
## Eine Trefferpause (hold) hält nur das Bild an: position bleibt kurz stehen und holt dann auf.

## Die gezeigte Figur ist gerade gelandet (fall: Tempo nach unten in m/s, ko: umgehauen).
signal landed(fall: float, ko: bool)

const CharacterScene := preload("res://core/character/character.tscn")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterPart := preload("res://minigames/mongo_fighters/fighter_part.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")

## Zur Kamera gedreht (Bogenmaß), damit man Gesicht und Fäuste sieht.
const TURN_TO_CAMERA := 0.35
const ATTACH_PATHS := { "head": "Model/Head", "torso": "Model/Torso", "arm_l": "Model/ArmL", "arm_r": "Model/ArmR",
		"leg_l": "Model/LegL", "leg_r": "Model/LegR", "root": "Model" } # noloc
## So schnell holt das Bild nach einer Trefferpause den wahren Stand ein (1/s).
const CATCH_UP := 16.0
## Der Sieger jubelt erst, wenn der letzte Schlag zu sehen war.
const CHEER_DELAY := 0.35
## Kampfbereit: Fäuste vor der Brust, ein Fuß vorn. Anfang und Ende jeder Angriffshaltung.
const GUARD := { "arm_l": Vector2(1.35, 0.3), "arm_r": Vector2(1.0, -0.15), "twist": -0.22 }
const STANCE := { "arm_l": Vector2(1.35, 0.3), "arm_r": Vector2(1.0, -0.15), "twist": -0.22, "lean": 0.0, "y": -0.03,
		"leg_l": 0.35, "leg_r": -0.35 }
const CROUCH_LEGS := 1.14
const CROUCH_Y := -0.38
const CHANNELS: Array[String] = ["arm_l", "arm_r", "leg_l", "leg_r", "lean", "twist", "y"]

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
## Fäuste oben, solange der Kampf läuft.
var on_guard := false
## Steigt (> 0) oder fällt die Figur? Für Sprung- bzw. Fallhaltung.
var vertical_speed := 0.0

var _parts: Array[Node3D] = []
var _model: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _outline: ShaderMaterial
var _overriding := false
var _shown: Dictionary = {} # gerade gezeigte Haltung (CHANNELS), solange _overriding
var _turn := 0.0
var _ko_tilt := 0.0
var _target := Vector3.ZERO # wahrer Ort
var _lag := Vector3.ZERO # Vorsprung bzw. Rückstand des Bilds nach einer Pause
var _frozen := Vector3.ZERO
var _hold := 0.0
var _held_time := 0.0
var _hurt := false
var _flinch := 0.0
var _win_time := -CHEER_DELAY
var _was_ground := true
var _tips := { "arm_l": -0.66, "arm_r": -0.66, "leg_l": -0.7, "leg_r": -0.7 } # äußerstes Ende (Faust, Klinge)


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
	_tips = { "arm_l": -0.66, "arm_r": -0.66, "leg_l": -0.7, "leg_r": -0.7 }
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
		if _tips.has(part.attach):
			_tips[part.attach] = minf(_tips[part.attach], part.offset.y - part.size.y / 2.0)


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
	var next := origin + Vector3(p_feet.x, p_feet.y, 0.0)
	if seated or next.distance_to(_target) > 3.0:
		_let_go()
	feet = p_feet
	facing = p_facing
	flags = p_flags
	seated = false
	_target = next
	if _hold > 0.0:
		_lag = _frozen - _target
	position = _target + _lag


## Neue Runde: sofort am Platz, ohne Rest vom letzten Kampf.
func place_at(origin: Vector3, x: float, p_facing: int) -> void:
	_let_go()
	cheering = false
	move_key = ""
	show_at(origin, Vector2(x, 0.0), p_facing, FighterSim.FLAG_GROUND)


## Sofort zur Kamera gedreht jubeln. Das Schlussbild richtet sich danach, wohin der erste Sieger gerade schaut.
func cheer_to_camera() -> void:
	on_guard = false
	cheering = true
	_win_time = 0.0
	_turn = PI + 0.25 * facing
	character.rotation.y = _turn


## Auf die Bank setzen (Zuschauer).
func sit_at(pos: Vector3) -> void:
	_let_go()
	seated = true
	cheering = false
	on_guard = false
	flags = FighterSim.FLAG_GROUND
	move_key = ""
	_target = pos
	position = pos


## Trefferpause: Das Bild dieser Figur steht so lange still. hurt = sie steckt den Treffer ein.
func hold(seconds: float, hurt: bool) -> void:
	if seated:
		return
	_frozen = position
	_hold = maxf(_hold, seconds)
	_hurt = hurt
	if hurt:
		_flinch = seconds + 0.12
		return
	var move := _current_move()
	_held_time = move_time
	if move and move_time < move.startup + move.active + 0.1:
		# im Moment des Aufpralls stehen bleiben, auch wenn die Meldung etwas später kommt (nicht bei Geschossen)
		_held_time = clampf(move_time, move.startup + _snap_time(move), move.startup + move.active)


func is_held() -> bool:
	return _hold > 0.0


func _let_go() -> void:
	_hold = 0.0
	_lag = Vector3.ZERO
	_flinch = 0.0
	_was_ground = true
	_win_time = -CHEER_DELAY
	if character:
		character.position.x = 0.0
		character.set_process(true)


func _current_move() -> FighterMove:
	var move: FighterMove = hero.move(move_key) if hero and move_key != "" else null
	return move if move and _shown_time() < move.total() else null


func _shown_time() -> float:
	return _held_time if _hold > 0.0 and not _hurt else move_time


func _process(delta: float) -> void:
	if character == null:
		return
	var ko := flags & FighterSim.FLAG_KO != 0
	if seated:
		character.rotation.y = PI
		character.anim = "cheer" if cheering else "sit"
		_ko_tilt = 0.0
		_end_override(delta)
		return
	var held := _hold > 0.0
	character.set_process(not held)
	if held:
		_hold -= delta
		character.position.x = sin(_hold * 95.0) * 0.045 if _hurt else 0.0
	else:
		character.position.x = 0.0
		_lag *= exp(-CATCH_UP * delta)
		_flinch -= delta
	position = _target + _lag
	if cheering and not held:
		_win_time += delta
	var won := cheering and _win_time > 0.0
	# Blickrichtung: seitlich, leicht zur Kamera gedreht; der Sieger schaut ganz zu ihr
	var target_turn := -PI / 2.0 - TURN_TO_CAMERA if facing > 0 else PI / 2.0 + TURN_TO_CAMERA
	if won:
		target_turn = PI + 0.25 * facing
	_turn = lerp_angle(_turn, target_turn, 1.0 - exp(-(9.0 if won else 18.0) * delta))
	character.rotation.y = _turn
	var on_ground := flags & FighterSim.FLAG_GROUND != 0
	if on_ground and not _was_ground:
		landed.emit(maxf(0.0, -vertical_speed), ko)
	_was_ground = on_ground
	if delta > 0.0:
		vertical_speed = lerpf(vertical_speed, (_target.y - _last_y) / delta, 0.4)
	_last_y = _target.y
	var crouch := flags & FighterSim.FLAG_CROUCH != 0
	if won:
		character.anim = "cheer"
	elif not on_ground:
		character.anim = "jump" if vertical_speed > -1.0 or ko else "fall"
	elif crouch:
		character.anim = "crouch"
	elif absf(_speed_estimate(delta)) > 0.4:
		character.anim = "run"
	else:
		character.anim = "idle"
	_ko_tilt = lerpf(_ko_tilt, 1.0 if ko and not held else 0.0, 1.0 - exp(-10.0 * delta))
	var pose := _pose(won, on_ground, crouch)
	if ko and not held:
		pose = { "arm_l": Vector2(2.6, -0.9), "arm_r": Vector2(2.6, 0.9), "leg_l": 0.25, "leg_r": -0.1, "lean": 0.0, "y": 0.0 }
	if pose.is_empty() and _ko_tilt < 0.01:
		_end_override(delta)
		return
	_show_pose(pose, 45.0 if _current_move() else 24.0, delta)


## Überschreibt die Haltung von Character. Was in pose fehlt, macht Character weiter selbst (Beine beim Laufen).
func _show_pose(pose: Dictionary, rate: float, delta: float) -> void:
	var now := { "arm_l": Vector2(_arms[0].rotation.x, _arms[0].rotation.z), "arm_r": Vector2(_arms[1].rotation.x, _arms[1].rotation.z),
			"leg_l": _legs[0].rotation.x, "leg_r": _legs[1].rotation.x, "lean": _model.rotation.x, "twist": _model.rotation.y,
			"y": _model.position.y }
	if not _overriding:
		_overriding = true
		_shown = now.duplicate()
	var k := 1.0 - exp(-rate * delta)
	for key in CHANNELS:
		if key == "twist": # auf dem kürzesten Weg, auch nach einer vollen Drehung
			var goal := float(pose.get(key, 0.0))
			_shown[key] = goal + wrapf(float(_shown[key]) - goal, -PI, PI) * (1.0 - k)
		elif pose.has(key):
			_shown[key] = lerp(_shown[key], pose[key], k)
		else:
			_shown[key] = now[key]
	_arms[0].rotation.x = _shown["arm_l"].x
	_arms[0].rotation.z = _shown["arm_l"].y
	_arms[1].rotation.x = _shown["arm_r"].x
	_arms[1].rotation.z = _shown["arm_r"].y
	_legs[0].rotation.x = _shown["leg_l"]
	_legs[1].rotation.x = _shown["leg_r"]
	# K.o.: nach hinten umkippen und liegen bleiben
	_model.rotation.x = lerpf(_shown["lean"], 1.45, _ko_tilt)
	_model.position.y = _shown["y"] + 0.22 * _ko_tilt
	_model.rotation.y = _shown["twist"]


func _end_override(delta: float) -> void:
	if not _overriding:
		return
	_model.rotation.y = lerpf(wrapf(_model.rotation.y, -PI, PI), 0.0, 1.0 - exp(-20.0 * delta))
	if absf(_model.rotation.y) < 0.01:
		_model.rotation.y = 0.0
		_overriding = false


var _last_x := 0.0
var _last_y := 0.0
var _speed := 0.0


func _speed_estimate(delta: float) -> float:
	if delta > 0.0:
		_speed = lerpf(_speed, (_target.x - _last_x) / delta, 0.3)
	_last_x = _target.x
	return _speed


## Zielhaltung: arm_l/arm_r (vor, seitlich), leg_l/leg_r, lean (+ = zurück), twist, y. Leer = keine.
func _pose(won: bool, on_ground: bool, crouch: bool) -> Dictionary:
	if _flinch > 0.0:
		return { "arm_l": Vector2(0.9, -0.95), "arm_r": Vector2(0.9, 0.95), "leg_l": 0.45, "leg_r": -0.2, "lean": 0.42, "twist": 0.25 }
	var move := _current_move()
	if move:
		var pose := attack_pose(move.pose, move, _shown_time())
		if crouch and not pose.is_empty():
			pose["y"] = CROUCH_Y + float(pose["y"]) * 0.5
			pose["leg_l"] = CROUCH_LEGS
			if move.pose != "kick":
				pose["leg_r"] = -CROUCH_LEGS
		return pose
	if won:
		return victory_pose(hero.id, _win_time)
	if flags & FighterSim.FLAG_BLOCK != 0:
		return { "arm_l": Vector2(2.1, 0.5), "arm_r": Vector2(2.1, -0.5), "lean": 0.08 }
	if flags & FighterSim.FLAG_STUN != 0:
		return { "arm_l": Vector2(0.6, -0.7), "arm_r": Vector2(0.6, 0.7), "lean": 0.35 }
	return GUARD if on_guard and on_ground else {}


# --- Farbschweif (fighter_fx.gd) ------------------------------------------------------------------

## Glieder, die im laufenden Angriff gerade durchschwingen; leer = kein Schweif.
func swinging_limbs() -> Array:
	var move := _current_move()
	if move == null or seated or not visible:
		return []
	var t := _shown_time()
	if t < move.startup * 0.6 or t > move.startup + move.active + 0.05:
		return []
	match move.pose:
		"kick":
			return ["leg_r"]
		"slam", "cast", "spin":
			return ["arm_l", "arm_r"]
	return ["arm_r"]


## Innere und äußere Kante des Schweifs an einem Glied, in Weltkoordinaten: Faust, Fuß oder die ganze Klinge.
func limb_edge(limb: String) -> PackedVector3Array:
	var node: Node3D = character.get_node(ATTACH_PATHS[limb])
	var tip: float = _tips[limb]
	return PackedVector3Array([node.global_transform * Vector3(0, tip + maxf(0.28, -tip - 0.65), 0), node.global_transform * Vector3(0, tip, 0)])


# --- Haltungen ------------------------------------------------------------------------------------

## Siegerpose je Held (t = Sekunden seit dem Jubel). Leer = der normale Jubel der Figur, z. B. für neue Helden.
static func victory_pose(hero_id: String, t: float) -> Dictionary:
	match hero_id:
		"ruediger": # Schwert in den Himmel, Schild vor der Brust
			var push := absf(sin(t * 3.4))
			return { "arm_r": Vector2(2.95, 0.12 + 0.1 * push), "arm_l": Vector2(1.25, 0.45), "leg_l": 0.3, "leg_r": -0.3,
					"lean": 0.06, "twist": 0.15, "y": 0.1 * push }
		"brummbaer": # trommelt sich auf die Brust
			var beat := sin(t * 12.0)
			return { "arm_l": Vector2(1.1 + 0.4 * beat, 0.5), "arm_r": Vector2(1.1 - 0.4 * beat, -0.5), "leg_l": 0.12, "leg_r": -0.12,
					"lean": 0.2, "twist": 0.14 * beat, "y": 0.05 * absf(beat) }
		"wiesel": # Sprung mit Drehung, dann auf einem Bein
			var turn := fposmod(t, 1.7)
			var spin := smoothstep(0.0, 0.5, turn)
			var up := sin(PI * minf(turn / 0.5, 1.0)) * 0.6
			return { "arm_l": Vector2(2.3, -0.95), "arm_r": Vector2(2.3, 0.95), "leg_l": 0.0, "leg_r": 1.25, "lean": 0.04,
					"twist": TAU * (floorf(t / 1.7) + spin), "y": up }
		"funkel": # schwebt mit erhobenen Händen
			return { "arm_l": Vector2(2.2 + 0.2 * sin(t * 3.0), -0.8), "arm_r": Vector2(2.2 - 0.2 * sin(t * 3.0), 0.8), "leg_l": 0.2,
					"leg_r": -0.2, "lean": 0.1, "twist": 0.45 * sin(t * 1.6), "y": 0.4 + 0.08 * sin(t * 2.4) }
	return {}


## Haltung eines Angriffs zum Zeitpunkt t: aus der Deckung ausholen, durchschwingen (erst dreht sich der Körper,
## die Faust kommt nach), Treffer, Nachschwung über das Ziel hinaus und zurück in die Deckung. Leer = losgelassen.
static func attack_pose(pose_name: String, move: FighterMove, t: float) -> Dictionary:
	var keys := _pose_keys(pose_name)
	var wind: Dictionary = keys[0]
	var hit: Dictionary = keys[1]
	if pose_name == "spin" and t > move.startup: # eine volle Drehung, solange die Klinge trifft
		hit["twist"] = TAU * minf((t - move.startup) / maxf(move.active, 0.01), 1.0)
	var turned := move.startup * 0.6
	if t < turned:
		return _mix(STANCE, wind, sqrt(t / turned))
	var middle := _mix(wind, hit, 0.35, 0.8)
	if t < move.startup:
		return _mix(wind, middle, pow((t - turned) / (move.startup - turned), 2.0))
	var landed_at := move.startup + _snap_time(move)
	if t < landed_at:
		return _mix(middle, hit, sqrt((t - move.startup) / _snap_time(move)))
	var ended := move.startup + move.active
	if t < ended:
		return hit
	var follow := _mix(wind, hit, 1.2, 1.0 if pose_name == "spin" else 1.2)
	var back := (t - ended) / maxf(move.recovery, 0.01)
	if back < 0.4:
		return _mix(hit, follow, sin(back / 0.4 * PI / 2.0))
	if back < 0.85:
		return _mix(follow, STANCE, smoothstep(0.4, 0.85, back))
	return {}


## So lange dauert das letzte Stück bis zum gestreckten Schlag.
static func _snap_time(move: FighterMove) -> float:
	return maxf(minf(move.active * 0.5, 0.05), 0.001)


## Zwischen zwei Haltungen; arms = Anteil für die Arme, body (Standard: gleich) für Rumpf und Beine.
static func _mix(a: Dictionary, b: Dictionary, arms: float, body := -1.0) -> Dictionary:
	var result := {}
	for key in CHANNELS:
		result[key] = lerp(a[key], b[key], arms if body < 0.0 or key.begins_with("arm") else body)
	return result


## [Ausholen, Treffer] einer Haltung, vollständig (was dort fehlt, kommt aus STANCE).
static func _pose_keys(pose_name: String) -> Array:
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
			hit = { "arm_l": Vector2(1.57, -1.5), "arm_r": Vector2(1.57, 1.5) }
		_: # jab
			wind = { "arm_r": Vector2(0.7, 0.1), "arm_l": Vector2(1.6, -0.2), "twist": -0.2 }
			hit = { "arm_r": Vector2(1.57, 0.0), "arm_l": Vector2(1.3, -0.2), "twist": 0.25, "lean": -0.1 }
	return [STANCE.merged(wind, true), STANCE.merged(hit, true)]
