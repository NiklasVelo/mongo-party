extends Node
## Test von Sniper vs Runner ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/runner_sniper_test.tscn
## Prüft die Pause zwischen zwei Dashs beim Spieler, beim Server und in der Anzeige, und beim
## Gewehr (Kar98k) Repetieren, Nachladen Patrone für Patrone und Abbrechen auf dem Server.
## Dann läuft ein Bot alle drei Wege wirklich ab (achtfaches Tempo): Er muss ohne Korrektur durch
## den Server im Ziel ankommen, und nirgends darf er zu lange am Stück im Schussfeld stehen.
## Davor die Schutzweste im Rohbau und die beweglichen Plattformen, die auch bei wenigen Bildern
## und einer gestellten Uhr nie springen dürfen.
## Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/runner_sniper/runner_sniper.tscn")
const Rules := preload("res://minigames/runner_sniper/rules.gd")
const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const Info: MinigameInfo = preload("res://minigames/runner_sniper/info.tres")
const Course := preload("res://minigames/runner_sniper/course.gd")
## So lange darf ein Weg am Stück einsehbar sein (s, ohne Dash und Rauch). Der Sniper braucht 0,6 s
## Laser vor jedem Schuss.
const MAX_OPEN := 1.6
const ME := 1 # eigene ID ohne Verbindung

var _game: Node3D # ohne Typ Minigame, der Test greift auf Inneres des Spiels zu
var _failed := 0
var _checks := 0
var _finished := false


func _ready() -> void:
	# Host ohne Netzwerk: Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	GameManager.set_process(false)
	await _start_game()
	_test_server()
	_test_player()
	_test_gun()
	_test_vest()
	_test_track()
	await _test_movers()
	for way in 3:
		await _test_way(way)
	_game.free()
	_test_sniper_count()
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


## In jedem Durchgang so viele Sniper, wie zur Spielerzahl gehören, auch wenn dafür einer ein zweites Mal drankommt (5 Spieler,
## dritter Durchgang), und niemand zweimal, solange andere noch nicht dran waren.
func _test_sniper_count() -> void:
	for count in range(3, 13):
		var ids: Array[int] = []
		for id in range(1, count + 1):
			ids.append(id)
			NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
		var game: Node3D = GameScene.instantiate()
		game.players = ids
		game.info = Info
		add_child(game)
		game.setup(ids, [])
		game.set_process(false)
		game.set_physics_process(false)
		game.start()
		var turns := {}
		for r in Rules.ROUNDS:
			_check(game._snipers.size() == Rules.SNIPERS[count], "%d Spieler, Durchgang %d: %d Sniper statt %d" % [count, r + 1, game._snipers.size(), Rules.SNIPERS[count]])
			_check(game._runners.size() + game._snipers.size() == count, "%d Spieler: Rollen fehlen" % count)
			for id: int in game._snipers:
				turns[id] = turns.get(id, 0) + 1
			_check(turns.values().max() == 1 or turns.size() == count, "%d Spieler: zweimal Sniper, bevor alle dran waren" % count)
			if r < Rules.ROUNDS - 1:
				game._start_round()
		game.free()
	for id in range(4, 13):
		NetworkManager.players.erase(id)


