extends RefCounted
## Gezeichnete Bausteine für den Bildschirm von Mongo-Taktik (taktik_hud.gd), im Aussehen der
## Gemeinschaftsfenster (ui/party_theme.gd): dunkles Violett, Gold, runde Ecken, Titelschrift.
##   TopBar: Runde als drei Medaillen (gewonnen, verloren), was gerade läuft, Zeit als Zahl und Balken.
##   Purse: Gold (zählt hoch und runter) und die Plätze auf dem Brett.
##   Places: großer Zähler neben dem eigenen Brett, wie viele Helden darauf dürfen, ein Symbol je Platz.
##   Bands: die vier Banden mit je drei Punkten; leuchtet auf, wenn ein Bonus dazukommt.
##   Card: eine Ladenkarte, deckt sich nach dem Würfeln auf.
##   Scores: Punktetafel, Zeilen rutschen an ihren neuen Platz.
##   Meter: wer von den eigenen Helden wie viel Schaden macht, läuft im Kampf mit.
##   Versus: „Anna gegen Ben“ quer über das Bild zu Beginn eines Kampfs.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")

const GREEN := Color(0.45, 1.0, 0.55)
const RED := Color(1.0, 0.4, 0.35)
const FILL := Color(0.11, 0.06, 0.19, 0.9)


