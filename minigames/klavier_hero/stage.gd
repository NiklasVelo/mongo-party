extends Node3D
## Bühne von Klavier-Hero, nur Optik: die Spielfiguren als Band auf Podesten, dahinter der Konzertsaal
## (konzertsaal.gd) mit Publikum. Das Minispiel ruft rock(), stumble(), cheer(), strike() und finale() auf.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Hall := preload("res://minigames/klavier_hero/konzertsaal.gd")
const Fx := preload("res://minigames/shared/fx.gd")

const FLOOR_Y := -0.6
const PODIUM := 0.24
const ROCK_TIME := 0.6
const STUMBLE_TIME := 0.55
## Danach stolpert dieselbe Figur kurz nicht wieder, sonst zappelt sie bei jedem Fehler.
const STUMBLE_PAUSE := 0.6
const CHEER_TIME := 6.0
const CHEER_SOUND_PAUSE := 12.0
## So viele Musiknoten fliegen höchstens gleichzeitig über der Band.
const FLYING := 10
const FLY_TIME := 1.3

var hall: Hall
var _fx: Fx
var _time := 0.0
var _members: Dictionary = {} # id -> { "node", "pos", "turn", "rock", "stumble", "color" }
var _sound_pause := 0.0
var _flying: Array = [] # [Knoten, Material, Restzeit, Start, Schwung]
var _next_flying := 0


func build(game: Node, lane_colors: Array[Color]) -> void:
	_fx = Fx.of(game)
	hall = Hall.new()
	add_child(hall)
	hall.build(lane_colors)
	# Von vorn, damit man die Band auch sieht
	for side: float in [-1.0, 1.0]:
		_add_spot(Vector3(side * 8.5, 6.5, 4.0), Vector3(side * 5.0, 0.4, -7.0), Color(1.0, 0.9, 0.76), 5.0, 24.0)
		_add_spot(Vector3(side * 5.0, 6.5, -22.0), Vector3(side * 5.2, 0.0, -13.0), Color(0.72, 0.6, 1.0), 7.0, 30.0)
	_build_flying()


func _process(delta: float) -> void:
	_time += delta
	_sound_pause = maxf(0.0, _sound_pause - delta)
	for id: int in _members:
		_move_member(_members[id], delta)
	for entry: Array in _flying:
		if entry[2] <= 0.0:
			continue
		entry[2] -= delta
		var node: MeshInstance3D = entry[0]
		var t := 1.0 - float(entry[2]) / FLY_TIME
		node.visible = entry[2] > 0.0
		node.position = entry[3] + Vector3(entry[4] * t + sin(t * 9.0) * 0.12, 1.9 * t, 0)
		node.rotation.z = sin(t * 7.0) * 0.35
		node.scale = Vector3.ONE * minf(1.0, t * 7.0) * (1.0 - 0.3 * t)
		(entry[1] as StandardMaterial3D).albedo_color.a = 1.0 - t * t


# --- Rückmeldung -----------------------------------------------------------------------------------------

## Eigener Treffer auf der Taste an dieser Stelle.
func hit(at: Vector3, color: Color, perfect: bool) -> void:
	_fx.ring(at, color, 0.6)
	if perfect: # zweiter, engerer Ring: ein heller Funke in der Mitte
		_fx.ring(at, color.lightened(0.6), 0.34)


## Das Stück spielt gerade diese Taste (für alle gleich, egal wer trifft).
func strike(lane: int) -> void:
	hall.strike(lane)


## Neue Stufe der eigenen Serie: Der Saal blitzt auf.
func level_up(id: int, color: Color) -> void:
	hall.blink()
	if _members.has(id):
		_fx.ring(_members[id]["pos"], color, 2.2)


func set_mood(color: Color, energy: float) -> void:
	hall.set_mood(color, energy)


func finale(winners: Array) -> void:
	hall.set_mood(PartyTheme.GOLD, 1.0)
	hall.blink()
	hall.crowd.cheer(CHEER_TIME)
	if not winners.is_empty() and _members.has(winners[0]):
		hall.stage.spot(to_global(_members[winners[0]]["pos"]))


## Das Publikum jubelt eine Weile.
func cheer() -> void:
	hall.crowd.cheer(CHEER_TIME)
	if _sound_pause <= 0.0:
		_sound_pause = CHEER_SOUND_PAUSE
		Sfx.play("jubel", -11.0, 0.0, self)


func _build_flying() -> void:
	var poly := LowPoly.new()
	poly.rock(Vector3(0.12, 0.09, 0.05), Vector3(-0.1, 0, 0), Color.WHITE, 0.0, 8)
	poly.block(Vector3(0.035, 0.46, 0.035), Vector3(0.0, 0.22, 0), Color.WHITE)
	poly.block(Vector3(0.2, 0.06, 0.035), Vector3(0.08, 0.4, 0), Color.WHITE, Vector3(0, 0, -0.5))
	for i in FLYING:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var node := poly.commit(self, false) if i == 0 else (_flying[0][0] as MeshInstance3D).duplicate()
		if i > 0:
			add_child(node)
		node.material_override = mat
		node.visible = false
		_flying.append([node, mat, 0.0, Vector3.ZERO, 0.0])


