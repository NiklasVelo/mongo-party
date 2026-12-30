extends Minigame
## Tung Tung Tung Sahur: Ein zufälliger Spieler ist der Jäger mit dem Baseballschläger, alle
## anderen sind die Gejagten auf einem Bahnsteig. Wen der Schläger trifft, fliegt wie ein
## Baseball davon und ist raus. Der Jäger gewinnt, wenn er alle erwischt, sonst die Überlebenden
## bei Zeitablauf. Nur solo.
##
## Der Jäger hat zwei Fähigkeiten mit Abklingzeit: Trommeln (alle Gejagten werden kurz langsam)
## und Schläger werfen (trifft auf Distanz, kommt zum Jäger zurück).
## Alle 25 Sekunden fährt nach einer Warnung ein Zug durch (tung_zug.gd) und schleudert jeden vom Gleis, auch
## den Jäger; niemand scheidet dadurch aus. In den letzten 10 Sekunden ist der Jäger etwas schneller.
## Der Server entscheidet über jeden Treffer; die Flugbahn der Weggeschlagenen rechnet jeder
## Rechner selbst aus denselben Angaben (Ort, Richtung), sie sieht überall gleich aus.

const BotLevel := preload("res://core/bot_level.gd")
const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const TungLook := preload("res://minigames/tung_sahur/tung_look.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Finale := preload("res://minigames/shared/finale.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const TungHud := preload("res://minigames/tung_sahur/tung_hud.gd")
const TungNaehe := preload("res://minigames/tung_sahur/tung_naehe.gd")
const TungZug := preload("res://minigames/tung_sahur/tung_zug.gd")
const Bahnhof := preload("res://minigames/tung_sahur/bahnhof.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")

## Sekunden Zeitlimit: 10 Grundzeit plus 10 für jeden anwesenden Spieler (der Jäger zählt mit).
const TIME_BASE := 10.0
const TIME_PER_PLAYER := 10.0
## So lange steht der Jäger am Anfang still, die Gejagten laufen los.
const GRACE := 4.0
const HUNTER_SPEED := 1.1
## In den letzten Sekunden ist der Jäger etwas schneller. Ein Gejagter schafft mit Boost im Schnitt 1,12.
const FINAL_TIME := 10.0
const FINAL_SPEED := 1.15
const SWING_RANGE := 2.8
## Treffer-Kegel um die Blickrichtung (Kosinus von 80°)
const SWING_COS := 0.17
const SWING_COOLDOWN := 0.9
## Nach dem Schlag ist der Jäger kurz langsamer
const SWING_LOCK := 0.35
const SWING_LOCK_SPEED := 0.55
## Drehwinkel des Schlägers beim Schwung (Bogen um die senkrechte Achse der Hand)
const SWING_FROM := 0.8
const SWING_TO := -2.9
const DRUM_COOLDOWN := 20.0
const DRUM_TIME := 4.0
const DRUM_SLOW := 0.5
const THROW_COOLDOWN := 10.0
const THROW_RANGE := 22.0
const THROW_SPEED := 30.0
const BACK_SPEED := 26.0
const BAT_RADIUS := 1.1
const BAT_MAX_TIME := 6.0
## Flug der Weggeschlagenen (wie ein Wurf: Geschwindigkeit waagerecht und hoch, Schwerkraft)
const FLY_H := 17.0
const FLY_V := 19.0
const FLY_G := 20.0
## So lange ist das Schlussbild zu sehen, bevor die Ergebnistafel kommt
const FINALE_TIME := 4.0
const DRUM_FLASH := Color(1.0, 0.7, 0.2, 0.35)
const STUN_FLASH := Color(0.4, 0.7, 1.0, 0.35)
## Höhe der Körpermitte über den Füßen
const BODY_CENTER := 0.95

# --- Fallen gegen den Jäger und Boost für die Gejagten ---
## Falle: Fangnetz (zum Werfen, trifft den Jäger direkt) und Bärenfalle (zum Auslegen, er tritt hinein)
enum Trap { NET, MINE }
## So lange sitzt der Jäger fest; danach ist er kurz gegen Fallen gefeit (keine Dauer-Sperre)
const STUN_TIME := 5.0
const STUN_IMMUNE := 3.0
## Fangnetz: Fluggeschwindigkeit, Reichweite, Trefferradius um die Körpermitte
const NET_SPEED := 24.0
const NET_RANGE := 20.0
const NET_RADIUS := 1.25
## Bärenfalle: Auslöseradius, Scharfstellzeit nach dem Auslegen
const MINE_RADIUS := 1.15
const MINE_ARM_TIME := 1.0
## Kisten: Anzahl nach Spielerzahl (3 bei 2 Spielern, höchstens 6), Aufnahmeradius, Nachschub
const CRATE_BASE := 3
const CRATE_MAX := 6
const CRATE_PICKUP := 1.4
const CRATE_RESPAWN := 30.0
## Boost der Gejagten (Taste „Sprinten / Dash“): kurz schneller, dann Abklingzeit
const BOOST_TIME := 1.2
const BOOST_FACTOR := 1.5
const BOOST_COOLDOWN := 5.0

# --- Zug (Zeiten und Maße in tung_zug.gd) ---
## Trifft er den Jäger, sitzt der so lange fest; ein geschleuderter Gejagter ist so lange sicher vor dem Schläger
const TRAIN_STUN := 2.0
const TRAIN_SAFE := 1.5
## Derselbe Spieler wird frühestens nach so vielen Sekunden wieder getroffen
const TRAIN_AGAIN := 1.0
## So lange muss er im Zug stehen: gleicht die Laufzeit im Netz aus, wer bei sich gerade noch wegkam, bleibt verschont
const TRAIN_GRACE := 0.12

# --- Durchsagen der Ausgeschiedenen: für alle dieselbe, verraten nichts ---
## So lange nach einer Durchsage (oder dem eigenen Ausscheiden) kommt die nächste; eine Sperre für alle zusammen
const SAY_COOLDOWN := 12.0
const SAY_FIRST := 4.0
const SAYINGS: Array[String] = [
	"Achtung! Herrenlose Holzklötze bitte sofort dem Personal melden.", # loc
	"Auf Gleis 1 schläft ein Zug. Bitte leise weglaufen.", # loc
	"Rennen auf dem Bahnsteig ist verboten. Heute drücken wir ein Auge zu.", # loc
	"Der Schlaf um 3:33 Uhr fällt heute leider aus.", # loc
	"Wegen Trommelns verzögert sich die Nachtruhe um wenige Stunden.", # loc
	"Fundbüro an alle: Wer vermisst einen Baseballschläger? Nein? Schade.", # loc
	"Bitte lassen Sie Ihr Gepäck nicht allein. Es fürchtet sich.", # loc
	"Der Kiosk hat geöffnet. Der Verkäufer hat geschlossen.", # loc
]

# --- Führung für Neulinge ---
## Gemerkt, sobald man die erste Falle geworfen oder ausgelegt hat
const TRAP_KEY := "tung_sahur_falle"
const CRATE_COLOR := Color(1.0, 0.85, 0.35)
## Zu einer Kiste im Gleisbett (Zug!) oder mit dem Jäger so nah daran wird niemand geschickt, wenn es eine andere gibt (m)
const CRATE_DANGER := 7.0
const CRATE_DETOUR := 25.0
## Der Pfeil springt erst um, wenn eine andere Kiste so viel günstiger liegt (m)
const CRATE_SWITCH := 4.0

## Wie viele Kisten für so viele Spieler ausliegen.
static func crate_count(count: int) -> int:
	return clampi(CRATE_BASE + int(maxf(0.0, count - 2.0) / 3.0), CRATE_BASE, CRATE_MAX)


var _alive: Array[int] = []
var _out_order: Array[int] = []
var _out_at := {}
var _hunter := -1
var _running := false
var _game_over := false
var _hunter_won := false
var _elapsed := 0.0
var _time_total := 0.0
var _time_left := 0.0
var _grace_left := 0.0
## Nur zum Testen: dieser Spieler wird Jäger statt eines zufälligen
var forced_hunter := -1

# Nur Server: Abklingzeiten und fliegender Schläger
var _srv_swing_cd := 0.0
var _srv_drum_cd := 0.0
var _srv_throw_cd := 0.0
var _bat_on := false
var _bat_back := false
var _bat_pos := Vector3.ZERO
var _bat_dir := Vector3.FORWARD
var _bat_dist := 0.0
var _bat_age := 0.0
# Nur Testbots: letzte gesehene Stelle, Reaktionszeit nach dem Sichten
var _bot_last_seen := Vector3.ZERO
var _bot_has_goal := false
var _bot_saw := false
var _bot_act_timer := 0.0
var _bat_sync := 0.0

# Nur Server: Kisten, fliegende Netze, ausgelegte Fallen, Betäubung des Jägers
var _crates: Array[Dictionary] = [] # { spot, kind, active, wait }
var _srv_projs: Array[Dictionary] = [] # { id, pos, dir, dist }
var _srv_mines: Array[Dictionary] = [] # { id, pos, armed_at }
var _stun_left := 0.0
var _immune_left := 0.0
var _srv_say_cd := 0.0
var _next_id := 1
## Nur zum Testen: so viele Kisten statt der üblichen Zahl (-1 = üblich)
var forced_crates := -1
## Nur für den Netztest: wie oft jedes Fallen-Ereignis auf diesem Rechner angekommen ist
var event_counts := { "kiste": 0, "netz": 0, "falle": 0, "festgesetzt": 0, "boost": 0, "zug": 0, "geschleudert": 0,
		"endspurt": 0, "durchsage": 0 }

# Alle Rechner: wer trägt welche Falle, Anzeige der Kisten, Netze, Fallen, Boost, Betäubung
var _carry := {} # Spieler-ID -> Trap
var _crate_nodes: Array[Node3D] = []
var _crate_spots: Array[int] = []
var _crate_active: Array[bool] = []
var _projs := {} # id -> { node, dir }
var _mine_nodes := {} # id -> Node3D
var _boost_until := {} # Spieler-ID -> _elapsed
var _cd_boost := 0.0
var _stun_until := -1.0
var _stars: Node3D
var _zug: TungZug
var _hall: Bahnhof
var _fx: Node3D
var _beat := 0.0 # Trommelschlag am Jäger, klingt ab
var _cd_say := 0.0
var _safe_until := {} # Spieler-ID -> _elapsed: vom Zug geschleudert, der Schläger trifft ihn noch nicht
var _final := false # die letzten Sekunden laufen, der Jäger ist schneller
# Nur Server: wann der nächste Zug da ist, seine Richtung, wen er zuletzt wann getroffen hat
var _next_train := TungZug.INTERVAL
var _train_dir := 1.0
var _train_hit_at := {}
var _train_inside := {} # Spieler-ID -> Sekunden im Zug
## Nur zum Testen: false = es fährt kein Zug
var trains := true

# Alle: Anzeige und lokale Abklingzeiten
var _cd_swing := 0.0
var _cd_drum := 0.0
var _cd_throw := 0.0
var _swing_lock := 0.0
var _slow_until := -1.0
var _bat_held: Node3D
var _bat_pivot: Node3D
var _bat_flying: Node3D
var _bat_target := Vector3.ZERO
var _bat_trail: CPUParticles3D
var _bat_spin := 0.0
var _flights: Array[Dictionary] = []
var _flight_view_until := 0 # ms: so lange schaut man dem eigenen Flug nach
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _clock: HudKit.Clock
var _heads: HudKit.Heads
var _center_label: Label
var _hint: TungHud.Plate
var _perk: TungHud.Plate
var _hint_label: Label # die Schrift auf der jeweiligen Tafel
var _perk_label: Label
var _feed: VBoxContainer
var _flash: ColorRect
var _flash_tween: Tween
var _skills: TungHud
var _naehe: TungNaehe
var _finale: Finale
var _message_time := 0.0
var _help: CanvasLayer
var _new_here := false # hat noch nie eine Falle benutzt
var _guide_crate := -1 # Kiste, auf die der Pfeil zeigt
var _glowing_ids := {}

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


## Zeitlimit in Sekunden für so viele Spieler.
static func time_limit(count: int) -> float:
	return TIME_BASE + TIME_PER_PLAYER * maxf(0.0, float(count))


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	Map.build(_world)
	_fx = Fx.of(self)
	_hall = Bahnhof.new()
	_world.add_child(_hall)
	_hall.build(self)
	_finale = Finale.make(self)
	_finale.group_name = "Die Gejagten" # loc mehrere Überlebende gewinnen gemeinsam, das ist kein Gleichstand
	_zug = TungZug.new()
	_world.add_child(_zug)
	_alive = p_players.duplicate()
	var positions := Map.spawn_points(p_players.size())
	var facings: Array[float] = []
	for pos in positions:
		facings.append(atan2(pos.x, pos.z)) # zur Bahnsteigmitte
	_avatars.spawn(p_players, positions, facings)
	_bat_held = _make_bat()
	_bat_held.visible = false
	_bat_flying = _make_bat()
	_bat_flying.visible = false
	_bat_trail = _make_trail()
	add_child(_bat_flying)
	add_child(_bat_trail)
	var own := _avatars.local_avatar
	_help = GameHelp.make(self, "tung_sahur")
	_help.step_bottom = 150.0 # über den Ringen
	PadPlay.make(self)
	_new_here = own != null and not own.bot and GameHelp.is_new(TRAP_KEY)
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.distance = 7.5
		_camera.pitch = -0.4
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	if is_server():
		# Nur wer noch da ist: Ohne Jäger liefe die Runde leer ab
		var pool: Array[int] = players.filter(func(id: int) -> bool: return NetworkManager.players.has(id))
		if pool.is_empty():
			pool = players.duplicate()
		var chosen: int = forced_hunter if players.has(forced_hunter) else pool.pick_random()
		var limit := time_limit(pool.size())
		_begin(chosen, limit)
		rpc_clients(&"_rpc_begin", chosen, limit)
		var spots := _pick_crates()
		rpc_clients(&"_rpc_crates", PackedInt32Array(spots))
		_show_crates(spots)
	elif _hunter < 0:
		_set_local_controls()


## Alle Rechner: Jäger steht fest, die Uhr läuft.
func _begin(hunter: int, limit: float) -> void:
	_hunter = hunter
	_alive.erase(hunter)
	_time_total = limit
	_time_left = limit
	_grace_left = GRACE
	var avatar := _avatars.get_avatar(hunter)
	if avatar:
		avatar.face_camera = true
		avatar.speed_factor = HUNTER_SPEED
		avatar.character.holds_item = true
		_attach_bat(avatar)
		_transform_hunter(avatar)
	_add_feed(tr("%s ist Tung Tung Tung Sahur!") % get_player_name(hunter))
	if hunter == local_id():
		_show_message("Du bist Tung Tung Tung Sahur!\nTrifft sie alle!", 3.5)
	else:
		_show_message(tr("Lauft! %s ist Tung Tung Tung Sahur!") % get_player_name(hunter), 3.5)
	Sfx.play("tung_trommel", -4.0)
	_set_local_controls()
	if _avatars.local_avatar and can_capture_mouse() and not _avatars.local_avatar.bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Der Jäger wird sichtbar zu Tung Tung Tung Sahur (alle Rechner, Server zeigt nichts an).
func _transform_hunter(avatar: PlayerAvatar) -> void:
	if not NetworkManager.is_dedicated_server():
		TungLook.apply(avatar.character)


func _exit_tree() -> void:
	# Die Figuren gehen mit dem Minispiel, aber sicherheitshalber wieder zurückverwandeln
	var avatar := _avatars.get_avatar(_hunter) if is_instance_valid(_avatars) and _hunter >= 0 else null
	if avatar and avatar.character:
		TungLook.revert(avatar.character, NetworkManager.get_player_color(_hunter))


func on_player_left(id: int) -> void:
	if _game_over:
		return
	var was_alive := _alive.has(id)
	_carry.erase(id)
	if was_alive:
		_alive.erase(id)
		_out_order.append(id)
		_out_at[id] = _elapsed
	_remove_avatar(id)
	rpc_clients(&"_rpc_player_left", id)
	if id == _hunter:
		_end(false)
	else:
		_check_end()


func force_finish() -> void:
	_end(false)
	finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


func _process(delta: float) -> void:
	if _running and not _game_over:
		_elapsed += delta
		_time_left = maxf(0.0, _time_left - delta)
		_grace_left = maxf(0.0, _grace_left - delta)
		_cd_swing = maxf(0.0, _cd_swing - delta)
		_cd_drum = maxf(0.0, _cd_drum - delta)
		if _bat_on_client():
			_cd_throw = THROW_COOLDOWN
		else:
			_cd_throw = maxf(0.0, _cd_throw - delta)
		_swing_lock = maxf(0.0, _swing_lock - delta)
		_cd_boost = maxf(0.0, _cd_boost - delta)
		_cd_say = maxf(0.0, _cd_say - delta)
		_hall.show_time(_time_left, _alive.size())
	_beat = maxf(0.0, _beat - delta * 2.5)
	_update_train(delta)
	_update_local()
	_update_nets(delta)
	_update_flights(delta)
	_update_bat(delta)
	_update_glow()
	if _camera:
		_update_camera()
		_update_hud(delta)
		_update_guide()


func _physics_process(delta: float) -> void:
	if not (is_server() and _running and not _game_over):
		return
	_srv_swing_cd = maxf(0.0, _srv_swing_cd - delta)
	_srv_drum_cd = maxf(0.0, _srv_drum_cd - delta)
	_srv_say_cd = maxf(0.0, _srv_say_cd - delta)
	if not _bat_on:
		_srv_throw_cd = maxf(0.0, _srv_throw_cd - delta)
	else:
		_tick_bat(delta)
	if _game_over:
		return
	_tick_stun(delta)
	_tick_crates(delta)
	_tick_nets(delta)
	_tick_mines()
	_tick_train(delta)
	_tick_final()
	if _hunter >= 0 and _time_left <= 0.0:
		_end(false)


# --- Server: Fähigkeiten ----------------------------------------------------------------

func _can_act(id: int) -> bool:
	return is_server() and _running and not _game_over and id == _hunter \
			and _grace_left <= 0.0 and _stun_left <= 0.0 and _avatars.get_avatar(id) != null


@rpc("any_peer", "call_remote", "reliable")
func _rpc_swing(yaw: float) -> void:
	_server_swing(get_sender_id(), yaw)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_drum() -> void:
	_server_drum(get_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_throw(yaw: float) -> void:
	_server_throw(get_sender_id(), yaw)


func _server_swing(id: int, yaw: float) -> void:
	if not is_finite(yaw) or not _can_act(id) or _srv_swing_cd > 0.0 or _bat_on:
		return
	_srv_swing_cd = SWING_COOLDOWN
	var origin := _avatars.get_avatar(id).global_position
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var hits: Array[int] = []
	for victim in _alive:
		var avatar := _avatars.get_avatar(victim)
		if avatar == null or _train_safe(victim):
			continue
		var offset := avatar.global_position - origin
		var flat := Vector3(offset.x, 0.0, offset.z)
		if absf(offset.y) > 2.0 or flat.length() > SWING_RANGE:
			continue
		if flat.length() >= 0.6 and flat.normalized().dot(forward) < SWING_COS:
			continue
		if _free_line(origin, avatar.global_position): # wie der Wurf: nicht durch Säulen und Wände
			hits.append(victim)
	rpc_clients(&"_rpc_swing_fx", id, yaw)
	_swing_fx(id, yaw)
	for victim in hits:
		var offset := _avatars.get_avatar(victim).global_position - origin
		var away := Vector3(offset.x, 0.0, offset.z).normalized()
		_eliminate(victim, (forward + away).normalized())
	_check_end()


func _server_drum(id: int) -> void:
	if not _can_act(id) or _srv_drum_cd > 0.0:
		return
	_srv_drum_cd = DRUM_COOLDOWN
	rpc_clients(&"_rpc_drum_fx")
	_drum_fx()


func _server_throw(id: int, yaw: float) -> void:
	if not is_finite(yaw) or not _can_act(id) or _bat_on or _srv_throw_cd > 0.0 or _srv_swing_cd > 0.0:
		return
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	_bat_on = true
	_bat_back = false
	_bat_dir = forward
	_bat_dist = 0.0
	_bat_age = 0.0
	_bat_pos = _avatars.get_avatar(id).global_position + Vector3(0, 1.1, 0) + forward * 0.8
	rpc_clients(&"_rpc_bat_thrown", _bat_pos)
	_bat_thrown(_bat_pos)


func _tick_bat(delta: float) -> void:
	_bat_age += delta
	var hunter := _avatars.get_avatar(_hunter)
	if hunter == null or _bat_age > BAT_MAX_TIME:
		_bat_return_done()
		return
	var hit_dir := _bat_dir
	if not _bat_back:
		var step := _bat_dir * THROW_SPEED * delta
		var query := PhysicsRayQueryParameters3D.create(_bat_pos, _bat_pos + step)
		query.collision_mask = 1 # nur das Level: prallt an Säulen und Wänden ab
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			_bat_back = true
		else:
			_bat_pos += step
			_bat_dist += step.length()
			if _bat_dist >= THROW_RANGE:
				_bat_back = true
	else:
		var to_hunter := hunter.global_position + Vector3(0, 1.1, 0) - _bat_pos
		if to_hunter.length() < 1.0:
			_bat_return_done()
			return
		hit_dir = to_hunter.normalized()
		hit_dir.y = 0.0
		hit_dir = hit_dir.normalized() if hit_dir.length() > 0.01 else _bat_dir
		_bat_pos += to_hunter.normalized() * minf(BACK_SPEED * delta, to_hunter.length())
	for victim in _alive.duplicate():
		var avatar := _avatars.get_avatar(victim)
		if avatar and not _train_safe(victim) and _bat_pos.distance_to(avatar.global_position + Vector3(0, 0.9, 0)) < BAT_RADIUS:
			_eliminate(victim, hit_dir)
	_check_end()
	_bat_sync -= delta
	if _bat_sync <= 0.0 and _bat_on:
		_bat_sync = 0.04
		rpc_clients(&"_rpc_bat_pos", _bat_pos)
		_bat_target = _bat_pos


func _bat_return_done() -> void:
	_bat_on = false
	_srv_throw_cd = THROW_COOLDOWN
	rpc_clients(&"_rpc_bat_back")
	_bat_arrived()


## Spieler ausscheiden lassen; dir ist die Richtung, in die er fliegt.
func _eliminate(victim: int, dir: Vector3) -> void:
	if _game_over or not _alive.has(victim):
		return
	var avatar := _avatars.get_avatar(victim)
	var from := avatar.global_position if avatar else Vector3.ZERO
	_alive.erase(victim)
	_out_order.append(victim)
	_out_at[victim] = _elapsed
	NetworkManager.log_info("Tung Sahur: %s ist raus (%.1f s)" % [get_player_name(victim), _elapsed])
	rpc_clients(&"_rpc_hit", victim, from, dir)
	_hit(victim, from, dir)
	# Erfolg „Triple-T“: Treffer als Jäger zählen (nur Server, Gäste und das eigene zweite Fenster nicht)
	PlayerProfiles.server_count(_hunter, "tung_hits", victim)


func _check_end() -> void:
	if _game_over or not is_server() or _hunter < 0:
		return
	if _alive.is_empty():
		_end(true)


func _end(hunter_won: bool) -> void:
	if _game_over or not is_server():
		return
	# Je länger jemand durchhält, desto besser; wer bis zum Schluss bleibt, gewinnt
	var score := {}
	for id in players:
		score[id] = -1.0
	for id in _out_order:
		score[id] = float(_out_at.get(id, 0.0))
	if hunter_won:
		score[_hunter] = 100000.0
	else:
		for id in _alive:
			score[id] = 100000.0
	_game_over_fx(hunter_won)
	rpc_clients(&"_rpc_game_over", hunter_won)
	# finish_after hält die Wertung fest (Weggang, Zeitlimit), finale.gd zeigt so lange den Sieger
	var ranking := make_ranking(score)
	var text := Loc.msg("hat alle erwischt") if hunter_won else Loc.msg_n("hat überlebt", "haben überlebt", _alive.size(), [])
	finish_after(ranking, FINALE_TIME)
	_finale.play(ranking, text, FINALE_TIME)


# --- Ereignisse (auf allen Rechnern) ---------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_begin(hunter: int, limit: float) -> void:
	_begin(hunter, limit)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(victim: int, from: Vector3, dir: Vector3) -> void:
	_hit(victim, from, dir)


@rpc("authority", "call_remote", "reliable")
func _rpc_swing_fx(id: int, yaw: float) -> void:
	_swing_fx(id, yaw)


@rpc("authority", "call_remote", "reliable")
func _rpc_drum_fx() -> void:
	_drum_fx()


@rpc("authority", "call_remote", "reliable")
func _rpc_bat_thrown(pos: Vector3) -> void:
	_bat_thrown(pos)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_bat_pos(pos: Vector3) -> void:
	_bat_target = pos


@rpc("authority", "call_remote", "reliable")
func _rpc_bat_back() -> void:
	_bat_arrived()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_carry.erase(id)
	_remove_avatar(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(hunter_won: bool) -> void:
	_game_over_fx(hunter_won)


## Ob die Figur gerade ausgeblendet ist (Weggeschlagene fliegen als eigene Figur).
func _get_avatar_hidden(id: int) -> bool:
	var avatar := _avatars.get_avatar(id)
	return avatar != null and avatar.hide_model


func _remove_avatar(id: int) -> void:
	_avatars.remove(id)


func _swing_fx(id: int, _yaw: float) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar:
		Sfx.play_at("tung_wurf", avatar.global_position, -2.0, 25.0)
	if id == local_id():
		return # der eigene Schwung läuft schon seit dem Tastendruck
	_play_swing_animation()


func _play_swing_animation() -> void:
	if _bat_pivot == null or not _bat_held.visible:
		return
	# Ausholen nach hinten, dann in einem Bogen an der rechten Seite nach vorn durchziehen
	_bat_pivot.rotation.z = SWING_FROM
	var tween := _bat_pivot.create_tween()
	tween.tween_property(_bat_pivot, "rotation:z", SWING_TO, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_bat_pivot, "rotation:z", 0.0, 0.35)


func _drum_fx() -> void:
	_slow_until = _elapsed + DRUM_TIME
	_beat = 1.0
	_hall.drum()
	var drummer := _avatars.get_avatar(_hunter)
	if drummer:
		_fx.ring(drummer.global_position + Vector3(0, 0.1, 0), Color(1.0, 0.6, 0.2), 9.0)
	Sfx.play("tung_trommel", 0.0)
	_show_message("TUNG TUNG TUNG!", 1.6)
	_flash_screen(DRUM_FLASH, 1.2)
	if _camera:
		_camera.kick(0.5, 5.0)
	if _hunter != local_id() and _camera:
		_add_feed("Die Trommel macht langsam!")


## Kurzer Blitz über das ganze Bild, der in seconds verblasst; ein neuer löst den alten ab.
func _flash_screen(color: Color, seconds: float) -> void:
	if _flash == null:
		return
	if _flash_tween:
		_flash_tween.kill()
	_flash.color = color
	_flash_tween = _flash.create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, seconds)


func _bat_thrown(pos: Vector3) -> void:
	_bat_target = pos
	_bat_flying.global_position = pos
	_bat_flying.visible = true
	_bat_held.visible = false
	_bat_trail.global_position = pos
	_bat_trail.emitting = true
	Sfx.play_at("tung_wurf", pos, 2.0, 30.0)


func _bat_arrived() -> void:
	_bat_flying.visible = false
	_bat_trail.emitting = false
	var avatar := _avatars.get_avatar(_hunter)
	if avatar:
		_bat_held.visible = true
		Sfx.play_at("item", avatar.global_position, -2.0, 15.0)
	if _hunter == local_id():
		_cd_throw = THROW_COOLDOWN


func _hit(victim: int, from: Vector3, dir: Vector3) -> void:
	_alive.erase(victim)
	_carry.erase(victim)
	_hall.hit()
	if victim == local_id():
		_cd_say = SAY_FIRST
	var avatar := _avatars.get_avatar(victim)
	_add_feed(tr("%s wurde weggeschlagen!") % get_player_name(victim))
	Sfx.play_at("tung_schlag", from, 2.0, 40.0)
	_fx.splinters(from + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.45), 16, 1.2)
	_fx.ring(from + Vector3(0, 1.0, 0), Color(1.0, 0.8, 0.4), 2.2, Vector3(dir.x, 0.0, dir.z) if Vector2(dir.x, dir.z).length() > 0.01 else Vector3.UP)
	if avatar:
		avatar.hide_model = true
		avatar.controls_enabled = false
		avatar.velocity = Vector3.ZERO
		_launch(victim, from, dir)
	if victim == local_id():
		_show_message("Weggeschlagen! Du bist raus.", 3.0)
	if _camera and _camera.target and _camera.target.global_position.distance_to(from) < 10.0:
		_camera.kick(0.7, 7.0)


func _game_over_fx(hunter_won: bool) -> void:
	_running = false
	_game_over = true
	_hunter_won = hunter_won
	_hall.over(hunter_won)
	if _zug.is_warning(): # der angekündigte Zug kommt nicht mehr ins Schlussbild
		_zug.stop()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.speed_factor = 1.0
	var winners: Array[int] = []
	if hunter_won:
		winners.append(_hunter)
	else:
		winners.assign(_alive)
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	if _center_label:
		_message_time = 99.0
		if hunter_won:
			_center_label.text = tr("%s hat alle erwischt!") % get_player_name(_hunter)
		else:
			_center_label.text = "Zeit um – die Gejagten überleben!"
	if not hunter_won:
		Sfx.play("gong", -4.0)


# --- Fallen: Kisten, Fangnetz, Bärenfalle, Betäubung ----------------------------------------
# Der Server entscheidet alles: welche Kisten wo liegen und was drin ist, wer sie aufnimmt, wohin
# das Netz fliegt, wann eine Falle zuschnappt und wie lange der Jäger festsitzt. Die Clients
# schicken nur „Falle benutzen“ (Blickrichtung) und „Boost“; alles Sichtbare kommt per RPC.

## Nur Server: würfelt die Kisten (Plätze aus der Karte, Inhalt je Kiste zufällig).
func _pick_crates() -> Array[int]:
	var all: Array[int] = []
	for i in Map.CRATE_SPOTS.size():
		all.append(i)
	all.shuffle()
	var count := forced_crates if forced_crates >= 0 else crate_count(players.size())
	var spots: Array[int] = []
	spots.assign(all.slice(0, mini(count, all.size())))
	_crates.clear()
	for spot in spots:
		_crates.append({ "spot": spot, "kind": _random_trap(), "active": true, "wait": 0.0 })
	return spots


func _random_trap() -> int:
	return Trap.NET if randf() < 0.5 else Trap.MINE


func _trap_name(kind: int) -> String:
	return tr("Fangnetz") if kind == Trap.NET else tr("Bärenfalle")


func _tick_crates(delta: float) -> void:
	for index in _crates.size():
		var crate := _crates[index]
		if not crate["active"]:
			crate["wait"] = float(crate["wait"]) - delta
			if float(crate["wait"]) <= 0.0:
				crate["active"] = true
				crate["kind"] = _random_trap()
				rpc_clients(&"_rpc_crate_set", index, true)
				_crate_set(index, true)
			continue
		var pos: Vector3 = Map.CRATE_SPOTS[crate["spot"]]
		for id in _alive:
			if _carry.has(id):
				continue
			var avatar := _avatars.get_avatar(id)
			if avatar == null:
				continue
			var offset := avatar.global_position - pos
			if Vector2(offset.x, offset.z).length() > CRATE_PICKUP or absf(offset.y) > 1.6:
				continue
			crate["active"] = false
			crate["wait"] = CRATE_RESPAWN
			rpc_clients(&"_rpc_crate_taken", index, id, crate["kind"])
			_crate_taken(index, id, crate["kind"])
			break


func _tick_stun(delta: float) -> void:
	if _stun_left > 0.0:
		_stun_left = maxf(0.0, _stun_left - delta)
		if _stun_left <= 0.0:
			_immune_left = STUN_IMMUNE
	else:
		_immune_left = maxf(0.0, _immune_left - delta)


## Nur Server: Jäger festsetzen (nicht, solange er schon festsitzt oder gerade frei gekommen ist).
func _server_stun(cause: String, seconds := STUN_TIME, by_train := false) -> bool:
	if _stun_left > 0.0 or _immune_left > 0.0 or _game_over:
		return false
	_stun_left = seconds
	NetworkManager.log_info("Tung Sahur: Jäger festgesetzt (%s, %.1f s)" % [cause, _elapsed])
	rpc_clients(&"_rpc_stun", seconds, by_train)
	_stun_fx(seconds, by_train)
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_use_trap(yaw: float) -> void:
	_server_use_trap(get_sender_id(), yaw)


func _server_use_trap(id: int, yaw: float) -> void:
	if not is_finite(yaw) or not is_server() or not _running or _game_over or not _alive.has(id) \
			or not _carry.has(id) or _avatars.get_avatar(id) == null:
		return
	if not NetworkManager.allow_request(id, "tung_trap", 250):
		return
	var kind: int = _carry[id]
	var avatar := _avatars.get_avatar(id)
	rpc_clients(&"_rpc_trap_used", id)
	_trap_used(id)
	if kind == Trap.NET:
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var start := avatar.global_position + Vector3(0, 1.1, 0) + forward * 0.8
		var net := { "id": _next_id, "pos": start, "dir": forward, "dist": 0.0 }
		_next_id += 1
		_srv_projs.append(net)
		rpc_clients(&"_rpc_net_spawn", net["id"], start, forward)
		_net_spawn(net["id"], start, forward)
	else:
		var pos := _floor_under(avatar.global_position)
		var mine := { "id": _next_id, "pos": pos, "armed_at": _elapsed + MINE_ARM_TIME }
		_next_id += 1
		_srv_mines.append(mine)
		rpc_clients(&"_rpc_mine_placed", mine["id"], pos)
		_mine_placed(mine["id"], pos)


## Boden unter einer Figur, auch wenn sie gerade springt: Bahnsteig, Gleisbett oder worauf man stehen kann (Bank).
func _floor_under(pos: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, pos + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3(pos.x, Map.ground_height(pos) if hit.is_empty() else float(hit["position"].y), pos.z)


func _tick_nets(delta: float) -> void:
	var hunter := _avatars.get_avatar(_hunter)
	for net in _srv_projs.duplicate():
		var from: Vector3 = net["pos"]
		var to: Vector3 = from + (net["dir"] as Vector3) * NET_SPEED * delta
		var hit := false
		var end := false
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1 # nur das Level: Säulen und Wände fangen das Netz ab
		var wall := get_world_3d().direct_space_state.intersect_ray(query)
		if not wall.is_empty():
			to = wall["position"]
			end = true
		elif hunter and _stun_left <= 0.0 and _immune_left <= 0.0:
			var center := hunter.global_position + Vector3(0, BODY_CENTER, 0)
			var closest := Geometry3D.get_closest_point_to_segment(center, from, to)
			if closest.distance_to(center) < NET_RADIUS:
				to = closest
				hit = true
				end = true
		net["pos"] = to
		net["dist"] = float(net["dist"]) + from.distance_to(to)
		if float(net["dist"]) >= NET_RANGE:
			end = true
		if end:
			_srv_projs.erase(net)
			if hit:
				_server_stun("Netz") # noloc
			rpc_clients(&"_rpc_net_end", net["id"], to, hit)
			_net_end(net["id"], to, hit)


func _tick_mines() -> void:
	var hunter := _avatars.get_avatar(_hunter)
	if hunter == null or _stun_left > 0.0 or _immune_left > 0.0:
		return
	for mine in _srv_mines.duplicate():
		if _elapsed < float(mine["armed_at"]):
			continue
		var offset: Vector3 = hunter.global_position - (mine["pos"] as Vector3)
		if Vector2(offset.x, offset.z).length() < MINE_RADIUS and absf(offset.y) < 1.0:
			_srv_mines.erase(mine)
			_server_stun("Bärenfalle") # noloc
			rpc_clients(&"_rpc_mine_sprung", mine["id"])
			_mine_sprung(mine["id"])
			return


@rpc("any_peer", "call_remote", "reliable")
func _rpc_boost() -> void:
	_server_boost(get_sender_id())


func _server_boost(id: int) -> void:
	if not is_server() or not _running or _game_over or not _alive.has(id):
		return
	if not NetworkManager.allow_request(id, "tung_boost", int((BOOST_COOLDOWN - 0.5) * 1000.0)):
		return
	rpc_clients(&"_rpc_boost_fx", id)
	_boost_fx(id)


# --- Fallen: Ereignisse auf allen Rechnern ---------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_crates(spots: PackedInt32Array) -> void:
	_show_crates(Array(spots))


@rpc("authority", "call_remote", "reliable")
func _rpc_crate_set(index: int, active: bool) -> void:
	_crate_set(index, active)


@rpc("authority", "call_remote", "reliable")
func _rpc_crate_taken(index: int, id: int, kind: int) -> void:
	_crate_taken(index, id, kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_trap_used(id: int) -> void:
	_trap_used(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_net_spawn(id: int, pos: Vector3, dir: Vector3) -> void:
	_net_spawn(id, pos, dir)


@rpc("authority", "call_remote", "reliable")
func _rpc_net_end(id: int, pos: Vector3, hit: bool) -> void:
	_net_end(id, pos, hit)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_placed(id: int, pos: Vector3) -> void:
	_mine_placed(id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_sprung(id: int) -> void:
	_mine_sprung(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_stun(seconds: float, by_train: bool) -> void:
	_stun_fx(seconds, by_train)


@rpc("authority", "call_remote", "reliable")
func _rpc_boost_fx(id: int) -> void:
	_boost_fx(id)


func _show_crates(spots: Array) -> void:
	_crate_spots.assign(spots)
	_crate_active.clear()
	for spot in spots:
		_crate_active.append(true)
		if NetworkManager.is_dedicated_server():
			continue
		var crate := _make_crate()
		_world.add_child(crate)
		crate.position = Map.CRATE_SPOTS[spot]
		crate.rotation.y = float(spot) * 0.9
		_crate_nodes.append(crate)


func _crate_set(index: int, active: bool) -> void:
	if index >= _crate_active.size():
		return
	_crate_active[index] = active
	if index < _crate_nodes.size():
		_crate_nodes[index].visible = active
		if active:
			Sfx.play_at("item_da", _crate_nodes[index].global_position, -6.0, 12.0)


func _crate_taken(index: int, id: int, kind: int) -> void:
	event_counts["kiste"] += 1
	_carry[id] = kind
	if index >= _crate_active.size():
		return
	_crate_active[index] = false
	var pos: Vector3 = Map.CRATE_SPOTS[_crate_spots[index]]
	if index < _crate_nodes.size():
		_crate_nodes[index].visible = false
		_puff(pos + Vector3(0, 0.4, 0))
	Sfx.play_at("item", pos, 0.0, 20.0)
	if id == local_id():
		_show_message(tr("%s gefunden!\n%s") % [_trap_name(kind), _use_hint(kind)], 3.0)


func _use_hint(kind: int) -> String:
	return Keybinds.fill(tr("{primary}: werfen")) if kind == Trap.NET else Keybinds.fill(tr("{primary}: hinlegen"))


func _trap_used(id: int) -> void:
	_carry.erase(id)
	if id == local_id() and _new_here:
		_new_here = false
		GameHelp.mark_seen(TRAP_KEY)


# --- Führung für Neulinge: ein Pfeil zur nächsten Kiste, bis man die erste Falle benutzt hat ----------------------

func _update_guide() -> void:
	var own := _avatars.local_avatar
	var want := -1
	var text := ""
	if _new_here and own and _running and not _game_over and _hunter >= 0 and _alive.has(own.player_id):
		if _carry.has(own.player_id):
			text = "{primary}: Netz auf den Jäger werfen!" if _carry[own.player_id] == Trap.NET \
					else "{primary}: Falle hinlegen, wo der Jäger langläuft!" # loc
		else:
			want = _best_crate(own.global_position)
			if want >= 0:
				text = "Hol dir die Kiste: Darin ist eine Falle für den Jäger!" # loc
	if want != _guide_crate:
		if _guide_crate >= 0:
			_help.remove_marker(_crate_nodes[_guide_crate])
		_guide_crate = want
		if want >= 0:
			_help.add_marker(_crate_nodes[want], "KISTE ▼", CRATE_COLOR, 1.7, true, 1.5) # loc
	_help.step(text)


## Die nächste volle Kiste (-1 = keine). Eine im Gleisbett oder beim Jäger kommt zuletzt dran.
func _best_crate(from: Vector3) -> int:
	var hunter := _avatars.get_avatar(_hunter)
	var best := -1
	var best_cost := INF
	for i in _crate_nodes.size():
		if not _crate_active[i]:
			continue
		var at := _crate_nodes[i].global_position
		var cost := from.distance_to(at) - (CRATE_SWITCH if i == _guide_crate else 0.0)
		if at.y < -0.1 or hunter and hunter.global_position.distance_to(at) < CRATE_DANGER:
			cost += CRATE_DETOUR
		if cost < best_cost:
			best = i
			best_cost = cost
	return best


func _net_spawn(id: int, pos: Vector3, dir: Vector3) -> void:
	event_counts["netz"] += 1
	Sfx.play_at("tung_wurf", pos, -2.0, 25.0)
	if NetworkManager.is_dedicated_server():
		return
	var net := _make_net()
	_world.add_child(net)
	net.global_position = pos
	_projs[id] = { "node": net, "dir": dir }


func _net_end(id: int, pos: Vector3, hit: bool) -> void:
	var proj: Dictionary = _projs.get(id, {})
	_projs.erase(id)
	if proj.has("node") and is_instance_valid(proj["node"]):
		(proj["node"] as Node3D).queue_free()
	Sfx.play_at("rempler" if hit else "daneben", pos, 0.0, 25.0)
	if not NetworkManager.is_dedicated_server():
		_puff(pos)


func _update_nets(delta: float) -> void:
	for id in _projs:
		var proj: Dictionary = _projs[id]
		var node: Node3D = proj["node"]
		if is_instance_valid(node):
			node.global_position += (proj["dir"] as Vector3) * NET_SPEED * delta
			node.rotate_y(14.0 * delta)


func _mine_placed(id: int, pos: Vector3) -> void:
	event_counts["falle"] += 1
	Sfx.play_at("druck", pos, -2.0, 20.0)
	if NetworkManager.is_dedicated_server():
		return
	var mine := _make_mine()
	_world.add_child(mine)
	mine.global_position = pos
	# Aufpoppen statt hinstellen, damit man das Legen auch von weitem sieht
	mine.scale = Vector3(0.1, 0.1, 0.1)
	mine.create_tween().tween_property(mine, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	_mine_nodes[id] = mine


func _mine_sprung(id: int) -> void:
	var node: Node3D = _mine_nodes.get(id)
	_mine_nodes.erase(id)
	if node and is_instance_valid(node):
		_puff(node.global_position + Vector3(0, 0.3, 0))
		Sfx.play_at("zischen", node.global_position, 2.0, 30.0)
		node.queue_free()


## Der Jäger sitzt fest (alle Rechner): Sterne über dem Kopf, blaues Leuchten, Meldung.
func _stun_fx(seconds: float, by_train := false) -> void:
	event_counts["festgesetzt"] += 1
	_stun_until = _elapsed + seconds
	_hall.relief()
	Sfx.play("gong", -2.0)
	_add_feed((tr("%s wurde vom Zug erwischt!") if by_train else tr("%s sitzt in der Falle!")) % get_player_name(_hunter))
	if _hunter == local_id():
		_show_message((tr("VOM ZUG ERWISCHT!\n%d s lang geht nichts") if by_train else tr("FESTGESETZT!\n%d s lang geht nichts")) % ceili(seconds), seconds)
	else:
		_show_message("Der Zug hat Sahur erwischt! Lauft!" if by_train else "Sahur sitzt fest! Lauft oder legt nach!", 2.5)
	_flash_screen(STUN_FLASH, 1.0)
	if _camera:
		_camera.kick(0.6, 6.0)
	var avatar := _avatars.get_avatar(_hunter)
	if avatar and not NetworkManager.is_dedicated_server():
		if _stars == null or not is_instance_valid(_stars):
			_stars = _make_stars()
		if _stars.get_parent() != avatar:
			if _stars.get_parent():
				_stars.get_parent().remove_child(_stars)
			avatar.add_child(_stars)
		_stars.position = Vector3(0, 2.5, 0)


# --- Zug und Endspurt ------------------------------------------------------------------------
# Der Server gibt den Zug frei (_rpc_train), prüft an den Positionen, die er kennt, wer auf dem Gleis steht, und
# meldet jeden Treffer samt Stoß (_rpc_train_hit). Den Stoß führt der Rechner aus, der die Figur steuert.

func _tick_train(delta: float) -> void:
	if trains and _hunter >= 0 and not _zug.is_coming() and _elapsed >= _next_train - TungZug.WARN:
		_next_train += TungZug.INTERVAL
		if _time_left >= TungZug.WARN + TungZug.PASS: # er muss vor dem Ende ganz durchfahren können
			rpc_clients(&"_rpc_train", _train_dir)
			_train_comes(_train_dir)
			_train_dir = -_train_dir
	if not _zug.is_passing():
		_train_inside.clear()
		return
	for id: int in _alive + [_hunter]:
		var avatar := _avatars.get_avatar(id)
		if avatar == null or _elapsed < float(_train_hit_at.get(id, -INF)) + TRAIN_AGAIN or not _zug.hits(avatar.global_position):
			_train_inside.erase(id)
			continue
		_train_inside[id] = float(_train_inside.get(id, 0.0)) + delta
		if _train_inside[id] < TRAIN_GRACE:
			continue
		_train_hit_at[id] = _elapsed
		var impulse := _zug.impulse(avatar.global_position)
		rpc_clients(&"_rpc_train_hit", id, impulse)
		_train_hit(id, impulse)
		if id == _hunter:
			_server_stun("Zug", TRAIN_STUN, true) # noloc


func _tick_final() -> void:
	if _final or _hunter < 0 or _time_left > FINAL_TIME:
		return
	rpc_clients(&"_rpc_final")
	_final_begins()


@rpc("authority", "call_remote", "reliable")
func _rpc_train(direction: float) -> void:
	_train_comes(direction)


@rpc("authority", "call_remote", "reliable")
func _rpc_train_hit(id: int, impulse: Vector3) -> void:
	_train_hit(id, impulse)


@rpc("authority", "call_remote", "reliable")
func _rpc_final() -> void:
	_final_begins()


func _train_comes(direction: float) -> void:
	event_counts["zug"] += 1
	_zug.start(direction)
	_hall.train_warning()
	Sfx.play("gong", -4.0, 0.0, null, 1.5)
	_show_message("Zug fährt durch auf Gleis 2!\nRunter vom Gleis!", TungZug.WARN)


func _update_train(delta: float) -> void:
	if not _zug.is_coming():
		_hall.train_gone()
	if _zug.advance(delta):
		_hall.train_enters(_zug.dir)
		Sfx.play_at("schiffshupe", Vector3(-_zug.dir * Map.WALL_X, 1.0, Map.TRACK_Z), 0.0, 60.0, 0.0, 1.6)


## Alle Rechner: Der Zug hat jemanden erwischt.
func _train_hit(id: int, impulse: Vector3) -> void:
	event_counts["geschleudert"] += 1
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	Sfx.play_at("rempler", avatar.global_position, 2.0, 30.0)
	_puff(avatar.global_position + Vector3(0, 0.5, 0))
	if avatar.is_local:
		avatar.knockback(impulse)
	if id == _hunter:
		return # Meldung und Sterne kommen mit der Betäubung
	_safe_until[id] = _elapsed + TRAIN_SAFE
	_add_feed(tr("%s wurde vom Zug geschleudert!") % get_player_name(id))
	if id == local_id():
		_show_message("Vom Zug geschleudert!", 1.5)


## Eben vom Zug geschleudert: Der Stoß soll dem Jäger niemanden vor den Schläger werfen.
func _train_safe(id: int) -> bool:
	return _elapsed < float(_safe_until.get(id, -1.0))


func _final_begins() -> void:
	event_counts["endspurt"] += 1
	_final = true
	_hall.final_begins()
	_show_message(tr("Noch %d Sekunden!\nSahur wird schneller!") % int(FINAL_TIME), 2.0)


# --- Durchsagen ----------------------------------------------------------------------------------

## Darf gerade eine Durchsage kommen? Nicht, wenn der Zug angekündigt ist oder die letzten Sekunden laufen: Dann zählt
## jede Meldung, die etwas bedeutet.
func _may_say(id: int) -> bool:
	return _running and not _game_over and not _final and not _zug.is_coming() and _hunter >= 0 and id != _hunter \
			and players.has(id) and not _alive.has(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_say() -> void:
	_server_say(get_sender_id())


func _server_say(id: int) -> void:
	if not is_server() or _srv_say_cd > 0.0 or not _may_say(id) or _elapsed < float(_out_at.get(id, 0.0)) + SAY_FIRST - 0.5:
		return
	if not NetworkManager.allow_request(id, "tung_say", 1000):
		return
	_srv_say_cd = SAY_COOLDOWN - 0.5 # die Anzeige der Clients läuft etwas später ab
	var index := randi() % SAYINGS.size()
	rpc_clients(&"_rpc_said", index)
	_said(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_said(index: int) -> void:
	_said(index)


## Alle Rechner: Dreiklang, Text auf der Abfahrtstafel und rechts in den Meldungen. Von wem sie kommt, steht nicht da.
func _said(index: int) -> void:
	event_counts["durchsage"] += 1
	_cd_say = SAY_COOLDOWN
	var text := tr(SAYINGS[clampi(index, 0, SAYINGS.size() - 1)])
	_hall.announce(text)
	_add_feed(text, PartyTheme.GOLD)


func _try_say() -> void:
	if _cd_say <= 0.0 and _may_say(local_id()):
		_cd_say = 1.0 # bis der Server sie bringt
		rpc_server(&"_rpc_say")


func _hunter_speed() -> float:
	return FINAL_SPEED if _final else HUNTER_SPEED


func _stunned() -> bool:
	return _elapsed < _stun_until


func _boost_fx(id: int) -> void:
	event_counts["boost"] += 1
	_boost_until[id] = _elapsed + BOOST_TIME
	var avatar := _avatars.get_avatar(id)
	if avatar:
		Sfx.play_at("boost", avatar.global_position, -3.0, 20.0)
		if not NetworkManager.is_dedicated_server():
			_puff(avatar.global_position + Vector3(0, 0.2, 0))


func _boosting(id: int) -> bool:
	return _elapsed < float(_boost_until.get(id, -1.0))


func _puff(pos: Vector3) -> void:
	_fx.dust(pos)


## Überseekiste aus Latten mit dunklen Bändern; bewusst unauffällig (keine Leuchtfarbe, kein Hinweisschild).
func _make_crate() -> Node3D:
	var wood := Color(0.54, 0.39, 0.23)
	var dark := Color(0.2, 0.15, 0.12)
	var poly := LowPoly.new(3)
	poly.block(Vector3(0.64, 0.54, 0.64), Vector3(0, 0.29, 0), dark)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var tone := wood.darkened(poly.rng.randf() * 0.16)
			poly.block(Vector3(0.7, 0.16, 0.04), Vector3(0, 0.12 + k * 0.18, side * 0.33), tone)
			poly.block(Vector3(0.04, 0.16, 0.7), Vector3(side * 0.33, 0.12 + k * 0.18, 0), tone.darkened(0.06))
		poly.block(Vector3(0.09, 0.62, 0.73), Vector3(side * 0.22, 0.3, 0), dark)
	for k in 4:
		poly.block(Vector3(0.7, 0.04, 0.16), Vector3(0, 0.58, -0.265 + k * 0.177), wood.darkened(poly.rng.randf() * 0.12))
	poly.block(Vector3(0.14, 0.1, 0.03), Vector3(0, 0.42, 0.365), Color(0.7, 0.55, 0.28))
	return _on_root(poly)


func _on_root(poly: LowPoly) -> Node3D:
	var root := Node3D.new()
	poly.commit(root)
	return root


func _make_net() -> Node3D:
	var root := Node3D.new()
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color(0.85, 0.75, 0.4)
	var knot := StandardMaterial3D.new()
	knot.albedo_color = Color(0.25, 0.65, 0.55)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	sphere.radial_segments = 10
	sphere.rings = 5
	ball.mesh = sphere
	ball.material_override = knot
	root.add_child(ball)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.46
	torus.rings = 10
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = rope
	root.add_child(ring)
	return root


## Bärenfalle: runde Platte mit aufgeklappten Bügeln, die Zähne in Warnfarbe.
func _make_mine() -> Node3D:
	var iron := Color(0.26, 0.27, 0.32)
	var poly := LowPoly.new(4)
	poly.cone(0.66, 0.6, 0.07, Vector3.ZERO, iron.darkened(0.3), 14)
	poly.cone(0.24, 0.2, 0.05, Vector3(0, 0.07, 0), Color(0.85, 0.62, 0.27), 10)
	for i in 14:
		var a := TAU * i / 14.0
		var out := Vector3(sin(a), 0, cos(a))
		poly.block(Vector3(0.27, 0.09, 0.09), out * 0.56 + Vector3(0, 0.12, 0), iron.lightened(0.12), Vector3(0, a, 0))
		if i % 7 != 0:
			poly.cone(0.075, 0.0, 0.3, out * 0.55 + Vector3(0, 0.14, 0), Color(0.95, 0.27, 0.12), 5, Vector3(cos(a) * -0.25, 0, sin(a) * 0.25))
	for side: float in [-1.0, 1.0]: # Federn an den Gelenken
		poly.block(Vector3(0.12, 0.14, 0.3), Vector3(0, 0.1, side * 0.68), iron.lightened(0.3))
	return _on_root(poly)


## Drei Sterne, die über dem festsitzenden Jäger kreisen.
func _make_stars() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.3)
	for i in 3:
		var star := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.22, 0.22, 0.22)
		star.mesh = mesh
		star.material_override = mat
		star.position = Vector3(cos(TAU * i / 3.0) * 0.55, 0.0, sin(TAU * i / 3.0) * 0.55)
		root.add_child(star)
	return root


# --- Flug der Weggeschlagenen -----------------------------------------------------------

## Startet den Flug (nur Optik, auf jedem Rechner dieselbe Bahn).
func _launch(victim: int, from: Vector3, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	if NetworkManager.is_dedicated_server():
		return # der Server zeigt nichts an
	var holder := Node3D.new()
	var pivot := Node3D.new()
	pivot.position = Vector3(0, -BODY_CENTER, 0) # dreht sich um die Körpermitte
	holder.add_child(pivot)
	var character: Character = CharacterScene.instantiate()
	pivot.add_child(character)
	character.setup_for_player(victim)
	character.anim = "fall"
	_world.add_child(holder)
	DeathAnimation.flash_red(character, true, 1.2)
	holder.global_position = from + Vector3(0, BODY_CENTER, 0)
	var trail := _make_trail()
	_world.add_child(trail)
	trail.global_position = holder.global_position
	trail.emitting = true
	var flight := {
		"holder": holder, "character": character, "trail": trail, "vel": flat * FLY_H + Vector3(0, FLY_V, 0),
		"axis": Vector3(flat.z, 0.0, -flat.x), "landed": false, "time": 0.0, "victim": victim,
		"glass": false, # schon durch die Scheibe
	}
	_flights.append(flight)
	if victim == local_id() and _camera:
		_camera.target = holder
		_flight_view_until = Time.get_ticks_msec() + 4500


func _update_flights(delta: float) -> void:
	for flight in _flights.duplicate():
		var holder: Node3D = flight["holder"]
		if not is_instance_valid(holder):
			_flights.erase(flight)
			continue
		flight["time"] += delta
		if not flight["landed"]:
			var vel: Vector3 = flight["vel"]
			vel.y -= FLY_G * delta
			flight["vel"] = vel
			holder.global_position += vel * delta
			if not flight["glass"] and Bahnhof.outside(holder.global_position):
				flight["glass"] = true
				_hall.shatter(holder.global_position)
			holder.rotate(flight["axis"], 14.0 * delta)
			(flight["trail"] as Node3D).global_position = holder.global_position
			var ground := Map.ground_height(holder.global_position)
			if holder.global_position.y - BODY_CENTER <= ground and vel.y < 0.0:
				flight["landed"] = true
				flight["land_time"] = flight["time"]
				holder.global_position.y = ground + BODY_CENTER
				holder.rotation = Vector3(0, atan2(-vel.x, -vel.z), 0)
				(flight["character"] as Character).anim = "crawl"
				(flight["trail"] as CPUParticles3D).emitting = false
				Sfx.play_at("landung", holder.global_position, 0.0, 30.0)
				_fx.dust(holder.global_position - Vector3(0, BODY_CENTER, 0), 1.6)
		elif flight["time"] - float(flight["land_time"]) > 2.5:
			(flight["trail"] as Node3D).queue_free()
			holder.queue_free()
			_flights.erase(flight)


## Leuchtspur hinter dem Schläger und den Weggeschlagenen (Weltkoordinaten: bleibt stehen).
func _make_trail() -> CPUParticles3D:
	var trail := CPUParticles3D.new()
	trail.amount = 60
	trail.lifetime = 0.7
	trail.local_coords = false
	trail.emitting = false
	trail.direction = Vector3.UP
	trail.spread = 180.0
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.6
	trail.gravity = Vector3.ZERO
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.0))
	trail.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 0.85, 0.95), Color(1, 0.75, 0.25, 0.6), Color(1, 0.4, 0.1, 0.0)])
	trail.color_ramp = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.28
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.0, 2.0, 2.0)
	mesh.material = mat
	trail.mesh = mesh
	return trail


# --- Schläger ------------------------------------------------------------------------

## Baseballschläger: Griff am Ursprung, Schlagfläche in +Y.
func _make_bat() -> Node3D:
	var wood := Color(0.85, 0.64, 0.36)
	var dark := Color(0.27, 0.16, 0.11)
	var poly := LowPoly.new(6)
	poly.cone(0.05, 0.045, 0.04, Vector3(0, -0.03, 0), dark, 10)
	poly.cone(0.034, 0.03, 0.24, Vector3.ZERO, dark, 10)
	for i in 4:
		poly.cone(0.037, 0.037, 0.018, Vector3(0, 0.03 + i * 0.05, 0), dark.lightened(0.2), 10)
	poly.cone(0.03, 0.055, 0.32, Vector3(0, 0.24, 0), wood, 10)
	poly.cone(0.055, 0.082, 0.24, Vector3(0, 0.56, 0), wood.lightened(0.05), 10)
	poly.cone(0.082, 0.078, 0.14, Vector3(0, 0.8, 0), wood, 10)
	poly.cone(0.078, 0.04, 0.035, Vector3(0, 0.94, 0), wood.darkened(0.12), 10)
	for y: float in [0.6, 0.66]:
		poly.cone(0.078, 0.079, 0.025, Vector3(0, y + 0.02, 0), Color(0.75, 0.16, 0.12), 10)
	return _on_root(poly)


func _attach_bat(avatar: PlayerAvatar) -> void:
	var arm: Node3D = avatar.character.get_node("Model/ArmR")
	_bat_pivot = Node3D.new()
	_bat_pivot.position = Vector3(0, -0.55, 0)
	arm.add_child(_bat_pivot)
	# Ruhelage: der Schläger liegt schräg nach hinten über der Schulter
	_bat_held.rotation = Vector3(-PI / 2.0 + 1.15, 0.0, 0.0)
	_bat_pivot.add_child(_bat_held)
	_bat_held.visible = true


func _bat_on_client() -> bool:
	return _bat_flying != null and _bat_flying.visible


func _update_bat(delta: float) -> void:
	if _bat_flying == null or not _bat_flying.visible:
		return
	_bat_flying.global_position = _bat_flying.global_position.lerp(_bat_target, 1.0 - exp(-30.0 * delta))
	_bat_spin += 20.0 * delta
	_bat_flying.rotation = Vector3(PI / 2.0, _bat_spin, 0.0)
	_bat_trail.global_position = _bat_flying.global_position


# --- Lokal: Eingabe, Figur, Kamera ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _game_over or not _running:
		return
	var own := _avatars.local_avatar
	if own == null or own.bot or GameManager.local_menu_open:
		return
	if _hunter != local_id():
		if event.is_action_pressed(&"jump") and not event.is_echo() and not _alive.has(local_id()):
			_try_say()
		elif event.is_action_pressed(&"dash") and not event.is_echo():
			_try_boost()
		elif event.is_action_pressed(&"primary") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_try_use_trap()
		return
	if event.is_echo():
		return
	if event.is_action_pressed(&"drum"):
		_try_drum()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed(&"primary"):
			_try_swing()
		elif event.is_action_pressed(&"aim"):
			_try_throw()


func _local_yaw() -> float:
	var own := _avatars.local_avatar
	if own == null:
		return 0.0
	return _camera.yaw if _camera else own.facing


## yaw: Blickrichtung des Schlags (ohne Angabe die der Kamera)
func _try_swing(yaw := NAN) -> void:
	if _grace_left > 0.0 or _cd_swing > 0.0 or _bat_on_client() or _stunned():
		return
	_cd_swing = SWING_COOLDOWN
	_swing_lock = SWING_LOCK
	_play_swing_animation()
	rpc_server(&"_rpc_swing", _local_yaw() if is_nan(yaw) else yaw)


func _try_drum() -> void:
	if _grace_left > 0.0 or _cd_drum > 0.0 or _stunned():
		return
	_cd_drum = DRUM_COOLDOWN
	rpc_server(&"_rpc_drum")


func _try_throw() -> void:
	if _grace_left > 0.0 or _cd_throw > 0.0 or _cd_swing > 0.0 or _bat_on_client() or _stunned():
		return
	_cd_throw = 0.6 # bis der Server den Wurf bestätigt
	rpc_server(&"_rpc_throw", _local_yaw())


## Gejagte: Boost (Taste „Sprinten / Dash“). Die Abklingzeit läuft sofort, der Server gibt ihn frei.
func _try_boost() -> void:
	var id := local_id()
	if _cd_boost > 0.0 or not _alive.has(id):
		return
	_cd_boost = BOOST_COOLDOWN
	rpc_server(&"_rpc_boost")


## Gejagte: die getragene Falle benutzen (Blickrichtung der Kamera, bei Bots die gegebene).
func _try_use_trap(yaw := NAN) -> void:
	if not _carry.has(local_id()) or not _alive.has(local_id()):
		return
	rpc_server(&"_rpc_use_trap", _local_yaw() if is_nan(yaw) else yaw)


func _set_local_controls() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	own.controls_enabled = _running and not _game_over and (_alive.has(own.player_id) or own.player_id == _hunter) \
			and not (own.player_id == _hunter and _grace_left > 0.0)


func _update_local() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	if _camera:
		own.camera_yaw = _camera.yaw
	if not _running or _game_over:
		return
	var id := own.player_id
	if id == _hunter:
		own.controls_enabled = _grace_left <= 0.0 and not _stunned()
		own.speed_factor = _hunter_speed() * (SWING_LOCK_SPEED if _swing_lock > 0.0 else 1.0)
		if own.bot:
			_bot_hunter_actions(own)
	elif _alive.has(id):
		own.controls_enabled = true
		own.speed_factor = (DRUM_SLOW if _elapsed < _slow_until else 1.0) * (BOOST_FACTOR if _boosting(id) else 1.0)
		if own.bot:
			_bot_runner_actions(own)
	else:
		own.controls_enabled = false


## Der Jäger leuchtet rot, wer von der Trommel getroffen ist, orange.
func _update_glow() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for id: int in _avatars.avatars:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		if id == _hunter and _running and _stunned():
			avatar.character.set_glow(Color(0.3, 0.6, 1.0), 0.5 + 0.3 * sin(t * 10.0))
			_glowing_ids[id] = true
		elif id == _hunter and _running:
			avatar.character.set_glow(Color(1.0, 0.15, 0.1), 0.35 + 0.25 * sin(t * 6.0))
			_glowing_ids[id] = true
		elif _alive.has(id) and _train_safe(id) and not _game_over:
			avatar.character.set_glow(Color(0.9, 0.95, 1.0), 0.6)
			_glowing_ids[id] = true
		elif _alive.has(id) and _boosting(id) and not _game_over:
			avatar.character.set_glow(Color(0.5, 1.0, 0.8), 0.5)
			_glowing_ids[id] = true
		elif _alive.has(id) and _elapsed < _slow_until and not _game_over:
			avatar.character.set_glow(Color(1.0, 0.6, 0.1), 0.5 + 0.3 * sin(t * 12.0))
			_glowing_ids[id] = true
		elif _glowing_ids.has(id):
			avatar.character.set_glow(Color.BLACK, 0.0)
			_glowing_ids.erase(id)
		if id == _hunter and not NetworkManager.is_dedicated_server():
			var pulse := Color(0.05, 0.13, 0.25) if _stunned() else Color(0.3, 0.05, 0.02) * (0.6 + 0.4 * sin(t * 6.0))
			TungLook.sway(avatar.character, t, 1.0 if avatar.character.anim in ["run", "sprint"] else 0.0, _beat, pulse if _running else Color.BLACK)
	_update_stars()


func _update_stars() -> void:
	if _stars == null or not is_instance_valid(_stars):
		return
	_stars.visible = _stunned() and not _game_over
	_stars.rotate_y(0.12)


func _spectate_list() -> Array[int]:
	var list: Array[int] = _alive.duplicate()
	if _hunter >= 0 and _avatars.get_avatar(_hunter):
		list.append(_hunter)
	return list


func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own and (own.player_id == _hunter or _alive.has(own.player_id)):
		if _camera.target != own:
			_camera.target = own
		return
	if _finale.is_shown():
		return # das Schlussbild hat seine eigene Kamera
	if Time.get_ticks_msec() < _flight_view_until:
		return # erst dem eigenen Flug nachschauen, dann anderen zuschauen
	var list := _spectate_list()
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
	var dir := _bot_plan(own, pos)
	return _bot_mind_train(own, pos, dir) if _zug.is_coming() else dir


## Zug angekündigt oder unterwegs: vom Gleis zur Seite treten und nicht wieder hinein. Hinaufspringen sollen Bots dafür
## nicht: Der Jäger-Bot bleibt sonst gern im Gleisbett, das machte ihn alle 25 s stärker (gemessen, Task 2832).
func _bot_mind_train(own: PlayerAvatar, pos: Vector3, dir: Vector2) -> Vector2:
	var near := Map.TRACK_Z - TungZug.HIT_Z - 0.3 # davor, bis zur Bahnsteigkante, ist es sicher ...
	var far := Map.TRACK_Z + TungZug.HIT_Z + 0.3 # ... und dahinter bis zur Mauer auch
	if pos.z >= far:
		return Vector2(dir.x, maxf(0.0, dir.y))
	if pos.z <= near:
		if pos.z > Map.HALF_Z - 1.2 and dir.y > 0.0: # an der Kante entlang statt hinunter
			return Vector2(signf(dir.x) if absf(dir.x) > 0.05 else -signf(pos.x), 0.0)
		return dir
	var back := pos.z > Map.TRACK_Z
	var hunter := _avatars.get_avatar(_hunter)
	if own.player_id != _hunter and hunter and hunter.global_position.distance_to(pos) < 7.0:
		back = hunter.global_position.z < pos.z # weg vom Jäger
	return Vector2.DOWN if back else Vector2.UP # +z zur Mauer, -z zum Bahnsteig


func _bot_plan(own: PlayerAvatar, pos: Vector3) -> Vector2:
	if own.player_id == _hunter:
		var goal := _hunter_goal(own, pos)
		return Vector2(goal.x - pos.x, goal.z - pos.z).normalized()
	var hunter := _avatars.get_avatar(_hunter)
	if hunter == null:
		return Vector2.ZERO
	var away := Vector2(pos.x - hunter.global_position.x, pos.z - hunter.global_position.z)
	var dir := away.normalized()
	# Ohne Falle und mit Abstand zum Jäger: zur nächsten Kiste auf dem Bahnsteig laufen
	if not _carry.has(own.player_id) and (away.length() > 12.0 or _stunned()):
		var crate := _bot_nearest_crate(pos)
		if crate != Vector3.INF:
			return Vector2(crate.x - pos.x, crate.z - pos.z).normalized()
	# Nicht in die Wand laufen: zur Mitte hin abknicken
	var to_center := Vector2(-pos.x, -pos.z)
	if absf(pos.x) > Map.WALL_X - 6.0 or absf(pos.z) > Map.TRACK_Z + 2.0:
		dir = (dir + to_center.normalized() * 1.4).normalized()
	elif away.length() < 7.0:
		# Seitlich ausweichen statt nur geradeaus: Säulen zwischen sich und den Jäger bringen
		dir = (dir + dir.orthogonal() * 0.6 * (1.0 if int(own.player_id) % 2 == 0 else -1.0)).normalized()
	return dir


## Nächste volle Kiste auf dem Bahnsteig (Gleisbett-Kisten lassen Bots aus); sonst Vector3.INF.
func _bot_nearest_crate(pos: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for index in _crate_active.size():
		var crate: Vector3 = Map.CRATE_SPOTS[_crate_spots[index]]
		if not _crate_active[index] or crate.y < -0.1:
			continue
		var d := Vector2(crate.x - pos.x, crate.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = crate
	return best


## Gejagte Bots: Falle benutzen, wenn der Jäger passt, und bei Gefahr den Boost zünden.
func _bot_runner_actions(own: PlayerAvatar) -> void:
	var hunter := _avatars.get_avatar(_hunter)
	if hunter == null:
		return
	var offset := hunter.global_position - own.global_position
	var dist := Vector2(offset.x, offset.z).length()
	if dist < 5.5 and _cd_boost <= 0.0:
		_try_boost()
	var kind: int = _carry.get(own.player_id, -1)
	if kind == Trap.NET and dist > 3.0 and dist < NET_RANGE - 2.0 and _free_line(own.global_position, hunter.global_position):
		_try_use_trap(atan2(-offset.x, -offset.z))
	elif kind == Trap.MINE and dist > 3.5 and dist < 12.0 and not _stunned():
		_try_use_trap(0.0)


## Freie Linie (nur Level: Säulen, Wände) von Brust zu Brust?
func _free_line(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.1, to + Vector3.UP * 1.1, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Wohin läuft der Jäger-Bot? Zum nächsten Gejagten mit freier Sicht; sonst zur letzten
## gesehenen Stelle, danach zu zufälligen Punkten der Bahn (Suche).
func _hunter_goal(own: PlayerAvatar, pos: Vector3) -> Vector3:
	var seen := _nearest_runner(pos, true)
	if seen:
		_bot_last_seen = seen.global_position
		_bot_has_goal = true
		return seen.global_position
	if not _bot_has_goal or Vector2(_bot_last_seen.x - pos.x, _bot_last_seen.z - pos.z).length() < 2.0:
		_bot_last_seen = Vector3(randf_range(-Map.WALL_X + 6.0, Map.WALL_X - 6.0), pos.y,
				randf_range(-Map.TRACK_Z, Map.TRACK_Z))
		_bot_has_goal = true
	return _bot_last_seen


## visible_only: nur Gejagte, die der Jäger (Level-Raycast) sehen kann.
func _nearest_runner(pos: Vector3, visible_only := false) -> PlayerAvatar:
	var best: PlayerAvatar = null
	var best_d := INF
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and visible_only and not _free_line(pos, avatar.global_position):
			continue
		if avatar and avatar.global_position.distance_to(pos) < best_d:
			best_d = avatar.global_position.distance_to(pos)
			best = avatar
	return best


func _bot_hunter_actions(own: PlayerAvatar) -> void:
	var target := _nearest_runner(own.global_position, true)
	if target == null:
		_bot_saw = false
		return
	if not _bot_saw: # gerade erst gesehen: kurze Reaktionszeit je nach Bot-Stärke
		_bot_saw = true
		_bot_act_timer = BotLevel.reaction(0.25)
	_bot_act_timer -= get_process_delta_time()
	if _bot_act_timer > 0.0:
		return
	var offset := target.global_position - own.global_position
	var yaw := atan2(-offset.x, -offset.z) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.04)
	var dist := Vector2(offset.x, offset.z).length()
	if _camera:
		_camera.yaw = yaw
	own.facing = yaw
	if dist < SWING_RANGE - 0.5:
		_try_swing(yaw)
	elif dist > 6.0 and dist < 16.0 and _cd_throw <= 0.0:
		_cd_throw = 0.6
		rpc_server(&"_rpc_throw", yaw)
	elif dist < 14.0 and _cd_drum <= 0.0:
		_try_drum()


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
		_clock.set_time(_time_left)
		_clock.set_caption(tr("Sahur wacht auf … %d") % ceili(_grace_left) if _grace_left > 0.0 and _hunter >= 0
				else Loc.n("%d Gejagter übrig", "%d Gejagte übrig", _alive.size()) % _alive.size())
		_show_heads()
	var own_id := local_id()
	_naehe.update(_hunter_distance(), delta)
	_update_skills(own_id)
	if _game_over:
		_perk.write("")
		_hint.write("")
		return
	if own_id == _hunter:
		_perk.write(tr("Festgesetzt: noch %d s") % ceili(_stun_until - _elapsed) if _stunned() else "")
		_hint.write("Triff die Gejagten mit dem Schläger – wer getroffen wird, fliegt davon" if _elapsed < 12.0 else "")
	elif _avatars.local_avatar and not _alive.has(own_id):
		_perk.write("")
		_hint.write(Keybinds.fill(tr("{spectate_prev}/{spectate_next}: anderen zuschauen")))
	else:
		_perk.write("Verlangsamt!" if _elapsed < _slow_until else "")
		_hint.write(Keybinds.fill(tr("{move} laufen · {jump} springen (aufs Gleis und zurück) · Weg vom Jäger! Such versteckte Kisten: Fallen bremsen ihn.")) if _elapsed < 12.0 and not _new_here else "")


## Kopfreihe oben: erst der Jäger, mit Abstand die Gejagten.
func _show_heads() -> void:
	var list: Array = []
	for id in players:
		var hunting := id == _hunter
		list.append({ "id": id, "color": Color(0.72, 0.5, 0.25) if hunting else NetworkManager.get_player_color(id), "own": id == local_id(),
				"team": -2 if hunting else -1, "out": _hunter >= 0 and not hunting and not _alive.has(id) })
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["team"] < b["team"] if a["team"] != b["team"] else a["id"] < b["id"])
	_heads.set_heads(list)


## Ringe unten: für den Jäger, für Gejagte, sonst keine.
func _update_skills(own_id: int) -> void:
	if _game_over or not _running:
		_skills.show_none()
	elif own_id == _hunter:
		_skills.show_hunter(Vector2(_cd_swing, SWING_COOLDOWN), Vector2(_cd_drum, DRUM_COOLDOWN),
				Vector2(_cd_throw, THROW_COOLDOWN), _grace_left <= 0.0 and not _stunned(), _bat_on_client())
	elif _alive.has(own_id):
		_skills.show_runner(Vector2(_cd_boost, BOOST_COOLDOWN), _carry.get(own_id, TungHud.NO_TRAP))
	elif _avatars.local_avatar and players.has(own_id) and _hunter >= 0:
		_skills.show_ghost(Vector2(_cd_say, SAY_COOLDOWN), _may_say(own_id))
	else:
		_skills.show_none()


## Meter bis zum Jäger, solange man selbst gejagt wird; sonst INF.
func _hunter_distance() -> float:
	var own := _avatars.local_avatar
	var hunter := _avatars.get_avatar(_hunter) if _hunter >= 0 else null
	if own == null or hunter == null or not _running or _game_over or not _alive.has(own.player_id):
		return INF
	return own.global_position.distance_to(hunter.global_position)


func _build_hud() -> void:
	_naehe = TungNaehe.new()
	_hud.add_child(_naehe) # zuerst: hinter allen Texten
	var layer := HudKit.make(self)
	_skills = TungHud.new()
	layer.add(_skills, HudKit.BOTTOM, Vector2(0, 4))
	_clock = HudKit.Clock.new(" ")
	_clock.size.x = 178.0
	layer.add(_clock, HudKit.TOP)
	_heads = HudKit.Heads.new()
	_heads.head = 30.0
	_heads.max_width = 460.0
	layer.add(_heads, HudKit.TOP, Vector2(0, 78))
	_perk = TungHud.Plate.new(24, Color(1, 0.9, 0.6), Color(1.0, 0.6, 0.22, 0.9))
	layer.add(_perk, HudKit.BOTTOM, Vector2(0, -172)) # über den Ringen
	_hint = TungHud.Plate.new(17, PartyTheme.SOFT)
	layer.add(_hint, HudKit.BOTTOM, Vector2(0, -128))
	_perk_label = _perk.label
	_hint_label = _hint.label
	_center_label = Label.new()
	PartyTheme.make_title(_center_label, 38, Color(1, 0.85, 0.4))
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-330, -146) # unter „Du schaust zu“, links neben den Meldungen
	_center_label.custom_minimum_size = Vector2(660, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-300, 96)
	_feed.custom_minimum_size = Vector2(286, 0)
	_feed.add_theme_constant_override("separation", 5)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	# Blitz über das ganze Bild, wenn die Trommel schlägt
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.7, 0.2, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_flash)


func _add_feed(text: String, color := Color(1, 0.85, 0.6)) -> void:
	if _feed == null:
		return
	var plate := TungHud.Plate.new(16, color)
	plate.write(text)
	plate.size_flags_horizontal = Control.SIZE_SHRINK_END
	if plate.label.get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 256.0:
		plate.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		plate.label.custom_minimum_size.x = 256.0
	_feed.add_child(plate)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).free()
	var tween := plate.create_tween()
	tween.tween_interval(5.0)
	tween.tween_property(plate, "modulate:a", 0.0, 1.0)
	tween.tween_callback(plate.queue_free)
