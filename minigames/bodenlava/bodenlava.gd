extends Minigame
## Bodenlava: Ein Vulkankrater ohne Gipfel, in jeder Runde ein anderer. Die Lava steigt und folgt dem Feld, wer sie
## berührt, ist raus. Kein Block trägt lange: Wer stehen bleibt, bricht ein. Schubsen, Stampfen (der Block unter einem
## bricht ab, sein Brocken fliegt auf den nächsten Verfolger) und Geysire für die Hinteren mischen das Feld. Zum Schluss
## bricht der Vulkan aus; sind dann noch mehrere übrig, gewinnt der Höchste.
##
## Der Bauplan (krater_plan.gd) folgt aus der Saat der Runde und ist überall gleich. Alles andere entscheidet der
## Server und schickt es: Höhe und Tempo der Lava (lavafluss.gd), brechende Blöcke, Brocken, Geysire, wer raus ist.

const Teams := preload("res://core/teams.gd")
const Plan := preload("res://minigames/bodenlava/krater_plan.gd")
const Lava := preload("res://minigames/bodenlava/lavafluss.gd")
const Bot := preload("res://minigames/bodenlava/kletter_bot.gd")
const Crater := preload("res://minigames/bodenlava/krater.gd")
const LavaHud := preload("res://minigames/bodenlava/lava_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const LavaShader := preload("res://core/shaders/lava.gdshader")

## Mutation „Blackout“: Sonne und Himmel sind aus, nur die Lava leuchtet.
const BLACKOUT := "blackout"
const TIME_LIMIT := Lava.TIME_LIMIT
const BLOCK_THICKNESS := Plan.THICKNESS
const JUMP_FACTOR := 1.15
## So weit über dem Höchsten sind die Blöcke schon da (m)
const VIEW_UP := 20.0
const LAVA_SEND := 0.2

## Blöcke: so lange trägt ein fester Block denselben Spieler, so lange wackelt er, so lange ist er weg (s)
enum State { WHOLE, CRACKING, GONE }
const HOLD_TIME := 3.0
const CRACK_TIME := 1.0
const CRUMBLE_TIME := 0.7
const REGROW_TIME := 4.0
## Schubsen: wer in jemanden hineinläuft, stupst ihn ein Stück weg (reicht für eine Kante)
const BUMP_DISTANCE := 0.85
const BUMP_MIN_SPEED := 2.0
const BUMP_SPEED := 5.5
const BUMP_UP := 2.2
const BUMP_COOLDOWN := 0.7
## Stampfen: der Block unter einem bricht nach CRACK_TIME ab und fliegt auf den nächsten Gegner darunter
const STOMP_COOLDOWN := 6.0
const BOULDER_TIME := 0.9
const BOULDER_RADIUS := 1.7
const BOULDER_DOWN := 11.0
const BOULDER_REACH := 11.0
const BOULDER_PUSH := 6.0
## Geysir: bricht nach der Warnung auf einem Block knapp über der Lava aus und trägt nach oben
const GEYSER_WARN := 2.8
const GEYSER_PAUSE := 7.0
const GEYSER_FIRST := 14.0
const GEYSER_BEHIND := 4.5 # so weit muss der Letzte hinter dem Höchsten liegen (m)
const GEYSER_RISE := 8.5
const GEYSER_APEX := 1.3

## Bauplan; je Block ist hier der laufende Zustand: { state, timer, body, by (wer ihn losgetreten hat) }
var _plan: Plan
var _live: Array[Dictionary] = []
var _built := 0 # Blöcke bis hierher stehen schon
var _cleared := 0 # Blöcke bis hierher hat die Lava verschluckt
var _movers: Array[int] = []
var _busy: Array[int] = [] # Blöcke, die gerade brechen oder weg sind
## Uhr für bewegte Blöcke (läuft ab „Los!“ auf allen Rechnern)
var _clock := 0.0
var _alive: Array[int] = []
var _out_time: Dictionary = {}
var _running := false
var _game_over := false
var _erupted := false
var _elapsed := 0.0
var _flow := Lava.new()
var _flow_error := 0.0 # Client: so weit liegt die eigene Lava neben der des Servers
var _send_left := 0.0
## Nur Server: Spieler -> [Block, auf dem er zuletzt stand (-1 = Kraterboden), wie lange, Höhe der Oberseite]
var _stand: Dictionary = {}
var _stomp_ready: Dictionary = {} # Spieler -> Spielzeit, ab der er wieder stampfen darf (auch beim Client)
## Unterwegs: { target, left, by, node, marker, from }
var _boulders: Array[Dictionary] = []
## Angekündigter Geysir: { block, target, left, node } oder leer
var _geyser: Dictionary = {}
var _geyser_next := GEYSER_FIRST
## Eigene Figuren im Geysirflug: Figur -> { target, left }
var _flights: Dictionary = {}
var _lava: MeshInstance3D
var _lava_light: OmniLight3D
var _lava_sound: AudioStreamPlayer # lauter, je näher die Lava ist
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _crater: Crater
var _finale: Finale
var _clock_widget: HudKit.Clock
var _heads: HudKit.Heads
var _stomp_ring: HudKit.Ring
var _fx: Fx
var _center_label: Label
var _hint_label: Label
var _feed: VBoxContainer
var _gauge: LavaHud.Gauge
var _glow_mat: StandardMaterial3D
var _bump_ready: Dictionary = {} # [Schubser, Opfer] -> frühester nächster Stupser (ms), lokal

@onready var _world: Node3D = $World
@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_plan = Plan.new(GameManager.round_seed)
	for block in _plan.blocks:
		_live.append({ "state": State.WHOLE, "timer": 0.0, "body": null, "by": 0 })
	_build_crater()
	if has_mutation(BLACKOUT) and not NetworkManager.is_dedicated_server():
		_lights_out()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var pos := _free_start(TAU * i / p_players.size())
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	for id in p_players:
		_avatars.get_avatar(id).jump_factor = JUMP_FACTOR
		_stand[id] = [-1, 0.0, 0.0]
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D:
		var avatar := _avatars.get_avatar(id)
		return avatar.character if avatar and _alive.has(id) else null # Verbrannte zeigt es nicht
	var own := _avatars.local_avatar
	if own and own.bot:
		make_bot(own)
	if NetworkManager.is_dedicated_server():
		return
	_camera = ThirdPersonCamera.new()
	_camera.collide_with_level = false
	_camera.distance = 8.0
	_camera.pitch = -0.45
	add_child(_camera)
	_camera.target = own if own else _avatars.get_avatar(p_players[0])
	if own:
		_camera.yaw = own.facing
	_camera.snap_to_target()
	_lava_sound = Sfx.loop("lava", self)
	_build_hud()

func _lights_out() -> void:
	$Sun.visible = false
	var world: WorldEnvironment = $WorldEnvironment
	# Eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
	var env: Environment = world.environment.duplicate()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.006, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.6)
	env.ambient_light_energy = 0.42
	env.fog_light_color = Color(0.1, 0.03, 0.02)
	world.environment = env
	# Die Unterseiten glimmen nur noch, sonst sähe man jeden Block sofort
	_glow_mat.albedo_color = Color(0.25, 0.08, 0.03)
	_glow_mat.emission_energy_multiplier = 0.3
	_lava_light.light_energy = 7.0
	_lava_light.omni_range = 30.0
	(_lava.material_override as ShaderMaterial).set_shader_parameter("glow_energy", 3.4)


