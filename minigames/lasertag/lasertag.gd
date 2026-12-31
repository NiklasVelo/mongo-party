extends Minigame
## Lasertag: Ego-Perspektive in einer Neon-Arena voller Wände und Fenster. Jeder hat
## 3 Leben (keine Regeneration); wer den letzten Treffer setzt, bekommt einen Punkt. Der
## Getroffene taucht kurz darauf woanders mit vollen Leben wieder auf. Ein Durchgang von 2,5 Minuten. Solo oder Team (kein Eigenbeschuss).
##
## Server: wählt Startplätze, prüft jeden Schuss per Strahl, zählt Punkte.
## Clients: steuern ihre Figur (client-autoritativ) und schicken Schüsse.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const BotLevel := preload("res://core/bot_level.gd")
const LaserMap := preload("res://minigames/lasertag/laser_map.gd")
const LaserHud := preload("res://minigames/lasertag/laser_hud.gd")
const Energiekern := preload("res://minigames/lasertag/energiekern.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Teams := preload("res://core/teams.gd")

const GAME_TIME := 150.0
const MAG_SIZE := 15
const SHOT_COOLDOWN := 0.2
const RELOAD_TIME := 2.0
const MAX_LIVES := 3
## Mutation „Ein Treffer“: jeder Treffer schaltet sofort aus
const ONE_HIT := "ein_treffer"
## Mutation „Energiekern“: Regeln in energiekern.gd
const CORE := "energiekern"
const PROTECT_TIME := 0.5
## Zeit vom Treffer bis zum Wiederauftauchen
const RESPAWN_TIME := 1.5
const EYE_HEIGHT := 1.6
const EYE_HEIGHT_CROUCH := 1.15
const MOUSE_SENSITIVITY := 0.0025
const SHOT_RANGE := 120.0
const HITBOX_LAYER := 4
## So lange nach dem Auftauchen gilt der Startplatz als Position (die echte ist noch unterwegs).
const SPAWN_SETTLE := 0.6

## So viele Physikschritte gilt der Weg eines Testbots höchstens, dann sucht er neu.
const BOT_PATH_TICKS := 120

enum State { WAITING, PLAY, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _map_root: Node3D = $Map
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _map := LaserMap.new()
var _state := State.WAITING
var _time_left := GAME_TIME
var _alive: Array[int] = []
## Gruppe (Spieler-ID bzw. Team-Index) -> Punkte
var _points: Dictionary = {}
var _hitboxes: Dictionary = {}
## Peer-ID -> übrige Treffer bis zum Ausscheiden
var _lives: Dictionary = {}
## Peer-ID -> Nummer des aktuellen Lebens (verwirft veraltete Verzögerungen)
var _life: Dictionary = {}
var _core: Energiekern # nur mit der Mutation CORE, sonst null

# Lokal
var _camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _eye := EYE_HEIGHT
var _ammo := MAG_SIZE
var _reload_left := 0.0
var _cooldown := 0.0
var _kick := 0.0
var _bob_time := 0.0
var _spectate_index := 0
var _viewmodel: Node3D
var _crosshair: LaserHud.Cross
var _clock: HudKit.Clock
var _cells: LaserHud.Cells
var _hearts: LaserHud.Lives
var _fx: Fx
var _center_label: Label
var _hint_label: Label
var _board: HudKit.Board
var _hit_flash: ColorRect
var _feed: VBoxContainer

# Nur Server
var _spawn_all := false
var _pending_shots: Array = []
var _next_shot: Dictionary = {}
var _respawn: Dictionary = {} # Peer-ID -> Restzeit
var _spawned: Dictionary = {} # Peer-ID -> [Position, Zeitpunkt in ms]

# Nur Testbots
var _bot_target: PlayerAvatar
var _bot_sees := false
var _bot_think := 0.0
var _bot_goal := Vector3.ZERO # letzte bekannte Position des Gegners oder Suchpunkt
var _bot_has_goal := false
var _bot_path := PackedVector2Array() # noch zu gehende Punkte, der erste ist der nächste
var _bot_path_goal := Vector3.INF
var _bot_path_age := 0 # Physikschritte seit der letzten Suche


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	# Arena passend zur Spielerzahl (alle Rechner kennen dieselbe Liste, bauen also dieselbe)
	_map = LaserMap.new(p_players.size())
	_map.build(_map_root, not NetworkManager.is_dedicated_server())
	for group: int in _groups():
		_points[group] = 0
	# Vorläufige Plätze (auf allen Rechnern gleich); die echten wählt der Server beim Start.
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	var spawns := _map.spawn_points
	for i in p_players.size():
		var pos := spawns[i * spawns.size() / p_players.size()]
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorhersagen (Standard Hybrid); Treffer zählen dort, wo der Schütze sie sieht
	_avatars.use_remote_motion("lasertag")
	_avatars.use_rewind("lasertag")
	_avatars.limit_movement(func(_id: int) -> float: return PlayerAvatar.SPEED)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		avatar.face_camera = true
		avatar.can_crouch = true
		avatar.step_sound = "schritt_dumpf"
		avatar.step_volume_db = -10.4
		avatar.character.set_name_visible(false) # würde hinter Wänden alles verraten
		_add_hitbox(id, avatar)
		if id != local_id():
			_add_held_pistol(avatar)
	var own := _avatars.local_avatar
	if own:
		own.hide_model = true
		_yaw = own.facing
		if own.bot:
			own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 78.0
		_camera.far = 160.0
		add_child(_camera)
		_camera.make_current()
		_build_viewmodel()
		_build_hud()
		_camera.global_position = Vector3(0, 45, 40)
		_camera.rotation = Vector3(-0.9, 0, 0)
		_update_camera(0.0)
	if has_mutation(CORE):
		_core = Energiekern.make(self)


func start() -> void:
	_state = State.PLAY
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.play("gong", -8.0)
	# 12,4 dB leiser abgemischt als die Rennmusik; läuft im Hintergrund bewusst 10,4 dB leiser als diese
	MinigameMusic.play(self, MinigameMusic.LASERTAG, 2.0, 10.0)
	_spawn_all = is_server() # im nächsten Physik-Schritt (Sichtprüfung per Strahl)


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	_respawn.erase(id)
	var left: Array = []
	for other: int in _avatars.avatars:
		var group := _group_of(other)
		if not left.has(group):
			left.append(group)
	if left.size() <= 1:
		_finish_game()


## Mit mehr Spielern ist es anders schwer, deshalb je Besetzung ein eigener Rekord.
func record_variant() -> String:
	return lineup()


func force_finish() -> void:
	_finish_game()
	finish_now()


func _process(delta: float) -> void:
	if _state == State.PLAY:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		Sfx.countdown(before, _time_left, self)
		if is_server() and _time_left <= 0.0:
			_finish_game()
	if _camera:
		_local_tick(delta)


func _physics_process(delta: float) -> void:
	_update_hitbox_heights()
	_bot_look(delta)
	if not is_server():
		return
	if _spawn_all:
		_spawn_all = false
		var order := players.duplicate()
		order.shuffle()
		for id: int in order:
			if _avatars.get_avatar(id):
				_spawn_player(id)
	for shot: Array in _pending_shots:
		_server_shot(shot[0], shot[1], shot[2], shot[3])
	_pending_shots.clear()
	if _state != State.PLAY:
		return
	for id: int in _respawn.keys():
		_respawn[id] -= delta
		if _respawn[id] <= 0.0:
			_respawn.erase(id)
			_spawn_player(id)


# --- Gruppen (Spieler solo, Teams im Team-Modus) -----------------------------------

func _max_lives() -> int:
	return 1 if has_mutation(ONE_HIT) else MAX_LIVES


func is_playing() -> bool:
	return _state == State.PLAY


func is_alive(id: int) -> bool:
	return _alive.has(id) and _avatars.get_avatar(id) != null


func _groups() -> Array:
	if is_team_mode():
		return range(teams.size())
	return players.duplicate()


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _group_name(group: int) -> String:
	return Loc.render(group_label(group))


func _color_of(id: int) -> Color:
	return Teams.team_color(get_team_of(id)) if is_team_mode() else NetworkManager.get_player_color(id)


# --- Server: Auftauchen ----------------------------------------------------------------

func _spawn_player(id: int) -> void:
	var pos := _choose_spawn(id)
	_spawned[id] = [pos, Time.get_ticks_msec()]
	var facing := _open_direction(pos)
	_avatars.allow_jump(id, pos)
	_on_spawn(id, pos, facing)
	rpc_clients(&"_rpc_spawn", id, pos, facing)


## Position eines Spielers; gleich nach dem Auftauchen der Startplatz.
func _position_of(id: int) -> Vector3:
	if _spawned.has(id) and Time.get_ticks_msec() - int(_spawned[id][1]) < int(SPAWN_SETTLE * 1000.0):
		return _spawned[id][0]
	return _avatars.get_avatar(id).global_position


## Der Startplatz, der am weitesten vom nächsten anderen Spieler entfernt ist und den gerade
## niemand sieht. Sehen sie alle Plätze, zählt nur die Entfernung.
func _choose_spawn(id: int) -> Vector3:
	var others: Array[Vector3] = []
	for other in _alive:
		if other != id and _avatars.get_avatar(other):
			others.append(_position_of(other))
	var ranked: Array = []
	for p in _map.spawn_points:
		var nearest := 1000.0
		for o in others:
			nearest = minf(nearest, p.distance_to(o))
		ranked.append([nearest + randf() * 0.01, p])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for entry: Array in ranked:
		if not others.any(func(o: Vector3) -> bool: return _sees_spot(o, entry[1])):
			return entry[1]
	return ranked[0][1]


## Kann jemand, der bei from steht, eine Figur bei spot (teilweise) sehen?
func _sees_spot(from: Vector3, spot: Vector3) -> bool:
	var eye := from + Vector3.UP * EYE_HEIGHT
	var to := spot - from
	var side := Vector3(-to.z, 0, to.x).normalized() * 0.4
	for height: float in [0.2, 1.0, 1.75]:
		for offset: Vector3 in [Vector3.ZERO, side, -side]:
			if not _blocked(eye, spot + offset + Vector3.UP * height):
				return true
	return false


func _blocked(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Blickrichtung mit der weitesten freien Sicht (nicht direkt vor eine Wand schauen).
func _open_direction(pos: Vector3) -> float:
	var eye := pos + Vector3.UP * EYE_HEIGHT
	var best := 0.0
	var best_length := -1.0
	var offset := randf() * TAU
	for i in 12:
		var angle := offset + TAU * i / 12.0
		var dir := Vector3(-sin(angle), 0, -cos(angle))
		var query := PhysicsRayQueryParameters3D.create(eye, eye + dir * 40.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var length := 40.0 if hit.is_empty() else eye.distance_to(hit["position"])
		if length > best_length:
			best_length = length
			best = angle
	return best


# --- Server: Schüsse -------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot(origin: Vector3, dir: Vector3, claims: Array) -> void:
	if is_server():
		_pending_shots.append([get_sender_id(), origin, dir, claims])


## claims: wo der Schütze die anderen gerade sah (AvatarSync.view_claims).
func _server_shot(id: int, origin: Vector3, dir: Vector3, claims: Array = []) -> void:
	if _state != State.PLAY or not _alive.has(id) or _avatars.get_avatar(id) == null \
			or not origin.is_finite() or not dir.is_finite() or dir.is_zero_approx():
		return
	# Feuerrate prüfen; etwas Spielraum, weil Pakete gebündelt ankommen können
	var now := Time.get_ticks_msec() / 1000.0
	var next: float = _next_shot.get(id, 0.0)
	if now < next - SHOT_COOLDOWN:
		return
	_next_shot[id] = maxf(now, next) + SHOT_COOLDOWN * 0.95
	var eye := _position_of(id) + Vector3.UP * EYE_HEIGHT
	if origin.distance_to(eye) > 4.0 and not _avatars.is_near(id, origin - Vector3.UP * EYE_HEIGHT, 4.0):
		origin = eye # unplausibler Startpunkt
	var end := origin + dir.normalized() * SHOT_RANGE
	# Durch Teamkollegen geht der Strahl hindurch
	var mates := _hitboxes.keys().filter(func(other: int) -> bool: return _group_of(other) == _group_of(id))
	var hit := _avatars.cast_shot(id, origin, end, claims, _hitboxes, _hitbox_size, mates)
	var victim := -1
	if not hit.is_empty():
		end = hit["position"]
		victim = hit["id"]
	if not _alive.has(victim):
		victim = -1
	_on_shot(id, origin, end)
	rpc_clients(&"_rpc_shot", id, origin, end)
	var power := _core.power_of(id) if _core else 1
	if victim >= 0 and int(_lives.get(victim, _max_lives())) > power:
		var left := int(_lives.get(victim, _max_lives())) - power
		_on_damage(victim, id, left)
		rpc_clients(&"_rpc_damage", victim, id, left)
	elif victim >= 0:
		_points[_group_of(id)] = int(_points.get(_group_of(id), 0)) + 1
		_respawn[victim] = RESPAWN_TIME
		_on_hit(victim, id, _points.duplicate())
		rpc_clients(&"_rpc_hit", victim, id, _points)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	if all_players_present(): # sonst wäre es ein Gegner weniger oder vorzeitig zu Ende
		for group: int in _points:
			report_record(teams[group] if is_team_mode() else [group], _points[group])
	var ranking: Array
	if is_team_mode():
		var scores: Array = []
		for t in teams.size():
			scores.append(_points.get(t, 0))
		ranking = make_team_ranking(scores)
	else:
		ranking = make_ranking(_points)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var text := winner_message(winner_labels(best))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish_after(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_spawn(id: int, pos: Vector3, facing: float) -> void:
	_on_spawn(id, pos, facing)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(shooter: int, origin: Vector3, end: Vector3) -> void:
	_on_shot(shooter, origin, end)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(victim: int, shooter: int, left: int) -> void:
	_on_damage(victim, shooter, left)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(victim: int, shooter: int, points: Dictionary) -> void:
	_on_hit(victim, shooter, points)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_spawn(id: int, pos: Vector3, facing: float) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null or _state == State.DONE:
		return
	if not _alive.has(id):
		_alive.append(id)
	_life[id] = int(_life.get(id, 0)) + 1
	var life: int = _life[id]
	_lives[id] = _max_lives()
	_set_hitbox(id, false)
	avatar.forced_anim = ""
	if avatar.is_local:
		avatar.visible = true
		avatar.teleport(pos, facing)
		avatar.controls_enabled = true
		_yaw = facing
		_pitch = 0.0
		_ammo = MAG_SIZE
		_reload_left = 0.0
		_cooldown = 0.0
		_bot_path.clear()
		if life > 1:
			Sfx.play("verwandeln", -16.0)
		if _center_label:
			_center_label.text = "Los!" if life == 1 else ""
			_after(1.0, func() -> void:
				if _center_label.text == "Los!":
					_center_label.text = "")
	else:
		# Erst zeigen, wenn die neue Position übers Netz da ist
		_after(0.25, func() -> void:
			if _life.get(id, 0) == life and is_instance_valid(avatar):
				avatar.visible = true)
	avatar.character.set_glow(Color(0.5, 0.8, 1.0), 0.9)
	# Schutzzeit: so lange gibt es keine Trefferzone
	_after(PROTECT_TIME, func() -> void:
		if _life.get(id, 0) == life and is_instance_valid(avatar):
			avatar.character.set_glow(Color.BLACK, 0.0)
			if _alive.has(id):
				_set_hitbox(id, true))


func _on_shot(shooter: int, origin: Vector3, end: Vector3) -> void:
	if _camera == null:
		return
	var from := origin + Vector3.DOWN * 0.25
	if shooter == local_id():
		from = _camera.global_transform * Vector3(0.2, -0.16, -0.7)
	else:
		Sfx.play_at("laser", from, -5.0, 14.0) # eigener Schuss klingt schon beim Abdrücken
	_spawn_beam(from, end, _color_of(shooter))
	_fx.splinters(end, _color_of(shooter).lightened(0.3), 5, 0.45)


## Treffer, aber noch nicht ausgeschieden.
func _on_damage(victim: int, shooter: int, left: int) -> void:
	_lives[victim] = left
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		# Getroffene Figur leuchtet kurz rot auf
		var life: int = _life.get(victim, 0)
		avatar.character.set_glow(Color(1.0, 0.15, 0.2), 1.2)
		_after(0.15, func() -> void:
			if _life.get(victim, 0) == life and is_instance_valid(avatar):
				avatar.character.set_glow(Color.BLACK, 0.0))
		if victim != local_id():
			Sfx.play_at("laser_treffer", avatar.global_position + Vector3.UP, -10.0, 12.0, 0.05, 1.5)
	if _camera == null:
		return
	if victim == local_id():
		Sfx.play("laser_treffer", -12.0, 0.0, null, 1.5)
		_flash(0.22)
	elif shooter == local_id():
		Sfx.play("fund", -18.0, 0.0, null, 1.3)
		_crosshair.hit(false)


## Bildschirm kurz rot.
func _flash(strength: float) -> void:
	_hit_flash.color.a = strength
	_hit_flash.create_tween().tween_property(_hit_flash, "color:a", 0.0, 0.5)


func _on_hit(victim: int, shooter: int, points: Dictionary) -> void:
	_points = points
	_lives[victim] = 0
	_alive.erase(victim)
	_set_hitbox(victim, false)
	var life: int = _life.get(victim, 0)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		avatar.character.set_glow(Color.BLACK, 0.0)
		var shooter_avatar: PlayerAvatar = _avatars.get_avatar(shooter)
		if DeathAnimation.play_avatar(avatar, true,
				shooter_avatar.global_position if shooter_avatar else Vector3.INF):
			avatar.visible = false # die Leiche liegt an seiner Stelle
		if victim != local_id():
			Sfx.play_at("laser_treffer", avatar.global_position + Vector3.UP, -6.0, 12.0)
		_after(0.5, func() -> void:
			if _life.get(victim, 0) == life and not _alive.has(victim) and is_instance_valid(avatar):
				avatar.visible = false)
	if _feed == null:
		return
	_add_feed("%s  →  %s" % [get_player_name(shooter), get_player_name(victim)])
	_update_scores()
	if victim == local_id():
		_reload_left = 0.0
		Sfx.play("laser_treffer", -8.0)
		_center_label.text = tr("Ausgeschaltet von %s!") % get_player_name(shooter)
		_flash(0.4)
	elif shooter == local_id():
		Sfx.play("fund", -14.0)
		_crosshair.hit(true)
		var text := tr("%s ausgeschaltet!") % get_player_name(victim)
		_center_label.text = text
		_after(0.9, func() -> void:
			if _center_label.text == text:
				_center_label.text = "")


func _on_player_left(id: int) -> void:
	_alive.erase(id)
	_avatars.remove(id)
	_hitboxes.erase(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	if _core:
		_core.stop()
	Sfx.play("gong", -8.0)
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = Loc.render(text)


# --- Lokal: Kamera, Waffe, Eingabe -------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENSITIVITY * Settings.mouse("first_person")
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if can_capture_mouse():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				_cooldown = maxf(_cooldown, SHOT_COOLDOWN) # dieser Klick schießt nicht
			return
	if event.is_action_pressed("reload"):
		_start_reload()


func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id)


func _local_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_ammo = MAG_SIZE
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _yaw
	_update_camera(delta)
	# Maustaste halten = Dauerfeuer
	if own and own.bot:
		if _bot_sees:
			_try_shoot()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("primary"):
		_try_shoot()
	_update_viewmodel(delta)
	_update_hud()


func _update_camera(delta: float) -> void:
	var own := _avatars.local_avatar
	if own:
		# Nach einem Treffer bleibt der Blick an Ort und Stelle
		if not _own_alive() and _state != State.WAITING:
			return
		var target := EYE_HEIGHT_CROUCH if own.crouching else EYE_HEIGHT
		_eye = lerpf(_eye, target, 1.0 - exp(-14.0 * delta)) if delta > 0.0 else target
		_camera.global_position = own.global_position + Vector3.UP * _eye
		_camera.rotation = Vector3(_pitch, _yaw, 0)
		return
	# Zuschauer: einem Spieler über die Schulter schauen, Q/E wechselt
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var ids: Array = _avatars.avatars.keys()
	if ids.is_empty() or _state == State.WAITING:
		return
	var id: int = ids[posmod(_spectate_index, ids.size())]
	show_spectating(id)
	if not _alive.has(id):
		return
	var avatar := _avatars.get_avatar(id)
	var back := Vector3(sin(avatar.facing), 0, cos(avatar.facing))
	_camera.global_position = avatar.global_position + Vector3.UP * 2.2 + back * 1.8
	_camera.rotation = Vector3(-0.2, avatar.facing, 0)


func _try_shoot() -> void:
	if _state != State.PLAY or not _own_alive() or _cooldown > 0.0 or _reload_left > 0.0:
		return
	if _ammo <= 0:
		_start_reload()
		return
	_ammo -= 1
	_cooldown = SHOT_COOLDOWN
	_kick = 1.0
	_crosshair.shot()
	Sfx.play("laser", -13.0, 0.04)
	var dir := -_camera.global_basis.z
	rpc_server(&"_rpc_shoot", _camera.global_position, dir, _avatars.view_claims(_camera.global_position, dir))
	if _ammo == 0:
		_start_reload()


func _start_reload() -> void:
	if _state != State.PLAY or _reload_left > 0.0 or _ammo >= MAG_SIZE or not _own_alive():
		return
	_reload_left = RELOAD_TIME
	Sfx.play("laser_laden", -14.0)


# --- Testbots --------------------------------------------------------------------------

## Nächsten sichtbaren Gegner suchen (Raycast gegen das Level) und auf ihn zielen. Sieht der Bot
## niemanden, läuft er zur letzten bekannten Position und danach zu zufälligen Startpunkten.
## Reaktionszeit und Zielfehler hängen von --bot-staerke ab.
func _bot_look(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not own.bot or not _own_alive() or _state != State.PLAY:
		_bot_sees = false
		return
	var eye := own.global_position + Vector3.UP * EYE_HEIGHT
	_bot_think -= delta
	if _bot_think <= 0.0:
		_bot_think = 0.2
		_bot_target = null
		for id in _alive:
			var other := _avatars.get_avatar(id)
			if other == null or _group_of(id) == _group_of(own.player_id) or not other.visible:
				continue
			if _blocked(eye, other.global_position + Vector3.UP * 1.1):
				continue
			if _bot_target == null or other.global_position.distance_to(own.global_position) \
					< _bot_target.global_position.distance_to(own.global_position):
				_bot_target = other
	var seen := is_instance_valid(_bot_target) and _bot_target.visible \
			and not _blocked(eye, _bot_target.global_position + Vector3.UP * 1.1)
	if seen and not _bot_sees:
		_cooldown = maxf(_cooldown, BotLevel.reaction(0.5)) # Reaktionszeit
	_bot_sees = seen
	if seen:
		_bot_goal = _bot_target.global_position
		_bot_has_goal = true
		var aim := _bot_target.global_position + Vector3.UP * 1.1
		var to := aim - eye
		var wobble := Vector2(sin(Time.get_ticks_msec() / 310.0), sin(Time.get_ticks_msec() / 470.0)) \
				* BotLevel.aim_error(0.05)
		_yaw = atan2(-to.x, -to.z) + wobble.x
		_pitch = atan2(to.y, Vector2(to.x, to.z).length()) + wobble.y


func _bot_brain(pos: Vector3) -> Vector2:
	if not _own_alive():
		return Vector2.ZERO
	if _bot_sees:
		_bot_path.clear() # danach steht er woanders
		# seitlich ausweichen
		return Vector2(cos(_yaw), -sin(_yaw)) * signf(sin(Time.get_ticks_msec() / 700.0))
	if _core and _core.up:
		if not Energiekern.on_podium(_bot_goal): # einmal gewählt, bleibt er bei seiner Seite
			_bot_goal = _core.bot_goal(pos)
			_bot_has_goal = true
		return _bot_walk_to(pos, _bot_goal)
	if not _bot_has_goal or Vector2(_bot_goal.x - pos.x, _bot_goal.z - pos.z).length() < 2.0:
		# letzte Position erreicht und niemand da: nächster zufälliger Startpunkt
		_bot_goal = _map.spawn_points.pick_random()
		_bot_has_goal = true
	return _bot_walk_to(pos, _bot_goal)


## Auf dem Wegenetz der Karte Richtung goal, um Kisten und Mauern herum. Gesucht wird nur bei neuem Ziel, nach einem Kampf
## oder dem Auftauchen und sonst alle BOT_PATH_TICKS Schritte; dazwischen geht er geradeaus zum weitesten freien Punkt.
func _bot_walk_to(pos: Vector3, goal: Vector3) -> Vector2:
	var paths := _map.bot_paths()
	var at := Vector2(pos.x, pos.z)
	_bot_path_age += 1
	if _bot_path.is_empty() or _bot_path_age >= BOT_PATH_TICKS or not goal.is_equal_approx(_bot_path_goal):
		_bot_path_age = 0
		_bot_path_goal = goal
		_bot_path = paths.find(at, Vector2(goal.x, goal.z))
	while _bot_path.size() > 1 and (at.distance_to(_bot_path[0]) < 0.2 or paths.is_clear(at, _bot_path[1])):
		_bot_path.remove_at(0)
	if _bot_path.is_empty() or at.distance_to(_bot_path[0]) < 0.1:
		_bot_has_goal = false # näher kommt er nicht heran: nächstes Mal ein anderes Ziel
		return Vector2.ZERO
	return _bot_walk(Vector3(_bot_path[0].x - at.x, 0, _bot_path[0].y - at.y))


## In Richtung to laufen und dorthin schauen.
func _bot_walk(to: Vector3) -> Vector2:
	var dir := Vector2(to.x, to.z).normalized()
	if not dir.is_zero_approx():
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.y), 0.15)
	return dir


# --- Darstellung -------------------------------------------------------------------

## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


func _add_hitbox(id: int, avatar: PlayerAvatar) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 0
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
	if _hitboxes.has(id) and is_instance_valid(_hitboxes[id]):
		(_hitboxes[id] as StaticBody3D).collision_layer = HITBOX_LAYER if active else 0


## [Höhe, Radius] der Trefferzone
func _hitbox_size(_id: int, anim: String) -> Vector2:
	return Vector2(1.4 if anim.begins_with("crouch") else 1.9, 0.42)


## Geduckte Figuren haben eine niedrigere Trefferzone.
func _update_hitbox_heights() -> void:
	for id: int in _hitboxes:
		var body: StaticBody3D = _hitboxes[id]
		var avatar := _avatars.get_avatar(id)
		if not is_instance_valid(body) or avatar == null:
			continue
		var height := _hitbox_size(id, avatar.character.anim).x
		var collision: CollisionShape3D = body.get_child(0)
		(collision.shape as CapsuleShape3D).height = height
		collision.position.y = height / 2.0


func _add_held_pistol(avatar: PlayerAvatar) -> void:
	avatar.character.holds_item = true
	var pistol := Node3D.new()
	pistol.position = Vector3(0.14, 1.18, -0.5)
	avatar.character.get_node("Model").add_child(pistol)
	_build_pistol(pistol, _color_of(avatar.player_id))


## Laserpistole: helles Gehäuse, dunkler Griff, leuchtende Streifen in Spielerfarbe.
func _build_pistol(parent: Node3D, color: Color) -> void:
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.72, 0.74, 0.82)
	shell.metallic = 0.3
	shell.roughness = 0.4
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.1, 0.13)
	dark.roughness = 0.6
	var glow := _glow_material(color)
	for part: Array in [
		[Vector3(0.075, 0.1, 0.3), Vector3(0, 0, -0.1), shell, 0.0],       # Gehäuse
		[Vector3(0.05, 0.05, 0.2), Vector3(0, 0.015, -0.34), dark, 0.0],   # Lauf
		[Vector3(0.09, 0.09, 0.03), Vector3(0, 0.015, -0.28), shell, 0.0], # Kragen
		[Vector3(0.028, 0.028, 0.03), Vector3(0, 0.015, -0.45), glow, 0.0], # Mündung
		[Vector3(0.081, 0.018, 0.22), Vector3(0, 0.02, -0.1), glow, 0.0],  # Seitenstreifen
		[Vector3(0.04, 0.03, 0.12), Vector3(0, 0.065, -0.12), dark, 0.0],  # Energiezelle
		[Vector3(0.02, 0.012, 0.09), Vector3(0, 0.084, -0.12), glow, 0.0],
		[Vector3(0.055, 0.17, 0.075), Vector3(0, -0.11, 0.0), dark, 0.3],  # Griff
		[Vector3(0.02, 0.05, 0.02), Vector3(0, -0.07, -0.1), dark, 0.0],   # Abzug
	]:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.position = part[1]
		mesh.rotation.x = part[3]
		mesh.material_override = part[2]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mesh)
	# Leuchtende Spulen um den Lauf
	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.028
		torus.outer_radius = 0.042
		torus.rings = 12
		torus.ring_segments = 6
		var coil := MeshInstance3D.new()
		coil.mesh = torus
		coil.position = Vector3(0, 0.015, -0.315 - i * 0.045)
		coil.rotation.x = PI / 2.0
		coil.material_override = glow
		coil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(coil)


func _build_viewmodel() -> void:
	_viewmodel = Node3D.new()
	_camera.add_child(_viewmodel)
	if _avatars.local_avatar:
		_build_pistol(_viewmodel, _color_of(local_id()))


## Pistole bewegen: Rückstoß, Wackeln beim Laufen, Absenken beim Nachladen.
func _update_viewmodel(delta: float) -> void:
	var own := _avatars.local_avatar
	_viewmodel.visible = own != null and _own_alive()
	if not _viewmodel.visible:
		return
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	var speed := Vector2(own.velocity.x, own.velocity.z).length()
	if speed > 0.5 and own.is_on_floor():
		_bob_time += delta * speed * 1.6
	var pos := Vector3(0.22, -0.2, -0.28) + Vector3(sin(_bob_time) * 0.01, -absf(cos(_bob_time)) * 0.01, 0.05 * _kick)
	var rot := Vector3(0.15 * _kick, 0.05, 0)
	if _reload_left > 0.0:
		var t := sin(PI * (1.0 - _reload_left / RELOAD_TIME))
		pos += Vector3(-0.03, -0.08, 0) * t
		rot += Vector3(-0.4, 0.3, 0.5) * t
	var k := 1.0 - exp(-20.0 * delta)
	_viewmodel.position = _viewmodel.position.lerp(pos, k)
	_viewmodel.rotation = _viewmodel.rotation.lerp(rot, k)


func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r * 2.2 + 0.3, color.g * 2.2 + 0.3, color.b * 2.2 + 0.3) # über 1: leuchtet
	return mat


