extends Minigame
## Mongo-Taktik: ein kleiner Auto-Battler mit den Helden aus der Liga der Mongos. Drei Runden, jede
## mit Einkaufen (Laden, Bank, Aufstellung auf dem eigenen Brett) und einem Kampf, den niemand
## steuert: Die Helden laufen von selbst los, greifen an und wirken mit voller Mana ihre stärkste
## Fähigkeit. Drei gleiche Helden verschmelzen zu einem mit einem Stern mehr. Ein Sieg bringt in
## Runde 1/2/3 so viele Siegpunkte (WIN_POINTS); bei Gleichstand entscheidet der ausgeteilte Schaden.
##
## Netz: Regeln (taktik_rules.gd) und Kämpfe (taktik_battle.gd) führt allein der Server. Clients
## schicken Klicks (_rpc_buy, _rpc_move …) und bekommen ihren eigenen Stand privat (_rpc_own),
## den Ablauf (_rpc_stage), die Paarungen (_rpc_battles) und im Kampf alle TICK Sekunden die
## Einheiten aller Kämpfe (_rpc_tick). Gezeigt wird immer der eigene Kampf, eigene Seite unten.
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
const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Stage { WAIT, SHOP, BATTLE, RESULT, OVER }
const SHOP_TIME: Array[float] = [30.0, 25.0, 25.0]
const RESULT_TIME := 4.0
## Siegpunkte für einen Sieg in Runde 1, 2, 3 (unentschieden: die Hälfte).
const WIN_POINTS: Array[int] = [2, 3, 4]
## Gegner „Computer“, wenn bei ungerader Zahl einer übrig bleibt.
const CPU := 0
const CPU_NAME := "Wilde Mongos"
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
const OWN_TEAM := Color(0.35, 0.75, 1.0)
const ENEMY_TEAM := Color(1.0, 0.35, 0.3)
## Tiefe (z) der Stücke eines Lebensbalkens: dunkler Hintergrund hinten, Leben/Mana davor,
## Schild ganz vorn. Die Stücke sind 0,04 dick und überlappen sich so in keiner Fläche.
const BAR_DEPTH_BACK := -0.05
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
var _left: Dictionary = {}
var _met: Dictionary = {} # „a-b“ -> so oft schon gegeneinander gekämpft

# Anzeige
var _arenas: Array = [] # je Kampf [a, b, roster]
var _view := -1 # gezeigter Kampf
var _view_side := 0
var _shop_figures: Dictionary = {} # uid -> Character (eigene Einheiten beim Einkaufen)
var _battle_figures: Dictionary = {} # uid -> { "node", "to", "bar", "mana", "attacks" }
var _selected := 0
var _drag := 0
var _drag_from := -1
var _cursor: MeshInstance3D
var _bar_mats: Array[StandardMaterial3D] = []

# Nur Testbots
var _bot_timer := 1.5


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
	_hud = TaktikHud.new()
	_hud.icons = _icons
	_hud_layer.add_child(_hud)
	_hud.buy_pressed.connect(func(index: int) -> void: _request(&"_rpc_buy", index))
	_hud.reroll_pressed.connect(func() -> void: _request(&"_rpc_reroll"))
	_hud.sell_pressed.connect(_request_sell)
	_hud.ready_pressed.connect(func() -> void: _request(&"_rpc_ready"))
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_camera.look_at_from_position(CAMERA_POS, CAMERA_TARGET)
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
	_update_battle_figures(delta)
	_update_drag()
	_bot_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		_server_process(delta)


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
	_time_left = minf(_time_left, 0.5)
	_broadcast(&"_rpc_stage", Stage.SHOP, _round, _time_left)


