extends Node
## U-Bahn von Mongo Royale: Fahrplan, Türen, Mitfahren, Tod auf den Gleisen, Zone unter der Erde, spätes Dazukommen, Kisten
## im Zug, Bots.
##   godot --headless --path . res://tools/royale_ubahn_test.tscn
## Testlauf-Zeit: 400

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const Line := BrMetro.Line
const Step := Line.Step
const CmdLine := preload("res://core/cmdline.gd")
const DELTA := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _done: Array = []


func _ready() -> void:
	_test_line()
	await _test_room()
	await _test_ride()
	await _test_reports()
	await _test_death_and_zone()
	await _test_loot()
	await _test_late_client()
	await _test_bots()
	# Ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == ["line", "room", "ride", "reports", "death", "loot", "late", "bots"], "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Fahrplan ------------------------------------------------------------------------------------------------

func _test_line() -> void:
	var line := Line.new()
	for i in Line.STATIONS.size():
		_check((line.at(line.stops[i])[0] as Vector2).distance_to(Line.STATIONS[i]["at"]) < 0.1, "Haltestelle %d liegt neben der Strecke" % i)
	for train in Line.TRAINS:
		var seen := {}
		var last := line.wagon_transform(train, 0, line.train_at(train, 0.0)["s"])
		var opened := 0
		var old_step: int = line.train_at(train, 0.0)["step"]
		var t := 0.0
		while t < line.period:
			t += DELTA
			var state := line.train_at(train, t)
			var now := line.wagon_transform(train, 0, state["s"])
			if now.origin.distance_to(last.origin) > Line.SPEED * DELTA * 1.2:
				_check(false, "Zug %d springt bei %.1f s um %.1f m" % [train, t, now.origin.distance_to(last.origin)])
				break
			if state["door"] > 0.0 and (state["speed"] > 0.0 or now.origin.distance_to(last.origin) > 0.01):
				_check(false, "Zug %d fährt mit offenen Türen" % train)
				break
			if state["step"] == Step.OPEN and old_step != Step.OPEN:
				opened += 1
				seen[state["stop"]] = true
			old_step = state["step"]
			last = now
		_check(seen.size() == Line.STATIONS.size() and opened == Line.STATIONS.size(), "Zug %d hält an %d Orten, %d-mal" % [train, seen.size(), opened])
		_check(absf(line.wait_for(train, line.train_at(train, 12.0)["stop"], 12.0) - line.train_at(train, 12.0)["eta"]) < 0.01, "Anzeige zählt falsch")
	# Ein Fehler im Shader fiele sonst erst am Bildschirm auf; auch ohne Grafik übersetzt Godot ihn und kennt dann seine Werte
	var shader: Shader = load("res://minigames/battle_royale/br_metro.gdshader")
	_check(shader.get_shader_uniform_list().size() == 3, "Shader der U-Bahn übersetzt nicht")
	_done.append("line")


# --- Platz ----------------------------------------------------------------------------------------------------------

