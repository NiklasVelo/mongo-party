extends Node
## Messreihe für „Verstecken“ im Team-Modus: ganze Partien nur mit Bots, alle Figuren in einem Prozess, ohne Netz und ohne Fenster
## (kein Test). Die Sucher kennen kein Versteck, sie laufen die Karte ab (tools/verstecken_messen.gd, „sucht“). Frage: Gewinnt das
## kleinere Team so oft wie das größere?
##   godot --headless --fixed-fps 60 --path . res://tools/verstecken_messreihe.tscn -- --spieler 5 --partien 4 --saat 1
##   --variante alle   Gegenprobe: Auch im größeren Team spielen immer alle mit
## 5 Spieler = 3 gegen 2, 7 = 4 gegen 3, 8 = 3 gegen 3 gegen 2, gerade Zahlen darunter = gleich große Teams.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const Measure := preload("res://tools/verstecken_messen.gd")
const GameScene := preload("res://minigames/verstecken/verstecken.tscn")
const SIZES := { 4: [2, 2], 5: [3, 2], 6: [3, 3], 7: [4, 3], 8: [3, 3, 2], 9: [5, 4], 11: [4, 4, 3], 12: [4, 4, 4] }


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.SERVER # ohne Kamera und Anzeigen
	GameManager.set_process(false)
	var sizes: Array = SIZES[CmdLine.get_value("spieler", "5").to_int()]
	var first := CmdLine.get_value("saat", "1").to_int()
	var small := [0, 0, 0] # Siege des kleinsten Teams, Niederlagen, geteilt
	for run in range(first, first + CmdLine.get_value("partien", "4").to_int()):
		var scores: Array = await _play(sizes, run)
		var rest := scores.slice(0, -1) # das letzte Team ist das kleinste
		var lead: float = scores[-1] - rest.max()
		small[2 if is_zero_approx(lead) else (0 if lead > 0.0 else 1)] += 1
		print("PARTIE %s saat=%d punkte=%s" % [sizes, run, scores])
	print("VERSTECKEN-REIHE %s: das kleinste Team gewinnt %d, verliert %d, geteilt %d" % [sizes, small[0], small[1], small[2]])
	get_tree().quit()


func _play(sizes: Array, run: int) -> Array:
	seed(run * 7919)
	GameManager.round_seed = run # alle drei Karten reihum
	NetworkManager.players.clear()
	var ids: Array[int] = []
	var teams: Array = []
	for size: int in sizes:
		teams.append([])
		for i in size:
			ids.append(ids.size() + 1)
			teams[-1].append(ids[-1])
			NetworkManager.players[ids[-1]] = { "name": "Bot %d" % ids[-1], "color": ids[-1] - 1, "ready": true, "order": ids[-1], "cosmetics": {} }
	var game: Minigame = GameScene.instantiate()
	game.set_script(TeamGame)
	game.info = MinigameRegistry.get_info("verstecken")
	game.players = ids
	game.teams = teams
	GameManager.participants = ids
	GameManager.minigame = game
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	add_child(game)
	game.brain = "sucht"
	game.everyone = CmdLine.get_value("variante") == "alle"
	game.setup(ids, teams)
	for i in 2:
		await get_tree().physics_frame
	game.prepare_bots()
	game.start()
	while game._state != game.State.DONE:
		await get_tree().physics_frame
	var scores: Array = game._team_scores.duplicate()
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager.minigame = null
	game.free()
	await get_tree().physics_frame
	return scores


class TeamGame extends Measure.BotGame:
	var everyone := false

	func _line_up(present: Array[int]) -> Array[int]:
		return present if everyone else super(present)

	func _set_state(state: State, duration: float) -> void:
		if state == State.SEEK:
			seek_time = duration
		super(state, duration)

	func _on_prepare(data: Dictionary) -> void:
		super(data)
		for id: int in _minds: # neuer Durchgang, alles vergessen: Sonst suchte schlechter, wer zum zweiten Mal dran ist
			_minds[id].merge({ "path": PackedVector2Array(), "seen": {}, "aim": Vector3.INF, "hint": 0, "tap": 0.0 }, true)

	func _end_round() -> void:
		super()
		_timer = 0.1 # die Auflösung sieht hier niemand
