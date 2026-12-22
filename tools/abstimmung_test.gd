extends Node
## Test der Abstimmung mit gewichteter Auslosung (core/vote_draw.gd, GameManager Phase VOTE, ui/vote_screen.gd):
##   godot --headless --path . res://tools/abstimmung_test.tscn
## Endet mit 0 (alles gut) oder 1.

const VoteDraw := preload("res://core/vote_draw.gd")
const VoteScreen := preload("res://ui/vote_screen.gd")
const AccountReporter := preload("res://core/account/account_reporter.gd")
const OPTIONS := ["sumo_ring", "kartrennen", "tasten_duell"]
const DRAWS := 9000


class FakeReporter extends AccountReporter:
	var sent: Array = []

	func send(path: String, body: Dictionary) -> void:
		sent.append([path, body])


var _failed := 0
var _checks := 0
var _reporter := FakeReporter.new()


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	GameManager.set_process(false) # die Phasen schaltet nur der Test weiter
	get_window().size = Vector2i(1280, 720)
	add_child(_reporter)
	_test_odds()
	_test_path()
	_test_server()
	_test_leave_and_join()
	await _test_screens()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Anteil der Gewinne je Karte über viele Auslosungen mit fester Saat.
func _shares(counts: Array[int]) -> Array[float]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2771
	var wins: Array[int] = []
	wins.resize(counts.size())
	wins.fill(0)
	for i in DRAWS:
		wins[VoteDraw.pick(counts, rng)] += 1
	var result: Array[float] = []
	for n in wins:
		result.append(float(n) / DRAWS)
	return result


func _test_odds() -> void:
	var shares := _shares([2, 1, 0])
	print("2:1:0 -> ", shares)
	_check(absf(shares[0] - 2.0 / 3.0) < 0.02 and absf(shares[1] - 1.0 / 3.0) < 0.02, "2:1 gewinnt nicht 2/3 zu 1/3")
	_check(shares[2] == 0.0, "Minispiel ohne Stimme hat gewonnen")
	shares = _shares([0, 0, 0])
	print("0:0:0 -> ", shares)
	for share in shares:
		_check(absf(share - 1.0 / 3.0) < 0.02, "ohne Stimmen nicht gleich verteilt")
	_check(_shares([0, 4, 0]) == [0.0, 1.0, 0.0], "einstimmig gewählt, aber nicht immer gewonnen")
	shares = _shares([1, 0, 11])
	_check(absf(shares[0] - 1.0 / 12.0) < 0.02 and shares[1] == 0.0, "1:0:11 falsch verteilt")
	_check(VoteDraw.chances([2, 1, 0]) == [2.0 / 3.0, 1.0 / 3.0, 0.0], "Anzeige der Chancen bei 2:1")
	_check(VoteDraw.chances([0, 0, 0]) == [1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0], "Anzeige der Chancen ohne Stimmen")


## Das Licht läuft nur über Karten, die gewinnen können, und bleibt auf dem Gewinner stehen.
func _test_path() -> void:
	for list: Array in [[2, 1, 0], [1, 0, 3], [1, 1, 1], [0, 0, 0], [0, 5, 7]]:
		var votes: Array[int] = []
		votes.assign(list)
		var cards := VoteDraw.candidates(votes)
		for winner in cards:
			for first in cards.size():
				var path := VoteDraw.path(votes, winner, first)
				_check(path[-1] == winner and path[0] == cards[first], "Weg des Lichts %s" % [path])
				_check(path.all(func(i: int) -> bool: return cards.has(i)), "Licht auf einer Karte ohne Chance")
				_check(path.size() > VoteDraw.MIN_HOPS and path.size() <= VoteDraw.MIN_HOPS + cards.size(), "Länge des Wegs")
				for i in path.size() - 1:
					_check(path[i] != path[i + 1], "Licht bleibt unterwegs stehen")
	var last := 0
	for i in 101:
		var hop := VoteDraw.hop_at(i / 100.0, 14)
		_check(hop >= last and hop - last <= 1 and hop < 14, "Licht springt zurück oder überspringt Karten")
		last = hop
	_check(VoteDraw.hop_at(0.0, 14) == 0 and last == 13, "Anfang und Ende des Wegs")


