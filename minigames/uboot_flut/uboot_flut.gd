extends Minigame
## Leck im U-Boot: Alle sind in einem sinkenden U-Boot mit vier Räumen hintereinander (Torpedoraum,
## Mannschaftsquartier, Kommandozentrale, Maschinenraum), verbunden durch kurze Gänge. Jede Runde
## heult der Alarm, rotes Licht flackert, ein Countdown läuft: Jeder läuft in einen Raum. Bei null
## gehen die Luken zu, und zufällig läuft ein Raum voll (jede zweite Runde zwei, nie alle). Wer
## dort steht oder in keinem Raum (im Gang), ist raus. Dann pumpen die Lenzpumpen das Wasser ab,
## die Luken gehen auf, die nächste Runde beginnt. Der Letzte gewinnt; erwischt es alle Übrigen
## zugleich, gewinnen sie gemeinsam. Regeln: uboot_rules.gd, Aussehen: uboot_look.gd.
##
## Server: sagt die Runden an, liest beim Schließen die Positionen, lost die Räume aus, entscheidet,
## wer raus ist, und beendet das Spiel. Clients: steuern ihre Figur, zeigen Alarm und Wasser.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Look := preload("res://minigames/uboot_flut/uboot_look.gd")
const UbootHud := preload("res://minigames/uboot_flut/uboot_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const BotLevel := preload("res://core/bot_level.gd")

## Pause vor der ersten Runde.
const START_DELAY := 2.5
## Luken zu bis Wasser oben: so lange steigt es, dann bleibt es kurz stehen.
const FLOOD_RISE := 2.2
const FLOOD_HOLD := 1.8
## Lenzpumpen: so lange sinkt das Wasser, dann gehen die Luken auf.
const DRAIN_TIME := 2.5
## Luken fahren so schnell (Sekunden für ganz auf oder zu).
const HATCH_TIME := 0.45
## Nach dem Siegtext: so lange bleibt das Ergebnis stehen, bevor das Framework weitermacht.
const END_DELAY := 2.5

enum Phase { WAITING, COUNTDOWN, FLOODING, DRAINING, OVER }

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: CanvasLayer = $HUD

var _look := Look.new()
var _camera: ThirdPersonCamera
var _running := false
var _phase := Phase.WAITING
var _round := 0
var _countdown := 0.0
var _timer := 0.0
## Noch dabei (auf allen Rechnern gepflegt).
var _alive: Array[int] = []
## Diese Runde geflutete Räume.
var _flooded: Array[int] = []
## Wasserstand 0..1 der Becken (je Raum, dann je Gang) und Lukenstellung 0 (zu) .. 1 (auf)
var _water_level: Array[float] = []
var _hatch_open := 1.0
var _spectate_index := 0
var _siren: AudioStreamPlayer
## Figuren, die gerade untergehen (ID -> Restzeit bis unsichtbar)
var _sinking: Dictionary = {}

# Nur Server
var _alive_before: Array[int] = []
var _out_round: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _ending := false

# Bot (nur auf dem eigenen Rechner)
var _bot_rng := RandomNumberGenerator.new()
var _bot_room := -1
var _bot_point := Vector3.ZERO
var _bot_wait := 0.0

# Anzeigen
var _overlay: ColorRect
var _under: ColorRect # Kamera unter Wasser
var _title_label: Label
var _countdown_label: Label
var _status_label: Label
var _room_label: Label
var _hint_label: Label
var _center_label: Label
var _feed: VBoxContainer
var _boat: UbootHud.Boat
var _heads: HudKit.Heads


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_look.build($World)
	for i in _look.waters.size():
		_water_level.append(0.0)
	_alive = p_players.duplicate()
	_rng.randomize()
	_bot_rng.randomize()
	var positions := Rules.start_positions(p_players.size())
	var facings: Array[float] = []
	for pos in positions:
		facings.append(PI / 2.0 if pos.z < 0.0 else -PI / 2.0)
	_avatars.spawn(p_players, positions, facings)
	if _avatars.local_avatar and _avatars.local_avatar.bot:
		_avatars.local_avatar.bot_brain = _bot_brain
	_build_hud()
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.distance = 4.5
		_camera.pitch = -0.35
		add_child(_camera)
		var own := _avatars.local_avatar
		if own:
			_camera.target = own
			_camera.yaw = own.facing
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
	_update_hud()


func start() -> void:
	_running = true
	MinigameMusic.play(self, MinigameMusic.SUBMARINE, -8.9) # lauter abgemischt (-4,5 dB), dazu 40 % leiser (-4,4 dB)
	_timer = START_DELAY
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_eliminate([id])
	_alive_before.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)
	if _phase != Phase.OVER and players.size() > 1 and _alive.size() <= 1:
		_end_game(_alive.duplicate())