## Laserstrahl mit Funken am Ende, verblasst schnell.
func _spawn_beam(from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var mat := _glow_material(color)
	var box := BoxMesh.new()
	box.size = Vector3(0.045, 0.045, length)
	var beam := MeshInstance3D.new()
	beam.mesh = box
	var sphere := SphereMesh.new()
	sphere.radius = 0.11
	sphere.height = 0.22
	sphere.radial_segments = 12
	sphere.rings = 6
	var spark := MeshInstance3D.new()
	spark.mesh = sphere
	for node: MeshInstance3D in [beam, spark]:
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_effects.add_child(node)
	spark.global_position = to
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT
	beam.look_at_from_position((from + to) / 2.0, to, up)
	var tween := create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(beam.queue_free)
	tween.tween_callback(spark.queue_free)


func _build_hud() -> void:
	_hit_flash = ColorRect.new()
	_hit_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hit_flash.color = Color(1, 0.1, 0.2, 0)
	_hit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_hit_flash)

	_fx = Fx.of(self)
	var kit := HudKit.make(self)
	_crosshair = LaserHud.Cross.new()
	kit.add(_crosshair, HudKit.CENTER)
	_clock = HudKit.Clock.new()
	kit.add(_clock, HudKit.TOP)
	_hearts = LaserHud.Lives.new()
	kit.add(_hearts, HudKit.BOTTOM_LEFT)
	_cells = LaserHud.Cells.new()
	_cells.color = _color_of(local_id()) if is_participant() else Color.WHITE
	kit.add(_cells, HudKit.BOTTOM_RIGHT)
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 220.0
	_board.row_height = 27.0
	kit.add(_board, HudKit.TOP_RIGHT)

	_center_label = _make_label(40, Color(0.5, 0.95, 1.0))
	PartyTheme.make_title(_center_label, 38)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_center_label)

	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -110)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores()


