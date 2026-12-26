extends Node
## Test des Minispiels „Schwerkraft-Billard“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/schwerkraft_billard_test.tscn
## Endet mit 0 (alles gut) oder 1. Über das echte Netz: tools/schwerkraft_billard_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Physik (Sonne zieht überall: außerhalb des Sogs langsame Drift, nah stärker
## als fern, mit Obergrenze; Sonne, Bande, Planeten, Stöße mit Schuld), Startplätze für 2 bis 12, Rückkehrplätze, Kraftanzeige, Vorschau, Bot-Wertung,
## Schüsse am Server (Nachladen, verglüht, unsinnige Werte), Punkte (Abschuss, selbst, Teamkollege),
## Rückkehr, Zustände vom Server (alte werden verworfen), kleineres Sonnensystem für 2 bis 4 Spieler,
## ganze Partien mit 2 und 12 Spielern
## (Bot-Schüsse) bis zur Rangliste, Teams, Verlassen, Zeitablauf.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/schwerkraft_billard/schwerkraft_billard.tscn")
const Game := preload("res://minigames/schwerkraft_billard/schwerkraft_billard.gd")
const Space := preload("res://minigames/schwerkraft_billard/billard_space.gd")

const DT := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []
var _finished_count := 0


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	get_window().size = Vector2i(1280, 720)
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await _frames(2)
	_test_info()
	_test_physics()
	_test_sun_everywhere()
	_test_spots()
	_test_helpers()
	await _test_shots()
	await _test_scoring()
	await _test_snapshot()
	await _test_full_game(2)
	await _test_full_game(12)
	await _test_teams()
	await _test_leaving()
	await _test_timeout()
	_check(_done.size() == 13, "nicht bis zum Ende gekommen: %s" % [_done])
	print("schwerkraft_billard_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _start(count: int, teams: Array = []) -> Game:
	_ranking = []
	_finished_count = 0
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = teams
	game.info = MinigameRegistry.get_info("schwerkraft_billard")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finished_count += 1)
	game.setup(game.players, teams)
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


func _moon(pos: Vector2, vel := Vector2.ZERO, index := 0) -> Space.Moon:
	var m := Space.Moon.new()
	m.pos = pos
	m.vel = vel
	m.index = index
	return m


## Lässt die Monde laufen (Regeln an), gibt die Namen der Ereignisse zurück.
func _run(moons: Array, seconds: float, t0 := 0.0) -> Array:
	var events: Array = []
	var t := t0
	while t < t0 + seconds:
		t += DT
		events.append_array(Space.step(moons, t, DT, true).map(func(e: Array) -> String: return e[0]))
	return events


## Spielt in der laufenden Partie Bot-Schüsse, bis sie vorbei ist (oder max Sekunden Spielzeit).
func _play_out(game: Game, seconds: float) -> void:
	var t := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var chance := 0.5 if game.players.size() <= 4 else 0.2 # Bot-Rechnung ist teuer
	while _finished_count == 0 and t < seconds:
		t += DT
		if game._phase == Game.Phase.PLAY and int(t * 60.0) % 30 == 0:
			for i in game.players.size():
				var id: int = game.players[i]
				if game._can_shoot(id) and rng.randf() < chance:
					var shot := Space.bot_shot(game._moons, i, game._clock, game._friends_of(i), rng)
					game.server_shot(id, shot[0], shot[1])
		game._physics_process(DT)


# --- Physik -------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("schwerkraft_billard")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and info.supports_teams, "solo und Team")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/schwerkraft_billard.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.max_duration > Game.GAME_TIME + Game.OVER_TIME + 5.0, "Zeitlimit zu knapp")
	_done.append("info")