## Zeitlimit des Frameworks: Wer noch dabei ist, gewinnt gemeinsam.
func force_finish() -> void:
	if not _ending:
		_ending = true
		finish(make_ranking(Rules.scores(players, _out_round, _alive)))


func _physics_process(delta: float) -> void:
	if _running and is_server() and not _ending:
		_server_tick(delta)
	if _phase == Phase.COUNTDOWN:
		var before := _countdown
		_countdown = maxf(0.0, _countdown - delta)
		if not NetworkManager.is_dedicated_server():
			Sfx.countdown(before, _countdown, self)
	_animate(delta)
	_update_camera()
	_update_hud()


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	match _phase:
		Phase.WAITING, Phase.DRAINING:
			_timer -= delta
			if _timer <= 0.0:
				_begin_round()
		Phase.COUNTDOWN:
			if _countdown <= 0.0:
				_close_hatches()
		Phase.FLOODING:
			_timer -= delta
			if _timer <= 0.0:
				_finish_round()


func _begin_round() -> void:
	var round_number := _round + 1
	var seconds := Rules.countdown_for(round_number)
	_alive_before.assign(_alive)
	_on_round(round_number, seconds)
	rpc_clients(&"_rpc_round", round_number, seconds)


## Countdown abgelaufen: Positionen lesen, Räume auslosen, wer falsch steht, ist raus.
func _close_hatches() -> void:
	var flooded := Rules.pick_flooded(_round, _rng)
	var positions := {}
	for id in _alive:
		positions[id] = _avatars.get_raw_position(id)
	var caught := Rules.caught(positions, flooded)
	_phase = Phase.FLOODING
	_timer = FLOOD_RISE + FLOOD_HOLD
	var counts: Array[int] = [0, 0, 0, 0, 0] # je Raum, zuletzt: in keinem
	for id: int in positions:
		counts[Rules.room_at(positions[id])] += 1 # -1 zählt zuletzt
	NetworkManager.log_info("U-Boot: Runde %d, verteilt %s (in keinem Raum: %d), geflutet: %s, raus: %s" % [_round,
			"/".join(counts.slice(0, 4).map(str)), counts[4], Rules.flooded_text(flooded), ", ".join(caught.map(get_player_name))])
	_on_flood(flooded)
	rpc_clients(&"_rpc_flood", flooded)
	_eliminate(caught)


func _finish_round() -> void:
	var result := Rules.resolve_round(_alive_before, _alive)
	if result["over"]:
		var winners: Array[int] = []
		winners.assign(result["winners"])
		_end_game(winners)
		return
	_phase = Phase.DRAINING
	_timer = DRAIN_TIME
	_on_drain()
	rpc_clients(&"_rpc_drain")


func _eliminate(ids: Array[int]) -> void:
	if ids.is_empty():
		return
	for id in ids:
		_out_round[id] = _round
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game(winners: Array[int]) -> void:
	if _ending:
		return
	_ending = true
	var present: Array[int] = []
	for id in winners:
		if NetworkManager.players.has(id):
			present.append(id)
	_on_game_over(present)
	rpc_clients(&"_rpc_game_over", present)
	var score := Rules.scores(players, _out_round, present)
	get_tree().create_timer(END_DELAY).timeout.connect(func() -> void:
		finish(make_ranking(score)))


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round(round_number: int, seconds: float) -> void:
	_on_round(round_number, seconds)


