extends Node
## Test von Pointen-Battle ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/pointen_battle_test.tscn
## Prüft Texte und Regeln (Duelle, Säubern, Punkte), zwei ganze Runden im Host-Modus (Pointen per
## Eingabefeld, Stimmen per Klick, ungültige Eingaben, Ersatzpointen, gleiche Pointen, doppelte
## Punkte, Wertung), einen Abgang, die Mutation, die Serversprache Englisch (Texte, Menüs in anderer
## Sprache, benutzte Lückentexte, eine Partie mit Bot) und mit 12 Spielern, ob alles ins Bild passt und
## alle Figuren zum Publikum schauen.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/pointen_battle/pointen_battle.tscn")
const Rules := preload("res://minigames/pointen_battle/rules.gd")
const Info: MinigameInfo = preload("res://minigames/pointen_battle/info.tres")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const CmdLine := preload("res://core/cmdline.gd")
const ME := 1
const LANGUAGES := ["de", "en"]

var _game: Node3D
var _ranking: Array = []
var _failed := 0
var _checks := 0


func _ready() -> void:
	Languages.apply("de")
	GameManager.server_language = "de"
	_test_texts()
	_test_rules()
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 1.0e9
	await _test_full_game()
	await _test_leave()
	await _test_draft()
	await _test_second_round()
	await _test_mutation()
	await _test_language()
	await _test_bot_game()
	for language: String in LANGUAGES:
		await _test_layout(language)
	_game.free()
	GameManager.server_language = "de"
	GameManager.phase = GameManager.Phase.LOBBY
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Texte und Regeln ------------------------------------------------------------------

func _test_texts() -> void:
	_check(Info.resource_path in MinigameRegistry.MINIGAMES, "Minispiel nicht angemeldet")
	_check(MinigameRegistry.get_info("pointen_battle") == Info, "Registry findet das Minispiel nicht")
	_check(Info.min_players == 3 and Info.max_players == 12, "Spielerzahl nicht 3 bis 12")
	_check(Info.supports_solo and not Info.supports_teams, "nicht nur solo")
	_check(Info.description.length() < 160, "Beschreibung zu lang")
	_check(Info.mutations.size() == 1 and Info.mutations[0].id == "kurz_und_knapp", "Mutation fehlt")
	_check(Info.get_preview() != null, "kein Menübild assets/modi/pointen_battle.webp")
	_check(Rules.PROMPTS.size() >= 60, "nur %d Lückentexte" % Rules.PROMPTS.size())
	_check(Rules.prompts("de") == Rules.PROMPTS and Rules.fallbacks("de") == Rules.FALLBACKS and Rules.bot_answers("de") == Rules.BOT_ANSWERS,
			"Deutsch nimmt nicht die Listen aus rules.gd")
	_check(Rules.prompts("xx") == Rules.PROMPTS, "Sprache ohne Inhalt nimmt nicht die deutschen Texte")
	_check(Info.has_content_in("en"), "auf Englisch gesperrt")
	for prompt: String in Rules.prompts("en"):
		_check(not Rules.PROMPTS.has(prompt), "deutscher Text in der englischen Liste: " + prompt)
	for language: String in LANGUAGES:
		_test_lists(language)


func _test_lists(language: String) -> void:
	_check(Rules.prompts(language).size() >= 50, "%s: nur %d Lückentexte" % [language, Rules.prompts(language).size()])
	var seen := {}
	for prompt: String in Rules.prompts(language):
		_check(prompt.count(Rules.BLANK) == 1, "Lücke fehlt oder doppelt: " + prompt)
		_check(prompt.length() <= Rules.PROMPT_MAX, "Lückentext zu lang: " + prompt)
		_check(not seen.has(prompt.to_lower()), "Lückentext doppelt: " + prompt)
		seen[prompt.to_lower()] = true
	for answer: String in Rules.fallbacks(language):
		_check(Rules.clean_answer(answer) == answer, "Ersatzpointe zu lang: " + answer)
	for answer: String in Rules.bot_answers(language):
		_check(Rules.clean_answer(answer, true) == answer, "Bot-Pointe zu lang für die Mutation: " + answer)


