extends Minigame
## Piratenschiffe: Jede Mannschaft segelt ein eigenes Schiff. Einer steuert, die anderen laden die
## Kanonen an der Bordwand und zielen mit der Breitseite. Liegt ein Gegner längsseits, kann man
## hinüberschwingen (entern) und seine Truhe plündern, bis man über Bord geworfen wird.
## Gold gibt es für die Schatzbucht um die Insel (nur wer allein drin liegt), für Treffer, für
## versenkte Schiffe (mit Beute) und für treibende Truhen. In den letzten 30 Sekunden zählt die
## Bucht doppelt. Mehr Gold = besserer Platz.
##
## Mannschaften: Teams des Frameworks; sonst (ungerade Spielerzahl) teilt das Spiel selbst ein
## (schiff_rules.gd, make_crews), bis 3 Spieler segelt jeder allein und macht alles selbst.
##
## Der Server ist autoritativ: Er rechnet Schiffe, Kugeln, Treffer, Entern und Gold. Clients schicken
## nur Eingaben (Ruder, Zielrichtung, Laden, Feuer, Entern, Säbel) und zeigen den Zustand, den der
## Server 20-mal pro Sekunde schickt; die Schiffe laufen dabei über den Netz-Sync (RemoteMotion,
## Standard Extrapolation wie bei den Fahrzeugen). Kugeln fliegen auf allen Rechnern gleich.
##
## Hilfen (minigames/shared/game_help.gd): Rolle und Schiff groß zum Start, beim ersten Mal die drei
## Goldquellen, in den ersten Sekunden der nächste Schritt der eigenen Rolle, Erklärung der
## Schatzbucht („nur allein“), wenn sie zum ersten Mal zählt, und Wegweiser zu Bucht und Truhen.

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const Look := preload("res://minigames/piratenschiffe/schiff_look.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const Explosion := preload("res://core/explosion.gd")
const CmdLine := preload("res://core/cmdline.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
## So lange zeigt die Hinweiszeile den nächsten Schritt der eigenen Rolle bzw. der Wegweiser die Bucht.
const HELP_STEP_TIME := 25.0
const HELP_BAY_TIME := 40.0

## Schiffsnamen und -farben (wie die Teams in info.tres, auch wenn das Spiel selbst einteilt)
const SHIP_NAMES: Array[String] = ["Die Rotbärte", "Die Seeteufel", "Die Krakenbande", "Die Möwenschrecks"]
const SHIP_COLORS: Array[Color] = [Color(0.92, 0.25, 0.2), Color(0.22, 0.5, 0.95), Color(0.66, 0.36, 0.9), Color(0.35, 0.8, 0.3)]

const GAME_ID := "piratenschiffe"
const ROUND_TIME := 150.0
const RUSH_TIME := 30.0
const END_TIME := 3.5
const STATE_INTERVAL := 0.05

# Gold
const ZONE_GOLD := 2.0 # pro Sekunde, im Goldrausch doppelt
const HIT_GOLD := 1.0
const SINK_GOLD := 10.0
## Anteil des Goldes, den ein versenktes Schiff an den Schützen verliert
const SINK_LOOT := 0.25
const CHEST_GOLD := 8.0
const PLUNDER_GOLD := 1.0

# Schiffe
const SINK_TIME := 5.0
const SHIELD_TIME := 3.0

# Kanonen
const LOAD_STEPS := 3
const LOAD_STEP_TIME := 0.32
const FIRE_COOLDOWN := 0.5
const BALL_LIFE := 6.0

# Entern
## Abstand der Bordwände, ab dem man hinüberschwingen kann
const BOARD_RANGE := 5.0
const SWING_TIME := 0.75
const BOARDER_HP := 3
const STRIKE_COOLDOWN := 0.45
const PLUNDER_COOLDOWN := 0.4
const ABOARD_MAX := 15.0
const SWIM_TIME := 4.0

# Treibende Truhen
const CHEST_INTERVAL := 14.0
const MAX_CHESTS := 2
const CHEST_REACH := 4.0

enum State { WAITING, FIGHT, END, DONE }
enum Mode { DECK, SWING, ABOARD, SWIM }
const MODE_NAMES := ["DECK", "SWING", "ABOARD", "SWIM"]

@onready var _world_root: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _time_left := ROUND_TIME
var _rush := false
var _arena := 70.0
## Schiffe: Index -> { "crew", "name", "color", "pos", "yaw", "speed", "sail", "hp", "max_hp",
##   "sinking" (< 0 = schwimmt, sonst Sekunden bis zum Neustart), "shield", "gold", "spawn",
##   "throttle", "rudder", "look" (nur mit Bild), "motion" (nur Clients) }
var _ships: Array = []
## Spieler -> { "ship", "role" ("helm", "gunner", "solo"), "slot", "mode", "target", "load", "rel",
##   "pitch", "hp", "timer", "swing_from", "character" }
var _people: Dictionary = {}
## Kugeln: Kennung -> { "owner", "ship", "pos", "last", "vel", "age", "node" }
var _balls: Dictionary = {}
## Treibende Truhen: Kennung -> { "pos", "node" }
var _chests: Dictionary = {}
## Wer gerade die Schatzbucht hält: Schiffsindex, -1 niemand, -2 umkämpft
var _zone_owner := -1
## Zähler der Ereignisse, die alle Rechner gleich sehen müssen (Netztest tools/piratenschiffe_lauf.sh)
var event_counts := { "schuss": 0, "treffer": 0, "versenkt": 0, "entern": 0, "kiste": 0 }
## Endstand (Gold je Schiff) wie vom Server verkündet
var final_gold: Array = []

# Nur Server
var _timer := 0.0
var _next_id := 1
var _state_send := 0.0
var _chest_timer := CHEST_INTERVAL * 0.5
var _sim_time := 0.0
var _hits: Dictionary = {} # Spieler -> Treffer (Rekord)
var _last_load: Dictionary = {} # Spieler -> Zeitpunkt (ms)
var _last_fire: Dictionary = {}
var _last_strike: Dictionary = {}
var _last_plunder: Dictionary = {}
var _rng := RandomNumberGenerator.new()

# Lokal
var _camera: Camera3D
var _rel := 0.0 # Blick bzw. Zielrichtung relativ zum Schiff
var _pitch := 0.12
var _load_cooldown := 0.0
var _fire_cooldown := 0.0
var _helm_send := 0.0
var _aim_send := 0.0
var _last_helm := Vector2(INF, INF)
var _spectate := 0
var _marker: Dictionary = {}
var _zone_mat: StandardMaterial3D
var _sync_debug: RemoteMotionDebug
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: Label
var _role_label: Label
var _load_label: Label
var _feed: VBoxContainer
var _wave_time := 0.0
var _help: CanvasLayer
var _bay_marker: Node3D

# Nur Testbots
var _bot := false
var _bot_think := 0.0
var _bot_board_think := 2.0
var _bot_aim_error := Vector2.ZERO


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_rng.seed = _start_seed(p_players)
	var crews := Rules.make_crews(p_players, p_teams)
	_arena = Rules.arena_radius(crews.size())
	var biggest := 0
	for crew: Array in crews:
		biggest = maxi(biggest, crew.size())
	for i in crews.size():
		var crew: Array = crews[i]
		var spawn := Rules.spawn(i, crews.size())
		var hp := Rules.max_hp(crew.size(), biggest)
		_ships.append({ "crew": crew.duplicate(), "name": _ship_name(i, crew), "color": _ship_color(i, crew),
				"pos": spawn[0], "yaw": spawn[1], "speed": 0.0, "sail": 0.0, "hp": hp, "max_hp": hp,
				"sinking": -1.0, "shield": 0.0, "gold": 0.0, "spawn": spawn, "throttle": 0.0, "rudder": 0.0 })
		for id: int in crew:
			_people[id] = { "ship": i, "role": "", "slot": 0, "mode": Mode.DECK, "target": -1, "load": 0,
					"rel": 0.0, "pitch": 0.12, "hp": BOARDER_HP, "timer": 0.0, "swing_from": -1, "character": null }
		_assign_roles(i)
	var own: Dictionary = _people.get(local_id(), {})
	if not own.is_empty():
		_rel = float(own["rel"])
		_spectate = int(own["ship"])
	if NetworkManager.is_dedicated_server():
		return
	_zone_mat = Look.build_world(_world_root, _arena)["zone_mat"]
	for i in _ships.size():
		_build_ship_look(i)
	if not is_server():
		for i in _ships.size():
			var motion := RemoteMotion.new(GAME_ID, 15.0)
			_ships[i]["motion"] = motion
			if _sync_debug == null:
				_sync_debug = RemoteMotionDebug.new(GAME_ID, _effects)
				add_child(_sync_debug)
			var crew: Array = _ships[i]["crew"]
			_sync_debug.track(crew[0] if not crew.is_empty() else -1 - i, motion)
	for id: int in _people:
		_build_character(id)
	_marker = Look.make_marker()
	_effects.add_child(_marker["root"])
	(_marker["root"] as Node3D).visible = false
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.far = 600.0
	add_child(_camera)
	_camera.current = true
	_update_visuals(0.0)
	_place_camera(0.0, true)
	_build_hud()
	_help = GameHelp.make(self, "piratenschiffe")
	_help.step_bottom = 140.0 # über Rolle, Kanone und Tastenzeile


func start() -> void:
	if _camera and not _bot and is_participant():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		_timer = ROUND_TIME
		_on_fight()
		rpc_clients(&"_rpc_fight")
	_start_help()


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)


func force_finish() -> void:
	_finish_game()


func record_variant() -> String:
	return lineup() if is_team_mode() else "%d Schiffe" % _ships.size()


func _start_seed(p_players: Array[int]) -> int:
	var value := 4241
	for id in p_players:
		value = (value * 31 + id) % 2147483647
	return value


func _ship_name(index: int, crew: Array) -> String:
	if crew.size() == 1 and not is_team_mode():
		return get_player_name(crew[0])
	if info and index < info.team_names.size():
		return info.team_names[index]
	return SHIP_NAMES[index % SHIP_NAMES.size()]


func _ship_color(index: int, crew: Array) -> Color:
	if crew.size() == 1 and not is_team_mode():
		return NetworkManager.get_player_color(crew[0])
	if info and index < info.team_colors.size():
		return info.team_colors[index]
	return SHIP_COLORS[index % SHIP_COLORS.size()]


## Rollen auf einem Schiff: der Erste steuert, die anderen sind Kanoniere; allein macht man beides.
func _assign_roles(ship_index: int) -> void:
	var crew: Array = _ships[ship_index]["crew"]
	for i in crew.size():
		var person: Dictionary = _people.get(crew[i], {})
		if person.is_empty():
			continue
		var before: String = person["role"]
		if crew.size() == 1:
			person["role"] = "solo"
			person["slot"] = 1
		elif i == 0:
			person["role"] = "helm"
			person["slot"] = 0
		else:
			person["role"] = "gunner"
			person["slot"] = i - 1
		if before == "" and person["role"] != "helm":
			# Kanoniere abwechselnd an Steuerbord und Backbord
			person["rel"] = -PI / 2.0 if int(person["slot"]) % 2 == 0 else PI / 2.0
		elif person["role"] == "helm":
			person["rel"] = 0.0


func _process(delta: float) -> void:
	_wave_time += delta
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if not is_server():
		# Der Server zählt selbst; Clients nur zum Anzeigen (und für die Bots)
		for person: Dictionary in _people.values():
			person["timer"] = maxf(0.0, float(person["timer"]) - delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		match _state:
			State.FIGHT:
				_timer -= delta
				if _timer <= RUSH_TIME and not _rush:
					_on_rush()
					rpc_clients(&"_rpc_rush")
				if _timer <= 0.0:
					_end_fight()
			State.END:
				_timer -= delta
				if _timer <= 0.0:
					_finish_game()
	if _camera:
		_local_tick(delta)
		_update_visuals(delta)
		_place_camera(delta, false)
		_update_hud()


func _physics_process(delta: float) -> void:
	_advance_balls(delta)
	if is_server() and _state == State.FIGHT:
		_server_tick(delta)


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_sim_time += delta
	var afloat: Array = []
	for i in _ships.size():
		var ship: Dictionary = _ships[i]
		ship["shield"] = maxf(0.0, float(ship["shield"]) - delta)
		if float(ship["sinking"]) >= 0.0:
			ship["sinking"] = float(ship["sinking"]) - delta
			ship["speed"] = 0.0
			if float(ship["sinking"]) < 0.0:
				_respawn_ship(i)
			continue
		var throttle := 0.0
		var rudder := 0.0
		if _helm_on_deck(i):
			throttle = ship["throttle"]
			rudder = ship["rudder"]
		Rules.step(ship, throttle, rudder, delta)
		afloat.append(ship)
	Rules.resolve(afloat, _arena)
	_server_zone(delta)
	_server_people(delta)
	_server_chests(delta)
	_state_send -= delta
	if _state_send <= 0.0:
		_state_send = STATE_INTERVAL
		_broadcast_state()


## Steht der Steuermann (bzw. der Alleinsegler) an Deck seines Schiffs?
func _helm_on_deck(ship_index: int) -> bool:
	var crew: Array = _ships[ship_index]["crew"]
	if crew.is_empty():
		return false
	var person: Dictionary = _people.get(crew[0], {})
	return not person.is_empty() and person["mode"] == Mode.DECK


func _broadcast_state() -> void:
	var ships: Array = []
	for ship: Dictionary in _ships:
		var pos: Vector3 = ship["pos"]
		ships.append([pos.x, pos.z, ship["yaw"], ship["speed"], roundf(float(ship["hp"])), ship["sinking"],
				floorf(float(ship["gold"])), ship["shield"], ship["sail"]])
	var people := {}
	for id: int in _people:
		var person: Dictionary = _people[id]
		people[id] = [person["rel"], person["pitch"], person["load"]]
	rpc_clients(&"_rpc_state", _sim_time, ships, people, _timer, _zone_owner)


func _server_zone(delta: float) -> void:
	var inside: Array = []
	for i in _ships.size():
		var ship: Dictionary = _ships[i]
		if float(ship["sinking"]) < 0.0 and Vector2((ship["pos"] as Vector3).x, (ship["pos"] as Vector3).z).length() < Rules.ZONE_RADIUS:
			inside.append(i)
	var owner := -1
	if inside.size() == 1:
		owner = inside[0]
	elif inside.size() > 1:
		owner = -2
	_zone_owner = owner
	if owner >= 0:
		_ships[owner]["gold"] = float(_ships[owner]["gold"]) + ZONE_GOLD * (2.0 if _rush else 1.0) * delta


func _server_people(delta: float) -> void:
	for id: int in _people:
		var person: Dictionary = _people[id]
		match person["mode"]:
			Mode.SWING:
				person["timer"] = float(person["timer"]) - delta
				if float(person["timer"]) <= 0.0:
					var target: int = person["target"]
					if target == person["ship"]:
						_set_mode(id, Mode.DECK, -1)
					elif float(_ships[target]["sinking"]) >= 0.0:
						_set_mode(id, Mode.SWIM, -1)
					else:
						_set_mode(id, Mode.ABOARD, target)
			Mode.ABOARD:
				person["timer"] = float(person["timer"]) - delta
				if float(person["timer"]) <= 0.0:
					_set_mode(id, Mode.SWIM, -1)
			Mode.SWIM:
				person["timer"] = float(person["timer"]) - delta
				if float(person["timer"]) <= 0.0 and float(_ships[person["ship"]]["sinking"]) < 0.0:
					_set_mode(id, Mode.DECK, -1)


func _server_chests(delta: float) -> void:
	_chest_timer -= delta
	if _chest_timer <= 0.0:
		_chest_timer = CHEST_INTERVAL
		if _chests.size() < MAX_CHESTS:
			var angle := _rng.randf() * TAU
			var r := _rng.randf_range(Rules.ZONE_RADIUS + 8.0, _arena - 10.0)
			var pos := Vector3(sin(angle) * r, 0, cos(angle) * r)
			var chest_id := _next_id
			_next_id += 1
			_on_chest(chest_id, pos)
			rpc_clients(&"_rpc_chest", chest_id, pos)
	for chest_id: int in _chests.keys():
		var pos: Vector3 = _chests[chest_id]["pos"]
		for i in _ships.size():
			var ship: Dictionary = _ships[i]
			if float(ship["sinking"]) >= 0.0:
				continue
			var near := false
			for c in Rules.circles(ship["pos"], ship["yaw"]):
				if Vector2(c.x - pos.x, c.z - pos.z).length() < CHEST_REACH:
					near = true
			if near:
				ship["gold"] = float(ship["gold"]) + CHEST_GOLD
				_on_chest_taken(chest_id, i)
				rpc_clients(&"_rpc_chest_taken", chest_id, i)
				break


func _respawn_ship(index: int) -> void:
	var ship: Dictionary = _ships[index]
	var spawn: Array = ship["spawn"]
	ship["pos"] = spawn[0]
	ship["yaw"] = spawn[1]
	ship["speed"] = 0.0
	ship["sail"] = 0.0
	ship["hp"] = ship["max_hp"]
	ship["sinking"] = -1.0
	ship["shield"] = SHIELD_TIME
	_on_respawn(index)
	rpc_clients(&"_rpc_respawn", index)


## Kugel gegen Rümpfe (nur Server, vor Wasser und Insel). true = getroffen.
func _server_ball_hit(ball_id: int) -> bool:
	var ball: Dictionary = _balls[ball_id]
	var from: Vector3 = ball.get("last", ball["pos"])
	var to: Vector3 = ball["pos"]
	for i in _ships.size():
		if i == int(ball["ship"]):
			continue
		var ship: Dictionary = _ships[i]
		if float(ship["sinking"]) >= 0.0:
			continue
		for k in 4:
			var point := from.lerp(to, k / 3.0)
			if Rules.hits_hull(ship["pos"], ship["yaw"], point):
				_server_hit(ball_id, i, point)
				return true
	return false


func _server_hit(ball_id: int, ship_index: int, pos: Vector3) -> void:
	var ball: Dictionary = _balls[ball_id]
	var ship: Dictionary = _ships[ship_index]
	var shooter_ship: int = ball["ship"]
	var owner: int = ball["owner"]
	var damage := 0.0 if float(ship["shield"]) > 0.0 else Rules.BALL_DAMAGE
	ship["hp"] = maxf(0.0, float(ship["hp"]) - damage)
	if damage > 0.0:
		_ships[shooter_ship]["gold"] = float(_ships[shooter_ship]["gold"]) + HIT_GOLD
		if players.has(owner):
			_hits[owner] = int(_hits.get(owner, 0)) + 1
	_on_hit(ball_id, ship_index, shooter_ship, pos, damage)
	rpc_clients(&"_rpc_hit", ball_id, ship_index, shooter_ship, pos, damage)
	if float(ship["hp"]) <= 0.0:
		var loot := floorf(float(ship["gold"]) * SINK_LOOT)
		ship["gold"] = float(ship["gold"]) - loot
		_ships[shooter_ship]["gold"] = float(_ships[shooter_ship]["gold"]) + loot + SINK_GOLD
		ship["sinking"] = SINK_TIME
		ship["speed"] = 0.0
		NetworkManager.log_info("Piratenschiffe: %s versenkt %s (Beute %d)" % [_ships[shooter_ship]["name"], ship["name"], loot])
		_on_sunk(ship_index, shooter_ship, loot)
		rpc_clients(&"_rpc_sunk", ship_index, shooter_ship, loot)
		# Enterer auf dem sinkenden Schiff müssen schwimmen
		for id: int in _people:
			var person: Dictionary = _people[id]
			if person["target"] == ship_index and person["mode"] in [Mode.ABOARD, Mode.SWING]:
				_set_mode(id, Mode.SWIM, -1)


## Modus eines Spielers ändern und allen sagen (nur Server).
func _set_mode(id: int, mode: int, target: int) -> void:
	_on_mode(id, mode, target)
	rpc_clients(&"_rpc_mode", id, mode, target)


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	if _center_label:
		_center_label.text = "Leinen los!"
		_after(1.5, func() -> void:
			if _center_label.text == "Leinen los!":
				_center_label.text = "")
		Sfx.play("schiffshupe", -6.0)


func _on_rush() -> void:
	_rush = true
	_add_feed("Goldrausch! Die Schatzbucht zählt doppelt.")
	if _center_label:
		_center_label.text = "Goldrausch!"
		Sfx.play("gong", -4.0)
		_after(2.0, func() -> void:
			if _center_label.text == "Goldrausch!":
				_center_label.text = "")


func _end_fight() -> void:
	_timer = END_TIME
	var gold: Array = _ships.map(func(s: Dictionary) -> int: return int(floorf(float(s["gold"]))))
	_on_end(gold)
	rpc_clients(&"_rpc_end", gold)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var gold: Array = _ships.map(func(s: Dictionary) -> int: return int(floorf(float(s["gold"]))))
	var ranking: Array
	if is_team_mode():
		ranking = make_team_ranking(gold)
	else:
		var by_player := {}
		for i in _ships.size():
			for id: int in _ships[i]["crew"]:
				by_player[id] = gold[i]
		# Wer das Spiel verlassen hat, zählt mit dem Gold seines Schiffs nicht mehr
		ranking = make_ranking(by_player)
	var best_hits := 0
	var best_id := -1
	for id: int in _hits:
		if int(_hits[id]) > best_hits:
			best_hits = int(_hits[id])
			best_id = id
	if best_id >= 0 and _hits.values().count(best_hits) == 1:
		report_record([best_id], best_hits)
	var best := -1
	for i in _ships.size():
		if best < 0 or gold[i] > gold[best]:
			best = i
	var winners: Array = []
	for i in _ships.size():
		if gold[i] == gold[best]:
			winners.append(i)
	var names: Array = winners.map(func(i: int) -> String: return _ships[i]["name"])
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	NetworkManager.log_info("Piratenschiffe: Endstand %s" % str(gold))
	_on_game_over(text, winners, gold)
	rpc_clients(&"_rpc_game_over", text, winners, gold)
	finish(ranking)


# --- Server: Eingaben ----------------------------------------------------------------

## Ruder und Segel vom Steuermann (oder Alleinsegler).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_helm(throttle: float, rudder: float) -> void:
	if is_server():
		_server_helm(get_sender_id(), throttle, rudder)


func _server_helm(id: int, throttle: float, rudder: float) -> void:
	if not is_finite(throttle) or not is_finite(rudder):
		return
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or person["role"] == "gunner":
		return
	var ship: Dictionary = _ships[person["ship"]]
	ship["throttle"] = clampf(throttle, -1.0, 1.0)
	ship["rudder"] = clampf(rudder, -1.0, 1.0)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_aim(rel: float, pitch: float) -> void:
	if not is_server() or not is_finite(rel) or not is_finite(pitch):
		return
	var person: Dictionary = _people.get(get_sender_id(), {})
	if person.is_empty():
		return
	person["rel"] = wrapf(rel, -PI, PI)
	person["pitch"] = clampf(pitch, Rules.MIN_PITCH, Rules.MAX_PITCH)


## Ein Ladeschritt (Pulver, Kugel, Stopfen).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_load() -> void:
	if is_server():
		_server_load(get_sender_id())


func _server_load(id: int) -> void:
	if _state != State.FIGHT:
		return
	var person: Dictionary = _people.get(id, {})
	if not _can_shoot(person) or int(person["load"]) >= LOAD_STEPS:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_load.get(id, -100000)) < int((LOAD_STEP_TIME - 0.12) * 1000.0) \
			or now - int(_last_fire.get(id, -100000)) < int((FIRE_COOLDOWN - 0.15) * 1000.0):
		return
	_last_load[id] = now
	person["load"] = int(person["load"]) + 1
	_on_loaded(id, person["load"])
	rpc_clients(&"_rpc_loaded", id, person["load"])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(rel: float, pitch: float) -> void:
	if is_server():
		_server_fire(get_sender_id(), rel, pitch)


func _server_fire(id: int, rel: float, pitch: float) -> void:
	if _state != State.FIGHT:
		return
	var person: Dictionary = _people.get(id, {})
	if not _can_shoot(person) or int(person["load"]) < LOAD_STEPS or not Rules.aim_allowed(rel, pitch):
		return
	var ship_index: int = person["ship"]
	var ship: Dictionary = _ships[ship_index]
	_last_fire[id] = Time.get_ticks_msec()
	person["load"] = 0
	person["rel"] = rel
	person["pitch"] = pitch
	var pos := Rules.muzzle(ship["pos"], ship["yaw"], rel, Rules.GUNNER_Z[int(person["slot"])])
	var vel := Rules.ball_velocity(ship["yaw"], rel, pitch)
	var ball_id := _next_id
	_next_id += 1
	_on_loaded(id, 0)
	rpc_clients(&"_rpc_loaded", id, 0)
	_on_shot(ball_id, id, ship_index, pos, vel)
	rpc_clients(&"_rpc_shot", ball_id, id, ship_index, pos, vel)


func _can_shoot(person: Dictionary) -> bool:
	if person.is_empty() or person["role"] == "helm" or person["mode"] != Mode.DECK:
		return false
	return float(_ships[person["ship"]]["sinking"]) < 0.0


## Entern: hinüberschwingen zum nächsten Gegner, der längsseits liegt; an Bord eines Gegners: zurück.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_board() -> void:
	if is_server() and NetworkManager.allow_request(get_sender_id(), "entern", 300):
		_server_board(get_sender_id())


func _server_board(id: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or _state != State.FIGHT:
		return
	if person["mode"] == Mode.DECK:
		if person["role"] == "helm" or float(_ships[person["ship"]]["sinking"]) >= 0.0:
			return
		var target := _board_target(person["ship"])
		if target < 0:
			return
		person["hp"] = BOARDER_HP
		person["swing_from"] = person["ship"]
		_set_mode(id, Mode.SWING, target)
	elif person["mode"] == Mode.ABOARD:
		var home: int = person["ship"]
		var here: int = person["target"]
		if float(_ships[home]["sinking"]) >= 0.0 or _gap(home, here) > BOARD_RANGE:
			return
		person["swing_from"] = here
		_set_mode(id, Mode.SWING, home)


## Nächstes gegnerisches Schiff in Reichweite zum Entern oder -1.
func _board_target(from: int) -> int:
	var best := -1
	var best_gap := BOARD_RANGE
	for i in _ships.size():
		if i == from or float(_ships[i]["sinking"]) >= 0.0:
			continue
		var gap := _gap(from, i)
		if gap <= best_gap:
			best_gap = gap
			best = i
	return best


func _gap(a: int, b: int) -> float:
	return Rules.ship_gap(_ships[a]["pos"], _ships[a]["yaw"], _ships[b]["pos"], _ships[b]["yaw"])


## Säbelhieb: als Verteidiger gegen einen Enterer an Bord, als Enterer plündern.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_strike() -> void:
	if is_server():
		_server_strike(get_sender_id())


func _server_strike(id: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or _state != State.FIGHT:
		return
	var now := Time.get_ticks_msec()
	if person["mode"] == Mode.ABOARD:
		if now - int(_last_plunder.get(id, -100000)) < int((PLUNDER_COOLDOWN - 0.1) * 1000.0):
			return
		_last_plunder[id] = now
		var victim: Dictionary = _ships[person["target"]]
		var amount := minf(PLUNDER_GOLD, floorf(float(victim["gold"])))
		victim["gold"] = float(victim["gold"]) - amount
		_ships[person["ship"]]["gold"] = float(_ships[person["ship"]]["gold"]) + amount
		_on_strike(id, -1, int(amount))
		rpc_clients(&"_rpc_strike_done", id, -1, int(amount))
		return
	if person["mode"] != Mode.DECK:
		return
	var boarders := _boarders_on(person["ship"])
	if boarders.is_empty():
		return
	if now - int(_last_strike.get(id, -100000)) < int((STRIKE_COOLDOWN - 0.1) * 1000.0):
		return
	_last_strike[id] = now
	# Den Schwächsten zuerst
	boarders.sort_custom(func(a: int, b: int) -> bool: return int(_people[a]["hp"]) < int(_people[b]["hp"]))
	var victim_id: int = boarders[0]
	var victim: Dictionary = _people[victim_id]
	victim["hp"] = int(victim["hp"]) - 1
	_on_strike(id, victim_id, int(victim["hp"]))
	rpc_clients(&"_rpc_strike_done", id, victim_id, int(victim["hp"]))
	if int(victim["hp"]) <= 0:
		_set_mode(victim_id, Mode.SWIM, -1)


## Enterer an Bord dieses Schiffs (auch die, die gerade hinüberschwingen).
func _boarders_on(ship_index: int) -> Array:
	var result: Array = []
	for id: int in _people:
		var person: Dictionary = _people[id]
		if person["target"] == ship_index and person["ship"] != ship_index and person["mode"] == Mode.ABOARD:
			result.append(id)
	return result


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(time: float, ships: Array, people: Dictionary, time_left: float, zone_owner: int) -> void:
	if ships.size() != _ships.size():
		return
	_time_left = time_left
	_zone_owner = zone_owner
	for i in ships.size():
		var s: Array = ships[i]
		var ship: Dictionary = _ships[i]
		var pos := Vector3(s[0], 0, s[1])
		ship["pos"] = pos
		ship["yaw"] = s[2]
		ship["speed"] = s[3]
		ship["hp"] = s[4]
		ship["sinking"] = s[5]
		ship["gold"] = s[6]
		ship["shield"] = s[7]
		ship["sail"] = s[8]
		var motion: RemoteMotion = ship.get("motion")
		if motion:
			motion.push(time, pos, s[2], s[3])
	for id: int in people:
		var person: Dictionary = _people.get(id, {})
		if person.is_empty():
			continue
		var p: Array = people[id]
		if id == local_id():
			# Eigenes Ziel bleibt lokal; den Ladestand übernehmen, wenn gerade keine Eingabe unterwegs ist
			# (so heilt eine vom Server abgelehnte Eingabe von selbst)
			if _load_cooldown <= 0.0 and _fire_cooldown <= 0.0:
				person["load"] = p[2]
			continue
		person["rel"] = p[0]
		person["pitch"] = p[1]
		person["load"] = p[2]


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_rush() -> void:
	_on_rush()


@rpc("authority", "call_remote", "reliable")
func _rpc_loaded(id: int, steps: int) -> void:
	_on_loaded(id, steps)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(ball_id: int, owner: int, ship_index: int, pos: Vector3, vel: Vector3) -> void:
	_on_shot(ball_id, owner, ship_index, pos, vel)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(ball_id: int, ship_index: int, shooter_ship: int, pos: Vector3, damage: float) -> void:
	_on_hit(ball_id, ship_index, shooter_ship, pos, damage)


@rpc("authority", "call_remote", "reliable")
func _rpc_sunk(ship_index: int, by_ship: int, loot: float) -> void:
	_on_sunk(ship_index, by_ship, loot)


@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(ship_index: int) -> void:
	_on_respawn(ship_index)


@rpc("authority", "call_remote", "reliable")
func _rpc_mode(id: int, mode: int, target: int) -> void:
	_on_mode(id, mode, target)


@rpc("authority", "call_remote", "reliable")
func _rpc_strike_done(id: int, victim: int, value: int) -> void:
	_on_strike(id, victim, value)


@rpc("authority", "call_remote", "reliable")
func _rpc_chest(chest_id: int, pos: Vector3) -> void:
	_on_chest(chest_id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_chest_taken(chest_id: int, ship_index: int) -> void:
	_on_chest_taken(chest_id, ship_index)


@rpc("authority", "call_remote", "reliable")
func _rpc_end(gold: Array) -> void:
	_on_end(gold)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array, gold: Array) -> void:
	_on_game_over(text, winners, gold)


func _on_loaded(id: int, steps: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	person["load"] = steps
	var character: Character = person.get("character")
	if character and steps > 0:
		character.strike()
		Sfx.play_at("druck" if steps < LOAD_STEPS else "repetieren", character.global_position, -12.0, 10.0, 0.1)


func _on_shot(ball_id: int, owner: int, ship_index: int, pos: Vector3, vel: Vector3) -> void:
	if _state != State.FIGHT:
		return
	event_counts["schuss"] += 1
	var ball := { "owner": owner, "ship": ship_index, "pos": pos, "last": pos, "vel": vel, "age": 0.0, "node": null }
	_balls[ball_id] = ball
	if _camera == null:
		return
	var node := Look.make_ball()
	_effects.add_child(node)
	node.global_position = pos
	ball["node"] = node
	if owner != local_id():
		Sfx.play_at("explosion", pos, -4.0, 30.0, 0.15, 1.5)
		Look.muzzle_smoke(_effects, pos, vel.normalized())
	# Rückstoß: das Schiff legt sich kurz auf die andere Seite
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		look["kick"] = float(look.get("kick", 0.0)) + 0.05 * Rules.side_of(float(_people.get(owner, {}).get("rel", 0.0)))


func _on_hit(ball_id: int, ship_index: int, shooter_ship: int, pos: Vector3, damage: float) -> void:
	event_counts["treffer"] += 1
	var ball: Dictionary = _balls.get(ball_id, {})
	_balls.erase(ball_id)
	_free_ball(ball)
	if not is_server():
		_ships[ship_index]["hp"] = maxf(0.0, float(_ships[ship_index]["hp"]) - damage)
	if _camera == null:
		return
	Look.burst(_effects, pos, Look.WOOD, 16, 6.0, 0.2, 0.9)
	Sfx.play_at("kart_crash", pos, -2.0, 30.0, 0.15)
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		look["shake"] = 0.4
	var own := _own_ship()
	if own == shooter_ship and damage > 0.0:
		_add_feed("Treffer bei %s! +%d Gold" % [_ships[ship_index]["name"], int(HIT_GOLD)])
	elif own == ship_index and damage > 0.0:
		_add_feed("Wir sind getroffen!")


func _on_sunk(ship_index: int, by_ship: int, loot: float) -> void:
	event_counts["versenkt"] += 1
	var ship: Dictionary = _ships[ship_index]
	ship["sinking"] = SINK_TIME
	ship["hp"] = 0.0
	if _camera == null:
		return
	var pos: Vector3 = ship["pos"]
	Explosion.spawn(_effects, pos + Vector3(0, 1.5, 0), 1.4, 60.0)
	Sfx.play_at("versinken", pos, 0.0, 40.0)
	var look: Dictionary = ship.get("look", {})
	if not look.is_empty():
		(look["smoke"] as CPUParticles3D).emitting = true
	_add_feed("%s versenkt %s! +%d Gold Beute" % [_ships[by_ship]["name"], ship["name"], int(loot + SINK_GOLD)])
	if _own_ship() == ship_index:
		_center_label.text = "Wir sinken! Gleich geht's weiter."
		_after(3.0, func() -> void:
			if _center_label.text.begins_with("Wir sinken"):
				_center_label.text = "")
	elif _own_ship() == by_ship:
		_center_label.text = "Versenkt: %s!" % ship["name"]
		Sfx.play("jubel", -8.0)
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Versenkt"):
				_center_label.text = "")


func _on_respawn(ship_index: int) -> void:
	var ship: Dictionary = _ships[ship_index]
	var spawn: Array = ship["spawn"]
	ship["pos"] = spawn[0]
	ship["yaw"] = spawn[1]
	ship["speed"] = 0.0
	ship["hp"] = ship["max_hp"]
	ship["sinking"] = -1.0
	ship["shield"] = SHIELD_TIME
	var look: Dictionary = ship.get("look", {})
	if not look.is_empty():
		(look["smoke"] as CPUParticles3D).emitting = false


func _on_mode(id: int, mode: int, target: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	var before: int = person["mode"]
	if mode == Mode.SWING:
		person["swing_from"] = person["ship"] if before == Mode.DECK else person["target"]
		person["hp"] = BOARDER_HP if before == Mode.DECK else person["hp"]
	person["mode"] = mode
	person["target"] = target
	person["timer"] = SWING_TIME if mode == Mode.SWING else ABOARD_MAX if mode == Mode.ABOARD \
			else SWIM_TIME if mode == Mode.SWIM else 0.0
	if mode == Mode.ABOARD:
		event_counts["entern"] += 1
	if mode != Mode.DECK:
		person["load"] = 0
	if _camera == null:
		return
	var character: Character = person.get("character")
	var who := get_player_name(id)
	match mode:
		Mode.SWING:
			Sfx.play_at("sprint", character.global_position if character else Vector3.ZERO, -6.0, 20.0, 0.1)
		Mode.ABOARD:
			_add_feed("%s entert %s!" % [who, _ships[target]["name"]])
			if _own_ship() == target:
				_center_label.text = "Enterer an Bord! " + Keybinds.fill("{interact}: Säbel!")
				Sfx.play("pieps", -6.0)
				_after(2.0, func() -> void:
					if _center_label.text.begins_with("Enterer"):
						_center_label.text = "")
		Mode.SWIM:
			if character:
				Look.splash(_effects, character.global_position, 0.7)
				Sfx.play_at("platsch", character.global_position, -2.0, 25.0, 0.1)
			if before == Mode.ABOARD:
				_add_feed("%s geht über Bord!" % who)
	if id == local_id() and mode == Mode.DECK and person["role"] != "helm":
		_rel = Rules.clamp_aim(_rel)


func _on_strike(id: int, victim: int, value: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if victim < 0:
		# Plündern; das Gold kommt mit dem nächsten Zustand
		if _camera and person.get("character"):
			(person["character"] as Character).strike()
			if value > 0:
				Look.burst(_effects, (person["character"] as Character).global_position + Vector3(0, 1.2, 0), Look.GOLD, 6, 3.0, 0.12, 0.6)
				Sfx.play_at("fund", (person["character"] as Character).global_position, -10.0, 12.0, 0.1, 1.4)
		return
	var target: Dictionary = _people.get(victim, {})
	if not target.is_empty():
		target["hp"] = value
	if _camera and person.get("character"):
		(person["character"] as Character).strike()
		Sfx.play_at("rempler", (person["character"] as Character).global_position, -6.0, 14.0, 0.15, 1.3)


func _on_chest(chest_id: int, pos: Vector3) -> void:
	var chest := { "pos": pos, "node": null }
	_chests[chest_id] = chest
	if _camera == null:
		return
	var node := Look.make_floating_chest()
	_effects.add_child(node)
	node.global_position = pos
	chest["node"] = node
	_add_feed("Eine Schatztruhe treibt im Meer!")
	Sfx.play("item_da", -8.0)
	if _help:
		_help.add_marker(node, "Truhe ▼", Look.GOLD, 3.2)
		_help.explain_once("truhe", "Eine Truhe treibt im Meer: Hinsegeln und einsammeln, +%d Gold!" % int(CHEST_GOLD))


func _on_chest_taken(chest_id: int, ship_index: int) -> void:
	var chest: Dictionary = _chests.get(chest_id, {})
	if chest.is_empty():
		return
	event_counts["kiste"] += 1
	_chests.erase(chest_id)
	var node: Node3D = chest.get("node")
	if node and is_instance_valid(node):
		if _help:
			_help.remove_marker(node)
		Look.burst(_effects, node.global_position + Vector3(0, 0.8, 0), Look.GOLD, 20, 5.0, 0.16, 0.8)
		Sfx.play_at("fund", node.global_position, 0.0, 30.0)
		node.queue_free()
	if _camera:
		_add_feed("%s fischt eine Truhe auf! +%d Gold" % [_ships[ship_index]["name"], int(CHEST_GOLD)])


func _on_end(gold: Array) -> void:
	_state = State.END
	final_gold = gold.duplicate()
	for i in mini(gold.size(), _ships.size()):
		_ships[i]["gold"] = float(gold[i])
	if _help:
		_help.clear()
	if _center_label:
		_center_label.text = "Feuer einstellen!"
		Sfx.play("gong", -4.0)


func _on_player_left(id: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	_people.erase(id)
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		character.queue_free()
	var ship_index: int = person["ship"]
	(_ships[ship_index]["crew"] as Array).erase(id)
	_assign_roles(ship_index)


func _on_game_over(text: String, winners: Array, gold: Array) -> void:
	_state = State.DONE
	final_gold = gold.duplicate()
	for i in mini(gold.size(), _ships.size()):
		_ships[i]["gold"] = float(gold[i])
	_clear_balls()
	for id: int in _people:
		var character: Character = _people[id].get("character")
		if character:
			character.anim = "cheer" if winners.has(int(_people[id]["ship"])) else "idle"
	if _center_label:
		_center_label.text = text
		_update_scores()


func _clear_balls() -> void:
	for ball: Dictionary in _balls.values():
		_free_ball(ball)
	_balls.clear()


# --- Kugeln bewegen (alle Rechner) ----------------------------------------------------

func _advance_balls(delta: float) -> void:
	for ball_id: int in _balls.keys():
		var ball: Dictionary = _balls[ball_id]
		ball["age"] = float(ball["age"]) + delta
		Rules.ball_step(ball, delta)
		if is_server() and _state == State.FIGHT and _server_ball_hit(ball_id):
			continue
		var pos: Vector3 = ball["pos"]
		var node: Node3D = ball.get("node")
		if node and is_instance_valid(node):
			node.global_position = pos
		var on_island := Vector2(pos.x, pos.z).length() < Rules.ISLAND_RADIUS and pos.y < 2.5
		if pos.y < 0.0 or on_island or float(ball["age"]) > BALL_LIFE:
			# Wasser und Insel: jeder Rechner gleich, ohne Meldung des Servers
			_balls.erase(ball_id)
			_free_ball(ball)
			if _camera and float(ball["age"]) <= BALL_LIFE:
				if on_island:
					Look.burst(_effects, pos, Look.SAND, 12, 4.0, 0.18, 0.7)
				else:
					Look.splash(_effects, pos)
					Sfx.play_at("platsch", pos, -6.0, 25.0, 0.15)


func _free_ball(ball: Dictionary) -> void:
	var node: Node3D = ball.get("node")
	if node == null or not is_instance_valid(node):
		return
	var trail: CPUParticles3D = node.get_node_or_null("Trail")
	if trail:
		trail.emitting = false
		node.get_child(0).visible = false
		_after(0.6, node.queue_free)
	else:
		node.queue_free()


# --- Darstellung ----------------------------------------------------------------------

func _build_ship_look(index: int) -> void:
	var ship: Dictionary = _ships[index]
	var gunners := 0
	for id: int in ship["crew"]:
		if _people[id]["role"] == "gunner":
			gunners += 1
	var look := Look.build_ship(ship["color"], gunners, ship["name"])
	_world_root.add_child(look["root"])
	var smoke := Look.make_smoke()
	(look["body"] as Node3D).add_child(smoke)
	look["smoke"] = smoke
	look["shake"] = 0.0
	look["kick"] = 0.0
	ship["look"] = look


func _build_character(id: int) -> void:
	var person: Dictionary = _people[id]
	var character: Character = CharacterScene.instantiate()
	var look: Dictionary = _ships[person["ship"]]["look"]
	(look["body"] as Node3D).add_child(character)
	character.setup_for_player(id)
	if is_team_mode():
		character.set_team_color(_ships[person["ship"]]["color"])
	person["character"] = character
	_place_character(id, 0.0)


## Gezeigte Lage eines Schiffs: [Position, Gier]. Clients über den Netz-Sync, sonst direkt.
func _shown(index: int, delta: float) -> Array:
	var ship: Dictionary = _ships[index]
	var motion: RemoteMotion = ship.get("motion")
	if motion and not motion.is_empty():
		var sample := motion.sample(delta)
		return [sample[0], sample[1]]
	return [ship["pos"], ship["yaw"]]


func _update_visuals(delta: float) -> void:
	for i in _ships.size():
		var ship: Dictionary = _ships[i]
		var look: Dictionary = ship.get("look", {})
		if look.is_empty():
			continue
		var shown := _shown(i, delta)
		var root: Node3D = look["root"]
		root.global_position = shown[0]
		root.rotation.y = shown[1]
		var body: Node3D = look["body"]
		# Schaukeln, Rückstoß, Treffer-Wackeln und Sinken
		var t := _wave_time + i * 1.7
		look["kick"] = lerpf(float(look["kick"]), 0.0, 1.0 - exp(-3.0 * delta))
		look["shake"] = maxf(0.0, float(look["shake"]) - delta)
		var shake := float(look["shake"]) * sin(_wave_time * 60.0) * 0.08
		var sinking := float(ship["sinking"])
		var sunk := 0.0 if sinking < 0.0 else clampf(1.0 - sinking / SINK_TIME, 0.0, 1.0)
		body.position.y = sin(t * 1.3) * 0.12 - sunk * sunk * 7.0
		body.rotation.z = sin(t * 0.9) * 0.04 + float(look["kick"]) + shake + sunk * 0.5
		body.rotation.x = sin(t * 1.1) * 0.025 - sunk * 0.25
		(look["sail"] as Node3D).scale = Vector3(1, 1, 1).lerp(Vector3(1, 0.35, 1), 1.0 - clampf(absf(float(ship["speed"])) / Rules.MAX_SPEED, 0.0, 1.0))
		(look["wheel"] as Node3D).rotation.z = float(ship.get("rudder", 0.0)) * 1.2
		var hp := float(ship["hp"])
		var max_hp := float(ship["max_hp"])
		var bar := ceili(hp / max_hp * 10.0)
		var label: Label3D = look["label"]
		# Das eigene Schiff steht im HUD, sein Schild würde nur die Sicht verdecken
		label.visible = i != _own_ship()
		label.text = "%s\n%s" % [ship["name"], "■".repeat(bar) + "□".repeat(10 - bar)]
		label.modulate = (ship["color"] as Color).lightened(0.25) if float(ship["shield"]) <= 0.0 or fmod(_wave_time, 0.4) < 0.2 \
				else Color(1, 1, 1, 0.5)
		# Kanonen der Kanoniere zeigen in deren Zielrichtung
		for id: int in ship["crew"]:
			var person: Dictionary = _people.get(id, {})
			if person.is_empty() or person["role"] == "helm":
				continue
			var rel := Rules.clamp_aim(_rel if id == local_id() else float(person["rel"]))
			var pitch := _pitch if id == local_id() else float(person["pitch"])
			Look.aim_cannon(look, person["slot"], rel, pitch)
	for id: int in _people:
		_place_character(id, delta)
	for chest: Dictionary in _chests.values():
		var node: Node3D = chest.get("node")
		if node and is_instance_valid(node):
			node.position.y = sin(_wave_time * 1.6 + (chest["pos"] as Vector3).x) * 0.15 - 0.25
			node.rotation.y += delta * 0.4
	if _zone_mat:
		var zone_color := Color(1.4, 1.15, 0.5, 0.55)
		if _zone_owner >= 0:
			zone_color = (_ships[_zone_owner]["color"] as Color) * 1.5
			zone_color.a = 0.7
		elif _zone_owner == -2:
			zone_color = Color(1.8, 0.3, 0.2, 0.75 if fmod(_wave_time, 0.5) < 0.25 else 0.35)
		_zone_mat.albedo_color = zone_color
	_update_marker()


## Figur je nach Modus an ihren Platz stellen (an Deck, am Seil, beim Gegner, im Wasser).
func _place_character(id: int, delta: float) -> void:
	var person: Dictionary = _people[id]
	var character: Character = person.get("character")
	if character == null or not is_instance_valid(character):
		return
	var home: Dictionary = _ships[person["ship"]].get("look", {})
	match int(person["mode"]):
		Mode.DECK:
			_reparent(character, home["body"])
			character.visible = true
			if person["role"] == "helm" or person["role"] == "solo":
				character.position = Rules.HELM_SPOT
				character.rotation.y = 0.0
				character.holds_item = true
				character.anim = "idle"
				if person["role"] == "solo":
					character.rotation.y = Rules.clamp_aim(_rel if id == local_id() else float(person["rel"])) * 0.3
			else:
				var rel := Rules.clamp_aim(_rel if id == local_id() else float(person["rel"]))
				var target := Rules.gunner_spot(person["slot"], Rules.side_of(rel))
				character.position = character.position.lerp(target, 1.0 - exp(-10.0 * delta)) if delta > 0.0 else target
				character.rotation.y = rel
				character.holds_item = false
				character.anim = "crouch" if int(person["load"]) < LOAD_STEPS else "aim"
		Mode.SWING:
			_reparent(character, _effects)
			character.visible = true
			var from_index: int = person["swing_from"] if int(person["swing_from"]) >= 0 else person["ship"]
			var to_index: int = person["target"]
			var a := _deck_point(from_index, Vector3(0, Rules.DECK_Y, 0))
			var b := _deck_point(to_index, Rules.boarder_spot(0) if to_index != person["ship"] else Rules.gunner_spot(person["slot"], -1))
			var k := clampf(1.0 - float(person["timer"]) / SWING_TIME, 0.0, 1.0)
			character.global_position = a.lerp(b, k) + Vector3.UP * sin(k * PI) * 3.0
			character.anim = "jump"
			var flat := b - a
			if Vector2(flat.x, flat.z).length() > 0.1:
				character.rotation.y = atan2(-flat.x, -flat.z)
		Mode.ABOARD:
			var target_look: Dictionary = _ships[person["target"]].get("look", {})
			if target_look.is_empty():
				return
			_reparent(character, target_look["body"])
			character.visible = true
			character.position = Rules.boarder_spot(_boarder_index(id))
			character.rotation.y = PI * 0.5 if int(person["ship"]) % 2 == 0 else -PI * 0.5
			character.holds_item = false
			character.anim = "idle"
		Mode.SWIM:
			if character.get_parent() != _effects:
				var at := character.global_position
				_reparent(character, _effects)
				character.global_position = Vector3(at.x, -0.9, at.z)
			character.visible = true
			character.anim = "crawl"
			# Zum eigenen Schiff zurückschwimmen
			var goal: Vector3 = _shown(person["ship"], 0.0)[0]
			var to := goal - character.global_position
			to.y = 0.0
			if to.length() > 3.0:
				character.global_position += to.normalized() * minf(3.0 * delta, to.length())
				character.rotation.y = atan2(-to.x, -to.z)
			character.global_position.y = -0.9


func _reparent(character: Character, parent: Node) -> void:
	if character.get_parent() != parent:
		character.reparent(parent, false)


func _deck_point(ship_index: int, local: Vector3) -> Vector3:
	var shown := _shown(ship_index, 0.0)
	return Rules.to_world(shown[0], shown[1], local)


func _boarder_index(id: int) -> int:
	var person: Dictionary = _people[id]
	var index := 0
	for other: int in _people:
		if other == id:
			break
		var p: Dictionary = _people[other]
		if p["mode"] == Mode.ABOARD and p["target"] == person["target"]:
			index += 1
	return index


## Zielanzeige: Ring dort, wo die Kugel ins Wasser ginge, und Punkte entlang der Flugbahn.
func _update_marker() -> void:
	if _marker.is_empty():
		return
	var root: Node3D = _marker["root"]
	var person: Dictionary = _people.get(local_id(), {})
	if person.is_empty() or person["role"] == "helm" or person["mode"] != Mode.DECK or _state != State.FIGHT \
			or float(_ships[person["ship"]]["sinking"]) >= 0.0:
		root.visible = false
		return
	root.visible = true
	var shown := _shown(person["ship"], 0.0)
	var rel := Rules.clamp_aim(_rel)
	var start := Rules.muzzle(shown[0], shown[1], rel, Rules.GUNNER_Z[int(person["slot"])])
	var vel := Rules.ball_velocity(shown[1], rel, _pitch)
	var land := Rules.landing(start, vel)
	(_marker["ring"] as Node3D).global_position = land + Vector3(0, 0.15, 0)
	var t_total := Rules.flight_time(start.y, _pitch)
	var dots: Array = _marker["dots"]
	for i in dots.size():
		var t := t_total * (i + 1) / (dots.size() + 1)
		(dots[i] as Node3D).global_position = start + vel * t + Vector3.DOWN * Rules.GRAVITY * t * t * 0.5
	var mat: StandardMaterial3D = _marker["mat"]
	mat.albedo_color = Look.MARKER_COLOR if int(person["load"]) >= LOAD_STEPS else Color(0.9, 0.9, 0.9, 0.45)


# --- Lokal: Eingaben, Kamera ----------------------------------------------------------

func _own_ship() -> int:
	var person: Dictionary = _people.get(local_id(), {})
	return -1 if person.is_empty() else int(person["ship"])


func _local_person() -> Dictionary:
	return _people.get(local_id(), {})


func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _bot or GameManager.local_menu_open:
		return
	var person := _local_person()
	if person.is_empty():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := 0.0026 * Settings.mouse("third_person")
		_rel = wrapf(_rel - event.relative.x * sens, -PI, PI)
		if person["role"] != "helm":
			_pitch = clampf(_pitch - event.relative.y * sens * 0.4, Rules.MIN_PITCH, Rules.MAX_PITCH)
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("primary"):
		_try_primary()
	elif event.is_action_pressed("interact"):
		_try_interact()


## {primary}: an Bord eines Gegners plündern, an der Kanone laden oder feuern.
func _try_primary() -> bool:
	var person := _local_person()
	if person.is_empty() or _state != State.FIGHT:
		return false
	if person["mode"] == Mode.ABOARD:
		if _load_cooldown > 0.0:
			return false
		_load_cooldown = PLUNDER_COOLDOWN
		rpc_server(&"_rpc_strike")
		return true
	if not _can_shoot(person) or _fire_cooldown > 0.0:
		return false
	if int(person["load"]) < LOAD_STEPS:
		if _load_cooldown > 0.0:
			return false
		_load_cooldown = LOAD_STEP_TIME
		if not is_server():
			person["load"] = int(person["load"]) + 1
			_on_loaded(local_id(), person["load"])
		rpc_server(&"_rpc_load")
		return true
	var rel := Rules.clamp_aim(_rel)
	_fire_cooldown = FIRE_COOLDOWN
	_load_cooldown = FIRE_COOLDOWN
	if not is_server():
		person["load"] = 0
	# Knall und Rauch sofort, die Kugel kommt vom Server
	var shown := _shown(person["ship"], 0.0)
	var pos := Rules.muzzle(shown[0], shown[1], rel, Rules.GUNNER_Z[int(person["slot"])])
	Sfx.play_at("explosion", pos, -2.0, 30.0, 0.15, 1.5)
	Look.muzzle_smoke(_effects, pos, Rules.ball_velocity(shown[1], rel, _pitch).normalized())
	rpc_server(&"_rpc_fire", rel, _pitch)
	return true


## {interact}: Enterer abwehren, entern oder vom Gegner zurückschwingen.
func _try_interact() -> bool:
	var person := _local_person()
	if person.is_empty() or _state != State.FIGHT:
		return false
	if person["mode"] == Mode.DECK and not _boarders_on(person["ship"]).is_empty():
		if _load_cooldown > 0.0:
			return false
		_load_cooldown = STRIKE_COOLDOWN
		rpc_server(&"_rpc_strike")
		return true
	if person["mode"] == Mode.DECK and person["role"] != "helm" and _board_target(person["ship"]) >= 0:
		rpc_server(&"_rpc_board")
		return true
	if person["mode"] == Mode.ABOARD and _gap(person["ship"], person["target"]) <= BOARD_RANGE:
		rpc_server(&"_rpc_board")
		return true
	return false


func _local_tick(delta: float) -> void:
	_load_cooldown = maxf(0.0, _load_cooldown - delta)
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	var person := _local_person()
	if person.is_empty():
		if Input.is_action_just_pressed("spectate_next"):
			_spectate = (_spectate + 1) % _ships.size()
		elif Input.is_action_just_pressed("spectate_prev"):
			_spectate = (_spectate + _ships.size() - 1) % _ships.size()
		var crew: Array = _ships[_spectate]["crew"]
		if not crew.is_empty():
			show_spectating(crew[0])
		return
	if _state != State.FIGHT:
		return
	var throttle := 0.0
	var rudder := 0.0
	if _bot:
		var steer := _bot_tick(delta)
		throttle = steer.x
		rudder = steer.y
	elif not GameManager.local_menu_open:
		throttle = Input.get_axis("move_back", "move_forward")
		rudder = Input.get_axis("move_left", "move_right")
	if person["role"] != "gunner":
		_helm_send -= delta
		var helm := Vector2(throttle, rudder)
		if _helm_send <= 0.0 or helm != _last_helm:
			_helm_send = 0.1
			_last_helm = helm
			_ships[person["ship"]]["rudder"] = rudder
			rpc_server(&"_rpc_helm", throttle, rudder)
	if person["role"] != "helm":
		person["pitch"] = _pitch
		person["rel"] = _rel
		_aim_send -= delta
		if _aim_send <= 0.0 and not is_server():
			_aim_send = 0.08
			rpc_server(&"_rpc_aim", _rel, _pitch)
		elif is_server():
			person["rel"] = _rel


## Welches Schiff hat man gerade vor Augen (das eigene, das geenterte, beim Zuschauen ein fremdes)?
func _view_ship() -> int:
	var person := _local_person()
	if person.is_empty():
		return _spectate
	if person["mode"] == Mode.ABOARD:
		return person["target"]
	return person["ship"]


## Verfolgerkamera schräg hinter dem Schiff in Blickrichtung; Kanoniere schauen über ihre Kanone.
func _place_camera(delta: float, snap: bool) -> void:
	if _ships.is_empty():
		return
	var index := _view_ship()
	var shown := _shown(index, 0.0)
	var person := _local_person()
	var yaw: float = shown[1] + (_rel if not person.is_empty() else 0.0)
	var gunner: bool = not person.is_empty() and person["role"] != "helm" and person["mode"] == Mode.DECK
	if gunner:
		yaw = shown[1] + Rules.clamp_aim(_rel)
	var dir := Rules.forward(yaw)
	var focus: Vector3 = shown[0] + Vector3(0, 2.5, 0)
	var reach := 0.0
	if gunner:
		reach = remap(_pitch, Rules.MIN_PITCH, Rules.MAX_PITCH, 0.0, 1.0)
	var distance := 15.0 + reach * 4.0
	var height := 6.5 + reach * 5.0
	var target_pos := focus - dir * distance + Vector3.UP * height
	var look_at_point := focus + dir * (10.0 + reach * 40.0)
	if snap or delta <= 0.0:
		_camera.global_position = target_pos
	else:
		_camera.global_position = _camera.global_position.lerp(target_pos, 1.0 - exp(-8.0 * delta))
	if not _camera.global_position.is_equal_approx(look_at_point):
		_camera.look_at(look_at_point, Vector3.UP)


# --- Testbots ----------------------------------------------------------------------

## Ein Bot spielt seine Rolle. Ergebnis: (Segel, Ruder) für Steuermann und Alleinsegler.
func _bot_tick(delta: float) -> Vector2:
	var person := _local_person()
	var steer := Vector2.ZERO
	if person["role"] != "gunner" and person["mode"] == Mode.DECK:
		steer = _bot_helm()
	_bot_think -= delta
	_bot_board_think -= delta
	match int(person["mode"]):
		Mode.ABOARD:
			if _bot_think <= 0.0:
				_bot_think = BotLevel.reaction(randf_range(0.45, 0.7))
				_try_primary()
				if float(person["timer"]) < ABOARD_MAX - 6.0 and randf() < 0.15:
					_try_interact()
			return steer
		Mode.DECK:
			pass
		_:
			return steer
	# Enterer an Bord: abwehren hat Vorrang
	if not _boarders_on(person["ship"]).is_empty():
		if _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(randf_range(0.5, 0.8))
			_try_interact()
		return steer
	if person["role"] == "helm":
		return steer
	# Entern, wenn ein Gegner längsseits liegt
	if _bot_board_think <= 0.0:
		_bot_board_think = 0.6
		var chance := 0.3 if person["role"] == "gunner" else 0.08
		if _board_target(person["ship"]) >= 0 and randf() < chance:
			_try_interact()
			return steer
	_bot_gunner(delta)
	return steer


## Zielen, laden, feuern auf das nächste Schiff in Reichweite der Breitseite.
func _bot_gunner(delta: float) -> void:
	var person := _local_person()
	var own: Dictionary = _ships[person["ship"]]
	var shot := _bot_solution(person)
	if shot.is_empty():
		# Bereitmachen: zur Seite des nächsten Gegners schauen
		var enemy := _bot_enemy(own["pos"])
		if enemy >= 0:
			var to: Vector3 = _ships[enemy]["pos"] - own["pos"]
			var rel := wrapf(atan2(-to.x, -to.z) - float(own["yaw"]), -PI, PI)
			_rel = lerp_angle(_rel, Rules.clamp_aim(rel), 1.0 - exp(-3.0 * delta))
		_pitch = lerpf(_pitch, 0.2, 1.0 - exp(-2.0 * delta))
	else:
		var want_rel: float = shot[0] + _bot_aim_error.x
		var want_pitch: float = clampf(shot[1] + _bot_aim_error.y, Rules.MIN_PITCH, Rules.MAX_PITCH)
		_rel = lerp_angle(_rel, want_rel, 1.0 - exp(-6.0 * delta))
		_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-6.0 * delta))
	if _bot_think > 0.0:
		return
	_bot_think = BotLevel.reaction(randf_range(0.35, 0.5))
	if int(person["load"]) < LOAD_STEPS:
		_try_primary()
		return
	if shot.is_empty():
		return
	if absf(wrapf(_rel - (shot[0] + _bot_aim_error.x), -PI, PI)) < 0.06 and Rules.aim_allowed(Rules.clamp_aim(_rel), _pitch):
		_try_primary()
		_bot_aim_error = Vector2(randf_range(-1.0, 1.0) * BotLevel.aim_error(0.035), randf_range(-1.0, 1.0) * BotLevel.aim_error(0.012))


## Nächster Gegner (Schiffsindex) zu einer Position oder -1.
func _bot_enemy(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in _ships.size():
		if i == _own_ship() or float(_ships[i]["sinking"]) >= 0.0:
			continue
		var d := (_ships[i]["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## Schusslösung [relative Gier, Winkel] auf den nächsten treffbaren Gegner, sonst leer.
## Der Gegner wird um die Flugzeit vorausgerechnet.
func _bot_solution(person: Dictionary) -> Array:
	var own: Dictionary = _ships[person["ship"]]
	var best: Array = []
	var best_d := INF
	for i in _ships.size():
		if i == int(person["ship"]) or float(_ships[i]["sinking"]) >= 0.0 or float(_ships[i]["shield"]) > 0.0:
			continue
		var enemy: Dictionary = _ships[i]
		var aim_at: Vector3 = enemy["pos"]
		var pitch := NAN
		for k in 3:
			var start := Rules.muzzle(own["pos"], own["yaw"], wrapf(atan2(-(aim_at - own["pos"]).x, -(aim_at - own["pos"]).z) - float(own["yaw"]), -PI, PI), Rules.GUNNER_Z[int(person["slot"])])
			var flat := Vector2(aim_at.x - start.x, aim_at.z - start.z)
			pitch = Rules.pitch_for(flat.length())
			if is_nan(pitch):
				break
			var t := flat.length() / (cos(pitch) * Rules.BALL_SPEED)
			aim_at = (enemy["pos"] as Vector3) + Rules.forward(enemy["yaw"]) * float(enemy["speed"]) * t
		if is_nan(pitch):
			continue
		var to := aim_at - (own["pos"] as Vector3)
		var rel := wrapf(atan2(-to.x, -to.z) - float(own["yaw"]), -PI, PI)
		if not Rules.aim_allowed(rel, pitch) or _island_between(own["pos"], aim_at):
			continue
		if to.length() < best_d:
			best_d = to.length()
			best = [rel, pitch]
	return best


## Steuermann: zur Schatzbucht und dort um die Insel kreisen (Schiffe mit geradem Index gegen, mit
## ungeradem im Uhrzeigersinn, so begegnen sie sich). Gegner mit freier Sicht bekommen die Breitseite,
## ganz nahe geht er längsseits und langsam (zum Entern). Truhen in der Nähe holt er, wenn er die
## Bucht nicht ohnehin hält. Felsen und Insel werden umfahren. Ergebnis: (Segel, Ruder).
func _bot_helm() -> Vector2:
	var index := _own_ship()
	var ship: Dictionary = _ships[index]
	var pos: Vector3 = ship["pos"]
	var yaw: float = ship["yaw"]
	var flat := Vector2(pos.x, pos.z)
	var turn := 1.0 if index % 2 == 0 else -1.0 # Umlaufrichtung um die Insel
	var tangent := Vector2(flat.y, -flat.x).normalized() * turn
	var desired := yaw
	var sail := 1.0
	var enemy := _bot_enemy(pos)
	var enemy_pos: Vector3 = _ships[enemy]["pos"] if enemy >= 0 else Vector3.INF
	var enemy_d := INF if enemy < 0 else enemy_pos.distance_to(pos)
	var chest_pos := Vector3.INF
	for chest: Dictionary in _chests.values():
		var c: Vector3 = chest["pos"]
		if c.distance_to(pos) < 40.0 and (chest_pos == Vector3.INF or c.distance_to(pos) < chest_pos.distance_to(pos)):
			chest_pos = c
	if flat.length() > _arena - 14.0:
		desired = atan2(pos.x, pos.z) # zur Mitte
	elif enemy >= 0 and enemy_d < 13.0:
		# Längsseits: gleicher Kurs wie der Gegner, langsam, Lücke zwischen den Bordwänden klein halten
		var their: float = _ships[enemy]["yaw"]
		desired = their if absf(wrapf(their - yaw, -PI, PI)) < PI / 2.0 else wrapf(their + PI, -PI, PI)
		if flat.length() > Rules.ZONE_RADIUS - 4.0:
			# Gemeinsam Richtung Bucht treiben, nicht aufs offene Meer
			desired = lerp_angle(desired, atan2(pos.x, pos.z), 0.5)
		var to := enemy_pos - pos
		var toward := wrapf(atan2(-to.x, -to.z) - desired, -PI, PI)
		var gap := Rules.ship_gap(pos, yaw, enemy_pos, _ships[enemy]["yaw"])
		if gap > 2.5:
			desired += signf(toward) * 0.3
		elif gap < 0.6:
			desired -= signf(toward) * 0.3
		sail = 0.35
	elif enemy >= 0 and enemy_d < 36.0 and not _island_between(pos, enemy_pos):
		var to := enemy_pos - pos
		var bearing := atan2(-to.x, -to.z)
		var a := wrapf(bearing + PI / 2.0, -PI, PI)
		var b := wrapf(bearing - PI / 2.0, -PI, PI)
		desired = a if absf(wrapf(a - yaw, -PI, PI)) < absf(wrapf(b - yaw, -PI, PI)) else b
		# Abstand halten: zu weit zudrehen, sonst langsam näher (zum Entern)
		var toward := wrapf(bearing - desired, -PI, PI)
		if enemy_d > 22.0:
			desired += signf(toward) * 0.4
		else:
			desired += signf(toward) * 0.15
		sail = 0.7
	elif chest_pos != Vector3.INF and _zone_owner != index:
		var to := chest_pos - pos
		desired = atan2(-to.x, -to.z)
	elif flat.length() > Rules.ZONE_RADIUS - 5.0:
		# In die Bucht, aber an der Insel vorbei
		var around := flat.normalized().rotated(-0.7 * turn) * (Rules.ISLAND_RADIUS + 7.0)
		var to := Vector3(around.x, 0, around.y) - pos
		desired = atan2(-to.x, -to.z)
	else:
		# In der Bucht kreisen
		var inward := -flat.normalized() * clampf((flat.length() - 15.0) / 6.0, -1.0, 1.0)
		var dir := tangent + inward * 0.6
		desired = atan2(-dir.x, -dir.y)
		sail = 0.6
	# Insel nicht rammen
	var ahead := flat + Vector2(-sin(desired), -cos(desired)) * 12.0
	if ahead.length() < Rules.ISLAND_RADIUS + 5.0:
		desired = atan2(-tangent.x, -tangent.y)
	var diff := wrapf(desired - yaw, -PI, PI)
	var rudder := clampf(-diff * 2.0, -1.0, 1.0)
	var throttle := signf(sail - float(ship["sail"])) if absf(sail - float(ship["sail"])) > 0.05 else 0.0
	return Vector2(throttle, rudder)


## Liegt die Insel zwischen zwei Punkten (Kugeln schlügen dort ein)?
static func _island_between(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var seg := q - p
	var t := clampf(-p.dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
	return (p + seg * t).length() < Rules.ISLAND_RADIUS + 1.5


## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_status_label = _make_label(24, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-330, 10)
	_status_label.custom_minimum_size = Vector2(660, 0)
	_hud.add_child(_status_label)
	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -170)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_role_label = _make_label(22, Color(1, 0.95, 0.8))
	_role_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_role_label.position = Vector2(16, -96)
	_role_label.custom_minimum_size = Vector2(420, 0)
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud.add_child(_role_label)
	_load_label = _make_label(26, Color.WHITE)
	_load_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_load_label.position = Vector2(-436, -96)
	_load_label.custom_minimum_size = Vector2(420, 0)
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_load_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(_load_label)
	_hint_label = _make_label(20, Color(0.92, 0.92, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-460, -40)
	_hint_label.custom_minimum_size = Vector2(920, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_score_label = _make_label(20, Color(1, 0.92, 0.7))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(_score_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_hud()


## Rolle und Schiff groß zum Start (auf jedem Rechner selbst, nichts geht übers Netz).
func _start_help() -> void:
	if _help == null:
		return
	var person := _local_person()
	if person.is_empty():
		_help.intro("Die Schiffe kämpfen um Gold. Wer am Ende am meisten hat, gewinnt.")
		return
	var ship: Dictionary = _ships[person["ship"]]
	var goal: String = {
		"helm": "Du bist STEUERMANN: Segel in die Schatzbucht und dreh die Kanonen zum Gegner!",
		"gunner": "Du bist KANONIER: 3× {primary} laden, dann {primary}: Feuer!",
		"solo": "Du bist KAPITÄN: {move} segeln, 3× {primary} laden, dann Feuer!",
	}.get(person["role"], "Sammelt mehr Gold als die anderen Schiffe!")
	_help.intro(goal, "Dein Schiff: %s" % ship["name"], ship["color"], [
		"Gold gewinnt: Die Schatzbucht (Bojenring um die Insel) zahlt, aber nur, solange ihr allein drin seid.",
		"Kanonen: 3× {primary} laden, dann {primary} feuern. Treffer und versenkte Schiffe geben auch Gold.",
		"Gegner direkt daneben: {interact} entert, drüben plündert {primary} seine Truhe. Treibende Truhen einsammeln!",
	])
	if person["role"] != "gunner":
		_bay_marker = Node3D.new()
		_effects.add_child(_bay_marker)
		_bay_marker.position = Vector3(0, 2.0, 0)
		_help.add_marker(_bay_marker, "Schatzbucht ▼", Color(1, 0.85, 0.35), 4.0)


## Nächster Schritt der eigenen Rolle (erste Sekunden), Bucht-Regel und Entern erklären.
func _update_help(person: Dictionary) -> void:
	if _help == null:
		return
	if _state != State.FIGHT or person.is_empty():
		_help.step("")
		return
	var ship_index: int = person["ship"]
	if _zone_owner == ship_index:
		_help.explain_once("bucht", "Ihr haltet die Schatzbucht: +%d Gold pro Sekunde, solange ihr allein drin seid!" % int(ZONE_GOLD * (2.0 if _rush else 1.0)))
	elif _zone_owner == -2:
		_help.explain_once("umkaempft", "Schatzbucht umkämpft: Sie zahlt nur, wenn ein Schiff allein drin liegt. Vertreibt die anderen!")
	if _bay_marker and (_help.elapsed > HELP_BAY_TIME or _zone_owner == ship_index):
		_help.remove_marker(_bay_marker)
		_bay_marker.queue_free()
		_bay_marker = null
	if int(person["mode"]) == Mode.DECK and person["role"] != "helm" and _board_target(ship_index) >= 0:
		_help.explain_once("entern", "Gegner direkt neben euch: {interact} zum Entern, drüben {primary}: Gold plündern!")
	var text := ""
	if _help.elapsed < HELP_STEP_TIME and int(person["mode"]) == Mode.DECK:
		match person["role"]:
			"helm":
				text = "{move_forward} Segel setzen, {move_left} / {move_right} lenken: ab in den Bojenring um die Insel!"
			_:
				var steps := int(person["load"])
				text = "Geladen! Ziel mit der Maus auf ein Schiff, {primary}: Feuer!" if steps >= LOAD_STEPS \
						else "{primary} drücken: Kanone laden (%d/%d)" % [steps, LOAD_STEPS]
	_help.step(text)


func _update_hud() -> void:
	if _status_label == null:
		return
	var seconds := ceili(_time_left)
	var zone := "Schatzbucht frei"
	if _zone_owner == -2:
		zone = "Schatzbucht umkämpft!"
	elif _zone_owner >= 0:
		zone = "Schatzbucht: %s" % _ships[_zone_owner]["name"]
	_status_label.text = "%d:%02d   ·   %s%s" % [seconds / 60, seconds % 60, zone, "   ·   GOLDRAUSCH" if _rush else ""]
	_update_scores()
	var person := _local_person()
	_update_help(person)
	if person.is_empty():
		_role_label.text = ""
		_load_label.text = ""
		_hint_label.text = Keybinds.fill("Du schaust zu ({spectate_prev} / {spectate_next}: Schiff wechseln)")
		return
	var ship: Dictionary = _ships[person["ship"]]
	var hp_bar := ceili(float(ship["hp"]) / float(ship["max_hp"]) * 10.0)
	var role: String = { "helm": "Steuermann", "gunner": "Kanonier", "solo": "Kapitän (allein)" }.get(person["role"], "")
	_role_label.text = "%s · %s\nRumpf %s" % [role, ship["name"], "■".repeat(hp_bar) + "□".repeat(10 - hp_bar)]
	_load_label.text = ""
	var hint := ""
	match int(person["mode"]):
		Mode.DECK:
			if float(ship["sinking"]) >= 0.0:
				hint = "Das Schiff sinkt …"
			elif not _boarders_on(person["ship"]).is_empty():
				hint = Keybinds.fill("Enterer an Bord!  {interact}: Säbelhieb")
			elif person["role"] == "helm":
				hint = Keybinds.fill("{move_forward} / {move_back} Segel  ·  {move_left} / {move_right} Ruder  ·  Maus umschauen")
			else:
				var steps := int(person["load"])
				_load_label.text = "Kanone %s" % ("●".repeat(steps) + "○".repeat(LOAD_STEPS - steps))
				hint = Keybinds.fill("{primary} laden (3×), dann {primary} Feuer  ·  Maus zielen")
				if steps >= LOAD_STEPS:
					_load_label.text = "Kanone geladen!"
				if person["role"] == "solo":
					hint = Keybinds.fill("{move} segeln  ·  ") + hint
				if _board_target(person["ship"]) >= 0:
					hint += Keybinds.fill("  ·  {interact}: Entern!")
		Mode.SWING:
			hint = "Hinüberschwingen …"
		Mode.ABOARD:
			hint = Keybinds.fill("Geentert!  {primary}: Gold plündern")
			if _gap(person["ship"], person["target"]) <= BOARD_RANGE:
				hint += Keybinds.fill("  ·  {interact}: zurück aufs eigene Schiff")
			_load_label.text = "Leben %s" % ("♥".repeat(maxi(0, int(person["hp"]))))
		Mode.SWIM:
			hint = "Über Bord! Du schwimmst zurück …"
	if _state != State.FIGHT:
		hint = ""
	_hint_label.text = hint


func _update_scores() -> void:
	if _score_label == null:
		return
	var order: Array = range(_ships.size())
	order.sort_custom(func(a: int, b: int) -> bool: return float(_ships[a]["gold"]) > float(_ships[b]["gold"]))
	var lines: Array[String] = ["Gold"]
	for i: int in order:
		lines.append("%s  %d" % [_ships[i]["name"], int(floorf(float(_ships[i]["gold"])))])
	_score_label.text = "\n".join(lines)


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 6:
		_feed.get_child(0).free()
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
