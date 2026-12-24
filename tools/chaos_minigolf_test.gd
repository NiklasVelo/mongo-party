extends Node
## Test des Minispiels „Chaos-Minigolf“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/chaos_minigolf_test.tscn
## Endet mit 0 (alles gut) oder 1. Über das echte Netz: tools/chaos_minigolf_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Ballphysik (Banden, Pfosten, Bälle stoßen sich, Ausrollen), Loch, Lava,
## Looping (mit und ohne Schwung), Windmühle, Drehbalken, Abschlagplätze für 2 bis 12, Kraftanzeige,
## Schläge am Server (nur liegend, höchstens 7), Zustände vom Server (alte werden verworfen),
## ganze Partien mit 2 und 12 Spielern (Bot-Schläge) bis zur Rangliste, Teams, Verlassen, Zeitablauf.
## Karten: Auswahl je Runde (Wiese/Reichstag), alle sechs Reichstag-Bahnen von Bots lösbar, ohne dass ein
## Ball die Bahn verlässt, Böden ohne Lücken, Lichtschacht wie Lava, ganze Reichstag-Partien (4 und 12).
## Reichstag dazu: jeder Weg jeder Bahn einzeln lösbar, Bots kommen von überall ins Loch, harte Zufallsschläge
## bleiben auf der Bahn und kommen zur Ruhe; Freitreppe, Rollsteig, Türen, Rohrpost (auch am Client), Wagen.
## Drachenschloss genauso (alle sechs Bahnen, Partien mit 4 und 12), dazu Feuerbalken und Stampfblöcke:
## Sie stoßen, halten auf, klemmen keinen Ball ein und schießen keinen aus der Bahn.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/chaos_minigolf/chaos_minigolf.tscn")
const Game := preload("res://minigames/chaos_minigolf/chaos_minigolf.gd")
const Course := preload("res://minigames/chaos_minigolf/golf_course.gd")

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
	GameManager.round_seed = _seed_for(Course.Map.MEADOW)
	await _frames(2)
	_test_info()
	_test_maps()
	_test_map_holes(Course.Map.REICHSTAG)
	_test_map_holes(Course.Map.CASTLE)
	_test_castle_obstacles()
	_test_reichstag_routes()
	_test_reichstag_parts()
	await _test_reichstag_tube_client()
	_test_physics()
	_test_rules()
	_test_obstacles()
	_test_tees()
	_test_charge()
	await _test_shots()
	await _test_snapshot()
	await _test_full_game(2)
	await _test_full_game(12)
	await _test_teams()
	await _test_leaving()
	await _test_timeout()
	await _test_map_game(Course.Map.REICHSTAG, 4)
	await _test_map_game(Course.Map.REICHSTAG, 12)
	await _test_map_game(Course.Map.CASTLE, 4)
	await _test_map_game(Course.Map.CASTLE, 12)
	_check(_done.size() == 24, "nicht bis zum Ende gekommen: %s" % [_done])
	print("chaos_minigolf_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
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
	game.info = MinigameRegistry.get_info("chaos_minigolf")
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


func _ball(pos: Vector2, vel := Vector2.ZERO) -> Course.Ball:
	var b := Course.Ball.new()
	b.pos = pos
	b.spot = pos
	b.vel = vel
	return b


## Lässt die Bälle auf Bahn h laufen, bis alle liegen (oder max Sekunden). Gibt die Ereignisse zurück.
func _run(h: Dictionary, balls: Array, seconds := 12.0, t0 := 0.0) -> Array:
	var events: Array = []
	var t := t0
	while t < t0 + seconds:
		t += DT
		events.append_array(Course.step(h, balls, t, DT, true).map(func(e: Array) -> String: return e[0]))
		if balls.all(func(b: Course.Ball) -> bool: return b.state != Course.State.LOOP and (b.state != Course.State.ROLL or b.resting())):
			break
	return events


## Spielt in der laufenden Partie Bot-Schläge, bis sie vorbei ist (oder max Sekunden Spielzeit).
func _play_out(game: Game, seconds: float) -> void:
	var t := 0.0
	while _finished_count == 0 and t < seconds:
		t += DT
		if game._phase == Game.Phase.PLAY and int(t * 60.0) % 20 == 0:
			for i in game.players.size():
				var id: int = game.players[i]
				if game._can_shoot(id):
					var shot := Course.bot_shot(Course.hole(game._hole), game._balls[i].pos)
					if Course.doors_ready(Course.hole(game._hole), game._balls[i].pos, shot, game._clock):
						game.server_shot(id, shot[0], shot[1])
		game._physics_process(DT)


## Erste Saat, deren Runde auf Karte map spielt.
func _seed_for(map: int) -> int:
	for seed_value in 1000:
		if Course.round_plan(seed_value)[0] == map:
			return seed_value
	return 0


# --- Regeln und Physik -------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("chaos_minigolf")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and info.supports_teams, "solo und Team")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/chaos_minigolf.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.max_duration > Course.HOLE_COUNT * (Course.HOLE_TIME + Game.BREAK_TIME) + 5.0, "Zeitlimit zu knapp")
	_done.append("info")


func _test_physics() -> void:
	var h := Course.hole(0)
	var ox := Course.origin_x(0)
	# Ausrollen: Weg passt zur Formel, Tempo für eine Strecke umgekehrt
	var b := _ball(Vector2(ox, 2.0), Vector2(0.0, 6.0))
	_run(h, [b])
	var rolled := b.pos.y - 2.0
	_check(b.resting() and absf(rolled - Course.roll_distance(6.0)) < 0.15, "Ausrollen: %.2f statt %.2f m" % [rolled, Course.roll_distance(6.0)])
	_check(absf(Course.roll_distance(Course.speed_for_distance(7.0)) - 7.0) < 0.01, "Tempo für Strecke")
	# Bande: schräg gegen die linke Bande, prallt ab und bleibt auf der Bahn
	b = _ball(Vector2(ox - 2.0, 3.0), Vector2(-8.0, 1.0))
	var hit_x := 99.0
	for i in 40:
		Course.step(h, [b], i * DT, DT, true)
		hit_x = minf(hit_x, b.pos.x)
	_check(b.vel.x > 0.0, "Bande wirft nicht zurück")
	_check(hit_x >= ox - 4.0 + Course.RADIUS - 0.01, "Ball in der Bande: %.2f" % (hit_x - ox))
	_run(h, [b])
	_check(h["bounds"].has_point(b.pos), "Ball hat die Bahn verlassen")
	# Bälle stoßen sich weg: ein rollender Ball trifft einen liegenden
	var a := _ball(Vector2(ox, 2.0), Vector2(0.0, 7.0))
	var c := _ball(Vector2(ox, 5.0))
	for i in 40:
		Course.step(h, [a, c], i * DT, DT, true)
	_check(c.vel.y > 3.0 and a.vel.length() < 1.5, "Stoß überträgt das Tempo nicht (%s, %s)" % [a.vel, c.vel])
	_check(a.pos.distance_to(c.pos) >= Course.RADIUS * 2.0 - 0.01, "Bälle stecken ineinander")
	# Pfosten werfen zurück
	var post: Array = h["posts"][0]
	b = _ball(post[0] + Vector2(0.0, -2.0), Vector2(0.0, 6.0))
	_run(h, [b], 3.0)
	_check(b.pos.y < post[0].y and b.pos.distance_to(post[0]) > post[1], "Pfosten hält nicht auf")
	_done.append("physics")


func _test_rules() -> void:
	var h := Course.hole(0)
	var cup: Vector2 = h["cup"]
	# Langsam übers Loch: drin
	var b := _ball(cup + Vector2(0.0, -2.0), Vector2(0.0, 4.0))
	var events := _run(h, [b])
	_check(b.state == Course.State.HOLED and events.has("holed"), "langsamer Ball fällt nicht ins Loch")
	# Zu schnell: springt drüber
	b = _ball(cup + Vector2(0.0, -1.0), Vector2(0.0, Course.CUP_MAX_SPEED + 3.0))
	Course.step(h, [b], 0.0, DT, true)
	Course.step(h, [b], DT, DT, true)
	_check(b.state == Course.State.ROLL, "zu schneller Ball fällt ins Loch")
	# Lava: zurück zum Schlagort, ein Strafschlag
	var lava := Course.hole(2)
	var ox := Course.origin_x(2)
	b = _ball(Vector2(ox, 7.0), Vector2(0.0, 8.0))
	b.strokes = 2
	events = _run(lava, [b])
	_check(events.has("lava") and b.pos == Vector2(ox, 7.0) and b.strokes == 3, "Lava setzt nicht zurück (%s, %d)" % [b.pos, b.strokes])
	b.strokes = Course.MAX_STROKES
	b.vel = Vector2(0.0, 8.0)
	_run(lava, [b])
	_check(b.strokes == Course.MAX_STROKES, "Strafschlag über die Höchstzahl")
	# Über die Brücke kommt man ohne Lava
	b = _ball(Vector2(ox + 2.4, 8.0), Vector2(0.0, 12.0))
	events = _run(lava, [b])
	_check(not events.has("lava") and b.pos.y > 18.0, "Brücke trägt nicht (%s)" % b.pos)
	# Looping: mit Schwung herum und weiter, ohne zurück
	var loop := Course.hole(1)
	var lx := Course.origin_x(1)
	b = _ball(Vector2(lx, 12.0), Vector2(0.0, 11.0))
	events = _run(loop, [b], 15.0)
	_check(events.has("loop") and events.has("loop_out") and b.pos.y > 16.0, "Looping mit Schwung: %s %s" % [events, b.pos])
	b = _ball(Vector2(lx, 13.5), Vector2(0.0, 4.5))
	events = _run(loop, [b], 15.0)
	_check(events.has("loop") and b.pos.y < 14.5 and b.state == Course.State.ROLL, "Looping ohne Schwung rollt nicht zurück: %s" % b.pos)
	# Im Looping zählt der Ball nicht als Hindernis und liegt nicht
	b = _ball(Vector2(lx, 14.3), Vector2(0.0, 10.0))
	Course.step(loop, [b], 0.0, DT, true)
	Course.step(loop, [b], DT, DT, true)
	_check(b.state == Course.State.LOOP and not b.resting(), "Looping-Zustand")
	_check(Course.loop_angle(b) > 0.0 and Course.loop_angle(b) < TAU, "Winkel im Looping")
	_done.append("rules")


func _test_obstacles() -> void:
	var h := Course.hole(0)
	var mill: Dictionary = h["mill"]
	# Zu einer Zeit mit Flügel unten prallt ein Ball ab, bei offenem Durchgang kommt er durch
	var closed := 0.0
	var open := PI / 4.0 / Course.MILL_SPEED
	_check(Course.mill_blocked(closed) and not Course.mill_blocked(open), "Windmühle: offen/zu")
	var blocked_frac := 0.0
	for k in 1000:
		if Course.mill_blocked(k * 0.01):
			blocked_frac += 0.001
	_check(blocked_frac > 0.2 and blocked_frac < 0.55, "Windmühle zu oft zu: %.2f" % blocked_frac)
	var b := _ball(Vector2(mill["x"], mill["z"] - 0.4), Vector2(0.0, 5.0))
	for i in 10:
		Course.step(h, [b], closed, DT, true) # Zeit steht: Flügel bleibt unten
	_check(b.pos.y < mill["z"] and b.vel.y < 0.0, "Flügel hält den Ball nicht auf")
	b = _ball(Vector2(mill["x"], mill["z"] - 0.4), Vector2(0.0, 5.0))
	for i in 30:
		Course.step(h, [b], open, DT, true)
	_check(b.pos.y > mill["z"] + 1.0, "Durchgang offen, Ball kommt nicht durch")
	# Drehbalken: schiebt einen liegenden Ball an
	var lava := Course.hole(2)
	var sw: Dictionary = lava["sweeper"]
	var t := 0.0 # Balken liegt zur Zeit 0 waagerecht (in x)
	var resting := _ball(sw["c"] + Vector2(1.6, 0.3))
	for i in 30:
		t += DT
		Course.step(lava, [resting], t, DT, true)
	_check(resting.vel.length() > 0.3 or resting.pos.distance_to(sw["c"] + Vector2(1.6, 0.3)) > 0.2, "Drehbalken schiebt nicht")
	_done.append("obstacles")


func _test_tees() -> void:
	for index in Course.HOLE_COUNT:
		var h := Course.hole(index)
		for count in range(2, 13):
			var spots := Course.tee_spots(index, count)
			_check(spots.size() == count, "Abschlag: Anzahl")
			for i in spots.size():
				var inner: Rect2 = h["bounds"].grow(-0.6)
				_check(inner.has_point(spots[i]), "Bahn %d, %d Spieler: Abschlag %d außerhalb" % [index, count, i])
				for j in i:
					_check(spots[i].distance_to(spots[j]) >= 1.2, "Bahn %d: Abschläge %d und %d zu nah" % [index, i, j])
				# Die Figur daneben steht auch noch auf der Bahn
				_check(h["bounds"].has_point(spots[i] + Vector2(-Game.STANCE, 0.0)), "Bahn %d: Figur %d neben der Bahn" % [index, i])
	_done.append("tees")


func _test_charge() -> void:
	var lo := 1.0
	var hi := 0.0
	for k in 300:
		var p := Game.charge_power(k * 0.01)
		lo = minf(lo, p)
		hi = maxf(hi, p)
	_check(lo <= 0.06 and hi >= 0.99 and Game.charge_power(Game.CHARGE_PERIOD * 0.5) > 0.98, "Kraftanzeige: %.2f bis %.2f" % [lo, hi])
	_check(Game.charge_power(Game.CHARGE_PERIOD * 0.25) < Game.charge_power(Game.CHARGE_PERIOD * 0.45), "Kraft steigt erst")
	_done.append("charge")


# --- Karten ------------------------------------------------------------------------------

func _test_maps() -> void:
	var seen := {}
	for seed_value in 200:
		var plan := Course.round_plan(seed_value)
		var map: int = plan[0]
		var numbers: Array = plan[1]
		seen[map] = seen.get(map, 0) + 1
		_check(numbers.size() == Course.HOLE_COUNT, "Saat %d: %d Bahnen" % [seed_value, numbers.size()])
		_check(Course.round_plan(seed_value) == plan, "Saat %d: Plan nicht fest" % seed_value)
		if map != Course.Map.MEADOW:
			var name: String = Course.MAP_NAMES[map]
			var roof := numbers.filter(func(n: int) -> bool: return n < Course.ROOF_HOLES).size()
			_check(roof >= 1 and roof <= 2, "%s: %d Bahnen draußen %s" % [name, roof, numbers])
			var sorted := numbers.duplicate()
			sorted.sort()
			_check(sorted == numbers, "%s: erst draußen, dann drinnen %s" % [name, numbers])
			for k in numbers.size():
				_check(numbers.find(numbers[k]) == k, "%s: Bahn doppelt %s" % [name, numbers])
		else:
			_check(numbers == [0, 1, 2], "Wiese: Bahnen %s" % [numbers])
	for map in Course.MAP_IDS.size():
		_check(seen.get(map, 0) > 40, "Karten ungleich verteilt: %s" % seen)
	_check(Course.round_plan(_seed_for(Course.Map.MEADOW), "schloss")[0] == Course.Map.CASTLE, "--map schloss wirkt nicht")
	_check(Course.round_plan(_seed_for(Course.Map.MEADOW), "reichstag")[0] == Course.Map.REICHSTAG, "--map reichstag wirkt nicht")
	_check(Course.round_plan(_seed_for(Course.Map.REICHSTAG), "wiese")[0] == Course.Map.MEADOW, "--map wiese wirkt nicht")
	_check(Course.HOLE_NAMES[Course.Map.REICHSTAG].size() == 6, "Reichstag: sechs Bahnen")
	_check(Course.HOLE_NAMES[Course.Map.CASTLE].size() == 6, "Schloss: sechs Bahnen")
	_check(Course.HOLE_NAMES.size() == Course.MAP_IDS.size() and Course.MAP_NAMES.size() == Course.MAP_IDS.size(), "Kartenlisten ungleich lang")
	_done.append("maps")


## Alle sechs Bahnen einer Karte (Reichstag, Schloss): Abschläge, Böden, Lava/Lichtschacht, und Bots
## lochen ein, ohne dass ein Ball die Bahn verlässt (ohne und mit Zielfehler).
func _test_map_holes(map: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2489 + map
	var map_name: String = Course.MAP_NAMES[map]
	for number in Course.HOLE_NAMES[map].size():
		Course.use_plan(map, [number, number, number])
		var h := Course.hole(0)
		var name := Course.hole_name(0)
		var bounds: Rect2 = h["bounds"]
		_check(h["inside"] == (number >= Course.ROOF_HOLES), "%s: drinnen/draußen" % name)
		_check(bounds.has_point(h["cup"]), "%s: Loch außerhalb" % name)
		# Keine Bahn liegt auf einer anderen
		for other in number:
			_check(not Course.map_hole(map, other)["bounds"].grow(6.0).intersects(bounds), "%s überlappt Bahn %d" % [name, other])
		# Jeder Punkt der Bahn hat Boden oder ist Schacht
		var gaps := 0
		for gx in range(1, int(bounds.size.x * 4.0)):
			for gz in range(1, int(bounds.size.y * 4.0)):
				var p := bounds.position + Vector2(gx, gz) * 0.25
				var covered: bool = h["floors"].any(func(r: Rect2) -> bool: return r.has_point(p)) \
						or h["lava"].any(func(r: Rect2) -> bool: return r.has_point(p))
				if not covered:
					gaps += 1
		_check(gaps == 0, "%s: %d Stellen ohne Boden" % [name, gaps])
		for count in [2, 12]:
			for spot in Course.tee_spots(0, count):
				_check(bounds.grow(-0.6).has_point(spot), "%s: Abschlag außerhalb" % name)
				_check(not h["lava"].any(func(r: Rect2) -> bool: return r.grow(0.5).has_point(spot)), "%s: Abschlag am Schacht" % name)
		# Lichtschacht/Lava: zurück zum Schlagort, ein Strafschlag (Lava hinter Banden ist nur Kulisse)
		for r: Rect2 in h["lava"]:
			var b := _ball(r.get_center() - Vector2(0.0, r.size.y * 0.5 + 0.5), Vector2(0.0, 5.0))
			var start := b.pos
			if _walled(h, start, r.get_center()):
				continue
			var events := _run(h, [b])
			_check(events.has("lava") and b.pos == start and b.strokes == 1, "%s: Schacht bei %s setzt nicht zurück" % [name, r])
		# Bots spielen: genau gezielt alle drin, mit Zielfehler fast alle; nie raus aus der Bahn
		for err: float in [0.0, 1.0]:
			var holed := 0
			var strokes := 0
			var escaped := 0
			var trials := 4 if err > 0.0 else 1
			for trial in trials:
				var balls: Array = []
				for spot in Course.tee_spots(0, 4):
					balls.append(_ball(spot))
				var t := 0.0
				var frame := 0
				while t < Course.HOLE_TIME:
					t += DT
					frame += 1
					if frame % 30 == 0:
						for b: Course.Ball in balls:
							if b.resting() and b.strokes < Course.MAX_STROKES:
								var shot := Course.bot_shot(h, b.pos)
								if not Course.doors_ready(h, b.pos, shot, t):
									continue
								b.spot = b.pos
								b.vel = Course.shot_velocity(shot[0] + rng.randf_range(-0.05, 0.05) * err,
										shot[1] * (1.0 + rng.randf_range(-0.06, 0.06) * err))
								b.strokes += 1
					Course.step(h, balls, t, DT, true)
					for b: Course.Ball in balls:
						if b.state == Course.State.ROLL and not bounds.grow(0.01).has_point(b.pos):
							escaped += 1
							b.state = Course.State.GONE
				for b: Course.Ball in balls:
					if b.state == Course.State.HOLED:
						holed += 1
						strokes += b.strokes
			_check(escaped == 0, "%s: %d Bälle haben die Bahn verlassen" % [name, escaped])
			var needed := 4 * trials if err == 0.0 else 4 * trials * 3 / 4
			_check(holed >= needed, "%s (Fehler %.0f): nur %d von %d eingelocht" % [name, err, holed, 4 * trials])
			print("  %s %s, Zielfehler %.0f: %d/%d drin, im Schnitt %.1f Schläge" % [map_name, name, err, holed, 4 * trials,
					float(strokes) / maxi(holed, 1)])
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("holes_%s" % Course.MAP_IDS[map])


## Liegt zwischen a und b eine Bande?
func _walled(h: Dictionary, a: Vector2, b: Vector2) -> bool:
	for w: Array in h["walls"]:
		if Geometry2D.segment_intersects_segment(a, b, w[0], w[1]) != null:
			return true
	return false


## Feuerbalken und Stampfblöcke im Schloss.
func _test_castle_obstacles() -> void:
	# Stampfblock: oben frei, unten Hindernis, schlägt er auf einen Ball, rutscht der nach vorn/hinten raus
	Course.use_plan(Course.Map.CASTLE, [4, 4, 4])
	var h := Course.hole(0)
	var st: Dictionary = h["stompers"][0]
	var r: Rect2 = st["rect"]
	var up_t := -1.0
	var down_t := -1.0
	var down_frac := 0.0
	for k in 300:
		var t := k * 0.01
		var y := Course.stomper_height(st, t)
		_check(y >= 0.0 and y <= Course.STOMP_UP, "Stampfblock: Höhe %.2f" % y)
		if y >= Course.STOMP_UP and up_t < 0.0:
			up_t = t
		if y < Course.STOMP_HIT:
			down_frac += 1.0 / 300.0
			if down_t < 0.0:
				down_t = t
	_check(up_t >= 0.0 and down_t >= 0.0 and down_frac > 0.2 and down_frac < 0.5, "Stampfblock: Takt (unten %.2f)" % down_frac)
	var b := _ball(Vector2(r.get_center().x, r.position.y - 0.6), Vector2(0.0, 4.0))
	for i in 20:
		Course.step(h, [b], down_t, DT, true) # Zeit steht: Block bleibt unten
	_check(b.pos.y < r.position.y and b.vel.y <= 0.0, "Stampfblock unten hält den Ball nicht auf")
	b = _ball(Vector2(r.get_center().x, r.position.y - 0.6), Vector2(0.0, 5.0))
	for i in 60:
		Course.step(h, [b], up_t, DT, true)
	_check(b.pos.y > r.end.y, "Stampfblock oben: Ball kommt nicht drunter durch")
	for z: float in [r.position.y + 0.3, r.end.y - 0.3]:
		b = _ball(Vector2(r.get_center().x + 0.4, z))
		Course.step(h, [b], down_t, DT, true)
		var out := b.pos.y < r.position.y or b.pos.y > r.end.y
		var front := b.pos.y > r.end.y
		_check(out and front == (z > r.get_center().y), "Stampfblock: Ball bei z %.1f nicht zur näheren Seite raus (%s)" % [z, b.pos])
	# Feuerbalken: schiebt einen liegenden Ball an
	Course.use_plan(Course.Map.CASTLE, [3, 3, 3])
	h = Course.hole(0)
	var f: Dictionary = h["firebars"][0]
	var resting := _ball(Course.firebar_tip(f, 0.4) - (Course.firebar_tip(f, 0.4) - f["c"]) * 0.2)
	var start := resting.pos
	var t := 0.0
	for i in 60:
		t += DT
		Course.step(h, [resting], t, DT, true)
	_check(resting.pos.distance_to(start) > 0.2, "Feuerbalken schiebt nicht")
	# Dauerlauf ohne Schläge: liegende Bälle überall auf den Bahnen mit Feuerbalken und Stampfblöcken.
	# Keiner verlässt die Bahn, keiner steckt unter einem Block, der unten ist.
	var rng := RandomNumberGenerator.new()
	rng.seed = 2493
	for number in [3, 4, 5]:
		Course.use_plan(Course.Map.CASTLE, [number, number, number])
		h = Course.hole(0)
		var bounds: Rect2 = h["bounds"]
		var balls: Array = []
		while balls.size() < 24:
			var p := Vector2(rng.randf_range(bounds.position.x + 0.3, bounds.end.x - 0.3), rng.randf_range(5.0, bounds.end.y - 0.3))
			if h["lava"].any(func(q: Rect2) -> bool: return q.grow(0.2).has_point(p)) or _walled(h, p, Vector2(h["x0"], 1.0)):
				continue
			balls.append(_ball(p))
		var bad := 0
		t = 0.0
		while t < 30.0:
			t += DT
			Course.step(h, balls, t, DT, true)
			for ball: Course.Ball in balls:
				if ball.state != Course.State.ROLL:
					continue
				if not bounds.grow(0.01).has_point(ball.pos):
					bad += 1
					ball.state = Course.State.GONE
				for s: Dictionary in h["stompers"]:
					if Course.stomper_height(s, t) < Course.STOMP_HIT and s["rect"].grow(-0.02).has_point(ball.pos):
						bad += 1
				if ball.vel.length() > Course.MAX_SPEED:
					bad += 1
		_check(bad == 0, "%s: %d Mal Ball eingeklemmt, zu schnell oder aus der Bahn" % [Course.hole_name(0), bad])
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("castle_obstacles")


# --- Reichstag ---------------------------------------------------------------------------

func _use_reichstag(number: int) -> Dictionary:
	Course.use_plan(Course.Map.REICHSTAG, [number, number, number])
	return Course.hole(0)


## Freie Stelle auf der Bahn (nicht in einem Hindernis, keiner Öffnung, innerhalb des Umrisses)?
func _playable(h: Dictionary, p: Vector2) -> bool:
	for outline: PackedVector2Array in h["deck"]:
		if not Geometry2D.is_point_in_polygon(p, outline):
			return false
	for outline: PackedVector2Array in h["rows"] + h["panels"]:
		if Geometry2D.is_point_in_polygon(p, outline):
			return false
	for w: Array in h["walls"]:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, w[0], w[1])) < Course.RADIUS:
			return false
	return h["bounds"].has_point(p) and not h["lava"].any(func(r: Rect2) -> bool: return r.grow(0.1).has_point(p)) \
			and not h["blocks"].any(func(k: Array) -> bool: return k[0].has_point(p)) \
			and not h["posts"].any(func(q: Array) -> bool: return p.distance_to(q[0]) < q[1] + Course.RADIUS)


