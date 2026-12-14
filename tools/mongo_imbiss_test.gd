extends Node
## Test des Mongo-Imbiss ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_imbiss_test.tscn
## Prüft die Marktregeln (Kundenwahl, Preis, Zutaten, Werbung, Ratten, Kammerjäger, Teams,
## Rattenplage), eine Runde im Host-Modus (Klicks, Abgang, Wertung, Rekord) und mit 12 Spielern,
## ob alles ins Bild passt. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/mongo_imbiss/mongo_imbiss.tscn")
const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")
const Hud := preload("res://minigames/mongo_imbiss/imbiss_hud.gd")
const Info: MinigameInfo = preload("res://minigames/mongo_imbiss/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1

var _game: Node3D
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_rules()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9
	await _test_round()
	await _test_teams()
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


## Spielt eine Runde Markt nur mit den Regeln durch und liefert die verkauften Portionen.
func _simulate(rules: Rules, seconds: float) -> Dictionary:
	var t := 0.0
	while t < seconds:
		rules.step(0.25, t)
		for id: int in rules.cash:
			if rules.stock[id] < 5:
				rules.buy_stock(id)
		t += 0.25
	return rules.sold.duplicate()


func _test_rules() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(Info.min_players == 2 and Info.max_players == 12, "Spielerzahl nicht 2 bis 12")
	_check(Info.mutations.size() == 1 and Info.mutations[0].id == "rattenplage", "Mutation fehlt")
	var a := Rules.new([1, 2, 3], 7)
	var b := Rules.new([1, 2, 3], 7)
	_check(a.dish == b.dish, "Gerichte hängen nicht nur von der Saat ab")
	_check(a.dish[1] != a.dish[2] and a.dish[2] != a.dish[3], "zwei Buden mit demselben Gericht")
	# Preis
	_check(a.set_price(1, 8) and a.price[1] == 8, "Preis setzen")
	_check(not a.set_price(1, 0) and not a.set_price(1, Rules.PRICE_MAX + 1) and not a.set_price(9, 5), "ungültiger Preis angenommen")
	a.set_price(1, Rules.START_PRICE)
	# Zutaten
	_check(a.buy_stock(1) and a.stock[1] == Rules.START_STOCK + Rules.PACK and a.cash[1] == Rules.START_CASH - Rules.PACK_COST,
			"Zutaten kaufen")
	while a.buy_stock(1):
		pass
	_check(a.stock[1] <= Rules.MAX_STOCK and a.cash[1] >= 0.0, "Vorrat über das Maximum oder Kasse im Minus")
	# Werbung: höchstens AD_MAX Sekunden im Voraus
	var c := Rules.new([1, 2, 3], 8)
	_check(c.advertise(1) and c.ad_left[1] == Rules.AD_TIME and c.cash[1] == Rules.START_CASH - Rules.AD_COST, "Werbung")
	_check(c.advertise(1) and not c.advertise(1), "Werbung über AD_MAX hinaus")
	_check(c.appeal(1) > c.appeal(2), "Werbung macht die Bude nicht attraktiver")
	# Ratten
	var r := Rules.new([1, 2, 3], 9)
	_check(not r.send_rats(1, 1), "Ratten an sich selbst")
	_check(r.send_rats(1, 2) and r.rats_left[2] == Rules.RAT_TIME and r.cash[1] == Rules.START_CASH - Rules.RAT_COST,
			"Ratten schicken")
	_check(not r.send_rats(1, 3), "Ratten trotz Wartezeit")
	_check(not r.send_rats(3, 2), "zweite Rattenladung in dieselbe Küche")
	_check(r.appeal(2) < r.appeal(3) - 2.0, "Ratten vertreiben keine Kunden")
	var stock_before: int = r.stock[2]
	for i in 13:
		r.step(0.25, 0.0)
	_check(stock_before - r.stock[2] - r.sold[2] == 1, "Ratten fressen nicht eine Portion in 3 s")
	_check(r.call_guard(2) and r.rats_left[2] == 0.0 and r.guard_left[2] == Rules.GUARD_TIME, "Kammerjäger")
	_check(not r.call_guard(2), "Kammerjäger ohne Ratten")
	for i in 40: # 10 s: Wartezeit vorbei, Schutz noch 5 s
		r.step(0.25, 0.0)
	_check(r.cooldown[1] == 0.0 and r.guard_left[2] > 0.0 and not r.send_rats(1, 2), "Ratten trotz Kammerjäger-Schutz")
	_check(r.send_rats(1, 3), "Ratten nach der Wartezeit")
	# Ratten verschwinden von selbst
	for i in int(Rules.RAT_TIME / 0.25) + 2:
		r.step(0.25, 0.0)
	_check(r.rats_left[3] == 0.0, "Ratten bleiben ewig")
	# Teams: keine Ratten an Teamkameraden
	var t := Rules.new([1, 2, 3, 4], 10, { 1: 0, 2: 0, 3: 1, 4: 1 })
	_check(not t.send_rats(1, 2) and t.send_rats(1, 3), "Ratten im Team")
	# Kunden: billig verkauft mehr, Wucher verkauft fast nichts
	var m := Rules.new([1, 2, 3, 4], 11)
	m.set_price(1, 3)
	m.set_price(2, 5)
	m.set_price(3, 5)
	m.set_price(4, 12)
	var sold := _simulate(m, 120.0)
	_check(sold[1] > sold[2] and sold[1] > sold[3], "Billigbude verkauft nicht am meisten: %s" % [sold])
	_check(sold[4] * 5 < sold[2], "Wucherbude verkauft zu viel: %s" % [sold])
	_check(m.rep[1] > 0.0 and m.rep[4] <= 0.0, "Ruf folgt den Preisen nicht: %s" % [m.rep])
	var total := 0
	for id: int in sold:
		total += sold[id]
	var expected := 120.0 * (Rules.CUSTOMERS_BASE + 4 * Rules.CUSTOMERS_PER_STAND) * (1.0 + (Rules.RUSH_FACTOR - 1.0) * 20.0 / 120.0)
	_check(total > expected * 0.6 and total <= expected + 1.0, "Kundenzahl %d, erwartet bis %.0f" % [total, expected])
	# Alle viel zu teuer: die Kunden gehen heim
	var w := Rules.new([1, 2], 12)
	w.set_price(1, 12)
	w.set_price(2, 12)
	var greedy := _simulate(w, 60.0)
	_check(greedy[1] + greedy[2] < 60.0 * (Rules.CUSTOMERS_BASE + 2 * Rules.CUSTOMERS_PER_STAND) * 0.5,
			"Kunden kaufen trotz Wucher überall: %s" % [greedy])
	# Leerer Vorrat: niemand kauft dort
	var e := Rules.new([1, 2], 13)
	e.stock[1] = 0
	for i in 40:
		e.step(0.25, 0.0)
	_check(e.sold[1] == 0 and e.sold[2] > 0, "Verkauf ohne Vorrat")
	# Rattenplage
	var p := Rules.new([1, 2, 3], 14, {}, true)
	_check(p.rat_cost() == Rules.PLAGUE_RAT_COST, "Rattenplage: Ratten nicht billiger")
	var plagued := 0
	for i in int(Rules.PLAGUE_EVERY / 0.25) + 1:
		for event: Dictionary in p.step(0.25, 0.0):
			plagued += int(event["type"] == "plague")
	_check(plagued == 1, "Rattenplage: %d wilde Ratten in %d s" % [plagued, Rules.PLAGUE_EVERY])
	# Abgang
	p.remove_player(2)
	_check(not p.has_player(2) and not p.books().has(2), "Abgang bleibt im Markt")
	for i in 200:
		p.step(0.25, 0.0) # darf nicht abstürzen
	_check(Hud.money(1234.4) == "1.234 T", "Geldanzeige: " + Hud.money(1234.4))


func _start_game(ids: Array[int], teams: Array = [], mutation := "") -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids:
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	_ranking = []
	GameManager.round_seed = 4711 + ids.size()
	_game = GameScene.instantiate()
	_game.players = ids
	_game.teams = teams
	_game.info = Info
	_game.mutation = mutation
	add_child(_game)
	_game.set_process(false) # die Zeit schaltet der Test weiter
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, teams)
	_game.start()
	await get_tree().process_frame