func _open_vote(players: int) -> void:
	NetworkManager.players.clear()
	NetworkManager._accounts.clear()
	NetworkManager._last_requests.clear()
	for id in range(1, players + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
		NetworkManager._accounts[id] = "konto%d" % id
	GameManager.vote = { "options": OPTIONS.duplicate(), "votes": {}, "winner": -1, "first": 0 }
	GameManager._set_phase(GameManager.Phase.VOTE)


func _test_server() -> void:
	var old: Node = PlayerProfiles._reporter
	PlayerProfiles._reporter = _reporter
	Account._server_key = "test"
	GameManager._vote_rng.seed = 7
	var wins := [0, 0, 0]
	for i in 300:
		_open_vote(3)
		_reporter.sent.clear()
		GameManager._server_vote(1, 0)
		GameManager._server_vote(2, 0)
		GameManager._server_vote(9, 2) # gehört nicht dazu
		GameManager._server_vote(3, 7) # gibt es nicht
		if GameManager.vote["winner"] != -1:
			_check(false, "ausgelost, bevor alle gewählt haben")
		GameManager._server_vote(3, 1)
		var winner: int = GameManager.vote["winner"]
		wins[winner] += 1
		# Nach dem Auslosen ändert keine Stimme mehr etwas
		NetworkManager._last_requests.clear()
		GameManager._server_vote(1, 2)
		if GameManager.vote["winner"] != winner or GameManager.vote["votes"] != { 1: 0, 2: 0, 3: 1 }:
			_check(false, "Stimme nach der Auslosung hat etwas geändert")
		var sent: Array = _reporter.sent
		if sent.size() != 1 or sent[0][0] != "/v1/server/votes":
			_check(false, "Meldung an den Konto-Dienst fehlt oder kommt doppelt")
			continue
		var options: Array = sent[0][1]["options"]
		for k in 3:
			if options[k]["won"] != (k == winner) or options[k]["minigame"] != OPTIONS[k] or options[k]["votes"] != [2, 1, 0][k]:
				_check(false, "Meldung nennt nicht den ausgelosten Gewinner: %s" % [options])
	print("Server, 2:1:0 -> ", wins)
	_check(wins[0] > wins[1] and wins[1] > 60 and wins[2] == 0, "Server lost nicht nach Stimmen")
	_check(is_equal_approx(GameManager._phase_time_left, GameManager.VOTE_DRAW_TIME + GameManager.VOTE_WINNER_TIME)
			and GameManager._phase_time_left <= 4.01, "Auslosung dauert zu lange")
	_open_vote(2)
	GameManager._server_vote(1, 1)
	GameManager._server_vote(2, 1)
	_check(GameManager.vote["winner"] == 1 and GameManager._phase_time_left < 2.0, "einstimmig: nicht kurz")
	# Zeit abgelaufen, niemand hat gewählt: trotzdem ein Gewinner, aber keine Meldung (nichts zu zählen)
	_open_vote(2)
	_reporter.sent.clear()
	GameManager._advance()
	_check(GameManager.vote["winner"] in [0, 1, 2] and _reporter.sent.is_empty(), "ohne Stimmen")
	Account._server_key = ""
	PlayerProfiles._reporter = old


func _test_leave_and_join() -> void:
	# Der Letzte, auf den alle warten, geht: sofort auslosen
	_open_vote(3)
	GameManager._server_vote(1, 0)
	GameManager._server_vote(2, 1)
	var gone: Dictionary = NetworkManager.players[3]
	NetworkManager.players.erase(3)
	GameManager._on_player_left(3, gone)
	var winner: int = GameManager.vote["winner"]
	_check(winner in [0, 1], "nach dem Weggehen wird nicht ausgelost")
	# Während der Auslosung geht ein Wähler, und jemand kommt dazu: Ergebnis, Stimmen und Uhr bleiben
	GameManager._phase_time_left = 2.5
	gone = NetworkManager.players[2]
	NetworkManager.players.erase(2)
	GameManager._on_player_left(2, gone)
	NetworkManager.players[4] = { "name": "Spieler 4", "color": 4, "ready": true, "order": 4, "cosmetics": {} }
	GameManager._on_player_registered(4)
	_check(GameManager.vote["winner"] == winner and GameManager.vote["votes"] == { 1: 0, 2: 1 },
			"Kommen und Gehen ändert die Auslosung")
	_check(GameManager._phase_time_left == 2.5, "Kommen und Gehen verlängert die Auslosung")
	GameManager._advance()
	_check(GameManager.phase != GameManager.Phase.VOTE and GameManager.minigame_id != "", "nach der Auslosung geht es nicht weiter")
	GameManager._server_return_to_lobby()


## Zwei Bildschirme, einer kommt erst während der Auslosung dazu: gleicher Weg, und bis zum Einrasten
## verrät keiner den Gewinner.
func _test_screens() -> void:
	_open_vote(4)
	var early := _screen()
	for id in 3:
		GameManager._server_vote(id + 1, [0, 0, 1][id])
	await get_tree().process_frame
	_check(is_equal_approx(early._cards[0].chance, 2.0 / 3.0) and early._cards[2].chance == 0.0, "Chance auf den Karten")
	GameManager._finish_vote()
	var winner: int = GameManager.vote["winner"]
	var total: float = GameManager.vote_reveal_time()
	var late: Control = null
	var seen := {}
	for step in range(0, int(total * 20.0)):
		var time := step / 20.0
		if step == 24:
			late = _screen()
		GameManager._phase_end_msec = Time.get_ticks_msec() + roundi((total - time) * 1000.0)
		await get_tree().process_frame
		var hop: int = early._hop
		if time < GameManager.VOTE_DRAW_TIME - 0.06:
			_check(not early._settled and early._title.text == "AUSLOSUNG!" and not early._hint.text.contains("Chance!"),
					"Gewinner steht schon bei %.2f s fest" % time)
			if hop >= 0:
				seen[early._path[hop]] = true
		if late:
			_check(late._path == early._path and late._settled == early._settled and absi(late._hop - hop) <= 1,
					"Nachzügler zeigt etwas anderes bei %.2f s" % time)
	_check(seen.size() == 2 and not seen.has(2), "Licht muss über genau die Karten mit Stimmen laufen: %s" % [seen.keys()])
	for screen: Control in [early, late]:
		_check(screen._settled and screen._title.text == "AUSGELOST!" and screen._cards[winner].active, "Gewinner steht nicht da")
		for i in 3:
			_check(screen._cards[i].active == (i == winner), "falsche Karte leuchtet")
		screen.queue_free()
	await get_tree().process_frame
	GameManager._server_return_to_lobby()


func _screen() -> Control:
	var screen: Control = VoteScreen.new()
	add_child(screen)
	return screen
