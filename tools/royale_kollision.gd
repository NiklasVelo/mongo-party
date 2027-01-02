extends Node
## Fingerabdruck der Kollision auf der Insel von Mongo Royale: jede Form mit Lage und Maßen in eine Textdatei, sortiert.
## Zwei Fassungen lassen sich so mit diff vergleichen (neue Deko darf keine Deckung und keine Wand ändern):
##   godot --headless --path . res://tools/royale_kollision.tscn -- --datei /pfad/vorher.txt [--gross] [--sichtbar]
## Dazu Sichtlinien: 4000 Strahlen aus fester Saat, Trefferpunkt je Strahl. battle_royale_test.gd prüft die Prüfsumme mit.

const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrMapBig := preload("res://minigames/battle_royale/br_map_big.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var visual := args.has("--sichtbar") # auch die Fassung mit Bild darf nichts Festes dazustellen
	var map: BrMap = BrMapBig.new() if args.has("--gross") else BrMap.new()
	var root := Node3D.new()
	add_child(root)
	map.build(root, visual)
	for i in 3:
		await get_tree().physics_frame
	var lines := describe(root)
	var shapes := lines.size()
	lines.append_array(rays(root.get_world_3d().direct_space_state, map.area().grow(-8.0)))
	for list: Array in BrLoot.make_spots(map).values():
		for spot: Vector3 in list:
			lines.append("Beute %.3f %.3f %.3f" % [spot.x, spot.y, spot.z])
	print("Aufbau: %s" % map.stats)
	print("%d Formen, Prüfsumme der Karte %d, Prüfsumme gesamt %s" % [shapes, map.checksum(), "\n".join(lines).sha256_text().left(16)])
	if args.has("--datei"):
		var file := FileAccess.open(args[args.find("--datei") + 1], FileAccess.WRITE)
		file.store_string("\n".join(lines) + "\n")
	get_tree().quit()


## Eine Zeile je Form, sortiert.
static func describe(root: Node) -> PackedStringArray:
	var lines := PackedStringArray()
	for node: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
		var at := node.global_transform
		var what := node.shape.get_class()
		if node.shape is BoxShape3D:
			what += " %.3v" % node.shape.size
		elif node.shape is ConvexPolygonShape3D:
			what += " " + str(hash(node.shape.points))
		elif node.shape is ConcavePolygonShape3D:
			what += " " + str(hash(node.shape.get_faces()))
		var body := node.get_parent() as CollisionObject3D
		lines.append("%s | Ebene %d Maske %d | %.3v | %.3v %.3v %.3v" % [what, body.collision_layer, body.collision_mask, at.origin, at.basis.x, at.basis.y, at.basis.z])
	lines.sort()
	return lines


static func rays(space: PhysicsDirectSpaceState3D, area := Rect2(-120, -120, 240, 240)) -> PackedStringArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3464
	var lines := PackedStringArray()
	for i in 4000:
		var from := Vector3(rng.randf_range(area.position.x, area.end.x), rng.randf_range(2.0, 9.0), rng.randf_range(area.position.y, area.end.y))
		var to := from + Vector3(rng.randf_range(-60, 60), rng.randf_range(-6, 3), rng.randf_range(-60, 60))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		lines.append("Strahl %d %s" % [i, "frei" if hit.is_empty() else "%.2v" % hit["position"]])
	return lines
