extends RefCounted
## Regeln des Mongo-Imbiss ohne Szene und ohne Netz (der Server führt den Markt, der Test prüft ihn
## direkt): Jeder hat eine Bude, setzt einen Preis, kauft Zutaten nach, macht Werbung und schickt
## Konkurrenten Ratten in die Küche. Kunden kommen laufend und wählen eine Bude.
##
## Kundenwahl: Jeder Kunde bewertet jede offene Bude (Vorrat > 0) mit
##   Nutzen = −PRICE_WEIGHT · Preis + REP_WEIGHT · Ruf (+ AD_BONUS bei Werbung, − RAT_MALUS bei Ratten)
## plus Zufall (Gumbel, also Logit-Wahl) und nimmt die beste. Zur Wahl steht immer auch „gar nichts
## kaufen“ (Nutzen wie ein Preis von OUTSIDE_PRICE): Wenn alle zu teuer sind, gehen die Kunden heim.
## Ruf: steigt bei fairen Preisen, sinkt bei Wucher, leerem Vorrat und Ratten in der Küche.

const START_CASH := 100.0
const START_STOCK := 10
## Zutaten gibt es nur paketweise: PACK Portionen für PACK_COST Taler.
const PACK := 10
const PACK_COST := 15.0
## So viele Portionen passen höchstens in eine Küche.
const MAX_STOCK := 60
const PRICE_MIN := 1
const PRICE_MAX := 12
const START_PRICE := 5
## Bis zu diesem Preis gilt eine Portion als fair (Ruf steigt), darüber sinkt er.
const FAIR_PRICE := 5.5

const AD_COST := 30.0
const AD_TIME := 20.0
const AD_MAX := 40.0
const AD_BONUS := 1.2

const RAT_COST := 35.0
const PLAGUE_RAT_COST := 15.0
const RAT_TIME := 20.0
const RAT_MALUS := 3.0
## Ratten fressen alle RAT_EAT Sekunden eine Portion.
const RAT_EAT := 3.0
## Wer Ratten geschickt hat, muss so lange warten.
const RAT_COOLDOWN := 12.0
## Mutation „Rattenplage“: so oft läuft von selbst eine Ratte in eine Küche.
const PLAGUE_EVERY := 15.0

const GUARD_COST := 25.0
## Nach dem Kammerjäger ist die Küche so lange rattensicher.
const GUARD_TIME := 15.0

const PRICE_WEIGHT := 0.45
const REP_WEIGHT := 1.5
const OUTSIDE_PRICE := 7.5

## Kunden pro Sekunde: BASE + PER_STAND · Buden, im Ansturm mal RUSH_FACTOR.
const CUSTOMERS_BASE := 0.5
const CUSTOMERS_PER_STAND := 0.4
const RUSH_FACTOR := 2.2
const RUSHES: Array[Vector2] = [Vector2(40.0, 55.0), Vector2(100.0, 115.0)]

## Spalten von books(): Peer-ID -> PackedFloat32Array
enum Col { CASH, STOCK, PRICE, REP, AD, RATS, GUARD, SOLD, COOLDOWN, DISH }

const DISHES: Array[String] = ["Mongo-Burger", "Lava-Pommes", "Tung-Tung-Wurst", "Kartoffel-Kebab",
	"Kissen-Krapfen", "Sumo-Spieße", "Donner-Döner", "Wackel-Waffeln", "Panzer-Pizza", "Knall-Nudeln",
	"Brücken-Brezeln", "Piraten-Fischbrötchen", "Ritter-Rouladen", "Turbo-Tacos"]

var cash: Dictionary = {}
var stock: Dictionary = {}
var price: Dictionary = {}
var rep: Dictionary = {}
var ad_left: Dictionary = {}
var rats_left: Dictionary = {}
var guard_left: Dictionary = {}
var sold: Dictionary = {}
var cooldown: Dictionary = {}
var dish: Dictionary = {} # Peer-ID -> Index in DISHES
## Wer wem zuletzt Ratten geschickt hat (Opfer -> Absender, 0 = Rattenplage)
var rat_by: Dictionary = {}
var plague := false
var rng := RandomNumberGenerator.new()

