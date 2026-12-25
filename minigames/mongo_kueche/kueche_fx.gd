extends Node3D
## Mongo-Küche: Kochen hören und sehen. Wer schneidet, hackt mit Messer und Arm im Takt, dazu Ton und Schnipsel in
## Zutatfarbe. Fleisch in der Pfanne brutzelt und spritzt, gar steigt Dampf auf, verbrannt schwarzer Rauch.
## An der Ausgabe klingelt es. Nur Darstellung: Alles folgt aus items, working und dem Fortschritt des Spiels.
## Töne kommen nur aus der Küche, die man gerade sieht. Dedizierter Server und Bots ohne Fenster haben nichts davon.
##
## Läuft nach den Figuren (process_priority), denn die stellen ihre Arme in jedem Bild selbst.

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")
const Look := preload("res://minigames/mongo_kueche/kueche_look.gd")
const Toene := preload("res://minigames/mongo_kueche/kueche_toene.gd")

## Sekunden je Hieb
const BEAT := 0.26
## Anteil des Takts, in dem der Arm ausholt; danach saust er herunter
const LIFT := 0.62
const ARM_UP := 2.15
const ARM_DOWN := 1.12
const CHIP_TIME := 0.45

## Für Tests: Hiebe und Klingeln bisher
var hits := 0
var rings := 0

var _game: Node
var _toene := Toene.new()
var _boards: Dictionary = {} # Vector2i(Küche, Station) -> { "chips": [2 Teilchen], "next", "sound", "slot", "squash" }
var _stoves: Dictionary = {} # Vector2i(Küche, Station) -> { "fat", "steam", "smoke", "sound", "slot", "state" }
var _cooks: Dictionary = {} # Spieler-ID -> { "knife", "beat", "weight" }

static var _meshes: Dictionary = {}
static var _fade: Gradient
static var _grow: Curve


## Baut alles einmal beim Laden. null, wo niemand zusieht oder zuhört.
static func make(game: Node) -> Node3D:
	if NetworkManager.is_dedicated_server() \
			or (NetworkManager.mode == NetworkManager.Mode.CLIENT and DisplayServer.get_name() == "headless"):
		return null
	var fx: Node3D = new()
	fx.name = "KuecheFx"
	fx._game = game
	fx.process_priority = 100
	_make_shared()
	game.add_child(fx)
	fx._build()
	return fx


func _build() -> void:
	for k: int in _game._kitchens.size():
		for s: int in _game.stations.size():
			var slot: Node3D = _game._kitchens[k]["stations"][s]
			var station: Node3D = slot.get_parent()
			match _game.stations[s]["type"]:
				R.Station.BOARD:
					_boards[Vector2i(k, s)] = { "chips": [_chips(station), _chips(station)], "next": 0,
							"sound": _speaker(station, _toene.hacken(), -5.0), "slot": slot, "squash": 0.0 }
				R.Station.STOVE:
					var sound := _speaker(station, _toene.brutzeln(), -15.0)
					sound.pitch_scale = 0.94 + 0.05 * (s % 3) # nebeneinander nicht im Gleichklang
					_stoves[Vector2i(k, s)] = { "fat": _fat(station), "steam": _cloud(station, Color(1, 1, 1, 0.75), 14),
							"smoke": _cloud(station, Color(0.07, 0.06, 0.06, 0.95), 18), "sound": sound, "slot": slot, "state": "" }


func _process(delta: float) -> void:
	if not _game._is_cooking():
		return
	for id: int in _game.kitchen_of:
		_update_cook(id, delta)
	for key: Vector2i in _boards:
		var board: Dictionary = _boards[key]
		board["squash"] = maxf(0.0, board["squash"] - delta * 9.0)
		var flat: float = board["squash"]
		(board["slot"] as Node3D).scale = Vector3(1.0 + 0.12 * flat, 1.0 - 0.3 * flat, 1.0 + 0.12 * flat)
	for key: Vector2i in _stoves:
		_update_stove(key)


