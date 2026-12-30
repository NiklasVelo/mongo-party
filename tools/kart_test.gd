extends Node
## Test des Kartrennens ohne Fenster (als Szene, weil das Spiel die Autoloads braucht):
##   godot --headless --path . res://tools/kart_test.tscn
## Druckt die Messwerte des Drifts. Endet mit 0 (alles gut) oder 1.

const KartScene := preload("res://minigames/kartrennen/kartrennen.tscn")
const LapTimer := preload("res://minigames/kartrennen/lap_timer.gd")
const Highscores := preload("res://core/highscores.gd")
const CmdLine := preload("res://core/cmdline.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const OverlayScene := preload("res://ui/round_overlay.tscn")
const PATH := "user://kart_test_rekorde.json"
const Track := preload("res://minigames/kartrennen/track.gd")
const STEP := 1.0 / 60.0
const KartGame := preload("res://minigames/kartrennen/kartrennen.gd")

var _failed := 0
var _checks := 0


## Freie Fläche ohne Rand, um Kurven zu messen
class OpenField extends "res://minigames/kartrennen/track.gd":
	func nearest(_pos: Vector2, _hint := -1, _window := 30) -> int:
		return 0

	func lateral(_pos: Vector2, _i: int) -> float:
		return 0.0

	func is_lost(_pos: Vector3) -> bool:
		return false


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	# Alle Messwerte gelten für die erste Strecke (die anderen prüft tools/kart_strecken_test.tscn)
	CmdLine.get_args()["course"] = "0"
	_test_drift()
	_test_comeback()
	_test_lap_timer()
	_test_cars()
	await _test_wardrobe()
	await _test_race()
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


# --- Drift ----------------------------------------------------------------------------------

func _test_drift() -> void:
	var plain := _measure("normal lenken, voll", false, 1.0)
	var neutral := _measure("Drift ohne Lenken", true, 0.0)
	var inward := _measure("Drift, einlenken", true, 1.0)
	var outward := _measure("Drift, gegenlenken", true, -1.0)
	_check(inward["radius"] < plain["radius"], "Einlenken im Drift ist nicht enger als normales Lenken")
	_check(neutral["radius"] > plain["radius"] * 1.3, "Drift ohne Lenken zieht in die Kurve")
	_check(neutral["radius"] > inward["radius"] * 1.5, "Einlenken verengt den Drift kaum")
	_check(outward["radius"] > neutral["radius"] * 2.0, "Gegenlenken weitet den Drift kaum")
	_check(outward["turn"] <= 0.0, "Gegenlenken kommt nicht aus der Kurve heraus")
	for values: Dictionary in [neutral, inward]:
		_check(values["slip"] > 10.0 and values["slip"] < 60.0, "Das Heck rutscht nicht nach außen: %s" % values)
	# Wer nur geradeaus rutscht, bekommt keinen Boost
	_check(inward["charge"] > 1.5 and neutral["charge"] > 1.5, "Drift lädt nicht: %s" % neutral)
	_check(outward["charge"] < 0.7, "Gegenlenken lädt den Boost: %s" % outward)
	var plain_lap := _lap(false)
	var drift_lap := _lap(true)
	print("Runde auf der Strecke: ohne Drift %.2f s, mit Drift %.2f s" % [plain_lap, drift_lap])
	_check(drift_lap < plain_lap, "Driften lohnt sich nicht")
	_check(drift_lap > plain_lap * 0.8, "Driften ist zu stark")


# --- Aufholbonus ----------------------------------------------------------------------------

func _test_comeback() -> void:
	var start := KartGame.COMEBACK_GAP_START
	var full := KartGame.COMEBACK_GAP_FULL
	var top := KartGame.COMEBACK_MAX
	_check(top > 0.0 and top <= 0.2, "Aufholbonus ungewöhnlich stark: %s" % top)
	_check(start > 15.0 and start < full, "Aufholbonus: Schwellen unsinnig")
	for gap: float in [-50.0, 0.0, start, NAN, INF]:
		_check(KartGame.comeback_bonus(gap) == 0.0, "Aufholbonus bei %s m Rückstand: %s" % [gap, KartGame.comeback_bonus(gap)])
	_check(is_equal_approx(KartGame.comeback_bonus(full), top) and is_equal_approx(KartGame.comeback_bonus(5000.0), top),
			"Aufholbonus nicht gedeckelt")
	var last := 0.0
	var smooth := true
	for i in 101:
		var bonus := KartGame.comeback_bonus(lerpf(start, full, i / 100.0))
		smooth = smooth and bonus >= last and bonus - last < top * 0.03
		last = bonus
	_check(smooth, "Aufholbonus steigt nicht sanft")
	# Im Kart: Ein Konkurrent 400 m voraus -> schneller; der Führende wird nie gebremst
	var leader := _top_speed({})
	var behind := _top_speed({ 77: 400.0 })
	print("Höchsttempo vorn %.2f m/s, 400 m zurück %.2f m/s" % [leader, behind])
	_check(is_equal_approx(snappedf(leader, 0.01), KartGame.MAX_SPEED), "Führender nicht bei Höchsttempo: %.2f" % leader)
	_check(absf(behind - KartGame.MAX_SPEED * (1.0 + top)) < 0.05, "Aufholbonus wirkt nicht: %.2f" % behind)


## Höchsttempo nach 6 s Vollgas geradeaus; others: Fortschritt anderer Karts (eigener ist 0)
func _top_speed(others: Dictionary) -> float:
	var game := _new_game()
	var field := OpenField.new()
	field.boost_spots.clear()
	game.set("_track", field)
	var progress: Dictionary = game.get("_progress")
	progress.merge(others)
	_press(true, 0.0, false)
	for i in 360:
		game.call("_drive", STEP)
	_press(false, 0.0, false)
	var speed: float = game.get("_speed")
	game.free()
	return speed


func _new_game() -> Node:
	var game: Node = KartScene.instantiate()
	var players: Array[int] = [NetworkManager.local_id()]
	game.players = players
	game.set_process(false)
	game.set_physics_process(false)
	add_child(game)
	game.setup(players, [])
	game.set("_running", true)
	return game


func _press(throttle: bool, steer: float, drift: bool) -> void:
	for action: Array in [["move_forward", 1.0 if throttle else 0.0], ["move_left", maxf(steer, 0.0)],
			["move_right", maxf(-steer, 0.0)], ["jump", 1.0 if drift else 0.0]]:
		if action[1] > 0.0:
			Input.action_press(action[0], action[1])
		else:
			Input.action_release(action[0])


## Mit Höchsttempo in eine Linkskurve: 0,4 s voll einlenken, dann eine Sekunde steer halten.
## Liefert über diese Sekunde Kurvenradius (m), Drehung (Grad/s), Winkel zwischen Nase und Fahrtrichtung.
func _measure(title: String, drift: bool, steer: float) -> Dictionary:
	var game := _new_game()
	var field := OpenField.new()
	field.boost_spots.clear()
	game.set("_track", field)
	_press(true, 0.0, false)
	for i in 240:
		game.call("_drive", STEP)
	var line_start: Vector3 = game.get("_pos")
	var line: Vector2 = (game.get("_vel") as Vector2).normalized()
	_press(true, 1.0, drift)
	for i in 24:
		game.call("_drive", STEP)
	var offset: Vector3 = game.get("_pos") - line_start
	var entry := absf(line.cross(Vector2(offset.x, offset.z)))
	_press(true, steer, drift)
	for i in 18: # einschwingen
		game.call("_drive", STEP)
	var path := 0.0
	var turned := 0.0
	var slip := 0.0
	var from: float = game.get("_heading")
	for i in 60:
		var before: Vector2 = game.get("_vel")
		game.call("_drive", STEP)
		var after: Vector2 = game.get("_vel")
		path += after.length() * STEP
		turned -= before.angle_to(after) # Bildschirm-y zeigt nach hinten: links ist negativ
		var kart: Node3D = game.get("_karts")[NetworkManager.local_id()]
		var nose := Vector2(-sin(kart.rotation.y), -cos(kart.rotation.y))
		slip += -after.angle_to(nose)
	var charge: float = game.get("_drift_time")
	var result := { "charge": charge, "radius": path / maxf(absf(turned), 0.001), "turn": rad_to_deg(game.get("_heading") - from),
			"slip": rad_to_deg(slip / 60.0), "speed": path, "entry": entry }
	_press(false, 0.0, false)
	game.free()
	print("%-22s Radius %7.1f m, Nase dreht %6.1f °/s, Heck außen %5.1f °, %4.1f m/s, nach 0,4 s %.1f m nach innen"
			% [title, result["radius"], result["turn"], result["slip"], result["speed"], entry])
	return result


## Fliegende Runde eines einfachen Fahrers auf der Strecke, mit oder ohne Drift in den Kurven.
func _lap(with_drift: bool) -> float:
	var game := _new_game()
	var track: Track = game.get("_track")
	var n := track.count()
	var time := 0.0
	var lap_start := -1.0
	var holding := 0.0 # Richtung des laufenden Drifts
	while time < 240.0:
		var hint: int = game.get("_hint")
		var pos: Vector3 = game.get("_pos")
		# Sekundenlang gerechnet: Lenkung auf einen Punkt voraus, gemessen an der Fahrtrichtung
		var ahead := track.world(hint + 10)
		var want := atan2(-(ahead.x - pos.x), -(ahead.z - pos.z))
		var steer := clampf(wrapf(want - float(game.get("_heading")), -PI, PI) * 2.5, -1.0, 1.0)
		var bend := 0.0
		for i in 14:
			bend += wrapf(track.heading(hint + i + 1) - track.heading(hint + i), -PI, PI)
		if with_drift:
			if holding == 0.0 and absf(bend) > 0.6 and signf(steer) == signf(bend) and absf(steer) > 0.35:
				holding = signf(bend)
			elif holding != 0.0 and bend * holding < 0.35:
				holding = 0.0
		_press(true, steer, holding != 0.0)
		game.call("_drive", STEP)
		time += STEP
		var now: int = game.get("_hint")
		if hint > n * 0.75 and now < n * 0.25:
			if lap_start >= 0.0:
				break
			lap_start = time
	_press(false, 0.0, false)
	game.free()
	return time - lap_start


# --- Autos (Kosmetik) -------------------------------------------------------------------------

func _cars() -> Array:
	return CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == Cosmetic.KART_SLOT)


