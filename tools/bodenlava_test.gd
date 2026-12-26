extends Node
## Test der Bodenlava ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/bodenlava_test.tscn
## Prüft über viele Saaten, dass jeder Krater bis ganz oben schaffbar ist und überall gleich entsteht, den schwersten
## erlaubten Sprung und ganze Aufstiege mit echter Physik, dass die Lava jeden Stehenden einholt (Gegenprobe: die alte
## tat es nicht) und nie zu schnell steigt, dazu Einbrechen, Stampfen, Brocken, Geysir, Wertung, Weggang, einen Client
## mit verspäteten Meldungen und dass jede Runde endet. Endet mit 0 (alles gut) oder 1.
## Testlauf-Zeit: 900   (rund 330 s reine Rechenzeit auf vollem Rechner; 400 s Wanduhr reichten dann nicht)

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/bodenlava/bodenlava.tscn")
const Game := preload("res://minigames/bodenlava/bodenlava.gd")
const Plan := preload("res://minigames/bodenlava/krater_plan.gd")
const Lava := preload("res://minigames/bodenlava/lavafluss.gd")
const DT := 1.0 / 60.0
const SEEDS := 40
const FAST := 8 # so viel schneller läuft die echte Physik, mit gleich langen Schritten

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	await get_tree().process_frame
	var tests: Array[Callable] = [_test_info, _test_plans, _test_same_plan, _test_lava_rate, _test_lava_catches, _test_hardest_jump, _test_climb,
			_test_standing, _test_stomp, _test_stomp_refused, _test_boulder, _test_boulder_team, _test_geyser, _test_no_geyser, _test_pursued, _test_burnt,
			_test_time_up, _test_tie, _test_alone, _test_teams, _test_leaver, _test_force_finish, _test_client, _test_bots]
	var only := OS.get_environment("NUR") # zum Entwickeln: nur Prüfungen, deren Name das enthält
	if only != "":
		tests = tests.filter(func(test: Callable) -> bool: return test.get_method().contains(only))
	for test in tests:
		await test.call()
		_done += 1 # ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == tests.size(), "nur %d von %d Prüfungen kamen bis zum Ende" % [_done, tests.size()])
	print("bodenlava_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start(count: int, teams: Array = [], round_seed := 7) -> Game:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	NetworkManager._last_requests.clear()
	_rankings.clear()
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	GameManager.round_seed = round_seed
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = teams
	game.info = MinigameRegistry.get_info("bodenlava")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, teams)
	game.start()
	for player in game.find_children("*", "AudioStreamPlayer", true, false):
		player.queue_free() # Musik im Zeitraffer bringt Godot zum Absturz
	game.set_process(false) # die Zeit stellt der Test
	game.set_physics_process(false)
	for avatar: PlayerAvatar in game._avatars.avatars.values():
		avatar.set_physics_process(false)
		avatar.is_local = true # get_raw_position liefert dann die Lage der Figur
	return game


func _tick(game: Game, seconds: float, each := Callable()) -> void:
	for i in roundi(seconds / DT):
		if each.is_valid():
			each.call()
		game._physics_process(DT)
		game._process(DT)


## Stellt eine Figur auf einen Block (Versatz von der Mitte)
func _put(game: Game, id: int, index: int, offset := Vector3.ZERO) -> void:
	game._avatars.get_avatar(id).global_position = game._plan.top(index, game._clock) + offset + Vector3(0, 0.02, 0)


## Ein fester Block dieser Ebene (oder darüber)
func _static(game: Game, level: int, skip := 0) -> int:
	for l in range(level, Plan.LEVELS):
		for index in game._plan.levels[l]:
			if game._plan.blocks[index]["kind"] == "static":
				if skip == 0:
					return index
				skip -= 1
	return -1


# --- Krater ------------------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("bodenlava")
	_check(info != null and info.min_players == 1 and info.max_players == 12 and info.supports_solo and info.supports_teams, "info.tres stimmt nicht")
	_check(Lava.TIME_LIMIT + 5.0 <= info.max_duration, "Schlussbild passt nicht in max_duration")
	_check(info.get_preview() != null, "Menübild fehlt")


