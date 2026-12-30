extends CanvasLayer
## Emote-Rad: T gedrückt halten öffnet es in der Bildmitte, die Maus zeigt auf ein Emote, beim
## Loslassen von T wird es ausgelöst (Maus in der Mitte = nichts). Mausrad blättert, wenn auf der
## zweiten Seite etwas liegt. 1 bis 8 lösen auch ohne Rad direkt aus (erste Seite).
## Belegt wird das Rad im Spind (CosmeticProgress.get_emote_wheel): nur freigeschaltete Emotes, je Seite
## acht Plätze (ein Stück mit eigenem Emote legt es auf Platz 1, get_active_wheel); leere Plätze bleiben als blasse Felder stehen, damit die Tasten zu den Plätzen passen.
##
## Der Knopf in der Lobby öffnet das Rad zum Klicken: Klick wählt, ESC oder Klick in die Mitte
## schließt. Am Controller öffnet View (PlayStation: Share/Create) das Rad: Stick oder Steuerkreuz zeigen, A löst aus,
## B oder View schließt; das Minispiel bekommt solange nichts vom Controller. Im Minispiel (nur wo info.emotes_while_playing) gibt das Rad die Maus frei, solange
## es offen ist, und fängt sie danach wieder ein.

const CmdLine := preload("res://core/cmdline.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")

const GROUP := &"emote_wheel"
const PER_PAGE := 8
const RADIUS := 185.0
const BUTTON_SIZE := 116.0
## Näher an der Mitte zeigt die Maus auf kein Emote.
const DEAD_ZONE := 60.0

var _wheel: Control
var _hint: Label
var _middle: Label
var _buttons: Array[Button] = []
var _styles: Array[StyleBoxFlat] = [] # [normal, markiert, leer]
var _page := 0
var _hovered := -1
## true = mit T geöffnet (Loslassen wählt), false = per Knopf (Klick wählt).
var _held := false
## Das Rad hat die eingefangene Maus freigegeben und fängt sie beim Schließen wieder ein.
var _released_mouse := false
## Mit dem Controller geöffnet: Die Maus bleibt gefangen.
var _by_pad := false
## Letzte Mausposition aus den Ereignissen (Bildkoordinaten).
var _mouse := Vector2.ZERO


func _ready() -> void:
	layer = 50 # über den Screens, unter der Freischalt-Meldung
	add_to_group(GROUP)
	add_to_group(MenuPad.DEVICE)
	_wheel = Control.new()
	_wheel.visible = false
	_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wheel)
	_wheel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	for state in 2:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.45, 0.2, 0.7, 0.97) if state == 1 else Color(0.16, 0.07, 0.28, 0.94)
		style.border_color = Color(1.0, 0.82, 0.2)
		style.set_border_width_all(6 if state == 1 else 3)
		style.set_corner_radius_all(int(BUTTON_SIZE / 2.0))
		_styles.append(style)
	var empty := _styles[0].duplicate() as StyleBoxFlat
	empty.bg_color.a = 0.45
	empty.border_color = Color(1, 1, 1, 0.25)
	empty.set_border_width_all(2)
	_styles.append(empty)
	_hint = Label.new()
	pad_changed()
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


## Controller übernommen oder weggelegt
func pad_changed() -> void:
	_hint.text = PadPlay.emote_hint("{emote_menu} halten: Emotes", "{emote_menu}: Emotes") # loc


func _exit_tree() -> void:
	if _by_pad:
		MenuPad.wheel_open = false


func _notification(what: int) -> void:
	# Fenster verliert den Fokus: Das Loslassen von T käme nie an.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _wheel and _wheel.visible:
		close()


