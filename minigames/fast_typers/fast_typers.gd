extends Minigame
## Fast Typers: Alle tippen denselben zufälligen Text ab, ihre Figuren laufen dabei um die Wette.
## Wer zuerst fertig ist, gewinnt. 30 Sekunden später ist Schluss; wer dann nicht fertig ist, wird
## nach Fortschritt gewertet. Wird niemand fertig, endet das Spiel nach MAX_TIME.
##
## Spieler: Jede Taste wirkt sofort (typist.gd) und geht an den Server. Es gibt kein Textfeld,
## in das man etwas einfügen könnte.
## Server: tippt jede Taste selbst nach, misst die Zeit und lehnt unmöglich Schnelles ab (referee.gd).
##
## Texte in der Serversprache (texts.gd): assets/woerter/fast_typers.txt, locale/<Kennung>/content/fast_typers.json

const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Texts := preload("res://minigames/fast_typers/texts.gd")
const Typist := preload("res://minigames/fast_typers/typist.gd")
const Scenery := preload("res://minigames/fast_typers/schreibtisch.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Referee := preload("res://minigames/fast_typers/referee.gd")

## Höchstzeit, solange niemand fertig ist.
const MAX_TIME := 150.0
## So lange geht es weiter, nachdem der Erste fertig ist.
const END_TIME := 30.0
const OUTRO_TIME := 4.0
const SYNC_INTERVAL := 0.2

## Rennbahn (Meter): gelaufen wird nach +X, die eigene Bahn liegt vorn.
const START_X := -8.0
const FINISH_X := 5.0
## Breite der ganzen Bahn: acht Bahnen zu 1,3 m, ab 9 Spielern mehr und schmalere.
const TRACK_DEPTH := 10.4
const MIN_LANES := 8
const FRONT_Z := 4.6
const CAMERA_FOV := 45.0
const KEY_ROWS: Array[String] = ["QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNM,.-ß"] # noloc
## In jeder anderen Sprache als Deutsch
const KEY_ROWS_ELSEWHERE: Array[String] = ["QWERTYUIOP-", "ASDFGHJKL;'", "ZXCVBNM,.?!"] # noloc
## Oberkante des Rasens (siehe _build_track)
const GRASS_Y := -0.1
## Riesentastatur: Mitte, Neigung (Grad) und Maßstab. Steiler oder größer verschwindet sie weiter
## hinter der Zeitanzeige.
const KEYBOARD_Z := -7.65
const KEYBOARD_TILT := 20.0
const KEYBOARD_SCALE := 0.85

const COLOR_TYPED := "6fdc7f"
const COLOR_WRONG := "c62828"
const COLOR_CURSOR := "ffd54a"
const COLOR_REST := "f2f2f2"

enum State { WAITING, RUNNING, OUTRO }

@onready var _hud: Control = %Hud

var _state := State.WAITING
var _text := ""
var _language := Languages.ORIGINAL # Sprache der Texte und der Tastatur, für alle dieselbe
var _time_left := MAX_TIME
## Ist schon jemand fertig? Dann läuft der 30-Sekunden-Countdown.
var _ending := false

# Eigenes Spiel
var _typist: Typist
var _epoch := 0
var _pending := ""
var _lock_left := 0.0 # Zwangspause nach unmöglich schnellem Tippen
var _note := "" # Meldung unter dem Text
var _bot_timer := 0.0
var _bot_speed := 5.0

# Stand wie vom Server gemeldet
var _progress: Dictionary = {} # id -> 0..1
var _finished_at: Dictionary = {} # id -> Sekunden
var _left: Array[int] = []

# Nur Server
## Mutation „Schwäbisch“: Texte aus Texts.SWABIAN_PATH.
const SWABIAN := "schwaebisch"
static var _used_texts: PackedStringArray = [] # damit sich Texte nicht so schnell wiederholen
var _referees: Dictionary = {} # id -> Referee
var _start_msec := 0
var _sync_timer := 0.0
var _outro_left := 0.0
var _warned: Dictionary = {}

# Anzeige
var _lanes := MIN_LANES
var _characters: Dictionary = {}
var _rows: Dictionary = {} # id -> { "row", "bar", "value" }
var _keycaps: Dictionary = {} # Zeichen -> MeshInstance3D
var _list: VBoxContainer
var _scenery: Scenery
var _key_glow: MeshInstance3D # leuchtet unter der zuletzt gedrückten Taste
var _key_light := 0.0
var _fx: Fx
var _status_label: Label
var _text_label: RichTextLabel
var _typed_label: RichTextLabel
var _note_label: Label


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_lanes = maxi(MIN_LANES, p_players.size())
	# Schwäbisch und Sprachen ohne eigene Texte: deutsch
	if not has_mutation(SWABIAN) and not Texts.load_language(GameManager.server_language).is_empty():
		_language = GameManager.server_language
	for id in p_players:
		_progress[id] = 0.0
	if is_server():
		_pick_text()
		for id in p_players:
			_referees[id] = Referee.new(_text)
	if NetworkManager.is_dedicated_server():
		return
	_build_track()
	_build_keyboard()
	_build_characters()
	_build_hud()
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)


