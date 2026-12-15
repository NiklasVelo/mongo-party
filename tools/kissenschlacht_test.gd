extends Node
## Test der Kissenschlacht ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kissenschlacht_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/kissenschlacht_lauf.sh

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const GameScene := preload("res://minigames/kissenschlacht/kissenschlacht.tscn")
const Game := preload("res://minigames/kissenschlacht/kissenschlacht.gd")
const Pillows := preload("res://minigames/kissenschlacht/pillows.gd")
const PLAYERS := 12

var _failed := 0
var _checks := 0
var _done: Array[String] = []


func _ready() -> void:
	# Host ohne Netzwerk: Meldungen landen direkt beim „Server“, die eigene Figur ist Spieler 1
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	await _test_knockback()
	await _test_swing()
	await _test_throw()
	await _test_server_checks()
	_test_same_everywhere()
	await _test_fall()
	await _test_wind()
	await _test_bots()
	await _test_round()
	await _test_cleanup()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done.size() == 11, "nicht bis zum Ende gekommen: %s" % [_done])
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


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Runde, in der von selbst nichts passiert (kein Wind, keine Zeit, die abläuft).
func _start(count := 4, team_list: Array = []) -> Game:
	NetworkManager._last_requests.clear() # Abklingzeiten der vorigen Prüfung
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = team_list
	game.info = MinigameRegistry.get_info("kissenschlacht")
	add_child(game)
	game.setup(game.players, team_list)
	game._start_round()
	game._begin_fight()
	game._wind_wait = 10000.0
	game._timer = 10000.0
	return game


## Figur an eine Stelle setzen (eigene: Physik anhalten, fremde: so kennt sie der Server).
func _put(game: Game, id: int, pos: Vector3, facing := 0.0) -> PlayerAvatar:
	var avatar := game._avatars.get_avatar(id)
	if avatar.is_local:
		avatar.teleport(pos, facing)
	else:
		avatar.global_position = pos
		avatar.apply_remote(pos, facing, "idle")
	return avatar


## Eigene Figur ruhig hinstellen.
func _settle(game: Game, pos: Vector3) -> PlayerAvatar:
	var own := _put(game, 1, pos)
	await _wait(0.25)
	own.velocity = Vector3.ZERO
	game._tumble = 0.0
	return own


func _test_info() -> void:
	var info := MinigameRegistry.get_info("kissenschlacht")
	_check(info != null and info.min_players == 2 and info.max_players == 12, "nicht für 2 bis 12 angemeldet")
	_check(info != null and info.supports_solo and info.supports_teams, "nicht solo und im Team")
	_check(info != null and info.max_duration >= 3 * (Game.PREP_TIME + Game.ROUND_TIME + Game.END_TIME) + 10.0, "Zeitlimit zu knapp")
	_check(RemoteMotion.default_mode_name("kissenschlacht") == "Extrapolation", "Netz-Sync nicht Extrapolation")
	# Rückstoß wächst mit Zerzaust, waagerecht in Schlagrichtung
	var low := Game.knock_impulse(Vector3.RIGHT, 0.0, Game.SWING_KNOCK, Game.SWING_KNOCK_GROW)
	var high := Game.knock_impulse(Vector3(1, 0.7, 0), 100.0, Game.SWING_KNOCK, Game.SWING_KNOCK_GROW)
	_check(high.x > low.x * 2.0 and high.y > low.y and absf(high.z) < 0.001, "Stoß wächst nicht (%s, %s)" % [low, high])
	_check(Game.knock_impulse(Vector3.RIGHT, 50.0, Game.THROW_KNOCK, Game.THROW_KNOCK_GROW).x
			< Game.knock_impulse(Vector3.RIGHT, 50.0, Game.SWING_KNOCK, Game.SWING_KNOCK_GROW).x, "Wurf stößt stärker als der Hieb")
	_check(Game.fluff_color(0.0).g > Game.fluff_color(0.0).r and Game.fluff_color(200.0).r > Game.fluff_color(200.0).g * 3.0, "Ringfarbe grün bis rot")
	_check(Game.fluff_color(75.0).r > 0.9 and Game.fluff_color(75.0).g > 0.8, "Ringfarbe mittendrin nicht gelb")
	_done.append("info")


