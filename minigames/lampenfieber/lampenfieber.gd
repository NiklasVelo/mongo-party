extends Minigame
## Lampenfieber: Jeder sieht nur seine eigene Wand mit 4x4 Lampen. Eine Reihenfolge
## blinkt auf (alle bekommen dieselbe), danach muss man sie nachklicken.
## Stufe 1: 2 Lampen, Stufe 2: 3 Lampen, ... Wer sich vertut oder zu langsam ist,
## fliegt raus. Vertun sich alle Übrigen in derselben Stufe, ist das Spiel vorbei und sie
## teilen sich den Sieg. Der Letzte gewinnt.
##
## Server: würfelt die Reihenfolge, prüft jeden Klick und entscheidet, wer raus ist.
## Clients: zeigen das Blinken, geben sofortiges Feedback und schicken jeden Klick.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Theater := preload("res://minigames/lampenfieber/theater.gd")
const CmdLine := preload("res://core/cmdline.gd")

const GRID := 4
## Mutation „Kleines Feld“: nur SMALL_GRID x SMALL_GRID Lampen. Ohne Rekord (der gilt fürs große Feld).
const SMALL := "kleines_feld"
const SMALL_GRID := 2
const START_LENGTH := 2
const MAX_LENGTH := 16
const LAMP_SPACING := 1.15
const LAMP_SIZE := 0.95
## Leuchtdauer pro Lampe: am Anfang länger, später kürzer.
const BLINK_ON_START := 0.6
const BLINK_ON_MIN := 0.3
const BLINK_GAP := 0.2
## Pause vor dem ersten Blinken.
const SHOW_LEAD := 0.9
## Zeit zum Nachklicken: Grundzeit + pro Lampe.
const INPUT_BASE := 4.0
const INPUT_PER_LAMP := 1.0
const RESULT_TIME := 2.5

## Jede Lampe hat ihren eigenen Ton (unten links tief, oben rechts hoch): Halbtöne über dem
## tiefsten, aus der Moll-Pentatonik. So klingt jede Reihenfolge wie eine kleine Melodie.
const SCALE: Array[int] = [0, 3, 5, 7, 10]
## Ab so vielen Sekunden Restzeit tickt es.
const TICK_FROM := 3

const COLOR_OFF := Color(0.2, 0.21, 0.28)
const COLOR_HOVER := Color(0.42, 0.46, 0.62)
const COLOR_BLINK := Color(1.0, 0.82, 0.25)
const COLOR_GOOD := Color(0.3, 1.0, 0.45)
const COLOR_BAD := Color(1.0, 0.25, 0.2)

enum State { WAITING, SHOW, INPUT, RESULT, DONE }

## Lampen je Reihe und Spalte in dieser Runde (GRID, mit Mutation SMALL_GRID)
var _grid := GRID
@onready var _lamps_root: Node3D = $Wall/Lamps
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _length := START_LENGTH
var _stage := 0
var _sequence: Array = []
var _alive: Array[int] = []
## Pro Spieler in dieser Stufe: Anzahl richtiger Klicks und "" / "done" / "failed".
var _progress: Dictionary = {}
var _status: Dictionary = {}
## Peer-ID -> Stufe, in der er rausgeflogen ist
var _out_stage: Dictionary = {}

# Lampen (nur mit Bildschirm)
var _lamp_nodes: Array[Node3D] = []
var _lamp_mats: Array[StandardMaterial3D] = []
var _hovered := -1 # Lampe unter dem Mauszeiger bzw. am Controller die gewählte
var _mouse_on := -1
var _pad_on := -1
var _flash_until: Array[float] = []
var _my_clicks := 0
var _show_tween: Tween
var _input_left := 0.0
var _input_total := 1.0
var _last_tick := 0
var _character: Character
var _theater: Theater

# HUD
var _stage_label: Label
var _hint_label: Label
var _time_bar: ProgressBar
var _list: VBoxContainer
var _center_label: Label

# Nur Server
var _timer := 0.0
var _score: Dictionary = {}