## Kein Wagen streift Wand, Bahnsteig oder den Gegenzug; man kommt jede Treppe hinunter; der Boden trägt überall.
func _test_room() -> void:
	var map := BrMap.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, false)
	var metro := BrMetro.new()
	root.add_child(metro)
	metro.setup(map)
	metro.position.y = 0.0
	for wagon in metro._wagons: # nur die festen Teile prüfen
		wagon.collision_layer = 0
	for i in 3:
		await get_tree().physics_frame
	var space := root.get_world_3d().direct_space_state
	var hull := BoxShape3D.new()
	hull.size = Vector3(BrMetro.INSIDE.x * 2.0, 2.6, BrMetro.INSIDE.z * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = hull
	query.collision_mask = 1
	var hits: Array = []
	var tight := INF
	for k in int(metro.line.length):
		var both: Array[Transform3D] = []
		for train in 2:
			var at := metro.line.wagon_transform(train, 1, k)
			both.append(at)
			query.transform = at.translated(Vector3.UP * 1.36)
			if not space.intersect_shape(query, 1).is_empty():
				hits.append([train, k])
		for z in range(-5, 6): # Ecken und Seiten des Gegenzugs
			for x: float in [-1.42, 1.42]:
				var p := both[0].affine_inverse() * (both[1] * Vector3(x, 0, z * 1.05))
				if absf(p.z) < BrMetro.INSIDE.z:
					tight = minf(tight, absf(p.x) - BrMetro.INSIDE.x)
	_check(hits.is_empty(), "Wagen streift die Wand an %d Stellen: %s" % [hits.size(), hits.slice(0, 8)])
	_check(tight > 0.25, "Züge kommen sich auf %.2f m nahe" % tight)
	for rings: Array in metro.tunnels:
		for k in range(3, rings.size() - 3, 3):
			var at := Vector3(rings[k][1].x, -5.0, rings[k][1].y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 6.0, 1))
			if hit.is_empty() or absf(hit["position"].y - Line.BED) > 0.05 or not metro.contains(at):
				_check(false, "Tunnel ohne Boden bei %.0v" % at)
				break
	for i in map.entrances.size():
		var stair: Array = map.entrances[i][0]
		var level: float = map.entrances[i][1]
		var steepest := 0.0
		var last := 0.0
		for k in 27:
			var v: float = lerpf(stair[4] + stair[2] * 1.5, stair[3] - stair[2] * 1.5, k / 26.0)
			var p := Line.place(stair[0], stair[1], v)
			# Über dem Loch von oben, davor und am hinteren Rand unter der Decke
			var under: bool = (v - stair[4]) * stair[2] < -Line.HOLE_LONG + 0.5
			var from := Vector3(p.x, Line.CEILING - 0.1 if under else level + 2.5, p.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 14.0, 1))
			var y: float = hit["position"].y if not hit.is_empty() else -99.0
			if k > 0:
				steepest = maxf(steepest, absf(y - last) / (15.0 / 26.0))
			last = y
		_check(absf(last - Line.PLATFORM) < 0.05 and steepest < 0.98, "Treppe %d (Haltestelle %s): endet bei %.2f, Steigung %.2f" % [i, Line.STATIONS[stair[0]]["place"], last, steepest])
	root.free()
	_done.append("room")


# --- Echte Runde ----------------------------------------------------------------------------------------------------------

func _start(ids: Array, teams: Array = []) -> Minigame:
	var script: Variant = load("res://minigames/battle_royale/battle_royale.gd")
	script.big_from = 5 # die Stellen hier gehören zur kleinen Insel, auch mit 4 Spielern
	if not get_tree().root.has_node("Main"):
		var main := Node.new()
		main.name = "Main"
		var world := Node3D.new()
		world.name = "World"
		main.add_child(world)
		get_tree().root.add_child.call_deferred(main)
		await get_tree().process_frame
	GameManager.set_process(false)
	CmdLine.get_args()["minigame"] = "battle_royale"
	CmdLine.get_args()["mode"] = "solo"
	CmdLine.get_args()["mutation"] = "aus"
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.players.clear()
	for id: int in ids:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager._start_round()
	if not teams.is_empty():
		GameManager._unload_minigame()
		GameManager._loaded_round = 0
		GameManager.teams = teams
		GameManager._set_phase(GameManager.Phase.INTRO)
	for i in 300:
		await get_tree().physics_frame
		if is_instance_valid(GameManager.minigame) and GameManager.minigame.has_node("Finale"):
			break
	var game: Minigame = GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set_process(false)
	game.set_physics_process(false)
	for id: int in game._avatars.avatars:
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		avatar.set_physics_process(false)
		avatar.controls_enabled = true
		game._phase[id] = game.Phase.GROUND
		_place(game, id, Vector3(20 + id * 3, game._map.ground_y(26, -104) + 0.02, -112))
	game._loot._drop_times.clear()
	return game


func _stop() -> void:
	GameManager._on_disconnected("")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	await get_tree().process_frame


func _place(game: Minigame, id: int, at: Vector3) -> void:
	game._avatars.force_position(id, at)
	game._avatars.get_avatar(id).teleport(at, 0.0)


## Spieluhr stellen, die Züge springen mit.
func _set_time(game: Minigame, t: float) -> void:
	game._clock = t
	game._metro.step(0.0, t, null, null, -1)
	game._metro.time = t
	game._metro.step(0.0, t, null, null, -1)


## Nächster Zeitpunkt, zu dem Zug 0 in diesem Schritt ist.
func _find(game: Minigame, step: int, train := 0) -> float:
	var t: float = game._metro.time + 0.1
	while game._metro.line.train_at(train, t)["step"] == step:
		t += 0.05
	while game._metro.line.train_at(train, t)["step"] != step:
		t += 0.05
	return t


