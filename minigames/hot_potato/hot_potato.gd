extends Minigame
## Heiße Kartoffel: Einer trägt eine glühende Kartoffel über dem Kopf. Berührt er jemanden,
## wandert sie weiter. Wer sie hält, wenn sie platzt, ist raus. Dann bekommt ein zufälliger
## Spieler eine neue, bis nur noch einer übrig ist. Ab 5 Spielern.
## Im Team-Modus nehmen nur Gegner die Kartoffel, und das letzte Team mit einem Spieler gewinnt. Ein Ring in der Teamfarbe
## unter jeder Figur zeigt, wer wohin gehört.
## Wie lange die Lunte brennt, weiß nur der Server; die Kartoffel glüht und blinkt
## zum Ende hin immer schneller.
## Mutation „Doppelt heiß“: zwei Kartoffeln gleichzeitig (_spuds), solange mindestens SECOND_MIN Spieler
## übrig sind. Niemand trägt zwei; wer schon eine hat, kann keine zweite bekommen.
##
## Probe (minigames/shared/practice.gd), nur wenn jemand die Heiße Kartoffel noch nicht kennt: zwei Wellen Übungskartoffeln für
## je die Hälfte der Spieler (Neulinge zuerst), sodass jeder einmal eine hatte. Weitergeben geht wie sonst, am Ende
## verpuffen sie nur, und niemand scheidet aus.

const Teams := preload("res://core/teams.gd")
const Explosion := preload("res://core/explosion.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")

