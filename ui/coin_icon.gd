extends Control
## Mongo-Münze, gezeichnet (die Schrift des Spiels kennt kein Münzzeichen).

var big := false

func _ready() -> void:
	custom_minimum_size = Vector2(56, 56) if big else Vector2(30, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var radius := minf(size.x, size.y) / 2.0 - 1.0
	var center := size / 2.0
	draw_circle(center, radius, Color(0.75, 0.5, 0.08))
	draw_circle(center, radius * 0.82, Color(1.0, 0.8, 0.2))
	var font := ThemeDB.fallback_font
	var font_size := int(radius * 1.1)
	var text_size := font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x / 2.0, text_size.y * 0.32), "M",
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.55, 0.33, 0.02))
