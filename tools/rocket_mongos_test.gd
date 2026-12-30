extends Node
## Test von Rocket Mongos und der Rammphysik ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/rocket_mongos_test.tscn
## Prüft Eintrag, Teamaufteilung (2 bis 12, gerade und ungerade), Arena (Startplätze, Boostfelder, Wände,
## Tore), Ball, Fahrphysik (Gas, Boost, Sprung, Salto, Wand), Rammphysik (Rammender schubst, Masse,
## Frontal fair, Abklingzeit, Auseinanderschieben), die Prüfung gemeldeter Ballstöße und Zustände, eine
## Bot-Partie ohne Netz (Ballkontakte, Tore, Rempler) und den Ablauf im Spiel: Anstoß, Tor mit Explosion,
## Rempler vom Server, Boostfeld, Verlängerung, Sieg, Unentschieden und Weggang.
## Endet mit 0 (alles gut) oder 1.

const Arena := preload("res://minigames/rocket_mongos/arena.gd")
const BallPhysics := preload("res://minigames/rocket_mongos/ball_physics.gd")
const CarPhysics := preload("res://minigames/rocket_mongos/car_physics.gd")
const RocketBot := preload("res://minigames/rocket_mongos/bot.gd")
const RamPhysics := preload("res://minigames/shared/ram_physics.gd")
const Plays := preload("res://minigames/rocket_mongos/spielzuege.gd")
const BallMarks := preload("res://minigames/rocket_mongos/ball_anzeige.gd")
const BotLevel := preload("res://core/bot_level.gd")
const GameScene := preload("res://minigames/rocket_mongos/rocket_mongos.tscn")
const GameScript := preload("res://minigames/rocket_mongos/rocket_mongos.gd")
const KartScene := preload("res://minigames/kartrennen/kartrennen.tscn")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const Teams := preload("res://core/teams.gd")

const ID := "rocket_mongos"
const DT := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	await _frames(2)
	_test_info()
	_test_split()
	_test_arena()
	_test_ball()
	_test_car()
	_test_rams()
	_test_checks()
	_test_bot_match()
	_test_bot_reaches_ball()
	_test_bot_levels()
	_test_plays()
	_test_marks()
	await _test_plays_in_game()
	await _test_flow()
	await _test_overtime_and_draw()
	await _test_leave()
	await _test_kart_rams()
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


# --- Bausteine -------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info(ID)
	_check(info != null and info.title == "Rocket Mongos", "nicht angemeldet")
	if info == null:
		return
	_check(info.mutations.size() == 1 and info.mutations[0].id == GameScript.BOUNCY, "genau eine Mutation: Flummi")
	_check(Arena.GOAL_HEIGHT >= 11.0 and Arena.GOAL_DEPTH >= 6.0, "Tore zu klein")
	_check(CarPhysics.BOOST_REGEN < 3.2 and CarPhysics.BOOST_REGEN > 2.5, "Boost-Nachfüllen nicht 25–30 %% langsamer")
	_check(Arena.BIG_PAD_BOOST == 100.0 and Arena.SMALL_PAD_BOOST == 25.0, "Boostfelder verändert")
	_check(not info.supports_solo and info.supports_teams and info.max_teams == 2, "nur zwei Teams")
	_check(info.min_players == 2 and info.max_players == 12, "Spielerzahl")
	_check(not info.off_by_default, "anfangs ausgeschaltet")
	_check(info.team_names == PackedStringArray(GameScript.TEAM_NAMES), "Teamnamen wie im Spiel")
	_check(info.max_duration >= GameScript.GAME_TIME + GameScript.OVERTIME + 30.0, "Zeitlimit des Frameworks zu knapp")
	_check(info.get_preview() != null, "kein Menübild assets/modi/rocket_mongos.webp")
	for count in range(1, 13):
		var fits := MinigameRegistry._fitting(count, false, []).any(func(i: MinigameInfo) -> bool: return i.id == ID)
		_check(fits == (count >= 2), "%d Spieler: Auswahl falsch" % count)
	_check(RemoteMotion.DEFAULT_MODES.get(ID) == RemoteMotion.Mode.EXTRAPOLATION, "Netz-Sync nicht Extrapolation")
	_check(RemoteMotion.GAMES.has(ID) and RemoteMotion.GAME_NAMES[RemoteMotion.GAMES.find(ID)] == "Rocket Mongos",
			"Netz-Sync-Schalter fehlt")


func _test_split() -> void:
	for count in range(2, 13):
		var ids: Array[int] = []
		for id in range(1, count + 1):
			ids.append(id)
		var split: Array = GameScript.make_split(ids, [])
		_check(split[0].size() + split[1].size() == count and absi(split[0].size() - split[1].size()) <= 1,
				"%d Spieler: Teams %d gegen %d" % [count, split[0].size(), split[1].size()])
		var all: Array = split[0] + split[1]
		all.sort()
		_check(all == ids, "%d Spieler: nicht alle verteilt" % count)
		for team_count in Teams.valid_team_counts(count):
			if team_count != 2:
				continue
			var teams := Teams.make_teams(ids, 2)
			var given: Array = GameScript.make_split(ids, teams)
			_check(given[0].size() == teams[0].size() and given[0].all(func(id: int) -> bool: return teams[0].has(id)),
					"%d Spieler: Teams des Frameworks nicht übernommen" % count)


