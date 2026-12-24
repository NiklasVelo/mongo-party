extends CenterContainer
## Fenster „Credits und Lizenzen“ (aus den Einstellungen): erst die Namensnennungen, auf der zweiten Seite die
## vollen Lizenztexte. Die Angaben selbst stehen in core/credits.gd, dieselben wie in der Datei neben dem Spiel.
## Hoch/runter, Bild auf/ab, Pos1/Ende und der linke Stick blättern, links/rechts wechselt den Knopf;
## am Controller drückt A den Knopf und B schließt.
## Schließen gibt closed, danach zeigt sich der Aufrufer wieder.

signal closed

const Credits := preload("res://core/credits.gd")
const TEXT_WIDTH := 800.0
## Passt mit Überschrift und Knöpfen in 720 Zeilen, weniger hat die Oberfläche in keinem Fenster (project.godot)
const LIST_HEIGHT := 500.0
const SCROLL_SPEED := 700.0

var _scroll: ScrollContainer
var _names: VBoxContainer
var _texts: VBoxContainer # entsteht erst beim ersten Aufschlagen, das sind viele Seiten
var _switch: Button
## Rest unter einem Pixel, sonst stünde das Blättern bei hoher Bildrate
var _scroll_rest := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	PartyTheme.make_glass(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(PartyTheme.behind(dim, self))
	var panel := PanelContainer.new()
	PartyTheme.window(panel)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Credits und Lizenzen"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 32)
	box.add_child(title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.y = LIST_HEIGHT
	box.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	_names = _page(Credits.ENTRIES, false)
	pages.add_child(_names)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_switch = Button.new()
	_switch.text = "Lizenztexte"
	_switch.pressed.connect(_switch_page)
	row.add_child(_switch)
	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	row.add_child(close)
	for button: Button in [_switch, close]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Hoch/runter blättert; ohne das spränge der Fokus auf Knöpfe hinter dem Fenster
		button.focus_neighbor_top = ^"."
		button.focus_neighbor_bottom = ^"."
	_switch.focus_neighbor_left = ^"."
	close.focus_neighbor_right = ^"."
	_switch.focus_previous = _switch.get_path_to(close)
	close.focus_next = close.get_path_to(_switch)
	close.grab_focus.call_deferred()


## Eine Beschriftung je Abschnitt: Was nicht im Bild ist, kostet so auch nichts. raw: Wortlaut, nie übersetzen.
func _page(entries: Array, raw: bool) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	for entry: Array in entries:
		var head := Label.new()
		head.text = entry[0]
		head.add_theme_font_size_override("font_size", 19)
		head.modulate = Color(0.8, 0.85, 1.0)
		page.add_child(head)
		var text := Label.new()
		if raw:
			Loc.raw(text)
		text.text = entry[1]
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
		text.add_theme_font_size_override("font_size", 14)
		page.add_child(text)
	return page


func _switch_page() -> void:
	if _texts == null:
		_texts = _page(Credits.license_texts(), true)
		_texts.visible = false
		_names.add_sibling(_texts)
	_names.visible = not _names.visible
	_texts.visible = not _names.visible
	_switch.text = "Lizenztexte" if _names.visible else "Zurück"
	_scroll.scroll_vertical = 0


func _process(delta: float) -> void:
	var direction := Input.get_axis("ui_up", "ui_down")
	if direction == 0.0:
		_scroll_rest = 0.0
		return
	_scroll_rest += direction * SCROLL_SPEED * delta
	var pixels := int(_scroll_rest)
	_scroll_rest -= pixels
	_scroll.scroll_vertical += pixels


func _unhandled_input(event: InputEvent) -> void:
	var page := int(_scroll.size.y * 0.9)
	# Godots ui_accept und ui_cancel kennen A und B am Controller nicht
	var pad := event as InputEventJoypadButton
	if event.is_action_pressed("ui_cancel") or (pad and pad.pressed and pad.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_close()
	elif pad and pad.pressed and pad.button_index == JOY_BUTTON_A:
		get_viewport().set_input_as_handled()
		var focused := get_viewport().gui_get_focus_owner() as Button
		if focused and is_ancestor_of(focused):
			focused.pressed.emit()
	elif event.is_action_pressed("ui_page_down", true):
		_scroll.scroll_vertical += page
	elif event.is_action_pressed("ui_page_up", true):
		_scroll.scroll_vertical -= page
	elif event.is_action_pressed("ui_home"):
		_scroll.scroll_vertical = 0
	elif event.is_action_pressed("ui_end"):
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _close() -> void:
	closed.emit()
	queue_free()