func _update_hud() -> void:
	var playing := _own_alive() and _state == State.PLAY
	_crosshair.visible = playing
	_clock.set_time(_time_left)
	_hearts.visible = playing
	_cells.visible = playing
	if playing:
		_hearts.set_lives(int(_lives.get(local_id(), _max_lives())), _max_lives())
		_cells.set_cells(_ammo, MAG_SIZE, clampf(1.0 - _reload_left / RELOAD_TIME, 0.01, 1.0) if _reload_left > 0.0 else 0.0)
	if _avatars.local_avatar == null:
		_hint_label.text = Keybinds.fill(tr("Du schaust zu ({spectate_prev} / {spectate_next}: wechseln)"))
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _state == State.PLAY:
		_hint_label.text = "Klicken, um zu spielen"
	elif _state == State.PLAY and not playing:
		_hint_label.text = "Gleich geht es woanders weiter …"
	else:
		_hint_label.text = _core.hint() if _core else ""


func _update_scores() -> void:
	if _board == null:
		return
	var groups := _groups()
	groups.sort_custom(func(a: int, b: int) -> bool: return int(_points.get(a, 0)) > int(_points.get(b, 0)))
	var rows: Array = []
	for i in groups.size():
		var group: int = groups[i]
		var value := int(_points.get(group, 0))
		rows.append({ "id": group, "name": _group_name(group), "value": value,
				"color": Teams.team_color(group) if is_team_mode() else NetworkManager.get_player_color(group),
				"own": is_participant() and _group_of(local_id()) == group,
				"place": rows[i - 1]["place"] if i > 0 and rows[i - 1]["value"] == value else i + 1 })
	_board.set_rows(rows)


func _add_feed(text: String) -> void:
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(3.0)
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
