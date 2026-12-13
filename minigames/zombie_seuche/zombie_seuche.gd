extends Minigame
## Zombie-Seuche: Ein zufälliger Spieler ist infiziert (Patient null) und steckt jeden an, den er
## berührt; Angesteckte jagen ab dann mit. Wer zuletzt gesund ist, gewinnt. Zum Ende hin werden die
## Zombies schneller, dafür tauchen Baseballschläger auf: Ein Treffer stößt einen Zombie weg und
## betäubt ihn kurz (keine Heilung). Nur solo.
##
## Der Server entscheidet alles (Ansteckung bei Berührung, Schläger, Treffer, Stufen, Ende). Die
## Clients schicken nur „zuschlagen“ (Blickrichtung). Den Stoß eines getroffenen Zombies führt dessen
## eigener Rechner aus (er steuert die Figur); der Server sperrt ihn so lange für Ansteckungen.

const BotLevel := preload("res://core/bot_level.gd")
const Map := preload("res://minigames/zombie_seuche/zombie_map.gd")

## Zeitlimit: 60 s bei 2 Spielern, je weiterer Spieler 5 s mehr (12 Spieler: 110 s)
const TIME_BASE := 60.0
const TIME_PER_EXTRA := 5.0
## So lange steht Patient null am Anfang still, die anderen laufen los
const GRACE := 3.0
## Berührung: waagerechter Abstand der Figuren (Mitte zu Mitte) und höchster Höhenunterschied
const TOUCH_RANGE := 1.2
const TOUCH_HEIGHT := 1.6
## Frisch Angesteckte verwandeln sich erst (stehen kurz still, stecken noch niemanden an)
const TURN_TIME := 1.2
## Stufen: ab diesem Anteil der Zeit werden die Zombies schneller (Faktor auf das Lauftempo)
const STAGE_AT: Array[float] = [0.0, 0.35, 0.6, 0.8]
const STAGE_SPEED: Array[float] = [1.0, 1.08, 1.17, 1.28]
## Baseballschläger: ab diesem Anteil der Zeit, dann alle BAT_INTERVAL Sekunden ein neuer
const BAT_FROM := 0.4
const BAT_INTERVAL := 7.0
const BAT_PICKUP := 1.3
## Schläge, bis ein Schläger zerbricht
const BAT_HITS := 3
const SWING_RANGE := 2.7
## Treffer-Kegel um die Blickrichtung (Kosinus von 70°)
const SWING_COS := 0.34
const SWING_COOLDOWN := 0.7
## Getroffener Zombie: Stoß (waagerecht, hoch) und Betäubung
const BONK_PUSH := 11.0
const BONK_LIFT := 4.5
const STUN_TIME := 1.8
const ZOMBIE_GREEN := Color(0.35, 0.75, 0.3)
## Haut der Zombies (graugrün) und ihr Stirnband
const ZOMBIE_SKIN := Color(0.42, 0.55, 0.36)
const ZOMBIE_BAND := Color(0.55, 1.0, 0.2)

var _healthy: Array[int] = []
var _zombies: Array[int] = []
## Wann jemand angesteckt wurde (Sekunden seit Start) und wie viele er angesteckt hat
var _infected_at := {}
var _infections := {}
var _zero := -1
var _running := false
var _game_over := false
var _survivors_won := false
var _elapsed := 0.0
var _time_total := 0.0
var _time_left := 0.0
var _grace_left := 0.0
var _stage := 0
## Nur zum Testen: dieser Spieler wird Patient null statt eines zufälligen
var forced_zero := -1
## Nur zum Testen: Schläger nicht von selbst auftauchen lassen
var no_auto_bats := false

# Nur Server
var _srv_bat_timer := 0.0
var _srv_swing_cd := {}
var _srv_stun_until := {} # Zombie -> _elapsed, bis dahin steckt er niemanden an
var _srv_rng := RandomNumberGenerator.new()
var _next_bat := 1

# Alle Rechner
var _map # Karte (zombie_map.gd), für freie Plätze und Bots
var _bats := {} # Schläger-ID -> Node3D am Boden (Server ohne Bild: null)
var _bat_pos := {} # Schläger-ID -> Vector3
var _carry := {} # Spieler-ID -> übrige Schläge
var _held := {} # Spieler-ID -> Node3D in der Hand
var _turn_until := {} # Spieler-ID -> _elapsed, so lange verwandelt er sich
var _stun_until := {} # Spieler-ID -> _elapsed
## Nur für den Netztest und die Tests: wie oft jedes Ereignis auf diesem Rechner ankam
var event_counts := { "angesteckt": 0, "schlaeger": 0, "aufgehoben": 0, "schlag": 0, "treffer": 0, "zerbrochen": 0, "stufe": 0 }