## Wie weit fliegt man bei 0 %, 60 % und 120 % (Hieb aus der Mitte)? Am Anfang nur ein Schubser,
## zerzaust geht es vom Dach.
func _test_knockback() -> void:
	var game := _start(2)
	var flights: Array[float] = []
	for fluff: float in [0.0, 60.0, 120.0]:
		var own := await _settle(game, Vector3(0, 0.05, 0))
		_put(game, 2, Vector3(-1.2, 0.05, 0))
		game._fluff[1] = fluff - Game.SWING_FLUFF
		# Nach +z: Dort steht kein Hindernis im Weg
		game._hit(1, 2, Vector3.BACK, Game.SWING_FLUFF, Game.SWING_KNOCK, Game.SWING_KNOCK_GROW, 0)
		await _wait(1.6)
		flights.append(own.global_position.z if own.global_position.y > Game.OUT_Y else 99.0)
		_check(is_equal_approx(game._fluff[1], fluff), "Zerzaust nicht hochgezählt")
		_check(absf(own.global_position.x) < 0.3, "seitlich abgelenkt")
	print("  Hieb aus der Mitte: %.1f m bei 0 %%, %.1f m bei 60 %%, %s bei 120 %% (Dach bis %.1f m)" % [flights[0], flights[1],
			"vom Dach" if flights[2] > 90.0 else "%.1f m" % flights[2], game._half])
	_check(flights[0] > 1.0 and flights[0] < 5.0, "ohne Zerzaust %.1f m" % flights[0])
	_check(flights[1] > flights[0] + 2.0, "mit 60 %% nicht weiter (%.1f m)" % flights[1])
	_check(flights[2] > game._half, "mit 120 %% nicht vom Dach (%.1f m)" % flights[2])
	game.free()
	_done.append("Rückstoß")


func _test_swing() -> void:
	var game := _start(4, [[1, 3], [2, 4]])
	await _settle(game, Vector3(0, 0.05, 0))
	# Blick nach -z: 2 steht davor, 4 dahinter, 3 ist im eigenen Team
	_put(game, 2, Vector3(0.3, 0.05, -1.6))
	_put(game, 4, Vector3(0, 0.05, 1.5))
	_put(game, 3, Vector3(-0.4, 0.05, -1.2))
	await _physics(2)
	game._try_swing(0.0)
	_check(game._fluff[2] == Game.SWING_FLUFF, "Gegner vorn nicht getroffen")
	_check(game._fluff[4] == 0.0, "Gegner hinten getroffen")
	_check(game._fluff[3] == 0.0, "eigenes Team getroffen")
	_check(game._last_hit.get(2, [0])[0] == 1, "Treffer nicht gutgeschrieben")
	# Abklingzeit: sofort noch einmal geht nicht
	game._try_swing(0.0)
	_check(game._fluff[2] == Game.SWING_FLUFF, "Hieb ohne Abklingzeit")
	await _wait(Game.SWING_COOLDOWN + 0.05)
	_put(game, 2, Vector3(0, 0.05, -Game.SWING_RANGE - 0.4))
	await _physics(2)
	game._try_swing(0.0)
	_check(game._fluff[2] == Game.SWING_FLUFF, "zu weit weg getroffen")
	game.free()
	_done.append("Hieb")


