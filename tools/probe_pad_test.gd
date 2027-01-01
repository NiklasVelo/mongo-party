extends "res://tools/probe_test.gd"
## Test aller Modi mit Probe oder Führung am Controller (minigames/shared/pad_play.gd, ui/menu_pad.gd):
##   godot --headless --path . res://tools/probe_pad_test.tscn
## Schickt echte Controller-Ereignisse in die Probe jedes Modus und prüft: Jede nötige Eingabe kommt an, und die Hinweise nennen
## den Knopf statt der Taste. Dazu: Bei offenem Pausenmenü ist nichts gedrückt, danach löst derselbe Druck nichts aus, und nach
## der Runde stehen wieder die Tasten da. Wechselt das Gerät mitten in der Runde, wechseln stehende Hinweise mit. Spelling Bee braucht zum Tippen immer eine Tastatur.
## Umschauen mit dem rechten Stick geht nur mit gefangener Maus, also mit Bildschirm (auch unsichtbar: tools/software_grafik.sh);
## ohne Fenster wird nur geprüft, dass die Bewegung bis zum Minispiel kommt.
## Nur einzelne: -- --nur mongo_mechs,seifenkiste (mit Bildschirm dauert alles zusammen sonst viele Minuten).
## Endet mit 0 (alles gut) oder 1.

const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const EmoteWheel := preload("res://ui/emote_wheel.gd")
const LigaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const LigaChampions := preload("res://minigames/liga_der_mongos/moba/champions.gd")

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
	var jobs := {
		"showdown": _pad_showdown, "mongo_fighters": _pad_fighters, "woolblock": _pad_walking.bind("woolblock"), "uboot_flut": _pad_uboot,
		"hot_potato": _pad_potato, "stichfest": _pad_stichfest, "mongo_kueche": _pad_kitchen, "piratenschiffe": _pad_pirates,
		"kaiju_alarm": _pad_kaiju, "runner_sniper": _pad_sniper, "tung_sahur": _pad_tung, "mongo_imbiss": _pad_imbiss, "mongo_taktik": _pad_taktik,
		"kissenschlacht": _pad_pillow, "rocket_mongos": _pad_rocket, "schwerkraft_billard": _pad_billiard, "mongo_mechs": _pad_mechs, "brueckenbauer": _pad_bridge,
		"battle_royale": _pad_royale, "seifenkiste": _pad_soapbox, "jump_and_run": _pad_jump, "wechsel": _pad_switch, "plattform_fallen": _pad_tiles, "sand_run": _pad_sand, "bodenlava": _pad_lava, "sumo_ring": _pad_sumo, "malerei": _pad_paint, "tasten_duell": _pad_mash, "klavier_hero": _pad_piano, "pointen_battle": _pad_punchline, "kritzel_raten": _pad_scribble, "liga_der_mongos": _pad_liga, "lampenfieber": _pad_lamps, "schleuder_mongos": _pad_sling, "mongo_panzer": _pad_tank, "flieger": _pad_plane, "kartrennen": _pad_kart, "verstecken": _pad_hide, "scharfschuetzen": _pad_snipers, "lasertag": _pad_laser, "wissensabfrage": _pad_quiz, "pferderennen": _pad_horses, "mongo_boerse": _pad_market, "mongo_date": _pad_date, "chaos_minigolf": _pad_golf, "flugabwehr": _pad_flak, "uboot_sonar": _pad_sonar, "ritterturnier": _pad_knights, "menue": _pad_menu, "ladescreen": _pad_loading_screen, "emote_rad": _pad_wheel, "texte": _pad_texts, "bildschirmtastatur": _pad_layout, "breiten": _pad_widths,
	}
	var only := CmdLine.get_value("nur").split(",", false)
	for id: String in jobs:
		if only.is_empty() or only.has(id):
			await jobs[id].call()
	if only.is_empty() or only.has("playstation"):
		await _pad_playstation()
	for id: String in PadPlay.MODES:
		_check(jobs.has(id), "%s: am Controller nicht geprüft" % id)
	_check(Keybinds.label(&"interact") == "E" and Keybinds.move_label() == "WASD", "Nach der Runde stehen noch Controller-Knöpfe da")
	print("Probe am Controller: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_looked += event.relative


# --- Controller ----------------------------------------------------------------------------------------

## Dazu zwei Physikschritte: Manche Modi lesen Knöpfe und schreiben ihre Hinweise in _physics_process, und bei schnellen Bildern
## liegt zwischen drei Bildern keiner. Das Signal kommt vor dem Schritt, erst beim zweiten ist einer fertig.
func _frames(count := 2) -> void:
	await super(count)
	for i in 2:
		await get_tree().physics_frame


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
		_check(own.global_position.distance_to(from) > 0.4, "%s: linker Stick bewegt die Figur nicht (Achse %d, %s -> %s, Tempo %s)" % [what, axis, from, own.global_position, own.velocity])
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
	var keys := ["Linksklick", "Rechtsklick", "Leertaste", "WASD", "Shift", "Maus "]
	# Ganze Sätze für die Maus gibt es hier nicht mehr (anderswo „Klicken, um zu spielen“, nur ohne gefangene Maus)
	if ["Lasertag", "Scharf", "Verstecken", "Stichfest", "Imbiss", "Mechs", "Brücke", "Ladescreen", "Date", "Börse", "Pferde", "Quiz", "Tippzettel"].any(func(mode: String) -> bool: return what.begins_with(mode)):
		keys += ["Maus:", "Mausrad", "Klick"]
	for key: String in keys:
		_check(not text.contains(key), "%s: Hinweis nennt noch die Tastatur: %s" % [what, text])


## Zur Tastatur greifen; zurück geht es mit _button(JOY_BUTTON_Y).
func _keyboard() -> void:
	for on: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		key.pressed = on
		Input.parse_input_event(key)
	await _frames(3)


func _contains(text: String, parts: Array, what: String) -> void:
	for part: String in parts:
		_check(text.contains(part), "%s: Hinweis nennt nicht „%s“: %s" % [what, part, text])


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
	await _pad_bench_tips()
	var game := _start("mongo_fighters", 3, false)
	await _until(func() -> bool: return game._phase == game.Phase.SELECT, 2.0)
	await _frames(3)
	_names(game._hud._hint.text, ["Stick links/Stick rechts Held wählen", "A bestätigen"], "Fighters Heldenwahl")
	_check(not game._hud._hint.text.contains("Gamepad"), "Fighters: feste Knöpfe in der Heldenwahl: " + game._hud._hint.text)
	await _drop(game)
	game = _setup("mongo_fighters", 3, true)
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._training != null, 5.0)
	await _frames(3)
	# Bei hoher Bildrate liegen viele Bilder zwischen zwei Physikschritten: Der Schlag muss bis zum nächsten warten
	game.set_physics_process(false)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_X
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(5)
	_check(game._read_input(0.0)["attack"] == "light", "Fighters: Ein Schlag geht zwischen zwei Physikschritten verloren")
	await _press(JOY_BUTTON_X, false)
	game._read_input(0.0)
	game.set_physics_process(true)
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
	# Der Hinweis folgt mit dem nächsten Physikschritt. Stand die Figur schon in diesem Raum, gilt can_turn sofort, und nach einem
	# Hänger vergehen auch drei Bilder ohne Physikschritt.
	for i in 2: # physics_frame kommt vor dem Schritt
		await get_tree().physics_frame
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
	_names(game._hint_label.text, ["Wähl deine Zahl", "A bestätigt"], "Stichfest Ansage")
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
		_names(game._help.step_text() if game._target != next[0] else game._prompt.text, ["RT"] if chop else ["X"] if next[1].contains("{") else [], "Küche")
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


## Laufen, einsteigen, schießen, umlackieren, im Flugzeug Gas geben; als Monster hauen, Strahl und stampfen.
func _pad_kaiju() -> void:
	for monster: bool in [false, true]:
		var game := _setup("kaiju_alarm", 4, true)
		_go(game)
		if (game._monster == 1) != monster:
			await _drop(game)
			game = _setup_kaiju(1 if monster else 2)
		var own: PlayerAvatar = game._avatars.local_avatar
		await _frames(3)
		_names(game._perk_label.text, ["RT", "LT", "A"] if monster else ["RT", "X"], "Kaiju")
		await _check_look("Kaiju")
		var from := own.global_position
		await _axis(JOY_AXIS_LEFT_Y, -0.9)
		await _until(func() -> bool: return own.global_position.distance_to(from) > 0.4, 1.5)
		await _axis(JOY_AXIS_LEFT_Y, 0.0)
		_check(own.global_position.distance_to(from) > 0.4, "Kaiju: linker Stick bewegt die Figur nicht")
		if monster:
			if _screen:
				for attack: Array in [[0, JOY_AXIS_TRIGGER_RIGHT], [1, JOY_AXIS_TRIGGER_LEFT]]:
					await _trigger(attack[1])
					_check(game._local_cd[attack[0]] > 0.0, "Kaiju: Angriff %d kommt nicht an" % attack[0])
				await _button(JOY_BUTTON_A)
				_check(game._local_cd[2] > 0.0, "Kaiju: A stampft nicht")
		else:
			for spot: Array in [[game._tanks[0]["pos"], 1], [game._jets[0]["spot"], 2]]:
				own.teleport(spot[0], 0.0)
				game._avatars._latest[1] = [spot[0], 0.0, "idle", 0.0]
				game._switch_ready.clear()
				await _until(func() -> bool: return game._board_key != "", 1.0)
				await _button(JOY_BUTTON_X)
				_check(game._unit[1] == spot[1], "Kaiju: X steigt nicht ein (%d)" % game._unit[1])
				await _frames(2)
				_names(game._perk_label.text, ["RT", "linker Stick", "X"], "Kaiju")
				if spot[1] == 1:
					var skin: String = game._skin_of(1)
					await _button(JOY_BUTTON_Y)
					_check(game._skin_of(1) != skin, "Kaiju: Y lackiert den Panzer nicht um")
				if _screen:
					game._local_fire_cd = 0.0
					await _trigger()
					_check(game._local_fire_cd > 0.0, "Kaiju: RT schießt nicht")
				game._set_unit_all(1, 0, 40.0, true, Vector3(0, 0, 80))
		await _drop(game)


func _setup_kaiju(monster: int) -> Minigame:
	Practice.test_mode = 0
	for i in 40: # andere Saat, bis die Rolle passt
		var game := _setup("kaiju_alarm", 4, true)
		if game._monster == monster:
			_go(game)
			return game
		game.free()
		_seed += 1
	return null


## Runner: laufen, springen, ducken, Dash. Sniper: zielen, schießen, nachladen. Raus: Rauch und wechseln.
func _pad_sniper() -> void:
	var game := _setup("runner_sniper", 4, true)
	game._sniper_turns = { 1: 1 }
	_go(game)
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	var own: PlayerAvatar = game._avatars.local_avatar
	await _frames(3)
	_names(game._hint_label.text, ["LB"] if _screen else [], "Runner") # ohne Fenster steht dort „Klicken, um zu spielen“
	await _check_walk(own, "Runner")
	await _check_look("Runner")
	await _until(func() -> bool: return own.is_on_floor(), 2.0)
	await _press(JOY_BUTTON_B, true)
	_check(await _until(func() -> bool: return own.crouching, 0.5), "Runner: B duckt nicht")
	await _press(JOY_BUTTON_B, false)
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(game._dash_wait > 0.0, "Runner: LB macht keinen Dash")
	game._on_killed(1, game._snipers[0], game._points)
	await _frames(3)
	_names(game._hint_label.text, ["A", "LB", "RB"], "Runner raus")
	var index: int = game._spectate_index
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(game._spectate_index == index + 1, "Runner: RB wechselt nicht")
	var smokes: int = game._smokes.size()
	await _button(JOY_BUTTON_A)
	_check(game._smokes.size() > smokes, "Runner: A wirft keinen Rauch")
	await _drop(game)
	game = _setup("runner_sniper", 4, true)
	game._sniper_turns = { 2: 1, 3: 1, 4: 1 }
	_go(game)
	await _frames(3)
	_names(game._help.step_text(), ["LT"], "Schießstand")
	if _screen:
		await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		_check(await _until(func() -> bool: return game._scoped, 1.0), "Schießstand: LT zielt nicht")
		await _frames(2)
		_names(game._help.step_text(), ["RT"], "Schießstand")
		var pitch: float = game._pitch
		await _axis(JOY_AXIS_RIGHT_Y, 0.8)
		await _frames(4)
		await _axis(JOY_AXIS_RIGHT_Y, 0.0)
		_check(game._pitch != pitch, "Schießstand: rechter Stick zielt nicht")
		await _trigger()
		_check(game._guns[1]["bolt"].rounds() == 4, "Schießstand: RT schießt nicht")
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	if _screen: # LT ist noch gehalten: gilt sofort auch im Durchgang
		_check(await _until(func() -> bool: return game._guns[1]["aiming"], 1.0), "Sniper: gehaltenes LT zielt im Durchgang nicht")
		await _trigger()
		_check(await _until(func() -> bool: return game._guns[1]["bolt"].rounds() == 4, 1.0), "Sniper: RT schießt nicht")
		await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	else:
		(game._guns[1]["bolt"]).fire()
	await _until(func() -> bool: return game._guns[1]["bolt"].can_fire(), 3.0)
	await _frames(2)
	_names(game._hint_label.text, ["LT", "Y"] if _screen else [], "Sniper")
	await _button(JOY_BUTTON_Y)
	_check(await _until(func() -> bool: return game._guns[1]["bolt"].is_loading(), 1.0), "Sniper: Y lädt nicht nach")
	await _drop(game)


## Gejagt: laufen, Boost, Falle. Jäger: schlagen, trommeln, Schläger werfen.
func _pad_tung() -> void:
	var game := _setup("tung_sahur", 4, true)
	game.forced_hunter = 2
	_go(game)
	await _check_walk(game._avatars.local_avatar, "Tung")
	await _check_look("Tung")
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(game._cd_boost > 0.0, "Tung: LB gibt keinen Boost")
	game._carry[1] = 0
	await _frames(3)
	_names(game._help.step_text(), ["RT"], "Tung")
	if _screen:
		NetworkManager._last_requests.clear()
		await _trigger()
		_check(not game._carry.has(1), "Tung: RT wirft die Falle nicht")
	await _drop(game)
	game = _setup("tung_sahur", 4, true)
	game.forced_hunter = 1
	_go(game)
	game._grace_left = 0.0
	await _frames(3)
	await _button(JOY_BUTTON_Y)
	_check(game._cd_drum > 0.0, "Tung: Y trommelt nicht")
	if _screen:
		await _trigger()
		_check(game._cd_swing > 0.0, "Tung: RT schlägt nicht")
		await _until(func() -> bool: return game._cd_swing <= 0.0, 2.0)
		await _trigger(JOY_AXIS_TRIGGER_LEFT)
		_check(game._cd_throw > 0.0, "Tung: LT wirft den Schläger nicht")
	await _drop(game)


## Steuerkreuz und A: bedienen, Ratten verjagen, Ratten schicken. Am Ende gibt die Anzeige den Controller frei.
func _pad_imbiss() -> void:
	var game := _setup("mongo_imbiss", 4, true)
	_go(game)
	game._rules.queue[1].clear()
	game._rules.queue[1].append({ "cid": 900, "order": PackedInt32Array([1, 1, 0]), "done": PackedInt32Array([0, 0, 0]), "patience": 1.0 })
	await _until(func() -> bool: return not game._own_line().is_empty() and game._own_line()[0]["cid"] == 900, 1.0)
	await _frames(3)
	var hud: Control = game._hud
	_check(game._help.step_text().begins_with("Steuerkreuz"), "Imbiss: Hinweis nennt den Controller nicht")
	_check(get_viewport().gui_get_focus_owner() == hud.serve_buttons[1], "Imbiss: Pommes nicht markiert")
	await _button(JOY_BUTTON_A)
	await _button(JOY_BUTTON_DPAD_LEFT)
	_check(get_viewport().gui_get_focus_owner() == hud.serve_buttons[0], "Imbiss: Steuerkreuz geht nicht zur Wurst")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._rules.served[1] == 1, 1.0), "Imbiss: Kunde am Controller nicht zu bedienen")
	game._rules.rats[1] = 1
	await _until(func() -> bool: return hud.chase_button.visible, 1.0)
	await _frames(3)
	_check(get_viewport().gui_get_focus_owner() == hud.chase_button, "Imbiss: „Ratten verjagen“ nicht markiert")
	_names(hud._warning.text, ["Verjag sie"], "Imbiss")
	await _keyboard()
	_check(await _until(func() -> bool: return hud._warning.text.contains("Klick sie weg"), 1.0), "Imbiss: Warnung wechselt nicht mit dem Gerät")
	await _button(JOY_BUTTON_Y)
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._rules.rats[1] == 0, 1.0), "Imbiss: A verjagt die Ratten nicht")
	game._rules.cash[1] = 100.0
	game._rules.cash[2] = 200.0
	await _until(func() -> bool: return not hud.rat_button.disabled, 2.0)
	for button: JoyButton in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]:
		if get_viewport().gui_get_focus_owner() != hud.rat_button:
			await _button(button)
	_check(get_viewport().gui_get_focus_owner() == hud.rat_button, "Imbiss: Rattenknopf ist mit dem Steuerkreuz nicht zu erreichen")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._own_row()[game.Rules.Col.COOLDOWN] > 0.0, 1.0), "Imbiss: Ratten lassen sich nicht schicken")
	game._server_end()
	await _frames(3)
	_check(not MenuPad._node._active and not hud.is_in_group(MenuPad.WINDOW), "Imbiss: hält den Controller nach dem Ende fest")
	await _drop(game)