## Startplatz in dieser Richtung: möglichst 9 m von der Mitte, aber nicht unter einem Block.
func _free_start(angle: float) -> Vector3:
	var dir := Vector3(cos(angle), 0, sin(angle))
	for step: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0, 5.0, 6.0]:
		var pos := dir * (9.0 + step)
		var free := true
		for index in _plan.levels[1] + _plan.levels[2]:
			var b: Dictionary = _plan.blocks[index]
			var size: Vector2 = b["size"]
			if absf(b["pos"].x - pos.x) < size.x / 2.0 + 0.6 and absf(b["pos"].z - pos.z) < size.y / 2.0 + 0.6:
				free = false
				break
		if free:
			return pos + Vector3(0, 0.05, 0)
	return dir * 9.0 + Vector3(0, 0.05, 0)


func start() -> void:
	_running = true
	MinigameMusic.play(self, MinigameMusic.JUMP)
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id) and not _game_over:
		_eliminate([id])
	_alive.erase(id)
	_on_player_gone(id)
	rpc_clients(&"_rpc_player_left", id)


func _on_player_gone(id: int) -> void:
	_alive.erase(id)
	_stand.erase(id)
	_flights.erase(_avatars.get_avatar(id))
	_avatars.remove(id)


func force_finish() -> void:
	if _finale.finish_now():
		return
	_end_game()
	_finale.finish_now()


func _physics_process(delta: float) -> void:
	# Erst ab „Los!“, nicht ab dem Laden: Sonst stünden die bewegten Blöcke auf jedem Rechner woanders
	if _running:
		_clock += delta
	for index in _movers:
		(_live[index]["body"] as Node3D).position = _plan.top(index, _clock) - Vector3(0, BLOCK_THICKNESS / 2.0, 0)
	for index in _busy:
		var body: Node3D = _live[index]["body"]
		if body and _live[index]["state"] == State.CRACKING: # Wackeln vor dem Einbrechen
			(body.get_node("Visual") as Node3D).position = Vector3(randf_range(-0.06, 0.06), randf_range(-0.03, 0.03), randf_range(-0.06, 0.06))
	if _plan:
		_fly_tick(delta)
		_build_tick(2, true)


func _process(delta: float) -> void:
	if _running:
		_elapsed += delta
		_bump_tick()
		if not is_server(): # der Server rechnet in _server_tick, hier läuft die Lava bis zur nächsten Meldung weiter
			var fix := _flow_error * minf(1.0, delta * 4.0)
			_flow_error -= fix
			_flow.height += _flow.rate * delta + fix
	if is_server() and _running:
		_server_tick(delta)
	_things_tick(delta)
	var lava_y := _flow.height
	if _lava:
		_lava.position.y = lava_y
		_lava_light.position.y = lava_y + 3.0
	if _camera == null:
		return
	if _lava_sound and is_instance_valid(_camera.target):
		var height := maxf(0.0, _camera.target.global_position.y - lava_y)
		_lava_sound.volume_db = lerpf(-9.0, -28.0, minf(height / 12.0, 1.0))
	_update_camera()
	_crater.follow(lava_y, _camera.global_position.y, delta)
	_update_hud()


# --- Schubsen ------------------------------------------------------------------------

## Lokal: läuft die eigene Figur in eine andere hinein, meldet sie einen Stupser.
func _bump_tick() -> void:
	var now := Time.get_ticks_msec()
	for own_id in _alive:
		var own := _avatars.get_avatar(own_id)
		if own == null or not own.is_local or _flights.has(own):
			continue
		var vel := Vector3(own.velocity.x, 0, own.velocity.z)
		if vel.length() < BUMP_MIN_SPEED:
			continue
		for id in _alive:
			if id == own_id or now < int(_bump_ready.get([own_id, id], 0)) or _same_team(id, own_id):
				continue
			var other := _avatars.get_avatar(id)
			if other == null:
				continue
			var offset := other.global_position - own.global_position
			if absf(offset.y) > 1.0:
				continue
			offset.y = 0.0
			if offset.length() > BUMP_DISTANCE or offset.length() < 0.01:
				continue
			if vel.normalized().dot(offset.normalized()) < 0.3:
				continue # nur wer auf den anderen zuläuft
			_bump_ready[[own_id, id]] = now + int(BUMP_COOLDOWN * 1000.0)
			var dir := (offset.normalized() + vel.normalized()).normalized()
			if is_server():
				_server_bump(own_id, id, dir)
			else:
				_rpc_bump.rpc_id(1, id, dir)


