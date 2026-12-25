extends "res://tools/probe_test.gd"
## Test aller Modi mit Probe am Controller (minigames/shared/pad_play.gd, ui/menu_pad.gd):
##   godot --headless --path . res://tools/probe_pad_test.tscn
## Schickt echte Controller-Ereignisse in die Probe jedes Modus und prüft: Jede nötige Eingabe kommt an, und die Hinweise nennen
## den Knopf statt der Taste. Dazu: Bei offenem Pausenmenü ist nichts gedrückt, danach löst derselbe Druck nichts aus, und nach
## der Runde stehen wieder die Tasten da. Spelling Bee braucht zum Tippen immer eine Tastatur.
## Umschauen mit dem rechten Stick geht nur mit gefangener Maus, also mit Bildschirm (auch unsichtbar: tools/software_grafik.sh);
## ohne Fenster wird nur geprüft, dass die Bewegung bis zum Minispiel kommt.
## Endet mit 0 (alles gut) oder 1.

const MenuPad := preload("res://ui/menu_pad.gd")

var _screen := DisplayServer.get_name() != "headless"
var _looked := Vector2.ZERO


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	NetworkManager.mode = NetworkManager.Mode.HOST
	NetworkManager._joined = true
	GameManager.set_process(false)
	RenderingServer.render_loop_enabled = false # nichts zeichnen, sonst dauert es ohne Grafikkarte ewig
	add_child(MenuPad.new())
	_world = Node3D.new()
	_world.name = "World"
	add_child(_world)
	await _frames(2)
	await _button(JOY_BUTTON_Y) # ab hier gilt der Controller
	_check(MenuPad.pad() == 0, "Controller gilt nicht")
	await _pad_showdown()
	await _pad_fighters()
	await _pad_walking("woolblock")
	await _pad_uboot()
	await _pad_potato()
	await _pad_stichfest()
	await _pad_kitchen()
	await _pad_pirates()
	await _pad_menu()
	await _pad_loading_screen()
	_check(Keybinds.label(&"interact") == "E" and Keybinds.move_label() == "WASD", "Nach der Runde stehen noch Controller-Knöpfe da")
	print("Probe am Controller: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_looked += event.relative


# --- Controller ----------------------------------------------------------------------------------------

func _press(button: JoyButton, on: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = on
	Input.parse_input_event(event)
	await _frames(3)


func _button(button: JoyButton) -> void:
	await _press(button, true)
	await _press(button, false)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	await _frames(3)


func _trigger(axis := JOY_AXIS_TRIGGER_RIGHT) -> void:
	await _axis(axis, 1.0)
	await _axis(axis, 0.0)


## Linker Stick nach vorn und rechts: Die Figur läuft; A: Sie springt.
func _check_walk(own: PlayerAvatar, what: String) -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var from := own.global_position
		await _axis(axis, -0.9)
		await _until(func() -> bool: return own.global_position.distance_to(from) > 0.4, 1.0)
		await _axis(axis, 0.0)
		_check(own.global_position.distance_to(from) > 0.4, what + ": linker Stick bewegt die Figur nicht")
	await _until(func() -> bool: return own.is_on_floor(), 1.0)
	await _press(JOY_BUTTON_A, true)
	_check(await _until(func() -> bool: return own.velocity.y > 1.0, 0.5), what + ": A springt nicht")
	await _press(JOY_BUTTON_A, false)


## Rechter Stick: kommt als Mausbewegung an, ohne dass der Controller dadurch weggelegt wird.
func _check_look(what: String) -> void:
	_looked = Vector2.ZERO
	await _axis(JOY_AXIS_RIGHT_X, 0.8)
	await _frames(5)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check(MenuPad.pad() == 0, what + ": rechter Stick legt den Controller weg")
	_check(_screen or _looked.x > 5.0, what + ": rechter Stick kommt nicht an")


func _names(text: String, buttons: Array, what: String) -> void:
	for button: String in buttons:
		_check(text.contains(button), "%s: Hinweis nennt nicht „%s“: %s" % [what, button, text])
	for key: String in ["Linksklick", "Rechtsklick", "Leertaste", "WASD", "Shift", "Maus "]:
		_check(not text.contains(key), "%s: Hinweis nennt noch die Tastatur: %s" % [what, text])


# --- Die Modi ------------------------------------------------------------------------------------------------

func _pad_showdown() -> void:
	var game := _start("showdown")
	await _until(func() -> bool: return game._range.is_fight(), 10.0)
	await _frames(2)
	_names(game._hint_label.text + game._sub_label.text, ["A", "LT"], "Showdown")
	await _button(JOY_BUTTON_A)
	_check(game._drawn_local, "Showdown: A zieht nicht")
	await _check_look("Showdown")
	await _until(func() -> bool: return game._draw_left <= 0.0)
	_names(game._hint_label.text + game._sub_label.text, ["RT"], "Showdown")
	if _screen:
		# Mit dem Stick auf den Holzcowboy zielen
		for i in 200:
			var off := angle_difference(game._center_yaw(0), game._yaw)
			if absf(off) < 0.03:
				break
			await _axis(JOY_AXIS_RIGHT_X, clampf(off * 6.0, -1.0, 1.0) + signf(off) * 0.3)
		await _axis(JOY_AXIS_RIGHT_X, 0.0)
		_check(absf(angle_difference(game._center_yaw(0), game._yaw)) < 0.06, "Showdown: Zielen mit dem rechten Stick")
		game._pitch = -0.05
		await _frames(2)
		var fight: bool = game._range.is_fight()
		await _trigger()
		_check(not fight or game._range.hits == 1, "Showdown: RT schießt nicht")
	await _drop(game)
	# LT zieht auch
	game = _start("showdown")
	await _until(func() -> bool: return game._range.is_fight(), 10.0)
	await _trigger(JOY_AXIS_TRIGGER_LEFT)
	_check(game._drawn_local, "Showdown: LT zieht nicht")
	await _drop(game)


func _pad_fighters() -> void:
	var game := _setup("mongo_fighters", 3, true)
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._training != null, 5.0)
	await _frames(3)
	for step: Array in [["light", JOY_BUTTON_X, "X"], ["heavy", JOY_BUTTON_Y, "Y"], ["special", JOY_BUTTON_B, "B"], ["block", JOY_BUTTON_LEFT_SHOULDER, "LB"]]:
		_check(game._training.next_step() == step[0], "Fighters: Schritt %s ist nicht dran" % step[0])
		_names(game._practice_hint() + Keybinds.label(game.Training.ACTIONS[step[0]]), ["[%s]" % step[2]], "Fighters")
		var left := 14
		while left > 0 and not game._training.done.has(step[0]):
			left -= 1
			if absf(game._sim.pos.x - game._training.spot) > 1.2: # der Sack stößt einen auch weg
				await _axis(JOY_AXIS_LEFT_X, 0.9)
				await _until(func() -> bool: return absf(game._sim.pos.x - game._training.spot) <= 1.2, 2.0)
				await _axis(JOY_AXIS_LEFT_X, 0.0)
			await _press(step[1], true)
			await _until(func() -> bool: return game._training.done.has(step[0]), 2.6 if step[0] == "block" else 0.5)
			await _press(step[1], false)
		_check(game._training.done.has(step[0]), "Fighters: %s kommt vom Controller nicht an" % step[0])
	_check(game._practice._done.has(1), "Fighters: Übungskampf am Controller nicht zu schaffen")
	await _drop(game)


func _pad_walking(id: String) -> void:
	var game := _start(id)
	await _check_walk(game._avatars.local_avatar, id)
	await _check_look(id)
	await _drop(game)


func _pad_uboot() -> void:
	var game := _start("uboot_flut")
	await _until(func() -> bool: return game._phase == game.Phase.COUNTDOWN)
	await _check_walk(game._avatars.local_avatar, "U-Boot")
	await _check_look("U-Boot")
	var own: PlayerAvatar = game._avatars.local_avatar
	var room: int = game._pressure.find(2)
	var valve := UbootRules.valve_position(room, UbootRules.neighbors(room)[0])
	own.teleport(valve.lerp(UbootRules.room_center(room), 0.2) * Vector3(1, 0, 1) + Vector3.UP * 0.05, 0.0)
	await _until(func() -> bool: return game.can_turn(room), 1.0)
	await _frames(3)
	_names(game._hint_label.text, ["X"], "U-Boot")
	await _press(JOY_BUTTON_X, true)
	_check(await _until(func() -> bool: return game._turning.has(1), 1.0), "U-Boot: X dreht das Ventil nicht")
	await _press(JOY_BUTTON_X, false)
	await _drop(game)


func _pad_potato() -> void:
	var game := _start("hot_potato", 5)
	await _check_walk(game._avatars.local_avatar, "Kartoffel")
	await _check_look("Kartoffel")
	_names(game._hint_label.text, ["linker Stick", "LB", "A springen"], "Kartoffel")
	await _axis(JOY_AXIS_LEFT_Y, -0.9)
	await _press(JOY_BUTTON_LEFT_SHOULDER, true)
	_check(await _until(func() -> bool: return game._sprinting, 1.0), "Kartoffel: LB sprintet nicht")
	await _press(JOY_BUTTON_LEFT_SHOULDER, false)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	await _drop(game)


func _pad_stichfest() -> void:
	var game := _start("stichfest")
	await _frames(4)
	var lesson: Lesson = game._lesson
	_check(game._hint_label.text.contains("Steuerkreuz"), "Stichfest: kein Hinweis zum Controller")
	_check(get_viewport().gui_get_focus_owner() == game._bid_box.get_child(0), "Stichfest: Ansage nicht markiert")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	await _button(JOY_BUTTON_A)
	_check(lesson._bid == 1, "Stichfest: Ansage 1 kommt nicht an (%d)" % lesson._bid)
	for card in 2:
		await _until(func() -> bool: return lesson._step == Lesson.Step.PLAY)
		await _frames(4)
		if card == 0:
			await _button(JOY_BUTTON_DPAD_RIGHT)
			await _button(JOY_BUTTON_A)
			_check(lesson.hand.size() == 2, "Stichfest: graue Karte lässt sich legen")
			_check(game._tooltip.visible and game._tooltip_label.text.begins_with("Gold"), "Stichfest: keine Regel zur markierten Karte")
			await _button(JOY_BUTTON_DPAD_LEFT)
		await _button(JOY_BUTTON_A)
		_check(lesson.hand.size() == 1 - card, "Stichfest: Karte %d kommt nicht an" % card)
	# In der echten Runde genauso
	await _until(func() -> bool: return game._round == 1, 25.0) # die anderen sind nie fertig
	await _frames(4)
	await _button(JOY_BUTTON_A)
	_check(game._bids.has(1), "Stichfest: echte Ansage kommt nicht an")
	await _drop(game)


func _pad_kitchen() -> void:
	var game := _start("mongo_kueche")
	await _check_walk(game._avatars.local_avatar, "Küche")
	_names(game._hint_label.text, ["linker Stick", "X nehmen", "RT halten"], "Küche")
	var steps := 0
	while steps < 12 and not game._practice._done.has(1):
		steps += 1
		var next: Array = game._practice_next()
		var chop: bool = str(next[1]).contains("schneiden")
		_names(game._help.step_text() if game._target != next[0] or chop else game._prompt.text, ["RT"] if chop else ["X"] if next[1].contains("{") else [], "Küche")
		_face(game, next[0])
		await _until(func() -> bool: return game._target == next[0], 1.0)
		_check(game._target == next[0], "Küche: steht nicht vor der Station")
		if chop:
			await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
			await _until(func() -> bool: return game.items[0].has("kaese:g"), 4.0)
			await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		else:
			await _button(JOY_BUTTON_X)
	_check(steps == 7 and game._practice._done.has(1), "Küche: Probegericht am Controller nach %d Schritten nicht fertig" % steps)
	await _drop(game)


func _face(game: Minigame, s: int) -> void:
	var back: bool = game.stations[s]["pos"].z < 0.0
	game._avatars.local_avatar.teleport(game.station_world(0, s) + Vector3(0, 0.1, 1.1 if back else -1.1), 0.0 if back else PI)


func _pad_pirates() -> void:
	var game := _start("piratenschiffe")
	var person: Dictionary = game._people[1]
	await _frames(4)
	_names(game._help.step_text(), ["linker Stick"], "Piraten")
	var from: Vector2 = person["deck"]
	await _axis(JOY_AXIS_LEFT_Y, -0.9)
	await _until(func() -> bool: return person["deck"].distance_to(from) > 0.5, 1.0)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	_check(person["deck"].distance_to(from) > 0.5, "Piraten: linker Stick bewegt die Figur nicht")
	person["deck"] = Vector2(3.15, 8.0)
	await _frames(3)
	await _button(JOY_BUTTON_A)
	_check(game._practice.verdict_text().begins_with("Platsch"), "Piraten: A springt nicht")
	person["deck"] = PirateRules.station_spot(3)
	await _until(func() -> bool: return game._use_cooldown <= 0.0 and game._near_station == 3, 1.0)
	await _frames(2)
	_names(game._help.step_text(), ["X"], "Piraten")
	await _button(JOY_BUTTON_X)
	_check(person["station"] == 3, "Piraten: X nimmt die Kanone nicht")
	_names(game._help.step_text(), ["rechter Stick", "RT"], "Piraten")
	var rel: float = game._rel
	await _check_look("Piraten")
	_check(not _screen or game._rel != rel, "Piraten: rechter Stick zielt nicht")
	await _trigger()
	_check(game.event_counts["schuss"] == 1, "Piraten: RT feuert nicht")
	await _drop(game)


## Pausenmenü: Was gedrückt war, ist losgelassen; was im Menü noch gehalten wird, zählt danach nicht.
func _pad_menu() -> void:
	var game := _start("hot_potato", 5)
	await _axis(JOY_AXIS_LEFT_X, 0.9)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(Input.is_action_pressed(&"move_right") and Input.is_action_pressed(&"primary"), "Stick und RT kommen nicht an")
	GameManager.local_menu_open = true
	await _frames(3)
	_check(not Input.is_action_pressed(&"move_right") and not Input.is_action_pressed(&"primary"), "Im Pausenmenü noch gedrückt")
	GameManager.local_menu_open = false
	await _frames(3)
	_check(not Input.is_action_pressed(&"primary"), "Im Menü gehaltenes RT feuert danach")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	# Zur Tastatur gegriffen: Die Hinweise nennen wieder Tasten
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(3)
	_check(Keybinds.label(&"jump") == "Leertaste", "Nach der Tastatur steht noch der Controller-Knopf da")
	await _drop(game)


## Der Ladescreen steht, bevor das Minispiel geladen ist, und nennt trotzdem schon die Knöpfe.
func _pad_loading_screen() -> void:
	await _button(JOY_BUTTON_Y)
	var overlay: Control = preload("res://ui/round_overlay.tscn").instantiate()
	add_child(overlay)
	GameManager.participants = [1, 2, 3, 4, 5] as Array[int]
	GameManager.teams = []
	for id: String in ["hot_potato", "piratenschiffe", "mongo_fighters"]:
		overlay._show_intro(MinigameRegistry.get_info(id))
		var text := _texts(overlay._loading_clip)
		_names(text.get_slice("Steuerung:", 1).get_slice("Emotes", 0), ["Stick", "A springen"] if id != "piratenschiffe" else ["linker Stick", "RT", "X Station"], "Ladescreen " + id)
	overlay._show_intro(MinigameRegistry.get_info("sumo_ring"))
	_check(_texts(overlay._loading_clip).contains("WASD"), "Ladescreen: Knöpfe in einem Modus ohne Controller")
	_check(Keybinds.pad_names.is_empty(), "Ladescreen lässt die Knopfnamen stehen")
	overlay.free()


func _texts(node: Node) -> String:
	var text := ""
	if node is Label:
		text = node.text + "\n"
	elif node is RichTextLabel:
		text = node.get_parsed_text() + "\n"
	for child in node.get_children():
		text += _texts(child)
	return text
