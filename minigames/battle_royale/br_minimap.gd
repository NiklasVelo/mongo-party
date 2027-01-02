extends Control
## Minikarte: Insel, aktuelle Zone (rot), nächster Kreis (weiß), Flugroute, eigene Figur und Mitspieler.
## Groß (big) stehen dazu die Namen der Orte darauf (br_places.gd). Auf der kleinen nicht: Mit lesbarer Schrift
## deckten die Namen auf 200 Pixeln fast alles zu.

const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const Draw := preload("res://minigames/shared/hud_kit.gd").Draw
const SIZE := 200.0
const BIG_SIZE := 440.0

## Ausschnitt der Welt (x/z), den die Karte zeigt, und die Orte darauf
var area := BrPlaces.AREA
var places: Array[Dictionary] = BrPlaces.PLACES
var texture: Texture2D
## [Mitte, Radius]; leer = (noch) keiner
var zone: Array = []
var next: Array = []
## Flugroute [von, nach] oder leer
var route: Array = []
## So weit ist das Flugzeug auf der Route (0..1)
var route_part := 0.0
## Lootdrops (x/z)
var drops: Array = []
var own_pos := Vector3.ZERO
var own_yaw := 0.0
var show_own := false
## Mitspieler: [[x/z, Farbe, liegt am Boden?], ...]
var mates: Array = []
## U-Bahn: Linie, Haltestellen und Züge (x/z). Dünn und durchscheinend: Die Karte darunter soll lesbar bleiben.
var metro_line := PackedVector2Array()
var metro_stops := PackedVector2Array()
var trains := PackedVector2Array()
var big := false:
	set(value):
		big = value
		custom_minimum_size = Vector2(edge(), edge())
		size = custom_minimum_size
		_next_plates = 0
		queue_redraw()

var _shifts: Array[Vector2] = [] # wohin die Ortsnamen gerade gerückt sind
var _plates: Array[Dictionary] = []
var _next_plates := 0 # Zeitpunkt (ms), ab dem die Schilder neu gerechnet werden


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	big = big
	clip_contents = true


func _process(_delta: float) -> void:
	queue_redraw()


## Kantenlänge der Karte, wie sie gerade zu sehen ist.
func edge() -> float:
	return BIG_SIZE if big else SIZE


func _to_map(p: Vector2) -> Vector2:
	return (p - area.position) / area.size * edge()


## Schilder der Orte: [{ "text", "rect" }], leer auf der kleinen Karte. Sie weichen Figuren, Kisten und Linien aus.
func place_plates(font_size: int) -> Array[Dictionary]:
	var plates: Array[Dictionary] = []
	if not big:
		return plates
	var font := get_theme_default_font()
	var sizes: Array[Vector2] = []
	var texts: Array[String] = []
	for place in places:
		texts.append(Loc.t(place["name"]))
		sizes.append(BrPlaces.plate_size(font, texts[-1], font_size))
	var marks: Array[Rect2] = []
	for drop: Vector2 in drops:
		marks.append(Rect2(_to_map(drop), Vector2.ZERO).grow(7.0))
	for mate: Array in mates:
		marks.append(Rect2(_to_map(mate[0]), Vector2.ZERO).grow(7.0))
	var own := Rect2()
	if show_own:
		own = Rect2(_to_map(Vector2(own_pos.x, own_pos.z)), Vector2.ZERO).grow(9.0)
	var circles: Array = []
	for circle: Array in [zone, next]:
		if circle.size() == 2:
			circles.append([_to_map(circle[0]), circle[1] * edge() / area.size.x])
	var line: Array = [_to_map(route[0]), _to_map(route[1])] if route.size() == 2 else []
	_shifts = BrPlaces.arrange(sizes, edge(), own, marks, circles, line, _shifts, places, area)
	for i in texts.size():
		plates.append({ "text": texts[i], "rect": BrPlaces.plate_rect(places[i], _shifts[i], sizes[i], edge(), area) })
	return plates


## Dunkles Schild hinter der Schrift: So ist sie auf Schnee wie auf Wald zu lesen.
func _draw_places() -> void:
	var font := get_theme_default_font()
	var font_size := BrPlaces.font_size(get_viewport().get_final_transform().get_scale().x, area.size.x > BrPlaces.AREA.size.x)
	if Time.get_ticks_msec() >= _next_plates: # jedes Bild wäre unnötig
		_next_plates = Time.get_ticks_msec() + 150
		_plates = place_plates(font_size)
	for plate in _plates:
		var rect: Rect2 = plate["rect"]
		draw_style_box(Draw.flat(Color(0.07, 0.05, 0.12, 0.78), 6, Color(1.0, 0.85, 0.45, 0.45), 1), rect)
		var at := rect.position + Vector2(0, BrPlaces.PAD.y + BrPlaces.LINE * font_size * 0.82)
		for text in BrPlaces.lines(plate["text"]):
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, 4, Color.BLACK)
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color(1.0, 0.95, 0.75))
			at.y += BrPlaces.LINE * font_size


