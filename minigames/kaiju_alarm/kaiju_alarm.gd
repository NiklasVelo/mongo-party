extends Minigame
## Kaiju-Alarm: Ein Spieler ist ein riesiges Monster und zertrampelt eine Stadt, alle anderen sind
## die Armee: Soldaten zu Fuß, dazu Panzer und Jets zum Einsteigen und ein Mecha, der nur startet,
## wenn bis zu drei Soldaten zugleich auf seiner Plattform stehen. Das Monster gewinnt, wenn genug
## von der Stadt kaputt ist, die Armee, wenn es fällt. Bei Zeitablauf gewinnt, wer näher dran ist.
## Nur solo (einer gegen alle).
##
## Netz: Laufen ist client-autoritativ (AvatarSync), Jets fliegt der eigene Rechner selbst. Alles
## andere entscheidet der Server: Er prüft jeden Schuss und jeden Angriff (Abklingzeit, Einheit,
## Reichweite, Häuser im Weg) mit den zuletzt gemeldeten Positionen, rechnet Schaden an Monster,
## Häusern und Einheiten und schickt Schüsse, Angriffe, Häuser (gebündelt), Einheiten und Fahrzeuge
## an alle. Die Stadt baut jeder Rechner aus der Rundensaat selbst (kaiju_rules.gd).