func _test_physics() -> void:
	# Ein liegender Mond außerhalb des Sogs driftet nur langsam zur Sonne (Planeten weit weg)
	var far := _far_from_planets(13.0)
	var m := _moon(far)
	_run([m], 2.0)
	var drift := far.length() - m.pos.length()
	_check(Space.creeping(m) and drift > 0.1 and drift < 0.5 and absf(m.pos.angle_to(far)) < 0.01,
			"liegender Mond driftet nicht langsam zur Sonne: %s (%.2f m)" % [m.pos, drift])
	# Im Sog: wird angezogen und verglüht
	m = _moon(_far_from_planets(Space.PULL_RADIUS - 1.0))
	var events := _run([m], 12.0)
	_check(m.state == Space.State.DEAD and events.has("sun"), "Mond im Sog verglüht nicht (%s, %s)" % [m.pos, m.state])
	_check(Space.PULL_RADIUS > Space.SUN_RADIUS + 3.0 and Space.PULL_RADIUS < Space.START_RADIUS - 2.0, "Sog unpassend groß")
	# Ein schneller Schuss nach außen: Bande hält ihn, er bleibt außerhalb des Sogs liegen
	m = _moon(far, far.normalized() * Space.MAX_SPEED)
	var max_r := 0.0
	var t := 0.0
	while t < 10.0:
		t += DT
		Space.step([m], t, DT, true)
		max_r = maxf(max_r, m.pos.length())
	_check(max_r <= Space.ARENA_RADIUS - Space.MOON_RADIUS + 0.01, "Mond verlässt die Arena: %.2f" % max_r)
	# Die Bande federt: senkrecht zurück mit 115 %, mindestens WALL_KICK, nie über MAX_SPEED
	var out_dir := far.normalized()
	var beyond := out_dir * (Space.ARENA_RADIUS - Space.MOON_RADIUS + 0.05)
	m = _moon(beyond, out_dir * 8.0 + out_dir.orthogonal() * 2.0)
	Space._bounce_wall(m)
	_check(absf(m.vel.dot(-out_dir) - 8.0 * Space.WALL_BOUNCE) < 0.01 and absf(m.vel.dot(out_dir.orthogonal()) - 2.0) < 0.01,
		"Bande federt nicht: %s" % m.vel)
	_check(m.pos.length() <= Space.ARENA_RADIUS - Space.MOON_RADIUS + 0.001, "Mond steckt in der Bande")
	m = _moon(beyond, out_dir * 0.5)
	Space._bounce_wall(m)
	_check(m.vel.dot(-out_dir) >= Space.WALL_KICK - 0.01, "Bande stößt langsamen Mond nicht weg: %s" % m.vel)
	m = _moon(beyond, out_dir * Space.MAX_SPEED)
	Space._bounce_wall(m)
	_check(m.vel.length() <= Space.MAX_SPEED + 0.01 and m.vel.dot(out_dir) < 0.0, "Bande beschleunigt über Höchsttempo: %s" % m.vel)
	# Ein mittlerer Schuss nach außen prallt ab und bleibt außerhalb des Sogs liegen
	m = _moon(far, far.normalized() * 7.0)
	_run([m], 10.0)
	_check(Space.creeping(m) and m.pos.length() > Space.PULL_RADIUS + 2.0, "Mond kommt nicht zur Ruhe: %s %s" % [m.pos, m.vel])
	# Ausrollen ohne Schwerkraft entspricht der Formel (grob, die Schwerkraft ist außen schwach)
	_check(absf(Space.roll_distance(Space.MAX_SPEED) - 27.0) < 2.0, "Rollweg: %.1f" % Space.roll_distance(Space.MAX_SPEED))
	# Stoß: der Schütze gibt sein Tempo ab, der andere merkt sich, wer es war
	var a := _moon(Vector2(0.0, 16.0), Vector2(-12.0, 0.0), 0)
	var b := _moon(Vector2(-3.0, 16.0), Vector2.ZERO, 1)
	var hit := false
	for i in 30:
		for ev: Array in Space.step([a, b], i * DT, DT, true):
			hit = hit or ev[0] == "hit"
	_check(hit and b.vel.x < -8.0 and a.vel.length() < 2.0, "Stoß überträgt nicht (%s, %s)" % [a.vel, b.vel])
	_test_kick()
	_check(b.touched_by == 0 and a.touched_by == -1, "Schuld beim Stoß falsch (%d, %d)" % [b.touched_by, a.touched_by])
	_check(a.pos.distance_to(b.pos) >= Space.MOON_RADIUS * 2.0 - 0.01, "Monde stecken ineinander")
	# Planet wirft zurück, Mond steckt nicht drin
	var p0 := Space.planet_pos(1, 0.0)
	m = _moon(p0 + p0.normalized() * 4.0, -p0.normalized() * 10.0)
	var closest := 99.0
	for i in 60:
		Space.step([m], i * DT, DT, true)
		closest = minf(closest, m.pos.distance_to(Space.planet_pos(1, i * DT)))
	_check(closest >= Space.PLANETS[1]["radius"] + Space.MOON_RADIUS - 0.05, "Mond im Planeten: %.2f" % closest)
	_check(m.vel.dot(p0.normalized()) > 0.0, "Planet wirft nicht zurück")
	# Schwerkraft lenkt: ein Schuss an der Sonne vorbei wird gekrümmt
	var shot := Space.preview(Vector2(-6.0, 4.0), Vector2(14.0, 0.0), 0.0, 0.8, 16)
	_check(shot.size() > 5 and shot[shot.size() - 1].y < 3.0, "Sonne lenkt nicht (%s)" % [shot[shot.size() - 1]])
	_done.append("physics")


