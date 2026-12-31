extends Minigame
## Chaos-Minigolf: Alle spielen gleichzeitig dieselbe Bahn, drei Bahnen nacheinander. Karte je Runde
## per round_seed (oder --map): Wiese (Windmühle, Looping, Lava), Reichstag oder Drachenschloss (je
## drei von sechs Bahnen, erst draußen, dann drinnen). Die Bälle stoßen sich gegenseitig weg. Wer einlocht,
## schaut zu; eine Bahn endet, wenn alle drin sind (oder keine Schläge mehr haben) oder die Zeit um ist. Wenigste Schläge gewinnt.
## Regeln und Physik: golf_course.gd, Aussehen: golf_look.gd.
##
## Netzwerk: Der Server rechnet alle Bälle (golf_course.gd, mit Regeln) und schickt alle 50 ms den
## Zustand. Ein Schlag geht per rpc_server an den Server, der ihn prüft und an alle verteilt.
## Clients rechnen die Bälle zwischen den Zuständen mit derselben Physik voraus (ohne Regeln) und
## gleichen sanft an; Loch, Lava und Looping melden nur die Ereignisse des Servers.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")
const Look := preload("res://minigames/chaos_minigolf/golf_look.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Phase { WAIT, PLAY, BREAK, OVER }

const SEND_INTERVAL := 0.05
## Pause zwischen den Bahnen (Zwischenstand) und nach der letzten.
const BREAK_TIME := 4.5
const OVER_TIME := 4.0
## Kraftanzeige: einmal hoch und runter in so vielen Sekunden.
const CHARGE_PERIOD := 2.2
## Figur: Abstand neben dem Ball, Lauftempo.
const STANCE := 0.6
const WALK_SPEED := 5.5
const SWING_TIME := 0.45

var _look := Look.new()
var _phase := Phase.WAIT
var _hole := 0
var _clock := 0.0 # Zeit seit Beginn der Bahn (Windmühle, Drehbalken)
var _hole_left := Course.HOLE_TIME
var _phase_left := 0.0
var _balls: Array = [] # Course.Ball je Index in players
var _scores: Dictionary = {} # Spieler -> Array[int] (Schläge je fertiger Bahn)
var _gone: Dictionary = {}
var _holed_order: Array[int] = [] # Indizes in der Reihenfolge des Einlochens (Warteplätze)

# Nur Server
var _send_timer := 0.0
var _ending := false

# Anzeige
var _camera: ThirdPersonCamera
var _cam_target: Node3D
var _ball_nodes: Array[MeshInstance3D] = []
var _ball_offsets: Array[Vector3] = []
var _characters: Array[Character] = []
var _clubs: Array[Node3D] = []
var _swing: Array[float] = []
var _cheer_until: Array[float] = []
var _aim_line: MeshInstance3D
var _view := 0
var _time := 0.0
var _charging := false
var _charge_time := 0.0

# Bot (nur auf dem eigenen Rechner)
var _bot_rng := RandomNumberGenerator.new()
var _bot_timer := 1.5
var _bot_wait_strokes := -1
var _bot_wait_time := 0.0

# HUD
var _hud: Control
var _time_widget: HudKit.Clock
var _board: HudKit.Board
var _message_label: Label
var _hint_label: Label
var _power_bar: HudKit.Bar
var _message_left := 0.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_bot_rng.randomize()
	var plan := Course.round_plan(GameManager.round_seed, CmdLine.get_value("map"))
	Course.use_plan(plan[0], plan[1])
	_look.build($World)
	for i in p_players.size():
		var id := p_players[i]
		_scores[id] = []
		_balls.append(Course.Ball.new())
		_build_ball_node(id)
		var character: Character = CharacterScene.instantiate()
		$World.add_child(character)
		character.setup_for_player(id)
		character.holds_item = true
		_characters.append(character)
		_clubs.append(_build_club(character, id))
		_swing.append(-1.0)
		_cheer_until.append(0.0)
	_view = maxi(players.find(local_id()), 0)
	_build_hud()
	if not NetworkManager.is_dedicated_server():
		_cam_target = Node3D.new()
		$World.add_child(_cam_target)
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 5.5
		_camera.height = 0.6
		_camera.pitch = -0.5
		_camera.target = _cam_target
		add_child(_camera)
		_aim_line = _build_aim_line()
	_begin_hole(0)
	_update_hud()


func start() -> void:
	_phase = Phase.PLAY
	if _camera and is_participant() and can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_show_message(tr("%s · Bahn 1: %s") % [tr(Course.MAP_NAMES[Course.current_map()]), tr(Course.hole_name(0))], 2.5)


## Emotes nur, wenn man gerade nicht am Schlag ist (eingelocht, Pause, Zuschauer).
func emotes_allowed_now(id: int) -> bool:
	var i := players.find(id)
	return i < 0 or _balls[i].state != Course.State.ROLL or _phase != Phase.PLAY


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if players.all(func(p: int) -> bool: return _gone.has(p)):
		force_finish()


## Zeitlimit des Frameworks: so werten, als wären alle restlichen Bahnen verpatzt.
func force_finish() -> void:
	if _ending:
		return
	_ending = true
	var totals := {}
	for i in players.size():
		var id := players[i]
		var list: Array = _scores[id].duplicate()
		if list.size() <= _hole and _phase != Phase.OVER and _phase != Phase.BREAK:
			list.append(_hole_score(i))
		while list.size() < Course.HOLE_COUNT:
			list.append(Course.MISS_SCORE)
		totals[id] = _sum(list)
	finish(make_ranking(totals, false))


# --- Ablauf ---------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	match _phase:
		Phase.PLAY:
			_clock += delta
			var before := _hole_left
			_hole_left = maxf(0.0, _hole_left - delta)
			if _camera:
				Sfx.countdown(before, _hole_left, self)
			if is_server():
				_server_tick(delta)
			else:
				Course.step(Course.hole(_hole), _balls, _clock, delta, false)
			_bot_tick(delta)
		Phase.BREAK, Phase.OVER:
			_phase_left -= delta
			if is_server() and _phase_left <= 0.0:
				if _phase == Phase.BREAK:
					_server_next_hole()
				elif not _ending:
					_ending = true
					var totals := {}
					for id in players:
						totals[id] = _sum(_scores[id])
					finish(make_ranking(totals, false))
	if _charging:
		_charge_time += delta
		if not _can_shoot(local_id()):
			_charging = false


func _process(delta: float) -> void:
	if _camera == null:
		return
	_look.animate(_hole, _clock)
	_update_balls(delta)
	_update_characters(delta)
	_update_camera()
	_update_aim()
	_message_left -= delta
	if _message_left <= 0.0:
		_message_label.text = ""
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or not can_capture_mouse():
		return
	if event.is_action_pressed("spectate_next") or event.is_action_pressed("spectate_prev"):
		var step := 1 if event.is_action_pressed("spectate_next") else -1
		_view = posmod(_view + step, players.size())
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("primary") and _can_shoot(local_id()):
		_charging = true
		_charge_time = 0.0
	elif event.is_action_released("primary") and _charging:
		_charging = false
		rpc_server(&"_rpc_shot", _camera.yaw, charge_power(_charge_time))
	elif event.is_action_pressed("aim") and _charging:
		_charging = false


## Kraft der Anzeige nach t Sekunden Halten: hoch bis 1, wieder runter, immer weiter.
static func charge_power(t: float) -> float:
	var f := fposmod(t / CHARGE_PERIOD, 1.0) * 2.0
	return clampf(f if f <= 1.0 else 2.0 - f, 0.04, 1.0)


func _can_shoot(id: int) -> bool:
	var i := players.find(id)
	if i < 0 or _phase != Phase.PLAY or _gone.has(id):
		return false
	var b: Course.Ball = _balls[i]
	return b.resting() and b.strokes < Course.MAX_STROKES


## Bälle und Figuren an den Abschlag der Bahn index (auf allen Rechnern gleich).
func _begin_hole(index: int) -> void:
	_hole = index
	_clock = 0.0
	_hole_left = Course.HOLE_TIME
	_holed_order.clear()
	_charging = false
	var spots := Course.tee_spots(index, players.size())
	for i in players.size():
		var b: Course.Ball = _balls[i]
		b.pos = spots[i]
		b.spot = spots[i]
		b.vel = Vector2.ZERO
		b.strokes = 0
		b.loop_time = 0.0
		b.state = Course.State.GONE if _gone.has(players[i]) else Course.State.ROLL
		if i < _ball_offsets.size():
			_ball_offsets[i] = Vector3.ZERO
		var character := _characters[i]
		character.position = _stance_of(i)
		character.rotation.y = _stance_turn(i)
		character.anim = "idle"
		_cheer_until[i] = 0.0
	_bot_wait_strokes = -1
	if _camera:
		_camera.yaw = PI
		_cam_target.position = _ball_position(_followed())
		_camera.snap_to_target()


func _server_tick(delta: float) -> void:
	var events := Course.step(Course.hole(_hole), _balls, _clock, delta, true)
	for ev: Array in events:
		var i: int = ev[1]
		var b: Course.Ball = _balls[i]
		match ev[0]:
			"holed":
				_on_holed(i, b.strokes)
				rpc_clients(&"_rpc_holed", i, b.strokes)
				NetworkManager.log_info("Minigolf: %s locht auf Bahn %d mit %d Schlägen ein" % [
						get_player_name(players[i]), _hole + 1, b.strokes])
			"lava":
				_on_lava(i, b.spot, b.strokes)
				rpc_clients(&"_rpc_lava", i, b.spot, b.strokes)
			"loop":
				_on_loop(i, b.pos, b.loop_speed, b.loop_ok)
				rpc_clients(&"_rpc_loop", i, b.pos, b.loop_speed, b.loop_ok)
			"tube":
				_on_tube(i)
				rpc_clients(&"_rpc_tube", i, b.tube)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = SEND_INTERVAL
		_broadcast()
	if _hole_done():
		_server_end_hole()


## Bahn vorbei: alle drin oder ohne Schläge (und liegen still), oder die Zeit ist um.
func _hole_done() -> bool:
	if _hole_left <= 0.0:
		return true
	for b: Course.Ball in _balls:
		if b.state == Course.State.LOOP or b.state == Course.State.TUBE:
			return false
		if b.state == Course.State.ROLL and (b.strokes < Course.MAX_STROKES or not b.resting()):
			return false
	return true


func _hole_score(i: int) -> int:
	var b: Course.Ball = _balls[i]
	return b.strokes if b.state == Course.State.HOLED else Course.MISS_SCORE


func _server_end_hole() -> void:
	var result := {}
	for i in players.size():
		result[players[i]] = _hole_score(i)
	_on_hole_end(_hole, result)
	rpc_clients(&"_rpc_hole_end", _hole, result)


func _server_next_hole() -> void:
	var next := _hole + 1
	_on_hole_start(next)
	rpc_clients(&"_rpc_hole_start", next)


func _broadcast() -> void:
	var data := PackedFloat32Array([_hole, _clock, _hole_left])
	var states := PackedByteArray()
	for b: Course.Ball in _balls:
		data.append_array([b.pos.x, b.pos.y, b.vel.x, b.vel.y])
		states.append(b.state)
		states.append(b.strokes)
	rpc_clients(&"_rpc_snapshot", data, states)


## Ergebniszeile für Log und Lauf-Test: alle Spieler nach Namen, je Bahn die Schläge.
func result_line() -> String:
	var parts: Array[String] = []
	for id in players:
		parts.append("%s %s=%d" % [get_player_name(id), "/".join(_scores[id].map(str)), _sum(_scores[id])])
	parts.sort()
	return ", ".join(parts)


static func _sum(list: Array) -> int:
	var total := 0
	for v: int in list:
		total += v
	return total


# --- Eingaben am Server -----------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_shot(yaw: float, power: float) -> void:
	server_shot(get_sender_id(), yaw, power)


## Nur Server: Schlag prüfen und ausführen. true, wenn er zählt.
func server_shot(id: int, yaw: float, power: float) -> bool:
	if not is_server() or _ending or not _can_shoot(id) or not is_finite(yaw) or not is_finite(power):
		return false
	var i := players.find(id)
	var b: Course.Ball = _balls[i]
	b.spot = b.pos
	b.vel = Course.shot_velocity(yaw, power)
	b.strokes += 1
	_on_shot(i, b.pos, b.vel, b.strokes)
	rpc_clients(&"_rpc_shot_done", i, b.pos, b.vel, b.strokes)
	return true


# --- Ereignisse vom Server ----------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(data: PackedFloat32Array, states: PackedByteArray) -> void:
	if data.size() != 3 + _balls.size() * 4 or states.size() != _balls.size() * 2 or int(data[0]) != _hole \
			or _phase != Phase.PLAY:
		return
	_clock = data[1]
	_hole_left = data[2]
	for i in _balls.size():
		var b: Course.Ball = _balls[i]
		var state := states[i * 2]
		var strokes := states[i * 2 + 1]
		# Ältere Zustände nicht über einen neueren Schlag, ein Einlochen oder Lava legen
		if strokes < b.strokes or b.state == Course.State.HOLED or b.state == Course.State.GONE:
			continue
		if b.state == Course.State.LOOP:
			if state == Course.State.LOOP or b.loop_time < Course.loop_duration(b) - 0.15:
				continue
			b.state = Course.State.ROLL
		elif b.state == Course.State.TUBE:
			var tube: Dictionary = Course.hole(_hole)["tubes"][b.tube]
			if state == Course.State.TUBE or b.loop_time < Course.tube_duration(tube) - 0.15:
				continue
			b.state = Course.State.ROLL
			b.pos = tube["out"] # von hier aus weich angleichen, nicht von der Saugöffnung
		elif state != Course.State.ROLL:
			continue # Looping, Rohrpost oder Loch kommt mit eigenem Ereignis
		var shown := _shown_ball(i)
		b.strokes = strokes
		b.pos = Vector2(data[3 + i * 4], data[4 + i * 4])
		b.vel = Vector2(data[5 + i * 4], data[6 + i * 4])
		if i < _ball_offsets.size():
			var off := shown - _ball_position(i)
			_ball_offsets[i] = off if off.length() < 2.0 else Vector3.ZERO


@rpc("authority", "call_remote", "reliable")
func _rpc_shot_done(i: int, pos: Vector2, vel: Vector2, strokes: int) -> void:
	if i >= 0 and i < _balls.size():
		_on_shot(i, pos, vel, strokes)


func _on_shot(i: int, pos: Vector2, vel: Vector2, strokes: int) -> void:
	var b: Course.Ball = _balls[i]
	if not is_server():
		if i < _ball_offsets.size():
			_ball_offsets[i] += _ball_position(i) - Vector3(pos.x, Course.RADIUS, pos.y)
		b.pos = pos
		b.vel = vel
		b.strokes = strokes
		b.spot = pos
		b.state = Course.State.ROLL
	if _camera:
		_swing[i] = 0.0
		var loud := clampf(vel.length() / Course.MAX_SPEED, 0.2, 1.0)
		Sfx.play_at("lampe_klick", Vector3(pos.x, 0.2, pos.y), -6.0 + loud * 6.0, 18.0, 0.15)


@rpc("authority", "call_remote", "reliable")
func _rpc_holed(i: int, strokes: int) -> void:
	if i >= 0 and i < _balls.size():
		var b: Course.Ball = _balls[i]
		b.state = Course.State.HOLED
		b.pos = Course.hole(_hole)["cup"]
		b.vel = Vector2.ZERO
		b.strokes = strokes
		_on_holed(i, strokes)


func _on_holed(i: int, strokes: int) -> void:
	_holed_order.append(i)
	if _camera == null:
		return
	_cheer_until[i] = _time + 2.5
	var cup: Vector2 = Course.hole(_hole)["cup"]
	Sfx.play_at("ziel", Vector3(cup.x, 0.2, cup.y), -2.0, 25.0)
	var word := tr("ASS!") if strokes == 1 else tr("%d Schläge") % strokes
	if players[i] == local_id():
		_show_message(tr("Eingelocht! %s") % word, 2.5)
	else:
		_show_message(tr("%s locht ein (%s)") % [get_player_name(players[i]), word], 1.8)


@rpc("authority", "call_remote", "reliable")
func _rpc_lava(i: int, spot: Vector2, strokes: int) -> void:
	if i >= 0 and i < _balls.size():
		var b: Course.Ball = _balls[i]
		var lava_at := b.pos
		b.pos = spot
		b.vel = Vector2.ZERO
		b.strokes = strokes
		if b.state == Course.State.LOOP or b.state == Course.State.TUBE:
			b.state = Course.State.ROLL
		_on_lava(i, lava_at, strokes)


func _on_lava(i: int, _at: Vector2, _strokes: int) -> void:
	if i < _ball_offsets.size():
		_ball_offsets[i] = Vector3.ZERO
	if _camera == null:
		return
	var drop: bool = Course.hole(_hole)["hazard"] == "drop"
	Sfx.play_at("faellt" if drop else "zischen", _ball_position(i), 0.0, 20.0)
	if players[i] == local_id():
		_show_message("Durch die Öffnung gefallen! +1 Schlag" if drop else "In der Lava geschmolzen! +1 Schlag", 2.2)


@rpc("authority", "call_remote", "reliable")
func _rpc_loop(i: int, pos: Vector2, speed: float, ok: bool) -> void:
	if i >= 0 and i < _balls.size():
		var b: Course.Ball = _balls[i]
		b.pos = pos
		b.vel = Vector2.ZERO
		b.state = Course.State.LOOP
		b.loop_time = 0.0
		b.loop_speed = speed
		b.loop_ok = ok
		_on_loop(i, pos, speed, ok)


func _on_loop(i: int, _pos: Vector2, _speed: float, ok: bool) -> void:
	if i < _ball_offsets.size():
		_ball_offsets[i] = Vector3.ZERO
	if _camera == null:
		return
	Sfx.play_at("zoom", _ball_position(i), -4.0, 18.0, 0.1)
	if players[i] == local_id() and not ok:
		_show_message("Zu wenig Schwung für den Looping!", 2.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_tube(i: int, tube: int) -> void:
	var tubes: Array = Course.hole(_hole)["tubes"]
	if i >= 0 and i < _balls.size() and tube >= 0 and tube < tubes.size():
		var b: Course.Ball = _balls[i]
		b.pos = tubes[tube]["in"]
		b.vel = Vector2.ZERO
		b.state = Course.State.TUBE
		b.tube = tube
		b.loop_time = 0.0
		_on_tube(i)


## Rohrpost: Ball i wird eingesaugt.
func _on_tube(i: int) -> void:
	if i < _ball_offsets.size():
		_ball_offsets[i] = Vector3.ZERO
	if _camera == null:
		return
	Sfx.play_at("zoom", _ball_position(i), -3.0, 18.0, 0.1)
	if players[i] == local_id():
		_show_message("Ab durch die Rohrpost!", 1.6)


@rpc("authority", "call_remote", "reliable")
func _rpc_hole_end(index: int, result: Dictionary) -> void:
	_on_hole_end(index, result)


func _on_hole_end(index: int, result: Dictionary) -> void:
	for id: int in result:
		if _scores.has(id) and _scores[id].size() == index:
			_scores[id].append(int(result[id]))
	_charging = false
	var last := index >= Course.HOLE_COUNT - 1
	_phase = Phase.OVER if last else Phase.BREAK
	_phase_left = OVER_TIME if last else BREAK_TIME
	NetworkManager.log_info("Minigolf Bahn %d: %s" % [index + 1, result_line()])
	if last:
		NetworkManager.log_info("Minigolf-Ende: %s" % result_line())
	if _camera:
		Sfx.play("gong", -6.0)
		_show_message(tr("Geschafft!") if last else tr("Bahn %d geschafft") % (index + 1), BREAK_TIME)


@rpc("authority", "call_remote", "reliable")
func _rpc_hole_start(index: int) -> void:
	_on_hole_start(index)


func _on_hole_start(index: int) -> void:
	if index >= Course.HOLE_COUNT:
		return
	_begin_hole(index)
	_phase = Phase.PLAY
	if _camera:
		_show_message(tr("Bahn %d: %s") % [index + 1, tr(Course.hole_name(index))], 2.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_gone[id] = true
	var i := players.find(id)
	if i < 0:
		return
	_balls[i].state = Course.State.GONE
	_balls[i].vel = Vector2.ZERO
	_characters[i].visible = false
	if i < _ball_nodes.size():
		_ball_nodes[i].visible = false


# --- Bot ---------------------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not _can_shoot(local_id()):
		return
	var b: Course.Ball = _balls[players.find(local_id())]
	if b.strokes == _bot_wait_strokes:
		_bot_wait_time += delta
		if _bot_wait_time < 2.0:
			return # Schlag ist schon unterwegs zum Server
		_bot_wait_strokes = -1
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	var shot := Course.bot_shot(Course.hole(_hole), b.pos)
	if not Course.doors_ready(Course.hole(_hole), b.pos, shot, _clock):
		return # Tür geht gleich auf
	_bot_timer = BotLevel.reaction(_bot_rng.randf_range(0.7, 1.8))
	var err: float = BotLevel.AIM_ERROR[BotLevel.level()]
	var yaw: float = shot[0] + _bot_rng.randf_range(-0.05, 0.05) * err
	var power: float = shot[1] * (1.0 + _bot_rng.randf_range(-0.06, 0.06) * err)
	_bot_wait_strokes = b.strokes
	_bot_wait_time = 0.0
	if _camera:
		_camera.yaw = yaw
	rpc_server(&"_rpc_shot", yaw, clampf(power, 0.05, 1.0))


# --- Anzeige: Bälle, Figuren, Kamera ----------------------------------------------------------

func _build_ball_node(id: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var mesh := SphereMesh.new()
	mesh.radius = Course.RADIUS
	mesh.height = Course.RADIUS * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NetworkManager.get_player_color(id).lightened(0.25)
	mat.roughness = 0.3
	node.material_override = mat
	# Weißer Streifen, damit man das Rollen sieht
	var band := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = Course.RADIUS * 0.93
	torus.outer_radius = Course.RADIUS * 1.04
	band.mesh = torus
	band.material_override = Look.flat(Color(0.97, 0.97, 0.97), 0.3)
	node.add_child(band)
	$World.add_child(node)
	_ball_nodes.append(node)
	_ball_offsets.append(Vector3.ZERO)


## Schläger: Drehpunkt vor der Brust, Schaft schräg nach unten zum Ball vor der Figur.
func _build_club(character: Character, id: int) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, 1.05, -0.28)
	character.add_child(pivot)
	var foot := Vector3(0.0, -1.0, -STANCE + 0.3)
	var shaft := Look.box(pivot, Vector3(0.04, foot.length(), 0.04), foot * 0.5, Look.flat(Color(0.75, 0.76, 0.8), 0.3))
	shaft.rotation.x = atan2(-foot.z, -foot.y)
	var head := Look.box(pivot, Vector3(0.26, 0.08, 0.1), foot, Look.flat(NetworkManager.get_player_color(id).darkened(0.3), 0.4))
	head.position.y += 0.04
	return pivot


func _build_aim_line() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.02, 1.0)
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.3)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = mat
	node.visible = false
	$World.add_child(node)
	return node


## Wo der Ball nach Rechnung liegt (ohne Glättung), in 3D.
func _ball_position(i: int) -> Vector3:
	var b: Course.Ball = _balls[i]
	if b.state == Course.State.LOOP:
		var lp: Dictionary = Course.hole(_hole)["loop"]
		var a := Course.loop_angle(b)
		var r := Course.LOOP_RADIUS - Course.RADIUS
		var z0: float = lp["z"] if not lp.is_empty() else b.pos.y
		var lx: float = lp["x"] if not lp.is_empty() else b.pos.x
		var x := lerpf(b.pos.x, lx, sin(a * 0.5)) # auf die schmale Looping-Bahn
		return Vector3(x, Course.LOOP_RADIUS - cos(a) * r, z0 + sin(a) * r)
	if b.state == Course.State.TUBE:
		var tube: Dictionary = Course.hole(_hole)["tubes"][b.tube]
		return Course.tube_point(tube, b.loop_time / Course.tube_duration(tube))
	if b.state == Course.State.HOLED:
		return Vector3(b.pos.x, -0.4, b.pos.y)
	return Vector3(b.pos.x, Course.RADIUS, b.pos.y)


func _shown_ball(i: int) -> Vector3:
	var off := _ball_offsets[i] if i < _ball_offsets.size() else Vector3.ZERO
	return _ball_position(i) + off


func _update_balls(delta: float) -> void:
	for i in _ball_nodes.size():
		var node := _ball_nodes[i]
		var b: Course.Ball = _balls[i]
		_ball_offsets[i] = _ball_offsets[i].lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
		node.visible = _playing(i)
		node.position = _shown_ball(i)
		var flat := Vector3(b.vel.x, 0.0, b.vel.y)
		if flat.length() > 0.05:
			node.rotate(Vector3.UP.cross(flat).normalized(), flat.length() * delta / Course.RADIUS)


## Wohin ein Spieler zielt: man selbst mit der Kamera, die anderen auf ihren nächsten Wegpunkt.
func _aim_of(i: int) -> Vector2:
	if players[i] == local_id() and _camera and not CmdLine.has_flag("bot"):
		return Course.shot_velocity(_camera.yaw, 1.0).normalized()
	var shot := Course.bot_shot(Course.hole(_hole), _balls[i].pos)
	return Course.shot_velocity(shot[0], 1.0).normalized()


## Platz der Figur neben ihrem Ball (seitlich zur Schlagrichtung), oder am Rand nach dem Einlochen.
func _stance_of(i: int) -> Vector3:
	var b: Course.Ball = _balls[i]
	if b.state == Course.State.HOLED:
		var h := Course.hole(_hole)
		var slot := maxi(_holed_order.find(i), 0)
		var bounds: Rect2 = h["bounds"]
		return Vector3(bounds.end.x + 0.9 + (slot / 6) * 1.0, 0.0, h["cup"].y + 2.0 - (slot % 6) * 1.0)
	var aim := _aim_of(i) if _phase == Phase.PLAY else Vector2(0.0, 1.0)
	var side := Vector2(aim.y, -aim.x)
	var spot := b.pos - side * STANCE
	return Vector3(spot.x, 0.0, spot.y)


func _stance_turn(i: int) -> float:
	var b: Course.Ball = _balls[i]
	if b.state == Course.State.HOLED:
		return PI / 2.0 # zur Bahn hin
	var aim := _aim_of(i) if _phase == Phase.PLAY else Vector2(0.0, 1.0)
	var face := Vector2(aim.y, -aim.x)
	return atan2(-face.x, -face.y)


func _update_characters(delta: float) -> void:
	for i in _characters.size():
		var character := _characters[i]
		var b: Course.Ball = _balls[i]
		if b.state == Course.State.GONE:
			character.visible = false
			continue
		var goal := _stance_of(i)
		var waiting := b.state != Course.State.HOLED and not b.resting()
		var to := goal - character.position
		to.y = 0.0
		if waiting and b.state == Course.State.ROLL:
			goal = character.position # erst loslaufen, wenn der Ball liegt
			to = Vector3.ZERO
		if to.length() > 14.0:
			character.position = goal
		elif to.length() > 0.08:
			var stepped := minf(to.length(), WALK_SPEED * delta)
			character.position += to.normalized() * stepped
			character.rotation.y = lerp_angle(character.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-12.0 * delta))
			character.anim = "run"
		else:
			character.rotation.y = lerp_angle(character.rotation.y, _stance_turn(i), 1.0 - exp(-10.0 * delta))
			character.anim = "cheer" if _time < _cheer_until[i] else "idle"
		character.holds_item = _playing(i)
		var club := _clubs[i]
		club.visible = character.holds_item
		# Schwung: ausholen, durchziehen, zurück
		if _swing[i] >= 0.0:
			_swing[i] += delta
			var p := _swing[i] / SWING_TIME
			club.rotation.z = -0.9 * sin(p * PI * 2.0) if p < 0.5 else -1.1 * sin(p * PI * 2.0)
			if p >= 1.0:
				_swing[i] = -1.0
				club.rotation.z = 0.0


