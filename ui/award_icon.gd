extends Control
## Medaille eines Spezialpreises: goldene Shader-Münze (wie ui/coin_icon.gd) mit gezeichnetem Symbol.

const GoldShader := preload("res://core/shaders/coin_gold.gdshader")
const DARK := Color(0.36, 0.16, 0.02)

var award := ""
var _time := randf() * 20.0
var _material := ShaderMaterial.new()
var _symbol := Control.new()


func setup(id: String, side: float) -> void:
	award = id
	size = Vector2.ONE * side
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = GoldShader
	var coin := ColorRect.new()
	coin.material = _material
	coin.size = size
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin)
	_symbol.size = size
	_symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_symbol.draw.connect(_draw_symbol)
	add_child(_symbol)


func _process(delta: float) -> void:
	_time += delta
	_material.set_shader_parameter(&"time", _time)


## Symbole in einem Feld von -1 bis 1, passend zur Münzfläche skaliert.
func _draw_symbol() -> void:
	var s := size.x * 0.27
	_symbol.draw_set_transform(size / 2.0, 0.0, Vector2.ONE * s)
	match award:
		"pechvogel": # Regenwolke
			for c: Vector3 in [Vector3(-0.5, -0.2, 0.42), Vector3(0.05, -0.42, 0.52), Vector3(0.55, -0.15, 0.38)]:
				_dot(Vector2(c.x, c.y), c.z)
			_symbol.draw_rect(Rect2(-0.6, -0.25, 1.2, 0.45), DARK)
			for x: float in [-0.5, 0.0, 0.5]:
				_line([Vector2(x + 0.08, 0.42), Vector2(x - 0.1, 0.9)])
		"finalheld": # Stern
			_star(1.05)
		"aufholjagd":
			_line([Vector2(-0.9, 0.7), Vector2(-0.3, 0.1), Vector2(0.1, 0.4), Vector2(0.85, -0.65)])
			_shape([Vector2(0.95, -0.85), Vector2(0.9, -0.15), Vector2(0.35, -0.7)])
		"sturzflug":
			_line([Vector2(-0.9, -0.7), Vector2(-0.3, -0.1), Vector2(0.1, -0.4), Vector2(0.85, 0.65)])
			_shape([Vector2(0.95, 0.85), Vector2(0.9, 0.15), Vector2(0.35, 0.7)])
		"rekord": # Stoppuhr
			_ring_at(Vector2(0, 0.12), 0.75)
			_line([Vector2(0, 0.12), Vector2(0.32, -0.25)])
			_symbol.draw_rect(Rect2(-0.18, -1.0, 0.36, 0.24), DARK)
		"achterbahn":
			var points: Array = []
			for i in 25:
				var x := -1.0 + i / 12.0
				points.append(Vector2(x, sin(x * PI * 1.5) * 0.6))
			_line(points)
		"rampensau": # Mikrofon
			_dot(Vector2(0.3, -0.5), 0.42)
			_line([Vector2(0.1, -0.2), Vector2(-0.7, 0.8)], 0.3)
		"zweiter", "knapp", "nullnummer":
			var text: String = { "zweiter": "2", "knapp": "±1", "nullnummer": "0" }[award]
			_symbol.draw_set_transform(size / 2.0)
			var font := preload("res://assets/fonts/title_font.tres")
			var font_size := int(s * 2.1)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			_symbol.draw_string(font, Vector2(-width / 2.0, font_size * 0.21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, DARK)
		"wunschkonzert": # Note
			_dot(Vector2(-0.35, 0.6), 0.32)
			_line([Vector2(-0.08, 0.6), Vector2(-0.08, -0.85), Vector2(0.6, -0.55)])
		"teamgeist": # zwei Figuren
			for x: float in [-0.45, 0.45]:
				_dot(Vector2(x, -0.45), 0.3)
				_shape([Vector2(x - 0.4, 0.75), Vector2(x - 0.28, 0.0), Vector2(x + 0.28, 0.0), Vector2(x + 0.4, 0.75)])
		"uhrwerk": # Zahnrad
			for i in 8:
				var dir := Vector2.from_angle(TAU * i / 8.0)
				_line([dir * 0.6, dir * 0.98], 0.26)
			_ring_at(Vector2.ZERO, 0.55)
		_: # Herz
			_dot(Vector2(-0.38, -0.25), 0.42)
			_dot(Vector2(0.38, -0.25), 0.42)
			_shape([Vector2(-0.76, -0.06), Vector2(0.76, -0.06), Vector2(0.0, 0.85)])


func _dot(at: Vector2, radius: float) -> void:
	_symbol.draw_circle(at, radius, DARK)


func _ring_at(at: Vector2, radius: float) -> void:
	_symbol.draw_arc(at, radius, 0.0, TAU, 40, DARK, 0.2, false)


func _line(points: Array, width := 0.2) -> void:
	_symbol.draw_polyline(PackedVector2Array(points), DARK, width, false)


func _shape(points: Array) -> void:
	_symbol.draw_colored_polygon(PackedVector2Array(points), DARK)


func _star(radius: float) -> void:
	var points: Array = []
	for i in 10:
		points.append(Vector2.from_angle(-PI / 2.0 + TAU * i / 10.0) * (radius if i % 2 == 0 else radius * 0.45))
	_shape(points)