const Scenery := preload("res://minigames/hot_potato/erntefest.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const EmberShader := preload("res://minigames/hot_potato/glut.gdshader")
const TrailShader := preload("res://minigames/hot_potato/spur.gdshader")
const DangerShader := preload("res://minigames/hot_potato/gefahr.gdshader")

const FUSE_MIN := 13.0
const FUSE_MAX := 21.0
const PAUSE := 3.0
## Solange mehr als so viele mitspielen, geht es schneller, sonst warten die Ersten zu lange.
const CROWD := 8
const CROWD_FUSE := 0.6
const CROWD_PAUSE := 2.0
const PASS_DISTANCE := 2.0
## Direkt zurückgeben ist kurz gesperrt
const NO_RETURN := 2.0
const HOLDER_SPEED := 1.2
## Sprint (Shift): schneller, kostet Ausdauer. Leer -> erst ab SPRINT_MIN wieder sprinten.
const SPRINT_FACTOR := 1.45
const STAMINA_DRAIN := 38.0
const STAMINA_REGEN := 22.0
const STAMINA_DELAY := 0.6
const SPRINT_MIN := 30.0
const ARENA_RADIUS := 18.0
## Mutation „Doppelt heiß“
const TWO_POTATOES := "doppelt_heiss"
const SECOND_MIN := 4
## Die zweite Kartoffel kommt etwas später als die erste.
const SECOND_DELAY := 4.0
## Probe: Pause vor jeder Welle und Lunte der Übungskartoffeln
const PRACTICE_LEAD := 1.0
const PRACTICE_FUSE := 7.0
const PRACTICE_WAVES := 2


## Eine Kartoffel: oben, was der Server führt, unten die Anzeige.
class Spud:
	var holder := -1
	var last_giver := -1
	var pass_time := 0.0
	var fuse := 0.0
	var fuse_total := 1.0
	var pause := 0.0
	var heat := 0.0 # Glühen 0..1 (vom Server)
	var glowing := -1
	var node: Node3D
	var mat: ShaderMaterial
	var trail: MeshInstance3D # Glutring am Boden unter dem Träger
	var fire: CPUParticles3D # Flammen am Träger (wandern mit der Kartoffel mit)
	var sound: AudioStreamPlayer3D # zischt schneller, je heißer die Kartoffel

var _alive: Array[int] = []
var _out_order: Array[int] = []
var _spuds: Array[Spud] = []
var _running := false
var _game_over := false
var _elapsed := 0.0
var _blast_view_until := 0 # ms: so lange bleibt die Kamera am Ort der eigenen Explosion
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _status_label: Label
var _center_label: Label
var _warn_label: Label
var _hint_label: Label
var _feed: VBoxContainer
var _message_time := 0.0
var _sync_timer := 0.0
# Sprint (nur lokal; die Bewegung rechnet ohnehin jeder für seine eigene Figur)
var _stamina := 100.0
var _sprinting := false
var _exhausted := false
var _regen_wait := 0.0
var _stamina_bar: ProgressBar
var _props: Array = [] # Hindernisse, die die Kulisse einkleidet: [Art, Körper, Größe]
var _fx: Fx
var _danger: ShaderMaterial
# Probe
var _practice: Practice
var _help: GameHelp # nur für den Wegweiser in der Probe
var _home: Array = [] # eigener Startplatz: [Position, Blickrichtung]
var _wave := 0 # Server: Welle der Probe
var _wave_left := 0.0 # Server: bis zur nächsten Welle bzw. bis sie verpufft
var _had_one: Dictionary = {} # Server: wer in der Probe schon eine hatte
var _marked: PlayerAvatar # auf wen der Wegweiser zeigt

@onready var _world: Node3D = $World
var _sync_debug: RemoteMotionDebug = null

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_fx = Fx.of(self)
	PadPlay.make(self)
	_build_arena()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		# Radius und Drehung so, dass bei keiner Spielerzahl jemand in einem Hindernis steht
		var angle := TAU * i / p_players.size() + 0.2
		var pos := Vector3(cos(angle) * 8.0, 0.05, sin(angle) * 8.0)
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	if is_participant():
		_home = [positions[p_players.find(local_id())], facings[p_players.find(local_id())]]
	# Netz-Sync: fremde Figuren über RemoteMotion (Standard Vorausrechnen, Spielleiter-Menü)
	_sync_debug = RemoteMotionDebug.new("hot_potato", self)
	add_child(_sync_debug)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		if avatar and not avatar.is_local:
			avatar.remote_motion = RemoteMotion.new("hot_potato", 6.0)
			_sync_debug.track(id, avatar.remote_motion)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if is_team_mode():
		_build_team_rings()
	for k in 2 if has_mutation(TWO_POTATOES) else 1:
		_add_spud()
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 9.0
		_camera.pitch = -0.6
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()
	_practice = Practice.make(self, "hot_potato")
	_practice.sign_bottom = 62.0 # über der Tastenzeile
	_practice.began.connect(_on_practice_began)
	_practice.ended.connect(_on_practice_ended)
	_help = GameHelp.make(self, "hot_potato")


func _add_spud() -> void:
	var spud := Spud.new()
	_build_potato(spud)
	spud.sound = Sfx.attach_loop("zuendschnur", spud.node, -6.0, 6.0)
	spud.node.visible = false
	add_child(spud.node)
	spud.fire = _build_holder_fire()
	add_child(spud.fire)
	_spuds.append(spud)


func start() -> void:
	_running = true
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		if _practice.wanted():
			_practice.begin(PRACTICE_WAVES * (PRACTICE_LEAD + PRACTICE_FUSE) + 2.0) # 2 s fürs letzte Verpuffen und Lesen
		else:
			_begin_round()


func _begin_round() -> void:
	for k in _spuds.size():
		_spuds[k].pause = 1.0 + k * SECOND_DELAY


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_alive.erase(id)
		_out_order.append(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _game_over: # Siegerbild: keine Kartoffel mehr verteilen
		return
	var k := _spud_of(id)
	if k >= 0:
		_spuds[k].pause = PAUSE
		_set_holder(k, -1, -1)
	if not _practice.running:
		_drop_second()
	_check_end()


func force_finish() -> void:
	_practice.stop(false)
	_end_game()
	finish_now()


func _process(delta: float) -> void:
	if _running and not _practice.running:
		_elapsed += delta
	if is_server() and _running and not _game_over:
		if _practice.running:
			_practice_waves(delta)
		_server_tick(delta)
	for spud in _spuds:
		_update_potato(spud, delta)
	_update_sprint(delta)
	if _camera:
		_update_camera()
		_update_hud(delta)


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	for k in _spuds.size():
		if _game_over:
			return
		_server_spud(k, delta)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = 0.2
		for k in _spuds.size():
			if _spuds[k].holder >= 0:
				rpc_clients(&"_rpc_heat", k, _spuds[k].heat)


func _server_spud(k: int, delta: float) -> void:
	var spud := _spuds[k]
	if spud.holder < 0:
		if _practice.running: # verteilt _practice_waves
			return
		spud.pause -= delta
		if spud.pause <= 0.0 and _alive.size() > 1 and (k == 0 or _alive.size() >= SECOND_MIN and _fewest_foes() >= 2):
			# Neue Kartoffel für einen zufälligen Spieler; kürzere Lunte, je weniger übrig sind
			spud.fuse_total = randf_range(FUSE_MIN, FUSE_MAX) * lerpf(0.75, 1.0, clampf(_alive.size() / 8.0, 0.0, 1.0))
			if _alive.size() > CROWD:
				spud.fuse_total *= CROWD_FUSE
			spud.fuse = spud.fuse_total
			var free: Array[int] = _alive.filter(func(id: int) -> bool: return _spud_of(id) < 0)
			_set_holder(k, free.pick_random(), -1)
			_drop_second() # sind nur noch zwei da und einer trägt schon eine
		return
	spud.fuse -= delta
	spud.pass_time += delta
	# Weitergeben bei Berührung
	var holder := _avatars.get_avatar(spud.holder)
	if holder and spud.pass_time > 0.25:
		var best := -1
		var best_d := PASS_DISTANCE
		for id in _alive:
			if _spud_of(id) >= 0 or same_team(spud.holder, id) or (id == spud.last_giver and spud.pass_time < NO_RETURN):
				continue
			var other := _avatars.get_avatar(id)
			if other == null:
				continue
			var d := _touch_position(spud.holder).distance_to(_touch_position(id))
			if d < best_d:
				best_d = d
				best = id
		if best >= 0:
			_set_holder(k, best, spud.holder)
	spud.heat = clampf(1.0 - spud.fuse / spud.fuse_total, 0.0, 1.0)
	if spud.fuse <= 0.0 and _practice.running:
		var last := spud.holder
		_on_fizzled(k, last)
		rpc_clients(&"_rpc_fizzled", k, last)
	elif spud.fuse <= 0.0:
		var victim := spud.holder
		_alive.erase(victim)
		_out_order.append(victim)
		NetworkManager.log_info("Heiße Kartoffel: %s ist raus (%.1f s)" % [get_player_name(victim), _elapsed])
		spud.pause = CROWD_PAUSE if _alive.size() > CROWD else PAUSE
		_on_exploded(k, victim)
		rpc_clients(&"_rpc_exploded", k, victim)
		_drop_second()
		_check_end()


## Kartoffel, die dieser Spieler gerade trägt, oder -1.
func _spud_of(id: int) -> int:
	for k in _spuds.size():
		if _spuds[k].holder >= 0 and _spuds[k].holder == id:
			return k
	return -1


## Nehmen diese beiden einander keine Kartoffel ab?
func same_team(a: int, b: int) -> bool:
	return is_team_mode() and get_team_of(a) == get_team_of(b)


## Teams (Index), aus denen noch jemand dabei ist.
func _standing_teams() -> Array[int]:
	var result: Array[int] = []
	for id in _alive:
		var team := get_team_of(id)
		if not result.has(team):
			result.append(team)
	return result


## So viele mögliche Abnehmer hat der, der die wenigsten hat (solo: alle anderen).
func _fewest_foes() -> int:
	var fewest := maxi(0, _alive.size() - 1)
	for id in _alive:
		fewest = mini(fewest, _alive.filter(func(other: int) -> bool: return other != id and not same_team(id, other)).size())
	return fewest


## Tragen die letzten beiden je eine Kartoffel, könnte keiner mehr weitergeben: Die zweite verpufft. Ebenso im Team-Modus,
## wenn einem Team nur noch ein Gegner gegenübersteht.
func _drop_second() -> void:
	if _spuds.size() > 1 and _fewest_foes() <= 1 and _spuds[0].holder >= 0 and _spuds[1].holder >= 0:
		_set_holder(1, -1, -1)


## Position für die Berührungsprüfung des Servers: gepuffert wie angezeigt (bisher) oder,
## mit „Server misst roh“ im Netz-Sync-Menü, die neueste gemeldete.
func _touch_position(id: int) -> Vector3:
	if RemoteMotion.settings_for("hot_potato").get("raw_server", false):
		return _avatars.get_raw_position(id)
	return _avatars.get_avatar(id).global_position


func _set_holder(k: int, id: int, giver: int) -> void:
	_spuds[k].last_giver = giver
	_spuds[k].pass_time = 0.0
	_on_holder(k, id, giver)
	rpc_clients(&"_rpc_holder", k, id, giver)


func _check_end() -> void:
	if _game_over or not is_server():
		return
	if _alive.size() <= 1 or is_team_mode() and _standing_teams().size() <= 1:
		_end_game()


func _end_game() -> void:
	if _game_over or not is_server():
		return
	# Wer später rausflog, ist besser; der Letzte gewinnt
	var score := {}
	for i in _out_order.size():
		score[_out_order[i]] = i
	for id in _alive:
		score[id] = 1000
	for id in players:
		if not score.has(id):
			score[id] = -1
	_practice.stop(false)
	_on_game_over(_alive.duplicate())
	rpc_clients(&"_rpc_game_over", _alive)
	if is_team_mode():
		# Ein Team ist so gut wie sein Mitglied, das am längsten dabei war
		finish_after(make_team_ranking(teams.map(func(team: Array) -> float:
			return team.map(func(id: int) -> float: return score[id]).max())))
	else:
		finish_after(make_ranking(score))


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_holder(k: int, id: int, giver: int) -> void:
	_on_holder(k, id, giver)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_heat(k: int, heat: float) -> void:
	if k < _spuds.size():
		_spuds[k].heat = heat


@rpc("authority", "call_remote", "reliable")
func _rpc_exploded(k: int, id: int) -> void:
	_on_exploded(k, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_holder(k: int, id: int, giver: int) -> void:
	if k >= _spuds.size():
		return # Übungskartoffel, hier ist die Probe schon vorbei
	var spud := _spuds[k]
	spud.holder = id
	if giver < 0:
		spud.heat = 0.0
	if id < 0:
		spud.node.visible = false
		spud.fire.emitting = false
		return
	spud.node.visible = true
	spud.node.scale = Vector3.ONE * 0.4
	spud.node.create_tween().tween_property(spud.node, "scale", Vector3.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if giver >= 0:
		_add_feed("%s → %s" % [get_player_name(giver), get_player_name(id)])
		if giver == local_id():
			_practice.verdict(true, "Losgeworden! Jetzt weg da!", 1.6) # loc
	elif not _practice.running:
		_add_feed((tr("%s hat die Kartoffel!") if _spuds.size() == 1 else tr("%s hat eine Kartoffel!")) % get_player_name(id))
	var taker := _avatars.get_avatar(id)
	if taker:
		_fx.ring(taker.global_position + Vector3(0, 0.1, 0), Color(1.0, 0.5, 0.12), 2.6)
	if id == local_id():
		_warn_label.text = _warn_text()
		if not _practice.running: # läge über dem Pfeil; unten steht es auch
			_show_message(tr("Du hast die Kartoffel!") if _spuds.size() == 1 else tr("Du hast eine Kartoffel!"), 1.2)
		if _camera:
			_camera.kick(0.35, 4.0)


func _on_exploded(k: int, id: int) -> void:
	_spuds[k].holder = -1
	_spuds[k].node.visible = false
	_alive.erase(id)
	var avatar := _avatars.get_avatar(id)
	_add_feed(tr("BUMM! %s ist raus") % get_player_name(id))
	var team_left := is_team_mode() and _standing_teams().has(get_team_of(id))
	if is_team_mode() and not team_left:
		_add_feed(tr("%s ist raus!") % tr(Teams.team_name(get_team_of(id))), Teams.team_color(get_team_of(id)))
	if avatar:
		if _camera:
			Explosion.spawn(_world, avatar.global_position + Vector3(0, 1.2, 0))
			if _camera.target and _camera.target.global_position.distance_to(avatar.global_position) < 8.0:
				_camera.kick(0.8, 8.0)
			avatar.character.burst(_world)
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			_blast_view_until = Time.get_ticks_msec() + 3500
			_show_message(tr("BUMM! Du bist raus.") if not team_left else tr("BUMM! Du bist raus, dein Team ist noch dabei."), 3.0)


func _on_player_left(id: int) -> void:
	_alive.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)
	_avatars.remove(id)


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_game_over = true
	for spud in _spuds:
		spud.node.visible = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
			_fx.confetti(avatar.global_position + Vector3(0, 2.0, 0))
	if _center_label:
		_message_time = 99.0
		_center_label.text = Loc.render(winner_message(winner_labels(winners))) if is_team_mode() and not winners.is_empty() \
				else (tr("%s gewinnt!") % get_player_name(winners[0])) if not winners.is_empty() else "Niemand übrig!"


# --- Probe -----------------------------------------------------------------------------

## Genug Übungskartoffeln für die halbe Runde, auf allen Rechnern gleich viele.
func _on_practice_began() -> void:
	while _spuds.size() < ceili(players.size() / 2.0):
		_add_spud()
	_wave = 0
	_wave_left = PRACTICE_LEAD
	_had_one.clear()


## Nur Server: Kommt die nächste Welle, bekommt die Hälfte eine Kartoffel, zuerst wer noch keine hatte.
func _practice_waves(delta: float) -> void:
	for spud in _spuds:
		if spud.holder >= 0:
			_had_one[spud.holder] = true
	_wave_left -= delta
	if _wave_left > 0.0 or _wave >= PRACTICE_WAVES:
		return
	_wave += 1
	_wave_left = PRACTICE_FUSE + PRACTICE_LEAD
	var ids := _alive.duplicate()
	ids.shuffle()
	var rank := func(id: int) -> int: return (2 if _had_one.has(id) else 0) + (0 if _practice.is_newcomer_id(id) else 1)
	ids.sort_custom(func(a: int, b: int) -> bool: return rank.call(a) < rank.call(b))
	var count := ceili(_alive.size() / 2.0) if _wave > 1 else floori(_alive.size() / 2.0)
	var takers := _practice_takers(ids, count)
	for k in takers.size():
		_spuds[k].fuse_total = PRACTICE_FUSE
		_spuds[k].fuse = PRACTICE_FUSE
		_set_holder(k, takers[k], -1)


## Die ersten count aus ids, aber nur so, dass jeder von ihnen noch jemanden ohne Kartoffel hat, dem er sie geben kann.
func _practice_takers(ids: Array[int], count: int) -> Array[int]:
	var takers: Array[int] = []
	for id in ids:
		if takers.size() >= count:
			break
		var tried: Array[int] = takers.duplicate()
		tried.append(id)
		if tried.all(func(taker: int) -> bool: return ids.any(func(other: int) -> bool:
				return not tried.has(other) and not same_team(taker, other))):
			takers = tried
	return takers


@rpc("authority", "call_remote", "reliable")
func _rpc_fizzled(k: int, id: int) -> void:
	if k < _spuds.size():
		_on_fizzled(k, id)


## Eine Übungskartoffel verpufft: Dampf statt Knall, der Träger bleibt dabei.
func _on_fizzled(k: int, id: int) -> void:
	_spuds[k].holder = -1
	_spuds[k].node.visible = false
	var avatar := _avatars.get_avatar(id)
	if avatar == null or _camera == null:
		return
	_fx.dust(avatar.global_position + Vector3(0, 2.2, 0), 1.6, Color(0.92, 0.92, 0.95))
	Sfx.play_at("zischen", avatar.global_position, -2.0, 25.0, 0.1)
	if id == local_id():
		_practice.verdict(false, "Pfff! Ab gleich bist du damit raus.") # loc


## Alles wie vor dem Start: nur die echten Kartoffeln, alle am Startplatz, volle Ausdauer.
func _on_practice_ended(real: bool) -> void:
	_mark(null)
	for spud in _spuds:
		var avatar := _avatars.get_avatar(spud.holder)
		if avatar:
			avatar.character.set_glow(Color.BLACK, 0.0)
		spud.holder = -1
		spud.last_giver = -1
		spud.heat = 0.0
		spud.node.visible = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.character.set_glow(Color.BLACK, 0.0)
	while _spuds.size() > (2 if has_mutation(TWO_POTATOES) else 1):
		var spud: Spud = _spuds.pop_back()
		for node: Node in [spud.node, spud.fire, spud.trail]:
			node.queue_free()
	if not real:
		return
	_stamina = 100.0
	_exhausted = false
	_message_time = 0.0
	var own := _avatars.local_avatar
	if own:
		own.teleport(_home[0], _home[1])
	if is_server():
		_begin_round()
		_check_end()


## In der Probe: Pfeil über dem, dem man die Kartoffel am schnellsten geben kann.
func _update_practice_marker() -> void:
	var own := _avatars.local_avatar
	var best: PlayerAvatar = null
	var best_d := INF
	if _practice.running and own and _spud_of(own.player_id) >= 0:
		for id in _alive:
			var other := _avatars.get_avatar(id)
			if other == null or _spud_of(id) >= 0 or same_team(own.player_id, id):
				continue
			var d := other.global_position.distance_to(own.global_position) - (1.5 if other == _marked else 0.0) # springt nicht hin und her
			if d < best_d:
				best_d = d
				best = other
	_mark(best)


func _mark(avatar: PlayerAvatar) -> void:
	if avatar == _marked:
		return
	if is_instance_valid(_marked):
		_help.remove_marker(_marked)
	_marked = avatar
	if avatar:
		_help.add_marker(avatar, "▼", Color(1.0, 0.55, 0.25), 2.9, true, 3.0)


# --- Sprint ---------------------------------------------------------------------------

func _update_sprint(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	var moving := Vector2(own.velocity.x, own.velocity.z).length() > 1.0
	var wants := false
	if own.controls_enabled and _running:
		if own.bot:
			wants = _bot_wants_sprint(own)
		elif not GameManager.local_menu_open:
			wants = Input.is_action_pressed("dash")
	if _exhausted and _stamina >= SPRINT_MIN:
		_exhausted = false
	_sprinting = wants and moving and not _exhausted and _stamina > 0.0
	if _sprinting:
		_stamina = maxf(0.0, _stamina - STAMINA_DRAIN * delta)
		_regen_wait = STAMINA_DELAY
		if _stamina <= 0.0:
			_exhausted = true
	else:
		_regen_wait -= delta
		if _regen_wait <= 0.0:
			_stamina = minf(100.0, _stamina + STAMINA_REGEN * delta)
	var factor := HOLDER_SPEED if _spud_of(own.player_id) >= 0 else 1.0
	own.speed_factor = factor * (SPRINT_FACTOR if _sprinting else 1.0)
	if _stamina_bar:
		_stamina_bar.value = _stamina
		_stamina_bar.visible = _alive.has(own.player_id) and not _game_over
		_stamina_bar.modulate = Color(1, 0.45, 0.35) if _exhausted else Color.WHITE


## Träger, der einer Stelle am nächsten ist (null = gerade keiner). Für die Bots; vor dem eigenen Team muss niemand fliehen.
func _nearest_holder(pos: Vector3) -> PlayerAvatar:
	var best: PlayerAvatar = null
	for spud in _spuds:
		var avatar := _avatars.get_avatar(spud.holder)
		if avatar and same_team(spud.holder, local_id()):
			continue
		if avatar and (best == null or avatar.global_position.distance_to(pos) < best.global_position.distance_to(pos)):
			best = avatar
	return best


## Bot sprintet, wenn der Träger nah ist (Flucht) bzw. als Träger beim Jagen.
func _bot_wants_sprint(own: PlayerAvatar) -> bool:
	if _stamina < 25.0 and not _sprinting:
		return false
	if _spud_of(own.player_id) >= 0:
		return true
	var holder := _nearest_holder(own.global_position)
	return holder != null and holder.global_position.distance_to(own.global_position) < 6.0


# --- Kartoffel ------------------------------------------------------------------------

func _build_potato(spud: Spud) -> void:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.5
	sphere.radial_segments = 20
	sphere.rings = 12
	body.mesh = sphere
	body.scale = Vector3(1.2, 1.0, 0.95)
	spud.mat = ShaderMaterial.new()
	spud.mat.shader = EmberShader
	body.material_override = spud.mat
	root.add_child(body)
	spud.trail = MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 2.8
	spud.trail.mesh = disc
	var trail_mat := ShaderMaterial.new()
	trail_mat.shader = TrailShader
	spud.trail.material_override = trail_mat
	spud.trail.visible = false
	add_child(spud.trail)
	# Dampf
	var steam := CPUParticles3D.new()
	steam.amount = 14
	steam.lifetime = 0.9
	steam.direction = Vector3.UP
	steam.spread = 25.0
	steam.initial_velocity_min = 0.8
	steam.initial_velocity_max = 1.6
	steam.gravity = Vector3(0, 0.5, 0)
	steam.position.y = 0.25
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	steam.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	steam.color_ramp = ramp
	var puff := SphereMesh.new()
	puff.radius = 0.1
	puff.height = 0.2
	puff.radial_segments = 6
	puff.rings = 3
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.vertex_color_use_as_albedo = true
	puff.material = pm
	steam.mesh = puff
	root.add_child(steam)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1, 0.45, 0.15)
	light.omni_range = 4.0
	root.add_child(light)
	spud.node = root


func _update_potato(spud: Spud, delta: float) -> void:
	# Träger brennt und blinkt orange (vorheriger Träger wieder normal)
	if spud.glowing != spud.holder or not spud.node.visible:
		var old := _avatars.get_avatar(spud.glowing)
		# Hat er inzwischen die andere Kartoffel, leuchtet er weiter
		if old and _spud_of(spud.glowing) < 0:
			old.character.set_glow(Color.BLACK, 0.0)
		spud.glowing = spud.holder if spud.node.visible else -1
	if not spud.node.visible:
		spud.trail.visible = false
		if spud.fire:
			spud.fire.emitting = false
		return
	var holder := _avatars.get_avatar(spud.holder)
	if holder:
		var target := holder.global_position + Vector3(0, 2.35, 0)
		spud.node.global_position = spud.node.global_position.lerp(target, 1.0 - exp(-25.0 * delta))
	# Blinken: Takt wird mit der Hitze schneller
	var t := Time.get_ticks_msec() / 1000.0
	var freq := lerpf(1.0, 9.0, spud.heat * spud.heat)
	var blink := 0.5 + 0.5 * sin(t * TAU * freq)
	for mat: ShaderMaterial in [spud.mat, spud.trail.material_override]:
		mat.set_shader_parameter(&"heat", spud.heat)
		mat.set_shader_parameter(&"blink", blink)
	if holder:
		spud.trail.visible = not holder.hide_model
		spud.trail.global_position = Vector3(holder.global_position.x, 0.06, holder.global_position.z)
	(spud.node.get_node("Light") as OmniLight3D).light_energy = spud.heat * 2.5 * blink
	spud.node.rotation.y += delta * 2.0
	if spud.sound:
		spud.sound.pitch_scale = lerpf(0.85, 1.5, spud.heat)
	if holder:
		holder.character.set_glow(Color(1.0, 0.45, 0.1), lerpf(0.25, 1.4, spud.heat) * (0.35 + 0.65 * blink))
		spud.fire.global_position = holder.global_position + Vector3(0, 0.9, 0)
		spud.fire.emitting = not holder.hide_model
	var wobble := 1.0 + spud.heat * 0.12 * sin(t * 30.0)
	spud.node.scale = spud.node.scale.lerp(Vector3.ONE * wobble, 0.3)


## Flammen, die vom Träger aufsteigen (Weltkoordinaten: ziehen beim Laufen eine Spur).
func _build_holder_fire() -> CPUParticles3D:
	var fire := CPUParticles3D.new()
	fire.amount = 36
	fire.lifetime = 0.6
	fire.local_coords = false
	fire.emitting = false
	fire.direction = Vector3.UP
	fire.spread = 20.0
	fire.initial_velocity_min = 1.2
	fire.initial_velocity_max = 2.4
	fire.gravity = Vector3(0, 2, 0)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(0.3, 0.6, 0.2)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.95, 0.5), Color(1, 0.45, 0.08), Color(0.5, 0.12, 0.05, 0.0)])
	fire.color_ramp = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.18
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.2, 2.2, 2.2)
	mesh.material = mat
	fire.mesh = mesh
	return fire


