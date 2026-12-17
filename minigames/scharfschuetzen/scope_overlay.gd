extends Control
## Zielfernrohr-Ansicht: alles außerhalb eines Kreises schwarz, Fadenkreuz mit rotem Punkt.
## Mit post_reticle = true wie das vierfache Zielfernrohr des Kar98k (Sniper-Modi): weicher
## dunkler Rand und deutsches Absehen 1 (Stachel von unten, dessen Spitze der Haltepunkt ist,
## und zwei waagerechte Balken). offset verschiebt das Bild (Rückstoß, Repetieren im Anschlag).

var post_reticle := false

var offset := Vector2.ZERO:
	set(value):
		if value != offset:
			offset = value
			queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0 + offset
	var r := minf(size.x, size.y) * 0.46
	# Sehr dicker Ring = Schwärze außerhalb des Kreises
	draw_arc(c, r + 1500.0, 0.0, TAU, 128, Color.BLACK, 3000.0)
	if not post_reticle:
		_draw_cross(c, r)
		return
	# Weicher Rand (Okular-Schatten)
	var w := r * 0.025
	for i in 6:
		draw_arc(c, r - w * (i + 0.5), 0.0, TAU, 128, Color(0, 0, 0, 0.32 - i * 0.05), w)
	var ink := Color(0.02, 0.02, 0.02, 0.95)
	var post := maxf(3.0, r * 0.03)
	# Stachel von unten mit Spitze in der Mitte
	draw_rect(Rect2(c.x - post / 2.0, c.y + post * 2.2, post, r), ink)
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x - post / 2.0, c.y + post * 2.2), Vector2(c.x + post / 2.0, c.y + post * 2.2),
		Vector2(c.x + 0.6, c.y), Vector2(c.x - 0.6, c.y)]), ink)
	# Waagerechte Balken mit Lücke
	var gap := r * 0.3
	draw_rect(Rect2(c.x - r, c.y - post * 0.4, r - gap, post * 0.8), ink)
	draw_rect(Rect2(c.x + gap, c.y - post * 0.4, r - gap, post * 0.8), ink)
	# Feine Linie zwischen den Balken auf Höhe der Spitze (hilft beim Zielen auf Entfernung)
	draw_line(c + Vector2(-gap, 0), c + Vector2(gap, 0), Color(0, 0, 0, 0.45), 1.0)


func _draw_cross(c: Vector2, r: float) -> void:
	draw_arc(c, r, 0.0, TAU, 128, Color(0.05, 0.05, 0.05), 8.0)
	var line := Color(0, 0, 0, 0.85)
	draw_line(c + Vector2(-r, 0), c + Vector2(-10, 0), line, 2.0)
	draw_line(c + Vector2(10, 0), c + Vector2(r, 0), line, 2.0)
	draw_line(c + Vector2(0, -r), c + Vector2(0, -10), line, 2.0)
	draw_line(c + Vector2(0, 10), c + Vector2(0, r), line, 2.0)
	draw_circle(c, 2.5, Color(1, 0.15, 0.1))
