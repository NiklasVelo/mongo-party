extends Node
## Test des Minispiels „Schleuder-Mongos“ ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/schleuder_mongos_test.tscn
## Endet mit 0 (alles gut) oder 1. Über das echte Netz: tools/schleuder_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS]]
## Geprüft: Anmeldung, Bauwerke (gleich bei gleicher Saat, Pokale, nichts überlappt), Zielhilfe und
## Bot-Rechnung, Bauwerke stehen von selbst (Physik), Schüsse und ihre Grenzen, Treffer und Punkte,
## Bonus (weniger Schüsse schlagen mehr Trümmer), TNT, Abgleich beim Client, alle 15 Level und der Rundenplan, eine ganze Partie mit Bots bis zur Rangliste, Mondschwerkraft,
## Verlassen (auch die Teamsumme der Tafel), Rekordgrenze, Zeitablauf, 12 Spieler und der Überblick über alle Bahnen in der Auswertung.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/schleuder_mongos/schleuder_mongos.tscn")
const Game := preload("res://minigames/schleuder_mongos/schleuder_mongos.gd")
const Rules := preload("res://minigames/schleuder_mongos/schleuder_rules.gd")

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
	GameManager.round_seed = 2128
	# Physik dreimal so schnell vorspulen. Die Schritte bleiben 1/60 s lang wie im Spiel: time_scale allein
	# verlängert jeden Schritt (3/60 s), dann stürzen die leichten Eistürme des Gletschers von selbst ein.
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	await _frames(2)
	_test_info()
	_test_forts()
	_test_aim()
	_test_bonus_rules()
	_test_record_limit()
	await _test_standing()
	await _test_shots()
	await _test_bonus()
	await _test_tnt()
	_test_client_states()
	await _test_full_game()
	await _test_moon()
	await _test_leaving()
	await _test_team_sum()
	await _test_timeout()
	await _test_twelve()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	_check(_done.size() == 16, "nicht bis zum Ende gekommen: %s" % [_done])
	print("schleuder_mongos_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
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


func _start(count: int, mutation := "", teams := []) -> Game:
	_ranking = []
	_finished_count = 0
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("schleuder_mongos")
	game.mutation = mutation
	game.teams = teams
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void:
		_ranking = ranking
		_finished_count += 1)
	game.setup(game.players, teams)
	await _physics(30) # wie im Intro: alles setzt sich
	game.start()
	return game


func _stop(game: Game) -> void:
	game.queue_free()
	await _frames(2)


## Lässt die Partie bis zur Auswertung laufen (über alle Karten und die Pausen dazwischen);
## each_stage läuft in jedem Schritt, in dem gespielt wird (z. B. Schüsse oder Zeit auf 0 setzen).
func _run_to_over(game: Game, each_step: Callable, max_steps := 2400) -> void:
	for i in max_steps:
		if game._phase == Game.Phase.OVER:
			return
		if game._phase == Game.Phase.PLAYING:
			each_step.call()
		await get_tree().physics_frame


## Wartet, bis die Karte stage gespielt wird (nach der Pause beim Kartenwechsel).
func _wait_stage(game: Game, stage: int, max_steps := 1200) -> void:
	for i in max_steps:
		if game._stage == stage and game._phase == Game.Phase.PLAYING:
			return
		await get_tree().physics_frame


## Wartet, bis keine Figur mehr fliegt (höchstens max Physikschritte).
func _wait_landed(game: Game, max_steps := 900) -> void:
	for i in max_steps:
		if not game._flying.values().has(true):
			return
		await get_tree().physics_frame


func _knocked_count(game: Game, id: int) -> int:
	return game._down[id].count(true)


## In der Auswertung zeigt die Kamera alle Bahnen (Überblick): Schleuder und Bauwerk jeder Bahn im Bild.
func _check_overview(game: Game) -> void:
	game._update_hud()
	_check(game._view == -1 and game._view_label.text == "Alle Bahnen", "Auswertung beginnt mit dem Überblick")
	game._place_camera(true)
	var size := Vector2(game.get_viewport().get_visible_rect().size)
	var outside: Array = []
	for id: int in game.players:
		_check(game._lanes[id][0].visible, "Überblick: Bahn %d sichtbar" % id)
		var z := game._display_z(id)
		for point: Vector3 in [Vector3(-1.5, 0.0, z), Vector3(Rules.FORT_X + 10.0, 0.0, z), Vector3(Rules.FORT_X, 6.0, z)]:
			var screen := game._camera.unproject_position(point)
			if game._camera.is_position_behind(point) or not Rect2(Vector2.ZERO, size).has_point(screen):
				outside.append([id, point])
	_check(outside.is_empty(), "Überblick (%d Bahnen): alles im Bild, außerhalb: %s" % [game.players.size(), outside])
	_check(game._board.title == "Punkte (Pokale)", "Ergebnis statt Punkteliste")