# Anzeige und lokale Werte
var _cd_swing := 0.0
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _perk_label: Label
var _feed: VBoxContainer
var _flash: ColorRect
var _message_time := 0.0
# Nur Testbots
var _bot_side := 1.0
var _bot_stuck := 0.0

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


## Zeitlimit in Sekunden für so viele Spieler.
static func time_limit(count: int) -> float:
	return TIME_BASE + TIME_PER_EXTRA * maxf(0.0, count - 2.0)


## Stufe (0 bis 3) zum Anteil der abgelaufenen Zeit.
static func stage_for(progress: float) -> int:
	var stage := 0
	for i in STAGE_AT.size():
		if progress >= STAGE_AT[i]:
			stage = i
	return stage


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_map = Map.build(_world, p_players.size())
	_healthy = p_players.duplicate()
	var positions := Map.spawn_points(p_players.size())
	var facings: Array[float] = []
	for pos in positions:
		facings.append(atan2(-pos.x, -pos.z)) # vom Brunnen weg nach außen
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren vorausrechnen (Standard Extrapolation, wie die Heiße Kartoffel);
	# ob eine Berührung zählt, entscheidet der Server an den Figuren, die er kennt
	_avatars.use_remote_motion("zombie_seuche")
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
		_bot_side = 1.0 if own.player_id % 2 == 0 else -1.0
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.distance = 7.5
		_camera.pitch = -0.45
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	if is_server():
		var chosen: int = forced_zero if players.has(forced_zero) else players.pick_random()
		var limit := time_limit(players.size())
		_srv_rng.randomize()
		_begin(chosen, limit)
		rpc_clients(&"_rpc_begin", chosen, limit)
	_set_local_controls()
	if _avatars.local_avatar and can_capture_mouse() and not _avatars.local_avatar.bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Alle Rechner: Patient null steht fest, die Uhr läuft.
func _begin(zero: int, limit: float) -> void:
	_zero = zero
	_time_total = limit
	_time_left = limit
	_grace_left = GRACE
	_turn(zero, -1)
	_add_feed("%s ist Patient null!" % get_player_name(zero))
	if zero == local_id():
		_show_message("Du bist infiziert!\nSteck alle an!", 3.5)
	else:
		_show_message("Lauft! %s ist infiziert!" % get_player_name(zero), 3.5)
	Sfx.play("verwandeln", -2.0)
	_set_local_controls()


func on_player_left(id: int) -> void:
	if _game_over:
		return
	_leave(id)
	rpc_clients(&"_rpc_player_left", id)
	_check_end()


func force_finish() -> void:
	_end(not _healthy.is_empty()) # Not-Ende des Frameworks: wer noch gesund ist, hat überlebt


func _process(delta: float) -> void:
	if _running and not _game_over:
		_elapsed += delta
		_time_left = maxf(0.0, _time_left - delta)
		_grace_left = maxf(0.0, _grace_left - delta)
		_cd_swing = maxf(0.0, _cd_swing - delta)
	_update_local()
	_update_looks()
	if _camera:
		_update_camera()
		_update_hud(delta)


func _physics_process(delta: float) -> void:
	if not (is_server() and _running and not _game_over):
		return
	if _zero >= 0:
		var stage := stage_for(1.0 - _time_left / maxf(1.0, _time_total))
		if stage > _stage:
			rpc_clients(&"_rpc_stage", stage)
			_set_stage(stage)
		_tick_touch()
		_tick_bats(delta)
		if not _game_over and _time_left <= 0.0:
			_end(true)


# --- Server: Ansteckung -----------------------------------------------------------------