## Streckenleiste: Runner sehen die genaue Stelle, Sniper nur den Abschnitt.
func _test_track() -> void:
	var track: Object = _game._track
	_check(is_zero_approx(track.share_of(Course.runner_spawn(0).x, 0)) and track.share_of(Course.GOAL.x, 3) < 1.0 and track.share_of(0.0, 4) == 1.0, "Leiste: Start und Ziel")
	_check(track.share_of(-40.0, 0) < track.share_of(-20.0, 1) and track.share_of(-20.0, 1) < track.share_of(40.0, 2), "Leiste: Reihenfolge")
	_game._move[ME]["pos"] = Vector3(-40, 0, 8)
	_game._avatars.get_avatar(ME).global_position.x = -40.0
	_game._avatars.get_avatar(2).global_position.x = -60.0
	_game._update_hud()
	var dots: Array = track._dots
	dots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] > b["at"])
	_check(track.visible and dots.size() == 2 and dots[0]["at"] > dots[1]["at"] + 0.1 and dots[0]["own"] and not dots[1]["own"] and not track._mirrored, "Leiste: Punkte %s" % [dots])
	# Als Sniper: beide im ersten Abschnitt, also an derselben Stelle, egal wo sie stehen
	_game._snipers.assign([ME])
	_game._runners.assign([2, 3])
	_game._avatars.get_avatar(3).global_position.x = -75.0
	_game._update_hud()
	dots = track._dots
	_check(track._mirrored, "Leiste: vom Turm aus liegt das Ziel links")
	_check(dots.size() == 2 and dots[0]["at"] == dots[1]["at"], "Leiste verrät dem Sniper die Stelle: %s" % [dots])
	_game._avatars.get_avatar(2).global_position.x = -30.0
	_game._update_hud()
	_check(track._dots == dots, "Leiste bewegt sich für den Sniper im Abschnitt")
	_game._progress[2] = 1
	_game._update_hud()
	_check(track._dots[0]["at"] > dots[0]["at"], "Leiste: neuer Abschnitt")
	_game._progress[2] = 0
	_game._snipers.assign([3])
	_game._runners.assign([1, 2])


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
	gun["aiming"] = false
	_game._server_shot(ME, _game._trusted(ME) + Vector3.UP * 1.6, _game._aim_dir(0.0, 1.2), false)
	_check(bolt.rounds() == 5, "Schuss ohne Zielen angenommen")
	_check(_shoot(), "Quickscope (gerade erst gezielt) abgelehnt")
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


## Der erste Treffer auf einen Runner im Ziel macht nur die Weste kaputt, der zweite zählt.
func _test_vest() -> void:
	_game._state = _game.State.FIGHT
	_game._guns[ME] = _game._new_gun(true)
	_check(_game._guns[ME]["vest"] and not _game._guns[3]["vest"], "Weste: nur für Runner im Ziel")
	_game._guns[ME]["aiming"] = true
	_game._tick_gun(ME, _game._guns[ME], Rules.AIM_MAX * 3.0)
	_check(_game._guns[ME]["aiming"], "Runner-Laser überhitzt")
	var shooter: Dictionary = _game._guns[3]
	_check((shooter["bolt"] as BoltAction).can_fire() and _game._can_aim(3), "Sniper darf nicht sofort schießen")
	_game._on_vest_hit(ME, 3)
	_check(_game._alive.has(ME) and not _game._guns[ME]["vest"], "Weste fängt den Treffer nicht ab")
	_game._guns.erase(ME)


## Seitlich fahrende Plattformen rücken in jedem Physikschritt ein kleines Stück weiter, auch wenn
## das Bild stockt oder der Server die Uhr stellt. Ein Sprung gäbe Springenden dessen Tempo mit
## (gemessen über 70 m/s), und der Server müsste sie zurückholen.
func _test_movers() -> void:
	GameManager.phase = GameManager.Phase.PLAYING
	_game._on_fight()
	_game._timer = 1000.0
	_game._smoke_timer = 1000.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = 8.0
	_game.set_process(true)
	_game.set_physics_process(true)
	var i := 0
	var k := 3 # erste Plattform mit Bewegung „x“
	var body: Node3D = _game._course.movers[0]["body"]
	_check(body.position.distance_to(Course.jump_point(i, k) + Course.jump_motion(i, k, _game._course_time)) < 0.001,
			"Plattform: falsches bewegliches Teil")
	var top_speed := 1.1 * TAU / 4.6 # aus Course.jump_motion
	var last := body.position
	var fastest := [0.0, 0.0] # vor und nach dem Stellen der Uhr
	for step in 900:
		if step % 30 == 0:
			OS.delay_msec(50) # Ruckler: danach viele Physikschritte in einem Bild
		if step == 600:
			_game._rpc_clock(_game._elapsed + 1.0, 1000.0)
		await get_tree().physics_frame
		var part := 0 if step < 600 else 1
		fastest[part] = maxf(fastest[part], body.position.distance_to(last) * 60.0)
		last = body.position
	_check(fastest[0] > top_speed * 0.9 and fastest[0] < top_speed * 1.05,
			"Plattform fährt bei Rucklern %.1f statt %.1f m/s" % [fastest[0], top_speed])
	_check(fastest[1] < top_speed * _game.COURSE_CATCH_UP * 1.05, "Plattform springt beim Stellen der Uhr (%.1f m/s)" % fastest[1])
	_check(last.distance_to(Course.jump_point(i, k) + Course.jump_motion(i, k, _game._elapsed)) < 0.05,
			"Plattform hinkt der Uhr hinterher")
	_stop_clock()


