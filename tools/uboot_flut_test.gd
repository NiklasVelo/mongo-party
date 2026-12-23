extends Node
## Test des Minispiels „Leck im U-Boot“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/uboot_flut_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/uboot_flut_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Grundriss (Räume und Gänge, wer wo steht), Countdown, Auslosung (nach Druck, nie
## alle), Balance (1000 Partien gewürfelt), Druck erfährt nur, wer im Raum steht, keine
## Anzeige nennt ihn, die vier Stufen sind an den Anzeichen zu unterscheiden, Ventile (eins je Raum und Runde), Startplätze für 1–12, Level (Mittelstreifen frei, Gang offen, Luken dicht), Ablauf
## einer Runde (Geflutete und Gang raus, Rest weiter), Sieg, alle zugleich raus, Verlassen,
## Zeitablauf und der Bot (läuft in einen Raum).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/uboot_flut/uboot_flut.tscn")
const Game := preload("res://minigames/uboot_flut/uboot_flut.gd")
const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const Valve := preload("res://minigames/uboot_flut/uboot_ventil.gd")
const Bot := preload("res://minigames/uboot_flut/uboot_bot.gd")
const BotLevel := preload("res://core/bot_level.gd")

## So lange wartet _end_finale höchstens auf die Rangliste
const FINALE_WAIT_MSEC := 5000

var _failed := 0
var _checks := 0
var _done: Array[String] = []
var _ranking: Array = []


func _ready() -> void:
	# Host ohne Netzwerk: Spieler 1 ist man selbst.
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, 13):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	GameManager._phase_end_msec = Time.get_ticks_msec() + 10000000
	await _frames(2)
	_test_info()
	_test_layout()
	_test_countdown()
	_test_flood_pick()
	_test_balance()
	_test_caught()
	_test_start_positions()
	_test_win_rule()
	await _test_level()
	await _test_readings()
	await _test_signs()
	await _test_valve()
	await _test_valve_look()
	await _test_round()
	await _test_all_caught()
	await _test_leaving()
	await _test_timeout()
	await _test_bot()
	_test_bot_eye()
	_check(_done.size() == 19, "nicht bis zum Ende gekommen: %s" % [_done])
	print("uboot_flut_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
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


func _start(count: int) -> Game:
	_ranking = []
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("uboot_flut")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _ranking = ranking)
	game.setup(game.players, [])
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


## Figur an eine Stelle stellen (der Server rechnet mit der zuletzt gemeldeten Position).
func _put(game: Game, id: int, pos: Vector3) -> void:
	var avatar := game._avatars.get_avatar(id)
	if avatar.is_local:
		avatar.global_position = pos
		avatar.velocity = Vector3.ZERO
	else:
		avatar.apply_remote(pos, 0.0, "idle")
		game._avatars._latest[id] = [pos, 0.0, "idle", 0.0]


## Spielt den Server bis zum Schließen der Luken vor (Countdown sofort zu Ende).
func _to_closing(game: Game) -> void:
	if game._phase != Game.Phase.COUNTDOWN:
		game._begin_round()
	game._countdown = 0.0
	game._close_hatches()


## Schlussbild vorspulen: Erst danach kommt die Rangliste.
func _end_finale(game: Game) -> void:
	_check(game._finale.is_running() and _ranking.is_empty(), "kein Schlussbild vor der Rangliste")
	await _frames(3)
	game._finale._left = minf(game._finale._left, 0.01)
	# Auf die Rangliste warten statt auf eine feste Zahl Bilder: Ohne Fenster sind drei Bilder oft kürzer als 0,01 s
	var give_up := Time.get_ticks_msec() + FINALE_WAIT_MSEC
	while _ranking.is_empty() and Time.get_ticks_msec() < give_up:
		await _frames(1)


# --- Regeln --------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("uboot_flut")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and not info.supports_teams, "nur solo")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/uboot_flut.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
	_done.append("info")


func _test_layout() -> void:
	_check(Rules.ROOMS.size() == 4, "vier Räume")
	for i in Rules.ROOMS.size():
		_check(Rules.room_at(Rules.room_center(i)) == i, "Mitte von Raum %d" % i)
		_check(Rules.room_at(Rules.room_center(i) + Vector3(Rules.ROOM_LENGTH / 2.0 - 0.1, 0, Rules.ROOM_WIDTH / 2.0 - 0.1)) == i,
				"Ecke von Raum %d" % i)
		if i > 0:
			_check(Rules.room_start(i) > Rules.room_end(i - 1), "Räume %d und %d überlappen" % [i - 1, i])
	for i in Rules.ROOMS.size() - 1:
		var c := Rules.corridor_center(i)
		_check(Rules.room_at(c) == -1 and Rules.in_corridor(c), "Gang %d zählt als Raum" % i)
		_check(Rules.room_at(Vector3(Rules.room_end(i) + 0.05, 0, 0)) == -1, "Lukenöffnung %d zählt als Raum" % i)
		_check(Rules.room_at(Vector3(Rules.room_end(i) - 0.05, 0, 0)) == i, "Rand von Raum %d" % i)
	_check(Rules.room_at(Vector3(Rules.room_start(0) - 1.0, 0, 0)) == -1, "vor dem Bug")
	_check(Rules.room_at(Vector3(0, 0, Rules.ROOM_WIDTH)) == -1, "neben dem Boot")
	_check(absf(Rules.room_start(0) + Rules.room_end(3)) < 0.01, "Boot nicht mittig")
	_done.append("layout")


