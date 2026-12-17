extends SceneTree
## Test der Repetier- und Ladelogik des Kar98k (minigames/shared/bolt_action.gd), ohne Autoloads:
##   godot --headless --path . --script tools/bolt_action_test.gd
## Endet mit 0 (alles gut) oder 1.

const BoltAction := preload("res://minigames/shared/bolt_action.gd")
const Phase := BoltAction.Phase
const Kar98k := preload("res://minigames/shared/kar98k.gd")

var _failed := 0
var _checks := 0


func _init() -> void:
	_test_cycle()
	_test_empty_magazine()
	_test_reload_single_rounds()
	_test_interrupt()
	_test_queued_reload()
	_test_model_closed()
	_test_ready_in()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _run(bolt: BoltAction, seconds: float, step := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds - 0.00001:
		bolt.tick(minf(step, seconds - t))
		t += step


## Schuss, dann von selbst repetieren: erst danach geht der nächste.
func _test_cycle() -> void:
	var bolt := BoltAction.new()
	_check(bolt.rounds() == 5 and bolt.can_fire(), "voll geladen: %d" % bolt.rounds())
	_check(bolt.fire(), "erster Schuss geht nicht")
	_check(bolt.rounds() == 4, "nach dem Schuss %d statt 4 Patronen" % bolt.rounds())
	_check(not bolt.can_fire() and not bolt.fire(), "zweiter Schuss ohne Repetieren")
	var events := bolt.take_events()
	_check(events == [&"shot"], "Ereignisse beim Schuss: %s" % [events])
	_run(bolt, BoltAction.cycle_time() - 0.05)
	_check(not bolt.can_fire(), "Repetieren zu schnell")
	_run(bolt, 0.06)
	_check(bolt.can_fire(), "nach dem Repetieren nicht schussbereit (%s)" % Phase.keys()[bolt.phase])
	events = bolt.take_events()
	_check(events == [&"lift", &"pull", &"eject_case", &"push", &"chamber", &"lower", &"ready"],
			"Ablauf des Repetierens: %s" % [events])
	_check(bolt.rounds() == 4 and bolt.mag == 3, "nach dem Repetieren: Lauf + %d im Magazin" % bolt.mag)
	# Ein großer Zeitschritt geht genauso durch alle Abschnitte
	bolt.fire()
	bolt.tick(5.0)
	_check(bolt.can_fire() and bolt.rounds() == 3, "großer Zeitschritt: %d Patronen" % bolt.rounds())
	# Stellung der Kammer: hoch, zurück, vor, runter
	bolt.fire()
	bolt.tick(BoltAction.DURATION[Phase.RECOIL] + BoltAction.DURATION[Phase.LIFT] + 0.5 * BoltAction.DURATION[Phase.PULL])
	var pose := bolt.pose()
	_check(pose.x == 1.0 and pose.y > 0.2 and pose.y < 0.8, "Kammer beim Zurückziehen: %s" % pose)


## Letzte Patrone: Kammer bleibt offen, es wird von selbst geladen, Patrone für Patrone.
func _test_empty_magazine() -> void:
	var bolt := BoltAction.new()
	for i in 5:
		_check(bolt.fire(), "Schuss %d geht nicht" % (i + 1))
		if i < 4:
			_run(bolt, BoltAction.cycle_time() + 0.01)
	_check(bolt.rounds() == 0 and bolt.is_loading(), "leer: lädt nicht von selbst")
	bolt.take_events()
	var before_load := BoltAction.DURATION[Phase.RECOIL] + BoltAction.DURATION[Phase.LIFT] + BoltAction.DURATION[Phase.PULL]
	_run(bolt, before_load + 0.01)
	_check(bolt.phase == Phase.LOAD and bolt.mag == 0, "leere Kammer: Laden beginnt nicht (%s)" % Phase.keys()[bolt.phase])
	var events := bolt.take_events()
	_check(events.has(&"eject_case") and not events.has(&"push"), "leer: Kammer schließt trotzdem: %s" % [events])
	_run(bolt, BoltAction.DURATION[Phase.LOAD] * 2.0)
	_check(bolt.mag == 2 and bolt.phase == Phase.LOAD, "nach zwei Ladezeiten %d Patronen" % bolt.mag)
	_check(bolt.take_events().count(&"round_in") == 2, "Patronen nicht einzeln")
	_run(bolt, 5.0)
	_check(bolt.can_fire() and bolt.rounds() == 5 and not bolt.is_loading(), "nach dem Laden: %d Patronen" % bolt.rounds())


## Nachladen von Hand: Patrone im Lauf fliegt heraus, danach fünf.
func _test_reload_single_rounds() -> void:
	var bolt := BoltAction.new()
	_check(not bolt.start_reload(), "volles Gewehr lädt nach")
	bolt.fire()
	_run(bolt, BoltAction.cycle_time() + 0.01)
	bolt.fire()
	_run(bolt, BoltAction.cycle_time() + 0.01)
	_check(bolt.rounds() == 3, "drei erwartet, %d" % bolt.rounds())
	bolt.take_events()
	_check(bolt.start_reload() and bolt.is_loading(), "Nachladen startet nicht")
	_check(not bolt.can_fire(), "beim Öffnen der Kammer schussbereit")
	var left := bolt.reload_left()
	# Lauf-Patrone fliegt heraus: 2 im Magazin, 3 laden
	var expected := BoltAction.DURATION[Phase.LIFT] + BoltAction.DURATION[Phase.PULL] \
			+ 3 * BoltAction.DURATION[Phase.LOAD] + BoltAction.DURATION[Phase.PUSH] + BoltAction.DURATION[Phase.LOWER]
	_check(absf(left - expected) < 0.001, "Ladezeit %.3f statt %.3f" % [left, expected])
	_run(bolt, left + 0.01)
	var events := bolt.take_events()
	_check(events.has(&"eject_round") and events.count(&"round_in") == 3, "Laden: %s" % [events])
	_check(bolt.can_fire() and bolt.rounds() == 5 and bolt.reload_left() == 0.0, "danach %d Patronen" % bolt.rounds())


## Laden abbrechen: geht nur mit mindestens einer Patrone im Magazin.
func _test_interrupt() -> void:
	var bolt := BoltAction.new()
	for i in 5:
		bolt.fire()
		if i < 4:
			_run(bolt, BoltAction.cycle_time() + 0.01)
	# leer, Kammer offen, erste Patrone halb drin
	_run(bolt, BoltAction.DURATION[Phase.RECOIL] + BoltAction.DURATION[Phase.LIFT]
			+ BoltAction.DURATION[Phase.PULL] + 0.5 * BoltAction.DURATION[Phase.LOAD])
	_check(bolt.phase == Phase.LOAD and bolt.mag == 0, "erste Patrone nicht im Gang")
	_check(not bolt.stop_loading(), "Abbruch ohne Patrone im Magazin")
	_run(bolt, BoltAction.DURATION[Phase.LOAD] * 1.6)
	_check(bolt.mag == 2, "zwei Patronen erwartet, %d" % bolt.mag)
	_check(bolt.stop_loading(), "Abbruch geht nicht")
	_check(bolt.phase == Phase.PUSH and bolt.mag == 2, "angefangene Patrone zählt (%d)" % bolt.mag)
	_run(bolt, BoltAction.DURATION[Phase.PUSH] + BoltAction.DURATION[Phase.LOWER] + 0.01)
	_check(bolt.can_fire() and bolt.rounds() == 2 and not bolt.is_loading(), "nach Abbruch %d Patronen" % bolt.rounds())
	# Abbruch kurz nach dem Start (Kammer geht noch auf): gleich wieder zu, nichts geht verloren
	bolt = BoltAction.new()
	bolt.fire()
	_run(bolt, BoltAction.cycle_time() + 0.01)
	bolt.start_reload()
	_run(bolt, 0.05)
	_check(bolt.stop_loading(), "Abbruch beim Öffnen geht nicht")
	_run(bolt, 2.0)
	_check(bolt.can_fire() and bolt.rounds() == 3 and not bolt.is_loading(),
			"Abbruch beim Öffnen: %d Patronen (Lauf-Patrone fliegt raus)" % bolt.rounds())


## Nachladen während die Kammer gerade schließt: kommt danach.
func _test_queued_reload() -> void:
	var bolt := BoltAction.new()
	bolt.fire()
	_run(bolt, BoltAction.cycle_time() - 0.05)
	_check(bolt.phase == Phase.LOWER, "nicht im Verriegeln (%s)" % Phase.keys()[bolt.phase])
	_check(bolt.start_reload() and not bolt.is_loading(), "Wunsch wird nicht vorgemerkt")
	_run(bolt, 0.1)
	_check(bolt.is_loading(), "vorgemerktes Nachladen startet nicht")
	_run(bolt, 5.0)
	_check(bolt.rounds() == 5, "danach %d Patronen" % bolt.rounds())
	# Nachladen direkt nach dem Schuss: Kammer bleibt beim Repetieren gleich offen
	bolt.fire()
	_run(bolt, 0.1)
	_check(bolt.start_reload(), "Nachladen nach dem Schuss geht nicht")
	_run(bolt, BoltAction.DURATION[Phase.RECOIL] + BoltAction.DURATION[Phase.LIFT] + BoltAction.DURATION[Phase.PULL])
	_check(bolt.phase == Phase.LOAD, "Kammer schließt vor dem Laden (%s)" % Phase.keys()[bolt.phase])


## Schaft und Handschutz sind rundum zu und zeigen nach außen (sonst sieht man hinein): Jede
## Kante gehört zu zwei gegenläufigen Dreiecken, und der Rauminhalt hat das Vorzeichen eines Quaders.
func _test_model_closed() -> void:
	var gun := Kar98k.new(true)
	var found := 0
	var box := signf(_volume(BoxMesh.new().get_faces()))
	for part: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		if not part.mesh is ArrayMesh:
			continue
		found += 1
		var faces := part.mesh.get_faces()
		_check(signf(_volume(faces)) == box, "Flächen zeigen nach innen")
		var edges := {}
		for i in range(0, faces.size(), 3):
			for k in 3:
				var a := Vector3i((faces[i + k] * 100000.0).round())
				var b := Vector3i((faces[i + (k + 1) % 3] * 100000.0).round())
				edges[[a, b]] = edges.get([a, b], 0) + 1
		var open := 0
		for edge: Array in edges:
			if edges.get([edge[1], edge[0]], 0) != edges[edge]:
				open += 1
		_check(open == 0, "%d offene Kanten am Modell" % open)
	_check(found == 2, "Schaft und Handschutz erwartet, gefunden: %d" % found)
	gun.free()


func _volume(faces: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(0, faces.size(), 3):
		sum += faces[i].dot(faces[i + 1].cross(faces[i + 2])) / 6.0
	return sum


## ready_in sagt die Zeit bis zum nächsten Schuss richtig voraus (Server prüft damit).
func _test_ready_in() -> void:
	var bolt := BoltAction.new()
	bolt.fire()
	_check(absf(bolt.ready_in() - BoltAction.cycle_time()) < 0.001, "ready_in nach dem Schuss: %.3f" % bolt.ready_in())
	_run(bolt, 0.3)
	var wait := bolt.ready_in()
	_check(absf(wait - (BoltAction.cycle_time() - 0.3)) < 0.02, "ready_in unterwegs: %.3f" % wait)
	bolt.tick(wait)
	_check(bolt.can_fire(), "nach ready_in nicht bereit")
	_check(bolt.take_events().size() > 0 and bolt.copy_state().take_events().is_empty(), "Kopie übernimmt Ereignisse")
	var quiet := BoltAction.new()
	quiet.collect_events = false
	quiet.fire()
	quiet.tick(2.0)
	_check(quiet.take_events().is_empty(), "Ereignisse trotz collect_events = false")