func _test_arena() -> void:
	for count in range(2, 13):
		var arena := Arena.new()
		arena.setup(count)
		var spots: Array = []
		var ids: Array[int] = []
		for id in range(1, count + 1):
			ids.append(id)
		var split: Array = GameScript.make_split(ids, [])
		for team in 2:
			var list: Array = arena.kickoff_spots(team, split[team].size())
			for spot: Array in list:
				var p: Vector3 = spot[0]
				_check(absf(p.x) < arena.width * 0.5 - 3.0 and absf(p.z) < arena.length * 0.5 - 3.0,
						"%d Spieler: Startplatz %s außerhalb" % [count, p])
				_check(signf(p.z) == -Arena.attack_sign(team), "%d Spieler: Startplatz nicht in der eigenen Hälfte" % count)
				var facing := Vector3(-sin(float(spot[1])), 0, -cos(float(spot[1])))
				_check(facing.z * Arena.attack_sign(team) > 0.9, "%d Spieler: Startplatz schaut nicht nach vorn" % count)
				spots.append(p)
		for i in spots.size():
			for j in i:
				_check(spots[i].distance_to(spots[j]) >= 3.5, "%d Spieler: Startplätze zu nah" % count)
		for pad in arena.pads:
			var p: Vector3 = pad["pos"]
			_check(absf(p.x) < arena.width * 0.5 - 2.0 and absf(p.z) < arena.length * 0.5 - 2.0
					and absf(p.x) + absf(p.z) < arena.width * 0.5 + arena.length * 0.5 - Arena.CHAMFER - 2.0,
					"%d Spieler: Boostfeld %s außerhalb" % [count, p])
	# Große Tore: Rahmen, Ecken und Wände passen zusammen, beide Tore gleich
	for count in range(2, 13):
		var arena := Arena.new()
		arena.setup(count)
		var r := BallPhysics.RADIUS
		var gw := arena.goal_width * 0.5
		var hl := arena.length * 0.5
		_check(arena.goal_width >= 22.0, "%d Spieler: Tor nur %.1f m breit" % [count, arena.goal_width])
		_check(Arena.WALL_HEIGHT > Arena.GOAL_HEIGHT, "Glaswand niedriger als die Torlatte")
		# Die Ecke schneidet nicht in die Tormündung, neben dem Tor bleibt Stirnwand
		_check(arena.width * 0.5 - Arena.CHAMFER - gw > r + 0.3, "%d Spieler: Tor reicht in die Ecke" % count)
		for sz in [-1.0, 1.0]:
			# Sichtbar ganz im Tor (oben in der Ecke) zählt, für das richtige Tor
			var inside := Vector3(gw - r - 0.1, Arena.GOAL_HEIGHT - r - 0.1, sz * (hl + r + 0.2))
			_check(arena.goal_side(inside, r) == int(sz), "%d Spieler: Ball oben im Eck zählt nicht (%d)" % [count, sz])
			var free: Array = arena.collide(inside, Vector3.ZERO, r, 0.6)
			_check((free[0] as Vector3).distance_to(inside) < 0.01, "%d Spieler: Ball im Tor eckt an" % count)
			# Von vorn auf Pfosten und Latte: prallt dort ab, wo sie stehen
			var hit: Array = arena.collide(Vector3(gw, 5, sz * (hl - r)), Vector3(0, 0, sz * 10), r, 0.6)
			_check(hit[1].z * sz < 0.0, "%d Spieler: Pfosten fehlt (%d)" % [count, sz])
			hit = arena.collide(Vector3(0, Arena.GOAL_HEIGHT, sz * (hl - r)), Vector3(0, 0, sz * 10), r, 0.6)
			_check(hit[1].z * sz < 0.0, "%d Spieler: Latte fehlt (%d)" % [count, sz])
			# Knapp unter der Latte und neben dem Pfosten ist frei
			hit = arena.collide(Vector3(gw - r - 0.5, Arena.GOAL_HEIGHT - r - 0.5, sz * (hl - 1.0)), Vector3(0, 0, sz * 10), r, 0.6)
			_check(hit[1].z * sz > 9.0, "%d Spieler: Torecke zu (%d)" % [count, sz])
			# Über der Latte ist Wand
			hit = arena.collide(Vector3(0, Arena.GOAL_HEIGHT + r + 0.5, sz * (hl - 1.0)), Vector3(0, 0, sz * 10), r, 0.6)
			_check(hit[1].z * sz < 0.0, "%d Spieler: über dem Tor keine Wand (%d)" % [count, sz])
	var arena := Arena.new()
	arena.setup(6)
	var r := BallPhysics.RADIUS
	_check(arena.goal_side(Vector3(0, 2, arena.length * 0.5 + r + 0.1), r) == 1, "Tor bei +z nicht erkannt")
	_check(arena.goal_side(Vector3(0, 2, -arena.length * 0.5 - r - 0.1), r) == -1, "Tor bei -z nicht erkannt")
	_check(arena.goal_side(Vector3(0, 2, arena.length * 0.5 - 0.5), r) == 0, "Ball auf der Linie zählt schon")
	_check(Arena.defender_of_side(1) == 0 and Arena.defender_of_side(-1) == 1, "Seiten der Teams")
	# Wand: der Ball prallt zurück
	var hit: Array = arena.collide(Vector3(arena.width * 0.5 - 1.0, 5, 0), Vector3(20, 0, 0), r, 0.6)
	_check(hit[0].x <= arena.width * 0.5 - r + 0.01 and hit[1].x < -11.0 and hit[2] > 19.0, "Wand: kein Abprall %s" % [hit])
	# Neben dem Tor ist Wand, im Tor nicht
	hit = arena.collide(Vector3(arena.goal_width * 0.5 + 3.0, 2, arena.length * 0.5 - 1.0), Vector3(0, 0, 10), r, 0.6)
	_check(hit[1].z < 0.0, "Stirnwand neben dem Tor fehlt")
	hit = arena.collide(Vector3(0, 2, arena.length * 0.5 - 1.0), Vector3(0, 0, 10), r, 0.6)
	_check(hit[1].z > 9.0, "Tor ist zu")
	# Pfosten
	hit = arena.collide(Vector3(arena.goal_width * 0.5, 2, arena.length * 0.5 - r), Vector3(0, 0, 10), r, 0.6)
	_check(hit[1].z < 0.0, "Pfosten fehlt")
	# Ecke
	var corner := Vector3(arena.width * 0.5 - 2.0, 3, arena.length * 0.5 - 2.0)
	hit = arena.collide(corner, Vector3(10, 0, 10), r, 0.6)
	_check(hit[1].x < 0.0 and hit[1].z < 0.0, "Ecke nicht abgeschrägt")
	# Zufallswürfe: Der Ball verlässt nie die Arena, Tore nur durch die Torlinie
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var ball := BallPhysics.new()
	var escaped := 0
	var goals := 0
	for throw in 200:
		ball.pos = Vector3(rng.randf_range(-15, 15), rng.randf_range(2, 10), rng.randf_range(-20, 20))
		ball.vel = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(10, 42)
		for i in 300:
			ball.step(DT, arena)
			var p := ball.pos
			if absf(p.x) > arena.width * 0.5 or absf(p.z) > arena.length * 0.5 + Arena.GOAL_DEPTH or p.y < 0.0 or p.y > Arena.CEILING:
				escaped += 1
				break
			if arena.goal_side(p, r) != 0:
				goals += 1
				_check(absf(p.x) < arena.goal_width * 0.5 and p.y < Arena.GOAL_HEIGHT, "Tor außerhalb des Rahmens: %s" % p)
				break
	_check(escaped == 0, "Ball %d-mal aus der Arena" % escaped)
	_check(goals > 0, "200 Würfe ohne ein einziges Tor")