func _test_countdown() -> void:
	var want := [14.0, 12.0, 10.0, 10.0, 10.0, 10.0, 8.0, 8.0]
	for i in want.size():
		_check(is_equal_approx(Rules.countdown_for(i + 1), want[i]), "Countdown Runde %d: %s" % [i + 1, Rules.countdown_for(i + 1)])
	_check(Rules.countdown_for(40) == 8.0, "Countdown bleibt nicht bei 8 s")
	_done.append("countdown")


func _test_flood_pick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hits := [0, 0, 0, 0]
	var even: Array[int] = [2, 2, 2, 2]
	for r in range(1, 400):
		var flooded := Rules.pick_flooded(r, even, rng)
		_check(flooded.size() == Rules.flood_count(r) and flooded.size() < Rules.ROOMS.size(), "Runde %d: %d Räume" % [r, flooded.size()])
		var once := {}
		for i in flooded:
			_check(i >= 0 and i < Rules.ROOMS.size() and not once.has(i), "Raum %d falsch oder doppelt" % i)
			once[i] = true
			hits[i] += 1
		_check(range(flooded.size() - 1).all(func(k: int) -> bool: return flooded[k] < flooded[k + 1]), "nicht sortiert")
	_check(hits.min() > hits.max() * 0.8, "gleicher Druck, aber ungleich verteilt: %s" % [hits])
	_check([1, 2, 3, 4, 5, 6, 7, 9, 10, 20].map(Rules.flood_count) == [1, 2, 1, 2, 1, 2, 2, 2, 3, 3], "Zahl der Räume je Runde")
	# Je mehr Druck, desto eher: 1/2/4/8 von 15
	hits = [0, 0, 0, 0]
	for k in 3000:
		hits[Rules.pick_flooded(1, [0, 1, 2, 3] as Array[int], rng)[0]] += 1
	for i in 4:
		_check(absf(hits[i] / 3000.0 - Rules.FLOOD_WEIGHTS[i] / 15.0) < 0.03, "Druck %d trifft es %d von 3000 mal" % [i, hits[i]])
	_check(Rules.flooded_text([0, 3]) == "Torpedoraum und Maschinenraum", "Text: " + Rules.flooded_text([0, 3]))
	_check(Rules.ROOMS_IN[2] == "in der Kommandozentrale" and Rules.ROOMS_IN.size() == 4 and Rules.ROOMS_TO.size() == 4, "Räume mit Artikel")
	_done.append("flood_pick")


## 1000 Partien ohne Figuren gewürfelt: Wer auf die Anzeichen achtet (wie der Bot, auch mal verschätzt), überlebt öfter als jemand, der blind
## läuft, aber höchstens doppelt so oft. Keine Partie über 270 s, auch nicht unter lauter Vorsichtigen.
func _test_balance() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for count: int in [4, 8, 12]:
		var wins := [0.0, 0.0] # blind, liest
		var longest := 0.0
		for k in 1000:
			var alive: Array = range(count)
			var result := {}
			var seconds := Game.START_DELAY
			var number := 0
			while true:
				number += 1
				var pressure := Rules.roll_pressure(rng)
				var spot := {}
				for id: int in alive:
					spot[id] = rng.randi_range(0, 3)
					if id % 2 == 1 and pressure[spot[id]] > 0 and rng.randf() < Rules.BOT_VALVE_CHANCE:
						Rules.push_pressure(pressure, spot[id], Rules.neighbors(spot[id])[0])
					var guess := pressure[spot[id]]
					if rng.randf() * 100.0 < Rules.BOT_MISJUDGE:
						guess += 1 if rng.randf() < 0.5 else -1
					if id % 2 == 1 and guess >= Rules.BOT_FLEE_FROM and rng.randf() < Rules.BOT_FLEE_CHANCE:
						spot[id] = (spot[id] + rng.randi_range(1, 3)) % 4
				var flooded := Rules.pick_flooded(number, pressure, rng)
				var dry := alive.filter(func(id: int) -> bool: return not flooded.has(spot[id]))
				seconds += Rules.countdown_for(number) + Game.FLOOD_RISE + Game.FLOOD_HOLD
				result = Rules.resolve_round(alive, dry)
				if result["over"]:
					break
				alive = dry
				seconds += Game.DRAIN_TIME
			longest = maxf(longest, seconds)
			for id: int in result["winners"]:
				wins[id % 2] += 1.0 / result["winners"].size()
		var better: float = wins[1] / wins[0]
		print("Balance zu %d: wer auf die Anzeichen achtet, gewinnt %.2f-mal so oft; längste Partie %.0f s" % [count, better, longest])
		_check(better > 1.1 and better <= 2.0, "zu %d: %.2f-mal so oft" % [count, better])
		_check(longest < 270.0, "zu %d: Partie mit %.0f s" % [count, longest])
	_done.append("balance")


