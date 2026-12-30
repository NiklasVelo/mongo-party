extends Minigame
## Rocket Mongos: Raketen-Fußball mit Autos. Zwei Teams, ein riesiger Ball, zwei Tore, 3 Minuten.
## Boost (Shift), Springen und Salto in der Luft; wer andere rammt, schubst sie spürbar weg. Ein Tor
## lässt die Arena explodieren, alle fliegen durch die Gegend, dann folgt der nächste Anstoß.
##
## Netz:
## - Autos fährt jeder selbst (client-autoritativ wie im Kartrennen) und schickt 30-mal pro Sekunde
##   seinen Zustand. Fremde Autos spielt RemoteMotion ab (Standard Extrapolation).
## - Den Ball rechnet der Server; er entscheidet auch über Tore. Jeder Client rechnet eine Vorhersage
##   „jetzt beim Server“ (Zustand + halbe Pingzeit vorausgerechnet, Versatz geglättet). Berührt das
##   eigene Auto den Ball, stößt der Client ihn sofort selbst an und meldet den Stoß; der Server prüft
##   ihn (Ball und Auto in der Nähe, Tempo möglich) und rechnet ihn auf seinen Ball. War kurz vorher ein
##   anderer dran, zählen beide Stöße (BallPhysics.add_impulse), und der Ball bleibt, wo er beim Server ist.
##   Jeder Spieler bekommt die Nummer seines eigenen letzten Stoßes bestätigt.
## - Rempler zwischen Autos rechnet nur der Server (RamPhysics aus minigames/shared) und schickt jedem
##   Fahrer seine Tempoänderung.
## Teams: gerade Zahl lost das Framework aus. Bei ungerader Zahl (und 2 Spielern) teilt das Spiel
## selbst in zwei Teams; das kleinere bekommt mehr Boost und schwerere Autos.