func start() -> void:
	if is_server():
		_start_msec = Time.get_ticks_msec()
		_on_begin(_text)
		rpc_clients(&"_rpc_begin", _text)


func _process(delta: float) -> void:
	if not NetworkManager.is_dedicated_server():
		_update_view(delta)
	if _state == State.RUNNING:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		Sfx.countdown(before, _time_left, self)
		if _typist:
			if _lock_left > 0.0:
				_lock_left -= delta
				if _lock_left <= 0.0:
					_note = ""
					_refresh_text()
			if CmdLine.has_flag("bot"):
				_play_bot(delta)
			_send_keys()
	if is_server():
		_server_tick(delta)


func on_player_left(id: int) -> void:
	_referees.erase(id)
	_mark_left(id)
	rpc_clients(&"_rpc_left", id)


func force_finish() -> void:
	finish(_server_ranking())


## Jede Sprache hat eigene Texte, also auch einen eigenen Rekord. Der deutsche steht wie seit jeher unter dem
## Minispiel allein, damit er erhalten bleibt.
func record_variant() -> String:
	return "" if _language == Languages.ORIGINAL else _language


func record_label() -> Dictionary:
	return Loc.list([Languages.get_language_name(_language)]) # der Name der Sprache wird nicht übersetzt


# --- Tippen ------------------------------------------------------------------------

## _input statt _unhandled_input: Beim Tippen soll keine Taste bei einem Knopf oder dem
## Emote-Rad landen.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or _typist == null or _state != State.RUNNING \
			or GameManager.local_menu_open or _typist.is_done():
		return
	if key.keycode == KEY_BACKSPACE:
		# Mit Strg alles Falsche auf einmal weg
		for i in (_typist.wrong.length() if key.ctrl_pressed else 1):
			_press(Typist.BACKSPACE)
	else:
		var character := _get_character(key)
		if character == "":
			return
		if not key.echo: # Festhalten soll nicht gleich zehn Fehler machen
			_press(character)
	get_viewport().set_input_as_handled()


## Das getippte Zeichen oder "" (Esc, F11, Strg+V ...).
static func _get_character(key: InputEventKey) -> String:
	# Strg+Alt zusammen ist unter Windows die Taste AltGr
	if key.unicode < 32 or key.unicode == 127 or key.meta_pressed or key.ctrl_pressed != key.alt_pressed:
		return ""
	if key.unicode == 0xA0: # geschütztes Leerzeichen (Linux: AltGr + Leertaste)
		return " "
	return String.chr(key.unicode)


func _press(character: String) -> void:
	if _lock_left > 0.0:
		return
	var correct := _typist.correct
	if not _typist.press(character):
		return
	_pending += character
	_note = ""
	if _typist.correct > correct:
		Sfx.play("lampe_klick", -20.0, 0.06, self)
		_push_keycap(_text[correct]) # nicht character: „’“ drückt die Taste „'“
		if _typist.is_done():
			Sfx.play("ziel", -10.0, 0.0, self)
	elif character != Typist.BACKSPACE:
		Sfx.play("daneben", -18.0, 0.0, self)
	_refresh_text()


func _send_keys() -> void:
	while _pending != "":
		rpc_server(&"_rpc_keys", _pending.left(Referee.MAX_KEYS), _epoch)
		_pending = _pending.substr(Referee.MAX_KEYS)


