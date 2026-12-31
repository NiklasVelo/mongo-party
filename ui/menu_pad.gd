extends CanvasLayer
## Alle Menüs mit dem Controller (docs/framework.md, „Menüs mit dem Controller“). main.gd hängt den Knoten ein.
## A bestätigt (ui_accept), B geht zurück (ui_cancel), Steuerkreuz und linker Stick bewegen den Fokus, Start
## wirkt wie Esc. LB und RB wechseln den Reiter der Seite, LT und RT den Bereich darin (switcher()). A und B gehören
## nur dann zu diesen Aktionen, wenn gerade ein Menü bedient werden kann: Im Minispiel haben sie allein ihre Spielfunktion.
##
## Bildschirme melden sich mit page(), Fenster darüber mit window(); offen ist das oberste sichtbare. Dort (und
## nur dort) liegt der Fokus: beim Öffnen auf dem Knopf aus first(), nach dem Schließen wieder, wo er war.
## Solange der Controller benutzt wird, rahmt ein Leuchtrahmen das Element ein und Listen rollen mit. Maus oder
## Tastatur schalten das sofort ab, dann ist alles wie ohne Controller.
##
## Hier entscheidet sich auch, welches Gerät gilt (Settings.input_device, Einstellung „Steuerung“), für die Menüs und
## über pad()/is_down() für die Minispiele. Automatisch: das zuletzt benutzte. Ein Controller, der nur angeschlossen ist oder
## dessen Stick von selbst schief steht (driftet), gilt nicht als benutzt: Sticks und Trigger zählen erst, wenn sie vorher in
## Ruhe waren. Auf Mausbewegungen hat der Controller nie Einfluss, sie laufen hier nur durch.

const PAGE := &"menu_page"
const WINDOW := &"menu_window"
const FIRST := &"menu_first"
const QUIET := &"menu_quiet"
const REACH := &"menu_reach"
const BACK := &"menu_back"
## Wer hier drin ist, bekommt pad_changed() gerufen, sobald der Controller übernommen oder weggelegt wird
const DEVICE := &"menu_device"
## Reiter (LB/RB) und Bereiche darin (LT/RT)
const TABS := &"menu_tabs"
const PARTS := &"menu_parts"

## Gerät der Mausbewegungen, die ein Minispiel aus dem rechten Stick macht (minigames/shared/pad_play.gd): keine echte Maus.
const STICK_MOUSE := -7

const DIRECTIONS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]
const DEADZONE := 0.5
## Eine gehaltene Richtung gilt, bis der Stick so weit zurück ist, und wechselt die Achse erst, wenn die andere klar überwiegt:
## Sonst löst ein Daumen, der an der Schwelle oder schräg zittert, lauter einzelne Schritte aus.
const RELEASE := 0.35
const TURN := 1.5
## So nah an der Mitte gelten Sticks und Trigger als losgelassen
const REST := 0.3
## Gehaltene Richtung wiederholt sich nach REPEAT_DELAY alle REPEAT_TIME Sekunden
const REPEAT_DELAY := 0.42
const REPEAT_TIME := 0.12
## Mehr zählt ein einzelnes Bild nicht: Ruckelt es (neue Vorschau), springt der Fokus nicht gleich weiter
const REPEAT_STEP := 0.05
## Kleinere Mausbewegungen (Tisch wackelt) schalten nicht um
const MOUSE_MOVE := 3.0

## Wird gerade der Controller benutzt?
static var using := false
## Ist er von PlayStation? Dann heißen die Knöpfe in den Hinweisen anders (ui/pad_glyph.gd, minigames/shared/pad_play.gd).
static var sony := false
static var _device := -1
static var _node: Node = null
## [Gerät, erste Achse aus PARTS_MOVED] -> true: War schon in Ruhe, ein Ausschlag ist also gewollt.
static var _rested: Dictionary = {}
## Knöpfe (und STICK), die schon in einem Menü gedrückt waren und noch nicht losgelassen sind
static var _spent: Dictionary = {}
const STICK := -1
## Mit dem Controller geöffnetes Emote-Rad (ui/emote_wheel.gd): So lange gehören ihm alle Knöpfe und Sticks.
static var wheel_open := false
## Was sich am Controller bewegen lässt, mit den Achsen dazu
const PARTS_MOVED := [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y], [JOY_AXIS_TRIGGER_LEFT],
		[JOY_AXIS_TRIGGER_RIGHT]]