func _followed() -> int:
	var own := players.find(local_id())
	if own >= 0 and _playing(own):
		return own
	# Zuschauen: der gewählte Spieler, sonst der nächste, der noch spielt
	for k in players.size():
		var i := posmod(_view + k, players.size())
		if _playing(i):
			return i
	return clampi(_view, 0, players.size() - 1)


## Ist der Ball noch unterwegs (auf der Bahn, im Looping oder in der Rohrpost)?
func _playing(i: int) -> bool:
	return _balls[i].state in [Course.State.ROLL, Course.State.LOOP, Course.State.TUBE]


func _update_camera() -> void:
	if players.is_empty():
		return
	var i := _followed()
	_cam_target.position = _shown_ball(i) if _balls[i].state != Course.State.HOLED else _ball_position(i) + Vector3.UP * 0.4
	if players[i] != local_id():
		show_spectating(players[i])


func _update_aim() -> void:
	var own := players.find(local_id())
	var show := own >= 0 and _can_shoot(local_id()) and not CmdLine.has_flag("bot")
	_aim_line.visible = show
	if not show:
		return
	var dir := Course.shot_velocity(_camera.yaw, 1.0).normalized()
	var power := charge_power(_charge_time) if _charging else 0.25
	var length := 0.6 + power * 3.4
	var start := _shown_ball(own)
	_aim_line.scale = Vector3(1.0, 1.0, length)
	_aim_line.position = Vector3(start.x, 0.03, start.z) + Vector3(dir.x, 0.0, dir.y) * (Course.RADIUS + length * 0.5)
	_aim_line.rotation.y = atan2(-dir.x, -dir.y)


