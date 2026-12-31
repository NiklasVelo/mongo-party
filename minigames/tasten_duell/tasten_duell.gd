extends Minigame
## Tasten-Duell: Wer in 20 Sekunden am häufigsten die Leertaste drückt, gewinnt.
## Kleinstes Minispiel, dient auch als Vorlage für neue.
## Jeder Spieler hat eine Säule, die mit jedem Tastendruck wächst.
##
## Mutation „Zufallstasten“: Statt der Leertaste gilt immer die angezeigte Taste (W, A, S, D
## oder Leertaste), für alle dieselbe Folge. Ein falscher Druck sperrt STUN_TIME lang, danach
## kommt die nächste Taste. Der Client zeigt die nächste Taste sofort (sonst würde ein hoher
## Ping bremsen), der Server führt für jeden Spieler Schritt und Sperre selbst.
##
## Mutation „Linksklick“: Die ganze Runde zählt nur die Aktion `primary` (Linksklick) statt der
## Leertaste. Netz, Zählung und Ratengrenze bleiben dieselben wie ohne Mutation.
##
## Autoklicker: Der Server deckelt die Rate (gleitendes Fenster) und erkennt einen unmenschlich
## gleichmäßigen Takt (`press_guard.gd`, dort stehen die Schwellen und ihre Begründung). Solche
## Drücke zählen nicht, der Betroffene sieht kurz einen Hinweis.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Scenery := preload("res://minigames/tasten_duell/duell_kulisse.gd")
const TowerShader := preload("res://minigames/tasten_duell/turm.gdshader")
const PressGuard := preload("res://minigames/tasten_duell/press_guard.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const DURATION := 20.0
## Mutation „Marathon“: so lange dauert die Runde stattdessen.
const MARATHON := "marathon"
const MARATHON_DURATION := 90.0
## So viel wächst die Säule pro Tastendruck (in Metern).
const HEIGHT_PER_PRESS := 0.12
## Kamera-Abstand zur verfolgten Figur (Höhe über ihr, Abstand nach hinten).
const CAMERA_OFFSET := Vector3(0, 3.5, 11)
const SYNC_INTERVAL := 0.2
## Schneller drückt kein Mensch (pro Sekunde, im Schnitt); alles darüber zählt nicht.
const MAX_PRESS_RATE := 25.0
## Mutation „Jede Taste“: Mit beiden Händen über die Tastatur geht mehr als mit einer Taste.
const ANY_KEY_GUARD_RATE := 25.0
## So lange steht der Hinweis „Zu schnell“ (Sekunden), und so oft schickt ihn der Server höchstens.
const HINT_TIME := 2.5
const HINT_INTERVAL_MS := 1500

const RANDOM_KEYS := "zufallstasten"
const ANY_KEY := "jede_taste"
const LEFT_CLICK := "linksklick"
const KEY_ACTIONS: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right", &"jump"]
## So lange ist man nach einem falschen Druck gesperrt (Sekunden).
const STUN_TIME := 1.5
## Dieselben am Controller (Namen: PadPlay.DUEL)
const PAD_KEYS: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A]
## So viel früher nimmt der Server die nächste Taste an, weil Pakete nicht gleichmäßig
## ankommen (Sekunden).
const STUN_TOLERANCE := 0.15
## Mit Zufallstasten drückt man seltener, dafür wächst die Säule schneller.
const RANDOM_KEYS_HEIGHT := 0.35

@onready var _columns_root: Node3D = $Columns
@onready var _hud_label: Label = %HudLabel
@onready var _camera: Camera3D = $Camera

## Nur Server: id -> Anzahl Tastendrücke
var _counts: Dictionary = {}
var _columns: Dictionary = {} # id -> MeshInstance3D
var _characters: Dictionary = {} # id -> Character
var _towers: Dictionary = {} # id -> ShaderMaterial
var _pulses: Dictionary = {} # id -> Aufleuchten 0..1
var _sparks: Dictionary = {} # id -> CPUParticles3D
var _heights: Dictionary = {} # id -> angezeigte Höhe
var _goals: Dictionary = {} # id -> Höhe nach dem letzten Stand
var _running := false
var _finale: Finale
var _duration := DURATION
var _time_left := DURATION
var _sync_timer := 0.0
var _my_count := 0
var _bot_timer := 0.0
## Nur Server: Schutz gegen Autoklicker
var _guard: PressGuard
## Nur Server: id -> wann zuletzt der Hinweis ging (ms)
var _hint_sent: Dictionary = {}
## Hinweis für den eigenen Spieler: so lange noch sichtbar, und welcher Text
var _hint_time := 0.0
var _hint_text := ""

