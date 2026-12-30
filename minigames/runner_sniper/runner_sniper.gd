extends Minigame
## Sniper vs Runner: Die Runner laufen über Markt, Güterbahnhof und Baustelle bis in den Rohbau, die
## Sniper schießen vom Turm. Ein Treffer reicht. Im Rohbau bekommt ein Runner selbst ein
## Gewehr (Ego-Sicht) und kann die Sniper erschießen. Alle Zahlen stehen in rules.gd,
## die Strecke in course.gd.
##
## Team-Modus der Partie (team_match_variant): Reihum stellt ein Team die Sniper, die anderen Teams laufen, bis jedes gleich oft
## beide Rollen hatte. Fürs Team zählt der Durchschnitt je Runner in seinen Läufen plus die Punkte seiner Sniper, siehe _score_teams.
##
## Zeitfenster für die Runner: Repetieren nach jedem Schuss, Patronen einzeln nachladen,
## sichtbarer Laser vor jedem Schuss (nur begrenzt am Stück), Rauchwolken, fahrende Deckung,
## Dash. Sniper und Runner im Ziel haben dasselbe Gewehr (Kar98k, minigames/shared/).
## Ausgeschiedene Runner schauen zu und werfen Rauch.
##
## Server: Rollen, Schüsse, Munition, Treffer, Dash, Zieleinlauf, Punkte. Die Bewegung ist wie
##         in allen Spielen client-autoritativ, wird aber auf Tempo und Wände geprüft.
## Clients: steuern ihre Figur und melden Wünsche (zielen, schießen, nachladen, Dash, Rauch).

