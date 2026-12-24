extends RefCounted
## Anzeigen von „U-Boot im Dunkeln“ im Aussehen von HudKit: Rumpf als kleines Boot, dessen Hälften bei einem Treffer
## aufreißen, Meldungen über Treffer und die Zeichen für Sonar und Torpedo.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const SONAR := Color(0.45, 1.0, 0.75)
const TORPEDO := Color(1.0, 0.66, 0.3)


## Zeichen für HudKit.Ring: Sonar-Wellen aus einem Punkt.
static func sonar_symbol(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var base := at + Vector2(-radius * 0.75, radius * 0.75)
	node.draw_circle(base, radius * 0.24, color)
	for k in 3:
		node.draw_arc(base, radius * (0.62 + 0.5 * k), -PI / 2.0 + 0.12, -0.12, 14, color, radius * 0.2, true)


## Zeichen für HudKit.Ring: Torpedo schräg nach oben.
static func torpedo_symbol(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	node.draw_set_transform(at, -PI / 4.0, Vector2.ONE * radius)
	node.draw_rect(Rect2(-0.75, -0.25, 1.2, 0.5), color)
	node.draw_circle(Vector2(0.45, 0), 0.25, color)
	node.draw_colored_polygon(PackedVector2Array([Vector2(-0.55, 0), Vector2(-1.05, -0.55), Vector2(-1.05, 0.55)]), color)
	node.draw_set_transform(Vector2.ZERO)


class Hull extends HudKit.Widget:
	var _hp := 2
	var _total := 2
	var _color := Color.WHITE
	var _hit := 0.0
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(176, 90)

	func set_state(hp: int, total: int, color: Color) -> void:
		if hp == _hp and total == _total and color == _color:
			return
		if hp < _hp:
			_hit = 1.0
		_hp = hp
		_total = total
		_color = color
		touch()

	func _tick(delta: float) -> bool:
		_time += delta
		_hit = maxf(0.0, _hit - delta * 1.6)
		return _hit > 0.0 or _hp < _total

	func _draw() -> void:
		var shake := Vector2(sin(_time * 60.0) * 5.0 * _hit, 0)
		var low := _hp < _total
		var border := HudKit.PANEL_BORDER.lerp(Color(HudKit.RED, 0.95), (0.6 + 0.4 * sin(_time * 7.0)) if low else 0.0)
		draw_style_box(HudKit.Draw.panel(border), Rect2(shake, size))
		HudKit.Draw.title(self, shake + Vector2(14, 23), Loc.t("Rumpf"), 16, PartyTheme.GOLD, 90)
		HudKit.Draw.title(self, shake + Vector2(86, 23), "%d / %d" % [maxi(0, _hp), _total], 16, HudKit.RED if low else Color.WHITE, 76, HORIZONTAL_ALIGNMENT_RIGHT)
		var middle := shake + Vector2(size.x / 2.0, 60)
		draw_rect(Rect2(middle + Vector2(-13, -29), Vector2(26, 16)), _color.darkened(0.15)) # Turm
		draw_line(middle + Vector2(3, -28), middle + Vector2(3, -37), Color(0.7, 0.72, 0.78), 3.0)
		for part in 2: # vorn (rechts) und hinten
			var side := 1.0 if part == 0 else -1.0
			var whole := _hp > part
			var tone := _color if whole else Color(0.24, 0.2, 0.3)
			var points := PackedVector2Array([middle + Vector2(0, -15)])
			for k in 9:
				var a := -PI / 2.0 + PI * k / 8.0
				points.append(middle + Vector2(side * (42.0 + cos(a) * 20.0), sin(a) * 15.0))
			points.append(middle + Vector2(0, 15))
			draw_colored_polygon(points, tone)
			if whole:
				for x: float in [18.0, 40.0]:
					draw_circle(middle + Vector2(side * x, -1), 6.0, Color(0.85, 0.62, 0.28))
					draw_circle(middle + Vector2(side * x, -1), 4.0, Color(1.0, 0.9, 0.6))
			else: # Leck
				var crack := PackedVector2Array()
				for k in 6:
					crack.append(middle + Vector2(side * (16.0 + k * 7.0), -8.0 if k % 2 else 8.0))
				draw_polyline(crack, HudKit.RED, 3.0, true)
		draw_line(middle + Vector2(0, -15), middle + Vector2(0, 15), PartyTheme.INK, 3.0)
		draw_rect(Rect2(middle + Vector2(-70, -9), Vector2(5, 18)), Color(0.85, 0.62, 0.28)) # Schraube


## Letzte Treffer: „A trifft B“, „A versenkt B“, Namen in Spielerfarbe.
class Feed extends HudKit.Widget:
	const LINE := 30.0
	const KEEP := 5
	const TIME := 5.0
	var _lines: Array = [] # { "from", "to", "from_color", "to_color", "sunk", "left" }

	func _init() -> void:
		super()
		size = Vector2(360, LINE * KEEP)

	func add_line(from: String, from_color: Color, to: String, to_color: Color, sunk: bool) -> void:
		_lines.append({ "from": from, "to": to, "from_color": from_color, "to_color": to_color, "sunk": sunk, "left": TIME })
		if _lines.size() > KEEP:
			_lines.pop_front()
		touch()

	func _tick(delta: float) -> bool:
		if _lines.is_empty():
			return false
		for line: Dictionary in _lines:
			line["left"] -= delta
		_lines = _lines.filter(func(line: Dictionary) -> bool: return line["left"] > 0.0)
		return true

	func _draw() -> void:
		for i in _lines.size():
			var line: Dictionary = _lines[i]
			var alpha := clampf(line["left"], 0.0, 1.0)
			var slide := -40.0 * clampf((line["left"] - TIME + 0.2) * 5.0, 0.0, 1.0)
			var y := i * LINE
			var from: String = HudKit.Draw.fit(line["from"], PartyTheme.TitleFont, 16, 130)
			var wide := PartyTheme.TitleFont.get_string_size(from, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var to: String = HudKit.Draw.fit(line["to"], PartyTheme.TitleFont, 16, 130)
			var end := PartyTheme.TitleFont.get_string_size(to, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var fill := Color(0.32, 0.06, 0.1, 0.85 * alpha) if line["sunk"] else Color(HudKit.PANEL_FILL, 0.8 * alpha)
			draw_rect(Rect2(slide, y, wide + end + 62, LINE - 4), fill)
			draw_rect(Rect2(slide, y, 4, LINE - 4), Color(HudKit.RED if line["sunk"] else TORPEDO, alpha))
			HudKit.Draw.title(self, Vector2(slide + 12, y + 19), from, 16, Color((line["from_color"] as Color).lightened(0.3), alpha))
			var at := Vector2(slide + wide + 31, y + 13)
			if line["sunk"]:
				HudKit.Draw.symbol(self, &"cross", at, 8.0, Color(HudKit.RED, alpha))
			else:
				HudKit.Draw.symbol(self, &"bolt", at, 9.0, Color(TORPEDO, alpha))
			HudKit.Draw.title(self, Vector2(slide + wide + 48, y + 19), to, 16, Color((line["to_color"] as Color).lightened(0.3), alpha))
