extends Node3D
## Test des Emotes „Haufen“: Sieht man den Haufen, und bekommt ihn jeder Rechner?
##   godot --headless --path . res://tools/emote_haufen_sicht_test.tscn
## 1. Sichtbarkeit ohne Grafikkarte: Strahlen von der Kamera zu den Ecken des Haufens, die zur
##    Kamera zeigen; verdeckt ist eine Ecke, wenn ein Kasten der Figur (Rumpf, Beine, Arme, Kopf)
##    im Weg liegt. Geprüft auf der Lobby-Bühne (Figuren schauen zur Kamera, Kamerapose und
##    Figurenplätze wie in ui/party_background.gd), von hinten (Third-Person-Kamera) und von
##    vorn auf Augenhöhe nach dem Emote (in der Hocke liegt er unter der Figur, dort nur gemessen).
## 0. Der Haufen liegt direkt unter der hockenden Figur (unter der Hüfte), nicht seitlich versetzt,
##    in jeder Blickrichtung und auch, wenn der Körper (wie PlayerAvatar) selbst gedreht ist.
## 2. Jeder Rechner legt ihn selbst ab: zwei Szenen (wie zwei Clients) mit einer Figur desselben
##    Spielers bekommen auf ein Emote übers Netz (NetworkManager.emote_played) beide genau einen
##    Haufen an derselben Stelle, die Figur eines anderen Spielers keinen.
## 3. Nach einem Szenenwechsel (Minispiel samt Haufen freigegeben) erscheinen weiter Haufen.
##    (Früher blieb der freigegebene Haufen in der Liste, und jeder weitere brach ab.)
## 4. Zwei Haufen an derselben Stelle liegen nebeneinander, nicht ineinander.
## Endet mit 0 oder 1.

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")

## Kamera und Figurenplätze der Lobby-Bühne (ui/party_background.gd: Position, Drehung zur Kamera)
const LOBBY_CAMERA := Vector3(0, 3.2, 15.5)
## (Die Läufer auf Platz 2 und 6 drehen sich beim Emote ganz zur Kamera, also 0.)
const LOBBY_POSES := [
	[Vector3(-8.0, 0.1, 0.5), 0.5], [Vector3(-5.6, 0.1, -1.2), 0.3], [Vector3(-3.6, 0.1, 2.4), 0.0],
	[Vector3(-10.2, 0.6, -3.5), 0.6], [Vector3(8.2, 0.1, 0.4), -0.5], [Vector3(5.4, 0.1, -1.6), -0.2],
	[Vector3(3.8, 0.1, 2.6), 0.0], [Vector3(10.0, 0.6, -3.2), -1.2], [Vector3(-13.0, 0.4, -4.0), 0.4],
	[Vector3(13.0, 0.4, -4.0), -0.4], [Vector3(-11.6, 0.1, 0.8), 0.7], [Vector3(11.6, 0.1, 0.8), -0.7],
]
## So viel vom Haufen muss mindestens zu sehen sein (Anteil der Ecken)
const MIN_SEEN := 0.5
## So weit darf der Haufen (waagerecht) höchstens von der Stelle unter der Hüfte bzw. von den
## Füßen der Figur weg liegen
const MAX_FROM_HIP := 0.03
const MAX_FROM_FEET := 0.3
const PEER := 4711
const OTHER_PEER := 4712

var _failed := 0
var _checks := 0


func _ready() -> void:
	_check_under_figure()
	_check_after_scene_change()
	await _check_visibility()
	await _check_every_client()
	_check_spacing()
	_finish()