func _test_plans() -> void:
	var exits := 0
	var blocks := 0
	var lone := 0 # nur ein Ausweg, auch nicht über einen Nachbarn derselben Ebene
	var kinds := [{ "static": 0, "move": 0, "crumble": 0 }, { "static": 0, "move": 0, "crumble": 0 }]
	var slowest := 0
	for round_seed in range(SEEDS):
		var began := Time.get_ticks_msec()
		var plan := Plan.new(round_seed * 7919 + 3)
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
		var bad := ""
		if plan.levels.size() != Plan.LEVELS + 1 or plan.levels[1].size() < 5:
			bad = "%d Ebenen, %d Einstiege" % [plan.levels.size() - 1, plan.levels[1].size()]
		for level in range(1, Plan.LEVELS + 1):
			if plan.levels[level].is_empty():
				bad = "Ebene %d ist leer" % level
		for index in plan.blocks.size():
			var b: Dictionary = plan.blocks[index]
			blocks += 1
			exits += plan.next[index].size()
			if b["level"] < Plan.LEVELS and plan.next[index].size() == 1:
				lone += int(not Array(plan.levels[b["level"]]).any(func(side: int) -> bool:
					return side != index and Plan.gap(b, plan.blocks[side]) + b["amp"] + plan.blocks[side]["amp"] < 3.2))
			if b["level"] <= 10 or b["level"] > 60:
				kinds[0 if b["level"] <= 10 else 1][b["kind"]] += 1
			if b["level"] < Plan.LEVELS and plan.next[index].is_empty():
				bad = "Block %d auf Ebene %d ist eine Sackgasse" % [index, b["level"]]
			if Vector2(b["pos"].x, b["pos"].z).length() > Plan.RADIUS or minf(b["size"].x, b["size"].y) < 1.0:
				bad = "Block %d liegt zu weit außen oder ist zu klein" % index
			for way in plan.next[index]: # unabhängig von reachable() nachgerechnet, in der ungünstigsten Lage
				var to: Dictionary = plan.blocks[way]
				var x := maxf(0.0, absf(to["pos"].x - b["pos"].x) - (to["size"].x + b["size"].x) / 2.0)
				var z := maxf(0.0, absf(to["pos"].z - b["pos"].z) - (to["size"].y + b["size"].y) / 2.0)
				if Vector2(x, z).length() + b["amp"] + to["amp"] > 2.81 or to["pos"].y - b["pos"].y > 1.36:
					bad = "Sprung von %d nach %d ist zu weit" % [index, way]
			for other in range(index + 1, mini(index + 45, plan.blocks.size())): # nie über dem Kopf eines anderen
				var o: Dictionary = plan.blocks[other]
				if absf(o["pos"].y - b["pos"].y) < 4.0 and absf(o["pos"].x - b["pos"].x) < (o["size"].x + b["size"].x) / 2.0 \
						and absf(o["pos"].z - b["pos"].z) < (o["size"].y + b["size"].y) / 2.0:
					bad = "Block %d hängt dicht über %d" % [other, index]
		_check(bad == "", "Saat %d: %s" % [round_seed, bad])
	_check(lone < blocks * 0.3, "%d von %d Blöcken haben nur einen Ausweg" % [lone, blocks])
	var hard: Array = kinds.map(func(k: Dictionary) -> float: return float(k["move"] + k["crumble"]) / (k["static"] + k["move"] + k["crumble"]))
	_check(hard[1] > hard[0] * 1.8 and hard[1] < 0.7, "Schwere Blöcke unten %.2f, oben %.2f" % hard)
	print("Bauplan: %.1f Auswege je Block (%d %% ohne zweiten Weg), %d Blöcke je Krater, höchstens %d ms, bewegt/bröckelnd unten %d %%, oben %d %%" % [float(exits) / blocks, roundi(100.0 * lone / blocks),
			blocks / SEEDS, slowest, roundi(hard[0] * 100), roundi(hard[1] * 100)])


func _test_same_plan() -> void:
	var a := Plan.new(4711)
	randi()
	seed(99)
	var b := Plan.new(4711)
	_check(var_to_str(a.blocks) == var_to_str(b.blocks) and a.next == b.next, "Gleiche Saat, anderer Krater")
	var seen := {}
	for round_seed in 20:
		seen[var_to_str(Plan.new(round_seed).blocks.slice(0, 30))] = true
	_check(seen.size() == 20, "Nur %d verschiedene Krater aus 20 Saaten" % seen.size())


# --- Lava ----------------------------------------------------------------------------------------------

