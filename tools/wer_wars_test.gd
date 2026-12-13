extends Node
## Smoketest von „Wer war's?“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/wer_wars_test.tscn
## Prüft den Fall (Hinweise lösbar, Fälschungen falsch, Saat), die Wertung, einen ganzen Ablauf mit
## dem Server (Aussagen, Beweise, Einspruch, Abstimmung, Urteil), die Mutation „anonym“, Abgänge,
## Zuschauer und ob alles ins Bild passt. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/wer_wars/wer_wars.tscn")
const CaseFile := preload("res://minigames/wer_wars/case_file.gd")
const Info: MinigameInfo = preload("res://minigames/wer_wars/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ME := 1 # eigene ID ohne Verbindung
const SEEDS := 300

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_info()
	_test_cases()
	_test_score()
	_test_texts()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9 # das Zeitlimit des Frameworks greift hier nicht
	await _test_round(false)
	await _test_round(true)
	await _test_rejects()
	await _test_leaving()
	await _test_spectator()
	await _test_timers()
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 960), Vector2i(1720, 720), Vector2i(1024, 768)]:
		for count: int in [4, 6, 7, 12]:
			await _test_layout(window, count)
	_game.free()
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Ohne Szene ---------------------------------------------------------------------

func _test_info() -> void:
	_check(Info.min_players == 4 and Info.max_players == 12, "Spielerzahl nicht 4 bis 12")
	_check(Info.supports_solo and not Info.supports_teams, "nicht nur solo")
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(MinigameRegistry.get_info("wer_wars") == Info, "Registry findet das Minispiel nicht")
	_check(not Info.off_by_default, "anfangs ausgeschaltet")
	_check(Info.get_mutation("anonym") != null, "Mutation „anonym“ fehlt")
	var longest: float = _game_const("BRIEFING_TIME") + _game_const("HEARING_TIME") + _game_const("VOTE_TIME") \
			+ _game_const("VERDICT_TIME")
	_check(_game_const("HEARING_TIME") == 120.0, "Verhör dauert nicht 2 Minuten")
	_check(longest + 15.0 < Info.max_duration, "das Framework bricht vor dem Urteil ab (%d s)" % longest)


func _game_const(name: String) -> float:
	return float(load("res://minigames/wer_wars/wer_wars.gd").get_script_constant_map()[name])


func _test_cases() -> void:
	var single_solves := 0
	var total := 0
	for count in range(4, 13):
		var ids: Array = range(10, 10 + count)
		for s in SEEDS:
			var case := CaseFile.make_case(ids, s * 7919 + count)
			var what := "%d Spieler, Saat %d" % [count, s]
			var culprit: int = case["culprit"]
			var traits: Dictionary = case["traits"]
			_check(ids.has(culprit), what + ": kein Täter")
			_check(traits.size() == count, what + ": Merkmale fehlen")
			for id: int in ids:
				if id != culprit:
					_check(traits[id] != traits[culprit], what + ": Kombination des Täters doppelt")
			var clues: Dictionary = case["clues"]
			_check(clues.size() == count - 1 and not clues.has(culprit), what + ": Hinweise falsch verteilt")
			var seen := {}
			for id: int in clues:
				var clue: Array = clues[id]
				_check(CaseFile.is_valid(clue, traits), what + ": ungültiger Hinweis %s" % [clue])
				_check(CaseFile.fits(clue, culprit, traits), what + ": Hinweis passt nicht auf den Täter")
				_check(clue != [CaseFile.Clue.ALIBI, id], what + ": eigenes Alibi als Hinweis")
				_check(not seen.has(clue), what + ": Hinweis doppelt")
				seen[clue] = true
				total += 1
				if CaseFile.suspects_for([clue], traits) == [culprit]:
					single_solves += 1
			_check(CaseFile.suspects_for(clues.values(), traits) == [culprit], what + ": Hinweise zusammen lösen den Fall nicht")
			var forgeries: Array = case["forgeries"]
			_check(forgeries.size() == CaseFile.FORGERY_COUNT, what + ": %d Fälschungen" % forgeries.size())
			for clue: Array in forgeries:
				_check(CaseFile.is_valid(clue, traits), what + ": ungültige Fälschung")
				_check(not CaseFile.fits(clue, culprit, traits), what + ": Fälschung passt auf den Täter")
				_check(ids.any(func(id: int) -> bool: return id != culprit and CaseFile.fits(clue, id, traits)),
						what + ": Fälschung belastet niemanden")
				_check(forgeries.count(clue) == 1, what + ": Fälschung doppelt")
			# Reihenfolge der IDs egal, gleiche Saat = gleicher Fall
			var reversed: Array = ids.duplicate()
			reversed.reverse()
			if s < 20:
				_check(CaseFile.make_case(reversed, s * 7919 + count) == case, what + ": hängt von der Reihenfolge ab")
	# Ein einzelner Hinweis soll den Fall fast nie allein lösen, sonst gibt es nichts zu verhören
	_check(single_solves < total * 0.05, "%d von %d Hinweisen lösen den Fall allein" % [single_solves, total])
	print("Hinweise, die allein lösen: %d von %d" % [single_solves, total])
	# Verschiedene Saaten, verschiedene Täter
	var culprits := {}
	for s in 50:
		culprits[CaseFile.make_case([1, 2, 3, 4, 5], s)["culprit"]] = true
	_check(culprits.size() == 5, "Täter nicht zufällig: %s" % [culprits.keys()])
	_check(CaseFile.make_case([], 1)["culprit"] == -1, "Fall ohne Spieler")