func _mesh_count(kart: Node) -> int:
	return kart.find_children("*", "MeshInstance3D", true, false).size()


func _test_cars() -> void:
	_check(_cars().size() >= 4, "zu wenige Autos")
	var kart := Kart.new()
	add_child(kart)
	kart.build(0, Color.RED)
	var standard := _mesh_count(kart)
	var seat := kart.character.transform
	for car: Cosmetic in _cars():
		kart.set_cosmetics({ "hair": "partyhut", "kart": car.id })
		kart.animate(STEP, 20.0, 0.5, 1, true)
		_check(kart.car == car.id, car.id + " wird nicht gezeigt")
		_check(kart._chassis.find_children("*", "MeshInstance3D", true, false).size() >= 2, car.id + " hat kein Modell")
		_check(kart._wheels.size() == 4 and kart._front.size() == 2, car.id + " hat nicht vier Räder")
		for wheel: Node3D in kart._wheels:
			var radius: float = ((wheel.get_child(0) as MeshInstance3D).mesh as CylinderMesh).bottom_radius
			_check(is_equal_approx(wheel.position.y, radius), car.id + ": ein Rad steht nicht auf dem Boden")
		_check(kart.character.transform == seat, car.id + " verschiebt den Fahrer")
		_check(kart.find_children("*", "CollisionObject3D", true, false).is_empty(), car.id + " kollidiert")
	# Unbekanntes, Unsinn und gar nichts: immer das Standard-Kart
	for ids: Dictionary in [{ "kart": "auto_gibtsnicht" }, { "kart": "partyhut" }, { "kart": 5 }, {}]:
		kart.set_cosmetics({ "kart": "auto_rakete" })
		kart.set_cosmetics(ids)
		_check(kart.car == "" and _mesh_count(kart) == standard, "kein Standard-Kart bei %s" % ids)
	kart.free()
	# Das Auto eines Spielers, auch wenn es sich später ändert
	NetworkManager.players[7] = { "name": "S7", "color": 1, "ready": true, "order": 7, "cosmetics": { "kart": "auto_haifisch" } }
	kart = Kart.new()
	add_child(kart)
	kart.build(7, Color.RED)
	_check(kart.car == "auto_haifisch", "Auto des Spielers fehlt")
	NetworkManager.players[7]["cosmetics"] = { "kart": "auto_gibtsnicht" }
	NetworkManager.players_changed.emit()
	_check(kart.car == "", "unbekanntes Auto eines Spielers")
	NetworkManager.players.erase(7)
	NetworkManager.players_changed.emit()
	kart.free()
	# Nur Optik: mit jedem Auto dieselbe Rundenzeit
	var id := NetworkManager.local_id()
	var plain := _lap(true)
	for car: Cosmetic in _cars():
		NetworkManager.players[id] = { "name": "S1", "color": 1, "ready": true, "order": 1, "cosmetics": { "kart": car.id } }
		_check(_lap(true) == plain, car.id + " fährt anders")
	NetworkManager.players.erase(id)