# --- Grillplatz -------------------------------------------------------------------------

func _build_arena() -> void:
	var G := SurfaceMaterial.Kind
	_static_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), SurfaceMaterial.make(Color(0.36, 0.5, 0.27), G.GRASS))
	# Runder Sandplatz
	var sand := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ARENA_RADIUS
	disc.bottom_radius = ARENA_RADIUS
	disc.height = 0.04
	disc.radial_segments = 48
	sand.mesh = disc
	sand.position.y = 0.0
	sand.material_override = SurfaceMaterial.make(Color(0.72, 0.56, 0.4), G.DIRT)
	_world.add_child(sand)
	# Zaun aus Pfählen ringsum (Kollision als Ring aus Boxen)
	var segments := 48
	for i in segments:
		var a := TAU * i / segments
		var p := Vector3(cos(a), 0, sin(a)) * (ARENA_RADIUS + 0.4)
		var post := _static_box(p + Vector3(0, 0.6, 0), Vector3(0.25, 1.2, 0.25), null, &"post")
		var rail := _static_box(p + Vector3(0, 0.8, 0), Vector3(0.12, 0.14, TAU * (ARENA_RADIUS + 0.4) / segments + 0.1), null, &"rail")
		rail.rotation.y = -a
		post.rotation.y = -a
		# Unsichtbare höhere Wand, damit niemand drüberspringt
		var wall := StaticBody3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.4, 4.0, TAU * (ARENA_RADIUS + 0.4) / segments + 0.2)
		var col := CollisionShape3D.new()
		col.shape = shape
		wall.add_child(col)
		wall.position = p + Vector3(0, 2.0, 0)
		wall.rotation.y = -a
		_world.add_child(wall)
	# Lagerfeuer in der Mitte (Hindernis)
	for i in 10:
		var a := TAU * i / 10.0
		_static_box(Vector3(cos(a) * 1.3, 0.2, sin(a) * 1.3), Vector3(0.5, 0.4, 0.5), null, &"stone").rotation.y = a
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.8
	fire.direction = Vector3.UP
	fire.spread = 15.0
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 3.0
	fire.gravity = Vector3(0, 1, 0)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.5
	var fcurve := Curve.new()
	fcurve.add_point(Vector2(0, 1.0))
	fcurve.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = fcurve
	var framp := Gradient.new()
	framp.colors = PackedColorArray([Color(1, 0.9, 0.4), Color(1, 0.35, 0.05), Color(0.3, 0.1, 0.05, 0.0)])
	fire.color_ramp = framp
	var fm := BoxMesh.new()
	fm.size = Vector3.ONE * 0.3
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.vertex_color_use_as_albedo = true
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(2.2, 2.2, 2.2)
	fm.material = fmat
	fire.mesh = fm
	fire.position.y = 0.3
	_world.add_child(fire)
	var block := StaticBody3D.new()
	var bshape := CylinderShape3D.new()
	bshape.radius = 1.4
	bshape.height = 3.0
	var bcol := CollisionShape3D.new()
	bcol.shape = bshape
	block.add_child(bcol)
	block.position.y = 1.5
	_world.add_child(block)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1, 0.55, 0.2)
	fire_light.light_energy = 2.0
	fire_light.omni_range = 9.0
	fire_light.position.y = 1.2
	_world.add_child(fire_light)
	# Hindernisse: Baumstämme, Zelte, Holzstapel, Felsen, Kistenstapel (feste Lage)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in 6:
		var a := TAU * i / 6.0 + 0.5
		var log_body := _static_box(Vector3(cos(a), 0, sin(a)) * 5.2 + Vector3(0, 0.3, 0), Vector3(2.4, 0.6, 0.6), null, &"log")
		log_body.rotation.y = -a + PI / 2.0
	for i in 3:
		var a := TAU * i / 3.0 + 0.2
		_tent(Vector3(cos(a), 0, sin(a)) * 13.5, -a + PI / 2.0, i)
	for i in 3:
		var a := TAU * i / 3.0 + 1.25
		_woodpile(Vector3(cos(a), 0, sin(a)) * 9.5, -a)
	for i in 4:
		var a := TAU * i / 4.0 + 0.75
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(14.0, 15.5)
		_static_box(p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0), null, &"crate").rotation.y = rng.randf() * TAU
		_static_box(p + Vector3(1.05, 0.5, 0.2), Vector3(1.0, 1.0, 1.0), null, &"crate").rotation.y = rng.randf() * TAU
		_static_box(p + Vector3(0.5, 1.45, 0.1), Vector3(0.9, 0.9, 0.9), null, &"crate").rotation.y = rng.randf() * TAU
	for i in 5:
		var a := TAU * i / 5.0 + 0.95
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(6.5, 15.0)
		for k in 3:
			var size := rng.randf_range(0.6, 1.2)
			_static_box(p + Vector3(rng.randf_range(-0.7, 0.7), size / 2.0, rng.randf_range(-0.7, 0.7)),
					Vector3(size, size, size * 1.1), null, &"rock").rotation = Vector3(0, rng.randf() * TAU, 0)
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.build(ARENA_RADIUS)
	scenery.dress(_props)