## Spieler 2 wirft auf die eigene Figur; erkannt wird das hier (beim Getroffenen).
func _test_throw() -> void:
	var game := _start(2)
	var own := await _settle(game, Vector3(2, 0.05, 0))
	_put(game, 2, Vector3(-3, 0.05, 0))
	game._server_throw(2, 1, Vector3(-2.4, 1.4, 0), Vector3(1, 0, 0))
	_check(game._pillow_live.size() == 1 and game._pillows.active.has(game._pillow_id), "Kissen fliegt nicht")
	var strongest := Vector3.ZERO
	for i in 40:
		await get_tree().physics_frame
		if own.velocity.length() > strongest.length():
			strongest = own.velocity
	_check(is_equal_approx(game._fluff[1], Game.THROW_FLUFF), "Kissen trifft nicht")
	_check(strongest.x > Game.THROW_KNOCK * 0.8 and strongest.y > 1.0, "Kissen stößt nicht in Flugrichtung (%s)" % strongest)
	_check(game._pillows.active.is_empty(), "Kissen fliegt nach dem Treffer weiter")
	# Hinter einem Klimagerät ist man sicher
	var box: AABB = game._obstacles[0]
	var behind := Vector3(box.get_center().x + box.size.x / 2.0 + 0.6, 0.05, box.get_center().z)
	own = await _settle(game, behind)
	var fluff: float = game._fluff[1]
	game._server_throw(2, 2, Vector3(box.position.x - 3.0, 1.0, box.get_center().z), Vector3(1, 0, 0))
	await _wait(0.6)
	_check(game._fluff[1] == fluff, "Kissen fliegt durch ein Hindernis")
	_check(game._pillows.active.is_empty(), "Kissen bleibt im Hindernis stecken")
	# Der eigene Wurf trifft nicht einen selbst, und der Werfer bekommt kein Kissen ab
	await _settle(game, Vector3(0, 0.05, 0))
	game._throw_cooldown = 0.0
	game._try_throw(Vector3(0, 0, -1))
	await _wait(0.4)
	_check(game._fluff[1] == fluff, "eigenes Kissen trifft einen selbst")
	_check(game._pillow_live.size() >= 1, "eigener Wurf kommt nicht beim Server an")
	game.free()
	_done.append("Wurf")


## Der Server glaubt nicht jede Meldung.
func _test_server_checks() -> void:
	var game := _start(4, [[1, 3], [2, 4]])
	game.set_physics_process(false) # sonst meldet die eigene Figur selbst
	await _settle(game, Vector3(0, 0.05, 0))
	_put(game, 2, Vector3(0, 0.05, -1.5))
	_put(game, 4, Vector3(0, 0.05, -3))
	# Hieb ohne gemeldeten Schwung (Teams: 1 und 3 gegen 2 und 4)
	game._server_swat(3, 2, Vector3.FORWARD)
	_check(game._fluff[2] == 0.0, "Hieb ohne Schwung angenommen")
	game._last_swing[3] = Time.get_ticks_msec()
	_put(game, 3, Vector3(0, 0.05, 6))
	game._server_swat(3, 2, Vector3.FORWARD)
	_check(game._fluff[2] == 0.0, "Hieb über 7 m angenommen")
	_put(game, 3, Vector3(1, 0.05, 0))
	game._server_swat(3, 2, Vector3(NAN, 0, 0))
	_check(game._fluff[2] == 0.0, "NaN angenommen")
	game._server_swat(3, 2, Vector3.FORWARD)
	game._server_swat(3, 2, Vector3.FORWARD)
	_check(game._fluff[2] == Game.SWING_FLUFF, "ein Hieb trifft zweimal (%.0f)" % game._fluff[2])
	game._last_swing[2] = Time.get_ticks_msec()
	game._server_swat(2, 4, Vector3.FORWARD)
	_check(game._fluff[4] == 0.0, "Team schlägt sich selbst")
	_put(game, 3, Vector3(1, 0.05, 0))
	# Würfe
	game._server_throw(2, 1, Vector3(0, 1.4, -10), Vector3.RIGHT)
	_check(game._pillow_live.is_empty(), "Wurf weit weg von der eigenen Figur angenommen")
	game._server_throw(2, 1, Vector3(0, 1.4, -1.5), Vector3(INF, 0, 0))
	_check(game._pillow_live.is_empty(), "Wurf mit unendlicher Richtung angenommen")
	game._server_throw(2, 1, Vector3(0, 1.4, -1.5), Vector3(0, 0, 1))
	game._server_throw(2, 2, Vector3(0, 1.4, -1.5), Vector3(0, 0, 1))
	_check(game._pillow_live.size() == 1, "Würfe ohne Abklingzeit")
	var id: int = game._pillow_id
	var before: float = game._fluff[1]
	game._fight_time += 0.1
	game._server_pillow_hit(4, id)
	_check(game._fluff[4] == 0.0, "Kissen trifft das eigene Team")
	game._server_pillow_hit(2, id)
	_check(game._fluff[2] == Game.SWING_FLUFF, "Werfer trifft sich selbst")
	_put(game, 3, Vector3(9, 0.05, 6))
	game._server_pillow_hit(3, id)
	_check(game._fluff[3] == 0.0, "Treffer weit weg von der Flugbahn angenommen")
	game._server_pillow_hit(1, id + 1)
	_check(game._fluff[1] == before, "Kissen, das es nicht gibt, trifft")
	game._server_pillow_hit(1, id)
	game._server_pillow_hit(1, id)
	_check(game._fluff[1] == before + Game.THROW_FLUFF, "Kissen trifft nicht oder doppelt")
	# Zu spät
	await _wait(Game.THROW_COOLDOWN)
	_put(game, 2, Vector3(0, 0.05, -1.5))
	game._server_throw(2, 3, Vector3(0, 1.4, -1.5), Vector3(0, 0, 1))
	_check(game._pillow_id == id + 1, "zweiter Wurf nach der Abklingzeit abgelehnt")
	game._fight_time += Pillows.LIFETIME + Game.THROW_LATE + 0.1
	game._server_pillow_hit(1, game._pillow_id)
	_check(game._fluff[1] == before + Game.THROW_FLUFF, "Treffer lange nach dem Wurf angenommen")
	# Ausgeschiedene schlagen nicht mehr, und steht der Sieger fest, zählt nichts mehr
	game._eliminate(4, "")
	game._last_swing[4] = Time.get_ticks_msec()
	game._server_swat(4, 1, Vector3.FORWARD)
	_check(game._fluff[1] == before + Game.THROW_FLUFF, "Ausgeschiedener schlägt")
	game._eliminate(2, "")
	game._last_swing[1] = Time.get_ticks_msec()
	_put(game, 3, Vector3(1, 0.05, 0))
	game._server_swat(1, 3, Vector3.RIGHT)
	_check(game._fluff[3] == 0.0, "Treffer, obwohl der Sieger feststeht")
	game.free()
	_done.append("Server")


