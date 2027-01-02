extends Node
## Ein Rechner im Netztest von Spelling Bee, gestartet von tools/spelling_bee_lauf.sh:
##   --server --server-lang en   Server: spielt drei Runden mit englischen Wörtern
##   --name N --lang L           Client: tippt mit echten Tastendrücken, was sein Rechner vorliest
## Die Sprache der Runde kommt nur über den Zustand des Servers zu den Clients. In der ersten Runde tippt der deutsche
## alles groß (zählt auf Englisch), in der dritten der englische falsch.
##   --haenger MS                nur Server: hängt im zweiten Zug so lange, während vorgelesen wird. Der Client läuft weiter
##                               und tippt sofort; seine Antwort muss trotzdem gelten.
## Danach ein Zug „Zeichensalat“ mit allen Zeichen auf einmal: Anna tippt sie, Ben liest mit, der Server lässt sie gelten.
## Endet mit 0 (alles gut) oder 1.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const WordList := preload("res://minigames/spelling_bee/word_list.gd")
const WordAudio := preload("res://minigames/spelling_bee/word_audio.gd")
const Rules := preload("res://minigames/spelling_bee/rules.gd")
const ROUNDS := 3
const HINTS := {
	"de": ["Hör gut zu – Groß und klein ist egal!", "Richtig!", "Richtig wäre:  %s", "Anna gewinnt!"],
	"en": ["Listen carefully – capitals don't matter!", "Correct!", "Correct spelling:  %s", "Anna wins!"],
}

var _failed := 0
var _game: Minigame
var _ready_clients := {}
var _heard := {} # nur Server: Sprache -> [Wort, Länge der Aufnahme] je Runde
var _words: Array[String] = [] # nur Server


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/spelling_bee_lauf.sh"):
		return
	get_tree().create_timer(90.0).timeout.connect(func() -> void: get_tree().quit(1))
	GameManager.set_process(false)
	var port := CmdLine.get_value("port", "7991").to_int()
	if CmdLine.has_flag("server"):
		NetworkManager.start_dedicated_server(port)
		await _serve()
	else:
		await _play(port)
	print("BEE %s %s" % [CmdLine.get_value("lang", "server"), "ok" if _failed == 0 else "FEHLER"])
	get_tree().quit(1 if _failed > 0 else 0)


func _build(players: Array[int], mutation := "") -> void:
	if _game:
		_game.free() # die neue Runde braucht denselben Namen im Baum
	var info := MinigameRegistry.get_info("spelling_bee")
	GameManager.participants = players
	GameManager._viewers.assign(players) # an die schickt der Server
	GameManager.minigame_id = info.id
	_game = (load(info.scene_path) as PackedScene).instantiate()
	_game.name = "Minigame"
	_game.info = info
	_game.players = players
	_game.mutation = mutation
	GameManager.minigame = _game
	add_child(_game)
	_game.setup(players, [])


func _serve() -> void:
	_check(GameManager.server_language == "en", "Serversprache „%s“" % GameManager.server_language)
	_check(not GameManager.unavailable_modes().has("spelling_bee"), "auf Englisch wird das Spiel ausgelost")
	await _wait_for("zwei Clients", func() -> bool: return _ready_clients.size() == 2)
	var players: Array[int] = []
	players.assign(_ready_clients.keys())
	_build(players)
	_rpc_start.rpc(players)
	await _wait_for("Clients im Spiel", func() -> bool: return _ready_clients.values().all(func(count: int) -> bool: return count == 2))
	var ranking := []
	_game.finished.connect(func(result: Array) -> void: ranking.assign(result))
	GameManager.phase = GameManager.Phase.PLAYING # erst jetzt läuft die Uhr des Servers
	_game.start()
	while _game._server_state != _game.State.DONE and _failed == 0:
		var turn: int = _game._turn
		await _wait_for("nächster Zug nach %d" % turn, func() -> bool: return _game._turn > turn or _game._server_state == _game.State.DONE)
		if _game._turn > turn:
			_words.append(_game._word)
			if turn == 1 and CmdLine.has_flag("haenger"):
				await get_tree().create_timer(0.3).timeout
				OS.delay_msec(CmdLine.get_value("haenger").to_int())
	await _wait_for("Endstand", func() -> bool: return not ranking.is_empty())
	_check(_words.size() == ROUNDS * 2, "%d Züge: %s" % [_words.size(), _words])
	for word in _words:
		_check(range(1, 7).any(func(level: int) -> bool: return WordList.words(level).has(word)) and WordAudio.has(word)
				and word == word.to_lower(), "englisches Wort mit Aufnahme: " + word)
	var alive: Array = _game._rules.alive.map(func(id: int) -> String: return NetworkManager.get_player_name(id))
	_check(alive == ["Anna"], "übrig: %s" % [alive])
	await _wait_for("Berichte der Clients", func() -> bool: return _heard.size() == 2)
	var wanted: Array = _words.map(func(word: String) -> Array: return [word, snappedf(WordAudio.length(word), 0.001)])
	for language: String in ["de", "en"]:
		_check(_heard.get(language, []) == wanted, "%s hört dieselben Aufnahmen: %s" % [language, _heard.get(language)])
	await _serve_symbols(players)
	_rpc_end.rpc()
	await get_tree().create_timer(0.5).timeout