## Rückstoß: Nur der Angestoßene fliegt stärker weg, höchstens mit KICK_MAX_SPEED (sonst schaukelt es sich auf).
func _test_kick() -> void:
	for swap: bool in [false, true]: # egal, wer in der Liste zuerst steht
		for speed: float in [6.0, Space.MAX_SPEED]:
			var shooter := _moon(Vector2(0.0, 16.0), Vector2(-speed, 0.0), 0)
			var victim := _moon(Vector2(-1.3, 16.0), Vector2.ZERO, 1)
			if swap:
				Space._collide(victim, shooter, 0.0)
			else:
				Space._collide(shooter, victim, 0.0)
			var normal := speed * (1.0 + Space.MOON_BOUNCE) * 0.5
			_check(absf(victim.vel.x + minf(normal * Space.HIT_KICK, Space.KICK_MAX_SPEED)) < 0.01, "Rückstoß bei %.0f m/s: %s" % [speed, victim.vel])
			_check(absf(shooter.vel.x + speed - normal) < 0.01, "Stoßender wird mit weggeschleudert: %s" % shooter.vel)
	# Ist jemand schon schneller als der Deckel, bremst der Stoß ihn nicht aus
	_check(Space._kicked(Vector2(35.0, 0.0), Vector2(2.0, 0.0)).is_equal_approx(Vector2(37.0, 0.0)), "Deckel bremst einen normalen Stoß")
	# Dichter Haufen: Tempo bleibt begrenzt (zwei Monde am Deckel können einander ihr ganzes Tempo übergeben: mal Wurzel 2)
	var pile: Array = []
	for i in 12: # zwei Ringe fliegen von allen Seiten auf einen Punkt zu
		var dir := Vector2.from_angle(TAU * i / 6.0 + (0.4 if i >= 6 else 0.0))
		pile.append(_moon(Vector2(0.0, 13.0) + dir * (1.7 if i < 6 else 3.4), -dir * 15.0, i))
	var fastest := 0.0
	for i in 300:
		Space.step(pile, i * DT, DT, true)
		for m: Space.Moon in pile:
			fastest = maxf(fastest, m.vel.length())
	_check(fastest < 30.0 * sqrt(2.0), "Monde schaukeln sich auf: %.0f m/s" % fastest)


