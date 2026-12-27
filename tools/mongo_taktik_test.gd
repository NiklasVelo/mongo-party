extends Node
## Test von Mongo-Taktik ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/mongo_taktik_test.tscn
## Prüft Laden, Bank, Brett und Verschmelzen, den automatischen Kampf (stärker gewinnt, Fähigkeiten
## wirken, Ende nach Zeitlimit), eine ganze Partie im Host-Modus mit drei Spielern (Klicks, Kampf
## gegen die Wilden Mongos, Wertung) und mit 12 Spielern, ob Brett, Bank und Anzeigen ins Bild
## passen und Klicks den richtigen Platz treffen. Dazu die Symbole der Einheiten (verschieden, im
## Laden und über den Figuren) und die Bretter: jeder steht an seinem eigenen, im Kampf steht der
## Gegner auf der anderen Seite des eigenen Bretts, gut sichtbar. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/mongo_taktik/mongo_taktik.tscn")
const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const Info: MinigameInfo = preload("res://minigames/mongo_taktik/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Icons := preload("res://minigames/mongo_taktik/taktik_icons.gd")
const TaktikHud := preload("res://minigames/mongo_taktik/taktik_hud.gd")
const Parts := preload("res://minigames/mongo_taktik/taktik_hud_parts.gd")
const RoundOverlayScene := preload("res://ui/round_overlay.tscn")
const PartyTheme := preload("res://ui/party_theme.gd")
const Bot := preload("res://minigames/mongo_taktik/taktik_bot.gd")
const Game := preload("res://minigames/mongo_taktik/mongo_taktik.gd")
const ME := 1
## Fenster, wie sie vorkommen, als logische Fläche (canvas_items/expand: nie kleiner als 1280 × 720):
## 16:9, 16:10, 4:3, 5:4, 21:9, 32:9.
const CANVASES: Array[Vector2] = [Vector2(1280, 720), Vector2(1280, 800), Vector2(1280, 960), Vector2(1280, 1024),
		Vector2(1720, 720), Vector2(2560, 720)]

var _game: Node3D
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_rules()
	_test_battle()
	_test_bands()
	_test_perks()
	_test_new_units()
	_test_times()
	_test_bots()
	_test_icons()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9
	await _test_round()
	await _test_layout()
	await _test_watch()
	await _test_places()
	await _test_ready()
	await _test_round_label()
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
		_check(Rules.signature(type).hits_enemies() or Rules.signature(type).helps_allies() or type == "tueftler", "%s: Fähigkeit bewirkt nichts" % type)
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
	for i in 5:
		p.shop[0] = Rules.UNIT_TYPES[1 + i]
		a.buy(1, 0)
	var bench_units: Array = p.units.keys().filter(func(u: int) -> bool: return not Rules.is_board(p.units[u][2]))
	_check(bench_units.size() == 5, "Bank: %d statt 5" % bench_units.size())
	_check(a.move(1, bench_units[0], Rules.board_slot(0, 0)) and a.move(1, bench_units[1], Rules.board_slot(1, 0))
			and a.move(1, bench_units[4], Rules.board_slot(5, 0)), "zweiter bis vierter aufs Brett")
	_check(not a.move(1, bench_units[2], Rules.board_slot(2, 2)), "mehr als %d auf dem Brett" % a.board_limit())
	_check(a.move(1, bench_units[2], Rules.board_slot(3, 0)) and p.units[star2][2] == p.units[star2][2]
			and not Rules.is_board(p.units[star2][2]) and a.board_count(1) == 4, "Tausch Bank <-> Brett")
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


## Ein Kampf bis zum Ende. Ergebnis: gezählte Ereignisse { Art: Anzahl }.
func _fight(battle: Battle) -> Dictionary:
	var events := {}
	while not battle.is_done():
		battle.step()
		for event: Array in battle.take_events():
			events[event[0]] = events.get(event[0], 0) + 1
	return events


func _test_bands() -> void:
	var seen: Array = []
	for band in Rules.Units.BANDS:
		var members: Array = Rules.Units.BAND_MEMBERS[band]
		_check(members.map(func(type: String) -> int: return Rules.COSTS[type]) == [1, 2, 3], "Bande %s: nicht je ein Held für 1, 2, 3 Gold" % band)
		seen.append_array(members)
	seen.append(Rules.Units.JOKER)
	seen.sort()
	var types := Rules.UNIT_TYPES.duplicate()
	types.sort()
	_check(str(seen) == str(types), "nicht jede Einheit hat genau eine Bande: %s" % [seen])
	var units := Rules.Units
	_check(units.band_counts(["rekrut", "rekrut"])["raufbolde"] == 1, "zwei gleiche zählen doppelt")
	_check(units.band_counts(["rekrut", "saebel"])["raufbolde"] == 2, "zwei verschiedene zählen nicht")
	_check(units.band_counts(["rekrut", "gaukler"]) == { "raufbolde": 2, "dickschaedel": 1, "elemente": 1, "helfer": 1 }, "Gaukler zählt nicht überall")
	# Wirkung vor dem ersten Schritt, nur auf der eigenen Seite
	var foe := [[9, "rekrut", 1, 3, 0]]
	var plain := Battle.new([[1, "rekrut", 1, 2, 0]], foe).units[0]
	var brawl := Battle.new([[1, "rekrut", 1, 2, 0], [2, "saebel", 1, 3, 0]], foe)
	_check(brawl.units[0].damage > plain.damage * 1.1 and is_equal_approx(brawl.units.back().damage, plain.damage), "Raufbolde ohne Bonus")
	_check(Battle.new([[1, "angler", 1, 2, 0], [2, "brocken", 1, 3, 0]], foe).units[0].shield > 0.0, "Dickschädel ohne Schild")
	_check(Battle.new([[1, "volta", 1, 2, 0], [2, "zunder", 1, 3, 0]], foe).units[0].mana > 0.0, "Elemente ohne Mana")
	var helpers := Battle.new([[1, "trommler", 1, 2, 2], [2, "pflaster", 1, 3, 2]], foe)
	helpers.units[0].hp = 100.0
	helpers.step()
	_check(helpers.units[0].hp > 100.0, "Helfer heilen nicht")


func _test_perks() -> void:
	var a := [[1, "saebel", 1, 3, 0], [2, "brocken", 1, 2, 0]]
	var b := [[3, "saebel", 1, 3, 0], [4, "brocken", 1, 2, 0]]
	_check(Rules.Perks.ALL.size() >= 2 * Rules.OFFER_SIZE, "zu wenige Fundstücke")
	for perk: String in ["banane", "zaehne", "kaktus", "stehauf", "kuchen", "konfetti", "keks"]:
		for side in 2: # gegen dieselbe Mannschaft gewinnt, wer das Fundstück hat
			var battle := Battle.new(a, b, [perk] if side == 0 else [], [perk] if side == 1 else [])
			_fight(battle)
			_check(battle.winner() == side, "%s hilft Seite %d nicht: %d" % [perk, side, battle.winner()])
	var slip := Battle.new(a, b, ["banane"])
	_check(slip.units[2].stun > 0.0 and slip.units[0].stun == 0.0, "Bananenschalen treffen die Falschen")
	var cake := Battle.new(a, b, ["kuchen"])
	_check(cake.roster()[1][4] and not cake.roster()[0][4], "Riesenkuchen nicht für den Stärksten: %s" % [cake.roster()])
	_check(_fight(Battle.new(a, b, ["stehauf"])).get("revive", 0) == 1, "Stehaufmongo nicht genau einmal")
	# Zahlen in den Texten stimmen
	for pair: Array in [["zaehne", Rules.Perks.LIFESTEAL * 100.0], ["kaktus", Rules.Perks.THORNS * 100.0], ["stehauf", Rules.Perks.REVIVE * 100.0],
			["kuchen", (Rules.Perks.GIANT - 1.0) * 100.0], ["schwein", Rules.Perks.PIG_GOLD], ["konfetti", Rules.Perks.CANNON_EVERY],
			["keks", (Rules.Perks.HASTE - 1.0) * 100.0], ["stuhl", (1.0 - Rules.Perks.CHAIR_HEALTH) * 100.0]]:
		_check(Rules.Perks.text(pair[0]).contains(" %d " % roundi(pair[1])), "%s: Text nennt nicht %d" % [pair[0], roundi(pair[1])])
	_check(Rules.Perks.text("banane").contains(("%.1f" % Rules.Perks.SLIP_TIME).replace(".", ",")), "banane: Text")
	# Sofort wirkende
	var rules := Rules.new([1], 3)
	rules.start_round(0)
	var p: Rules.Player = rules.players[1]
	_check(p.offer.is_empty(), "Auswahl schon in Runde 1")
	rules.start_round(1)
	_check(p.offer.size() == 3 and p.offer[0] != p.offer[1] and p.offer[1] != p.offer[2] and p.offer[0] != p.offer[2], "Auswahl: %s" % [p.offer])
	_check(not rules.choose_perk(1, 3) and not rules.choose_perk(1, -1), "ungültige Wahl angenommen")
	var gold: int = p.gold
	p.offer = ["schwein", "stuhl", "keks"] as Array[String]
	_check(rules.choose_perk(1, 0) and p.gold == gold + Rules.Perks.PIG_GOLD, "Sparschwein")
	_check(not rules.choose_perk(1, 0), "zweimal gewählt")
	p.offer = ["stuhl"] as Array[String]
	rules.choose_perk(1, 0)
	_check(rules.board_limit(1) == Rules.BOARD_LIMIT[1] + 1 and rules.board_limit() == Rules.BOARD_LIMIT[1], "Klappstuhl")
	for i in 2:
		p.shop[0] = "volta"
		rules.buy(1, 0)
	p.shop[0] = "zunder"
	rules.buy(1, 0)
	p.offer = ["kopierer"] as Array[String]
	rules.choose_perk(1, 0)
	_check(rules.count_of(1, "volta", 2) == 1 and rules.count_of(1, "zunder", 1) == 1, "Kopierer macht das Paar nicht voll: %s" % [p.units])
	p.offer = ["keks"] as Array[String]
	rules.settle_perk(1)
	_check(p.perks.has("keks") and p.offer.is_empty(), "ohne Wahl gibt es kein Fundstück")
	# Laden: mit eigenen Helden ist immer einer davon dabei
	for i in 40:
		rules.roll_shop(1)
		_check(p.shop.has("volta") or p.shop.has("zunder"), "kein eigener Held im Laden: %s" % [p.shop])


func _test_new_units() -> void:
	var foes := [[11, "brocken", 1, 2, 0], [12, "brocken", 1, 3, 0], [13, "schleuder", 1, 3, 2]]
	for type in Rules.UNIT_TYPES:
		_check(Battle.new([[1, type, 1, 3, 1]], foes).units[0].max_hp > 0.0, "%s kämpft nicht" % type)
	# Kraftfeld: gilt für beide Seiten, nur auf diesem Platz
	var field := Battle.new([[1, "rekrut", 1, 3, 1], [2, "rekrut", 1, 2, 1]], [[3, "rekrut", 1, 3, 1]], [], [], Rules.board_slot(3, 1))
	_check(field.units[0].max_hp > field.units[1].max_hp * 1.2 and field.units[2].damage > field.units[1].damage * 1.2, "Kraftfeld wirkt nicht")
	# Volta trifft mehrere
	var chain := _cast_once("volta", foes)
	_check(chain.units.filter(func(u: Battle.Unit) -> bool: return u.side == 1 and u.hp < u.max_hp).size() >= 2, "Kettenblitz springt nicht über")
	# Angler holt den Hintersten
	var hook := _cast_once("angler", foes)
	var pulled: Battle.Unit = hook.units.filter(func(u: Battle.Unit) -> bool: return u.uid == 13)[0]
	_check(pulled.pos.distance_to(hook.units[0].pos) < 2.0 and pulled.stun > 0.0, "Angelhaken zieht nicht: %s" % pulled.pos)
	# Gaukler: Huhn tut nichts
	var hen := _cast_once("gaukler", foes)
	var states: Array = range(hen.units.size()).map(func(i: int) -> int: return int(hen.pack()[i * Battle.PACK + 5]))
	_check(states.count(Battle.State.HEN) == 1, "Hokuspokus: %s" % [states])
	# Frosti betäubt, Knallkopf knallt mit Mana und beim Umfallen
	_check(_cast_once("frosti", foes).units.filter(func(u: Battle.Unit) -> bool: return u.side == 1 and u.stun > 0.0).size() >= 2, "Eiszeit friert keine Gruppe ein")
	var boom := Battle.new([[1, "knallkopf", 1, 3, 0]], [[2, "schleuder", 1, 3, 0]])
	boom.units[0].hp = 1.0
	var booms: int = 0
	while boom.units[0].alive():
		boom.step()
		for event: Array in boom.take_events():
			booms += int(event[0] == "boom")
	_check(booms == 1 and boom.units[1].hp < boom.units[1].max_hp, "Knallkopf knallt nicht beim Umfallen")
	# Trommler macht schneller
	var drum := Battle.new([[1, "trommler", 1, 3, 1], [2, "rekrut", 1, 3, 0]], foes)
	_force_cast(drum)
	_check(drum.units[1].buff_attack_speed > 1.3, "Trommelwirbel macht nicht schneller")
	# Tüftler: Der Roboter wartet, wird gebaut, kämpft und zählt nicht als Held, solange er fehlt
	var build := Battle.new([[1, "tueftler", 1, 3, 2]], [[2, "rekrut", 1, 3, 0]])
	_check(build.units.size() == 3 and int(build.pack()[Battle.PACK + 5]) == Battle.State.WAITING and build.alive_count(0) == 1, "Roboter wartet nicht")
	_force_cast(build)
	_check(build.units[1].alive() and build.alive_count(0) == 2, "Roboter wird nicht gebaut")
	build.units[0].hp = 0.0
	_check(not build.is_done(), "Roboter kämpft nicht allein weiter")
	# Ein Kampf mit vielen Helden und Fundstücken endet immer rechtzeitig
	var all: Array = []
	for i in 7:
		all.append([i + 1, Rules.UNIT_TYPES[i + 6], 2, i, i % 3])
	var big := Battle.new(all, all.map(func(e: Array) -> Array: return [e[0] + 50] + e.slice(1)), ["stehauf", "zaehne"], ["kuchen", "kaktus"], 110)
	_fight(big)
	_check(big.time <= Battle.TIME_LIMIT + 0.05 and not big.best_unit(0).is_empty(), "großer Kampf: %.1f s" % big.time)


## Einheit wirkt sofort ihre Fähigkeit (Gegner in Reichweite, volle Mana).
func _cast_once(type: String, foes: Array) -> Battle:
	var battle := Battle.new([[1, type, 1, 3, 0]], foes)
	_force_cast(battle)
	return battle


func _force_cast(battle: Battle) -> void:
	battle.units[0].mana = Battle.MANA_MAX
	battle.units[0].attack_timer = 0.0
	battle.units[0].range = 20.0
	battle.step()


## Genug Bedenkzeit, und auch die längste Partie (niemand drückt „Bereit“, jeder Kampf bis zum
## Zeitlimit) endet von selbst, bevor das Framework abbricht.
func _test_times() -> void:
	_check(Game.SHOP_TIME.size() == Rules.ROUNDS, "nicht für jede Runde eine Einkaufszeit")
	var longest := 0.0
	for time: float in Game.SHOP_TIME:
		_check(time >= Game.SHOP_TIME[0], "spätere Runde mit weniger Bedenkzeit als Runde 1: %s" % [Game.SHOP_TIME])
		longest += time + Battle.TIME_LIMIT + Game.RESULT_TIME
	_check(Info.max_duration >= longest + 30.0, "Zeitlimit zu knapp: %.0f s für höchstens %.0f s" % [Info.max_duration, longest])


## Bots kaufen alles ein, was das Spiel bietet, und hören von selbst auf.
func _test_bots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var used := {}
	for game in 12:
		var rules := Rules.new([1], 500 + game)
		for r in Rules.ROUNDS:
			rules.start_round(r)
			var steps := 0
			while steps < 200:
				steps += 1
				var action := Bot.next(rules.state_of(1), r, rng)
				if action[0] == &"_rpc_ready":
					break
				match action[0]:
					&"_rpc_perk": _check(rules.choose_perk(1, action[1]), "Bot wählt ungültig")
					&"_rpc_buy": _check(rules.buy(1, action[1]) != 0, "Bot kauft ungültig")
					&"_rpc_move": _check(rules.move(1, action[1], action[2]), "Bot stellt ungültig auf: %s" % [action])
					&"_rpc_reroll": rules.reroll(1)
			_check(steps < 60, "Bot wird nicht fertig: %d Schritte" % steps)
			# 0,9 s ist die längste Pause zwischen zwei Handlungen (_bot_tick, mittlere Stärke)
			_check(steps * 0.9 < Game.SHOP_TIME[r], "Bot hält die anderen auf: %d Schritte in Runde %d" % [steps, r + 1])
			_check(rules.board_count(1) == rules.board_limit(1), "Bot lässt Plätze frei: %d" % rules.board_count(1))
			for unit: Array in rules.players[1].units.values():
				used[unit[0]] = true
			_check(rules.players[1].units.values().any(func(u: Array) -> bool: return u[2] == rules.boost_slot), "Bot nutzt das Kraftfeld nicht")
	_check(used.size() == Rules.UNIT_TYPES.size(), "Bots nutzen nicht alle Einheiten: %s" % [used.keys()])


## Ist der eigene Kampf vorbei, sieht man einen, der noch läuft.
func _test_watch() -> void:
	await _start_game([1, 2, 3, 4] as Array[int])
	var rules: Rules = _game._rules
	for id in [2, 3, 4]:
		rules.players[id].gold = 50
		for i in 4:
			rules.players[id].shop[0] = "brocken" if i % 2 == 0 else "pflaster"
			rules.buy(id, 0)
	_game._server_begin_battle() # mein Brett ist leer: Kampf sofort vorbei
	var own: int = _game._view
	_check(_game._own_done and _game._running == 1, "Ende des eigenen Kampfs nicht gemeldet")
	_check(_game._arenas[own].slice(0, 2).has(ME), "zuerst nicht der eigene Kampf")
	_run(_game.WATCH_AFTER + 0.5)
	_check(_game._stage == _game.Stage.BATTLE and _game._view != own, "nach dem eigenen Kampf wird kein anderer gezeigt")
	var arena: Array = _game._arenas[_game._view]
	_check(_game._battle_text() == "%s gegen %s" % [_game.get_player_name(arena[0]), _game.get_player_name(arena[1])], "Titel beim Zuschauen: %s" % _game._battle_text())
	_check(_game._commanders[arena[0]].position == _game.HOME_SPOT and _game._commanders[arena[1]].position == _game.RIVAL_SPOT, "falsche Spieler am Brett")
	_check(_game._battle_figures.size() == arena[2].size(), "Figuren des anderen Kampfs fehlen")
	# Beim Wechsel zählt der bisherige Schaden nicht als neuer, Gefallene zerspringen nicht noch einmal
	var battle: Battle = _game._battles[_game._view]["battle"]
	battle.units[0].hp = 0.0
	battle.units[1].hp = battle.units[1].max_hp * 0.3
	_game._watch(_game._view)
	_game._rpc_tick(_game._view, battle.pack(), [])
	var fallen: Dictionary = _game._battle_figures[battle.units[0].uid]
	_check(fallen["gone"] and not fallen["node"].visible, "Gefallener ist nach dem Wechsel noch da")
	_check(_game._battle_figures[battle.units[1].uid]["pending"] == 0.0, "alter Schaden erscheint als neue Zahl")
	battle.units[1].hp *= 0.5
	_game._rpc_tick(_game._view, battle.pack(), [])
	_check(_game._battle_figures[battle.units[1].uid]["pending"] < -5.0, "neuer Schaden wird nicht gezählt")
	for i in int(Battle.TIME_LIMIT / 0.05) + 20:
		if _game._stage == _game.Stage.BATTLE:
			_game._process(0.05)
	_check(_game._stage == _game.Stage.RESULT, "Runde endet nicht")
	_run(_game.RESULT_TIME + 0.2)
	_check(_game._commanders[ME].position == _game.HOME_SPOT, "eigene Figur nicht zurück")


## Jede Einheit hat ein eigenes Symbol: Farbe und Form unterscheiden sich deutlich.
func _test_icons() -> void:
	var images := {}
	for type in Rules.UNIT_TYPES:
		var image := Icons.make_image(type)
		images[type] = image
		_check(image.get_size() == Vector2i(Icons.SIZE, Icons.SIZE), "Symbol %s: Größe" % type)
		_check(image.get_pixel(0, 0).a < 0.01 and image.get_pixel(Icons.SIZE / 2, Icons.SIZE / 2).a > 0.99,
				"Symbol %s: nicht rund (Ecke durchsichtig, Mitte voll)" % type)
		var white := _glyph_mask(image).count(true)
		_check(white > Icons.SIZE * Icons.SIZE / 25, "Symbol %s: kaum Form zu sehen (%d Pixel)" % [type, white])
	for i in Rules.UNIT_TYPES.size():
		for j in i:
			var a: String = Rules.UNIT_TYPES[i]
			var b: String = Rules.UNIT_TYPES[j]
			var mask_a := _glyph_mask(images[a])
			var mask_b := _glyph_mask(images[b])
			var differ := 0
			for k in mask_a.size():
				differ += int(mask_a[k] != mask_b[k])
			# Formen: mindestens ein Fünftel der weißen Fläche anders
			_check(differ > mini(mask_a.count(true), mask_b.count(true)) / 5, "Symbole %s und %s: gleiche Form (%d)" % [a, b, differ])
			var ca := Rules.def_of(a).color
			var cb := Rules.def_of(b).color
			_check(Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length() > 0.15, "Symbole %s und %s: gleiche Farbe" % [a, b])


## Welche Pixel zur weißen Form gehören.
func _glyph_mask(image: Image) -> Array[bool]:
	var mask: Array[bool] = []
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			mask.append(c.a > 0.5 and c.r > 0.97 and c.g > 0.97 and c.b > 0.97)
	return mask


func _start_game(ids: Array[int], seed_offset := 0) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids:
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	_ranking = []
	GameManager.round_seed = 4711 + ids.size() + seed_offset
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
	await _start_game([1, 2, 3] as Array[int], 4)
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
	hud.ready_button().pressed.emit()
	_check(_game._ready_ids == [ME], "Bereit nicht gemeldet: %s" % [_game._ready_ids])
	_game._rpc_buy(0)
	_check(_game._my["gold"] == gold + Rules.COSTS[shop[index]] - Rules.REROLL_COST, "Kauf nach Bereit angenommen")
	rules.players[2].ready = true
	rules.players[3].ready = true
	_game._server_check_ready()
	_run(1.0)
	_check(_game._stage == _game.Stage.BATTLE, "Kampf beginnt nicht nach Bereit")
	_check(_game._boost_tiles[0].visible and _game._slot_at(camera.unproject_position(_game._boost_tiles[0].position)) == rules.boost_slot,
			"Kraftfeld nicht auf seinem Platz")
	_check(_game._hud._offer == [], "Fundstücke schon in Runde 1")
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
	_check_rival(camera)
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
	_check(_game._rival == _game.NO_RIVAL and (_game._cpu_commander == null or not _game._cpu_commander.visible), "Gegner bleibt nach dem Kampf stehen")
	for id: int in _game._commanders:
		_check(_game._commanders[id].position.is_equal_approx(_game._homes[id] + _game.HOME_SPOT), "Spieler %d nicht zurück an seinem Brett" % id)
	# Fundstück: drei zur Auswahl, ein Klick wählt, danach ist die Auswahl weg
	var offer: Array = _game._my["offer"]
	_check(offer.size() == 3 and hud._offer_panel.visible, "keine Auswahl vor Runde 2")
	hud.perk_pressed.emit(1)
	_check(_game._my["perks"] == [offer[1]] and _game._my["offer"].is_empty() and not hud._offer_panel.visible,
			"Fundstück per Klick: %s aus %s" % [_game._my["perks"], offer])
	hud.perk_pressed.emit(0)
	_check(_game._my["perks"].size() == 1, "zweites Fundstück in derselben Runde")
	_check(rules.players[2].gold > 0 and _game._my["limit"] == rules.board_limit(ME), "zweite Runde: Gold/Grenze")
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


## Im Kampf steht der Gegner (Spieler oder Wilde Mongos) gegenüber auf dem eigenen Brett, mit Namen
## über dem Kopf und im Titel; man selbst steht neben dem eigenen Brett.
func _check_rival(camera: Camera3D) -> void:
	var arena: Array = _game._arenas[_game._view]
	var rival: int = arena[1 - _game._view_side]
	_check(arena[_game._view_side] == ME, "gezeigter Kampf ist nicht der eigene")
	_check(_game._rival == rival, "falscher Gegner gegenüber: %d statt %d" % [_game._rival, rival])
	for id in [rival, _game.CPU]: # der echte Gegner und (zur Probe) die Wilden Mongos
		_game._show_rival(id)
		var figure: Character = _game._cpu_commander if id == _game.CPU else _game._commanders[id]
		_check(figure.visible and figure.position.is_equal_approx(_game.RIVAL_SPOT), "Gegner %d steht nicht gegenüber: %s" % [id, figure.position])
		var tag: Label3D = figure.get_node("Model/NameTag")
		_check(tag.text == _game._name_or_cpu(id), "Gegner %d ohne Namen: %s" % [id, tag.text])
		_check(_game._battle_text() == "Kampf gegen " + _game._name_or_cpu(id), "Titel nennt den Gegner nicht: %s" % _game._battle_text())
		# Blick zur Kamera, über die eigene Seite hinweg
		var facing := -figure.global_basis.z
		_check(facing.dot((camera.global_position - figure.global_position).normalized()) > 0.4, "Gegner %d dreht der Kamera den Rücken zu" % id)
	_game._show_rival(rival)
	_check(_game._cpu_commander.visible == (rival == _game.CPU), "Wilde Mongos stehen auch bei einem echten Gegner da")
	var me: Character = _game._commanders[ME]
	_check(me.position.is_equal_approx(_game.HOME_SPOT), "eigene Figur nicht am eigenen Brett: %s" % me.position)
	# Symbol über jeder Figur, über dem Lebensbalken
	for fig: Dictionary in _game._battle_figures.values():
		var node: Character = fig["node"]
		var icon: MeshInstance3D = node.get_node_or_null("Icon")
		_check(icon != null and icon.global_position.y > (fig["bar"] as Node3D).global_position.y + 0.3,
				"Figur im Kampf ohne Symbol über dem Balken")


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


## Zähler der Brettplätze: zählt mit, sagt bei vollem Brett warum, meldet neue Plätze und verdeckt nichts.
func _test_places() -> void:
	await _start_game([1, 2] as Array[int])
	var rules: Rules = _game._rules
	var hud: Control = _game._hud
	var places: Parts.Places = hud._places
	var p: Rules.Player = rules.players[ME]
	p.gold = 100
	for i in 6:
		p.shop[0] = Rules.UNIT_TYPES[i]
		rules.buy(ME, 0)
	_game._send_own(ME)
	_check(places.limit == 4 and places.types.is_empty() and not places.is_full(), "Zähler am Anfang: %s/%d" % [places.types, places.limit])
	for i in 4:
		_check(not places.is_full(), "Zähler zu früh voll: %s" % [places.types])
		_drag_to(i, Rules.board_slot(i, 0))
		_check(places.types.size() == i + 1 and places.types[i] == Rules.UNIT_TYPES[i], "Zähler nach %d Helden: %s" % [i + 1, places.types])
	_check(places.is_full() and not places.is_warning() and hud._alert == "", "Brett voll, aber nicht grün")
	# Einer zu viel: bleibt auf der Bank, Zähler und Meldung sagen warum
	_drag_to(4, Rules.board_slot(5, 1))
	_check(places.is_warning() and hud._info.text == "Brett voll (4/4): tauschen oder verkaufen" and hud._info_box.visible, "volles Brett ohne Meldung: %s" % hud._info.text)
	_check(rules.board_count(ME) == 4 and rules.unit_at(ME, 4) != 0, "fünfter Held auf dem Brett")
	hud._process(hud.ALERT_TIME + 0.1)
	places._process(1.0)
	_check(not places.is_warning() and hud._alert == "" and hud._info.text != "", "Meldung bleibt stehen")
	# Tauschen und Umstellen gehen ohne Meldung; am Controller gilt dasselbe wie mit der Maus
	_drag_to(4, Rules.board_slot(0, 0))
	_check(places.types.has(Rules.UNIT_TYPES[4]) and not places.types.has(Rules.UNIT_TYPES[0]) and not places.is_warning(), "Tauschen bei vollem Brett: %s" % [places.types])
	_drag_to(Rules.board_slot(0, 0), Rules.board_slot(6, 2))
	_check(rules.unit_at(ME, Rules.board_slot(6, 2)) != 0 and not places.is_warning(), "Umstellen bei vollem Brett")
	_game._pick_slot(5)
	_game._pick_slot(Rules.board_slot(5, 1))
	_check(places.is_warning(), "Controller: volles Brett ohne Meldung")
	hud.show_alert("")
	places._process(1.0)
	# In jedem Fensterformat neben allem anderen, auch neben jedem Platz und der eigenen Figur
	var window := get_window().size
	var camera: Camera3D = _game.get_node("Camera")
	rules.players[ME].units.values()[0][1] = 2
	for canvas in CANVASES:
		get_window().size = Vector2i(canvas)
		await get_tree().process_frame
		for text: String in ["Kurz", TaktikHud.unit_text("tueftler")]:
			hud.set_info(text)
			await get_tree().process_frame
			_game._process(0.0)
			var rect := places.get_global_rect()
			_check(places.visible and get_viewport().get_visible_rect().encloses(rect), "%s: Zähler nicht im Bild: %s" % [canvas, rect])
			for node: Control in [hud._purse, hud._bands, hud._scores, hud._shop_panel, hud._info_box, hud._offer_panel]:
				_check(not rect.intersects(node.get_global_rect()), "%s: Zähler %s liegt auf %s" % [canvas, rect, node.get_global_rect()])
			for x in range(int(rect.position.x), int(rect.end.x), 12):
				for y in range(int(rect.position.y), int(rect.end.y), 12):
					_check(_game._slot_at(Vector2(x, y)) < 0, "%s: Zähler liegt auf Platz %d" % [canvas, _game._slot_at(Vector2(x, y))])
			_check_visible(camera, _game._commanders[ME], [rect] as Array[Rect2], "%s: eigene Figur" % canvas)
	get_window().size = window
	# Runde 2 und der Klappstuhl bringen je einen Platz
	_game._server_begin_battle()
	_game._process(0.0)
	_check(not places.visible, "Zähler im Kampf")
	places._process(9.0)
	_game._server_begin_shop(1)
	_check(places.limit == 5 and places.caption() == "+1 Platz", "Runde 2: %s, %d Plätze" % [places.caption(), places.limit])
	places._process(places.MORE_TIME + 0.1)
	_check(places.caption() == "Auf dem Brett", "„+1 Platz“ bleibt stehen")
	p.offer.assign(["stuhl", "keks", "banane"])
	_game._send_own(ME)
	_check(places.caption() == "Auf dem Brett", "„+1 Platz“ ohne neuen Platz")
	hud.perk_pressed.emit(0)
	_check(places.limit == 6 and places.caption() == "+1 Platz", "Klappstuhl: %s, %d Plätze" % [places.caption(), places.limit])


func _drag_to(from: int, to: int) -> void:
	var camera: Camera3D = _game.get_node("Camera")
	_click(camera.unproject_position(_game._slot_position(from)), true)
	_click(camera.unproject_position(_game._slot_position(to)), false)


## „Bereit“ zurücknehmen: danach geht wieder alles, der Kampf wartet, die Zeit läuft weiter; zu spät ändert nichts.
func _test_ready() -> void:
	await _start_game([1, 2, 3] as Array[int])
	var rules: Rules = _game._rules
	var hud: Control = _game._hud
	var button: Button = hud.ready_button()
	var p: Rules.Player = rules.players[ME]
	p.gold = 100
	_game._send_own(ME)
	_run(5.0)
	button.pressed.emit()
	button.pressed.emit() # Doppelklick
	_check(p.ready and _game._ready_ids == [ME], "Doppelklick nimmt „Bereit“ gleich zurück")
	_check(not button.disabled and button.text == "Doch nicht bereit" and hud._shop_panel.visible, "Knopf nach „Bereit“: %s" % button.text)
	_check(hud._info.text == "Warte auf andere … 1 von 3 bereit", "Warten nicht zu sehen: %s" % hud._info.text)
	hud.buy_pressed.emit(0)
	_check(p.units.is_empty() and hud._cards.all(func(card: Button) -> bool: return card.disabled), "Einkauf trotz „Bereit“")
	var left: float = _game._time_left
	_again(button)
	_check(not p.ready and not _game._my["ready"] and _game._ready_ids == [] and button.text == "Bereit", "„Bereit“ nicht zurückgenommen: %s" % [_game._ready_ids])
	_check(is_equal_approx(_game._time_left, left), "Zurücknehmen ändert die Zeit: %.2f statt %.2f" % [_game._time_left, left])
	# Danach geht wieder alles
	hud.buy_pressed.emit(0)
	_check(p.units.size() == 1, "kein Einkauf nach dem Zurücknehmen")
	_drag_to(0, Rules.board_slot(3, 1))
	_check(rules.board_count(ME) == 1, "kein Umstellen nach dem Zurücknehmen")
	_click(_game.get_node("Camera").unproject_position(_game._slot_position(Rules.board_slot(3, 1))), true)
	_click(_game.get_node("Camera").unproject_position(_game._slot_position(Rules.board_slot(3, 1))), false)
	hud.sell_pressed.emit()
	_check(p.units.is_empty(), "kein Verkaufen nach dem Zurücknehmen")
	# Der gewünschte Zustand zählt: zweimal dasselbe ändert nichts
	_game._rpc_ready(false)
	_check(not p.ready, "„nicht bereit“ schaltet um")
	_game._rpc_ready(true)
	_game._rpc_ready(true)
	_check(p.ready, "zweimal „bereit“ schaltet um")
	for id: int in rules.players: # jeder mit einem Helden, sonst ist der Kampf sofort vorbei
		rules.players[id].gold = 100
		rules.players[id].shop[0] = "brocken"
		rules.buy(id, 0)
	# Alle bereit, einer nimmt es im letzten Moment zurück: kein Kampf, die alte Zeit läuft weiter
	rules.players[2].ready = true
	rules.players[3].ready = true
	left = _game._time_left
	_game._server_check_ready()
	_run(0.3)
	_check(_game._stage == _game.Stage.SHOP and _game._time_left < 0.5, "Einkauf endet nicht, wenn alle bereit sind")
	_again(button)
	_check(absf(_game._time_left - (left - 0.3)) < 0.06, "Zeit nach dem Zurücknehmen: %.2f statt %.2f" % [_game._time_left, left - 0.3])
	_run(3.0)
	_check(_game._stage == _game.Stage.SHOP, "Kampf beginnt, obwohl einer nicht mehr bereit ist")
	_again(button)
	_run(0.7)
	_check(_game._stage == _game.Stage.BATTLE, "Kampf beginnt nicht, als wieder alle bereit sind")
	# Zu spät
	left = _game._time_left
	_game._rpc_ready(false)
	_again(button)
	_check(p.ready and _game._stage == _game.Stage.BATTLE and _game._time_left == left and _game._ready_ids.size() == 3, "zu spätes Zurücknehmen ändert etwas")
	# Fundstück: „Bereit“ ohne Wahl nimmt sie nicht vorweg, wer zurückgeht, wählt noch selbst
	_game._server_begin_shop(1)
	_check(not p.ready, "in Runde 2 noch bereit")
	_again(button)
	_check(p.perks.is_empty() and p.offer.size() == 3 and not hud._offer_panel.visible, "Fundstück bei „Bereit“ ausgelost: %s" % [p.perks])
	_again(button)
	_check(hud._offer_panel.visible, "Auswahl nach dem Zurücknehmen weg")
	_again(button)
	_game._server_begin_battle()
	_check(p.perks.size() == 1, "ohne Wahl kein Fundstück im Kampf")
	_game._process(0.0)
	_check(not _game._hud._places.visible, "Zähler im Kampf")


## Noch ein Klick auf „Bereit“, lange genug nach dem letzten.
func _again(button: Button) -> void:
	_game._ready_at = -_game.READY_PAUSE
	button.pressed.emit()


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
		if node.is_visible_in_tree() and (node is Label or node is Button or node.get_parent() == _game._hud) and node != _game._hud._versus:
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
	# Gegnerische Hälfte im Bild
	for col in Rules.COLS:
		var far := Battle.cell_position(col, Rules.ROWS - 1, 1)
		var point := camera.unproject_position(Vector3(far.x, 0.0, far.y))
		_check(screen.has_point(point), "gegnerisches Feld %d außerhalb: %s" % [col, point])
	var panels: Array[Rect2] = []
	for node: Control in [_game._hud._purse, _game._hud._bands, _game._hud._scores, _game._hud._shop_panel, _game._hud._info_box, _game._hud._places]:
		if node.is_visible_in_tree():
			panels.append(node.get_global_rect())
	# Jeder an seinem eigenen Brett, keine zwei Bretter am selben Ort; man selbst gut im Bild
	var homes: Array = _game._homes.values()
	_check(homes.size() == 12, "nicht jeder hat ein Brett: %d" % homes.size())
	for i in homes.size():
		for j in i:
			_check(absf(homes[i].x - homes[j].x) >= Rules.COLS * Battle.CELL + 2.0, "Bretter %d und %d überlappen" % [j, i])
	_check(_game._homes[ME] == Vector3.ZERO, "eigenes Brett nicht in der Mitte")
	_check_visible(camera, _game._commanders[ME], panels, "eigene Figur")
	# Symbole: über jeder Figur auf der Bank das passende, im Laden auf jeder Karte
	for uid: int in _game._shop_figures:
		var figure: Character = _game._shop_figures[uid]
		var icon: MeshInstance3D = figure.get_node_or_null("Icon")
		var type: String = _game._my["units"][uid][0]
		_check(icon != null and (icon.material_override as StandardMaterial3D).albedo_texture == _game._icons[type],
				"Figur %s ohne ihr Symbol" % type)
		if icon:
			var point := camera.unproject_position(icon.global_position)
			_check(point.y > 0.0 and point.y < shop_top, "Symbol %s nicht im Bild: %s" % [type, point])
	var shop: Array = _game._my["shop"]
	for i in shop.size():
		var card: Parts.Card = _game._hud._cards[i]
		_check(shop[i] == "" or card.type == shop[i] and card.icon_texture == _game._icons[shop[i]], "Karte %d ohne Symbol" % i)
	var figures: Array = _game.find_children("*", "Character", true, false)
	_check(figures.size() == 12 + Rules.BENCH, "Figuren: %d" % figures.size())
	# Kampf: der Gegner steht gegenüber, im Bild und nicht unter einer Anzeige
	_game._server_begin_battle()
	_game._move_camera(10.0) # Kamera ist unten angekommen
	await get_tree().process_frame
	_check(_game._camera_blend == 1.0, "Kamera fährt im Kampf nicht herunter")
	for side in 2: # beide Hälften ganz im Bild
		for col in [0, Rules.COLS - 1]:
			for row in [0, Rules.ROWS - 1]:
				var cell := Battle.cell_position(col, row, side)
				_check(screen.grow(-5.0).has_point(camera.unproject_position(Vector3(cell.x, 0.0, cell.y))), "Kampf: Feld %d/%d Seite %d außerhalb" % [col, row, side])
	panels.assign([_game._hud._purse.get_global_rect(), _game._hud._bands.get_global_rect(), _game._hud._scores.get_global_rect()])
	_check(_game._rival != _game.NO_RIVAL and _game._rival != _game.CPU, "12 Spieler: kein Gegner gegenüber")
	if _game._commanders.has(_game._rival):
		_check_visible(camera, _game._commanders[_game._rival], panels, "Gegner")
	_check_visible(camera, _game._commanders[ME], panels, "eigene Figur im Kampf")


## Figur mit Namen ganz im Bild, nicht unter einer Anzeige, nicht unter dem Titel.
func _check_visible(camera: Camera3D, figure: Node3D, panels: Array[Rect2], what: String) -> void:
	var screen := get_viewport().get_visible_rect()
	for height in [0.0, 1.2, 2.5]:
		var point := camera.unproject_position(figure.global_position + Vector3.UP * height)
		_check(screen.grow(-10.0).has_point(point) and point.y > 50.0, "%s nicht im Bild: %s" % [what, point])
		for rect in panels:
			_check(not rect.grow(6.0).has_point(point), "%s unter einer Anzeige: %s in %s" % [what, point, rect])


## Die allgemeine Rundenanzeige oben links („Runde 12 / 12 – Mongo-Taktik“, ui/round_overlay.gd) und die
## Anzeigen des Spiels dürfen sich nirgends überlappen. Die Karte mit dem Gold lag bis Dezember 2026
## darunter. Mit dem Aussehen des Spiels (PartyTheme), sonst sind die Ränder schmaler als in echt.
func _test_round_label() -> void:
	PartyTheme.install()
	get_tree().node_added.connect(PartyTheme.on_node_added)
	var before := [GameManager.minigame, GameManager.round_index, GameManager.rounds_total]
	for canvas in CANVASES:
		var root := Control.new()
		root.size = canvas
		add_child(root)
		var hud := TaktikHud.new()
		root.add_child(hud)
		hud.set_title("Runde 3/3 · Kampf gegen Alexandra Mey 01 · 25 s")
		hud.set_own(99, 5, 5, 7)
		hud.set_bands({ "raufbolde": 3, "dickschaedel": 2, "elemente": 1, "helfer": 0 })
		hud.set_perks(["banane", "kuchen"])
		hud.set_offer(["kopierer", "stuhl", "stehauf"])
		hud.set_shop(["tueftler", "dickschaedel", "", "volta", "saebel"].map(func(t: String) -> String: return "knallkopf" if t == "dickschaedel" else t),
				9, true, true, 9, false, { "tueftler": 2, "volta": 1 })
		var rows: Array = []
		for i in 12:
			rows.append(["Alexandra Mey %02d" % i, 9, Color.WHITE, i == 0, 1, i % 2 == 0])
		hud.set_scores(rows)
		_check(hud._scores.size.y > 12 * 20.0 and hud._scores.size.y < 280.0, "Punktetafel: %s" % hud._scores.size)
		hud.set_meter(range(7).map(func(i: int) -> Array: return [i, Rules.UNIT_TYPES[i], 1, i * 50.0, true]))
		hud.set_info(TaktikHud.unit_text("tueftler"))
		hud._shop_tween.custom_step(1.0) # Laden ist hereingefahren
		await get_tree().process_frame
		_check_panels(hud, canvas)
		var overlay: Control = RoundOverlayScene.instantiate()
		root.add_child(overlay)
		for text: String in ["Runde 12 / 12 – " + Info.title, "FINALE ×%d – %s" % [GameManager.FINALE_FACTOR, Info.title]]:
			var label: Label = overlay.get_node("%RoundLabel")
			label.text = text
			label.visible = true
			label.reset_size()
			await get_tree().process_frame
			var taken := label.get_global_rect()
			_check(taken.size.x > 100.0 and taken.size.y > 20.0, "Rundenanzeige nicht aufgebaut: %s" % taken)
			for node: Control in hud.find_children("*", "Control", true, false):
				if node.is_visible_in_tree() and (node is Label or node is Button or node.get_parent() == hud):
					var rect := _text_rect(node)
					_check(not taken.grow(4.0).intersects(rect), "%s: „%s“ %s liegt auf %s %s" % [canvas, text, taken, node.get_class(), rect])
		root.free()
	get_tree().node_added.disconnect(PartyTheme.on_node_added)
	_check(before == [GameManager.minigame, GameManager.round_index, GameManager.rounds_total], "Test verändert den Rundenstand")


## Keine zwei Kästen übereinander, nichts ragt aus dem Bild oder aus seinem Kasten, Texte passen.
func _check_panels(hud: Control, canvas: Vector2) -> void:
	var boxes: Array = [hud._title, hud._purse, hud._bands, hud._perk_box, hud._scores, hud._meter, hud._offer_panel, hud._shop_panel, hud._info_box]
	for i in boxes.size():
		var a := _text_rect(boxes[i])
		if a.size.x < 3.0: # leere Beschriftung
			continue
		_check(Rect2(Vector2.ZERO, canvas).grow(0.5).encloses(a), "%s: %s ragt aus dem Bild: %s" % [canvas, boxes[i], a])
		for j in i:
			if _text_rect(boxes[j]).size.x >= 3.0:
				_check(not a.grow(-1.0).intersects(_text_rect(boxes[j])), "%s: %s liegt auf %s" % [canvas, a, _text_rect(boxes[j])])
	for card: Button in hud._offer_cards:
		var parts: Array = card.get_meta("parts")
		for label: Label in [parts[1], parts[2]]:
			_check(card.get_global_rect().encloses(label.get_global_rect()), "%s: Text „%s“ passt nicht auf die Karte" % [canvas, label.text])
	var font := Parts.Draw.font()
	for band in Rules.Units.BANDS:
		for count in 4:
			var text := Parts.Bands.row_text(band, count)
			_check(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= hud._bands.size.x - 52.0, "Bande abgeschnitten: %s" % text)
	for type in Rules.UNIT_TYPES: # Name und Bande passen neben das Symbol
		var wide: float = hud.CARD_SIZE.x - 84.0
		var title: String = Rules.def_of(type).display_name
		_check(Parts.Draw.fit(title, 18, wide - 24.0) >= 13, "Name zu lang für die Karte: %s" % title)
		_check(font.get_string_size(Rules.Units.band_label(type), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= wide, "Bande zu lang für die Karte: %s" % type)


## Was von einer Anzeige zu sehen ist: bei mittigen Beschriftungen nur die Breite des Texts.
func _text_rect(node: Control) -> Rect2:
	var rect := node.get_global_rect()
	if node is Label and (node as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		var label := node as Label
		var width := minf(rect.size.x, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				label.get_theme_font_size("font_size")).x)
		rect = Rect2(rect.get_center().x - width * 0.5, rect.position.y, width, rect.size.y)
	return rect