class Draw:
	static func panel(border := Color(0.62, 0.4, 1.0, 0.45), fill := Color(0.11, 0.06, 0.19, 0.9), width := 2, radius := 12) -> StyleBoxFlat:
		var box := PartyTheme.box(fill, border, width, radius)
		box.shadow_color = Color(0, 0, 0, 0.35)
		box.shadow_size = 6
		return box

	static func font() -> Font:
		return ThemeDB.fallback_font

	static func title(node: CanvasItem, pos: Vector2, text: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		node.draw_string_outline(PartyTheme.TitleFont, pos, text, align, width, size, maxi(4, size / 4), PartyTheme.INK)
		node.draw_string(PartyTheme.TitleFont, pos, text, align, width, size, color)

	static func text(node: CanvasItem, pos: Vector2, content: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		node.draw_string_outline(font(), pos, content, align, width, size, 4, PartyTheme.INK)
		node.draw_string(font(), pos, content, align, width, size, color)

	## Größte Schrift bis `size`, mit der der Text in die Breite passt.
	static func fit(content: String, size: int, width: float, with_font: Font = PartyTheme.TitleFont) -> int:
		while size > 11 and with_font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			size -= 1
		return size

	static func icon(node: CanvasItem, texture: Texture2D, middle: Vector2, size: float, tint := Color.WHITE) -> void:
		if texture:
			node.draw_texture_rect(texture, Rect2(middle - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, tint)

	static func coin(node: CanvasItem, middle: Vector2, radius: float, turn := 1.0) -> void:
		node.draw_set_transform(middle, 0.0, Vector2(maxf(0.12, absf(turn)), 1.0))
		node.draw_circle(Vector2.ZERO, radius + 1.5, PartyTheme.INK)
		node.draw_circle(Vector2.ZERO, radius, Color(0.85, 0.55, 0.12))
		node.draw_circle(Vector2.ZERO, radius * 0.78, PartyTheme.GOLD)
		node.draw_circle(Vector2(-radius * 0.2, -radius * 0.25), radius * 0.28, Color(1.0, 0.96, 0.75))
		node.draw_set_transform(Vector2.ZERO)


class TopBar extends Control:
	var text := ""
	var time_left := 0.0
	var time_total := 0.0
	var hurry := false # Endspurt
	var round_index := 0
	## Je Runde: 0 = offen, 1 = gewonnen, 2 = verloren, 3 = unentschieden
	var results: Array[int] = [0, 0, 0]
	var _pulse := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_pulse += delta
		queue_redraw()

	func _draw() -> void:
		var hot := hurry or (time_total > 0.0 and time_left < 5.0 and time_left > 0.0)
		draw_style_box(Draw.panel(Color(RED, 0.7 + 0.3 * sin(_pulse * 9.0)) if hot else Color(PartyTheme.VIOLET, 0.5)), Rect2(Vector2.ZERO, size))
		for i in Rules.ROUNDS:
			var at := Vector2(24 + i * 31, 22)
			var color: Color = [Color(1, 1, 1, 0.16), Color(0.35, 0.8, 0.42), Color(0.8, 0.28, 0.26), Color(0.85, 0.7, 0.25)][results[i]]
			var now := i == round_index and results[i] == 0
			draw_circle(at, 14.0 + (sin(_pulse * 4.0) if now else 0.0), PartyTheme.GOLD if now else PartyTheme.INK)
			draw_circle(at, 12.0, color if not now else Color(0.3, 0.18, 0.5))
			draw_string(PartyTheme.TitleFont, at + Vector2(-12, 6), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 24, 16, Color.WHITE)
		var clock := time_total > 0.0
		var width := size.x - 112.0 - (58.0 if clock else 12.0)
		Draw.title(self, Vector2(112, 30), text, Draw.fit(text, 22, width), Color.WHITE, width, HORIZONTAL_ALIGNMENT_CENTER)
		if not clock:
			return
		var size_px := 26 + (roundi(5.0 * pow(fposmod(time_left, 1.0), 3.0)) if hot else 0)
		Draw.title(self, Vector2(size.x - 56, 32), str(ceili(time_left)), size_px, RED if hot else PartyTheme.GOLD, 46, HORIZONTAL_ALIGNMENT_RIGHT)
		var bar := Rect2(10, size.y - 9, size.x - 20, 5)
		draw_style_box(PartyTheme.box(Color(PartyTheme.INK, 0.8), Color.TRANSPARENT, 0, 3), bar)
		bar.size.x *= clampf(time_left / time_total, 0.0, 1.0)
		if bar.size.x > 4.0:
			draw_style_box(PartyTheme.box(RED if hot else PartyTheme.GOLD, Color.TRANSPARENT, 0, 3), bar)


class Purse extends Control:
	var gold := 0
	var on_board := 0
	var limit := 4
	var bench := 0
	var _shown := 0.0
	var _spin := 0.0
	var _flash := 0.0
	var _gain := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(p_gold: int, p_board: int, p_limit: int, p_bench: int) -> void:
		if p_gold != gold:
			_gain = p_gold - gold
			_flash = 1.0
			_spin = 1.0
		gold = p_gold
		on_board = p_board
		limit = p_limit
		bench = p_bench

	func _process(delta: float) -> void:
		_shown = lerpf(_shown, gold, 1.0 - exp(-10.0 * delta))
		_flash = maxf(0.0, _flash - delta * 0.9)
		_spin = maxf(0.0, _spin - delta * 1.6)
		queue_redraw()

	func _draw() -> void:
		draw_style_box(Draw.panel(Color(PartyTheme.GOLD, 0.55 + 0.45 * _flash)), Rect2(Vector2.ZERO, size))
		Draw.coin(self, Vector2(32, 28), 15.0, cos(_spin * TAU))
		Draw.title(self, Vector2(56, 39), str(roundi(_shown)), 30, PartyTheme.GOLD)
		var width := PartyTheme.TitleFont.get_string_size(str(roundi(_shown)), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		Draw.text(self, Vector2(62 + width, 37), Loc.t("Gold"), 15, PartyTheme.SOFT)
		if _flash > 0.0 and _gain != 0:
			Draw.title(self, Vector2(size.x - 78, 36 - (1.0 - _flash) * 14.0), "%+d" % _gain, 20, Color(GREEN if _gain > 0 else RED, minf(1.0, _flash * 2.0)), 66, HORIZONTAL_ALIGNMENT_RIGHT)
		Draw.text(self, Vector2(16, 65), Loc.t("Brett"), 14, PartyTheme.SOFT)
		# ein Punkt je Platz auf dem Brett, hinter dem Wort (in anderen Sprachen ist es länger)
		var dots := maxf(62.0, 26.0 + ThemeDB.fallback_font.get_string_size(Loc.t("Brett"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
		for i in limit:
			var at := Vector2(dots + i * 17, 60)
			draw_circle(at, 6.5, PartyTheme.INK)
			draw_circle(at, 5.0, Color(0.4, 0.8, 1.0) if i < on_board else Color(1, 1, 1, 0.18))
		Draw.text(self, Vector2(size.x - 76, 65), Loc.t("Bank %d") % bench, 14, PartyTheme.SOFT, 64, HORIZONTAL_ALIGNMENT_RIGHT)


class Places extends Control:
	const SIZE := Vector2(216, 88)
	const MORE_TIME := 4.0
	const WARN_TIME := 0.7
	var icons: Dictionary = {}
	var types: Array = [] # wer auf dem Brett steht
	var limit := 0
	var _time := 0.0
	var _more := 0.0 # „+1 Platz“ ist noch so lange zu sehen
	var _gain := 0
	var _warn := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = SIZE
		pivot_offset = SIZE * 0.5
		visible = false

	## Liefert, wie viele Plätze gerade dazugekommen sind (neue Runde, Klappstuhl).
	func set_places(p_types: Array, p_limit: int) -> int:
		var gain := p_limit - limit if limit > 0 else 0
		if gain > 0:
			_gain = gain
			_more = MORE_TIME
			_pop()
		types = p_types
		limit = p_limit
		return maxi(gain, 0)

	func is_full() -> bool:
		return types.size() >= limit

	## Kein Platz mehr: rot werden und wackeln.
	func warn() -> void:
		_warn = WARN_TIME
		_more = 0.0

	func is_warning() -> bool:
		return _warn > 0.0

	## Was links oben steht: sonst die Beschriftung, kurz auch der neue Platz.
	func caption() -> String:
		if _more <= 0.0:
			return Loc.t("Auf dem Brett")
		return Loc.t("+1 Platz") if _gain == 1 else Loc.t("+%d Plätze") % _gain

	func _pop() -> void:
		if is_inside_tree():
			PartyTheme.pop(self, 1.35, 0.5)

	func _process(delta: float) -> void:
		_time += delta
		_more = maxf(0.0, _more - delta)
		_warn = maxf(0.0, _warn - delta)
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_time * 5.0)
		var color := RED if _warn > 0.0 else (GREEN if is_full() else PartyTheme.GOLD)
		draw_set_transform(Vector2(sin(_time * 55.0) * 9.0 * _warn / WARN_TIME, 0.0))
		draw_style_box(Draw.panel(color, FILL.lerp(RED, 0.3) if _warn > 0.0 else FILL, 3), Rect2(Vector2.ZERO, size))
		var value := "%d/%d" % [types.size(), limit]
		var wide := size.x - 34.0 - PartyTheme.TitleFont.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		var fresh := _more > 0.0
		Draw.title(self, Vector2(12, 33), caption(), Draw.fit(caption(), 24 if fresh else 18, wide), GREEN.lerp(Color.WHITE, pulse * 0.6) if fresh else Color.WHITE, wide)
		Draw.title(self, Vector2(12, 40), value, 34, color, size.x - 24.0, HORIZONTAL_ALIGNMENT_RIGHT)
		var step := minf(33.0, (size.x - 16.0) / limit)
		for i in limit:
			var at := Vector2(size.x * 0.5 + (i - (limit - 1) * 0.5) * step, 66)
			if i < types.size():
				Draw.icon(self, icons.get(types[i]), at, step - 2.0)
				continue
			# freier Platz: Umriss eines Helden, ein gerade dazugekommener leuchtet grün
			var tint := Color(GREEN if fresh and i >= limit - _gain else color, 0.55 + 0.35 * pulse)
			draw_circle(at, step * 0.5 - 2.0, Color(PartyTheme.INK, 0.75))
			draw_arc(at, step * 0.5 - 2.0, 0.0, TAU, 28, tint, 2.0, true)
			draw_circle(at + Vector2(0, -step * 0.13), step * 0.13, tint)
			draw_circle_part(at + Vector2(0, step * 0.27), step * 0.23, tint)
		draw_set_transform(Vector2.ZERO)

	## Schultern unter dem Kopf: obere Hälfte eines Kreises.
	func draw_circle_part(at: Vector2, radius: float, color: Color) -> void:
		var points := PackedVector2Array()
		for i in 13:
			points.append(at + Vector2.LEFT.rotated(PI * i / 12.0) * radius)
		draw_colored_polygon(points, color)


class Bands extends Control:
	signal hovered(band: String)
	const ROW := 36.0
	var icons: Dictionary = {}
	var counts: Dictionary = {}
	var _glow: Dictionary = {}
	var _over := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_exited.connect(func() -> void: _point(""))

	func set_counts(p_counts: Dictionary) -> void:
		for band in Rules.Units.BANDS:
			if p_counts.get(band, 0) >= 2 and p_counts.get(band, 0) > counts.get(band, 0):
				_glow[band] = 1.0
		counts = p_counts

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			_point(Rules.Units.BANDS[clampi(int((event.position.y - 6.0) / ROW), 0, 3)])

	func _point(band: String) -> void:
		if band != _over:
			_over = band
			hovered.emit(band)

	func _process(delta: float) -> void:
		for band: String in _glow:
			_glow[band] = maxf(0.0, _glow[band] - delta * 0.8)
		queue_redraw()

	static func row_text(band: String, count: int) -> String:
		return (Loc.t("Ab 2: %s") if count < 2 else "%s") % Rules.Units.band_text(band, count)

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		for i in Rules.Units.BANDS.size():
			var band: String = Rules.Units.BANDS[i]
			var count: int = counts.get(band, 0)
			var tint: Color = Rules.Units.BAND_COLORS[band]
			var row := Rect2(5, 6 + i * ROW, size.x - 10, ROW - 3)
			var glow: float = _glow.get(band, 0.0)
			if count >= 2 or band == _over:
				draw_style_box(PartyTheme.box(Color(tint, (0.2 if count >= 2 else 0.08) + glow * 0.5), Color(tint, 0.75 if count >= 2 else 0.3), 2 if count >= 3 else 1, 8), row)
			var strength := 1.0 if count >= 2 else (0.8 if count == 1 else 0.5)
			Draw.icon(self, icons.get(band), row.position + Vector2(17, 16.5), 28.0 + glow * 14.0, Color(1, 1, 1, strength))
			Draw.title(self, row.position + Vector2(37, 16), Loc.t(Rules.Units.BAND_NAMES[band]), 14, Color(PartyTheme.GOLD if count >= 2 else Color.WHITE, strength))
			for k in 3:
				var at := row.position + Vector2(row.size.x - 46 + k * 15, 10)
				draw_circle(at, 5.5, Color(PartyTheme.INK, strength))
				draw_circle(at, 4.0, tint.lightened(0.2) if k < count else Color(1, 1, 1, 0.16))
			Draw.text(self, row.position + Vector2(37, 30), row_text(band, count), 12, Color(PartyTheme.SOFT, strength), row.size.x - 42)


class Card extends Button:
	var type := ""
	var owned := 0
	var icon_texture: Texture2D
	var band_texture: Texture2D
	var _reveal := 1.0
	var _delay := 0.0
	var _time := 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	## Neue Karte: aufdecken, mit etwas Verzögerung von links nach rechts.
	func reveal(delay: float) -> void:
		_reveal = 0.0
		_delay = delay

	func _process(delta: float) -> void:
		_time += delta
		_delay = maxf(0.0, _delay - delta)
		if _delay <= 0.0:
			_reveal = minf(1.0, _reveal + delta * 4.5)
		queue_redraw()

	func _draw() -> void:
		var flip := absf(cos(_reveal * PI)) # umdrehen: erst Rückseite, dann Vorderseite
		var front := _reveal >= 0.5
		draw_set_transform(Vector2(size.x * 0.5 * (1.0 - flip), 0.0), 0.0, Vector2(maxf(0.02, flip), 1.0))
		var rect := Rect2(Vector2.ZERO, size)
		if not front or type == "":
			draw_style_box(Draw.panel(Color(PartyTheme.VIOLET, 0.3), Color(0.15, 0.09, 0.26, 0.6 if front else 0.95)), rect)
			if not front:
				Draw.title(self, Vector2(0, size.y * 0.5 + 14), "?", 40, Color(PartyTheme.VIOLET, 0.8), size.x, HORIZONTAL_ALIGNMENT_CENTER)
			else:
				Draw.text(self, Vector2(0, size.y * 0.5 + 5), Loc.t("gekauft"), 14, Color(PartyTheme.SOFT, 0.35), size.x, HORIZONTAL_ALIGNMENT_CENTER)
			return
		var def := Rules.def_of(type)
		var merges := owned >= 2
		var fade := 0.5 if disabled else 1.0
		var hover := is_hovered() and not disabled
		if merges and not disabled:
			for ring in 3: # Schein um eine Karte, die drei gleiche voll macht
				draw_style_box(PartyTheme.box(Color(PartyTheme.GOLD, 0.05), Color(PartyTheme.GOLD, 0.12 + 0.12 * sin(_time * 5.0)), 3, 15 + ring * 3), rect.grow(3.0 + ring * 3.0))
		var fill := Color(0.12, 0.07, 0.2, 0.95).lerp(def.color, 0.5 if hover else 0.34)
		draw_style_box(Draw.panel(PartyTheme.GOLD if merges or hover else def.color.lightened(0.15), Color(fill, 0.55 + 0.4 * fade), 3 if merges or hover else 2), rect)
		draw_circle(Vector2(38, 48), 34.0, Color(def.color.lightened(0.2), 0.22 * fade))
		Draw.icon(self, icon_texture, Vector2(38, 48 - (2.0 * sin(_time * 6.0) if hover else 0.0)), 62.0 + (6.0 if hover else 0.0), Color(1, 1, 1, fade))
		var left := 76.0
		var wide := size.x - left - 8.0
		Draw.title(self, Vector2(left, 28), Loc.t(def.display_name), Draw.fit(Loc.t(def.display_name), 18, wide - 24.0), Color(Color.WHITE, fade), wide)
		var band := Rules.Units.band_of(type)
		Draw.text(self, Vector2(left, 47), Rules.Units.band_label(type), 13, Color(Rules.Units.BAND_COLORS.get(band, PartyTheme.GOLD).lightened(0.35), fade), wide)
		Draw.icon(self, band_texture, Vector2(size.x - 17, 18), 25.0, Color(1, 1, 1, fade))
		var cost: int = Rules.COSTS[type]
		for i in cost:
			Draw.coin(self, Vector2(left + 8 + i * 13, 71), 7.5)
		if owned > 0: # wie viele gleiche man schon hat
			for i in 3:
				var at := Vector2(size.x - 50 + i * 16, 71)
				draw_circle(at, 6.5, PartyTheme.INK)
				draw_circle(at, 5.0, PartyTheme.GOLD if i < owned else (Color(1, 1, 1, 0.35 + 0.35 * sin(_time * 5.0)) if merges else Color(1, 1, 1, 0.18)))


class Scores extends Control:
	var _rows: Array = [] # [Name, Punkte, Farbe, selbst, Schaden, bereit]
	var _y: Dictionary = {}
	var _points: Dictionary = {}
	const TOP := 6.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func row_height() -> float:
		return 27.0 if _rows.size() <= 8 else 21.0

	func set_rows(rows: Array) -> void:
		_rows = rows
		size.y = rows.size() * row_height() + TOP * 2.0

	func _process(delta: float) -> void:
		for i in _rows.size():
			var key: String = _rows[i][0]
			_y[key] = lerpf(_y.get(key, float(i)), i, 1.0 - exp(-7.0 * delta))
			_points[key] = lerpf(_points.get(key, 0.0), _rows[i][1], 1.0 - exp(-6.0 * delta))
		queue_redraw()

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		var h := row_height()
		for i in _rows.size():
			var row: Array = _rows[i]
			var y: float = TOP + _y.get(row[0], float(i)) * h
			var small := h < 25.0
			if row[3]:
				draw_style_box(PartyTheme.box(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.55), 1, 6), Rect2(5, y + 1, size.x - 10, h - 2))
			draw_circle(Vector2(18, y + h * 0.5), 6.5, PartyTheme.INK)
			draw_circle(Vector2(18, y + h * 0.5), 5.0, row[2])
			Draw.text(self, Vector2(31, y + h * 0.5 + 5), row[0], 13 if small else 15, Color.WHITE, size.x - 96)
			if row[5]: # bereit
				var at := Vector2(size.x - 54, y + h * 0.5)
				draw_polyline(PackedVector2Array([at + Vector2(-6, 0), at + Vector2(-2, 5), at + Vector2(6, -5)]), GREEN, 3.0, true)
			Draw.title(self, Vector2(size.x - 44, y + h * 0.5 + 6), str(roundi(_points.get(row[0], 0.0))), 15 if small else 18, PartyTheme.GOLD, 32, HORIZONTAL_ALIGNMENT_RIGHT)


class Meter extends Control:
	const ROW := 28.0
	const HEAD := 28.0
	var icons: Dictionary = {}
	## [uid, Typ, Stern, Schaden, lebt noch]
	var _units: Array = []
	var _y: Dictionary = {}
	var _shown: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_units(units: Array) -> void:
		_units = units.duplicate()
		_units.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3] or (a[3] == b[3] and a[0] < b[0]))
		size.y = HEAD + _units.size() * ROW + 6.0

	func reset() -> void:
		_y.clear()
		_shown.clear()

	func _process(delta: float) -> void:
		for i in _units.size():
			var uid: int = _units[i][0]
			_y[uid] = lerpf(_y.get(uid, float(i)), i, 1.0 - exp(-8.0 * delta))
			_shown[uid] = lerpf(_shown.get(uid, 0.0), _units[i][3], 1.0 - exp(-9.0 * delta))
		queue_redraw()

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		Draw.title(self, Vector2(12, 21), Loc.t("Schaden"), 15, PartyTheme.GOLD)
		var most := 1.0
		for unit: Array in _units:
			most = maxf(most, _shown.get(unit[0], 0.0))
		for i in _units.size():
			var unit: Array = _units[i]
			var y: float = HEAD + _y.get(unit[0], float(i)) * ROW
			var fade := 1.0 if unit[4] else 0.45
			var value: float = _shown.get(unit[0], 0.0)
			Draw.icon(self, icons.get(unit[1]), Vector2(22, y + ROW * 0.5), 25.0, Color(1, 1, 1, fade))
			var bar := Rect2(40, y + 6, size.x - 52, ROW - 12)
			draw_style_box(PartyTheme.box(Color(PartyTheme.INK, 0.7), Color.TRANSPARENT, 0, 6), bar)
			var color: Color = Rules.def_of(unit[1]).color
			bar.size.x = maxf(8.0, bar.size.x * value / most)
			draw_style_box(PartyTheme.box(Color(color, fade), Color(color.lightened(0.35), fade), 1, 6), bar)
			Draw.text(self, Vector2(40, y + ROW * 0.5 + 5), str(roundi(value)), 13, Color(1, 1, 1, fade), size.x - 60, HORIZONTAL_ALIGNMENT_RIGHT)


class Versus extends Control:
	const TIME := 1.9
	var icons: Dictionary = {}
	## Je Seite [Name, Farbe, [aktive Banden und Fundstücke als Kennungen]]
	var _sides: Array = []
	var _time := TIME

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func open(left: Array, right: Array) -> void:
		_sides = [left, right]
		_time = 0.0
		visible = true

	func _process(delta: float) -> void:
		if not visible:
			return
		_time += delta
		visible = _time < TIME
		queue_redraw()

	func _draw() -> void:
		var come := ease(clampf(_time / 0.35, 0.0, 1.0), 0.25)
		var gone := clampf((_time - TIME + 0.3) / 0.3, 0.0, 1.0)
		var middle := size.x * 0.5
		for side in 2:
			var way := -1.0 if side == 0 else 1.0
			var shift := way * ((1.0 - come) + gone * gone) * (middle + 60.0)
			var data: Array = _sides[side]
			var color: Color = data[1]
			var a := Vector2(-40.0 if side == 0 else middle + 18.0, 0.0)
			var w := middle + 22.0
			var slant := 34.0
			var shape := PackedVector2Array([a, a + Vector2(w, 0), a + Vector2(w - slant, size.y), a + Vector2(-slant, size.y)])
			for i in shape.size():
				shape[i].x += shift
			draw_colored_polygon(shape, Color(color.darkened(0.45), 0.93))
			for y: float in [0.0, size.y - 5.0]:
				draw_rect(Rect2(a.x + shift - slant, y, w + slant, 5.0), Color(color.lightened(0.2), 0.95))
			var inner := middle - 110.0
			var x := (30.0 if side == 0 else middle + 80.0) + shift
			var align := HORIZONTAL_ALIGNMENT_RIGHT if side == 0 else HORIZONTAL_ALIGNMENT_LEFT
			Draw.title(self, Vector2(x, 48), data[0], Draw.fit(data[0], 38, inner), Color.WHITE, inner, align)
			var marks: Array = data[2]
			for i in marks.size():
				var at := Vector2(x + (inner - 18.0 - i * 40.0 if side == 0 else 18.0 + i * 40.0), 80)
				Draw.icon(self, icons.get(marks[i]), at, 34.0)
		var pop := clampf((_time - 0.25) / 0.25, 0.0, 1.0)
		if pop > 0.0 and gone < 1.0:
			var k := (1.0 + (1.0 - pop) * 1.8) * (1.0 - gone)
			draw_set_transform(Vector2(middle, size.y * 0.5), -0.08, Vector2.ONE * k)
			draw_circle(Vector2.ZERO, 46.0, PartyTheme.INK)
			draw_circle(Vector2.ZERO, 41.0, PartyTheme.GOLD)
			draw_circle(Vector2.ZERO, 35.0, Color(0.25, 0.12, 0.42))
			Draw.title(self, Vector2(-40, 14), "VS", 38, Color.WHITE, 80, HORIZONTAL_ALIGNMENT_CENTER)
			draw_set_transform(Vector2.ZERO)
