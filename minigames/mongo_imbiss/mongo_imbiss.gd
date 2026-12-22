extends Minigame
## Mongo-Imbiss: Jeder hat eine Bude auf demselben Markt, davor eine echte Schlange. Eine Minute lang
## bedient man den vordersten Kunden, indem man anklickt, was er will (Wurst, Pommes, Limo). Schnell
## bedient gibt Trinkgeld, falsch geklickt geht er sauer. Neue Kunden stellen sich lieber an kurze
## Schlangen, also bekommt der Schnellere mehr. Ratten (ein Knopf, gehen an den reichsten Gegner)
## verscheuchen dessen Schlange, sperren seine Theke und klauen aus seiner Kasse für den Absender, bis er
## sie wegklickt.
## Wer am Ende am meisten Geld in der Kasse hat, gewinnt.
##
## Netz: Den Markt führt allein der Server (imbiss_rules.gd). Clients schicken nur Klicks
## (_rpc_action, beim Bedienen mit der Kennung des Kunden, den sie gesehen haben) und bekommen alle TICK
## Sekunden den Stand aller Buden samt Schlangen (_rpc_state) und die Ereignisse (_rpc_events:
## bedient, sauer, Ratten …). Die Kunden in der Welt folgen den Schlangen: Jeder Rechner lässt jeden
## Kunden zu seinem Platz laufen und beim Verschwinden davongehen. Das eigene Bedienen sagt der Client
## bis zur Antwort des Servers voraus (Haken sofort sichtbar).
##
## Mutation „rattenplage“: Ratten kosten nur PLAGUE_RAT_COST, und alle PLAGUE_EVERY Sekunden läuft von
## selbst ein Rudel zur Bude mit der längsten Schlange (was es klaut, ist weg).
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung mit Bude bzw. Team und drei Schritten, Schild
## „Deine Bude“, unten die Hinweiszeile in den ersten Sekunden, Erklärungen beim ersten Fehler, beim
## ersten Gehen eines Kunden, bei den ersten Ratten, sobald man sich Ratten leisten kann, beim Ansturm
## und kurz vor Schluss; „+X T“ über der eigenen Bude bei jedem Verkauf.

const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")
const ImbissHud := preload("res://minigames/mongo_imbiss/imbiss_hud.gd")
const Stand := preload("res://minigames/mongo_imbiss/imbiss_stand.gd")
const Customer := preload("res://minigames/mongo_imbiss/imbiss_customer.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const SurfaceMaterial := preload("res://core/surface_material.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Teams := preload("res://core/teams.gd")

const Action := ImbissHud.Action

const MARKET_TIME := 60.0
const TICK := 0.1
## Höchstens so viele Klicks pro Sekunde und Spieler.
const ACTIONS_PER_SECOND := 10.0
## Buden stehen auf einem Bogen um den Platz.
const ARC_RADIUS := 9.0
const ARC_CENTER := Vector3(0, 0, 1.5)
const MAX_ARC := 150.0 # Grad, bei 12 Buden
## Von hier kommen die Kunden, und hierhin gehen sie (Gassen links und rechts vorn am Platz).
const ENTRY := Vector3(16.0, 0, 7.0)
## Mit wenigen Buden rückt die Kamera so weit an den Platz heran (Anteil des Abstands bei 12 Buden).
const CLOSE_CAMERA := 0.6
const HELP_STEP_TIME := 15.0
const HELP_LAST_SECONDS := 10.0
## Hinweiszeile unten in den ersten Sekunden.
const SERVE_HINT := "Klick, was der vorderste Kunde will  ·  grün bedient = Trinkgeld  ·  falsch: er geht"
## Die drei Schritte der Startmeldung (Zahlen aus imbiss_rules.gd).
static var HELP_STEPS: Array[String] = [
	"Klick unten, was der vorderste Kunde will: Wurst, Pommes oder Limo. Falsch geklickt, geht er sauer.",
	"Schnell bedient (grüne Blase) gibt %d T Trinkgeld. Kurze Schlangen locken neue Kunden an." % int(Rules.TIP_GREEN),
	"Ratten (%d T, rechts) klauen beim Reichsten für dich und verscheuchen seine Kunden. Kommen welche zu dir: schnell wegklicken!" % int(Rules.RAT_COST),
]

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _world: Node3D = $World

var _hud: ImbissHud
var _rules: Rules # Zustand führt nur der Server, die Clients brauchen nur Kosten und Teams daraus
var _books: Dictionary = {} # Peer-ID -> Spalten wie Rules.Col
var _team_of: Dictionary = {}
var _elapsed := 0.0
var _running := false
var _plague := false
var _stands: Dictionary = {} # Peer-ID -> Stand
var _characters: Dictionary = {} # Peer-ID -> Character
var _cheer_left: Dictionary = {} # Peer-ID -> Sekunden Jubel
var _customers: Dictionary = {} # Kunden-ID -> Customer
var _departed: Dictionary = {} # Kunden-ID -> true: ist gegangen (ein verspäteter Stand holt ihn nicht zurück)
var _runners: Array = [] # Ratten über den Platz: { "node", "from", "to", "t", "time" }
var _look_rng := RandomNumberGenerator.new()
var _help: CanvasLayer
## Vorhersage fürs eigene Bedienen: { "cid", "done" }
var _pending: Dictionary = {}
var _loot: Dictionary = {} # Opfer -> bisher geklaut (für die Anzeige)

# Nur Server
var _tick_timer := 0.0
var _budget: Dictionary = {}
var _actions: Dictionary = {}

# Nur Testbots
var _bot_timer := 1.0
var _bot_rat_timer := 6.0
var _bot_actions := 0


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], p_teams: Array) -> void:
	_plague = has_mutation("rattenplage")
	for i in p_teams.size():
		for id: int in p_teams[i]:
			_team_of[id] = i
	# Auf allen Rechnern gleich (Saat der Runde): Budennamen und Startstand. Ändern tut ihn nur der Server.
	_rules = Rules.new(p_players, GameManager.round_seed, _team_of, _plague)
	_books = _rules.books()
	for id in p_players:
		_budget[id] = ACTIONS_PER_SECOND
		_actions[id] = 0
	_look_rng.seed = GameManager.round_seed + 17
	_build_market(p_players)
	_hud = ImbissHud.new()
	_hud_layer.add_child(_hud)
	_hud.action_pressed.connect(_request_action)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_help = GameHelp.make(self, "mongo_imbiss")
	_help.step_bottom = 268.0 # über der Bestellung und der Rattenwarnung
	_help.intro_center = 0.4
	_refresh()


