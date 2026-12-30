extends RefCounted
## Anzeigen von „Brückenbauer“, alle gezeichnet:
##   Money: das restliche Geld als Zahl und Balken, beim Ziehen mit Vorschau der Kosten.
##   Tools: die vier Baustoffe als Karten (Bild, Preis, Zweck), Klick wählt.
##   Convoy: die Fahrzeuge der Kolonne; grün = käme drüber, rot = hier bricht sie. Während des Baus live.
##   Board: in der Fahrt alle Spieler (im Team-Modus: Teams) mit ihren geschafften Fahrzeugen.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Look := preload("res://minigames/brueckenbauer/bruecken_look.gd")

const GREEN := Color(0.4, 1.0, 0.5)
const RED := Color(1.0, 0.38, 0.34)


## Gemeinsame Zeichenhilfen.
class Draw:
	static func panel(border := Color(0.62, 0.4, 1.0, 0.4), fill := Color(0.11, 0.06, 0.19, 0.88), width := 2, radius := 12) -> StyleBoxFlat:
		var box := PartyTheme.box(fill, border, width, radius)
		box.shadow_color = Color(0, 0, 0, 0.35)
		box.shadow_size = 6
		return box

	static func title(node: CanvasItem, pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		node.draw_string_outline(PartyTheme.TitleFont, pos, text, align, width, size, maxi(4, size / 4), PartyTheme.INK)
		node.draw_string(PartyTheme.TitleFont, pos, text, align, width, size, color)

	static func euro(value: int) -> String:
		return ("%d%s%03d €" % [value / 1000, "," if Languages.decimal_sign() == "." else ".", value % 1000]) if value >= 1000 else "%d €" % value

	## Seitenansicht eines Fahrzeugs (id aus Rules.VEHICLES), at = Mitte unten.
	static func vehicle(node: CanvasItem, id: String, at: Vector2, color: Color, k := 1.0) -> void:
		var rect := func(x: float, y: float, w: float, h: float) -> void: node.draw_rect(Rect2(at + Vector2(x, y) * k, Vector2(w, h) * k), color)
		var wheel := func(x: float, r: float) -> void:
			node.draw_circle(at + Vector2(x, -r) * k, r * k, PartyTheme.INK)
			node.draw_circle(at + Vector2(x, -r) * k, r * 0.7 * k, color)
		match id:
			"fahrrad":
				for x: float in [-11.0, 11.0]:
					node.draw_arc(at + Vector2(x, -7) * k, 6.0 * k, 0.0, TAU, 18, color, 2.0 * k)
				var line := func(a: Vector2, b: Vector2, wide: float) -> void: node.draw_line(at + a * k, at + b * k, color, wide * k)
				line.call(Vector2(-11, -7), Vector2(-2, -7), 2.0)
				line.call(Vector2(-2, -7), Vector2(-6, -17), 2.0)
				line.call(Vector2(-2, -7), Vector2(7, -16), 2.0)
				line.call(Vector2(-6, -16), Vector2(7, -16), 2.0)
				line.call(Vector2(11, -7), Vector2(6, -21), 2.0)
				line.call(Vector2(3, -21), Vector2(9, -21), 2.5)
				line.call(Vector2(-7, -18), Vector2(-1, -27), 5.0) # Fahrer
				line.call(Vector2(-1, -26), Vector2(5, -21), 2.5)
				node.draw_circle(at + Vector2(2, -31) * k, 3.6 * k, color)
			"roller":
				rect.call(-10, -9, 18, 3)
				rect.call(-12, -16, 8, 8)
				rect.call(7, -21, 3, 13)
				rect.call(4, -22, 8, 2)
				wheel.call(-9, 4.0)
				wheel.call(9, 4.0)
			"auto":
				rect.call(-19, -14, 38, 8)
				rect.call(-11, -21, 20, 8)
				wheel.call(-11, 5.0)
				wheel.call(11, 5.0)
			"laster":
				rect.call(-26, -10, 52, 4)
				rect.call(-26, -23, 33, 12)
				rect.call(10, -23, 15, 14)
				for x: float in [-19.0, -8.0, 17.0]:
					wheel.call(x, 5.0)
			"panzer":
				rect.call(-23, -10, 46, 9)
				rect.call(-19, -16, 38, 6)
				rect.call(-10, -23, 18, 8)
				rect.call(8, -21, 20, 3)
			"elefant":
				rect.call(-20, -25, 28, 16)
				rect.call(-19, -11, 7, 11)
				rect.call(0, -11, 7, 11)
				rect.call(6, -30, 14, 14)
				rect.call(17, -20, 4, 16)
				node.draw_rect(Rect2(at + Vector2(3, -28) * k, Vector2(7, 11) * k), color.darkened(0.3))


class Money extends Control:
	var total := 1000
	var left := 1000
	var preview := 0
	var label := "Geld"
	## Zeile darunter: was die Statik sagt
	var verdict := ""
	var verdict_color := Color.WHITE
	var _shown := 0.0
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(304, 116)

	## Lange Meldungen etwas kleiner, statt am Rand abgeschnitten.
	func verdict_size(text: String) -> int:
		var letters := 15
		while letters > 11 and ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > size.x - 28.0:
			letters -= 1
		return letters

	func _process(delta: float) -> void:
		_time += delta
		_shown = lerpf(_shown, left, 1.0 - exp(-12.0 * delta))
		queue_redraw()

	func _draw() -> void:
		var poor := preview > left
		draw_style_box(Draw.panel(RED if poor else Color(PartyTheme.GOLD, 0.55)), Rect2(Vector2.ZERO, size))
		draw_string(ThemeDB.fallback_font, Vector2(16, 24), Loc.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PartyTheme.SOFT)
		Draw.title(self, Vector2(16, 56), Draw.euro(roundi(_shown / 10.0) * 10), 30, RED if poor else PartyTheme.GOLD)
		if preview > 0:
			Draw.title(self, Vector2(size.x - 126, 52), "−" + Draw.euro(preview), 19, RED if poor else Color.WHITE, 112, HORIZONTAL_ALIGNMENT_RIGHT)
		var bar := Rect2(14, 64, size.x - 28, 10)
		draw_style_box(PartyTheme.box(Color(PartyTheme.INK, 0.8), Color.TRANSPARENT, 0, 5), bar)
		var share := clampf(_shown / total, 0.0, 1.0)
		if share > 0.02:
			draw_style_box(PartyTheme.box(PartyTheme.GOLD, Color.TRANSPARENT, 0, 5), Rect2(bar.position, Vector2(bar.size.x * share, 10)))
		draw_string(ThemeDB.fallback_font, Vector2(16, 101), verdict, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, verdict_size(verdict), verdict_color)
		if preview > 0 and not poor: # was der Zug kostet, blinkt am Ende des Balkens
			var cut := float(preview) / total * bar.size.x
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * share - cut, 0), Vector2(cut, 10)), Color(1, 1, 1, 0.45 + 0.35 * sin(_time * 9.0)))


