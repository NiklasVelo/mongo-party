extends CenterContainer
## Einstellungsfenster (aus Hauptmenü und Pausenmenü): Sprache, Steuerung (Eingabegerät), Grafik (Vollbild, VSync, Qualität),
## Lautstärke (gesamt, Musik, Effekte) und Mausempfindlichkeit je Spielart; von hier geht es
## zur Tastenbelegung (keybind_panel.gd) und zu den Credits (credits_panel.gd).
## Änderungen gelten sofort und werden beim Schließen gespeichert.

signal closed

const KeybindPanel := preload("res://ui/keybind_panel.gd")
const AccountSettingsPanel := preload("res://ui/account_settings_panel.gd")
const CreditsPanel := preload("res://ui/credits_panel.gd")
const ModerationPanel := preload("res://ui/moderation_panel.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

var _keys_button: Button
var _language_option: OptionButton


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
	title.text = "Einstellungen"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PartyTheme.make_title(title, 32)
	box.add_child(title)
	box.add_child(_language_row())
	box.add_child(_input_row())
	# Grafik
	box.add_child(_section("Grafik"))
	var gfx := GridContainer.new()
	gfx.columns = 2
	gfx.add_theme_constant_override("h_separation", 14)
	box.add_child(gfx)
	gfx.add_child(_text("Vollbild (auch F11)"))
	var full := CheckButton.new()
	full.button_pressed = Settings.fullscreen
	full.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_all(get_tree()))
	gfx.add_child(full)
	gfx.add_child(_text("VSync"))
	var vsync := CheckButton.new()
	vsync.button_pressed = Settings.vsync
	vsync.toggled.connect(func(on: bool) -> void:
		Settings.vsync = on
		Settings.apply_all(get_tree()))
	gfx.add_child(vsync)
	gfx.add_child(_text("Qualität"))
	var quality := OptionButton.new()
	for name in Settings.QUALITY_NAMES:
		quality.add_item(name)
	quality.selected = Settings.quality
	quality.item_selected.connect(func(index: int) -> void:
		Settings.quality = index
		Settings.apply_all(get_tree()))
	gfx.add_child(quality)
	# Audio
	box.add_child(_section("Audio"))
	var audio := GridContainer.new()
	audio.columns = 3
	audio.add_theme_constant_override("h_separation", 14)
	box.add_child(audio)
	_add_volume(audio, "Gesamt", Settings.volume, func(v: float) -> void: Settings.volume = v)
	_add_volume(audio, "Musik", Settings.music_volume, func(v: float) -> void: Settings.music_volume = v)
	_add_volume(audio, "Effekte", Settings.sfx_volume, func(v: float) -> void: Settings.sfx_volume = v)
	_add_audio_delay(audio)
	# Maus
	box.add_child(_section("Mausempfindlichkeit"))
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var keys := Button.new()
	_keys_button = keys
	keys.text = "Tastenbelegung …"
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.pressed.connect(_open_keybinds)
	row.add_child(keys)
	if Account.enabled() and Account.is_logged_in():
		var account := Button.new()
		account.text = "Konto …"
		account.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		account.pressed.connect(_open_account.bind(account))
		row.add_child(account)
	if NetworkManager.can_moderate: # eigener Server der Serverliste, auch mitten in der Partie
		var players := Button.new()
		players.text = "Spieler …"
		players.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		players.pressed.connect(_open_players.bind(players))
		row.add_child(players)
	var credits := Button.new()
	credits.text = "Credits …"
	credits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	credits.pressed.connect(_open_credits.bind(credits))
	row.add_child(credits)
	var close := Button.new()
	close.text = "Fertig"
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(_close)
	row.add_child(close)
	close.grab_focus.call_deferred()