## Was auch immer die Spieler tun: nie schneller als erlaubt, nie rückwärts, erst nach der Schonzeit.
func _test_lava_rate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for run in 60:
		var flow := Lava.new()
		var highest := 0.0
		var fastest := 0.0
		var bad := false
		for step in roundi(Lava.TIME_LIMIT / DT):
			var time := step * DT
			if rng.randf() < 0.02:
				highest = rng.randf_range(0.0, 150.0) if run % 3 == 0 else highest + rng.randf_range(-3.0, 6.0)
			var before := flow.height
			flow.advance(DT, time, highest)
			var speed := (flow.height - before) / DT
			fastest = maxf(fastest, speed)
			bad = bad or speed < -0.001 or time < Lava.GRACE and flow.height != Lava.START_Y or speed > Lava.max_rate(time) + 0.01
		_check(not bad and fastest <= Lava.MAX_RATE + 0.001, "Lauf %d: Lava %.2f m/s oder zur falschen Zeit" % [run, fastest])
	# Sie folgt: Klettert einer davon, kommt sie schneller
	var heights: Array = [2.0, 60.0].map(func(highest: float) -> float:
		var flow := Lava.new()
		for step in roundi(60.0 / DT):
			flow.advance(DT, step * DT, highest)
		return flow.height)
	_check(heights[1] > heights[0] + 5.0, "Lava folgt dem Höchsten nicht: %s" % [heights])


## Die Lava bis 24.12.2026: eine feste Funktion der Zeit, der Gipfel lag auf gut 35 m.
static func _old_lava(t: float) -> float:
	var s := maxf(0.0, t - 8.0)
	return -1.2 + 0.16 * s + (0.52 - 0.16) * s * s / (2.0 * 92.0)


## Wer ganz oben stehen bleibt, landet in der Lava.
func _test_lava_catches() -> void:
	const OLD_TOP := 34 * 1.05
	_check(_old_lava(100.0) < OLD_TOP, "Gegenprobe: Schon die alte Lava hätte den Gipfel erreicht, der Test prüft nichts")
	for reached: Array in [[30.0, OLD_TOP], [50.0, OLD_TOP], [55.0, 30.0], [20.0, 20.0]]: # [Ankunft, Höhe]
		var flow := Lava.new()
		var time := 0.0
		while time < Lava.TIME_LIMIT and flow.height < reached[1]:
			flow.advance(DT, time, reached[1] * minf(1.0, time / reached[0]))
			time += DT
		_check(time < Lava.TIME_LIMIT - 5.0, "Wer nach %d s auf %.0f m stehen bleibt, überlebt" % reached)
	# Dasselbe im Spiel: Die Figur wird oben festgehalten, auch wenn ihr Block bricht
	var game := _start(1)
	var spot := game._plan.top(_static(game, 34), 0.0)
	_tick(game, Lava.TIME_LIMIT + 1.0, func() -> void:
		if game._elapsed > 40.0:
			game._avatars.get_avatar(1).global_position = spot + Vector3(0, 0.02, 0)
		else:
			game._avatars.get_avatar(1).global_position = Vector3(0, game._elapsed + 0.5, 0))
	_check(game._game_over and game._out_time.has(1) and game._out_time[1] < Lava.TIME_LIMIT - 5.0, "Oben stehen bleiben ist sicher (%s)" % [game._out_time])
	game.free()


# --- Klettern mit echter Physik --------------------------------------------------------------------------

func _hurry(on: bool) -> void:
	Engine.time_scale = FAST if on else 1.0
	Engine.physics_ticks_per_second = 60 * FAST if on else 60
	Engine.max_physics_steps_per_frame = 64 if on else 8


## Der weiteste und höchste Sprung, den der Bauplan erlaubt, von einem Block mit kleinstem Anlauf
func _test_hardest_jump() -> void:
	var game := _start(1)
	var own: PlayerAvatar = game._avatars.get_avatar(1)
	own.set_physics_process(true)
	own.controls_enabled = true
	own.bot = true
	_hurry(true)
	for direction: float in [0.0, 0.6, 2.2]:
		var way := Vector2.from_angle(direction)
		var there := Vector3(way.x, 0, way.y)
		var from := Vector3(0, 60.0, 0)
		var room := 0.54 # halber kleinster Block
		var pads: Array = [game._static_box(from - Vector3(0, 0.3, 0), Vector3(room * 2.0, 0.6, room * 2.0), null),
				game._static_box(from + there * (room + Plan.REACH_HARD + 2.0) + Vector3(0, Plan.RISE_MAX - 0.3, 0), Vector3(4.0, 0.6, 4.0), null)]
		for pad: Node3D in pads: # die Lücke genau in Laufrichtung
			pad.rotation.y = -direction
		own.teleport(from + Vector3(0, 0.02, 0), 0.0)
		own.bot_brain = func(_pos: Vector3) -> Vector2: return Vector2.ZERO
		await get_tree().create_timer(0.3).timeout
		own.bot_brain = func(pos: Vector3) -> Vector2:
			var gone := Vector2(pos.x, pos.z).dot(way)
			own.bot_wants_jump = gone > room - 0.15 and gone < room + 0.2
			return way if gone < room + Plan.REACH_HARD + 1.5 else Vector2.ZERO
		await get_tree().create_timer(1.5).timeout
		_check(absf(own.global_position.y - 60.0 - Plan.RISE_MAX) < 0.1, "Schwerster Sprung (Richtung %.1f) scheitert: %s" % [direction, own.global_position])
		for pad: Node3D in pads:
			pad.free()
	_hurry(false)
	game.free()