## Zelt: Kollision als Block, das Aussehen kommt aus der Kulisse (Größe.x = Nummer der Farbe).
func _tent(pos: Vector3, yaw: float, number: int) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.6, 2.0, 3.2)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.0
	body.add_child(col)
	_world.add_child(body)
	_props.append([&"tent", body, Vector3(number, 0, 0)])


## Holzstapel: gestapelte Scheite.
func _woodpile(pos: Vector3, yaw: float) -> void:
	for row in 3:
		for k in 4 - row:
			var log_mesh := _static_box(Vector3.ZERO, Vector3(0.32, 0.32, 2.0), null, &"log")
			var local := Vector3((k - (3 - row) / 2.0) * 0.36, 0.16 + row * 0.3, 0)
			log_mesh.position = pos + local.rotated(Vector3.UP, yaw)
			log_mesh.rotation.y = yaw


## Kiste mit Kollision. Mit look statt Material zeichnet sie die Kulisse (erntefest.gd, dress()).
func _static_box(center: Vector3, size: Vector3, mat: Material, look := &"") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	if look != &"":
		_props.append([look, body, size])
	else:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mi.mesh = mesh
		mi.material_override = mat
		body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	return body


# --- Kamera, Bot, HUD ------------------------------------------------------------------

func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _camera.yaw
	if own and _alive.has(own.player_id) or _alive.is_empty():
		return
	if Time.get_ticks_msec() < _blast_view_until:
		return # erst die eigene Explosion zu Ende sehen, dann anderen zuschauen
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var target := _avatars.get_avatar(_alive[posmod(_spectate_index, _alive.size())])
	show_spectating(_alive[posmod(_spectate_index, _alive.size())])
	if target and _camera.target != target:
		_camera.target = target


