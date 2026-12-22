extends Control
## Restzeit einer Phase als Ring mit Zahl, oben rechts (Abstimmung, Ergebnis, Zwischenstand, Warten).
## In den letzten Sekunden wird er rot und pulsiert.

const RADIUS := 34.0
const GOLD := PartyTheme.GOLD
const RED := Color(1.0, 0.25, 0.25)

## Volle Dauer (s), an der sich der Ring misst.
var total := 10.0
## Ab so vielen Sekunden Rest wird es rot; 0 = nie (Warten auf ein Rundenende).
var urgent := 3.0


func _ready() -> void:
	size = Vector2.ONE * RADIUS * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -RADIUS * 2.0 - 34.0
	offset_right = -34.0
	offset_top = 34.0
	offset_bottom = 34.0 + RADIUS * 2.0
	pivot_offset = Vector2.ONE * RADIUS


func _process(_delta: float) -> void:
	var left := GameManager.get_phase_time_left()
	var hot := urgent > 0.0 and left < urgent and left > 0.0
	scale = Vector2.ONE * (1.0 + (0.12 * pow(fposmod(left, 1.0), 3.0) if hot else 0.0))
	queue_redraw()


func _draw() -> void:
	var left := GameManager.get_phase_time_left()
	var share := clampf(left / maxf(total, 0.1), 0.0, 1.0)
	var color := GOLD.lerp(RED, clampf(1.0 - left / urgent, 0.0, 1.0)) if urgent > 0.0 else GOLD
	var middle := Vector2.ONE * RADIUS
	draw_circle(middle, RADIUS, Color(PartyTheme.INK, 0.8))
	draw_arc(middle, RADIUS - 5.0, 0.0, TAU, 48, Color(1, 1, 1, 0.14), 6.0, true)
	if share > 0.005:
		var end := -PI / 2.0 + TAU * share
		draw_arc(middle, RADIUS - 5.0, -PI / 2.0, end, 48, color, 6.0, true)
		draw_circle(middle + Vector2.from_angle(end) * (RADIUS - 5.0), 5.0, Color.WHITE)
	var text := str(ceili(left)) if left < 100.0 else "%d:%02d" % [int(left) / 60, int(left) % 60]
	var font_size := 28 if text.length() < 3 else 19
	var width := PartyTheme.TitleFont.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(PartyTheme.TitleFont, middle + Vector2(-width / 2.0, font_size * 0.21), text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, Color.WHITE)