## Einen Schritt der eigenen Figur samt Zug wie im Spiel.
func _tick(game: Minigame) -> void:
	game._clock += DELTA
	game._metro_tick(DELTA)
	game._avatars.local_avatar._physics_process(DELTA)


## Mitfahren über Kurven und mit Springen, dann an der nächsten Haltestelle hinauslaufen.
func _test_ride() -> void:
	var game := await _start([1, 2])
	var metro: BrMetro = game._metro
	var own: PlayerAvatar = game._avatars.local_avatar
	for train in 2:
		metro.ride = -1
		_set_time(game, _find(game, Step.OPEN, train))
		var first: int = metro.trains[train]["stop"]
		var frame: int = train * Line.WAGONS + 1
		var side := 1.0 if Line.door_sides(first).y == 1 else -1.0
		# Vom Bahnsteig durch die Tür laufen
		own.bot = true
		_place(game, 1, metro.frames[frame] * Vector3(side * 2.4, 0.02, BrMetro.DOORS_Z[0]))
		own.bot_brain = func(pos: Vector3) -> Vector2:
			var to := metro.frames[frame] * Vector3(0, 0, BrMetro.DOORS_Z[0]) - pos
			return Vector2(to.x, to.z).normalized() if Vector2(to.x, to.z).length() > 0.15 else Vector2.ZERO
		await get_tree().physics_frame
		for i in 90:
			_tick(game)
		_check(metro.ride == frame, "Zug %d: nach dem Hineinlaufen nicht im Wagen (%d)" % [train, metro.ride])
		own.bot_brain = func(_pos: Vector3) -> Vector2:
			own.bot_wants_jump = randf() < 0.05
			return Vector2.ZERO
		var drift := 0.0
		var lowest := INF
		var fastest := 0.0
		var rest := metro.frames[frame].affine_inverse() * own.global_position
		while metro.trains[train]["stop"] == first or metro.trains[train]["step"] != Step.OPEN:
			_tick(game)
			var here := metro.frames[frame].affine_inverse() * own.global_position
			drift = maxf(drift, Vector2(here.x - rest.x, here.z - rest.z).length())
			lowest = minf(lowest, here.y)
			fastest = maxf(fastest, metro.trains[train]["speed"])
			if metro.ride != frame:
				break
		_check(metro.ride == frame and drift < 0.3 and lowest > -0.05 and fastest > 17.0, "Zug %d: Mitfahrer verrutscht um %.2f m, tiefster Punkt %.2f, Wagen %d" % [train, drift, lowest, metro.ride])
		# Gegen die geschlossene Tür laufen hilft nicht
		var next: int = metro.trains[train]["stop"]
		side = 1.0 if Line.door_sides(next).y == 1 else -1.0
		own.bot_brain = func(pos: Vector3) -> Vector2:
			var to := metro.frames[frame] * Vector3(side * 2.8, 0, BrMetro.DOORS_Z[0]) - pos
			return Vector2(to.x, to.z).normalized()
		for i in 70:
			_tick(game)
		_check(metro.ride == -1 and metro.hall_at(own.global_position) == next and own.global_position.y > Line.PLATFORM - 0.1,
				"Zug %d: Aussteigen klappt nicht (Wagen %d, Haltestelle %d, Höhe %.2f)" % [train, metro.ride, metro.hall_at(own.global_position), own.global_position.y])
		# Wer beim Schließen drin bleibt und gegen die Tür drückt, bleibt drin
		_place(game, 1, metro.frames[frame] * Vector3(0, 0.02, BrMetro.DOORS_Z[0]))
		_set_time(game, _find(game, Step.SHUT, train) + 0.8)
		_place(game, 1, metro.frames[frame] * Vector3(0, 0.02, BrMetro.DOORS_Z[0]))
		metro.ride = frame
		var pushed := true
		for i in 240:
			_tick(game)
			pushed = pushed and BrMetro.is_inside(metro.frames[frame].affine_inverse() * own.global_position) and metro.ride == frame
		_check(pushed, "Zug %d: durch die geschlossene Tür gefallen" % train)
	await _stop()
	_done.append("ride")


