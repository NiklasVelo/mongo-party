extends CenterContainer
## Grundgerüst der Fenster rund um die Serverliste (docs/serverliste.md): Rahmen, Titel, Meldungszeile, „Zurück“.
## Ein Fenster darüber öffnet open_over(): Dieses verschwindet so lange, danach liegt der Fokus wieder, wo er war.
## Namen von Servern und Spielern stehen immer in einfachen Labels mit Loc.raw (named()), nie in einem RichTextLabel.

signal closed

const MenuPad := preload("res://ui/menu_pad.gd")
const ERROR_COLOR := Color(1.0, 0.55, 0.55)
const GOOD_COLOR := Color(0.55, 1.0, 0.7)

var box: VBoxContainer
var back: Button
var _status: Label


## In _ready als Erstes. Danach füllt das Fenster box; add_footer() kommt zum Schluss.
func build(title: String, width: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 1 # wie die Münzanzeige (coin_display.gd), sonst ragt sie über den oberen Rand hoher Fenster
	MenuPad.window(self, on_back)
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
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = width
	margin.add_child(box)
	box.add_child(PartyTheme.title(title, 30))


func add_footer() -> void:
	_status = PartyTheme.text("", 16)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 26
	box.add_child(_status)
	back = make_button("Zurück", on_back)
	box.add_child(back)


func say(text: String, is_error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", ERROR_COLOR if is_error else PartyTheme.SOFT)


## Antwort des Dienstes: Fehler zeigen, sonst done (oder nichts). Liefert r.ok.
func check(r: Dictionary, done := "") -> bool:
	if not is_inside_tree():
		return false
	say(done if r.ok else String(r.message), not r.ok)
	return r.ok


func on_back() -> void:
	closed.emit()
	queue_free()


func open_over(window: Control) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	visible = false
	window.connect(&"closed", func() -> void:
		visible = true
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()
		else:
			back.grab_focus())
	add_sibling(window)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		on_back()


# --- Bausteine ----------------------------------------------------------------------------------------

static func make_button(text: String, action: Callable, gold := false) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	if gold:
		for state: String in ["normal", "hover"]:
			button.add_theme_stylebox_override(state, PartyTheme.box(Color(0.62, 0.4, 0.08) if state == "normal" \
					else Color(0.78, 0.52, 0.12), PartyTheme.GOLD, 2, 10, 12, 5))
	return button


## Erst beim zweiten Druck passiert es; dazwischen steht sure auf dem Knopf.
static func make_sure_button(text: String, sure: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(func() -> void:
		if button.text == text:
			button.text = sure
			button.add_theme_color_override("font_color", ERROR_COLOR)
			var wait := button.create_tween() # endet mit dem Knopf
			wait.tween_interval(4.0)
			wait.tween_callback(func() -> void:
				button.text = text
				button.remove_theme_color_override("font_color"))
		else:
			button.text = text
			action.call())
	return button


## Name, den ein Spieler vergeben hat: einzeilig, wird abgeschnitten statt das Fenster zu dehnen.
static func named(text: String, font_size: int, color := Color.WHITE) -> Label:
	var label := PartyTheme.text(text.left(64).replace("\n", " "), font_size, color)
	Loc.raw(label)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func hint(text: String) -> Label:
	var label := PartyTheme.text(text, 15)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Neue Zeile einer Liste, umrahmt. Ihr Rahmen ist row.get_parent().
static func add_row(list: Control) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PartyTheme.box(Color(0.16, 0.1, 0.27, 0.9), Color(PartyTheme.VIOLET, 0.4), 2, 10, 14, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	list.add_child(card)
	return row


## Liste mit Rollbalken, die auch dem Fokus des Controllers folgt.
static func make_list(height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
