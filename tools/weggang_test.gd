extends Node
## Test: Einer geht, bevor oder kurz nachdem die Runde beginnt, und einer bleibt allein übrig. Ohne
## Fenster, als Szene (braucht die Autoloads):
##   godot --headless --path . res://tools/weggang_test.tscn
## Einzelne Minispiele: … -- --nur kaiju_alarm,lasertag
## Schnell (Standardlauf von tools/tests.sh): … -- --schnell sieht bei Minispielen, die man auch allein zu Ende
## spielt, nur kurz nach, ob sie nach dem Weggang noch laufen.
## Testlauf-Standard: --schnell
## Testlauf-Teile: 4
## Testlauf-Zeit: 1500
## Jedes Minispiel läuft dreimal zu zweit: Der andere geht im Ladescreen, im Countdown und kurz nach
## dem Start. (Braucht ein Minispiel mehr Spieler, gehen alle bis auf einen.) Der Übrige tut nichts.
## Die Runde muss von selbst enden, ohne das Zeitlimit des Frameworks, und der Übrige steht mit Platz 1
## in der Rangliste. Minispiele, die man auch allein spielen kann (min_players = 1), laufen dabei ihre normale
## Zeit; alle anderen enden in höchstens SOON Sekunden.
## Die Spielzeit läuft SPEED-mal so schnell.
## Endet mit 0 (alles gut) oder 1.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const Teams := preload("res://core/teams.gd")

const SPEED := 10
const SOON := 16.0
const GLANCE := 5.0 # so lange sieht --schnell bei Minispielen für einen zu
const MOMENTS: Array[String] = ["Ladescreen", "Countdown", "nach dem Start"]
## Laufen nach der echten Uhr (Musik, Serverzeit) und lassen sich deshalb nicht vorspulen.
const REAL_TIME: Array[String] = ["klavier_hero", "fast_typers", "flugabwehr", "ritterturnier"]

var _failed := 0
var _checks := 0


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
	var part := 0
	var parts := 1
	if CmdLine.has_flag("teil"):
		var split := CmdLine.get_value("teil").split("/")
		part = int(split[0]) - 1
		parts = maxi(1, int(split[1]))
	var infos := MinigameRegistry.all_infos()
	for i in infos.size():
		var info: MinigameInfo = infos[i]
		if CmdLine.has_flag("nur") and not CmdLine.get_value("nur").split(",").has(info.id):
			continue
		if i % parts != part:
			continue
		var _scene := load(info.scene_path) # bleibt bis zum letzten Durchlauf im Cache
		for moment in MOMENTS.size():
			await _play(info, moment)
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Schneller mit gleich langen Physikschritten (time_scale allein macht die Schritte länger).
func _speed(factor: int) -> void:
	Engine.time_scale = factor
	Engine.physics_ticks_per_second = 60 * factor
	# Im Zeitraffer höchstens 1/6 s Spielzeit je Bild: Wer in _process zählt (Rundenzeiten, ALONE_TIME), merkt erst im nächsten Bild,
	# dass seine Zeit um ist. Mit 80 Schritten kamen auf vollem Rechner je Abschnitt bis zu 1,3 s dazu, zusammen mehr als SOON erlaubt.
	Engine.max_physics_steps_per_frame = 8 if factor == 1 else factor


## Alle außer Spieler 1 verlieren die Verbindung.
func _leave(count: int) -> void:
	for id in range(2, count + 1):
		var info: Dictionary = NetworkManager.players[id]
		NetworkManager.players.erase(id)
		GameManager._on_player_left(id, info)


func _play(info: MinigameInfo, moment: int) -> void:
	var what := "%s, Weggang %s" % [info.id, MOMENTS[moment]]
	var count := maxi(2, info.min_players)
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager._scores.clear()
	var chances := {}
	for m in info.mutations:
		chances[ModeSettings.key(info, m)] = 0
	GameManager.mode_settings = { "off": MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != info.id), "chances": chances }
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	if info.supports_solo:
		GameManager.teams = []
	while GameManager.phase != GameManager.Phase.INTRO:
		GameManager._advance()
	await _frames(3)
	if moment == 0:
		_leave(count)
		# Der Ladescreen dauert noch: Manches Minispiel beendet sich erst nach ein paar Sekunden
		_speed(SPEED)
		for i in 240:
			await get_tree().physics_frame
		_speed(1)
	GameManager._advance() # Countdown
	await _frames(3)
	if moment == 1:
		_leave(count)
	_speed(1 if REAL_TIME.has(info.id) else SPEED)
	GameManager._advance() # los
	var time := 0.0
	var left := moment < 2
	var alone_ok := info.min_players < 2
	var until := info.max_duration
	if alone_ok and CmdLine.has_flag("schnell"):
		until = GLANCE
	GameManager.set_process(true) # Zeitlimit und ALONE_TIME gelten wie im Spiel
	while GameManager.phase == GameManager.Phase.PLAYING and time < until:
		await get_tree().physics_frame
		time += 1.0 / 60.0
		if not left and time >= 1.0:
			left = true
			_leave(count)
		if GameManager.minigame and GameManager.minigame.is_finished() and GameManager.phase == GameManager.Phase.PLAYING:
			break # beendet, aber der GameManager hat es nicht mitbekommen: Die Runde stünde bis zum Zeitlimit
	GameManager.set_process(false)
	_speed(1)
	var stuck := GameManager.minigame != null and GameManager.minigame.is_finished() and GameManager.phase == GameManager.Phase.PLAYING
	if until < info.max_duration and GameManager.phase == GameManager.Phase.PLAYING and not stuck:
		print("%-45s läuft allein weiter" % what)
		_check(true, what)
		GameManager._server_return_to_lobby()
		await _frames(2)
		return
	var ended := GameManager.phase == GameManager.Phase.ROUND_RESULTS and time < info.max_duration - 0.1
	print("%-45s %s nach %.1f s (Limit %.0f s)" % [what, "Ende" if ended else "KEIN ENDE", time, info.max_duration])
	_check(ended, "%s: läuft bis zum Zeitlimit" % what)
	if ended:
		_check(alone_ok or time <= SOON, "%s: endet erst nach %.0f s" % [what, time])
		var first: Array = GameManager.round_results.filter(func(r: Dictionary) -> bool: return r["place"] == 1)
		_check(first.size() == 1 and first[0]["id"] == 1, "%s: keine Rangliste: %s" % [what, GameManager.round_results])
		_check(GameManager.round_results.size() == count, "%s: Ergebnis unvollständig" % what)
	GameManager._server_return_to_lobby()
	await _frames(2)