## Kosmetik-Fenster: Autos stehen auf einem eigenen Platz und lassen sich anprobieren.
func _test_wardrobe() -> void:
	var wardrobe := Wardrobe.new()
	add_child(wardrobe)
	await get_tree().process_frame
	wardrobe._show_slot("kart")
	_check(wardrobe._list.find_children("*", "Button", true, false).size() == _cars().size() + 1, "Karten der Autos fehlen")
	_check(wardrobe._kart.visible and not wardrobe._character.visible, "Figur sitzt nicht im Kart")
	var locked := _cars().filter(func(c: Cosmetic) -> bool: return not CosmeticProgress.is_unlocked(c))
	if not locked.is_empty():
		wardrobe._on_pressed(locked[0].id)
		await get_tree().process_frame
		_check(wardrobe._kart.car == locked[0].id, "Anprobe zeigt das Auto nicht")
	wardrobe._show_slot("hair")
	_check(wardrobe._character.visible and not wardrobe._kart.visible, "Figur fehlt")
	wardrobe.free()


# --- Rundenzeit ------------------------------------------------------------------------------

## Fährt den Stützpunkten nach, jeder Schritt dauert 0,1 s. side: seitlicher Versatz in m.
func _follow(timer: LapTimer, track: Track, indices: Array, clock: Array, side := 0.0) -> Array:
	var times := []
	for k in range(1, indices.size()):
		clock[0] += 0.1
		var idx := posmod(indices[k], track.count())
		var pos := track.points[idx] + track.normal(idx) * side
		var time := timer.update(1, posmod(indices[k - 1], track.count()), idx, pos, clock[0])
		if time > 0.0:
			times.append(snappedf(time, 0.01))
	return times


