extends Minigame
## Battle Royale: Absprung aus dem Flugzeug über einer Insel, Landung mit dem
## Fallschirm, schrumpfende Zone, Wertung nach Überlebensreihenfolge.
##
## Server: Uhr, Zone, Schaden, Ausscheiden, Wertung und Flugphase jedes Spielers. Die Bewegung
##         ist wie überall client-autoritativ, aber jede Meldung wird geprüft (_check_report).
## Clients: steuern ihre Figur; in der Luft rechnet _air_tick statt PlayerAvatar.
##
## Aufgeteilt in: br_combat.gd (Waffen, Inventar, Heilung, Schild), br_inventory.gd (Fenster),
## br_icons.gd (Vorschaubilder), br_loot.gd (Kisten, Beute),
## br_fighter.gd (Inventar und Feuerrate eines Spielers), br_revive.gd (am Boden, Wiederbeleben),
## br_rules.gd (alle Werte). Aussehen: br_scenery.gd (Insel, dazu br_map.gd), br_models.gd (Waffen, Kisten), br_effects.gd
## (Schüsse), br_metro.gd (U-Bahn, dazu br_metro_line.gd und br_metro_view.gd), br_plane.gd, br_status.gd, br_minimap.gd. Führung für Neulinge: br_guide.gd.
##
## Teams (2er oder 3er, siehe info.tres): _unit_of/_alive_units/same_unit. Wer am Boden liegt
## (br_revive.gd), zählt weiter zu _alive und behält seine Phase (auch am Fallschirm kann es einen
## treffen). _flush_deaths ist die einzige Stelle, an der jemand umfällt oder ausscheidet.

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrMapBig := preload("res://minigames/battle_royale/br_map_big.gd")
const BrBotPath := preload("res://minigames/battle_royale/br_bot_path.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const BrZone := preload("res://minigames/battle_royale/br_zone.gd")
const BrPlane := preload("res://minigames/battle_royale/br_plane.gd")
const BrMinimap := preload("res://minigames/battle_royale/br_minimap.gd")
const BrAvatarSync := preload("res://minigames/battle_royale/br_avatar_sync.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const BrCombat := preload("res://minigames/battle_royale/br_combat.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrRevive := preload("res://minigames/battle_royale/br_revive.gd")
const Teams := preload("res://core/teams.gd")
const BrModels := preload("res://minigames/battle_royale/br_models.gd")
const BrGuide := preload("res://minigames/battle_royale/br_guide.gd")
const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const BrMetroView := preload("res://minigames/battle_royale/br_metro_view.gd")
const BrStatus := preload("res://minigames/battle_royale/br_status.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const StormShader := preload("res://minigames/battle_royale/br_storm.gdshader")
const CmdLine := preload("res://core/cmdline.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")

## Spätestens dann ist Schluss; wer noch lebt, teilt sich den besten Platz.
const TIME_LIMIT := 360.0
## Ab so vielen Spielern ist die Insel doppelt so lang und breit (Joshs Wunsch). Es zählt, wer die Runde beginnt, auch Bots: wie bei
## Punkten, Teams und Mindestspielerzahl. Zuschauer zählen nicht, und wer mittendrin geht, ändert nichts mehr.
const BIG_FROM := 4
const BIG_TIME_LIMIT := 435.0
const END_DELAY := 2.5
## Danach das Schlussbild mit dem Sieger, erst dann die Ergebnistafel.
const FINALE_TIME := 4.5
const MAX_HEALTH := BrCombat.Rules.MAX_HEALTH

# --- Flug ---
const FLIGHT_HEIGHT := 120.0
const FLIGHT_TIME := 20.0
const BIG_FLIGHT_TIME := 30.0 # doppelter Weg, aber nur ein Drittel schneller: Man braucht Zeit zum Aussuchen
## Vorher springt niemand (Überblick verschaffen).
const JUMP_FROM := 1.0
## Die Route endet so weit vor der Kartenkante und führt höchstens um diesen Anteil der halben Kante an der Mitte vorbei.
const ROUTE_INSET := 16.0
const ROUTE_ASIDE := 35.0 / 128.0
const FALL_SPEED := 21.0 # freier Fall, 25 % langsamer als früher (28)
const FALL_STEER := 12.0
const CHUTE_HEIGHT := 30.0
const CHUTE_SPEED := 2.45 # am Schirm: 75 % schneller als zuvor (1,4), rund 12 s Gleiten
const CHUTE_STEER := 8.0
## Wer so lange nach dem Absprung nicht gelandet ist, wird auf den Boden gesetzt (so lange
## hält auch höchstens der Schutz in der Luft). Über dem Schneeberg abgesprungen dauert es gut 22 s.
const MAX_AIR_TIME := 30.0
## Breite der Erklärungen (GameHelp) neben der kleinen und der großen Karte
const NOTE_WIDE := 640.0
const NOTE_NARROW := 370.0
const CENTER_SIZE := 46 # Schrift der großen Meldung in der Mitte

# --- Prüfung der Meldungen (m/s; etwas großzügiger als die echten Werte) ---
const MAX_RUN := 7.9
## Mutation „Turbo“: doppeltes Lauftempo am Boden (Fall und Fallschirm bleiben gleich).
const TURBO := "turbo"
const TURBO_FACTOR := 2.0
const MAX_RISE := 10.0
const MAX_DROP := 50.0
const MAX_AIR_SIDE := 15.0
## So viele Sekunden Bewegung dürfen sich bei schlechter Leitung ansammeln.
const GUARD_WINDOW := 1.5
const ANIMS: Array[String] = ["idle", "run", "jump", "fall", "sit", "cheer", "crouch", "crouch_walk", "aim", "draw_ready", "crawl"]

enum State { WAITING, RUNNING, DONE }
enum Phase { PLANE, FALL, CHUTE, GROUND, OUT }
enum Cause { ZONE, PLAYER, LEFT, TRAIN }

@onready var _avatars: BrAvatarSync = $Avatars
@onready var _map_root: Node3D = $Map
@onready var _loot: BrLoot = $Loot
@onready var _combat: BrCombat = $Combat
@onready var _revive: BrRevive = $Revive
@onready var _hud: Control = %Hud

var _map := BrMap.new()
static var big_from := BIG_FROM # Tests der kleinen Insel setzen es vor der Runde hoch
var _time_limit := TIME_LIMIT
var _flight_time := FLIGHT_TIME
var _zone := BrZone.new()
var _metro := BrMetro.new()
var _metro_view: BrMetroView # nur mit Bild
var _state := State.WAITING
## Sekunden seit Spielbeginn (Server; Clients gleichen sich an)
var _clock := 0.0
var _alive: Array[int] = []
var _phase: Dictionary = {}  # Peer-ID -> Phase
var _health: Dictionary = {} # Peer-ID -> Lebenspunkte (Server + Anzeige)
var _shield: Dictionary = {} # Peer-ID -> Schild (Server + Anzeige)
var _kills: Dictionary = {}  # Peer-ID -> Abschüsse
var _route_from := Vector3.ZERO
var _route_to := Vector3.ZERO

# Nur Server
var _died: Dictionary = {}     # in diesem Schritt gestorben: Peer-ID -> [Cause, Täter]
var _out_order: Dictionary = {} # Peer-ID -> laufende Nummer des Ausscheidens
var _out_count := 0
var _end_left := -1.0
var _tick_timer := 0.0
var _known_circles := 0
var _air_time: Dictionary = {}
var _guard: Dictionary = {}    # Peer-ID -> Zustand der Bewegungsprüfung
var _last_correct: Dictionary = {}
var _last_log: Dictionary = {}

# Lokal
var _plane: Node3D
var _camera: ThirdPersonCamera
var _own_air := false   # eigene Figur fällt/schwebt
var _own_chute := false
var _chutes: Dictionary = {}
var _spectate_index := 0
var _wind: AudioStreamPlayer
var _zone_wall: MeshInstance3D
var _zone_mat: ShaderMaterial
var _zone_tint: ColorRect
var _fx: Fx
var _help: GameHelp
var _guide: BrGuide # nur beim Spieler selbst
var _finale: Finale
var _next_shown := 0.0 # der nächste Kreis auf dem Boden blendet weich ein
var _minimap: BrMinimap
var _map_note: Label  # welche Taste die Karte groß oder klein macht
var _map_choice := -1 # selbst gewählt: 1 groß, 0 klein; -1 = in der Luft groß, am Boden klein
var _map_landed := false
var _status: BrStatus
var _center_label: Label
var _hint_label: Label
var _feed: VBoxContainer

# Nur Testbots
var _bot_jump_at := 0.0
var _bot_goal := Vector2.ZERO
var _bot_check := 0.0
var _bot_last := Vector3.ZERO
var _bot_dodge := 0.0
var _bot_dodge_dir := Vector2.ZERO
var _bot_path: BrBotPath # nur auf der großen Insel

# U-Bahn, nur Anzeige
var _winners_up := 0 # so viele Sieger stehen fürs Schlussbild schon am Eingang
var _first_person := false
var _viewed_ride := -1 # Wagen, in dem die gezeigte Figur mitfährt
var _hidden: PlayerAvatar # in der Ich-Sicht ausgeblendete Figur


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	var visual := not NetworkManager.is_dedicated_server()
	if p_players.size() >= big_from:
		_map = BrMapBig.new()
		_zone.use_big(_map.center)
		_time_limit = BIG_TIME_LIMIT
		_flight_time = BIG_FLIGHT_TIME
	_map.build(_map_root, visual)
	NetworkManager.log_info("Battle Royale: Karte in %d ms, Prüfsumme %d, %d Formen, %d Meshes, %d Dreiecke" % [
			_map.stats["ms"], _map.checksum(), _map.stats["shapes"], _map.stats["meshes"], _map.stats["triangles"]])
	_metro.name = "Metro"
	add_child(_metro)
	_metro.setup(_map)
	_choose_route()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(_seat_position(id, 0.0))
		facings.append(_route_yaw())
		_phase[id] = Phase.PLANE
		_health[id] = MAX_HEALTH
		_shield[id] = 0.0
	_avatars.check = _check_report
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren beim Spieler vorhersagen (Standard Hybrid); Schüsse zählen dort, wo der Schütze sie sieht
	_avatars.use_remote_motion("battle_royale")
	_avatars.use_rewind("battle_royale")
	_avatars.ride_metro(_metro)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		avatar.set_physics_process(false) # im Flugzeug: siehe _place_passengers
		avatar.can_crouch = true
		avatar.step_sound = "schritt_dumpf"
		avatar.step_volume_db = -6.0
		# Namen nur über Teamkollegen (bei Gegnern verrieten sie jedes Versteck)
		avatar.character.set_name_visible(is_team_mode() and id != local_id()
				and get_team_of(id) == get_team_of(local_id()))
	_loot.setup(self, _map)
	_revive.setup(self, _loot, _avatars, _combat)
	_combat.setup(self, _loot, _avatars)
	_finale = Finale.make(self)
	_finale.figure_of = _finale_figure
	_help = GameHelp.make(self, "battle_royale")
	if not visual:
		return
	_combat.pad_play = PadPlay.make(self)
	_plane = BrPlane.new()
	add_child(_plane)
	_plane.build()
	_plane.rotation.y = _route_yaw()
	_warm_up()
	for id in p_players:
		_chutes[id] = _make_chute(id)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
		# Ein Team springt zusammen
		var rng := RandomNumberGenerator.new()
		rng.seed = GameManager.round_seed + 1000 + _unit_of(own.player_id)
		_bot_jump_at = rng.randf_range(JUMP_FROM + 0.2, _flight_time + 2.0)
		_bot_goal = _map.center + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (_map.half - 18.0)
	_camera = ThirdPersonCamera.new()
	_camera.distance = 24.0
	_camera.pitch = -0.35
	_camera.yaw = _route_yaw() + 0.5
	add_child(_camera)
	_camera.camera.far = 900.0 if not _map.is_big() else 1300.0
	_camera.target = _plane
	_wind = Sfx.loop("wind", self)
	_build_zone_wall()
	_metro_view = BrMetroView.new()
	add_child(_metro_view)
	_metro_view.setup(_metro, _map_root, _map)
	var probe := _metro_view.sample()
	probe.scale = Vector3.ONE * 0.002
	probe.position = Vector3(0.1, 1.0, 0)
	_plane.add_child(probe)
	_combat.setup_view(_hud, _camera)
	_build_hud()
	_fx = Fx.of(self)
	_help.step_bottom = 184.0 # über der Leiste mit den Waffen
	_help.intro_center = 0.22
	_help.goal_width = 380.0 # rechts steht die große Karte
	_help.note_width = NOTE_WIDE
	_help.note_top = 0.14 # unter der Statuszeile, über den großen Meldungen
	if own and not CmdLine.has_flag("bot"):
		_guide = BrGuide.new(self, _help)
	_place_passengers()
	_camera.snap_to_target()


func start() -> void:
	_state = State.RUNNING
	if not NetworkManager.is_dedicated_server():
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_loot.request_snapshot()
		if is_participant():
			var team := get_team_of(local_id()) if is_team_mode() else -1
			_help.show_goal("Das letzte Team, das steht, gewinnt!" if team >= 0 else "Wer als Letzter steht, gewinnt!", # loc
					Loc.render(group_label(team)) if team >= 0 else "", Teams.team_color(team) if team >= 0 else Color.WHITE, 3.5)
	if not is_server():
		return
	for id in _alive.duplicate():
		if not NetworkManager.players.has(id):
			_alive.erase(id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_zone.generate(rng, func(p: Vector2) -> bool: return _map.ground_y(p.x, p.y) > 0.3)
	_send_circles()


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_combat.server_out(id)
		_alive.erase(id)
		_out_count += 1
		_out_order[id] = _out_count
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)


func force_finish() -> void:
	if _finale.finish_now():
		return
	_finish_game()
	_finale.finish_now()


func _process(delta: float) -> void:
	if _state == State.RUNNING:
		_clock += delta
	_place_passengers()
	if _camera:
		_local_tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _minimap and event.is_action_pressed("map") and not event.is_echo() and not GameManager.local_menu_open:
		_map_choice = 0 if _minimap.big else 1


func _physics_process(delta: float) -> void:
	if _state == State.RUNNING:
		_metro_tick(delta)
	if is_server() and _state == State.RUNNING:
		_server_tick(delta)
	if _own_air and _avatars.local_avatar:
		_air_tick(delta)


# --- U-Bahn ------------------------------------------------------------------------

func _metro_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	if own and (not _alive.has(own.player_id) or not on_ground(own.player_id) or _own_air):
		own = null
		_metro.ride = -1
	_metro.step(delta, _clock, own, _camera, _viewed_ride)


## Wagen, in dem dieser Spieler mitfährt, oder -1.
func ride_of(id: int) -> int:
	if id == local_id() and _avatars.local_avatar:
		return _metro.ride
	var avatar := _avatars.get_avatar(id)
	return _metro.frame_of(_avatars.net_position_of(id) if is_server() or avatar == null else avatar.net_position)


## Für br_combat.gd und br_loot.gd: Stellen in der U-Bahn (Netzpositionen, siehe br_metro.gd)
func metro() -> BrMetro:
	return _metro


## Ist man gerade in der Ich-Sicht (unter der Erde)?
func first_person() -> bool:
	return _first_person


## Figur, mit deren Augen man gerade sieht (die eigene oder beim Zuschauen eine fremde), sonst null.
func first_person_avatar() -> PlayerAvatar:
	return _hidden if _first_person and is_instance_valid(_hidden) else null


## Nur Server: Wer auf den Gleisen vor einen fahrenden Zug gerät, ist sofort raus, auch im Team.
func _run_over_tick() -> void:
	for id: int in _alive:
		if on_ground(id) and not _died.has(id) and _metro.frame_of(_avatars.net_position_of(id)) < 0 and _metro.runs_over(_avatars.position_of(id)):
			_health[id] = 0.0
			_shield[id] = 0.0
			_died[id] = [Cause.TRAIN, -1]


# --- Flugzeug ------------------------------------------------------------------------

## Route aus der Rundensaat, also überall gleich: quer über die Karte, Richtung zufällig.
func _choose_route() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.round_seed
	var dir := Vector2.from_angle(rng.randf() * TAU)
	var aside := ROUTE_ASIDE * _map.half
	var through := dir.orthogonal() * rng.randf_range(-aside, aside)
	# Schnitt der Geraden mit einem Quadrat knapp vor der Küste
	var edge := _map.half - ROUTE_INSET
	var t_in := -INF
	var t_out := INF
	for axis in 2:
		if absf(dir[axis]) < 0.001:
			continue
		var a := (-edge - through[axis]) / dir[axis]
		var b := (edge - through[axis]) / dir[axis]
		t_in = maxf(t_in, minf(a, b))
		t_out = minf(t_out, maxf(a, b))
	var from := _map.center + through + dir * t_in
	var to := _map.center + through + dir * t_out
	_route_from = Vector3(from.x, FLIGHT_HEIGHT, from.y)
	_route_to = Vector3(to.x, FLIGHT_HEIGHT, to.y)


func _route_yaw() -> float:
	var dir := _route_to - _route_from
	return atan2(-dir.x, -dir.z)


func _plane_position(t: float) -> Vector3:
	return _route_from + (_route_to - _route_from) * (t / _flight_time)


func _seat_position(id: int, t: float) -> Vector3:
	var seat := BrPlane.SEATS[maxi(0, players.find(id)) % BrPlane.SEATS.size()]
	return _plane_position(t) + Basis(Vector3.UP, _route_yaw()) * seat


## Flugzeug bewegen und alle, die noch mitfliegen, auf ihre Plätze setzen.
func _place_passengers() -> void:
	if _plane:
		_plane.position = _plane_position(_clock)
		_plane.visible = _clock < _flight_time + 12.0
	for id: int in _avatars.avatars:
		if _phase.get(id) != Phase.PLANE:
			continue
		var avatar := _avatars.get_avatar(id)
		avatar.global_position = _seat_position(id, _clock)
		avatar.character.rotation.y = _route_yaw()
		avatar.character.anim = "sit"


## Emotes nur auf dem Flugzeug (vor dem Absprung): Danach brauchen Inventar und Kampf die Tasten 1–5.
func emotes_allowed_now(id: int) -> bool:
	return _state == State.RUNNING and _phase.get(id) == Phase.PLANE


## Was man erst nach der Landung sieht (Bewuchs, Lichtringe), winzig klein am Flugzeug zeigen: So übersetzt die Grafikkarte die
## Shader beim Laden statt mitten im Spiel.
func _warm_up() -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = BrModels.mesh("grenade")
	multi.instance_count = 1
	multi.set_instance_transform(0, Transform3D.IDENTITY)
	var plants := MultiMeshInstance3D.new()
	plants.multimesh = multi
	plants.material_override = BrModels.material()
	var pickup := BrModels.make_pickup(BrCombat.Rules.make_item("rifle", BrCombat.Rules.Rarity.GOLD))
	for node: Node3D in [plants, pickup]:
		node.scale = Vector3.ONE * 0.002
		node.position = Vector3(0, 1.0, 0)
		_plane.add_child(node)


## Client -> Server: abspringen.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_jump() -> void:
	if is_server() and _clock >= JUMP_FROM:
		_server_jump(get_sender_id())


func _server_jump(id: int) -> void:
	if _state != State.RUNNING or not _alive.has(id) or _phase[id] != Phase.PLANE:
		return
	var pos := _seat_position(id, minf(_clock, _flight_time)) + Vector3.DOWN * 4.0
	_avatars.force_position(id, pos)
	_air_time[id] = 0.0
	_guard.erase(id)
	_set_phase(id, Phase.FALL, pos)


# --- Phasen ----------------------------------------------------------------------------

func _set_phase(id: int, phase: Phase, pos := Vector3.ZERO) -> void:
	_on_phase(id, phase, pos)
	rpc_clients(&"_rpc_phase", id, phase, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase(id: int, phase: int, pos: Vector3) -> void:
	_on_phase(id, phase as Phase, pos)


func _on_phase(id: int, phase: Phase, pos: Vector3) -> void:
	_phase[id] = phase
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	if phase != Phase.PLANE:
		avatar.character.stop_emote() # Emote vom Flugzeug nicht mit in den Fall nehmen
	match phase:
		Phase.FALL:
			avatar.teleport(pos, _route_yaw())
			if avatar.is_local:
				_own_air = true
				_own_chute = false
				var dir := (_route_to - _route_from) / _flight_time
				avatar.velocity = Vector3(dir.x, 0, dir.z)
			else:
				avatar.apply_remote(pos, _route_yaw(), "fall")
				avatar.set_physics_process(true)
		Phase.CHUTE:
			Sfx.play_at("stroh", avatar.global_position, 0.0, 10.0)
		Phase.GROUND:
			if _fx:
				_fx.dust(avatar.global_position, 1.3)
			if avatar.is_local:
				_land()


## Höhe über dem nächsten festen Boden (Gelände, Dach, ...). Nur im Physik-Schritt.
func _altitude(pos: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 250.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return pos.y - float(hit["position"].y) if not hit.is_empty() else pos.y - _map.ground_y(pos.x, pos.z)


## Steht die Figur auf etwas, das ihre Mitte verfehlt (Dachkante, Brüstung)? Etwas schmaler als die Figur,
## damit eine Wand daneben nicht zählt. Nur im Physik-Schritt.
func _touches_ground(pos: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = pos + Vector3.UP * 0.2
	query.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Eigene Figur in der Luft: lenkbarer freier Fall, CHUTE_HEIGHT über dem Boden der Fallschirm.
func _air_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	if not _own_chute and _altitude(own.global_position) <= CHUTE_HEIGHT:
		_own_chute = true
	var input := Vector2.ZERO
	if own.bot:
		input = (_bot_goal - Vector2(own.global_position.x, own.global_position.z)).limit_length(1.0)
	elif not GameManager.local_menu_open and _state == State.RUNNING:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back").rotated(-own.camera_yaw)
	var side := input * (CHUTE_STEER if _own_chute else FALL_STEER)
	own.velocity.x = move_toward(own.velocity.x, side.x, 18.0 * delta)
	own.velocity.z = move_toward(own.velocity.z, side.y, 18.0 * delta)
	if _own_chute:
		own.velocity.y = move_toward(own.velocity.y, -CHUTE_SPEED, 60.0 * delta)
	else:
		own.velocity.y = move_toward(own.velocity.y, -FALL_SPEED, 20.0 * delta)
	own.move_and_slide()
	if input.length() > 0.1:
		own.facing = lerp_angle(own.facing, atan2(-input.x, -input.y), 1.0 - exp(-5.0 * delta))
	own.character.rotation.y = own.facing
	own.anim = "jump" if _own_chute else "fall"
	own.character.anim = own.anim
	if own.is_on_floor():
		_land()


## Eigene Figur ist unten: ab jetzt normal laufen.
func _land() -> void:
	var own := _avatars.local_avatar
	if not _own_air:
		return
	_own_air = false
	own.velocity.y = maxf(own.velocity.y, -CHUTE_SPEED)
	own.set_physics_process(true)
	own.controls_enabled = _state == State.RUNNING
	Sfx.play_at("landung", own.global_position, -6.0)
	if _camera:
		_camera.kick(0.3)


# --- Server: Ablauf --------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	for id: int in _alive:
		_track_player(id, delta)
	_combat.server_tick(delta)
	_loot.server_tick()
	if _end_left < 0.0:
		for id in _revive.server_tick(delta): # Zeit am Boden ist um
			_died[id] = [_revive.downed[id]["cause"], _revive.downed[id]["by"]]
		_zone_tick(delta)
		_run_over_tick()
		_flush_deaths()
	if _known_circles != _zone.known_count(_clock):
		_send_circles()
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = 0.25
		rpc_clients(&"_rpc_tick", _clock, _health, _shield)
	if _end_left >= 0.0:
		_end_left -= delta
		if _end_left <= 0.0:
			_finish_game()
	elif _alive_units().size() <= (1 if players.size() > 1 else 0): # wer allein startet, darf üben
		_end_left = END_DELAY # kurz nachwirken lassen
	elif _clock >= _time_limit:
		_finish_game()


## Flugphase eines Spielers aus seiner (geprüften) Position ableiten.
func _track_player(id: int, delta: float) -> void:
	var pos := _avatars.position_of(id)
	match _phase[id]:
		Phase.PLANE:
			if _clock >= _flight_time:
				_server_jump(id)
		Phase.FALL, Phase.CHUTE:
			_air_time[id] += delta
			var altitude := _altitude(pos)
			if altitude <= 0.6 or _touches_ground(pos):
				_set_phase(id, Phase.GROUND)
			elif _air_time[id] > MAX_AIR_TIME:
				_avatars.force_position(id, pos + Vector3.DOWN * altitude)
				_set_phase(id, Phase.GROUND)
				_correct(id, "zu lange in der Luft") # noloc
			elif _phase[id] == Phase.FALL and altitude <= CHUTE_HEIGHT:
				_set_phase(id, Phase.CHUTE)
		Phase.GROUND:
			_check_ground(id, pos, delta)


func _zone_tick(delta: float) -> void:
	var dps := _zone.dps(_clock)
	if dps <= 0.0:
		return
	for id in _alive:
		if in_zone_damage(id):
			server_damage(id, dps * delta, Cause.ZONE)


## Nur Server: Steht dieser Spieler da, wo die Zone Schaden macht?
func in_zone_damage(id: int) -> bool:
	return _zone.dps(_clock) > 0.0 and on_ground(id) and _zone.is_outside(_avatars.position_of(id), _clock)


## Nur Server: einziger Weg, jemandem Leben abzuziehen. by = Täter oder -1. Erst geht der Schild
## ab; die Zone geht an ihm vorbei. Bis zur Landung ist man vor allem geschützt. Liefert den angerichteten Schaden.
func server_damage(id: int, amount: float, cause: Cause, by := -1) -> float:
	if not is_server() or _state != State.RUNNING or _end_left >= 0.0 or not _alive.has(id) or _died.has(id) or not on_ground(id):
		return 0.0
	if is_down(id):
		if cause != Cause.PLAYER or _revive.is_guarded(id):
			return 0.0
		if _revive.server_hit(id):
			_died[id] = [cause, by]
		return amount
	var before := float(_health[id]) + float(_shield[id])
	if cause != Cause.ZONE:
		var absorbed := minf(amount, float(_shield[id]))
		_shield[id] = float(_shield[id]) - absorbed
		amount -= absorbed
	_health[id] = maxf(0.0, float(_health[id]) - amount)
	if _health[id] <= 0.0:
		_died[id] = [cause, by]
	if cause == Cause.PLAYER:
		_tick_timer = minf(_tick_timer, 0.05) # Treffer sofort anzeigen
	return before - float(_health[id]) - float(_shield[id])


## Nur Server: Leben und Schild setzen (Heilung, Wiederbeleben).
func server_set_vitals(id: int, health: float, shield: float) -> void:
	if not is_server() or not _alive.has(id) or _died.has(id) or is_down(id):
		return
	_health[id] = clampf(health, 0.0, MAX_HEALTH)
	_shield[id] = clampf(shield, 0.0, BrCombat.Rules.MAX_SHIELD)
	_tick_timer = minf(_tick_timer, 0.05)


# --- Auskunft für br_combat.gd -------------------------------------------------------------

func clock() -> float:
	return _clock


func health_of(id: int) -> float:
	return _health.get(id, 0.0)


func shield_of(id: int) -> float:
	return _shield.get(id, 0.0)


func kills_of(id: int) -> int:
	return _kills.get(id, 0)


## Darf schießen, aufheben, heilen: steht auf der Insel, hilft niemandem auf, Spiel läuft.
func can_fight(id: int) -> bool:
	return _state == State.RUNNING and on_ground(id) and stands(id) and not _revive.is_helping(id)


func is_running() -> bool:
	return _state == State.RUNNING and _end_left < 0.0


## Gelandet (statt im Flugzeug, im Fall oder am Fallschirm)?
func on_ground(id: int) -> bool:
	return _phase.get(id) == Phase.GROUND


## Lebt und liegt nicht am Boden.
func stands(id: int) -> bool:
	return _alive.has(id) and not _died.has(id) and not is_down(id)


func is_down(id: int) -> bool:
	return _revive.is_down(id)


## Nur Server: in diesem Schritt gestorben?
func is_dying(id: int) -> bool:
	return _died.has(id)


## Eigene Figur: hilft gerade jemandem auf bzw. könnte es.
func is_helping_now() -> bool:
	return _revive.helping != 0


func can_help_now() -> bool:
	return _revive.target != 0


## Wen Schüsse und Explosionen treffen können: alle, die gelandet sind.
func targets() -> Array[int]:
	return _alive.filter(on_ground)


## Nur Server: Kreis, in den der nächste Lootdrop fällt.
func drop_circle() -> Array:
	var next := _zone.next_circle(_clock)
	return next if not next.is_empty() else _zone.circle(_clock)


## Alle hören und sehen, dass ein Lootdrop kommt.
func announce_drop(pos: Vector3) -> void:
	NetworkManager.log_info("Battle Royale: Lootdrop bei %d / %d" % [pos.x, pos.z])
	if _feed == null:
		return
	_show_center("Lootdrop im Anflug!", 3.0)
	_add_feed("Lootdrop: goldenes Quadrat auf der Karte, Rauchsäule")
	Sfx.play("gong", -8.0)


## Jemand liegt am Boden.
func announce_down(id: int, by: int) -> void:
	_health[id] = 0.0
	_shield[id] = 0.0
	if is_server():
		NetworkManager.log_info("Battle Royale: %s am Boden nach %d s" % [get_player_name(id), _clock])
	if _feed == null:
		return
	if by >= 0 and by != id:
		_add_feed(tr("%s bringt %s zu Boden") % [get_player_name(by), get_player_name(id)])
	else:
		_add_feed(tr("%s liegt am Boden") % get_player_name(id))
	if id == local_id():
		_show_center("Du liegst am Boden!", 3.0)
		Sfx.play("runter", -8.0)
	elif is_participant() and same_unit(id, local_id()):
		_show_center(tr("%s liegt am Boden – hilf auf!") % get_player_name(id), 3.0)
		Sfx.play("lampe_falsch", -8.0)


func announce_up(id: int, helper: int) -> void:
	if is_server():
		NetworkManager.log_info("Battle Royale: %s wiederbelebt von %s nach %d s" % [
				get_player_name(id), get_player_name(helper), _clock])
	if _feed == null:
		return
	_add_feed(tr("%s hilft %s auf") % [get_player_name(helper), get_player_name(id)])
	if is_participant() and same_unit(id, local_id()):
		_show_center(tr("Du stehst wieder!") if id == local_id() else tr("%s steht wieder!") % get_player_name(id), 2.0)
		Sfx.play("richtig", -8.0)


func same_unit(a: int, b: int) -> bool:
	return _unit_of(a) == _unit_of(b)


## Steht noch ein Mitspieler? (solo: nie)
func _has_standing_mate(id: int) -> bool:
	return _alive.any(func(other: int) -> bool: return other != id and same_unit(other, id) and stands(other))


## Wer auf 0 fiel, geht zu Boden oder scheidet aus. Wer im selben Physik-Schritt ausscheidet, teilt
## sich den Platz. Läuft auch ohne Tote: Geht der letzte stehende Mitspieler, ist das Team raus.
func _flush_deaths() -> void:
	var down := {}
	var out := {}
	for id: int in _died:
		if not _alive.has(id):
			continue # inzwischen gegangen
		if not is_down(id) and _has_standing_mate(id) and _died[id][0] != Cause.TRAIN:
			down[id] = _died[id]
		else:
			out[id] = _died[id]
	for id in _alive:
		if is_down(id) and not out.has(id) and not _has_standing_mate(id):
			out[id] = [_revive.downed[id]["cause"], _revive.downed[id]["by"]]
	_died = {}
	for id: int in down:
		_revive.server_down(id, down[id][0], down[id][1])
	if out.is_empty():
		return
	_out_count += 1
	for id: int in out:
		_combat.server_out(id)
		_out_order[id] = _out_count
		NetworkManager.log_info("Battle Royale: %s raus nach %d s (%s)" % [
				get_player_name(id), _clock, Cause.keys()[out[id][0]]])
	_on_died(out)
	rpc_clients(&"_rpc_died", out)


func _send_circles() -> void:
	_known_circles = _zone.known_count(_clock)
	rpc_clients(&"_rpc_circles", _zone.centers.slice(0, _known_circles))


## Einheit, die zusammen gewertet wird: Team oder einzelner Spieler.
func _unit_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_units() -> Array:
	var units: Array = []
	for id in _alive:
		if not units.has(_unit_of(id)):
			units.append(_unit_of(id))
	return units


## Plätze: wer noch lebt zuerst, dann umgekehrte Reihenfolge des Ausscheidens. Ein Team zählt
## wie sein zuletzt ausgeschiedenes Mitglied.
func _make_survival_ranking() -> Array:
	var value := {}
	for id in players:
		var unit := _unit_of(id)
		var order: int = 1 << 30 if _alive.has(id) else int(_out_order.get(id, 0))
		value[unit] = maxi(int(value.get(unit, 0)), order)
	var places := {}
	for id in players:
		var v: int = value[_unit_of(id)]
		if not places.has(v):
			places[v] = []
		places[v].append(id)
	var keys := places.keys()
	keys.sort()
	keys.reverse()
	return keys.map(func(k: int) -> Array: return places[k])


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking := _make_survival_ranking()
	NetworkManager.log_info("Battle Royale: " + _combat.summary())
	var winners: Array = ranking[0] if not ranking.is_empty() else []
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)
	var kills := 0
	for id: int in winners:
		kills += kills_of(id)
	_finale.play(ranking, Loc.msg_n("mit %d Abschuss", "mit %d Abschüssen", kills) if kills > 0 else "", FINALE_TIME)


## Wer in der Luft gewonnen hat oder schon raus war, hat keine Figur für das Schlussbild.
func _finale_figure(id: int) -> Node3D:
	var avatar := _avatars.get_avatar(id)
	if avatar == null or not avatar.visible or _phase.get(id) != Phase.GROUND:
		return null
	avatar.hide_model = false
	avatar.character.visible = true
	if _metro.is_below(avatar.global_position): # in Tunnel und Wagen hat die Kamera keinen Platz: das Bild entsteht oben am Eingang
		avatar.set_physics_process(false)
		avatar.global_position = _metro.exit_near(avatar.global_position, _winners_up)
		_winners_up += 1
		avatar.character.anim = "cheer"
	return avatar.character


# --- Server: Meldungen prüfen -------------------------------------------------------------

## Passt die gemeldete Position zu dem, was der Spieler gerade kann? (von BrAvatarSync)
func _check_report(id: int, pos: Vector3, facing: float, anim: String, time: float) -> bool:
	if _state != State.RUNNING or not _alive.has(id) or _phase[id] == Phase.PLANE:
		return false
	if id == local_id():
		return true # Host
	if not (pos.is_finite() and is_finite(facing) and is_finite(time)) or not anim in ANIMS:
		return false
	var now := Time.get_ticks_usec() / 1000000.0
	var frame := _metro.frame_of(pos)
	var world := _metro.to_world(pos)
	var last := _avatars.net_position_of(id) # im selben Wagen zählt nur die Bewegung im Wagen
	if frame != _metro.frame_of(last):
		last = _metro.to_world(last)
		pos = world
	if not _guard.has(id):
		_guard[id] = { "now": now, "now0": now, "time": time - 1.0, "time0": time, # letzte/erste Meldung
				"side": 3.0, "up": 2.0, "down": 10.0, # so weit darf es noch gehen (m)
				"solid": last, "hover": 0.0 }
	var g: Dictionary = _guard[id]
	# Absenderzeit läuft vorwärts und nicht schneller als die Uhr
	if time <= g["time"] or time - g["time0"] > now - g["now0"] + 3.0:
		return false
	g["time"] = time
	var dt: float = now - g["now"]
	g["now"] = now
	var airborne: bool = _phase[id] in [Phase.FALL, Phase.CHUTE]
	var side_speed := MAX_AIR_SIDE if airborne else _revive.max_run(id, _combat.max_run(id, MAX_RUN))
	if not airborne and has_mutation(TURBO):
		side_speed *= TURBO_FACTOR
	for part: Array in [["side", side_speed], ["up", MAX_RISE], ["down", MAX_DROP]]:
		g[part[0]] = minf(g[part[0]] + dt * part[1], part[1] * GUARD_WINDOW)
	var side := Vector2(pos.x - last.x, pos.z - last.z).length()
	var up := pos.y - last.y
	if airborne and up > 2.0:
		if _air_time[id] < 1.0:
			return false # noch unterwegs: Meldung aus dem Flugzeug, kurz vor dem Absprung
		return _correct(id, "steigt in der Luft") # noloc
	if frame >= 0 and (airborne or not BrMetro.is_inside(BrMetro.inside_of(_metro.to_net(world, frame), frame), 0.1)):
		return _correct(id, "neben dem Wagen") # noloc
	var was := ride_of(id)
	if frame != was and not (_metro.may_change(frame) if frame >= 0 else _metro.may_change(was)):
		return _correct(id, "Türen zu") # noloc
	if not _map.has_room(world.x, world.z) \
			or (frame < 0 and world.y < _map.ground_y(world.x, world.z) - 0.8 and not _metro.contains(world)):
		return _correct(id, "außerhalb der Karte") # noloc
	if side > g["side"] or up > g["up"] or -up > g["down"]:
		return _correct(id, "zu schnell") # noloc
	g["side"] -= side
	if up > 0.0:
		g["up"] -= up
	else:
		g["down"] += up
	return true


## Am Boden: nicht durch Wände, nicht in der Luft stehen.
func _check_ground(id: int, pos: Vector3, delta: float) -> void:
	if id == local_id() or not _guard.has(id):
		return
	var g: Dictionary = _guard[id]
	var space := get_world_3d().direct_space_state
	var net := _avatars.net_position_of(id)
	var solid := _metro.to_world(g["solid"])
	if g.get("walking", false) and solid.distance_to(pos) > 0.05:
		var ray := PhysicsRayQueryParameters3D.create(solid + Vector3.UP, pos + Vector3.UP, 1)
		if not space.intersect_ray(ray).is_empty():
			_avatars.force_position(id, g["solid"])
			_correct(id, "durch die Wand") # noloc
			return
	g["walking"] = true
	g["solid"] = net
	var below := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 2.5, 1)
	var falling: bool = float(g.get("y", pos.y)) - pos.y > 0.02
	g["y"] = pos.y
	if falling:
		g["hover"] = maxf(0.0, g["hover"] - delta * 2.0)
	elif space.intersect_ray(below).is_empty():
		g["hover"] += delta
		if g["hover"] > 1.5:
			g["hover"] = 0.0
			var ground := pos + Vector3.DOWN * _altitude(pos)
			g["solid"] = _metro.to_net(ground, _metro.frame_of(net))
			_avatars.force_position(id, g["solid"])
			_correct(id, "schwebt")
	else:
		g["hover"] = 0.0


## Spieler auf seine letzte gültige Position zurücksetzen. Liefert immer false.
func _correct(id: int, reason: String) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_log.get(id, -10000)) >= 5000:
		_last_log[id] = now
		NetworkManager.log_info("Battle Royale: Position von %s abgelehnt (%s)" % [get_player_name(id), reason])
	if now - int(_last_correct.get(id, -1000)) >= 250 and NetworkManager.is_peer_connected(id):
		_last_correct[id] = now
		rpc_id(id, &"_rpc_correct", _avatars.net_position_of(id))
	return false


@rpc("authority", "call_remote", "reliable")
func _rpc_correct(pos: Vector3) -> void:
	var own := _avatars.local_avatar
	if own:
		_metro.ride = _metro.frame_of(pos)
		own.teleport(_metro.to_world(pos), own.facing)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_tick(server_clock: float, health: Dictionary, shield: Dictionary) -> void:
	if absf(server_clock - _clock) > 0.15:
		_clock = server_clock
	_health = health
	_shield = shield


@rpc("authority", "call_remote", "reliable")
func _rpc_circles(centers: Array) -> void:
	_zone.centers.assign(centers)


@rpc("authority", "call_remote", "reliable")
func _rpc_died(died: Dictionary) -> void:
	_on_died(died)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


## died: Peer-ID -> [Cause, Täter oder -1]
func _on_died(died: Dictionary) -> void:
	for id: int in died:
		_alive.erase(id)
	for id: int in died:
		_on_out(id, died[id][0], died[id][1])


## Jemand ist ausgeschieden.
func _on_out(id: int, cause: Cause, by: int) -> void:
	_phase[id] = Phase.OUT
	_revive.forget(id)
	_combat.on_out(id)
	if by >= 0 and by != id:
		_kills[by] = kills_of(by) + 1
	var avatar := _avatars.get_avatar(id)
	if avatar:
		if avatar == _hidden: # war in der Ich-Sicht ausgeblendet
			avatar.hide_model = false
			avatar.character.visible = true
		avatar.controls_enabled = false
		avatar.forced_anim = "fall"
		var shooter: PlayerAvatar = _avatars.get_avatar(by) if by >= 0 and by != id else null
		if DeathAnimation.play_avatar(avatar, false, shooter.global_position if shooter else Vector3.INF):
			avatar.visible = false # die Leiche liegt an seiner Stelle
		var tween := create_tween()
		tween.tween_interval(0.8)
		tween.tween_callback(func() -> void:
			if is_instance_valid(avatar):
				avatar.visible = false)
		if avatar.is_local:
			_own_air = false
			_metro.ride = -1
		if _fx and avatar.visible and avatar.global_position.y > -20.0:
			_fx.ring(avatar.global_position + Vector3.UP * 0.05, NetworkManager.get_player_color(id), 2.4)
			_fx.splinters(avatar.global_position + Vector3.UP, NetworkManager.get_player_color(id), 14, 0.9)
	if _feed == null:
		return
	if by == id:
		_add_feed(tr("%s hat sich selbst erwischt") % get_player_name(id))
	elif by >= 0:
		_add_feed("%s  →  %s" % [get_player_name(by), get_player_name(id)], [local_id()].any(func(own: int) -> bool: return own in [by, id]))
	else:
		var texts := { Cause.ZONE: "%s ist raus (Zone)", Cause.TRAIN: "%s wurde von der U-Bahn erfasst" } # loc
		_add_feed(tr(texts.get(cause, "%s ist raus")) % get_player_name(id))
	if id == local_id():
		if is_team_mode():
			var fights_on := _alive_units().has(_unit_of(id))
			_show_center(tr("Du bist raus! Dein Team kämpft weiter") if fights_on
					else tr("Dein Team ist raus! Platz %d") % (_alive_units().size() + 1), 3.0)
		else:
			_show_center(tr("Du bist raus! Platz %d") % (_alive_units().size() + 1), 3.0)
		Sfx.play("runter", -8.0)


func _on_player_left(id: int) -> void:
	_chutes.erase(id)
	_revive.forget(id)
	_combat.on_left(id)
	_avatars.remove(id)
	_phase.erase(id)
	_health.erase(id)
	_shield.erase(id)
	if _feed:
		_add_feed(tr("%s hat das Spiel verlassen") % get_player_name(id))


func _on_game_over(winners: Array) -> void:
	_state = State.DONE
	_own_air = false
	if _guide:
		_guide.clear()
		_guide = null
	_help.clear()
	_revive.clear()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		if winners.has(avatar.player_id):
			avatar.forced_anim = "cheer"
			_combat.raise_weapon(avatar.player_id)
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	if is_team_mode() and not winners.is_empty() and winners.all(func(id: int) -> bool: return same_unit(id, winners[0])):
		_show_center(Loc.render(winner_message([group_label(get_team_of(winners[0]))])) + "\n" + " & ".join(names), 0.0)
	elif not names.is_empty():
		_show_center(Loc.render(winner_message(names)), 0.0)


# --- Lokal: Kamera und Anzeige ----------------------------------------------------------

func _local_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	var own_alive := own != null and _alive.has(own.player_id)
	if own:
		own.camera_yaw = _camera.yaw
	if own_alive and _state == State.RUNNING and _phase[own.player_id] == Phase.PLANE:
		var wants := _clock >= _bot_jump_at if own.bot \
				else Input.is_action_just_pressed("jump") and not GameManager.local_menu_open
		if wants and _clock >= JUMP_FROM:
			rpc_server(&"_rpc_jump")
	# Wem folgt die Kamera?
	var view := own.player_id if own_alive else _spectate_target()
	_combat.local_tick(delta, own_alive and _state == State.RUNNING and on_ground(own.player_id) and not _own_air
			and not is_down(own.player_id))
	_revive.local_tick(delta)
	if own and has_mutation(TURBO): # Kampf und Wiederbeleben setzen das Tempo jedes Bild neu
		own.speed_factor *= TURBO_FACTOR
	var distance := _combat.camera_distance if own_alive else 5.5
	if view < 0 or _phase.get(view) == Phase.PLANE:
		_camera.target = _plane
		distance = 24.0
	else:
		_camera.target = _avatars.get_avatar(view)
		if _phase.get(view) in [Phase.FALL, Phase.CHUTE]:
			distance = 9.0
	distance = _update_first_person(view, distance)
	_camera._arm.spring_length = lerpf(_camera._arm.spring_length, distance, 1.0 - exp((-25.0 if distance <= 0.0 else -8.0) * delta))
	_update_flyers(delta)
	if _guide and _state == State.RUNNING:
		if own_alive:
			_guide.update(delta)
		else:
			_guide.clear()
	_update_zone(own_alive, delta)
	_update_hud(own_alive)


## Unter der Erde sieht man mit den Augen der Figur (auch beim Zuschauen): In Tunneln und Wagen wäre hinter ihr kein Platz.
func _update_first_person(view: int, distance: float) -> float:
	var avatar := _avatars.get_avatar(view) if view >= 0 and _phase.get(view) == Phase.GROUND else null
	_viewed_ride = ride_of(view) if avatar else -1
	_first_person = avatar != null and _state == State.RUNNING and (_viewed_ride >= 0 or _metro.is_below(avatar.global_position))
	if _hidden and is_instance_valid(_hidden) and (not _first_person or _hidden != avatar):
		_hidden.hide_model = false
		_hidden = null
	_camera.follow = 45.0 if _first_person else 12.0
	var eyes := 1.62
	if _first_person:
		_hidden = avatar
		avatar.hide_model = true
		_camera.arm_offset = Vector3.ZERO
		eyes = 0.7 if is_down(view) else (1.15 if avatar.character.anim.begins_with("crouch") else 1.62)
		if avatar.is_local and not avatar.bot:
			avatar.face_camera = true
		distance = 0.0
	_camera.height = lerpf(_camera.height, eyes if _first_person else 1.6, 0.25)
	return distance


## Zuschauen: Teamkollegen zuerst, Q/E wechselt.
func _spectate_target() -> int:
	var candidates: Array[int] = []
	for id in _alive:
		if _avatars.get_avatar(id) == null:
			continue
		if is_team_mode() and get_team_of(id) == get_team_of(local_id()):
			candidates.push_front(id)
		else:
			candidates.append(id)
	if candidates.is_empty():
		return local_id() if _avatars.get_avatar(local_id()) else -1
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var id := candidates[posmod(_spectate_index, candidates.size())]
	if _state == State.RUNNING:
		show_spectating(id)
	return id


## Haltung im freien Fall (bäuchlings) und Fallschirme, für alle Figuren.
func _update_flyers(delta: float) -> void:
	var own_id := local_id()
	for id: int in _avatars.avatars:
		var avatar := _avatars.get_avatar(id)
		var phase: Phase = _phase.get(id, Phase.GROUND)
		var is_own := id == own_id and _own_air
		var chute := phase == Phase.CHUTE or (is_own and _own_chute)
		var falling := phase == Phase.FALL and not chute
		avatar.character.rotation.x = lerpf(avatar.character.rotation.x, -1.2 if falling else 0.0, 1.0 - exp(-6.0 * delta))
		var node: Node3D = _chutes.get(id)
		if node:
			node.visible = chute
			if chute and node.scale.x > 0.9: # erst, wenn der Schirm ganz offen ist
				node.rotation.z = 0.06 * sin(_clock * 1.7 + id) # pendelt leicht
				for side: float in [-1.0, 1.0]:
					_combat.effects.trail([id, side], node.global_transform * Vector3(side * 2.3, 4.0, 0), NetworkManager.get_player_color(id).lerp(Color.WHITE, 0.55))
			if falling: # Fahrtwind an den Händen
				for side: float in [-1.0, 1.0]:
					_combat.effects.trail([id, side], avatar.character.global_transform * Vector3(side * 0.6, 1.2, 0), Color(1, 1, 1, 0.5))
			node.scale = node.scale.lerp(Vector3.ONE, 1.0 - exp(-8.0 * delta)) if chute else Vector3.ONE * 0.1
	var loud := -80.0
	if _own_air:
		loud = -16.0 if _own_chute else -8.0
	if _wind:
		_wind.volume_db = move_toward(_wind.volume_db, loud, delta * 90.0)


func _update_zone(own_alive: bool, delta: float) -> void:
	var circle := _zone.circle(_clock)
	var r := maxf(0.05, circle[1])
	_zone_wall.visible = _state == State.RUNNING
	var active := _state == State.RUNNING and _zone.is_active(_clock)
	if active:
		_zone_wall.position = Vector3(circle[0].x, 60.0, circle[0].y)
		_zone_wall.scale = Vector3(r, 1.0, r)
	else: # winzig tief unter der Insel statt ausgeblendet: So ist der Shader schon fertig, wenn die Zone kommt, und nichts ruckelt
		_zone_wall.position = Vector3(circle[0].x, -200.0, circle[0].y)
		_zone_wall.scale = Vector3.ONE * 0.05
	# Rand und nächster Kreis auch auf dem Boden; der nächste erst, wenn man bald hin muss
	var ground := _map.ground_material
	ground.set_shader_parameter(&"zone", Vector4(circle[0].x, circle[0].y, r, 1.0 if active else 0.0))
	var next := _zone.next_circle(_clock)
	var soon := not next.is_empty() and _state == State.RUNNING and (_zone.is_shrinking(_clock) or _zone.time_to_change(_clock) < 40.0)
	_next_shown = move_toward(_next_shown, 1.0 if soon else 0.0, delta)
	if not next.is_empty():
		ground.set_shader_parameter(&"next", Vector4(next[0].x, next[0].y, next[1], _next_shown))
	var outside := own_alive and _state == State.RUNNING and on_ground(local_id()) and _zone.dps(_clock) > 0.0 \
			and _zone.is_outside(_avatars.local_avatar.global_position, _clock)
	_zone_tint.visible = outside
	if outside:
		_zone_tint.color = Color(1, 0.22, 0.08, 0.13 + 0.07 * sin(Time.get_ticks_msec() / 150.0))
		_hint_label.text = "Außerhalb der Zone! Lauf in den Kreis (Karte oben rechts)"
	elif own_alive and _phase[local_id()] == Phase.PLANE and _state == State.RUNNING:
		_hint_label.text = Keybinds.fill(tr("{jump}: abspringen · {emote_menu}: Emote")) if _clock >= JUMP_FROM else Keybinds.fill(tr("{emote_menu}: Emote"))
	elif own_alive and is_down(local_id()):
		_hint_label.text = Keybinds.fill(tr("{move}: kriechen – ein Mitspieler muss bei dir {interact.1} halten"))
	elif own_alive and _own_air:
		_hint_label.text = Keybinds.fill(tr("{move}: lenken · bis zur Landung geschützt"))
	elif not own_alive and _state == State.RUNNING:
		_hint_label.text = Keybinds.fill(tr("Du bist raus – du schaust zu ({spectate_prev} / {spectate_next}: wechseln)") if is_participant() else tr("Du schaust zu ({spectate_prev} / {spectate_next}: wechseln)"))
	else:
		_hint_label.text = ""
	var eye := get_viewport().get_camera_3d()
	_metro_view.update(delta, eye.global_position if eye else _camera.camera.global_position, _viewed_ride)
	if _guide and _guide.current != "": # nicht zweimal dasselbe
		_hint_label.text = ""


func _update_hud(own_alive: bool) -> void:
	var seconds := ceili(_zone.time_to_change(_clock))
	var zone_text := ""
	if _zone.is_shrinking(_clock):
		zone_text = tr("Zone schrumpft noch %d:%02d") % [seconds / 60, seconds % 60]
	elif not _zone.is_active(_clock):
		zone_text = tr("Zone kommt in %d:%02d") % [seconds / 60, seconds % 60]
	elif seconds > 0:
		zone_text = tr("Zone schrumpft in %d:%02d") % [seconds / 60, seconds % 60]
	var left_text := tr("%d übrig") % _alive.size()
	if is_team_mode():
		left_text = tr("%d Teams, %d Spieler übrig") % [_alive_units().size(), _alive.size()]
	var whole := 1.0
	var stage := _zone.stage_at(_clock)
	if _zone.is_shrinking(_clock):
		whole = _zone.stages[stage][1] - _zone.stages[stage][0]
	elif stage + 1 < _zone.stages.size():
		whole = _zone.stages[stage + 1][0] - (_zone.stages[stage][1] if stage >= 0 else 0.0)
	_status.show_state(left_text, zone_text, _zone.time_to_change(_clock) / whole, _zone.is_shrinking(_clock))
	_update_team()
	_update_map_size(own_alive)
	_minimap.zone = _zone.circle(_clock) if _zone.is_active(_clock) else []
	_minimap.next = _zone.next_circle(_clock)
	_minimap.route = [Vector2(_route_from.x, _route_from.z), Vector2(_route_to.x, _route_to.z)] \
			if _clock < _flight_time else []
	_minimap.route_part = _clock / _flight_time
	_minimap.show_own = own_alive
	_minimap.drops = _loot.open_drops()
	_minimap.trains = _metro_view.train_marks()
	if own_alive:
		_minimap.own_pos = _avatars.local_avatar.global_position
		_minimap.own_yaw = _camera.yaw


## Von selbst groß, solange man in der Luft ist (da sucht man sich einen Ort aus), nach der Landung klein.
## Das offene Inventar braucht den Platz.
func _update_map_size(own_alive: bool) -> void:
	var landed := not own_alive or (on_ground(local_id()) and not _own_air)
	if landed and not _map_landed:
		_map_choice = -1
	_map_landed = landed
	var big := not landed if _map_choice < 0 else _map_choice == 1
	big = big and not _combat.inventory_open()
	if big != _minimap.big:
		_minimap.big = big
		_place_map()
	_map_note.text = Keybinds.fill(tr("{map}: Karte kleiner") if big else tr("{map}: Karte größer"))


## Oben rechts; die große rückt unter die Statuszeile.
func _place_map() -> void:
	var top := 64.0 if _minimap.big else 16.0
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_minimap.offset_left = -_minimap.edge() - 16.0
	_minimap.offset_right = -16.0
	_minimap.offset_top = top
	_minimap.offset_bottom = top + _minimap.edge()
	_map_note.offset_top = top + _minimap.edge() + 2.0
	_map_note.offset_bottom = _map_note.offset_top + 20.0
	if _help: # die Erklärungen oben in der Mitte bleiben neben der großen Karte
		_help.note_width = NOTE_NARROW if _minimap.big else NOTE_WIDE
	_metro_view.make_room(_minimap.get_viewport_rect().size.x - _minimap.edge() - 32.0)
	_fit_center()


## Große Meldung in der Mitte: weicht der Karte nach links aus und wird kleiner, wenn sie nicht zwischen Rand und Karte passt.
func _fit_center() -> void:
	if _center_label == null:
		return
	var screen := _minimap.get_viewport_rect().size.x
	var right := screen - _minimap.edge() - 32.0
	var wide := 0.0
	for line in _center_label.text.split("\n"):
		wide = maxf(wide, PartyTheme.TitleFont.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, CENTER_SIZE).x)
	var share := minf(1.0, (right - 16.0) / maxf(wide, 1.0))
	_center_label.add_theme_font_size_override("font_size", floori(CENTER_SIZE * share))
	var shift := minf(0.0, right - (screen + wide * share) / 2.0)
	_center_label.offset_left = shift
	_center_label.offset_right = shift


## Mitspieler auf der Minikarte und unten links.
func _update_team() -> void:
	var rows: Array = []
	var dots: Array = []
	if is_team_mode() and is_participant():
		for id: int in teams[get_team_of(local_id())]:
			if id == local_id():
				continue
			var color := NetworkManager.get_player_color(id)
			var state := ""
			if not _alive.has(id):
				state = tr("ist raus")
			elif is_down(id):
				state = tr("am Boden: noch %d s") % ceili(_revive.downed[id]["left"])
			rows.append({ "name": get_player_name(id), "color": color, "state": state,
					"health": health_of(id), "shield": shield_of(id) })
			var avatar := _avatars.get_avatar(id)
			if avatar and _alive.has(id):
				var pos := avatar.global_position
				dots.append([Vector2(pos.x, pos.z), color, is_down(id)])
	_combat.get_hud().team = rows
	_minimap.mates = dots


# --- Aufbau: Fallschirm, Zone, HUD ---------------------------------------------------------

func _make_chute(id: int) -> Node3D:
	var color := NetworkManager.get_player_color(id)
	var node := BrModels.make_mesh_node(BrModels.canopy(color, Color(0.97, 0.95, 0.9)), BrModels.material(), true)
	node.visible = false
	node.scale = Vector3.ONE * 0.1
	_avatars.get_avatar(id).character.add_child(node)
	return node


func _build_zone_wall() -> void:
	if _map.is_big(): # sonst verschwände das andere Ende der Insel im Dunst
		($WorldEnvironment as WorldEnvironment).environment.fog_density *= 0.6
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 140.0
	mesh.radial_segments = 96
	mesh.rings = 0
	mesh.cap_top = false
	mesh.cap_bottom = false
	_zone_mat = ShaderMaterial.new()
	_zone_mat.shader = StormShader
	_zone_mat.set_shader_parameter(&"noise_tex", Mesher.noise())
	_zone_mat.set_shader_parameter(&"heights", _map.heights_texture)
	_map.fit_shader(_zone_mat)
	mesh.material = _zone_mat
	_zone_wall = MeshInstance3D.new()
	_zone_wall.mesh = mesh
	_zone_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_zone_wall)


func _build_hud() -> void:
	_zone_tint = ColorRect.new()
	_zone_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zone_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_tint.visible = false
	_hud.add_child(_zone_tint)
	_status = BrStatus.new()
	HudKit.make(self).add(_status, HudKit.TOP, Vector2(0, -6))
	_center_label = _make_label(CENTER_SIZE, PartyTheme.GOLD)
	_center_label.add_theme_font_override("font", PartyTheme.TitleFont)
	_center_label.add_theme_constant_override("outline_size", 14)
	_center_label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	_place(_center_label, Control.PRESET_CENTER, -120)
	_hint_label = _make_label(22, Color(1.0, 0.95, 0.8))
	_place(_hint_label, Control.PRESET_BOTTOM_WIDE, -130)
	_minimap = BrMinimap.new()
	_minimap.area = _map.area()
	_minimap.places = BrPlaces.all(_map.is_big())
	_minimap.texture = ImageTexture.create_from_image(_map.make_image(128)) if DisplayServer.get_name() == "headless" else _photo_map()
	_hud.add_child(_minimap)
	_minimap.metro_line = _metro_view.map_line()
	_minimap.metro_stops = _metro_view.map_stops()
	_metro_view.setup_board(_hud)
	_map_note = _make_label(14, Color(1, 1, 1, 0.85))
	_map_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_map_note)
	_map_note.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_map_note.offset_left = -316.0
	_map_note.offset_right = -16.0
	_place_map()
	_feed = VBoxContainer.new()
	_feed.position = Vector2(20, 60)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