const BotLevel := preload("res://core/bot_level.gd")
const Explosion := preload("res://core/explosion.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const Look := preload("res://minigames/kaiju_alarm/kaiju_look.gd")

const FOOT := Rules.Unit.FOOT
const TANK := Rules.Unit.TANK
const JET := Rules.Unit.JET
const MECHA := Rules.Unit.MECHA
const DOWN := Rules.Unit.DOWN
## So oft gehen geänderte Häuser an alle (s)
const BUILDING_SYNC := 0.1
## Nach dem Einsteigen oder der Rückkehr so lange unverwundbar (die gemeldete Position hinkt nach)
const PROTECT_TIME := 2.0
## Kleine Nachsicht bei Abklingzeiten (Paketlaufzeit schwankt)
const COOLDOWN_SLACK := 0.12
## Wo die Figur im Fahrzeug sitzt (vor der Drehung)
const SEAT := { TANK: Vector3(0, 1.75, 0.3), JET: Vector3(0, 1.25, -1.6), MECHA: Vector3(0, 7.2, -0.9) }

## Nur zum Testen: dieser Spieler wird Monster (sonst entscheidet die Rundensaat)
var forced_monster := -1
## Nur zum Testen: diese Saat für die Stadt (sonst die Rundensaat)
var forced_seed := -1
## Nur für den Netztest: wie oft jedes Ereignis auf diesem Rechner angekommen ist
var event_counts := { "schuss": 0, "treffer": 0, "angriff": 0, "haus": 0, "einheit": 0 }

# Alle Rechner: Stadt, Rollen, Einheiten, Fahrzeuge
var _city: Array[Dictionary] = []
var _hp: Array[float] = []
var _monster := -1
var _army: Array[int] = []
var _monster_hp := 0.0
var _monster_max := 0.0
var _unit := {} # Spieler-ID -> Rules.Unit
var _unit_hp := {}
var _damage := {} # Spieler-ID -> Schaden am Monster
var _tanks: Array[Dictionary] = [] # { pos, yaw, driver, ready }
var _jets: Array[Dictionary] = [] # { spot, driver, ready }
var _mecha := { "driver": -1, "ready": true }
var _running := false
var _game_over := false
var _monster_won := false
var _elapsed := 0.0
var _time_left := 0.0
var _time_total := 0.0

# Nur Server
var _srv_hp: Array[float] = []
var _dirty := {}
var _sync_timer := 0.0
var _next_fire := {} # Spieler-ID -> _elapsed
var _next_attack := [0.0, 0.0, 0.0]
var _respawn_at := {}
var _protect_until := {}
var _fuel := {}
var _vehicle_wait := {} # "tank0", "jet1", "mecha" -> _elapsed, ab wann wieder bereit
var _pad_time := 0.0
var _pad_since := {} # Spieler-ID -> _elapsed, seit wann auf der Plattform

# Alle Rechner: Anzeige
var _world: Node3D
var _fx: Node3D
var _building_nodes: Array[Node3D] = []
var _tank_nodes: Array[Node3D] = []
var _jet_nodes: Array[Node3D] = []
var _mecha_node: Node3D
var _vehicle_nodes := {} # Spieler-ID -> Node3D an der Figur
var _tracers: Array[MeshInstance3D] = []
var _tracer_next := 0
var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _dust: Array[CPUParticles3D] = []
var _dust_next := 0
var _camera: ThirdPersonCamera
var _camera_mode := -2
var _local_cd := [0.0, 0.0, 0.0] # Monster: Hieb, Strahl, Stampfen
var _local_fire_cd := 0.0
var _jet_heading := 0.0
var _status_label: Label
var _center_label: Label
var _perk_label: Label
var _hint_label: Label
var _cross: Label
var _hp_fill: ColorRect
var _hp_label: Label
var _city_fill: ColorRect
var _city_label: Label
var _feed: VBoxContainer
var _message_time := 0.0

# Nur Testbots
var _bot_goal := Vector3.INF
var _bot_think := 0.0
var _bot_fire_wait := 0.0
var _bot_target := -1 # Monster: Haus, auf das es zuläuft
var _bot_target_since := 0.0
var _bot_pad_since := -1.0
var _bot_pad_skip_until := 0.0
var _bot_wp := Vector3.ZERO
var _bot_wp_goal := Vector3.INF
var _bot_wp_time := 0.0

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_world = $World
	_fx = Node3D.new()
	add_child(_fx)
	var seed_value := forced_seed if forced_seed >= 0 else GameManager.round_seed
	_city = Rules.build_city(seed_value)
	for b in _city:
		_hp.append(float(b["hp"]))
	_srv_hp = _hp.duplicate()
	var monster_index := absi(seed_value) % p_players.size()
	if p_players.has(forced_monster):
		monster_index = p_players.find(forced_monster)
	_monster = p_players[monster_index]
	for id in p_players:
		if id != _monster:
			_army.append(id)
			_unit[id] = FOOT
			_unit_hp[id] = Rules.UNIT_HP[FOOT]
			_damage[id] = 0.0
	_monster_max = Rules.monster_hp(_army.size())
	_monster_hp = _monster_max
	_time_total = Rules.time_limit(p_players.size())
	_time_left = _time_total
	for i in Rules.tank_count(_army.size()):
		_tanks.append({ "pos": Rules.TANK_SPOTS[i], "yaw": 0.0, "driver": -1, "ready": true })
	for spot in Rules.JET_SPOTS:
		_jets.append({ "spot": spot, "driver": -1, "ready": true })
	_build_world()
	var positions := Rules.spawn_points(p_players.size(), monster_index)
	var facings: Array[float] = []
	for pos in positions:
		facings.append(0.0 if pos.z > 0.0 else PI) # alle schauen zur Stadt
	_avatars.spawn(p_players, positions, facings)
	var monster := _avatars.get_avatar(_monster)
	if monster:
		monster.character.scale = Vector3.ONE * Rules.MONSTER_SCALE
		monster.jump_factor = 0.0 # die Sprungtaste stampft
		monster.speed_factor = Rules.MONSTER_SPEED
		monster.step_sound = "schritt_dumpf"
		monster.step_volume_db = 6.0
		Look.dress_monster(monster.character, NetworkManager.get_player_color(_monster))
		# Das Namensschild nicht mitwachsen lassen (sonst füllt es das halbe Bild)
		(monster.character.get_node("Model/NameTag") as Node3D).scale = Vector3.ONE / Rules.MONSTER_SCALE
	var own := _avatars.local_avatar
	if own:
		own.collision_mask = 1 if own.player_id == _monster else 1 | Look.HOUSE_LAYER
		if own.bot:
			own.bot_brain = _bot_brain
	_show_vehicles()
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		add_child(_camera)
		_camera.target = own if own else monster
		_camera.yaw = own.facing if own else 0.0
		_update_camera_mode()
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	_set_local_controls()
	if _avatars.local_avatar and can_capture_mouse() and not _avatars.local_avatar.bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.play("schiffshupe", -2.0)
	if local_id() == _monster:
		_show_message("Du bist das Monster!\nZerstöre %d %% der Stadt!" % roundi(Rules.DESTROY_GOAL * 100.0), 4.0)
	elif is_participant():
		_show_message("KAIJU-ALARM!\n%s greift die Stadt an!" % get_player_name(_monster), 4.0)
	_add_feed("%s ist das Monster!" % get_player_name(_monster))


func record_variant() -> String:
	return lineup()


func on_player_left(id: int) -> void:
	if _game_over:
		return
	_free_vehicle_of(id)
	_army.erase(id)
	_avatars.remove(id)
	rpc_clients(&"_rpc_player_left", id)
	_player_left(id)
	if id == _monster:
		_end(false)
	elif _army.is_empty():
		_end(true)


func force_finish() -> void:
	_end(_monster_leads())


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Hat das Monster bei Zeitablauf mehr von seinem Ziel geschafft als die Armee von ihrem?
func _monster_leads() -> bool:
	var city := Rules.destruction(_city, _srv_hp if is_server() else _hp) / Rules.DESTROY_GOAL
	var army := 1.0 - _monster_hp / maxf(_monster_max, 1.0)
	return city > army


func _process(delta: float) -> void:
	if _running and not _game_over:
		_elapsed += delta
		_time_left = maxf(0.0, _time_left - delta)
		_local_fire_cd = maxf(0.0, _local_fire_cd - delta)
		for i in 3:
			_local_cd[i] = maxf(0.0, _local_cd[i] - delta)
	_update_local(delta)
	_update_vehicle_looks()
	if _camera:
		_update_camera()
		_update_hud(delta)


func _physics_process(delta: float) -> void:
	if not (is_server() and _running and not _game_over):
		return
	_tick_trample(delta)
	_tick_units(delta)
	_tick_mecha_pad(delta)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = BUILDING_SYNC
		_flush_buildings()
	if Rules.destruction(_city, _srv_hp) >= Rules.DESTROY_GOAL:
		_end(true)
	elif _time_left <= 0.0:
		_end(_monster_leads())


# --- Server: Monster -----------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_attack(kind: int, yaw: float, pitch: float) -> void:
	_server_attack(get_sender_id(), kind, yaw, pitch)


func _server_attack(id: int, kind: int, yaw: float, pitch: float) -> void:
	if not is_server() or not _running or _game_over or id != _monster or kind < 0 or kind > 2 \
			or not is_finite(yaw) or not is_finite(pitch) or _elapsed + COOLDOWN_SLACK < _next_attack[kind]:
		return
	var cooldowns := [Rules.SWIPE_COOLDOWN, Rules.BEAM_COOLDOWN, Rules.STOMP_COOLDOWN]
	_next_attack[kind] = _elapsed + cooldowns[kind]
	pitch = clampf(pitch, -0.8, 0.7)
	var pos := _avatars.get_raw_position(id)
	match kind:
		Rules.Attack.SWIPE:
			for i in _city.size():
				if _srv_hp[i] > 0.0 and Rules.in_swipe(pos, yaw, Rules.building_near_point(_city[i], pos)):
					_damage_building(i, Rules.SWIPE_BUILDING)
			for victim in _army.duplicate():
				if _unit[victim] != JET and _unit[victim] != DOWN and Rules.in_swipe(pos, yaw, _unit_pos(victim)):
					_hurt_unit(victim, Rules.SWIPE_UNIT)
		Rules.Attack.BEAM:
			var ends := _beam_ends(pos, yaw, pitch)
			for i in _city.size():
				if _srv_hp[i] > 0.0 and Rules.building_box(_city[i], 1.0).intersects_segment(ends[0], ends[1]) != null:
					_damage_building(i, Rules.BEAM_BUILDING)
			for victim in _army.duplicate():
				if _unit[victim] == DOWN:
					continue
				var center := _unit_pos(victim) + Vector3(0, 6.0 if _unit[victim] == MECHA else 1.0, 0)
				var reach := Rules.BEAM_RADIUS + (3.0 if _unit[victim] == MECHA else 0.0)
				if Rules.point_segment_distance(center, ends[0], ends[1]) <= reach:
					_hurt_unit(victim, Rules.BEAM_UNIT)
		Rules.Attack.STOMP:
			for i in _city.size():
				var near := Rules.building_near_point(_city[i], pos)
				if _srv_hp[i] > 0.0 and Vector2(near.x - pos.x, near.z - pos.z).length() <= Rules.STOMP_OUTER:
					_damage_building(i, Rules.STOMP_BUILDING)
			for victim in _army.duplicate():
				var u: int = _unit[victim]
				var at := _unit_pos(victim)
				var dist := Vector2(at.x - pos.x, at.z - pos.z).length()
				if u == FOOT and dist <= Rules.STOMP_INNER or (u == TANK or u == MECHA) and dist <= Rules.STOMP_OUTER:
					_hurt_unit(victim, Rules.STOMP_UNIT)
	rpc_clients(&"_rpc_attack_fx", kind, pos, yaw, pitch)
	_attack_fx(kind, pos, yaw, pitch)


## Anfang und Ende des Atomstrahls (endet am Boden).
func _beam_ends(pos: Vector3, yaw: float, pitch: float) -> Array[Vector3]:
	var from := pos + Vector3(0, Rules.MONSTER_HEAD, 0)
	var dir := Rules.aim_dir(yaw, pitch)
	var length := Rules.BEAM_RANGE
	if dir.y < -0.01:
		length = minf(length, from.y / -dir.y)
	return [from, from + dir * length]


## Durch Häuser laufen: Was das Monster berührt, bröckelt.
func _tick_trample(delta: float) -> void:
	var pos := _avatars.get_raw_position(_monster)
	if _avatars.get_avatar(_monster) == null:
		return
	for i in _city.size():
		if _srv_hp[i] > 0.0 and Rules.building_box(_city[i], Rules.TRAMPLE_REACH).has_point(Vector3(pos.x, 1.0, pos.z)):
			_damage_building(i, Rules.TRAMPLE_DPS * delta)


func _damage_building(index: int, amount: float) -> void:
	_srv_hp[index] = maxf(0.0, _srv_hp[index] - amount)
	_dirty[index] = true


## Geänderte Häuser an alle (ganze Lebenspunkte, 0 = eingestürzt) und selbst übernehmen.
func _flush_buildings() -> void:
	if _dirty.is_empty():
		return
	var data := PackedInt32Array()
	for index: int in _dirty:
		data.append(index)
		data.append(ceili(_srv_hp[index]))
	_dirty.clear()
	rpc_clients(&"_rpc_buildings", data)
	_apply_buildings(data)


# --- Server: Armee ---------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(yaw: float, pitch: float) -> void:
	_server_fire(get_sender_id(), yaw, pitch)


func _server_fire(id: int, yaw: float, pitch: float) -> void:
	if not is_server() or not _running or _game_over or not _army.has(id) or not is_finite(yaw) or not is_finite(pitch):
		return
	var u: int = _unit[id]
	if u == DOWN or _elapsed + COOLDOWN_SLACK < float(_next_fire.get(id, 0.0)):
		return
	_next_fire[id] = _elapsed + Rules.UNIT_COOLDOWN[u]
	var target := _avatars.get_raw_position(_monster)
	var from := _unit_pos(id) + Vector3(0, _muzzle_height(u), 0)
	var reach: float = Rules.UNIT_RANGE[u]
	var hit := false
	var to := Vector3.ZERO
	var chest := target + Vector3(0, Rules.MONSTER_HEIGHT * 0.5, 0)
	if u == MECHA:
		hit = Vector2(target.x - from.x, target.z - from.z).length() <= reach
		to = chest if hit else from + Rules.aim_dir(yaw, 0.0) * reach
	else:
		var dir := Rules.aim_dir(yaw, pitch)
		if u == JET:
			var to_monster := (chest - from).normalized()
			if Rules.aim_dir(yaw, 0.0).dot(Vector3(to_monster.x, 0, to_monster.z).normalized()) >= Rules.JET_LOCK_COS:
				dir = to_monster # die Rakete sucht sich das Monster
		var t := Rules.ray_monster(from, dir, reach, target)
		to = from + dir * (t if t >= 0.0 else reach)
		if dir.y < -0.01:
			to = from + dir * minf(from.distance_to(to), from.y / -dir.y)
		var wall := Rules.first_block(_city, _srv_hp, from, to)
		if wall >= 0:
			var stop: Variant = Rules.building_box(_city[wall]).intersects_segment(from, to)
			to = stop if stop != null else to
		else:
			hit = t >= 0.0
	var new_hp := maxf(0.0, _monster_hp - Rules.UNIT_DAMAGE[u]) if hit else _monster_hp
	rpc_clients(&"_rpc_shot", id, u, from, to, hit, new_hp)
	_shot(id, u, from, to, hit, new_hp)
	if _monster_hp <= 0.0:
		_end(false)


func _muzzle_height(u: int) -> float:
	match u:
		TANK: return 2.0
		JET: return 1.0
		MECHA: return 8.0
	return Rules.EYE_Y


## Position einer Einheit, wie der Server sie zuletzt gehört hat.
func _unit_pos(id: int) -> Vector3:
	return _avatars.get_raw_position(id)


## Schaden an einer Einheit der Armee; Fußsoldaten und Jets fallen sofort.
func _hurt_unit(id: int, amount: float) -> void:
	if float(_protect_until.get(id, 0.0)) > _elapsed:
		return
	var u: int = _unit[id]
	var hp: float = _unit_hp[id] - amount
	if u == FOOT or u == JET or hp <= 0.0:
		_free_vehicle_of(id, true)
		_respawn_at[id] = _elapsed + Rules.RESPAWN_TIME
		_set_unit_all(id, DOWN, 0.0, false, Vector3.ZERO)
	else:
		_set_unit_all(id, u, hp, false, Vector3.ZERO)


## Server: Einheit setzen und an alle schicken. teleport: der Spieler springt nach pos.
func _set_unit_all(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	if teleport:
		_protect_until[id] = _elapsed + PROTECT_TIME
		_avatars._latest[id] = [pos, 0.0, "idle", 0.0] # bis der Spieler die neue Stelle meldet
	rpc_clients(&"_rpc_unit", id, u, hp, teleport, pos)
	_set_unit(id, u, hp, teleport, pos)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_interact() -> void:
	_server_interact(get_sender_id())


## Einsteigen (Panzer, Jet) oder aussteigen.
func _server_interact(id: int) -> void:
	if not is_server() or not _running or _game_over or not _army.has(id):
		return
	var pos := _unit_pos(id)
	match _unit[id]:
		FOOT:
			for i in _tanks.size():
				var tank: Dictionary = _tanks[i]
				if tank["ready"] and tank["driver"] < 0 and _flat_dist(pos, tank["pos"]) <= Rules.BOARD_RANGE:
					tank["driver"] = id
					_send_vehicles()
					_set_unit_all(id, TANK, Rules.UNIT_HP[TANK], true, tank["pos"])
					return
			for i in _jets.size():
				var jet: Dictionary = _jets[i]
				if jet["ready"] and jet["driver"] < 0 and _flat_dist(pos, jet["spot"]) <= Rules.BOARD_RANGE + 1.5:
					jet["driver"] = id
					_fuel[id] = Rules.JET_FUEL
					_send_vehicles()
					_set_unit_all(id, JET, Rules.UNIT_HP[JET], true, jet["spot"])
					return
		TANK:
			for tank: Dictionary in _tanks:
				if tank["driver"] == id:
					tank["driver"] = -1
					tank["pos"] = Vector3(pos.x, 0, pos.z)
			_send_vehicles()
			_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], false, Vector3.ZERO)
		JET:
			_land_jet(id)