## Eigene Sprache, wirkt sofort. Unfertige stehen nur da, wenn sie gerade läuft (--lang).
func _language_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := _text("Sprache / Language")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	_language_option = option
	Loc.raw(option) # jede Sprache steht in sich selbst da
	var ids := Languages.choices([Languages.active()])
	for id in ids:
		option.add_item(Languages.get_language_name(id))
	option.select(ids.find(Languages.active()))
	option.item_selected.connect(func(index: int) -> void:
		Settings.language = ids[index]
		Languages.apply(ids[index]))
	row.add_child(option)
	return row


## Eingabegerät, wirkt sofort (ui/menu_pad.gd). Das Fenster bleibt in jeder Stellung mit der Maus bedienbar.
func _input_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := _text("Steuerung")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	option.tooltip_text = "Automatisch: das Gerät, das du zuletzt benutzt hast.\nMaus und Tastatur: Controller werden ignoriert.\nController: gilt in Menüs und wo ein Spiel ihn unterstützt, sonst Maus und Tastatur."
	var ids := Settings.INPUT_DEVICES.keys()
	for id: String in ids:
		option.add_item(Settings.INPUT_DEVICES[id])
	option.select(ids.find(Settings.input_device))
	option.item_selected.connect(func(index: int) -> void:
		Settings.input_device = ids[index]
		MenuPad.apply_choice())
	row.add_child(option)
	return row


## Tastenbelegung statt dieses Fensters zeigen; danach geht es hier weiter.
func _open_keybinds() -> void:
	var panel := KeybindPanel.new()
	visible = false
	panel.closed.connect(func() -> void:
		visible = true
		_keys_button.grab_focus())
	add_sibling(panel)


## Konto-Fenster statt dieses Fensters zeigen; nach Abmelden/Löschen schließt auch dieses.
func _open_account(button: Button) -> void:
	var panel := AccountSettingsPanel.new()
	visible = false
	panel.closed.connect(func() -> void:
		if not Account.is_logged_in():
			_close()
			return
		visible = true
		button.grab_focus())
	add_sibling(panel)


## Spieler verwalten (docs/serverliste.md) statt dieses Fensters zeigen; danach geht es hier weiter.
func _open_players(button: Button) -> void:
	var panel := ModerationPanel.new()
	visible = false
	panel.closed.connect(func() -> void:
		visible = true
		button.grab_focus())
	add_sibling(panel)


## Credits statt dieses Fensters zeigen; danach geht es hier weiter.
func _open_credits(button: Button) -> void:
	var panel := CreditsPanel.new()
	visible = false
	panel.closed.connect(func() -> void:
		visible = true
		button.grab_focus())
	add_sibling(panel)


func _add_volume(grid: GridContainer, title: String, current: float, apply: Callable) -> void:
	grid.add_child(_text(title))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = current
	slider.custom_minimum_size = Vector2(240, 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	var label := _text("%d %%" % roundi(current * 100.0))
	label.custom_minimum_size = Vector2(54, 0)
	grid.add_child(label)
	slider.value_changed.connect(func(v: float) -> void:
		apply.call(v)
		label.text = "%d %%" % roundi(v * 100.0)
		Settings.apply_all(get_tree()))


## Ton-Versatz für Rhythmus-Spiele (Funkkopfhörer geben den Ton verspätet aus).
func _add_audio_delay(grid: GridContainer) -> void:
	grid.add_child(_text("Ton-Versatz"))
	var slider := HSlider.new()
	slider.min_value = Settings.MIN_AUDIO_DELAY
	slider.max_value = Settings.MAX_AUDIO_DELAY
	slider.step = 10
	slider.value = Settings.audio_delay_ms
	slider.tooltip_text = "Höher, wenn der Ton verspätet ankommt, z. B. bei Funkkopfhörern"
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	var label := _text("%d ms" % Settings.audio_delay_ms)
	grid.add_child(label)
	slider.value_changed.connect(func(v: float) -> void:
		Settings.audio_delay_ms = int(v)
		label.text = "%d ms" % Settings.audio_delay_ms)


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 19)
	label.modulate = Color(0.8, 0.85, 1.0)
	return label


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
