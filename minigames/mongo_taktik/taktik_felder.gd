extends Control
## Bank und Brett von Mongo-Taktik am Controller: über jedem Platz liegt ein unsichtbarer Knopf, den das Steuerkreuz findet
## (ui/menu_pad.gd). A nimmt einen Helden und stellt ihn auf dem nächsten markierten Platz ab, wie zwei Klicks mit der Maus.
## Mit Maus und Tastatur ist nichts davon da.

const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

signal slot_pressed(slot: int)

var _buttons: Dictionary = {} # Platz -> Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	for slot in Rules.BENCH:
		_add(slot)
	for row in Rules.ROWS:
		for col in Rules.COLS:
			_add(Rules.board_slot(col, row))


func _add(slot: int) -> void:
	var button := Button.new()
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: slot_pressed.emit(slot))
	add_child(button)
	MenuPad.reach(button, true)
	_buttons[slot] = button


## spot: Mitte eines Platzes in der Welt. half: halbe Kantenlänge eines Platzes.
func place(camera: Camera3D, spot: Callable, half: float) -> void:
	for slot: int in _buttons:
		var at: Vector3 = spot.call(slot)
		var a := camera.unproject_position(at + Vector3(-half, 0, -half))
		var b := camera.unproject_position(at + Vector3(half, 0, half))
		var button: Button = _buttons[slot]
		button.position = a
		button.size = b - a


func button_of(slot: int) -> Button:
	return _buttons[slot]