## Jet landet wieder auf seinem Platz, der Pilot steigt aus.
func _land_jet(id: int) -> void:
	for i in _jets.size():
		if _jets[i]["driver"] == id:
			_jets[i]["driver"] = -1
			_jets[i]["ready"] = false
			_vehicle_wait["jet%d" % i] = _elapsed + 3.0
			_send_vehicles()
			_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, (_jets[i]["spot"] as Vector3) + Vector3(4, 0, 0))
			return


## Fahrzeug eines Spielers freigeben; destroyed: es ist kaputt und kommt später wieder.
func _free_vehicle_of(id: int, destroyed := false) -> void:
	var changed := false
	for i in _tanks.size():
		if _tanks[i]["driver"] == id:
			_tanks[i]["driver"] = -1
			if destroyed:
				_tanks[i]["ready"] = false
				_tanks[i]["pos"] = Rules.TANK_SPOTS[i]
				_vehicle_wait["tank%d" % i] = _elapsed + Rules.TANK_RESPAWN
			changed = true
	for i in _jets.size():
		if _jets[i]["driver"] == id:
			_jets[i]["driver"] = -1
			_jets[i]["ready"] = false
			_vehicle_wait["jet%d" % i] = _elapsed + (Rules.JET_RESPAWN if destroyed else 3.0)
			changed = true
	if _mecha["driver"] == id:
		_mecha["driver"] = -1
		_mecha["ready"] = false
		_vehicle_wait["mecha"] = _elapsed + Rules.MECHA_RESPAWN
		changed = true
	_fuel.erase(id)
	if changed and is_server():
		_send_vehicles()


## Rückkehr der Erwischten, Treibstoff der Jets, Fahrzeuge wieder bereit.
func _tick_units(delta: float) -> void:
	for id: int in _respawn_at.keys():
		if _elapsed >= float(_respawn_at[id]):
			_respawn_at.erase(id)
			if _army.has(id):
				_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, Rules.army_spot(_army.find(id)))
	for id: int in _fuel.keys():
		_fuel[id] = float(_fuel[id]) - delta
		if float(_fuel[id]) <= 0.0:
			_land_jet(id)
	var changed := false
	for key: String in _vehicle_wait.keys():
		if _elapsed < float(_vehicle_wait[key]):
			continue
		_vehicle_wait.erase(key)
		if key == "mecha":
			_mecha["ready"] = true
		elif key.begins_with("tank"):
			_tanks[int(key.substr(4))]["ready"] = true
		else:
			_jets[int(key.substr(3))]["ready"] = true
		changed = true
	if changed:
		_send_vehicles()


## Mecha: Stehen genug Soldaten zu Fuß lange genug zugleich auf der Plattform, startet er. Pilot ist,
## wer am längsten draufsteht.
func _tick_mecha_pad(delta: float) -> void:
	var on_pad: Array[int] = []
	for id in _army:
		if _unit[id] == FOOT and _flat_dist(_unit_pos(id), Rules.MECHA_PAD) <= Rules.MECHA_PAD_RADIUS:
			on_pad.append(id)
			if not _pad_since.has(id):
				_pad_since[id] = _elapsed
	for id: int in _pad_since.keys():
		if not on_pad.has(id):
			_pad_since.erase(id)
	if not _mecha["ready"] or _mecha["driver"] >= 0 or on_pad.size() < Rules.mecha_crew(_army.size()):
		_pad_time = 0.0
		return
	_pad_time += delta
	if _pad_time < Rules.MECHA_START_TIME:
		return
	_pad_time = 0.0
	on_pad.sort_custom(func(a: int, b: int) -> bool: return float(_pad_since[a]) < float(_pad_since[b]) or \
			float(_pad_since[a]) == float(_pad_since[b]) and a < b)
	var pilot := on_pad[0]
	_mecha["driver"] = pilot
	_send_vehicles()
	_set_unit_all(pilot, MECHA, Rules.UNIT_HP[MECHA], true, Rules.MECHA_PAD)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _send_vehicles() -> void:
	var state := _vehicle_state()
	rpc_clients(&"_rpc_vehicles", state)
	_apply_vehicles(state)


