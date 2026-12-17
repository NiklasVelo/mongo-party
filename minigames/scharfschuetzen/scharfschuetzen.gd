extends Minigame
## Scharfschützen: Ego-Perspektive, jeder hat ein Scharfschützengewehr (5 Schuss,
## dann nachladen). Ein Treffer reicht. Es gibt DURCHGAENGE Durchgänge; jeder läuft,
## bis nur noch ein Spieler bzw. ein Team übrig ist (oder die Zeit um ist).
## Punkte pro Durchgang: bei N Spielern/Teams bekommt Platz 1 N Punkte, Platz 2 N-1 usw.
## Wer nach allen Durchgängen die meisten Punkte hat, gewinnt.
##
## Server: verteilt Startplätze, prüft jeden Schuss per Strahl gegen Karte und
##         Trefferzonen und entscheidet über Treffer.
## Clients: steuern ihre Figur (wie immer client-autoritativ) und schicken Schüsse.

const SniperMap := preload("res://minigames/scharfschuetzen/sniper_map.gd")
const ScopeOverlay := preload("res://minigames/scharfschuetzen/scope_overlay.gd")
const Teams := preload("res://core/teams.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

const DURCHGAENGE := 3
const ROUND_TIME := 90.0
const PREP_TIME := 3.0
const END_TIME := 4.0
const MAG_SIZE := 5
const RELOAD_TIME := 2.5
## Zeit zwischen zwei Schüssen (Repetiergewehr).
const SHOT_COOLDOWN := 1.0
const FOV_NORMAL := 75.0
const FOV_SCOPE := 18.0
## Streuung ohne Zielfernrohr (Bogenmaß, ca. 3°).
const HIP_SPREAD := 0.05
const EYE_HEIGHT := 1.6
const EYE_HEIGHT_CROUCH := 1.15
const MOUSE_SENSITIVITY := 0.0025
const SCOPED_SENSITIVITY := 0.3
const SCOPED_SPEED := 0.45
const SHOT_RANGE := 250.0
## Physik-Ebene 3 ("Treffer"): Trefferzonen der Figuren.
const HITBOX_LAYER := 4
## Radius der Startgruppe eines Teams.
const TEAM_SPAWN_RADIUS := 2.5
const TEAM_SPAWN_DISTANCE := 32.0
## Schutzzeit nach dem Start eines Durchgangs: Treffer zählen nicht.
const PROTECT_TIME := 5.0
## Zone: ab ZONE_START s schrumpft sie bis ZONE_END s auf ZONE_MIN_RADIUS.
## Außerhalb verliert man Lebenspunkte (Schaden steigt mit der Zeit), bei 0 ist man raus.
const ZONE_START := 45.0
const ZONE_END := 80.0
const ZONE_START_RADIUS := 62.0
const ZONE_MIN_RADIUS := 8.0
const ZONE_DAMAGE := 14.0
const ZONE_DAMAGE_LATE := 30.0
const MAX_HEALTH := 100.0

enum State { WAITING, PREP, FIGHT, END, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _map_root: Node3D = $Map
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _map := SniperMap.new()
var _state := State.WAITING
var _round := 0
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
var _time_left := 0.0
var _zone_center := Vector3.ZERO
var _health: Dictionary = {} # Peer-ID -> Lebenspunkte gegen die Zone (Server + eigene Anzeige)
var _health_sync := 0.0
var _zone_wall: MeshInstance3D
var _zone_mat: StandardMaterial3D
var _zone_tint: ColorRect
var _health_bar: ProgressBar
var _hitboxes: Dictionary = {} # Peer-ID -> StaticBody3D

# Lokal
var _camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _scoped := false
var _eye := EYE_HEIGHT
var _ammo := MAG_SIZE
var _reload_left := 0.0
var _cooldown := 0.0
var _spectate_index := 0
## Gewehr vor der Kamera (nur die eigene Ansicht)
var _viewmodel: Node3D
var _kick := 0.0
var _bob_time := 0.0
var _scope: Control
var _crosshair: Label
var _status_label: Label
var _ammo_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: Label
var _feed: VBoxContainer

# Nur Server
var _timer := 0.0
var _last_shot: Dictionary = {}
var _pending_shots: Array = []
## Reihenfolge, in der Gruppen ausgeschieden sind (Array von Arrays)
var _out_order: Array = []

# Nur Testbots
var _bot_timer := 3.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_map.build(_map_root)
	_alive = p_players.duplicate()
	for group in _groups():
		_points[group] = 0
	# Vorläufige Startplätze (gleich auf allen Rechnern); die echten verteilt der
	# Server zu Beginn jedes Durchgangs.
	var spawns := SniperMap.spawn_points(p_players.size())
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var pos := _map.find_free(spawns[i % spawns.size()])
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorhersagen (Standard Hybrid; Treffer prüft der Server wie bisher)
	_avatars.use_remote_motion("scharfschuetzen")
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		avatar.face_camera = true
		avatar.can_crouch = true
		avatar.step_sound = "schritt_dumpf" # Wiese
		avatar.step_volume_db = -10.4
		_add_hitbox(id, avatar)
		# Namen nur über den eigenen Teamkollegen (bei Gegnern verrieten sie jedes Versteck)
		avatar.character.set_name_visible(is_team_mode() and id != local_id()
				and get_team_of(id) == get_team_of(local_id()))
		# Alle anderen halten sichtbar ein Gewehr
		if id != local_id():
			_add_held_rifle(avatar)
	var own := _avatars.local_avatar
	if own:
		own.hide_model = true # Ego-Perspektive: eigene Figur nicht sehen
		_yaw = own.facing
		if own.bot:
			own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = FOV_NORMAL
		_camera.far = 300.0
		add_child(_camera)
		_camera.make_current()
		_build_viewmodel()
		_build_hud()
		_build_zone()
		_update_camera(0.0)


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, -1)
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _state == State.FIGHT:
		_check_round_over()


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if _camera:
		_local_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE \
			and _state != State.WAITING:
		_timer -= delta
		if _timer <= 0.0:
			match _state:
				State.PREP:
					_begin_fight()
				State.FIGHT:
					_end_round()
				State.END:
					if _round >= DURCHGAENGE:
						_finish_game()
					else:
						_start_round()


func _physics_process(delta: float) -> void:
	_update_hitbox_heights()
	if is_server() and _state == State.FIGHT:
		_zone_tick(delta)
	# Schüsse im Physik-Schritt auswerten (nur dort darf der Raum abgefragt werden)
	if is_server():
		for shot: Array in _pending_shots:
			_server_shot(shot[0], shot[1], shot[2])
		_pending_shots.clear()


# --- Zone und Schutzzeit -----------------------------------------------------------

## Sekunden seit Beginn des Kampfes in diesem Durchgang
func _fight_time() -> float:
	return ROUND_TIME - _time_left if _state == State.FIGHT else 0.0


func zone_radius() -> float:
	var t := clampf((_fight_time() - ZONE_START) / (ZONE_END - ZONE_START), 0.0, 1.0)
	return lerpf(ZONE_START_RADIUS, ZONE_MIN_RADIUS, t)


func _outside_zone(pos: Vector3) -> bool:
	return Vector2(pos.x - _zone_center.x, pos.z - _zone_center.z).length() > zone_radius()


## Server: Schaden außerhalb der Zone, bei 0 Lebenspunkten raus.
func _zone_tick(delta: float) -> void:
	if _fight_time() < ZONE_START:
		return
	var late := clampf((_fight_time() - ZONE_START) / (ZONE_END - ZONE_START), 0.0, 1.0)
	var dps := lerpf(ZONE_DAMAGE, ZONE_DAMAGE_LATE, late)
	var out: Array[int] = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar == null or not _outside_zone(avatar.global_position):
			continue
		_health[id] = float(_health.get(id, MAX_HEALTH)) - dps * delta
		if _health[id] <= 0.0:
			out.append(id)
	_health_sync -= delta
	if _health_sync <= 0.0:
		_health_sync = 0.25
		_on_health(_health.duplicate())
		rpc_clients(&"_rpc_health", _health)
	for id in out:
		_eliminate(id, -1)
	if not out.is_empty():
		_check_round_over()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_health(health: Dictionary) -> void:
	_on_health(health)


func _on_health(health: Dictionary) -> void:
	_health = health


## Zone (Wand) und Schutzzeit-Leuchten anzeigen.
func _update_zone_visual() -> void:
	if _zone_wall == null:
		return
	var active := _state == State.FIGHT and _fight_time() >= ZONE_START - 5.0
	_zone_wall.visible = active
	if active:
		var r := zone_radius()
		_zone_wall.global_position = Vector3(_zone_center.x, 10.0, _zone_center.z)
		_zone_wall.scale = Vector3(r, 1.0, r)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)
		_zone_mat.albedo_color = Color(1.0, 0.25, 0.15, 0.3 + 0.12 * pulse)
	var own := _avatars.local_avatar
	var outside := own != null and _own_alive() and _state == State.FIGHT \
			and _fight_time() >= ZONE_START and _outside_zone(own.global_position)
	_zone_tint.visible = outside
	if outside:
		_zone_tint.color = Color(1, 0.15, 0.1, 0.12 + 0.08 * sin(Time.get_ticks_msec() / 150.0))
	var hp := float(_health.get(local_id(), MAX_HEALTH))
	_health_bar.visible = _own_alive() and _state == State.FIGHT and (outside or hp < MAX_HEALTH)
	_health_bar.value = hp
	# Schutzzeit: alle leuchten leicht bläulich
	var protected := _state == State.FIGHT and _fight_time() < PROTECT_TIME
	for id: int in _avatars.avatars:
		var avatar: PlayerAvatar = _avatars.avatars[id]
		if avatar.character:
			avatar.character.set_glow(Color(0.4, 0.7, 1.0), 0.6 if protected and _alive.has(id) else 0.0)