func _test_caught() -> void:
	var positions := {
		1: Rules.room_center(0), 2: Rules.room_center(1), 3: Rules.room_center(2),
		4: Rules.room_center(3), 5: Rules.corridor_center(1), 6: Vector3(0, 0, 50),
	}
	_check(Rules.caught(positions, [1]) == [2, 5, 6], "Raum 1 geflutet: %s" % [Rules.caught(positions, [1])])
	_check(Rules.caught(positions, [0, 3]) == [1, 4, 5, 6], "Räume 0 und 3: %s" % [Rules.caught(positions, [0, 3])])
	_done.append("caught")


func _test_start_positions() -> void:
	for count in range(1, 13):
		var list := Rules.start_positions(count)
		_check(list.size() == count, "%d Startplätze" % count)
		var per_room := [0, 0, 0, 0]
		for i in list.size():
			var room := Rules.room_at(list[i])
			_check(room >= 0, "Startplatz %d bei %d Spielern in keinem Raum" % [i, count])
			_check(absf(list[i].z) < Rules.FREE_HALF_WIDTH - 0.3, "Startplatz %d zu nah an den Möbeln" % i)
			if room >= 0:
				per_room[room] += 1
			for j in i:
				_check(list[i].distance_to(list[j]) >= 1.0, "Startplätze %d und %d zu nah (%d Spieler)" % [j, i, count])
		_check(per_room.max() - per_room.min() <= 1, "%d Spieler ungleich verteilt: %s" % [count, per_room])
	_done.append("start_positions")


func _test_win_rule() -> void:
	_check(Rules.resolve_round([1, 2, 3], [2]) == { "over": true, "winners": [2] }, "einer übrig gewinnt")
	_check(Rules.resolve_round([1, 2, 3], []) == { "over": true, "winners": [1, 2, 3] }, "alle zugleich raus")
	_check(not Rules.resolve_round([1, 2, 3], [1, 3])["over"], "zwei übrig: weiter")
	_check(not Rules.resolve_round([1], [1])["over"], "allein: weiter")
	var s := Rules.scores([1, 2, 3, 4], { 2: 1, 3: 2, 4: 2 }, [1])
	_check(s[1] > s[3] and s[3] == s[4] and s[4] > s[2], "Wertung: %s" % [s])
	_done.append("win_rule")


# --- Level ------------------------------------------------------------------------------

func _test_level() -> void:
	var game := _start(12)
	await _physics(3)
	_check(game._look.hatches.size() == 6, "sechs Luken (%d)" % game._look.hatches.size())
	_check(game._look.waters.size() == 7, "Wasser je Raum und Gang (%d)" % game._look.waters.size())
	_check(game._look.red_lights.size() == 4, "rote Alarmlampe je Raum")
	var space := game.get_world_3d().direct_space_state
	# Mittelstreifen jedes Raums frei, mit Boden
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	for i in Rules.ROOMS.size():
		for dx: float in [-3.7, -2.0, 0.0, 2.0, 3.7]:
			for dz: float in [-1.9, 0.0, 1.9]:
				var pos := Rules.room_center(i) + Vector3(dx, 0, dz)
				query.transform.origin = pos + Vector3.UP * 1.0
				_check(space.intersect_shape(query).is_empty(), "%s: im Weg bei %s" % [Rules.ROOMS[i], pos])
				var down := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 0.5, 1)
				_check(not space.intersect_ray(down).is_empty(), "%s: kein Boden bei %s" % [Rules.ROOMS[i], pos])
	# Luken offen: vom Bug bis zum Heck frei durch; zu: kein Durchkommen
	var along := PhysicsRayQueryParameters3D.create(Rules.room_center(0) + Vector3(0, 1.0, 0), Rules.room_center(3) + Vector3(0, 1.0, 0), 1)
	_check(space.intersect_ray(along).is_empty(), "mit offenen Luken kein Weg durchs Boot")
	query.transform.origin = Rules.corridor_center(1) + Vector3.UP * 1.0
	_check(space.intersect_shape(query).is_empty(), "Gang 1 ist zu eng")
	game._phase = Game.Phase.FLOODING # Luken fahren zu
	game._timer = 100.0
	await _physics(40)
	_check(game._hatch_open == 0.0, "Luken nicht ganz zu")
	for i in Rules.ROOMS.size() - 1:
		var through := PhysicsRayQueryParameters3D.create(Rules.room_center(i) + Vector3(0, 1.0, 0),
				Rules.room_center(i + 1) + Vector3(0, 1.0, 0), 1)
		_check(not space.intersect_ray(through).is_empty(), "Luken zu, aber Gang %d offen" % i)
	# Rundum dicht: Strahlen aus der Mitte nach allen Seiten treffen eine Wand
	for i in Rules.ROOMS.size():
		for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
			var from := Rules.room_center(i) + Vector3(0, 1.0, 0)
			var ray := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1)
			_check(not space.intersect_ray(ray).is_empty(), "%s: nach %s offen" % [Rules.ROOMS[i], dir])
	await _stop(game)
	_done.append("level")


