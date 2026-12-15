extends RefCounted
## Regeln von Mongo-Taktik ohne Netz und Anzeige: Einheiten, Laden, Bank, Brett und Verschmelzen.
## Der Kampf selbst steht in taktik_battle.gd. Maßgeblich ist nur der Server; die Clients bekommen
## ihren Stand als Wörterbuch (state_of) und zeigen ihn an.
##
## Plätze (slot): 0 … BENCH - 1 = Bank, BOARD_BASE + Reihe * COLS + Spalte = Brett.
## Reihe 0 ist die vorderste (zur Mitte hin), Spalte 0 die linke.
##
## Die Einheiten sind die Champions aus der Liga der Mongos (Werte und Fähigkeiten werden nur
## gelesen) und ein einfacher Mongo-Rekrut in Khaki.

const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const ChampionDef := preload("res://minigames/liga_der_mongos/moba/champion_def.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

const ROUNDS := 3
const COLS := 7
const ROWS := 3
const BENCH := 7
const BOARD_BASE := 100
const SHOP_SIZE := 5
const REROLL_COST := 1
const MAX_STAR := 3
## Gold zu Beginn jeder Runde (kommt zum Rest dazu) und Helden, die aufs Brett dürfen.
const GOLD_PER_ROUND: Array[int] = [10, 9, 11]
const BOARD_LIMIT: Array[int] = [3, 4, 5]
## Werte eines Helden je Stern (★, ★★, ★★★).
const STAR_FACTOR: Array[float] = [1.0, 1.8, 3.2]

## Alle Einheiten in fester Reihenfolge (auf allen Rechnern gleich).
const UNIT_TYPES: Array[String] = ["rekrut", "saebel", "pflaster", "brocken", "schleuder", "zunder"]
const COSTS := { "rekrut": 1, "saebel": 2, "pflaster": 2, "brocken": 3, "schleuder": 3, "zunder": 3 }
## Wie oft eine Einheit im Laden auftaucht (Gewicht).
const WEIGHTS := { "rekrut": 4, "saebel": 3, "pflaster": 3, "brocken": 2, "schleuder": 2, "zunder": 2 }

## Was die Fähigkeit (R) auf dem Brett tut; die Texte der Liga sprechen von Maus und Zielen.
const SIGNATURE_TEXT := {
	"rekrut": "Kopfnuss: Schaden am Ziel, betäubt es 1 Sekunde.",
	"saebel": "Richtspruch: großer Schaden am Ziel, noch mehr, wenn es kaum Leben hat.",
	"pflaster": "Hymne: heilt alle Verbündeten in der Nähe und macht sie schneller.",
	"brocken": "Lawine: springt zum Ziel, Schaden und Rückstoß im Umkreis.",
	"schleuder": "Riesenkiesel: großer Schaden am Ziel, betäubt es 1 Sekunde.",
	"zunder": "Meteor: sehr großer Schaden um das Ziel herum.",
}

static var _rekrut: ChampionDef


## Ein Spieler: Gold, Laden und Einheiten { uid: [Typ, Stern, Platz] }.
class Player:
	var gold := 0
	var shop: Array[String] = []
	var units: Dictionary = {}
	var ready := false


var players: Dictionary = {} # Spieler-ID -> Player
var rng := RandomNumberGenerator.new()
var round_index := -1
var _next_uid := 1


func _init(ids: Array, seed_value: int) -> void:
	rng.seed = seed_value
	for id in ids:
		players[id] = Player.new()


# --- Einheiten ---------------------------------------------------------------------------

## Beschreibung einer Einheit (ChampionDef der Liga, der Rekrut ist eine eigene).
static func def_of(type: String) -> ChampionDef:
	if type == "rekrut":
		if _rekrut == null:
			_rekrut = _make_rekrut()
		return _rekrut
	return Champions.get_def(type)


## Die Fähigkeit, die eine Einheit mit voller Mana wirkt: die stärkste (R) des Champions.
static func signature(type: String) -> AbilityDef:
	return def_of(type).abilities[3]


static func is_melee(type: String) -> bool:
	return def_of(type).attack_range < 4.0


static func sell_value(type: String, star: int) -> int:
	return COSTS[type] * int(pow(3, star - 1))


static func stars(star: int) -> String:
	return "★".repeat(star)


static func _make_rekrut() -> ChampionDef:
	var c := ChampionDef.new()
	c.id = "rekrut"
	c.display_name = "Rekrut"
	c.role = "Mongo"
	c.description = "Ein ganz normaler Mongo mit viel Mut und wenig Plan."
	c.color = Color(0.72, 0.62, 0.4) # khaki: deutlich anders als Brocken (graublau)
	c.max_health = 560.0
	c.armor = 15.0
	c.move_speed = 1.0
	c.attack_damage = 34.0
	c.attack_range = 2.4
	c.attack_interval = 0.9
	var punch: AbilityDef = AbilityDef.build("Kopfnuss", "Eine kräftige Kopfnuss: Schaden und 1 Sekunde betäubt.",
			AbilityDef.Targeting.UNIT, { "cooldown": 1.0, "range": 3.0, "damage": 110.0, "stun_time": 1.0,
			"color": Color(1.0, 0.9, 0.6) })
	c.abilities = [punch, punch, punch, punch]
	return c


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
	for id: int in players:
		var p: Player = players[id]
		p.gold += GOLD_PER_ROUND[index]
		p.ready = false
		roll_shop(id)


func board_limit() -> int:
	return BOARD_LIMIT[clampi(round_index, 0, ROUNDS - 1)]


func roll_shop(id: int) -> void:
	var p: Player = players[id]
	p.shop.clear()
	for i in SHOP_SIZE:
		p.shop.append(random_type())


func random_type() -> String:
	var total := 0
	for type in UNIT_TYPES:
		total += WEIGHTS[type]
	var pick := rng.randi_range(1, total)
	for type in UNIT_TYPES:
		pick -= WEIGHTS[type]
		if pick <= 0:
			return type
	return UNIT_TYPES[0]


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
	var slot := free_bench_slot(id)
	if slot < 0:
		if count_of(id, type, 1) < 2:
			return 0
		slot = BENCH # vorübergehend, wird gleich verschmolzen
	p.gold -= COSTS[type]
	p.shop[index] = ""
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
	if is_board(slot) and not is_board(from) and other == 0 and board_count(id) >= board_limit():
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
		if board_count(id) >= board_limit():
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
		var col: int = [3, 2, 4, 1, 5][i]
		result.append([-(i + 1), type, star, col, 0 if is_melee(type) else 2])
	return result


## Stand eines Spielers für seinen Client.
func state_of(id: int) -> Dictionary:
	var p: Player = players.get(id)
	if p == null:
		return {}
	return { "gold": p.gold, "shop": p.shop.duplicate(), "units": p.units.duplicate(true), "ready": p.ready,
			"limit": board_limit() }
