extends Minigame
## Schleuder-Mongos: Jeder hat eine eigene Bahn mit einer Holzschleuder und demselben wackeligen
## Bauwerk aus Holz, Stein und Eis, darin goldene Pokale. Man legt sich selbst in die Schleuder,
## zieht mit der Maus zurück und schießt die eigene Figur hinein. Punkte für jedes umgeworfene Teil,
## viele für Pokale, und ein großer Bonus je übrigem Schuss, wenn alle Pokale liegen (mehr als jeder
## weitere Schuss an Trümmern bringen kann, Rules.bonus_per_shot). TNT explodiert bei
## einem harten Stoß und schleudert alles im Umkreis weg (_server_check_tnt).
## Eine Karte pro Runde, darauf drei von fünf Leveln nacheinander (je fünf Schüsse), die Punkte
## zählen zusammen. Zum Testen: --map wiese|gletscher|wueste und --level 1..5 (erstes Level).
## Mit A/D (move_left/move_right) schiebt man die Kamera seitlich, mit dem Mausrad zoomt man heraus.
## Jeder Rechner zeigt die eigene Bahn ganz vorn (_display_z), die anderen dahinter: So verdeckt
## beim Herauszoomen keine fremde Bahn die eigene. Die Physik (Server) nutzt die echten Bahnen.
## Regeln: schleuder_rules.gd, Aussehen: schleuder_look.gd.
##
## Server: rechnet die ganze Physik (Jolt, jede Bahn in ihrer eigenen Ebene), prüft Schüsse, zählt
## umgeworfene Teile und schickt die Lage aller bewegten Teile 20-mal pro Sekunde (unzuverlässig)
## und alle 1,5 s vollständig (zuverlässig). Clients: zielen, zeigen die Teile weich nachgezogen.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")
const Look := preload("res://minigames/schleuder_mongos/schleuder_look.gd")
const Hud := preload("res://minigames/schleuder_mongos/schleuder_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Phase { WAITING, PLAYING, OVER }

## Index der Figur (Geschoss) beim Abgleich; Bauteile haben 0..BALL_KEY-1.
const BALL_KEY := 255
const SYNC_INTERVAL := 0.05
const FULL_INTERVAL := 1.5
## Wenn alle fertig sind: so lange noch nachwackeln lassen, dann die Auswertung so lange zeigen.
const SETTLE_TIME := 2.0
const END_DELAY := 6.0
## Figur in der Schleuder bzw. im Flug kleiner (passt in die Schleuder).
const BALL_SCALE := 0.5
const STAND_POS := Vector2(-1.5, 0.25)
## Überblick: Länge einer Bahn (Schleuder bis Ende des Bauwerks), Drehung der Kamera aus der Sicht
## einer Bahn zur Schleuder hin und Neigung nach unten (Bogenmaß).
const OVERVIEW_LENGTH := 28.0
const OVERVIEW_YAW := 0.95
const OVERVIEW_PITCH := 0.7
## Kamera seitlich schieben (A/D): Tempo (m/s), wie weit höchstens und Grenzen der Bahnansicht (x).
const PAN_SPEED := 14.0
const PAN_LIMIT := 30.0
const CAMERA_MIN_X := -4.0
const CAMERA_MAX_X := 44.0
## Mausrad: so weit höchstens heraus (Vielfaches des Abstands) und Schritt je Raste.
const ZOOM_MAX := 2.6
const ZOOM_STEP := 1.12
const PAD_ZOOM := 8.0

var _look := Look.new()
var _scenery: Look.Scenery
var _fx: Fx
var _trail: Array = [] # letzte Lagen der fliegenden Figur auf der gezeigten Bahn
var _camera: Camera3D
var _phase := Phase.WAITING
var _time_left := Rules.PLAY_TIME
var _fort: Array = [] # Bauteile (siehe Rules.build_level)
var _map := 0 # Karte der Runde (Rules.Map)
var _levels: Array = [] # Level der Runde, je Durchgang eins
var _stage := 0
var _pause_left := 0.0 # Pause vor dem nächsten Level
var _trophies: Dictionary = {} # Spieler -> Pokale aus früheren Durchgängen
var _trophy_total := 0 # Pokale aller früheren Durchgänge
var _cam_pan := 0.0
var _zoom := 1.0
var _lane_of: Dictionary = {} # Spieler -> Bahn (Index)
var _lanes: Dictionary = {} # Spieler -> Teile aus Look.build_lane
var _visuals: Dictionary = {} # Spieler -> Array[Node3D]
var _goal: Dictionary = {} # Spieler -> Array[Vector3] (x, y, Drehung) vom Server
var _shown: Dictionary = {} # Spieler -> Array[Vector3] gerade gezeigt
var _down: Dictionary = {} # Spieler -> Array[bool] umgeworfen
var _blown: Dictionary = {} # Spieler -> { Index: true } explodiertes TNT (nur Server)
var _score: Dictionary = {}
var _shots: Dictionary = {} # übrige Schüsse
var _flying: Dictionary = {} # Spieler -> fliegt gerade
var _ball_goal: Dictionary = {} # Spieler -> Vector3
var _ball_shown: Dictionary = {}
var _characters: Dictionary = {}
var _carriers: Dictionary = {} # Spieler -> Node3D (trägt die Figur)
var _gone: Dictionary = {}
var _view := 0 # gezeigte Bahn (Index in players), in der Auswertung -1 = Überblick über alle Bahnen
var _pulling := false
var _pull := Vector2.ZERO
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _over_scores: Dictionary = {}

# Nur Server
var _phys: Node3D
var _bodies: Dictionary = {} # Spieler -> Array[RigidBody3D]
var _start_state: Dictionary = {} # Spieler -> Array[Vector3]
var _sent: Dictionary = {} # Spieler -> Array[Vector3] zuletzt geschickt
var _balls: Dictionary = {} # Spieler -> RigidBody3D
var _ball_time: Dictionary = {}
var _ball_rest: Dictionary = {}
var _sync_timer := 0.0
var _full_timer := FULL_INTERVAL
var _settle := -1.0
var _end_timer := -1.0
var _ending := false
var _phys_material := PhysicsMaterial.new()

# Bot (nur auf dem eigenen Rechner)
var _bot_rng := RandomNumberGenerator.new()
var _bot_timer := 1.5

# Anzeigen
var _hud: CanvasLayer
var _clock: HudKit.Clock
var _view_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _state: Hud
var _feed: VBoxContainer


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_hud = $HUD
	_bot_rng.randomize()
	_phys_material.friction = 1.0
	_phys_material.bounce = 0.05
	var plan := Rules.round_plan(GameManager.round_seed, Rules.MAP_IDS.values().find(CmdLine.get_value("map")),
			int(CmdLine.get_value("level", "0")) - 1)
	_map = plan[0]
	_levels = plan[1]
	_fort = Rules.build_level(_map, _levels[0])
	var visual := not NetworkManager.is_dedicated_server()
	if visual:
		_scenery = _look.build($World, p_players.size(), _map)
		_fx = Fx.of(self)
		Look.apply_mood($WorldEnvironment.environment, $Sun, _map)
	if is_server():
		_phys = Node3D.new()
		_phys.name = "Physik"
		add_child(_phys)
		_build_ground(p_players.size())
	for i in p_players.size():
		var id := p_players[i]
		_lane_of[id] = i
		_score[id] = 0
		_trophies[id] = 0
		_shots[id] = Rules.SHOTS
		_flying[id] = false
		var parts := _look.build_lane($World, _display_z(id), NetworkManager.get_player_color(id), _map) if visual \
				else [_empty_lane(Rules.lane_z(i))]
		_lanes[id] = parts
		_build_fort_for(id)
		var carrier := Node3D.new()
		parts[0].add_child(carrier)
		_carriers[id] = carrier
		var character: Character = CharacterScene.instantiate()
		carrier.add_child(character)
		character.setup_for_player(id)
		character.rotation.y = -PI / 2.0
		_characters[id] = character
	var own := players.find(local_id())
	_view = maxi(own, 0)
	_build_hud()
	if visual:
		_camera = Camera3D.new()
		_camera.fov = 55.0
		add_child(_camera)
		_camera.make_current()
		_place_camera(true)
	_place_figures(0.0)
	_update_hud()


## Bauwerk des Durchgangs auf der Bahn von id: Zustand, auf dem Server die Körper, mit Bild die Teile.
func _build_fort_for(id: int) -> void:
	var states: Array = []
	var downs: Array = []
	for piece: Dictionary in _fort:
		states.append(Vector3(piece["pos"].x, piece["pos"].y, 0.0))
		downs.append(false)
	_goal[id] = states
	_shown[id] = states.duplicate()
	_down[id] = downs
	_blown[id] = {}
	_ball_goal[id] = Vector3(Rules.POUCH.x, Rules.POUCH.y, 0.0)
	_ball_shown[id] = _ball_goal[id]
	if is_server():
		_build_bodies(id, Rules.lane_z(_lane_of[id]))
	var nodes: Array = []
	if not NetworkManager.is_dedicated_server():
		for piece: Dictionary in _fort:
			var node := _look.make_piece(piece)
			_lanes[id][0].add_child(node)
			node.position = Vector3(piece["pos"].x, piece["pos"].y, 0.0)
			nodes.append(node)
	_visuals[id] = nodes


func start() -> void:
	_phase = Phase.PLAYING
	_time_left = Rules.PLAY_TIME
	if is_server():
		# Ab hier zählt jede Bewegung (im Intro durfte sich alles setzen)
		for id: int in _bodies:
			_start_state[id] = _read_states(id)
	MinigameMusic.play(self, MinigameMusic.SLINGSHOT, -5.0) # 5 dB lauter abgemischt als die Rennmusik
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if players.all(func(p: int) -> bool: return _gone.has(p)):
		force_finish()


func force_finish() -> void:
	if _ending:
		return
	_ending = true
	_report_records()
	finish(make_ranking(_final_scores()))


func _physics_process(delta: float) -> void:
	if _pause_left > 0.0:
		_pause_left -= delta
		if _pause_left <= 0.0:
			_begin_stage()
	if _phase == Phase.PLAYING:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		if not NetworkManager.is_dedicated_server():
			Sfx.countdown(before, _time_left, self)
		_bot_tick(delta)
	if is_server() and not _ending:
		_server_tick(delta)


func _process(delta: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	if can_capture_mouse() and not GameManager.local_menu_open:
		_cam_pan = clampf(_cam_pan + Input.get_axis("move_left", "move_right") * PAN_SPEED * delta, -PAN_LIMIT, PAN_LIMIT)
		_pad_zoom(delta)
	_update_pull()
	_place_pieces(delta)
	_place_figures(delta)
	_update_trail()
	_place_camera(false)
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server() or not can_capture_mouse():
		return
	if event.is_action_pressed("spectate_next") or event.is_action_pressed("spectate_prev"):
		var step := 1 if event.is_action_pressed("spectate_next") else -1
		if _phase == Phase.OVER: # in der Auswertung gibt es dazu den Überblick (-1)
			_view = posmod(_view + 1 + step, players.size() + 1) - 1
		else:
			_view = posmod(_view + step, players.size())
		_pulling = false
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var out: bool = event.button_index == MOUSE_BUTTON_WHEEL_DOWN
		_zoom = clampf(_zoom * (ZOOM_STEP if out else 1.0 / ZOOM_STEP), 1.0, ZOOM_MAX)
		return
	var me := local_id()
	if event.is_action_pressed("primary") and _can_shoot(me):
		_view = players.find(me) # zielen geht nur auf der eigenen Bahn
		_cam_pan = 0.0 # die Schleuder muss im Bild sein
		_pulling = true
		_update_pull()
	elif event.is_action_released("primary") and _pulling:
		_pulling = false
		var shot := Rules.shot_from_pull(_pull)
		if not shot.is_empty() and shot[1] >= Rules.MIN_POWER and _can_shoot(me):
			rpc_server(&"_rpc_fire", shot[0], shot[1])
	elif event.is_action_pressed("aim") and _pulling:
		_pulling = false


## Controller: Steuerkreuz runter zoomt heraus, hoch wieder heran, so schnell wie PAD_ZOOM Rasten des Mausrads je Sekunde.
func _pad_zoom(delta: float) -> void:
	var pad := MenuPad.pad()
	var way := int(MenuPad.is_down(pad, JOY_BUTTON_DPAD_DOWN)) - int(MenuPad.is_down(pad, JOY_BUTTON_DPAD_UP))
	if way != 0:
		_zoom = clampf(_zoom * pow(ZOOM_STEP, way * PAD_ZOOM * delta), 1.0, ZOOM_MAX)


## Darf der Spieler jetzt schießen (Sicht des eigenen Rechners)?
func _can_shoot(id: int) -> bool:
	return _phase == Phase.PLAYING and _time_left > 0.0 and is_participant(id) and _shots.has(id) \
			and _shots[id] > 0 and not _flying[id] and not _gone.has(id)


# --- Server: Physik --------------------------------------------------------------

func _build_ground(lanes: int) -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var depth := lanes * Rules.LANE_GAP + 20.0
	box.size = Vector3(120.0, 2.0, depth)
	shape.shape = box
	ground.add_child(shape)
	ground.physics_material_override = _phys_material
	ground.position = Vector3(25.0, -1.0, Rules.lane_z(lanes - 1) / 2.0)
	_phys.add_child(ground)


func _build_bodies(id: int, z: float) -> void:
	var bodies: Array = []
	for piece: Dictionary in _fort:
		var size: Vector2 = piece["size"]
		var body := _make_body(Vector3(size.x, size.y, 1.0), Rules.mass_of(piece))
		body.position = Vector3(piece["pos"].x, piece["pos"].y, z)
		if piece["mat"] == Rules.Mat.TNT: # Stöße messen (Kontaktimpulse)
			body.contact_monitor = true
			body.max_contacts_reported = 8
		_phys.add_child(body)
		bodies.append(body)
	_bodies[id] = bodies
	_sent[id] = _read_states(id)
	_start_state[id] = _sent[id].duplicate()


func _make_body(size: Vector3, mass: float, sphere := false) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	var shape := CollisionShape3D.new()
	if sphere:
		var ball := SphereShape3D.new()
		ball.radius = size.x
		shape.shape = ball
	else:
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
	body.add_child(shape)
	# Jede Bahn ist eine Ebene: nur x/y bewegen, nur um z drehen
	body.axis_lock_linear_z = true
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.physics_material_override = _phys_material
	body.gravity_scale = Rules.MOON_GRAVITY if has_mutation("mondschwerkraft") else 1.0
	return body


func _read_states(id: int) -> Array:
	var states: Array = []
	for body: RigidBody3D in _bodies[id]:
		states.append(_body_state(body))
	return states


static func _body_state(body: RigidBody3D) -> Vector3:
	return Vector3(body.position.x, body.position.y, body.rotation.z)


func _server_tick(delta: float) -> void:
	if _phase == Phase.PLAYING:
		for id: int in _bodies:
			_server_check_tnt(id)
			_server_check_lane(id)
	if _phase != Phase.WAITING:
		for id: int in _balls.keys():
			_server_check_ball(id, delta)
	_sync_timer -= delta
	_full_timer -= delta
	if _full_timer <= 0.0:
		_full_timer = FULL_INTERVAL
		_sync_timer = SYNC_INTERVAL
		_send_states(true)
	elif _sync_timer <= 0.0:
		_sync_timer = SYNC_INTERVAL
		_send_states(false)
	if _phase != Phase.PLAYING:
		if _phase == Phase.OVER:
			_end_timer -= delta
			if _end_timer <= 0.0:
				_ending = true
				_report_records()
				finish(make_ranking(_final_scores()))
		return
	# Alle fertig (oder Zeit um und nichts fliegt mehr): kurz nachwackeln lassen, dann Auswertung
	var all_done := players.all(func(id: int) -> bool:
		return _gone.has(id) or (not _flying[id] and (_shots[id] <= 0 or _time_left <= 0.0)))
	if not all_done:
		_settle = -1.0
		return
	if _settle < 0.0:
		_settle = SETTLE_TIME
	_settle -= delta
	if _settle <= 0.0:
		for id: int in _bodies:
			_server_check_lane(id)
		if _stage + 1 < _levels.size():
			# Nächstes Level
			_settle = -1.0
			_on_stage(_stage + 1)
			rpc_clients(&"_rpc_stage", _stage)
			return
		_send_states(true) # letzter vollständiger Stand vor der Auswertung (zuverlässig, kommt vorher an)
		var ids: Array = []
		var scores: Array = []
		for id in players:
			ids.append(id)
			scores.append(_score[id])
		_on_over(ids, scores)
		rpc_clients(&"_rpc_over", ids, scores)
		_end_timer = END_DELAY


## Neu umgeworfene Teile zählen; liegen alle Pokale, gibt es den Bonus für übrige Schüsse.
func _server_check_lane(id: int) -> void:
	if _gone.has(id) or not _start_state.has(id):
		return
	var bodies: Array = _bodies[id]
	var start: Array = _start_state[id]
	var downs: Array = _down[id]
	var hit := PackedInt32Array()
	for i in bodies.size():
		if downs[i]:
			continue
		if _blown[id].has(i) or Rules.knocked(_fort[i]["mat"], start[i], _body_state(bodies[i])):
			hit.append(i)
	var bonus := 0
	if _phase == Phase.PLAYING and not _flying[id] and _shots[id] > 0 and _targets_left(id, hit) == 0:
		bonus = _shots[id] * Rules.bonus_per_shot(_fort)
	if hit.is_empty() and bonus == 0:
		return
	var score: int = _score[id] + bonus
	for i in hit:
		score += Rules.points_for(_fort[i]["mat"])
	var shots: int = 0 if bonus > 0 else _shots[id]
	_on_knocked(id, hit, score, shots, bonus)
	rpc_clients(&"_rpc_knocked", id, hit, score, shots, bonus)


## TNT zündet bei einem harten Stoß (Summe der Kontaktimpulse in einem Physikschritt), wenn es schnell
## fliegt oder umgeworfen wird. Nur während gespielt wird (im Intro und in der Pause setzt sich alles).
func _server_check_tnt(id: int) -> void:
	if _gone.has(id) or not _start_state.has(id):
		return
	var bodies: Array = _bodies[id]
	for i in _fort.size():
		if _fort[i]["mat"] != Rules.Mat.TNT or _blown[id].has(i) or _down[id][i]:
			continue
		var body: RigidBody3D = bodies[i]
		var push := 0.0
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state:
			for c in state.get_contact_count():
				push += state.get_contact_impulse(c).length()
		if push >= Rules.TNT_IMPULSE or body.linear_velocity.length() >= Rules.TNT_SPEED \
				or Rules.knocked(Rules.Mat.TNT, _start_state[id][i], _body_state(body)):
			_explode(id, i)


## TNT explodiert: verschwindet und stößt alles im Umkreis weg (näher = stärker, unabhängig vom
## Gewicht). Anderes TNT fliegt dabei schnell genug, um im nächsten Schritt selbst zu zünden.
func _explode(id: int, index: int) -> void:
	_blown[id][index] = true
	var bodies: Array = _bodies[id]
	var center: RigidBody3D = bodies[index]
	var origin := center.position
	center.freeze = true
	center.collision_layer = 0
	center.collision_mask = 0
	var others: Array = bodies.duplicate()
	if _balls.has(id):
		others.append(_balls[id])
	for body: RigidBody3D in others:
		if body == center or body.freeze:
			continue
		var offset := body.position - origin
		offset.z = 0.0
		var distance := offset.length()
		if distance >= Rules.TNT_RADIUS:
			continue
		var dir := (offset / distance if distance > 0.01 else Vector3.UP) + Vector3.UP * 0.4
		body.apply_central_impulse(dir.normalized() * Rules.TNT_PUSH * (1.0 - distance / Rules.TNT_RADIUS) * body.mass)
	NetworkManager.log_info("Schleuder-TNT: Bahn von %s" % get_player_name(id))


func _targets_left(id: int, extra := PackedInt32Array()) -> int:
	var left := 0
	for i in _fort.size():
		if _fort[i]["mat"] == Rules.Mat.TARGET and not _down[id][i] and not extra.has(i):
			left += 1
	return left


func _server_check_ball(id: int, delta: float) -> void:
	var ball: RigidBody3D = _balls[id]
	_ball_time[id] += delta
	if ball.linear_velocity.length() < Rules.REST_SPEED:
		_ball_rest[id] += delta
	else:
		_ball_rest[id] = 0.0
	var pos := ball.position
	if _ball_rest[id] >= Rules.REST_TIME or _ball_time[id] >= Rules.FLIGHT_MAX or pos.x > Rules.OUT_X \
			or pos.y < -5.0 or _gone.has(id):
		_server_end_shot(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(angle: float, power: float) -> void:
	_server_fire(get_sender_id(), angle, power)


func _server_fire(id: int, angle: float, power: float) -> void:
	if not is_server() or _ending or _phase != Phase.PLAYING or _time_left <= 0.0:
		return
	if not _shots.has(id) or _shots[id] <= 0 or _flying[id] or _gone.has(id):
		return
	if not Rules.valid_shot(angle, power):
		return
	var body := _make_body(Vector3(Rules.BALL_RADIUS, 0.0, 0.0), Rules.BALL_MASS, true)
	body.continuous_cd = true
	body.position = Vector3(Rules.POUCH.x, Rules.POUCH.y, Rules.lane_z(_lane_of[id]))
	var v := Rules.launch_velocity(angle, power)
	body.linear_velocity = Vector3(v.x, v.y, 0.0)
	body.angular_velocity = Vector3(0.0, 0.0, -4.0 * power)
	_phys.add_child(body)
	_balls[id] = body
	_ball_time[id] = 0.0
	_ball_rest[id] = 0.0
	var shots: int = _shots[id] - 1
	NetworkManager.log_info("Schleuder-Schuss: %s (Winkel %.2f, Kraft %.2f, noch %d)" % [get_player_name(id), angle, power, shots])
	_on_shot(id, shots)
	rpc_clients(&"_rpc_shot", id, shots)


func _server_end_shot(id: int) -> void:
	var ball: RigidBody3D = _balls[id]
	_balls.erase(id)
	ball.queue_free()
	_on_shot_end(id)
	rpc_clients(&"_rpc_shot_end", id)


## Lage der Teile an alle: full = alle, sonst nur bewegte (und fliegende Figuren).
func _send_states(full: bool) -> void:
	var keys := PackedInt32Array()
	var values := PackedFloat32Array()
	for id: int in _bodies:
		var lane: int = _lane_of[id]
		var bodies: Array = _bodies[id]
		var sent: Array = _sent[id]
		for i in bodies.size():
			var state := _body_state(bodies[i])
			if not full and _same(state, sent[i]):
				continue
			sent[i] = state
			keys.append(lane * 256 + i)
			values.append_array([state.x, state.y, state.z])
		if _balls.has(id):
			var state := _body_state(_balls[id])
			keys.append(lane * 256 + BALL_KEY)
			values.append_array([state.x, state.y, state.z])
	if keys.is_empty():
		return
	if full:
		_apply_states(keys, values) # auch der Server merkt sich den geschickten Stand (für die Prüfsumme)
	# Die Bauwerke setzen sich schon im Ladescreen: nur an Clients, die das Minispiel geladen haben (sonst
	# „Node not found“ dort). Wer später fertig ist, bekommt mit dem nächsten vollen Stand alles.
	for peer in GameManager.get_viewers():
		if not GameManager.has_loaded(peer) or not NetworkManager.is_peer_connected(peer):
			continue
		if full:
			_rpc_states_full.rpc_id(peer, _stage, keys, values)
		else:
			_rpc_states.rpc_id(peer, _stage, keys, values)


static func _same(a: Vector3, b: Vector3) -> bool:
	return absf(a.x - b.x) < 0.004 and absf(a.y - b.y) < 0.004 and absf(angle_difference(a.z, b.z)) < 0.004


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

## stage: Durchgang, aus dem der Stand stammt (verspätete Pakete der vorigen Karte fallen weg).
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(stage: int, keys: PackedInt32Array, values: PackedFloat32Array) -> void:
	if stage == _stage:
		_apply_states(keys, values)


@rpc("authority", "call_remote", "reliable")
func _rpc_states_full(stage: int, keys: PackedInt32Array, values: PackedFloat32Array) -> void:
	if stage == _stage:
		_apply_states(keys, values)


@rpc("authority", "call_remote", "reliable")
func _rpc_stage(stage: int) -> void:
	_on_stage(stage)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(id: int, shots: int) -> void:
	_on_shot(id, shots)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot_end(id: int) -> void:
	_on_shot_end(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_knocked(id: int, hit: PackedInt32Array, score: int, shots: int, bonus: int) -> void:
	_on_knocked(id, hit, score, shots, bonus)


@rpc("authority", "call_remote", "reliable")
func _rpc_over(ids: Array, scores: Array) -> void:
	_on_over(ids, scores)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _apply_states(keys: PackedInt32Array, values: PackedFloat32Array) -> void:
	if keys.size() * 3 != values.size():
		return
	for k in keys.size():
		var lane := keys[k] / 256
		var index := keys[k] % 256
		if lane < 0 or lane >= players.size():
			continue
		var id := players[lane]
		var state := Vector3(values[3 * k], values[3 * k + 1], values[3 * k + 2])
		if index == BALL_KEY:
			_ball_goal[id] = state
		elif index < _fort.size():
			_goal[id][index] = state


## Nächstes Level: neues Bauwerk auf allen Bahnen, wieder volle Schüsse, kurze Pause mit dem Namen
## des Levels; danach geht es weiter (_begin_stage). Punkte bleiben.
func _on_stage(stage: int) -> void:
	if stage <= _stage or stage >= _levels.size():
		return
	for id in players:
		_trophies[id] += Rules.count_targets(_fort) - _targets_left(id)
	_trophy_total += Rules.count_targets(_fort)
	_stage = stage
	_fort = Rules.build_level(_map, _levels[stage])
	for id in players:
		for node: Node3D in _visuals[id]:
			node.queue_free()
		if _bodies.has(id):
			for body: RigidBody3D in _bodies[id]:
				_phys.remove_child(body) # sofort weg, sonst stößt es mit dem neuen Bauwerk zusammen
				body.queue_free()
		if _balls.has(id):
			_phys.remove_child(_balls[id])
			_balls[id].queue_free()
			_balls.erase(id)
		_shots[id] = 0 if _gone.has(id) else Rules.SHOTS
		_flying[id] = false
		_build_fort_for(id)
	_phase = Phase.WAITING
	_pause_left = Rules.STAGE_PAUSE
	_time_left = Rules.PLAY_TIME
	_pulling = false
	_cam_pan = 0.0
	if not NetworkManager.is_dedicated_server():
		_add_feed(tr("Level %d: %s") % [stage + 1, _level_name(stage)], Color(1.0, 0.85, 0.4))
		Sfx.play("jubel", -12.0, 0.0, self)
		_place_camera(true)


## Pause vorbei: Ab hier zählt jede Bewegung (das neue Bauwerk durfte sich setzen).
func _begin_stage() -> void:
	_pause_left = 0.0
	if _phase != Phase.WAITING:
		return
	_phase = Phase.PLAYING
	if is_server():
		for id: int in _bodies:
			_start_state[id] = _read_states(id)


func _on_shot(id: int, shots: int) -> void:
	if not _shots.has(id):
		return
	_shots[id] = shots
	_flying[id] = true
	_ball_goal[id] = Vector3(Rules.POUCH.x, Rules.POUCH.y, 0.0)
	_ball_shown[id] = _ball_goal[id]
	if id == local_id():
		_pulling = false
		_cam_pan = 0.0
	if _shows(id):
		Sfx.play("zoom", -8.0 if id == local_id() else -16.0, 0.1, self, 0.8)
		Sfx.play("wind", -14.0, 0.1, self, 1.3)


func _on_shot_end(id: int) -> void:
	if not _flying.has(id):
		return
	_flying[id] = false
	if _shows(id):
		Sfx.play("landung", -8.0, 0.1, self)


func _on_knocked(id: int, hit: PackedInt32Array, score: int, shots: int, bonus: int) -> void:
	if not _down.has(id):
		return
	var targets := 0
	var booms := 0
	for i in hit:
		if i >= 0 and i < _fort.size():
			_down[id][i] = true
			if _fort[i]["mat"] == Rules.Mat.TARGET:
				targets += 1
				_hide_target(id, i)
			elif _fort[i]["mat"] == Rules.Mat.TNT:
				booms += 1
				if _visuals.has(id) and i < _visuals[id].size() and _lanes[id].size() > 1:
					var shown: Vector3 = _shown[id][i]
					_look.explode(_lanes[id][0], Vector3(shown.x, shown.y, 0.0))
				_hide_target(id, i)
	_show_hits(id, hit)
	var gained: int = score - _score[id]
	_score[id] = score
	_shots[id] = shots
	if id != local_id() and not _shows(id):
		return
	if booms > 0:
		Sfx.play("explosion", -4.0 if id == local_id() else -12.0, 0.1, self)
	if targets > 0:
		Sfx.play("ziel", -6.0 if id == local_id() else -14.0, 0.1, self)
	elif not hit.is_empty():
		Sfx.play("broeckeln", -10.0 if id == local_id() else -18.0, 0.15, self)
	if id != local_id():
		return
	if bonus > 0:
		_add_feed(tr("Alle Pokale! Bonus +%d") % bonus, Color(1.0, 0.85, 0.3))
		Sfx.play("jubel", -6.0, 0.0, self)
	elif gained > 0:
		_add_feed((tr("+%d  Pokal!") % gained) if targets > 0 else "+%d" % gained,
				Color(1.0, 0.85, 0.3) if targets > 0 else Color(0.9, 0.95, 1.0))


## Ein geholter Pokal (oder explodiertes TNT) verschwindet (nur auf der Bahn des Schützen), so sieht
## man, welche noch stehen.
## Auf dem Server wird sein Körper eingefroren und ohne Kollision, damit nichts Unsichtbares im Weg liegt.
func _hide_target(id: int, i: int) -> void:
	if _visuals.has(id) and i < _visuals[id].size():
		(_visuals[id][i] as Node3D).visible = false
	if _bodies.has(id) and i < _bodies[id].size():
		var body: RigidBody3D = _bodies[id][i]
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0


func _on_over(ids: Array, scores: Array) -> void:
	_phase = Phase.OVER
	_pulling = false
	_view = -1 # Überblick über alle Bahnen
	for i in ids.size():
		if _score.has(ids[i]):
			_score[ids[i]] = scores[i]
			_over_scores[ids[i]] = scores[i]
	var parts: Array = []
	for id in players:
		parts.append("%s=%d" % [get_player_name(id), _score[id]])
	NetworkManager.log_info("Schleuder-Ende: %s" % ", ".join(parts))
	NetworkManager.log_info("Schleuder-Lage: %d" % layout_checksum())
	if _scenery:
		_scenery.cheer()


## Prüfsumme über die Lage aller Teile, wie sie der Server zuletzt vollständig geschickt hat
## (für den Netztest: alle Rechner müssen dieselbe sehen).
func layout_checksum() -> int:
	var sum := 0
	for id in players:
		for i in _goal[id].size():
			var state: Vector3 = _goal[id][i]
			sum += (i + 1) * (roundi(state.x * 100.0) + 3 * roundi(state.y * 100.0) + 7 * roundi(state.z * 100.0))
	return sum


func _on_player_left(id: int) -> void:
	_gone[id] = true
	if is_server() and _balls.has(id):
		_balls[id].queue_free()
		_balls.erase(id)
	if _flying.has(id):
		_flying[id] = false
	if _characters.has(id):
		_characters[id].visible = false


func _final_scores() -> Dictionary:
	var result := {}
	for id in players:
		result[id] = -1 if _gone.has(id) else _score[id]
	return result


func _report_records() -> void:
	for id in players:
		if not _gone.has(id):
			report_record([id], float(_score[id]))


func _shows(id: int) -> bool:
	return _view >= 0 and _view < players.size() and players[_view] == id


# --- Darstellung --------------------------------------------------------------------

## Bauteile an ihre Lage (Server: direkt aus der Physik, Clients weich zum Wert vom Server).
func _place_pieces(delta: float) -> void:
	var weight := 1.0 - exp(-18.0 * delta)
	for id: int in _visuals:
		var nodes: Array = _visuals[id]
		var goal: Array = _goal[id]
		var shown: Array = _shown[id]
		for i in nodes.size():
			var state: Vector3
			if is_server():
				state = _body_state(_bodies[id][i])
			else:
				state = _blend(shown[i], goal[i], weight)
			shown[i] = state
			var node: Node3D = nodes[i]
			node.position = Vector3(state.x, state.y, 0.0)
			node.rotation = Vector3(0.0, 0.0, state.z)
		if _flying[id]:
			var ball: Vector3
			if is_server() and _balls.has(id):
				ball = _body_state(_balls[id])
			else:
				ball = _blend(_ball_shown[id], _ball_goal[id], weight)
			_ball_shown[id] = ball


static func _blend(from: Vector3, to: Vector3, weight: float) -> Vector3:
	if Vector2(to.x - from.x, to.y - from.y).length() > 4.0:
		return to
	return Vector3(lerpf(from.x, to.x, weight), lerpf(from.y, to.y, weight), lerp_angle(from.z, to.z, weight))


## Figuren: in der Schleuder (klein, geduckt), im Flug (dreht sich mit) oder daneben stehend.
func _place_figures(_delta: float) -> void:
	for id: int in _carriers:
		if _gone.has(id):
			continue
		var carrier: Node3D = _carriers[id]
		var character: Character = _characters[id]
		var pouch := Rules.POUCH
		if _flying[id]:
			var ball: Vector3 = _ball_shown[id]
			carrier.position = Vector3(ball.x, ball.y, 0.0)
			carrier.rotation = Vector3(0.0, 0.0, ball.z)
			character.scale = Vector3.ONE * BALL_SCALE
			character.position = Vector3(0.0, -0.45, 0.0)
			character.anim = "fall"
		elif _shots[id] > 0 and _phase != Phase.OVER and (_phase == Phase.WAITING or _time_left > 0.0):
			if id == local_id() and _pulling:
				pouch += _pull
			carrier.position = Vector3(pouch.x, pouch.y, 0.0)
			carrier.rotation = Vector3.ZERO
			character.scale = Vector3.ONE * BALL_SCALE
			character.position = Vector3(0.0, -0.45, 0.0)
			character.anim = "crouch"
		else:
			carrier.position = Vector3(STAND_POS.x, STAND_POS.y, 0.0)
			carrier.rotation = Vector3.ZERO
			character.scale = Vector3.ONE
			character.position = Vector3.ZERO
			character.anim = "cheer" if _targets_left(id) == 0 else "idle"
		if _lanes[id].size() > 1:
			_look.set_band(_lanes[id], pouch)
			var aim := PackedVector2Array()
			if id == local_id() and _pulling:
				var shot := Rules.shot_from_pull(_pull)
				if not shot.is_empty() and shot[1] >= Rules.MIN_POWER:
					aim = Rules.trajectory(shot[0], shot[1], Rules.gravity(has_mutation("mondschwerkraft")), Look.AIM_DOTS, Look.AIM_DT)
			_look.show_aim(_lanes[id], aim)


## Zug an der Schleuder aus der Mausposition (Schnitt mit der Ebene der eigenen Bahn).
func _update_pull() -> void:
	if not _pulling or _camera == null:
		return
	if not _can_shoot(local_id()) or not can_capture_mouse():
		_pulling = false
		return
	if MenuPad.pad() >= 0: # Controller: Der rechte Stick ist der Zug selbst, ganz ausgelenkt = volle Kraft
		var stick := PadPlay.stick_of(MenuPad.pad(), JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		_set_pull(Vector2(stick.x, -stick.y) * Rules.MAX_PULL)
		return
	var z := _display_z(local_id())
	var screen := get_viewport().get_mouse_position()
	var origin := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	if absf(dir.z) < 0.001:
		return
	var point := origin + dir * ((z - origin.z) / dir.z)
	_set_pull(Vector2(point.x, point.y) - Rules.POUCH)


func _set_pull(pull: Vector2) -> void:
	_pull = pull.limit_length(Rules.MAX_PULL)
	if Rules.POUCH.y + _pull.y < 0.4: # nicht in den Boden ziehen
		_pull.y = 0.4 - Rules.POUCH.y


func _place_camera(snap: bool) -> void:
	if _camera == null:
		return
	var target_pos: Vector3
	var target_look: Vector3
	var z := INF # Überblick: alle Bahnen sichtbar
	if _view >= 0:
		var view := mini(_view, players.size() - 1)
		var id: int = players[view]
		z = _display_z(id)
		var center_x := 14.0
		if _flying.get(id, false):
			center_x = clampf(_ball_shown[id].x - 6.0, 14.0, 40.0)
		center_x = clampf(center_x + _cam_pan, CAMERA_MIN_X, CAMERA_MAX_X)
		# Herausgezoomt: weiter weg, höher und etwas weiter nach hinten (die Bauwerke bleiben im Bild)
		center_x = clampf(center_x + (_zoom - 1.0) * 6.0, CAMERA_MIN_X, CAMERA_MAX_X + 10.0)
		target_pos = Vector3(center_x, 4.2 + (_zoom - 1.0) * 7.0, z + 16.5 * _zoom)
		target_look = Vector3(center_x, 3.6, z - (_zoom - 1.0) * 4.0)
		if id != local_id():
			show_spectating(id)
	else:
		# Schräg von vorn links oben: die Bahnen staffeln sich nach hinten. Blickpunkt zwischen allen
		# Bahnen, so weit weg, dass alle (Schleuder bis Bauwerk) in Breite und Höhe ins Bild passen.
		var depth := -Rules.lane_z(players.size() - 1)
		# Vordere Bahnen wirken größer: Blickpunkt etwas vor die Mitte
		target_look = Vector3(OVERVIEW_LENGTH / 2.0, 1.0, -depth * 0.3)
		var across := OVERVIEW_LENGTH * cos(OVERVIEW_YAW) + depth * sin(OVERVIEW_YAW) + 6.0
		var along := OVERVIEW_LENGTH * sin(OVERVIEW_YAW) + depth * cos(OVERVIEW_YAW)
		var tilt := tan(deg_to_rad(_camera.fov / 2.0))
		var aspect := get_viewport().get_visible_rect().size.aspect()
		var distance := 0.7 * _zoom * maxf(across / (tilt * aspect), (along * sin(OVERVIEW_PITCH) + 8.0) / tilt)
		target_pos = target_look + Vector3(-sin(OVERVIEW_YAW) * cos(OVERVIEW_PITCH), sin(OVERVIEW_PITCH),
				cos(OVERVIEW_YAW) * cos(OVERVIEW_PITCH)) * distance
		target_look.x += _cam_pan
		target_pos.x += _cam_pan
	var weight := 1.0 if snap else 0.08
	_cam_pos = _cam_pos.lerp(target_pos, weight)
	_cam_look = _cam_look.lerp(target_look, weight)
	_camera.position = _cam_pos
	_camera.look_at(_cam_look)
	# Bahnen vor der gezeigten (zur Kamera hin) verdecken sie: ausblenden
	for other: int in _lanes:
		_lanes[other][0].visible = _lanes[other][0].position.z <= z + 0.1


## Wo die Bahn von id auf diesem Rechner steht: die eigene ganz vorn, die anderen in ihrer
## Reihenfolge dahinter (Zuschauer sehen die echte Reihenfolge).
func _display_z(id: int) -> float:
	var order := players.duplicate()
	var me := local_id()
	if order.has(me):
		order.erase(me)
		order.push_front(me)
	return Rules.lane_z(maxi(0, order.find(id)))


func _empty_lane(z: float) -> Node3D:
	var lane := Node3D.new()
	lane.position = Vector3(0.0, 0.0, z)
	$World.add_child(lane)
	return lane


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	var kit := HudKit.make(self)
	_state = Hud.new()
	kit.add(_state, HudKit.TOP_LEFT)
	_clock = HudKit.Clock.new(tr("Level 1 von %d") % _levels.size())
	kit.add(_clock, HudKit.TOP)
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 230.0
	_board.max_height = 310.0 # auch mit zwölf Zeilen über den Bauwerken
	kit.add(_board, HudKit.TOP_RIGHT)
	_view_label = _label(26, Color.WHITE)
	PartyTheme.make_title(_view_label, 24, Color.WHITE)
	_view_label.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 18.0, 4.0))
	_view_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_place(_view_label, 0.5, 1.0, 0, -104, 0, -62)
	_hint_label = _label(16, PartyTheme.SOFT)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_hint_label, 0.5, 1.0, -620, -58, 620, -8)
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_feed, 0.0, 0.0, 26, 204, 460, 436) # unter der Tafel


func _update_hud() -> void:
	if _state == null:
		return
	var me := local_id()
	var playing := is_participant() and _shots.has(me) and not _gone.has(me)
	var over := _phase == Phase.OVER
	var total := Rules.count_targets(_fort)
	_state.visible = playing and not over
	if _state.visible:
		_state.show_state(["%s: %s" % [tr(Rules.MAP_NAMES[_map]), _level_name(_stage)], _score[me], _shots[me], Rules.SHOTS,
				total - _targets_left(me), total, Rules.bonus_per_shot(_fort)])
	_clock.visible = not over
	_clock.set_time(_time_left)
	_clock.set_caption(tr("Gleich: Level %d") % (_stage + 1) if _pause_left > 0.0 else tr("Level %d von %d") % [_stage + 1, _levels.size()])
	var extra := {}
	for id in players:
		extra[id] = { "gone": _gone.has(id) }
		if over: # Auswertung: Punkte und Pokale der ganzen Runde
			extra[id]["value"] = "%d  (%d/%d)" % [_score[id], _trophies[id] + total - _targets_left(id), _trophy_total + total]
	_board.title = "Punkte (Pokale)" if over else "Punkte"
	_board.show_scores(self, _final_scores(), true, extra) # wie gewertet: Punkte Gegangener zählen auch im Team nicht
	var owner: int = players[clampi(_view, 0, players.size() - 1)]
	if _view < 0:
		_view_label.text = "Alle Bahnen"
	else:
		_view_label.text = tr("Deine Bahn") if owner == me else tr("Bahn von %s") % get_player_name(owner)
	if over:
		_hint_label.text = Keybinds.fill(tr(PadPlay.text("{spectate_prev} / {spectate_next}: Bahn wechseln · {move_left} / {move_right}: Kamera · Mausrad: Zoom"))) # loc
	elif playing and _view >= 0 and owner == me and _can_shoot(me):
		_hint_label.text = Keybinds.fill(tr(PadPlay.text("{primary} gedrückt halten und nach hinten ziehen, loslassen: Abschuss · {aim}: abbrechen · {spectate_prev} / {spectate_next}: andere Bahnen · {move_left} / {move_right}: Kamera · Mausrad: Zoom"))) # loc
	else:
		_hint_label.text = Keybinds.fill(tr(PadPlay.text("{spectate_prev} / {spectate_next}: Bahn wechseln · {move_left} / {move_right}: Kamera · Mausrad: Zoom"))) # loc


## Flugspur der gezeigten Bahn, auf den anderen aus.
func _update_trail() -> void:
	var shown: int = players[_view] if _view >= 0 and _view < players.size() else -1
	if shown < 0 or not _flying[shown]:
		_trail.clear()
	else:
		var ball: Vector3 = _ball_shown[shown]
		var at := Vector2(ball.x, ball.y)
		if not _trail.is_empty() and at.distance_to(_trail[-1]) > 6.0: # andere Bahn oder neuer Schuss
			_trail.clear()
		if _trail.is_empty() or at.distance_to(_trail[-1]) > 0.55:
			_trail.append(at)
		if _trail.size() > Look.TRAIL + 2:
			_trail.pop_front()
	for id: int in _lanes:
		_look.show_trail(_lanes[id], _trail if id == shown else [])


## Splitter an den umgeworfenen Teilen, Konfetti und Jubel bei Pokalen (nur auf der gezeigten Bahn).
func _show_hits(id: int, hit: PackedInt32Array) -> void:
	if _fx == null or not _shows(id):
		return
	var bursts := 0
	for i in hit:
		if i < 0 or i >= _fort.size() or bursts >= 5:
			continue
		bursts += 1
		var shown: Vector3 = _shown[id][i]
		var at: Vector3 = _lanes[id][0].position + Vector3(shown.x, shown.y, 0.5)
		match _fort[i]["mat"]:
			Rules.Mat.TARGET:
				_fx.confetti(at, [Color(1.0, 0.8, 0.25), Color.WHITE, NetworkManager.get_player_color(id)])
				_scenery.cheer()
			Rules.Mat.TNT:
				_fx.splinters(at, Color(1.0, 0.5, 0.15), 18, 1.6)
				_fx.dust(at, 2.0, Color(0.4, 0.37, 0.37))
			Rules.Mat.ICE:
				_fx.splinters(at, Color(0.7, 0.92, 1.0), 10, 0.7)
			Rules.Mat.STONE:
				_fx.dust(at, 0.8, Color(0.72, 0.72, 0.76))
			_:
				_fx.splinters(at, Color(0.72, 0.5, 0.28), 10, 0.7)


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


func _level_name(stage: int) -> String:
	return tr(Rules.LEVEL_NAMES[_map][_levels[stage]])


func _add_feed(text: String, color: Color) -> void:
	if _feed == null:
		return
	var label := _label(22, color)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_feed.add_child(label)
	while _feed.get_child_count() > 5:
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
	var tween := label.create_tween()
	tween.tween_interval(1.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.tween_callback(label.queue_free)


# --- Testbots (--bot) --------------------------------------------------------------

## Zielt auf einen stehenden Pokal: zufälliger Winkel, Kraft aus der Wurfparabel, Fehler nach Stärke.
func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not _can_shoot(local_id()):
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(_bot_rng.randf_range(1.0, 2.5))
	var shot := bot_aim(local_id(), _bot_rng)
	rpc_server(&"_rpc_fire", shot[0], shot[1])


## Winkel und Kraft für einen Bot-Schuss auf der Bahn von id (auch für den Test): Ziel ist ein zufälliger
## stehender Pokal oder eine TNT-Kiste.
func bot_aim(id: int, rng: RandomNumberGenerator) -> Array:
	var aims: Array[Vector2] = []
	for i in _fort.size():
		var mat: int = _fort[i]["mat"]
		if (mat == Rules.Mat.TARGET or mat == Rules.Mat.TNT) and not _down[id][i] and not _blown[id].has(i):
			var state: Vector3 = _body_state(_bodies[id][i]) if is_server() else _goal[id][i]
			aims.append(Vector2(state.x, state.y))
	if aims.is_empty():
		aims.append(Vector2(Rules.FORT_X + 4.0, 1.5))
	var aim: Vector2 = aims[rng.randi_range(0, aims.size() - 1)]
	var g := Rules.gravity(has_mutation("mondschwerkraft"))
	var angles: Array = [0.2, 0.35, 0.5, 0.65, 0.8, 1.0]
	for i in range(angles.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: float = angles[i]
		angles[i] = angles[j]
		angles[j] = swap
	for angle: float in angles:
		var power := Rules.power_for(angle, aim, g)
		if power > 0.0:
			var a := clampf(angle + rng.randf_range(-1.0, 1.0) * BotLevel.aim_error(0.025), Rules.MIN_ANGLE, Rules.MAX_ANGLE)
			var p := clampf(power * (1.0 + rng.randf_range(-1.0, 1.0) * BotLevel.aim_error(0.025)), Rules.MIN_POWER, 1.0)
			return [a, p]
	return [0.6, 0.8]
