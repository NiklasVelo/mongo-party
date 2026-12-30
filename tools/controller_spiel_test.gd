extends Node
## Test, dass der Controller im Minispiel nichts doppelt auslöst (ui/menu_pad.gd), ohne Fenster:
##   godot --headless --path . res://tools/controller_spiel_test.tscn
## Am Beispiel Mongo Fighters (das Minispiel mit eigener Controller-Steuerung) samt Rundenanzeige und Pausenmenü:
## - Im Kampf springt A und schlägt B, je einmal, und beides bedient dabei kein Menü.
## - Solange das Pausenmenü offen ist, kommt nichts im Kampf an. Mit B oder A geschlossen, löst derselbe Druck
##   auch danach nichts aus, erst der nächste; ebenso Steuerkreuz und Stick nach oben (springen).
## - Wer in der Abstimmung A noch hält, wenn die Runde beginnt, wählt damit keinen Helden.
## - Ein Textfeld des Minispiels bekommt den Fokus nach dem Pausenmenü zurück.
## - Einstellung „Steuerung“: Bei „Maus und Tastatur“ kommt vom Controller nichts an, bei „Automatisch“ gilt das
##   zuletzt benutzte Gerät und ein driftender Stick nie, bei „Controller“ bleibt er trotz Mausbewegung. Die
##   Mausbewegung selbst kommt in jeder Stellung an.
## Endet mit 0 (alles gut) oder 1.

const PAD := "res://ui/menu_pad.gd"
const Overlay := preload("res://ui/round_overlay.tscn")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const DT := 1.0 / 60.0

var _failed := 0
var _checks := 0
var _game: Minigame
var _overlay: Control
## Was seit dem letzten _reset() beim Kämpfer ankam
var _seen := { "jump": 0, "special": 0 }
var _watch := false
## Bewegung, die bis zu _unhandled_input durchkam (dort lesen die Minispiele die Maus)
var _looked := Vector2.ZERO


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Account.base_url = "" # ohne Konto-Dienst
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager.set("_joined", true)
	for id in [1, 2]:
		NetworkManager.players[id] = { "name": "S%d" % id, "color": id - 1, "ready": true, "order": id, "cosmetics": {} }
	var main := Node.new()
	main.name = "Main"
	if ResourceLoader.exists(PAD):
		main.add_child(load(PAD).new())
	var world := Node3D.new()
	world.name = "World"
	main.add_child(world)
	var ui := CanvasLayer.new()
	main.add_child(ui)
	get_tree().root.add_child.call_deferred(main)
	await _frames(2)
	GameManager.set_process(false) # die Phasen schaltet der Test weiter
	await _test_start_of_round(ui)
	await _test_fight()
	await _test_pause()
	await _test_choice()
	await _test_text_field(ui)
	print("Controller im Spiel: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed else 0)


func _process(_delta: float) -> void:
	if _watch:
		var input: Dictionary = _game._read_input(DT)
		_seen["jump"] += int(input["jump"])
		_seen["special"] += int(input["attack"] == "special")


## A in der Abstimmung gedrückt und gehalten, bis die Heldenauswahl läuft.
func _test_start_of_round(ui: CanvasLayer) -> void:
	GameManager.mode_settings = { "off": MinigameRegistry.all_infos().map(func(i: MinigameInfo) -> String: return i.id).filter(
			func(id: String) -> bool: return id != "mongo_fighters"), "chances": {} }
	GameManager.round_index = 1
	GameManager.vote = { "options": ["mongo_fighters", "sumo_ring", "flieger"], "votes": {}, "winner": -1, "first": 0 }
	GameManager.phase = GameManager.Phase.VOTE
	GameManager._phase_end_msec = Time.get_ticks_msec() + 600000
	_overlay = Overlay.instantiate()
	ui.add_child(_overlay)
	await _frames(5)
	await _button(JOY_BUTTON_DPAD_LEFT)
	await _button(JOY_BUTTON_DPAD_LEFT)
	await _send(JOY_BUTTON_A, true)
	_check(GameManager.vote["votes"].get(1, -1) == 0, "Stimme mit A kommt nicht an")
	GameManager.phase = GameManager.Phase.LOBBY
	GameManager._start_round()
	while GameManager.phase != GameManager.Phase.INTRO:
		GameManager._advance()
	GameManager._advance() # Countdown
	await _frames(2)
	GameManager._advance() # los
	await _frames(6)
	_game = GameManager.minigame
	_check(_game != null and _game.info.id == "mongo_fighters" and _game._phase == _game.Phase.SELECT, "Heldenauswahl läuft nicht")
	_check(not _game._locked.get(1, false), "Das A aus der Abstimmung wählt schon den Helden")
	await _send(JOY_BUTTON_A, false)
	await _button(JOY_BUTTON_A)
	_check(_game._locked.get(1, false), "Ein neues A wählt den Helden nicht")


func _test_fight() -> void:
	_game.set_process(false)
	_game.set_physics_process(false)
	while _game._phase != _game.Phase.FIGHT:
		_game._timer = 0.0
		_game._server_process(0.0)
	_game._sim.frozen = false
	await _frames(2)
	_watch = true
	await _expect("A im Kampf", JOY_BUTTON_A, 1, 0)
	await _expect("B im Kampf", JOY_BUTTON_B, 0, 1)
	for action: StringName in [&"ui_accept", &"ui_cancel"]:
		_check(not InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton),
				"%s hört im Kampf auf Controller-Knöpfe" % action)
	_check(get_viewport().gui_get_focus_owner() == null, "Im Kampf hat etwas den Fokus")