## Die Sonne wirkt auf der ganzen Karte, nah stärker als fern, mit Obergrenze (Wunsch von Niklas).
func _test_sun_everywhere() -> void:
	for n in [2, 5, 12]:
		Space.configure(n)
		var last_creep := 0.0
		var last_pull := 0.0
		var r := Space.ARENA_RADIUS
		while r > 0.05:
			var pos := Vector2.from_angle(r) * r
			# Anziehung der Sonne allein (ohne Planeten), wie in Space.gravity
			var pull := Space.SUN_PULL / maxf(r * r, Space.SUN_RADIUS * Space.SUN_RADIUS)
			var creep := Space.sun_creep(pos)
			_check(creep.length() > 0.0 and creep.dot(-pos) > 0.0, "%d Spieler: keine Drift zur Sonne bei %.1f m" % [n, r])
			_check(creep.length() <= Space.SUN_CREEP_MAX + 0.0001, "%d Spieler: Obergrenze überschritten bei %.1f m: %.3f" % [n, r, creep.length()])
			_check(creep.length() >= last_creep - 0.0001 and pull >= last_pull, "%d Spieler: nah schwächer als fern bei %.1f m" % [n, r])
			last_creep = creep.length()
			last_pull = pull
			r -= 0.25
		# fern kaum spürbar, am Sog-Rand deutlich (mehr als das Vierfache)
		var edge := Space.sun_creep(Vector2(Space.ARENA_RADIUS, 0.0)).length()
		var rim := Space.sun_creep(Vector2(Space.PULL_RADIUS, 0.0)).length()
		_check(edge > 0.03 and edge < 0.12, "%d Spieler: Drift an der Bande %.3f" % [n, edge])
		_check(rim > edge * 3.0 and rim < Space.STOP_SPEED, "%d Spieler: Drift am Sog %.3f" % [n, rim])
		# Obergrenze greift wirklich (nah an der Sonne wäre die Formel weit darüber)
		_check(Space.SUN_CREEP * Space.SUN_PULL / pow(Space.SUN_RADIUS, 2.0) > Space.SUN_CREEP_MAX * 2.0
				and is_equal_approx(Space.sun_creep(Vector2(0.0, Space.SUN_RADIUS)).length(), Space.SUN_CREEP_MAX), "%d Spieler: Obergrenze greift nicht" % n)
		# Ein Mond an der Bande kommt der Sonne von selbst näher
		var m := _moon(_far_from_planets(Space.ARENA_RADIUS - 1.0))
		var start := m.pos.length()
		_run([m], 5.0)
		_check(m.state == Space.State.FLY and m.pos.length() < start - 0.2, "%d Spieler: Mond an der Bande driftet nicht (%.2f -> %.2f)" % [n, start, m.pos.length()])
		# Startring bis Sog: weder sofort noch nie (spielbar)
		var spot := _far_from_planets(Space.START_RADIUS)
		var secs := 0.0
		var p := spot.length()
		while p > Space.PULL_RADIUS and secs < 120.0:
			p -= Space.sun_creep(Vector2(p, 0.0)).length() * 0.05
			secs += 0.05
		_check(secs > 8.0 and secs < 40.0, "%d Spieler: vom Startring in den Sog in %.0f s" % [n, secs])
		# Zwei driftende Monde, die sich berühren: kein Stoß, keine Schuld
		var a := _moon(spot, Vector2.ZERO, 0)
		var b := _moon(spot + spot.orthogonal().normalized() * Space.MOON_RADIUS * 1.9, Vector2.ZERO, 1)
		var hit := false
		for i in 60:
			for ev: Array in Space.step([a, b], i * DT, DT, true):
				hit = hit or ev[0] == "hit"
		_check(not hit and a.touched_by == -1 and b.touched_by == -1, "%d Spieler: Drift zählt als Stoß" % n)
		_check(a.pos.distance_to(b.pos) >= Space.MOON_RADIUS * 2.0 - 0.01, "%d Spieler: driftende Monde stecken ineinander" % n)
	# Ein Schuss im Flug spürt die Sonne auch weit draußen: Bahn krümmt sich zur Sonne
	Space.configure(12)
	var shot := Space.preview(Vector2(-10.0, 16.0), Vector2(12.0, 0.0), 0.0, 1.0, 20)
	_check(shot.size() > 10 and shot[shot.size() - 1].y < 15.8, "Sonne lenkt außen nicht (%s)" % [shot[shot.size() - 1]])
	_done.append("sun_everywhere")


