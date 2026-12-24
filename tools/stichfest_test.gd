extends Node
## Test von Stichfest ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/stichfest_test.tscn
## Prüft Deck und Regeln (Bedienpflicht, Trumpf, Sonderkarten, Boni, Punkte), die Pläne (3 bis 7 Durchgänge,
## 2 bis 12 Spieler, gleiche Saat = gleicher Plan, Mutationen), ganze Abläufe im Host-Modus mit Wertung durch den
## Server, ungültige Eingaben, geheime Ansagen, Abgänge, Zeitablauf und ob die Anzeige mit 12 Spielern bzw. zehn
## Handkarten ins Bild passt.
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
	_test_special_cards()
	_test_times()
	_test_scores()
	_test_plans()
	_test_mutation_plans()
	_test_bots()
	_test_glow_logic()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9 # das Zeitlimit des Frameworks greift hier nicht
	await _test_full_game()
	await _test_invalid_input()
	await _test_leaving()
	await _test_timeouts()
	await _test_time_limit()
	await _test_mutations()
	await _test_layout()
	await _test_big_hand()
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
	_check(deck.size() == 4 * 12 + 10 + 18, "Deck hat %d Karten" % deck.size())
	var counts := {}
	for card in deck:
		counts[card["type"]] = int(counts.get(card["type"], 0)) + 1
	var want := { "number": 58, "rocket": 4, "kaiju": 2, "cannon": 3, "potato": 5, "mutiny": 2, "parrot": 2 }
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
	var hand: Array[Dictionary] = [_n("crab", 3), _n("palm", 9), _s(CardDeck.ROCKET)]
	_check(CardDeck.can_play(_n("crab", 3), hand, "crab"), "bedienen geht nicht")
	_check(not CardDeck.can_play(_n("palm", 9), hand, "crab"), "Bedienpflicht fehlt")
	_check(CardDeck.can_play(_s(CardDeck.ROCKET), hand, "crab"), "Sonderkarte trotz Farbe verboten")
	_check(CardDeck.can_play(_n("palm", 9), hand, "shell"), "ohne Farbe darf man nicht abwerfen")
	_check(CardDeck.can_play(_n("palm", 9), hand, ""), "Anspielen verboten")
	# Farbe und Trumpf, auch ein anderer Trumpf als Gold
	_check(_winner([_n("crab", 5), _n("crab", 12), _n("palm", 11)]) == 2, "höchste der Farbe gewinnt nicht")
	_check(_winner([_n("crab", 5), _n("gold", 1), _n("crab", 12)]) == 2, "Trumpf sticht nicht")
	var wind := _trick([_n("gold", 9), _n("shell", 1), _n("gold", 10)])
	_check(CardDeck.evaluate(wind)["winner"] == 3 and CardDeck.evaluate(wind, "shell")["winner"] == 2, "anderer Trumpf sticht nicht")
	_check(CardDeck.led_color(_trick([_s(CardDeck.POTATO), _n("palm", 4), _n("crab", 9)])) == "palm", "Farbe nach Kartoffel falsch")
	# Meuterei: das Schwächste gewinnt, die Meuterei selbst nie
	_check(_winner([_n("crab", 5), _n("crab", 12), _s(CardDeck.MUTINY)]) == 1, "Meuterei: kleine Zahl gewinnt nicht")
	_check(_winner([_n("crab", 5), _n("palm", 2), _n("gold", 1), _s(CardDeck.MUTINY)]) == 2, "Meuterei: Abwurf schlägt Farbe und Trumpf nicht")
	_check(_winner([_n("crab", 5), _s(CardDeck.ROCKET), _s(CardDeck.MUTINY), _s(CardDeck.POTATO)]) == 4, "Meuterei: Kartoffel gewinnt nicht")
	_check(_winner([_s(CardDeck.ROCKET), _n("gold", 10), _s(CardDeck.MUTINY)]) == 2, "Meuterei: Raketen-Mongo gewinnt")
	_check(_winner([_s(CardDeck.MUTINY, 0), _s(CardDeck.MUTINY, 1)]) == 1, "nur Meutereien: kein Gewinner")
	# Papagei
	var copied := _trick([_n("crab", 5), _n("gold", 1), _s(CardDeck.ROCKET), _s(CardDeck.PARROT)])
	_check(CardDeck.evaluate(copied)["winner"] == 4, "Papagei als Raketen-Mongo gewinnt nicht (der letzte)")
	_check(copied[3]["effective"]["type"] == CardDeck.ROCKET and copied[3]["effective"]["id"] == "parrot_0", "Papagei übernimmt die Karte nicht")
	_check(_trick([_s(CardDeck.PARROT)])[0]["effective"]["type"] == CardDeck.POTATO, "Papagei als erste Karte keine Kartoffel")
	_check(_winner([_n("palm", 3), _n("palm", 11), _s(CardDeck.PARROT)]) == 2, "Papagei auf Zahl schlägt Original")


