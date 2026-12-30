extends VBoxContainer
## Kleine Bildschirmtastatur für ein Textfeld. Zu sehen nur, solange der Controller benutzt wird: Damit lässt sich sonst
## nichts tippen.

const MenuPad := preload("res://ui/menu_pad.gd")
const LETTERS := ["1234567890", "qwertzuiop", "asdfghjklü", "yxcvbnmöäß"]
const SIGNS := ["1234567890", "!?.,:;-_+*", "/\\()=&%$§#", "@€\"'<>|~^°"]
const KEY_SIZE := Vector2(48, 34)

var _edit: LineEdit
var _keys: Array[Button] = []
var _upper := false
var _signs := false


func setup(edit: LineEdit, upper := false) -> void:
	_edit = edit
	_upper = upper
	add_theme_constant_override("separation", 5)
	for row in 4:
		var line := _line()
		for column in 10:
			var key := _key("", KEY_SIZE)
			key.pressed.connect(func() -> void: _type(key.text))
			line.add_child(key)
			_keys.append(key)
	var bottom := _line()
	for entry: Array in [["⇧", _toggle_case], ["!?#", _toggle_signs], ["␣", _type.bind(" ")], ["←", _erase]]:
		var key := _key(entry[0], Vector2(KEY_SIZE.x * 2.0, KEY_SIZE.y))
		key.pressed.connect(entry[1])
		bottom.add_child(key)
	_label_keys()
	visible = MenuPad.using


func _process(_delta: float) -> void:
	visible = MenuPad.using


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
	var rows: Array = SIGNS if _signs else LETTERS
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
	if _edit.max_length == 0 or _edit.text.length() < _edit.max_length:
		_edit.text += text
		_changed()


func _erase() -> void:
	_edit.text = _edit.text.left(-1)
	_changed()


func _changed() -> void:
	_edit.caret_column = _edit.text.length()
	_edit.text_changed.emit(_edit.text)