var _team_of: Dictionary = {}
var _eat_timer: Dictionary = {}
var _spawn := 0.0
var _plague_timer := PLAGUE_EVERY


## ids: Spieler in Budenreihenfolge, team_of: Peer-ID -> Team (leer: solo).
func _init(ids: Array, seed_value: int, team_of: Dictionary = {}, p_plague := false) -> void:
	rng.seed = seed_value
	plague = p_plague
	_team_of = team_of
	var dishes := range(DISHES.size())
	for i in range(dishes.size() - 1, 0, -1): # mischen mit fester Saat
		var j := rng.randi_range(0, i)
		var swap: int = dishes[i]
		dishes[i] = dishes[j]
		dishes[j] = swap
	for i in ids.size():
		var id: int = ids[i]
		cash[id] = START_CASH
		stock[id] = START_STOCK
		price[id] = START_PRICE
		rep[id] = 0.0
		ad_left[id] = 0.0
		rats_left[id] = 0.0
		guard_left[id] = 0.0
		sold[id] = 0
		cooldown[id] = 0.0
		dish[id] = dishes[i % dishes.size()]
		_eat_timer[id] = RAT_EAT


static func dish_name(index: int) -> String:
	return DISHES[index % DISHES.size()]


func has_player(id: int) -> bool:
	return cash.has(id)


func remove_player(id: int) -> void:
	for table: Dictionary in [cash, stock, price, rep, ad_left, rats_left, guard_left, sold, cooldown, dish,
			rat_by, _eat_timer]:
		table.erase(id)


func rat_cost() -> float:
	return PLAGUE_RAT_COST if plague else RAT_COST


func is_rush(elapsed: float) -> bool:
	for rush in RUSHES:
		if elapsed >= rush.x and elapsed < rush.y:
			return true
	return false


func customers_per_second(elapsed: float) -> float:
	return (CUSTOMERS_BASE + CUSTOMERS_PER_STAND * cash.size()) * (RUSH_FACTOR if is_rush(elapsed) else 1.0)


# --- Aktionen der Spieler (liefern true, wenn es geklappt hat) ---------------------------

func set_price(id: int, value: int) -> bool:
	if not has_player(id) or value < PRICE_MIN or value > PRICE_MAX:
		return false
	price[id] = value
	return true


func buy_stock(id: int) -> bool:
	if not has_player(id) or cash[id] < PACK_COST or stock[id] + PACK > MAX_STOCK:
		return false
	cash[id] -= PACK_COST
	stock[id] += PACK
	return true


func advertise(id: int) -> bool:
	if not has_player(id) or cash[id] < AD_COST or ad_left[id] + AD_TIME > AD_MAX + 0.01:
		return false
	cash[id] -= AD_COST
	ad_left[id] += AD_TIME
	return true


## Darf id dem Spieler target gerade Ratten schicken?
func can_send_rats(id: int, target: int) -> bool:
	return has_player(id) and has_player(target) and id != target and cash[id] >= rat_cost() \
			and cooldown[id] <= 0.0 and rats_left[target] <= 0.0 and guard_left[target] <= 0.0 \
			and not same_team(id, target)


func same_team(a: int, b: int) -> bool:
	return _team_of.has(a) and _team_of.has(b) and _team_of[a] == _team_of[b]


func send_rats(id: int, target: int) -> bool:
	if not can_send_rats(id, target):
		return false
	cash[id] -= rat_cost()
	cooldown[id] = RAT_COOLDOWN
	_infest(target, id)
	return true


func _infest(target: int, by: int) -> void:
	rats_left[target] = RAT_TIME
	rat_by[target] = by
	_eat_timer[target] = RAT_EAT