func _test_score() -> void:
	var active: Array = [1, 2, 3, 4, 5]
	# Alle tippen richtig, alle haben vorgelegt: Täter 1
	var r := CaseFile.score(1, { 1: 2, 2: 1, 3: 1, 4: 1, 5: 1 }, { 1: true, 2: true, 3: true, 4: true, 5: true }, active)
	_check(r["convicted"] == 1, "Täter nicht verurteilt")
	_check(r["points"] == { 1: 0, 2: 6, 3: 6, 4: 6, 5: 6 }, "Punkte bei Verurteilung: %s" % [r["points"]])
	# Täter kommt davon, alle auf 3 (der ist unschuldig)
	r = CaseFile.score(1, { 1: 3, 2: 3, 4: 3, 5: 3, 3: 2 }, { 2: true }, active)
	_check(r["convicted"] == 3, "falscher Verurteilter: %s" % r["convicted"])
	_check(r["points"] == { 1: 7, 2: 1, 3: 0, 4: 0, 5: 0 }, "Punkte bei Fehlurteil: %s" % [r["points"]])
	# Gleichstand an der Spitze: Freispruch
	r = CaseFile.score(1, { 2: 1, 3: 1, 4: 2, 5: 2 }, {}, active)
	_check(r["convicted"] == -1, "Gleichstand verurteilt jemanden")
	_check(r["points"][1] == 2 + 3 and r["points"][2] == 3 and r["points"][4] == 0, "Punkte bei Freispruch: %s" % [r["points"]])
	# Keine Stimmen: Freispruch
	_check(CaseFile.score(1, {}, {}, active)["convicted"] == -1, "ohne Stimmen verurteilt")
	# Geflohen: gilt als überführt, der Täter bekommt nichts
	r = CaseFile.score(1, { 2: 3 }, {}, [2, 3, 4, 5])
	_check(r["convicted"] == 1 and not r["points"].has(1) and r["points"][2] == 2, "Flucht falsch gewertet: %s" % [r])
	# Stimmen von Gegangenen zählen nicht
	r = CaseFile.score(1, { 2: 3, 9: 3, 4: 1 }, {}, active)
	_check(r["counts"].get(3, 0) == 1, "Stimme eines Gegangenen zählt")


func _test_texts() -> void:
	var names := { 1: "Anna", 2: "Ben" }
	var traits := { 1: [0, 0], 2: [1, 1] }
	for kind in CaseFile.Clue.values():
		for value in 4:
			var clue: Array = [kind, value if kind != CaseFile.Clue.ALIBI else 1]
			var text := CaseFile.clue_text(clue, names)
			_check(text.length() > 10 and not text.contains("?") and not text.contains("%"), "Hinweistext: " + text)
	_check(CaseFile.clue_text([CaseFile.Clue.ALIBI, 2], names) == "Ben hat ein wasserdichtes Alibi.", "Alibi-Text")
	_check(not CaseFile.is_valid([CaseFile.Clue.PLACE, 9], traits) and not CaseFile.is_valid([7, 0], traits)
			and not CaseFile.is_valid("x", traits) and not CaseFile.is_valid([CaseFile.Clue.ALIBI, 5], traits),
			"ungültige Hinweise angenommen")
	for crime: Dictionary in CaseFile.CRIMES:
		_check(crime["title"].length() <= 34 and crime["text"].length() <= 110, "Verbrechen zu lang: " + crime["title"])


# --- Mit Szene -------------------------------------------------------------------------

