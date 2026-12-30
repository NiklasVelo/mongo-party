extends Node
## Test des Mongo-Imbiss ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_imbiss_test.tscn
## Prüft die Marktregeln (Bedienen, falsches Gericht, Geduld und Trinkgeld, Schlangen und Kundenwahl,
## Ratten mit Flucht der Kunden, Verjagen und Schutz, Teams, Rattenplage, Zustand für die Clients, dass
## Schnelle klar mehr verdienen als Langsame), eine Runde im Host-Modus (Klicks auf die Knöpfe,
## Vorhersage, Klickbremse, Kunden im Bild, Abgang, Wertung, Rekord) und mit 12 Spielern, ob alles ins
## Bild passt. Endet mit 0 (alles gut) oder 1.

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
var _touched_by_test: Dictionary = {} # Spieler, deren Kasse der Test direkt gesetzt hat


func _ready() -> void:
	_test_rules()
	_test_balance()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9
	await _test_round()
	await _test_teams()
	await _test_keys()
	await _test_work()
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


func _customer(cid: int, order: Array, patience := Rules.PATIENCE) -> Dictionary:
	return { "cid": cid, "order": PackedInt32Array(order), "done": PackedInt32Array([0, 0, 0]), "patience": patience }


func _events_of(rules: Rules, type: String) -> Array:
	return rules.take_events().filter(func(e: Dictionary) -> bool: return e["type"] == type)


