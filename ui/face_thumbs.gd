extends Node
## Gesichter der Spieler als kleine Bilder (Abstimmung, ui/vote_card.gd): Kopf der Spielfigur in
## Spielerfarbe mit allem, was der Spieler auf dem Kopf und im Gesicht trägt. Jedes Gesicht wird einmal
## gezeichnet, eines pro Bild, und bleibt gespeichert, bis sich Farbe oder Ausrüstung ändern.
## Alle Kosmetiks durch diese Anzeige ansehen: tools/kosmetik_schau.gd, Prüfung: tools/gesichter_test.gd

const CharacterScene := preload("res://core/character/character.tscn")
const PIXELS := 160
## Blickrichtung: leicht von der Seite und von oben
const EYE := Vector3(-0.55, 0.2, -3.0)
## Größter Ausschnitt (m): Damit ist der Kopf (0,6 m) auch in einer kleinen Zeile noch zu erkennen, und alles außer sehr
## langen oder breiten Haaren passt ganz hinein. Was übersteht, blendet am Rand weich aus.
const MAX_VIEW := 1.4
const MARGIN := 1.05
## So weit steht die dunkle Umrandung der Figur über ihre Meshes hinaus (m)
const OUTLINE := 0.03
## Breite des weichen Randes (Pixel)
const FADE := 14

static var _cache: Dictionary = {}

var _queue: Array[Array] = [] # [Spieler-ID, TextureRect]
var _busy := false
var _viewport: SubViewport
var _camera: Camera3D


func fill(target: TextureRect, id: int) -> void:
	var key := _key(id)
	if _cache.has(key):
		target.texture = _cache[key]
	elif DisplayServer.get_name() != "headless":
		_queue.append([id, target])
		_work()


func _key(id: int) -> String:
	return "%s|%s" % [NetworkManager.get_player_color(id).to_html(), var_to_str(NetworkManager.get_player_cosmetics(id))]


func _work() -> void:
	if _busy:
		return
	_busy = true
	_build_stage()
	while not _queue.is_empty():
		var job: Array = _queue.pop_front()
		var key := _key(job[0])
		if not _cache.has(key):
			await _render(job[0], key)
		if _cache.has(key) and is_instance_valid(job[1]):
			job[1].texture = _cache[key]
	_busy = false


func _render(id: int, key: String) -> void:
	var figure: Character = CharacterScene.instantiate()
	_viewport.add_child(figure)
	figure.set_name_visible(false)
	figure.set_color(NetworkManager.get_player_color(id))
	figure.set_cosmetics(NetworkManager.get_player_cosmetics(id))
	figure.process_mode = Node.PROCESS_MODE_DISABLED
	for part: String in ["Torso", "ArmL", "ArmR", "LegL", "LegR"]:
		figure.get_node("Model/" + part).visible = false
	var head: Node3D = figure.get_node("Model/Head")
	var view := Transform3D(Basis.looking_at(-EYE), head.global_position + EYE)
	var all := bounds(head, view)
	var frame := frame_for(bounds(head, view, false), all)
	_camera.size = frame.size.y
	_camera.global_transform = view.translated_local(Vector3(frame.get_center().x, frame.get_center().y, 0.0))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	figure.queue_free()
	if image and not image.is_empty():
		_fade_edges(image, frame, all)
		image.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(image)


## Umriss des Kopfes in der Bildebene der Kamera view (m, y nach oben), mit oder ohne alles, was er trägt.
static func bounds(head: Node3D, view: Transform3D, with_cosmetics := true) -> Rect2:
	var low := Vector2.INF
	var high := -Vector2.INF
	var worn := head.get_node_or_null("Cosmetics")
	var to_view := view.affine_inverse()
	for mesh: MeshInstance3D in [head] + head.find_children("*", "MeshInstance3D", true, false):
		var is_worn := worn != null and worn.is_ancestor_of(mesh)
		if mesh.mesh == null or is_worn and not with_cosmetics:
			continue
		var edge := Vector2.ZERO if is_worn else Vector2.ONE * OUTLINE
		# Eckpunkte statt Hüllquader: der wäre schräg von der Seite gesehen zu groß
		for surface in mesh.mesh.get_surface_count():
			var points: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in to_view * mesh.global_transform * points:
				low = low.min(Vector2(point.x, point.y) - edge)
				high = high.max(Vector2(point.x, point.y) + edge)
	return Rect2(low, high - low)


## Quadratischer Bildausschnitt: alles, wenn es in MAX_VIEW passt. Sonst bleibt der Kopf in der Mitte, und nach oben
## (Hut) wird mehr gezeigt als nach unten (Zöpfe, Bart). Der Kopf selbst ist immer ganz im Bild.
static func frame_for(head: Rect2, all: Rect2) -> Rect2:
	var size := minf(maxf(all.size.x, all.size.y) * MARGIN, MAX_VIEW)
	var middle := all.get_center()
	if all.size.x > size:
		middle.x = head.get_center().x
	if all.size.y > size:
		var edge := size * (1.0 - 1.0 / MARGIN) / 2.0
		middle.y = minf(all.end.y + edge, head.position.y - edge + size) - size / 2.0
	return Rect2(middle - Vector2.ONE * size / 2.0, Vector2.ONE * size)


## Blendet die Ränder weich aus, an denen etwas übersteht, statt es hart abzuschneiden.
static func _fade_edges(image: Image, frame: Rect2, all: Rect2) -> void:
	var last := image.get_width() - 1
	var sides: Array[bool] = [all.position.x < frame.position.x, all.end.x > frame.end.x,
			all.end.y > frame.end.y, all.position.y < frame.position.y]
	for side in 4:
		if not sides[side]:
			continue
		for depth in FADE:
			var strength := smoothstep(0.0, 1.0, (depth + 0.5) / FADE)
			for i in last + 1:
				var at: Vector2i = [Vector2i(depth, i), Vector2i(last - depth, i), Vector2i(i, depth), Vector2i(i, last - depth)][side]
				var color := image.get_pixelv(at)
				if color.a > 0.0:
					color.a *= strength
					image.set_pixelv(at, color)


func _build_stage() -> void:
	if _viewport:
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(PIXELS, PIXELS)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, PI - 0.4, 0)
	sun.light_energy = 1.1
	_viewport.add_child(sun)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.64, 0.7)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.environment = env
	_viewport.add_child(_camera)
	_camera.current = true
