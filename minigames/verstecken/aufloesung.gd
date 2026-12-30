extends Node3D
## Auflösung nach einem Durchgang Verstecken: Die Kamera fliegt über die Karte, und an jedem Versteck steht, wer dort als was
## steckte und wann er gefunden wurde. Nur Bild; was zu sehen ist, sagt der Server allen gleich (verstecken.gd, _show_reveal).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const FLIGHT := 1.1
const FOV := 42.0
const TILT := deg_to_rad(66.0)
## Schild: Höhe und größte Breite, sonst so breit wie der Text
const TAG_HEIGHT := 44.0
const TAG_WIDTH := 250.0
## Rand oben (Uhr und Köpfe), unten (Überschrift) und links
const TOP := 132.0
const BOTTOM := 84.0
const LEFT := 20.0

var _camera: Camera3D
var _tags: Tags
var _from := Transform3D.IDENTITY
var _from_fov := 70.0
var _to := Transform3D.IDENTITY
var _time := 0.0


func _init() -> void:
	name = "Aufloesung"
	set_process(false)


## from: bisherige Kamera, half: halbe Kante der Karte, right: so breit ist die Tafel rechts samt Rand.
## tags: [{ "name", "what", "note", "pos", "color", "own", "found" }]
func start(from: Camera3D, half: float, env: Environment, right: float, headline: String, tags: Array) -> void:
	stop()
	_camera = Camera3D.new()
	_camera.far = 500.0
	_camera.fov = FOV
	if env:
		_camera.environment = env.duplicate() # von so weit oben sähe man sonst nur Nebel
		_camera.environment.fog_density *= 0.12
	add_child(_camera)
	var screen := get_viewport().get_visible_rect().size
	var area := Rect2(LEFT, TOP, screen.x - LEFT - right, screen.y - TOP - BOTTOM)
	_fit(half, area)
	_to = _camera.global_transform
	_from = from.global_transform.orthonormalized()
	_from_fov = from.fov
	_tags = Tags.new()
	_tags.headline = headline
	_tags.headline_at = Vector2(area.get_center().x, area.end.y + 44.0)
	_tags.entries = tags
	var spots := PackedVector2Array()
	var sizes := PackedVector2Array()
	for tag: Dictionary in tags:
		spots.append(_camera.unproject_position(tag["pos"]))
		sizes.append(tag_size(tag["name"], Tags.detail(tag)))
	_tags.spots = spots
	_tags.rects = place_tags(spots, sizes, area)
	var layer := CanvasLayer.new()
	layer.name = "Schilder"
	layer.layer = 1
	add_child(layer)
	layer.add_child(_tags)
	_camera.make_current()
	_time = 0.0
	set_process(true)
	_process(0.0)


func stop() -> void:
	set_process(false)
	for child in get_children():
		child.free()
	_camera = null
	_tags = null


func _process(delta: float) -> void:
	_time += delta
	var t := smoothstep(0.0, 1.0, minf(_time / FLIGHT, 1.0))
	_camera.global_transform = _from.interpolate_with(_to, t)
	_camera.fov = lerpf(_from_fov, FOV, t)
	_tags.age = _time - FLIGHT
	_tags.queue_redraw()


## Kamera schräg von oben so stellen, dass die ganze Karte in area passt.
func _fit(half: float, area: Rect2) -> void:
	var back := Vector3(0, sin(TILT), cos(TILT))
	var distance := half * 3.0
	var aim := Vector3.ZERO
	for i in 14:
		_camera.look_at_from_position(aim + back * distance, aim)
		var box := Rect2(_camera.unproject_position(Vector3(-half, 0, -half)), Vector2.ZERO)
		for corner: Vector3 in [Vector3(half, 0, -half), Vector3(-half, 0, half), Vector3(half, 0, half)]:
			box = box.expand(_camera.unproject_position(corner))
		var meters := half * 2.0 / maxf(1.0, box.size.x) # je Bildpunkt
		var off := box.get_center() - area.get_center()
		aim += Vector3(off.x, 0, off.y / sin(TILT)) * meters
		distance *= maxf(box.size.x / area.size.x, box.size.y / area.size.y)


static func tag_size(title: String, detail: String) -> Vector2:
	var wide := maxf(PartyTheme.TitleFont.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 6.0,
			ThemeDB.fallback_font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 2.0)
	return Vector2(clampf(ceilf(wide) + 46.0, 110.0, TAG_WIDTH), TAG_HEIGHT)