## Nur Testbots (--bot): tippen verschieden schnell, vertun sich manchmal und bessern es aus.
func _play_bot(delta: float) -> void:
	_bot_timer -= delta
	if _bot_timer > 0.0 or _typist.is_done():
		return
	_bot_timer = randf_range(0.5, 1.5) / _bot_speed
	if _typist.wrong != "" and (_typist.wrong.length() >= 2 or randf() < 0.6):
		_press(Typist.BACKSPACE)
	elif randf() < BotLevel.miss_percent(4.0) / 100.0:
		_press("xqy"[randi() % 3]) # noloc
	else:
		_press(_text[mini(_typist.correct + _typist.wrong.length(), _text.length() - 1)])


# --- Server ---------------------------------------------------------------------------

func _pick_text() -> void:
	var all := Array(Texts.load_language(_language) if _language != Languages.ORIGINAL \
			else Texts.load_all(Texts.SWABIAN_PATH if has_mutation(SWABIAN) else Texts.PATH))
	var fresh := all.filter(func(t: String) -> bool: return not _used_texts.has(t))
	if fresh.is_empty():
		_used_texts.clear()
		fresh = all
	_text = fresh.pick_random()
	_used_texts.append(_text)
	NetworkManager.log_info("Fast Typers: „%s“" % _text)


func _server_time() -> float:
	return (Time.get_ticks_msec() - _start_msec) / 1000.0


@rpc("any_peer", "call_remote", "reliable")
func _rpc_keys(keys: String, epoch: int) -> void:
	if not is_server() or _state != State.RUNNING:
		return
	var id := get_sender_id()
	var referee: Referee = _referees.get(id)
	if referee == null:
		return
	match referee.apply(keys, epoch, _server_time()):
		Referee.Result.REJECTED:
			if not _warned.has(id): # nur einmal, sonst läuft das Log voll
				_warned[id] = true
				NetworkManager.log_info("Fast Typers: %s tippt unmöglich schnell, abgelehnt" % get_player_name(id))
			if id == local_id():
				_on_reset(referee.epoch, referee.typist.correct)
			elif NetworkManager.is_peer_connected(id):
				_rpc_reset.rpc_id(id, referee.epoch, referee.typist.correct)
		Referee.Result.OK:
			if referee.typist.is_done():
				_server_player_done(id, referee)


func _server_player_done(id: int, referee: Referee) -> void:
	NetworkManager.log_info("Fast Typers: %s ist nach %.1f s fertig" % [get_player_name(id), referee.finish_time])
	# Anschläge pro Minute statt Sekunden: Die Texte sind nicht alle gleich lang
	report_record([id], _text.length() / maxf(0.1, referee.finish_time) * 60.0)
	if not _ending:
		_ending = true
		_time_left = END_TIME
	_sync_timer = 0.0 # gleich allen melden


func _server_tick(delta: float) -> void:
	if _state == State.OUTRO:
		_outro_left -= delta
		if _outro_left <= 0.0:
			finish(_server_ranking())
		return
	if _state != State.RUNNING:
		return
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = SYNC_INTERVAL
		_broadcast_state()
	var all_done := _referees.values().all(func(r: Referee) -> bool: return r.typist.is_done())
	if _time_left <= 0.0 or all_done:
		_server_game_over()


func _broadcast_state() -> void:
	var progress := {}
	var finished_at := {}
	for id: int in _referees:
		var referee: Referee = _referees[id]
		progress[id] = referee.typist.get_progress()
		if referee.finish_time >= 0.0:
			finished_at[id] = referee.finish_time
	_on_state(progress, finished_at, _time_left, _ending)
	rpc_clients(&"_rpc_state", progress, finished_at, _time_left, _ending)


func _server_game_over() -> void:
	_broadcast_state()
	var winners := []
	var ranking := _server_ranking()
	if not ranking.is_empty():
		# Wer gar nichts getippt hat, hat auch nicht gewonnen
		winners = ranking[0].filter(func(id: int) -> bool:
			return _referees.has(id) and _referees[id].typist.correct > 0)
	_outro_left = OUTRO_TIME
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)


