extends Control
## Minikarte: Insel, aktuelle Zone (rot), nächster Kreis (weiß), Flugroute, eigene Figur und Mitspieler.

const SIZE := 200.0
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	clip_contents = true


func _process(_delta: float) -> void:
	queue_redraw()


func _to_map(p: Vector2) -> Vector2:
	return (p / MAP_SIZE + Vector2(0.5, 0.5)) * SIZE


func _draw() -> void:
	if texture:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false)
	var k := SIZE / MAP_SIZE
	if route.size() == 2:
		draw_dashed_line(_to_map(route[0]), _to_map(route[1]), Color(1, 1, 1, 0.8), 2.0, 6.0)
	if zone.size() == 2:
		draw_arc(_to_map(zone[0]), maxf(1.0, zone[1] * k), 0.0, TAU, 64, Color(1.0, 0.3, 0.2), 2.5)
	if next.size() == 2:
		draw_arc(_to_map(next[0]), maxf(2.0, next[1] * k), 0.0, TAU, 64, Color.WHITE, 2.0)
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
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0, 0, 0, 0.7), false, 3.0)
