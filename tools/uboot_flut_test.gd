extends Node
## Test des Minispiels „Leck im U-Boot“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/uboot_flut_test.tscn
## Endet mit 0 (alles gut) oder 1. Der Weg über das echte Netz: tools/uboot_flut_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Grundriss (Räume und Gänge, wer wo steht), Countdown, Auslosung (eins/zwei,
## nie alle), Startplätze für 1–12, Level (Mittelstreifen frei, Gang offen, Luken dicht), Ablauf
## einer Runde (Geflutete und Gang raus, Rest weiter), Sieg, alle zugleich raus, Verlassen,
## Zeitablauf und der Bot (läuft in einen Raum).

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/uboot_flut/uboot_flut.tscn")
const Game := preload("res://minigames/uboot_flut/uboot_flut.gd")
const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")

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
	await _frames(2)
	_test_info()
	_test_layout()
	_test_countdown()
	_test_flood_pick()
	_test_caught()
	_test_start_positions()
	_test_win_rule()
	await _test_level()
	await _test_round()
	await _test_all_caught()
	await _test_leaving()
	await _test_timeout()
	await _test_bot()
	_check(_done.size() == 13, "nicht bis zum Ende gekommen: %s" % [_done])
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
	_check(Rules.countdown_for(1) > Rules.countdown_for(2), "erste Runde länger")
	_check(is_equal_approx(Rules.countdown_for(2), 15.0) and is_equal_approx(Rules.countdown_for(5), 15.0), "danach 15 s")
	for r in range(1, 40):
		_check(Rules.countdown_for(r) >= 10.0 and Rules.countdown_for(r + 1) <= Rules.countdown_for(r), "Countdown Runde %d" % r)
	_done.append("countdown")


func _test_flood_pick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := {}
	for r in range(1, 400):
		var flooded := Rules.pick_flooded(r, rng)
		_check(flooded.size() == (2 if r % 2 == 0 else 1), "Runde %d: %d Räume" % [r, flooded.size()])
		_check(flooded.size() < Rules.ROOMS.size(), "Runde %d: alle geflutet" % r)
		var sorted := flooded.duplicate()
		sorted.sort()
		_check(flooded == sorted, "nicht sortiert")
		for i in flooded:
			_check(i >= 0 and i < Rules.ROOMS.size(), "Raum %d gibt es nicht" % i)
			seen[i] = seen.get(i, 0) + 1
		if flooded.size() == 2:
			_check(flooded[0] != flooded[1], "derselbe Raum doppelt")
	for i in Rules.ROOMS.size():
		_check(seen.get(i, 0) > 100, "Raum %d kommt zu selten dran (%d)" % [i, seen.get(i, 0)])
	_check(Rules.flooded_text([0, 3]) == "Torpedoraum und Maschinenraum", "Text: " + Rules.flooded_text([0, 3]))
	_done.append("flood_pick")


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

func _test_round() -> void:
	var game := _start(6)
	game._begin_round()
	_check(game._phase == Game.Phase.COUNTDOWN and is_equal_approx(game._countdown, Rules.COUNTDOWN_FIRST), "erste Runde mit 20 s")
	# Runde 1 flutet genau einen Raum; wir legen ihn über die Saat fest und stellen die Spieler hin
	game._rng.seed = 99
	var probe := RandomNumberGenerator.new()
	probe.seed = 99
	var flooded := Rules.pick_flooded(1, probe)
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
	_check(game._alive == [1, 2, 5, 6], "Übrige: %s" % [game._alive])
	_check(game._out_round.get(3) == 1 and game._out_round.get(4) == 1, "Raus in Runde 1: %s" % [game._out_round])
	# Wasser steigt im gefluteten Raum und in den Gängen, nicht in den trockenen
	await _physics(30)
	_check(game._water_level[wet] > 0.2, "Wasser steigt nicht")
	_check(game._water_level[dry] == 0.0, "trockener Raum läuft voll")
	_check(game._water_level[4] > 0.2, "Gang läuft nicht voll")
	_check(game._hatch_open < 0.5, "Luken bleiben offen")
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.DRAINING, "Lenzpumpen fehlen")
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.COUNTDOWN and game._round == 2, "Runde 2 beginnt nicht")
	_check(is_equal_approx(game._countdown, 15.0) or game._countdown < 15.0 and game._countdown > 14.5, "Runde 2 mit 15 s")
	# Runde 2: zwei Räume. Nur Spieler 1 in einem trockenen Raum -> er gewinnt
	probe.seed = 5
	game._rng.seed = 5
	flooded = Rules.pick_flooded(2, probe)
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
	game._timer = 0.0
	await _physics(2)
	_check(game._phase == Game.Phase.OVER, "Spiel endet nicht mit einem Übrigen")
	await get_tree().create_timer(Game.END_DELAY + 0.3).timeout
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
	_check(game._alive.is_empty(), "im Gang überlebt")
	game._timer = 0.0
	await _physics(2)
	await get_tree().create_timer(Game.END_DELAY + 0.3).timeout
	_check(_ranking.size() == 1 and _ranking[0].size() == 3, "alle drei teilen Platz 1: %s" % [_ranking])
	await _stop(game)
	_done.append("all_caught")


func _test_leaving() -> void:
	var game := _start(3)
	game._begin_round()
	game.on_player_left(2)
	_check(not game._alive.has(2) and game._phase == Game.Phase.COUNTDOWN, "Verlassen eines von dreien")
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_check(game._phase == Game.Phase.OVER, "nur noch einer da, Spiel endet nicht")
	await get_tree().create_timer(Game.END_DELAY + 0.3).timeout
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


## Der Bot wählt einen Raum und läuft hin, auch durch die Gänge.
func _test_bot() -> void:
	var game := _start(2)
	game._begin_round()
	var own := game._avatars.local_avatar
	var reached := 0
	for attempt in 6:
		game._bot_room = -1
		game._bot_rng.seed = attempt * 13 + 1
		var start := Rules.room_center(attempt % 4) + Vector3(0, 0.05, 1.5)
		own.global_position = start
		var target := -1
		for step in 900: # bis zu 15 s
			var dir: Vector2 = game._bot_brain(own.global_position)
			target = game._bot_room
			own.global_position += Vector3(dir.x, 0, dir.y) * 6.0 / 60.0
			if Rules.room_at(own.global_position) < 0 and not Rules.in_corridor(own.global_position):
				_check(false, "Bot läuft durch eine Wand bei %s" % own.global_position)
				break
			if Rules.room_at(own.global_position) == target and game._bot_wait <= 0.0 and dir == Vector2.ZERO:
				break
		if Rules.room_at(own.global_position) == target:
			reached += 1
		else:
			_check(false, "Bot kommt nicht in %s (steht bei %s)" % [Rules.ROOMS[target], own.global_position])
		_check(absf(own.global_position.z) < Rules.FREE_HALF_WIDTH, "Bot läuft in die Möbel")
	_check(reached == 6, "Bot erreicht seinen Raum nur %d von 6 mal" % reached)
	game._countdown = 0.0
	game._close_hatches()
	_check(game._bot_brain(own.global_position) == Vector2.ZERO, "Bot läuft nach dem Schließen weiter")
	await _stop(game)
	_done.append("bot")