func _build_zone() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 20.0
	mesh.radial_segments = 64
	mesh.cap_top = false
	mesh.cap_bottom = false
	_zone_mat = StandardMaterial3D.new()
	_zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_zone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_zone_mat.albedo_color = Color(1.0, 0.3, 0.2, 0.2)
	mesh.material = _zone_mat
	_zone_wall = MeshInstance3D.new()
	_zone_wall.mesh = mesh
	_zone_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_wall.position = Vector3(0, -50, 0) # erst unsichtbar, aber schon gerendert
	add_child(_zone_wall)
	_zone_tint = ColorRect.new()
	_zone_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zone_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_tint.visible = false
	_hud.add_child(_zone_tint)
	_hud.move_child(_zone_tint, 0)
	_health_bar = ProgressBar.new()
	_health_bar.show_percentage = false
	_health_bar.max_value = MAX_HEALTH
	_health_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_health_bar.position = Vector2(-150, -110)
	_health_bar.custom_minimum_size = Vector2(300, 14)
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.3, 0.25)
	fill.set_corner_radius_all(5)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(5)
	_health_bar.add_theme_stylebox_override("fill", fill)
	_health_bar.add_theme_stylebox_override("background", back)
	_health_bar.visible = false
	_hud.add_child(_health_bar)


