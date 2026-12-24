extends RefCounted
## Anzeigen von U-Boot-Flut: Schnitt durch das Boot mit den vier Räumen in ihren Farben. Jeder Lebende ist ein Punkt in
## Spielerfarbe in dem Raum, in dem er steht, der eigene größer mit weißem Rand. Geflutete Räume laufen blau voll.
## Vom Druck verrät es nichts, solange die Luken offen sind. Erst danach steht darunter je Raum, wie es dort aussah und wie
## hoch der Druck war. Dazu der Fortschritt am Ventil.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Deko := preload("res://minigames/uboot_flut/uboot_deko.gd")
const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
## Woran man die vier Stufen erkannt hätte, für die Auflösung.
const SIGNS: Array[String] = ["Trocken", "Es tropfte", "Es rann", "Es spritzte"] # loc
const PRESSURE: Array[Color] = [Color(0.4, 0.95, 0.5), Color(1.0, 0.85, 0.25), Color(1.0, 0.58, 0.16), Color(1.0, 0.33, 0.27)]


class Boat extends HudKit.Widget:
	const ROOM := Vector2(170, 58)
	const GAP := 16.0

	var _state := {} # rooms: Array je Raum [[Farbe, eigene]], own: Raum, water: Array[float], pressure: Druck je Raum oder leer (Luken noch offen)
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(4 * ROOM.x + 3 * GAP + 70, 110)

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
			HudKit.Draw.title(self, rect.position + Vector2(4, 19), Loc.t(Rules.ROOMS[i]), 14, Color.WHITE if own else tint.lightened(0.3), rect.size.x - 8, HORIZONTAL_ALIGNMENT_CENTER)
			var heads: Array = _state["rooms"][i]
			var step := minf(20.0, (rect.size.x - 20.0) / maxi(1, heads.size()))
			for k in heads.size():
				var at := Vector2(rect.get_center().x + (k - (heads.size() - 1) / 2.0) * step, rect.position.y + 39)
				var big: bool = heads[k][1]
				draw_circle(at, 10.0 if big else 7.5, Color.WHITE if big else PartyTheme.INK)
				draw_circle(at, 7.5 if big else 5.8, heads[k][0])
			if not (_state["pressure"] as Array).is_empty():
				_draw_pressure(Vector2(rect.position.x, 86), _state["pressure"][i])

	## Auflösung: drei Kästchen wie ein Druckbalken, daneben das Anzeichen dazu.
	func _draw_pressure(at: Vector2, pressure: int) -> void:
		var color := PRESSURE[pressure]
		draw_style_box(HudKit.Draw.flat(Color(PartyTheme.INK, 0.85), 8, Color(color, 0.8), 2), Rect2(at + Vector2(4, 1), Vector2(ROOM.x - 8, 23)))
		for k in Rules.MAX_PRESSURE:
			draw_style_box(HudKit.Draw.flat(color if k < pressure else Color(1, 1, 1, 0.14), 3), Rect2(at + Vector2(12 + k * 10, 7), Vector2(8, 11)))
		HudKit.Draw.title(self, at + Vector2(44, 18), Loc.t(SIGNS[pressure]), 14, color, ROOM.x - 56, HORIZONTAL_ALIGNMENT_CENTER)


## Fortschritt am Ventil, mitten im Bild.
class Turning extends HudKit.Widget:
	var _share := 0.0
	var _angle := 0.0

	func _init() -> void:
		super()
		size = Vector2(120, 120)
		hide()

	## 0 = weg
	func set_share(share: float) -> void:
		visible = share > 0.0
		_share = share
		touch()

	func _tick(delta: float) -> bool:
		_angle += delta * 5.0
		return true

	func _draw() -> void:
		var middle := size / 2.0
		draw_circle(middle, 50.0, Color(PartyTheme.INK, 0.75))
		draw_arc(middle, 44.0, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 9.0, true)
		draw_arc(middle, 44.0, -PI / 2.0, -PI / 2.0 + TAU * _share, 40, PartyTheme.GOLD, 9.0, true)
		draw_arc(middle, 25.0, 0.0, TAU, 28, HudKit.RED, 7.0, true)
		for k in 3:
			var way := Vector2.from_angle(_angle + PI * k / 3.0) * 24.0
			draw_line(middle - way, middle + way, HudKit.RED, 6.0, true)