# --- HUD -------------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = $HudLayer/Hud
	var kit := HudKit.make(self)
	_time_widget = HudKit.Clock.new(tr("Bahn 1/%d") % Course.HOLE_COUNT)
	_time_widget.size.x = 232.0
	kit.add(_time_widget, HudKit.TOP)
	_board = HudKit.Board.new()
	_board.title = "Schläge: Bahn · gesamt"
	_board.width = 290.0
	_board.row_height = 28.0
	kit.add(_board, HudKit.TOP_LEFT)
	_power_bar = HudKit.Bar.new("Kraft", PartyTheme.GOLD, &"bolt") # loc
	_power_bar.size.x = 340.0
	_power_bar.warn_below = 0.0
	_power_bar.value_text = " "
	kit.add(_power_bar, HudKit.BOTTOM, Vector2(-15, -44))
	_message_label = _label(34, Color.WHITE)
	PartyTheme.make_title(_message_label, 34)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_message_label, 0.5, 0.5, -500, -170, 500, -110)
	_hint_label = _label(18, Color(0.92, 0.92, 0.92))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_hint_label, 0.5, 1.0, -600, -60, 600, -12)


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


func _show_message(text: String, seconds: float) -> void:
	if _message_label == null:
		return
	_message_label.text = text
	_message_left = seconds