func _same_team(a: int, b: int) -> bool:
	return is_team_mode() and get_team_of(a) == get_team_of(b)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_bump(victim: int, dir: Vector3) -> void:
	if is_server():
		_server_bump(get_sender_id(), victim, dir)


func _server_bump(attacker: int, victim: int, dir: Vector3) -> void:
	if not _running or not _alive.has(attacker) or not _alive.has(victim) or attacker == victim or _same_team(attacker, victim):
		return
	var a := _avatars.get_avatar(attacker)
	var v := _avatars.get_avatar(victim)
	if a == null or v == null or a.global_position.distance_to(v.global_position) > 2.5:
		return
	dir.y = 0.0
	if not dir.is_finite() or dir.length() < 0.1:
		return
	# Abklingzeit auch hier prüfen (etwas großzügiger wegen schwankender Laufzeiten)
	if not NetworkManager.allow_request(attacker, "bump_%d" % victim, int((BUMP_COOLDOWN - 0.2) * 1000.0)):
		return
	_push(victim, dir.normalized() * BUMP_SPEED + Vector3.UP * BUMP_UP)


func _push(victim: int, impulse: Vector3) -> void:
	_on_pushed(victim, impulse)
	rpc_clients(&"_rpc_pushed", victim, impulse)


@rpc("authority", "call_remote", "reliable")
func _rpc_pushed(victim: int, impulse: Vector3) -> void:
	_on_pushed(victim, impulse)


func _on_pushed(victim: int, impulse: Vector3) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar == null:
		return
	Sfx.play_at("rempler", avatar.global_position, -8.0, 8.0)
	if avatar.is_local and _alive.has(victim) and not _flights.has(avatar):
		avatar.knockback(impulse)


# --- Stampfen ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	if event.is_action_pressed("primary") and _avatars.local_avatar:
		stomp(_avatars.local_avatar)


## Eine eigene Figur tritt den Block unter sich los (Taste oder Bot).
func stomp(avatar: PlayerAvatar) -> void:
	var id := avatar.player_id
	if not _running or not _alive.has(id) or not avatar.is_on_floor() or stomp_left(id) > 0.0:
		return
	var index := _plan.under(avatar.global_position, _clock)
	if index < 0:
		return
	if is_server():
		_server_stomp(id, index)
	else:
		_rpc_stomp.rpc_id(1, index)


func stomp_left(id: int) -> float:
	return maxf(0.0, float(_stomp_ready.get(id, 0.0)) - _elapsed)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_stomp(index: int) -> void:
	if is_server():
		_server_stomp(get_sender_id(), index)


func _server_stomp(id: int, index: int) -> void:
	if not _running or not _alive.has(id) or index < _cleared or index >= _built or stomp_left(id) > 0.0:
		return
	if _live[index]["state"] != State.WHOLE or _geyser.get("block", -1) == index:
		return
	# Nur der Block unter ihm; etwas Spielraum, weil die Meldung unterwegs war und er schon abspringen darf
	var offset := _avatars.get_raw_position(id) - _plan.top(index, _clock)
	var size: Vector2 = _plan.blocks[index]["size"]
	if absf(offset.y) > 1.5 or absf(offset.x) > size.x / 2.0 + 1.2 or absf(offset.z) > size.y / 2.0 + 1.2:
		return
	_live[index]["by"] = id
	_on_stomp(id, index)
	rpc_clients(&"_rpc_stomped", id, index)
	_set_block(index, State.CRACKING, CRACK_TIME)


@rpc("authority", "call_remote", "reliable")
func _rpc_stomped(id: int, index: int) -> void:
	_on_stomp(id, index)


func _on_stomp(id: int, index: int) -> void:
	_stomp_ready[id] = _elapsed + STOMP_COOLDOWN
	var at := _plan.top(index, _clock)
	Sfx.play_at("landung", at, 0.0, 14.0, 0.05, 0.7)
	if _fx:
		_fx.ring(at + Vector3(0, 0.05, 0), Color(1.0, 0.6, 0.2), 2.4)
	var avatar := _avatars.get_avatar(id)
	if avatar == null or _camera == null:
		return
	avatar.forced_anim = "crouch"
	var tween := create_tween()
	tween.tween_interval(0.18)
	tween.tween_callback(func() -> void:
		var figure := _avatars.get_avatar(id) # kann inzwischen gegangen sein
		if figure and not _game_over:
			figure.forced_anim = "")
	if avatar == _camera.target:
		_camera.kick(0.35)


## Nur Server: Der losgetretene Block ist ab. Sein Brocken fliegt auf den nächsten Gegner darunter.
func _launch_boulder(index: int, by: int) -> void:
	var from := _plan.top(index, _clock)
	var best := -1
	var best_distance := INF
	for id in _alive:
		if id == by or _same_team(id, by):
			continue
		var pos := _avatars.get_raw_position(id)
		var down := from.y - pos.y
		var flat := Vector2(pos.x - from.x, pos.z - from.z).length()
		if down < 0.6 or down > BOULDER_DOWN or flat > BOULDER_REACH or flat + down >= best_distance:
			continue
		best = id
		best_distance = flat + down
	if best < 0:
		return
	var target := _avatars.get_raw_position(best)
	target.y = float(_stand[best][2]) # auf den Block unter ihm, auch wenn er gerade springt
	_on_boulder(from, target, by)
	rpc_clients(&"_rpc_boulder", from, target, by)