func _test_ball() -> void:
	var arena := Arena.new()
	arena.setup(4)
	var ball := BallPhysics.new()
	ball.reset()
	for i in 300:
		ball.step(DT, arena)
	_check(absf(ball.pos.y - BallPhysics.RADIUS) < 0.01 and ball.vel.length() < 0.1, "Ball kommt nicht zur Ruhe: %s" % ball.pos)
	# Ein Auto fährt mit 15 m/s gegen den ruhenden Ball
	ball.pos = Vector3(0, BallPhysics.RADIUS, -2.8)
	ball.vel = Vector3.ZERO
	var approach := ball.hit_by_car(Vector3.ZERO, Basis.IDENTITY, Vector3(0, 0, -15))
	_check(approach > 8.0 and ball.vel.z < -20.0 and ball.vel.y > 0.0, "Stoß: Ball fliegt nicht weg (%s)" % ball.vel)
	var slow := BallPhysics.new()
	slow.pos = Vector3(0, BallPhysics.RADIUS, -2.8)
	slow.hit_by_car(Vector3.ZERO, Basis.IDENTITY, Vector3(0, 0, -6))
	_check(slow.vel.length() < ball.vel.length(), "langsamer Stoß nicht schwächer")
	var far := BallPhysics.new()
	far.pos = Vector3(0, BallPhysics.RADIUS, -10)
	_check(far.hit_by_car(Vector3.ZERO, Basis.IDENTITY, Vector3(0, 0, -15)) < 0.0 and far.vel == Vector3.ZERO, "Stoß ohne Berührung")
	# Ball seitlich: fliegt zur Seite
	var side := BallPhysics.new()
	side.pos = Vector3(-2.2, BallPhysics.RADIUS, -0.5)
	side.hit_by_car(Vector3.ZERO, Basis(Vector3.UP, 0.0), Vector3(-8, 0, 0))
	_check(side.vel.x < -5.0, "seitlicher Stoß falsch: %s" % side.vel)


func _test_car() -> void:
	var arena := Arena.new()
	arena.setup(4)
	var car := CarPhysics.new()
	car.place(Vector3(0, 0, 20), 0.0)
	car.boost = 0.0
	for i in 240:
		car.step({ "throttle": 1.0 }, DT, arena)
	var speed := car.vel.length()
	_check(absf(speed - CarPhysics.MAX_SPEED) < 0.5 and car.vel.z < 0.0, "Gas: %.1f m/s" % speed)
	car.place(Vector3(0, 0, 20), 0.0)
	car.boost = 100.0
	for i in 90:
		car.step({ "throttle": 1.0, "boost": true }, DT, arena)
	_check(car.vel.length() > CarPhysics.MAX_SPEED + 6.0 and car.boost < 60.0, "Boost: %.1f m/s, %.0f übrig" % [car.vel.length(), car.boost])
	# Lenken nach links (steer +) dreht nach links
	car.place(Vector3(0, 0, 20), 0.0)
	for i in 60:
		car.step({ "throttle": 1.0, "steer": 1.0 }, DT, arena)
	_check(car.vel.x < -2.0, "Lenkung links fährt nicht nach links: %s" % car.vel)
	# Sprung und Landung
	car.place(Vector3.ZERO, 0.0)
	var events := car.step({ "jump": true }, DT, arena)
	var top := 0.0
	var landed := false
	for i in 120:
		var e := car.step({}, DT, arena)
		top = maxf(top, car.pos.y)
		landed = landed or e["landed"]
	_check(events["jumped"] and top > 1.0 and landed and car.on_ground, "Sprung: Höhe %.2f, gelandet %s" % [top, landed])
	# Salto nach vorn: Schub in Fahrtrichtung
	car.place(Vector3.ZERO, 0.0)
	car.step({ "jump": true }, DT, arena)
	for i in 10:
		car.step({}, DT, arena)
	var flip := car.step({ "jump": true, "throttle": 1.0 }, DT, arena)
	_check(flip["flipped"] and car.vel.z < -CarPhysics.FLIP_IMPULSE * 0.9, "Salto: %s" % car.vel)
	for i in 8:
		car.step({}, DT, arena)
	_check(not car.shown_basis().is_equal_approx(car.basis), "Salto dreht das Auto nicht")
	var again: Dictionary = car.step({ "jump": true, "throttle": 1.0 }, DT, arena) if not car.on_ground else { "flipped": false, "jumped": false }
	_check(not again["flipped"] and not again["jumped"], "zweiter Salto in derselben Luft")
	# In der Luft: Boost schiebt in Richtung der Nase, Vor kippt die Nase nach unten
	car.place(Vector3(0, 0, 0), 0.0)
	car.step({ "jump": true }, DT, arena)
	for i in 6:
		car.step({ "throttle": -1.0 }, DT, arena)
	_check((-car.basis.z).y > 0.2, "Zurück kippt die Nase nicht hoch")
	# Wand: Auto bleibt drin und wird gebremst
	car.place(Vector3(arena.width * 0.5 - 3.0, 0, 0), -PI * 0.5)
	car.boost = 100.0
	var wall := 0.0
	for i in 60:
		wall = maxf(wall, car.step({ "throttle": 1.0, "boost": true }, DT, arena)["wall"])
	_check(car.pos.x < arena.width * 0.5 - CarPhysics.BODY_RADIUS + 0.05 and wall > 5.0, "Wand: x %.2f, Aufprall %.1f" % [car.pos.x, wall])
	# Rempler hebt an und schubst
	car.place(Vector3.ZERO, 0.0)
	car.push(Vector3(10, 4, 0))
	car.step({}, DT, arena)
	_check(not car.on_ground and car.vel.x > 9.0, "Rempler hebt nicht an")
	# Unterzahl füllt schneller nach
	var small := CarPhysics.new()
	small.regen *= GameScript.SMALL_TEAM_REGEN
	small.boost = 0.0
	car.boost = 0.0
	for i in 60:
		small.step({}, DT, arena)
		car.step({}, DT, arena)
	_check(small.boost > car.boost * 2.0, "Unterzahl: Boost nicht schneller")


func _body(id: int, pos: Vector3, vel: Vector3, mass := 1.0) -> Dictionary:
	return { "id": id, "pos": pos, "vel": vel, "mass": mass, "radius": 1.25 }