## Ein ganzer Einkauf ohne Maus: kaufen, Held nehmen, aufs Brett stellen, Bereit. Dann das Fundstück in Runde 2.
func _pad_taktik() -> void:
	var game := _setup("mongo_taktik", 4, true)
	_go(game)
	await _frames(4)
	_check(get_viewport().gui_get_focus_owner() == game._hud._cards[0], "Taktik: erste Karte nicht markiert")
	await _button(JOY_BUTTON_A)
	_check(game._my["units"].size() == 1, "Taktik: A kauft nicht")
	await _pad_to(game._hud.fields.button_of(0), "Taktik: Bank")
	await _button(JOY_BUTTON_A)
	_check(game._selected != 0, "Taktik: A nimmt den Helden nicht")
	await _pad_to(game._hud.fields.button_of(game.Rules.board_slot(2, 1)), "Taktik: Brett")
	await _button(JOY_BUTTON_A)
	_check(game._unit_at(game.Rules.board_slot(2, 1)) != 0, "Taktik: Held kommt nicht aufs Brett")
	await _pad_to(game._hud.ready_button(), "Taktik: Bereit")
	await _button(JOY_BUTTON_A)
	_check(game._my["ready"], "Taktik: A drückt nicht „Bereit“")
	await _frames(4)
	game._ready_at = -game.READY_PAUSE
	await _button(JOY_BUTTON_A)
	_check(not game._my["ready"], "Taktik: A nimmt „Bereit“ nicht zurück")
	game._server_begin_battle()
	await _frames(4)
	_check(get_viewport().gui_get_focus_owner() == null and not game._hud.fields.visible, "Taktik: hält den Controller im Kampf fest")
	game._server_begin_shop(1)
	await _frames(4)
	await _pad_to(game._hud._offer_cards[1], "Taktik: Fundstück")
	await _button(JOY_BUTTON_A)
	_check((game._my["offer"] as Array).is_empty(), "Taktik: A wählt kein Fundstück")
	await _drop(game)


func _pad_pillow() -> void:
	var game := _setup("kissenschlacht", 4, true)
	_go(game)
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	await _check_walk(game._avatars.local_avatar, "Kissen")
	await _check_look("Kissen")
	if _screen:
		await _trigger()
		_check(game._swing_cooldown > 0.0, "Kissen: RT schlägt nicht")
		await _trigger(JOY_AXIS_TRIGGER_LEFT)
		_check(game._throw_cooldown > 0.0, "Kissen: LT wirft nicht")
	await _drop(game)


## RB/LB wechseln den Platz; Granate: RT oder LT halten zeigt die Flugbahn, RT loslassen wirft.
func _pad_royale() -> void:
	var game := _setup("battle_royale", 2, true)
	_go(game)
	_names(Keybinds.fill(PadPlay.text(game.info.controls)), ["View Emote", "LB/RB Platz", "RT halten", "Kreuz hoch Messer", "Kreuz runter ablegen", "Kreuz rechts Inventar", "X aufheben"], "Royale")
	var spot := Vector3(26, game._map.ground_y(26, -104) + 0.02, -104)
	for id: int in game.players:
		game._phase[id] = game.Phase.GROUND
		game._avatars.force_position(id, spot + Vector3(id * 3.0, 0, 0))
	var own: PlayerAvatar = game._avatars.local_avatar
	own.global_position = spot + Vector3(3, 0, 0)
	game._own_air = true
	game._land()
	game._camera.yaw = 0.0
	game._camera.pitch = 0.1
	var combat: Node3D = game._combat
	combat.fighters[1].take_in(preload("res://minigames/battle_royale/br_rules.gd").make_item("grenade", -1, 3))
	combat.fighters[1].select(0)
	await _frames(20)
	await _check_look("Royale")
	await _pad_inventory(game)
	if _screen:
		combat._select(0)
		await _button(JOY_BUTTON_RIGHT_SHOULDER)
		_check(combat.own_selected == 1 and combat._own_item().get("kind") == "grenade", "Royale: RB nimmt nicht die Granate (Platz %d)" % combat.own_selected)
		_names(combat._hud.hint, ["RT halten"], "Royale")
		await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		_check(combat._preview.visible, "Royale: LT zeigt keine Flugbahn")
		await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		_check(not combat._preview.visible, "Royale: Flugbahn bleibt stehen")
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _frames(10)
		_check(combat._preview.visible and combat._projectiles.is_empty(), "Royale: RT halten zeigt keine Flugbahn oder wirft")
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_check(combat._projectiles.size() == 1 and not combat._preview.visible, "Royale: RT loslassen wirft nicht")
		await _frames(60)
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _button(JOY_BUTTON_LEFT_SHOULDER)
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_check(combat.own_selected == 0 and combat.fighters[1].slots[1]["count"] == 2, "Royale: LB bricht den Wurf nicht ab")
	await _drop(game)


## Inventar: Steuerkreuz rechts öffnet, alles darin geht mit Knöpfen, und im Spiel löst dabei keiner etwas aus.
func _pad_inventory(game: Minigame) -> void:
	const Rules := preload("res://minigames/battle_royale/br_rules.gd")
	var combat: Node3D = game._combat
	var inventory: Control = combat._inventory
	var fighter: RefCounted = combat.fighters[1]
	fighter.take_in(Rules.make_item("rifle", Rules.Rarity.GOLD))
	fighter.take_in(Rules.make_item("shotgun", 1))
	fighter.select(1)
	_check(await _until(func() -> bool: return combat.own_slots[3].get("kind") == "shotgun" and combat.own_selected == 1 and inventory.can_open, 2.0),
			"Inventar: der Test hat nicht, was er braucht (%s)" % [combat.own_slots])
	var kinds := func() -> Array: return [1, 2, 3, 4].map(func(i: int) -> String: return combat.own_slots[i].get("kind", ""))
	var at_server := func() -> Array: return [1, 2, 3, 4].map(func(i: int) -> String: return fighter.slots[i].get("kind", ""))
	_check(kinds.call() == ["grenade", "rifle", "shotgun", ""], "Inventar: Anfang %s" % [kinds.call()])
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(inventory.is_open(), "Inventar: Steuerkreuz rechts öffnet es nicht")
	_check(inventory.hovered() == 1, "Inventar: gewählt ist %d statt des Platzes in der Hand" % inventory.hovered())
	# Nichts davon kommt im Spiel an, und gehalten zählt auch nach dem Schließen nicht
	for button: Array in [[JOY_BUTTON_DPAD_UP, &"melee"], [JOY_BUTTON_DPAD_DOWN, &"drop"], [JOY_BUTTON_DPAD_LEFT, &"map"], [JOY_BUTTON_Y, &"reload"],
			[JOY_BUTTON_A, &"jump"], [JOY_BUTTON_X, &"interact"]]:
		inventory._cursor = 4 # leerer Platz: auch im Fenster passiert nichts
		await _press(button[0], true)
		_check(not Input.is_action_pressed(button[1]), "Inventar: %s wirkt auch im Spiel" % button[1])
		await _press(button[0], false)
	_check(combat.own_selected == 4, "Inventar: A nimmt den leeren Platz nicht in die Hand (%d)" % combat.own_selected)
	for trigger: Array in [[JOY_AXIS_TRIGGER_RIGHT, &"primary"], [JOY_AXIS_TRIGGER_LEFT, &"aim"]]:
		await _axis(trigger[0], 1.0)
		_check(not Input.is_action_pressed(trigger[1]), "Inventar: %s wirkt auch im Spiel" % trigger[1])
		await _axis(trigger[0], 0.0)
	_check(at_server.call() == ["grenade", "rifle", "shotgun", ""] and combat._projectiles.is_empty(), "Inventar: etwas ist passiert: %s" % [at_server.call()])
	# In die Hand nehmen
	inventory._cursor = 1
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(inventory.hovered() == 2 and combat.own_selected == 4, "Inventar: Steuerkreuz wählt nicht nur (%d)" % inventory.hovered())
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return combat.own_selected == 2 and fighter.selected == 2, 1.0), "Inventar: A nimmt nicht in die Hand")
	# Tauschen: aufheben, hinüber, absetzen; die Waffe bleibt in der Hand
	await _button(JOY_BUTTON_X)
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(kinds.call() == ["grenade", "rifle", "shotgun", ""], "Inventar: tauscht schon beim Wählen")
	await _button(JOY_BUTTON_X)
	_check(await _until(func() -> bool: return at_server.call() == ["grenade", "shotgun", "rifle", ""], 1.0) and kinds.call() == at_server.call(), "Inventar: Tausch kam nicht an: %s" % [at_server.call()])
	_check(combat.own_selected == 3, "Inventar: nach dem Tausch ist Platz %d in der Hand" % combat.own_selected)
	# Auf das Messer geht es nicht, B legt zurück, ein zweites Mal B schließt
	await _button(JOY_BUTTON_X)
	for i in 3:
		await _button(JOY_BUTTON_DPAD_LEFT)
	await _button(JOY_BUTTON_X)
	_check(at_server.call() == ["grenade", "shotgun", "rifle", ""] and inventory._carried == 3, "Inventar: Waffe liegt auf dem Messer")
	await _button(JOY_BUTTON_B)
	_check(inventory.is_open() and inventory._carried < 0, "Inventar: B legt nicht zurück")
	# Ablegen, auch was man nicht in der Hand hat; das Messer bleibt
	await _button(JOY_BUTTON_Y)
	inventory._cursor = 1
	await _button(JOY_BUTTON_Y)
	_check(await _until(func() -> bool: return at_server.call() == ["", "shotgun", "rifle", ""], 1.0), "Inventar: Y legt nicht ab: %s" % [at_server.call()])
	_check(not fighter.slots[0].is_empty(), "Inventar: Messer abgelegt")
	# Mit der Maus: kein Controller-Platz mehr, und der erste Druck danach tut noch nichts
	await _keyboard()
	_check(inventory.hovered() == inventory._slot_at(inventory._mouse), "Inventar: Controller-Platz gilt noch mit der Maus")
	inventory._cursor = 2
	await _button(JOY_BUTTON_Y)
	_check(at_server.call() == ["", "shotgun", "rifle", ""], "Inventar: der erste Druck legt schon etwas ab")
	# Der linke Stick läuft weiter; B schließt, duckt aber nicht
	var own: PlayerAvatar = game._avatars.local_avatar
	var from := own.global_position
	await _axis(JOY_AXIS_LEFT_X, -0.9)
	_check(await _until(func() -> bool: return own.global_position.distance_to(from) > 0.3, 2.0), "Inventar: mit offenem Fenster läuft man nicht")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _press(JOY_BUTTON_B, true)
	await _frames(3)
	_check(not inventory.is_open() and not Input.is_action_pressed("crouch"), "Inventar: B schließt nicht oder duckt dabei")
	await _press(JOY_BUTTON_B, false)
	await _press(JOY_BUTTON_B, true)
	_check(Input.is_action_pressed("crouch"), "Inventar: danach duckt B nicht mehr")
	await _press(JOY_BUTTON_B, false)
	# Start schließt nur das Fenster, im Pausenmenü geht es nicht auf
	await _button(JOY_BUTTON_DPAD_RIGHT)
	await _button(JOY_BUTTON_START)
	_check(not inventory.is_open(), "Inventar: Start schließt es nicht")
	GameManager.local_menu_open = true
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(not inventory.is_open(), "Inventar: geht im Pausenmenü auf")
	GameManager.local_menu_open = false
	# Hinweise
	for entry: Array in [["Tab: Inventar", "Kreuz rechts: Inventar", "Steuerkreuz rechts: Inventar"], ["Tab: zurück ins Spiel", "B: zurück", "Kreis: zurück"],
			["Ziehen: umsortieren   ·   Klick: in die Hand   ·   1–5 über einem Gegenstand: auf diesen Platz", "A: in die Hand   ·   X: aufheben", "Kreuz: in die Hand   ·   Quadrat: aufheben"]]:
		await _shows_all(func() -> String: return Keybinds.fill(Loc.t(PadPlay.text(entry[0]))), [entry[1]], [entry[2]], [entry[0]], "Royale Inventar")
	fighter.slots[2] = {}
	fighter.slots[3] = {}
	fighter.take_in(Rules.make_item("grenade", -1, 3))
	fighter.select(0)
	await _until(func() -> bool: return combat.own_slots[1].get("kind") == "grenade" and combat.own_selected == 0, 2.0)


## RT Gas, LT Bremse, Stick lenkt, A springt, B Boost, Y Ballkamera, RB zurückschauen.
func _pad_rocket() -> void:
	var game := _setup("rocket_mongos", 4, true)
	_go(game)
	await _until(func() -> bool: return game._phase == game.Phase.PLAY, 3.0)
	await _frames(2)
	_names(game._hint_label.text, ["RT", "LT", "Stick links", "A springen", "B Boost", "Y Ballkamera"], "Rocket")
	var car: RefCounted = game._car
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return car.vel.dot(car.forward_flat()) > 3.0, 2.0), "Rocket: RT gibt kein Gas")
	await _axis(JOY_AXIS_LEFT_X, -0.9)
	_check(await _until(func() -> bool: return absf(car.steer_shown) > 0.2, 1.0), "Rocket: Stick lenkt nicht")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _press(JOY_BUTTON_B, true)
	_check(await _until(func() -> bool: return car.boosting, 1.0), "Rocket: B boostet nicht")
	await _press(JOY_BUTTON_B, false)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(game._look_back, "Rocket: RB schaut nicht zurück")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _button(JOY_BUTTON_Y)
	_check(not game._ball_cam, "Rocket: Y schaltet die Ballkamera nicht um")
	await _until(func() -> bool: return car.on_ground, 2.0)
	await _press(JOY_BUTTON_A, true)
	_check(await _until(func() -> bool: return not car.on_ground, 1.0), "Rocket: A springt nicht")
	await _press(JOY_BUTTON_A, false)
	await _until(func() -> bool: return car.on_ground, 3.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return car.vel.dot(car.forward_flat()) < -1.0, 4.0), "Rocket: LT bremst nicht")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _drop(game)


## Beide Sticks zielen, RT lädt und schießt, LT bricht ab.
## Zeiger mit dem Stick, RT zieht eine Rampe, LT reißt sie ab, LB/RB Baustoff, Y Probefahrt
func _pad_bridge() -> void:
	var game := _setup("brueckenbauer", 4, false)
	_go(game)
	await _frames(3)
	_names(_texts(game.help._card), ["LB / RB", "RT", "Beliebiger Knopf"], "Brücke, Einführung")
	game.help.clear() # Karte „So geht's“
	var bau: Node = game._bau
	_names(bau._hint.text, ["RT", "LT", "LB", "RB", "Y"], "Brücke")
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(bau._kind == 1, "Brücke: RB wechselt den Baustoff nicht")
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(bau._kind == 0, "Brücke: LB wechselt den Baustoff nicht zurück")
	if game.can_capture_mouse():
		await _frames(30)
		_check(bau._hover == Vector2i.ZERO, "Brücke: Der Zeiger beginnt nicht am Start")
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		var before: Vector2 = bau._pad_at
		await _axis(JOY_AXIS_LEFT_X, 1.0)
		await _axis(JOY_AXIS_LEFT_X, 0.0)
		_check(bau._pad_at.x > before.x + 5.0 and is_equal_approx(bau._pad_at.y, before.y), "Brücke: Stick bewegt den Zeiger nicht")
		bau._pad_at = bau._screen(Vector2(1.5, 0.5))
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_check(bau.current_plan() == PackedInt32Array([0, 0, 0, 1, 1]), "Brücke: RT zieht keine Rampe: %s" % [bau.current_plan()])
		await _button(JOY_BUTTON_Y)
		_check(bau._test_time >= 0.0, "Brücke: Y startet keine Probefahrt")
		bau._pad_at = bau._screen(Vector2(0.75, 0.25))
		await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		_check(bau.current_plan().is_empty() and bau._test_time < 0.0, "Brücke: LT reißt nicht ab")
	await _drop(game)


func _pad_billiard() -> void:
	var game := _setup("schwerkraft_billard", 4, true)
	_go(game)
	await _frames(3)
	_names(game._hint_label.text, ["rechter Stick", "RT", "LT"], "Billard")
	for stick: Array in [[JOY_AXIS_RIGHT_X, 0.0], [JOY_AXIS_LEFT_Y, PI / 2.0]]:
		await _axis(stick[0], 1.0)
		_check(absf(angle_difference(game._aim_angle, stick[1])) < 0.05, "Billard: Stick zielt falsch: %.2f" % game._aim_angle)
		await _axis(stick[0], 0.0)
		_check(absf(angle_difference(game._aim_angle, stick[1])) < 0.05, "Billard: Richtung geht beim Loslassen verloren")
	if game.can_capture_mouse():
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		_check(game._charging, "Billard: RT lädt nicht")
		await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		_check(not game._charging, "Billard: LT bricht nicht ab")
		await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_check(game._moons[0].version == 0, "Billard: abgebrochener Schuss zählt")
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_check(game._moons[0].version == 1, "Billard: Loslassen schießt nicht")
	await _drop(game)


## Bauen mit Steuerkreuz und A, dann laufen, schießen, Arm und Modul.
func _pad_mechs() -> void:
	var game := _setup("mongo_mechs", 4, true)
	var arms: Array[Button] = []
	_go(game) # würfelt die Teile, deshalb erst danach festlegen
	game._options["arm"] = ["schild", "faust", "duese"]
	game._fill_build_panel()
	await _frames(4)
	_names(game._help.step_text() + game._hint_label.text, ["Steuerkreuz"], "Mechs")
	for arm: String in ["faust", "duese"]:
		if game._option_buttons.has("arm:" + arm):
			arms.append(game._option_buttons["arm:" + arm])
	_check(arms.size() == 2, "Mechs: kein Arm mit Knopf zur Wahl")
	for button: Button in arms:
		_check(button.tooltip_text.begins_with("LT: "), "Mechs: Beschreibung nennt den Knopf nicht: " + button.tooltip_text)
	await _keyboard()
	for button: Button in arms:
		_check(button.tooltip_text.begins_with("Rechtsklick: "), "Mechs: Beschreibung nennt die Maus nicht: " + button.tooltip_text)
	await _button(JOY_BUTTON_Y)
	var goal := ""
	for id: String in game._options["weapon"]:
		if game._loadouts[1]["weapon"] != id:
			goal = id
	await _pad_to(game._option_buttons["weapon:" + goal], "Mechs: Waffe")
	await _button(JOY_BUTTON_A)
	_check(game._loadouts[1]["weapon"] == goal, "Mechs: A wählt kein Teil")
	_names(game._help.step_text(), ["RT"], "Mechs")
	await _pad_to(game._ready_button, "Mechs: Fertig")
	await _button(JOY_BUTTON_A)
	_check(game._ready_ids.has(1), "Mechs: A drückt nicht „Fertig!“")
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	await _frames(3)
	_check(not MenuPad._node._active, "Mechs: Bauleiste hält den Controller im Kampf fest")
	_names(game._help.step_text(), ["RT", "X"], "Mechs")
	var own: PlayerAvatar = game._avatars.local_avatar
	var from := own.global_position
	await _axis(JOY_AXIS_LEFT_Y, -0.9)
	await _until(func() -> bool: return own.global_position.distance_to(from) > 0.4, 1.5)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	_check(own.global_position.distance_to(from) > 0.4, "Mechs: linker Stick bewegt den Mech nicht")
	await _check_look("Mechs")
	if _screen:
		await _until(func() -> bool: return game._fire_cooldown <= 0.0, 2.0)
		await _trigger()
		await _trigger(JOY_AXIS_TRIGGER_LEFT)
		await _button(JOY_BUTTON_X)
		for action: StringName in [&"primary", &"aim", &"interact"]:
			_check(game._used.has(action), "Mechs: %s kommt nicht an" % action)
	await _drop(game)


