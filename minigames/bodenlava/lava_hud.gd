extends RefCounted
## Höhenmesser der Bodenlava: links am Rand die drei Stufen des Kraters, die steigende Lava und alle Spieler in ihrer
## Höhe. Der eigene Punkt trägt einen Pfeil und den Abstand zur Lava in Metern.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Crater := preload("res://minigames/bodenlava/krater.gd")


class Gauge extends HudKit.Widget:
	const BAR := Rect2(12, 14, 26, 372)

	var _top := 38.0
	var _lava := 0.0
	var _dots: Array = [] # [Höhe, Farbe, eigener]
	var _time := 0.0

	func _init(p_top: float) -> void:
		super()
		_top = p_top
		size = Vector2(118, 400)

	func set_state(lava: float, dots: Array) -> void:
		_lava = lava
		_dots = dots
		touch()

	func _y(height: float) -> float:
		return BAR.end.y - clampf(height / _top, 0.0, 1.0) * BAR.size.y

	func _tick(delta: float) -> bool:
		_time += delta
		return true # die Oberfläche der Lava wabert

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(), Rect2(0, 2, 50, 396))
		var marks := [0.0, Crater.CRYSTAL_Y, Crater.GARDEN_Y, _top]
		var tints := [Crater.BASALT, Crater.CAVE.lightened(0.1), Crater.GRASS.darkened(0.15)]
		for i in 3:
			var from := _y(marks[i])
			var to := _y(marks[i + 1])
			draw_rect(Rect2(BAR.position.x, to, BAR.size.x, from - to), tints[i])
			draw_line(Vector2(BAR.position.x, to), Vector2(BAR.end.x, to), Color(1, 1, 1, 0.35), 1.5)
		if _lava > 0.0:
			var level := _y(_lava)
			var points := PackedVector2Array([Vector2(BAR.end.x, BAR.end.y + 1), Vector2(BAR.position.x, BAR.end.y + 1)])
			for k in 8:
				points.append(Vector2(BAR.position.x + BAR.size.x * k / 7.0, minf(level + sin(_time * 5.0 + k * 1.3) * 1.6, BAR.end.y - 1.0)))
			draw_colored_polygon(points, Color(1.0, 0.42, 0.1))
			draw_rect(Rect2(BAR.position.x, level + 3, BAR.size.x, 3), Color(1.0, 0.8, 0.3))
		draw_rect(BAR, PartyTheme.INK, false, 2.0)
		var own := {}
		for dot: Array in _dots:
			if dot[2]:
				own = { "y": _y(dot[0]), "color": dot[1], "gap": maxf(0.0, float(dot[0]) - maxf(_lava, 0.0)) }
				continue
			var at := Vector2(BAR.get_center().x, _y(dot[0]))
			draw_circle(at, 7.0, PartyTheme.INK)
			draw_circle(at, 5.2, dot[1])
		if not own.is_empty():
			var at := Vector2(BAR.get_center().x, own["y"])
			draw_circle(at, 10.0, Color.WHITE)
			draw_circle(at, 7.5, own["color"])
			var tip := Vector2(52, own["y"])
			var close: bool = own["gap"] < 2.0
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(10, -7), tip + Vector2(10, 7)]), HudKit.RED if close else Color.WHITE)
			HudKit.Draw.title(self, tip + Vector2(14, 6), "%d m" % roundi(own["gap"]), 21, Color(1.0, 0.62, 0.5) if close else Color.WHITE)