@rpc("authority", "call_remote", "reliable")
func _rpc_boulder(from: Vector3, target: Vector3, by: int) -> void:
	_on_boulder(from, target, by)


func _on_boulder(from: Vector3, target: Vector3, by: int) -> void:
	var boulder := { "from": from, "target": target, "left": BOULDER_TIME, "by": by, "node": null, "marker": null }
	if _camera:
		boulder["node"] = _crater.boulder(from)
		boulder["marker"] = _crater.marker(target, BOULDER_RADIUS)
	_boulders.append(boulder)


func _boulder_lands(boulder: Dictionary) -> void:
	var at: Vector3 = boulder["target"]
	for key: String in ["node", "marker"]:
		if is_instance_valid(boulder[key]):
			boulder[key].queue_free()
	Sfx.play_at("faellt", at, 0.0, 14.0)
	if _fx:
		_fx.splinters(at + Vector3(0, 0.3, 0), Color(0.5, 0.34, 0.26), 22, 1.1)
		_fx.dust(at, 1.5, Color(0.7, 0.5, 0.4))
	if not is_server() or not _running:
		return
	for id in _alive.duplicate():
		if id == boulder["by"] or _same_team(id, boulder["by"]):
			continue
		var offset := _avatars.get_raw_position(id) - at
		if absf(offset.y) > 1.6 or Vector2(offset.x, offset.z).length() > BOULDER_RADIUS:
			continue
		offset.y = 0.0
		if offset.length() < 0.2: # Volltreffer: in Flugrichtung
			offset = at - (boulder["from"] as Vector3)
			offset.y = 0.0
		if offset.length() < 0.1:
			offset = Vector3.RIGHT
		_push(id, offset.normalized() * BOULDER_PUSH + Vector3.UP * 3.0)


## Brocken und Geysir auf jedem Rechner weiterbewegen
func _things_tick(delta: float) -> void:
	for i in range(_boulders.size() - 1, -1, -1):
		var boulder := _boulders[i]
		boulder["left"] -= delta
		if boulder["left"] <= 0.0:
			_boulders.remove_at(i)
			_boulder_lands(boulder)
		elif is_instance_valid(boulder["node"]):
			var t := 1.0 - float(boulder["left"]) / BOULDER_TIME
			var node: Node3D = boulder["node"]
			node.global_position = (boulder["from"] as Vector3).lerp(boulder["target"], t) + Vector3.UP * (1.8 * 4.0 * t * (1.0 - t))
			node.rotation += Vector3(7.0, 3.0, 0) * delta
			(boulder["marker"] as Node3D).scale = Vector3.ONE * (1.0 + 0.08 * sin(t * 25.0))
	if not _geyser.is_empty():
		_geyser["left"] -= delta
		if is_instance_valid(_geyser["node"]):
			_crater.simmer(_geyser["node"], 1.0 - clampf(_geyser["left"] / GEYSER_WARN, 0.0, 1.0))


# --- Geysir ----------------------------------------------------------------------------

## Nur Server: Liegt jemand weit zurück, bricht ein Geysir auf einem Block in seiner Nähe aus, knapp über der Lava.
func _geyser_tick() -> void:
	if not _geyser.is_empty():
		if _geyser["left"] <= 0.0:
			_burst_geyser()
		return
	if _elapsed < _geyser_next or _alive.is_empty():
		return
	_geyser_next = _elapsed + 1.0 # nichts Passendes: gleich noch einmal
	var last: int = _alive[0]
	for id in _alive:
		if float(_stand[id][2]) < float(_stand[last][2]):
			last = id
	var highest := _highest()
	var low := float(_stand[last][2])
	# Allein zählt nur, wie nah die Lava ist
	if low > highest - GEYSER_BEHIND and not (players.size() == 1 and low < _flow.height + 3.5):
		return
	var pos := _avatars.get_raw_position(last)
	var safe := _flow.height + maxf(_flow.rate, 0.2) * GEYSER_WARN + 0.6
	var best := -1
	var best_distance := INF
	for index in range(_cleared, _built):
		var top: Vector3 = _plan.blocks[index]["pos"]
		if _plan.blocks[index]["kind"] != "static" or _live[index]["state"] != State.WHOLE or top.y < safe or top.y > safe + 4.0 \
				or top.y > pos.y + Plan.RISE_MAX or top.y < pos.y - 3.0:
			continue
		var distance := Vector2(top.x - pos.x, top.z - pos.z).length() + (2.5 if index == _stand[last][0] else 0.0)
		if distance < best_distance and distance < 8.0 and _geyser_goal(index, highest) >= 0:
			best_distance = distance
			best = index
	if best < 0:
		return
	var goal := _geyser_goal(best, highest)
	_on_geyser(best, goal)
	rpc_clients(&"_rpc_geyser", best, goal)


## Höchster fester Block, zu dem der Geysir auf index trägt; nie über den Höchsten hinaus
func _geyser_goal(index: int, highest: float) -> int:
	var from: Vector3 = _plan.blocks[index]["pos"]
	var limit := from.y + GEYSER_RISE
	if players.size() > 1:
		limit = minf(limit, highest)
	for level in range(mini(_plan.blocks[index]["level"] + 9, Plan.LEVELS), _plan.blocks[index]["level"] + 2, -1):
		for goal in _plan.levels[level]:
			var to: Vector3 = _plan.blocks[goal]["pos"]
			if goal < _built and to.y <= limit and _plan.blocks[goal]["kind"] == "static" and _live[goal]["state"] == State.WHOLE \
					and Vector2(to.x - from.x, to.z - from.z).length() < 9.0:
				return goal
	return -1