# --- Regeln --------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("schleuder_mongos")
	_check(info != null, "nicht angemeldet")
	if info:
		_check(info.supports_solo and info.supports_teams, "solo und Team")
		_check(info.min_players == 2 and info.max_players == 12, "2 bis 12 Spieler")
		_check(info.get_preview() != null, "Menübild fehlt (assets/modi/schleuder_mongos.webp)")
		_check(info.description.length() < 200, "Beschreibung zu lang")
		_check(info.get_mutation("mondschwerkraft") != null, "Mutation Mondschwerkraft fehlt")
		_check(info.max_duration > Rules.STAGES * (Rules.PLAY_TIME + Rules.FLIGHT_MAX + Game.SETTLE_TIME) \
				+ (Rules.STAGES - 1) * Rules.STAGE_PAUSE + Game.END_DELAY + 5.0, "Zeitlimit zu knapp")
		_check(info.record == MinigameInfo.Record.HIGHEST, "Rekord: Punkte")
	_done.append("info")


## Alle 15 Level: 4 bis 5 Pokale, weit genug verteilt, nichts überlappt, alles auf der Bahn; jedes
## Level anders. Dazu der Rundenplan (eine Karte, drei verschiedene Level, alle Karten kommen vor).
func _test_forts() -> void:
	var seen := {}
	for map: int in Rules.MAP_NAMES:
		_check(Rules.LEVEL_NAMES[map].size() == Rules.LEVELS, "Karte %d: Levelnamen" % map)
		for level in Rules.LEVELS:
			var name := "%s %d" % [Rules.MAP_NAMES[map], level + 1]
			var fort := Rules.build_level(map, level)
			_check(fort == Rules.build_level(map, level), "%s: immer gleich" % name)
			_check(not seen.has(fort), "%s: gleicht einem anderen Level" % name)
			seen[fort] = true
			var targets := Rules.count_targets(fort)
			_check(targets >= 3 and targets <= 6, "%s: %d Pokale" % [name, targets])
			_check(fort.size() < Game.BALL_KEY, "%s: zu viele Teile" % name)
			var xs: Array[float] = []
			for i in fort.size():
				var a: Dictionary = fort[i]
				if a["mat"] == Rules.Mat.TARGET:
					xs.append(a["pos"].x)
				var rect_a := Rect2(a["pos"] - a["size"] / 2.0, a["size"])
				_check(rect_a.position.y >= -0.001, "%s: Teil %d steckt im Boden" % [name, i])
				_check(rect_a.position.x > Rules.FORT_X - 2.0 and rect_a.end.x < Rules.OUT_X - 30.0, "%s: Teil %d außerhalb" % [name, i])
				for j in i:
					var b: Dictionary = fort[j]
					var rect_b := Rect2(b["pos"] - b["size"] / 2.0, b["size"]).grow(-0.01)
					_check(not rect_a.grow(-0.01).intersects(rect_b), "%s: Teile %d und %d überlappen" % [name, j, i])
			_check(xs.max() - xs.min() >= 6.0, "%s: Pokale zu eng beieinander (%.1f m)" % [name, xs.max() - xs.min()])
	var maps := {}
	for seed_value in 60:
		var plan := Rules.round_plan(seed_value)
		maps[plan[0]] = true
		var levels: Array = plan[1]
		_check(levels.size() == Rules.STAGES and levels[0] != levels[1] and levels[1] != levels[2] and levels[0] != levels[2],
				"Saat %d: drei verschiedene Level %s" % [seed_value, levels])
		_check(plan == Rules.round_plan(seed_value), "Saat %d: Plan immer gleich" % seed_value)
	_check(maps.size() == Rules.MAP_NAMES.size(), "alle Karten kommen vor")
	var tnt_levels := 0
	for map: int in Rules.MAP_NAMES:
		for level in Rules.LEVELS:
			if Rules.build_level(map, level).any(func(p: Dictionary) -> bool: return p["mat"] == Rules.Mat.TNT):
				tnt_levels += 1
	_check(tnt_levels >= 5, "TNT in mehreren Leveln (%d)" % tnt_levels)
	var forced := Rules.round_plan(7, Rules.Map.DESERT, 3)
	_check(forced[0] == Rules.Map.DESERT and forced[1][0] == 3 and forced[1].size() == Rules.STAGES, "Karte und Level erzwingen")
	_done.append("forts")