## Gleich bis auf zwei Schritte?
func _near(times: Array, wanted: Array) -> bool:
	return times.size() == wanted.size() and range(times.size()).all(
			func(i: int) -> bool: return absf(times[i] - wanted[i]) < 0.25)


func _test_lap_timer() -> void:
	var track := Track.new()
	var n := track.count()
	var lap := snappedf(n * 0.1, 0.01)
	var timer := LapTimer.new(track)
	var clock := [0.0]
	# Der Anlauf bis zur Linie zählt nicht, danach jede ganze Runde
	_check(_follow(timer, track, range(-9, n - 1), clock).is_empty(), "Runde ohne zweite Linie zählt")
	_check(_near(_follow(timer, track, range(n - 2, 3 * n + 5), clock, 11.0), [lap, lap, lap]), "ganze Runden zählen nicht")
	# Zurück über die Linie und wieder vor
	_check(_follow(timer, track, range(5, -20, -1) + range(-20, 10), clock).is_empty(), "Hin und Her über die Linie zählt")
	_check(_follow(timer, track, range(9, n + 5), clock).size() == 1, "die Runde danach zählt nicht")
	# Zurücksetzen mitten in der Runde ist erlaubt, kostet aber Zeit
	var back := range(5, 100) + range(100, 60, -1) + range(60, n + 5)
	_check(_near(_follow(timer, track, back, clock), [lap + 8.0]), "Zurücksetzen verfälscht die Zeit")
	# Abkürzen: ein Abschnitt fehlt, oder außerhalb der Begrenzung
	_check(_follow(timer, track, range(5, 40) + range(150, n + 5), clock).is_empty(), "abgekürzte Runde zählt")
	_check(_follow(timer, track, range(5, 100) + [300] + range(301, n + 5), clock).is_empty(), "Sprung zählt")
	timer.update(1, 4, 5, track.points[5], clock[0])
	for idx: int in [60, 61]:
		timer.update(1, idx - 1, idx, track.points[idx] + track.normal(idx) * 20.0, clock[0])
	_check(_follow(timer, track, range(61, n + 5), clock).is_empty(), "Runde außerhalb der Begrenzung zählt")
	_check(_near(_follow(timer, track, range(5, n + 5), clock), [lap]), "Runde nach einer ungültigen zählt nicht")