const Rules := preload("res://minigames/runner_sniper/rules.gd")
const Course := preload("res://minigames/runner_sniper/course.gd")
const Horizon := preload("res://minigames/runner_sniper/horizont.gd")
const Teams := preload("res://core/teams.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const Kar98k := preload("res://minigames/shared/kar98k.gd")
const Kar98kView := preload("res://minigames/shared/kar98k_view.gd")
const SmokeCloud := preload("res://minigames/runner_sniper/smoke_cloud.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Targets := preload("res://minigames/runner_sniper/zielscheiben.gd")
const ScopeOverlay := preload("res://minigames/scharfschuetzen/scope_overlay.gd")

const FOV_NORMAL := 75.0
const FOV_SCOPE := 18.0
const EYE_HEIGHT := 1.6
const EYE_HEIGHT_CROUCH := 1.15
const MOUSE_SENSITIVITY := 0.0025
const SCOPED_SENSITIVITY := 0.3
const SCOPED_SPEED := 0.45
const HITBOX_LAYER := 4
const NET_INTERVAL := 0.05
## Höchstes Tempo der beweglichen Teile, wenn sie ihre Uhr nachholen (1 = normal)
const COURSE_CATCH_UP := 2.0

## Blendlicht: Leuchtstärke der Scheinwerfer, Winkel (rad) zur Rohbau-Mitte, ab dem es blendet,
## und größte Deckkraft (der Sniper sieht noch etwas, aber schlecht)
const GLARE_LAMP := 8.0
const GLARE_ANGLE := 0.2
const GLARE_MAX := 0.9
const LAMP_IDLE := Color(1.2, 1.1, 0.7)
const LAMP_AIM := Color(4.0, 0.3, 0.2)
const LAMP_RELOAD := Color(0.3, 3.0, 0.5)

## Führung für Neulinge: gemerkt, sobald man das erste Mal im Ziel war bzw. die erste Zielscheibe getroffen hat
const GOAL_KEY := "runner_sniper_ziel"
const RIFLE_KEY := "runner_sniper_gewehr"
const GOAL_COLOR := Color(0.55, 1.0, 0.6)
const RUN_HINT_TIME := 12.0

enum State { WAITING, PREP, FIGHT, END, DONE }
enum Section { START, MARKET, YARD, SITE, GOAL }

@onready var _avatars: AvatarSync = $Avatars
@onready var _map_root: Node3D = $Map
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _course := Course.new()
var _state := State.WAITING
var _round := 0
var _elapsed := 0.0 # seit Beginn des Durchgangs
var _course_time := 0.0 # Uhr der beweglichen Teile, siehe _move_course
var _time_left := 0.0
var _snipers: Array[int] = [] # Sniper dieses Durchgangs
var _runners: Array[int] = [] # Runner dieses Durchgangs
var _alive: Array[int] = []
var _progress: Dictionary = {} # Runner -> Section
var _points: Dictionary = {}
var _team_scores: Array = [] # Team-Modus: Punkte je Team aus den fertigen Durchgängen
## Bewaffnete (Sniper und Runner im Ziel) -> Zustand des Gewehrs, siehe _new_gun()
var _guns: Dictionary = {}
var _smokes: Array = [] # [Position, Ende (_elapsed)]
var _ghost_smoke_in := 0.0

# Darstellung je Figur
var _hitboxes: Dictionary = {}
var _rifles: Dictionary = {}
var _lasers: Dictionary = {}
var _lamps: Dictionary = {} # Figur -> [MeshInstance3D, Material]

# Lokal
var _fp_camera: Camera3D
var _tp_camera: ThirdPersonCamera
var _yaw := 0.0
var _pitch := 0.0
var _eye := EYE_HEIGHT
var _fp_flinch := 0.0 # Ruck der Ego-Kamera, wenn die Weste einen Treffer abfängt
var _viewmodel: Kar98kView
var _scoped := false
var _aim_retry := 0.0
var _aim_net := 0.0
var _dash_wait := 0.0
var _dash_left := 0.0
var _dash_dir := Vector3.ZERO
var _spectate_index := 0
var _spectated := -1
var _scope: Control
## Blendlicht: Ein bewaffneter Runner im Rohbau blendet den Sniper, der durchs Zielfernrohr auf
## den Rohbau schaut (nur Optik, siehe _update_glare)
var _glare: ColorRect
var _crosshair: Label
var _clock_widget: HudKit.Clock
var _heads: HudKit.Heads
var _track: Track
var _rounds: Cartridges
var _alert_label: Label
var _center_label: Label
var _ammo_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _feed: VBoxContainer
var _bar: ProgressBar

# Führung für Neulinge (nur Anzeige, nur auf dem eigenen Rechner)
var _help: CanvasLayer
var _new_runner := false # war noch nie im Ziel
var _new_sniper := false # hat noch nie eine Zielscheibe getroffen
var _goal_mark: Node3D
var _targets: Targets # Schießstand, nur vor dem Durchgang

# Nur Server
var _timer := 0.0
var _sniper_turns: Dictionary = {} # Spieler -> wie oft schon Sniper
var _hits: Array[int] = [] # getroffene Runner
var _team_log: Array = [] # Team-Modus: je Team [Punkte je Runner der Läufe, Punkte der Sniper-Durchgänge]
var _points_before: Dictionary = {} # Punkte zu Beginn des Durchgangs
var _sniper_hit_bonus: Array[int] = []
var _move: Dictionary = {} # Spieler -> { pos, budget, warned }
var _dash_ready: Dictionary = {} # Runner -> Zeitpunkt (_elapsed)
var _ghost_smoke_ready := 0.0
var _smoke_timer := 0.0
var _pending_shots: Array = []
var _clock_timer := 0.0
var _relay_timer := 0.0
var _free_run := false
var _duel := false

# Nur Testbots
var _bot_route: Array[Vector3] = []
var _bot_step := 0
var _bot_wait := 0.0
var _bot_aim := false
var _bot_delay := 0.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_course.build(_map_root)
	if not NetworkManager.is_dedicated_server():
		var horizon := Horizon.new()
		_map_root.add_child(horizon)
		horizon.build(Course.TOWER)
	SmokeCloud.make_material(true)
	for team in teams:
		_team_log.append([[], []])
		_team_scores.append(0.0)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		_points[p_players[i]] = 0
		positions.append(Course.runner_spawn(i))
		facings.append(-PI / 2.0)
	_avatars.spawn(p_players, positions, facings)
	_avatars.use_rewind("runner_sniper") # Treffer zählen dort, wo der Schütze die anderen sieht
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		avatar.can_crouch = true
		avatar.collision_mask = 1 | Course.FENCE_LAYER if avatar.is_local else 0
		_add_hitbox(id, avatar)
		_add_rifle(id, avatar)
		if not NetworkManager.is_dedicated_server():
			_add_laser(id)
			_add_lamp(id, avatar)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	_help = GameHelp.make(self, "runner_sniper")
	PadPlay.make(self)
	if own and not own.bot:
		_new_runner = GameHelp.is_new(GOAL_KEY)
		_new_sniper = GameHelp.is_new(RIFLE_KEY)
	if not NetworkManager.is_dedicated_server():
		_goal_mark = Node3D.new()
		_map_root.add_child(_goal_mark)
		_goal_mark.position = Course.GOAL
		_fp_camera = Camera3D.new()
		_fp_camera.far = 300.0
		add_child(_fp_camera)
		_viewmodel = Kar98kView.new()
		_fp_camera.add_child(_viewmodel)
		_viewmodel.setup(NetworkManager.get_player_color(local_id()), _effects)
		_tp_camera = ThirdPersonCamera.new()
		_tp_camera.distance = 6.0
		_tp_camera.pitch = -0.3
		_tp_camera.yaw = -PI / 2.0
		add_child(_tp_camera)
		_tp_camera.target = own if own else _avatars.get_avatar(p_players[0])
		_tp_camera.snap_to_target()
		_build_hud()


func start() -> void:
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _state == State.FIGHT:
		_check_round()
	elif _state == State.PREP and not _both_sides():
		# Noch nichts passiert: denselben Durchgang neu auslosen (oder Schluss, wenn nur einer übrig ist)
		_round -= 1
		for other in _snipers:
			_sniper_turns[other] = int(_sniper_turns.get(other, 1)) - 1
		_start_round()


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
		_ghost_smoke_in = maxf(0.0, _ghost_smoke_in - delta)
	if _state == State.FIGHT or _state == State.PREP:
		for id: int in _guns:
			_tick_gun(id, _guns[id], delta)
	if _fp_camera:
		_local_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING \
			and _state not in [State.WAITING, State.DONE]:
		_server_tick(delta)


func _physics_process(delta: float) -> void:
	# Die Uhr läuft im Physikschritt, nicht je Bild: Sonst stehen die Plattformen bei wenigen Bildern
	# mehrere Schritte still, rücken dann auf einmal weiter und schleudern Springende davon.
	if _state == State.FIGHT:
		_elapsed += delta
	_move_course(delta)
	_update_hitbox_heights()
	_apply_dash(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		if _state == State.FIGHT:
			_check_movement(delta)
			_check_progress()
		# Schüsse im Physik-Schritt auswerten (nur dort darf der Raum abgefragt werden)
		for shot: Array in _pending_shots:
			_server_shot(shot[0], shot[1], shot[2], shot[3], shot[4])
		_pending_shots.clear()
	if _fp_camera:
		_bot_sniper(delta)
		_update_lasers(delta)


## Bewegliche Teile weiterdrehen. Ihre Uhr folgt _elapsed; stellt der Server _elapsed (_rpc_clock),
## holt sie das mit höchstens COURSE_CATCH_UP-fachem Tempo ein (bzw. wartet), statt zu springen.
func _move_course(delta: float) -> void:
	_course_time += clampf(_elapsed - _course_time, 0.0, delta * COURSE_CATCH_UP)
	_course.update(_course_time)


# --- Gewehr (läuft überall gleich mit; der Server entscheidet) ------------------------

## runner: Gewehr eines Runners im Ziel (gleiches Gewehr, aber der Laser
## überhitzt nie). vest: Schutzweste noch heil, fängt einen Treffer ab.
## bolt: Kammer und Magazin (BoltAction). Maßgeblich ist der Server; der Spieler rechnet sein
## eigenes Gewehr voraus. ammo, reload (Sekunden bis fertig geladen) und cooldown (Sekunden bis
## schussbereit) kommen aus bolt und gehen per _rpc_gun an alle.
func _new_gun(runner := false) -> Dictionary:
	var bolt := BoltAction.new()
	bolt.collect_events = false
	return { "runner": runner, "vest": runner, "bolt": bolt, "ammo": BoltAction.MAG_SIZE, "reload": 0.0, "cooldown": 0.0,
			"debt": 0.0, "aiming": false, "aim_time": 0.0, "heat": 0.0, "locked": false,
			"yaw": 0.0, "pitch": 0.0, "view_yaw": 0.0, "view_pitch": 0.0 }


func _tick_gun(id: int, gun: Dictionary, delta: float) -> void:
	var bolt: BoltAction = gun["bolt"]
	if is_server() or id == local_id():
		# Ereignisse (Klang, Hülsen) nur für die eigene Ego-Ansicht
		bolt.collect_events = id == local_id() and _fp_camera != null
		var was_loading: bool = gun["reload"] > 0.0
		# Per Spielraum vorgezogenes Repetieren wird nachgeholt (Server, siehe _server_shot)
		var used := minf(gun["debt"], delta)
		gun["debt"] -= used
		bolt.tick(delta - used)
		_read_bolt(gun)
		if is_server() and was_loading != (gun["reload"] > 0.0):
			_send_gun(id) # Laden begonnen oder fertig: alle sollen es sehen
	else:
		gun["cooldown"] = maxf(0.0, gun["cooldown"] - delta)
		gun["reload"] = maxf(0.0, gun["reload"] - delta)
	if gun["reload"] > 0.0:
		gun["aiming"] = false
	if gun["aiming"]:
		gun["aim_time"] += delta
		if not gun["runner"]:
			gun["heat"] += delta
		if gun["heat"] >= Rules.AIM_MAX:
			gun["aiming"] = false
			gun["locked"] = true
	else:
		gun["aim_time"] = 0.0
		gun["heat"] = maxf(0.0, gun["heat"] - delta * 2.0)
		if gun["heat"] <= Rules.AIM_MAX - Rules.AIM_REST * 2.0:
			gun["locked"] = false


func _can_aim(id: int) -> bool:
	if _state != State.FIGHT or not _alive.has(id) or not _guns.has(id):
		return false
	var gun: Dictionary = _guns[id]
	return gun["reload"] <= 0.0 and not gun["locked"]


func _read_bolt(gun: Dictionary) -> void:
	var bolt: BoltAction = gun["bolt"]
	gun["ammo"] = bolt.rounds()
	gun["reload"] = bolt.reload_left()
	gun["cooldown"] = bolt.ready_in()


func _aim_dir(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD


# --- Durchgänge --------------------------------------------------------------------

func _round_count() -> int:
	return Rules.team_rounds(_team_sizes()) if is_team_mode() else Rules.ROUNDS


## Team-Modus: So viele Sniper stellt ein Team höchstens.
func _team_snipers() -> int:
	return Rules.team_snipers(_team_sizes())


func _team_sizes() -> Array:
	return teams.map(func(team: Array) -> int: return team.size())


func _round_time() -> float:
	return Rules.TEAM_ROUND_TIME if is_team_mode() and _round_count() > Rules.ROUNDS else Rules.ROUND_TIME


# --- Server: Ablauf ----------------------------------------------------------------

func _present() -> Array[int]:
	var result: Array[int] = []
	for id in players:
		if NetworkManager.players.has(id) and _avatars.get_avatar(id):
			result.append(id)
	return result


## Sind im laufenden Durchgang noch Sniper und Runner da?
func _both_sides() -> bool:
	var here := _present()
	return _snipers.any(func(id: int) -> bool: return here.has(id)) \
			and _runners.any(func(id: int) -> bool: return here.has(id))


func _start_round() -> void:
	var present := _present()
	if present.size() < 2:
		_finish_game()
		return
	_round += 1
	if is_team_mode():
		# Ein Team, das ganz gegangen ist, überspringen; ohne zweites Team oder nach dem letzten Durchgang ist Schluss
		while _round <= _round_count() and not present.any(func(id: int) -> bool: return get_team_of(id) == _sniper_team()):
			_round += 1
		if is_last_party() or _round > _round_count():
			_finish_game()
			return
	_points_before = _points.duplicate()
	# Sniper auslosen: niemand zweimal, solange andere noch nicht dran waren. Reichen die Neuen nicht (5 Spieler, dritter
	# Durchgang), stellt sich noch einmal jemand dazu: Es sind immer so viele, wie zur Spielerzahl gehören
	var order: Array[int] = present.duplicate()
	var most: int = Rules.SNIPERS[clampi(present.size(), 0, Rules.SNIPERS.size() - 1)]
	if is_team_mode():
		order = present.filter(func(id: int) -> bool: return get_team_of(id) == _sniper_team())
		most = _team_snipers()
	order.shuffle()
	order.sort_custom(func(a: int, b: int) -> bool:
		return int(_sniper_turns.get(a, 0)) < int(_sniper_turns.get(b, 0)))
	var snipers: Array[int] = []
	for id: int in order.slice(0, most):
		snipers.append(id)
		_sniper_turns[id] = int(_sniper_turns.get(id, 0)) + 1
	# Im Team-Modus setzt aus, wer im Sniper-Team keinen Platz auf dem Turm hat
	var runners := present.filter(func(id: int) -> bool: return not (order if is_team_mode() else snipers).has(id))
	runners.shuffle()
	var spawn := {}
	for i in snipers.size():
		spawn[snipers[i]] = [Course.sniper_spawn(i, snipers.size()), PI]
	for i in runners.size():
		spawn[runners[i]] = [Course.runner_spawn(i), -PI / 2.0]
	_hits.clear()
	_sniper_hit_bonus.clear()
	_dash_ready.clear()
	_pending_shots.clear()
	_move.clear()
	for id: int in spawn:
		_move[id] = { "pos": spawn[id][0], "budget": Rules.MOVE_BUDGET, "warned": 0.0 }
	_ghost_smoke_ready = 0.0
	_smoke_timer = Rules.SMOKE_FIRST
	_free_run = false
	_duel = false
	_timer = Rules.PREP_TIME
	NetworkManager.log_info("Sniper vs Runner: Durchgang %d – Sniper: %s" % [_round,
			", ".join(snipers.map(func(id: int) -> String: return get_player_name(id)))])
	var data := { "round": _round, "snipers": snipers, "runners": runners, "spawn": spawn,
			"points": _points.duplicate(), "team_scores": _team_scores.duplicate() }
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


func _server_tick(delta: float) -> void:
	_timer -= delta
	if _state == State.FIGHT:
		_smoke_timer -= delta
		if _smoke_timer <= 0.0:
			_smoke_timer = randf_range(Rules.SMOKE_MIN_WAIT, Rules.SMOKE_MAX_WAIT)
			_make_smoke(Vector3(randf_range(-66.0, 58.0), 0, [5.0, 12.0].pick_random()), false)
		_clock_timer -= delta
		if _clock_timer <= 0.0:
			_clock_timer = 0.5
			rpc_clients(&"_rpc_clock", _elapsed, _timer)
		_relay_timer -= delta
		if _relay_timer <= 0.0:
			_relay_timer = NET_INTERVAL
			var aims := {}
			for id: int in _guns:
				if _guns[id]["aiming"]:
					aims[id] = [_guns[id]["yaw"], _guns[id]["pitch"]]
			if not aims.is_empty():
				rpc_clients(&"_rpc_aims", aims)
	if _timer > 0.0:
		return
	match _state:
		State.PREP:
			_timer = _round_time()
			_on_fight()
			rpc_clients(&"_rpc_fight")
		State.FIGHT:
			_end_round()
		State.END:
			if _round >= _round_count():
				_finish_game()
			else:
				_start_round()


func _limit_time(seconds: float) -> void:
	_timer = minf(_timer, seconds)
	_time_left = _timer
	_clock_timer = 0.0


func _check_round() -> void:
	var runners := _runners.filter(func(id: int) -> bool: return _alive.has(id))
	var snipers := _snipers.filter(func(id: int) -> bool: return _alive.has(id))
	var all_armed: bool = runners.all(func(id: int) -> bool: return _progress.get(id, 0) == Section.GOAL)
	if runners.is_empty() or (snipers.is_empty() and all_armed) or is_last_party():
		_limit_time(1.2) # kurz nachwirken lassen
	elif snipers.is_empty() and not _free_run:
		_free_run = true
		_limit_time(Rules.FREE_RUN_TIME)
		_notice(Loc.msg("Freie Bahn! Lauft!"))
	elif all_armed and not _free_run and not _duel:
		_duel = true
		_limit_time(Rules.DUEL_TIME)
		_notice(Loc.msg("Duell!"))


func _notice(text: Variant) -> void:
	_on_notice(text)
	rpc_clients(&"_rpc_notice", text)


func _add_points(id: int, amount: int) -> void:
	_points[id] = int(_points.get(id, 0)) + amount


func _end_round() -> void:
	var stopped := float(_hits.size())
	for id in _runners:
		if _alive.has(id) and _progress.get(id, 0) != Section.GOAL:
			stopped += Rules.STALLED_VALUE
	var sniper_points := 0
	if not _runners.is_empty():
		sniper_points = roundi(Rules.POINTS_SNIPER_MAX * stopped / _runners.size())
	for id in _snipers:
		_add_points(id, sniper_points)
	if is_team_mode():
		_score_teams(sniper_points)
	var names := _hits.map(func(id: int) -> String: return get_player_name(id))
	NetworkManager.log_info("Sniper vs Runner: Durchgang %d – getroffen: %s, Sniper +%d" % [_round, ", ".join(names), sniper_points])
	_timer = Rules.END_TIME
	var text := Loc.msg("%d von %d Runnern erwischt · Sniper +%d", [_hits.size(), _runners.size(), sniper_points])
	_on_round_end(text, _points.duplicate(), _team_scores)
	rpc_clients(&"_rpc_round_end", text, _points.duplicate(), _team_scores)


## Team, das in diesem Durchgang die Sniper stellt.
func _sniper_team() -> int:
	return (_round - 1) % teams.size()


## Punkte je Team: im Schnitt je Lauf und Runner plus im Schnitt je Durchgang als Sniper (beides höchstens 6). So zählt weder, wie
## viele laufen, noch, ob es zwei, drei oder vier Teams sind.
func _score_teams(sniper_points: int) -> void:
	_team_log[_sniper_team()][1].append(float(sniper_points))
	for team in teams.size():
		var ran := _runners.filter(func(id: int) -> bool: return get_team_of(id) == team)
		if not ran.is_empty():
			_team_log[team][0].append(ran.reduce(func(sum: float, id: int) -> float: return sum + int(_points[id]) - int(_points_before.get(id, 0)), 0.0) / ran.size())
	_team_scores = _team_log.map(func(roles: Array) -> float: return _mean(roles[0]) + _mean(roles[1]))


static func _mean(values: Array) -> float:
	return values.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / maxi(1, values.size())


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking := make_team_ranking(_team_scores) if is_team_mode() else make_ranking(_points)
	var best: Array = []
	for group: Array in ranking: # bester Platz mit noch anwesenden Spielern
		best = group.filter(func(id: int) -> bool: return NetworkManager.players.has(id))
		if not best.is_empty():
			break
	var text := winner_message(winner_labels(best))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


# --- Server: Bewegung, Fortschritt ---------------------------------------------------

## Letzte gemeldete Position (ohne die Verzögerung der Darstellung).
func _reported(id: int) -> Array:
	var latest: Array = _avatars._latest.get(id, [])
	if id == local_id() and _avatars.local_avatar:
		return [_avatars.local_avatar.global_position, 0.0, _avatars.local_avatar.character.anim]
	return latest


## Vom Server akzeptierte Position (Grundlage für Ziel, Punkte und Schüsse).
func _trusted(id: int) -> Vector3:
	return _move[id]["pos"] if _move.has(id) else Vector3.ZERO


## Tempo, Grenzen und Wände prüfen. Unplausibles zählt nicht, und der Client wird auf die
## letzte akzeptierte Stelle zurückgesetzt.
func _check_movement(delta: float) -> void:
	for id in _alive:
		var latest := _reported(id)
		if not _move.has(id) or latest.is_empty():
			continue
		var m: Dictionary = _move[id]
		m["budget"] = minf(maxf(Rules.MOVE_BUDGET, m["budget"]), m["budget"] + PlayerAvatar.SPEED * Rules.MOVE_TOLERANCE * delta)
		m["warned"] = maxf(0.0, m["warned"] - delta)
		var pos: Vector3 = latest[0]
		var from: Vector3 = m["pos"]
		if pos.is_equal_approx(from):
			continue
		var distance := Vector2(pos.x - from.x, pos.z - from.z).length()
		if pos.is_finite() and distance <= m["budget"] and _allowed_place(id, pos) and _free_way(from, pos):
			m["budget"] -= distance
			m["pos"] = pos
		elif m["warned"] <= 0.0:
			m["warned"] = 0.4
			if id == local_id():
				_on_correct(from)
			elif NetworkManager.is_peer_connected(id):
				_rpc_correct.rpc_id(id, from)


func _allowed_place(id: int, pos: Vector3) -> bool:
	if _snipers.has(id):
		return Course.on_tower(pos)
	return Course.FIELD.has_point(Vector2(pos.x, pos.z)) and pos.y > -1.0 and pos.y < Course.MAX_HEIGHT


func _free_way(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, 1)
	query.exclude = _course.mover_rids # stehen beim Spieler wegen der Laufzeit etwas anders
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _check_progress() -> void:
	var goal_reached := false
	for id in _runners:
		if not _alive.has(id) or not _move.has(id):
			continue
		var pos := _trusted(id)
		var section: int = _progress.get(id, Section.START)
		var reached := section
		if section == Section.START and pos.x > Course.MARKET_END_X:
			reached = Section.MARKET
		elif section == Section.MARKET and pos.x > Course.YARD_END_X:
			reached = Section.YARD
		elif section == Section.YARD and pos.x > Course.SITE_END_X:
			reached = Section.SITE
		elif section == Section.SITE and Course.in_goal(pos):
			reached = Section.GOAL
		if reached == section:
			continue
		_add_points(id, Rules.POINTS_SECTION)
		goal_reached = goal_reached or reached == Section.GOAL
		_on_progress(id, reached, _points.duplicate())
		rpc_clients(&"_rpc_progress", id, reached, _points.duplicate())
	if goal_reached:
		_check_round()


# --- Server: Wünsche der Clients -------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_aim(on: bool, yaw: float, pitch: float) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _guns.has(id) or not is_finite(yaw) or not is_finite(pitch):
		return
	var gun: Dictionary = _guns[id]
	var allowed := on and _can_aim(id)
	if allowed and not gun["aiming"]:
		gun["aim_time"] = 0.0
	gun["aiming"] = allowed
	gun["yaw"] = yaw
	gun["pitch"] = pitch
	rpc_clients(&"_rpc_aim_state", id, allowed, on and not allowed)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_aim_dir(yaw: float, pitch: float) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _guns.has(id) and is_finite(yaw) and is_finite(pitch):
		_guns[id]["yaw"] = yaw
		_guns[id]["pitch"] = pitch


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot(origin: Vector3, dir: Vector3, claims: Array) -> void:
	if is_server() and _pending_shots.size() < 32:
		# Zielen jetzt merken: Beim Quickscope kommt das Loslassen oft noch vor der Auswertung an
		var id := get_sender_id()
		var aiming: bool = _guns.has(id) and _guns[id]["aiming"]
		_pending_shots.append([id, origin, dir, aiming, claims])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_reload() -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _state == State.FIGHT and _alive.has(id) and _guns.has(id) \
			and (_guns[id]["bolt"] as BoltAction).start_reload():
		_send_gun(id)


## Laden abbrechen (Spieler schießt oder zielt): Kammer schließt, sobald eine Patrone im Magazin ist.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_reload_stop() -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _guns.has(id) and (_guns[id]["bolt"] as BoltAction).stop_loading():
		_send_gun(id)


func _send_gun(id: int) -> void:
	var gun: Dictionary = _guns[id]
	_read_bolt(gun)
	rpc_clients(&"_rpc_gun", id, gun["ammo"], gun["reload"], gun["cooldown"])


## Eigener Rechner: Was ein Schuss von id trifft, so wie es hier zu sehen ist (leer: nichts).
func _shot_ray(id: int, origin: Vector3, dir: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * Rules.SHOT_RANGE, 1 | HITBOX_LAYER)
	var excluded: Array[RID] = []
	for mate in _side_of(id):
		if _hitboxes.has(mate):
			excluded.append((_hitboxes[mate] as StaticBody3D).get_rid())
	query.exclude = excluded
	return get_world_3d().direct_space_state.intersect_ray(query)


## Die eigene Seite hält keine Schüsse auf.
func _side_of(id: int) -> Array[int]:
	return _snipers if _snipers.has(id) else _runners


## aiming: hat der Schütze gezielt, als der Schuss beim Server ankam? claims: wo er die anderen sah (AvatarSync.view_claims)
func _server_shot(id: int, origin: Vector3, dir: Vector3, aiming: bool, claims: Array = []) -> void:
	if not _guns.has(id):
		return
	var gun: Dictionary = _guns[id]
	var bolt: BoltAction = gun["bolt"]
	var wait := bolt.ready_in()
	var ok: bool = _state == State.FIGHT and _alive.has(id) \
			and aiming and not bolt.is_loading() and wait <= Rules.TIME_GRACE \
			and origin.is_finite() and dir.is_finite() and dir.length() > 0.1
	if ok:
		dir = dir.normalized()
		ok = dir.angle_to(_aim_dir(gun["yaw"], gun["pitch"])) <= Rules.AIM_TOLERANCE
	if ok:
		# Was per Spielraum zu früh kam, wird nachgeholt: im Schnitt bleibt es beim Repetieren
		bolt.tick(wait)
		gun["debt"] += wait
		ok = bolt.fire()
	if not ok:
		_send_gun(id) # abgelehnt: Anzeige des Clients richtigstellen
		return
	var crouched := String(_reported(id)[2]).begins_with("crouch")
	var eye := _trusted(id) + Vector3.UP * (EYE_HEIGHT_CROUCH if crouched else EYE_HEIGHT)
	if origin.distance_to(eye) > 0.8:
		origin = eye # unplausibler Startpunkt
	var end := origin + dir * Rules.SHOT_RANGE
	var hit := _avatars.cast_shot(id, origin, end, claims, _hitboxes, _hitbox_size, _side_of(id))
	var victim := -1
	if not hit.is_empty():
		end = hit["position"]
		if _alive.has(hit["id"]):
			victim = hit["id"]
	_on_shot(id, origin, end)
	rpc_clients(&"_rpc_shot", id, origin, end)
	_send_gun(id)
	if victim < 0:
		return
	if _guns.has(victim) and _guns[victim]["vest"]:
		_on_vest_hit(victim, id)
		rpc_clients(&"_rpc_vest_hit", victim, id)
		return
	if _runners.has(victim):
		_hits.append(victim)
	elif not _sniper_hit_bonus.has(id):
		_sniper_hit_bonus.append(id)
		_add_points(id, Rules.POINTS_SNIPER_HIT)
	NetworkManager.log_info("Sniper vs Runner: %s erwischt %s" % [get_player_name(id), get_player_name(victim)])
	_on_killed(victim, id, _points.duplicate())
	rpc_clients(&"_rpc_killed", victim, id, _points.duplicate())
	_check_round()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_dash() -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _state != State.FIGHT or not _alive.has(id) or not _runners.has(id) or _guns.has(id) \
			or _elapsed < float(_dash_ready.get(id, 0.0)) - Rules.TIME_GRACE:
		return
	_dash_ready[id] = maxf(_elapsed, float(_dash_ready.get(id, 0.0))) + Rules.DASH_COOLDOWN
	if _move.has(id):
		_move[id]["budget"] += Rules.DASH_BUDGET
	_on_dash(id)
	rpc_clients(&"_rpc_dashed", id)


## Ausgeschiedener Runner wirft Rauch vor einen noch laufenden Runner.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_throw_smoke(target: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _state != State.FIGHT or not _runners.has(id) or _alive.has(id) or not _alive.has(target) \
			or not _runners.has(target) or _guns.has(target) or _elapsed < _ghost_smoke_ready:
		return
	_ghost_smoke_ready = _elapsed + Rules.GHOST_SMOKE_COOLDOWN
	_make_smoke(_trusted(target) + Vector3(3, 0, 0), true)


func _make_smoke(pos: Vector3, by_ghost: bool) -> void:
	pos = Vector3(clampf(pos.x, Course.FIELD.position.x, 62.0), 0, clampf(pos.z, 2.0, 19.0))
	_on_smoke(pos, by_ghost)
	rpc_clients(&"_rpc_smoke", pos, by_ghost)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_clock(elapsed: float, time_left: float) -> void:
	if _state == State.FIGHT:
		if absf(elapsed - _elapsed) > 0.15:
			_elapsed = elapsed
		_time_left = time_left


@rpc("authority", "call_remote", "reliable")
func _rpc_aim_state(id: int, on: bool, denied: bool) -> void:
	if not _guns.has(id):
		return
	if id == local_id():
		# Eigenes Zielen läuft lokal voraus; nur eine Ablehnung zählt (nicht die
		# Antwort auf ein Loslassen, sonst bricht schnelles Neu-Anvisieren ab)
		if denied and _guns[id]["aiming"]:
			_guns[id]["aiming"] = false
			_aim_retry = 0.2
		return
	_guns[id]["aiming"] = on


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_aims(aims: Dictionary) -> void:
	for id: int in aims:
		if _guns.has(id) and id != local_id():
			_guns[id]["yaw"] = aims[id][0]
			_guns[id]["pitch"] = aims[id][1]


@rpc("authority", "call_remote", "reliable")
func _rpc_gun(id: int, ammo: int, reload: float, cooldown: float) -> void:
	if not _guns.has(id):
		return
	if id == local_id():
		# Eigenes Gewehr läuft voraus; nur korrigieren, was die Vorhersage nicht weiß
		var bolt: BoltAction = _guns[id]["bolt"]
		if reload > 0.0 and not bolt.is_loading():
			bolt.start_reload()
		elif not bolt.is_busy() and bolt.rounds() != ammo:
			bolt.set_rounds(ammo)
		return
	_guns[id]["ammo"] = ammo
	_guns[id]["reload"] = reload
	_guns[id]["cooldown"] = cooldown


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(shooter: int, origin: Vector3, end: Vector3) -> void:
	_on_shot(shooter, origin, end)


@rpc("authority", "call_remote", "reliable")
func _rpc_killed(victim: int, killer: int, points: Dictionary) -> void:
	_on_killed(victim, killer, points)


@rpc("authority", "call_remote", "reliable")
func _rpc_vest_hit(victim: int, killer: int) -> void:
	_on_vest_hit(victim, killer)


@rpc("authority", "call_remote", "reliable")
func _rpc_progress(id: int, section: int, points: Dictionary) -> void:
	_on_progress(id, section, points)


@rpc("authority", "call_remote", "reliable")
func _rpc_dashed(id: int) -> void:
	_on_dash(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_smoke(pos: Vector3, by_ghost: bool) -> void:
	_on_smoke(pos, by_ghost)


@rpc("authority", "call_remote", "reliable")
func _rpc_correct(pos: Vector3) -> void:
	_on_correct(pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_notice(text: Variant) -> void:
	_on_notice(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(text: Variant, points: Dictionary, team_scores: Array) -> void:
	_on_round_end(text, points, team_scores)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_snipers.assign(data["snipers"])
	_runners.assign(data["runners"])
	_points = data["points"]
	_team_scores = data["team_scores"]
	_elapsed = 0.0
	_course_time = 0.0
	_time_left = _round_time()
	_alive.clear()
	_progress.clear()
	_guns.clear()
	_smokes.clear()
	_dash_wait = 0.0
	_dash_left = 0.0
	_ghost_smoke_in = 0.0
	_scoped = false
	for node in _effects.get_children():
		node.queue_free()
	for id in _snipers:
		_guns[id] = _new_gun()
	var sniper_view := _snipers.has(local_id())
	var spawn: Dictionary = data["spawn"]
	for id: int in _avatars.avatars: # wer aussetzt, ist weder zu sehen noch zu treffen
		if not spawn.has(id):
			_avatars.get_avatar(id).visible = false
			_avatars.get_avatar(id).controls_enabled = false
			_set_hitbox(id, false)
			_set_armed(id, false)
	for id: int in spawn:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		_alive.append(id)
		_progress[id] = Section.START
		avatar.visible = true
		avatar.forced_anim = ""
		avatar.controls_enabled = false
		avatar.speed_factor = 1.0
		# Namen sieht der Sniper nicht (sie verrieten jeden hinter seiner Deckung)
		avatar.character.set_name_visible(not sniper_view)
		_set_hitbox(id, true)
		_set_armed(id, _snipers.has(id))
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			_yaw = spawn[id][1]
			_pitch = -0.1 if sniper_view else 0.0
			_tp_camera.yaw = spawn[id][1]
			_tp_camera.pitch = -0.3
			_bot_route = Course.route(randi() % 3)
			_bot_step = 0
			_bot_wait = randf_range(0.0, 2.0)
	if _center_label:
		if sniper_view:
			_center_label.text = tr("Durchgang %d / %d\nDu bist SNIPER – lass keinen durch!") % [_round, _round_count()]
		elif _runners.has(local_id()):
			_center_label.text = tr("Durchgang %d / %d\nDu bist RUNNER – ab ins Ziel!") % [_round, _round_count()]
		else:
			_center_label.text = tr("Durchgang %d / %d") % [_round, _round_count()]
			if is_participant():
				_center_label.text += "\n" + tr("Du setzt einmal aus")
		_alert_label.text = ""
		_update_scores()
	_close_range()
	if sniper_view and _new_sniper and _fp_camera:
		_targets = Targets.new()
		add_child(_targets)
		_targets.build((spawn[local_id()][0] as Vector3).x)


func _on_fight() -> void:
	_close_range()
	_state = State.FIGHT
	_elapsed = 0.0
	_course_time = 0.0
	_time_left = _round_time()
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	_flash("Los!", 1.0)


func _on_shot(shooter: int, origin: Vector3, end: Vector3) -> void:
	if _fp_camera == null:
		return
	if shooter == local_id():
		if is_server(): # Clients haben ihn schon beim Abdrücken gesehen (_try_shoot)
			_show_own_tracer(end)
		return
	if _rifles.has(shooter) and is_instance_valid(_rifles[shooter]):
		(_rifles[shooter] as Kar98k).play_cycle() # die anderen sieht man repetieren
	_spawn_tracer(origin, end)
	Sfx.play_at("kar98k_schuss", origin, 0.0, 25.0)


func _show_own_tracer(end: Vector3) -> void:
	_spawn_tracer(_fp_camera.global_transform * Vector3(0.2, -0.17, -0.95), end)


func _on_killed(victim: int, killer: int, points: Dictionary) -> void:
	_alive.erase(victim)
	_points = points
	_set_hitbox(victim, false)
	if _guns.has(victim):
		_guns[victim]["aiming"] = false
	_guns.erase(victim)
	var avatar := _avatars.get_avatar(victim)
	var round_now := _round
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		var shooter: PlayerAvatar = _avatars.get_avatar(killer)
		if DeathAnimation.play_avatar(avatar, false, shooter.global_position if shooter else Vector3.INF):
			avatar.visible = false # die Leiche liegt an seiner Stelle
		_after(0.8, func() -> void:
			if is_instance_valid(avatar) and _round == round_now and not _alive.has(victim):
				avatar.visible = false)
	if _feed == null:
		return
	Sfx.play("fund" if killer == local_id() else "runter", -4.0)
	_add_feed("%s  →  %s" % [get_player_name(killer), get_player_name(victim)])
	_update_scores()
	if victim == local_id():
		_flash(tr("Erwischt von %s!") % get_player_name(killer), 2.0)
	elif killer == local_id():
		_flash(tr("Treffer! %s ist raus.") % get_player_name(victim), 1.5)


## Die Schutzweste eines Runners im Ziel hat den Treffer abgefangen und ist jetzt hin.
func _on_vest_hit(victim: int, shooter: int) -> void:
	if _guns.has(victim):
		_guns[victim]["vest"] = false
	if _feed == null:
		return
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		Sfx.play_at("rempler", avatar.global_position, 0.0, 30.0)
	_add_feed(tr("Weste von %s hat gehalten") % get_player_name(victim))
	if victim == local_id():
		_flash("Weste kaputt! Der nächste Treffer sitzt.", 2.0)
		_fp_flinch = 1.0
	elif shooter == local_id():
		_flash("Weste getroffen – noch einmal!", 1.5)


func _on_progress(id: int, section: int, points: Dictionary) -> void:
	_progress[id] = section
	_points = points
	if section == Section.GOAL and id == local_id() and _new_runner:
		_new_runner = false
		GameHelp.mark_seen(GOAL_KEY)
	if section == Section.GOAL:
		_guns[id] = _new_gun(true)
		_set_armed(id, true)
		if id == local_id():
			_dash_left = 0.0
			# Blick durch die Scharten zum Turm
			_yaw = atan2(Course.GOAL.x - Course.TOWER.x, Course.GOAL.z - Course.TOWER.z)
			_pitch = 0.05
	if _feed == null:
		return
	_update_scores()
	if id == local_id():
		Sfx.play("ziel" if section == Section.GOAL else "checkpoint", -6.0)
		_flash(["", "Markt geschafft! +1", "Güterbahnhof geschafft! +1", "Baustelle geschafft! +1",
				"Im Ziel! Gewehr und Schutzweste: Hol dir den Sniper!"][section], 1.6)
	elif section == Section.GOAL:
		_add_feed(tr("%s ist im Ziel und hat ein Gewehr") % get_player_name(id))


func _on_dash(id: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null or _fp_camera == null:
		return
	Sfx.play_at("sprint", avatar.global_position, -4.0, 5.0)
	if avatar.is_local:
		_dash_wait = Rules.DASH_COOLDOWN
		_dash_left = Rules.DASH_TIME
		var dir := Vector3(avatar.velocity.x, 0, avatar.velocity.z)
		_dash_dir = dir.normalized() if dir.length() > 0.5 else Vector3(-sin(avatar.facing), 0, -cos(avatar.facing))
		_tp_camera.kick(0.0, 8.0)


## Vor dem Physikschritt der Figur (das Minispiel kommt im Baum vor ihr dran).
func _apply_dash(delta: float) -> void:
	_dash_wait = maxf(0.0, _dash_wait - delta)
	if _dash_left <= 0.0:
		return
	_dash_left -= delta
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id) and _state == State.FIGHT:
		own.velocity.x = _dash_dir.x * Rules.DASH_SPEED
		own.velocity.z = _dash_dir.z * Rules.DASH_SPEED


func _on_smoke(pos: Vector3, by_ghost: bool) -> void:
	_smokes.append([pos, _elapsed + Rules.SMOKE_DURATION])
	if by_ghost:
		_ghost_smoke_in = Rules.GHOST_SMOKE_COOLDOWN
	if _fp_camera == null:
		return
	var cloud := SmokeCloud.new(_snipers.has(local_id()))
	_effects.add_child(cloud)
	cloud.global_position = pos
	Sfx.play_at("zischen", pos, -4.0, 12.0)


func _on_correct(pos: Vector3) -> void:
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.teleport(pos, own.facing)
		_dash_left = 0.0


func _on_notice(text: Variant) -> void:
	_flash(Loc.render(text), 2.0)


func _on_round_end(text: Variant, points: Dictionary, team_scores: Array = []) -> void:
	_state = State.END
	_team_scores = team_scores
	_scoped = false
	_points = points
	for gun: Dictionary in _guns.values():
		gun["aiming"] = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	if _center_label:
		_center_label.text = Loc.render(text)
		_alert_label.text = ""
		_update_scores()


func _on_player_left(id: int) -> void:
	_alive.erase(id)
	_snipers.erase(id)
	_runners.erase(id)
	_hits.erase(id)
	_guns.erase(id)
	_move.erase(id)
	_avatars.remove(id)
	for dict: Dictionary in [_hitboxes, _rifles, _lamps]:
		dict.erase(id)
	if _lasers.has(id):
		_lasers[id].queue_free()
		_lasers.erase(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_scoped = false
	_close_range()
	_guns.clear()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = Loc.render(text)


# --- Lokal: Kamera, Eingabe ----------------------------------------------------------

func _own_alive() -> bool:
	return _avatars.local_avatar != null and _alive.has(_avatars.local_avatar.player_id)


## Eigene Figur hat ein Gewehr (Sniper oder Runner im Ziel) -> Ego-Perspektive.
func _own_gun() -> Dictionary:
	return _guns.get(local_id(), {}) if _own_alive() else {}


func _unhandled_input(event: InputEvent) -> void:
	if _fp_camera == null or (_avatars.local_avatar and _avatars.local_avatar.bot):
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured and not _own_gun().is_empty():
		var sens := MOUSE_SENSITIVITY * Settings.mouse("first_person") * (SCOPED_SENSITIVITY if _scoped else 1.0)
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.45, 1.45)
	elif event.is_action_pressed("primary") and captured:
		if _own_loading():
			_stop_reload()
		else:
			_try_shoot()
	elif event.is_action_pressed("aim") and captured and _own_loading():
		_stop_reload()
	elif not GameManager.local_menu_open:
		if event.is_action_pressed("dash"):
			_try_dash()
		elif event.is_action_pressed("reload") and not _own_gun().is_empty():
			if not is_server():
				(_own_gun()["bolt"] as BoltAction).start_reload() # Server bestätigt gleich
			rpc_server(&"_rpc_reload")
		elif event.is_action_pressed("jump"):
			_try_smoke()


func _own_loading() -> bool:
	var gun := _own_gun()
	return not gun.is_empty() and (gun["bolt"] as BoltAction).is_loading()


func _stop_reload() -> void:
	if not is_server():
		(_own_gun()["bolt"] as BoltAction).stop_loading()
	rpc_server(&"_rpc_reload_stop")


func _try_dash() -> void:
	if _state == State.FIGHT and _own_alive() and _runners.has(local_id()) and _own_gun().is_empty() \
			and _dash_wait <= 0.0:
		rpc_server(&"_rpc_dash")


func _try_smoke() -> void:
	if _state == State.FIGHT and _runners.has(local_id()) and not _own_alive() and _ghost_smoke_in <= 0.0 \
			and _alive.has(_spectated) and _runners.has(_spectated):
		rpc_server(&"_rpc_throw_smoke", _spectated)


func _try_shoot() -> void:
	var gun := _own_gun()
	_update_aim(gun, 0.0) # Zielen und Schießen im selben Bild gedrückt
	if _targets:
		_shoot_target(gun)
		return
	if gun.is_empty() or _state != State.FIGHT or not gun["aiming"] \
			or not (gun["bolt"] as BoltAction).can_fire():
		return
	if not is_server():
		# Sofort zeigen, der Server bestätigt gleich (Knall und Rückstoß: Kar98kView)
		(gun["bolt"] as BoltAction).fire()
		var origin := _fp_camera.global_position
		var dir := _aim_dir(_yaw, _pitch)
		_show_own_tracer(_shot_ray(local_id(), origin, dir).get("position", origin + dir * Rules.SHOT_RANGE))
	rpc_server(&"_rpc_shoot", _fp_camera.global_position, _aim_dir(_yaw, _pitch),
			_avatars.view_claims(_fp_camera.global_position, _aim_dir(_yaw, _pitch)))
	_pitch = clampf(_pitch + 0.03, -1.45, 1.45) # Rückstoß, bleibt (neu anvisieren)


func _local_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	var gun := _own_gun()
	var first_person := not gun.is_empty()
	if own:
		own.face_camera = first_person
		own.hide_model = first_person and _state != State.DONE
		own.camera_yaw = _yaw if first_person else _tp_camera.yaw
		own.speed_factor = SCOPED_SPEED if _scoped else (Course.MUD_SPEED if Course.in_mud(own.global_position) else 1.0)
	_update_aim(gun, delta)
	_update_cameras(first_person, delta)
	_update_hud()
	_update_guide()


func _update_aim(gun: Dictionary, delta: float) -> void:
	_aim_retry = maxf(0.0, _aim_retry - delta)
	if gun.is_empty():
		_scoped = false
		return
	var wanted := _bot_aim if _avatars.local_avatar.bot else \
			Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	wanted = wanted and (_can_aim(local_id()) or _targets != null) and _aim_retry <= 0.0
	if wanted != _scoped:
		_scoped = wanted
		if _scoped:
			Sfx.play("zoom", -12.0)
		if _state == State.FIGHT:
			gun["aiming"] = wanted
			rpc_server(&"_rpc_aim", wanted, _yaw, _pitch)
	gun["yaw"] = _yaw
	gun["pitch"] = _pitch
	_aim_net -= delta
	if _scoped and _aim_net <= 0.0 and not is_server() and _state == State.FIGHT:
		_aim_net = NET_INTERVAL
		rpc_server(&"_rpc_aim_dir", _yaw, _pitch)


# --- Lokal: Führung für Neulinge -------------------------------------------------------
# Runner sehen den Wegweiser „ZIEL“, bis sie einmal dort waren. Sniper schießen vor dem Durchgang auf Zielscheiben, bis sie eine
# getroffen haben. Beides kennt nur der eigene Rechner, und es kostet keine Zeit: Die Wartezeit vor dem Durchgang gibt es ohnehin.

func _update_guide() -> void:
	var running := _new_runner and _state in [State.PREP, State.FIGHT] and _own_alive() and _runners.has(local_id())
	if running and _state == State.FIGHT: # vorher steht dort noch die Ansage der Rolle
		_help.add_marker(_goal_mark, "ZIEL ▼", GOAL_COLOR, 6.5, true, 1.7) # loc
	elif _help.has_marker(_goal_mark):
		_help.remove_marker(_goal_mark)
	_center_label.visible = _targets == null or not _scoped # nichts vor dem Fernrohr
	if _targets:
		var middle: Node3D = _targets.left()[_targets.left().size() / 2] if _new_sniper else null
		if middle and not _scoped:
			_help.add_marker(middle, "▼", PartyTheme.GOLD, 2.6, false, 2.0)
		elif middle:
			_help.remove_marker(middle)
		_help.step(("{primary}: schießen!" if _scoped else "{aim} halten: zielen") if _new_sniper else "Genau so! Gleich kommen die Runner.") # loc
	elif running and _elapsed < RUN_HINT_TIME:
		_help.step("Lauf zum Ziel! Hinter einer Deckung trifft dich keiner.") # loc
	else:
		_help.step("")


## Schuss auf dem Schießstand: nur hier, der Server erfährt nichts davon.
func _shoot_target(gun: Dictionary) -> void:
	if not _scoped or not (gun["bolt"] as BoltAction).fire():
		return
	var origin := _fp_camera.global_position
	var dir := _aim_dir(_yaw, _pitch)
	var end: Vector3 = _shot_ray(local_id(), origin, dir).get("position", origin + dir * Rules.SHOT_RANGE)
	var board := _targets.hit(origin, dir, origin.distance_to(end) + 0.5)
	_show_own_tracer(board.global_position if board else end)
	_pitch = clampf(_pitch + 0.03, -1.45, 1.45)
	if board:
		_help.remove_marker(board)
		Sfx.play("richtig", -8.0)
		_help.float_text(_targets, "Treffer!", GOAL_COLOR, Targets.HEIGHT + 1.6) # loc
		_new_sniper = false
		GameHelp.mark_seen(RIFLE_KEY)


## Der Durchgang beginnt: Scheiben weg, das Gewehr wie frisch ausgegeben. Wer gerade zielt, meldet es jetzt dem Server.
func _close_range() -> void:
	if _targets == null:
		return
	_targets.queue_free()
	_targets = null
	_scoped = false
	if _guns.has(local_id()):
		_guns[local_id()] = _new_gun()


func _update_cameras(first_person: bool, delta: float) -> void:
	_viewmodel.visible = first_person and not _viewmodel.scoped_view()
	if first_person:
		var own := _avatars.local_avatar
		_eye = lerpf(_eye, EYE_HEIGHT_CROUCH if own.crouching else EYE_HEIGHT, 1.0 - exp(-14.0 * delta))
		_fp_camera.global_position = own.global_position + Vector3.UP * _eye
		_fp_camera.rotation = Vector3(_pitch, _yaw, 0)
		var gun := _own_gun()
		var speed := Vector2(own.velocity.x, own.velocity.z).length() if own.is_on_floor() else 0.0
		_viewmodel.update(delta, gun["bolt"], _scoped, speed, own.global_position.y)
		_fp_flinch = move_toward(_fp_flinch, 0.0, delta * 3.0)
		_fp_camera.rotation += Vector3(_viewmodel.camera_kick + _fp_flinch * 0.05, 0, _viewmodel.camera_roll + _fp_flinch * 0.12)
		_fp_camera.fov = lerpf(_fp_camera.fov, FOV_SCOPE if _viewmodel.scoped_view() else FOV_NORMAL, 1.0 - exp(-20.0 * delta))
		_fp_camera.make_current()
		return
	_tp_camera.camera.make_current()
	if _own_alive():
		_tp_camera.target = _avatars.local_avatar
		_spectated = -1
		return
	# Zuschauen: lebende Runner zuerst, dann Sniper; Q/E wechselt
	var candidates: Array[int] = []
	for id in _runners + _snipers:
		if _alive.has(id) and _avatars.get_avatar(id):
			candidates.append(id)
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	if candidates.is_empty():
		_spectated = -1
		return
	_spectated = candidates[posmod(_spectate_index, candidates.size())]
	_tp_camera.target = _avatars.get_avatar(_spectated)
	if _state == State.FIGHT:
		show_spectating(_spectated)


# --- Testbots --------------------------------------------------------------------------

func _bot_brain(pos: Vector3) -> Vector2:
	if _state != State.FIGHT or _snipers.has(local_id()):
		return Vector2.ZERO
	if not _own_gun().is_empty(): # im Ziel: an ein Fenster
		var slit := Course.goal_to_world(Vector3(Course.SLITS[local_id() % Course.SLITS.size()], 0, Course.GOAL_HALF.y - 0.75))
		var window := Vector2(slit.x - pos.x, slit.z - pos.z)
		return window.normalized() if window.length() > 0.5 else Vector2.ZERO
	if _bot_step >= _bot_route.size():
		return Vector2.ZERO
	_bot_wait -= get_physics_process_delta_time()
	if _bot_wait > 0.0:
		return Vector2.ZERO
	var target := _bot_route[_bot_step]
	var to := Vector2(target.x - pos.x, target.z - pos.z)
	var jumping := target.y > 0.3 # Plattform einer Sprungstrecke
	if Course.in_mud(pos): # danebengetreten: hinten an den Plattformen vorbei durch den Schlamm
		while _bot_step < _bot_route.size() - 1 and _bot_route[_bot_step].y > 0.3:
			_bot_step += 1
		return Vector2(0.6, clampf(20.7 - pos.z, -1.0, 1.0)).normalized()
	if to.length() < 0.6 and pos.y > target.y - 0.6:
		_bot_step += 1
		_bot_wait = randf_range(0.0, 1.6) if is_equal_approx(target.y, 0.05) else 0.0
		return to.normalized() if jumping else Vector2.ZERO
	# Springen: zur nächsten Plattform oder über eine Hürde, an der man hängt
	var own := _avatars.local_avatar
	if own.is_on_wall() or (jumping and to.length() < 4.2):
		own.bot_wants_jump = own.is_on_floor()
	if _dash_wait <= 0.0 and not jumping and to.length() > 4.0 and randf() < 0.05:
		_try_dash()
	return to.normalized()


## Bot mit Gewehr: zielt auf ein sichtbares Ziel und schießt, sobald er darf.
func _bot_sniper(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not own.bot:
		return
	var gun := _own_gun()
	_bot_aim = false
	if gun.is_empty() or _state != State.FIGHT:
		return
	var eye := own.global_position + Vector3.UP * EYE_HEIGHT
	for id: int in (_runners if _snipers.has(local_id()) else _snipers):
		var other := _avatars.get_avatar(id)
		if not _alive.has(id) or other == null:
			continue
		var goal := other.global_position + Vector3.UP * 1.3
		var query := PhysicsRayQueryParameters3D.create(eye, goal, 1)
		if _in_smoke(other.global_position) or not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		var to := goal - eye
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-12.0 * delta))
		_pitch = lerpf(_pitch, atan2(to.y, Vector2(to.x, to.z).length()), 1.0 - exp(-12.0 * delta))
		_bot_aim = true
		_bot_delay -= delta
		var aim_min := Rules.BOT_AIM_RUNNER if gun["runner"] else Rules.BOT_AIM_SNIPER
		if gun["aim_time"] >= aim_min and _bot_delay <= 0.0:
			_bot_delay = randf_range(0.1, 0.6)
			_try_shoot()
		return
	# Niemand zu sehen: Laser auf die letzte Stelle halten
	_bot_aim = gun["heat"] < Rules.AIM_MAX * 0.6


func _in_smoke(pos: Vector3) -> bool:
	for smoke: Array in _smokes:
		if _elapsed < smoke[1] and pos.distance_to(smoke[0]) < Rules.SMOKE_RADIUS:
			return true
	return false


# --- Darstellung -------------------------------------------------------------------------

## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


func _flash(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_after(seconds, func() -> void:
		if _center_label.text == text and _state == State.FIGHT:
			_center_label.text = "")


func _add_hitbox(id: int, avatar: PlayerAvatar) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = HITBOX_LAYER
	body.collision_mask = 0
	body.set_meta("player_id", id)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.9
	collision.shape = shape
	collision.position.y = 0.95
	body.add_child(collision)
	avatar.add_child(body)
	_hitboxes[id] = body


func _set_hitbox(id: int, active: bool) -> void:
	if _hitboxes.has(id):
		(_hitboxes[id] as StaticBody3D).collision_layer = HITBOX_LAYER if active else 0


## [Höhe, Radius] der Trefferzone
func _hitbox_size(_id: int, anim: String) -> Vector2:
	return Vector2(1.5 if anim.begins_with("crouch") else 1.9, 0.42)


func _update_hitbox_heights() -> void:
	for id: int in _hitboxes:
		var height := _hitbox_size(id, _avatars.get_avatar(id).character.anim).x
		var collision: CollisionShape3D = _hitboxes[id].get_child(0)
		(collision.shape as CapsuleShape3D).height = height
		collision.position.y = height / 2.0


func _add_rifle(id: int, avatar: PlayerAvatar) -> void:
	var rifle := Kar98k.new(false)
	rifle.position = Vector3(0.12, 1.18, -0.55)
	rifle.scale = Vector3.ONE * 1.15
	rifle.visible = false
	avatar.character.get_node("Model").add_child(rifle)
	_rifles[id] = rifle


func _set_armed(id: int, armed: bool) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar and _rifles.has(id):
		_rifles[id].visible = armed
		avatar.character.holds_item = armed


func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


## Laserstrahl (Quader der Länge 1 entlang -Z) und Leuchtpunkt am Ende.
func _add_laser(id: int) -> void:
	var root := Node3D.new()
	var mat := _glow_material(Color(4.0, 0.15, 0.1))
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 1.0)
	beam.mesh = box
	var dot := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	dot.mesh = sphere
	for part: MeshInstance3D in [beam, dot]:
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(part)
	root.visible = false
	add_child(root)
	_lasers[id] = root


## Lampe über einem Sniper: rot = zielt, grün = lädt nach.
func _add_lamp(id: int, avatar: PlayerAvatar) -> void:
	var lamp := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	lamp.mesh = sphere
	lamp.position.y = 2.75
	lamp.material_override = _glow_material(LAMP_IDLE)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.visible = false
	avatar.add_child(lamp)
	_lamps[id] = lamp


func _update_lasers(delta: float) -> void:
	for id: int in _lasers:
		var laser: Node3D = _lasers[id]
		var gun: Dictionary = _guns.get(id, {})
		var avatar := _avatars.get_avatar(id)
		if _lamps.has(id):
			var lamp: MeshInstance3D = _lamps[id]
			lamp.visible = _snipers.has(id) and _alive.has(id) and id != local_id()
			if lamp.visible and not gun.is_empty():
				(lamp.material_override as StandardMaterial3D).albedo_color = \
						LAMP_RELOAD if gun["reload"] > 0.0 else (LAMP_AIM if gun["aiming"] else LAMP_IDLE)
		if gun.is_empty() or not gun["aiming"] or avatar == null:
			laser.visible = false
			if not gun.is_empty():
				gun["view_yaw"] = gun["yaw"]
				gun["view_pitch"] = gun["pitch"]
			continue
		var k := 1.0 if id == local_id() else 1.0 - exp(-20.0 * delta)
		gun["view_yaw"] = lerp_angle(gun["view_yaw"], gun["yaw"], k)
		gun["view_pitch"] = lerpf(gun["view_pitch"], gun["pitch"], k)
		var crouched := avatar.character.anim.begins_with("crouch")
		var from := avatar.global_position + Vector3.UP * (EYE_HEIGHT_CROUCH if crouched else EYE_HEIGHT)
		var to := from + _aim_dir(gun["view_yaw"], gun["view_pitch"]) * Rules.SHOT_RANGE
		var query := PhysicsRayQueryParameters3D.create(from, to, 1 | HITBOX_LAYER)
		if _hitboxes.has(id):
			query.exclude = [(_hitboxes[id] as StaticBody3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			to = hit["position"]
		var length := from.distance_to(to)
		if length < 0.1:
			laser.visible = false
			continue
		laser.visible = true
		laser.global_position = from
		laser.rotation = Vector3(gun["view_pitch"], gun["view_yaw"], 0)
		var beam: MeshInstance3D = laser.get_child(0)
		var dot: MeshInstance3D = laser.get_child(1)
		beam.visible = id != local_id() # der eigene Strahl läge mitten im Bild
		dot.visible = id != local_id()
		beam.position.z = -length / 2.0
		beam.scale.z = length
		dot.position.z = -length + 0.05


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, length)
	tracer.mesh = mesh
	var mat := _glow_material(Color(2.6, 2.2, 1.1, 0.9))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA # Variante aus shader_warmup.gd
	tracer.material_override = mat
	_effects.add_child(tracer)
	tracer.look_at_from_position((from + to) / 2.0, to,
			Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tween := tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(tracer.queue_free)


# --- Anzeige -----------------------------------------------------------------------------

func _build_hud() -> void:
	_scope = ScopeOverlay.new()
	_scope.post_reticle = true
	_scope.visible = false
	_hud.add_child(_scope)
	_glare = ColorRect.new()
	_glare.color = Color(1.0, 0.96, 0.82, 0.0)
	_glare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glare.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_glare)
	_crosshair = _make_label(28, Color.WHITE, Control.PRESET_CENTER, Vector2(-20, -21), 40)
	_crosshair.text = "+"
	var kit := HudKit.make(self)
	_clock_widget = HudKit.Clock.new()
	kit.add(_clock_widget, HudKit.TOP)
	_track = Track.new()
	kit.add(_track, HudKit.TOP, Vector2(0, 78)) # unter der Uhr
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 236.0
	kit.add(_board, HudKit.TOP_RIGHT)
	_heads = HudKit.Heads.new()
	_heads.head = 30.0
	_heads.max_width = 420.0
	kit.add(_heads, HudKit.TOP_LEFT)
	_rounds = Cartridges.new()
	kit.add(_rounds, HudKit.BOTTOM_RIGHT)
	_alert_label = _make_label(30, Color.WHITE, Control.PRESET_CENTER_TOP, Vector2(-350, 134), 700)
	PartyTheme.make_title(_alert_label, 28)
	_center_label = _make_label(40, Color(1, 0.85, 0.35), Control.PRESET_CENTER, Vector2(-450, -170), 900)
	PartyTheme.make_title(_center_label, 40)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_team_mode(): # breitere Tafel für die Namen der Teams, dafür rückt der Text etwas nach links
		_board.width = 264.0
		_center_label.position.x -= 30.0
	_ammo_label = _make_label(22, Color.WHITE, Control.PRESET_BOTTOM_RIGHT, Vector2(-340, -122), 320)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9), Control.PRESET_CENTER_BOTTOM, Vector2(-450, -40), 900)
	# Balken: Laser-Reserve, Dash oder Rauch
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.position = Vector2(-110, -62)
	_bar.custom_minimum_size = Vector2(220, 16)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry: Array in [["fill", Color(0.35, 0.8, 1.0)], ["background", Color(0, 0, 0, 0.5)]]:
		var style := StyleBoxFlat.new()
		style.bg_color = entry[1]
		style.set_corner_radius_all(6)
		style.border_color = PartyTheme.INK
		style.set_border_width_all(2)
		_bar.add_theme_stylebox_override(entry[0], style)
	_hud.add_child(_bar)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 106) # unter den Köpfen
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores()


## Scheinwerfer am Rohbau an, solange ein Runner dort bewaffnet ist. Wer als Sniper durchs
## Zielfernrohr darauf schaut, wird geblendet: je genauer der Blick auf die Scharten, desto heller.
func _update_glare() -> void:
	var armed := _state == State.FIGHT and _runners.any(func(id: int) -> bool:
		return _alive.has(id) and _progress.get(id, 0) == Section.GOAL)
	if _course.glare_material:
		_course.glare_material.emission_energy_multiplier = GLARE_LAMP if armed else 0.0
	var strength := 0.0
	if armed and _scoped and _snipers.has(local_id()) and _fp_camera:
		var to := Course.slit_center() - _fp_camera.global_position
		var angle := to.angle_to(_aim_dir(_yaw, _pitch))
		strength = clampf(1.0 - angle / GLARE_ANGLE, 0.0, 1.0)
	_glare.color.a = lerpf(_glare.color.a, strength * GLARE_MAX, 0.25)


func _update_hud() -> void:
	_update_glare()
	var gun := _own_gun()
	_clock_widget.set_caption(tr("Durchgang %d / %d") % [maxi(1, _round), _round_count()])
	_clock_widget.set_time(_time_left)
	_heads.show_players(self, _points.keys().filter(func(id: int) -> bool: return not _alive.has(id)))
	_update_track()
	_rounds.visible = (_state == State.FIGHT or _targets != null) and not gun.is_empty()
	_scope.visible = _viewmodel.scoped_view() and not gun.is_empty()
	_scope.offset = _viewmodel.scope_offset(_scope.size.y)
	_crosshair.visible = not _viewmodel.scoped_view() and not gun.is_empty() and (_state == State.FIGHT or _targets != null)
	_ammo_label.text = ""
	_hint_label.text = ""
	_alert_label.text = ""
	_bar.visible = false
	if _targets and not gun.is_empty():
		_rounds.set_count(gun["ammo"], BoltAction.MAG_SIZE)
	if _state != State.FIGHT:
		return
	if not gun.is_empty():
		_hud_gun(gun)
	elif _own_alive():
		_bar.visible = true
		_bar.value = 1.0 - _dash_wait / Rules.DASH_COOLDOWN
		_hint_label.text = Keybinds.fill(tr("{dash}: Dash")) if _dash_wait <= 0.0 else tr("Dash lädt …")
		_hud_sniper_alert()
	elif _runners.has(local_id()):
		if _alive.has(_spectated) and _runners.has(_spectated):
			_bar.visible = true
			_bar.value = 1.0 - _ghost_smoke_in / Rules.GHOST_SMOKE_COOLDOWN
			_hint_label.text = Keybinds.fill(tr("Du bist raus  ·  {jump}: Rauch für %s  ·  {spectate_prev} / {spectate_next}: wechseln")) % get_player_name(_spectated)
		else:
			_hint_label.text = Keybinds.fill(tr("Du bist raus  ·  {spectate_prev} / {spectate_next}: wechseln"))
	elif _avatars.local_avatar and not _snipers.has(local_id()) and is_team_mode():
		_hint_label.text = Keybinds.fill(tr("Du setzt diesen Durchgang aus  ·  {spectate_prev} / {spectate_next}: wechseln"))
	elif _avatars.local_avatar:
		_hint_label.text = Keybinds.fill(tr("Du bist raus  ·  {spectate_prev} / {spectate_next}: wechseln"))
	else:
		_hint_label.text = "Du schaust zu."
	if _avatars.local_avatar and _own_alive() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um zu spielen"


## Streckenleiste: wie weit die Runner sind, die noch leben. Sniper sehen nur den Abschnitt (den verraten auch die Punkte), nicht die
## genaue Stelle: Sonst wüssten sie, hinter welcher Deckung jemand steckt.
func _update_track() -> void:
	_track.visible = _state == State.FIGHT
	if not _track.visible:
		return
	var sniping := _snipers.has(local_id())
	var dots: Array = []
	for id in _runners:
		if _alive.has(id) and _avatars.get_avatar(id):
			var section: int = _progress.get(id, Section.START)
			dots.append({ "at": Track.middle_of(section) if sniping else Track.share_of(_avatars.get_avatar(id).global_position.x, section),
					"color": NetworkManager.get_player_color(id), "own": id == local_id() })
	_track.show_dots(dots, sniping)


func _hud_gun(gun: Dictionary) -> void:
	_rounds.set_count(gun["ammo"], BoltAction.MAG_SIZE)
	_ammo_label.text = tr("Lädt nach …") if gun["reload"] > 0.0 else ""
	_bar.visible = true
	_bar.value = 1.0 - gun["heat"] / Rules.AIM_MAX
	if gun["vest"]:
		_ammo_label.text = tr("Weste heil") + ("  ·  " + _ammo_label.text if _ammo_label.text != "" else "")
	if gun["locked"]:
		_hint_label.text = "Laser überhitzt – kurz warten"
	elif gun["reload"] > 0.0 and (gun["bolt"] as BoltAction).mag > 0:
		_hint_label.text = Keybinds.fill(tr("Patronen einzeln laden  ·  {primary} oder {aim}: abbrechen"))
	elif _scoped:
		_hint_label.text = Keybinds.fill(tr("{primary}: schießen (danach repetieren)"))
	else:
		_hint_label.text = Keybinds.fill(tr("{aim} (halten): zielen  ·  {reload}: nachladen"))


## Für Runner: was machen die Sniper gerade?
func _hud_sniper_alert() -> void:
	var aiming := false
	var reload_left := INF
	var count := 0
	for id in _snipers:
		if _alive.has(id) and _guns.has(id):
			count += 1
			aiming = aiming or _guns[id]["aiming"]
			reload_left = minf(reload_left, _guns[id]["reload"])
	if count == 0:
		_alert("Freie Bahn!", Color(0.4, 1.0, 0.5))
	elif reload_left > 0.0:
		_alert(tr("LAUF! Sniper lädt nach (%.1f s)") % reload_left, Color(0.4, 1.0, 0.5))
	elif aiming:
		_alert("Sniper zielt – Laser beachten!", Color(1.0, 0.4, 0.3))


func _alert(text: String, color: Color) -> void:
	_alert_label.text = text
	_alert_label.add_theme_color_override("font_color", color)


func _update_scores() -> void:
	if _board == null:
		return
	var extra := {}
	for id: int in _points:
		if _snipers.has(id): # Fadenkreuz hinter dem Namen: Sniper in diesem Durchgang
			extra[id] = { "marks": [[_draw_sniper_mark, Color(1.0, 0.45, 0.35)]] }
	if not is_team_mode():
		_board.show_scores(self, _points, true, extra)
		return
	var rows: Array = range(teams.size()).map(func(i: int) -> Dictionary:
		return { "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i), "score": _team_scores[i],
				"value": Loc.decimal("%.1f" % _team_scores[i]) })
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"] if a["score"] != b["score"] else a["team"] < b["team"])
	_board.set_rows(HudKit.Scores.rows(self, _points, true, extra), rows)


static func _draw_sniper_mark(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	node.draw_arc(at, radius * 0.75, 0, TAU, 16, color, 2.0)
	node.draw_line(at - Vector2(radius, 0), at + Vector2(radius, 0), color, 1.5)
	node.draw_line(at - Vector2(0, radius), at + Vector2(0, radius), color, 1.5)


func _add_feed(text: String) -> void:
	var label := _styled_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _make_label(font_size: int, color: Color, preset: Control.LayoutPreset, offset: Vector2, width: float) -> Label:
	var label := _styled_label(font_size, color)
	label.set_anchors_and_offsets_preset(preset)
	label.position = offset
	label.custom_minimum_size = Vector2(width, 0)
	_hud.add_child(label)
	return label


func _styled_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Streckenleiste unter der Uhr: Start links, Rohbau rechts (für Sniper andersherum, so sehen sie die Strecke), dazwischen die Grenzen der Abschnitte, je Runner ein Punkt.
class Track extends HudKit.Widget:
	const EDGE := 20.0
	var _dots: Array = []
	var _mirrored := false

	func _init() -> void:
		super()
		size = Vector2(360, 34)

	## Grenzen der Abschnitte (x): Start, Markt, Güterbahnhof, Baustelle, Ziel
	static func bounds() -> Array[float]:
		return [Course.runner_spawn(0).x, Course.MARKET_END_X, Course.YARD_END_X, Course.SITE_END_X, Course.GOAL.x]

	## Anteil der Strecke bei x (0 = Start, 1 = Ziel). Im Ziel ist, wer den Abschnitt erreicht hat, nicht wer daran vorbeiläuft.
	static func share_of(x: float, section: int) -> float:
		if section >= Section.GOAL:
			return 1.0
		return clampf(inverse_lerp(bounds()[0], bounds()[-1], x), 0.0, 0.97)

	## Mitte des Abschnitts, in dem jemand gerade ist.
	static func middle_of(section: int) -> float:
		if section >= Section.GOAL:
			return 1.0
		return inverse_lerp(bounds()[0], bounds()[-1], (bounds()[section] + bounds()[section + 1]) / 2.0)

	## [{ "at" (0..1), "color", "own" }]
	func show_dots(dots: Array, mirrored := false) -> void:
		if dots != _dots or mirrored != _mirrored:
			_dots = dots
			_mirrored = mirrored
			touch()

	func _x(share: float) -> float:
		return EDGE + share * (size.x - EDGE * 2.0 - 12.0)

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		if _mirrored:
			draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
		var y := size.y / 2.0
		draw_line(Vector2(_x(0), y), Vector2(_x(1), y), Color(1, 1, 1, 0.4), 4.0)
		for i in range(1, 4):
			var x := _x(share_of(bounds()[i], 0))
			draw_line(Vector2(x, y - 8), Vector2(x, y + 8), Color(1, 1, 1, 0.55), 2.0)
		for i in 8: # Zielflagge
			draw_rect(Rect2(_x(1) + 6 + i % 2 * 5, y - 10 + i / 2 * 5, 5, 5), Color.WHITE if (i + i / 2) % 2 == 0 else PartyTheme.INK)
		# Stehen mehrere an derselben Stelle (für Sniper oft), liegen sie nebeneinander
		var sorted := _dots.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
		var groups: Array = []
		for dot: Dictionary in sorted:
			if groups.is_empty() or absf(dot["at"] - groups[-1][0]["at"]) > 0.004:
				groups.append([])
			groups[-1].append(dot)
		for own in 2: # der eigene Punkt zuletzt, also obenauf
			for group: Array in groups:
				var step := minf(12.0, 66.0 / group.size())
				for i in group.size():
					if int(group[i]["own"]) != own:
						continue
					var at := Vector2(clampf(_x(group[i]["at"]) + (i - (group.size() - 1) / 2.0) * step, 12.0, size.x - 12.0), y)
					draw_circle(at, 8.5 if own else 7.5, PartyTheme.GOLD if own else PartyTheme.INK)
					draw_circle(at, 6.0, group[i]["color"])


## Magazin unten rechts: eine Patrone je Schuss, verschossene nur als Umriss.
class Cartridges extends HudKit.Widget:
	var _left := 0
	var _total := 5

	func _init() -> void:
		super()
		size = Vector2(176, 62)

	func set_count(left: int, total: int) -> void:
		if left != _left or total != _total:
			_left = left
			_total = total
			touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in _total:
			var at := Vector2(20 + i * 31, 50)
			var full := i < _left
			var tip := PackedVector2Array([at + Vector2(-5, -28), at + Vector2(0, -41), at + Vector2(5, -28)])
			if full:
				draw_rect(Rect2(at + Vector2(-7, -27), Vector2(14, 27)), Color(0.95, 0.74, 0.3))
				draw_rect(Rect2(at + Vector2(-7, -27), Vector2(4, 27)), Color(1.0, 0.9, 0.6))
				draw_colored_polygon(tip, Color(0.86, 0.5, 0.32))
			draw_rect(Rect2(at + Vector2(-7, -27), Vector2(14, 27)), Color(1, 1, 1, 0.8 if full else 0.3), false, 1.5)
			tip.append(tip[0])
			draw_polyline(tip, Color(1, 1, 1, 0.8 if full else 0.3), 1.5)
