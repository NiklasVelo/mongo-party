extends Node
## Test der Freilose in den K.-o.-Turnieren (Showdown, Ritterturnier), ohne Fenster (als Szene, weil
## die Spiele die Autoloads brauchen):
##   godot --headless --path . res://tools/freilos_test.tscn
## Spielt ganze Turniere mit 3 bis 12 Spielern durch. Regel: Wer im Minispiel schon ein Freilos hatte,
## bekommt kein weiteres, solange jemand in der Runde weniger Freilose hatte. Mongo Fighters prüft
## dasselbe in mongo_fighters_test.gd (FightRules.pair_up).
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const GAMES := {
	"showdown": preload("res://minigames/showdown/showdown.tscn"),
	"ritterturnier": preload("res://minigames/ritterturnier/ritterturnier.tscn"),
}
const REPEATS := 4

var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	# Kein Probe-Ritt im Ritterturnier
	GameHelp.forget_all()
	GameHelp.mark_seen("ritterturnier")
	for id: String in GAMES:
		for count in range(3, 13):
			for repeat in REPEATS:
				await _play(id, count)
		await _test_leaving(id)
	await _test_nobody_draws()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _start(id: String, count: int, ends: Array) -> Minigame:
	var game: Minigame = GAMES[id].instantiate()
	game.info = MinigameRegistry.get_info(id)
	for peer in range(1, count + 1):
		game.players.append(peer)
	add_child(game)
	game.setup(game.players, [])
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	game.start()
	return game


## Drei Duelle, im ersten geht einer (oder sein Verlierer danach): Alle anderen kommen trotzdem dran.
func _test_leaving(id: String) -> void:
	for during: bool in [true, false]:
		var ends: Array = []
		var game := _start(id, 6, ends)
		var pairs: Array = game._bracket.duplicate()
		var gone: int = pairs[1]
		if not during:
			game._end_duel(pairs[0], pairs[1], "Test")
		var info: Dictionary = NetworkManager.players[gone]
		NetworkManager.players.erase(gone)
		game.on_player_left(gone)
		_check(game._next_round == [pairs[0]], "%s: Gegner kommt nicht weiter, wenn einer geht" % id)
		for k in [2, 4]:
			game._next_duel()
			_check(game._duel == [pairs[k], pairs[k + 1]], "%s: nach dem Weggang %s statt %s" % [id, game._duel, [pairs[k], pairs[k + 1]]])
			game._end_duel(pairs[k], pairs[k + 1], "Test")
		game._next_duel()
		_check(game._tour_round == 2 and game._bracket.size() == 3, "%s: zweite Runde mit %s" % [id, game._bracket])
		NetworkManager.players[gone] = info
		game.free()
		await _frames(1)


## Showdown: Zieht keiner von beiden, geht es nach wenigen Versuchen per Los weiter.
func _test_nobody_draws() -> void:
	var ends: Array = []
	var game := _start("showdown", 2, ends)
	for k in game.MAX_IDLE:
		_check(ends.is_empty() and game._state == game.State.INTRO, "Showdown: Duell endet zu früh")
		game._signal()
		game._nobody_hit()
	_check(game._state == game.State.RESULT and game._next_round.size() == 1, "Showdown: zwei Abwesende blockieren")
	game.free()
	# Einer zieht immer, trifft aber nie: Irgendwann gewinnt er, weil der andere nie gezogen hat
	game = _start("showdown", 2, ends)
	for k in game.MAX_REPEATS + 1:
		_check(game._state == game.State.INTRO, "Showdown: Duell endet zu früh (%d)" % k)
		game._signal()
		game._drawn[1] = 0
		game._nobody_hit()
	_check(game._state == game.State.RESULT and game._next_round == [1], "Showdown: Der einzige Schütze gewinnt nicht")
	game.free()
	await _frames(1)


## Ein ganzes Turnier; jede Runde wird festgehalten, wie sie beginnt (bei ungerader Zahl hat der Letzte
## das Freilos).
func _play(id: String, count: int) -> void:
	var game: Minigame = GAMES[id].instantiate()
	game.info = MinigameRegistry.get_info(id)
	for peer in range(1, count + 1):
		game.players.append(peer)
	add_child(game)
	game.setup(game.players, [])
	var ends: Array = []
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	game.start()
	var rounds: Dictionary = {} # Turnierrunde -> Teilnehmer
	for duel in 3 * count:
		if game.is_ending():
			break
		if not rounds.has(game._tour_round):
			rounds[game._tour_round] = game._bracket.duplicate()
			# Das Freilos der vorigen Runde steht in der Ansage dieses Duells
			var before: Array = rounds.get(game._tour_round - 1, [])
			if before.size() % 2 == 1:
				_check(game._sub_label.text.contains("%s hat ein Freilos." % game.get_player_name(before[-1])),
						"%s mit %d: Freilos nicht angesagt: %s" % [id, count, game._sub_label.text])
		await _frames(1)
		game._end_duel(game._duel[0], game._duel[1], "Test")
		game._next_duel()
	game.finish_now()
	_check(ends.size() == 1, "%s mit %d: Turnier endet nicht" % [id, count])
	var byes: Dictionary = {}
	for round: int in rounds:
		var bracket: Array = rounds[round]
		if bracket.size() % 2 == 0:
			continue
		var lucky: int = bracket[-1]
		var fewest: int = bracket.map(func(p: int) -> int: return byes.get(p, 0)).min()
		_check(int(byes.get(lucky, 0)) == fewest,
				"%s mit %d, Runde %d: Spieler %d bekommt ein weiteres Freilos, obwohl andere weniger hatten (Runde %s, Freilose %s)"
				% [id, count, round, lucky, bracket, byes])
		byes[lucky] = int(byes.get(lucky, 0)) + 1
	game.free()
	await _frames(1)