func _test_rams() -> void:
	# Rammen: A fährt mit 20 m/s in den stehenden B
	var hit := RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO))
	_check(not hit.is_empty() and hit["rammer"] == 1, "Rammen nicht erkannt")
	if not hit.is_empty():
		var dv_a: Vector3 = hit["dv_a"]
		var dv_b: Vector3 = hit["dv_b"]
		_check(dv_b.x > 20.0 and dv_b.y > 0.0, "Getroffener fliegt nicht weit genug: %s" % dv_b)
		_check(dv_a.x < 0.0 and absf(dv_a.x) < dv_b.x * 0.5, "Rammender wird zu stark gebremst: %s" % dv_a)
		_check(dv_b.length() <= RamPhysics.MAX_DV + 0.01, "Stoß nicht begrenzt")
	# Schneller rammen = stärker
	var soft := RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(8, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO))
	_check(not soft.is_empty() and not hit.is_empty() and (soft["dv_b"] as Vector3).x < (hit["dv_b"] as Vector3).x, "Tempo ohne Wirkung")
	# Schwerer Getroffener fliegt weniger weit
	var heavy := RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO, 1.35))
	_check(not heavy.is_empty() and not hit.is_empty() and (heavy["dv_b"] as Vector3).x < (hit["dv_b"] as Vector3).x, "Masse ohne Wirkung")
	# Von der anderen Seite (B rammt A): spiegelbildlich
	var mirror := RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3.ZERO), _body(2, Vector3(2.2, 0, 0), Vector3(-20, 0, 0)))
	_check(not mirror.is_empty() and mirror["rammer"] == 2 and not hit.is_empty()
			and (mirror["dv_a"] as Vector3).is_equal_approx(Vector3(-(hit["dv_b"] as Vector3).x, (hit["dv_b"] as Vector3).y, 0)),
			"Rammen nicht spiegelbildlich")
	# Frontal gleich schnell: fair, beide gleich
	var head := RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(12, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3(-12, 0, 0)))
	_check(not head.is_empty() and head["rammer"] == 0 and is_equal_approx((head["dv_a"] as Vector3).length(), (head["dv_b"] as Vector3).length()),
			"Frontal nicht fair")
	# Kaum Annäherung oder auseinander: kein Stoß; zu weit weg, übereinander: kein Stoß
	_check(RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(1, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO)).is_empty(), "Stoß beim Berühren")
	_check(RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(-10, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO)).is_empty(), "Stoß beim Wegfahren")
	_check(RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(3.0, 0, 0), Vector3.ZERO)).is_empty(), "Stoß ohne Berührung")
	# Genau auf Abstand (jeder hat sich selbst herausgeschoben): zählt noch
	_check(not RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(2.5, 0, 0), Vector3.ZERO)).is_empty(),
			"Rempler nach dem Herausschieben verloren")
	_check(RamPhysics.resolve(_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(0.5, 3.0, 0), Vector3.ZERO)).is_empty(), "Stoß beim Drüberfliegen")
	# Abklingzeit: dasselbe Paar erst nach PAIR_COOLDOWN wieder
	var rams := RamPhysics.new()
	var bodies := [_body(1, Vector3.ZERO, Vector3(20, 0, 0)), _body(2, Vector3(2.2, 0, 0), Vector3.ZERO), _body(3, Vector3(20, 0, 0), Vector3.ZERO)]
	_check(rams.step(bodies, DT).size() == 1, "erster Schritt: kein Rempler")
	_check(rams.step(bodies, DT).is_empty(), "Rempler sofort doppelt")
	var later := 0
	for i in 40:
		later += rams.step(bodies, DT).size()
	_check(later == 1, "nach der Abklingzeit %d Rempler statt 1" % later)
	rams.forget(2)
	_check(rams.step(bodies, DT).size() == 1, "nach forget gesperrt")
	# Auseinanderschieben
	var fix := RamPhysics.push_apart(Vector3(1.0, 0, 0), 1.25, Vector3.ZERO, 1.25)
	_check(fix.is_equal_approx(Vector3(1.5, 0, 0)), "Auseinanderschieben: %s" % fix)
	_check(RamPhysics.push_apart(Vector3(3.0, 0, 0), 1.25, Vector3.ZERO, 1.25) == Vector3.ZERO, "Schieben ohne Berührung")


func _test_checks() -> void:
	var ball := Vector3(0, 2, 0)
	_check(GameScript.accept_touch(ball, Vector3.ZERO, ball + Vector3(0.5, 0, 0), Vector3(0, 3, -25), Vector3(0, 0, 3), Vector3(0, 0, 3.5), Vector3(0, 0, -16)),
			"echter Stoß abgelehnt")
	_check(not GameScript.accept_touch(ball, Vector3.ZERO, ball + Vector3(12, 0, 0), Vector3(0, 3, -25), Vector3(12, 0, 3), Vector3(12, 0, 3), Vector3(0, 0, -16)),
			"Stoß an einem Ball weit weg angenommen")
	_check(not GameScript.accept_touch(ball, Vector3.ZERO, ball, Vector3(0, 3, -25), Vector3(0, 0, 3), Vector3(20, 0, 20), Vector3(0, 0, -16)),
			"Stoß von einem Auto weit weg angenommen")
	_check(not GameScript.accept_touch(ball, Vector3.ZERO, ball, Vector3(0, 0, -40), Vector3(0, 0, 3), Vector3(0, 0, 3), Vector3(0, 0, -2)),
			"Stoß zu stark für ein langsames Auto angenommen")
	_check(not GameScript.accept_touch(ball, Vector3.ZERO, ball, Vector3(0, 0, -40), Vector3(0, 0, 12), Vector3(0, 0, 12), Vector3(0, 0, -20)),
			"Stoß aus 10 m Abstand angenommen")
	var good := [Vector3(1, 0, 2), Quaternion.IDENTITY, Vector3(0, 0, -10), true, false, 0.5, 12.5]
	_check(GameScript.is_valid_state(good), "gültiger Zustand abgelehnt")
	var bad := good.duplicate()
	bad[0] = Vector3(NAN, 0, 0)
	_check(not GameScript.is_valid_state(bad), "NaN-Position angenommen")
	bad = good.duplicate()
	bad[2] = Vector3(0, 0, 500)
	_check(not GameScript.is_valid_state(bad), "unmögliches Tempo angenommen")
	_check(not GameScript.is_valid_state(good.slice(0, 6)), "zu kurzer Zustand angenommen")


## Bots ohne Netz: count Spieler, seconds Spielzeit. Liefert { touches, goals, bumps, pause }
## (pause: längste Zeit ohne Ballkontakt in Sekunden).
func _simulate(count: int, seconds: float, seed_value: int) -> Dictionary:
	var arena := Arena.new()
	arena.setup(count)
	var ids: Array[int] = []
	for id in range(1, count + 1):
		ids.append(id)
	var split: Array = GameScript.make_split(ids, [])
	var cars := {}
	var bots := {}
	var team_of := {}
	var place := func() -> void:
		for team in 2:
			var spots: Array = arena.kickoff_spots(team, split[team].size())
			for i in split[team].size():
				var car: CarPhysics = cars[split[team][i]]
				car.place(spots[i][0], spots[i][1])
	for team in 2:
		for id: int in split[team]:
			cars[id] = CarPhysics.new()
			bots[id] = RocketBot.new(id * 31 + seed_value)
			team_of[id] = team
	place.call()
	var ball := BallPhysics.new()
	ball.reset()
	var rams := RamPhysics.new()
	var result := { "touches": 0, "goals": 0, "bumps": 0, "pause": 0.0 }
	var last_touch := 0
	var cooldown := {}
	for step in roundi(seconds / DT):
		for id: int in cars:
			var car: CarPhysics = cars[id]
			var mates := []
			var foes := []
			for other: int in cars:
				if other != id:
					(mates if team_of[other] == team_of[id] else foes).append(cars[other].pos)
			car.step(bots[id].think(car, ball.pos, ball.vel, team_of[id], arena, mates, foes, DT), DT, arena)
			var approach := ball.hit_by_car(car.pos, car.basis, car.vel)
			if approach > 0.5 and cooldown.get(id, 0) <= step:
				result["touches"] += 1
				last_touch = step
				cooldown[id] = step + 10
		result["pause"] = maxf(result["pause"], (step - last_touch) * DT)
		ball.step(DT, arena)
		var bodies := []
		for id: int in cars:
			bodies.append({ "id": id, "pos": cars[id].pos + Vector3.UP * 0.5, "vel": cars[id].vel, "radius": 1.25 })
		for hit in rams.step(bodies, DT):
			result["bumps"] += 1
			cars[hit["a"]].push(hit["dv_a"])
			cars[hit["b"]].push(hit["dv_b"])
		if arena.goal_side(ball.pos, BallPhysics.RADIUS) != 0:
			result["goals"] += 1
			ball.reset()
			place.call()
	return result