var _active := false # ein Menü lässt sich bedienen
var _scope: Control = null
var _confined: Array[Control] = []
var _lists: Array[ScrollContainer] = [] # rollen gerade mit dem Fokus mit, sonst nicht
var _lost := 0 # so viele Bilder ist das Element mit dem Fokus schon weg
## Menü (Instanz-ID) -> zuletzt dort markiertes Element und seine Mitte
var _memory: Dictionary = {}
var _outside: Control = null # Fokus außerhalb der Menüs (Textfeld eines Minispiels), bevor eines aufging
var _shown: Control = null
var _paused: LineEdit = null # Textfeld, das ohne den Controller schon beim Tippen wäre
var _settle := 0 # so viele Bilder lang die Liste noch nachrollen (neue Karten bekommen erst dann ihren Platz)
var _direction := &""
var _repeat := 0.0
var _pulled: Dictionary = {} # gedrückte Trigger (Achse -> true)
var _events: Dictionary = {}
var _ring := Ring.new()


# --- Für die Menüs -----------------------------------------------------------------------------------

## Ganzer Bildschirm. back: was B tut (ohne: wie Esc).
static func page(control: Control, back := Callable()) -> void:
	_register(control, PAGE, back)


## Fenster über einem Bildschirm; solange es sichtbar ist, bleibt der Fokus darin.
static func window(control: Control, back := Callable()) -> void:
	_register(control, WINDOW, back)


static func _register(control: Control, group: StringName, back: Callable) -> void:
	control.add_to_group(group)
	if back.is_valid():
		control.set_meta(BACK, back)
	if using and group == WINDOW:
		control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED # schon vor dem ersten grab_focus


## Hier liegt der Fokus, wenn das Menü aufgeht.
static func first(control: Control) -> void:
	control.add_to_group(FIRST)


## Nur mit dem Controller zu markieren; mit Maus und Tastatur bleibt das Element ohne Fokus.
## quiet: nie von selbst markieren, nur wenn der Spieler hinsteuert.
static func reach(control: Control, quiet := false) -> void:
	control.add_to_group(REACH)
	if quiet:
		control.add_to_group(QUIET)
	control.focus_mode = Control.FOCUS_ALL if using else Control.FOCUS_NONE


## Blättern: change(step) mit -1 oder 1, bei LB/RB für die Reiter der Seite, mit parts bei LT/RT für die Bereiche darin.
## Gilt, solange control im offenen Menü zu sehen ist; wohin der Fokus geht, entscheidet change.
static func switcher(control: Control, change: Callable, parts := false) -> void:
	var group := PARTS if parts else TABS
	control.add_to_group(group)
	control.set_meta(group, change)


## Rechter Stick zum Drehen einer Figur in der Vorschau, in Bogenmaß je Sekunde (0 = steht).
static func turn() -> float:
	var x := Input.get_joy_axis(_device, JOY_AXIS_RIGHT_X) if pad() >= 0 else 0.0
	return signf(x) * inverse_lerp(REST, 1.0, absf(x)) * 4.0 if absf(x) > REST else 0.0


## Hält der Spieler gerade eine Richtung (Steuerkreuz oder Stick)? Für Regler, die dabei schneller werden.
static func is_held() -> bool:
	return is_instance_valid(_node) and _node._direction != &""


# --- Für die Minispiele -----------------------------------------------------------------------------

## Controller, der gerade gilt (der zuletzt benutzte), -1 = keiner: Dann zählen nur Maus und Tastatur.
static func pad() -> int:
	return _device if using and not ignored() else -1


## „Maus und Tastatur“ gewählt: Jeder Controller wird überall übergangen.
static func ignored() -> bool:
	return Settings.input_device == Settings.INPUT_KEYBOARD


## Nach dem Ändern von Settings.input_device: wirkt sofort.
static func apply_choice() -> void:
	if is_instance_valid(_node):
		_node._apply_choice()


## Ereignis eines Controllers, der übergangen wird? Für alle, die Ereignisse in _input selbst auswerten.
static func skips(event: InputEvent) -> bool:
	return ignored() and (event is InputEventJoypadButton or event is InputEventJoypadMotion)


## Ist der Knopf für das Spiel gedrückt? Nicht, solange er noch vom Bedienen eines Menüs gehalten wird.
static func is_down(device: int, button: JoyButton) -> bool:
	return device >= 0 and not ignored() and Input.is_joy_button_pressed(device, button) and not _spent.has(button)