## Bots klettern ohne Lava in mehreren Kratern bis ins Schwere.
func _test_climb() -> void:
	var reached: Array = []
	_hurry(true)
	for round_seed: int in [11, 12, 13]:
		var game := _start(3, [], round_seed)
		game._flow.height = -5.0
		game.set_physics_process(true)
		for id in [1, 2, 3]:
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar.collision_mask = 1
			avatar.controls_enabled = true
			avatar.set_physics_process(true)
			game.make_bot(avatar)
		var best := 0.0
		for i in 600: # höchstens 60 Spielsekunden
			await get_tree().create_timer(0.1).timeout
			for avatar: PlayerAvatar in game._avatars.avatars.values():
				best = maxf(best, avatar.global_position.y)
			if best > 36.0:
				break
		reached.append(roundi(best))
		game.free()
	_hurry(false)
	_check(reached.all(func(height: int) -> bool: return height >= 36), "Bots kommen nicht über den alten Gipfel: %s m" % [reached])


# --- Blöcke -------------------------------------------------------------------------------------------------

func _test_standing() -> void:
	var game := _start(2)
	var index := _static(game, 5)
	var other := _static(game, 5, 1)
	_put(game, 2, other)
	# auf der Stelle hüpfen hilft nicht
	_tick(game, Game.HOLD_TIME - 0.1, func() -> void: _put(game, 1, index, Vector3(0, 0.9 * absf(sin(game._elapsed * 4.0)), 0)))
	_check(game._live[index]["state"] == Game.State.WHOLE, "Block bricht zu früh")
	_put(game, 1, index)
	_tick(game, 0.2)
	_check(game._live[index]["state"] == Game.State.CRACKING, "Wer stehen bleibt, bricht nicht ein")
	_check((game._live[index]["body"] as PhysicsBody3D).collision_layer == 1, "Block trägt während der Warnung nicht mehr")
	_tick(game, Game.CRACK_TIME)
	_check(game._live[index]["state"] == Game.State.GONE and (game._live[index]["body"] as PhysicsBody3D).collision_layer == 0, "Block bricht nach der Warnung nicht weg")
	game._avatars.get_avatar(1).global_position = Vector3(0, 30, 0)
	_tick(game, Game.REGROW_TIME + 0.1)
	_check(game._live[index]["state"] == Game.State.WHOLE and (game._live[index]["body"] as PhysicsBody3D).collision_layer == 1, "Block kommt nicht wieder")
	game.free()
	# Viele nacheinander: Jeder hat seine eigene Zeit
	game = _start(4)
	index = _static(game, 5)
	for id in range(1, 5):
		_tick(game, 1.5, func() -> void:
			for k in range(1, 5):
				game._avatars.get_avatar(k).global_position = Vector3(20, 9, 0)
			_put(game, id, index))
	_check(game._live[index]["state"] == Game.State.WHOLE, "Block bricht unter lauter Eiligen")
	game.free()


func _test_stomp() -> void:
	var game := _start(2)
	var index := _static(game, 6)
	_put(game, 1, index)
	_put(game, 2, _static(game, 1))
	game._server_stomp(1, index)
	_check(game._live[index]["state"] == Game.State.CRACKING and is_equal_approx(game.stomp_left(1), Game.STOMP_COOLDOWN), "Stampfen wirkt nicht")
	_tick(game, Game.CRACK_TIME - 0.1)
	_check(game._live[index]["state"] == Game.State.CRACKING and game._boulders.is_empty(), "Stampfen ohne Vorwarnung")
	_tick(game, 0.2)
	_check(game._live[index]["state"] == Game.State.GONE, "Losgetretener Block bleibt")
	game.free()