func _bonus(cards: Array) -> int:
	return CardDeck.evaluate(_trick(cards))["bonus"]


func _test_special_cards() -> void:
	var rocket := _s(CardDeck.ROCKET)
	var kaiju := _s(CardDeck.KAIJU)
	var cannon := _s(CardDeck.CANNON)
	var potato := _s(CardDeck.POTATO)
	# Raketen-Mongo: schlägt jede Zahl, der letzte gewinnt, +20 je überholtem
	_check(_winner([_n("gold", 10), rocket, _n("gold", 9)]) == 2, "Raketen-Mongo schlägt Zahlen nicht")
	_check(_winner([rocket, _n("gold", 10), _s(CardDeck.ROCKET, 1)]) == 3, "letzter Raketen-Mongo gewinnt nicht")
	_check(_bonus([rocket, _n("gold", 10)]) == 0 and _bonus([rocket, _s(CardDeck.ROCKET, 1), _s(CardDeck.ROCKET, 2)]) == 40, "Bonus Raketen-Mongo")
	# Kaiju: frisst die stärkste Karte, die zweitstärkste gewinnt und bekommt +20
	var eaten := CardDeck.evaluate(_trick([_n("crab", 5), rocket, kaiju, _n("crab", 9)]))
	_check(eaten["winner"] == 4 and eaten["eaten"] == 1 and eaten["bonus"] == 20, "Kaiju: %s" % eaten)
	_check(_winner([kaiju, _n("crab", 5), _n("crab", 9)]) == 2, "Kaiju als erste Karte wirkt nicht")
	_check(_winner([_n("crab", 5), kaiju]) == 2, "Kaiju zu zweit: frisst die einzige andere Karte und gewinnt")
	_check(_winner([kaiju]) == 1, "Kaiju allein")
	_check(_winner([_n("crab", 5), _n("crab", 9), _n("crab", 2), kaiju, _s(CardDeck.MUTINY)]) == 1, "Kaiju bei Meuterei")
	_check(_winner([_n("crab", 5), _n("crab", 9), _n("crab", 2), kaiju, _s(CardDeck.PARROT)]) == 1, "zwei Kaijus fressen mehr als eine Karte")
	# Kanone: versenkt die Karte direkt davor samt Wirkung und Bonus
	var sunk := CardDeck.evaluate(_trick([_n("crab", 5), rocket, cannon, _n("crab", 2)]))
	_check(sunk["winner"] == 1 and sunk["sunk"] == [1], "Kanone: %s" % sunk)
	_check(_winner([cannon, _n("crab", 5), _n("crab", 9)]) == 3, "Kanone als erste Karte wirkt")
	_check(_winner([_n("crab", 5), _n("crab", 9), _s(CardDeck.MUTINY), cannon]) == 2, "versenkte Meuterei wirkt")
	_check(_winner([_n("crab", 5), _n("crab", 9), kaiju, cannon]) == 2, "versenkter Kaiju frisst")
	_check(_bonus([_n("crab", 9), _n("crab", 7), cannon]) == 0 and _bonus([_n("crab", 9), potato, cannon]) == 0, "versenkte Karte gibt Bonus")
	_check(_winner([_n("crab", 5), _n("palm", 7), cannon, _s(CardDeck.CANNON, 1)]) == 1, "versenkte Kanone hat nicht gefeuert")
	_check(CardDeck.led_color(_trick([_n("crab", 5), cannon, _n("palm", 7)])) == "crab", "versenkte Farbe gilt nicht mehr")
	# Heiße Kartoffel: verliert, brennt dem Gewinner −10 auf, nur einmal
	_check(_winner([potato, _n("palm", 1)]) == 2, "Kartoffel gewinnt")
	_check(_winner([potato, _s(CardDeck.POTATO, 1), _s(CardDeck.POTATO, 2)]) == 1, "lauter Kartoffeln: Anspieler gewinnt nicht")
	_check(_bonus([potato, _n("palm", 1)]) == -10 and _bonus([potato, _s(CardDeck.POTATO, 1), _n("palm", 1)]) == -10, "Kartoffel brennt nicht (nur einmal)")
	# Jede 7 bringt +10, nicht die Kopie des Papageis
	_check(_bonus([_n("palm", 7), _n("gold", 7), _n("crab", 12)]) == 20, "7er addieren sich nicht")
	_check(_bonus([_n("palm", 7), _s(CardDeck.PARROT)]) == 10, "Papagei verdoppelt den 7er-Bonus")
	_check(_bonus([_n("palm", 12), _n("gold", 10)]) == 0, "Bonus ohne 7")
	for card in [rocket, kaiju, cannon, potato, _s(CardDeck.MUTINY), _s(CardDeck.PARROT)]:
		_check(CardDeck.can_play(card, [_n("palm", 1), card] as Array[Dictionary], "palm"), "Sonderkarte nicht spielbar")
	# Jeder volle Stich hat genau einen Gewinner, der auch im Stich liegt
	for card in CardDeck.create_deck():
		var result := CardDeck.evaluate(_trick([card, kaiju, cannon]))
		_check(result["winner"] in [1, 2, 3] and result["index"] == result["winner"] - 1, "kein Gewinner: %s" % card)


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


