extends RefCounted
## Regeln des Mongo-Imbiss ohne Szene und ohne Netz (der Server führt den Markt, der Test prüft ihn
## direkt). Jeder hat eine Bude mit einer echten Schlange davor. Man bedient den vordersten Kunden,
## indem man anklickt, was er will (Wurst, Pommes, Limo); falsch geklickt, geht er sauer. Schnell
## bedient gibt Trinkgeld. Neue Kunden stellen sich lieber dort an, wo die Schlange kurz ist, also
## bekommt der Schnellere mehr. Ratten (gekauft, gehen an den reichsten Gegner) verscheuchen dessen
## Schlange, sperren seine Theke und klauen aus seiner Kasse für den Absender, bis er sie wegklickt.
##
## Warum Ratten Geld klauen: In einer Simulation (tools/mongo_imbiss_test.gd, _test_balance) brachte
## es nichts, nur die Kunden des Gegners zu sich umzuleiten: Die eigene Schlange wird länger, also
## kommen weniger neue Kunden. Gestohlenes Geld lohnt sich dagegen sichtbar und sofort.
##
## Kundenwahl: Jeder neue Kunde nimmt eine Bude zufällig mit Gewicht = freie Plätze in ihrer Schlange
## (0 mit Ratten). Ist überall voll, geht er heim.
## Geduld: Der vorderste Kunde wartet PATIENCE Sekunden (mit Ratten doppelt so schnell vorbei), die
## übrigen werden nur mit WAITING_RATE ungeduldig. Neue Kunden laufen erst WALK_IN Sekunden zur Bude:
## So lange stehen sie schon in der Schlange, sind aber noch nicht da (keine Geduld, nicht bedienbar).

enum Item { WURST, POMMES, LIMO }
const ITEM_NAMES: Array[String] = ["Wurst", "Pommes", "Limo"] # loc
const ITEM_COLORS: Array[Color] = [Color(0.92, 0.26, 0.2), Color(1.0, 0.8, 0.12), Color(0.24, 0.56, 1.0)]
## Geduld wie die Stimmungen der Börse: grün (Trinkgeld), gelb (etwas Trinkgeld), rot (gleich weg).
const PATIENCE_COLORS: Array[Color] = [Color(0.35, 1.0, 0.45), Color(1.0, 0.85, 0.25), Color(1.0, 0.38, 0.32)]

const START_CASH := 0.0
const ITEM_PRICE := 2.0
const TIP_GREEN := 3.0
const TIP_YELLOW := 1.0
## Ab diesem Anteil der Geduld ist sie grün bzw. gelb.
const GREEN_FROM := 0.6
const YELLOW_FROM := 0.3

const PATIENCE := 8.0
const WAITING_RATE := 0.5
const RAT_PATIENCE_RATE := 2.0
const MAX_QUEUE := 4
## So lange läuft ein neuer Kunde zur Bude (geflohene Kunden zu einer anderen: WALK_OVER).
const WALK_IN := 1.6
const WALK_OVER := 1.0
## Höchstens so viele gleiche Gerichte in einer Bestellung (Kodierung zur Basis 4).
const MAX_PER_ITEM := 3

## Kunden pro Sekunde: BASE + PER_STAND · Buden, im Ansturm mal RUSH_FACTOR.
const CUSTOMERS_BASE := 0.3
const CUSTOMERS_PER_STAND := 0.75
const RUSH_FACTOR := 1.6
const RUSH := Vector2(32.0, 46.0)
## Bis hierhin will jeder Kunde nur ein Gericht.
const WARMUP := 12.0

const RAT_COST := 5.0
const PLAGUE_RAT_COST := 3.0
const RAT_COOLDOWN := 10.0
const RAT_COUNT := 3
## Jede Ratte klaut alle RAT_STEAL_EVERY Sekunden RAT_STEAL Taler, insgesamt höchstens RAT_LOOT je Rudel
## (dann ziehen sie von selbst ab).
const RAT_STEAL := 1.0
const RAT_STEAL_EVERY := 0.4
const RAT_LOOT := 20.0
## So lange laufen die Ratten über den Platz, bevor sie ankommen.
const RAT_TRAVEL := 1.5
## Nach dem Verjagen ist die Bude so lange rattensicher.
const SAFE_TIME := 6.0
## Mutation „Rattenplage“: so oft läuft von selbst ein Rudel in eine Bude (das Gestohlene ist weg).
const PLAGUE_EVERY := 8.0