func _start_game(ids: Array[int], mutation := "", viewers := 0) -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	NetworkManager._last_requests.clear()
	for id in ids + range(100, 100 + viewers):
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	if not NetworkManager.players.has(ME):
		NetworkManager.players[ME] = { "name": "Ich", "color": 0, "ready": true, "order": 0 }
	_ranking = []
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	_game.mutation = mutation
	add_child(_game)
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _step() -> void:
	_game._server_next_step()
	await get_tree().process_frame


func _test_round(anonym: bool) -> void:
	var tag := " (anonym)" if anonym else ""
	var ids: Array[int] = [1, 2, 3, 4, 5]
	await _start_game(ids, "anonym" if anonym else "")
	var hud: Control = _game._hud
	var case: Dictionary = _game._case
	var culprit: int = case["culprit"]
	_check(hud.visible and _game._state == _game.State.BRIEFING, "keine Einweisung" + tag)
	_check(_game._has_role and _game._is_culprit == (culprit == ME), "eigene Rolle fehlt" + tag)
	if culprit == ME:
		_check(hud.role_text().contains("Täter") and hud.forgery_button(0).visible, "Täter sieht keine Fälschungen")
	else:
		_check(hud.clue_text().contains(CaseFile.clue_text(case["clues"][ME], _game._names())), "eigener Hinweis fehlt")
	for id in ids:
		_check(hud.dossier_text().contains(CaseFile.trait_text(case["traits"][id])), "Akte unvollständig" + tag)
	_check(hud.dossier_text().count("TÄTER") == 0, "Akte verrät den Täter" + tag)
	# Vor dem Verhör geht kein Beweis
	_game._server_present(2, 0)
	_check(_game._real_board.is_empty(), "Beweis vor dem Verhör")
	await _step()
	_check(_game._state == _game.State.HEARING, "kein Verhör" + tag)
	# Aussage per Eingabefeld
	hud.input_field().text_submitted.emit("Ich war im Garten!")
	_check(hud.protocol_text().contains("Ich war im Garten!"), "Aussage kommt nicht an")
	_game._server_say(2, "x".repeat(200))
	_check(not hud.protocol_text().contains("xxxxxxxxxx"), "zu lange Aussage angenommen")
	_game._server_say(2, "[b]fett[/b]")
	_check(hud.protocol_text().contains("(b)fett(/b)"), "BBCode in Aussagen nicht entschärft")
	# Eigener Beweis per Knopf
	if culprit == ME:
		hud.forgery_button(1).pressed.emit()
	else:
		hud.present_button().pressed.emit()
	_check(_game._real_board.size() == 1 and _game._own_presented, "eigener Beweis fehlt" + tag)
	var mine: Array = _game._board[0][1]
	_check(mine == (case["forgeries"][1] if culprit == ME else case["clues"][ME]), "falscher Beweis vorgelegt")
	_check(_game._board[0][0] == (-1 if anonym else ME), "Vorleger falsch angezeigt" + tag)
	hud.present_button().pressed.emit()
	_game._server_present(ME, 0)
	_check(_game._real_board.size() == 1, "zweimal vorgelegt")
	for id in [2, 3, 4, 5]:
		_game._server_present(id, 2)
	_check(_game._real_board.size() == 5 and hud.evidence_text().count("\n") == 4, "Beweise fehlen in der Liste")
	_check(hud.evidence_text().contains("Anonym") == anonym, "anonym falsch angezeigt" + tag)
	_check(hud.evidence_text().count("GEFÄLSCHT") == 0, "Fälschung vorher verraten")
	# Einspruch gegen den letzten Beweis eines anderen
	NetworkManager._last_requests.clear()
	hud.objection_button().pressed.emit()
	_check(_game._objections_left[ME] == _game.OBJECTIONS - 1 and hud.objection_visible(), "Einspruch kommt nicht an")
	_check(hud.protocol_text().contains("EINSPRUCH!") and hud.protocol_text().contains(
			CaseFile.clue_text(_game._real_board[4][1], _game._names())), "Einspruch ohne Zitat")
	_check(hud.protocol_text().contains("Gegen „") == anonym, "Einspruch verrät den Vorleger" + tag)
	hud.objection_button().pressed.emit() # zu schnell
	_check(_game._objections_left[ME] == _game.OBJECTIONS - 1, "Einspruch ohne Pause")
	for i in 5:
		NetworkManager._last_requests.clear()
		_game._server_object(2)
	_check(_game._objections_left[2] == 0, "mehr als %d Einsprüche" % _game.OBJECTIONS)
	# Alle bereit: es geht gleich weiter
	for id in ids:
		_game._server_ready(id)
	_check(_game._timer <= _game.HURRY_TIME, "wartet trotz „bereit“")
	await _step()
	_check(_game._state == _game.State.VOTE, "keine Abstimmung" + tag)
	_check(hud.vote_button(ME) == null and hud.vote_button(2) != null, "Stimmzettel falsch")
	_check(not hud.objection_button().is_visible_in_tree() and not hud.forgery_button(0).is_visible_in_tree(),
			"Knöpfe des Verhörs beim Abstimmen noch da")
	# Abstimmung: alle anderen auf den Täter, der Täter auf jemanden
	var scapegoat: int = ids.filter(func(id: int) -> bool: return id != culprit)[0]
	_game._server_vote(3, 3)
	_game._server_vote(3, 99)
	_check(not _game._votes.has(3), "ungültige Stimme angenommen")
	for id in ids:
		var target: int = scapegoat if id == culprit else culprit
		if id == ME:
			hud.vote_button(target).pressed.emit()
			hud.vote_button(ids.filter(func(o: int) -> bool: return o != ME and o != target)[0]).pressed.emit()
		else:
			_game._server_vote(id, target)
	_check(_game._votes[ME] == (scapegoat if culprit == ME else culprit), "eigene Stimme falsch")
	_check(_game._timer <= _game.HURRY_TIME, "wartet trotz aller Stimmen")
	_check(_ranking.is_empty(), "Runde endet vor dem Urteil")
	await _step()
	_check(_game._state == _game.State.VERDICT and _game._verdict["convicted"] == culprit, "Täter nicht verurteilt" + tag)
	_check(hud.big_text().contains(_game.get_player_name(culprit)), "Urteil nennt den Täter nicht: " + hud.big_text())
	_check(hud.dossier_text().contains("TÄTER"), "Akte zeigt den Täter nicht")
	var forged: int = _game._verdict["forged"]
	_check(forged >= 0 and _game._real_board[forged][0] == culprit and hud.evidence_text().contains("GEFÄLSCHT"),
			"Fälschung nicht aufgedeckt")
	await _step()
	var want: Array = _game.make_ranking(_game._points)
	_check(_ranking == want and _ranking.back() == [culprit], "Rangliste falsch: %s" % [_ranking])