# Nur Testbots
var _bot_timer := -1.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_grid = SMALL_GRID if has_mutation(SMALL) else GRID
	_alive = p_players.duplicate()
	for id in p_players:
		_progress[id] = 0
		_status[id] = ""
	if NetworkManager.is_dedicated_server():
		return
	_theater = Theater.new()
	add_child(_theater)
	_theater.build($Wall)
	_build_hud()
	_build_lamps()
	_build_pads()
	# Die eigene Figur steht links neben der Wand und schaut zu ihr.
	if is_participant():
		_character = CharacterScene.instantiate()
		add_child(_character)
		_character.position = Vector3(-3.7, 0, 1.6)
		var look := Vector3(0.92, 0, 0.39) # halb zur Wand, halb zur Kamera
		_character.rotation.y = atan2(-look.x, -look.z)
		_character.setup_for_player(local_id())
	# Lampen mit der Maus anklicken können (Strahl-Picking auf Area3D)
	get_viewport().physics_object_picking = true
	_hint_label.text = "Gleich geht's los …"
	_refresh_list()


func _exit_tree() -> void:
	if not NetworkManager.is_dedicated_server():
		get_viewport().physics_object_picking = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_timer = 1.0


func on_player_left(id: int) -> void:
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _state in [State.SHOW, State.INPUT]:
		_hurry_if_all_resolved()


func force_finish() -> void:
	_finish_game()
	finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


func _process(delta: float) -> void:
	if _state == State.INPUT and _time_bar:
		_input_left = maxf(0.0, _input_left - delta)
		_time_bar.value = _input_left / _input_total
		var seconds := ceili(_input_left)
		if seconds <= TICK_FROM and seconds > 0 and seconds != _last_tick and _can_click():
			_last_tick = seconds
			Sfx.play("lampe_tick", -11.7, 0.0, self, 1.0 + 0.12 * (TICK_FROM - seconds))
		_bot_tick(delta)
	_update_lamp_colors()
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE:
		_timer -= delta
		if _timer <= 0.0:
			_server_next_step()


# --- Server: Ablauf ----------------------------------------------------------------

func _server_next_step() -> void:
	match _state:
		State.WAITING, State.RESULT:
			if _state == State.RESULT and _is_over():
				_finish_game()
			else:
				_next_stage()
		State.SHOW, State.INPUT:
			_resolve_stage()


func _next_stage() -> void:
	_stage += 1
	var sequence: Array = []
	while sequence.size() < _length:
		var cell := randi() % (_grid * _grid)
		if sequence.is_empty() or sequence[-1] != cell: # nie zweimal direkt hintereinander
			sequence.append(cell)
	var on_time := maxf(BLINK_ON_MIN, BLINK_ON_START - 0.04 * (_length - START_LENGTH))
	var data := {
		"stage": _stage, "sequence": sequence, "on_time": on_time,
		"input_time": INPUT_BASE + INPUT_PER_LAMP * _length,
	}
	_timer = _show_duration(data) + data["input_time"] + 0.5 # etwas Puffer für die Latenz
	_on_stage(data)
	rpc_clients(&"_rpc_stage", data)


func _show_duration(data: Dictionary) -> float:
	return SHOW_LEAD + (data["sequence"] as Array).size() * (float(data["on_time"]) + BLINK_GAP)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_click(stage: int, cell: int) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if stage != _stage or not _alive.has(id) or _status.get(id, "") != "" or _state not in [State.SHOW, State.INPUT]:
		return
	var count: int = _progress[id]
	var status := ""
	if cell == _sequence[count]:
		count += 1
		if count == _sequence.size():
			status = "done"
	else:
		status = "failed"
	_on_progress(id, count, status)
	rpc_clients(&"_rpc_progress", id, count, status)
	_hurry_if_all_resolved()


var _all_failed_end := false


func _hurry_if_all_resolved() -> void:
	for id in _alive:
		if _status.get(id, "") == "":
			return
	_timer = minf(_timer, 0.6)