func _tick(to: float) -> void:
	_game._elapsed = to
	for id: int in _game._budget:
		_game._budget[id] = _game.ACTIONS_PER_SECOND
	_game._server_tick(_game.TICK)


func _test_round() -> void:
	await _start_game([1, 2, 3] as Array[int], [], "rattenplage")
	var hud: Control = _game._hud
	var rules: Rules = _game._rules
	_check(hud.visible, "Oberfläche nach dem Start unsichtbar")
	_check(rules.plague, "Mutation kommt nicht im Markt an")
	_check(_game._stands.size() == 3 and _game._characters.size() == 3, "Buden oder Figuren fehlen")
	# Klicks: Preis, Zutaten, Werbung
	hud._price_buttons[1].pressed.emit()
	_check(rules.price[ME] == Rules.START_PRICE + 1, "Preisklick kommt nicht an")
	hud._stock_button.pressed.emit()
	_check(rules.stock[ME] == Rules.START_STOCK + Rules.PACK, "Zutatenklick kommt nicht an")
	hud._ad_button.pressed.emit()
	_check(rules.ad_left[ME] > 0.0, "Werbeklick kommt nicht an")
	_check(hud._news_lines[0].text.contains("Werbung"), "Werbung nicht gemeldet")
	_tick(1.0)
	_check(_game._books[ME][Rules.Col.PRICE] == Rules.START_PRICE + 1, "Stand nicht verteilt")
	_check(hud._price_label.text == "%d T" % (Rules.START_PRICE + 1), "Preis nicht angezeigt")
	# Ratten per Klick auf die Rangliste
	var row := -1
	for i in hud._rank_ids.size():
		if hud._rank_ids[i] == 2:
			row = i
	_check(row >= 0 and not hud._rank_rats[row].disabled, "Rattenknopf für Spieler 2 fehlt oder ist aus")
	if row >= 0:
		hud._rank_rats[row].pressed.emit()
	_check(rules.rats_left[2] > 0.0, "Rattenklick kommt nicht an")
	_check(hud._news_lines[0].text.contains("Ratten"), "Ratten nicht gemeldet")
	_tick(1.25)
	_check(_game._stands[2]._rats[0].visible, "Ratten an der Bude unsichtbar")
	# Klickbremse
	var actions_before: int = _game._actions[ME]
	_game._budget[ME] = _game.ACTIONS_PER_SECOND
	for i in 30:
		_game._rpc_action(Hud.Action.PRICE, 1 + i % 12)
	var done: int = _game._actions[ME] - actions_before
	_check(done == int(_game.ACTIONS_PER_SECOND), "Klickbremse: %d von 30 Klicks angenommen" % done)
	rules.set_price(ME, 4)
	# Eigene Ratten: Warnung und Kammerjäger
	rules.rats_left[ME] = 5.0
	rules.guard_left[ME] = 0.0
	_tick(1.5)
	_check(hud._warning.visible and not hud._guard_button.disabled, "keine Rattenwarnung oder Kammerjäger aus")
	hud._guard_button.pressed.emit()
	_check(rules.rats_left[ME] == 0.0, "Kammerjäger-Klick kommt nicht an")
	# Kunden laufen (nur Bild)
	var t := 2.0
	while t < 30.0:
		_tick(t)
		t += 0.25
	_check(not _game._customers.is_empty(), "keine Kunden zu sehen")
	_check(rules.sold[ME] > 0, "nichts verkauft")
	# Abgang: wird nicht mehr gewertet, Rest läuft weiter
	_game.on_player_left(3)
	_check(not rules.has_player(3), "Abgang bleibt im Markt")
	_game._move_customers(0.5)
	_tick(_game.MARKET_TIME)
	_check(not _ranking.is_empty() and _ranking.back().has(3), "Wertung fehlt oder Abgang vorn: %s" % [_ranking])
	var money: Dictionary = rules.moneys()
	var first: int = _ranking[0][0]
	_check(money[first] >= money[2 if first == 1 else 1], "Reichster nicht vorn")
	_check(_game.get_record_entries().size() == 2, "Rekorde nicht gemeldet: %s" % [_game.get_record_entries()])
	_check(hud._stock_button.disabled and hud._rank_rats[0].disabled, "nach Schluss noch Klicks möglich")