func _test_bot_match() -> void:
	for setup in [[2, 120.0], [5, 120.0], [12, 120.0]]:
		var r := _simulate(setup[0], setup[1], 3)
		print("Bot-Partie ohne Netz, %d Spieler, %d s: %d Ballkontakte, %d Tore, %d Rempler" % [setup[0], setup[1], r["touches"], r["goals"], r["bumps"]])
		_check(r["touches"] >= setup[1] / 4.0, "%d Spieler: Bots spielen kaum Ball (%d Kontakte)" % [setup[0], r["touches"]])
		_check(r["goals"] >= 1, "%d Spieler: Bots schießen kein Tor" % setup[0])
		_check(setup[0] < 4 or r["bumps"] >= 1, "%d Spieler: kein Rempler" % setup[0])
	# Zu zweit löst niemand sonst einen Kreis um den Ball auf: mehrere Saaten, denn eine allein geht oft zufällig gut
	for seed_value in range(1, 9):
		var r := _simulate(2, 120.0, seed_value)
		_check(r["touches"] >= 30 and r["pause"] < 20.0, "2 Spieler, Saat %d: Bots lassen den Ball %.0f s liegen (%d Kontakte)"
				% [seed_value, r["pause"], r["touches"]])


## Ein Bot allein kommt an einen liegenden Ball, aus jeder Richtung und auch in voller Fahrt: mitten auf dem Feld (dort
## kreiste er sonst mit zu großem Wendekreis endlos) und auf der Torlinie, noch nicht ganz im Tor.
func _test_bot_reaches_ball() -> void:
	var arena := Arena.new()
	arena.setup(2)
	for spot: Vector3 in [Vector3(10, 0, -26), Vector3(0, 0, 0), Vector3(2, 0, -arena.length * 0.5 - 1.7), Vector3(-6, 0, -arena.length * 0.5 - 1.7)]:
		var late: Array[String] = []
		for i in 48:
			var car := CarPhysics.new()
			var from := Vector3(12, 0, 0).rotated(Vector3.UP, TAU * i / 12.0)
			var place := spot + from
			if absf(place.z) > arena.length * 0.5 - 2.0:
				continue # im Tor oder dahinter startet niemand
			car.place(place, TAU * (i / 12) / 4.0)
			car.vel = car.forward_flat() * CarPhysics.MAX_SPEED
			car.boost = 0.0
			var bot := RocketBot.new(i)
			var ball := BallPhysics.new()
			ball.pos = Vector3(spot.x, BallPhysics.RADIUS, spot.z)
			var steps := 0
			while steps < 60 * 12:
				car.step(bot.think(car, ball.pos, ball.vel, 0, arena, [], [], DT), DT, arena)
				if ball.hit_by_car(car.pos, car.basis, car.vel) >= 0.0:
					break
				steps += 1
			if steps >= 60 * 12:
				late.append("%s Blick %d°" % [place.round(), 90 * (i / 12)])
		_check(late.is_empty(), "Bot kommt in 12 s nicht an den Ball bei %s, %d Anfahrten: %s" % [spot, late.size(), late.slice(0, 3)])


## Stärke der Bots: Leicht verliert klar gegen Mittel, Schwer gewinnt gegen Mittel, und Mittel ist auch ohne Angabe gemeint.
func _test_bot_levels() -> void:
	_check(RocketBot.new(1)._level == BotLevel.Level.MITTEL, "ohne --bot-staerke nicht mittel")
	var weak := _duel(BotLevel.Level.LEICHT, 6)
	_check(weak[1] >= weak[0] * 2, "leicht gegen mittel: %d zu %d Tore" % weak)
	var strong := _duel(BotLevel.Level.SCHWER, 12)
	_check(strong[0] > strong[1] * 1.1, "schwer gegen mittel: %d zu %d Tore" % strong)
	print("Bots 1 gegen 1: leicht – mittel %d:%d, schwer – mittel %d:%d" % (weak + strong))


## Partien zu zweit ohne Netz, level gegen Mittel, abwechselnd auf beiden Seiten: [Tore von level, Tore von Mittel].
func _duel(level: int, matches: int) -> Array:
	var result := [0, 0]
	var arena := Arena.new()
	arena.setup(2)
	for match_index in matches:
		var mine := match_index % 2
		var cars: Array = [CarPhysics.new(), CarPhysics.new()]
		var bots: Array = []
		for team in 2:
			bots.append(RocketBot.new((team + 1) * 7919 + match_index * 104729, level if team == mine else BotLevel.Level.MITTEL))
		var ball := BallPhysics.new()
		var rams := RamPhysics.new()
		var kickoff := true
		for step in roundi(180.0 / DT):
			if kickoff:
				kickoff = false
				ball.reset()
				for team in 2:
					var spot: Array = arena.kickoff_spots(team, 1)[0]
					cars[team].place(spot[0], spot[1])
			for team in 2:
				cars[team].step(bots[team].think(cars[team], ball.pos, ball.vel, team, arena, [], [cars[1 - team].pos], DT), DT, arena)
				ball.hit_by_car(cars[team].pos, cars[team].basis, cars[team].vel)
			ball.step(DT, arena)
			for hit in rams.step([_body(0, cars[0].pos, cars[0].vel), _body(1, cars[1].pos, cars[1].vel)], DT):
				cars[hit["a"]].push(hit["dv_a"])
				cars[hit["b"]].push(hit["dv_b"])
			var side := arena.goal_side(ball.pos, ball.radius)
			if side != 0:
				kickoff = true
				result[0 if 1 - Arena.defender_of_side(side) == mine else 1] += 1
	return result


# --- Paraden, Vorlagen, Ball-Anzeigen ---------------------------------------------------------------

func _ball(pos: Vector3, vel: Vector3) -> BallPhysics:
	var ball := BallPhysics.new()
	ball.pos = pos
	ball.vel = vel
	return ball