func _test_aim() -> void:
	var shot := Rules.shot_from_pull(Vector2(-1.2, -1.2))
	_check(shot.size() == 2 and absf(shot[0] - PI / 4.0) < 0.001 and absf(shot[1] - 1.2 * sqrt(2.0) / Rules.MAX_PULL) < 0.001,
			"Zug nach hinten unten: 45° nach vorn oben")
	_check(Rules.shot_from_pull(Vector2(1.0, 0.0)).is_empty(), "Zug nach vorn: kein Schuss")
	_check(Rules.shot_from_pull(Vector2(-9.0, 0.0))[1] == 1.0, "Kraft höchstens 1")
	_check(Rules.valid_shot(0.5, 0.5) and not Rules.valid_shot(2.0, 0.5) and not Rules.valid_shot(0.5, 1.5) \
			and not Rules.valid_shot(0.5, 0.05) and not Rules.valid_shot(NAN, 0.5), "Schussgrenzen")
	# Die Bot-Rechnung trifft (ohne Hindernisse) den Punkt
	var g := Rules.gravity(false)
	var target := Vector2(20.0, 3.0)
	for angle: float in [0.35, 0.6, 0.9]:
		var power := Rules.power_for(angle, target, g)
		_check(power > 0.0, "Winkel %.2f: Kraft gefunden" % angle)
		var v := Rules.launch_velocity(angle, power)
		var t := (target.x - Rules.POUCH.x) / v.x
		var y := Rules.POUCH.y + v.y * t - 0.5 * g * t * t
		_check(absf(y - target.y) < 0.01, "Winkel %.2f: trifft (%.3f statt %.3f)" % [angle, y, target.y])
	_check(Rules.power_for(0.0, Vector2(20.0, 8.0), g) < 0.0, "flach nach oben geht nicht")
	var dots := Rules.trajectory(0.5, 0.8, g, 10, 0.1)
	_check(dots.size() == 10 and dots[0].x > Rules.POUCH.x and dots[9].x > dots[0].x, "Zielhilfe")
	_check(Rules.knocked(Rules.Mat.WOOD, Vector3(1, 1, 0), Vector3(1.6, 1, 0)) \
			and not Rules.knocked(Rules.Mat.WOOD, Vector3(1, 1, 0), Vector3(1.2, 1, 0.1)) \
			and Rules.knocked(Rules.Mat.TARGET, Vector3(1, 1, 0), Vector3(1, 1, 0.8)) \
			and not Rules.knocked(Rules.Mat.TARGET, Vector3(1, 1, 0), Vector3(1.4, 1, 0.6)), "umgeworfen")
	_done.append("aim")


## Alle 15 Level stehen ohne Schuss von selbst (je eine Saat, bei der das Level als erstes drankommt).
func _test_standing() -> void:
	for map: int in Rules.MAP_NAMES:
		for level in Rules.LEVELS:
			var seed_value := -1
			for candidate in 5000:
				var plan := Rules.round_plan(candidate)
				if plan[0] == map and plan[1][0] == level:
					seed_value = candidate
					break
			_check(seed_value >= 0, "keine Saat für %s %d" % [Rules.MAP_NAMES[map], level + 1])
			if seed_value < 0:
				continue
			GameManager.round_seed = seed_value
			var game := await _start(2)
			_check(game._map == map and game._levels[0] == level, "Saat %d: richtiges Level" % seed_value)
			await _physics(150)
			_check(_knocked_count(game, 1) == 0 and game._score[1] == 0, "%s %d: Bauwerk fällt von selbst um (%d Teile)" % [
					Rules.MAP_NAMES[map], level + 1, _knocked_count(game, 1)])
			await _stop(game)
	GameManager.round_seed = 2128
	_done.append("standing")