## Meldungen eines Mitspielers: Der Server prüft Ein- und Aussteigen und die Lage im Wagen.
func _test_reports() -> void:
	var game := await _start([1, 2])
	var metro: BrMetro = game._metro
	var time := [100.0]
	var send := func(pos: Vector3) -> bool:
		time[0] += 0.05
		OS.delay_msec(40)
		return game._check_report(2, pos, 0.0, "run", time[0])
	var stay := func(net: Vector3) -> void:
		game._avatars.force_position(2, net)
	_set_time(game, _find(game, Step.SHUT) + 0.5)
	var stop: int = metro.trains[0]["stop"]
	var side := 1.0 if Line.door_sides(stop).y == 1 else -1.0
	var outside := metro.frames[1] * Vector3(side * 1.75, 0.02, BrMetro.DOORS_Z[0])
	# Fährt schon: niemand steigt mehr ein
	_place(game, 2, outside)
	_set_time(game, _find(game, Step.DRIVE) + 1.5)
	outside = metro.frames[1] * Vector3(side * 1.75, 0.02, BrMetro.DOORS_Z[0])
	_place(game, 2, outside)
	send.call(outside)
	_check(not send.call(metro.to_net(metro.frames[1] * Vector3(side * 1.2, 0.02, BrMetro.DOORS_Z[0]), 1)), "steigt in den fahrenden Zug ein")
	# Offene Türen
	_set_time(game, _find(game, Step.OPEN) + 0.5)
	stop = metro.trains[0]["stop"]
	side = 1.0 if Line.door_sides(stop).y == 1 else -1.0
	outside = metro.frames[1] * Vector3(side * 1.75, 0.02, BrMetro.DOORS_Z[0])
	game._guard.erase(2)
	_place(game, 2, outside)
	_check(send.call(outside), "steht auf dem Bahnsteig und wird abgelehnt")
	var net := metro.to_net(metro.frames[1] * Vector3(side * 1.3, 0.02, BrMetro.DOORS_Z[0]), 1)
	_check(send.call(net), "darf bei offenen Türen nicht einsteigen")
	stay.call(net)
	_check(game.ride_of(2) == 1 and game._avatars.position_of(2).distance_to(metro.frames[1] * Vector3(side * 1.3, 0.02, BrMetro.DOORS_Z[0])) < 0.02, "Netzposition falsch umgerechnet")
	# In voller Fahrt: kleine Schritte im Wagen gehen, der Zug zählt nicht als Tempo des Spielers
	_set_time(game, _find(game, Step.DRIVE) + 5.0)
	var fine := true
	for i in 12:
		_set_time(game, game._clock + 0.05)
		net.x -= side * 0.09
		fine = fine and send.call(net)
		stay.call(net)
	_check(fine and metro.trains[0]["speed"] > 10.0, "Mitfahrer wird bei Tempo %.0f abgelehnt" % metro.trains[0]["speed"])
	game._check_ground(2, game._avatars.position_of(2), DELTA)
	_check(game.ride_of(2) == 1, "Wandprüfung wirft den Mitfahrer hinaus")
	_check(not send.call(net + Vector3(0, 0, 9.0)), "steht neben dem Wagen und gilt als Mitfahrer")
	_check(not send.call(game._avatars.position_of(2)), "verlässt den fahrenden Zug")
	# Fremde Figur auf diesem Rechner: steht immer an ihrer Stelle im Wagen, egal wie der Zug sich bewegt
	var other: PlayerAvatar = game._avatars.get_avatar(2)
	other.remote_motion = null
	other._snapshots.clear()
	other.apply_remote(net, 0.0, "idle")
	other.net_position = net
	for i in 60:
		game._clock += DELTA
		metro.step(DELTA, game._clock, null, null, -1)
		other._physics_process(DELTA)
	_check(other.global_position.distance_to(metro.to_world(net)) < 0.02, "fremde Figur hängt %.2f m hinter ihrem Wagen" % other.global_position.distance_to(metro.to_world(net)))
	# Wer später dazukommt: gleiche Uhr, gleicher Zug
	var late := BrMetro.new()
	add_child(late)
	late.setup(game._map)
	late.step(DELTA, metro.time, null, null, -1)
	_check(late.frames[0].is_equal_approx(metro.frames[0]) and late.frames[5].is_equal_approx(metro.frames[5]) and late.trains[0]["door"] == metro.trains[0]["door"], "später dazugekommen: Zug steht woanders")
	late.free()
	# Kleine Unterschiede der Uhr gleichen sich ohne Sprung aus
	game._clock += 0.4
	var before := metro.frames[0].origin
	metro.step(DELTA, game._clock, null, null, -1)
	_check(metro.frames[0].origin.distance_to(before) < 0.6, "Zug springt beim Abgleich der Uhr um %.2f m" % metro.frames[0].origin.distance_to(before))
	for i in 240:
		game._clock += DELTA
		metro.step(DELTA, game._clock, null, null, -1)
	_check(absf(metro.time - game._clock) < 0.03, "Zuguhr läuft %.2f s daneben" % (metro.time - game._clock))
	await _stop()
	_done.append("reports")