@rpc("authority", "call_remote", "reliable")
func _rpc_flood(flooded: Array) -> void:
	var typed: Array[int] = []
	typed.assign(flooded)
	_on_flood(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_drain() -> void:
	_on_drain()


@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_sinking.erase(id)
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_round(round_number: int, seconds: float) -> void:
	_round = round_number
	_countdown = seconds
	_phase = Phase.COUNTDOWN
	_flooded.clear()
	_center_label.text = ""
	_bot_room = -1
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_siren = Sfx.play("sirene", -9.0, 0.0, self)
	if round_number > 1:
		Sfx.play("schieben", -14.0, 0.05, self)


func _on_flood(flooded: Array[int]) -> void:
	_phase = Phase.FLOODING
	_flooded = flooded
	_look.deko.set_flooding(flooded)
	NetworkManager.log_info("U-Boot-Flut Runde %d: %s" % [_round, ",".join(flooded.map(str))])
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	_siren = null
	_center_label.text = "Wasser im %s!" % " und im ".join(flooded.map(func(i: int) -> String: return Rules.ROOMS[i]))
	Sfx.play("schieben", -8.0, 0.05, self, 0.8)
	Sfx.play("platsch", -6.0, 0.05, self)
	Sfx.play("zischen", -10.0, 0.05, self, 0.7)
	if _camera:
		_camera.kick(0.35)


func _on_drain() -> void:
	_phase = Phase.DRAINING
	_look.deko.set_flooding([])
	_center_label.text = ""
	Sfx.play("zischen", -14.0, 0.05, self, 1.2)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		var avatar := _avatars.get_avatar(id)
		var where := Rules.room_at(avatar.global_position) if avatar else -1
		_add_feed("%s %s" % [get_player_name(id), "stand im Gang" if where < 0 else "ist abgesoffen"])
		Sfx.play("versinken", -12.0 if id == local_id() else -22.0, 0.05, self)
		_sinking[id] = FLOOD_RISE * 0.8
		if avatar and avatar.is_local:
			avatar.controls_enabled = false


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_ending = true
	_phase = Phase.OVER
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	NetworkManager.log_info("U-Boot-Ende Runde %d: %s" % [_round, ", ".join(names)])
	if names.is_empty():
		_center_label.text = "Das U-Boot ist voll Wasser!"
	elif names.size() == 1:
		_center_label.text = "%s überlebt!" % names[0]
	else:
		_center_label.text = "Alle auf einmal erwischt!\nGemeinsamer Sieg:\n%s" % ", ".join(names)


# --- Darstellung --------------------------------------------------------------------

## Wasser, Luken, Licht und untergehende Figuren nachführen (auf allen Rechnern).
func _animate(delta: float) -> void:
	if _look.waters.is_empty():
		return
	var closed := _phase == Phase.FLOODING or (_phase == Phase.DRAINING and _timer > HATCH_TIME) \
			or (_phase == Phase.OVER and not _flooded.is_empty())
	_hatch_open = move_toward(_hatch_open, 0.0 if closed else 1.0, delta / HATCH_TIME)
	for hatch in _look.hatches:
		Look.set_hatch(hatch, _hatch_open)
	var rooms := Rules.ROOMS.size()
	for i in _look.waters.size():
		var full := (_phase == Phase.FLOODING or _phase == Phase.OVER) and (i >= rooms or _flooded.has(i))
		var speed := 1.0 / (FLOOD_RISE if full else DRAIN_TIME * 0.8)
		_water_level[i] = move_toward(_water_level[i], 1.0 if full else 0.0, delta * speed)
		var height := Look.WATER_FULL if i < rooms else Look.HATCH_HEIGHT - 0.1
		var wobble := sin(Time.get_ticks_msec() * 0.004 + i) * 0.05 if _water_level[i] > 0.05 else 0.0
		Look.set_water(_look.waters[i], _water_level[i] * height + wobble)
	# Licht: im Countdown flackert das rote Alarmlicht, das weiße wird schwach
	var t := Time.get_ticks_msec() / 1000.0
	var alarm := _phase == Phase.COUNTDOWN or _phase == Phase.FLOODING
	var pulse := 0.5 + 0.5 * sin(t * 9.0)
	var flicker := 1.0 if fmod(t * 7.3, 1.0) > 0.15 else 0.3
	for light in _look.red_lights:
		light.light_energy = (2.2 * pulse * flicker) if alarm else 0.0
	for light in _look.white_lights:
		light.light_energy = (0.9 * flicker) if alarm else 2.1
	_look.alarm_material.emission_energy_multiplier = 4.0 * pulse if alarm else 0.2
	if _overlay:
		_overlay.color.a = 0.13 * pulse if _phase == Phase.COUNTDOWN else 0.0
	if _camera and _under:
		var room := Rules.room_at(_camera.global_position)
		var below := room >= 0 and _camera.global_position.y < _water_level[room] * Look.WATER_FULL
		_under.color.a = move_toward(_under.color.a, 0.38 if below else 0.0, delta * 3.0)
	# Erwischte gehen unter und verschwinden
	for id: int in _sinking.keys():
		_sinking[id] -= delta
		if _sinking[id] <= 0.0:
			_sinking.erase(id)
			var avatar := _avatars.get_avatar(id)
			if avatar:
				avatar.visible = false


func _update_camera() -> void:
	if _camera == null:
		return
	var own := _avatars.local_avatar
	if own and (_alive.has(own.player_id) or _sinking.has(own.player_id)):
		own.camera_yaw = _camera.yaw
		_camera.target = own
		return
	if _alive.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var watched := _alive[posmod(_spectate_index, _alive.size())]
	var target := _avatars.get_avatar(watched)
	show_spectating(watched)
	if target and _camera.target != target:
		_camera.target = target
		_camera.snap_to_target()


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(1.0, 0.05, 0.02, 0.0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_overlay)
	_under = ColorRect.new()
	_under.color = Color(0.02, 0.42, 0.6, 0.0)
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_under)
	_title_label = _label(30, Color(1.0, 0.35, 0.3))
	PartyTheme.make_title(_title_label, 30, Color(1.0, 0.5, 0.42))
	_place(_title_label, 0.5, 0.0, -400, 14, 400, 60)
	_countdown_label = _label(72, Color.WHITE)
	PartyTheme.make_title(_countdown_label, 74, Color.WHITE)
	_place(_countdown_label, 0.5, 0.0, -120, 58, 120, 150)
	_status_label = _label(24, Color.WHITE)
	PartyTheme.make_title(_status_label, 22)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(_status_label, 0.0, 0.0, 20, 16, 420, 52)
	_center_label = _label(48, Color.WHITE)
	PartyTheme.make_title(_center_label, 44)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_center_label, 0.5, 0.5, -560, -190, 560, 40)
	_room_label = _label(26, Color.WHITE)
	_place(_room_label, 0.5, 1.0, -500, -146, 500, -110)
	_hint_label = _label(20, Color(0.9, 0.9, 0.9))
	_place(_hint_label, 0.5, 1.0, -600, -176, 600, -146)
	var kit := HudKit.make(self)
	_boat = UbootHud.Boat.new()
	kit.add(_boat, HudKit.BOTTOM)
	_heads = HudKit.Heads.new()
	_heads.max_width = 470.0 # neben dem Countdown bleiben
	kit.add(_heads, HudKit.TOP_LEFT, Vector2(0, 38))
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_feed, 1.0, 0.0, -420, 70, -20, 360)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", maxi(6, size / 5))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Control an einem Ankerpunkt (ax, ay als Anteil des Bildschirms) mit festen Abständen.
func _place(node: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
	node.anchor_left = ax
	node.anchor_right = ax
	node.anchor_top = ay
	node.anchor_bottom = ay
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom
	_hud.add_child(node)


func _update_hud() -> void:
	if _status_label == null:
		return
	match _phase:
		Phase.COUNTDOWN:
			_title_label.text = "TAUCHALARM! Ab in einen Raum!"
		Phase.FLOODING:
			_title_label.text = "Luken dicht!"
		Phase.DRAINING:
			_title_label.text = "Lenzpumpen laufen …"
		_:
			_title_label.text = ""
	_countdown_label.text = str(ceili(_countdown)) if _phase == Phase.COUNTDOWN else ""
	_status_label.text = "Runde %d · %d von %d übrig" % [maxi(_round, 1), _alive.size(), players.size()]
	_countdown_label.add_theme_color_override("font_color", HudKit.RED if _countdown < 5.0 else Color.WHITE)
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _alive.has(id)))
	# Wie viele stehen in welchem Raum?
	var rooms: Array = [[], [], [], []]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			var room := Rules.room_at(avatar.global_position)
			if room >= 0:
				rooms[room].append([NetworkManager.get_player_color(id), id == local_id()])
	var own := _avatars.local_avatar
	var own_room := -2
	if own and _alive.has(own.player_id):
		own_room = Rules.room_at(own.global_position)
	var water: Array = []
	for i in Rules.ROOMS.size():
		water.append(snappedf(_water_level[i], 0.02) if _flooded.has(i) else 0.0)
	_boat.set_state({ "rooms": rooms, "own": own_room, "water": water })
	if own_room >= 0:
		_room_label.text = "Du bist im %s" % Rules.ROOMS[own_room]
		_room_label.add_theme_color_override("font_color", Color.WHITE)
	elif own_room == -1 and _phase != Phase.OVER:
		_room_label.text = "Du stehst in keinem Raum!"
		_room_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
	else:
		_room_label.text = ""
	var spectating := own == null or not _alive.has(own.player_id)
	if _phase == Phase.OVER:
		_hint_label.text = ""
	elif spectating and not _alive.is_empty():
		var watched := get_player_name(_alive[posmod(_spectate_index, _alive.size())])
		var prefix := "Du bist raus!" if own else "Du schaust zu."
		_hint_label.text = Keybinds.fill("%s Du siehst %s zu  –  {spectate_prev} / {spectate_next}: wechseln" % [prefix, watched])
	elif not _running or _phase == Phase.WAITING:
		_hint_label.text = "Gleich heult der Alarm: Lauf dann in einen der vier Räume, nicht in den Gang!"
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not NetworkManager.is_dedicated_server():
		_hint_label.text = "Klicken, um die Kamera mit der Maus zu steuern"
	else:
		_hint_label.text = ""


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color.WHITE)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


