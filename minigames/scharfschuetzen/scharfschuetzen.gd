extends Minigame
## Scharfschützen: Ego-Perspektive, jeder hat ein Repetiergewehr nach Art des Kar98k mit
## Zielfernrohr (5 Schuss, nach jedem Schuss repetieren, Patronen einzeln nachladen; Logik in
## minigames/shared/bolt_action.gd, Ansicht in kar98k_view.gd). Ein Treffer reicht. Es gibt DURCHGAENGE Durchgänge; jeder läuft,
## bis nur noch ein Spieler bzw. ein Team übrig ist (oder die Zeit um ist).
## Punkte pro Durchgang: bei N Spielern/Teams bekommt Platz 1 N Punkte, Platz 2 N-1 usw.
## Wer nach allen Durchgängen die meisten Punkte hat, gewinnt. Gespielt wird auf einer von drei Karten (--map
## bauernhof | bergdorf | hafen, sonst aus der Saat der Runde).
##
## Server: verteilt Startplätze, prüft jeden Schuss per Strahl gegen Karte und
##         Trefferzonen und entscheidet über Treffer.
## Clients: steuern ihre Figur (wie immer client-autoritativ) und schicken Schüsse.
##
## Hier steht nur Ablauf, Netz und Waffe. Karten: sniper_karten.gd, sniper_map.gd, sniper_bau.gd, karten/. Kulisse:
## sniper_kulisse.gd. Anzeigen: sniper_hud.gd. Schüsse, Zone, Kugelkamera: sniper_effekte.gd. Bots: sniper_bots.gd.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const SniperMap := preload("res://minigames/scharfschuetzen/sniper_map.gd")
const Karten := preload("res://minigames/scharfschuetzen/sniper_karten.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")
const Kulisse := preload("res://minigames/scharfschuetzen/sniper_kulisse.gd")
const Hud := preload("res://minigames/scharfschuetzen/sniper_hud.gd")
const Effekte := preload("res://minigames/scharfschuetzen/sniper_effekte.gd")
const Klang := preload("res://minigames/scharfschuetzen/sniper_klang.gd")
const Bots := preload("res://minigames/scharfschuetzen/sniper_bots.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Teams := preload("res://core/teams.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const Kar98k := preload("res://minigames/shared/kar98k.gd")
const Kar98kView := preload("res://minigames/shared/kar98k_view.gd")

const DURCHGAENGE := 3
const ROUND_TIME := 90.0
const PREP_TIME := 3.0
const END_TIME := 4.0
const MAG_SIZE := BoltAction.MAG_SIZE
## Server: so viel Zeit muss mindestens zwischen zwei Schüssen liegen (Repetieren dauert
## BoltAction.cycle_time(), etwas Spielraum für Netzschwankungen).
const SHOT_COOLDOWN := 0.75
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
const HITBOX_HEIGHT := 1.9
const HITBOX_HEIGHT_CROUCH := 1.5
const HITBOX_RADIUS := 0.42
## Radius der Startgruppe eines Teams.
const TEAM_SPAWN_RADIUS := 2.5
## Auf dem Eis des Bergdorfs greift die Figur schlechter.
const ICE_GRIP := 0.22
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
@onready var _hud_root: Control = %Hud
@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun

var _map := SniperMap.new()
var _map_info: Dictionary = {}
var _state := State.WAITING
var _round := 0
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
var _time_left := 0.0
var _zone_center := Vector3.ZERO
var _health: Dictionary = {} # Peer-ID -> Lebenspunkte gegen die Zone (Server + eigene Anzeige)
var _health_sync := 0.0
var _hitboxes: Dictionary = {} # Peer-ID -> StaticBody3D
## Farben der Sieger der gespielten Durchgänge (Anzeige)
var _round_colors: Array = []
var _finale: Node

# Lokal
var _camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _scoped := false
var _eye := EYE_HEIGHT
## Eigenes Gewehr: Kammer, Lauf und Magazin
var _bolt := BoltAction.new()
var _spectate_index := 0
## Gewehr mit Händen vor der Kamera (nur die eigene Ansicht)
var _viewmodel: Kar98kView
## Gewehre der anderen Figuren (Peer-ID -> Kar98k), repetieren nach ihren Schüssen
var _held_rifles: Dictionary = {}
var _hud: Hud
var _help: CanvasLayer
var _klang: Node
var _effects_node: Node3D
## Letzter Treffer [Schütze, Start, Ende, Haltung des Opfers] für die Kugelkamera
var _last_line: Array = []
## Wem die Kugelkamera gerade entgegenfliegt (-1: niemandem)
var _bullet_victim := -1
## Kamera beim Zuschauen, folgt weich
var _watch_at := Vector3.INF
var _bots: Bots

# Nur Server
var _timer := 0.0
var _last_shot: Dictionary = {}
var _pending_shots: Array = []
## Reihenfolge, in der Gruppen ausgeschieden sind (Array von Arrays)
var _out_order: Array = []


# --- Lebenszyklus ------------------------------------------------------------------

## Vor dem ersten Bild: Karte wählen und Licht setzen (VisualStyle verfeinert die Umgebung gleich danach).
func _ready() -> void:
	_map_info = Karten.MAPS[Karten.index(GameManager.round_seed, CmdLine.get_value("map"))]
	_world_env.environment = _world_env.environment.duplicate(true)
	Kulisse.set_light(_map_info, _world_env, _sun)


func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_map.build(_map_root, _map_info["id"])
	NetworkManager.log_info("Scharfschützen: Karte %s" % _map.id)
	var kulisse := Kulisse.new()
	add_child(kulisse)
	kulisse.build(_map_info["id"])
	_klang = Klang.make(self, _map_info["id"])
	_finale = Finale.make(self)
	_help = GameHelp.make(self, "scharfschuetzen")
	_alive = p_players.duplicate()
	for group in _groups():
		_points[group] = 0
	# Vorläufige Startplätze (gleich auf allen Rechnern); die echten verteilt der
	# Server zu Beginn jedes Durchgangs.
	var spawns := SniperMap.spawn_points(p_players.size(), _map.id)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var pos := _map.find_free(spawns[i % spawns.size()])
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorhersagen (Standard Hybrid); Treffer zählen dort, wo der Schütze sie sieht
	_avatars.use_remote_motion("scharfschuetzen")
	_avatars.use_rewind("scharfschuetzen")
	_avatars.limit_movement(func(_id: int) -> float: return PlayerAvatar.SPEED)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		avatar.face_camera = true
		avatar.can_crouch = true
		avatar.collision_mask |= Bau.BORDER
		avatar.step_sound = "schritt_dumpf" # Wiese, Schnee, Asphalt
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
			_bots = Bots.new(self, _map)
			own.bot_brain = _bots.direction
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = FOV_NORMAL
		_camera.near = 0.04
		_camera.far = 340.0
		add_child(_camera)
		_camera.make_current()
		_build_viewmodel()
		_effects_node = Effekte.make(self)
		_hud = Hud.new(self, _hud_root, _map.picture(_map_info["map_ground"]))
		_hud.show_points(_points, {})
		_update_camera(0.0)


func start() -> void:
	if can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_help.intro("Ein Treffer reicht!", tr(Teams.team_name(get_team_of(local_id()))) if is_team_mode() and is_participant() else "", # loc
			Teams.team_color(get_team_of(local_id())) if is_team_mode() and is_participant() else Color.WHITE,
			["{aim} halten: Zielfernrohr, {primary}: schießen", "Nach jedem Schuss die Deckung wechseln, {crouch} duckt", # loc
			"Nach 45 s schrumpft die Zone: Lauf in den weißen Kreis auf der Karte"])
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
	elif _state == State.PREP and is_last_party():
		_finish_game() # sonst spielt der Letzte den Durchgang allein


func force_finish() -> void:
	_finish_game()
	_finale.finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		if _camera:
			Sfx.countdown(before, _time_left, self)
			if before > ROUND_TIME - ZONE_START + 5.0 and _time_left <= ROUND_TIME - ZONE_START + 5.0:
				Sfx.play("gong", -6.0, 0.0, self, 0.6)
				_help.explain_once("zone", "Gleich schrumpft die Zone. Der weiße Kreis auf der Karte bleibt sicher.") # loc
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
					if _round >= DURCHGAENGE or is_last_party():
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
			_server_shot(shot[0], shot[1], shot[2], shot[3])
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
	_effects_node.show_zone(_state == State.FIGHT and _fight_time() >= ZONE_START - 5.0, _zone_center, zone_radius())
	# Schutzzeit: alle leuchten leicht bläulich
	var protected := _state == State.FIGHT and _fight_time() < PROTECT_TIME
	for id: int in _avatars.avatars:
		var avatar: PlayerAvatar = _avatars.avatars[id]
		if avatar.character:
			avatar.character.set_glow(Color(0.4, 0.7, 1.0), 0.6 if protected and _alive.has(id) else 0.0)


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
	return Loc.render(group_label(group))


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
	for id: int in spawn:
		_avatars.allow_jump(id, spawn[id][0])
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


## Startplätze: der Reihe nach immer der Punkt, der am weitesten von allen bisherigen weg ist. Im Team bekommt jedes
## Team einen solchen Punkt und steht dort beieinander. Ergebnis: Peer-ID -> [Position, Blickrichtung]
func _choose_spawns(ids: Array[int]) -> Dictionary:
	var result := {}
	if not is_team_mode():
		var order := ids.duplicate()
		order.shuffle()
		var spots := _far_points(order.size())
		for i in order.size():
			var pos := _map.find_free(spots[i])
			result[order[i]] = [pos, atan2(pos.x, pos.z)]
		return result
	var centers := _far_points(teams.size())
	for t in teams.size():
		var members: Array = teams[t].filter(func(id: int) -> bool: return ids.has(id))
		for i in members.size():
			var a := TAU * i / maxi(1, members.size())
			var pos := Vector3.ZERO
			# Schieben Hindernisse zwei auf denselben Fleck, weiter außen versuchen
			for step in 8:
				pos = _map.find_free(centers[t] + Vector3(cos(a), 0, sin(a)) * (TEAM_SPAWN_RADIUS + step))
				if result.values().all(func(other: Array) -> bool: return pos.distance_to(other[0]) > 1.2):
					break
			result[members[i]] = [pos, atan2(pos.x, pos.z)]
	return result


func _far_points(count: int) -> Array[Vector3]:
	var points := SniperMap.spawn_points(count, _map.id)
	points.shuffle()
	var chosen: Array[Vector3] = [points.pop_back()]
	while chosen.size() < count and not points.is_empty():
		var best := points[0]
		var best_distance := -1.0
		for p in points:
			var nearest := INF
			for c in chosen:
				nearest = minf(nearest, p.distance_to(c))
			if nearest > best_distance:
				best_distance = nearest
				best = p
		points.erase(best)
		chosen.append(best)
	return chosen


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_on_fight()
	rpc_clients(&"_rpc_fight")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot(origin: Vector3, dir: Vector3, claims: Array) -> void:
	if is_server() and origin.is_finite() and dir.is_finite():
		_pending_shots.append([get_sender_id(), origin, dir, claims])


## Eigener Rechner: Was ein Schuss von id trifft, so wie es hier zu sehen ist (leer: nichts), ohne die eigene Trefferzone.
func _shot_ray(id: int, origin: Vector3, dir: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * SHOT_RANGE, 1 | HITBOX_LAYER)
	if _hitboxes.has(id):
		query.exclude = [(_hitboxes[id] as StaticBody3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## claims: wo der Schütze die anderen gerade sah (AvatarSync.view_claims).
func _server_shot(id: int, origin: Vector3, dir: Vector3, claims: Array = []) -> void:
	if _state != State.FIGHT or not _alive.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_shot.get(id, -100000)) < int(SHOT_COOLDOWN * 1000.0):
		return # zu schnell
	_last_shot[id] = now
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	if not _avatars.is_near(id, origin - Vector3.UP * EYE_HEIGHT, 3.0):
		origin = avatar.global_position + Vector3.UP * EYE_HEIGHT # unplausibler Startpunkt
	dir = dir.normalized()
	# Die anderen stehen für diesen Schuss dort, wo der Schütze sie gesehen hat
	var hit := _avatars.cast_shot(id, origin, origin + dir * SHOT_RANGE, claims, _hitboxes, _hitbox_size)
	var end := origin + dir * SHOT_RANGE
	var victim := -1
	if not hit.is_empty():
		end = hit["position"]
		victim = hit["id"]
	# Kein Treffer bei Ausgeschiedenen, Teamkollegen und während der Schutzzeit
	if victim >= 0 and (not _alive.has(victim) or (is_team_mode() and get_team_of(victim) == get_team_of(id))):
		victim = -1
	if victim >= 0 and _fight_time() < PROTECT_TIME:
		victim = -1
	# Wo und wie es getroffen wurde: Die anderen Rechner zeigen das Opfer woanders (Vorhersage, Laufzeit)
	var pose: Array = hit["pose"] if victim >= 0 else []
	_on_shot(id, origin, end, victim, pose)
	rpc_clients(&"_rpc_shot", id, origin, end, victim, pose)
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
	NetworkManager.log_info("Scharfschützen: Schüsse nach Sicht des Schützen %s" % _avatars.lag_fair.stats)
	_on_game_over(best)
	rpc_clients(&"_rpc_game_over", best)
	var points := int(_points.get(_group_of(best[0]), 0)) if not best.is_empty() else 0
	_finale.play(ranking, Loc.msg_n("mit %d Punkt", "mit %d Punkten", points))


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(shooter: int, origin: Vector3, end: Vector3, victim: int, pose: Array) -> void:
	_on_shot(shooter, origin, end, victim, pose)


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
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


func _on_prepare(data: Dictionary) -> void:
	_stop_bullet_camera() # zuerst, sonst fällt ihr Opfer erst im neuen Durchgang um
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
	_bolt.reset()
	_scoped = false
	if _bots:
		_bots.reset()
	_last_line.clear()
	_watch_at = Vector3.INF
	if _avatars.local_avatar:
		_avatars.local_avatar.hide_model = true
	_zone_center = data.get("zone", Vector3.ZERO)
	_health.clear()
	for id: int in spawn:
		_health[id] = MAX_HEALTH
	_time_left = ROUND_TIME
	if _hud:
		if _round > 1 or not _help.is_card_open() and not _help.is_goal_open(): # sonst steht dort noch das Ziel
			_hud.center.say(tr("Durchgang %d von %d") % [_round, DURCHGAENGE], tr(_map_info["name"]), PartyTheme.GOLD, PREP_TIME)


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	if _hud and not _help.is_card_open() and not _help.is_goal_open():
		_hud.center.say(tr("Los!"), "", PartyTheme.GOLD, 1.0)


## pose: [Position, Blickrichtung, Animation] des Opfers beim Server, leer ohne Treffer.
func _on_shot(shooter: int, origin: Vector3, end: Vector3, victim: int, pose: Array = []) -> void:
	if victim >= 0:
		_last_line = [shooter, origin, end, pose]
	if _camera == null or shooter == local_id():
		return # den eigenen Schuss zeigt _show_own_shot schon beim Abdrücken
	_effects_node.tracer(origin, end)
	_effects_node.muzzle(origin)
	_effects_node.impact(end, victim >= 0, origin.distance_to(end))
	Sfx.play_at("kar98k_schuss", origin, 0.0, 25.0)
	# Die anderen sieht man nach dem Schuss repetieren (das eigene Gewehr macht BoltAction)
	if _held_rifles.has(shooter) and is_instance_valid(_held_rifles[shooter]):
		(_held_rifles[shooter] as Kar98k).play_cycle()


## Eigener Schuss: Blitz und Leuchtspur an der Mündung sofort, ohne auf den Server zu warten.
## Knall und Rückstoß macht Kar98kView im selben Bild.
func _show_own_shot(origin: Vector3, dir: Vector3) -> void:
	var muzzle := _camera.global_transform * Vector3(0.2, -0.17, -0.95)
	var hit := _shot_ray(local_id(), origin, dir)
	var end: Vector3 = hit.get("position", origin + dir * SHOT_RANGE)
	_effects_node.tracer(muzzle, end)
	_effects_node.muzzle(muzzle)
	_effects_node.impact(end, not hit.is_empty() and hit["collider"].has_meta("player_id"), origin.distance_to(end))


func _on_killed(victim: int, killer: int) -> void:
	_set_hitbox(victim, false)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
	if victim == local_id():
		_scoped = false
	# Entscheidet dieser Schuss den Durchgang, fliegt die Kamera mit; das Ziel fällt erst beim Einschlag
	var decided: bool = killer >= 0 and _state == State.FIGHT and _alive_groups().size() <= 1 and not _last_line.is_empty() and _last_line[0] == killer
	if decided and _effects_node and avatar:
		if avatar.is_local:
			avatar.hide_model = false # man sieht sich selbst getroffen
		# Bis zum nächsten Durchgang steht das Ziel genau so da, wie der Server es getroffen hat
		var pose: Array = _last_line[3]
		if pose.is_empty():
			pose = [avatar.global_position, avatar.facing, avatar.anim]
		avatar.hold_pose(pose[0], pose[1], pose[2])
		_bullet_victim = victim
		_effects_node.follow_bullet(_last_line[1], _last_line[2], avatar.character, _show_death.bind(victim, killer))
		_help.step("")
	else:
		_show_death(victim, killer)


## Kugelkamera beenden (ihr Ziel fällt dann sofort) und das Ziel wieder freigeben.
func _stop_bullet_camera() -> void:
	if _effects_node:
		_effects_node.stop_following()
	var avatar := _avatars.get_avatar(_bullet_victim)
	if avatar:
		avatar.release_pose()
	_bullet_victim = -1


## Figur fällt um, Meldungen dazu. Bei der Kugelkamera erst beim Einschlag.
func _show_death(victim: int, killer: int) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.forced_anim = "fall"
		var shooter: PlayerAvatar = _avatars.get_avatar(killer) if killer >= 0 else null
		var corpse := DeathAnimation.play_avatar(avatar, false, shooter.global_position if shooter else Vector3.INF)
		if corpse:
			avatar.visible = false # die Leiche liegt an seiner Stelle
			_effects_node.drop(corpse)
		_after(0.8, func() -> void:
			var gone := _avatars.get_avatar(victim)
			if gone and not _alive.has(victim):
				gone.visible = false)
	if _hud == null:
		return
	# Wer gegangen ist, war nicht in der Zone
	var in_zone := killer < 0 and NetworkManager.players.has(victim)
	_hud.feed.push(get_player_name(killer) if killer >= 0 else "", NetworkManager.get_player_color(killer) if killer >= 0 else Color.WHITE,
			get_player_name(victim), NetworkManager.get_player_color(victim), in_zone)
	var meters := roundi(_last_line[1].distance_to(_last_line[2])) if killer >= 0 and not _last_line.is_empty() else 0
	if victim == local_id():
		if killer >= 0:
			_hud.center.say(tr("Erwischt von %s") % get_player_name(killer), tr("aus %d m") % meters, Color(1.0, 0.5, 0.42), 2.2)
		elif in_zone:
			_hud.center.say(tr("Die Zone hat dich erwischt"), "", Color(1.0, 0.5, 0.42), 2.2)
	elif killer == local_id():
		if not _effects_node.is_following(): # im Schlussbild sitzt das Fadenkreuz nicht auf dem Ziel
			_hud.center.hit()
		_klang.hit_bell()
		_hud.center.say(tr("Treffer auf %d m") % meters, tr("%s ist raus") % get_player_name(victim), PartyTheme.GOLD, 1.8)


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	_scoped = false
	_points = result["points"]
	var winners: Array = result["winners"]
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and winners.has(_group_of(id)):
			avatar.forced_anim = "cheer"
	var tint := Color.GRAY
	if winners.size() == 1:
		tint = Teams.team_color(winners[0]) if is_team_mode() else NetworkManager.get_player_color(winners[0])
	_round_colors.append(tint)
	if _hud == null:
		return
	_help.step("")
	_hud.show_points(result["points"], result["gained"])
	# Der Jubel wartet, bis die Kugelkamera angekommen ist
	_after(1.3 if _effects_node.is_following() else 0.0, func() -> void:
		if _state != State.END:
			return
		var names: Array = winners.map(func(g: int) -> String: return _group_name(g))
		if names.size() == 1:
			Sfx.play("jubel", -9.0, 0.03, self)
			_hud.center.say(tr("%s gewinnt") % names[0], tr("Durchgang %d von %d") % [result["round"], DURCHGAENGE], tint.lightened(0.35), END_TIME)
		elif names.is_empty():
			_hud.center.say(tr("Niemand übrig"), tr("Durchgang %d von %d") % [result["round"], DURCHGAENGE], Color.WHITE, END_TIME)
		else:
			_hud.center.say(tr("Zeit um!"), tr("Unentschieden zwischen %s") % ", ".join(names) if names.size() <= 3 \
					else (tr("Unentschieden zwischen %d Teams") if is_team_mode() else tr("Unentschieden zwischen %d Spielern")) % names.size(),
					Color.WHITE, END_TIME))


func _on_player_left(id: int) -> void:
	if id == _bullet_victim:
		_stop_bullet_camera() # sonst flöge die Kugel ins Leere
	_set_hitbox(id, false)
	_avatars.remove(id)
	_hitboxes.erase(id)


func _on_game_over(winners: Array) -> void:
	_state = State.DONE
	_scoped = false
	_stop_bullet_camera()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.visible = true
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	_help.clear()
	if _hud:
		_hud.center.hush()
	if _bots:
		NetworkManager.log_info("Scharfschützen: Bot %s" % _bots.stats)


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
		if _bolt.is_loading():
			_bolt.stop_loading() # Laden abbrechen, Kammer schließen
		else:
			_try_shoot()
	elif event.is_action_pressed("reload"):
		_start_reload()
	elif event.is_action_pressed("aim") and _bolt.is_loading():
		_bolt.stop_loading()


func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id)


func _local_tick(delta: float) -> void:
	_bolt.tick(delta)
	var can_aim := _state == State.FIGHT and _own_alive() and not _bolt.is_loading() \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not _avatars.local_avatar or not _avatars.local_avatar.bot:
		var was_scoped := _scoped
		_scoped = can_aim and Input.is_action_pressed("aim")
		if _scoped and not was_scoped:
			Sfx.play("zoom", -12.0)
	var own := _avatars.local_avatar
	if _bots and own and _state == State.FIGHT and _own_alive():
		_bots.tick(own, delta)
	if own:
		own.accel_factor = ICE_GRIP if _on_ice(own.global_position) else 1.0
		own.camera_yaw = _yaw
		own.speed_factor = SCOPED_SPEED if _scoped else 1.0
	_update_camera(delta)
	_update_viewmodel(delta)
	_hud.refresh(_camera)
	_update_hint()
	_update_zone_visual()


func _on_ice(pos: Vector3) -> bool:
	if _map.id != "bergdorf" or pos.y > 0.3:
		return false
	var plan: GDScript = _map_info["plan"]
	return ((Vector2(pos.x, pos.z) - Vector2(plan.POND.x, plan.POND.z)) / plan.POND_RADII).length() < 1.0


func _update_camera(delta: float) -> void:
	if _state == State.DONE:
		return # das Schlussbild hat seine eigene Kamera
	if _effects_node and _effects_node.is_following():
		_camera.global_transform = _effects_node.bullet_view(delta)
		_camera.fov = 58.0
		return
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
			_watch(target, delta)
	var target_fov := FOV_SCOPE if _scoped_view() else FOV_NORMAL
	_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-20.0 * delta)) if delta > 0.0 else target_fov