func _clean() -> void:
	for ending: String in ["", ".neu"]:
		if FileAccess.file_exists(PATH + ending):
			DirAccess.remove_absolute(PATH + ending)


## Ein ganzes Rennen auf dem Server mit zwei gesteuerten Karts, bis in die Datei und die Anzeige.
func _test_race() -> void:
	_clean()
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"version": 1, "records": {"kartrennen": {"value": 60.0, "name": "Alt", "date": "2026-01-02"}}}')
	file.close()
	var main := Node.new()
	main.name = "Main"
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	GameManager.set_process(false)
	GameManager._highscores = Highscores.new(PATH)
	GameManager.test_records_local = true # ohne offiziellen Server zählen Rekorde sonst nicht
	CmdLine.get_args()["minigame"] = "kartrennen"
	CmdLine.get_args()["mode"] = "solo"
	# Die Mutation „Verdrehte Steuerung“ zählt keine Rekorde: Hier immer die normale Runde
	CmdLine.get_args()["mutation"] = "aus"
	NetworkManager.mode = NetworkManager.Mode.SERVER
	for id in [2, 3]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager._start_round()
	await get_tree().process_frame
	_check(GameManager.board == { "title": Loc.msg("Schnellste Runde"), "entries": [] }, "Bestenliste vorher: %s" % GameManager.board)
	var game := GameManager.minigame
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.set_process(false)
	var track: Track = game.get("_track")
	var n := track.count()
	# S2 fährt eine Runde in 30 s, dann zwei in 26 s; S3 ist doppelt so langsam
	var ticks := 0
	var ended_at := 0.0
	var first_at := 0.0
	var progress := { 2: -6.0, 3: -12.0 }
	while not game.is_ending() and not game.is_finished() and ticks < 20000:
		ticks += 1
		var speed := n / (30.0 if progress[2] < n else 26.0)
		progress[2] += speed * 0.02
		progress[3] += speed * 0.01
		for id: int in progress:
			var pos := track.world(floori(progress[id]), 2.0)
			game.call("_store_state", id, [pos, 0.0, 20.0, 0.0, 0, false, ticks * 0.02])
		game.call("_process", 0.02)
		if first_at == 0.0 and not (game.get("_finish_order") as Array).is_empty():
			first_at = game.get("_time")
		ended_at = game.get("_time")
	game.finish_now() # das Schlussbild überspringen
	_check(is_equal_approx(snappedf(ended_at - first_at, 0.1), 30.0), "Rennen endet %.2f s nach dem Ersten" % (ended_at - first_at))
	_check((game.get("_finish_order") as Array) == [2], "Zieleinlauf: %s" % [game.get("_finish_order")])
	# S3 liegt weit zurück und fährt mit Aufholbonus: Seine Runden zählen nicht für die Bestenliste
	var entries: Array = Highscores.new(PATH).get_board("kartrennen")
	_check(entries.size() == 1 and entries[0]["name"] == "S2" and absf(entries[0]["value"] - 26.0) < 0.1,
			"Bestenliste: %s" % [entries])
	_check((game.get("_sv_comeback_race") as Dictionary).keys() == [3], "Aufholbonus falsch vermerkt: %s"
			% [game.get("_sv_comeback_race")])
	_check(Highscores.new(PATH).get_record("kartrennen")["name"] == "Alt", "alter Rekord verloren")
	# So kommt es beim Client an
	var sent: Dictionary = bytes_to_var(var_to_bytes(GameManager._get_state()))
	GameManager.board = {}
	NetworkManager.mode = NetworkManager.Mode.CLIENT
	GameManager._rpc_sync_state(sent)
	var overlay := OverlayScene.instantiate()
	add_child(overlay)
	var shown := ""
	for label: Label in overlay.find_children("*", "Label", true, false):
		shown += label.text + "\n"
	for part: String in ["NEUER REKORD!", "Schnellste Runde", "26.", "S2"]:
		_check(shown.contains(part), "fehlt im Ergebnis: %s" % part)
	overlay.free()
	NetworkManager.mode = NetworkManager.Mode.SERVER
	# Nächstes Rennen: Die Anzeige beim Laden kennt die Liste; unmögliche Zeiten zählen nicht
	GameManager._set_phase(GameManager.Phase.STANDINGS)
	GameManager._start_round()
	await get_tree().process_frame
	_check(GameManager.board["entries"].size() == 1 and not GameManager.board["entries"][0].has("new"), "Liste fehlt beim Laden")
	game = GameManager.minigame
	_check(game.call("_lap_record").get("name") == "S2", "Rundenrekord im Rennen fehlt")
	game.report_board(2, 5.0)
	game.report_board(99, 25.0)
	_check(game.get_board_entries().is_empty(), "unmögliche Zeit angenommen")
	game.call("_on_lap", 3, 25.0)
	_check(game.call("_lap_record") == { "value": 25.0, "name": "S3" }, "neuer Rundenrekord fehlt in der Anzeige")
	game.call("_on_lap", 2, 25.5)
	_check(game.call("_lap_record")["name"] == "S3", "langsamere Runde ist ein Rundenrekord")
	# Wer geht, kommt nicht mehr hinein
	NetworkManager.players.erase(3)
	GameManager._set_phase(GameManager.Phase.PLAYING)
	game.call("force_finish")
	entries = Highscores.new(PATH).get_board("kartrennen")
	_check(entries.size() == 1 and entries[0] == { "value": 25.5, "name": "S2", "date": entries[0]["date"] }, "nach dem zweiten Rennen: %s" % [entries])
	# Mutation „Verdrehte Steuerung“: eine Runde, keine Rekorde
	CmdLine.get_args()["mutation"] = "verdreht"
	GameManager._set_phase(GameManager.Phase.STANDINGS)
	GameManager._start_round()
	GameManager._set_phase(GameManager.Phase.INTRO) # die Ansage „Mutation“ überspringen
	for i in 300:
		if is_instance_valid(GameManager.minigame) and GameManager.minigame != game:
			break
		await get_tree().process_frame
	game = GameManager.minigame
	_check(game != null and game.has_mutation("verdreht") and game.get("_lap_count") == 1 and game.get("_mixed_up"),
			"Mutation: nicht eine Runde mit vertauschter Steuerung")
	if game:
		game.call("_on_lap", 2, 20.0)
		game.call("_on_finished", 2, 1, 20.0)
		_check(game.get_board_entries().is_empty() and game.get_record_entries().is_empty(), "Mutation zählt Rekorde")
	CmdLine.get_args()["mutation"] = "aus"
	GameManager._on_disconnected("")
	_clean()