## Spielt einen Ball von start. path leer = freie Wahl des Bots, sonst nur dieser Weg, Punkt für Punkt.
func _play_ball(h: Dictionary, start: Vector2, path: Array, t0: float) -> Course.Ball:
	var b := _ball(start)
	var t := t0
	var next := 0
	var goals: Array = path.map(func(w: Array) -> Vector2: return w[0])
	goals.append(h["cup"])
	while t < t0 + Course.HOLE_TIME and b.state != Course.State.HOLED:
		t += DT
		for k in range(next, path.size()):
			if b.pos.distance_to(goals[k]) < 1.1:
				next = k + 1
		if b.resting() and b.strokes < Course.MAX_STROKES and int(t * 60.0) % 30 == 0:
			var shot: Array = Course.bot_shot(h, b.pos)
			if not path.is_empty():
				# nächster Punkt des Wegs, höchstens einer wird übersprungen
				var goal: Vector2 = goals[next]
				if next + 1 < goals.size() and Course.clear_line(h, b.pos, goals[next + 1]):
					goal = goals[next + 1]
				var speed := Course.speed_for_distance(b.pos.distance_to(goal) + 0.35)
				speed = sqrt(maxf(0.0, speed * speed + 2.0 * Course._climb(h, b.pos, goal)))
				shot = [Course.yaw_towards(goal - b.pos), speed / Course.MAX_SPEED]
			if Course.doors_ready(h, b.pos, shot, t):
				b.spot = b.pos
				b.vel = Course.shot_velocity(shot[0], shot[1])
				b.strokes += 1
		Course.step(h, [b], t, DT, true)
	return b