## Bot: außerhalb der (bald) schrumpfenden Zone Richtung Mitte laufen.
func _bot_brain(pos: Vector3) -> Vector2:
	if _state != State.FIGHT or _fight_time() < ZONE_START - 5.0:
		return Vector2.ZERO
	var to := Vector2(_zone_center.x - pos.x, _zone_center.z - pos.z)
	if to.length() < maxf(ZONE_MIN_RADIUS * 0.5, zone_radius() - 10.0):
		return Vector2.ZERO
	return to.normalized()


# --- Gruppen (Spieler solo, Teams im Team-Modus) -----------------------------------

func _groups() -> Array:
	if is_team_mode():
		return range(teams.size())
	return players.duplicate()


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_groups() -> Array:
	var result: Array = []
	for id in _alive:
		var group := _group_of(id)
		if not result.has(group):
			result.append(group)
	return result


func _group_name(group: int) -> String:
	return Teams.team_name(group) if is_team_mode() else get_player_name(group)


# --- Server: Ablauf ----------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	_out_order.clear()
	var spawn := _choose_spawns(_alive)
	var zone_angle := randf() * TAU
	var zone := Vector3(cos(zone_angle), 0, sin(zone_angle)) * randf_range(0.0, 16.0)
	var data := { "round": _round, "spawn": spawn, "zone": zone }
	_timer = PREP_TIME
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


## Startplätze: Teams beieinander, solo möglichst weit voneinander entfernt.
## Ergebnis: Peer-ID -> [Position, Blickrichtung]
func _choose_spawns(ids: Array[int]) -> Dictionary:
	var result := {}
	if is_team_mode():
		var start_angle := randf() * TAU
		for t in teams.size():
			var angle := start_angle + TAU * t / teams.size()
			var center := Vector3(cos(angle), 0, sin(angle)) * TEAM_SPAWN_DISTANCE
			var members: Array = teams[t].filter(func(id: int) -> bool: return ids.has(id))
			for i in members.size():
				var a := TAU * i / maxi(1, members.size())
				var pos := Vector3.ZERO
				# Schieben Hindernisse zwei auf denselben Fleck, weiter außen versuchen
				for step in 8:
					pos = _map.find_free(center + Vector3(cos(a), 0, sin(a)) * (TEAM_SPAWN_RADIUS + step))
					if result.values().all(func(other: Array) -> bool: return pos.distance_to(other[0]) > 1.2):
						break
				result[members[i]] = [pos, atan2(pos.x, pos.z)]
		return result
	# Solo: der Reihe nach den Startpunkt wählen, der am weitesten von allen bisherigen weg ist
	var points := SniperMap.spawn_points(ids.size())
	points.shuffle()
	var chosen: Array[Vector3] = []
	var order := ids.duplicate()
	order.shuffle()
	for id in order:
		var best := points[0]
		var best_distance := -1.0
		for p in points:
			if chosen.has(p):
				continue
			var nearest := INF
			for c in chosen:
				nearest = minf(nearest, p.distance_to(c))
			if nearest > best_distance:
				best_distance = nearest
				best = p
		chosen.append(best)
		var pos := _map.find_free(best)
		result[id] = [pos, atan2(pos.x, pos.z)]
	return result


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_on_fight()
	rpc_clients(&"_rpc_fight")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot(origin: Vector3, dir: Vector3) -> void:
	if is_server() and origin.is_finite() and dir.is_finite():
		_pending_shots.append([get_sender_id(), origin, dir])