func start() -> void:
	_running = true
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.add_news("Der Imbiss ist offen! Kunden bedienen, schneller als die anderen.", Color.WHITE)
	if _plague:
		_hud.add_news("Rattenplage: Ratten kosten nur %d T und kommen auch von selbst." % int(Rules.PLAGUE_RAT_COST),
				Color(1, 0.7, 0.5))
	_refresh()
	_start_help()


## Eigener Rekord für die Ein-Minuten-Fassung (die alte lief 2:15 und hatte viel mehr Taler).
func record_variant() -> String:
	return "1 Minute"


func on_player_left(id: int) -> void:
	if _rules:
		_rules.remove_player(id)
	_books.erase(id)


func force_finish() -> void:
	finish(make_ranking(_rules.moneys()))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _running:
		var before := MARKET_TIME - _elapsed
		_elapsed = minf(_elapsed + delta, MARKET_TIME)
		if is_participant():
			Sfx.countdown(before, MARKET_TIME - _elapsed, self)
		_bot_tick(delta)
	_hud.set_time(MARKET_TIME - _elapsed, _running, Rules.is_rush(_elapsed))
	_move_runners(delta)
	for id: int in _cheer_left.keys():
		_cheer_left[id] -= delta
		if _cheer_left[id] <= 0.0:
			_cheer_left.erase(id)
			_update_figure(id)
	if is_server() and _running and GameManager.phase == GameManager.Phase.PLAYING:
		for id: int in _budget:
			_budget[id] = minf(ACTIONS_PER_SECOND, _budget[id] + delta * ACTIONS_PER_SECOND)
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer += TICK
			_server_tick(TICK)


# --- Server ----------------------------------------------------------------------------

func _server_tick(dt: float) -> void:
	var was_rush := Rules.is_rush(_elapsed - dt)
	_rules.step(dt, _elapsed)
	if Rules.is_rush(_elapsed) and not was_rush:
		_broadcast_news("Ansturm! Jetzt kommen viele Kunden mit großen Bestellungen.", 1)
	var books := _rules.books()
	_apply_state(_elapsed, books)
	rpc_clients(&"_rpc_state", _elapsed, books)
	_flush_events()
	if _elapsed >= MARKET_TIME:
		_server_end()


## Ereignisse aus den Regeln an alle (zuverlässig, die Kunden-Bilder hängen daran).
func _flush_events() -> void:
	var events := _rules.take_events()
	if events.is_empty():
		return
	for event: Dictionary in events:
		if event["type"] == "rats_sent" and event["from"] != 0:
			NetworkManager.log_info("Mongo-Imbiss: Ratten von %s an %s" % [get_player_name(event["from"]),
					get_player_name(event["id"])])
	_on_events(events)
	rpc_clients(&"_rpc_events", events)