## Was jetzt gedrückt ist, zählt fürs Spiel erst nach dem Loslassen. Für alle, die Ereignisse vor diesem Knoten verbrauchen.
static func spend() -> void:
	if is_instance_valid(_node):
		_node._note_held(true)


## Wird der linke Stick noch vom Bedienen eines Menüs gehalten?
static func stick_spent() -> bool:
	return _spent.has(STICK)


# --- Ablauf -----------------------------------------------------------------------------------------

func _ready() -> void:
	layer = 60 # über den Screens und der Battle-Pass-Belohnung
	process_priority = -1000 # vor den Minispielen, damit _spent stimmt
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = action[1]
		_events[action[0]] = event
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.visible = false
	add_child(_ring)
	_node = self
	Input.joy_connection_changed.connect(_on_connection_changed)
	_apply_choice()


func _exit_tree() -> void:
	_set_using(false)
	_spent.clear()
	_rested.clear()
	_device = -1
	if _node == self:
		_node = null


func _on_connection_changed(id: int, connected: bool) -> void:
	for part: Array in PARTS_MOVED:
		_rested.erase([id, part[0]])
	if not connected and id == _device:
		_device = -1
		_spent.clear()
		_pulled.clear()
		_set_using(false)
	_apply_choice()


func _apply_choice() -> void:
	match Settings.input_device:
		Settings.INPUT_KEYBOARD:
			_spent.clear()
			_set_using(false)
		Settings.INPUT_CONTROLLER:
			var pads := Input.get_connected_joypads()
			if _device < 0 and not pads.is_empty():
				_use_device(pads[0])
			_set_using(_device >= 0)


func _process(delta: float) -> void:
	var was_active := _active
	if using:
		_sync()
	_note_held(was_active or _active or wheel_open)
	if _active and _direction != &"":
		_repeat -= minf(delta, REPEAT_STEP)
		if _held_direction() != _direction:
			_direction = &""
		elif _repeat <= 0.0:
			_repeat = REPEAT_TIME
			_go(_direction)
	elif not _active:
		_direction = &""
	_follow()


## Nach allen anderen (erster Knoten im Baum): Wer den Controller gerade selbst braucht (Emote-Rad, Warten auf eine
## neue Taste), hat das Ereignis schon verbraucht. Untermenüs von Auswahlfeldern sind eigene Fenster und bekommen ihre Tasten direkt.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device == STICK_MOUSE:
		return
	if event is InputEventMouseMotion:
		# Wer „Controller“ gewählt hat, behält ihn, bis er klickt oder tippt
		if event.relative.length() > MOUSE_MOVE and Settings.input_device != Settings.INPUT_CONTROLLER:
			_set_using(false)
		return
	if event is InputEventKey or event is InputEventMouseButton:
		_set_using(false)
		return
	var button := event as InputEventJoypadButton
	var motion := event as InputEventJoypadMotion
	if button == null and motion == null:
		return
	if ignored() or (motion and not _is_meant(motion)):
		get_viewport().set_input_as_handled() # sonst bewegt Godots eigene Belegung (ui_up …) den Fokus
		return
	_use_device(event.device)
	var takes := motion != null and not using # rechter Stick und Trigger holen den Controller auch ohne Menü zurück
	var pull := _pull(motion) if motion else 0
	var direction := _held_direction()
	var steers := direction != &"" and direction != _direction
	if direction == &"":
		_direction = &""
	if not steers and pull == 0 and not takes and not (button and button.pressed):
		if motion and _active and motion.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			get_viewport().set_input_as_handled()
		return
	# Nach der Maus sieht man nicht, wo der Fokus liegt: Dann zeigt der erste Druck ihn nur
	var focus := get_viewport().gui_get_focus_owner()
	var woke := not using and not (focus and focus.has_focus(true))
	_set_using(true)
	_sync()
	if button and button.button_index == JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
		_send.call_deferred(&"ui_cancel")
		return
	if not _active:
		return
	_note_held(true)
	# Blättern wirkt auch als erster Druck nach der Maus: Was es tut, sieht man auch ohne Rahmen
	var turned := false
	if pull != 0:
		turned = _switch(PARTS, pull)
	elif button and button.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		turned = _switch(TABS, 1 if button.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1)
	if turned:
		get_viewport().set_input_as_handled()
		return
	if steers:
		_direction = direction
		_repeat = REPEAT_DELAY
		if not woke:
			_go(direction)
		get_viewport().set_input_as_handled() # erst jetzt: _go schickt selbst ein Ereignis durch
		return
	if button == null: # Trigger oder rechter Stick, und hier gibt es nichts zu blättern
		return
	if woke:
		get_viewport().set_input_as_handled()
		return
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if button.button_index == JOY_BUTTON_A:
		if field and field.editable and not field.is_editing():
			field.edit() # Textfelder kennen sonst nur Enter
			get_viewport().set_input_as_handled()
	elif button.button_index == JOY_BUTTON_B:
		if field and field.is_editing():
			field.unedit()
			get_viewport().set_input_as_handled()
		elif _scope.has_meta(BACK):
			get_viewport().set_input_as_handled()
			_confine(null) # was dahinter liegt, darf den Fokus gleich bekommen
			(_scope.get_meta(BACK) as Callable).call()