const Arena := preload("res://minigames/rocket_mongos/arena.gd")
const BallPhysics := preload("res://minigames/rocket_mongos/ball_physics.gd")
const CarPhysics := preload("res://minigames/rocket_mongos/car_physics.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const RocketBot := preload("res://minigames/rocket_mongos/bot.gd")
const RamPhysics := preload("res://minigames/shared/ram_physics.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const Scenery := preload("res://minigames/rocket_mongos/startrampe.gd")
const Plays := preload("res://minigames/rocket_mongos/spielzuege.gd")
const BallMarks := preload("res://minigames/rocket_mongos/ball_anzeige.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const BallShader := preload("res://minigames/rocket_mongos/ball.gdshader")
const Fx := preload("res://minigames/shared/fx.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")

const GAME_ID := "rocket_mongos"
## Mutation „Flummi“ (Werte in ball_physics.gd)
const BOUNCY := "flummi"
const TEAM_NAMES: Array[String] = ["Team Orange", "Team Blau"] # loc
const TEAM_COLORS: Array[Color] = [Color(1.0, 0.5, 0.12), Color(0.22, 0.52, 1.0)]
## Zum Testen: --rocket-time S
const GAME_TIME := 180.0
const OVERTIME := 60.0
const KICKOFF_TIME := 3.0
const FIRST_KICKOFF_TIME := 0.2
const GOAL_PAUSE := 3.5
## So lange steht das Schlussbild (finale.gd): die Sieger am Mittelkreis
const FINALE_TIME := 4.0
## Ansage einer Parade oder Vorlage unter dem Spielstand
const PLAY_TIME := 2.2
const SEND_INTERVAL := 0.033
## Unterzahl: schwerere Autos (Rempler) und schneller Boost nachfüllen
const SMALL_TEAM_MASS := 1.35
const SMALL_TEAM_REGEN := 2.5
const RAM_RADIUS := 1.25
## Abstand zwischen zwei Ballstößen desselben Autos, die gemeldet werden
const TOUCH_INTERVAL := 0.08
## So weit (m) darf der gemeldete Ball vom Ball des Servers weg sein (plus Tempo × TOUCH_LAG)
const TOUCH_TOLERANCE := 4.0
const TOUCH_LAG := 0.3
## Zwei Spieler gelten als gleichzeitig am Ball, wenn ihre Stöße höchstens so weit auseinander ankommen (s)
const DUEL_WINDOW := 0.3
## Versatz der Anzeige: so schnell (1/s) wird er abgebaut, ab dieser Entfernung (m) wird gesprungen
const SMOOTHING := 12.0
const SNAP_DISTANCE := 20.0
## Tor-Explosion: Schub (m/s) in der Nähe, nach außen schwächer, aber jeder fliegt
const EXPLOSION_PUSH := 24.0
const EXPLOSION_LIFT := 9.0
const EXPLOSION_REACH := 72.0

## Führung für Neulinge: gemerkt, sobald man den Ball das erste Mal deutlich (m/s) in Richtung des richtigen Tors gestoßen hat
const GOAL_KEY := "rocket_mongos_tor"
const GOAL_PUSH := 4.0

enum Phase { WAIT, KICKOFF, PLAY, GOAL, OVER }

var _arena := Arena.new()
var _split: Array = [[], []]
var _team_of: Dictionary = {}
var _cars: Dictionary = {} # id -> Kart
var _phase := Phase.WAIT
var _phase_left := 0.0
var _game_time := GAME_TIME
var _time_left := GAME_TIME
var _overtime := false
var _scores: Array[int] = [0, 0]
var _goals: Dictionary = {} # id -> Tore
var _assists: Dictionary = {} # id -> Vorlagen
var _saves: Dictionary = {} # id -> Paraden
var _finale: Finale
var _podium: Dictionary = {} # id -> Transform3D: Aufstellung im Schlussbild
var _kickoff_serial := 0

# Eigenes Auto
var _car := CarPhysics.new()
var _own := false
var _is_bot := false
var _bot: RocketBot
var _send_timer := 0.0
var _touch_cooldown: Array[float] = [] # je Ball
var _touch_seq := 0
var _pending_touch: Array[int] = [] # je Ball: eigener Stoß, auf dessen Bestätigung man wartet
var _pending_until: Array[float] = []
var _pad_requested: Dictionary = {}
var _ball_cam := true
var _look_back := false

# Ball: auf dem Server der echte, auf Clients die Vorhersage
## Die Bälle (immer einer, als Liste gehalten) und je Ball der Versatz der Glättung
var _balls: Array = []
var _ball_offsets: Array[Vector3] = []
var _latency := 0.0
var _ping_timer := 0.0

# Netz
var _net: Dictionary = {} # id -> { pos, quat, vel, boost, ground, steer, t }
var _buffers: Dictionary = {} # id -> RemoteMotion
var _sync_debug: RemoteMotionDebug = null

# Server
var _rams := RamPhysics.new()
var _plays := Plays.new()
var _pad_ready: Array[float] = []
var _server_clock := 0.0
var _last_touch: Array[int] = [] # je Ball: wer zuletzt dran war
var _last_touch_at: Array[float] = [] # je Ball: wann (Serveruhr)
var _accepted_touch: Array = [] # je Ball: Spieler -> Nummer seines letzten verarbeiteten Stoßes
var _touch_count := 0
var _touch_rejected := 0
var _duel_count := 0 # Stöße, die mit dem eines anderen zusammenfielen
var _bump_count := 0
var _pad_count := 0
var _broadcast_timer := 0.0
var _log_timer := 0.0

# Alle: Anzeige
var _pad_off: Array[float] = []
var _camera: Camera3D
var _cam_pos := Vector3.ZERO
var _shake := 0.0
var _ball_nodes: Array[Node3D] = []
var _ball_blobs: Array[MeshInstance3D] = []
var _ball_mats: Array[ShaderMaterial] = []
var _scenery: Scenery # nur mit Bildschirm
var _fx: Node3D
var _bursts: Array[CPUParticles3D] = []
var _flash: OmniLight3D
var _score_label: RichTextLabel
var _center_label: Label
var _hint_label: Label
var _boost_label: Label
var _boost_gauge: Control
var _board: RichTextLabel
var _message_time := 0.0
var _play_label: Label
var _play_time := 0.0
var _marks: BallMarks
var _help: CanvasLayer
var _new_here := false # weiß noch nicht, welches Tor seins ist
var _goal_mark: Node3D

@onready var _world: Node3D = $World
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_split = make_split(p_players, p_teams)
	for team in 2:
		for id: int in _split[team]:
			_team_of[id] = team
	for i in 1:
		var new_ball := BallPhysics.new()
		if has_mutation(BOUNCY):
			new_ball.make_bouncy()
		_balls.append(new_ball)
		_ball_offsets.append(Vector3.ZERO)
		_touch_cooldown.append(0.0)
		_pending_touch.append(0)
		_pending_until.append(0.0)
		_last_touch.append(0)
		_last_touch_at.append(-10.0)
		_accepted_touch.append({})
	_game_time = maxf(5.0, CmdLine.get_value("rocket-time", str(GAME_TIME)).to_float())
	_time_left = _game_time
	_arena.setup(p_players.size())
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D: return _cars[id].character if _cars.has(id) else null
	var show := not NetworkManager.is_dedicated_server()
	if show:
		_arena.build(_world)
		_scenery = Scenery.new()
		_world.add_child(_scenery)
		_scenery.build(_arena, TEAM_COLORS)
		_fx = Fx.of(self)
	for i in _arena.pads.size():
		_pad_off.append(0.0)
		_pad_ready.append(0.0)
	_is_bot = CmdLine.has_flag("bot") and show
	for id in p_players:
		var team: int = _team_of[id]
		var spot: Array = _spot_of(id)
		var kart: Node3D = Kart.new()
		kart.name = "Car_%d" % id
		_world.add_child(kart)
		kart.build(id, TEAM_COLORS[team])
		kart.add_engine_sound()
		kart.character.set_team_color(TEAM_COLORS[team])
		if show:
			_add_topper(kart, team)
		kart.position = spot[0]
		kart.rotation.y = spot[1]
		_cars[id] = kart
		_goals[id] = 0
		_assists[id] = 0
		_saves[id] = 0
		_net[id] = { "pos": spot[0], "quat": Quaternion(Vector3.UP, spot[1]), "vel": Vector3.ZERO, "boost": false,
				"ground": true, "steer": 0.0, "t": 0.0 }
	if _cars.has(local_id()):
		_own = true
		var spot: Array = _spot_of(local_id())
		_car.place(spot[0], spot[1])
		if _is_small_team(_team_of[local_id()]):
			_car.regen *= SMALL_TEAM_REGEN
		_cars[local_id()].character.set_name_visible(false)
		if _is_bot:
			_bot = RocketBot.new(local_id() * 7919 + p_players.size())
	_reset_balls()
	_help = GameHelp.make(self, "rocket_mongos")
	_help.step_bottom = 128.0 # über den Tasten
	PadPlay.make(self)
	if show and _own and not _is_bot and GameHelp.is_new(GOAL_KEY):
		_new_here = true
		_goal_mark = Node3D.new()
		_world.add_child(_goal_mark)
		_goal_mark.position = _arena.target_goal(_team_of[local_id()])
	if show:
		for i in _balls.size():
			_build_ball()
		_build_effects()
		_marks = BallMarks.new()
		_world.add_child(_marks)
		_camera = Camera3D.new()
		_camera.fov = 74.0
		_camera.far = 500.0
		_camera.top_level = true
		add_child(_camera)
		_camera.make_current()
		_cam_pos = Vector3(0, 12, _arena.length * 0.5)
		_update_camera(1.0)
		_build_hud()


func start() -> void:
	if is_server():
		_begin_kickoff()


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _phase == Phase.OVER or _phase == Phase.WAIT:
		return
	for team in 2:
		if _active(team) == 0 and _active(1 - team) > 0:
			_finish_with(1 - team)
			return


func force_finish() -> void:
	_finish_by_score()
	finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


## Zwei Teams: die des Frameworks, sonst abwechselnd nach Spieler-ID (auf allen Rechnern gleich).
static func make_split(p_players: Array[int], p_teams: Array) -> Array:
	var result: Array = [[], []]
	if p_teams.size() == 2:
		for team in 2:
			result[team] = p_teams[team].duplicate()
			result[team].sort()
		return result
	var sorted := p_players.duplicate()
	sorted.sort()
	for i in sorted.size():
		result[i % 2].append(sorted[i])
	return result


func _is_small_team(team: int) -> bool:
	return _split[team].size() < _split[1 - team].size()


func _active(team: int) -> int:
	return _split[team].filter(func(id: int) -> bool: return _cars.has(id)).size()


## [Position, Gier] des Anstoßplatzes eines Spielers.
func _spot_of(id: int) -> Array:
	var team: int = _team_of[id]
	return _arena.kickoff_spots(team, _split[team].size())[_split[team].find(id)]


func _physics_process(delta: float) -> void:
	for i in _balls.size():
		_touch_cooldown[i] -= delta
	if _own:
		_drive(delta)
	if is_server():
		_server_tick(delta)
	elif _phase == Phase.PLAY:
		_step_balls(delta)
	for i in _balls.size():
		_ball_offsets[i] = _ball_offsets[i].lerp(Vector3.ZERO, 1.0 - exp(-SMOOTHING * delta))
	if not is_server() and _phase != Phase.OVER and _phase != Phase.WAIT:
		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = 1.0
			rpc_server(&"_rpc_ping", RemoteMotion.clock())


func _process(delta: float) -> void:
	if _phase == Phase.KICKOFF or _phase == Phase.GOAL:
		var before := _phase_left
		_phase_left = maxf(0.0, _phase_left - delta)
		if _phase == Phase.KICKOFF and _camera:
			if ceili(_phase_left) < ceili(before) and _phase_left > 0.0:
				_show_message(str(ceili(_phase_left)), 0.9)
				Sfx.play("lampe_tick", -10.0)
	elif _phase == Phase.PLAY and not is_server():
		_time_left = maxf(0.0, _time_left - delta)
	for i in _pad_off.size():
		if _pad_off[i] > 0.0:
			_pad_off[i] -= delta
			if _pad_off[i] <= 0.0 and i < _arena.pad_nodes.size():
				_arena.pad_nodes[i].visible = true
	_update_remote(delta)
	if _camera:
		_update_ball_visual(delta)
		_update_camera(delta)
		_update_marks(delta)
		_update_hud(delta)
		_update_guide()


# --- Führung für Neulinge: Wegweiser auf dem Tor, in das der Ball muss --------------------------

func _update_guide() -> void:
	if _goal_mark == null:
		return
	if _new_here and _phase in [Phase.KICKOFF, Phase.PLAY]:
		_help.add_marker(_goal_mark, "HIER REIN ▼", PartyTheme.GOLD, Arena.GOAL_HEIGHT * 0.75, true, 1.5) # loc
		_help.step("Schieb den Ball in dieses Tor!") # loc
	elif _help.has_marker(_goal_mark):
		_help.remove_marker(_goal_mark)
		_help.step("")


## Eigener Stoß: Ging der Ball in die richtige Richtung? Ein Zufallstreffer in die falsche zählt nicht.
func _guide_touch(ball_vel: Vector3) -> void:
	if _new_here and ball_vel.z * Arena.attack_sign(_team_of[local_id()]) > GOAL_PUSH:
		_new_here = false
		GameHelp.mark_seen(GOAL_KEY)


# --- Eigenes Auto ----------------------------------------------------------------------

func _drive(delta: float) -> void:
	var kart: Node3D = _cars[local_id()]
	if _podium.has(local_id()): # Schlussbild
		kart.animate(delta, 0.0, 0.0, 0, false)
		return
	var input := {}
	var can_drive := (_phase == Phase.PLAY or _phase == Phase.GOAL) and not is_finished()
	if can_drive and _is_bot:
		var ball: BallPhysics = _balls[_nearest_ball(_car.pos)]
		input = _bot.think(_car, ball.pos, ball.vel, _team_of[local_id()], _arena, _positions(true), _positions(false), delta)
	elif can_drive and not GameManager.local_menu_open:
		input = {
			"throttle": Input.get_action_strength("move_forward") - Input.get_action_strength("move_back"),
			"steer": Input.get_action_strength("move_left") - Input.get_action_strength("move_right"),
			"jump": Input.is_action_just_pressed("aim"), # rechte Maustaste; die Leertaste schaltet die Ballkamera
			"boost": Input.is_action_pressed("dash") or Input.is_action_pressed("primary"),
		}
	var events := _car.step(input, delta, _arena)
	if _camera:
		if events["jumped"] or events["flipped"]:
			Sfx.play_on("sprint", kart, -14.0, 8.0)
		if events["landed"]:
			Sfx.play_on("landung", kart, -16.0, 8.0)
		if events["wall"] > 9.0:
			Sfx.play_on("kart_crash", kart, -14.0, 10.0)
			_shake = maxf(_shake, 0.25)
	# Nicht durch andere Autos fahren (den Stoß selbst schickt der Server)
	for id: int in _cars:
		if id == local_id():
			continue
		var other: Vector3 = _cars[id].position
		var fix := RamPhysics.push_apart(_car.pos + Vector3.UP * 0.5, RAM_RADIUS, other + Vector3.UP * 0.5, RAM_RADIUS)
		_car.pos += fix # nur die Lage: Das Tempo bleibt, damit der Server den Rempler sieht
	if _phase == Phase.PLAY:
		for i in _balls.size():
			_touch_ball(i)
	if _phase == Phase.PLAY or _phase == Phase.KICKOFF or _phase == Phase.GOAL:
		_check_pads()
	kart.position = _car.pos
	kart.basis = _car.shown_basis()
	kart.animate(delta, _car.vel.dot(_car.forward_flat()), _car.steer_shown, 0, _car.boosting)
	_send_timer -= delta
	if _send_timer <= 0.0 and not is_finished() and _phase != Phase.OVER:
		_send_timer = SEND_INTERVAL
		var state := [_car.pos, kart.basis.get_rotation_quaternion(), _car.vel, _car.boosting, _car.on_ground,
				_car.steer_shown, RemoteMotion.clock()]
		if is_server():
			_store_state(local_id(), state)
		else:
			rpc_server(&"_rpc_state", state)


## Berührt das eigene Auto den gezeigten Ball index? Dann sofort anstoßen und dem Server melden.
func _touch_ball(index := 0) -> void:
	var ball: BallPhysics = _balls[index]
	if _car.pos.distance_to(ball.pos) > 8.0:
		return
	# Gegen den Ball, den man sieht (Vorhersage plus Glättung)
	ball.pos += _ball_offsets[index]
	_ball_offsets[index] = Vector3.ZERO
	var before := ball.vel
	# Kurz nach dem letzten Stoß nur herausschieben: Jeder Stoß, der hier wirkt, wird auch gemeldet
	var approach := ball.hit_by_car(_car.pos, _car.basis, _car.vel, _touch_cooldown[index] <= 0.0)
	if approach < 0.0:
		return
	# Zwischen Auto und Wand: Der Ball bleibt in der Arena, das Auto muss zurück
	ball.pos = _arena.collide(ball.pos, Vector3.ZERO, ball.radius, 0.0)[0]
	var back := ball.squeeze_out(_car.pos, _car.basis)
	if back != Vector3.ZERO:
		_car.pos += back
		var into := _car.vel.dot(back.normalized())
		if into < 0.0:
			_car.vel -= back.normalized() * into * 0.5
	if _touch_cooldown[index] > 0.0 or approach < 0.5:
		return
	_touch_cooldown[index] = TOUCH_INTERVAL
	_touch_seq += 1
	_guide_touch(ball.vel)
	if approach > 3.0 and _camera:
		_play_ball_hit(ball.pos, approach)
	if not is_server():
		_pending_touch[index] = _touch_seq
		_pending_until[index] = RemoteMotion.clock() + clampf(_latency * 2.0 + 0.2, 0.25, 0.8)
	rpc_server(&"_rpc_touch", index, _touch_seq, ball.pos, ball.vel, _car.pos, approach, _latency, ball.vel - before)


## Alle Bälle einen Schritt weiter. Liefert das Aufprall-Tempo je Ball.
func _step_balls(delta: float) -> Array:
	var impacts := []
	for ball: BallPhysics in _balls:
		impacts.append(ball.step(delta, _arena))
	return impacts


## Nummer des Balls, der p am nächsten ist.
func _nearest_ball(p: Vector3) -> int:
	var best := 0
	for i in _balls.size():
		if (_balls[i] as BallPhysics).pos.distance_to(p) < (_balls[best] as BallPhysics).pos.distance_to(p):
			best = i
	return best


## Gezeigte Position eines Balls (Vorhersage plus Glättung).
func _shown_ball(index: int) -> Vector3:
	return (_balls[index] as BallPhysics).pos + _ball_offsets[index]


func _reset_balls() -> void:
	for i in _balls.size():
		(_balls[i] as BallPhysics).reset()
		_ball_offsets[i] = Vector3.ZERO
		_pending_touch[i] = 0
		_last_touch[i] = 0
		_last_touch_at[i] = -10.0


func _check_pads() -> void:
	var now := RemoteMotion.clock()
	for i in _arena.pads.size():
		if _pad_off[i] > 0.0 or _car.boost >= 99.0 or _car.pos.y > 2.0:
			continue
		var pad: Dictionary = _arena.pads[i]
		var reach := Arena.PAD_RADIUS * (1.0 if pad["big"] else 0.6) + 0.8
		var p: Vector3 = pad["pos"]
		if Vector2(p.x - _car.pos.x, p.z - _car.pos.z).length() > reach:
			continue
		if _pad_requested.get(i, 0.0) > now:
			continue
		_pad_requested[i] = now + 0.5
		rpc_server(&"_rpc_pad", i)


## Positionen der Mitspieler (mates) oder Gegner, für den Bot.
func _positions(mates: bool) -> Array:
	var result := []
	var mine: int = _team_of.get(local_id(), 0)
	for id: int in _cars:
		if id != local_id() and (_team_of[id] == mine) == mates:
			result.append(_cars[id].position)
	return result


# --- Netz: Autos -------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(state: Array) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _cars.has(id) and is_valid_state(state):
		_store_state(id, state)


## Prüft Typen und Werte eines Zustands vom Client.
static func is_valid_state(s: Array) -> bool:
	return s.size() == 7 and s[0] is Vector3 and s[0].is_finite() and s[0].length() < 1000.0 \
			and s[1] is Quaternion and s[1].is_finite() and s[2] is Vector3 and s[2].is_finite() \
			and s[2].length() < 100.0 and s[3] is bool and s[4] is bool \
			and s[5] is float and is_finite(s[5]) and s[6] is float and is_finite(s[6])


func _store_state(id: int, s: Array) -> void:
	_net[id] = { "pos": s[0], "quat": s[1], "vel": s[2], "boost": s[3], "ground": s[4], "steer": s[5], "t": s[6] }
	if id != local_id():
		if not _buffers.has(id):
			_buffers[id] = _new_motion(id)
		var q: Quaternion = s[1]
		var f := Basis(q) * Vector3.FORWARD
		_buffers[id].push(s[6], s[0], atan2(-f.x, -f.z), [q, (s[2] as Vector3).length(), s[5], s[3], s[4]])


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary) -> void:
	for id: int in states:
		if id != local_id() and _cars.has(id) and states[id] is Array and is_valid_state(states[id]):
			_store_state(id, states[id])


func _update_remote(delta: float) -> void:
	for id: int in _cars:
		if id == local_id() or not _buffers.has(id):
			continue
		if _podium.has(id):
			_cars[id].animate(delta, 0.0, 0.0, 0, false)
			continue
		var sample: Array = _buffers[id].sample(delta)
		if sample.is_empty():
			continue
		var kart: Node3D = _cars[id]
		var data: Array = sample[2]
		kart.position = sample[0]
		kart.basis = Basis(Vector3.UP, sample[1]) if data[4] else Basis(data[0] as Quaternion)
		if is_finished():
			kart.animate(delta, 0.0, 0.0, 0, false)
		else:
			kart.animate(delta, data[1], data[2], 0, data[3])


## Puffer für einen fremden Spieler; die Debug-Anzeige (Spielleiter: Netz-Sync) liest mit.
func _new_motion(id: int) -> RemoteMotion:
	var motion := RemoteMotion.new(GAME_ID, 10.0)
	if _sync_debug == null and not NetworkManager.is_dedicated_server():
		_sync_debug = RemoteMotionDebug.new(GAME_ID, _world)
		add_child(_sync_debug)
	if _sync_debug:
		_sync_debug.track(id, motion)
	return motion


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ping(t: float) -> void:
	if is_server() and is_finite(t):
		var id := get_sender_id()
		if id != local_id() and NetworkManager.is_peer_connected(id):
			rpc_id(id, &"_rpc_pong", t)


@rpc("authority", "call_remote", "unreliable")
func _rpc_pong(t: float) -> void:
	var half := clampf((RemoteMotion.clock() - t) * 0.5, 0.0, 0.4)
	_latency = half if _latency <= 0.0 else lerpf(_latency, half, 0.3)


# --- Netz: Ball ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_touch(index: int, seq: int, ball_pos: Vector3, ball_vel: Vector3, car_pos: Vector3, approach: float, lag: float,
		dv: Vector3) -> void:
	if not is_server() or _phase != Phase.PLAY or index < 0 or index >= _balls.size():
		return
	var id := get_sender_id()
	if not _cars.has(id) or not (ball_pos.is_finite() and ball_vel.is_finite() and car_pos.is_finite()
			and is_finite(approach) and is_finite(lag) and dv.is_finite()):
		return
	var ball: BallPhysics = _balls[index]
	# Auch ein abgelehnter Stoß ist erledigt: Der Spieler soll sofort wieder den Ball des Servers sehen
	_accepted_touch[index][id] = seq
	if not accept_touch(ball.pos, ball.vel, ball_pos, ball_vel, car_pos, _net[id]["pos"], _net[id]["vel"], ball.radius):
		_touch_rejected += 1
		return
	var team: int = _team_of[id]
	var before := Plays.copy_of(ball)
	if id == local_id():
		before.vel = ball_vel - dv # Gastgeber: Der eigene Stoß steckt schon im Ball
	var duel := _last_touch[index] != 0 and _last_touch[index] != id and _server_clock - _last_touch_at[index] < DUEL_WINDOW
	if id == local_id():
		pass # Gastgeber: Der Stoß wirkte schon auf den echten Ball
	elif duel:
		# Beide Stöße zählen, der Ball bleibt, wo er ist
		ball.add_impulse(dv, ball_vel)
		_duel_count += 1
	else:
		ball.pos = ball_pos
		ball.vel = ball_vel
		ball.advance(clampf(lag, 0.0, 0.3), _arena) # der Stoß war beim Spieler „jetzt“, hier ist es später
	_last_touch[index] = id
	_last_touch_at[index] = _server_clock
	_touch_count += 1
	_broadcast_ball()
	if _plays.touch(id, team, _server_clock, before, ball, _arena):
		_saves[id] += 1
		NetworkManager.log_info("Rocket Mongos: Parade von %s" % get_player_name(id))
		_on_save(id, _saves[id])
		rpc_clients(&"_rpc_save", id, _saves[id])
	if approach > 3.0:
		rpc_clients(&"_rpc_ball_hit", id, ball_pos, approach)
		if id != local_id() and _camera:
			_play_ball_hit(ball_pos, approach)


## Server: Ist ein gemeldeter Ballstoß glaubwürdig? Ball nah am Ball des Servers, Auto nah an seiner
## gemeldeten Position, und das neue Tempo ist mit diesem Auto erreichbar.
static func accept_touch(server_ball: Vector3, server_vel: Vector3, ball_pos: Vector3, ball_vel: Vector3,
		car_pos: Vector3, reported_car: Vector3, reported_vel: Vector3, radius := BallPhysics.RADIUS) -> bool:
	if ball_vel.length() > BallPhysics.MAX_SPEED + 0.5:
		return false
	if server_ball.distance_to(ball_pos) > TOUCH_TOLERANCE + server_vel.length() * TOUCH_LAG:
		return false
	if car_pos.distance_to(reported_car) > 5.0 + reported_vel.length() * TOUCH_LAG:
		return false
	if car_pos.distance_to(ball_pos) > radius + BallPhysics.CAR_RADIUS + BallPhysics.CAR_FRONT + 1.0:
		return false
	# Schneller als nach einem Abpraller am Auto (Ball- plus doppeltes Auto-Tempo) wird der Ball nie
	return ball_vel.length() <= reported_vel.length() * 2.6 + server_vel.length() * 1.6 + 12.0


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_ball(index: int, pos: Vector3, vel: Vector3, touch_owner: int, acks: Dictionary, time_left: float) -> void:
	if index < 0 or index >= _balls.size():
		return
	_time_left = time_left
	_last_touch[index] = touch_owner
	if _pending_touch[index] > 0:
		if int(acks.get(local_id(), 0)) >= _pending_touch[index]:
			_pending_touch[index] = 0
		elif RemoteMotion.clock() < _pending_until[index]:
			return # eigener Stoß ist noch unterwegs: ältere Zustände würden ihn zurücknehmen
		else:
			_pending_touch[index] = 0
	var ball: BallPhysics = _balls[index]
	var shown := _shown_ball(index)
	ball.pos = pos
	ball.vel = vel
	if _phase == Phase.PLAY:
		ball.advance(_latency, _arena)
	_ball_offsets[index] = Vector3.ZERO if shown.distance_to(ball.pos) > SNAP_DISTANCE else shown - ball.pos


@rpc("authority", "call_remote", "unreliable")
func _rpc_ball_hit(id: int, pos: Vector3, approach: float) -> void:
	if id != local_id() and _camera:
		_play_ball_hit(pos, approach)


func _broadcast_ball() -> void:
	for i in _balls.size():
		var ball: BallPhysics = _balls[i]
		rpc_clients(&"_rpc_ball", i, ball.pos, ball.vel, _last_touch[i], _accepted_touch[i], _time_left)


# --- Server -------------------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_server_clock += delta
	match _phase:
		Phase.KICKOFF:
			if _phase_left <= 0.0:
				_set_phase(Phase.PLAY)
		Phase.PLAY:
			_time_left = maxf(0.0, _time_left - delta)
			var impacts := _step_balls(delta)
			var scored := false
			for i in _balls.size():
				var ball: BallPhysics = _balls[i]
				if impacts[i] > 6.0 and _camera:
					Sfx.play_at("rempler", ball.pos, -14.0, 14.0, 0.1, 0.6)
				var side := _arena.goal_side(ball.pos, ball.radius)
				if side != 0 and not scored:
					scored = true
					_score(side, i)
			if not scored and _time_left <= 0.0:
				_time_up()
		Phase.GOAL:
			if not _overtime:
				_time_left = maxf(0.0, _time_left - delta)
			if _phase_left <= 0.0:
				_after_goal()
	if _phase == Phase.PLAY or _phase == Phase.GOAL:
		_server_rams(delta)
	_broadcast_timer -= delta
	# Erst ab dem Anstoß senden: Im Intro haben langsame Clients das Minispiel noch nicht geladen
	if _broadcast_timer <= 0.0 and _phase != Phase.WAIT:
		_broadcast_timer = SEND_INTERVAL
		var states := {}
		for id: int in _net:
			var s: Dictionary = _net[id]
			states[id] = [s["pos"], s["quat"], s["vel"], s["boost"], s["ground"], s["steer"], s["t"]]
		rpc_clients(&"_rpc_states", states)
		_broadcast_ball()
	_log_timer -= delta
	if _log_timer <= 0.0 and _phase != Phase.WAIT and _phase != Phase.OVER:
		_log_timer = 20.0
		_log_status("Rocket Mongos: noch %d s" % ceili(_time_left)) # noloc


func _log_status(prefix: String) -> void:
	NetworkManager.log_info("%s, Stand %d:%d, Ballkontakte %d (abgelehnt %d, Pressschläge %d), Rempler %d, Boostfelder %d" % [
			prefix, _scores[0], _scores[1], _touch_count, _touch_rejected, _duel_count, _bump_count, _pad_count])


## Rempler aus den gemeldeten Zuständen.
func _server_rams(delta: float) -> void:
	var bodies := []
	for id: int in _cars:
		var s: Dictionary = _net[id]
		bodies.append({ "id": id, "pos": (s["pos"] as Vector3) + Vector3.UP * 0.5, "vel": s["vel"], "radius": RAM_RADIUS,
				"mass": SMALL_TEAM_MASS if _is_small_team(_team_of[id]) else 1.0 })
	for hit in _rams.step(bodies, delta):
		_bump_count += 1
		_on_bump(hit["a"], hit["dv_a"], hit["b"], hit["dv_b"], hit["point"], hit["strength"])
		rpc_clients(&"_rpc_bump", hit["a"], hit["dv_a"], hit["b"], hit["dv_b"], hit["point"], hit["strength"])


func _begin_kickoff() -> void:
	_kickoff_serial += 1
	_rams.clear()
	_plays.clear()
	_on_kickoff(_kickoff_serial, _time_left, _overtime)
	rpc_clients(&"_rpc_kickoff", _kickoff_serial, _time_left, _overtime)


func _set_phase(phase: Phase) -> void:
	_phase = phase
	rpc_clients(&"_rpc_phase", phase, _time_left)
	if phase == Phase.PLAY:
		_on_play()


func _score(side: int, index := 0) -> void:
	var team := 1 - Arena.defender_of_side(side)
	_scores[team] += 1
	var scorer := _last_touch[index] if _cars.has(_last_touch[index]) else 0
	var own_goal: bool = scorer != 0 and _team_of[scorer] != team
	var assist := 0
	if scorer != 0 and not own_goal:
		assist = _plays.assist_for(scorer, team, _server_clock)
		if not _cars.has(assist):
			assist = 0
	NetworkManager.log_info("Rocket Mongos: Tor für %s%s (%d:%d)" % [TEAM_NAMES[team],
			(" (Eigentor von %s)" if own_goal else " von %s") % get_player_name(scorer) if scorer != 0 else "", _scores[0], _scores[1]])
	var pos: Vector3 = (_balls[index] as BallPhysics).pos
	_on_goal(team, scorer, assist, own_goal, pos, _scores[0], _scores[1])
	rpc_clients(&"_rpc_goal", team, scorer, assist, own_goal, pos, _scores[0], _scores[1])


func _after_goal() -> void:
	if _overtime or (_time_left <= 0.0 and _scores[0] != _scores[1]):
		_finish_by_score()
	elif _time_left <= 0.0:
		_time_up()
	else:
		_begin_kickoff()


## Zeit um: Wer vorne liegt, gewinnt. Gleichstand: einmal Verlängerung mit Golden Goal, danach unentschieden.
func _time_up() -> void:
	if _scores[0] != _scores[1] or _overtime:
		_finish_by_score()
		return
	_overtime = true
	_time_left = OVERTIME
	NetworkManager.log_info("Rocket Mongos: Verlängerung (Golden Goal), Stand %d:%d" % [_scores[0], _scores[1]])
	_begin_kickoff()


func _finish_by_score() -> void:
	if _phase == Phase.OVER or is_finished():
		return
	if _scores[0] == _scores[1]:
		_log_status("Rocket Mongos: Unentschieden") # noloc
		_end(-1, [players.duplicate()])
		return
	_finish_with(0 if _scores[0] > _scores[1] else 1)


func _finish_with(winner: int) -> void:
	if _phase == Phase.OVER or is_finished():
		return
	_log_status("Rocket Mongos: Sieger %s" % TEAM_NAMES[winner]) # noloc
	_end(winner, [_split[winner].duplicate(), _split[1 - winner].duplicate()])


## Schluss: Die Sieger stehen am Mittelkreis, vorn in der Mitte der beste, danach kommt die Ergebnistafel.
func _end(winner: int, ranking: Array) -> void:
	var best := best_player(_split[winner].filter(func(id: int) -> bool: return _cars.has(id)), _goals, _assists, _saves) if winner >= 0 else 0
	_on_over(winner, best)
	rpc_clients(&"_rpc_over", winner, best)
	# finish_after hält die Wertung fest (Weggang, Zeitlimit), finale.gd zeigt so lange die Sieger
	finish_after(ranking, FINALE_TIME)
	if GameManager.get_phase_time_left() <= Finale.RESERVE + Finale.PHASE_CHECK: # play() würde sofort beenden
		return
	var side := maxi(winner, 0)
	var text := Loc.msg("Endstand %d:%d", [_scores[side], _scores[1 - side]])
	if best != 0:
		text = Loc.msg("Endstand %d:%d  ·  Spieler des Spiels: %s", [_scores[side], _scores[1 - side], get_player_name(best)])
	_finale.play(ranking, text, FINALE_TIME)


## Spieler des Spiels: Tore zählen dreifach, Vorlagen und Paraden einfach. 0, wenn keiner allein vorn liegt.
static func best_player(ids: Array, goals: Dictionary, assists: Dictionary, saves: Dictionary) -> int:
	var best := 0
	var top := 0
	for id: int in ids:
		var value := Plays.rating(goals.get(id, 0), assists.get(id, 0), saves.get(id, 0))
		if value > top:
			top = value
			best = id
		elif value == top:
			best = 0
	return best if ids.size() > 1 else 0


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pad(index: int) -> void:
	if not is_server() or index < 0 or index >= _arena.pads.size():
		return
	var id := get_sender_id()
	if not _cars.has(id) or _phase == Phase.OVER or _phase == Phase.WAIT or _server_clock < _pad_ready[index]:
		return
	var pad: Dictionary = _arena.pads[index]
	var p: Vector3 = pad["pos"]
	var car: Vector3 = _net[id]["pos"]
	var reach := Arena.PAD_RADIUS * (1.0 if pad["big"] else 0.6) + 3.0 + (_net[id]["vel"] as Vector3).length() * 0.2
	if Vector2(p.x - car.x, p.z - car.z).length() > reach:
		return
	_pad_ready[index] = _server_clock + (Arena.BIG_PAD_COOLDOWN if pad["big"] else Arena.SMALL_PAD_COOLDOWN)
	_pad_count += 1
	_on_pad(index, id)
	rpc_clients(&"_rpc_pad_taken", index, id)


# --- Ereignisse (Server direkt, Clients per RPC) --------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_kickoff(serial: int, time_left: float, overtime: bool) -> void:
	_on_kickoff(serial, time_left, overtime)


func _on_kickoff(serial: int, time_left: float, overtime: bool) -> void:
	var first := serial == 1
	_kickoff_serial = serial
	_time_left = time_left
	_overtime = overtime
	_phase = Phase.KICKOFF
	# Beim ersten Anstoß hat das Framework schon 3-2-1 gezählt
	_phase_left = FIRST_KICKOFF_TIME if first else KICKOFF_TIME
	_reset_balls()
	if _own:
		var spot: Array = _spot_of(local_id())
		_car.place(spot[0], spot[1])
		_car.boost = CarPhysics.BOOST_START
	for node in _ball_nodes:
		node.visible = true
	if _scenery:
		_scenery.reset_rockets()
	if _camera and not first:
		_show_message("Verlängerung: Golden Goal!" if overtime else "Anstoß", 1.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase(phase: int, time_left: float) -> void:
	_phase = phase as Phase
	_time_left = time_left
	if _phase == Phase.PLAY:
		_on_play()


func _on_play() -> void:
	if _camera and _kickoff_serial > 1:
		_show_message("LOS!", 1.0)
		Sfx.play("gong", -10.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_goal(team: int, scorer: int, assist: int, own_goal: bool, pos: Vector3, score_a: int, score_b: int) -> void:
	NetworkManager.log_info("Rocket Mongos: Tor für %s (%d:%d)" % [TEAM_NAMES[team], score_a, score_b])
	_on_goal(team, scorer, assist, own_goal, pos, score_a, score_b)


func _on_goal(team: int, scorer: int, assist: int, own_goal: bool, pos: Vector3, score_a: int, score_b: int) -> void:
	_scores = [score_a, score_b]
	if scorer != 0 and not own_goal:
		_goals[scorer] = _goals.get(scorer, 0) + 1
	if assist != 0:
		_assists[assist] = _assists.get(assist, 0) + 1
	_phase = Phase.GOAL
	_phase_left = GOAL_PAUSE
	# Alle Bälle stehen still und verschwinden bis zum Anstoß
	for ball: BallPhysics in _balls:
		ball.vel = Vector3.ZERO
	# Explosion: alle fliegen weg
	if _own:
		var away := _car.pos - pos
		away.y = 0.0
		var d := away.length()
		var power := clampf(1.0 - d / EXPLOSION_REACH, 0.3, 1.0)
		var dir := away / d if d > 0.1 else Vector3.BACK
		_car.push(dir * EXPLOSION_PUSH * power + Vector3.UP * EXPLOSION_LIFT * power)
	if _camera:
		for node in _ball_nodes:
			node.visible = false
		var burst := _bursts[team]
		burst.global_position = pos
		burst.restart()
		_flash.global_position = pos + Vector3.UP * 2.0
		_flash.light_color = TEAM_COLORS[team]
		var tween := create_tween()
		_flash.light_energy = 12.0
		tween.tween_property(_flash, "light_energy", 0.0, 1.2)
		Sfx.play_at("explosion", pos, 0.0, 40.0)
		Sfx.play("jubel", -8.0)
		_scenery.launch(int(Arena.attack_sign(team)))
		_scenery.cheer(team)
		_fx.confetti(pos + Vector3.UP * 2.0, [TEAM_COLORS[team], Color.WHITE])
		_shake = 1.0
		var who := ""
		if scorer != 0:
			who = (tr("Eigentor von %s") if own_goal else tr("%s trifft!")) % get_player_name(scorer)
		_show_message(tr("TOR für %s!") % tr(TEAM_NAMES[team]) + "\n" + who, GOAL_PAUSE - 0.3)
		if assist != 0:
			_show_play(assist, tr("DEINE VORLAGE!") if assist == local_id() else tr("Vorlage von %s") % get_player_name(assist))


@rpc("authority", "call_remote", "reliable")
func _rpc_save(id: int, count: int) -> void:
	_on_save(id, count)


## Parade: Der Ball wäre drin gewesen (spielzuege.gd).
func _on_save(id: int, count: int) -> void:
	_saves[id] = count
	if _camera:
		_show_play(id, tr("DEINE PARADE!") if id == local_id() else tr("Parade von %s!") % get_player_name(id))
		_fx.ring(_shown_ball(0), TEAM_COLORS[_team_of[id]].lightened(0.3), 5.0)


## Kurze Ansage unter dem Spielstand, die eigene größer und mit Ton.
func _show_play(id: int, text: String) -> void:
	var mine := id == local_id()
	PartyTheme.make_title(_play_label, 38 if mine else 28, PartyTheme.GOLD if mine else TEAM_COLORS[_team_of[id]].lightened(0.3))
	_play_label.text = text
	_play_label.visible = true
	_play_time = PLAY_TIME
	Sfx.play("jubel", -10.0 if mine else -18.0, 0.05)


@rpc("authority", "call_remote", "reliable")
func _rpc_bump(a: int, dv_a: Vector3, b: int, dv_b: Vector3, point: Vector3, strength: float) -> void:
	_on_bump(a, dv_a, b, dv_b, point, strength)


func _on_bump(a: int, dv_a: Vector3, b: int, dv_b: Vector3, point: Vector3, strength: float) -> void:
	if _own and (a == local_id() or b == local_id()):
		_car.push(dv_a if a == local_id() else dv_b)
		_shake = maxf(_shake, clampf(strength / 25.0, 0.15, 0.8))
	if _camera:
		Sfx.play_at("kart_crash" if strength > 10.0 else "rempler", point, -6.0 if strength > 10.0 else -8.0, 16.0, 0.1)


@rpc("authority", "call_remote", "reliable")
func _rpc_pad_taken(index: int, id: int) -> void:
	if index >= 0 and index < _pad_off.size():
		_on_pad(index, id)


func _on_pad(index: int, id: int) -> void:
	var big: bool = _arena.pads[index]["big"]
	_pad_off[index] = Arena.BIG_PAD_COOLDOWN if big else Arena.SMALL_PAD_COOLDOWN
	if index < _arena.pad_nodes.size():
		_arena.pad_nodes[index].visible = false
	if id == local_id() and _own:
		_car.boost = minf(100.0, _car.boost + (Arena.BIG_PAD_BOOST if big else Arena.SMALL_PAD_BOOST))
		Sfx.play("item", -14.0 if big else -18.0, 0.05)


@rpc("authority", "call_remote", "reliable")
func _rpc_over(winner: int, best: int) -> void:
	_on_over(winner, best)


func _on_over(winner: int, best: int) -> void:
	_phase = Phase.OVER
	# Ungleich große Teams kennt nur dieses Spiel, für das Framework sind es Einzelspieler
	_finale.group_name = TEAM_NAMES[winner] if winner >= 0 else ""
	_line_up(winner, best)
	if _camera:
		Sfx.play("gong", -6.0)
		_show_message("Unentschieden!" if winner < 0 else tr("%s gewinnt!") % tr(TEAM_NAMES[winner]), 6.0)
		_play_label.visible = false
	for id: int in _cars:
		if winner >= 0 and _team_of[id] == winner:
			_cars[id].character.anim = "cheer"


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	if _cars.has(id):
		_cars[id].queue_free()
		_cars.erase(id)
	_net.erase(id)
	_buffers.erase(id)
	_rams.forget(id)
	for acks: Dictionary in _accepted_touch:
		acks.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)


## Aufstellung fürs Schlussbild, auf allen Rechnern gleich: die Sieger am Mittelkreis mit dem Rücken zum eroberten Tor,
## der beste vorn in der Mitte, die Verlierer in einer Reihe dahinter. Unentschieden: alle zusammen.
func _line_up(winner: int, best: int) -> void:
	var team := maxi(winner, 0)
	var ahead := Arena.attack_sign(team)
	var front: Array = _split[team].filter(func(id: int) -> bool: return _cars.has(id))
	var back: Array = _split[1 - team].filter(func(id: int) -> bool: return _cars.has(id))
	if winner < 0:
		front.append_array(back)
		back = []
	if front.has(best):
		front.erase(best)
		front.push_front(best)
	var yaw := PI if ahead < 0.0 else 0.0
	var spots := podium_spots(front.size())
	for i in front.size():
		_place_for_end(front[i], Vector3(spots[i].x, 0.0, spots[i].y * ahead), yaw)
	for i in back.size():
		_place_for_end(back[i], Vector3((i - (back.size() - 1) * 0.5) * 3.4, 0.0, 19.0 * ahead), yaw)
		_cars[back[i]].character.set_name_visible(false)
	if winner >= 0 and front.has(local_id()): # den eigenen Namen sieht man sonst nicht
		_cars[local_id()].character.set_name_visible(true)
	for ball: BallPhysics in _balls:
		ball.pos = Vector3(-7.5, ball.radius, 10.0 * ahead)
		ball.vel = Vector3.ZERO
	for i in _balls.size():
		_ball_offsets[i] = Vector3.ZERO
	for node in _ball_nodes:
		node.visible = true


## Plätze (quer, nach hinten) für count Autos: der erste in der Mitte der vordersten Reihe.
static func podium_spots(count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var wide := count if count <= 3 else (3 if count <= 6 else 4)
	for i in count:
		var row := i / wide
		var column := i % wide
		var in_row := mini(wide, count - row * wide)
		var step := (column + 1) / 2 * (1 if column % 2 == 1 else -1) # 0, 1, -1, 2 …
		# Jede zweite Reihe steht auf Lücke, sonst liegen die Namen übereinander
		result.append(Vector2((step - (0.5 if in_row % 2 == 0 else 0.0)) * 2.8 + (1.4 if row % 2 == 1 else 0.0), row * 3.4))
	return result


func _place_for_end(id: int, spot: Vector3, yaw: float) -> void:
	_podium[id] = Transform3D(Basis(Vector3.UP, yaw), spot)
	_cars[id].transform = _podium[id]
	if id == local_id() and _own:
		_car.place(spot, yaw)


# --- Optik -----------------------------------------------------------------------------------

## Baut einen Ball (Hülle, Flecken, Schatten) und hängt ihn an _ball_nodes und _ball_blobs an.
func _build_ball() -> void:
	var bouncy := has_mutation(BOUNCY)
	var radius: float = (_balls[_ball_nodes.size()] as BallPhysics).radius
	var node := Node3D.new()
	_world.add_child(node)
	_ball_nodes.append(node)
	var shell := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	shell.mesh = sphere
	var material := ShaderMaterial.new()
	material.shader = BallShader
	if bouncy:
		material.set_shader_parameter(&"plate", Color(1.0, 0.35, 0.68))
		material.set_shader_parameter(&"core", Color(0.75, 1.0, 0.2))
	shell.material_override = material
	node.add_child(shell)
	_ball_mats.append(material)
	# Schatten-Fleck unter dem Ball, damit man die Höhe abschätzen kann
	var blob := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.02
	blob.mesh = disc
	var blob_mat := StandardMaterial3D.new()
	blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_mat.albedo_color = Color(0, 0, 0, 0.35)
	blob.material_override = blob_mat
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(blob)
	_ball_blobs.append(blob)


## Antenne mit leuchtender Kugel in Teamfarbe: Auch bunte Autos aus der Kosmetik erkennt man so.
func _add_topper(kart: Node3D, team: int) -> void:
	var rod := MeshInstance3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.025
	stick.bottom_radius = 0.025
	stick.height = 1.3
	rod.mesh = stick
	rod.position = Vector3(0.55, 1.15, 0.95)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.15, 0.15, 0.17)
	rod.material_override = dark
	kart.add_child(rod)
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 10
	sphere.rings = 5
	orb.mesh = sphere
	orb.position = Vector3(0.55, 1.85, 0.95)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = TEAM_COLORS[team]
	glow.emission_enabled = true
	glow.emission = TEAM_COLORS[team]
	glow.emission_energy_multiplier = 2.0
	orb.material_override = glow
	kart.add_child(orb)


func _build_effects() -> void:
	for team in 2:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = 90
		p.lifetime = 1.6
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = 12.0
		p.initial_velocity_max = 26.0
		p.gravity = Vector3(0, -9, 0)
		p.damping_min = 2.0
		p.damping_max = 4.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * 0.35
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = TEAM_COLORS[team] * 2.5
		mesh.material = mat
		p.mesh = mesh
		p.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 50, 80))
		_world.add_child(p)
		_bursts.append(p)
	_flash = OmniLight3D.new()
	_flash.omni_range = 40.0
	_flash.light_energy = 0.0
	_world.add_child(_flash)


