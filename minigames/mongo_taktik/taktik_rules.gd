extends RefCounted
## Regeln von Mongo-Taktik ohne Netz und Anzeige: Einheiten, Laden, Bank, Brett und Verschmelzen.
## Der Kampf selbst steht in taktik_battle.gd. Maßgeblich ist nur der Server; die Clients bekommen
## ihren Stand als Wörterbuch (state_of) und zeigen ihn an.
##
## Plätze (slot): 0 … BENCH - 1 = Bank, BOARD_BASE + Reihe * COLS + Spalte = Brett.
## Reihe 0 ist die vorderste (zur Mitte hin), Spalte 0 die linke.
##
## Die Einheiten sind die Champions aus der Liga der Mongos (Werte und Fähigkeiten werden nur
## gelesen) und die eigenen aus taktik_units.gd. Je drei bilden eine Bande mit einem Bonus für alle.
## Vor Runde 2 und 3 sucht sich jeder ein Fundstück aus (taktik_perks.gd). Auf dem Kraftfeld
## (boost_slot, jede Runde woanders, für alle gleich) ist ein Held stärker.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

const Units := preload("res://minigames/mongo_taktik/taktik_units.gd")
const Perks := preload("res://minigames/mongo_taktik/taktik_perks.gd")

const ROUNDS := 3
const COLS := 7
const ROWS := 3
const BENCH := 7
const BOARD_BASE := 100
const SHOP_SIZE := 5
const REROLL_COST := 1
const MAX_STAR := 3
## Gold zu Beginn jeder Runde (kommt zum Rest dazu) und Helden, die aufs Brett dürfen.
const GOLD_PER_ROUND: Array[int] = [12, 11, 13]
const BOARD_LIMIT: Array[int] = [4, 5, 6]
## Werte eines Helden je Stern (★, ★★, ★★★).
const STAR_FACTOR: Array[float] = [1.0, 1.8, 3.2]

## Fundstücke, aus denen man wählt.
const OFFER_SIZE := 3
## Das Kraftfeld: so viel mehr Leben, Angriffs- und Fähigkeitsschaden.
const BOOST := 1.3

## Alle Einheiten in fester Reihenfolge (auf allen Rechnern gleich).
const UNIT_TYPES: Array[String] = ["rekrut", "trommler", "knallkopf", "volta", "saebel", "pflaster", "angler", "frosti",
		"brocken", "schleuder", "zunder", "tueftler", "gaukler"]
const COSTS := { "rekrut": 1, "trommler": 1, "knallkopf": 1, "volta": 1, "saebel": 2, "pflaster": 2, "angler": 2,
		"frosti": 2, "brocken": 3, "schleuder": 3, "zunder": 3, "tueftler": 3, "gaukler": 4 }
## Wie oft eine Einheit im Laden auftaucht (Gewicht), je Preis.
const WEIGHTS := { 1: 4, 2: 3, 3: 2, 4: 1 }

## Was die Fähigkeit (R) auf dem Brett tut; die Texte der Liga sprechen von Maus und Zielen.
const SIGNATURE_TEXT := { # loc
	"rekrut": "Kopfnuss: Schaden am Ziel, betäubt es 1 Sekunde.",
	"saebel": "Richtspruch: großer Schaden am Ziel, noch mehr, wenn es kaum Leben hat.",
	"pflaster": "Hymne: heilt alle Verbündeten in der Nähe und macht sie schneller.",
	"brocken": "Lawine: springt zum Ziel, Schaden und Rückstoß im Umkreis.",
	"schleuder": "Riesenkiesel: großer Schaden am Ziel, betäubt es 1 Sekunde.",
	"zunder": "Meteor: sehr großer Schaden um das Ziel herum.",
	"trommler": "Trommelwirbel: Verbündete in der Nähe sind 5 Sekunden lang schneller, auch beim Angreifen.",
	"knallkopf": "Rumms: Schaden an allen Gegnern ringsum. Knallt auch, wenn er umfällt.",
	"volta": "Kettenblitz: Schaden am Ziel, springt auf bis zu 3 weitere Gegner über.",
	"angler": "Angelhaken: zieht den hintersten Gegner zu sich, Schaden und betäubt.",
	"frosti": "Eiszeit: friert das Ziel und alle daneben 1,5 Sekunden ein.",
	"tueftler": "Blechkumpel: baut einen Roboter, der mitkämpft. Steht er noch, wird er repariert und stärker.",
	"gaukler": "Hokuspokus: verwandelt den stärksten Gegner 2,5 Sekunden lang in ein Huhn.",
	"blechkumpel": "Blechschaden: Schaden am Ziel.",
}