func _test_reichstag_routes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2898
	for number in Course.HOLE_NAMES[Course.Map.REICHSTAG].size():
		var h := _use_reichstag(number)
		var name := Course.hole_name(0)
		_check(h["paths"].size() >= 3, "%s: nur %d Wege" % [name, h["paths"].size()])
		var means: Array[String] = []
		for k in h["paths"].size():
			var strokes := 0
			for spot in Course.tee_spots(0, 4):
				var b := _play_ball(h, spot, h["paths"][k], rng.randf() * 7.0)
				_check(b.state == Course.State.HOLED, "%s, Weg %d: von %s nicht im Loch (liegt bei %s)" % [name, k + 1, spot, b.pos])
				strokes += b.strokes
			means.append("%.1f" % (strokes / 4.0))
		# Bots kommen von jeder Stelle ins Loch, es gibt keine Ecke ohne Ausweg
		var bounds: Rect2 = h["bounds"]
		var spots := 0
		var lost: Array[Vector2] = []
		var gz := 0.6
		while gz < bounds.size.y - 0.2:
			var gx := 0.4 + fposmod(gz, 1.0)
			while gx < bounds.size.x - 0.2:
				var p := bounds.position + Vector2(gx, gz)
				if _playable(h, p):
					spots += 1
					if _play_ball(h, p, [], rng.randf() * 7.0).state != Course.State.HOLED:
						lost.append(p - Vector2(h["x0"], 0.0))
				gx += 2.1
			gz += 1.9
		_check(spots > 40, "%s: nur %d Stellen geprüft" % [name, spots])
		_check(lost.is_empty(), "%s: von hier kommt der Bot nicht ins Loch: %s" % [name, lost])
		# Harte Schläge in alle Richtungen: nie aus der Bahn oder in ein Hindernis, und jeder Ball kommt zur Ruhe
		var bad: Array[Vector2] = []
		for shot in 60:
			var p := Vector2.ZERO
			while not _playable(h, p):
				p = bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
			var b := _ball(p, Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.0, Course.MAX_SPEED))
			var t := rng.randf() * 7.0
			var end := t + 20.0
			var still := 0
			while t < end and still < 60 and b.state != Course.State.HOLED:
				t += DT
				Course.step(h, [b], t, DT, true)
				still = still + 1 if b.resting() else 0
				if b.state == Course.State.ROLL and not _on_lane(h, b.pos):
					still = -9999
					break
			if b.state != Course.State.HOLED and still < 60 and h["rovers"].is_empty() and h["sweeper"].is_empty() or still < -100:
				bad.append(p - Vector2(h["x0"], 0.0))
		_check(bad.is_empty(), "%s: Zufallsschläge entwischt, eingeklemmt oder ohne Ruhe ab %s" % [name, bad])
		print("  Reichstag %s: Schläge je Weg %s, %d Startstellen gelöst" % [name, ", ".join(means), spots - lost.size()])
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("reichstag_routes")