## A schiebt an, dann Stick, RT ducken, LT bremsen.
func _pad_soapbox() -> void:
	var game := _setup("seifenkiste", 4, true)
	_go(game)
	await _frames(3)
	_check(Keybinds.label(&"jump") == "A", "Seifenkiste: Tastenbild zeigt nicht A")
	for i in 3:
		await _button(JOY_BUTTON_A)
	_check(is_equal_approx(game._push, 3 * game.PUSH_PER_PRESS), "Seifenkiste: A schiebt nicht an")
	await _until(func() -> bool: return game._rolling, 5.0)
	await _frames(3)
	_names(game._hint_label.text, ["Stick links", "RT ducken", "LT bremsen"], "Seifenkiste")
	await _axis(JOY_AXIS_LEFT_X, 0.9)
	_check(await _until(func() -> bool: return game._steer < -0.3, 1.0), "Seifenkiste: Stick lenkt nicht")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _axis(JOY_AXIS_LEFT_Y, -0.9)
	_check(not game._tuck, "Seifenkiste: Stick nach vorn duckt beim Lenken")
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return game._tuck, 1.0), "Seifenkiste: RT duckt nicht")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(Input.is_action_pressed(&"move_back"), "Seifenkiste: LT bremst nicht")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(game._look_back, "Seifenkiste: RB schaut nicht zurück")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _drop(game)


## Mit dem Steuerkreuz zu diesem Element: immer in die Richtung, in der es liegt.
func _pad_to(goal: Control, what: String) -> void:
	for i in 24:
		var focus := get_viewport().gui_get_focus_owner()
		if focus == goal or focus == null:
			break
		var way := goal.get_global_rect().get_center() - focus.get_global_rect().get_center()
		var across := absf(way.x) > absf(way.y) if i % 5 != 4 else absf(way.x) <= absf(way.y) # hängt es, erst die andere Richtung
		var button := JOY_BUTTON_DPAD_RIGHT if way.x > 0.0 else JOY_BUTTON_DPAD_LEFT
		if not across:
			button = JOY_BUTTON_DPAD_DOWN if way.y > 0.0 else JOY_BUTTON_DPAD_UP
		await _button(button)
	_check(get_viewport().gui_get_focus_owner() == goal, what + " ist mit dem Steuerkreuz nicht zu erreichen")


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


## Was jedes der Laufspiele braucht: Hinweis zum Gerät (auch mitten in der Runde), laufen, springen, umschauen.
func _pad_runner(game: Minigame, what: String, pad_texts: Array, key_texts: Array) -> void:
	var own: PlayerAvatar = game._avatars.local_avatar
	await _frames(3)
	_names(game._hint_label.text, pad_texts, what)
	await _keyboard()
	_contains(game._hint_label.text, key_texts, what + " Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	_contains(game._hint_label.text, pad_texts.map(func(text: String) -> String:
		return PadPlay.SONY.get(text.get_slice(" ", 0), text.get_slice(" ", 0)) + text.trim_prefix(text.get_slice(" ", 0))), what + " PlayStation")
	MenuPad.sony = false
	await _frames(2)
	await _check_walk(own, what)
	await _check_look(what)


## Ausgeschieden: RB und LB wechseln, wem man zuschaut, der Hinweis nennt sie.
func _pad_spectate(game: Minigame, what: String) -> void:
	await _frames(3)
	_check(not game._alive.has(1), what + ": nicht ausgeschieden")
	_names(game._hint_label.text, ["LB", "RB"], what + " raus")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(game._spectate_index == step[1], "%s: Zuschauen steht auf %d statt %d" % [what, game._spectate_index, step[1]])
		_check(game._camera.target == game._avatars.get_avatar(game._alive[step[1]]), what + ": Kamera folgt dem Falschen")


## RT kommt als primary an (ohne Fenster), mit gefangener Maus wirkt es auch: works.
func _pad_primary(what: String, works: Callable, button := &"RT") -> void:
	if button == &"RT":
		await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	else:
		await _press(JOY_BUTTON_LEFT_SHOULDER, true)
	_check(Input.is_action_pressed(&"primary" if button == &"RT" else &"dash"), "%s: %s kommt nicht an" % [what, button])
	_check(not _screen or works.call(), "%s: %s wirkt nicht" % [what, button])
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _press(JOY_BUTTON_LEFT_SHOULDER, false)


func _pad_tiles() -> void:
	var game := _setup("plattform_fallen", 4, false)
	await _pad_hint_before_start(game, ["linker Stick laufen", "A springen", "rechter Stick: Kamera"])
	_go(game)
	await _check_walk(game._avatars.local_avatar, "Plattform")
	await _check_look("Plattform")
	game._eliminate([1] as Array[int])
	await _pad_spectate(game, "Plattform")
	await _drop(game)


## Dieser Hinweis steht nur bis zum Start da.
func _pad_hint_before_start(game: Minigame, wanted: Array) -> void:
	# Der Hinweis folgt mit dem nächsten Physikschritt, auf einem ausgelasteten Rechner vergehen Bilder ohne einen
	await _until(func() -> bool: return game._hint_label.text.contains("linker Stick"), 1.0)
	_names(game._hint_label.text, wanted, "Plattform")
	await _keyboard()
	await _until(func() -> bool: return game._hint_label.text.contains("WASD"), 1.0)
	_contains(game._hint_label.text, ["WASD laufen", "Leertaste springen", "Maus: Kamera"], "Plattform Tastatur")
	await _button(JOY_BUTTON_Y)


func _pad_sand() -> void:
	var game := _setup("sand_run", 4, false)
	game._elapsed = -30.0 # der Sand trägt noch
	_go(game)
	await _pad_runner(game, "Sand Run", ["A springt"], ["Leertaste springt"])
	game._eliminate([1] as Array[int])
	await _pad_spectate(game, "Sand Run")
	await _drop(game)


func _pad_lava() -> void:
	var game := _setup("bodenlava", 4, false)
	game._camera.yaw += PI / 4.0 # genau links und rechts der Figur stehen gleich höhere Blöcke
	_go(game)
	await _pad_runner(game, "Bodenlava", ["A springen"], ["WASD laufen", "Leertaste springen", "Maus: Kamera"])
	game._elapsed = 8.0
	await _until(func() -> bool: return game._hint_label.text.contains("stampfen"), 1.0)
	_names(game._hint_label.text, ["RT: stampfen"], "Bodenlava")
	# Am Start steht man auf dem Kraterboden, stampfen kann man nur auf einem Block
	var own: PlayerAvatar = game._avatars.local_avatar
	own.teleport(game._plan.top(0, game._clock) + Vector3(0, 0.05, 0), 0.0)
	await _frames(3)
	await _until(func() -> bool: return own.is_on_floor(), 1.0)
	_check(game._plan.under(own.global_position, game._clock) == 0, "Bodenlava: steht nicht auf dem Block")
	await _pad_primary("Bodenlava", func() -> bool: return game.stomp_left(1) > 0.0)
	game._eliminate([1] as Array[int])
	await _pad_spectate(game, "Bodenlava")
	await _drop(game)


func _pad_sumo() -> void:
	var game := _setup("sumo_ring", 4, false)
	_go(game)
	await _frames(3)
	if _screen: # ohne gefangene Maus steht dort „Klicken, um zu spielen“
		_names(game._hint_label.text, ["linker Stick rutschen", "RT / LB rempeln", "A springen"], "Sumo")
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	var own: PlayerAvatar = game._avatars.local_avatar
	await _check_walk(own, "Sumo")
	await _check_look("Sumo")
	for button: StringName in [&"RT", &"LB"]:
		game._dash_cooldown = 0.0
		own.velocity = Vector3.ZERO
		await _until(func() -> bool: return own.is_on_floor(), 1.0)
		await _pad_primary("Sumo", func() -> bool: return game._dash_cooldown > 0.0, button)
	game._eliminate(1, "raus")
	await _pad_spectate(game, "Sumo")
	await _drop(game)


func _pad_paint() -> void:
	var game := _start("malerei", 4, false)
	await _frames(3)
	if _screen:
		_names(game._hint_label.text, ["RT: Farbbombe"], "Malerei")
	await _check_walk(game._avatars.local_avatar, "Malerei")
	await _check_look("Malerei")
	await _pad_primary("Malerei", func() -> bool: return game._bomb_cooldown > 0.0)
	await _drop(game)


## RT oder A senkt die Lanze: im Probe-Ritt und im Duell.
func _pad_knights() -> void:
	var game := _setup("ritterturnier", 2, true)
	_go(game)
	await _frames(3)
	_check(game._state == game.State.PRACTICE, "Ritter: kein Probe-Ritt")
	_names(game._hint_label.text, ["RT oder A drücken"], "Ritter")
	_names(_texts(game._help._card), ["RT oder A drücken"], "Ritter Karte")
	await _keyboard()
	_contains(game._hint_label.text, ["Linksklick oder Leertaste drücken"], "Ritter Tastatur")
	_contains(_texts(game._help._card), ["Linksklick oder Leertaste drücken"], "Ritter Karte Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	_contains(game._hint_label.text, ["R2 oder Kreuz drücken"], "Ritter PlayStation")
	MenuPad.sony = false
	for button: StringName in [&"A", &"RT"]:
		game._practice_shown = 0.0
		if button == &"A":
			await _button(JOY_BUTTON_A)
		else:
			await _trigger()
		_check(game._practice_shown > 0.0, "Ritter: %s senkt die Lanze im Probe-Ritt nicht" % button)
	for button: StringName in [&"RT", &"A"]: # zwei Ritte
		game._timer = 0.0
		if game._state == game.State.PRACTICE:
			_check(await _until(func() -> bool: return game._duel.has(1), 2.0), "Ritter: kein Duell")
		else:
			_check(await _until(func() -> bool: return game._state in [game.State.INTRO, game.State.CHARGE], 2.0), "Ritter: kein zweiter Ritt")
		# Der Ritt läuft nach der Wanduhr: jetzt losreiten, sonst ist er auf einem langsamen Rechner vor dem Druck vorbei
		game._start = game._server_time() - 0.1
		await _frames(2)
		_names(game._hint_label.text, ["RT oder A: Lanze senken!"], "Ritter im Duell")
		_check(not game._locked_local, "Ritter: Lanze ohne Knopf gesenkt")
		game._start = game._server_time() - 0.1
		if button == &"A":
			await _button(JOY_BUTTON_A)
		else:
			await _trigger()
		_check(game._locked_local, "Ritter: %s senkt die Lanze im Duell nicht" % button)
		_check(await _until(func() -> bool: return game._state in [game.State.PASS_RESULT, game.State.RESULT], 10.0), "Ritter: der Ritt endet nicht")
		if game._state == game.State.RESULT: # Volltreffer: kein zweiter Ritt
			break
	await _drop(game)


## Stick steuert (hinten = rückwärts), A pingt, RT schießt; wer zuschaut, wechselt mit LB/RB das Boot.
func _pad_sonar() -> void:
	var game := _start("uboot_sonar", 4, false)
	await _frames(3)
	_names(game._hint_label.text, ["linker Stick steuern", "A Sonar-Ping", "RT Torpedo"], "Sonar")
	await _keyboard()
	_contains(game._hint_label.text, ["WASD steuern", "Leertaste Sonar-Ping", "Linksklick Torpedo"], "Sonar Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	_contains(game._hint_label.text, ["linker Stick steuern", "Kreuz Sonar-Ping", "R2 Torpedo"], "Sonar PlayStation")
	MenuPad.sony = false
	await _frames(2)
	var boat: Dictionary = game._subs[1]
	for step: Array in [[JOY_AXIS_LEFT_Y, -1.0, "throttle", 1.0], [JOY_AXIS_LEFT_Y, 1.0, "throttle", -1.0],
			[JOY_AXIS_LEFT_X, 1.0, "rudder", 1.0], [JOY_AXIS_LEFT_X, -1.0, "rudder", -1.0]]:
		await _axis(step[0], step[1])
		_check(await _until(func() -> bool: return boat[step[2]] * step[3] > 0.5, 1.0), "Sonar: Stick %s wirkt nicht (%s)" % [step, boat[step[2]]])
		await _axis(step[0], 0.0)
	await _button(JOY_BUTTON_A)
	_check(game._ping_cooldown > 0.0 and game.event_counts["ping"] == 1, "Sonar: A pingt nicht")
	await _trigger()
	_check(game._fire_cooldown > 0.0 and game.event_counts["torpedo"] == 1, "Sonar: RT schießt nicht")
	game.players.erase(1) # ab hier nur Zuschauer
	await _frames(2)
	_names(game._hint_label.text, ["LB / RB"], "Sonar zuschauen")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(game._spectate == step[1], "Sonar: Zuschauen steht auf %d statt %d" % [game._spectate, step[1]])
	await _drop(game)


## Zu Fuß zur Flak, X setzt sich, der Stick richtet, LT fein, RT feuert, Y lädt nach, X steht wieder auf.
func _pad_flak() -> void:
	var game := _start("flugabwehr", 4, false)
	game._start_local += 600.0 # Die Runde läuft nach der Wanduhr: So setzt einen auch auf einem langsamen Rechner niemand von selbst hin
	var own: PlayerAvatar = game._avatars.local_avatar
	await _check_walk(own, "Flak")
	await _check_look("Flak")
	var free := -1
	for i: int in game._rules.stations.size():
		if game._rules.stations[i]["team"] == game._team and game._rules.stations[i]["id"] < 0:
			free = i
	own.teleport(game._rules.stations[free]["pos"] + game.LEAVE_OFFSET, 0.0)
	_check(await _until(func() -> bool: return game._status_label.text.contains("an die Flak setzen"), 1.0), "Flak: steht nicht am Geschütz")
	_names(game._status_label.text, ["X: an die Flak"], "Flak")
	await _button(JOY_BUTTON_X)
	_check(game._own >= 0, "Flak: X setzt sich nicht")
	_names(game._role_label.text, ["X: verlassen"], "Flak am Gerät")
	await _keyboard()
	_contains(game._role_label.text, ["E: verlassen"], "Flak am Gerät, Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_X)
	_contains(game._role_label.text, ["Quadrat: verlassen"], "Flak am Gerät, PlayStation")
	MenuPad.sony = false
	await _frames(2)
	_check(game._own >= 0, "Flak: ein Druck gleich nach dem Hinsetzen steht wieder auf")
	var gun: int = game._own
	for step: Array in [[JOY_AXIS_LEFT_X, 1.0, 0, -1.0], [JOY_AXIS_LEFT_X, -1.0, 0, 1.0], [JOY_AXIS_LEFT_Y, -1.0, 1, 1.0], [JOY_AXIS_LEFT_Y, 1.0, 1, -1.0]]:
		await _axis(step[0], step[1])
		_check(await _until(func() -> bool: return game._own_speed[step[2]] * step[3] > 0.5, 1.0), "Flak: Stick %s richtet nicht (%s)" % [step, game._own_speed])
		await _axis(step[0], 0.0)
		await _until(func() -> bool: return game._own_speed.length() < 0.01, 1.0)
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _until(func() -> bool: return absf(game._own_speed.x) > 1.0, 1.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return absf(game._own_speed.x) < 0.5 and absf(game._own_speed.x) > 0.2, 1.0), "Flak: LT richtet nicht fein (%s)" % game._own_speed)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return game._mag < game.Rules.MAGAZINE, 1.0), "Flak: RT feuert nicht")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var rounds: int = game._mag
	await _frames(20)
	_check(game._mag == rounds, "Flak: feuert nach dem Loslassen weiter")
	await _button(JOY_BUTTON_Y)
	_check(game._reload_left > 0.0, "Flak: Y lädt nicht nach")
	await _until(func() -> bool: return game._seat_lock_left <= 0.0 and not game._seat_locked(1), 2.0)
	await _button(JOY_BUTTON_X)
	_check(game._own < 0 and game._rules.stations[gun]["id"] < 0, "Flak: X steht nicht auf")
	await _drop(game)


