extends RefCounted
## Anzeigen von „Brückenbauer“, die gezeichnet werden statt Zahlen zu zeigen:
##   WoodBar: das Holz als Reihe von Holzstücken (je Stück 1 Holz). Beim Zielen mit einem Bauteil
##     blinken die Stücke, die es kosten würde; was fehlt, ist rot umrandet, was zurückkommt, grün.
##     Darunter die Sägen als kleine Sägeblätter; unten im Kasten steht die Vorhersage (Label vom Spiel).
##   ToolBar: die Bauteile als Karten mit Bildchen, Name, Preis (Holzstücke) und kurzem Zweck. Die
##     gewählte Karte leuchtet; ein Klick auf eine Karte wählt sie.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")

const WOOD_COLOR := Color(0.82, 0.58, 0.32)
const WOOD_DARK := Color(0.45, 0.3, 0.16)
const EMPTY_COLOR := Color(1, 1, 1, 0.12)
const SPEND_COLOR := Color(1.0, 0.92, 0.55)
const MISSING_COLOR := Color(1.0, 0.3, 0.2)
const REFUND_COLOR := Color(0.5, 1.0, 0.5)
const GOLD := Color(1.0, 0.85, 0.35)


static func _font() -> Font:
	return ThemeDB.fallback_font


## Holz als Stücke, dazu die Sägen.
class WoodBar extends Control:
	var total := 20
	var wood := 20
	## Vorschau: so viel würde der nächste Klick kosten (negativ: gibt zurück), 0 = keine.
	var preview := 0
	var saws := 3
	var max_saws := 3
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(450, 146)

	func _process(delta: float) -> void:
		_time += delta
		if visible:
			queue_redraw()

	## Anzahl der Stücke, die gerade blinken (würden verbraucht), und die fehlen.
	func spend_count() -> int:
		return clampi(preview, 0, wood)

	func missing_count() -> int:
		return maxi(preview - wood, 0)

	func refund_count() -> int:
		return clampi(-preview, 0, total - wood)

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		draw_style_box(_panel(), Rect2(Vector2.ZERO, size))
		draw_string_outline(font, Vector2(14, 30), "Holz", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color.BLACK)
		draw_string(font, Vector2(14, 30), "Holz", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
		var count := "%d / %d" % [wood, total]
		draw_string(font, Vector2(76, 30), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		# Stücke: links das, was man hat, die letzten davon blinken, wenn sie gleich weg sind
		var area := Rect2(14, 42, size.x - 28, 34)
		var gap := 3.0
		var w := minf(20.0, (area.size.x - gap * (total - 1)) / total)
		var blink := 0.55 + 0.45 * sin(_time * 9.0)
		var spend := spend_count()
		var missing := missing_count()
		var refund := refund_count()
		for i in total:
			var rect := Rect2(area.position.x + i * (w + gap), area.position.y, w, area.size.y)
			if i < wood - spend:
				_stick(rect, WOOD_COLOR)
			elif i < wood:
				_stick(rect, WOOD_COLOR.lerp(SPEND_COLOR, blink))
				draw_rect(rect.grow(1.5), SPEND_COLOR, false, 2.0)
			elif i < wood + missing:
				draw_rect(rect, Color(MISSING_COLOR, 0.25))
				draw_rect(rect.grow(1.0), MISSING_COLOR * Color(1, 1, 1, blink), false, 2.0)
			elif i < wood + refund:
				draw_rect(rect, Color(REFUND_COLOR, 0.3 * blink))
				draw_rect(rect.grow(1.0), REFUND_COLOR, false, 2.0)
			else:
				draw_rect(rect, EMPTY_COLOR)
		# Sägen
		draw_string(font, Vector2(14, 102), "Sägen", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.85, 0.85))
		for i in max_saws:
			_saw(Vector2(84 + i * 42, 86), i < saws)

	func _stick(rect: Rect2, color: Color) -> void:
		draw_rect(rect, color)
		# Maserung: zwei dunkle Linien und ein Ast
		draw_line(rect.position + Vector2(rect.size.x * 0.3, 3), rect.position + Vector2(rect.size.x * 0.3, rect.size.y - 3),
				Color(WOOD_DARK, 0.5), 1.0)
		draw_line(rect.position + Vector2(rect.size.x * 0.7, 5), rect.position + Vector2(rect.size.x * 0.7, rect.size.y - 8),
				Color(WOOD_DARK, 0.5), 1.0)
		draw_rect(rect, WOOD_DARK, false, 1.0)

	func _saw(pos: Vector2, available: bool) -> void:
		var blade := Color(0.85, 0.87, 0.9) if available else Color(1, 1, 1, 0.15)
		var handle := Color(0.75, 0.25, 0.15) if available else Color(1, 1, 1, 0.1)
		draw_rect(Rect2(pos, Vector2(26, 9)), blade)
		var teeth := PackedVector2Array()
		for t in 6:
			teeth.append(pos + Vector2(t * 4.4, 9))
			teeth.append(pos + Vector2(t * 4.4 + 2.2, 13))
		teeth.append(pos + Vector2(26, 9))
		draw_polyline(teeth, blade, 1.5)
		draw_rect(Rect2(pos + Vector2(-9, -2), Vector2(10, 13)), handle)

	static func _panel() -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.05, 0.06, 0.08, 0.85)
		box.set_corner_radius_all(10)
		return box