## Liegt der Ballmittelpunkt auf der Bahn und in keinem Hindernis?
func _on_lane(h: Dictionary, p: Vector2) -> bool:
	for outline: PackedVector2Array in h["deck"]:
		if not Geometry2D.is_point_in_polygon(p, outline):
			return false
	for outline: PackedVector2Array in h["rows"] + h["panels"]:
		if Geometry2D.is_point_in_polygon(p, outline):
			return false
	return h["bounds"].has_point(p) and not h["blocks"].any(func(k: Array) -> bool: return k[0].has_point(p))


func _test_reichstag_parts() -> void:
	# Freitreppe: zu schwach rollt zurück, mit Schwung geht es hinauf, liegen bleibt auf ihr nichts
	var h := _use_reichstag(0)
	var stairs: Rect2 = h["ramps"][0]["rect"]
	var x := stairs.get_center().x
	var b := _ball(Vector2(x, stairs.position.y - 1.0), Vector2(0.0, 5.0))
	_run(h, [b])
	_check(b.pos.y < stairs.position.y, "Treppe: zu schwacher Ball rollt nicht zurück (%s)" % b.pos)
	b = _ball(Vector2(x, stairs.position.y - 1.0), Vector2(0.0, 9.5))
	_run(h, [b])
	_check(b.pos.y > stairs.end.y, "Treppe: mit Schwung nicht oben (%s)" % b.pos)
	b = _ball(stairs.get_center())
	for i in 300:
		Course.step(h, [b], i * DT, DT, true)
	_check(b.pos.y < stairs.position.y and b.resting(), "Treppe: liegender Ball bleibt hängen (%s)" % b.pos)
	# Rollsteig: trägt einen liegenden Ball von unten bis hinter sein Ende
	h = _use_reichstag(2)
	var belt: Dictionary = h["ramps"][0]
	b = _ball(Course._polar(belt["c"], 6.9, float(belt["a0"]) + 0.5))
	Course.step(h, [b], 0.0, DT, true)
	_check(not b.resting(), "Rollsteig: man darf mitten auf ihm schlagen")
	b = _ball(Course._polar(belt["c"], 6.9, float(belt["a0"]) + 0.05))
	for i in 600:
		Course.step(h, [b], i * DT, DT, true)
	var d: Vector2 = b.pos - belt["c"]
	_check(atan2(d.x, d.y) > float(belt["a1"]) and b.resting(), "Rollsteig trägt den Ball nicht (%s)" % d)
	# Türen: im Takt offen und zu, zu heißt Bande; nie sind alle drei länger als 1 s zu
	h = _use_reichstag(4)
	var all_closed := 0.0
	var longest := 0.0
	for k in 1000:
		if h["doors"].all(func(door: Dictionary) -> bool: return Course.door_closed(door, k * 0.01)):
			all_closed += 0.01
			longest = maxf(longest, all_closed)
		else:
			all_closed = 0.0
	_check(longest < 1.0, "Türen: %.2f s lang alle zu" % longest)
	for door: Dictionary in h["doors"]:
		var open_t := -1.0
		var closed_t := -1.0
		var open_part := 0.0
		for k in 500:
			var t := k * 0.01
			if Course.door_closed(door, t):
				closed_t = t
				_check(Course.door_gap(door, t) < 0.01, "Tür zählt als zu, sieht aber offen aus")
			else:
				open_part += 1.0 / 500.0
				if Course.door_gap(door, t) > 0.99:
					open_t = t
		_check(absf(open_part - float(door["open"])) < 0.02 and open_t >= 0.0 and closed_t >= 0.0, "Tür: Takt %.2f" % open_part)
		var middle: Vector2 = (door["a"] + door["b"]) * 0.5
		b = _ball(middle - Vector2(0.0, 1.0), Vector2(0.0, 6.0))
		for i in 30:
			Course.step(h, [b], closed_t, DT, true)
		_check(b.pos.y < middle.y, "Tür zu: Ball ist durch")
		b = _ball(middle - Vector2(0.0, 1.0), Vector2(0.0, 6.0))
		for i in 30:
			Course.step(h, [b], open_t, DT, true)
		_check(b.pos.y > middle.y + 0.5, "Tür offen: Ball kommt nicht durch")
	# Rohrpost: saugt auch schnelle Bälle ein, wirft sie am anderen Ende aus, kein Strafschlag
	h = _use_reichstag(3)
	for tube: Dictionary in h["tubes"]:
		b = _ball(tube["in"] - Vector2(0.0, 1.0), Vector2(0.0, 13.0))
		var events := _run(h, [b])
		if events == ["tube"]: # _run endet, sobald der Ball nicht mehr rollt
			for i in 200:
				events.append_array(Course.step(h, [b], i * DT, DT, true).map(func(e: Array) -> String: return e[0]))
		_check(events.slice(0, 2) == ["tube", "tube_out"] and b.strokes == 0, "Rohrpost: %s" % [events])
		_check(b.pos.distance_to(tube["out"]) < 5.0 and b.pos.y > tube["in"].y + 3.0, "Rohrpost: Ball landet bei %s" % b.pos)
		var start := Course.tube_point(tube, 0.0)
		var end := Course.tube_point(tube, 1.0)
		_check(Vector2(start.x, start.z) == tube["in"] and Vector2(end.x, end.z) == tube["out"], "Rohrpost: Weg endet falsch")
	# Wagen: schiebt einen liegenden Ball beiseite, klemmt ihn nicht ein
	for number: int in [1, 3]:
		h = _use_reichstag(number)
		var rv: Dictionary = h["rovers"][0]
		b = _ball(rv["a"].lerp(rv["b"], 0.5) + Vector2(0.0, 0.1))
		var from := b.pos
		for i in 900:
			Course.step(h, [b], 1.0 + i * DT, DT, true)
			_check(b.state != Course.State.ROLL or b.pos.distance_to(Course.rover_pos(rv, 1.0 + i * DT)) > float(rv["r"]), "Wagen fährt über den Ball")
		_check(b.pos.distance_to(from) > 0.2, "Wagen schiebt nicht")
	# Banden-Vorauswahl (viele Banden): genau dieselbe Bahn wie mit allen Banden
	h = _use_reichstag(5)
	_check(h["walls"].size() > Course.MANY_WALLS, "Plenarsaal: zu wenige Banden für die Vorauswahl")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for n in 40:
		b = _ball(Vector2(h["x0"] + rng.randf_range(-7.0, 7.0), rng.randf_range(1.0, 6.0)), Vector2.from_angle(rng.randf() * TAU) * 14.0)
		for i in 60:
			var near := Course._near_walls(h, b, DT)
			for w: Array in h["walls"]:
				if not near.has(w):
					_check(b.pos.distance_to(Geometry2D.get_closest_point_to_segment(b.pos, w[0], w[1])) > Course.RADIUS + 14.0 * DT, "Vorauswahl lässt eine nahe Bande weg")
			Course.step(h, [b], i * DT, DT, true)
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("reichstag_parts")


