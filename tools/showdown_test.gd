extends Node
## Test des Showdowns mit und ohne „Zu Pferd“, ohne Fenster (als Szene, weil das Spiel die
## Autoloads braucht):
##   godot --headless --path . res://tools/showdown_test.tscn
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/showdown/showdown.tscn")
const Ride := preload("res://minigames/showdown/ride.gd")
const ServerClock := preload("res://minigames/shared/server_clock.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	# Host ohne Netzwerk: Anfragen und Eingaben landen direkt beim „Server“
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 4):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	_test_info()
	_test_path()
	_test_clock()
	_test_hits()
	await _test_on_foot()
	await _test_mounted()
	await _test_tournament()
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


func _near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.001


func _ride(direction := 1.0, phase := Vector2(0.4, 2.0), start := 1000.0) -> Ride:
	return Ride.from_data([start, 0.0, 1.0, direction, phase])


# --- Bausteine -----------------------------------------------------------------------

func _test_info() -> void:
	var mutation := MinigameRegistry.get_info("showdown").get_mutation("zu_pferd")
	_check(mutation != null and mutation.chance == 20 and mutation.title == "Zu Pferd", "nicht mit 20 % angemeldet")


## Die Bahn: überall gleich, in der Arena, für beide gleich schwer.
func _test_path() -> void:
	for i in 40:
		var server: Ride = Ride.create(50000.123456 + i)
		# So kommt sie beim Client an
		var client: Ride = Ride.from_data(bytes_to_var(var_to_bytes(server.to_data())))
		var reach := 0.0
		var closest := INF
		var widest := 0.0
		var fastest := 0.0
		var forward := true
		var unfair := 0.0
		var same := true
		for step in 600:
			var t: float = server.start + step * 0.05
			for index in 2:
				var pos: Vector3 = server.ground(index, t)
				same = same and server.rider(index, t) == client.rider(index, t) and server.heading(index, t) == client.heading(index, t)
				# Äußerster Punkt des Pferds: Kopf und Hinterteil, halbe Breite mit Beinen
				var along := Vector3(-sin(server.heading(index, t)), 0, -cos(server.heading(index, t)))
				reach = maxf(reach, (pos + along * 1.5 + pos.normalized() * 0.35).length())
				reach = maxf(reach, (pos + pos.normalized() * 0.7).length())
				var moved: Vector3 = server.ground(index, t + 0.01) - pos
				forward = forward and moved.normalized().dot(along) > 0.99
			var aim: Array[float] = []
			for index in 2:
				aim.append(angle_difference(server.inward(index, t), server.facing(index, t)))
			var later := angle_difference(server.inward(0, t + 0.01), server.facing(0, t + 0.01))
			widest = maxf(widest, absf(aim[0]))
			fastest = maxf(fastest, absf(later - aim[0]) / 0.01)
			unfair = maxf(unfair, absf(absf(aim[0]) - absf(aim[1])))
			closest = minf(closest, server.ground(0, t).distance_to(server.ground(1, t)))
		_check(same, "Client rechnet eine andere Bahn")
		_check(reach < 5.6, "reitet in Fässer oder Tribüne: %.2f" % reach)
		_check(closest > 8.0, "kommen sich zu nah: %.2f" % closest)
		_check(forward, "Pferd läuft nicht vorwärts")
		_check(widest < 0.3, "Gegner wandert zu weit: %.2f" % widest)
		_check(fastest > 0.2 and fastest < 0.8, "Zieltempo %.2f rad/s" % fastest)
		_check(unfair < 0.0001, "für einen schwerer als für den anderen: %.4f" % unfair)
	# Bremsen und langsamer weiterreiten ohne Sprung
	var ride := _ride()
	var slow: Ride = ride.continued(1007.0, 0.6)
	_check(_near(slow.ground(0, 1007.0), ride.ground(0, 1007.0)), "springt beim Weiterreiten")
	_check(slow.ground(0, 1007.0).distance_to(slow.ground(0, 1007.5)) < ride.ground(0, 1007.0).distance_to(ride.ground(0, 1007.5)),
			"wird nicht langsamer")
	ride.stopped = 1005.0
	_check(_near(ride.ground(1, 1005.0), _ride().ground(1, 1005.0)), "springt beim Bremsen")
	_check(_near(ride.ground(1, 1012.0), ride.ground(1, 1015.0)) and ride.pace(1012.0) < 0.01, "bleibt nicht stehen")