## Alle Rechner rechnen dieselbe Flugbahn (im echten Netz: kissenschlacht_lauf.sh).
func _test_same_everywhere() -> void:
	var a := Pillows.new()
	var b := Pillows.new()
	add_child(a)
	add_child(b)
	for p: Pillows in [a, b]:
		p.roof_half = 10.0
		p.obstacles = [AABB(Vector3(4, 0, -1), Vector3(1, 1.2, 2))]
	var sent: Array = bytes_to_var(var_to_bytes([Vector3(-5, 1.4, 0.2), Vector3(17.5, 1.2, 0.4)]))
	a.add(7, 2, Vector3(-5, 1.4, 0.2), Vector3(17.5, 1.2, 0.4))
	b.add(7, 2, sent[0], sent[1])
	var ends := []
	a.ended.connect(func(key: int, pos: Vector3) -> void: ends.append(["a", key, pos]))
	b.ended.connect(func(key: int, pos: Vector3) -> void: ends.append(["b", key, pos]))
	for i in 120:
		a.step(1.0 / 60.0)
		b.step(1.0 / 60.0)
	_check(ends.size() == 2 and ends[0][2] == ends[1][2], "Kissen landen nicht gleich: %s" % [ends])
	_check(ends.size() == 2 and (ends[0][2] as Vector3).x > 3.8 and (ends[0][2] as Vector3).x < 4.5, "Hindernis hält das Kissen nicht auf: %s" % [ends])
	# Fliegt ins Leere: hört nach LIFETIME auf
	a.add(8, 2, Vector3(0, 1.4, 0), Vector3(0, 0, 18))
	var steps := 0
	while a.active.has(8) and steps < 500:
		a.step(1.0 / 60.0)
		steps += 1
	_check(absf(steps / 60.0 - Pillows.LIFETIME) < 0.05, "fliegt %.2f s" % (steps / 60.0))
	_check(Pillows.hits_body(Vector3(-0.5, 1.0, 0), Vector3(0.5, 1.0, 0), Vector3.ZERO), "Treffer mitten durch nicht erkannt")
	_check(not Pillows.hits_body(Vector3(-0.5, 1.0, 1.0), Vector3(0.5, 1.0, 1.0), Vector3.ZERO), "Treffer daneben erkannt")
	_check(not Pillows.hits_body(Vector3(-0.5, 2.5, 0), Vector3(0.5, 2.5, 0), Vector3.ZERO), "Treffer über den Kopf erkannt")
	a.free()
	b.free()
	_done.append("überall gleich")


