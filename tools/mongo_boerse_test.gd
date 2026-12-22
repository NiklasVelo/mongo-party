extends Node
## Test der Mongo-Börse ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_boerse_test.tscn
## Prüft die Marktregeln (eine Aktie, ein Kurs, all in), dass Gerüchte den Kurs spürbar in ihre
## Richtung bewegen, eine Runde im Host-Modus (ein Knopf, Gerüchte in Farbe, Abgang, Wertung) und mit
## 12 Spielern, ob alles ins Bild passt. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/mongo_boerse/mongo_boerse.tscn")
const Market := preload("res://minigames/mongo_boerse/market.gd")
const Info: MinigameInfo = preload("res://minigames/mongo_boerse/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1

var _game: Node3D
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_market()
	_test_rumors()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9
	await _test_round()
	await _test_layout()
	_game.free()
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _test_market() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(Info.min_players == 2 and Info.max_players == 12, "Spielerzahl nicht 2 bis 12")
	var a := Market.new([1, 2], 7)
	var b := Market.new([2, 1], 7)
	for i in 200:
		a.step(0.25)
		b.step(0.25)
	_check(is_equal_approx(a.price, b.price), "Kursverlauf hängt nicht nur von der Saat ab")
	# All in: alles Geld in Aktien, zum selben Kurs wieder raus (kein Kauf- und Verkaufskurs)
	var price := a.price
	_check(a.buy(1) and a.cash[1] == 0.0 and is_equal_approx(a.shares[1], Market.START_CASH / price), "All-in-Kauf")
	_check(a.is_invested(1) and not a.is_invested(2), "Wer Aktien hat")
	_check(not a.buy(1), "zweiter Kauf ohne Geld angenommen")
	_check(is_equal_approx(a.worth(1), Market.START_CASH), "Vermögen direkt nach dem Kauf: %.2f" % a.worth(1))
	_check(a.sell(1) and is_equal_approx(a.cash[1], Market.START_CASH) and a.shares[1] == 0.0,
			"Kaufen und sofort verkaufen kostet oder bringt etwas: %.2f" % a.cash[1])
	_check(not a.sell(1), "Verkauf ohne Aktien angenommen")
	_check(not a.buy(99) and not a.sell(99), "Handel eines Unbekannten angenommen")
	# Tief kaufen, hoch verkaufen bringt Geld, umgekehrt kostet es
	a.buy(1)
	a.buy(2)
	a.price *= 1.5
	a.sell(1)
	_check(is_equal_approx(a.worth(1), Market.START_CASH * 1.5), "Kursgewinn kommt nicht an: %.2f" % a.worth(1))
	a.price /= 3.0
	_check(is_equal_approx(a.worth(2), Market.START_CASH * 0.5), "Kursverlust kommt nicht an: %.2f" % a.worth(2))
	_check(a.books()[1].size() == 2, "Kontostand hat nicht genau Bargeld und Stück")
	# Kurs bleibt in Grenzen und schwankt deutlich (im Schnitt über 4 % je Sekunde)
	var c := Market.new([1], 3)
	var moved := 0.0
	for i in 4000:
		var before := c.price
		c.step(1.0)
		moved += absf(log(c.price / before))
		_check(c.price >= Market.MIN_PRICE and c.price <= Market.MAX_PRICE, "Kurs außerhalb der Grenzen: %f" % c.price)
	_check(moved / 4000.0 > 0.04, "Kurs schwankt zu wenig: %.3f je Sekunde" % (moved / 4000.0))


## Jede Farbe kommt vor, und der Kurs folgt ihr spürbar: grün steigt, rot fällt, gelb bewegt viel.
func _test_rumors() -> void:
	var counts := [0, 0, 0]
	var sums := [0.0, 0.0, 0.0]
	var right := [0, 0]
	var quiet := 0.0
	var quiet_runs := 0
	for run in 900:
		var m := Market.new([1], 1000 + run)
		for i in 20:
			m.step(0.25)
		var before := m.price
		var rumor := m.make_rumor()
		_check(rumor["text"].contains("„") and rumor["text"].length() < 120, "Gerücht kaputt: %s" % rumor)
		for i in int((Market.DELAY.y + Market.DURATION.y) / 0.25) + 1:
			m.step(0.25)
		var change := log(m.price / before)
		var mood: int = rumor["mood"]
		counts[mood] += 1
		sums[mood] += change if mood != Market.Mood.MIXED else absf(change)
		if mood != Market.Mood.MIXED and rumor["true"]:
			right[mood] += int((change > 0.0) == (mood == Market.Mood.GOOD))
		# Zum Vergleich: dieselbe Zeit ohne Gerücht
		var calm := Market.new([1], 5000 + run)
		var start := calm.price
		for i in int((Market.DELAY.y + Market.DURATION.y) / 0.25) + 1:
			calm.step(0.25)
		quiet += absf(log(calm.price / start))
		quiet_runs += 1
	for mood in 3:
		_check(counts[mood] > 150, "Farbe %d kommt zu selten: %d von 900" % [mood, counts[mood]])
	var good: float = sums[0] / counts[0]
	var bad: float = sums[1] / counts[1]
	var mixed: float = sums[2] / counts[2]
	_check(good > 0.15, "grüne Gerüchte heben den Kurs kaum: %+.3f" % good)
	_check(bad < -0.15, "rote Gerüchte senken den Kurs kaum: %+.3f" % bad)
	_check(mixed > quiet / quiet_runs * 1.2, "gelbe Gerüchte bewegen nicht mehr als Ruhe: %.3f gegen %.3f" % [mixed, quiet / quiet_runs])
	_check(right[0] > counts[0] * 0.65 and right[1] > counts[1] * 0.65,
			"Kurs folgt wahren Gerüchten zu selten: %s von %s" % [right, counts])


func _start_game(ids: Array[int]) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids:
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	_ranking = []
	GameManager.round_seed = 4711 + ids.size()
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.set_process(false) # die Zeit schaltet der Test weiter
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _tick(to: float) -> void:
	_game._elapsed = to
	_game._server_tick(_game.TICK)


func _test_round() -> void:
	await _start_game([1, 2, 3] as Array[int])
	var hud: Control = _game._hud
	_check(hud.visible, "Oberfläche nach dem Start unsichtbar")
	var buttons := hud.find_children("*", "Button", true, false)
	_check(buttons.size() == 1, "nicht genau ein Knopf: %d" % buttons.size())
	_check(not hud.button.disabled and hud.button.text.contains("KAUFEN"), "Knopf am Start: %s" % hud.button.text)
	# Klick: all in zum aktuellen Kurs
	var price: float = _game._market.price
	hud.button.pressed.emit()
	_check(_game._market.cash[ME] == 0.0 and _game._market.is_invested(ME), "Klick-Kauf kommt nicht an")
	_check(is_equal_approx(_game._market.price, price), "Kauf bewegt den Kurs")
	_check(is_equal_approx(hud.chart.buy_price, price), "Kaufkurs fehlt im Graphen")
	_check(hud.feedback_text().begins_with("gekauft"), "keine Rückmeldung zum Kauf: " + hud.feedback_text())
	_check(hud.button.text.contains("VERKAUFEN") and hud.is_sell_button(), "Knopf wird nicht zu Verkaufen: %s" % hud.button.text)
	_tick(1.0)
	_check(_game._books[ME][1] > 0.0, "Kontostand nicht verteilt")
	_check(_game._history.size() == 2, "Kursverlauf wächst nicht")
	hud.button.pressed.emit()
	_check(not _game._market.is_invested(ME) and hud.button.text.contains("KAUFEN"), "Klick-Verkauf kommt nicht an")
	_check(is_equal_approx(_game._market.cash[ME], Market.START_CASH * _game._market.price / price),
			"Verkauf nicht zum selben Kurs: %.2f" % _game._market.cash[ME])
	_check(hud.chart.buy_price == 0.0, "Kauflinie bleibt nach dem Verkauf")
	# Klickbremse: höchstens TRADES_PER_SECOND auf einmal
	var count: int = _game._trade_count[ME]
	for i in 20:
		_game._rpc_trade(i % 2 == 0)
	_check(_game._trade_count[ME] - count <= int(_game.TRADES_PER_SECOND), "Klickbremse wirkt nicht")
	# Gerüchte kommen für alle in ihrer Farbe und markieren den Graphen
	for step in range(5, 60):
		_tick(1.0 + step * 0.25)
	var line: Label = hud.newest_rumor()
	_check(line.text.contains("„"), "kein Gerücht angekommen: " + line.text)
	_check(not hud.chart.marks.is_empty(), "Gerücht nicht im Graphen markiert")
	var mood: int = hud.chart.marks[-1][1]
	_check(line.get_theme_color("font_color") == Market.MOOD_COLORS[mood], "Gerücht nicht in seiner Farbe")
	# Abgang: wird nicht mehr gewertet, Rest läuft weiter
	_game.on_player_left(3)
	_check(not _game._market.has_player(3), "Abgang bleibt im Markt")
	_game._rpc_trade(true)
	_tick(_game.TRADE_TIME)
	_check(not _ranking.is_empty() and _ranking.back().has(3), "Wertung fehlt oder Abgang vorn: %s" % [_ranking])
	var worths: Dictionary = _game._market.worths()
	var first: int = _ranking[0][0]
	_check(worths[first] >= worths[2 if first == 1 else 1], "Reichster nicht vorn")
	_check(hud.button.disabled, "nach Schluss noch Handel möglich")
	_check(_game._history.size() <= hud.chart.span, "Graph läuft über: %d" % _game._history.size())


func _test_layout() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
	await _start_game(ids)
	for i in 8:
		_tick(1.0 + i)
	for mood in 3:
		_game._on_rumor("Ein Mann im Trenchcoat: „Ein Wal wurde vor der Zentrale der Mongo AG gesichtet“", mood)
	_game._hud.button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var lowest := 0.0
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button or node is PanelContainer):
			_check(screen.grow(1.0).encloses(node.get_global_rect()), "ragt hinaus: %s %s" % [node.name, node.get_global_rect()])
			lowest = maxf(lowest, node.get_global_rect().end.y)
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var head := camera.unproject_position(figure.global_position + Vector3.UP * 1.6)
		var feet := camera.unproject_position(figure.global_position)
		_check(screen.has_point(head) and head.y > lowest - 20.0, "Figur %d hinter der Anzeige: Kopf %s, Anzeige bis %d" % [id, head, lowest])
		_check(feet.y > lowest + 80.0 and feet.y < screen.size.y + 40.0, "Figur %d schwebt: Füße bei %s" % [id, feet])
		var to_camera := (camera.global_position - figure.global_position) * Vector3(1, 0, 1)
		_check((-figure.global_basis.z.normalized()).dot(to_camera.normalized()) > 0.7, "Figur %d steht mit dem Rücken zur Kamera" % id)