## 3 bis 7 Durchgänge, für jede Spielerzahl passend ins Deck und in die Zeit.
func _test_plans() -> void:
	var deck_size := CardDeck.create_deck().size()
	var seen := {}
	var rng := RandomNumberGenerator.new()
	for seed_value in 900:
		rng.seed = seed_value
		var rounds := GameScript.roll_rounds(rng)
		seen[rounds] = int(seen.get(rounds, 0)) + 1
	var kinds := seen.keys()
	kinds.sort()
	_check(kinds == [3, 4, 5, 6, 7], "Zahl der Durchgänge: %s" % seen)
	_check(seen[5] > seen[4] and seen[5] > seen[6] and seen[4] > seen[3] and seen[6] > seen[7], "5 Durchgänge nicht am häufigsten: %s" % seen)
	for count in range(2, 13):
		for rounds in range(3, 8):
			var plan := GameScript.round_plan(count, rounds)
			_check(plan.size() == rounds, "%d Spieler: %d statt %d Durchgänge" % [count, plan.size(), rounds])
			_check_plan(plan, count, deck_size, "%d Durchgänge" % rounds)
			for i in range(1, plan.size()):
				_check(plan[i] >= plan[i - 1], "%d Spieler: Hand schrumpft %s" % [count, plan])
			_check(plan[-1] > plan[0], "%d Spieler: Hand wächst nicht %s" % [count, plan])
	# Fünf Durchgänge zu viert dauern mit Menschen grob fünf Minuten
	var usual := GameScript.plan_time(GameScript.round_plan(4, 5), 4, 3.5)
	_check(usual > 240.0 and usual < 360.0, "5 Durchgänge zu viert: %d s" % usual)
	# Gleiche Saat = gleicher Plan, andere Saat meistens ein anderer
	var plans := {}
	for seed_value in 40:
		rng.seed = seed_value
		var a := GameScript.make_plan(rng, 5)
		rng.seed = seed_value
		_check(a == GameScript.make_plan(rng, 5), "Plan hängt nicht nur von der Saat ab")
		plans[str(a)] = true
	_check(plans.size() == 5, "aus 40 Saaten nur %d Pläne" % plans.size())


