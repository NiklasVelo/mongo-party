extends CenterContainer
## Fenster „Private Runde“ aus dem Hauptmenü (docs/private-runden.md): eine Runde erstellen und den Einladungscode
## bekommen, oder mit einem Code beitreten. Code, Adresse und Ticket kommen per HTTPS vom Konto-Dienst.
## Mit dem Controller erscheint eine kleine Tastatur, weil sich damit sonst nichts tippen lässt.

const MenuPad := preload("res://ui/menu_pad.gd")
const TitleFont := preload("res://assets/fonts/title_font.tres")

## Zeichen, aus denen Codes bestehen (rounds.py), in fünf Fünferreihen; dazu eine Löschtaste
const KEYS := "BCDFGHJKMNPQRSTVWXYZ3479"
const CODE_LENGTH := 8
## So oft fragt das Spiel nach, während die Runde noch startet, und so lange höchstens (der Dienst bricht vorher ab)
const POLL_SECONDS := 1.0
const START_SECONDS := 75.0
const CARD_WIDTH := 320.0
const ERROR_COLOR := Color(1.0, 0.55, 0.55)

## Zuletzt benutzter Code, steht nach einem Verbindungsabbruch gleich wieder im Feld
static var last_code := ""

var _create_button: Button
var _join_button: Button
var _code_edit: LineEdit
var _own_code: Label
var _copy_button: Button
var _keys: GridContainer
var _status: Label
var _back_button: Button
var _busy := false
## Steigt mit jedem Versuch und beim Abbrechen: Antworten älterer Versuche zählen nicht mehr
var _attempt := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	MenuPad.window(self, _on_back)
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
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	box.add_child(PartyTheme.title("Private Runde", 32))
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	box.add_child(cards)
	cards.add_child(_build_create())
	cards.add_child(_build_join())
	_status = PartyTheme.text("", 17)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(CARD_WIDTH * 2.0, 50)
	box.add_child(_status)
	_back_button = Button.new()
	_back_button.text = "Zurück"
	_back_button.pressed.connect(_on_back)
	box.add_child(_back_button)
	NetworkManager.disconnected.connect(_on_disconnected)
	_set_busy(false)
	_create_button.grab_focus.call_deferred()


func _process(_delta: float) -> void:
	_keys.visible = MenuPad.using


# --- Aufbau -------------------------------------------------------------------------------------------

func _build_create() -> Control:
	var box := _card("Neue Runde", PartyTheme.GOLD)
	var hint := PartyTheme.text("Nur wer deinen Code kennt, kann mitspielen. Du bist Spielleiter.", 16)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var middle := VBoxContainer.new()
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.custom_minimum_size.y = 84
	box.add_child(middle)
	_own_code = PartyTheme.title("", 38, Color.WHITE)
	Loc.raw(_own_code)
	middle.add_child(_own_code)
	_copy_button = copy_button(func() -> String: return _own_code.text)
	middle.add_child(_copy_button)
	_create_button = _gold_button("Runde erstellen")
	_create_button.pressed.connect(create)
	MenuPad.first(_create_button)
	box.add_child(_create_button)
	return box.get_parent()


func _build_join() -> Control:
	var box := _card("Mit Code beitreten", PartyTheme.VIOLET)
	var hint := PartyTheme.text("Den Code bekommst du von dem, der die Runde erstellt hat.", 16)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var middle := VBoxContainer.new()
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.custom_minimum_size.y = 84
	middle.add_theme_constant_override("separation", 8)
	box.add_child(middle)
	_code_edit = LineEdit.new()
	Loc.raw(_code_edit)
	_code_edit.placeholder_text = "XXXX-XXXX" # noloc
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.add_theme_font_override("font", TitleFont)
	_code_edit.add_theme_font_size_override("font_size", 30)
	_code_edit.text = last_code
	_code_edit.text_changed.connect(_on_code_typed)
	_code_edit.text_submitted.connect(func(_t: String) -> void: join(_code_edit.text))
	middle.add_child(_code_edit)
	_keys = GridContainer.new()
	_keys.columns = 5
	_keys.visible = MenuPad.using
	for key: String in KEYS:
		_keys.add_child(_key(key, func() -> void: _type(key)))
	_keys.add_child(_key("←", _erase))
	middle.add_child(_keys)
	_join_button = _gold_button("Beitreten")
	_join_button.pressed.connect(func() -> void: join(_code_edit.text))
	box.add_child(_join_button)
	return box.get_parent()