func _vehicle_state() -> Array:
	var tanks := _tanks.map(func(t: Dictionary) -> Array: return [t["pos"], t["driver"], t["ready"]])
	var jets := _jets.map(func(j: Dictionary) -> Array: return [j["driver"], j["ready"]])
	return [tanks, jets, [_mecha["driver"], _mecha["ready"]]]


## Ende: Rangliste (Sieger vorn; verliert die Armee, zählt ihr Schaden), Rekord, Anzeige.
func _end(monster_won: bool) -> void:
	if _game_over or not is_server():
		return
	_flush_buildings()
	var score := {}
	if _monster >= 0:
		score[_monster] = 1000000.0 if monster_won else -1.0
	var best := -1
	for id in _army:
		score[id] = float(_damage.get(id, 0.0)) if monster_won else 1000000.0
		if best < 0 or float(_damage.get(id, 0.0)) > float(_damage.get(best, 0.0)):
			best = id
	if best >= 0 and float(_damage.get(best, 0.0)) > 0.0:
		report_record([best], roundf(float(_damage[best])))
	var destroyed := Rules.destruction(_city, _srv_hp)
	NetworkManager.log_info("Kaiju-Alarm: %s gewinnt (Stadt %.0f %% zerstört, Monster %.0f/%.0f)" % [
			"das Monster" if monster_won else "die Armee", destroyed * 100.0, _monster_hp, _monster_max])
	rpc_clients(&"_rpc_game_over", monster_won)
	_game_over_fx(monster_won)
	finish(make_ranking(score))


