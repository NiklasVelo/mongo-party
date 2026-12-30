extends Minigame
## Piratenschiffe: Seeschlacht mit großen Schiffen auf einer großen Karte voller Inseln. Jede
## Mannschaft (oder jeder allein) hat ein eigenes Schiff, auf dessen Deck die Figuren frei herumlaufen.
## Wer an eine Station geht und {interact} drückt, übernimmt sie:
##   Steuer  – segeln und lenken (das Schiff fährt sonst mit dem gesetzten Segel geradeaus weiter),
##   Mast    – hochklettern in den Ausguck: weite Sicht über den Nebel, gesichtete Gegner sieht die
##             ganze Mannschaft markiert,
##   Kanonen – drei an jeder Bordwand: mit der Maus zielen, {primary} feuern, dann nachladen.
##
## Schwertkampf (Wunsch Niklas, Task 2559): Frei an Deck (oder auf einer Insel) schlägt {primary} mit dem
## Schwert den nächsten Gegner in Reichweite; drei Hiebe und er ist tot, ein Hieb wirft ihn von seiner
## Station. {aim} schubst (wie bisher). Tote schauen zu, es gibt keinen Wiedereinstieg.
## Eine Mannschaft ist raus, wenn alle ihre Leute tot sind; die letzte gewinnt. Ein Schiff gehört der
## Mannschaft, die als einzige noch darauf steht (Erobern: Farbe, Fahne und Name wechseln). Sinkt ein Schiff,
## stirbt, wer darauf steht. Direkte Kanonentreffer töten sofort (an Deck und an Land). Von der Reling springt
## man mit {jump} aufs nahe Schiff (Entern), auf eine nahe Insel oder ins Wasser (tot, mit Platscher).
## Nach drei Minuten zählt der Anteil Lebender, dann der heilste eigene Rumpf.
## Mutation „Überläufer“: Wer ein fremdes Schiff betritt, gehört sofort zu dessen Mannschaft.
##
## Entern: Berühren sich zwei Rümpfe (Rammen, Längsseitsgehen), hängen Enterhaken sie für einige Sekunden
## aneinander (langsam, zusammengezogen, Leinen sichtbar). Solange sie verhakt oder ganz nah sind, springt
## man an der Reling mit {jump} hinüber und wieder zurück. Drüben läuft man auf dem fremden Deck wie auf
## dem eigenen, nimmt freie Stationen (Steuer, Kanonen), kämpft mit dem Schwert und schubst mit {aim}
## Gegner von ihren Stationen; ein geschubster Enterer fliegt zurück auf ein Schiff seiner Mannschaft, wenn
## eins nah ist. Spieler haben "home" (ihre Mannschaft, Index in _crews) und "ship" (das Deck, auf dem sie
## stehen, -1 auf einer Insel: dann "island").
##
## Mannschaften: Teams des Frameworks; ohne Teams (2 und 3 Spieler) segelt jeder allein und muss
## zwischen Steuer und Kanonen hin- und herlaufen (schiff_rules.gd, make_crews). Mannschaft i startet auf
## Schiff i.
##
## Netz: Der Server rechnet Schiffe, Kugeln, Treffer und wer an welcher Station steht. Die Schiffe laufen
## auf den Clients über den Netz-Sync (RemoteMotion, Standard Extrapolation wie bei den Fahrzeugen).
## Die Figuren laufen in Schiffskoordinaten: Jeder bewegt seine eigene Figur selbst und schickt die
## Deckposition (der Server hält sie auf dem Deck); weil die Figuren am Schiff hängen, fahren sie
## ruckelfrei mit, egal wie das Schiff gerade über das Netz kommt. Kugeln fliegen auf allen Rechnern gleich.
##
## Probe (minigames/shared/practice.gd), nur wenn jemand die Piratenschiffe noch nicht kennt: ein Hafenmanöver. Die Schiffe
## liegen vor Anker, auf beiden Seiten treiben Flöße mit Fässern (hafenziele.gd). Jeder läuft an eine Kanone, zielt und
## schießt eins ab. Schüsse und Treffer rechnet der Server wie im Kampf; Steuer und Mast sind gesperrt, und wer ins Wasser
## springt, steht gleich wieder an Deck.
##
## Hilfen (minigames/shared/game_help.gd): Ziel und Schiff groß zum Start, beim ersten Mal die drei
## Stationen, die Station in Reichweite leuchtet und zeigt ihre Taste, in den ersten Sekunden der
## nächste Schritt, Erklärungen beim ersten Treffer und beim ersten Blick aus dem Ausguck.

