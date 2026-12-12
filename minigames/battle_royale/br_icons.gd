extends Node
## Vorschaubilder der Gegenstände für Slot-Leiste und Inventar. Sie entstehen aus den Modellen in
## br_models.gd; was neu in Rules.KINDS steht, bekommt also von selbst eines. Alle Bilder werden
## beim Laden der ersten Runde in einem Zug gezeichnet (ein Bild mit einem Feld je Gegenstand) und
## dann behalten. Ohne Grafik (headless) gibt es keine, dann steht der Name da.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")

const CELL := Vector2i(256, 160)
const COLUMNS := 6
## So viel vom Feld füllt das Modell höchstens.
const FILL := 0.9
## Blick auf Waffen (Mündung nach rechts oben) und auf alles andere.
const WEAPON_VIEW := Vector3(0.4, -1.95, 0.5)
const ITEM_VIEW := Vector3(0.45, 0.6, 0.0)

## [Art, Stufe] -> AtlasTexture
static var _icons: Dictionary = {}


## Bild eines Gegenstands oder null.
static func icon(item: Dictionary) -> Texture2D:
	return _icons.get([item.get("kind", ""), item.get("rarity", -1)])


## Einmal je Programmlauf alle Bilder zeichnen.
static func prepare(parent: Node) -> void:
	if _icons.is_empty() and DisplayServer.get_name() != "headless":
		parent.add_child(new())


## Alles, was ein Bild braucht: [[Art, Stufe], ...]
static func all_keys() -> Array:
	var keys: Array = []
	for kind: String in Rules.KINDS:
		var rarities: Array = [Rules.Rarity.GRAY] if kind == "knife" else [-1]
		for rarity in (range(Rules.RARITY_NAMES.size()) if Rules.WEAPONS.has(kind) else rarities):
			keys.append([kind, rarity])
	return keys


func _ready() -> void:
	var keys := all_keys()
	var rows := ceili(keys.size() / float(COLUMNS))
	var viewport := _make_stage(Vector2i(COLUMNS, rows) * CELL, rows)
	var wide := CELL.x / float(CELL.y) # ein Feld ist so breit und 1 hoch
	for i in keys.size():
		var model := _make_model(keys[i][0], keys[i][1], wide)
		model.position += Vector3((i % COLUMNS + 0.5 - COLUMNS / 2.0) * wide, rows / 2.0 - i / COLUMNS - 0.5, 0)
		viewport.add_child(model)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image and not image.is_empty():
		image.generate_mipmaps()
		var sheet := ImageTexture.create_from_image(image)
		for i in keys.size():
			var part := AtlasTexture.new()
			part.atlas = sheet
			part.region = Rect2(Vector2i(i % COLUMNS, i / COLUMNS) * CELL, CELL)
			_icons[keys[i]] = part
	queue_free()


func _make_stage(pixels: Vector2i, rows: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = pixels
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, -0.5, 0)
	sun.light_energy = 1.0
	viewport.add_child(sun)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 1.0)
	env.ambient_light_energy = 1.1 # sonst verschwinden die dunklen Waffen im dunklen Feld
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows
	camera.position.z = 10.0
	camera.environment = env
	camera.current = true
	viewport.add_child(camera)
	return viewport


## Modell, gedreht, auf ein Feld verkleinert oder vergrößert und um den Ursprung zentriert.
func _make_model(kind: String, rarity: int, wide: float) -> Node3D:
	var model := Models.make_item(kind, rarity)
	var view := WEAPON_VIEW if Rules.WEAPONS.has(kind) or kind == "knife" else ITEM_VIEW
	model.basis = Basis.from_euler(Vector3(view.x, 0, view.z), EULER_ORDER_XYZ) * Basis(Vector3.UP, view.y)
	var low := Vector3.INF
	var high := -Vector3.INF
	for part: MeshInstance3D in model.get_children():
		for point: Vector3 in part.mesh.get_faces():
			var at := model.basis * (part.transform * point)
			low = low.min(at)
			high = high.max(at)
		if part.material_override != Models.material(): # Leuchtstreifen: ohne Glow die reine Farbe
			var plain := StandardMaterial3D.new()
			plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			plain.albedo_color = Rules.RARITY_COLORS[rarity]
			part.material_override = plain
			part.scale = Vector3(1.05, 1.2, 1.0) # sonst flimmert er bündig mit dem Lauf
	var size := high - low
	var factor := FILL * minf(wide / size.x, 1.0 / size.y)
	model.basis = model.basis.scaled(Vector3.ONE * factor)
	model.position = -(low + high) / 2.0 * factor
	return model