func _server_shot(id: int, origin: Vector3, dir: Vector3) -> void:
	if _state != State.FIGHT or not _alive.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_shot.get(id, -100000)) < int((SHOT_COOLDOWN - 0.2) * 1000.0):
		return # zu schnell
	_last_shot[id] = now
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var eye := avatar.global_position + Vector3.UP * EYE_HEIGHT
	if origin.distance_to(eye) > 3.0:
		origin = eye # unplausibler Startpunkt
	dir = dir.normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * SHOT_RANGE, 1 | HITBOX_LAYER)
	if _hitboxes.has(id):
		query.exclude = [(_hitboxes[id] as StaticBody3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end := origin + dir * SHOT_RANGE
	var victim := -1
	if not hit.is_empty():
		end = hit["position"]
		var collider: Object = hit["collider"]
		if collider and collider.has_meta("player_id"):
			victim = collider.get_meta("player_id")
	# Kein Treffer bei Ausgeschiedenen, Teamkollegen und während der Schutzzeit
	if victim >= 0 and (not _alive.has(victim) or (is_team_mode() and get_team_of(victim) == get_team_of(id))):
		victim = -1
	if victim >= 0 and _fight_time() < PROTECT_TIME:
		victim = -1
	_on_shot(id, origin, end, victim)
	rpc_clients(&"_rpc_shot", id, origin, end, victim)
	if victim >= 0:
		_eliminate(victim, id)
		_check_round_over()


func _eliminate(victim: int, killer: int) -> void:
	var group := _group_of(victim)
	_alive.erase(victim)
	NetworkManager.log_info("Scharfschützen: %s erwischt %s" % [get_player_name(killer) if killer >= 0 else "-", get_player_name(victim)])
	if not _alive_groups().has(group):
		_out_order.append([group])
	_on_killed(victim, killer)
	rpc_clients(&"_rpc_killed", victim, killer)


func _check_round_over() -> void:
	var alive_groups := _alive_groups()
	if alive_groups.size() <= 1:
		_timer = minf(_timer, 1.0) # kurz nachwirken lassen, dann Durchgang beenden


func _end_round() -> void:
	# Plätze: Überlebende gemeinsam vorn, dann umgekehrte Ausscheide-Reihenfolge
	var placing: Array = []
	var alive_groups := _alive_groups()
	if not alive_groups.is_empty():
		placing.append(alive_groups)
	for i in range(_out_order.size() - 1, -1, -1):
		placing.append(_out_order[i])
	var group_count := 0
	for place: Array in placing:
		group_count += place.size()
	var gained := {}
	for index in placing.size():
		for group: int in placing[index]:
			var pts := group_count - index
			gained[group] = pts
			_points[group] = int(_points.get(group, 0)) + pts
	var winners: Array = placing[0] if not placing.is_empty() else []
	var result := { "round": _round, "winners": winners, "gained": gained, "points": _points.duplicate() }
	_timer = END_TIME
	_on_round_end(result)
	rpc_clients(&"_rpc_round_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking: Array
	if is_team_mode():
		var team_scores: Array = []
		for t in teams.size():
			team_scores.append(_points.get(t, 0))
		ranking = make_team_ranking(team_scores)
	else:
		ranking = make_ranking(_points)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var names: Array = []
	for id: int in best:
		var n := _group_name(_group_of(id))
		if not names.has(n):
			names.append(n)
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(shooter: int, origin: Vector3, end: Vector3, victim: int) -> void:
	_on_shot(shooter, origin, end, victim)


@rpc("authority", "call_remote", "reliable")
func _rpc_killed(victim: int, killer: int) -> void:
	_alive.erase(victim)
	_on_killed(victim, killer)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(result: Dictionary) -> void:
	_on_round_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	var spawn: Dictionary = data["spawn"]
	_alive.clear()
	for id: int in spawn:
		_alive.append(id)
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.visible = true
		avatar.forced_anim = ""
		avatar.controls_enabled = false
		_set_hitbox(id, true)
		if avatar.is_local:
			# Eigene Figur an den neuen Startplatz setzen (Bewegung ist client-autoritativ)
			avatar.global_position = spawn[id][0]
			avatar.velocity = Vector3.ZERO
			_yaw = spawn[id][1]
			_pitch = 0.0
	_ammo = MAG_SIZE
	_reload_left = 0.0
	_cooldown = 0.0
	_scoped = false
	_bot_timer = BotLevel.reaction(randf_range(2.0, 4.0))
	_zone_center = data.get("zone", Vector3.ZERO)
	_health.clear()
	for id: int in spawn:
		_health[id] = MAX_HEALTH
	_time_left = ROUND_TIME
	if _center_label:
		_center_label.text = "Durchgang %d / %d" % [_round, DURCHGAENGE]
		_update_scores(data.get("points", _points))


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	if _center_label:
		_center_label.text = "Los!"
		_after(1.0, func() -> void:
			if _state == State.FIGHT and _center_label.text == "Los!":
				_center_label.text = "")


func _on_shot(shooter: int, origin: Vector3, end: Vector3, _victim: int) -> void:
	if _camera == null:
		return
	var from := origin
	if shooter == local_id():
		# Eigener Schuss: Leuchtspur an der Gewehrmündung starten
		from = _camera.global_transform * Vector3(0.2, -0.17, -0.95)
	_spawn_tracer(from, end)
	_spawn_muzzle_flash(from)
	Sfx.play_at("gewehr", from, 0.0, 25.0)
	if shooter == local_id():
		_after(0.45, func() -> void: Sfx.play("repetieren", -16.0))


## Kurzer Mündungsblitz: helle Kugel und ein Licht, das sofort wieder ausgeht.
func _spawn_muzzle_flash(pos: Vector3) -> void:
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	flash.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(4.0, 3.0, 1.4)
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 3.0
	light.omni_range = 4.0
	flash.add_child(light)
	_effects.add_child(flash)
	flash.global_position = pos
	var tween := flash.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.08)
	tween.parallel().tween_property(flash, "scale", Vector3.ONE * 0.2, 0.08)
	tween.tween_callback(flash.queue_free)


func _on_killed(victim: int, killer: int) -> void:
	_set_hitbox(victim, false)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		var shooter: PlayerAvatar = _avatars.get_avatar(killer) if killer >= 0 else null
		if DeathAnimation.play_avatar(avatar, false, shooter.global_position if shooter else Vector3.INF):
			avatar.visible = false # die Leiche liegt an seiner Stelle
		_after(0.8, func() -> void:
			if is_instance_valid(avatar) and not _alive.has(victim):
				avatar.visible = false)
	if _feed == null:
		return
	if killer >= 0:
		_add_feed("%s  →  %s" % [get_player_name(killer), get_player_name(victim)])
	else:
		_add_feed("%s ist raus" % get_player_name(victim) + (" (Zone)" if _fight_time() >= ZONE_START else ""))
	if victim == local_id():
		_scoped = false
		_center_label.text = "Erwischt von %s!" % get_player_name(killer) if killer >= 0 \
				else ("Erwischt von der Zone!" if _fight_time() >= ZONE_START else "")
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Erwischt"):
				_center_label.text = "")
	elif killer == local_id():
		_center_label.text = "Treffer! %s ist raus." % get_player_name(victim)
		_after(1.5, func() -> void:
			if _center_label.text.begins_with("Treffer"):
				_center_label.text = "")


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_scoped = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	_points = result["points"]
	var winners: Array = result["winners"]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and winners.has(_group_of(id)):
			avatar.forced_anim = "cheer"
	if _center_label == null:
		return
	var names: Array = winners.map(func(g: int) -> String: return _group_name(g))
	if names.is_empty():
		_center_label.text = "Durchgang %d: niemand übrig" % result["round"]
	elif names.size() == 1:
		_center_label.text = "%s gewinnt Durchgang %d!" % [names[0], result["round"]]
	else:
		_center_label.text = "Zeit um! Unentschieden zwischen %s" % ", ".join(names)
	_update_scores(result["points"], result["gained"])


func _on_player_left(id: int) -> void:
	_set_hitbox(id, false)
	_avatars.remove(id)
	_hitboxes.erase(id)


func _on_game_over(text: String, winners: Array) -> void:
	_state = State.DONE
	_scoped = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = text


# --- Lokal: Kamera, Waffe, Eingabe -------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENSITIVITY * Settings.mouse("first_person") * (SCOPED_SENSITIVITY if _scoped else 1.0)
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.45, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if can_capture_mouse():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
	if event.is_action_pressed("primary") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_try_shoot()
	elif event.is_action_pressed("reload"):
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
	var can_aim := _state == State.FIGHT and _own_alive() and _reload_left <= 0.0 \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not _avatars.local_avatar or not _avatars.local_avatar.bot:
		var was_scoped := _scoped
		_scoped = can_aim and Input.is_action_pressed("aim")
		if _scoped and not was_scoped:
			Sfx.play("zoom", -12.0)
	_bot_tick(delta)
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _yaw
		own.speed_factor = SCOPED_SPEED if _scoped else 1.0
	_update_camera(delta)
	_update_viewmodel(delta)
	_update_hud()
	_update_zone_visual()


func _update_camera(delta: float) -> void:
	if _own_alive():
		var own := _avatars.local_avatar
		var eye_target := EYE_HEIGHT_CROUCH if own.crouching else EYE_HEIGHT
		_eye = lerpf(_eye, eye_target, 1.0 - exp(-14.0 * delta)) if delta > 0.0 else eye_target
		_camera.global_position = own.global_position + Vector3.UP * _eye
		_camera.rotation = Vector3(_pitch, _yaw, 0)
	else:
		# Zuschauen: hinter einem lebenden Spieler (Teamkollegen zuerst), Q/E wechselt
		var candidates: Array[int] = []
		for id in _alive:
			if is_team_mode() and get_team_of(id) == get_team_of(local_id()):
				candidates.push_front(id)
			else:
				candidates.append(id)
		if Input.is_action_just_pressed("spectate_next"):
			_spectate_index += 1
		if Input.is_action_just_pressed("spectate_prev"):
			_spectate_index -= 1
		if candidates.is_empty():
			if _avatars.local_avatar == null and _state != State.DONE:
				# Reiner Zuschauer ohne Ziel: Überblick
				_camera.global_position = Vector3(0, 45, 45)
				_camera.rotation = Vector3(-0.8, 0, 0)
			return
		var target := _avatars.get_avatar(candidates[posmod(_spectate_index, candidates.size())])
		show_spectating(candidates[posmod(_spectate_index, candidates.size())])
		if target:
			var back := Vector3(sin(target.facing), 0, cos(target.facing))
			_camera.global_position = target.global_position + Vector3.UP * 2.6 + back * 3.0
			_camera.rotation = Vector3(-0.25, target.facing, 0)
	var target_fov := FOV_SCOPE if _scoped else FOV_NORMAL
	_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-20.0 * delta)) if delta > 0.0 else target_fov


