extends Node
## Vorschaubilder der Kosmetiks für das Kosmetik-Fenster: je Stück ein Kopf, der es trägt, in
## Farbe und in Grau (gesperrt). Jedes Bild wird nur einmal je Programmlauf gezeichnet,
## eines pro Frame, damit das Öffnen nicht hakt. Ohne Grafik (headless) gibt es keine Bilder.

const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")

const PIXELS := Vector2i(288, 168)
const HEAD := AABB(Vector3(-0.26, -0.25, -0.34), Vector3(0.52, 0.5, 0.58))

## Kennung -> [farbig, grau]
static var _cache: Dictionary = {}

## [Cosmetic, TextureRect, gesperrt]
var _queue: Array[Array] = []
var _viewport: SubViewport
var _stage: Node3D
var _camera: Camera3D
var _busy := false


## Trägt das Bild in target ein, sofort oder sobald es gezeichnet ist.
func fill(target: TextureRect, cosmetic: Cosmetic, locked: bool) -> void:
	if _cache.has(cosmetic.id):
		target.texture = _cache[cosmetic.id][1 if locked else 0]
	elif DisplayServer.get_name() != "headless":
		_queue.append([cosmetic, target, locked])
		_work()


## Alte Aufträge verwerfen (die Liste wird neu gebaut).
func clear_queue() -> void:
	_queue.clear()


func _work() -> void:
	if _busy:
		return
	_busy = true
	_build_stage()
	while not _queue.is_empty():
		var job: Array = _queue.pop_front()
		if not is_instance_valid(job[1]):
			continue
		var cosmetic: Cosmetic = job[0]
		if not _cache.has(cosmetic.id):
			await _render(cosmetic)
		# Die Karte kann während des Zeichnens verschwunden sein
		if _cache.has(cosmetic.id) and is_instance_valid(job[1]):
			job[1].texture = _cache[cosmetic.id][1 if job[2] else 0]
	_busy = false


func _render(cosmetic: Cosmetic) -> void:
	var model := CosmeticMesh.make_node({ cosmetic.slot: cosmetic.id })
	model.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.add_child(model)
	var box := HEAD
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var holder := mesh.get_parent() as Node3D
		var part := mesh.mesh.get_aabb()
		part.position += holder.position
		box = box.merge(part)
	_camera.size = maxf(box.size.y, box.size.x * PIXELS.y / PIXELS.x) * 1.15
	var center := box.get_center()
	_camera.look_at_from_position(center + Vector3(-0.9, 0.45, -3.0), center)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	model.free()
	if image == null or image.is_empty():
		return
	var gray := image.duplicate() as Image
	gray.adjust_bcs(0.6, 0.9, 0.0)
	_cache[cosmetic.id] = [ImageTexture.create_from_image(image), ImageTexture.create_from_image(gray)]


func _build_stage() -> void:
	if _viewport:
		return
	_viewport = SubViewport.new()
	_viewport.size = PIXELS
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_stage = Node3D.new()
	_viewport.add_child(_stage)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI - 0.5, 0) # wie in der großen Vorschau
	sun.light_energy = 1.1
	_stage.add_child(sun)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.66)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.environment = env
	_camera.current = true
	_stage.add_child(_camera)
	var head := BoxMesh.new()
	head.size = Vector3(0.52, 0.5, 0.48)
	_add_mesh(head, Vector3.ZERO, Color(0.45, 0.62, 0.95))
	for x: float in [-0.12, 0.12]:
		_add_mesh(_ball(0.17), Vector3(x, 0.05, -0.22), Color.WHITE)
		_add_mesh(_ball(0.09), Vector3(x, 0.05, -0.28), Color(0.05, 0.05, 0.05))


func _ball(diameter: float) -> SphereMesh:
	var ball := SphereMesh.new()
	ball.radius = diameter / 2.0
	ball.height = diameter
	return ball


func _add_mesh(mesh: Mesh, pos: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	instance.material_override = mat
	instance.position = pos
	_stage.add_child(instance)