const Rules := preload("res://minigames/piratenschiffe/schiff_rules.gd")
const Look := preload("res://minigames/piratenschiffe/schiff_look.gd")
const World := preload("res://minigames/piratenschiffe/piratenwelt.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const RemoteMotion := preload("res://core/remote_motion.gd")
const SendClock := preload("res://core/send_clock.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const Explosion := preload("res://core/explosion.gd")
const CmdLine := preload("res://core/cmdline.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Targets := preload("res://minigames/piratenschiffe/hafenziele.gd")
const Compass := preload("res://minigames/piratenschiffe/kompass.gd")
const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
## So lange zeigt die Hinweiszeile den nächsten Schritt.
const HELP_STEP_TIME := 30.0

## Schiffsnamen und -farben (wie die Teams in info.tres, auch wenn jeder allein segelt)
const SHIP_NAMES: Array[String] = ["Die Rotbärte", "Die Seeteufel", "Die Krakenbande", "Die Möwenschrecks"] # loc
const SHIP_COLORS: Array[Color] = [Color(0.92, 0.25, 0.2), Color(0.22, 0.5, 0.95), Color(0.66, 0.36, 0.9), Color(0.35, 0.8, 0.3)]

const GAME_ID := "piratenschiffe"
## Probe: höchstens so lange, früher, wenn jeder ein Floß getroffen hat
const PRACTICE_TIME := 20.0
const GOAL := "Besiegt die anderen Mannschaften! Wer stirbt, ist raus." # loc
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
## Ein Schubser an Deck ist kürzer
const SHOVE_TIME := 0.27
## So lange liegt eine im Schwertkampf gefallene Figur noch da (s, nur Bild)
const DEAD_SHOW := 2.5
## Ort einer Figur als eine Zahl (Netz): Schiffsindex, oder ISLAND_PLACE + Inselindex
const ISLAND_PLACE := 100
const MUTATION_DEFECT := "ueberlaeufer"
## Nebel (Dichte) an Deck, im Ausguck und beim Zuschauen
const FOG_DECK := 0.003
const FOG_NEST := 0.001
const FOG_WATCH := 0.002

enum State { WAITING, FIGHT, END, DONE }
enum { JUMP_SHIP, JUMP_ISLAND, JUMP_WATER }

@onready var _world_root: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud
@onready var _env: Environment = ($WorldEnvironment as WorldEnvironment).environment

var _state := State.WAITING
var _time_left := ROUND_TIME
var _arena := 180.0
var _islands: Array = []
## Mannschaften: Index -> { "members" (Spieler-IDs, auch Tote), "name", "color", "out" (-1 dabei, sonst
##   Reihenfolge des Ausscheidens) }
var _crews: Array = []
## Schiffe: Index -> { "owner" (Mannschaft), "name", "color" (wie die Mannschaft), "pos", "yaw", "speed", "sail", "rudder", "throttle",
##   "hp", "max_hp", "sunk" (-1 schwimmt, sonst Reihenfolge des Sinkens), "sink_age", "reload"
##   (Station -> Sekunden bis geladen), "look" (nur mit Bild), "motion" (nur Clients) }
var _ships: Array = []
## Spieler -> { "home" (Mannschaft), "ship" (Schiff, auf dem man steht, -1 auf einer Insel), "island" (Insel
##   oder -1), "deck" (Vector2 lokal x/z auf dem Schiff, auf der Insel Welt x/z), "facing" (lokal), "station"
##   (-1 keine), "rel", "pitch", "hp" (Schwerthiebe übrig), "death" ("" lebt, sonst "schwert", "kanone",
##   "wasser", "sinken"), "death_age", "death_from" (Startpunkt des Sprungs ins Wasser),
##   "alive", "moving", "climb" (0 Deck … 1 Ausguck), "shown" (gezeigte Deckposition), "character",
##   "hop" (Sekunden Sprung übrig), "hop_time" (so lange dauert er), "hop_from" (Startpunkt, lokal im neuen Schiff) }
var _people: Dictionary = {}
## Kugeln: Kennung -> { "owner", "ship", "pos", "last", "vel", "age", "node" }
var _balls: Dictionary = {}
## Zähler der Ereignisse, die alle Rechner gleich sehen müssen (Netztest tools/piratenschiffe_lauf.sh)
var event_counts := { "schuss": 0, "treffer": 0, "versenkt": 0, "station": 0, "haken": 0, "entern": 0, "schubser": 0,
		"hieb": 0, "tot": 0, "erobert": 0, "insel": 0, "wechsel": 0 }
## Verhakte Schiffe: "a:b" (a < b) -> Sekunden bis die Haken losgehen (Server rechnet, Clients zählen nur
## zur Anzeige mit und löschen erst, wenn der Server es meldet)
var _hooks: Dictionary = {}
## Wertung je Mannschaft (Rules.rank_value), wie vom Server verkündet
var final_values: Array = []

# Nur Server
var _timer := 0.0
var _next_id := 1
var _state_send := 0.0
var _send_clock := SendClock.new()
var _sunk_count := 0
var _out_count := 0 # alle Rechner: so viele Mannschaften sind schon raus (Reihenfolge)
var _hits: Dictionary = {} # Spieler -> Treffer (Rekord)
var _ram_cool: Dictionary = {} # "a:b" -> Sekunden
var _stun: Dictionary = {} # Spieler -> Sekunden, die er nach einem Schubser keine Station nimmt
var _shove_cool: Dictionary = {} # Spieler -> Sekunden bis zum nächsten Schubser
var _sword_cool: Dictionary = {} # Spieler -> Sekunden bis zum nächsten Hieb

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
var _jump: Array = [] # wohin man gerade springen könnte: [Art, Index, Landepunkt] (Art: JUMP_*), leer = nirgends
var _shove_send := 0.0
var _strike_send := 0.0
var _ropes: Dictionary = {} # "a:b" -> [Leine, Leine]
var _marker: Dictionary = {}
var _sync_debug: RemoteMotionDebug
var _clock_widget: HudKit.Clock
var _board: HudKit.Board
var _compass: Compass.Strip
var _seen: Dictionary = {} # Schiff -> [Stelle, Uhrzeit], wo man es zuletzt gesichtet hat
var _hull_bar: HudKit.Bar
var _reload_ring: HudKit.Ring
var _role_panel: PanelContainer
var _center_label: Label
var _hint_label: Label
var _role_label: Label
var _load_label: Label
var _feed: VBoxContainer
var _wave_time := 0.0
var _help: CanvasLayer
var _flash := {} # Station -> Sekunden (eigenes Schiff: Station leuchtet kurz auf, wenn man sie nimmt)

# Probe
var _practice: Practice
var _targets: Targets # nur während der Probe
var _practice_mark: Node3D # Kanone, auf die der Pfeil zeigt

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
	_islands = Rules.islands(crews.size(), GameManager.round_seed) # Saat vom Server, überall dieselbe Karte
	NetworkManager.log_info("Piratenschiffe: Karte %s, %d Inseln" % [Rules.MAPS[Rules.map_index(crews.size(), GameManager.round_seed)]["name"], _islands.size()])
	var biggest := 0
	for crew: Array in crews:
		biggest = maxi(biggest, crew.size())
	for i in crews.size():
		var crew: Array = crews[i]
		var spawn := Rules.spawn(i, crews.size())
		var hp := Rules.max_hp(crew.size(), biggest)
		_crews.append({ "members": crew.duplicate(), "name": _ship_name(i, crew), "color": _ship_color(i, crew), "out": -1,
				"label": _ship_label(i, crew) })
		_ships.append({ "owner": i, "name": _crews[i]["name"], "color": _crews[i]["color"],
				"pos": spawn[0], "yaw": spawn[1], "speed": 0.0, "sail": 0.0, "rudder": 0.0, "throttle": 0.0,
				"hp": hp, "max_hp": hp, "sunk": -1, "sink_age": 0.0, "reload": {} })
		for k in crew.size():
			var deck := Rules.deck_start(k)
			_people[crew[k]] = { "home": i, "ship": i, "island": -1, "deck": deck, "hop": 0.0, "hop_time": HOP_TIME, "hop_from": Vector3.ZERO,
					"shown": deck, "facing": 0.0, "station": -1, "rel": -PI / 2.0, "pitch": 0.08, "alive": true,
					"hp": Rules.SWORD_HP, "death": "", "death_age": 0.0, "death_from": Vector3.ZERO,
					"moving": false, "climb": 0.0, "character": null }
	var own: Dictionary = _people.get(local_id(), {})
	if not own.is_empty():
		_spectate = int(own["ship"])
	_cam_yaw = float(_ships[_spectate]["yaw"]) if not _ships.is_empty() else 0.0
	PadPlay.make(self)
	_practice = Practice.make(self, GAME_ID)
	_practice.sign_bottom = 140.0 # über Kanone und Ladezeit
	_practice.began.connect(_on_practice_began)
	_practice.ended.connect(_on_practice_ended)
	if NetworkManager.is_dedicated_server():
		return
	var world := World.new()
	_world_root.add_child(world)
	world.build(_arena, _islands)
	# Eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
	_env = _env.duplicate()
	($WorldEnvironment as WorldEnvironment).environment = _env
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
			var crew: Array = _crews[i]["members"]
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
	MinigameMusic.play(self, MinigameMusic.PIRATES, -5.0, 5.0) # 5 dB lauter abgemischt als die Rennmusik
	if _camera and not _bot and is_participant() and can_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		if _practice.wanted():
			_practice.begin(PRACTICE_TIME, true)
		else:
			_begin_fight()
	if not _practice.is_new_here: # wer neu ist, übt erst; das Ziel kommt danach
		_start_help()


func _begin_fight() -> void:
	NetworkManager.log_info("Piratenschiffe: Der Kampf beginnt")
	_timer = ROUND_TIME
	_on_fight()
	rpc_clients(&"_rpc_fight")


## Läuft der Kampf oder die Probe? Dann darf man sich bewegen, Stationen nehmen und schießen.
func _is_open() -> bool:
	return _state == State.FIGHT or _practice.running


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if is_server():
		_server_check_end()


func force_finish() -> void:
	_practice.stop(false)
	_finish_game()


func record_variant() -> String:
	return lineup() if is_team_mode() else "%d Schiffe" % _ships.size()


func record_label() -> Dictionary:
	return super() if is_team_mode() else Loc.msg_n("%d Schiffe", "%d Schiffe", _ships.size())


## Dieselbe Mannschaft? (Mannschaftskameraden schlägt und schubst man nicht)
func _friends(a: int, b: int) -> bool:
	return int(_people.get(a, {}).get("home", -1)) == int(_people.get(b, {}).get("home", -2))


## Ort einer Figur als eine Zahl: Schiffsindex oder ISLAND_PLACE + Insel.
static func _place_of(person: Dictionary) -> int:
	return int(person["ship"]) if int(person["ship"]) >= 0 else ISLAND_PLACE + int(person["island"])


## Wem gehört dieses Schiff (Mannschaft), -1 bei ungültigem Index.
func ship_owner(ship_index: int) -> int:
	return int(_ships[ship_index]["owner"]) if ship_index >= 0 and ship_index < _ships.size() else -1


## Lebende Leute einer Mannschaft.
func alive_in(crew: int) -> Array:
	return (_crews[crew]["members"] as Array).filter(func(id: int) -> bool:
		return _people.has(id) and _people[id]["alive"])


## Welche Mannschaften stehen (lebend) auf diesem Schiff?
func crews_aboard(ship_index: int) -> Array:
	var result: Array = []
	for id: int in _people:
		var person: Dictionary = _people[id]
		if person["alive"] and int(person["ship"]) == ship_index and not result.has(int(person["home"])):
			result.append(int(person["home"]))
	return result


## Welt-Position der Körpermitte (Server-Rechnung ohne Schaukeln; für Kanonentreffer und Bots).
func body_point(id: int) -> Vector3:
	var person: Dictionary = _people[id]
	var deck: Vector2 = person["deck"]
	if int(person["ship"]) < 0:
		var island: Array = _islands[int(person["island"])]
		return Vector3(deck.x, Rules.island_height(deck, island) + Rules.BODY_MID, deck.y)
	var ship: Dictionary = _ships[person["ship"]]
	var local := Vector3(deck.x, Rules.DECK_Y + Rules.BODY_MID, deck.y)
	if int(person["station"]) == Rules.MAST:
		local = Vector3(0, Rules.NEST_Y - 1.0 + Rules.BODY_MID, Rules.MAST_Z)
	return Rules.to_world(ship["pos"], ship["yaw"], local)


## Wie _ship_name, für Servernachrichten: Der Name eines Spielers wird nie übersetzt, der eines Schiffs schon.
func _ship_label(index: int, crew: Array) -> Variant:
	var ship := _ship_name(index, crew)
	return ship if crew.size() == 1 and not is_team_mode() else Loc.msg(ship)


## Name einer Mannschaft (und ihrer Schiffe) in der eigenen Sprache
func _crew_name(index: int) -> String:
	return Loc.render(_crews[index]["label"])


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
	elif is_server() and _practice.running:
		_server_practice(delta)


func _tick_reload(ship: Dictionary, delta: float) -> void:
	var reload: Dictionary = ship["reload"]
	for station: int in reload.keys():
		reload[station] = float(reload[station]) - delta
		if float(reload[station]) <= 0.0:
			reload.erase(station)


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_send_clock.step(delta)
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
	for timers: Dictionary in [_stun, _shove_cool, _sword_cool]:
		for id: int in timers.keys():
			timers[id] = float(timers[id]) - delta
			if float(timers[id]) <= 0.0:
				timers.erase(id)
	_server_captures()
	_state_send -= delta
	if _state_send <= 0.0:
		_state_send = STATE_INTERVAL
		_broadcast_state()


## Erobern: Steht auf einem schwimmenden Schiff (lebend) nur noch eine fremde Mannschaft, gehört es ihr.
func _server_captures() -> void:
	for i in _ships.size():
		if int(_ships[i]["sunk"]) >= 0:
			continue
		var aboard := crews_aboard(i)
		if aboard.size() == 1 and int(aboard[0]) != ship_owner(i):
			_on_captured(i, aboard[0])
			rpc_clients(&"_rpc_captured", i, aboard[0])


## Ist nur noch eine Mannschaft (oder keine) dabei, ist der Kampf vorbei.
func _server_check_end() -> void:
	if _state == State.FIGHT and _crews.size() > 1 and _crews_left() <= 1:
		_end_fight()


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


## Wen würde dieser Spieler schubsen? Den nächsten Gegner auf demselben Deck (oder derselben Insel) in
## Reichweite (nicht oben im Ausguck), sonst -1. Mannschaftskameraden schubst man nicht.
func shove_target(id: int) -> int:
	return _nearest_enemy(id, Rules.SHOVE_RANGE, false)


## Wen träfe ein Schwerthieb? Den nächsten Gegner am selben Ort in Reichweite; wer im Ausguck sitzt, wird
## am Fuß des Masts getroffen (und fällt herunter).
func strike_target(id: int) -> int:
	return _nearest_enemy(id, Rules.SWORD_RANGE, true)


## Nächster lebender Gegner am selben Ort (Deck oder Insel) bis range, sonst -1. mast: auch wer im Ausguck sitzt.
func _nearest_enemy(id: int, range_m: float, mast: bool) -> int:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"]:
		return -1
	var best := -1
	var best_d := range_m
	var place := _place_of(person)
	for other: int in _people:
		var victim: Dictionary = _people[other]
		if other == id or not victim["alive"] or _place_of(victim) != place or _friends(id, other) \
				or (int(victim["station"]) == Rules.MAST and not mast):
			continue
		var d := (victim["deck"] as Vector2).distance_to(person["deck"])
		if d <= best_d:
			best_d = d
			best = other
	return best


## Wer steht auf Schiff ship_index an dieser Station? Spieler-ID oder -1.
func occupant(ship_index: int, station: int) -> int:
	if ship_index < 0:
		return -1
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
		people[id] = [deck.x, deck.y, person["facing"], person["station"], person["rel"], person["pitch"], _place_of(person)]
	rpc_clients(&"_rpc_state", _send_clock.time, ships, people, _timer)


## Schaden an einem Schiff (Kugel oder Rammen). ball_id -1 = Rammen.
func _server_damage(ship_index: int, damage: float, by_ship: int, by_player: int, pos: Vector3, ball_id: int) -> void:
	var ship: Dictionary = _ships[ship_index]
	if int(ship["sunk"]) >= 0 or _state != State.FIGHT:
		return
	ship["hp"] = maxf(0.0, float(ship["hp"]) - damage)
	# Treffer für den Rekord; ein Enterer an fremder Kanone zählt Schiffe der eigenen Mannschaft nicht
	if ball_id >= 0 and players.has(by_player) and int(_people.get(by_player, {}).get("home", -1)) != ship_owner(ship_index):
		_hits[by_player] = int(_hits.get(by_player, 0)) + 1
	_on_hit(ball_id, ship_index, by_ship, pos, damage)
	rpc_clients(&"_rpc_hit", ball_id, ship_index, by_ship, pos, damage)
	if float(ship["hp"]) <= 0.0:
		var order := _sunk_count
		_sunk_count += 1
		NetworkManager.log_info("Piratenschiffe: %s versenkt %s (%d.)" % [_ships[by_ship]["name"], ship["name"], order + 1])
		_on_sunk(ship_index, order, by_ship)
		rpc_clients(&"_rpc_sunk", ship_index, order, by_ship)
		_server_check_end()


func _afloat_count() -> int:
	var count := 0
	for ship: Dictionary in _ships:
		if int(ship["sunk"]) < 0:
			count += 1
	return count


func _crews_left() -> int:
	var count := 0
	for crew: Dictionary in _crews:
		if int(crew["out"]) < 0:
			count += 1
	return count


## Heilster schwimmender Rumpf (Anteil 0..1) der Schiffe dieser Mannschaft, 0 ohne Schiff.
func _hull_share(crew: int) -> float:
	var best := 0.0
	for ship: Dictionary in _ships:
		if int(ship["owner"]) == crew and int(ship["sunk"]) < 0:
			best = maxf(best, float(ship["hp"]) / maxf(float(ship["max_hp"]), 1.0))
	return best


## Wertung je Mannschaft (Rules.rank_value).
func _values() -> Array:
	var values: Array = []
	for i in _crews.size():
		var members: Array = _crews[i]["members"]
		var share := float(alive_in(i).size()) / maxf(1.0, float(members.size()))
		values.append(Rules.rank_value(share, _hull_share(i), _crews[i]["out"]))
	return values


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
	var by_player := {}
	for i in _crews.size():
		for id: int in _crews[i]["members"]:
			# Das Framework summiert im Team-Modus je Team: durch die Größe teilen, sonst gewinnt die größere Mannschaft
			by_player[id] = float(values[i]) / (teams[get_team_of(id)].size() if is_team_mode() else 1)
	if is_team_mode() and not has_mutation(MUTATION_DEFECT):
		ranking = make_team_ranking(values)
	else:
		# Überläufer zählen für die Mannschaft, in der sie am Ende sind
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
	for i in _crews.size():
		if float(values[i]) > float(values[best]):
			best = i
	var winners: Array = []
	for i in _crews.size():
		if is_equal_approx(float(values[i]), float(values[best])):
			winners.append(i)
	var names: Array = winners.map(func(i: int) -> Variant: return _crews[i]["label"])
	var text := winner_message(names)
	if _crews_left() == 1 and _crews.size() > 1:
		text = Loc.msg("%s gewinnt: als letzte Mannschaft am Leben!", [names[0]])
	elif _crews_left() > 1:
		text = Loc.msg_n("Zeit um! %s gewinnt: die meisten Leute am Leben.", "Zeit um! %s gewinnen: die meisten Leute am Leben.",
				names.size(), [Loc.list(names, " & ")])
	NetworkManager.log_info("Piratenschiffe: Endstand %s" % str(values))
	_on_game_over(text, winners, values)
	rpc_clients(&"_rpc_game_over", text, winners, values)
	finish(ranking)


# --- Server: Eingaben ----------------------------------------------------------------

## Eigene Figur auf dem Deck (lokale Koordinaten des Schiffs) bzw. auf der Insel (Welt) und Blickrichtung.
## place: Ort wie _place_of. Meldungen für einen anderen Ort als den, an dem der Server einen sieht (kurz
## nach einem Sprung), zählen nicht.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_walk(place: int, x: float, z: float, facing: float) -> void:
	var person: Dictionary = _people.get(get_sender_id(), {})
	if is_server() and not person.is_empty() and _place_of(person) == place:
		_server_walk(get_sender_id(), x, z, facing)


func _server_walk(id: int, x: float, z: float, facing: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or int(person["station"]) >= 0 \
			or not is_finite(x) or not is_finite(z) or not is_finite(facing):
		return
	person["deck"] = _clamp_place(person, Vector2(x, z))
	person["facing"] = wrapf(facing, -PI, PI)


## Punkt aufs Deck bzw. auf die Insel holen, je nachdem, wo die Figur steht.
func _clamp_place(person: Dictionary, p: Vector2) -> Vector2:
	if int(person["ship"]) < 0:
		return Rules.clamp_island(p, _islands[int(person["island"])])
	return Rules.clamp_deck(p)


## Station übernehmen (Index) oder verlassen (-1).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_use(station: int) -> void:
	if is_server() and NetworkManager.allow_request(get_sender_id(), "station", 150):
		_server_use(get_sender_id(), station)


func _server_use(id: int, station: int) -> bool:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or not _is_open():
		return false
	var ship_index: int = person["ship"]
	if _practice.running and station >= 0 and Rules.station_kind(station) != Rules.Kind.CANNON:
		return false
	if station >= 0 and (_stun.has(id) or ship_index < 0):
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


## {jump} an der Reling: aufs Schiff (Entern, zurück), auf eine Insel oder ins Wasser. kind: JUMP_*,
## index: Schiff bzw. Insel.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_jump(kind: int, index: int) -> void:
	if is_server() and NetworkManager.allow_request(get_sender_id(), "board", 250):
		_server_jump(get_sender_id(), kind, index)


func _server_jump(id: int, kind: int, index: int) -> bool:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or _state != State.FIGHT or int(person["station"]) >= 0 or _stun.has(id):
		return false
	# Die Deckposition kommt etwas verspätet an: der Server lässt etwas Spielraum
	var target := jump_target(id, 0.8)
	if kind == JUMP_WATER:
		# Ins Wasser nur an der Reling (und nur, wenn nichts zum Hinüberspringen da ist, sonst wollte man das)
		if int(person["ship"]) < 0 or not Rules.at_rail(person["deck"]) or (not target.is_empty() and int(target[0]) != JUMP_WATER):
			return false
		_server_kill(id, "wasser", -1)
		return true
	if kind == JUMP_SHIP:
		var spot := _ship_spot(id, index, 0.8)
		if not spot.is_finite():
			return false
		_on_board(id, index, spot.x, spot.y)
		rpc_clients(&"_rpc_boarded", id, index, spot.x, spot.y)
		_server_check_end() # Überläufer: die alte Mannschaft kann jetzt leer sein
		return true
	if kind == JUMP_ISLAND and not target.is_empty() and int(target[0]) == JUMP_ISLAND and int(target[1]) == index:
		var spot: Vector2 = target[2]
		_on_land(id, index, spot.x, spot.y)
		rpc_clients(&"_rpc_landed", id, index, spot.x, spot.y)
		return true
	return false


## Entern (nur der Server und Tests): auf Schiff target springen.
func _server_board(id: int, target: int) -> bool:
	return _server_jump(id, JUMP_SHIP, target)


## Landepunkt (Deck von to), wenn dieser Spieler von seinem Platz (Deck oder Strand) aus auf Schiff to
## springen kann, sonst Vector2.INF.
func _ship_spot(id: int, to: int, extra := 0.0) -> Vector2:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or to < 0 or to >= _ships.size() or int(_ships[to]["sunk"]) >= 0:
		return Vector2.INF
	if int(person["ship"]) >= 0:
		return board_spot(id, to, extra)
	var target: Dictionary = _ships[to]
	var deck: Vector2 = person["deck"]
	return Rules.deck_spot_from(Vector3(deck.x, 0, deck.y), target["pos"], target["yaw"], Rules.BOARD_REACH + extra)


## Wohin springt dieser Spieler mit {jump}? [Art, Index, Landepunkt] oder leer. Schiffe der eigenen
## Mannschaft gehen vor, dann fremde, dann Inseln; ganz an der Reling ohne all das: ins Wasser.
func jump_target(id: int, extra := 0.0) -> Array:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"]:
		return []
	var best: Array = []
	for i in _ships.size():
		if i == int(person["ship"]):
			continue
		var spot := _ship_spot(id, i, extra)
		if spot.is_finite() and (best.is_empty() or (ship_owner(i) == int(person["home"]) and ship_owner(best[1]) != int(person["home"]))):
			best = [JUMP_SHIP, i, spot]
	if not best.is_empty() or int(person["ship"]) < 0:
		return best
	var ship: Dictionary = _ships[person["ship"]]
	var deck: Vector2 = person["deck"]
	if not Rules.at_rail(deck):
		return []
	var world := Rules.to_world(ship["pos"], ship["yaw"], Vector3(deck.x, Rules.DECK_Y, deck.y))
	var land := Rules.island_spot(world, _islands, Rules.ISLAND_REACH + extra)
	if int(land[0]) >= 0:
		return [JUMP_ISLAND, land[0], land[1]]
	return [JUMP_WATER, -1, Vector2.INF]


## Schubsen ({aim} frei an Deck oder auf einer Insel): der nächste Gegner in Reichweite verliert seine Station.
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
	var place := _place_of(victim)
	var spot := _clamp_place(victim, (victim["deck"] as Vector2) + dir * Rules.SHOVE_PUSH)
	var ship_index: int = victim["ship"]
	if ship_index >= 0 and ship_owner(ship_index) != int(victim["home"]):
		# Ein Enterer fliegt über die Reling zurück auf ein nahes Schiff seiner Mannschaft
		for home: int in _ships.size():
			if ship_owner(home) != int(victim["home"]) or not can_board(ship_index, home):
				continue
			var from: Dictionary = _ships[ship_index]
			var to: Dictionary = _ships[home]
			var back := Rules.board_spot(from["pos"], from["yaw"], victim["deck"], to["pos"], to["yaw"], 1000.0)
			if back.is_finite():
				place = home
				spot = back
				break
	_on_shove(id, victim_id, place, spot.x, spot.y)
	rpc_clients(&"_rpc_shoved", id, victim_id, place, spot.x, spot.y)
	return true


## Schwerthieb ({primary} frei an Deck oder auf einer Insel). Auch ein Hieb ins Leere geht an alle (Bild).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_strike() -> void:
	if is_server():
		_server_strike(get_sender_id())


func _server_strike(id: int) -> bool:
	# Betäubt (nach Hieb oder Schubser) darf man zurückschlagen, sonst gewinnt immer, wer zuerst trifft
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"] or not _is_open() or int(person["station"]) >= 0 \
			or _sword_cool.has(id):
		return false
	_sword_cool[id] = Rules.SWORD_COOLDOWN
	var victim_id := strike_target(id)
	var hp := -1
	if victim_id >= 0:
		var victim: Dictionary = _people[victim_id]
		hp = int(victim["hp"]) - 1
		_stun[victim_id] = Rules.SWORD_STUN
		if hp > 0 and int(victim["station"]) >= 0:
			_set_station(victim_id, -1)
	_on_strike(id, victim_id, hp)
	rpc_clients(&"_rpc_struck", id, victim_id, hp)
	if victim_id >= 0 and hp <= 0:
		_server_kill(victim_id, "schwert", id)
	return victim_id >= 0


## Tod (nur Server): Schwert, Kanone, Wasser. Danach prüfen, ob eine Mannschaft raus und der Kampf aus ist.
func _server_kill(id: int, how: String, by: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"]:
		return
	_stun.erase(id)
	_on_killed(id, how, by)
	rpc_clients(&"_rpc_killed", id, how, by)
	_server_check_end()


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
	if not _is_open():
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


## Kugel gegen Figuren (direkter Treffer tötet, die Kugel fliegt weiter) und Rümpfe (nur Server, vor
## Wasser und Inseln). true = Rumpf getroffen.
func _server_ball_hit(ball_id: int) -> bool:
	var ball: Dictionary = _balls[ball_id]
	var from: Vector3 = ball.get("last", ball["pos"])
	var to: Vector3 = ball["pos"]
	for id: int in _people.keys():
		var person: Dictionary = _people[id]
		# Wer auf dem feuernden Schiff steht, steht hinter der Mündung
		if not person["alive"] or int(person["ship"]) == int(ball["ship"]):
			continue
		if Rules.ball_hits_body(from, to, body_point(id)):
			_server_kill(id, "kanone", int(ball["owner"]))
			if _state != State.FIGHT:
				return false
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


# --- Probe: Hafenmanöver -------------------------------------------------------------

func _on_practice_began() -> void:
	_targets = Targets.new()
	_effects.add_child(_targets)
	for ship: Dictionary in _ships:
		_targets.add_ship(ship["pos"], ship["yaw"], _camera != null)


## Nur Server: Die Schiffe liegen still, geladen und gelaufen wird wie im Kampf.
func _server_practice(delta: float) -> void:
	_send_clock.step(delta)
	for ship: Dictionary in _ships:
		_tick_reload(ship, delta)
	for id: int in _sword_cool.keys():
		_sword_cool[id] = float(_sword_cool[id]) - delta
		if float(_sword_cool[id]) <= 0.0:
			_sword_cool.erase(id)
	_state_send -= delta
	if _state_send <= 0.0:
		_state_send = STATE_INTERVAL
		_broadcast_state()


## Trifft die Kugel ein Floß? Das meldet der Server allen.
func _server_target_hit(ball_id: int) -> bool:
	var ball: Dictionary = _balls[ball_id]
	var target := _targets.hit_by(ball.get("last", ball["pos"]), ball["pos"])
	if target < 0:
		return false
	_on_target(ball_id, target, ball["owner"])
	rpc_clients(&"_rpc_target", ball_id, target, ball["owner"])
	return true


@rpc("authority", "call_remote", "reliable")
func _rpc_target(ball_id: int, target: int, by: int) -> void:
	_on_target(ball_id, target, by)


func _on_target(ball_id: int, target: int, by: int) -> void:
	var ball: Dictionary = _balls.get(ball_id, {})
	_balls.erase(ball_id)
	_free_ball(ball)
	if _targets == null:
		return
	var at := _targets.sink(target)
	if _camera == null:
		return
	Explosion.spawn(_effects, at + Vector3(0, 1.0, 0), 1.0, 60.0)
	Look.burst(_effects, at + Vector3(0, 1.0, 0), Look.WOOD, 22, 8.0, 0.25, 0.9)
	Look.splash(_effects, at, 1.6)
	Sfx.play_at("kart_crash", at, -1.0, 60.0, 0.15)
	if by == local_id():
		_practice.verdict(true, "Versenkt! Genauso triffst du Schiffe.") # loc
		_practice.done()


## Über Bord gesprungen: im Kampf der Tod, hier nur nass. Rechnet der eigene Rechner, die anderen sehen ihn wieder an Deck.
func _practice_splash() -> void:
	var person := _local_person()
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		Look.splash(_effects, character.global_position + Vector3(0, -1.0, 0), 1.0)
		Sfx.play_at("platsch", character.global_position, -2.0, 40.0, 0.1)
	person["deck"] = Rules.deck_start((_crews[person["home"]]["members"] as Array).find(local_id()))
	_practice.verdict(false, "Platsch! Im Kampf wärst du jetzt tot.") # loc


## Ein Satz mit dem nächsten Schritt und ein Pfeil: zur nächsten freien Kanone, dann auf ein Floß.
func _practice_hud(person: Dictionary) -> void:
	if person.is_empty() or _bot:
		return
	var mark: Node3D = null
	var station: int = person["station"]
	if station >= 0:
		mark = _targets.nearest(_ships[person["ship"]], Rules.station_side(station), _rel)
		_help.step("{look} zielen, {primary} feuern: Triff ein Floß!") # loc
	else:
		var best := INF
		var cannons: Dictionary = (_ships[person["ship"]]["look"] as Dictionary)["cannons"]
		for i: int in cannons:
			var d := (person["deck"] as Vector2).distance_to(Rules.station_spot(i))
			if occupant(person["ship"], i) < 0 and d < best:
				best = d
				mark = cannons[i]
		_help.step("An die Kanone: {interact}" if _near_station >= 0 else "Lauf zu einer Kanone: {move}") # loc
	_mark(mark, 4.2 if station >= 0 else 1.4) # über der Fahne bzw. dicht über dem Rohr


func _mark(node: Node3D, height := 0.0) -> void:
	if node == _practice_mark:
		return
	if is_instance_valid(_practice_mark):
		_help.remove_marker(_practice_mark)
	_practice_mark = node
	if node:
		_help.add_marker(node, "▼", Color(1.0, 0.85, 0.35), height, true, 2.4)


## Alles wie vor dem Start: Flöße und Kugeln weg, Kanonen geladen, alle an ihrem Platz an Deck.
func _on_practice_ended(real: bool) -> void:
	_clear_balls()
	if _targets:
		_targets.queue_free()
		_targets = null
	if _help:
		_mark(null)
		_help.step("")
	if not real:
		return
	_stun.clear()
	_sword_cool.clear()
	_shove_cool.clear()
	_flash.clear()
	for key: String in event_counts:
		event_counts[key] = 0
	for ship: Dictionary in _ships:
		(ship["reload"] as Dictionary).clear()
	for i in _crews.size():
		for k in (_crews[i]["members"] as Array).size():
			var person: Dictionary = _people[_crews[i]["members"][k]]
			person["station"] = -1
			person["deck"] = Rules.deck_start(k)
			person["shown"] = person["deck"]
			person["facing"] = 0.0
			person["rel"] = -PI / 2.0
			person["pitch"] = 0.08
			person["moving"] = false
	_rel = -PI / 2.0
	_pitch = 0.08
	_cam_pitch = 0.3
	_fire_cooldown = 0.0
	_use_cooldown = 0.0
	_strike_send = 0.0
	_last_walk = Vector3(INF, INF, INF)
	var own := _local_person()
	if not own.is_empty():
		_cam_yaw = float(_ships[own["ship"]]["yaw"])
	if _camera:
		_place_camera(0.0, true)
	if is_server():
		_begin_fight()
		_server_check_end() # die anderen können während der Probe gegangen sein
	if _practice.is_new_here and _help:
		_after(Practice.GO_TIME, _start_help)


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
		if p.size() > 6 and int(p[6]) != _place_of(person):
			continue # Sprung an einen anderen Ort ist hier noch nicht angekommen (oder schon weiter)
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
func _rpc_landed(id: int, island: int, x: float, z: float) -> void:
	_on_land(id, island, x, z)


@rpc("authority", "call_remote", "reliable")
func _rpc_shoved(by: int, victim: int, place: int, x: float, z: float) -> void:
	_on_shove(by, victim, place, x, z)


@rpc("authority", "call_remote", "reliable")
func _rpc_struck(by: int, victim: int, hp: int) -> void:
	_on_strike(by, victim, hp)


@rpc("authority", "call_remote", "reliable")
func _rpc_killed(id: int, how: String, by: int) -> void:
	_on_killed(id, how, by)


@rpc("authority", "call_remote", "reliable")
func _rpc_captured(ship_index: int, crew: int) -> void:
	_on_captured(ship_index, crew)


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
func _rpc_game_over(text: Variant, winners: Array, values: Array) -> void:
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
	var here := int(person["ship"])
	if here == a or here == b or ship_owner(a) == int(person["home"]) or ship_owner(b) == int(person["home"]):
		_show_center("Enterhaken! Die Schiffe hängen aneinander.", 2.0)
		if _help:
			var text := tr("Enterhaken! An die Reling zum anderen Schiff laufen und {jump} drücken: rüberspringen. "
					+ "Drüben mit {primary} (Schwert) kämpfen, {aim} schubst. Steht nur noch ihr drauf, gehört das Schiff euch.")
			if has_mutation(MUTATION_DEFECT):
				text = tr("Enterhaken! An der Reling bringt {jump} dich hinüber – aber wer ein fremdes Schiff betritt, läuft zu dessen Mannschaft über.")
			_help.explain_once("entern", text)


## Spieler id springt auf Schiff ship_index (Deckpunkt x/z dort), von einem anderen Schiff oder vom Strand.
func _on_board(id: int, ship_index: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	var from: int = person["ship"]
	event_counts["entern"] += 1
	person["ship"] = ship_index
	person["island"] = -1
	person["station"] = -1
	person["deck"] = Vector2(x, z)
	person["shown"] = Vector2(x, z)
	person["climb"] = 0.0
	var switched := has_mutation(MUTATION_DEFECT) and ship_owner(ship_index) != int(person["home"])
	if switched:
		_switch_crew(id, ship_owner(ship_index))
	_after_jump(id)
	if _camera == null:
		return
	var look: Dictionary = _ships[ship_index].get("look", {})
	if not look.is_empty():
		_hop_character(person, look["body"])
	var who := get_player_name(id)
	var mine := _own_crew()
	var ours := ship_owner(ship_index) == int(person["home"])
	if switched:
		pass # die Meldung zum Überlaufen reicht
	elif id == local_id():
		_show_center(tr("An Bord!") if ours else tr("Geentert: %s!") % _crew_name(ship_owner(ship_index)), 1.5)
	elif ship_owner(ship_index) == mine and int(person["home"]) != mine:
		_add_feed(tr("%s entert unser Schiff!") % who)
	elif from >= 0 and ship_owner(from) == mine and int(person["home"]) != mine:
		_add_feed(tr("%s ist wieder drüben.") % who)
	elif int(person["home"]) == mine and not ours:
		_add_feed(tr("%s entert %s!") % [who, _crew_name(ship_owner(ship_index))])


## Spieler id springt von der Reling auf die Insel island (Weltpunkt x/z).
func _on_land(id: int, island: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty():
		return
	event_counts["insel"] += 1
	person["ship"] = -1
	person["island"] = island
	person["station"] = -1
	person["deck"] = Vector2(x, z)
	person["shown"] = Vector2(x, z)
	person["climb"] = 0.0
	_after_jump(id)
	if _camera == null:
		return
	_hop_character(person, _world_root)
	if id == local_id():
		_show_center(Keybinds.fill(tr("An Land! {jump} am Strand: zurück an Bord, wenn ein Schiff nah ist.")), 2.0)
		if _help:
			_help.explain_once("insel", tr("Auf der Insel bist du vor dem Sinken sicher, aber nicht vor Kanonenkugeln. "
					+ "Lauf an den Strand und drück {jump}, wenn ein Schiff nah genug ist."))
	elif int(person["home"]) == _own_crew():
		_add_feed(tr("%s springt an Land.") % get_player_name(id))


## Nach jedem Sprung: die eigene Steuerung neu anfangen lassen.
func _after_jump(id: int) -> void:
	if id != local_id():
		return
	_last_walk = Vector3(INF, INF, INF)
	_walk_send = 0.0
	_use_cooldown = 0.3
	_jump = []


## Figur an einen neuen Träger hängen (Schiffskörper oder Welt) und im Bogen dorthin springen lassen.
func _hop_character(person: Dictionary, parent: Node3D) -> void:
	var character: Character = person.get("character")
	if character == null or not is_instance_valid(character):
		return
	var start := character.global_position
	character.reparent(parent, false)
	person["hop_from"] = parent.global_transform.affine_inverse() * start
	person["hop"] = HOP_TIME
	person["hop_time"] = HOP_TIME
	Sfx.play_at("sprint", start, -6.0, 20.0, 0.1)


## Mutation „Überläufer“: Spieler id gehört jetzt zur Mannschaft crew.
func _switch_crew(id: int, crew: int) -> void:
	var person: Dictionary = _people[id]
	var before: int = person["home"]
	if crew < 0 or crew == before:
		return
	(_crews[before]["members"] as Array).erase(id)
	(_crews[crew]["members"] as Array).append(id)
	person["home"] = crew
	_crews[crew]["out"] = -1 # auf ein leeres Schiff übergelaufen: Die Mannschaft ist wieder dabei
	event_counts["wechsel"] += 1
	_check_crews_out()
	if _camera == null:
		return
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		character.set_team_color(_crews[crew]["color"])
	if id == local_id():
		_show_center(tr("Übergelaufen! Du gehörst jetzt zu %s.") % _crew_name(crew), 2.5)
	else:
		_add_feed(tr("%s läuft über zu %s!") % [get_player_name(id), _crew_name(crew)])


## Schubser: victim verliert seine Station und landet an Ort place bei x/z (Enterer: zurück auf einem
## Schiff seiner Mannschaft).
func _on_shove(by: int, victim: int, place: int, x: float, z: float) -> void:
	var person: Dictionary = _people.get(victim, {})
	if person.is_empty():
		return
	event_counts["schubser"] += 1
	if place != _place_of(person) and place >= 0 and place < _ships.size():
		_on_board(victim, place, x, z)
		if victim == local_id():
			_show_center(tr("%s wirft dich über die Reling zurück!") % get_player_name(by), 1.5)
		return
	if int(person["station"]) >= 0:
		_on_station(victim, -1, x, z)
	person["deck"] = Vector2(x, z)
	if _camera == null:
		return
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		person["hop_from"] = character.position # von da, wo man ihn gerade sieht (auch an der Kanone oder mitten im Sprung)
		person["hop"] = SHOVE_TIME
		person["hop_time"] = SHOVE_TIME
		Sfx.play_at("rempler", character.global_position, -2.0, 25.0, 0.1)
	if victim == local_id():
		_show_center(tr("%s schubst dich!") % get_player_name(by), 1.2)


## Schwerthieb von by; victim -1 = ins Leere, sonst hat er noch hp Leben (0 = tot, das meldet _on_killed).
func _on_strike(by: int, victim: int, hp: int) -> void:
	var attacker: Dictionary = _people.get(by, {})
	if attacker.is_empty():
		return
	var target: Dictionary = _people.get(victim, {})
	if not target.is_empty():
		event_counts["hieb"] += 1
		target["hp"] = maxi(0, hp)
		# Zum Getroffenen drehen
		var off: Vector2 = (target["deck"] as Vector2) - (attacker["deck"] as Vector2)
		if off.length() > 0.05:
			attacker["facing"] = atan2(-off.x, -off.y)
	if _camera == null:
		return
	var character: Character = attacker.get("character")
	if character and is_instance_valid(character):
		character.strike()
		if target.is_empty():
			Sfx.play_at("zischen", character.global_position, -14.0, 14.0, 0.2)
	var hit: Character = target.get("character") if not target.is_empty() else null
	if hit and is_instance_valid(hit):
		Sfx.play_at("tung_schlag", hit.global_position, -4.0, 25.0, 0.15)
		Look.burst(_effects, hit.global_position + Vector3.UP * 1.2, Color(0.95, 0.95, 1.0), 8, 3.0, 0.12, 0.4)
		if victim == local_id() and hp > 0:
			_show_center(tr("%s trifft dich mit dem Schwert! Noch %d Treffer, dann bist du raus.") % [get_player_name(by), hp], 1.5)


## Spieler id ist tot (Schwert, Kanone, Wasser). Kein Wiedereinstieg.
func _on_killed(id: int, how: String, by: int) -> void:
	var person: Dictionary = _people.get(id, {})
	if person.is_empty() or not person["alive"]:
		return
	var character: Character = person.get("character")
	if character and is_instance_valid(character):
		person["death_from"] = character.position
	_mark_dead(id, how)
	_check_crews_out()
	if _camera == null:
		return
	var who := get_player_name(id)
	var killer := get_player_name(by) if _people.has(by) else ""
	if character and is_instance_valid(character):
		match how:
			"kanone":
				character.burst(_effects, 6.0)
				character.visible = false
				Look.burst(_effects, character.global_position + Vector3.UP, Look.WOOD, 14, 6.0, 0.2, 0.8)
				Sfx.play_at("explosion", character.global_position, -2.0, 50.0, 0.1)
			"schwert":
				Sfx.play_at("todesklang", character.global_position, -6.0, 30.0, 0.1)
			"wasser":
				Sfx.play_at("sprint", character.global_position, -6.0, 20.0, 0.1)
	var text: String = { "kanone": tr("%s wird von einer Kanonenkugel erwischt!") % who,
			"schwert": tr("%s fällt im Schwertkampf gegen %s.") % [who, killer] if killer != "" else tr("%s fällt im Schwertkampf.") % who,
			"wasser": tr("%s springt über Bord!") % who }.get(how, tr("%s ist raus.") % who)
	_add_feed(text)
	if id == local_id():
		_spectate = int(person["ship"]) if int(person["ship"]) >= 0 and int(_ships[person["ship"]]["sunk"]) < 0 \
				else _next_afloat(maxi(0, _spectate), 1)
		var reason: String = { "kanone": tr("Direkter Kanonentreffer!"), "schwert": tr("Vom Schwert erwischt!"),
				"wasser": tr("Ab ins Wasser!") }.get(how, "")
		_show_center("%s %s" % [reason, tr("Du bist raus.")], 3.0)


## Tot markieren (alle Rechner gleich).
func _mark_dead(id: int, how: String) -> void:
	var person: Dictionary = _people[id]
	person["alive"] = false
	person["station"] = -1
	person["hp"] = 0
	person["death"] = how
	person["death_age"] = 0.0
	event_counts["tot"] += 1
	_stun.erase(id)


## Mannschaften ohne Lebende sind raus; wer im selben Ereignis ausscheidet, teilt sich den Platz.
func _check_crews_out() -> void:
	var newly: Array = []
	for i in _crews.size():
		if int(_crews[i]["out"]) < 0 and alive_in(i).is_empty():
			newly.append(i)
	if newly.is_empty():
		return
	for i: int in newly:
		_crews[i]["out"] = _out_count
	_out_count += 1
	if _camera == null:
		return
	for i: int in newly:
		if i == _own_crew():
			_add_feed("Unsere Mannschaft ist raus!")
		else:
			_add_feed(tr("%s ist raus!") % _crew_name(i))


## Schiff ship_index gehört jetzt der Mannschaft crew (Erobern).
func _on_captured(ship_index: int, crew: int) -> void:
	var ship: Dictionary = _ships[ship_index]
	var before: int = ship["owner"]
	ship["owner"] = crew
	ship["name"] = _crews[crew]["name"]
	ship["color"] = _crews[crew]["color"]
	event_counts["erobert"] += 1
	if _camera == null:
		return
	var look: Dictionary = ship.get("look", {})
	if not look.is_empty():
		Look.recolor(look, ship["color"])
		Sfx.play_at("schiffshupe", (look["root"] as Node3D).global_position, -6.0, 80.0, 0.1)
	var mine := _own_crew()
	if crew == mine:
		_show_center("Schiff erobert! Es gehört jetzt uns.", 2.0)
		Sfx.play("jubel", -8.0)
	elif before == mine:
		_add_feed(tr("%s hat unser Schiff erobert!") % _crew_name(crew))
	else:
		_add_feed(tr("%s erobert ein Schiff!") % _crew_name(crew))


func _on_shot(ball_id: int, owner: int, ship_index: int, station: int, pos: Vector3, vel: Vector3) -> void:
	if not _is_open():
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
	var own := _own_crew()
	var ram := ball_id < 0
	if own >= 0 and ship_owner(by_ship) == own and ship_owner(ship_index) != own:
		_add_feed((tr("Gerammt bei %s!") if ram else tr("Treffer bei %s!")) % _crew_name(ship_owner(ship_index)))
	elif own >= 0 and ship_owner(ship_index) == own:
		_add_feed("Wir sind gerammt worden!" if ram else "Wir sind getroffen!")
		if _help:
			_help.explain_once("rumpf", tr("Treffer! Sinkt der Rumpf auf 0, geht jeder an Bord mit unter. Fahrt weg oder schießt zurück!"))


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
	# Wer an Bord steht, geht mit unter (auch Enterer); wer woanders ist, lebt weiter
	var aboard_lost := false
	for id: int in _people:
		var person: Dictionary = _people[id]
		if int(person["ship"]) == ship_index and person["alive"]:
			if id == local_id():
				aboard_lost = true
			_mark_dead(id, "sinken")
	_check_crews_out()
	if _camera == null:
		return
	var pos: Vector3 = ship["pos"]
	Explosion.spawn(_effects, pos + Vector3(0, 2.5, 0), 2.2, 120.0)
	Sfx.play_at("versinken", pos, 2.0, 90.0)
	var look: Dictionary = ship.get("look", {})
	if not look.is_empty():
		(look["smoke"] as CPUParticles3D).emitting = true
	_add_feed(tr("%s versenkt %s!") % [_crew_name(ship_owner(by_ship)), _crew_name(ship_owner(ship_index))] if by_ship != ship_index \
			else tr("%s ist gesunken!") % _crew_name(ship_owner(ship_index)))
	var mine := _own_crew()
	if aboard_lost:
		_spectate = _next_afloat(ship_index, 1)
		_show_center("Du gehst mit dem Schiff unter! Du bist raus.", 3.0)
	elif mine >= 0 and ship_owner(ship_index) == mine and _alive_here():
		_show_center("Unser Schiff ist gesunken! Ihr seid noch dabei, solange jemand lebt.", 3.0)
	elif mine >= 0 and ship_owner(by_ship) == mine and _alive_here():
		_show_center(tr("Versenkt: %s!") % _crew_name(ship_owner(ship_index)), 2.0)
		Sfx.play("jubel", -8.0)
	if _spectate == ship_index:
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
	(_crews[person["home"]]["members"] as Array).erase(id)
	_stun.erase(id)
	_shove_cool.erase(id)
	_sword_cool.erase(id)
	_check_crews_out()


func _on_game_over(text: Variant, winners: Array, values: Array) -> void:
	_state = State.DONE
	final_values = values.duplicate()
	_clear_balls()
	for id: int in _people:
		var character: Character = _people[id].get("character")
		if character and _people[id]["alive"]:
			character.anim = "cheer" if winners.has(int(_people[id]["home"])) else "idle"
	if _center_label:
		_center_label.text = Loc.render(text)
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
		if is_server() and _practice.running and _server_target_hit(ball_id):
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
	var look := Look.build_ship(ship["color"], _crew_name(ship["owner"]))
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
		character.set_team_color(_crews[person["home"]]["color"])
	# Das Schwert trägt jeder; zu sehen ist es nur frei an Deck oder an Land (_place_character)
	MobaGear.attach(character, "saebel")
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
	var here := _local_ship()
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
		var pace := absf(float(ship["speed"])) / Rules.MAX_SPEED if int(ship["sunk"]) < 0 else 0.0
		look["pace"] = lerpf(float(look.get("pace", 0.0)), pace, 1.0 - exp(-2.0 * delta))
		(look["wake"] as ShaderMaterial).set_shader_parameter(&"speed", look["pace"])
		(look["wheel"] as Node3D).rotation.z = float(ship.get("rudder", 0.0)) * 1.4
		# Schild über fremden Schiffen: nur wenn gesichtet (nah genug oder vom Ausguck)
		var label: Label3D = look["label"]
		var hp_bar := ceili(float(ship["hp"]) / float(ship["max_hp"]) * 10.0)
		label.text = "%s\n%s" % [_crew_name(ship_owner(i)), "■".repeat(hp_bar) + "□".repeat(10 - hp_bar)] if int(ship["sunk"]) < 0 \
				else tr("%s\nversenkt") % _crew_name(ship_owner(i))
		label.visible = i != here and _spotted(i) and root.visible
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
		if mine and _is_open():
			var person := _local_person()
			var free := occupant(index, station) < 0 and (not _practice.running or Rules.station_kind(station) == Rules.Kind.CANNON)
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
	if not mine or not _is_open():
		return
	# An der Reling liegt oft auch eine Kanone in Reichweite: dann beides untereinander
	var lines: Array[String] = []
	if not _jump.is_empty() and int(_jump[0]) != JUMP_WATER:
		var deck: Vector2 = _local_person()["deck"]
		prompt.position = Vector3(deck.x, Rules.DECK_Y + 3.5, deck.y) # über dem Namen
		lines.append("{jump}: %s" % _jump_action())
	if _near_station >= 0:
		prompt.position = (Rules.STATIONS[_near_station]["pos"] as Vector3) + Vector3(0, 2.3, 0)
		lines.append("{interact}: %s" % _station_action(_near_station))
	if not lines.is_empty():
		prompt.visible = true
		prompt.text = Keybinds.fill("\n".join(lines))


## Was {jump} gerade tut (Schild und Hinweis).
func _jump_action() -> String:
	if _jump.is_empty():
		return ""
	match int(_jump[0]):
		JUMP_SHIP:
			if ship_owner(_jump[1]) != _own_crew():
				return tr("Entern!")
			return tr("zurück an Bord") if int(_local_person().get("ship", -1)) >= 0 else tr("an Bord springen")
		JUMP_ISLAND:
			return tr("auf die Insel springen")
	return tr("über Bord springen (tot!)")


func _station_action(station: int) -> String:
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			return tr("Steuer übernehmen")
		Rules.Kind.MAST:
			return tr("Mast hochklettern")
	return tr("Kanone bedienen")


## Sieht man dieses fremde Schiff gerade (nah genug, oder jemand aus der Mannschaft im Ausguck eines
## Schiffs in Sichtweite)?
func _spotted(index: int) -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"]:
		return true
	var target: Vector3 = _ships[index]["pos"]
	var me := _local_point()
	if Vector2(me.x, me.z).distance_to(Vector2(target.x, target.z)) <= Rules.DECK_SIGHT:
		return true
	for id: int in _people:
		var mate: Dictionary = _people[id]
		if mate["alive"] and _friends(id, local_id()) and int(mate["station"]) == Rules.MAST \
				and (_ships[mate["ship"]]["pos"] as Vector3).distance_to(target) <= Rules.LOOKOUT_RANGE:
			return true
	return false


## Wo man selbst steht (Welt, ungefähr): Schiffsmitte oder Platz auf der Insel.
func _local_point() -> Vector3:
	var person := _local_person()
	if person.is_empty():
		return Vector3.ZERO
	if int(person["ship"]) >= 0:
		return _ships[person["ship"]]["pos"]
	var deck: Vector2 = person["deck"]
	return Vector3(deck.x, 0, deck.y)


## Figur an ihren Platz stellen: an Deck (frei), an der Station, am Mast, im Ausguck oder auf einer Insel.
## Tote: liegen kurz (Schwert), springen ins Wasser, sinken mit dem Schiff oder sind schon zerplatzt (Kanone).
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
		_place_dead(person, character, delta)
		return
	# Schwert nur frei an Deck oder an Land
	_show_sword(character, station < 0 and climb <= 0.0)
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
			# Frei an Deck (oder an Land): die eigene Figur sofort, fremde gleiten zur gemeldeten Stelle
			var target: Vector2 = person["deck"]
			if float(person["hop"]) > 0.0 and delta > 0.0:
				# Sprung an einen anderen Ort (oder Schubser): im Bogen vom Startpunkt zur Landestelle
				person["hop"] = maxf(0.0, float(person["hop"]) - delta)
				var t := 1.0 - float(person["hop"]) / float(person["hop_time"])
				var from: Vector3 = person["hop_from"]
				character.position = from.lerp(_ground_point(person, target), t) + Vector3.UP * sin(t * PI) * 1.2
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
			character.position = _ground_point(person, shown)
			character.rotation.y = lerp_angle(character.rotation.y, float(person["facing"]), 1.0 - exp(-14.0 * delta)) if delta > 0.0 \
					else float(person["facing"])
			if not character.is_striking():
				character.anim = "run" if (person["moving"] if mine else moving) else "idle"


## Füße (lokal im Träger: Schiffskörper oder Welt) an Deck- bzw. Inselpunkt p.
func _ground_point(person: Dictionary, p: Vector2) -> Vector3:
	if int(person["ship"]) < 0 and int(person["island"]) >= 0:
		return Vector3(p.x, Rules.island_height(p, _islands[int(person["island"])]), p.y)
	return Vector3(p.x, Rules.DECK_Y, p.y)


func _show_sword(character: Character, shown: bool) -> void:
	var gear := character.get_node_or_null("Model/ArmR/" + MobaGear.GEAR_NAME) as Node3D
	if gear:
		gear.visible = shown


func _place_dead(person: Dictionary, character: Character, delta: float) -> void:
	person["death_age"] = float(person["death_age"]) + delta
	var age: float = person["death_age"]
	_show_sword(character, false)
	character.anim = "fall"
	match String(person["death"]):
		"sinken":
			var ship: Dictionary = _ships[person["ship"]]
			character.visible = float(ship["sink_age"]) < SINK_TIME
		"schwert":
			# Umkippen, kurz liegen, dann weg (mit einer Staubwolke)
			var fall := clampf(age / 0.35, 0.0, 1.0)
			character.rotation.x = -fall * PI / 2.0
			if character.visible and age >= DEAD_SHOW:
				character.visible = false
				if _camera:
					Look.burst(_effects, character.global_position + Vector3.UP * 0.3, Color(0.85, 0.85, 0.8), 10, 2.0, 0.3, 0.8)
		"wasser":
			# Hechtsprung von der Reling nach außen, dann Platsch
			var from: Vector3 = person["death_from"]
			var out := Vector2(from.x, from.z)
			out = out.normalized() if out.length() > 0.1 else Vector2.RIGHT
			var to := Vector3(from.x + out.x * 3.0, -1.5, from.z + out.y * 1.5)
			var t := clampf(age / (HOP_TIME * 2.0), 0.0, 1.0)
			if int(person["ship"]) < 0:
				character.visible = false
			elif t < 1.0:
				character.visible = true
				character.position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * 1.6
				character.anim = "jump"
			elif character.visible:
				character.visible = false
				if _camera:
					Look.splash(_effects, character.global_position, 1.0)
					Sfx.play_at("platsch", character.global_position, -2.0, 40.0, 0.1)
		_:
			character.visible = false


## Zielanzeige: Ring dort, wo die Kugel ins Wasser ginge, und Punkte entlang der Flugbahn.
func _update_marker() -> void:
	if _marker.is_empty():
		return
	var root: Node3D = _marker["root"]
	var person := _local_person()
	var station: int = person.get("station", -1)
	if person.is_empty() or not person["alive"] or Rules.station_kind(station) != Rules.Kind.CANNON or not _is_open():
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

## Eigene Mannschaft (Index in _crews), -1 als Zuschauer.
func _own_crew() -> int:
	var person: Dictionary = _people.get(local_id(), {})
	return -1 if person.is_empty() else int(person["home"])


## Schiff, auf dem man gerade steht (-1: an Land oder Zuschauer).
func _local_ship() -> int:
	var person: Dictionary = _people.get(local_id(), {})
	return -1 if person.is_empty() else int(person["ship"])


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
			_try_strike()
	elif event.is_action_pressed("aim"):
		_try_shove()
	elif event.is_action_pressed("interact"):
		_try_interact()
	elif event.is_action_pressed("jump"):
		_try_jump()


## {interact}: Station in Reichweite übernehmen bzw. die eigene verlassen.
func _try_interact() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or not _is_open() or _use_cooldown > 0.0:
		return false
	if int(person["station"]) >= 0:
		_use_cooldown = 0.4
		rpc_server(&"_rpc_use", -1)
		return true
	if float(person["climb"]) > 0.0 or _near_station < 0 or int(person["ship"]) < 0:
		return false
	_use_cooldown = 0.4
	rpc_server(&"_rpc_use", _near_station)
	return true


## {jump}: an der Reling aufs nahe Schiff (Entern, zurück), auf eine Insel oder ins Wasser springen;
## am Strand zurück auf ein Schiff.
func _try_jump() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or not _is_open() or _use_cooldown > 0.0 or _jump.is_empty() \
			or int(person["station"]) >= 0:
		return false
	_use_cooldown = 0.4
	if _practice.running:
		_practice_splash()
		return true
	rpc_server(&"_rpc_jump", int(_jump[0]), int(_jump[1]))
	return true


## {primary} frei an Deck oder an Land: Schwerthieb (auch ins Leere, das zeigt der Server allen).
func _try_strike() -> bool:
	var person := _local_person()
	if person.is_empty() or not person["alive"] or not _is_open() or _strike_send > 0.0 \
			or int(person["station"]) >= 0 or float(person["climb"]) > 0.0:
		return false
	_strike_send = Rules.SWORD_COOLDOWN
	rpc_server(&"_rpc_strike")
	return true


## {aim} frei an Deck oder an Land: einen Gegner in Reichweite schubsen.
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
	if person.is_empty() or not person["alive"] or not _is_open() or _fire_cooldown > 0.0:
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
	_strike_send = maxf(0.0, _strike_send - delta)
	var person := _local_person()
	_jump = []
	if person.is_empty() or not person["alive"]:
		_near_station = -1
		if Input.is_action_just_pressed("spectate_next") and not _bot:
			_spectate = _next_afloat(_spectate, 1)
		elif Input.is_action_just_pressed("spectate_prev") and not _bot:
			_spectate = _next_afloat(_spectate, -1)
		var watched := _watched_player(_spectate)
		if watched >= 0:
			show_spectating(watched)
		return
	var ship_index: int = person["ship"]
	var station: int = person["station"]
	var taken: Array = []
	for i in Rules.STATIONS.size():
		if occupant(ship_index, i) >= 0 or _practice.running and Rules.station_kind(i) != Rules.Kind.CANNON:
			taken.append(i)
	_near_station = -1
	if station < 0 and float(person["climb"]) <= 0.0:
		if ship_index >= 0:
			_near_station = Rules.station_near(person["deck"], taken)
		if _is_open():
			_jump = jump_target(local_id())
	if not _is_open():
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


## Wen zeigt das Zuschauen auf diesem Schiff (Name unten)? Jemand Lebendes an Bord, sonst die Mannschaft.
func _watched_player(ship_index: int) -> int:
	if ship_index < 0 or ship_index >= _ships.size():
		return -1
	for id: int in _people:
		if _people[id]["alive"] and int(_people[id]["ship"]) == ship_index:
			return id
	var crew: Array = _crews[ship_owner(ship_index)]["members"]
	return crew[0] if not crew.is_empty() else -1


## Eigene Figur auf dem Deck (bzw. an Land) bewegen (Richtung relativ zur Kamera) und dem Server melden.
func _walk(person: Dictionary, move: Vector2, delta: float) -> void:
	var climbing := float(person["climb"]) > 0.0
	var ship_yaw: float = _shown(person["ship"], 0.0)[1] if int(person["ship"]) >= 0 else 0.0
	var moving := move.length() > 0.1 and not climbing
	if moving:
		if move.length() > 1.0:
			move = move.normalized()
		var fwd := Rules.forward(_cam_yaw)
		var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
		var world := right * move.x + fwd * -move.y
		var local := world.rotated(Vector3.UP, -ship_yaw)
		person["deck"] = _clamp_place(person, (person["deck"] as Vector2) + Vector2(local.x, local.z) * Rules.WALK_SPEED * delta)
		person["facing"] = atan2(-local.x, -local.z)
	person["moving"] = moving
	_walk_send -= delta
	var deck: Vector2 = person["deck"]
	var now := Vector3(deck.x, deck.y, person["facing"])
	if _walk_send <= 0.0 and now != _last_walk and not is_server():
		_walk_send = WALK_INTERVAL
		_last_walk = now
		rpc_server(&"_rpc_walk", _place_of(person), deck.x, deck.y, person["facing"])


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
	var shown: Array = _shown(index, 0.0) if index >= 0 else [_local_point(), 0.0]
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
## Er springt nie ins Wasser. Stehen Gegner auf demselben Deck (oder derselben Insel), lässt er seine
## Station los und kämpft mit dem Schwert; hängt das eigene Schiff an einem fremden, entert ab dem
## zweiten Mann einer Mannschaft.
func _bot_tick(delta: float) -> Array:
	var person := _local_person()
	var ship_index: int = person["ship"]
	var station: int = person["station"]
	var home: int = person["home"]
	_bot_think -= delta
	_bot_commit -= delta
	var foe := _nearest_enemy(local_id(), 1000.0, true)
	if foe >= 0:
		var to_foe := (_people[foe]["deck"] as Vector2).distance_to(person["deck"])
		if station >= 0:
			if _bot_think <= 0.0 and (station != Rules.HELM or to_foe < 8.0):
				_bot_think = BotLevel.reaction(0.3)
				_try_interact()
			return [Vector2.ZERO, _bot_helm() if station == Rules.HELM else Vector2.ZERO]
		if to_foe <= Rules.SWORD_RANGE * 0.85:
			if _bot_think <= 0.0:
				_bot_think = BotLevel.reaction(0.35)
				_try_strike()
			return [Vector2.ZERO, Vector2.ZERO]
		return [_bot_move_to(person, _people[foe]["deck"]), Vector2.ZERO]
	if ship_index < 0:
		# An Land: auf ein nahes Schiff springen (eigene Mannschaft zuerst), nie ins Wasser
		if not _jump.is_empty() and int(_jump[0]) == JUMP_SHIP and _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(0.4)
			_try_jump()
		return [Vector2.ZERO, Vector2.ZERO]
	if ship_owner(ship_index) != home:
		# Fremdes Schiff ohne Gegner an Bord: gehört gleich uns (Erobern); bis dahin nichts tun
		return [Vector2.ZERO, Vector2.ZERO]
	var board := _bot_board_target(person)
	if board >= 0:
		if station >= 0:
			if _bot_think <= 0.0:
				_bot_think = BotLevel.reaction(0.3)
				_try_interact()
			return [Vector2.ZERO, Vector2.ZERO]
		if not _jump.is_empty() and int(_jump[0]) == JUMP_SHIP and int(_jump[1]) == board:
			if _bot_think <= 0.0:
				_bot_think = BotLevel.reaction(0.3)
				_try_jump()
			return [Vector2.ZERO, Vector2.ZERO]
		var other: Dictionary = _ships[board]
		var there := Rules.to_local(_ships[ship_index]["pos"], _ships[ship_index]["yaw"], other["pos"])
		return [_bot_move_to(person, Rules.clamp_deck(Vector2(there.x, there.z))), Vector2.ZERO]
	var want := _bot_station(person)
	var steer := Vector2.ZERO
	var move := Vector2.ZERO
	if station >= 0 and station != want and _bot_think <= 0.0:
		_bot_think = BotLevel.reaction(0.4)
		_try_interact()
	elif station < 0 and want >= 0 and float(person["climb"]) <= 0.0:
		var deck: Vector2 = person["deck"]
		var goal := Rules.station_spot(want)
		if deck.distance_to(goal) < Rules.USE_RANGE * 0.6 and _near_station == want and _bot_think <= 0.0:
			_bot_think = BotLevel.reaction(0.3)
			_try_interact()
		elif deck.distance_to(goal) > 0.2:
			move = _bot_move_to(person, goal)
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			steer = _bot_helm()
		Rules.Kind.CANNON:
			_bot_gunner(station, delta)
		Rules.Kind.MAST:
			_cam_yaw = wrapf(_cam_yaw + delta * 0.6, -PI, PI)
	return [move, steer]


## Laufrichtung (wie Input.get_vector, relativ zur Kamera) zum Deck- bzw. Inselpunkt goal; um den Mast herum.
func _bot_move_to(person: Dictionary, goal: Vector2) -> Vector2:
	var deck: Vector2 = person["deck"]
	var yaw := 0.0
	if int(person["ship"]) >= 0:
		yaw = float(_ships[person["ship"]]["yaw"])
		# Um den Mast herum: erst seitlich, dann weiter
		var crosses := (deck.y - Rules.MAST_Z) * (goal.y - Rules.MAST_Z) < 0.0 and absf(deck.x) < 1.2 and absf(goal.x) < 1.2
		if crosses and absf(deck.y - Rules.MAST_Z) > 0.2:
			goal = Vector2(1.6 if deck.x >= 0.0 else -1.6, Rules.MAST_Z)
	var to := goal - deck
	if to.length() < 0.15:
		return Vector2.ZERO
	var world := Vector3(to.x, 0, to.y).normalized().rotated(Vector3.UP, yaw)
	var fwd := Rules.forward(_cam_yaw)
	var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
	return Vector2(world.dot(right), -world.dot(fwd))


## Soll der Bot ein verhaktes fremdes Schiff entern? Schiffsindex oder -1. Der Erste der Mannschaft an Bord
## (Steuermann) bleibt, ebenso ein Alleinsegler.
func _bot_board_target(person: Dictionary) -> int:
	var ship_index: int = person["ship"]
	var mates := _bot_mates(person)
	if mates.size() < 2 or mates.find(local_id()) == 0:
		return -1
	for key: String in _hooks:
		var pair := _hook_pair(key)
		if not pair.has(ship_index):
			continue
		var other: int = pair[0] if int(pair[1]) == ship_index else pair[1]
		if ship_owner(other) != int(person["home"]) and int(_ships[other]["sunk"]) < 0 and not crews_aboard(other).is_empty():
			return other
	return -1


## Lebende Kameraden auf demselben Schiff (in fester Reihenfolge), samt einem selbst.
func _bot_mates(person: Dictionary) -> Array:
	var ship_index: int = person["ship"]
	return (_crews[person["home"]]["members"] as Array).filter(func(id: int) -> bool:
		return _people.has(id) and _people[id]["alive"] and int(_people[id]["ship"]) == ship_index)


## Welche Station will der Bot? Der Erste steuert, ab vier Mann sitzt der Dritte im Ausguck,
## alle anderen nehmen Kanonen auf der Seite des nächsten Gegners. Allein: am Steuer, bis ein
## Gegner breitseits in Reichweite liegt, dann kurz zur Kanone und wieder zurück.
func _bot_station(person: Dictionary) -> int:
	var ship_index: int = person["ship"]
	var crew := _bot_mates(person)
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


## Schiff, auf das Bots zufahren und schießen: schwimmt, gehört nicht der eigenen Mannschaft, keine eigenen
## Leute an Bord (Enterer), und seine Mannschaft ist noch dabei oder es steht jemand darauf.
func _bot_hostile(i: int) -> bool:
	if int(_ships[i]["sunk"]) >= 0 or ship_owner(i) == _own_crew():
		return false
	var aboard := crews_aboard(i)
	if aboard.has(_own_crew()):
		return false
	return int(_crews[ship_owner(i)]["out"]) < 0 or not aboard.is_empty()


## Nächstes gegnerisches Schiff, das noch schwimmt (und dessen Mannschaft noch dabei ist oder auf dem
## noch jemand steht), oder -1.
func _bot_enemy(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in _ships.size():
		if not _bot_hostile(i):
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
		if i == int(person["ship"]) or not _bot_hostile(i):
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
	var index := _local_ship()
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
	var kit := HudKit.make(self)
	_clock_widget = HudKit.Clock.new("Seeschlacht") # loc
	kit.add(_clock_widget, HudKit.TOP)
	_board = HudKit.Board.new()
	_board.title = "Mannschaften"
	_board.width = 340.0
	kit.add(_board, HudKit.TOP_RIGHT)
	_compass = Compass.Strip.new()
	kit.add(_compass, HudKit.TOP, Vector2(0, 78)) # unter der Uhr
	_hull_bar = HudKit.Bar.new("Rumpf", HudKit.GREEN, &"shield") # loc
	_hull_bar.segments = 10
	kit.add(_hull_bar, HudKit.BOTTOM_LEFT, Vector2(0, -46))
	_reload_ring = HudKit.Ring.new(&"bomb", &"primary")
	kit.add(_reload_ring, HudKit.BOTTOM_RIGHT, Vector2(0, -46))
	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	PartyTheme.make_title(_center_label, 42)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -170)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_role_label = _make_label(18, Color(1, 0.95, 0.8))
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_role_panel = PanelContainer.new()
	_role_panel.add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), PartyTheme.VIOLET, 2, 12, 12.0, 3.0))
	_role_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_role_panel.position = Vector2(16, -56)
	_role_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_role_panel.add_child(_role_label)
	_hud.add_child(_role_panel)
	_load_label = _make_label(22, Color.WHITE)
	PartyTheme.make_title(_load_label, 22, Color.WHITE)
	_load_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_load_label.position = Vector2(-436, -50)
	_load_label.custom_minimum_size = Vector2(420, 0)
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_load_label)
	_hint_label = _make_label(18, Color(0.92, 0.92, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-290, -46)
	_hint_label.custom_minimum_size = Vector2(580, 0)
	_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, HudKit.BELOW_ROUND)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_hud(0.0)


## Ziel und Schiff groß zum Start (auf jedem Rechner selbst, nichts geht übers Netz).
func _start_help() -> void:
	if _help == null:
		return
	var person := _local_person()
	if person.is_empty():
		_help.intro("Die Mannschaften kämpfen, bis nur eine übrig ist. Wer stirbt, ist raus.") # loc
		return
	var crew: Dictionary = _crews[person["home"]]
	var members: Array = crew["members"]
	var team := tr("Deine Mannschaft: %s (du bist allein an Bord)") % _crew_name(person["home"])
	if members.size() > 1:
		team = tr("Deine Mannschaft: %s (%d Mann)") % [_crew_name(person["home"]), members.size()]
	_help.intro(GOAL, team, crew["color"], [ # loc
		"Lauf mit {move} über dein Schiff. An einer leuchtenden Station: {interact} übernimmt sie, nochmal {interact} lässt los. "
				+ "Steuer: {move_forward} / {move_back} Segel, {move_left} / {move_right} Ruder. Mast: Ausguck.",
		"Kanonen: {look} zielen, {primary} Feuer. Sinkt ein Schiff, stirbt jeder an Bord; ein direkter Treffer tötet sofort.",
		tr("An Deck: {primary} Schwert (%d Hiebe = tot), {aim} schubsen. {jump} an der Reling: entern, auf eine Insel, ins Wasser (tot). "
				+ "Ein Schiff ohne Gegner an Bord gehört euch.") % Rules.SWORD_HP,
	])


## Nächster Schritt in den ersten Sekunden, Erklärungen, wenn etwas zum ersten Mal wirkt.
func _update_help(person: Dictionary) -> void:
	if _help == null:
		return
	if _state != State.FIGHT or person.is_empty() or not person["alive"]:
		_help.step("")
		return
	var station: int = person["station"]
	var members: Array = _crews[person["home"]]["members"]
	if Rules.station_kind(station) == Rules.Kind.MAST and float(person["climb"]) >= 1.0:
		_help.explain_once("ausguck", tr("Ausguck: Du siehst weit über den Nebel. Gegner, die du siehst, sieht deine Mannschaft mit Namen und Rumpf."))
	if members.size() == 1 and station < 0 and int(person["ship"]) >= 0:
		_help.explain_once("allein", tr("Du bist allein an Bord: Das Schiff fährt mit gesetztem Segel weiter, während du zu den Kanonen läufst."))
	if station < 0 and _nearest_enemy(local_id(), 1000.0, true) >= 0:
		_help.explain_once("schwert", tr("Gegner an Bord! {primary}: Schwerthieb (%d Treffer = tot), {aim}: schubsen. "
				+ "Steht nur noch eure Mannschaft auf einem Schiff, gehört es euch.") % Rules.SWORD_HP)
	var text := ""
	if _help.elapsed < HELP_STEP_TIME:
		match Rules.station_kind(station):
			Rules.Kind.HELM:
				text = tr("{move_forward} Segel setzen, {move_left} / {move_right} lenken: Bring einen Gegner an die Seite!")
			Rules.Kind.CANNON:
				text = tr("{look} zielen (der Ring zeigt den Einschlag), {primary}: Feuer!")
			Rules.Kind.MAST:
				text = tr("{look}: umschauen. {interact}: wieder herunter.")
			_:
				text = tr("Geh zu einer leuchtenden Station (Steuer hinten, Mast, Kanonen an den Seiten) und drück {interact}.")
	_help.step(text)


func _update_hud(_delta: float) -> void:
	if _clock_widget == null:
		return
	_clock_widget.set_time(_time_left)
	_clock_widget.set_caption(tr("noch %d im Kampf") % _crews_left())
	_update_scores()
	_update_compass()
	var person := _local_person()
	if _practice.running:
		_practice_hud(person)
	else:
		_update_help(person)
	if person.is_empty() or not person["alive"]:
		_role_label.text = ""
		_load_label.text = ""
		_role_panel.hide()
		_hull_bar.hide()
		_reload_ring.hide()
		_hint_label.text = Keybinds.fill(tr("Du bist raus. Du schaust zu ({spectate_prev} / {spectate_next}: Schiff wechseln)") if not person.is_empty()
				else tr("Du schaust zu ({spectate_prev} / {spectate_next}: Schiff wechseln)"))
		return
	_role_panel.show()
	_hull_bar.visible = int(person["ship"]) >= 0
	var crew: Dictionary = _crews[person["home"]]
	var station: int = person["station"]
	_reload_ring.visible = Rules.station_kind(station) == Rules.Kind.CANNON
	var hearts := "♥".repeat(int(person["hp"])) + "♡".repeat(maxi(0, Rules.SWORD_HP - int(person["hp"])))
	if int(person["ship"]) < 0:
		_role_label.text = tr("%s · an Land  %s") % [_crew_name(person["home"]), hearts]
	else:
		var ship: Dictionary = _ships[person["ship"]]
		_hull_bar.set_value(float(ship["hp"]), float(ship["max_hp"]))
		var where: String = tr("an Deck") if station < 0 else ({ Rules.Kind.HELM: tr("am Steuer"), Rules.Kind.MAST: tr("im Ausguck"),
				Rules.Kind.CANNON: tr("an der Kanone") } as Dictionary)[Rules.station_kind(station)]
		if ship_owner(person["ship"]) != int(person["home"]):
			where += " · " + tr("geentert: %s") % _crew_name(ship_owner(person["ship"]))
		_role_label.text = "%s · %s  %s" % [_crew_name(person["home"]), where, hearts]
	_load_label.text = ""
	var hint := ""
	match Rules.station_kind(station):
		Rules.Kind.HELM:
			hint = tr("{move_forward} / {move_back} Segel  ·  {move_left} / {move_right} Ruder  ·  {look} umschauen  ·  {interact}: loslassen")
			_load_label.text = tr("Segel %d %%") % roundi(float(_ships[person["ship"]]["sail"]) * 100.0)
		Rules.Kind.CANNON:
			var wait := float((_ships[person["ship"]]["reload"] as Dictionary).get(station, 0.0))
			_reload_ring.set_cooldown(wait, Rules.RELOAD_TIME)
			_load_label.text = tr("Kanone bereit!") if wait <= 0.0 else tr("Kanone lädt … %.1f s") % wait
			hint = tr("{look} zielen  ·  {primary} Feuer  ·  {interact}: Kanone loslassen")
		Rules.Kind.MAST:
			var seen := 0
			for i in _ships.size():
				if ship_owner(i) != int(person["home"]) and int(_ships[i]["sunk"]) < 0 and _spotted(i):
					seen += 1
			_load_label.text = Loc.n("Gesichtet: %d Schiff", "Gesichtet: %d Schiffe", seen) % seen
			hint = tr("Ausguck: {look} umschauen  ·  {interact}: herunterklettern")
		_:
			hint = tr("{move} laufen  ·  {primary} Schwert")
			if strike_target(local_id()) >= 0:
				hint = tr("{primary}: zuschlagen!  ·  {move} laufen")
			if shove_target(local_id()) >= 0:
				hint += "  ·  " + tr("{aim}: schubsen")
			if not _jump.is_empty():
				hint = "{jump}: %s  ·  " % _jump_action() + hint
			elif int(person["ship"]) >= 0 and _hooked_to(int(person["ship"])):
				hint = tr("Enterhaken! An die Reling zum anderen Schiff, dann {jump}") + "  ·  " + hint
			if _near_station >= 0:
				hint = "{interact}: %s  ·  " % _station_action(_near_station) + hint
	if _state != State.FIGHT: # in der Probe steht der eine nötige Schritt in der Zeile darüber
		hint = ""
	_hint_label.text = Keybinds.fill(hint)


## Kompass: Himmelsrichtungen, das eigene Schiff und nur die Gegner, die man auch sonst sieht (_spotted, wie ihr Schild): Den Nebel
## umgeht er nicht. Wer wieder darin verschwindet, bleibt kurz dort stehen, wo man ihn zuletzt gesehen hat.
func _update_compass() -> void:
	_compass.visible = _state in [State.FIGHT, State.END] and _camera != null
	if not _compass.visible:
		return
	var here := _view_ship()
	var from: Vector3 = _ships[here]["pos"] if here >= 0 else _local_point()
	var marks: Array = []
	var foes := 0
	for i in _ships.size():
		var ship: Dictionary = _ships[i]
		if i == here or int(ship["sunk"]) >= 0:
			_seen.erase(i)
			continue
		var ours := ship_owner(i) == _own_crew()
		if ours or _spotted(i):
			_seen[i] = [ship["pos"], _wave_time]
		elif not _seen.has(i) or _wave_time - float(_seen[i][1]) > Compass.MEMORY:
			_seen.erase(i)
			continue
		foes += int(not ours)
		marks.append(Compass.Strip.mark(from, _seen[i][0], ship["color"], ours, _wave_time - float(_seen[i][1])))
	_compass.show_marks(Compass.Strip.yaw_of(-_camera.global_basis.z), marks, foes == 0)


## Hängt dieses Schiff gerade an einem anderen?
func _hooked_to(ship_index: int) -> bool:
	for key: String in _hooks:
		if _hook_pair(key).has(ship_index):
			return true
	return false


func _update_scores() -> void:
	if _board == null:
		return
	var order: Array = range(_crews.size())
	var values := _values()
	order.sort_custom(func(a: int, b: int) -> bool: return float(values[a]) > float(values[b]))
	var rows: Array = []
	for i: int in order:
		var crew: Dictionary = _crews[i]
		var ships := 0
		for ship: Dictionary in _ships:
			if int(ship["owner"]) == i and int(ship["sunk"]) < 0:
				ships += 1
		var out := int(crew["out"]) >= 0
		var marks: Array = [] # ein Punkt je Lebendem
		if not out:
			for id in alive_in(i):
				marks.append(crew["color"])
		rows.append({ "id": i, "name": _crew_name(i), "color": crew["color"], "own": i == _own_crew(), "out": out, "marks": marks,
				"value": tr("raus") if out else "%d %%" % ceili(_hull_share(i) * 100.0) if ships > 0 else tr("an Land") })
	_board.set_rows(rows)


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