func _server_begin_battle() -> void:
	var ids: Array = _rules.players.keys()
	ids.sort()
	for id: int in ids:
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
		var battle := Battle.new(_rules.board_units(a), units_b)
		_battles.append({ "a": a, "b": b, "battle": battle })
		arenas.append([a, b, battle.roster()])
		i += 2
	_tick_timer = Battle.TICK
	var text := PackedStringArray()
	for arena: Array in arenas:
		var count := [0, 0]
		for unit: Array in arena[2]:
			count[unit[1]] += 1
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
	var all_done := true
	for entry: Dictionary in _battles:
		var battle: Battle = entry["battle"]
		battle.step()
		packs.append(battle.pack())
		events.append(battle.take_events())
		all_done = all_done and battle.is_done()
	_broadcast(&"_rpc_tick", packs, events)
	if all_done:
		_server_end_battle()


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
		results.append([entry["a"], entry["b"], winner])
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
func _rpc_ready() -> void:
	var id := get_sender_id()
	var p := _shop_player(id)
	if p == null:
		return
	p.ready = true
	_send_own(id)
	var ids: Array = _rules.players.keys().filter(func(other: int) -> bool: return _rules.players[other].ready)
	_broadcast(&"_rpc_ready_list", ids)
	_server_check_ready()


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
	if _stage == Stage.SHOP and was != Stage.SHOP:
		_clear_battle()
		_hud.show_banner("Runde %d: Helden kaufen und aufstellen!" % (index + 1), Color.WHITE, 2.5)
		Sfx.play("frage", -8.0, 0.0, self)
		_place_commanders()
	elif _stage == Stage.BATTLE:
		_cancel_drag()
		_selected = 0
		Sfx.play("gong", -8.0, 0.0, self)
	elif _stage == Stage.OVER:
		_show_final()
	_refresh_shop_figures()
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_own(state: Dictionary) -> void:
	_my = state
	if _selected != 0 and not _my.get("units", {}).has(_selected):
		_selected = 0
	_refresh_shop_figures()
	_refresh_hud()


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
	_build_battle_figures()
	_place_commanders()
	if _view >= 0:
		_show_rival(arenas[_view][1 - _view_side])
		if is_participant():
			_hud.show_banner("Kampf gegen %s!" % _name_or_cpu(_rival), Color(1.0, 0.85, 0.5), 2.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_tick(packs: Array, events: Array) -> void:
	if _stage != Stage.BATTLE or _view < 0 or _view >= packs.size():
		return
	var pack: PackedFloat32Array = packs[_view]
	var roster: Array = _arenas[_view][2]
	for i in roster.size():
		var fig: Dictionary = _battle_figures.get(roster[i][0], {})
		if fig.is_empty() or pack.size() < (i + 1) * Battle.PACK:
			continue
		var at := i * Battle.PACK
		fig["to"] = Vector3(pack[at], 0.0, pack[at + 1])
		fig["hp"] = pack[at + 2]
		fig["shield"] = pack[at + 3]
		fig["mana"] = pack[at + 4]
		fig["state"] = int(pack[at + 5])
		var attacks := int(pack[at + 6])
		if attacks > fig["attacks"]:
			fig["attacks"] = attacks
			(fig["node"] as Character).strike()
	if _view < events.size():
		for event: Array in events[_view]:
			_show_event(event)


@rpc("authority", "call_remote", "reliable")
func _rpc_results(results: Array, wins: Dictionary, damage: Dictionary) -> void:
	_wins = wins
	_damage = damage
	for result: Array in results:
		for side in 2:
			var id: int = result[side]
			var commander: Character = _cpu_commander if id == CPU else _commanders.get(id)
			if commander:
				commander.anim = "cheer" if result[2] == side else ("idle" if result[2] == 2 else "crouch")
		if result[0] == local_id() or result[1] == local_id():
			var mine := 0 if result[0] == local_id() else 1
			var other: int = result[1 - mine]
			if result[2] == mine:
				_hud.show_banner("Sieg gegen %s! +%d" % [_name_or_cpu(other), WIN_POINTS[_round]], Color(0.5, 1.0, 0.5))
				Sfx.play("jubel", -8.0, 0.0, self)
			elif result[2] == 2:
				_hud.show_banner("Unentschieden gegen %s" % _name_or_cpu(other), Color(1.0, 0.9, 0.5))
			else:
				_hud.show_banner("Niederlage gegen %s" % _name_or_cpu(other), Color(1.0, 0.5, 0.45))
				Sfx.play("daneben", -8.0, 0.0, self)
	_refresh_hud()


func _show_final() -> void:
	var best := -1
	for id: int in _wins:
		best = maxi(best, _wins[id])
	for id: int in _commanders:
		_commanders[id].anim = "cheer" if _wins.get(id, 0) == best else "idle"
	if _wins.has(local_id()):
		_hud.show_banner("Endstand: %d Siegpunkte" % _wins[local_id()], Color.WHITE, 5.0)


func _name_or_cpu(id: int) -> String:
	return CPU_NAME if id == CPU else get_player_name(id)


# --- Clients: Eingaben ----------------------------------------------------------------

func _can_shop() -> bool:
	return _stage == Stage.SHOP and is_participant() and not _my.is_empty() and not _my.get("ready", false)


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
			_request(&"_rpc_move", _selected, slot)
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
			_request(&"_rpc_move", uid, slot)
		_refresh_shop_figures()
		_refresh_hud()
	elif event.is_action_pressed("aim"):
		_cancel_drag()
		_selected = 0
		_refresh_hud()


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
	# Markierung unter der Maus beim Ziehen
	_cursor = MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(CELL - 0.1, 0.04, CELL - 0.1)
	_cursor.mesh = plane
	_cursor.material_override = _unshaded(Color(1.0, 0.9, 0.3))
	_cursor.visible = false
	add_child(_cursor)
	for color in [Color(0.1, 0.1, 0.1), Color(0.3, 0.95, 0.35), Color(1.0, 0.35, 0.3), Color(0.35, 0.65, 1.0), Color(0.95, 0.95, 0.95)]:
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
			_cpu_commander.set_display_name(CPU_NAME)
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


func _make_figure(parent: Node3D, type: String, star: int) -> Character:
	var def := Rules.def_of(type)
	var character: Character = CharacterScene.instantiate()
	parent.add_child(character)
	character.set_color(def.color)
	# Über dem Kopf nur die Sterne (Namen würden sich auf dem kleinen Brett überdecken);
	# wer wer ist, zeigen Farbe und Ausrüstung, beim Anklicken die Beschreibung.
	character.set_display_name(Rules.stars(star))
	character.scale = Vector3.ONE * (0.8 + 0.1 * star)
	MobaGear.attach(character, type)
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
		var figure: Character = _shop_figures[uid]
		if uid != _drag:
			figure.position = _slot_position(unit[2])
			figure.rotation.y = 0.0
		figure.set_glow(Color(1.0, 0.85, 0.3), 0.6 if uid == _selected else 0.0)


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
	for fig: Dictionary in _battle_figures.values():
		fig["node"].queue_free()
	_battle_figures.clear()
	_arena.rotation.y = 0.0


func _build_battle_figures() -> void:
	_clear_battle()
	if NetworkManager.is_dedicated_server() or _view < 0:
		return
	_arena.rotation.y = PI if _view_side == 1 else 0.0
	for entry: Array in _arenas[_view][2]:
		var character := _make_figure(_arena, entry[2], entry[3])
		character.set_team_color(OWN_TEAM if entry[1] == _view_side else ENEMY_TEAM)
		var bar := Node3D.new()
		character.add_child(bar)
		bar.position = Vector3(0.0, 2.55, 0.0)
		# Jedes Stück in einer eigenen Tiefe (z, Kamera bei +z): Lagen sie in derselben Ebene wie
		# der dunkle Hintergrund, flackerten die Balken ständig (Z-Fighting).
		var back := _bar_piece(bar, 0, Vector3(1.0, 0.16, 0.04), 0.0, BAR_DEPTH_BACK)
		back.scale = Vector3(1.06, 1.3, 1.0)
		var hp := _bar_piece(bar, 1 if entry[1] == _view_side else 2, Vector3(1.0, 0.16, 0.04), 0.0, BAR_DEPTH_FILL)
		var mana := _bar_piece(bar, 3, Vector3(1.0, 0.05, 0.04), -0.11, BAR_DEPTH_FILL)
		var shield := _bar_piece(bar, 4, Vector3(1.0, 0.05, 0.04), 0.1, BAR_DEPTH_SHIELD)
		_battle_figures[entry[0]] = { "node": character, "bar": bar, "hp_bar": hp, "mana_bar": mana, "shield_bar": shield,
				"to": Vector3.INF, "hp": 1.0, "mana": 0.0, "shield": 0.0, "state": Battle.State.ALIVE, "attacks": 0 }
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
		if fig["state"] == Battle.State.DEAD:
			if node.visible:
				node.visible = false
				node.burst(_arena, 3.0)
			continue
		if to.is_finite():
			if not node.position.is_finite() or node.position == Vector3.ZERO:
				node.position = to
			var move := to - node.position
			var walking := move.length() > 0.05
			if walking:
				node.rotation.y = atan2(-move.x, -move.z)
			node.position = node.position.lerp(to, minf(1.0, delta * 10.0))
			node.anim = "crouch" if fig["state"] == Battle.State.STUNNED else ("run" if walking else "idle")
		# Balken immer zur Kamera
		var bar: Node3D = fig["bar"]
		bar.global_basis = Basis.from_scale(Vector3(1.3, 1.0, 1.0))
		(fig["hp_bar"] as Node3D).scale.x = maxf(0.001, fig["hp"])
		(fig["hp_bar"] as Node3D).position.x = -(1.0 - fig["hp"]) * 0.5
		(fig["mana_bar"] as Node3D).scale.x = maxf(0.001, fig["mana"])
		(fig["mana_bar"] as Node3D).position.x = -(1.0 - fig["mana"]) * 0.5
		(fig["shield_bar"] as Node3D).visible = fig["shield"] > 0.01
		(fig["shield_bar"] as Node3D).scale.x = maxf(0.001, fig["shield"])


## Effekt einer Fähigkeit: ein Ring in ihrer Farbe, der kurz aufleuchtet.
func _show_event(event: Array) -> void:
	if NetworkManager.is_dedicated_server():
		return
	if event[0] == "fall":
		Sfx.play("faellt", -16.0, 0.1, self)
		return
	var ring := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = maxf(0.4, event[4])
	mesh.bottom_radius = mesh.top_radius
	mesh.height = 0.06
	mesh.radial_segments = 24
	ring.mesh = mesh
	var color: Color = event[5]
	ring.material_override = _unshaded(Color(color.r * 1.6, color.g * 1.6, color.b * 1.6))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arena.add_child(ring)
	ring.position = Vector3(event[2], 0.12, event[3])
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(0.2, 1.0, 0.2), 0.6).from(Vector3(1.1, 1.0, 1.1))
	tween.tween_callback(ring.queue_free)
	Sfx.play("zischen", -14.0, 0.15, self)


