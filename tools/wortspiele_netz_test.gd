extends Node
## Ein Rechner im Netztest von Kritzel-Raten und Fast Typers, gestartet von tools/wortspiele_lauf.sh:
##   --server --server-lang en   Server: englische Serversprache, zwei Durchgänge Kritzel-Raten, dann ein Text
##   --name N --lang L           Client: eigene Sprache nur für die Anzeigen; die Serversprache kommt vom Server
## Jeder Client zeichnet einmal und rät einmal, danach tippen beide denselben Text ab. Endet mit 0 (alles gut) oder 1.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
## Vom Server gestellte Wörter und wie der Rater sie tippt
const WORDS := { "ice cream": "ICE-CREAM", "jack-o'-lantern": "Jack o’ Lantern" }
const MASKS := { "ice cream": "___ _____", "jack-o'-lantern": "____-_'-_______" }

var _failed := 0
var _game: Node # ohne Typ Minigame, der Test greift auf Inneres der Spiele zu
var _players: Array[int] = []
var _arrived := {} # nur Server: Schritt -> Meldungen der Clients
var _task := {} # nur Client: letzte Aufgabe vom Server


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/wortspiele_lauf.sh"):
		return
	get_tree().create_timer(60.0).timeout.connect(func() -> void: get_tree().quit(1))
	GameManager.set_process(false)
	var port := CmdLine.get_value("port", "7991").to_int()
	if CmdLine.has_flag("server"):
		NetworkManager.start_dedicated_server(port)
		await _serve()
	else:
		await _play(port)
	print("WORTSPIELE %s %s" % [CmdLine.get_value("lang", "server"), "ok" if _failed == 0 else "FEHLER"])
	get_tree().quit(1 if _failed > 0 else 0)


func _build(id: String) -> void:
	if _game:
		_game.free()
	var info := MinigameRegistry.get_info(id)
	GameManager.participants = _players
	GameManager._viewers.assign(_players) # an die schickt der Server
	GameManager.minigame_id = id
	GameManager.phase = GameManager.Phase.PLAYING
	_game = (load(info.scene_path) as PackedScene).instantiate()
	_game.name = "Minigame"
	_game.info = info
	_game.players = _players
	GameManager.minigame = _game
	add_child(_game)
	_game.setup(_players, [])


# --- Server ------------------------------------------------------------------------------

func _serve() -> void:
	_check(GameManager.server_language == "en" and not GameManager.unavailable_modes().has("kritzel_raten")
			and not GameManager.unavailable_modes().has("fast_typers"), "beide Spiele sind auf Englisch freigeschaltet")
	await _all_clients("bereit")
	_players.assign(multiplayer.get_peers())

	await _open("kritzel_raten")
	_check(_game._words.size() >= 100 and WORDS.keys().all(_game._words.has), "Server zieht englische Wörter")
	_game._words.assign(WORDS.keys())
	_game.start()
	var guessers := {}
	for number in 2:
		await _wait_for("Durchgang %d" % (number + 1), func() -> bool: return _game._turn == number + 1)
		var word: String = _game._word
		var guesser: int = _players.filter(func(id: int) -> bool: return id != _game._drawer)[0]
		guessers[guesser] = true
		_check(_game._mask == MASKS[word], "Maske „%s“" % _game._mask)
		for id in _players:
			_rpc_task.rpc_id(id, { "step": "runde %d" % number, "word": word, "drawer": _game._drawer })
		await _all_clients("runde %d" % number)
		_check(_game._phase == _game.Phase.REVEAL and _game._guessed_by == guesser, "„%s“ erraten" % word)
		_game._phase_timer = 0.0
	_check(guessers.size() == 2, "jeder hat einmal geraten")
	_check(_players.all(func(id: int) -> bool: return _game._points[id] == 4), "Punkte: %s" % _game._points)

	await _open("fast_typers")
	_game.start()
	_rpc_task.rpc({ "step": "tippen", "text": _game._text })
	_check(_game.Texts.load_language("en").has(_game._text), "englischer Text: " + _game._text)
	# Zeit vorspulen, und zwar vor jedem Abholen des Netzes: Der Server soll die schnellen Tasten des Tests annehmen. Je Bild
	# kommt von jedem Client höchstens ein Block an (_type_text), dafür reicht das Guthaben dann immer.
	var fast_forward := func() -> void: _game._start_msec -= 4000
	get_tree().process_frame.connect(fast_forward)
	await _all_clients("tippen")
	get_tree().process_frame.disconnect(fast_forward)
	_check(_players.all(func(id: int) -> bool: return _game._referees[id].typist.is_done() and _game._referees[id].epoch == 0),
			"beide haben den Text beim Server fertig getippt")
	_rpc_task.rpc({ "step": "ende" })
	await get_tree().create_timer(0.5).timeout