# --- Ablauf -----------------------------------------------------------------------------

## Der Server meldet den Druck nur für den Raum, in dem jemand steht. (Übers echte Netz prüft es uboot_flut_lauf.sh.)
func _test_readings() -> void:
	var game := _start(5)
	game._begin_round()
	game._pressure = [3, 1, 2, 0] as Array[int]
	_put(game, 1, Rules.room_center(0))
	_put(game, 2, Rules.room_center(1))
	_put(game, 3, Rules.room_center(1) + Vector3(1, 0, 0))
	_put(game, 4, Rules.corridor_center(1))
	_put(game, 5, Rules.room_center(3))
	await _physics(2)
	_check(game._told == { 1: [0, 3, false], 2: [1, 1, false], 3: [1, 1, false], 4: [-1, 0, false], 5: [3, 0, false] },
			"gemeldet: %s" % [game._told])
	_check(game.reading(0) == 3, "eigener Raum nicht ablesbar")
	_check(game._revealed.is_empty(), "Auflösung schon vor dem Schließen: %s" % [game._revealed])
	for i in [1, 2, 3]:
		_check(game.reading(i) == -1 and not game.can_turn(i), "Raum %d von außen ablesbar" % i)
	# In den Nachbarraum: Zu wissen ist nur, was dort los ist
	_put(game, 1, Rules.room_center(1))
	await _physics(2)
	_check(game.reading(1) == 1 and game.reading(0) == -1, "Wechsel: Raum %d, Druck %d" % [game._live_room, game._live_pressure])
	game._pressure[0] = 0
	await _physics(2)
	_check(game._live_room == 1 and game._live_pressure == 1, "Änderung im verlassenen Raum kommt trotzdem an")
	_put(game, 1, Rules.corridor_center(0))
	await _physics(2)
	_check(game.reading(1) == -1 and game._live_room == -1, "im Gang noch ablesbar")
	# Ausgeschiedene erfahren nichts mehr
	game._eliminate([2] as Array[int])
	game._told.clear()
	await _physics(2)
	_check(not game._told.has(2), "Ausgeschiedener bekommt weiter den Druck")
	await _stop(game)
	_done.append("readings")


## Alles, was gerade irgendwo geschrieben oder in der Anzeige gezeichnet wird.
func _written(game: Game) -> Array:
	var result: Array = [game._boat._state.duplicate(true)]
	for label in game.find_children("*", "Label", true, false):
		result.append(label.text)
	for label in game.find_children("*", "Label3D", true, false):
		result.append(label.text)
	return result


func _sign(game: Game, list: Array[ShaderMaterial], room: int, what: StringName) -> float:
	return list[room].get_shader_parameter(what)


