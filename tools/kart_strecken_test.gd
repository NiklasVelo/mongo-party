extends Node
## Test der Strecken im Kartrennen ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kart_strecken_test.tscn
## Prüft für jede Strecke: Form (Länge, Abstand getrennter Teile), Auswahl über die Rundensaat,
## Startaufstellung für 12, Bots schaffen Runden, niemand kommt aus der Begrenzung oder unter die
## Fahrbahn, und das Sicherheitsnetz setzt verlorene Karts zurück. Endet mit 0 (alles gut) oder 1.

const KartScene := preload("res://minigames/kartrennen/kartrennen.tscn")
const Track := preload("res://minigames/kartrennen/track.gd")
const CmdLine := preload("res://core/cmdline.gd")
const STEP := 1.0 / 60.0
## Getrennte Streckenteile (mehr als so viele Meter Strecke dazwischen) ...
const APART_ARC := 70.0
## ... liegen mindestens so weit auseinander: zwei Begrenzungen plus Luft
const MIN_GAP := Track.LIMIT * 2.0 + 6.0

var _failed := 0
var _checks := 0


func _ready() -> void:
	await get_tree().process_frame # Geräusche brauchen einen fertigen Baum
	NetworkManager.mode = NetworkManager.Mode.HOST
	_test_shapes()
	_test_pick()
	for index in Track.LAYOUTS.size():
		_test_grid(index)
		_test_bot_laps(index)
		_test_walls(index)
		_test_rescue(index)
	CmdLine.get_args().erase("course")
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _new_game(index: int, count := 1) -> Node:
	CmdLine.get_args()["course"] = str(index)
	var game: Node = KartScene.instantiate()
	var players: Array[int] = [NetworkManager.local_id()]
	for i in count - 1:
		players.append(100 + i)
	game.players = players
	game.set_process(false)
	game.set_physics_process(false)
	add_child(game)
	game.setup(players, [])
	game.set("_running", true)
	return game


# --- Form ------------------------------------------------------------------------------------

func _test_shapes() -> void:
	_check(Track.LAYOUTS.size() >= 3, "zu wenige Strecken")
	var names := {}
	for index in Track.LAYOUTS.size():
		var track := Track.new(index)
		var name: String = track.layout["name"]
		names[name] = true
		_check(track.index == index and track.count() > 100, "%s: keine Stützpunkte" % name)
		# Rekord (3 Runden ab 55 s) und Bestenliste (Runde ab 18 s) sollen auf jeder Strecke gelten
		_check(track.length > 650.0 and track.length < 950.0, "%s: Länge %.0f m" % [name, track.length])
		var n := track.count()
		var gap := INF
		for i in n:
			for j in range(i + 1, n):
				var arc := minf(track.cum[j] - track.cum[i], track.length - (track.cum[j] - track.cum[i]))
				if arc > APART_ARC:
					gap = minf(gap, track.points[i].distance_to(track.points[j]))
		print("%-14s %4.0f m, %d Stützpunkte, getrennte Teile mind. %.1f m auseinander" % [name, track.length, n, gap])
		_check(gap >= MIN_GAP, "%s: Streckenteile nur %.1f m auseinander" % [name, gap])
		_check(track.boost_spots.size() >= 3, "%s: zu wenige Boost-Felder" % name)
		for spot: Vector2 in track.boost_spots:
			_check(absf(track.lateral(spot, track.nearest(spot))) < Track.HALF_WIDTH - 1.0, "%s: Boost-Feld neben der Fahrbahn" % name)
		# Optik: baut ohne Fehler, Deko steht nicht auf der Fahrbahn
		var root := Node3D.new()
		add_child(root)
		track.build(root)
		var on_road := 0
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is BoxMesh or mi.mesh is CylinderMesh or mi.mesh is SphereMesh:
				var p := Vector2(mi.global_position.x, mi.global_position.z)
				var d := track.points[track.nearest(p)].distance_to(p)
				if d < Track.LIMIT and mi.global_position.y > 0.3 and d > 0.0 and not _is_fixture(track, p):
					on_road += 1
		_check(on_road == 0, "%s: %d Deko-Teile innerhalb der Begrenzung" % [name, on_road])
		root.free()
	_check(names.size() == Track.LAYOUTS.size(), "Streckennamen doppelt")
	_check(Track.new().index == 0, "Standard ist nicht die erste Strecke")


## Tor über Start/Ziel und Boost-Felder gehören auf die Strecke.
func _is_fixture(track: Track, p: Vector2) -> bool:
	if p.distance_to(track.points[0]) < Track.HALF_WIDTH + 3.0:
		return true
	return track.boost_spots.any(func(s: Vector2) -> bool: return s.distance_to(p) < 3.0)


# --- Auswahl ---------------------------------------------------------------------------------

