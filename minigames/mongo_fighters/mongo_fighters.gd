extends Minigame
## Mongo Fighters: Prügelspiel von der Seite (2D-Bewegung in 3D-Arenen), immer 1 gegen 1, im
## K.-o.-Turnier. Alle Kämpfe einer Turnierrunde laufen gleichzeitig in eigenen Arenen; jeder
## Kampf hat ein Zeitlimit (fight_rules.gd), danach gewinnt, wer mehr Leben übrig hat.
## Verlierer sitzen auf der Bank, schauen zu und tippen je Runde, wer gewinnt (bench_tips.gd); bei ungerader
## Zahl gibt es ein Freilos.
##
## Ablauf: Heldenauswahl -> (Übungskampf) -> [Ansage -> Kampf -> Ergebnis] je Turnierrunde -> Schlussbild (finale.gd).
##
## Team-Modus der Partie (team_match_variant): Staffelkampf statt Turnier (team_relay.gd). Von jedem Team steht einer in der Arena,
## die anderen lösen ihn reihum ab, nach einem K.o. oder wenn seine Zeit um ist. Der Kampf läuft bis zum Zeitlimit, es zählt, wie viel
## Leben ein Team den Gegnern abnimmt. In _fights stehen als "a" und "b" immer die, die gerade kämpfen (_on_relief tauscht sie aus).
##
## Übungskampf (minigames/shared/practice.gd), nur wenn jemand Mongo Fighters noch nicht kennt: Jeder probiert allein an
## einem Sandsack (training.gd) seinen Helden aus. Rechnet nur der eigene Rechner, der Server erfährt nichts davon.
##
## Netz (wie die anderen Kampfspiele): Jeder rechnet seinen eigenen Kämpfer selbst
## (fighter_sim.gd) und schickt den Zustand an den Server, der alle bündelt und weiterschickt.
## Fremde Kämpfer zeigen Clients mit Vorhersage (RemoteMotion, Standard Hybrid); der Server, auch
## im Host-Modus, spielt sie mit dem bisherigen Puffer ab (StateBuffer), weil er dort Treffer
## prüft. Angriffe meldet der Client mit Ort und Tempo beim Ausholen; der Server prüft sie
## (Abklingzeit, Benommenheit, Ort), rechnet die Trefferbox selbst und entscheidet über Treffer,
## Lebenspunkte, Rückstoß und Sieg. Den Rückstoß führt der Getroffene dann bei sich aus.