## Keine Anzeige verrät den Druck, solange die Luken offen sind; die Anzeichen im Raum unterscheiden alle vier Stufen.
func _test_signs() -> void:
	var game := _start(3)
	game._begin_round()
	game._countdown = 12.5
	_put(game, 2, Rules.room_center(2))
	_put(game, 3, Rules.room_center(3))
	var words: Array = []
	var signs: Array = []
	var leak := game._leak
	for at_valve: bool in [false, true]:
		var spot := Rules.valve_position(1, 2) * Vector3(1, 0, 1) - Vector3(0.8, 0, 0) if at_valve else Rules.room_center(1)
		words.clear()
		for level in 4:
			game._pressure.assign([3, level, 3, 3])
			_put(game, 1, Rules.corridor_center(0))
			await _physics(2)
			_put(game, 1, spot)
			for step in 100:
				await get_tree().physics_frame
				await get_tree().process_frame
				if leak._shown[1] == float(level) and not leak._entering:
					break
			game._note_left = 0.0
			game._countdown = 12.5
			game._update_hud()
			words.append(_written(game))
			if not at_valve:
				signs.append([_sign(game, leak._puddles, 1, &"wet"), _sign(game, leak._rills, 1, &"flow"), leak.BULGE[level],
						leak._drops[1].emitting, leak._jets[1].all(func(jet: CPUParticles3D) -> bool: return jet.emitting)])
			for other: int in [0, 2, 3]:
				_check(_sign(game, leak._puddles, other, &"wet") == 0.0 and not leak._drops[other].emitting, "Stufe von Raum %d von außen zu sehen" % other)
				_check(leak._goal[other] == 0, "Druck von Raum %d liegt schon beim Client" % other)
		# Weg vom Ventil sehen alle vier gleich aus; am Ventil darf nur „nichts zu schieben“ (0) anders lauten
		for level in range(1 if at_valve else 0, 4):
			_check(words[level] == words[3], "Text verrät Druck %d: %s" % [level, words[level]])
	_check(game._boat._state["pressure"] == [], "Bootsschnitt zeigt den Druck schon vor dem Schließen")
	for level in range(1, 4):
		_check(signs[level][0] > signs[level - 1][0] + 0.15, "Pfützen: Stufe %d nicht nasser als %d (%s)" % [level, level - 1, signs])
	_check(signs.map(func(s: Array) -> bool: return s[3]) == [false, true, true, true], "Tropfen ab Stufe 1: %s" % [signs])
	_check(signs[1][1] == 0.0 and signs[2][1] > 0.3 and signs[3][1] > signs[2][1] + 0.3, "Rinnsale ab Stufe 2: %s" % [signs])
	_check(signs.map(func(s: Array) -> bool: return s[4]) == [false, false, false, true], "Strahl nur bei Stufe 3: %s" % [signs])
	# Dunst vor den anderen Räumen; mit den Luken kommt die Auflösung
	for step in 60:
		await get_tree().process_frame
		if leak._haze[3] == 1.0:
			break
	_check(leak._haze[1] == 0.0 and leak._haze[3] > 0.0, "Dunst: %s" % [leak._haze])
	game._pressure.assign([1, 2, 3, 0])
	_to_closing(game)
	game._update_hud()
	_check(game._boat._state["pressure"] == [1, 2, 3, 0] and leak._goal == [1, 2, 3, 0], "keine Auflösung nach dem Schließen")
	game._on_drain()
	game._begin_round()
	game._update_hud()
	_check(game._boat._state["pressure"] == [] and leak._goal == [0, 0, 0, 0], "Auflösung bleibt in der neuen Runde stehen")
	await _stop(game)
	_done.append("signs")


## Was man am Ventil sieht: wohin es geht, wie das Wasser läuft, und dass es nicht (mehr) geht.
func _test_valve_look() -> void:
	var game := _start(2)
	for room in 4:
		for to in Rules.neighbors(room):
			var valve := game._leak.valve(room, to)
			var box: AABB = valve.get_child(0).mesh.get_aabb()
			_check(box.position.x < Rules.room_end(mini(room, to)) and box.end.x > Rules.room_start(maxi(room, to)), "Rohr %d>%d endet nicht im Nachbarraum" % [room, to])
			_check(valve._sign.text.contains(Rules.ROOMS_TO[to].to_upper()), "Schild %d>%d: %s" % [room, to, valve._sign.text])
	game._begin_round()
	game._pressure = [2, 0, 1, 0] as Array[int]
	var valve := game._leak.valve(0, 1)
	_check(valve.state == Valve.State.AWAY, "Ventil verrät sich, bevor man im Raum ist")
	_put(game, 2, Rules.room_center(3))
	_put(game, 1, Rules.valve_position(0, 1) * Vector3(1, 0, 1) - Vector3(0.8, 0, 0))
	await _physics(3)
	_check(valve.state == Valve.State.READY and game._hint_label.text.contains(Rules.ROOMS_TO[1]), "vor dem Drehen: %s" % game._hint_label.text)
	game._seen_turning[1] = [0, 1]
	valve.turn()
	valve._process(1.0)
	_check(is_equal_approx(valve.share, 1.0 / Rules.VALVE_TIME), "Wasser läuft beim Drehen nicht durchs Rohr (%.2f)" % valve.share)
	game._seen_turning.clear()
	valve._process(1.0)
	_check(valve.share == 0.0, "Wasser läuft beim Loslassen nicht zurück")
	# Fertig: Klartext ohne Zahl, Sperrbalken, die Anzeichen gehen langsam zurück
	for step in 100:
		await get_tree().process_frame
		if game._leak._shown[0] == 2.0 and not game._leak._entering:
			break
	game._turning[1] = [0, 1, Rules.VALVE_TIME]
	await _physics(2)
	_check(valve.state == Valve.State.USED and valve._lock.scale.x == 1.0 and valve._sign.text == "SCHON BENUTZT", "Ventil nicht als benutzt zu erkennen")
	_check(game._hint_label.text.contains("Du hast Druck") and game._hint_label.text.contains(Rules.ROOMS_TO[1]), "Meldung: " + game._hint_label.text)
	_check(RegEx.create_from_string("[0-9]").search(game._hint_label.text) == null, "Zahl in der Meldung: " + game._hint_label.text)
	_check(game._leak._goal[0] == 1 and game._leak._shown[0] > 1.0, "Anzeichen springen, statt schwächer zu werden")
	game._note_left = 0.0
	game._update_hud()
	_check(game._hint_label.text.contains("benutzt"), "benutztes Ventil: " + game._hint_label.text)
	# Nebenan ist der Druck jetzt zu sehen; im trockenen Raum sagt das Ventil erst direkt davor, dass nichts zu schieben ist
	_put(game, 1, Rules.room_center(3))
	await _physics(3)
	_check(game._leak.valve(3, 2).state == Valve.State.READY, "leeres Ventil ist schon von Weitem zu erkennen")
	_put(game, 1, Rules.valve_position(3, 2) * Vector3(1, 0, 1) + Vector3(0.8, 0, 0))
	await _physics(3)
	_check(game._leak.valve(3, 2).state == Valve.State.EMPTY and game._hint_label.text.contains("nichts zu schieben"), "leeres Ventil: " + game._hint_label.text)
	game._pressure[3] = 1
	await _physics(3)
	_check(game._leak.valve(3, 2).state == Valve.State.READY and game._hint_label.text.contains("Von nebenan"), "Druck von nebenan: " + game._hint_label.text)
	game._begin_round()
	_check(valve.state == Valve.State.AWAY and valve.share == 0.0, "neue Runde: Ventil nicht zurückgesetzt")
	await _stop(game)
	_done.append("valve_look")