## Die Karte ist ein Foto: Eine Kamera senkrecht über der Insel nimmt sie beim Laden einmal auf (nur die Insel, keine Figuren).
func _photo_map() -> Texture2D:
	const LAYER := 1 << 19
	for node: VisualInstance3D in _map_root.find_children("*", "VisualInstance3D", true, false):
		if node is not Light3D and node is not Label3D:
			node.layers |= LAYER
	var view := SubViewport.new()
	view.size = Vector2i(1024, 1024)
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _map.half * 2.0
	camera.near = 1.0
	camera.far = 160.0 if _map.is_big() else 120.0
	camera.cull_mask = LAYER
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(_map.center.x, camera.far - 60.0, _map.center.y))
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.92)
	env.ambient_light_energy = 1.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	camera.environment = env
	view.add_child(camera)
	add_child(view)
	camera.make_current()
	_keep_photo(view)
	return view.get_texture()


## Danach braucht es die zweite Ansicht nicht mehr: Bild behalten, Kamera weg.
func _keep_photo(view: SubViewport) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var image := view.get_texture().get_image()
	if image and not image.is_empty():
		image.generate_mipmaps()
		_minimap.texture = ImageTexture.create_from_image(image)
		view.queue_free()


func _place(control: Control, preset: Control.LayoutPreset, y: float) -> void:
	_hud.add_child(control)
	control.set_anchors_and_offsets_preset(preset)
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BOTH
	control.position.y += y


