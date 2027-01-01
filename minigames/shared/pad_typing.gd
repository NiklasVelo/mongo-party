extends PanelContainer
## Tippen mit dem Controller im Minispiel: Bildschirmtastatur (ui/pad_keyboard.gd) für ein Textfeld, das sonst auf die Tastatur wartet.
## Zu sehen nur, solange getippt werden darf und der Controller gilt. Das Steuerkreuz wählt, A tippt; X löscht, Y ist das Leerzeichen,
## RT oder OK schickt ab wie Enter. Greift der Spieler zur Tastatur, tippt er sofort im Feld weiter.
##
##   var typing := PadTyping.make(feld)      # selbst einhängen und platzieren
##   typing.open(true)                       # statt grab_focus() und edit()
##
## Das Minispiel nimmt PadPlay.make(self, false) und die Namen PadPlay.TYPING.

const MenuPad := preload("res://ui/menu_pad.gd")
const PadKeyboard := preload("res://ui/pad_keyboard.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")

const TRIGGER_ON := 0.5
const TRIGGER_OFF := 0.35
## X gehalten: löscht nach ERASE_DELAY alle ERASE_TIME Sekunden weiter
const ERASE_DELAY := 0.4
const ERASE_TIME := 0.08

var keyboard := PadKeyboard.new()
var ok: Button

var _edit: LineEdit
var _hint := Label.new()
var _open := false
var _trigger := false
var _erasing := false
var _erase_in := 0.0


static func make(edit: LineEdit, key_size := PadKeyboard.KEY_SIZE) -> PanelContainer:
	var panel: PanelContainer = (load("res://minigames/shared/pad_typing.gd") as GDScript).new()
	panel._build(edit, key_size)
	return panel


func _build(edit: LineEdit, key_size: Vector2) -> void:
	_edit = edit
	add_theme_stylebox_override("panel", PartyTheme.box(Color(PartyTheme.NIGHT, 0.95), Color(PartyTheme.VIOLET, 0.6), 2, 14, 10, 8))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	keyboard.setup(edit, false, key_size)
	ok = keyboard.add_key("OK", _submit) # noloc
	MenuPad.first(keyboard.middle_key())
	box.add_child(keyboard)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 13)
	Loc.raw(_hint)
	box.add_child(_hint)
	add_to_group(MenuPad.DEVICE)
	visible = false


func open(on: bool) -> void:
	_open = on
	PadPlay.offer(self, on)
	pad_changed()
	if on and not MenuPad.using:
		_edit.grab_focus()
		_edit.edit() # Fokus allein reicht zum Tippen nicht


## MenuPad: Controller übernommen oder weggelegt.
func pad_changed() -> void:
	var was := visible
	visible = _open and MenuPad.using
	_erasing = false
	if visible and not was: # Der Druck, der sie hervorholt, zeigt sie nur. Gilt, bis alles losgelassen ist
		keyboard.muted = true
	refill_keys()
	if was and _open and not MenuPad.using and _edit.editable: # der erste Tastendruck landet schon im Feld
		_edit.grab_focus()
		_edit.edit()
		_edit.caret_column = _edit.text.length()


func refill_keys() -> void:
	_hint.text = Keybinds.fill(tr("{primary} tippt · {interact} löscht · {reload} Leerzeichen · {aim} schickt ab"))


func _process(delta: float) -> void:
	var pad := MenuPad.pad()
	if keyboard.muted and pad >= 0 and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) < TRIGGER_OFF:
		keyboard.muted = [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_Y].any(func(b: JoyButton) -> bool: return Input.is_joy_button_pressed(pad, b))
	if not _erasing:
		return
	_erasing = _listens() and Input.is_joy_button_pressed(pad, JOY_BUTTON_X)
	_erase_in -= delta
	if _erasing and _erase_in <= 0.0:
		_erase_in = ERASE_TIME
		keyboard._erase()


func _listens() -> bool:
	return visible and not GameManager.local_menu_open and not MenuPad.wheel_open


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if motion and motion.axis == JOY_AXIS_TRIGGER_RIGHT:
		var on := motion.axis_value > (TRIGGER_OFF if _trigger else TRIGGER_ON)
		if on and not _trigger and _listens():
			_submit()
		_trigger = on
		return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed or not _listens():
		return
	if button.button_index == JOY_BUTTON_X:
		keyboard._erase()
		_erasing = true
		_erase_in = ERASE_DELAY
	elif button.button_index == JOY_BUTTON_Y:
		keyboard._type(" ")


func _submit() -> void:
	if _edit.editable and not keyboard.muted:
		_edit.text_submitted.emit(_edit.text)