func call_guard(id: int) -> bool:
	if not has_player(id) or rats_left[id] <= 0.0 or cash[id] < GUARD_COST:
		return false
	cash[id] -= GUARD_COST
	rats_left[id] = 0.0
	guard_left[id] = GUARD_TIME
	return true


# --- Ablauf ------------------------------------------------------------------------------

## Einen Zeitschritt rechnen. Liefert Ereignisse für die Meldungen:
## [{ "type": "plague", "id": Opfer }, { "type": "empty", "id": … }, { "type": "rats_gone", "id": … }]
func step(dt: float, elapsed: float) -> Array:
	var events: Array = []
	for id: int in cash:
		ad_left[id] = maxf(0.0, ad_left[id] - dt)
		guard_left[id] = maxf(0.0, guard_left[id] - dt)
		cooldown[id] = maxf(0.0, cooldown[id] - dt)
		rep[id] = rep[id] * (1.0 - 0.01 * dt)
		if stock[id] <= 0:
			rep[id] = maxf(-1.0, rep[id] - 0.02 * dt)
		if rats_left[id] > 0.0:
			_eat_timer[id] -= dt
			if _eat_timer[id] <= 0.0:
				_eat_timer[id] += RAT_EAT
				if stock[id] > 0:
					stock[id] -= 1
					if stock[id] == 0:
						events.append({ "type": "empty", "id": id })
			rats_left[id] = maxf(0.0, rats_left[id] - dt)
			if rats_left[id] <= 0.0:
				events.append({ "type": "rats_gone", "id": id })
	if plague:
		_plague_timer -= dt
		if _plague_timer <= 0.0:
			_plague_timer += PLAGUE_EVERY
			var free: Array = []
			for id: int in cash:
				if rats_left[id] <= 0.0 and guard_left[id] <= 0.0:
					free.append(id)
			if not free.is_empty():
				var victim: int = free[rng.randi() % free.size()]
				_infest(victim, 0)
				events.append({ "type": "plague", "id": victim })
	_spawn += customers_per_second(elapsed) * dt
	while _spawn >= 1.0:
		_spawn -= 1.0
		var id := choose_stand()
		if id != 0:
			_sell(id)
			if stock[id] == 0:
				events.append({ "type": "empty", "id": id })
	return events


## Ein Kunde wählt eine Bude (0: kauft nirgends).
func choose_stand() -> int:
	var best := 0
	var best_value := -PRICE_WEIGHT * OUTSIDE_PRICE + _gumbel()
	for id: int in cash:
		if stock[id] <= 0:
			continue
		var value := appeal(id) + _gumbel()
		if value > best_value:
			best_value = value
			best = id
	return best


## Anziehung einer Bude ohne Zufall.
func appeal(id: int) -> float:
	var value: float = -PRICE_WEIGHT * price[id] + REP_WEIGHT * rep[id]
	if ad_left[id] > 0.0:
		value += AD_BONUS
	if rats_left[id] > 0.0:
		value -= RAT_MALUS
	return value


func _gumbel() -> float:
	return -log(-log(clampf(rng.randf(), 1e-6, 1.0 - 1e-6)))


func _sell(id: int) -> void:
	stock[id] -= 1
	sold[id] += 1
	cash[id] += price[id]
	var change: float = 0.012 * (FAIR_PRICE - price[id])
	if rats_left[id] > 0.0:
		change -= 0.12 # Igitt, da lief was über den Tresen
	rep[id] = clampf(rep[id] + change, -1.0, 1.0)


func moneys() -> Dictionary:
	return cash.duplicate()


## Zustand aller für die Clients: Peer-ID -> Spalten wie in Col.
func books() -> Dictionary:
	var result := {}
	for id: int in cash:
		result[id] = PackedFloat32Array([cash[id], stock[id], price[id], rep[id], ad_left[id], rats_left[id],
				guard_left[id], sold[id], cooldown[id], dish[id]])
	return result