const SHOP_NAMES: Array[String] = ["Mongo-Grill", "Zur Lava-Wurst", "Donner-Bude", "Pommes-Palast", # loc
	"Wackel-Imbiss", "Knall-Kiosk", "Turbo-Theke", "Sumo-Snacks", "Panzer-Pommes", "Ritter-Imbiss",
	"Piraten-Kombüse", "Kissen-Kiosk", "Brücken-Bistro", "Tung-Tung-Theke"]

## Spalten von books(): Peer-ID -> PackedFloat32Array, danach je Platz der Schlange SLOT_COLS Werte.
enum Col { CASH, RATS, COOLDOWN, SAFE, INCOMING, SERVED, LOST, SHOP, QUEUE, SLOTS }
enum Slot { CID, ORDER, DONE, PATIENCE, WALK }
const SLOT_COLS := 5

var cash: Dictionary = {}
var queue: Dictionary = {} # Peer-ID -> Array[Dictionary] { "cid", "order", "done", "patience", "walk" }
var rats: Dictionary = {}
var cooldown: Dictionary = {}
var safe_left: Dictionary = {}
## Ratten unterwegs: Opfer -> { "left": Sekunden, "from": Absender (0 = Rattenplage) }
var incoming: Dictionary = {}
## Ratten in der Bude: Opfer -> { "from", "loot": noch zu klauen, "timer" }
var raid: Dictionary = {}
var stolen: Dictionary = {} # Peer-ID -> insgesamt mit Ratten geklaut
# Für den Kassensturz: woher das Geld kam und wohin es ging, cash = sold + tips + stolen - robbed - spent
var sold: Dictionary = {}
var tips: Dictionary = {}
var robbed: Dictionary = {}
var spent: Dictionary = {}
var served: Dictionary = {}
var lost: Dictionary = {}
var shop: Dictionary = {} # Peer-ID -> Index in SHOP_NAMES
var plague := false
var rng := RandomNumberGenerator.new()

var _team_of: Dictionary = {}
var _spawn := 0.0
var _next_cid := 1
var _plague_timer := PLAGUE_EVERY
var _events: Array = []


## ids: Spieler in Budenreihenfolge, team_of: Peer-ID -> Team (leer: solo).
func _init(ids: Array, seed_value: int, team_of: Dictionary = {}, p_plague := false) -> void:
	rng.seed = seed_value
	plague = p_plague
	_team_of = team_of
	var names := range(SHOP_NAMES.size())
	for i in range(names.size() - 1, 0, -1): # mischen mit fester Saat
		var j := rng.randi_range(0, i)
		var swap: int = names[i]
		names[i] = names[j]
		names[j] = swap
	for i in ids.size():
		var id: int = ids[i]
		cash[id] = START_CASH
		queue[id] = []
		rats[id] = 0
		cooldown[id] = 0.0
		safe_left[id] = 0.0
		served[id] = 0
		lost[id] = 0
		for table: Dictionary in [stolen, sold, tips, robbed, spent]:
			table[id] = 0.0
		shop[id] = names[i % names.size()]


static func shop_name(index: int) -> String:
	return SHOP_NAMES[index % SHOP_NAMES.size()]


func has_player(id: int) -> bool:
	return cash.has(id)


func remove_player(id: int) -> void:
	for table: Dictionary in [cash, queue, rats, cooldown, safe_left, incoming, raid, served, lost, stolen, shop,
			sold, tips, robbed, spent]:
		table.erase(id)
	for table: Dictionary in [incoming, raid]:
		for victim: int in table:
			if table[victim]["from"] == id:
				table[victim]["from"] = 0


func rat_cost() -> float:
	return PLAGUE_RAT_COST if plague else RAT_COST


static func is_rush(elapsed: float) -> bool:
	return elapsed >= RUSH.x and elapsed < RUSH.y


func customers_per_second(elapsed: float) -> float:
	return (CUSTOMERS_BASE + CUSTOMERS_PER_STAND * cash.size()) * (RUSH_FACTOR if is_rush(elapsed) else 1.0)