## Rechter Stick zielt, RT halten und loslassen schlägt, LT bricht ab; nach dem Einlochen wechseln LB/RB den Ball.
func _pad_golf() -> void:
	var game := _start("chaos_minigolf", 4, false)
	await _frames(3)
	_names(game._hint_label.text, ["rechter Stick: zielen", "RT halten", "LT: abbrechen"], "Minigolf")
	await _keyboard()
	_contains(game._hint_label.text, ["Maus: zielen", "Linksklick halten", "Rechtsklick: abbrechen"], "Minigolf Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	_contains(game._hint_label.text, ["rechter Stick: zielen", "R2 halten", "L2: abbrechen"], "Minigolf PlayStation")
	MenuPad.sony = false
	await _frames(2)
	var yaw: float = game._camera.yaw
	await _check_look("Minigolf")
	_check(not _screen or absf(angle_difference(yaw, game._camera.yaw)) > 0.01, "Minigolf: rechter Stick zielt nicht")
	await _until(func() -> bool: return game._can_shoot(1), 2.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(Input.is_action_pressed(&"primary") and (not _screen or game._charging), "Minigolf: RT lädt nicht")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(Input.is_action_pressed(&"aim") and not game._charging, "Minigolf: LT bricht nicht ab")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(game._balls[0].strokes == 0, "Minigolf: abgebrochener Schlag zählt")
	await _trigger()
	_check(not _screen or await _until(func() -> bool: return game._balls[0].strokes == 1, 1.0), "Minigolf: Loslassen schlägt nicht")
	game._balls[0].state = game.Course.State.HOLED
	await _frames(2)
	_names(game._hint_label.text, ["LB/RB: zuschauen"], "Minigolf eingelocht")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(game._view == step[1] and game._followed() == step[1], "Minigolf: Zuschauen steht auf %d statt %d" % [game._view, step[1]])
	await _drop(game)


## Der Fokus (und der Leuchtrahmen des Controllers) liegt auf control.
func _marked(control: Control, what: String) -> void:
	_check(await _until(func() -> bool: return get_viewport().gui_get_focus_owner() == control and MenuPad._node._active, 1.0),
			"%s: nicht markiert, sondern %s" % [what, get_viewport().gui_get_focus_owner()])


## Ausgeschieden in Mongo Fighters: Stick oder Steuerkreuz links/rechts tippt, LB/RB wechselt weiter die Arena.
func _pad_bench_tips() -> void:
	var game := _setup("mongo_fighters", 8, false)
	_choose_heroes(game)
	_go(game)
	await _until(func() -> bool: return game._phase == game.Phase.INTRO, 5.0)
	for i: int in game._fights.size():
		var fight: Dictionary = game._fights[i]
		var loser: int = 1 if 1 in [fight["a"], fight["b"]] else fight["b"]
		game._end_fight(i, fight["a"] if loser == fight["b"] else fight["b"], loser, "K.O.!")
	_check(await _until(func() -> bool:
		if not game._hud.tips.is_open:
			game._timer = 0.0
		return game._hud.tips.is_open, 5.0), "Tippzettel: geht nicht auf")
	game._tips_left = 1000.0 # der Annahmeschluss soll den Test nicht einholen
	game._timer = 1000.0
	_check(game._fights.size() == 2, "Tippzettel: %d statt 2 Kämpfe" % game._fights.size())
	await _shows_all(game._hud.tips.hint, ["Stick links / Stick rechts tippt"], ["Stick links / Stick rechts tippt"], ["Klick oder A / D"], "Tippzettel")
	await _axis(JOY_AXIS_LEFT_X, -1.0)
	_check(await _until(func() -> bool: return game._my_picks == { 0: game._fights[0]["a"] }, 1.0), "Tippzettel: Stick links tippt nicht (%s)" % game._my_picks)
	for i in 5: # gehalten zählt einmal
		await get_tree().physics_frame
	_check(game._my_picks.size() == 1, "Tippzettel: der gehaltene Stick tippt weiter")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(await _until(func() -> bool: return game._my_picks.get(1, -1) == game._fights[1]["b"], 1.0), "Tippzettel: Steuerkreuz rechts tippt nicht (%s)" % game._my_picks)
	var watch: int = game._watch
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(await _until(func() -> bool: return game._watch != watch, 1.0), "Tippzettel: RB wechselt die Arena nicht mehr")
	await _drop(game)


## Wartet, bis der Text alle Teile nennt (Anzeigen folgen dem Gerät mit dem nächsten Bild oder Physikschritt).
func _shows(read: Callable, parts: Array, what: String) -> void:
	await _until(func() -> bool: return parts.all(func(part: String) -> bool: return (read.call() as String).contains(part)), 1.0)
	_contains(read.call(), parts, what)


## Dieselbe Anzeige mit Tastatur, PlayStation- und Xbox-Controller; am Ende gilt der Xbox-Controller.
func _shows_all(read: Callable, xbox: Array, sony: Array, keys: Array, what: String) -> void:
	await _shows(read, xbox, what)
	_names(read.call(), xbox, what)
	await _keyboard()
	await _shows(read, keys, what + " Tastatur")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	await _shows(read, sony, what + " PlayStation")
	MenuPad.sony = false
	await _shows(read, xbox, what + " wieder Xbox")


## Nichts zu wählen: Die Anzeige hält den Controller nicht fest.
func _free(what: String) -> void:
	_check(await _until(func() -> bool: return not MenuPad._node._active, 1.0), what + ": hält den Controller fest")


## Steuerkreuz wählt die Antwort, A nimmt sie; zwischen den Fragen ist der Controller frei.
func _pad_date() -> void:
	var game := _start("mongo_date", 4, false)
	var hud: Control = game._hud
	await _free("Date Begrüßung")
	for number in 2:
		while game._state != game.State.QUESTION or game._number != number:
			game._timer = 0.0
			await get_tree().physics_frame
		await _marked(get_viewport().gui_get_focus_owner() if number > 0 else hud.button(0), "Date, Frage %d" % (number + 1))
		if number == 0:
			await _shows_all(hud.feedback_text, ["Steuerkreuz und A"], ["Steuerkreuz und Kreuz"], ["Klick die Antwort an"], "Date")
			await _button(JOY_BUTTON_DPAD_RIGHT)
			await _marked(hud.button(1), "Date rechts")
			await _button(JOY_BUTTON_DPAD_DOWN)
			await _marked(hud.button(3), "Date runter")
		var wanted: int = hud._buttons.find(get_viewport().gui_get_focus_owner())
		_check(game._own_choice < 0, "Date: Antwort ohne A eingeloggt")
		await _button(JOY_BUTTON_A)
		_check(await _until(func() -> bool: return game._choices.get(1, -1) == wanted, 1.0), "Date: A nimmt die Antwort nicht (%s)" % game._choices)
		await _free("Date eingeloggt")
	await _drop(game)


## A kauft und verkauft; das Knopfzeichen steht nur am Controller da.
func _pad_market() -> void:
	var game := _start("mongo_boerse", 4, false)
	var hud: Control = game._hud
	await _free("Börse mit Erklärkarte")
	game._help.clear() # Karte zugemacht: Die Börse öffnet
	await _marked(hud.button, "Börse")
	var glyph: Control = hud.button.get_node("Glyph")
	_check(glyph.is_visible_in_tree() and glyph.caption() == "A", "Börse: kein Knopfzeichen")
	await _keyboard()
	_check(await _until(func() -> bool: return not glyph.visible, 1.0), "Börse: Knopfzeichen auch ohne Controller")
	MenuPad.sony = true
	await _button(JOY_BUTTON_Y)
	_check(glyph.visible and glyph.caption() == "", "Börse: kein PlayStation-Zeichen")
	MenuPad.sony = false
	for invested: bool in [true, false]:
		await _button(JOY_BUTTON_A)
		_check(await _until(func() -> bool: return game._is_invested() == invested, 1.0), "Börse: A %s nicht" % ("kauft" if invested else "verkauft"))
	game._running = false
	game._refresh_hud()
	await _free("Börse nach Handelsschluss")
	await _drop(game)


## Steuerkreuz wählt das Pferdemädchen, A setzt darauf.
func _pad_horses() -> void:
	var game := _start("pferderennen", 4, false)
	await _marked(game._buttons[0], "Pferde")
	await _shows_all(func() -> String: return game._title_label.text, ["Steuerkreuz und A"], ["Steuerkreuz und Kreuz"], ["Taste 1–5"], "Pferde")
	for i: int in [1, 2]:
		await _button(JOY_BUTTON_DPAD_RIGHT)
		await _marked(game._buttons[i], "Pferde rechts")
	_check(game._my_pick < 0, "Pferde: ohne A gesetzt")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._my_pick == 2 and game._picks.get(1, -1) == 2, 1.0), "Pferde: A setzt nicht (%d)" % game._my_pick)
	await _free("Pferde gesetzt")
	await _drop(game)


## Antworten mit Steuerkreuz und A; der Regler geht in feinen Schritten und gehalten immer schneller.
func _pad_quiz() -> void:
	const Bank := preload("res://minigames/wissensabfrage/question_bank.gd")
	var game := _start("wissensabfrage", 4, false)
	var hud: Control = game._hud
	var kinds := {}
	while kinds.size() < 2:
		for q: Dictionary in Bank.pick(10):
			kinds[q["type"]] = q
	game._questions = [kinds["choice"], kinds["estimate"], kinds["choice"]]
	await _free("Quiz vor der Frage")
	await _quiz_question(game, 1)
	await _marked(hud._choice_buttons[0], "Quiz")
	await _shows_all(func() -> String: return hud._status.text, ["Steuerkreuz wählt, A loggt ein"], ["Steuerkreuz wählt, Kreuz loggt ein"], ["Geantwortet: 0/4"], "Quiz")
	await _keyboard()
	_check(not hud._status.text.contains("Steuerkreuz"), "Quiz: Hinweis zum Controller mit der Tastatur")
	await _button(JOY_BUTTON_Y)
	await _button(JOY_BUTTON_DPAD_RIGHT)
	await _marked(hud._choice_buttons[1], "Quiz rechts")
	await _button(JOY_BUTTON_DPAD_DOWN)
	await _marked(hud._choice_buttons[3], "Quiz runter")
	_check(game._answers.is_empty(), "Quiz: ohne A eingeloggt")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._answers.get(1, -1.0) == 3.0, 1.0), "Quiz: A loggt nicht ein (%s)" % game._answers)
	await _free("Quiz eingeloggt")
	# Schätzfrage
	await _quiz_question(game, 2)
	await _marked(hud._slider, "Quiz Regler")
	await _shows(func() -> String: return hud._status.text, ["Steuerkreuz stellt den Regler"], "Quiz Schätzfrage")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var fine: float = hud._slider.value - 0.5
	_check(fine > 0.0005 and fine < 0.01, "Quiz: ein Druck stellt den Regler um %.4f" % fine)
	await _press(JOY_BUTTON_DPAD_RIGHT, true)
	_check(await _until(func() -> bool: return hud._slider.value > 0.9, 15.0), "Quiz: Halten stellt den Regler nur auf %.3f" % hud._slider.value)
	await _press(JOY_BUTTON_DPAD_RIGHT, false)
	var before: float = hud._slider.value
	await _button(JOY_BUTTON_DPAD_LEFT)
	_check(is_equal_approx(before - hud._slider.value, fine), "Quiz: nach dem Halten ist ein Druck nicht wieder fein (%.4f)" % (before - hud._slider.value))
	await _button(JOY_BUTTON_DPAD_DOWN)
	await _marked(hud._lock_button, "Quiz Einloggen")
	var guess: float = Bank.from_slider(hud._q, hud._slider.value)
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._answers.has(1), 1.0) and is_equal_approx(game._answers[1], guess), "Quiz: Schätzung kommt nicht an (%s)" % game._answers)
	await _free("Quiz Schätzung eingeloggt")
	await _quiz_question(game, 3)
	_check(await _until(func() -> bool: return hud._choice_buttons.has(get_viewport().gui_get_focus_owner()), 1.0), "Quiz: nach der Schätzfrage keine Antwort markiert")
	await _drop(game)


func _quiz_question(game: Minigame, number: int) -> void:
	await _until(func() -> bool:
		if game._number != number or game._state != game.State.QUESTION:
			game._timer = 0.0
		return game._number == number and game._state == game.State.QUESTION, 5.0)


## Eine Taste kommt als Aktion an, auch ohne Fenster. Ob sie wirkt, zeigt sich nur mit gefangener Maus: works.
func _acts(what: String, action: StringName, works: Callable, button := JOY_BUTTON_INVALID, axis := JOY_AXIS_TRIGGER_RIGHT) -> void:
	if button != JOY_BUTTON_INVALID:
		await _press(button, true)
	else:
		await _axis(axis, 1.0)
	_check(await _until(func() -> bool: return Input.is_action_pressed(action), 1.0), "%s: %s kommt nicht an" % [what, action])
	_check(not _screen or await _until(works, 1.0), "%s: %s wirkt nicht" % [what, action])
	if button != JOY_BUTTON_INVALID:
		await _press(button, false)
	else:
		await _axis(axis, 0.0)


## Ducken mit B.
func _ducks(own: PlayerAvatar, what: String) -> void:
	await _until(func() -> bool: return own.is_on_floor(), 2.0)
	await _press(JOY_BUTTON_B, true)
	_check(await _until(func() -> bool: return own.crouching, 1.0), what + ": B duckt nicht")
	await _press(JOY_BUTTON_B, false)


## Ego-Sicht: Sticks laufen und zielen, RT halten schießt, Y lädt nach, B duckt.
func _pad_laser() -> void:
	var game := _start("lasertag", 4, false)
	var own: PlayerAvatar = game._avatars.local_avatar
	await _until(func() -> bool: return game._own_alive() and own.controls_enabled, 2.0)
	await _check_walk(own, "Lasertag")
	var yaw: float = game._yaw
	await _check_look("Lasertag")
	_check(not _screen or absf(angle_difference(yaw, game._yaw)) > 0.01, "Lasertag: rechter Stick zielt nicht")
	await _ducks(own, "Lasertag")
	await _acts("Lasertag", &"primary", func() -> bool: return game._ammo <= game.MAG_SIZE - 2) # halten: mehr als ein Schuss
	game._ammo = 3
	game._reload_left = 0.0
	await _button(JOY_BUTTON_Y)
	_check(await _until(func() -> bool: return game._reload_left > 0.0, 1.0), "Lasertag: Y lädt nicht nach")
	game._avatars.local_avatar = null # reiner Zuschauer
	await _shows(func() -> String: return game._hint_label.text, ["LB / RB"], "Lasertag zuschauen")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(await _until(func() -> bool: return game._spectate_index == step[1], 1.0), "Lasertag: Zuschauen steht auf %d statt %d" % [game._spectate_index, step[1]])
	await _drop(game)


## LT Zielfernrohr, RT schießt, Y lädt nach, B duckt; ausgeschieden wechseln LB/RB.
func _pad_snipers() -> void:
	var game := _start("scharfschuetzen", 4, false)
	var own: PlayerAvatar = game._avatars.local_avatar
	await _shows_all(func() -> String: return _texts(game._help._card), ["LT halten: Zielfernrohr, RT: schießen", "B duckt"],
			["L2 halten: Zielfernrohr, R2: schießen", "Kreis duckt"], ["Rechtsklick halten: Zielfernrohr, Linksklick: schießen"], "Scharfschützen")
	game._help.clear()
	if _screen:
		await _shows(game._help.step_text, ["RT schießen", "LT halten", "B ducken"], "Scharfschützen Hinweis")
	await _until(func() -> bool:
		if game._state == game.State.PREP:
			game._timer = 0.0
		return game._state == game.State.FIGHT, 2.0)
	await _check_walk(own, "Scharfschützen")
	await _check_look("Scharfschützen")
	await _ducks(own, "Scharfschützen")
	await _acts("Scharfschützen", &"aim", func() -> bool: return game._scoped, JOY_BUTTON_INVALID, JOY_AXIS_TRIGGER_LEFT)
	var rounds: int = game._bolt.rounds()
	await _acts("Scharfschützen", &"primary", func() -> bool: return game._bolt.rounds() == rounds - 1)
	if not _screen:
		game._bolt.fire()
	await _until(func() -> bool: return game._bolt.can_fire(), 3.0)
	await _button(JOY_BUTTON_Y)
	_check(await _until(func() -> bool: return game._bolt.is_loading(), 1.0), "Scharfschützen: Y lädt nicht nach")
	game._eliminate(1, -1)
	await _shows(game._help.step_text, ["LB / RB: anderen zusehen"], "Scharfschützen raus")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(await _until(func() -> bool: return game._spectate_index == step[1], 1.0), "Scharfschützen: Zuschauen steht auf %d statt %d" % [game._spectate_index, step[1]])
	await _drop(game)


## Als Versteckter: X verwandelt, Y pfeift. Als Sucher: RT tippt an. Gefunden im Team: LB/RB wechselt.
func _pad_hide() -> void:
	var game := _setup("verstecken", 4, false)
	_go(game)
	await _hide_round(game, [2, 1, 3, 4])
	var own: PlayerAvatar = game._avatars.local_avatar
	_check(game._hiders.has(1), "Verstecken: Spieler 1 versteckt sich nicht")
	await _hide_phase(game, game.State.HIDE)
	await _check_walk(own, "Verstecken")
	await _check_look("Verstecken")
	if _screen:
		await _shows(func() -> String: return game._hint_label.text, ["X"], "Verstecken Hinweis")
	_check(await _face_prop(game), "Verstecken: kein Ding zum Anschauen gefunden")
	await _acts("Verstecken", &"interact", func() -> bool: return game._disguise.has(1), JOY_BUTTON_X)
	await _hide_phase(game, game.State.SEEK)
	if _screen:
		await _shows(func() -> String: return game._hint_label.text, ["Y: laut pfeifen"], "Verstecken Hinweis Pfeifen")
	var points: float = game._points[1]
	await _acts("Verstecken", &"whistle", func() -> bool: return game._points[1] > points, JOY_BUTTON_Y)
	# Gefunden, mit festen Teams: den eigenen Leuten zuschauen
	game.teams = [[1, 2], [3, 4]]
	game._team_scores = [0.0, 0.0]
	game._hiders.assign([2])
	game._seekers.assign([3, 4])
	if _screen:
		await _shows(func() -> String: return game._hint_label.text, ["LB / RB: wechseln"], "Verstecken raus")
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_LEFT_SHOULDER, 0]]:
		await _button(step[0])
		_check(await _until(func() -> bool: return game._spectate == step[1], 1.0), "Verstecken: Zuschauen steht auf %d statt %d" % [game._spectate, step[1]])
	await _drop(game)
	game = _setup("verstecken", 4, false)
	_go(game)
	await _hide_round(game, [1, 2, 3, 4])
	_check(game._seekers.has(1), "Verstecken: Spieler 1 sucht nicht")
	await _hide_phase(game, game.State.HIDE)
	await _hide_phase(game, game.State.SEEK)
	if _screen:
		await _shows(func() -> String: return game._hint_label.text, ["RT: verdächtiges Objekt"], "Verstecken Sucher")
	_check(await _face_prop(game), "Verstecken: kein Ding zum Antippen gefunden")
	await _acts("Verstecken", &"primary", func() -> bool: return game._tap_cooldown > 0.0)
	await _drop(game)


## Durchgang 1 noch einmal, aber mit dieser Reihenfolge: Der Erste sucht.
func _hide_round(game: Minigame, order: Array[int]) -> void:
	game._round = 0
	game._order = order
	game._start_round()
	await _until(func() -> bool: return game._state == game.State.PREP, 1.0)