func _unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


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
		Stage.SHOP: what = "Einkaufen und aufstellen · %d s" % ceili(_time_left)
		Stage.BATTLE: what = "%s · %d s" % [_battle_text(), ceili(_time_left)]
		Stage.RESULT: what = "Ergebnis"
		Stage.OVER: what = "Ende"
		_: what = "Gleich geht's los"
	_hud.set_title("Runde %d/%d · %s" % [_round + 1, Rules.ROUNDS, what])


## Wer gegen wen im gezeigten Kampf.
func _battle_text() -> String:
	if _rival == NO_RIVAL:
		return "Kampf!"
	if is_participant():
		return "Kampf gegen %s" % _name_or_cpu(_rival)
	return "%s gegen %s" % [_name_or_cpu(_owner), _name_or_cpu(_rival)]


func _refresh_hud() -> void:
	if _hud == null:
		return
	var units: Dictionary = _my.get("units", {})
	var on_board := 0
	for unit: Array in units.values():
		on_board += int(Rules.is_board(unit[2]))
	var gold: int = _my.get("gold", 0)
	var is_ready: bool = _my.get("ready", false) and _stage == Stage.SHOP
	_hud.set_own(gold, on_board, _my.get("limit", Rules.BOARD_LIMIT[0]), units.size() - on_board)
	var sell := 0
	if units.has(_selected):
		sell = Rules.sell_value(units[_selected][0], units[_selected][1])
	_hud.set_shop(_my.get("shop", []), gold, _can_shop(), sell > 0, sell, is_ready)
	_hud.set_info(_info_text(units))
	var entries: Array = []
	for id in players:
		if not _left.has(id):
			entries.append([get_player_name(id) + (" ✓" if _ready_ids.has(id) and _stage == Stage.SHOP else ""),
					_wins.get(id, 0), NetworkManager.get_player_color(id), id == local_id(), _damage.get(id, 0)])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and a[4] > b[4]))
	_hud.set_scores(entries)