## Auswahl der Bauteile als Karten.
class ToolBar extends Control:
	signal picked(tool: int)

	const CARD := Vector2(158, 84)
	const GAP := 10.0

	var selected := 0
	var wood := 20

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var count := Rules.TOOLS.size()
		custom_minimum_size = Vector2(count * CARD.x + (count - 1) * GAP, CARD.y)
		size = custom_minimum_size

	func card_rect(index: int) -> Rect2:
		return Rect2(Vector2(index * (CARD.x + GAP), 0), CARD)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for i in Rules.TOOLS.size():
				if card_rect(i).has_point(event.position):
					picked.emit(Rules.TOOLS[i])
					accept_event()
					return

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for i in Rules.TOOLS.size():
			var tool: int = Rules.TOOLS[i]
			var rect := card_rect(i)
			var on := tool == selected
			if on:
				rect = rect.grow_individual(0, 6, 0, 0)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0.16, 0.14, 0.1, 0.92) if on else Color(0.05, 0.06, 0.08, 0.7)
			box.set_corner_radius_all(9)
			box.set_border_width_all(3 if on else 1)
			box.border_color = GOLD if on else Color(1, 1, 1, 0.25)
			draw_style_box(box, rect)
			var cost := Rules.tool_cost(tool)
			var poor := cost > wood
			_icon(tool, Rect2(rect.position + Vector2(8, 10), Vector2(46, 40)))
			var name_color := GOLD if on else Color.WHITE
			draw_string(font, rect.position + Vector2(62, 28), Rules.TOOL_NAMES[tool], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, name_color)
			# Preis als Holzstücke
			for s in cost:
				var stick := Rect2(rect.position + Vector2(63 + s * 11, 38), Vector2(8, 18))
				draw_rect(stick, Color(0.5, 0.5, 0.5) if poor else WOOD_COLOR)
				draw_rect(stick, WOOD_DARK, false, 1.0)
			draw_string(font, rect.position + Vector2(66 + cost * 11, 53), "%d Holz" % cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
					MISSING_COLOR if poor else Color(0.9, 0.9, 0.9))
			draw_string(font, rect.position + Vector2(8, rect.size.y - 10), Rules.TOOL_INFO[tool], HORIZONTAL_ALIGNMENT_LEFT,
					rect.size.x - 12, 14, Color(0.85, 0.85, 0.85))

	## Bildchen: ein Stück Brücke von der Seite, das Bauteil in Holzfarbe, der Rest angedeutet.
	func _icon(tool: int, rect: Rect2) -> void:
		var faint := Color(1, 1, 1, 0.18)
		var x0 := rect.position.x
		var w := rect.size.x
		var deck_y := rect.position.y + 8
		var ground_y := rect.end.y
		draw_line(Vector2(x0, ground_y), Vector2(x0 + w, ground_y), faint, 2.0)
		var deck_rect := Rect2(x0, deck_y, w, 5)
		match tool:
			Rules.Tool.PLANK:
				draw_rect(deck_rect, WOOD_COLOR)
			Rules.Tool.DECK_BEAM:
				draw_rect(Rect2(x0, deck_y - 3, w, 11), WOOD_COLOR)
				draw_rect(Rect2(x0, deck_y - 3, w, 11), WOOD_DARK, false, 1.0)
			Rules.Tool.BRACE:
				draw_rect(deck_rect, faint)
				var top := deck_y + 6
				var bottom := deck_y + 22
				draw_line(Vector2(x0 + 6, top), Vector2(x0 + 6, bottom), WOOD_COLOR, 4.0)
				draw_line(Vector2(x0 + w - 6, top), Vector2(x0 + w - 6, bottom), WOOD_COLOR, 4.0)
				draw_line(Vector2(x0 + 6, top), Vector2(x0 + w - 6, bottom), WOOD_COLOR, 3.0)
				draw_line(Vector2(x0 + 6, bottom), Vector2(x0 + w - 6, bottom), WOOD_COLOR, 3.0)
			Rules.Tool.PILLAR:
				draw_rect(deck_rect, faint)
				var cx := x0 + w / 2.0
				draw_rect(Rect2(cx - 9, deck_y + 6, 18, ground_y - deck_y - 6), WOOD_COLOR)
				draw_line(Vector2(cx - 9, deck_y + 6), Vector2(cx + 9, ground_y), WOOD_DARK, 2.0)
				draw_line(Vector2(cx + 9, deck_y + 6), Vector2(cx - 9, ground_y), WOOD_DARK, 2.0)
