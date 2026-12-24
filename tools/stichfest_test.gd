extends Node
## Test von Stichfest ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/stichfest_test.tscn
## Prüft Deck und Regeln (Bedienpflicht, Trumpf, Pirat, Fahne, Meuterei, Papagei, Punkte,
## kein Pulverfass mehr), einen ganzen Ablauf im Host-Modus mit Wertung durch den Server,
## ungültige Eingaben, geheime Ansagen, Abgänge, Zeitablauf und ob die Anzeige mit 12 Spielern ins Bild passt.
## Dazu die Anzeige-Hilfen: Leuchten (gewinnende Tischkarte, Handkarten, die gewinnen würden) gegen
## die echte Stichwertung, Tooltips in Hand und Tisch und die Frage bei der Ansage.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/stichfest/stichfest.tscn")
const GameScript := preload("res://minigames/stichfest/stichfest.gd")
const CardDeck := preload("res://minigames/stichfest/card_deck.gd")
const Info: MinigameInfo = preload("res://minigames/stichfest/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1 # eigene ID ohne Verbindung

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_info()
	_test_deck()
	_test_rules()
	_test_new_cards()
	_test_times()
	_test_scores()
	_test_plans()
	_test_glow_logic()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9 # das Zeitlimit des Frameworks greift hier nicht
	await _test_full_game()
	await _test_invalid_input()
	await _test_leaving()
	await _test_timeouts()
	await _test_layout()
	await _test_glow_display()
	if _game:
		_game.free()
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Ohne Szene ---------------------------------------------------------------------

func _test_info() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(MinigameRegistry.get_info("stichfest") == Info, "Registry findet das Minispiel nicht")
	_check(Info.min_players == 2 and Info.max_players == 12 and Info.supports_solo and not Info.supports_teams,
			"Spielerzahl/Modus falsch")
	_check(Info.get_preview() != null, "kein Menübild assets/modi/stichfest.webp")


func _test_deck() -> void:
	var deck := CardDeck.create_deck()
	var ids := {}
	for card in deck:
		_check(not ids.has(card["id"]), "Karte doppelt: " + card["id"])
		ids[card["id"]] = true
		_check(CardDeck.card_name(card) != "Karte" and CardDeck.card_hint(card) != "", "Karte ohne Namen: %s" % card)
	_check(deck.size() == 4 * 14 + 18 and CardDeck.MAX_VALUE == 14, "Deck hat %d Karten" % deck.size())
	var counts := {}
	for card in deck:
		counts[card["type"]] = int(counts.get(card["type"], 0)) + 1
	var want := { "number": 56, "pirate": 5, "mermaid": 2, "skull_king": 1, "whale": 1, "kraken": 1,
			"flag": 4, "mutiny": 2, "parrot": 2 }
	_check(counts == want, "Zusammensetzung falsch: %s" % counts)
	# Jede Sonderkarte kommt beim Mischen vor (über viele Runden aus der Saat der Runde)
	var seen_types := {}
	var shuffle_rng := RandomNumberGenerator.new()
	for seed_value in 40:
		shuffle_rng.seed = seed_value
		var shuffled := CardDeck.create_deck()
		CardDeck.shuffle(shuffled, shuffle_rng)
		for card in shuffled.slice(0, 12):
			seen_types[card["type"]] = true
	_check(seen_types.size() == want.size(), "nicht jede Kartenart wird je ausgeteilt: %s" % [seen_types.keys()])
	# Mischen ist mit gleicher Saat gleich, mit anderer anders, und verliert nichts
	var a := CardDeck.create_deck()
	var b := CardDeck.create_deck()
	var c := CardDeck.create_deck()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	CardDeck.shuffle(a, rng)
	rng.seed = 7
	CardDeck.shuffle(b, rng)
	rng.seed = 8
	CardDeck.shuffle(c, rng)
	_check(a == b and a != c, "Mischen hängt nicht (nur) von der Saat ab")
	_check(a.size() == deck.size(), "Mischen verliert Karten")


func _n(color: String, value: int) -> Dictionary:
	return { "id": "number_%s_%d" % [color, value], "type": CardDeck.NUMBER, "color": color, "value": value }


func _s(type: String, index := 0) -> Dictionary:
	return { "id": "%s_%d" % [type, index], "type": type, "color": "", "value": 0 }


## Baut einen Stich wie der Server (mit Papagei-Auflösung); Spieler-IDs 1, 2, 3 …
func _trick(cards: Array) -> Array[Dictionary]:
	var trick: Array[Dictionary] = []
	for i in cards.size():
		var previous: Dictionary = {} if trick.is_empty() else trick[-1]["effective"]
		trick.append({ "id": i + 1, "card": cards[i], "effective": CardDeck.effective_card(cards[i], previous) })
	return trick


func _winner(cards: Array) -> int:
	return CardDeck.evaluate(_trick(cards))["winner"]


func _test_rules() -> void:
	var hand: Array[Dictionary] = [_n("yellow", 3), _n("green", 9), _s(CardDeck.PIRATE)]
	_check(CardDeck.can_play(_n("yellow", 3), hand, "yellow"), "bedienen geht nicht")
	_check(not CardDeck.can_play(_n("green", 9), hand, "yellow"), "Bedienpflicht fehlt")
	_check(CardDeck.can_play(_s(CardDeck.PIRATE), hand, "yellow"), "Sonderkarte trotz Farbe verboten")
	_check(CardDeck.can_play(_n("green", 9), hand, "purple"), "ohne Farbe darf man nicht abwerfen")
	_check(CardDeck.can_play(_n("green", 9), hand, ""), "Anspielen verboten")
	# Farbe, Trumpf, Pirat, Fahne
	_check(_winner([_n("yellow", 5), _n("yellow", 12), _n("green", 13)]) == 2, "höchste der Farbe gewinnt nicht")
	_check(_winner([_n("yellow", 5), _n("black", 1), _n("yellow", 13)]) == 2, "Trumpf sticht nicht")
	_check(_winner([_n("black", 13), _s(CardDeck.PIRATE, 0), _s(CardDeck.PIRATE, 1)]) == 2, "erster Pirat gewinnt nicht")
	_check(_winner([_s(CardDeck.FLAG), _n("purple", 2)]) == 2, "Fahne gewinnt")
	_check(_winner([_s(CardDeck.FLAG, 0), _s(CardDeck.FLAG, 1), _s(CardDeck.FLAG, 2)]) == 1,
			"lauter Fahnen: Anspieler gewinnt nicht")
	_check(CardDeck.led_color(_trick([_s(CardDeck.FLAG), _n("green", 4), _n("yellow", 9)])) == "green",
			"Farbe nach Fahne falsch")
	# Meuterei: das Schwächste gewinnt, die Meuterei selbst nie
	_check(_winner([_n("yellow", 5), _n("yellow", 12), _s(CardDeck.MUTINY)]) == 1, "Meuterei: kleine Zahl gewinnt nicht")
	_check(_winner([_n("yellow", 5), _n("green", 2), _n("black", 1), _s(CardDeck.MUTINY)]) == 2,
			"Meuterei: Abwurf schlägt Farbe und Trumpf nicht")
	_check(_winner([_n("yellow", 5), _n("yellow", 12), _s(CardDeck.PIRATE), _s(CardDeck.MUTINY), _s(CardDeck.FLAG)]) == 5,
			"Meuterei: Fahne gewinnt nicht")
	_check(_winner([_s(CardDeck.PIRATE), _n("black", 13), _s(CardDeck.MUTINY)]) == 2, "Meuterei: Pirat gewinnt")
	_check(_winner([_s(CardDeck.MUTINY, 0), _s(CardDeck.MUTINY, 1)]) == 1, "nur Meutereien: kein Gewinner")
	_check(_winner([_n("yellow", 5), _n("yellow", 12), _s(CardDeck.PIRATE), _n("black", 2)]) == 3, "Pirat verliert")
	var reversed := _trick([_n("yellow", 5), _n("yellow", 12), _n("black", 1), _s(CardDeck.PIRATE), _s(CardDeck.PARROT)])
	# Papagei wiederholt den Pirat: zwei Pirate, der erste gewinnt
	_check(CardDeck.evaluate(reversed)["winner"] == 4, "Papagei als Pirat falsch")
	_check(reversed[4]["effective"]["type"] == CardDeck.PIRATE and reversed[4]["effective"]["id"] == "parrot_0",
			"Papagei übernimmt die Karte nicht")
	_check(_trick([_s(CardDeck.PARROT)])[0]["effective"]["type"] == CardDeck.FLAG, "Papagei als erste Karte keine Fahne")
	_check(_winner([_n("green", 3), _n("green", 11), _s(CardDeck.PARROT)]) == 2, "Papagei auf Zahl schlägt Original")
	# Das Pulverfass (Stich zählt doppelt) ist ganz entfernt (Wunsch Niklas): weder im Deck noch in
	# der Wertung, jeder gewonnene Stich zählt genau einmal.
	for card in CardDeck.create_deck():
		_check(not String(card["type"]).contains("powder") and not String(card["id"]).contains("powder"),
				"Pulverfass noch im Deck: %s" % card)
	var deck_script: GDScript = CardDeck
	_check(not deck_script.get_script_constant_map().has("POWDER_KEG"), "Konstante POWDER_KEG gibt es noch")
	_check(not CardDeck.evaluate(_trick([_n("green", 3), _n("green", 9)])).has("double"),
			"Wertung kennt noch doppelte Stiche")


func _bonus(cards: Array) -> int:
	return CardDeck.evaluate(_trick(cards))["bonus"]


func _test_new_cards() -> void:
	var pirate := _s(CardDeck.PIRATE)
	var mermaid := _s(CardDeck.MERMAID)
	var king := _s(CardDeck.SKULL_KING)
	var whale := _s(CardDeck.WHALE)
	var kraken := _s(CardDeck.KRAKEN)
	# Rangfolge: Totenkopf-König > Pirat > Meerjungfrau > Trumpf > Farbe; Meerjungfrau fängt den Totenkopf-König
	_check(_winner([_n("black", 14), mermaid]) == 2, "Meerjungfrau schlägt Zahl nicht")
	_check(_winner([mermaid, pirate]) == 2, "Pirat schlägt Meerjungfrau nicht")
	_check(_winner([pirate, king]) == 2, "Totenkopf-König schlägt Pirat nicht")
	_check(_winner([king, mermaid]) == 2, "Meerjungfrau schlägt Totenkopf-König nicht")
	_check(_winner([pirate, king, mermaid]) == 3, "Meerjungfrau gewinnt nicht gegen Pirat und Totenkopf-König")
	_check(_winner([_n("green", 5), king, _n("black", 14)]) == 2, "Totenkopf-König schlägt Zahlen nicht")
	# Bonus 14: 10 (Schwarz 20), nur für den Gewinner des Stichs
	_check(_bonus([_n("green", 14), _n("green", 2)]) == 10, "grüne 14: kein Bonus")
	_check(_bonus([_n("yellow", 14), _n("yellow", 2)]) == 10 and _bonus([_n("purple", 14), _n("purple", 2)]) == 10, "gelbe/violette 14")
	_check(_bonus([_n("black", 14), _n("black", 2)]) == 20, "schwarze 14: kein Bonus")
	_check(_bonus([_n("green", 14), _n("black", 14), _n("yellow", 14)]) == 40, "mehrere 14 addieren sich nicht")
	_check(_bonus([_n("green", 13), _n("green", 2)]) == 0, "Bonus ohne 14")
	_check(_bonus([_n("green", 14), pirate]) == 10, "14 im Stich des Piraten ohne Bonus")
	# Duelle
	_check(_bonus([mermaid, pirate]) == 20, "Pirat fängt Meerjungfrau: 20")
	_check(_bonus([mermaid, mermaid, pirate]) == 40, "Pirat fängt zwei Meerjungfrauen: 40")
	_check(_bonus([pirate, _s(CardDeck.PIRATE, 1), king]) == 60, "Totenkopf-König fängt zwei Piraten: 60")
	_check(_bonus([pirate, king]) == 30, "Totenkopf-König fängt Pirat: 30")
	_check(_bonus([king, mermaid]) == 40, "Meerjungfrau fängt Totenkopf-König: 40")
	_check(_bonus([pirate, king, mermaid]) == 40, "Meerjungfrau gegen Totenkopf-König und Pirat: 40")
	_check(_bonus([_n("green", 4), pirate]) == 0, "Bonus ohne Duell")
	_check(_bonus([mermaid, _s(CardDeck.MUTINY), pirate]) == 0, "Fang-Bonus trotz Meuterei")
	_check(_bonus([_n("black", 14), _n("green", 1), _s(CardDeck.MUTINY)]) == 20, "14-Bonus bei Meuterei fehlt")
	# Kraken: Stich zählt für niemanden, wer ihn gewonnen hätte, spielt an
	var voided := CardDeck.evaluate(_trick([_n("green", 3), kraken, _n("green", 9)]))
	_check(voided["void"] and voided["winner"] == 3 and voided["bonus"] == 0, "Kraken: %s" % voided)
	_check(CardDeck.evaluate(_trick([_n("green", 14), kraken]))["bonus"] == 0, "Bonus im Kraken-Stich")
	# Wal: Sonderkarten sind Fahnen, die höchste Zahl gewinnt, egal welche Farbe
	var whale_trick := CardDeck.evaluate(_trick([_n("green", 12), king, whale, _n("yellow", 13), _n("black", 2)]))
	_check(not whale_trick["void"] and whale_trick["winner"] == 4, "Wal: höchste Zahl gewinnt nicht: %s" % whale_trick)
	_check(_bonus([pirate, mermaid, whale, _n("green", 14)]) == 10, "Wal: Boni der Sonderkarten bleiben")
	_check(CardDeck.evaluate(_trick([pirate, whale, king]))["void"], "Wal ohne Zahl zählt")
	_check(_winner([_n("green", 12), _s(CardDeck.MUTINY), whale, _n("green", 3)]) == 1, "Wal hebt Meuterei nicht auf")
	_check(CardDeck.evaluate(_trick([_n("green", 3), whale, kraken]))["void"], "Kraken nach Wal gilt nicht")
	_check(not CardDeck.evaluate(_trick([_n("green", 3), kraken, whale]))["void"], "Wal nach Kraken gilt nicht")
	# Namen und Hinweise der neuen Karten
	_check(CardDeck.card_name(pirate) == "Pirat" and CardDeck.card_name(mermaid) == "Meerjungfrau", "Kartennamen")
	for card in [pirate, mermaid, king, whale, kraken]:
		_check(CardDeck.can_play(card, [_n("green", 1), card] as Array[Dictionary], "green"), "Sonderkarte nicht spielbar")


## Zugzeit: immer 15 s, nur Abwesende weniger.
func _test_times() -> void:
	_check(GameScript.PLAY_TIME >= 15.0, "Zugzeit unter 15 s")
	_check(GameScript.AFK_TIME < GameScript.PLAY_TIME, "Abwesende bekommen nicht weniger Zeit")


func _test_scores() -> void:
	_check(CardDeck.calculate_score(2, 2, 4) == 20, "Treffer 2 falsch")
	_check(CardDeck.calculate_score(0, 0, 6) == 60, "Null getroffen falsch")
	_check(CardDeck.calculate_score(0, 0, 1) == 10, "Null getroffen mit einer Karte falsch")
	_check(CardDeck.calculate_score(1, 3, 4) == -10, "Abweichung falsch")
	_check(CardDeck.calculate_score(0, 1, 4) == -40, "Null verfehlt falsch")
	_check(CardDeck.calculate_score(0, 3, 6) == -60, "Null verfehlt (mehrere Stiche) falsch")
	_check(CardDeck.calculate_score(2, 2, 4, 30) == 50, "Bonus bei Treffer fehlt")
	_check(CardDeck.calculate_score(2, 1, 4, 30) == -5, "Bonus trotz verfehlter Ansage")


func _test_plans() -> void:
	var deck_size := CardDeck.create_deck().size()
	for count in range(2, 13):
		var plan := GameScript.round_plan(count)
		_check(plan.size() == 3, "%d Spieler: %d Runden" % [count, plan.size()])
		for cards in plan:
			_check(cards >= 1 and cards * count <= deck_size, "%d Spieler: %d Karten passen nicht" % [count, cards])
		# Grobe Höchstdauer, wenn alle zügig (3 s) spielen
		var tricks := 0
		for cards in plan:
			tricks += cards
		var seconds := 3 * GameScript.BID_TIME / 2.0 + tricks * (count * 3.0 + GameScript.TRICK_PAUSE) \
				+ 3 * GameScript.ROUND_RESULT_TIME
		_check(seconds < Info.max_duration, "%d Spieler: zügige Runde dauert %d s" % [count, seconds])


## Leucht-Logik (Anzeige) gegen die Stichwertung (Regel): viele zufällige Stiche aus dem echten Deck.
func _test_glow_logic() -> void:
	var rng := RandomNumberGenerator.new()
	var mismatches := 0
	var glowing := 0
	var cases := 0
	for seed_value in 3000:
		rng.seed = seed_value
		var deck := CardDeck.create_deck()
		CardDeck.shuffle(deck, rng)
		var players := rng.randi_range(2, 8)
		var played := rng.randi_range(0, players - 1)
		var trick := _trick(deck.slice(0, played))
		# Gewinnende Tischkarte: genau die, die evaluate als Gewinner nennt (außer der Stich ist hinfällig)
		var expected_index := -1
		if not trick.is_empty():
			var current := CardDeck.evaluate(trick)
			if not current["void"]:
				expected_index = int(current["winner"]) - 1
		if CardDeck.winning_index(trick) != expected_index:
			mismatches += 1
		# Jede mögliche nächste Karte: leuchtet genau dann, wenn sie den Stich jetzt gewönne
		var me := played + 1
		for card: Dictionary in deck.slice(played, played + 6):
			cases += 1
			var full := _trick(deck.slice(0, played) + [card])
			var result := CardDeck.evaluate(full)
			var wins: bool = not trick.is_empty() and not result["void"] and int(result["winner"]) == me
			if CardDeck.would_win(trick, card, me) != wins:
				mismatches += 1
			if wins:
				glowing += 1
	_check(mismatches == 0, "Leuchten weicht in %d Fällen von der Stichwertung ab" % mismatches)
	_check(glowing > cases / 10 and glowing < cases, "Leuchten zu selten/oft: %d von %d" % [glowing, cases])
	# Ein paar Fälle von Hand
	var pirate := _s(CardDeck.PIRATE)
	var lead := _trick([_n("yellow", 12)])
	_check(CardDeck.winning_index(lead) == 0, "einzige Karte gewinnt nicht")
	_check(CardDeck.would_win(lead, pirate, 2), "Pirat schlägt Gelb 12 nicht (Leuchten)")
	_check(CardDeck.would_win(lead, _n("yellow", 13), 2), "Gelb 13 schlägt Gelb 12 nicht (Leuchten)")
	_check(not CardDeck.would_win(lead, _n("yellow", 3), 2), "Gelb 3 leuchtet gegen Gelb 12")
	_check(CardDeck.would_win(lead, _n("black", 1), 2), "Trumpf leuchtet nicht")
	_check(not CardDeck.would_win(lead, _n("green", 14), 2), "Abwurf leuchtet")
	_check(not CardDeck.would_win(lead, _s(CardDeck.KRAKEN), 2), "Kraken leuchtet (Stich zählt für niemanden)")
	_check(not CardDeck.would_win(lead, _s(CardDeck.PARROT), 2), "Papagei als Kopie leuchtet (erste Karte gewinnt)")
	_check(CardDeck.would_win(_trick([_n("yellow", 12)]), _s(CardDeck.MUTINY), 2) == false, "Meuterei selbst leuchtet")
	_check(not CardDeck.would_win([] as Array[Dictionary], pirate, 1), "Anspielen leuchtet")
	_check(CardDeck.winning_index(_trick([_n("green", 3), _s(CardDeck.KRAKEN)])) == -1, "Kraken-Stich hat einen Gewinner")
	_check(CardDeck.winning_index(_trick([_n("yellow", 12), _n("yellow", 2), _s(CardDeck.MUTINY)])) == 1,
			"Meuterei: Gelb 2 leuchtet nicht")


# --- Mit Szene -------------------------------------------------------------------------

func _start_game(ids: Array[int], viewers := 0) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids + range(100, 100 + viewers):
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	if not NetworkManager.players.has(ME):
		NetworkManager.players[ME] = { "name": "Ich", "color": 0, "ready": true, "order": 0 }
	_ranking = []
	GameManager.round_seed = 4321 + ids.size()
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


## Spielt für jeden Spieler die Karte, die auch ein Bot nähme (für den Host per Klick).
func _play_turn() -> void:
	var id: int = _game._current
	var card: Dictionary = _game.choose_card(_game._hands[id], _game._trick, _game._tricks.get(id, 0), _game._bids.get(id, 0))
	if id == ME:
		var index: int = _game._my_hand.find(card)
		var button: Button = _game._card_box.get_child(index)
		_check(not button.disabled, "eigene erlaubte Karte gesperrt")
		button.pressed.emit()
	else:
		_game._rpc_play_checked(id, card["id"])


func _test_full_game() -> void:
	var ids: Array[int] = [1, 2, 3]
	await _start_game(ids)
	var plan := GameScript.round_plan(3)
	_check(_game._characters.size() == 3, "nicht alle Figuren da")
	var expected := { 1: 0, 2: 0, 3: 0 }
	for number in plan.size():
		_check(_game._phase == GameScript.Phase.BIDDING and _game._round == number + 1, "Runde %d beginnt nicht" % (number + 1))
		_check(_game._my_hand.size() == plan[number], "eigene Hand hat %d Karten" % _game._my_hand.size())
		_check(_game._bid_box.visible and _game._bid_box.get_child_count() == plan[number] + 1, "Ansage-Knöpfe fehlen")
		# Hände sind verschieden und kommen aus einem Deck
		var seen := {}
		for id in ids:
			for card: Dictionary in _game._hands[id]:
				_check(not seen.has(card["id"]), "Karte zweimal ausgeteilt")
				seen[card["id"]] = true
		# Ansagen: Spieler 2 sagt an, die anderen sehen sie noch nicht
		_game._bids[2] = 1
		_game._sync_state()
		_check(_game._state["bids"].is_empty() and _game._state["bid_done"].has(2), "Ansage vor dem Aufdecken sichtbar")
		_game._bids.erase(2)
		var bids := { 1: 0, 2: 1, 3: mini(1, plan[number]) }
		_game._bid_box.get_child(bids[1]).pressed.emit()
		_check(_game._bids.get(1) == bids[1], "Klick auf Ansage kommt nicht an")
		_check(not _game._bid_box.visible, "Ansage-Knöpfe nach der Ansage noch da")
		for id in [2, 3]:
			_game._bids[id] = bids[id]
		_game._finish_bidding()
		_check(_game._phase == GameScript.Phase.PLAYING, "Spiel startet nach den Ansagen nicht")
		_check(_game._state["bids"].size() == 3, "Ansagen nach dem Aufdecken nicht sichtbar")
		var tricks := { 1: 0, 2: 0, 3: 0 }
		var bonus := { 1: 0, 2: 0, 3: 0 }
		_check(_game._turn_time(_game._current) == 15.0, "Zugzeit nicht 15 s")
		for t in plan[number]:
			for k in 3:
				_check(_game._current in ids, "niemand ist dran")
				await _play_turn()
			_check(_game._trick_pause > 0.0, "Stich wird nicht ausgewertet")
			var result := CardDeck.evaluate(_game._trick)
			if not result["void"]:
				tricks[result["winner"]] += 1
				bonus[result["winner"]] += result["bonus"]
			_check(_game._starter == result["winner"], "Gewinner spielt nicht an")
			_check(_game._table_cards.get_child_count() == 3, "Karten liegen nicht auf dem Tisch")
			_game._trick_pause = 0.0001
			await get_tree().process_frame
		_check(_game._phase == GameScript.Phase.ROUND_END, "Runde endet nicht")
		_check(_game._tricks == tricks, "Stiche falsch: %s statt %s" % [_game._tricks, tricks])
		for id in ids:
			expected[id] += CardDeck.calculate_score(bids[id], tricks[id], plan[number], bonus[id])
		_check(_game._scores == expected, "Punkte falsch: %s statt %s" % [_game._scores, expected])
		_game._timer = 0.0
		await get_tree().process_frame
	_check(_game.is_ending() and _ranking.is_empty(), "Ergebnistafel kommt sofort")
	_game.finish_now()
	_check(not _ranking.is_empty(), "Spiel endet nicht")
	_check(_ranking == _game.make_ranking(expected), "Rangliste falsch: %s" % [_ranking])


func _test_invalid_input() -> void:
	var ids: Array[int] = [1, 2]
	await _start_game(ids)
	_game._rpc_bid(_game._round + 1, 0) # falsche Runde
	_game._rpc_bid(_game._round, 99) # zu hoch
	_check(_game._bids.is_empty(), "ungültige Ansage angenommen")
	_game._rpc_bid(_game._round, 0)
	_game._rpc_bid(_game._round, 1) # zweite Ansage
	_check(_game._bids.get(ME) == 0, "zweite Ansage ändert die erste")
	_game._bids[2] = 0
	_game._finish_bidding()
	var current: int = _game._current
	var other: int = 2 if current == ME else ME
	var other_card: Dictionary = _game._hands[other][0]
	_game._rpc_play_checked(other, other_card["id"]) # nicht dran
	_game._rpc_play_checked(current, "number_black_99") # nicht auf der Hand
	_game._rpc_play_checked(current, other_card["id"]) # fremde Karte
	_check(_game._trick.is_empty(), "ungültige Karte angenommen")
	# Bedienpflicht auch auf dem Server
	_game._hands[current] = [_n("green", 3), _n("yellow", 4)] as Array[Dictionary]
	_game._hands[other] = [_n("green", 5), _n("yellow", 6)] as Array[Dictionary]
	_game._rpc_play_checked(current, "number_green_3")
	_game._rpc_play_checked(other, "number_yellow_6")
	_check(_game._trick.size() == 1, "Bedienpflicht auf dem Server nicht geprüft")
	_game._rpc_play_checked(other, "number_green_5")
	_check(_game._trick.size() == 2 and _game._trick_pause > 0.0, "erlaubte Karte abgelehnt")


func _test_leaving() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids)
	# Abgang während der Ansage: Ansage endet, sobald die übrigen angesagt haben
	for id in [1, 2]:
		_game._bids[id] = 0
	_game._bids[3] = 1
	_game.on_player_left(4)
	_check(_game._phase == GameScript.Phase.PLAYING, "wartet nach Abgang auf die Ansage")
	_check(not _game._active.has(4) and _game._current != 4, "Gegangener ist noch dran")
	# Abgang mitten im Stich, wenn der Gegangene dran ist: der Nächste ist dran
	await _play_turn()
	var leaving: int = _game._current
	_game.on_player_left(leaving)
	_check(_game._current != leaving and _game._current in _game._active, "nach Abgang ist niemand dran")
	await _play_turn()
	_check(_game._trick_pause > 0.0, "Stich mit zwei Übrigen endet nicht")
	_game.force_finish()
	_check(_ranking.any(func(place: Array) -> bool: return place.has(4)), "Gegangener fehlt in der Rangliste")
	# Alle weg: das Spiel endet
	await _start_game(ids)
	for id in ids:
		_game.on_player_left(id)
	_check(_game.finish_now() and not _ranking.is_empty(), "Spiel ohne Spieler endet nicht")