func _update_ball_visual(delta: float) -> void:
	for i in mini(_ball_nodes.size(), _balls.size()):
		var node := _ball_nodes[i]
		var blob := _ball_blobs[i]
		var ball: BallPhysics = _balls[i]
		var shown := _shown_ball(i)
		var flat := Vector3(ball.vel.x, 0, ball.vel.z)
		if flat.length() > 0.05:
			node.rotate(Vector3.UP.cross(flat).normalized(), flat.length() * delta / ball.radius)
		node.position = shown
		var owner_team: int = _team_of.get(_last_touch[i], -1)
		_ball_mats[i].set_shader_parameter(&"glow", TEAM_COLORS[owner_team] if owner_team >= 0 else Color(1.0, 0.9, 0.6))
		_ball_mats[i].set_shader_parameter(&"heat", clampf(ball.vel.length() / 32.0, 0.0, 1.0))
		if i == 0:
			_scenery.follow_ball(shown)
		blob.visible = node.visible
		blob.position = Vector3(shown.x, 0.03, shown.z)
		var s := clampf(1.2 - shown.y / 25.0, 0.4, 1.2)
		blob.scale = Vector3(s, 1, s)


## Landering am Boden und Pfeil zum Ball am Bildrand.
func _update_marks(delta: float) -> void:
	var ball: BallPhysics = _balls[0]
	var on := _phase == Phase.PLAY and _ball_nodes[0].visible
	_marks.follow(ball, _arena, on, delta)
	var from := _car.pos if _own else _camera.global_position
	var owner_team: int = _team_of.get(_last_touch[0], -1)
	_marks.arrow.aim(_camera, _shown_ball(0), ball.radius, from.distance_to(ball.pos),
			TEAM_COLORS[owner_team].lightened(0.15) if owner_team >= 0 else PartyTheme.GOLD, on and _own, _message_time > 0.0)


