extends Control
## Minikarte: Insel, aktuelle Zone (rot), nächster Kreis (weiß), Flugroute, eigene Figur und Mitspieler.
## Groß (big) stehen dazu die Namen der Orte darauf (br_places.gd). Auf der kleinen nicht: Mit lesbarer Schrift
## deckten sechs Namen auf 200 Pixeln fast alles zu.

const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const SIZE := 200.0
const BIG_SIZE := 440.0
const MAP_SIZE := 256.0

var texture: Texture2D
## [Mitte, Radius]; next leer = keiner
var zone: Array = []
var next: Array = []
## Flugroute [von, nach] oder leer
var route: Array = []
## Lootdrops (x/z)
var drops: Array = []
var own_pos := Vector3.ZERO
var own_yaw := 0.0
var show_own := false
## Mitspieler: [[x/z, Farbe, liegt am Boden?], ...]
var mates: Array = []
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
	return (p / MAP_SIZE + Vector2(0.5, 0.5)) * edge()


## Schilder der Orte: [{ "text", "rect" }], leer auf der kleinen Karte. Sie weichen Figuren, Kisten und Linien aus.
func place_plates(font_size: int) -> Array[Dictionary]:
	var plates: Array[Dictionary] = []
	if not big:
		return plates
	var font := get_theme_default_font()
	var sizes: Array[Vector2] = []
	var texts: Array[String] = []
	for place in BrPlaces.PLACES:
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
			circles.append([_to_map(circle[0]), circle[1] * edge() / MAP_SIZE])
	var line: Array = [_to_map(route[0]), _to_map(route[1])] if route.size() == 2 else []
	_shifts = BrPlaces.arrange(sizes, edge(), own, marks, circles, line, _shifts)
	for i in texts.size():
		plates.append({ "text": texts[i], "rect": BrPlaces.plate_rect(i, _shifts[i], sizes[i], edge()) })
	return plates


## Dunkles Schild hinter der Schrift: So ist sie auf Schnee wie auf Wald zu lesen.
func _draw_places() -> void:
	var font := get_theme_default_font()
	var font_size := BrPlaces.font_size(get_viewport().get_final_transform().get_scale().x)
	if Time.get_ticks_msec() >= _next_plates: # jedes Bild wäre unnötig
		_next_plates = Time.get_ticks_msec() + 150
		_plates = place_plates(font_size)
	for plate in _plates:
		var rect: Rect2 = plate["rect"]
		draw_rect(rect, Color(0.04, 0.05, 0.09, 0.72))
		var at := rect.position + Vector2(0, BrPlaces.PAD.y + BrPlaces.LINE * font_size * 0.82)
		for text in BrPlaces.lines(plate["text"]):
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, 4, Color.BLACK)
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, Color(1.0, 0.95, 0.75))
			at.y += BrPlaces.LINE * font_size


func _draw() -> void:
	if texture:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	var k := edge() / MAP_SIZE
	if route.size() == 2:
		draw_dashed_line(_to_map(route[0]), _to_map(route[1]), Color(1, 1, 1, 0.8), 2.0, 6.0)
	if zone.size() == 2:
		draw_arc(_to_map(zone[0]), maxf(1.0, zone[1] * k), 0.0, TAU, 64, Color(1.0, 0.3, 0.2), 2.5)
	if next.size() == 2:
		draw_arc(_to_map(next[0]), maxf(2.0, next[1] * k), 0.0, TAU, 64, Color.WHITE, 2.0)
	_draw_places() # über den Linien, unter allen Zeichen
	for drop: Vector2 in drops:
		var box := Rect2(_to_map(drop) - Vector2(5, 5), Vector2(10, 10))
		draw_rect(box, Color(1.0, 0.8, 0.2))
		draw_rect(box, Color.BLACK, false, 1.5)
	for mate: Array in mates:
		var at := _to_map(mate[0])
		draw_circle(at, 5.5, Color.BLACK)
		draw_circle(at, 4.0, mate[1])
		if mate[2]: # rotes Kreuz
			for d: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
				draw_line(at - d, at + d, Color(1.0, 0.2, 0.15), 2.5)
	if show_own:
		var at := _to_map(Vector2(own_pos.x, own_pos.z))
		var ahead := Vector2(-sin(own_yaw), -cos(own_yaw))
		var side := Vector2(-ahead.y, ahead.x)
		draw_colored_polygon(PackedVector2Array([at + ahead * 8.0, at + side * 5.0 - ahead * 5.0, at - side * 5.0 - ahead * 5.0]),
				Color(1.0, 0.9, 0.2))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7), false, 3.0)