func _test_death_and_zone() -> void:
	for teams: Array in [[], [[1, 2], [3, 4]]]:
		var game := await _start([1, 2, 3, 4], teams)
		var metro: BrMetro = game._metro
		_set_time(game, _find(game, Step.DRIVE) + 5.0)
		var front := metro.frames[0]
		_place(game, 1, front * Vector3(0, 0.02, 0)) # fährt mit
		game._avatars.force_position(1, metro.to_net(front * Vector3(0, 0.02, 0), 0))
		_place(game, 2, front * Vector3(0.4, Line.BED - Line.PLATFORM + 0.02, -BrMetro.INSIDE.z - 3.0)) # vor dem Zug
		var track := metro.line.at(metro.trains[0]["s"])
		_place(game, 3, Vector3(track[0].x, Line.BED + 0.02, track[0].y)) # zwischen den Gleisen
		game._run_over_tick()
		_check(game._died.is_empty(), "stirbt, bevor der Zug da ist: %s" % [game._died])
		for i in 20:
			game._clock += DELTA
			metro.step(DELTA, game._clock, null, null, -1)
			game._run_over_tick()
		_check(game._died.keys() == [2] and game._died[2][0] == game.Cause.TRAIN, "vom Zug erfasst: %s" % [game._died])
		game._flush_deaths()
		_check(not game._alive.has(2) and not game.is_down(2) and game._alive.has(1) and game._alive.has(3), "Tod auf den Gleisen gilt nicht sofort")
		# Ein stehender Zug tut niemandem etwas, am Bahnsteig steht man sicher
		_set_time(game, _find(game, Step.BRAKE) + 2.0)
		var stop: int = metro.trains[0]["stop"]
		var kind: int = Line.STATIONS[stop]["kind"]
		var edge := (Line.TRACK + Line.EDGE + 0.05) if kind == Line.Kind.SIDE else (Line.TRACK_ISLAND - Line.EDGE - 0.05)
		for v in range(-17, 18, 2):
			for u: float in [edge, -edge]:
				var p := Line.place(stop, u, v)
				_place(game, 3, Vector3(p.x, Line.PLATFORM + 0.02, p.y))
				for k in 8:
					_set_time(game, game._clock + 0.05)
					game._run_over_tick()
		_check(game._died.is_empty(), "stirbt auf dem Bahnsteig")
		# Zone zählt unten genauso, auch im Zug, und der Zug fährt weiter
		game._zone.centers.assign([Vector2.ZERO, Vector2(120, 120), Vector2(120, 120), Vector2(120, 120), Vector2(120, 120)])
		_set_time(game, 260.0)
		_place(game, 3, Vector3(0, Line.PLATFORM + 0.02, 1.0))
		game._avatars.force_position(4, metro.to_net(metro.frames[1] * Vector3(0, 0.02, 0), 1))
		var health: float = game._health[3]
		game._zone_tick(0.5)
		_check(game.in_zone_damage(3) and float(game._health[3]) < health, "kein Zonenschaden in der Haltestelle")
		_check(game.in_zone_damage(4) == game._zone.is_outside(metro.frames[1].origin, 260.0), "Zone zählt im Zug nicht an seiner Stelle")
		# Gewinnt jemand unten, entsteht das Schlussbild oben am Eingang
		_place(game, 3, Vector3(0, Line.PLATFORM + 0.02, 1.0))
		var figure: Node3D = game._finale_figure(3)
		_check(figure != null and figure.global_position.y > 1.5 and not metro.is_below(figure.global_position), "Sieger bleibt fürs Schlussbild unter der Erde")
		var was := metro.frames[0].origin
		_set_time(game, 268.0)
		_check(metro.frames[0].origin.distance_to(was) > 1.0 or metro.trains[0]["held"] >= 0.0, "Zug hält wegen der Zone")
		await _stop()
	_done.append("death")


