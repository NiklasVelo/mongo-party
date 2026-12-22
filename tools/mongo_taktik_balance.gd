extends SceneTree
## Misst die Balance von Mongo-Taktik mit vielen Bot-Partien ohne Netz und Anzeige (kein Test, nur Zahlen):
##   godot --headless --path . --script tools/mongo_taktik_balance.gd -- [PARTIEN [SAAT]]
## Je Partie 6 Bots, drei Runden. Zwei Durchgänge: normale Bots (Siegquote je Einheit, Bande und
## Fundstück, Kampfdauer) und Bots mit Lieblingsbande (Siegquote der Strategien gegeneinander).

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")
const Bot := preload("res://minigames/mongo_taktik/taktik_bot.gd")
const PLAYERS := 6

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 400
	var first := int(args[1]) if args.size() > 1 else 1
	_rng.seed = first
	_measure(games, first, false)
	_measure(games, first + 100000, true)
	quit()


func _measure(games: int, first: int, styles: bool) -> void:
	var units := {}
	var bands := {}
	var perks := {}
	var style := {}
	var damage := {}
	var times: Array = [[], [], []]
	var stars := [0, 0, 0]
	var gold_left := 0
	var longest_sum := 0.0
	for g in games:
		var ids := range(1, PLAYERS + 1)
		var favorites := {}
		for id: int in ids:
			favorites[id] = ([""] + Rules.Units.BANDS + [""])[(id + g) % 6] if styles else ""
		var rules := Rules.new(ids, first + g)
		for r in Rules.ROUNDS:
			rules.start_round(r)
			for id: int in ids:
				shop(rules, id, r, favorites[id])
				gold_left += rules.players[id].gold if r == Rules.ROUNDS - 1 else 0
			for i in range(ids.size() - 1, 0, -1):
				var j := _rng.randi_range(0, i)
				var swap: int = ids[i]
				ids[i] = ids[j]
				ids[j] = swap
			var longest := 0.0
			for i in range(0, PLAYERS, 2):
				var pair := [ids[i], ids[i + 1]]
				var battle := Battle.new(rules.board_units(pair[0]), rules.board_units(pair[1]), rules.players[pair[0]].perks,
						rules.players[pair[1]].perks, rules.boost_slot)
				while not battle.is_done():
					battle.step()
				times[r].append(battle.time)
				longest = maxf(longest, battle.time)
				for side in 2:
					var score := 0.5 if battle.winner() == 2 else float(battle.winner() == side)
					var p: Rules.Player = rules.players[pair[side]]
					var counts := Rules.bands_on_board(p.units)
					for band: String in counts:
						if counts[band] >= 2:
							_count(bands, "%s %d" % [band, counts[band]], score)
					for perk in p.perks:
						_count(perks, perk, score)
					_count(style, favorites[pair[side]] if favorites[pair[side]] != "" else "gemischt", score)
					for unit: Array in p.units.values():
						if Rules.is_board(unit[2]):
							stars[unit[1] - 1] += 1
							_count(units, unit[0], score)
							if unit[1] == 2:
								_count(units, unit[0] + " ★★", score)
				for u in battle.units:
					if u.type != Rules.Units.ROBOT:
						_count(damage, "%s %d" % [u.type, u.star], u.done)
			longest_sum += longest
	print("\n== %d Partien, %s ==" % [games, "Bots mit Lieblingsbande" if styles else "normale Bots"])
	if styles:
		_table("Strategie", style)
		return
	_table("Einheit", units)
	_table("Bande", bands)
	_table("Fundstück", perks)
	for r in times.size():
		times[r].sort()
		var total := 0.0
		for t: float in times[r]:
			total += t
		print("Runde %d: Kampf im Mittel %.1f s, 95 %% unter %.1f s, längster %.1f s" % [r + 1, total / times[r].size(),
				times[r][int(times[r].size() * 0.95)], times[r].back()])
	print("Kampfzeit je Partie (immer der längste Kampf): %.1f s; Sterne auf dem Brett: %s; Gold übrig: %.1f" % [
			longest_sum / games, stars, gold_left / float(games * PLAYERS)])


## Ein Bot kauft ein, bis er „Bereit“ drückt.
func shop(rules: Rules, id: int, r: int, favorite: String) -> void:
	for step in 200:
		var action := Bot.next(rules.state_of(id), r, _rng, favorite)
		match action[0]:
			&"_rpc_perk": rules.choose_perk(id, action[1])
			&"_rpc_buy": rules.buy(id, action[1])
			&"_rpc_move": rules.move(id, action[1], action[2])
			&"_rpc_reroll": rules.reroll(id)
			_: break
		if step == 199:
			print("Bot hört nicht auf: ", action, rules.state_of(id))


func _count(table: Dictionary, key: String, value: float) -> void:
	var entry: Array = table.get_or_add(key, [0.0, 0])
	entry[0] += value
	entry[1] += 1


func _table(title: String, table: Dictionary) -> void:
	var keys := table.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return table[a][0] / table[a][1] > table[b][0] / table[b][1])
	print(title, ":")
	for key: String in keys:
		print("  %-16s %5.1f %%  (%d)" % [key, 100.0 * table[key][0] / table[key][1], table[key][1]])
