extends Node
## Test: Wann eine Runde Jump and Run endet (drei, zwei, ein Spieler, Weggang) und wer welchen Platz bekommt.
##   godot --headless --path . res://tools/jump_and_run_test.tscn
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")

const ID := "jump_and_run"
const STEP := 0.1

var _failed := 0
var _checks := 0
var _game: Node
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	await _three_players()
	await _two_players()
	await _alone()
	await _leave_after_finish()
	await _leave_before_finish()
	await _close_finish()
	await _not_arrived()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _three_players() -> void:
	await _begin(3)
	# Der Letzte steht kurz vor dem Ziel: trotzdem hinter allen Angekommenen
	_game._progress[3] = -_game._builder.finish_z - 0.1
	_tick()
	_check(not _ended(), "drei: läuft ohne Zieleinlauf")
	_arrive(2)
	_check(not _ended(), "drei: läuft, solange zwei unterwegs sind")
	_arrive(1)
	_check(_ended(), "drei: endet, wenn nur noch einer läuft")
	_check(_message() == "Rennen vorbei!", "drei: Meldung „%s“" % _message())
	_arrive(3)
	_check(not _game._finish_times.has(3), "drei: nach dem Ende kommt keiner mehr ins Ziel")
	_run_out()
	_check(_ranking == [[2], [1], [3]], "drei: Wertung %s" % [_ranking])
	await _finish_round()


func _two_players() -> void:
	await _begin(2)
	_arrive(2)
	_check(_ended(), "zwei: endet mit dem ersten Zieleinlauf")
	_check(_message() == "Rennen vorbei!", "zwei: Meldung „%s“" % _message())
	_run_out()
	_check(_ranking == [[2], [1]], "zwei: Wertung %s" % [_ranking])
	await _finish_round()


func _alone() -> void:
	await _begin(1)
	_tick()
	_check(not _ended(), "allein: läuft weiter")
	_arrive(1)
	_check(_ended(), "allein: endet im Ziel")
	_check(_message() != "Rennen vorbei!", "allein: keine Meldung über den Letzten")
	_run_out()
	_check(_ranking == [[1]], "allein: Wertung %s" % [_ranking])
	await _finish_round()
	await _begin(1)
	_time_up()
	_check(_ended() and _message() == "Zeit um!", "allein: Zeitlimit, Meldung „%s“" % _message())
	await _finish_round()


func _leave_after_finish() -> void:
	await _begin(3)
	_arrive(1)
	_leave(2)
	_tick()
	_check(_ended(), "Weggang mit Zieleinlauf: endet")
	_check(_message() == "Rennen vorbei!", "Weggang mit Zieleinlauf: Meldung „%s“" % _message())
	_run_out()
	_check(_ranking.size() > 0 and _ranking[0] == [1], "Weggang mit Zieleinlauf: Wertung %s" % [_ranking])
	await _finish_round()


func _leave_before_finish() -> void:
	await _begin(3)
	_leave(2)
	_leave(3)
	_tick()
	_check(not _ended(), "Weggang ohne Zieleinlauf: läuft weiter")
	_time_up()
	_check(_ended() and _message() == "Zeit um!", "Weggang ohne Zieleinlauf: Zeitlimit, Meldung „%s“" % _message())
	await _finish_round()


func _close_finish() -> void:
	await _begin(5)
	_game._clock = 60.0
	_arrive(2)
	_arrive(1) # STEP = 0,1 s später
	_place_in_finish(3)
	_place_in_finish(4)
	_tick()
	_check(_game._finish_times[3] == _game._finish_times[4], "dicht: 3 und 4 haben dieselbe Zielzeit")
	_run_out()
	_check(_ranking == [[2], [1], [3, 4], [5]], "dicht: Wertung %s" % [_ranking])
	await _finish_round()


func _not_arrived() -> void:
	await _begin(4)
	_game._progress[2] = 10.0
	_game._progress[3] = 20.0
	_game._progress[4] = 20.0
	_arrive(1)
	_time_up()
	_run_out()
	_check(_ranking == [[1], [3, 4], [2]], "nicht im Ziel: Wertung %s" % [_ranking])
	await _finish_round()


# --- Hilfen ---------------------------------------------------------------------------------

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _begin(count: int) -> void:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager._scores.clear()
	var info: MinigameInfo = MinigameRegistry.all_infos().filter(func(i: MinigameInfo) -> bool: return i.id == ID)[0]
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 0
	GameManager.mode_settings = { "off": MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != ID), "chances": chances }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	GameManager.teams = []
	while GameManager.phase != GameManager.Phase.PLAYING:
		GameManager._advance()
		await _frames(3)
	_game = GameManager.minigame
	_game.set_physics_process(false) # die Schritte macht der Test selbst
	_ranking = []
	_game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)


func _tick() -> void:
	_game._clock += STEP
	_game._server_tick(STEP)


## Stellt den Spieler ins Ziel und lässt den Server einen Schritt rechnen.
func _arrive(id: int) -> void:
	_place_in_finish(id)
	_tick()


func _place_in_finish(id: int) -> void:
	var avatar: PlayerAvatar = _game._avatars.get_avatar(id)
	var center: Vector2 = _game._builder.finish_rect.get_center()
	avatar.global_position = Vector3(center.x, _game._builder.finish_y, center.y)
	avatar.anim = "idle"


func _time_up() -> void:
	_game._clock = _game.TIME_LIMIT
	_game._server_tick(STEP)


func _run_out() -> void:
	for i in 40:
		_tick()


func _leave(id: int) -> void:
	var info: Dictionary = NetworkManager.players[id]
	NetworkManager.players.erase(id)
	GameManager._on_player_left(id, info)


func _ended() -> bool:
	return _game._end_timer >= 0.0 or _game._game_over


func _message() -> String:
	return _game._center_label.text


func _finish_round() -> void:
	GameManager._server_return_to_lobby()
	await _frames(3)