## Ist die Bewegung gewollt? Vom gerade benutzten Controller immer. Sonst nur ein deutlicher Ausschlag eines Sticks oder
## Triggers, der vorher in Ruhe war: Ein driftender Stick oder leicht anliegender Trigger schaltet nie auf den Controller um.
func _is_meant(motion: InputEventJoypadMotion) -> bool:
	var id := motion.device
	_note_rest(id)
	if using and id == _device:
		return true
	for part: Array in PARTS_MOVED:
		if not motion.axis in part:
			continue
		var value := _reading(id, part)
		if not _rested.has([id, part[0]]) or maxf(absf(value.x), absf(value.y)) < DEADZONE:
			return false
		_rested.erase([id, part[0]])
		return true
	return false


## Merken, welche Sticks und Trigger gerade in Ruhe sind.
static func _note_rest(id: int) -> void:
	for part: Array in PARTS_MOVED:
		if _reading(id, part).length() < REST:
			_rested[[id, part[0]]] = true


static func _reading(id: int, part: Array) -> Vector2:
	return Vector2(Input.get_joy_axis(id, part[0]), Input.get_joy_axis(id, part[1]) if part.size() > 1 else 0.0)


## Trigger gerade durchgedrückt? -1 = LT, 1 = RT, 0 = nein (oder er war es schon).
func _pull(motion: InputEventJoypadMotion) -> int:
	if not motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return 0
	if motion.axis_value < RELEASE:
		_pulled.erase(motion.axis)
	if motion.axis_value < DEADZONE or _pulled.has(motion.axis):
		return 0
	_pulled[motion.axis] = true
	return 1 if motion.axis == JOY_AXIS_TRIGGER_RIGHT else -1


## Ergebnis: Gab es hier etwas zu blättern?
func _switch(group: StringName, step: int) -> bool:
	if _popup_open():
		return false
	for control: Control in get_tree().get_nodes_in_group(group):
		if control.is_visible_in_tree() and not _is_gone(control) and (control == _scope or _scope.is_ancestor_of(control)):
			(control.get_meta(group) as Callable).call(step)
			return true
	return false


func _use_device(id: int) -> void:
	if id == _device:
		return
	_device = id
	var known := Input.get_connected_joypads().has(id) # nachgestellte Eingaben haben keinen Controller
	var guid := Input.get_joy_guid(id).to_lower() if known else "" # SDL: Bytes 4 und 5 sind der Hersteller, 054c = Sony
	var title := Input.get_joy_name(id).to_lower() if known else ""
	sony = guid.substr(8, 4) == "4c05" or ["playstation", "dualsense", "dualshock", "sony", "ps3", "ps4", "ps5"].any(
			func(word: String) -> bool: return title.contains(word))
	if using:
		_tell()


func _tell() -> void:
	if is_inside_tree():
		get_tree().call_group(DEVICE, &"pad_changed")


func _set_using(on: bool) -> void:
	if on == using:
		return
	using = on
	if not on:
		if _device >= 0:
			_note_rest(_device)
		_confine(null) # zuerst, sonst verliert das offene Fenster seinen Fokus
	if is_inside_tree():
		for control: Control in get_tree().get_nodes_in_group(REACH):
			control.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		for control: Control in get_tree().get_nodes_in_group(WINDOW):
			control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_ENABLED if on else Control.FOCUS_BEHAVIOR_INHERITED
	if not on:
		for list: Variant in _lists:
			if is_instance_valid(list):
				list.follow_focus = false
		_lists.clear()
		if is_instance_valid(_paused) and _paused.has_focus(): # Wer jetzt zur Tastatur greift, tippt sofort los
			_paused.edit()
			if _paused.select_all_on_focus:
				_paused.select_all()
		_paused = null
		_shown = null
		_direction = &""
		_scope = null
		_set_active(false)
	_tell()