## Punkt auf Radius r, möglichst weit weg von allen Planeten zur Zeit 0 bis 3 s.
func _far_from_planets(r: float) -> Vector2:
	var best := Vector2.ZERO
	var gap := -1.0
	for k in 72:
		var p := Vector2.from_angle(TAU * k / 72.0) * r
		var g := 99.0
		for j in Space.PLANETS.size():
			for t in [0.0, 1.0, 2.0, 3.0, 6.0, 12.0]:
				g = minf(g, p.distance_to(Space.planet_pos(j, t)))
		if g > gap:
			gap = g
			best = p
	return best


func _test_spots() -> void:
	for n in range(2, 13):
		Space.configure(n)
		# Abstand Sog zu Startring: groß 2 m; in kleinen Runden liegt alles enger, dort mehr als ein Mond breit ist
		var gap := 2.0 if n >= 4 else Space.MOON_RADIUS * 2.0 + 0.2
		_check(Space.PULL_RADIUS > Space.SUN_RADIUS + 3.0 and Space.PULL_RADIUS < Space.START_RADIUS - gap, "%d Spieler: Sog unpassend groß" % n)
		for k in Space.PLANETS.size():
			var p: Dictionary = Space.PLANETS[k]
			# Startring liegt zwischen den Planetenbahnen, außen bleibt Platz für einen Mond
			_check(absf(Space.START_RADIUS - p["orbit"]) > p["radius"] + Space.MOON_RADIUS + 0.1, "%d Spieler: Startring auf Bahn %d" % [n, k])
			_check(Space.ARENA_RADIUS - p["orbit"] - p["radius"] >= Space.MOON_RADIUS * 2.0 + 0.05, "%d Spieler: Planet %d an der Bande" % [n, k])
		var spots := Space.start_spots(n)
		_check(spots.size() == n, "%d Startplätze" % n)
		for i in spots.size():
			_check(Space.can_rest(spots[i]), "Startplatz im Sog")
			for k in Space.PLANETS.size():
				_check(spots[i].distance_to(Space.planet_pos(k, 0.0)) > Space.PLANETS[k]["radius"] + Space.MOON_RADIUS + 0.1,
						"%d Spieler: Startplatz %d im Planeten %d" % [n, i, k])
			for j in i:
				_check(spots[i].distance_to(spots[j]) > Space.MOON_RADIUS * 2.0 + 1.0, "%d Spieler: Startplätze zu nah" % n)
		# Rückkehr: frei, außerhalb des Sogs, auch wenn alle anderen auf dem Startring liegen
		var moons: Array = []
		for p in spots:
			moons.append(_moon(p))
		var dead := n - 1
		moons[dead].state = Space.State.DEAD
		for t in [0.0, 17.0, 40.0]:
			var spot := Space.respawn_spot(moons, dead, t)
			_check(Space.can_rest(spot) and spot.length() < Space.ARENA_RADIUS - Space.MOON_RADIUS, "%d Spieler: Rückkehrplatz %s" % [n, spot])
			for j in moons.size():
				if j != dead:
					_check(spot.distance_to(moons[j].pos) > Space.MOON_RADIUS * 2.0 + 0.5, "%d Spieler: Rückkehr auf Mond %d" % [n, j])
			for k in Space.PLANETS.size():
				_check(spot.distance_to(Space.planet_pos(k, t)) > Space.PLANETS[k]["radius"] + Space.MOON_RADIUS, "%d Spieler: Rückkehr in Planet %d" % [n, k])
	# Kleine Runden: kleineres Sonnensystem, je weniger Spieler, desto kleiner; ab 5 wie bisher
	var arenas: Array[float] = []
	for n in [2, 3, 4, 5, 12]:
		Space.configure(n)
		arenas.append(Space.ARENA_RADIUS)
	_check(arenas[0] < arenas[1] and arenas[1] < arenas[2] and arenas[2] < arenas[3], "kleine Runden nicht kleiner: %s" % [arenas])
	_check(arenas[3] == Space.BASE_ARENA_RADIUS and arenas[4] == Space.BASE_ARENA_RADIUS, "ab 5 Spielern nicht wie bisher: %s" % [arenas])
	_check(Space.SUN_PULL == Space.BASE_SUN_PULL and Space.START_RADIUS == 12.5 and Space.PLANETS == Space.BASE_PLANETS
			and Space.RESPAWN_RADII == [12.5, 16.0, 14.2], "großes Sonnensystem verändert")
	_done.append("spots")