func _test_rules() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(Info.min_players == 2 and Info.max_players == 12, "Spielerzahl nicht 2 bis 12")
	_check(Info.mutations.size() == 1 and Info.mutations[0].id == "rattenplage", "Mutation fehlt")
	var a := Rules.new([1, 2, 3], 7)
	var b := Rules.new([1, 2, 3], 7)
	_check(a.shop == b.shop, "Budennamen hängen nicht nur von der Saat ab")
	_check(a.shop[1] != a.shop[2] and a.shop[2] != a.shop[3], "zwei Buden mit demselben Namen")
	# Bedienen: richtiger Kunde, Haken, bezahlt mit Trinkgeld
	var s := Rules.new([1, 2], 8)
	s.queue[1].append(_customer(50, [1, 1, 0]))
	_check(s.serve(1, 49, Rules.Item.WURST) == "", "Klick auf einen anderen Kunden zählt")
	_check(s.serve(1, 50, Rules.Item.WURST) == "ok" and s.queue[1][0]["done"][0] == 1, "Haken fehlt")
	_check(s.serve(1, 50, Rules.Item.POMMES) == "done" and s.queue[1].is_empty(), "Kunde nach der ganzen Bestellung noch da")
	_check(is_equal_approx(s.cash[1], 2 * Rules.ITEM_PRICE + Rules.TIP_GREEN) and s.served[1] == 1,
			"falsch bezahlt: %s" % s.cash[1])
	_check(_events_of(s, "served").size() == 1, "Verkauf nicht gemeldet")
	# Falsches Gericht: Kunde geht sauer, kein Geld
	s.queue[1].append(_customer(51, [0, 0, 1]))
	_check(s.serve(1, 51, Rules.Item.WURST) == "wrong" and s.queue[1].is_empty() and s.lost[1] == 1, "falsches Gericht angenommen")
	_check(is_equal_approx(s.cash[1], 2 * Rules.ITEM_PRICE + Rules.TIP_GREEN), "Geld für falsches Gericht")
	# Doppelt dasselbe, wenn nur eins bestellt ist: auch falsch
	s.queue[1].append(_customer(52, [2, 0, 0]))
	s.serve(1, 52, Rules.Item.WURST)
	_check(s.serve(1, 52, Rules.Item.WURST) == "done", "zwei Würste nicht als eine Bestellung")
	# Neue Kunden laufen erst zur Bude: so lange nicht bedienbar und ohne Geduldsverlust
	var walker := s._new_customer(1.0)
	s.queue[2].append(walker)
	_check(s.serve(2, walker["cid"], Rules.Item.WURST) == "" and s.serve(2, walker["cid"], Rules.Item.LIMO) == ""
			and s.serve(2, walker["cid"], Rules.Item.POMMES) == "", "Kunde bedient, bevor er da ist")
	_step_quiet(s, Rules.WALK_IN + 0.05)
	_check(walker["walk"] == 0.0 and walker["patience"] > Rules.PATIENCE - 0.1, "Geduld läuft schon beim Herlaufen")
	var wanted := 0
	for item in 3:
		if walker["order"][item] > 0:
			wanted = item
	_check(s.serve(2, walker["cid"], wanted) == "done", "angekommener Kunde nicht bedienbar")
	# Trinkgeld nach Geduld
	_check(Rules.tip_for(0.9) == Rules.TIP_GREEN and Rules.tip_for(0.4) == Rules.TIP_YELLOW and Rules.tip_for(0.1) == 0.0,
			"Trinkgeld folgt nicht der Geduld")
	_check(Rules.patience_level(0.9) == 0 and Rules.patience_level(0.4) == 1 and Rules.patience_level(0.1) == 2, "Geduldsfarben")
	# Geduld: der vorderste geht nach PATIENCE s, die anderen warten länger
	var p := Rules.new([1, 2], 9)
	p.queue[1].append(_customer(60, [1, 0, 0]))
	p.queue[1].append(_customer(61, [1, 0, 0]))
	_step_quiet(p, Rules.PATIENCE + 0.2)
	_check(p.queue[1].size() == 1 and p.queue[1][0]["cid"] == 61 and p.lost[1] == 1, "Geduld: %s" % [p.queue[1]])
	# Schlangen: nie länger als MAX_QUEUE, volle Buden bekommen keine Kunden
	var q := Rules.new([1, 2, 3], 10)
	for i in Rules.MAX_QUEUE:
		q.queue[1].append(_customer(100 + i, [1, 0, 0], 1.0e6))
	var before: int = q.queue[1].size()
	for i in 20:
		q.step(0.1, 20.0)
	_check(q.queue[1].size() == before, "Kunde an volle Schlange")
	_check(q.queue[2].size() + q.queue[3].size() > 0, "keine Kunden bei leeren Buden")
	for id: int in q.queue:
		_check(q.queue[id].size() <= Rules.MAX_QUEUE, "Schlange zu lang")
	# Bestellungen wachsen
	_check(q.wanted_items(1.0) == 1, "Anfangs mehr als ein Gericht")
	var rush_sizes := 0
	for i in 20:
		rush_sizes += q.wanted_items(Rules.RUSH.x + 1.0)
	_check(rush_sizes >= 40, "Ansturm ohne große Bestellungen")
	_check(q.customers_per_second(Rules.RUSH.x + 1.0) > q.customers_per_second(10.0) * 1.4, "Ansturm ohne mehr Kunden")
	# Ratten: kosten, laufen, Kunden fliehen zum Absender, Theke gesperrt, wegklicken, Schutz
	var r := Rules.new([1, 2, 3], 11)
	r.cash[1] = 20.0
	_check(not r.send_rats(1, 1), "Ratten an sich selbst")
	r.queue[2].append(_customer(70, [1, 0, 0], 1.0e6))
	r.queue[2].append(_customer(71, [1, 0, 0], 1.0e6))
	r.queue[2].append(_customer(72, [0, 1, 0], 1.0e6))
	_check(r.send_rats(1, 2) and r.cash[1] == 20.0 - Rules.RAT_COST and r.incoming.has(2), "Ratten schicken")
	_check(not r.send_rats(1, 3), "Ratten trotz Wartezeit")
	r.cash[3] = 50.0
	_check(not r.send_rats(3, 2), "zweites Rudel zur selben Bude")
	r.take_events()
	r.step(Rules.RAT_TRAVEL + 0.05, 1.0)
	_check(r.rats[2] == Rules.RAT_COUNT, "Ratten kommen nicht an")
	_check(r.queue[2].is_empty(), "Kunden bleiben trotz Ratten")
	var moved: Array = (r.queue[1] + r.queue[3]).map(func(c: Dictionary) -> int: return c["cid"])
	_check(70 in moved and 71 in moved and 72 in moved, "Geflohene Kunden nicht woanders angestellt: %s" % [moved])
	r.queue[2].append(_customer(73, [1, 0, 0], 1.0e6))
	_check(r.serve(2, 73, Rules.Item.WURST) == "", "Bedienen trotz Ratten")
	# Ratten klauen für den Absender
	r.cash[2] = 30.0
	var sender_before: float = r.cash[1]
	_step_quiet(r, Rules.RAT_STEAL_EVERY * 2.0 + 0.01) # sofort, nach 0,4 s und nach 0,8 s
	var stolen: float = 30.0 - r.cash[2]
	_check(is_equal_approx(stolen, 3.0 * Rules.RAT_COUNT * Rules.RAT_STEAL) and is_equal_approx(r.cash[1], sender_before + stolen),
			"Ratten klauen nicht für den Absender: %s weg, Absender %s" % [stolen, r.cash[1] - sender_before])
	_check(r._weight(2, 0) == 0, "Neue Kunden trotz Ratten")
	for i in Rules.RAT_COUNT:
		_check(r.chase(2), "Ratte %d nicht weg" % (i + 1))
	_check(r.rats[2] == 0 and not r.chase(2) and r.safe_left[2] == Rules.SAFE_TIME, "Verjagen")
	_check(r.serve(2, 73, Rules.Item.WURST) == "done", "Nach dem Verjagen nicht bedienbar")
	r.cooldown[3] = 0.0
	_check(not r.send_rats(3, 2), "Ratten trotz Schutz")
	_step_quiet(r, Rules.SAFE_TIME + 0.1)
	_check(r.send_rats(3, 2), "Ratten nach dem Schutz")
	# Ratten eines Abgängers kommen trotzdem an (wie wilde), klauen höchstens RAT_LOOT und ziehen dann ab
	r.remove_player(3)
	r.cash[2] = 100.0
	r.step(Rules.RAT_TRAVEL + 0.05, 1.0)
	_check(r.rats[2] == Rules.RAT_COUNT, "Ratten eines Abgängers verschwinden")
	_step_quiet(r, 20.0)
	_check(r.rats[2] == 0 and is_equal_approx(r.cash[2], 100.0 - Rules.RAT_LOOT), "Beute nicht begrenzt: %s" % r.cash[2])
	# Teams: keine Ratten an Teamkameraden
	var t := Rules.new([1, 2, 3, 4], 12, { 1: 0, 2: 0, 3: 1, 4: 1 })
	t.cash[1] = 50.0
	_check(not t.send_rats(1, 2) and t.send_rats(1, 3), "Ratten im Team")
	# Rattenplage: billiger und alle PLAGUE_EVERY s ein wildes Rudel zur längsten Schlange
	var w := Rules.new([1, 2, 3], 13, {}, true)
	_check(w.rat_cost() == Rules.PLAGUE_RAT_COST, "Rattenplage: Ratten nicht billiger")
	w.queue[3].append(_customer(80, [1, 0, 0], 1.0e6))
	w.queue[3].append(_customer(81, [1, 0, 0], 1.0e6))
	var wild: Array = []
	var time := 0.0
	while time < Rules.PLAGUE_EVERY + 0.05:
		w.step(0.05, 0.0)
		time += 0.05
		wild.append_array(_events_of(w, "rats_sent"))
	_check(wild.size() == 1 and wild[0]["id"] == 3 and wild[0]["from"] == 0, "Rattenplage: %s" % [wild])
	# Zustand für die Clients
	var e := Rules.new([1, 2], 14)
	e.queue[1].append(_customer(90, [2, 0, 1]))
	e.queue[1][0]["done"] = PackedInt32Array([1, 0, 0])
	e.queue[1].append(_customer(91, [0, 3, 0], Rules.PATIENCE / 2.0))
	var line := Rules.line_of(e.books()[1])
	_check(line.size() == 2 and line[0]["cid"] == 90 and line[0]["order"] == PackedInt32Array([2, 0, 1])
			and line[0]["done"] == PackedInt32Array([1, 0, 0]) and is_equal_approx(line[1]["patience"], 0.5),
			"Schlange kommt nicht heil an: %s" % [line])
	_check(Rules.line_of(e.books()[2]).is_empty() and Rules.line_of(PackedFloat32Array()).is_empty(), "leere Schlange")
	# Rattenziel: der Reichste, nie Teamkamerad, nie schon verseucht
	var books := {
		1: _row(10, 0, 1), 2: _row(30, 0, 2), 3: _row(50, 0, 3), 4: _row(99, 1, 4),
	}
	_check(Rules.best_rat_target(1, books, {}) == 3, "Rattenziel nicht der Reichste")
	_check(Rules.best_rat_target(3, books, {}) == 2, "Rattenziel des Reichsten nicht der Zweite")
	_check(Rules.best_rat_target(1, books, { 1: 0, 3: 0 }) == 2, "Rattenziel im eigenen Team")
	_check(Rules.best_rat_target(3, { 3: _row(1, 0, 0) }, {}) == 0, "Rattenziel ohne Gegner")
	# Kassensturz: Woher das Geld kam, ergibt immer die Kasse (auch mit Ratten)
	var c := Rules.new([1, 2], 15)
	c.queue[1].append(_customer(95, [1, 1, 0]))
	c.serve(1, 95, Rules.Item.WURST)
	c.serve(1, 95, Rules.Item.POMMES)
	c.queue[2].append(_customer(96, [3, 0, 0], Rules.PATIENCE * 0.1))
	for i in 3:
		c.serve(2, 96, Rules.Item.WURST)
	c.send_rats(1, 2)
	_step_quiet(c, Rules.RAT_TRAVEL + 0.1)
	_check(c.sheet()[1] == [4.0, 3.0, -2.0, 5.0] and c.sheet()[2] == [6.0, 0.0, -3.0, 3.0], "Kassensturz: %s" % [c.sheet()])
	# Abgang
	e.remove_player(2)
	_check(not e.has_player(2) and not e.books().has(2), "Abgang bleibt im Markt")
	for i in 100:
		e.step(0.25, 30.0) # darf nicht abstürzen
	_check(Hud.money(1234.4) == "1.234 T", "Geldanzeige: " + Hud.money(1234.4))