## Aus dem Instrument steigt eine Note in Spielerfarbe.
func _fly(member: Dictionary) -> void:
	var entry: Array = _flying[_next_flying]
	_next_flying = (_next_flying + 1) % FLYING
	var side := signf(member["pos"].x)
	entry[2] = FLY_TIME
	entry[3] = member["pos"] + Vector3(side * 0.7, 1.1, 0.5)
	entry[4] = side * randf_range(0.1, 0.7)
	(entry[1] as StandardMaterial3D).albedo_color = (member["color"] as Color).lightened(0.35) * 1.3


# --- Band ------------------------------------------------------------------------------

## Figur aufnehmen, nachdem sie an ihrem Platz steht. number bestimmt das Instrument.
func add_member(id: int, character: Character, number: int) -> void:
	var color := NetworkManager.get_player_color(id)
	_build_podium(character.position, color)
	character.position.y += PODIUM
	_members[id] = { "node": character, "pos": character.position, "turn": character.rotation,
			"rock": 0.0, "stumble": 0.0, "color": color, "fly": 0.0 }
	match number % 4:
		0:
			_add_guitar(character, color)
		1:
			_add_drums(character, color)
		2:
			_add_keyboard(character, color)
		3:
			_add_microphone(character)


## Rundes Podest mit Goldrand und Leuchtring in Spielerfarbe.
func _build_podium(at: Vector3, color: Color) -> void:
	var poly := LowPoly.new()
	poly.cone(1.22, 1.16, PODIUM - 0.04, at, Hall.EBONY, 20)
	poly.cone(1.16, 1.16, 0.035, at + Vector3.UP * (PODIUM - 0.05), Hall.GOLD, 20)
	poly.cone(1.08, 1.08, 0.04, at + Vector3.UP * (PODIUM - 0.04), Color(0.3, 0.17, 0.2), 20)
	for k in 20:
		var a := TAU * (k + 0.5) / 20.0
		poly.block(Vector3(0.05, 0.07, 0.3), at + Vector3(cos(a) * 1.18, PODIUM * 0.45, sin(a) * 1.18), color.lightened(0.1), Vector3(0, -a, 0), true)
	poly.commit(self, false)


## Treffer: Die Figur rockt ein bisschen.
func rock(id: int) -> void:
	if _members.has(id) and _members[id]["stumble"] <= 0.0:
		_members[id]["rock"] = ROCK_TIME
		if _time >= _members[id]["fly"]:
			_members[id]["fly"] = _time + 0.35
			_fly(_members[id])


## Verpasst: Sie stolpert kurz.
func stumble(id: int) -> void:
	if _members.has(id) and _members[id]["stumble"] <= -STUMBLE_PAUSE:
		_members[id]["stumble"] = STUMBLE_TIME
		_members[id]["rock"] = 0.0


func _move_member(member: Dictionary, delta: float) -> void:
	member["rock"] = maxf(0.0, member["rock"] - delta)
	member["stumble"] = maxf(-STUMBLE_PAUSE, member["stumble"] - delta)
	var lift := 0.0
	var tilt := Vector3.ZERO
	if member["stumble"] > 0.0:
		var t: float = 1.0 - member["stumble"] / STUMBLE_TIME
		tilt.x = -sin(t * PI) * 0.55
		tilt.z = sin(t * TAU * 1.5) * 0.2
	elif member["rock"] > 0.0:
		var strength := minf(1.0, member["rock"] / 0.2)
		lift = absf(sin(_time * 9.0)) * 0.15 * strength
		tilt = Vector3(sin(_time * 18.0) * 0.06, 0.0, sin(_time * 9.0) * 0.12) * strength
	var node: Node3D = member["node"]
	node.position = member["pos"] + Vector3(0, lift, 0)
	node.rotation = member["turn"] + tilt


func _add_guitar(character: Character, color: Color) -> void:
	character.holds_item = true
	var guitar := Node3D.new()
	guitar.position = Vector3(0.05, 1.0, -0.42)
	guitar.rotation.z = 0.45
	character.add_child(guitar)
	var poly := LowPoly.new()
	var wood := color.darkened(0.25)
	var turn := Vector3(PI / 2.0, 0, 0)
	poly.cone(0.27, 0.27, 0.1, Vector3(-0.26, 0, -0.05), wood, 12, turn)
	poly.cone(0.21, 0.21, 0.1, Vector3(0.02, 0, -0.05), wood, 12, turn)
	poly.cone(0.2, 0.2, 0.02, Vector3(-0.24, 0, -0.07), Color(0.95, 0.92, 0.84), 12, turn)
	poly.block(Vector3(0.05, 0.2, 0.03), Vector3(-0.34, 0, -0.09), Hall.GOLD)
	poly.block(Vector3(0.05, 0.2, 0.03), Vector3(-0.12, 0, -0.09), Hall.EBONY)
	poly.block(Vector3(0.82, 0.075, 0.06), Vector3(0.5, 0, -0.03), Color(0.42, 0.26, 0.14))
	for k in 6:
		poly.block(Vector3(0.012, 0.08, 0.02), Vector3(0.22 + k * 0.11, 0, -0.065), Hall.GOLD)
	poly.block(Vector3(0.2, 0.14, 0.06), Vector3(0.98, 0, -0.02), wood.darkened(0.35))
	for k in 3:
		poly.block(Vector3(0.03, 0.2, 0.03), Vector3(0.92 + k * 0.06, 0, -0.02), Color(0.8, 0.8, 0.85))
	poly.commit(guitar)


