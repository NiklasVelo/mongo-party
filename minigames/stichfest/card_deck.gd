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
const MAX_VALUE := 14

const NUMBER := "number"
## Pirat: schlägt jede Zahl und die Meerjungfrau; liegen mehrere, gewinnt der zuerst gespielte.
const PIRATE := "pirate"
## Meerjungfrau: schlägt jede Zahl, verliert gegen den Piraten, schlägt aber den Skull King.
const MERMAID := "mermaid"
## Skull King: schlägt Piraten und Zahlen, verliert nur gegen die Meerjungfrau.
const SKULL_KING := "skull_king"
## Weißer Wal: Sonderkarten zählen wie Fahnen; die höchste Zahl (egal welche Farbe) gewinnt.
## Liegt keine Zahl im Stich, ist er wie der Kraken hinfällig.
const WHALE := "whale"
## Kraken: der Stich zählt für niemanden. Wer ihn gewonnen hätte, spielt den nächsten an.
const KRAKEN := "kraken"
## Weiße Fahne: verliert immer (außer bei Meuterei).
const FLAG := "flag"
## Meuterei: dreht die Rangfolge des ganzen Stichs um. Gewinnt selbst nie.
const MUTINY := "mutiny"
## Papagei: wiederholt die Karte davor (als erste Karte: Weiße Fahne).
const PARROT := "parrot"
## Pulverfass: der Stich zählt doppelt, außer ein Pirat liegt darin. Gewinnt selbst nie.
const POWDER_KEG := "powder_keg"

## Wie oft jede Sonderkarte im Deck liegt (zusammen mit 4 × 14 Zahlen 76 Karten).
const COUNTS := {
	PIRATE: 5, MERMAID: 2, SKULL_KING: 1, WHALE: 1, KRAKEN: 1,
	FLAG: 4, MUTINY: 2, PARROT: 2, POWDER_KEG: 2,
}
## Bonus für eine erbeutete 14 (Schwarz mehr) und für gewonnene Duelle der Sonderkarten.
const BONUS_14 := 10
const BONUS_BLACK_14 := 20
const BONUS_PIRATE_MERMAID := 20
const BONUS_SKULL_KING_PIRATE := 30
const BONUS_MERMAID_SKULL_KING := 40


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


## Wertet einen vollständigen Stich aus:
## { "winner": Spieler-ID, "double": bool, "void": bool, "bonus": int }.
## Es gibt immer einen Gewinner (bei Gleichstand, z. B. lauter Fahnen, die zuerst gespielte Karte).
## "void": Der Stich zählt für niemanden (Kraken, Wal ohne Zahl); "winner" spielt dann nur den
## nächsten an. "bonus": Bonuspunkte für den Gewinner, die er nur bei getroffener Ansage behält.
static func evaluate(trick: Array[Dictionary]) -> Dictionary:
	var result := { "winner": -1, "double": false, "void": false, "bonus": 0 }
	if trick.is_empty():
		return result
	var effect := _last_of(trick, [WHALE, KRAKEN])
	var whale := effect == WHALE
	var mutiny := _has_type(trick, MUTINY) and not whale # der Wal hebt die Meuterei auf
	var led := led_color(trick)
	var best_index := 0
	var best_rank := -INF
	var has_skull_king := _has_type(trick, SKULL_KING)
	var has_mermaid := _has_type(trick, MERMAID)
	for i in trick.size():
		var rank := _rank(trick[i]["effective"], led, mutiny, whale)
		# Die Meerjungfrau fängt den Skull King, auch wenn Piraten im Stich liegen.
		if has_skull_king and has_mermaid and not mutiny and not whale \
				and trick[i]["effective"].get("type", "") == MERMAID:
			rank = 7.0
		if rank > best_rank: # bei Gleichstand bleibt die zuerst gespielte Karte vorn
			best_index = i
			best_rank = rank
	result["winner"] = int(trick[best_index]["id"])
	if effect == KRAKEN or (whale and not _has_number(trick)):
		result["void"] = true
		return result
	result["double"] = _has_type(trick, POWDER_KEG) and not _has_type(trick, PIRATE) and not whale
	result["bonus"] = _bonus(trick, trick[best_index]["effective"].get("type", ""), mutiny or whale)
	return result


## Nur Anzeige: Index der Karte, die den (auch halb gespielten) Stich gerade gewinnt, -1 = keine
## (leerer Stich oder Kraken/Wal ohne Zahl: Der Stich zählt dann für niemanden). Nutzt evaluate(),
## damit Anzeige und Wertung nie auseinanderlaufen.
static func winning_index(trick: Array[Dictionary]) -> int:
	if trick.is_empty():
		return -1
	var result := evaluate(trick)
	if result["void"]:
		return -1
	for i in trick.size():
		if int(trick[i]["id"]) == int(result["winner"]):
			return i
	return -1


## Nur Anzeige: Gewänne der Spieler mit dieser Karte den Stich, wenn er sie jetzt legt (nach dem
## aktuellen Stand, also ohne die Karten der Späteren)? Baut den Stich wie der Server (Papagei)
## und wertet ihn mit evaluate(). Vor der ersten Karte gibt es noch nichts zu schlagen: false.
static func would_win(trick: Array[Dictionary], card: Dictionary, player_id: int) -> bool:
	if trick.is_empty():
		return false
	var test: Array[Dictionary] = trick.duplicate()
	test.append({ "id": player_id, "card": card, "effective": effective_card(card, trick[-1]["effective"]) })
	var index := winning_index(test)
	return index == test.size() - 1