func _show_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_fit_center()
	_center_label.pivot_offset = _center_label.size / 2.0
	_center_label.scale = Vector2.ONE * 1.25
	create_tween().tween_property(_center_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if seconds <= 0.0:
		return
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void:
		if _center_label.text == text:
			_center_label.text = "")


## Meldung links oben; own: betrifft einen selbst.
func _add_feed(text: String, own := false) -> void:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var box := PartyTheme.box(Color(0.07, 0.05, 0.12, 0.66), PartyTheme.GOLD if own else Color(1, 1, 1, 0.12), 2 if own else 1, 8)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	row.add_theme_stylebox_override("panel", box)
	var label := _make_label(18, Color.WHITE)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(label)
	_feed.add_child(row)
	if _feed.get_child_count() > 7: # die älteste weicht
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
	var tween := row.create_tween()
	tween.tween_interval(4.5)
	tween.tween_property(row, "modulate:a", 0.0, 0.8)
	tween.tween_callback(row.queue_free)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# --- Nur Testbots (--bot) --------------------------------------------------------------------

## Läuft um die Eingänge der U-Bahn herum; wer doch unten landet, geht gleich wieder hinauf.
func _bot_brain(pos: Vector3) -> Vector2:
	var up := _metro.bot_way(pos, _metro.ride)
	if up.is_empty():
		return _metro.bot_avoid(pos, _bot_surface(pos))
	_combat.bot_think(get_physics_process_delta_time(), pos, _zone.circle(_clock)) # schießen darf er trotzdem
	if is_down(local_id()):
		return Vector2.ZERO
	_avatars.local_avatar.bot_wants_jump = up[1]
	return up[0]