func _check_plan(plan: Array[int], count: int, deck_size: int, what: String) -> void:
	for cards in plan:
		_check(cards >= 1 and cards <= GameScript.MAX_HAND and cards * count <= deck_size, "%s, %d Spieler: %d Karten passen nicht" % [what, count, cards])
	_check(GameScript.plan_time(plan, count) <= GameScript.PLAN_TIME and GameScript.plan_time(plan, count, 5.0) < 900.0,
			"%s, %d Spieler: dauert zu lange %s" % [what, count, plan])


## Jede Mutation hat eine eigene Reihe mit 3 bis 7 Durchgängen, die auch mit 12 Spielern passt.
func _test_mutation_plans() -> void:
	var rng := RandomNumberGenerator.new()
	var ids: Array = Info.mutations.map(func(mutation: MutationInfo) -> String: return mutation.id)
	_check(ids.size() == 5 and ids == GameScript.MUTATION_PLANS.keys(), "Mutationen und Reihen passen nicht zusammen: %s" % [ids])
	for mutation in Info.mutations:
		_check(Info.get_preview(mutation.id) != null, "kein Menübild für %s" % mutation.id)
		for count in range(2, 13):
			rng.seed = count
			var plan := GameScript.make_plan(rng, count, mutation.id)
			_check(plan.size() == GameScript.MUTATION_PLANS[mutation.id].size() and plan.size() >= 3 and plan.size() <= 7,
					"%s: %d Durchgänge" % [mutation.id, plan.size()])
			_check_plan(plan, count, CardDeck.create_deck().size(), mutation.id)
	_check(GameScript.round_plan(4, 5, "kartenberg") == ([10, 10, 10] as Array[int]), "Kartenberg zu viert nicht 10 Karten")
	var trumps := range(1, 5).map(func(number: int) -> String: return GameScript.round_trump(number, "drehwind"))
	_check(trumps == ["crab", "anchor", "palm", "shell"], "Drehwind: Trumpf %s" % [trumps])
	_check(GameScript.round_trump(3) == "gold", "Trumpf ohne Drehwind nicht Gold")


## Bots sagen passend an und spielen sinnvoll.
func _test_bots() -> void:
	_check(GameScript.choose_bid([_s(CardDeck.ROCKET), _s(CardDeck.ROCKET, 1), _n("gold", 10)], 3, 4) == 2, "starke Hand: falsche Ansage")
	_check(GameScript.choose_bid([_s(CardDeck.POTATO), _n("crab", 2), _s(CardDeck.CANNON)], 3, 4) == 0, "schwache Hand: falsche Ansage")
	_check(GameScript.choose_bid([_n("shell", 5), _n("shell", 6)], 2, 4, "shell") > GameScript.choose_bid([_n("shell", 5), _n("shell", 6)], 2, 4),
			"Ansage kennt den Trumpf nicht")
	var hand := [_n("crab", 2), _n("crab", 8), _n("crab", 12)]
	var trick := _trick([_n("crab", 6)])
	_check(GameScript.choose_card(hand, trick, 0, 1)["value"] == 8, "will den Stich: nicht die kleinste, die gewinnt")
	_check(GameScript.choose_card(hand, trick, 1, 1)["value"] == 2, "will keinen Stich: gewinnt trotzdem")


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
		# Gewinnende Tischkarte: genau die, die evaluate als Gewinner nennt 
		var expected_index := -1
		if not trick.is_empty():
			var current := CardDeck.evaluate(trick)
			expected_index = int(current["winner"]) - 1
		if CardDeck.winning_index(trick) != expected_index:
			mismatches += 1
		# Jede mögliche nächste Karte: leuchtet genau dann, wenn sie den Stich jetzt gewönne
		var me := played + 1
		for card: Dictionary in deck.slice(played, played + 6):
			cases += 1
			var full := _trick(deck.slice(0, played) + [card])
			var result := CardDeck.evaluate(full)
			var wins: bool = not trick.is_empty() and int(result["winner"]) == me
			if CardDeck.would_win(trick, card, me) != wins:
				mismatches += 1
			if wins:
				glowing += 1
	_check(mismatches == 0, "Leuchten weicht in %d Fällen von der Stichwertung ab" % mismatches)
	_check(glowing > cases / 10 and glowing < cases, "Leuchten zu selten/oft: %d von %d" % [glowing, cases])
	# Ein paar Fälle von Hand
	var rocket := _s(CardDeck.ROCKET)
	var lead := _trick([_n("crab", 11)])
	_check(CardDeck.winning_index(lead) == 0, "einzige Karte gewinnt nicht")
	_check(CardDeck.would_win(lead, rocket, 2), "Raketen-Mongo schlägt Krabbe 11 nicht (Leuchten)")
	_check(CardDeck.would_win(lead, _n("crab", 12), 2), "Krabbe 12 schlägt Krabbe 11 nicht (Leuchten)")
	_check(not CardDeck.would_win(lead, _n("crab", 3), 2), "Krabbe 3 leuchtet gegen Krabbe 11")
	_check(CardDeck.would_win(lead, _n("gold", 1), 2), "Trumpf leuchtet nicht")
	_check(not CardDeck.would_win(lead, _n("palm", 12), 2), "Abwurf leuchtet")
	_check(CardDeck.would_win(lead, _n("palm", 1), 2, "palm"), "anderer Trumpf leuchtet nicht")
	_check(not CardDeck.would_win(lead, _s(CardDeck.PARROT), 2), "Papagei als Kopie leuchtet (erste Karte gewinnt)")
	_check(not CardDeck.would_win(lead, _s(CardDeck.MUTINY), 2), "Meuterei selbst leuchtet")
	_check(not CardDeck.would_win([] as Array[Dictionary], rocket, 1), "Anspielen leuchtet")
	_check(CardDeck.winning_index(_trick([_n("crab", 12), _n("crab", 2), _s(CardDeck.MUTINY)])) == 1, "Meuterei: Krabbe 2 leuchtet nicht")