const CmdLine := preload("res://core/cmdline.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const SendClock := preload("res://core/send_clock.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const FighterView := preload("res://minigames/mongo_fighters/fighter_view.gd")
const FighterHud := preload("res://minigames/mongo_fighters/fighter_hud.gd")
const FighterBot := preload("res://minigames/mongo_fighters/fighter_bot.gd")
const FightRules := preload("res://minigames/mongo_fighters/fight_rules.gd")
const HeroRegistry := preload("res://minigames/mongo_fighters/hero_registry.gd")
const Arena := preload("res://minigames/mongo_fighters/arena.gd")
const FighterFx := preload("res://minigames/mongo_fighters/fighter_fx.gd")
const BenchTips := preload("res://minigames/mongo_fighters/bench_tips.gd")
const BenchNames := preload("res://minigames/mongo_fighters/bench_names.gd")
const TeamRelay := preload("res://minigames/mongo_fighters/team_relay.gd")
const Teams := preload("res://core/teams.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Training := preload("res://minigames/mongo_fighters/training.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")

const GAME_ID := "mongo_fighters"
const SELECT_TIME := 12.0
const INTRO_TIME := 3.0
const RESULT_TIME := 4.0
## Nach dem letzten Kampf kürzer, denn danach kommt noch das Schlussbild
const LAST_RESULT_TIME := 2.5
const FINALE_TIME := 4.0
## So lange steht „SIEG!“ bzw. „K.O.“ mindestens da, bevor „Runde vorbei“ kommt
const VERDICT_TIME := 2.0
## Startabstand von der Mitte
const START_X := 3.0
## Übungskampf: höchstens so lange, und wo der eigene Kämpfer dabei anfängt
const PRACTICE_TIME := 22.0
const PRACTICE_X := -1.0
const SEND_INTERVAL := 1.0 / 30.0
## So weit darf der gemeldete Ort eines Angriffs vom zuletzt gemeldeten Zustand abweichen (m).
const MAX_CLAIM_ERROR := 1.5
## So viel früher nimmt der Server nach Benommenheit oder Abklingzeit wieder Angriffe an (Paketlaufzeit).
const TOLERANCE := 0.12
const MenuPad := preload("res://ui/menu_pad.gd")
const JOY_DEADZONE := 0.35
## So lange bleibt die Kamera nach einem K.o. nah am Verlierer, bevor sie zum Sieger schwenkt
const KO_LOOK := 1.3
const TEAM_LIFT := 0.4 # Staffelkampf: Kamera höher, damit die Tribüne unter der Uhr und den Schildern zu sehen ist
const WATCH_LIFT := 0.85 # Turnier: dasselbe für Ausgeschiedene; wer selbst kämpft, nimmt TEAM_LIFT, sobald hinter ihm jemand sitzt
const MOVE_KEYS: Array[String] = ["light", "heavy", "special"]

## Wodurch ein Kampf endet. Ist nur jemand gegangen, verfallen die Tipps darauf.
enum Verdict { KO, TIME, LEFT }
enum Phase { WAIT, SELECT, INTRO, FIGHT, RESULT, DONE, PRACTICE }

var _phase := Phase.WAIT
## Spieler-ID -> Kennung des Helden (auf allen Rechnern gleich, der Server verteilt sie)
var _heroes: Dictionary = {}
var _locked: Dictionary = {}
var _views: Dictionary = {} # Spieler-ID -> FighterView
var _arenas: Array[Node3D] = []
## Kämpfe der laufenden Turnierrunde, Index = Arena:
## { "a", "b", "hp": {id: Leben}, "max": {id: Leben}, "dealt": {id: Schaden}, "last": id, "over", "winner",
## "ko": durch K.o. entschieden, "age": Sekunden seit der Entscheidung (nur Anzeige) }
## Im Staffelkampf dazu, je Seite: "teams": Team, "points": abgenommene Leben, "shift": Sekunden bis zur Ablösung, "down": so lange
## liegt der Kämpfer noch, "queue": wer danach kommt
var _fights: Array = []
var _bye := -1
var _round_no := 0
var _round_title := ""
var _fight_time := 0.0
var _fight_left := 0.0
var _arena_of: Dictionary = {} # Spieler-ID -> Arena der laufenden Runde (-1 = Bank)
var _out: Array[int] = [] # ausgeschieden
var _seats: Dictionary = {} # Spieler-ID -> Platz auf der Bank (Weltkoordinaten)
var _shift := 0.0 # Staffelkampf: längster Einsatz (s), alle Rechner
var _team_wins: Array = [] # Staffelkampf: Siege je Team, alle Rechner
var _champion := -1 # Turniersieger (nach dem Ende, alle Rechner)
var _finale: Finale
var _tips_left := 0.0 # so lange nimmt die Bank noch Tipps an (alle Rechner)
var _my_picks: Dictionary = {} # Kampf -> getippter Sieger, vom Server bestätigt
var _my_tips := [0, 0] # richtig, entschieden (nur eigene Anzeige)
var _bot_tip_at := -1.0

# Eigener Kämpfer
var _sim: FighterSim
var _send_timer := 0.0
var _send_clock := SendClock.new() # Zeitstempel der eigenen Zustände
var _joy_prev: Dictionary = {}
var _is_bot := false
var _bot: FighterBot
var _bot_pick_at := -1.0
var _select_index := 0

# Übungskampf (nur, solange er läuft)
var _practice: Practice
var _training: Training
var _steps: Training.Steps

# Fremde Kämpfer
## Spieler-ID -> StateBuffer (Server) bzw. RemoteMotion (Clients), Positionen in Weltkoordinaten
var _remote: Dictionary = {}
var _sync_debug: RemoteMotionDebug # Messwerte und Geister (Menü „Netz-Sync“), nur Clients
var _anim: Dictionary = {} # Spieler-ID -> [serial, Angriff, Zeit seit Beginn]
var _remote_flags: Dictionary = {}

# Geschosse (alle Rechner zeigen sie, der Server prüft Treffer)
var _shots: Dictionary = {} # Nummer -> { "arena", "owner", "pos": Vector2, "dir", "move", "hero", "flown", "node" }
var _shot_seq := 0

# Anzeige
var _camera: Camera3D
var _hud: FighterHud
var _fx: FighterFx # nur auf Rechnern mit Bild
var _verdict_left := 0.0 # so lange bleibt das Urteil des eigenen (gezeigten) Kampfs noch stehen
var _round_over_text := "" # wartet, bis das Urteil lang genug stand
var _watch := 0 # gezeigte Arena (Zuschauer)
var _cam_pos := Vector3.ZERO
var _cam_target := Vector3.ZERO
var _shake := 0.0
var _select_shown := []
var _bench_names := BenchNames.new()
var _on_benches := 0 # so viele sitzen im Turnier auf den Bänken, der Reihe nach verteilt (der erste in Arena 1)

# Nur Server
var _alive: Array[int] = []
var _next: Array[int] = []
var _byes: Dictionary = {}
var _score: Dictionary = {}
var _tips := BenchTips.new()
var _relay: TeamRelay # nur im Team-Modus
var _timer := 0.0
var _moves: Dictionary = {} # Spieler-ID -> laufender Angriff (siehe _server_attack)
var _stun_until: Dictionary = {}
var _combo: Dictionary = {} # Spieler-ID -> Kombo-Zustand (FightRules.combo_hit)
var _ready_at: Dictionary = {} # Spieler-ID -> { Angriff: Zeit }
var _latest: Dictionary = {} # Spieler-ID -> [Zeit, Position, Tempo, flags]
var _pending: Dictionary = {}
var _broadcast_timer := 0.0
var _rng := RandomNumberGenerator.new()

## Zählt Ereignisse für die Netztests (tools/mongo_fighters_netz_test.gd)
var event_counts := { "treffer": 0, "geblockt": 0, "ko": 0, "zeit": 0, "geschoss": 0, "tipp": 0 }


func setup(p_players: Array[int], _p_teams: Array) -> void:
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_rng.randomize()
	var ids := HeroRegistry.ids()
	var arena_count := maxi(1, ceili(p_players.size() / 2.0))
	for i in arena_count:
		var arena := Arena.new()
		add_child(arena)
		arena.build(i)
		_arenas.append(arena)
	for i in p_players.size():
		var id := p_players[i]
		_heroes[id] = ids[i % ids.size()]
		_locked[id] = false
		_score[id] = 0
		var view := FighterView.new()
		add_child(view)
		view.setup(id, _hero_of(id))
		_views[id] = view
		# Heldenauswahl: je zwei in einer Arena
		var side := i % 2
		view.show_at(Arena.origin_of(i / 2), Vector2(-START_X if side == 0 else START_X, 0.0), 1 if side == 0 else -1,
				FighterSim.FLAG_GROUND)
		_arena_of[id] = i / 2
	if is_participant():
		_sim = FighterSim.new(_hero_of(local_id()))
		var index := p_players.find(local_id())
		_sim.reset(-START_X if index % 2 == 0 else START_X, 1 if index % 2 == 0 else -1)
		_select_index = maxi(0, ids.find(_heroes[local_id()]))
		if _is_bot:
			_bot = FighterBot.new()
	_watch = int(_arena_of.get(local_id(), 0))
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D:
		var view: FighterView = _views.get(id)
		return view.character if view and view.visible else null
	PadPlay.make(self, false) # liest ihn selbst (_joy_state), hier nur die Namen für die Hinweise
	_practice = Practice.make(self, GAME_ID)
	_practice.began.connect(_on_practice_began)
	_practice.ended.connect(_on_practice_ended)
	if NetworkManager.is_dedicated_server():
		return
	_fx = FighterFx.new()
	add_child(_fx)
	_fx.setup(self, _views.values())
	for view: FighterView in _views.values():
		view.landed.connect(_on_landed.bind(view))
	if not is_server():
		_sync_debug = RemoteMotionDebug.new(GAME_ID, self)
		add_child(_sync_debug)
	_camera = Camera3D.new()
	_camera.fov = 42.0
	_camera.far = 300.0
	add_child(_camera)
	_camera.make_current()
	_hud = FighterHud.new()
	add_child(_hud)
	_hud.build_cards(HeroRegistry.all())
	_hud.hero_clicked.connect(_on_card_clicked)
	_hud.tips.picked.connect(_tip)
	_hud.set_round("Mongo Fighters")
	_hud.message("Mongo Fighters", "Gleich geht es los …", 0.0)
	_snap_camera()


func start() -> void:
	_phase = Phase.SELECT
	if _hud:
		_hud.message("")
		_refresh_select(true)
	if _is_bot and is_participant():
		_bot_pick_at = randf_range(1.0, 3.0)
	if not is_server():
		return
	_alive.assign(players)
	if is_team_mode():
		_relay = TeamRelay.new(teams, _rng)
	_timer = SELECT_TIME


func on_player_left(id: int) -> void:
	if not is_server():
		return
	if _relay:
		rpc_clients(&"_rpc_player_left", id)
		_on_player_left(id)
		_team_left(id)
		if _phase == Phase.SELECT and _all_locked():
			_timer = minf(_timer, 0.5)
		return
	_alive.erase(id)
	_next.erase(id)
	var index := _fight_index_of(id)
	if index >= 0 and not _fights[index]["over"] and _phase in [Phase.INTRO, Phase.FIGHT]:
		var fight: Dictionary = _fights[index]
		var other: int = fight["b"] if fight["a"] == id else fight["a"]
		_end_fight(index, other, id, Loc.msg("%s ist weg.", [get_player_name(id)]), Verdict.LEFT)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _phase == Phase.SELECT and _all_locked():
		_timer = minf(_timer, 0.5)


func force_finish() -> void:
	_practice.stop(false)
	if not _finale.finish_now():
		_finish_tournament(true)


# --- Ablauf (Server) ---------------------------------------------------------------

func _process(delta: float) -> void:
	if is_server():
		_server_process(delta)
	if _phase == Phase.FIGHT:
		_fight_left = maxf(0.0, _fight_left - delta)
	if _is_bot and _bot_pick_at > 0.0 and _phase == Phase.SELECT:
		_bot_pick_at -= delta
		if _bot_pick_at <= 0.0:
			_pick(randi() % HeroRegistry.all().size(), true)
	_update_tips(delta)
	for fight: Dictionary in _fights:
		if fight["over"]:
			fight["age"] += delta
		elif fight.has("teams") and _phase == Phase.FIGHT and not is_server(): # der Server zählt in _team_process
			for side in 2:
				fight["shift"][side] = maxf(0.0, fight["shift"][side] - delta)
	_update_remote_views(delta)
	_update_local_view()
	_update_shots_visual(delta)
	_verdict_left -= delta
	if _round_over_text != "" and _verdict_left <= 0.0:
		_hud.message("Runde vorbei", _round_over_text, RESULT_TIME - VERDICT_TIME - 0.3, true)
		_round_over_text = ""
	if _camera:
		_local_input_menu()
		_update_camera(delta)
		_update_hud()


func _server_process(delta: float) -> void:
	if _phase == Phase.DONE or _phase == Phase.WAIT:
		return
	_timer -= delta
	match _phase:
		Phase.SELECT:
			if _timer > 0.0 and not _all_locked():
				pass
			elif _practice.wanted():
				_practice.begin(PRACTICE_TIME, true)
			else:
				_begin_round()
		Phase.INTRO:
			if _timer <= 0.0:
				_phase = Phase.FIGHT
				_timer = _fight_time
				_on_go(_fight_time)
				rpc_clients(&"_rpc_go", _fight_time)
		Phase.FIGHT:
			if _relay:
				_team_process(delta)
			if _timer <= 0.0:
				_time_up()
		Phase.RESULT:
			if _timer <= 0.0:
				if _relay:
					_begin_team_round()
				elif _next.size() <= 1:
					_finish_tournament()
				else:
					_alive.assign(_next)
					_begin_round()


func _all_locked() -> bool:
	return players.all(func(id: int) -> bool:
		return not NetworkManager.players.has(id) or _locked.get(id, false))


func _begin_round() -> void:
	if _relay:
		_begin_team_round()
		return
	_alive.assign(_alive.filter(func(id: int) -> bool: return NetworkManager.players.has(id)))
	if _alive.size() <= 1:
		_next.assign(_alive)
		_finish_tournament()
		return
	_round_no += 1
	var pairing := FightRules.pair_up(_alive, _byes, _rng)
	var bye: int = pairing["bye"]
	if bye >= 0:
		_byes[bye] = int(_byes.get(bye, 0)) + 1
		_score[bye] = _round_no
	_next.clear()
	_tips.new_round()
	if bye >= 0:
		_next.append(bye)
	_clear_moves()
	var data := {
		"round": _round_no,
		"title": FightRules.round_name(_alive.size(), _round_no),
		"time": FightRules.fight_time(_alive.size(), players.size()),
		"fights": pairing["pairs"],
		"bye": bye,
		"heroes": _heroes,
		"out": _out,
	}
	_phase = Phase.INTRO
	_timer = INTRO_TIME
	_on_round(data)
	rpc_clients(&"_rpc_round", data)


func _clear_moves() -> void:
	_moves.clear()
	_stun_until.clear()
	_combo.clear()
	_ready_at.clear()
	_latest.clear()
	_pending.clear()


# --- Staffelkampf (Server) -----------------------------------------------------------

func _is_here(id: int) -> bool:
	return NetworkManager.players.has(id)


## Nächster Durchgang mit mindestens einem Kampf, an dem noch beide Teams jemanden haben; sonst Schluss.
func _begin_team_round() -> void:
	var plan := TeamRelay.rounds(teams.size())
	var sizes := teams.map(func(team: Array) -> int: return team.size())
	var pairs: Array = []
	while pairs.is_empty() and _round_no < plan.size():
		_round_no += 1
		for pair: Array in plan[_round_no - 1]:
			if pair.all(func(team: int) -> bool: return teams[team].any(_is_here)):
				pairs.append(pair)
	if pairs.is_empty():
		_finish_teams()
		return
	_clear_moves()
	_shift = TeamRelay.shift_time(sizes)
	var fighters: Array = []
	var queues: Array = []
	for pair: Array in pairs:
		var ids := pair.map(func(team: int) -> int: return _relay.enter(team, -1, _is_here))
		fighters.append(ids)
		queues.append([_relay.upcoming(pair[0], ids[0], _is_here), _relay.upcoming(pair[1], ids[1], _is_here)])
	var data := { "round": _round_no, "title": Loc.msg("Staffelkampf") if plan.size() == 1 else Loc.msg("Durchgang %d von %d", [_round_no, plan.size()]),
			"time": TeamRelay.fight_time(sizes), "fights": fighters, "bye": -1, "heroes": _heroes, "out": [],
			"teams": pairs, "queues": queues, "shift": _shift, "wins": _relay.wins }
	_phase = Phase.INTRO
	_timer = INTRO_TIME
	_on_round(data)
	rpc_clients(&"_rpc_round", data)


## Einsatzzeiten und Liegezeiten; danach kommt der Nächste.
func _team_process(delta: float) -> void:
	for index in _fights.size():
		var fight: Dictionary = _fights[index]
		for side in 2:
			if fight["over"]:
				break
			if fight["down"][side] > 0.0:
				fight["down"][side] -= delta
				if fight["down"][side] <= 0.0:
					_relieve(index, side)
				continue
			fight["shift"][side] = maxf(0.0, fight["shift"][side] - delta)
			if fight["shift"][side] <= 0.0 and _timer > TeamRelay.LAST_CALL and not fight["queue"][side].is_empty():
				_relieve(index, side)


## Der Nächste aus dem Team löst den Kämpfer dieser Seite ab (ist er allein, macht er mit vollem Leben weiter).
func _relieve(index: int, side: int) -> void:
	var fight: Dictionary = _fights[index]
	var old: int = fight["b"] if side else fight["a"]
	var team: int = fight["teams"][side]
	var id := _relay.enter(team, old, _is_here)
	if id < 0:
		_end_team_fight(index, 1 - side, Loc.msg("%s ist weg.", [group_label(team)]), Verdict.LEFT)
		return
	for who: int in [old, id]:
		for memory: Dictionary in [_moves, _stun_until, _combo, _ready_at, _latest, _pending]:
			memory.erase(who)
	# Auf der Seite, auf der auch der Lebensbalken steht; nur wenn der Gegner dort steht, gegenüber
	var other: Vector2 = _server_view(fight["a"] if side else fight["b"])[0]
	var x := 5.5 if side else -5.5
	if absf(other.x - x) < TeamRelay.ENTRY_GAP:
		x = -x
	_combo[id] = { "guard_until": _now() + TeamRelay.GUARD_TIME }
	var queue := _relay.upcoming(team, id, _is_here)
	_on_relief(index, side, id, x, queue)
	rpc_clients(&"_rpc_relief", index, side, id, x, queue)


func _team_ko(index: int, side: int) -> void:
	var id: int = _fights[index]["b"] if side else _fights[index]["a"]
	_stun_until[id] = _now() + TeamRelay.DOWN_TIME + 1.0
	if _moves.has(id): # nur abbrechen: _server_physics geht die Liste gerade durch
		_moves[id]["canceled"] = true
	NetworkManager.log_info("Mongo Fighters: %s geht K.o." % get_player_name(id))
	_on_team_ko(index, side)
	rpc_clients(&"_rpc_team_ko", index, side)


func _team_left(id: int) -> void:
	for index in _fights.size():
		var fight: Dictionary = _fights[index]
		if fight["over"] or _phase not in [Phase.INTRO, Phase.FIGHT]:
			continue
		for side in 2:
			if (fight["b"] if side else fight["a"]) == id:
				_relieve(index, side)
			elif fight["queue"][side].has(id):
				var queue := _relay.upcoming(fight["teams"][side], fight["b"] if side else fight["a"], _is_here)
				_on_queue(index, side, queue)
				rpc_clients(&"_rpc_queue", index, side, queue)


func _end_team_fight(index: int, side: int, reason: Variant, verdict := Verdict.TIME) -> void:
	var fight: Dictionary = _fights[index]
	if fight["over"]:
		return
	_relay.settle(fight["teams"], fight["points"], side)
	NetworkManager.log_info("Mongo Fighters: %s %d : %d %s" % [Loc.german(group_label(fight["teams"][0])), TeamRelay.shown(fight["points"][0]),
			TeamRelay.shown(fight["points"][1]), Loc.german(group_label(fight["teams"][1]))])
	_on_team_fight_over(index, side, reason, verdict, _relay.wins)
	rpc_clients(&"_rpc_team_fight_over", index, side, reason, verdict, _relay.wins)
	if _fights.all(func(f: Dictionary) -> bool: return f["over"]):
		_phase = Phase.RESULT
		_timer = RESULT_TIME if _round_no < TeamRelay.rounds(teams.size()).size() else LAST_RESULT_TIME
		_on_round_over({})
		rpc_clients(&"_rpc_round_over", {})


## Alle Durchgänge vorbei: erst Siege, dann der Punkteabstand.
func _finish_teams(at_once := false) -> void:
	if _phase == Phase.DONE:
		return
	_phase = Phase.DONE
	for fight: Dictionary in _fights: # vorzeitig beendet: was bis jetzt steht, zählt
		if not fight["over"]:
			_relay.settle(fight["teams"], fight["points"], _leading_side(fight))
	var ratings := _relay.ratings(_is_here)
	var ranking := make_team_ranking(ratings.map(func(value: float) -> int: # Platz statt Zahl, sonst verschwimmen kleine Abstände
		return ratings.filter(func(other: float) -> bool: return other < value).size()))
	var winners: Array = ranking[0].filter(_is_here)
	var best: int = get_team_of(winners[0]) if not winners.is_empty() else -1
	var note := {}
	if teams.size() == 2 and not _fights.is_empty():
		var points: Array = _fights[0]["points"].map(TeamRelay.shown)
		note = Loc.msg("%d : %d Punkte", [points.max(), points.min()])
	elif best >= 0:
		note = Loc.msg_n("%s Sieg", "%s Siege", ceili(_relay.wins[best]), [_wins_text(_relay.wins[best])])
	_on_teams_over(winners)
	rpc_clients(&"_rpc_teams_over", winners)
	if at_once or winners.is_empty():
		finish(ranking)
	else:
		_finale.play(ranking, note, FINALE_TIME)


## Seite mit mehr abgenommenem Leben, -1 = gleich.
static func _leading_side(fight: Dictionary) -> int:
	var points: Array = fight["points"].map(TeamRelay.shown)
	return -1 if points[0] == points[1] else (0 if points[0] > points[1] else 1)


static func _wins_text(wins: float) -> String:
	return str(floori(wins)) + ("½" if fmod(wins, 1.0) > 0.1 else "") if wins >= 1.0 or wins == 0.0 else "½"


func _time_up() -> void:
	for i in _fights.size():
		var fight: Dictionary = _fights[i]
		if fight["over"]:
			continue
		if _relay:
			_end_team_fight(i, _leading_side(fight), Loc.msg("Zeit um!"))
			continue
		var a: int = fight["a"]
		var b: int = fight["b"]
		var result := FightRules.timeout_winner(
				{ "id": a, "hp": fight["hp"][a], "max_hp": fight["max"][a], "dealt": fight["dealt"][a] },
				{ "id": b, "hp": fight["hp"][b], "max_hp": fight["max"][b], "dealt": fight["dealt"][b] },
				fight["last"], _rng.randf() < 0.5)
		var winner: int = result[0]
		_end_fight(i, winner, b if winner == a else a, Loc.msg("Zeit! %s", [result[1]]), Verdict.TIME)


func _end_fight(index: int, winner: int, loser: int, reason: Variant, verdict := Verdict.KO) -> void:
	var fight: Dictionary = _fights[index]
	if fight["over"]:
		return
	_score[winner] = _round_no
	_score[loser] = _round_no - 1
	if NetworkManager.players.has(winner):
		_next.append(winner)
	NetworkManager.log_info("Mongo Fighters: %s besiegt %s (%s, Leben %d:%d)" % [get_player_name(winner), get_player_name(loser),
			Loc.german(reason), ceili(float(fight["hp"].get(winner, 0.0))), ceili(float(fight["hp"].get(loser, 0.0)))])
	if verdict == Verdict.LEFT:
		_tips.drop(index)
	else:
		_tips.settle(index, winner)
	_on_fight_over(index, winner, loser, reason, verdict)
	rpc_clients(&"_rpc_fight_over", index, winner, loser, reason, verdict)
	if _fights.all(func(f: Dictionary) -> bool: return f["over"]):
		_phase = Phase.RESULT
		_timer = RESULT_TIME if _next.size() > 1 else LAST_RESULT_TIME
		var names: Array = _next.map(get_player_name)
		var text := Loc.msg("Weiter: %s", [Loc.list(names)]) if _next.size() > 1 else {}
		_on_round_over(text)
		rpc_clients(&"_rpc_round_over", text)


## Turnier zu Ende: Schlussbild mit dem Sieger, danach die Ergebnistafel (at_once = ohne Bild).
func _finish_tournament(at_once := false) -> void:
	if _phase == Phase.DONE or not is_server():
		return
	if _relay:
		_finish_teams(at_once)
		return
	_phase = Phase.DONE
	var champion := _next[0] if _next.size() == 1 else -1
	if champion >= 0:
		_score[champion] = 1000
	_on_game_over(champion)
	rpc_clients(&"_rpc_game_over", champion)
	var ranking := make_ranking(_score)
	var here: Array = players.filter(func(id: int) -> bool: return NetworkManager.players.has(id))
	var best := _tips.best_line(here, get_player_name)
	if not best.is_empty():
		NetworkManager.log_info("Mongo Fighters: " + Loc.german(best))
	if at_once or champion < 0:
		finish(ranking)
	else:
		_finale.play(ranking, best, FINALE_TIME)


# --- Angriffe und Treffer (Server) ---------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_attack(key: String, p0: Vector2, v0: Vector2, face: int, crouched: bool) -> void:
	if is_server():
		_server_attack(get_sender_id(), key, p0, v0, face, crouched)


func _server_attack(id: int, key: String, p0: Vector2, v0: Vector2, face: int, crouched: bool) -> void:
	if _phase != Phase.FIGHT or not MOVE_KEYS.has(key) or not p0.is_finite() or not v0.is_finite():
		return
	var index := _fight_index_of(id)
	if index < 0 or _fights[index]["over"]:
		return
	var hero := _hero_of(id)
	var move := hero.move(key)
	var now := _now()
	if float(_stun_until.get(id, 0.0)) > now + TOLERANCE:
		return
	var current: Dictionary = _moves.get(id, {})
	if not current.is_empty() and not current["canceled"] and now - float(current["t0"]) < (current["move"] as FighterMove).total() - TOLERANCE:
		return
	var ready: Dictionary = _ready_at.get(id, {})
	if float(ready.get(key, 0.0)) > now + TOLERANCE:
		return
	# Ort prüfen: nicht weit weg vom zuletzt gemeldeten Zustand
	if _latest.has(id):
		var known: Vector2 = _latest[id][1]
		if p0.distance_to(known) > MAX_CLAIM_ERROR:
			p0 = known
			v0 = _latest[id][2]
	elif id != local_id():
		p0 = _server_view(id)[0]
		v0 = Vector2.ZERO
	if not move.air_ok and p0.y > 0.05:
		return
	var limit := FighterSim.HALF_WIDTH
	p0 = Vector2(clampf(p0.x, -limit, limit), clampf(p0.y, 0.0, 12.0))
	v0 = v0.limit_length(20.0)
	ready[key] = now + maxf(move.cooldown, move.total())
	_ready_at[id] = ready
	# Wer ausgebrochen ist und selbst angreift, ist nicht mehr unverwundbar
	if _combo.has(id):
		_combo[id].erase("guard_until")
	_moves[id] = { "key": key, "move": move, "hero": hero, "t0": now, "p0": p0, "v0": v0,
			"face": 1 if face >= 0 else -1, "crouched": crouched, "hit": false, "canceled": false, "spawned": false }


func _physics_process(delta: float) -> void:
	_local_physics(delta)
	if is_server():
		_server_physics(delta)


func _server_physics(delta: float) -> void:
	var now := _now()
	if _phase == Phase.FIGHT:
		for id: int in _moves.keys():
			var m: Dictionary = _moves[id]
			var move: FighterMove = m["move"]
			var t := now - float(m["t0"])
			if t > move.total():
				_moves.erase(id)
				continue
			if m["canceled"] or m["hit"]:
				continue
			var index := _fight_index_of(id)
			if index < 0 or _fights[index]["over"]:
				continue
			var hero: FighterHero = m["hero"]
			var origin := FighterSim.move_origin(move, m["p0"], m["v0"], m["face"], t, FighterSim.BODY_HALF * hero.body_scale.x)
			if move.kind == FighterMove.Kind.PROJECTILE:
				if t >= move.startup:
					m["hit"] = true # Geschoss ist unterwegs, der Angriff selbst trifft nicht mehr
					_server_spawn_shot(index, id, origin, m["face"], m["key"])
				continue
			if move.kind == FighterMove.Kind.SHOCKWAVE and not m["spawned"] and t >= move.startup:
				m["spawned"] = true
				_on_effect("welle", index, origin, hero.id)
				rpc_clients(&"_rpc_effect", "welle", index, origin, hero.id)
			if not move.is_active_at(t):
				continue
			var box := FighterSim.hitbox(hero, move, origin, m["face"], m["crouched"])
			var defender := _opponent_of(id)
			var view := _server_view(defender)
			var hurt := FighterSim.hurtbox(_hero_of(defender), view[0], view[1] & FighterSim.FLAG_CROUCH != 0)
			if box.intersects(hurt) and view[1] & FighterSim.FLAG_KO == 0 and not _is_guarded(defender):
				m["hit"] = true
				_server_hit(id, defender, move, origin, box.intersection(hurt).get_center())
		# Geschosse
		for number: int in _shots.keys():
			var shot: Dictionary = _shots[number]
			var move: FighterMove = shot["move"]
			var defender := _opponent_of(shot["owner"])
			if defender < 0 or _fights[shot["arena"]]["over"]:
				_server_end_shot(number)
				continue
			var view := _server_view(defender)
			var hurt := FighterSim.hurtbox(_hero_of(defender), view[0], view[1] & FighterSim.FLAG_CROUCH != 0)
			var half := move.projectile_size / 2.0
			var box := Rect2(shot["pos"] - Vector2(half, half), Vector2(half, half) * 2.0)
			if box.intersects(hurt) and view[1] & FighterSim.FLAG_KO == 0 and not _is_guarded(defender):
				_server_end_shot(number)
				_server_hit(shot["owner"], defender, move, shot["pos"] - Vector2(shot["dir"], 0.0), box.get_center())
			elif float(shot["flown"]) >= move.projectile_range or absf(float(shot["pos"].x)) > FighterSim.HALF_WIDTH + 0.5:
				_server_end_shot(number)
	# Zustände gebündelt verteilen
	_broadcast_timer -= delta
	if _broadcast_timer <= 0.0:
		_broadcast_timer = SEND_INTERVAL
		if not _pending.is_empty():
			rpc_clients(&"_rpc_states", _pending)
			_pending = {}


func _server_hit(attacker: int, defender: int, move: FighterMove, from: Vector2, at: Vector2) -> void:
	var index := _fight_index_of(attacker)
	if index < 0 or _fights[index]["over"] or _fight_index_of(defender) != index:
		return
	var fight: Dictionary = _fights[index]
	var view := _server_view(defender)
	var pos: Vector2 = view[0]
	var flags: int = view[1]
	var dir := 1 if pos.x >= from.x else -1
	# Geblockt nur, wenn der Verteidiger zum Angreifer schaut
	var faces_attacker := (flags & FighterSim.FLAG_RIGHT != 0) == (dir < 0)
	# Wer laut Server gerade selbst angreift, blockt nicht (egal, was sein Zustand behauptet)
	var attacking := false
	if _moves.has(defender) and not _moves[defender]["canceled"]:
		attacking = _now() - float(_moves[defender]["t0"]) < (_moves[defender]["move"] as FighterMove).total()
	var blocked := flags & FighterSim.FLAG_BLOCK != 0 and faces_attacker and not attacking
	var damage := move.damage * (move.chip if blocked else 1.0)
	var hp := maxf(0.0, float(fight["hp"][defender]) - damage)
	if _relay: # nur, was er noch an Leben hatte
		fight["points"][0 if attacker == fight["a"] else 1] += (float(fight["hp"][defender]) - hp) / float(fight["max"][defender])
	fight["hp"][defender] = hp
	fight["dealt"][attacker] = float(fight["dealt"][attacker]) + damage
	fight["last"] = attacker
	# Kombo-Grenze: nach FightRules.COMBO_MAX Treffern in Folge bricht der Getroffene aus
	var combo := FightRules.combo_hit(_combo.get_or_add(defender, {}), _now(), move.hitstun * (0.6 if blocked else 1.0), blocked)
	var stun: float = combo["stun"]
	var knockback := Vector2(dir * move.knockback.x * (0.5 if blocked else 1.0), 0.0 if blocked else move.knockback.y)
	if combo["break"]:
		knockback.x = dir * maxf(absf(knockback.x), FightRules.BREAK_PUSH)
	_stun_until[defender] = _now() + stun
	if not blocked and _moves.has(defender):
		_moves[defender]["canceled"] = true
	var data := { "arena": index, "a": attacker, "v": defender, "d": damage, "hp": hp, "kb": knockback,
			"s": stun, "b": blocked, "at": at, "heavy": move.damage >= 12.0, "brk": combo["break"], "n": combo["combo"] }
	if _relay:
		data["points"] = fight["points"].duplicate()
	_on_hit(data)
	rpc_clients(&"_rpc_hit", data)
	if hp <= 0.0 and _relay:
		_team_ko(index, 0 if defender == fight["a"] else 1)
	elif hp <= 0.0:
		_end_fight(index, attacker, defender, Loc.msg("K.O.!"))


func _server_spawn_shot(index: int, owner: int, origin: Vector2, face: int, key: String) -> void:
	_shot_seq += 1
	var hero := _hero_of(owner)
	var move := hero.move(key)
	var pos := Vector2(origin.x + face * 0.6 * hero.body_scale.x, origin.y + move.projectile_height)
	_on_shot(_shot_seq, index, owner, pos, face, key)
	rpc_clients(&"_rpc_shot", _shot_seq, index, owner, pos, face, key)


func _server_end_shot(number: int) -> void:
	_on_shot_end(number)
	rpc_clients(&"_rpc_shot_end", number)


## Nach dem Ausbrechen aus einer Kombo gerade unverwundbar? (nur Server)
func _is_guarded(id: int) -> bool:
	var index := _fight_index_of(id)
	if index >= 0 and _fights[index].has("down") and _fights[index]["down"][0 if id == _fights[index]["a"] else 1] > 0.0:
		return true # liegt K.o.
	return FightRules.is_guarded(_combo.get(id, {}), _now())


## Was der Server von einem Kämpfer sieht: [Füße, flags].
func _server_view(id: int) -> Array:
	if id == local_id() and _sim:
		return [_sim.pos, _sim.flags()]
	var buffer: Variant = _remote.get(id)
	if buffer is StateBuffer and not buffer.is_empty() and _arena_of.get(id, -1) >= 0:
		var s: Array = buffer.sample()
		var local: Vector3 = s[0] - Arena.origin_of(_arena_of[id])
		return [Vector2(local.x, local.y), int(s[2][0])]
	var view: FighterView = _views.get(id)
	if view:
		return [view.feet, view.flags]
	return [Vector2.ZERO, FighterSim.FLAG_GROUND]


# --- Zustände übers Netz -------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(time: float, pos: Vector2, vel: Vector2, flags: int, move_index: int, serial: int) -> void:
	if is_server():
		_store_state(get_sender_id(), time, pos, vel, flags, move_index, serial)


func _store_state(id: int, time: float, pos: Vector2, vel: Vector2, flags: int, move_index: int, serial: int) -> void:
	if not is_finite(time) or not pos.is_finite() or not vel.is_finite() or pos.length() > 100.0 \
			or move_index < -1 or move_index >= MOVE_KEYS.size():
		return
	if _arena_of.get(id, -1) < 0:
		return
	_latest[id] = [time, pos, vel, flags]
	if id != local_id():
		_push_remote(id, time, pos, flags, move_index, serial)
	if not _pending.has(id):
		_pending[id] = []
	_pending[id].append([time, pos, flags, move_index, serial])
	if _pending[id].size() > 20:
		_pending[id].pop_front()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary) -> void:
	for id: int in states:
		if id == local_id():
			continue
		for s: Array in states[id]:
			_push_remote(id, s[0], s[1], s[2], s[3], s[4])


func _push_remote(id: int, time: float, pos: Vector2, flags: int, move_index: int, serial: int) -> void:
	var index: int = _arena_of.get(id, -1)
	if index < 0:
		return
	if not _remote.has(id):
		if is_server():
			_remote[id] = StateBuffer.new()
		else:
			_remote[id] = RemoteMotion.new(GAME_ID, 6.0)
			if _sync_debug:
				_sync_debug.track(id, _remote[id])
	_remote[id].push(time, Arena.origin_of(index) + Vector3(pos.x, pos.y, 0.0), 0.0, [flags, move_index, serial])


func _local_physics(delta: float) -> void:
	if _training:
		_practice_physics(delta)
		return
	if _sim == null or not _arena_of.has(local_id()) or _arena_of[local_id()] < 0:
		return
	if _phase not in [Phase.INTRO, Phase.FIGHT, Phase.RESULT]:
		return
	_send_clock.step(delta)
	var other: Variant = null
	var opponent := _opponent_of(local_id())
	if opponent >= 0 and _views.has(opponent):
		other = (_views[opponent] as FighterView).feet
	var input := _read_input(delta)
	var p0 := _sim.pos
	var v0 := _sim.vel
	var crouched := _sim.crouching
	var started := _sim.tick(delta, input, other)
	if started != "":
		var move := _sim.current_move()
		if move.sound != "":
			Sfx.play_on(move.sound, _views[local_id()], -4.0)
		rpc_server(&"_rpc_attack", started, p0, v0, _sim.facing, crouched)
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer = SEND_INTERVAL
		var move_index := MOVE_KEYS.find(_sim.move_key)
		if is_server():
			_store_state(local_id(), _send_clock.time, _sim.pos, _sim.vel, _sim.flags(), move_index, _sim.move_serial)
		else:
			_rpc_state.rpc_id(1, _send_clock.time, _sim.pos, _sim.vel, _sim.flags(), move_index, _sim.move_serial)


# --- Übungskampf ----------------------------------------------------------------------

## Jeder allein in der Arena, in der er schon bei der Heldenwahl stand.
func _on_practice_began() -> void:
	_phase = Phase.PRACTICE
	if _hud == null:
		return
	_hud.hide_select()
	if not is_participant():
		_hud.message("Übungskampf", "", 0.0)
		return
	for id: int in _views:
		(_views[id] as FighterView).visible = id == local_id()
	_training = Training.new()
	(_arenas[_arena_of[local_id()]] as Node3D).add_child(_training)
	_training.build()
	_training.struck.connect(_on_practice_struck)
	_training.swung.connect(_on_practice_swung)
	_training.thrown.connect(_on_practice_thrown)
	_training.step_done.connect(func(_key: String) -> void:
		Sfx.play("richtig", -12.0)
		if _training.next_step() == "":
			_practice.verdict(true, "Bereit für den Kampf!") # loc
			_practice.done())
	_steps = Training.Steps.new()
	_steps.training = _training
	HudKit.make(self, 6).add(_steps, HudKit.TOP, Vector2(0, 40))
	_sim.hero = _hero_of(local_id())
	_sim.reset(PRACTICE_X, 1)
	_sim.frozen = _is_bot
	(_views[local_id()] as FighterView).place_at(Arena.origin_of(_arena_of[local_id()]), PRACTICE_X, 1)
	(_views[local_id()] as FighterView).on_guard = true
	_snap_camera()


func _on_practice_ended(real: bool) -> void:
	for number: int in _shots.keys():
		_on_shot_end(number)
	if _training:
		_training.queue_free()
		_training = null
		_steps.get_parent().queue_free()
		_steps = null
		_sim.reset(PRACTICE_X, 1)
		_sim.frozen = true
		for id: int in _views:
			(_views[id] as FighterView).visible = NetworkManager.players.has(id)
	if _hud:
		_hud.message("")
		_hud.hide_special()
	if is_server() and real:
		_begin_round()


func _practice_physics(delta: float) -> void:
	var input := _read_input(delta) if not _is_bot else {}
	var p0 := _sim.pos
	var v0 := _sim.vel
	var crouched := _sim.crouching
	var started := _sim.tick(delta, input, Vector2(_training.spot, 0.0))
	if started != "" and _sim.current_move().sound != "":
		Sfx.play_on(_sim.current_move().sound, _views[local_id()], -4.0)
	_training.step(delta, _sim, started, p0, v0, crouched)
	_practice_shots()


func _practice_shots() -> void:
	for number: int in _shots.keys():
		var shot: Dictionary = _shots[number]
		var move: FighterMove = shot["move"]
		if _training.hurtbox().grow(move.projectile_size / 2.0).has_point(shot["pos"]):
			_on_shot_end(number)
			_training.take_hit("special", move, shot["dir"], shot["pos"])
		elif float(shot["flown"]) >= move.projectile_range or absf(float(shot["pos"].x)) > FighterSim.HALF_WIDTH + 0.5:
			_on_shot_end(number)


func _on_practice_struck(move: FighterMove, at: Vector2) -> void:
	var origin := Arena.origin_of(_arena_of[local_id()])
	var heavy := move.damage >= 12.0
	_fx.hit(origin + Vector3(at.x, at.y, 0.5), move.damage, false, heavy, false, true)
	if move.kind == FighterMove.Kind.SHOCKWAVE:
		_fx.wave(origin + Vector3(_sim.pos.x, 0.05, 0.0), _sim.hero.accent)
	(_views[local_id()] as FighterView).hold(FighterFx.hold_time(false, heavy, false), false)
	_shake = maxf(_shake, 0.22 if heavy else 0.12)
	Sfx.play("tung_schlag" if heavy else "rempler", -6.0, 0.15)


func _on_practice_swung(blocked: bool) -> void:
	(_views[local_id()] as FighterView).hold(FighterFx.hold_time(blocked, false, false), not blocked)
	_shake = maxf(_shake, 0.1)
	Sfx.play("druck" if blocked else "rempler", -6.0, 0.15)
	if not blocked:
		_practice.verdict(false, "Autsch! Halte {dash}, wenn er ausholt.", 1.6) # loc


func _on_practice_thrown(at: Vector2, facing: int, key: String) -> void:
	_shot_seq += 1
	_on_shot(-_shot_seq, _arena_of[local_id()], local_id(), at, facing, key)
	event_counts["geschoss"] -= 1 # zählt nicht


# --- Eingabe ---------------------------------------------------------------------------

## Eingabe dieses Schritts: Tastatur (über die Tastenbelegung), Gamepad (fest) oder Bot.
func _read_input(delta: float) -> Dictionary:
	var input := { "x": 0.0, "jump": false, "crouch": false, "block": false, "attack": "" }
	if _phase != Phase.FIGHT and _phase != Phase.PRACTICE or _sim.frozen:
		return input
	if _bot:
		return _bot.think(delta, _sim, _bot_view_of_opponent(), _bot_shots())
	if GameManager.local_menu_open or _camera == null:
		return input
	var x := Input.get_axis(&"move_left", &"move_right")
	var joy := _joy_state()
	if absf(joy["x"]) > absf(x):
		x = joy["x"]
	input["x"] = x
	input["jump"] = Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"move_forward") or joy["jump"]
	input["crouch"] = Input.is_action_pressed(&"crouch") or Input.is_action_pressed(&"move_back") or joy["crouch"]
	input["block"] = Input.is_action_pressed(&"dash") or joy["block"]
	if Input.is_action_just_pressed(&"primary") or joy["light"]:
		input["attack"] = "light"
	elif Input.is_action_just_pressed(&"aim") or joy["heavy"]:
		input["attack"] = "heavy"
	elif Input.is_action_just_pressed(&"interact") or joy["special"]:
		input["attack"] = "special"
	return input