func _test_fall() -> void:
	var game := _start(3)
	var own := await _settle(game, Vector3(0, 0.05, 0))
	_check(game._alive.has(1), "gleich raus")
	game._last_hit[1] = [3, Time.get_ticks_msec()]
	own.teleport(Vector3(game._half + 1.0, 0.05, 0), 0.0)
	await _wait(1.2)
	_check(not game._alive.has(1), "neben dem Dach nicht raus")
	var label: Label = game._feed.get_child(-1)
	_check(label.text == "Spieler 3  →  Spieler 1", "Sturz nicht gutgeschrieben: %s" % label.text)
	# Am Rand stehen geht
	game._eliminate(2, "")
	_check(game._is_decided(), "Sieger steht nicht fest")
	game.free()
	game = _start(2)
	own = await _settle(game, Vector3(game._half - 0.4, 0.05, game._half - 0.4))
	await _wait(0.6)
	_check(game._alive.has(1) and own.global_position.y > -0.2, "am Rand heruntergefallen")
	game.free()
	_done.append("Sturz")


func _test_wind() -> void:
	var game := _start(2)
	var own := await _settle(game, Vector3(0, 0.05, 0))
	game._on_gust(0.0, 4.0)
	await _wait(Game.WIND_WARN - 0.2)
	_check(own.global_position.distance_to(Vector3(0, 0.05, 0)) < 0.1, "Wind schiebt schon während der Ankündigung")
	_check(game._wind_text().begins_with("Windböe kommt"), "keine Ankündigung")
	await _wait(Game.WIND_TIME + 0.4)
	var moved := own.global_position.x
	print("  Windböe mit 4 m/s schiebt %.1f m" % moved)
	_check(moved > 3.0 and absf(own.global_position.z) < 0.2, "Wind schiebt nicht genug (%.1f m)" % moved)
	_check(game._wind_text() == "", "Anzeige bleibt nach der Böe")
	# Der Server schickt Böen: erst ab WIND_START, später häufiger und stärker
	game.set_process(false)
	game._fight_time = 0.0
	game._wind_wait = Game.WIND_START
	var gusts: Array = []
	var speeds: Array = []
	var step := 1.0 / 30.0
	while game._fight_time < Game.ROUND_TIME:
		game._fight_time += step
		var before: float = game._wind_wait
		game._server_wind_tick(step)
		if game._wind_wait > before:
			gusts.append(game._fight_time)
			speeds.append(game._gust_speed)
	print("  Böen bei %s s" % [gusts.map(func(t: float) -> int: return roundi(t))])
	_check(not gusts.is_empty() and gusts[0] >= Game.WIND_START - 0.1, "Böe zu früh")
	_check(gusts.size() >= 6 and gusts.size() <= 12, "%d Böen" % gusts.size())
	_check(gusts[-1] - gusts[-2] < gusts[1] - gusts[0], "Böen werden nicht häufiger")
	_check(speeds[-1] > speeds[0] + 1.0, "Böen werden nicht stärker")
	game.free()
	_done.append("Wind")