func same_team(a: int, b: int) -> bool:
	return same_team_in(_team_of, a, b)


static func same_team_in(team_of: Dictionary, a: int, b: int) -> bool:
	return team_of.has(a) and team_of.has(b) and team_of[a] == team_of[b]


## Ereignisse seit dem letzten Abholen (Aktionen und step()), für Bild und Meldungen:
## served (id, cid, money, tip), angry (id, cid: falsches Gericht), gone (id, cid: Geduld vorbei),
## flee (id, cid, to: 0 = heim), rats_sent (id = Opfer, from), rats_arrive (id, from), rats_gone (id),
## chase (id: eine Ratte weniger), steal (id = Opfer, from, amount)
func take_events() -> Array:
	var result := _events
	_events = []
	return result


# --- Aktionen der Spieler ----------------------------------------------------------------

## Ein Gericht an den vordersten Kunden. cid: der Kunde, den der Spieler gesehen hat (sonst ist der
## Klick veraltet und zählt nicht). Liefert "" (ungültig), "ok" (ein Haken), "done" (bezahlt) oder
## "wrong" (falsches Gericht, Kunde geht).
func serve(id: int, cid: int, item: int) -> String:
	if not has_player(id) or rats[id] > 0 or item < 0 or item >= ITEM_NAMES.size():
		return ""
	var line: Array = queue[id]
	if line.is_empty() or line[0]["cid"] != cid:
		return ""
	var customer: Dictionary = line[0]
	if customer.get("walk", 0.0) > 0.0:
		return ""
	var order: PackedInt32Array = customer["order"]
	var done: PackedInt32Array = customer["done"]
	if done[item] >= order[item]:
		line.pop_front()
		lost[id] += 1
		_events.append({ "type": "angry", "id": id, "cid": cid })
		return "wrong"
	done[item] += 1
	customer["done"] = done
	if done != order:
		return "ok"
	line.pop_front()
	var tip := tip_for(customer["patience"] / PATIENCE)
	var money := ITEM_PRICE * order_size(order) + tip
	cash[id] += money
	sold[id] += money - tip
	tips[id] += tip
	served[id] += 1
	_events.append({ "type": "served", "id": id, "cid": cid, "money": money, "tip": tip })
	return "done"


static func tip_for(patience_fraction: float) -> float:
	if patience_fraction >= GREEN_FROM:
		return TIP_GREEN
	if patience_fraction >= YELLOW_FROM:
		return TIP_YELLOW
	return 0.0


## 0 grün, 1 gelb, 2 rot (Index in PATIENCE_COLORS).
static func patience_level(fraction: float) -> int:
	return 0 if fraction >= GREEN_FROM else (1 if fraction >= YELLOW_FROM else 2)


static func order_size(order: PackedInt32Array) -> int:
	var count := 0
	for n in order:
		count += n
	return count


## Darf id dem Spieler target gerade Ratten schicken?
func can_send_rats(id: int, target: int) -> bool:
	return has_player(id) and has_player(target) and id != target and cash[id] >= rat_cost() \
			and cooldown[id] <= 0.0 and is_free_of_rats(target) and not same_team(id, target)


func is_free_of_rats(id: int) -> bool:
	return rats[id] <= 0 and safe_left[id] <= 0.0 and not incoming.has(id)


func send_rats(id: int, target: int) -> bool:
	if not can_send_rats(id, target):
		return false
	cash[id] -= rat_cost()
	spent[id] += rat_cost()
	cooldown[id] = RAT_COOLDOWN
	incoming[target] = { "left": RAT_TRAVEL, "from": id }
	_events.append({ "type": "rats_sent", "id": target, "from": id })
	return true


## Eine Ratte wegklicken. Liefert true, wenn eine weg ist.
func chase(id: int) -> bool:
	if not has_player(id) or rats[id] <= 0:
		return false
	rats[id] -= 1
	_events.append({ "type": "chase", "id": id })
	if rats[id] == 0:
		_rats_leave(id)
	return true


func _rats_leave(id: int) -> void:
	rats[id] = 0
	raid.erase(id)
	safe_left[id] = SAFE_TIME
	_events.append({ "type": "rats_gone", "id": id })