func _test_shots() -> void:
	var game := await _start(3)
	game._server_fire(1, 3.0, 0.5)
	game._server_fire(1, 0.5, 0.01)
	_check(game._shots[1] == Rules.SHOTS and not game._flying[1], "ungültige Schüsse abgelehnt")
	game._server_fire(1, 0.5, 0.9)
	_check(game._shots[1] == Rules.SHOTS - 1 and game._flying[1] and game._balls.has(1), "Schuss fliegt")
	game._server_fire(1, 0.5, 0.9)
	_check(game._shots[1] == Rules.SHOTS - 1, "nicht zweimal gleichzeitig")
	game._server_fire(99, 0.5, 0.9)
	_check(not game._balls.has(99), "Fremde schießen nicht")
	# Gezielter Schuss auf einen Pokal: es fällt etwas, Punkte kommen
	var aim_rng := RandomNumberGenerator.new()
	aim_rng.seed = 1 # ein Schuss, der trifft (nicht jeder gezielte Schuss wirft etwas um)
	var shot := game.bot_aim(2, aim_rng)
	game._server_fire(2, shot[0], shot[1])
	await _wait_landed(game)
	await _physics(60)
	_check(not game._flying[1] and not game._flying[2] and not game._balls.has(2), "Schüsse sind vorbei")
	_check(_knocked_count(game, 2) > 0 and game._score[2] > 0, "Treffer bringt Punkte (%d)" % game._score[2])
	var expect := 0
	for i in game._fort.size():
		if game._down[2][i]:
			expect += Rules.points_for(game._fort[i]["mat"])
	if game._shots[2] == 0: # alle Pokale mit einem Schuss: Bonus für die zwei übrigen
		expect += (Rules.SHOTS - 1) * Rules.bonus_per_shot(game._fort)
	_check(game._score[2] == expect, "Punkte passen zu den umgeworfenen Teilen (%d / %d)" % [game._score[2], expect])
	_check(game._score[3] == 0 and _knocked_count(game, 3) == 0, "andere Bahn bleibt stehen")
	# Wer noch Schüsse hat, sitzt (wieder) in der Schleuder
	game._place_figures(0.0)
	var with_shots := 1 if game._shots[1] > 0 else 3
	_check(game._carriers[with_shots].position.distance_to(Vector3(Rules.POUCH.x, Rules.POUCH.y, 0.0)) < 0.01,
			"Figur zurück in der Schleuder")
	await _stop(game)
	_done.append("shots")


## Wertung (Niklas: wer alle Pokale mit dem ersten Schuss holte, hatte die wenigsten Punkte): In jedem
## der 15 Level bringt ein gesparter Schuss mehr als alle Teile außer den Pokalen zusammen. Bei gleich
## vielen Pokalen gewinnt also immer, wer weniger Schüsse braucht, auch gegen einen, der alles abräumt.
func _test_bonus_rules() -> void:
	var all_ok := true
	for map in Rules.MAP_NAMES.size():
		for level in Rules.LEVELS:
			var fort := Rules.build_level(map, level)
			var rubble := 0
			for piece: Dictionary in fort:
				if piece["mat"] != Rules.Mat.TARGET:
					rubble += Rules.points_for(piece["mat"])
			var trophies := Rules.count_targets(fort) * Rules.POINTS[Rules.Mat.TARGET]
			var bonus := Rules.bonus_per_shot(fort)
			# a: alle Pokale mit Schuss k, sonst nichts; b: alle Pokale erst mit Schuss k + 1 und alle Trümmer
			for k in range(1, Rules.SHOTS):
				var fast := trophies + (Rules.SHOTS - k) * bonus
				var slow := trophies + rubble + (Rules.SHOTS - k - 1) * bonus
				if fast < slow + Rules.POINTS[Rules.Mat.TARGET]:
					all_ok = false
					printerr("  %s/%s: %d Schüsse %d, %d Schüsse %d" % [Rules.MAP_NAMES[map],
							Rules.LEVEL_NAMES[map][level], k, fast, k + 1, slow])
			if bonus % 10 != 0 or bonus <= rubble:
				all_ok = false
	_check(all_ok, "jeder gesparte Schuss bringt klar mehr als alle Trümmer (alle 15 Level)")
	_done.append("bonus_rules")