func _test_rules() -> void:
	_check(Rules.round_count(3) == 2 and Rules.round_count(6) == 2 and Rules.round_count(7) == 1 and Rules.round_count(12) == 1,
			"Rundenzahl falsch")
	for count in range(3, 13):
		var ids: Array[int] = []
		for i in count:
			ids.append(i * 3 + 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var used: Array = []
		var duels := Rules.make_duels(ids, rng, used, Rules.PROMPTS.size())
		var again_rng := RandomNumberGenerator.new()
		again_rng.seed = 99
		var reversed := ids.duplicate()
		reversed.reverse()
		_check(Rules.make_duels(reversed, again_rng, [], Rules.PROMPTS.size()) == duels, "%d Spieler: Duelle hängen nicht nur von der Saat ab" % count)
		_check(duels.size() == count, "%d Spieler: %d Duelle" % [count, duels.size()])
		var per_player := {}
		var prompts := {}
		for duel: Dictionary in duels:
			_check(duel["a"] != duel["b"], "%d Spieler: Duell gegen sich selbst" % count)
			for id: int in [duel["a"], duel["b"]]:
				per_player[id] = per_player.get(id, []) + [duel["b"] if id == duel["a"] else duel["a"]]
			prompts[duel["prompt"]] = true
		_check(prompts.size() == count, "%d Spieler: Lückentext doppelt" % count)
		for id in ids:
			var rivals: Array = per_player.get(id, [])
			_check(rivals.size() == 2 and rivals[0] != rivals[1], "%d Spieler: %d hat Gegner %s" % [count, id, rivals])
		var second := Rules.make_duels(ids, rng, used, Rules.PROMPTS.size())
		for duel: Dictionary in second:
			_check(not prompts.has(duel["prompt"]), "%d Spieler: Lückentext in Runde 2 wiederholt" % count)
	# Säubern
	_check(Rules.clean_answer("  Ein\nnasser \t Socken  ") == "Ein nasser Socken", "Zeilen/Leerzeichen nicht gesäubert")
	_check(Rules.clean_answer("x".repeat(200)).length() == Rules.ANSWER_MAX, "zu lange Pointe nicht gekürzt")
	_check(Rules.clean_answer("eins zwei drei vier fünf", true) == "eins zwei drei", "Mutation kürzt nicht auf 3 Wörter")
	_check(Rules.clean_answer(" \n ") == "", "leere Pointe nicht leer")
	_check(Rules.same_answer("Kartoffel!", " kartoffel") and not Rules.same_answer("", "") and not Rules.same_answer("A", "B"),
			"gleiche Pointe falsch erkannt")
	# Punkte
	_check(Rules.score_duel(2, 1, 0) == [200, 100, -1], "Punkte 2:1")
	_check(Rules.score_duel(3, 0, 0) == [400, 0, 0], "Abräumer links")
	_check(Rules.score_duel(0, 2, 1) == [0, 600, 1], "Abräumer rechts in Runde 2")
	_check(Rules.score_duel(0, 0, 0) == [0, 0, -1], "keine Stimmen")
	_check(Rules.score_duel(2, 0, 0, true) == [0, 0, -1], "Ersatzpointe bringt Punkte")
	_check(Rules.score_duel(1, 2, 0, false, true) == [100, 0, -1], "Ersatzpointe rechts")
	_check(Rules.score_duel(2, 1, 0, false, false, true) == [0, 0, -1], "gleiche Pointe bringt Punkte")


# --- Spiel im Host-Modus ---------------------------------------------------------------

func _start_game(ids: Array[int], mutation := "") -> void:
	if _game:
		_game.free()
	NetworkManager.players.clear()
	for id in ids:
		NetworkManager.players[id] = { "name": "Spieler mit Name%d" % id, "color": (id - 1) % 12, "ready": true, "order": id }
	_ranking = []
	GameManager.round_seed = 4711 + ids.size()
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	_game.mutation = mutation
	add_child(_game)
	_game.set_process(false) # die Zeit schaltet der Test weiter
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	_game.setup(ids, [])
	_game.start()
	await get_tree().process_frame


func _author_side(duel: Dictionary, id: int) -> int:
	return 0 if duel["a"] == id else (1 if duel["b"] == id else -1)


## Alle außer ME schreiben ihre Pointen; skip: [id, Duell-Index] bleibt leer.
func _others_answer(skip := [-1, -1]) -> void:
	for i in _game._duels.size():
		var duel: Dictionary = _game._duels[i]
		for id: int in [duel["a"], duel["b"]]:
			if id != ME and not (id == skip[0] and i == skip[1]):
				_game._server_answer(id, _game._round, i, "Pointe von %d zu %d" % [id, i])


func _test_full_game() -> void:
	await _start_game([1, 2, 3, 4] as Array[int])
	var hud: Control = _game._hud
	_check(hud.visible and _game._stage == _game.Stage.ANSWER and _game._rounds == 2, "Runde 1 beginnt nicht")
	_check(_game._my_prompts.size() == 2 and hud._field.visible and hud._field.editable, "keine eigenen Lückentexte")
	# Eigene Pointe per Eingabefeld
	var first: int = _game._my_prompts[0][0]
	hud._field.text = "  Meine  erste\nPointe "
	hud._field.text_submitted.emit(hud._field.text)
	var side := _author_side(_game._duels[first], ME)
	_check(_game._duels[first]["answers"][side] == "Meine erste Pointe", "eigene Pointe kommt nicht an: %s" % [_game._duels[first]["answers"]])
	_check(_game._my_prompts.size() == 1 and hud._field.editable, "zweiter Lückentext kommt nicht")
	var second: int = _game._my_prompts[0][0]
	hud._field.text_submitted.emit("Kartoffel!")
	_check(_game._my_prompts.is_empty() and not hud._field.visible, "nach zwei Pointen noch Eingabe offen")
	# Ungültiges: fremdes Duell, doppelt, falsche Runde, leer
	var foreign := -1
	for i in _game._duels.size():
		if _author_side(_game._duels[i], 2) < 0:
			foreign = i
	_game._server_answer(2, 0, foreign, "Schummel")
	_check(not _game._duels[foreign]["answers"].has("Schummel"), "Pointe in fremdem Duell angenommen")
	_game._server_answer(ME, 0, first, "Nochmal")
	_check(_game._duels[first]["answers"][side] == "Meine erste Pointe", "Pointe doppelt angenommen")
	_game._server_answer(2, 1, 0, "Falsche Runde")
	_game._server_answer(2, 0, 0, "   ")
	_check(not _game._duels[0]["answers"].has("Falsche Runde"), "Pointe aus falscher Runde angenommen")
	_check(_game._done_count() == 1, "leere Pointe angenommen: %d fertig" % _game._done_count())
	# Der Gegner von ME im zweiten Duell schreibt dasselbe, Spieler 4 lässt ein Duell leer
	var twin: Dictionary = _game._duels[second]
	var rival: int = twin["b"] if twin["a"] == ME else twin["a"]
	_game._server_answer(rival, 0, second, "kartoffel")
	var empty_duel := -1
	for i in _game._duels.size():
		if _author_side(_game._duels[i], 4) >= 0 and i != second and _game._duels[i]["answers"][_author_side(_game._duels[i], 4)] == "":
			empty_duel = i
	_others_answer([4, empty_duel])
	_check(not _game._all_answered() and _game._done_count() == 3, "Fortschritt falsch: %d" % _game._done_count())
	_check(hud._status.text.contains("3 von 4"), "Fortschritt nicht angezeigt: " + hud._status.text)
	_game._server_next() # Zeit abgelaufen
	_check(_game._duels[empty_duel]["auto"][_author_side(_game._duels[empty_duel], 4)], "keine Ersatzpointe")
	_check(_game._stage == _game.Stage.VOTE and _game._duel_index == 0, "Abstimmung beginnt nicht")
	# Alle Duelle: Stimmen verteilen und Punkte nachrechnen
	var expected := { 1: 0, 2: 0, 3: 0, 4: 0 }
	for round_index in 2:
		if round_index == 1:
			_check(_game._stage == _game.Stage.ANSWER and _game._round == 1, "Runde 2 beginnt nicht")
			_check(_game._my_prompts.size() == 2, "Runde 2: keine eigenen Lückentexte")
			for i in 2:
				hud._field.text_submitted.emit("Runde zwei Pointe %d" % i)
			_others_answer()
			_check(_game._all_answered() and _game._timer <= _game.HURRY_TIME, "alle fertig, aber kein Tempo")
			_game._server_next()
		for i in _game._duels.size():
			var duel: Dictionary = _game._duels[i]
			_check(_game._stage == _game.Stage.VOTE and _game._duel_index == i, "Duell %d wird nicht gezeigt" % i)
			_check(hud._cards[0].text == duel["answers"][0] and hud._cards[1].text == duel["answers"][1], "Duell %d: falsche Pointen" % i)
			_check(not hud._prompt.text.contains(Rules.BLANK), "Lücke im Duell nicht ersetzt")
			var voters: Array[int] = _game._voters(duel)
			_check(voters.size() == 2 and not voters.has(duel["a"]) and not voters.has(duel["b"]), "Duell %d: falsche Abstimmende" % i)
			_game._server_vote(duel["a"], i, 0) # Autor stimmt nicht mit
			_check(duel["votes"].is_empty(), "Autor durfte abstimmen")
			_check(hud._cards[0].disabled == not voters.has(ME), "Duell %d: Knöpfe für ME falsch" % i)
			var votes := [0, 0]
			for voter in voters:
				var pick: int = (voter + i) % 2
				if voter == ME:
					hud._cards[pick].pressed.emit()
				else:
					_game._server_vote(voter, i, pick)
				_game._server_vote(voter, i, 1 - pick) # zweite Stimme zählt nicht
				votes[pick] += 1
			_check(duel["votes"].size() == 2, "Duell %d: Stimmen fehlen: %s" % [i, duel["votes"]])
			_check(_game._timer <= _game.HURRY_TIME, "alle abgestimmt, aber kein Tempo")
			var same: bool = Rules.same_answer(duel["answers"][0], duel["answers"][1])
			var result := Rules.score_duel(votes[0], votes[1], round_index, duel["auto"][0], duel["auto"][1], same)
			expected[duel["a"]] += result[0]
			expected[duel["b"]] += result[1]
			if round_index == 0 and i == second:
				_check(same and result == [0, 0, -1], "gleiche Pointe nicht erkannt")
			_game._server_next() # Auflösung
			_check(_game._stage == _game.Stage.REVEAL and _game._points == expected, "Duell %d: Punkte %s statt %s" % [i, _game._points, expected])
			_check(hud._results[0].text.contains(_game.get_player_name(duel["a"])) and hud._results[1].text.contains(_game.get_player_name(duel["b"])),
					"Auflösung ohne Namen")
			_check(_game._characters[duel["a"]].position.distance_to(_game.MIC_SPOTS[0]) < 1.0, "Autor tritt nicht vor")
			if round_index == 0 and i == empty_duel:
				_check(hud._results[_author_side(duel, 4)].text.contains("Ersatzpointe"), "Ersatzpointe nicht gekennzeichnet")
			_game._server_next()
	_check(_game._stage == _game.Stage.DONE and _game.is_ending() and _ranking.is_empty(), "Ergebnistafel kommt sofort")
	_game.finish_now()
	_check(not _ranking.is_empty(), "Spiel endet nicht")
	var best := 0
	for id: int in expected:
		best = maxi(best, expected[id])
	for id: int in _ranking[0]:
		_check(expected[id] == best, "Bester nicht vorn: %s bei %s" % [_ranking, expected])
	_check(expected.values().max() > 0, "niemand hat Punkte")


func _test_leave() -> void:
	await _start_game([1, 2, 3, 4, 5] as Array[int])
	for i in 2:
		_game._hud._field.text_submitted.emit("Pointe %d" % i)
	_others_answer()
	_game._server_next()
	# Ein Abstimmender geht: Wer noch da ist, reicht für das Tempo
	var duel: Dictionary = _game._duels[0]
	var voters: Array[int] = _game._voters(duel)
	var leaver: int = voters.back() if voters.back() != ME else voters[0]
	for voter in voters:
		if voter != leaver:
			_game._server_vote(voter, 0, 0)
	_check(_game._timer > _game.HURRY_TIME, "Tempo, obwohl noch jemand fehlt")
	NetworkManager.players.erase(leaver)
	_game.on_player_left(leaver)
	_check(_game._timer <= _game.HURRY_TIME, "nach Abgang wartet die Abstimmung weiter")
	_check(not _game._characters.has(leaver) and not _game._points.has(leaver), "Figur oder Punkte des Abgangs bleiben")
	_game._server_vote(leaver, 0, 1)
	_check(duel["votes"].size() == voters.size() - 1, "Stimme nach Abgang angenommen")
	for step in 100:
		if _game._stage == _game.Stage.DONE:
			break
		_game._server_next()
		if _game._stage == _game.Stage.ANSWER:
			_others_answer()
			for i in 2:
				_game._hud._field.text_submitted.emit("Mehr %d" % i)
	_game.finish_now()
	_check(_game._rounds == 2 and _game._stage == _game.Stage.DONE and _ranking.back().has(leaver), "Abgang nicht hinten: %s" % [_ranking])


## Kurz vor Zeitablauf getippt, aber kein Enter: zählt als Pointe.
func _test_draft() -> void:
	await _start_game([1, 2, 3, 4] as Array[int])
	var hud: Control = _game._hud
	var first: int = _game._my_prompts[0][0]
	var side := _author_side(_game._duels[first], ME)
	hud._field.text = "Noch nicht"
	_game._process(1.0)
	_check(_game._duels[first]["drafts"][side] == "", "Entwurf geht schon am Anfang raus")
	_game._time_left = 2.0
	_game._process(0.1)
	_check(_game._duels[first]["drafts"][side] == "Noch nicht", "Entwurf kommt nicht an")
	_check(_game._duels[first]["answers"][side] == "" and _game._done_count() == 0, "Entwurf gilt schon als abgegeben")
	hud._field.text = "  Doch   fertig "
	_game._process(5.0) # Zeit um: letzter Stand geht sofort raus
	_check(_game._duels[first]["drafts"][side] == "Doch fertig", "letzter Stand fehlt: %s" % [_game._duels[first]["drafts"]])
	var foreign := -1
	for i in 4:
		if _author_side(_game._duels[i], 2) < 0:
			foreign = i
	_game._server_draft(2, 0, foreign, "Schummel")
	_check(not _game._duels[foreign]["drafts"].has("Schummel"), "Entwurf in fremdem Duell angenommen")
	_game._server_next()
	_check(_game._duels[first]["answers"][side] == "Doch fertig" and not _game._duels[first]["auto"][side], "Entwurf zählt nicht")
	_check(_game._authored(first), "eigener Entwurf nicht als eigener erkannt")
	var second := -1
	for i in 4:
		if i != first and _author_side(_game._duels[i], ME) >= 0:
			second = i
	_check(_game._duels[second]["auto"][_author_side(_game._duels[second], ME)] and not _game._authored(second), "leeres Feld ohne Ersatzpointe")
	# Mit Enter gilt die abgeschickte Pointe, nicht ein älterer Entwurf
	await _start_game([1, 2, 3] as Array[int])
	first = _game._my_prompts[0][0]
	side = _author_side(_game._duels[first], ME)
	_game._server_draft(ME, 0, first, "alt")
	_game._hud._field.text_submitted.emit("neu")
	_game._server_next()
	_check(_game._duels[first]["answers"][side] == "neu", "Entwurf überschreibt die Pointe")


## Runde 2 nur mit denen, die noch da sind; zu zweit könnte keiner abstimmen, dann ist Schluss.
func _test_second_round() -> void:
	for gone: Array in [[4], [3, 4]]:
		await _start_game([1, 2, 3, 4] as Array[int])
		for id: int in gone:
			NetworkManager.players.erase(id)
			_game.on_player_left(id)
		for step in 20:
			if _game._round == 1 or _game._stage == _game.Stage.DONE:
				break
			_game._server_next()
		if gone.size() == 1:
			_check(_game._round == 1 and _game._duels.size() == 3, "Runde 2 mit %d Duellen für drei" % _game._duels.size())
			for duel: Dictionary in _game._duels:
				_check(duel["a"] != 4 and duel["b"] != 4 and not _game._voters(duel).is_empty(), "Duell mit Gegangenem: %s" % duel)
		else:
			_check(_game._stage == _game.Stage.DONE and _game.is_ending(), "zu zweit beginnt eine Runde ohne Abstimmende")


func _test_mutation() -> void:
	await _start_game([1, 2, 3] as Array[int], "kurz_und_knapp")
	_check(_game._short and _game._hud._hint.text.contains("Wörter"), "Mutation nicht aktiv")
	var index: int = _game._my_prompts[0][0]
	_game._server_answer(ME, 0, index, "das ist viel zu lang für drei")
	_check(_game._duels[index]["answers"].has("das ist viel"), "Mutation kürzt nicht: %s" % [_game._duels[index]["answers"]])


## Lückentext auf dem Bildschirm: der Text der Serversprache an diesem Platz?
func _shows(language: String, prompt: int, duel := false) -> bool:
	var text: String = Rules.prompts(language)[prompt]
	return _game._hud.shown_prompt() == (text.replace(Rules.BLANK, "…") if duel else text)


## Serversprache Englisch, Menüs deutsch, englisch und wieder deutsch: Alle lesen denselben englischen Text.
func _test_language() -> void:
	var numbers := {}
	for menu: String in LANGUAGES:
		Languages.apply(menu)
		GameManager.server_language = "en"
		await _start_game([1, 2, 3, 4, 5, 6] as Array[int])
		var hud: Control = _game._hud
		_check(_shows("en", _game._my_prompts[0][1]), "Menü %s: Lückentext nicht englisch: %s" % [menu, hud.shown_prompt()])
		_check(_game._my_prompts.all(func(mine: Array) -> bool: return mine[1] is int), "Lückentext geht als Text übers Netz")
		_check(hud._hint.text.begins_with("Pointe 1 von 2" if menu == "de" else "Punchline 1 of 2"), "Menü %s: Hinweis %s" % [menu, hud._hint.text])
		numbers[menu] = _game._duels.map(func(duel: Dictionary) -> int: return duel["prompt"])
		_game._server_next() # niemand schreibt: Ersatzpointen
		_check(_shows("en", _game._duels[0]["prompt"], true), "Menü %s: Duell nicht englisch: %s" % [menu, hud.shown_prompt()])
		for duel: Dictionary in _game._duels:
			_check(duel["answers"].all(Rules.fallbacks("en").has), "Ersatzpointe nicht englisch: %s" % [duel["answers"]])
		# Ein Wechsel der Serversprache ändert an der laufenden Partie nichts: gleiche Liste, nichts doppelt
		GameManager.server_language = "de"
		while _game._stage != _game.Stage.ANSWER:
			_game._server_next()
		_check(_game._round == 1 and _shows("en", _game._my_prompts[0][1]), "Runde 2 nach dem Wechsel: " + hud.shown_prompt())
		var used := {}
		for prompt: int in _game._used:
			used[prompt] = true
		_check(used.size() == 12 and used.keys().max() < Rules.prompts("en").size(), "benutzte Lückentexte: %s" % [_game._used])
		# Eigene Meldungen des Spiels folgen weiter der Menüsprache
		for i in 2:
			hud._field.text_submitted.emit("x%d" % i)
		_check(hud.shown_prompt() == tr("Fertig! Warte auf die anderen …"), "Menü %s: Meldung %s" % [menu, hud.shown_prompt()])
	_check(numbers["de"] == numbers["en"], "Menüsprache ändert die Auslosung")
	_check(tr("Fertig! Warte auf die anderen …") != "Fertig! Warte auf die anderen …", "Meldung nicht übersetzt, Prüfung blind")
	# Die nächste Partie auf Deutsch fängt mit leerer Merkliste und den deutschen Texten an, auch bei englischem Menü
	await _start_game([1, 2, 3] as Array[int])
	_check(_game._used.size() == 3 and _shows("de", _game._my_prompts[0][1]), "nach dem Wechsel nicht deutsch: " + _game._hud.shown_prompt())
	Languages.apply("de")
	# Beide Listen lassen sich ganz ausspielen, ohne Wiederholung und ohne über das Ende zu greifen
	var ids: Array[int] = [1, 2, 3]
	for language: String in LANGUAGES:
		var count := Rules.prompts(language).size()
		var rng := RandomNumberGenerator.new()
		var used: Array = []
		for i in count / 3:
			Rules.make_duels(ids, rng, used, count)
		var seen := {}
		for prompt: int in used:
			seen[prompt] = true
		_check(seen.size() == count / 3 * 3 and used.min() >= 0 and used.max() < count, "%s: Auslosung greift daneben: %s" % [language, used])


## Eine englische Partie bis zum Ende, ME spielt der Testbot, die Zeit läuft in Schritten.
func _test_bot_game() -> void:
	GameManager.server_language = "en"
	var had_bot := CmdLine.has_flag("bot")
	CmdLine.get_args()["bot"] = ""
	await _start_game([1, 2, 3, 4] as Array[int])
	var written := 0
	var voted := 0
	var stage := -1
	for step in 2000:
		if _game._stage == _game.Stage.DONE:
			break
		if _game._stage != stage:
			stage = _game._stage
			if stage == _game.Stage.ANSWER:
				_others_answer()
		var duel: Dictionary = _game._duels[maxi(0, _game._duel_index)]
		if stage == _game.Stage.REVEAL and duel.get("counted") == null:
			duel["counted"] = true
			var side := _author_side(duel, ME)
			if side >= 0:
				written += int(Rules.bot_answers("en").has(duel["answers"][side]) and not duel["auto"][side])
			else:
				voted += int(duel["votes"].has(ME))
		_game._process(0.5)
	if not had_bot:
		CmdLine.get_args().erase("bot")
	_check(_game._stage == _game.Stage.DONE, "Partie mit Bot endet nicht")
	_game.finish_now()
	_check(not _ranking.is_empty(), "Partie mit Bot ohne Rangliste")
	_check(written == 4 and voted == 4, "Bot schrieb %d von 4 englischen Pointen und stimmte %d von 4 Mal ab" % [written, voted])


func _test_layout(language: String) -> void:
	GameManager.server_language = language
	get_window().size = Vector2i(1280, 720)
	PartyTheme.install() # Schrift und Zeilenhöhe wie im Spiel
	var ids: Array[int] = []
	for i in 12:
		ids.append(i + 1)
	await _start_game(ids)
	_check_facing("in der Reihe")
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var hud: Control = _game._hud
	hud.show_answering("Ein sehr langer Lückentext mit vielen Wörtern, der die ganze erlaubte Länge von 110 Zeichen benötigt, ja: ___", 1, 2, false)
	await _check_screen(screen, "längste Eingabe")
	var longest := 0
	var texts := Rules.prompts(language)
	for i in texts.size():
		if texts[i].length() > texts[longest].length():
			longest = i
	hud.show_answering(texts[longest], 1, 2, false)
	await _check_screen(screen, "Eingabe")
	var answer := "W".repeat(Rules.ANSWER_MAX)
	_game._on_duel(0, 12, longest, answer, "Ein kurzer Witz mit Wörtern, die umbrechen müssen, bis es passt", 12.0, true)
	await _check_screen(screen, "Duell")
	for i in 2:
		_check(hud._cards[i].get_global_rect().size.y < 150.0, "Pointe sprengt die Karte")
		# Der Zipfel der Sprechblase sitzt fest unter 112 Pixeln, höher darf sie nicht werden
		_check(hud._cards[i].size.y < 113.0, "Sprechblase wächst über ihren Zipfel: %s" % hud._cards[i].size)
	_game._on_reveal(0, [11, 12, 6, 4, 600, 400, -1, false, false, true], _game._points)
	var lowest := await _check_screen(screen, "Auflösung")
	_check_facing("am Mikrofon")
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var head := camera.unproject_position(figure.global_position + Vector3.UP * 1.7)
		var feet := camera.unproject_position(figure.global_position)
		_check(screen.has_point(head) and head.y > lowest + 20.0, "Figur %d hinter der Anzeige: Kopf %s, Anzeige bis %d" % [id, head, lowest])
		_check(feet.y < screen.size.y - 10.0, "Figur %d unten abgeschnitten: Füße bei %s" % [id, feet])
	var gap: float = _game._characters[11].position.distance_to(_game._characters[12].position)
	_check(gap > 3.0, "Autoren stehen zu eng: %.1f" % gap)


## Alle Figuren schauen zur Kamera (Publikum), nicht mit dem Rücken zu ihr. Eine Figur blickt
## entlang −Z ihrer Drehung; die Ränder der Reihe sehen die Kamera schräg (bis gut 30°).
func _check_facing(where: String) -> void:
	var camera: Camera3D = _game.get_node("Camera")
	for id: int in _game._characters:
		var figure: Node3D = _game._characters[id]
		var look := -figure.global_basis.z
		var to_camera := camera.global_position - figure.global_position
		to_camera.y = 0.0
		_check(look.dot(to_camera.normalized()) > 0.7, "Figur %d %s schaut nicht zur Kamera (Blick %s)" % [id, where, look])


## Prüft, dass alles im Bild ist, und gibt die Unterkante der Anzeigen zurück.
func _check_screen(screen: Rect2, what: String) -> float:
	await get_tree().process_frame
	await get_tree().process_frame
	var lowest := 0.0
	for node: Control in _game._hud.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button or node is PanelContainer or node is LineEdit):
			_check(screen.grow(1.0).encloses(node.get_global_rect()), "%s: ragt hinaus: %s %s" % [what, node.name, node.get_global_rect()])
			lowest = maxf(lowest, node.get_global_rect().end.y)
	var prompt: Label = _game._hud._prompt
	_check(prompt.get_line_count() <= 2, "%s: Lückentext braucht %d Zeilen" % [what, prompt.get_line_count()])
	return lowest