func _resolve_stage() -> void:
	var failed: Array[int] = []
	for id in _alive:
		if _status.get(id, "") != "done":
			failed.append(id) # falsch geklickt oder Zeit abgelaufen
		else:
			if _grid == GRID:
				report_record([id], _sequence.size())
	var out: Array[int] = []
	var all_failed := failed.size() == _alive.size() and players.size() > 1
	if all_failed:
		_all_failed_end = true # alle Übrigen teilen sich Platz 1
	else:
		out = failed
		_length = mini(_length + 1, MAX_LENGTH + 1)
	for id in out:
		_out_stage[id] = _stage
		# Wer in derselben Stufe weiter kam, ist besser platziert.
		_score[id] = _stage * 100 + int(_progress[id])
		NetworkManager.log_info("Lampenfieber: %s ist raus (Stufe %d, %d/%d)" % [
				get_player_name(id), _stage, _progress[id], _sequence.size()])
	var result := { "out": out, "all_failed": all_failed }
	_timer = RESULT_TIME
	_on_stage_result(result)
	rpc_clients(&"_rpc_stage_result", result)


func _is_over() -> bool:
	if _length > MAX_LENGTH or _all_failed_end:
		return true
	return _alive.is_empty() if players.size() == 1 else _alive.size() <= 1


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	for id in _alive:
		_score[id] = 1000000
	var names: Array = _alive.map(func(id: int) -> String: return get_player_name(id))
	var text := Loc.msg("Alle sind raus!")
	if names.size() == 1:
		text = winner_message(names)
	elif names.size() > 1:
		text = Loc.msg("%s teilen sich den Sieg!", [Loc.list(names, " & ")])
	if players.size() == 1:
		text = Loc.msg("Du hast Stufe %d erreicht!", [_stage])
	_on_game_over(text, _alive.duplicate())
	rpc_clients(&"_rpc_game_over", text, _alive)
	finish_after(make_ranking(_score)) # erst der Siegertext über der Wand, dann die Ergebnistafel


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_stage(data: Dictionary) -> void:
	_on_stage(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_progress(id: int, count: int, status: String) -> void:
	_on_progress(id, count, status)


@rpc("authority", "call_remote", "reliable")
func _rpc_stage_result(result: Dictionary) -> void:
	_on_stage_result(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_stage(data: Dictionary) -> void:
	_state = State.SHOW
	_stage = data["stage"]
	_sequence = data["sequence"]
	for id in _alive:
		_progress[id] = 0
		_status[id] = ""
	_my_clicks = 0
	_bot_timer = -1.0
	if _lamp_nodes.is_empty():
		return # dedizierter Server: keine Anzeige
	_input_total = data["input_time"]
	_input_left = _input_total
	_time_bar.value = 1.0
	_time_bar.visible = false
	_center_label.text = ""
	_stage_label.text = tr("Stufe %d   ·   %d Lampen") % [_stage, _sequence.size()]
	_hint_label.text = "Gut aufpassen …"
	_theater.set_mood(Theater.WARM)
	if _character and _alive.has(local_id()):
		_character.anim = "idle"
	_refresh_list()
	Sfx.play("lampe_stufe", -11.7, 0.0, self)
	# Blink-Animation
	if _show_tween:
		_show_tween.kill()
	var on_time: float = data["on_time"]
	_show_tween = create_tween()
	_show_tween.tween_interval(SHOW_LEAD)
	for cell: int in _sequence:
		_show_tween.tween_callback(_blink.bind(cell, on_time))
		_show_tween.tween_interval(on_time + BLINK_GAP)
	_show_tween.tween_callback(_begin_input)


func _begin_input() -> void:
	_state = State.INPUT
	_last_tick = 0
	_time_bar.visible = true
	_theater.set_mood(Color(0.55, 0.7, 1.0))
	if not is_participant():
		_hint_label.text = "Du schaust zu."
	elif not _alive.has(local_id()):
		_hint_label.text = "Du bist raus – schau, wie weit die anderen kommen."
	else:
		_hint_label.text = tr("Jetzt du!   0 / %d") % _sequence.size()
		Sfx.play("lampe_los", -13.7, 0.0, self)
		if CmdLine.has_flag("bot"):
			_bot_timer = 0.6


func _on_progress(id: int, count: int, status: String) -> void:
	_progress[id] = count
	_status[id] = status
	_refresh_list()


func _on_stage_result(result: Dictionary) -> void:
	_state = State.RESULT
	_bot_timer = -1.0
	var out: Array = result["out"]
	for id: int in out:
		_alive.erase(id)
		_out_stage[id] = _stage
	if _lamp_nodes.is_empty():
		return
	_time_bar.visible = false
	var me := local_id()
	if out.has(me):
		_hint_label.text = "Du bist raus!"
		Sfx.play("lampe_raus", -9.7, 0.0, self)
		if _character:
			_character.anim = "sit"
	elif result["all_failed"]:
		_hint_label.text = "Alle haben sich vertan – ihr teilt euch den Sieg!"
	elif _alive.has(me):
		_hint_label.text = "Geschafft! Nächste Stufe: eine Lampe mehr."
		if _character:
			_character.anim = "cheer"
	_refresh_list()


func _on_player_left(id: int) -> void:
	_status[id] = "left"
	_refresh_list()


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_bot_timer = -1.0
	if _lamp_nodes.is_empty():
		return
	_center_label.text = Loc.render(text)
	_theater.set_mood(Theater.WARM, true)
	_hint_label.text = ""
	_time_bar.visible = false
	if _character:
		_character.anim = "cheer" if winners.has(local_id()) else "sit"
	_refresh_list()


# --- Eingabe -----------------------------------------------------------------------

## Kann der lokale Spieler gerade klicken?
func _can_click() -> bool:
	var me := local_id()
	return _state == State.INPUT and _alive.has(me) and _status.get(me, "") == "" \
			and _my_clicks < _sequence.size() and not GameManager.local_menu_open


func _on_lamp_input(_camera: Node, event: InputEvent, _pos: Vector3, _normal: Vector3, _shape: int, cell: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(cell)


func _click(cell: int) -> void:
	if not _can_click():
		return
	var expected: int = _sequence[_my_clicks]
	_press_effect(cell)
	Sfx.play("lampe_klick", -17.7, 0.03, self)
	if cell == expected:
		_my_clicks += 1
		_flash(cell, COLOR_GOOD, 0.35)
		_play_tone(cell)
		if _my_clicks == _sequence.size():
			_hint_label.text = "Richtig! Warte auf die anderen …"
			Sfx.play("lampe_richtig", -12.7, 0.0, self)
			_theater.set_mood(COLOR_GOOD, true)
			if _character:
				_character.anim = "cheer"
		else:
			_hint_label.text = tr("Jetzt du!   %d / %d") % [_my_clicks, _sequence.size()]
	else:
		# Fehler: falsche Lampe rot, richtige grün zeigen
		_my_clicks = _sequence.size()
		_flash(cell, COLOR_BAD, 1.2)
		_flash(expected, COLOR_GOOD, 1.2)
		_shake_wall()
		_theater.set_mood(COLOR_BAD)
		Sfx.play("lampe_falsch", -13.7, 0.0, self)
		_hint_label.text = "Falsch!"
	rpc_server(&"_rpc_click", _stage, cell)


func _on_lamp_hover(cell: int, inside: bool) -> void:
	if inside:
		_mouse_on = cell
	elif _mouse_on == cell:
		_mouse_on = -1


func _on_pad_hover(cell: int, inside: bool) -> void:
	if inside:
		_pad_on = cell
	elif _pad_on == cell:
		_pad_on = -1


## Nur Testbots (--bot): klickt nach und nach, liegt manchmal daneben.
func _bot_tick(delta: float) -> void:
	if _bot_timer < 0.0:
		return
	_bot_timer -= delta
	if _bot_timer < 0.0 and _can_click():
		var cell: int = _sequence[_my_clicks]
		if randf() < 0.07:
			cell = (cell + 1) % (_grid * _grid)
		_click(cell)
		_bot_timer = 0.45


# --- Lampen ------------------------------------------------------------------------

func _build_lamps() -> void:
	# Weniger Lampen werden größer und füllen dieselbe Wand
	var zoom := float(GRID) / _grid
	# Runde Glühlampe in einer Messingfassung; anklicken lässt sich das ganze Feld
	var mesh := SphereMesh.new()
	mesh.radius = LAMP_SIZE * zoom * 0.41
	mesh.height = mesh.radius * 1.3
	mesh.radial_segments = 28
	mesh.rings = 12
	var socket := TorusMesh.new()
	socket.inner_radius = LAMP_SIZE * zoom * 0.38
	socket.outer_radius = LAMP_SIZE * zoom * 0.5
	socket.rings = 28
	socket.ring_segments = 8
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.75, 0.52, 0.2)
	brass.metallic = 0.5
	brass.roughness = 0.35
	var shape := BoxShape3D.new()
	shape.size = Vector3(LAMP_SIZE * zoom, LAMP_SIZE * zoom, 0.25)
	var half := (_grid - 1) / 2.0
	for cell in _grid * _grid:
		var lamp := Node3D.new()
		lamp.position = Vector3((cell % _grid - half), (half - cell / _grid), 0.0) * LAMP_SPACING * zoom + Vector3(0, 0, 0.12)
		_lamps_root.add_child(lamp)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.roughness = 0.25
		mesh_instance.material_override = mat
		var ring := MeshInstance3D.new()
		ring.mesh = socket
		ring.rotation.x = PI / 2.0
		ring.material_override = brass
		lamp.add_child(ring)
		lamp.add_child(mesh_instance)
		var area := Area3D.new()
		area.input_ray_pickable = true
		var collision := CollisionShape3D.new()
		collision.shape = shape
		area.add_child(collision)
		lamp.add_child(area)
		area.input_event.connect(_on_lamp_input.bind(cell))
		area.mouse_entered.connect(_on_lamp_hover.bind(cell, true))
		area.mouse_exited.connect(_on_lamp_hover.bind(cell, false))
		_lamp_nodes.append(lamp)
		_lamp_mats.append(mat)
		_flash_until.append(0.0)
	_flash_colors.resize(_grid * _grid)


var _flash_colors: Array = []
## Am Controller: über jeder Lampe ein unsichtbarer Knopf, den das Steuerkreuz findet (ui/menu_pad.gd). Mit der Maus nicht da.
var _pads: Control


func _build_pads() -> void:
	_pads = Control.new()
	_pads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_pads)
	_pads.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for cell in _grid * _grid:
		var button := Button.new()
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS # wie der Mausklick: schon beim Drücken
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.pressed.connect(_click.bind(cell))
		button.focus_entered.connect(_on_pad_hover.bind(cell, true))
		button.focus_exited.connect(_on_pad_hover.bind(cell, false))
		_pads.add_child(button)
		MenuPad.reach(button)
		if cell == _grid * _grid / 2:
			MenuPad.first(button)


## Die Knöpfe liegen genau auf den Lampen (jedes Bild: Das Fenster darf sich ändern).
func _place_pads() -> void:
	var camera := get_viewport().get_camera_3d()
	PadPlay.offer(_pads, _can_click())
	if camera == null or not _can_click():
		return
	var half := LAMP_SIZE * float(GRID) / _grid / 2.0
	for cell in _pads.get_child_count():
		var at := _lamp_nodes[cell].global_position
		var a := camera.unproject_position(at + Vector3(-half, half, 0))
		var b := camera.unproject_position(at + Vector3(half, -half, 0))
		var button: Button = _pads.get_child(cell)
		button.position = a
		button.size = b - a


## Lampe für eine Weile in einer Farbe leuchten lassen.
func _flash(cell: int, color: Color, duration: float) -> void:
	_flash_colors[cell] = color
	_flash_until[cell] = Time.get_ticks_msec() / 1000.0 + duration


## Lampe beim Vorspielen der Reihenfolge: leuchten und klingen.
func _blink(cell: int, duration: float) -> void:
	_flash(cell, COLOR_BLINK, duration)
	_theater.blink()
	_play_tone(cell)


func _play_tone(cell: int) -> void:
	var step := (_grid - 1 - cell / _grid) * _grid + cell % _grid # 0 = unten links
	var semitones := SCALE[step % SCALE.size()] + 12 * (step / SCALE.size())
	# Aufnahme liegt bei 440 Hz, die tiefste Lampe eine Oktave darunter
	Sfx.play("lampe_ton", -11.7, 0.0, self, 0.5 * pow(2.0, semitones / 12.0))


func _update_lamp_colors() -> void:
	if _lamp_nodes.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var clickable := _can_click()
	_place_pads()
	_hovered = _pad_on if MenuPad.pad() >= 0 else _mouse_on # ein liegen gebliebener Mauszeiger zählt am Controller nicht
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if clickable and _hovered >= 0 else Input.CURSOR_ARROW)
	for cell in _lamp_nodes.size():
		var mat := _lamp_mats[cell]
		var lamp := _lamp_nodes[cell]
		var target_scale := 1.0
		if now < _flash_until[cell]:
			mat.albedo_color = _flash_colors[cell]
			mat.emission = _flash_colors[cell]
			mat.emission_energy_multiplier = 2.5
		elif clickable and cell == _hovered:
			# Hover: heller, etwas größer, nach vorn
			mat.albedo_color = COLOR_HOVER
			mat.emission = COLOR_HOVER
			mat.emission_energy_multiplier = 0.6
			target_scale = 1.08
		else:
			mat.albedo_color = COLOR_OFF
			mat.emission = COLOR_OFF
			mat.emission_energy_multiplier = 0.15 if clickable else 0.05
		lamp.scale = lamp.scale.lerp(Vector3.ONE * target_scale, 0.3)


