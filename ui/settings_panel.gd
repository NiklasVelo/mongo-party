extends CenterContainer
## Einstellungsfenster (aus Hauptmenü und Pausenmenü): Mausempfindlichkeit je Spielart.
## Änderungen gelten sofort und werden beim Schließen gespeichert.

signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Einstellungen"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Mausempfindlichkeit"
	sub.modulate = Color(0.8, 0.85, 1.0)
	box.add_child(sub)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	box.add_child(grid)
	for kind: String in Settings.MOUSE_KINDS:
		var label := Label.new()
		label.text = Settings.MOUSE_KINDS[kind]
		grid.add_child(label)
		var slider := HSlider.new()
		slider.min_value = Settings.MIN_FACTOR
		slider.max_value = Settings.MAX_FACTOR
		slider.step = 0.05
		slider.value = Settings.mouse(kind)
		slider.custom_minimum_size = Vector2(240, 0)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size = Vector2(54, 0)
		value.text = "%.2f×" % slider.value
		grid.add_child(value)
		slider.value_changed.connect(func(v: float) -> void:
			Settings.set_mouse(kind, v)
			value.text = "%.2f×" % v)
	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
