extends Node3D
## Test des Emotes „Haufen“ (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_haufen_test.tscn
## Die Figur hockt (Hüfte tiefer, Füße nicht im Boden), der Sound kommt an der Figur, der Haufen
## liegt direkt unter ihr in der Welt (nicht an der laufenden Spielfigur), ohne Kollision, und
## verschwindet nach gut einer Minute. Abbruch vorher = kein Haufen. Obergrenzen. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	var emote := EmoteRegistry.get_emote("haufen")
	_check(emote != null and emote.effect == "poop", "Emote haufen fehlt oder hat keinen Haufen")
	if emote == null:
		get_tree().quit(1)
		return
	# Wie im Spiel: Figur in einem Körper, der sich bewegt
	var body := CharacterBody3D.new()
	add_child(body)
	body.global_position = Vector3(3, 0, -2)
	var c: Character = CharacterScene.instantiate()
	body.add_child(c)
	c.rotation.y = 0.7
	c.play_emote(emote)
	for i in 20:
		c._process(0.05)
	var model: Node3D = c.get_node("Model")
	_check(model.position.y < -0.2, "Figur geht nicht in die Hocke (Höhe %.2f)" % model.position.y)
	for leg: String in ["Model/LegL/Mesh", "Model/LegR/Mesh"]:
		var mesh: MeshInstance3D = c.get_node(leg) # in der Hocke in den Rumpf geschoben, deshalb nicht ab dem Gelenk
		var half := mesh.mesh.get_aabb().size / 2.0
		var low := INF
		for x: float in [-half.x, half.x]:
			for z: float in [-half.z, half.z]:
				low = minf(low, (mesh.global_transform * Vector3(x, -half.y, z)).y)
		_check(low > -0.03 and low < 0.03, "%s nicht am Boden (%.2f)" % [leg, low])

	# Echte Zeit: Sound kurz vor dem Haufen, der Haufen nach EmoteEffect.HEAP_AT
	c.play_emote(emote)
	var heard := false
	var t := 0.0
	while t < EmoteEffect.HEAP_AT + 0.3:
		await get_tree().process_frame
		t += get_process_delta_time()
		if not c.find_children("*", "AudioStreamPlayer3D", true, false).is_empty():
			heard = true
	_check(heard, "kein Sound an der Figur")
	var heaps := _heaps()
	_check(heaps.size() == 1, "erwartet ein Haufen in der Welt, gefunden: %d" % heaps.size())
	if heaps.size() != 1:
		_finish()
		return
	var heap: Node3D = heaps[0]
	var offset := heap.global_position - c.global_position
	var side := c.global_basis.x.normalized()
	_check(Vector2(offset.x, offset.z).length() < 0.3 and absf(offset.dot(side)) < 0.05,
			"Haufen liegt nicht direkt unter der Figur (%s)" % offset)
	_check(absf(heap.global_position.y) < 0.01, "Haufen liegt nicht am Boden")
	_check(heap.find_children("*", "CollisionObject3D", true, false).is_empty()
			and heap.find_children("*", "CollisionShape3D", true, false).is_empty(), "Haufen hat Kollision")
	_check(heap.find_children("*", "CPUParticles3D", true, false).size() == 2, "Fliegen oder Gestank fehlen")
	await get_tree().create_timer(0.4).timeout
	_check(heap.scale.is_equal_approx(Vector3.ONE), "Haufen ist nach dem Plopp nicht in voller Größe")
	body.global_position += Vector3(5, 0, 0)
	await get_tree().process_frame
	_check(offset.distance_to(heap.global_position - Vector3(3, 0, -2)) < 0.01, "Haufen läuft mit der Figur mit")

	# Nach gut einer Minute weg (Zeit vorspulen)
	heap._process(EmoteHeap.LIFETIME - 2.0)
	_check(is_instance_valid(heap) and heap.scale.is_equal_approx(Vector3.ONE), "Haufen verschwindet zu früh")
	heap._process(2.5)
	_check(heap.scale.x < 1.0, "Haufen sinkt nicht weg")
	heap._process(EmoteHeap.FADE_TIME)
	await get_tree().process_frame
	_check(not is_instance_valid(heap), "Haufen bleibt nach der Minute liegen")

	# Abgebrochen (nach 1 s ein anderes Emote): kein Haufen
	c.play_emote(emote)
	await get_tree().create_timer(1.0).timeout
	c.play_emote(EmoteRegistry.get_emote("winken"))
	await get_tree().create_timer(EmoteEffect.HEAP_AT).timeout
	_check(_heaps().is_empty(), "Haufen trotz Abbruch")

	# Obergrenzen
	for i in 5:
		EmoteHeap.drop(c, Vector3(i, 0, 0), 0.0, 1)
	await get_tree().process_frame
	_check(_heaps().size() == EmoteHeap.MAX_PER_OWNER, "mehr als %d Haufen pro Spieler" % EmoteHeap.MAX_PER_OWNER)
	for i in EmoteHeap.MAX_TOTAL + 6:
		EmoteHeap.drop(c, Vector3(i, 0, 3), 0.0, 100 + i)
	await get_tree().process_frame
	_check(_heaps().size() == EmoteHeap.MAX_TOTAL and EmoteHeap.count() == EmoteHeap.MAX_TOTAL,
			"Obergrenze insgesamt wirkt nicht (%d)" % _heaps().size())
	_finish()


func _heaps() -> Array[Node]:
	return find_children("*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == EmoteHeap and not n.is_queued_for_deletion())


func _finish() -> void:
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