func _test_stomp_refused() -> void:
	var game := _start(2)
	var index := _static(game, 6)
	var far := _static(game, 9)
	_put(game, 1, index)
	for wrong: int in [far, -1, 99999, game._built]:
		game._server_stomp(1, wrong)
	_check(game._busy.is_empty() and game.stomp_left(1) == 0.0, "Stampfen auf einen fremden Block zählt")
	game._server_stomp(1, index)
	_put(game, 1, far)
	game._server_stomp(1, far)
	_check(game._live[far]["state"] == Game.State.WHOLE, "Stampfen ohne Pause")
	game._elapsed += Game.STOMP_COOLDOWN
	game._eliminate([1] as Array[int])
	game._server_stomp(1, far)
	_check(game._live[far]["state"] == Game.State.WHOLE, "Ausgeschiedene stampfen weiter")
	game.free()


## Der Brocken fliegt auf den nächsten Gegner darunter, stößt nur, wer im Ring stehen bleibt, und nie den Werfer.
func _test_boulder() -> void:
	for dodges: bool in [false, true]:
		var game := _start(3)
		var above := _static(game, 7)
		var below := -1
		for index in range(game._built):
			var way: Vector3 = game._plan.blocks[index]["pos"] - game._plan.blocks[above]["pos"]
			if game._plan.blocks[index]["kind"] == "static" and way.y < -1.5 and way.y > -5.0 and Vector2(way.x, way.z).length() < 8.0:
				below = index
		_put(game, 1, above)
		_put(game, 2, below)
		_put(game, 3, _static(game, 10))
		var victim: PlayerAvatar = game._avatars.get_avatar(2)
		_tick(game, 0.1)
		game._server_stomp(1, above)
		_tick(game, Game.CRACK_TIME + 0.05)
		_check(game._boulders.size() == 1 and (game._boulders[0]["target"] as Vector3).distance_to(game._plan.top(below, 0.0)) < 0.2, "Kein Brocken auf den Verfolger")
		_check(victim.velocity == Vector3.ZERO, "Stoß vor dem Einschlag")
		if dodges:
			victim.global_position += Vector3(Game.BOULDER_RADIUS + 0.3, 0, 0)
		_tick(game, Game.BOULDER_TIME)
		_check(game._boulders.is_empty() and (Vector2(victim.velocity.x, victim.velocity.z).length() > 3.0) == (not dodges),
				"Brocken: %s, Tempo %s" % ["ausgewichen" if dodges else "getroffen", victim.velocity])
		_check(game._avatars.get_avatar(1).velocity == Vector3.ZERO and game._avatars.get_avatar(3).velocity == Vector3.ZERO, "Brocken trifft Unbeteiligte")
		game.free()


func _test_boulder_team() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	var above := _static(game, 7)
	_put(game, 1, above)
	_put(game, 2, _static(game, 4))
	_put(game, 3, _static(game, 9))
	_put(game, 4, _static(game, 10))
	_tick(game, 0.1)
	game._server_stomp(1, above)
	_tick(game, Game.CRACK_TIME + 0.05)
	_check(game._boulders.is_empty(), "Brocken fliegt auf den eigenen Mitspieler oder nach oben")
	game.free()


# --- Geysir ----------------------------------------------------------------------------------------------------

## Der Letzte bekommt knapp über der Lava einen Geysir, und der trägt ihn mit echter Physik auf den Zielblock.
func _test_geyser() -> void:
	var thrown := 0
	for round_seed: int in [21, 22, 23, 24]:
		var game := _start(2, [], round_seed)
		var low := _static(game, 6)
		game._elapsed = 30.0
		game._flow.height = game._plan.blocks[low]["pos"].y - 2.2
		var leader := _static(game, 14)
		_put(game, 1, low)
		_put(game, 2, leader)
		_tick(game, 0.05)
		_check(not game._geyser.is_empty(), "Saat %d: kein Geysir für den Letzten" % round_seed)
		if game._geyser.is_empty():
			game.free()
			continue
		var index: int = game._geyser["block"]
		var goal: Vector3 = game._plan.blocks[game._geyser["target"]]["pos"]
		_check(goal.y <= game._plan.blocks[leader]["pos"].y + 0.01 and goal.y > game._plan.blocks[index]["pos"].y + 2.5, "Geysir trägt auf %.1f m" % goal.y)
		var rider: PlayerAvatar = game._avatars.get_avatar(1)
		_tick(game, Game.GEYSER_WARN - 0.1, func() -> void:
			_put(game, 1, index)
			_put(game, 2, leader))
		_check(game._alive.has(1), "Geysir liegt schon in der Lava")
		_check(game._flights.is_empty() and game._live[index]["state"] == Game.State.WHOLE, "Geysir bricht zu früh aus oder sein Block bricht vorher ein")
		_tick(game, 0.15)
		_check(game._flights.has(rider) and not game._flights.has(game._avatars.get_avatar(2)), "Geysir wirft den Falschen")
		rider.collision_layer = 2
		rider.set_physics_process(true)
		game.set_physics_process(true)
		for i in 150:
			await get_tree().physics_frame
			if game._flights.is_empty() and rider.is_on_floor():
				break
		_check(rider.collision_mask == 1, "Figur fällt nach dem Flug durch alles")
		thrown += int(absf(rider.global_position.y - goal.y) < 0.2 and Vector2(rider.global_position.x - goal.x, rider.global_position.z - goal.z).length() < 1.5)
		game.free()
	_check(thrown == 4, "Nur %d von 4 Flügen landen auf dem Zielblock" % thrown)