func _test_loot() -> void:
	var game := await _start([1, 2])
	var metro: BrMetro = game._metro
	var loot = game._loot
	var rides: Array = loot._ride_list()
	_check(rides.size() == loot.RIDE_START, "%d Kisten im Zug zu Beginn" % rides.size())
	var number: int = rides[0][0]
	var frame := metro.frame_of(rides[0][1])
	_check(frame >= 0 and not loot.is_drop(number) and loot.open_drops().is_empty(), "Kiste im Zug gilt als Lootdrop")
	_set_time(game, _find(game, Step.DRIVE, frame / Line.WAGONS) + 5.0)
	var spot: Vector3 = metro.frames[frame] * (loot.RIDE_SPOT - Vector3(0, 0, 1.3))
	await get_tree().physics_frame
	_check(loot.nearest(spot).get("id") == number, "Kiste im Zug wird nicht angeboten: Wagen %d, Kiste %.1v, Spieler %.1v" % [frame, loot.at(rides[0][1]), spot])
	_check(not loot.server_open(number, spot + Vector3.UP * 8.0) and loot.server_open(number, spot), "Kiste im fahrenden Zug geht nicht auf")
	var inside: Array = loot.items.values().filter(func(e: Dictionary) -> bool: return metro.frame_of(e["pos"]) == frame)
	_check(inside.size() == 2, "%d Gegenstände im Wagen" % inside.size())
	_set_time(game, game._clock + 1.0)
	_check(inside.all(func(e: Dictionary) -> bool: return BrMetro.is_inside(metro.frames[frame].affine_inverse() * loot.at(e["pos"]))), "Beute bleibt im Tunnel zurück")
	# Granate im Wagen fliegt mit
	var from: Vector3 = metro.frames[frame] * Vector3(0, 1.2, 0)
	var p := { "kind": "grenade", "pos": from, "vel": Vector3(0.5, 1.0, 0.5), "node": null }
	for i in 60:
		game._clock += DELTA
		metro.step(DELTA, game._clock, null, null, -1)
		game._combat._fly(p, DELTA)
	_check(BrMetro.is_inside(metro.frames[frame].affine_inverse() * p["pos"]), "Granate fliegt aus dem Wagen: %.1v" % (metro.frames[frame].affine_inverse() * p["pos"]))
	# In jedem Wagen und überall auf der Strecke kommt man an die Kiste heran
	var blocked: Array = []
	for i in metro.frames.size():
		loot._on_ride_chest(700 + i, loot.RIDE_SPOT - Vector3(0, metro.FRAME * (i + 1), 0))
	for k in 60:
		_set_time(game, 40.0 + k * metro.line.period / 60.0)
		for i in metro.frames.size():
			var here: Vector3 = metro.frames[i] * (loot.RIDE_SPOT - Vector3(0, 0, 1.3))
			var chest: Vector3 = metro.frames[i] * loot.RIDE_SPOT
			if not loot.can_reach(here, chest, 2.4):
				var hit := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(here + Vector3.UP * 1.2, chest + Vector3.UP * 0.95, 1))
				blocked.append([i, snappedf(metro.time, 0.1), here.snappedf(0.1), metro.frames[i].affine_inverse() * hit["position"] if not hit.is_empty() else null, hit.get("normal"), hit.get("shape"),
						hit["collider"].get_parent().name if not hit.is_empty() else "", metro._wagons.find(hit.get("collider"))])
	_check(blocked.is_empty(), "Kiste im Zug versperrt, %d-mal: %s" % [blocked.size(), blocked.slice(0, 12)])
	# Mit der Zeit kommen neue dazu, höchstens eine volle je Wagen
	for i in 12:
		loot.server_ride_chest()
	var full: Array = loot._ride_list().filter(func(c: Array) -> bool: return not loot.chests[c[0]]["open"])
	_check(full.size() == metro.frames.size(), "%d volle Kisten in %d Wagen" % [full.size(), metro.frames.size()])
	await _stop()
	_done.append("loot")


## Fehlermeldungen von Godot zur Beute mitschreiben
class LootErrors extends Logger:
	var seen: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		if (code + rationale).contains("/Loot"):
			seen.append(code + rationale)