## Zeile wie books() mit Kasse, Ratten und Schlangenlänge.
func _row(cash: float, rats: int, length: int) -> PackedFloat32Array:
	var row := PackedFloat32Array()
	row.resize(Rules.Col.SLOTS)
	row[Rules.Col.CASH] = cash
	row[Rules.Col.RATS] = rats
	row[Rules.Col.QUEUE] = length
	return row


## Nur Zeit vergehen lassen, ohne neue Kunden.
func _step_quiet(rules: Rules, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		rules._spawn = -1000.0
		rules.step(0.05, 0.0)
		t += 0.05
	rules._spawn = 0.0


## Spielt eine Minute nur mit den Regeln: Spieler bedienen alle delay[id] Sekunden ein Gericht
## (0: tut nichts). Liefert die Kassen.
func _play(delays: Dictionary, seed_value: int, rats_by: int = 0) -> Dictionary:
	var rules := Rules.new(delays.keys(), seed_value)
	var timers := {}
	for id: int in delays:
		timers[id] = delays[id]
	var t := 0.0
	var rat_timer := 5.0
	while t < 60.0:
		rules.step(0.05, t)
		for id: int in delays:
			if delays[id] <= 0.0:
				continue
			timers[id] -= 0.05
			if timers[id] > 0.0:
				continue
			timers[id] += delays[id]
			if rules.rats[id] > 0:
				rules.chase(id)
				continue
			var line: Array = rules.queue[id]
			if line.is_empty():
				continue
			var order: PackedInt32Array = line[0]["order"]
			var done: PackedInt32Array = line[0]["done"]
			for item in 3:
				if done[item] < order[item]:
					rules.serve(id, line[0]["cid"], item)
					break
		if rats_by != 0:
			rat_timer -= 0.05
			if rat_timer <= 0.0:
				rat_timer = 4.0
				var target := Rules.best_rat_target(rats_by, rules.books(), {})
				if target != 0:
					rules.send_rats(rats_by, target)
		rules.take_events()
		t += 0.05
	return rules.moneys()


func _test_balance() -> void:
	var fast_total := 0.0
	var slow_total := 0.0
	var idle_total := 0.0
	for seed_value in 5:
		var money := _play({ 1: 0.35, 2: 1.2, 3: 0.0 }, 100 + seed_value)
		fast_total += money[1]
		slow_total += money[2]
		idle_total += money[3]
	_check(fast_total > slow_total * 1.5, "Schnelle verdienen nicht klar mehr: %d gegen %d" % [fast_total, slow_total])
	_check(idle_total == 0.0, "Nichtstun bringt Geld: %d" % idle_total)
	# Gleich schnelle: wer Ratten schickt, verdient mehr
	var rat_total := 0.0
	var plain_total := 0.0
	for seed_value in 5:
		var money := _play({ 1: 0.5, 2: 0.5, 3: 0.5 }, 200 + seed_value, 1)
		rat_total += money[1]
		plain_total += (money[2] + money[3]) / 2.0
	_check(rat_total > plain_total * 1.05, "Ratten lohnen sich nicht: %d gegen %d" % [rat_total, plain_total])
	print("Bilanz: schnell %d, langsam %d, mit Ratten %d, ohne %d (je 5 Minuten)" % [fast_total, slow_total, rat_total, plain_total])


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
	_check(_game.record_variant() == "1 Minute", "eigener Rekord für die neue Fassung fehlt")
	# Bedienen per Knopf, mit Vorhersage
	rules.queue[ME].clear()
	rules.queue[ME].append(_customer(9001, [1, 0, 1], 1.0e6))
	_tick(1.0)
	_check(hud._tiles[0].visible and hud._tiles[1].visible and not hud._tiles[2].visible, "Bestellung nicht als Kacheln")
	_check(_game._customers.has(9001), "Kunde nicht im Bild")
	var saved_rpc: bool = rules.queue[ME][0]["done"][0] == 0
	hud.serve_buttons[Rules.Item.WURST].pressed.emit()
	_check(saved_rpc and rules.queue[ME][0]["done"][0] == 1, "Klick kommt nicht an")
	_check(hud._tiles[0].done, "Haken nicht sofort zu sehen")
	hud.serve_buttons[Rules.Item.LIMO].pressed.emit()
	_check(rules.queue[ME].is_empty() and rules.cash[ME] >= 2 * Rules.ITEM_PRICE, "Bestellung nicht bezahlt")
	_check(_game._customers.get(9001) == null and _game._departed.has(9001), "bedienter Kunde bleibt stehen")
	# Falsches Gericht
	rules.queue[ME].append(_customer(9002, [0, 1, 0], 1.0e6))
	_tick(1.1)
	var lost_before: int = rules.lost[ME]
	hud.serve_buttons[Rules.Item.WURST].pressed.emit()
	_check(rules.lost[ME] == lost_before + 1 and rules.queue[ME].is_empty(), "falsches Gericht per Knopf angenommen")
	# Ratten per Knopf an den Reichsten
	rules.cash[ME] = 50.0
	_touched_by_test = { 1: true, 2: true, 3: true }
	rules.cooldown[ME] = 0.0
	for id: int in [2, 3]:
		rules.rats[id] = 0
		rules.safe_left[id] = 0.0
		rules.incoming.erase(id)
		rules.raid.erase(id)
		rules.queue[id].clear()
	rules.cash[2] = 10.0
	rules.cash[3] = 40.0
	rules.queue[3].append(_customer(9003, [1, 0, 0], 1.0e6))
	rules.queue[3].append(_customer(9004, [1, 0, 0], 1.0e6))
	_tick(1.2)
	_check(not hud.rat_button.disabled and hud._rat_target == 3 and hud.rat_button.text.contains("Name3"),
			"Rattenknopf: %s / %s" % [hud.rat_button.text, hud._rat_target])
	hud.rat_button.pressed.emit()
	_check(rules.incoming.has(3) and rules.incoming[3]["from"] == ME, "Rattenklick kommt nicht an")
	_check(not _game._runners.is_empty(), "Ratten laufen nicht sichtbar über den Platz")
	_check(hud._news_lines[0].text.contains("Ratten"), "Ratten nicht gemeldet")
	var time := 1.3
	while rules.incoming.has(3):
		_tick(time)
		time += 0.1
	_check(rules.rats[3] == Rules.RAT_COUNT and _game._stands[3]._rats[0].visible, "Ratten an der Bude unsichtbar")
	_check(not rules.queue[3].any(func(c: Dictionary) -> bool: return c["cid"] == 9004), "Kunde trotz Ratten geblieben")
	var cash_before: float = rules.cash[ME]
	for i in 5:
		time += 0.1
		_tick(time)
	_check(rules.cash[ME] > cash_before and _game._hud._feedback.text.contains("geklaut"), "Klauen nicht zu sehen: %s" % _game._hud._feedback.text)
	# Eigene Ratten: Warnung, ein roter Knopf statt drei, wegklicken
	rules.rats[ME] = Rules.RAT_COUNT
	_tick(time)
	_check(hud._warning.visible and hud.chase_button.visible and not hud.serve_buttons[0].visible, "Rattenanzeige fehlt")
	for i in Rules.RAT_COUNT:
		hud.chase_button.pressed.emit()
	_check(rules.rats[ME] == 0, "Verjagen per Knopf kommt nicht an")
	_tick(time + 0.1)
	_check(not hud.chase_button.visible and hud.serve_buttons[0].visible, "Knöpfe nach dem Verjagen nicht zurück")
	# Klickbremse
	rules.rats[ME] = 30
	_game._budget[ME] = _game.ACTIONS_PER_SECOND
	for i in 30:
		_game._rpc_action(Hud.Action.CHASE, 0, 0)
	_check(rules.rats[ME] == 30 - int(_game.ACTIONS_PER_SECOND), "Klickbremse: %d Ratten übrig" % rules.rats[ME])
	rules.rats[ME] = 0
	# Kunden laufen (nur Bild)
	var t := 3.0
	while t < 20.0:
		_tick(t)
		t += 0.1
	_check(not _game._customers.is_empty(), "keine Kunden zu sehen")
	var spots := 0
	for id: int in _game._books:
		for entry: Dictionary in Rules.line_of(_game._books[id]):
			spots += int(_game._customers.has(entry["cid"]) or _game._departed.has(entry["cid"]))
	var waiting := 0
	for id: int in rules.queue:
		waiting += rules.queue[id].size()
	_check(spots == waiting, "Kunden im Bild passen nicht zu den Schlangen: %d/%d" % [spots, waiting])
	# Abgang: wird nicht mehr gewertet, Rest läuft weiter
	_game.on_player_left(3)
	_check(not rules.has_player(3), "Abgang bleibt im Markt")
	_tick(_game.MARKET_TIME)
	_check(_ranking.is_empty() and _game.is_ending(), "Ergebnistafel kommt vor dem Kassensturz")
	_test_cash_count()
	_game.finish_now()
	_check(not _ranking.is_empty() and _ranking.back().has(3), "Wertung fehlt oder Abgang vorn: %s" % [_ranking])
	var money: Dictionary = rules.moneys()
	var first: int = _ranking[0][0]
	_check(money[first] >= money[2 if first == 1 else 1], "Reichster nicht vorn")
	_check(_game.get_record_entries().size() == 2, "Rekorde nicht gemeldet: %s" % [_game.get_record_entries()])
	_check(hud.serve_buttons[0].disabled and hud.rat_button.disabled, "nach Schluss noch Klicks möglich")


func _test_teams() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids, [[1, 3], [2, 4]])
	var rules: Rules = _game._rules
	rules.cash[1] = 50.0
	rules.queue[3].append(_customer(9100, [1, 0, 0], 1.0e6))
	rules.queue[3].append(_customer(9101, [1, 0, 0], 1.0e6))
	_tick(1.0)
	_check(_game._hud._rat_target != 3, "Rattenknopf zielt auf den Teamkameraden")
	_game._rpc_action(Hud.Action.RATS, 3, 0)
	_check(not rules.incoming.has(3), "Ratten an Teamkameraden angenommen")
	rules.cash[1] = 500.0
	_touched_by_test = { 1: true }
	_tick(_game.MARKET_TIME)
	_test_cash_count()
	_game.finish_now()
	_check(_ranking.size() == 2 and _ranking[0].has(1) and _ranking[0].has(3), "Team mit mehr Geld nicht vorn: %s" % [_ranking])


