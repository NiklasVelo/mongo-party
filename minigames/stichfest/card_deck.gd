extends RefCounted
## Kartendeck und Regeln für Stichfest (Stiche ansagen, Bedienpflicht, Sonderkarten).
## Erste Fassung von Nico (GitHub: nicolasbecker2605-lab); Aufbau, Meuterei und Papagei stammen von ihm.
## Farben, Zahlen, die übrigen Sonderkarten und die Boni sind für Mongo Party eigens entworfen.
##
## Eine Karte ist ein Dictionary { "id", "type", "color", "value" }. Ein Stich ist ein Array von
## { "id": Spieler-ID, "card": Karte, "effective": Karte nach dem Papagei }.
## Alles hier ist statisch und ohne Autoloads (der Test ruft es direkt auf).

const COLORS: Array[String] = ["crab", "anchor", "palm", "shell", "gold"]
## Gold sticht jede andere Farbe (nur bei „Drehwind“ wechselt der Trumpf, darum überall ein Argument).
const TRUMP := "gold"
## Höchste Zahl je Farbe: Gold ist kürzer, also seltener.
const MAX_VALUES := { "crab": 12, "anchor": 12, "palm": 12, "shell": 12, "gold": 10 }
## Jede 7 im Stich bringt dem Gewinner einen Bonus.
const LUCKY_VALUE := 7

const NUMBER := "number"
## Raketen-Mongo: schlägt jede Zahl; liegen mehrere, gewinnt der zuletzt gespielte.
const ROCKET := "rocket"
## Kaiju: frisst die stärkste Karte des Stichs, die zweitstärkste gewinnt.
const KAIJU := "kaiju"
## Kanone: versenkt die Karte direkt davor; die zählt und wirkt nicht mehr.
const CANNON := "cannon"
## Heiße Kartoffel: schwächste Karte; wer den Stich gewinnt, verbrennt sich.
const POTATO := "potato"
## Meuterei: dreht die Rangfolge des ganzen Stichs um. Gewinnt selbst nie.
const MUTINY := "mutiny"
## Papagei: wiederholt die Karte davor (als erste Karte: Heiße Kartoffel).
const PARROT := "parrot"

## Wie oft jede Sonderkarte im Deck liegt (zusammen mit 58 Zahlen 76 Karten).
const COUNTS := { ROCKET: 4, KAIJU: 2, CANNON: 3, POTATO: 5, MUTINY: 2, PARROT: 2 }
## Boni für den Gewinner des Stichs: je 7, je überholtem Raketen-Mongo, mit Kaiju im Stich, mit Kartoffel im Stich.
const BONUS_LUCKY := 10
const BONUS_ROCKET := 20
const BONUS_KAIJU := 20
const BONUS_POTATO := -10

## Gewinnwahrscheinlichkeit einer Karte unter rechnenden Bots (tools/stichfest_messung.gd) bei 2, 4, 8 und 12
## Spielern: Zahl niedrig (1–4), mittel (5–8), hoch (ab 9), Trumpf ebenso und Sonderkarten. Nur für Bots.
const CHANCE_PLAYERS: Array[int] = [2, 4, 8, 12]
const CHANCES := {
	"low": [0.32, 0.13, 0.06, 0.04], "mid": [0.49, 0.18, 0.06, 0.03], "high": [0.69, 0.29, 0.08, 0.04],
	"trump_low": [0.63, 0.5, 0.19, 0.11], "trump_mid": [0.71, 0.6, 0.33, 0.17], "trump_high": [0.73, 0.67, 0.46, 0.27],
	ROCKET: [0.62, 0.68, 0.6, 0.5], KAIJU: [0.98, 0.04, 0.0, 0.0], CANNON: [0.88, 0.05, 0.0, 0.0],
	POTATO: [0.02, 0.12, 0.15, 0.16], MUTINY: [0.0, 0.0, 0.0, 0.0], PARROT: [0.2, 0.11, 0.07, 0.05],
}


static func create_deck() -> Array[Dictionary]:
	var deck: Array[Dictionary] = []
	for color in COLORS:
		for value in range(1, int(MAX_VALUES[color]) + 1):
			deck.append(_card(NUMBER, color, value, value))
	for type: String in COUNTS:
		for i in int(COUNTS[type]):
			deck.append(_card(type, "", 0, i))
	return deck