## Das Minispiel auf dem Rechner des anderen Spielers, nur so viel davon, wie br_loot.gd braucht
class Elsewhere extends Node3D:
	var real: Minigame

	func metro() -> BrMetro:
		return real._metro

	func clock() -> float:
		return real._clock

	func is_server() -> bool:
		return false

	func announce_drop(_pos: Vector3) -> void:
		pass


## Über eine echte Verbindung: Ein Client baut die Karte noch, der Server schickt ihm bis dahin keine Beute. Danach hat er alles,
## was inzwischen dazukam, und bekommt jede weitere Änderung.
func _test_late_client() -> void:
	var game := await _start([1, 2])
	var loot = game._loot
	var branch := Node.new()
	branch.name = "AndererRechner"
	get_tree().root.add_child(branch)
	var api := SceneMultiplayer.new()
	get_tree().set_multiplayer(api, branch.get_path())
	var server := ENetMultiplayerPeer.new()
	var port := 0
	for attempt in 20:
		port = 21000 + randi() % 9000
		if server.create_server(port, 2) == OK:
			break
	var own_api := multiplayer as SceneMultiplayer
	var before := own_api.multiplayer_peer
	var auth := own_api.auth_callback
	own_api.auth_callback = Callable() # hier ohne Versionsprüfung und Anmeldung
	own_api.multiplayer_peer = server
	var client := ENetMultiplayerPeer.new()
	client.create_client("127.0.0.1", port)
	api.multiplayer_peer = client
	var id := api.get_unique_id()
	await _wait(func() -> bool: return NetworkManager.is_peer_connected(id) and client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	NetworkManager.players[id] = { "name": "Client", "color": 3, "ready": true, "order": 9, "cosmetics": {} }
	GameManager._viewers.append(id)
	_check(GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id), "Testverbindung steht nicht")
	# Der Client lädt noch
	var errors := LootErrors.new()
	OS.add_logger(errors)
	var spot := Vector3(26, game._map.ground_y(26, -104) + 0.02, -112)
	loot.server_ride_chest()
	loot.spill([loot.Rules.make_item("pistol", 0), loot.Rules.make_item("sniper", 2)], spot, 0.0)
	loot.server_remove(loot.items.keys().max())
	loot.server_drop([Vector2(spot.x, spot.z), 10.0])
	await _wait(func() -> bool: return not errors.seen.is_empty(), 300)
	_check(errors.seen.is_empty(), "Beute an einen Client, der noch lädt: %s" % [errors.seen.slice(0, 2)])
	# Jetzt steht die Karte auch dort
	var at: Node = branch
	var path := get_tree().root.get_path_to(game)
	for i in path.get_name_count():
		var node: Node = Node.new() if i < path.get_name_count() - 1 else Elsewhere.new()
		node.name = path.get_name(i)
		at.add_child(node)
		at = node
	(at as Elsewhere).real = game
	var there = preload("res://minigames/battle_royale/br_loot.gd").new()
	there.name = "Loot"
	at.add_child(there)
	there.setup(at, game._map)
	_check(there.items.is_empty() and there._ride_list().is_empty(), "Client kennt die Beute schon vorher")
	there.request_snapshot()
	await _wait(func() -> bool: return not there.items.is_empty())
	_same_loot(loot, there, "nach dem Laden")
	_check(there._ride_list().size() == loot.RIDE_START + 1 and there.open_drops().size() == 1, "Kiste im Zug oder Lootdrop aus der Ladezeit fehlt")
	loot.server_ride_chest()
	loot.spill([loot.Rules.make_item("pistol", 1)], spot, 1.0)
	await _wait(func() -> bool: return there.items.size() == loot.items.size())
	_same_loot(loot, there, "im Spiel")
	_check(errors.seen.is_empty(), "Meldungen zur Beute: %s" % [errors.seen.slice(0, 2)])
	OS.remove_logger(errors)
	GameManager._viewers.erase(id)
	NetworkManager.players.erase(id)
	branch.free()
	client.close()
	server.close()
	own_api.multiplayer_peer = before
	own_api.auth_callback = auth
	await _stop()
	_done.append("late")