## Uhrabgleich bei verschiedenem Ping: höchstens wenige ms daneben und ohne Sprünge.
func _test_clock() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for ping: float in [0.0, 0.03, 0.1, 0.3, 0.6]:
		var clock := ServerClock.new()
		var ahead := 86400.5 # Uhr des Servers gegenüber der des Clients
		var t := 100.0
		clock.guess(t - ping / 2.0 + ahead, t)
		var before := clock.now(t)
		var jump := 0.0
		for i in 600:
			t += 0.016
			clock.tick(0.016)
			if i > 100:
				jump = maxf(jump, absf(clock.now(t) - before - 0.016))
			before = clock.now(t)
			if i % 20 == 0:
				# Hin- und Rückweg schwanken getrennt
				var there := ping / 2.0 + rng.randf() * 0.02
				var back := ping / 2.0 + rng.randf() * 0.02
				clock.add_sample(t - there - back, t - back + ahead, t)
		_check(absf(clock.now(t) - t - ahead) < 0.011, "Ping %.2f: %.4f s daneben" % [ping, clock.now(t) - t - ahead])
		_check(jump < 0.002, "Ping %.2f: Uhr springt um %.4f s" % [ping, jump])
		var kept := clock.now(t)
		clock.add_sample(t + 5.0, 0.0, t)
		clock.add_sample(NAN, NAN, t)
		_check(clock.now(t) == kept, "unmögliche Antwort verstellt die Uhr")


## Getroffen wird, was der Schütze gesehen hat, egal wie spät der Schuss ankommt.
func _test_hits() -> void:
	var seen_hits := 0
	var late_hits := 0
	var old_aim_hits := 0
	for i in 100:
		var t := 1000.0 + i * 0.137
		var ride := _ride(1.0 if i % 2 else -1.0)
		for index in 2:
			var eye: Vector3 = ride.eye(index, t)
			var dir: Vector3 = (ride.rider(1 - index, t) + Vector3.UP * 1.2 - eye).normalized()
			var point: Variant = ride.hit(1 - index, t, eye, dir)
			seen_hits += int(point != null)
			if point != null:
				_check((point as Vector3).distance_to(ride.rider(1 - index, t)) < 2.1, "Treffer liegt nicht am Körper")
			late_hits += int(ride.hit(1 - index, t + 0.2, eye, dir) != null)
			# Vorbei: eine Armlänge daneben und über den Hut
			_check(ride.hit(1 - index, t, eye, dir.rotated(Vector3.UP, 0.1)) == null, "Schuss daneben trifft")
			_check(ride.hit(1 - index, t, eye, (dir + Vector3.UP * 0.12).normalized()) == null, "Schuss über den Hut trifft")
			# Wer stur geradeaus hält, trifft nur, wenn der Gegner gerade durchreitet
			var ahead := Vector3.FORWARD.rotated(Vector3.UP, ride.inward(index, t))
			old_aim_hits += int(ride.hit(1 - index, t, eye, ahead) != null)
	_check(seen_hits == 200, "genau gezielt, aber nur %d von 200 treffen" % seen_hits)
	_check(late_hits < 40, "bewegt sich nicht: %d von 200 treffen 0,2 s zu spät" % late_hits)
	_check(old_aim_hits > 10 and old_aim_hits < 100, "ohne Nachführen treffen %d von 200" % old_aim_hits)


# --- Im Spiel ------------------------------------------------------------------------

func _start(mutation: String, count := 2) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info("showdown")
	for id in range(1, count + 1):
		game.players.append(id)
	game.mutation = mutation
	add_child(game)
	game.setup(game.players, [])
	game.start()
	return game


## Bis zum „ZIEH!“ vorspulen; beide haben gezogen.
func _fight(game: Minigame) -> void:
	game._begin_ready()
	game._signal()
	for id in game._duel:
		game._drawn[id] = Time.get_ticks_msec()