## Läuft in den nächsten Kreis; bleibt er hängen, weicht er springend aus.
func _bot_surface(pos: Vector3) -> Vector2:
	var delta := get_physics_process_delta_time()
	var own := _avatars.local_avatar
	var rescue := _revive.bot_think(pos)
	if rescue == Vector2.ZERO:
		_bot_check = 0.8 # liegt oder hilft auf: nicht ausweichen
		return rescue
	_bot_dodge -= delta
	_bot_check -= delta
	if _bot_check <= 0.0:
		_bot_check = 0.8
		if pos.distance_to(_bot_last) < 1.0:
			_bot_dodge = 1.2
			_bot_dodge_dir = Vector2.from_angle(randf() * TAU)
			own.bot_wants_jump = true
		_bot_last = pos
	if _bot_dodge > 0.0:
		return _bot_dodge_dir
	if rescue.is_finite():
		return rescue
	var circle := _zone.next_circle(_clock)
	if circle.is_empty():
		circle = _zone.circle(_clock)
	var here := Vector2(pos.x, pos.z)
	var combat := _combat.bot_think(delta, pos, circle)
	if combat.is_finite() and not _zone.is_outside(pos, _clock):
		return combat
	if here.distance_to(circle[0]) > float(circle[1]) * 0.7 + 1.0:
		return _bot_way(here, circle[0])
	var leader := _bot_leader()
	if leader and leader.global_position.distance_to(pos) > 12.0:
		return _bot_way(here, Vector2(leader.global_position.x, leader.global_position.z))
	if here.distance_to(_bot_goal) < 4.0 or _bot_goal.distance_to(circle[0]) > circle[1]:
		_bot_goal = circle[0] + Vector2.from_angle(randf() * TAU) * randf() * float(circle[1]) * 0.7
	return _bot_way(here, _bot_goal) if _map.is_big() else (_bot_goal - here).limit_length(1.0)


## Auf der kleinen Insel geradeaus, auf der großen um die Bauten herum.
func _bot_way(from: Vector2, to: Vector2) -> Vector2:
	if not _map.is_big():
		return (to - from).normalized()
	if _bot_path == null:
		_bot_path = BrBotPath.new(_map)
	return _bot_path.way(from, to, get_world_3d().direct_space_state)


## Im Team bleiben die Bots bei dem mit der kleinsten Nummer, der noch steht.
func _bot_leader() -> PlayerAvatar:
	var first := local_id()
	for id in _alive:
		if same_unit(id, local_id()) and stands(id) and on_ground(id):
			first = mini(first, id)
	return _avatars.get_avatar(first) if first != local_id() else null