func _test_plays() -> void:
	var arena := Arena.new()
	arena.setup(4)
	# Team 0 verteidigt bei +z. Schuss aus 15 m mit 25 m/s aufs Tor, danach weg vom Tor
	var near := arena.length * 0.5 - 15.0
	var shot := _ball(Vector3(2, 3, near), Vector3(0, 3, 25))
	var away := _ball(Vector3(2, 3, near), Vector3(6, 4, -15))
	var wide := _ball(Vector3(arena.width * 0.5 - 5.0, 3, near), Vector3(0, 3, 25))
	var slow := _ball(Vector3(2, BallPhysics.RADIUS, near), Vector3(0, 0, 4))
	var high := _ball(Vector3(2, 14, near), Vector3(0, 9, 25))
	var plays := Plays.new()
	plays.touch(3, 1, 10.0, _ball(Vector3.ZERO, Vector3.ZERO), shot, arena)
	_check(plays.touch(1, 0, 10.4, shot, away, arena), "Parade nicht erkannt")
	_check(not plays.touch(1, 0, 10.5, shot, away, arena), "derselbe Schuss zählt zweimal als Parade")
	# [vorher am Ball (Spieler, Team), Ball vorher, Ball nachher, was es ist]
	for wrong: Array in [
		[3, 1, wide, away, "Schuss neben das Tor"], [3, 1, high, away, "Schuss über das Tor"], [3, 1, slow, away, "Ball, der liegen bleibt"],
		[3, 1, shot, _ball(shot.pos, Vector3(0, 2, 20)), "Ball geht trotzdem ins Tor"],
		[2, 0, shot, away, "Schuss vom eigenen Mitspieler"], [1, 0, shot, away, "eigener Schuss"],
		[3, 1, _ball(Vector3(2, 3, -near), Vector3(0, 3, -25)), away, "Ball vor dem anderen Tor"]]:
		plays = Plays.new()
		plays.touch(wrong[0], wrong[1], 10.0, _ball(Vector3.ZERO, Vector3.ZERO), wrong[2], arena)
		_check(not plays.touch(1, 0, 10.4, wrong[2], wrong[3], arena), "fälschlich eine Parade: %s" % wrong[4])
	plays = Plays.new()
	_check(not plays.touch(1, 0, 10.4, shot, away, arena), "fälschlich eine Parade: niemand hat geschossen")
	# Vorlagen: [Ballkontakte (Spieler, Team, wann), Schütze, Tor wann, wer vorbereitet hat]
	for case: Array in [
		[[[1, 0, 1.0], [2, 0, 3.0]], 2, 4.0, 1, "Pass und Tor"],
		[[[1, 0, 1.0], [2, 0, 3.0], [2, 0, 3.5]], 2, 4.0, 1, "Schütze zweimal am Ball"],
		[[[1, 0, 1.0], [3, 1, 2.0], [2, 0, 3.0]], 2, 4.0, 0, "Gegner dazwischen"],
		[[[3, 1, 1.0], [2, 0, 3.0]], 2, 4.0, 0, "Ball vom Gegner"],
		[[[2, 0, 3.0]], 2, 4.0, 0, "Alleingang"],
		[[[1, 0, 1.0], [2, 0, 3.0]], 2, 1.5 + Plays.ASSIST_TIME, 0, "Pass zu lange her"]]:
		plays = Plays.new()
		for t: Array in case[0]:
			plays.touch(t[0], t[1], t[2], away, away, arena)
		_check(plays.assist_for(case[1], 0, case[2]) == case[3], "Vorlage falsch: %s" % case[4])
		plays.clear()
		_check(plays.assist_for(case[1], 0, case[2]) == 0, "Vorlage über den Anstoß hinweg: %s" % case[4])
	# Spieler des Spiels: ein Tor wiegt mehr als Vorlage und Parade zusammen
	_check(GameScript.best_player([1, 2], { 1: 1 }, { 2: 1 }, { 2: 1 }) == 1, "Tore zählen nicht am meisten")
	_check(GameScript.best_player([1, 2], { 1: 1, 2: 1 }, { 2: 1 }, {}) == 2, "Vorlage zählt nicht")
	_check(GameScript.best_player([1, 2], { 1: 1, 2: 1 }, {}, {}) == 0 and GameScript.best_player([1], { 1: 4 }, {}, {}) == 0,
			"Spieler des Spiels bei Gleichstand oder allein")
	# Schlussbild: finale.gd zeigt nur Gruppen, die höchstens 6 m um ihre Mitte stehen
	for count in range(1, 13):
		var spots: Array[Vector2] = GameScript.podium_spots(count)
		var middle: Vector2 = spots.reduce(func(sum: Vector2, at: Vector2) -> Vector2: return sum + at / count, Vector2.ZERO)
		for i in count:
			_check(spots[i].distance_to(middle) < 6.0, "%d im Schlussbild: Platz %d zu weit außen (%.1f m)" % [count, i, spots[i].distance_to(middle)])
			for j in i:
				_check(spots[i].distance_to(spots[j]) > 2.6, "%d im Schlussbild: Plätze %d und %d ineinander" % [count, i, j])


## Landering: genau dort, wo der Ball aufkommt. Pfeil: nur, wenn der Ball nicht im Bild ist, und auf der richtigen Seite.
func _test_marks() -> void:
	var arena := Arena.new()
	arena.setup(4)
	for vel: Vector3 in [Vector3(5, 12, -8), Vector3(-30, 6, 4), Vector3(0, 0, 0)]:
		var ball := _ball(Vector3(3, 6, 2), vel)
		var found := BallMarks.landing(ball, arena)
		_check(found.size() == 2 and ball.pos == Vector3(3, 6, 2), "keine Landestelle, oder der Ball wurde bewegt")
		var time := 0.0
		while ball.pos.y > ball.radius + 0.06 and time < 5.0:
			ball.step(DT, arena)
			time += DT
		_check(found[0].distance_to(Vector3(ball.pos.x, 0, ball.pos.z)) < 0.2 and absf(found[1] - time) < 0.05,
				"Landering bei %s, Ball bei %s" % [found, ball.pos])
	var screen := Vector2(1280, 720)
	_check(BallMarks.Arrow.place(Vector3(0, 0, -20), Vector2(640, 360), screen, 1.9).is_empty(), "Pfeil, obwohl der Ball im Bild ist")
	var right := BallMarks.Arrow.place(Vector3(20, 0, -5), Vector2(3000, 360), screen, 1.9)
	var left := BallMarks.Arrow.place(Vector3(-20, 0, 5), Vector2(3000, 360), screen, 1.9)
	_check(right[0].x > 800.0 and right[1].x > 0.9 and left[0].x < 200.0 and left[1].x < -0.9, "Pfeil auf der falschen Seite: %s %s" % [right, left])
	for local: Vector3 in [Vector3(0, 30, -5), Vector3(0, -3, 20), Vector3(9, 9, 9), Vector3(-1, 0.1, 0.0)]:
		var spot: Array = BallMarks.Arrow.place(local, Vector2(-9999, -9999), screen, 1.9)
		_check(Rect2(60, 180, 880, 340).has_point(spot[0]), "Pfeil liegt auf anderen Anzeigen: %s" % [spot])