func _draw() -> void:
	if texture:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	_draw_metro()
	var k := edge() / area.size.x
	if zone.size() == 2:
		_shade_outside(_to_map(zone[0]), maxf(1.0, zone[1] * k))
	if route.size() == 2:
		var from := _to_map(route[0])
		var to := _to_map(route[1])
		draw_dashed_line(from, to, Color(0, 0, 0, 0.5), 4.0, 7.0)
		draw_dashed_line(from, to, Color(1, 1, 1, 0.9), 2.0, 7.0)
		_draw_plane(from.lerp(to, clampf(route_part, 0.0, 1.0)), (to - from).normalized())
	if zone.size() == 2:
		draw_arc(_to_map(zone[0]), maxf(1.0, zone[1] * k), 0.0, TAU, 72, Color(0.25, 0.02, 0.0, 0.6), 5.0)
		draw_arc(_to_map(zone[0]), maxf(1.0, zone[1] * k), 0.0, TAU, 72, Color(1.0, 0.36, 0.2), 2.5)
	if next.size() == 2:
		draw_arc(_to_map(next[0]), maxf(2.0, next[1] * k), 0.0, TAU, 72, Color(0, 0, 0, 0.5), 4.0)
		draw_arc(_to_map(next[0]), maxf(2.0, next[1] * k), 0.0, TAU, 72, Color.WHITE, 2.0)
	_draw_places() # über den Linien, unter allen Zeichen
	_draw_trains()
	for drop: Vector2 in drops:
		var at := _to_map(drop)
		var beat := 1.0 + 0.18 * sin(Time.get_ticks_msec() / 180.0)
		draw_rect(Rect2(at - Vector2(7, 7) * beat, Vector2(14, 14) * beat), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), Color(1.0, 0.8, 0.2))
		draw_line(at - Vector2(0, 5), at + Vector2(0, 5), Color(0.5, 0.3, 0.05), 2.0)
	for mate: Array in mates:
		var at := _to_map(mate[0])
		draw_circle(at, 6.5, Color.BLACK)
		draw_circle(at, 5.0, Color.WHITE)
		draw_circle(at, 3.8, mate[1])
		if mate[2]: # rotes Kreuz
			for d: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
				draw_line(at - d, at + d, Color(1.0, 0.2, 0.15), 2.5)
	if show_own:
		var at := _to_map(Vector2(own_pos.x, own_pos.z))
		var ahead := Vector2(-sin(own_yaw), -cos(own_yaw))
		var side := Vector2(-ahead.y, ahead.x)
		draw_colored_polygon(PackedVector2Array([at + ahead * 11.5, at + side * 8.0 - ahead * 7.5, at - ahead * 3.5, at - side * 8.0 - ahead * 7.5]), Color.BLACK)
		draw_colored_polygon(PackedVector2Array([at + ahead * 8.0, at + side * 5.2 - ahead * 5.0, at - ahead * 2.0, at - side * 5.2 - ahead * 5.0]), Color(1.0, 0.9, 0.2))
	draw_style_box(Draw.flat(Color.TRANSPARENT, 4, Color(0.09, 0.05, 0.16, 0.95), 4), Rect2(Vector2.ZERO, size))
	draw_style_box(Draw.flat(Color.TRANSPARENT, 4, Color(1.0, 0.85, 0.45, 0.8), 1), Rect2(Vector2.ONE * 3.0, size - Vector2.ONE * 6.0))


func _draw_metro() -> void:
	if metro_line.size() < 2:
		return
	var points := PackedVector2Array()
	for p in metro_line:
		points.append(_to_map(p))
	var k := 1.35 if big else 1.0
	draw_polyline(points, Color(0.02, 0.05, 0.15, 0.35), 3.0 * k, true)
	draw_polyline(points, Color(0.55, 0.8, 1.0, 0.7), 1.2 * k, true)
	for p in metro_stops:
		draw_circle(_to_map(p), 3.4 * k, Color(0.05, 0.12, 0.35, 0.85))
		draw_circle(_to_map(p), 2.0 * k, Color(1, 1, 1, 0.9))


func _draw_trains() -> void:
	var k := 1.35 if big else 1.0
	for p in trains:
		var at := _to_map(p)
		draw_rect(Rect2(at - Vector2.ONE * 3.2 * k, Vector2.ONE * 6.4 * k), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(at - Vector2.ONE * 2.1 * k, Vector2.ONE * 4.2 * k), Color(1.0, 0.82, 0.25))


## Alles außerhalb der Zone rötlich abdunkeln.
func _shade_outside(center: Vector2, radius: float) -> void:
	const PARTS := 48
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var far := edge() * 1.6 + radius
	for i in PARTS + 1:
		var way := Vector2.from_angle(TAU * i / PARTS)
		points.append(center + way * radius)
		points.append(center + way * far)
		colors.append(Color(0.5, 0.06, 0.03, 0.38))
		colors.append(Color(0.38, 0.03, 0.02, 0.5))
		if i < PARTS:
			indices.append_array([i * 2, i * 2 + 1, i * 2 + 3, i * 2, i * 2 + 3, i * 2 + 2])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


func _draw_plane(at: Vector2, ahead: Vector2) -> void:
	var side := ahead.orthogonal()
	for pass_: Array in [[Color.BLACK, 1.35], [Color(1.0, 0.75, 0.35), 1.0]]:
		var g: float = pass_[1]
		draw_line(at - ahead * 8.0 * g, at + ahead * 9.0 * g, pass_[0], 4.0 * g)
		draw_line(at - side * 10.0 * g + ahead * 1.5, at + side * 10.0 * g + ahead * 1.5, pass_[0], 3.6 * g)
		draw_line(at - side * 4.0 * g - ahead * 7.0, at + side * 4.0 * g - ahead * 7.0, pass_[0], 2.6 * g)
