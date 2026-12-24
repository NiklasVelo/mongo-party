extends RefCounted
## Regeln der Mongo-Börse ohne Szene und ohne Netz (der Server führt den Markt, der Test prüft ihn
## direkt): genau eine Aktie mit genau einem Kurs, der kräftig schwankt, und Gerüchte, die den Kurs
## kurz darauf bewegen. Gehandelt wird nur „all in“: Kaufen steckt das ganze Geld in die Aktie,
## Verkaufen macht alle Aktien wieder zu Geld, beides zum selben Kurs (kein Kauf- und Verkaufskurs).
##
## Gerüchte haben eine Stimmung: GOOD (grün, Kurs steigt gleich), BAD (rot, Kurs fällt gleich) und
## MIXED (gelb, Kurs zappelt kräftig in eine zufällige Richtung). Grüne und rote stimmen meistens
## (TRUTH), sonst passiert nur wenig. Die Wirkung setzt nach einer kurzen Verzögerung ein, damit man
## Zeit zum Reagieren hat.

enum Mood { GOOD, BAD, MIXED }

const START_CASH := 1000.0
const START_PRICE := 100.0
const MIN_PRICE := 10.0
const MAX_PRICE := 1000.0
## Grundschwankung pro Wurzel-Sekunde (Anteil) und wie stark der Kurs zur Mitte zurückwill.
const VOLATILITY := 0.07
const REVERSION := 0.06
## So oft wechselt der kleine Grundtrend (pro Sekunde) und wie stark er höchstens ist.
const TREND_CHANCE := 0.4
const TREND := 0.06
## Wirkung eines Gerüchts auf den Kurs (Logarithmus über die ganze Wirkdauer, 0,3 ≈ +35 %).
const GOOD_MOVE := Vector2(0.22, 0.4)
const MIXED_MOVE := Vector2(0.1, 0.28)
## Gelbe Gerüchte lassen den Kurs so viel stärker zappeln.
const MIXED_SHAKE := 1.8
## Wie lange nach dem Gerücht die Wirkung einsetzt und wie lange sie dauert (Sekunden).
const DELAY := Vector2(1.0, 2.0)
const DURATION := Vector2(2.5, 4.0)
## So oft stimmt ein grünes oder rotes Gerücht.
const TRUTH := 0.85

const STOCK_NAME := "Mongo AG" # noloc
## Farbe je Stimmung: grün gut, rot schlecht, gelb unklar
const MOOD_COLORS: Array[Color] = [Color(0.35, 1.0, 0.45), Color(1.0, 0.38, 0.32), Color(1.0, 0.85, 0.25)]

const SOURCES: Array[String] = [ # loc
	"Dein Friseur", "Ein Typ im Bus", "Oma Gertrud", "Ein anonymer Zettel",
	"Die Taube am Fenster", "Dein Horoskop", "Ein Praktikant", "Ein Mann im Trenchcoat", "Dein Zahnarzt",
	"Ein Glückskeks"]
## Gerüchte je Stimmung (Reihenfolge wie Mood)
const TEXTS: Array = [ # loc
	[
		"Die Mongo AG hat eine Goldader im Keller gefunden",
		"Alle Promis kaufen gerade Mongo-Aktien",
		"Die Mongo AG erfindet die Pizza, die nie kalt wird",
		"Mongo-Limonade ist ausverkauft, alle wollen mehr",
		"Der Chef der Mongo AG hat im Lotto gewonnen",
		"Die Mongo AG baut den ersten Fahrstuhl zum Mond",
		"Rekordumsatz bei der Mongo AG: Alle wollen Mongo-Socken",
	],
	[
		"Das Lager der Mongo AG steht unter Wasser",
		"Der Chef der Mongo AG ist mit der Kasse nach Mallorca",
		"Rückruf: Mongo-Toaster toasten nur noch eine Seite",
		"Termiten fressen die Zentrale der Mongo AG",
		"Die Mongo AG hat aus Versehen ihr Geld geschreddert",
		"Mongo-Socken lösen sich im Regen auf",
		"Die Steuerfahndung klingelt bei der Mongo AG",
	],
	[
		"Der Chef der Mongo AG wurde beim Bäcker gesehen",
		"Die Mongo AG plant etwas ganz Großes",
		"Bei der Mongo AG brennt nachts noch Licht",
		"Die Mongo AG ändert ihr Logo",
		"Ein Wal wurde vor der Zentrale der Mongo AG gesichtet",
		"Die Mongo AG stellt einen Hund als Berater ein",
	],
]

