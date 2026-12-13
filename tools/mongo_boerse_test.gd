extends Node
## Test der Mongo-Börse ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_boerse_test.tscn
## Prüft die Marktregeln, eine Runde im Host-Modus (Handel per Klick, Gerüchte, Crash, Abgang,
## Wertung) und mit 12 Spielern, ob alles ins Bild passt. Endet mit 0 (alles gut) oder 1.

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
	_check(a.prices == b.prices, "Startkurse hängen nicht nur von der Saat ab")
	# Kaufen und sofort verkaufen kostet immer etwas
	var bought := a.buy(1, 0, 5)
	_check(bought == 5 and a.shares[1][0] == 5, "Kauf von 5 Stück")
	_check(a.sell(1, 0, 99) == 5 and a.shares[1][0] == 0, "Verkauf von mehr als man hat")
	_check(a.cash[1] < Market.START_CASH, "Hin und her bringt Geld: %.2f" % a.cash[1])
	# Alles kaufen überzieht nie
	var n := a.buy(2, 3, -1)
	_check(n > 0 and a.cash[2] >= 0.0 and a.cash[2] < a.prices[3] * 1.1, "Max-Kauf: %d Stück, Rest %.2f" % [n, a.cash[2]])
	_check(a.buy(2, 3, 1) == 0, "Kauf ohne Geld")
	_check(a.buy(2, 9, 1) == 0 and a.sell(2, -1, 1) == 0 and a.buy(99, 0, 1) == 0, "ungültiger Handel angenommen")
	var worth := a.worth(2)
	a.apply_factor(3, Market.CRASH_FACTOR)
	_check(a.worth(2) < worth * 0.6, "Crash trifft das Depot nicht")
	# Kurse bleiben in Grenzen, Gerüchte stimmen meistens
	for i in 4000:
		a.step(0.25, 1.8)
	for p in a.prices:
		_check(p >= Market.MIN_PRICE and p <= Market.MAX_PRICE, "Kurs außerhalb der Grenzen: %f" % p)
	var right := 0
	for i in 2000:
		var event := a.make_event()
		_check(event["factor"] >= 0.6 and event["factor"] <= 1.5 and event["text"] != "", "Eilmeldung kaputt: %s" % event)
		var rumor := a.make_rumor(event)
		var correct: bool = rumor["stock"] == event["stock"] and rumor["up"] == (event["factor"] > 1.0)
		if rumor["true"]:
			_check(correct, "wahres Gerücht ist falsch")
		right += int(correct)
	_check(right > 1150 and right < 1500, "Gerüchte stimmen %d von 2000 Mal" % right)
	_check(a.make_rumor({ "stock": 0, "factor": 1.3 })["text"].contains("„"), "Gerücht ohne Text")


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
	# Klick auf einen Kaufknopf bei der ersten Aktie
	var price: float = _game._market.prices[0]
	hud.trade_pressed.emit(0, 3)
	_check(_game._market.shares[ME][0] == 3, "Klick-Kauf kommt nicht an")
	_check(_game._market.prices[0] > price, "Kauf bewegt den Kurs nicht")
	_tick(1.0)
	_check(_game._books[ME][1] == 3.0, "Kontostand nicht verteilt")
	_check(_game._history.size() == 2, "Kursverlauf wächst nicht")
	# Mehr als TRADES_PER_SECOND Aufträge auf einmal gehen nicht durch
	for i in 40:
		_game._rpc_trade(1, 1)
	_check(_game._market.shares[ME][1] < 10, "Auftragsbremse wirkt nicht: %d" % _game._market.shares[ME][1])
	# Gerüchte: bis zur dritten Eilmeldung bekommt fast jeder eins
	for step in range(5, 100):
		_tick(1.0 + step * 0.25)
	_check(hud._rumor_lines[0].text != "", "kein Gerücht angekommen")
	_check(hud._news_lines[0].text.contains("%"), "keine Eilmeldung: " + hud._news_lines[0].text)
	# Crash per Klick, nur einmal
	hud.crash_pressed.emit(2)
	_check(not _game._crash_ready and _game._crash_used.has(ME), "Crash nicht angenommen")
	_game._rpc_crash(3)
	_check(_game._crashes.size() == 1, "zweiter Crash angenommen")
	var at: float = _game._crashes[0]["at"]
	_tick(at - _game.CRASH_WARN + 0.01)
	_check(hud._warning.visible, "keine Crash-Warnung")
	_game._events.clear()
	var before: float = _game._market.prices[2]
	_tick(at + 0.01)
	_check(_game._market.prices[2] < before * 0.6, "Crash wirkt nicht: %.1f -> %.1f" % [before, _game._market.prices[2]])
	_check(hud._news_lines[0].text.contains("CRASH"), "Crash nicht gemeldet")
	# Abgang: wird nicht mehr gewertet, Rest läuft weiter
	_game.on_player_left(3)
	_check(not _game._market.has_player(3), "Abgang bleibt im Markt")
	_tick(_game.TRADE_TIME)
	_check(not _ranking.is_empty() and _ranking.back().has(3), "Wertung fehlt oder Abgang vorn: %s" % [_ranking])
	var worths: Dictionary = _game._market.worths()
	var first: int = _ranking[0][0]
	_check(worths[first] >= worths[2 if first == 1 else 1], "Reichster nicht vorn")
	_check(hud._rows[0]["buttons"][0].disabled, "nach Schluss noch Handel möglich")


func _test_layout() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
	await _start_game(ids)
	for i in 8:
		_tick(1.0 + i)
	_game._hud.add_rumor("Ein Mann im Trenchcoat: „Agnes-Tachyon-Labs geht gleich durch die Decke!“")
	_game._hud.show_warning("CRASH-ALARM: Kartoffel-Kraftwerke stürzt gleich ab!", 3.0)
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
