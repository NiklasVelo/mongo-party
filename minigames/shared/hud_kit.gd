extends RefCounted
## Gezeichnete Anzeigen für alle Minispiele, im Aussehen von PartyTheme (dunkles Violett, Gold):
##   Board: Rangliste mit bis zu 12 Zeilen, Teamsummen und Zusatzsymbolen; Zeilen gleiten beim Überholen
##   Heads: Kopfreihe, wer noch dabei ist
##   Ring:  Abklingzeit einer Fähigkeit mit Symbol und Taste
##   Bar:   Balken (Leben, Treibstoff …), Verluste laufen hell nach
##   Clock: Restzeit, die letzten zehn Sekunden rot
##
##   const HudKit := preload("res://minigames/shared/hud_kit.gd")
##   var hud := HudKit.make(self)                       # in setup(), auf jedem Rechner
##   _board = hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
##   _board.show_scores(self, _scores)                  # so oft man will, auch jedes Bild
##
## Gezeichnet wird nur neu, wenn sich etwas ändert oder bewegt. Eigene Anzeigen erben von Widget und
## zeichnen mit Draw.panel(), Draw.title(), Draw.text() und Draw.symbol(). Auf dem dedizierten Server ist alles folgenlos.

const FaceThumbs := preload("res://ui/face_thumbs.gd")
const Teams := preload("res://core/teams.gd")

const GREEN := Color(0.4, 1.0, 0.5)
const RED := Color(1.0, 0.38, 0.34)
const PANEL_FILL := Color(0.11, 0.06, 0.19, 0.88)
const PANEL_BORDER := Color(0.62, 0.4, 1.0, 0.4)

## Plätze für Layer.add(): Anteil des Bildschirms (0 = links/oben, 0.5 = Mitte, 1 = rechts/unten).
const TOP_LEFT := Vector2(0, 0)
const TOP := Vector2(0.5, 0)
const TOP_RIGHT := Vector2(1, 0)
const LEFT := Vector2(0, 0.5)
const CENTER := Vector2(0.5, 0.5)
const RIGHT := Vector2(1, 0.5)
const BOTTOM_LEFT := Vector2(0, 1)
const BOTTOM := Vector2(0.5, 1)
const BOTTOM_RIGHT := Vector2(1, 1)

## Oben links gehört der Platz bis hierher der Rundenanzeige („Runde 2 / 8 – Titel: Mutation“, ui/round_overlay.tscn),
## in jedem Minispiel und je nach Titel bis x = 502. Eigene Anzeigen dort beginnen darunter; TOP_LEFT und TOP
## achten selbst darauf. Prüft tools/rundenanzeige_test.gd.
const BELOW_ROUND := 52.0
## Gruppe der Rundenanzeige und Gruppe für eigene Schilder oben in der Mitte, unter die „Du schaust zu“ rücken soll.
const ROUND_GROUP := &"round_label"
const TOP_GROUP := &"hud_top"

## Eingebaute Symbole für Draw.symbol(), Board-Marken, Ring und Bar.
const SYMBOLS: Array[StringName] = [&"dot", &"heart", &"star", &"shield", &"bolt", &"cross", &"check", &"crown", &"bomb",
		&"drop", &"arrow"]


## Schicht für die Anzeigen, hängt am Minispiel. Unter GameHelp (4), über gewöhnlichen HUDs.
static func make(game: Node, layer_index := 2) -> Layer:
	var layer := Layer.new()
	layer.name = "HudKit"
	layer.layer = layer_index
	game.add_child(layer)
	return layer


# --- Zeichenhilfen -----------------------------------------------------------------------------