## Ohne Eingaben läuft das Spiel von selbst durch (Zeitablauf, danach kurze Züge).
func _test_timeouts() -> void:
	var ids: Array[int] = [1, 2, 5, 6]
	await _start_game(ids, 1)
	var frames := 0
	while _ranking.is_empty() and frames < 5000:
		_game._timer = minf(_game._timer, 0.0)
		_game._trick_pause = minf(_game._trick_pause, 0.001)
		await get_tree().process_frame
		frames += 1
	_check(not _ranking.is_empty(), "Spiel ohne Eingaben endet nicht")
	_check(_game._afk.size() == 4 and _game._turn_time(5) == GameScript.AFK_TIME, "Abwesende bekommen volle Zeit")
	# Zuschauer sieht keine Hand und keine Knöpfe
	await _start_game([5, 6] as Array[int])
	_check(_game._my_hand.is_empty() and not _game._bid_box.visible and not _game._card_box.visible,
			"Zuschauer bekommt Karten oder Knöpfe")
	_game._rpc_bid(_game._round, 0)
	_check(_game._bids.is_empty(), "Zuschauer darf ansagen")


## Mit 12 Spielern und langen Namen muss alles ins Bild passen.
func _test_layout() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = []
	ids.assign(range(1, 13))
	await _start_game(ids)
	for id in ids:
		if id != ME:
			_game._bids[id] = 0
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(2.0)
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button) and node.get("text") != "":
			_check(screen.encloses(node.get_global_rect()), "ragt aus dem Bild: %s %s" % [node.get("text"), node.get_global_rect()])
	# Die Punktetafel ist gezeichnet (stich_tafel.gd): alle zwölf in Sitzreihenfolge, ganz im Bild
	var board: Control = _game._board
	_check(board._rows.map(func(row: Dictionary) -> String: return row["name"]) == _game._seats.map(_game.get_player_name)
			and board._rows.size() == 12, "Punktetafel unvollständig: %s" % [board._rows])
	_check(board.is_visible_in_tree() and board.size.y > 12 * 20.0 and screen.encloses(board.get_global_rect()),
			"Punktetafel ragt aus dem Bild: %s" % board.get_global_rect())
	var cards: Rect2 = _game._card_box.get_global_rect()
	_check(screen.encloses(cards), "Handkarten ragen hinaus: %s" % cards)
	# Kamera sieht den Tisch und die Karten darauf
	var camera: Camera3D = _game._camera
	_check(not camera.is_position_behind(Vector3(0, GameScript.TABLE_TOP, 0)), "Kamera sieht den Tisch nicht")
	var center := camera.unproject_position(Vector3(0, GameScript.TABLE_TOP, 0))
	_check(center.y > 100 and center.y < cards.position.y, "Tischmitte von den Handkarten verdeckt: %s" % center)
	_game.force_finish()


