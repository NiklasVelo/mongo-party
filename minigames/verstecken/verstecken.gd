extends Minigame
## Verstecken (Prop Hunt) auf einem Bauernhof voller Kisten, Fässer, Heuballen & Co.
##
## Pro Durchgang sucht genau 1 Spieler, alle anderen verstecken sich.
## Versteckphase: Die Sucher sehen nichts, die anderen laufen los und verwandeln sich mit
## E in das Objekt, das sie anschauen. Suchphase: Sucher tippen mit Linksklick auf
## verdächtige Objekte. Daneben getippt = kurze Pause. Wer gefunden wird, sucht ab dann mit.
## Alle 20 s pfeift jeder Versteckte (hörbar aus seiner Richtung, dazu ein kleines
## Wölkchen) und bekommt dafür einen Bonuspunkt. Mit F kann man in der Suchphase alle 10 s selbst
## pfeifen: deutlich lauter und mit viel Rauch, dafür ein weiterer Punkt.
##
## Punkte: Bis zum Schluss versteckt +4, je Pfiff +1, gefunden +1 pro angefangene 30 s im Versteck,
## jeder Fund +2 für den Finder. Die Sucher wechseln jeden Durchgang.
##
## Netzwerk: Bewegung ist client-autoritativ (AvatarSync). Verwandeln und Fangen fragen
## beim Server an; der prüft und schickt das Ergebnis an alle.

const Props := preload("res://minigames/verstecken/props.gd")

const PREP_TIME := 3.0
const HIDE_TIME := 20.0
const SEEK_TIME := 90.0
const END_TIME := 4.0
const HINT_INTERVAL := 20.0
## Bonus für jeden Versteckten pro Pfiff
const HINT_POINTS := 1
## Selbst pfeifen (F)
const WHISTLE_COOLDOWN := 10.0
const WHISTLE_POINTS := 1
## Reichweite fürs Antippen (vom Sucher aus) und fürs Verwandeln (vom Versteckten aus)
const TAP_RANGE := 3.2
const DISGUISE_RANGE := 6.0
const TAP_COOLDOWN := 0.5
const MISS_COOLDOWN := 2.0
const HALF_SIZE := 32.0
## Unsichtbare Wand rund um den Hof: Höhe und Dicke (der Zaun ist nur 1,2 m hoch)
const WALL_HEIGHT := 40.0
const WALL_THICKNESS := 2.0
## Anzahl Objekte auf dem Hof (feste Saat, siehe _build_farm)
const PROP_COUNT := 220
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

# Server
var _timer := 0.0
var _hint_timer := 0.0
var _seek_clock := 0.0
var _whistle_at: Dictionary = {} # Peer-ID -> Zeitpunkt (ms) des letzten eigenen Pfiffs

# Lokal
var _camera: ThirdPersonCamera
var _tap_cooldown := 0.0
var _want_tap := false
var _want_disguise := false
var _aim_kind := -1
var _whistle_left := 0.0 # bis zum nächsten eigenen Pfiff
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: Label
var _blind: ColorRect
var _blind_label: Label
var _crosshair: Label
var _feed: VBoxContainer

# Testbots
var _bot_goal := Vector3.ZERO
var _bot_wait := 1.0
var _prop_spots: Array[Vector3] = []


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_build_farm()
	_rounds_total = mini(p_players.size(), 3)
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
	if not NetworkManager.is_dedicated_server():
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
	_update_disguise_transforms()
	if _camera:
		var own := _avatars.local_avatar
		if own:
			own.camera_yaw = _camera.yaw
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
			for id in _hiders:
				_points[id] = int(_points.get(id, 0)) + HINT_POINTS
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
			_set_state(State.SEEK, SEEK_TIME)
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
	var seekers: Array[int] = [present[(_round - 1) % present.size()]]
	var others := present.filter(func(id: int) -> bool: return not seekers.has(id))
	var spawn := _spawn_places(seekers, others)
	var data := { "round": _round, "seekers": seekers, "spawn": spawn, "points": _points.duplicate() }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


## Startplätze: Sucher in der Mitte, die anderen im Kreis drumherum.
func _spawn_places(seekers: Array, others: Array) -> Dictionary:
	var spawn := {}
	for i in seekers.size():
		spawn[seekers[i]] = [Vector3(i * 1.2 - 0.6 * (seekers.size() - 1), 0.05, 0), PI]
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
	_avatars.remove(id)