func _test_helpers() -> void:
	_check(is_equal_approx(Game.charge_power(Game.CHARGE_PERIOD * 0.5), 1.0), "Kraft oben")
	_check(Game.charge_power(Game.CHARGE_PERIOD) < 0.05, "Kraft pendelt nicht zurück")
	_check(absf(Space.shot_velocity(0.0, 1.0).length() - Space.MAX_SPEED) < 0.01, "Höchsttempo")
	_check(absf(Space.shot_velocity(0.0, 0.0).length() - Space.MIN_SPEED) < 0.01, "Mindesttempo")
	# Bot: Gegner liegt zwischen ihm und der Sonne -> schießt ihn hinein
	var me := _moon(Vector2(0.0, 15.0), Vector2.ZERO, 0)
	var other := _moon(Vector2(0.0, 10.6), Vector2.ZERO, 1)
	var t0 := _quiet_time(Vector2(0.0, 12.0))
	var shot := Space.bot_shot([me, other], 0, t0)
	_check(shot[2] > 5.0, "Bot findet den Abschuss nicht (%s)" % [shot])
	_check(Space.score_shot([me, other], 0, Vector2(0.0, -Space.MAX_SPEED), t0) > 5.0, "Wertung: Abschuss zählt nicht")
	_check(Space.score_shot([me, other], 0, Vector2(0.0, -Space.MAX_SPEED), t0, [1]) < 0.0, "Wertung: Teamkollege zählt als Abschuss")
	# Bot im Sog rettet sich: bester Schuss ohne eigenen Absturz
	var lost := _moon(Vector2(0.0, 6.0), Vector2(0.0, -3.0), 0)
	var far := _moon(Vector2(0.0, -15.0), Vector2.ZERO, 1)
	shot = Space.bot_shot([lost, far], 0, t0)
	_check(shot[2] > -10.0, "Bot rettet sich nicht aus dem Sog (%s)" % [shot])
	_done.append("helpers")


## Spielzeit, zu der kein Planet in der Nähe von pos ist (für Bot-Prüfungen ohne Zufall).
func _quiet_time(pos: Vector2) -> float:
	for k in 120:
		var t := k * 0.5
		var ok := true
		for j in Space.PLANETS.size():
			for ahead in [0.0, 1.0, 2.0, 3.0]:
				if Space.planet_pos(j, t + ahead).distance_to(pos) < 6.0 or Space.planet_pos(j, t + ahead).distance_to(Vector2(0, 5)) < 3.0:
					ok = false
		if ok:
			return t
	return 0.0


# --- Spiel am Server -----------------------------------------------------------------------

func _test_shots() -> void:
	var game := _start(3)
	await _frames(1)
	_check(game.server_shot(1, 0.3, 0.5), "erster Schuss abgelehnt")
	_check(game._moons[0].version == 1 and game._moons[0].vel.length() > Space.MIN_SPEED, "Schuss wirkt nicht")
	_check(not game.server_shot(1, 0.3, 0.5), "Schuss ohne Nachladen")
	for i in int(Game.RELOAD / DT) + 2:
		game._physics_process(DT)
	_check(game._can_shoot(1), "nach dem Nachladen nicht bereit")
	_check(not game.server_shot(2, NAN, 0.5) and not game.server_shot(2, 0.0, INF), "unsinnige Werte angenommen")
	_check(not game.server_shot(99, 0.0, 0.5), "Fremder darf schießen")
	game.server_shot(2, 0.0, 7.0)
	_check(game._moons[1].vel.length() <= Space.MAX_SPEED + 0.01, "Kraft nicht begrenzt")
	game._moons[2].state = Space.State.DEAD
	_check(not game.server_shot(3, 0.0, 0.5), "verglühter Mond schießt")
	await _stop(game)
	_done.append("shots")