## Rohrpost am Client: Ereignis startet die Fahrt, alte Zustände unterbrechen sie nicht, danach gilt der Server.
func _test_reichstag_tube_client() -> void:
	var before := GameManager.round_seed
	while Course.round_plan(GameManager.round_seed)[0] != Course.Map.REICHSTAG or not Course.round_plan(GameManager.round_seed)[1].has(3):
		GameManager.round_seed += 1
	var game := _start(2)
	await _frames(2)
	for i in Course.HOLE_COUNT:
		if Course.hole_number(i) == 3:
			game._begin_hole(i)
	await _frames(2)
	var h := Course.hole(game._hole)
	var tube: Dictionary = h["tubes"][1]
	game._rpc_tube(0, 1)
	game._rpc_tube(0, 7) # gibt es nicht
	var b: Course.Ball = game._balls[0]
	_check(b.state == Course.State.TUBE and b.tube == 1 and not b.resting() and not game._can_shoot(1), "Rohrpost am Client: Zustand %d" % b.state)
	_check(game._playing(0) and not game._hole_done(), "Rohrpost: Ball zählt nicht als unterwegs")
	var data := PackedFloat32Array([game._hole, 1.0, 40.0, tube["out"].x, tube["out"].y, 0.0, 3.0, h["x0"], 2.0, 0.0, 0.0])
	game._rpc_snapshot(data, PackedByteArray([Course.State.ROLL, 0, 0, 0]))
	_check(b.state == Course.State.TUBE, "alter Zustand holt den Ball aus dem Rohr")
	var highest := 0.0
	while b.loop_time < Course.tube_duration(tube) - 0.05:
		Course.step(h, game._balls, 0.0, DT, false)
		highest = maxf(highest, game._ball_position(0).y)
	_check(absf(highest - float(tube["high"])) < 0.01, "Rohrpost: Ball fährt nicht durchs Rohr (%.2f)" % highest)
	game._rpc_snapshot(data, PackedByteArray([Course.State.ROLL, 0, 0, 0]))
	_check(b.state == Course.State.ROLL and b.pos == tube["out"], "Rohrpost: Ball kommt am Client nicht heraus")
	_check(game._look._reichstag.stage(game._hole).visible, "Bühne der gespielten Bahn ist nicht zu sehen")
	for i in Course.HOLE_COUNT:
		_check(game._look._reichstag.stage(i).visible == (i == game._hole), "Bühne %d falsch ein- oder ausgeblendet" % i)
	await _stop(game)
	GameManager.round_seed = before
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("reichstag_tube_client")