func _tick_touch() -> void:
	if _grace_left > 0.0:
		return
	for zombie in _zombies.duplicate():
		if _elapsed < float(_turn_until.get(zombie, -1.0)) or _elapsed < float(_srv_stun_until.get(zombie, -1.0)):
			continue
		var hunter := _avatars.get_avatar(zombie)
		if hunter == null:
			continue
		for victim in _healthy.duplicate():
			var avatar := _avatars.get_avatar(victim)
			if avatar == null:
				continue
			var offset := avatar.global_position - hunter.global_position
			if Vector2(offset.x, offset.z).length() <= TOUCH_RANGE and absf(offset.y) <= TOUCH_HEIGHT:
				_infect(victim, zombie)
				if _game_over:
					return


## Nur Server: victim ist ab jetzt Zombie (by hat ihn angesteckt).
func _infect(victim: int, by: int) -> void:
	if _game_over or not _healthy.has(victim):
		return
	NetworkManager.log_info("Zombie-Seuche: %s angesteckt von %s (%.1f s)" % [
			get_player_name(victim), get_player_name(by), _elapsed])
	rpc_clients(&"_rpc_infected", victim, by, _elapsed)
	_infected(victim, by, _elapsed)
	_check_end()


func _check_end() -> void:
	if _game_over or not is_server() or _zero < 0:
		return
	if _healthy.is_empty():
		_end(false)
	elif _zombies.is_empty():
		_end(true) # alle Zombies sind gegangen: die Gesunden haben überlebt


## Nur Server: Rangliste. Wer länger gesund bleibt, ist besser; wer bis zum Schluss gesund ist,
## gewinnt (mehrere teilen sich den ersten Platz). Bei gleicher Zeit zählen die Ansteckungen.
func _end(survivors_won: bool) -> void:
	if _game_over or not is_server():
		return
	var score := {}
	for id in players:
		var healthy_for: float = 100000.0 if _healthy.has(id) else float(_infected_at.get(id, -1.0))
		score[id] = healthy_for + 0.001 * float(_infections.get(id, 0))
	rpc_clients(&"_rpc_game_over", survivors_won)
	_game_over_fx(survivors_won)
	finish(make_ranking(score))


# --- Server: Baseballschläger -----------------------------------------------------------------

func _tick_bats(delta: float) -> void:
	if _game_over:
		return
	if not no_auto_bats and 1.0 - _time_left / maxf(1.0, _time_total) >= BAT_FROM:
		_srv_bat_timer -= delta
		var limit := 1 + int(players.size() / 4.0)
		if _srv_bat_timer <= 0.0 and _bats.size() < limit and not _healthy.is_empty():
			_srv_bat_timer = BAT_INTERVAL
			_server_spawn_bat(_map.random_free_spot(_srv_rng))
	for bat_id: int in _bat_pos.keys():
		var pos: Vector3 = _bat_pos[bat_id]
		for id in _healthy:
			if _carry.has(id):
				continue
			var avatar := _avatars.get_avatar(id)
			if avatar == null:
				continue
			var offset := avatar.global_position - pos
			if Vector2(offset.x, offset.z).length() <= BAT_PICKUP and absf(offset.y) < 1.8:
				rpc_clients(&"_rpc_bat_taken", bat_id, id)
				_bat_taken(bat_id, id)
				break


## Nur Server: legt einen Schläger an die Stelle (auch für Tests).
func _server_spawn_bat(pos: Vector3) -> int:
	var bat_id := _next_bat
	_next_bat += 1
	rpc_clients(&"_rpc_bat_spawn", bat_id, pos)
	_bat_spawn(bat_id, pos)
	return bat_id


@rpc("any_peer", "call_remote", "reliable")
func _rpc_swing(yaw: float) -> void:
	_server_swing(get_sender_id(), yaw)


