extends Control
## Auftritt des Gewinners der Abstimmung (ui/vote_screen.gd), hinter seiner Karte: drehende Strahlen und zwei
## Druckwellen in der Farbe der Karte. Der Ursprung dieses Controls ist die Mitte.

const RAYS := 14
const LENGTH := 820.0

var tint := Color.WHITE

var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var grow := 1.0 - pow(1.0 - clampf(_time / 0.45, 0.0, 1.0), 3.0)
	for i in RAYS:
		var angle := TAU * i / RAYS + _time * 0.35
		var half := TAU / RAYS * 0.27
		var color := tint.lightened(0.25) if i % 2 == 0 else Color(1.0, 0.86, 0.35)
		var length := LENGTH * grow * (1.0 if i % 2 == 0 else 0.8)
		draw_polygon(
				PackedVector2Array([Vector2.ZERO, Vector2.from_angle(angle - half) * length, Vector2.from_angle(angle + half) * length]),
				PackedColorArray([Color(color, 0.5), Color(color, 0.0), Color(color, 0.0)]))
	for delay: float in [0.0, 0.14]:
		var t := clampf((_time - delay) / 0.6, 0.0, 1.0)
		if t > 0.0 and t < 1.0:
			draw_arc(Vector2.ZERO, 180.0 + 620.0 * (1.0 - pow(1.0 - t, 2.0)), 0.0, TAU, 96,
					Color(tint.lightened(0.5), (1.0 - t) * 0.8), lerpf(26.0, 4.0, t), true)