func _try_shoot() -> void:
	if _state != State.FIGHT or not _own_alive() or _cooldown > 0.0 or _reload_left > 0.0:
		return
	if _ammo <= 0:
		_start_reload()
		return
	_ammo -= 1
	_cooldown = SHOT_COOLDOWN
	var dir := -_camera.global_basis.z
	if not _scoped:
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf() * HIP_SPREAD).normalized()
	rpc_server(&"_rpc_shoot", _camera.global_position, dir)
	_pitch = clampf(_pitch + 0.035, -1.45, 1.45) # Rückstoß
	_kick = 1.0
	if _ammo == 0:
		_start_reload()


func _start_reload() -> void:
	if _reload_left > 0.0 or _ammo >= MAG_SIZE or not _own_alive():
		return
	_reload_left = RELOAD_TIME
	_scoped = false


## Nur Testbots (--bot): zielt ab und zu auf den nächsten Gegner mit freier Sichtlinie und schießt.
## Reaktionszeit und Zielfehler hängen von --bot-staerke ab. Wer hinter einer Wand steht, wird
## nicht anvisiert (der Bot wartet kurz und sucht dann neu).
func _bot_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not own.bot or _state != State.FIGHT or not _own_alive():
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(2.0, 4.0))
	var eye := own.global_position + Vector3.UP * EYE_HEIGHT
	var best: PlayerAvatar = null
	for id in _alive:
		if id == own.player_id or (is_team_mode() and get_team_of(id) == get_team_of(own.player_id)):
			continue
		var other := _avatars.get_avatar(id)
		if other == null or not _bot_can_see(eye, other.global_position + Vector3.UP * 1.1):
			continue
		if best == null or other.global_position.distance_to(own.global_position) \
				< best.global_position.distance_to(own.global_position):
			best = other
	if best == null:
		_bot_timer = 0.5 # niemand zu sehen: bald neu schauen
		return
	var to := best.global_position + Vector3.UP * 1.1 - eye
	_yaw = atan2(-to.x, -to.z) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.015)
	_pitch = atan2(to.y, Vector2(to.x, to.z).length()) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.004)
	_scoped = true
	_update_camera(0.0)
	_try_shoot()
	_scoped = false