## Kassensturz: zeigt am Ende genau die Kassen der Wertung, und wer am längsten zählt, ist der Erste der Rangliste.
func _test_cash_count() -> void:
	var count: Control = _game._count
	_check(count != null and not _game._hud.visible, "kein Kassensturz nach Feierabend")
	var money: Dictionary = _game._rules.moneys()
	var sheet: Dictionary = _game._rules.sheet()
	for id: int in sheet:
		var parts: Array = sheet[id]
		_check(is_equal_approx(parts[0] + parts[1] + parts[2], money[id]) and is_equal_approx(parts[3], money[id])
				or _touched_by_test.has(id), "Kassensturz von %d stimmt nicht: %s statt %s" % [id, parts, money[id]])
	var half: float = count.LEAD + count.COUNT * 0.5
	var firsts: Array = []
	for row: Dictionary in count._rows:
		_check(count.amount_at(row, 3, 0.0) == 0 and count.amount_at(row, 3, count.TIME) == roundi(row["parts"][3]),
				"%s: Kassensturz zählt nicht von 0 bis %s" % [row["name"], row["parts"][3]])
		if count.is_first(row):
			_check(count.share_at(row["group"], half) < 0.51 and count.share_at(row["group"], count.LEAD + count.COUNT - 0.05) < 1.0,
					"der Erste ist vor dem Ende fertig")
			firsts.append(row["name"])
	for id: int in _game._end_ranking[0]:
		_check(firsts.has(_game.get_player_name(id)), "Erster der Wertung hat im Kassensturz keine Krone: %d, %s" % [id, firsts])
	var named: Array = _game._end_ranking[0].map(func(id: int) -> String: return _game.get_player_name(id))
	for first: String in firsts:
		_check(named.has(first) or first.begins_with("Team"), "Krone für den Falschen: %s" % first)
	var shown := {}
	for row: Dictionary in count._rows:
		if not row["head"]:
			shown[row["name"]] = row["parts"][3]
	for id: int in money:
		_check(is_equal_approx(shown.get(_game.get_player_name(id), -1.0), money[id]), "Kasse von %d fehlt im Kassensturz" % id)


