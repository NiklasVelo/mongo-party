extends Node
## Vorschaubilder der Kosmetiks für das Kosmetik-Fenster: je Stück ein Kopf, der es trägt, in
## Farbe und in Grau (gesperrt); bei Kleidung ein Rumpf, der sie trägt; bei Schuhen beide Füße; bei Autos das Auto ohne Fahrer, bei
## Flugzeugen das Flugzeug ohne Pilot; bei Emotes eine Figur mitten in der Bewegung (Emote.thumb).
## Jedes Bild wird nur einmal je Programmlauf gezeichnet,
## eines pro Frame, damit das Öffnen nicht hakt. Ohne Grafik (headless) gibt es keine Bilder.

const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")
const Unlockable := preload("res://core/unlockable.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const EmoteStill := preload("res://core/emotes/emote_still.gd")

const PIXELS := Vector2i(288, 168)
const HEAD := AABB(Vector3(-0.26, -0.25, -0.34), Vector3(0.52, 0.5, 0.58))
## Schuhe: beide Füße samt Beinstumpf (Boden = 0)
const FEET := AABB(Vector3(-0.42, 0.0, -0.4), Vector3(0.84, 0.36, 0.75))
const FEET_STUMP := 0.3
## Kleidung: Rumpf wie in character.tscn (Ursprung = Rumpfmitte)
const TORSO := AABB(Vector3(-0.31, -0.35, -0.2), Vector3(0.62, 0.7, 0.4))
## Arme für Kleidung mit Ärmeln: rechtes Schultergelenk ab Rumpfmitte, Arm-Mesh ab dem Gelenk, Größe
const SHOULDER := Vector3(0.41, 0.3, 0.0)
const ARM_MESH := Vector3(0.0, -0.27, 0.0)
const ARM_SIZE := Vector3(0.18, 0.6, 0.18)
const KART_BOX := AABB(Vector3(-1.0, 0.0, -1.7), Vector3(2.0, 1.45, 3.4))
const PLANE_BOX := AABB(Vector3(-4.4, -1.4, -3.0), Vector3(8.8, 3.3, 6.6))
## Vorsilbe der Standard-Modelle (Standard-Kart, Standard-Doppeldecker): kann keine Kennung sein
const STANDARD := "standard/"

## Kennung -> [farbig, grau]
static var _cache: Dictionary = {}

## [Cosmetic, Emote oder null, TextureRect, gesperrt, Platz]
var _queue: Array[Array] = []
## Vielfaches der Bildgröße (für die große Ansicht im Battle Pass)
var detail := 1
var _viewport: SubViewport
var _stage: Node3D
var _camera: Camera3D
var _head: Node3D
var _busy := false


## Trägt das Bild in target ein, sofort oder sobald es gezeichnet ist. cosmetic null = das
## Standard-Modell des Platzes slot (Standard-Kart oder Standard-Doppeldecker).
func fill(target: TextureRect, cosmetic: Unlockable, locked: bool, slot := Cosmetic.KART_SLOT) -> void:
	var key := _key(cosmetic, slot)
	if _cache.has(key):
		target.texture = _cache[key][1 if locked else 0]
	elif DisplayServer.get_name() != "headless":
		_queue.append([cosmetic, target, locked, slot])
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
		var cosmetic: Unlockable = job[0]
		var key := _key(cosmetic, job[3])
		if not _cache.has(key):
			await _render(cosmetic, job[3])
		# Die Karte kann während des Zeichnens verschwunden sein
		if _cache.has(key) and is_instance_valid(job[1]):
			job[1].texture = _cache[key][1 if job[2] else 0]
	_busy = false


func _key(cosmetic: Unlockable, slot: String) -> String:
	var key := cosmetic.id if cosmetic else STANDARD + slot
	return key if detail == 1 else "%dx/%s" % [detail, key]


func _render(cosmetic: Unlockable, slot: String) -> void:
	var model: Node3D
	if cosmetic and cosmetic.is_emote():
		_head.visible = false
		model = _pose_emote(cosmetic)
		await _snap(cosmetic, slot, model)
		return
	if cosmetic:
		slot = cosmetic.slot
	_head.visible = not slot in [Cosmetic.FEET_SLOT, Cosmetic.BODY_SLOT] + Cosmetic.VEHICLE_SLOTS
	if _head.visible:
		model = _pose_head(cosmetic)
	elif slot == Cosmetic.BODY_SLOT:
		model = _pose_body(cosmetic)
	elif slot == Cosmetic.FEET_SLOT:
		model = _pose_feet(cosmetic)
	elif slot == Cosmetic.PLANE_SLOT:
		model = _pose_plane(cosmetic)
	else:
		model = _pose_kart(cosmetic)
	await _snap(cosmetic, slot, model)


func _snap(cosmetic: Unlockable, slot: String, model: Node3D) -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	model.free()
	if image == null or image.is_empty():
		return
	var gray := image.duplicate() as Image
	gray.adjust_bcs(0.6, 0.9, 0.0)
	_cache[_key(cosmetic, slot)] = [ImageTexture.create_from_image(image), ImageTexture.create_from_image(gray)]


## Ganze Figur im Augenblick emote.thumb der Bewegung, schräg von vorn, mit ihren Requisiten und Effekten als
## festen Formen (EmoteStill). Die Kamera fasst alles, was zu sehen ist.
func _pose_emote(emote: Unlockable) -> Node3D:
	var figure: Character = CharacterScene.instantiate()
	_stage.add_child(figure)
	figure.set_name_visible(false)
	figure.set_color(Color(0.2, 0.45, 0.95))
	var time: float = emote.thumb * emote.duration
	figure.hold_emote_pose(emote, time)
	EmoteStill.add_to(figure, emote, time)
	figure.process_mode = Node.PROCESS_MODE_DISABLED
	var center := Vector3(0, 0.95, 0)
	_camera.look_at_from_position(center + Vector3(-1.4, 0.6, -3.6), center)
	var to_camera := _camera.global_transform.affine_inverse()
	# Die stehende Figur ist immer ganz im Bild, damit nicht jedes Emote anders groß ist
	var frame := to_camera * AABB(Vector3(-0.5, 0.0, -0.2), Vector3(1.0, 1.87, 0.4))
	for mesh: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and mesh.mesh:
			frame = frame.merge(to_camera * mesh.global_transform * mesh.mesh.get_aabb())
	for label: Label3D in figure.find_children("*", "Label3D", true, false):
		if label.is_visible_in_tree():
			frame = frame.merge(AABB(to_camera * label.global_position - Vector3.ONE * 0.2, Vector3.ONE * 0.4))
	_camera.size = maxf(frame.size.y, frame.size.x * PIXELS.y / PIXELS.x) * 1.06
	var middle := frame.get_center()
	_camera.global_position += _camera.global_basis * Vector3(middle.x, middle.y, 0.0)
	return figure


## Auto in der Farbe der Vorschaufigur, schräg von vorn.
func _pose_kart(cosmetic: Cosmetic) -> Node3D:
	var kart := Kart.new()
	kart.build(0, Color(0.2, 0.45, 0.95))
	kart.set_cosmetics({ Cosmetic.KART_SLOT: cosmetic.id } if cosmetic else {})
	kart.character.visible = false
	kart.process_mode = Node.PROCESS_MODE_DISABLED
	# Abgase laufen hier nicht: ungestartete Rauchteilchen wären schwarze Scheiben (kart.gd)
	for smoke: CPUParticles3D in kart.find_children("*", "CPUParticles3D", true, false):
		smoke.visible = false
	_stage.add_child(kart)
	_camera.size = 2.35
	var center := KART_BOX.get_center()
	_camera.look_at_from_position(center + Vector3(-3.2, 1.8, -4.2), center)
	return kart


## Flugzeug in der Farbe der Vorschaufigur, schräg von vorn.
func _pose_plane(cosmetic: Cosmetic) -> Node3D:
	var plane := Biplane.new()
	plane.process_mode = Node.PROCESS_MODE_DISABLED
	_stage.add_child(plane)
	plane.build(0, Color(0.2, 0.45, 0.95))
	plane.set_hitboxes(false)
	plane.set_cosmetics({ Cosmetic.PLANE_SLOT: cosmetic.id } if cosmetic else {})
	plane.character.visible = false
	_camera.size = maxf(PLANE_BOX.size.y, PLANE_BOX.size.x * PIXELS.y / PIXELS.x) * 0.95
	var center := PLANE_BOX.get_center()
	_camera.look_at_from_position(center + Vector3(-5.5, 3.2, -7.5), center)
	return plane


## Beide Schuhe an kurzen Beinstümpfen, schräg von vorn.
func _pose_feet(cosmetic: Cosmetic) -> Node3D:
	var model := Node3D.new()
	model.process_mode = Node.PROCESS_MODE_DISABLED
	var stump := BoxMesh.new()
	stump.size = Vector3(0.24, FEET_STUMP, 0.26)
	for side: int in [-1, 1]:
		var leg := MeshInstance3D.new()
		leg.mesh = stump
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.13, 0.29, 0.62)
		leg.material_override = mat
		leg.position = Vector3(side * 0.16, cosmetic.lift + FEET_STUMP / 2.0, 0.0)
		model.add_child(leg)
		var shoe := CosmeticMesh.make_node({ cosmetic.slot: cosmetic.id }, Color.WHITE, side < 0)
		shoe.position.x = side * 0.16
		model.add_child(shoe)
	_stage.add_child(model)
	var box := FEET
	_camera.size = maxf(box.size.y, box.size.x * PIXELS.y / PIXELS.x) * 1.1
	var center := box.get_center()
	_camera.look_at_from_position(center + Vector3(-1.2, 1.1, -3.0), center)
	return model