## Anzeige im Spiel: Leuchten in Hand und Tisch, Tooltips, Frage bei der Ansage.
func _test_glow_display() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = [1, 2, 3]
	await _start_game(ids)
	_check(_game._hint_label.text.begins_with(GameScript.BID_QUESTION) and _game._hint_label.visible,
			"Frage bei der Ansage fehlt: %s" % _game._hint_label.text)
	_check(Loc.german(_game._last_result).contains("glaubst du zu gewinnen"), "Rundenstart fragt nicht")
	for id in ids:
		_game._bids[id] = 1
	_game._finish_bidding()
	# Feste Lage: Spieler 3 hat Gelb 12 gelegt, Spieler 1 (ich) ist dran
	_game._hands[1] = [_n("yellow", 3), _n("yellow", 13), _s(CardDeck.PIRATE), _s(CardDeck.KRAKEN), _n("black", 2)] as Array[Dictionary]
	_game._hands[2] = [_n("green", 4), _n("green", 5)] as Array[Dictionary]
	_game._hands[3] = [_n("yellow", 12), _n("purple", 1)] as Array[Dictionary]
	_game._send_hand(1)
	_game._starter = 3
	_game._trick.clear()
	_game._current = 3
	_game._play_card(3, _n("yellow", 12))
	_check(_game._current == 1, "falscher Spieler dran: %d" % _game._current)
	await get_tree().process_frame
	# Hand: Gelb 13 und Pirat gewinnen; Gelb 3 nicht, Kraken nicht, Schwarz 2 nicht erlaubt (Bedienpflicht)
	var want := [false, true, true, false, false]
	var got := []
	for i in _game._card_box.get_child_count():
		got.append(_game._card_box.get_child(i).get_node("Glow").visible)
	_check(got == want, "leuchtende Handkarten %s statt %s" % [got, want])
	_check(_game._hint_label.text.contains("Leuchtende Karten"), "Hinweis aufs Leuchten fehlt")
	# Tisch: die einzige Karte gewinnt gerade und hat den Leuchtrahmen
	_check(_game._table_winner == 0 and _game._glow_frame.visible, "Leuchtrahmen auf dem Tisch fehlt")
	# Ich spiele den Piraten: jetzt leuchtet er auf dem Tisch, meine Hand nicht mehr
	_game._rpc_play_checked(1, "pirate_0")
	await get_tree().process_frame
	var trick: Array[Dictionary] = []
	trick.assign(_game._state["trick"])
	_check(_game._table_winner == CardDeck.winning_index(trick) and _game._table_winner == 1, "falsche Karte leuchtet: %d" % _game._table_winner)
	# Die Karte fliegt erst vom Platz des Spielers auf den Tisch: Flug zu Ende spielen
	for tween in get_tree().get_processed_tweens():
		tween.custom_step(1.0)
	var frame: Vector3 = _game._glow_frame.global_position
	var winner_root: Node3D = _game._table_cards.get_child(_game._table_winner)
	var under := winner_root.global_position
	_check(Vector2(frame.x, frame.z).distance_to(Vector2(under.x, under.z)) < 0.01 and frame.y < under.y,
			"Leuchtrahmen liegt nicht unter der gewinnenden Karte")
	for button: Control in _game._card_box.get_children():
		_check(not button.get_node("Glow").visible, "Hand leuchtet, obwohl schon gespielt")
	# Tooltip auf dem Tisch: Maus über der Karte des Piraten
	var camera: Camera3D = _game._camera
	var spot := camera.unproject_position(winner_root.global_position)
	var tip: String = _game._hovered_hint(spot)
	_check(tip.begins_with("Pirat") and tip.contains(CardDeck.card_hint(_s(CardDeck.PIRATE))) and tip.contains("Gewinnt den Stich gerade"),
			"Tooltip auf dem Tisch: %s" % tip)
	_check(_game._hovered_hint(Vector2(2, 2)) == "", "Tooltip ohne Karte unter der Maus")
	# Tooltip in der Hand: Maus über der ersten Handkarte
	var hand_button: Control = _game._card_box.get_child(0)
	var hand_card: Dictionary = _game._my_hand[0]
	var hand_tip: String = _game._hovered_hint(hand_button.get_global_rect().get_center())
	_check(hand_tip == "%s: %s" % [CardDeck.card_name(hand_card), CardDeck.card_hint(hand_card)], "Tooltip in der Hand: %s" % hand_tip)
	_game._update_tooltip()
	_check(_game._tooltip != null, "Tooltip-Fenster fehlt")
	# Papagei auf dem Tisch sagt, als was er zählt
	_game._play_card(2, _n("green", 4))
	await get_tree().process_frame
	_game._table_entries = _trick([_n("green", 3), _s(CardDeck.PARROT)])
	_check(_game._table_hint(1).contains("Zählt hier als Grün 3"), "Papagei-Tooltip: %s" % _game._table_hint(1))
	_game.force_finish()
