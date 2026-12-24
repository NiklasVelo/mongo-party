extends CenterContainer
## Fenster „Tastenbelegung“ (aus dem Einstellungsfenster): je Aktion zwei Belegungen.
## Klick auf eine Belegung, dann neue Taste oder Maustaste drücken. Esc bricht ab,
## Entf löscht die Belegung. Hat eine andere Aktion die Taste schon, tauschen beide.
## Gespeichert wird beim Schließen (Keybinds.save()).

signal closed

const MenuPad := preload("res://ui/menu_pad.gd")
const WAIT_TEXT := "… Taste drücken …" # loc
const CLASH_COLOR := Color(1.0, 0.55, 0.45)
const NORMAL_COLOR := Color(1, 1, 1)
const HINT_COLOR := Color(0.8, 0.9, 1.0)

## Aktion -> { "label": Label, "buttons": Array[Button] }
var _rows: Dictionary = {}
## Wartet auf eine Taste: { "action": StringName, "slot": int } oder leer
var _waiting: Dictionary = {}
var _status: Label
var _reset: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	MenuPad.window(self)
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
	title.text = "Tastenbelegung"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 32)
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Klick auf eine Belegung, dann die neue Taste oder Maustaste drücken.\nEsc bricht ab, Entf löscht die Belegung."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = HINT_COLOR
	box.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 400)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var grid: GridContainer = null
	var section := ""
	for entry: Dictionary in Keybinds.ACTIONS:
		if entry["section"] != section:
			section = entry["section"]
			list.add_child(_section(section))
			grid = GridContainer.new()
			grid.columns = 1 + Keybinds.SLOTS
			grid.add_theme_constant_override("h_separation", 14)
			grid.add_theme_constant_override("v_separation", 6)
			list.add_child(grid)
		var label := Label.new()
		label.text = entry["name"]
		label.custom_minimum_size = Vector2(220, 0)
		grid.add_child(label)
		var buttons: Array[Button] = []
		for slot in Keybinds.SLOTS:
			var button := Button.new()
			button.custom_minimum_size = Vector2(170, 0)
			button.tooltip_text = "Klicken und neue Taste drücken (Esc: abbrechen, Entf: löschen)"
			button.pressed.connect(_start_waiting.bind(entry["id"], slot))
			grid.add_child(button)
			buttons.append(button)
		_rows[entry["id"]] = { "label": label, "buttons": buttons }
	var fixed := Label.new()
	fixed.text = "Fest: Esc Menü · F11 Vollbild · 1 bis 8 Emotes bzw. Plätze · Tab Inventar"
	fixed.modulate = Color(1, 1, 1, 0.55)
	fixed.add_theme_font_size_override("font_size", 14)
	list.add_child(fixed)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(0, 24)
	box.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_reset = Button.new()
	_reset.text = "Auf Standard zurücksetzen"
	_reset.pressed.connect(func() -> void:
		_stop_waiting()
		Keybinds.reset_all()
		_show_status("Alle Tasten sind wieder wie am Anfang.")
		_refresh())
	row.add_child(_reset)
	var close := Button.new()
	close.text = "Fertig"
	close.custom_minimum_size = Vector2(120, 0)
	close.pressed.connect(_close)
	row.add_child(close)
	close.grab_focus.call_deferred()
	_refresh()


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 19)
	label.modulate = Color(0.8, 0.85, 1.0)
	return label


func _refresh() -> void:
	for action: StringName in _rows:
		var row: Dictionary = _rows[action]
		var events := Keybinds.get_events(action)
		var clashes := Keybinds.clashes(action)
		var empty := events.all(func(e: InputEvent) -> bool: return e == null)
		var label: Label = row["label"]
		label.add_theme_color_override("font_color", CLASH_COLOR if empty or not clashes.is_empty() else NORMAL_COLOR)
		label.tooltip_text = "Nicht belegt" if empty else \
				(tr("Gleiche Taste wie: %s") % ", ".join(clashes.map(tr)) if not clashes.is_empty() else "")
		for slot in Keybinds.SLOTS:
			var button: Button = row["buttons"][slot]
			var waiting: bool = _waiting.get("action") == action and _waiting.get("slot") == slot
			var text := Keybinds.event_name(events[slot])
			button.text = WAIT_TEXT if waiting else (text if text != "" else "–")
	_reset.disabled = Keybinds.is_default()


func _start_waiting(action: StringName, slot: int) -> void:
	_waiting = { "action": action, "slot": slot }
	_show_status(tr("Neue Taste für „%s“ drücken …") % _action_name(action))
	_refresh()


func _stop_waiting() -> void:
	_waiting = {}


## Vor der Oberfläche: Die nächste Taste oder Maustaste ist die neue Belegung.
func _input(event: InputEvent) -> void:
	if _waiting.is_empty():
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		if event.is_pressed() and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and not MenuPad.skips(event):
			_stop_waiting()
			_show_status("Abgebrochen.")
			_refresh()
		return
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	if key == null and button == null:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	var action: StringName = _waiting["action"]
	var slot: int = _waiting["slot"]
	if key and key.physical_keycode == KEY_ESCAPE:
		_stop_waiting()
		_show_status("Abgebrochen.")
	elif key and key.physical_keycode in [KEY_DELETE, KEY_BACKSPACE]:
		_stop_waiting()
		Keybinds.assign(action, slot, null)
		_show_status(tr("Belegung für „%s“ gelöscht.") % _action_name(action))
	else:
		var refusal := Keybinds.refusal(event)
		if refusal != "":
			_show_status(refusal + " " + tr("Andere Taste drücken oder Esc."), true)
			return
		_stop_waiting()
		var changed := Keybinds.assign(action, slot, event)
		var name := Keybinds.event_name(Keybinds.normalized(event))
		if changed.is_empty():
			_show_status("„%s“: %s" % [_action_name(action), name])
		else:
			_show_status(tr("%s war schon „%s“ – getauscht.") % [name, tr("“, „").join(changed.map(tr))], true)
	_refresh()


func _show_status(text: String, warn := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4) if warn else HINT_COLOR)


func _action_name(action: StringName) -> String:
	for entry: Dictionary in Keybinds.ACTIONS:
		if entry["id"] == action:
			return tr(entry["name"])
	return str(action)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Keybinds.save()
	closed.emit()
	queue_free()