## Bots schätzen nur mit den Augen: ab und zu eine Stufe daneben, starke seltener als schwache.
func _test_bot_eye() -> void:
	var wrong: Array[int] = []
	for level in 3:
		BotLevel._level = level
		var bot := Bot.new()
		bot.rng.seed = 3
		var misses := 0
		for k in 2000:
			var room := Room.new()
			room.pressure = k % 4
			bot._look_around(0, room)
			var off: int = absi(bot._guess[0] - room.pressure)
			_check(off <= 1 and bot._guess[0] >= 0 and bot._guess[0] <= Rules.MAX_PRESSURE, "Bot schätzt %d statt %d" % [bot._guess[0], room.pressure])
			misses += int(off > 0)
		wrong.append(misses)
	BotLevel._level = -1
	_check(wrong[0] > wrong[1] and wrong[1] > wrong[2] and wrong[2] > 40 and wrong[0] < 700, "Bots verschätzen sich leicht/mittel/schwer: %s von 2000" % [wrong])
	_done.append("bot_eye")


class Room extends RefCounted:
	var pressure := 0

	func reading(_room: int) -> int:
		return pressure


func _test_valve() -> void:
	for room in 4:
		for to in Rules.neighbors(room):
			var spot := Rules.valve_position(room, to)
			_check(Rules.room_at(spot) == room and Rules.valve_at(spot) == to, "Ventil %d nach %d" % [room, to])
		_check(Rules.valve_at(Rules.room_center(room)) == -1, "Ventil in der Raummitte")
	var game := _start(3)
	game._begin_round()
	game._pressure = [2, 3, 1, 0] as Array[int]
	var near := func(room: int, to: int) -> Vector3:
		return Rules.valve_position(room, to) * Vector3(1, 0, 1) - Vector3(signf(to - room) * 0.8, 0, 0)
	_put(game, 1, near.call(0, 1))
	_put(game, 2, Rules.room_center(3))
	_put(game, 3, near.call(2, 3))
	await _physics(2)
	game._rpc_valve(1) # Absender ist die eigene Figur
	_check(game._turning.has(1), "Drehen beginnt nicht")
	await _physics(30)
	_check(game._pressure[0] == 2, "Ventil wirkt sofort")
	game._rpc_valve(-1)
	_check(game._turning.is_empty() and game._pressure[0] == 2, "Loslassen bricht nicht ab")
	game._rpc_valve(1)
	await _physics(int(Rules.VALVE_TIME * 60.0) + 5)
	_check(game._pressure == [1, 3, 1, 0], "0 nach 1 geschoben, 1 war schon voll: %s" % [game._pressure])
	_check(game._valve_used[0] and game.reading(0) == 1, "eigener Raum zeigt den neuen Druck nicht")
	game._rpc_valve(1)
	_check(game._turning.is_empty(), "zweites Mal im selben Raum")
	_check(not game.can_turn(0), "Anzeige bietet das Ventil noch an")
	# Falsches Ventil, zu weit weg, kein Druck
	_check(not game._may_turn(3, 2, 1) and game._may_turn(3, 2, 3), "Ventil nach der falschen Seite")
	_check(not game._may_turn(2, 3, 2), "aus der Raummitte ohne Druck gedreht")
	# Weglaufen bricht ab; ein anderer drückt etwas in den Raum, in dem man steht
	game._turning[3] = [2, 3, 0.0]
	_put(game, 3, Rules.room_center(2))
	await _physics(2)
	_check(not game._turning.has(3), "dreht aus der Ferne weiter")
	_put(game, 1, Rules.room_center(3))
	_put(game, 3, near.call(2, 3))
	await _physics(2)
	game._turning[3] = [2, 3, Rules.VALVE_TIME - 0.05]
	await _physics(8)
	_check(game._pressure == [1, 3, 0, 1] and game.reading(3) == 1, "Druck von nebenan kommt nicht an: %s" % [game._pressure])
	game._begin_round()
	_check(not game._valve_used[0] and game._revealed.is_empty(), "neue Runde: Ventile und Wissen nicht zurückgesetzt")
	await _stop(game)
	_done.append("valve")