func _server_swing(id: int, yaw: float) -> void:
	if not is_finite(yaw) or not is_server() or not _running or _game_over or not _healthy.has(id) \
			or not _carry.has(id) or _avatars.get_avatar(id) == null:
		return
	if _elapsed < float(_srv_swing_cd.get(id, -1.0)):
		return
	_srv_swing_cd[id] = _elapsed + SWING_COOLDOWN - 0.1 # etwas Spiel für die Laufzeit
	var origin := _avatars.get_avatar(id).global_position
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var hits: Array[int] = []
	for zombie in _zombies:
		var avatar := _avatars.get_avatar(zombie)
		if avatar == null:
			continue
		var offset := avatar.global_position - origin
		var flat := Vector3(offset.x, 0.0, offset.z)
		if absf(offset.y) > 2.0 or flat.length() > SWING_RANGE:
			continue
		if flat.length() < 0.6 or flat.normalized().dot(forward) >= SWING_COS:
			hits.append(zombie)
	rpc_clients(&"_rpc_swing_fx", id)
	_swing_fx(id)
	if hits.is_empty():
		return
	for zombie in hits:
		var offset := _avatars.get_avatar(zombie).global_position - origin
		var away := Vector3(offset.x, 0.0, offset.z).normalized() if Vector2(offset.x, offset.z).length() > 0.05 else forward
		var push := ((forward + away).normalized() * BONK_PUSH) + Vector3(0, BONK_LIFT, 0)
		_srv_stun_until[zombie] = _elapsed + STUN_TIME
		rpc_clients(&"_rpc_bonk", zombie, id, push)
		_bonk(zombie, id, push)
	# Ein Schwung, der trifft, nutzt den Schläger ab (egal wie viele er erwischt)
	var left: int = int(_carry[id]) - 1
	rpc_clients(&"_rpc_bat_used", id, left)
	_bat_used(id, left)


# --- Ereignisse (auf allen Rechnern) ---------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_begin(zero: int, limit: float) -> void:
	_begin(zero, limit)


