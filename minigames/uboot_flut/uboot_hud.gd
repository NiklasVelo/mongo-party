extends RefCounted
## Anzeigen von U-Boot-Flut: Schnitt durch das Boot mit den vier Räumen in ihren Farben. Jeder Lebende ist ein Punkt in
## Spielerfarbe in dem Raum, in dem er steht, der eigene größer mit weißem Rand. Geflutete Räume laufen blau voll.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")


class Boat extends HudKit.Widget:
	const ROOM := Vector2(170, 58)
	const GAP := 16.0

	var _state := {} # rooms: Array je Raum [[Farbe, eigene]], own: Raum, water: Array[float]
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(4 * ROOM.x + 3 * GAP + 70, 84)

	func set_state(state: Dictionary) -> void:
		if state == _state:
			return
		_state = state
		touch()

	func _tick(delta: float) -> bool:
		_time += delta
		return not _state.is_empty() and (_state["water"] as Array).any(func(w: float) -> bool: return w > 0.0)

	func _draw() -> void:
		if _state.is_empty():
			return
		# Rumpf mit Turm, Heckflosse und runden Enden
		var hull := HudKit.Draw.panel(Deko.BRASS, HudKit.PANEL_FILL, 3, 34)
		draw_style_box(HudKit.Draw.flat(HudKit.PANEL_FILL, 6, Deko.BRASS, 3), Rect2(size.x / 2.0 + 40, 0, 64, 20))
		draw_style_box(hull, Rect2(0, 12, size.x, 72))
		for i in 4:
			var rect := Rect2(35 + i * (ROOM.x + GAP), 19, ROOM.x, ROOM.y)
			var tint: Color = Deko.COLORS[i]
			var own: bool = _state["own"] == i
			draw_style_box(HudKit.Draw.flat(Color(tint.darkened(0.55), 0.85), 8, Color.WHITE if own else tint, 3 if own else 2), rect)
			var water: float = _state["water"][i]
			if water > 0.08:
				var level := rect.end.y - 3.0 - (rect.size.y - 6.0) * water
				var points := PackedVector2Array([Vector2(rect.end.x - 3, rect.end.y - 3), Vector2(rect.position.x + 3, rect.end.y - 3)])
				for k in 13:
					points.append(Vector2(rect.position.x + 3 + (rect.size.x - 6) * k / 12.0, maxf(rect.position.y + 3, level + sin(_time * 6.0 + k) * 2.0)))
				draw_colored_polygon(points, Color(0.15, 0.6, 0.95, 0.85))
			HudKit.Draw.title(self, rect.position + Vector2(4, 19), Rules.ROOMS[i], 14, Color.WHITE if own else tint.lightened(0.3), rect.size.x - 8, HORIZONTAL_ALIGNMENT_CENTER)
			var heads: Array = _state["rooms"][i]
			var step := minf(20.0, (rect.size.x - 20.0) / maxi(1, heads.size()))
			for k in heads.size():
				var at := Vector2(rect.get_center().x + (k - (heads.size() - 1) / 2.0) * step, rect.position.y + 39)
				var big: bool = heads[k][1]
				draw_circle(at, 10.0 if big else 7.5, Color.WHITE if big else PartyTheme.INK)
				draw_circle(at, 7.5 if big else 5.8, heads[k][0])
