extends Node
## Test des Dashs von Sniper vs Runner ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/runner_sniper_test.tscn
## Prüft die Pause zwischen zwei Dashs beim Spieler, beim Server und in der Anzeige.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/runner_sniper/runner_sniper.tscn")
const Rules := preload("res://minigames/runner_sniper/rules.gd")
const Info: MinigameInfo = preload("res://minigames/runner_sniper/info.tres")
const ME := 1 # eigene ID ohne Verbindung

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _failed := 0
var _checks := 0
var _finished := false


func _ready() -> void:
	# Host ohne Netzwerk: Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	await _start_game()
	_test_server()
	_test_player()
	_game.free()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_finished, "nicht bis zum Ende gekommen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Laufender Durchgang: Spieler 1 und 2 sind Runner, 3 ist Sniper. Uhr und Schritte macht der Test.
func _start_game() -> void:
	var ids: Array[int] = [1, 2, 3]
	for id in ids:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	_game = GameScene.instantiate()
	_game.players = ids
	_game.info = Info
	add_child(_game)
	_game.setup(ids, [])
	_game.set_process(false)
	_game.set_physics_process(false)
	_game._sniper_turns = { 1: 1, 2: 1 } # dann ist 3 an der Reihe
	_game.start()
	_game._on_fight()
	await get_tree().process_frame
	_check(_game._snipers == [3] and _game._runners.has(ME), "Rollen falsch: Sniper %s" % [_game._snipers])
	_game._elapsed = 10.0


## Was der Server zulässt: ready wächst nur, wenn er den Dash annimmt.
func _dash_at(time: float) -> bool:
	_game._elapsed = time
	var before: float = _game._dash_ready.get(ME, -1.0)
	_game._rpc_dash()
	return _game._dash_ready.get(ME, -1.0) != before


func _test_server() -> void:
	var pause := Rules.DASH_COOLDOWN
	_check(_dash_at(10.0), "erster Dash abgelehnt")
	_check(not _dash_at(10.1) and not _dash_at(10.0 + pause - 0.5), "Server lässt den Dash zu früh zu")
	_check(_dash_at(10.0 + pause), "Server lehnt den Dash nach der Pause ab")
	# Wer den Spielraum für Netzruckler ausreizt, dasht auf Dauer trotzdem nicht öfter
	_game._dash_ready.clear()
	var count := 0
	for i in 600:
		count += int(_dash_at(20.0 + i * 0.1))
	_check(count <= floori(60.0 / pause) + 1, "%d Dashs in 60 s" % count)


func _test_player() -> void:
	_game._dash_ready.clear()
	_game._dash_wait = 0.0
	_game._try_dash()
	_check(is_equal_approx(_game._dash_wait, Rules.DASH_COOLDOWN), "Pause beim Spieler: %s s" % _game._dash_wait)
	var first: float = _game._dash_ready.get(ME, -1.0)
	_game._try_dash()
	_check(_game._dash_ready.get(ME) == first, "zweiter Dash ohne Pause")
	# Anzeige: Balken füllt sich über die ganze Pause
	for part: float in [0.0, 0.5, 1.0]:
		_game._dash_wait = Rules.DASH_COOLDOWN
		_game._apply_dash(Rules.DASH_COOLDOWN * part)
		_game._update_hud()
		_check(is_equal_approx(_game._bar.value, part), "Balken zeigt %s statt %s" % [_game._bar.value, part])
	_finished = true