# Mutation „Zufallstasten“
var _random_keys := false
# Mutation „Jede Taste“
var _any_key := false
# Mutation „Linksklick“
var _left_click := false
var _sequence: PackedInt32Array = [] # Index in KEY_ACTIONS, auf allen Rechnern gleich
## Nur Server: id -> Nummer der Taste, die dran ist
var _steps: Dictionary = {}
## Nur Server: id -> gesperrt bis (ms)
var _stunned_until: Dictionary = {}
var _my_step := 0
var _my_stun := 0.0
var _key_panel: PanelContainer
var _key_label: Label


func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self, false) # nur die Namen: gezählt wird hier jedes Ereignis, wie bei der Tastatur (_press_pad)
	if has_mutation(MARATHON):
		_duration = MARATHON_DURATION
		_time_left = _duration
	_random_keys = has_mutation(RANDOM_KEYS)
	_any_key = has_mutation(ANY_KEY)
	_left_click = has_mutation(LEFT_CLICK)
	_guard = PressGuard.new(ANY_KEY_GUARD_RATE if _any_key else PressGuard.MAX_RATE)
	if _random_keys:
		_build_sequence()
		_build_key_display()
	_finale = Finale.make(self)
	# Eine Säule pro Teilnehmer nebeneinander aufstellen.
	# Ab 9 Spielern enger, damit man auch vom Rand aus noch alle sieht.
	var spacing := 1.6 if p_players.size() <= 8 else 1.25
	var scenery := Scenery.new()
	add_child(scenery)
	scenery.build(_camera, p_players.size() * spacing, _duration * 3.0)
	PartyTheme.make_title(_hud_label, 30, Color.WHITE)
	for i in p_players.size():
		var id := p_players[i]
		var column := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		column.mesh = box
		var material := ShaderMaterial.new()
		material.shader = TowerShader
		material.set_shader_parameter(&"tint", NetworkManager.get_player_color(id))
		_towers[id] = material
		_pulses[id] = 0.0
		column.material_override = material
		column.position = Vector3((i - (p_players.size() - 1) / 2.0) * spacing, 0, 0)
		_columns_root.add_child(column)
		_columns[id] = column

		# Der Charakter des Spielers sitzt oben auf seiner Säule und schaut zur Kamera.
		var character: Character = CharacterScene.instantiate()
		_columns_root.add_child(character)
		character.setup_for_player(id)
		var team := get_team_of(id)
		if team >= 0:
			character.set_display_name("%s\n%s" % [get_player_name(id), tr("Team %d") % (team + 1)])
		character.rotation.y = PI
		character.position = column.position
		character.anim = "sit"
		_characters[id] = character
		if not NetworkManager.is_dedicated_server():
			_sparks[id] = _make_sparks(character, NetworkManager.get_player_color(id))
		_counts[id] = 0
		_steps[id] = 0
	_apply_counts(_counts)
	_update_hud()


func start() -> void:
	_running = true
	for character: Character in _characters.values():
		character.anim = "cheer"


func _process(delta: float) -> void:
	_animate_towers(delta)
	_follow_camera(delta)
	if not _running:
		return
	_time_left = maxf(0.0, _time_left - delta)
	_my_stun = maxf(0.0, _my_stun - delta)
	_hint_time = maxf(0.0, _hint_time - delta)
	Sfx.countdown(_time_left + delta, _time_left, self)
	_update_hud()

	# Testbots (--bot) drücken zufällig.
	if CmdLine.has_flag("bot") and is_participant():
		_bot_timer -= delta
		if _bot_timer <= 0.0:
			if not _random_keys:
				_bot_timer = BotLevel.reaction(randf_range(0.08, 0.3))
				_press()
			elif _my_stun <= 0.0:
				_bot_timer = BotLevel.reaction(randf_range(0.25, 0.6))
				# ab und zu daneben
				_press_key((_key_at(_my_step) + int(randf() < BotLevel.miss_percent(8.0) / 100.0)) % KEY_ACTIONS.size())

	if is_server():
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = SYNC_INTERVAL
			_apply_counts(_counts)
			rpc_clients(&"_rpc_counts", _counts)
		if _time_left <= 0.0:
			_end_game()