## Anfangs folgt die Lava der Mitte des Feldes, später dem Höchsten.
func _test_pursued() -> void:
	var game := _start(2)
	_put(game, 1, _static(game, 2))
	_put(game, 2, _static(game, 12))
	_tick(game, 0.05)
	var low: float = game._stand[1][2]
	var high: float = game._stand[2][2]
	_check(is_equal_approx(game._pursued(), (low + high) / 2.0), "Lava jagt am Anfang schon den Höchsten")
	game._elapsed = Lava.FULL_SPEED
	_check(is_equal_approx(game._pursued(), high) and high > low + 8.0, "Lava folgt später nicht dem Höchsten")
	game.free()


func _test_no_geyser() -> void:
	var game := _start(2)
	game._elapsed = 30.0
	game._flow.height = 4.0
	_put(game, 1, _static(game, 6))
	_put(game, 2, _static(game, 7))
	_tick(game, 0.5)
	_check(game._geyser.is_empty(), "Geysir, obwohl alle gleichauf sind")
	game.free()


# --- Wertung und Ende --------------------------------------------------------------------------------------------

func _test_burnt() -> void:
	var game := _start(3)
	game._elapsed = 30.0
	game._flow.height = 5.0
	for id in [1, 2, 3]:
		_put(game, id, _static(game, 12, id))
	_tick(game, 0.1)
	_check(game._alive.size() == 3, "Wer über der Lava steht, ist raus")
	game._avatars.get_avatar(3).global_position.y = 4.0
	_tick(game, 1.0)
	_check(game._alive == [1, 2] and not game._game_over, "Wer in der Lava steht, ist nicht raus")
	game._avatars.get_avatar(1).global_position.y = 4.0
	_tick(game, 0.1)
	_check(game._game_over and game._finale.is_running(), "Runde endet nicht, wenn nur noch einer klettert")
	_check(game._plan.under(game._avatars.get_avatar(2).global_position, game._clock) >= 0, "Der Sieger steht auf keinem Block")
	game.force_finish()
	_check(_rankings == [[[2], [1], [3]]], "Falsche Reihenfolge: %s" % [_rankings])
	game.free()


## Läuft die Zeit ab, gewinnt der Höchste; ein Sprung im letzten Moment zählt nicht.
func _test_time_up() -> void:
	var game := _start(3)
	game._elapsed = Lava.ERUPTION - 0.05
	game._flow.height = 2.0
	var spots := [_static(game, 12), _static(game, 14), _static(game, 13)]
	var hold := func() -> void:
		for id in [1, 2, 3]:
			_put(game, id, spots[id - 1], Vector3(0, 2.5, 0) if id == 3 and game._elapsed > Lava.TIME_LIMIT - 0.5 else Vector3.ZERO)
	game._flow.height = -60.0 # sie soll hier niemanden erwischen
	hold.call()
	_tick(game, 0.2, hold)
	_check(game._erupted and is_equal_approx(Lava.min_rate(game._elapsed), Lava.MAX_RATE), "Kein Ausbruch")
	_tick(game, Lava.TIME_LIMIT - Lava.ERUPTION + 0.2, hold)
	_check(game._game_over, "Runde endet nicht nach TIME_LIMIT")
	game.force_finish()
	_check(_rankings == [[[2], [3], [1]]], "Höhe entscheidet nicht: %s" % [_rankings])
	game.free()


