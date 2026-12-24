extends Node
## Test von Sand Run ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/sand_run_test.tscn
## Prüft das Feld (Größe, Startplätze, Betreten, Wegbrechen, Kanten, verlorene Pakete), dass ein Client mit verspäteten
## Meldungen am Ende denselben Sand hat wie der Server, die echte Laufphysik (Stehenbleiben fällt, Rennen trägt, ein
## Sprung schafft zwei Felder und lädt dann), das nötige Tempo (Durchrennen trägt, Feld für Feld gehen bricht ein), die
## Töne zum Sprung (bereit, lädt noch), Ausscheiden, Sieg, Gleichstand, Teams, Weggang, Rekord, den sicheren Stand
## des Siegers und ganze Bot-Runden. Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/sand_run/sand_run.tscn")
const Game := preload("res://minigames/sand_run/sand_run.gd")
const Field := preload("res://minigames/sand_run/sand_field.gd")
const DT := 1.0 / 60.0
const SAND := Field.State.SAND
const GONE := Field.State.GONE

var _failed := 0
var _checks := 0
var _done := 0
var _rankings: Array = []


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	await get_tree().process_frame
	var tests: Array[Callable] = [_test_info, _test_field, _test_tread, _test_rescue, _test_reports, _test_same_sand, _test_walking,
			_test_pace, _test_jump, _test_jump_sounds, _test_rim, _test_out, _test_tie, _test_alone, _test_teams, _test_leaver, _test_timeout, _test_winner_stands, _test_bots]
	for test in tests:
		await test.call()
		_done += 1 # ein Skriptfehler bricht nur die eine Funktion ab, das darf nicht als bestanden gelten
	_check(_done == tests.size(), "nur %d von %d Prüfungen kamen bis zum Ende" % [_done, tests.size()])
	print("sand_run_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start(count: int, teams: Array = []) -> Game:
	NetworkManager.players.clear()
	for id in range(1, count + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	_rankings.clear()
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	var game: Game = GameScene.instantiate()
	for id in range(1, count + 1):
		game.players.append(id)
	game.teams = teams
	game.info = MinigameRegistry.get_info("sand_run")
	add_child(game)
	game.finished.connect(func(ranking: Array) -> void: _rankings.append(ranking))
	game.setup(game.players, teams)
	game.set_physics_process(false) # die Zeit stellt der Test
	return game


## Meldung eines fremden Spielers, als käme sie gerade vom Netz.
func _report(game: Game, id: int, pos: Vector3, anim := "run") -> void:
	var before: Array = game._avatars._latest[id]
	game._avatars._latest[id] = [pos, 0.0, anim, float(before[3]) + 0.05 if before.size() > 3 else 0.0]


func _tick(game: Game, seconds: float) -> void:
	for i in roundi(seconds / DT):
		game._physics_process(DT)


# --- Feld -------------------------------------------------------------------------------------------

func _test_info() -> void:
	var info := MinigameRegistry.get_info("sand_run")
	_check(info != null and info.min_players == 1 and info.max_players == 12 and info.supports_solo and info.supports_teams, "info.tres stimmt nicht")
	_check(info.get_preview() != null, "Menübild fehlt (assets/modi/sand_run.webp)")
	_check(Game.TIME_LIMIT + 5.0 <= info.max_duration, "Schlussbild passt nicht in max_duration")
	_check(info.record == MinigameInfo.Record.HIGHEST and info.record_max >= Game.TIME_LIMIT, "Rekord schneidet lange Runden ab")


func _test_field() -> void:
	for n in range(1, 13):
		var field := Field.new(n)
		if n > 1:
			_check(field.width > Field.width_for(n - 1), "%d Spieler: Feld wächst nicht" % n)
		var top := Array(field.states.slice(0, field.per_layer)).count(SAND)
		_check(top / n >= 65 or n == 1, "%d Spieler: nur %d Felder je Spieler" % [n, top / n])
		_check(field.standing(0) < field.standing(1) and field.standing(1) < field.standing(2), "%d Spieler: untere Ebenen sind nicht größer" % n)
		var starts := field.start_positions(n)
		var used := {}
		for i in n:
			var index := field.index_at(starts[i].x, starts[i].z, 0)
			_check(field.state(index) == SAND and not used.has(index), "%d Spieler: Startplatz %d nicht auf eigenem Sand" % [n, i + 1])
			used[index] = true
			_check(is_equal_approx(Vector2(starts[i].x, starts[i].z).length(), Vector2(starts[0].x, starts[0].z).length()),
					"%d Spieler: Startplätze verschieden weit von der Mitte" % n)
			for k in i:
				_check(starts[i].distance_to(starts[k]) > 3.0, "%d Spieler: Startplätze %d und %d zu nah" % [n, k + 1, i + 1])
		for index: int in [0, field.per_layer / 2, field.per_layer + field.size * 7 + 9]:
			var at := field.center(index)
			_check(field.index_at(at.x, at.z, index / field.per_layer) == index, "%d Spieler: Feld %d findet sich nicht wieder" % [n, index])


func _test_tread() -> void:
	var field := Field.new(4)
	var middle := field.index_at(0.3, 0.3, 0)
	var at := field.center(middle)
	_check(field.tread(at, at) == PackedInt32Array([middle]), "Betreten löst nicht genau das eigene Feld aus")
	_check(field.tread(at, at).is_empty(), "Feld löst zweimal aus")
	_check(field.advance(Field.SINK_TIME - 0.02).is_empty(), "Feld bricht zu früh weg")
	_check(field.advance(0.03) == PackedInt32Array([middle]) and field.states[middle] == GONE, "Feld bricht nach SINK_TIME nicht weg")
	# Drei verlorene Pakete: 1,3 m Lücke je Meldung, trotzdem fehlt kein Feld auf dem Weg
	field = Field.new(4)
	var row := field.index_at(-6.0, 0.3, 0)
	field.tread(field.center(row), field.center(row) + Vector3(6.0 * Field.TILE, 0, 0))
	for i in range(1, 7):
		_check(field.states[row + i] == Field.State.SINKING, "Feld %d auf dem Weg blieb liegen" % i)
	# Auf der Kante neben einem Loch stehen hilft nicht
	field = Field.new(4)
	middle = field.index_at(0.3, 0.3, 0)
	field.drop(middle)
	var edge := field.center(middle) + Vector3(0.5 * Field.TILE - 0.1, 0, 0)
	_check(field.tread(edge, edge) == PackedInt32Array([middle + 1]), "Nachbarfeld trägt, ohne auszulösen")
	_check(field.tread(field.center(middle) + Vector3.UP * 1.4, field.center(middle) + Vector3.UP * 1.4).is_empty(), "Figur in der Luft löst aus")
	_check(Field.layer_at(-Field.LAYER_SPACING) == 1 and Field.layer_at(-3.0) == -1, "Ebene falsch erkannt")


func _test_rescue() -> void:
	var field := Field.new(2)
	for pos: Vector3 in [Vector3(0, -3, 0), Vector3(40, 0, 0), Vector3(2, -19, 2)]:
		var safe := field.rescue(pos)
		var layer := 1 if pos.y == -3.0 else (0 if pos.y == 0.0 else 2)
		_check(safe.size() >= 9 and Array(safe).all(func(index: int) -> bool: return index / field.per_layer == layer),
				"Sicherer Stand bei %s auf falscher Ebene" % pos)


# --- Server ------------------------------------------------------------------------------------------

func _test_reports() -> void:
	var game := _start(3)
	game.start()
	var spot: Vector3 = game._field.start_positions(3)[1]
	var index: int = game._field.index_at(spot.x, spot.z, 0)
	_tick(game, Game.GRACE - 0.1)
	_check(game._field.states[index] == SAND, "Sand bricht schon in der Schonzeit")
	_tick(game, 0.2)
	_check(game._field.states[index] == Field.State.SINKING, "Wer stehen bleibt, löst sein Feld nicht aus")
	_tick(game, Field.SINK_TIME + 0.1)
	_check(game._field.states[index] == GONE, "Wer stehen bleibt, behält sein Feld")
	# Im Sprung bleibt der Sand darunter liegen, nach der Landung nicht
	var there := game._field.center(index + 3)
	_report(game, 2, there + Vector3.UP * 0.6, "jump")
	_tick(game, 0.1)
	_check(game._field.states[index + 3] == SAND, "Sprung löst den Sand darunter aus")
	_report(game, 2, there, "run")
	_tick(game, 0.02)
	_check(game._field.states[index + 3] == Field.State.SINKING, "Landung löst nicht aus")
	_check(game._field.states[index + 2] == SAND, "Übersprungenes Feld ausgelöst")
	game.free()


## Server und Client: Die Meldungen kommen gebündelt und ungleich verspätet, aber in Reihenfolge an.
func _test_same_sand() -> void:
	var server := _start(4)
	var client := _start(4)
	server.start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var waiting: Array = [] # [Ankunft, betreten, weg]
	var spots := {}
	for id in range(2, 5):
		spots[id] = server._field.start_positions(4)[id - 1]
	var time := 0.0
	var arrival := 0.0
	var behind := 0
	for step in 600:
		if step % 3 == 0:
			for id: int in spots:
				var way := Vector2.from_angle(step * 0.011 * id + id)
				spots[id] = (spots[id] as Vector3) + Vector3(way.x, 0, way.y) * PlayerAvatar.SPEED * 0.05
				_report(server, id, spots[id])
		server._send_left = 1000.0 # das Verschicken übernimmt der Test
		server._physics_process(DT)
		time += DT
		if step % 3 == 0:
			arrival = maxf(arrival, time + rng.randf_range(0.04, 0.35)) # zuverlässig und geordnet, wie ENet
			waiting.append([arrival, server._pressed, server._dropped])
			server._pressed = PackedInt32Array()
			server._dropped = PackedInt32Array()
		while not waiting.is_empty() and waiting[0][0] <= time:
			var packet: Array = waiting.pop_front()
			client._rpc_sand(packet[1], packet[2])
		behind += int(client._field.states != server._field.states)
		for index in server._field.states.size(): # nie weiter als der Server
			if client._field.states[index] > server._field.states[index]:
				_check(false, "Client ist dem Server voraus (Feld %d)" % index)
				break
	for packet: Array in waiting:
		client._rpc_sand(packet[1], packet[2])
	client._rpc_sand(server._pressed, server._dropped)
	_check(behind > 100, "Verzögerung hat nichts ausgemacht, Test prüft nichts")
	_check(server._field.standing(0) < server._field.standing(1) - 60, "Es ist kaum Sand gefallen")
	_check(client._field.states == server._field.states, "Client hat am Ende anderen Sand als der Server")
	for index in client._field.states.size():
		if (client._field.states[index] <= Field.State.SINKING) != client._view.is_solid(index):
			_check(false, "Kollision passt nicht zum Sand (Feld %d)" % index)
			break
	server.free()
	client.free()


# --- Laufen und Springen mit echter Physik ---------------------------------------------------------------

## Spieler 1 ist die eigene Figur; brain steuert sie. Läuft seconds und ruft each nach jedem Physikschritt.
func _run_own(game: Game, seconds: float, brain: Callable, each := Callable()) -> void:
	var own: PlayerAvatar = game._avatars.local_avatar
	own.bot = true
	own.bot_brain = brain
	own.controls_enabled = true
	for i in roundi(seconds / DT):
		await get_tree().physics_frame
		game._physics_process(DT)
		if each.is_valid():
			each.call()


func _test_walking() -> void:
	var game := _start(8)
	game._running = true
	game._elapsed = Game.GRACE
	var own: PlayerAvatar = game._avatars.local_avatar
	# Quer über die Ebene rennen: kommt ohne Hängenbleiben hinüber, dicht dahinter ist der Sand weg
	var from := Vector3(-10.0, 0.02, 0.4)
	own.teleport(from, 0.0)
	var slowest := [INF]
	var lowest := [0.0]
	var frame := [0]
	await _run_own(game, 2.6, func(_pos: Vector3) -> Vector2: return Vector2.RIGHT, func() -> void:
		frame[0] += 1
		if frame[0] > 20:
			slowest[0] = minf(slowest[0], own.velocity.x)
		lowest[0] = minf(lowest[0], own.global_position.y))
	_check(slowest[0] > PlayerAvatar.SPEED - 0.1 and lowest[0] > -0.1, "Beim Rennen hakt es: Tempo %.2f, Höhe %.2f" % [slowest[0], lowest[0]])
	var behind := game._field.index_at(own.global_position.x - 3.4, 0.4, 0)
	_check(game._field.states[behind] == GONE, "3,4 m hinter dem Läufer liegt noch Sand")
	# Stehen bleiben: in gut einer Sekunde eine Ebene tiefer, auch genau auf einer Ecke von vier Feldern
	for spot: Vector3 in [Vector3(0.3, 0.02, -6.0), Vector3(game._field.center(game._field.index_at(0.3, 6.0, 0))) + Vector3(0.6, 0.02, 0.6)]:
		own.teleport(spot, 0.0)
		await _run_own(game, 2.0, func(_pos: Vector3) -> Vector2: return Vector2.ZERO)
		_check(own.global_position.y < -2.0, "Wer bei %s stehen bleibt, fällt nicht (y %.2f)" % [spot, own.global_position.y])
	game.free()


## Durchrennen trägt, auch schräg über Ecken, in Schlangenlinien, im engen Kreis, aus dem Stand und nach dem Sturz auf die
## nächste Ebene. Wer Feld für Feld geht und dazwischen kurz anhält, bricht ein.
func _test_pace() -> void:
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	var game := _start(12) # die Stehenden der anderen brechen weit außen ein, abseits der Wege hier
	game._running = true
	game._crumble_quiet = INF # viele Töne im Zeitraffer bringen Godots Tonmischer ab und zu zum Absturz
	var own: PlayerAvatar = game._avatars.local_avatar
	for i in 6:
		var way := Vector2.from_angle(TAU * i / 6.0 + 0.4)
		var across := Vector3(way.x, 0, way.y)
		for style: String in ["geradeaus", "Schlangenlinie", "Kreis", "aus dem Stand", "nach dem Sturz", "Schritte"]:
			_refill(game)
			own.teleport(across * -7.0 + Vector3(0.3, 7.0 if style == "nach dem Sturz" else 0.02, 0.1 * i), 0.0)
			own.velocity = Vector3.ZERO
			# Anlauf in der Schonzeit, außer wenn das Loslaufen selbst geprüft wird
			game._elapsed = Game.GRACE - (0.0 if style in ["aus dem Stand", "nach dem Sturz"] else 0.3)
			var time := [0.0]
			var ground := [-1.0]
			var from := [own.global_position]
			var pause := [0.0]
			var lowest := [INF]
			await _run_own(game, 2.6, func(pos: Vector3) -> Vector2:
				time[0] += DT
				match style:
					"Schlangenlinie":
						return way.rotated(sin(time[0] * 5.0))
					"Kreis":
						return way.rotated(time[0] * PlayerAvatar.SPEED / 3.5) # in 2,6 s nicht ganz herum
					"nach dem Sturz": # erst gelandet, dann 0,1 s später los
						if ground[0] < 0.0 and pos.y < 0.05:
							ground[0] = time[0]
						return way if ground[0] >= 0.0 and time[0] - ground[0] >= 0.1 else Vector2.ZERO
					"Schritte": # ein Feld weit, ausbremsen, 0,1 s stehen
						pause[0] -= DT
						if pause[0] <= 0.0 and Vector2(pos.x - from[0].x, pos.z - from[0].z).length() >= Field.TILE - 0.4:
							pause[0] = 0.15 + 0.1
							from[0] = pos + across * 0.4
						return Vector2.ZERO if pause[0] > 0.0 else way
				return way, func() -> void: lowest[0] = minf(lowest[0], own.global_position.y))
			_check((lowest[0] < -0.6) == (style == "Schritte"), "%s, Richtung %d: tiefster Punkt %.2f" % [style, i, lowest[0]])
	game.free()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60


func _refill(game: Game) -> void:
	for index in game._field.states.size():
		if game._field.states[index] in [Field.State.SINKING, GONE]:
			game._field.restore(index)
			game._view.show_restored(index)
	game._field._due.clear()
	game._last_report.clear()


## Der Bereit-Ton kommt je Aufladung einmal, der Sperr-Ton nur beim Drücken während des Ladens. Beide nur für den Spieler
## an diesem Gerät, solange er lebt und die Runde läuft.
func _test_jump_sounds() -> void:
	var game := _start(8)
	var own: PlayerAvatar = game._avatars.local_avatar
	own.bot = false
	own.controls_enabled = true
	var heard := { "sprung_bereit": 0, "sprung_gesperrt": 0 }
	game.child_entered_tree.connect(func(node: Node) -> void:
		for sound: String in heard:
			if node is AudioStreamPlayer and (node as AudioStreamPlayer).stream == Sfx.SOUNDS[sound][0]:
				_check((node as AudioStreamPlayer).bus == Sfx.BUS, "%s hört nicht auf den Regler für Effekte" % sound)
				heard[sound] += 1)
	var tap := func() -> void: # ein Tastendruck, ein Physikschritt lang
		await get_tree().physics_frame
		Input.action_press("jump")
		game._physics_process(DT)
		await get_tree().physics_frame
		Input.action_release("jump")
		game._physics_process(DT)
	var wait := func(seconds: float) -> void:
		for i in roundi(seconds / DT):
			await get_tree().physics_frame
			game._physics_process(DT)
	var expect := func(ready: int, denied: int, when: String) -> void:
		_check(heard["sprung_bereit"] == ready and heard["sprung_gesperrt"] == denied, "%s: Töne %s statt %d/%d" % [when, heard, ready, denied])
	# Vor „Los!“
	game._jump_left[1] = 0.3
	await tap.call()
	await wait.call(0.5)
	expect.call(0, 0, "vor dem Start")
	game._jump_left.clear()
	game._running = true
	game._elapsed = -1000.0 # der Sand soll liegen bleiben
	own.teleport(Vector3(0.3, 0.02, 0.3), 0.0)
	own.velocity = Vector3.ZERO
	await wait.call(0.3)
	expect.call(0, 0, "ohne Sprung")
	# Absprung, gleich noch einmal gedrückt: stumm. Später gedrückt: gesperrt, Hämmern zählt einmal.
	await tap.call()
	await wait.call(0.2)
	_check(not own.is_on_floor() and not game.jump_ready(1), "Taste löst keinen Sprung aus")
	await tap.call()
	expect.call(0, 0, "in der Luft")
	await wait.call(0.8)
	for i in 4:
		await tap.call()
	expect.call(0, 1, "Hämmern während des Ladens")
	await wait.call(0.5)
	await tap.call()
	expect.call(0, 2, "zweiter Druck")
	await wait.call(3.0)
	expect.call(1, 2, "nach dem Laden")
	await tap.call()
	await wait.call(4.0)
	expect.call(2, 2, "zweiter Sprung")
	# Mitspieler, Bots, offenes Menü, Ausgeschiedene und das Spielende bleiben stumm
	var other: PlayerAvatar = game._avatars.get_avatar(2)
	other.is_local = true
	other.collision_mask = 1
	game._jump_left[2] = 0.7
	await tap.call()
	await wait.call(4.0)
	expect.call(3, 2, "Ladezeit einer anderen Figur")
	for case: String in ["Bot", "Menü", "versunken", "Spielende"]:
		var before := heard.duplicate()
		own.bot = case == "Bot"
		GameManager.local_menu_open = case == "Menü"
		if case == "versunken":
			game._alive.erase(1)
		else:
			game._alive.assign(game.players)
		if case == "Spielende":
			game._on_game_over(PackedInt32Array())
		own.jump_factor = 0.0
		game._jump_left[1] = 1.0
		await tap.call()
		await wait.call(1.2)
		var ready: int = 1 if case == "Menü" else 0 # dort läuft das Spiel weiter, nur die Taste zählt nicht
		expect.call(before["sprung_bereit"] + ready, before["sprung_gesperrt"], case)
	GameManager.local_menu_open = false
	game.free()


func _test_jump() -> void:
	var game := _start(8)
	game._running = true
	game._elapsed = -1000.0 # der Sand soll liegen bleiben
	var own: PlayerAvatar = game._avatars.local_avatar
	# Dauerndes Springen: höchstens ein Sprung je JUMP_RECHARGE
	var jumps := [0]
	var airborne := [0]
	var was := [false]
	own.teleport(Vector3(0.3, 0.02, 0.3), 0.0)
	await _run_own(game, 7.0, func(_pos: Vector3) -> Vector2:
		own.bot_wants_jump = true
		return Vector2.ZERO, func() -> void:
			var up := own.anim == "jump"
			jumps[0] += int(up and not was[0])
			was[0] = up
			airborne[0] += int(not own.is_on_floor()))
	_check(jumps[0] == 3, "%d Sprünge in 7 s Dauerspringen statt 3" % jumps[0])
	_check(airborne[0] < 7.0 / DT * 0.3, "Dauerspringer ist %d %% der Zeit in der Luft" % roundi(airborne[0] * DT / 7.0 * 100.0))
	# Aus dem Lauf über ein und zwei fehlende Reihen; rennend ohne Sprung fällt man schon in die erste
	for gap in 3:
		for jump: bool in [true, false]:
			game._jump_left.clear()
			own.jump_factor = Game.JUMP_FACTOR
			for index in game._field.states.size():
				game._field.restore(index)
				game._view.show_restored(index)
			var edge := game._field.center(game._field.index_at(0.3, 0.3, 0)).x - Field.TILE / 2.0
			for column in gap:
				for row in game._field.size:
					var index := game._field.index_at(edge + (column + 0.5) * Field.TILE, (row - game._field.size / 2.0 + 0.5) * Field.TILE, 0)
					if game._field.state(index) == SAND:
						game._field.drop(index)
						game._view.show_dropped(index)
			own.teleport(Vector3(edge - 5.0, 0.02, 0.3), 0.0)
			await _run_own(game, 1.6, func(pos: Vector3) -> Vector2:
				own.bot_wants_jump = jump and pos.x > edge - 0.35 and pos.x < edge
				return Vector2.RIGHT)
			_check((own.global_position.y > -0.2) == (jump or gap == 0), "%d Reihen Loch, %s: Höhe %.1f" % [gap, "mit Sprung" if jump else "ohne", own.global_position.y])
	game.free()


## Wer oben mit vollem Tempo über den Rand rennt und dann bremst, landet auf der nächsten Ebene.
func _test_rim() -> void:
	var game := _start(4)
	game._running = true
	game._elapsed = -1000.0
	var own: PlayerAvatar = game._avatars.local_avatar
	own.teleport(Vector3(0.3, 0.02, 0.3), 0.0)
	await _run_own(game, 4.0, func(pos: Vector3) -> Vector2: return Vector2.RIGHT if pos.y > -0.3 else Vector2.ZERO)
	_check(Field.layer_at(own.global_position.y) == 1 and own.is_on_floor(), "Über den Rand gerannt: Höhe %.1f statt Ebene 2" % own.global_position.y)
	game.free()


# --- Ausscheiden und Ende ------------------------------------------------------------------------------------

func _sink(game: Game, id: int) -> void:
	_report(game, id, Vector3(0, Game.OUT_Y - 0.1, 0), "fall")


func _test_out() -> void:
	var game := _start(3)
	game.start()
	_tick(game, 5.0)
	_report(game, 2, Vector3(0, Game.OUT_Y + 0.2, 0), "fall")
	_tick(game, 0.02)
	_check(game._alive.has(2), "Raus, bevor der Treibsand erreicht ist")
	_sink(game, 2)
	_tick(game, 1.0)
	_check(game._alive == [1, 3] and not game._game_over, "Der Versunkene ist nicht raus")
	_sink(game, 3)
	_tick(game, 0.05)
	_check(game._game_over and game._finale.is_running() and _rankings.is_empty(), "Kein Schlussbild, obwohl nur noch einer läuft")
	_check(game._record_entries.size() == 3 and absf(game._record_entries[1]["value"] - 5.0) < 0.1 and game._record_entries[0]["value"] > 5.9,
			"Rekordzeiten falsch: %s" % [game._record_entries])
	game.force_finish()
	game.force_finish()
	_check(_rankings == [[[1], [3], [2]]], "Rangliste falsch: %s" % [_rankings])
	game.free()


func _test_tie() -> void:
	var game := _start(3)
	game.start()
	_tick(game, 2.0)
	_sink(game, 2)
	_sink(game, 3)
	_tick(game, 0.02)
	game.force_finish()
	_check(_rankings == [[[1], [2, 3]]], "Gleichzeitig versunken ist nicht derselbe Platz: %s" % [_rankings])
	game.free()
	# Die letzten beiden zugleich: beide Erster, und das Schlussbild kommt ohne Figur aus
	game = _start(2)
	game.start()
	_tick(game, 2.0)
	game._avatars.local_avatar.global_position = Vector3(0, Game.OUT_Y - 0.1, 0)
	_sink(game, 2)
	_tick(game, 0.02)
	game.force_finish()
	_check(_rankings == [[[1, 2]]], "Letzte beide gleichzeitig: %s" % [_rankings])
	game.free()


func _test_alone() -> void:
	var game := _start(1)
	game.start()
	_tick(game, 3.0)
	_check(not game._game_over, "Allein endet die Runde sofort")
	game._avatars.local_avatar.global_position = Vector3(0, Game.OUT_Y - 0.1, 0)
	_tick(game, 0.02)
	_check(game._game_over and game.record_variant() == "1 Spieler", "Allein: Ende oder Rekord-Besetzung falsch")
	game.free()


func _test_teams() -> void:
	var game := _start(4, [[1, 2], [3, 4]])
	game.start()
	_tick(game, 2.0)
	_sink(game, 2)
	_tick(game, 1.0)
	_sink(game, 3)
	_tick(game, 1.0)
	_check(not game._game_over, "Ende, obwohl beide Teams noch jemanden haben")
	_sink(game, 4)
	_tick(game, 0.02)
	_check(game._record_entries.size() == 2 and game._record_entries[0]["ids"] == [1, 2], "Team-Rekord falsch: %s" % [game._record_entries])
	game.force_finish()
	_check(_rankings.size() == 1 and _rankings[0][0] == [1, 2] and _rankings[0].size() == 2, "Team-Rangliste falsch: %s" % [_rankings])
	game.free()


func _test_leaver() -> void:
	var game := _start(3)
	game.start()
	_tick(game, 2.0)
	NetworkManager.players.erase(2)
	game.on_player_left(2)
	_tick(game, 0.1)
	_check(game._alive == [1, 3] and not game._game_over, "Weggang nicht verarbeitet")
	NetworkManager.players.erase(3)
	game.on_player_left(3)
	_tick(game, 0.05)
	_check(game._game_over, "Allein übrig, aber die Runde läuft weiter")
	game.force_finish()
	_check(_rankings.size() == 1 and _rankings[0][0] == [1], "Rangliste nach Weggang: %s" % [_rankings])
	game.free()


func _test_timeout() -> void:
	var game := _start(3)
	game.start()
	_tick(game, 1.0)
	_sink(game, 2)
	_tick(game, 0.05)
	game.force_finish() # Zeitlimit des Frameworks
	_check(_rankings == [[[1, 3], [2]]], "Zeitlimit: %s" % [_rankings])
	game.free()


## Der Sieger bricht beim Jubeln nicht mehr ein, auch wenn sein Sand schon weg ist oder er gerade ganz unten durchfällt.
func _test_winner_stands() -> void:
	for height: float in [0.02, -4.0, Field.layer_y(2) - 3.0]:
		var game := _start(2)
		game.start()
		_tick(game, Game.GRACE + 0.1)
		var own: PlayerAvatar = game._avatars.local_avatar
		for index in game._field.states.size():
			game._field.drop(index)
			game._view.show_dropped(index)
		own.teleport(Vector3(1.0, height, 1.0), 0.0)
		_sink(game, 2)
		_tick(game, 0.02)
		for i in 90:
			await get_tree().physics_frame
			game._physics_process(DT)
		_check(own.is_on_floor() and Field.layer_at(own.global_position.y) >= 0, "Sieger auf Höhe %.1f fällt noch (y %.1f)" % [height, own.global_position.y])
		game.free()


# --- Bots ------------------------------------------------------------------------------------------------

## Ganze Runden, alle Figuren Bots mit echter Laufphysik, achtfaches Tempo bei gleichen Schritten.
func _test_bots() -> void:
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 480
	for count: int in [2, 6]:
		seed(count)
		var game := _start(count)
		for avatar: PlayerAvatar in game._avatars.avatars.values():
			avatar.is_local = true
			avatar.collision_layer = 2
			avatar.collision_mask = 1
			avatar.controls_enabled = true
			game.make_bot(avatar)
		game._running = true
		while not game._game_over:
			await get_tree().physics_frame
			game._physics_process(DT)
		_check(game._elapsed > 15.0 and game._elapsed < 90.0, "%d Bots: Runde dauert %.0f s" % [count, game._elapsed])
		_check(game._alive.size() <= 1, "%d Bots: Ende mit %d Läufern" % [count, game._alive.size()])
		_check(game._out_time.values().min() > 8.0, "%d Bots: einer versinkt schon nach %.1f s" % [count, game._out_time.values().min()])
		game.free()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
