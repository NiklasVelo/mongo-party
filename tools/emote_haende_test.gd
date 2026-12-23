extends Node
## Test: Beim 6-7-Emote hängen die Zahlen an den Händen (als Szene, weil die Figur Autoloads nutzt):
##   godot --headless --path . res://tools/emote_haende_test.tscn
## Die 6 gehört der rechten, die 7 der linken Hand, in jedem Bild der Animation, und die
## Zahl der oberen Hand ist größer. Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
## So weit darf der Ruf höchstens von der Handspitze weg sein (m)
const MAX_DISTANCE := 0.45

var _failed := 0
var _checks := 0


func _ready() -> void:
	var c: Character = CharacterScene.instantiate()
	add_child(c)
	c.global_position = Vector3(3, 0, -2)
	c.rotation.y = 0.7
	var emote := EmoteRegistry.get_emote("six_seven")
	_check(emote != null, "six_seven nicht gefunden")
	if emote == null:
		get_tree().quit(1)
		return
	c.play_emote(emote)
	var arm_l: Node3D = c.get_node("Model/ArmL")
	var arm_r: Node3D = c.get_node("Model/ArmR")
	var labels := c.find_children("*", "Label3D", true, false).filter(
			func(n: Node) -> bool: return n.get_parent() == arm_l or n.get_parent() == arm_r)
	_check(labels.size() == 2, "erwartet zwei Rufe an den Armen, gefunden: %d" % labels.size())
	var six: Label3D = null
	var seven: Label3D = null
	for l: Label3D in labels:
		if l.text == "6":
			six = l
		elif l.text == "7":
			seven = l
	_check(six != null and six.get_parent() == arm_r, "die 6 hängt nicht an der rechten Hand")
	_check(seven != null and seven.get_parent() == arm_l, "die 7 hängt nicht an der linken Hand")
	_check(not _above_head(c, "6 7!"), "über dem Kopf steht noch ein Ruf")
	if six == null or seven == null:
		get_tree().quit(1)
		return
	var moved := 0.0
	var differ := 0.0
	var last := six.global_position
	for frame in 90:
		c._process(1.0 / 30.0)
		var tip_r := arm_r.global_transform * Vector3(0, -0.6, 0)
		var tip_l := arm_l.global_transform * Vector3(0, -0.6, 0)
		_check(six.global_position.distance_to(tip_r) < MAX_DISTANCE, "6 weit von der rechten Hand (Bild %d)" % frame)
		_check(seven.global_position.distance_to(tip_l) < MAX_DISTANCE, "7 weit von der linken Hand (Bild %d)" % frame)
		_check(six.global_position.distance_to(tip_l) > six.global_position.distance_to(tip_r),
				"6 ist näher an der linken Hand (Bild %d)" % frame)
		six._process(0.0)
		seven._process(0.0)
		if absf(tip_r.y - tip_l.y) > 0.3:
			_check((six.scale.x > seven.scale.x) == (tip_r.y > tip_l.y), "die Zahl der oberen Hand ist nicht größer (Bild %d)" % frame)
			differ = maxf(differ, absf(six.scale.x - seven.scale.x))
		moved = maxf(moved, six.global_position.distance_to(last))
	_check(moved > 0.01, "die 6 bewegt sich nicht mit der Hand")
	_check(differ > 0.6, "Zahlen kaum verschieden groß (%.2f)" % differ)
	var tag: Label3D = c.get_node("Model/NameTag")
	_check(not tag.is_processing() and tag.scale == Vector3.ONE, "das Namensschild ändert seine Größe")
	c.stop_emote()
	await get_tree().process_frame
	_check(not is_instance_valid(six) and not is_instance_valid(seven), "Rufe bleiben nach dem Emote stehen")
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _above_head(c: Character, text: String) -> bool:
	for l: Label3D in c.find_children("*", "Label3D", true, false):
		if l.text == text:
			return true
	return false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
