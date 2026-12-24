extends RefCounted
## Ausrüstung der Einheiten, die es nur in Mongo-Taktik gibt, aus einfachen Körpern wie bei den Liga-Champions
## (moba_gear.gd, dessen Bausteine hier mitbenutzt werden), dazu das Huhn vom Gaukler.

const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
const PLASTER := SurfaceMaterial.Kind.PLASTER
const WOOD := SurfaceMaterial.Kind.WOOD
const STONE := SurfaceMaterial.Kind.STONE
const BROWN := Color(0.5, 0.33, 0.18)
const STEEL := Color(0.75, 0.78, 0.84)
const GOLD := Color(0.95, 0.75, 0.25)


static func attach(character: Node3D, type: String) -> void:
	match type:
		"trommler": # Trommel vor dem Bauch, Schlägel in der Hand
			var drum := _on(character, "Model", Vector3(0.0, 0.95, -0.48)) # noloc
			MobaGear._cylinder(drum, Vector3.ZERO, 0.32, 0.34, Color(0.75, 0.2, 0.25), PLASTER)
			MobaGear._cylinder(drum, Vector3(0.0, 0.18, 0.0), 0.34, 0.05, Color(0.95, 0.92, 0.85), PLASTER)
			MobaGear._cylinder(drum, Vector3(0.0, -0.18, 0.0), 0.34, 0.05, GOLD, PLASTER)
			for arm: String in ["Model/ArmL", "Model/ArmR"]:
				var stick := _on(character, arm, MobaGear.HAND)
				stick.rotation.x = -PI * 0.5
				MobaGear._cylinder(stick, Vector3(0.0, 0.2, 0.0), 0.035, 0.5, BROWN, WOOD)
				MobaGear._sphere(stick, Vector3(0.0, 0.46, 0.0), 0.08, Color(0.95, 0.92, 0.85), PLASTER)
		"knallkopf": # Bombe auf dem Kopf
			var bomb := _on(character, "Model/Head", Vector3(0.0, 0.52, 0.0))
			MobaGear._sphere(bomb, Vector3.ZERO, 0.32, Color(0.12, 0.12, 0.15), STONE)
			MobaGear._cylinder(bomb, Vector3(0.0, 0.34, 0.0), 0.08, 0.1, STEEL, STONE)
			MobaGear._sphere(bomb, Vector3(0.0, 0.46, 0.0), 0.09, Color(3.0, 1.3, 0.3), PLASTER)
		"volta": # Stab mit leuchtender Kugel zwischen zwei Zinken
			var staff := _on(character, "Model/ArmR", MobaGear.HAND)
			MobaGear._cylinder(staff, Vector3(0.0, 0.3, 0.0), 0.05, 1.7, STEEL, STONE)
			for side in [-1.0, 1.0]:
				MobaGear._box(staff, Vector3(side * 0.22, 1.3, 0.0), Vector3(0.06, 0.45, 0.06), GOLD, PLASTER)
			MobaGear._box(staff, Vector3(0.0, 1.1, 0.0), Vector3(0.5, 0.06, 0.06), GOLD, PLASTER)
			MobaGear._sphere(staff, Vector3(0.0, 1.35, 0.0), 0.16, Color(2.6, 2.4, 0.7), PLASTER)
		"angler": # lange Angel, Schnur und Haken
			var rod := _on(character, "Model/ArmR", MobaGear.HAND)
			rod.rotation.x = -PI * 0.3
			MobaGear._cylinder(rod, Vector3(0.0, 0.8, 0.0), 0.04, 1.9, BROWN, WOOD)
			MobaGear._cylinder(rod, Vector3(0.0, 0.15, -0.1), 0.1, 0.1, STEEL, STONE)
			var line := MobaGear._cylinder(rod, Vector3(0.0, 1.45, -0.32), 0.015, 0.75, Color(0.95, 0.95, 0.95), PLASTER)
			line.rotation.x = PI * 0.3
			MobaGear._sphere(rod, Vector3(0.0, 1.17, -0.65), 0.1, Color(0.9, 0.2, 0.2), PLASTER)
		"frosti": # Eiszapfen-Stab
			var staff := _on(character, "Model/ArmR", MobaGear.HAND)
			MobaGear._cylinder(staff, Vector3(0.0, 0.3, 0.0), 0.05, 1.7, Color(0.85, 0.92, 1.0), PLASTER)
			for i in 3:
				var spike := MobaGear._box(staff, Vector3(0.0, 1.3, 0.0), Vector3(0.12, 0.62, 0.12), Color(0.7, 1.5, 1.9), PLASTER)
				spike.rotation.z = i * PI / 3.0
		"tueftler": # Schraubenschlüssel
			var wrench := _on(character, "Model/ArmR", MobaGear.HAND)
			wrench.rotation.x = -PI * 0.5
			MobaGear._box(wrench, Vector3(0.0, 0.4, 0.0), Vector3(0.12, 0.8, 0.08), STEEL, STONE)
			MobaGear._box(wrench, Vector3(0.0, 0.82, 0.0), Vector3(0.4, 0.14, 0.1), STEEL, STONE)
			for side in [-1.0, 1.0]:
				MobaGear._box(wrench, Vector3(side * 0.14, 0.97, 0.0), Vector3(0.11, 0.22, 0.1), STEEL, STONE)
		"gaukler": # Narrenkappe mit Kugeln, Zauberstab
			var hat := _on(character, "Model/Head", Vector3(0.0, 0.3, 0.0))
			for i in 3:
				var horn := _on(hat, ".", Vector3.ZERO)
				horn.rotation.z = (i - 1) * 0.95
				var color := Color(0.3, 0.8, 0.45) if i == 1 else Color(0.35, 0.25, 0.75)
				MobaGear._box(horn, Vector3(0.0, 0.25, 0.0), Vector3(0.26, 0.42, 0.3), color, PLASTER)
				MobaGear._sphere(horn, Vector3(0.0, 0.52, 0.0), 0.1, GOLD, PLASTER)
			var wand := _on(character, "Model/ArmR", MobaGear.HAND)
			wand.rotation.x = -PI * 0.5
			MobaGear._cylinder(wand, Vector3(0.0, 0.3, 0.0), 0.04, 0.7, Color(0.1, 0.1, 0.12), WOOD)
			MobaGear._sphere(wand, Vector3(0.0, 0.68, 0.0), 0.09, Color(2.4, 1.0, 2.0), PLASTER)
		"blechkumpel": # Topfkopf mit Antenne, Zange
			var pot := _on(character, "Model/Head", Vector3(0.0, 0.22, 0.0))
			MobaGear._cylinder(pot, Vector3(0.0, 0.1, 0.0), 0.36, 0.2, STEEL, STONE)
			MobaGear._cylinder(pot, Vector3(0.0, 0.35, 0.0), 0.03, 0.35, STEEL, STONE)
			MobaGear._sphere(pot, Vector3(0.0, 0.56, 0.0), 0.09, Color(2.6, 0.5, 0.4), PLASTER)
		_:
			MobaGear.attach(character, type)