## Versteckter möchte sich verwandeln.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_disguise_request(kind: int) -> void:
	var id := get_sender_id()
	if not is_server() or not _hiders.has(id) or kind < 0 or kind >= Props.KINDS.size() \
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
	_points[id] = int(_points.get(id, 0)) + WHISTLE_POINTS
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
	if a == null or v == null or a.global_position.distance_to(v.global_position) > TAP_RANGE + 2.5:
		return
	_points[catcher] = int(_points.get(catcher, 0)) + 2
	_points[victim] = int(_points.get(victim, 0)) + ceili(_seek_clock / 30.0)
	NetworkManager.log_info("Verstecken: %s findet %s" % [get_player_name(catcher), get_player_name(victim)])
	_on_caught(victim, catcher, _points.duplicate())
	rpc_clients(&"_rpc_caught", victim, catcher, _points.duplicate())


func _end_round() -> void:
	for id in _hiders:
		_points[id] = int(_points.get(id, 0)) + 4
	var result := { "round": _round, "survivors": _hiders.duplicate(), "points": _points.duplicate() }
	NetworkManager.log_info("Verstecken: Durchgang %d – nicht gefunden: %s" % [_round,
			", ".join(_hiders.map(func(id: int) -> String: return get_player_name(id)))])
	_timer = END_TIME
	_on_round_end(result)
	rpc_clients(&"_rpc_round_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking := make_ranking(_points)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var names: Array = best.map(func(id: int) -> String: return get_player_name(id))
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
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
func _rpc_game_over(text: String, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_seekers.assign(data["seekers"])
	_hiders.clear()
	for id: int in data["spawn"]:
		if not _seekers.has(id):
			_hiders.append(id)
	for id: int in _disguise.keys():
		_set_disguise_visual(id, -1)
	_disguise.clear()
	var spawn: Dictionary = data["spawn"]
	for id: int in spawn:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.controls_enabled = false
		avatar.forced_anim = ""
		avatar.speed_factor = 1.0
		avatar.character.set_team_color(SEEKER_COLOR if _seekers.has(id) else Color.TRANSPARENT)
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			if _camera:
				_camera.yaw = spawn[id][1]
				_camera.target = avatar
				_camera.snap_to_target()
	_points = data["points"]
	_time_left = HIDE_TIME
	_bot_wait = randf_range(0.5, 2.0)
	_bot_goal = _prop_spots.pick_random() if not _prop_spots.is_empty() else Vector3.ZERO
	if _center_label:
		var own := local_id()
		if _seekers.has(own):
			_center_label.text = "Durchgang %d / %d – Du suchst!" % [_round, _rounds_total]
		elif _hiders.has(own):
			_center_label.text = "Durchgang %d / %d – Versteck dich!" % [_round, _rounds_total]
		else:
			_center_label.text = "Durchgang %d / %d" % [_round, _rounds_total]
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
				own.controls_enabled = true
	if _center_label == null:
		return
	if _state == State.HIDE:
		_center_label.text = "Lauf und versteck dich!" if _hiders.has(local_id()) else ""
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Lauf"):
				_center_label.text = "")
	elif _state == State.SEEK:
		_whistle_left = 0.0
		Sfx.play("suche", -20.0, 0.0, self)
		_center_label.text = "Die Suche beginnt!"
		_after(1.5, func() -> void:
			if _center_label.text.begins_with("Die Suche"):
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
		_center_label.text = "Du bist jetzt: %s" % Props.KINDS[kind]["name"]
		_after(1.2, func() -> void:
			if _center_label.text.begins_with("Du bist jetzt"):
				_center_label.text = "")


func _set_disguise_visual(id: int, kind: int) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var old := avatar.get_node_or_null("Disguise")
	if old:
		old.free()
	avatar.hide_model = kind >= 0
	if avatar.is_local and _camera: # als Haus weiter weg, sonst steckt die Kamera in der Wand
		var s: Vector3 = Props.KINDS[kind]["size"] if kind >= 0 else Vector3.ONE
		_camera.distance = 4.5 + maxf(0.0, maxf(s.x, s.z) - 1.5) * 1.5
	if kind >= 0:
		var visual := Props.build_visual(kind)
		visual.name = "Disguise"
		avatar.add_child(visual)
		avatar.speed_factor = 0.85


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
	if not _seekers.has(victim):
		_seekers.append(victim)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.speed_factor = 1.0
		avatar.character.set_team_color(SEEKER_COLOR)
		if _camera:
			_burst(avatar.global_position + Vector3(0, 1.0, 0), 30, Color(1.0, 0.85, 0.3), 0.16)
			Sfx.play("fund", -11.0, 0.0, self)
	if _feed:
		_add_feed("%s hat %s gefunden!" % [get_player_name(catcher), get_player_name(victim)])
		_update_scores()
		if victim == local_id():
			_center_label.text = "Gefunden! Jetzt suchst du mit."
			_after(2.0, func() -> void:
				if _center_label.text.begins_with("Gefunden"):
					_center_label.text = "")


func _on_hint(points: Dictionary, spots: Dictionary) -> void:
	_points = points
	if _camera == null:
		return
	for id: int in spots:
		if _hiders.has(id) and spots[id] is Vector3:
			var pos: Vector3 = spots[id]
			_burst(pos + Vector3(0, 1.2, 0), 8, Color(0.9, 0.95, 1.0, 0.35), 0.07, 1.1)
			_play_whistle(pos, -8.0, 7.0)
	_update_scores()
	if _hint_label and _seekers.has(local_id()):
		_add_feed("Horch! Die Versteckten pfeifen.")
	elif _hint_label and _hiders.has(local_id()):
		_add_feed("Du hast gepfiffen: +%d" % HINT_POINTS)


## Sucher hören Pfiffe lauter, weiter und deutlicher aus ihrer Richtung.
func _play_whistle(pos: Vector3, volume_db: float, reach: float) -> void:
	var seeking := _seekers.has(local_id())
	var player := Sfx.play_at("pieps", pos, volume_db + (5.0 if seeking else 0.0), reach * (1.4 if seeking else 1.0))
	if player and seeking:
		player.panning_strength = 2.0 # volle Trennung links/rechts (Standard im Projekt: halb)
		player.attenuation_filter_cutoff_hz = 20500.0 # in der Ferne nicht dumpf


## Freiwilliger Pfiff: weit zu hören und viel Rauch.
func _on_whistle(id: int, points: Dictionary, spots: Dictionary) -> void:
	_points = points
	if _camera == null:
		return
	if spots.get(id) is Vector3:
		var pos: Vector3 = spots[id]
		_burst(pos + Vector3(0, 1.0, 0), 45, Color(0.92, 0.94, 0.97, 0.55), 0.2, 2.2)
		_play_whistle(pos, 3.0, 18.0)
	_update_scores()
	if id == local_id():
		_whistle_left = WHISTLE_COOLDOWN
		_add_feed("Du hast gepfiffen: +%d" % WHISTLE_POINTS)


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_points = result["points"]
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
	if survivors.is_empty():
		_center_label.text = "Durchgang %d: Alle gefunden!" % result["round"]
	else:
		var names: Array = survivors.map(func(id: int) -> String: return get_player_name(id))
		_center_label.text = "Nicht gefunden: %s (+4)" % ", ".join(names)
	_update_scores()


func _on_game_over(text: String, winners: Array) -> void:
	_state = State.DONE
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = text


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
		if kind >= 0 and Props.KINDS[kind].has("top"): # Baumkrone, wie beim echten Baum
			var top: Array = Props.KINDS[kind]["top"]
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


func _hitbox(id: int, avatar: PlayerAvatar) -> AABB:
	var kind: int = _disguise.get(id, -1)
	var size := Vector3(0.8, 1.85, 0.8)
	if kind >= 0:
		var s: Vector3 = Props.KINDS[kind]["size"]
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
				rpc_server(&"_rpc_disguise_request", randi() % Props.KINDS.size())
			elif _state == State.SEEK and _whistle_left <= 0.0:
				_whistle_left = randf_range(10.0, 25.0)
				rpc_server(&"_rpc_whistle_request")
			return Vector2.ZERO
		var to := Vector2(_bot_goal.x - pos.x, _bot_goal.z - pos.z)
		if to.length() < 1.6:
			if _bot_wait <= 0.0:
				_bot_wait = 2.0
				rpc_server(&"_rpc_disguise_request", randi() % Props.KINDS.size())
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


# --- Bauernhof ----------------------------------------------------------------------

func _build_farm() -> void:
	# Boden (Gras) und Wege
	var G := SurfaceMaterial.Kind
	_block(Vector3(0, -0.5, 0), Vector3(HALF_SIZE * 2 + 4, 1, HALF_SIZE * 2 + 4), Color(0.45, 0.68, 0.32), G.GRASS)
	_deco(Vector3(0, 0.01, 0), Vector3(5, 0.02, HALF_SIZE * 2), Color(0.66, 0.56, 0.4), G.DIRT)
	_deco(Vector3(0, 0.012, 0), Vector3(HALF_SIZE * 2, 0.02, 4), Color(0.66, 0.56, 0.4), G.DIRT)
	_deco(Vector3(-HALF_SIZE / 2.0, 0.011, -HALF_SIZE / 2.0), Vector3(3, 0.02, HALF_SIZE), Color(0.66, 0.56, 0.4), G.DIRT)
	# Zaun ringsum
	for side in [-1.0, 1.0]:
		_block(Vector3(0, 0.6, side * HALF_SIZE), Vector3(HALF_SIZE * 2, 1.2, 0.3), Color(0.72, 0.55, 0.36), G.WOOD)
		_block(Vector3(side * HALF_SIZE, 0.6, 0), Vector3(0.3, 1.2, HALF_SIZE * 2), Color(0.72, 0.55, 0.36), G.WOOD)
	_build_boundary()
	# Gebäude als Sichtschutz: [Mitte, Größe, Wand, Dach]
	var buildings := [
		[Vector3(-20, 0, -21), Vector3(12, 6, 9), Color(0.72, 0.22, 0.18), Color(0.4, 0.3, 0.28)], # Scheune
		[Vector3(21, 0, 19), Vector3(8, 4, 7), Color(0.92, 0.88, 0.78), Color(0.5, 0.25, 0.2)], # Wohnhaus
		[Vector3(20, 0, -21), Vector3(6, 3, 5), Color(0.55, 0.42, 0.3), Color(0.35, 0.3, 0.28)], # Schuppen
		[Vector3(-21, 0, 19), Vector3(5, 2.5, 8), Color(0.6, 0.5, 0.36), Color(0.38, 0.32, 0.26)], # Stall
		[Vector3(-27, 0, 0), Vector3(4, 3, 6), Color(0.5, 0.45, 0.4), Color(0.32, 0.3, 0.3)], # Geräteschuppen
		[Vector3(27, 0, 1), Vector3(6, 4, 9), Color(0.7, 0.3, 0.2), Color(0.38, 0.3, 0.28)], # zweite Scheune
		[Vector3(-9, 0, 25), Vector3(5, 2.5, 4), Color(0.8, 0.8, 0.75), Color(0.45, 0.45, 0.5)], # Werkstatt
	]
	var blocked: Array[Rect2] = [Rect2(-4, -4, 8, 8)] # Mitte frei (Start)
	for b: Array in buildings:
		_building(b[0], b[1], b[2], b[3])
		blocked.append(Rect2(b[0].x - b[1].x / 2.0, b[0].z - b[1].z / 2.0, b[1].x, b[1].z))
	# Hühnerstall: kleinstes Haus, als Objekt gebaut, damit man sich in ihn verwandeln kann
	_prop(Props.HUT, Vector3(9, 0, 26), 0.0)
	blocked.append(Rect2(7, 24.5, 4, 3))
	# Silo (rund, hoch)
	_silo(Vector3(-8, 0, -27))
	blocked.append(Rect2(-10.5, -29.5, 5, 5))
	# Bäume
	for p in [Vector3(-4, 0, -17), Vector3(6, 0, -8), Vector3(-17, 0, 3), Vector3(16, 0, -2),
			Vector3(-6, 0, 9), Vector3(5, 0, 16), Vector3(-28, 0, -12), Vector3(28, 0, -14),
			Vector3(12, 0, -28), Vector3(-15, 0, 28), Vector3(27, 0, 28), Vector3(-27, 0, 27),
			Vector3(14, 0, 8), Vector3(-13, 0, -7)]:
		# Verschieden gedreht, sonst fiele ein Verwandelter an seiner Drehung auf
		_prop(Props.TREE, p, p.x * 1.7 + p.z * 0.9)
		blocked.append(Rect2(p.x - 0.5, p.z - 0.5, 1.0, 1.0))
	# Objekte verteilen. Feste Saat und NUR rng benutzen: Das Layout muss auf allen
	# Rechnern gleich sein (sonst stünden Versteckte hinter Objekten, die andere nicht sehen).
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var placed: Array[Vector3] = []
	var tries := 0
	while placed.size() < PROP_COUNT and tries < 8000:
		tries += 1
		var kind := rng.randi() % Props.SCATTERED
		var pos := Vector3(rng.randf_range(-HALF_SIZE + 1.5, HALF_SIZE - 1.5), 0,
				rng.randf_range(-HALF_SIZE + 1.5, HALF_SIZE - 1.5))
		# Häufchen: oft neben ein schon liegendes Objekt
		if placed.size() > 0 and rng.randf() < 0.55:
			pos = placed[rng.randi() % placed.size()] + Vector3(rng.randf_range(-2.2, 2.2), 0, rng.randf_range(-2.2, 2.2))
		var free := absf(pos.x) < HALF_SIZE - 1.0 and absf(pos.z) < HALF_SIZE - 1.0
		for r in blocked:
			if r.grow(0.8).has_point(Vector2(pos.x, pos.z)):
				free = false
		for other in placed:
			if other.distance_to(pos) < 1.5:
				free = false
		if not free:
			continue
		placed.append(pos)
		_prop(kind, pos, rng.randf() * TAU)
	_prop_spots = placed


## Unsichtbare, rundum geschlossene Wand knapp außerhalb des Zauns (ohne Mesh), damit niemand
## über den Zaun von der Karte springen kann. Die Ecken überlappen sich, es gibt keine Lücke.
func _build_boundary() -> void:
	var holder := Node3D.new()
	holder.name = "Boundary"
	_world.add_child(holder)
	var reach := HALF_SIZE + 0.3 # Außenkante des Zauns
	var length := (reach + WALL_THICKNESS) * 2.0
	var offset := reach + WALL_THICKNESS / 2.0
	for i in 4:
		var along_x := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var body := StaticBody3D.new()
		body.name = "Wall%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(length, WALL_HEIGHT, WALL_THICKNESS) if along_x \
				else Vector3(WALL_THICKNESS, WALL_HEIGHT, length)
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		body.position = Vector3(0, WALL_HEIGHT / 2.0, side * offset) if along_x \
				else Vector3(side * offset, WALL_HEIGHT / 2.0, 0)
		holder.add_child(body)


func _silo(center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center + Vector3(0, 4.5, 0)
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 2.3
	mesh.bottom_radius = 2.3
	mesh.height = 9.0
	mesh.radial_segments = 16
	mi.mesh = mesh
	mi.material_override = SurfaceMaterial.make(Color(0.75, 0.75, 0.78), SurfaceMaterial.Kind.PLASTER, 0.0)
	body.add_child(mi)
	var roof := MeshInstance3D.new()
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.2
	roof_mesh.bottom_radius = 2.5
	roof_mesh.height = 1.6
	roof_mesh.radial_segments = 16
	roof.mesh = roof_mesh
	roof.position.y = 5.3
	roof.material_override = Props.material(Color(0.45, 0.48, 0.52))
	body.add_child(roof)
	var shape := CylinderShape3D.new()
	shape.radius = 2.3
	shape.height = 9.0
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)


func _prop(kind: int, pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("prop_kind", kind)
	body.position = pos
	body.rotation.y = yaw
	body.add_child(Props.build_visual(kind))
	var size: Vector3 = Props.KINDS[kind]["size"]
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = size.y / 2.0
	body.add_child(col)
	if Props.KINDS[kind].has("top"):
		var top: Array = Props.KINDS[kind]["top"]
		var top_shape := BoxShape3D.new()
		top_shape.size = top[1]
		var top_col := CollisionShape3D.new()
		top_col.shape = top_shape
		top_col.position = top[0]
		body.add_child(top_col)
	_world.add_child(body)


func _building(center: Vector3, size: Vector3, wall: Color, roof: Color) -> void:
	_block(center + Vector3(0, size.y / 2.0, 0), size, wall,
			SurfaceMaterial.Kind.WOOD if wall.r > wall.g * 1.3 else SurfaceMaterial.Kind.PLASTER)
	_deco(center + Vector3(0, size.y + 0.25, 0), Vector3(size.x + 0.6, 0.5, size.z + 0.6), roof)
	_deco(center + Vector3(0, size.y + 0.75, 0), Vector3(size.x * 0.7, 0.5, size.z * 0.5), roof)
	# Tür und Fenster
	_deco(center + Vector3(0, 1.0, size.z / 2.0 + 0.02), Vector3(1.2, 2.0, 0.05), Color(0.3, 0.2, 0.14))
	for x in [-size.x / 3.0, size.x / 3.0]:
		_deco(center + Vector3(x, size.y * 0.6, size.z / 2.0 + 0.02), Vector3(0.9, 0.8, 0.05), Color(0.55, 0.75, 0.9))


func _block(center: Vector3, size: Vector3, color: Color, kind := -1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _surface(color, kind)
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)


## Oberflächen-Shader für große Flächen, sonst schlichtes Material
func _surface(color: Color, kind: int) -> Material:
	if kind < 0:
		return Props.material(color)
	return SurfaceMaterial.make(color, kind as SurfaceMaterial.Kind, 0.0)


func _deco(center: Vector3, size: Vector3, color: Color, kind := -1) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _surface(color, kind)
	mi.position = center
	_world.add_child(mi)


# --- Effekte -------------------------------------------------------------------------

func _burst(pos: Vector3, amount: int, color: Color, size: float, lifetime := 0.7) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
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
	_blind.color = Color(0.03, 0.03, 0.06)
	_blind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blind.visible = false
	_hud.add_child(_blind)
	_blind_label = _make_label(34, Color.WHITE)
	_blind_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blind.add_child(_blind_label)

	_crosshair = _make_label(26, Color(1, 1, 1, 0.85))
	_crosshair.text = "+"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-20, -20)
	_crosshair.custom_minimum_size = Vector2(40, 40)
	_hud.add_child(_crosshair)

	_status_label = _make_label(24, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-350, 12)
	_status_label.custom_minimum_size = Vector2(700, 0)
	_hud.add_child(_status_label)

	_center_label = _make_label(36, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -170)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_hint_label = _make_label(20, Color(0.92, 0.92, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_score_label = _make_label(20, Color(1, 0.92, 0.7))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_score_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores()


func _update_hud() -> void:
	var own := local_id()
	var phase := ""
	match _state:
		State.HIDE: phase = "Verstecken"
		State.SEEK: phase = "Suchen"
		State.END, State.DONE: phase = "Ende"
		_: phase = "Gleich geht's los"
	_status_label.text = "Durchgang %d / %d   ·   %s %d s   ·   %d versteckt" % [
			maxi(1, _round), _rounds_total, phase, ceili(_time_left), _hiders.size()]
	var blind := _state == State.HIDE and _seekers.has(own)
	_blind.visible = blind
	if blind:
		_blind_label.text = "Augen zu!\nDie anderen verstecken sich …  %d" % ceili(_time_left)
	_crosshair.visible = _state in [State.HIDE, State.SEEK] and not blind
	_crosshair.add_theme_color_override("font_color",
			Color(1, 0.4, 0.35) if _seekers.has(own) and _tap_cooldown > TAP_COOLDOWN else Color(1, 1, 1, 0.85))
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _state in [State.PREP, State.HIDE, State.SEEK]:
		_hint_label.text = "Klicken, um zu spielen"
	elif _hiders.has(own) and _state in [State.PREP, State.HIDE, State.SEEK]:
		if _aim_kind >= 0:
			_hint_label.text = Keybinds.fill("{interact}: verwandeln in %s") % Props.KINDS[_aim_kind]["name"]
		elif _disguise.has(own):
			_hint_label.text = Keybinds.fill("Du bist: %s  ·  Objekt anschauen + {interact}: anderes Objekt") % Props.KINDS[_disguise[own]]["name"]
		else:
			_hint_label.text = "Schau ein Objekt an und drück E, um dich zu verwandeln"
		if _state == State.SEEK:
			_hint_label.text += "  ·  " + (Keybinds.fill("{whistle}: laut pfeifen (+%d)") % WHISTLE_POINTS if _whistle_left <= 0.0
					else "Pfeifen in %d s" % ceili(_whistle_left))
	elif _seekers.has(own) and _state == State.SEEK:
		_hint_label.text = Keybinds.fill("{primary}: verdächtiges Objekt antippen (aus der Nähe)")
	else:
		_hint_label.text = ""


func _update_scores() -> void:
	if _score_label == null:
		return
	var ids := players.duplicate()
	ids.sort_custom(func(a: int, b: int) -> bool: return int(_points.get(a, 0)) > int(_points.get(b, 0)))
	var lines: Array[String] = ["Punkte"]
	for id: int in ids:
		var tag := "  (sucht)" if _seekers.has(id) else ""
		lines.append("%s  %d%s" % [get_player_name(id), int(_points.get(id, 0)), tag])
	_score_label.text = "\n".join(lines)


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
