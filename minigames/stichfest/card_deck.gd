extends RefCounted
## Kartendeck und Regeln für Stichfest (Stiche ansagen, Bedienpflicht, Sonderkarten).
## Ursprünglich von Nico (GitHub: nicolasbecker2605-lab) geschrieben; Aufbau und Meuterei,
## Papagei und Pulverfass stammen von ihm.
##
## Eine Karte ist ein Dictionary { "id", "type", "color", "value" }. Ein Stich ist ein Array von
## { "id": Spieler-ID, "card": Karte, "effective": Karte nach dem Papagei }.
## Alles hier ist statisch und ohne Autoloads (der Test ruft es direkt auf).

const COLORS: Array[String] = ["yellow", "purple", "green", "black"]
## Schwarz sticht jede andere Farbe.
const TRUMP := "black"
const MAX_VALUE := 13

const NUMBER := "number"
## Kapitän: schlägt jede Zahl; liegen mehrere, gewinnt der zuerst gespielte.
const CAPTAIN := "captain"
## Weiße Fahne: verliert immer (außer bei Meuterei).
const FLAG := "flag"
## Meuterei: dreht die Rangfolge des ganzen Stichs um. Gewinnt selbst nie.
const MUTINY := "mutiny"
## Papagei: wiederholt die Karte davor (als erste Karte: Weiße Fahne).
const PARROT := "parrot"
## Pulverfass: der Stich zählt doppelt, außer ein Kapitän liegt darin. Gewinnt selbst nie.
const POWDER_KEG := "powder_keg"

const COUNTS := { CAPTAIN: 4, FLAG: 4, MUTINY: 2, PARROT: 2, POWDER_KEG: 2 }


static func create_deck() -> Array[Dictionary]:
	var deck: Array[Dictionary] = []
	for color in COLORS:
		for value in range(1, MAX_VALUE + 1):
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
		result["type"] = FLAG
		result["color"] = ""
		result["value"] = 0
	else:
		result = previous.duplicate(true)
		result["id"] = card["id"]
	return result


## Farbe des Stichs: die erste Zahlenkarte (auch durch den Papagei). "" = noch keine.
static func led_color(trick: Array[Dictionary]) -> String:
	for entry in trick:
		var effective: Dictionary = entry["effective"]
		if is_number(effective):
			return effective["color"]
	return ""


## Wertet einen vollständigen Stich aus: { "winner": Spieler-ID, "double": bool }.
## Es gibt immer einen Gewinner (bei Gleichstand, z. B. lauter Fahnen, die zuerst gespielte Karte).
static func evaluate(trick: Array[Dictionary]) -> Dictionary:
	var result := { "winner": -1, "double": false }
	if trick.is_empty():
		return result
	var mutiny := _has_type(trick, MUTINY)
	var led := led_color(trick)
	var best_index := 0
	var best_rank := -INF
	for i in trick.size():
		var rank := _rank(trick[i]["effective"], led, mutiny)
		if rank > best_rank: # bei Gleichstand bleibt die zuerst gespielte Karte vorn
			best_index = i
			best_rank = rank
	result["winner"] = int(trick[best_index]["id"])
	result["double"] = _has_type(trick, POWDER_KEG) and not _has_type(trick, CAPTAIN)
	return result


## Punkte einer Runde: Ansage getroffen 10 + 5 je Stich, eine getroffene Null bringt 5 je Karte
## der Runde. Daneben: -5 je Stich Abweichung.
static func calculate_score(bid: int, tricks: int, round_cards: int) -> int:
	if tricks != bid:
		return -5 * absi(tricks - bid)
	if bid == 0:
		return 5 * round_cards
	return 10 + 5 * tricks


static func card_name(card: Dictionary) -> String:
	match card.get("type", ""):
		NUMBER:
			return "%s %d" % [color_name(card["color"]), card["value"]]
		CAPTAIN:
			return "Kapitän"
		FLAG:
			return "Weiße Fahne"
		MUTINY:
			return "Meuterei"
		PARROT:
			return "Papagei"
		POWDER_KEG:
			return "Pulverfass"
	return "Karte"


## Kurze Regel zur Karte (Tooltip).
static func card_hint(card: Dictionary) -> String:
	match card.get("type", ""):
		NUMBER:
			return "Schwarz sticht jede andere Farbe." if card["color"] == TRUMP else "Höchste Karte der ausgespielten Farbe gewinnt."
		CAPTAIN:
			return "Schlägt jede Zahl. Der erste Kapitän im Stich gewinnt."
		FLAG:
			return "Verliert immer."
		MUTINY:
			return "Dreht den Stich um: Das Schwächste gewinnt."
		PARROT:
			return "Wiederholt die Karte davor. Als erste Karte: Weiße Fahne."
		POWDER_KEG:
			return "Der Stich zählt doppelt, außer ein Kapitän liegt darin."
	return ""


static func card_color(card: Dictionary) -> Color:
	match card.get("color", ""):
		"yellow":
			return Color(0.95, 0.72, 0.12)
		"purple":
			return Color(0.48, 0.23, 0.68)
		"green":
			return Color(0.12, 0.55, 0.28)
		"black":
			return Color(0.08, 0.09, 0.11)
	match card.get("type", ""):
		CAPTAIN:
			return Color(0.55, 0.12, 0.10)
		FLAG:
			return Color(0.85, 0.86, 0.88)
		MUTINY:
			return Color(0.60, 0.25, 0.10)
		PARROT:
			return Color(0.15, 0.55, 0.30)
		POWDER_KEG:
			return Color(0.30, 0.22, 0.14)
	return Color(0.82, 0.69, 0.48)


static func color_name(color: String) -> String:
	match color:
		"yellow":
			return "Gelb"
		"purple":
			return "Violett"
		"green":
			return "Grün"
		"black":
			return "Schwarz"
	return ""


## Wie stark eine Karte ungefähr ist (für Bots und die automatische Karte bei Zeitablauf).
static func strength(card: Dictionary) -> float:
	match card.get("type", ""):
		NUMBER:
			return float(card["value"]) + (20.0 if card["color"] == TRUMP else 0.0)
		CAPTAIN:
			return 100.0
		MUTINY:
			return 15.0
		PARROT:
			return 12.0
		POWDER_KEG:
			return 1.0
	return 0.0


static func _card(type: String, color: String, value: int, index: int) -> Dictionary:
	var id := "%s_%s_%d" % [type, color, index] if color != "" else "%s_%d" % [type, index]
	return { "id": id, "type": type, "color": color, "value": value }


## Rang einer Karte im Stich (höher gewinnt). Fahne 0, Zahlen 1–3,13, Kapitän 5.
## Bei Meuterei kehrt sich alles um: Fahne vorn, Kapitän hinten, kleine Zahlen schlagen große.
## Meuterei und Pulverfass selbst gewinnen nie (nur, wenn sonst nichts im Stich liegt).
static func _rank(card: Dictionary, led: String, mutiny: bool) -> float:
	var rank := 0.0
	match card.get("type", ""):
		MUTINY, POWDER_KEG:
			return -1.0
		CAPTAIN:
			rank = 5.0
		NUMBER:
			var category := 1.0
			if card["color"] == TRUMP:
				category = 3.0
			elif card["color"] == led:
				category = 2.0
			rank = category + float(card["value"]) / 100.0
	return 6.0 - rank if mutiny else rank


static func _has_type(trick: Array[Dictionary], type: String) -> bool:
	for entry in trick:
		if entry["effective"].get("type", "") == type:
			return true
	return false
