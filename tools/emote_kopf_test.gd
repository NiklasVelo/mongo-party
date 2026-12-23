extends Node3D
## Test zum Emote „Kopfkreisel“ (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_kopf_test.tscn        (-- --werte gibt die Messwerte aus)
## Der abgenommene Kopf hängt nie in der Luft: Er liegt in den Händen, dreht sich auf der Fingerspitze oder fliegt
## kurz dazwischen, im Stehen und im Sitzen. Lange Haare und Bärte stecken dabei nicht in Arm, Finger oder Rumpf.
## Läuft oder fällt die Figur, wird sie getroffen oder schlägt sie, macht sie ein anderes Emote oder zerplatzt sie,
## sitzt der Kopf im selben Bild wieder, auf jedem Rechner. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const CosmeticMotion := preload("res://core/cosmetics/cosmetic_motion.gd")
const EmoteHead := preload("res://core/emotes/emote_head.gd")
const ID := "kopfkreisel"
const STEP := 1.0 / 60.0
const HOME := Vector3(0, 1.62, 0)
const HAIR: Array[String] = ["miku_twintails", "teto_bohrer", "femme_soule", "vokuhila", "rauschebart", "wikingerbart", "spaghettibart"]
## Halbe Maße von Arm, Finger und Rumpf (character.tscn)
const ARM := Vector3(0.09, 0.3, 0.09)
const TORSO := Vector3(0.31, 0.35, 0.2)
## So tief dürfen Haarpunkte höchstens stecken (m). Tetos Bohrlocken sitzen genau dort, wo die Hände den Kopf fassen.
const SINK := 0.03
const SINK_TETO := 0.05

var _failed := 0
var _checks := 0


func _ready() -> void:
	_test_held("idle")
	_test_held("sit")
	for id in HAIR:
		_test_hair(id)
	_test_aborts()
	_test_restart()
	_test_network()
	await get_tree().process_frame
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		if _failed <= 40:
			printerr("FEHLER: ", what)


func _figure(anim := "idle") -> Character:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.set_process(false)
	figure._time = 0.0
	figure.anim = anim
	for i in 30:
		figure._process(STEP)
	return figure


func _play(figure: Character) -> void:
	figure.play_emote(EmoteRegistry.get_emote(ID))
	if figure._emote_effect:
		figure._emote_effect.set_process(false)


## Wie im Spiel: erst die Figur, dann ihr Effekt.
func _step(figure: Character) -> void:
	figure._process(STEP)
	if figure._emote_effect:
		figure._emote_effect._process(STEP)


## Abstand eines Punkts zu einem Quader (negativ = so tief darin)
func _gap(q: Vector3, half: Vector3) -> float:
	var d := q.abs() - half
	var outside := Vector3(maxf(d.x, 0), maxf(d.y, 0), maxf(d.z, 0)).length()
	return outside if outside > 0.0 else maxf(d.x, maxf(d.y, d.z))