func _test_pause() -> void:
	var menu: Control = _overlay._pause_menu
	# B schließt und bleibt gedrückt
	await _button(JOY_BUTTON_START)
	await _frames(2)
	_check(menu.visible and GameManager.local_menu_open, "Start öffnet das Pausenmenü nicht")
	_reset()
	await _send(JOY_BUTTON_B, true)
	await _frames(5)
	_check(not menu.visible, "B schließt das Pausenmenü nicht")
	await _send(JOY_BUTTON_B, false)
	_check(_seen["special"] == 0, "Das B, das das Menü schließt, schlägt auch zu")
	await _expect("B danach", JOY_BUTTON_B, 0, 1)
	# A auf „Weiterspielen“
	await _button(JOY_BUTTON_START)
	await _frames(2)
	_reset()
	await _button(JOY_BUTTON_A)
	await _frames(3)
	_check(not menu.visible, "A auf „Weiterspielen“ schließt nicht")
	_check(_seen["jump"] == 0, "Das A auf „Weiterspielen“ springt auch")
	await _expect("A danach", JOY_BUTTON_A, 1, 0)
	# Steuerkreuz und Stick nach oben gehalten, während das Menü zugeht
	for up: Array in [[_press(JOY_BUTTON_DPAD_UP, true), _press(JOY_BUTTON_DPAD_UP, false)], [_stick(-1.0), _stick(0.0)]]:
		await _button(JOY_BUTTON_START)
		await _frames(2)
		_reset()
		Input.parse_input_event(up[0])
		await _frames(2)
		await _button(JOY_BUTTON_B)
		await _frames(3)
		_check(not menu.visible and _seen["jump"] == 0, "Nach oben gehalten springt beim Schließen")
		Input.parse_input_event(up[1])
		await _frames(2)
		Input.parse_input_event(up[0])
		await _frames(2)
		Input.parse_input_event(up[1])
		await _frames(2)
		_check(_seen["jump"] == 1, "Danach springt „hoch“ %d-mal statt einmal" % _seen["jump"])
	# Start schließt auch
	await _button(JOY_BUTTON_START)
	await _button(JOY_BUTTON_START)
	await _frames(2)
	_check(not menu.visible, "Start schließt das Pausenmenü nicht")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_looked += event.relative


func _test_choice() -> void:
	# Automatisch, Maus zuletzt: Ein driftender Stick läuft nicht, springt nicht und schaltet nicht um
	await _move_mouse("Automatisch")
	_check(not MenuPad.using and MenuPad.pad() == -1, "Nach der Maus gilt noch der Controller")
	MenuPad._rested.clear()
	_reset()
	for y: float in [-0.75, -0.8, -0.74, -0.8]:
		Input.parse_input_event(_stick(y))
		await _frames(2)
	_check(not MenuPad.using, "Driftender Stick schaltet auf den Controller um")
	_check(_seen["jump"] == 0, "Driftender Stick springt")
	await _move_mouse("Automatisch, Stick driftet")
	# In die Mitte und wieder hinaus ist gewollt
	Input.parse_input_event(_stick(0.05))
	await _frames(2)
	_check(not MenuPad.using, "Stick in der Mitte schaltet auf den Controller um")
	Input.parse_input_event(_stick(-0.9))
	await _frames(2)
	_check(MenuPad.using, "Ein gewollter Ausschlag schaltet nicht auf den Controller um")
	Input.parse_input_event(_stick(0.0))
	await _frames(2)
	await _test_return()
	# Maus und Tastatur: nichts vom Controller
	Settings.input_device = Settings.INPUT_KEYBOARD
	MenuPad.apply_choice()
	_check(not MenuPad.using, "„Maus und Tastatur“ wirkt nicht sofort")
	await _expect("A bei „Maus und Tastatur“", JOY_BUTTON_A, 0, 0)
	await _expect("B bei „Maus und Tastatur“", JOY_BUTTON_B, 0, 0)
	await _expect("Start bei „Maus und Tastatur“", JOY_BUTTON_START, 0, 0)
	_check(MenuPad.pad() == -1 and not MenuPad.is_down(0, JOY_BUTTON_A), "„Maus und Tastatur“: Minispiele sehen den Controller noch")
	await _move_mouse("Maus und Tastatur")
	for axis: JoyAxis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_RIGHT_X]:
		await _axis(axis, 1.0)
		_check(not MenuPad.using and MenuPad.pad() == -1, "„Maus und Tastatur“: Achse %d holt den Controller" % axis)
		await _axis(axis, 0.0)
	# Controller: bleibt bei Mausbewegung, geht aber sofort wieder; die Maus kommt trotzdem an
	Settings.input_device = Settings.INPUT_CONTROLLER
	MenuPad._device = -1
	MenuPad.apply_choice()
	_check(not MenuPad.using, "„Controller“ ohne Controller: Maus und Tastatur gelten nicht")
	await _expect("A bei „Controller“", JOY_BUTTON_A, 1, 0)
	await _move_mouse("Controller")
	_check(MenuPad.using, "„Controller“: Mausbewegung schaltet ihn ab")
	# Abgezogen: Maus und Tastatur gelten wieder
	Input.joy_connection_changed.emit(0, false)
	_check(not MenuPad.using and MenuPad.pad() == -1, "Abgezogener Controller gilt weiter")
	Settings.input_device = Settings.INPUT_AUTO
	MenuPad.apply_choice()
	_reset()


