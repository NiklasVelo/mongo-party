extends Minigame
## Verstecken (Prop Hunt) auf einer von drei Karten (Bauernhof, Wald, Stadt; maps.gd) voller
## Objekte, in die man sich verwandeln kann. Die Karte wird pro Runde zufällig gewählt.
##
## Pro Durchgang sucht genau 1 Spieler, alle anderen verstecken sich.
## Versteckphase: Die Sucher sehen nichts, die anderen laufen los und verwandeln sich mit
## E in das Objekt, das sie anschauen. Suchphase: Sucher tippen mit Linksklick auf
## verdächtige Objekte. Daneben getippt = kurze Pause. Wer gefunden wird, sucht ab dann mit.
## Alle 20 s pfeift jeder Versteckte (hörbar aus seiner Richtung, dazu ein kleines
## Wölkchen) und bekommt dafür einen Bonuspunkt. Mit F kann man in der Suchphase alle 10 s selbst
## pfeifen: deutlich lauter und mit gut sichtbarem Rauch, dafür ein weiterer Punkt.
##
## Punkte: Bis zum Schluss versteckt +4, je Pfiff +1, gefunden +1 pro angefangene 30 s im Versteck,
## jeder Fund +2 für den Finder. Die Sucher wechseln jeden Durchgang.
##
## Nach jedem Durchgang kommt die Auflösung (aufloesung.gd): die Karte von oben, wer wo als was steckte.
##
## Team-Modus der Partie (team_match_variant): In jedem Durchgang sucht ein Team, alle anderen verstecken sich, reihum, jedes
## gleich oft. Wer gefunden ist, schaut zu. Gewertet wird nur das Verstecken: je Kopf bis zu TEAM_POINTS für den Anteil der
## Suchzeit, den man unentdeckt blieb, plus 1 je eigenem Pfiff, fürs Team der Durchschnitt. Damit die Teamgröße nichts ausmacht,
## stellt jedes Team nur so viele auf, wie das kleinste hat (_line_up); im größeren setzt immer ein anderer aus.
##
## Netzwerk: Bewegung ist client-autoritativ (AvatarSync). Verwandeln und Fangen fragen
## beim Server an; der prüft und schickt das Ergebnis an alle.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Props := preload("res://minigames/verstecken/props.gd")
const Maps := preload("res://minigames/verstecken/maps.gd")
const Umland := preload("res://minigames/verstecken/umland.gd")
const Reveal := preload("res://minigames/verstecken/aufloesung.gd")
const Teams := preload("res://core/teams.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const CmdLine := preload("res://core/cmdline.gd")

const PREP_TIME := 3.0
const HIDE_TIME := 20.0
const SEEK_TIME := 90.0
const END_TIME := 7.0 # so lange steht die Auflösung
const HINT_INTERVAL := 20.0
## So lange vorher sieht ein Versteckter seinen nächsten automatischen Pfiff kommen
const HINT_WARNING := 5.0
## Bonus für jeden Versteckten pro Pfiff
const HINT_POINTS := 1
## Selbst pfeifen (F)
const WHISTLE_COOLDOWN := 10.0
const WHISTLE_POINTS := 1
## Team-Modus: Punkte für einen, der die ganze Suchzeit unentdeckt blieb, Durchgänge bei zwei Teams (sonst einer je Team) und
## Suchzeit, wenn es mehr als drei Durchgänge sind (damit alles ins Zeitlimit passt)
const TEAM_POINTS := 10.0
const TEAM_ROUNDS_OF_TWO := 4
const TEAM_SEEK_TIME := 65.0
## Reichweite fürs Antippen (vom Sucher aus) und fürs Verwandeln (vom Versteckten aus)
const TAP_RANGE := 3.2
## So viel weiter darf der Sucher auf dem Server weg sein (Laufzeit, beide bewegen sich)
const TAP_SLACK := 1.5
const DISGUISE_RANGE := 6.0
const TAP_COOLDOWN := 0.5
const MISS_COOLDOWN := 2.0
const SEEKER_COLOR := Color(0.95, 0.2, 0.2)

enum State { WAITING, PREP, HIDE, SEEK, END, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _world: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _round := 0
var _rounds_total := 3
var _seekers: Array[int] = []
var _hiders: Array[int] = [] # noch versteckt
var _disguise: Dictionary = {} # Peer-ID -> Objektart (nur Versteckte)
var _points: Dictionary = {}
var _time_left := 0.0
var _order: Array[int] = [] # Reihenfolge, in der gesucht wird
var _team_scores: Array = [] # Team-Modus: Punkte je Team aus den fertigen Durchgängen

# Server
var _timer := 0.0
var _hint_timer := 0.0
var _seek_clock := 0.0
var _whistle_at: Dictionary = {} # Peer-ID -> Zeitpunkt (ms) des letzten eigenen Pfiffs
var _finds: Array = [] # für die Auflösung: { "id", "kind", "pos", "by" (-1 = nicht gefunden), "time" }
var _hide_points: Dictionary = {} # Team-Modus: wer sich in diesem Durchgang versteckt -> seine Punkte daraus
var _role_turns: Dictionary = {} # Team-Modus: Spieler -> [wie oft gesucht, wie oft versteckt]
var _team_log: Array = [] # Team-Modus: je Team die Durchschnitte seiner Durchgänge als Versteckte

# Lokal
var _camera: ThirdPersonCamera
var _tap_cooldown := 0.0
var _want_tap := false
var _want_disguise := false
var _aim_kind := -1
var _whistle_left := 0.0 # bis zum nächsten eigenen Pfiff
var _hint_left := 0.0 # bis zum nächsten automatischen Pfiff
var _spectate := 0
var _was_hiding := false # in diesem Durchgang versteckt gewesen (und gefunden worden)
var _reveal: Reveal
var _warning: WhistleWarning
var _clock: HudKit.Clock
var _heads: HudKit.Heads
var _center_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _blind: ColorRect
var _blind_label: Label
var _crosshair: Label
var _feed: VBoxContainer

# Testbots
var _bot_goal := Vector3.ZERO
var _bot_wait := 1.0
var _prop_spots: Array[Vector3] = []

# Karte (maps.gd): Kennung und Name
var _map_id := "hof"
var _map_name := "Bauernhof" # noloc


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_build_map(_choose_map())
	NetworkManager.log_info("Verstecken: Karte %s" % _map_name)
	_rounds_total = team_rounds(teams.size()) if is_team_mode() else mini(p_players.size(), 3)
	for team in teams:
		_team_log.append([])
		_team_scores.append(0.0)
	for id in p_players:
		_points[id] = 0
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var angle := TAU * i / p_players.size()
		positions.append(Vector3(cos(angle) * 2.5, 0.05, sin(angle) * 2.5))
		facings.append(0.0)
	_avatars.spawn(p_players, positions, facings)
	for id in p_players:
		_avatars.get_avatar(id).character.set_name_visible(false)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.distance = 4.5
		_camera.pitch = -0.35
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_order = players.duplicate()
		_order.shuffle()
		_start_round()


func on_player_left(id: int) -> void:
	_drop_player(id)
	rpc_clients(&"_rpc_player_left", id)


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state in [State.HIDE, State.SEEK]:
		_time_left = maxf(0.0, _time_left - delta)
	_tap_cooldown = maxf(0.0, _tap_cooldown - delta)
	_whistle_left = maxf(0.0, _whistle_left - delta)
	_hint_left = maxf(0.0, _hint_left - delta)
	_update_disguise_transforms()
	if _camera:
		var own := _avatars.local_avatar
		if own:
			own.camera_yaw = _camera.yaw
		_update_spectating()
		_update_hud()
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING \
			and _state not in [State.WAITING, State.DONE]:
		_server_tick(delta)


func _physics_process(_delta: float) -> void:
	_aim_kind = -1
	var own := _avatars.local_avatar
	if own == null or _camera == null or own.bot:
		_want_tap = false
		_want_disguise = false
		return
	if _hiders.has(own.player_id) and _state in [State.HIDE, State.SEEK]:
		var hit := _ray_world()
		if not hit.is_empty() and hit["collider"].has_meta("prop_kind") \
				and own.global_position.distance_to(hit["position"]) < DISGUISE_RANGE:
			_aim_kind = hit["collider"].get_meta("prop_kind")
		if _want_disguise and _aim_kind >= 0 and _disguise.get(own.player_id, -1) != _aim_kind:
			rpc_server(&"_rpc_disguise_request", _aim_kind)
	if _want_tap and _seekers.has(own.player_id) and _state == State.SEEK and _tap_cooldown <= 0.0:
		_tap_from_camera(own)
	_want_tap = false
	_want_disguise = false


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_timer -= delta
	if _state == State.SEEK:
		_seek_clock += delta
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_hint_timer = HINT_INTERVAL
			if not is_team_mode(): # dort zählt die Zeit im Versteck schon selbst
				for id in _hiders:
					_add_points(id, HINT_POINTS)
			var spots := _whistle_spots(_hiders)
			_on_hint(_points.duplicate(), spots)
			rpc_clients(&"_rpc_hint", _points.duplicate(), spots)
		if _hiders.is_empty() or _seekers.is_empty():
			_timer = minf(_timer, 1.0)
	elif _state == State.HIDE and (_hiders.is_empty() or _seekers.is_empty()):
		_timer = minf(_timer, 1.0)
	if _timer > 0.0:
		return
	match _state:
		State.PREP:
			_set_state(State.HIDE, HIDE_TIME)
		State.HIDE:
			_hint_timer = HINT_INTERVAL
			_seek_clock = 0.0
			_whistle_at.clear()
			_set_state(State.SEEK, _seek_time())
		State.SEEK:
			_end_round()
		State.END:
			if _round >= _rounds_total:
				_finish_game()
			else:
				_start_round()


func _set_state(state: State, duration: float) -> void:
	_timer = duration
	_on_state(state, duration)
	rpc_clients(&"_rpc_state", state, duration)


func _start_round() -> void:
	_round += 1
	var present: Array[int] = []
	for id in _order:
		if NetworkManager.players.has(id) and players.has(id):
			present.append(id)
	var seekers: Array[int] = []
	if is_team_mode():
		# Ein Team, das ganz gegangen ist, überspringen; ohne zweites Team oder nach dem letzten Durchgang ist Schluss
		while _round <= _rounds_total and not present.any(func(id: int) -> bool: return get_team_of(id) == _seeking_team()):
			_round += 1
		if is_last_party() or _round > _rounds_total:
			_finish_game()
			return
		present = _line_up(present)
		seekers.assign(present.filter(func(id: int) -> bool: return get_team_of(id) == _seeking_team()))
	else:
		seekers.append(present[(_round - 1) % present.size()])
	var others := present.filter(func(id: int) -> bool: return not seekers.has(id))
	var spawn := _spawn_places(seekers, others)
	_finds.clear()
	_hide_points.clear()
	for id: int in others:
		_hide_points[id] = 0.0
	var data := { "round": _round, "seekers": seekers, "spawn": spawn, "points": _points.duplicate(),
			"team_scores": _team_scores.duplicate() }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


# --- Team-Modus: Durchgänge, Aufstellung und Wertung ----------------------------------

## Durchgänge bei so vielen Teams: immer ein Vielfaches davon, so sucht jedes gleich oft.
static func team_rounds(team_count: int) -> int:
	return TEAM_ROUNDS_OF_TWO if team_count == 2 else team_count


## Team, das in diesem Durchgang sucht.
func _seeking_team() -> int:
	return (_round - 1) % teams.size()


func _seek_time() -> float:
	return TEAM_SEEK_TIME if is_team_mode() and _rounds_total > 3 else SEEK_TIME


## Nur Server: wer in diesem Durchgang mitspielt, aus jedem Team gleich viele. Aus einem größeren zuerst, wer in dieser Rolle am
## seltensten dran war, dann, wer überhaupt am seltensten gespielt hat; der Rest setzt aus.
func _line_up(present: Array[int]) -> Array[int]:
	var groups := teams.map(func(team: Array) -> Array: return present.filter(func(id: int) -> bool: return team.has(id)))
	var size: int = groups.map(func(group: Array) -> int: return group.size()).filter(func(count: int) -> bool: return count > 0).min()
	var result: Array[int] = []
	for team in groups.size():
		var role := 0 if team == _seeking_team() else 1
		var group: Array = groups[team] # schon gemischt (_order), das entscheidet bei Gleichstand
		for id: int in group:
			if not _role_turns.has(id):
				_role_turns[id] = [0, 0]
		var rank := func(id: int) -> int: return _role_turns[id][role] * 100 + _role_turns[id][0] + _role_turns[id][1]
		group.sort_custom(func(a: int, b: int) -> bool:
			return rank.call(a) < rank.call(b) if rank.call(a) != rank.call(b) else _order.find(a) < _order.find(b))
		for id: int in group.slice(0, size):
			_role_turns[id][role] += 1
			result.append(id)
	return result


## Nur Server.
func _add_points(id: int, amount: Variant) -> void:
	_points[id] = _points.get(id, 0) + amount
	if _hide_points.has(id):
		_hide_points[id] += amount


## Punkte je Team: Durchschnitt je Kopf in diesem Durchgang, darüber der Durchschnitt aller Durchgänge, in denen es sich versteckt hat
## (auf eine Stelle, wie auf der Tafel). Wer gegangen ist, zählt nicht mit.
func _score_teams() -> void:
	for team in teams.size():
		var hid: Array = _hide_points.keys().filter(func(id: int) -> bool: return get_team_of(id) == team)
		if not hid.is_empty():
			_team_log[team].append(_mean(hid.map(func(id: int) -> float: return _hide_points[id])))
	_team_scores = _team_log.map(func(values: Array) -> float: return snappedf(_mean(values), 0.1))


static func _mean(values: Array) -> float:
	return values.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / maxi(1, values.size())


## Für die Auflösung merken, wo und als was id gerade steckt.
func _note_find(id: int, by: int) -> void:
	_finds.append({ "id": id, "kind": _disguise.get(id, -1), "pos": _avatars.get_raw_position(id), "by": by, "time": _seek_clock })


## Startplätze: Sucher in der Mitte (mehrere in einem kleinen Kreis), die anderen im Kreis drumherum.
func _spawn_places(seekers: Array, others: Array) -> Dictionary:
	var spawn := {}
	for i in seekers.size():
		var turn := TAU * i / seekers.size()
		spawn[seekers[i]] = [Vector3(sin(turn), 0, cos(turn)) * (0.0 if seekers.size() == 1 else 1.4) + Vector3(0, 0.05, 0), PI + turn]
	for i in others.size():
		var angle := TAU * i / maxi(1, others.size())
		spawn[others[i]] = [Vector3(cos(angle) * 3.5, 0.05, sin(angle) * 3.5), -angle - PI / 2.0]
	return spawn


## Server: Wo pfeifen die Versteckten wirklich? Die zuletzt gemeldeten Positionen, nicht die
## gezeigten Figuren (die können auf einem Rechner noch am Startplatz in der Mitte hängen).
## Wer sich gerade nicht meldet, pfeift nicht: sonst käme der Pfiff aus dem Nichts.
func _whistle_spots(ids: Array[int]) -> Dictionary:
	var spots := {}
	for id in ids:
		if _avatars.get_avatar(id) and _avatars.heard_recently(id):
			spots[id] = _avatars.get_raw_position(id)
	return spots


func _drop_player(id: int) -> void:
	_seekers.erase(id)
	_hiders.erase(id)
	_disguise.erase(id)
	_hide_points.erase(id)
	_avatars.remove(id)


## Versteckter möchte sich verwandeln.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_disguise_request(kind: int) -> void:
	var id := get_sender_id()
	if not is_server() or not _hiders.has(id) or kind < 0 or kind >= Props.count() \
			or _state not in [State.HIDE, State.SEEK] or not NetworkManager.allow_request(id, "disguise", 100):
		return
	_on_disguise(id, kind)
	rpc_clients(&"_rpc_disguise", id, kind)


## Versteckter pfeift freiwillig (F).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_whistle_request() -> void:
	var id := get_sender_id()
	if not is_server() or _state != State.SEEK or not _hiders.has(id):
		return
	# Etwas Spielraum, falls zwei Pakete kurz hintereinander ankommen
	var now := Time.get_ticks_msec()
	if now - int(_whistle_at.get(id, -100000)) < int((WHISTLE_COOLDOWN - 0.3) * 1000.0):
		return
	_whistle_at[id] = now
	_add_points(id, WHISTLE_POINTS)
	var spots := _whistle_spots([id])
	_on_whistle(id, _points.duplicate(), spots)
	rpc_clients(&"_rpc_whistle", id, _points.duplicate(), spots)


## Sucher meldet einen Fund.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_tap(victim: int) -> void:
	var catcher := get_sender_id()
	if not is_server() or _state != State.SEEK or not _seekers.has(catcher) or not _hiders.has(victim):
		return
	var a := _avatars.get_avatar(catcher)
	var v := _avatars.get_avatar(victim)
	if a == null or v == null or _tap_distance(a.global_position, victim, v) > TAP_RANGE + TAP_SLACK:
		return
	if is_team_mode():
		_add_points(victim, TEAM_POINTS * clampf(_seek_clock / _seek_time(), 0.0, 1.0))
	else:
		_add_points(catcher, 2)
		_add_points(victim, ceili(_seek_clock / 30.0))
	_note_find(victim, catcher)
	NetworkManager.log_info("Verstecken: %s findet %s" % [get_player_name(catcher), get_player_name(victim)])
	_on_caught(victim, catcher, _points.duplicate())
	rpc_clients(&"_rpc_caught", victim, catcher, _points.duplicate())


func _end_round() -> void:
	for id in _hiders:
		_add_points(id, TEAM_POINTS if is_team_mode() else 4)
		_note_find(id, -1)
	if is_team_mode():
		_score_teams()
	var result := { "round": _round, "survivors": _hiders.duplicate(), "points": _points.duplicate(), "finds": _finds.duplicate(true),
			"team_scores": _team_scores.duplicate() }
	NetworkManager.log_info("Verstecken: Durchgang %d – nicht gefunden: %s" % [_round,
			", ".join(_hiders.map(func(id: int) -> String: return get_player_name(id)))])
	_timer = END_TIME
	_on_round_end(result)
	rpc_clients(&"_rpc_round_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking := make_team_ranking(_team_scores) if is_team_mode() else make_ranking(_points)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	if is_team_mode(): # bester Platz, auf dem noch jemand da ist
		for group: Array in ranking:
			if group.any(func(id: int) -> bool: return NetworkManager.players.has(id)):
				best = group.filter(func(id: int) -> bool: return NetworkManager.players.has(id))
				break
	var text := winner_message(winner_labels(best))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(state: int, duration: float) -> void:
	_on_state(state, duration)


@rpc("authority", "call_remote", "reliable")
func _rpc_disguise(id: int, kind: int) -> void:
	_on_disguise(id, kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_caught(victim: int, catcher: int, points: Dictionary) -> void:
	_on_caught(victim, catcher, points)


@rpc("authority", "call_remote", "reliable")
func _rpc_hint(points: Dictionary, spots: Dictionary) -> void:
	_on_hint(points, spots)


@rpc("authority", "call_remote", "reliable")
func _rpc_whistle(id: int, points: Dictionary, spots: Dictionary) -> void:
	_on_whistle(id, points, spots)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(result: Dictionary) -> void:
	_on_round_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_drop_player(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_seekers.assign(data["seekers"])
	_team_scores = data["team_scores"]
	_hiders.clear()
	_end_reveal()
	for id: int in data["spawn"]:
		if not _seekers.has(id):
			_hiders.append(id)
	for id: int in _disguise.keys():
		_set_disguise_visual(id, -1)
	_disguise.clear()
	var spawn: Dictionary = data["spawn"]
	for id: int in _avatars.avatars: # wer aussetzt, steht nicht herum
		if not spawn.has(id):
			_avatars.get_avatar(id).visible = false
			_avatars.get_avatar(id).controls_enabled = false
	for id: int in spawn:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = ""
		avatar.speed_factor = 1.0
		if not is_team_mode(): # dort trägt jeder das Stirnband seines Teams
			avatar.character.set_team_color(SEEKER_COLOR if _seekers.has(id) else Color.TRANSPARENT)
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			if _camera:
				_camera.yaw = spawn[id][1]
				_camera.target = avatar
				_camera.snap_to_target()
	_points = data["points"]
	_time_left = HIDE_TIME
	_was_hiding = _hiders.has(local_id())
	_bot_wait = randf_range(0.5, 2.0)
	_bot_goal = _prop_spots.pick_random() if not _prop_spots.is_empty() else Vector3.ZERO
	if _center_label:
		var own := local_id()
		if _seekers.has(own):
			_center_label.text = tr("Durchgang %d / %d – Du suchst!") % [_round, _rounds_total]
		elif _hiders.has(own):
			_center_label.text = tr("Durchgang %d / %d – Versteck dich!") % [_round, _rounds_total]
		else:
			_center_label.text = tr("Durchgang %d / %d") % [_round, _rounds_total]
		if is_team_mode() and not _seekers.has(own):
			_center_label.text += "\n" + (tr("Dein Team sucht.") if get_team_of(own) == _seeking_team()
					else tr("%s sucht.") % tr(Teams.team_name(_seeking_team())))
			if is_participant() and not spawn.has(own):
				_center_label.text += " " + tr("Du setzt einmal aus")
		if _round == 1:
			_center_label.text += "\n" + tr("Karte: %s") % tr(_map_name)
		_update_scores()


func _on_state(state: int, duration: float) -> void:
	_state = state as State
	_time_left = duration
	var own := _avatars.local_avatar
	if own:
		match _state:
			State.HIDE:
				own.controls_enabled = _hiders.has(own.player_id)
			State.SEEK:
				own.controls_enabled = _seekers.has(own.player_id) or _hiders.has(own.player_id)
	if _center_label == null:
		return
	if _state == State.HIDE:
		_center_label.text = "Lauf und versteck dich!" if _hiders.has(local_id()) else ""
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Lauf"): # noloc
				_center_label.text = "")
	elif _state == State.SEEK:
		_whistle_left = 0.0
		_hint_left = HINT_INTERVAL
		Sfx.play("suche", -20.0, 0.0, self)
		_center_label.text = "Die Suche beginnt!"
		_after(1.5, func() -> void:
			if _center_label.text.begins_with("Die Suche"): # noloc
				_center_label.text = "")


func _on_disguise(id: int, kind: int) -> void:
	_disguise[id] = kind
	_set_disguise_visual(id, kind)
	var avatar := _avatars.get_avatar(id)
	if avatar and _camera:
		_burst(avatar.global_position + Vector3(0, 0.6, 0), 16, Color(1, 1, 1), 0.18)
		if not _seekers.has(local_id()): # Sucher dürfen es nicht hören
			Sfx.play_at("verwandeln", avatar.global_position, -10.0, 6.0)
	if avatar and avatar.is_local and _center_label:
		var now := tr("Du bist jetzt: %s") % tr(Props.info(kind)["name"])
		_center_label.text = now
		_after(1.2, func() -> void:
			if _center_label.text == now:
				_center_label.text = "")


func _set_disguise_visual(id: int, kind: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var old := avatar.get_node_or_null("Disguise")
	if old:
		old.free()
	avatar.hide_model = kind >= 0
	if avatar.is_local and _camera:
		_set_camera_distance(kind)
	if kind >= 0:
		var visual := Props.build_visual(kind)
		visual.name = "Disguise"
		avatar.add_child(visual)
		avatar.speed_factor = 0.85


## Als Haus rückt die Kamera weiter weg, sonst steckt sie in der Wand.
func _set_camera_distance(kind: int) -> void:
	var s: Vector3 = Props.info(kind)["size"] if kind >= 0 else Vector3.ONE
	_camera.distance = minf(4.5 + maxf(0.0, maxf(s.x, s.z) - 1.5) * 1.5, 20.0)


func _update_disguise_transforms() -> void:
	for id: int in _disguise:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			var visual: Node3D = avatar.get_node_or_null("Disguise")
			if visual:
				visual.rotation.y = avatar.facing


func _on_caught(victim: int, catcher: int, points: Dictionary) -> void:
	_points = points
	_hiders.erase(victim)
	_disguise.erase(victim)
	_set_disguise_visual(victim, -1)
	if not _seekers.has(victim) and not is_team_mode():
		_seekers.append(victim)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.speed_factor = 1.0
		if is_team_mode(): # raus für diesen Durchgang: Er suchte sonst die eigenen Leute
			avatar.controls_enabled = false
			avatar.visible = false
		else:
			avatar.character.set_team_color(SEEKER_COLOR)
		if _camera:
			_burst(avatar.global_position + Vector3(0, 1.0, 0), 30, Color(1.0, 0.85, 0.3), 0.16)
			Sfx.play("fund", -11.0, 0.0, self)
	if _feed:
		_add_feed(tr("%s hat %s gefunden!") % [get_player_name(catcher), get_player_name(victim)])
		_update_scores()
		if victim == local_id():
			_center_label.text = "Gefunden! Du schaust bis zum nächsten Durchgang zu." if is_team_mode() else "Gefunden! Jetzt suchst du mit."
			_after(2.0, func() -> void:
				if _center_label.text.begins_with("Gefunden"): # noloc
					_center_label.text = "")


func _on_hint(points: Dictionary, spots: Dictionary) -> void:
	_points = points
	_hint_left = HINT_INTERVAL
	if _camera == null:
		return
	for id: int in spots:
		if _hiders.has(id) and spots[id] is Vector3:
			var pos: Vector3 = spots[id]
			_burst(pos + Vector3(0, 1.2, 0), 8, Color(0.9, 0.95, 1.0, 0.35), 0.07, 1.1)
			_play_whistle(pos, -8.0, 8.5)
	_update_scores()
	if _hint_label and _seekers.has(local_id()):
		_add_feed("Horch! Die Versteckten pfeifen.")
	elif _hint_label and _hiders.has(local_id()):
		_add_feed(tr("Du hast von selbst gepfiffen") if is_team_mode() else tr("Du hast gepfiffen: +%d") % HINT_POINTS)


## Sucher hören Pfiffe lauter, weiter und deutlicher aus ihrer Richtung.
func _play_whistle(pos: Vector3, volume_db: float, reach: float) -> void:
	var seeking := _seekers.has(local_id())
	var player := Sfx.play_at("pieps", pos, volume_db + (5.0 if seeking else 0.0), reach * (1.4 if seeking else 1.0))
	if player and seeking:
		player.panning_strength = 2.0 # volle Trennung links/rechts (Standard im Projekt: halb)
		player.attenuation_filter_cutoff_hz = 20500.0 # in der Ferne nicht dumpf


## Freiwilliger Pfiff: weit zu hören und gut sichtbarer Rauch.
func _on_whistle(id: int, points: Dictionary, spots: Dictionary) -> void:
	_points = points
	if _camera == null:
		return
	if spots.get(id) is Vector3:
		var pos: Vector3 = spots[id]
		_burst(pos + Vector3(0, 1.0, 0), 22, Color(0.92, 0.94, 0.97, 0.55), 0.2, 2.2)
		_play_whistle(pos, 3.0, 22.0)
	_update_scores()
	if id == local_id():
		_whistle_left = WHISTLE_COOLDOWN
		_add_feed(tr("Du hast gepfiffen: +%d") % WHISTLE_POINTS)


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_points = result["points"]
	_team_scores = result["team_scores"]
	var survivors: Array = result["survivors"]
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id: int in survivors:
		_set_disguise_visual(id, -1)
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	_disguise.clear()
	if _center_label == null:
		return
	_center_label.text = ""
	_show_reveal(result["finds"], survivors.size())
	_update_scores()


## Auflösung: die Karte von oben mit einem Schild je Versteck. Überall aus denselben Angaben des Servers.
func _show_reveal(finds: Array, left: int) -> void:
	var headline := tr("Alle gefunden!") if left == 0 else (tr("%d von %d nicht gefunden") if is_team_mode()
			else tr("%d von %d nicht gefunden (+4)")) % [left, finds.size()]
	if finds.is_empty(): # alle Versteckten sind gegangen
		headline = tr("Niemand mehr versteckt")
	var tags: Array = []
	for find: Dictionary in finds:
		var id: int = find["id"]
		var what := tr(Props.info(find["kind"])["name"]) if int(find["kind"]) >= 0 else tr("nicht verwandelt")
		tags.append({ "name": get_player_name(id), "what": what, "pos": find["pos"], "own": id == local_id(), "found": int(find["by"]) >= 0,
				"note": tr("nach %d s") % ceili(find["time"]) if int(find["by"]) >= 0 else tr("unentdeckt"),
				"color": Teams.team_color(get_team_of(id)) if is_team_mode() else NetworkManager.get_player_color(id) })
	_feed.visible = false # stünde über der Karte
	if _reveal == null:
		_reveal = Reveal.new()
		add_child(_reveal)
	var world := get_node_or_null("WorldEnvironment") as WorldEnvironment
	_reveal.start(_camera.camera, Maps.HALF_SIZE, world.environment if world else null, _board.width + 32.0,
			tr("Durchgang %d: %s") % [_round, headline], tags)


func _end_reveal() -> void:
	if _reveal and _camera:
		_reveal.stop()
		_feed.visible = true
		_camera.camera.make_current()


## Team-Modus: Wer gefunden ist oder aussetzt, folgt den eigenen Leuten, sonst den Suchern. Nie fremden Versteckten: Er könnte sie verraten.
func _update_spectating() -> void:
	var own := _avatars.local_avatar
	if not is_team_mode() or not _state in [State.HIDE, State.SEEK] or own == null or _hiders.has(own.player_id) or _seekers.has(own.player_id):
		return
	var team := get_team_of(own.player_id)
	var list: Array = _hiders.filter(func(id: int) -> bool: return get_team_of(id) == team)
	if list.is_empty():
		list = _seekers
	if list.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate -= 1
	var id: int = list[posmod(_spectate, list.size())]
	_camera.target = _avatars.get_avatar(id)
	_set_camera_distance(_disguise.get(id, -1))
	show_spectating(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_end_reveal()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = Loc.render(text)


# --- Lokal: Zielen, Antippen, Verwandeln ------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	if event.is_action_pressed("primary"):
		_want_tap = true
	elif event.is_action_pressed("interact"):
		_want_disguise = true
	elif event.is_action_pressed("whistle"):
		if _state == State.SEEK and _hiders.has(local_id()) and _whistle_left <= 0.0:
			_whistle_left = 0.5 # bis die Antwort des Servers da ist
			rpc_server(&"_rpc_whistle_request")


func _ray_world() -> Dictionary:
	var origin := _camera.camera.global_position
	var dir := -_camera.camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 40.0, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)


## Sucher tippt: was liegt im Fadenkreuz am nächsten – ein Versteckter oder ein echtes Objekt?
func _tap_from_camera(own: PlayerAvatar) -> void:
	var origin := _camera.camera.global_position
	var dir := -_camera.camera.global_basis.z
	var hit := _ray_world()
	var best_t: float = origin.distance_to(hit["position"]) if not hit.is_empty() else INF
	var best_id := -1
	for id in _hiders:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var t := _ray_box(origin, dir, _hitbox(id, avatar))
		var kind: int = _disguise.get(id, -1)
		if kind >= 0 and Props.info(kind).has("top"): # Baumkrone, wie beim echten Baum
			var top: Array = Props.info(kind)["top"]
			var size: Vector3 = top[1]
			t = minf(t, _ray_box(origin, dir, AABB(avatar.global_position + top[0] - size / 2.0, size)))
		if t < best_t:
			best_t = t
			best_id = id
	if best_t == INF:
		return
	var point := origin + dir * best_t
	if point.distance_to(own.global_position + Vector3(0, 0.9, 0)) > TAP_RANGE:
		_flash_center("Zu weit weg!", 0.8)
		return
	if best_id >= 0:
		_tap_cooldown = TAP_COOLDOWN
		rpc_server(&"_rpc_tap", best_id)
	elif hit["collider"].has_meta("prop_kind"):
		_tap_cooldown = MISS_COOLDOWN
		_wobble(hit["collider"])
		Sfx.play("daneben", -10.0, 0.05, self)
		_flash_center("Daneben – nur ein Objekt!", 1.0)


## Abstand eines Suchers bei from zur Oberfläche des Versteckten (wie beim Zielen, mit Baumkrone).
func _tap_distance(from: Vector3, id: int, avatar: PlayerAvatar) -> float:
	var eye := from + Vector3(0, 0.9, 0)
	var box := _hitbox(id, avatar)
	var distance := eye.distance_to(eye.clamp(box.position, box.end))
	var kind: int = _disguise.get(id, -1)
	if kind >= 0 and Props.info(kind).has("top"):
		var top: Array = Props.info(kind)["top"]
		var size: Vector3 = top[1]
		var corner: Vector3 = avatar.global_position + top[0] - size / 2.0
		distance = minf(distance, eye.distance_to(eye.clamp(corner, corner + size)))
	return distance


func _hitbox(id: int, avatar: PlayerAvatar) -> AABB:
	var kind: int = _disguise.get(id, -1)
	var size := Vector3(0.8, 1.85, 0.8)
	if kind >= 0:
		var s: Vector3 = Props.info(kind)["size"]
		var w := maxf(s.x, s.z) + 0.1
		size = Vector3(w, s.y + 0.05, w)
	var pos := avatar.global_position
	return AABB(pos - Vector3(size.x / 2.0, 0, size.z / 2.0), size)


## Abstand entlang des Strahls bis zur Box (INF = kein Treffer).
func _ray_box(origin: Vector3, dir: Vector3, box: AABB) -> float:
	var t_min := 0.0
	var t_max := INF
	for axis in 3:
		var o := origin[axis]
		var d := dir[axis]
		var lo := box.position[axis]
		var hi := box.end[axis]
		if absf(d) < 0.00001:
			if o < lo or o > hi:
				return INF
			continue
		var t1 := (lo - o) / d
		var t2 := (hi - o) / d
		t_min = maxf(t_min, minf(t1, t2))
		t_max = minf(t_max, maxf(t1, t2))
		if t_min > t_max:
			return INF
	return t_min


func _wobble(body: Node3D) -> void:
	var visual: Node3D = body.get_node_or_null("Visual")
	if visual == null:
		return
	var tween := create_tween()
	tween.tween_property(visual, "rotation:z", 0.15, 0.06)
	tween.tween_property(visual, "rotation:z", -0.12, 0.08)
	tween.tween_property(visual, "rotation:z", 0.0, 0.06)


# --- Testbots ----------------------------------------------------------------------

## Versteckte laufen zu einem Objekt und verwandeln sich, Sucher laufen zum nächsten
## Versteckten (Bots schummeln: sie wissen, wo die anderen sind).
func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	_bot_wait -= get_physics_process_delta_time()
	if _hiders.has(own.player_id):
		if _disguise.has(own.player_id) or _state == State.SEEK:
			if not _disguise.has(own.player_id) and _bot_wait <= 0.0:
				_bot_wait = 2.0
				rpc_server(&"_rpc_disguise_request", _bot_kind(pos))
			elif _state == State.SEEK and _whistle_left <= 0.0:
				_whistle_left = randf_range(10.0, 25.0)
				rpc_server(&"_rpc_whistle_request")
			return Vector2.ZERO
		var to := Vector2(_bot_goal.x - pos.x, _bot_goal.z - pos.z)
		if to.length() < 1.6:
			if _bot_wait <= 0.0:
				_bot_wait = 2.0
				rpc_server(&"_rpc_disguise_request", _bot_kind(pos))
			return Vector2.ZERO
		return to.normalized()
	if not _seekers.has(own.player_id) or _state != State.SEEK:
		return Vector2.ZERO
	var target: PlayerAvatar = null
	var best := INF
	for id in _hiders:
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.distance_to(pos) < best:
			best = avatar.global_position.distance_to(pos)
			target = avatar
	if target == null:
		return Vector2.ZERO
	if best < 2.2 and _tap_cooldown <= 0.0 and _bot_wait <= 0.0:
		_tap_cooldown = TAP_COOLDOWN
		_bot_wait = randf_range(0.5, 1.5)
		rpc_server(&"_rpc_tap", target.player_id)
	var dir := Vector2(target.global_position.x - pos.x, target.global_position.z - pos.z)
	return dir.normalized() if dir.length() > 1.2 else Vector2.ZERO


## Worin sich ein Bot bei pos verwandelt: wie ein Spieler nur in etwas, das hier herumsteht (in Reichweite, sonst das Nächste).
## Keine Häuser und anderen großen Hindernisse, die gibt es auf der Karte nur einmal.
func _bot_kind(pos: Vector3) -> int:
	var near: Array[int] = []
	var closest := 0
	var best := INF
	for body: Node3D in _world.get_children():
		if not body.has_meta("prop_kind"):
			continue
		var kind: int = body.get_meta("prop_kind")
		if kind >= Props.KINDS.size() or kind == Props.HUT:
			continue
		var distance := body.position.distance_to(pos)
		if distance < DISGUISE_RANGE:
			near.append(kind)
		if distance < best:
			best = distance
			closest = kind
	return closest if near.is_empty() else near.pick_random()


# --- Karte -------------------------------------------------------------------------

## Welche Karte? Aus dem Zufallswert der Runde, den der Server auslost und an alle schickt
## (GameManager.round_seed), also überall dieselbe. `--map ID` erzwingt eine (maps.gd).
func _choose_map() -> int:
	return Maps.pick(GameManager.round_seed, CmdLine.get_value("map"))


## Karte bauen (Boden, Gebäude, Objekte, unsichtbare Wand) und Stimmung anpassen.
func _build_map(index: int) -> void:
	var map := Maps.new(_world).build(index)
	_map_id = map["id"]
	_map_name = map["name"]
	_prop_spots = map["prop_spots"]
	_apply_mood()
	if not NetworkManager.is_dedicated_server():
		var around := Umland.new()
		add_child(around)
		around.build_around(_map_id, map["half"])


## Nebel und Licht passend zur Karte. Nur Werte ändern (keine Material-Features), auf einer
## Kopie des Environments: Die Szene teilt es sonst mit der nächsten Runde.
func _apply_mood() -> void:
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if env_node == null or env_node.environment == null or _map_id == "hof":
		return
	var env := env_node.environment.duplicate() as Environment
	match _map_id:
		"wald":
			env.fog_light_color = Color(0.62, 0.74, 0.6)
			env.fog_density *= 1.2
			env.ambient_light_color = Color(0.42, 0.5, 0.42)
			if sun:
				sun.light_color = Color(1.0, 0.95, 0.8)
				sun.light_energy = 0.95
		"stadt":
			env.fog_light_color = Color(0.78, 0.8, 0.84)
			env.ambient_light_color = Color(0.52, 0.52, 0.56)
			if sun:
				sun.light_color = Color(1.0, 0.97, 0.92)
	env_node.environment = env


# --- Effekte -------------------------------------------------------------------------

func _burst(pos: Vector3, amount: int, color: Color, size: float, lifetime := 0.7) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, 0.5, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	p.mesh = mesh
	_effects.add_child(p)
	p.global_position = pos
	p.emitting = true
	_after(lifetime + 0.5, p.queue_free)


func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD -----------------------------------------------------------------------------

func _build_hud() -> void:
	_blind = ColorRect.new()
	_blind.color = PartyTheme.INK
	_blind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blind.visible = false
	_hud.add_child(_blind)
	_blind_label = _make_label(34, Color.WHITE)
	PartyTheme.make_title(_blind_label, 38, Color.WHITE)
	_blind_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blind.add_child(_blind_label)

	_crosshair = _make_label(26, Color(1, 1, 1, 0.85))
	_crosshair.text = "+"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-20, -20)
	_crosshair.custom_minimum_size = Vector2(40, 40)
	_hud.add_child(_crosshair)

	_center_label = _make_label(36, Color(1, 0.85, 0.35))
	PartyTheme.make_title(_center_label, 38)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -190)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_hint_label = _make_label(19, PartyTheme.SOFT)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, HudKit.BELOW_ROUND)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)

	var kit := HudKit.make(self)
	_clock = HudKit.Clock.new("Gleich geht's los") # loc
	kit.add(_clock, HudKit.TOP)
	_heads = HudKit.Heads.new() # wer noch versteckt ist; Sucher und Gefundene sind durchgestrichen
	_heads.head = 34.0
	_heads.max_width = 520.0
	kit.add(_heads, HudKit.TOP, Vector2(0, 80))
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 264.0 if is_team_mode() else 240.0 # „Team Turquoise“ ist breit
	kit.add(_board, HudKit.TOP_RIGHT)
	_warning = WhistleWarning.new()
	kit.add(_warning, HudKit.BOTTOM, Vector2(0, -46)) # über der Hinweiszeile
	_update_scores()


## Punktetafel (Lupe = sucht) und Kopfreihe der Versteckten.
func _update_scores() -> void:
	if _board == null:
		return
	var extra := {}
	for id in players:
		extra[id] = { "marks": [[_draw_lens, SEEKER_COLOR.lightened(0.3)]] if _seekers.has(id) else [] }
	if is_team_mode():
		for id in players:
			extra[id]["value"] = Loc.decimal("%.1f" % _points.get(id, 0))
		var rows: Array = range(teams.size()).map(func(i: int) -> Dictionary:
			return { "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i), "score": _team_scores[i],
					"value": Loc.decimal("%.1f" % _team_scores[i]) })
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"] if a["score"] != b["score"] else a["team"] < b["team"])
		_board.set_rows(HudKit.Scores.rows(self, _points, true, extra), rows)
	else:
		_board.show_scores(self, _points, true, extra)
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _hiders.has(id)))