## Erst alle, die fertig sind (nach Zeit), dann die anderen nach Fortschritt. Wer die Verbindung
## verloren hat, steht ganz hinten; das Framework wertet ihn ohnehin nicht.
func _server_ranking() -> Array:
	var by_player := {}
	for id in players:
		var referee: Referee = _referees.get(id)
		if referee == null:
			by_player[id] = -1.0
		elif referee.finish_time >= 0.0:
			# Klein halten: make_ranking wertet fast gleiche große Zahlen als Gleichstand
			by_player[id] = 1.0 + MAX_TIME + END_TIME + 10.0 - referee.finish_time
		else:
			by_player[id] = referee.typist.get_progress()
	return make_ranking(by_player)


# --- Server -> Clients -------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_begin(text: String) -> void:
	_on_begin(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(progress: Dictionary, finished_at: Dictionary, time_left: float, ending: bool) -> void:
	_on_state(progress, finished_at, time_left, ending)


@rpc("authority", "call_remote", "reliable")
func _rpc_reset(epoch: int, correct: int) -> void:
	_on_reset(epoch, correct)


@rpc("authority", "call_remote", "reliable")
func _rpc_left(id: int) -> void:
	_mark_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


func _on_begin(text: String) -> void:
	_state = State.RUNNING
	_text = text
	_time_left = MAX_TIME
	if NetworkManager.is_dedicated_server():
		return
	if is_participant():
		_typist = Typist.new(text)
		_bot_speed = BotLevel.speed(randf_range(4.0, 8.0))
		get_viewport().gui_release_focus()
	_refresh_text()


func _on_state(progress: Dictionary, finished_at: Dictionary, time_left: float, ending: bool) -> void:
	if not is_server() and absf(time_left - _time_left) > 0.3:
		_time_left = time_left
	if ending and not _ending:
		Sfx.play("gong", -12.0, 0.0, self)
	_ending = ending
	for id: int in progress:
		_progress[id] = progress[id]
	for id: int in finished_at:
		if not _finished_at.has(id):
			_finished_at[id] = finished_at[id]
			if _characters.has(id):
				Sfx.play("checkpoint", -14.0, 0.0, self)
				_fx.confetti((_characters[id] as Node3D).global_position + Vector3(0, 2.0, 0))
	_refresh_list()


## Der Server hat Tasten abgelehnt: weiter ab seinem Stand.
func _on_reset(epoch: int, correct: int) -> void:
	_epoch = epoch
	_pending = ""
	if _typist == null:
		return
	_typist.correct = correct
	_typist.wrong = ""
	_lock_left = Referee.LOCK_TIME
	_note = tr("So schnell tippt kein Mensch! Kurze Zwangspause.")
	_refresh_text()


func _mark_left(id: int) -> void:
	if not _left.has(id):
		_left.append(id)
	if _characters.has(id):
		_characters[id].visible = false
	_refresh_list()


func _on_game_over(winners: Array) -> void:
	_state = State.OUTRO
	if NetworkManager.is_dedicated_server():
		return
	if not _ending:
		Sfx.play("gong", -12.0, 0.0, self)
	for id: int in _characters:
		_characters[id].rotation.y = PI # zur Kamera
		_characters[id].anim = "cheer" if winners.has(id) else "sit"
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	if winners.is_empty():
		_status_label.text = "Niemand hat getippt!"
	elif players.size() == 1:
		_status_label.text = "Geschafft!" if _finished_at.has(players[0]) else "Zeit vorbei!"
	else:
		_status_label.text = tr("%s gewinnt!") % names[0] if names.size() == 1 else tr("Gleichstand: %s") % ", ".join(names)
	if winners.size() == 1 and _finished_at.has(winners[0]):
		var seconds: float = maxf(0.1, _finished_at[winners[0]])
		_status_label.text += tr("  %s, %d Anschläge pro Minute") % [_seconds(seconds), roundi(_text.length() / seconds * 60.0)]
	_refresh_text()


# --- Anzeige -----------------------------------------------------------------------------

func _update_view(delta: float) -> void:
	for id: int in _characters:
		var character: Character = _characters[id]
		# Die eigene Figur reagiert sofort, die anderen folgen den Meldungen des Servers
		var progress: float = _progress.get(id, 0.0)
		if id == local_id() and _typist:
			progress = _typist.get_progress()
		var goal := lerpf(START_X, FINISH_X, progress)
		var gap := goal - character.position.x
		character.position.x = lerpf(character.position.x, goal, 1.0 - exp(-4.0 * delta))
		if _state != State.OUTRO:
			character.move_speed = clampf(gap, 0.0, 1.0)
			character.anim = "cheer" if _finished_at.has(id) else ("run" if gap > 0.06 else "idle")
	for cap: MeshInstance3D in _keycaps.values():
		cap.position.y = lerpf(cap.position.y, cap.get_meta("y"), 1.0 - exp(-12.0 * delta))
	_key_light = maxf(0.0, _key_light - delta * 4.0)
	_key_glow.visible = _key_light > 0.0
	_key_glow.scale = Vector3(1.0, 1.0, 1.0) * (0.85 + 0.15 * _key_light)
	if _state == State.RUNNING:
		_update_status()


func _update_status() -> void:
	var text := tr("Wer ist am schnellsten?  –  noch %d s") % ceili(_time_left)
	if _ending:
		text = tr("Noch %d Sekunden!") % ceili(_time_left)
		var first := _get_first()
		if first != -1:
			text = tr("Du bist fertig!  %s") % text if first == local_id() else tr("%s ist fertig!  %s") % [get_player_name(first), text]
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if _ending else Color(1, 0.85, 0.4))