func _play_ball_hit(pos: Vector3, approach: float) -> void:
	Sfx.play_at("rempler", pos, clampf(-16.0 + approach * 0.6, -16.0, -2.0), 20.0, 0.1, 0.75)
	if approach > 7.0:
		_fx.ring(pos, TEAM_COLORS[_team_of.get(_last_touch[0], 0)], clampf(approach * 0.2, 2.0, 5.0))


# --- Kamera und HUD --------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("jump") and _own:
		_ball_cam = not _ball_cam
		_show_message("Ballkamera an" if _ball_cam else "Ballkamera aus", 0.8)


func _update_camera(delta: float) -> void:
	# Eigenes Auto: der nächste Ball; Zuschauer: die Mitte zwischen den Bällen
	var ball := _shown_ball(_nearest_ball(_car.pos)) if _own else Vector3.ZERO
	if not _own:
		for i in _balls.size():
			ball += _shown_ball(i) / _balls.size()
	var ball_shown := not _ball_nodes.is_empty() and _ball_nodes[0].visible
	var want: Vector3
	var look: Vector3
	if _own:
		var car := _car.pos
		var fwd := _car.forward_flat()
		var back_now := not GameManager.local_menu_open and Input.is_action_pressed("look_back")
		var snap := back_now != _look_back
		_look_back = back_now
		if back_now:
			fwd = -fwd
		if _ball_cam and not back_now and ball_shown and car.distance_to(ball) > 3.0:
			var to := ball - car
			var flat := Vector3(to.x, 0, to.z)
			var dir := flat.normalized()
			want = car - dir * 8.0 + Vector3.UP * 3.4
			look = (car + Vector3.UP * 1.4).lerp(ball, 0.55)
			# Nicht so steil nach oben, dass das eigene Auto aus dem Bild fällt
			look.y = minf(look.y, car.y + 1.4 + flat.length() * 0.35)
		else:
			want = car - fwd * 7.5 + Vector3.UP * 3.0
			look = car + fwd * 4.0 + Vector3.UP * 1.2
		_cam_pos = want if snap else _cam_pos.lerp(want, 1.0 - exp(-9.0 * delta))
	else:
		# Zuschauer: von der Seite dem Ball folgen
		want = Vector3(-(_arena.width * 0.5 + 10.0), 20.0, ball.z * 0.8)
		look = ball
		_cam_pos = _cam_pos.lerp(want, 1.0 - exp(-3.0 * delta))
	_cam_pos = _inside_arena(_cam_pos)
	_shake = maxf(0.0, _shake - delta * 1.6)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.35
	_camera.global_position = _cam_pos + jitter
	if _cam_pos.distance_to(look) > 0.1:
		_camera.look_at(look + jitter * 0.5)
	var boost_fov := 6.0 if _own and _car.boosting else 0.0
	_camera.fov = lerpf(_camera.fov, 74.0 + boost_fov, 1.0 - exp(-5.0 * delta))