## Gamepad (MenuPad.pad(): das benutzte, sonst keins), feste Belegung: Stick/Steuerkreuz laufen, nach oben oder A
## springen, nach unten ducken, LB/RB blocken, X leicht, Y schwer, B Spezial.
## Gedrückt-Werte (jump, light …) nur im ersten Schritt nach dem Drücken.
func _joy_state() -> Dictionary:
	var state := { "x": 0.0, "jump": false, "crouch": false, "block": false, "light": false, "heavy": false,
			"special": false, "left": false, "right": false, "prev": false, "next": false }
	var pad := MenuPad.pad()
	if pad < 0:
		return state
	var ax := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
	var ay := Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)
	var left := MenuPad.is_down(pad, JOY_BUTTON_DPAD_LEFT) or ax < -JOY_DEADZONE
	var right := MenuPad.is_down(pad, JOY_BUTTON_DPAD_RIGHT) or ax > JOY_DEADZONE
	state["x"] = ax if absf(ax) > JOY_DEADZONE else (-1.0 if left else (1.0 if right else 0.0))
	state["crouch"] = MenuPad.is_down(pad, JOY_BUTTON_DPAD_DOWN) or ay > 0.6
	state["block"] = MenuPad.is_down(pad, JOY_BUTTON_LEFT_SHOULDER) \
			or MenuPad.is_down(pad, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.5
	var held := {
		"jump": MenuPad.is_down(pad, JOY_BUTTON_A) or MenuPad.is_down(pad, JOY_BUTTON_DPAD_UP) \
				or (ay < -0.7 and not MenuPad.stick_spent()),
		"light": MenuPad.is_down(pad, JOY_BUTTON_X),
		"heavy": MenuPad.is_down(pad, JOY_BUTTON_Y),
		"special": MenuPad.is_down(pad, JOY_BUTTON_B),
		"left": left,
		"right": right,
		"prev": MenuPad.is_down(pad, JOY_BUTTON_LEFT_SHOULDER),
		"next": MenuPad.is_down(pad, JOY_BUTTON_RIGHT_SHOULDER),
	}
	for key: String in held:
		state[key] = held[key] and not _joy_prev.get(key, false)
	_joy_prev = held
	return state


## Eingaben außerhalb des Kampfes: Heldenauswahl und Zuschauen.
func _local_input_menu() -> void:
	if GameManager.local_menu_open:
		return
	if _phase == Phase.SELECT and is_participant() and not _bot and not _locked.get(local_id(), false):
		var count := HeroRegistry.all().size()
		var joy := _joy_state()
		if Input.is_action_just_pressed(&"move_left") or joy["left"]:
			_pick(posmod(_select_index - 1, count), false)
		elif Input.is_action_just_pressed(&"move_right") or joy["right"]:
			_pick(posmod(_select_index + 1, count), false)
		elif Input.is_action_just_pressed(&"jump") or joy["jump"] or joy["light"]:
			_pick(_select_index, true)
	if _phase != Phase.PRACTICE and _watching_others(): # in der Probe kämpft man selbst, dort liest _read_input den Controller
		var joy := _joy_state() # nur einmal je Bild: Er merkt sich, was schon gedrückt war
		var row: int = _hud.tips.next_row() if _hud.tips.is_open else -1
		if row >= 0 and not _is_bot and (joy["left"] or joy["right"]):
			_tip(row, _fights[row]["a" if joy["left"] else "b"])
		var running := _running_arenas()
		if not running.is_empty():
			var at := running.find(_watch)
			if Input.is_action_just_pressed(&"spectate_next") or joy["next"]:
				_watch = running[posmod(at + 1, running.size())]
			elif Input.is_action_just_pressed(&"spectate_prev") or joy["prev"]:
				_watch = running[posmod(at - 1, running.size())]


func _on_card_clicked(index: int) -> void:
	if _phase == Phase.SELECT and is_participant() and not _locked.get(local_id(), false):
		_pick(index, true)


func _pick(index: int, lock: bool) -> void:
	var heroes := HeroRegistry.all()
	if heroes.is_empty():
		return
	_select_index = clampi(index, 0, heroes.size() - 1)
	var hero_id: String = (heroes[_select_index] as FighterHero).id
	rpc_server(&"_rpc_pick", hero_id, lock)
	# Sofort zeigen, der Server bestätigt
	_heroes[local_id()] = hero_id
	_locked[local_id()] = lock
	_apply_hero(local_id())
	_refresh_select(true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pick(hero_id: String, lock: bool) -> void:
	if not is_server() or _phase != Phase.SELECT:
		return
	var id := get_sender_id()
	if not players.has(id) or not HeroRegistry.has(hero_id) or _locked.get(id, false):
		return
	_heroes[id] = hero_id
	_locked[id] = lock
	_on_picks(_heroes, _locked)
	rpc_clients(&"_rpc_picks", _heroes, _locked)


@rpc("authority", "call_remote", "reliable")
func _rpc_picks(heroes: Dictionary, locked: Dictionary) -> void:
	_on_picks(heroes, locked)


func _on_picks(heroes: Dictionary, locked: Dictionary) -> void:
	for id: int in heroes:
		if HeroRegistry.has(heroes[id]) and _views.has(id):
			# Die eigene Auswahl zeigt der Client schon selbst (sonst springt sie bei schnellem Blättern)
			if id == local_id() and not is_server() and not locked.get(id, false):
				continue
			_heroes[id] = heroes[id]
			_locked[id] = locked.get(id, false)
			_apply_hero(id)
	_refresh_select(true)


func _apply_hero(id: int) -> void:
	var hero := _hero_of(id)
	if _views.has(id):
		(_views[id] as FighterView).set_hero(hero)
	if id == local_id() and _sim:
		_sim.hero = hero


# --- Ereignisse (Server direkt, Clients per RPC) ---------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round(data: Dictionary) -> void:
	_on_round(data)


func _on_round(data: Dictionary) -> void:
	_phase = Phase.INTRO
	_round_over_text = ""
	_round_no = data["round"]
	_round_title = Loc.render(data["title"])
	_fight_time = data["time"]
	_fight_left = _fight_time
	_bye = data["bye"]
	_out.assign(data["out"])
	for id: int in data["heroes"]:
		if HeroRegistry.has(data["heroes"][id]):
			_heroes[id] = data["heroes"][id]
			_apply_hero(id)
	_fights.clear()
	_arena_of.clear()
	if _sync_debug:
		for id: int in _remote:
			_sync_debug.untrack(id)
	_remote.clear()
	_anim.clear()
	for number: int in _shots.keys():
		_on_shot_end(number)
	for i in (data["fights"] as Array).size():
		var pair: Array = data["fights"][i]
		var a: int = pair[0]
		var b: int = pair[1]
		var hp := {}
		var dealt := {}
		for id in [a, b]:
			hp[id] = _hero_of(id).max_hp
			dealt[id] = 0.0
			_arena_of[id] = i
		_fights.append({ "a": a, "b": b, "hp": hp, "max": hp.duplicate(), "dealt": dealt, "last": -1,
				"over": false, "winner": -1, "ko": false, "age": 0.0 })
		if data.has("teams"):
			_fights[i].merge({ "teams": data["teams"][i], "points": [0.0, 0.0], "shift": [data["shift"], data["shift"]], "down": [0.0, 0.0],
					"queue": (data["queues"][i] as Array).duplicate(true) })
		_place_fighter(a, i, -START_X, 1)
		_place_fighter(b, i, START_X, -1)
	_shift = data.get("shift", 0.0)
	_team_wins = data.get("wins", []).duplicate()
	# Alle anderen sitzen auf den Bänken, verteilt auf die Arenen
	var waiting: Array[int] = []
	for id: int in players:
		if not _arena_of.has(id) and _views.has(id):
			_arena_of[id] = -1
			waiting.append(id)
	_on_benches = waiting.size()
	var benches := maxi(1, _fights.size())
	for i in waiting.size():
		var arena := i % benches
		var count := ceili((waiting.size() - arena) / float(benches)) # so viele sitzen auf dieser Bank
		_seats[waiting[i]] = Arena.origin_of(arena) + Arena.wait_seat(i / benches, count)
		(_views[waiting[i]] as FighterView).sit_at(_seats[waiting[i]])
	if data.has("teams"):
		_seat_teams()
	var mine := _fight_index_of(local_id())
	if mine >= 0:
		_watch = mine
	elif _team_fight_of(local_id()) >= 0:
		_watch = _team_fight_of(local_id())
	elif not _fights.is_empty():
		_watch = clampi(_watch, 0, _fights.size() - 1)
	if _sim and mine >= 0:
		var fight: Dictionary = _fights[mine]
		var left: bool = fight["a"] == local_id()
		_sim.hero = _hero_of(local_id())
		_sim.reset(-START_X if left else START_X, 1 if left else -1)
		_sim.frozen = true
	_open_tips()
	if _hud:
		_hud.hide_select()
		_hud.reset_bars()
		var sub := ""
		if mine >= 0:
			sub = tr("%s  gegen  %s") % [get_player_name(_fights[mine]["a"]), get_player_name(_fights[mine]["b"])]
		elif _bye == local_id():
			sub = tr("Freilos! Du bist kampflos weiter.")
		elif _out.has(local_id()):
			sub = tr("Tippe, wer gewinnt!")
		if is_team_mode():
			var own := _team_fight_of(local_id())
			sub = tr("Dein Team setzt diesen Durchgang aus") if own < 0 and is_participant() else " · ".join(
					(_fights if own < 0 else [_fights[own]]).map(_versus))
		_hud.message(_round_title, sub, INTRO_TIME)
		_snap_camera()


## Staffelkampf: Man wartet in der Arena seines Teams, auf dessen Seite; wer diesen Durchgang aussetzt, sitzt in der Mitte.
## except: Sieger, die in der Arena jubeln.
func _seat_teams(except: Array = []) -> void:
	for i in _fights.size():
		var pair: Array = _fights[i]["teams"]
		var order: Array = [pair[0]] + range(teams.size()).filter(func(team: int) -> bool: return not pair.has(team)) + [pair[1]]
		var waiting: Array[int] = []
		for team: int in order:
			for id: int in teams[team]:
				if _views.has(id) and not except.has(id) and _arena_of.get(id, 0) < 0 and maxi(0, _team_fight_of(id)) == i:
					waiting.append(id)
		for place in waiting.size():
			_seats[waiting[place]] = Arena.origin_of(i) + Arena.wait_seat(place, waiting.size())
			(_views[waiting[place]] as FighterView).sit_at(_seats[waiting[place]])


func _place_fighter(id: int, arena: int, x: float, facing: int) -> void:
	var view: FighterView = _views.get(id)
	if view == null:
		return
	view.place_at(Arena.origin_of(arena), x, facing)
	view.on_guard = true


@rpc("authority", "call_remote", "reliable")
func _rpc_go(time: float) -> void:
	_on_go(time)


func _on_go(time: float) -> void:
	_phase = Phase.FIGHT
	_fight_left = time
	if _sim and _fight_index_of(local_id()) >= 0:
		_sim.frozen = false
	if _hud:
		var mine := _fight_index_of(local_id())
		_hud.message("KÄMPFT!" if mine >= 0 else "Los!", "", 1.2)
		Sfx.play("gong", -6.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(data: Dictionary) -> void:
	_on_hit(data)


func _on_hit(data: Dictionary) -> void:
	var index: int = data["arena"]
	if index < 0 or index >= _fights.size():
		return
	var fight: Dictionary = _fights[index]
	var victim: int = data["v"]
	var attacker: int = data["a"]
	if not fight["hp"].has(victim):
		return
	fight["hp"][victim] = data["hp"]
	fight["dealt"][attacker] = float(fight["dealt"].get(attacker, 0.0)) + float(data["d"])
	fight["last"] = attacker
	if data.has("points"):
		fight["points"] = data["points"]
	var blocked: bool = data["b"]
	event_counts["geblockt" if blocked else "treffer"] += 1
	if victim == local_id() and _sim:
		_sim.apply_hit(data["kb"], data["s"], blocked)
	if _camera == null:
		return
	var at: Vector2 = data["at"]
	var heavy: bool = data["heavy"]
	var ko: bool = data["hp"] <= 0.0
	_fx.hit(Arena.origin_of(index) + Vector3(at.x, at.y, 0.3), float(data["d"]), blocked, heavy, ko, index == _watch)
	var pause := FighterFx.hold_time(blocked, heavy, ko)
	(_views[attacker] as FighterView).hold(pause, false)
	(_views[victim] as FighterView).hold(pause, not blocked)
	if index == _watch and _hud:
		_hud.show_combo(0 if attacker == fight["a"] else 1, int(data.get("n", 0)))
	if data.get("brk", false) and _hud and (victim == local_id() or attacker == local_id()):
		_hud.message("Ausgebrochen!" if victim == local_id() else "Kombo gebrochen", "", 0.8)
	if not blocked:
		(_arenas[index] as Arena).cheer(1.4 if data["heavy"] else 0.5)
	if index == _watch:
		_shake = maxf(_shake, 0.06 if blocked else (0.22 if data["heavy"] else 0.12))
		var volume := -4.0 if index == _fight_index_of(local_id()) else -10.0
		Sfx.play("druck" if blocked else ("tung_schlag" if heavy or ko else "rempler"), volume, 0.15)
		if ko:
			_shake = maxf(_shake, 0.4)
			Sfx.play("tung_schlag", volume + 3.0, 0.0, null, 0.55)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight_over(index: int, winner: int, loser: int, reason: Variant, verdict: int) -> void:
	_on_fight_over(index, winner, loser, reason, verdict)


func _on_fight_over(index: int, winner: int, loser: int, reason: Variant, verdict: int) -> void:
	if index < 0 or index >= _fights.size():
		return
	var fight: Dictionary = _fights[index]
	fight["over"] = true
	fight["winner"] = winner
	fight["ko"] = verdict == Verdict.KO
	fight["age"] = 0.0
	if verdict == Verdict.KO:
		event_counts["ko"] += 1
	elif verdict == Verdict.TIME:
		event_counts["zeit"] += 1
	if not _out.has(loser):
		_out.append(loser)
	if _sim:
		if loser == local_id():
			_sim.knock_out(1 if _sim.pos.x >= 0.0 else -1)
			_sim.frozen = true
		elif winner == local_id():
			_sim.frozen = true
	if _views.has(winner):
		(_views[winner] as FighterView).cheering = true
	if _views.has(loser):
		(_views[loser] as FighterView).on_guard = false
	if _hud == null:
		return
	(_arenas[index] as Arena).cheer(5.0)
	_settle_my_tip(index, winner, verdict)
	if winner == local_id() or loser == local_id() or index == _watch:
		_verdict_left = VERDICT_TIME
	if winner == local_id():
		_hud.message("SIEG!", Loc.render(reason), 3.0, true)
		Sfx.play("jubel", -6.0)
	elif loser == local_id():
		_hud.message("K.O." if verdict == Verdict.KO else "VERLOREN", Loc.render(reason), 3.0, true)
	elif index == _watch:
		_hud.message(tr("%s gewinnt") % get_player_name(winner), Loc.render(reason), 2.5, true)


## Kampf, in dem das Team dieses Spielers gerade steht (-1 = es setzt aus oder es gibt keine Teams).
func _team_fight_of(id: int) -> int:
	var team := get_team_of(id)
	for i in _fights.size():
		if team >= 0 and _fights[i].has("teams") and _fights[i]["teams"].has(team):
			return i
	return -1


func _team_text(team: int) -> String:
	return tr(Teams.team_name(team))


func _versus(fight: Dictionary) -> String:
	return tr("%s  gegen  %s") % [_team_text(fight["teams"][0]), _team_text(fight["teams"][1])]


@rpc("authority", "call_remote", "reliable")
func _rpc_queue(index: int, side: int, queue: Array) -> void:
	_on_queue(index, side, queue)


func _on_queue(index: int, side: int, queue: Array) -> void:
	if index >= 0 and index < _fights.size() and _fights[index].has("queue"):
		_fights[index]["queue"][side] = queue


@rpc("authority", "call_remote", "reliable")
func _rpc_team_ko(index: int, side: int) -> void:
	_on_team_ko(index, side)


## Der Kämpfer dieser Seite liegt; der Kampf geht gleich mit dem Nächsten weiter.
func _on_team_ko(index: int, side: int) -> void:
	if index < 0 or index >= _fights.size():
		return
	var fight: Dictionary = _fights[index]
	var id: int = fight["b"] if side else fight["a"]
	event_counts["ko"] += 1
	fight["down"][side] = TeamRelay.DOWN_TIME
	fight["shift"][side] = 0.0
	if id == local_id() and _sim:
		_sim.knock_out(1 if _sim.pos.x >= 0.0 else -1)
		_sim.frozen = true
	if _views.has(id):
		(_views[id] as FighterView).on_guard = false
	if _hud == null:
		return
	(_arenas[index] as Arena).cheer(3.0)
	if index == _watch:
		_hud.message("K.O.!", get_player_name(id), TeamRelay.DOWN_TIME, true)


@rpc("authority", "call_remote", "reliable")
func _rpc_relief(index: int, side: int, id: int, x: float, queue: Array) -> void:
	_on_relief(index, side, id, x, queue)


## Ablösung: id kommt am Rand bei x mit vollem Leben herein, der Bisherige setzt sich auf seinen Platz.
func _on_relief(index: int, side: int, id: int, x: float, queue: Array) -> void:
	if index < 0 or index >= _fights.size() or not _views.has(id):
		return
	var fight: Dictionary = _fights[index]
	var key := "b" if side else "a"
	var old: int = fight[key]
	event_counts["abloesung"] = event_counts.get("abloesung", 0) + 1
	fight[key] = id
	fight["queue"][side] = queue
	fight["down"][side] = 0.0
	fight["shift"][side] = _shift
	for who: int in [old, id]:
		if _sync_debug and _remote.has(who):
			_sync_debug.untrack(who)
		_remote.erase(who)
		_anim.erase(who)
	fight["hp"].erase(old)
	fight["max"].erase(old)
	fight["hp"][id] = _hero_of(id).max_hp
	fight["max"][id] = _hero_of(id).max_hp
	fight["dealt"][id] = 0.0
	if old != id:
		_arena_of[old] = -1
		_seats[old] = _seats.get(id, Arena.origin_of(index) + Arena.seat(0))
		if _views.has(old):
			(_views[old] as FighterView).sit_at(_seats[old])
		if old == local_id() and _sim:
			_sim.frozen = true
	_arena_of[id] = index
	var facing := 1 if x < 0.0 else -1
	_place_fighter(id, index, x, facing)
	if id == local_id() and _sim:
		_sim.hero = _hero_of(id)
		_sim.reset(x, facing)
		_sim.frozen = _phase != Phase.FIGHT
		_watch = index
	if _hud == null:
		return
	_fx.wave(Arena.origin_of(index) + Vector3(x, 0.05, 0.0), Teams.team_color(fight["teams"][side]))
	if index != _watch:
		return
	_hud.reset_bar(side)
	if id == local_id():
		_hud.message("DU BIST DRAN!", "", 1.4)
		Sfx.play("gong", -6.0)
	elif old != id:
		_hud.message("", tr("%s löst %s ab") % [get_player_name(id), get_player_name(old)], 1.6, true)
		Sfx.play("wusch", -10.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_team_fight_over(index: int, side: int, reason: Variant, verdict: int, wins: Array) -> void:
	_on_team_fight_over(index, side, reason, verdict, wins)


## Staffelkampf zu Ende. side: Seite, die gewonnen hat, -1 = unentschieden.
func _on_team_fight_over(index: int, side: int, reason: Variant, verdict: int, wins: Array) -> void:
	if index < 0 or index >= _fights.size():
		return
	var fight: Dictionary = _fights[index]
	fight["over"] = true
	fight["winner"] = -1 if side < 0 else (fight["b"] if side else fight["a"])
	fight["age"] = 0.0
	_team_wins = wins.duplicate()
	if verdict == Verdict.TIME:
		event_counts["zeit"] += 1
	if _sim and _fight_index_of(local_id()) == index:
		_sim.frozen = true
	if _views.has(fight["winner"]):
		(_views[fight["winner"]] as FighterView).cheering = true
	if _hud == null:
		return
	(_arenas[index] as Arena).cheer(5.0)
	if index != _watch:
		return
	_verdict_left = VERDICT_TIME
	var points: Array = fight["points"].map(TeamRelay.shown)
	var text := "%s  %s %d : %d %s" % [Loc.render(reason), _team_text(fight["teams"][0]), points[0], points[1], _team_text(fight["teams"][1])]
	var own: int = fight["teams"].find(get_team_of(local_id()))
	if side < 0:
		_hud.message("Unentschieden!", text, 3.0, true)
	elif own < 0:
		_hud.message(tr("%s gewinnt!") % _team_text(fight["teams"][side]), text, 3.0, true)
	else:
		_hud.message("SIEG!" if own == side else "VERLOREN", text, 3.0, true)
		if own == side:
			Sfx.play("jubel", -6.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_teams_over(winners: Array) -> void:
	_on_teams_over(winners)


## Alle Durchgänge vorbei: Die Sieger stehen nebeneinander in der Arena.
func _on_teams_over(winners: Array) -> void:
	_phase = Phase.DONE
	_round_over_text = ""
	if _sim:
		_sim.frozen = true
	for number: int in _shots.keys():
		_on_shot_end(number)
	_remote.clear()
	var arena := maxi(0, _team_fight_of(winners[0]) if not winners.is_empty() else 0)
	for id: int in _views:
		_arena_of[id] = -1 # ab jetzt bewegt sie niemand mehr
	_seat_teams(winners)
	for i in winners.size():
		if _views.has(winners[i]):
			var view: FighterView = _views[winners[i]]
			view.place_at(Arena.origin_of(arena), (i - (winners.size() - 1) / 2.0) * minf(1.2, 12.0 / winners.size()), 1)
			view.cheer_to_camera()
	_watch = arena
	if _hud:
		_hud.message("") # den Sieger nennt das Schlussbild
		Sfx.play("sieg", -6.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_over(text: Variant) -> void:
	_on_round_over(text)


func _on_round_over(text: Variant) -> void:
	_phase = Phase.RESULT
	if _hud:
		_round_over_text = Loc.render(text) # sobald das Urteil des eigenen Kampfs lang genug stand (_process)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(champion: int) -> void:
	_on_game_over(champion)


func _on_game_over(champion: int) -> void:
	_phase = Phase.DONE
	_round_over_text = ""
	_champion = champion
	if _sim:
		_sim.frozen = true
	if champion >= 0 and _views.has(champion):
		(_views[champion] as FighterView).cheering = true
		var arena := _fight_index_of(champion)
		if arena >= 0:
			_watch = arena
	if _hud:
		_hud.message(tr("%s gewinnt das Turnier!") % get_player_name(champion) if champion >= 0 else "Turnier vorbei", "", 0.0, true)
		if champion >= 0:
			Sfx.play("sieg", -6.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	if _views.has(id):
		(_views[id] as FighterView).visible = false


@rpc("authority", "call_remote", "reliable")
func _rpc_effect(kind: String, index: int, at: Vector2, hero_id: String) -> void:
	_on_effect(kind, index, at, hero_id)


func _on_effect(kind: String, index: int, at: Vector2, hero_id: String) -> void:
	if _camera == null or index < 0 or index >= _arenas.size():
		return
	var hero := HeroRegistry.get_hero(hero_id)
	_fx.wave(Arena.origin_of(index) + Vector3(at.x, 0.05, 0.0), hero.accent if hero else Color(1, 0.8, 0.3))
	if index == _watch:
		_shake = maxf(_shake, 0.18)
		Sfx.play("broeckeln", -6.0)


# --- Tipps der Bank --------------------------------------------------------------------

## Neue Runde: Wer ausgeschieden ist, darf tippen, während der Ansage und kurz danach.
func _open_tips() -> void:
	_my_picks.clear()
	_tips_left = 0.0 if _out.is_empty() else INTRO_TIME + BenchTips.OPEN_EXTRA
	if _hud == null:
		return
	_hud.tips.visible = false
	if _tips_left <= 0.0 or not _may_tip(local_id()):
		return
	var rows: Array = []
	for fight: Dictionary in _fights:
		var ids := [fight["a"], fight["b"]]
		rows.append({ "ids": ids, "names": ids.map(get_player_name), "pick": -1, "result": 0,
				"heroes": ids.map(func(id: int) -> String: return tr(_hero_of(id).title)),
				"colors": ids.map(func(id: int) -> Color: return NetworkManager.get_player_color(id)) })
	_hud.tips.open(rows, _tips_left)
	if _is_bot:
		_bot_tip_at = randf_range(0.8, 3.0)


func _may_tip(id: int) -> bool:
	return players.has(id) and _out.has(id)


func _update_tips(delta: float) -> void:
	_tips_left -= delta
	if _hud == null or not _hud.tips.is_open:
		return
	_hud.tips.set_left(_tips_left)
	if _tips_left <= 0.0:
		_hud.tips.close(_my_picks)
		return
	var row := _hud.tips.next_row()
	if row < 0 or GameManager.local_menu_open:
		return
	if _is_bot:
		_bot_tip_at -= delta
		if _bot_tip_at <= 0.0:
			_bot_tip_at = randf_range(0.3, 0.8)
			_tip(row, _fights[row]["a"] if randf() < 0.5 else _fights[row]["b"])
	elif Input.is_action_just_pressed(&"move_left"):
		_tip(row, _fights[row]["a"])
	elif Input.is_action_just_pressed(&"move_right"):
		_tip(row, _fights[row]["b"])


func _tip(index: int, winner: int) -> void:
	_hud.tips.set_pick(index, winner) # sofort zeigen, der Server bestätigt
	Sfx.play("einloggen", -10.0)
	rpc_server(&"_rpc_tip", _round_no, index, winner)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_tip(round_no: int, index: int, winner: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if round_no != _round_no or _phase not in [Phase.INTRO, Phase.FIGHT] or _tips_left < -BenchTips.TOLERANCE \
			or not _may_tip(id) or index < 0 or index >= _fights.size():
		return
	var fight: Dictionary = _fights[index]
	if fight["over"] or winner not in [fight["a"], fight["b"]]:
		return
	_tips.place(id, index, winner)
	event_counts["tipp"] += 1
	if id == local_id():
		_on_tip_taken(round_no, index, winner)
	else:
		_rpc_tip_taken.rpc_id(id, round_no, index, winner)


@rpc("authority", "call_remote", "reliable")
func _rpc_tip_taken(round_no: int, index: int, winner: int) -> void:
	_on_tip_taken(round_no, index, winner)


func _on_tip_taken(round_no: int, index: int, winner: int) -> void:
	if round_no == _round_no:
		_my_picks[index] = winner


## Eigenen Tipp auswerten, sobald der Kampf entschieden ist (nur Anzeige, der Server zählt selbst).
func _settle_my_tip(index: int, winner: int, verdict: int) -> void:
	var result := 2 # zählt nicht
	if _my_picks.has(index) and verdict != Verdict.LEFT:
		var right: bool = _my_picks[index] == winner
		result = 1 if right else -1
		_my_tips[0] += 1 if right else 0
		_my_tips[1] += 1
		if right:
			Sfx.play("richtig", -10.0)
	_hud.tips.set_result(index, result, _my_tips[0], _my_tips[1])


# --- Geschosse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_shot(number: int, index: int, owner: int, pos: Vector2, dir: int, key: String) -> void:
	_on_shot(number, index, owner, pos, dir, key)


func _on_shot(number: int, index: int, owner: int, pos: Vector2, dir: int, key: String) -> void:
	var hero := _hero_of(owner)
	var move := hero.move(key)
	if move == null:
		return
	event_counts["geschoss"] += 1
	var shot := { "arena": index, "owner": owner, "pos": pos, "dir": dir, "move": move, "hero": hero, "flown": 0.0, "node": null }
	if _camera:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = move.projectile_size / 2.0
		sphere.height = move.projectile_size
		ball.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = move.projectile_color * 2.2 # heller als 1: glüht
		ball.material_override = mat
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
		ball.position = Arena.origin_of(index) + Vector3(pos.x, pos.y, 0.0)
		shot["node"] = ball
		if index == _watch:
			Sfx.play("zischen", -8.0, 0.2)
	_shots[number] = shot


@rpc("authority", "call_remote", "reliable")
func _rpc_shot_end(number: int) -> void:
	_on_shot_end(number)


func _on_shot_end(number: int) -> void:
	var shot: Dictionary = _shots.get(number, {})
	if shot.is_empty():
		return
	if shot["node"]:
		var node: Node3D = shot["node"]
		if _camera:
			_fx.spark(node.global_position, (shot["move"] as FighterMove).projectile_color, 0.7)
		node.queue_free()
	_shots.erase(number)


## Geschosse fliegen auf allen Rechnern gleich schnell; der Server beendet sie.
func _update_shots_visual(delta: float) -> void:
	for number: int in _shots:
		var shot: Dictionary = _shots[number]
		var move: FighterMove = shot["move"]
		var step := move.projectile_speed * delta
		shot["pos"] += Vector2(shot["dir"] * step, 0.0)
		shot["flown"] = float(shot["flown"]) + step
		if shot["node"]:
			var node: Node3D = shot["node"]
			node.position = Arena.origin_of(shot["arena"]) + Vector3(shot["pos"].x, shot["pos"].y, 0.0)
			node.rotation.z += delta * 12.0
		# Clients räumen selbst auf, falls das Ende verloren ging
		if not is_server() and float(shot["flown"]) > move.projectile_range + 3.0:
			_on_shot_end.call_deferred(number)


# --- Darstellung ----------------------------------------------------------------------

func _update_local_view() -> void:
	if _sim == null or not _views.has(local_id()):
		return
	var index: int = _arena_of.get(local_id(), -1)
	if index < 0 or _phase == Phase.SELECT:
		return
	var view: FighterView = _views[local_id()]
	view.show_at(Arena.origin_of(index), _sim.pos, _sim.facing, _sim.flags())
	view.move_key = _sim.move_key
	view.move_time = _sim.move_time


func _update_remote_views(delta: float) -> void:
	for id: int in _remote:
		if id == local_id() or not _views.has(id):
			continue
		var index: int = _arena_of.get(id, -1)
		if index < 0:
			continue
		var buffer: Variant = _remote[id]
		if buffer.is_empty():
			continue
		var s: Array = buffer.sample() if buffer is StateBuffer else buffer.sample(delta)
		if s.is_empty():
			continue
		var data: Array = s[2]
		var flags: int = data[0]
		var view: FighterView = _views[id]
		var local: Vector3 = s[0] - Arena.origin_of(index)
		view.show_at(Arena.origin_of(index), Vector2(local.x, local.y), 1 if flags & FighterSim.FLAG_RIGHT else -1, flags)
		# Angriffe: Ein neuer Zähler heißt, der Angriff beginnt jetzt
		var anim: Array = _anim.get(id, [-1, "", 0.0])
		if int(data[2]) != int(anim[0]):
			anim = [int(data[2]), MOVE_KEYS[data[1]] if int(data[1]) >= 0 else "", 0.0]
		else:
			anim[2] = float(anim[2]) + delta
		_anim[id] = anim
		view.move_key = anim[1]
		view.move_time = anim[2]


func _on_landed(fall: float, ko: bool, view: FighterView) -> void:
	if _arena_of.get(view.peer_id, -1) == _watch:
		_fx.landing(view, fall, ko)
		if ko:
			_shake = maxf(_shake, 0.16)


func _snap_camera() -> void:
	_update_camera(-1.0)


func _update_camera(delta: float) -> void:
	var origin := Arena.origin_of(_watch)
	var shown := _watch
	if _phase == Phase.SELECT and _views.has(local_id()): # die Auswahl zeigt die eigene Figur, wo sie gerade steht
		shown = roundi((_views[local_id()] as FighterView).position.x / Arena.SPACING)
	for i in _arenas.size():
		if (_arenas[i] as Arena).set_shown(i == shown) and i == shown:
			(_arenas[i] as Arena).set_light($WorldEnvironment, $Sun)
	var target := origin + Vector3(0, 1.3, 0)
	var dist := 11.0
	var height := 0.9
	var speed := 6.0
	if _phase == Phase.SELECT and _views.has(local_id()):
		# Heldenauswahl: nah an die eigene Figur
		var own: Vector3 = (_views[local_id()] as FighterView).position
		target = own + Vector3(0, 0.7, 0)
		dist = 5.5
	elif _training and _views.has(local_id()):
		var own := _sim.pos
		target = origin + Vector3((own.x + _training.spot) / 2.0, 1.5, 0)
		dist = clampf(6.0 + absf(own.x - _training.spot) * 0.55, 7.0, 10.0)
	elif _watch < _fights.size() and _fights[_watch]["over"] and _views.has(_fights[_watch]["winner"]):
		# Entschieden: beim K.o. erst nah an den Verlierer, dann zum jubelnden Sieger
		var fight: Dictionary = _fights[_watch]
		var fallen: bool = fight["ko"] and fight["age"] < KO_LOOK
		var id: int = fight["winner"]
		if fallen:
			id = fight["b"] if id == fight["a"] else fight["a"]
		var place := (_views[id] as FighterView).position
		if fallen: # den Sieger am Bildrand mitnehmen, wenn er nah genug steht
			place.x += clampf((_views[fight["winner"]] as FighterView).position.x - place.x, -3.0, 3.0) * 0.4
		target = place + Vector3(0, 1.0 if fallen else 1.25, 0)
		dist = 5.2 if fallen else 6.0
		height = 0.5
		speed = 9.0 if fallen else 5.0
	elif _watch < _fights.size():
		var fight: Dictionary = _fights[_watch]
		var xs: Array[float] = []
		for id: int in [fight["a"], fight["b"]]:
			if _views.has(id):
				xs.append((_views[id] as FighterView).position.x)
		if xs.size() == 2:
			var mid := (xs[0] + xs[1]) / 2.0
			target = Vector3(mid, 1.4, 0)
			dist = clampf(6.5 + absf(xs[0] - xs[1]) * 0.55, 7.5, 12.5)
	if _phase != Phase.SELECT:
		if is_team_mode():
			target.y += TEAM_LIFT
		elif _watch < _on_benches: # die Uhr hängt für Zuschauer tiefer
			target.y += WATCH_LIFT if _watching_others() else TEAM_LIFT
	if _hud.tips.visible and _hud.tips.is_open: # die Kämpfer über den Tippzettel heben
		target.y -= 0.25 + 0.3 * _hud.tips.rows.size()
		dist += 1.0
	var pos := target + Vector3(0, height, dist)
	if delta < 0.0:
		_cam_pos = pos
		_cam_target = target
	else:
		var k := 1.0 - exp(-speed * delta)
		_cam_pos = _cam_pos.lerp(pos, k)
		_cam_target = _cam_target.lerp(target, k)
		_shake = maxf(0.0, _shake - delta * 0.8)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.5
	_camera.global_position = _cam_pos + jitter
	_camera.look_at(_cam_target + jitter, Vector3.UP)
	if _phase != Phase.DONE and _watching_others() and _watch < _fights.size() and _watch != _fight_index_of(local_id()):
		var fight: Dictionary = _fights[_watch]
		var lead: int = fight["a"] if float(fight["hp"][fight["a"]]) >= float(fight["hp"][fight["b"]]) else fight["b"]
		show_spectating(lead)
	if _finale.view_camera(): # Schlussbild: andere Kamera, andere Balken
		_bench_names.update(_views, _finale.view_camera(), _finale.taken(), delta)
		return
	var taken := _hud.top_rects()
	if _spectate_banner and _spectate_banner.visible:
		taken.append(_spectate_banner.rect())
	_bench_names.update(_views, _camera, taken, delta)


# Hinweiszeile im Kampf: für Neulinge nur zwei Tasten (Schlag, Spezial). Springen, Ducken,
# Blocken und schwerer Schlag funktionieren unverändert weiter, stehen nur nicht mehr dort.
static func fight_hint() -> String:
	return Keybinds.fill(Loc.t("[{primary}] Schlag        [{interact}] Spezial"))


## Übungskampf: was jetzt zu tun ist.
func _practice_hint() -> String:
	if _training == null:
		return ""
	match _training.next_step():
		"light":
			return Keybinds.fill(tr("Lauf hin und schlag zu: [{primary}]"))
		"heavy":
			return Keybinds.fill(tr("Jetzt stark: [{aim}]"))
		"special":
			return Keybinds.fill(tr("Dein Spezial: [{interact}]"))
		"block":
			return Keybinds.fill(tr("Er holt aus! [{dash}] halten") if _training.is_winding_up() else tr("Bleib nah dran und blocke: [{dash}] halten"))
	return ""


func _update_hud() -> void:
	if _hud == null:
		return
	if _phase == Phase.SELECT:
		_hud.set_timer("")
		_hud.set_fighter(0, "", Color.WHITE, "", 0, 1)
		_hud.set_fighter(1, "", Color.WHITE, "", 0, 1)
		_hud.hide_special()
		_hud.set_bracket("")
		_hud.set_round("")
		_hud.set_hint(Keybinds.fill(tr("{move_left}/{move_right} Held wählen · {jump} bestätigen")))
		_refresh_select(false)
		return
	if _phase == Phase.PRACTICE:
		_hud.set_timer("")
		_hud.set_round("")
		_hud.set_bracket("")
		for side in 2:
			_hud.set_fighter(side, "", Color.WHITE, "", 0, 1)
		_hud.set_hint(_practice_hint(), true)
		if _training:
			var move := _sim.hero.special
			_hud.show_special(_sim.hero, _sim.cooldown_left("special"), maxf(move.cooldown, move.total()))
		return
	if _watch < _fights.size():
		var fight: Dictionary = _fights[_watch]
		for side in 2:
			var id: int = fight["a"] if side == 0 else fight["b"]
			var hero := _hero_of(id)
			_hud.set_fighter(side, get_player_name(id), NetworkManager.get_player_color(id) if NetworkManager.players.has(id) else Color.GRAY,
					tr(hero.title) + " · " + tr(hero.role), float(fight["hp"][id]), float(fight["max"][id]))
	if is_team_mode() and _watch < _fights.size():
		_show_teams(_fights[_watch])
	var shown_time := _fight_left if _phase == Phase.FIGHT else (_fight_time if _phase == Phase.INTRO else 0.0)
	_hud.set_timer("%d" % ceili(shown_time) if _phase in [Phase.INTRO, Phase.FIGHT] else "")
	_hud.set_round(tr("%s · Arena %d") % [_round_title, _watch + 1] if _round_title != "" else "")
	_hud.set_bracket(_bracket_text())
	_hud.set_spectating(_watching_others() and _watch != _fight_index_of(local_id()))
	var mine := _fight_index_of(local_id())
	if mine >= 0 and not _fights[mine]["over"] and _sim:
		_hud.set_hint(fight_hint(), true)
		var special := _sim.hero.special
		if _hud.show_special(_sim.hero, _sim.cooldown_left("special"), maxf(special.cooldown, special.total())):
			Sfx.play("item_da", -9.0, 0.0, null, 1.25)
	elif is_team_mode() and is_participant() and _phase in [Phase.INTRO, Phase.FIGHT]:
		_hud.set_hint(_wait_text(), true)
		_hud.hide_special()
	elif _watching_others():
		_hud.set_hint(Keybinds.fill(tr("{spectate_prev}/{spectate_next}: andere Arena")))
		_hud.hide_special()
	else:
		_hud.set_hint("")
		_hud.hide_special()


func _refresh_select(force: bool) -> void:
	if _hud == null or _phase != Phase.SELECT:
		return
	var locked: bool = _locked.get(local_id(), false)
	var ready := 0
	for id in players:
		if _locked.get(id, false):
			ready += 1
	var info := tr("%d von %d bereit") % [ready, players.size()]
	var title := tr("Wähle deinen Kämpfer!") if is_participant() else tr("Die Kämpfer wählen …")
	var key := [_select_index, locked, info, title]
	if not force and key == _select_shown:
		return
	_select_shown = key
	_hud.show_select(HeroRegistry.all(), _select_index if is_participant() else -1, locked, title, info)


## Schilder der beiden Teams dieses Kampfs.
func _show_teams(fight: Dictionary) -> void:
	for side in 2:
		var team: int = fight["teams"][side]
		var queue: Array = fight["queue"][side]
		var share := -1.0
		if not queue.is_empty() and _phase == Phase.FIGHT and not fight["over"]:
			share = clampf(fight["shift"][side] / maxf(1.0, _shift), 0.0, 1.0)
		_hud.set_team(side, _team_text(team), Teams.team_color(team), TeamRelay.shown(fight["points"][side]), share, queue.map(get_player_name),
				team == get_team_of(local_id()))


## Wer auf der Bank sitzt: wann bin ich dran?
func _wait_text() -> String:
	var index := _team_fight_of(local_id())
	if index < 0:
		return tr("Dein Team kämpft im nächsten Durchgang wieder") if _round_no < TeamRelay.rounds(teams.size()).size() else tr("Dein Team ist fertig, das entscheidet jetzt!")
	var fight: Dictionary = _fights[index]
	var side: int = fight["teams"].find(get_team_of(local_id()))
	var place: int = fight["queue"][side].find(local_id())
	if place < 0:
		return ""
	if fight["down"][side] > 0.0 and place == 0:
		return tr("Gleich bist du dran!")
	var seconds := ceili(fight["shift"][side] + place * _shift)
	if seconds > _fight_left - TeamRelay.LAST_CALL and _phase == Phase.FIGHT: # die Uhr reicht nur noch bei einem K.o.
		return tr("Du kommst bei einem K.o. dran") if place == 0 else Loc.n("Noch %d vor dir", "Noch %d vor dir", place) % place
	if place == 0:
		return tr("Du bist als Nächster dran: spätestens in %d s") % seconds
	return Loc.n("Noch %d vor dir: spätestens in %d s bist du dran", "Noch %d vor dir: spätestens in %d s bist du dran", place) % [place, seconds]


func _bracket_text() -> String:
	if is_team_mode():
		# Vor dem ersten Durchgang gibt es nichts zu zeigen, und im Kampf verdeckte sie, wer rechts am Rand steht
		if teams.size() == 2 or _team_wins.size() < teams.size() or _phase == Phase.FIGHT:
			return ""
		var order := range(teams.size())
		order.sort_custom(func(a: int, b: int) -> bool: return _team_wins[a] > _team_wins[b] if _team_wins[a] != _team_wins[b] else a < b)
		return tr("Siege") + "\n" + "\n".join(order.map(func(team: int) -> String: return "%s: %s" % [_team_text(team), _wins_text(_team_wins[team])]))
	var lines: Array[String] = [tr("%s (Runde %d)") % [_round_title, _round_no]]
	for i in _fights.size():
		var fight: Dictionary = _fights[i]
		var a := get_player_name(fight["a"])
		var b := get_player_name(fight["b"])
		if fight["over"]:
			if fight["winner"] == fight["a"]:
				a = "✔ " + a
			elif fight["winner"] == fight["b"]:
				b = b + " ✔"
		lines.append("%d: %s  vs  %s" % [i + 1, a, b])
	if _bye >= 0:
		lines.append(tr("Freilos: %s") % get_player_name(_bye))
	return "\n".join(lines)


# --- Hilfen ---------------------------------------------------------------------------

func _hero_of(id: int) -> FighterHero:
	var hero := HeroRegistry.get_hero(_heroes.get(id, ""))
	return hero if hero else HeroRegistry.all()[0]


func _fight_index_of(id: int) -> int:
	for i in _fights.size():
		if _fights[i]["a"] == id or _fights[i]["b"] == id:
			return i
	return -1


func _opponent_of(id: int) -> int:
	var index := _fight_index_of(id)
	if index < 0:
		return -1
	return _fights[index]["b"] if _fights[index]["a"] == id else _fights[index]["a"]


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## Schaut der lokale Spieler gerade anderen zu (ausgeschieden, Freilos, Kampf vorbei, Zuschauer)?
func _watching_others() -> bool:
	if _phase == Phase.SELECT:
		return false
	var mine := _fight_index_of(local_id())
	return mine < 0 or _fights[mine]["over"]


func _running_arenas() -> Array[int]:
	var result: Array[int] = []
	for i in _fights.size():
		if not _fights[i]["over"]:
			result.append(i)
	if result.is_empty():
		for i in _fights.size():
			result.append(i)
	return result


func _bot_view_of_opponent() -> Dictionary:
	var opponent := _opponent_of(local_id())
	if opponent < 0 or not _views.has(opponent):
		return {}
	var view: FighterView = _views[opponent]
	var anim: Array = _anim.get(opponent, [-1, "", 0.0])
	return { "pos": view.feet, "flags": view.flags, "hero": _hero_of(opponent), "move": anim[1], "serial": anim[0] }


func _bot_shots() -> Array:
	var result: Array = []
	var mine := _fight_index_of(local_id())
	for shot: Dictionary in _shots.values():
		if shot["arena"] == mine:
			var move: FighterMove = shot["move"]
			result.append({ "pos": shot["pos"], "dir": shot["dir"], "owner_is_me": shot["owner"] == local_id(),
					"bottom": float(shot["pos"].y) - move.projectile_size / 2.0 })
	return result