## Liegt beim Client dasselbe wie beim Server, und ist es auch zu sehen?
func _same_loot(loot: Node3D, there: Node3D, when: String) -> void:
	_check(there.items.keys() == loot.items.keys(), "%s: %d statt %d Gegenstände" % [when, there.items.size(), loot.items.size()])
	_check(there._ride_list() == loot._ride_list(), "%s: Kisten im Zug %s statt %s" % [when, there._ride_list(), loot._ride_list()])
	_check((there.items.values() + there.chests.values()).all(func(e: Dictionary) -> bool: return e["node"] != null and e["node"].is_inside_tree() and e["node"].visible), when + ": Beute ist nicht zu sehen") # Wagen blenden sich aus der Ferne aus


## Höchstens msec lang warten, bis ready stimmt.
func _wait(ready: Callable, msec := 5000) -> void:
	var end := Time.get_ticks_msec() + msec
	while not ready.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


## Bots: aus jeder Halle, von den Gleisen, aus dem Tunnel und aus dem Zug wieder nach oben, und oben an den Eingängen vorbei.
func _test_bots() -> void:
	var game := await _start([1, 2])
	var metro: BrMetro = game._metro
	var own: PlayerAvatar = game._avatars.local_avatar
	own.bot = true
	own.bot_brain = game._bot_brain
	var starts: Array = []
	for stop in Line.STATIONS.size():
		var kind: int = Line.STATIONS[stop]["kind"]
		for u: float in ([4.4, -4.4] if kind == Line.Kind.SIDE else [2.4, -2.4]):
			for v: float in [-16.0, 9.0]:
				starts.append([stop, _in_hall(stop, u, v, Line.PLATFORM), "Bahnsteig"])
		starts.append([stop, _in_hall(stop, 0.0 if kind == Line.Kind.SIDE else 4.5, 3.0, Line.BED), "Gleis"])
	for i in metro.tunnels.size():
		var ring: Array = metro.tunnels[i][mini(12, metro.tunnels[i].size() / 2)]
		starts.append([i, Vector3(ring[1].x, Line.BED + 0.05, ring[1].y), "Tunnel"])
	for start: Array in starts:
		_place(game, 1, start[1])
		metro.ride = -1
		game._health[1] = 100.0
		own.velocity = Vector3.ZERO
		var steps := 0
		while steps < 1500 and not metro.bot_way(own.global_position, metro.ride).is_empty():
			_tick(game)
			steps += 1
		_check(steps < 1500, "Bot kommt nicht nach oben: %s bei %s, jetzt %.1v" % [start[2], Line.STATIONS[start[0]]["place"], own.global_position])
	# An der Oberfläche quer über jeden Eingang
	for entry: Array in game._map.entrances:
		var area := Line.entrance(entry[0])
		for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			var from: Vector2 = area.get_center() - way * 30.0
			var to: Vector2 = area.get_center() + way * 30.0
			var here := from
			var fell := false
			for i in 1800:
				here += metro.bot_avoid(Vector3(here.x, entry[1], here.y), (to - here).normalized()) * 0.05
				fell = fell or Line.hole(entry[0]).has_point(here)
			# In der Stadt liegen zwei Eingänge auf einer Linie: Genau darauf entlang bleibt man dazwischen, dort hilft das Ausweichen im Spiel
			var between: bool = entry[0][0] == 0 and way.y == 0.0
			_check(not fell and (between or here.distance_to(to) < 1.0), "Bot läuft in den Eingang bei %s (%s)" % [Line.STATIONS[entry[0][0]]["place"], way])
	# Die Durchsage liegt nie auf der Karte, auch nicht auf der großen
	get_window().size = Vector2i(1280, 720)
	for big: bool in [true, false]:
		game._minimap.big = big
		game._place_map()
		game._metro_view._announce("Zug fährt ein.\n" + game._metro_view.MIND_THE_GAP, Vector3.ZERO)
		game._metro_view._panel.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
		var board: Rect2 = game._metro_view._panel.get_global_rect()
		_check(not board.intersects(game._minimap.get_global_rect()) and board.position.x > 0.0 and board.size.x > 300.0, "Durchsage %s auf der Karte %s" % [board, game._minimap.get_global_rect()])
	await _stop()
	_done.append("bots")


func _in_hall(stop: int, u: float, v: float, y: float) -> Vector3:
	var p := Line.place(stop, u, v)
	return Vector3(p.x, y + 0.05, p.y)