## Kamera nicht hinter Glaswand, Ecke oder Decke: sonst verdecken Tribünen das Spiel.
func _inside_arena(p: Vector3) -> Vector3:
	var hw := _arena.width * 0.5 - 0.8
	var hl := _arena.length * 0.5 - 0.8
	if absf(p.x) < _arena.goal_width * 0.5 - 0.8 and p.y < Arena.GOAL_HEIGHT - 0.5:
		hl += Arena.GOAL_DEPTH
	p.x = clampf(p.x, -hw, hw)
	p.z = clampf(p.z, -hl, hl)
	p.y = clampf(p.y, 0.6, Arena.CEILING - 1.0)
	var over := absf(p.x) + absf(p.z) - (_arena.width * 0.5 + _arena.length * 0.5 - Arena.CHAMFER - 1.2)
	if over > 0.0 and absf(p.z) < _arena.length * 0.5:
		p.x -= signf(p.x) * over * 0.5
		p.z -= signf(p.z) * over * 0.5
	return p


func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and _phase != Phase.OVER:
		_center_label.text = ""
	if _play_label.visible:
		_play_time -= delta
		_play_label.modulate.a = clampf(_play_time / 0.4, 0.0, 1.0)
		_play_label.visible = _play_time > 0.0
	var c0 := TEAM_COLORS[0].lightened(0.2).to_html(false)
	var c1 := TEAM_COLORS[1].lightened(0.2).to_html(false)
	var t := ceili(_time_left)
	var clock := "%d:%02d" % [t / 60, t % 60]
	if _overtime:
		clock = "+" + clock
	_score_label.text = "[center][color=#%s]%s  %d[/color]   %s   [color=#%s]%d  %s[/color][/center]" % [
			c0, tr(TEAM_NAMES[0]).to_upper(), _scores[0], clock, c1, _scores[1], tr(TEAM_NAMES[1]).to_upper()]
	if _own:
		_boost_label.text = "%d" % roundi(_car.boost)
		_boost_gauge.queue_redraw()
	var lines: Array[String] = []
	var legend := false
	for team in 2:
		var color := TEAM_COLORS[team].lightened(0.25).to_html(false)
		var head := tr(TEAM_NAMES[team])
		if _is_small_team(team):
			head += "\n" + tr("Unterzahl: mehr Boost, schwerer")
		lines.append("[color=#%s][b]%s[/b][/color]" % [color, head])
		for id: int in _split[team]:
			if not _cars.has(id):
				continue
			var mark := "▶ " if id == local_id() else ""
			var goals: int = _goals.get(id, 0)
			var extra := "  ⚽ %d" % goals if goals > 0 else ""
			if _assists.get(id, 0) > 0:
				extra += "  " + tr("V %d") % _assists[id]
			if _saves.get(id, 0) > 0:
				extra += "  " + tr("P %d") % _saves[id]
			legend = legend or _assists.get(id, 0) + _saves.get(id, 0) > 0
			lines.append("[color=#%s]%s%s%s[/color]" % [color, mark, get_player_name(id), extra])
	if legend:
		lines.append("[font_size=14][color=#%s]%s[/color][/font_size]" % [PartyTheme.SOFT.to_html(false), tr("V Vorlage · P Parade")])
	_board.text = "[right]%s[/right]" % "\n".join(lines)
	_hint_label.text = Keybinds.fill(tr("{move_forward.1}/{move_back.1} Gas/Bremse (in der Luft: kippen) · {move_left.1}/{move_right.1} lenken · {aim} springen, zweimal: Salto · {dash} Boost · {jump} Ballkamera")) \
			if _own and (_phase == Phase.KICKOFF and _kickoff_serial <= 1 or _game_time - _time_left < 8.0) else ""