class Tools extends Control:
	signal picked(kind: int)
	const CARD := Vector2(150, 92)
	const GAP := 10.0
	var selected := 0
	var termites := false
	var _lift: Array[float] = [1.0, 0.0, 0.0, 0.0]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size = Vector2(4 * CARD.x + 3 * GAP, CARD.y)

	func card_rect(index: int) -> Rect2:
		return Rect2(Vector2(index * (CARD.x + GAP), 0), CARD)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for i in 4:
				if card_rect(i).has_point(event.position):
					picked.emit(i)
					accept_event()

	func _process(delta: float) -> void:
		var mouse := get_local_mouse_position()
		for i in 4:
			var goal := 1.0 if i == selected else (0.45 if card_rect(i).has_point(mouse) else 0.0)
			_lift[i] = lerpf(_lift[i], goal, 1.0 - exp(-14.0 * delta))
		queue_redraw()

	func _draw() -> void:
		for i in 4:
			var on := _lift[i]
			var rect := card_rect(i)
			rect.position.y -= on * 10.0
			var tint := Look.COLORS[i].lightened(0.25)
			for ring in 3:
				if i == selected:
					draw_style_box(Draw.panel(Color(PartyTheme.GOLD, 0.16), Color(PartyTheme.GOLD, 0.05), 3, 15 + ring * 3), rect.grow(3.0 + ring * 4.0))
			draw_style_box(Draw.panel(PartyTheme.GOLD if i == selected else Color(tint, 0.5), Color(0.11, 0.06, 0.19, 0.93).lerp(tint, 0.08 + on * 0.1), 3 if i == selected else 2), rect)
			_picture(i, Rect2(rect.position + Vector2(10, 12), Vector2(46, 40)))
			var label := Loc.t(Rules.NAMES[i])
			var letters := 21
			while letters > 12 and PartyTheme.TitleFont.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > CARD.x - 76.0:
				letters -= 1 # „Straße“ stieß sonst an den Rand
			Draw.title(self, rect.position + Vector2(64, 33), label, letters, PartyTheme.GOLD if i == selected else Color.WHITE)
			var each: float = Rules.PRICES[i] * (Rules.TERMITE_STEEL_PRICE if termites and i == Rules.Kind.STEEL else 1.0)
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(65, 53), "%d € / m" % roundi(each), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PartyTheme.SOFT)
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(8, 79), Loc.t(Rules.INFOS[i]), HORIZONTAL_ALIGNMENT_CENTER, CARD.x - 16, 13, Color(PartyTheme.SOFT, 0.85))

	func _picture(kind: int, r: Rect2) -> void:
		var c := Look.COLORS[kind].lightened(0.12)
		match kind:
			Rules.Kind.ROAD:
				draw_line(r.position + Vector2(0, 26), r.position + Vector2(46, 14), PartyTheme.INK, 15.0)
				draw_line(r.position + Vector2(1, 26), r.position + Vector2(45, 14), c, 11.0)
				for i in 3:
					draw_line(r.position + Vector2(6 + i * 14, 24.6 - i * 3.7), r.position + Vector2(13 + i * 14, 22.7 - i * 3.7), Color(1, 0.95, 0.7), 2.0)
			Rules.Kind.WOOD, Rules.Kind.STEEL:
				var points := [Vector2(4, 34), Vector2(23, 6), Vector2(42, 34)]
				for i in 3:
					draw_line(r.position + points[i], r.position + points[(i + 1) % 3], PartyTheme.INK, 10.0)
				for i in 3:
					draw_line(r.position + points[i], r.position + points[(i + 1) % 3], c, 6.0)
				for p: Vector2 in points:
					draw_circle(r.position + p, 5.0, Color(0.3, 0.28, 0.36))
			Rules.Kind.ROPE:
				var curve := PackedVector2Array()
				for i in 13:
					var x := i / 12.0
					curve.append(r.position + Vector2(x * 46.0, 6.0 + 100.0 * x * (1.0 - x)))
				draw_polyline(curve, PartyTheme.INK, 7.0)
				draw_polyline(curve, c, 3.5)
				for i in [3, 6, 9]:
					draw_line(curve[i], Vector2(curve[i].x, r.position.y + 40), c, 1.5)