func _test_bots() -> void:
	var game := _start(2)
	_put(game, 2, Vector3(-4, 0.05, 0))
	var near_edge: Vector2 = game._bot_brain(Vector3(game._half - 0.5, 0.05, 0))
	_check(near_edge.x < -0.5, "Bot läuft nicht vom Rand weg (%s)" % near_edge)
	var to_enemy: Vector2 = game._bot_brain(Vector3(3, 0.05, 0))
	_check(to_enemy.x < -0.5, "Bot läuft nicht zum Gegner (%s)" % to_enemy)
	game._on_gust(PI, 4.0)
	game._gust_time = 0.5
	var against: Vector2 = game._bot_brain(Vector3(0, 0.05, 4))
	_check(against.x > 0.3, "Bot stemmt sich nicht gegen den Wind (%s)" % against)
	# Ein Bot schlägt zu, wenn einer nah ist, und wirft, wenn einer weiter weg ist
	game._gust_time = 99.0
	await _settle(game, Vector3(0, 0.05, 0))
	_put(game, 2, Vector3(0, 0.05, -1.4))
	game._bot_swing_wait = 0.0
	game._bot_tick(0.01)
	_check(game._fluff[2] == Game.SWING_FLUFF, "Bot schlägt nicht zu")
	_put(game, 2, Vector3(0, 0.05, -8))
	game._bot_throw_wait = 0.0
	game._bot_tick(0.01)
	_check(game._pillow_live.size() == 1, "Bot wirft nicht")
	var p: Dictionary = game._pillow_live.values()[0]
	var closest := INF
	for i in 30:
		closest = minf(closest, Pillows.position_at(p["origin"], p["vel"], i / 60.0).distance_to(Vector3(0, 1.0, -8)))
	_check(closest < Pillows.HIT_RADIUS, "Bot wirft daneben (%.2f m)" % closest)
	game.free()
	_done.append("Bots")


## Ein ganzer Durchgang: Wer zuletzt fällt, liegt vorn; danach geht es mit neuen Prozenten weiter.
func _test_round() -> void:
	var game := _start(4)
	game._fluff[2] = 80.0
	for id in [3, 2, 4]:
		game._eliminate(id, "")
	_check(game._is_decided(), "Durchgang nicht entschieden")
	game._end_round()
	_check(game._points == { 1: 4, 4: 3, 2: 2, 3: 1 }, "Punkte falsch: %s" % [game._points])
	game._start_round()
	_check(game._alive.size() == 4 and game._fluff.values().all(func(f: float) -> bool: return f == 0.0), "neuer Durchgang nicht frisch")
	game._round = game._durchgaenge
	game._end_round()
	game._finish_game()
	_check(game.is_finished() and game._state == Game.State.DONE, "Spiel endet nicht")
	game.free()
	# Zwölf Spieler: Plätze weit genug auseinander, nicht in Hindernissen
	game = _start(PLAYERS)
	var spawns: Dictionary = game._choose_spawns(game.players)
	var points: Array = spawns.values().map(func(s: Array) -> Vector3: return s[0])
	for i in points.size():
		for j in i:
			_check(points[i].distance_to(points[j]) > 1.5, "Startplätze zu nah")
		for box: AABB in game._obstacles:
			_check(not box.grow(0.6).has_point(points[i] + Vector3(0, 0.5, 0)), "Startplatz im Hindernis")
		_check(absf(points[i].x) < game._half - 1.5 and absf(points[i].z) < game._half - 1.5, "Startplatz am Rand")
	game.free()
	_done.append("Durchgang")


func _test_cleanup() -> void:
	var game := _start(3)
	for what: String in ["Durchgang vorbei", "nächster Durchgang", "Spiel vorbei"]:
		game._state = Game.State.FIGHT
		for i in 5:
			game._pillows.add(100 + i, 2, Vector3(-30, 5, i), Vector3(0, 0, 0))
		game._on_gust(0.0, 3.0)
		match what:
			"Durchgang vorbei":
				game._end_round()
			"nächster Durchgang":
				game._start_round()
			"Spiel vorbei":
				game.force_finish()
		_check(game._pillows.active.is_empty() and game._pillow_live.is_empty(), what + ": Kissen bleiben")
		_check(game._wind_text() == "" and game._gust_time > Game.WIND_TIME, what + ": Wind weht weiter")
		_check(not game._pillows.get_children().any(func(n: Node3D) -> bool: return n.visible), what + ": Kissen zu sehen")
		# Ein verspätetes Paket wirft nichts mehr
		game._rpc_pillow(999, 2, 1, Vector3.ZERO, Vector3.RIGHT)
		_check(game._pillows.active.is_empty(), what + ": verspätetes Kissen fliegt")
		game._timer = 10000.0
	var pillows: Node = game._pillows
	game.free()
	_check(not is_instance_valid(pillows), "Kissen überleben das Minispiel")
	_done.append("aufgeräumt")