# --- Mit Szene -------------------------------------------------------------------------

func _start_game(ids: Array[int], viewers := 0, mutation := "") -> void:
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
	_game.mutation = mutation
	add_child(_game)
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


## Spielt für jeden Spieler die Karte, die auch ein Bot nähme (für den Host per Klick).
func _play_turn() -> void:
	var id: int = _game._current
	var card: Dictionary = _game.choose_card(_game._hands[id], _game._trick, _game._tricks.get(id, 0), _game._bids.get(id, 0), _game._trump)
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
	var plan: Array[int] = _game._plan.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.round_seed
	_check(plan == GameScript.make_plan(rng, 3) and _game._state["plan"] == plan and _game._state["rounds"] == plan.size(),
			"Plan nicht aus der Saat oder nicht im Zustand: %s" % [plan])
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
	_game._rpc_play_checked(current, "number_gold_99") # nicht auf der Hand
	_game._rpc_play_checked(current, other_card["id"]) # fremde Karte
	_check(_game._trick.is_empty(), "ungültige Karte angenommen")
	# Bedienpflicht auch auf dem Server
	_game._hands[current] = [_n("palm", 3), _n("crab", 4)] as Array[Dictionary]
	_game._hands[other] = [_n("palm", 5), _n("crab", 6)] as Array[Dictionary]
	_game._rpc_play_checked(current, "number_palm_3")
	_game._rpc_play_checked(other, "number_crab_6")
	_check(_game._trick.size() == 1, "Bedienpflicht auf dem Server nicht geprüft")
	_game._rpc_play_checked(other, "number_palm_5")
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
	# Namen aller Kartenarten passen in ihr Band, auch zweizeilig (Raketen-Mongo)
	for card: Dictionary in CardDeck.create_deck():
		var button: Button = _game._make_card_button(card)
		add_child(button)
		var text: Label = button.get_children().filter(func(node: Node) -> bool:
			return node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF)[0]
		await get_tree().process_frame
		_check(text.position.y + text.size.y <= 130.0, "Name ragt aus der Karte: %s bis %s" % [text.text, text.position.y + text.size.y])
		button.free()
	# Abrechnung mit zwölf Ergebnissen: Die Erklärung steht unter der Statuszeile und neben der Tafel
	for id in ids:
		_game._bids[id] = 0
		_game._tricks[id] = 0
	_game._phase = GameScript.Phase.PLAYING
	_game._help._show_note("Abgerechnet: Plus gibt es nur für eine genau getroffene Ansage.", 1.0)
	_game._finish_round()
	for i in 3:
		await get_tree().process_frame
	var note: Rect2 = _game._help._note_label.get_global_rect()
	_check(not note.intersects(board.get_global_rect()) and not note.intersects(_game._plate.get_global_rect()),
			"Erklärung %s liegt über Tafel oder Statuszeile %s" % [note, _game._plate.get_global_rect()])
	_game.force_finish()


