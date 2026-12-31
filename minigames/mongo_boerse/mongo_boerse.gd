extends Minigame
## Mongo-Börse: 90 Sekunden, eine Aktie, ein Kurs, ein Knopf. Der Kurs schwankt kräftig; alle paar
## Sekunden kommt ein Gerücht für alle, farbig nach Wirkung (grün: steigt gleich, rot: fällt gleich,
## gelb: unklar, zappelt). Der Knopf kauft „all in“ oder verkauft alles, beides zum selben Kurs. Wer
## tief kauft und hoch verkauft, hat am Ende das meiste Geld und gewinnt.
##
## Netz: Den Markt führt allein der Server (market.gd). Clients schicken nur Klicks (_rpc_trade) und
## bekommen alle TICK Sekunden Kurs und Kontostände (_rpc_state), Gerüchte gehen an alle (_rpc_rumor).
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung, beim ersten Mal drei Schritte (Farben, Knopf,
## Ziel), in den ersten Sekunden eine Zeile „Grün? Kaufen! Rot? Verkaufen!“, Erklärung beim ersten
## Gerücht jeder Farbe, Rückmeldung jedes eigenen Handels unter dem eigenen Geld.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Market := preload("res://minigames/mongo_boerse/market.gd")
const Scenery := preload("res://minigames/mongo_boerse/boersensaal.gd")
const BoerseHud := preload("res://minigames/mongo_boerse/boerse_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const HELP_STEP_TIME := 20.0

const TRADE_TIME := 90.0
## Hat jemand die Erklärkarte vor sich, öffnet die Börse erst, wenn alle sie zu haben, spätestens nach
## GameHelp.CARD_TIME Sekunden.
const WAIT_TEXT := "Gleich öffnet die Börse. Einige lesen noch die Erklärung …" # loc
const TICK := 0.25
## Abstand der Gerüchte (Sekunden); das erste kommt nach FIRST_RUMOR, keins mehr kurz vor Schluss.
const RUMOR_GAP := Vector2(4.5, 6.5)
const FIRST_RUMOR := 2.5
const LAST_RUMOR := 5.0
## Höchstens so viele Klicks pro Sekunde und Spieler.
const TRADES_PER_SECOND := 3.0
## Die Figuren stehen in einer Reihe hinter dem Tresen.
const ROW_WIDTH := 11.0
const MOOD_HELP: Array[String] = [ # loc
	"Grünes Gerücht: Der Kurs steigt gleich. Jetzt kaufen!",
	"Rotes Gerücht: Der Kurs fällt gleich. Jetzt verkaufen!",
	"Gelbes Gerücht: Unklar, der Kurs wackelt gleich stark. Rauf oder runter?",
]

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _figures: Node3D = $Figures

var _hud: BoerseHud
var _scenery: Scenery
var _trend := 0.0
var _market: Market # verändert nur der Server
var _price := Market.START_PRICE
## Peer-ID -> [Bargeld, Stück] (Server: maßgeblich, Clients: zuletzt gemeldet)
var _books: Dictionary = {}
var _history := PackedFloat32Array()
var _elapsed := 0.0
var _running := false
var _opened := false # Handel hat begonnen (bleibt nach dem Schluss true)
var _started := false # start() ist gelaufen
var _card_open := false # eigene Erklärkarte ist zu sehen
var _characters: Dictionary = {} # Peer-ID -> Character

# Nur Server
var _reading: Dictionary = {} # Peer-ID -> Restzeit: liest noch die Erklärkarte
var _tick_timer := 0.0
var _next_rumor_at := FIRST_RUMOR
var _trade_budget: Dictionary = {}
var _trade_count: Dictionary = {}
var _rumor_count := 0

# Nur Testbots
var _bot_timer := 1.0
var _bot_plan := 0 # 1: kaufen, -1: verkaufen, 0: nichts
var _bot_trades := 0
var _help: CanvasLayer


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_market = Market.new(p_players, GameManager.round_seed)
	_price = _market.price
	_history = PackedFloat32Array([_price])
	_books = _market.books()
	for id in p_players:
		_trade_budget[id] = TRADES_PER_SECOND
		_trade_count[id] = 0
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(self)
	_build_figures(p_players)
	_hud = BoerseHud.new()
	_hud_layer.add_child(_hud)
	_hud.chart.span = int(TRADE_TIME / TICK) + 1
	_hud.trade_pressed.connect(_request_trade)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_help = GameHelp.make(self, "mongo_boerse")
	_help.intro_center = 0.52
	# Unter dem Knopf ist Platz (dort stehen nur die Händler)
	_help.step_bottom = 48.0
	_help.note_top = 0.8
	_refresh_hud()
	if is_participant() and not NetworkManager.is_dedicated_server() and GameHelp.is_new("mongo_boerse"):
		rpc_server(&"_rpc_reading", true)


func start() -> void:
	_started = true
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_hud()
	var steps: Array = [ # loc
		"Gerüchte: grün = Kurs steigt gleich, rot = Kurs fällt gleich, gelb = unklar.",
		"Ein Knopf: Kaufen steckt all dein Geld in die Aktie, Verkaufen macht alles wieder zu Geld.",
		"Tief kaufen, hoch verkaufen. Am Ende gewinnt, wer das meiste Geld hat.",
	] if is_participant() else []
	_card_open = _help.intro("Kauf tief, verkauf hoch!", tr("Grün kaufen, rot verkaufen."), Color(0.6, 0.85, 1), steps) # loc
	if is_server():
		_open_if_ready()


## Client -> Server: Liest der Spieler gerade die Erklärkarte? (true aus setup(), vor dem Start)
@rpc("any_peer", "call_remote", "reliable")
func _rpc_reading(on: bool) -> void:
	var id := get_sender_id()
	if not is_server() or not players.has(id):
		return
	if not on:
		_reading.erase(id)
		_open_if_ready()
	elif not _started:
		_reading[id] = GameHelp.CARD_TIME


## Nur Server: Handel eröffnen, sobald keiner mehr liest.
func _open_if_ready() -> void:
	if not _started or _opened or not _reading.is_empty():
		return
	_on_open()
	rpc_clients(&"_rpc_open")


@rpc("authority", "call_remote", "reliable")
func _rpc_open() -> void:
	_on_open()


func _on_open() -> void:
	if _opened:
		return
	_opened = true
	_running = true
	_hud.add_line("Die Börse ist offen! Achte auf die Farben.")
	_refresh_hud()


func on_player_left(id: int) -> void:
	if not is_ending(): # beim Siegerbild steht das Vermögen schon fest
		_market.remove_player(id)
	_books.erase(id)
	_reading.erase(id)
	_open_if_ready()


func force_finish() -> void:
	finish(make_ranking(_market.worths()))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _card_open and not _help.is_card_open():
		_card_open = false
		rpc_server(&"_rpc_reading", false)
	if is_server() and _started and not _opened:
		for id: int in _reading.keys():
			_reading[id] -= delta
			if _reading[id] <= 0.0:
				_reading.erase(id)
		_open_if_ready()
	if _running:
		var before := TRADE_TIME - _elapsed
		_elapsed = minf(_elapsed + delta, TRADE_TIME)
		if is_participant():
			Sfx.countdown(before, TRADE_TIME - _elapsed, self)
		_bot_tick(delta)
	_hud.set_time(TRADE_TIME - _elapsed, _running, not _opened)
	if _help:
		if _started and not _opened:
			_help.step(WAIT_TEXT)
		else:
			_help.step(tr("Grünes Gerücht? Kaufen! Rotes? Verkaufen!") \
					if _running and is_participant() and _elapsed < HELP_STEP_TIME else "")
	if is_server() and _running and GameManager.phase == GameManager.Phase.PLAYING:
		for id: int in _trade_budget:
			_trade_budget[id] = minf(TRADES_PER_SECOND, _trade_budget[id] + delta * TRADES_PER_SECOND)
		_tick_timer -= delta
		if _tick_timer <= 0.0:
			_tick_timer += TICK
			_server_tick(TICK)


# --- Server: Markt ---------------------------------------------------------------------

func _server_tick(dt: float) -> void:
	_market.step(dt)
	var books := _market.books()
	_apply_state(_elapsed, _market.price, books)
	rpc_clients(&"_rpc_state", _elapsed, _market.price, books)
	if _elapsed >= _next_rumor_at and _elapsed < TRADE_TIME - LAST_RUMOR:
		_next_rumor_at = _elapsed + _market.rng.randf_range(RUMOR_GAP.x, RUMOR_GAP.y)
		var rumor := _market.make_rumor()
		_rumor_count += 1
		NetworkManager.log_info("Mongo-Börse: Gerücht %s %s" % [["gut", "schlecht", "gelb"][rumor["mood"]],
				"(stimmt)" if rumor["true"] else "(stimmt nicht)"])
		_on_rumor(rumor["text"], rumor["mood"])
		rpc_clients(&"_rpc_rumor", rumor["text"], rumor["mood"])
	if _elapsed >= TRADE_TIME:
		_server_end()


func _server_end() -> void:
	_running = false
	var worths := _market.worths()
	var text := PackedStringArray()
	for id: int in worths:
		report_record([id], worths[id])
		text.append("%s %d (%d Aufträge)" % [get_player_name(id), roundi(worths[id]), _trade_count.get(id, 0)]) # noloc
	NetworkManager.log_info("Mongo-Börse: Endstand %s, %d Gerüchte" % [", ".join(text), _rumor_count])
	_on_game_over(worths)
	rpc_clients(&"_rpc_game_over", worths)
	finish_after(make_ranking(worths))


## buy: true kauft all in, false verkauft alles (passt das nicht zur Lage, passiert nichts).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_trade(buy: bool) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _running or not _market.has_player(id) or _trade_budget.get(id, 0.0) < 1.0:
		return
	_trade_budget[id] -= 1.0
	var done := _market.buy(id) if buy else _market.sell(id)
	if not done:
		return
	_trade_count[id] += 1
	_books[id] = _market.books()[id]
	_send_private(id, &"_rpc_traded", buy, _market.price, _market.worth(id))


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


# --- Clients ---------------------------------------------------------------------------

func _request_trade() -> void:
	if not _running or not is_participant() or not _books.has(local_id()):
		return
	Sfx.play("druck", -14.0, 0.05, self)
	rpc_server(&"_rpc_trade", not _is_invested())


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(elapsed: float, price: float, books: Dictionary) -> void:
	_apply_state(elapsed, price, books)


func _apply_state(elapsed: float, price: float, books: Dictionary) -> void:
	if not _running:
		return
	_elapsed = elapsed
	_trend = clampf(lerpf(_trend, (price / _price - 1.0) * 30.0, 0.35), -1.0, 1.0)
	_scenery.set_trend(_trend)
	_price = price
	_books = books
	_plot(elapsed, price)
	_hud.chart.history = _history
	if not _is_invested():
		_hud.chart.buy_price = 0.0
	_hud.chart.queue_redraw()
	_refresh_hud()
	_update_figures()


## Kurs an die Stelle im Graphen, die zur Uhr gehört. Kurse kommen unzuverlässig an: Fehlt einer, läuft die
## Linie gerade bis zum nächsten, statt dass der ganze Graph kürzer wird.
func _plot(elapsed: float, price: float) -> void:
	var at := clampi(roundi(elapsed / TICK), 0, _hud.chart.span - 1)
	var last := _history.size() - 1
	for i in range(last + 1, at):
		_history.append(lerpf(_history[last], price, float(i - last) / (at - last)))
	if at > last:
		_history.append(price)
	else:
		_history[at] = price


@rpc("authority", "call_remote", "reliable")
func _rpc_rumor(text: Variant, mood: int) -> void:
	_on_rumor(text, mood)


func _on_rumor(text: Variant, mood: int) -> void:
	_hud.add_rumor(Loc.render(text), mood)
	_hud.chart.marks.append([_history.size() - 1, mood])
	_hud.chart.queue_redraw()
	Sfx.play(["pieps", "faellt", "frage"][mood], -10.0, 0.0, self)
	if is_participant() and _running:
		_help.explain_once("geruecht_%d" % mood, MOOD_HELP[mood])
	_bot_plan = [1, -1, 1 if randf() < 0.5 else -1][mood]
	_bot_timer = BotLevel.reaction(randf_range(0.4, 1.2))


@rpc("authority", "call_remote", "reliable")
func _rpc_traded(bought: bool, price: float, worth: float) -> void:
	# Eigenen Kontostand gleich nachziehen, damit der Knopf sofort umspringt (nicht erst beim nächsten Tick)
	_books[local_id()] = PackedFloat32Array([0.0, worth / price] if bought else [worth, 0.0])
	_refresh_hud()
	if bought:
		_hud.chart.buy_price = price
		_hud.show_trade(tr("gekauft bei %d T") % roundi(price), Color(0.75, 1, 0.8))
	else:
		_hud.chart.buy_price = 0.0
		_hud.burst(worth >= Market.START_CASH)
		_hud.show_trade(tr("verkauft bei %d T") % roundi(price),
				BoerseHud.mood_color(Market.Mood.GOOD if worth >= Market.START_CASH else Market.Mood.BAD))
	_hud.chart.queue_redraw()
	if CmdLine.has_flag("bot"):
		_bot_trades += 1
		NetworkManager.log_info("Mongo-Börse: Handel %s bei %d" % ["Kauf" if bought else "Verkauf", roundi(price)])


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
		if won:
			_scenery.celebrate((_characters[id] as Character).global_position)
	if worths.has(local_id()):
		_hud.add_line(tr("Handelsschluss! Dein Geld: %s") % BoerseHud.money(worths[local_id()]))
	_refresh_hud()


# --- Darstellung -----------------------------------------------------------------------

func _is_invested() -> bool:
	var row: PackedFloat32Array = _books.get(local_id(), PackedFloat32Array())
	return row.size() > 1 and row[1] > 0.0


func _worth_of(id: int) -> float:
	var row: PackedFloat32Array = _books.get(id, PackedFloat32Array())
	return row[0] + row[1] * _price if row.size() > 1 else 0.0


func _refresh_hud() -> void:
	if _hud == null:
		return
	var mine := is_participant() and _books.has(local_id())
	_hud.set_trading(_running and mine, _is_invested())
	_hud.set_worth(_worth_of(local_id()) if mine else -1.0)


func _build_figures(ids: Array[int]) -> void:
	var spacing := minf(1.3, ROW_WIDTH / maxf(1.0, ids.size() - 1.0))
	for i in ids.size():
		var character: Character = CharacterScene.instantiate()
		_figures.add_child(character)
		character.setup_for_player(ids[i])
		character.position = Vector3((i - (ids.size() - 1) / 2.0) * spacing, 0, 0)
		character.rotation.y = PI # Figur blickt nach -Z, Theke und Kamera liegen bei +Z
		_characters[ids[i]] = character
		_scenery.add_pile(ids[i], character.position.x)


## Wer vorn liegt, jubelt; wer viel verloren hat, verkriecht sich.
func _update_figures() -> void:
	for id: int in _characters:
		if not _books.has(id):
			continue
		var gain := _worth_of(id) / Market.START_CASH - 1.0
		_scenery.set_worth(id, gain + 1.0)
		_characters[id].anim = "cheer" if gain > 0.1 else ("crouch" if gain < -0.1 else "idle")


# --- Testbots (--bot) ------------------------------------------------------------------

## Glaubt dem letzten Gerücht (nach Stärke mal mehr, mal weniger), nimmt Gewinne mit und kauft ab und
## zu auf gut Glück nach.
func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant() or not _books.has(local_id()):
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(randf_range(0.8, 1.6))
	var invested := _is_invested()
	var plan := _bot_plan
	_bot_plan = 0
	if plan != 0 and BotLevel.hits(0.85):
		if (plan > 0) != invested:
			_request_trade()
		return
	var bought := _hud.chart.buy_price
	if invested and bought > 0.0 and _price > bought * 1.2 and randf() < 0.5:
		_request_trade() # Gewinn mitnehmen
	elif not invested and randf() < 0.12:
		_request_trade()
