extends RefCounted
## Was ein Testbot beim Einkaufen als Nächstes tut. Bekommt den Stand, den auch ein Spieler sieht
## (Rules.state_of), und liefert eine Handlung [Methode, Argumente …] wie die Klicks eines Spielers.
## Getrennt vom Spiel, damit tools/mongo_taktik_balance.gd dieselben Bots tausendfach spielen lassen kann.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Units := Rules.Units


## favorite: Bande, die der Bot am liebsten kauft (leer = keine, nur für die Balance-Messung).
static func next(state: Dictionary, round_index: int, rng: RandomNumberGenerator, favorite := "") -> Array:
	if not state.get("offer", []).is_empty():
		return [&"_rpc_perk", rng.randi_range(0, state["offer"].size() - 1)]
	var scratch := Rules.new([1], 0)
	scratch.round_index = round_index
	var units: Dictionary = state.get("units", {}).duplicate(true)
	scratch.players[1].units = units
	var limit: int = state.get("limit", 0)
	var bench: Array = units.keys().filter(func(uid: int) -> bool: return not Rules.is_board(units[uid][2]))
	var board: Array = units.keys().filter(func(uid: int) -> bool: return Rules.is_board(units[uid][2]))
	var by_value := func(a: int, b: int) -> bool: return value(units[a]) > value(units[b]) or (value(units[a]) == value(units[b]) and a < b)
	bench.sort_custom(by_value)
	board.sort_custom(by_value)
	# 1. Freie Plätze füllen, die stärksten zuerst
	if board.size() < limit and not bench.is_empty():
		return [&"_rpc_move", bench[0], scratch.free_board_slot(1, Rules.is_melee(units[bench[0]][0]))]
	# 2. Tauschen, wenn die Aufstellung dadurch besser wird (Sterne, Preis, Banden)
	var now := _team_value(units, board, favorite)
	var best_gain := 0.4
	var swap: Array = []
	for new_uid: int in bench:
		for old_uid: int in board:
			var gain := _team_value(units, board.filter(func(uid: int) -> bool: return uid != old_uid) + [new_uid], favorite) - now
			if gain > best_gain:
				best_gain = gain
				swap = [&"_rpc_move", new_uid, units[old_uid][2]]
	if not swap.is_empty():
		return swap
	# 3. Den Stärksten aufs Kraftfeld
	var boost: int = state.get("boost", -1)
	if boost >= 0 and not board.is_empty() and units[board[0]][2] != boost:
		return [&"_rpc_move", board[0], boost]
	# 4. Kaufen: am liebsten, was er schon hat (für Sterne) oder was eine Bande voller macht
	var gold: int = state.get("gold", 0)
	var shop: Array = state.get("shop", [])
	var types: Array = units.values().map(func(unit: Array) -> String: return unit[0])
	var counts := Units.band_counts(types)
	var pick := -1
	var pick_score := -INF
	for i in shop.size():
		var type: String = shop[i]
		if type == "" or Rules.COSTS[type] > gold:
			continue
		var same := scratch.count_of(1, type, 1)
		if scratch.free_bench_slot(1) < 0 and same < 2:
			continue
		var band := Units.band_of(type)
		var score: float = same + rng.randf() * 0.8 + Rules.COSTS[type] * 0.1
		if not types.has(type) and band != "" and counts[band] > 0:
			score += 0.6
		if favorite != "" and (band == favorite or type == Units.JOKER):
			score += 2.0
		if score > pick_score:
			pick = i
			pick_score = score
	if pick >= 0:
		return [&"_rpc_buy", pick]
	if gold >= 3 and rng.randf() < 0.75:
		return [&"_rpc_reroll"]
	return [&"_rpc_ready", true]


static func value(unit: Array) -> float:
	return (1.5 + Rules.COSTS[unit[0]]) * Rules.STAR_FACTOR[unit[1] - 1]


static func _team_value(units: Dictionary, uids: Array, favorite: String) -> float:
	var total := 0.0
	var types: Array = []
	for uid: int in uids:
		total += value(units[uid])
		types.append(units[uid][0])
	var counts := Units.band_counts(types)
	for band: String in counts:
		total += [0.0, 0.0, 2.0, 4.0][counts[band]] * (2.0 if band == favorite else 1.0)
	return total