func _end_game() -> void:
	if not _running or not is_server():
		return
	_apply_counts(_counts)
	rpc_clients(&"_rpc_counts", _counts)
	for id: int in _counts:
		report_record([id], _counts[id])
	var ranking := make_ranking(_counts)
	var winners: Array = ranking[0] if not ranking.is_empty() else []
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)
	# finish_after hält die Wertung fest (Weggang, Zeitlimit), finale.gd zeigt so lange den Sieger
	finish_after(ranking)
	if GameManager.get_phase_time_left() > Finale.RESERVE + Finale.PHASE_CHECK: # sonst beendet play() sofort
		var best: int = _counts.get(winners[0], 0) if not winners.is_empty() else 0
		_finale.play(ranking, Loc.msg("%d-mal gedrückt", [best]) if not is_team_mode() else "", WINNER_TIME)


func _unhandled_input(event: InputEvent) -> void:
	if not _running or not is_participant() or event.is_echo():
		return
	if event is InputEventJoypadButton:
		if event.pressed and not GameManager.local_menu_open and not MenuPad.skips(event):
			_press_pad(event.button_index)
		return
	if _random_keys:
		for key in KEY_ACTIONS.size():
			if event.is_action_pressed(KEY_ACTIONS[key]) and not GameManager.local_menu_open:
				_press_key(key)
				return
	elif _any_key:
		if _counts_as_any_key(event) and not GameManager.local_menu_open:
			_press()
	elif _left_click:
		if event.is_action_pressed(&"primary") and not GameManager.local_menu_open:
			_press()
	elif event.is_action_pressed("jump"):
		_press()


## Controller: genau ein Knopf je Taste und jeder Druck einzeln. Über pad_play.gd liefe er durch die Abfrage je Bild, dabei gingen
## bei wenigen Bildern je Sekunde schnelle Drücke verloren. Der Schutz gegen Autoklicker (Turbo-Knöpfe) gilt genauso.
func _press_pad(button: JoyButton) -> void:
	if _random_keys:
		var key := PAD_KEYS.find(button)
		if key >= 0:
			_press_key(key)
	elif _any_key:
		if button not in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE]:
			_press()
	elif button == (JOY_BUTTON_X if _left_click else JOY_BUTTON_A):
		_press()


## „Jede Taste“: ein neuer Druck einer Tastaturtaste (Esc bleibt fürs Menü).
func _counts_as_any_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.keycode != KEY_ESCAPE \
			and (key.keycode != KEY_NONE or key.physical_keycode != KEY_NONE)


func _press() -> void:
	_my_count += 1
	# Mit jedem Druck etwas höher
	Sfx.play("druck", -12.0, 0.03, self, 0.8 + 0.9 * minf(_my_count / 150.0, 1.0))
	# Eigene Uhrzeit und Bilddauer mitschicken: Daran erkennt der Server einen Maschinentakt.
	rpc_server(&"_rpc_press", Time.get_ticks_usec(), get_process_delta_time() * 1000.0)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_press(client_us: int = -1, frame_ms: float = 0.0) -> void:
	var id := get_sender_id()
	if not _running or _random_keys or not _counts.has(id):
		return
	var verdict := _guard.check(id, Time.get_ticks_msec(), client_us, frame_ms)
	if verdict == PressGuard.Verdict.OK and not _within_rate(id):
		verdict = PressGuard.Verdict.TOO_FAST
	if verdict == PressGuard.Verdict.OK:
		_counts[id] += 1
	else:
		_send_hint(id, verdict)


## Sagt dem Spieler (höchstens alle HINT_INTERVAL_MS), dass Drücke nicht zählen, und
## berichtigt dabei seinen Zähler.
func _send_hint(id: int, verdict: int) -> void:
	var now := Time.get_ticks_msec()
	if _hint_sent.has(id) and now - int(_hint_sent[id]) < HINT_INTERVAL_MS:
		return
	_hint_sent[id] = now
	if id == local_id():
		_rpc_hint(verdict, _counts[id])
	elif NetworkManager.is_peer_connected(id):
		_rpc_hint.rpc_id(id, verdict, _counts[id])


@rpc("authority", "call_remote", "reliable")
func _rpc_hint(verdict: int, count: int) -> void:
	_my_count = count
	_hint_time = HINT_TIME
	_hint_text = tr("Zu gleichmäßig – Autoklicker? Diese Drücke zählen nicht.") \
			if verdict == PressGuard.Verdict.TOO_REGULAR \
			else tr("Zu schnell – Autoklicker? Diese Drücke zählen nicht.")
	_update_hud()


func _within_rate(id: int) -> bool:
	return _counts[id] < (_duration - _time_left) * MAX_PRESS_RATE + 10.0


# --- Mutation „Zufallstasten“ -------------------------------------------------------