## Kleidung an einem Rumpf, schräg von vorn.
func _pose_body(cosmetic: Cosmetic) -> Node3D:
	var model := Node3D.new()
	model.process_mode = Node.PROCESS_MODE_DISABLED
	var torso := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = TORSO.size
	torso.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.45, 0.95)
	torso.material_override = mat
	model.add_child(torso)
	var clothes := CosmeticMesh.make_node({ cosmetic.slot: cosmetic.id })
	model.add_child(clothes)
	var frame := TORSO
	# Mit Ärmeln: Arme dazu (Schultergelenk wie in character.tscn), sonst sähe man die Ärmel nicht
	if not cosmetic.sleeves.is_empty():
		var arm_box := BoxMesh.new()
		arm_box.size = ARM_SIZE
		for side: int in [-1, 1]:
			var arm := MeshInstance3D.new()
			arm.mesh = arm_box
			arm.material_override = mat
			arm.position = SHOULDER * Vector3(side, 1, 1) + ARM_MESH
			var sleeve := CosmeticMesh.make_sleeve(cosmetic.id, side < 0)
			sleeve.position = -ARM_MESH
			arm.add_child(sleeve)
			model.add_child(arm)
			frame = frame.merge(AABB(arm.position - ARM_SIZE / 2.0, ARM_SIZE))
	_stage.add_child(model)
	for mesh: MeshInstance3D in clothes.find_children("*", "MeshInstance3D", true, false):
		var part := mesh.mesh.get_aabb()
		part.position += (mesh.get_parent() as Node3D).position
		frame = frame.merge(part)
	_camera.size = maxf(frame.size.y, frame.size.x * PIXELS.y / PIXELS.x) * 1.1
	var center := frame.get_center()
	_camera.look_at_from_position(center + Vector3(-0.9, 0.45, -3.0), center)
	return model


func _pose_head(cosmetic: Cosmetic) -> Node3D:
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
	return model


func _build_stage() -> void:
	if _viewport:
		return
	_viewport = SubViewport.new()
	_viewport.size = PIXELS * detail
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
	_head = Node3D.new()
	_stage.add_child(_head)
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
	_head.add_child(instance)
