extends Node3D
## Test des Emotes „Rauchen“ (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_rauchen_test.tscn
## Feuerzeug mit Flamme und Ton beim Anzünden, Zigarette am Mund bei den Zügen, Glut glüht dabei
## auf, Rauch beim Ausatmen, dann liegt die Kippe vor der Figur am Boden (in der Welt, nicht an der
## laufenden Figur, ohne Kollision) und ist nach ein paar Sekunden weg. Abbruch vorher = keine
## Kippe, nichts bleibt in der Hand. Bodenhöhe per Strahl, Obergrenzen. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const EmoteCigarette := preload("res://core/emotes/emote_cigarette.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const EmoteButt := preload("res://core/emotes/emote_butt.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	var emote := EmoteRegistry.get_emote("rauchen")
	_check(emote != null and emote.effect == "cigarette", "Emote rauchen fehlt oder raucht nicht")
	if emote == null:
		get_tree().quit(1)
		return
	_check(emote.order >= 90 and emote.duration == 5.0 and emote.title == "Rauchen", "Platz im Rad oder Dauer falsch")
	_check(_edges(EmoteCigarette.puff_strength.bind(), 0.3) == 3, "nicht drei Züge")
	_check(_edges(func(t: float) -> float: return 1.0 if EmoteCigarette.is_exhaling(t) else 0.0, 0.5) == 3,
			"nicht dreimal Ausatmen")
	_check(EmoteCigarette.THROW_AT < emote.duration - 0.5, "Kippe fliegt zu spät")

	# Wie im Spiel: Figur in einem Körper, der sich bewegt
	var body := CharacterBody3D.new()
	add_child(body)
	body.global_position = Vector3(3, 0, -2)
	var c: Character = CharacterScene.instantiate()
	body.add_child(c)
	c.rotation.y = 0.7
	c.play_emote(emote)
	var effect: CPUParticles3D = c._emote_effect
	var cig: EmoteCigarette = effect._cigarette
	_check(cig != null and cig.cigarette != null and cig.lighter != null, "Zigarette oder Feuerzeug fehlt")
	if cig == null or cig.cigarette == null:
		_finish()
		return
	_check(cig.cigarette.get_parent() == c.get_node("Model/ArmR"), "Zigarette nicht in der rechten Hand")
	_check(cig.lighter.get_parent() == c.get_node("Model/ArmL"), "Feuerzeug nicht in der linken Hand")

	var flame_seen := false
	var heard := false
	var lighter_near := INF
	var mouth_far := 0.0 # weiteste Entfernung bei den Zügen
	var sagging := 0.0 # so weit neigt sich der Kopf nach dem Wegschnippen nach vorn (Grad)
	var glow_puff := 0.0
	var glow_rest := INF
	var smoke_seen := false
	var smoke_off_between := false
	var butt_ok := false
	var in_head := false
	var t := 0.0
	while t < emote.duration + 0.1:
		await get_tree().process_frame
		t = effect._time
		if not is_instance_valid(effect) or effect._cigarette == null:
			break
		var mouth := c.global_transform * EmoteEffect.on_head(c, EmoteCigarette.MOUTH) # wo die Lippen gerade sind
		if cig.thrown:
			sagging = maxf(sagging, rad_to_deg(-(c.get_node("Model").transform * c.get_node("Model/Head").transform).basis.get_euler().x))
		if cig.flame.emitting:
			flame_seen = true
			lighter_near = minf(lighter_near, cig.flame.global_position.distance_to(_tip(cig.cigarette)))
		if not c.find_children("*", "AudioStreamPlayer3D", true, false).is_empty():
			heard = true
		if is_instance_valid(cig.cigarette):
			var filter := cig.cigarette.global_transform * Vector3(0, 0, EmoteCigarette.CIG_LENGTH * 0.5)
			if EmoteCigarette.puff_strength(t) > 0.9:
				mouth_far = maxf(mouth_far, filter.distance_to(mouth))
				# Filter vor den Lippen (nicht im Kopf), Glut weiter vorn
				var head: Node3D = c.get_node("Model/Head")
				var f := head.global_transform.affine_inverse() * filter
				var g := head.global_transform.affine_inverse() * _tip(cig.cigarette)
				if f.z > -0.24 or g.z > f.z - 0.1:
					in_head = true
				glow_puff = maxf(glow_puff, cig.ember_material.albedo_color.r)
			elif t > EmoteCigarette.LIT_AT:
				glow_rest = minf(glow_rest, cig.ember_material.albedo_color.r)
		if EmoteCigarette.is_exhaling(t) and effect.emitting:
			smoke_seen = true
		if t > 2.85 and t < 2.95 and not effect.emitting:
			smoke_off_between = true
		if cig.thrown:
			butt_ok = true
	_check(flame_seen and heard, "beim Anzünden keine Flamme oder kein Ton")
	_check(lighter_near < 0.15, "Flamme nicht an der Zigarette (%.2f m)" % lighter_near)
	_check(mouth_far > 0.0 and mouth_far < 0.05, "Filter bei den Zügen nicht am Mund (%.2f m)" % mouth_far)
	_check(sagging < 8.0, "knickt nach dem Wegschnippen ab (%.0f Grad)" % sagging)
	_check(not in_head, "Zigarette steckt bei einem Zug im Kopf oder zeigt nicht nach vorn")
	_check(glow_puff > glow_rest + 1.0, "Glut glüht beim Zug nicht auf (%.2f / %.2f)" % [glow_puff, glow_rest])
	_check(smoke_seen and smoke_off_between, "kein Rauch beim Ausatmen oder Rauch ohne Pause")
	_check(butt_ok, "Kippe nicht weggeworfen")
	_check(not c.is_emoting(), "Emote endet nicht")
	await get_tree().process_frame
	_check(c.get_node("Model/ArmR").find_children("Zigarette", "", true, false).is_empty()
			and c.get_node("Model/ArmL").find_children("Feuerzeug", "", true, false).is_empty(),
			"Zigarette oder Feuerzeug bleibt an der Figur")

	var butts := _butts()
	_check(butts.size() == 1, "erwartet eine Kippe in der Welt, gefunden: %d" % butts.size())
	if butts.size() != 1:
		_finish()
		return
	var butt: Node3D = butts[0]
	_check(butt.landed, "Kippe liegt nach dem Emote noch nicht")
	_check(not body.is_ancestor_of(butt), "Kippe hängt an der Figur")
	var offset := butt.global_position - c.global_position
	var forward := -c.global_basis.z.normalized()
	_check(offset.dot(forward) > 0.3 and Vector2(offset.x, offset.z).length() < 3.0,
			"Kippe liegt nicht vor der Figur (%s)" % offset)
	_check(absf(butt.global_position.y) < 0.05, "Kippe liegt nicht am Boden (%.2f)" % butt.global_position.y)
	_check(butt.find_children("*", "CollisionObject3D", true, false).is_empty()
			and butt.find_children("*", "CollisionShape3D", true, false).is_empty(), "Kippe hat Kollision")
	_check((butt.get_node("Zigarette/Rauch") as CPUParticles3D).emitting, "Kippe raucht nicht")
	var at := butt.global_position
	body.global_position += Vector3(5, 0, 0)
	await get_tree().process_frame
	_check(butt.global_position.distance_to(at) < 0.001, "Kippe läuft mit der Figur mit")

	# Nach ein paar Sekunden weg (Zeit vorspulen)
	butt._process(EmoteButt.LIFETIME - 1.0)
	_check(is_instance_valid(butt) and butt.scale.is_equal_approx(Vector3.ONE), "Kippe verschwindet zu früh")
	butt._process(1.5)
	_check(butt.scale.x < 1.0, "Kippe schrumpft nicht")
	butt._process(EmoteButt.FADE_TIME)
	await get_tree().process_frame
	_check(not is_instance_valid(butt), "Kippe bleibt liegen")

	# Abgebrochen (nach 1 s ein anderes Emote): nichts in der Hand, keine Kippe
	c.play_emote(emote)
	await get_tree().create_timer(1.0).timeout
	c.play_emote(EmoteRegistry.get_emote("winken"))
	await get_tree().create_timer(EmoteCigarette.THROW_AT).timeout
	_check(_butts().is_empty(), "Kippe trotz Abbruch")
	_check(c.find_children("Zigarette", "", true, false).is_empty()
			and c.find_children("Feuerzeug", "", true, false).is_empty(), "nach Abbruch bleibt etwas in der Hand")

	# Bodenhöhe: Kiste vor der Figur, die Kippe landet obendrauf
	var box := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(10, 1, 10)
	box.add_child(shape)
	add_child(box)
	box.global_position = c.global_position - c.global_basis.z * 6.0 + Vector3(0, -0.1, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hand := c.global_position + Vector3(0, 1.4, 0)
	var y := EmoteButt.find_ground(c, hand, -c.global_basis.z * 2.4 + Vector3.UP * 1.6)
	_check(absf(y - 0.4) < 0.01, "Bodenhöhe nicht gefunden (%.2f)" % y)
	box.queue_free()

	# Obergrenzen
	for i in 5:
		EmoteButt.drop(c, Transform3D(Basis(), Vector3(i, 1, 0)), Vector3.ZERO, 1)
	await get_tree().process_frame
	_check(_butts().size() == EmoteButt.MAX_PER_OWNER, "mehr als %d Kippen pro Spieler" % EmoteButt.MAX_PER_OWNER)
	for i in EmoteButt.MAX_TOTAL + 6:
		EmoteButt.drop(c, Transform3D(Basis(), Vector3(i, 1, 3)), Vector3.ZERO, 100 + i)
	await get_tree().process_frame
	_check(_butts().size() == EmoteButt.MAX_TOTAL and EmoteButt.count() == EmoteButt.MAX_TOTAL,
			"Obergrenze insgesamt wirkt nicht (%d)" % _butts().size())
	_finish()


## Glut am vorderen Ende der Zigarette
func _tip(cigarette: Node3D) -> Vector3:
	return cigarette.global_transform * Vector3(0, 0, -EmoteCigarette.CIG_LENGTH * 0.5)


## Wie oft f über 0..5 s über die Schwelle steigt
func _edges(f: Callable, threshold: float) -> int:
	var count := 0
	var above := false
	for i in 501:
		var now: bool = f.call(i * 0.01) > threshold
		if now and not above:
			count += 1
		above = now
	return count


func _butts() -> Array[Node]:
	return find_children("*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == EmoteButt and not n.is_queued_for_deletion())


func _finish() -> void:
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