func _serve_symbols(players: Array[int]) -> void:
	await _wait_for("Clients fertig", func() -> bool: return _ready_clients.values().all(func(count: int) -> bool: return count == 3))
	_build(players, Rules.SYMBOLS_MODE)
	_game._timer = 1000.0 # den Zug gibt der Test vor
	_rpc_start.rpc(players, Rules.SYMBOLS_MODE)
	await _wait_for("Clients im Zeichensalat", func() -> bool: return _ready_clients.values().all(func(count: int) -> bool: return count == 4))
	var anna: int = players.filter(func(id: int) -> bool: return NetworkManager.get_player_name(id) == "Anna")[0]
	_game._send_turn({ "turn": 1, "active": [anna] as Array[int], "word": Rules.SYMBOLS, "round": 1, "rounds": 8, "level": 1, "final": 0 })
	await _wait_for("Antwort auf die Zeichen", func() -> bool: return _game._server_state == _game.State.RESULT)
	_check(_game._answers.get(anna, {}).get("text") == Rules.SYMBOLS and _game._answers[anna]["ok"], "Zeichen gelten: %s" % _game._answers)
	await _wait_for("Clients haben das Ergebnis", func() -> bool: return _ready_clients.values().all(func(count: int) -> bool: return count == 5))


func _play_symbols(language: String) -> void:
	await _wait_for("Zug mit Zeichen", func() -> bool: return _game._symbols and _game._turn == 1 and _game._state == _game.State.SHOW)
	var shown := func() -> String: return _game._big_label.get_parsed_text()
	_check(shown.call() == Rules.SYMBOLS, "Zeichen sind zu sehen: " + shown.call())
	if _game._active.has(_game.local_id()):
		await _wait_for("Zeichen tippen", _game._can_type)
		for c in Rules.SYMBOLS:
			await _press(KEY_A, c)
		await get_tree().create_timer(0.5).timeout # so lange liest der andere mit
		await _press(KEY_ENTER)
	else:
		await _wait_for("Zeichen mitlesen", func() -> bool: return shown.call() == Rules.SYMBOLS + "_")
	await _wait_for("Ergebnis der Zeichen", func() -> bool: return _game._state == _game.State.RESULT)
	_check(shown.call() == Rules.SYMBOLS and _shown(_game._hint_label) == HINTS[language][1], "Ergebnis der Zeichen: %s %s" % [shown.call(), _shown(_game._hint_label)])
	_rpc_ready.rpc_id(1)


func _play(port: int) -> void:
	var language := CmdLine.get_value("lang")
	var texts: Array = HINTS[language]
	Languages.apply(language)
	NetworkManager.join_game(CmdLine.get_value("name"), "127.0.0.1", port)
	await _wait_for("Beitritt", func() -> bool: return NetworkManager.has_joined() and NetworkManager.players.size() == 2)
	await _wait_for("Serversprache", func() -> bool: return GameManager.server_language == "en")
	_rpc_ready.rpc_id(1)
	await _wait_for("Runde", func() -> bool: return _game != null)
	if _game == null:
		return
	_check(_game._umlauts.get_child_count() == 0, "keine Umlautknöpfe")
	var heard := []
	var mine := 0
	for turn in range(1, ROUNDS * 2 + 1):
		await _wait_for("Zug %d" % turn, func() -> bool: return _game._turn == turn and _game._state != _game.State.LEAD)
		if _game._turn != turn:
			return
		var word: String = _game._word
		var active: bool = _game._active.has(_game.local_id())
		_check(_game._voice.stream == WordAudio.stream_for(word) and _game._voice.stream != null, "%s wird vorgelesen" % word)
		_check(not _game._big_label.get_parsed_text().contains(word), "das Wort steht nicht da")
		heard.append([word, snappedf(_game._voice.stream.get_length(), 0.001)])
		if active:
			mine += 1
			_check(_shown(_game._hint_label) == texts[0], "Hinweis: " + _shown(_game._hint_label))
			await _wait_for("tippen", _game._can_type)
			var typing_from := Time.get_ticks_msec()
			var wrong := language == "en" and mine == ROUNDS
			for c in (word.to_upper() if language == "de" and mine == 1 else word):
				await _press(KEY_A, c)
			if wrong:
				await _press(KEY_X, "x")
			await _press(KEY_ENTER)
			print("Zug %d: %d Zeichen in %d ms getippt" % [turn, word.length(), Time.get_ticks_msec() - typing_from])
			await _wait_for("Ergebnis", func() -> bool: return _game._state == _game.State.RESULT)
			_check(_shown(_game._hint_label) == (texts[2] % word if wrong else texts[1]), "Ergebnis: " + _shown(_game._hint_label))
	_rpc_heard.rpc_id(1, language, heard)
	await _wait_for("Sieger", func() -> bool: return _game == null or _game._state == _game.State.DONE)
	if _game:
		_check(_game._big_label.get_parsed_text() == texts[3], "Sieger: " + _game._big_label.get_parsed_text())
	_rpc_ready.rpc_id(1)
	await _play_symbols(language)
	await _wait_for("Ende", func() -> bool: return _game == null)


## Was wirklich im Bild steht: Feste Texte übersetzt Godot erst beim Zeichnen.
func _shown(label: Label) -> String:
	return label.tr(label.text)


func _press(key: Key, letter := "") -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.unicode = letter.unicode_at(0) if pressed and letter != "" else 0
		event.pressed = pressed
		Input.parse_input_event(event)
	await get_tree().process_frame


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	_ready_clients[id] = _ready_clients.get(id, 0) + 1


@rpc("authority", "call_remote", "reliable")
func _rpc_start(players: Array[int], mutation := "") -> void:
	_build(players, mutation)
	GameManager.phase = GameManager.Phase.PLAYING
	_game.start()
	_rpc_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_heard(language: String, words: Array) -> void:
	_heard[language] = words


@rpc("authority", "call_remote", "reliable")
func _rpc_end() -> void:
	_game = null


func _wait_for(what: String, ready: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if ready.call():
			return
		await get_tree().create_timer(0.03).timeout
	_check(false, what)


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok     " if ok else "FEHLER ", what])
	if not ok:
		_failed += 1
