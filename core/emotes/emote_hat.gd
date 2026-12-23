extends RefCounted
## Kopfstand mit Hut: Alles, was über den Kopf hinausragt (Hut, Dutt, Hörner, hohe Haare), wird platt zwischen
## Kopf und Boden gedrückt, sonst steckte es im Boden. Haare neben und hinter dem Kopf bleiben, wie sie sind.
## Dazu bekommt jedes Kosmetik-Mesh für die Dauer eine zweite Form (Blend Shape), danach wieder das Original.

## Oberkante des Kopfs in Kopf-Koordinaten (Kopf 0,5 m hoch)
const HEAD_TOP := 0.25
## So dick bleibt der platte Hut (m); so hoch steht die Figur dann auf ihm
const FLAT := 0.04
## Der platte Hut geht etwas in die Breite.
const BULGE := 0.15

## Original-Mesh -> Mesh mit platter Form (alle Figuren teilen sie)
static var _cache: Dictionary = {}

## 0 = normal, 1 = platt
var amount := 0.0:
	set(value):
		amount = value
		for entry in _meshes:
			if is_instance_valid(entry[0]):
				entry[0].set_blend_shape_value(0, amount)

## [MeshInstance3D, Original-Mesh]
var _meshes: Array[Array] = []


## cosmetics: der Knoten „Cosmetics“ am Kopf (null = nichts auf dem Kopf).
static func make(cosmetics: Node) -> RefCounted:
	var hat: RefCounted = (load("res://core/emotes/emote_hat.gd") as GDScript).new()
	if cosmetics:
		for mesh: MeshInstance3D in cosmetics.find_children("*", "MeshInstance3D", true, false):
			hat._add(mesh)
	return hat


## So viel höher steht die Figur gerade, weil ein Hut unter ihr liegt.
func lift() -> float:
	return 0.0 if _meshes.is_empty() else FLAT * amount


func restore() -> void:
	for entry in _meshes:
		if is_instance_valid(entry[0]):
			entry[0].mesh = entry[1]
	_meshes.clear()


func _add(node: MeshInstance3D) -> void:
	var above := HEAD_TOP - (node.get_parent() as Node3D).position.y # Meshes liegen relativ zu ihrem Drehpunkt
	var original := node.mesh as ArrayMesh
	if original == null or original.get_aabb().end.y < above + 0.01:
		return
	if not _cache.has(original):
		_cache[original] = _with_flat_shape(original, above)
	_meshes.append([node, original])
	node.mesh = _cache[original]
	node.set_blend_shape_value(0, 0.0)


static func _with_flat_shape(original: ArrayMesh, above: float) -> ArrayMesh:
	var arrays := original.surface_get_arrays(0)
	var points: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i in points.size():
		var h := points[i].y - above
		if h > 0.0:
			var wide := 1.0 + BULGE * (1.0 - exp(-h / 0.1))
			points[i] = Vector3(points[i].x * wide, above + FLAT * (1.0 - exp(-h / 0.08)), points[i].z * wide)
	var flat := []
	flat.resize(Mesh.ARRAY_MAX)
	flat[Mesh.ARRAY_VERTEX] = points
	if arrays[Mesh.ARRAY_NORMAL] != null:
		flat[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape(&"platt")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [flat])
	return mesh