## Trigger und rechter Stick holen den Controller nach einer Mausbewegung zurück, ein kleiner Ausschlag oder eine Achse,
## die nie in Ruhe war, nicht.
func _test_return() -> void:
	for axis: JoyAxis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		var what := "Achse %d" % axis
		await _button(JOY_BUTTON_Y)
		_check(MenuPad.using, what + ": Y holt den Controller nicht")
		await _nudge()
		_check(not MenuPad.using, what + ": Mausbewegung legt den Controller nicht weg")
		for value: float in [0.2, 0.45, 0.2]:
			await _axis(axis, value)
			_check(not MenuPad.using, what + ": kleiner Ausschlag %.2f holt den Controller" % value)
		await _axis(axis, 0.0)
		await _axis(axis, 1.0)
		_check(MenuPad.using and MenuPad.pad() == 0, what + ": voller Ausschlag holt den Controller nicht")
		await _nudge() # noch gehalten: gilt erst nach dem Loslassen wieder
		await _axis(axis, 0.8)
		_check(not MenuPad.using, what + ": gehalten oder driftend holt den Controller")
		await _axis(axis, 0.0)
		await _axis(axis, 1.0)
		_check(MenuPad.using, what + ": nach dem Loslassen gilt der Ausschlag nicht")
		await _axis(axis, 0.0)


func _nudge() -> void:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(10, 0)
	Input.parse_input_event(event)
	await _frames(2)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	await _frames(2)


func _move_mouse(what: String) -> void:
	_looked = Vector2.ZERO
	var event := InputEventMouseMotion.new()
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.relative = Vector2(30, 0)
	Input.parse_input_event(event)
	await _frames(2)
	_check(_looked.x > 0.0, "%s: Mausbewegung kommt nicht beim Minispiel an" % what)


func _test_text_field(ui: CanvasLayer) -> void:
	var field := LineEdit.new()
	field.size = Vector2(200, 40)
	ui.add_child(field)
	ui.move_child(field, 0)
	field.grab_focus()
	await _frames(2)
	await _button(JOY_BUTTON_A)
	_check(field.has_focus() and field.is_editing(), "A im Spiel nimmt dem Textfeld den Fokus")
	await _button(JOY_BUTTON_START)
	await _frames(3)
	_check(_overlay._pause_menu.visible and _overlay._pause_menu.is_ancestor_of(get_viewport().gui_get_focus_owner()),
			"Pausenmenü bekommt den Fokus nicht")
	await _button(JOY_BUTTON_B)
	await _frames(3)
	_check(field.has_focus() and field.is_editing(), "Textfeld bekommt den Fokus nach der Pause nicht zurück")


func _expect(what: String, button: JoyButton, jumps: int, specials: int) -> void:
	_reset()
	await _button(button)
	await _frames(2)
	_check(_seen["jump"] == jumps and _seen["special"] == specials, "%s: %s" % [what, _seen])
	_check(not _overlay._pause_menu.visible, what + ": Pausenmenü geht auf")


func _reset() -> void:
	_seen = { "jump": 0, "special": 0 }


func _button(button: JoyButton) -> void:
	await _send(button, true)
	await _send(button, false)


func _send(button: JoyButton, pressed: bool) -> void:
	Input.parse_input_event(_press(button, pressed))
	await _frames(3)


func _press(button: JoyButton, pressed: bool) -> InputEvent:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _stick(y: float) -> InputEvent:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = y
	return event


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