## Farbiger Ring am Boden unter jeder Figur: die Stirnbänder allein sieht man im Getümmel von hinten und unter Hüten schlecht.
func _build_team_rings() -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.52
	mesh.outer_radius = 0.66
	mesh.rings = 28
	mesh.ring_segments = 4
	for id: int in _avatars.avatars:
		var ring := MeshInstance3D.new()
		ring.name = "TeamRing"
		ring.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Teams.team_color(get_team_of(id))
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale.y = 0.3
		ring.position.y = 0.07
		_avatars.avatars[id].character.add_child(ring) # verschwindet mit der Figur, wenn sie platzt


## Je Team, aus dem noch jemand dabei ist: „Team Gold 2“.
func _teams_text() -> String:
	var parts: Array[String] = []
	for i in teams.size():
		var left := (teams[i] as Array).filter(func(id: int) -> bool: return _alive.has(id)).size()
		if left > 0:
			parts.append(("%s %d" % [tr(Teams.team_name(i)), left]).replace(" ", "\u00a0")) # bricht nur zwischen den Teams um
	return "  ·  ".join(parts)


## Testbot: Mit Kartoffel zum Nächsten rennen, sonst vor dem Träger weglaufen.
func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	if _spud_of(own.player_id) >= 0:
		var best: PlayerAvatar = null
		var best_d := INF
		for id in _alive:
			if _spud_of(id) >= 0 or same_team(own.player_id, id):
				continue
			var other := _avatars.get_avatar(id)
			if other and other.global_position.distance_to(pos) < best_d:
				best_d = other.global_position.distance_to(pos)
				best = other
		if best:
			return Vector2(best.global_position.x - pos.x, best.global_position.z - pos.z).normalized()
		return Vector2.ZERO
	var holder := _nearest_holder(pos)
	if holder == null:
		return Vector2(-pos.x, -pos.z).normalized() * 0.3 if Vector2(pos.x, pos.z).length() > 7.0 else Vector2.ZERO
	var away := Vector2(pos.x - holder.global_position.x, pos.z - holder.global_position.z)
	# Weg vom Träger, aber nicht in den Zaun: zur Mitte hin abknicken
	var to_center := Vector2(-pos.x, -pos.z)
	var dir := away.normalized()
	if to_center.length() > ARENA_RADIUS - 3.0:
		dir = (dir + to_center.normalized() * 1.2).normalized()
	return dir


