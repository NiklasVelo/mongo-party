extends Node
## Test von Sniper vs Runner ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/runner_sniper_test.tscn
## Prüft die Pause zwischen zwei Dashs beim Spieler, beim Server und in der Anzeige, und beim
## Gewehr (Kar98k) Repetieren, Nachladen Patrone für Patrone und Abbrechen auf dem Server.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/runner_sniper/runner_sniper.tscn")
const Rules := preload("res://minigames/runner_sniper/rules.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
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
	_test_gun()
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


## Runner 1 ist im Ziel und hat das Gewehr. Der Server prüft jeden Schuss gegen die Kammer.
func _test_gun() -> void:
	_game._guns[ME] = _game._new_gun(true)
	var gun: Dictionary = _game._guns[ME]
	var bolt: BoltAction = gun["bolt"]
	_check(gun["ammo"] == 5 and bolt.rounds() == 5, "Runner-Gewehr hat %d Schuss" % gun["ammo"])
	_check(Rules.aim_min(gun) < Rules.AIM_MIN, "Runner-Laser nicht schneller bereit")
	_check(_shoot(), "erster Schuss abgelehnt")
	_check(gun["ammo"] == 4, "nach dem Schuss %d Patronen" % gun["ammo"])
	_check(not _shoot(), "zweiter Schuss ohne Repetieren angenommen")
	_tick(BoltAction.cycle_time() - 0.3)
	_check(not _shoot(), "Schuss mitten im Repetieren angenommen")
	_tick(0.3 - Rules.TIME_GRACE * 0.5)
	_check(_shoot(), "Schuss im Spielraum abgelehnt")
	# Wer den Spielraum ausreizt, schießt auf Dauer nicht schneller als repetiert wird
	_game._tick_gun(ME, gun, 3.0) # Rest repetieren, Vorschuss abbauen
	bolt.reset()
	var times: Array[float] = []
	var now := 0.0
	while times.size() < 5 and now < 10.0:
		if _shoot():
			times.append(now)
		_tick(0.02)
		now += 0.02
	_check(times.size() == 5 and times[4] - times[0] >= 4.0 * BoltAction.cycle_time() - Rules.TIME_GRACE - 0.05,
			"fünf Schuss in %.2f s" % (times[-1] - times[0]))
	# Leer schießen: Kammer bleibt offen, Laden beginnt von selbst, Zielen geht nicht
	_game._tick_gun(ME, gun, 5.0)
	bolt.reset()
	_tick(0.0)
	for i in 5:
		_check(_shoot(), "Schuss %d abgelehnt" % (i + 1))
		_tick(BoltAction.cycle_time() + 0.02)
	_check(gun["reload"] > 0.0 and bolt.is_loading() and not _game._can_aim(ME), "leer: lädt nicht nach")
	_check(not _shoot(), "Schuss beim Laden angenommen")
	# Zwei Patronen hinein, dann abbrechen: Kammer zu, zwei Schuss
	var first := BoltAction.DURATION[BoltAction.Phase.LOAD] * 2.3 - 0.04
	_tick(first)
	_check(bolt.mag == 2, "nach zwei Ladezeiten %d im Magazin" % bolt.mag)
	_game._rpc_reload_stop()
	_tick(BoltAction.DURATION[BoltAction.Phase.PUSH] + BoltAction.DURATION[BoltAction.Phase.LOWER] + 0.02)
	_check(gun["reload"] == 0.0 and gun["ammo"] == 2 and _game._can_aim(ME), "nach dem Abbruch: %d Schuss, lädt %.2f s" % [gun["ammo"], gun["reload"]])
	_check(_shoot(), "Schuss nach dem Abbruch abgelehnt")
	# Nachladen von Hand bis voll
	_tick(BoltAction.cycle_time() + 0.02)
	_game._rpc_reload()
	_check(gun["reload"] > 0.0, "Nachladen startet nicht")
	_tick(gun["reload"] + 0.05)
	_check(gun["ammo"] == 5 and gun["reload"] == 0.0, "nach dem Nachladen %d Schuss" % gun["ammo"])
	_game._rpc_reload()
	_check(gun["reload"] == 0.0, "volles Gewehr lädt nach")
	# Spieler: kein Schuss, solange die Kammer offen ist
	_game._state = _game.State.FIGHT
	bolt.fire()
	var before := bolt.rounds()
	_game._try_shoot()
	_check(bolt.rounds() == before, "Spieler schießt beim Repetieren")
	_finished = true


## Uhr des Gewehrs weiterdrehen (läuft im Spiel in _process).
func _tick(seconds: float) -> void:
	var gun: Dictionary = _game._guns[ME]
	var step := 1.0 / 60.0
	var t := 0.0
	while t < seconds:
		_game._tick_gun(ME, gun, minf(step, seconds - t))
		t += step
	gun["aiming"] = true # zielt die ganze Zeit (der Test prüft nur das Gewehr)
	gun["aim_time"] = 5.0


## Schuss nach oben beim Server melden; true: angenommen.
func _shoot() -> bool:
	var gun: Dictionary = _game._guns[ME]
	gun["aiming"] = true
	gun["aim_time"] = 5.0
	gun["yaw"] = 0.0
	gun["pitch"] = 1.2
	var before: int = (gun["bolt"] as BoltAction).rounds()
	var eye: Vector3 = _game._trusted(ME) + Vector3.UP * 1.6
	_game._server_shot(ME, eye, _game._aim_dir(0.0, 1.2))
	return (gun["bolt"] as BoltAction).rounds() < before