# --- Ereignisse (auf allen Rechnern) -----------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_buildings(data: PackedInt32Array) -> void:
	_apply_buildings(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_attack_fx(kind: int, pos: Vector3, yaw: float, pitch: float) -> void:
	_attack_fx(kind, pos, yaw, pitch)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(id: int, u: int, from: Vector3, to: Vector3, hit: bool, new_hp: float) -> void:
	_shot(id, u, from, to, hit, new_hp)


@rpc("authority", "call_remote", "reliable")
func _rpc_unit(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	_set_unit(id, u, hp, teleport, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_vehicles(state: Array) -> void:
	_apply_vehicles(state)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_army.erase(id)
	_avatars.remove(id)
	_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(monster_won: bool) -> void:
	_game_over_fx(monster_won)


func _player_left(id: int) -> void:
	_vehicle_nodes.erase(id)
	_add_feed("%s ist weg." % get_player_name(id))


func _apply_buildings(data: PackedInt32Array) -> void:
	for k in range(0, data.size() - 1, 2):
		var index := data[k]
		if index < 0 or index >= _hp.size():
			continue
		var was := _hp[index]
		_hp[index] = float(data[k + 1])
		if was > 0.0 and _hp[index] <= 0.0:
			event_counts["haus"] += 1
			_collapse(index)
		elif _hp[index] < was:
			_shake_building(index)


func _shot(id: int, u: int, from: Vector3, to: Vector3, hit: bool, new_hp: float) -> void:
	event_counts["schuss"] += 1
	if hit:
		event_counts["treffer"] += 1
		_damage[id] = float(_damage.get(id, 0.0)) + _monster_hp - new_hp
	_monster_hp = new_hp
	if NetworkManager.is_dedicated_server():
		return
	var colors := { FOOT: Color(3.0, 2.6, 1.2), TANK: Color(3.0, 1.6, 0.4), JET: Color(3.0, 1.2, 0.5), MECHA: Color(1.5, 2.2, 3.0) }
	if u != MECHA:
		_tracer(from, to, colors.get(u, Color.WHITE), 0.35 if u == FOOT else 0.7)
	match u:
		FOOT: Sfx.play_at("gewehr", from, -10.0, 30.0)
		TANK: Sfx.play_at("revolver", from, 0.0, 60.0)
		JET: Sfx.play_at("boost", from, -2.0, 60.0)
		MECHA: Sfx.play_at("tung_schlag", to, 4.0, 80.0)
	if hit and u != FOOT:
		Explosion.spawn(_fx, to, 1.2 if u == TANK else 0.9, 60.0)
	elif not hit and u == TANK:
		Explosion.spawn(_fx, to, 0.6, 40.0)
	var avatar := _avatars.get_avatar(id)
	if avatar and u == MECHA:
		avatar.character.strike()


func _attack_fx(kind: int, pos: Vector3, yaw: float, pitch: float) -> void:
	event_counts["angriff"] += 1
	if NetworkManager.is_dedicated_server():
		return
	var monster := _avatars.get_avatar(_monster)
	match kind:
		Rules.Attack.SWIPE:
			if monster:
				monster.character.strike()
			Sfx.play_at("tung_schlag", pos + Vector3(0, 10, 0), 6.0, 90.0)
		Rules.Attack.BEAM:
			var ends := _beam_ends(pos, yaw, pitch)
			_show_beam(ends[0], ends[1])
			Sfx.play_at("laser", ends[0], 8.0, 120.0)
			Sfx.play_at("explosion", ends[1], 0.0, 60.0)
		Rules.Attack.STOMP:
			_show_ring(pos)
			Sfx.play_at("faellt", pos, 8.0, 120.0)
	if _camera and _camera.target and _camera.target.global_position.distance_to(pos) < 45.0:
		_camera.kick(0.6 if kind == Rules.Attack.STOMP else 0.3, 4.0)


## Einheit wechseln: Fahrzeug an die Figur, Tempo, Kollision, Rückkehr.
func _set_unit(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	event_counts["einheit"] += 1
	var old: int = _unit.get(id, FOOT)
	_unit[id] = u
	_unit_hp[id] = hp
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	if u != old:
		_attach_vehicle(id, avatar, u)
		if u == DOWN:
			_add_feed("%s wurde erwischt!" % get_player_name(id) if old == FOOT else
					"%s: %s zerstört!" % [get_player_name(id), Rules.UNIT_NAMES[old]])
			if not NetworkManager.is_dedicated_server():
				Explosion.spawn(_fx, avatar.global_position + Vector3(0, 1, 0), 0.5 if old == FOOT else 1.4, 50.0)
			if id == local_id():
				_show_message("Erwischt! Zurück in die Basis in %d s." % roundi(Rules.RESPAWN_TIME), 3.0)
		elif u == MECHA:
			_add_feed("Der Mecha ist gestartet! Pilot: %s" % get_player_name(id))
			Sfx.play("verwandeln", -2.0)
			if id == local_id():
				_show_message("Du steuerst den Mecha!\nHau das Monster!", 3.0)
		elif u == JET and id == local_id():
			_jet_heading = -PI / 2.0 # das Flugfeld liegt im Westen: Start nach Osten
			_show_message("Jet gestartet! Lenken mit der Maus.", 2.5)
	if avatar.is_local:
		if teleport:
			avatar.teleport(pos, avatar.facing)
		avatar.set_physics_process(u != JET)
		avatar.collision_mask = 1 if u == MECHA else 1 | Look.HOUSE_LAYER
		avatar.speed_factor = float(Rules.UNIT_SPEED.get(u, 1.0))
		avatar.face_camera = u == FOOT and not avatar.bot
		_set_local_controls()
	elif teleport and is_server():
		avatar.apply_remote(pos, avatar.facing, "idle")


func _apply_vehicles(state: Array) -> void:
	var tanks: Array = state[0]
	for i in mini(tanks.size(), _tanks.size()):
		_tanks[i]["pos"] = tanks[i][0]
		_tanks[i]["driver"] = tanks[i][1]
		_tanks[i]["ready"] = tanks[i][2]
	var jets: Array = state[1]
	for i in mini(jets.size(), _jets.size()):
		_jets[i]["driver"] = jets[i][0]
		_jets[i]["ready"] = jets[i][1]
	_mecha["driver"] = state[2][0]
	_mecha["ready"] = state[2][1]
	_show_vehicles()


func _game_over_fx(monster_won: bool) -> void:
	_running = false
	_game_over = true
	_monster_won = monster_won
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	var winners: Array[int] = []
	if monster_won:
		winners.append(_monster)
	else:
		winners.assign(_army)
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar and _unit.get(id, FOOT) != DOWN:
			avatar.forced_anim = "cheer"
	if _center_label:
		_message_time = 99.0
		_center_label.text = "Die Stadt liegt in Trümmern – das Monster gewinnt!" if monster_won \
				else "Die Armee hat die Stadt gerettet!"
	Sfx.play("gong" if not monster_won else "jubel", -4.0)


# --- Optik --------------------------------------------------------------------------------

func _build_world() -> void:
	Look.build_ground(_world)
	for b in _city:
		var node := Look.make_building(b)
		_world.add_child(node)
		_building_nodes.append(node)
	for i in _tanks.size():
		var tank := Look.make_tank(Color(0.85, 0.8, 0.2))
		_world.add_child(tank)
		_tank_nodes.append(tank)
		tank.add_child(_vehicle_label("Panzer"))
	for i in _jets.size():
		var jet := Look.make_jet(Color(0.85, 0.2, 0.2))
		_world.add_child(jet)
		jet.position = _jets[i]["spot"]
		_jet_nodes.append(jet)
		jet.add_child(_vehicle_label("Jet"))
	_mecha_node = Look.make_mecha(Color(0.85, 0.8, 0.2))
	_world.add_child(_mecha_node)
	_mecha_node.position = Rules.MECHA_PAD
	var pad_label := _vehicle_label("Mecha: %d zugleich auf die Plattform" % Rules.mecha_crew(_army.size()))
	pad_label.position.y = 14.0
	_mecha_node.add_child(pad_label)
	if NetworkManager.is_dedicated_server():
		return
	# Effekte einmal beim Laden anlegen (keine neuen Material-Varianten im Spiel)
	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.12, 0.12, 1.0)
	for i in 28:
		var tracer := MeshInstance3D.new()
		tracer.mesh = tracer_mesh
		tracer.material_override = Look.flat(Color(3.0, 2.6, 1.2), true).duplicate()
		tracer.visible = false
		_fx.add_child(tracer)
		_tracers.append(tracer)
	_beam = MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 1.0
	beam_mesh.bottom_radius = 1.0
	beam_mesh.height = 1.0
	beam_mesh.radial_segments = 10
	_beam.mesh = beam_mesh
	_beam.material_override = Look.flat(Color(1.2, 2.6, 3.4), true)
	_beam.visible = false
	_fx.add_child(_beam)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.material_override = Look.flat(Color(1.0, 0.9, 0.7), true)
	_ring.visible = false
	_fx.add_child(_ring)
	for i in 6:
		var dust := _make_dust()
		_fx.add_child(dust)
		_dust.append(dust)


func _vehicle_label(text: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.font_size = 40
	label.outline_size = 10
	label.no_depth_test = true
	label.position = Vector3(0, 4.0, 0)
	label.modulate = Color(1, 0.95, 0.6)
	return label


func _make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.8
	p.amount = 40
	p.lifetime = 2.2
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.5, 2.0, 3.5)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -2.0, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 1.4
	mesh.material = SurfaceMaterial.make(Color(0.7, 0.66, 0.6), SurfaceMaterial.Kind.STONE)
	p.mesh = mesh
	return p


## Haus stürzt ein: versinkt mit Staubwolke, Trümmer bleiben liegen. Kollision sofort weg.
func _collapse(index: int) -> void:
	var node := _building_nodes[index]
	var body := node.get_node_or_null("Body") as StaticBody3D
	if body:
		body.collision_layer = 0
	if NetworkManager.is_dedicated_server():
		node.visible = false
		return
	var b := _city[index]
	var size: Vector3 = b["size"]
	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "position:y", -size.y - 0.5, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(node, "rotation:z", 0.12 if index % 2 == 0 else -0.12, 1.6)
	tween.chain().tween_callback(node.hide)
	var rubble := Look.make_rubble(b)
	_world.add_child(rubble)
	var dust := _dust[_dust_next % _dust.size()]
	_dust_next += 1
	dust.global_position = (b["pos"] as Vector3) + Vector3(0, 1.5, 0)
	dust.restart()
	Sfx.play_at("broeckeln", b["pos"], 6.0, 90.0)
	Sfx.play_at("faellt", b["pos"], 0.0, 70.0)


func _shake_building(index: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var node := _building_nodes[index]
	var damage := 1.0 - _hp[index] / float(_city[index]["hp"])
	node.rotation.z = (0.05 if index % 2 == 0 else -0.05) * damage
	node.rotation.x = (0.04 if index % 3 == 0 else -0.04) * damage


func _tracer(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	if _tracers.is_empty() or from.distance_to(to) < 0.5:
		return
	var tracer := _tracers[_tracer_next % _tracers.size()]
	_tracer_next += 1
	(tracer.material_override as StandardMaterial3D).albedo_color = color
	tracer.visible = true
	tracer.global_position = (from + to) / 2.0
	tracer.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	tracer.scale = Vector3(width / 0.12, width / 0.12, from.distance_to(to))
	var tween := tracer.create_tween()
	tween.tween_property(tracer, "scale:x", 0.01, 0.15)
	tween.parallel().tween_property(tracer, "scale:y", 0.01, 0.15)
	tween.tween_callback(tracer.hide)


func _show_beam(from: Vector3, to: Vector3) -> void:
	if _beam == null:
		return
	_beam.visible = true
	_beam.global_position = (from + to) / 2.0
	_beam.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	_beam.rotate_object_local(Vector3.RIGHT, PI / 2.0) # Zylinder liegt längs -Z
	var length := from.distance_to(to)
	_beam.scale = Vector3(Rules.BEAM_RADIUS * 0.6, length, Rules.BEAM_RADIUS * 0.6)
	var tween := _beam.create_tween()
	tween.tween_interval(0.4)
	tween.tween_property(_beam, "scale:x", 0.01, 0.35)
	tween.parallel().tween_property(_beam, "scale:z", 0.01, 0.35)
	tween.tween_callback(_beam.hide)


func _show_ring(pos: Vector3) -> void:
	if _ring == null:
		return
	_ring.visible = true
	_ring.global_position = pos + Vector3(0, 0.4, 0)
	_ring.scale = Vector3.ONE
	var tween := _ring.create_tween()
	tween.tween_property(_ring, "scale", Vector3(Rules.STOMP_OUTER, 2.0, Rules.STOMP_OUTER), 0.45).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_ring.hide)
	var dust := _dust[_dust_next % _dust.size()]
	_dust_next += 1
	dust.global_position = pos + Vector3(0, 0.5, 0)
	dust.restart()


## Fahrzeug (oder nichts) an die Figur hängen; Figur sitzt dann darin.
func _attach_vehicle(id: int, avatar: PlayerAvatar, u: int) -> void:
	var old: Node3D = _vehicle_nodes.get(id)
	if old and is_instance_valid(old):
		old.queue_free()
	_vehicle_nodes.erase(id)
	avatar.hide_model = u == DOWN
	avatar.forced_anim = "sit" if u == TANK or u == JET or u == MECHA else ""
	avatar.character.position = Vector3.ZERO
	if u == DOWN or u == FOOT:
		return
	var color := NetworkManager.get_player_color(id)
	var node: Node3D
	match u:
		TANK: node = Look.make_tank(color)
		JET: node = Look.make_jet(color)
		MECHA: node = Look.make_mecha(color)
	node.name = Look.NODE_VEHICLE
	avatar.add_child(node)
	_vehicle_nodes[id] = node


## Fahrzeuge drehen sich mit der Figur, die Figur sitzt darin; Panzertürme zielen aufs Monster.
func _update_vehicle_looks() -> void:
	var monster := _avatars.get_avatar(_monster)
	for id: int in _vehicle_nodes:
		var node: Node3D = _vehicle_nodes[id]
		var avatar := _avatars.get_avatar(id)
		if avatar == null or not is_instance_valid(node):
			continue
		var u: int = _unit.get(id, FOOT)
		node.rotation.y = avatar.facing
		avatar.character.position = (SEAT.get(u, Vector3.ZERO) as Vector3).rotated(Vector3.UP, avatar.facing)
		if u == TANK and monster:
			var turret: Node3D = node.get_node("Turret")
			var to := monster.global_position - avatar.global_position
			turret.rotation.y = atan2(-to.x, -to.z) - avatar.facing
		elif u == MECHA:
			var swing := sin(_elapsed * 5.0) * 0.4 if avatar.anim == "run" or avatar.velocity.length() > 0.5 else 0.0
			(node.get_node("LegL") as Node3D).rotation.x = swing
			(node.get_node("LegR") as Node3D).rotation.x = -swing


## Geparkte Fahrzeuge zeigen, wenn sie frei und bereit sind.
func _show_vehicles() -> void:
	for i in mini(_tank_nodes.size(), _tanks.size()):
		_tank_nodes[i].visible = _tanks[i]["ready"] and _tanks[i]["driver"] < 0
		_tank_nodes[i].position = _tanks[i]["pos"]
	for i in mini(_jet_nodes.size(), _jets.size()):
		_jet_nodes[i].visible = _jets[i]["ready"] and _jets[i]["driver"] < 0
	if _mecha_node:
		_mecha_node.visible = _mecha["ready"] and _mecha["driver"] < 0


# --- Lokal: Eingabe, Figur, Jets, Kamera ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _game_over or not _running:
		return
	var own := _avatars.local_avatar
	if own == null or own.bot or GameManager.local_menu_open:
		return
	if own.player_id == _monster:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		if event.is_action_pressed(&"primary"):
			_try_attack(Rules.Attack.SWIPE, _camera.yaw, 0.0)
		elif event.is_action_pressed(&"aim"):
			_try_attack(Rules.Attack.BEAM, _camera.yaw, _camera.pitch + 0.25)
		elif event.is_action_pressed(&"jump") and not event.is_echo():
			_try_attack(Rules.Attack.STOMP, _camera.yaw, 0.0)
	elif event.is_action_pressed(&"interact") and not event.is_echo():
		rpc_server(&"_rpc_interact")


func _try_attack(kind: int, yaw: float, pitch: float) -> void:
	if _local_cd[kind] > 0.0 or not _running or _game_over:
		return
	_local_cd[kind] = [Rules.SWIPE_COOLDOWN, Rules.BEAM_COOLDOWN, Rules.STOMP_COOLDOWN][kind]
	var own := _avatars.local_avatar
	if own:
		own.facing = yaw
	rpc_server(&"_rpc_attack", kind, yaw, pitch)


func _try_fire(yaw: float, pitch: float) -> void:
	var u: int = _unit.get(local_id(), DOWN)
	if _local_fire_cd > 0.0 or u == DOWN or not _running or _game_over:
		return
	_local_fire_cd = Rules.UNIT_COOLDOWN[u]
	rpc_server(&"_rpc_fire", yaw, pitch)


func _set_local_controls() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	own.controls_enabled = _running and not _game_over and _unit.get(own.player_id, FOOT) != DOWN


func _update_local(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	if _camera:
		own.camera_yaw = _camera.yaw
	if not _running or _game_over:
		return
	var id := own.player_id
	var u: int = _unit.get(id, FOOT)
	if u == JET:
		_fly_jet(own, delta)
	if own.bot:
		if id == _monster:
			_bot_monster(own, delta)
		else:
			_bot_army(own, delta)
	elif id != _monster and u != DOWN and _camera and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and not GameManager.local_menu_open and Input.is_action_pressed(&"primary"):
		var angles := _aim_angles(own)
		_try_fire(angles.x, angles.y)


## Eigener Jet: fliegt immer vorwärts in fester Höhe und dreht zur Blickrichtung (Bots: zum Ziel).
func _fly_jet(own: PlayerAvatar, delta: float) -> void:
	var want := _camera.yaw if _camera and not own.bot else _jet_heading
	if own.bot:
		var monster := _avatars.get_avatar(_monster)
		if monster:
			var to := monster.global_position - own.global_position
			want = atan2(-to.x, -to.z)
	var pos := own.global_position
	if absf(pos.x) > Rules.WORLD_HALF - 8.0 or absf(pos.z) > Rules.WORLD_HALF - 8.0:
		want = atan2(pos.x, pos.z) # zurück zur Mitte
	var diff := wrapf(want - _jet_heading, -PI, PI)
	_jet_heading += clampf(diff, -Rules.JET_TURN * delta, Rules.JET_TURN * delta)
	pos += Vector3(-sin(_jet_heading), 0, -cos(_jet_heading)) * Rules.JET_SPEED * delta
	pos.y = move_toward(pos.y, Rules.JET_Y, 10.0 * delta)
	own.global_position = pos
	own.velocity = Vector3.ZERO
	own.facing = _jet_heading
	own.anim = "sit"
	own.character.anim = "sit"
	own.character.rotation.y = _jet_heading


## Zielwinkel vom Lauf aus zu dem Punkt, auf den die Kamera zeigt (Monster, sonst weit weg).
func _aim_angles(own: PlayerAvatar) -> Vector2:
	var u: int = _unit.get(own.player_id, FOOT)
	var from := own.global_position + Vector3(0, _muzzle_height(u), 0)
	if u == JET or u == MECHA:
		return Vector2(own.facing if u == JET else _camera.yaw, 0.0)
	var cam := _camera.camera.global_transform
	var dir := -cam.basis.z
	var monster := _avatars.get_avatar(_monster)
	var point := cam.origin + dir * 150.0
	if monster:
		var t := Rules.ray_monster(cam.origin, dir, 250.0, monster.global_position)
		if t >= 0.0:
			point = cam.origin + dir * t
	return Rules.aim_angles(from, point)


func _update_camera_mode() -> void:
	var own := _avatars.local_avatar
	var mode: int = -1 if own == null or own.player_id == _monster else _unit.get(own.player_id, FOOT)
	if mode == _camera_mode:
		return
	_camera_mode = mode
	match mode:
		-1:
			_camera.distance = 46.0
			_camera.height = 21.0
			_camera.pitch_max = 0.5
			_camera.arm_offset = Vector3.ZERO
		FOOT, DOWN:
			_camera.distance = 6.0
			_camera.height = 2.0
			_camera.pitch_max = 0.9
			_camera.arm_offset = Vector3(0.9, 0, 0)
		TANK:
			_camera.distance = 10.0
			_camera.height = 3.5
			_camera.pitch_max = 0.8
			_camera.arm_offset = Vector3.ZERO
		JET:
			_camera.distance = 16.0
			_camera.height = 3.0
			_camera.pitch_max = 0.4
			_camera.arm_offset = Vector3.ZERO
		MECHA:
			_camera.distance = 22.0
			_camera.height = 11.0
			_camera.pitch_max = 0.6
			_camera.arm_offset = Vector3.ZERO
	if _camera._arm:
		_camera._arm.spring_length = _camera.distance
		# Soldaten: die Kamera rückt auch vor Häusern näher
		_camera._arm.collision_mask = 1 | Look.HOUSE_LAYER if mode == FOOT or mode == DOWN or mode == TANK else 1


func _update_camera() -> void:
	_update_camera_mode()
	var own := _avatars.local_avatar
	if own == null:
		var monster := _avatars.get_avatar(_monster)
		if monster and _camera.target != monster:
			_camera.target = monster
		show_spectating(_monster)


# --- Bots ---------------------------------------------------------------------------------

func _bot_brain(pos: Vector3) -> Vector2:
	if _bot_goal == Vector3.INF:
		return Vector2.ZERO
	var u: int = _unit.get(local_id(), FOOT)
	var next := _bot_goal
	if local_id() != _monster and u != MECHA:
		# Wegpunkt nur ab und zu neu suchen (kostet viele Strahltests)
		_bot_wp_time -= get_physics_process_delta_time()
		if _bot_wp_time <= 0.0 or _bot_wp_goal != _bot_goal or _flat_dist(pos, _bot_wp) < 1.5:
			_bot_wp_time = 0.25
			_bot_wp_goal = _bot_goal
			_bot_wp = Rules.waypoint(_city, _hp, pos, _bot_goal)
		next = _bot_wp
	var flat := Vector2(next.x - pos.x, next.z - pos.z)
	if flat.length() < 1.2:
		return Vector2.ZERO
	return flat.normalized()


## Monster-Bot: läuft zum nächsten großen Haus und haut drauf, stampft, wenn Armee nah ist, und
## brennt mit dem Strahl Häuserreihen oder Fahrzeuge weg.
func _bot_monster(own: PlayerAvatar, delta: float) -> void:
	var pos := own.global_position
	_bot_think -= delta
	if _bot_target < 0 or _hp[_bot_target] <= 0.0 or _elapsed - _bot_target_since > 12.0:
		_bot_target = _bot_pick_building(pos)
		_bot_target_since = _elapsed
	if _bot_target >= 0:
		var near := Rules.building_near_point(_city[_bot_target], pos)
		_bot_goal = pos if _flat_dist(near, pos) < Rules.SWIPE_RANGE - 4.0 else near
	if _bot_think > 0.0:
		return
	_bot_think = BotLevel.reaction(0.25)
	# Armee in der Nähe: stampfen oder hauen
	var foot_near := 0
	var closest := -1
	var closest_d := INF
	for id in _army:
		var u: int = _unit.get(id, FOOT)
		var avatar := _avatars.get_avatar(id)
		if avatar == null or u == DOWN or u == JET:
			continue
		var d := _flat_dist(avatar.global_position, pos)
		if u == FOOT and d < Rules.STOMP_INNER - 1.0 or u != FOOT and d < Rules.STOMP_OUTER - 2.0:
			foot_near += 1
		if d < closest_d:
			closest_d = d
			closest = id
	if foot_near > 0 and _local_cd[Rules.Attack.STOMP] <= 0.0:
		_try_attack(Rules.Attack.STOMP, own.facing, 0.0)
		return
	if closest >= 0 and closest_d < Rules.SWIPE_RANGE - 2.0 and _local_cd[Rules.Attack.SWIPE] <= 0.0:
		var at := _avatars.get_avatar(closest).global_position
		_try_attack(Rules.Attack.SWIPE, atan2(-(at.x - pos.x), -(at.z - pos.z)) + randf_range(-1, 1) * BotLevel.aim_error(0.1), 0.0)
		return
	if _local_cd[Rules.Attack.BEAM] <= 0.0:
		var shot := _bot_beam_aim(pos)
		if shot != Vector2.INF:
			_try_attack(Rules.Attack.BEAM, shot.x + randf_range(-1, 1) * BotLevel.aim_error(0.05), shot.y)
			return
	if _bot_target >= 0 and _local_cd[Rules.Attack.SWIPE] <= 0.0:
		var near := Rules.building_near_point(_city[_bot_target], pos)
		if _flat_dist(near, pos) < Rules.SWIPE_RANGE - 1.0:
			var center: Vector3 = _city[_bot_target]["pos"]
			_try_attack(Rules.Attack.SWIPE, atan2(-(center.x - pos.x), -(center.z - pos.z)), 0.0)


## Nächstes Haus mit viel Lebenspunkten (näher ist besser).
func _bot_pick_building(pos: Vector3) -> int:
	var best := -1
	var best_score := INF
	for i in _city.size():
		if _hp[i] <= 0.0:
			continue
		var score := _flat_dist(_city[i]["pos"], pos) - _hp[i] * 0.15
		if score < best_score:
			best_score = score
			best = i
	return best


## Wohin mit dem Strahl? Zuerst Jets und Mecha, sonst eine Richtung mit mindestens drei Häusern.
func _bot_beam_aim(pos: Vector3) -> Vector2:
	var head := pos + Vector3(0, Rules.MONSTER_HEAD, 0)
	for id in _army:
		var u: int = _unit.get(id, FOOT)
		var avatar := _avatars.get_avatar(id)
		if avatar and (u == JET or u == MECHA or u == TANK) and head.distance_to(avatar.global_position) < Rules.BEAM_RANGE - 5.0:
			return Rules.aim_angles(head, avatar.global_position + Vector3(0, 6.0 if u == MECHA else 1.0, 0))
	var best := Vector2.INF
	var best_count := 2
	for k in 12:
		var yaw := TAU * k / 12.0
		var ends := _beam_ends(pos, yaw, -0.26)
		var count := 0
		for i in _city.size():
			if _hp[i] > 0.0 and Rules.building_box(_city[i], 1.0).intersects_segment(ends[0], ends[1]) != null:
				count += 1
		if count > best_count:
			best_count = count
			best = Vector2(yaw, -0.26)
	return best


## Armee-Bot: Mecha starten, in Panzer oder Jet steigen, sonst mit Abstand und freier Sicht schießen.
func _bot_army(own: PlayerAvatar, delta: float) -> void:
	var id := own.player_id
	var u: int = _unit.get(id, FOOT)
	var monster := _avatars.get_avatar(_monster)
	if u == DOWN or monster == null:
		_bot_goal = Vector3.INF
		return
	var pos := own.global_position
	var mpos := monster.global_position
	_bot_think -= delta
	if _bot_think <= 0.0:
		_bot_think = 0.4
		_bot_plan(own, u, pos, mpos)

	# Schießen: freie Sicht, in Reichweite, nach kurzer Reaktionszeit
	_bot_fire_wait -= delta
	var chest := mpos + Vector3(0, Rules.MONSTER_HEIGHT * 0.45, 0)
	var from := pos + Vector3(0, _muzzle_height(u), 0)
	var reach: float = Rules.UNIT_RANGE[u]
	if u == MECHA:
		own.facing = atan2(-(mpos.x - pos.x), -(mpos.z - pos.z))
		if _flat_dist(pos, mpos) < reach - 2.0:
			_try_fire(own.facing, 0.0)
		return
	if u == JET:
		var to := (chest - from)
		if Rules.aim_dir(_jet_heading, 0.0).dot(Vector3(to.x, 0, to.z).normalized()) > Rules.JET_LOCK_COS + 0.02 and to.length() < reach:
			_try_fire(_jet_heading, 0.0)
		return
	if from.distance_to(chest) > reach - 3.0 or Rules.blocked(_city, _hp, from, chest):
		_bot_fire_wait = BotLevel.reaction(0.3)
		return
	if _bot_fire_wait > 0.0:
		return
	var angles := Rules.aim_angles(from, chest)
	var err := BotLevel.aim_error(0.035)
	_try_fire(angles.x + randf_range(-err, err), angles.y + randf_range(-err, err) * 0.5)
	if u == FOOT:
		own.facing = angles.x


func _bot_plan(own: PlayerAvatar, u: int, pos: Vector3, mpos: Vector3) -> void:
	var dist := _flat_dist(pos, mpos)
	if u == MECHA:
		_bot_goal = mpos
		return
	if u == JET:
		_bot_goal = Vector3.INF
		return
	# Zu nah am Monster: weg da
	if dist < 16.0:
		var away := Vector3(pos.x - mpos.x, 0, pos.z - mpos.z).normalized()
		_bot_goal = pos + away * 20.0
		return
	if u == FOOT:
		# Mecha starten, wenn er bereit ist und das Monster nicht daneben steht
		if _mecha["ready"] and _mecha["driver"] < 0 and _flat_dist(mpos, Rules.MECHA_PAD) > 30.0 \
				and _elapsed > _bot_pad_skip_until:
			if _flat_dist(pos, Rules.MECHA_PAD) < Rules.MECHA_PAD_RADIUS - 1.0:
				if _bot_pad_since < 0.0:
					_bot_pad_since = _elapsed
				elif _elapsed - _bot_pad_since > 15.0: # niemand kommt dazu: erst einmal kämpfen
					_bot_pad_skip_until = _elapsed + 25.0
					_bot_pad_since = -1.0
			_bot_goal = Rules.MECHA_PAD + Vector3(float(own.player_id % 3) - 1.0, 0, float(own.player_id % 2) - 0.5)
			return
		_bot_pad_since = -1.0
		# Freies Fahrzeug in der Nähe: einsteigen
		for tank: Dictionary in _tanks:
			if tank["ready"] and tank["driver"] < 0 and _flat_dist(pos, tank["pos"]) < 40.0:
				_bot_goal = tank["pos"]
				if _flat_dist(pos, tank["pos"]) < Rules.BOARD_RANGE - 1.0:
					rpc_server(&"_rpc_interact")
				return
		for jet: Dictionary in _jets:
			if jet["ready"] and jet["driver"] < 0 and _flat_dist(pos, jet["spot"]) < 90.0 and _flat_dist(mpos, jet["spot"]) > 30.0:
				_bot_goal = jet["spot"]
				if _flat_dist(pos, jet["spot"]) < Rules.BOARD_RANGE:
					rpc_server(&"_rpc_interact")
				return
	var radius := 40.0 if u == TANK else 30.0
	var chest := mpos + Vector3(0, Rules.MONSTER_HEIGHT * 0.45, 0)
	# Schon freie Sicht und in Reichweite: stehen bleiben und schießen
	if dist < Rules.UNIT_RANGE[u] - 12.0 and not Rules.blocked(_city, _hp, pos + Vector3(0, Rules.EYE_Y, 0), chest):
		_bot_goal = pos
		return
	# Bisheriger Kampfplatz taugt noch: dabei bleiben (sonst pendelt der Bot)
	if _bot_goal != Vector3.INF and absf(_flat_dist(_bot_goal, mpos) - radius) < 12.0 \
			and not Rules.blocked(_city, _hp, _bot_goal + Vector3(0, Rules.EYE_Y, 0), chest):
		return
	# Neuer Kampfplatz: im Ring um das Monster, mit freier Sicht, nah am Bot, nicht bei den anderen
	var best := Vector3.INF
	var best_d := INF
	for k in 24:
		var angle := TAU * k / 24.0
		var spot := mpos + Vector3(cos(angle), 0, sin(angle)) * (radius + float(own.player_id % 4) * 3.0)
		spot.y = 0.0
		if absf(spot.x) > Rules.WORLD_HALF - 4.0 or absf(spot.z) > Rules.WORLD_HALF - 4.0:
			continue
		if Rules.inside_building(_city, _hp, spot, 1.0) or Rules.blocked(_city, _hp, spot + Vector3(0, Rules.EYE_Y, 0), chest):
			continue
		var d := _flat_dist(spot, pos)
		for id in _army:
			var mate := _avatars.get_avatar(id)
			if id != own.player_id and mate and _flat_dist(mate.global_position, spot) < 8.0:
				d += 25.0
		if d < best_d:
			best_d = d
			best = spot
	_bot_goal = best if best != Vector3.INF else mpos


# --- Anzeige ---------------------------------------------------------------------------------

func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _fmt_time(seconds: float) -> String:
	var s := ceili(seconds)
	return "%d:%02d" % [int(s / 60.0), s % 60]


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and not _game_over:
		_center_label.text = ""
	var destroyed := Rules.destruction(_city, _hp)
	_status_label.text = _fmt_time(_time_left)
	_hp_fill.size.x = 480.0 * clampf(_monster_hp / maxf(_monster_max, 1.0), 0.0, 1.0)
	_hp_label.text = "Monster: %d / %d" % [ceili(_monster_hp), roundi(_monster_max)]
	_city_fill.size.x = 480.0 * clampf(destroyed / Rules.DESTROY_GOAL, 0.0, 1.0)
	_city_label.text = "Stadt zerstört: %d %% von %d %%" % [floori(destroyed * 100.0), roundi(Rules.DESTROY_GOAL * 100.0)]
	var own := _avatars.local_avatar
	_cross.visible = false
	if _game_over or own == null:
		_perk_label.text = ""
		_hint_label.text = ""
		return
	var id := own.player_id
	if id == _monster:
		_perk_label.text = Keybinds.fill("{primary}: Prankenhieb %s   ·   {aim}: Atomstrahl %s   ·   {jump}: Stampfen %s") % [
				_cd_text(_local_cd[0]), _cd_text(_local_cd[1]), _cd_text(_local_cd[2])]
		_hint_label.text = "Lauf durch die Häuser und hau sie um! Die Armee will dich aufhalten." if _elapsed < 12.0 else ""
		return
	var u: int = _unit.get(id, FOOT)
	_cross.visible = u == FOOT or u == TANK
	match u:
		DOWN:
			_perk_label.text = "Erwischt – gleich geht es in der Basis weiter"
			_hint_label.text = ""
		FOOT:
			_perk_label.text = Keybinds.fill("{primary}: schießen   ·   {interact}: in Panzer oder Jet steigen")
			_hint_label.text = _foot_hint(own)
		TANK:
			_perk_label.text = Keybinds.fill("Panzer %d/%d   ·   {primary}: Kanone %s   ·   {interact}: aussteigen") % [
					ceili(_unit_hp[id]), roundi(Rules.UNIT_HP[TANK]), _cd_text(_local_fire_cd)]
			_hint_label.text = ""
		JET:
			_perk_label.text = Keybinds.fill("Jet: Maus lenkt   ·   {primary}: Raketen (zielen selbst, wenn das Monster vorn ist)   ·   {interact}: landen")
			_hint_label.text = ""
		MECHA:
			_perk_label.text = Keybinds.fill("Mecha %d/%d   ·   {primary}: Faustschlag (aus der Nähe)") % [
					ceili(_unit_hp[id]), roundi(Rules.UNIT_HP[MECHA])]
			_hint_label.text = "Lauf zum Monster und hau zu!"


func _foot_hint(own: PlayerAvatar) -> String:
	if _mecha["ready"] and _mecha["driver"] < 0 and _flat_dist(own.global_position, Rules.MECHA_PAD) < 12.0:
		var on_pad := 0
		for id in _army:
			var avatar := _avatars.get_avatar(id)
			if avatar and _unit.get(id, FOOT) == FOOT and _flat_dist(avatar.global_position, Rules.MECHA_PAD) <= Rules.MECHA_PAD_RADIUS:
				on_pad += 1
		return "Mecha-Plattform: %d von %d Soldaten da" % [on_pad, Rules.mecha_crew(_army.size())]
	if _elapsed < 15.0:
		return "Panzer stehen in der Basis, Jets auf dem Flugfeld im Westen, der Mecha startet zu dritt auf der Plattform."
	return ""


func _cd_text(cd: float) -> String:
	return "bereit" if cd <= 0.05 else "%d s" % ceili(cd)


func _build_hud() -> void:
	_status_label = _label(30, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-150, 10)
	_status_label.custom_minimum_size = Vector2(300, 0)
	_hud.add_child(_status_label)
	var bars := [[Color(0.85, 0.15, 0.12), 56.0], [Color(0.95, 0.6, 0.15), 92.0]]
	for k in 2:
		var back := ColorRect.new()
		back.color = Color(0, 0, 0, 0.55)
		back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		back.position = Vector2(-244, bars[k][1])
		back.size = Vector2(488, 26)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud.add_child(back)
		var fill := ColorRect.new()
		fill.color = bars[k][0]
		fill.position = Vector2(4, 4)
		fill.size = Vector2(480, 18)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(fill)
		var text := _label(17, Color.WHITE)
		text.position = Vector2(0, 1)
		text.size = Vector2(488, 24)
		back.add_child(text)
		if k == 0:
			_hp_fill = fill
			_hp_label = text
		else:
			_city_fill = fill
			_city_label = text
	_center_label = _label(44, Color(1, 0.85, 0.4))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -190)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_perk_label = _label(22, Color(1, 0.95, 0.7))
	_perk_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_perk_label.position = Vector2(-610, -92)
	_perk_label.custom_minimum_size = Vector2(1220, 0)
	_hud.add_child(_perk_label)
	_hint_label = _label(18, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-610, -50)
	_hint_label.custom_minimum_size = Vector2(1220, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_cross = _label(30, Color(1, 1, 1, 0.85))
	_cross.text = "+"
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cross.position = Vector2(-20, -22)
	_cross.custom_minimum_size = Vector2(40, 0)
	_cross.visible = false
	_hud.add_child(_cross)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-430, 130)
	_feed.custom_minimum_size = Vector2(410, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(19, Color(1, 0.85, 0.6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(410, 0)
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).free()
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