func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and not _game_over:
		_center_label.text = ""
	var own_spud := _spud_of(local_id())
	if not _game_over:
		var holders: Array[String] = []
		for spud in _spuds:
			if spud.holder >= 0:
				holders.append(get_player_name(spud.holder))
		_update_practice_marker()
		var holder_text := tr("Gleich kommt eine neue Kartoffel …")
		if holders.size() == 1:
			holder_text = (tr("%s hat die Kartoffel") if _spuds.size() == 1 else tr("%s hat eine Kartoffel")) % holders[0]
		elif holders.size() == 2:
			holder_text = tr("Kartoffeln: %s + %s") % holders
		_status_label.text = (tr("Noch %d  ·  %s") if _spuds.size() > 1 else tr("Noch %d im Spiel  ·  %s")) % [_alive.size(), holder_text]
		if is_team_mode():
			_status_label.text = _teams_text() + "\n" + holder_text
		if _practice.running:
			_status_label.text = "Übungskartoffeln" if own_spud >= 0 else "Weg von den Kartoffeln!"
	_warn_label.visible = own_spud >= 0 and not _game_over
	_danger.set_shader_parameter(&"power", lerpf(0.45, 1.0, _spuds[own_spud].heat) if _warn_label.visible else 0.0)
	if _warn_label.visible:
		_warn_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * TAU * lerpf(1.5, 6.0, _spuds[own_spud].heat))
	if _avatars.local_avatar and not _alive.has(local_id()) and not _game_over:
		_hint_label.text = Keybinds.fill(tr("{spectate_prev}/{spectate_next}: anderen zuschauen"))
	elif _elapsed < 10.0:
		_hint_label.text = Keybinds.fill(tr("{move} laufen · {dash} sprinten (Ausdauer) · {jump} springen · Kartoffel weitergeben: jemanden berühren") if not is_team_mode()
				else tr("{move} laufen · {dash} sprinten (Ausdauer) · {jump} springen · Kartoffel weitergeben: einen Gegner berühren"))
	else:
		_hint_label.text = ""