func _hide_phase(game: Minigame, state: int) -> void:
	game._timer = 0.0
	_check(await _until(func() -> bool: return game._state == state, 2.0), "Verstecken: Phase %d kommt nicht" % state)


## Stellt die eigene Figur so vor ein Ding, dass es im Fadenkreuz liegt.
func _face_prop(game: Minigame) -> bool:
	var own: PlayerAvatar = game._avatars.local_avatar
	for body: Node3D in game._world.find_children("*", "StaticBody3D", true, false):
		if not body.has_meta("prop_kind"):
			continue
		for side: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
			var at := body.global_position + Vector3(sin(side), 0, cos(side)) * 1.8
			own.teleport(Vector3(at.x, 0.1, at.z), side)
			game._camera.yaw = side
			game._camera.pitch = -0.35
			game._camera.snap_to_target()
			for i in 4: # Kamera und Strahl folgen mit den nächsten Physikschritten
				await get_tree().physics_frame
				await get_tree().process_frame
			var hit: Dictionary = game._ray_world()
			if not hit.is_empty() and hit["collider"].has_meta("prop_kind") and own.global_position.distance_to(hit["position"]) < 2.0:
				return true
	return false


## RT Gas, LT Bremse, Stick lenkt, A driftet, X hupt, RB zurückschauen; im Ziel wechseln LB/RB den Fahrer.
func _pad_kart() -> void:
	var game := _setup("kartrennen", 4, false)
	_go(game)
	game._time = -1000.0 # der Hinweis steht nur in den ersten Sekunden
	var hint := func() -> String: return game._hint_label.text
	await _shows_all(hint, ["RT Gas", "LT Bremse", "Stick links/Stick rechts lenken", "A beim Lenken", "X: Hupe"],
			["R2 Gas", "L2 Bremse", "Stick links/Stick rechts lenken", "Kreuz beim Lenken", "Quadrat: Hupe"], ["W Gas", "S Bremse", "A/D lenken", "Leertaste beim Lenken", "E: Hupe"], "Kart")
	game._time = 0.0
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	_check(is_zero_approx(Input.get_action_strength(&"move_forward")), "Kart: Stick nach vorn gibt beim Lenken Gas")
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return game._speed > 3.0, 3.0), "Kart: RT gibt kein Gas")
	for side: float in [-1.0, 1.0]:
		await _axis(JOY_AXIS_LEFT_X, side)
		_check(await _until(func() -> bool: return game._steer * side < -0.3, 1.0), "Kart: Stick %+.0f lenkt nicht (%.2f)" % [side, game._steer])
	await _press(JOY_BUTTON_A, true) # der Stick steht noch rechts
	_check(await _until(func() -> bool:
		game._speed = maxf(game._speed, game.DRIFT_START_SPEED + 4.0) # wie nach etwas Anlauf
		return game._drifting, 1.0), "Kart: A driftet nicht")
	await _press(JOY_BUTTON_A, false)
	_check(await _until(func() -> bool: return not game._drifting, 1.0), "Kart: Loslassen beendet den Drift nicht")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	game._speed = 0.0
	game._boost = 0.0
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return game._speed < -1.0, 2.0), "Kart: LT bremst nicht und fährt nicht rückwärts (%.1f)" % game._speed)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(await _until(func() -> bool: return game._look_back, 1.0), "Kart: RB schaut nicht zurück")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	_check(await _until(func() -> bool: return game._look_yaw < -0.3, 1.0), "Kart: rechter Stick schaut nicht um")
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _press(JOY_BUTTON_X, true)
	_check(await _until(func() -> bool: return game._horns.has(1), 1.0), "Kart: X hupt nicht")
	await _press(JOY_BUTTON_X, false)
	# Im Ziel: den anderen zuschauen
	game._on_finished(1, 1, 60.0)
	game._finished_for = 100.0
	game._end_timer = 1000.0
	await _shows(hint, ["LB/RB: anderen zuschauen"], "Kart im Ziel")
	for button: JoyButton in [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
		var watched: int = game._watched
		await _button(button)
		_check(await _until(func() -> bool: return game._watched != watched and game._watched != 1, 1.0), "Kart: %s wechselt den Fahrer nicht" % ("RB" if button == JOY_BUTTON_RIGHT_SHOULDER else "LB"))
	await _drop(game)
	# Vertauscht (Mutation): Die Hinweise nennen LT für Gas, und so fährt es auch
	_mutation = "verdreht"
	game = _setup("kartrennen", 4, false)
	_mutation = ""
	_go(game)
	game._time = -1000.0
	await _shows(func() -> String: return game._hint_label.text, ["LT Gas", "RT Bremse"], "Kart vertauscht")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return game._speed > 3.0, 3.0), "Kart vertauscht: LT gibt kein Gas")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _drop(game)


## Rechter Stick lenkt, linker gibt Gas und rollt, RT MG, Y lädt nach, RB zurückschauen; abgestürzt wechseln LB/RB.
func _pad_plane() -> void:
	var game := _start("flieger", 4, false)
	await _shows_all(func() -> String: return game._hint_label.text, ["rechter Stick lenken", "Stick hoch/Stick runter Gas", "Stick links/Stick rechts rollen", "RT MG", "Y nachladen"],
			["rechter Stick lenken", "R2 MG", "Dreieck nachladen"], ["Maus lenken", "W/S Gas", "A/D rollen", "Linksklick MG", "R nachladen"], "Flieger")
	await _until(func() -> bool:
		if game._state == game.State.PREP:
			game._timer = 0.0
		return game._state == game.State.FIGHT, 2.0)
	var own: Node3D = game._own_plane()
	for way: float in [-1.0, 1.0]:
		game._throttle = 0.5
		await _axis(JOY_AXIS_LEFT_Y, way)
		_check(await _until(func() -> bool: return (game._throttle - 0.5) * way < -0.1, 2.0), "Flieger: linker Stick %+.0f ändert das Gas nicht (%.2f)" % [way, game._throttle])
		await _axis(JOY_AXIS_LEFT_Y, 0.0)
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check(await _until(func() -> bool: return own.global_basis.x.y < -0.4, 2.0), "Flieger: linker Stick rollt nicht (%.2f)" % own.global_basis.x.y)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	var aim: Vector3 = game._aim_dir
	await _check_look("Flieger")
	_check(not _screen or aim.angle_to(game._aim_dir) > 0.01, "Flieger: rechter Stick lenkt nicht")
	await _acts("Flieger", &"primary", func() -> bool: return game._ammo < game.MAG_SIZE)
	game._reload_left = 0.0
	game._ammo = 3
	await _button(JOY_BUTTON_Y)
	_check(await _until(func() -> bool: return game._reload_left > 0.0, 1.0), "Flieger: Y lädt nicht nach")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(await _until(func() -> bool: return game._look_back, 1.0), "Flieger: RB schaut nicht zurück")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	game._eliminate(1, -1, "Absturz")
	game._wreck_own(own)
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_RIGHT_SHOULDER, 2], [JOY_BUTTON_LEFT_SHOULDER, 1]]:
		await _button(step[0])
		_check(await _until(func() -> bool: return game._spectate_index == step[1], 1.0), "Flieger: Zuschauen steht auf %d statt %d" % [game._spectate_index, step[1]])
	await _drop(game)


## Linker Stick fährt, rechter zielt (losgelassen bleibt der Turm stehen), RT schießt, LT oder A legt eine Mine.
func _pad_tank() -> void:
	var game := _start("mongo_panzer", 4, false)
	game._timer = 1000.0 # der Hinweis steht nur in der Vorbereitung
	await _shows_all(func() -> String: return game._hint_label.text, ["linker Stick fahren", "rechter Stick zielen", "RT schießen", "LT / A Mine legen"],
			["rechter Stick zielen", "R2 schießen", "L2 / Kreuz Mine legen"], ["WASD fahren", "Maus zielen", "Linksklick schießen", "Rechtsklick / Leertaste Mine legen"], "Panzer")
	game._timer = 0.0
	_check(await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0), "Panzer: der Kampf beginnt nicht")
	var own: PlayerAvatar = game._avatars.local_avatar
	var moved := false
	for push: Array in [[JOY_AXIS_LEFT_X, 1.0], [JOY_AXIS_LEFT_X, -1.0], [JOY_AXIS_LEFT_Y, 1.0], [JOY_AXIS_LEFT_Y, -1.0]]: # in eine Richtung ist immer Platz
		var from := own.global_position
		await _axis(push[0], push[1])
		moved = await _until(func() -> bool: return own.global_position.distance_to(from) > 0.5, 1.0) or moved
		await _axis(push[0], 0.0)
	_check(moved, "Panzer: linker Stick fährt nicht")
	for aim: Array in [[JOY_AXIS_RIGHT_X, 1.0, Vector3.RIGHT], [JOY_AXIS_RIGHT_Y, 1.0, Vector3.BACK], [JOY_AXIS_RIGHT_X, -1.0, Vector3.LEFT], [JOY_AXIS_RIGHT_Y, -1.0, Vector3.FORWARD]]:
		await _axis(aim[0], aim[1])
		_check(await _until(func() -> bool: return absf(angle_difference(game._aim, game.Rules.yaw_of(aim[2]))) < 0.05, 1.0), "Panzer: rechter Stick zielt nicht nach %s (%.2f)" % [aim[2], game._aim])
		await _axis(aim[0], 0.0)
		await _until(func() -> bool: return false, 0.1)
		_check(absf(angle_difference(game._aim, game.Rules.yaw_of(aim[2]))) < 0.05, "Panzer: der Turm bleibt nach dem Loslassen nicht stehen")
	# Schießen geht nur, wenn vor dem Rohr keine Mauer steht
	for i in 16:
		var way := Vector2.RIGHT.rotated(TAU * i / 16.0)
		await _axis(JOY_AXIS_RIGHT_X, way.x)
		await _axis(JOY_AXIS_RIGHT_Y, way.y)
		await _until(func() -> bool: return absf(angle_difference(game._aim, game.Rules.yaw_of(Vector3(way.x, 0, way.y)))) < 0.05, 1.0)
		if game._rules.line_of_sight(own.global_position, game._muzzle(game._aim)):
			break
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return game.event_counts["schuss"] == 1, 1.0), "Panzer: RT schießt nicht")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	game._bullets.clear() # der eigene Schuss soll uns nicht treffen
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return game.event_counts["mine"] == 1, 1.0), "Panzer: LT legt keine Mine")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	game._mine_cooldown = 0.0
	await _press(JOY_BUTTON_A, true)
	_check(await _until(func() -> bool: return game._mine_cooldown > 0.0, 1.0), "Panzer: A legt keine Mine")
	await _press(JOY_BUTTON_A, false)
	await _drop(game)


## RT halten und mit dem rechten Stick nach hinten ziehen, loslassen schießt; LT bricht ab, linker Stick schwenkt,
## Steuerkreuz hoch/runter zoomt, LB/RB wechselt die Bahn.
func _pad_sling() -> void:
	var game := _start("schleuder_mongos", 4, false)
	await _shows_all(func() -> String: return game._hint_label.text, ["RT gedrückt halten", "rechter Stick nach hinten", "LT: abbrechen", "LB / RB", "Stick links / Stick rechts: Kamera", "Steuerkreuz: Zoom"],
			["R2 gedrückt halten", "rechter Stick nach hinten", "L2: abbrechen", "L1 / R1"], ["Linksklick gedrückt halten und nach hinten ziehen", "Mausrad: Zoom"], "Schleuder")
	_check(await _until(func() -> bool: return game._can_shoot(1), 5.0), "Schleuder: darf nicht schießen")
	var shots: int = game._shots[1]
	# Ziehen und abbrechen
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check(await _until(func() -> bool: return game._pulling, 1.0), "Schleuder: RT greift nicht")
	await _axis(JOY_AXIS_RIGHT_X, -0.8)
	await _axis(JOY_AXIS_RIGHT_Y, 0.5)
	_check(await _until(func() -> bool: return game._pull.x < -1.0 and game._pull.y < -0.5, 1.0), "Schleuder: rechter Stick zieht nicht (%s)" % game._pull)
	_check(game._pull.length() <= game.Rules.MAX_PULL + 0.001, "Schleuder: weiter gezogen als mit der Maus")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(await _until(func() -> bool: return not game._pulling, 1.0), "Schleuder: LT bricht nicht ab")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(game._shots[1] == shots, "Schleuder: abgebrochener Zug zählt als Schuss")
	# Ziehen und schießen; der Stick steht noch hinten
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _until(func() -> bool: return game._pulling and game._pull.x < -1.0, 1.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(await _until(func() -> bool: return game._shots[1] == shots - 1 and game._flying[1], 1.0), "Schleuder: Loslassen schießt nicht (%d Schüsse)" % game._shots[1])
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	# Kamera
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check(await _until(func() -> bool: return game._cam_pan > 1.0, 1.0), "Schleuder: linker Stick schwenkt nicht")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _press(JOY_BUTTON_DPAD_DOWN, true)
	_check(await _until(func() -> bool: return game._zoom > 1.3, 2.0), "Schleuder: Steuerkreuz runter zoomt nicht heraus (%.2f)" % game._zoom)
	await _press(JOY_BUTTON_DPAD_DOWN, false)
	await _press(JOY_BUTTON_DPAD_UP, true)
	_check(await _until(func() -> bool: return is_equal_approx(game._zoom, 1.0), 2.0), "Schleuder: Steuerkreuz hoch zoomt nicht heran (%.2f)" % game._zoom)
	await _press(JOY_BUTTON_DPAD_UP, false)
	for step: Array in [[JOY_BUTTON_RIGHT_SHOULDER, 1], [JOY_BUTTON_LEFT_SHOULDER, 0]]:
		await _button(step[0])
		_check(await _until(func() -> bool: return game._view == step[1], 1.0), "Schleuder: Bahn %d statt %d" % [game._view, step[1]])
	await _drop(game)


## Steuerkreuz (oder Stick) wählt die Lampe, A drückt sie. Beim Vorspielen und nach der letzten ist nichts zu wählen.
func _pad_lamps() -> void:
	var game := _start("lampenfieber", 4, false)
	await _free("Lampen vor der Runde")
	game._timer = 0.0
	_check(await _until(func() -> bool: return game._state == game.State.SHOW, 2.0), "Lampen: nichts wird vorgespielt")
	await _free("Lampen beim Vorspielen")
	var cells: int = game._grid * game._grid
	game._sequence = [cells / 2, cells / 2 + 1, cells / 2 + 1 + game._grid] # Mitte, rechts daneben, darunter
	game._timer = 1000.0 # die Zeit soll den Test nicht einholen
	_check(await _until(func() -> bool: return game._state == game.State.INPUT, 15.0), "Lampen: die Eingabe beginnt nicht")
	await _marked(game._pads.get_child(cells / 2), "Lampen Mitte")
	_check(await _until(func() -> bool: return game._hovered == cells / 2, 1.0), "Lampen: die gewählte leuchtet nicht heller (%d)" % game._hovered)
	# Der liegen gebliebene Mauszeiger lässt keine zweite Lampe leuchten
	game._on_lamp_hover(0, true)
	await _frames(2)
	_check(game._hovered == cells / 2, "Lampen: unter dem Mauszeiger leuchtet %d statt der gewählten" % game._hovered)
	await _keyboard()
	_check(await _until(func() -> bool: return game._hovered == 0, 1.0), "Lampen: mit der Maus leuchtet %d" % game._hovered)
	game._on_lamp_hover(0, false)
	await _button(JOY_BUTTON_Y)
	await _marked(game._pads.get_child(cells / 2), "Lampen wieder Mitte")
	_check(game._my_clicks == 0, "Lampen: ohne A gedrückt")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._progress[1] == 1, 1.0), "Lampen: A drückt nicht")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	await _marked(game._pads.get_child(cells / 2 + 1), "Lampen rechts")
	await _button(JOY_BUTTON_A)
	await _button(JOY_BUTTON_DPAD_DOWN)
	await _marked(game._pads.get_child(cells / 2 + 1 + game._grid), "Lampen runter")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._status[1] == "done", 1.0), "Lampen: ganze Reihenfolge am Controller nicht geschafft (%s, %d)" % [game._status[1], game._progress[1]])
	await _free("Lampen fertig")
	# Mit der Maus ist von den Knöpfen nichts da
	await _keyboard()
	_check(game._pads.get_children().all(func(b: Control) -> bool: return b.focus_mode == Control.FOCUS_NONE and b.mouse_filter == Control.MOUSE_FILTER_IGNORE), "Lampen: Knöpfe stören die Maus")
	await _button(JOY_BUTTON_Y)
	await _drop(game)


