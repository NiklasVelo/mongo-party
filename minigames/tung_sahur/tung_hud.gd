extends Control
## Fähigkeiten von Tung Tung Tung Sahur als Ringe unten in der Mitte: Der Jäger sieht Schlagen, Trommeln und
## Werfen, ein Gejagter Boost und Falle, wer raus ist die Durchsage. Hängt an einer Schicht aus dem HudKit, das Minispiel
## ruft jedes Bild show_hunter(), show_runner(), show_ghost() oder show_none() auf.
## Plate: Texttafel im Stil der übrigen Anzeigen, so breit wie ihr Text, leer unsichtbar.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const SLOT := 104.0
const CAPTION := 22.0
const NET := 0 # wie Tung.Trap
const NO_TRAP := -1

const _WOOD := Color(1.0, 0.76, 0.42)
const _ORANGE := Color(1.0, 0.6, 0.22)
const _MINT := Color(0.5, 1.0, 0.8)
const _RED := Color(1.0, 0.45, 0.36)

var swing: HudKit.Ring
var drum: HudKit.Ring
var throw: HudKit.Ring
var boost: HudKit.Ring
var trap: HudKit.Ring
var say: HudKit.Ring

var _hunter_row: Control
var _runner_row: Control
var _ghost_row: Control
var _captions := {} # Ring -> Label
var _trap_kind := -2


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hunter_row = _row()
	_runner_row = _row()
	_ghost_row = _row()
	swing = _slot(_hunter_row, _draw_bat, &"primary", _WOOD, "Schlagen")
	drum = _slot(_hunter_row, _draw_drum, &"drum", _ORANGE, "Trommeln")
	throw = _slot(_hunter_row, _draw_throw, &"aim", _WOOD, "Werfen")
	boost = _slot(_runner_row, &"bolt", &"dash", _MINT, "Boost")
	trap = _slot(_runner_row, _draw_net, &"primary", PartyTheme.GOLD, "")
	say = _slot(_ghost_row, _draw_horn, &"jump", PartyTheme.GOLD, "Durchsage")
	show_none()


func show_none() -> void:
	_hunter_row.hide()
	_runner_row.hide()
	_ghost_row.hide()


## Restzeiten in Sekunden und ihre volle Länge. able: darf gerade handeln (wach, nicht festgesetzt); bat_away: der
## Schläger fliegt noch.
func show_hunter(swing_left: Vector2, drum_left: Vector2, throw_left: Vector2, able: bool, bat_away: bool) -> void:
	_show(_hunter_row)
	swing.set_cooldown(swing_left.x, swing_left.y)
	drum.set_cooldown(drum_left.x, drum_left.y)
	throw.set_cooldown(0.0 if bat_away else throw_left.x, throw_left.y)
	swing.set_enabled(able and not bat_away)
	drum.set_enabled(able)
	throw.set_enabled(able and not bat_away)
	_caption(throw, "Unterwegs" if bat_away else "Werfen")


## kind: getragene Falle (Tung.Trap) oder NO_TRAP.
func show_runner(boost_left: Vector2, kind: int) -> void:
	_show(_runner_row)
	boost.set_cooldown(boost_left.x, boost_left.y)
	if kind == _trap_kind:
		return
	_trap_kind = kind
	trap.set_enabled(kind != NO_TRAP)
	if kind != NO_TRAP: # leer bleibt das letzte Bild grau stehen
		trap.symbol = _draw_net if kind == NET else _draw_jaws
		trap.color = PartyTheme.GOLD if kind == NET else _RED
	trap.touch()
	_caption(trap, "Keine Falle" if kind == NO_TRAP else ("Fangnetz" if kind == NET else "Bärenfalle"))


## Wer raus ist: Restzeit bis zur nächsten Durchsage; able = gerade darf eine kommen.
func show_ghost(say_left: Vector2, able: bool) -> void:
	_show(_ghost_row)
	say.set_cooldown(say_left.x, say_left.y)
	say.set_enabled(able)


func caption_of(ring: HudKit.Ring) -> String:
	return (_captions[ring] as Label).text


func _show(row: Control) -> void:
	_hunter_row.visible = row == _hunter_row
	_runner_row.visible = row == _runner_row
	_ghost_row.visible = row == _ghost_row
	size = row.size # danach richtet die Schicht aus


func _row() -> Control:
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	return row


func _slot(row: Control, symbol: Variant, action: StringName, color: Color, text: String) -> HudKit.Ring:
	var ring := HudKit.Ring.new(symbol, action, color)
	var left := row.size.x
	ring.position = Vector2(left + (SLOT - ring.size.x) / 2.0, CAPTION)
	row.add_child(ring)
	row.size = Vector2(left + SLOT, CAPTION + ring.size.y)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	row.add_child(label)
	label.position = Vector2(left, 0.0)
	label.size = Vector2(SLOT, CAPTION)
	_captions[ring] = label
	return ring


func _caption(ring: HudKit.Ring, text: String) -> void:
	var label: Label = _captions[ring]
	if label.text != text:
		label.text = text


# --- Symbole (Aufruf aus HudKit.Draw.symbol) --------------------------------------------------

static func _shape(node: CanvasItem, points: PackedVector2Array, at: Vector2, radius: float, color: Color) -> void:
	for i in points.size():
		points[i] = at + points[i] * radius
	var edge := points.duplicate()
	edge.append(points[0])
	node.draw_polyline(edge, PartyTheme.INK, maxf(2.0, radius * 0.3))
	node.draw_colored_polygon(points, color)


