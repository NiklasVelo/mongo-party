extends Node
## Misst Stichfest mit rechnenden Bots, ohne Szene und Netz (kein Test, nur Zahlen zum Balancieren):
##   godot --headless --path . res://tools/stichfest_messung.tscn -- --partien 400
## Je Spielerzahl: wie oft jede Kartenart ihren Stich macht (CardDeck.CHANCES), wie oft die Ansage stimmt, und
## wie viel besser oder schlechter als der Schnitt man eine Partie abschließt, wenn man die Karte hatte.

const CardDeck := preload("res://minigames/stichfest/card_deck.gd")
const GameScript := preload("res://minigames/stichfest/stichfest.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Info: MinigameInfo = preload("res://minigames/stichfest/info.tres")


func _ready() -> void:
	var games := CmdLine.get_value("partien", "400").to_int()
	for count: int in [2, 3, 4, 6, 8, 12]:
		_measure(count, games, "")
	for mutation in Info.mutations:
		for count: int in [4, 8, 12]:
			_measure(count, games, mutation.id)
	get_tree().quit()


func _measure(count: int, games: int, mutation: String) -> void:
	var rng := RandomNumberGenerator.new()
	var played := {}
	var won := {}
	var edge := {}
	var held := {}
	var hits := 0
	var bids := 0
	var bid_sum := 0
	var tricks_total := 0
	var bonus_sum := 0
	var spread := 0.0
	for game in games:
		rng.seed = 1000 * count + game
		var plan := GameScript.make_plan(rng, count, mutation)
		var scores: Array[float] = []
		scores.resize(count)
		scores.fill(0.0)
		var had: Array = range(count).map(func(_i: int) -> Dictionary: return {})
		for number in plan.size():
			var cards := plan[number]
			var trump := GameScript.round_trump(number + 1, mutation)
			var deck := CardDeck.create_deck()
			CardDeck.shuffle(deck, rng)
			var hands: Array = []
			var bid: Array[int] = []
			var tricks: Array[int] = []
			var bonus: Array[int] = []
			for i in count:
				hands.append(deck.slice(i * cards, (i + 1) * cards))
				bid.append(GameScript.choose_bid(hands[i], cards, count, trump))
				tricks.append(0)
				bonus.append(0)
				for card: Dictionary in hands[i]:
					had[i][CardDeck.chance_key(card, trump)] = true
			if mutation == "langfinger":
				var stolen: Array = hands.map(func(hand: Array) -> Dictionary: return hand.pop_at(rng.randi_range(0, hand.size() - 1)))
				for i in count:
					hands[(i + 1) % count].append(stolen[i])
			var starter := number % count
			for t in cards:
				var trick: Array[Dictionary] = []
				for k in count:
					var id := (starter + k) % count
					var card := GameScript.choose_card(hands[id], trick, tricks[id], bid[id], trump)
					hands[id].erase(card)
					trick.append({ "id": id, "card": card, "effective": CardDeck.effective_card(card, {} if trick.is_empty() else trick[-1]["effective"]) })
				var result := CardDeck.evaluate(trick, trump)
				starter = result["winner"]
				tricks[starter] += 1
				bonus[starter] += result["bonus"]
				for i in count:
					var key := CardDeck.chance_key(trick[i]["card"], trump)
					played[key] = int(played.get(key, 0)) + 1
					won[key] = int(won.get(key, 0)) + int(i == result["index"])
			for i in count:
				scores[i] += CardDeck.calculate_score(bid[i], tricks[i], cards, bonus[i])
				hits += int(bid[i] == tricks[i])
				bids += 1
				bid_sum += bid[i]
				if bid[i] > 0 and bid[i] == tricks[i]:
					bonus_sum += bonus[i]
			tricks_total += cards
		var mean: float = scores.reduce(func(a: float, b: float) -> float: return a + b) / count
		spread += scores.max() - scores.min()
		for i in count:
			for key: String in had[i]:
				edge[key] = float(edge.get(key, 0.0)) + scores[i] - mean
				held[key] = int(held.get(key, 0)) + 1
	print("%d Spieler %s: Ansage trifft %d %%, angesagt %.2f je Stich, Bonus je Partie und Spieler %.1f, Abstand Erster–Letzter %d" % [
			count, mutation, 100 * hits / bids, float(bid_sum) / tricks_total, float(bonus_sum) / games / count, spread / games])
	var parts: Array[String] = []
	for key: String in CardDeck.CHANCES:
		parts.append("%s %.2f (%+.1f)" % [key, float(won.get(key, 0)) / maxi(1, played.get(key, 0)), float(edge.get(key, 0.0)) / maxi(1, held.get(key, 0))])
	print("  Gewinnt den Stich (Vorteil in Punkten): ", ", ".join(parts))