func _warn_text() -> String:
	if is_team_mode():
		return tr("Du hast die Kartoffel – berühr einen Gegner!") if _spuds.size() == 1 else tr("Du hast eine Kartoffel – berühr einen Gegner!")
	return tr("Du hast die Kartoffel – berühr jemanden!") if _spuds.size() == 1 else tr("Du hast eine Kartoffel – berühr jemanden!")


func _build_hud() -> void:
	var rim := ColorRect.new()
	rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger = ShaderMaterial.new()
	_danger.shader = DangerShader
	rim.material = _danger
	_hud.add_child(rim)
	_status_label = _label(28, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-370, HudKit.BELOW_ROUND)
	_status_label.add_to_group(HudKit.TOP_GROUP)
	_status_label.custom_minimum_size = Vector2(740, 0)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PartyTheme.make_title(_status_label, 26, Color.WHITE)
	if is_team_mode(): # vier Teams in einer Zeile
		_status_label.position.x = -460
		_status_label.custom_minimum_size.x = 920
	_hud.add_child(_status_label)
	_center_label = _label(52, Color(1, 0.85, 0.4))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -170)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	PartyTheme.make_title(_center_label, 56)
	if is_team_mode(): # „…, dein Team ist noch dabei“ ist breiter als das Bild, rechts stehen die Meldungen
		_center_label.position.x = -430
		_center_label.custom_minimum_size.x = 860
		_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_warn_label = _label(34, Color(1, 0.35, 0.2))
	_warn_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warn_label.position = Vector2(-500, -150)
	_warn_label.custom_minimum_size = Vector2(1000, 0)
	_warn_label.text = _warn_text()
	_warn_label.visible = false
	PartyTheme.make_title(_warn_label, 32, Color(1.0, 0.55, 0.25))
	_hud.add_child(_warn_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -40)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.show_percentage = false
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_stamina_bar.position = Vector2(-150, -78)
	_stamina_bar.custom_minimum_size = Vector2(300, 14)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_bar.add_theme_stylebox_override("fill", PartyTheme.box(PartyTheme.GOLD, PartyTheme.GOLD.lightened(0.4), 1, 7))
	_stamina_bar.add_theme_stylebox_override("background", PartyTheme.box(PartyTheme.NIGHT, PartyTheme.VIOLET, 2, 7))
	_hud.add_child(_stamina_bar)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-420, 96 if not is_team_mode() else 170) # die Zeile mit den Teams oben ist breiter und höher
	_feed.custom_minimum_size = Vector2(400, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _add_feed(text: String, color := Color(1, 0.85, 0.6)) -> void:
	if _feed == null:
		return
	var label := _label(20, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