func _test_pick() -> void:
	var seen := {}
	for s in 60:
		var seed := randi()
		_check(Track.pick(seed) == Track.pick(seed), "Auswahl nicht gleich bei gleicher Saat")
		seen[Track.pick(seed)] = true
	_check(seen.size() == Track.LAYOUTS.size(), "nicht jede Strecke kommt dran: %s" % [seen.keys()])
	_check(Track.pick(-7) >= 0, "negative Saat")
	# Ohne --course entscheidet die Rundensaat, die der Server allen schickt
	CmdLine.get_args().erase("course")
	var before := GameManager.round_seed
	for s in Track.LAYOUTS.size() * 2:
		GameManager.round_seed = 1000 + s
		_check(GameManager._get_state()["round_seed"] == 1000 + s, "Rundensaat fehlt im Zustand für die Clients")
		var game: Node = KartScene.instantiate()
		var players: Array[int] = [NetworkManager.local_id()]
		game.players = players
		game.set_process(false)
		game.set_physics_process(false)
		add_child(game)
		game.setup(players, [])
		var track: Track = game.get("_track")
		_check(track.index == Track.pick(1000 + s), "Saat %d: falsche Strecke %d" % [1000 + s, track.index])
		_check(game.get("_lap_timer").get("_track") == track, "Rundenzeit misst auf der alten Strecke")
		var want := "" if track.index == 0 else String(track.layout["name"])
		_check(game.record_variant() == want, "Rekord-Variante: %s" % game.record_variant())
		var env: Environment = (game.get_node("WorldEnvironment") as WorldEnvironment).environment
		_check((env.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color == track.layout["sky_horizon"], "Himmel passt nicht")
		game.free()
	GameManager.round_seed = before
	# Die Szene selbst bleibt unverändert (sonst färbt eine Strecke die nächste)
	var fresh: Node = KartScene.instantiate()
	var sky := (fresh.get_node("WorldEnvironment") as WorldEnvironment).environment.sky.sky_material as ProceduralSkyMaterial
	_check(sky.sky_horizon_color == Track.LAYOUTS[0]["sky_horizon"], "Szene wurde verändert")
	fresh.free()


# --- Startaufstellung ------------------------------------------------------------------------

func _test_grid(index: int) -> void:
	var game := _new_game(index, 12)
	var track: Track = game.get("_track")
	var name: String = track.layout["name"]
	var karts: Dictionary = game.get("_karts")
	_check(karts.size() == 12, "%s: nicht 12 Karts" % name)
	var spots: Array[Vector2] = []
	for id: int in karts:
		var p: Vector3 = karts[id].position
		var p2 := Vector2(p.x, p.z)
		var i := track.nearest(p2)
		_check(absf(track.lateral(p2, i)) < Track.HALF_WIDTH - 1.0, "%s: Startplatz neben der Fahrbahn" % name)
		_check(i > track.count() * 0.75, "%s: Startplatz nicht vor der Ziellinie" % name)
		_check(absf(wrapf(karts[id].rotation.y - track.heading(i), -PI, PI)) < 0.3, "%s: Kart steht schief" % name)
		for other in spots:
			_check(other.distance_to(p2) > 2.5, "%s: Startplätze zu dicht" % name)
		spots.append(p2)
		_check(game.get("_sv_lap")[id] == -1, "%s: Startrunde falsch" % name)
	game.free()


# --- Fahren ----------------------------------------------------------------------------------

## Ein Bot fährt zwei Runden; er bleibt immer innerhalb der Begrenzung und auf der Fahrbahnhöhe.
func _test_bot_laps(index: int) -> void:
	var game := _new_game(index)
	var track: Track = game.get("_track")
	var name: String = track.layout["name"]
	game.set("_is_bot", true)
	game.set("_bot_offset", 0.0)
	var n := track.count()
	var time := 0.0
	var crossings: Array[float] = []
	var worst := 0.0
	var lowest := INF
	while time < 150.0 and crossings.size() < 3:
		var hint: int = game.get("_hint")
		game.call("_drive", STEP)
		time += STEP
		var pos: Vector3 = game.get("_pos")
		var now: int = game.get("_hint")
		worst = maxf(worst, track.points[track.nearest(Vector2(pos.x, pos.z))].distance_to(Vector2(pos.x, pos.z)))
		lowest = minf(lowest, pos.y)
		if hint > n * 0.75 and now < n * 0.25:
			crossings.append(time)
	_check(crossings.size() == 3, "%s: Bot schafft keine zwei Runden (%d Linien in %.0f s)" % [name, crossings.size(), time])
	if crossings.size() == 3:
		var lap := crossings[2] - crossings[1]
		print("%-14s Bot-Runde %.1f s, weitester Abstand zur Mitte %.1f m" % [name, lap, worst])
		_check(lap > 18.0 and lap < 60.0, "%s: Bot-Runde %.1f s" % [name, lap])
	_check(worst <= Track.LIMIT + 0.01, "%s: Bot %.1f m neben der Mitte" % [name, worst])
	_check(lowest >= 0.0, "%s: Bot unter der Fahrbahn" % name)
	_check(game.get("_rescues") == 0, "%s: Bot musste zurückgesetzt werden" % name)
	game.free()


## Wildes Fahren mit Vollgas, Driften und Remplern gegen die Wände: Kein Kart kommt hinaus.
func _test_walls(index: int) -> void:
	var game := _new_game(index)
	var track: Track = game.get("_track")
	var name: String = track.layout["name"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + index
	var worst := 0.0
	var highest := 0.0
	var steer := 0.0
	for tick in 60 * 90:
		if tick % 40 == 0:
			steer = rng.randf_range(-1.0, 1.0)
			if rng.randf() < 0.2: # Rempler von der Seite und von unten
				game.apply_bump(Vector3(rng.randf_range(-30, 30), rng.randf_range(0, 60), rng.randf_range(-30, 30)))
		_press(rng.randf() < 0.9, steer, absf(steer) > 0.5)
		game.call("_drive", STEP)
		var pos: Vector3 = game.get("_pos")
		var p2 := Vector2(pos.x, pos.z)
		worst = maxf(worst, track.points[track.nearest(p2)].distance_to(p2))
		highest = maxf(highest, pos.y)
		_check(pos.is_finite() and pos.y >= 0.0, "%s: Kart unter der Fahrbahn" % name)
	_press(false, 0.0, false)
	print("%-14s wild gefahren: weitester Abstand zur Mitte %.1f m, höchster Hüpfer %.1f m" % [name, worst, highest])
	_check(worst <= Track.LIMIT + 0.01, "%s: Kart kommt %.1f m neben die Mitte" % [name, worst])
	_check(highest < 4.0, "%s: Kart fliegt %.1f m hoch" % [name, highest])
	game.free()


func _press(throttle: bool, steer: float, drift: bool) -> void:
	for action: Array in [["move_forward", 1.0 if throttle else 0.0], ["move_left", maxf(steer, 0.0)],
			["move_right", maxf(-steer, 0.0)], ["jump", 1.0 if drift else 0.0]]:
		if action[1] > 0.0:
			Input.action_press(action[0], action[1])
		else:
			Input.action_release(action[0])


# --- Sicherheitsnetz -------------------------------------------------------------------------

## Unter die Strecke, weit hinter die Begrenzung oder ungültig: zurück an den letzten Kontrollpunkt.
func _test_rescue(index: int) -> void:
	var game := _new_game(index)
	var track: Track = game.get("_track")
	var name: String = track.layout["name"]
	game.set("_is_bot", true)
	game.set("_bot_offset", 0.0)
	for i in 600: # ein Stück fahren, damit der Kontrollpunkt nicht der Start ist
		game.call("_drive", STEP)
	var checkpoint: int = game.get("_checkpoint")
	_check(checkpoint > 0 and checkpoint < track.count() / 2, "%s: Kontrollpunkt wandert nicht mit (%d)" % [name, checkpoint])
	# Weit hinter der Begrenzung, aber nicht neben einem anderen Streckenteil
	var far := Vector3.INF
	for step in range(4, 60):
		for side: float in [step * 5.0, -step * 5.0]:
			if not far.is_finite() and track.is_lost(track.world(checkpoint, side)):
				far = track.world(checkpoint, side)
	_check(far.is_finite(), "%s: kein Punkt weit neben der Strecke" % name)
	for lost: Vector3 in [Vector3(0, -20, 0) + track.world(checkpoint), far, Vector3(NAN, 0, 0), Vector3(5000, 0, 5000)]:
		_check(track.is_lost(lost), "%s: %s gilt nicht als verloren" % [name, lost])
		checkpoint = game.get("_checkpoint")
		var before: int = game.get("_rescues")
		game.set("_pos", lost)
		game.set("_hint", checkpoint) # der Hinweis bleibt, wie er war
		game.call("_drive", STEP)
		var pos: Vector3 = game.get("_pos")
		_check(game.get("_rescues") == before + 1, "%s: %s nicht zurückgesetzt" % [name, lost])
		_check(pos.is_finite() and pos.y >= 0.0 and not track.is_lost(pos), "%s: nach dem Zurücksetzen nicht auf der Strecke" % name)
		var p2 := Vector2(pos.x, pos.z)
		_check(absf(track.nearest(p2) - checkpoint) <= 2, "%s: nicht am letzten Kontrollpunkt" % name)
		_check(absf(float(game.get("_speed"))) < 1.0, "%s: Kart fährt nach dem Zurücksetzen weiter" % name)
	_check(not track.is_lost(track.world(checkpoint, Track.LIMIT)), "%s: an der Begrenzung schon verloren" % name)
	# Server: Ein als verloren gemeldetes Kart wird zurückgesetzt, aber nicht in jedem Takt
	var count: int = game.get("_rescues")
	game.call("_server_rescue", NetworkManager.local_id(), Vector3(0, -50, 0))
	game.call("_server_rescue", NetworkManager.local_id(), Vector3(0, -50, 0))
	_check(game.get("_rescues") == count + 1, "%s: Server setzt nicht genau einmal zurück" % name)
	game.call("_server_rescue", NetworkManager.local_id(), track.world(10))
	_check(game.get("_rescues") == count + 1, "%s: Server setzt ein Kart auf der Strecke zurück" % name)
	game.free()
