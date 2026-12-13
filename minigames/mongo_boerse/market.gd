extends RefCounted
## Regeln der Mongo-Börse ohne Szene und ohne Netz (der Server führt den Markt, der Test prüft ihn
## direkt): fünf Aktien, Kurse mit Zufall und Trend, Kaufen und Verkaufen mit Kurswirkung,
## Eilmeldungen, Gerüchte und Crashs.
##
## Kurswirkung: Jeder Handel bewegt den Kurs, und zwar vor der Abrechnung. Wer kauft, zahlt den
## schon gestiegenen Kurs, wer verkauft, bekommt den schon gefallenen. Kaufen und sofort wieder
## Verkaufen kostet deshalb immer etwas; nur wer vorher richtig liegt (Gerücht, Eilmeldung,
## Crash), gewinnt.

const START_CASH := 1000.0
const START_PRICE := 100.0
const MIN_PRICE := 2.0
const MAX_PRICE := 2000.0
## So stark bewegt ein Handel über START_CASH Taler den Kurs (Anteil).
const IMPACT := 0.04
## Schwankung pro Wurzel-Sekunde (Anteil) und wie stark Kurse zur Mitte zurückwollen.
const VOLATILITY := 0.035
const REVERSION := 0.03
## Ein Crash nimmt so viel vom Kurs übrig.
const CRASH_FACTOR := 0.45
## So oft stimmt ein Gerücht.
const RUMOR_TRUTH := 0.65

const STOCKS: Array[Dictionary] = [
	{
		"name": "Tung-Tung-AG", "short": "TUNG", "color": Color(0.85, 0.55, 0.25),
		"up": ["Tung-Tung-AG verkauft eine Million Holzlöffel an einen Trommelverein",
			"Sahur-Fanclub kauft alle Trommeln der Tung-Tung-AG auf",
			"Tung-Tung-AG erfindet die leise Trommel"],
		"down": ["Rückruf: Tung-Tung-Trommeln klingen nur noch nach „tong“",
			"Termiten in der Lagerhalle der Tung-Tung-AG",
			"Chef der Tung-Tung-AG schläft auf der Hauptversammlung ein"],
	},
	{
		"name": "Agnes-Tachyon-Labs", "short": "AGNS", "color": Color(0.3, 0.85, 0.65),
		"up": ["Agnes-Tachyon-Labs: Neuer Trank macht Schnecken schneller",
			"Trank von Agnes-Tachyon-Labs schmeckt jetzt nach Erdbeere",
			"Agnes-Tachyon-Labs gewinnt den Preis für das bunteste Reagenzglas"],
		"down": ["Agnes-Tachyon-Labs: Das Versuchskaninchen ist entkommen",
			"Labor von Agnes-Tachyon-Labs explodiert (schon wieder)",
			"Wundertrank von Agnes-Tachyon-Labs macht nur grüne Zungen"],
	},
	{
		"name": "Kartoffel-Kraftwerke", "short": "KRTF", "color": Color(0.95, 0.85, 0.3),
		"up": ["Kartoffel-Kraftwerke: Pommes liefern jetzt Strom für ganz Mongohausen",
			"Rekordernte bei den Kartoffel-Kraftwerken: Knollen so groß wie Kürbisse",
			"Kartoffel-Akku der Kartoffel-Kraftwerke hält jetzt drei Tage"],
		"down": ["Kartoffel-Kraftwerke: Kraftwerk aus Versehen frittiert",
			"Kartoffelkäfer übernehmen den Vorstand der Kartoffel-Kraftwerke",
			"Studie: Strom der Kartoffel-Kraftwerke riecht nach Bratfett"],
	},
	{
		"name": "Lava-Immobilien", "short": "LAVA", "color": Color(0.95, 0.3, 0.2),
		"up": ["Lava-Immobilien: Villen mit beheiztem Boden ausverkauft",
			"Vulkan bricht pünktlich zur Besichtigung aus, Kunden von Lava-Immobilien begeistert",
			"Lava-Immobilien baut ein Saunadorf am Krater"],
		"down": ["Lava-Immobilien: Das Musterhaus ist geschmolzen",
			"Kunden von Lava-Immobilien klagen über „etwas warme“ Wohnzimmer",
			"Vulkan nimmt Urlaub, Lava-Immobilien bleibt auf kalten Häusern sitzen"],
	},
	{
		"name": "Kissen & Söhne", "short": "KISN", "color": Color(0.75, 0.55, 0.95),
		"up": ["Kissen & Söhne liefern alle Kissen für die große Kissenschlacht",
			"Neues Kissen von Kissen & Söhne ist so weich, dass man darin verschwindet",
			"Kissen & Söhne: Influencer schläft 20 Stunden am Stück"],
		"down": ["Kissen & Söhne: Federn überall, Fabrik vorübergehend geschlossen",
			"Rückruf bei Kissen & Söhne: Kissen quietschen beim Umdrehen",
			"Sohn Nummer drei verlässt Kissen & Söhne und gründet „Decken & Töchter“"],
	},
]

const SOURCES: Array[String] = ["Dein Friseur", "Ein Typ im Bus", "Oma Gertrud", "Ein anonymer Zettel",
	"Die Taube am Fenster", "Dein Horoskop", "Ein Praktikant", "Ein Mann im Trenchcoat", "Dein Zahnarzt",
	"Ein Glückskeks"]
const RUMOR_UP: Array[String] = ["%s steigt gleich!", "%s geht gleich durch die Decke!", "Gleich wollen alle %s kaufen!"]
const RUMOR_DOWN: Array[String] = ["%s fällt gleich!", "%s stürzt gleich ab!", "%s geht gleich baden!"]