func _key(action: StringName, pressed := true, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = (Keybinds.get_events(action)[0] as InputEventKey).physical_keycode
	event.pressed = pressed
	event.echo = echo
	return event


## Eine Lage, einmal mit der Maus und einmal mit der Tastatur gespielt: Danach ist im Markt alles gleich.
func _test_keys() -> void:
	var results: Array = []
	for keys: bool in [false, true]:
		await _start_game([1, 2] as Array[int])
		var rules: Rules = _game._rules
		var hud: Control = _game._hud
		rules.queue[ME].clear()
		rules.queue[ME].append(_customer(9201, [1, 1, 1], 1.0e6))
		rules.queue[ME].append(_customer(9202, [0, 1, 0], 1.0e6))
		_tick(1.0)
		# Der zuletzt angeklickte Knopf hat den Fokus: Die Leertaste darf ihn nicht drücken
		hud.serve_buttons[2].grab_focus()
		var use := func(action: StringName, button: Button) -> void:
			if keys:
				get_viewport().push_input(_key(action))
				get_viewport().push_input(_key(action, true, true)) # gehalten zählt nur einmal
				get_viewport().push_input(_key(action, false))
			elif button.is_visible_in_tree() and not button.disabled:
				button.pressed.emit()
		var log: Array = []
		use.call(&"jump", hud.chase_button) # keine Ratten da: nichts passiert
		log.append(rules.queue[ME][0]["done"].duplicate())
		for item in 3:
			use.call(hud.SERVE_KEYS[item], hud.serve_buttons[item])
			log.append([rules.cash[ME], rules.queue[ME].size()])
		_tick(1.1)
		use.call(&"move_left", hud.serve_buttons[0]) # falsches Gericht
		log.append([rules.lost[ME], rules.cash[ME]])
		rules.cash[ME] = 20.0
		_tick(1.2)
		use.call(&"interact", hud.rat_button)
		log.append([rules.incoming.has(2), rules.cash[ME]])
		rules.rats[ME] = Rules.RAT_COUNT
		_tick(1.3)
		for i in 2:
			use.call(&"jump", hud.chase_button)
		log.append(rules.rats[ME])
		use.call(&"move_left", hud.serve_buttons[0]) # gesperrt, solange Ratten da sind
		log.append([rules.rats[ME], rules.lost[ME]])
		results.append(log)
	_check(results[0] == results[1], "Tastatur und Maus tun nicht dasselbe:\n%s\n%s" % results)
	_check(results[1][0] == PackedInt32Array([0, 0, 0]) and results[1][3][1] == 1 and results[1][4][0] == 1 and results[1][5][0] == true
			and results[1][6] == Rules.RAT_COUNT - 2, "Kürzel wirken nicht: %s" % [results[1]])
	# Beschriftung wie belegt, und nichts davon liegt auf Tasten für Emotes oder Menü
	var hud: Control = _game._hud
	_check(hud._caps.map(func(cap: Control) -> String: return cap.text) == ["E", "A", "S", "D", "Leertaste"],
			"Tastenkappen: %s" % [hud._caps.map(func(cap: Control) -> String: return cap.text)])
	for action: StringName in hud.SERVE_KEYS + [hud.CHASE_KEY, hud.RATS_KEY]:
		_check(not Keybinds.RESERVED_KEYS.has(_key(action).physical_keycode) and not Keybinds.same(_key(action), Keybinds.get_events(&"emote_menu")[0]),
				"Kürzel %s liegt auf einer vergebenen Taste" % action)
	# Bei offenem Menü gilt keins
	_game._rules.rats[ME] = 0
	_game._rules.queue[ME].clear()
	_game._rules.queue[ME].append(_customer(9203, [1, 0, 0], 1.0e6))
	_tick(1.4)
	GameManager.local_menu_open = true
	get_viewport().push_input(_key(&"move_left"))
	_check(_game._rules.queue[ME].size() == 1, "Kürzel wirkt bei offenem Menü")
	GameManager.local_menu_open = false
	get_viewport().push_input(_key(&"move_left"))
	_check(_game._rules.queue[ME].is_empty(), "Kürzel wirkt nach dem Menü nicht mehr")


## Die Figuren zeigen jedes ausgegebene Gericht genau einmal, auch bei den anderen und beim letzten der Bestellung.
func _test_work() -> void:
	await _start_game([1, 2] as Array[int])
	var rules: Rules = _game._rules
	rules.queue[2].clear()
	rules.queue[2].append(_customer(9301, [2, 0, 1], 1.0e6))
	_tick(1.0)
	var work: Node3D = _game._works[2]
	_check(not work.is_busy(), "Figur arbeitet ohne Klick")
	rules.serve(2, 9301, Rules.Item.WURST)
	_tick(1.1)
	_check(work.is_busy() and work._item == Rules.Item.WURST, "Gericht eines anderen nicht zu sehen")
	work.rest()
	_tick(1.2)
	_check(not work.is_busy(), "dasselbe Gericht zweimal gezeigt")
	rules.serve(2, 9301, Rules.Item.WURST)
	rules.serve(2, 9301, Rules.Item.LIMO)
	_game._flush_events() # wie nach dem Klick eines Spielers: der Kunde ist da schon bezahlt weg
	_check(work.is_busy() and work._item == Rules.Item.LIMO, "letztes Gericht der Bestellung nicht zu sehen")
	work._process(1.0)
	_check(not work.is_busy() and is_equal_approx(_game._characters[2].rotation.y, PI), "Figur dreht sich nicht zurück zu den Kunden")


func _test_layout() -> void:
	for count in [12, 6, 2]:
		await _layout(count)


## Mit count Spielern passt alles ins Bild (die Kamera rückt mit wenigen Buden näher).
func _layout(count: int) -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	for i in count:
		ids.append(i + 1)
	await _start_game(ids)
	var rules: Rules = _game._rules
	for id: int in rules.queue:
		rules.queue[id].clear()
		for k in Rules.MAX_QUEUE:
			rules.queue[id].append(_customer(id * 100 + k, [1, 1, 1], 1.0e6))
	_game._hud.add_news("Spieler mit Name12 hetzt Spieler mit Name11 Ratten auf den Hals!")
	rules.incoming[ME] = { "left": 1.0, "from": 2 }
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
	_check(panels.size() == 2, "%d Spieler: Anzeigen fehlen: %d" % [count, panels.size()])
	_check(not panels[0].intersects(panels[1]), "Anzeigen überlappen")
	for button: Button in _game._hud.serve_buttons:
		_check(button.size.x >= 180 and button.size.y >= 60, "Knopf zu klein: %s" % button.size)
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var stand: Node3D = _game._stands[id]
		# Die Figur blickt (-Z) über die Theke zu ihren Kunden, nicht mit dem Rücken zu ihnen
		var look := -figure.global_basis.z
		var to_queue: Vector3 = stand.queue_spot(0) - figure.global_position
		_check(Vector2(look.x, look.z).normalized().dot(Vector2(to_queue.x, to_queue.z).normalized()) > 0.9,
				"%d Spieler: Figur %d schaut nicht zur Schlange" % [count, id])
		for point: Vector3 in [figure.global_position + Vector3.UP * 1.7, stand.to_global(Vector3(0, 0, 0.7)),
				stand.to_global(Vector3(0, 3.3, 0.25)), stand.queue_spot(0) + Vector3.UP * 2.0,
				stand.queue_spot(Rules.MAX_QUEUE - 1) + Vector3.UP * 1.0]:
			var p := camera.unproject_position(point)
			_check(screen.has_point(p) and not camera.is_position_behind(point), "%d Spieler: Bude %d nicht im Bild: %s" % [count, id, p])
			for rect in panels:
				_check(not rect.has_point(p), "%d Spieler: Bude %d hinter der Anzeige: %s %s" % [count, id, p, point])