## Ein Spieler: Gold, Laden und Einheiten { uid: [Typ, Stern, Platz] }.
class Player:
	var gold := 0
	var shop: Array[String] = []
	var units: Dictionary = {}
	var ready := false
	## Fundstücke zur Auswahl (leer = nichts zu wählen) und die schon gewählten
	var offer: Array[String] = []
	var perks: Array[String] = []


var players: Dictionary = {} # Spieler-ID -> Player
var rng := RandomNumberGenerator.new()
var round_index := -1
## Brettplatz des Kraftfelds in dieser Runde (-1 = keins)
var boost_slot := -1
var _next_uid := 1


func _init(ids: Array, seed_value: int) -> void:
	rng.seed = seed_value
	for id in ids:
		players[id] = Player.new()


# --- Einheiten ---------------------------------------------------------------------------

## Beschreibung einer Einheit (ChampionDef der Liga oder aus taktik_units.gd).
static func def_of(type: String) -> ChampionDef:
	var own := Units.get_def(type)
	return own if own else Champions.get_def(type)


## Die Fähigkeit, die eine Einheit mit voller Mana wirkt: die stärkste (R) des Champions.
static func signature(type: String) -> AbilityDef:
	return def_of(type).abilities[3]


static func is_melee(type: String) -> bool:
	return def_of(type).attack_range < 4.0


static func sell_value(type: String, star: int) -> int:
	return COSTS[type] * int(pow(3, star - 1))


static func stars(star: int) -> String:
	return "★".repeat(star)


static func is_board(slot: int) -> bool:
	return slot >= BOARD_BASE and slot < BOARD_BASE + COLS * ROWS


static func board_slot(col: int, row: int) -> int:
	return BOARD_BASE + row * COLS + col


static func slot_col(slot: int) -> int:
	return (slot - BOARD_BASE) % COLS


static func slot_row(slot: int) -> int:
	return (slot - BOARD_BASE) / COLS


static func valid_slot(slot: int) -> bool:
	return (slot >= 0 and slot < BENCH) or is_board(slot)


# --- Runden und Laden ----------------------------------------------------------------------

func start_round(index: int) -> void:
	round_index = index
	boost_slot = board_slot(rng.randi_range(1, COLS - 2), rng.randi_range(0, ROWS - 1))
	for id: int in players:
		var p: Player = players[id]
		p.gold += GOLD_PER_ROUND[index]
		p.ready = false
		p.offer = _make_offer(p) if index > 0 else ([] as Array[String])
		roll_shop(id)


## Wie viele Helden aufs Brett dürfen (mit Klappstuhl einer mehr).
func board_limit(id := 0) -> int:
	var limit := BOARD_LIMIT[clampi(round_index, 0, ROUNDS - 1)]
	var p: Player = players.get(id)
	return limit + int(p != null and p.perks.has("stuhl"))


## Fünf zufällige Karten. Hat man schon Helden, ist mindestens eine Karte einer davon („Stammkunde“):
## Bei 13 Einheiten käme man sonst kaum zu drei gleichen.
func roll_shop(id: int) -> void:
	var p: Player = players[id]
	p.shop.clear()
	for i in SHOP_SIZE:
		p.shop.append(random_type())
	var owned: Array[String] = []
	for unit: Array in p.units.values():
		if unit[1] < MAX_STAR and not owned.has(unit[0]):
			owned.append(unit[0])
	if not owned.is_empty() and not p.shop.any(func(type: String) -> bool: return owned.has(type)):
		p.shop[rng.randi_range(0, SHOP_SIZE - 1)] = owned[rng.randi_range(0, owned.size() - 1)]


func random_type() -> String:
	var total := 0
	for type in UNIT_TYPES:
		total += WEIGHTS[COSTS[type]]
	var pick := rng.randi_range(1, total)
	for type in UNIT_TYPES:
		pick -= WEIGHTS[COSTS[type]]
		if pick <= 0:
			return type
	return UNIT_TYPES[0]


# --- Fundstücke ----------------------------------------------------------------------------

