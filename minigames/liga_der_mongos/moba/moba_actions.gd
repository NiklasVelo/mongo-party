extends RefCounted
## Tastenaktionen der MOBA-Steuerung. Sie werden hier per Code in die InputMap eingetragen
## (statt in project.godot), solange die Steuerung noch nicht zum Kern gehört.
## Zieht die Steuerung nach core/moba/ um, wandern diese Einträge nach project.godot und in
## die Liste von core/keybinds.gd (dann lassen sie sich im Fenster „Tastenbelegung“ ändern).

const MOVE := &"moba_move"
const STOP := &"moba_stop"
const CENTER := &"moba_center"
## Fähigkeiten Q, W, E, R in dieser Reihenfolge.
const ABILITIES: Array[StringName] = [&"moba_ability_1", &"moba_ability_2", &"moba_ability_3", &"moba_ability_4"]
const ABILITY_KEYS: Array[Key] = [KEY_Q, KEY_W, KEY_E, KEY_R]
const ABILITY_LABELS: Array[String] = ["Q", "W", "E", "R"]


## Trägt alle Aktionen ein (mehrfach aufrufen ist harmlos).
static func register() -> void:
	_add(MOVE, _mouse(MOUSE_BUTTON_RIGHT))
	_add(STOP, _key(KEY_S))
	_add(CENTER, _key(KEY_SPACE))
	for i in ABILITIES.size():
		_add(ABILITIES[i], _key(ABILITY_KEYS[i]))


static func _add(action: StringName, event: InputEvent) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	InputMap.action_add_event(action, event)


static func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event