## Schläger schräg, Schlagfläche rechts oben.
static func _draw_bat(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var points: PackedVector2Array = [Vector2(-0.08, 1.0), Vector2(-0.1, 0.2), Vector2(-0.27, -0.55), Vector2(-0.2, -0.95),
			Vector2(0.0, -1.08), Vector2(0.2, -0.95), Vector2(0.27, -0.55), Vector2(0.1, 0.2), Vector2(0.08, 1.0)]
	for i in points.size():
		points[i] = points[i].rotated(PI / 4.0) * 1.1
	_shape(node, points, at, radius, color)
	node.draw_circle(at + Vector2(0, 1.08).rotated(PI / 4.0) * radius * 1.1, radius * 0.2, color)


## Wie der Schläger, kleiner und mit Fahrtstreifen.
static func _draw_throw(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	for i in 3:
		var from := at + Vector2(-1.05 + i * 0.28, -0.1 + i * 0.5) * radius
		node.draw_line(from, from + Vector2(0.55, -0.55) * radius, Color(color, color.a * 0.6), maxf(2.0, radius * 0.13), true)
	_draw_bat(node, at + Vector2(0.28, -0.22) * radius, radius * 0.75, color)


## Megafon mit Schallwellen.
static func _draw_horn(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	_shape(node, [Vector2(-0.95, -0.28), Vector2(-0.45, -0.3), Vector2(0.3, -0.8), Vector2(0.3, 0.8), Vector2(-0.45, 0.3), Vector2(-0.95, 0.28)],
			at, radius, color)
	node.draw_line(at + Vector2(-0.55, 0.3) * radius, at + Vector2(-0.4, 0.95) * radius, color, radius * 0.24)
	for i in 2:
		node.draw_arc(at + Vector2(0.3, 0) * radius, radius * (0.42 + i * 0.34), -0.7, 0.7, 10, color, maxf(2.0, radius * 0.13), true)


static func _draw_drum(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var body := PackedVector2Array()
	var skin := PackedVector2Array()
	for i in 13: # unten rund, oben gerade
		var a := PI * i / 12.0
		body.append(Vector2(cos(a) * 0.8, 0.6 + sin(a) * 0.3))
	body.append(Vector2(-0.8, -0.1))
	body.append(Vector2(0.8, -0.1))
	_shape(node, body, at, radius, color.darkened(0.25))
	for i in 20:
		var a := TAU * i / 20.0
		skin.append(Vector2(cos(a) * 0.86, -0.1 + sin(a) * 0.32))
	_shape(node, skin, at, radius, color)
	for side: float in [-1.0, 1.0]: # Stöcke
		var tip := at + Vector2(side * 0.18, -0.2) * radius
		var end := at + Vector2(side * 0.95, -1.0) * radius
		node.draw_line(tip, end, PartyTheme.INK, radius * 0.34)
		node.draw_line(tip, end, Color(1, 1, 1, color.a), radius * 0.16)


static func _draw_net(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	node.draw_circle(at, radius, PartyTheme.INK)
	var wide := maxf(1.5, radius * 0.13)
	for i in 3:
		var off := (i - 1) * 0.45
		var half := sqrt(1.0 - off * off) * 0.9
		for turn: float in [PI / 4.0, -PI / 4.0]:
			node.draw_line(at + Vector2(off, -half).rotated(turn) * radius, at + Vector2(off, half).rotated(turn) * radius,
					color, wide, true)
	node.draw_arc(at, radius * 0.92, 0.0, TAU, 28, color, wide * 1.5, true)


## Bärenfalle von vorn: aufgeklappter Bügel mit Zähnen auf einer Platte.
static func _draw_jaws(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var middle := at + Vector2(0, -0.15) * radius
	for dark: bool in [true, false]: # erst der dunkle Rand, dann die Farbe
		var paint := PartyTheme.INK if dark else color
		var extra := radius * 0.16 if dark else 0.0
		node.draw_arc(middle, radius * 0.92, -0.35, PI + 0.35, 24, paint, radius * 0.24 + extra, true)
		node.draw_line(at + Vector2(-0.75, 0.95) * radius, at + Vector2(0.75, 0.95) * radius, paint, radius * 0.22 + extra)
		for i in 5:
			var way := Vector2.from_angle(PI * i / 4.0)
			var side := way.orthogonal() * (radius * 0.2 + extra * 0.4)
			var root := middle + way * radius * 0.86
			node.draw_colored_polygon(PackedVector2Array([root - side, root + side, middle + way * (radius * 0.36 - extra * 0.6)]), paint)


## Texttafel: so breit wie ihr Text, leer unsichtbar.
class Plate extends PanelContainer:
	var label := Label.new()

	func _init(font_size: int, color: Color, border := HudKit.PANEL_BORDER) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := HudKit.Draw.panel(border).duplicate() as StyleBoxFlat
		box.content_margin_left = 14.0
		box.content_margin_right = 14.0
		box.content_margin_top = 5.0
		box.content_margin_bottom = 6.0
		add_theme_stylebox_override("panel", box)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", color)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		hide()

	func write(text: String) -> void:
		visible = text != ""
		if label.text != text:
			label.text = text
			reset_size()