@rpc("authority", "call_remote", "reliable")
func _rpc_infected(victim: int, by: int, at: float) -> void:
	_infected(victim, by, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_stage(stage: int) -> void:
	_set_stage(stage)


@rpc("authority", "call_remote", "reliable")
func _rpc_bat_spawn(bat_id: int, pos: Vector3) -> void:
	_bat_spawn(bat_id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_bat_taken(bat_id: int, id: int) -> void:
	_bat_taken(bat_id, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_swing_fx(id: int) -> void:
	_swing_fx(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_bonk(zombie: int, by: int, push: Vector3) -> void:
	_bonk(zombie, by, push)


@rpc("authority", "call_remote", "reliable")
func _rpc_bat_used(id: int, left: int) -> void:
	_bat_used(id, left)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_leave(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(survivors_won: bool) -> void:
	_game_over_fx(survivors_won)


func _infected(victim: int, by: int, at: float) -> void:
	if not _healthy.has(victim):
		return
	event_counts["angesteckt"] += 1
	_infected_at[victim] = at
	if by >= 0:
		_infections[by] = int(_infections.get(by, 0)) + 1
	_turn(victim, by)
	if _carry.has(victim):
		_drop_bat(victim)
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		Sfx.play_at("verwandeln", avatar.global_position, 0.0, 30.0)
		_puff(avatar.global_position + Vector3(0, 1.0, 0))
	_add_feed("%s hat %s angesteckt!" % [get_player_name(by), get_player_name(victim)])
	if victim == local_id():
		_show_message("Angesteckt!\nJetzt jagst du mit.", 3.0)
		if _flash:
			_flash.color = Color(0.3, 0.9, 0.3, 0.4)
			_flash.create_tween().tween_property(_flash, "color:a", 0.0, 1.0)
		if _camera:
			_camera.kick(0.5, 6.0)
	elif by == local_id():
		_show_message("Erwischt: %s!" % get_player_name(victim), 1.5)
	elif _healthy.size() == 1 and _healthy[0] == local_id():
		_show_message("Du bist der letzte Gesunde!", 2.5)


## Alle Rechner: Spieler wird Zombie (Aussehen, Liste, kurze Verwandlung).
func _turn(id: int, by: int) -> void:
	_healthy.erase(id)
	if not _zombies.has(id):
		_zombies.append(id)
	if by >= 0:
		_turn_until[id] = _elapsed + TURN_TIME
	var avatar := _avatars.get_avatar(id)
	if avatar and avatar.character:
		var base := NetworkManager.get_player_color(id)
		avatar.character.set_color(base.lerp(ZOMBIE_SKIN, 0.75))
		# Giftgrünes Stirnband und grüner Name: auch bei grüner Spielerfarbe klar als Zombie zu erkennen
		avatar.character.set_team_color(ZOMBIE_BAND)
		avatar.character.holds_item = true # Arme nach vorn gestreckt
		avatar.step_volume_db = -4.0


func _set_stage(stage: int) -> void:
	if stage <= _stage:
		return
	_stage = stage
	event_counts["stufe"] += 1
	_add_feed("Die Zombies werden schneller!")
	Sfx.play("lampe_stufe", -2.0)
	if local_id() in _zombies:
		_show_message("Du wirst schneller!", 2.0)
	elif stage == 2 and not _healthy.is_empty():
		_show_message("Die Zombies werden schneller!\nHalte Ausschau nach Baseballschlägern!", 3.0)
	else:
		_show_message("Die Zombies werden schneller!", 2.0)


func _bat_spawn(bat_id: int, pos: Vector3) -> void:
	event_counts["schlaeger"] += 1
	_bat_pos[bat_id] = pos
	_bats[bat_id] = null
	if NetworkManager.is_dedicated_server():
		return
	var holder := Node3D.new()
	var bat := _make_bat()
	bat.rotation = Vector3(PI / 2.0, 0.0, 0.3)
	bat.position = Vector3(0, 0.6, 0)
	holder.add_child(bat)
	holder.add_child(_make_beacon())
	_world.add_child(holder)
	holder.global_position = pos
	_bats[bat_id] = holder
	Sfx.play_at("item_da", pos, 0.0, 40.0)
	if _healthy.has(local_id()) and _feed:
		_add_feed("Ein Baseballschläger ist aufgetaucht!")


func _bat_taken(bat_id: int, id: int) -> void:
	event_counts["aufgehoben"] += 1
	var node: Node3D = _bats.get(bat_id)
	_bats.erase(bat_id)
	var pos: Vector3 = _bat_pos.get(bat_id, Vector3.ZERO)
	_bat_pos.erase(bat_id)
	if node and is_instance_valid(node):
		node.queue_free()
	_carry[id] = BAT_HITS
	Sfx.play_at("item", pos, 0.0, 20.0)
	_give_bat(id)
	if id == local_id():
		_show_message(Keybinds.fill("Baseballschläger!\n{primary}: zuschlagen (%d Treffer)") % BAT_HITS, 2.5)
	else:
		_add_feed("%s hat einen Baseballschläger!" % get_player_name(id))


func _swing_fx(id: int) -> void:
	event_counts["schlag"] += 1
	var avatar := _avatars.get_avatar(id)
	if avatar:
		Sfx.play_at("tung_wurf", avatar.global_position, -3.0, 25.0)
		if id != local_id() and avatar.character:
			avatar.character.strike() # der eigene Schwung läuft schon seit dem Tastendruck


func _bonk(zombie: int, by: int, push: Vector3) -> void:
	event_counts["treffer"] += 1
	_stun_until[zombie] = _elapsed + STUN_TIME
	var avatar := _avatars.get_avatar(zombie)
	if avatar:
		Sfx.play_at("tung_schlag", avatar.global_position, 0.0, 35.0)
		if avatar.is_local:
			avatar.knockback(push)
	if zombie == local_id():
		_show_message("BONK! Kurz benommen …", STUN_TIME)
	elif by == local_id():
		_show_message("Volltreffer!", 1.0)
	_add_feed("%s haut %s weg!" % [get_player_name(by), get_player_name(zombie)])


func _bat_used(id: int, left: int) -> void:
	if not _carry.has(id):
		return
	if left > 0:
		_carry[id] = left
		return
	event_counts["zerbrochen"] += 1
	var avatar := _avatars.get_avatar(id)
	if avatar:
		Sfx.play_at("broeckeln", avatar.global_position, 0.0, 25.0)
		_puff(avatar.global_position + Vector3(0, 1.2, 0))
	_drop_bat(id)
	if id == local_id():
		_show_message("Der Schläger ist zerbrochen!", 2.0)


func _drop_bat(id: int) -> void:
	_carry.erase(id)
	var held: Node3D = _held.get(id)
	_held.erase(id)
	if held and is_instance_valid(held):
		held.queue_free()


func _leave(id: int) -> void:
	_healthy.erase(id)
	_zombies.erase(id)
	_drop_bat(id)
	_avatars.remove(id)


func _game_over_fx(survivors_won: bool) -> void:
	_running = false
	_game_over = true
	_survivors_won = survivors_won
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.speed_factor = 1.0
	var winners: Array[int] = []
	if survivors_won:
		winners.assign(_healthy)
	elif not _infected_at.is_empty():
		# Wer zuletzt angesteckt wurde, war am längsten gesund
		var last := -1.0
		for id: int in _infected_at:
			last = maxf(last, float(_infected_at[id]))
		for id: int in _infected_at:
			if float(_infected_at[id]) == last:
				winners.append(id)
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	if _center_label:
		_message_time = 99.0
		if survivors_won and not _healthy.is_empty():
			_center_label.text = "Zeit um – %s überlebt!" % _names(_healthy) if _healthy.size() <= 3 \
					else "Zeit um – %d Gesunde überleben!" % _healthy.size()
		elif survivors_won:
			_center_label.text = "Zeit um!"
		else:
			_center_label.text = "Alle angesteckt! Zuletzt gesund: %s" % _names(winners)
	Sfx.play("gong", -4.0)


func _names(ids: Array) -> String:
	return ", ".join(ids.map(func(id: int) -> String: return get_player_name(id)))


func _puff(pos: Vector3) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var puff := _make_dust()
	_world.add_child(puff)
	puff.global_position = pos
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


# --- Schläger: Modelle ---------------------------------------------------------------------

## Baseballschläger: Griff am Ursprung, Schlagfläche in +Y.
func _make_bat() -> Node3D:
	var root := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.82, 0.62, 0.35)
	wood.roughness = 0.7
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.25, 0.15, 0.1)
	var barrel := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.03
	cone.top_radius = 0.075
	cone.height = 0.95
	cone.radial_segments = 10
	barrel.mesh = cone
	barrel.position.y = 0.475
	barrel.material_override = wood
	root.add_child(barrel)
	var grip := MeshInstance3D.new()
	var grip_mesh := CylinderMesh.new()
	grip_mesh.top_radius = 0.034
	grip_mesh.bottom_radius = 0.034
	grip_mesh.height = 0.22
	grip_mesh.radial_segments = 8
	grip.mesh = grip_mesh
	grip.position.y = 0.11
	grip.material_override = dark
	root.add_child(grip)
	return root


## Leuchtender Ring am Boden und ein Lichtstrahl, damit man herumliegende Schläger findet.
func _make_beacon() -> Node3D:
	var root := Node3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.6, 1.3, 0.5)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.72
	torus.rings = 16
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = glow
	ring.position.y = 0.05
	root.add_child(ring)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.05
	cyl.height = 4.0
	cyl.radial_segments = 6
	beam.mesh = cyl
	beam.material_override = glow
	beam.position.y = 2.0
	root.add_child(beam)
	return root


## Schläger in die rechte Hand (alle Rechner, Server ohne Bild nicht).
func _give_bat(id: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var avatar := _avatars.get_avatar(id)
	if avatar == null or avatar.character == null:
		return
	var arm: Node3D = avatar.character.get_node_or_null("Model/ArmR")
	if arm == null:
		return
	var pivot := Node3D.new()
	pivot.position = Vector3(0, -0.55, 0)
	var bat := _make_bat()
	bat.rotation = Vector3(-PI / 2.0 + 0.5, 0.0, 0.0)
	pivot.add_child(bat)
	arm.add_child(pivot)
	_held[id] = pivot


func _make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 20
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -6, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.22
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.55, 0.85, 0.45)
	mesh.material = mat
	p.mesh = mesh
	return p


# --- Lokal: Eingabe, Figur, Kamera ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _game_over or not _running:
		return
	var own := _avatars.local_avatar
	if own == null or own.bot or GameManager.local_menu_open:
		return
	if event.is_action_pressed(&"primary") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_try_swing()


## yaw: Blickrichtung des Schlags (ohne Angabe die der Kamera)
func _try_swing(yaw := NAN) -> void:
	var id := local_id()
	if not _carry.has(id) or not _healthy.has(id) or _cd_swing > 0.0:
		return
	_cd_swing = SWING_COOLDOWN
	var own := _avatars.local_avatar
	var dir := yaw
	if is_nan(dir):
		dir = _camera.yaw if _camera else (own.facing if own else 0.0)
	if own:
		own.facing = dir
		own.character.strike()
	rpc_server(&"_rpc_swing", dir)


func _set_local_controls() -> void:
	_update_local()


func _update_local() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	if _camera:
		own.camera_yaw = _camera.yaw
	if not _running or _game_over:
		own.controls_enabled = false
		return
	var id := own.player_id
	if _zombies.has(id):
		var frozen := (id == _zero and _grace_left > 0.0) or _elapsed < float(_turn_until.get(id, -1.0)) \
				or _elapsed < float(_stun_until.get(id, -1.0))
		own.controls_enabled = not frozen
		own.speed_factor = STAGE_SPEED[_stage]
	else:
		own.controls_enabled = _zero >= 0
		own.speed_factor = 1.0
	if own.bot and own.controls_enabled:
		_bot_actions(own)


## Zombies leuchten schwach grün, Benommene blinken gelb, Verwandelnde flackern.
func _update_looks() -> void:
	if NetworkManager.is_dedicated_server():
		return
	var t := Time.get_ticks_msec() / 1000.0
	for id in _zombies:
		var avatar := _avatars.get_avatar(id)
		if avatar == null or avatar.character == null:
			continue
		if _elapsed < float(_stun_until.get(id, -1.0)):
			avatar.character.set_glow(Color(1.0, 0.9, 0.3), 0.5 + 0.4 * sin(t * 14.0))
		elif _elapsed < float(_turn_until.get(id, -1.0)):
			avatar.character.set_glow(ZOMBIE_GREEN, 0.4 + 0.6 * absf(sin(t * 18.0)))
		else:
			avatar.character.set_glow(ZOMBIE_GREEN, 0.25 + 0.12 * sin(t * 3.0 + id))
	for bat_id: int in _bats:
		var node: Node3D = _bats[bat_id]
		if node and is_instance_valid(node) and node.get_child_count() > 0:
			(node.get_child(0) as Node3D).rotation.y = t * 2.0


func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		if _camera.target != own:
			_camera.target = own
		return
	# Zuschauer (z. B. später beigetreten): reihum die Mitspieler
	var list: Array[int] = []
	list.assign(_avatars.avatars.keys())
	if list.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var id := list[posmod(_spectate_index, list.size())]
	show_spectating(id)
	var target := _avatars.get_avatar(id)
	if target and _camera.target != target:
		_camera.target = target


# --- Bots ---------------------------------------------------------------------------------

func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	if own == null:
		return Vector2.ZERO
	var dir := Vector2.ZERO
	if _zombies.has(own.player_id):
		dir = _bot_chase(pos)
	else:
		dir = _bot_flee(own, pos)
	return _bot_steer(own, pos, dir)


## Zombie-Bots: zum nächsten Gesunden, etwas vor ihn (wohin er läuft).
func _bot_chase(pos: Vector3) -> Vector2:
	var target := _nearest(pos, _healthy)
	if target == null:
		return Vector2.ZERO
	var goal := target.global_position + target.velocity * 0.3
	return Vector2(goal.x - pos.x, goal.z - pos.z).normalized()


## Gesunde Bots: weg von nahen Zombies (je näher, desto stärker), weg von der Mauer; ohne Gefahr
## zum nächsten Schläger.
func _bot_flee(own: PlayerAvatar, pos: Vector3) -> Vector2:
	var push := Vector2.ZERO
	var closest := INF
	for id in _zombies:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var away := Vector2(pos.x - avatar.global_position.x, pos.z - avatar.global_position.z)
		var d := maxf(away.length(), 0.3)
		closest = minf(closest, d)
		if d < 16.0:
			push += away.normalized() / (d * d)
	var half: float = _map.get_half() if _map else 20.0
	var wall := Vector2.ZERO
	for axis in 2:
		var v := pos.x if axis == 0 else pos.z
		var gap := half - absf(v)
		if gap < 5.0:
			var w := -signf(v) * (5.0 - gap) / 5.0
			wall += Vector2(w, 0.0) if axis == 0 else Vector2(0.0, w)
	if not _carry.has(own.player_id) and closest > 7.0 and not _bat_pos.is_empty():
		var best := Vector3.INF
		for bat_id: int in _bat_pos:
			var p: Vector3 = _bat_pos[bat_id]
			if best == Vector3.INF or p.distance_to(pos) < best.distance_to(pos):
				best = p
		return Vector2(best.x - pos.x, best.z - pos.z).normalized()
	if push == Vector2.ZERO:
		return (wall * 0.5).limit_length(1.0) if wall != Vector2.ZERO else Vector2(-pos.z, pos.x).normalized() * 0.4
	var dir := push.normalized() + wall * 1.2
	# Seitlich ausweichen statt geradeaus in die Ecke
	dir += push.normalized().orthogonal() * 0.35 * _bot_side
	return dir.normalized()


## Nicht stur gegen ein Hindernis laufen: Ist vorn etwas im Weg, seitlich daran vorbei.
func _bot_steer(own: PlayerAvatar, pos: Vector3, dir: Vector2) -> Vector2:
	if dir == Vector2.ZERO:
		return dir
	var from := pos + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(dir.x, 0, dir.y) * 1.6, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		_bot_stuck += get_physics_process_delta_time()
		if _bot_stuck > 2.5:
			_bot_side = -_bot_side
			_bot_stuck = 0.0
		return (dir.orthogonal() * _bot_side + dir * 0.2).normalized()
	_bot_stuck = maxf(0.0, _bot_stuck - get_physics_process_delta_time())
	if Vector2(own.velocity.x, own.velocity.z).length() < 0.5 and randf() < 0.02:
		own.bot_wants_jump = true
	return dir


func _nearest(pos: Vector3, ids: Array[int]) -> PlayerAvatar:
	var best: PlayerAvatar = null
	var best_d := INF
	for id in ids:
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.distance_to(pos) < best_d:
			best_d = avatar.global_position.distance_to(pos)
			best = avatar
	return best


## Gesunde Bots mit Schläger hauen zu, wenn ein Zombie nah genug ist.
func _bot_actions(own: PlayerAvatar) -> void:
	if not _carry.has(own.player_id) or _cd_swing > 0.0:
		return
	var zombie := _nearest(own.global_position, _zombies)
	if zombie == null:
		return
	var offset := zombie.global_position - own.global_position
	if Vector2(offset.x, offset.z).length() < SWING_RANGE - 0.6:
		var yaw := atan2(-offset.x, -offset.z) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.05)
		if _camera:
			_camera.yaw = yaw
		_try_swing(yaw)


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
	if not _game_over:
		var prefix := "Patient null erwacht … %d" % ceili(_grace_left) if _grace_left > 0.0 and _zero >= 0 \
				else _fmt_time(_time_left)
		var healthy := "%d Gesunde" % _healthy.size() if _healthy.size() != 1 else "1 Gesunder"
		var zombies := "%d Zombies" % _zombies.size() if _zombies.size() != 1 else "1 Zombie"
		_status_label.text = "%s  ·  %s  ·  %s" % [prefix, healthy, zombies]
	var id := local_id()
	if _game_over or _zero < 0:
		_perk_label.text = ""
		_hint_label.text = ""
		return
	if _zombies.has(id):
		if _elapsed < float(_stun_until.get(id, -1.0)):
			_perk_label.text = "Benommen!"
		elif _elapsed < float(_turn_until.get(id, -1.0)):
			_perk_label.text = "Du verwandelst dich …"
		else:
			_perk_label.text = "Zombie  ·  Tempo %d %%" % roundi(STAGE_SPEED[_stage] * 100.0)
		_hint_label.text = "Lauf die Gesunden an: Wer dich berührt, wird zum Zombie" if _elapsed < 12.0 else ""
	elif _healthy.has(id):
		if _carry.has(id):
			_perk_label.text = Keybinds.fill("Baseballschläger: {primary} zuschlagen  ·  noch %d Treffer") % int(_carry[id])
		elif not _bat_pos.is_empty():
			_perk_label.text = "Ein Baseballschläger liegt herum (Lichtstrahl)!"
		else:
			_perk_label.text = "Gesund"
		_hint_label.text = Keybinds.fill("{move} laufen · {jump} springen · Lass dich von keinem Zombie berühren!") \
				if _elapsed < 12.0 else ""
	else:
		_perk_label.text = ""
		_hint_label.text = "Q/E: anderen zuschauen"


func _build_hud() -> void:
	_status_label = _label(30, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-420, 16)
	_status_label.custom_minimum_size = Vector2(840, 0)
	_hud.add_child(_status_label)
	_center_label = _label(46, Color(0.7, 1.0, 0.55))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -190)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_perk_label = _label(26, Color(1, 0.95, 0.7))
	_perk_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_perk_label.position = Vector2(-600, -90)
	_perk_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_perk_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -45)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-470, 60)
	_feed.custom_minimum_size = Vector2(440, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	# Grüner Blitz über das ganze Bild, wenn man angesteckt wird
	_flash = ColorRect.new()
	_flash.color = Color(0.3, 0.9, 0.3, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_flash)


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color(0.8, 1.0, 0.7))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
