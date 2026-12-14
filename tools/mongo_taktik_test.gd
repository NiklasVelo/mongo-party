extends Node
## Test von Mongo-Taktik ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_taktik_test.tscn
## Prüft Laden, Bank, Brett und Verschmelzen, den automatischen Kampf (stärker gewinnt, Fähigkeiten
## wirken, Ende nach Zeitlimit), eine ganze Partie im Host-Modus mit drei Spielern (Klicks, Kampf
## gegen die Wilden Mongos, Wertung) und mit 12 Spielern, ob Brett, Bank und Anzeigen ins Bild
## passen und Klicks den richtigen Platz treffen. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/mongo_taktik/mongo_taktik.tscn")
const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const Info: MinigameInfo = preload("res://minigames/mongo_taktik/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1

var _game: Node3D
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_rules()
	_test_battle()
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


func _test_rules() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(Info.min_players == 2 and Info.max_players == 12 and not Info.supports_teams, "Spielerzahl/Modus falsch")
	for type in Rules.UNIT_TYPES:
		var def := Rules.def_of(type)
		_check(def != null and def.problems().is_empty(), "Einheit %s kaputt" % type)
		_check(Rules.signature(type).hits_enemies() or Rules.signature(type).helps_allies(), "%s: Fähigkeit bewirkt nichts" % type)
		_check(Rules.SIGNATURE_TEXT.get(type, "").begins_with(Rules.signature(type).name), "%s: Text der Fähigkeit fehlt" % type)
	var a := Rules.new([1, 2], 99)
	var b := Rules.new([2, 1], 99)
	a.start_round(0)
	b.start_round(0)
	_check(a.players[1].shop.size() == Rules.SHOP_SIZE and a.players[1].gold == Rules.GOLD_PER_ROUND[0], "Rundenstart")
	_check(a.players[1].shop == b.players[2].shop or a.players[2].shop == b.players[1].shop
			or a.players[1].shop == b.players[1].shop, "Laden hängt nicht nur von der Saat ab")
	# Drei Rekruten kaufen: werden einer mit zwei Sternen
	var p: Rules.Player = a.players[1]
	p.gold = 100
	var uids: Array = []
	for i in 3:
		p.shop[0] = "rekrut"
		uids.append(a.buy(1, 0))
	_check(p.units.size() == 1 and p.units.values()[0][1] == 2, "drei gleiche verschmelzen nicht: %s" % [p.units])
	_check(p.gold == 97, "Kauf kostet falsch: %d" % p.gold)
	_check(a.buy(1, 0) == 0, "verkaufte Karte noch einmal gekauft")
	# Brett: Grenze, Tausch, Verkauf
	var star2: int = uids[2]
	_check(a.move(1, star2, Rules.board_slot(3, 0)), "Zug aufs Brett")
	for i in 4:
		p.shop[0] = Rules.UNIT_TYPES[1 + i]
		a.buy(1, 0)
	var bench_units: Array = p.units.keys().filter(func(u: int) -> bool: return not Rules.is_board(p.units[u][2]))
	_check(bench_units.size() == 4, "Bank: %d statt 4" % bench_units.size())
	_check(a.move(1, bench_units[0], Rules.board_slot(0, 0)) and a.move(1, bench_units[1], Rules.board_slot(1, 0)), "zweiter/dritter aufs Brett")
	_check(not a.move(1, bench_units[2], Rules.board_slot(2, 2)), "mehr als %d auf dem Brett" % a.board_limit())
	_check(a.move(1, bench_units[2], Rules.board_slot(3, 0)) and p.units[star2][2] == p.units[star2][2]
			and not Rules.is_board(p.units[star2][2]) and a.board_count(1) == 3, "Tausch Bank <-> Brett")
	_check(not a.move(1, bench_units[3], 55) and not a.move(1, 12345, 0), "ungültiger Zug angenommen")
	var gold: int = p.gold
	_check(a.sell(1, star2) == 3 and p.gold == gold + 3 and not p.units.has(star2), "Verkauf ★★ bringt nicht 3")
	# Volle Bank: Kauf nur, wenn er verschmilzt
	var c := Rules.new([1], 5)
	c.start_round(2)
	var q: Rules.Player = c.players[1]
	q.gold = 100
	for type in ["saebel", "saebel", "rekrut", "brocken", "pflaster", "schleuder", "schleuder"]:
		q.shop[0] = type
		c.buy(1, 0)
	_check(c.free_bench_slot(1) < 0, "Bank nicht voll: %s" % [q.units])
	q.shop[0] = "zunder"
	_check(c.buy(1, 0) == 0, "Kauf trotz voller Bank")
	q.shop[0] = "rekrut"
	_check(c.buy(1, 0) == 0, "Kauf trotz voller Bank (nur ein Rekrut da)")
	q.shop[0] = "saebel"
	var merged := c.buy(1, 0)
	_check(merged != 0 and q.units[merged][1] == 2 and q.units[merged][2] >= 0 and q.units[merged][2] < Rules.BENCH,
			"Kauf mit voller Bank verschmilzt nicht: %s" % [q.units.get(merged)])
	# Neun gleiche: drei Sterne
	var d := Rules.new([1], 6)
	d.start_round(0)
	d.players[1].gold = 100
	for i in 9:
		d.players[1].shop[0] = "schleuder"
		d.buy(1, 0)
	_check(d.players[1].units.size() == 1 and d.players[1].units.values()[0][1] == 3, "neun gleiche: kein ★★★")
	# Aufstellen vor dem Kampf, Nahkampf vorn
	c.auto_fill(1)
	_check(c.board_count(1) == Rules.BOARD_LIMIT[2], "Auto-Aufstellung füllt nicht")
	for unit: Array in c.players[1].units.values():
		if Rules.is_board(unit[2]) and Rules.is_melee(unit[0]):
			_check(Rules.slot_row(unit[2]) == 0, "Nahkämpfer hinten")
	var reroll_gold: int = c.players[1].gold
	_check(c.reroll(1) and c.players[1].gold == reroll_gold - Rules.REROLL_COST, "Neu würfeln")
	c.players[1].gold = 0
	_check(not c.reroll(1), "Neu würfeln ohne Gold")
	_check(c.cpu_units(2).size() == Rules.BOARD_LIMIT[2], "Wilde Mongos")


func _test_battle() -> void:
	# Drei ★★ gegen drei ★: die Stärkeren gewinnen, in der Zeit
	var strong := [[1, "saebel", 2, 2, 0], [2, "brocken", 2, 3, 0], [3, "zunder", 2, 3, 2]]
	var weak := [[4, "rekrut", 1, 2, 0], [5, "rekrut", 1, 3, 0], [6, "schleuder", 1, 4, 2]]
	for flip in 2:
		var battle := Battle.new(weak if flip else strong, strong if flip else weak)
		var casts := 0
		while not battle.is_done():
			battle.step()
			for event: Array in battle.take_events():
				casts += int(event[0] == "cast")
		_check(battle.winner() == (1 if flip else 0), "Stärkere verlieren (Seite %d)" % flip)
		_check(battle.time < Battle.TIME_LIMIT, "Kampf dauert bis zum Zeitlimit: %.1f s" % battle.time)
		_check(battle.time > 3.0, "Kampf zu schnell vorbei: %.1f s" % battle.time)
		_check(casts > 0, "keine Fähigkeit gewirkt")
		_check(battle.pack().size() == 6 * Battle.PACK and battle.roster().size() == 6, "Zustand unvollständig")
		for u in battle.units:
			_check(u.pos.is_finite() and absf(u.pos.x) < 12.0 and absf(u.pos.y) < 12.0, "Einheit vom Brett: %s" % u.pos)
	# Gleich gegen gleich, gespiegelt: unentschieden oder knapp, nie ewig
	var mirror := Battle.new([[1, "pflaster", 1, 3, 2]], [[2, "pflaster", 1, 3, 2]])
	while not mirror.is_done():
		mirror.step()
	_check(mirror.time <= Battle.TIME_LIMIT + 0.01, "Spiegelkampf endet nicht")
	var empty := Battle.new([], [[1, "rekrut", 1, 3, 0]])
	_check(empty.is_done() and empty.winner() == 1, "leeres Brett verliert nicht")
	_check(Battle.new([], []).winner() == 2, "zwei leere Bretter: kein Unentschieden")
	# Heilerin heilt: verwundeter Verbündeter bekommt Leben
	var heal := Battle.new([[1, "pflaster", 1, 3, 2], [2, "brocken", 1, 3, 0]], [[3, "rekrut", 1, 3, 2]])
	heal.units[0].mana = Battle.MANA_MAX
	heal.units[1].hp = 50.0
	heal.units[0].attack_timer = 0.0
	heal.units[2].pos = heal.units[0].pos + Vector2(0, -2.0)
	heal.step()
	_check(heal.units[1].hp > 50.0, "Hymne heilt nicht: %.0f" % heal.units[1].hp)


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


func _run(seconds: float) -> void:
	var steps := int(seconds / 0.05)
	for i in steps:
		_game._process(0.05)
		if not _ranking.is_empty():
			return


func _test_round() -> void:
	await _start_game([1, 2, 3] as Array[int])
	var rules: Rules = _game._rules
	_check(_game._stage == _game.Stage.SHOP and _game._round == 0, "Einkauf beginnt nicht")
	_check(_game._my.get("gold", 0) == Rules.GOLD_PER_ROUND[0], "eigener Stand kommt nicht an")
	var hud: Control = _game._hud
	# Kauf per Klick auf die erste Karte, die man sich leisten kann
	var shop: Array = _game._my["shop"]
	var index := 0
	while Rules.COSTS[shop[index]] > Rules.GOLD_PER_ROUND[0]:
		index += 1
	hud.buy_pressed.emit(index)
	_check(_game._my["units"].size() == 1 and _game._my["gold"] == Rules.GOLD_PER_ROUND[0] - Rules.COSTS[shop[index]],
			"Klick-Kauf kommt nicht an")
	var uid: int = _game._my["units"].keys()[0]
	# Ziehen von der Bank aufs Brett mit der Maus
	var camera: Camera3D = _game.get_node("Camera")
	var from := camera.unproject_position(_game._slot_position(_game._my["units"][uid][2]))
	var to := camera.unproject_position(_game._slot_position(Rules.board_slot(3, 1)))
	_click(from, true)
	_click(to, false)
	_check(_game._my["units"][uid][2] == Rules.board_slot(3, 1), "Ziehen aufs Brett klappt nicht: %s" % [_game._my["units"][uid]])
	# Anklicken und verkaufen
	_click(to, true)
	_click(to, false)
	_check(_game._selected == uid, "Anklicken wählt nicht aus")
	var gold: int = _game._my["gold"]
	hud.sell_pressed.emit()
	_check(_game._my["units"].is_empty() and _game._my["gold"] > gold, "Verkaufen klappt nicht")
	# Die anderen kaufen über die Regeln; einer stark, damit es einen Sieger gibt
	rules.players[2].gold = 50
	for i in 6:
		rules.players[2].shop[0] = "saebel"
		rules.buy(2, 0)
	hud.reroll_pressed.emit()
	_check(_game._my["gold"] == gold + Rules.COSTS[shop[index]] - Rules.REROLL_COST, "Neu würfeln per Klick")
	# Alle bereit: Einkauf endet sofort
	hud.ready_pressed.emit()
	_check(_game._ready_ids == [ME], "Bereit nicht gemeldet: %s" % [_game._ready_ids])
	_game._rpc_buy(0)
	_check(_game._my["gold"] == gold + Rules.COSTS[shop[index]] - Rules.REROLL_COST, "Kauf nach Bereit angenommen")
	rules.players[2].ready = true
	rules.players[3].ready = true
	_game._server_check_ready()
	_run(1.0)
	_check(_game._stage == _game.Stage.BATTLE, "Kampf beginnt nicht nach Bereit")
	_check(_game._battles.size() == 2 and _game._battles.any(func(e: Dictionary) -> bool: return e["b"] == _game.CPU),
			"drei Spieler: nicht 2 Kämpfe mit den Wilden Mongos")
	# Die nächste Paarung wiederholt keine bisherige
	var first: Dictionary = _game._met.duplicate()
	var again: Array = _game._pairing([1, 2, 3])
	_check(first.size() == 2 and not first.has(_game._pair_key(again[0], again[1])) and not first.has(_game._pair_key(again[2], _game.CPU)),
			"Paarung wiederholt sich: %s nach %s" % [again, first])
	_check(rules.board_count(2) == mini(rules.players[2].units.size(), Rules.BOARD_LIMIT[0]) and rules.board_count(2) > 0,
			"Bank wird vor dem Kampf nicht aufs Brett gestellt")
	_check(_game._view >= 0 and not _game._battle_figures.is_empty() or _game._arenas[_game._view][2].is_empty(),
			"eigener Kampf wird nicht gezeigt")
	_check_bars_readable(camera)
	for i in int(Battle.TIME_LIMIT / 0.05) + 20:
		if _game._stage != _game.Stage.BATTLE:
			break
		_game._process(0.05)
	_check(_game._stage == _game.Stage.RESULT, "Kampf endet nicht")
	var wins: Dictionary = _game._wins
	_check(wins[2] == _game.WIN_POINTS[0], "Starker Spieler gewinnt Runde 1 nicht: %s" % [wins])
	_check(wins[ME] == 0 and wins[3] == 0, "leeres Brett bekommt Punkte: %s" % [wins])
	_run(_game.RESULT_TIME + 0.2)
	_check(_game._stage == _game.Stage.SHOP and _game._round == 1, "zweite Runde beginnt nicht")
	_check(rules.players[2].gold > 0 and _game._my["limit"] == Rules.BOARD_LIMIT[1], "zweite Runde: Gold/Grenze")
	# Abgang mitten in der Partie
	_game.on_player_left(3)
	_check(not rules.players.has(3), "Abgang bleibt in den Regeln")
	for r in 2:
		_run(Rules.ROUNDS * 100.0 if r == 1 else SHOP_TIME_PLUS())
	_check(not _ranking.is_empty(), "Partie endet nicht")
	if _ranking.is_empty():
		return
	_check(_ranking[0].has(2), "Sieger ist nicht vorn: %s (%s)" % [_ranking, _game._wins])
	_check(_ranking.back().has(3), "Abgang nicht hinten: %s" % [_ranking])
	var all: Array = []
	for place: Array in _ranking:
		all.append_array(place)
	all.sort()
	_check(all == [1, 2, 3], "Wertung unvollständig: %s" % [_ranking])


## Lebensbalken flackerten dauernd: Hintergrund und Füllung lagen in derselben Ebene (Z-Fighting).
## Jetzt hat jedes Stück eine eigene Tiefe; zur Kamera hin liegen Füllung und Schild vor dem
## Hintergrund, und keine zwei Stücke überlappen sich in der Tiefe.
func _check_bars_readable(camera: Camera3D) -> void:
	# Eigenes Brett ist hier leer: einen Kampf mit Figuren ansehen (beide Seiten der Arena)
	var view: int = _game._view
	var view_side: int = _game._view_side
	var checked := 0
	for i in _game._arenas.size():
		for side in 2:
			_game._view = i
			_game._view_side = side
			_game._build_battle_figures()
			_game._update_battle_figures(0.016)
			for fig: Dictionary in _game._battle_figures.values():
				_check_bar(fig, camera)
				checked += 1
	_check(checked > 0, "keine Lebensbalken zum Prüfen")
	_game._view = view
	_game._view_side = view_side
	_game._build_battle_figures()


func _check_bar(fig: Dictionary, camera: Camera3D) -> void:
	var bar: Node3D = fig["bar"]
	var back: MeshInstance3D = bar.get_child(0)
	# Vorn (+z des Balkens) zeigt zur Kamera
	_check(bar.global_basis.z.dot(camera.global_position - bar.global_position) > 0.0, "Balken zeigt nicht zur Kamera")
	var ranges := {}
	for key: String in ["back", "hp_bar", "mana_bar", "shield_bar"]:
		var piece: MeshInstance3D = back if key == "back" else fig[key]
		var box := piece.get_aabb()
		ranges[key] = Vector2(piece.position.z + box.position.z, piece.position.z + box.end.z)
	for key: String in ["hp_bar", "mana_bar", "shield_bar"]:
		_check(ranges[key].x > ranges["back"].y + 0.001, "Balken %s liegt nicht vor dem Hintergrund: %s" % [key, ranges])
	_check(ranges["shield_bar"].x > ranges["hp_bar"].y + 0.001, "Schild liegt nicht vor dem Lebensbalken: %s" % [ranges])


func SHOP_TIME_PLUS() -> float:
	return _game.SHOP_TIME[1] + 1.0


func _click(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	_game._unhandled_input(event)


func _test_layout() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
	await _start_game(ids)
	var rules: Rules = _game._rules
	rules.players[ME].gold = 100
	for i in Rules.BENCH:
		rules.players[ME].shop[0] = Rules.UNIT_TYPES[i % Rules.UNIT_TYPES.size()]
		rules.buy(ME, 0)
	_game._send_own(ME)
	_game._hud.show_banner("Runde 1: Helden kaufen und aufstellen!", Color.WHITE)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button or node is PanelContainer):
			_check(screen.grow(1.0).encloses(node.get_global_rect()), "ragt hinaus: %s %s" % [node.name, node.get_global_rect()])
	var shop_top: float = _game._hud._shop_panel.get_global_rect().position.y
	var info_top: float = _game._hud._info.get_global_rect().position.y
	var camera: Camera3D = _game.get_node("Camera")
	# Jeder Platz ist zu sehen, liegt nicht unter dem Laden und wird vom Klick getroffen
	var slots: Array = range(Rules.BENCH)
	for row in Rules.ROWS:
		for col in Rules.COLS:
			slots.append(Rules.board_slot(col, row))
	for slot: int in slots:
		var point := camera.unproject_position(_game._slot_position(slot))
		_check(screen.has_point(point) and point.y < minf(shop_top, info_top) - 10.0, "Platz %d verdeckt: %s" % [slot, point])
		_check(_game._slot_at(point) == slot, "Klick auf Platz %d trifft %d" % [slot, _game._slot_at(point)])
	# Gegnerische Hälfte und Tribüne im Bild, Figuren nicht unter der Anzeige oben
	for col in Rules.COLS:
		var far := Battle.cell_position(col, Rules.ROWS - 1, 1)
		var point := camera.unproject_position(Vector3(far.x, 0.0, far.y))
		_check(screen.has_point(point), "gegnerisches Feld %d außerhalb: %s" % [col, point])
	for id: int in _game._commanders:
		var figure: Node3D = _game._commanders[id]
		var head := camera.unproject_position(figure.global_position + Vector3.UP * 2.0)
		_check(screen.has_point(head) and head.y > 50.0, "Figur %d auf der Tribüne nicht im Bild: %s" % [id, head])
	var figures: Array = _game.find_children("*", "Character", true, false)
	_check(figures.size() == 12 + Rules.BENCH, "Figuren: %d" % figures.size())