## Über den echten Weg (_rpc_touch): Der Server erkennt Parade und Vorlage, die Tafel zeigt sie, die Wertung bleibt gleich.
func _test_plays_in_game() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	var near: float = game._arena.length * 0.5 - 15.0
	var hit := func(id: int, ball_pos: Vector3, before: Vector3, after: Vector3) -> void:
		game._balls[0].pos = ball_pos
		game._balls[0].vel = after if id == 1 else before # beim Gastgeber wirkt der eigene Stoß schon
		game._server_clock += 1.0
		game._net[id]["pos"] = ball_pos + Vector3(0, -ball_pos.y, -2.0 * signf(after.z))
		game._net[id]["vel"] = after
		if id == 1:
			game._rpc_touch(0, 1, ball_pos, after, game._net[id]["pos"], 5.0, 0.0, after - before)
		else: # wie _rpc_touch von einem anderen Rechner, der Absender ist hier immer der Gastgeber
			var ball: BallPhysics = Plays.copy_of(game._balls[0])
			game._balls[0].vel = after
			game._last_touch[0] = id
			if game._plays.touch(id, game._team_of[id], game._server_clock, ball, game._balls[0], game._arena):
				game._on_save(id, game._saves[id] + 1)
	hit.call(3, Vector3(0, 3, 0), Vector3.ZERO, Vector3(0, 3, 25))
	hit.call(1, Vector3(0, 3, near), Vector3(0, 3, 25), Vector3(4, 4, -15))
	_check(game._saves[1] == 1 and game._saves[2] + game._saves[3] + game._saves[4] == 0, "Parade im Spiel: %s" % [game._saves])
	_check(game._play_label.visible and game._play_label.text == "DEINE PARADE!", "Parade nicht angesagt: %s" % game._play_label.text)
	game._update_hud(DT)
	_check(game._board.text.contains("P 1"), "Parade nicht in der Tafel")
	# Pass auf Spieler 2, der trifft
	hit.call(2, Vector3(0, 3, -near), Vector3(4, 4, -15), Vector3(0, 3, -25))
	game._balls[0].pos = Vector3(0, 2, -game._arena.length * 0.5 - 3.0)
	_tick(game, DT * 2)
	_check(game._goals[2] == 1 and game._assists[1] == 1 and game._assists[2] == 0, "Vorlage im Spiel: Tore %s, Vorlagen %s" % [game._goals, game._assists])
	_check(game._scores == [1, 0], "Parade oder Vorlage verändert den Spielstand: %s" % [game._scores])
	game._update_hud(DT)
	_check(game._board.text.contains("V 1") and game._board.text.contains("⚽ 1"), "Vorlage nicht in der Tafel: %s" % game._board.text)
	game.force_finish()
	_check(_rankings == [[[1, 2], [3, 4]]], "Wertung nach Zeitablauf: %s" % [_rankings])
	game.queue_free()
	await _frames(1)


## Schlussbild: Sieger vorn am Mittelkreis, niemand steht im anderen, der Beste vorn.
func _test_podium(game: Minigame, winner: int) -> void:
	_check(game._podium.size() == game._cars.size(), "nicht alle im Schlussbild")
	var middle := Vector3.ZERO
	var front: Array = game._split[winner] if winner >= 0 else game.players
	for id: int in front:
		middle += game._cars[id].position / front.size()
	for id: int in game._cars:
		var at: Vector3 = game._cars[id].position
		_check((at.distance_to(middle) < 6.0) == front.has(id), "Schlussbild: Spieler %d steht falsch (%s)" % [id, at])
		_check((game._cars[id].character.anim == "cheer") == (winner >= 0 and front.has(id)), "Schlussbild: Falsche jubeln (%d)" % id)
		for other: int in game._cars:
			_check(other == id or at.distance_to(game._cars[other].position) > 2.6, "Schlussbild: %d und %d ineinander" % [id, other])


# --- Ablauf im Spiel --------------------------------------------------------------------------

func _start(count: int, teams: Array) -> Minigame:
	var game: Minigame = GameScene.instantiate()
	game.info = MinigameRegistry.get_info(ID)
	for id in range(1, count + 1):
		game.players.append(id)
	add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.setup(game.players, teams)
	game.start()
	_rankings.clear()
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	return game


## Zeit läuft nur hier: Server-Schritt und Phasenzeit.
func _tick(game: Minigame, seconds: float) -> void:
	for i in roundi(seconds / DT):
		game._phase_left = maxf(0.0, game._phase_left - DT)
		game._physics_process(DT)