func _get_first() -> int:
	var first := -1
	for id: int in _finished_at:
		if first == -1 or _finished_at[id] < _finished_at[first]:
			first = id
	return first


func _refresh_text() -> void:
	if _text_label == null:
		return
	var correct := _typist.correct if _typist else 0
	var wrong := _typist.wrong if _typist else ""
	_text_label.text = format_text(_text, correct, wrong.length(),
			_typist != null and _state == State.RUNNING)
	_typed_label.text = ""
	_note_label.text = _note
	if _typist == null:
		_note_label.text = "Du schaust zu."
	elif _typist.is_done():
		_note_label.text = "Fertig! Jetzt heißt es warten." if _state == State.RUNNING else "Fertig!"
	elif _state == State.RUNNING:
		# Das Wort, an dem man gerade tippt, so wie man es getippt hat (Leerzeichen als _)
		var word_start := _text.rfind(" ", correct - 1) + 1 if correct > 0 else 0
		_typed_label.text = "[color=#%s]%s[/color][color=#ff8a80]%s[/color]" % [COLOR_TYPED,
				_text.substr(word_start, correct - word_start), wrong.replace(" ", "_").replace("[", "[lb]")]
		if wrong != "":
			_note_label.text = "Vertippt! Das Rote mit der Rücktaste löschen."
	_note_label.add_theme_color_override("font_color",
			Color(1.0, 0.54, 0.5) if wrong != "" or _note != "" else Color(0.8, 0.85, 0.95))


## Der Text mit Farben: Richtiges grün, Falsches rot hinterlegt, das nächste Zeichen gelb.
## Die erlaubten Zeichen enthalten keine Klammern, der Text ist also gefahrlos BBCode.
static func format_text(text: String, correct: int, wrong: int, cursor: bool) -> String:
	var wrong_end := mini(correct + wrong, text.length())
	var result := "[color=#%s]%s[/color]" % [COLOR_TYPED, text.left(correct)]
	if wrong_end > correct:
		result += "[bgcolor=#%s][color=#ffffff]%s[/color][/bgcolor]" % [COLOR_WRONG, text.substr(correct, wrong_end - correct)]
	var rest := wrong_end
	if cursor and wrong_end < text.length():
		result += "[bgcolor=#%s][color=#222222]%s[/color][/bgcolor]" % [COLOR_CURSOR, text[wrong_end]]
		rest += 1
	return result + "[color=#%s]%s[/color]" % [COLOR_REST, text.substr(rest)]


func _refresh_list() -> void:
	if _list == null:
		return
	var order: Array[int] = players.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return _rank_value(a) > _rank_value(b))
	for i in order.size():
		var id := order[i]
		var row: Dictionary = _rows[id]
		_list.move_child(row["row"], i)
		row["bar"].value = _progress[id]
		row["row"].modulate.a = 0.4 if _left.has(id) else 1.0
		if _left.has(id):
			row["value"].text = "weg"
		elif _finished_at.has(id):
			row["value"].text = _seconds(_finished_at[id])
		else:
			row["value"].text = "%d %%" % floori(_progress[id] * 100.0)