# --- Ablauf ------------------------------------------------------------------------------

## Einen Zeitschritt rechnen (Ereignisse holt take_events()).
func step(dt: float, elapsed: float) -> void:
	for id: int in cash:
		cooldown[id] = maxf(0.0, cooldown[id] - dt)
		safe_left[id] = maxf(0.0, safe_left[id] - dt)
		var line: Array = queue[id]
		for i in range(line.size() - 1, -1, -1):
			if line[i].get("walk", 0.0) > 0.0:
				line[i]["walk"] = maxf(0.0, line[i]["walk"] - dt)
				continue
			var rate := WAITING_RATE
			if i == 0:
				rate = RAT_PATIENCE_RATE if rats[id] > 0 else 1.0
			line[i]["patience"] -= dt * rate
			if line[i]["patience"] <= 0.0:
				_events.append({ "type": "gone", "id": id, "cid": line[i]["cid"] })
				line.remove_at(i)
				lost[id] += 1
	for victim: int in raid.keys():
		var r: Dictionary = raid[victim]
		r["timer"] -= dt
		if r["timer"] > 0.0:
			continue
		r["timer"] = maxf(0.0, r["timer"] + RAT_STEAL_EVERY)
		var amount := minf(minf(RAT_STEAL * rats[victim], r["loot"]), maxf(0.0, cash[victim]))
		r["loot"] -= RAT_STEAL * rats[victim]
		if amount > 0.0:
			cash[victim] -= amount
			robbed[victim] += amount
			var from: int = r["from"]
			if has_player(from):
				cash[from] += amount
				stolen[from] += amount
			_events.append({ "type": "steal", "id": victim, "from": from, "amount": amount })
		if r["loot"] <= 0.0:
			_rats_leave(victim)
	for victim: int in incoming.keys(): # nach dem Klauen: frisch angekommene Ratten klauen erst im nächsten Schritt
		incoming[victim]["left"] -= dt
		if incoming[victim]["left"] <= 0.0:
			_rats_arrive(victim, incoming[victim]["from"])
	if plague:
		_plague_timer -= dt
		if _plague_timer <= 0.0:
			_plague_timer += PLAGUE_EVERY
			_wild_rats()
	_spawn += customers_per_second(elapsed) * dt
	while _spawn >= 1.0:
		_spawn -= 1.0
		var id := choose_stand(0)
		if id != 0:
			queue[id].append(_new_customer(elapsed))


func _rats_arrive(victim: int, from: int) -> void:
	incoming.erase(victim)
	rats[victim] = RAT_COUNT
	raid[victim] = { "from": from, "loot": RAT_LOOT, "timer": 0.0 } # der erste Griff in die Kasse sofort
	_events.append({ "type": "rats_arrive", "id": victim, "from": from })
	# Die ganze Schlange flieht und stellt sich woanders an (wo Platz ist), sonst geht sie heim.
	var line: Array = queue[victim]
	while not line.is_empty():
		var customer: Dictionary = line.pop_front()
		var to := choose_stand(victim)
		if to != 0:
			customer["patience"] = PATIENCE
			customer["walk"] = WALK_OVER
			queue[to].append(customer)
		_events.append({ "type": "flee", "id": victim, "cid": customer["cid"], "to": to })


func _wild_rats() -> void:
	var free: Array = []
	var longest := 0
	for id: int in cash:
		if is_free_of_rats(id):
			free.append(id)
			longest = maxi(longest, queue[id].size())
	# lieber dorthin, wo die meisten Kunden warten
	var busy := free.filter(func(id: int) -> bool: return queue[id].size() >= longest)
	if busy.is_empty():
		return
	var victim: int = busy[rng.randi() % busy.size()]
	incoming[victim] = { "left": RAT_TRAVEL, "from": 0 }
	_events.append({ "type": "rats_sent", "id": victim, "from": 0 })


## Ein neuer Kunde wählt eine Bude (0: überall voll, er geht heim). except: diese Bude nicht.
func choose_stand(except: int) -> int:
	var total := 0
	for id: int in cash:
		total += _weight(id, except)
	if total <= 0:
		return 0
	var pick := rng.randi_range(1, total)
	for id: int in cash:
		pick -= _weight(id, except)
		if pick <= 0:
			return id
	return 0