## Über die Schulter eines anderen: folgt weich und bleibt vor Wänden stehen.
func _watch(target: PlayerAvatar, delta: float) -> void:
	var head := target.global_position + Vector3.UP * 2.0
	var goal := head + Vector3(sin(target.facing), 0, cos(target.facing)) * 3.2 + Vector3.UP * 0.6
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, goal, Bau.LEVEL))
	if not wall.is_empty():
		goal = head.lerp(wall["position"], 0.85)
	var k := 1.0 - exp(-8.0 * delta)
	if _watch_at == Vector3.INF or _watch_at.distance_to(goal) > 12.0: # anderes Ziel: springen statt quer über die Karte
		k = 1.0
		_watch_at = goal
	_watch_at = _watch_at.lerp(goal, k)
	_camera.global_position = _watch_at
	_camera.rotation = Vector3(lerpf(_camera.rotation.x, -0.2, k), lerp_angle(_camera.rotation.y, target.facing, k), 0)


## Schießen, wenn eine Patrone im Lauf ist und die Kammer zu (sonst passiert nichts; ein leeres
## Gewehr lädt von selbst nach). Ohne Zielen streut der Schuss; wer zielt, trifft genau, auch
## schon während sich das Gewehr noch ans Auge hebt (Quickscope).
func _try_shoot() -> void:
	if _state != State.FIGHT or not _own_alive():
		return
	var dir := -_camera.global_basis.z
	if not _bolt.fire():
		return
	if not _scoped:
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf() * HIP_SPREAD).normalized()
	_show_own_shot(_camera.global_position, dir)
	rpc_server(&"_rpc_shoot", _camera.global_position, dir, _avatars.view_claims(_camera.global_position, dir))
	_pitch = clampf(_pitch + 0.035, -1.45, 1.45) # Rückstoß, bleibt (neu anvisieren)