var price := START_PRICE
## Peer-ID -> Bargeld
var cash: Dictionary = {}
## Peer-ID -> Stückzahl (mit Nachkommastellen, all in geht nie glatt auf)
var shares: Dictionary = {}
var rng := RandomNumberGenerator.new()
## Kleiner Grundtrend (Anteil pro Sekunde)
var _trend := 0.0
## Laufende Wirkungen der Gerüchte: { "start", "end", "rate", "shake" } in Marktzeit
var _effects: Array = []
var _time := 0.0


func _init(ids: Array, seed_value: int) -> void:
	rng.seed = seed_value
	for id: int in ids:
		cash[id] = START_CASH
		shares[id] = 0.0


## Kurs ein Stück weiterschieben.
func step(dt: float) -> void:
	_time += dt
	if rng.randf() < dt * TREND_CHANCE:
		_trend = rng.randf_range(-TREND, TREND)
	var move := _trend - REVERSION * log(price / START_PRICE)
	var shake := 1.0
	for effect: Dictionary in _effects.duplicate():
		if _time >= effect["end"]:
			_effects.erase(effect)
		elif _time >= effect["start"]:
			move += effect["rate"]
			shake = maxf(shake, effect["shake"])
	var noise := rng.randfn(0.0, VOLATILITY * shake * sqrt(dt))
	price = clampf(price * exp(move * dt + noise), MIN_PRICE, MAX_PRICE)


## Ein neues Gerücht, das gleich auf den Kurs wirkt. Liefert { "mood", "text", "true", "move" }
## (move: geplante Wirkung als Logarithmus).
func make_rumor() -> Dictionary:
	var roll := rng.randf()
	var mood: int = Mood.MIXED if roll < 0.25 else (Mood.GOOD if roll < 0.625 else Mood.BAD)
	# Teurer Kurs: eher schlechte Nachrichten, billiger: eher gute (sonst läuft er davon)
	if mood != Mood.MIXED and rng.randf() < clampf(absf(log(price / START_PRICE)) * 0.5, 0.0, 0.5):
		mood = Mood.BAD if price > START_PRICE else Mood.GOOD
	var truth := mood == Mood.MIXED or rng.randf() < TRUTH
	var duration := rng.randf_range(DURATION.x, DURATION.y)
	var start := _time + rng.randf_range(DELAY.x, DELAY.y)
	var total := 0.0
	var shake := 1.0
	match mood:
		Mood.GOOD:
			total = rng.randf_range(GOOD_MOVE.x, GOOD_MOVE.y)
		Mood.BAD:
			total = -rng.randf_range(GOOD_MOVE.x, GOOD_MOVE.y)
		Mood.MIXED:
			total = rng.randf_range(MIXED_MOVE.x, MIXED_MOVE.y) * (1.0 if rng.randf() < 0.5 else -1.0)
			shake = MIXED_SHAKE
	if not truth:
		total *= -0.3 # Falsches Gerücht: es passiert wenig, eher das Gegenteil
	_effects.append({ "start": start, "end": start + duration, "rate": total / duration, "shake": shake })
	var texts: Array = TEXTS[mood]
	var source := SOURCES[rng.randi() % SOURCES.size()]
	var text := Loc.msg("%s: „%s“", [Loc.msg(source), Loc.msg(texts[rng.randi() % texts.size()])])
	return { "mood": mood, "text": text, "true": truth, "move": total }


func has_player(id: int) -> bool:
	return cash.has(id)


func remove_player(id: int) -> void:
	cash.erase(id)
	shares.erase(id)


## Hat der Spieler gerade Aktien (dann ist sein Knopf „Verkaufen“)?
func is_invested(id: int) -> bool:
	return shares.get(id, 0.0) > 0.0


## All in: das ganze Bargeld in Aktien. Liefert true, wenn gekauft wurde.
func buy(id: int) -> bool:
	if not has_player(id) or is_invested(id) or cash[id] <= 0.0:
		return false
	shares[id] = cash[id] / price
	cash[id] = 0.0
	return true


## Alles verkaufen. Liefert true, wenn verkauft wurde.
func sell(id: int) -> bool:
	if not has_player(id) or not is_invested(id):
		return false
	cash[id] = shares[id] * price
	shares[id] = 0.0
	return true


## Vermögen: Bargeld plus Aktien zum aktuellen Kurs.
func worth(id: int) -> float:
	if not has_player(id):
		return 0.0
	return cash[id] + shares[id] * price


func worths() -> Dictionary:
	var result := {}
	for id: int in cash:
		result[id] = worth(id)
	return result


## Kontostand aller für die Clients: Peer-ID -> [Bargeld, Stück]
func books() -> Dictionary:
	var result := {}
	for id: int in cash:
		result[id] = PackedFloat32Array([cash[id], shares[id]])
	return result
