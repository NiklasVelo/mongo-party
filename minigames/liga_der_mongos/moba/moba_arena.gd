extends Node3D
## MOBA-Baukasten: Einheiten, Klick-Bewegung, Fähigkeiten mit Zielen und Abklingzeiten,
## Schaden, Tod und Wiederbelebung samt Netzwerk. Ein Minispiel hängt eine MobaArena in seine
## Szene (Name „Arena“), ruft setup() und begin() auf und legt nur Karte und Regeln selbst fest.
##
## Netz (wie die anderen Minispiele): Der Server entscheidet. Clients schicken nur Wünsche
## (_rpc_cast, _rpc_attack); der Server prüft Leben, Abklingzeit und Reichweite, führt die
## Fähigkeit aus und schickt Ereignisse an alle. Die Bewegung der Figuren bleibt
## client-autoritativ (AvatarSync). Alle Spiellogik rechnet in der XZ-Ebene.
##
## Liegt dieser Ordner später in core/moba/, ändern sich nur die preload-Pfade.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaBot := preload("res://minigames/liga_der_mongos/moba/moba_bot.gd")
const MobaCamera := preload("res://minigames/liga_der_mongos/moba/moba_camera.gd")
const MobaHud := preload("res://minigames/liga_der_mongos/moba/moba_hud.gd")
const MobaMover := preload("res://minigames/liga_der_mongos/moba/moba_mover.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

## Ein Champion ist so breit (für Treffer, Kreis gegen Kreis).
const UNIT_RADIUS := 0.6
const RESPAWN_TIME := 5.0
const HP_SYNC_INTERVAL := 0.5
## Der Server lässt Angriffe etwas weiter als die Reichweite zu (Verzögerung der Positionen).
const ATTACK_SLACK := 1.2
const CAST_SLACK := 1.5
const ATTACK_REQUEST_INTERVAL := 0.15

signal unit_died(unit: MobaUnit, killer_id: int)
signal unit_respawned(unit: MobaUnit)

var avatars: AvatarSync
var pathing: MobaPathing
var host: Minigame
## Team -> Array[Vector3] (Startplätze und Wiederbelebung)
var spawns: Dictionary = {}
## Spieler-ID -> MobaUnit
var units: Dictionary = {}
var running := false
var camera: MobaCamera
var hud: MobaHud
## Warnkreise am Boden: [{pos, radius, left, total, color}]
var warnings: Array = []
## Schwebende Zahlen: [{text, pos, age, color}]
var floaters: Array = []
## Restzeit bis zur eigenen Wiederbelebung (Anzeige).
var respawn_left := 0.0
var spectate_index := 0

# Nur Server
var _time := 0.0
var _next_id := 1
var _projectiles: Array = []
var _areas: Array = []
var _sync_timer := 0.0

# Lokal
var mover: MobaMover
var _bot: MobaBot
var _attack_target := -1
var _chase_timer := 0.0
var _attack_timer := 0.0
var _cast_lock := 0.0
var _move_repeat := 0.0
var _visual_projectiles: Dictionary = {}
var _fx: Array = []
var _fx_root: Node3D


func setup(p_host: Minigame, p_avatars: AvatarSync, p_pathing: MobaPathing, p_spawns: Dictionary, p_units: Array) -> void:
	host = p_host
	avatars = p_avatars
	pathing = p_pathing
	spawns = p_spawns
	for unit: MobaUnit in p_units:
		units[unit.id] = unit
	MobaActions.register()
	_fx_root = Node3D.new()
	_fx_root.name = "Effects"
	add_child(_fx_root)
	var own := avatars.local_avatar
	if own:
		mover = MobaMover.new(pathing)
		# Variante A: die eigene Figur läuft wie ein Bot entlang des Weges (WASD ist aus)
		if CmdLine.has_flag("bot"):
			_bot = MobaBot.new(self, own.player_id)
		own.bot = true
		own.bot_brain = mover.direction
		own.jump_factor = 0.0
		own.camera_yaw = 0.0
	if not NetworkManager.is_dedicated_server():
		camera = MobaCamera.new()
		camera.name = "MobaCamera"
		add_child(camera)
		camera.make_current()
		hud = MobaHud.new()
		hud.arena = self
		var layer := CanvasLayer.new()
		layer.name = "HudLayer"
		add_child(layer)
		layer.add_child(hud)
		camera.target = own
		if own:
			camera.snap()


## Start der Runde: Der Server verteilt die Champions (zufällig, je Team ohne Doppelte).
func begin() -> void:
	if not NetworkManager.is_server():
		return
	var assignment := {}
	for team in spawns.keys():
		var pool := Champions.all()
		pool.shuffle()
		var members: Array = units.values().filter(func(u: MobaUnit) -> bool: return u.team == team)
		members.sort_custom(func(a: MobaUnit, b: MobaUnit) -> bool: return a.id < b.id)
		for i in members.size():
			assignment[members[i].id] = pool[i % pool.size()].id
	_time = 0.0
	_apply_assignment(assignment)
	_bcast(&"_rpc_assign", [assignment])


func remove_unit(id: int) -> void:
	if NetworkManager.is_server() and units.has(id):
		_apply_left(id)
		_bcast(&"_rpc_unit_left", [id])


## Position einer Einheit (auf dem Server die zuletzt gemeldete, sonst die gezeigte).
func pos_of(id: int) -> Vector3:
	if NetworkManager.is_server():
		return avatars.get_raw_position(id)
	var avatar := avatars.get_avatar(id)
	return avatar.global_position if avatar else Vector3.ZERO


func local_unit() -> MobaUnit:
	return units.get(NetworkManager.local_id())


func team_of(id: int) -> int:
	return units[id].team if units.has(id) else -1


func is_enemy(a: MobaUnit, b: MobaUnit) -> bool:
	return a.team != b.team


# --- Server: Schaden und Tod ------------------------------------------------------------

## Einzige Stelle, an der Leben abgezogen wird (Rüstung, Tod, Wertung).
func server_damage(target_id: int, amount: float, source_id: int) -> void:
	var unit: MobaUnit = units.get(target_id)
	if unit == null or not unit.alive or not running or amount <= 0.0:
		return
	var real: float = amount * 100.0 / (100.0 + unit.def.armor)
	unit.hp = maxf(0.0, unit.hp - real)
	_bcast(&"_rpc_damage", [target_id, real, unit.hp, source_id])
	if unit.hp <= 0.0:
		_server_kill(unit, source_id)


func _server_kill(unit: MobaUnit, killer_id: int) -> void:
	unit.alive = false
	unit.deaths += 1
	unit.respawn_at = _time + RESPAWN_TIME
	var killer: MobaUnit = units.get(killer_id)
	if killer and killer.team != unit.team:
		killer.kills += 1
	_bcast(&"_rpc_died", [unit.id, killer_id, RESPAWN_TIME, killer.kills if killer else 0, unit.deaths])
	NetworkManager.log_info("Liga: %s wurde von %s besiegt (%s : %s)" % [host.get_player_name(unit.id),
			host.get_player_name(killer_id), team_kills(0), team_kills(1)])
	unit_died.emit(unit, killer_id)


func team_kills(team: int) -> int:
	var total := 0
	for unit: MobaUnit in units.values():
		if unit.team == team:
			total += unit.kills
	return total


func _server_apply_slow(unit: MobaUnit, factor: float, duration: float) -> void:
	if factor >= 1.0 or duration <= 0.0:
		return
	_bcast(&"_rpc_slow", [unit.id, factor, duration])


# --- Server: Wünsche der Spieler -------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cast(slot: int, ground: Vector3) -> void:
	if not NetworkManager.is_server() or not ground.is_finite() or ground.length() > 1000.0:
		return
	_server_cast(_sender(), slot, ground)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_attack(target_id: int) -> void:
	if not NetworkManager.is_server():
		return
	_server_attack(_sender(), target_id)


func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else NetworkManager.local_id()


func _server_cast(id: int, slot: int, ground: Vector3) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.left or not unit.alive or not running or slot < 0 or slot >= 4 or unit.cd_ready[slot] > _time:
		return
	var ability: AbilityDef = unit.def.abilities[slot]
	var pos := pos_of(id)
	var flat := Vector3(ground.x - pos.x, 0.0, ground.z - pos.z)
	var aim := Vector3.ZERO
	var projectile_id := 0
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			aim = flat.normalized() if flat.length() > 0.1 else Vector3.RIGHT.rotated(Vector3.UP, avatars.get_avatar(id).facing)
			projectile_id = _next_id
			_next_id += 1
			_projectiles.append({ "id": projectile_id, "owner": id, "team": unit.team, "pos": pos + aim * 0.8,
					"dir": aim, "left": ability.range, "ability": ability })
		AbilityDef.Targeting.GROUND:
			aim = _clamp_range(pos, ground, ability.range)
			_areas.append({ "at": _time + ability.delay, "pos": aim, "owner": id, "team": unit.team, "ability": ability })
		AbilityDef.Targeting.BLINK:
			aim = pathing.nearest_free(_clamp_range(pos, ground, ability.range))
	unit.cd_ready[slot] = _time + ability.cooldown
	_bcast(&"_rpc_cast_done", [id, slot, pos, aim, projectile_id])


func _server_attack(id: int, target_id: int) -> void:
	var unit: MobaUnit = units.get(id)
	var target: MobaUnit = units.get(target_id)
	if unit == null or target == null or not unit.alive or not target.alive or not running \
			or unit.team == target.team or unit.attack_ready > _time:
		return
	if _flat_distance(pos_of(id), pos_of(target_id)) > unit.def.attack_range + ATTACK_SLACK:
		return
	unit.attack_ready = _time + unit.def.attack_interval * 0.95
	_bcast(&"_rpc_attack_done", [id, target_id])
	server_damage(target_id, unit.def.attack_damage, id)


func _clamp_range(from: Vector3, to: Vector3, max_range: float) -> Vector3:
	var delta := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if delta.length() > max_range:
		delta = delta.normalized() * max_range
	return Vector3(from.x + delta.x, 0.0, from.z + delta.z)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _physics_process(delta: float) -> void:
	if NetworkManager.is_server():
		_server_tick(delta)


func _server_tick(delta: float) -> void:
	if not running:
		return
	_time += delta
	_tick_projectiles(delta)
	_tick_areas()
	for unit: MobaUnit in units.values():
		if not unit.alive and unit.respawn_at > 0.0 and _time >= unit.respawn_at:
			unit.respawn_at = 0.0
			var points: Array = spawns[unit.team]
			var ids: Array = units.values().filter(func(u: MobaUnit) -> bool: return u.team == unit.team).map(
					func(u: MobaUnit) -> int: return u.id)
			ids.sort()
			unit.hp = unit.max_hp
			unit.alive = true
			_bcast(&"_rpc_respawn", [unit.id, points[maxi(0, ids.find(unit.id)) % points.size()], unit.hp])
			unit_respawned.emit(unit)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = HP_SYNC_INTERVAL
		var hp := {}
		for unit: MobaUnit in units.values():
			hp[unit.id] = unit.hp
		for peer in GameManager.get_viewers():
			if NetworkManager.is_peer_connected(peer):
				_rpc_hp_sync.rpc_id(peer, hp)


func _tick_projectiles(delta: float) -> void:
	for p: Dictionary in _projectiles.duplicate():
		var ability: AbilityDef = p["ability"]
		var step := minf(ability.speed * delta, p["left"])
		p["pos"] += p["dir"] * step
		p["left"] -= step
		var hit: MobaUnit = null
		for unit: MobaUnit in units.values():
			if unit.alive and unit.team != p["team"] \
					and _flat_distance(pos_of(unit.id), p["pos"]) <= ability.radius + UNIT_RADIUS:
				hit = unit
				break
		if hit or p["left"] <= 0.0 or pathing.is_solid_at(p["pos"]):
			_projectiles.erase(p)
			_bcast(&"_rpc_projectile_end", [p["id"], p["pos"], hit != null])
			if hit:
				server_damage(hit.id, ability.damage, p["owner"])
				_server_apply_slow(hit, ability.slow_factor, ability.slow_time)


func _tick_areas() -> void:
	for area: Dictionary in _areas.duplicate():
		if _time < area["at"]:
			continue
		_areas.erase(area)
		var ability: AbilityDef = area["ability"]
		_bcast(&"_rpc_area_burst", [area["pos"], ability.radius, ability.color])
		for unit: MobaUnit in units.values():
			if unit.alive and unit.team != area["team"] \
					and _flat_distance(pos_of(unit.id), area["pos"]) <= ability.radius + UNIT_RADIUS * 0.5:
				server_damage(unit.id, ability.damage, area["owner"])
				_server_apply_slow(unit, ability.slow_factor, ability.slow_time)


# --- Ereignisse vom Server (laufen auf Clients, im Host-Modus auch auf dem Server) -----------

@rpc("authority", "call_remote", "reliable")
func _rpc_assign(assignment: Dictionary) -> void:
	_apply_assignment(assignment)


func _apply_assignment(assignment: Dictionary) -> void:
	for id: int in assignment:
		var unit: MobaUnit = units.get(id)
		var def = Champions.get_def(assignment[id])
		if unit and def:
			unit.assign(def)
	running = true
	var own := local_unit()
	if own and own.def and hud:
		hud.big_text = "Du bist %s (%s)" % [own.def.display_name, own.def.role]
		hud.big_text_left = 5.0


@rpc("authority", "call_remote", "reliable")
func _rpc_unit_left(id: int) -> void:
	_apply_left(id)


func _apply_left(id: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit:
		unit.alive = false
		unit.left = true
		unit.respawn_at = 0.0
	if avatars.get_avatar(id):
		avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_cast_done(id: int, slot: int, origin: Vector3, aim: Vector3, projectile_id: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.def == null:
		return
	var ability: AbilityDef = unit.def.abilities[slot]
	unit.cd_left[slot] = ability.cooldown
	unit.cd_total[slot] = ability.cooldown
	if id == NetworkManager.local_id():
		_cast_lock = 0.0
	if NetworkManager.is_dedicated_server():
		return
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			_spawn_projectile(projectile_id, origin + Vector3.UP * 1.1, aim, ability)
			Sfx.play_at("laser", origin, -8.0, 30.0)
		AbilityDef.Targeting.GROUND:
			warnings.append({ "pos": aim, "radius": ability.radius, "left": ability.delay, "total": ability.delay,
					"color": ability.color })
			Sfx.play_at("zuendschnur", origin, -10.0, 30.0)
		AbilityDef.Targeting.BLINK:
			_spawn_burst(origin, 1.2, ability.color, 0.4)
			_spawn_burst(aim, 1.2, ability.color, 0.4)
			Sfx.play_at("sprint", aim, -8.0, 30.0)
	if ability.targeting == AbilityDef.Targeting.BLINK and id == NetworkManager.local_id() and avatars.local_avatar:
		avatars.local_avatar.teleport(aim, avatars.local_avatar.facing)
		mover.stop()
		_attack_target = -1


@rpc("authority", "call_remote", "reliable")
func _rpc_attack_done(id: int, target_id: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var from := avatars.get_avatar(id)
	var to := avatars.get_avatar(target_id)
	if from and to:
		_spawn_bolt(from.global_position + Vector3.UP * 1.3, to.global_position + Vector3.UP * 1.1,
				(units[id].def.color if units.has(id) and units[id].def else Color.WHITE))
		Sfx.play_at("laser", from.global_position, -16.0, 30.0, 0.1)


@rpc("authority", "call_remote", "reliable")
func _rpc_projectile_end(projectile_id: int, pos: Vector3, hit: bool) -> void:
	var visual: Dictionary = _visual_projectiles.get(projectile_id, {})
	if visual.has("node"):
		(visual["node"] as Node3D).queue_free()
	_visual_projectiles.erase(projectile_id)
	if hit and not NetworkManager.is_dedicated_server():
		_spawn_burst(pos + Vector3.UP * 1.0, 1.0, visual.get("color", Color.WHITE), 0.3)


@rpc("authority", "call_remote", "reliable")
func _rpc_area_burst(pos: Vector3, radius: float, color: Color) -> void:
	if warnings.size() > 0:
		var best := -1
		for i in warnings.size():
			if (warnings[i]["pos"] as Vector3).distance_to(pos) < 0.1:
				best = i
				break
		if best >= 0:
			warnings.remove_at(best)
	if NetworkManager.is_dedicated_server():
		return
	_spawn_burst(pos + Vector3.UP * 0.5, radius, color, 0.5)
	Sfx.play_at("explosion", pos, -6.0, 30.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_slow(id: int, factor: float, duration: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit:
		unit.slow_factor = factor if unit.slow_left <= 0.0 else minf(unit.slow_factor, factor)
		unit.slow_left = maxf(unit.slow_left, duration)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(id: int, amount: float, new_hp: float, source_id: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.hp = new_hp
	if NetworkManager.is_dedicated_server():
		return
	var avatar := avatars.get_avatar(id)
	if avatar:
		var mine := source_id == NetworkManager.local_id() or id == NetworkManager.local_id()
		floaters.append({ "text": str(roundi(amount)), "pos": avatar.global_position + Vector3(randf_range(-0.4, 0.4), 2.6, 0.0),
				"age": 0.0, "color": Color(1.0, 0.85, 0.3) if mine else Color(1, 1, 1, 0.8) })


@rpc("authority", "call_remote", "reliable")
func _rpc_died(id: int, killer_id: int, respawn_in: float, killer_kills: int, victim_deaths: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.alive = false
	unit.hp = 0.0
	unit.deaths = victim_deaths
	if units.has(killer_id) and units[killer_id].team != unit.team:
		units[killer_id].kills = killer_kills
	var avatar := avatars.get_avatar(id)
	if avatar:
		avatar.hide_model = true
		avatar.controls_enabled = false
		if not NetworkManager.is_dedicated_server():
			Sfx.play_at("runter", avatar.global_position, -8.0, 30.0)
			_spawn_burst(avatar.global_position + Vector3.UP, 1.5, Color(1, 1, 1), 0.5)
	if not NetworkManager.is_server():
		NetworkManager.log_info("Liga: %s wurde von %s besiegt (%s : %s)" % [host.get_player_name(id),
				host.get_player_name(killer_id), team_kills(0), team_kills(1)])
	if id == NetworkManager.local_id():
		respawn_left = respawn_in
		_attack_target = -1
		if mover:
			mover.stop()


@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(id: int, pos: Vector3, new_hp: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.alive = true
	unit.hp = new_hp
	unit.slow_left = 0.0
	var avatar := avatars.get_avatar(id)
	if avatar:
		avatar.hide_model = false
		if avatar.is_local:
			avatar.teleport(pos, avatar.facing)
			respawn_left = 0.0
			if camera:
				camera.snap()
		elif not NetworkManager.is_dedicated_server():
			avatar.global_position = pos


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_hp_sync(hp: Dictionary) -> void:
	for id: int in hp:
		var unit: MobaUnit = units.get(id)
		if unit and unit.alive:
			unit.hp = hp[id]


func _bcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)
	if not NetworkManager.is_dedicated_server():
		callv(method, args)


# --- Lokal: Eingabe ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	for unit: MobaUnit in units.values():
		unit.tick_client(delta)
	respawn_left = maxf(0.0, respawn_left - delta)
	_cast_lock = maxf(0.0, _cast_lock - delta)
	_update_effects(delta)
	if NetworkManager.is_dedicated_server():
		return
	for i in range(warnings.size() - 1, -1, -1):
		warnings[i]["left"] -= delta
		if warnings[i]["left"] < -0.5:
			warnings.remove_at(i)
	for i in range(floaters.size() - 1, -1, -1):
		floaters[i]["age"] += delta
		if floaters[i]["age"] > 0.9:
			floaters.remove_at(i)
	_update_projectiles(delta)
	_local_update(delta)
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if camera == null or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		camera.zoom_by(-0.08)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		camera.zoom_by(0.08)


func _can_act() -> bool:
	var me := local_unit()
	return running and me != null and me.alive and me.def != null and not GameManager.local_menu_open \
			and GameManager.phase == GameManager.Phase.PLAYING and avatars.local_avatar != null


func _local_update(delta: float) -> void:
	var avatar := avatars.local_avatar
	var me := local_unit()
	if avatar == null or me == null:
		return
	avatar.controls_enabled = _can_act()
	avatar.speed_factor = me.speed_factor()
	if not _can_act():
		return
	if _bot:
		_bot.think(delta)
	else:
		_read_input(delta)
	_attack_update(delta, me, avatar)


func _read_input(delta: float) -> void:
	_move_repeat -= delta
	if Input.is_action_just_pressed(MobaActions.MOVE) or (Input.is_action_pressed(MobaActions.MOVE) and _move_repeat <= 0.0):
		_move_repeat = 0.12
		var enemy := unit_at_mouse()
		if enemy and Input.is_action_just_pressed(MobaActions.MOVE):
			local_attack_unit(enemy.id)
		elif enemy == null or _attack_target < 0:
			local_move_to(mouse_ground())
			if Input.is_action_just_pressed(MobaActions.MOVE):
				_spawn_burst(mouse_ground() + Vector3.UP * 0.1, 0.5, Color(0.6, 1.0, 0.6), 0.3)
	if Input.is_action_just_pressed(MobaActions.STOP):
		local_stop()
	if Input.is_action_just_pressed(MobaActions.CENTER) and camera:
		camera.zoom = 1.0
		camera.snap()
	for slot in 4:
		if Input.is_action_just_released(MobaActions.ABILITIES[slot]):
			local_cast(slot, mouse_ground())


## Rechtsklick auf Boden / Befehl „geh dorthin“.
func local_move_to(pos: Vector3) -> void:
	var avatar := avatars.local_avatar
	if avatar == null:
		return
	_attack_target = -1
	mover.move_to(avatar.global_position, pos)


func local_attack_unit(id: int) -> void:
	var target: MobaUnit = units.get(id)
	var me := local_unit()
	if target == null or me == null or target.team == me.team or not target.alive:
		return
	_attack_target = id
	_chase_timer = 0.0


func local_stop() -> void:
	_attack_target = -1
	if mover:
		mover.stop()


## Fähigkeit slot (0..3) auf Zielpunkt ground, wenn sie bereit ist.
func local_cast(slot: int, ground: Vector3) -> void:
	var me := local_unit()
	var avatar := avatars.local_avatar
	if me == null or avatar == null or not _can_act() or me.cd_left[slot] > 0.05 or _cast_lock > 0.0:
		return
	_cast_lock = 0.25
	var flat := Vector3(ground.x - avatar.global_position.x, 0.0, ground.z - avatar.global_position.z)
	if flat.length() > 0.1:
		avatar.facing = atan2(-flat.x, -flat.z)
	_to_server(&"_rpc_cast", [slot, ground])


func _attack_update(delta: float, me: MobaUnit, avatar: PlayerAvatar) -> void:
	if _attack_target < 0:
		return
	var target: MobaUnit = units.get(_attack_target)
	if target == null or not target.alive:
		_attack_target = -1
		mover.stop()
		return
	var target_pos := pos_of(_attack_target)
	var distance := _flat_distance(avatar.global_position, target_pos)
	if distance > me.def.attack_range - 0.6:
		_chase_timer -= delta
		if _chase_timer <= 0.0 or not mover.is_moving():
			_chase_timer = 0.3
			mover.move_to(avatar.global_position, target_pos)
		return
	mover.stop()
	var flat := Vector3(target_pos.x - avatar.global_position.x, 0.0, target_pos.z - avatar.global_position.z)
	avatar.facing = atan2(-flat.x, -flat.z)
	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = ATTACK_REQUEST_INTERVAL
		_to_server(&"_rpc_attack", [_attack_target])


func _to_server(method: StringName, args: Array) -> void:
	if NetworkManager.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


## Punkt auf dem Boden (y = 0) unter der Maus.
func mouse_ground() -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	if absf(normal.y) < 0.001:
		return Vector3.ZERO
	return origin + normal * (-origin.y / normal.y)


## Gegner unter der Maus (nach Bildschirmabstand), sonst null.
func unit_at_mouse() -> MobaUnit:
	var me := local_unit()
	if camera == null or me == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var best: MobaUnit = null
	var best_dist := 48.0
	for unit: MobaUnit in units.values():
		var avatar := avatars.get_avatar(unit.id)
		if avatar == null or not unit.alive or unit.team == me.team:
			continue
		var point := avatar.global_position + Vector3.UP
		if camera.is_position_behind(point):
			continue
		var dist := camera.unproject_position(point).distance_to(mouse)
		if dist < best_dist:
			best_dist = dist
			best = unit
	return best


## Welche Fähigkeit hält der Spieler gerade gedrückt (zum Zielen)? -1 = keine.
func held_slot() -> int:
	if not _can_act() or _bot:
		return -1
	for slot in 4:
		if Input.is_action_pressed(MobaActions.ABILITIES[slot]):
			return slot
	return -1


func _update_camera() -> void:
	if camera == null:
		return
	if avatars.local_avatar:
		camera.target = avatars.local_avatar
		return
	# Zuschauer: reihum einem Champion folgen
	var ids: Array = units.keys().filter(func(id: int) -> bool: return avatars.get_avatar(id) != null)
	ids.sort()
	if ids.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		spectate_index -= 1
	var id: int = ids[posmod(spectate_index, ids.size())]
	camera.target = avatars.get_avatar(id)
	host.show_spectating(id)


# --- Lokal: Darstellung ------------------------------------------------------------------------

func _spawn_projectile(projectile_id: int, origin: Vector3, dir: Vector3, ability: AbilityDef) -> void:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = maxf(0.25, ability.radius * 0.6)
	mesh.height = mesh.radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ability.color
	mat.emission_enabled = true
	mat.emission = ability.color
	mat.emission_energy_multiplier = 3.0
	mesh.material = mat
	node.mesh = mesh
	_fx_root.add_child(node)
	node.global_position = origin
	_visual_projectiles[projectile_id] = { "node": node, "dir": dir, "speed": ability.speed, "left": ability.range + 2.0,
			"color": ability.color }


func _update_projectiles(delta: float) -> void:
	for projectile_id: int in _visual_projectiles.keys():
		var visual: Dictionary = _visual_projectiles[projectile_id]
		var step: float = visual["speed"] * delta
		(visual["node"] as Node3D).global_position += visual["dir"] * step
		visual["left"] -= step
		if visual["left"] <= 0.0:
			(visual["node"] as Node3D).queue_free()
			_visual_projectiles.erase(projectile_id)


## Kurzer Leuchtball, der sich ausdehnt und verblasst.
func _spawn_burst(pos: Vector3, radius: float, color: Color, life: float) -> void:
	if _fx_root == null:
		return
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.6)
	mesh.material = mat
	node.mesh = mesh
	_fx_root.add_child(node)
	node.global_position = pos
	node.scale = Vector3.ONE * 0.2
	_fx.append({ "node": node, "mat": mat, "age": 0.0, "life": life, "radius": radius, "color": color })


func _spawn_bolt(from: Vector3, to: Vector3, color: Color) -> void:
	if _fx_root == null:
		return
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.15
	mesh.height = 0.3
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	mesh.material = mat
	node.mesh = mesh
	_fx_root.add_child(node)
	node.global_position = from
	_fx.append({ "node": node, "age": 0.0, "life": 0.14, "from": from, "to": to })


func _update_effects(delta: float) -> void:
	for i in range(_fx.size() - 1, -1, -1):
		var fx: Dictionary = _fx[i]
		fx["age"] += delta
		var t: float = clampf(fx["age"] / fx["life"], 0.0, 1.0)
		var node: Node3D = fx["node"]
		if fx.has("from"):
			node.global_position = (fx["from"] as Vector3).lerp(fx["to"], t)
		else:
			node.scale = Vector3.ONE * lerpf(0.2, fx["radius"], sqrt(t))
			var color: Color = fx["color"]
			(fx["mat"] as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.6 * (1.0 - t))
		if t >= 1.0:
			node.queue_free()
			_fx.remove_at(i)