func _check_visibility() -> void:
	var emote := EmoteRegistry.get_emote("haufen")
	var worst := {}
	for i in LOBBY_POSES.size():
		var c := _figure(self, LOBBY_POSES[i][0], PI + float(LOBBY_POSES[i][1]))
		c.play_emote(emote)
		_advance(c, EmoteEffect.HEAP_AT)
		var heap := _drop_now(c)
		var behind := c.global_position + Vector3.UP * 1.6 \
				+ Basis(Vector3.UP, c.global_rotation.y) * Basis(Vector3.RIGHT, -0.45) * Vector3(0, 0, 7)
		var front := c.global_position + Basis(Vector3.UP, c.global_rotation.y) * Vector3(0, 1.6, -6)
		var views := {"Lobby": LOBBY_CAMERA, "hinten": behind, "vorn": front}
		for view: String in views:
			var squat := _seen(heap, c, views[view])
			worst[view + " Hocke"] = minf(worst.get(view + " Hocke", 1.0), squat)
		_advance(c, emote.duration - EmoteEffect.HEAP_AT + 0.6)
		_check(not c.is_emoting(), "Emote endet nicht")
		for view: String in views:
			var stand := _seen(heap, c, views[view])
			worst[view] = minf(worst.get(view, 1.0), stand)
			_check(stand >= MIN_SEEN, "Platz %d, %s, nach dem Emote: nur %d %% des Haufens zu sehen"
					% [i, view, roundi(stand * 100)])
		c.get_parent().queue_free()
		heap.queue_free()
	await get_tree().process_frame
	var text := PackedStringArray()
	for view: String in worst:
		text.append("%s %d %%" % [view, roundi(worst[view] * 100)])
	print("Schlechteste Sicht auf den Haufen: ", ", ".join(text))


## Wie auf zwei Clients: Das Emote kommt übers Netz, jede Szene legt ihren Haufen selbst ab.
func _check_every_client() -> void:
	var worlds: Array[Node3D] = []
	var figures: Array[Character] = []
	for i in 2:
		var world := Node3D.new()
		world.name = "Client%d" % i
		add_child(world)
		worlds.append(world)
		var c := _figure(world, Vector3(2, 0, 1), 0.4)
		c.follow_emotes(PEER)
		figures.append(c)
		var other := _figure(world, Vector3(-3, 0, 0), 0.0)
		other.follow_emotes(OTHER_PEER)
	NetworkManager.emote_played.emit(PEER, "haufen")
	_check(figures.all(func(c: Character) -> bool: return c.is_emoting()), "Emote kommt nicht bei jeder Figur an")
	await get_tree().create_timer(EmoteEffect.HEAP_AT + 0.4).timeout
	var spots: Array[Vector3] = []
	for world in worlds:
		var heaps := _heaps_in(world)
		_check(heaps.size() == 1, "%s: erwartet ein Haufen, gefunden %d" % [world.name, heaps.size()])
		if heaps.size() == 1:
			spots.append(heaps[0].global_position)
			_check(heaps[0].get_parent() == world, "%s: Haufen hängt nicht in der Welt" % world.name)
			_check(heaps[0].scale.is_equal_approx(Vector3.ONE), "%s: Haufen nicht in voller Größe" % world.name)
	_check(spots.size() == 2 and spots[0].is_equal_approx(spots[1]), "Haufen liegt auf den Rechnern verschieden")
	_check(EmoteHeap.LIFETIME >= 60.0, "Haufen liegt weniger als eine Minute")
	for world in worlds:
		world.queue_free()
	await get_tree().process_frame


## Der Haufen liegt unter der Hüfte der hockenden Figur, in Figur-Koordinaten immer an derselben
## Stelle, egal wie Figur und Körper gedreht sind.
func _check_under_figure() -> void:
	var emote := EmoteRegistry.get_emote("haufen")
	var local_spots: Array[Vector3] = []
	for turn: Array in [[0.0, 0.0], [0.0, 1.1], [0.0, PI], [0.0, -2.3], [1.2, 0.0], [-0.8, 2.6], [PI, 0.5]]:
		var world := Node3D.new()
		add_child(world)
		var c := _figure(world, Vector3(3, 0.4, -2), turn[1])
		(c.get_parent() as Node3D).rotation.y = turn[0]
		c.hold_emote_pose(emote, EmoteEffect.HEAP_AT) # Hocke wie beim Ablegen, ohne Ton und Zeitgeber
		var hip := ((c.get_node("Model/LegL") as Node3D).global_position
				+ (c.get_node("Model/LegR") as Node3D).global_position) / 2.0
		var heap := EmoteHeap.drop_under(c, 1)
		var at := heap.global_position
		var label := "Körper %.1f, Figur %.1f" % turn
		_check(Vector2(at.x - hip.x, at.z - hip.z).length() < MAX_FROM_HIP,
				"%s: Haufen nicht unter der Hüfte (%s, Hüfte %s)" % [label, at, hip])
		_check(Vector2(at.x - c.global_position.x, at.z - c.global_position.z).length() < MAX_FROM_FEET,
				"%s: Haufen seitlich neben der Figur (%s, Füße %s)" % [label, at, c.global_position])
		_check(is_equal_approx(at.y, c.global_position.y), "%s: Haufen nicht am Boden" % label)
		local_spots.append(c.global_transform.affine_inverse() * at)
		world.free()
	for spot in local_spots:
		_check(spot.distance_to(local_spots[0]) < 0.01,
				"Haufen liegt je nach Drehung anders zur Figur (%s statt %s)" % [spot, local_spots[0]])
	print("Haufen in Figur-Koordinaten: ", local_spots[0])