func _build_hud() -> void:
	_score_label = RichTextLabel.new()
	_score_label.bbcode_enabled = true
	_score_label.fit_content = true
	_score_label.scroll_active = false
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_label.add_theme_font_override("normal_font", PartyTheme.TitleFont)
	_score_label.add_theme_font_size_override("normal_font_size", 30)
	_score_label.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.85), Color(PartyTheme.VIOLET, 0.5), 2, 16, 16, 6))
	_score_label.add_theme_constant_override("outline_size", 8)
	_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_score_label.position = Vector2(-330, HudKit.BELOW_ROUND)
	_score_label.add_to_group(HudKit.TOP_GROUP)
	_score_label.custom_minimum_size = Vector2(660, 0)
	_hud.add_child(_score_label)
	_center_label = _label(56, Color(1, 0.92, 0.45))
	PartyTheme.make_title(_center_label, 56)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-550, -190)
	_center_label.custom_minimum_size = Vector2(1100, 0)
	_hud.add_child(_center_label)
	_play_label = _label(28, PartyTheme.GOLD)
	_play_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_play_label.position = Vector2(-450, HudKit.BELOW_ROUND + 64.0)
	_play_label.custom_minimum_size = Vector2(900, 0)
	_play_label.visible = false
	_hud.add_child(_play_label)
	_hud.add_child(_marks.arrow)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-560, -76)
	_hint_label.custom_minimum_size = Vector2(960, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_board = RichTextLabel.new()
	_board.bbcode_enabled = true
	_board.fit_content = true
	_board.scroll_active = false
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.75), Color(PartyTheme.VIOLET, 0.35), 2, 14, 12, 8))
	_board.add_theme_font_size_override("normal_font_size", 18)
	_board.add_theme_font_size_override("bold_font_size", 19)
	_board.add_theme_constant_override("outline_size", 6)
	_board.add_theme_color_override("font_outline_color", Color.BLACK)
	_board.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_board.position = Vector2(-296, 70)
	_board.custom_minimum_size = Vector2(280, 0)
	_hud.add_child(_board)
	if _own:
		_boost_gauge = Control.new()
		_boost_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boost_gauge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_boost_gauge.position = Vector2(-190, -190)
		_boost_gauge.custom_minimum_size = Vector2(160, 160)
		_boost_gauge.draw.connect(_draw_boost)
		_hud.add_child(_boost_gauge)
		_boost_label = _label(44, Color.WHITE)
		_boost_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_boost_label.position = Vector2(-190, -140)
		_boost_label.custom_minimum_size = Vector2(160, 0)
		_hud.add_child(_boost_label)


func _draw_boost() -> void:
	var center := Vector2(80, 80)
	_boost_gauge.draw_circle(center, 74.0, Color(0, 0, 0, 0.45))
	_boost_gauge.draw_arc(center, 64.0, 0.0, TAU, 48, Color(1, 1, 1, 0.15), 12.0, true)
	var share := clampf(_car.boost / 100.0, 0.0, 1.0)
	if share > 0.0:
		var start := PI * 0.5
		_boost_gauge.draw_arc(center, 64.0, start, start + TAU * share, 48, Color(1.0, 0.6, 0.15), 12.0, true)
	_boost_gauge.draw_string(ThemeDB.fallback_font, Vector2(48, 128), "BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color(1, 1, 1, 0.8))


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