## Der Kopf ist immer auf dem Hals, in beiden Händen, auf dem Finger oder höchstens kurz in der Luft.
func _test_held(anim: String) -> void:
	var figure := _figure(anim)
	var emote := EmoteRegistry.get_emote(ID)
	var head: MeshInstance3D = figure.get_node("Model/Head")
	_play(figure)
	var parts: EmoteHead = figure._emote_effect._head_spin
	var airborne := 0.0
	var longest := 0.0
	var longest_at := 0.0
	var spun := 0.0
	var farthest := 0.0
	var off_finger := 0.0
	var t := 0.0
	var last := head.position
	while figure.is_emoting():
		_step(figure)
		t += STEP
		if not figure.is_emoting():
			break
		farthest = maxf(farthest, head.position.distance_to(HOME))
		_check(head.position.distance_to(last) < 6.0 * STEP, "Kopf springt bei %.2f s um %.2f m" % [t, head.position.distance_to(last)])
		last = head.position
		_check(parts.neck.visible == (head.position.distance_to(HOME) > 0.004), "Hals bei %.2f s falsch" % t)
		var hands := 0
		for side: String in ["ArmL", "ArmR"]:
			var mesh: Node3D = figure.get_node("Model/%s/Mesh" % side)
			var nearest := INF
			for i in 7: # Mitte des Unterarms bis zur Hand
				nearest = minf(nearest, _gap(head.global_transform.affine_inverse() * mesh.global_transform * Vector3(0, -0.05 * i, 0), Vector3(0.26, 0.25, 0.24)))
			if nearest < 0.13: # 9 cm davon ist der halbe Arm
				hands += 1
		var tip := parts.finger.global_transform * Vector3(0, EmoteHead.FINGER_LENGTH / 2.0, 0)
		var under := head.global_transform.affine_inverse() * tip
		var on_finger := parts.finger.visible and under.distance_to(Vector3(0, EmoteHead.HEAD_BOTTOM, 0)) < 0.03
		if t > 1.9 and t < 4.6:
			off_finger = maxf(off_finger, under.distance_to(Vector3(0, EmoteHead.HEAD_BOTTOM, 0)))
		if on_finger:
			spun += absf(EmoteHead.rate_at(emote, t)) * STEP
		var safe := head.position.distance_to(HOME) < 0.004 or hands == 2 or on_finger
		airborne = 0.0 if safe else airborne + STEP
		if airborne > longest:
			longest = airborne
			longest_at = t
	if "--werte" in OS.get_cmdline_user_args():
		print("WERTE %s: frei in der Luft %.2f s bis %.2f s, vom Finger weg %.3f m, %.1f Umdrehungen, %.2f m weg" % [anim, longest, longest_at, off_finger, spun, farthest])
	_check(longest < 0.55, "%s: Kopf schwebt %.2f s frei" % [anim, longest])
	_check(off_finger < 0.03, "%s: Kopf %.3f m neben der Fingerspitze" % [anim, off_finger])
	_check(spun > 4.0, "%s: dreht sich auf dem Finger nur %.1f Mal" % [anim, spun])
	_check(farthest > 0.4, "%s: Kopf bleibt drauf" % anim)
	_check_home(figure, "%s, am Ende" % anim)
	_check(figure.find_children("*", "CollisionObject3D", true, false).is_empty(), "Emote baut Trefferflächen")
	figure.free()


## Kopf genau auf dem Hals und gerade, Requisiten weg, Haare normal.
func _check_home(figure: Character, what: String) -> void:
	var head: Node3D = figure.get_node("Model/Head")
	_check(head.position == HOME, "%s: Kopf %.3f m neben dem Hals" % [what, head.position.distance_to(HOME)])
	_check(head.basis.is_equal_approx(Basis.IDENTITY) or figure._emote != null, "%s: Kopf verdreht" % what)
	for node: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if node.get_parent() == figure.get_node("Model") and not node.name in ["Torso", "Head"]:
			_check(node.is_queued_for_deletion() and not node.visible, "%s: Requisite bleibt da" % what)