func _test_tie() -> void:
	var game := _start(3)
	var index := _static(game, 12)
	_put(game, 1, index)
	_put(game, 2, index, Vector3(0.4, 0, 0))
	_put(game, 3, _static(game, 5))
	_tick(game, 0.1)
	game._end_game()
	game.force_finish()
	_check(_rankings == [[[1, 2], [3]]], "Gleiche Höhe ist kein Gleichstand: %s" % [_rankings])
	game.free()
	game = _start(2)
	game._elapsed = 20.0
	game._flow.height = 5.0
	_tick(game, 0.1) # beide noch am Boden
	game.force_finish()
	_check(_rankings == [[[1, 2]]], "Gleichzeitig verbrannt ist kein Gleichstand: %s" % [_rankings])
	game.free()


## Allein: Die Runde läuft, bis die Lava einen hat oder die Zeit um ist.
func _test_alone() -> void:
	var game := _start(1)
	_tick(game, 5.0)
	_check(not game._game_over, "Allein endet die Runde sofort")
	_tick(game, 25.0)
	_check(game._game_over and game._out_time.get(1, 0.0) > Lava.GRACE + 3.0, "Wer am Boden bleibt, verbrennt nicht oder zu früh: %s" % [game._out_time])
	game.force_finish()
	_check(_rankings == [[[1]]], "Allein keine Wertung")
	game.free()
	game = _start(1)
	game._elapsed = Lava.TIME_LIMIT - 0.1
	_put(game, 1, _static(game, 15))
	_tick(game, 0.3)
	_check(game._game_over and game._alive == [1], "Allein durchgehalten, Runde läuft weiter")
	game.free()


func _test_teams() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	game._elapsed = 40.0
	game._eliminate([1] as Array[int])
	game._elapsed = 50.0
	game._eliminate([3] as Array[int])
	_put(game, 2, _static(game, 10))
	_put(game, 4, _static(game, 12))
	_tick(game, 0.1)
	_check(not game._game_over, "Runde endet, obwohl beide Teams klettern")
	game._elapsed = Lava.TIME_LIMIT
	_tick(game, 0.05)
	game.force_finish()
	_check(_rankings == [[[3, 4], [1, 2]]], "Team des Höchsten gewinnt nicht: %s" % [_rankings])
	game.free()


## Wer geht, während ein Brocken auf ihn zufliegt oder er im Geysir hängt, hinterlässt nichts.
func _test_leaver() -> void:
	var game := _start(3)
	for id in [1, 2, 3]:
		_put(game, id, _static(game, 8, id))
	_tick(game, 0.1)
	game._on_boulder(Vector3(0, 9, 0), game._avatars.get_avatar(3).global_position, 1)
	game._send_flying(game._avatars.get_avatar(3), Vector3(0, 12, 0))
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	await get_tree().process_frame
	_tick(game, 1.5, func() -> void:
		for id in [1, 2]:
			_put(game, id, _static(game, 8, id)))
	_check(game._alive == [1, 2] and game._flights.is_empty() and game._stand.size() == 2 and not game._game_over, "Weggang bringt die Runde durcheinander")
	NetworkManager.players.erase(1)
	game.on_player_left(1)
	_tick(game, 0.1)
	_check(game._game_over and game._alive == [2], "Der letzte Verbliebene gewinnt nicht")
	game.force_finish()
	_check(_rankings.size() == 1 and _rankings[0][0] == [2], "Rangliste nach Weggang: %s" % [_rankings])
	game.free()


func _test_force_finish() -> void:
	var game := _start(3)
	_tick(game, 1.0)
	game.force_finish()
	game.force_finish()
	_check(_rankings.size() == 1 and game.is_finished(), "force_finish liefert nicht genau einmal")
	game.free()


# --- Netz ---------------------------------------------------------------------------------------------------------