@rpc("authority", "call_remote", "reliable")
func _rpc_geyser(index: int, goal: int) -> void:
	_on_geyser(index, goal)


func _on_geyser(index: int, goal: int) -> void:
	if index < 0 or index >= _built or goal < 0 or goal >= _plan.blocks.size():
		return
	var node: Node3D = null
	if _camera:
		node = _crater.vent(_plan.blocks[index]["pos"], _plan.blocks[index]["size"])
		Sfx.play_at("druck", _plan.blocks[index]["pos"], 2.0, 16.0)
	_geyser = { "block": index, "target": goal, "left": GEYSER_WARN, "node": node }


func _burst_geyser() -> void:
	var index: int = _geyser["block"]
	var riders: Array[int] = []
	for id in _alive:
		if _plan.under(_avatars.get_raw_position(id), _clock, 0.3) == index:
			riders.append(id)
	_on_geyser_burst(riders)
	rpc_clients(&"_rpc_geyser_burst", riders)
	_geyser_next = _elapsed + GEYSER_PAUSE
	_live[index]["by"] = 0
	_set_block(index, State.GONE, REGROW_TIME)


@rpc("authority", "call_remote", "reliable")
func _rpc_geyser_burst(riders: Array) -> void:
	var typed: Array[int] = []
	typed.assign(riders)
	_on_geyser_burst(typed)


func _on_geyser_burst(riders: Array[int]) -> void:
	if _geyser.is_empty():
		return
	var from: Vector3 = _plan.blocks[_geyser["block"]]["pos"]
	var to: Vector3 = _plan.blocks[_geyser["target"]]["pos"]
	if is_instance_valid(_geyser["node"]):
		_geyser["node"].queue_free()
	_geyser = {}
	if _camera:
		_crater.fountain(from, maxf(to.y - from.y, 4.0))
		Sfx.play_at("boost", from, 3.0, 20.0)
		_fx.ring(from, Color(1.0, 0.7, 0.3), 3.0)
	for id in riders:
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.is_local and _alive.has(id):
			_send_flying(avatar, to)


func _send_flying(avatar: PlayerAvatar, to: Vector3) -> void:
	var rise := maxf(to.y - avatar.global_position.y, 0.0) + GEYSER_APEX
	var speed := sqrt(2.0 * PlayerAvatar.GRAVITY * rise)
	avatar.knockback(Vector3.UP * speed)
	avatar.collision_mask = 0 # auf dem Weg nach oben durch die Blöcke hindurch
	_flights[avatar] = { "target": to, "left": speed / PlayerAvatar.GRAVITY + sqrt(2.0 * GEYSER_APEX / PlayerAvatar.GRAVITY) }


## Eigene Figuren im Geysirflug kommen über dem Zielblock herunter.
func _fly_tick(delta: float) -> void:
	for avatar: PlayerAvatar in _flights.keys():
		if not is_instance_valid(avatar):
			_flights.erase(avatar)
			continue
		var flight: Dictionary = _flights[avatar]
		flight["left"] -= delta
		if avatar.velocity.y <= 0.0:
			avatar.collision_mask = 1
		if flight["left"] <= -0.1 or avatar.collision_mask == 1 and avatar.is_on_floor():
			_flights.erase(avatar)
			continue
		var way: Vector3 = (flight["target"] as Vector3) - avatar.global_position
		var left := maxf(flight["left"], 0.05)
		avatar.velocity.x = clampf(way.x / left, -20.0, 20.0)
		avatar.velocity.z = clampf(way.z / left, -20.0, 20.0)


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_stand_tick(delta)
	_flow.advance(delta, _elapsed, _pursued())
	_send_left -= delta
	if _send_left <= 0.0:
		_send_left = LAVA_SEND
		rpc_clients(&"_rpc_lava", _elapsed, _flow.height, _flow.rate)
	if _elapsed >= Lava.ERUPTION and not _erupted:
		_on_eruption()
		rpc_clients(&"_rpc_eruption")
	var burnt: Array[int] = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.global_position.y < _flow.height - 0.15:
			burnt.append(id)
	if not burnt.is_empty():
		_eliminate(burnt)
	_blocks_tick(delta)
	_geyser_tick()
	var over := _alive.is_empty() if players.size() == 1 else _alive_groups() <= 1
	if over or _elapsed >= TIME_LIMIT:
		_end_game()


## Höhe des Blocks, auf dem der Höchste zuletzt stand (Sprünge zählen nicht)
func _highest() -> float:
	var highest := 0.0
	for id in _alive:
		highest = maxf(highest, _stand[id][2])
	return highest


## Dieser Höhe folgt die Lava: anfangs der Mitte des Feldes, damit ein früher Sturz nicht gleich das Aus ist, bald dem Höchsten
func _pursued() -> float:
	if _alive.is_empty():
		return 0.0
	var sum := 0.0
	for id in _alive:
		sum += float(_stand[id][2])
	return lerpf(sum / _alive.size(), _highest(), Lava.focus(_elapsed))


## Wer steht wo und wie lange schon? Zu lange auf demselben Block: Er bricht. Auf der Stelle hüpfen hilft nicht.
func _stand_tick(delta: float) -> void:
	for id in _alive:
		var pos := _avatars.get_raw_position(id)
		var stand: Array = _stand[id]
		var index := _plan.under(pos, _clock)
		if index < 0:
			if pos.y < 0.3:
				_stand[id] = [-1, 0.0, 0.0]
			elif stand[0] >= 0:
				stand[1] += delta
			continue
		if index != stand[0]:
			_stand[id] = [index, 0.0, _plan.blocks[index]["pos"].y]
			stand = _stand[id]
		stand[1] += delta
		if _live[index]["state"] != State.WHOLE or _geyser.get("block", -1) == index:
			continue
		if _plan.blocks[index]["kind"] == "crumble":
			_set_block(index, State.CRACKING, CRUMBLE_TIME)
		elif stand[1] >= HOLD_TIME:
			_set_block(index, State.CRACKING, CRACK_TIME)


