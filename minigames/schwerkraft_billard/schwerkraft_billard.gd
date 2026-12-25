extends Minigame
## Schwerkraft-Billard: Jeder reitet auf seinem Mond um eine Sonne. Alle schießen gleichzeitig ihre
## Monde los (Nachladezeit), Sonne und Planeten lenken sie mit ihrer Schwerkraft. Wer einen anderen
## Mond in die Sonne stößt, bekommt einen Punkt; wer ohne fremde Hilfe hineinfällt, verliert einen.
## Verglühte Monde kommen nach kurzer Zeit am Rand zurück. Physik: billard_space.gd, Aussehen:
## billard_look.gd.
##
## Netzwerk: Der Server rechnet alle Monde mit Regeln (Sonne, wer wen angestoßen hat) und schickt alle
## 50 ms den Zustand. Ein Schuss geht per rpc_server an den Server, der ihn prüft und an alle verteilt.
## Clients rechnen dazwischen mit derselben Physik ohne Regeln voraus und gleichen sanft an;
## Verglühen und Rückkehr kommen als eigene Ereignisse.

const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")
const Look := preload("res://minigames/schwerkraft_billard/billard_look.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Teams := preload("res://core/teams.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

enum Phase { WAIT, PLAY, OVER }

const SEND_INTERVAL := 0.05
const GAME_TIME := 90.0
const OVER_TIME := 3.0
## Zeit zwischen zwei Schüssen, bis ein verglühter Mond zurückkommt, wie lange ein Stoß als Schuld zählt.
const RELOAD := 2.5
const RESPAWN_TIME := 3.0
const CREDIT_TIME := 8.0
## Schießt der Angestoßene selbst, gilt der Stoß nur noch so lange (vergeblicher Rettungsschuss).
const RESCUE_CREDIT := 3.0
## Kraftanzeige: einmal hoch und runter in so vielen Sekunden.
const CHARGE_PERIOD := 1.6
## Figur auf dem Mond (verkleinert).
const RIDER_SCALE := 0.75
## Vorschau der Flugbahn: so viele Sekunden, so viele Punkte.
const PREVIEW_TIME := 1.4
const PREVIEW_DOTS := 18
## Führung für Neulinge: gemerkt, sobald man sich das erste Mal selbst aus dem Sog geschossen hat. So lange (s) muss der Mond im
## Sog sein, damit sie erscheint: Wer nur hindurchfliegt, braucht sie nicht.
const PULL_KEY := "schwerkraft_billard_sog"
const PULL_NOTICE := 0.3
## Bots rechnen je Physik-Tick höchstens so viele Schüsse voraus (sonst ruckelt es).
const BOT_SIMS_PER_TICK := 3

var _look := Look.new()
var _phase := Phase.WAIT
var _clock := 0.0 # Spielzeit (Planeten)
var _time_left := GAME_TIME
var _phase_left := 0.0
var _moons: Array = [] # Space.Moon je Index in players
var _reload: Array[float] = []
var _dead_left: Array[float] = []
var _points: Dictionary = {} # Spieler -> Punkte
var _knockouts: Dictionary = {} # Spieler -> Abschüsse
var _falls: Dictionary = {} # Spieler -> selbst hineingefallen
var _gone: Dictionary = {}

# Nur Server
var _send_timer := 0.0
var _ending := false

# Anzeige
var _camera: Camera3D
var _moon_nodes: Array[MeshInstance3D] = []
var _moon_offsets: Array[Vector3] = []
var _characters: Array[Character] = []
var _cheer_until: Array[float] = []
var _dots: Array[MeshInstance3D] = []
var _time := 0.0
var _charging := false
var _charge_time := 0.0
var _aim_angle := 0.0

# Bot (nur auf dem eigenen Rechner)
var _bot_rng := RandomNumberGenerator.new()
var _bot_timer := 1.5
var _bot_list: Array = []
var _bot_best: Array = []
var _bot_version := -1
var _bot_wait := 0.0

# HUD
var _hud: Control
var _time_widget: HudKit.Clock
var _board: HudKit.Board
var _fx: Fx
var _near_wall: Array[bool] = []
var _message_label: Label
var _hint_label: Label
var _power_bar: HudKit.Bar
var _message_left := 0.0
var _help: CanvasLayer
var _new_pull := false # hat sich noch nie aus dem Sog gerettet
var _pulled := 0.0 # so lange ist der eigene Mond schon im Sog
var _rescue_shot := false # seitdem selbst geschossen


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_bot_rng.randomize()
	# Kleine Runden spielen in einem kleineren Sonnensystem (gleiche Werte auf allen Rechnern)
	Space.configure(p_players.size())
	_look.build($World)
	var spots := Space.start_spots(p_players.size())
	for i in p_players.size():
		var id := p_players[i]
		_points[id] = 0
		_knockouts[id] = 0
		_falls[id] = 0
		var moon := Space.Moon.new()
		moon.index = i
		moon.pos = spots[i]
		_moons.append(moon)
		_reload.append(0.0)
		_dead_left.append(0.0)
		_cheer_until.append(0.0)
		if not NetworkManager.is_dedicated_server():
			var node := Look.moon($World, NetworkManager.get_player_color(id), id * 31 + 7)
			if is_team_mode():
				Look.ring(node, Space.MOON_RADIUS * 1.08, 0.12, 0.0, Look.glow(Teams.team_color(get_team_of(id)), 1.4))
			_moon_nodes.append(node)
			_moon_offsets.append(Vector3.ZERO)
		var character: Character = CharacterScene.instantiate()
		$World.add_child(character)
		character.setup_for_player(id)
		character.scale = Vector3.ONE * RIDER_SCALE
		if is_team_mode():
			character.set_team_color(Teams.team_color(get_team_of(id)))
		_characters.append(character)
	_build_hud()
	_help = GameHelp.make(self, "schwerkraft_billard")
	_help.step_bottom = 150.0 # über der Kraftanzeige
	PadPlay.make(self)
	_new_pull = is_participant() and not NetworkManager.is_dedicated_server() and GameHelp.is_new(PULL_KEY)
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 54.0
		# Kamera rückt bei kleinerem Sonnensystem näher heran (Bild bleibt gleich gefüllt)
		var zoom := Space.ARENA_RADIUS / Space.BASE_ARENA_RADIUS
		_camera.position = Vector3(0.0, 33.0, 21.0) * zoom
		add_child(_camera)
		_camera.look_at(Vector3(0.0, 0.0, 1.2) * zoom)
		_camera.current = true
		var dot_mat := Look.glow(Color(1.0, 0.92, 0.45), 1.5)
		for k in PREVIEW_DOTS:
			var dot := Look.sphere($World, 0.13 - k * 0.004, Vector3.ZERO, dot_mat, 6)
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dot.visible = false
			_dots.append(dot)
	_update_visuals(0.0)
	_update_hud()


func start() -> void:
	MinigameMusic.play(self, MinigameMusic.SPACE, -5.0, 5.0) # 5 dB lauter abgemischt als die Rennmusik
	_phase = Phase.PLAY
	if _camera and is_participant():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _camera:
		_show_message("Schieß die anderen in die Sonne!", 2.5)


func emotes_allowed_now(_id: int) -> bool:
	return true


func on_player_left(id: int) -> void:
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	var here: Array = _parties().filter(func(party: Array) -> bool:
		return not party.all(func(p: int) -> bool: return _gone.has(p)))
	# Ohne Gegner gibt es nichts mehr zu stoßen
	if here.is_empty() or (here.size() == 1 and _parties().size() > 1):
		force_finish()


func _parties() -> Array:
	return teams if is_team_mode() else players.map(func(id: int) -> Array: return [id])


func force_finish() -> void:
	if _ending:
		return
	_ending = true
	NetworkManager.log_info("Billard-Ende: %s" % result_line())
	finish(make_ranking(_points))


# --- Ablauf ---------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	match _phase:
		Phase.PLAY:
			_clock += delta
			var before := _time_left
			_time_left = maxf(0.0, _time_left - delta)
			if _camera:
				Sfx.countdown(before, _time_left, self)
			for i in _reload.size():
				_reload[i] = maxf(0.0, _reload[i] - delta)
			var events: Array
			if is_server():
				events = _server_tick(delta)
			else:
				events = Space.step(_moons, _clock, delta, false)
			_play_hits(events)
			_bot_tick(delta)
		Phase.OVER:
			_phase_left -= delta
			if is_server() and _phase_left <= 0.0 and not _ending:
				_ending = true
				finish(make_ranking(_points))
	if _charging:
		_charge_time += delta
		if not _can_shoot(local_id()):
			_charging = false


func _process(delta: float) -> void:
	if _camera == null:
		return
	_update_aim_angle()
	_update_visuals(delta)
	_update_effects(delta)
	_update_preview()
	_update_pull_help(delta)
	_message_left -= delta
	if _message_left <= 0.0:
		_message_label.text = ""
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or not can_capture_mouse():
		return
	if event.is_action_pressed("primary") and _can_shoot(local_id()):
		_charging = true
		_charge_time = 0.0
	elif event.is_action_released("primary") and _charging:
		_charging = false
		_update_aim_angle()
		rpc_server(&"_rpc_shot", _aim_angle, charge_power(_charge_time))
	elif event.is_action_pressed("aim") and _charging:
		_charging = false


## Kraft der Anzeige nach t Sekunden Halten: hoch bis 1, wieder runter, immer weiter.
static func charge_power(t: float) -> float:
	var f := fposmod(t / CHARGE_PERIOD, 1.0) * 2.0
	return clampf(f if f <= 1.0 else 2.0 - f, 0.0, 1.0)


func _can_shoot(id: int) -> bool:
	var i := players.find(id)
	if i < 0 or _phase != Phase.PLAY or _gone.has(id):
		return false
	return _moons[i].state == Space.State.FLY and _reload[i] <= 0.0


func _server_tick(delta: float) -> Array:
	var events := Space.step(_moons, _clock, delta, true)
	for ev: Array in events:
		if ev[0] == "sun":
			_server_sun(ev[1])
	for i in _moons.size():
		var m: Space.Moon = _moons[i]
		if m.state == Space.State.DEAD:
			_dead_left[i] -= delta
			if _dead_left[i] <= 0.0:
				var spot := Space.respawn_spot(_moons, i, _clock)
				_on_respawn(i, spot, m.version + 1)
				rpc_clients(&"_rpc_respawn", i, spot, m.version)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = SEND_INTERVAL
		_broadcast()
	if _time_left <= 0.0 and _phase == Phase.PLAY:
		_on_game_over()
		rpc_clients(&"_rpc_game_over", _points)
	return events


## Nur Server: Mond i ist verglüht. Wer ihn zuletzt angestoßen hat (vor höchstens CREDIT_TIME s, nach
## einem eigenen Schuss noch RESCUE_CREDIT s),
## bekommt einen Punkt (ein Teamkollege verliert einen); sonst verliert der Besitzer einen.
func _server_sun(i: int) -> void:
	var m: Space.Moon = _moons[i]
	var victim := players[i]
	var hitter := -1
	if m.touched_by >= 0 and m.touched_by != i and _clock - m.touched_at <= CREDIT_TIME:
		hitter = players[m.touched_by]
	var change := {}
	if hitter < 0:
		change[victim] = -1
	elif is_team_mode() and get_team_of(hitter) == get_team_of(victim):
		change[hitter] = -1
	else:
		change[hitter] = 1
	_on_sun(i, hitter, change)
	rpc_clients(&"_rpc_sun", i, hitter, change)
	if hitter >= 0:
		NetworkManager.log_info("Billard: %s schießt %s in die Sonne" % [get_player_name(hitter), get_player_name(victim)])
	else:
		NetworkManager.log_info("Billard: %s fällt selbst in die Sonne" % get_player_name(victim))


func _broadcast() -> void:
	var data := PackedFloat32Array([_clock, _time_left])
	var meta := PackedInt32Array()
	for m: Space.Moon in _moons:
		data.append_array([m.pos.x, m.pos.y, m.vel.x, m.vel.y])
		meta.append(m.state)
		meta.append(m.version)
	rpc_clients(&"_rpc_snapshot", data, meta)


## Ergebniszeile für Log und Lauf-Test: alle Spieler nach Namen mit Punkten und Abschüssen.
func result_line() -> String:
	var parts: Array[String] = []
	for id in players:
		parts.append("%s %d (%d Abschüsse, %d selbst)" % [get_player_name(id), _points[id], _knockouts[id], _falls[id]]) # noloc
	parts.sort()
	return ", ".join(parts)


# --- Eingaben am Server -----------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_shot(angle: float, power: float) -> void:
	server_shot(get_sender_id(), angle, power)


## Nur Server: Schuss prüfen und ausführen. true, wenn er zählt.
func server_shot(id: int, angle: float, power: float) -> bool:
	if not is_server() or _ending or not _can_shoot(id) or not is_finite(angle) or not is_finite(power):
		return false
	var i := players.find(id)
	var m: Space.Moon = _moons[i]
	_on_shot(i, m.pos, Space.shot_velocity(angle, clampf(power, 0.0, 1.0)), m.version + 1)
	rpc_clients(&"_rpc_shot_done", i, m.pos, m.vel, m.version)
	return true


# --- Ereignisse vom Server ----------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(data: PackedFloat32Array, meta: PackedInt32Array) -> void:
	if data.size() != 2 + _moons.size() * 4 or meta.size() != _moons.size() * 2 or _phase != Phase.PLAY:
		return
	_clock = data[0]
	_time_left = data[1]
	for i in _moons.size():
		var m: Space.Moon = _moons[i]
		var state := meta[i * 2]
		var version := meta[i * 2 + 1]
		# Ältere Zustände nicht über einen neueren Schuss oder eine Rückkehr legen; Verglühen
		# und Rückkehr kommen mit eigenem Ereignis
		if version < m.version or m.state == Space.State.GONE:
			continue
		if version == m.version and (m.state == Space.State.DEAD or state != Space.State.FLY):
			continue
		var shown := _shown_moon(i)
		m.version = version
		m.state = state
		m.pos = Vector2(data[2 + i * 4], data[3 + i * 4])
		m.vel = Vector2(data[4 + i * 4], data[5 + i * 4])
		if i < _moon_offsets.size():
			var off := shown - _moon_position(i)
			_moon_offsets[i] = off if off.length() < 3.0 else Vector3.ZERO


@rpc("authority", "call_remote", "reliable")
func _rpc_shot_done(i: int, pos: Vector2, vel: Vector2, version: int) -> void:
	if i >= 0 and i < _moons.size():
		_on_shot(i, pos, vel, version)


func _on_shot(i: int, pos: Vector2, vel: Vector2, version: int) -> void:
	var m: Space.Moon = _moons[i]
	if i < _moon_offsets.size():
		_moon_offsets[i] += _moon_position(i) - Vector3(pos.x, 0.0, pos.y)
	m.pos = pos
	m.vel = vel
	m.version = version
	m.state = Space.State.FLY
	# Nie länger als ohne Schuss: ein zweiter Rettungsschuss verlängert die Frist nicht
	m.touched_at = minf(m.touched_at, _clock - CREDIT_TIME + RESCUE_CREDIT)
	_reload[i] = RELOAD
	if players[i] == local_id():
		_charging = false
		_rescue_shot = _pulled > 0.0
	if _camera:
		var loud := clampf(vel.length() / Space.MAX_SPEED, 0.2, 1.0)
		Sfx.play_at("zoom", Vector3(pos.x, 0.5, pos.y), -10.0 + loud * 6.0, 30.0, 0.15)


@rpc("authority", "call_remote", "reliable")
func _rpc_sun(i: int, hitter: int, change: Dictionary) -> void:
	if i >= 0 and i < _moons.size():
		_on_sun(i, hitter, change)


func _on_sun(i: int, hitter: int, change: Dictionary) -> void:
	var m: Space.Moon = _moons[i]
	var victim := players[i]
	var shown := _shown_moon(i) if _camera else Vector3.ZERO
	m.state = Space.State.DEAD
	m.vel = Vector2.ZERO
	_dead_left[i] = RESPAWN_TIME
	for id: int in change:
		if _points.has(id):
			_points[id] += int(change[id])
	if hitter >= 0 and _knockouts.has(hitter) and int(change.get(hitter, 0)) > 0:
		_knockouts[hitter] += 1
	if hitter < 0:
		_falls[victim] += 1
	if _camera == null:
		return
	if i < _characters.size():
		_characters[i].burst($World, 2.5)
	_look.swallow()
	_fx.splinters(Vector3(shown.x, 0.6, shown.z), NetworkManager.get_player_color(victim), 16, 1.4)
	Sfx.play_at("zischen", shown, 2.0, 40.0)
	var hi := players.find(hitter)
	if hi >= 0:
		_cheer_until[hi] = _time + 2.0
	var me := local_id()
	if hitter < 0:
		_show_message(tr("Du bist in die Sonne gefallen! −1") if victim == me else tr("%s fällt in die Sonne (−1)") % get_player_name(victim), 2.2)
	elif int(change.get(hitter, 0)) < 0:
		_show_message(tr("%s schießt den eigenen Teamkollegen in die Sonne! −1") % get_player_name(hitter), 2.2)
	elif hitter == me:
		_show_message(tr("Treffer! %s verglüht (+1)") % get_player_name(victim), 2.2)
		Sfx.play("jubel", -8.0)
	elif victim == me:
		_show_message(tr("%s hat dich in die Sonne geschossen!") % get_player_name(hitter), 2.2)
	else:
		_show_message(tr("%s schießt %s in die Sonne") % [get_player_name(hitter), get_player_name(victim)], 1.8)


@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(i: int, pos: Vector2, version: int) -> void:
	if i >= 0 and i < _moons.size():
		_on_respawn(i, pos, version)


func _on_respawn(i: int, pos: Vector2, version: int) -> void:
	var m: Space.Moon = _moons[i]
	if _gone.has(players[i]):
		return
	m.pos = pos
	m.vel = Vector2.ZERO
	m.state = Space.State.FLY
	m.version = version
	m.touched_by = -1
	_reload[i] = 0.5
	if i < _moon_offsets.size():
		_moon_offsets[i] = Vector3.ZERO
	if _camera and i < _characters.size():
		_characters[i].visible = true
		_fx.ring(Vector3(pos.x, 0.0, pos.y), NetworkManager.get_player_color(players[i]).lightened(0.3), 2.6)
		if players[i] == local_id():
			_show_message("Dein Mond ist zurück!", 1.5)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(points: Dictionary) -> void:
	for id: int in points:
		if _points.has(id):
			_points[id] = int(points[id])
	_on_game_over()


func _on_game_over() -> void:
	_phase = Phase.OVER
	_phase_left = OVER_TIME
	_charging = false
	NetworkManager.log_info("Billard-Ende: %s" % result_line())
	if _camera:
		Sfx.play("gong", -6.0)
		_show_message("Zeit um!", OVER_TIME)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_gone[id] = true
	var i := players.find(id)
	if i < 0:
		return
	_moons[i].state = Space.State.GONE
	_moons[i].vel = Vector2.ZERO
	_characters[i].visible = false
	if i < _moon_nodes.size():
		_moon_nodes[i].visible = false


func _play_hits(events: Array) -> void:
	if _camera == null:
		return
	for ev: Array in events:
		if ev[0] == "hit" and ev[3] > 1.5:
			var a: Space.Moon = _moons[ev[1]]
			var b: Space.Moon = _moons[ev[2]]
			var at := (a.pos + b.pos) * 0.5
			_fx.ring(Vector3(at.x, 0.4, at.y), Color(1.0, 0.95, 0.75), clampf(0.8 + ev[3] * 0.14, 1.0, 2.6))
			if ev[3] > 5.0:
				_fx.splinters(Vector3(at.x, 0.5, at.y), Color(0.85, 0.85, 0.95), 8, 0.8)
			Sfx.play_at("rempler", Vector3(at.x, 0.5, at.y), clampf(-14.0 + ev[3], -14.0, 0.0), 30.0, 0.15)


# --- Bot ---------------------------------------------------------------------------------

## Der Bot rechnet seine Kandidaten über mehrere Ticks verteilt voraus und schießt den besten.
func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot"):
		return
	var me := players.find(local_id())
	if me < 0 or not _can_shoot(local_id()):
		_bot_list.clear()
		return
	var m: Space.Moon = _moons[me]
	if m.version == _bot_version:
		_bot_wait += delta
		if _bot_wait < 2.0:
			return # Schuss ist schon unterwegs zum Server
		_bot_version = -1
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	if _bot_list.is_empty() and _bot_best.is_empty():
		_bot_list = Space.bot_candidates(_moons, me, _friends_of(me))
		_bot_best = [m.pos.angle(), 0.6, -INF]
	for k in BOT_SIMS_PER_TICK:
		if _bot_list.is_empty():
			break
		var c: Array = _bot_list.pop_back()
		var s := Space.score_shot(_moons, me, Space.shot_velocity(c[0], c[1]), _clock, _friends_of(me))
		s += _bot_rng.randf_range(0.0, 0.3)
		if s > _bot_best[2]:
			_bot_best = [c[0], c[1], s]
	if not _bot_list.is_empty():
		return
	var err: float = BotLevel.AIM_ERROR[BotLevel.level()]
	var angle: float = _bot_best[0] + _bot_rng.randf_range(-0.04, 0.04) * err
	var power: float = _bot_best[1] * (1.0 + _bot_rng.randf_range(-0.05, 0.05) * err)
	_bot_best = []
	_bot_timer = BotLevel.reaction(_bot_rng.randf_range(0.3, 1.2))
	_bot_version = m.version
	_bot_wait = 0.0
	_aim_angle = angle
	rpc_server(&"_rpc_shot", angle, clampf(power, 0.0, 1.0))


## Indizes der Teamkollegen von Index i (ohne i).
func _friends_of(i: int) -> Array:
	var out: Array = []
	if not is_team_mode():
		return out
	var team := get_team_of(players[i])
	for j in players.size():
		if j != i and get_team_of(players[j]) == team:
			out.append(j)
	return out


# --- Anzeige ----------------------------------------------------------------------------------

## Wo der Mond nach Rechnung liegt (ohne Glättung), in 3D.
func _moon_position(i: int) -> Vector3:
	var m: Space.Moon = _moons[i]
	return Vector3(m.pos.x, 0.0, m.pos.y)


func _shown_moon(i: int) -> Vector3:
	var off := _moon_offsets[i] if i < _moon_offsets.size() else Vector3.ZERO
	return _moon_position(i) + off


## Zielrichtung des eigenen Monds aus der Maus (Strahl auf die Spielebene).
func _update_aim_angle() -> void:
	var me := players.find(local_id())
	if me < 0 or CmdLine.has_flag("bot") or _camera == null:
		return
	if MenuPad.pad() >= 0: # Controller: einer der Sticks zeigt die Richtung, losgelassen bleibt sie stehen
		var stick := PadPlay.stick_of(MenuPad.pad(), JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if stick.length() < 0.3:
			stick = PadPlay.stick_of(MenuPad.pad(), JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		if stick.length() >= 0.3:
			_aim_angle = stick.angle()
		return
	var mouse := get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mouse)
	var dir := _camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.001:
		return
	var hit := from + dir * (-from.y / dir.y)
	var to: Vector2 = Vector2(hit.x, hit.z) - _moons[me].pos
	if to.length() > 0.05:
		_aim_angle = to.angle()


func _update_visuals(delta: float) -> void:
	_look.animate(_clock, _time)
	for i in _characters.size():
		var m: Space.Moon = _moons[i]
		var alive := m.state == Space.State.FLY
		var pos := _shown_moon(i)
		if i < _moon_nodes.size():
			_moon_offsets[i] = _moon_offsets[i].lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
			var node := _moon_nodes[i]
			node.visible = alive
			node.position = pos
			_flash_wall(i, m)
			var flat := Vector3(m.vel.x, 0.0, m.vel.y)
			if flat.length() > 0.05:
				node.rotate(Vector3.UP.cross(flat).normalized(), flat.length() * delta / Space.MOON_RADIUS)
		var character := _characters[i]
		character.visible = alive and not _gone.has(players[i])
		character.position = pos + Vector3.UP * Space.MOON_RADIUS * 0.92
		var face := m.vel
		if players[i] == local_id() and _phase == Phase.PLAY:
			face = Vector2.from_angle(_aim_angle)
		elif face.length() < 0.3:
			face = -m.pos # zur Sonne
		if face.length() > 0.01:
			character.rotation.y = lerp_angle(character.rotation.y, atan2(-face.x, -face.y), 1.0 - exp(-8.0 * delta))
		if _time < _cheer_until[i]:
			character.anim = "cheer"
		elif m.vel.length() > 6.0:
			character.anim = "crouch"
		else:
			character.anim = "idle"


## Leuchtspuren und Ladering.
func _update_effects(delta: float) -> void:
	var list: Array = []
	for i in _moon_nodes.size():
		list.append([_shown_moon(i), NetworkManager.get_player_color(players[i]), _moons[i].state == Space.State.FLY])
	_look.draw_trails(list, delta)
	var me := players.find(local_id())
	var shown: bool = me >= 0 and _moons[me].state == Space.State.FLY and _phase != Phase.OVER
	_look.show_reload(_shown_moon(me) if shown else Vector3.ZERO, 1.0 - _reload[me] / RELOAD if shown else 0.0, shown)


## Prallt ein Mond an die Bande, leuchtet sie dort auf (nur Anzeige, aus Ort und Tempo erkannt).
func _flash_wall(i: int, m: Space.Moon) -> void:
	while _near_wall.size() <= i:
		_near_wall.append(false)
	var near := m.pos.length() > Space.ARENA_RADIUS - Space.MOON_RADIUS - 0.35
	if near and not _near_wall[i] and m.vel.length() > 2.0:
		_look.wall_hit(m.pos)
	_near_wall[i] = near


## Neulinge: Gerät der eigene Mond in den Sog, zeigt eine Punktelinie nach außen, bis man sich einmal herausgeschossen hat.
func _update_pull_help(delta: float) -> void:
	if not _new_pull:
		return
	var me := players.find(local_id())
	var m: Space.Moon = _moons[me]
	var flying := _phase == Phase.PLAY and m.state == Space.State.FLY
	if not flying or Space.can_rest(m.pos):
		if flying and _pulled >= PULL_NOTICE and _rescue_shot:
			_new_pull = false
			GameHelp.mark_seen(PULL_KEY)
		_pulled = 0.0
		_rescue_shot = false
		_help.step("")
		_help.point_off()
		return
	_pulled += delta
	if _pulled < PULL_NOTICE:
		return
	_help.step("Die Sonne zieht dich rein! Schieß dich nach außen.") # loc
	var from := _shown_moon(me)
	var out := m.pos.normalized() if m.pos.length() > 0.1 else Vector2.DOWN
	var goal := out * minf(Space.PULL_RADIUS + 5.0, Space.ARENA_RADIUS - 0.5)
	_help.point(_camera.unproject_position(Vector3(goal.x, 0.0, goal.y)), "", _camera.unproject_position(from), true)


func _update_preview() -> void:
	var me := players.find(local_id())
	var show := me >= 0 and _can_shoot(local_id()) and not CmdLine.has_flag("bot")
	var path := PackedVector2Array()
	if show:
		var power := charge_power(_charge_time) if _charging else 0.5
		path = Space.preview(_moons[me].pos, Space.shot_velocity(_aim_angle, power), _clock, PREVIEW_TIME, PREVIEW_DOTS)
	for k in _dots.size():
		var dot := _dots[k]
		dot.visible = k + 1 < path.size()
		if dot.visible:
			dot.position = Vector3(path[k + 1].x, 0.0, path[k + 1].y)


# --- HUD -------------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = $HudLayer/Hud
	_fx = Fx.of(self)
	var kit := HudKit.make(self)
	_time_widget = HudKit.Clock.new()
	kit.add(_time_widget, HudKit.TOP)
	_board = HudKit.Board.new()
	_board.title = "Punkte"
	_board.width = 270.0
	_board.row_height = 29.0
	kit.add(_board, HudKit.TOP_LEFT)
	_power_bar = HudKit.Bar.new("Kraft", PartyTheme.GOLD, &"bolt") # loc
	_power_bar.size.x = 340.0
	_power_bar.warn_below = 0.0
	_power_bar.value_text = " "
	kit.add(_power_bar, HudKit.BOTTOM, Vector2(-15, -44))
	_message_label = _label(32, Color.WHITE)
	PartyTheme.make_title(_message_label, 32, PartyTheme.GOLD)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_message_label, 0.5, 0.5, -500, -200, 500, -130)
	_hint_label = _label(18, Color(0.92, 0.92, 0.92))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_hint_label, 0.5, 1.0, -600, -60, 600, -12)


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


