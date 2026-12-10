extends CenterContainer
## Kosmetik-Fenster (aus Hauptmenü und Lobby): links die eigene Figur zum Drehen, rechts die
## Stücke nach Platz am Kopf. Freies wird beim Klick angelegt, Gesperrtes nur anprobiert.

const CharacterScene := preload("res://core/character/character.tscn")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")

signal closed

var _slot := "hair"
## Gesperrtes Stück, das gerade anprobiert wird.
var _try_on: Cosmetic = null
var _character: Character
var _list: VBoxContainer
var _count_label: Label
var _hint_label: Label
var _time := 0.0
var _turned := false # Spieler hat selbst gedreht: nicht mehr von allein schwenken


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.custom_minimum_size = get_viewport_rect().size
	add_child(dim)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.17, 1.0)
	style.set_corner_radius_all(10)
	style.border_color = Color(1, 1, 1, 0.12)
	style.set_border_width_all(1)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Kosmetik"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	_count_label = Label.new()
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.modulate = Color(0.75, 0.75, 0.75)
	box.add_child(_count_label)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	box.add_child(columns)
	columns.add_child(_build_preview())

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	right.add_child(tabs)
	var group := ButtonGroup.new()
	for slot in Cosmetic.SLOTS:
		var tab := Button.new()
		tab.text = Cosmetic.SLOT_NAMES[slot]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = slot == _slot
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show_slot.bind(slot))
		tabs.add_child(tab)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	right.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_hint_label = Label.new()
	_hint_label.custom_minimum_size = Vector2(460, 52)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.modulate = Color(0.8, 0.9, 1.0)
	right.add_child(_hint_label)

	var close := Button.new()
	close.text = "Fertig"
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()
	CosmeticProgress.changed.connect(_refresh)
	_refresh()


## Kleine 3D-Bühne mit der eigenen Figur.
func _build_preview() -> Control:
	var view := NativeViewport.new()
	view.custom_minimum_size = Vector2(320, 400)
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.mouse_default_cursor_shape = Control.CURSOR_DRAG
	view.tooltip_text = "Ziehen zum Drehen"
	view.gui_input.connect(_on_preview_input)
	view.viewport.own_world_3d = true
	var stage := Node3D.new()
	view.viewport.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.17, 0.28)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.66)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI - 0.5, 0) # von vorn oben (die Kamera steht bei -Z)
	sun.light_energy = 1.1
	stage.add_child(sun)
	_character = CharacterScene.instantiate()
	_character.set_name_visible(false)
	var my_id := NetworkManager.local_id()
	if NetworkManager.has_joined():
		_character.set_color(NetworkManager.get_player_color(my_id))
	else:
		_character.set_color(Color(0.2, 0.45, 0.95))
	_character.rotation.y = 0.0
	stage.add_child(_character)
	var camera := Camera3D.new()
	camera.fov = 40.0
	camera.position = Vector3(0, 1.75, -3.1)
	camera.rotation = Vector3(-0.1, PI, 0) # Blick nach +Z, leicht nach unten
	camera.current = true
	stage.add_child(camera)
	return view


func _process(delta: float) -> void:
	if not _turned:
		_time += delta
		_character.rotation.y = sin(_time * 0.8) * 0.7


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turned = true
		_character.rotation.y += event.relative.x * 0.012


func _show_slot(slot: String) -> void:
	_slot = slot
	_try_on = null
	_refresh()


func _refresh() -> void:
	var equipped := CosmeticProgress.get_equipped()
	_count_label.text = "%d von %d freigeschaltet" % [CosmeticProgress.unlocked_count(), CosmeticRegistry.all().size()]
	# Fokus merken, damit man mit der Tastatur weiterblättern kann
	var focused := get_viewport().gui_get_focus_owner()
	var focus_id := str(focused.get_meta(&"cosmetic_id")) if focused and focused.has_meta(&"cosmetic_id") else "-"
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var current: String = equipped.get(_slot, "")
	var rows: Array[Control] = [_make_button("", "Nichts", "Ganz ohne", current == "", true)]
	for cosmetic in CosmeticRegistry.all():
		if cosmetic.slot == _slot:
			rows.append(_make_row(cosmetic, current == cosmetic.id))
	for row in rows:
		_list.add_child(row)
		var button: Control = row if row is Button else row.get_child(0) as Control
		if str(button.get_meta(&"cosmetic_id")) == focus_id:
			button.grab_focus()
	var shown := equipped.duplicate()
	if _try_on:
		shown[_try_on.slot] = _try_on.id
		_hint_label.text = "Anprobe, noch gesperrt: %s. %s" % [_try_on.unlock_text(), _try_on.description]
	elif current != "":
		_hint_label.text = CosmeticRegistry.get_cosmetic(current).description
	else:
		_hint_label.text = "Gesperrte Stücke kannst du anprobieren."
	_character.set_cosmetics(shown)


func _make_row(cosmetic: Cosmetic, worn: bool) -> Control:
	if CosmeticProgress.is_unlocked(cosmetic):
		return _make_button(cosmetic.id, cosmetic.title, cosmetic.unlock_text(), worn, true)
	var state := CosmeticProgress.get_progress(cosmetic)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.add_child(_make_button(cosmetic.id, cosmetic.title + "  (gesperrt)",
			"%s: %d von %d" % [cosmetic.unlock_text(), state[0], state[1]], _try_on == cosmetic, false))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 6)
	bar.max_value = state[1]
	bar.value = state[0]
	row.add_child(bar)
	return row


func _make_button(id: String, title: String, line: String, selected: bool, unlocked: bool) -> Button:
	var button := Button.new()
	button.set_meta(&"cosmetic_id", id)
	button.text = "%s%s\n%s" % ["✔ " if selected and unlocked else "", title, line]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.button_pressed = selected
	button.modulate = Color.WHITE if unlocked else Color(0.75, 0.75, 0.8)
	button.pressed.connect(_on_pressed.bind(id))
	return button


func _on_pressed(id: String) -> void:
	var cosmetic := CosmeticRegistry.get_cosmetic(id) if id != "" else null
	if cosmetic and not CosmeticProgress.is_unlocked(cosmetic):
		_try_on = cosmetic
		_refresh.call_deferred()
		return
	_try_on = null
	# Aufgeschoben: _refresh baut die Liste neu, in der dieser Knopf gerade steckt
	CosmeticProgress.equip.call_deferred(_slot, id)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