## A und B zu „Bestätigen“ und „Abbrechen“ machen oder wieder wegnehmen.
func _set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	for action: StringName in _events:
		if on:
			InputMap.action_add_event(action, _events[action])
		else:
			InputMap.action_erase_event(action, _events[action])
			Input.action_release(action) # das Loslassen käme sonst nie an


func _note_held(in_menu: bool) -> void:
	for b in JOY_BUTTON_SDL_MAX:
		if not Input.is_joy_button_pressed(_device, b):
			_spent.erase(b)
		elif in_menu:
			_spent[b] = true
	var stick := Vector2(Input.get_joy_axis(_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(_device, JOY_AXIS_LEFT_Y))
	if stick.length() < DEADZONE:
		_spent.erase(STICK)
	elif in_menu:
		_spent[STICK] = true


# --- Richtungen -------------------------------------------------------------------------------------

func _held_direction() -> StringName:
	for i in 4:
		if Input.is_joy_button_pressed(_device, [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT][i]):
			return DIRECTIONS[i]
	var x := Input.get_joy_axis(_device, JOY_AXIS_LEFT_X)
	var y := Input.get_joy_axis(_device, JOY_AXIS_LEFT_Y)
	if maxf(absf(x), absf(y)) < (DEADZONE if _direction == &"" else RELEASE):
		return &""
	var sideways := absf(x) > absf(y)
	if _direction in [&"ui_left", &"ui_right"]:
		sideways = absf(x) * TURN > absf(y)
	elif _direction != &"":
		sideways = absf(x) > absf(y) * TURN
	if sideways:
		return &"ui_left" if x < 0.0 else &"ui_right"
	return &"ui_up" if y < 0.0 else &"ui_down"


func _go(direction: StringName) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if not _is_usable(focus):
		var all := _candidates(_scope, true)
		if not all.is_empty():
			all[0].grab_focus()
		return
	var field := focus as LineEdit
	if field and field.is_editing():
		field.unedit() # tippen geht mit dem Controller nicht, also weiter zum nächsten Element
	var spin := focus.get_parent() as SpinBox
	if spin and spin.editable and direction in [&"ui_left", &"ui_right"]:
		spin.value += spin.step * (1.0 if direction == &"ui_right" else -1.0)
		return
	_send(direction)


func _send(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		get_viewport().push_input(event)


# --- Welches Menü, wo der Fokus ---------------------------------------------------------------------

func _sync() -> void:
	_scope = _find_scope()
	_confine(_scope)
	var focus := get_viewport().gui_get_focus_owner()
	if _scope == null:
		_leave(focus)
		return
	if _popup_open():
		_set_active(true)
		return
	if _is_usable(focus):
		_memory[_scope.get_instance_id()] = [focus, focus.get_global_rect().get_center()]
		_set_active(true)
		return
	var last: Array = _memory.get(_scope.get_instance_id(), [])
	if not last.is_empty() and _is_gone(last[0]) and _lost < 3:
		_lost += 1 # Liste neu aufgebaut: warten, bis die neuen Karten ihren Platz haben
		return
	_lost = 0
	var target := _pick_target()
	if target:
		if focus:
			_outside = focus
		target.grab_focus()
		_set_active(true)
	elif _candidates(_scope, true).is_empty():
		_leave(focus)
	else:
		_set_active(true)


## Kein Menü (mehr): Der Fokus geht an das Textfeld des Minispiels zurück, wenn dort eines dran war.
func _leave(focus: Control) -> void:
	_set_active(false)
	if focus == null and is_instance_valid(_outside) and _outside.is_visible_in_tree() \
			and _outside.focus_mode != Control.FOCUS_NONE:
		_outside.grab_focus()
	_outside = null


func _find_scope() -> Control:
	for group: StringName in [WINDOW, PAGE]:
		var nodes := get_tree().get_nodes_in_group(group)
		nodes.reverse()
		for control: Control in nodes:
			if control.is_visible_in_tree() and not control.is_queued_for_deletion():
				return control
	return null


func _is_usable(control: Control) -> bool:
	return control != null and _scope != null and (control == _scope or _scope.is_ancestor_of(control)) \
			and control.is_visible_in_tree() and not _is_gone(control)


## Schon gelöscht, oder es (bzw. sein Fenster) wird es am Ende dieses Bildes.
func _is_gone(control: Variant) -> bool:
	if not is_instance_valid(control):
		return true
	var node: Node = control
	while node:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false


func _pick_target() -> Control:
	var all := _candidates(_scope, false)
	var last: Array = _memory.get(_scope.get_instance_id(), [])
	if not last.is_empty() and not all.is_empty():
		if not _is_gone(last[0]) and all.has(last[0]):
			return last[0]
		if _is_gone(last[0]): # Liste neu aufgebaut: dieselbe Stelle
			var at: Vector2 = last[1]
			all.sort_custom(func(a: Control, b: Control) -> bool:
				return a.get_global_rect().get_center().distance_squared_to(at) < b.get_global_rect().get_center().distance_squared_to(at))
			return all[0]
	for control in all:
		if control.is_in_group(FIRST):
			return control
	return all[0] if not all.is_empty() else null


## Alles, was in diesem Menü den Fokus bekommen kann, in der Reihenfolge des Baums.
static func _candidates(from: Node, with_quiet: bool) -> Array[Control]:
	var found: Array[Control] = []
	if from is Node3D or from is Viewport or from.is_queued_for_deletion() or (from is CanvasItem and not from.visible):
		return found
	var control := from as Control
	if control and control.focus_mode == Control.FOCUS_ALL and (with_quiet or not control.is_in_group(QUIET)):
		found.append(control)
	for child in from.get_children(from is SpinBox): # das Textfeld eines Zahlenfelds ist ein internes Kind
		found.append_array(_candidates(child, with_quiet))
	return found


## Unter einem Fenster nimmt nichts den Fokus an.
func _confine(scope: Control) -> void:
	var roots: Array[Control] = []
	if scope and scope.is_in_group(WINDOW):
		var node: Node = scope
		while node:
			if node is Control and node != scope and not node.get_parent() is Control:
				roots.append(node)
			node = node.get_parent()
	if roots == _confined:
		return
	for old: Variant in _confined:
		if is_instance_valid(old) and not roots.has(old):
			old.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	for root in roots:
		root.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_confined = roots


func _popup_open() -> bool:
	return get_viewport().get_embedded_subwindows().any(func(w: Window) -> bool: return w.visible)


# --- Zeigen -----------------------------------------------------------------------------------------

func _follow() -> void:
	var focus := get_viewport().gui_get_focus_owner() if _active and not _popup_open() else null
	if not _is_usable(focus):
		focus = null
	if focus != _shown:
		_shown = focus
		_settle = 3
		var field := focus as LineEdit
		if field and field.is_editing(): # Tippen beginnt erst mit A, sonst ginge B an das Feld statt ans Menü
			field.unedit()
			_paused = field
	if focus and _settle > 0:
		_settle -= 1
		var parent := focus.get_parent()
		while parent and parent != _scope:
			if parent is ScrollContainer:
				if not parent.follow_focus: # sonst sieht Godot nur Nachbarn im sichtbaren Teil
					parent.follow_focus = true
					_lists.append(parent)
				parent.ensure_control_visible(focus)
			parent = parent.get_parent()
	_ring.show_on(focus)


## Leuchtrahmen um das Element mit dem Fokus, auch um Knöpfe, die selbst keinen zeichnen.
class Ring:
	extends Control
	var _target: Control = null
	var _style := StyleBoxFlat.new()

	func _init() -> void:
		_style.draw_center = false
		_style.border_color = Color(1.0, 1.0, 0.92) # Gold tragen schon viele Knöpfe
		_style.set_border_width_all(4)
		_style.set_corner_radius_all(12)

	func show_on(control: Control) -> void:
		_target = control
		visible = control != null
		if visible:
			queue_redraw()

	## Der Rahmen in Bildschirmkoordinaten, für große Flächen innen am Rand entlang.
	func frame() -> Rect2:
		var spin := _target.get_parent() as SpinBox
		var shown: Control = spin if spin else _target
		var rect: Rect2 = shown.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, shown.size)
		return rect.grow(5.0).intersection(get_viewport_rect().grow(-3.0))

	func _draw() -> void:
		if is_instance_valid(_target) and _target.is_inside_tree():
			_style.border_color.a = 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.006)
			draw_style_box(_style, frame())