## Lassen sich alle Zeit, werden die letzten Durchgänge kleiner oder fallen weg, statt dass das Framework abbricht.
func _test_time_limit() -> void:
	var ids: Array[int] = []
	ids.assign(range(1, 13))
	await _start_game(ids)
	_check(_game._fitting_cards(1) == _game._plan[0], "Durchgang ohne Zeitnot kleiner")
	_game._plan[1] = 3
	_game._elapsed = GameScript.TIME_LIMIT - 400.0
	_check(_game._fitting_cards(2) == 2, "Zeitnot: %d Karten" % _game._fitting_cards(2))
	_game._start_round(2)
	_check(_game._round_cards == 2 and _game._state["plan"][1] == 2 and _game._my_hand.size() == 2, "kleinerer Durchgang steht nicht im Zustand")
	_game._elapsed = GameScript.TIME_LIMIT - 100.0
	_game._phase = GameScript.Phase.ROUND_END
	_game._timer = 0.0
	_game._server_tick(0.0)
	_check(_game._phase == GameScript.Phase.DONE, "kein Schluss, obwohl kein Durchgang mehr passt")
	_check(GameScript.TIME_LIMIT + Minigame.WINNER_TIME <= Info.max_duration, "TIME_LIMIT passt nicht in max_duration")


## Jede Mutation einmal ganz durchspielen; Langfinger und Drehwind genauer.
func _test_mutations() -> void:
	var ids: Array[int] = [1, 2, 3]
	for mutation in Info.mutations:
		await _start_game(ids, 0, mutation.id)
		var frames := 0
		while _game._phase != GameScript.Phase.DONE and frames < 5000:
			_game._timer = 0.0
			_game._trick_pause = minf(_game._trick_pause, 0.001)
			_game._server_tick(0.01)
			frames += 1
		_game.finish_now()
		_check(not _ranking.is_empty() and _game._round == GameScript.MUTATION_PLANS[mutation.id].size(), "%s endet nicht richtig" % mutation.id)
	await _start_game(ids, 0, "langfinger")
	var before: Dictionary = _game._hands.duplicate(true)
	for id in ids:
		_game._bids[id] = 0
	_game._finish_bidding()
	for i in 3:
		var hand: Array = _game._hands[ids[(i + 1) % 3]]
		_check(hand.size() == before[ids[i]].size(), "Langfinger: Hand hat %d Karten" % hand.size())
		_check(before[ids[i]].has(hand[-1]), "Langfinger: Karte kommt nicht vom Vorgänger")
	_check(_game._new_card == _game._hands[ME][-1]["id"], "neue Karte nicht markiert")
	await _start_game(ids, 0, "drehwind")
	_check(_game._state["trump"] == "crab" and _game._status_text().contains("Krabbe"), "Drehwind: Trumpf nicht angezeigt: %s" % _game._status_text())
	_game._start_round(2)
	_check(_game._trump == "anchor" and _game._state["trump"] == "anchor", "Drehwind: Trumpf wechselt nicht")