## Rundenende: Herde aus, Messer weg.
func stop() -> void:
	for id: int in _cooks:
		_put_away(id)
	for stove: Dictionary in _stoves.values():
		stove["state"] = ""
		for part: String in ["fat", "steam", "smoke"]:
			(stove[part] as CPUParticles3D).emitting = false
		(stove["sound"] as AudioStreamPlayer3D).stop()
	for board: Dictionary in _boards.values():
		(board["slot"] as Node3D).scale = Vector3.ONE


## Klingel an der Ausgabe: zweimal hell anschlagen.
func bell(at: Vector3) -> void:
	rings += 1
	var strike := func(volume: float) -> void: Sfx.play_at("lampe_ton", at, volume, 14.0, 0.0, 4.0)
	strike.call(1.0)
	var tween := create_tween()
	tween.tween_interval(0.17)
	tween.tween_callback(strike.bind(-1.0))


# --- Schneiden ----------------------------------------------------------------------------------

func _update_cook(id: int, delta: float) -> void:
	var s: int = _game.chopping_at(id)
	var avatar: PlayerAvatar = _game._avatars.get_avatar(id)
	if s < 0 or avatar == null:
		if _cooks.has(id):
			_put_away(id)
		return
	if not _cooks.has(id) or not is_instance_valid(_cooks[id]["knife"]):
		_cooks[id] = { "knife": _knife(avatar.character), "beat": 0.0, "weight": 0.0 }
	var cook: Dictionary = _cooks[id]
	(cook["knife"] as Node3D).visible = true
	cook["beat"] += delta / BEAT
	cook["weight"] = minf(1.0, cook["weight"] + delta * 10.0)
	if cook["beat"] >= 1.0:
		cook["beat"] = fposmod(cook["beat"], 1.0)
		_hit(Vector2i(_game.kitchen_of[id], s))
	if avatar.character.is_emoting():
		return # das Emote hat die Arme
	var beat: float = cook["beat"]
	var lift := smoothstep(0.0, LIFT, beat) if beat < LIFT else 1.0 - pow((beat - LIFT) / (1.0 - LIFT), 2.0)
	var weight: float = cook["weight"]
	var right: Node3D = avatar.character._arm_r
	right.rotation.x = lerpf(right.rotation.x, lerpf(ARM_DOWN, ARM_UP, lift), weight)
	right.rotation.z = lerpf(right.rotation.z, -0.12, weight)
	if not avatar.character.holds_item: # die linke Hand hält die Zutat fest
		var left: Node3D = avatar.character._arm_l
		left.rotation.x = lerpf(left.rotation.x, 1.2, weight)
		left.rotation.z = lerpf(left.rotation.z, 0.3, weight)


func _hit(key: Vector2i) -> void:
	hits += 1
	var board: Dictionary = _boards.get(key, {})
	if board.is_empty():
		return
	board["squash"] = 1.0
	var chips: CPUParticles3D = board["chips"][board["next"]]
	board["next"] = 1 - board["next"]
	chips.color = Look.COLORS.get(R.ingredient_of(_game.items[key.x][key.y]), Color.WHITE)
	chips.restart()
	if key.x == _game._cam_kitchen:
		var sound: AudioStreamPlayer3D = board["sound"]
		sound.pitch_scale = randf_range(0.92, 1.1)
		sound.play()


func _put_away(id: int) -> void:
	var knife: Variant = _cooks[id]["knife"]
	if is_instance_valid(knife):
		knife.visible = false
	_cooks[id]["beat"] = 0.0
	_cooks[id]["weight"] = 0.0


## Messer in der rechten Hand. Der Arm zeigt nach -y, bei gestrecktem Arm ist +z unten (die Schneide).
func _knife(character: Character) -> Node3D:
	var knife := Node3D.new()
	knife.name = "Messer"
	character._arm_r.add_child(knife)
	Look.box(knife, Vector3(0, -0.62, 0.0), Vector3(0.09, 0.2, 0.1), Look.mat(Color(0.75, 0.2, 0.18)))
	Look.box(knife, Vector3(0, -0.96, 0.04), Vector3(0.05, 0.5, 0.2), Look.mat(Color(0.88, 0.92, 0.97), 0.3))
	return knife


# --- Braten -------------------------------------------------------------------------------------