## Bonuspunkte des Stichs für den Gewinner. Die Duelle zählen nur, wenn wirklich der Sieger
## geschlagen hat (nicht bei Meuterei oder Wal, die die Rangfolge aufheben). Zahlen 14 gelten
## immer: Gelb, Violett, Grün +10, Schwarz +20.
static func _bonus(trick: Array[Dictionary], winner_type: String, plain: bool) -> int:
	var bonus := 0
	for entry in trick:
		var card: Dictionary = entry["card"]
		if is_number(card) and card["value"] == MAX_VALUE:
			bonus += BONUS_BLACK_14 if card["color"] == TRUMP else BONUS_14
	if plain:
		return bonus
	for entry in trick:
		var type: String = entry["effective"].get("type", "")
		if winner_type == PIRATE and type == MERMAID:
			bonus += BONUS_PIRATE_MERMAID
		elif winner_type == SKULL_KING and type == PIRATE:
			bonus += BONUS_SKULL_KING_PIRATE
		elif winner_type == MERMAID and type == SKULL_KING:
			bonus += BONUS_MERMAID_SKULL_KING
	return bonus


## Punkte einer Runde. Null angesagt: getroffen +10 je Karte der Runde, verfehlt −10 je Karte.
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
		PIRATE:
			return "Pirat"
		MERMAID:
			return "Meerjungfrau"
		SKULL_KING:
			return "Skull King"
		WHALE:
			return "Weißer Wal"
		KRAKEN:
			return "Kraken"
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
		PIRATE:
			return "Schlägt jede Zahl und die Meerjungfrau (+20). Der erste Pirat im Stich gewinnt."
		MERMAID:
			return "Schlägt jede Zahl und den Skull King (+40), verliert gegen den Piraten."
		SKULL_KING:
			return "Schlägt Piraten (+30 je Pirat) und Zahlen, verliert nur gegen die Meerjungfrau."
		WHALE:
			return "Sonderkarten zählen wie Fahnen: Die höchste Zahl gewinnt, egal welche Farbe. Ohne Zahl zählt der Stich für niemanden."
		KRAKEN:
			return "Der Stich zählt für niemanden. Wer ihn gewonnen hätte, spielt als Nächster an."
		FLAG:
			return "Verliert immer (nur bei Meuterei gewinnt sie). Gut, wenn du keinen Stich willst."
		MUTINY:
			return "Dreht den Stich um: Die schwächste Karte gewinnt. Die Meuterei selbst gewinnt nie."
		PARROT:
			return "Wird zu einer Kopie der Karte davor. Als erste Karte: Weiße Fahne."
		POWDER_KEG:
			return "Der Stich zählt doppelt (2 Stiche), außer ein Pirat liegt darin. Gewinnt selbst nie."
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
		PIRATE:
			return Color(0.55, 0.12, 0.10)
		MERMAID:
			return Color(0.10, 0.50, 0.62)
		SKULL_KING:
			return Color(0.20, 0.20, 0.24)
		WHALE:
			return Color(0.25, 0.40, 0.70)
		KRAKEN:
			return Color(0.40, 0.15, 0.45)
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
		SKULL_KING:
			return 110.0
		PIRATE:
			return 100.0
		MERMAID:
			return 25.0
		MUTINY:
			return 15.0
		PARROT:
			return 12.0
		POWDER_KEG:
			return 1.0
		WHALE, KRAKEN:
			return 0.5 # nimmt dem Stich die Wirkung: gut zum Loswerden, wenn man keinen will
	return 0.0


static func _card(type: String, color: String, value: int, index: int) -> Dictionary:
	var id := "%s_%s_%d" % [type, color, index] if color != "" else "%s_%d" % [type, index]
	return { "id": id, "type": type, "color": color, "value": value }


## Rang einer Karte im Stich (höher gewinnt). Fahne 0, Zahlen 1–3,14, Meerjungfrau 4, Pirat 5,
## Skull King 6. Bei Meuterei kehrt sich alles um (Fahne vorn, Skull King hinten). Beim Wal zählen
## nur Zahlen, nach Wert ohne Farbe. Meuterei und Pulverfass selbst gewinnen nie (nur, wenn sonst
## nichts im Stich liegt), der Kraken zählt wie eine Fahne.
static func _rank(card: Dictionary, led: String, mutiny: bool, whale := false) -> float:
	var rank := 0.0
	match card.get("type", ""):
		MUTINY, POWDER_KEG:
			return -1.0
		SKULL_KING:
			rank = 6.0
		PIRATE:
			rank = 5.0
		MERMAID:
			rank = 4.0
		NUMBER:
			if whale:
				rank = 1.0 + float(card["value"]) / 100.0
			else:
				var category := 1.0
				if card["color"] == TRUMP:
					category = 3.0
				elif card["color"] == led:
					category = 2.0
				rank = category + float(card["value"]) / 100.0
	if whale and card.get("type", "") != NUMBER:
		return 0.0
	return 7.0 - rank if mutiny else rank


## Welche der Typen zuletzt im Stich lag ("" = keiner).
static func _last_of(trick: Array[Dictionary], types: Array) -> String:
	for i in range(trick.size() - 1, -1, -1):
		var type: String = trick[i]["effective"].get("type", "")
		if types.has(type):
			return type
	return ""


static func _has_number(trick: Array[Dictionary]) -> bool:
	for entry in trick:
		if is_number(entry["effective"]):
			return true
	return false


static func _has_type(trick: Array[Dictionary], type: String) -> bool:
	for entry in trick:
		if entry["effective"].get("type", "") == type:
			return true
	return false
