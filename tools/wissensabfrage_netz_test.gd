extends Node
## Ein Rechner im Netztest der Wissensabfrage, gestartet von tools/wissensabfrage_lauf.sh:
##   --server             Server: stellt vier Fragen und vergleicht, was die beiden Clients davon zeigen
##   --name N --lang L    Client: liest die Frage in seiner Sprache und klickt die Antwort mit dem richtigen Text
## Der Client, der nicht deutsch spielt, antwortet bei der zweiten Frage absichtlich falsch. Endet mit 0 (alles gut) oder 1.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")
## Kennung -> was die Clients zeigen müssen: [deutsch, englisch], je Frage und Lösung.
## Die zweite ist im Englischen eine andere Frage.
const WANTED := {
	"geo-002": [["Welcher Ozean ist der größte?", "Pazifischer Ozean"], ["Which ocean is the largest?", "Pacific Ocean"]],
	"neu-330": [["Welches dieser Wörter ist ein Palindrom?", "Rentner"], ["Which of these words is a palindrome?", "Rotator"]],
	"neu-371": [["Wie viel Prozent Wasser enthält eine Gurke ungefähr?", "Lösung: 96 %"], ["Roughly what percentage of a cucumber is water?", "Answer: 96%"]],
	"neu-333": [["Wie viele Karten hat ein Skatblatt?", "32"], ["How many cards are there in a standard deck without jokers?", "52"]],
}

var _failed := 0
var _game: Minigame
var _ready_clients := {}
var _seen := {} # nur Server: "Frage Sprache" -> [Frage, Lösung, Platz der Lösung]


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/wissensabfrage_lauf.sh"):
		return
	get_tree().create_timer(40.0).timeout.connect(func() -> void: get_tree().quit(1))
	GameManager.set_process(false)
	var port := CmdLine.get_value("port", "7991").to_int()
	if CmdLine.has_flag("server"):
		NetworkManager.start_dedicated_server(port)
		await _serve()
	else:
		await _play(port)
	print("QUIZ %s %s" % [CmdLine.get_value("lang", "server"), "ok" if _failed == 0 else "FEHLER"])
	get_tree().quit(1 if _failed > 0 else 0)


func _build(players: Array[int]) -> void:
	var info := MinigameRegistry.get_info("wissensabfrage")
	GameManager.participants = players
	GameManager._viewers.assign(players) # an die schickt der Server
	GameManager.minigame_id = info.id
	GameManager.phase = GameManager.Phase.PLAYING
	_game = (load(info.scene_path) as PackedScene).instantiate()
	_game.name = "Minigame"
	_game.info = info
	_game.players = players
	GameManager.minigame = _game
	add_child(_game)
	_game.setup(players, [])


func _serve() -> void:
	await _wait_for("zwei Clients", func() -> bool: return _ready_clients.size() == 2)
	var players: Array[int] = []
	players.assign(_ready_clients.keys())
	_build(players)
	_rpc_start.rpc(players)
	_game._questions = WANTED.keys().map(func(id: String) -> Dictionary: return QuestionBank.find(id))
	await _wait_for("Clients im Spiel", func() -> bool: return _ready_clients.values().all(func(count: int) -> bool: return count == 2))
	_game.start()
	for id: String in WANTED:
		var number: int = WANTED.keys().find(id) + 1
		await _wait_for("Antworten auf " + id, func() -> bool: return _game._number == number and _game._answers.size() == 2)
		_game._timer = 0.0
		await _wait_for("beide zeigen " + id, func() -> bool: return _seen.has(id + " de") and _seen.has(id + " en"))
		for i in 2:
			var shown: Array = _seen.get("%s %s" % [id, ["de", "en"][i]], ["", "", -1])
			_check(shown.slice(0, 2) == WANTED[id][i], "%s: %s" % [["de", "en"][i], shown])
		if QuestionBank.find(id)["type"] == "choice":
			_check(_seen[id + " de"][2] == _seen[id + " en"][2] and _seen[id + " de"][2] == _game._correct_index, "gleicher Platz der Lösung")
		_game._timer = 0.0
	var lives: Dictionary = {}
	for player in players:
		lives[NetworkManager.get_player_name(player)] = _game._lives[player]
	_check(lives == { "Anna": 3, "Ben": 2 }, "Auswertung auf dem Server: Leben %s" % lives)
	_rpc_end.rpc()
	await get_tree().create_timer(0.5).timeout


func _play(port: int) -> void:
	var language := CmdLine.get_value("lang")
	Languages.apply(language)
	NetworkManager.join_game(CmdLine.get_value("name"), "127.0.0.1", port)
	await _wait_for("Beitritt", func() -> bool: return NetworkManager.has_joined() and NetworkManager.players.size() == 2)
	_rpc_ready.rpc_id(1)
	await _wait_for("Runde", func() -> bool: return _game != null)
	var column := ["de", "en"].find(language)
	for id: String in WANTED:
		await _wait_for("Frage " + id, func() -> bool: return _game._current.get("id") == id)
		if _game._current.get("id") != id:
			return
		_check(not _game._current.has("correct"), "Client kennt die Lösung noch nicht")
		var hud: QuizHud = _game._hud
		if _game._current["type"] == "choice":
			var pick: int = _game._current["answers"].find(WANTED[id][column][1])
			hud._choice_buttons[pick if language == "de" or id != "neu-330" else (pick + 1) % 4].pressed.emit()
		else:
			hud._slider.value = QuestionBank.to_slider(_game._current, QuestionBank.find(id)["answer"])
			hud._lock_button.pressed.emit()
		await _wait_for("Auflösung " + id, func() -> bool: return _game._state == _game.State.REVEAL)
		var right := -1
		var solution := hud._value_label.text
		if _game._current["type"] == "choice": # die hervorgehobene Antwort
			right = range(4).filter(func(i: int) -> bool: return hud._choice_buttons[i].modulate == Color.WHITE)[0]
			solution = hud._choice_buttons[right].text.get_slice("\n", 0).substr(4)
		_rpc_shown.rpc_id(1, "%s %s" % [id, language], [hud._question.text, solution, right])
	await _wait_for("Ende", func() -> bool: return _game == null)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	_ready_clients[id] = _ready_clients.get(id, 0) + 1


@rpc("authority", "call_remote", "reliable")
func _rpc_start(players: Array[int]) -> void:
	_build(players)
	_game.start()
	_game._hud.show()
	_rpc_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shown(key: String, shown: Array) -> void:
	_seen[key] = shown


@rpc("authority", "call_remote", "reliable")
func _rpc_end() -> void:
	_game = null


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