static func _draw_lens(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	node.draw_line(at + Vector2(0.1, 0.1) * radius, at + Vector2.ONE * radius, color, radius * 0.42)
	node.draw_circle(at - Vector2.ONE * radius * 0.22, radius * 0.75, color)
	node.draw_circle(at - Vector2.ONE * radius * 0.22, radius * 0.45, HudKit.PANEL_FILL)


func _update_hud() -> void:
	var own := local_id()
	var phase := ""
	match _state:
		State.HIDE: phase = Loc.t("Verstecken", "Phase")
		State.SEEK: phase = Loc.t("Suchen", "Phase")
		State.END, State.DONE: phase = tr("Ende")
		_: phase = tr("Gleich geht's los")
	_clock.set_time(_time_left)
	_clock.set_caption(phase)
	_board.title = tr("Durchgang %d von %d") % [maxi(1, _round), _rounds_total]
	var blind := _state == State.HIDE and (_seekers.has(own) or is_team_mode() and get_team_of(own) == _seeking_team())
	_blind.visible = blind
	if blind:
		_blind_label.text = tr("Augen zu!\nDie anderen verstecken sich …  %d") % ceili(_time_left)
	var playing := _hiders.has(own) or _seekers.has(own)
	_warning.set_left(_hint_left, _state == State.SEEK and _hiders.has(own) and _hint_left <= HINT_WARNING and _hint_left < _time_left)
	_crosshair.visible = _state in [State.HIDE, State.SEEK] and not blind and (playing or not is_team_mode())
	_crosshair.add_theme_color_override("font_color",
			Color(1, 0.4, 0.35) if _seekers.has(own) and _tap_cooldown > TAP_COOLDOWN else Color(1, 1, 1, 0.85))
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _state in [State.PREP, State.HIDE, State.SEEK] and (playing or not is_team_mode()):
		_hint_label.text = "Klicken, um zu spielen"
	elif _hiders.has(own) and _state in [State.PREP, State.HIDE, State.SEEK]:
		if _aim_kind >= 0:
			_hint_label.text = Keybinds.fill(tr("{interact}: verwandeln in %s")) % tr(Props.info(_aim_kind)["name"])
		elif _disguise.has(own):
			_hint_label.text = Keybinds.fill(tr("Du bist: %s  ·  Objekt anschauen + {interact}: anderes Objekt")) % tr(Props.info(_disguise[own])["name"])
		else:
			_hint_label.text = Keybinds.fill(tr("Schau ein Objekt an und drück {interact}, um dich zu verwandeln"))
		if _state == State.SEEK:
			_hint_label.text += "  ·  " + (Keybinds.fill(tr("{whistle}: laut pfeifen (+%d)")) % WHISTLE_POINTS if _whistle_left <= 0.0
					else tr("Pfeifen in %d s") % ceili(_whistle_left))
	elif _seekers.has(own) and _state == State.SEEK:
		_hint_label.text = Keybinds.fill(tr("{primary}: verdächtiges Objekt antippen (aus der Nähe)"))
	elif _state in [State.HIDE, State.SEEK] and is_team_mode() and is_participant() and not blind:
		_hint_label.text = Keybinds.fill(tr("Du bist raus  ·  {spectate_prev} / {spectate_next}: wechseln") if _was_hiding
				else tr("Du setzt diesen Durchgang aus  ·  {spectate_prev} / {spectate_next}: wechseln"))
	else:
		_hint_label.text = ""


func _flash_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_after(seconds, func() -> void:
		if _center_label.text == text:
			_center_label.text = "")


func _add_feed(text: String) -> void:
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Vorwarnung für Versteckte: Gleich pfeift man von selbst. Der Balken läuft ab, die letzten drei Sekunden ticken.
class WhistleWarning extends HudKit.Widget:
	var _left := 0.0

	func _init() -> void:
		super()
		size = Vector2(250, 50)
		visible = false

	func set_left(left: float, shown: bool) -> void:
		if shown and visible and ceili(left) < ceili(_left) and ceili(left) in [1, 2, 3]:
			Sfx.play("lampe_tick", -14.0, 0.0, self)
		_left = left
		visible = shown
		touch()

	func text() -> String:
		return Loc.t("Du pfeifst gleich: %d s") % maxi(1, ceili(_left))

	func _draw() -> void:
		var hot := HudKit.RED if _left <= 2.0 else PartyTheme.GOLD
		draw_style_box(HudKit.Draw.panel(Color(hot, 0.9)), Rect2(Vector2.ZERO, size))
		HudKit.Draw.title(self, Vector2(8, 27), text(), 19, hot, size.x - 16, HORIZONTAL_ALIGNMENT_CENTER)
		draw_style_box(HudKit.Draw.flat(Color(1, 1, 1, 0.15), 3), Rect2(14, 36, size.x - 28, 6))
		var share := clampf(_left / HINT_WARNING, 0.0, 1.0)
		if share > 0.02:
			draw_style_box(HudKit.Draw.flat(hot, 3), Rect2(14, 36, (size.x - 28) * share, 6))