# --- Partie ------------------------------------------------------------------------------

func _test_shots() -> void:
	var game := _start(3)
	await _frames(2)
	_check(game.server_shot(1, PI, 0.5), "erster Schlag zählt nicht")
	_check(game._balls[0].strokes == 1 and game._balls[0].vel.y > 0.0, "Schlag geht nicht Richtung Loch")
	_check(not game.server_shot(1, PI, 0.5), "Schlag, während der Ball rollt")
	_check(not game.server_shot(99, PI, 0.5), "Schlag von Fremden")
	_check(not game.server_shot(2, NAN, 0.5), "Schlag mit NaN")
	_check(game.server_shot(2, PI, 5.0) and game._balls[1].vel.length() <= Course.MAX_SPEED + 0.01, "Kraft nicht begrenzt")
	# Höchstzahl: danach kein Schlag mehr
	var b: Course.Ball = game._balls[2]
	b.strokes = Course.MAX_STROKES
	_check(not game.server_shot(3, PI, 0.5), "Schlag über die Höchstzahl")
	_check(game._hole_score(2) == Course.MISS_SCORE, "nicht eingelocht: Strafwert")
	await _stop(game)
	_done.append("shots")


func _test_snapshot() -> void:
	var game := _start(2)
	await _frames(2)
	var data := PackedFloat32Array([0, 3.0, 40.0])
	data.append_array([Course.origin_x(0) + 0.5, 6.0, 0.0, 2.0, Course.origin_x(0) - 0.5, 4.0, 0.0, 0.0])
	game._balls[0].strokes = 2
	game._rpc_snapshot(data, PackedByteArray([0, 1, 0, 0]))
	_check(game._balls[0].pos.y < 5.0, "alter Zustand überschreibt einen neueren Schlag")
	_check(game._balls[1].pos == Vector2(Course.origin_x(0) - 0.5, 4.0) and is_equal_approx(game._clock, 3.0), "Zustand nicht übernommen")
	var wrong_hole := data.duplicate()
	wrong_hole[0] = 1.0
	wrong_hole[8] = 9.0
	game._rpc_snapshot(wrong_hole, PackedByteArray([0, 2, 0, 0]))
	_check(game._balls[1].pos.y == 4.0, "Zustand einer anderen Bahn übernommen")
	game._rpc_snapshot(PackedFloat32Array([0, 1.0]), PackedByteArray([0]))
	_check(game._balls[1].pos.y == 4.0, "kaputter Zustand übernommen")
	await _stop(game)
	_done.append("snapshot")