func _start_reload() -> void:
	if _own_alive() and _bolt.start_reload():
		_scoped = false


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
	shape.radius = HITBOX_RADIUS
	shape.height = HITBOX_HEIGHT
	collision.shape = shape
	collision.position.y = HITBOX_HEIGHT / 2.0
	body.add_child(collision)
	avatar.add_child(body)
	_hitboxes[id] = body


## [Höhe, Radius] der Trefferzone
func _hitbox_size(_id: int, anim: String) -> Vector2:
	return Vector2(HITBOX_HEIGHT_CROUCH if anim.begins_with("crouch") else HITBOX_HEIGHT, HITBOX_RADIUS)


## Geduckte Figuren haben eine niedrigere Trefferzone (Animation kommt übers Netz).
func _update_hitbox_heights() -> void:
	for id: int in _hitboxes:
		var body: StaticBody3D = _hitboxes[id]
		var avatar := _avatars.get_avatar(id)
		if not is_instance_valid(body) or avatar == null:
			continue
		var collision: CollisionShape3D = body.get_child(0)
		var shape: CapsuleShape3D = collision.shape
		shape.height = _hitbox_size(id, avatar.character.anim).x
		collision.position.y = shape.height / 2.0


## Gewehr vor der Brust einer Figur (für die Ansicht der anderen), dasselbe Kar98k wie in
## der eigenen Hand, ohne Kleinteile.
func _add_held_rifle(avatar: PlayerAvatar) -> void:
	avatar.character.holds_item = true
	var rifle := Kar98k.new(false)
	rifle.position = Vector3(0.12, 1.18, -0.55)
	rifle.scale = Vector3.ONE * 1.15
	avatar.character.get_node("Model").add_child(rifle)
	_held_rifles[avatar.player_id] = rifle