func _process(_delta: float) -> void:
	if not _wheel.visible:
		return
	if not _is_allowed():
		close()
		return
	var offset := _mouse - _wheel.get_global_transform_with_canvas().origin
	var hovered := -1
	if offset.length() > DEAD_ZONE and not _buttons.is_empty():
		# Gleiche Sektoren um jedes Emote; Emote 0 liegt oben.
		var angle := fposmod(Vector2.UP.angle_to(offset), TAU)
		hovered = int(round(angle / TAU * _buttons.size())) % _buttons.size()
	if hovered != _hovered:
		_hovered = hovered
		for i in _buttons.size():
			var used := _slot_id(i) != ""
			_buttons[i].add_theme_stylebox_override("normal", _styles[(1 if i == hovered else 0) if used else 2])


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != MenuPad.STICK_MOUSE:
		_mouse = event.position
	if MenuPad.skips(event):
		return
	if not _wheel.visible:
		var opener := event as InputEventJoypadButton
		if opener and opener.pressed and opener.button_index == PadPlay.EMOTE_BUTTON and _is_allowed() and not _is_typing():
			_open(false, true) # MenuPad bekommt den Druck trotzdem: Der Controller gilt jetzt als benutzt
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_pad_input(event)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("emote_menu"):
		if _held:
			_choose_hovered()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		# Offenes Rad schluckt Klicks und Mausrad (sonst schießt oder zoomt das Spiel).
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_turn_page(1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_turn_page(-1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _held:
			_choose_hovered()
		get_viewport().set_input_as_handled()


## Offenes Rad am Controller: Stick oder Steuerkreuz zeigen auf ein Emote, A wählt, B schließt, LB/RB blättern.
func _pad_input(event: InputEvent) -> void:
	MenuPad.spend()
	var button := event as InputEventJoypadButton
	var to := Vector2(Input.get_joy_axis(event.device, JOY_AXIS_LEFT_X), Input.get_joy_axis(event.device, JOY_AXIS_LEFT_Y))
	if to.length() < 0.5:
		to = Vector2(int(Input.is_joy_button_pressed(event.device, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(event.device, JOY_BUTTON_DPAD_LEFT)),
				int(Input.is_joy_button_pressed(event.device, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(event.device, JOY_BUTTON_DPAD_UP)))
	if to != Vector2.ZERO: # losgelassen bleibt die Wahl stehen, bis A sie auslöst
		_mouse = _wheel.get_global_transform_with_canvas().origin + to.normalized() * RADIUS
	if button == null or not button.pressed:
		return
	match button.button_index:
		JOY_BUTTON_A:
			_choose_hovered()
		JOY_BUTTON_B, JOY_BUTTON_START, PadPlay.EMOTE_BUTTON:
			close()
		JOY_BUTTON_LEFT_SHOULDER:
			_turn_page(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			_turn_page(1)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _is_typing():
		return # tippt gerade, z. B. die Rundenzahl
	if _wheel.visible and event.is_action_pressed("ui_cancel"):
		close()
	elif not _is_allowed():
		return
	elif event.is_action_pressed("emote_menu"):
		if _wheel.visible:
			close() # z. B. per Knopf geöffnet: T schließt
		else:
			_open(true)
	else:
		var key := event as InputEventKey
		if key == null or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
			return
		var number := key.physical_keycode - KEY_1
		if number < 0 or number >= PER_PAGE or not _choose(number):
			return
	get_viewport().set_input_as_handled()


func _is_typing() -> bool:
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	return field != null and field.is_editing()


## Für den Knopf in der Lobby: öffnen zum Klicken oder schließen.
func toggle() -> void:
	if _wheel.visible:
		close()
	elif _is_allowed():
		_open(false)


func close() -> void:
	_wheel.visible = false
	_page = 0
	_hovered = -1
	if _by_pad:
		_by_pad = false
		MenuPad.wheel_open = false
	if _released_mouse:
		_released_mouse = false
		# Nur, wenn niemand die Maus inzwischen anders gebraucht hat (Menü, Spielende).
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and _is_playing() \
				and not GameManager.local_menu_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open() -> bool:
	return _wheel.visible


func _open(held: bool, by_pad := false) -> void:
	_held = held
	_by_pad = by_pad
	if by_pad:
		MenuPad.wheel_open = true
		_mouse = _wheel.get_global_transform_with_canvas().origin
	_page = 0
	_build()
	_wheel.visible = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not by_pad:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_released_mouse = true
	if held:
		# Maus in die Mitte: Ohne Bewegung ist nichts gewählt.
		_mouse = _wheel.get_global_transform_with_canvas().origin
		get_viewport().warp_mouse(_mouse)


## Seiten mit mindestens einem Emote (die erste immer).
func _page_count() -> int:
	var wheel := CosmeticProgress.get_active_wheel()
	var pages := 1
	for i in wheel.size():
		if wheel[i] != "":
			pages = maxi(pages, i / PER_PAGE + 1)
	return pages


## Kennung auf Platz index der aktuellen Seite ("" = leer).
func _slot_id(index: int) -> String:
	var wheel := CosmeticProgress.get_active_wheel()
	var i := _page * PER_PAGE + index
	return wheel[i] if i < wheel.size() else ""


func _turn_page(step: int) -> void:
	var pages := _page_count()
	if pages <= 1:
		return
	_page = posmod(_page + step, pages)
	_build()


func _choose_hovered() -> void:
	if _hovered < 0 or not _choose(_hovered):
		close()


## Emote Nr. index der aktuellen Seite auslösen. false = diesen Platz gibt es nicht.
func _choose(index: int) -> bool:
	var id := _slot_id(index)
	if id == "":
		return false
	NetworkManager.request_emote(id)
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
	# In der Lobby gibt es einen Knopf, im Minispiel steht die Taste im Ladescreen.
	_hint.visible = _is_allowed() and not _is_playing() and not GameManager.is_in_lobby() \
			and GameManager.phase != GameManager.Phase.AWARDS # dort steht er auf der Bühne (awards_screen.gd)


func _build() -> void:
	for child in _wheel.get_children():
		child.queue_free()
	_buttons.clear()
	_hovered = -1
	_page = mini(_page, _page_count() - 1)
	for i in PER_PAGE:
		var button := _make_button(EmoteRegistry.get_emote(_slot_id(i)), i)
		var dir := Vector2.UP.rotated(TAU * i / PER_PAGE)
		button.position = dir * RADIUS - button.size / 2.0
		_wheel.add_child(button)
		_buttons.append(button)
	_middle = Label.new()
	var lines := ["Emotes"]
	if _page_count() > 1:
		lines.append(tr("%s/%s: Seite %d/%d") % [PadPlay.button_name("LB"), PadPlay.button_name("RB"), _page + 1, _page_count()]
				if _by_pad or MenuPad.pad() >= 0 else tr("Mausrad: Seite %d/%d") % [_page + 1, _page_count()])
	_middle.text = "\n".join(lines)
	_middle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_middle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_middle.add_theme_font_size_override("font_size", 20)
	_middle.add_theme_constant_override("outline_size", 8)
	_middle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_middle.size = Vector2(200, 60)
	_middle.position = -_middle.size / 2.0
	_wheel.add_child(_middle)


## emote null: leerer Platz (im Spind belegen).
func _make_button(emote: Emote, index: int) -> Button:
	var button := Button.new()
	button.text = ("%d\n%s" % [index + 1, tr(emote.title)]) if emote else "%d\n–" % [index + 1]
	if emote and NetworkManager.get_endless_emote(NetworkManager.local_id()) == emote.id:
		button.text = "%d\n%s" % [index + 1, tr("Aufhören")] # läuft endlos: noch einmal wählen beendet es
	button.size = Vector2.ONE * BUTTON_SIZE
	button.clip_text = true
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.add_theme_font_size_override("font_size", 17)
	# Auswahl macht das Rad selbst (Richtung der Maus), die Knöpfe sind nur Anzeige.
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_theme_stylebox_override("normal", _styles[0 if emote else 2])
	if emote == null:
		button.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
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
		# Nur, was auf dem Rad liegt (also freigeschaltet ist); eine Kennung nach --auto-emote hat Vorrang.
		var own := CosmeticProgress.get_active_wheel().filter(func(id: String) -> bool: return id != "")
		if _is_allowed() and not own.is_empty():
			NetworkManager.request_emote(CmdLine.get_value("auto-emote", own.pick_random())))
	add_child(timer)
