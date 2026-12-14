extends Node
## Test des Minispiels „Chaos-Minigolf“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/chaos_minigolf_test.tscn
## Endet mit 0 (alles gut) oder 1. Über das echte Netz: tools/chaos_minigolf_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Ballphysik (Banden, Pfosten, Bälle stoßen sich, Ausrollen), Loch, Lava,
## Looping (mit und ohne Schwung), Windmühle, Drehbalken, Abschlagplätze für 2 bis 12, Kraftanzeige,
## Schläge am Server (nur liegend, höchstens 7), Zustände vom Server (alte werden verworfen),
## ganze Partien mit 2 und 12 Spielern (Bot-Schläge) bis zur Rangliste, Teams, Verlassen, Zeitablauf.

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
	await _frames(2)
	_test_info()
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
	_check(_done.size() == 13, "nicht bis zum Ende gekommen: %s" % [_done])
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
					game.server_shot(id, shot[0], shot[1])
		game._physics_process(DT)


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