func _test_teams() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids, [[1, 3], [2, 4]])
	var hud: Control = _game._hud
	for i in hud._rank_ids.size():
		if hud._rank_ids[i] == 3:
			_check(hud._rank_rats[i].disabled, "Rattenknopf beim Teamkameraden aktiv")
		if hud._rank_ids[i] == 2:
			_check(not hud._rank_rats[i].disabled, "Rattenknopf beim Gegner aus")
	_game._rpc_action(Hud.Action.RATS, 3)
	_check(_game._rules.rats_left[3] == 0.0, "Ratten an Teamkameraden angenommen")
	_game._rules.cash[1] = 500.0
	_tick(_game.MARKET_TIME)
	_check(_ranking.size() == 2 and _ranking[0].has(1) and _ranking[0].has(3), "Team mit mehr Geld nicht vorn: %s" % [_ranking])


func _test_layout() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
	await _start_game(ids)
	for i in 8:
		_tick(1.0 + i)
	_game._hud.add_news("Spieler mit Name12 schickt Spieler mit Name11 Ratten in die Küche!")
	_game._rules.rats_left[ME] = 5.0
	_tick(9.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var panels: Array[Rect2] = []
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree():
			continue
		if node is Label or node is Button or node is PanelContainer:
			_check(screen.grow(1.0).encloses(node.get_global_rect()), "ragt hinaus: %s %s" % [node.name, node.get_global_rect()])
		if node is PanelContainer:
			panels.append(node.get_global_rect())
	_check(panels.size() == 2, "Anzeigen fehlen: %d" % panels.size())
	_check(not panels[0].intersects(panels[1]), "Anzeigen überlappen")
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var stand: Node3D = _game._stands[id]
		for point: Vector3 in [figure.global_position + Vector3.UP * 1.7, stand.to_global(Vector3(0, 0, 0.7)),
				stand.to_global(Vector3(0, 3.3, 0.25))]:
			var p := camera.unproject_position(point)
			_check(screen.has_point(p) and not camera.is_position_behind(point), "Bude %d nicht im Bild: %s" % [id, p])
			for rect in panels:
				_check(not rect.has_point(p), "Bude %d hinter der Anzeige: %s" % [id, p])