## Zeichenhilfen für alle Anzeigen, auch für eigene: HudKit.Draw.title(self, …) in _draw().
class Draw:
	static var _boxes: Dictionary = {}
	static var _fitted: Dictionary = {}

	## Kasten mit Rand und Schatten (gleiche Werte = dieselbe StyleBox, darf also in _draw stehen).
	static func panel(border := PANEL_BORDER, fill := PANEL_FILL, width := 2, radius := 12) -> StyleBoxFlat:
		return _box(fill, border, width, radius, 6)

	## Fläche ohne Schatten (Zeilen, Balken).
	static func flat(fill: Color, radius := 6, border := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
		return _box(fill, border, width, radius, 0)

	static func _box(fill: Color, border: Color, width: int, radius: int, shadow: int) -> StyleBoxFlat:
		var key := [fill.to_rgba32(), border.to_rgba32(), width, radius, shadow]
		if _boxes.has(key):
			return _boxes[key]
		if _boxes.size() > 300: # pulsierende Farben sammeln sich sonst an
			_boxes.clear()
		var box := PartyTheme.box(fill, border, width, radius)
		if shadow > 0:
			box.shadow_color = Color(0, 0, 0, 0.35)
			box.shadow_size = shadow
		_boxes[key] = box
		return box

	## Titelschrift mit dunklem Rand. pos = Grundlinie; mit width wird gekürzt („…“) und ausgerichtet.
	static func title(node: CanvasItem, pos: Vector2, content: String, size: int, color := Color.WHITE, width := -1.0,
			align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		var shown := fit(content, PartyTheme.TitleFont, size, width)
		node.draw_string_outline(PartyTheme.TitleFont, pos, shown, align, width, size, maxi(4, size / 4), Color(PartyTheme.INK, color.a))
		node.draw_string(PartyTheme.TitleFont, pos, shown, align, width, size, color)

	## Normale Schrift, sonst wie title().
	static func text(node: CanvasItem, pos: Vector2, content: String, size: int, color := PartyTheme.SOFT, width := -1.0,
			align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		var font := ThemeDB.fallback_font
		node.draw_string(font, pos, fit(content, font, size, width), align, width, size, color)

	## Kürzt einen Text mit „…“, bis er in width passt (width <= 0: unverändert).
	static func fit(content: String, font: Font, size: int, width: float) -> String:
		if width <= 0.0 or content.length() < 2:
			return content
		var key := [content, font.get_instance_id(), size, int(width)]
		if _fitted.has(key):
			return _fitted[key]
		if _fitted.size() > 400:
			_fitted.clear()
		var shown := content
		var keep := content.length()
		while keep > 1 and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			keep -= 1
			shown = content.left(keep).strip_edges() + "…"
		_fitted[key] = shown
		return shown

	## Sekunden als „1:05“.
	static func time_text(seconds: float) -> String:
		var whole := maxi(0, ceili(seconds))
		return "%d:%02d" % [whole / 60, whole % 60]

	## Symbol um at: Name aus SYMBOLS, eine Texture2D oder eine eigene Zeichenfunktion
	## func(node: CanvasItem, at: Vector2, radius: float, color: Color).
	static func symbol(node: CanvasItem, what: Variant, at: Vector2, radius: float, color: Color) -> void:
		if what is Callable:
			what.call(node, at, radius, color)
			return
		if what is Texture2D:
			node.draw_texture_rect(what, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, color)
			return
		var shape := PackedVector2Array()
		match StringName(what):
			&"heart":
				for i in 20:
					var a := TAU * i / 20.0
					shape.append(Vector2(pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) / 16.0))
			&"star":
				for i in 10:
					shape.append(Vector2.from_angle(-PI / 2.0 + PI * i / 5.0) * (1.0 if i % 2 == 0 else 0.46))
			&"shield":
				shape = [Vector2(0, -1), Vector2(0.85, -0.7), Vector2(0.8, 0.15), Vector2(0.45, 0.68), Vector2(0, 1),
						Vector2(-0.45, 0.68), Vector2(-0.8, 0.15), Vector2(-0.85, -0.7)]
			&"bolt":
				shape = [Vector2(0.25, -1), Vector2(-0.6, 0.15), Vector2(-0.08, 0.15), Vector2(-0.28, 1), Vector2(0.6, -0.25),
						Vector2(0.08, -0.25)]
			&"cross":
				var w := 0.3
				for i in 4:
					var turn := PI / 4.0 + PI / 2.0 * i
					for corner: Vector2 in [Vector2(w, w), Vector2(1, w), Vector2(1, -w)]:
						shape.append(Vector2(corner.x, -corner.y).rotated(turn))
			&"check":
				shape = [Vector2(-0.95, 0.1), Vector2(-0.6, -0.25), Vector2(-0.25, 0.12), Vector2(0.65, -0.75), Vector2(0.98, -0.4),
						Vector2(-0.25, 0.8)]
			&"crown":
				shape = [Vector2(-0.95, 0.7), Vector2(-0.95, -0.55), Vector2(-0.45, 0.0), Vector2(0, -0.85), Vector2(0.45, 0.0),
						Vector2(0.95, -0.55), Vector2(0.95, 0.7)]
			&"drop":
				for i in 14:
					var a := lerpf(-0.28, PI + 0.28, i / 13.0)
					shape.append(Vector2(cos(a) * 0.68, 0.3 + sin(a) * 0.68))
				shape.append(Vector2(0, -1))
			&"arrow":
				shape = [Vector2(0, -1), Vector2(0.85, 0.0), Vector2(0.32, 0.0), Vector2(0.32, 0.95), Vector2(-0.32, 0.95),
						Vector2(-0.32, 0.0), Vector2(-0.85, 0.0)]
			&"bomb":
				var body := at + Vector2(-0.1, 0.2) * radius
				node.draw_line(body, at + Vector2(0.6, -0.65) * radius, PartyTheme.INK, radius * 0.42)
				node.draw_circle(body, radius * 0.82, PartyTheme.INK)
				node.draw_line(body, at + Vector2(0.55, -0.6) * radius, color, radius * 0.22)
				node.draw_circle(body, radius * 0.7, color)
				node.draw_circle(at + Vector2(0.68, -0.72) * radius, radius * 0.24, PartyTheme.GOLD)
				return
			_:
				node.draw_circle(at, radius * 0.92, PartyTheme.INK)
				node.draw_circle(at, radius * 0.74, color)
				return
		for i in shape.size():
			shape[i] = at + shape[i] * radius
		var edge := shape.duplicate()
		edge.append(shape[0])
		node.draw_polyline(edge, PartyTheme.INK, maxf(2.0, radius * 0.32))
		node.draw_colored_polygon(shape, color)


# --- Zeilen aus Punktzahlen ----------------------------------------------------------------------

class Scores:
	## Sortierte Zeilen für Board.set_rows aus { Spieler-ID: Zahl }. Wer keinen Eintrag hat, steht mit 0 da.
	## extra: { Spieler-ID: { "marks": […], "out": true, "value": "Text" … } } ergänzt oder ersetzt Felder.
	static func rows(game: Minigame, scores: Dictionary, higher_is_better := true, extra := {}) -> Array:
		var list: Array = []
		for id in game.players:
			var row := { "id": id, "name": game.get_player_name(id), "color": NetworkManager.get_player_color(id),
					"value": scores.get(id, 0), "own": id == game.local_id(), "team": game.get_team_of(id),
					"gone": not NetworkManager.players.has(id), "order": list.size(), "score": scores.get(id, 0) }
			row.merge(extra.get(id, {}), true)
			list.append(row)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["score"] == b["score"]:
				return a["order"] < b["order"]
			return (a["score"] > b["score"]) == higher_is_better)
		for i in list.size():
			list[i]["place"] = list[i - 1]["place"] if i > 0 and list[i]["score"] == list[i - 1]["score"] else i + 1
		return list

	## Sortierte Teamzeilen [{ "team", "name", "color", "value" }] mit der Summe je Team; ohne Teams leer.
	static func team_sums(game: Minigame, scores: Dictionary, higher_is_better := true) -> Array:
		var list: Array = []
		for i in game.teams.size():
			var total: Variant = 0
			for id: int in game.teams[i]:
				total += scores.get(id, 0)
			list.append({ "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i), "value": total })
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["value"] == b["value"]:
				return a["team"] < b["team"]
			return (a["value"] > b["value"]) == higher_is_better)
		return list


# --- Schicht ---------------------------------------------------------------------------------------

class Layer extends CanvasLayer:
	const MARGIN := 16.0
	var _placed: Array = [] # [Control, Platz, Versatz]
	var _top_shift := 0.0 # so weit rücken die Anzeigen oben in der Mitte unter die Rundenanzeige
	var _top_for: Array = [] # Bildschirm und Rundenanzeige, für die das gilt

	## Hängt eine Anzeige an einen Platz (TOP_RIGHT …) und hält sie dort, auch wenn sie wächst oder das
	## Fenster breiter wird. offset schiebt sie von dort weg (positiv = nach rechts/unten).
	func add(control: Control, place := TOP_LEFT, offset := Vector2.ZERO) -> Control:
		add_child(control)
		_placed.append([control, place, offset])
		_arrange()
		return control

	func _ready() -> void:
		set_process(not NetworkManager.is_dedicated_server())

	func _process(_delta: float) -> void:
		_arrange()

	## Unterkante der sichtbaren Anzeigen oben in der Mitte, damit andere Schilder darunter passen.
	func top_edge() -> float:
		var edge := 0.0
		for entry: Array in _placed:
			var control: Variant = entry[0]
			if entry[1] == TOP and is_instance_valid(control) and control.is_visible_in_tree():
				edge = maxf(edge, control.position.y + control.size.y)
		return edge

	## Wo die Rundenanzeige gerade steht (leer = nicht zu sehen).
	func _round_label() -> Rect2:
		var label := get_tree().get_first_node_in_group(ROUND_GROUP) as Control
		return label.get_global_rect() if label and label.is_visible_in_tree() else Rect2()

	func _arrange() -> void:
		if not is_inside_tree():
			return
		var screen := get_viewport().get_visible_rect().size
		var label := _round_label()
		if _top_for != [screen, label]:
			_top_for = [screen, label]
			_top_shift = 0.0
		for i in range(_placed.size() - 1, -1, -1):
			var control: Variant = _placed[i][0] # ungetypt: darf schon freigegeben sein
			if not is_instance_valid(control):
				_placed.remove_at(i)
				continue
			var place: Vector2 = _placed[i][1]
			var free: Vector2 = screen - control.size
			var inset := Vector2(MARGIN, MARGIN) * (Vector2.ONE - place * 2.0)
			if place == TOP_LEFT:
				inset.y = BELOW_ROUND
			control.position = (free * place + inset + _placed[i][2]).round()
			# Reicht eine breite Leiste in der Mitte an die Rundenanzeige, rückt die ganze Mitte darunter, damit die
			# Abstände bleiben. Zurück geht es erst mit anderem Bildschirm oder Titel, sonst spränge sie hin und her.
			if place == TOP and label.has_area() and control.is_visible_in_tree() \
					and label.grow(2.0).intersects(Rect2(control.position, control.size)):
				_top_shift = maxf(_top_shift, BELOW_ROUND - control.position.y)
		if _top_shift > 0.0:
			for entry: Array in _placed:
				if entry[1] == TOP:
					entry[0].position.y += _top_shift


## Grundlage aller Anzeigen: läuft und zeichnet nur auf Rechnern mit Bild. _tick gibt true zurück, wenn
## neu gezeichnet werden soll; nach einer Änderung von außen touch() rufen.
class Widget extends Control:
	var _dirty := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		if NetworkManager.is_dedicated_server():
			set_process(false)
			hide()

	func touch() -> void:
		_dirty = true

	## Anderes Eingabegerät (pad_play.gd): Tastenkappen und Tastenhinweise neu zeichnen.
	func refill_keys() -> void:
		touch()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			touch()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if _tick(delta) or _dirty:
			_dirty = false
			queue_redraw()

	## Zum Überschreiben: Werte weiterbewegen.
	func _tick(_delta: float) -> bool:
		return false


# --- Rangliste ---------------------------------------------------------------------------------------

class Board extends Widget:
	## Überschrift, "" = keine.
	var title := ""
	var width := 300.0
	var row_height := 32.0
	## Höher wird die Liste nie; viele Zeilen rücken dafür zusammen (mindestens 20 Pixel je Zeile).
	var max_height := 500.0
	## So viele Spieler höchstens. Liegt die eigene Zeile dahinter, steht sie als letzte da.
	var max_rows := 12
	## Macht aus einer Zahl den Text, z. B. func(v): return "%d m" % v. Standard: ganze Zahl.
	var format := Callable()

	var _rows: Array = []
	var _teams: Array = []
	var _lines: Array = [] # { "key", "data", "team_line", "y" }
	var _shown: Dictionary = {} # key -> { "y", "value", "flash" }
	var _line := 32.0
	var _pinned := false # eigene Zeile steht außer der Reihe unten

	## Kurzform: Punkte { Spieler-ID: Zahl } sortiert zeigen, mit Teamsummen, wenn es Teams gibt.
	func show_scores(game: Minigame, scores: Dictionary, higher_is_better := true, extra := {}) -> void:
		set_rows(Scores.rows(game, scores, higher_is_better, extra), Scores.team_sums(game, scores, higher_is_better))

	## Fertig sortierte Zeilen: { "id", "name", "color", "value" (Zahl läuft weich, Text steht) }, dazu nach
	## Bedarf "own", "place", "team", "out" (ausgeschieden), "gone" (Verbindung weg), "marks": Array aus
	## Color (Punkt) oder [Symbol, Color]. teams: siehe Scores.team_sums().
	func set_rows(rows: Array, teams: Array = []) -> void:
		if rows == _rows and teams == _teams:
			return
		_rows = rows.duplicate(true)
		_teams = teams.duplicate(true)
		_layout()
		touch()

	func line_count() -> int:
		return _lines.size()

	func _layout() -> void:
		var kept := _rows.slice(0, maxi(1, max_rows))
		_pinned = false
		if _rows.size() > kept.size() and not kept.any(func(r: Dictionary) -> bool: return r.get("own", false)):
			for row: Dictionary in _rows:
				if row.get("own", false):
					kept[-1] = row
					_pinned = _teams.is_empty()
		_lines = []
		if _teams.is_empty():
			for row: Dictionary in kept:
				_lines.append({ "key": "s%s" % row["id"], "data": row, "team_line": false })
		else:
			for team: Dictionary in _teams:
				_lines.append({ "key": "t%s" % team["team"], "data": team, "team_line": true })
				for row: Dictionary in kept:
					if row.get("team", -1) == team["team"]:
						_lines.append({ "key": "s%s" % row["id"], "data": row, "team_line": false })
		var top := 8.0 + (30.0 if title != "" else 0.0)
		var gap := 8.0 if _pinned else 0.0
		_line = clampf((max_height - top - gap - 8.0) / maxi(1, _lines.size()), 20.0, row_height)
		var used := {}
		for i in _lines.size():
			var line: Dictionary = _lines[i]
			line["y"] = top + i * _line + (gap if _pinned and i == _lines.size() - 1 else 0.0)
			used[line["key"]] = true
			if not _shown.has(line["key"]):
				_shown[line["key"]] = { "y": line["y"], "value": line["data"]["value"], "flash": 0.0 }
		for key: String in _shown.keys():
			if not used.has(key):
				_shown.erase(key)
		size = Vector2(width, top + _lines.size() * _line + gap + 8.0)

	func _tick(delta: float) -> bool:
		var moving := false
		for line: Dictionary in _lines:
			var now: Dictionary = _shown[line["key"]]
			if absf(now["y"] - line["y"]) > 0.2:
				now["y"] = lerpf(now["y"], line["y"], 1.0 - exp(-9.0 * delta))
				moving = true
			elif now["y"] != line["y"]:
				now["y"] = line["y"]
				moving = true
			var goal: Variant = line["data"]["value"]
			var number := goal is int or goal is float
			if not number or not (now["value"] is int or now["value"] is float):
				now["value"] = goal
			elif now["value"] != goal:
				if now["flash"] <= 0.0:
					now["flash"] = 1.0
				var step := lerpf(now["value"], goal, 1.0 - exp(-10.0 * delta))
				now["value"] = goal if absf(step - goal) < 0.3 and goal is int or absf(step - goal) < 0.005 else step
				moving = true
			if now["flash"] > 0.0:
				now["flash"] = maxf(0.0, now["flash"] - delta * 2.0)
				moving = true
		return moving

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		if title != "":
			Draw.title(self, Vector2(14, 29), Loc.t(title), 19, PartyTheme.GOLD, size.x - 28)
		# Die eigene Zeile zuletzt: Sie gleitet beim Überholen über die anderen
		for own in 2:
			for line: Dictionary in _lines:
				if int(line["data"].get("own", false)) == own:
					_draw_line_of(line)

	func _draw_line_of(line: Dictionary) -> void:
		var data: Dictionary = line["data"]
		var now: Dictionary = _shown[line["key"]]
		var rect := Rect2(5, now["y"] + 1, size.x - 10, _line - 2)
		var middle := rect.get_center().y
		var font_size := clampi(int(_line * 0.5), 12, 16)
		var base := middle + font_size * 0.36
		var color: Color = data["color"]
		if line["team_line"]:
			draw_style_box(Draw.flat(Color(color, 0.24), 7), rect)
			Draw.title(self, Vector2(14, base + 1), Loc.t(data["name"]), font_size + 2, color.lightened(0.25), size.x - 110)
			Draw.title(self, Vector2(size.x - 104, base + 1), _value_text(now["value"]), font_size + 3,
					Color.WHITE.lerp(PartyTheme.GOLD, now["flash"]), 90, HORIZONTAL_ALIGNMENT_RIGHT)
			return
		var off: bool = data.get("out", false) or data.get("gone", false)
		var alpha := 0.45 if off else 1.0
		if data.get("own", false):
			draw_style_box(Draw.flat(Color(0.24, 0.17, 0.34, 0.97), 7, Color(1, 1, 1, 0.75), 1), rect)
		# Farbfeld mit Platz
		var tile := minf(_line - 8.0, 22.0)
		var box := Rect2(12, middle - tile / 2.0, tile, tile)
		draw_style_box(Draw.flat(Color(color, alpha), 5), box)
		if data.get("out", false):
			Draw.symbol(self, &"cross", box.get_center(), tile * 0.42, RED)
		elif data.has("place"):
			text_center(box, str(data["place"]), int(tile * 0.66), PartyTheme.INK if color.get_luminance() > 0.4 else Color.WHITE)
		# Rechts der Wert, davor die Marken, der Rest gehört dem Namen
		var value := Loc.t("weg") if data.get("gone", false) else _value_text(now["value"])
		var value_width := maxf(34.0, PartyTheme.TitleFont.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 1).x + 4.0)
		value_width = minf(value_width, size.x * 0.45)
		var right := size.x - 14.0
		Draw.title(self, Vector2(right - value_width, base - 1), value, font_size + 1,
				Color(Color.WHITE.lerp(PartyTheme.GOLD, now["flash"]), 0.6 if off else 1.0), value_width, HORIZONTAL_ALIGNMENT_RIGHT)
		right -= value_width + 8.0
		var marks: Array = data.get("marks", [])
		var step := minf(17.0, _line * 0.6)
		for i in marks.size():
			var mark: Variant = marks[marks.size() - 1 - i]
			var at := Vector2(right - step / 2.0 - i * step, middle)
			if mark is Color:
				draw_circle(at, step * 0.38, Color(mark, mark.a * alpha))
			else:
				Draw.symbol(self, mark[0], at, step * 0.44, Color(mark[1], mark[1].a * alpha))
		right -= marks.size() * step + (6.0 if not marks.is_empty() else 0.0)
		var left := box.end.x + 8.0
		Draw.text(self, Vector2(left, base), data["name"], font_size, Color(1, 1, 1, alpha), maxf(20.0, right - left))

	func text_center(box: Rect2, content: String, font_size: int, color: Color) -> void:
		draw_string(PartyTheme.TitleFont, Vector2(box.position.x, box.get_center().y + font_size * 0.31), content,
				HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_size, color)

	func _value_text(value: Variant) -> String:
		if value is String:
			return value
		if format.is_valid():
			return str(format.call(value))
		return str(roundi(value))


# --- Kopfreihe -----------------------------------------------------------------------------------------

class Heads extends Widget:
	var head := 42.0
	## Breiter wird die Reihe nie, die Köpfe werden dafür kleiner.
	var max_width := 620.0
	var _heads: Array = []
	var _faces: FaceThumbs
	var _pictures: Dictionary = {} # id -> TextureRect (unsichtbar, hält nur das Gesicht)
	var _textures: Dictionary = {} # id -> Texture2D
	var _drop: Dictionary = {} # id -> 0 (dabei) … 1 (raus)

	## Kurzform: alle Teilnehmer, nach Teams geordnet; out: IDs der Ausgeschiedenen.
	func show_players(game: Minigame, out: Array = []) -> void:
		var list: Array = []
		for id in game.players:
			list.append({ "id": id, "color": NetworkManager.get_player_color(id), "own": id == game.local_id(),
					"team": game.get_team_of(id), "out": out.has(id) or not NetworkManager.players.has(id), "order": list.size() })
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["order"] < b["order"] if a["team"] == b["team"] else a["team"] < b["team"])
		set_heads(list)

	## [{ "id", "color", "out", "own", "team" }] von links nach rechts.
	func set_heads(heads: Array) -> void:
		if heads == _heads:
			return
		_heads = heads.duplicate(true)
		for entry: Dictionary in _heads:
			var id: int = entry["id"]
			if not _drop.has(id):
				_drop[id] = 1.0 if entry.get("out", false) else 0.0
				_load_face(id)
		var gaps := 0
		for i in range(1, _heads.size()):
			gaps += int(_heads[i].get("team", -1) != _heads[i - 1].get("team", -1))
		_step = minf(head + 7.0, (max_width - 12.0 - gaps * 12.0) / maxi(1, _heads.size()))
		size = Vector2(_heads.size() * _step + gaps * 12.0 + 12.0, _step + 12.0)
		touch()

	var _step := 49.0

	func _load_face(id: int) -> void:
		if NetworkManager.is_dedicated_server() or not NetworkManager.players.has(id):
			return
		if _faces == null:
			_faces = FaceThumbs.new()
			add_child(_faces)
		var picture := TextureRect.new()
		picture.hide()
		add_child(picture)
		_pictures[id] = picture
		_faces.fill(picture, id)

	func _tick(delta: float) -> bool:
		var changed := false
		for entry: Dictionary in _heads:
			var id: int = entry["id"]
			var goal := 1.0 if entry.get("out", false) else 0.0
			if _drop[id] != goal:
				_drop[id] = move_toward(_drop[id], goal, delta * 2.2)
				changed = true
			if not _textures.has(id) and _pictures.has(id) and _pictures[id].texture:
				_textures[id] = _pictures[id].texture
				changed = true
		return changed

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		var x := 6.0
		for i in _heads.size():
			var entry: Dictionary = _heads[i]
			var team: int = entry.get("team", -1)
			if i > 0 and team != _heads[i - 1].get("team", -1):
				x += 12.0
			var drop: float = _drop[entry["id"]]
			var rect := Rect2(x + 3, 9, _step - 6, _step - 6)
			rect.position.y += sin(drop * PI) * 6.0
			var color: Color = entry["color"]
			var frame := Teams.team_color(team) if team >= 0 else Color(1, 1, 1, 0.25)
			if entry.get("own", false):
				frame = Color.WHITE
			draw_style_box(Draw.flat(Color(color.darkened(0.35).lerp(Color(0.2, 0.18, 0.24), drop), 1.0), 8,
					Color(frame, frame.a * (1.0 - drop * 0.6)), 2), rect)
			var tint := Color.WHITE.lerp(Color(0.42, 0.42, 0.48, 0.8), drop)
			if _textures.has(entry["id"]):
				draw_texture_rect(_textures[entry["id"]], rect.grow(-3), false, tint)
			else: # noch kein Bild: Kopf aus Kästchen
				var face := rect.grow(-rect.size.x * 0.2)
				draw_style_box(Draw.flat(color * tint, 4), face)
				for side: float in [-1.0, 1.0]:
					draw_circle(face.get_center() + Vector2(side * face.size.x * 0.22, -1), face.size.x * 0.13, Color.WHITE * tint)
					draw_circle(face.get_center() + Vector2(side * face.size.x * 0.22, -1), face.size.x * 0.06, PartyTheme.INK)
			if entry.get("own", false):
				Draw.symbol(self, &"arrow", Vector2(rect.get_center().x, rect.end.y + 1), 5.0, PartyTheme.GOLD)
			if drop > 0.0:
				var pop := 1.0 + (1.0 - drop) * 1.2
				Draw.symbol(self, &"cross", rect.get_center(), rect.size.x * 0.4 * pop, Color(RED, minf(1.0, drop * 1.6)))
			x += _step


