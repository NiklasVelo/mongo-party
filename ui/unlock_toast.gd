extends CanvasLayer
## Kurze Meldung oben rechts: „Freigeschaltet: Zylinder“. Mehrere stapeln sich.
## Den Battle Pass meldet ui/battle_pass_banner.gd.

const SHOW_TIME := 6.0
const TitleFont := preload("res://assets/fonts/LuckiestGuy-Regular.ttf")

var _box: VBoxContainer


func _init() -> void:
	layer = 60
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func show_unlock(title: String, reason: String) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.07, 0.28, 0.95)
	style.border_color = Color(1.0, 0.82, 0.2)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	panel.add_child(lines)
	lines.add_child(_label("Neue Kosmetik freigeschaltet!", 16, Color(1.0, 0.82, 0.2)))
	var name_label := _label(title, 26, Color.WHITE)
	name_label.add_theme_font_override("font", TitleFont)
	lines.add_child(name_label)
	lines.add_child(_label(reason, 14, Color(0.8, 0.8, 0.9)))
	_box.add_child(panel)
	Sfx.play("item", -2.0)
	panel.modulate.a = 0.0
	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.3)
	tween.tween_interval(SHOW_TIME)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