## Freie Sichtlinie (nur Level, keine Figuren) vom Auge zum Ziel?
func _bot_can_see(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# --- Darstellung -------------------------------------------------------------------

## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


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


## Geduckte Figuren haben eine niedrigere Trefferzone (Animation kommt übers Netz).
func _update_hitbox_heights() -> void:
	for id: int in _hitboxes:
		var body: StaticBody3D = _hitboxes[id]
		var avatar := _avatars.get_avatar(id)
		if not is_instance_valid(body) or avatar == null:
			continue
		var crouched := avatar.character.anim.begins_with("crouch")
		var collision: CollisionShape3D = body.get_child(0)
		var shape: CapsuleShape3D = collision.shape
		shape.height = 1.5 if crouched else 1.9
		collision.position.y = 0.75 if crouched else 0.95


## Kleines Gewehr vor der Brust einer Figur (für die Ansicht der anderen).
func _add_held_rifle(avatar: PlayerAvatar) -> void:
	avatar.character.holds_item = true
	var rifle := Node3D.new()
	rifle.position = Vector3(0.12, 1.18, -0.42)
	var model: Node3D = avatar.character.get_node("Model")
	model.add_child(rifle)
	var metal := Color(0.16, 0.16, 0.18)
	var wood := Color(0.42, 0.26, 0.14)
	for part: Array in [
		[Vector3(0.08, 0.13, 0.32), Vector3(0, -0.03, 0.2), wood],     # Kolben
		[Vector3(0.07, 0.09, 0.34), Vector3(0, 0, -0.12), metal],      # Gehäuse
		[Vector3(0.07, 0.08, 0.3), Vector3(0, -0.012, -0.4), wood],    # Vorderschaft
		[Vector3(0.035, 0.035, 0.6), Vector3(0, 0.01, -0.7), metal],   # Lauf
		[Vector3(0.06, 0.06, 0.3), Vector3(0, 0.1, -0.12), metal],     # Zielfernrohr
	]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = _gun_material(part[2])
		mesh.mesh = box
		mesh.position = part[1]
		rifle.add_child(mesh)


func _set_hitbox(id: int, active: bool) -> void:
	if _hitboxes.has(id) and is_instance_valid(_hitboxes[id]):
		(_hitboxes[id] as StaticBody3D).collision_layer = HITBOX_LAYER if active else 0


## Scharfschützengewehr aus Quadern und Zylindern, rechts unten vor der Kamera.
func _build_viewmodel() -> void:
	_viewmodel = Node3D.new()
	_viewmodel.scale = Vector3.ONE * 0.8
	_camera.add_child(_viewmodel)
	var metal := Color(0.16, 0.16, 0.18)
	var wood := Color(0.42, 0.26, 0.14)
	var dark := Color(0.07, 0.07, 0.08)
	_gun_box(Vector3(0.07, 0.12, 0.3), Vector3(0, -0.035, 0.12), wood)      # Kolben
	_gun_box(Vector3(0.06, 0.08, 0.32), Vector3(0, 0, -0.15), metal)        # Gehäuse
	_gun_box(Vector3(0.065, 0.07, 0.3), Vector3(0, -0.012, -0.44), wood)    # Vorderschaft
	_gun_box(Vector3(0.03, 0.08, 0.05), Vector3(0, -0.07, -0.08), metal)    # Abzugsbügel
	_gun_box(Vector3(0.07, 0.016, 0.016), Vector3(0.05, 0.02, -0.04), metal) # Kammerstängel
	_gun_box(Vector3(0.04, 0.06, 0.08), Vector3(0, -0.07, -0.2), dark)      # Magazin
	_gun_cylinder(0.012, 0.5, Vector3(0, 0.012, -0.78), metal)               # Lauf
	_gun_cylinder(0.018, 0.08, Vector3(0, 0.012, -1.02), dark)               # Mündung
	_gun_cylinder(0.026, 0.3, Vector3(0, 0.075, -0.16), dark)                # Zielfernrohr
	_gun_cylinder(0.034, 0.06, Vector3(0, 0.075, -0.33), dark)               # Objektiv
	_gun_cylinder(0.03, 0.05, Vector3(0, 0.075, 0.0), dark)                  # Okular
	_gun_box(Vector3(0.02, 0.04, 0.02), Vector3(0, 0.04, -0.09), metal)     # Halterung
	_gun_box(Vector3(0.02, 0.04, 0.02), Vector3(0, 0.04, -0.23), metal)     # Halterung
	# Details: Backenauflage, Schaftkappe, Mündungsbremse, Kammerknopf, Linsen
	_gun_box(Vector3(0.072, 0.03, 0.16), Vector3(0, 0.04, 0.14), wood)      # Backenauflage
	_gun_box(Vector3(0.075, 0.13, 0.02), Vector3(0, -0.035, 0.275), dark)   # Schaftkappe
	_gun_cylinder(0.022, 0.05, Vector3(0, 0.012, -1.075), metal)             # Mündungsbremse
	_gun_box(Vector3(0.05, 0.006, 0.03), Vector3(0, 0.012, -1.075), dark)   # Schlitz der Bremse
	_gun_cylinder(0.028, 0.012, Vector3(0, 0.075, -0.265), metal)            # Ring am Fernrohr
	_gun_cylinder(0.028, 0.012, Vector3(0, 0.075, -0.055), metal)            # Ring am Fernrohr
	var knob := _gun_part_mesh(_sphere(0.016), Vector3(0.088, 0.02, -0.04), BRASS, false)
	knob.material_override = _gun_material(BRASS)
	var lens := _gun_part_mesh(_disc(0.03), Vector3(0, 0.075, -0.361), Color.WHITE, true)
	lens.material_override = _lens_material()
	var eyepiece := _gun_part_mesh(_disc(0.026), Vector3(0, 0.075, 0.026), Color.WHITE, true)
	eyepiece.material_override = _lens_material()
	# Riemen-Ösen
	_gun_box(Vector3(0.012, 0.03, 0.012), Vector3(0, -0.06, -0.52), metal)
	_gun_box(Vector3(0.012, 0.03, 0.012), Vector3(0, -0.11, 0.2), metal)


const BRASS := Color(0.8, 0.62, 0.3)
const GunWoodShader := preload("res://minigames/scharfschuetzen/gun_wood.gdshader")


func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	return mesh


func _disc(radius: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.002
	mesh.radial_segments = 16
	return mesh


## Glas der Zielfernrohr-Linse: dunkelblau, spiegelnd, mit leichtem Schimmer am Rand.
func _lens_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.1, 0.2)
	mat.metallic = 0.9
	mat.roughness = 0.05
	mat.rim_enabled = true
	mat.rim = 1.0
	mat.rim_tint = 0.2
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.45, 0.8)
	mat.emission_energy_multiplier = 0.35
	return mat