func _server_end() -> void:
	_running = false
	var money := _rules.moneys()
	var text := PackedStringArray()
	for id: int in money:
		report_record([id], money[id])
		text.append("%s %d (%d bedient, %d verloren, %d Klicks)" % [get_player_name(id), roundi(money[id]),
				_rules.served[id], _rules.lost[id], _actions.get(id, 0)])
	NetworkManager.log_info("Mongo-Imbiss: Endstand " + ", ".join(text))
	_on_game_over(money)
	rpc_clients(&"_rpc_game_over", money)
	finish(make_ranking(money))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_action(kind: int, arg: int, cid: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _running or not _rules.has_player(id) or _budget.get(id, 0.0) < 1.0:
		return
	_budget[id] -= 1.0
	var ok := false
	match kind:
		Action.SERVE:
			ok = _rules.serve(id, cid, arg) != ""
		Action.CHASE:
			ok = _rules.chase(id)
		Action.RATS:
			ok = _rules.send_rats(id, arg)
	if ok:
		_actions[id] += 1
		_send_private(id, &"_rpc_done", kind)
		if kind != Action.SERVE or _rules.queue[id].is_empty() or _rules.queue[id][0]["cid"] != cid:
			_flush_events() # Ratten, bezahlt oder sauer: sofort zeigen, nicht erst mit dem nächsten Takt


## tone: 0 normal, 1 gut (gelb), 2 Ratten (rot)
func _broadcast_news(text: String, tone: int) -> void:
	_on_news(text, tone)
	rpc_clients(&"_rpc_news", text, tone)


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


# --- Clients ---------------------------------------------------------------------------

func _request_action(kind: int, arg: int) -> void:
	if not _running or not is_participant():
		return
	var cid := 0
	if kind == Action.SERVE:
		var line := _own_line()
		if line.is_empty():
			return
		var front: Dictionary = line[0]
		var order: PackedInt32Array = front["order"]
		var done: PackedInt32Array = front["done"]
		if done == order or front["walk"] > 0.0:
			return # schon fertig (der Server kassiert gerade) oder noch nicht da
		cid = front["cid"]
		if done[arg] < order[arg]:
			done[arg] += 1
			_pending = { "cid": cid, "done": done }
			Sfx.play("druck", -12.0, 0.08, self)
		_refresh()
	else:
		Sfx.play("druck", -14.0, 0.05, self)
	rpc_server(&"_rpc_action", kind, arg, cid)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(elapsed: float, books: Dictionary) -> void:
	_apply_state(elapsed, books)


func _apply_state(elapsed: float, books: Dictionary) -> void:
	if not _running:
		return
	_elapsed = elapsed
	_books = books
	_sync_customers()
	_refresh()


@rpc("authority", "call_remote", "reliable")
func _rpc_events(events: Array) -> void:
	_on_events(events)


## Ereignisse: Meldungen, Kunden gehen, Ratten laufen, eigene Rückmeldung und Hilfen.
func _on_events(events: Array) -> void:
	var me := local_id()
	for event: Dictionary in events:
		var id: int = event.get("id", 0)
		match event["type"]:
			"served":
				_customer_leaves(event["cid"], "served")
				if _stands.has(id):
					_stands[id].pop()
					_cheer_left[id] = 0.5
					_update_figure(id)
				if id == me:
					var tip: float = event["tip"]
					Sfx.play("antwort", -14.0, 0.15, self)
					_hud.feedback("+%d T%s" % [roundi(event["money"]), "  Trinkgeld!" if tip >= Rules.TIP_GREEN else ""],
							Rules.PATIENCE_COLORS[0])
					if _stands.has(id):
						_help.float_text(_stands[id], "+%d T" % roundi(event["money"]), Color(1, 0.9, 0.4), 3.4)
			"angry":
				_customer_leaves(event["cid"], "angry")
				if id == me:
					Sfx.play("falsch", -10.0, 0.0, self)
					_hud.feedback("Falsch! Kunde weg", Rules.PATIENCE_COLORS[2])
					_help.explain_once("falsch", "Falsches Gericht: Der Kunde geht sauer. Schau auf die Kacheln unten, die Haken zeigen, was schon da ist.")
			"gone":
				_customer_leaves(event["cid"], "gone")
				if id == me:
					Sfx.play("daneben", -12.0, 0.0, self)
					_hud.feedback("Zu lange gewartet!", Rules.PATIENCE_COLORS[2])
					_help.explain_once("weg", "Zu lange gewartet: Der Kunde ist gegangen. Wird die Blase rot, beeil dich!")
			"flee":
				if event["to"] == 0:
					_customer_leaves(event["cid"], "flee")
			"rats_sent":
				var from: int = event["from"]
				_spawn_runners(from, id)
				if from == 0:
					_on_news("Ein Rattenrudel rennt zu %s!" % get_player_name(id), 2)
				else:
					_on_news("%s hetzt %s Ratten auf den Hals!" % [get_player_name(from), get_player_name(id)], 2)
				if id == me:
					Sfx.play("zischen", -8.0, 0.1, self)
			"rats_arrive":
				var from: int = event["from"]
				_loot[id] = 0.0
				if from == me:
					Sfx.play("jubel", -16.0, 0.1, self)
					_hud.feedback("Ratten angekommen!", Color(1, 0.9, 0.4))
				if id == me:
					_help.explain_once("ratten", "Ratten! Sie klauen aus deiner Kasse, und solange sie da sind, verkaufst du nichts. Klick sie weg!")
			"steal":
				_loot[id] = _loot.get(id, 0.0) + float(event["amount"])
				if event["from"] == me:
					_hud.feedback("+%d T geklaut" % roundi(_loot[id]), Rules.PATIENCE_COLORS[0])
					Sfx.play("pieps", -20.0, 0.3, self, 1.6)
				if id == me:
					_hud.feedback("−%d T geklaut!" % roundi(_loot[id]), Rules.PATIENCE_COLORS[2])
				if _stands.has(id) and not NetworkManager.is_dedicated_server():
					_help.float_text(_stands[id], "−%d T" % roundi(event["amount"]), Rules.PATIENCE_COLORS[2], 2.2)
			"chase":
				_spawn_escape(id)
				if id == me:
					Sfx.play("pieps", -14.0, 0.2, self)
			"rats_gone":
				if id != me:
					_on_news("%s hat die Ratten verjagt." % get_player_name(id), 0)
				else:
					_hud.feedback("Ratten weg!", Rules.PATIENCE_COLORS[0])
	_refresh()


@rpc("authority", "call_remote", "reliable")
func _rpc_done(kind: int) -> void:
	if CmdLine.has_flag("bot"):
		_bot_actions += 1
		NetworkManager.log_info("Mongo-Imbiss: Aktion %d" % kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_news(text: String, tone: int) -> void:
	_on_news(text, tone)


func _on_news(text: String, tone: int) -> void:
	_hud.add_news(text, [Color.WHITE, Color(1, 0.9, 0.45), Color(1, 0.55, 0.45)][clampi(tone, 0, 2)])


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(money: Dictionary) -> void:
	_on_game_over(money)


func _on_game_over(money: Dictionary) -> void:
	_running = false
	_help.clear()
	_elapsed = MARKET_TIME
	Sfx.play("gong", -8.0, 0.0, self)
	# Im Team zählt die Summe (wie in der Rangliste), nicht die vollste einzelne Kasse
	var total := {}
	for id: int in money:
		var group: Array = teams[get_team_of(id)] if is_team_mode() else [id]
		total[id] = group.reduce(func(sum: float, other: int) -> float: return sum + float(money.get(other, 0.0)), 0.0)
	var best := -INF
	for id: int in total:
		best = maxf(best, total[id])
	for id: int in _characters:
		var won: bool = total.has(id) and is_equal_approx(total[id], best)
		_characters[id].anim = "cheer" if won else "idle"
	for cid: int in _customers.keys():
		_customer_leaves(cid, "flee")
	if money.has(local_id()):
		_hud.add_news("Feierabend! In deiner Kasse: %s" % ImbissHud.money(money[local_id()]), Color.WHITE)
	_refresh()


# --- Darstellung -----------------------------------------------------------------------

func _own_row() -> PackedFloat32Array:
	return _books.get(local_id(), PackedFloat32Array()) if is_participant() else PackedFloat32Array()


## Eigene Schlange, vorn mit der Vorhersage der eigenen Klicks.
func _own_line() -> Array:
	var line := Rules.line_of(_own_row())
	if line.is_empty() or _pending.is_empty() or line[0]["cid"] != _pending["cid"]:
		_pending = {}
		return line
	var done: PackedInt32Array = line[0]["done"]
	var guess: PackedInt32Array = _pending["done"]
	for item in 3:
		done[item] = maxi(done[item], guess[item])
	line[0]["done"] = done
	return line


func _refresh() -> void:
	if _hud == null:
		return
	var me := local_id()
	var mine := _own_row()
	var can_act := _running and is_participant() and not mine.is_empty()
	if mine.is_empty():
		_hud.set_stand(0.0, [], 0, 0.0, 0.0, false, true)
		_hud.set_rats(0, "", _rules.rat_cost(), 0.0, false, false)
	else:
		_hud.set_stand(mine[Rules.Col.CASH], _own_line(), int(mine[Rules.Col.RATS]), mine[Rules.Col.INCOMING],
				mine[Rules.Col.SAFE], can_act)
		var target := Rules.best_rat_target(me, _books, _team_of)
		_hud.set_rats(target, get_player_name(target) if target != 0 else "", _rules.rat_cost(),
				mine[Rules.Col.COOLDOWN], mine[Rules.Col.CASH] >= _rules.rat_cost(), can_act)
	var entries: Array = []
	for id in players:
		if not _books.has(id):
			continue
		var row: PackedFloat32Array = _books[id]
		var label := get_player_name(id)
		if is_team_mode():
			label = "[T%d] %s" % [get_team_of(id) + 1, label]
		entries.append([label, row[Rules.Col.CASH], NetworkManager.get_player_color(id), id == me,
				int(row[Rules.Col.QUEUE]), row[Rules.Col.RATS] > 0.0])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	_hud.set_ranking(entries)
	for id: int in _stands:
		if _books.has(id):
			var row: PackedFloat32Array = _books[id]
			_stands[id].show_rats(int(row[Rules.Col.RATS]), row[Rules.Col.SAFE])
			_update_figure(id)
	_update_help(mine)


func _update_figure(id: int) -> void:
	if not _running or not _characters.has(id) or not _books.has(id):
		return
	var rats: bool = _books[id][Rules.Col.RATS] > 0.0
	_characters[id].anim = "crouch" if rats else ("cheer" if _cheer_left.has(id) else "idle")


## Kunden folgen den Schlangen: neue laufen herbei, alle stellen sich auf ihren Platz, nur der
## vorderste zeigt seine Bestellung.
func _sync_customers() -> void:
	if NetworkManager.is_dedicated_server():
		return
	var seen := {}
	for id: int in _books:
		if not _stands.has(id):
			continue
		var stand: Stand = _stands[id]
		var line := _own_line() if id == local_id() else Rules.line_of(_books[id])
		for k in line.size():
			var entry: Dictionary = line[k]
			var cid: int = entry["cid"]
			seen[cid] = true
			if _departed.has(cid):
				continue
			var customer: Customer = _customers.get(cid)
			if customer == null:
				customer = _make_customer(cid)
			customer.target = stand.queue_spot(k)
			customer.arrive_in = entry["walk"]
			customer.look_at_point = stand.global_position
			if k == 0:
				customer.show_order(entry["order"], entry["done"], entry["patience"])
			else:
				customer.show_order(PackedInt32Array(), PackedInt32Array(), 0.0)
	for cid: int in _customers.keys():
		if not seen.has(cid):
			_customer_leaves(cid, "flee")


func _make_customer(cid: int) -> Customer:
	var customer: Customer = Customer.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = cid * 7919 + 13
	customer.build(Color.from_hsv(rng.randf(), 0.55, 0.85), [Color(0.2, 0.13, 0.08), Color(0.85, 0.7, 0.3),
			Color(0.5, 0.25, 0.1), Color(0.1, 0.1, 0.1), Color(0.75, 0.75, 0.78)][rng.randi() % 5], rng.randf_range(0.9, 1.1))
	customer.position = _entry(rng.randf() < 0.5, rng)
	_world.add_child(customer)
	_customers[cid] = customer
	return customer


## Ein Kunde geht: served (froh, mit Essen), angry/gone (sauer), flee (läuft weg).
func _customer_leaves(cid: int, reason: String) -> void:
	_departed[cid] = true
	var customer: Customer = _customers.get(cid)
	_customers.erase(cid)
	if customer == null:
		return
	match reason:
		"served":
			customer.cheer(_look_rng.randi() % 3)
		"angry", "gone":
			if _help:
				_help.float_text(customer, "grr!" if reason == "angry" else "…", Rules.PATIENCE_COLORS[2], 1.9)
	customer.leave(_entry(customer.position.x < 0.0, _look_rng))


## Ein Punkt in der linken oder rechten Gasse.
func _entry(left: bool, rng: RandomNumberGenerator) -> Vector3:
	return Vector3(-ENTRY.x if left else ENTRY.x, 0, ENTRY.z + rng.randf_range(-1.5, 1.5))


## Ratten rennen sichtbar über den Platz zum Opfer (von der Bude des Absenders oder vom Rand).
func _spawn_runners(from: int, victim: int) -> void:
	if NetworkManager.is_dedicated_server() or not _stands.has(victim):
		return
	var start: Vector3 = _stands[from].queue_spot(0) if _stands.has(from) else _entry(_look_rng.randf() < 0.5, _look_rng)
	var goal: Vector3 = _stands[victim].queue_spot(0)
	for i in Rules.RAT_COUNT:
		var rat := Stand.make_rat()
		_world.add_child(rat)
		var offset := Vector3(_look_rng.randf_range(-0.5, 0.5), 0, _look_rng.randf_range(-0.5, 0.5))
		_runners.append({ "node": rat, "from": start + offset, "to": goal + offset * 0.5, "t": -i * 0.12,
				"time": Rules.RAT_TRAVEL })


## Eine verjagte Ratte flitzt von der Bude weg zum Rand.
func _spawn_escape(id: int) -> void:
	if NetworkManager.is_dedicated_server() or not _stands.has(id):
		return
	var rat := Stand.make_rat()
	_world.add_child(rat)
	var start: Vector3 = _stands[id].queue_spot(0)
	var away := _entry(start.x < 0.0, _look_rng)
	_runners.append({ "node": rat, "from": start, "to": away, "t": 0.0, "time": 1.2 })


func _move_runners(delta: float) -> void:
	for runner: Dictionary in _runners.duplicate():
		var rat: Node3D = runner["node"]
		runner["t"] += delta
		var f := clampf(runner["t"] / runner["time"], 0.0, 1.0)
		if f >= 1.0 or not is_instance_valid(rat):
			if is_instance_valid(rat):
				rat.queue_free()
			_runners.erase(runner)
			continue
		var from: Vector3 = runner["from"]
		var to: Vector3 = runner["to"]
		rat.position = from.lerp(to, f) + Vector3(0, absf(sin(runner["t"] * 22.0)) * 0.08, 0)
		var dir := to - from
		rat.rotation.y = atan2(dir.x, dir.z)
		rat.visible = runner["t"] >= 0.0


# --- Hilfen ------------------------------------------------------------------------------------

func _start_help() -> void:
	var mine := _own_row()
	if mine.is_empty():
		_help.intro("Jeder führt eine Imbissbude. Wer am Ende am meisten Geld hat, gewinnt.")
		return
	var team := "Deine Bude: %s" % Rules.shop_name(int(mine[Rules.Col.SHOP]))
	var color := NetworkManager.get_player_color(local_id())
	if is_team_mode():
		var t := get_team_of(local_id())
		team = "Du spielst für %s (in der Rangliste T%d): Euer Geld zählt zusammen." % [Teams.team_name(t), t + 1]
		color = Teams.team_color(t)
	var steps := HELP_STEPS.duplicate()
	if _plague:
		steps[2] = "Rattenplage: Ratten kosten nur %d T und rennen alle %d s von selbst zur längsten Schlange. Schnell wegklicken!" % [
				int(Rules.PLAGUE_RAT_COST), int(Rules.PLAGUE_EVERY)]
	_help.intro("Bediene deine Kunden schneller als die Konkurrenz!", team, color, steps)
	if _stands.has(local_id()):
		_help.add_marker(_stands[local_id()], "Deine Bude ▼", Color(1, 0.95, 0.5), 4.4, false)


## Hinweiszeile unten, Erklärungen, wenn eine Regel zum ersten Mal zählt.
func _update_help(mine: PackedFloat32Array) -> void:
	if _help == null or not _running or mine.is_empty():
		if _help:
			_help.step("")
		return
	_help.step(SERVE_HINT if _help.elapsed < HELP_STEP_TIME else "")
	if _help.elapsed > 12.0 and _stands.has(local_id()):
		_help.remove_marker(_stands[local_id()])
	var target := Rules.best_rat_target(local_id(), _books, _team_of)
	if target != 0 and mine[Rules.Col.CASH] >= _rules.rat_cost() + 4.0 and mine[Rules.Col.COOLDOWN] <= 0.0 \
			and _elapsed > 8.0:
		_help.explain_once("ratten_schicken", "Du hast %d T: Schick Ratten (rechts) zu %s, sie klauen dort für dich!" % [
				int(_rules.rat_cost()), get_player_name(target)])
	if Rules.is_rush(_elapsed):
		_help.explain_once("ansturm", "Ansturm: mehr Kunden, größere Bestellungen. Jetzt schnell sein!")
	if MARKET_TIME - _elapsed < HELP_LAST_SECONDS:
		_help.explain_once("schluss", "Gleich Feierabend: Jeder Kunde zählt noch!")


## Pflasterplatz mit Brunnen in der Mitte, Buden im Bogen mit Wimpelketten, Häuser und Bäume dahinter.
func _build_market(ids: Array[int]) -> void:
	var stone := SurfaceMaterial.make(Color(0.62, 0.58, 0.52), SurfaceMaterial.Kind.STONE)
	var dark_stone := SurfaceMaterial.make(Color(0.45, 0.42, 0.4), SurfaceMaterial.Kind.STONE)
	var grass := SurfaceMaterial.make(Color(0.35, 0.55, 0.25), SurfaceMaterial.Kind.GRASS)
	_box(_world, Vector3(90, 0.2, 70), Vector3(0, -0.1, 0), grass)
	_disc(_world, ARC_RADIUS + 3.5, 0.06, ARC_CENTER + Vector3(0, 0.03, 0), stone)
	_disc(_world, 3.4, 0.07, ARC_CENTER + Vector3(0, 0.035, 0), dark_stone) # Ring um den Brunnen
	# Weg nach vorn, auf dem die Kunden kommen
	for side: float in [-1.0, 1.0]:
		_box(_world, Vector3(8, 0.06, 4.5), Vector3(side * (ENTRY.x - 2.0), 0.03, ENTRY.z), stone)
	# Brunnen
	_disc(_world, 1.5, 0.5, ARC_CENTER + Vector3(0, 0.25, 0), dark_stone)
	_disc(_world, 1.3, 0.06, ARC_CENTER + Vector3(0, 0.48, 0), Stand.flat(Color(0.3, 0.6, 0.9)))
	_disc(_world, 0.18, 1.3, ARC_CENTER + Vector3(0, 0.9, 0), dark_stone)
	_disc(_world, 0.55, 0.12, ARC_CENTER + Vector3(0, 1.5, 0), dark_stone)
	_disc(_world, 0.45, 0.04, ARC_CENTER + Vector3(0, 1.57, 0), Stand.flat(Color(0.45, 0.75, 1.0)))
	# Häuser hinter den Buden, mit Fenstern und Tür
	var rng := RandomNumberGenerator.new()
	rng.seed = 2133
	var walls := [Color(0.95, 0.82, 0.62), Color(0.88, 0.58, 0.48), Color(0.7, 0.8, 0.88), Color(0.94, 0.92, 0.86),
			Color(0.75, 0.86, 0.68)]
	var window := Stand.flat(Color(0.25, 0.35, 0.45))
	var frame := Stand.flat(Color(0.96, 0.96, 0.92))
	var door := SurfaceMaterial.make(Color(0.4, 0.24, 0.14), SurfaceMaterial.Kind.WOOD)
	for i in 11:
		var angle := deg_to_rad(-112.5 + i * 22.5)
		var spot := ARC_CENTER + Vector3(sin(angle), 0, -cos(angle)) * (ARC_RADIUS + 7.5)
		var house := Node3D.new()
		house.position = spot
		house.rotation.y = -angle
		_world.add_child(house)
		var h := rng.randf_range(4.5, 7.0)
		var w := rng.randf_range(4.0, 5.2)
		_box(house, Vector3(w, h, 4.0), Vector3(0, h / 2.0, 0),
				SurfaceMaterial.make(walls[i % walls.size()], SurfaceMaterial.Kind.PLASTER))
		var roof := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(w + 0.4, 2.0, 4.4)
		roof.mesh = prism
		roof.material_override = SurfaceMaterial.make([Color(0.62, 0.25, 0.2), Color(0.35, 0.3, 0.35)][i % 2],
				SurfaceMaterial.Kind.STONE)
		roof.position = Vector3(0, h + 1.0, 0)
		house.add_child(roof)
		_box(house, Vector3(0.9, 1.8, 0.06), Vector3(0, 0.9, 2.01), door)
		for floor_y: float in [h * 0.45, h * 0.78]:
			for x: float in [-w * 0.3, w * 0.3]:
				_box(house, Vector3(0.8, 0.9, 0.06), Vector3(x, floor_y, 2.0), frame)
				_box(house, Vector3(0.62, 0.72, 0.08), Vector3(x, floor_y, 2.01), window)
	# Bäume links und rechts
	var trunk := SurfaceMaterial.make(Color(0.4, 0.27, 0.16), SurfaceMaterial.Kind.WOOD)
	var leaves := SurfaceMaterial.make(Color(0.3, 0.55, 0.22), SurfaceMaterial.Kind.FOLIAGE)
	for spot: Vector3 in [Vector3(-15, 0, 6), Vector3(15, 0, 6), Vector3(-16.5, 0, 11), Vector3(16.5, 0, 11),
			Vector3(-13, 0, -9), Vector3(13, 0, -9)]:
		_disc(_world, 0.22, 2.2, spot + Vector3(0, 1.1, 0), trunk)
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.5
		sphere.height = 2.6
		sphere.radial_segments = 10
		sphere.rings = 6
		crown.mesh = sphere
		crown.material_override = leaves
		crown.position = spot + Vector3(0, 3.1, 0)
		_world.add_child(crown)
	# Buden
	var count := ids.size()
	var span := deg_to_rad(minf(MAX_ARC, 25.0 * (count - 1)))
	var tops: Array[Vector3] = []
	for i in count:
		var id: int = ids[i]
		var angle := 0.0 if count == 1 else -span / 2.0 + span * i / (count - 1.0)
		var stand: Stand = Stand.new()
		stand.position = ARC_CENTER + Vector3(sin(angle), 0, -cos(angle)) * ARC_RADIUS
		stand.rotation.y = -angle
		_world.add_child(stand)
		stand.build(NetworkManager.get_player_color(id), Rules.shop_name(int(_books[id][Rules.Col.SHOP])))
		_stands[id] = stand
		tops.append(stand.to_global(Vector3(0, 3.45, 0.05)))
		var character: Character = CharacterScene.instantiate()
		stand.add_child(character)
		character.setup_for_player(id)
		character.position = Vector3(0, 0, -0.35)
		character.rotation.y = PI # Figur blickt nach -Z, die Theke der Bude liegt bei +Z
		_characters[id] = character
	_place_camera(count)
	# Wimpelketten zwischen den Buden
	var flag_colors: Array[Color] = [Color(0.95, 0.3, 0.25), Color(1, 0.85, 0.2), Color(0.3, 0.6, 1), Color(0.4, 0.85, 0.4)]
	var rope := Stand.flat(Color(0.9, 0.9, 0.85))
	for i in tops.size() - 1:
		var a := tops[i]
		var b := tops[i + 1]
		var mid := (a + b) / 2.0 - Vector3(0, 0.35, 0)
		for half: Array in [[a, mid], [mid, b]]:
			var p: Vector3 = half[0]
			var q: Vector3 = half[1]
			var line := _box(_world, Vector3(0.025, 0.025, p.distance_to(q)), (p + q) / 2.0, rope)
			line.look_at_from_position((p + q) / 2.0, q, Vector3.UP)
			for f in 3:
				var at := p.lerp(q, (f + 0.5) / 3.0)
				var flag := MeshInstance3D.new()
				var tri := PrismMesh.new()
				tri.size = Vector3(0.22, 0.28, 0.02)
				flag.mesh = tri
				flag.material_override = Stand.flat(flag_colors[(i * 6 + f + (3 if q == b else 0)) % flag_colors.size()])
				flag.position = at - Vector3(0, 0.15, 0)
				flag.rotation = Vector3(PI, atan2(q.x - p.x, q.z - p.z) + PI / 2.0, 0)
				_world.add_child(flag)


## Mit wenigen Buden rückt die Kamera näher (entlang ihrer Blickrichtung), mit 12 steht sie wie in der Szene.
func _place_camera(count: int) -> void:
	var camera: Camera3D = get_node_or_null("Camera")
	if camera == null:
		return
	var forward := -camera.global_basis.z
	var to_ground := -camera.global_position.y / forward.y
	var factor := lerpf(CLOSE_CAMERA, 1.0, clampf((count - 2) / 10.0, 0.0, 1.0))
	camera.global_position += forward * to_ground * (1.0 - factor)
	camera.h_offset *= factor


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = pos
	parent.add_child(mesh)
	return mesh


func _disc(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 32 if radius > 1.0 else 12
	cylinder.rings = 1
	mesh.mesh = cylinder
	mesh.material_override = material
	mesh.position = pos
	parent.add_child(mesh)


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant() or not _books.has(local_id()):
		return
	_bot_timer -= delta
	_bot_rat_timer -= delta
	if _bot_timer > 0.0:
		return
	var row := _own_row()
	# Ratten in der eigenen Bude: wegklicken
	if row[Rules.Col.RATS] > 0.0:
		_bot_timer = BotLevel.reaction(randf_range(0.25, 0.45))
		_request_action(Action.CHASE, 0)
		return
	# Ratten an den reichsten Gegner, wenn der etwas zu holen hat
	if _bot_rat_timer <= 0.0:
		_bot_rat_timer = randf_range(2.0, 4.0)
		var target := Rules.best_rat_target(local_id(), _books, _team_of)
		if target != 0 and row[Rules.Col.COOLDOWN] <= 0.0 and row[Rules.Col.CASH] >= _rules.rat_cost() \
				and _books[target][Rules.Col.CASH] >= 10.0 and BotLevel.hits(0.5):
			_bot_timer = BotLevel.reaction(0.5)
			_request_action(Action.RATS, target)
			return
	# Bedienen: das nächste fehlende Gericht, selten daneben
	var line := _own_line()
	_bot_timer = BotLevel.reaction(randf_range(0.3, 0.6))
	if line.is_empty() or line[0]["walk"] > 0.0:
		return
	var order: PackedInt32Array = line[0]["order"]
	var done: PackedInt32Array = line[0]["done"]
	for item in 3:
		if done[item] < order[item]:
			var pick := item if BotLevel.hits(0.96) else (item + 1) % 3
			_request_action(Action.SERVE, pick)
			return