## Rekordgrenze (info.tres): Die beste denkbare Runde (die drei ergiebigsten Level einer Karte, je alle Pokale mit
## dem ersten Schuss und dazu alle Trümmer) darf nicht als unmöglich verworfen werden.
func _test_record_limit() -> void:
	var limit := MinigameRegistry.get_info("schleuder_mongos").record_max
	var highest := 0
	for map: int in Rules.MAP_NAMES:
		var totals: Array[int] = []
		for level in Rules.LEVELS:
			var fort := Rules.build_level(map, level)
			var total := (Rules.SHOTS - 1) * Rules.bonus_per_shot(fort)
			for piece: Dictionary in fort:
				total += Rules.points_for(piece["mat"])
			totals.append(total)
		totals.sort()
		totals.reverse()
		var best := 0
		for total: int in totals.slice(0, Rules.STAGES):
			best += total
		highest = maxi(highest, best)
		_check(best <= limit, "%s: %d Punkte sind möglich, die Rekordgrenze ist %d" % [Rules.MAP_NAMES[map], best, limit])
	_check(limit == highest, "Rekordgrenze %d passt nicht zum Höchstwert %d" % [limit, highest])
	_done.append("record_limit")


func _test_bonus() -> void:
	var game := await _start(2)
	for i in game._fort.size():
		if game._fort[i]["mat"] == Rules.Mat.TARGET:
			var body: RigidBody3D = game._bodies[1][i]
			body.rotation.z = 1.2
	await _physics(3)
	var targets := Rules.count_targets(game._fort)
	_check(game._shots[1] == 0, "alle Pokale: keine Schüsse mehr")
	_check(game._score[1] >= targets * Rules.POINTS[Rules.Mat.TARGET] + Rules.SHOTS * Rules.bonus_per_shot(game._fort),
			"Bonus für übrige Schüsse (%d)" % game._score[1])
	game._place_figures(0.0)
	_check(game._characters[1].anim == "cheer", "Figur jubelt")
	var hidden_ok := true
	for i in game._fort.size():
		var is_target: bool = game._fort[i]["mat"] == Rules.Mat.TARGET
		if is_target and (game._visuals[1][i] as Node3D).visible:
			hidden_ok = false
		if is_target and not (game._visuals[2][i] as Node3D).visible:
			hidden_ok = false # Pokale der anderen Bahn bleiben stehen
	_check(hidden_ok, "geholte Pokale verschwinden, die der anderen Bahn bleiben")
	await _stop(game)
	_done.append("bonus")


## Ein Schuss gegen das TNT der Brücke (Wiese, Level 2): es explodiert, zählt und wirft anderes um;
## die anderen Bahnen bleiben stehen.
func _test_tnt() -> void:
	for candidate in 5000:
		var plan := Rules.round_plan(candidate)
		if plan[0] == Rules.Map.MEADOW and plan[1][0] == 1:
			GameManager.round_seed = candidate
			break
	var game := await _start(2)
	var tnt := -1
	for i in game._fort.size():
		if game._fort[i]["mat"] == Rules.Mat.TNT:
			tnt = i
	_check(tnt >= 0, "Brücke hat TNT")
	await _physics(30)
	_check(game._blown[1].is_empty(), "TNT zündet nicht von selbst")
	# Figur direkt vor das TNT setzen und hineinschießen
	game._server_fire(1, 0.3, 0.8)
	var ball: RigidBody3D = game._balls[1]
	var pos: Vector2 = game._fort[tnt]["pos"]
	ball.position = Vector3(pos.x - 1.2, pos.y, Rules.lane_z(0))
	ball.linear_velocity = Vector3(12.0, 0.0, 0.0)
	await _physics(20)
	_check(game._blown[1].has(tnt) and game._down[1][tnt], "TNT explodiert beim Treffer")
	_check(not game._visuals[1][tnt].visible, "explodiertes TNT verschwindet")
	await _wait_landed(game)
	await _physics(60)
	_check(_knocked_count(game, 1) >= 5, "Explosion wirft vieles um (%d Teile)" % _knocked_count(game, 1))
	_check(game._score[1] >= Rules.POINTS[Rules.Mat.TNT], "TNT bringt Punkte (%d)" % game._score[1])
	_check(game._blown[2].is_empty() and _knocked_count(game, 2) == 0, "andere Bahn unberührt")
	await _stop(game)
	GameManager.round_seed = 2128
	_done.append("tnt")