func _stop_clock() -> void:
	_game.set_process(false)
	_game.set_physics_process(false)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8


## Bot läuft Weg way bis ins Ziel. Gemessen wird, wie lange ihn ein Sniper am Stück sieht.
func _test_way(way: int) -> void:
	var own: PlayerAvatar = _game._avatars.local_avatar
	GameManager.phase = GameManager.Phase.PLAYING
	var spawn := Course.runner_spawn(0)
	_game._guns.erase(ME)
	_game._progress[ME] = _game.Section.START
	_game._state = _game.State.FIGHT
	_game._elapsed = 0.0
	_game._course_time = 0.0
	_game._timer = 1000.0
	_game._time_left = 1000.0
	_game._smoke_timer = 1000.0
	_game._move[ME] = { "pos": spawn, "budget": Rules.MOVE_BUDGET, "warned": 0.0 }
	own.teleport(spawn, 0.0)
	own.bot = true
	own.bot_brain = _game._bot_brain
	own.controls_enabled = true
	_game._bot_route = Course.route(way)
	_game._bot_step = 0
	_game._bot_wait = 0.0
	_game._dash_wait = 1000.0 # ohne Dash messen
	_game._yaw = 0.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = 8.0
	_game.set_process(true)
	_game.set_physics_process(true)
	var open := 0.0
	var total := 0.0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var corrections := 0
	var mud := 0.0
	var time := 0.0
	var stretches: Array[String] = []
	while time < 110.0 and _game._progress[ME] != _game.Section.GOAL:
		await get_tree().physics_frame
		time += 1.0 / 60.0
		if _game._move[ME]["warned"] > 0.39:
			corrections += 1
		mud += 1.0 / 60.0 if Course.in_mud(own.global_position) else 0.0
		if _seen(own.global_position):
			open += 1.0 / 60.0
			total += 1.0 / 60.0
			if open > worst:
				worst = open
				worst_at = own.global_position
		else:
			if open > 1.0:
				stretches.append("%.1f s bis x %.0f z %.0f" % [open, own.global_position.x, own.global_position.z])
			open = 0.0
	_stop_clock()
	print("Weg %d: %.0f s, einsehbar %.0f s, am Stück höchstens %.1f s bei %s, Schlamm %.1f s, %d Korrekturen, lang: %s"
			% [way, time, total, worst, worst_at.snappedf(0.1), mud, corrections, stretches])
	_check(_game._progress[ME] == _game.Section.GOAL, "Weg %d: nur bis %s, Schritt %d" % [way, own.global_position, _game._bot_step])
	_check(worst <= MAX_OPEN, "Weg %d: %.1f s am Stück einsehbar bei %s" % [way, worst, worst_at])
	_check(corrections == 0, "Weg %d: %d Korrekturen durch den Server" % [way, corrections])
	_finished = way == 2


## Sieht ein Sniper Kopf, Brust oder Knie?
func _seen(pos: Vector3) -> bool:
	var eye: Vector3 = Course.TOWER + Vector3(0, 1.6, 0.6)
	for y: float in [0.4, 1.1, 1.75]:
		var query := PhysicsRayQueryParameters3D.create(eye, pos + Vector3.UP * y, 1)
		if _game.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return true
	return false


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
	gun["aim_time"] = 0.0 # Quickscope: gerade erst gezielt
	gun["yaw"] = 0.0
	gun["pitch"] = 1.2
	var before: int = (gun["bolt"] as BoltAction).rounds()
	var eye: Vector3 = _game._trusted(ME) + Vector3.UP * 1.6
	_game._server_shot(ME, eye, _game._aim_dir(0.0, 1.2), true)
	return (gun["bolt"] as BoltAction).rounds() < before