func _update_hud() -> void:
	if _board == null:
		return
	_time_widget.set_caption(tr("Bahn %d/%d · %s") % [_hole + 1, Course.HOLE_COUNT, tr(Course.hole_name(_hole))])
	_time_widget.set_time(_hole_left if _phase == Phase.PLAY or _phase == Phase.WAIT else 0.0)
	var rows: Array = []
	for i in players.size():
		var id := players[i]
		var b: Course.Ball = _balls[i]
		var total := _sum(_scores[id]) + (b.strokes if _phase == Phase.PLAY and b.state != Course.State.GONE else 0)
		var holed: bool = b.state == Course.State.HOLED
		rows.append({ "id": id, "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "own": id == local_id(),
				"value": "%s · %d" % [str(b.strokes) if _phase == Phase.PLAY else "–", total], "gone": b.state == Course.State.GONE,
				"marks": [[&"check", HudKit.GREEN]] if holed else [] })
	_board.set_rows(rows)
	var me := players.find(local_id())
	_power_bar.visible = me >= 0 and _can_shoot(local_id())
	_power_bar.set_value(charge_power(_charge_time) if _charging else 0.0)
	if me < 0:
		_hint_label.text = Keybinds.fill(tr("Du schaust zu · {spectate_prev}/{spectate_next}: anderen Ball ansehen"))
	elif _balls[me].state == Course.State.HOLED or _gone.has(local_id()):
		_hint_label.text = Keybinds.fill(tr("Eingelocht! Warte auf die anderen · {spectate_prev}/{spectate_next}: zuschauen"))
	elif _balls[me].strokes >= Course.MAX_STROKES and _balls[me].resting():
		_hint_label.text = tr("Keine Schläge mehr auf dieser Bahn (%d Punkte Strafe)") % Course.MISS_SCORE
	else:
		_hint_label.text = Keybinds.fill(tr("{look}: zielen · {primary} halten: Kraft wählen, loslassen: schlagen · {aim}: abbrechen"))