## Ein Knopf, ein Druck, wie eine Taste: A, bei „Linksklick“ X, bei „Zufallstasten“ Steuerkreuz und A, bei „Jede Taste“ jeder.
func _pad_mash() -> void:
	var game := _duel("")
	var hud := func() -> String: return game._hud_label.text
	await _shows_all(hud, ["A drücken!"], ["KREUZ drücken!"], ["LEERTASTE drücken!"], "Duell")
	await _mash(game, [JOY_BUTTON_A, JOY_BUTTON_A, JOY_BUTTON_A], 3, "Duell: A")
	await _mash(game, [JOY_BUTTON_X, JOY_BUTTON_B, JOY_BUTTON_DPAD_UP, JOY_BUTTON_RIGHT_SHOULDER], 0, "Duell: andere Knöpfe")
	# Halten zählt einmal, und mehrere Drücke in einem Bild zählen alle (auch bei wenigen Bildern je Sekunde)
	var before: int = game._counts[1]
	await _press(JOY_BUTTON_A, true)
	for i in 5:
		await get_tree().physics_frame
	await _press(JOY_BUTTON_A, false)
	_check(game._counts[1] == before + 1, "Duell: Halten zählt %d-mal" % (game._counts[1] - before))
	for i in 3:
		for down: bool in [true, false]:
			var event := InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_A
			event.pressed = down
			Input.parse_input_event(event)
	_check(await _until(func() -> bool: return game._counts[1] == before + 4, 1.0), "Duell: von drei schnellen Drücken zählen %d" % (game._counts[1] - before - 1))
	# Der Schutz gegen Autoklicker gilt für Controller genauso (Turbo-Knopf)
	before = game._counts[1]
	for i in 200:
		game._press_pad(JOY_BUTTON_A)
	_check(game._counts[1] - before <= game.PressGuard.MAX_RATE * game.PressGuard.BURST_SECONDS + 5, "Duell: Turbo zählt %d von 200" % (game._counts[1] - before))
	await _drop(game)
	game = _duel("linksklick")
	await _shows_all(hud_of(game), ["X! (nicht A)"], ["QUADRAT! (nicht Kreuz)"], ["LINKSKLICK! (nicht Leertaste)"], "Duell Linksklick")
	await _mash(game, [JOY_BUTTON_X, JOY_BUTTON_X], 2, "Duell Linksklick: X")
	await _mash(game, [JOY_BUTTON_A], 0, "Duell Linksklick: A")
	await _drop(game)
	game = _duel("jede_taste")
	await _shows_all(hud_of(game), ["JEDER KNOPF!"], ["JEDER KNOPF!"], ["JEDE TASTE!"], "Duell alles")
	await _mash(game, [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_STICK], 7, "Duell alles: Knöpfe")
	await _mash(game, [JOY_BUTTON_START], 0, "Duell alles: Start")
	await _drop(game)
	game = _duel("zufallstasten")
	const KEYS := { &"move_forward": [JOY_BUTTON_DPAD_UP, "HOCH"], &"move_left": [JOY_BUTTON_DPAD_LEFT, "LINKS"], &"move_back": [JOY_BUTTON_DPAD_DOWN, "RUNTER"],
			&"move_right": [JOY_BUTTON_DPAD_RIGHT, "RECHTS"], &"jump": [JOY_BUTTON_A, "A"] }
	for i in 12: # bis jede einmal dran war
		var action: StringName = game.KEY_ACTIONS[game._key_at(game._my_step)]
		var counted: int = game._counts[1]
		_check(await _until(func() -> bool: return game._key_label.text == KEYS[action][1], 1.0), "Duell Zufall: zeigt „%s“ statt „%s“" % [game._key_label.text, KEYS[action][1]])
		await _button(KEYS[action][0])
		_check(await _until(func() -> bool: return game._counts[1] == counted + 1, 1.0), "Duell Zufall: %s zählt nicht" % KEYS[action][1])
	var wrong: StringName = game.KEY_ACTIONS[(game._key_at(game._my_step) + 1) % game.KEY_ACTIONS.size()]
	await _button(KEYS[wrong][0])
	_check(game._my_stun > 0.0, "Duell Zufall: falscher Knopf sperrt nicht")
	await _drop(game)


## Vier Tasten, vier Finger: jeder Griff geht, auch alle vier im selben Bild, mit denselben Zeitfenstern wie die Tastatur.
func _pad_piano() -> void:
	var game := _start("klavier_hero", 4, false)
	_piano_song(game, [0, 1, 2, 3], 0)
	game._song_ms = -1000 # noch im Vorlauf
	var center := func() -> String: return game._center_label.text
	var keys := func() -> String: return " ".join(game._key_labels.map(func(label: Label3D) -> String: return label.text))
	await _shows_all(keys, ["LT LB RB RT"], ["L2 L1 R1 R2"], ["D F J K"], "Klavier Tasten")
	await _shows_all(center, ["Finger auf LT  LB  RB  RT!"], ["L2  L1  R1  R2!"], ["D  F  J  K"], "Klavier")
	var label: Label = game._center_label # links und rechts davon stehen Tafeln
	var wide := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	_check(wide > 100.0 and wide < 640.0, "Klavier: Zeile im Vorlauf ist %d breit und liegt unter den Tafeln" % wide)
	await _shows_all(func() -> String: return game._points._note, ["(rechter Stick)"], ["(rechter Stick)"], ["(Bild auf/ab)"], "Klavier Ton-Versatz")
	# Alle vier Tasten in einem Bild: Trigger und Schultertasten, dann Steuerkreuz mit A und B (X und rechts wie ihre Nachbarn)
	for chord: Array in [[JOY_AXIS_TRIGGER_LEFT, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_AXIS_TRIGGER_RIGHT],
			[JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_B], [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_X, JOY_BUTTON_B]]:
		_piano_song(game, [0, 1, 2, 3], 0)
		var triggers: bool = chord[0] == JOY_AXIS_TRIGGER_LEFT
		for on: bool in [true, false]:
			for finger in 4:
				_piano_event(triggers and finger in [0, 3], chord[finger], on)
			await _frames(1)
			_check(game._judge.hits == 4 and game._judge.wrong == 0, "Klavier: Griff %s trifft %d von 4 (%d daneben)" % [chord, game._judge.hits, game._judge.wrong])
		_check(await _until(func() -> bool: return game._judges[1].hits == 4 and game._judges[1].score == game._judge.score, 1.0),
				"Klavier: auf dem Server zählen %d von 4" % game._judges[1].hits)
	# Schneller Druck: an und aus in einem Bild zählt trotzdem; Halten wiederholt nichts
	_piano_song(game, [2, 2, 2], 0)
	for i in 3:
		_piano_event(false, JOY_BUTTON_RIGHT_SHOULDER, true)
		_piano_event(false, JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(1)
	_check(game._judge.hits == 3, "Klavier: von drei schnellen Drücken zählen %d" % game._judge.hits)
	_piano_song(game, [2, 2, 2], 0)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(game._judge.hits == 1 and game._judge.wrong == 0, "Klavier: gehaltener Knopf schlägt %d-mal an" % game._judge.hits)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	# Ein Trigger, der beim Halten zittert, schlägt nicht neu an
	_piano_song(game, [3, 3], 0)
	for value: float in [0.2, 0.45, 0.36, 0.42, 0.34, 0.9]:
		await _axis(JOY_AXIS_TRIGGER_RIGHT, value)
	_check(game._judge.hits == 1, "Klavier: zitternder Trigger schlägt %d-mal an" % game._judge.hits)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	# Dieselbe Zeit gibt dieselben Punkte wie auf der Tastatur: perfekt, gut, daneben, gehalten, zu früh los
	for step: Array in [[0, 0, 100], [45, 0, 100], [-90, 0, 50], [105, 0, 50], [115, 0, 0], [0, 400, 200], [0, 200, 100]]:
		var scores: Array = []
		for pad: bool in [true, false]:
			_piano_song(game, [0], 400 if step[1] > 0 else 0)
			game._song_ms = 1000 + step[0]
			for on: bool in [true, false]:
				if pad:
					_piano_event(true, JOY_AXIS_TRIGGER_LEFT, on)
				else:
					var key := InputEventKey.new()
					key.physical_keycode = KEY_D
					key.pressed = on
					Input.parse_input_event(key)
				await _frames(1)
				game._song_ms += step[1]
			scores.append(game._judge.score)
		_check(scores == [step[2], step[2]], "Klavier %s: Controller und Tastatur zählen %s" % [step, scores])
	await _button(JOY_BUTTON_Y)
	# Pausenmenü: kein Anschlag, aber Loslassen zählt; danach löst derselbe Druck nichts aus
	_piano_song(game, [1, 1], 400)
	await _press(JOY_BUTTON_LEFT_SHOULDER, true)
	GameManager.local_menu_open = true
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(game._judge.wrong == 0, "Klavier: im Pausenmenü schlägt RB an")
	game._song_ms += 400
	await _press(JOY_BUTTON_LEFT_SHOULDER, false)
	_check(game._judge.score == 200, "Klavier: Loslassen im Pausenmenü zählt nicht (%d)" % game._judge.score)
	GameManager.local_menu_open = false
	await _frames(3)
	_check(game._judge.wrong == 0, "Klavier: der im Menü gedrückte Knopf schlägt danach an")
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	# Ton-Versatz: ein Ausschlag, ein Schritt
	var delay := Settings.audio_delay_ms
	for step: Array in [[-1.0, 10], [1.0, 0]]:
		await _axis(JOY_AXIS_RIGHT_Y, step[0])
		await _axis(JOY_AXIS_RIGHT_Y, step[0] * 0.9)
		_check(Settings.audio_delay_ms == delay + step[1], "Klavier: Ton-Versatz %d statt %d" % [Settings.audio_delay_ms, delay + step[1]])
		await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _free("Klavier")
	await _drop(game)


## Eigene Noten, alle bei 1000 ms, und die Uhr steht dort: So hängt nichts an der Geschwindigkeit des Rechners.
func _piano_song(game: Minigame, lanes: Array, length: int) -> void:
	var times := PackedInt32Array()
	times.resize(lanes.size())
	times.fill(1000)
	var lengths := PackedInt32Array()
	lengths.resize(lanes.size())
	lengths.fill(length)
	for i in lanes.size():
		game._track.times[i] = 1000
		game._track.lengths[i] = length
		if length > 0 and game._notes[i].get_child_count() == 0: # eine Note mit Schweif an ihre Stelle
			var long: int = range(lanes.size(), game._notes.size()).filter(func(n: int) -> bool: return game._notes[n].get_child_count() > 0)[0]
			var short: MeshInstance3D = game._notes[i]
			game._notes[i] = game._notes[long]
			game._notes[long] = short
			game._track.lengths[long] = 0
	game._report.clear()
	game._judge = game.Judge.new(times, PackedInt32Array(lanes), lengths)
	game._judges[1] = game.Judge.new(times, PackedInt32Array(lanes), lengths)
	game._t0_usec = Time.get_ticks_usec() + 3600000000
	game._start_usec = Time.get_ticks_usec() - 4000000
	game._song_ms = 1000


func _piano_event(trigger: bool, id: int, on: bool) -> void:
	var event: InputEvent
	if trigger:
		event = InputEventJoypadMotion.new()
		event.axis = id
		event.axis_value = 1.0 if on else 0.0
	else:
		event = InputEventJoypadButton.new()
		event.button_index = id
		event.pressed = on
	Input.parse_input_event(event)


## Ein Wort auf der Bildschirmtastatur, nur mit Steuerkreuz und A.
func _pad_type(typing: Control, edit: LineEdit, text: String, what: String) -> void:
	for letter in text:
		var before := edit.text
		var key: Button = typing.keyboard._keys.filter(func(k: Button) -> bool: return k.text == letter)[0]
		await _pad_to(key, "%s: Taste %s" % [what, letter])
		await _button(JOY_BUTTON_A)
		_check(edit.text == before + letter, "%s: nach „%s“ steht „%s“ im Feld" % [what, letter, edit.text])


## Pointe auf der Bildschirmtastatur tippen und abschicken, dann die lustigere wählen.
func _pad_punchline() -> void:
	var game := _start("pointen_battle", 4, false)
	var hud: Control = game._hud
	var typing: Control = hud._typing
	var field: LineEdit = hud._field
	_check(await _until(func() -> bool: return field.visible and field.editable, 5.0), "Pointe: es geht nicht los")
	game._time_left = 1000.0 # die Zeit soll den Test nicht einholen
	game._timer = 1000.0
	var hint := func() -> String: return hud._hint.text + field.placeholder_text + typing._hint.text
	await _marked(typing.keyboard.middle_key(), "Pointe Tastatur")
	await _shows_all(hint, ["Pointe 1 von 2 · RT schickt sie ab", "A tippt · X löscht · Y Leerzeichen"], ["R2 schickt sie ab", "Kreuz tippt · Quadrat löscht · Dreieck Leerzeichen"],
			["Enter schickt sie ab", "eintippen + Enter"], "Pointe")
	var boxes: Rect2 = hud._hint.get_global_rect()
	_check(not typing.get_global_rect().intersects(boxes) and get_viewport().get_visible_rect().encloses(typing.get_global_rect()), "Pointe: Tastatur liegt auf dem Hinweis oder außerhalb (%s, %s)" % [typing.get_global_rect(), boxes])
	await _pad_type(typing, field, "ha", "Pointe")
	await _button(JOY_BUTTON_Y)
	await _pad_type(typing, field, "x", "Pointe")
	await _button(JOY_BUTTON_X)
	_check(field.text == "ha ", "Pointe: Y und X: „%s“" % field.text)
	# Pausenmenü: RT, X und Y tun nichts
	GameManager.local_menu_open = true
	await _button(JOY_BUTTON_X)
	await _trigger()
	GameManager.local_menu_open = false
	_check(field.text == "ha " and game._my_prompts.size() == 2, "Pointe: tippt im Pausenmenü weiter")
	# Zur Tastatur gegriffen: der erste Druck steht schon im Feld, das Getippte bleibt
	await _typed(KEY_J, "j")
	_check(field.text == "ha j" and not typing.visible and field.is_editing(), "Pointe: nach dem Griff zur Tastatur „%s“" % field.text)
	# Der Druck, der die Bildschirmtastatur zurückholt, tippt, löscht und schickt noch nichts
	for button: JoyButton in [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_Y]:
		await _button(button)
		_check(typing.visible and field.text == "ha j", "Pointe: der erste Druck (%d) ändert den Text: „%s“" % [button, field.text])
		await _keyboard_shift()
	await _trigger()
	_check(typing.visible and game._my_prompts.size() == 2, "Pointe: der erste Druck auf RT schickt schon ab")
	await _trigger()
	_check(await _until(func() -> bool: return game._my_prompts.size() == 1 and field.text == "", 1.0), "Pointe: RT schickt nicht ab")
	_check(str(game._duels).contains("ha j"), "Pointe: kam nicht beim Server an: %s" % [game._duels])
	await _shows(hint, ["Pointe 2 von 2"], "Pointe zwei")
	await _trigger() # leer geht nicht
	_check(game._my_prompts.size() == 1, "Pointe: leer abgeschickt")
	await _pad_type(typing, field, "q", "Pointe zwei")
	await _pad_to(typing.ok, "Pointe OK")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return game._my_prompts.is_empty(), 1.0), "Pointe: OK schickt nicht ab")
	await _free("Pointe fertig")
	_check(not typing.visible, "Pointe: Tastatur bleibt stehen")
	# Abstimmen: Der A-Druck, mit dem man gerade noch tippte, zählt nicht
	game._duel_index = 0
	game._on_duel(0, 2, 0, "links", "rechts", 1000.0, true)
	game._timer = 1000.0
	hud._vote_in = 1000.0
	await _button(JOY_BUTTON_A)
	_check(game._can_vote, "Pointe: der letzte Tipp-Druck stimmt schon ab")
	hud._vote_in = 0.0
	await _marked(hud._cards[0], "Pointe links")
	await _shows_all(func() -> String: return hud._status.text, ["Wähl sie mit Steuerkreuz und A"], ["Steuerkreuz und Kreuz"], ["Klick sie an"], "Pointe Wahl")
	await _pad_to(hud._cards[1], "Pointe rechts")
	_check(game._can_vote, "Pointe: gewählt ohne A")
	await _button(JOY_BUTTON_A)
	_check(not game._can_vote and hud._cards[1].modulate == Color.WHITE and hud._cards[0].modulate != Color.WHITE, "Pointe: A wählt nicht die rechte")
	await _free("Pointe abgestimmt")
	await _keyboard()
	_check(hud._cards.all(func(card: Button) -> bool: return card.focus_mode == Control.FOCUS_NONE), "Pointe: Karten nehmen mit der Maus den Fokus")
	await _button(JOY_BUTTON_Y)
	await _drop(game)


## Zur Tastatur greifen, ohne etwas zu tippen.
func _keyboard_shift() -> void:
	for on: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_SHIFT
		key.keycode = KEY_SHIFT
		key.pressed = on
		Input.parse_input_event(key)
	await _frames(3)


## Echter Tastendruck mit Zeichen.
func _typed(code: Key, letter: String) -> void:
	for on: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.unicode = letter.unicode_at(0) if on else 0
		key.pressed = on
		Input.parse_input_event(key)
	await _frames(3)