func _weight(id: int, except: int) -> int:
	if id == except or rats[id] > 0:
		return 0
	return MAX_QUEUE - queue[id].size()


## Wie viele Gerichte ein Kunde jetzt will.
func wanted_items(elapsed: float) -> int:
	if elapsed < WARMUP:
		return 1
	if is_rush(elapsed):
		return rng.randi_range(2, 3)
	if elapsed < RUSH.x:
		return rng.randi_range(1, 2)
	return [1, 2, 2, 3][rng.randi() % 4]


func _new_customer(elapsed: float) -> Dictionary:
	var order := PackedInt32Array([0, 0, 0])
	for i in wanted_items(elapsed):
		var item := rng.randi() % order.size()
		if order[item] >= MAX_PER_ITEM:
			item = (item + 1) % order.size()
		order[item] += 1
	_next_cid += 1
	return { "cid": _next_cid - 1, "order": order, "done": PackedInt32Array([0, 0, 0]), "patience": PATIENCE,
			"walk": WALK_IN }


func moneys() -> Dictionary:
	return cash.duplicate()


## Kassensturz: Peer-ID -> [Verkauf, Trinkgeld, Ratten (Beute minus Kosten und Gestohlenes), Kasse].
func sheet() -> Dictionary:
	var result := {}
	for id: int in cash:
		result[id] = [sold[id], tips[id], stolen[id] - robbed[id] - spent[id], cash[id]]
	return result


# --- Zustand für die Clients ---------------------------------------------------------------

static func encode(counts: PackedInt32Array) -> int:
	return counts[0] + 4 * counts[1] + 16 * counts[2]


static func decode(code: int) -> PackedInt32Array:
	@warning_ignore("integer_division")
	return PackedInt32Array([code % 4, (code / 4) % 4, (code / 16) % 4])


## Zustand aller: Peer-ID -> Spalten wie in Col, danach je Platz der Schlange Slot-Spalten (Geduld als
## Anteil 0–1, Restweg in Sekunden).
func books() -> Dictionary:
	var result := {}
	for id: int in cash:
		var line: Array = queue[id]
		var row := PackedFloat32Array([cash[id], rats[id], cooldown[id], safe_left[id],
				incoming[id]["left"] if incoming.has(id) else 0.0, served[id], lost[id], shop[id], line.size()])
		for customer: Dictionary in line:
			row.append_array([customer["cid"], encode(customer["order"]), encode(customer["done"]),
					customer["patience"] / PATIENCE, customer.get("walk", 0.0)])
		result[id] = row
	return result


## Schlange aus einer Zeile von books(): [{ "cid", "order", "done", "patience" (Anteil), "walk" }].
static func line_of(row: PackedFloat32Array) -> Array:
	var result: Array = []
	if row.size() <= Col.QUEUE:
		return result
	for i in int(row[Col.QUEUE]):
		var at: int = Col.SLOTS + i * SLOT_COLS
		if at + SLOT_COLS > row.size():
			break
		result.append({ "cid": int(row[at + Slot.CID]), "order": decode(int(row[at + Slot.ORDER])),
				"done": decode(int(row[at + Slot.DONE])), "patience": row[at + Slot.PATIENCE],
				"walk": row[at + Slot.WALK] })
	return result


## Wohin gehen die Ratten? Zum reichsten Gegner, der gerade keine Ratten hat, keine bekommt und nicht
## geschützt ist (bei Gleichstand die kleinere Peer-ID). 0: keiner.
static func best_rat_target(me: int, books_now: Dictionary, team_of: Dictionary) -> int:
	var best := 0
	var best_cash := -INF
	for id: int in books_now:
		var row: PackedFloat32Array = books_now[id]
		if id == me or same_team_in(team_of, me, id) or row[Col.RATS] > 0.0 or row[Col.SAFE] > 0.0 \
				or row[Col.INCOMING] > 0.0:
			continue
		if row[Col.CASH] > best_cash or (row[Col.CASH] == best_cash and id < best):
			best = id
			best_cash = row[Col.CASH]
	return best