func _make_offer(p: Player) -> Array[String]:
	var left: Array = Perks.ALL.keys().filter(func(perk: String) -> bool: return not p.perks.has(perk))
	var offer: Array[String] = []
	while offer.size() < OFFER_SIZE:
		offer.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return offer


## Nimmt das Fundstück an Stelle index der Auswahl.
func choose_perk(id: int, index: int) -> bool:
	var p: Player = players.get(id)
	if p == null or index < 0 or index >= p.offer.size():
		return false
	var perk := p.offer[index]
	p.offer.clear()
	p.perks.append(perk)
	if perk == "schwein":
		p.gold += Perks.PIG_GOLD
	elif perk == "kopierer":
		_copy_unit(id)
	return true


## Wer sich nicht entscheidet, bekommt eins aus der Auswahl (bei „Bereit“ oder zum Kampfbeginn).
func settle_perk(id: int) -> void:
	var p: Player = players.get(id)
	if p and not p.offer.is_empty():
		choose_perk(id, rng.randi_range(0, p.offer.size() - 1))


## Kopierer: am liebsten ein Paar vollmachen, sonst den teuersten Helden mit einem Stern. Geht das nicht
## (kein Held, Bank voll), gibt es Gold.
func _copy_unit(id: int) -> void:
	var p: Player = players[id]
	var best := ""
	var best_score := 0
	for unit: Array in p.units.values():
		if unit[1] == 1:
			var score: int = COSTS[unit[0]] + (10 if count_of(id, unit[0], 1) == 2 else 0)
			if score > best_score:
				best = unit[0]
				best_score = score
	if best == "" or _add_unit(id, best) == 0:
		p.gold += Perks.COPY_GOLD


func reroll(id: int) -> bool:
	var p: Player = players.get(id)
	if p == null or p.gold < REROLL_COST:
		return false
	p.gold -= REROLL_COST
	roll_shop(id)
	return true


## Kauft die Karte an Stelle index. Ist die Bank voll, geht es nur, wenn der Kauf drei gleiche
## vollmacht (die verschmelzen sofort). Ergebnis: uid der Einheit (nach Verschmelzen) oder 0.
func buy(id: int, index: int) -> int:
	var p: Player = players.get(id)
	if p == null or index < 0 or index >= p.shop.size() or p.shop[index] == "":
		return 0
	var type := p.shop[index]
	if p.gold < COSTS[type]:
		return 0
	var result := _add_unit(id, type)
	if result != 0:
		p.gold -= COSTS[type]
		p.shop[index] = ""
	return result


## Neue Einheit mit einem Stern auf die Bank (verschmilzt gleich, wenn es geht). 0 = kein Platz.
func _add_unit(id: int, type: String) -> int:
	var p: Player = players[id]
	var slot := free_bench_slot(id)
	if slot < 0:
		if count_of(id, type, 1) < 2:
			return 0
		slot = BENCH # vorübergehend, wird gleich verschmolzen
	var uid := _next_uid
	_next_uid += 1
	p.units[uid] = [type, 1, slot]
	return merge(id, uid)


func sell(id: int, uid: int) -> int:
	var p: Player = players.get(id)
	if p == null or not p.units.has(uid):
		return 0
	var unit: Array = p.units[uid]
	var value := sell_value(unit[0], unit[1])
	p.gold += value
	p.units.erase(uid)
	return value


## Setzt eine Einheit auf einen Platz; steht dort schon eine, tauschen beide.
func move(id: int, uid: int, slot: int) -> bool:
	var p: Player = players.get(id)
	if p == null or not p.units.has(uid) or not valid_slot(slot):
		return false
	var unit: Array = p.units[uid]
	var from: int = unit[2]
	if from == slot:
		return true
	var other := unit_at(id, slot)
	# Von der Bank neu aufs Brett nur, solange noch Platz ist (ein Tausch ändert die Zahl nicht)
	if is_board(slot) and not is_board(from) and other == 0 and board_count(id) >= board_limit(id):
		return false
	unit[2] = slot
	if other != 0:
		p.units[other][2] = from
	return true


func unit_at(id: int, slot: int) -> int:
	var p: Player = players.get(id)
	if p == null:
		return 0
	for uid: int in p.units:
		if p.units[uid][2] == slot:
			return uid
	return 0


func free_bench_slot(id: int) -> int:
	for slot in BENCH:
		if unit_at(id, slot) == 0:
			return slot
	return -1