func _test_hair(id: String) -> void:
	var figure := _figure()
	var head: Node3D = figure.get_node("Model/Head")
	head.add_child(CosmeticMesh.make_node({ CosmeticRegistry.get_cosmetic(id).slot: id }))
	var groups := head.get_node("Cosmetics").get_children().filter(
			func(n: Node) -> bool: return n is CosmeticMotion and n.hang > 0.0)
	var points: Array[PackedVector3Array] = []
	for group: CosmeticMotion in groups:
		group.set_process(false)
		group._time = 1.0
		var list := PackedVector3Array()
		var all: PackedVector3Array = ((group.get_child(0) as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, all.size(), 5):
			if all[i].length() > float(group.profile["reach"]) * 0.45:
				list.append(all[i])
		points.append(list)
	_play(figure)
	var parts: EmoteHead = figure._emote_effect._head_spin
	var worst := 0.0
	var worst_at := 0.0
	var where := ""
	var highest := 0.0
	var spots := {} # wo und wann zu tief
	var t := 0.0
	while figure.is_emoting():
		_step(figure)
		t += STEP
		for group: CosmeticMotion in groups:
			group._process(STEP)
		if not figure.is_emoting() or t < 0.45:
			continue # Anfang: Hände gehen wie bei jedem Emote an den Haaren vorbei
		highest = maxf(highest, parts.whirl)
		var boxes := { "ArmL": [figure.get_node("Model/ArmL/Mesh"), ARM], "ArmR": [figure.get_node("Model/ArmR/Mesh"), ARM],
				"Rumpf": [figure.get_node("Model/Torso"), TORSO] }
		for k in groups.size():
			var mesh := (groups[k] as Node3D).get_child(0) as Node3D
			for name_: String in boxes:
				var into: Transform3D = (boxes[name_][0] as Node3D).global_transform.affine_inverse() * mesh.global_transform
				for p in points[k]:
					var deep := -_gap(into * p, boxes[name_][1])
					if deep > SINK:
						spots["%s@%.1f" % [name_, t]] = snappedf(maxf(deep, spots.get("%s@%.1f" % [name_, t], 0.0)), 0.001)
					if deep > worst:
						worst = deep
						worst_at = t
						where = name_
	if "--werte" in OS.get_cmdline_user_args():
		print("WERTE %-15s Haar steckt %.3f m in %s @%.2f, fliegt bis %.2f %s" % [id, worst, where, worst_at, highest, spots])
	_check(worst < (SINK_TETO if id == "teto_bohrer" else SINK), "%s: steckt %.3f m in %s bei %.2f s" % [id, worst, where, worst_at])
	_check(highest > 0.95, "%s: fliegt nicht nach außen" % id)
	for group: CosmeticMotion in groups:
		_check(group.whirl == 0.0, "%s: fliegt nach dem Ende weiter" % id)
	figure.free()


## Abbruch zu jedem Zeitpunkt: im selben Bild sitzt der Kopf wieder.
func _test_aborts() -> void:
	var reasons := {
		"loslaufen": func(f: Character) -> void: f.anim = "run",
		"springen": func(f: Character) -> void: f.anim = "jump",
		"fallen": func(f: Character) -> void: f.anim = "fall",
		"Treffer": func(f: Character) -> void: f.set_red(1.0),
		"Schlag": func(f: Character) -> void: f.strike(),
		"Gewehr": func(f: Character) -> void: f.holds_item = true,
		"abgebrochen": func(f: Character) -> void: f.stop_emote(),
		"anderes Emote": func(f: Character) -> void: f.play_emote(EmoteRegistry.get_emote("winken")),
	}
	for why: String in reasons:
		for at: float in [0.9, 1.6, 2.5, 3.2, 4.2, 4.8, 5.1, 5.75]:
			for anim: String in ["idle", "sit"]:
				var figure := _figure(anim)
				_play(figure)
				for i in roundi(at / STEP):
					_step(figure)
				_check(figure.get_node("Model/Head").position != HOME or at > 5.3, "Kopf bei %.2f s noch drauf" % at)
				reasons[why].call(figure)
				_step(figure)
				_check((figure._emote == null) == (why != "anderes Emote"), "%s bei %.2f s: Emote läuft weiter" % [why, at])
				_check_home(figure, "%s bei %.2f s (%s)" % [why, at, anim])
				for i in 60:
					_step(figure)
					_check(figure.get_node("Model/Head").position == HOME, "%s: Kopf wandert danach" % why)
				figure.free()
	# Zerplatzen: Der Kopf fliegt vom Hals los
	var figure := _figure()
	_play(figure)
	for i in 150:
		_step(figure)
	var pieces := Node3D.new()
	add_child(pieces)
	figure.burst(pieces, 1.0)
	_check(pieces.get_child(1).global_position.distance_to(figure.get_node("Model").global_transform * HOME) < 0.02, "Kopf zerplatzt neben dem Hals")
	pieces.free()
	figure.free()


## Wer schon läuft, nimmt den Kopf gar nicht erst ab; danach im Stehen geht es wieder.
func _test_restart() -> void:
	var figure := _figure("run")
	_play(figure)
	_step(figure)
	_check(not figure.is_emoting(), "Kopf ab im Laufen")
	_check_home(figure, "im Laufen")
	figure.anim = "idle"
	_play(figure)
	for i in 150:
		_step(figure)
	_check(figure.is_emoting() and figure.get_node("Model/Head").position.y > 1.9, "zweites Mal geht nicht")
	figure.free()


## Mitspieler: Die Kennung kommt über NetworkManager, jeder Rechner spielt selbst ab und bricht selbst ab.
func _test_network() -> void:
	var figures: Array[Character] = []
	for peer: int in [1, 2]:
		NetworkManager.players[peer] = { "name": "P%d" % peer, "color": 0 }
		var figure := _figure()
		figure.follow_emotes(peer)
		figures.append(figure)
	NetworkManager._rpc_play_emote(2, ID)
	_check(not figures[0].is_emoting() and figures[1].is_emoting(), "falsche Figur nimmt den Kopf ab")
	figures[1]._emote_effect.set_process(false)
	for i in 120:
		_step(figures[1])
	_check(figures[1].get_node("Model/Head").position != HOME, "Mitspieler sieht den Kopf nicht abgehen")
	figures[1].anim = "run" # so kommt das Loslaufen über AvatarSync an
	_step(figures[1])
	_check_home(figures[1], "Mitspieler läuft los")
	for figure in figures:
		figure.free()
	NetworkManager.players.clear()