func _test_full_game(count: int) -> void:
	var game := _start(count)
	await _frames(2)
	_check(game.find_children("*", "Character", true, false).size() == count, "%d Spieler: Figuren fehlen" % count)
	await _play_out(game, 260.0)
	_check(_finished_count == 1, "%d Spieler: Partie endet nicht (Bahn %d)" % [count, game._hole + 1])
	var placed: Array = []
	for place: Array in _ranking:
		placed.append_array(place)
	placed.sort()
	_check(placed == game.players, "%d Spieler: Rangliste unvollständig %s" % [count, _ranking])
	var holed := 0
	for id in game.players:
		_check(game._scores[id].size() == Course.HOLE_COUNT, "%d Spieler: Spieler %d hat %d Bahnen" % [count, id, game._scores[id].size()])
		for s: int in game._scores[id]:
			if s <= Course.MAX_STROKES:
				holed += 1
	_check(holed >= count * Course.HOLE_COUNT / 2, "%d Spieler: Bots lochen kaum ein (%d)" % [count, holed])
	# Rangliste nach Schlägen (weniger ist besser)
	if not _ranking.is_empty():
		var best: int = Game._sum(game._scores[_ranking[0][0]])
		for id in game.players:
			_check(Game._sum(game._scores[id]) >= best, "Rangliste falsch: %s" % game.result_line())
	print("  %d Spieler: %s" % [count, game.result_line()])
	await _stop(game)
	_done.append("full_%d" % count)