func _test_client_states() -> void:
	var game: Game = GameScene.instantiate()
	game.players.assign([1, 2])
	game.info = MinigameRegistry.get_info("schleuder_mongos")
	add_child(game)
	game.setup(game.players, [])
	game._apply_states(PackedInt32Array([256 + 3, 256 + Game.BALL_KEY, 9 * 256]), PackedFloat32Array([5, 6, 0.5, 7, 8, 1, 1, 1, 1]))
	_check(game._goal[2][3] == Vector3(5, 6, 0.5), "Client übernimmt Teil")
	_check(game._ball_goal[2] == Vector3(7, 8, 1), "Client übernimmt Figur")
	game._apply_states(PackedInt32Array([3]), PackedFloat32Array([1, 2]))
	_check(game._goal[1][3] != Vector3(1, 2, 0), "kaputte Daten ignoriert")
	game.queue_free()
	_done.append("client_states")


## Drei Spieler schießen wie Bots auf jeder Karte alle Schüsse; dann Auswertung und Rangliste.
func _test_full_game() -> void:
	var game := await _start(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for stage in Rules.STAGES:
		await _wait_stage(game, stage)
		_check(game._stage == stage and game._phase == Game.Phase.PLAYING, "Karte %d wird gespielt" % (stage + 1))
		_check([1, 2, 3].all(func(id: int) -> bool: return game._shots[id] == Rules.SHOTS), "Karte %d: volle Schüsse" % (stage + 1))
		for round_index in Rules.SHOTS:
			for id in [1, 2, 3]:
				if game._shots[id] > 0:
					var shot := game.bot_aim(id, rng)
					game._server_fire(id, shot[0], shot[1])
			await _wait_landed(game)
		_check([1, 2, 3].all(func(id: int) -> bool: return game._shots[id] == 0), "Karte %d: alle Schüsse verbraucht" % (stage + 1))
	await _run_to_over(game, func() -> void: pass)
	_check(game._phase == Game.Phase.OVER and game._board.visible, "Auswertung zu sehen")
	_check_overview(game)
	_check(_finished_count == 0, "zu früh beendet")
	game._end_timer = 0.0
	await _physics(2)
	_check(_finished_count == 1, "Partie nicht beendet")
	_check(_ranking == game.make_ranking(game._final_scores()), "Rangliste nach Punkten: %s" % [_ranking])
	for id in [1, 2, 3]:
		_check(game._score[id] > 0, "Spieler %d hat getroffen" % id)
	_check(game._record_entries.size() == 3, "Rekordwerte gemeldet")
	print("  Partie: %s" % [game._score])
	await _physics(3)
	_check(_finished_count == 1, "doppelt beendet")
	await _stop(game)
	_done.append("full_game")


func _test_moon() -> void:
	var game := await _start(2, "mondschwerkraft")
	_check(is_equal_approx(game._bodies[1][0].gravity_scale, Rules.MOON_GRAVITY), "Mondschwerkraft für Bauteile")
	game._server_fire(1, 0.5, 0.5)
	_check(is_equal_approx(game._balls[1].gravity_scale, Rules.MOON_GRAVITY), "Mondschwerkraft für die Figur")
	await _stop(game)
	game = await _start(2)
	_check(game._bodies[1][0].gravity_scale == 1.0, "ohne Mutation normale Schwerkraft")
	await _stop(game)
	_done.append("moon")


func _test_leaving() -> void:
	var game := await _start(3)
	game._server_fire(2, 0.5, 0.8)
	game.on_player_left(2)
	_check(not game._balls.has(2) and not game._flying[2], "Figur des Gegangenen weg")
	game._server_fire(2, 0.5, 0.8)
	_check(not game._balls.has(2), "Gegangene schießen nicht")
	await _run_to_over(game, func() -> void:
		game._shots[1] = 0
		game._shots[3] = 0)
	game._end_timer = 0.0
	await _physics(2)
	_check(_finished_count == 1 and _ranking[-1] == [2], "Gegangener zuletzt: %s" % [_ranking])
	await _stop(game)
	game = await _start(2)
	game.on_player_left(1)
	game.on_player_left(2)
	_check(_finished_count == 1, "alle weg: Ende")
	await _stop(game)
	_done.append("leaving")


## Geht einer aus dem Team, zeigt die Tafel dieselben Teamsummen und dieselbe Reihenfolge, nach denen gewertet
## wird, im Spiel wie in der Auswertung.
func _test_team_sum() -> void:
	var game := await _start(4, "", [[1, 2], [3, 4]])
	game._score = { 1: 300, 2: 500, 3: 250, 4: 200 }
	game._update_hud()
	_check(_team_sums(game) == [[0, 800], [1, 450]], "Teamsummen, alle da: %s" % [_team_sums(game)])
	game.on_player_left(2)
	for over in [false, true]:
		if over:
			game._on_over(game.players.duplicate(), game.players.map(func(id: int) -> int: return game._score[id]))
		game._update_hud()
		var counted := game._final_scores()
		var want: Array = game.make_ranking(counted).map(func(place: Array) -> Array:
			var total := 0
			for id: int in place:
				total += counted[id]
			return [game.get_team_of(place[0]), total])
		_check(want[0][0] == 1, "ohne Spieler 2 liegt Team 2 vorn: %s" % [want])
		_check(_team_sums(game) == want, "Tafel %s, Wertung %s (Auswertung: %s)" % [_team_sums(game), want, over])
	await _stop(game)
	_done.append("team_sum")


## Teamzeilen der Tafel von oben nach unten: [Team, Summe].
func _team_sums(game: Game) -> Array:
	return game._board._teams.map(func(team: Dictionary) -> Array: return [team["team"], team["value"]])


func _test_timeout() -> void:
	var game := await _start(3)
	game._score[3] = 70
	game._time_left = 0.0
	game._server_fire(1, 0.5, 0.8)
	_check(not game._flying[1], "nach der Zeit kein Schuss")
	await _run_to_over(game, func() -> void: game._time_left = 0.0)
	_check(game._phase == Game.Phase.OVER, "Zeit um: Auswertung")
	game.force_finish()
	_check(_finished_count == 1 and _ranking[0] == [3], "Zeitablauf wertet den Stand: %s" % [_ranking])
	game.force_finish()
	_check(_finished_count == 1, "Zeitablauf doppelt")
	await _stop(game)
	_done.append("timeout")


func _test_twelve() -> void:
	var game := await _start(12)
	_check(game._characters.size() == 12, "12 Figuren")
	_check(game._display_z(1) == 0.0 and game._display_z(2) == Rules.lane_z(1), "eigene Bahn ganz vorn")
	var rng := RandomNumberGenerator.new()
	# Feste Saat: Die Zielfehler der Bots sind Zufall, ohne Saat trafen ab und zu nur 8
	# (Saaten 0 bis 29: 8 bis 12 Treffer). Mit Saat 5 treffen alle zwölf, jedes Mal gleich.
	rng.seed = 5
	for id in range(1, 13):
		var shot := game.bot_aim(id, rng)
		game._server_fire(id, shot[0], shot[1])
	_check(game._balls.size() == 12, "12 fliegen gleichzeitig")
	await _wait_landed(game)
	await _physics(30)
	var hits := 0
	for id in range(1, 13):
		if game._score[id] > 0:
			hits += 1
	_check(hits >= 9, "mit 12 Spielern treffen die meisten (%d)" % hits)
	# Nur die eigene Bahn und dahinter sichtbar; Anzeigen auf dem Bildschirm
	game._view = 5
	game._place_camera(true)
	_check(game._lanes[6][0].visible and game._lanes[7][0].visible and not game._lanes[5][0].visible, "Bahnen davor ausblenden")
	_check(game._board.line_count() == 12, "Punkteliste mit 12 Zeilen")
	# Ganz herausgezoomt auf der eigenen Bahn: Schleuder und Bauwerk im Bild, alle Bahnen zu sehen
	game._view = 0
	game._zoom = Game.ZOOM_MAX
	game._place_camera(true)
	var size := Vector2(game.get_viewport().get_visible_rect().size)
	for point: Vector3 in [Vector3(-1.5, 0.0, 0.0), Vector3(32.0, 0.0, 0.0), Vector3(20.0, 6.0, 0.0)]:
		var screen := game._camera.unproject_position(point)
		_check(not game._camera.is_position_behind(point) and Rect2(Vector2.ZERO, size).has_point(screen),
				"Zoom: %s im Bild (%s)" % [point, screen])
	_check(game._lanes.values().all(func(parts: Array) -> bool: return parts[0].visible), "Zoom: alle Bahnen sichtbar")
	game._zoom = 1.0
	# Auswertung: Überblick über alle 12 Bahnen
	game._on_over(game.players.duplicate(), game.players.map(func(id: int) -> int: return game._score[id]))
	_check_overview(game)
	await _stop(game)
	_done.append("twelve")