## Aus der Saat der Runde, damit alle dieselbe Folge haben. Nie zweimal dieselbe Taste
## hintereinander, sonst sähe man nicht, dass eine neue dran ist.
func _build_sequence() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.round_seed
	var last := -1
	for i in int(_duration * MAX_PRESS_RATE) + 10:
		var key := rng.randi_range(0, KEY_ACTIONS.size() - 1)
		if key == last:
			key = (key + rng.randi_range(1, KEY_ACTIONS.size() - 1)) % KEY_ACTIONS.size()
		_sequence.append(key)
		last = key


func _key_at(step: int) -> int:
	return _sequence[step % _sequence.size()]


## Eigener Tastendruck (Index in KEY_ACTIONS).
func _press_key(key: int) -> void:
	if _my_stun > 0.0 or _time_left <= 0.0:
		return
	var step := _my_step
	_my_step += 1
	if key == _key_at(step):
		_my_count += 1
		Sfx.play("druck", -10.0, 0.03, self, 0.8 + 0.9 * minf(_my_count / 50.0, 1.0))
	else:
		_my_stun = STUN_TIME
		Sfx.play("falsch", -8.0, 0.0, self)
	rpc_server(&"_rpc_press_key", step, key)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_press_key(step: int, key: int) -> void:
	var id := get_sender_id()
	if not _random_keys or not _running or not _steps.has(id) or step < _steps[id]:
		return
	var now := Time.get_ticks_msec()
	var locked: bool = now < int(_stunned_until.get(id, 0)) - int(STUN_TOLERANCE * 1000.0)
	if step > _steps[id] or locked or not _within_rate(id):
		# Der Client ist weiter als der Server erlaubt: auf dessen Stand zurücksetzen
		var stun := maxf(0.0, (int(_stunned_until.get(id, 0)) - now) / 1000.0)
		if id == local_id():
			_rpc_correct(_steps[id], _counts[id], stun)
		elif NetworkManager.is_peer_connected(id):
			_rpc_correct.rpc_id(id, _steps[id], _counts[id], stun)
		return
	_steps[id] += 1
	if key == _key_at(step):
		_counts[id] += 1
	else:
		_stunned_until[id] = now + int(STUN_TIME * 1000.0)
		_rpc_stunned(id)
		rpc_clients(&"_rpc_stunned", id)


@rpc("authority", "call_remote", "reliable")
func _rpc_correct(step: int, count: int, stun: float) -> void:
	_my_step = step
	_my_count = count
	_my_stun = stun


## Jemand hat sich verdrückt: Seine Figur sitzt, solange sie gesperrt ist.
@rpc("authority", "call_remote", "reliable")
func _rpc_stunned(id: int) -> void:
	if not _running or not _characters.has(id):
		return
	var character: Character = _characters[id]
	character.anim = "sit"
	create_tween().tween_callback(func() -> void:
		if _running:
			character.anim = "cheer").set_delay(STUN_TIME)


## Große Taste unten in der Mitte.
func _build_key_display() -> void:
	_key_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(16)
	style.set_border_width_all(5)
	style.border_width_bottom = 12
	style.content_margin_left = 36
	style.content_margin_right = 36
	_key_panel.add_theme_stylebox_override("panel", style)
	_key_panel.visible = false
	_key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_label.add_sibling(_key_panel)
	_key_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_key_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_key_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_key_panel.offset_top = -50
	_key_panel.offset_bottom = -50
	_key_label = Label.new()
	_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_label.custom_minimum_size.x = 90
	_key_label.add_theme_font_size_override("font_size", 84)
	_key_panel.add_child(_key_label)


## Beschriftung der Taste für KEY_ACTIONS[key], so wie der Spieler sie belegt hat.
func _key_name(key: int) -> String:
	var text := Keybinds.first_label(KEY_ACTIONS[key])
	return tr("LEER") if text == tr("Leertaste") else text.to_upper()


func _update_key_display() -> void:
	_key_panel.visible = _running and is_participant()
	var stunned := _my_stun > 0.0
	_key_label.text = tr("GESPERRT %.1f s") % _my_stun if stunned else _key_name(_key_at(_my_step))
	_key_label.modulate = Color.WHITE if stunned else Color(0.1, 0.1, 0.14)
	var style: StyleBoxFlat = _key_panel.get_theme_stylebox("panel")
	style.bg_color = Color(0.65, 0.12, 0.12) if stunned else Color(0.96, 0.95, 0.9)
	style.border_color = style.bg_color.darkened(0.35)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


