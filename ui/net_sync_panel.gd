extends CenterContainer
## Fenster „Netz-Sync“ im Pausenmenü, nur für den Spielleiter (Tickets 1997 und 2099).
## Schaltet für die Minispiele mit Vorhersage (RemoteMotion.GAMES), wie fremde Spieler
## abgespielt werden: an/aus, Modus, Verzögerung, Horizont, Glättung, Messwerte. Zeigt den
## Standard des Minispiels (RemoteMotion.DEFAULT_MODES), „Standard“ stellt ihn wieder her. Jede
## Änderung gilt sofort, auch mitten in der Runde: Der Server verteilt sie an alle
## (GameManager.request_set_net_sync). „Aus“ ist das Verhalten von vor der Vorhersage.

signal closed

const RemoteMotion := preload("res://core/remote_motion.gd")
## Höchstens so oft (s) geht eine Änderung an den Server (Schieberegler)
const SEND_INTERVAL := 0.15

var _game := ""
var _draft: Dictionary = {}
var _dirty := false
var _send_timer := 0.0
var _updating := false
var _game_select: OptionButton
var _on: CheckButton
var _mode: OptionButton
var _sliders: Dictionary = {} # Schlüssel -> [HSlider, Label]
var _debug: CheckButton
var _raw: CheckButton
var _raw_label: Label
var _hint: Label
var _default_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17, 1.0)
	style.set_corner_radius_all(10)
	style.border_color = Color(1, 1, 1, 0.12)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := Label.new()
	title.text = "Netz-Sync"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	var info := Label.new()
	info.text = "Wie fremde Spieler gezeigt werden (Vorhersage gegen den Ping).\nGilt sofort für alle. Ohne „An“ wie früher ohne Vorhersage."
	info.modulate = Color(0.75, 0.75, 0.75)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_game_select = OptionButton.new()
	for name: String in RemoteMotion.GAME_NAMES:
		_game_select.add_item(name)
	_game_select.item_selected.connect(func(index: int) -> void:
		_game = RemoteMotion.GAMES[index]
		_refresh())
	_add_row(grid, "Minispiel", _game_select)
	_default_label = Label.new()
	_default_label.modulate = Color(0.75, 0.75, 0.75)
	_add_row(grid, "Standard", _default_label)
	_on = CheckButton.new()
	_on.text = "An"
	_on.toggled.connect(func(value: bool) -> void: _set_value("on", value))
	_add_row(grid, "Vorhersage", _on)
	_mode = OptionButton.new()
	for i in range(1, RemoteMotion.MODE_NAMES.size()):
		_mode.add_item(RemoteMotion.MODE_NAMES[i], i)
	_mode.item_selected.connect(func(index: int) -> void:
		var mode := _mode.get_item_id(index)
		_set_value("mode", mode)
		# Passende Verzögerung zum Modus vorschlagen
		_set_value("delay", RemoteMotion.MODE_DELAY[mode])
		_refresh())
	_add_row(grid, "Modus", _mode)
	_add_slider(grid, "delay", "Verzögerung", RemoteMotion.DELAY_RANGE, 0.01, "ms",
			"Wie weit hinter dem neuesten Paket gezeigt wird. Unter 0: so weit vorausrechnen.")
	_add_slider(grid, "horizon", "Horizont", RemoteMotion.HORIZON_RANGE, 0.01, "ms",
			"So weit wird höchstens vorausgerechnet, wenn Pakete fehlen.")
	_add_slider(grid, "smoothing", "Glättung", RemoteMotion.SMOOTHING_RANGE, 1.0, "",
			"Wie schnell Korrekturen abgebaut werden (1/s). 0 = sofort springen.")
	_debug = CheckButton.new()
	_debug.text = "Messwerte und Geister"
	_debug.toggled.connect(func(value: bool) -> void: _set_value("debug", value))
	_add_row(grid, "Anzeige", _debug)
	_raw = CheckButton.new()
	_raw.text = "Rohwerte"
	_raw.tooltip_text = "Server prüft Berührungen mit den neuesten Positionen statt den gepufferten."
	_raw.toggled.connect(func(value: bool) -> void: _set_value("raw_server", value))
	_raw_label = _add_row(grid, "Server misst", _raw)
	_hint = Label.new()
	_hint.modulate = Color(1.0, 0.7, 0.5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	var reset := Button.new()
	reset.text = "Standard"
	reset.tooltip_text = "Einstellung dieses Minispiels auf den Standard zurücksetzen"
	reset.pressed.connect(func() -> void:
		_draft[_game] = RemoteMotion.game_defaults(_game)
		_dirty = true
		_refresh())
	buttons.add_child(reset)
	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	buttons.add_child(close)
	close.grab_focus.call_deferred()
	# Laufendes Minispiel vorwählen
	_game = RemoteMotion.GAMES[0]
	var current := RemoteMotion.GAMES.find(GameManager.minigame_id)
	if current >= 0:
		_game = RemoteMotion.GAMES[current]
	_game_select.selected = RemoteMotion.GAMES.find(_game)
	_draft = RemoteMotion.config.duplicate(true)
	GameManager.net_sync_changed.connect(_on_config_changed)
	NetworkManager.players_changed.connect(_refresh)
	_refresh()


func _add_row(grid: GridContainer, title: String, control: Control) -> Label:
	var label := Label.new()
	label.text = title
	grid.add_child(label)
	control.custom_minimum_size = Vector2(240, 0)
	grid.add_child(control)
	grid.add_child(Control.new())
	return label


func _add_slider(grid: GridContainer, key: String, title: String, range_: Vector2, step: float, unit: String,
		tooltip: String) -> void:
	var label := Label.new()
	label.text = title
	label.tooltip_text = tooltip
	grid.add_child(label)
	var slider := HSlider.new()
	slider.min_value = range_.x
	slider.max_value = range_.y
	slider.step = step
	slider.tooltip_text = tooltip
	slider.custom_minimum_size = Vector2(240, 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size = Vector2(70, 0)
	grid.add_child(value)
	slider.value_changed.connect(func(v: float) -> void:
		value.text = _format(v, unit)
		_set_value(key, v))
	_sliders[key] = [slider, value, unit]


static func _format(v: float, unit: String) -> String:
	return "%d ms" % roundi(v * 1000.0) if unit == "ms" else "%.0f" % v


func _set_value(key: String, value: Variant) -> void:
	if _updating:
		return
	_draft[_game][key] = value
	_dirty = true
	_refresh()


func _process(delta: float) -> void:
	_send_timer -= delta
	if _dirty and _send_timer <= 0.0 and NetworkManager.is_local_leader():
		_send_timer = SEND_INTERVAL
		_dirty = false
		GameManager.request_set_net_sync(_draft.duplicate(true))


func _on_config_changed() -> void:
	if not _dirty:
		_draft = RemoteMotion.config.duplicate(true)
		_refresh()


func _refresh() -> void:
	if _draft.is_empty():
		return
	_updating = true
	var leader := NetworkManager.is_local_leader()
	var s: Dictionary = _draft[_game]
	_default_label.text = RemoteMotion.default_mode_name(_game)
	_on.button_pressed = s["on"]
	_mode.select(_mode.get_item_index(s["mode"]) if s["mode"] != RemoteMotion.Mode.OFF else 0)
	for key: String in _sliders:
		var slider: HSlider = _sliders[key][0]
		slider.value = s[key]
		(_sliders[key][1] as Label).text = _format(s[key], _sliders[key][2])
		slider.editable = leader and s["on"]
	_debug.button_pressed = s["debug"]
	_raw.visible = s.has("raw_server")
	_raw_label.visible = _raw.visible
	_raw.button_pressed = s.get("raw_server", false)
	_on.disabled = not leader
	_mode.disabled = not leader or not s["on"]
	_debug.disabled = not leader
	_raw.disabled = not leader
	_hint.text = "" if leader else "Nur der Spielleiter kann hier etwas ändern."
	_updating = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if _dirty and NetworkManager.is_local_leader():
		GameManager.request_set_net_sync(_draft.duplicate(true))
	closed.emit()
	queue_free()
