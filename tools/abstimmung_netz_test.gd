extends Node
## Ein Rechner im Netztest der Abstimmung, gestartet von tools/abstimmung_lauf.sh:
##   --server --signal DATEI     Server; startet mit drei Spielern die Abstimmung und legt die Datei an, sobald gelost wird
##   --name X --card N           Client, stimmt für Karte N, zeigt die Auslosung und meldet, was er gesehen hat
##   … --leave                   verlässt den Server mitten in der Auslosung
##   … --late --signal DATEI     tritt erst mitten in der Auslosung bei
## Jeder Rechner druckt „AUSLOSUNG Gewinner Weg“; das Lauf-Skript vergleicht die Zeilen.

const CmdLine := preload("res://core/cmdline.gd")
const VoteDraw := preload("res://core/vote_draw.gd")
const VoteScreen := preload("res://ui/vote_screen.gd")
const OPTIONS := ["sumo_ring", "kartrennen", "tasten_duell"]

var _failed := 0
var _winner := -1 # Gewinner, wie er im Zustand des Servers steht
var _path: Array[int] = []
## Minispiel und Spieler im Moment, in dem es nach der Auslosung weitergeht. Sofort gemerkt, denn die anderen
## Rechner sind kurz danach fertig und gehen.
var _next_game := ""
var _next_names: Array = []


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("FEHLER  Zeit abgelaufen")
		get_tree().quit(1))
	GameManager.state_changed.connect(_on_state)
	var port := CmdLine.get_value("port", "7991").to_int()
	if CmdLine.has_flag("server"):
		await _serve(port)
	else:
		await _play(port)
	print("ENDE %s" % ("ok" if _failed == 0 else "FEHLER"))
	get_tree().quit(1 if _failed > 0 else 0)


func _on_state() -> void:
	if GameManager.phase == GameManager.Phase.VOTE and GameManager.vote["winner"] >= 0 and _winner < 0:
		_winner = GameManager.vote["winner"]
		_path = VoteDraw.path(VoteDraw.counts(GameManager.vote), _winner, GameManager.vote["first"])
		print("AUSLOSUNG %d %s" % [_winner, _path])
	elif _winner >= 0 and _next_game == "" and GameManager.phase != GameManager.Phase.VOTE:
		_next_game = GameManager.minigame_id
		_next_names = NetworkManager.players.values().map(func(p: Dictionary) -> String: return p["name"])


func _serve(port: int) -> void:
	# Vorher laden: Der Server lädt das Minispiel beim Phasenwechsel, das soll nicht als Auslosung mitzählen
	var scenes := OPTIONS.map(func(id: String) -> PackedScene:
		return load(GameManager.MinigameRegistry.get_info(id).scene_path))
	_check(not scenes.has(null), "Minispiele geladen")
	NetworkManager.start_dedicated_server(port)
	await _wait_for("drei Spieler", func() -> bool: return NetworkManager.players.size() == 3)
	GameManager.round_index = 1
	GameManager.vote = { "options": OPTIONS.duplicate(), "votes": {}, "winner": -1, "first": 0 }
	GameManager._set_phase(GameManager.Phase.VOTE)
	await _wait_for("Auslosung beginnt", func() -> bool: return _winner >= 0)
	var start := Time.get_ticks_msec()
	FileAccess.open(CmdLine.get_value("signal"), FileAccess.WRITE).store_string("los")
	await _wait_for("Auslosung endet von selbst", func() -> bool: return _next_game != "")
	var took := (Time.get_ticks_msec() - start) / 1000.0
	_check(took < 5.0, "Auslosung dauert %.1f s, trotz Kommen und Gehen" % took)
	_check(_next_game == OPTIONS[_winner], "das ausgeloste Minispiel kommt (%s)" % _next_game)
	_check(not _next_names.has("Ben") and _next_names.has("Dora"), "Ben ist weg, Dora ist da: %s" % [_next_names])
	await get_tree().create_timer(2.0).timeout


func _play(port: int) -> void:
	if CmdLine.has_flag("late"):
		await _wait_for("Signal des Servers", func() -> bool: return FileAccess.file_exists(CmdLine.get_value("signal")), 500)
	NetworkManager.join_game(CmdLine.get_value("name"), "127.0.0.1", port)
	await _wait_for("Abstimmung", func() -> bool: return NetworkManager.has_joined() and GameManager.phase == GameManager.Phase.VOTE)
	var screen: Control = VoteScreen.new()
	add_child(screen)
	if not CmdLine.has_flag("late"):
		screen._choose(CmdLine.get_value("card").to_int())
	await _wait_for("Auslosung läuft", func() -> bool: return screen._revealing)
	_check(screen._path == _path, "Bildschirm zeigt den Weg des Servers")
	if CmdLine.has_flag("leave"):
		await get_tree().create_timer(0.6).timeout
		_check(not screen._settled, "geht mitten in der Auslosung")
		NetworkManager.leave()
		return
	await _wait_for("Licht rastet ein", func() -> bool: return screen._settled)
	_check(screen._path[screen._hop] == _winner and screen._cards[_winner].active, "Licht steht auf dem Gewinner")
	await _wait_for("es geht weiter", func() -> bool: return _next_game != "")
	_check(_next_game == OPTIONS[_winner], "das ausgeloste Minispiel kommt")


func _wait_for(what: String, ready: Callable, tries := 300) -> void:
	for i in tries:
		if ready.call():
			break
		await get_tree().create_timer(0.05).timeout
	_check(ready.call(), what)


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok     " if ok else "FEHLER ", what])
	if not ok:
		_failed += 1