## Gebrochene Blöcke: wackeln, fallen, nach REGROW_TIME wieder da.
func _blocks_tick(delta: float) -> void:
	for index: int in _busy.duplicate():
		var live := _live[index]
		live["timer"] -= delta
		if live["timer"] > 0.0:
			continue
		if live["state"] == State.CRACKING:
			var by: int = live["by"]
			live["by"] = 0
			_set_block(index, State.GONE, REGROW_TIME)
			if by != 0:
				_launch_boulder(index, by)
		else:
			_set_block(index, State.WHOLE, 0.0)


## Nur Server: neuer Zustand eines Blocks, auch für alle anderen
func _set_block(index: int, state: State, seconds: float) -> void:
	_live[index]["timer"] = seconds
	_on_block(index, state)
	rpc_clients(&"_rpc_block", index, state)


@rpc("authority", "call_remote", "reliable")
func _rpc_block(index: int, state: int) -> void:
	_on_block(index, state)


func _on_block(index: int, state: int) -> void:
	if index < 0 or index >= _live.size():
		return
	var live := _live[index]
	live["state"] = state
	_busy.erase(index)
	if state != State.WHOLE:
		_busy.append(index)
	_show_block(index)


## Bild und Kollision eines Blocks passend zu seinem Zustand
func _show_block(index: int) -> void:
	var body: PhysicsBody3D = _live[index]["body"]
	if body == null:
		return
	var state: int = _live[index]["state"]
	var visual: Node3D = body.get_node("Visual")
	visual.position = Vector3.ZERO
	body.collision_layer = 0 if state == State.GONE else 1
	if _camera == null:
		return
	_crater.show_cracks(visual, _plan.blocks[index], state == State.CRACKING)
	match state:
		State.CRACKING:
			Sfx.play_at("broeckeln", body.global_position, -8.0, 6.0)
			_fx.dust(body.global_position, 1.0, Color(0.85, 0.66, 0.46))
		State.GONE:
			Sfx.play_at("faellt", body.global_position, -10.0, 6.0)
			_fx.splinters(body.global_position, Color(0.8, 0.56, 0.36), 16, 0.9)
			var tween := visual.create_tween()
			tween.tween_property(visual, "position:y", -3.0, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tween.parallel().tween_property(visual, "scale", Vector3.ONE * 0.6, 0.6)
			tween.tween_callback(func() -> void: visual.visible = _live[index]["state"] != State.GONE)
		State.WHOLE:
			_grow_in(visual)


func _grow_in(visual: Node3D) -> void:
	visual.visible = true
	visual.scale = Vector3.ONE * 0.2
	visual.create_tween().tween_property(visual, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _alive_groups() -> int:
	if not is_team_mode():
		return _alive.size()
	var alive_teams := {}
	for id in _alive:
		alive_teams[get_team_of(id)] = true
	return alive_teams.size()


func _eliminate(ids: Array[int]) -> void:
	for id in ids:
		_out_time[id] = _elapsed
		NetworkManager.log_info("Bodenlava: %s ist raus (%.1f s)" % [get_player_name(id), _elapsed])
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game() -> void:
	if _game_over or not is_server():
		return
	# Wer raus ist, zählt nach Zeit; wer am Schluss noch klettert, liegt davor und zählt nach Höhe
	var score := {}
	var spots := {}
	var height := 0.0
	for id in players:
		if _alive.has(id):
			score[id] = 1000.0 + snappedf(_stand[id][2], 0.1)
			spots[id] = _safe_spot(id)
			height = maxf(height, _stand[id][2])
		else:
			score[id] = float(_out_time.get(id, 0.0))
	NetworkManager.log_info("Bodenlava: Ende nach %.1f s, %d übrig, Lava bei %.1f m, Höchster bei %.1f m" % [_elapsed, _alive.size(), _flow.height, height])
	_on_game_over(spots)
	rpc_clients(&"_rpc_game_over", spots)
	var ranking: Array
	if is_team_mode():
		# Ein Team ist so gut wie sein Mitglied, das am längsten durchhält.
		ranking = make_team_ranking(teams.map(func(team: Array) -> float:
			return team.map(func(id: int) -> float: return score[id]).max()))
	else:
		ranking = make_ranking(score)
	if height > 0.0:
		_finale.play(ranking, Loc.msg("in %d Metern Höhe", [roundi(height)]))
	else:
		_finale.play(ranking, Loc.msg_n("nach %d Sekunde", "nach %d Sekunden", roundi(_elapsed)))


## Block, auf dem der Sieger beim Schlussbild sicher steht (-1: er bleibt, wo er ist)
func _safe_spot(id: int) -> int:
	var last: int = _stand[id][0]
	if last >= 0 and _plan.blocks[last]["pos"].y > _flow.height + 0.4:
		return last
	var pos := _avatars.get_raw_position(id)
	var best := -1
	for index in range(_cleared, _built):
		var top: Vector3 = _plan.blocks[index]["pos"]
		if top.y > _flow.height + 0.6 and (best < 0 or top.distance_to(pos) < (_plan.blocks[best]["pos"] as Vector3).distance_to(pos)):
			best = index
	return best


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_lava(time: float, height: float, rate: float) -> void:
	if _game_over:
		return
	if absf(time - _elapsed) > 0.4:
		_elapsed = time
	_flow.rate = rate
	_flow_error = height - _flow.height
	if absf(_flow_error) > 1.0:
		_flow.height = height
		_flow_error = 0.0


@rpc("authority", "call_remote", "reliable")
func _rpc_eruption() -> void:
	_on_eruption()


func _on_eruption() -> void:
	_erupted = true
	if _camera == null:
		return
	Sfx.play("gong", -4.0, 0.0, self)
	Sfx.play("explosion", -8.0, 0.0, self)
	_camera.kick(0.9, 4.0)
	_crater.erupt()
	_say("AUSBRUCH!\nWer oben ist, gewinnt!", 2.2)


@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_gone(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(spots: Dictionary) -> void:
	_on_game_over(spots)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		_add_feed(tr("%s ist in der Lava gelandet!") % get_player_name(id))
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		_flights.erase(avatar)
		if _camera:
			_burst(avatar.global_position + Vector3(0, 0.5, 0))
			Sfx.play_at("zischen", avatar.global_position, -3.0, 15.0)
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			if avatar == _avatars.local_avatar:
				_say("Verbrannt! Du schaust jetzt zu.", 3.5)


## Meldung in der Mitte, die nach einer Weile wieder verschwindet
func _say(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void:
		if _center_label.text == text:
			_center_label.text = "")


## spots: wer noch dabei ist -> Block, auf dem er beim Schlussbild steht
func _on_game_over(spots: Dictionary) -> void:
	_running = false
	_game_over = true
	_flights.clear()
	for boulder in _boulders: # nichts davon soll ins Schlussbild ragen
		for key: String in ["node", "marker"]:
			if is_instance_valid(boulder[key]):
				boulder[key].queue_free()
	_boulders.clear()
	if is_instance_valid(_geyser.get("node")):
		_geyser["node"].queue_free()
	_geyser = {}
	if _center_label:
		_center_label.text = ""
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.collision_mask = 1 if avatar.is_local else 0
	for id: int in spots:
		var index: int = spots[id]
		if index < 0 or index >= _live.size():
			continue
		if _live[index]["state"] != State.WHOLE:
			_on_block(index, State.WHOLE)
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.is_local and _plan.under(avatar.global_position, _clock) != index:
			avatar.teleport(_plan.top(index, _clock) + Vector3(0, 0.05, 0), avatar.facing)


# --- Kamera, Zuschauen, Bot ------------------------------------------------------------

func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _camera.yaw
	if own and _alive.has(own.player_id) or _alive.is_empty() or _game_over:
		return
	# Zuschauen: Q/E wechseln
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var id := _alive[posmod(_spectate_index, _alive.size())]
	var target := _avatars.get_avatar(id)
	show_spectating(id)
	if target and _camera.target != target:
		_camera.target = target


## Lässt eine eigene Figur vom Bot steuern (--bot, Messläufe).
func make_bot(avatar: PlayerAvatar) -> Bot:
	var bot := Bot.new(_plan, randi())
	avatar.bot = true
	avatar.bot_brain = func(pos: Vector3) -> Vector2:
		var way := bot.steer(pos, avatar.velocity, avatar.is_on_floor(), _clock, get_physics_process_delta_time(), _is_broken,
				_geyser.get("block", -1), _is_chased(avatar.player_id, pos))
		avatar.bot_wants_jump = bot.wants_jump
		if bot.wants_stomp:
			stomp(avatar)
		return way
	return bot


func _is_broken(index: int) -> bool:
	return _live[index]["state"] != State.WHOLE


func _is_chased(id: int, pos: Vector3) -> bool:
	return _alive.any(func(other: int) -> bool:
		if other == id or _same_team(id, other) or _avatars.get_avatar(other) == null:
			return false
		var offset := _avatars.get_avatar(other).global_position - pos
		return offset.y < -0.5 and offset.y > -6.0 and Vector2(offset.x, offset.z).length() < 8.0)


# --- Krater -----------------------------------------------------------------------------

func _build_crater() -> void:
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(0.7, 0.2, 0.06)
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color(1, 0.3, 0.06)
	_glow_mat.emission_energy_multiplier = 0.8
	var stone := SurfaceMaterial.make(Color(0.24, 0.2, 0.2), SurfaceMaterial.Kind.STONE)
	_crater = Crater.new()
	add_child(_crater)
	_crater.build(has_mutation(BLACKOUT), $WorldEnvironment, GameManager.round_seed)
	# Kraterboden
	_static_box(Vector3(0, -0.5, 0), Vector3(54.0, 1.0, 54.0), stone)
	# Unsichtbarer Ring vor der Wand, auch über dem Rand; das Bild dazu ist die zerklüftete Wand aus krater.gd
	var tall := Plan.LEVELS * Plan.LEVEL_HEIGHT + 20.0
	for i in 28:
		var a := TAU * i / 28.0
		var body := _static_box(Vector3(cos(a) * 27.0, tall / 2.0 - 2.0, sin(a) * 27.0), Vector3(7.0, tall, 6.4), null)
		body.rotation.y = -a
	_build_tick(_plan.blocks.size(), false)
	if is_server():
		NetworkManager.log_info("Bodenlava: Saat %d, %d Blöcke auf %d Ebenen" % [GameManager.round_seed, _plan.blocks.size(), Plan.LEVELS])
	# Lava
	_lava = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(58.0, 58.0)
	plane.subdivide_width = 50
	plane.subdivide_depth = 50
	_lava.mesh = plane
	var lava_mat := ShaderMaterial.new()
	lava_mat.shader = LavaShader
	_lava.material_override = lava_mat
	_lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lava.position.y = Lava.START_Y
	_world.add_child(_lava)
	_lava_light = OmniLight3D.new()
	_lava_light.light_color = Color(1.0, 0.45, 0.15)
	_lava_light.light_energy = 4.0
	_lava_light.omni_range = 26.0
	_lava_light.omni_attenuation = 1.2
	_world.add_child(_lava_light)


## Der Krater wächst mit: Neue Blöcke entstehen über dem Höchsten, verschluckte verschwinden. Höchstens count auf einmal,
## damit es nie ruckelt.
func _build_tick(count: int, animated: bool) -> void:
	var highest := 0.0
	for avatar: PlayerAvatar in _avatars.avatars.values():
		highest = maxf(highest, avatar.global_position.y)
	while count > 0 and _built < _plan.blocks.size() and _plan.blocks[_built]["pos"].y < highest + VIEW_UP:
		_build_block(_built, animated)
		_built += 1
		count -= 1
	while _cleared < _built and _plan.blocks[_cleared]["pos"].y < _flow.height - 3.0:
		(_live[_cleared]["body"] as Node3D).queue_free()
		_live[_cleared]["body"] = null
		_movers.erase(_cleared)
		_busy.erase(_cleared)
		_cleared += 1


func _build_block(index: int, animated: bool) -> void:
	var b: Dictionary = _plan.blocks[index]
	var body: PhysicsBody3D
	if b["kind"] == "move":
		var anim := AnimatableBody3D.new()
		anim.sync_to_physics = true
		body = anim
		_movers.append(index)
	else:
		body = StaticBody3D.new()
	body.position = _plan.top(index, _clock) - Vector3(0, BLOCK_THICKNESS / 2.0, 0)
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	if not NetworkManager.is_dedicated_server():
		_crater.dress_block(visual, b, BLOCK_THICKNESS, _glow_mat)
	var shape := BoxShape3D.new()
	shape.size = Vector3(b["size"].x, BLOCK_THICKNESS, b["size"].y)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	_live[index]["body"] = body
	if animated and _camera:
		_grow_in(visual)


func _static_box(center: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	if mat:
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


func _burst(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = 30
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -14, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.0, 1.2, 0.3)
	mesh.material = mat
	p.mesh = mesh
	_world.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := create_tween()
	tween.tween_interval(1.5)
	tween.tween_callback(p.queue_free)


# --- HUD -------------------------------------------------------------------------------

func _build_hud() -> void:
	_fx = Fx.of(self)
	var kit := HudKit.make(self)
	_clock_widget = HudKit.Clock.new("Bodenlava")
	kit.add(_clock_widget, HudKit.TOP)
	_heads = HudKit.Heads.new()
	_heads.head = 34.0
	_heads.max_width = 460.0
	kit.add(_heads, HudKit.TOP, Vector2(0, 78))
	_gauge = LavaHud.Gauge.new()
	kit.add(_gauge, HudKit.LEFT)
	_stomp_ring = HudKit.Ring.new(&"bomb", &"primary", Color(1.0, 0.6, 0.35))
	kit.add(_stomp_ring, HudKit.BOTTOM_RIGHT)
	_stomp_ring.visible = _avatars.local_avatar != null
	_center_label = _label(48, Color(1, 0.85, 0.4))
	PartyTheme.make_title(_center_label, 44)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -130)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # mehrere Sieger mit langen Namen
	_hud.add_child(_center_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -40)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-420, 20)
	_feed.custom_minimum_size = Vector2(400, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _update_hud() -> void:
	var waiting := _elapsed < Lava.GRACE
	if not _game_over:
		# Erst der Vorsprung bis zur Lava, danach die Restzeit
		_clock_widget.set_caption(tr("Lava kommt") if waiting else tr("Höhe zählt!") if _erupted else tr("noch %d dabei") % _alive.size())
		_clock_widget.set_time(Lava.GRACE - _elapsed if waiting else TIME_LIMIT - _elapsed)
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _alive.has(id)))
	_stomp_ring.set_cooldown(stomp_left(local_id()), STOMP_COOLDOWN)
	_stomp_ring.set_enabled(_alive.has(local_id()))
	_hint_label.text = _hint()
	var dots: Array = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			dots.append([avatar.global_position.y, NetworkManager.get_player_color(id), id == local_id()])
	_gauge.set_state(_flow.height, dots)


## Hinweis unten: das Dringendste zuerst
func _hint() -> String:
	var own := _avatars.local_avatar
	if _game_over or own == null:
		return ""
	if not _alive.has(local_id()):
		return Keybinds.fill(tr("{spectate_prev}/{spectate_next}: anderen zuschauen"))
	var pos := own.global_position
	for boulder in _boulders:
		if (boulder["target"] as Vector3).distance_to(pos) < BOULDER_RADIUS + 0.8:
			return "Weg da, ein Brocken fliegt auf dich!"
	var index := _plan.under(pos, _clock)
	if index >= 0 and _live[index]["state"] == State.CRACKING:
		return "Dein Block bricht, spring weiter!"
	if not _geyser.is_empty() and _running:
		if index == _geyser["block"]:
			return "Bleib drauf, gleich schleudert er dich hoch!"
		var vent: Vector3 = _plan.blocks[_geyser["block"]]["pos"]
		if vent.y < pos.y + 2.0 and vent.distance_to(pos) < 9.0:
			return "Geysir! Spring auf den glühenden Block, er schleudert dich hoch."
	if _running and _flow.height > 0.0 and pos.y - _flow.height < 1.6:
		return "Die Lava ist direkt unter dir!"
	if _elapsed < 7.0:
		return Keybinds.fill(tr("{move} laufen · {jump} springen · {look}: Kamera"))
	if _elapsed < 15.0:
		return Keybinds.fill(tr("{primary}: stampfen, dein Block bricht ab und fliegt auf den Nächsten unter dir"))
	return ""


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color(1, 0.75, 0.5))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text = text
	_feed.add_child(label)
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