func _update_stove(key: Vector2i) -> void:
	var stove: Dictionary = _stoves[key]
	var item: String = _game.items[key.x][key.y]
	var state := R.state_of(item) if R.COOK.has(R.ingredient_of(item)) else ""
	var heard: bool = key.x == _game._cam_kitchen
	if state != stove["state"]:
		var before: String = stove["state"]
		stove["state"] = state
		(stove["fat"] as CPUParticles3D).emitting = state == "r" or state == "b"
		(stove["steam"] as CPUParticles3D).emitting = state == "b"
		(stove["smoke"] as CPUParticles3D).emitting = state == "v"
		(stove["slot"] as Node3D).position.x = 0.0
		if heard and (state == "r" or (state == "v" and before == "b")): # hineingelegt bzw. angebrannt
			Sfx.play_at("zischen", (stove["slot"] as Node3D).global_position, -9.0 if state == "r" else -4.0, 12.0,
					0.05, 1.3 if state == "r" else 0.8)
	var frying := state == "r" or state == "b"
	var sound: AudioStreamPlayer3D = stove["sound"]
	if frying and heard and not sound.playing:
		sound.play()
	elif sound.playing and not (frying and heard):
		sound.stop()
	if frying: # das Fleisch zittert im Fett
		sound.volume_db = -15.0 if state == "r" else -12.0
		(stove["slot"] as Node3D).position.x = sin(Time.get_ticks_msec() / 1000.0 * 38.0 + key.y) * 0.012


# --- Bauteile -----------------------------------------------------------------------------------

func _speaker(parent: Node3D, stream: AudioStream, volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = Sfx.BUS
	player.volume_db = volume
	player.max_db = volume
	player.unit_size = 12.0
	player.position = Vector3(0, 1.0, 0)
	parent.add_child(player)
	return player


## Teilchen über einer Station, noch aus (one_shot und emitting vor add_child, sonst pufft es am Ursprung).
func _particles(parent: Node3D, mesh: String, amount: int, lifetime: float, height: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount if Settings.quality > 0 else maxi(3, amount / 2)
	p.lifetime = lifetime
	p.mesh = _meshes[mesh]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, height, 0)
	p.direction = Vector3.UP
	parent.add_child(p)
	return p


func _chips(parent: Node3D) -> CPUParticles3D:
	var p := _particles(parent, "chip", 9, CHIP_TIME, 1.1)
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 60.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.9
	p.gravity = Vector3(0, -13, 0)
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	return p


func _fat(parent: Node3D) -> CPUParticles3D:
	var p := _particles(parent, "drop", 10, 0.4, 1.1)
	p.color = Color(1.0, 0.85, 0.4)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.14
	p.spread = 45.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0, -11, 0)
	return p


## Dampf bzw. Rauch: Wölkchen steigen auf, werden größer und durchsichtig.
func _cloud(parent: Node3D, color: Color, amount: int) -> CPUParticles3D:
	var p := _particles(parent, "puff", amount, 1.5, 1.25)
	p.color = color
	p.color_ramp = _fade
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	p.spread = 12.0
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.15, 0.3, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _grow
	return p


static func _make_shared() -> void:
	if not _meshes.is_empty():
		return
	# Beleuchtet, unbeleuchtet und durchsichtig, je mit Farbe je Teilchen: alle drei kennt core/shader_warmup.gd
	var lit := StandardMaterial3D.new()
	lit.vertex_color_use_as_albedo = true
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var soft: StandardMaterial3D = plain.duplicate()
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chip := BoxMesh.new()
	chip.size = Vector3(0.17, 0.08, 0.12)
	chip.material = lit
	var drop := BoxMesh.new()
	drop.size = Vector3(0.065, 0.065, 0.065)
	drop.material = plain
	var puff := SphereMesh.new()
	puff.radius = 0.27
	puff.height = 0.54
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = soft
	_meshes = { "chip": chip, "drop": drop, "puff": puff }
	_fade = Gradient.new()
	_fade.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	_fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	_grow = Curve.new()
	_grow.add_point(Vector2(0, 0.45))
	_grow.add_point(Vector2(1, 1))