func _test_scoring() -> void:
	var game := _start(4)
	await _frames(1)
	# Spieler 2 stößt Spieler 3 an, der verglüht: +1 für 2
	var m: Space.Moon = game._moons[2]
	m.touched_by = 1
	m.touched_at = game._clock
	m.pos = Vector2(0.0, Space.SUN_RADIUS + 0.5)
	m.vel = Vector2(0.0, -3.0)
	_until_dead(game, m)
	_check(m.state == Space.State.DEAD, "Mond verglüht nicht")
	_check(game._points[2] == 1 and game._knockouts[2] == 1 and game._points[3] == 0, "Abschuss falsch gewertet: %s" % [game._points])
	# Zu lange her: zählt als selbst hineingefallen
	m = game._moons[3]
	m.touched_by = 0
	m.touched_at = game._clock - Game.CREDIT_TIME - 1.0
	m.pos = Vector2(Space.SUN_RADIUS + 0.5, 0.0)
	m.vel = Vector2(-3.0, 0.0)
	_until_dead(game, m)
	_check(game._points[4] == -1 and game._falls[4] == 1 and game._points[1] == 0, "Selbst hineingefallen falsch: %s" % [game._points])
	# Vergeblicher Rettungsschuss: Der Angreifer behält seinen Punkt noch RESCUE_CREDIT s, danach nicht mehr
	for late: bool in [false, true]:
		var before: int = game._points[2]
		var falls: int = game._falls[1]
		m = game._moons[0]
		m.state = Space.State.FLY
		m.touched_by = 1
		m.touched_at = game._clock
		m.pos = Vector2(0.0, 9.0)
		game._reload[0] = 0.0
		_check(game.server_shot(1, 0.0, 0.0), "Rettungsschuss abgelehnt")
		var shot_at: float = game._clock
		game._clock += Game.RESCUE_CREDIT - 1.0
		game._reload[0] = 0.0
		game.server_shot(1, 0.0, 0.0) # ein zweiter verlängert die Frist nicht
		game._clock = shot_at + Game.RESCUE_CREDIT + (0.2 if late else -0.2)
		game._server_sun(0)
		_check(game._points[2] - before == (0 if late else 1) and game._falls[1] - falls == (1 if late else 0),
				"Rettungsschuss %s: %s" % ["zu lange her" if late else "gerade eben", game._points])
	# Rückkehr nach RESPAWN_TIME, frei und außerhalb des Sogs
	for i in int(Game.RESPAWN_TIME / DT) + 3:
		game._physics_process(DT)
	m = game._moons[2]
	_check(m.state == Space.State.FLY and Space.can_rest(m.pos) and m.version == 1, "Mond kommt nicht zurück (%s, v%d)" % [m.pos, m.version])
	_check(game._characters[2].visible, "Figur nach der Rückkehr unsichtbar")
	await _stop(game)
	# Teams: Teamkollege in die Sonne kostet den Schützen einen Punkt
	game = _start(4, [[1, 2], [3, 4]])
	await _frames(1)
	m = game._moons[1]
	m.touched_by = 0
	m.touched_at = game._clock
	m.pos = Vector2(0.0, -(Space.SUN_RADIUS + 0.5))
	m.vel = Vector2(0.0, 3.0)
	_until_dead(game, m)
	_check(game._points[1] == -1 and game._knockouts[1] == 0, "Teamkollege falsch gewertet: %s" % [game._points])
	await _stop(game)
	_done.append("scoring")


func _until_dead(game: Game, m: Space.Moon) -> void:
	for i in 60:
		if m.state == Space.State.DEAD:
			return
		game._physics_process(DT)