## Material je Farbe: Holz mit Maserung, Metall brüniert und leicht glänzend.
func _gun_material(color: Color) -> Material:
	if color == Color(0.42, 0.26, 0.14):
		var wood := ShaderMaterial.new()
		wood.shader = GunWoodShader
		wood.set_shader_parameter("albedo", color)
		return wood
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color == BRASS:
		mat.metallic = 0.9
		mat.roughness = 0.3
	elif color.get_luminance() < 0.25:
		mat.metallic = 0.75
		mat.roughness = 0.38 if color.get_luminance() > 0.1 else 0.55
	else:
		mat.roughness = 0.6
	return mat


func _gun_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_gun_part(mesh, pos, color, false)


func _gun_cylinder(radius: float, length: float, pos: Vector3, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	_gun_part(mesh, pos, color, true)


func _gun_part(mesh: Mesh, pos: Vector3, color: Color, along_z: bool) -> void:
	_gun_part_mesh(mesh, pos, color, along_z)


func _gun_part_mesh(mesh: Mesh, pos: Vector3, color: Color, along_z: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	if along_z:
		part.rotation.x = PI / 2.0
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override = _gun_material(color)
	_viewmodel.add_child(part)
	return part


## Gewehr bewegen: Rückstoß, Wackeln beim Laufen, Absenken beim Nachladen.
func _update_viewmodel(delta: float) -> void:
	var own := _avatars.local_avatar
	_viewmodel.visible = _own_alive() and not _scoped
	if not _viewmodel.visible or own == null:
		return
	_kick = move_toward(_kick, 0.0, delta * 4.0)
	var speed := Vector2(own.velocity.x, own.velocity.z).length()
	if speed > 0.5 and own.is_on_floor():
		_bob_time += delta * speed * 1.6
	var bob := Vector3(sin(_bob_time) * 0.012, -absf(cos(_bob_time)) * 0.012, 0)
	var pos := Vector3(0.2, -0.18, -0.1) + bob + Vector3(0, 0, 0.08 * _kick)
	var rot := Vector3(0.12 * _kick, 0.04, 0)
	if _reload_left > 0.0:
		# Nachladen: Gewehr nach unten kippen, in der Mitte am tiefsten
		var t := sin(PI * (1.0 - _reload_left / RELOAD_TIME))
		pos += Vector3(-0.04, -0.1, 0) * t
		rot += Vector3(-0.5, 0.3, 0.4) * t
	var k := 1.0 - exp(-18.0 * delta)
	_viewmodel.position = _viewmodel.position.lerp(pos, k)
	_viewmodel.rotation = _viewmodel.rotation.lerp(rot, k)


## Leuchtspur eines Schusses, verblasst schnell.
func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, length)
	tracer.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Heller als 1: das Glow der Umgebung lässt die Spur leuchten
	mat.albedo_color = Color(2.6, 2.2, 1.1, 0.9)
	tracer.material_override = mat
	_effects.add_child(tracer)
	tracer.global_position = (from + to) / 2.0
	tracer.look_at_from_position(tracer.global_position, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var spark := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	spark.mesh = sphere
	spark.material_override = mat
	_effects.add_child(spark)
	spark.global_position = to
	var tween := create_tween().set_parallel()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(tracer.queue_free)
	tween.tween_callback(spark.queue_free)


func _build_hud() -> void:
	_scope = ScopeOverlay.new()
	_scope.visible = false
	_hud.add_child(_scope)

	_crosshair = _make_label(28, Color.WHITE)
	_crosshair.text = "+"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-20, -21)
	_crosshair.custom_minimum_size = Vector2(40, 40)
	_hud.add_child(_crosshair)

	_status_label = _make_label(24, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-300, 12)
	_status_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_status_label)

	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	_ammo_label = _make_label(30, Color.WHITE)
	_ammo_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo_label.position = Vector2(-340, -70)
	_ammo_label.custom_minimum_size = Vector2(320, 0)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_ammo_label)

	_hint_label = _make_label(20, Color(0.9, 0.9, 0.9))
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
	_update_scores(_points)