func _add_drums(character: Character, color: Color) -> void:
	var poly := LowPoly.new()
	var skin := Color(0.95, 0.93, 0.88)
	var shell := color.darkened(0.2)
	var chrome := Color(0.72, 0.72, 0.8)
	var turn := Vector3(PI / 2.0, 0, 0)
	poly.cone(0.4, 0.4, 0.4, Vector3(0, 0.42, -0.95), shell, 18, turn)
	poly.cone(0.42, 0.42, 0.05, Vector3(0, 0.42, -0.98), Hall.GOLD, 18, turn)
	poly.cone(0.36, 0.36, 0.05, Vector3(0, 0.42, -1.0), skin, 18, turn)
	poly.cone(0.17, 0.17, 0.02, Vector3(0, 0.42, -1.01), color, 5, turn) # Stern der Band
	for side: float in [-1.0, 1.0]:
		poly.cone(0.22, 0.23, 0.24, Vector3(side * 0.5, 0.64, -0.65), shell, 14)
		poly.cone(0.245, 0.245, 0.03, Vector3(side * 0.5, 0.86, -0.65), Hall.GOLD, 14)
		poly.cone(0.21, 0.21, 0.02, Vector3(side * 0.5, 0.88, -0.65), skin, 14)
		poly.cone(0.02, 0.02, 0.64, Vector3(side * 0.5, 0, -0.65), chrome, 5)
		poly.cone(0.3, 0.05, 0.05, Vector3(side * 0.86, 1.14, -0.75), Color(0.98, 0.8, 0.32), 16, Vector3(0.18, 0, side * 0.12))
		poly.cone(0.018, 0.018, 1.16, Vector3(side * 0.86, 0, -0.75), chrome, 5)
		poly.cone(0.16, 0.03, 0.05, Vector3(side * 0.86, 0, -0.75), chrome, 6)
	poly.commit(character)


func _add_keyboard(character: Character, color: Color) -> void:
	character.holds_item = true
	var poly := LowPoly.new()
	poly.block(Vector3(1.36, 0.14, 0.46), Vector3(0, 0.94, -0.6), color.darkened(0.35))
	poly.block(Vector3(1.4, 0.04, 0.5), Vector3(0, 0.86, -0.6), Hall.GOLD)
	poly.block(Vector3(1.2, 0.02, 0.24), Vector3(0, 1.02, -0.52), Color(0.96, 0.95, 0.91))
	for k in 14:
		if k % 7 not in [2, 6]:
			poly.block(Vector3(0.05, 0.03, 0.14), Vector3(-0.51 + k * 0.086, 1.04, -0.56), Hall.EBONY)
	for k in 4:
		poly.block(Vector3(0.07, 0.03, 0.05), Vector3(-0.4 + k * 0.13, 1.03, -0.75), [Color(1, 0.4, 0.4), Color(1, 0.85, 0.4), Color(0.4, 1, 0.6),
				Color(0.4, 0.7, 1)][k], Vector3.ZERO, true)
	for side: float in [-1.0, 1.0]: # gekreuzte Beine
		poly.block(Vector3(0.06, 1.1, 0.06), Vector3(side * 0.02, 0.45, -0.6 + side * 0.04), Color(0.2, 0.19, 0.24), Vector3(0, 0, side * 0.7))
	poly.commit(character)


func _add_microphone(character: Character) -> void:
	var poly := LowPoly.new()
	var metal := Color(0.7, 0.7, 0.78)
	poly.cone(0.24, 0.2, 0.05, Vector3(0.1, 0, -0.55), Hall.EBONY, 14)
	poly.cone(0.022, 0.022, 1.3, Vector3(0.1, 0.05, -0.55), metal, 6)
	poly.cone(0.045, 0.07, 0.16, Vector3(0.1, 1.28, -0.52), Hall.EBONY, 8)
	poly.rock(Vector3(0.1, 0.11, 0.1), Vector3(0.1, 1.48, -0.51), Color(0.82, 0.82, 0.88), 0.0, 9)
	poly.cone(0.108, 0.108, 0.03, Vector3(0.1, 1.45, -0.51), Hall.GOLD, 9)
	poly.commit(character)


func _add_spot(from: Vector3, to: Vector3, color: Color, energy: float, angle: float) -> void:
	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.spot_range = 26.0
	light.spot_angle = angle
	light.shadow_enabled = false
	add_child(light)
	light.look_at_from_position(from, to)
