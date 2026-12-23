extends RefCounted
## Kurze Effekte im Kampf von Mongo-Taktik (nur Anzeige): Ringe, Geschosse, Blitz- und Angelschnüre, Namen
## der Fähigkeiten. Nur Materialien, die core/shader_warmup.gd schon kennt (unbeleuchtet, deckend).

const PROJECTILE_SPEED := 16.0


static func unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


## Ring am Boden, der sich zusammenzieht (grow: der sich ausbreitet).
static func ring(parent: Node3D, pos: Vector3, radius: float, color: Color, grow := false) -> void:
	var mesh: PrimitiveMesh
	if grow:
		var torus := TorusMesh.new()
		torus.outer_radius = maxf(0.4, radius)
		torus.inner_radius = torus.outer_radius * 0.82
		torus.rings = 24
		torus.ring_segments = 6
		mesh = torus
	else:
		var disc := CylinderMesh.new()
		disc.top_radius = maxf(0.4, radius)
		disc.bottom_radius = disc.top_radius
		disc.height = 0.06
		disc.radial_segments = 24
		mesh = disc
	var node := _mesh(parent, mesh, color)
	node.position = pos + Vector3.UP * 0.12
	var tween := node.create_tween()
	if grow:
		tween.tween_property(node, "scale", Vector3.ONE * 1.1, 0.45).from(Vector3.ONE * 0.15)
	else:
		tween.tween_property(node, "scale", Vector3(0.2, 1.0, 0.2), 0.6).from(Vector3(1.1, 1.0, 1.1))
	tween.tween_callback(node.queue_free)


