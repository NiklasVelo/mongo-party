extends Node
## Gesichter der Spieler als kleine Bilder (Abstimmung, ui/vote_card.gd): Kopf der Spielfigur in
## Spielerfarbe mit allem, was der Spieler auf dem Kopf und im Gesicht trägt. Jedes Gesicht wird einmal
## gezeichnet, eines pro Bild, und bleibt gespeichert, bis sich Farbe oder Ausrüstung ändern.

const CharacterScene := preload("res://core/character/character.tscn")
const PIXELS := 160
## Kopf ohne alles; Hüte und Bärte vergrößern den Ausschnitt bis MAX_VIEW (m).
const HEAD := AABB(Vector3(-0.26, -0.25, -0.3), Vector3(0.52, 0.5, 0.54))
const MAX_VIEW := 1.05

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
	var box := HEAD
	var worn := head.get_node_or_null("Cosmetics")
	if worn:
		var to_head := head.global_transform.affine_inverse()
		for mesh: MeshInstance3D in worn.find_children("*", "MeshInstance3D", true, false):
			box = box.merge(to_head * mesh.global_transform * mesh.mesh.get_aabb())
	_camera.size = minf(maxf(box.size.x, box.size.y) * 1.08, MAX_VIEW)
	# Passt ein hoher Hut nicht ganz hinein, wird er oben abgeschnitten, nie das Gesicht
	var middle := Vector3(0, minf(box.get_center().y, HEAD.position.y - 0.06 + _camera.size / 2.0), 0)
	var center := head.global_position + middle
	_camera.look_at_from_position(center + Vector3(-0.55, 0.2, -3.0), center)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	figure.queue_free()
	if image and not image.is_empty():
		image.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(image)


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