## Je Punkt ein Schild daneben: innerhalb von area, keins über einem anderen oder über einem der Punkte, möglichst nah. Wer zuerst
## einen Platz bekommt, macht viel aus, deshalb mehrere Reihenfolgen (fester Zufall, also überall dasselbe Bild).
static func place_tags(spots: PackedVector2Array, sizes: PackedVector2Array, area: Rect2) -> Array[Rect2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var order: Array = range(spots.size())
	var best: Array[Rect2] = []
	var best_cost := INF
	for attempt in 14:
		var rects: Array[Rect2] = []
		rects.resize(spots.size())
		var placed: Array[Rect2] = []
		var cost := 0.0
		for i: int in order:
			var found := _place(i, spots, sizes[i], placed, area)
			rects[i] = found[0]
			placed.append(found[0])
			cost += pow(found[1], 1.5) # lieber alle ein Stück als einer weit weg
		if cost < best_cost:
			best_cost = cost
			best = rects
		if best_cost <= spots.size() * 100.0: # alle direkt daneben
			break
		for i in range(order.size() - 1, 0, -1):
			var k := rng.randi_range(0, i)
			var other: int = order[i]
			order[i] = order[k]
			order[k] = other
	return best


## Bester Platz für Schild i neben denen, die schon liegen: [Rect2, Kosten].
static func _place(i: int, spots: PackedVector2Array, size: Vector2, placed: Array[Rect2], area: Rect2) -> Array:
	var spot := spots[i]
	var best := Rect2(spot.clamp(area.position, area.end - size), size)
	var best_cost := INF
	for reach: float in [20.0, 44.0, 76.0, 116.0, 164.0, 220.0, 290.0, 370.0, 460.0, 560.0]:
		for k in 16:
			var way := Vector2.from_angle(TAU * k / 16.0 - PI / 2.0)
			var middle := spot + way * reach + Vector2(signf(way.x) * minf(absf(way.x) * 1.5, 1.0) * size.x, way.y * size.y) / 2.0
			var rect := Rect2(middle - size / 2.0, size)
			var cost := reach
			if not area.encloses(rect):
				cost += 10000.0
			for other in placed:
				cost += 5000.0 if other.grow(4.0).intersects(rect) else 0.0
			for point in spots:
				cost += 400.0 if rect.grow(8.0).has_point(point) else 0.0
			if cost < best_cost:
				best_cost = cost
				best = rect
		if best_cost < 400.0:
			break
	return [best, best_cost]


class Tags extends Control:
	const Draw := HudKit.Draw
	var entries: Array = []
	var spots := PackedVector2Array()
	var rects: Array[Rect2] = []
	var headline := ""
	var headline_at := Vector2.ZERO
	var age := -1.0

	static func detail(entry: Dictionary) -> String:
		return "%s · %s" % [entry["what"], entry["note"]]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		Draw.title(self, headline_at - Vector2(400, 0), headline, 30, PartyTheme.GOLD, 800, HORIZONTAL_ALIGNMENT_CENTER)
		if age <= 0.0:
			return
		for i in entries.size(): # erst alle Linien, dann die Schilder
			if age > i * 0.12:
				var rect := rects[i]
				var color: Color = entries[i]["color"]
				var end := spots[i].clamp(rect.position + Vector2(6, 6), rect.end - Vector2(6, 6))
				draw_line(spots[i], end, PartyTheme.INK, 5.0)
				draw_line(spots[i], end, color.lightened(0.3), 2.5)
		for i in entries.size():
			if age > i * 0.12:
				_draw_tag(entries[i], spots[i], rects[i], minf(1.0, (age - i * 0.12) / 0.2))

	func _draw_tag(entry: Dictionary, spot: Vector2, rect: Rect2, fade: float) -> void:
		var color: Color = entry["color"]
		var mark := HudKit.RED if entry["found"] else HudKit.GREEN
		draw_circle(spot, 9.0, PartyTheme.INK)
		draw_circle(spot, 7.0, color)
		draw_style_box(Draw.panel(Color(Color.WHITE if entry["own"] else color, 0.95 * fade), Color(HudKit.PANEL_FILL, 0.94 * fade), 2, 8), rect)
		Draw.symbol(self, &"cross" if entry["found"] else &"check", rect.position + Vector2(17, 22), 9.0, Color(mark, fade))
		Draw.title(self, rect.position + Vector2(34, 18), entry["name"], 15, Color(color.lightened(0.35), fade), rect.size.x - 40)
		Draw.text(self, rect.position + Vector2(34, 36), detail(entry), 13, Color(1, 1, 1, fade), rect.size.x - 40)
