extends Node
## Test der Kleidung an der Spielfigur, ohne Fenster (als Szene, weil Character die Autoloads braucht):
##   godot --headless --path . res://tools/kleidung_test.tscn
## Kleidung hängt am Rumpf, Ärmel (Feld "sleeves", docs/kosmetik.md „Kleidung“) an beiden Armen, links
## gespiegelt, und verschwinden beim Umziehen wieder. Ohne Fenster überspringt set_cosmetics() das
## Anziehen, deshalb ruft der Test _put_on_clothes() direkt auf.
## Endet mit 0 (alles gut) oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const TungLook := preload("res://minigames/tung_sahur/tung_look.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	await get_tree().process_frame
	var torso: Node3D = figure.get_node("Model/Torso")
	var arms: Array[Node3D] = [figure.get_node("Model/ArmL/Mesh"), figure.get_node("Model/ArmR/Mesh")]

	figure._put_on_clothes("tshirt_weiss")
	_check(torso.get_node_or_null("Clothes") != null, "T-Shirt nicht am Rumpf")
	for arm in arms:
		var sleeve := arm.get_node_or_null("Sleeves") as Node3D
		_check(sleeve != null, "T-Shirt ohne Ärmel an " + str(arm.get_parent().name))
		if sleeve:
			# Ursprung der Ärmel ist das Schultergelenk (Arm-Knoten)
			_check(sleeve.global_position.is_equal_approx(arm.get_parent().global_position), "Ärmel nicht an der Schulter")
	var right := _sleeve_box(arms[1])
	var left := _sleeve_box(arms[0])
	_check(right.size.x > 0.15 and right.get_center().x > 0.3, "rechter Ärmel nicht am rechten Arm")
	_check(is_equal_approx(left.get_center().x, -right.get_center().x), "linker Ärmel nicht gespiegelt")
	_check(right.position.y > figure.get_node("Model/ArmR").global_position.y - 0.3, "T-Shirt-Ärmel zu lang")

	figure._put_on_clothes("pullover_grau")
	_check(_sleeve_box(arms[1]).position.y < figure.get_node("Model/ArmR").global_position.y - 0.45, "Pulloverärmel zu kurz")
	for arm in arms:
		_check(arm.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Sleeves")).size() == 1,
				"Ärmel doppelt nach dem Umziehen")

	# Der Holzklotz (Schläger-Minispiel) hat keine Ärmel, danach sind sie wieder da
	TungLook.apply(figure)
	_check(not (arms[1].get_node("Sleeves") as Node3D).visible, "Ärmel am Holzklotz sichtbar")
	TungLook.revert(figure, Color.BLUE)
	_check((arms[1].get_node("Sleeves") as Node3D).visible, "Ärmel nach dem Holzklotz weg")

	figure._put_on_clothes("muskelshirt_weiss")
	_check(torso.get_node_or_null("Clothes") != null, "Muskelshirt nicht am Rumpf")
	for arm in arms:
		_check(arm.get_node_or_null("Sleeves") == null, "Muskelshirt hat Ärmel")
	figure._put_on_clothes("pullover_grau")
	figure._put_on_clothes("")
	_check(torso.get_node_or_null("Clothes") == null, "Kleidung nach dem Ausziehen noch da")
	for arm in arms:
		_check(arm.get_node_or_null("Sleeves") == null, "Ärmel nach dem Ausziehen noch da")

	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## Alle Ärmel-Meshes an einem Arm in Weltkoordinaten.
func _sleeve_box(arm: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var sleeve := arm.get_node_or_null("Sleeves")
	if sleeve == null:
		return box
	for mesh: MeshInstance3D in sleeve.find_children("*", "MeshInstance3D", true, false):
		var part := mesh.global_transform * mesh.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
