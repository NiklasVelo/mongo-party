extends Minigame
## Piratenschiffe: Seeschlacht mit großen Schiffen auf einer großen Karte voller Inseln. Jede
## Mannschaft (oder jeder allein) hat ein eigenes Schiff, auf dessen Deck die Figuren frei herumlaufen.
## Wer an eine Station geht und {interact} drückt, übernimmt sie:
##   Steuer  – segeln und lenken (das Schiff fährt sonst mit dem gesetzten Segel geradeaus weiter),
##   Mast    – hochklettern in den Ausguck: weite Sicht über den Nebel, gesichtete Gegner sieht die
##             ganze Mannschaft markiert,
##   Kanonen – drei an jeder Bordwand: mit der Maus zielen, {primary} feuern, dann nachladen.
## Wessen Schiff sinkt, ist raus. Nach drei Minuten (oder wenn nur noch ein Schiff schwimmt) zählt:
## Schwimmende vor Versenkten, untereinander nach Restleben; Versenkte nach der Reihenfolge des Sinkens.
##
## Entern: Berühren sich zwei Rümpfe (Rammen, Längsseitsgehen), hängen Enterhaken sie für einige Sekunden
## aneinander (langsam, zusammengezogen, Leinen sichtbar). Solange sie verhakt oder ganz nah sind, springt
## man an der Reling mit {jump} hinüber und wieder zurück. Drüben läuft man auf dem fremden Deck wie auf
## dem eigenen, nimmt freie Stationen (Steuer, Kanonen) und schubst mit {primary} Gegner von ihren
## Stationen; ein geschubster Enterer fliegt zurück auf sein Schiff, wenn es noch nah ist. Sinkt das
## Schiff, auf dem man steht, sinkt man mit (raus). Sinkt das eigene, während man drüben ist, ist man
## ebenfalls raus: Gewertet wird je Schiff, ein Schiffbrüchiger hätte nichts mehr zu gewinnen.
## Spieler haben dazu "home" (ihr Schiff, Mannschaft und Wertung) und "ship" (das Deck, auf dem sie stehen).
##
## Mannschaften: Teams des Frameworks; ohne Teams (2 und 3 Spieler) segelt jeder allein und muss
## zwischen Steuer und Kanonen hin- und herlaufen (schiff_rules.gd, make_crews).
##
## Netz: Der Server rechnet Schiffe, Kugeln, Treffer und wer an welcher Station steht. Die Schiffe laufen
## auf den Clients über den Netz-Sync (RemoteMotion, Standard Extrapolation wie bei den Fahrzeugen).
## Die Figuren laufen in Schiffskoordinaten: Jeder bewegt seine eigene Figur selbst und schickt die
## Deckposition (der Server hält sie auf dem Deck); weil die Figuren am Schiff hängen, fahren sie
## ruckelfrei mit, egal wie das Schiff gerade über das Netz kommt. Kugeln fliegen auf allen Rechnern gleich.
##
## Hilfen (minigames/shared/game_help.gd): Ziel und Schiff groß zum Start, beim ersten Mal die drei
## Stationen, die Station in Reichweite leuchtet und zeigt ihre Taste, in den ersten Sekunden der
## nächste Schritt, Erklärungen beim ersten Treffer und beim ersten Blick aus dem Ausguck.

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const Look := preload("res://minigames/piratenschiffe/schiff_look.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const Explosion := preload("res://core/explosion.gd")
const CmdLine := preload("res://core/cmdline.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
## So lange zeigt die Hinweiszeile den nächsten Schritt.
const HELP_STEP_TIME := 30.0

## Schiffsnamen und -farben (wie die Teams in info.tres, auch wenn jeder allein segelt)
const SHIP_NAMES: Array[String] = ["Die Rotbärte", "Die Seeteufel", "Die Krakenbande", "Die Möwenschrecks"]
const SHIP_COLORS: Array[Color] = [Color(0.92, 0.25, 0.2), Color(0.22, 0.5, 0.95), Color(0.66, 0.36, 0.9), Color(0.35, 0.8, 0.3)]

const GAME_ID := "piratenschiffe"
const ROUND_TIME := 180.0
const END_TIME := 3.5
const STATE_INTERVAL := 0.05
const WALK_INTERVAL := 0.066
const SINK_TIME := 6.0
const BALL_LIFE := 7.0
const CLIMB_TIME := 1.1
## Zwei Schiffe rammen sich höchstens so oft (Sekunden), sonst zählt ein Zusammenstoß mehrfach
const RAM_COOLDOWN := 1.2
## So lange dauert der Sprung aufs andere Deck (nur Bild)
const HOP_TIME := 0.45
## Nebel (Dichte) an Deck, im Ausguck und beim Zuschauen
const FOG_DECK := 0.003
const FOG_NEST := 0.001
const FOG_WATCH := 0.002

enum State { WAITING, FIGHT, END, DONE }

@onready var _world_root: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud
@onready var _env: Environment = ($WorldEnvironment as WorldEnvironment).environment

var _state := State.WAITING
var _time_left := ROUND_TIME
var _arena := 180.0
var _islands: Array = []
## Schiffe: Index -> { "crew", "name", "color", "pos", "yaw", "speed", "sail", "rudder", "throttle",
##   "hp", "max_hp", "sunk" (-1 schwimmt, sonst Reihenfolge des Sinkens), "sink_age", "reload"
##   (Station -> Sekunden bis geladen), "look" (nur mit Bild), "motion" (nur Clients) }
var _ships: Array = []
## Spieler -> { "home" (eigenes Schiff), "ship" (Schiff, auf dem man steht; anders nach dem Entern),
##   "deck" (Vector2 lokal x/z), "facing" (lokal), "station" (-1 keine), "rel", "pitch",
##   "alive", "moving", "climb" (0 Deck … 1 Ausguck), "shown" (gezeigte Deckposition), "character",
##   "hop" (Sekunden Sprung übrig), "hop_from" (Startpunkt des Sprungs, lokal im neuen Schiff) }
var _people: Dictionary = {}
## Kugeln: Kennung -> { "owner", "ship", "pos", "last", "vel", "age", "node" }
var _balls: Dictionary = {}
## Zähler der Ereignisse, die alle Rechner gleich sehen müssen (Netztest tools/piratenschiffe_lauf.sh)
var event_counts := { "schuss": 0, "treffer": 0, "versenkt": 0, "station": 0, "haken": 0, "entern": 0, "schubser": 0 }
## Verhakte Schiffe: "a:b" (a < b) -> Sekunden bis die Haken losgehen (Server rechnet, Clients zählen nur
## zur Anzeige mit und löschen erst, wenn der Server es meldet)
var _hooks: Dictionary = {}
## Wertung je Schiff (Rules.rank_value), wie vom Server verkündet
var final_values: Array = []

# Nur Server
var _timer := 0.0
var _next_id := 1
var _state_send := 0.0
var _sim_time := 0.0
var _sunk_count := 0
var _hits: Dictionary = {} # Spieler -> Treffer (Rekord)
var _ram_cool: Dictionary = {} # "a:b" -> Sekunden
var _stun: Dictionary = {} # Spieler -> Sekunden, die er nach einem Schubser keine Station nimmt
var _shove_cool: Dictionary = {} # Spieler -> Sekunden bis zum nächsten Schubser

# Lokal
var _camera: Camera3D
var _cam_yaw := 0.0 # Blickrichtung der Kamera (Welt)
var _cam_pitch := 0.3 # Höhe der Kamera (Bogenmaß, positiv = von oben)
var _rel := -PI / 2.0 # Zielrichtung an der Kanone relativ zum Schiff
var _pitch := 0.08
var _walk_send := 0.0
var _helm_send := 0.0
var _aim_send := 0.0
var _last_helm := Vector2(INF, INF)
var _last_walk := Vector3(INF, INF, INF)
var _fire_cooldown := 0.0
var _use_cooldown := 0.0
var _spectate := 0
var _near_station := -1
var _board_target := -1 # Schiff, auf das man gerade springen könnte
var _shove_send := 0.0
var _ropes: Dictionary = {} # "a:b" -> [Leine, Leine]
var _marker: Dictionary = {}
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
var _flash := {} # Station -> Sekunden (eigenes Schiff: Station leuchtet kurz auf, wenn man sie nimmt)

# Nur Testbots
var _bot := false
var _bot_think := 0.0
var _bot_want := -1
var _bot_commit := 0.0
var _bot_aim_error := Vector2.ZERO


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	var crews := Rules.make_crews(p_players, p_teams)
	_arena = Rules.arena_radius(crews.size())
	_islands = Rules.islands(crews.size())
	var biggest := 0
	for crew: Array in crews:
		biggest = maxi(biggest, crew.size())
	for i in crews.size():
		var crew: Array = crews[i]
		var spawn := Rules.spawn(i, crews.size())
		var hp := Rules.max_hp(crew.size(), biggest)
		_ships.append({ "crew": crew.duplicate(), "name": _ship_name(i, crew), "color": _ship_color(i, crew),
				"pos": spawn[0], "yaw": spawn[1], "speed": 0.0, "sail": 0.0, "rudder": 0.0, "throttle": 0.0,
				"hp": hp, "max_hp": hp, "sunk": -1, "sink_age": 0.0, "reload": {} })
		for k in crew.size():
			var deck := Rules.deck_start(k)
			_people[crew[k]] = { "home": i, "ship": i, "deck": deck, "hop": 0.0, "hop_from": Vector3.ZERO, "shown": deck, "facing": 0.0, "station": -1, "rel": -PI / 2.0,
					"pitch": 0.08, "alive": true, "moving": false, "climb": 0.0, "character": null }
	var own: Dictionary = _people.get(local_id(), {})
	if not own.is_empty():
		_spectate = int(own["home"])
	_cam_yaw = float(_ships[_spectate]["yaw"]) if not _ships.is_empty() else 0.0
	if NetworkManager.is_dedicated_server():
		return
	Look.build_world(_world_root, _arena, _islands)
	_env.fog_density = FOG_DECK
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
	_camera.fov = 66.0
	_camera.far = 900.0
	add_child(_camera)
	_camera.current = true
	_update_visuals(0.0)
	_place_camera(0.0, true)
	_build_hud()
	_help = GameHelp.make(self, GAME_ID)
	_help.step_bottom = 140.0 # über Schiff, Kanone und Tastenzeile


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


func _process(delta: float) -> void:
	_wave_time += delta
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	if not is_server():
		# Ladezeiten zählt jeder Rechner selbst (Anzeige); der Server prüft mit seinen eigenen
		for ship: Dictionary in _ships:
			_tick_reload(ship, delta)
		for key: String in _hooks:
			_hooks[key] = maxf(0.0, float(_hooks[key]) - delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		match _state:
			State.FIGHT:
				_timer -= delta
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
		_update_hud(delta)


func _physics_process(delta: float) -> void:
	_advance_balls(delta)
	if is_server() and _state == State.FIGHT:
		_server_tick(delta)


func _tick_reload(ship: Dictionary, delta: float) -> void:
	var reload: Dictionary = ship["reload"]
	for station: int in reload.keys():
		reload[station] = float(reload[station]) - delta
		if float(reload[station]) <= 0.0:
			reload.erase(station)


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_sim_time += delta
	var afloat: Array = []
	var afloat_index: Array = []
	for i in _ships.size():
		var ship: Dictionary = _ships[i]
		_tick_reload(ship, delta)
		if int(ship["sunk"]) >= 0:
			ship["sink_age"] = float(ship["sink_age"]) + delta
			ship["speed"] = 0.0
			continue
		var throttle := 0.0
		if occupant(i, Rules.HELM) >= 0:
			throttle = ship["throttle"]
		else:
			ship["rudder"] = move_toward(float(ship["rudder"]), 0.0, Rules.RUDDER_RETURN * delta)
		Rules.step(ship, throttle, delta)
		afloat.append(ship)
		afloat_index.append(i)
	for key: String in _ram_cool.keys():
		_ram_cool[key] = float(_ram_cool[key]) - delta
		if float(_ram_cool[key]) <= 0.0:
			_ram_cool.erase(key)
	var bumps := Rules.resolve(afloat, _arena, _islands)
	for bump: Array in bumps:
		var a: int = afloat_index[bump[0]]
		var b: int = afloat_index[bump[1]]
		var damage := Rules.ram_damage(bump[2])
		var key := "%d:%d" % [a, b]
		if damage <= 0.0 or _ram_cool.has(key):
			continue
		_ram_cool[key] = RAM_COOLDOWN
		var where := ((_ships[a]["pos"] as Vector3) + (_ships[b]["pos"] as Vector3)) / 2.0 + Vector3(0, 1.5, 0)
		_server_damage(a, damage, b, -1, where, -1)
		_server_damage(b, damage, a, -1, where, -1)
	_server_hooks(bumps, afloat_index, delta)
	for timers: Dictionary in [_stun, _shove_cool]:
		for id: int in timers.keys():
			timers[id] = float(timers[id]) - delta
			if float(timers[id]) <= 0.0:
				timers.erase(id)
	_state_send -= delta
	if _state_send <= 0.0:
		_state_send = STATE_INTERVAL
		_broadcast_state()


## Enterhaken: Rümpfe, die sich berühren, verhaken sich (oder frischen die Zeit auf). Verhakte Schiffe
## fahren langsam und werden zusammengezogen; nach HOOK_TIME ohne Berührung, beim Auseinanderreißen
## oder Sinken gehen die Haken los.
func _server_hooks(bumps: Array, afloat_index: Array, delta: float) -> void:
	var touched := {}
	for bump: Array in bumps:
		touched[_hook_key(afloat_index[bump[0]], afloat_index[bump[1]])] = true
	for key: String in touched:
		var pair := _hook_pair(key)
		# Neu verhakt (oder schon eine Weile her): allen melden; sonst still auffrischen
		if float(_hooks.get(key, 0.0)) < Rules.HOOK_TIME - 1.0:
			_on_hook(pair[0], pair[1], Rules.HOOK_TIME)
			rpc_clients(&"_rpc_hook", pair[0], pair[1], Rules.HOOK_TIME)
		else:
			_hooks[key] = Rules.HOOK_TIME
	for key: String in _hooks.keys():
		var pair := _hook_pair(key)
		var a: Dictionary = _ships[pair[0]]
		var b: Dictionary = _ships[pair[1]]
		if not touched.has(key):
			_hooks[key] = float(_hooks[key]) - delta
		var gap := Rules.hull_gap(a["pos"], a["yaw"], b["pos"], b["yaw"])
		if float(_hooks[key]) <= 0.0 or float(gap[0]) > Rules.HOOK_BREAK or int(a["sunk"]) >= 0 or int(b["sunk"]) >= 0:
			_on_hook(pair[0], pair[1], 0.0)
			rpc_clients(&"_rpc_hook", pair[0], pair[1], 0.0)
			continue
		for ship: Dictionary in [a, b]:
			ship["speed"] = clampf(float(ship["speed"]), -Rules.HOOK_SPEED, Rules.HOOK_SPEED)
		if absf(float(gap[0]) - Rules.HOOK_GAP) > 0.05:
			# Zusammenziehen (oder nach dem Rammen etwas auseinander, damit sie längsseits liegen)
			var pull := clampf(float(gap[0]) - Rules.HOOK_GAP, -Rules.HOOK_PULL * delta, Rules.HOOK_PULL * delta) / 2.0
			var normal: Vector2 = gap[1]
			a["pos"] = (a["pos"] as Vector3) - Vector3(normal.x, 0, normal.y) * pull
			b["pos"] = (b["pos"] as Vector3) + Vector3(normal.x, 0, normal.y) * pull


static func _hook_key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


static func _hook_pair(key: String) -> Array:
	var parts := key.split(":")
	return [int(parts[0]), int(parts[1])]


## Kann man zwischen diesen Schiffen hin und her springen (verhakt oder Rümpfe ganz nah, beide schwimmen)?
func can_board(from: int, to: int) -> bool:
	if from == to or from < 0 or to < 0 or from >= _ships.size() or to >= _ships.size():
		return false
	if int(_ships[from]["sunk"]) >= 0 or int(_ships[to]["sunk"]) >= 0:
		return false
	if _hooks.has(_hook_key(from, to)):
		return true
	var gap := Rules.hull_gap(_ships[from]["pos"], _ships[from]["yaw"], _ships[to]["pos"], _ships[to]["yaw"])
	return float(gap[0]) < Rules.NEAR_GAP


## Landepunkt (Deck von to), wenn dieser Spieler von seinem Platz aus auf Schiff to springen kann, sonst
## Vector2.INF. extra: Spielraum für den Server (die Deckposition kommt etwas verspätet an).
func board_spot(id: int, to: int, extra := 0.0) -> Vector2:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not can_board(person["ship"], to):
		return Vector2.INF
	var from: Dictionary = _ships[person["ship"]]
	var target: Dictionary = _ships[to]
	return Rules.board_spot(from["pos"], from["yaw"], person["deck"], target["pos"], target["yaw"], Rules.BOARD_REACH + extra)


## Wen würde dieser Spieler schubsen? Den nächsten Gegner auf demselben Deck in Reichweite (nicht oben
## im Ausguck), sonst -1. Mannschaftskameraden schubst man nicht.
func shove_target(id: int) -> int:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return -1
	var best := -1
	var best_d := Rules.SHOVE_RANGE
	for other: int in _people:
		var victim: Dictionary = _people[other]
		if other == id or not victim["alive"] or int(victim["ship"]) != int(person["ship"]) \
				or int(victim["home"]) == int(person["home"]) or int(victim["station"]) == Rules.MAST:
			continue
		var d := (victim["deck"] as Vector2).distance_to(person["deck"])
		if d <= best_d:
			best_d = d
			best = other
	return best


## Wer steht auf Schiff ship_index an dieser Station? Spieler-ID oder -1.
func occupant(ship_index: int, station: int) -> int:
	for id: int in _people:
		var person: Dictionary = _people[id]
		if int(person["ship"]) == ship_index and int(person["station"]) == station and person["alive"]:
			return id
	return -1


func _broadcast_state() -> void:
	var ships: Array = []
	for ship: Dictionary in _ships:
		var pos: Vector3 = ship["pos"]
		ships.append([pos.x, pos.z, ship["yaw"], ship["speed"], snappedf(float(ship["hp"]), 0.1), ship["sail"], ship["rudder"]])
	var people := {}
	for id: int in _people:
		var person: Dictionary = _people[id]
		var deck: Vector2 = person["deck"]
		people[id] = [deck.x, deck.y, person["facing"], person["station"], person["rel"], person["pitch"], person["ship"]]
	rpc_clients(&"_rpc_state", _sim_time, ships, people, _timer)


## Schaden an einem Schiff (Kugel oder Rammen). ball_id -1 = Rammen.
func _server_damage(ship_index: int, damage: float, by_ship: int, by_player: int, pos: Vector3, ball_id: int) -> void:
	var ship: Dictionary = _ships[ship_index]
	if int(ship["sunk"]) >= 0 or _state != State.FIGHT:
		return
	ship["hp"] = maxf(0.0, float(ship["hp"]) - damage)
	# Treffer für den Rekord; ein Enterer an fremder Kanone zählt sein eigenes Schiff nicht
	if ball_id >= 0 and players.has(by_player) and int(_people.get(by_player, {}).get("home", -1)) != ship_index:
		_hits[by_player] = int(_hits.get(by_player, 0)) + 1
	_on_hit(ball_id, ship_index, by_ship, pos, damage)
	rpc_clients(&"_rpc_hit", ball_id, ship_index, by_ship, pos, damage)
	if float(ship["hp"]) <= 0.0:
		var order := _sunk_count
		_sunk_count += 1
		NetworkManager.log_info("Piratenschiffe: %s versenkt %s (%d.)" % [_ships[by_ship]["name"], ship["name"], order + 1])
		_on_sunk(ship_index, order, by_ship)
		rpc_clients(&"_rpc_sunk", ship_index, order, by_ship)
		if _ships.size() > 1 and _afloat_count() <= 1:
			_end_fight()


func _afloat_count() -> int:
	var count := 0
	for ship: Dictionary in _ships:
		if int(ship["sunk"]) < 0:
			count += 1
	return count


func _values() -> Array:
	return _ships.map(func(s: Dictionary) -> float: return Rules.rank_value(s["hp"], s["max_hp"], s["sunk"]))


func _end_fight() -> void:
	if _state != State.FIGHT:
		return
	_timer = END_TIME
	var values := _values()
	_on_end(values)
	rpc_clients(&"_rpc_end", values)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var values := _values()
	var ranking: Array
	if is_team_mode():
		ranking = make_team_ranking(values)
	else:
		var by_player := {}
		for i in _ships.size():
			for id: int in _ships[i]["crew"]:
				by_player[id] = values[i]
		ranking = make_ranking(by_player)
	var best_hits := 0
	var best_id := -1
	for id: int in _hits:
		if int(_hits[id]) > best_hits:
			best_hits = int(_hits[id])
			best_id = id
	if best_id >= 0 and _hits.values().count(best_hits) == 1:
		report_record([best_id], best_hits)
	var best := 0
	for i in _ships.size():
		if float(values[i]) > float(values[best]):
			best = i
	var winners: Array = []
	for i in _ships.size():
		if is_equal_approx(float(values[i]), float(values[best])):
			winners.append(i)
	var names: Array = winners.map(func(i: int) -> String: return _ships[i]["name"])
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	if _afloat_count() == 1 and _ships.size() > 1:
		text = "%s gewinnt: als letztes Schiff über Wasser!" % names[0]
	elif _afloat_count() > 1:
		text = "Zeit um! %s %s mit dem heilsten Rumpf." % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	NetworkManager.log_info("Piratenschiffe: Endstand %s" % str(values))
	_on_game_over(text, winners, values)
	rpc_clients(&"_rpc_game_over", text, winners, values)
	finish(ranking)


# --- Server: Eingaben ----------------------------------------------------------------

## Eigene Figur auf dem Deck (lokale Koordinaten des Schiffs ship) und Blickrichtung. Meldungen für
## ein anderes Schiff als das, auf dem der Server einen sieht (kurz nach dem Entern), zählen nicht.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_walk(ship: int, x: float, z: float, facing: float) -> void:
	if is_server() and int(_people.get(get_sender_id(), {}).get("ship", -1)) == ship:
		_server_walk(get_sender_id(), x, z, facing)


func _server_walk(id: int, x: float, z: float, facing: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or int(person["station"]) >= 0 \
			or not is_finite(x) or not is_finite(z) or not is_finite(facing):
		return
	person["deck"] = Rules.clamp_deck(Vector2(x, z))
	person["facing"] = wrapf(facing, -PI, PI)


## Station übernehmen (Index) oder verlassen (-1).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_use(station: int) -> void:
	if is_server() and NetworkManager.allow_request(get_sender_id(), "station", 150):
		_server_use(get_sender_id(), station)


func _server_use(id: int, station: int) -> bool:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or _state != State.FIGHT:
		return false
	var ship_index: int = person["ship"]
	if station >= 0 and _stun.has(id):
		return false
	if station < 0:
		if int(person["station"]) < 0:
			return false
		_set_station(id, -1)
		return true
	if station >= Rules.STATIONS.size() or int(person["station"]) >= 0 or occupant(ship_index, station) >= 0:
		return false
	if (person["deck"] as Vector2).distance_to(Rules.station_spot(station)) > Rules.USE_RANGE + 0.8:
		return false
	_set_station(id, station)
	return true


func _set_station(id: int, station: int) -> void:
	var person: Dictionary = _people[id]
	var deck: Vector2 = person["deck"]
	if station >= 0:
		deck = Rules.station_spot(station)
	elif int(person["station"]) >= 0:
		deck = Rules.station_spot(int(person["station"]))
	_on_station(id, station, deck.x, deck.y)
	rpc_clients(&"_rpc_station", id, station, deck.x, deck.y)


## Entern: auf das Schiff target springen (oder zurück aufs eigene).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_board(target: int) -> void:
	if is_server() and NetworkManager.allow_request(get_sender_id(), "board", 250):
		_server_board(get_sender_id(), target)


func _server_board(id: int, target: int) -> bool:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or int(person["station"]) >= 0 or _stun.has(id):
		return false
	var spot := board_spot(id, target, 0.8)
	if not spot.is_finite():
		return false
	_on_board(id, target, spot.x, spot.y)
	rpc_clients(&"_rpc_boarded", id, target, spot.x, spot.y)
	return true


## Schubsen ({primary} frei an Deck): der nächste Gegner in Reichweite verliert seine Station.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_shove() -> void:
	if is_server():
		_server_shove(get_sender_id())


func _server_shove(id: int) -> bool:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or int(person["station"]) >= 0 \
			or _stun.has(id) or _shove_cool.has(id):
		return false
	var victim_id := shove_target(id)
	if victim_id < 0:
		return false
	_shove_cool[id] = Rules.SHOVE_COOLDOWN
	_stun[victim_id] = Rules.SHOVE_STUN
	var victim: Dictionary = _people[victim_id]
	var off: Vector2 = (victim["deck"] as Vector2) - (person["deck"] as Vector2)
	var dir := off.normalized() if off.length() > 0.05 else Vector2(signf(float((victim["deck"] as Vector2).x) + 0.01), 0)
	var ship_index: int = victim["ship"]
	var home: int = victim["home"]
	var spot := Rules.clamp_deck((victim["deck"] as Vector2) + dir * Rules.SHOVE_PUSH)
	if ship_index != home and can_board(ship_index, home):
		# Ein Enterer fliegt über die Reling zurück auf sein eigenes Schiff
		var from: Dictionary = _ships[ship_index]
		var to: Dictionary = _ships[home]
		var back := Rules.board_spot(from["pos"], from["yaw"], victim["deck"], to["pos"], to["yaw"], 1000.0)
		if back.is_finite():
			ship_index = home
			spot = back
	_on_shove(id, victim_id, ship_index, spot.x, spot.y)
	rpc_clients(&"_rpc_shoved", id, victim_id, ship_index, spot.x, spot.y)
	return true


## Segel und Ruder vom Steuermann.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_helm(throttle: float, rudder: float) -> void:
	if is_server():
		_server_helm(get_sender_id(), throttle, rudder)


func _server_helm(id: int, throttle: float, rudder: float) -> void:
	if not is_finite(throttle) or not is_finite(rudder):
		return
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or int(person["station"]) != Rules.HELM or not person["alive"]:
		return
	var ship: Dictionary = _ships[person["ship"]]
	ship["throttle"] = clampf(throttle, -1.0, 1.0)
	ship["rudder"] = clampf(rudder, -1.0, 1.0)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_aim(rel: float, pitch: float) -> void:
	if is_server():
		_server_aim(get_sender_id(), rel, pitch)


func _server_aim(id: int, rel: float, pitch: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not is_finite(rel) or not is_finite(pitch):
		return
	var station: int = person["station"]
	if Rules.station_kind(station) != Rules.Kind.CANNON:
		return
	person["rel"] = Rules.clamp_aim(rel, Rules.station_side(station))
	person["pitch"] = clampf(pitch, Rules.MIN_PITCH, Rules.MAX_PITCH)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(rel: float, pitch: float) -> void:
	if is_server():
		_server_fire(get_sender_id(), rel, pitch)


func _server_fire(id: int, rel: float, pitch: float) -> bool:
	if _state != State.FIGHT:
		return false
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"]:
		return false
	var station: int = person["station"]
	if Rules.station_kind(station) != Rules.Kind.CANNON or not Rules.aim_allowed(rel, pitch, Rules.station_side(station)):
		return false
	var ship_index: int = person["ship"]
	var ship: Dictionary = _ships[ship_index]
	if int(ship["sunk"]) >= 0 or float((ship["reload"] as Dictionary).get(station, 0.0)) > 0.15:
		return false
	person["rel"] = rel
	person["pitch"] = pitch
	var pos := Rules.muzzle(ship["pos"], ship["yaw"], station)
	var vel := Rules.ball_velocity(ship["yaw"], rel, pitch)
	var ball_id := _next_id
	_next_id += 1
	_on_shot(ball_id, id, ship_index, station, pos, vel)
	rpc_clients(&"_rpc_shot", ball_id, id, ship_index, station, pos, vel)
	return true


## Kugel gegen Rümpfe (nur Server, vor Wasser und Inseln). true = getroffen.
func _server_ball_hit(ball_id: int) -> bool:
	var ball: Dictionary = _balls[ball_id]
	var from: Vector3 = ball.get("last", ball["pos"])
	var to: Vector3 = ball["pos"]
	for i in _ships.size():
		if i == int(ball["ship"]) or int(_ships[i]["sunk"]) >= 0:
			continue
		var ship: Dictionary = _ships[i]
		if (ship["pos"] as Vector3).distance_to(to) > Rules.HALF_LENGTH + 4.0:
			continue
		for k in 4:
			var point := from.lerp(to, k / 3.0)
			if Rules.hits_hull(ship["pos"], ship["yaw"], point):
				_balls.erase(ball_id)
				_free_ball(ball)
				_server_damage(i, Rules.BALL_DAMAGE, ball["ship"], ball["owner"], point, ball_id)
				return true
	return false


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(time: float, ships: Array, people: Dictionary, time_left: float) -> void:
	if ships.size() != _ships.size():
		return
	if _state == State.FIGHT:
		_time_left = time_left
	for i in ships.size():
		var s: Array = ships[i]
		var ship: Dictionary = _ships[i]
		var pos := Vector3(s[0], 0, s[1])
		ship["pos"] = pos
		ship["yaw"] = s[2]
		ship["speed"] = s[3]
		ship["hp"] = s[4]
		ship["sail"] = s[5]
		if not _is_my_helm(i):
			ship["rudder"] = s[6]
		var motion: RemoteMotion = ship.get("motion")
		if motion and int(ship["sunk"]) < 0:
			motion.push(time, pos, s[2], s[3])
	for id: int in people:
		var person: Dictionary = _people.get(id, {})
		if person.is_empty() or id == local_id():
			continue
		var p: Array = people[id]
		if p.size() > 6 and int(p[6]) != int(person["ship"]):
			continue # Sprung aufs andere Schiff ist hier noch nicht angekommen (oder schon weiter)
		person["deck"] = Vector2(p[0], p[1])
		person["facing"] = p[2]
		person["rel"] = p[4]
		person["pitch"] = p[5]


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_station(id: int, station: int, x: float, z: float) -> void:
	_on_station(id, station, x, z)


@rpc("authority", "call_remote", "reliable")
func _rpc_hook(a: int, b: int, time: float) -> void:
	_on_hook(a, b, time)


@rpc("authority", "call_remote", "reliable")
func _rpc_boarded(id: int, ship_index: int, x: float, z: float) -> void:
	_on_board(id, ship_index, x, z)


@rpc("authority", "call_remote", "reliable")
func _rpc_shoved(by: int, victim: int, ship_index: int, x: float, z: float) -> void:
	_on_shove(by, victim, ship_index, x, z)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(ball_id: int, owner: int, ship_index: int, station: int, pos: Vector3, vel: Vector3) -> void:
	_on_shot(ball_id, owner, ship_index, station, pos, vel)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(ball_id: int, ship_index: int, by_ship: int, pos: Vector3, damage: float) -> void:
	_on_hit(ball_id, ship_index, by_ship, pos, damage)


@rpc("authority", "call_remote", "reliable")
func _rpc_sunk(ship_index: int, order: int, by_ship: int) -> void:
	_on_sunk(ship_index, order, by_ship)


@rpc("authority", "call_remote", "reliable")
func _rpc_end(values: Array) -> void:
	_on_end(values)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array, values: Array) -> void:
	_on_game_over(text, winners, values)


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	if _center_label:
		_show_center("Leinen los!", 1.5)
		Sfx.play("schiffshupe", -6.0)


func _on_station(id: int, station: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	var before: int = person["station"]
	person["station"] = station
	person["deck"] = Vector2(x, z)
	if id != local_id() or station >= 0:
		person["shown"] = Vector2(x, z)
	if station >= 0:
		event_counts["station"] += 1
		if Rules.station_kind(station) == Rules.Kind.CANNON:
			person["rel"] = Rules.station_side(station) * PI / 2.0
	if id == local_id():
		_use_cooldown = 0.0
		if Rules.station_kind(station) == Rules.Kind.CANNON:
			_rel = Rules.station_side(station) * PI / 2.0
			_pitch = 0.08
		elif station < 0 and before >= 0:
			# Beim Verlassen schaut die Kamera weiter in dieselbe Richtung
			var ship: Dictionary = _ships[person["ship"]]
			if Rules.station_kind(before) == Rules.Kind.CANNON:
				_cam_yaw = float(ship["yaw"]) + _rel
			_cam_pitch = 0.3
		if station >= 0:
			_flash[station] = 0.6
	if _camera == null:
		return
	var character: Character = person.get("character")
	if character and station >= 0:
		Sfx.play_at("druck", character.global_position, -10.0, 14.0, 0.1)


## Haken zwischen a und b: time > 0 verhakt (bzw. aufgefrischt), 0 losgelassen.
func _on_hook(a: int, b: int, time: float) -> void:
	var key := _hook_key(a, b)
	if time <= 0.0:
		_hooks.erase(key)
		return
	var fresh := not _hooks.has(key)
	_hooks[key] = time
	if not fresh:
		return
	event_counts["haken"] += 1
	if _camera == null:
		return
	var mid := ((_ships[a]["pos"] as Vector3) + (_ships[b]["pos"] as Vector3)) / 2.0 + Vector3(0, 2.5, 0)
	Sfx.play_at("kurbel", mid, -2.0, 40.0, 0.1)
	var person := _local_person()
	if person.is_empty() or not person["alive"]:
		return
	var mine := [int(person["ship"]), int(person["home"])]
	if mine.has(a) or mine.has(b):
		_show_center("Enterhaken! Die Schiffe hängen aneinander.", 2.0)
		if _help:
			_help.explain_once("entern", "Enterhaken! An die Reling zum anderen Schiff laufen und {jump} drücken: rüberspringen. "
					+ "Drüben Stationen übernehmen, {primary} schubst Gegner weg. {jump} bringt dich zurück, solange die Schiffe nah sind.")


## Spieler id springt auf Schiff ship_index (Deckpunkt x/z dort).
func _on_board(id: int, ship_index: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	var from: int = person["ship"]
	event_counts["entern"] += 1
	person["ship"] = ship_index
	person["station"] = -1
	person["deck"] = Vector2(x, z)
	person["shown"] = Vector2(x, z)
	person["climb"] = 0.0
	if id == local_id():
		_last_walk = Vector3(INF, INF, INF)
		_walk_send = 0.0
		_use_cooldown = 0.3
		_board_target = -1
	if _camera == null:
		return
	var look: Dictionary = _ships[ship_index].get("look", {})
	var character: Character = person.get("character")
	if character and is_instance_valid(character) and not look.is_empty():
		var body: Node3D = look["body"]
		var start := character.global_position
		character.reparent(body, false)
		person["hop_from"] = body.global_transform.affine_inverse() * start
		person["hop"] = HOP_TIME
		Sfx.play_at("sprint", start, -6.0, 20.0, 0.1)
	var home: int = person["home"]
	var who := get_player_name(id)
	if id == local_id():
		_show_center("Zurück an Bord!" if ship_index == home else "Geentert: %s!" % _ships[ship_index]["name"], 1.5)
	elif ship_index == _own_ship() and home != _own_ship():
		_add_feed("%s entert unser Schiff!" % who)
	elif from == _own_ship() and home != _own_ship():
		_add_feed("%s ist wieder drüben." % who)
	elif home == _own_ship() and ship_index != home:
		_add_feed("%s entert %s!" % [who, _ships[ship_index]["name"]])


## Schubser: victim verliert seine Station und landet auf ship_index an x/z (Enterer: zurück auf dem eigenen Schiff).
func _on_shove(by: int, victim: int, ship_index: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(victim, {})
	if person.is_empty():
		return
	event_counts["schubser"] += 1
	if ship_index != int(person["ship"]):
		_on_board(victim, ship_index, x, z)
		if victim == local_id():
			_show_center("%s wirft dich über die Reling zurück!" % get_player_name(by), 1.5)
		return
	var before: Vector2 = person["shown"]
	if int(person["station"]) >= 0:
		_on_station(victim, -1, x, z)
	person["deck"] = Vector2(x, z)
	if _camera == null:
		return
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		person["hop_from"] = Vector3(before.x, Rules.DECK_Y, before.y) if victim != local_id() else character.position
		person["hop"] = HOP_TIME * 0.6
		Sfx.play_at("rempler", character.global_position, -2.0, 25.0, 0.1)
	if victim == local_id():
		_show_center("%s schubst dich!" % get_player_name(by), 1.2)


func _on_shot(ball_id: int, owner: int, ship_index: int, station: int, pos: Vector3, vel: Vector3) -> void:
	if _state != State.FIGHT:
		return
	event_counts["schuss"] += 1
	(_ships[ship_index]["reload"] as Dictionary)[station] = Rules.RELOAD_TIME
	var ball := { "owner": owner, "ship": ship_index, "pos": pos, "last": pos, "vel": vel, "age": 0.0, "node": null }
	_balls[ball_id] = ball
	if _camera == null:
		return
	var node := Look.make_ball()
	_effects.add_child(node)
	node.global_position = pos
	ball["node"] = node
	if owner != local_id():
		Sfx.play_at("explosion", pos, -4.0, 60.0, 0.15, 1.5)
		Look.muzzle_smoke(_effects, pos, vel.normalized())
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		look["kick"] = float(look.get("kick", 0.0)) + 0.025 * Rules.station_side(station)


func _on_hit(ball_id: int, ship_index: int, by_ship: int, pos: Vector3, damage: float) -> void:
	event_counts["treffer"] += 1
	var ball: Dictionary = _balls.get(ball_id, {})
	_balls.erase(ball_id)
	_free_ball(ball)
	if not is_server():
		_ships[ship_index]["hp"] = maxf(0.0, float(_ships[ship_index]["hp"]) - damage)
	if _camera == null:
		return
	Look.burst(_effects, pos, Look.WOOD, 18, 7.0, 0.25, 0.9)
	Sfx.play_at("kart_crash", pos, -1.0, 60.0, 0.15)
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		look["shake"] = 0.4
	var own := _own_ship()
	var ram := ball_id < 0
	if own == by_ship and own != ship_index:
		_add_feed("%s bei %s!" % ["Gerammt" if ram else "Treffer", _ships[ship_index]["name"]])
	elif own == ship_index:
		_add_feed("Wir sind gerammt worden!" if ram else "Wir sind getroffen!")
		if _help:
			_help.explain_once("rumpf", "Treffer! Sinkt euer Rumpf auf 0, seid ihr raus. Fahrt weg oder schießt zurück!")


func _on_sunk(ship_index: int, order: int, by_ship: int) -> void:
	event_counts["versenkt"] += 1
	var ship: Dictionary = _ships[ship_index]
	ship["sunk"] = order
	ship["hp"] = 0.0
	ship["speed"] = 0.0
	ship["sink_age"] = 0.0
	for key: String in _hooks.keys():
		if _hook_pair(key).has(ship_index):
			_hooks.erase(key)
	# Raus ist, wer auf dem Schiff steht (auch Enterer: sie sinken mit), und die Mannschaft, auch wenn
	# sie gerade drüben auf einem anderen Schiff ist (gewertet wird je Schiff)
	var aboard_lost := false
	var overboard: Array = []
	for id: int in _people:
		var person: Dictionary = _people[id]
		if int(person["home"]) != ship_index and int(person["ship"]) != ship_index:
			continue
		if person["alive"] and int(person["ship"]) != ship_index:
			overboard.append(id)
		if id == local_id() and person["alive"] and int(person["home"]) != ship_index:
			aboard_lost = true
		person["alive"] = false
		person["station"] = -1
	if _camera == null:
		return
	for id: int in overboard:
		var character: Character = _people[id].get("character")
		if character and is_instance_valid(character):
			Look.splash(_effects, character.global_position, 1.0)
	var pos: Vector3 = ship["pos"]
	Explosion.spawn(_effects, pos + Vector3(0, 2.5, 0), 2.2, 120.0)
	Sfx.play_at("versinken", pos, 2.0, 90.0)
	var look: Dictionary = ship.get("look", {})
	if not look.is_empty():
		(look["smoke"] as CPUParticles3D).emitting = true
	_add_feed("%s versenkt %s!" % [_ships[by_ship]["name"], ship["name"]] if by_ship != ship_index else "%s ist gesunken!" % ship["name"])
	if aboard_lost:
		_spectate = _next_afloat(ship_index, 1) if int(_ships[_own_ship()]["sunk"]) >= 0 else _own_ship()
		_show_center("Du gehst mit %s unter! Du bist raus." % ship["name"], 3.0)
	elif _own_ship() == ship_index:
		_spectate = _next_afloat(ship_index, 1)
		_show_center("Wir sinken! Ihr seid raus.", 3.0)
	elif _own_ship() == by_ship:
		_show_center("Versenkt: %s!" % ship["name"], 2.0)
		Sfx.play("jubel", -8.0)
	elif _spectate == ship_index:
		_spectate = _next_afloat(ship_index, 1)


func _on_end(values: Array) -> void:
	_state = State.END
	final_values = values.duplicate()
	if _help:
		_help.clear()
	if _center_label:
		_show_center("Feuer einstellen!", END_TIME)
		Sfx.play("gong", -4.0)


func _on_player_left(id: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	_people.erase(id)
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		character.queue_free()
	(_ships[person["home"]]["crew"] as Array).erase(id)
	_stun.erase(id)
	_shove_cool.erase(id)


func _on_game_over(text: String, winners: Array, values: Array) -> void:
	_state = State.DONE
	final_values = values.duplicate()
	_clear_balls()
	for id: int in _people:
		var character: Character = _people[id].get("character")
		if character and _people[id]["alive"]:
			character.anim = "cheer" if winners.has(int(_people[id]["home"])) else "idle"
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
		if not _balls.has(ball_id):
			continue
		var ball: Dictionary = _balls[ball_id]
		ball["age"] = float(ball["age"]) + delta
		Rules.ball_step(ball, delta)
		if is_server() and _state == State.FIGHT and _server_ball_hit(ball_id):
			continue
		var pos: Vector3 = ball["pos"]
		var node: Node3D = ball.get("node")
		if node and is_instance_valid(node):
			node.global_position = pos
		var on_island := Rules.hits_island(pos, _islands)
		if pos.y < 0.0 or on_island or float(ball["age"]) > BALL_LIFE:
			# Wasser und Inseln: jeder Rechner gleich, ohne Meldung des Servers
			_balls.erase(ball_id)
			_free_ball(ball)
			if _camera and float(ball["age"]) <= BALL_LIFE:
				if on_island:
					Look.burst(_effects, pos, Look.SAND, 14, 5.0, 0.22, 0.7)
				else:
					Look.splash(_effects, pos, 1.3)
					Sfx.play_at("platsch", pos, -6.0, 40.0, 0.15)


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
	var look := Look.build_ship(ship["color"], ship["name"])
	_world_root.add_child(look["root"])
	var smoke := Look.make_smoke()
	smoke.position.y = 4.0
	smoke.scale_amount_max = 4.0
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
		character.set_team_color(_ships[person["home"]]["color"])
	person["character"] = character
	_place_character(id, 0.0)


## Gezeigte Lage eines Schiffs: [Position, Gier]. Clients über den Netz-Sync, sonst direkt.
func _shown(index: int, delta: float) -> Array:
	var ship: Dictionary = _ships[index]
	var motion: RemoteMotion = ship.get("motion")
	if motion and not motion.is_empty() and int(ship["sunk"]) < 0:
		var sample := motion.sample(delta)
		return [sample[0], sample[1]]
	return [ship["pos"], ship["yaw"]]


func _update_visuals(delta: float) -> void:
	var own := _own_ship()
	var watch := _view_ship()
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
		var t := _wave_time + i * 1.7
		look["kick"] = lerpf(float(look["kick"]), 0.0, 1.0 - exp(-3.0 * delta))
		look["shake"] = maxf(0.0, float(look["shake"]) - delta)
		var shake := float(look["shake"]) * sin(_wave_time * 60.0) * 0.04
		var sunk := 0.0
		if int(ship["sunk"]) >= 0:
			if not is_server():
				ship["sink_age"] = float(ship["sink_age"]) + delta
			sunk = clampf(float(ship["sink_age"]) / SINK_TIME, 0.0, 1.0)
		root.visible = float(ship["sink_age"]) < SINK_TIME + 2.0 or int(ship["sunk"]) < 0
		body.position.y = sin(t * 1.1) * 0.15 - sunk * sunk * 14.0
		body.rotation.z = sin(t * 0.8) * 0.025 + float(look["kick"]) + shake + sunk * 0.4
		body.rotation.x = sin(t * 0.9) * 0.015 - sunk * 0.3
		var fill := clampf(absf(float(ship["sail"])), 0.0, 1.0)
		for sail: Node3D in look["sails"]:
			sail.scale = Vector3(1, lerpf(0.3, 1.0, fill), 1)
		(look["wheel"] as Node3D).rotation.z = float(ship.get("rudder", 0.0)) * 1.4
		# Schild über fremden Schiffen: nur wenn gesichtet (nah genug oder vom Ausguck)
		var label: Label3D = look["label"]
		var hp_bar := ceili(float(ship["hp"]) / float(ship["max_hp"]) * 10.0)
		label.text = "%s\n%s" % [ship["name"], "■".repeat(hp_bar) + "□".repeat(10 - hp_bar)] if int(ship["sunk"]) < 0 \
				else "%s\nversenkt" % ship["name"]
		label.visible = i != own and _spotted(i) and root.visible
		# Kanonen: wer daran steht, zielt; sonst zeigen sie quer
		for station: int in (look["cannons"] as Dictionary):
			var side := Rules.station_side(station)
			var who := occupant(i, station)
			var rel := side * PI / 2.0
			var pitch := 0.0
			if who >= 0:
				rel = _rel if who == local_id() else float(_people[who]["rel"])
				pitch = _pitch if who == local_id() else float(_people[who]["pitch"])
			Look.aim_cannon(look, station, Rules.clamp_aim(rel, side), pitch)
		_update_glow(i, look, i == watch and _alive_here(), delta)
	for id: int in _people:
		_place_character(id, delta)
	_update_marker()
	_update_ropes()
	if _env:
		var fog := FOG_WATCH
		var person := _local_person()
		if not person.is_empty() and person["alive"]:
			fog = lerpf(FOG_DECK, FOG_NEST, float(person["climb"]))
		_env.fog_density = fog


func _alive_here() -> bool:
	var person := _local_person()
	return not person.is_empty() and person["alive"]


## Enterleinen zwischen verhakten Schiffen: über Kreuz von der Reling des einen hoch in die Wanten des
## anderen (wie geworfene Enterhaken), damit man sie auch bei schmalem Spalt sieht.
func _update_ropes() -> void:
	for key: String in _ropes.keys():
		if not _hooks.has(key):
			for rope: Node3D in _ropes[key]:
				rope.queue_free()
			_ropes.erase(key)
	for key: String in _hooks:
		var pair := _hook_pair(key)
		if not _ropes.has(key):
			var made: Array = []
			for k in 2:
				var rope := Look.make_rope()
				_effects.add_child(rope)
				made.append(rope)
			_ropes[key] = made
		var ropes: Array = _ropes[key]
		for k in 2:
			var from: int = pair[k]
			var to: int = pair[1 - k]
			var along := 1.0 if k == 0 else 4.0 # hinter dem Mast, nicht unter der Rah
			Look.place_rope(ropes[k], _rail_point(from, to, along, 0.9, 0.3), _rail_point(to, from, along, 4.2, 0.9))


## Punkt (Welt) an der Bordwand von Schiff index, die zum Schiff other zeigt: along Meter neben der Stelle
## gegenüber von other, height über Deck, inset Meter innen von der Bordwand.
func _rail_point(index: int, other: int, along: float, height: float, inset: float) -> Vector3:
	var a := _shown(index, 0.0)
	var b := _shown(other, 0.0)
	var there := Rules.to_local(a[0], a[1], b[0])
	var side := signf(there.x) if absf(there.x) > 0.01 else 1.0
	var z := clampf(clampf(there.z, -6.0, 6.0) + along, -8.0, 8.0)
	return _deck_point(index, Vector3(side * (Rules.HALF_WIDTH - inset), Rules.DECK_Y + height, z))


## Leuchtringe und Tasten-Schild der Stationen auf dem Schiff, auf dem man steht.
func _update_glow(index: int, look: Dictionary, mine: bool, delta: float) -> void:
	var prompt: Label3D = look["prompt"]
	prompt.visible = false
	for station in Rules.STATIONS.size():
		var level := 0.0
		if mine and _state == State.FIGHT:
			var person := _local_person()
			var free := occupant(index, station) < 0
			if int(person.get("station", -1)) == station:
				level = 0.5
			elif free and int(person.get("station", -1)) < 0:
				level = Look.STATION_IDLE + 0.15 * sin(_wave_time * 3.0)
				if station == _near_station:
					level = 0.8 + 0.2 * sin(_wave_time * 8.0)
			if _flash.has(station):
				_flash[station] = float(_flash[station]) - delta
				level = 1.0
				if float(_flash[station]) <= 0.0:
					_flash.erase(station)
		Look.set_glow(look, station, level)
	if not mine or _state != State.FIGHT:
		return
	# An der Reling liegt oft auch eine Kanone in Reichweite: dann beides untereinander
	var lines: Array[String] = []
	if _board_target >= 0:
		var deck: Vector2 = _local_person()["deck"]
		prompt.position = Vector3(deck.x, Rules.DECK_Y + 3.5, deck.y) # über dem Namen
		lines.append("{jump}: %s" % _board_action())
	if _near_station >= 0:
		prompt.position = (Rules.STATIONS[_near_station]["pos"] as Vector3) + Vector3(0, 2.3, 0)
		lines.append("{interact}: %s" % _station_action(_near_station))
	if not lines.is_empty():
		prompt.visible = true
		prompt.text = Keybinds.fill("\n".join(lines))


func _board_action() -> String:
	return "zurück an Bord" if _board_target == int(_local_person().get("home", -1)) else "Entern!"


func _station_action(station: int) -> String:
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			return "Steuer übernehmen"
		Rules.Kind.MAST:
			return "Mast hochklettern"
	return "Kanone bedienen"


## Sieht man dieses fremde Schiff gerade (nah genug, oder jemand aus der Mannschaft im Ausguck)?
func _spotted(index: int) -> bool:
	var own := _own_ship()
	if own < 0 or not _local_person()["alive"]:
		return true
	var d := (_ships[index]["pos"] as Vector3).distance_to(_ships[own]["pos"])
	if d <= Rules.DECK_SIGHT:
		return true
	return d <= Rules.LOOKOUT_RANGE and occupant(own, Rules.MAST) >= 0


## Figur an ihren Platz stellen: an Deck (frei), an der Station, am Mast oder im Ausguck.
func _place_character(id: int, delta: float) -> void:
	var person: Dictionary = _people[id]
	var character: Character = person.get("character")
	if character == null or not is_instance_valid(character):
		return
	var station: int = person["station"]
	var mine := id == local_id()
	# Klettern: hoch, solange man am Mast ist, sonst wieder herunter
	var climb_target := 1.0 if Rules.station_kind(station) == Rules.Kind.MAST else 0.0
	person["climb"] = move_toward(float(person["climb"]), climb_target, delta / CLIMB_TIME) if delta > 0.0 else climb_target
	var climb: float = person["climb"]
	character.holds_item = false
	if not person["alive"]:
		var ship: Dictionary = _ships[person["ship"]]
		# Wer drüben war, als sein Schiff sank, ist über Bord gesprungen; sonst sinkt die Figur mit
		character.visible = float(ship["sink_age"]) < SINK_TIME and int(ship["sunk"]) >= 0
		character.anim = "fall"
		return
	character.visible = not (mine and climb > 0.95 and _camera != null)
	if climb > 0.0:
		var ladder := Vector3(0, lerpf(Rules.DECK_Y, Rules.NEST_Y - 1.0, climb), Rules.MAST_Z + 0.85)
		character.position = ladder if climb < 1.0 else Vector3(0, Rules.NEST_Y - 1.0, Rules.MAST_Z)
		character.rotation.y = PI if climb < 1.0 else float(person["facing"])
		character.anim = "run" if climb < 1.0 else "idle"
		character.holds_item = climb < 1.0
		return
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			var spot: Vector3 = Rules.STATIONS[station]["pos"]
			character.position = spot
			character.rotation.y = 0.0
			character.holds_item = true
			character.anim = "idle"
		Rules.Kind.CANNON:
			var spot: Vector3 = Rules.STATIONS[station]["pos"]
			var side := Rules.station_side(station)
			var rel := Rules.clamp_aim(_rel if mine else float(person["rel"]), side)
			character.position = spot
			character.rotation.y = rel
			var reloading := float((_ships[person["ship"]]["reload"] as Dictionary).get(station, 0.0)) > 0.0
			character.anim = "crouch" if reloading else "aim"
		_:
			# Frei an Deck: die eigene Figur sofort, fremde gleiten zur gemeldeten Stelle
			var target: Vector2 = person["deck"]
			if float(person["hop"]) > 0.0 and delta > 0.0:
				# Sprung aufs andere Deck (oder Schubser): im Bogen vom Startpunkt zur Landestelle
				person["hop"] = maxf(0.0, float(person["hop"]) - delta)
				var t := 1.0 - float(person["hop"]) / HOP_TIME
				var from: Vector3 = person["hop_from"]
				character.position = from.lerp(Vector3(target.x, Rules.DECK_Y, target.y), t) + Vector3.UP * sin(t * PI) * 1.2
				character.anim = "jump"
				person["shown"] = target
				return
			var shown: Vector2 = person["shown"]
			if mine or delta <= 0.0:
				shown = target
			else:
				shown = shown.lerp(target, 1.0 - exp(-12.0 * delta))
			var moving := shown.distance_to(person["shown"]) > 0.4 * delta if delta > 0.0 else false
			person["shown"] = shown
			character.position = Vector3(shown.x, Rules.DECK_Y, shown.y)
			character.rotation.y = lerp_angle(character.rotation.y, float(person["facing"]), 1.0 - exp(-14.0 * delta)) if delta > 0.0 \
					else float(person["facing"])
			character.anim = "run" if (person["moving"] if mine else moving) else "idle"


## Zielanzeige: Ring dort, wo die Kugel ins Wasser ginge, und Punkte entlang der Flugbahn.
func _update_marker() -> void:
	if _marker.is_empty():
		return
	var root: Node3D = _marker["root"]
	var person := _local_person()
	var station: int = person.get("station", -1)
	if person.is_empty() or not person["alive"] or Rules.station_kind(station) != Rules.Kind.CANNON or _state != State.FIGHT:
		root.visible = false
		return
	root.visible = true
	var shown := _shown(person["ship"], 0.0)
	var start := Rules.muzzle(shown[0], shown[1], station)
	var vel := Rules.ball_velocity(shown[1], _rel, _pitch)
	(_marker["ring"] as Node3D).global_position = Rules.landing(start, vel) + Vector3(0, 0.15, 0)
	var t_total := Rules.flight_time(start.y, _pitch)
	var dots: Array = _marker["dots"]
	for i in dots.size():
		var t := t_total * (i + 1) / (dots.size() + 1)
		(dots[i] as Node3D).global_position = start + vel * t + Vector3.DOWN * Rules.GRAVITY * t * t * 0.5
	var ready := float((_ships[person["ship"]]["reload"] as Dictionary).get(station, 0.0)) <= 0.0
	(_marker["mat"] as StandardMaterial3D).albedo_color = Look.MARKER_COLOR if ready else Color(0.9, 0.9, 0.9, 0.4)


# --- Lokal: Eingaben, Kamera ----------------------------------------------------------

func _own_ship() -> int:
	var person: Dictionary = _people.get(local_id(), {})
	return -1 if person.is_empty() else int(person["home"])


func _local_person() -> Dictionary:
	return _people.get(local_id(), {})


func _is_my_helm(ship_index: int) -> bool:
	var person := _local_person()
	return not person.is_empty() and int(person["ship"]) == ship_index and int(person["station"]) == Rules.HELM


func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _bot or GameManager.local_menu_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var person := _local_person()
		var station: int = person.get("station", -1) if not person.is_empty() and person["alive"] else -1
		if Rules.station_kind(station) == Rules.Kind.CANNON:
			var sens := 0.0022 * Settings.mouse("first_person")
			_rel = Rules.clamp_aim(_rel - event.relative.x * sens, Rules.station_side(station))
			_pitch = clampf(_pitch - event.relative.y * sens * 0.35, Rules.MIN_PITCH, Rules.MAX_PITCH)
		else:
			var sens := 0.0026 * Settings.mouse("first_person" if station == Rules.MAST else "third_person")
			_cam_yaw = wrapf(_cam_yaw - event.relative.x * sens, -PI, PI)
			var low := -0.6 if station == Rules.MAST else -0.1
			_cam_pitch = clampf(_cam_pitch + event.relative.y * sens * 0.7, low, 1.2)
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("primary"):
		if not _try_fire():
			_try_shove()
	elif event.is_action_pressed("interact"):
		_try_interact()
	elif event.is_action_pressed("jump"):
		_try_board()


## {interact}: Station in Reichweite übernehmen bzw. die eigene verlassen.
func _try_interact() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or _use_cooldown > 0.0:
		return false
	if int(person["station"]) >= 0:
		_use_cooldown = 0.4
		rpc_server(&"_rpc_use", -1)
		return true
	if float(person["climb"]) > 0.0 or _near_station < 0:
		return false
	_use_cooldown = 0.4
	rpc_server(&"_rpc_use", _near_station)
	return true


## {jump}: an der Reling aufs verhakte Schiff springen (oder zurück).
func _try_board() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or _use_cooldown > 0.0 or _board_target < 0:
		return false
	_use_cooldown = 0.4
	rpc_server(&"_rpc_board", _board_target)
	return true


## {primary} frei an Deck: einen Gegner in Reichweite schubsen.
func _try_shove() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or _shove_send > 0.0 \
			or int(person["station"]) >= 0 or float(person["climb"]) > 0.0 or shove_target(local_id()) < 0:
		return false
	_shove_send = Rules.SHOVE_COOLDOWN
	rpc_server(&"_rpc_shove")
	return true


## {primary}: an der Kanone feuern, wenn sie geladen ist.
func _try_fire() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or _fire_cooldown > 0.0:
		return false
	var station: int = person["station"]
	if Rules.station_kind(station) != Rules.Kind.CANNON:
		return false
	var ship: Dictionary = _ships[person["ship"]]
	if float((ship["reload"] as Dictionary).get(station, 0.0)) > 0.0 or int(ship["sunk"]) >= 0:
		return false
	_fire_cooldown = 0.5
	var rel := Rules.clamp_aim(_rel, Rules.station_side(station))
	var pitch := clampf(_pitch, Rules.MIN_PITCH, Rules.MAX_PITCH)
	var shown := _shown(person["ship"], 0.0)
	var pos := Rules.muzzle(shown[0], shown[1], station)
	Sfx.play_at("explosion", pos, -1.0, 60.0, 0.15, 1.5)
	Look.muzzle_smoke(_effects, pos, Rules.ball_velocity(shown[1], rel, pitch).normalized())
	rpc_server(&"_rpc_fire", rel, pitch)
	return true


func _local_tick(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_use_cooldown = maxf(0.0, _use_cooldown - delta)
	_shove_send = maxf(0.0, _shove_send - delta)
	var person := _local_person()
	_board_target = -1
	if person.is_empty() or not person["alive"]:
		_near_station = -1
		if Input.is_action_just_pressed("spectate_next") and not _bot:
			_spectate = _next_afloat(_spectate, 1)
		elif Input.is_action_just_pressed("spectate_prev") and not _bot:
			_spectate = _next_afloat(_spectate, -1)
		var crew: Array = _ships[_spectate]["crew"]
		if not crew.is_empty():
			show_spectating(crew[0])
		return
	var ship_index: int = person["ship"]
	var station: int = person["station"]
	var taken: Array = []
	for i in Rules.STATIONS.size():
		if occupant(ship_index, i) >= 0:
			taken.append(i)
	_near_station = -1
	if station < 0 and float(person["climb"]) <= 0.0:
		_near_station = Rules.station_near(person["deck"], taken)
		if _state == State.FIGHT:
			_board_target = _find_board_target(person)
	if _state != State.FIGHT:
		person["moving"] = false
		return
	var move := Vector2.ZERO
	var throttle := 0.0
	var rudder := 0.0
	if _bot:
		var steer := _bot_tick(delta)
		move = steer[0]
		throttle = steer[1].x
		rudder = steer[1].y
	elif not GameManager.local_menu_open:
		move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		throttle = Input.get_axis("move_back", "move_forward")
		rudder = Input.get_axis("move_left", "move_right")
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			person["moving"] = false
			_helm_send -= delta
			var helm := Vector2(throttle, rudder)
			if _helm_send <= 0.0 or helm != _last_helm:
				_helm_send = 0.1
				_last_helm = helm
				_ships[ship_index]["rudder"] = rudder
				rpc_server(&"_rpc_helm", throttle, rudder)
		Rules.Kind.CANNON:
			person["moving"] = false
			person["rel"] = _rel
			person["pitch"] = _pitch
			_aim_send -= delta
			if _aim_send <= 0.0:
				_aim_send = 0.08
				rpc_server(&"_rpc_aim", _rel, _pitch)
		Rules.Kind.MAST:
			person["moving"] = false
			# Im Ausguck dreht man sich mit dem Blick
			person["facing"] = wrapf(_cam_yaw - float(_shown(ship_index, 0.0)[1]), -PI, PI)
		_:
			_walk(person, move, delta)


## Auf welches Schiff könnte man jetzt springen? Zurück aufs eigene geht vor. -1: keins.
func _find_board_target(person: Dictionary) -> int:
	var home: int = person["home"]
	if int(person["ship"]) != home and board_spot(local_id(), home).is_finite():
		return home
	for i in _ships.size():
		if i != int(person["ship"]) and board_spot(local_id(), i).is_finite():
			return i
	return -1


## Eigene Figur auf dem Deck bewegen (Richtung relativ zur Kamera) und dem Server melden.
func _walk(person: Dictionary, move: Vector2, delta: float) -> void:
	var climbing := float(person["climb"]) > 0.0
	var ship_yaw: float = _shown(person["ship"], 0.0)[1]
	var moving := move.length() > 0.1 and not climbing
	if moving:
		if move.length() > 1.0:
			move = move.normalized()
		var fwd := Rules.forward(_cam_yaw)
		var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
		var world := right * move.x + fwd * -move.y
		var local := world.rotated(Vector3.UP, -ship_yaw)
		person["deck"] = Rules.clamp_deck((person["deck"] as Vector2) + Vector2(local.x, local.z) * Rules.WALK_SPEED * delta)
		person["facing"] = atan2(-local.x, -local.z)
	person["moving"] = moving
	_walk_send -= delta
	var deck: Vector2 = person["deck"]
	var now := Vector3(deck.x, deck.y, person["facing"])
	if _walk_send <= 0.0 and now != _last_walk and not is_server():
		_walk_send = WALK_INTERVAL
		_last_walk = now
		rpc_server(&"_rpc_walk", int(person["ship"]), deck.x, deck.y, person["facing"])


## Nächstes Schiff in Richtung dir, das noch schwimmt (sonst das bisherige).
func _next_afloat(from: int, dir: int) -> int:
	for k in range(1, _ships.size() + 1):
		var i := (from + dir * k + _ships.size() * 4) % _ships.size()
		if int(_ships[i]["sunk"]) < 0:
			return i
	return from


## Welches Schiff hat man vor Augen (das eigene, beim Zuschauen ein fremdes)?
func _view_ship() -> int:
	var person := _local_person()
	if person.is_empty() or not person["alive"]:
		return _spectate
	return person["ship"]


func _place_camera(delta: float, snap: bool) -> void:
	if _ships.is_empty():
		return
	var person := _local_person()
	var index := _view_ship()
	var shown := _shown(index, 0.0)
	var ship_pos: Vector3 = shown[0]
	var ship_yaw: float = shown[1]
	var target := Vector3.ZERO
	var look_at_point := Vector3.ZERO
	var station: int = person.get("station", -1) if not person.is_empty() and person["alive"] else -2
	var smooth := 10.0
	if station == -2:
		# Zuschauen: hoch über dem gezeigten Schiff kreisen
		var dir := Rules.forward(_cam_yaw)
		var elev := clampf(_cam_pitch + 0.25, 0.2, 1.2)
		target = ship_pos + Vector3.UP * 4.0 - dir * cos(elev) * 48.0 + Vector3.UP * sin(elev) * 48.0
		look_at_point = ship_pos + Vector3.UP * 4.0 + dir * 10.0
		smooth = 6.0
	elif Rules.station_kind(station) == Rules.Kind.CANNON:
		var yaw := ship_yaw + Rules.clamp_aim(_rel, Rules.station_side(station))
		var dir := Rules.forward(yaw)
		var muzzle := Rules.muzzle(ship_pos, ship_yaw, station)
		var reach := remap(_pitch, Rules.MIN_PITCH, Rules.MAX_PITCH, 0.0, 1.0)
		# Knapp hinter und über dem Rohr, unter den Segeln: Mast, Segel und Figur sind nicht im Weg
		target = muzzle - dir * 3.6 + Vector3.UP * (1.7 + reach * 1.5)
		look_at_point = muzzle + dir * (30.0 + reach * 70.0)
		smooth = 14.0
	elif Rules.station_kind(station) == Rules.Kind.HELM:
		var dir := Rules.forward(_cam_yaw)
		var elev := clampf(_cam_pitch, 0.1, 1.1)
		target = ship_pos + Vector3.UP * 5.0 - dir * cos(elev) * 34.0 + Vector3.UP * sin(elev) * 34.0
		look_at_point = ship_pos + Vector3.UP * 5.0 + dir * 20.0
		smooth = 8.0
	elif float(person["climb"]) >= 0.95:
		# Ausguck: Blick aus dem Mastkorb
		var eye := _deck_point(index, Vector3(0, Rules.NEST_Y + 0.7, Rules.MAST_Z))
		target = eye
		var pitch := -clampf(_cam_pitch, -0.6, 1.2) * 0.6
		look_at_point = eye + Rules.forward(_cam_yaw) * cos(pitch) * 10.0 + Vector3.UP * sin(pitch) * 10.0
		smooth = 30.0
	else:
		var character: Character = person.get("character")
		var focus := (character.global_position if character else ship_pos) + Vector3.UP * 1.6
		var dir := Rules.forward(_cam_yaw)
		var elev := clampf(_cam_pitch, -0.1, 1.2)
		target = focus - dir * cos(elev) * 7.0 + Vector3.UP * (sin(elev) * 7.0 + 0.6)
		look_at_point = focus + dir * 3.0
		smooth = 16.0
	if snap or delta <= 0.0:
		_camera.global_position = target
	else:
		_camera.global_position = _camera.global_position.lerp(target, 1.0 - exp(-smooth * delta))
	if not _camera.global_position.is_equal_approx(look_at_point):
		_camera.look_at(look_at_point, Vector3.UP)


func _deck_point(ship_index: int, local: Vector3) -> Vector3:
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		return (look["body"] as Node3D).global_transform * local
	var shown := _shown(ship_index, 0.0)
	return Rules.to_world(shown[0], shown[1], local)


# --- Testbots ----------------------------------------------------------------------

## Ein Bot spielt seine Rolle. Ergebnis: [Laufrichtung (wie Input.get_vector), (Segel, Ruder)].
func _bot_tick(delta: float) -> Array:
	var person := _local_person()
	var ship_index: int = person["ship"]
	var ship: Dictionary = _ships[ship_index]
	var station: int = person["station"]
	_bot_think -= delta
	_bot_commit -= delta
	if ship_index != int(person["home"]):
		# Bots entern nicht selbst; landet einer doch drüben, springt er zurück, sobald es geht
		if station >= 0 and _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(0.4)
			_try_interact()
		elif _board_target == int(person["home"]) and _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(0.4)
			_try_board()
		return [Vector2.ZERO, Vector2.ZERO]
	if station < 0 and _bot_think <= 0.0 and shove_target(local_id()) >= 0:
		# Enterer an Deck wegschubsen
		_bot_think = BotLevel.reaction(0.4)
		_try_shove()
	var want := _bot_station(person)
	var steer := Vector2.ZERO
	var move := Vector2.ZERO
	if station >= 0 and station != want and _bot_think <= 0.0:
		_bot_think = BotLevel.reaction(0.4)
		_try_interact()
	elif station < 0 and want >= 0 and float(person["climb"]) <= 0.0:
		var deck: Vector2 = person["deck"]
		var goal := Rules.station_spot(want)
		# Um den Mast herum: erst seitlich, dann weiter
		var crosses := (deck.y - Rules.MAST_Z) * (goal.y - Rules.MAST_Z) < 0.0 and absf(deck.x) < 1.2 and absf(goal.x) < 1.2
		if crosses and absf(deck.y - Rules.MAST_Z) > 0.2:
			goal = Vector2(1.6 if deck.x >= 0.0 else -1.6, Rules.MAST_Z)
		var to := goal - deck
		if to.length() < Rules.USE_RANGE * 0.6 and _near_station == want and _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(0.3)
			_try_interact()
		elif to.length() > 0.2:
			# Lokale Deckrichtung in Eingabe relativ zur Kamera umrechnen
			var world := Vector3(to.x, 0, to.y).normalized().rotated(Vector3.UP, float(ship["yaw"]))
			var fwd := Rules.forward(_cam_yaw)
			var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
			move = Vector2(world.dot(right), -world.dot(fwd))
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			steer = _bot_helm()
		Rules.Kind.CANNON:
			_bot_gunner(station, delta)
		Rules.Kind.MAST:
			_cam_yaw = wrapf(_cam_yaw + delta * 0.6, -PI, PI)
	return [move, steer]


## Welche Station will der Bot? Der Erste steuert, ab vier Mann sitzt der Dritte im Ausguck,
## alle anderen nehmen Kanonen auf der Seite des nächsten Gegners. Allein: am Steuer, bis ein
## Gegner breitseits in Reichweite liegt, dann kurz zur Kanone und wieder zurück.
func _bot_station(person: Dictionary) -> int:
	var ship_index: int = person["ship"]
	var crew: Array = (_ships[ship_index]["crew"] as Array).filter(func(id: int) -> bool:
		return _people.has(id) and _people[id]["alive"])
	var rank := crew.find(local_id())
	var enemy := _bot_enemy(_ships[ship_index]["pos"])
	var side := -1 if ship_index % 2 == 0 else 1
	var in_reach := false
	if enemy >= 0:
		var own: Dictionary = _ships[ship_index]
		var to: Vector3 = (_ships[enemy]["pos"] as Vector3) - (own["pos"] as Vector3)
		var rel := wrapf(atan2(-to.x, -to.z) - float(own["yaw"]), -PI, PI)
		side = Rules.side_of(rel)
		in_reach = to.length() < Rules.max_range() * 0.95 and absf(wrapf(rel - side * PI / 2.0, -PI, PI)) < Rules.ARC
	var station: int = person["station"]
	if crew.size() <= 1:
		if _bot_commit > 0.0 and station == Rules.HELM:
			return station
		if Rules.station_kind(station) == Rules.Kind.CANNON:
			# Nach dem Schuss zurück ans Steuer (und dort eine Weile lenken)
			if (_ships[ship_index]["reload"] as Dictionary).has(station) or not in_reach:
				_bot_want = Rules.HELM
				_bot_commit = 6.0
				return Rules.HELM
			return station
		if in_reach and Rules.station_kind(station) == Rules.Kind.HELM:
			_bot_want = _bot_free_cannon(ship_index, side, 0)
			return _bot_want
		if station < 0 and _bot_want >= 0:
			return _bot_want
		_bot_want = Rules.HELM
		return Rules.HELM
	if rank == 0:
		return Rules.HELM
	if rank == 2 and crew.size() >= 4:
		return Rules.MAST
	var gunner := rank - 1 - (1 if rank > 2 and crew.size() >= 4 else 0)
	if Rules.station_kind(station) == Rules.Kind.CANNON and (Rules.station_side(station) == side or _bot_commit > 0.0):
		return station
	_bot_commit = 3.0
	_bot_want = _bot_free_cannon(ship_index, side, gunner)
	return _bot_want


## Eine freie Kanone auf dieser Seite (der wievielte Kanonier man ist, entscheidet, welche).
func _bot_free_cannon(ship_index: int, side: int, gunner: int) -> int:
	var list := Rules.cannons_on(side)
	for k in list.size():
		var station: int = list[(gunner + k) % list.size()]
		var who := occupant(ship_index, station)
		if who < 0 or who == local_id():
			return station
	return list[gunner % list.size()]


## Zielen und feuern auf das nächste Schiff im Schwenkbereich.
func _bot_gunner(station: int, delta: float) -> void:
	var person := _local_person()
	var ship: Dictionary = _ships[person["ship"]]
	var side := Rules.station_side(station)
	var shot := _bot_solution(station)
	if shot.is_empty():
		_rel = lerp_angle(_rel, side * PI / 2.0, 1.0 - exp(-2.0 * delta))
		_pitch = lerpf(_pitch, 0.1, 1.0 - exp(-2.0 * delta))
		return
	var want_rel := Rules.clamp_aim(float(shot[0]) + _bot_aim_error.x, side)
	var want_pitch := clampf(float(shot[1]) + _bot_aim_error.y, Rules.MIN_PITCH, Rules.MAX_PITCH)
	_rel = Rules.clamp_aim(lerp_angle(_rel, want_rel, 1.0 - exp(-6.0 * delta)), side)
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-6.0 * delta))
	if _bot_think > 0.0 or float((ship["reload"] as Dictionary).get(station, 0.0)) > 0.0:
		return
	if absf(wrapf(_rel - want_rel, -PI, PI)) < 0.05 and absf(_pitch - want_pitch) < 0.02:
		_bot_think = BotLevel.reaction(randf_range(0.3, 0.6))
		_try_fire()
		_bot_aim_error = Vector2(randf_range(-1.0, 1.0) * BotLevel.aim_error(0.03), randf_range(-1.0, 1.0) * BotLevel.aim_error(0.01))


## Nächster Gegner (Schiffsindex), der noch schwimmt, oder -1.
func _bot_enemy(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in _ships.size():
		if i == _own_ship() or int(_ships[i]["sunk"]) >= 0:
			continue
		var d := (_ships[i]["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## Schusslösung [relative Gier, Winkel] von dieser Kanone auf den nächsten treffbaren Gegner, sonst
## leer. Der Gegner wird um die Flugzeit vorausgerechnet.
func _bot_solution(station: int) -> Array:
	var person := _local_person()
	var own: Dictionary = _ships[person["ship"]]
	var side := Rules.station_side(station)
	var start := Rules.muzzle(own["pos"], own["yaw"], station)
	var best: Array = []
	var best_d := INF
	for i in _ships.size():
		if i == int(person["ship"]) or int(_ships[i]["sunk"]) >= 0:
			continue
		var enemy: Dictionary = _ships[i]
		var aim_at: Vector3 = enemy["pos"]
		var pitch := NAN
		for k in 3:
			var flat := Vector2(aim_at.x - start.x, aim_at.z - start.z)
			pitch = Rules.pitch_for(flat.length())
			if is_nan(pitch):
				break
			var t := flat.length() / (cos(pitch) * Rules.BALL_SPEED)
			aim_at = (enemy["pos"] as Vector3) + Rules.forward(enemy["yaw"]) * float(enemy["speed"]) * t \
					- Rules.forward(own["yaw"]) * float(own["speed"]) * t
		if is_nan(pitch):
			continue
		var to := aim_at - start
		var rel := wrapf(atan2(-to.x, -to.z) - float(own["yaw"]), -PI, PI)
		if not Rules.aim_allowed(rel, pitch, side) or Rules.island_between(start, aim_at, _islands):
			continue
		if to.length() < best_d:
			best_d = to.length()
			best = [rel, pitch]
	return best


## Steuermann: auf den nächsten Gegner zu, vor der Schussweite breitseits drehen und Abstand halten.
## Inseln und Rand werden umfahren. Ergebnis: (Segel, Ruder).
func _bot_helm() -> Vector2:
	var index := _own_ship()
	var ship: Dictionary = _ships[index]
	var pos: Vector3 = ship["pos"]
	var yaw: float = ship["yaw"]
	var flat := Vector2(pos.x, pos.z)
	var desired := yaw
	var sail := 1.0
	var enemy := _bot_enemy(pos)
	if flat.length() > _arena - 40.0:
		desired = atan2(pos.x, pos.z) # zur Mitte
	elif enemy >= 0:
		var to: Vector3 = (_ships[enemy]["pos"] as Vector3) - pos
		var d := to.length()
		var bearing := atan2(-to.x, -to.z)
		if d > 110.0:
			# Anfahren, je Schiff leicht versetzt, damit sich niemand frontal festfährt
			desired = bearing + (0.35 if index % 2 == 0 else -0.35)
		else:
			var a := wrapf(bearing + PI / 2.0, -PI, PI)
			var b := wrapf(bearing - PI / 2.0, -PI, PI)
			desired = a if absf(wrapf(a - yaw, -PI, PI)) < absf(wrapf(b - yaw, -PI, PI)) else b
			var toward := wrapf(bearing - desired, -PI, PI)
			if d > 55.0:
				desired += signf(toward) * 0.35
			elif d < 28.0:
				desired -= signf(toward) * 0.4
			sail = 0.6
	desired = _bot_avoid(flat, desired)
	var diff := wrapf(desired - yaw, -PI, PI)
	var rudder := clampf(-diff * 2.0, -1.0, 1.0)
	var throttle := signf(sail - float(ship["sail"])) if absf(sail - float(ship["sail"])) > 0.05 else 0.0
	return Vector2(throttle, rudder)


## Kurs so drehen, dass vorne keine Insel liegt (immer zur selben Seite weg, bis frei).
func _bot_avoid(flat: Vector2, desired: float) -> float:
	var turn := 0.0
	for attempt in 8:
		var blocking := Vector2.INF
		for island: Array in _islands:
			var c: Vector2 = island[0]
			var r: float = float(island[1]) + Rules.CIRCLE_RADIUS + 8.0
			for k: float in [12.0, 24.0, 36.0]:
				if (flat + Vector2(-sin(desired), -cos(desired)) * k).distance_to(c) < r:
					blocking = c
					break
			if blocking != Vector2.INF:
				break
		if blocking == Vector2.INF:
			return desired
		if turn == 0.0:
			# Liegt die Insel rechts vom Kurs, nach links drehen (positive Gier) und umgekehrt
			var to_c := blocking - flat
			var cross := (-sin(desired)) * to_c.y - (-cos(desired)) * to_c.x
			turn = 0.45 if cross >= 0.0 else -0.45
		desired += turn
	return desired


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
	_role_label.custom_minimum_size = Vector2(440, 0)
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
	_hint_label.position = Vector2(-470, -40)
	_hint_label.custom_minimum_size = Vector2(940, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_score_label = _make_label(20, Color(1, 0.92, 0.7))
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-336, 12)
	_score_label.custom_minimum_size = Vector2(320, 0)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.add_child(_score_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 48)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_hud(0.0)


## Ziel und Schiff groß zum Start (auf jedem Rechner selbst, nichts geht übers Netz).
func _start_help() -> void:
	if _help == null:
		return
	var person := _local_person()
	if person.is_empty():
		_help.intro("Die Schiffe kämpfen, bis nur eins übrig ist. Wer sinkt, ist raus.")
		return
	var ship: Dictionary = _ships[person["home"]]
	var crew: Array = ship["crew"]
	var goal := "Versenkt die anderen Schiffe! Wer sinkt, ist raus."
	var team := "Dein Schiff: %s" % ship["name"]
	if crew.size() == 1:
		team += " (du bist allein an Bord)"
	else:
		team += " (%d Mann)" % crew.size()
	_help.intro(goal, team, ship["color"], [
		"Lauf mit {move} über dein Schiff. An einer leuchtenden Station: {interact} übernimmt sie, nochmal {interact} lässt los.",
		"Steuer: {move_forward} / {move_back} Segel, {move_left} / {move_right} Ruder. Mast: Ausguck, Gegner für alle markiert.",
		"Kanonen an beiden Bordwänden: Maus zielen, {primary} Feuer. Nach 3 Minuten gewinnt der heilste Rumpf.",
	])


## Nächster Schritt in den ersten Sekunden, Erklärungen, wenn etwas zum ersten Mal wirkt.
func _update_help(person: Dictionary) -> void:
	if _help == null:
		return
	if _state != State.FIGHT or person.is_empty() or not person["alive"]:
		_help.step("")
		return
	var station: int = person["station"]
	var crew: Array = _ships[person["home"]]["crew"]
	if Rules.station_kind(station) == Rules.Kind.MAST and float(person["climb"]) >= 1.0:
		_help.explain_once("ausguck", "Ausguck: Du siehst weit über den Nebel. Gegner, die du siehst, sieht deine Mannschaft mit Namen und Rumpf.")
	if crew.size() == 1 and station < 0:
		_help.explain_once("allein", "Du bist allein an Bord: Das Schiff fährt mit gesetztem Segel weiter, während du zu den Kanonen läufst.")
	var text := ""
	if _help.elapsed < HELP_STEP_TIME:
		match Rules.station_kind(station):
			Rules.Kind.HELM:
				text = "{move_forward} Segel setzen, {move_left} / {move_right} lenken: Bring einen Gegner an die Seite!"
			Rules.Kind.CANNON:
				text = "Maus zielen (der Ring zeigt den Einschlag), {primary}: Feuer!"
			Rules.Kind.MAST:
				text = "Schau dich mit der Maus um. {interact}: wieder herunter."
			_:
				text = "Geh zu einer leuchtenden Station (Steuer hinten, Mast, Kanonen an den Seiten) und drück {interact}."
	_help.step(text)


func _update_hud(_delta: float) -> void:
	if _status_label == null:
		return
	var seconds := ceili(_time_left)
	_status_label.text = "%d:%02d   ·   noch %d %s über Wasser" % [seconds / 60, seconds % 60, _afloat_count(),
			"Schiff" if _afloat_count() == 1 else "Schiffe"]
	_update_scores()
	var person := _local_person()
	_update_help(person)
	if person.is_empty() or not person["alive"]:
		_role_label.text = ""
		_load_label.text = ""
		var own := _own_ship()
		_hint_label.text = Keybinds.fill("%s ({spectate_prev} / {spectate_next}: Schiff wechseln)" % (
				"Dein Schiff ist gesunken. Du schaust zu" if own >= 0 else "Du schaust zu"))
		return
	var ship: Dictionary = _ships[person["ship"]]
	var home: Dictionary = _ships[person["home"]]
	var share := float(home["hp"]) / float(home["max_hp"])
	var hp_bar := ceili(share * 10.0)
	var station: int = person["station"]
	var where: String = "an Deck" if station < 0 else ({ Rules.Kind.HELM: "am Steuer", Rules.Kind.MAST: "im Ausguck",
			Rules.Kind.CANNON: "an der Kanone" } as Dictionary)[Rules.station_kind(station)]
	if int(person["ship"]) != int(person["home"]):
		where += " · geentert: %s" % ship["name"]
	_role_label.text = "%s · %s\nRumpf %s %d %%" % [home["name"], where, "■".repeat(hp_bar) + "□".repeat(10 - hp_bar), roundi(share * 100.0)]
	_load_label.text = ""
	var hint := ""
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			hint = "{move_forward} / {move_back} Segel  ·  {move_left} / {move_right} Ruder  ·  Maus umschauen  ·  {interact}: loslassen"
			_load_label.text = "Segel %d %%" % roundi(float(ship["sail"]) * 100.0)
		Rules.Kind.CANNON:
			var wait := float((ship["reload"] as Dictionary).get(station, 0.0))
			_load_label.text = "Kanone bereit!" if wait <= 0.0 else "Kanone lädt … %.1f s" % wait
			hint = "Maus zielen  ·  {primary} Feuer  ·  {interact}: Kanone loslassen"
		Rules.Kind.MAST:
			var seen := 0
			for i in _ships.size():
				if i != int(person["home"]) and int(_ships[i]["sunk"]) < 0 and _spotted(i):
					seen += 1
			_load_label.text = "Gesichtet: %d %s" % [seen, "Schiff" if seen == 1 else "Schiffe"]
			hint = "Ausguck: Maus umschauen  ·  {interact}: herunterklettern"
		_:
			hint = "{move} laufen  ·  Maus umschauen"
			if shove_target(local_id()) >= 0:
				hint = "{primary}: schubsen  ·  " + hint
			if _board_target >= 0:
				hint = "{jump}: %s  ·  " % _board_action() + hint
			elif _hooked_to(int(person["ship"])):
				hint = "Enterhaken! An die Reling zum anderen Schiff, dann {jump}  ·  " + hint
			if _near_station >= 0:
				hint = "{interact}: %s  ·  " % _station_action(_near_station) + hint
	if _state != State.FIGHT:
		hint = ""
	_hint_label.text = Keybinds.fill(hint)


## Hängt dieses Schiff gerade an einem anderen?
func _hooked_to(ship_index: int) -> bool:
	for key: String in _hooks:
		if _hook_pair(key).has(ship_index):
			return true
	return false


func _update_scores() -> void:
	if _score_label == null:
		return
	var order: Array = range(_ships.size())
	var values := _values()
	order.sort_custom(func(a: int, b: int) -> bool: return float(values[a]) > float(values[b]))
	var lines: Array[String] = ["Schiffe"]
	for i: int in order:
		var ship: Dictionary = _ships[i]
		if int(ship["sunk"]) >= 0:
			lines.append("%s  versenkt" % ship["name"])
		else:
			var bar := ceili(float(ship["hp"]) / float(ship["max_hp"]) * 8.0)
			lines.append("%s  %s" % [ship["name"], "■".repeat(bar) + "□".repeat(8 - bar)])
	_score_label.text = "\n".join(lines)


func _show_center(text: String, seconds: float) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_after(seconds, func() -> void:
		if _center_label.text == text:
			_center_label.text = "")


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