## Ein weißes Huhn (so groß wie eine kleine Figur), Schnabel nach -z wie alle Figuren.
static func make_hen() -> Node3D:
	var hen := Node3D.new()
	var white := Color(0.97, 0.96, 0.92)
	MobaGear._box(hen, Vector3(0.0, 0.62, 0.0), Vector3(0.62, 0.55, 0.85), white, PLASTER)
	MobaGear._box(hen, Vector3(0.0, 0.88, 0.45), Vector3(0.4, 0.45, 0.16), white, PLASTER) # Schwanz
	MobaGear._box(hen, Vector3(0.0, 1.08, -0.38), Vector3(0.36, 0.55, 0.36), white, PLASTER)
	MobaGear._box(hen, Vector3(0.0, 1.42, -0.38), Vector3(0.1, 0.2, 0.3), Color(0.9, 0.15, 0.15), PLASTER) # Kamm
	MobaGear._box(hen, Vector3(0.0, 0.9, -0.6), Vector3(0.1, 0.16, 0.08), Color(0.9, 0.15, 0.15), PLASTER)
	MobaGear._box(hen, Vector3(0.0, 1.08, -0.65), Vector3(0.16, 0.12, 0.22), Color(1.0, 0.65, 0.1), PLASTER) # Schnabel
	for side in [-1.0, 1.0]:
		MobaGear._box(hen, Vector3(side * 0.19, 1.18, -0.45), Vector3(0.04, 0.09, 0.09), Color(0.05, 0.05, 0.05), PLASTER)
		MobaGear._box(hen, Vector3(side * 0.34, 0.65, 0.05), Vector3(0.08, 0.34, 0.5), Color(0.86, 0.84, 0.78), PLASTER)
		MobaGear._box(hen, Vector3(side * 0.15, 0.18, 0.0), Vector3(0.07, 0.36, 0.07), Color(1.0, 0.65, 0.1), PLASTER)
	return hen


static func _on(node: Node3D, path: String, pos: Vector3) -> Node3D:
	var gear := Node3D.new()
	gear.position = pos
	node.get_node(path).add_child(gear)
	return gear