func _update_hud() -> void:
	var scoped_view := _scoped and _own_alive()
	_scope.visible = scoped_view
	_crosshair.visible = not scoped_view and _own_alive() and _state == State.FIGHT
	_status_label.text = "Durchgang %d / %d   ·   %d s   ·   %d übrig" % [
			maxi(1, _round), DURCHGAENGE, ceili(_time_left), _alive.size()]
	if not _own_alive():
		_ammo_label.text = ""
		if _avatars.local_avatar and _state == State.FIGHT:
			_hint_label.text = Keybinds.fill("Du bist raus – du schaust zu ({spectate_prev} / {spectate_next}: wechseln)")
		elif _avatars.local_avatar == null:
			_hint_label.text = "Du schaust zu."
		else:
			_hint_label.text = ""
		return
	var bullets := "▮".repeat(_ammo) + "▯".repeat(MAG_SIZE - _ammo)
	_ammo_label.text = "Lädt nach …  " + bullets if _reload_left > 0.0 else bullets
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um zu spielen"
	elif _ammo == 0 and _reload_left <= 0.0:
		_hint_label.text = Keybinds.fill("{reload}: nachladen")
	elif _state == State.PREP:
		_hint_label.text = Keybinds.fill("{primary} schießen  ·  {aim} (halten) Zielfernrohr  ·  {reload} nachladen")
	elif _state == State.FIGHT and _fight_time() < PROTECT_TIME:
		_hint_label.text = "Schutzzeit: noch %d s – Treffer zählen nicht" % ceili(PROTECT_TIME - _fight_time())
	elif _state == State.FIGHT and _fight_time() >= ZONE_START and _avatars.local_avatar \
			and _outside_zone(_avatars.local_avatar.global_position):
		_hint_label.text = "Außerhalb der Zone! Lauf zurück in den Kreis"
	elif _state == State.FIGHT and _fight_time() >= ZONE_START - 5.0 and _fight_time() < ZONE_START:
		_hint_label.text = "Die Zone schrumpft gleich!"
	else:
		_hint_label.text = ""


func _update_scores(points: Dictionary, gained: Dictionary = {}) -> void:
	if _score_label == null:
		return
	var groups := _groups()
	groups.sort_custom(func(a: int, b: int) -> bool: return int(points.get(a, 0)) > int(points.get(b, 0)))
	var lines: Array[String] = ["Punkte"]
	for group: int in groups:
		var line := "%s  %d" % [_group_name(group), int(points.get(group, 0))]
		if gained.has(group):
			line += "  (+%d)" % int(gained[group])
		lines.append(line)
	_score_label.text = "\n".join(lines)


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