func _check_after_scene_change() -> void:
	var old_scene := Node3D.new()
	add_child(old_scene)
	_check(EmoteHeap.drop_under(_figure(old_scene, Vector3.ZERO, 0.0), 1) != null, "kein Haufen im Minispiel")
	old_scene.free()
	var world := Node3D.new()
	add_child(world)
	var heap := EmoteHeap.drop_under(_figure(world, Vector3.ZERO, 0.0), 1)
	_check(heap != null and heap.is_inside_tree(), "nach dem Szenenwechsel erscheint kein Haufen mehr")
	_check(EmoteHeap.count() == 1, "Liste der Haufen enthält Freigegebene (%d)" % EmoteHeap.count())
	world.free()


func _check_spacing() -> void:
	var world := Node3D.new()
	add_child(world)
	var c := _figure(world, Vector3.ZERO, 0.0)
	var a := EmoteHeap.drop_under(c, 1)
	var b := EmoteHeap.drop_under(c, 2)
	_check(a != null and b != null and a.global_position.distance_to(b.global_position) >= EmoteHeap.SPACING * 0.9,
			"zwei Haufen an derselben Stelle liegen ineinander")
	world.queue_free()


## Figur in einem Körper, der Körper in parent (wie PlayerAvatar)
func _figure(parent: Node3D, at: Vector3, yaw: float) -> Character:
	var body := CharacterBody3D.new()
	parent.add_child(body)
	body.global_position = at
	var c: Character = CharacterScene.instantiate()
	body.add_child(c)
	c.rotation.y = yaw
	return c


func _advance(c: Character, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		c._process(0.05)
		t += 0.05


## Legt den Haufen gleich (statt nach dem Zeitgeber) und zieht ihn auf volle Größe
func _drop_now(c: Character) -> Node3D:
	var heap := EmoteHeap.drop_under(c, c.get_instance_id())
	heap._process(0.5)
	return heap


## Anteil der Ecken des Haufens, die zur Kamera zeigen und nicht von der Figur verdeckt sind
func _seen(heap: Node3D, figure: Character, camera: Vector3) -> float:
	var mesh: Mesh = (heap.get_node("Mesh") as MeshInstance3D).mesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var boxes: Array[MeshInstance3D] = []
	for n in figure.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).is_visible_in_tree():
			boxes.append(n)
	var facing := 0
	var seen := 0
	for i in points.size():
		var p := heap.global_transform * points[i]
		var normal := (heap.global_basis * normals[i]).normalized()
		if normal.dot(camera - p) <= 0.0:
			continue
		facing += 1
		if not boxes.any(func(m: MeshInstance3D) -> bool: return _blocks(m, camera, p)):
			seen += 1
	return float(seen) / maxf(1.0, facing)


## Liegt der Kasten m zwischen from und to? (Strahl gegen die Hülle im Raum des Kastens)
func _blocks(m: MeshInstance3D, from: Vector3, to: Vector3) -> bool:
	var inv := m.global_transform.affine_inverse()
	var a := inv * from
	var d := inv * to - a
	var box := m.mesh.get_aabb()
	var t0 := 0.0
	var t1 := 0.999
	for axis in 3:
		if absf(d[axis]) < 1e-6:
			if a[axis] < box.position[axis] or a[axis] > box.end[axis]:
				return false
			continue
		var ta := (box.position[axis] - a[axis]) / d[axis]
		var tb := (box.end[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return false
	return true


func _heaps_in(node: Node) -> Array[Node]:
	return node.find_children("*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return n.get_script() == EmoteHeap and not n.is_queued_for_deletion())


func _finish() -> void:
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)
