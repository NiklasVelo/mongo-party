extends Minigame
## Mongo-Taktik: ein kleiner Auto-Battler mit den Helden aus der Liga der Mongos und eigenen. Drei Runden, jede
## mit Einkaufen (Laden, Bank, Aufstellung auf dem eigenen Brett) und einem Kampf, den niemand
## steuert: Die Helden laufen von selbst los, greifen an und wirken mit voller Mana ihre stärkste
## Fähigkeit. Drei gleiche Helden verschmelzen zu einem mit einem Stern mehr. Ein Sieg bringt in
## Dazu Banden (verschiedene Helden, die zusammengehören, geben allen einen Bonus), Fundstücke (vor
## Runde 2 und 3 eins von dreien) und das Kraftfeld (ein Platz auf dem Brett, der stärker macht).
## Runde 1/2/3 so viele Siegpunkte (WIN_POINTS); bei Gleichstand entscheidet der ausgeteilte Schaden.
##
## Netz: Regeln (taktik_rules.gd) und Kämpfe (taktik_battle.gd) führt allein der Server. Clients
## schicken Klicks (_rpc_buy, _rpc_move …) und bekommen ihren eigenen Stand privat (_rpc_own),
## den Ablauf (_rpc_stage), die Paarungen (_rpc_battles) und im Kampf alle TICK Sekunden die
## Einheiten des Kampfs, den er gerade ansieht (_rpc_tick): erst der eigene, eigene Seite unten. Ist der
## vorbei und andere laufen noch, zeigt der Server nach WATCH_AFTER Sekunden einen davon.
##
## Anzeige: Jeder Spieler hat ein eigenes Brett und steht links neben seiner Bank. Das eigene Brett
## liegt bei jedem in der Mitte (Ursprung), die Bretter der anderen links und rechts daneben
## (BOARD_GAP), jeweils mit ihrer Figur. Im Kampf tritt der Gegner auf die andere Seite des eigenen
## Bretts (RIVAL_SPOT), hinter seine Helden; gegen die Wilden Mongos steht dort ein grauer Mongo.
## Jede Einheit trägt ihr Symbol (taktik_icons.gd) über dem Kopf, dasselbe wie im Laden.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const TaktikHud := preload("res://minigames/mongo_taktik/taktik_hud.gd")
const Icons := preload("res://minigames/mongo_taktik/taktik_icons.gd")
const Gear := preload("res://minigames/mongo_taktik/taktik_gear.gd")
const Arena := preload("res://minigames/mongo_taktik/taktik_arena.gd")
const Fx := preload("res://minigames/mongo_taktik/taktik_fx.gd")
const Bot := preload("res://minigames/mongo_taktik/taktik_bot.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Stage { WAIT, SHOP, BATTLE, RESULT, OVER }
## Bedenkzeit je Runde. Ab Runde 2 kommen Fundstück, Kraftfeld an neuer Stelle und mehr Helden dazu, deshalb
## eher mehr als in Runde 1. Sind alle „Bereit“, geht es sofort los. Summe gegen max_duration: siehe Test.
const SHOP_TIME: Array[float] = [45.0, 50.0, 50.0]
const RESULT_TIME := 4.0
## Ein Doppelklick auf „Bereit“ zählt als ein Klick, sonst nähme er es gleich wieder zurück (ms).
const READY_PAUSE := 400
## Führung für Neulinge: gemerkt, sobald man das erste Mal „Bereit“ gedrückt hat
const GUIDE_KEY := "mongo_taktik_einkauf"
## So lange sieht man das Ende des eigenen Kampfs noch, bevor ein anderer gezeigt wird.
const WATCH_AFTER := 1.6
const GIANT_SCALE := 1.35
## Siegpunkte für einen Sieg in Runde 1, 2, 3 (unentschieden: die Hälfte).
const WIN_POINTS: Array[int] = [2, 3, 4]
## Gegner „Computer“, wenn bei ungerader Zahl einer übrig bleibt.
const CPU := 0
const CPU_NAME := "Wilde Mongos" # loc
const CELL := Battle.CELL
const BENCH_Z := 6.3
## Abstand der Bretter nebeneinander (eigenes in der Mitte, die der anderen links und rechts davon).
const BOARD_GAP := 17.0
## Platz der eigenen Figur neben dem Brett (links neben der eigenen Hälfte, Blick zur Kamera, leicht
## zum Brett gedreht) und des Gegners im Kampf (gegenüber, hinter seiner Hälfte, Blick zur Kamera).
const HOME_SPOT := Vector3(-6.9, 0.0, 3.4)
const HOME_FACING := -2.5
const RIVAL_SPOT := Vector3(0.0, 0.0, -6.4)
const RIVAL_FACING := PI
const NO_RIVAL := -1
const CPU_COLOR := Color(0.5, 0.5, 0.48)
const PAD_IDLE := Color(0.4, 0.4, 0.44)
## Symbol über jeder Einheit: Größe (m) und Höhe über den Füßen (über dem Lebensbalken).
const ICON_SIZE := 0.75
const ICON_HEIGHT := 3.0
const CAMERA_POS := Vector3(0.0, 15.5, 13.4)
const CAMERA_TARGET := Vector3(0.0, 0.0, 1.5)
## Im Kampf fährt die Kamera tiefer: Man sieht die Burg und das Publikum hinter dem Gegner.
const BATTLE_CAMERA_POS := Vector3(0.0, 11.6, 13.6)
const BATTLE_CAMERA_TARGET := Vector3(0.0, 0.0, -1.1)
const CAMERA_TIME := 0.9
## Schaden und Heilung sammeln sich so lange, bevor eine Zahl aufsteigt.
const NUMBER_TIME := 0.45
const OWN_TEAM := Color(0.35, 0.75, 1.0)
const ENEMY_TEAM := Color(1.0, 0.35, 0.3)
## Tiefe (z) der Stücke eines Lebensbalkens: dunkler Hintergrund hinten, davor heller das Leben, das
## gerade verloren ging (schrumpft nach), dann Leben/Mana,
## Schild ganz vorn. Die Stücke sind 0,04 dick und überlappen sich so in keiner Fläche.
const BAR_DEPTH_BACK := -0.05
const BAR_DEPTH_LAG := -0.025
const BAR_DEPTH_FILL := 0.0
const BAR_DEPTH_SHIELD := 0.05

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _camera: Camera3D = $Camera
@onready var _board: Node3D = $Board
## Einheiten und Effekte im Kampf; um 180° gedreht, wenn man auf Seite 1 steht (eigene Seite unten).
@onready var _arena: Node3D = $Arena
@onready var _bench: Node3D = $Bench
## Figuren der Spieler und die Bretter der anderen
@onready var _players_node: Node3D = $Players

var _hud: TaktikHud
var _scenery: Arena # auf dem dedizierten Server null
var _camera_blend := 0.0 # 0 = Einkauf, 1 = Kampf
var _shake := 0.0
var _shout_at := -10000
var _shout_level := 0
var _round_results: Array[int] = [0, 0, 0]
var _phase_total := 0.0
var _stage := Stage.WAIT
var _round := 0
var _time_left := 0.0
## Eigener Stand vom Server (Rules.state_of)
var _my: Dictionary = {}
## Siegpunkte und Schaden je Spieler (alle Rechner, vom Server)
var _wins: Dictionary = {}
var _damage: Dictionary = {}
var _ready_ids: Array = []
var _commanders: Dictionary = {} # Spieler-ID -> Character neben seinem Brett
var _homes: Dictionary = {} # Spieler-ID -> Mitte seines Bretts (eigenes: Ursprung)
## Wessen Brett in der Mitte liegt: man selbst, als Zuschauer der erste Spieler
var _owner := 0
## Wer gerade gegenüber steht (Spieler-ID, CPU oder NO_RIVAL)
var _rival := NO_RIVAL
var _cpu_commander: Character
var _rival_pad: StandardMaterial3D
var _icons: Dictionary = {} # Typ -> ImageTexture
var _icon_mats: Dictionary = {} # Typ -> Material des Symbols über den Figuren
var _icon_mesh: QuadMesh

# Nur Server
var _rules: Rules
var _battles: Array = [] # je Kampf { "a", "b", "battle" }
var _tick_timer := 0.0
var _battle_clock := 0.0
var _left: Dictionary = {}
var _skipped := 0.0 # so viel Einkaufszeit fiel weg, weil alle bereit waren
var _met: Dictionary = {} # „a-b“ -> so oft schon gegeneinander gekämpft

# Anzeige
var _arenas: Array = [] # je Kampf [a, b, roster]
var _view := -1 # gezeigter Kampf
var _view_side := 0
var _shop_figures: Dictionary = {} # uid -> Character (eigene Einheiten beim Einkaufen)
var _battle_figures: Dictionary = {} # uid -> { "node", "to", "bar", "mana", "attacks" }
var _boost_tiles: Array[MeshInstance3D] = [] # Kraftfeld auf beiden Hälften
var _own_done := false # eigener Kampf vorbei
var _running := 0 # so viele Kämpfe laufen noch
var _mvp_text := ""
var _selected := 0
var _drag := 0
var _drag_from := -1
var _wish: Array = [] # [uid, Platz]: von der Bank auf ein freies Feld, Antwort des Servers steht aus
var _ready_at := -READY_PAUSE # letzter Klick auf „Bereit“ (ms)
var _cursor: MeshInstance3D
var _bar_mats: Array[StandardMaterial3D] = []

# Führung für Neulinge: drei Schritte im Einkauf
var _help: CanvasLayer
var _guiding := false
var _bought_enough := false # Schritt 1 in dieser Runde erledigt

# Nur Testbots
var _bot_timer := 1.5
var _bot_rng := RandomNumberGenerator.new()


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	if is_server():
		_rules = Rules.new(p_players, GameManager.round_seed)
	for id in p_players:
		_wins[id] = 0
		_damage[id] = 0
	_owner = local_id() if p_players.has(local_id()) else (p_players[0] if not p_players.is_empty() else 0)
	if not NetworkManager.is_dedicated_server():
		_build_icons()
	_build_board()
	_build_players(p_players)
	if not NetworkManager.is_dedicated_server():
		_scenery = Arena.new()
		add_child(_scenery)
		_scenery.build($Sun, ($WorldEnvironment as WorldEnvironment).environment, _homes.values())
	_hud = TaktikHud.new()
	_hud.icons = _icons
	_hud_layer.add_child(_hud)
	_hud.buy_pressed.connect(func(index: int) -> void: _request(&"_rpc_buy", index))
	_hud.reroll_pressed.connect(func() -> void: _request(&"_rpc_reroll"))
	_hud.sell_pressed.connect(_request_sell)
	_hud.perk_pressed.connect(func(index: int) -> void: _request(&"_rpc_perk", index))
	_hud.ready_pressed.connect(_toggle_ready)
	_hud.slot_pressed.connect(_pick_slot)
	_help = GameHelp.make(self, "mongo_taktik")
	_help.step_bottom = 160.0 # über dem Laden
	PadPlay.make(self)
	_guiding = is_participant() and not NetworkManager.is_dedicated_server() and GameHelp.is_new(GUIDE_KEY)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_move_camera(0.0)
	_refresh_hud()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_server_begin_shop(0)


func on_player_left(id: int) -> void:
	_left[id] = true
	if _rules:
		_rules.players.erase(id)
	if _stage == Stage.SHOP:
		_server_check_ready()


func force_finish() -> void:
	finish(make_ranking(_final_scores()))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	var before := _time_left
	_time_left = maxf(0.0, _time_left - delta)
	if _stage == Stage.SHOP and is_participant():
		Sfx.countdown(before, _time_left, self)
	_update_title()
	_move_camera(delta)
	_update_battle_figures(delta)
	_update_drag()
	_update_fields()
	_update_guide()
	_bot_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		_server_process(delta)


## Kamera zwischen Einkauf (steil, alle Plätze gut zu treffen) und Kampf (tief, mit Burg), dazu Stöße.
func _move_camera(delta: float) -> void:
	var goal := 0.0 if _stage in [Stage.WAIT, Stage.SHOP] else 1.0
	_camera_blend = move_toward(_camera_blend, goal, delta / CAMERA_TIME)
	_shake = maxf(0.0, _shake - delta * 1.6)
	var k := smoothstep(0.0, 1.0, _camera_blend)
	var jolt := Vector3(sin(_time_left * 71.0), sin(_time_left * 97.0), 0.0) * _shake * _shake * 0.35
	_camera.look_at_from_position(CAMERA_POS.lerp(BATTLE_CAMERA_POS, k) + jolt, CAMERA_TARGET.lerp(BATTLE_CAMERA_TARGET, k) + jolt * 0.6)


# --- Server: Ablauf -------------------------------------------------------------------

func _server_process(delta: float) -> void:
	match _stage:
		Stage.SHOP:
			if _time_left <= 0.0:
				_server_begin_battle()
		Stage.BATTLE:
			_tick_timer -= delta
			while _tick_timer <= 0.0 and _stage == Stage.BATTLE:
				_tick_timer += Battle.TICK
				_server_battle_tick()
		Stage.RESULT:
			if _time_left <= 0.0:
				if _round + 1 >= Rules.ROUNDS:
					_server_end()
				else:
					_server_begin_shop(_round + 1)


func _server_begin_shop(index: int) -> void:
	_rules.start_round(index)
	_skipped = 0.0
	_broadcast(&"_rpc_stage", Stage.SHOP, index, SHOP_TIME[index])
	_broadcast(&"_rpc_ready_list", [])
	for id: int in _rules.players:
		_send_own(id)


func _server_check_ready() -> void:
	if _stage != Stage.SHOP or _rules.players.is_empty():
		return
	for id: int in _rules.players:
		if not _rules.players[id].ready:
			return
	_skipped += maxf(0.0, _time_left - 0.5)
	_broadcast(&"_rpc_stage", Stage.SHOP, _round, minf(_time_left, 0.5))


func _server_begin_battle() -> void:
	var ids: Array = _rules.players.keys()
	ids.sort()
	for id: int in ids:
		_rules.settle_perk(id)
		_rules.auto_fill(id)
		_send_own(id)
	ids = _pairing(ids)
	for i in range(0, ids.size(), 2):
		var key := _pair_key(ids[i], ids[i + 1] if i + 1 < ids.size() else CPU)
		_met[key] = _met.get(key, 0) + 1
	_battles.clear()
	var arenas: Array = []
	var i := 0
	while i < ids.size():
		var a: int = ids[i]
		var b: int = ids[i + 1] if i + 1 < ids.size() else CPU
		var units_b: Array = _rules.board_units(b) if b != CPU else _rules.cpu_units(_round)
		var perks_a: Array = _rules.players[a].perks
		var perks_b: Array = _rules.players[b].perks if b != CPU else []
		var battle := Battle.new(_rules.board_units(a), units_b, perks_a, perks_b, _rules.boost_slot)
		_battles.append({ "a": a, "b": b, "battle": battle, "done_at": -1.0 })
		arenas.append([a, b, battle.roster(), perks_a.duplicate(), perks_b.duplicate()])
		i += 2
	_tick_timer = Battle.TICK
	_battle_clock = 0.0
	var text := PackedStringArray()
	for arena: Array in arenas:
		var count := [0, 0]
		for unit: Array in arena[2]:
			count[unit[1]] += int(unit[2] != Rules.Units.ROBOT)
		text.append("%s (%d Helden) gegen %s (%d Helden)" % [_name_or_cpu(arena[0]), count[0], _name_or_cpu(arena[1]), count[1]])
	NetworkManager.log_info("Mongo-Taktik Runde %d: %s" % [_round + 1, ", ".join(text)])
	_broadcast(&"_rpc_battles", arenas)
	_broadcast(&"_rpc_stage", Stage.BATTLE, _round, Battle.TIME_LIMIT)
	_server_battle_tick() # erster Stand sofort


## Paarungen: gemischt, möglichst niemand zweimal gegen denselben (auch nicht gegen die Wilden
## Mongos); wer bei ungerader Zahl übrig bleibt (der Letzte), kämpft gegen die Wilden Mongos.
func _pairing(ids: Array) -> Array:
	var best: Array = ids.duplicate()
	var best_repeats := INF
	for attempt in 24:
		var order: Array = ids.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := _rules.rng.randi_range(0, i)
			var swap: int = order[i]
			order[i] = order[j]
			order[j] = swap
		var repeats := 0
		for i in range(0, order.size(), 2):
			repeats += _met.get(_pair_key(order[i], order[i + 1] if i + 1 < order.size() else CPU), 0)
		if repeats < best_repeats:
			best = order
			best_repeats = repeats
		if repeats == 0:
			break
	return best


func _pair_key(a: int, b: int) -> String:
	return "%d-%d" % [mini(a, b), maxi(a, b)]


func _server_battle_tick() -> void:
	var packs: Array = []
	var events: Array = []
	var finished: Array[int] = []
	var running := 0
	_battle_clock += Battle.TICK
	for i in _battles.size():
		var entry: Dictionary = _battles[i]
		var battle: Battle = entry["battle"]
		battle.step()
		packs.append(battle.pack())
		events.append(battle.take_events())
		if not battle.is_done():
			running += 1
		elif entry["done_at"] < 0.0:
			entry["done_at"] = _battle_clock
			finished.append(i)
	# Jeder bekommt nur den Kampf, den er ansieht (mit 12 Spielern sonst sechsmal so viel)
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			var view := _server_view(peer)
			rpc_id(peer, &"_rpc_tick", view, packs[view], events[view])
	if not NetworkManager.is_dedicated_server():
		var view := _server_view(local_id())
		_rpc_tick(view, packs[view], events[view])
	for i in finished:
		_broadcast(&"_rpc_battle_done", i, (_battles[i]["battle"] as Battle).winner(), running)
	if running == 0:
		_server_end_battle()


## Welchen Kampf jemand sieht: den eigenen (Zuschauer den des ersten Spielers, _owner), danach einen, der
## noch läuft.
func _server_view(peer: int) -> int:
	var who := peer if players.has(peer) else (players[0] if not players.is_empty() else 0)
	var own := 0
	for i in _battles.size():
		if who in [_battles[i]["a"], _battles[i]["b"]]:
			own = i
	var done_at: float = _battles[own]["done_at"]
	if done_at < 0.0 or _battle_clock < done_at + WATCH_AFTER:
		return own
	var latest := own
	for i in _battles.size():
		if _battles[i]["done_at"] < 0.0:
			return i
		if _battles[i]["done_at"] > _battles[latest]["done_at"]:
			latest = i
	return latest # alle vorbei: beim zuletzt gezeigten bleiben


func _server_end_battle() -> void:
	var results: Array = []
	for entry: Dictionary in _battles:
		var battle: Battle = entry["battle"]
		var winner := battle.winner()
		for side in 2:
			var id: int = entry["a"] if side == 0 else entry["b"]
			if id == CPU or not _wins.has(id) or _left.has(id):
				continue
			if winner == side:
				_wins[id] += WIN_POINTS[_round]
			elif winner == 2 and battle.has_units(side): # mit leerem Brett gibt es nichts
				_wins[id] += WIN_POINTS[_round] / 2
			_damage[id] += roundi(battle.dealt[side])
		results.append([entry["a"], entry["b"], winner, battle.best_unit(0), battle.best_unit(1)])
		NetworkManager.log_info("Mongo-Taktik Kampf: %s gegen %s, %s (%.1f s)" % [_name_or_cpu(entry["a"]),
				_name_or_cpu(entry["b"]), "unentschieden" if winner == 2 else _name_or_cpu(entry["a" if winner == 0 else "b"]) + " gewinnt",
				battle.time])
	_broadcast(&"_rpc_results", results, _wins, _damage)
	_broadcast(&"_rpc_stage", Stage.RESULT, _round, RESULT_TIME)


func _final_scores() -> Dictionary:
	var scores := {}
	for id in players:
		scores[id] = -1.0 if _left.has(id) else _wins.get(id, 0) * 100000.0 + _damage.get(id, 0)
	return scores


func _server_end() -> void:
	var text := PackedStringArray()
	for id in players:
		text.append("%s %d (%d Schaden)" % [get_player_name(id), _wins.get(id, 0), _damage.get(id, 0)])
	NetworkManager.log_info("Mongo-Taktik: Endstand " + ", ".join(text))
	_broadcast(&"_rpc_stage", Stage.OVER, _round, 0.0)
	finish(make_ranking(_final_scores()))


# --- Server: Eingaben -----------------------------------------------------------------

func _shop_player(id: int) -> Rules.Player:
	if _rules == null or _stage != Stage.SHOP or not _rules.players.has(id):
		return null
	var p: Rules.Player = _rules.players[id]
	return null if p.ready else p


@rpc("any_peer", "call_remote", "reliable")
func _rpc_buy(index: int) -> void:
	var id := get_sender_id()
	if _shop_player(id) and _rules.buy(id, index) != 0:
		_send_own(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_reroll() -> void:
	var id := get_sender_id()
	if _shop_player(id) and _rules.reroll(id):
		_send_own(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_sell(uid: int) -> void:
	var id := get_sender_id()
	if _shop_player(id) and _rules.sell(id, uid) > 0:
		_send_own(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_move(uid: int, slot: int) -> void:
	var id := get_sender_id()
	if _shop_player(id):
		_rules.move(id, uid, slot)
		_send_own(id) # auch bei Ablehnung: Figur springt zurück


@rpc("any_peer", "call_remote", "reliable")
func _rpc_perk(index: int) -> void:
	var id := get_sender_id()
	if _shop_player(id) and _rules.choose_perk(id, index):
		_send_own(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready(on: bool) -> void:
	var id := get_sender_id()
	if _rules == null or _stage != Stage.SHOP or not _rules.players.has(id) or _rules.players[id].ready == on:
		return # auch zu spät: der Kampf läuft schon
	_rules.players[id].ready = on
	_send_own(id)
	var ids: Array = _rules.players.keys().filter(func(other: int) -> bool: return _rules.players[other].ready)
	_broadcast(&"_rpc_ready_list", ids)
	if on:
		_server_check_ready()
	elif _skipped > 0.0: # alle waren bereit: Die übersprungene Zeit läuft weiter
		_time_left += _skipped
		_skipped = 0.0
		_broadcast(&"_rpc_stage", Stage.SHOP, _round, _time_left)


func _send_own(id: int) -> void:
	_send_private(id, &"_rpc_own", _rules.state_of(id))


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


## Server -> alle (auch sich selbst, für den Host und die eigene Buchführung).
func _broadcast(method: StringName, ...args: Array) -> void:
	callv(method, args)
	callv("rpc_clients", [method] + args)


# --- Clients: Ablauf ------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_stage(stage: int, index: int, time_left: float) -> void:
	var was := _stage
	_stage = stage as Stage
	_round = index
	_time_left = time_left
	if was != _stage:
		_phase_total = time_left
		_bought_enough = false
		_wish = []
		_hud.show_alert("")
	if _scenery:
		_scenery.set_round(index)
	if _stage == Stage.SHOP and was != Stage.SHOP:
		_clear_battle()
		_mvp_text = ""
		if index == 0: # später steht oben die Auswahl der Fundstücke
			_hud.show_banner("Helden kaufen und aufstellen!", Color.WHITE, 2.5)
		Sfx.play("frage", -8.0, 0.0, self)
		_place_commanders()
	elif _stage == Stage.BATTLE:
		_cancel_drag()
		_selected = 0
		Sfx.play("gong", -8.0, 0.0, self)
	elif _stage == Stage.OVER:
		_show_final()
	_place_boost_tiles(_my.get("boost", -1))
	_refresh_shop_figures()
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_own(state: Dictionary) -> void:
	var had: Dictionary = _my.get("units", {})
	_my = state
	for uid: int in _my.get("units", {}):
		if had.has(uid) and _my["units"][uid][1] > had[uid][1]:
			_celebrate_merge(_my["units"][uid])
	_place_boost_tiles(_my.get("boost", -1))
	if _selected != 0 and not _my.get("units", {}).has(_selected):
		_selected = 0
	if _my.get("ready", false): # nichts bleibt in der Hand
		_drag = 0
		_selected = 0
	_refresh_shop_figures()
	_refresh_hud()
	_check_wish()


@rpc("authority", "call_remote", "reliable")
func _rpc_ready_list(ids: Array) -> void:
	_ready_ids = ids
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_battles(arenas: Array) -> void:
	_arenas = arenas
	_view = 0 if not arenas.is_empty() else -1
	_view_side = 0
	for i in arenas.size():
		if arenas[i][0] == _owner or arenas[i][1] == _owner:
			_view = i
			_view_side = 0 if arenas[i][0] == _owner else 1
	_own_done = false
	_running = arenas.size()
	_build_battle_figures()
	_place_commanders()
	if _view >= 0:
		_show_rival(arenas[_view][1 - _view_side])
		if is_participant():
			_hud.show_versus(_versus_side(_view_side), _versus_side(1 - _view_side))
			Sfx.play("tung_schlag", -10.0, 0.0, self)


## Eine Seite des gezeigten Kampfs für die Ansage: Name, Farbe, aktive Banden und Fundstücke.
func _versus_side(side: int) -> Array:
	var id: int = _arenas[_view][side]
	return [_shown_name(id), CPU_COLOR if id == CPU else NetworkManager.get_player_color(id), _strengths(side)]


## Kennungen der Banden mit Bonus und der Fundstücke einer Seite im gezeigten Kampf.
func _strengths(side: int) -> Array:
	var types: Array = []
	for entry: Array in _arenas[_view][2]:
		if entry[1] == side:
			types.append(entry[2])
	var counts := Rules.Units.band_counts(types)
	return Rules.Units.BANDS.filter(func(band: String) -> bool: return counts[band] >= 2) + _arenas[_view][3 + side]


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_tick(index: int, pack: PackedFloat32Array, events: Array) -> void:
	if _stage != Stage.BATTLE or index < 0 or index >= _arenas.size() \
			or pack.size() != _arenas[index][2].size() * Battle.PACK:
		return
	if index != _view:
		_watch(index)
	var roster: Array = _arenas[_view][2]
	var meter: Array = []
	for i in roster.size():
		var fig: Dictionary = _battle_figures.get(roster[i][0], {})
		if fig.is_empty():
			continue
		var at := i * Battle.PACK
		if not (fig["to"] as Vector3).is_finite():
			# Erster Stand (Beginn oder gerade zu diesem Kampf gewechselt): Was vorher war, ist weder Schaden
			# noch Heilung, und wer schon gefallen ist, zerspringt nicht noch einmal
			fig["lag"] = pack[at + 2]
			if int(pack[at + 5]) == Battle.State.DEAD:
				(fig["node"] as Node3D).visible = false
				fig["gone"] = true
		elif not fig["gone"]: # ein frisch gebauter Roboter wurde nicht geheilt
			fig["pending"] += (pack[at + 2] + pack[at + 3] - fig["hp"] - fig["shield"]) * roster[i][5]
		fig["to"] = Vector3(pack[at], 0.0, pack[at + 1])
		fig["hp"] = pack[at + 2]
		fig["shield"] = pack[at + 3]
		fig["mana"] = pack[at + 4]
		fig["state"] = int(pack[at + 5])
		var target := int(pack[at + 7])
		fig["target"] = roster[target][0] if target >= 0 and target < roster.size() else 0
		var attacks := int(pack[at + 6])
		if attacks > fig["attacks"]:
			fig["attacks"] = attacks
			_show_attack(fig, roster[i][2])
		if roster[i][1] == _view_side and fig["state"] != Battle.State.WAITING:
			meter.append([roster[i][0], roster[i][2], roster[i][3], pack[at + 8], fig["state"] != Battle.State.DEAD])
	_hud.set_meter(meter)
	for event: Array in events:
		_show_event(event)


## Der eigene Kampf ist vorbei: einen anderen ansehen. In der Mitte stehen dann dessen Spieler, die
## eigene Figur solange am Brett des Spielers, der ihren Platz einnimmt.
func _watch(index: int) -> void:
	_view = index
	_view_side = 1 if _arenas[index][1] == _owner else 0
	_build_battle_figures()
	_place_commanders()
	var near: int = _arenas[index][_view_side]
	if near != _owner and _commanders.has(near) and _commanders.has(_owner):
		_commanders[near].position = HOME_SPOT
		_commanders[_owner].position = _homes[near] + HOME_SPOT
	_show_rival(_arenas[index][1 - _view_side])
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_battle_done(index: int, winner: int, running: int) -> void:
	_running = running
	if index < 0 or index >= _arenas.size():
		return
	for side in 2:
		var id: int = _arenas[index][side]
		var commander: Character = (_cpu_commander if _rival == CPU else null) if id == CPU else _commanders.get(id)
		if commander:
			commander.anim = "cheer" if winner == side else ("idle" if winner == 2 else "crouch")
	if _scenery and index == _view:
		_scenery.cheer()
	if index == _view:
		for entry: Array in _arenas[index][2]: # wer noch steht, jubelt
			if entry[1] == winner and _battle_figures.has(entry[0]):
				_battle_figures[entry[0]]["cheer"] = true
	var mine: int = _arenas[index].slice(0, 2).find(local_id())
	if mine >= 0:
		_own_done = true
		_round_results[_round] = 1 if winner == mine else (3 if winner == 2 else 2)
		var other := _shown_name(_arenas[index][1 - mine])
		if winner == mine:
			_hud.show_banner(tr("Sieg gegen %s! +%d") % [other, WIN_POINTS[_round]], Color(0.5, 1.0, 0.5))
			_hud.celebrate()
			Sfx.play("jubel", -8.0, 0.0, self)
		elif winner == 2:
			_hud.show_banner(tr("Unentschieden gegen %s") % other, Color(1.0, 0.9, 0.5))
		else:
			_hud.show_banner(tr("Niederlage gegen %s") % other, Color(1.0, 0.5, 0.45))
			Sfx.play("daneben", -8.0, 0.0, self)
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_results(results: Array, wins: Dictionary, damage: Dictionary) -> void:
	_wins = wins
	_damage = damage
	for result: Array in results:
		for side in 2:
			if result[side] == _owner and not result[3 + side].is_empty():
				var best: Array = result[3 + side]
				_mvp_text = tr("Held des Kampfs: %s %s mit %d Schaden") % [tr(Rules.def_of(best[0]).display_name), Rules.stars(best[1]), best[2]]
	_refresh_hud()


func _show_final() -> void:
	var best := -1
	for id: int in _wins:
		best = maxi(best, _wins[id])
	for id: int in _commanders:
		_commanders[id].anim = "cheer" if _wins.get(id, 0) == best else "idle"
	if _scenery:
		_scenery.cheer(5.0)
	if _wins.has(local_id()):
		_hud.show_banner(tr("Endstand: %d Siegpunkte") % _wins[local_id()], Color.WHITE, 5.0)


## Derselbe Name zum Anzeigen, in der eigenen Sprache (_name_or_cpu ist fürs Log).
func _shown_name(id: int) -> String:
	return tr(CPU_NAME) if id == CPU else get_player_name(id)


func _name_or_cpu(id: int) -> String:
	return CPU_NAME if id == CPU else get_player_name(id)


# --- Clients: Eingaben ----------------------------------------------------------------

func _can_shop() -> bool:
	return _stage == Stage.SHOP and is_participant() and not _my.is_empty() and not _my.get("ready", false)


## „Bereit“ geht auch wieder zurück, solange eingekauft wird.
func _can_ready() -> bool:
	return _stage == Stage.SHOP and is_participant() and not _my.is_empty()


## Schickt den gewünschten Zustand, nicht nur „umschalten“: So verdreht auch eine langsame Leitung nichts.
func _toggle_ready() -> void:
	var now := Time.get_ticks_msec()
	if not _can_ready() or now - _ready_at < READY_PAUSE:
		return
	_ready_at = now
	Sfx.play("druck", -14.0, 0.05, self)
	rpc_server(&"_rpc_ready", not _my.get("ready", false))


## Held auf einen Platz stellen (ziehen, klicken oder Controller).
func _request_move(uid: int, slot: int) -> void:
	_wish = [uid, slot] if _needs_place(uid, slot) else []
	_request(&"_rpc_move", uid, slot)


## Braucht der Zug einen weiteren Platz auf dem Brett? Tauschen und Umstellen nicht.
func _needs_place(uid: int, slot: int) -> bool:
	var unit: Array = _my.get("units", {}).get(uid, [])
	return not unit.is_empty() and Rules.is_board(slot) and not Rules.is_board(unit[2]) and _unit_at(slot) == 0


## Der Server hat geantwortet: Steht der Held noch auf der Bank und ist das Brett voll, sagen warum.
func _check_wish() -> void:
	if _wish.is_empty() or not _needs_place(_wish[0], _wish[1]):
		_wish = []
	elif _board_types().size() >= _my["limit"]:
		_wish = []
		_hud.warn_full()
		Sfx.play("falsch", -12.0, 0.0, self)


## Die eigenen Helden auf dem Brett (Typen), in der Reihenfolge, in der sie gekauft wurden.
func _board_types() -> Array:
	return _my.get("units", {}).values().filter(func(unit: Array) -> bool: return Rules.is_board(unit[2])).map(func(unit: Array) -> String: return unit[0])


func _request(method: StringName, ...args: Array) -> void:
	if not _can_shop():
		return
	Sfx.play("druck", -14.0, 0.05, self)
	callv("rpc_server", [method] + args)


func _request_sell() -> void:
	if _selected != 0:
		_request(&"_rpc_sell", _selected)
		_selected = 0


func _unhandled_input(event: InputEvent) -> void:
	if not _can_shop() or not (event is InputEventMouseButton):
		return
	var point: Vector2 = (event as InputEventMouseButton).position
	if _hud.blocks(point):
		return
	if event.is_action_pressed("primary"):
		var slot := _slot_at(point)
		var uid := _unit_at(slot)
		if uid != 0:
			_drag = uid
			_drag_from = slot
		elif _selected != 0 and slot >= 0:
			_request_move(_selected, slot)
			_selected = 0
		else:
			_selected = 0
		_refresh_hud()
	elif event.is_action_released("primary") and _drag != 0:
		var slot := _slot_at(point)
		var uid := _drag
		_drag = 0
		if slot == _drag_from or slot < 0:
			_selected = 0 if _selected == uid else uid # Klick: auswählen
		else:
			_selected = 0
			_request_move(uid, slot)
		_refresh_shop_figures()
		_refresh_hud()
	elif event.is_action_pressed("aim"):
		_cancel_drag()
		_selected = 0
		_refresh_hud()


## Controller: Platz gewählt. Erst einen Helden nehmen, dann den Platz, auf den er soll (steht dort einer, tauschen sie).
func _pick_slot(slot: int) -> void:
	if not _can_shop():
		return
	var uid := _unit_at(slot)
	if _selected != 0 and uid != _selected:
		_request_move(_selected, slot)
		_selected = 0
	else:
		_selected = uid if _selected == 0 else 0
	_refresh_shop_figures()
	_refresh_hud()


func _update_fields() -> void:
	var fields := _hud.fields
	_hud.set_pad(_can_ready() and GameManager.phase == GameManager.Phase.PLAYING)
	fields.visible = MenuPad.pad() >= 0 and _can_shop()
	if fields.visible:
		fields.place(_camera, _slot_position, CELL * 0.5)
	# Links neben der Bank, unter der eigenen Figur: Dort liegt nichts, was man anklickt
	var corner := _camera.unproject_position(Vector3(_bench_x(0) - CELL * 0.5, 0.0, HOME_SPOT.z + 0.75))
	corner.x = _camera.unproject_position(_slot_position(0) + Vector3(-CELL * 0.5, 0.0, CELL * 0.5)).x - 10.0
	_hud.place_places(_can_ready(), corner)


# --- Führung für Neulinge -------------------------------------------------------------

## Beim Einkaufen drei Schritte zum Abhaken: kaufen, aufs Brett ziehen, „Bereit“; ein Zeiger zeigt, wo. Bis man einmal bereit war.
func _update_guide() -> void:
	if not _guiding:
		return
	if _my.get("ready", false):
		_guiding = false
		GameHelp.mark_seen(GUIDE_KEY)
	# Vor Runde 2 und 3 kommt erst die Auswahl des Fundstücks, sie erklärt sich selbst
	if not _guiding or not _can_shop() or not (_my.get("offer", []) as Array).is_empty():
		_hud.steps.visible = false
		_help.point_off()
		_help.step("")
		return
	var units: Dictionary = _my["units"]
	var limit: int = _my["limit"]
	var card := _hud.affordable_card()
	_bought_enough = _bought_enough or units.size() >= limit or (card == null and not units.is_empty())
	var bench := 0
	var placed := _board_types().size()
	for uid: int in units:
		if Rules.is_board(units[uid][2]):
			continue
		if bench == 0 or units[uid][2] < units[bench][2]:
			bench = uid
	# Aufgestellt ist genug, wenn das Brett voll ist oder keiner mehr auf der Bank sitzt
	_hud.steps.show_steps(mini(units.size(), limit), placed, limit, [_bought_enough, placed >= limit or (placed > 0 and bench == 0), false])
	_help.step("Controller: {primary} nimmt den Helden, dann den Platz wählen" if MenuPad.pad() >= 0 and _hud.steps.current() == 1 else "") # loc
	match _hud.steps.current():
		0:
			if card == null or _hud.is_hovering(): # dann steht über dem Laden, was der Held kann
				_help.point_off()
			else:
				_help.point_at(card)
		1:
			if bench == 0:
				_help.point_off()
				return
			var goal := _camera.unproject_position(_slot_position(_guide_slot(units[bench][0])))
			_help.point(goal, "", _camera.unproject_position(_slot_position(units[bench][2])) if _drag == 0 else Vector2.INF)
		_:
			_help.point_at(_hud.ready_button())


## Wohin der nächste Held soll: der erste aufs Kraftfeld, dort ist er stärker, die anderen in die Mitte, Nahkämpfer nach
## vorn (wie Rules.auto_fill).
func _guide_slot(type: String) -> int:
	var boost: int = _my.get("boost", -1)
	if Rules.is_board(boost) and _unit_at(boost) == 0:
		return boost
	for row: int in ([0, 1, 2] if Rules.is_melee(type) else [2, 1, 0]):
		for col: int in [3, 2, 4, 1, 5, 0, 6]:
			if _unit_at(Rules.board_slot(col, row)) == 0:
				return Rules.board_slot(col, row)
	return Rules.board_slot(Rules.COLS / 2, 0)


func _cancel_drag() -> void:
	_drag = 0
	_refresh_shop_figures()


func _unit_at(slot: int) -> int:
	if slot < 0:
		return 0
	var units: Dictionary = _my.get("units", {})
	for uid: int in units:
		if units[uid][2] == slot:
			return uid
	return 0


## Platz unter dem Mauszeiger (Bank oder eigene Brett-Hälfte), sonst -1.
func _slot_at(point: Vector2) -> int:
	var ground := _ground_at(point)
	if not ground.is_finite():
		return -1
	var col := floori(ground.x / CELL + Rules.COLS * 0.5)
	if col < 0 or col >= Rules.COLS:
		return -1
	if absf(ground.z - BENCH_Z) <= CELL * 0.5:
		return col
	var row := floori(ground.z / CELL)
	if row >= 0 and row < Rules.ROWS:
		return Rules.board_slot(col, row)
	return -1


func _ground_at(point: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(point)
	var dir := _camera.project_ray_normal(point)
	if absf(dir.y) < 0.001:
		return Vector3.INF
	var hit := origin + dir * (-origin.y / dir.y)
	return hit


# --- Anzeige: Bretter, Spielerfiguren, Einheiten ------------------------------------

func _build_board() -> void:
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(BOARD_GAP * 14.0, 0.2, 60.0)
	_add_box(self, floor_mesh, Vector3(0.0, -0.12, 0.0), Color(0.24, 0.32, 0.22), SurfaceMaterial.Kind.GRASS)
	var tile := BoxMesh.new()
	tile.size = Vector3(CELL - 0.08, 0.1, CELL - 0.08)
	for side in 2:
		for row in Rules.ROWS:
			for col in Rules.COLS:
				var pos := Battle.cell_position(col, row, side)
				var light := (col + row) % 2 == 0
				var color := Color(0.52, 0.6, 0.72) if side == 0 else Color(0.62, 0.48, 0.46)
				_add_box(_board, tile, Vector3(pos.x, 0.0, pos.y), color.darkened(0.0 if light else 0.15), SurfaceMaterial.Kind.STONE)
	var edge := BoxMesh.new()
	edge.size = Vector3(Rules.COLS * CELL + 0.4, 0.14, 0.12)
	_add_box(_board, edge, Vector3.ZERO, Color(0.9, 0.85, 0.6), SurfaceMaterial.Kind.PLASTER)
	var bench_tile := BoxMesh.new()
	bench_tile.size = Vector3(CELL - 0.12, 0.16, CELL - 0.3)
	for col in Rules.BENCH:
		_add_box(_bench, bench_tile, Vector3(_bench_x(col), 0.0, BENCH_Z), Color(0.5, 0.34, 0.2), SurfaceMaterial.Kind.WOOD)
	# Kraftfeld: leuchtende Platte mit Stern, eine je Bretthälfte (steht jede Runde woanders)
	for side in 2:
		var glow := BoxMesh.new()
		glow.size = Vector3(CELL - 0.12, 0.04, CELL - 0.12)
		var field := MeshInstance3D.new()
		field.mesh = glow
		field.material_override = _unshaded(Color(1.0, 0.72, 0.15))
		field.visible = false
		add_child(field)
		if _icons.has(Icons.BOOST):
			var star := MeshInstance3D.new()
			var quad := PlaneMesh.new()
			quad.size = Vector2.ONE * CELL * 0.8
			star.mesh = quad
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_texture = _icons[Icons.BOOST]
			star.material_override = mat
			star.position.y = 0.03
			field.add_child(star)
		_boost_tiles.append(field)
	# Markierung unter der Maus beim Ziehen
	_cursor = MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(CELL - 0.1, 0.04, CELL - 0.1)
	_cursor.mesh = plane
	_cursor.material_override = _unshaded(Color(1.0, 0.9, 0.3))
	_cursor.visible = false
	add_child(_cursor)
	for color in [Color(0.1, 0.1, 0.1), Color(0.3, 0.95, 0.35), Color(1.0, 0.35, 0.3), Color(0.35, 0.65, 1.0), Color(0.95, 0.95, 0.95), Color(1.0, 0.85, 0.55)]:
		_bar_mats.append(_unshaded(color))


## Bretter der anderen (schlicht: zwei Hälften, Bank, Rand) und alle Spielerfiguren daneben.
func _build_players(ids: Array[int]) -> void:
	var others: Array[int] = []
	for id in ids:
		if id != _owner:
			others.append(id)
	_homes[_owner] = Vector3.ZERO
	for i in others.size():
		# abwechselnd rechts und links, immer weiter nach außen
		_homes[others[i]] = Vector3((i / 2 + 1) * BOARD_GAP * (1.0 if i % 2 == 0 else -1.0), 0.0, 0.0)
		_build_side_board(_homes[others[i]])
	for id in ids:
		var character: Character = CharacterScene.instantiate()
		_players_node.add_child(character)
		character.setup_for_player(id)
		_commanders[id] = character
		_add_pad(_homes.get(id, Vector3.ZERO) + HOME_SPOT, NetworkManager.get_player_color(id))
	_rival_pad = _add_pad(RIVAL_SPOT, PAD_IDLE)
	_place_commanders()


func _build_side_board(origin: Vector3) -> void:
	var width := Rules.COLS * CELL
	var depth := Rules.ROWS * CELL
	var half := BoxMesh.new()
	half.size = Vector3(width - 0.08, 0.1, depth - 0.08)
	_add_box(_players_node, half, origin + Vector3(0.0, 0.0, depth * 0.5), Color(0.5, 0.58, 0.7), SurfaceMaterial.Kind.STONE)
	_add_box(_players_node, half, origin + Vector3(0.0, 0.0, -depth * 0.5), Color(0.6, 0.47, 0.45), SurfaceMaterial.Kind.STONE)
	var edge := BoxMesh.new()
	edge.size = Vector3(width + 0.4, 0.14, 0.12)
	_add_box(_players_node, edge, origin, Color(0.9, 0.85, 0.6), SurfaceMaterial.Kind.PLASTER)
	var bench := BoxMesh.new()
	bench.size = Vector3(Rules.BENCH * CELL - 0.12, 0.16, CELL - 0.3)
	_add_box(_players_node, bench, origin + Vector3(0.0, 0.0, BENCH_Z), Color(0.5, 0.34, 0.2), SurfaceMaterial.Kind.WOOD)


## Runder Fleck am Boden, auf dem eine Spielerfigur steht (in ihrer Farbe).
func _add_pad(pos: Vector3, color: Color) -> StandardMaterial3D:
	var pad := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.7
	mesh.bottom_radius = 0.7
	mesh.height = 0.08
	mesh.radial_segments = 24
	pad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	pad.material_override = mat
	pad.position = pos + Vector3.UP * 0.02
	_players_node.add_child(pad)
	return mat


## Alle Figuren zurück an ihr eigenes Brett; gegenüber steht niemand.
func _place_commanders() -> void:
	for id: int in _commanders:
		var character: Character = _commanders[id]
		character.position = _homes.get(id, Vector3.ZERO) + HOME_SPOT
		character.rotation.y = HOME_FACING
		character.anim = "idle"
	if _cpu_commander:
		_cpu_commander.visible = false
	_rival = NO_RIVAL
	if _rival_pad:
		_rival_pad.albedo_color = PAD_IDLE


## Der Gegner im gezeigten Kampf tritt auf die andere Seite des mittleren Bretts.
func _show_rival(id: int) -> void:
	var character: Character
	if id == CPU:
		if _cpu_commander == null:
			_cpu_commander = CharacterScene.instantiate()
			_players_node.add_child(_cpu_commander)
			_cpu_commander.set_color(CPU_COLOR)
			_cpu_commander.set_display_name(tr(CPU_NAME))
		character = _cpu_commander
	else:
		character = _commanders.get(id)
	if character == null:
		return
	if _rival != NO_RIVAL and _rival != id and _commanders.has(_rival): # vorheriger zurück ans eigene Brett
		_commanders[_rival].position = _homes.get(_rival, Vector3.ZERO) + HOME_SPOT
		_commanders[_rival].rotation.y = HOME_FACING
	if _cpu_commander and id != CPU:
		_cpu_commander.visible = false
	_rival = id
	character.visible = true
	character.position = RIVAL_SPOT
	character.rotation.y = RIVAL_FACING
	character.anim = "idle"
	_rival_pad.albedo_color = CPU_COLOR if id == CPU else NetworkManager.get_player_color(id)


func _bench_x(col: int) -> float:
	return (col - (Rules.BENCH - 1) * 0.5) * CELL


## Ort eines Platzes beim Einkaufen (eigene Seite unten).
func _slot_position(slot: int) -> Vector3:
	if Rules.is_board(slot):
		var pos := Battle.cell_position(Rules.slot_col(slot), Rules.slot_row(slot), 0)
		return Vector3(pos.x, 0.05, pos.y)
	return Vector3(_bench_x(slot), 0.08, BENCH_Z)


func _place_boost_tiles(slot: int) -> void:
	for side in _boost_tiles.size():
		# die gegnerische Hälfte erst im Kampf: Beim Einkaufen kann man dort nichts hinstellen
		_boost_tiles[side].visible = Rules.is_board(slot) and (side == 0 or _stage != Stage.SHOP)
		if Rules.is_board(slot):
			var pos := Battle.cell_position(Rules.slot_col(slot), Rules.slot_row(slot), side)
			_boost_tiles[side].position = Vector3(pos.x, 0.05, pos.y)


func _make_figure(parent: Node3D, type: String, star: int, giant := false) -> Character:
	var def := Rules.def_of(type)
	var character: Character = CharacterScene.instantiate()
	parent.add_child(character)
	character.set_color(def.color)
	# Über dem Kopf nur die Sterne (Namen würden sich auf dem kleinen Brett überdecken);
	# wer wer ist, zeigen Farbe und Ausrüstung, beim Anklicken die Beschreibung.
	character.set_display_name(Rules.stars(star))
	character.scale = Vector3.ONE * (0.8 + 0.1 * star) * (GIANT_SCALE if giant else 1.0) * (0.85 if type == Rules.Units.ROBOT else 1.0)
	Gear.attach(character, type)
	if _icon_mats.has(type):
		var icon := MeshInstance3D.new()
		icon.name = "Icon"
		icon.mesh = _icon_mesh
		icon.material_override = _icon_mats[type]
		icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		icon.position = Vector3.UP * ICON_HEIGHT / character.scale.y # gleiche Höhe für alle Sterne
		character.add_child(icon)
	return character


## Symbole und ihre Materialien (Billboard, durchsichtig) gleich beim Laden: neue Material-Varianten
## mitten im Spiel lassen unter Windows das Bild stocken (siehe core/shader_warmup.gd).
func _build_icons() -> void:
	_icons = Icons.make_all()
	_icon_mesh = QuadMesh.new()
	_icon_mesh.size = Vector2.ONE * ICON_SIZE
	for type: String in _icons:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.albedo_texture = _icons[type]
		_icon_mats[type] = mat


## Eigene Einheiten auf Bank und Brett (beim Kampf nur die Bank; das Brett zeigt den Kampf).
func _refresh_shop_figures() -> void:
	if NetworkManager.is_dedicated_server():
		return
	var units: Dictionary = _my.get("units", {}) if is_participant() else {}
	for uid: int in _shop_figures.keys():
		var unit: Array = units.get(uid, [])
		var shown := not unit.is_empty() and (_stage == Stage.SHOP or not Rules.is_board(unit[2]))
		if not shown or _shop_figures[uid].get_meta("star") != unit[1]:
			_shop_figures[uid].queue_free()
			_shop_figures.erase(uid)
	for uid: int in units:
		var unit: Array = units[uid]
		if _stage != Stage.SHOP and Rules.is_board(unit[2]):
			continue
		if not _shop_figures.has(uid):
			var character := _make_figure(self, unit[0], unit[1])
			character.set_meta("star", unit[1])
			character.set_team_color(OWN_TEAM)
			_shop_figures[uid] = character
			_pop_in(character)
		var figure: Character = _shop_figures[uid]
		if uid != _drag:
			figure.position = _slot_position(unit[2])
			figure.rotation.y = 0.0
		figure.set_glow(Color(1.0, 0.85, 0.3), 0.6 if uid == _selected else 0.0)


## Drei gleiche sind verschmolzen: kurz feiern.
func _celebrate_merge(unit: Array) -> void:
	if NetworkManager.is_dedicated_server() or _stage != Stage.SHOP:
		return
	var pos := _slot_position(unit[2])
	Fx.ring(self, pos, 1.1, Color(1.0, 0.8, 0.25), true)
	Fx.shout(self, pos + Vector3.UP * 2.6, "%s!" % Rules.stars(unit[1]), Color(1.0, 0.8, 0.25))
	Sfx.play("fund", -8.0, 0.0, self)


## Neue Figur ploppt auf (gekauft, verschmolzen).
func _pop_in(figure: Node3D) -> void:
	var full := figure.scale
	figure.scale = full * 0.3
	figure.create_tween().tween_property(figure, "scale", full, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_drag() -> void:
	if _cursor == null:
		return
	_cursor.visible = false
	if _drag == 0 or not _shop_figures.has(_drag) or not _can_shop():
		return
	var point := get_viewport().get_mouse_position()
	var ground := _ground_at(point)
	if ground.is_finite():
		_shop_figures[_drag].position = Vector3(ground.x, 0.5, ground.z)
	var slot := _slot_at(point)
	if slot >= 0:
		_cursor.visible = true
		_cursor.position = _slot_position(slot) + Vector3.UP * 0.04


func _clear_battle() -> void:
	_hud.set_meter([])
	for fig: Dictionary in _battle_figures.values():
		fig["node"].queue_free()
	_battle_figures.clear()
	_arena.rotation.y = 0.0


func _build_battle_figures() -> void:
	_clear_battle()
	if NetworkManager.is_dedicated_server() or _view < 0:
		return
	_arena.rotation.y = PI if _view_side == 1 else 0.0
	var hen_sides := [false, false] # hat der Gegner einen Gaukler? Dann Hühner gleich mitbauen
	for entry: Array in _arenas[_view][2]:
		if entry[2] == "gaukler":
			hen_sides[1 - entry[1]] = true
	for entry: Array in _arenas[_view][2]:
		var character := _make_figure(_arena, entry[2], entry[3], entry[4])
		character.set_team_color(OWN_TEAM if entry[1] == _view_side else ENEMY_TEAM)
		var bar := Node3D.new()
		character.add_child(bar)
		bar.position = Vector3(0.0, 2.55, 0.0)
		# Jedes Stück in einer eigenen Tiefe (z, Kamera bei +z): Lagen sie in derselben Ebene wie
		# der dunkle Hintergrund, flackerten die Balken ständig (Z-Fighting).
		var back := _bar_piece(bar, 0, Vector3(1.0, 0.16, 0.04), 0.0, BAR_DEPTH_BACK)
		back.scale = Vector3(1.06, 1.3, 1.0)
		var lag := _bar_piece(bar, 5, Vector3(1.0, 0.16, 0.04), 0.0, BAR_DEPTH_LAG)
		var hp := _bar_piece(bar, 1 if entry[1] == _view_side else 2, Vector3(1.0, 0.16, 0.04), 0.0, BAR_DEPTH_FILL)
		var mana := _bar_piece(bar, 3, Vector3(1.0, 0.05, 0.04), -0.11, BAR_DEPTH_FILL)
		var shield := _bar_piece(bar, 4, Vector3(1.0, 0.05, 0.04), 0.1, BAR_DEPTH_SHIELD)
		_battle_figures[entry[0]] = { "node": character, "bar": bar, "hp_bar": hp, "mana_bar": mana, "shield_bar": shield,
				"to": Vector3.INF, "hp": 1.0, "mana": 0.0, "shield": 0.0, "state": Battle.State.ALIVE, "attacks": 0,
				"target": 0, "hen": null, "gone": false, "lag_bar": lag, "lag": 1.0, "pending": 0.0, "wait": 0.0,
				"red": 0.0, "lunge": 0.0, "leap": 0.0, "glow": 0.0, "tint": Color.WHITE, "cheer": false, "side": entry[1] }
		if hen_sides[entry[1]]:
			var hen := Gear.make_hen()
			hen.visible = false
			character.add_child(hen)
			_battle_figures[entry[0]]["hen"] = hen
	_refresh_shop_figures()


func _bar_piece(parent: Node3D, mat: int, size: Vector3, y: float, z: float) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.material_override = _bar_mats[mat]
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.position = Vector3(0.0, y, z)
	parent.add_child(piece)
	return piece


func _update_battle_figures(delta: float) -> void:
	for uid: int in _battle_figures:
		var fig: Dictionary = _battle_figures[uid]
		var node: Character = fig["node"]
		var to: Vector3 = fig["to"]
		if fig["state"] in [Battle.State.DEAD, Battle.State.WAITING]:
			if node.visible:
				node.visible = false
				if fig["state"] == Battle.State.DEAD:
					node.burst(_arena, 3.0)
			fig["gone"] = true
			fig["pending"] = 0.0
			continue
		_show_numbers(fig, delta)
		if to.is_finite():
			if fig["gone"] or node.position == Vector3.ZERO: # neu da (Beginn, frisch gebauter Roboter)
				fig["gone"] = false
				node.visible = true
				node.position = to
			var move := to - node.position
			var walking := move.length() > 0.05
			var facing := move
			if not walking and _battle_figures.has(fig["target"]):
				facing = _battle_figures[fig["target"]]["node"].position - node.position
			if facing.length() > 0.05:
				node.rotation.y = lerp_angle(node.rotation.y, atan2(-facing.x, -facing.z), minf(1.0, delta * 14.0))
			node.position = node.position.lerp(to, minf(1.0, delta * 10.0))
			node.anim = "crouch" if fig["state"] == Battle.State.STUNNED else ("run" if walking else "idle")
			if fig["cheer"]:
				node.anim = "cheer"
			_animate_body(fig, delta)
		if fig["hen"]:
			var is_hen: bool = fig["state"] == Battle.State.HEN
			(fig["hen"] as Node3D).visible = is_hen
			node.get_node("Model").visible = not is_hen
			(fig["hen"] as Node3D).position.y = absf(sin(_time_left * 9.0)) * 0.25 if is_hen else 0.0
		# Balken immer zur Kamera
		var bar: Node3D = fig["bar"]
		bar.global_basis = Basis.from_scale(Vector3(1.3, 1.0, 1.0))
		(fig["hp_bar"] as Node3D).scale.x = maxf(0.001, fig["hp"])
		(fig["hp_bar"] as Node3D).position.x = -(1.0 - fig["hp"]) * 0.5
		fig["lag"] = maxf(fig["hp"], move_toward(fig["lag"], fig["hp"], delta * 0.55))
		(fig["lag_bar"] as Node3D).scale.x = maxf(0.001, fig["lag"])
		(fig["lag_bar"] as Node3D).position.x = -(1.0 - fig["lag"]) * 0.5
		(fig["mana_bar"] as Node3D).scale.x = maxf(0.001, fig["mana"])
		(fig["mana_bar"] as Node3D).position.x = -(1.0 - fig["mana"]) * 0.5
		(fig["shield_bar"] as Node3D).visible = fig["shield"] > 0.01
		(fig["shield_bar"] as Node3D).scale.x = maxf(0.001, fig["shield"])


## Schaden und Heilung der letzten NUMBER_TIME Sekunden als Zahl über der Figur, bei Schaden wird sie kurz rot.
func _show_numbers(fig: Dictionary, delta: float) -> void:
	fig["wait"] -= delta
	if fig["wait"] > 0.0 or absf(fig["pending"]) < 8.0 or NetworkManager.is_dedicated_server():
		return
	var node: Character = fig["node"]
	var amount := roundi(absf(fig["pending"]))
	var hurt: bool = fig["pending"] < 0.0
	var big := amount >= 120
	Fx.number(_arena, node.position + Vector3.UP * 2.0, amount, (Color(1.0, 0.75, 0.3) if big else Color.WHITE) if hurt else Color(0.45, 1.0, 0.5), big)
	if hurt:
		fig["red"] = 1.0 if big else 0.6
	fig["pending"] = 0.0
	fig["wait"] = NUMBER_TIME


## Bewegung der Figur selbst: Ausfallschritt beim Hieb, Sprung (Lawine), rotes Aufblitzen, Leuchten beim Zaubern.
func _animate_body(fig: Dictionary, delta: float) -> void:
	var node: Character = fig["node"]
	fig["lunge"] = maxf(0.0, fig["lunge"] - delta * 4.0)
	fig["leap"] = maxf(0.0, fig["leap"] - delta * 2.2)
	var model: Node3D = node.get_node("Model")
	model.position = Vector3(0.0, sin(fig["leap"] * PI) * 2.4, -sin(fig["lunge"] * PI) * 0.5)
	if fig["red"] > 0.0:
		fig["red"] = maxf(0.0, fig["red"] - delta * 4.0)
		node.set_red(fig["red"] * 0.8)
	if fig["glow"] > 0.0:
		fig["glow"] = maxf(0.0, fig["glow"] - delta * 1.8)
		node.set_glow(fig["tint"], fig["glow"] * 1.4)


## Angriff: Hieb und bei Fernkämpfern ein kleines Geschoss zum Ziel.
func _show_attack(fig: Dictionary, type: String) -> void:
	var node: Character = fig["node"]
	node.strike()
	if Rules.is_melee(type):
		fig["lunge"] = 1.0
	if NetworkManager.is_dedicated_server() or Rules.is_melee(type) or not _battle_figures.has(fig["target"]):
		return
	var target: Node3D = _battle_figures[fig["target"]]["node"]
	Fx.projectile(_arena, node.position + Vector3.UP * 1.3, target.position + Vector3.UP * 1.0, Rules.def_of(type).color)


## Effekte zu den Ereignissen des Kampfs (Battle.take_events): Ring, Blitz, Angelschnur, Knall … und bei
## Fähigkeiten ihr Name über der Figur.
func _show_event(event: Array) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var pos := Vector3(event[2], 0.0, event[3])
	var radius: float = event[4]
	var color: Color = event[5]
	var caster: Dictionary = _battle_figures.get(event[1], {})
	match event[0]:
		"fall":
			Sfx.play("faellt", -16.0, 0.1, self)
			return
		"slip":
			Fx.ring(_arena, pos, radius, color, true)
			Fx.shout(_arena, pos + Vector3.UP * 2.0, "Ausgerutscht!", color)
			Sfx.play("rempler", -12.0, 0.1, self)
			return
		"cannon":
			Fx.confetti(_arena, pos, radius)
			Sfx.play("explosion", -18.0, 0.1, self)
			return
		"revive":
			Fx.ring(_arena, pos, radius, color, true)
			Fx.shout(_arena, pos + Vector3.UP * 2.4, "Steht wieder auf!", color)
			Sfx.play("item", -10.0, 0.0, self)
			return
		"boom":
			Fx.ring(_arena, pos, radius, color, true)
			Fx.splinters(_arena, pos, color, 12, radius)
			_shake = maxf(_shake, 0.6)
			Sfx.play("explosion", -14.0, 0.15, self)
		"chain":
			var points := PackedVector3Array()
			for point: Vector2 in event[6]:
				points.append(Vector3(point.x, 1.3, point.y))
			Fx.beam(_arena, points, color, 0.14)
			Sfx.play("laser", -16.0, 0.15, self)
		"hook":
			Fx.beam(_arena, PackedVector3Array([Vector3(event[6][0].x, 1.4, event[6][0].y), Vector3(event[6][1].x, 0.9, event[6][1].y)]), color, 0.08, 0.5)
			Fx.ring(_arena, pos, radius, color)
			Sfx.play("kurbel", -14.0, 0.1, self)
		"build":
			Fx.ring(_arena, pos, radius, color, true)
			Sfx.play("kammer_zu", -10.0, 0.1, self)
		"hen":
			Fx.ring(_arena, pos, radius, color, true)
			Sfx.play("verwandeln", -10.0, 0.1, self)
		_:
			_show_cast(_type_of(event[1]), pos, radius, color, caster)
	if not caster.is_empty():
		caster["glow"] = 1.0
		caster["tint"] = color
		# Mehrere Namen kurz nacheinander: jeder etwas höher, sonst liegen sie übereinander
		var now := Time.get_ticks_msec()
		_shout_level = (_shout_level + 1) % 4 if now - _shout_at < 700 else 0
		_shout_at = now
		Fx.shout(_arena, (caster["node"] as Node3D).position + Vector3.UP * (3.5 + _shout_level * 0.75), tr(Rules.signature(_type_of(event[1])).name) + "!", color)


func _type_of(uid: int) -> String:
	for entry: Array in _arenas[_view][2]:
		if entry[0] == uid:
			return entry[2]
	return "rekrut"


## Jede Fähigkeit sieht anders aus: Meteor vom Himmel, Eiszapfen, Sprung, Noten, Heilkreuze …
func _show_cast(type: String, pos: Vector3, radius: float, color: Color, caster: Dictionary) -> void:
	match type:
		"zunder":
			Fx.strike_down(_arena, pos, radius, 0.75, color)
			_shake = maxf(_shake, 0.75)
			Sfx.play("explosion", -13.0, 0.1, self)
		"schleuder":
			Fx.strike_down(_arena, pos, 1.0, 0.55, color)
			_shake = maxf(_shake, 0.45)
			Sfx.play("rempler", -10.0, 0.1, self)
		"brocken":
			if not caster.is_empty():
				caster["leap"] = 1.0
			Fx.ring(_arena, pos, radius, color, true)
			Fx.splinters(_arena, pos, color, 10, radius)
			_shake = maxf(_shake, 0.55)
			Sfx.play("landung", -8.0, 0.1, self)
		"frosti":
			Fx.icicles(_arena, pos, radius, color)
			Fx.ring(_arena, pos, radius, color, true)
			Sfx.play("eis_knackt", -10.0, 0.1, self)
		"trommler", "pflaster":
			Fx.ring(_arena, pos, radius, color, true)
			for uid: int in _battle_figures:
				var fig: Dictionary = _battle_figures[uid]
				if fig["state"] != Battle.State.DEAD and not caster.is_empty() and fig["side"] == caster["side"] and (fig["node"] as Node3D).visible:
					Fx.rising(_arena, (fig["node"] as Node3D).position + Vector3.UP, "+" if type == "pflaster" else "♪",
							Color(0.45, 1.0, 0.5) if type == "pflaster" else color, 2)
			Sfx.play("item" if type == "pflaster" else "tung_trommel", -14.0, 0.05, self)
		"saebel", "rekrut":
			Fx.splinters(_arena, pos, color, 8, 1.2)
			Fx.ring(_arena, pos, radius, color, true)
			_shake = maxf(_shake, 0.3)
			Sfx.play("tung_schlag", -14.0, 0.15, self)
		_:
			Fx.ring(_arena, pos, radius, color)
			Sfx.play("zischen", -14.0, 0.15, self)


func _unshaded(color: Color) -> StandardMaterial3D:
	return Fx.unshaded(color)


func _add_box(parent: Node3D, mesh: BoxMesh, pos: Vector3, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.material_override = SurfaceMaterial.make(color, kind)
	parent.add_child(node)
	return node


# --- Anzeige: Bildschirm ----------------------------------------------------------------

func _update_title() -> void:
	var what := ""
	match _stage:
		Stage.SHOP: what = tr("Einkaufen und aufstellen")
		Stage.BATTLE: what = _battle_text()
		Stage.RESULT: what = tr("Ergebnis")
		Stage.OVER: what = tr("Ende")
		_: what = tr("Gleich geht's los")
	var hurry := _stage == Stage.BATTLE and Battle.TIME_LIMIT - _time_left >= Battle.RAGE_FROM
	if hurry:
		what = tr("Endspurt! Alles tut mehr weh")
	_hud.set_title(what, _time_left, _phase_total if _stage in [Stage.SHOP, Stage.BATTLE] else 0.0, hurry)
	_hud.set_rounds(_round, _round_results)


## Wer gegen wen im gezeigten Kampf.
func _battle_text() -> String:
	if _rival == NO_RIVAL:
		return tr("Kampf!")
	var near := _owner
	if _view >= 0 and _view < _arenas.size() and _arenas[_view][1 - _view_side] == _rival:
		near = _arenas[_view][_view_side]
	if is_participant() and near == _owner:
		return tr("Kampf gegen %s") % _shown_name(_rival)
	return tr("%s gegen %s") % [_shown_name(near), _shown_name(_rival)]


func _refresh_hud() -> void:
	if _hud == null:
		return
	var units: Dictionary = _my.get("units", {})
	var types := _board_types()
	var on_board := types.size()
	var gold: int = _my.get("gold", 0)
	var is_ready: bool = _my.get("ready", false) and _stage == Stage.SHOP
	var limit: int = _my.get("limit", Rules.BOARD_LIMIT[0])
	_hud.set_own(gold, on_board, limit, units.size() - on_board)
	if not _my.is_empty() and _hud.set_places(types, limit) > 0:
		Sfx.play("item", -10.0, 0.0, self)
	var sell := 0
	if units.has(_selected):
		sell = Rules.sell_value(units[_selected][0], units[_selected][1])
	_hud.set_shop(_my.get("shop", []), gold, _can_shop(), sell > 0, sell, is_ready, _single_stars(units))
	_hud.set_bands(Rules.bands_on_board(units))
	_hud.set_perks(_my.get("perks", []))
	_hud.set_offer(_my.get("offer", []) if _can_shop() else [])
	_hud.set_info(_info_text(units))
	var entries: Array = []
	for id in players:
		if not _left.has(id):
			entries.append([get_player_name(id), _wins.get(id, 0), NetworkManager.get_player_color(id), id == local_id(),
					_damage.get(id, 0), _ready_ids.has(id) and _stage == Stage.SHOP])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and a[4] > b[4]))
	_hud.set_scores(entries)


## Wie viele Helden mit einem Stern man von jedem Typ hat.
func _single_stars(units: Dictionary) -> Dictionary:
	var have := {}
	for unit: Array in units.values():
		if unit[1] == 1:
			have[unit[0]] = have.get(unit[0], 0) + 1
	return have


func _info_text(units: Dictionary) -> String:
	if _stage == Stage.BATTLE and _view >= 0 and _view < _arenas.size():
		if _own_done and _running > 0:
			return tr("Dein Kampf ist vorbei, ein anderer läuft noch.") if _running == 1 \
					else tr("Dein Kampf ist vorbei, %d andere laufen noch.") % _running
		return _rival_text()
	if not is_participant():
		return tr("Du schaust zu.")
	if _stage == Stage.RESULT:
		return _mvp_text
	if _stage != Stage.SHOP:
		return ""
	if _my.get("ready", false):
		var here := players.filter(func(id: int) -> bool: return not _left.has(id))
		return tr("Warte auf andere … %d von %d bereit") % [here.filter(func(id: int) -> bool: return _ready_ids.has(id)).size(), here.size()]
	if units.has(_selected):
		return TaktikHud.unit_text(units[_selected][0], units[_selected][1])
	if _guiding: # die drei Schritte oben sagen, was dran ist
		return ""
	if units.is_empty():
		return tr("Kauf Helden im Laden! Drei gleiche verschmelzen, verschiedene aus einer Bande (links) stärken alle.")
	return tr("Zieh Helden aufs Brett, sonst stellen sie sich selbst auf. Auf dem Stern ist ein Held 30 % stärker.")


## Was der Gegner im gezeigten Kampf mitbringt: aktive Banden und Fundstücke.
func _rival_text() -> String:
	var side := 1 - _view_side
	var parts := PackedStringArray()
	for id: String in _strengths(side):
		parts.append(tr(Rules.Units.BAND_NAMES[id]) if Rules.Units.BAND_NAMES.has(id) else Rules.Perks.title(id))
	return "" if parts.is_empty() else tr("%s hat: %s") % [_shown_name(_rival), " · ".join(parts)]


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not _can_shop():
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(0.4, 0.9))
	var action := Bot.next(_my, _round, _bot_rng)
	# Ein Fehlgriff heißt nur „diesmal gezögert“ (nie gleich „Bereit“): Sonst ging der Bot mit vollem
	# Geldbeutel und leerem Brett in den Kampf (lauf_mongo_taktik, „jeder Bot stellt Helden auf“).
	if action[0] == &"_rpc_buy" and not BotLevel.hits(0.9):
		return
	_request.callv(action)