func _test_round() -> void:
	var game := _start(6)
	game._begin_round()
	_check(game._phase == Game.Phase.COUNTDOWN and is_equal_approx(game._countdown, Rules.COUNTDOWN_FIRST), "erste Runde mit 14 s")
	# Runde 1 flutet genau einen Raum; wir legen ihn über die Saat fest und stellen die Spieler hin
	game._rng.seed = 99
	var probe := RandomNumberGenerator.new()
	probe.seed = 99
	var flooded := Rules.pick_flooded(1, game._pressure, probe)
	var wet: int = flooded[0]
	var dry := (wet + 1) % 4
	_put(game, 1, Rules.room_center(dry))
	_put(game, 2, Rules.room_center(dry) + Vector3(1, 0, 1))
	_put(game, 3, Rules.room_center(wet))
	_put(game, 4, Rules.corridor_center(1))
	_put(game, 5, Rules.room_center((wet + 2) % 4))
	_put(game, 6, Rules.room_center((wet + 3) % 4))
	game._countdown = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.FLOODING, "Luken gehen nicht zu")
	_check(game._flooded == flooded, "andere Räume geflutet: %s statt %s" % [game._flooded, flooded])
	_check(game._revealed.size() == 4, "nach dem Schließen sieht man nicht überall den Druck")
	_check(game._alive == [1, 2, 5, 6], "Übrige: %s" % [game._alive])
	_check(game._out_round.get(3) == 1 and game._out_round.get(4) == 1, "Raus in Runde 1: %s" % [game._out_round])
	# Wasser steigt im gefluteten Raum und in den Gängen, nicht in den trockenen
	await _physics(30)
	_check(game._water_level[wet] > 0.2, "Wasser steigt nicht")
	_check(game._center_label.text == "Wasser %s!" % Rules.ROOMS_IN[wet], "Meldung: " + game._center_label.text)
	_check(game._water_level[dry] == 0.0, "trockener Raum läuft voll")
	_check(game._water_level[4] > 0.2, "Gang läuft nicht voll")
	_check(game._hatch_open < 0.5, "Luken bleiben offen")
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.DRAINING, "Lenzpumpen fehlen")
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.COUNTDOWN and game._round == 2, "Runde 2 beginnt nicht")
	_check(game._countdown <= 12.0 and game._countdown > 11.5, "Runde 2 mit 12 s")
	# Runde 2: zwei Räume. Nur Spieler 1 in einem trockenen Raum -> er gewinnt
	probe.seed = 5
	game._rng.seed = 5
	flooded = Rules.pick_flooded(2, game._pressure, probe)
	_check(flooded.size() == 2, "Runde 2 flutet zwei Räume")
	var safe := -1
	for i in 4:
		if not flooded.has(i):
			safe = i
			break
	_put(game, 1, Rules.room_center(safe))
	_put(game, 2, Rules.room_center(flooded[0]))
	_put(game, 5, Rules.room_center(flooded[1]))
	_put(game, 6, Rules.corridor_center(0))
	game._countdown = 0.0
	await _physics(2)
	game._timer = 1.0
	await _physics(2)
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.OVER, "Spiel endet nicht mit einem Übrigen")
	await _end_finale(game)
	_check(_ranking.size() == 3 and _ranking[0] == [1], "Rangliste: %s" % [_ranking])
	if _ranking.size() == 3:
		var second: Array = _ranking[1].duplicate()
		second.sort()
		_check(second == [2, 5, 6], "Platz 2 teilen die aus Runde 2: %s" % [second])
	await _stop(game)
	_done.append("round")


## Erwischt es alle Übrigen zugleich, gewinnen sie gemeinsam.
func _test_all_caught() -> void:
	var game := _start(3)
	game._begin_round()
	for id in [1, 2, 3]:
		_put(game, id, Rules.corridor_center(id - 1))
	game._countdown = 0.0
	await _physics(2)
	game._timer = 1.0
	await _physics(2)
	_check(game._alive.is_empty(), "im Gang überlebt")
	game._timer = 0.0
	await _physics(2)
	_check(range(1, 4).all(func(id: int) -> bool: return game._avatars.get_avatar(id).visible), "gemeinsame Sieger sind unsichtbar")
	await _end_finale(game)
	_check(_ranking.size() == 1 and _ranking[0].size() == 3, "alle drei teilen Platz 1: %s" % [_ranking])
	await _stop(game)
	_done.append("all_caught")