func _open(id: String) -> void:
	_build(id)
	_rpc_open.rpc(id, _players)
	await _all_clients(id)


func _all_clients(step: String) -> void:
	await _wait_for("beide Clients: " + step, func() -> bool: return _arrived.get(step, []).size() == 2)


# --- Client ------------------------------------------------------------------------------

func _play(port: int) -> void:
	var language := CmdLine.get_value("lang")
	Languages.apply(language)
	NetworkManager.join_game(CmdLine.get_value("name"), "127.0.0.1", port)
	await _wait_for("Beitritt", func() -> bool: return NetworkManager.has_joined() and NetworkManager.players.size() == 2)
	await _wait_for("Serversprache kommt vom Server", func() -> bool: return GameManager.server_language == "en")
	_check(Languages.active() == language, "eigene Sprache bleibt " + language)
	_rpc_arrived.rpc_id(1, "bereit")
	for number in 2:
		await _draw_or_guess("runde %d" % number, language)
	await _type_text(language)
	await _wait_for("Ende", func() -> bool: return _task.get("step") == "ende")


func _draw_or_guess(step: String, language: String) -> void:
	await _wait_for(step, func() -> bool: return _task.get("step") == step and _game._phase == _game.Phase.DRAW \
			and _game._drawer == _task["drawer"])
	var word: String = _task.get("word", "")
	_check(_game._words.has(word) and not _game._words.has("Löffel"), "Wortliste der Bots ist englisch")
	_check(_game._mask == MASKS.get(word), "Maske „%s“" % _game._mask)
	_check(_game._status_label.text.begins_with("Durchgang" if language == "de" else "Round"), "Anzeige: " + _game._status_label.text)
	if _game._drawer == _game.local_id():
		await _wait_for("Zeichner bekommt „%s“" % word, func() -> bool: return _game._secret == word)
		_game.rpc_server(&"_rpc_stroke", PackedVector2Array([Vector2(100, 100), Vector2(300, 200)]), Color.BLACK, 9.0)
	else:
		_check(_game._secret == "", "Rater kennt das Wort nicht")
		_game.rpc_server(&"_rpc_guess", word + "s")
		await _wait_for("Hinweis", func() -> bool: return _chat().contains("Knapp" if language == "de" else "Close"))
		await get_tree().create_timer(0.7).timeout # höchstens zwei Tipps pro Sekunde
		_game.rpc_server(&"_rpc_guess", WORDS[word])
	await _wait_for("Auflösung", func() -> bool: return _game._phase == _game.Phase.REVEAL)
	_check(_chat().contains(("Das Wort war: " if language == "de" else "The word was: ") + word), "Auflösung im Chat")
	_check(_game._drawer != _game.local_id() or not _chat().contains(word + "s"), "Tipp mit dem Wort bleibt geheim")
	_rpc_arrived.rpc_id(1, step)


func _type_text(language: String) -> void:
	await _wait_for("Text", func() -> bool: return _task.get("step") == "tippen" and _game.get("_typist") != null)
	_check(_game._text == _task.get("text"), "derselbe Text wie beim Server")
	_check(_game._keycaps.has("'") and not _game._keycaps.has("Ü"), "QWERTY-Tastatur")
	_check(_game._status_label.text.begins_with("Wer ist" if language == "de" else "Who's"), "Anzeige: " + _game._status_label.text)
	# Der eine hat eine Tastatur mit typografischem Apostroph
	var text: String = _game._text.replace("'", "’" if language == "de" else "'")
	for i in text.length():
		_game._press(text[i])
		if i % 30 == 29:
			# Erst weiter, wenn der Server den Block hat: Hängt er kurz, kämen sonst mehrere auf einmal an, und das lehnt er ab
			await _wait_for("Block bis Zeichen %d beim Server" % (i + 1), func() -> bool:
				return _game._progress[_game.local_id()] >= _game._typist.get_progress())
	_check(_game._typist.is_done(), "Text fertig getippt")
	await _wait_for("im Ziel", func() -> bool: return _game._finished_at.has(_game.local_id()))
	_rpc_arrived.rpc_id(1, "tippen")


func _chat() -> String:
	return _game._chat.get_parsed_text()


# --- Netz --------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_arrived(step: String) -> void:
	_arrived.get_or_add(step, []).append(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _rpc_open(id: String, players: Array[int]) -> void:
	_players = players
	_build(id)
	_game.start()
	_rpc_arrived.rpc_id(1, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_task(task: Dictionary) -> void:
	_task = task


func _wait_for(what: String, ready: Callable) -> void:
	for i in 400:
		if ready.call():
			return
		await get_tree().create_timer(0.05).timeout
	_check(false, what)


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok     " if ok else "FEHLER ", what])
	if not ok:
		_failed += 1