## Eingaben zur falschen Zeit oder von Falschen werden verworfen.
func _test_rejects() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids)
	_game._server_say(77, "Ich bin gar nicht dabei")
	_check(not _game._hud.protocol_text().contains("gar nicht dabei"), "Fremder darf reden")
	_game._server_vote(2, 3)
	_check(_game._votes.is_empty(), "Stimme im Verhör angenommen")
	_game._server_ready(2)
	_check(_game._ready_ids.is_empty(), "bereit vor dem Verhör")
	await _step()
	var culprit: int = _game._case["culprit"]
	var innocent: int = ids.filter(func(id: int) -> bool: return id != culprit)[0]
	_game._server_present(culprit, 7)
	_check(_game._real_board.is_empty(), "Fälschung mit falscher Nummer")
	_game._server_present(innocent, 2)
	_check(_game._real_board.size() == 1 and _game._real_board[0][1] == _game._case["clues"][innocent],
			"Unschuldiger kann Hinweise fälschen")
	_game._server_say(innocent, "eins")
	_game._server_say(innocent, "zwei")
	_check(not _game._hud.protocol_text().contains("zwei"), "Aussagen ohne Pause")


func _test_leaving() -> void:
	var ids: Array[int] = [1, 2, 3, 4, 5]
	# Ein Unschuldiger geht: weiter wie gehabt
	await _start_game(ids)
	await _step()
	var culprit: int = _game._case["culprit"]
	var gone: int = ids.filter(func(id: int) -> bool: return id != culprit and id != ME)[0]
	_game.on_player_left(gone)
	_check(_game._state == _game.State.HEARING and _game._hud.dossier_text().contains("(weg)"), "Abgang falsch")
	await _step()
	_game._server_vote(ids.filter(func(id: int) -> bool: return id != gone and id != culprit)[0], gone)
	_check(_game._votes.is_empty(), "Stimme für einen Gegangenen")
	_game.force_finish()
	_check(not _ranking.is_empty() and _ranking.any(func(place: Array) -> bool: return place.has(gone)), "Gegangener fehlt in der Rangliste")
	# Der Täter geht: sofort das Urteil
	await _start_game(ids)
	await _step()
	culprit = _game._case["culprit"]
	if culprit == ME: # sich selbst kann man hier nicht trennen; dann ein anderer Fall
		_game._case["culprit"] = 2
		culprit = 2
	_game.on_player_left(culprit)
	_check(_game._state == _game.State.VERDICT and _game._verdict["fled"], "Flucht des Täters ohne Urteil")
	_check(_game._hud.big_text().contains("geflohen"), "Flucht nicht angesagt")
	await _step()
	_check(not _ranking.is_empty(), "Runde endet nach der Flucht nicht")