func _show_message(text: String, seconds: float) -> void:
	if _message_label == null:
		return
	_message_label.text = text
	_message_left = seconds


func _update_hud() -> void:
	if _board == null:
		return
	_time_widget.visible = _phase != Phase.OVER
	_time_widget.set_time(_time_left)
	var extra := {}
	for i in players.size():
		var id := players[i]
		var marks: Array = [] # ein Stern je Abschuss, höchstens vier
		for k in mini(_knockouts[id], 4):
			marks.append([&"star", PartyTheme.GOLD])
		extra[id] = { "marks": marks, "gone": _gone.has(id), "out": _moons[i].state == Space.State.DEAD and not _gone.has(id) }
	_board.show_scores(self, _points, true, extra)
	var me := players.find(local_id())
	_power_bar.visible = me >= 0 and _can_shoot(local_id())
	_power_bar.set_value(charge_power(_charge_time) if _charging else 0.0)
	if me < 0:
		_hint_label.text = "Du schaust zu"
	elif _gone.has(local_id()) or _phase != Phase.PLAY:
		_hint_label.text = ""
	elif _moons[me].state == Space.State.DEAD:
		_hint_label.text = "Verglüht! Dein Mond kommt gleich zurück …"
	elif _reload[me] > 0.0:
		_hint_label.text = tr("Lädt nach … %.1f s") % _reload[me]
	else:
		_hint_label.text = Keybinds.fill(tr("{look}: zielen · {primary} halten: Kraft, loslassen: schießen · {aim}: abbrechen"))