func board_count(id: int) -> int:
	var p: Player = players.get(id)
	if p == null:
		return 0
	return p.units.values().filter(func(u: Array) -> bool: return is_board(u[2])).size()


func count_of(id: int, type: String, star: int) -> int:
	var p: Player = players[id]
	return p.units.values().filter(func(u: Array) -> bool: return u[0] == type and u[1] == star).size()


## Drei gleiche Einheiten mit gleichem Stern werden eine mit einem Stern mehr. Die Einheit bleibt
## dort, wo die erste der drei stand (Brett vor Bank). Ergebnis: uid der Einheit, zu der `uid`
## geworden ist.
func merge(id: int, uid: int) -> int:
	var p: Player = players[id]
	var result := uid
	var changed := true
	while changed:
		changed = false
		var unit: Array = p.units[result]
		if unit[1] >= MAX_STAR:
			break
		var same: Array = p.units.keys().filter(func(other: int) -> bool:
			return p.units[other][0] == unit[0] and p.units[other][1] == unit[1])
		if same.size() < 3:
			break
		same.sort_custom(func(a: int, b: int) -> bool:
			return _slot_order(p.units[a][2]) < _slot_order(p.units[b][2]))
		var keep: int = same[0]
		for other: int in same.slice(1, 3):
			p.units.erase(other)
		p.units[keep][1] += 1
		result = keep
		changed = true
	if p.units[result][2] >= BENCH and not is_board(p.units[result][2]):
		p.units[result][2] = free_bench_slot(id)
	return result


## Brett zuerst, dann Bank, vorübergehende Plätze zuletzt.
func _slot_order(slot: int) -> int:
	return slot - BOARD_BASE if is_board(slot) else 1000 + slot


## Vor dem Kampf: freie Brettplätze mit Einheiten von der Bank füllen (Nahkämpfer vorn).
func auto_fill(id: int) -> void:
	var p: Player = players.get(id)
	if p == null:
		return
	for slot in BENCH:
		if board_count(id) >= board_limit(id):
			return
		var uid := unit_at(id, slot)
		if uid == 0:
			continue
		var target := free_board_slot(id, is_melee(p.units[uid][0]))
		if target >= 0:
			p.units[uid][2] = target


## Ein freier Brettplatz, möglichst mittig; Nahkämpfer vorn, Fernkämpfer hinten.
func free_board_slot(id: int, front: bool) -> int:
	var rows := [0, 1, 2] if front else [2, 1, 0]
	for row: int in rows:
		for col: int in [3, 2, 4, 1, 5, 0, 6]:
			if unit_at(id, board_slot(col, row)) == 0:
				return board_slot(col, row)
	return -1


## Die Einheiten auf dem Brett für den Kampf: [[uid, Typ, Stern, Spalte, Reihe], …]
func board_units(id: int) -> Array:
	var result: Array = []
	var p: Player = players.get(id)
	if p == null:
		return result
	var uids: Array = p.units.keys()
	uids.sort()
	for uid: int in uids:
		var unit: Array = p.units[uid]
		if is_board(unit[2]):
			result.append([uid, unit[0], unit[1], slot_col(unit[2]), slot_row(unit[2])])
	return result


## Eine Computer-Mannschaft („Wilde Mongos“) für den, der in einer Runde keinen Gegner hat.
func cpu_units(index: int) -> Array:
	var result: Array = []
	var count := BOARD_LIMIT[index]
	for i in count:
		var type := random_type()
		var star := 2 if index == ROUNDS - 1 and i == 0 else 1
		var col: int = [3, 2, 4, 1, 5, 0, 6][i]
		result.append([-(i + 1), type, star, col, 0 if is_melee(type) else 2])
	return result


## Verschiedene Helden je Bande auf dem Brett eines Spielers ({ uid: [Typ, Stern, Platz] }).
static func bands_on_board(units: Dictionary) -> Dictionary:
	var types: Array = []
	for unit: Array in units.values():
		if is_board(unit[2]):
			types.append(unit[0])
	return Units.band_counts(types)


## Stand eines Spielers für seinen Client.
func state_of(id: int) -> Dictionary:
	var p: Player = players.get(id)
	if p == null:
		return {}
	return { "gold": p.gold, "shop": p.shop.duplicate(), "units": p.units.duplicate(true), "ready": p.ready,
			"limit": board_limit(id), "offer": p.offer.duplicate(), "perks": p.perks.duplicate(), "boost": boost_slot }