func _test_flow() -> void:
	var game := _start(3, [])
	_check(game._split[0].size() + game._split[1].size() == 3 and game._is_small_team(1) != game._is_small_team(0),
			"3 Spieler: keine Unterzahl")
	_check(game._phase == GameScript.Phase.KICKOFF and game._own, "Anstoß beginnt nicht")
	var own_team: int = game._team_of[1]
	var spot: Array = game._spot_of(1)
	_check(game._car.pos.is_equal_approx(spot[0]), "eigenes Auto nicht am Startplatz")
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	_check(game._phase == GameScript.Phase.PLAY, "Spiel startet nicht nach dem Anstoß")
	# Ball ins Tor des Teams 1 (bei -z): Tor für Team 0
	game._last_touch[0] = game._split[0][0]
	game._balls[0].pos = Vector3(0, 2, -game._arena.length * 0.5 - 3.0)
	game._balls[0].vel = Vector3(0, 0, -5)
	var before: Vector3 = game._car.vel
	_tick(game, DT * 2)
	_check(game._scores == [1, 0] and game._phase == GameScript.Phase.GOAL, "Tor nicht gezählt: %s" % [game._scores])
	_check(game._goals[game._split[0][0]] == 1, "Torschütze nicht gezählt")
	_check(game._car.vel.distance_to(before) > 5.0, "Explosion schubst das eigene Auto nicht")
	_tick(game, GameScript.GOAL_PAUSE + 0.1)
	_check(game._phase == GameScript.Phase.KICKOFF and game._kickoff_serial == 2, "kein neuer Anstoß nach dem Tor")
	_check(game._balls[0].pos.distance_to(Vector3(0, BallPhysics.RADIUS + 1.5, 0)) < 0.1, "Ball nicht in der Mitte")
	_check(game._car.pos.is_equal_approx(spot[0]), "Auto nicht zurück am Startplatz")
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	# Eigener Stoß: der Server übernimmt ihn
	game._balls[0].pos = game._car.pos + Vector3(0, BallPhysics.RADIUS, 0) - game._car.basis.z * 2.6
	game._balls[0].vel = Vector3.ZERO
	game._car.vel = -game._car.basis.z * 15.0
	var touches: int = game._touch_count
	game._touch_ball()
	_check(game._touch_count == touches + 1 and game._balls[0].vel.length() > 15.0 and game._last_touch[0] == 1, "eigener Stoß nicht übernommen")
	# Gemeldeter Stoß eines anderen weit weg vom Ball: abgelehnt
	var other: int = game._split[1 - own_team][0]
	var rejected: int = game._touch_rejected
	game._net[other]["pos"] = Vector3(20, 0, 20)
	game._rpc_touch(0, 2, Vector3(20, 2, 20), Vector3(0, 0, 30), Vector3(20, 0, 20), 10.0, 0.05, Vector3(0, 0, 30))
	_check(game._touch_rejected == rejected + 1 and game._touch_count == touches + 1, "Stoß an einem Ball weit weg gewertet")
	# Rempler: der Server schickt dem eigenen Auto die Tempoänderung
	game._net[other]["pos"] = game._car.pos + Vector3(2.0, 0, 0)
	game._net[other]["vel"] = Vector3(-20, 0, 0)
	game._net[1]["pos"] = game._car.pos
	game._net[1]["vel"] = Vector3.ZERO
	game._car.vel = Vector3.ZERO
	var bumps: int = game._bump_count
	game._server_rams(DT)
	_check(game._bump_count == bumps + 1 and game._car.vel.x < -10.0, "Rempler kommt nicht beim Auto an: %s" % game._car.vel)
	# Boostfeld
	game._car.boost = 10.0
	var pad := 0
	game._net[1]["pos"] = game._arena.pads[pad]["pos"]
	game._rpc_pad(pad)
	_check(game._car.boost > 99.0 and game._pad_off[pad] > 0.0, "großes Boostfeld gibt keinen Boost")
	game._car.boost = 10.0
	game._rpc_pad(pad)
	_check(game._car.boost < 11.0, "Boostfeld zweimal hintereinander")
	game._net[1]["pos"] = Vector3(0, 0, 0)
	game._rpc_pad(1)
	_check(game._car.boost < 11.0, "Boostfeld aus der Ferne genommen")
	# Zeit um mit Vorsprung: Sieger
	game._time_left = 0.05
	_tick(game, 0.1)
	_check(_rankings.is_empty() and game.is_ending(), "Ergebnistafel verdeckt sofort das Schlussbild")
	_test_podium(game, 0)
	game.finish_now()
	_check(_rankings.size() == 1 and _rankings[0].size() == 2 and _rankings[0][0] == game._split[0],
			"Sieg nicht gewertet: %s" % [_rankings])
	game.queue_free()
	await _frames(1)


func _test_overtime_and_draw() -> void:
	var four: Array[int] = [1, 2, 3, 4]
	var game := _start(4, Teams.make_teams(four, 2))
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	game._time_left = 0.05
	_tick(game, 0.1)
	_check(game._overtime and game._phase == GameScript.Phase.KICKOFF and game._time_left == GameScript.OVERTIME,
			"keine Verlängerung bei Gleichstand")
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	# Golden Goal: Tor für Team 1, danach sofort Ende
	game._balls[0].pos = Vector3(0, 2, game._arena.length * 0.5 + 3.0)
	_tick(game, DT * 2)
	_check(game._scores == [0, 1], "Golden Goal nicht gezählt")
	_tick(game, GameScript.GOAL_PAUSE + 0.1)
	_test_podium(game, 1)
	game.finish_now()
	_check(_rankings.size() == 1 and _rankings[0][0] == game._split[1], "Golden Goal beendet das Spiel nicht: %s" % [_rankings])
	game.queue_free()
	await _frames(1)
	# Verlängerung ohne Tor: unentschieden, alle teilen Platz 1
	game = _start(2, [])
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	game._time_left = 0.05
	_tick(game, 0.1)
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	game._time_left = 0.05
	_tick(game, 0.1)
	_test_podium(game, -1)
	game.finish_now()
	_check(_rankings.size() == 1 and _rankings[0].size() == 1 and _rankings[0][0].size() == 2, "Unentschieden falsch: %s" % [_rankings])
	game.queue_free()
	await _frames(1)


func _test_leave() -> void:
	var game := _start(3, [])
	_tick(game, GameScript.KICKOFF_TIME + 0.1)
	var lonely: int = 0 if game._split[0].size() == 1 else 1
	game.on_player_left(game._split[lonely][0])
	game.finish_now()
	_check(_rankings.size() == 1 and _rankings[0][0] == game._split[1 - lonely], "Team ohne Spieler: kein Sieg für die anderen")
	_check(not game._cars.has(game._split[lonely][0]), "Auto bleibt nach dem Weggang")
	game.queue_free()
	await _frames(1)


## Kartrennen mit Rammphysik: Der Server erkennt den Rempler aus den Zuständen, das eigene Kart bekommt Schub.
func _test_kart_rams() -> void:
	var game: Minigame = KartScene.instantiate()
	game.info = MinigameRegistry.get_info("kartrennen")
	game.players.append_array([1, 2])
	add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.setup(game.players, [])
	game.start()
	var own: Vector3 = game._pos
	var heading: float = game._heading
	var forward := Vector3(-sin(heading), 0, -cos(heading))
	# Kart 2 fährt mit 22 m/s von hinten auf
	var behind := own - forward * 1.7
	game._store_state(1, [own, heading, 0.0, 0.0, 0, false, 1.0, Vector3.ZERO])
	game._store_state(2, [behind, heading, 22.0, 0.0, 0, false, 1.0, forward * 22.0])
	var speed: float = game._speed
	game._server_rams(DT)
	_check(game._bump_count == 1 and game._speed > speed + 10.0, "Kartrennen: Auffahren schiebt nicht an (%.1f m/s)" % game._speed)
	_check(game._hop_vel > 0.0, "Kartrennen: Rempler ohne Hüpfer")
	# Von der Seite: Rutschen zur Seite statt Tempo
	game._speed = 10.0
	game._knock = Vector2.ZERO
	var right := Vector3(cos(heading), 0, -sin(heading))
	game._rams.clear()
	game._store_state(2, [own + right * 1.7, heading, 0.0, 0.0, 0, false, 2.0, -right * 20.0])
	game._server_rams(DT)
	var knock: Vector2 = game._knock
	_check(game._bump_count == 2 and Vector2(-right.x, -right.z).dot(knock) > 8.0 and absf(game._speed - 10.0) < 3.0,
			"Kartrennen: Seitenrempler schiebt nicht zur Seite (%s, %.1f m/s)" % [knock, game._speed])
	# Ungültiger Zustand (ohne Tempo-Vektor) wird vom Netz abgelehnt
	_check(not game._is_valid_state([own, 0.0, 1.0, 0.0, 0, false, 1.0]), "Kartrennen: alter Zustand ohne Tempo angenommen")
	_check(game._is_valid_state([own, 0.0, 1.0, 0.0, 0, false, 1.0, Vector3.ONE]), "Kartrennen: gültiger Zustand abgelehnt")
	game.queue_free()
	await _frames(1)