func _test_on_foot() -> void:
	var game := _start("")
	var ends: Array = []
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	await _frames(5)
	_check(game._ride == null and game._horses.is_empty() and game.process_priority == 0, "Pferde ohne Mutation")
	for i in 2:
		var c: Character = game._characters[game._duel[i]]
		_check(c.position == Vector3(-7 if i == 0 else 7, 0, 0), "Duellant steht woanders")
		_check(c.get_node("Model/LegL").position.is_equal_approx(Vector3(-0.16, 0.65, 0)), "Beine verstellt")
	_fight(game)
	_check(absf(game._timer - 7.0) < 0.1, "andere Kampfzeit")
	var index: int = game._duel.find(1)
	var eye := Vector3(-7 if index == 0 else 7, 1.67, 0)
	_check(_near(game._eye_position(index), eye), "Augen woanders")
	game._rpc_shoot_mounted(eye, Vector3(-eye.x, 0, 0), ServerClock.local())
	_check(game._last_shot.is_empty(), "Reiter-Paket zählt zu Fuß")
	game._rpc_shoot(eye, Vector3(-eye.x, 0.4, 0.6))
	_check(game._last_shot.has(1) and game._state == game.State.FIGHT, "Fehlschuss zu Fuß")
	game._last_shot.clear()
	game._rpc_shoot(eye, Vector3(-eye.x, 0, 0))
	_check(game._state == game.State.RESULT and game._next_round == [1], "Treffer zu Fuß zählt nicht")
	await get_tree().create_timer(0.7).timeout
	_check(absf(game._characters[2].position.x) == 7.0, "Verlierer rutscht weg")
	_check(_near(game._camera.global_position, Vector3(0, 7, 18)), "Tribünen-Kamera verstellt")
	game._next_duel()
	_check(game.is_ending() and ends.is_empty(), "Ergebnistafel kommt sofort")
	game.finish_now()
	_check(ends == [[[1], [2]]], "Wertung zu Fuß: %s" % [ends])
	game.free()


func _test_mounted() -> void:
	var game := _start("zu_pferd")
	await _frames(5)
	_check(game._ride != null and game._horses.size() == 2, "keine Pferde")
	var index: int = game._duel.find(1)
	var opponent: Character = game._characters[2]
	var before := opponent.position
	await get_tree().create_timer(0.4).timeout
	_check(opponent.position.distance_to(before) > 0.4, "Gegner reitet nicht")
	_check(_near(opponent.position, game._ride.rider(1 - index, game._ride_time)), "Figur nicht auf der Bahn")
	_check(_near(game._horses[1 - index].position, game._ride.ground(1 - index, game._ride_time)), "Pferd nicht unter dem Reiter")
	_check(opponent.visible and not game._characters[1].visible, "falsche Figuren sichtbar")
	_check(absf(opponent.get_node("Model/LegL").rotation.z) > 0.4, "sitzt nicht rittlings")
	# Der Blick schwenkt mit dem Pferd, der Abstand dazu bleibt der der Maus
	var look := angle_difference(game._center_yaw(index), game._yaw)
	var yaw: float = game._yaw
	await get_tree().create_timer(0.4).timeout
	_check(absf(angle_difference(yaw, game._yaw)) > 0.05, "Kamera schwenkt nicht mit")
	_check(absf(angle_difference(game._center_yaw(index), game._yaw) - look) < 0.001, "Kamera verreißt den Blick")

	_fight(game)
	_check(absf(game._timer - game.RIDE_FIGHT_TIME) < 0.1, "Kampfzeit zu Pferd")
	await _frames(3)
	var t: float = game._ride_time
	var eye: Vector3 = game._eye_position(index)
	var dir: Vector3 = game._body_position(1 - index) + Vector3.UP * 1.2 - eye
	# Was nicht zählen darf
	game._rpc_shoot(eye, dir)
	game._rpc_shoot_mounted(eye, dir, NAN)
	game._rpc_shoot_mounted(Vector3(INF, 0, 0), dir, t)
	_check(game._last_shot.is_empty(), "ungültiges Paket zählt als Schuss")
	game._rpc_shoot_mounted(eye, -dir, t)
	_check(game._last_shot.has(1) and game._state == game.State.FIGHT, "Schuss nach hinten trifft")
	game._last_shot.clear()
	# Schuss von woanders: Der Server nimmt die Augen des Schützen, also daneben
	game._rpc_shoot_mounted(Vector3(0, 30, 0), dir, t)
	_check(game._last_shot.has(1) and game._state == game.State.RESULT, "Startpunkt wird nicht berichtigt")
	_check(game._fallen == 2, "Verlierer fällt nicht")
	await get_tree().create_timer(0.8).timeout
	_check(Vector2(opponent.position.x, opponent.position.z).length() < Ride.RADIUS * 0.8 and opponent.position.y < 0.5,
			"Verlierer liegt nicht innen am Boden")
	_check(_near(opponent.get_node("Model/LegL").position, Vector3(-0.16, 0.65, 0)), "Verlierer sitzt noch")
	game.free()

	# Mit Verzögerung: gezielt auf das, was vor 0,3 s zu sehen war
	for fresh: bool in [false, true]:
		game = _start("zu_pferd")
		game._ride = Ride.from_data([ServerClock.local() - 1.0, 0.0, 1.0, 1.0, Vector2(0.4, 2.0)])
		index = game._duel.find(1)
		_fight(game)
		t = ServerClock.local() - 0.3
		eye = game._ride.eye(index, t)
		dir = game._ride.rider(1 - index, t) + Vector3.UP * 1.2 - eye
		# Ehrliche Zeit trifft. Eine gelogene (dieselbe Richtung, aber jetzt) nicht.
		game._rpc_shoot_mounted(eye, dir, ServerClock.local() if fresh else t)
		_check((game._state == game.State.RESULT) != fresh, "Verzögerung wird nicht ausgeglichen" if not fresh else "bewegt sich nicht")
		game.free()
	# Uralte Zeitpunkte gehen nicht
	game = _start("zu_pferd")
	game._ride = Ride.from_data([ServerClock.local() - 20.0, 0.0, 1.0, 1.0, Vector2(0.4, 2.0)])
	index = game._duel.find(1)
	_fight(game)
	t = ServerClock.local() - 5.0
	eye = game._ride.eye(index, t)
	game._rpc_shoot_mounted(eye, game._ride.rider(1 - index, t) + Vector3.UP * 1.2 - eye, t)
	_check(game._last_shot.has(1) and game._state == game.State.FIGHT, "Schuss in die Vergangenheit trifft")
	# Niemand trifft: weiter, aber langsamer, und ohne Sprung
	var spot: Vector3 = game._ride.ground(0, ServerClock.local())
	game._timer = 0.0
	await _frames(2)
	_check(game._state == game.State.INTRO and game._ride.rate == 1.0 - game.RIDE_SLOWER, "Wiederholung nicht langsamer")
	_check(game._ride.ground(0, game._ride.start).distance_to(spot) < 0.5, "Wiederholung springt")
	# Gegner geht mitten im Ritt
	_fight(game)
	game.on_player_left(2)
	await _frames(3)
	_check(game._state == game.State.RESULT and game._next_round == [1], "Gegner weg, Duell hängt")
	game.free()