func _info_text(units: Dictionary) -> String:
	if not is_participant():
		return "Du schaust zu."
	if _stage != Stage.SHOP:
		return ""
	if units.has(_selected):
		var unit: Array = units[_selected]
		var def := Rules.def_of(unit[0])
		return "%s %s (%s): %s Mit voller Mana: %s" % [def.display_name, Rules.stars(unit[1]), def.role,
				def.description, Rules.SIGNATURE_TEXT[unit[0]]]
	if units.is_empty():
		return "Kauf Helden im Laden. Drei gleiche verschmelzen zu einem stärkeren."
	return "Helden mit der Maus von der Bank aufs Brett ziehen. Anklicken zum Auswählen und Verkaufen."


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not _can_shop():
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(0.5, 1.1))
	var me := local_id()
	var scratch := Rules.new([me], 0)
	scratch.round_index = _round
	scratch.players[me].units = _my.get("units", {}).duplicate(true)
	var gold: int = _my.get("gold", 0)
	# 1. Freie Brettplätze mit Helden von der Bank füllen
	if scratch.board_count(me) < _my.get("limit", 0):
		for slot in Rules.BENCH:
			var uid := scratch.unit_at(me, slot)
			if uid != 0:
				var target := scratch.free_board_slot(me, Rules.is_melee(scratch.players[me].units[uid][0]))
				if target >= 0:
					_request(&"_rpc_move", uid, target)
					return
	# 2. Kaufen: am liebsten, was er schon hat (für Sterne), sonst was er sich leisten kann
	var shop: Array = _my.get("shop", [])
	var best := -1
	for i in shop.size():
		var type: String = shop[i]
		if type == "" or Rules.COSTS[type] > gold:
			continue
		if scratch.free_bench_slot(me) < 0 and scratch.count_of(me, type, 1) < 2:
			continue
		if best < 0 or scratch.count_of(me, type, 1) > scratch.count_of(me, shop[best], 1) or randf() < 0.3:
			best = i
	if best >= 0:
		# Ein Fehlgriff heißt nur „diesmal gezögert“: Sonst drückte der Bot gleich „Bereit“ und ging mit
		# vollem Geldbeutel und leerem Brett in den Kampf (lauf_mongo_taktik, „jeder Bot stellt Helden auf“).
		if BotLevel.hits(0.9):
			_request(&"_rpc_buy", best)
		return
	if gold >= 3 and randf() < 0.5:
		_request(&"_rpc_reroll")
		return
	_request(&"_rpc_ready")
