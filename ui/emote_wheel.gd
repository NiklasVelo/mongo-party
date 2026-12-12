extends CanvasLayer
## Emote-Rad: T öffnet es (bei mehr als acht Emotes blättert T weiter), 1 bis 8 oder ein Klick
## löst ein Emote aus. Die Zifferntasten gehen auch ohne offenes Rad.
##
## Während ein Minispiel läuft (nur wo info.emotes_while_playing), ist das Rad klein in der
## Ecke, nicht anklickbar und fasst die Maus nicht an: Steuerung und Kamera bleiben frei.

const CmdLine := preload("res://core/cmdline.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")

const GROUP := &"emote_wheel"
const PER_PAGE := 8
const RADIUS := 185.0
const BUTTON_SIZE := 116.0
## Im laufenden Minispiel schließt sich das Rad von selbst.
const PLAYING_CLOSE_TIME := 4.0

var _wheel: Control
var _hint: Label
var _page := 0
var _close_timer := 0.0


func _ready() -> void:
	layer = 50 # über den Screens, unter der Freischalt-Meldung
	add_to_group(GROUP)
	_wheel = Control.new()
	_wheel.visible = false
	add_child(_wheel)
	_hint = Label.new()
	_hint.text = Keybinds.fill("{emote_menu}: Emotes")
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.visible = false
	GameManager.state_changed.connect(_on_state_changed)
	NetworkManager.players_changed.connect(_on_state_changed)
	NetworkManager.disconnected.connect(func(_reason: String) -> void: _on_state_changed())
	if CmdLine.has_flag("auto-emote"):
		_start_auto_emote()


func _process(delta: float) -> void:
	if _wheel.visible and _is_playing():
		_close_timer -= delta
		if _close_timer <= 0.0 or not _is_allowed(): # auch, wenn das Minispiel es mittendrin sperrt
			close()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if field and field.is_editing():
		return # tippt gerade, z. B. die Rundenzahl
	if _wheel.visible and event.is_action_pressed("ui_cancel"):
		close()
	elif not _is_allowed():
		return
	elif event.is_action_pressed("emote_menu"):
		toggle()
	else:
		var key := event as InputEventKey
		if key == null or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
			return
		var number := key.physical_keycode - KEY_1
		if number < 0 or number >= PER_PAGE or not _choose(number):
			return
	get_viewport().set_input_as_handled()


## Öffnen, weiterblättern oder (nach der letzten Seite) schließen.
func toggle() -> void:
	if not _is_allowed():
		return
	if not _wheel.visible:
		_page = 0
	elif (_page + 1) * PER_PAGE < EmoteRegistry.all().size():
		_page += 1
	else:
		close()
		return
	_build()
	_wheel.visible = true
	_close_timer = PLAYING_CLOSE_TIME


func close() -> void:
	_wheel.visible = false
	_page = 0


func is_open() -> bool:
	return _wheel.visible


## Emote Nr. index der aktuellen Seite auslösen. false = diesen Platz gibt es nicht.
func _choose(index: int) -> bool:
	var emotes := EmoteRegistry.all()
	var i := _page * PER_PAGE + index
	if i >= emotes.size():
		return false
	NetworkManager.request_emote(emotes[i].id)
	close()
	return true


func _is_allowed() -> bool:
	return NetworkManager.has_joined() and not GameManager.local_menu_open \
			and GameManager.emotes_allowed(NetworkManager.local_id())


func _is_playing() -> bool:
	return GameManager.phase == GameManager.Phase.PLAYING


func _on_state_changed() -> void:
	if _wheel.visible and not _is_allowed():
		close()
	elif _wheel.visible:
		_build()
	# In der Lobby gibt es einen Knopf, im Minispiel steht die Taste im Ladescreen.
	_hint.visible = _is_allowed() and not _is_playing() and not GameManager.is_in_lobby()


func _build() -> void:
	for child in _wheel.get_children():
		child.queue_free()
	var playing := _is_playing()
	_wheel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT if playing else Control.PRESET_CENTER)
	_wheel.scale = Vector2.ONE * (0.6 if playing else 1.0)
	if playing:
		_wheel.position -= Vector2.ONE * (RADIUS + BUTTON_SIZE / 2.0 + 20.0) * 0.6
	_wheel.modulate.a = 0.85 if playing else 1.0
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var emotes := EmoteRegistry.all().slice(_page * PER_PAGE, (_page + 1) * PER_PAGE)
	for i in emotes.size():
		var button := _make_button(emotes[i], i, playing)
		var dir := Vector2.UP.rotated(TAU * i / emotes.size())
		button.position = dir * RADIUS - button.size / 2.0
		_wheel.add_child(button)
	var middle := Label.new()
	var more := (_page + 1) * PER_PAGE < EmoteRegistry.all().size()
	middle.text = "Emotes\n%s" % Keybinds.fill("{emote_menu}: weitere" if more else "{emote_menu}: schließen")
	middle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	middle.add_theme_font_size_override("font_size", 20)
	middle.add_theme_constant_override("outline_size", 8)
	middle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size = Vector2(160, 60)
	middle.position = -middle.size / 2.0
	_wheel.add_child(middle)


func _make_button(emote: Emote, index: int, playing: bool) -> Button:
	var button := Button.new()
	button.text = "%d\n%s" % [index + 1, emote.title]
	button.size = Vector2.ONE * BUTTON_SIZE
	button.clip_text = true
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.add_theme_font_size_override("font_size", 17)
	# Ohne Fokus, sonst würde die Leertaste (Springen) das Emote auslösen
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE if playing else Control.MOUSE_FILTER_STOP
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.45, 0.2, 0.7, 0.97) if state != "normal" else Color(0.16, 0.07, 0.28, 0.94)
		style.border_color = Color(1.0, 0.82, 0.2)
		style.set_border_width_all(3)
		style.set_corner_radius_all(int(BUTTON_SIZE / 2.0))
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(_choose.bind(index))
	return button


## Nur zum Testen: --auto-emote [KENNUNG] löst alle 2 s ein Emote aus und schreibt jedes
## empfangene ins Log.
func _start_auto_emote() -> void:
	NetworkManager.emote_played.connect(func(id: int, emote_id: String) -> void:
		NetworkManager.log_info("Emote von %s: %s" % [NetworkManager.get_player_name(id), emote_id]))
	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		var emote: Emote = EmoteRegistry.all().pick_random()
		if _is_allowed() and emote:
			NetworkManager.request_emote(CmdLine.get_value("auto-emote", emote.id)))
	add_child(timer)