## Zeichnen: Stick führt den Stift, RT oder A malt. Raten: Bildschirmtastatur, RT schickt ab.
func _pad_scribble() -> void:
	var game := _start("kritzel_raten", 4, false)
	game._word = "haus"
	game._painter.hide() # unsichtbar zeichnet sie nicht, und die Liste der Striche bleibt stehen
	_scribble_turn(game, 1)
	var hint := func() -> String: return game._pad_hint.text if game._pad_hint.visible else ""
	await _shows(hint, ["linker Stick: Stift · RT halten: malen · LB/RB: Farbe · Steuerkreuz hoch/runter: Größe · Y: Radierer · X halten: alles löschen"], "Kritzel")
	await _free("Kritzel beim Zeichnen")
	# Eine Zeile unter den Namen der Figuren, auch mit den längeren Namen von PlayStation und auf Englisch
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		for sony: bool in [true, false]:
			MenuPad.sony = sony
			await _frames(3)
			game.refill_keys()
			await _frames(2)
			var bar: Rect2 = game._pad_hint.get_global_rect()
			_check(get_viewport().get_visible_rect().encloses(bar) and bar.position.y > 660.0 and bar.size.x > 400.0, "Kritzel: Hinweiszeile (%s, PlayStation %s) liegt bei %s" % [lang, sony, bar])
	Languages.apply("de")
	game.refill_keys()
	var strokes := func() -> int: return game._painter.ops.filter(func(op: Array) -> bool: return op[0] == "stroke").size()
	var at: Vector2 = game._pad_at
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check(await _until(func() -> bool: return game._pad_at.x > at.x + 60.0, 2.0), "Kritzel: Stick führt den Stift nicht")
	_check(not game._pen_down and game._pending.is_empty(), "Kritzel: malt ohne Druck")
	for how: String in ["RT", "A"]:
		game._pad_at = Vector2(100, 300)
		_scribble_ops(game)
		if how == "RT":
			await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		else:
			await _press(JOY_BUTTON_A, true)
		_check(game._pen_down, "Kritzel: %s setzt den Stift nicht auf" % how)
		await _until(func() -> bool: return game._pad_at.x > 300.0, 3.0)
		if how == "RT":
			await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		else:
			await _press(JOY_BUTTON_A, false)
		_check(not game._pen_down, "Kritzel: %s hebt den Stift nicht ab" % how)
		var line := _scribble_line(game)
		_check(line.size() > 2 and line[0].x < 220.0 and line[-1].x > 290.0, "Kritzel: %s malt %s" % [how, line])
		_check(line.size() > 2 and absf(line[0].y - line[-1].y) < 1.0, "Kritzel: der Strich ist nicht gerade")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	# An und aus im selben Bild: ein Punkt
	_scribble_ops(game)
	for on: bool in [true, false]:
		_piano_event(false, JOY_BUTTON_A, on)
	await _frames(2)
	var dot := _scribble_line(game) # der Host bekommt ihn von sich selbst noch einmal
	_check(not dot.is_empty() and Array(dot).all(func(p: Vector2) -> bool: return p == dot[0]), "Kritzel: kurzer Druck macht keinen Punkt: %s" % dot)
	# Farbe, Größe, Radierer
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(game._color == game.COLORS[1], "Kritzel: RB wechselt die Farbe nicht")
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(game._color == game.COLORS[-1], "Kritzel: LB geht nicht im Kreis")
	await _button(JOY_BUTTON_DPAD_UP)
	_check(game._size_index == 2 and game._size_buttons[2].button_pressed, "Kritzel: Steuerkreuz hoch macht den Stift nicht größer")
	await _button(JOY_BUTTON_DPAD_DOWN)
	_check(game._size_index == 1, "Kritzel: Steuerkreuz runter macht ihn nicht kleiner")
	await _button(JOY_BUTTON_Y)
	_check(game._eraser, "Kritzel: Y nimmt den Radierer nicht")
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(not game._eraser and game._color == game.COLORS[-1], "Kritzel: RB legt den Radierer nicht weg")
	# Alles löschen nur mit Halten
	_scribble_ops(game)
	await _press(JOY_BUTTON_X, true)
	_check(game._clear_hold >= 0.0, "Kritzel: X zählt nicht mit")
	await _press(JOY_BUTTON_X, false)
	_check(game._clear_hold < 0.0, "Kritzel: X losgelassen löscht trotzdem")
	await _press(JOY_BUTTON_X, true)
	var cleared := func() -> bool: return game._painter.ops.any(func(op: Array) -> bool: return op[0] == "clear")
	_check(await _until(cleared, 3.0), "Kritzel: X halten löscht nicht")
	await _press(JOY_BUTTON_X, false)
	# Pausenmenü: Stift hoch, nichts malt
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	GameManager.local_menu_open = true
	await _frames(2)
	_check(not game._pen_down, "Kritzel: malt im Pausenmenü weiter")
	GameManager.local_menu_open = false
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _keyboard()
	_check(hint.call() == "" and not game._pad_pointer.visible, "Kritzel: Zeiger bleibt mit der Maus stehen")
	await _button(JOY_BUTTON_Y)
	# Raten
	_scribble_turn(game, 2)
	var typing: Control = game._typing
	var field: LineEdit = game.get("_input") # game._input wäre die Methode
	await _marked(typing.keyboard.middle_key(), "Kritzel Tastatur")
	await _shows_all(func() -> String: return field.placeholder_text + "|" + typing._hint.text, ["Raten: Wort eintippen|", "RT schickt ab"], ["R2 schickt ab"], ["Wort eintippen + Enter"], "Kritzel raten")
	await _frames(2)
	for other: Control in [field, game._canvas_rect, game._side]:
		_check(not typing.get_global_rect().intersects(_drawn_rect(game, other)), "Kritzel: Tastatur %s verdeckt %s %s" % [typing.get_global_rect(), other, _drawn_rect(game, other)])
	_check(get_viewport().get_visible_rect().encloses(typing.get_global_rect()), "Kritzel: Tastatur ragt hinaus: %s" % typing.get_global_rect())
	await _pad_type(typing, field, "tor", "Kritzel")
	await _trigger()
	_check(field.text == "" and game._chat.get_parsed_text().contains("tor"), "Kritzel: falscher Tipp kommt nicht an („%s“)" % field.text)
	_check(typing.visible, "Kritzel: nach dem Tipp ist die Tastatur weg")
	await _pad_type(typing, field, "haus", "Kritzel")
	_check(await _until(func() -> bool: return Time.get_ticks_msec() - game._last_guess_ms > 700, 3.0), "Kritzel: Sperre")
	await _trigger()
	_check(await _until(func() -> bool: return game._phase == game.Phase.REVEAL and game._points[1] == game.GUESS_POINTS, 1.0), "Kritzel: richtiger Tipp zählt nicht")
	await _free("Kritzel nach dem Durchgang")
	_check(not typing.visible and game._side.offset_bottom == 0.0, "Kritzel: Tastatur bleibt stehen")
	await _drop(game)


func _scribble_turn(game: Minigame, drawer: int) -> void:
	game._on_turn(game._turn, game._turns_total, drawer, "____")
	game._time_left = 100000.0 # die Zeit soll den Test nicht einholen


## Was bis jetzt gemalt ist, vergessen.
func _scribble_ops(game: Minigame) -> void:
	game._painter.ops.clear()


func _scribble_line(game: Minigame) -> PackedVector2Array:
	var line := PackedVector2Array()
	for op: Array in game._painter.ops:
		if op[0] == "stroke":
			line.append_array(op[1])
	return line


## Die Leinwand füllt ihren Platz nicht aus (4:3).
func _drawn_rect(game: Minigame, control: Control) -> Rect2:
	var rect := control.get_global_rect()
	if control != game._canvas_rect:
		return rect
	var zoom := minf(rect.size.x / game.CANVAS.x, rect.size.y / game.CANVAS.y)
	var drawn := Vector2(game.CANVAS) * zoom
	return Rect2(rect.get_center() - drawn / 2.0, drawn)


## Gezeichnete Zeilen brechen nicht um: Sie passen in beiden Sprachen und mit den längeren Namen von PlayStation auf ihren Platz.
func _pad_widths() -> void:
	const LINES := [ # Modus, Text mit der Tastatur, Schrift, Platz
		["liga_der_mongos", "Taste halten: zielen · loslassen: wirken", 13, 264.0], ["liga_der_mongos", "Wer nicht wählt, bekommt einen zufälligen Champion.", 16, 1150.0],
		["battle_royale", "Tab: Inventar", 14, 220.0], ["battle_royale", "Tab: zurück ins Spiel", 15, 600.0],
		["battle_royale", "Ziehen: umsortieren   ·   Klick: in die Hand   ·   1–5 über einem Gegenstand: auf diesen Platz", 14, 840.0],
		["battle_royale", "Steuerkreuz: anderen Platz wählen   ·   {interact}: hier absetzen   ·   {crouch}: zurücklegen", 14, 840.0]]
	for lang: String in ["de", "en"]:
		Languages.apply(lang)
		for sony: bool in [true, false]:
			MenuPad.sony = sony
			for line: Array in LINES:
				Keybinds.pad_names = PadPlay.names_for(line[0])
				var text := Keybinds.fill(Loc.t(PadPlay.text(line[1])))
				var wide := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x
				_check(wide > 20.0 and wide <= line[3] and not text.contains("{"), "%s (%s, PlayStation %s): „%s“ ist %d breit, Platz ist für %d" % [line[0], lang, sony, text, wide, line[3]])
	Languages.apply("de")
	Keybinds.pad_names = {}


## Die Bildschirmtastatur ist angeordnet wie eine Tastatur der Menüsprache, auch wenn sie schon offen ist.
func _pad_layout() -> void:
	var edit := LineEdit.new()
	add_child(edit)
	var board := preload("res://ui/pad_keyboard.gd").new()
	board.setup(edit)
	add_child(board)
	var rows := func() -> Array:
		var text := "".join(board._keys.map(func(key: Button) -> String: return key.text))
		return [text.substr(10, 10), text.substr(20, 10), text.substr(30)]
	_check(rows.call() == ["qwertzuiop", "asdfghjklü", "yxcvbnmöäß"], "Bildschirmtastatur deutsch: %s" % [rows.call()])
	Languages.apply("en")
	await _frames(2)
	_check(rows.call() == ["qwertyuiop", "asdfghjkl'", "zxcvbnm,.-"], "Bildschirmtastatur englisch: %s" % [rows.call()])
	board._keys[15].pressed.emit()
	board._toggle_case()
	board._keys[30].pressed.emit()
	_check(edit.text == "yZ", "Bildschirmtastatur englisch tippt „%s“" % edit.text)
	board._toggle_signs()
	_check(rows.call()[0] == "!?.,:;-_+*", "Bildschirmtastatur: Zeichen auf Englisch: %s" % rows.call()[0])
	# Jedes Zeichen aus dem Zeichensalat von Spelling Bee ist auch hier zu haben
	var signs := "".join(board._keys.map(func(key: Button) -> String: return key.text))
	for c in preload("res://minigames/spelling_bee/rules.gd").SYMBOLS:
		edit.text = ""
		_check(signs.contains(c), "Bildschirmtastatur: „%s“ fehlt" % c)
		if signs.contains(c):
			board._keys[signs.find(c)].pressed.emit()
			_check(edit.text == c, "Bildschirmtastatur: „%s“ statt „%s“" % [edit.text, c])
	for key: Button in board._keys:
		_check(key.get_theme_font("font").has_char(key.text.unicode_at(0)), "Bildschirmtastatur: Schrift kann „%s“ nicht" % key.text)
	board._toggle_signs()
	board._toggle_case()
	Languages.apply("de")
	await _frames(2)
	_check(rows.call()[0] == "qwertzuiop", "Bildschirmtastatur: wieder deutsch: %s" % rows.call()[0])
	board.free()
	edit.free()