## Kurzes "Eindrücken" beim Klick.
func _press_effect(cell: int) -> void:
	var lamp := _lamp_nodes[cell]
	lamp.scale = Vector3(0.88, 0.88, 0.6)


func _shake_wall() -> void:
	var wall: Node3D = $Wall
	var tween := create_tween()
	for i in 6:
		tween.tween_property(wall, "position:x", 0.08 if i % 2 == 0 else -0.08, 0.04)
	tween.tween_property(wall, "position:x", 0.0, 0.04)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-300, 12)
	top.custom_minimum_size = Vector2(600, 0)
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(top)
	_stage_label = _make_label(28, Color(1, 0.85, 0.4))
	PartyTheme.make_title(_stage_label, 30)
	top.add_child(_stage_label)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.max_value = 1.0
	_time_bar.custom_minimum_size = Vector2(600, 10)
	_time_bar.visible = false
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_time_bar)

	_hint_label = _make_label(26, Color.WHITE)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-400, -60)
	_hint_label.custom_minimum_size = Vector2(800, 0)
	_hud.add_child(_hint_label)

	_center_label = _make_label(52, Color(1, 0.85, 0.3))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -40)
	_center_label.custom_minimum_size = Vector2(900, 0)
	PartyTheme.make_title(_center_label, 52)
	_hud.add_child(_center_label)

	# Spielerliste rechts
	var panel := PanelContainer.new()
	var style := PartyTheme.box(Color(PartyTheme.NIGHT, 0.88), Color(PartyTheme.GOLD, 0.45), 2, 14, 12, 12)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-16 - 300, 70)
	panel.custom_minimum_size = Vector2(300, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := _make_label(20, Color(0.8, 0.85, 1.0))
	title.text = "Spieler"
	box.add_child(title)
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", 4)
	box.add_child(_list)


## Spielerliste neu aufbauen: Wer ist noch drin und wie weit ist er in dieser Stufe?
func _refresh_list() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	var order: Array[int] = players.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool:
		var a_in := _alive.has(a)
		var b_in := _alive.has(b)
		if a_in != b_in:
			return a_in
		if not a_in:
			return _out_stage.get(a, 0) > _out_stage.get(b, 0)
		return _progress.get(a, 0) > _progress.get(b, 0))
	for id in order:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(16, 16)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.color = NetworkManager.get_player_color(id) if NetworkManager.players.has(id) else Color.GRAY
		row.add_child(swatch)
		var name_label := _make_label(20, Color.WHITE)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_label.clip_text = true
		name_label.text = get_player_name(id) + (tr("  (du)") if id == local_id() else "")
		Loc.raw(name_label)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var state_label := _make_label(20, Color.WHITE)
		state_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var status: String = _status.get(id, "")
		if status == "left":
			state_label.text = "weg"
			row.modulate.a = 0.4
		elif not _alive.has(id):
			state_label.text = tr("raus (Stufe %d)") % _out_stage.get(id, 0)
			row.modulate.a = 0.45
		elif status == "done":
			state_label.text = "✔ geschafft"
			state_label.add_theme_color_override("font_color", COLOR_GOOD)
		elif status == "failed":
			state_label.text = "✖ vertan"
			state_label.add_theme_color_override("font_color", COLOR_BAD)
		elif _state == State.SHOW or _state == State.INPUT:
			state_label.text = "%d / %d" % [_progress.get(id, 0), _sequence.size()]
		else:
			state_label.text = "dabei"
		row.add_child(state_label)
		_list.add_child(row)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
