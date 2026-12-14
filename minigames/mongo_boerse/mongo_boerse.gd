extends Minigame
## Mongo-Börse: 90 Sekunden Handel mit fünf albernen Aktien. Die Kurse schwanken live, ab und zu
## kommt eine Eilmeldung und lässt eine Aktie springen oder fallen. Ein paar Sekunden vorher
## bekommt jeder heimlich ein Gerücht, das nicht immer stimmt. Jeder darf einmal pro Runde einen
## Crash auslösen: Die Aktie stürzt nach CRASH_DELAY Sekunden ab, alle anderen sehen die Warnung
## erst CRASH_WARN Sekunden vorher. Wer am Ende am meisten Vermögen hat (Bargeld + Aktien), gewinnt.
##
## Netz: Den Markt führt allein der Server (market.gd). Clients schicken nur Klicks
## (_rpc_trade, _rpc_crash) und bekommen alle TICK Sekunden Kurse und Kontostände (_rpc_state),
## Gerüchte nur der jeweilige Spieler selbst. Die Startkurse folgen aus der Saat der Runde.
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung, beim ersten Mal die drei Bausteine
## (Handeln, Gerüchte/Eilmeldungen, Crash), Bestätigung jedes eigenen Handels an der Aktienzeile,
## Erklärung beim ersten Gerücht, ersten Crash-Alarm und in der wilden Schlussphase, ein Hinweis
## auf den Crash-Knopf, falls ihn jemand nach einer Weile noch nicht benutzt hat.

