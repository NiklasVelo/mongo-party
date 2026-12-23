extends RefCounted
## Anzeigen des Ritterturniers: Zielleiste mit Zeiger, Punktestand des Duells auf Schilden in Spielerfarbe und das
## Turnierblatt links.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Rules := preload("ritter_rules.gd")


## Zielleiste: außen daneben (rot), dann Streifschuss, Treffer und in der blauen Mitte der Volltreffer.
class Meter extends HudKit.Widget:
	const BAR := Rect2(14, 26, 572, 34)

	var _scale := 1.0
	var _value := 0.0
	var _locked := false

	func _init() -> void:
		super()
		size = Vector2(600, 84)

	func set_zone_scale(value: float) -> void:
		_scale = value
		touch()

	func set_needle(value: float) -> void:
		if value != _value:
			_value = value
			touch()

	func set_locked(on: bool) -> void:
		_locked = on
		touch()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(PartyTheme.GOLD if _locked else HudKit.PANEL_BORDER), Rect2(0, 12, size.x, 62))
		for zone: Array in [[1.0, Color(0.62, 0.16, 0.2)], [Rules.GRAZE * _scale, Color(0.92, 0.68, 0.2)], [Rules.GOOD * _scale, Color(0.34, 0.72, 0.32)],
				[Rules.FULL * _scale, Color(0.5, 0.86, 1.0)]]:
			var wide: float = BAR.size.x * zone[0]
			var rect := Rect2(BAR.get_center().x - wide / 2.0, BAR.position.y, wide, BAR.size.y)
			draw_rect(rect, zone[1])
			draw_rect(Rect2(rect.position, Vector2(wide, 9)), Color(1, 1, 1, 0.22))
			for x: float in [rect.position.x, rect.end.x]:
				draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(PartyTheme.INK, 0.6), 2.0)
		HudKit.Draw.symbol(self, &"star", BAR.get_center(), 9.0, Color.WHITE)
		# Zeiger als Lanzenspitze von oben und unten
		var at := BAR.position.x + (_value + 1.0) / 2.0 * BAR.size.x
		var tint := PartyTheme.GOLD if _locked else Color.WHITE
		draw_line(Vector2(at, 14), Vector2(at, 72), PartyTheme.INK, 9.0)
		draw_line(Vector2(at, 14), Vector2(at, 72), tint, 4.0)
		for up: float in [1.0, -1.0]:
			var tip := Vector2(at, 27.0 if up > 0 else 59.0)
			var shape := PackedVector2Array([tip, tip + Vector2(-12, -20 * up), tip + Vector2(12, -20 * up)])
			draw_colored_polygon(shape, PartyTheme.INK)
			var inner := PackedVector2Array([tip + Vector2(0, -4 * up), tip + Vector2(-7, -17 * up), tip + Vector2(7, -17 * up)])
			draw_colored_polygon(inner, tint)


## Punktestand: zwei Schilde, dazwischen das Ergebnis.
class Score extends HudKit.Widget:
	var _sides: Array = [] # je Seite [Name, Farbe, Punkte]

	func _init() -> void:
		super()
		size = Vector2(520, 54)

	func set_sides(sides: Array) -> void:
		if sides != _sides:
			_sides = sides
			touch()

	func _draw() -> void:
		if _sides.size() != 2:
			return
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in 2:
			var side: Array = _sides[i]
			var x := 26.0 if i == 0 else size.x - 26.0
			HudKit.Draw.symbol(self, &"shield", Vector2(x, 27), 17.0, side[1])
			HudKit.Draw.title(self, Vector2(50.0 if i == 0 else size.x - 220.0, 35), side[0], 20, (side[1] as Color).lightened(0.45), 170,
					HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
		HudKit.Draw.title(self, Vector2(size.x / 2.0 - 40, 39), "%d:%d" % [_sides[0][2], _sides[1][2]], 32, PartyTheme.GOLD, 80, HORIZONTAL_ALIGNMENT_CENTER)


## Turnierblatt: erste Zeile Überschrift, dann die Paarungen; das laufende Duell ist hervorgehoben.
class Sheet extends HudKit.Widget:
	const LINE := 25.0

	var _lines: PackedStringArray = []
	var _current := ""

	func set_sheet(text: String, a: String, b: String) -> void:
		_lines = text.split("\n")
		_current = "%s  vs  %s" % [a, b]
		size = Vector2(286, 40 + (_lines.size() - 1) * LINE + 6)
		touch()

	func _draw() -> void:
		if _lines.is_empty():
			return
		draw_style_box(HudKit.Draw.panel(), Rect2(Vector2.ZERO, size))
		HudKit.Draw.title(self, Vector2(14, 27), _lines[0], 18, PartyTheme.GOLD, size.x - 28)
		for i in range(1, _lines.size()):
			var y := 36.0 + (i - 1) * LINE
			var now := _lines[i] == _current
			if now:
				draw_style_box(HudKit.Draw.flat(Color(PartyTheme.GOLD, 0.22), 6, PartyTheme.GOLD, 1), Rect2(6, y, size.x - 12, LINE - 2))
			HudKit.Draw.text(self, Vector2(16, y + 17), _lines[i], 15, Color.WHITE if now else PartyTheme.SOFT, size.x - 32)