static func shuffle(deck: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := deck[i]
		deck[i] = deck[j]
		deck[j] = swap


## Bedienpflicht: Wer die ausgespielte Farbe hat, muss sie (oder eine Sonderkarte) spielen.
static func can_play(card: Dictionary, hand: Array[Dictionary], led_color: String) -> bool:
	if led_color == "" or is_special(card):
		return true
	for other in hand:
		if is_number(other) and other["color"] == led_color:
			return card.get("color", "") == led_color
	return true


static func is_number(card: Dictionary) -> bool:
	return card.get("type", "") == NUMBER


static func is_special(card: Dictionary) -> bool:
	return not is_number(card)


## Der Papagei wird zur Karte davor; alle anderen Karten bleiben, wie sie sind.
static func effective_card(card: Dictionary, previous: Dictionary = {}) -> Dictionary:
	var result := card.duplicate(true)
	if result.get("type", "") != PARROT:
		return result
	if previous.is_empty():
		result["type"] = POTATO
	else:
		result = previous.duplicate(true)
		result["id"] = card["id"]
	return result


## Farbe des Stichs: die erste Zahlenkarte (auch durch den Papagei, auch versenkt). "" = noch keine.
static func led_color(trick: Array[Dictionary]) -> String:
	for entry in trick:
		var effective: Dictionary = entry["effective"]
		if is_number(effective):
			return effective["color"]
	return ""


## Wertet einen (auch halb gespielten) Stich aus:
## { "winner": Spieler-ID, "index": Platz der Gewinnerkarte im Stich, "bonus": int,
##   "eaten": Platz der vom Kaiju gefressenen Karte oder -1, "sunk": Plätze der versenkten Karten }.
## Es gibt immer einen Gewinner (bei Gleichstand die zuerst gespielte Karte, nur bei Raketen-Mongos die
## letzte). "bonus": Punkte für den Gewinner (auch negativ), die nur bei getroffener Ansage zählen.
static func evaluate(trick: Array[Dictionary], trump := TRUMP) -> Dictionary:
	var result := { "winner": -1, "index": -1, "bonus": 0, "eaten": -1, "sunk": [] }
	if trick.is_empty():
		return result
	# Jede Kanone hat schon gefeuert, wenn sie selbst versenkt wird
	for i in range(1, trick.size()):
		if trick[i]["effective"].get("type", "") == CANNON:
			result["sunk"].append(i - 1)
	var led := led_color(trick)
	var mutiny := _has_type(trick, MUTINY, result["sunk"])
	var ranks: Array[float] = []
	for i in trick.size():
		ranks.append(-2.0 if result["sunk"].has(i) else _rank(trick[i]["effective"], i, led, trump, mutiny))
	var best := _best_index(ranks)
	if _has_type(trick, KAIJU, result["sunk"]) and trick.size() > 1:
		result["eaten"] = best
		best = _best_index(ranks, best)
	result["index"] = best
	result["winner"] = int(trick[best]["id"])
	result["bonus"] = _bonus(trick, best, result["sunk"])
	return result


## Nur Anzeige: Index der Karte, die den (auch halb gespielten) Stich gerade gewinnt, -1 = leerer Stich.
## Nutzt evaluate(), damit Anzeige und Wertung nie auseinanderlaufen.
static func winning_index(trick: Array[Dictionary], trump := TRUMP) -> int:
	return evaluate(trick, trump)["index"]


## Nur Anzeige und Bots: Gewänne der Spieler mit dieser Karte den Stich, wenn er sie jetzt legt (nach dem
## aktuellen Stand, also ohne die Karten der Späteren)? Baut den Stich wie der Server (Papagei)
## und wertet ihn mit evaluate(). Vor der ersten Karte gibt es noch nichts zu schlagen: false.
static func would_win(trick: Array[Dictionary], card: Dictionary, player_id: int, trump := TRUMP) -> bool:
	if trick.is_empty():
		return false
	var test: Array[Dictionary] = trick.duplicate()
	test.append({ "id": player_id, "card": card, "effective": effective_card(card, trick[-1]["effective"]) })
	return winning_index(test, trump) == test.size() - 1


## Bonuspunkte des Stichs für den Gewinner. Versenkte Karten zählen nicht, die Heiße Kartoffel nur einmal.
static func _bonus(trick: Array[Dictionary], winner: int, sunk: Array) -> int:
	var bonus := 0
	for i in trick.size():
		var card: Dictionary = trick[i]["card"]
		var type: String = trick[i]["effective"].get("type", "")
		if sunk.has(i):
			continue
		if is_number(card) and card["value"] == LUCKY_VALUE:
			bonus += BONUS_LUCKY
		if type == ROCKET and i != winner and trick[winner]["effective"].get("type", "") == ROCKET:
			bonus += BONUS_ROCKET
	if _has_type(trick, KAIJU, sunk):
		bonus += BONUS_KAIJU
	if _has_type(trick, POTATO, sunk):
		bonus += BONUS_POTATO
	return bonus


## Punkte eines Durchgangs. Null angesagt: getroffen +10 je ausgeteilter Karte, verfehlt −10 je Karte.
## Sonst: Ansage getroffen 10 + 5 je Stich plus Bonus, daneben −5 je Stich Abweichung (kein Bonus).
static func calculate_score(bid: int, tricks: int, round_cards: int, bonus := 0) -> int:
	if bid == 0:
		return 10 * round_cards if tricks == 0 else -10 * round_cards
	if tricks != bid:
		return -5 * absi(tricks - bid)
	return 10 + 5 * tricks + bonus


static func card_name(card: Dictionary) -> String:
	match card.get("type", ""):
		NUMBER:
			return "%s %d" % [color_name(card["color"]), card["value"]]
		ROCKET:
			return "Raketen-Mongo" # loc
		KAIJU:
			return "Kaiju" # loc
		CANNON:
			return "Kanone" # loc
		POTATO:
			return "Heiße Kartoffel" # loc
		MUTINY:
			return "Meuterei" # loc
		PARROT:
			return "Papagei" # loc
	return "Karte" # loc


## card_name als Servernachricht
static func card_message(card: Dictionary) -> Dictionary:
	if card.get("type", "") == NUMBER:
		return Loc.msg("%s %d", [Loc.msg(color_name(card["color"])), card["value"]])
	return Loc.msg(card_name(card))


## Kurze Regel zur Karte (Tooltip).
static func card_hint(card: Dictionary, trump := TRUMP) -> String:
	match card.get("type", ""):
		NUMBER:
			if card["value"] == LUCKY_VALUE:
				return "Trumpf sticht jede andere Farbe. Jede 7 im Stich bringt dem Gewinner +10." if card["color"] == trump \
						else "Höchste Karte der ausgespielten Farbe gewinnt. Jede 7 im Stich bringt dem Gewinner +10." # loc
			return "Trumpf sticht jede andere Farbe." if card["color"] == trump else "Höchste Karte der ausgespielten Farbe gewinnt." # loc
		ROCKET:
			return "Schlägt jede Zahl. Liegen mehrere im Stich, gewinnt der letzte: +20 je überholtem Raketen-Mongo." # loc
		KAIJU:
			return "Frisst die stärkste Karte im Stich: Die zweitstärkste gewinnt und bekommt +20." # loc
		CANNON:
			return "Versenkt die Karte direkt davor: Sie zählt und wirkt nicht mehr." # loc
		POTATO:
			return "Schwächste Karte. Wer den Stich gewinnt, verbrennt sich: −10." # loc
		MUTINY:
			return "Dreht den Stich um: Die schwächste Karte gewinnt. Die Meuterei selbst gewinnt nie." # loc
		PARROT:
			return "Wird zu einer Kopie der Karte davor. Als erste Karte: Heiße Kartoffel." # loc
	return ""


static func card_color(card: Dictionary) -> Color:
	match card.get("color", ""):
		"crab":
			return Color(0.80, 0.22, 0.16)
		"anchor":
			return Color(0.13, 0.36, 0.66)
		"palm":
			return Color(0.12, 0.52, 0.28)
		"shell":
			return Color(0.56, 0.27, 0.64)
		"gold":
			return Color(0.78, 0.53, 0.06)
	match card.get("type", ""):
		ROCKET:
			return Color(0.92, 0.42, 0.10)
		KAIJU:
			return Color(0.16, 0.42, 0.36)
		CANNON:
			return Color(0.25, 0.28, 0.35)
		POTATO:
			return Color(0.50, 0.33, 0.18)
		MUTINY:
			return Color(0.42, 0.10, 0.14)
		PARROT:
			return Color(0.10, 0.55, 0.60)
	return Color(0.82, 0.69, 0.48)


static func color_name(color: String) -> String:
	match color:
		"crab":
			return "Krabbe" # loc
		"anchor":
			return "Anker" # loc
		"palm":
			return "Palme" # loc
		"shell":
			return "Muschel" # loc
		"gold":
			return "Gold" # loc
	return ""


## Wie stark eine Karte ungefähr ist (Reihenfolge für Bots und die automatische Karte bei Zeitablauf).
static func strength(card: Dictionary, trump := TRUMP) -> float:
	match card.get("type", ""):
		NUMBER:
			return float(card["value"]) + (20.0 if card["color"] == trump else 0.0)
		ROCKET:
			return 100.0
		PARROT:
			return 5.0
		KAIJU, CANNON, MUTINY:
			return 0.5 # gewinnen selbst fast nie
	return 0.0


## Wie wahrscheinlich diese Karte bei so vielen Spielern einen Stich macht (CHANCES, dazwischen gemittelt).
static func win_chance(card: Dictionary, players: int, trump := TRUMP) -> float:
	var values: Array = CHANCES.get(chance_key(card, trump), [0.0, 0.0, 0.0, 0.0])
	for i in range(1, CHANCE_PLAYERS.size()):
		if players <= CHANCE_PLAYERS[i]:
			var share := inverse_lerp(CHANCE_PLAYERS[i - 1], CHANCE_PLAYERS[i], maxi(players, CHANCE_PLAYERS[i - 1]))
			return lerpf(values[i - 1], values[i], share)
	return values[-1]


## Zeile einer Karte in CHANCES.
static func chance_key(card: Dictionary, trump := TRUMP) -> String:
	if not is_number(card):
		return card.get("type", "")
	var size := "low" if card["value"] <= 4 else ("mid" if card["value"] <= 8 else "high")
	return "trump_" + size if card["color"] == trump else size


static func _card(type: String, color: String, value: int, index: int) -> Dictionary:
	var id := "%s_%s_%d" % [type, color, index] if color != "" else "%s_%d" % [type, index]
	return { "id": id, "type": type, "color": color, "value": value }


## Rang einer Karte im Stich (höher gewinnt). Kartoffel 0, Zahlen 1–3,12, Raketen-Mongo 5 (der spätere etwas
## mehr). Bei Meuterei kehrt sich das um. Kaiju, Kanone und Meuterei gewinnen nur, wenn sonst nichts übrig ist.
static func _rank(card: Dictionary, place: int, led: String, trump: String, mutiny: bool) -> float:
	var rank := 0.0
	match card.get("type", ""):
		KAIJU, CANNON, MUTINY:
			return -1.0
		ROCKET:
			rank = 5.0 + place / 100.0
		NUMBER:
			var category := 1.0
			if card["color"] == trump:
				category = 3.0
			elif card["color"] == led:
				category = 2.0
			rank = category + float(card["value"]) / 100.0
	return 7.0 - rank if mutiny else rank


## Platz des höchsten Rangs (bei Gleichstand der erste), ohne den Platz skip.
static func _best_index(ranks: Array[float], skip := -1) -> int:
	var best := -1
	for i in ranks.size():
		if i != skip and (best < 0 or ranks[i] > ranks[best]):
			best = i
	return best


## Liegt eine Karte dieser Art im Stich, die nicht versenkt ist?
static func _has_type(trick: Array[Dictionary], type: String, sunk: Array) -> bool:
	for i in trick.size():
		if trick[i]["effective"].get("type", "") == type and not sunk.has(i):
			return true
	return false