## Clients bekommen nur _rpc_drain: Die Luken müssen dort schon 0,45 s vor der nächsten Runde aufgehen.
func _check_client_hatches(game: Game) -> void:
	game._running = true
	game._ending = true # kein Server-Takt, wie auf einem Client
	game._hatch_open = 0.0
	game._on_drain()
	await _physics(int((Game.DRAIN_TIME - Game.HATCH_TIME) * 60.0) - 6)
	_check(game._hatch_open == 0.0, "Luken gehen zu früh auf")
	await _physics(20)
	_check(game._hatch_open > 0.2, "Luken gehen beim Client erst mit der neuen Runde auf")
	game._ending = false


func _test_leaving() -> void:
	var game := _start(3)
	game._begin_round()
	await _check_client_hatches(game)
	game._begin_round()
	game.on_player_left(2)
	_check(not game._alive.has(2) and game._phase == Game.Phase.COUNTDOWN, "Verlassen eines von dreien")
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_check(game._phase == Game.Phase.OVER, "nur noch einer da, Spiel endet nicht")
	await _end_finale(game)
	_check(not _ranking.is_empty() and _ranking[0] == [1], "Übriger gewinnt: %s" % [_ranking])
	NetworkManager.players[3] = { "name": "Spieler 3", "color": 2, "ready": true, "order": 3, "cosmetics": {} }
	await _stop(game)
	_done.append("leaving")


func _test_timeout() -> void:
	var game := _start(4)
	game._begin_round()
	game._out_round[4] = 1
	game._alive.erase(4)
	game.force_finish()
	_check(_ranking.size() == 2 and _ranking[0].size() == 3 and _ranking[1] == [4], "Zeitablauf: %s" % [_ranking])
	await _stop(game)
	_done.append("timeout")


## Der Bot wählt einen Raum, läuft hin (auch durch die Gänge), schaut sich dort um und entscheidet nur damit.
func _test_bot() -> void:
	var game := _start(2)
	var own := game._avatars.local_avatar
	own.set_physics_process(false) # der Test läuft selbst
	var bot := game._bot
	var fled := 0
	var turned := 0
	var stayed := 0
	for attempt in 40:
		bot.rng.seed = attempt * 13 + 1
		bot.reset()
		var level: int = [3, 0, 2, 1][attempt % 4]
		own.global_position = Rules.room_center(attempt % 4) + Vector3(0, 0.05, 1.5)
		game._begin_round()
		game._pressure.fill(level)
		game._send_readings()
		var first := -1
		var valve := false
		for step in 900:
			game._send_readings()
			var dir: Vector2 = bot.think(own.global_position, 1.0 / 60.0, game, 14.0 - step / 60.0)
			if first < 0:
				first = bot.room
			if bot.valve >= 0 and dir == Vector2.ZERO and bot.wait <= 0.0 and Rules.valve_at(own.global_position) == bot.valve and not valve:
				valve = true
				game._valve_used[bot.room] = true # so gut wie gedreht
				Rules.push_pressure(game._pressure, bot.room, bot.valve)
			own.global_position += Vector3(dir.x, 0, dir.y) * 6.0 / 60.0
			if Rules.room_at(own.global_position) < 0 and not Rules.in_corridor(own.global_position):
				_check(false, "Bot läuft durch eine Wand bei %s" % own.global_position)
				break
		_check(Rules.room_at(own.global_position) == bot.room, "Bot (%d) kommt nicht in %s (steht bei %s)" % [attempt, Rules.ROOMS[bot.room], own.global_position])
		_check(absf(own.global_position.z) < Rules.FREE_HALF_WIDTH, "Bot läuft in die Möbel")
		turned += int(valve)
		if bot.room != first:
			fled += 1
			_check(level >= Rules.BOT_FLEE_FROM - 1, "Bot flieht vor Druck %d" % level) # 1 hält er manchmal für 2
		elif level >= Rules.BOT_FLEE_FROM:
			stayed += 1
	_check(turned >= 2 and turned <= 14, "Bots drehen %d von 40 mal am Ventil" % turned)
	_check(fled == 0 or fled > stayed, "Bots bleiben zu oft bei hohem Druck (%d gewechselt, %d geblieben)" % [fled, stayed])
	game._countdown = 0.0
	game._close_hatches()
	_check(game._bot_brain(own.global_position) == Vector2.ZERO, "Bot läuft nach dem Schließen weiter")
	await _stop(game)
	_done.append("bot")
