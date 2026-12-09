extends Control
## Zielfernrohr-Ansicht: alles außerhalb eines Kreises schwarz, Fadenkreuz mit rotem Punkt.

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.46
	# Sehr dicker Ring = Schwärze außerhalb des Kreises
	draw_arc(c, r + 1500.0, 0.0, TAU, 128, Color.BLACK, 3000.0)
	draw_arc(c, r, 0.0, TAU, 128, Color(0.05, 0.05, 0.05), 8.0)
	var line := Color(0, 0, 0, 0.85)
	draw_line(c + Vector2(-r, 0), c + Vector2(-10, 0), line, 2.0)
	draw_line(c + Vector2(10, 0), c + Vector2(r, 0), line, 2.0)
	draw_line(c + Vector2(0, -r), c + Vector2(0, -10), line, 2.0)
	draw_line(c + Vector2(0, 10), c + Vector2(0, r), line, 2.0)
	draw_circle(c, 2.5, Color(1, 0.15, 0.1))