var prices := PackedFloat32Array()
## Trend je Aktie (Anteil pro Sekunde)
var drift := PackedFloat32Array()
## Peer-ID -> Bargeld
var cash: Dictionary = {}
## Peer-ID -> Stückzahl je Aktie
var shares: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _init(ids: Array, seed_value: int) -> void:
	rng.seed = seed_value
	for i in STOCKS.size():
		prices.append(START_PRICE * rng.randf_range(0.6, 1.4))
		drift.append(0.0)
	for id: int in ids:
		cash[id] = START_CASH
		shares[id] = PackedInt32Array([0, 0, 0, 0, 0])


static func count() -> int:
	return STOCKS.size()


static func stock_name(stock: int) -> String:
	return STOCKS[stock]["name"]


## Kurse ein Stück weiterschieben. chaos > 1: alles schwankt stärker (Schlussphase).
func step(dt: float, chaos := 1.0) -> void:
	for i in prices.size():
		if rng.randf() < dt * 0.15:
			drift[i] = rng.randf_range(-0.04, 0.04)
		var pull := -REVERSION * log(prices[i] / START_PRICE)
		var noise := rng.randfn(0.0, VOLATILITY * chaos * sqrt(dt))
		prices[i] = clampf(prices[i] * exp((drift[i] * chaos + pull) * dt + noise), MIN_PRICE, MAX_PRICE)


func has_player(id: int) -> bool:
	return cash.has(id)


func remove_player(id: int) -> void:
	cash.erase(id)
	shares.erase(id)


## Kauft amount Stück (amount < 0: so viele, wie das Geld hergibt). Liefert die gekaufte Zahl.
func buy(id: int, stock: int, amount: int) -> int:
	if not has_player(id) or stock < 0 or stock >= prices.size() or amount == 0:
		return 0
	var price: float = prices[stock]
	var money: float = cash[id]
	var most := int(floor(money / (price * (1.0 + IMPACT * money / START_CASH))))
	var n := most if amount < 0 else mini(amount, most)
	while n > 0 and n * _price_after(stock, n * price) > money:
		n -= 1
	if n <= 0:
		return 0
	prices[stock] = _price_after(stock, n * price)
	cash[id] = money - n * prices[stock]
	shares[id][stock] += n
	return n


## Verkauft amount Stück (amount < 0: alle). Liefert die verkaufte Zahl.
func sell(id: int, stock: int, amount: int) -> int:
	if not has_player(id) or stock < 0 or stock >= prices.size() or amount == 0:
		return 0
	var owned: int = shares[id][stock]
	var n := owned if amount < 0 else mini(amount, owned)
	if n <= 0:
		return 0
	prices[stock] = _price_after(stock, -n * prices[stock])
	cash[id] += n * prices[stock]
	shares[id][stock] -= n
	return n


## Kurs nach einem Handel über value Taler (negativ: Verkauf).
func _price_after(stock: int, value: float) -> float:
	return clampf(prices[stock] * (1.0 + IMPACT * value / START_CASH), MIN_PRICE, MAX_PRICE)


## Vermögen: Bargeld plus Aktien zum aktuellen Kurs.
func worth(id: int) -> float:
	if not has_player(id):
		return 0.0
	var total: float = cash[id]
	for i in prices.size():
		total += shares[id][i] * prices[i]
	return total


func worths() -> Dictionary:
	var result := {}
	for id: int in cash:
		result[id] = worth(id)
	return result


## Kontostand aller für die Clients: Peer-ID -> [Bargeld, Stück 0 … 4]
func books() -> Dictionary:
	var result := {}
	for id: int in cash:
		var row := PackedFloat32Array([cash[id]])
		for n: int in shares[id]:
			row.append(n)
		result[id] = row
	return result


## Eine zufällige Eilmeldung: { "stock", "factor", "text" }.
func make_event() -> Dictionary:
	var stock := rng.randi_range(0, prices.size() - 1)
	# Teure Aktien fallen eher, billige steigen eher
	var up := rng.randf() < clampf(0.5 - 0.35 * log(prices[stock] / START_PRICE), 0.2, 0.8)
	var factor := rng.randf_range(1.2, 1.5) if up else rng.randf_range(0.6, 0.8)
	var texts: Array = STOCKS[stock]["up" if up else "down"]
	return { "stock": stock, "factor": factor, "text": texts[rng.randi() % texts.size()] }


func apply_factor(stock: int, factor: float) -> void:
	prices[stock] = clampf(prices[stock] * factor, MIN_PRICE, MAX_PRICE)


## Gerücht zu einer kommenden Eilmeldung, stimmt mit RUMOR_TRUTH. { "stock", "up", "text", "true" }
func make_rumor(event: Dictionary) -> Dictionary:
	var stock: int = event["stock"]
	var up: bool = event["factor"] > 1.0
	var truth := rng.randf() < RUMOR_TRUTH
	if not truth:
		if rng.randf() < 0.5:
			up = not up
		else:
			stock = (stock + rng.randi_range(1, prices.size() - 1)) % prices.size()
			up = rng.randf() < 0.5
	var patterns := RUMOR_UP if up else RUMOR_DOWN
	var text := "%s: „%s“" % [SOURCES[rng.randi() % SOURCES.size()],
			patterns[rng.randi() % patterns.size()] % stock_name(stock)]
	return { "stock": stock, "up": up, "text": text, "true": truth }