## Ganzes Turnier zu dritt mit Freilos bis zum Ende.
func _test_tournament() -> void:
	var game := _start("zu_pferd", 3)
	var ends: Array = []
	game.finished.connect(func(ranking: Array) -> void: ends.append(ranking))
	for round in 4:
		if game.is_ending():
			break
		await _frames(2)
		_fight(game)
		game._end_duel(game._duel[0], game._duel[1], "Test")
		await _frames(2)
		game._next_duel()
	game.finish_now()
	_check(ends.size() == 1 and ends[0].size() == 3, "Turnier endet nicht: %s" % [ends])
	await _frames(3)
	_check(game._ride == null and not game._horses.any(func(h: Node3D) -> bool: return h.visible), "Pferde bleiben stehen")
	for id: int in game._characters:
		_check(game._characters[id].get_node("Model/LegR").rotation.z == 0.0, "Figur sitzt auf der Tribüne noch rittlings")
	# Blick (-Z): Die Tribüne (z > 0) schaut zur Straße, der Sieger auf der Straße zu Tribüne und Kamera
	for id: int in game._characters:
		var figure: Character = game._characters[id]
		var champion: bool = id == ends[0][0][0]
		var facing := -figure.global_basis.z.normalized()
		_check(facing.dot(Vector3.BACK if champion else Vector3.FORWARD) > 0.7,
				"%s %d zeigt den Rücken" % ["Sieger" if champion else "Zuschauer", id])
	game.free()
	# Zeitlimit des Frameworks mitten im Duell
	game = _start("zu_pferd", 3)
	var stopped: Array = []
	game.finished.connect(func(ranking: Array) -> void: stopped.append(ranking))
	_fight(game)
	game.force_finish()
	await _frames(3)
	_check(stopped.size() == 1 and game._ride == null, "Zeitlimit beendet die Runde nicht")
	game.free()