func _test_snapshot() -> void:
	var game := _start(2)
	await _frames(1)
	# Wie ein Client: ein Zustand mit älterer Version wird verworfen, ein neuerer übernommen
	var m: Space.Moon = game._moons[0]
	m.version = 3
	var start := m.pos
	var data := PackedFloat32Array([5.0, 50.0, 1.0, 1.0, 0.0, 0.0, 2.0, 2.0, 0.0, 0.0])
	game._rpc_snapshot(data, PackedInt32Array([Space.State.FLY, 2, Space.State.FLY, 0]))
	_check(m.pos == start, "alter Zustand übernommen")
	_check(game._moons[1].pos == Vector2(2.0, 2.0), "neuer Zustand nicht übernommen")
	game._rpc_snapshot(data, PackedInt32Array([Space.State.FLY, 4, Space.State.FLY, 0]))
	_check(m.pos == Vector2(1.0, 1.0) and m.version == 4, "neuere Version nicht übernommen")
	# Verglüht (Ereignis): Zustand derselben Version weckt ihn nicht auf
	game._on_sun(0, -1, { 1: -1 })
	game._rpc_snapshot(data, PackedInt32Array([Space.State.FLY, 4, Space.State.FLY, 0]))
	_check(m.state == Space.State.DEAD, "alter Zustand weckt verglühten Mond")
	game._rpc_snapshot(PackedFloat32Array([1.0]), PackedInt32Array())
	await _stop(game)
	_done.append("snapshot")


func _test_full_game(count: int) -> void:
	var game := _start(count)
	await _frames(1)
	var small := count <= 4
	_check((Space.ARENA_RADIUS < Space.BASE_ARENA_RADIUS) == small, "%d Spieler: Arena %.1f" % [count, Space.ARENA_RADIUS])
	_check((game._camera.position.length() < Vector3(0.0, 33.0, 21.0).length() - 1.0) == small, "%d Spieler: Kamera %s" % [count, game._camera.position])
	await _play_out(game, Game.GAME_TIME + Game.OVER_TIME + 5.0)
	_check(_finished_count == 1, "%d Spieler: Partie endet nicht" % count)
	var all: Array = []
	for group: Array in _ranking:
		all.append_array(group)
	all.sort()
	_check(all.size() == count, "%d Spieler: Rangliste unvollständig %s" % [count, _ranking])
	var deaths := 0
	for id in game.players:
		deaths += game._knockouts[id] + game._falls[id]
	_check(deaths > 0, "%d Spieler: niemand in der Sonne" % count)
	var best: int = game._points[_ranking[0][0]]
	_check(game.players.all(func(id: int) -> bool: return game._points[id] <= best), "%d Spieler: Sieger hat nicht die meisten Punkte" % count)
	print("  %d Spieler: %s" % [count, game.result_line()])
	await _stop(game)
	_done.append("full%d" % count)


func _test_teams() -> void:
	var game := _start(6, [[1, 2, 3], [4, 5, 6]])
	await _frames(1)
	_check(game._friends_of(0) == [1, 2] and game._friends_of(4) == [3, 5], "Teamkollegen falsch")
	game._points[1] = 2
	game._points[2] = -1
	game._points[4] = 0
	game.force_finish()
	_check(_ranking.size() == 2 and _ranking[0].has(1) and _ranking[0].size() == 3, "Teamwertung falsch: %s" % [_ranking])
	await _stop(game)
	_done.append("teams")


func _test_leaving() -> void:
	var game := _start(3)
	await _frames(1)
	game.on_player_left(2)
	_check(game._moons[1].state == Space.State.GONE and not game._characters[1].visible, "Verlassen versteckt den Mond nicht")
	_check(not game._can_shoot(2), "Weggegangener schießt")
	game.on_player_left(1)
	game.on_player_left(3)
	_check(_finished_count == 1, "alle weg: Partie endet nicht")
	await _stop(game)
	_done.append("leaving")


func _test_timeout() -> void:
	var game := _start(3)
	await _frames(1)
	game._points[3] = 2
	game.force_finish()
	game.force_finish()
	_check(_finished_count == 1 and _ranking[0] == [3], "Zeitablauf: %s" % [_ranking])
	await _stop(game)
	_done.append("timeout")