func _card(title: String, tint: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = CARD_WIDTH
	card.size_flags_vertical = Control.SIZE_FILL
	card.add_theme_stylebox_override("panel", PartyTheme.box(Color(0.16, 0.1, 0.27, 0.9), Color(tint, 0.55), 2, 14, 18, 16))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(PartyTheme.title(title, 24, tint.lightened(0.25)))
	return box


func _gold_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.add_theme_font_size_override("font_size", 20)
	for state: String in ["normal", "hover"]:
		button.add_theme_stylebox_override(state, PartyTheme.box(Color(0.62, 0.4, 0.08) if state == "normal" \
				else Color(0.78, 0.52, 0.12), PartyTheme.GOLD, 2, 10, 12, 8))
	return button


func _key(text: String, action: Callable) -> Button:
	var key := Button.new()
	Loc.raw(key)
	key.text = text
	key.custom_minimum_size = Vector2(52, 30)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.pressed.connect(action)
	return key


## Knopf zum Kopieren, auch in der Lobby. code liefert den Code beim Drücken.
static func copy_button(code: Callable, text := "Code kopieren") -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code.call())
		button.text = "Kopiert!"
		button.get_tree().create_timer(1.5).timeout.connect(func() -> void:
			if is_instance_valid(button):
				button.text = text))
	return button


# --- Code eingeben ------------------------------------------------------------------------------------

## "k7mq 4xpt" -> "K7MQ-4XPT". Verwechseltes (8 statt B …) erkennt der Dienst.
static func format_code(text: String) -> String:
	var clean := _clean(text)
	return clean.left(4) + "-" + clean.substr(4) if clean.length() > 4 else clean


static func _clean(text: String) -> String:
	return RegEx.create_from_string("[^A-Z0-9]").sub(text.to_upper(), "", true).left(CODE_LENGTH)


func _on_code_typed(text: String) -> void:
	var before := _clean(text.left(_code_edit.caret_column)).length()
	_code_edit.text = format_code(text)
	_code_edit.caret_column = before + (1 if before > 4 else 0)


func _type(key: String) -> void:
	_code_edit.text = format_code(_code_edit.text + key)


func _erase() -> void:
	_code_edit.text = format_code(_clean(_code_edit.text).trim_suffix(_clean(_code_edit.text).right(1)))


# --- Ablauf -------------------------------------------------------------------------------------------

func create() -> void:
	if _busy:
		return
	var attempt := _begin("Runde wird erstellt …")
	var r: Dictionary = await Account.create_round()
	if attempt != _attempt:
		return
	if not r.ok:
		_fail(r.message)
		return
	_show_own_code(String(r.data.get("code", "")))
	print("Private Runde erstellt, Code ", _own_code.text) # noloc
	await _enter(_own_code.text, attempt)


func join(code: String) -> void:
	if _busy:
		return
	if _clean(code).length() < CODE_LENGTH:
		_show("Der Code hat 8 Zeichen, zum Beispiel K7MQ-4XPT.", true)
		_code_edit.grab_focus()
		return
	await _enter(code, _begin("Runde wird gesucht …"))


## Beim Dienst Adresse und Ticket holen (warten, solange der Serverprozess startet) und verbinden.
func _enter(code: String, attempt: int) -> void:
	var until := Time.get_ticks_msec() + int(START_SECONDS * 1000.0)
	while true:
		var r: Dictionary = await Account.join_round(code)
		if attempt != _attempt:
			return
		if not r.ok:
			_fail(r.message)
			return
		if r.data.get("state") == "open":
			last_code = String(r.data.get("code", code))
			_show("Verbinde …")
			var err := NetworkManager.join_game(Account.display_name, String(r.data.get("address", "")),
					int(r.data.get("port", 0)), String(r.data.get("ticket", "")), last_code)
			if err != OK:
				_fail(tr("Verbindung konnte nicht aufgebaut werden: %s") % error_string(err))
			return # weiter geht es mit NetworkManager.joined (main.gd) oder disconnected
		if Time.get_ticks_msec() > until:
			_fail("Die Runde konnte nicht gestartet werden. Bitte erstelle eine neue.")
			return
		_show("Die Runde startet, gleich geht es los …")
		await get_tree().create_timer(POLL_SECONDS).timeout
		if attempt != _attempt:
			return


func _begin(text: String) -> int:
	_attempt += 1
	_set_busy(true)
	_show(text)
	return _attempt


func _fail(message: String) -> void:
	_set_busy(false)
	_show_own_code("")
	_show(message, true)


func _show(text: String, is_error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", ERROR_COLOR if is_error else PartyTheme.SOFT)


func _show_own_code(code: String) -> void:
	_own_code.text = code
	_copy_button.visible = code != ""


func _set_busy(busy: bool) -> void:
	_busy = busy
	_create_button.disabled = busy
	_join_button.disabled = busy
	_code_edit.editable = not busy
	for key: Button in _keys.get_children():
		key.disabled = busy
	_back_button.text = "Abbrechen" if busy else "Zurück"
	_copy_button.visible = _own_code.text != ""


func _on_disconnected(reason: String) -> void:
	if _busy:
		_attempt += 1
		_fail(reason if reason != "" else tr("Abgebrochen."))


func _on_back() -> void:
	if not _busy:
		queue_free()
		return
	_attempt += 1
	if NetworkManager.mode != NetworkManager.Mode.OFFLINE:
		NetworkManager.leave()
	_set_busy(false)
	_show_own_code("")
	_show("Abgebrochen.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back()