const Market := preload("res://minigames/mongo_boerse/market.gd")
const BoerseHud := preload("res://minigames/mongo_boerse/boerse_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const HELP_STEP_TIME := 20.0
## Wer bis dahin nicht gecrasht hat, bekommt den Knopf gezeigt.
const HELP_CRASH_AT := 30.0

const TRADE_TIME := 90.0
const TICK := 0.25
## In den letzten Sekunden schwankt alles stärker.
const FINAL_TIME := 20.0
const FINAL_CHAOS := 1.8
## Abstand der Eilmeldungen und wie lange vorher die Gerüchte kommen (Sekunden).
const EVENT_GAP := Vector2(6.0, 9.0)
const EVENT_LEAD := Vector2(5.0, 7.0)
## So viele Spieler bekommen zu einer Eilmeldung ein Gerücht (Anteil).
const RUMOR_CHANCE := 0.75
const CRASH_DELAY := 5.0
const CRASH_WARN := 3.0
## Höchstens so viele Aufträge pro Sekunde und Spieler.
const TRADES_PER_SECOND := 8.0
## Die Figuren stehen in einer Reihe hinter dem Tresen.
const ROW_WIDTH := 11.0

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _figures: Node3D = $Figures

var _hud: BoerseHud
var _market: Market # auf allen Rechnern für die Startkurse, verändert nur der Server
var _prices := PackedFloat32Array()
var _start_prices := PackedFloat32Array()
## Peer-ID -> [Bargeld, Stück 0 … 4] (Server: maßgeblich, Clients: zuletzt gemeldet)
var _books: Dictionary = {}
var _history: Array = []
var _elapsed := 0.0
var _running := false
var _crash_ready := true
var _characters: Dictionary = {} # Peer-ID -> Character

# Nur Server
var _tick_timer := 0.0
var _next_plan_at := 2.0
var _events: Array = [] # { "at", "stock", "factor", "text" }
var _crashes: Array = [] # { "at", "stock", "by", "warned" }
var _crash_used: Dictionary = {}
var _trade_budget: Dictionary = {}
var _trade_count: Dictionary = {}

# Nur Testbots
var _bot_timer := 1.0
var _bot_crash_at := 0.0
var _bot_rumor: Dictionary = {}
var _bot_alarm := -1
var _bot_trades := 0
var _help: CanvasLayer


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_market = Market.new(p_players, GameManager.round_seed)
	_prices = _market.prices.duplicate()
	_start_prices = _prices.duplicate()
	_history = [_prices.duplicate()]
	_books = _market.books()
	for id in p_players:
		_trade_budget[id] = TRADES_PER_SECOND
		_trade_count[id] = 0
	_build_figures(p_players)
	_hud = BoerseHud.new()
	_hud_layer.add_child(_hud)
	_hud.trade_pressed.connect(_request_trade)
	_hud.crash_pressed.connect(_request_crash)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_bot_crash_at = randf_range(20.0, 60.0)
	_help = GameHelp.make(self, "mongo_boerse")
	_help.intro_center = 0.52
	# Unter dem Handelsbildschirm ist Platz (dort stehen nur die Händler)
	_help.step_bottom = 48.0
	_help.note_top = 0.8
	_refresh_hud()


func start() -> void:
	_running = true
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.add_news("Die Börse ist offen! Kaufen, verkaufen, Gerüchten glauben … oder nicht.", Color.WHITE)
	_refresh_hud()
	var steps: Array = [
		"Grüne Knöpfe kaufen, rote verkaufen. Die Tabelle zeigt Kurs und deine Stückzahl.",
		"Eilmeldungen lassen Kurse springen. Gerüchte (nur für dich) kommen vorher, stimmen aber nicht immer.",
		"Einmal pro Runde: Crash auf eine Aktie. Sie stürzt %d s später ab, die anderen sehen erst %d s vorher eine Warnung." % [
				int(CRASH_DELAY), int(CRASH_WARN)],
	] if is_participant() else []
	_help.intro("Kauf, was steigt, verkauf vor dem Absturz!", "Am Ende zählt dein Vermögen: Bargeld + Aktien.",
			Color(0.6, 0.85, 1), steps)


func on_player_left(id: int) -> void:
	_market.remove_player(id)
	_books.erase(id)


func force_finish() -> void:
	finish(make_ranking(_market.worths()))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _running:
		var before := TRADE_TIME - _elapsed
		_elapsed = minf(_elapsed + delta, TRADE_TIME)
		if is_participant():
			Sfx.countdown(before, TRADE_TIME - _elapsed, self)
		_bot_tick(delta)
	_hud.set_time(TRADE_TIME - _elapsed, _running)
	_update_help()
	if is_server() and _running and GameManager.phase == GameManager.Phase.PLAYING:
		for id: int in _trade_budget:
			_trade_budget[id] = minf(TRADES_PER_SECOND, _trade_budget[id] + delta * TRADES_PER_SECOND)
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer += TICK
			_server_tick(TICK)


# --- Server: Markt ---------------------------------------------------------------------

func _server_tick(dt: float) -> void:
	_market.step(dt, FINAL_CHAOS if TRADE_TIME - _elapsed < FINAL_TIME else 1.0)
	if _elapsed >= _next_plan_at and _elapsed + EVENT_LEAD.y + 1.0 < TRADE_TIME:
		_plan_event()
	for event: Dictionary in _events.duplicate():
		if _elapsed >= event["at"]:
			_events.erase(event)
			_market.apply_factor(event["stock"], event["factor"])
			_broadcast_news("%s (%+d %%)" % [event["text"], roundi((event["factor"] - 1.0) * 100.0)], event["stock"], false)
	for crash: Dictionary in _crashes.duplicate():
		if not crash["warned"] and _elapsed >= crash["at"] - CRASH_WARN:
			crash["warned"] = true
			_on_warning(crash["stock"], crash["at"] - _elapsed)
			rpc_clients(&"_rpc_warning", crash["stock"], crash["at"] - _elapsed)
		if _elapsed >= crash["at"]:
			_crashes.erase(crash)
			_market.apply_factor(crash["stock"], Market.CRASH_FACTOR)
			_broadcast_news("CRASH! %s stürzt ab, ausgelöst von %s" % [Market.stock_name(crash["stock"]),
					get_player_name(crash["by"])], crash["stock"], true)
	var books := _market.books()
	_apply_state(_elapsed, _market.prices, books)
	rpc_clients(&"_rpc_state", _elapsed, _market.prices, books)
	if _elapsed >= TRADE_TIME:
		_server_end()


## Nächste Eilmeldung festlegen und heimlich Gerüchte dazu verteilen.
func _plan_event() -> void:
	var rng := _market.rng
	var event := _market.make_event()
	event["at"] = _elapsed + rng.randf_range(EVENT_LEAD.x, EVENT_LEAD.y)
	_events.append(event)
	_next_plan_at = _elapsed + rng.randf_range(EVENT_GAP.x, EVENT_GAP.y)
	for id: int in _market.cash:
		if rng.randf() < RUMOR_CHANCE:
			var rumor := _market.make_rumor(event)
			_send_private(id, &"_rpc_rumor", rumor["text"], rumor["stock"], rumor["up"])


func _server_end() -> void:
	_running = false
	var worths := _market.worths()
	var text := PackedStringArray()
	for id: int in worths:
		report_record([id], worths[id])
		text.append("%s %d (%d Aufträge)" % [get_player_name(id), roundi(worths[id]), _trade_count.get(id, 0)])
	NetworkManager.log_info("Mongo-Börse: Endstand " + ", ".join(text))
	_on_game_over(worths)
	rpc_clients(&"_rpc_game_over", worths)
	finish(make_ranking(worths))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_trade(stock: int, amount: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _running or not _market.has_player(id) or _trade_budget.get(id, 0.0) < 1.0:
		return
	_trade_budget[id] -= 1.0
	amount = clampi(amount, -BoerseHud.ALL, BoerseHud.ALL)
	var all := absi(amount) >= BoerseHud.ALL
	var done := 0
	if amount > 0:
		done = _market.buy(id, stock, -1 if all else amount)
	elif amount < 0:
		done = -_market.sell(id, stock, -1 if all else -amount)
	if done != 0:
		_trade_count[id] += 1
		_send_private(id, &"_rpc_traded", stock, done)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_crash(stock: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _running or not _market.has_player(id) or _crash_used.has(id) or stock < 0 or stock >= Market.count() \
			or _elapsed + CRASH_DELAY > TRADE_TIME - 1.0:
		return
	_crash_used[id] = true
	_crashes.append({ "at": _elapsed + CRASH_DELAY, "stock": stock, "by": id, "warned": false })
	NetworkManager.log_info("Mongo-Börse: Crash auf %s von %s" % [Market.stock_name(stock), get_player_name(id)])
	_send_private(id, &"_rpc_crash_ok", stock)


func _broadcast_news(text: String, stock: int, crash: bool) -> void:
	_on_news(text, stock, crash)
	rpc_clients(&"_rpc_news", text, stock, crash)


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


# --- Clients ---------------------------------------------------------------------------

func _request_trade(stock: int, amount: int) -> void:
	if not _running or not is_participant():
		return
	Sfx.play("druck", -14.0, 0.05, self)
	rpc_server(&"_rpc_trade", stock, amount)


func _request_crash(stock: int) -> void:
	if not _running or not is_participant() or not _crash_ready:
		return
	_crash_ready = false
	_refresh_hud()
	rpc_server(&"_rpc_crash", stock)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(elapsed: float, prices: PackedFloat32Array, books: Dictionary) -> void:
	_apply_state(elapsed, prices, books)


func _apply_state(elapsed: float, prices: PackedFloat32Array, books: Dictionary) -> void:
	if not _running:
		return
	_elapsed = elapsed
	_prices = prices.duplicate()
	_books = books
	_history.append(_prices)
	if _history.size() > int(TRADE_TIME / TICK) + 2:
		_history.pop_front()
	_hud.set_history(_history)
	_refresh_hud()
	_update_figures()


@rpc("authority", "call_remote", "reliable")
func _rpc_rumor(text: String, stock: int, up: bool) -> void:
	_hud.add_rumor(text)
	_help.explain_once("geruecht", "Ein Gerücht nur für dich (rechts): Es kündigt die nächste Eilmeldung an, stimmt aber nicht immer.")
	Sfx.play("pieps", -12.0, 0.0, self)
	_bot_rumor = { "stock": stock, "up": up, "time": _elapsed }


@rpc("authority", "call_remote", "reliable")
func _rpc_traded(stock: int, amount: int) -> void:
	if _hud and stock >= 0 and stock < _prices.size() and amount != 0:
		var cost := absf(amount) * _prices[stock]
		var short: String = Market.STOCKS[stock]["short"]
		if amount > 0:
			_hud.show_trade(stock, "+%d %s   −%s" % [amount, short, BoerseHud.money(cost)], Color(0.55, 1, 0.6))
		else:
			_hud.show_trade(stock, "−%d %s   +%s" % [-amount, short, BoerseHud.money(cost)], Color(1, 0.75, 0.5))
	if CmdLine.has_flag("bot"):
		_bot_trades += 1
		NetworkManager.log_info("Mongo-Börse: Handel %s %+d" % [Market.STOCKS[stock]["short"], amount])


@rpc("authority", "call_remote", "reliable")
func _rpc_crash_ok(stock: int) -> void:
	_crash_ready = false
	_hud.add_rumor("Dein Crash: %s in %d s. Psst!" % [Market.stock_name(stock), int(CRASH_DELAY)])
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_warning(stock: int, seconds: float) -> void:
	_on_warning(stock, seconds)


func _on_warning(stock: int, seconds: float) -> void:
	_hud.show_warning("CRASH-ALARM: %s stürzt gleich ab!" % Market.stock_name(stock), seconds)
	_help.explain_once("alarm", "Crash-Alarm: Wer diese Aktie hat, sollte sie jetzt schnell verkaufen!")
	Sfx.play("sirene", -10.0, 0.0, self)
	_bot_alarm = stock


@rpc("authority", "call_remote", "reliable")
func _rpc_news(text: String, stock: int, crash: bool) -> void:
	_on_news(text, stock, crash)


## Hinweiszeile in den ersten Sekunden, Crash-Knopf zeigen, Schlussphase ansagen.
func _update_help() -> void:
	if _help == null:
		return
	var trading := _running and is_participant()
	_help.step("Grün kauft (+1, +10, Max), rot verkauft (−1, Alle). Der lila Knopf ist dein Crash." \
			if trading and _help.elapsed < HELP_STEP_TIME else "")
	if not trading:
		return
	if _crash_ready and _elapsed >= HELP_CRASH_AT and _elapsed + CRASH_DELAY < TRADE_TIME - 1.0 \
			and _help.explain_once("crash", "Tipp: Der lila Knopf „Crash“ lässt einmal pro Runde eine Aktie abstürzen."):
		_hud.pulse_crash(3.0)
	if TRADE_TIME - _elapsed <= FINAL_TIME:
		_help.explain_once("schluss", "Letzte %d Sekunden: Die Kurse schwanken jetzt stärker!" % int(FINAL_TIME))


func _on_news(text: String, stock: int, crash: bool) -> void:
	_hud.add_news(text, Market.STOCKS[stock]["color"])
	Sfx.play("explosion" if crash else "frage", -12.0 if crash else -8.0, 0.0, self)
	if crash and _bot_alarm == stock:
		_bot_alarm = -1


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(worths: Dictionary) -> void:
	_on_game_over(worths)


func _on_game_over(worths: Dictionary) -> void:
	_running = false
	_help.clear()
	_elapsed = TRADE_TIME
	Sfx.play("gong", -8.0, 0.0, self)
	var best := -INF
	for id: int in worths:
		best = maxf(best, worths[id])
	for id: int in _characters:
		var won: bool = worths.has(id) and is_equal_approx(worths[id], best)
		_characters[id].anim = "cheer" if won else "crouch"
	if worths.has(local_id()):
		_hud.add_news("Handelsschluss! Dein Vermögen: %s" % BoerseHud.money(worths[local_id()]), Color.WHITE)
	_refresh_hud()


# --- Darstellung -----------------------------------------------------------------------

func _own_row() -> PackedFloat32Array:
	return _books.get(local_id(), PackedFloat32Array()) if is_participant() else PackedFloat32Array()


func _worth_of(id: int) -> float:
	var row: PackedFloat32Array = _books.get(id, PackedFloat32Array())
	if row.is_empty():
		return 0.0
	var total := row[0]
	for stock in _prices.size():
		total += row[stock + 1] * _prices[stock]
	return total


func _refresh_hud() -> void:
	if _hud == null:
		return
	_hud.set_trading(_running and is_participant() and _books.has(local_id()), _crash_ready)
	_hud.set_market(_prices, _start_prices, _own_row())
	var entries: Array = []
	for id in players:
		if _books.has(id):
			entries.append([get_player_name(id), _worth_of(id), NetworkManager.get_player_color(id), id == local_id()])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	_hud.set_ranking(entries)


func _build_figures(ids: Array[int]) -> void:
	var spacing := minf(1.3, ROW_WIDTH / maxf(1.0, ids.size() - 1.0))
	for i in ids.size():
		var character: Character = CharacterScene.instantiate()
		_figures.add_child(character)
		character.setup_for_player(ids[i])
		character.position = Vector3((i - (ids.size() - 1) / 2.0) * spacing, 0, 0)
		_characters[ids[i]] = character


## Wer vorn liegt, jubelt; wer viel verloren hat, verkriecht sich.
func _update_figures() -> void:
	for id: int in _characters:
		if not _books.has(id):
			continue
		var gain := _worth_of(id) / Market.START_CASH - 1.0
		_characters[id].anim = "cheer" if gain > 0.1 else ("crouch" if gain < -0.1 else "idle")


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant() or not _books.has(local_id()):
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(0.6, 1.5))
	var row := _own_row()
	# Crash-Warnung: raus aus der Aktie
	if _bot_alarm >= 0 and row[_bot_alarm + 1] > 0 and BotLevel.hits(0.8):
		_request_trade(_bot_alarm, -BoerseHud.ALL)
		return
	# Gerücht: glauben (stimmt ja meistens)
	if not _bot_rumor.is_empty():
		var rumor := _bot_rumor
		_bot_rumor = {}
		if _elapsed - rumor["time"] < EVENT_LEAD.x and BotLevel.hits(0.85):
			if rumor["up"]:
				_request_trade(rumor["stock"], BoerseHud.ALL)
			elif row[rumor["stock"] + 1] > 0:
				_request_trade(rumor["stock"], -BoerseHud.ALL)
			return
	# Einmal pro Runde: Crash auf die Aktie, die die anderen am meisten halten
	if _crash_ready and _elapsed > _bot_crash_at:
		_request_crash(_bot_crash_target())
		return
	var stock := randi() % Market.count()
	if randf() < 0.5:
		_request_trade(stock, randi_range(1, 10))
	elif row[stock + 1] > 0:
		_request_trade(stock, -randi_range(1, int(row[stock + 1])))


func _bot_crash_target() -> int:
	var best := randi() % Market.count()
	var most := -1.0
	var mine := _own_row()
	for stock in Market.count():
		if mine[stock + 1] > 0:
			continue
		var held := 0.0
		for id: int in _books:
			if id != local_id():
				held += _books[id][stock + 1] * _prices[stock]
		if held > most:
			most = held
			best = stock
	return best