## Gewinner jubeln, alle anderen setzen sich wieder hin.
func _on_game_over(winners: Array) -> void:
	_running = false
	if _random_keys:
		_update_key_display()
	Sfx.play("gong", -10.0, 0.0, self)
	for id: int in _characters:
		_characters[id].anim = "cheer" if winners.has(id) else "sit"


@rpc("authority", "call_remote", "reliable")
func _rpc_counts(counts: Dictionary) -> void:
	_apply_counts(counts)


func _apply_counts(counts: Dictionary) -> void:
	for id: int in counts:
		if _columns.has(id):
			var height: float = 0.2 + counts[id] * (RANDOM_KEYS_HEIGHT if _random_keys else HEIGHT_PER_PRESS)
			if _goals.has(id) and height > _goals[id] + 0.001:
				_pulses[id] = 1.0
				if _sparks.has(id):
					_sparks[id].restart()
			_goals[id] = height
			if not _heights.has(id) or NetworkManager.is_dedicated_server():
				_set_height(id, height)


## Die Türme wachsen weich zum letzten Stand (er kommt nur alle SYNC_INTERVAL) und leuchten beim Drücken auf.
func _animate_towers(delta: float) -> void:
	for id: int in _goals:
		_set_height(id, lerpf(_heights[id], _goals[id], 1.0 - exp(-14.0 * delta)))
		_pulses[id] = maxf(0.0, _pulses[id] - delta * 3.0)
		_towers[id].set_shader_parameter(&"pulse", _pulses[id])


func _set_height(id: int, height: float) -> void:
	_heights[id] = height
	var column: MeshInstance3D = _columns[id]
	column.scale.y = height
	column.position.y = height / 2.0
	_characters[id].position.y = height
	_towers[id].set_shader_parameter(&"top", height)


func _make_sparks(parent: Node3D, color: Color) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 0.9
	sparks.amount = 10
	sparks.lifetime = 0.5
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.5, 0.02, 0.5)
	sparks.direction = Vector3.UP
	sparks.spread = 65.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 3.5
	sparks.gravity = Vector3(0, -7, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.08
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color.lightened(0.35) * 1.6
	mesh.material = material
	sparks.mesh = mesh
	parent.add_child(sparks)
	return sparks


func on_player_left(id: int) -> void:
	# Säule bleibt stehen, Punkte zählen nicht mehr (Spieler wird nicht gewertet).
	_counts.erase(id)
	_steps.erase(id)
	if _guard != null:
		_guard.forget(id)


## Die Kamera bleibt immer auf Höhe der eigenen Figur (Zuschauer: der höchsten).
func _follow_camera(delta: float) -> void:
	var target: Character = _characters.get(local_id())
	if target == null:
		for character: Character in _characters.values():
			if target == null or character.position.y > target.position.y:
				target = character
	if target == null:
		return
	var goal := _columns_root.position + target.position + CAMERA_OFFSET
	goal.x *= 0.6 # wer außen steht, sieht trotzdem die ganze Reihe
	_camera.position = _camera.position.lerp(goal, 1.0 - exp(-6.0 * delta))


func _update_hud() -> void:
	if _random_keys:
		_update_key_display()
	if not is_participant():
		_hud_label.text = tr("Du schaust zu – %.1f s") % _time_left
	elif not _running and _time_left > 0.0:
		_hud_label.text = PadPlay.text("Gleich geht's los: drück immer die Taste, die unten erscheint!") if _random_keys \
				else PadPlay.text("Gleich geht's los: hau dann auf jede Taste, so schnell du kannst!") if _any_key \
				else tr("Gleich geht's los: %s statt %s, so oft du kannst!") % [Keybinds.label(&"primary").to_upper(),
						Keybinds.label(&"jump").to_upper()] if _left_click \
				else tr("Gleich geht's los: drück dann %s so oft du kannst!") % Keybinds.label(&"jump").to_upper() # loc
	elif _random_keys:
		_hud_label.text = tr("%d richtig   –   noch %.1f s") % [_my_count, _time_left]
	elif _any_key:
		_hud_label.text = tr(PadPlay.text("JEDE TASTE! %d×   –   noch %.1f s")) % [_my_count, _time_left] # loc
	elif _left_click:
		_hud_label.text = tr("%s! (nicht %s) %d×   –   noch %.1f s") % [Keybinds.label(&"primary").to_upper(),
				Keybinds.label(&"jump"), _my_count, _time_left]
	else:
		_hud_label.text = tr("%s drücken! %d×   –   noch %.1f s") % [Keybinds.label(&"jump").to_upper(), _my_count, _time_left]
	if _hint_time > 0.0 and _running and is_participant():
		_hud_label.text += "\n" + _hint_text