# --- Testbots (--bot) --------------------------------------------------------------

## Sucht sich nach dem Alarm (nach einer kurzen Bedenkzeit) zufällig einen Raum aus, läuft durch
## die Gangmitte hin und bleibt im freien Mittelstreifen stehen.
func _bot_brain(pos: Vector3) -> Vector2:
	if _phase != Phase.COUNTDOWN:
		return Vector2.ZERO
	if _bot_room < 0:
		var here := Rules.room_at(pos)
		# Ab und zu bleibt der Bot, wo er ist; sonst irgendein Raum
		_bot_room = here if here >= 0 and _bot_rng.randf() < 0.3 else _bot_rng.randi_range(0, Rules.ROOMS.size() - 1)
		_bot_point = Rules.room_center(_bot_room) + Vector3(_bot_rng.randf_range(-3.0, 3.0), 0,
				_bot_rng.randf_range(-1.6, 1.6))
		_bot_wait = BotLevel.reaction(_bot_rng.randf_range(0.5, 3.0))
	if _bot_wait > 0.0:
		_bot_wait -= get_physics_process_delta_time()
		return Vector2.ZERO
	var to_point := Vector2(_bot_point.x - pos.x, _bot_point.z - pos.z)
	if Rules.room_at(pos) == _bot_room:
		return Vector2.ZERO if to_point.length() < 0.4 else to_point.normalized()
	# Erst auf die Mittellinie (dort sind die Luken), dann am Boot entlang
	if absf(pos.z) > 0.5:
		return Vector2(0.0, -signf(pos.z))
	return Vector2(signf(to_point.x), -pos.z).normalized()