## Zehn Handkarten und elf Ansage-Knöpfe passen auf 1280 Pixel, bei Ansage und Spiel, ohne sich zu überlappen.
func _test_big_hand() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids, 0, "kartenberg")
	_check(_game._my_hand.size() == 10 and _game._bid_box.get_child_count() == 11, "nicht zehn Karten auf der Hand")
	for step in 2:
		for i in 3:
			await get_tree().process_frame
		var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
		var last_end := -1.0
		for button: Control in _game._card_box.get_children():
			var rect := button.get_global_rect()
			_check(screen.encloses(rect) and rect.position.x > last_end and rect.size.x >= 96.0, "Handkarte %s" % rect)
			last_end = rect.end.x
		for button: Control in _game._bid_box.get_children():
			_check(step == 1 or screen.encloses(button.get_global_rect()), "Ansage-Knopf %s" % button.get_global_rect())
		_check(step == 1 or _game._bid_box.get_global_rect().end.y <= _game._card_box.get_global_rect().position.y, "Knöpfe liegen auf den Karten")
		_check(screen.encloses(_game._hint_label.get_global_rect()), "Hinweis ragt hinaus")
		if step == 0:
			for id in ids:
				_game._bids[id] = 1
			_game._finish_bidding()
	_game.force_finish()


## Anzeige im Spiel: Leuchten in Hand und Tisch, Tooltips, Frage bei der Ansage.
func _test_glow_display() -> void:
	get_window().size = Vector2i(1280, 720)
	var ids: Array[int] = [1, 2, 3]
	await _start_game(ids)
	_check(_game._hint_label.text.begins_with(GameScript.BID_QUESTION) and _game._hint_label.visible,
			"Frage bei der Ansage fehlt: %s" % _game._hint_label.text)
	_check(Loc.german(_game._last_result).contains("Durchgänge mit"), "Rundenstart nennt den Plan nicht")
	for id in ids:
		_game._bids[id] = 1
	_game._finish_bidding()
	# Feste Lage: Spieler 3 hat Krabbe 11 gelegt, Spieler 1 (ich) ist dran
	_game._hands[1] = [_n("crab", 3), _n("crab", 12), _s(CardDeck.ROCKET), _s(CardDeck.MUTINY), _n("gold", 2)] as Array[Dictionary]
	_game._hands[2] = [_n("palm", 4), _n("palm", 5)] as Array[Dictionary]
	_game._hands[3] = [_n("crab", 11), _n("shell", 1)] as Array[Dictionary]
	_game._send_hand(1)
	_game._starter = 3
	_game._trick.clear()
	_game._current = 3
	_game._play_card(3, _n("crab", 11))
	_check(_game._current == 1, "falscher Spieler dran: %d" % _game._current)
	await get_tree().process_frame
	# Hand: Krabbe 12 und Raketen-Mongo gewinnen; Krabbe 3 nicht, Meuterei nicht, Gold 2 nicht erlaubt (Bedienpflicht)
	var want := [false, true, true, false, false]
	var got := []
	for i in _game._card_box.get_child_count():
		got.append(_game._card_box.get_child(i).get_node("Glow").visible)
	_check(got == want, "leuchtende Handkarten %s statt %s" % [got, want])
	_check(_game._hint_label.text.contains("Leuchtende Karten"), "Hinweis aufs Leuchten fehlt")
	# Tisch: die einzige Karte gewinnt gerade und hat den Leuchtrahmen
	_check(_game._table_winner == 0 and _game._glow_frame.visible, "Leuchtrahmen auf dem Tisch fehlt")
	# Ich spiele den Raketen-Mongo: jetzt leuchtet er auf dem Tisch, meine Hand nicht mehr
	_game._rpc_play_checked(1, "rocket_0")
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
	# Tooltip auf dem Tisch: Maus über der Karte des Raketen-Mongos
	var camera: Camera3D = _game._camera
	var spot := camera.unproject_position(winner_root.global_position)
	var tip: String = _game._hovered_hint(spot)
	_check(tip.begins_with("Raketen-Mongo") and tip.contains(CardDeck.card_hint(_s(CardDeck.ROCKET))) and tip.contains("Gewinnt den Stich gerade"),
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
	_game._play_card(2, _n("palm", 4))
	await get_tree().process_frame
	_game._table_entries = _trick([_n("palm", 3), _s(CardDeck.PARROT)])
	_check(_game._table_hint(1).contains("Zählt hier als Palme 3"), "Papagei-Tooltip: %s" % _game._table_hint(1))
	_game.force_finish()