func _rank_value(id: int) -> float:
	if _left.has(id):
		return -1.0
	return 10000.0 - _finished_at[id] if _finished_at.has(id) else float(_progress[id])


static func _seconds(seconds: float) -> String:
	return Loc.decimal("%.1f s" % seconds)


func _push_keycap(character: String) -> void:
	var cap: MeshInstance3D = _keycaps.get(character.to_upper() if character != "ß" else "ß")
	if cap:
		cap.position.y = cap.get_meta("y") - 0.35
		_key_glow.position = Vector3(cap.position.x, 0.05, cap.position.z)
		_key_light = 1.0
		_scenery.key_hit(character, cap.global_position, _typist == null or _typist.wrong == "")


# --- Aufbau ---------------------------------------------------------------------------------

func _lane_width() -> float:
	return TRACK_DEPTH / _lanes


## Vorderkante der Bahn (sie bleibt, wo sie ist, egal wie viele Bahnen es sind).
func _front_edge() -> float:
	return FRONT_Z + TRACK_DEPTH / MIN_LANES / 2.0


func _lane_z(lane: int) -> float:
	return _front_edge() - (lane + 0.5) * _lane_width()


## Auf schmaleren Bildschirmen als 16:9 bleibt die ganze Breite der Bahn im Bild.
func _fit_camera() -> void:
	var camera: Camera3D = $Camera
	var view := get_viewport().get_visible_rect().size
	var narrow := view.x / view.y < 16.0 / 9.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH if narrow else Camera3D.KEEP_HEIGHT
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(CAMERA_FOV / 2.0)) * 16.0 / 9.0)) if narrow else CAMERA_FOV


func _build_track() -> void:
	_fx = Fx.of(self)
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(START_X - 2.5, FINISH_X + 2.5, _front_edge(), TRACK_DEPTH, _lanes, START_X, FINISH_X)


## Hinter der Bahn steht eine riesige Tastatur; die eigenen Treffer drücken dort die Tasten.
func _build_keyboard() -> void:
	var board := Node3D.new()
	var size := Vector3(18.5, 0.4, 5.4)
	var tilt := deg_to_rad(KEYBOARD_TILT)
	var trim := size + Vector3(0.3, 0, 0.3) # goldene Leiste unten, steht ringsum über
	# Gekippt wird um die Mitte: so weit anheben, dass die vordere Unterkante der Leiste auf dem Tisch aufliegt
	var lift := (size.y * cos(tilt) + trim.z / 2.0 * sin(tilt)) * KEYBOARD_SCALE
	board.position = Vector3(-1.5, GRASS_Y + lift, KEYBOARD_Z)
	board.rotation.x = tilt
	board.scale = Vector3.ONE * KEYBOARD_SCALE
	add_child(board)
	_add_box(size, Vector3(0, -size.y / 2.0, 0), _flat(Color(0.16, 0.14, 0.24)), board)
	_add_box(Vector3(trim.x, 0.16, trim.z), Vector3(0, -size.y + 0.08, 0), _flat(PartyTheme.GOLD.darkened(0.1)), board)
	# Tastenkappen: unten breiter als oben, wie bei einer echten Tastatur
	var shapes: Array[Mesh] = []
	for tone: Color in [Color(0.95, 0.93, 0.9), Color(0.72, 0.66, 0.86)]:
		var poly := LowPoly.new(1)
		poly.cone(0.98, 0.8, 0.7, Vector3(0, -0.35, 0), tone, 4, Vector3(0, PI / 4.0, 0))
		var node := poly.commit(board)
		shapes.append(node.mesh)
		node.queue_free()
	_key_glow = MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(1.52, 0.12, 1.52)
	_key_glow.mesh = plate
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.albedo_color = Color(2.0, 1.5, 0.45)
	_key_glow.material_override = shine
	_key_glow.visible = false
	board.add_child(_key_glow)
	var rows := KEY_ROWS if _language == Languages.ORIGINAL else KEY_ROWS_ELSEWHERE
	for row in rows.size():
		for column in rows[row].length():
			var cap := MeshInstance3D.new()
			cap.mesh = shapes[1 if (row + column) % 5 == 0 else 0]
			cap.position = Vector3((column - 5.0) * 1.55 + (row - 1) * 0.4, 0.35, (row - 1) * 1.6)
			cap.set_meta("y", cap.position.y)
			board.add_child(cap)
			var label := Label3D.new()
			label.text = rows[row][column]
			label.font = PartyTheme.TitleFont
			label.font_size = 96
			label.pixel_size = 0.008
			label.modulate = Color(0.12, 0.12, 0.16)
			label.outline_size = 0
			label.rotation.x = -PI / 2.0
			label.position.y = 0.36
			cap.add_child(label)
			_keycaps[rows[row][column]] = cap