## Zahl über einer Figur (Schaden, Heilung), springt hoch und fällt etwas zurück.
static func number(parent: Node3D, pos: Vector3, value: int, color: Color, big := false) -> void:
	var label := _label(parent, pos, str(value), 58 if big else 40, color)
	label.scale = Vector3.ONE * 1.5
	var side := Vector3(0.35 if value % 2 == 0 else -0.35, 0.0, 0.0)
	var tween := label.create_tween()
	tween.tween_property(label, "position", pos + Vector3.UP * 0.9 + side, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "scale", Vector3.ONE, 0.2)
	tween.tween_property(label, "position", pos + Vector3.UP * 0.55 + side * 1.6, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(label, "scale", Vector3.ONE * 0.5, 0.3)
	tween.tween_callback(label.queue_free)


## Etwas Großes fällt vom Himmel (Meteor, Riesenkiesel) und schlägt ein.
static func strike_down(parent: Node3D, pos: Vector3, radius: float, size: float, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 9
	mesh.rings = 5
	var node := _mesh(parent, mesh, color)
	node.position = pos + Vector3(2.5, 9.0, -2.0)
	var tween := node.create_tween()
	tween.tween_property(node, "position", pos + Vector3.UP * size * 0.5, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(node, "rotation", Vector3(5.0, 3.0, 0.0), 0.28)
	tween.tween_callback(func() -> void:
		ring(parent, pos, radius, color, true)
		splinters(parent, pos, color, 9, 1.6 + radius * 0.4)
		node.queue_free())


## Bruchstücke, die aus einem Punkt nach außen fliegen.
static func splinters(parent: Node3D, pos: Vector3, color: Color, count := 8, reach := 1.5) -> void:
	for i in count:
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * (0.12 + 0.05 * (i % 3))
		var node := _mesh(parent, mesh, color.darkened(0.12 * (i % 3)))
		var way := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / count + 0.3) * reach * (0.7 + 0.15 * (i % 3))
		node.position = pos + Vector3.UP * 0.6
		var tween := node.create_tween()
		tween.tween_property(node, "position", pos + way * 0.6 + Vector3.UP * (1.2 + 0.3 * (i % 2)), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(node, "rotation", Vector3(i, i * 1.7, 0.0), 0.5)
		tween.tween_property(node, "position", pos + way + Vector3.UP * 0.1, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(node.queue_free)


## Eiszapfen, die ringsum aus dem Boden schießen und wieder verschwinden.
static func icicles(parent: Node3D, pos: Vector3, radius: float, color: Color) -> void:
	for i in 10:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = 0.22
		mesh.height = 1.1 + 0.4 * (i % 3)
		mesh.radial_segments = 5
		var node := _mesh(parent, mesh, color)
		var spot := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * radius * sqrt((i + 0.5) / 10.0)
		node.position = pos + spot + Vector3.UP * mesh.height * 0.5
		node.rotation = Vector3(spot.z, 0.0, -spot.x) * 0.18
		node.scale = Vector3(1.0, 0.02, 1.0)
		var tween := node.create_tween()
		tween.tween_property(node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.55)
		tween.tween_property(node, "scale", Vector3(0.6, 0.02, 0.6), 0.25)
		tween.tween_callback(node.queue_free)


## Kleine Kreuze (Heilung) oder Noten, die über einer Figur aufsteigen.
static func rising(parent: Node3D, pos: Vector3, text: String, color: Color, count := 3) -> void:
	for i in count:
		var from := pos + Vector3((i - (count - 1) * 0.5) * 0.5, 1.0 + 0.3 * (i % 2), 0.0)
		var label := _label(parent, from, text, 60, color)
		var tween := label.create_tween()
		tween.tween_property(label, "position", from + Vector3.UP * 1.5, 0.8 + i * 0.12)
		tween.parallel().tween_property(label, "scale", Vector3.ONE * 0.3, 0.8 + i * 0.12)
		tween.tween_callback(label.queue_free)


## Kleine Kugel von einer Figur zur anderen (Orte in Koordinaten von parent).
static func projectile(parent: Node3D, from: Vector3, to: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.32
	mesh.radial_segments = 8
	mesh.rings = 4
	var node := _mesh(parent, mesh, color)
	node.position = from
	var tween := node.create_tween()
	tween.tween_property(node, "position", to, from.distance_to(to) / PROJECTILE_SPEED)
	tween.tween_callback(node.queue_free)


## Leuchtende Linie über mehrere Punkte (Kettenblitz, Angelschnur).
static func beam(parent: Node3D, points: PackedVector3Array, color: Color, width := 0.1, seconds := 0.35) -> void:
	for i in points.size() - 1:
		var gap := points[i].distance_to(points[i + 1])
		if gap < 0.05:
			continue
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, width, gap)
		var node := _mesh(parent, mesh, color)
		node.position = (points[i] + points[i + 1]) * 0.5
		var dir := (points[i + 1] - points[i]) / gap
		node.basis = Basis.looking_at(dir, Vector3.RIGHT if absf(dir.y) > 0.95 else Vector3.UP)
		var tween := node.create_tween()
		tween.tween_property(node, "scale", Vector3(0.1, 0.1, 1.0), seconds)
		tween.tween_callback(node.queue_free)


## Name einer Fähigkeit, steigt kurz auf.
static func shout(parent: Node3D, pos: Vector3, text: String, color: Color) -> void:
	var label := _label(parent, pos, text, 46, color.lerp(Color.WHITE, 0.35))
	label.scale = Vector3.ONE * 0.3
	label.create_tween().tween_property(label, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tween := label.create_tween()
	tween.tween_property(label, "position", pos + Vector3.UP * 0.9, 1.0)
	tween.tween_callback(label.queue_free)


## Bunte Schnipsel, die aus der Mitte nach außen fallen.
static func confetti(parent: Node3D, pos: Vector3, radius: float) -> void:
	for i in 14:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.2, 0.05, 0.2)
		var node := _mesh(parent, mesh, Color.from_hsv(i / 14.0, 0.75, 1.0))
		var spot := pos + Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * radius * (0.35 + 0.65 * fmod(i * 0.37, 1.0))
		node.position = pos + Vector3.UP * 3.0
		var tween := node.create_tween()
		tween.tween_property(node, "position", spot + Vector3.UP * 0.15, 0.55).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(node, "rotation", Vector3(i, i * 2.0, 0.0), 0.55)
		tween.tween_callback(node.queue_free)


static func _label(parent: Node3D, pos: Vector3, text: String, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = PartyTheme.TitleFont
	label.font_size = size
	label.outline_size = 14
	label.outline_modulate = PartyTheme.INK
	label.pixel_size = 0.0085
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 3
	label.outline_render_priority = 2
	label.modulate = color
	parent.add_child(label)
	label.position = pos
	return label


static func _mesh(parent: Node3D, mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = unshaded(Color(color.r * 1.6, color.g * 1.6, color.b * 1.6))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