## Ein Client bekommt die Meldungen des Servers verspätet: Er zeigt denselben Krater, dieselben Blöcke, dieselbe Lava.
func _test_client() -> void:
	var server := _start(2, [], 55)
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	var client := _start(2, [], 55)
	_check(var_to_str(client._plan.blocks) == var_to_str(server._plan.blocks), "Client baut einen anderen Krater")
	var other := Plan.new(56)
	_check(var_to_str(other.blocks) != var_to_str(server._plan.blocks), "Andere Saat, gleicher Krater")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var waiting: Array = [] # [Ankunft, Aufruf]
	var known: Array = server._live.map(func(live: Dictionary) -> int: return live["state"])
	var arrival := 0.0
	var worst := 0.0
	var levels := { 1: 2, 2: 2 }
	for step in roundi(45.0 / DT):
		NetworkManager.mode = NetworkManager.Mode.HOST
		var time := step * DT
		for id in [1, 2]: # beide klettern im Takt, einer trödelt
			if step % (75 if id == 1 else 110) == 0:
				levels[id] += 1
			_put(server, id, server._plan.levels[levels[id]][0])
			client._avatars.get_avatar(id).global_position = server._avatars.get_avatar(id).global_position
		if step % 400 == 399:
			server._server_stomp(1, server._plan.levels[levels[1]][0])
		server._physics_process(DT)
		server._process(DT)
		if server._game_over:
			break
		arrival = maxf(arrival, time + rng.randf_range(0.03, 0.3)) # in Reihenfolge, wie ENet
		for index in server._built:
			if known[index] != server._live[index]["state"]:
				known[index] = server._live[index]["state"]
				waiting.append([arrival, client._rpc_block.bind(index, known[index])])
		if step % 12 == 0 and rng.randf() < 0.8: # jedes fünfte Paket geht verloren
			waiting.append([arrival, client._rpc_lava.bind(server._elapsed, server._flow.height, server._flow.rate)])
		NetworkManager.mode = NetworkManager.Mode.CLIENT
		while not waiting.is_empty() and waiting[0][0] <= time:
			waiting.pop_front()[1].call()
		client._physics_process(DT)
		client._process(DT)
		worst = maxf(worst, absf(client._flow.height - server._flow.height))
	for entry: Array in waiting:
		entry[1].call()
	_check(server._elapsed > 40.0 and server._flow.height > 3.0, "Die Partie lief nicht (%.1f s)" % server._elapsed)
	_check(worst < 0.4, "Lava des Clients liegt %.2f m daneben" % worst)
	var busy := 0
	var wrong := 0
	for index in range(server._cleared, server._built):
		busy += int(server._live[index]["state"] != Game.State.WHOLE)
		wrong += int(client._live[index]["state"] != server._live[index]["state"])
	_check(wrong == 0, "%d Blöcke stehen beim Client anders" % wrong)
	# Unsinn und Verspätetes darf nichts anrichten
	client._rpc_block(-3, 1)
	client._rpc_block(999999, 1)
	client._rpc_block(0, 1)
	client._rpc_geyser(-1, 5)
	client._rpc_geyser(3, 99999)
	client._rpc_geyser_burst([1])
	client._rpc_boulder(Vector3.ZERO, Vector3.ONE, 77)
	client._rpc_pushed(77, Vector3.ONE)
	client._rpc_stomped(77, 5)
	client._rpc_eliminated([2])
	client._rpc_eruption()
	client._rpc_game_over({ 1: server._plan.levels[levels[1]][0], 9: -1 })
	client._process(DT)
	_check(client._game_over and client._alive == [1], "Client zeigt das Ende nicht")
	client._rpc_player_left(1)
	client._process(DT)
	NetworkManager.mode = NetworkManager.Mode.HOST
	server.free()
	client.free()


# --- Ganze Runden ----------------------------------------------------------------------------------------------------

func _test_bots() -> void:
	_hurry(true)
	for count: int in [1, 4, 12]:
		var game := _start(count, [], 30 + count)
		game.set_physics_process(true)
		seed(count) # dieselben Bots in jedem Lauf
		for id: int in game.players:
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar.collision_mask = 1
			avatar.controls_enabled = true
			avatar.set_physics_process(true)
			game.make_bot(avatar)
		# Der Server rechnet mit jedem Physikschritt. Liefe er je Bild, wären das auf einem vollen Rechner im Zeitraffer
		# bis zu 64 Schritte, also gut eine Sekunde am Stück: Blöcke und Lava sprängen, und die Bots fielen reihenweise.
		for step in roundi((Lava.TIME_LIMIT + 2.0) / DT):
			await get_tree().physics_frame
			game._process(DT)
			if game._game_over:
				break
		_check(game._game_over and game._elapsed <= Lava.TIME_LIMIT + 1.0, "%d Bots: Runde endet nicht (%.0f s)" % [count, game._elapsed])
		_check(game._elapsed > 30.0, "%d Bots: Runde schon nach %.0f s vorbei" % [count, game._elapsed])
		print("%d Bots: %.1f s, %d übrig, Höchster bei %.0f m" % [count, game._elapsed, game._alive.size(), game._highest()])
		game.free()
	_hurry(false)