# --- Abklingzeit ------------------------------------------------------------------------------------------

class Ring extends Widget:
	const RADIUS := 30.0
	## Name aus SYMBOLS, Texture2D oder eigene Zeichenfunktion (siehe Draw.symbol()).
	var symbol: Variant = &"bolt"
	## InputMap-Aktion, deren Taste darunter steht (&"" = keine).
	var action := &""
	var color := PartyTheme.GOLD
	var _left := 0.0
	var _total := 1.0
	var _charges := -1
	var _enabled := true
	var _flash := 0.0

	func _init(p_symbol: Variant = &"bolt", p_action := &"", p_color := PartyTheme.GOLD) -> void:
		super()
		symbol = p_symbol
		action = p_action
		color = p_color
		size = Vector2(84, RADIUS * 2.0 + 30.0)

	## Beginnt eine Abklingzeit; sie läuft von selbst ab, darf aber auch jedes Bild gesetzt werden.
	func set_cooldown(left: float, total: float) -> void:
		if _left > 0.0 and left <= 0.0:
			_flash = 1.0
		if left != _left or total != _total:
			touch()
		_left = maxf(0.0, left)
		_total = maxf(total, 0.01)

	## Zahl der Ladungen als Punkt oben rechts, -1 = ohne. 0 sieht aus wie gesperrt.
	func set_charges(count: int) -> void:
		if count != _charges:
			_charges = count
			touch()

	## Gesperrt (z. B. ausgeschieden) = grau, unabhängig von der Abklingzeit.
	func set_enabled(on: bool) -> void:
		if on != _enabled:
			_enabled = on
			touch()

	func is_ready() -> bool:
		return _enabled and _left <= 0.0 and _charges != 0

	func _tick(delta: float) -> bool:
		if _left > 0.0:
			_left -= delta
			if _left <= 0.0:
				_left = 0.0
				_flash = 1.0
			return true
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 2.5)
			return true
		return false

	func _draw() -> void:
		var middle := Vector2(size.x / 2.0, RADIUS + 4.0)
		var on := is_ready()
		if _flash > 0.0:
			draw_arc(middle, RADIUS + 10.0 * (1.0 - _flash), 0.0, TAU, 40, Color(color, _flash), 4.0, true)
		draw_circle(middle, RADIUS, Color(PartyTheme.INK, 0.85))
		draw_circle(middle, RADIUS - 4.0, Color(0.16, 0.1, 0.26).lerp(color, 0.22 if on else 0.0))
		var usable := _enabled and _charges != 0
		Draw.symbol(self, symbol, middle, RADIUS * 0.52 * (1.0 + _flash * 0.25), color if on else Color(0.5, 0.48, 0.56))
		draw_arc(middle, RADIUS - 2.5, 0.0, TAU, 48, Color(color, 0.9) if on else Color(1, 1, 1, 0.14), 4.0, true)
		if usable and _left > 0.0:
			var share := clampf(1.0 - _left / _total, 0.0, 1.0)
			draw_arc(middle, RADIUS - 2.5, -PI / 2.0, -PI / 2.0 + TAU * share, 48, color, 4.0, true)
			var left := str(ceili(_left)) if _left >= 1.0 else Loc.decimal("%.1f" % _left)
			Draw.title(self, middle + Vector2(-RADIUS, 8), left, 22, Color.WHITE, RADIUS * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
		if _charges >= 0:
			var at := middle + Vector2(RADIUS * 0.75, -RADIUS * 0.7)
			draw_circle(at, 11.0, PartyTheme.INK)
			draw_circle(at, 9.0, PartyTheme.GOLD if _charges > 0 else Color(0.5, 0.48, 0.56))
			draw_string(PartyTheme.TitleFont, at + Vector2(-9, 5), str(_charges), HORIZONTAL_ALIGNMENT_CENTER, 18, 14, PartyTheme.INK)
		if action != &"":
			var key := Draw.fit(Keybinds.first_label(action), ThemeDB.fallback_font, 13, size.x - 12.0)
			var wide := maxf(22.0, ThemeDB.fallback_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0)
			var cap := Rect2(middle.x - wide / 2.0, size.y - 21, wide, 20)
			draw_style_box(Draw.flat(Color(0.93, 0.92, 0.97, 1.0 if on else 0.55), 5, Color(0.45, 0.4, 0.58), 1), cap)
			draw_string(ThemeDB.fallback_font, Vector2(cap.position.x, cap.end.y - 5), key, HORIZONTAL_ALIGNMENT_CENTER, wide, 13, PartyTheme.INK)


# --- Balken ------------------------------------------------------------------------------------------------

class Bar extends Widget:
	## Beschriftung links über dem Balken, "" = nur Balken.
	var label := ""
	var symbol: Variant = null
	var color := GREEN
	## Unter diesem Anteil wird der Balken rot und pulsiert (0 = nie).
	var warn_below := 0.25
	## Unterteilung in Kästchen, 0 = keine.
	var segments := 0
	## Text rechts über dem Balken; "" = „Wert / Höchstwert“, sobald label gesetzt ist.
	var value_text := ""
	var _value := 1.0
	var _total := 1.0
	var _shown := 1.0
	var _trail := 1.0
	var _wait := 0.0
	var _time := 0.0

	func _init(p_label := "", p_color := GREEN, p_symbol: Variant = null) -> void:
		super()
		label = p_label
		color = p_color
		symbol = p_symbol
		size = Vector2(260, 50 if label != "" else 26)

	func set_value(value: float, total := 1.0) -> void:
		if value == _value and total == _total:
			return
		if value < _value:
			_wait = 0.35 # der Verlust steht kurz hell da, dann läuft er nach
		_value = value
		_total = maxf(total, 0.0001)
		touch()

	func share() -> float:
		return clampf(_value / _total, 0.0, 1.0)

	func _tick(delta: float) -> bool:
		var goal := share()
		var warn := goal > 0.0 and goal < warn_below
		_time += delta
		if _shown == goal and _trail == goal:
			return warn
		_shown = lerpf(_shown, goal, 1.0 - exp(-18.0 * delta))
		_wait -= delta
		if _trail < _shown:
			_trail = _shown
		elif _wait <= 0.0:
			_trail = lerpf(_trail, goal, 1.0 - exp(-7.0 * delta))
		if absf(_shown - goal) < 0.002 and absf(_trail - goal) < 0.002:
			_shown = goal
			_trail = goal
		return true

	func _draw() -> void:
		var left := 0.0
		if symbol != null:
			left = 30.0
		var bar := Rect2(left, size.y - 22, size.x - left, 20)
		if label != "":
			Draw.title(self, Vector2(left + 2, bar.position.y - 7), Loc.t(label), 17, Color.WHITE, bar.size.x * 0.6)
			var amount := Loc.t(value_text) if value_text != "" else "%d / %d" % [roundi(_value), roundi(_total)]
			Draw.title(self, Vector2(bar.position.x + bar.size.x * 0.6, bar.position.y - 7), amount, 15, PartyTheme.SOFT,
					bar.size.x * 0.4 - 2, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_style_box(Draw.flat(Color(PartyTheme.INK, 0.85), 8, Color(1, 1, 1, 0.22), 2), bar)
		var inner := bar.grow(-3)
		var warn := share() < warn_below
		var tint := RED.lerp(Color.WHITE, 0.2 + 0.2 * sin(_time * 9.0)) if warn else color
		if _trail > _shown + 0.004:
			draw_rect(Rect2(inner.position, Vector2(inner.size.x * _trail, inner.size.y)), Color(1, 0.95, 0.8, 0.85))
		if _shown > 0.004:
			var full := Rect2(inner.position, Vector2(inner.size.x * _shown, inner.size.y))
			draw_rect(full, tint)
			draw_rect(Rect2(full.position, Vector2(full.size.x, 5)), Color(1, 1, 1, 0.25))
		for i in range(1, segments):
			var x := inner.position.x + inner.size.x * i / segments
			draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(PartyTheme.INK, 0.8), 2.0)
		if symbol != null:
			Draw.symbol(self, symbol, Vector2(13, bar.get_center().y), 12.0, tint)


# --- Uhr -----------------------------------------------------------------------------------------------------

class Clock extends Widget:
	## Kleine Zeile unter der Zeit, z. B. „Runde 2 von 3“.
	var caption := ""
	## Ab so vielen Sekunden Rest rot.
	var urgent := 10.0
	var _left := -1.0

	func _init(p_caption := "") -> void:
		super()
		caption = p_caption
		size = Vector2(132, 72 if caption != "" else 52)

	## Restzeit in Sekunden, jedes Bild oder nur bei Änderungen.
	func set_time(left: float) -> void:
		var old := _left
		_left = maxf(0.0, left)
		if ceili(old) != ceili(_left) or _left < urgent and old != _left:
			touch()

	func set_caption(value: String) -> void:
		if value != caption:
			caption = value
			size.y = 72 if caption != "" else 52
			touch()

	func is_urgent() -> bool:
		return _left >= 0.0 and _left <= urgent

	func _draw() -> void:
		var hot := is_urgent() and _left > 0.0
		var beat := pow(fposmod(_left, 1.0), 3.0) if hot else 0.0
		var color := RED if is_urgent() else Color.WHITE
		draw_style_box(Draw.panel(Color(RED, 0.9) if is_urgent() else PANEL_BORDER), Rect2(Vector2.ZERO, size))
		var font_size := 32 + int(beat * 5.0)
		Draw.title(self, Vector2(0, 26 + font_size * 0.35), Draw.time_text(_left), font_size, color, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if caption != "":
			Draw.text(self, Vector2(6, 63), Loc.t(caption), 14, PartyTheme.SOFT, size.x - 12, HORIZONTAL_ALIGNMENT_CENTER)
