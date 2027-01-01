extends VBoxContainer
## Kleine Bildschirmtastatur für ein Textfeld. Zu sehen nur, solange der Controller benutzt wird: Damit lässt sich sonst
## nichts tippen.

const MenuPad := preload("res://ui/menu_pad.gd")
const LETTERS := ["1234567890", "qwertzuiop", "asdfghjklü", "yxcvbnmöäß"]
## Auf Englisch wie auf einer englischen Tastatur, statt der Umlaute das, was in Wörtern vorkommt
const LETTERS_ENGLISH := ["1234567890", "qwertyuiop", "asdfghjkl'", "zxcvbnm,.-"]
## Ohne Ziffern, die stehen schon über den Buchstaben
const SIGNS := ["[]{}`´„“–…", "!?.,:;-_+*", "/\\()=&%$§#", "@€\"'<>|~^°"]
const KEY_SIZE := Vector2(48, 34)

## Solange true, tippt nichts (minigames/shared/pad_typing.gd: der Druck, mit dem man zum Controller greift).
var muted := false

var _edit: LineEdit
var _bottom: HBoxContainer
var _key_size := KEY_SIZE
var _keys: Array[Button] = []
var _upper := false
var _signs := false


func setup(edit: LineEdit, upper := false, key_size := KEY_SIZE) -> void:
	_key_size = key_size
	_edit = edit
	_upper = upper
	add_theme_constant_override("separation", 5)
	for row in 4:
		var line := _line()
		for column in 10:
			var key := _key("", _key_size)
			key.pressed.connect(func() -> void: _type(key.text))
			line.add_child(key)
			_keys.append(key)
	_bottom = _line()
	for entry: Array in [["⇧", _toggle_case], ["!?#", _toggle_signs], ["␣", _type.bind(" ")], ["←", _erase]]:
		add_key(entry[0], entry[1])
	_label_keys()
	visible = MenuPad.using


## Weitere Taste in der untersten Reihe.
func add_key(text: String, action: Callable) -> Button:
	var key := _key(text, Vector2(_key_size.x * 2.0, _key_size.y))
	key.pressed.connect(action)
	_bottom.add_child(key)
	return key


## Von hier ist es zu allen Buchstaben gleich weit.
func middle_key() -> Button:
	return _keys[24]


func _process(_delta: float) -> void:
	visible = MenuPad.using


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _keys.is_empty():
		_label_keys()


func _line() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 5)
	add_child(line)
	return line


func _key(text: String, minimum: Vector2) -> Button:
	var key := Button.new()
	Loc.raw(key)
	key.text = text
	key.custom_minimum_size = minimum
	return key


func _label_keys() -> void:
	var letters := LETTERS if Languages.active() == Languages.ORIGINAL else LETTERS_ENGLISH
	var rows: Array = SIGNS if _signs else letters
	for i in _keys.size():
		var ch: String = rows[i / 10][i % 10]
		_keys[i].text = ch.to_upper() if _upper and ch != "ß" else ch


func _toggle_case() -> void:
	_upper = not _upper
	_label_keys()


func _toggle_signs() -> void:
	_signs = not _signs
	_label_keys()


func _type(text: String) -> void:
	if muted:
		return
	if _edit.max_length == 0 or _edit.text.length() < _edit.max_length:
		_edit.text += text
		_changed()


func _erase() -> void:
	if muted:
		return
	_edit.text = _edit.text.left(-1)
	_changed()


func _changed() -> void:
	_edit.caret_column = _edit.text.length()
	_edit.text_changed.emit(_edit.text)