## Champion wählen, laufen, angreifen, alle vier Fähigkeiten mit und ohne Zielen, stehen bleiben, Kamera.
func _pad_liga() -> void:
	var game := _start("liga_der_mongos", 4, true)
	var arena: Node3D = game._arena
	arena.lane = null # keine Vasallen dazwischen
	arena._server_pick_left = 1000.0
	arena.pick_left = 1000.0
	var panel: Control = arena.pick_panel
	_check(panel != null, "Liga: keine Champion-Wahl")
	var list := LigaChampions.all()
	await _marked(panel._buttons[list[0].id], "Liga Wahl")
	_check(panel._cards[list[0].id]._hover, "Liga: markierte Karte ist nicht hervorgehoben")
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(panel._info._text.begins_with("LT  ") and panel._info._text.contains(list[0].abilities[0].name), "Liga: RB erklärt die erste Fähigkeit nicht: „%s“" % panel._info._text)
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(panel._info._text.begins_with("RT  ") and panel._info._text.contains(list[0].abilities[3].name), "Liga: LB blättert nicht zurück: „%s“" % panel._info._text)
	_check(arena.picks.is_empty(), "Liga: gewählt ohne A")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	await _marked(panel._buttons[list[1].id], "Liga zweite Karte")
	_check(panel._info._text == "", "Liga: Erklärung der vorigen Karte bleibt stehen")
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return arena.picks.get(1) == list[1].id, 1.0), "Liga: A wählt nicht (%s)" % arena.picks)
	await _button(JOY_BUTTON_DPAD_LEFT)
	await _button(JOY_BUTTON_A)
	_check(await _until(func() -> bool: return arena.picks.get(1) == list[0].id, 1.0), "Liga: umentscheiden geht nicht (%s)" % arena.picks)
	arena._rpc_picks({ 1: list[0].id, 3: list[3].id }, 1000.0)
	for lang: String in ["en", "de"]: # Sprache mitten in der Wahl gewechselt
		Languages.apply(lang)
		await _frames(2)
		var text: String = panel._buttons[list[3].id].text
		_check(text == ("Spieler 3 has it" if lang == "en" else "Spieler 3 hat ihn"), "Liga: Knopf auf %s: „%s“" % [lang, text])
	await _keyboard()
	_check(panel._buttons.values().all(func(b: Button) -> bool: return b.focus_mode == Control.FOCUS_NONE), "Liga: Karten nehmen mit der Maus den Fokus")
	await _button(JOY_BUTTON_Y)
	arena.picks[1] = "zunder"
	arena.server_finish_pick()
	arena.set_physics_process(false) # der Server steht: Geschosse und Flächen bleiben liegen und lassen sich messen
	await _free("Liga nach der Wahl")
	game._time_left = 100000.0
	var own: PlayerAvatar = game._avatars.local_avatar
	var place := func(id: int, at: Vector3) -> void:
		var figure: PlayerAvatar = game._avatars.get_avatar(id)
		if figure.is_local:
			figure.teleport(at, figure.facing)
		else:
			figure.hold_pose(at, figure.facing, "idle") # ohne Netz holte sie sonst ihren alten Platz zurück
		game._avatars._latest[id][0] = at
	var own_team: int = arena.team_of(1)
	var foes: Array = [2, 3, 4].filter(func(id: int) -> bool: return arena.team_of(id) != own_team)
	var mate: int = [2, 3, 4].filter(func(id: int) -> bool: return arena.team_of(id) == own_team)[0]
	var fresh := func(champion: String) -> void: # alles bereit, niemand in der Nähe
		arena.units[1].assign(LigaChampions.get_def(champion))
		arena.units[1].cd_left.fill(0.0)
		arena.units[1].cd_ready.fill(0.0)
		arena._cast_lock = 0.0
		arena._projectiles.clear()
		arena._areas.clear()
		arena.local_stop()
		place.call(1, Vector3(0, 0, -3.4))
		place.call(mate, Vector3(-20, 0, 8))
		place.call(foes[0], Vector3(20, 0, 8))
		place.call(foes[1], Vector3(20, 0, -8))
	# Hinweise
	var guide := func() -> String: return game._help._pointer._text
	await _shows_all(guide, ["linker Stick: hierhin laufen"], ["linker Stick: hierhin laufen"], ["Rechtsklick: hierhin laufen"], "Liga Führung")
	fresh.call("zunder")
	await _frames(3)
	await _shows_all(func() -> String: return " ".join(range(4).map(LigaActions.ability_label)), ["LT LB RB RT"], ["L2 L1 R1 R2"], ["Q W E R"], "Liga Karten")
	# Gehaltene Fähigkeit: Der Hinweis der Führung steht über ihrer Erklärung, nicht darauf
	for key: String in ["liga_laufen", "liga_angreifen"]:
		GameHelp.mark_seen(key)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var explained: float = arena.hud.bar.global_position.y - 34.0
	await _shows(guide, ["RT halten · rechter Stick zielt"], "Liga Führung Fähigkeit")
	_check(game._help._pointer.target.y <= explained, "Liga: Der Hinweis liegt auf der Erklärung (%s, sie beginnt bei %s)" % [game._help._pointer.target.y, explained])
	GameManager.local_menu_open = true # loslassen, ohne dass sie wirkt
	await _frames(2)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	GameManager.local_menu_open = false
	await _frames(2)
	fresh.call("zunder")
	# Laufen: geradewegs, und nach dem Loslassen steht man
	for way: Array in [[JOY_AXIS_LEFT_X, Vector3.RIGHT], [JOY_AXIS_LEFT_Y, Vector3.BACK]]:
		var from := own.global_position
		await _axis(way[0], 1.0)
		_check(await _until(func() -> bool: return (own.global_position - from).dot(way[1]) > 1.0, 3.0), "Liga: linker Stick läuft nicht (%s)" % (own.global_position - from))
		await _axis(way[0], 0.0)
	_check(not arena.mover.is_moving() and arena.mover.stick == Vector2.ZERO, "Liga: läuft nach dem Loslassen weiter")
	# Angreifen: der nächste; mit dem rechten Stick der in dieser Richtung; gehalten ruht der linke Stick
	fresh.call("zunder")
	place.call(foes[0], Vector3(3, 0, -3.4))
	place.call(foes[1], Vector3(-4.5, 0, -3.4))
	var health: float = arena.units[foes[0]].hp
	await _press(JOY_BUTTON_A, true)
	_check(arena.attack_target() == foes[0], "Liga: A greift nicht den nächsten an (%d)" % arena.attack_target())
	_check(await _until(func() -> bool: return arena.units[foes[0]].hp < health, 2.0), "Liga: der Angriff trifft nicht")
	await _axis(JOY_AXIS_LEFT_X, -1.0)
	_check(arena.attack_target() == foes[0] and arena.mover.stick == Vector2.ZERO, "Liga: mit gehaltenem A läuft man davon")
	await _press(JOY_BUTTON_A, false)
	_check(arena.attack_target() == arena.NO_TARGET and arena.mover.stick.x < -0.9, "Liga: nach A geht es mit dem linken Stick nicht weiter")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	place.call(1, Vector3(0, 0, -3.4))
	await _axis(JOY_AXIS_RIGHT_X, -1.0)
	_check(arena.hovered_enemy() and arena.hovered_enemy().id == foes[1], "Liga: markiert nicht den Gegner in Richtung des rechten Sticks")
	await _button(JOY_BUTTON_A)
	_check(arena.attack_target() == foes[1], "Liga: A greift nicht den in Richtung des rechten Sticks an")
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check(arena.attack_target() == foes[1], "Liga: kurz gedrückt greift man nicht weiter an")
	await _button(JOY_BUTTON_B)
	_check(arena.attack_target() == arena.NO_TARGET, "Liga: B bleibt nicht stehen")
	# Geschoss: halten zielt, loslassen wirkt; auch wenn der Daumen kurz vorher vom Stick ist
	fresh.call("zunder")
	var casts: int = arena.cast_count
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check(arena.held_slot() == 0 and arena.cast_count == casts, "Liga: LT zielt nicht erst")
	await _axis(JOY_AXIS_RIGHT_Y, -1.0)
	_check((arena.mouse_ground() - own.global_position).normalized().dot(Vector3.FORWARD) > 0.99, "Liga: rechter Stick zielt nicht nach oben")
	await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_check(arena.cast_count == casts + 1 and arena._projectiles.size() == 1 and arena._projectiles[0]["dir"].dot(Vector3.FORWARD) > 0.99, "Liga: LT wirkt nicht nach oben: %s" % [arena._projectiles])
	# Fläche: der halbe Ausschlag zielt näher, ohne Stick auf den Gegner
	fresh.call("zunder")
	arena._cast_lock = 0.0
	await _press(JOY_BUTTON_LEFT_SHOULDER, true)
	await _axis(JOY_AXIS_RIGHT_X, 0.575)
	await _press(JOY_BUTTON_LEFT_SHOULDER, false)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check(arena._areas.size() == 1 and absf(arena._areas[0]["pos"].distance_to(own.global_position) - 5.0) < 0.6 and arena._areas[0]["pos"].x > 4.0, "Liga: LB zielt nicht halb so weit: %s" % [arena._areas])
	fresh.call("zunder")
	place.call(foes[1], Vector3(-4, 0, -6))
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(arena._areas.size() == 1 and arena._areas[0]["pos"].distance_to(Vector3(-4, 0, -6)) < 0.5, "Liga: RT zielt ohne Stick nicht auf den Gegner: %s" % [arena._areas])
	# Sprung: ohne rechten Stick dorthin, wohin man läuft
	fresh.call("zunder")
	await _axis(JOY_AXIS_LEFT_Y, 1.0)
	await _press(JOY_BUTTON_RIGHT_SHOULDER, true)
	var before := own.global_position
	await _press(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(await _until(func() -> bool: return own.global_position.z - before.z > 4.0, 2.0), "Liga: RB springt nicht in Laufrichtung (%s)" % (own.global_position - before))
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	# Helfen: ohne Stick dem mit dem wenigsten Leben
	fresh.call("pflaster")
	place.call(mate, Vector3(3, 0, -3.4))
	arena.units[mate].hp = 50.0
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_check(arena.units[mate].hp > 51.0, "Liga: LT heilt nicht den Schwächsten (%s)" % arena.units[mate].hp)
	# Pausenmenü und Emote-Rad: nichts wirkt, auch nicht beim Loslassen
	fresh.call("zunder")
	casts = arena.cast_count
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	GameManager.local_menu_open = true
	await _frames(2)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	GameManager.local_menu_open = false
	await _frames(2)
	await _press(JOY_BUTTON_LEFT_SHOULDER, true)
	MenuPad.wheel_open = true
	await _frames(3)
	await _press(JOY_BUTTON_LEFT_SHOULDER, false)
	MenuPad.wheel_open = false
	await _frames(3)
	_check(arena.cast_count == casts, "Liga: im Menü oder mit offenem Emote-Rad wirkt eine Fähigkeit")
	# Kamera
	await _button(JOY_BUTTON_DPAD_UP)
	_check(arena.camera.zoom < 0.95, "Liga: Steuerkreuz hoch zoomt nicht (%s)" % arena.camera.zoom)
	await _button(JOY_BUTTON_DPAD_DOWN)
	await _button(JOY_BUTTON_DPAD_DOWN)
	_check(arena.camera.zoom > 1.05, "Liga: Steuerkreuz runter zoomt nicht (%s)" % arena.camera.zoom)
	await _button(JOY_BUTTON_Y)
	_check(arena.camera.zoom == 1.0, "Liga: Y setzt die Kamera nicht zurück")
	# Zurück zur Tastatur: Q wirkt mit der Maus wie immer, der Stick gilt nicht mehr
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _keyboard()
	await _frames(2)
	_check(arena.mover.stick == Vector2.ZERO, "Liga: der Stick läuft mit der Tastatur weiter")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _keyboard()
	casts = arena.cast_count
	for on: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_Q
		key.pressed = on
		Input.parse_input_event(key)
		await _frames(2)
	_check(arena.cast_count == casts + 1, "Liga: Q wirkt nicht mehr")
	await _button(JOY_BUTTON_Y)
	await _drop(game)


func hud_of(game: Minigame) -> Callable:
	return func() -> String: return game._hud_label.text


func _duel(mutation: String) -> Minigame:
	_mutation = mutation
	var game := _start("tasten_duell", 4, false)
	_mutation = ""
	game._duration = 1000.0
	game._time_left = 990.0 # die Runde soll nicht vor dem Test enden, und der Ratendeckel hat Luft
	return game


## Drückt die Knöpfe nacheinander; so viele davon zählen.
func _mash(game: Minigame, pressed: Array, wanted: int, what: String) -> void:
	var before: int = game._counts[1]
	for button: JoyButton in pressed:
		await _button(button)
	await _until(func() -> bool: return game._counts[1] >= before + wanted, 1.0)
	_check(game._counts[1] == before + wanted, "%s: %d statt %d gezählt" % [what, game._counts[1] - before, wanted])


## Laufen, springen, umschauen; der Hinweis unten folgt mitten in der Runde dem Gerät.
func _pad_jump() -> void:
	await _keyboard()
	var game := _start("jump_and_run")
	await _frames(3)
	_contains(game._hint_label.text, ["WASD laufen", "Leertaste springen", "Maus: Kamera"], "Jump and Run")
	await _button(JOY_BUTTON_Y)
	_names(game._hint_label.text, ["linker Stick laufen", "A springen", "rechter Stick: Kamera"], "Jump and Run")
	await _keyboard()
	_contains(game._hint_label.text, ["WASD laufen", "Leertaste springen", "Maus: Kamera"], "Jump and Run zurück")
	await _button(JOY_BUTTON_Y)
	await _check_walk(game._avatars.local_avatar, "Jump and Run")
	await _check_look("Jump and Run")
	await _drop(game)


## Was nur einmal gesetzt wird (Karte, Mitteilung, Hinweiszeile, Tastenkappe), wechselt mit dem Gerät.
func _pad_switch() -> void:
	var game := _setup("kissenschlacht", 4, true)
	_go(game)
	game._timer = 0.0
	await _until(func() -> bool: return game._state == game.State.FIGHT, 2.0)
	var help := game._help as GameHelp
	help.clear()
	help.show_card("{move} laufen", "", Color.WHITE, ["{jump} springen"])
	help.step("{primary} zuschlagen")
	var draws := [0]
	var ring: Control = game._swing_ring
	ring.draw.connect(func() -> void: draws[0] += 1)
	for pad: bool in [false, true]:
		await _frames(3)
		draws[0] = 0
		if pad:
			await _button(JOY_BUTTON_Y)
		else:
			await _keyboard()
		var shown := [help._card_title.text, help._card_steps[0].text, help.step_text()]
		var wanted: Array = ["linker Stick laufen", "A springen", "RT zuschlagen"] if pad \
				else ["WASD laufen", "Leertaste springen", "Linksklick zuschlagen"]
		for i in wanted.size():
			_contains(shown[i], [wanted[i]], "Wechsel")
		_check(draws[0] > 0, "Wechsel: Tastenkappe wird nicht neu gezeichnet")
	# Die Erklärung kommt erst, wenn die Karte weg ist
	help.clear()
	help.explain_once("wechsel_test", "{interact} benutzen", 60.0)
	for pad: bool in [false, true]:
		await _frames(3)
		if pad:
			await _button(JOY_BUTTON_Y)
		else:
			await _keyboard()
		_contains(help.note_text(), ["X benutzen" if pad else "E benutzen"], "Wechsel Erklärung")
	await _drop(game)
	# Mongo-Mechs: der Hinweis zum Vorführen nennt das Gerät ohne Platzhalter
	game = _setup("mongo_mechs", 4, true)
	_go(game)
	await _frames(4)
	_contains(game._help.step_text(), ["Wähl ein Teil"], "Mechs Vorführen")
	await _keyboard()
	_contains(game._help.step_text(), ["Klick ein Teil an"], "Mechs Vorführen")
	await _button(JOY_BUTTON_Y)
	_contains(game._help.step_text(), ["Wähl ein Teil"], "Mechs Vorführen zurück")
	await _drop(game)


## Am PlayStation-Controller nennen alle Hinweise dessen Knöpfe, sonst die von Xbox; ein Wechsel wirkt sofort.
func _pad_playstation() -> void:
	const XBOX := ["A", "B", "X", "Y", "LB", "RB", "LT", "RT"]
	await _button(JOY_BUTTON_Y)
	var was := MenuPad.sony
	var game := Minigame.new()
	add_child(game)
	PadPlay.make(game)
	for step: Array in [[false, "X", "RT", "A"], [true, "Quadrat", "R2", "Kreuz"], [false, "X", "RT", "A"], [true, "Quadrat", "R2", "Kreuz"]]:
		MenuPad.sony = step[0]
		await _frames(2)
		var shown := [Keybinds.label(&"interact"), Keybinds.first_label(&"primary"), Keybinds.fill("{jump}")]
		_check(shown == step.slice(1), "PlayStation %s: Hinweise nennen %s" % [step[0], shown])
	_check(Keybinds.label(&"crouch") == "Kreis" and Keybinds.label(&"reload") == "Dreieck" and Keybinds.label(&"dash") == "L1"
			and Keybinds.label(&"spectate_next") == "R1" and Keybinds.label(&"aim") == "L2", "PlayStation: falsche Namen")
	for id: String in PadPlay.MODES:
		var names := PadPlay.names_for(id)
		_check(names.size() == PadPlay.MODES[id].size() + 1 and names[&"emote_menu"] == "Share/Create", "PlayStation, %s: Namen fehlen" % id)
		for action: StringName in names:
			_check(not names[action] in XBOX, "PlayStation, %s: %s heißt noch %s" % [id, action, names[action]])
	MenuPad.sony = false
	_check(PadPlay.names_for("battle_royale") == PadPlay.ROYALE.merged({ &"emote_menu": "View" }), "Xbox: Namen im Ladescreen verändert")
	MenuPad.sony = was
	game.free()
	await _frames(1)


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
	for sony: bool in [true, false]:
		MenuPad.sony = sony
		overlay._show_intro(MinigameRegistry.get_info("mongo_fighters"))
		var line := _texts(overlay._loading_clip).get_slice("Steuerung:", 1)
		_names(line, ["Kreuz springen", "L1 blocken", "Quadrat leicht", "Dreieck schwer", "Kreis Spezial"] if sony else ["A springen", "LB blocken", "X leicht", "Y schwer", "B Spezial"], "Ladescreen mongo_fighters")
		_check(not line.contains("Gamepad"), "Ladescreen mongo_fighters: feste Xbox-Knöpfe: " + line)
	overlay._show_intro(MinigameRegistry.get_info("spelling_bee"))
	_check(_texts(overlay._loading_clip).contains("Tastatur: Wort tippen"), "Ladescreen: Knöpfe in einem Modus ohne Controller")
	_check(_needs_mouse(overlay), "Ladescreen: „Braucht Maus und Tastatur“ fehlt in einem Modus ohne Controller")
	await _keyboard()
	_check(not _needs_mouse(overlay), "Ladescreen: „Braucht Maus und Tastatur“ steht auch ohne Controller da")
	overlay._show_intro(MinigameRegistry.get_info("spelling_bee"))
	_check(not _needs_mouse(overlay), "Ladescreen mit Tastatur: Hinweis zum Controller")
	overlay._show_intro(MinigameRegistry.get_info("hot_potato"))
	_check(_texts(overlay._loading_clip).contains("T halten"), "Ladescreen mit Tastatur: Taste fürs Emote-Rad fehlt")
	await _button(JOY_BUTTON_Y)
	overlay._show_intro(MinigameRegistry.get_info("hot_potato"))
	_check(_texts(overlay._loading_clip).contains("Emotes: View öffnet"), "Ladescreen: Emote-Knopf fehlt")
	await _keyboard()
	overlay._show_intro(MinigameRegistry.get_info("spelling_bee"))
	await _button(JOY_BUTTON_Y)
	_check(_needs_mouse(overlay), "Ladescreen: Hinweis kommt nicht, wenn der Controller übernommen wird")
	Languages.apply("en")
	overlay._show_intro(MinigameRegistry.get_info("spelling_bee"))
	_check(tr("Braucht Maus und Tastatur") == "Needs mouse and keyboard", "Ladescreen: Hinweis nicht übersetzt")
	Languages.apply("de")
	for id: String in PadPlay.MODES:
		overlay._show_intro(MinigameRegistry.get_info(id))
		_check(not _needs_mouse(overlay), "Ladescreen %s: „Braucht Maus und Tastatur“ trotz Controller" % id)
	for step: Array in [["stichfest", "Steuerkreuz: Ansage"], ["brueckenbauer", "LB / RB: Baustoff"], ["mongo_imbiss", "Steuerkreuz und A"],
			["plattform_fallen", "linker Stick laufen · A springen · rechter Stick: Kamera"], ["sand_run", "LB/RB zuschauen"],
			["bodenlava", "RT stampfen"], ["sumo_ring", "RT oder LB rempeln"], ["malerei", "RT Farbbombe"], ["ritterturnier", "RT oder A: Lanze senken"], ["uboot_sonar", "A Sonar-Ping"], ["flugabwehr", "X an eine freie Flak setzen"], ["chaos_minigolf", "rechter Stick: zielen · RT halten"], ["mongo_date", "Steuerkreuz: Antwort wählen · A nimmt sie"], ["mongo_boerse", "A: kaufen (all in)"], ["pferderennen", "Steuerkreuz: Läuferin wählen · A setzt"], ["wissensabfrage", "Steuerkreuz: Antwort wählen bzw. Regler"], ["lasertag", "rechter Stick zielen · RT (halten) schießen"], ["scharfschuetzen", "rechter Stick zielen · RT schießen · LT (halten) Zielfernrohr"], ["verstecken", "rechter Stick umsehen · X: in angeschautes"], ["kartrennen", "RT Gas · LT Bremse"], ["flieger", "rechter Stick lenken · Stick hoch/Stick runter Gas"], ["mongo_panzer", "rechter Stick zielen · RT schießen · LT oder A Mine legen"], ["schleuder_mongos", "RT halten, rechter Stick nach hinten ziehen"], ["lampenfieber", "Steuerkreuz: Lampe wählen · A drückt sie"], ["tasten_duell", "Steuerung: A"], ["klavier_hero", "LT  LB  RB  RT"], ["pointen_battle", "Steuerkreuz und A: Pointe tippen"], ["kritzel_raten", "RT halten malt"], ["liga_der_mongos", "linker Stick laufen · A (halten) angreifen · LT LB RB RT Fähigkeit"], ["battle_royale", "LB/RB Platz"]]:
		overlay._show_intro(MinigameRegistry.get_info(step[0]))
		_names(_texts(overlay._loading_clip), [step[1]], "Ladescreen " + step[0])
	_check(Keybinds.pad_names.is_empty(), "Ladescreen lässt die Knopfnamen stehen")
	overlay.free()


func _needs_mouse(overlay: Control) -> bool:
	return overlay.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.visible and not label.is_queued_for_deletion() and label.text == "Braucht Maus und Tastatur")


## View öffnet und schließt das Emote-Rad, der Stick zeigt, A löst aus. Das Minispiel merkt davon nichts, auch nicht vom
## Loslassen danach. Kein Modus belegt den Knopf.
func _pad_wheel() -> void:
	for set_of: Dictionary in [PadPlay.BUTTONS] + PadPlay.BINDINGS.values().map(func(b: Dictionary) -> Dictionary: return b["buttons"]):
		_check(not set_of.values().has(JOY_BUTTON_BACK), "Emote-Knopf ist schon belegt: %s" % set_of)
	var wheel := EmoteWheel.new()
	add_child(wheel)
	var emotes: Array = []
	var note := func(_id: int, emote: String) -> void: emotes.append(emote)
	NetworkManager.emote_played.connect(note)
	var game := _start("hot_potato", 5, false)
	var own: PlayerAvatar = game._avatars.local_avatar
	await _until(func() -> bool: return own.is_on_floor(), 1.0)
	await _frames(5)
	await _button(JOY_BUTTON_BACK)
	_check(wheel.is_open(), "Emote-Rad: View öffnet es nicht")
	var from := own.global_position
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check(wheel._hovered == 2, "Emote-Rad: Stick rechts zeigt auf %d" % wheel._hovered)
	await _frames(20)
	_check(own.global_position.distance_to(from) < 0.1, "Emote-Rad: Der Stick bewegt dabei die Figur")
	var wanted: String = CosmeticProgress.get_active_wheel()[2]
	await _press(JOY_BUTTON_A, true)
	_check(not wheel.is_open() and emotes == [wanted], "Emote-Rad: A löst „%s“ nicht aus: %s" % [wanted, emotes])
	var jumped := false
	for i in 10:
		await _frames(1)
		jumped = jumped or own.velocity.y > 1.0
	_check(not jumped, "Emote-Rad: Das A springt danach auch")
	_check(own.global_position.distance_to(from) < 0.1, "Emote-Rad: Der noch gehaltene Stick läuft gleich los")
	await _press(JOY_BUTTON_A, false)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	await _check_walk(own, "nach dem Emote-Rad")
	# Nach der Maus, zweimal View: auf und wieder zu, ohne Emote
	await _keyboard()
	for open: bool in [true, false]:
		await _button(JOY_BUTTON_BACK)
		_check(wheel.is_open() == open and MenuPad.wheel_open == open, "Emote-Rad: View macht es nicht %s" % ("auf" if open else "zu"))
	_check(emotes.size() == 1, "Emote-Rad: Schließen löst ein Emote aus")
	Settings.input_device = Settings.INPUT_KEYBOARD
	await _button(JOY_BUTTON_BACK)
	_check(not wheel.is_open(), "Emote-Rad: geht bei „Maus und Tastatur“ mit dem Controller auf")
	Settings.input_device = Settings.INPUT_AUTO
	await _button(JOY_BUTTON_Y)
	NetworkManager.emote_played.disconnect(note)
	await _drop(game)
	wheel.free()


## Kein Text für den Controller nennt noch Maus oder Tasten, jeder ist übersetzt, und ohne Controller gilt der alte.
func _pad_texts() -> void:
	await _button(JOY_BUTTON_Y)
	for source: String in PadPlay.TEXTS:
		_check(PadPlay.text(source) == PadPlay.TEXTS[source] and source != PadPlay.TEXTS[source], "Kein Text für den Controller: " + source)
		for word: String in ["Klick", "klick", "Maus", "Tast"]:
			_check(not PadPlay.text(source).contains(word), "Text für den Controller nennt %s: %s" % [word, PadPlay.text(source)])
	var game := _start("stichfest", 4, false)
	await _frames(4)
	_names(_texts(game._help._card) + game._hint_label.text, [], "Stichfest")
	game._state = game._state.duplicate(true)
	game._state["phase"] = game.Phase.PLAYING
	game._state["current"] = 1
	game._refresh_hud()
	_names(game._hint_label.text, ["Wähl eine Karte", "A bestätigt"], "Stichfest am Zug")
	await _keyboard()
	_check(game._hint_label.text.begins_with("Klick eine Karte an"), "Stichfest: Hinweis wechselt nicht zur Maus: " + game._hint_label.text)
	await _button(JOY_BUTTON_Y)
	await _drop(game)


func _texts(node: Node) -> String:
	var text := ""
	if node is Label:
		text = node.text + "\n"
	elif node is RichTextLabel:
		text = node.get_parsed_text() + "\n"
	for child in node.get_children():
		text += _texts(child)
	return text