class Convoy extends Control:
	const CELL := Vector2(74, 66)
	## Je Fahrzeug: 0 = noch offen, 1 = kommt drüber, 2 = bricht ein.
	var states: Array[int] = []
	var active := -1
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		states.resize(Rules.CONVOY.size())
		size = Vector2(states.size() * CELL.x + 12, CELL.y + 12)

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in states.size():
			var rect := Rect2(Vector2(6 + i * CELL.x + 2, 6), CELL - Vector2(4, 0))
			var tint: Color = [Color(1, 1, 1, 0.25), GREEN, RED][states[i]]
			if states[i] > 0 or i == active:
				draw_style_box(PartyTheme.box(Color(tint, 0.16), Color(tint, 0.8 if i != active else 0.6 + 0.4 * sin(_time * 8.0)), 2, 9), rect)
			Draw.vehicle(self, Rules.CONVOY[i]["id"], rect.position + Vector2(rect.size.x / 2.0, 38), Color.WHITE if states[i] == 0 else tint.lightened(0.35))
			draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, 60), Loc.t(Rules.CONVOY[i]["name"]), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, PartyTheme.SOFT)


class Board extends Control:
	## [{ "name", "color", "crossed", "state" (0 fährt, 1 fertig, 2 eingestürzt), "own", "money" }], schon sortiert
	var rows: Array = []
	const ROW := 34.0
	const NAME_WIDTH := 112.0

	## Namen stehen immer ganz da, notfalls kleiner.
	static func name_size(text: String) -> int:
		var letters := 15
		while letters > 10 and ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > NAME_WIDTH:
			letters -= 1
		return letters

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		size = Vector2(312, rows.size() * ROW + 12)
		queue_redraw()

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in rows.size():
			var r: Dictionary = rows[i]
			var y := 6.0 + i * ROW
			if r["own"]:
				draw_style_box(PartyTheme.box(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.6), 1, 7), Rect2(5, y + 1, size.x - 10, ROW - 2))
			draw_rect(Rect2(12, y + 9, 14, 14), r["color"])
			draw_string(ThemeDB.fallback_font, Vector2(34, y + 22), r["name"], HORIZONTAL_ALIGNMENT_LEFT, NAME_WIDTH, name_size(r["name"]), Color.WHITE)
			for v in Rules.CONVOY.size():
				var tint := Color(1, 1, 1, 0.18)
				if v < r["crossed"]:
					tint = GREEN
				elif v == r["crossed"] and r["state"] == 2:
					tint = RED
				draw_circle(Vector2(160 + v * 17, y + 16), 6.5, tint)
			draw_string(ThemeDB.fallback_font, Vector2(248, y + 21), Draw.euro(r["money"]), HORIZONTAL_ALIGNMENT_RIGHT, 56, 12, Color(PartyTheme.GOLD, 0.9))