func _build_characters() -> void:
	var order: Array[int] = players.duplicate()
	if order.has(local_id()):
		order.erase(local_id())
		order.push_front(local_id())
	# Wenige Spieler laufen in der Mitte der Bahn
	var first_lane := (_lanes - order.size()) / 2
	for i in order.size():
		var character: Character = CharacterScene.instantiate()
		add_child(character)
		character.setup_for_player(order[i])
		character.position = Vector3(START_X, 0, _lane_z(first_lane + i))
		character.rotation.y = -PI / 2.0 # Blick (-Z) nach +X
		_characters[order[i]] = character


func _add_box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = self) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	return mat


func _build_hud() -> void:
	_status_label = _make_label(28, Color(1, 0.85, 0.4))
	PartyTheme.make_title(_status_label, 26)
	# Dunkle Fläche dahinter, sonst geht die Zeit vor der hellen Tastatur unter
	var top := _make_panel(PartyTheme.NIGHT, 2)
	_hud.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = HudKit.BELOW_ROUND
	top.add_to_group(HudKit.TOP_GROUP)
	top.add_child(_status_label)
	var top_style: StyleBoxFlat = top.get_theme_stylebox("panel")
	top_style.content_margin_left = 24
	top_style.content_margin_right = 24

	# Unten: der Text und darunter, was man gerade tippt
	var panel := _make_panel(PartyTheme.NIGHT, 18)
	PartyTheme.glow(panel, PartyTheme.VIOLET, 0.3)
	_hud.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = -24
	panel.offset_bottom = -24
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_text_label = _make_rich_label(32, 138.0)
	box.add_child(_text_label)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 24)
	box.add_child(line)
	_typed_label = _make_rich_label(28, 40.0)
	_typed_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	Loc.raw(_typed_label)
	line.add_child(_typed_label)
	_note_label = _make_label(22, Color(0.8, 0.85, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
	line.add_child(_note_label)
	_text_label.text = "Gleich geht's los: Finger auf die Tasten!" if is_participant() else "Du schaust zu."

	# Rechts: Stand aller Spieler
	var side := _make_panel(Color(PartyTheme.NIGHT, 0.88), 12)
	_hud.add_child(side)
	side.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	side.offset_left = -16 - 270
	side.offset_right = -16
	side.offset_top = 96
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(_list)
	if _is_crowd():
		_list.add_theme_constant_override("separation", 2)
	for id in players:
		_list.add_child(_make_row(id))
	_refresh_list()


## Mit mehr als acht Spielern werden die Zeilen niedriger, sonst reichen sie in den Text unten.
func _is_crowd() -> bool:
	return players.size() > 8


func _make_row(id: int) -> Control:
	var font_size := 14 if _is_crowd() else 17
	var row := VBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0 if _is_crowd() else 2)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var name_label := _make_label(font_size, Color(1, 0.9, 0.5) if id == local_id() else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.text = get_player_name(id)
	Loc.raw(name_label)
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_label)
	var value := _make_label(font_size, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	line.add_child(value)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.custom_minimum_size = Vector2(0, 5 if _is_crowd() else 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = NetworkManager.get_player_color(id)
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	_rows[id] = { "row": row, "bar": bar, "value": value }
	return row


func _make_panel(color: Color, margin: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(PartyTheme.VIOLET, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _make_rich_label(font_size: int, height: float) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.scroll_active = false
	label.custom_minimum_size = Vector2(0, height)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_label(font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