## Wer nicht mitspielt, sieht alles, kann aber nichts tun.
func _test_spectator() -> void:
	var ids: Array[int] = [5, 6, 7, 8]
	await _start_game(ids)
	var hud: Control = _game._hud
	_check(hud.role_text().contains("schaust zu") and not _game._has_role, "Zuschauer hat eine Rolle")
	await _step()
	_check(not hud.input_field().editable and hud.objection_button().disabled and hud.present_button().disabled,
			"Zuschauer kann mitmachen")
	_game._say("Hallo")
	_check(not hud.protocol_text().contains("Hallo"), "Zuschauer kann reden")
	await _step()
	_game._vote(6)
	_check(_game._votes.is_empty(), "Zuschauer kann abstimmen")
	_check(hud.vote_button(6) == null, "Zuschauer bekommt Stimmzettel")


## Läuft die Runde von selbst durch? Abbruch durch das Framework geht jederzeit.
func _test_timers() -> void:
	var ids: Array[int] = [1, 2, 3, 4]
	await _start_game(ids)
	for i in 500:
		if not _ranking.is_empty():
			break
		_game._timer = 0.0 # Zeit vorspulen
		await get_tree().process_frame
	_check(not _ranking.is_empty(), "Runde endet nicht von selbst")
	var all: Array = []
	for place: Array in _ranking:
		all.append_array(place)
	all.sort()
	_check(all == [1, 2, 3, 4], "Rangliste unvollständig: %s" % [_ranking])
	for at in 3:
		await _start_game(ids)
		for k in at:
			await _step()
		_game.force_finish()
		_check(_ranking.size() >= 1, "force_finish ohne Rangliste (Abschnitt %d)" % at)


## Passt alles ins Bild? Die Figuren müssen zwischen den Seitenleisten und über der Karte stehen.
func _test_layout(window: Vector2i, count: int) -> void:
	get_window().size = window
	await get_tree().process_frame
	var ids: Array[int] = []
	for i in count:
		ids.append(i + 1)
	await _start_game(ids)
	await _step()
	await get_tree().process_frame
	var what := "%dx%d, %d Spieler" % [window.x, window.y, count]
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var hud: Control = _game._hud
	# Lange Texte überall
	for id in ids:
		NetworkManager.allow_request(id, "x", 0)
	if _game._is_culprit:
		hud.forgery_button(0).pressed.emit()
	else:
		hud.present_button().pressed.emit()
	await get_tree().process_frame
	for node: Control in hud.find_children("*", "Control", true, false):
		if (node is Label or node is RichTextLabel or node is Button) and node.is_visible_in_tree() and node.text != "":
			_check(screen.grow(2.0).encloses(node.get_global_rect()), "%s: ragt hinaus: „%s“ %s" % [what,
					node.text.left(30), node.get_global_rect()])
	var header: Rect2 = hud.header_rect()
	var card: Rect2 = hud.card_rect()
	var sides: Array[Rect2] = hud.side_rects()
	_check(not card.intersects(sides[0]) and not card.intersects(sides[1]) and not header.intersects(sides[0])
			and not header.intersects(sides[1]), "%s: Karte oder Kopf überdeckt die Seitenleisten" % what)
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._figures:
		var root: Node3D = _game._figures[id]["root"]
		var feet := camera.unproject_position(root.global_position + Vector3(0, 0.3, 0))
		var head := camera.unproject_position(root.global_position + Vector3(0, 2.3, 0))
		_check(feet.x > sides[0].end.x + 10.0 and feet.x < sides[1].position.x - 10.0, "%s: Figur %d seitlich verdeckt (%s)" % [what, id, feet])
		_check(head.y > header.end.y + 4.0, "%s: Name von %d unter dem Kopf der Anzeige (%s, Kopf bis %d)" % [what, id, head, header.end.y])
		_check(feet.y < card.position.y, "%s: Füße von %d hinter der Karte (%s, Karte ab %d)" % [what, id, feet, card.position.y])
	# Stimmzettel passen auch
	_game._server_next_step()
	await get_tree().process_frame
	await get_tree().process_frame
	card = hud.card_rect()
	_check(screen.encloses(card) and card.position.y > screen.size.y * 0.55, "%s: Stimmzettel zu groß: %s" % [what, card])
