extends Control
## Zeichen eines Controller-Knopfs für Hinweise in den Menüs: am PlayStation-Controller Kreuz, Kreis, L1 …, sonst A, B, LB …
## Gezeichnet statt als Schriftzeichen (die Schrift des Spiels kennt ○ und △ nicht). Nur zu sehen, solange der Controller
## benutzt wird; für Maus und Tastatur nimmt es keinen Platz weg.

const MenuPad := preload("res://ui/menu_pad.gd")

## Kennung -> [Beschriftung sonst, Beschriftung am PlayStation-Controller ("" = Symbol)]
const NAMES := {
	&"a": ["A", ""], &"b": ["B", ""], &"lb": ["LB", "L1"], &"rb": ["RB", "R1"], &"lt": ["LT", "L2"], &"rt": ["RT", "R2"],
	&"rs": ["R", "R"], # rechter Stick
}
const HEIGHT := 24.0
const CROSS := Color(0.56, 0.72, 1.0)
const CIRCLE := Color(1.0, 0.5, 0.5)

var _id := &"a"


func _init(id: StringName) -> void:
	_id = id
	custom_minimum_size = Vector2(HEIGHT if NAMES[id][0].length() == 1 else 36.0, HEIGHT)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(MenuPad.DEVICE)
	visible = MenuPad.using


## Hinweis aus Knopf und Text, z. B. [A] Kaufen.
static func hint(id: StringName, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child((load("res://ui/pad_glyph.gd") as GDScript).new(id))
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return row


func pad_changed() -> void:
	visible = MenuPad.using
	queue_redraw()


## Was gerade darauf steht ("" = das PlayStation-Symbol).
func caption() -> String:
	return NAMES[_id][1 if MenuPad.sony else 0]


func _draw() -> void:
	var middle := size / 2.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.04, 0.09)
	box.border_color = Color(1, 1, 1, 0.75)
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(HEIGHT / 2.0) if size.x <= HEIGHT else 7)
	box.anti_aliasing = true
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var text := caption()
	if text == "":
		if _id == &"a":
			for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
				draw_line(middle - corner * 4.5, middle + corner * 4.5, CROSS, 2.5, true)
		else:
			draw_arc(middle, 5.5, 0.0, TAU, 24, CIRCLE, 2.5, true)
		return
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, Vector2(middle.x - width / 2.0, middle.y + 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