func _set_hitbox(id: int, active: bool) -> void:
	if _hitboxes.has(id) and is_instance_valid(_hitboxes[id]):
		(_hitboxes[id] as StaticBody3D).collision_layer = HITBOX_LAYER if active else 0


## Kar98k mit Händen in Spielerfarbe vor der Kamera.
func _build_viewmodel() -> void:
	_viewmodel = Kar98kView.new()
	_camera.add_child(_viewmodel)
	_viewmodel.setup(NetworkManager.get_player_color(local_id()), _effects)


## Zielfernrohr-Bild ganz oben (Gewehr am Auge)?
func _scoped_view() -> bool:
	return _own_alive() and _viewmodel != null and _viewmodel.scoped_view()


## Gewehr bewegen: Repetieren, Laden, Rückstoß, Anschlag, Wackeln beim Laufen.
func _update_viewmodel(delta: float) -> void:
	var own := _avatars.local_avatar
	_viewmodel.visible = _own_alive() and not _scoped_view() and _state != State.DONE and not _effects_node.is_following()
	if own == null:
		return
	var speed := Vector2(own.velocity.x, own.velocity.z).length() if own.is_on_floor() else 0.0
	_viewmodel.update(delta, _bolt, _scoped and _own_alive(), speed, own.global_position.y)
	_camera.rotation += Vector3(_viewmodel.camera_kick, 0, _viewmodel.camera_roll)


## Hinweiszeile unten: nur was jetzt gerade zählt.
func _update_hint() -> void:
	var text := ""
	if _effects_node.is_following() or _state == State.END or _state == State.DONE:
		text = ""
	elif _avatars.local_avatar == null:
		text = "Du schaust zu" # loc
	elif not _own_alive():
		text = "Du bist raus. {spectate_prev} / {spectate_next}: anderen zusehen" if _state == State.FIGHT else "" # loc
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _avatars.local_avatar.bot:
		text = "Klicken, um zu spielen" # loc
	elif _state == State.PREP:
		text = "{primary} schießen · {aim} halten: Zielfernrohr · {crouch} ducken" # loc
	elif _state != State.FIGHT:
		text = ""
	elif _fight_time() < PROTECT_TIME:
		text = tr("Schutzzeit: noch %d s zählt kein Treffer") % ceili(PROTECT_TIME - _fight_time())
	elif _fight_time() >= ZONE_START and _outside_zone(_avatars.local_avatar.global_position):
		text = "Außerhalb der Zone! Lauf dem Pfeil nach" # loc
	elif _bolt.is_loading() and _bolt.mag > 0:
		text = "{primary} oder {aim}: Laden abbrechen" # loc
	_help.step(text)