func _test_teams() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	await _frames(2)
	_check(game.is_team_mode(), "Team-Modus")
	await _play_out(game, 260.0)
	_check(_finished_count == 1 and _ranking.size() >= 1, "Team-Partie endet nicht")
	if _ranking.size() == 2:
		var first: Array = _ranking[0]
		_check(first.size() == 2 and (first.has(1) and first.has(2) or first.has(3) and first.has(4)), "Teams nicht zusammen platziert: %s" % [_ranking])
	await _stop(game)
	_done.append("teams")


func _test_leaving() -> void:
	var game := _start(3)
	await _frames(2)
	game.on_player_left(2)
	_check(game._balls[1].state == Course.State.GONE and not game._characters[1].visible, "Gegangener bleibt auf der Bahn")
	await _play_out(game, 260.0)
	_check(_finished_count == 1, "Partie endet nach Verlassen nicht")
	await _stop(game)
	game = _start(2)
	await _frames(2)
	game.on_player_left(1)
	game.on_player_left(2)
	_check(_finished_count == 1, "alle weg: Partie endet nicht")
	await _stop(game)
	_done.append("leaving")


func _test_timeout() -> void:
	var game := _start(3)
	await _frames(2)
	game.server_shot(1, PI, 0.4)
	game.force_finish()
	game.force_finish()
	_check(_finished_count == 1, "Zeitablauf: %d mal beendet" % _finished_count)
	var placed := 0
	for place: Array in _ranking:
		placed += place.size()
	_check(placed == 3, "Zeitablauf: Rangliste unvollständig")
	await _stop(game)
	_done.append("timeout")


func _test_map_game(map: int, count: int) -> void:
	var map_name: String = Course.MAP_NAMES[map]
	var before := GameManager.round_seed
	GameManager.round_seed = _seed_for(map) + (1 if count > 4 else 0)
	while Course.round_plan(GameManager.round_seed)[0] != map:
		GameManager.round_seed += 1
	var game := _start(count)
	await _frames(2)
	_check(Course.current_map() == map, "%s-Partie spielt auf Karte %d" % [map_name, Course.current_map()])
	var look: Variant = game._look._reichstag if map == Course.Map.REICHSTAG else game._look._castle
	_check(look != null, "%s-Aussehen nicht gebaut" % map_name)
	await _play_out(game, 260.0)
	_check(_finished_count == 1, "%s, %d Spieler: Partie endet nicht (Bahn %d)" % [map_name, count, game._hole + 1])
	var holed := 0
	for id in game.players:
		_check(game._scores[id].size() == Course.HOLE_COUNT, "%s: Spieler %d hat %d Bahnen" % [map_name, id, game._scores[id].size()])
		for v: int in game._scores[id]:
			if v <= Course.MAX_STROKES:
				holed += 1
	_check(holed >= count * Course.HOLE_COUNT / 2, "%s, %d Spieler: Bots lochen kaum ein (%d)" % [map_name, count, holed])
	print("  %s %s, %d Spieler: %s" % [map_name, [Course.hole_name(0), Course.hole_name(1), Course.hole_name(2)], count, game.result_line()])
	await _stop(game)
	GameManager.round_seed = before
	Course.use_plan(Course.Map.MEADOW, [0, 1, 2])
	_done.append("%s_%d" % [Course.MAP_IDS[map], count])
