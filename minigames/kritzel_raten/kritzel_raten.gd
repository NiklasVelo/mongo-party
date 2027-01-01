extends Minigame
## Kritzel-Raten: Einer zeichnet ein Wort, die anderen raten im Chat. Höchstens 5 Durchgänge,
## niemand zeichnet zweimal (bei Teams: jedes Team höchstens einmal).
## Solo: Wer zuerst richtig rät, gewinnt den Durchgang. Team (nur 2er-Teams): das Team des
## ersten richtigen Raters. Das Wort ist für alle Rater zuerst nur Unterstriche; mit der
## Zeit deckt der Server einzelne Buchstaben auf.
##
## Zeichnen: Der Zeichner schickt seine Striche gebündelt an den Server, der sie an alle
## weitergibt. Jeder malt sie in ein eigenes SubViewport, das nie gelöscht wird (die
## Zeichnung sammelt sich also auf der Grafikkarte an).

## Höchstens so oft nimmt der Server einen Tipp je Spieler an (ms).
const GUESS_INTERVAL_MS := 500
const Scenery := preload("res://minigames/kritzel_raten/atelier.gd")
const WordTiles := preload("res://minigames/kritzel_raten/wort_kacheln.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const PadTyping := preload("res://minigames/shared/pad_typing.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Teams := preload("res://core/teams.gd")
const CmdLine := preload("res://core/cmdline.gd")
## Deutsche Wörter; andere Serversprachen haben ihre in locale/<Kennung>/content/kritzel_raten.json
const WORDS_PATH := "res://assets/woerter/kritzel_raten.txt"
## Steht im Wort offen da und wird nicht mitgezählt
const OPEN_SIGNS := " -'"

const TURN_TIME := 60.0
const BETWEEN := 5.0
const MAX_TURNS := 5
const CANVAS := Vector2i(800, 600)
const GUESS_POINTS := 3
const DRAWER_POINTS := 1
## Zu diesen Anteilen der Zeit wird je ein Buchstabe aufgedeckt (höchstens die Hälfte)
const REVEAL_AT: Array[float] = [0.3, 0.5, 0.65, 0.8]
const SEND_INTERVAL := 0.05
const COLORS: Array[Color] = [
	Color(0.1, 0.1, 0.1), Color(0.55, 0.55, 0.55), Color(0.85, 0.15, 0.15), Color(1.0, 0.55, 0.1),
	Color(1.0, 0.85, 0.15), Color(0.3, 0.75, 0.25), Color(0.1, 0.45, 0.2), Color(0.25, 0.6, 1.0),
	Color(0.15, 0.2, 0.7), Color(0.6, 0.3, 0.8), Color(1.0, 0.55, 0.75), Color(0.5, 0.32, 0.18),
]
## Stiftgeräusch: Lautstärke (dB) von Stift und Radierer und Zeichentempo (Pixel/s), ab dem es voll zu hören ist
const PEN_VOLUMES: Array[float] = [-7.0, -14.0]
const PEN_FULL_SPEED := 1200.0
const SIZES: Array[float] = [4.0, 9.0, 18.0, 34.0]
## Controller: So schnell führt der voll ausgelenkte Stick den Stift (Pixel/s), und so lange hält man X für „Alles löschen“.
const PAD_SPEED := 620.0
const CLEAR_HOLD := 0.6
const TRIGGER_ON := 0.5
const TRIGGER_OFF := 0.35
## Tasten der Bildschirmtastatur: Sie passt neben die Leinwand.
const TYPING_KEY := Vector2(40, 29)
## Um so viel rückt der Kasten mit dem Chat dafür nach oben.
const TYPING_ROOM := 76.0

enum Phase { WAIT, DRAW, REVEAL, DONE }

var _words: Array[String] = []
var _language := Languages.ORIGINAL # Sprache der Wörter, für alle dieselbe
var _phase := Phase.WAIT
var _turn := 0
var _turns_total := 0
var _drawer := -1
var _mask := ""
var _time_left := 0.0
var _points: Dictionary = {}
var _guessed_by := -1
var _status_text := ""
# Server
var _drawers: Array[int] = []
var _word := ""
var _used_words: Array[String] = []
var _revealed := 0
var _phase_timer := 0.0
# Zeichner (lokal)
var _secret := ""
var _color := COLORS[0]
var _size_index := 1
var _eraser := false
var _pen_down := false
var _pending := PackedVector2Array()
var _has_new_points := false # enthält _pending mehr als den Anschlusspunkt?
var _last_point := Vector2.ZERO
var _send_timer := 0.0
# Zeichner am Controller
var _pad_at := Vector2(CANVAS) / 2.0
var _pad_pens: Dictionary = {} # gedrückt: JOY_BUTTON_A, TRIGGER
var _clear_hold := -1.0 # so lange wird X schon gehalten, -1 = gar nicht
# Bots
var _is_bot := false
var _bot_timer := 0.0
var _bot_angle := 0.0
var _bot_pos := Vector2(400, 300)

# Stiftgeräusch (folgt den ankommenden Strichen, bei allen Spielern)
var _pen_sounds: Array[AudioStreamPlayer] = [] # [Stift, Radierer]
var _pen_levels: Array[float] = [0.0, 0.0]
var _pen_active := 0 # Index in _pen_sounds
var _pen_target := 0.0
var _pen_hold := 0.0 # so lange gilt _pen_target noch
var _pen_pitch := 1.0

# Anzeige
var _characters: Dictionary = {}
var _viewport: SubViewport
var _painter: Node2D
var _canvas_rect: TextureRect
var _tools: HBoxContainer
var _word_tiles: WordTiles
var _scenery: Scenery
var _status_label: Label
var _clock: HudKit.Clock
var _center_label: Label
var _center_tween: Tween
var _chat: RichTextLabel
## Wann der eigene letzte Tipp rausging (ms)
var _last_guess_ms := -10000
var _input: LineEdit
var _typing: PadTyping
var _side: PanelContainer
var _pad_pointer: Control
var _pad_hint: Label
var _scores: RichTextLabel
var _eraser_button: Button
var _size_buttons: Array[Button] = []
var _color_buttons: Array[Button] = []

@onready var _world: Node3D = $World
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self, false) # nur die Namen: den Stift führt _move_pen, getippt wird in pad_typing.gd
	_load_words()
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	for id in p_players:
		_points[id] = 0
	_build_room(p_players)
	if not NetworkManager.is_dedicated_server():
		_build_hud()
		_update_scores()
		_pen_sounds = [Sfx.loop("kritzel_stift", self), Sfx.loop("kritzel_radierer", self)]


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_pick_drawers()
		_next_turn()


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _phase == Phase.DONE:
		return
	# Die Zeichner rücken auf, ohne dass einer übersprungen wird
	var index := _drawers.find(id)
	if index >= 0:
		_drawers.remove_at(index)
		_turns_total -= 1
		if index < _turn:
			_turn -= 1
	if is_last_party():
		_finish_game() # niemand mehr da, der raten oder gewinnen könnte
	elif id == _drawer and _phase == Phase.DRAW:
		_end_turn(-1)


func force_finish() -> void:
	_finish_game()
	finish_now()


## Alle raten in der Serversprache. Gibt es dort keine Wörter, kommen die deutschen.
func _load_words() -> void:
	var found: Variant = LanguageContent.read(GameManager.server_language, "kritzel_raten").get("words")
	if found is Array:
		_words.assign(found.filter(func(word: Variant) -> bool: return word is String and _normalize(word, GameManager.server_language) != ""))
	if not _words.is_empty():
		_language = GameManager.server_language
		return
	var file := FileAccess.open(WORDS_PATH, FileAccess.READ)
	if file == null:
		_words = ["Haus", "Baum", "Sonne"] # noloc
		return
	for line in file.get_as_text().split("\n"):
		var word := line.strip_edges()
		if word != "" and not word.begins_with("#"):
			_words.append(word)


## Zeichner auslosen: solo bis zu MAX_TURNS verschiedene Spieler, im Team je Team höchstens einer.
func _pick_drawers() -> void:
	var pool: Array[int] = []
	if is_team_mode():
		var order := range(teams.size())
		order.shuffle()
		for t: int in order:
			var members: Array = teams[t].duplicate()
			members.shuffle()
			pool.append(members[0])
	else:
		pool = players.duplicate()
		pool.shuffle()
	_drawers.assign(pool.slice(0, MAX_TURNS))
	_turns_total = _drawers.size()


func _process(delta: float) -> void:
	if _phase == Phase.DRAW:
		_time_left = maxf(0.0, _time_left - delta)
	if is_server():
		_server_tick(delta)
	_move_pen(delta)
	if _drawer == local_id() and _phase == Phase.DRAW:
		_send_timer -= delta
		if _is_bot:
			_bot_draw(delta)
		if _send_timer <= 0.0:
			_send_timer = SEND_INTERVAL
			_flush_stroke()
	elif _is_bot and _phase == Phase.DRAW and players.has(local_id()):
		_bot_guess(delta)
	_update_pen_sound(delta)
	if _clock:
		_clock.visible = _phase == Phase.DRAW
		_clock.set_time(_time_left)


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	match _phase:
		Phase.DRAW:
			var done := 1.0 - _time_left / TURN_TIME
			var letters := 0
			for c in _word:
				letters += 0 if OPEN_SIGNS.contains(c) else 1
			var max_reveal := letters / 2
			if _revealed < REVEAL_AT.size() and _revealed < max_reveal and done >= REVEAL_AT[_revealed]:
				_revealed += 1
				_mask = _reveal_one(_mask, _word)
				_on_mask(_mask)
				rpc_clients(&"_rpc_mask", _mask)
			if _time_left <= 0.0:
				_end_turn(-1)
		Phase.REVEAL:
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_next_turn()


func _next_turn() -> void:
	if _turn >= _turns_total or _drawers.is_empty():
		_finish_game()
		return
	var drawer: int = _drawers[_turn]
	_turn += 1
	var choices := _words.filter(func(w: String) -> bool: return not _used_words.has(w))
	_word = choices.pick_random() if not choices.is_empty() else _words.pick_random()
	_used_words.append(_word)
	_revealed = 0
	_mask = ""
	for c in _word:
		_mask += c if OPEN_SIGNS.contains(c) else "_"
	_on_turn(_turn, _turns_total, drawer, _mask)
	rpc_clients(&"_rpc_turn", _turn, _turns_total, drawer, _mask)
	# Das Wort bekommt nur der Zeichner
	if drawer == local_id():
		_on_secret(_word)
	elif multiplayer.get_peers().has(drawer):
		_rpc_secret.rpc_id(drawer, _word)
	NetworkManager.log_info("Kritzel-Raten: %s zeichnet „%s“" % [get_player_name(drawer), _word])


## Deckt einen zufälligen, noch verdeckten Buchstaben auf.
func _reveal_one(mask: String, word: String) -> String:
	var hidden: Array[int] = []
	for i in mask.length():
		if mask[i] == "_":
			hidden.append(i)
	if hidden.is_empty():
		return mask
	var i: int = hidden.pick_random()
	return mask.substr(0, i) + word[i] + mask.substr(i + 1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_guess(text: String) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not players.has(id) or text.length() > 40:
		return
	text = text.replace("\n", " ").replace("\r", " ").strip_edges()
	# Höchstens zwei Tipps pro Sekunde
	if text == "" or not NetworkManager.allow_request(id, "guess", GUESS_INTERVAL_MS):
		return
	if _phase == Phase.DRAW and id != _drawer and _normalize(text, _language) == _normalize(_word, _language):
		_end_turn(id)
		return
	# Falsch geraten (oder Zeichner/Pause): für alle im Chat. Das richtige Wort nie zeigen, auch nicht als
	# Teil eines längeren: Das erfährt nur, wer es getippt hat.
	if _phase == Phase.DRAW and _gives_away(text, _word, _language):
		if id == _drawer:
			return
		if id == local_id():
			_on_close_guess(text)
		elif NetworkManager.is_peer_connected(id):
			_rpc_close_guess.rpc_id(id, text)
		return
	_on_chat(id, text)
	rpc_clients(&"_rpc_chat", id, text)


func _end_turn(winner: int) -> void:
	if _phase != Phase.DRAW:
		return
	if winner >= 0:
		_points[winner] = int(_points.get(winner, 0)) + GUESS_POINTS
		if _points.has(_drawer):
			_points[_drawer] = int(_points[_drawer]) + DRAWER_POINTS
	_phase_timer = BETWEEN
	_on_turn_end(_word, winner, _points)
	rpc_clients(&"_rpc_turn_end", _word, winner, _points)


func _finish_game() -> void:
	if _phase == Phase.DONE or not is_server():
		return
	_on_done()
	rpc_clients(&"_rpc_done")
	finish_after(make_ranking(_points))


## Vergleich ohne Groß-/Kleinschreibung. Deutsch: Umlaute wie ae/oe/ue, ß wie ss. In anderen Sprachen zählen
## nur Buchstaben und Ziffern: „T-Shirt“, „t shirt“ und „tshirt“ sind dasselbe, ebenso jede Art von Apostroph.
static func _normalize(text: String, language := Languages.ORIGINAL) -> String:
	var t := text.strip_edges().to_lower()
	if language != Languages.ORIGINAL:
		var plain := ""
		for c in t:
			if c != c.to_upper() or c.is_valid_int():
				plain += c
		return plain
	for pair in [["ä", "ae"], ["ö", "oe"], ["ü", "ue"], ["ß", "ss"], ["-", ""], [" ", ""], [".", ""], ["!", ""]]:
		t = t.replace(pair[0], pair[1])
	return t


## Steckt das Wort in einem falschen Tipp? Deutsch: egal wo. In anderen Sprachen innerhalb eines Wortes („houses“)
## oder ab einem Wortanfang („ice creams“), aber nicht zufällig über eine Lücke hinweg („the art“ bei „heart“).
static func _gives_away(text: String, word: String, language: String) -> bool:
	var wanted := _normalize(word, language)
	if language == Languages.ORIGINAL:
		return _normalize(text).contains(wanted)
	var parts := Array(text.split(" ", false)).map(func(part: String) -> String: return _normalize(part, language))
	for i in parts.size():
		if parts[i].contains(wanted) or "".join(parts.slice(i)).begins_with(wanted):
			return true
	return false


# --- Zeichnen ------------------------------------------------------------------------

# Zuverlässig und im selben Kanal wie „Alles löschen“ und der Durchgangswechsel: So geht kein
# Strich verloren, und alles kommt in der Reihenfolge an, in der es gezeichnet wurde.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	if not is_server() or get_sender_id() != _drawer or _phase != Phase.DRAW or points.size() > 200 \
			or not is_finite(width):
		return
	for p in points:
		if not p.is_finite():
			return
	width = clampf(width, 1.0, 60.0)
	_on_stroke(points, color, width)
	# Der Zeichner hat seinen Strich schon
	for peer in GameManager.get_viewers():
		if peer != _drawer and NetworkManager.is_peer_connected(peer):
			_rpc_strokes.rpc_id(peer, points, color, width)


@rpc("authority", "call_remote", "reliable")
func _rpc_strokes(points: PackedVector2Array, color: Color, width: float) -> void:
	if _drawer != local_id():
		_on_stroke(points, color, width)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_clear_request() -> void:
	if not is_server() or get_sender_id() != _drawer or not NetworkManager.allow_request(_drawer, "clear", 100):
		return
	_on_clear()
	rpc_clients(&"_rpc_clear")


@rpc("authority", "call_remote", "reliable")
func _rpc_clear() -> void:
	# Beim Zeichner ist schon gelöscht; das Echo würde seine neuen Striche mitnehmen
	if _drawer != local_id():
		_on_clear()


func _flush_stroke() -> void:
	# Ein ruhender Stift schickt nichts (dann steht nur der Anschlusspunkt an)
	if not _has_new_points or _pending.is_empty():
		return
	_has_new_points = false
	var color := Color.WHITE if _eraser else _color
	var width := SIZES[_size_index] * (1.6 if _eraser else 1.0)
	_on_stroke(_pending, color, width)
	rpc_server(&"_rpc_stroke", _pending, color, width)
	# Nächstes Paket schließt an den letzten Punkt an
	_pending = PackedVector2Array([_last_point]) if _pen_down else PackedVector2Array()


func _on_stroke(points: PackedVector2Array, color: Color, width: float) -> void:
	_pen_heard(points, color, width)
	if _painter:
		_painter.ops.append(["stroke", points, color, width])
		_painter.queue_redraw()


## Ein Stück Strich (SEND_INTERVAL lang) ist angekommen: bestimmt, wie laut der Stift kratzt.
func _pen_heard(points: PackedVector2Array, color: Color, width: float) -> void:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i].distance_to(points[i - 1])
	if length < 1.0:
		return # Stift ruht
	_pen_active = 1 if color == Color.WHITE else 0 # Weiß malt nur der Radierer
	_pen_target = sqrt(clampf(length / SEND_INTERVAL / PEN_FULL_SPEED, 0.0, 1.0))
	_pen_hold = SEND_INTERVAL * 2.5
	_pen_pitch = remap(clampf(width, SIZES[0], SIZES[-1]), SIZES[0], SIZES[-1], 1.1, 0.8)


func _update_pen_sound(delta: float) -> void:
	_pen_hold -= delta
	if _pen_hold <= 0.0 or _phase != Phase.DRAW:
		_pen_target = 0.0
	for i in _pen_sounds.size():
		var target := _pen_target if i == _pen_active else 0.0
		# schnell da, etwas langsamer weg
		_pen_levels[i] = lerpf(_pen_levels[i], target, 1.0 - exp(-delta * (30.0 if target > _pen_levels[i] else 14.0)))
		_pen_sounds[i].volume_db = PEN_VOLUMES[i] + linear_to_db(maxf(_pen_levels[i], 0.0001))
		_pen_sounds[i].pitch_scale = _pen_pitch * lerpf(0.85, 1.2, _pen_levels[i])


func _on_clear() -> void:
	if _painter:
		_painter.ops.append(["clear"])
		_painter.queue_redraw()


func _canvas_gui_input(event: InputEvent) -> void:
	if _drawer != local_id() or _phase != Phase.DRAW:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_start_stroke(_to_canvas(event.position))
		else:
			_stop_stroke()
	elif event is InputEventMouseMotion and _pen_down:
		_draw_to(_to_canvas(event.position))


func _start_stroke(at: Vector2) -> void:
	_pen_down = true
	_last_point = at
	_pending = PackedVector2Array([at])
	_has_new_points = true


func _draw_to(at: Vector2) -> void:
	if at.distance_to(_last_point) >= 1.5:
		_last_point = at
		_pending.append(at)
		_has_new_points = true


func _stop_stroke() -> void:
	_pen_down = false
	_flush_stroke()


func _clear_all() -> void:
	_pending.clear()
	_on_clear()
	rpc_server(&"_rpc_clear_request")


# --- Zeichnen am Controller ------------------------------------------------------------

## Zeichnet man selbst gerade mit dem Controller?
func _pad_draws() -> bool:
	return _drawer == local_id() and _phase == Phase.DRAW and MenuPad.pad() >= 0 and not _is_bot


func _pad_busy() -> bool:
	return GameManager.local_menu_open or MenuPad.wheel_open


## Jeder Druck zählt als Ereignis, auch ein ganz kurzer (ein Punkt).
func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventJoypadMotion
	if motion and motion.axis == JOY_AXIS_TRIGGER_RIGHT:
		_set_pad_pen(&"rt", motion.axis_value > (TRIGGER_OFF if _pad_pens.has(&"rt") else TRIGGER_ON))
		return
	var button := event as InputEventJoypadButton
	if button == null:
		return
	if button.button_index == JOY_BUTTON_A:
		_set_pad_pen(&"a", button.pressed)
		return
	if button.button_index == JOY_BUTTON_X and not button.pressed:
		_clear_hold = -1.0
	if not button.pressed or not _pad_draws() or _pad_busy():
		return
	match button.button_index:
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var step := 1 if button.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
			if not _eraser: # vom Radierer geht es erst zur letzten Farbe zurück
				_color = COLORS[posmod(COLORS.find(_color) + step, COLORS.size())]
			_eraser = false
		JOY_BUTTON_DPAD_UP:
			_size_index = mini(_size_index + 1, SIZES.size() - 1)
		JOY_BUTTON_DPAD_DOWN:
			_size_index = maxi(_size_index - 1, 0)
		JOY_BUTTON_Y:
			_eraser = not _eraser
		JOY_BUTTON_X:
			_clear_hold = 0.0
		_:
			return
	_update_tools()


func _set_pad_pen(id: StringName, on: bool) -> void:
	if on == _pad_pens.has(id):
		return
	if on:
		_pad_pens[id] = true
		if _pad_draws() and not _pad_busy() and not _pen_down:
			_start_stroke(_pad_at)
	else:
		_pad_pens.erase(id)
		if _pad_pens.is_empty() and _pen_down and _pad_draws():
			_stop_stroke()


func _move_pen(delta: float) -> void:
	if _pad_pointer == null:
		return
	var draws := _pad_draws()
	_pad_pointer.visible = draws
	_pad_hint.visible = draws
	if not draws or _pad_busy():
		if not _pad_pens.is_empty() and _pen_down: # Menü auf, oder zur Maus gegriffen
			_stop_stroke()
		_pad_pens.clear()
		_clear_hold = -1.0
		return
	var pad := MenuPad.pad()
	var stick := PadPlay.stick_of(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) if not MenuPad.stick_spent() else Vector2.ZERO
	_pad_at = (_pad_at + stick * stick.length() * PAD_SPEED * delta).clamp(Vector2.ZERO, Vector2(CANVAS))
	if _pen_down and not _pad_pens.is_empty():
		_draw_to(_pad_at)
	if _clear_hold >= 0.0:
		_clear_hold += delta
		if _clear_hold >= CLEAR_HOLD:
			_clear_hold = -1.0
			_clear_all()
	_pad_pointer.queue_redraw()


## Ring in Stiftgröße mit Punkt in der Mitte; X gehalten: Ein roter Kreis schließt sich bis zum Löschen.
func _draw_pad_pointer() -> void:
	var zoom := minf(_canvas_rect.size.x / CANVAS.x, _canvas_rect.size.y / CANVAS.y)
	var at := (_canvas_rect.size - Vector2(CANVAS) * zoom) / 2.0 + _pad_at * zoom
	var radius := maxf(7.0, SIZES[_size_index] * (1.6 if _eraser else 1.0) * zoom / 2.0 + 2.0)
	for width: float in [5.0, 2.0]:
		var tint := Color.WHITE if width > 3.0 else (PartyTheme.INK if _eraser else _color)
		_pad_pointer.draw_arc(at, radius, 0.0, TAU, 32, tint, width, true)
		_pad_pointer.draw_circle(at, width * 0.5, tint)
	if _clear_hold > 0.1:
		_pad_pointer.draw_arc(at, radius + 9.0, -PI / 2.0, -PI / 2.0 + TAU * _clear_hold / CLEAR_HOLD, 32, HudKit.RED, 5.0, true)


## Gerät gewechselt (pad_play.gd)
func refill_keys() -> void:
	if _pad_hint == null:
		return
	_pad_hint.text = Keybinds.fill(tr("{move}: Stift · {aim} halten: malen · {spectate_prev}/{spectate_next}: Farbe · {look} hoch/runter: Größe · {reload}: Radierer · {interact} halten: alles löschen"))
	if _drawer != local_id():
		_input.placeholder_text = PadPlay.text("Raten: Wort eintippen + Enter")


## Platz für die Bildschirmtastatur: Der Kasten mit dem Chat wird kürzer, das Ratefeld bleibt darüber stehen.
func _make_room() -> void:
	_side.offset_bottom = -TYPING_ROOM if _typing.visible else 0.0


## Mausposition im TextureRect -> Pixel auf der Leinwand (Seitenverhältnis bleibt erhalten).
func _to_canvas(local: Vector2) -> Vector2:
	var size := _canvas_rect.size
	var scale := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	var offset := (size - Vector2(CANVAS) * scale) / 2.0
	var p := (local - offset) / scale
	return p.clamp(Vector2.ZERO, Vector2(CANVAS))


func _bot_draw(delta: float) -> void:
	# Testbot: kritzelt Schleifen
	_bot_angle += delta * randf_range(2.0, 6.0)
	_bot_pos += Vector2.from_angle(_bot_angle) * 180.0 * delta
	_bot_pos = _bot_pos.clamp(Vector2(40, 40), Vector2(CANVAS) - Vector2(40, 40))
	if randf() < 0.01:
		_color = COLORS.pick_random()
	_pen_down = true
	_last_point = _bot_pos
	_pending.append(_bot_pos)
	_has_new_points = true


func _bot_guess(delta: float) -> void:
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = randf_range(3.0, 7.0)
	# Rät ein Wort, das zu Länge und aufgedeckten Buchstaben passt
	var fitting := _words.filter(func(w: String) -> bool:
		if w.length() != _mask.length():
			return false
		for i in w.length():
			if _mask[i] != "_" and _mask[i] != w[i]:
				return false
		return true)
	if not fitting.is_empty():
		rpc_server(&"_rpc_guess", fitting.pick_random())


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_turn(turn: int, total: int, drawer: int, mask: String) -> void:
	_on_turn(turn, total, drawer, mask)


@rpc("authority", "call_remote", "reliable")
func _rpc_secret(word: String) -> void:
	_on_secret(word)


@rpc("authority", "call_remote", "reliable")
func _rpc_mask(mask: String) -> void:
	_on_mask(mask)


@rpc("authority", "call_remote", "reliable")
func _rpc_chat(id: int, text: String) -> void:
	_on_chat(id, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_close_guess(text: String) -> void:
	_on_close_guess(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_turn_end(word: String, winner: int, points: Dictionary) -> void:
	_on_turn_end(word, winner, points)


@rpc("authority", "call_remote", "reliable")
func _rpc_done() -> void:
	_on_done()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_turn(turn: int, total: int, drawer: int, mask: String) -> void:
	_phase = Phase.DRAW
	_turn = turn
	_turns_total = total
	_drawer = drawer
	_mask = mask
	_secret = ""
	_guessed_by = -1
	_time_left = TURN_TIME
	_pending.clear()
	_pen_down = false
	_on_clear()
	for id: int in _characters:
		var c: Character = _characters[id]
		c.anim = "idle"
		var base: Vector3 = c.get_meta("base")
		c.position = base + (Vector3(0, 0, 0.9) if id == drawer else Vector3.ZERO)
		c.scale = Vector3.ONE * (1.15 if id == drawer else 1.0)
	if _status_label:
		_tools.visible = drawer == local_id()
		_input.editable = drawer != local_id() and players.has(local_id())
		_input.placeholder_text = "Du zeichnest gerade." if drawer == local_id() else PadPlay.text("Raten: Wort eintippen + Enter")
		if drawer != local_id() and _input.editable and not _is_bot:
			_typing.open(true)
		else:
			_typing.open(false)
		_status_text = tr("Durchgang %d / %d  ·  %s zeichnet") % [turn, total, get_player_name(drawer)]
		_status_label.text = _status_text
		_add_chat(tr("[color=#ffd966]%s zeichnet jetzt.[/color]") % get_player_name(drawer))
		_show_center(tr("%s zeichnet!") % get_player_name(drawer) if drawer != local_id() else "Du zeichnest!", 2.0)
		_update_word()
		_update_scores() # Stift beim Zeichner


func _on_secret(word: String) -> void:
	_secret = word
	_update_word()


func _on_mask(mask: String) -> void:
	_mask = mask
	_update_word()


func _on_chat(id: int, text: String) -> void:
	_add_chat("[color=#%s]%s:[/color] %s" % [_name_color(id).to_html(false), get_player_name(id), _plain(text)])


## Nur beim Rater: Sein Tipp enthält das Wort („Eiszapfen“ bei „Eis“).
func _on_close_guess(text: String) -> void:
	_add_chat(tr("[color=#ffb347]„%s“: Knapp, das Wort steckt darin![/color]") % _plain(text))
	Sfx.play("pieps", -12.0, 0.0, self)


## Eckige Klammern entschärfen, damit niemand BBCode einschleusen kann.
func _plain(text: String) -> String:
	return text.replace("[", "(").replace("]", ")")


func _on_turn_end(word: String, winner: int, points: Dictionary) -> void:
	_phase = Phase.REVEAL
	_guessed_by = winner
	_pen_down = false
	_pending.clear()
	for id: int in points:
		_points[id] = points[id]
	_mask = word
	_secret = word
	if winner >= 0:
		# Für Rater und Zeichner lauter als für die anderen
		Sfx.play("kritzel_richtig", -9.0 if local_id() in [winner, _drawer] else -15.0, 0.0, self)
	if winner >= 0 and _characters.has(winner):
		_scenery.splash((_characters[winner] as Character).global_position)
		(_characters[winner] as Character).anim = "cheer"
		if _characters.has(_drawer):
			(_characters[_drawer] as Character).anim = "cheer"
	if _status_label:
		_tools.visible = false
		_input.editable = false
		_typing.open(false)
		_input.release_focus()
		var text := (tr("%s hat es erraten!") % get_player_name(winner)) if winner >= 0 else tr("Niemand hat es erraten.")
		if winner >= 0 and is_team_mode():
			text = tr("%s (%s) hat es erraten!") % [get_player_name(winner), tr(Teams.team_name(get_team_of(winner)))]
		_add_chat(tr("[color=#7dff8a]%s Das Wort war: %s[/color]") % [text, word])
		_show_center(tr("%s\nDas Wort war: %s") % [text, word], BETWEEN)
		_update_word()
		_update_scores()


func _on_done() -> void:
	_phase = Phase.DONE
	if _status_label:
		_tools.visible = false
		_input.editable = false
		_typing.open(false)
		_input.release_focus()
	# Siegerbild: Die Besten jubeln, ihr Name steht auf der Leinwand
	var winners: Array = []
	for place: Array in make_ranking(_points):
		winners = place.filter(func(id: int) -> bool: return _characters.has(id))
		if not winners.is_empty(): # Gegangene zählen nicht, die anderen rücken auf
			break
	for id: int in _characters:
		(_characters[id] as Character).anim = "cheer" if winners.has(id) else "idle"
	if _status_label and not winners.is_empty():
		var names: Array = []
		for id: int in winners:
			var winner_name := tr(Teams.team_name(get_team_of(id))) if is_team_mode() else get_player_name(id)
			if not names.has(winner_name):
				names.append(winner_name)
		_update_scores()
		_show_center(Loc.render(winner_message(names)), WINNER_TIME)


func _on_player_left(id: int) -> void:
	if _characters.has(id):
		_characters[id].queue_free()
		_characters.erase(id)
	if _scores:
		_update_scores()


# --- Raum mit den Figuren ----------------------------------------------------------------

func _build_room(ids: Array[int]) -> void:
	_scenery = Scenery.new()
	_world.add_child(_scenery)
	_scenery.build(self, ids.size() * 0.75)
	# Figuren in einer Reihe
	var spacing := 1.5
	for i in ids.size():
		var c: Character = CharacterScene.instantiate()
		var base := Vector3((i - (ids.size() - 1) / 2.0) * spacing, 0, 0)
		c.position = base
		c.rotation.y = PI # zur Kamera schauen
		c.set_meta("base", base)
		_world.add_child(c)
		c.setup_for_player(ids[i])
		_characters[ids[i]] = c
	if not NetworkManager.is_dedicated_server():
		var cam := Camera3D.new()
		cam.fov = 60.0
		_world.add_child(cam)
		# Waagrecht und weit weg: die Figurenreihe steht ganz unten unter der Leinwand
		cam.position = Vector3(0, 7.3, 13.5)
		cam.look_at(Vector3(0, 7.3, 0))
		cam.make_current()


# --- HUD -------------------------------------------------------------------------------

func _build_hud() -> void:
	# Leinwand (SubViewport, wird nie gelöscht)
	_viewport = SubViewport.new()
	_viewport.size = CANVAS
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	# Einmal leeren, danach stellt Godot selbst auf NEVER um. Von Anfang an NEVER bliebe die Fläche mit OpenGL leer.
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_painter = Painter.new()
	_viewport.add_child(_painter)
	add_child(_viewport)
	_on_clear()

	var title := _label(22, Color(1, 1, 1, 0.9))
	PartyTheme.make_title(title, 20, Color.WHITE)
	_status_label = title
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 8
	title.offset_bottom = 40
	_hud.add_child(title)
	_word_tiles = WordTiles.new()
	_word_tiles.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_word_tiles.offset_top = 40
	_word_tiles.offset_bottom = 88
	_hud.add_child(_word_tiles)
	_clock = HudKit.Clock.new()
	_hud.add_child(_clock)
	# Rechts über dem Chat: links steht die Rundenanzeige
	_clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	_clock.offset_left -= 24.0
	_clock.offset_right -= 24.0
	_clock.offset_top += 20.0
	_clock.offset_bottom += 20.0

	# Werkzeugleiste (nur Zeichner)
	_tools = HBoxContainer.new()
	_tools.add_theme_constant_override("separation", 6)
	_tools.anchor_left = 0.03
	_tools.anchor_right = 0.7
	_tools.anchor_top = 0.135
	_tools.anchor_bottom = 0.19
	_tools.visible = false
	# Palette: dunkles Schild hinter den Farben
	var palette := Panel.new()
	palette.show_behind_parent = true
	palette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	palette.add_theme_stylebox_override("panel", PartyTheme.box(PartyTheme.NIGHT, Color(PartyTheme.VIOLET, 0.6), 2, 12))
	var under := Node2D.new() # kein Control: der Container ordnet es nicht mit an
	under.show_behind_parent = true
	under.add_child(palette)
	_tools.add_child(under)
	_tools.sort_children.connect(func() -> void:
		var last: Control = _tools.get_child(_tools.get_child_count() - 1)
		palette.position = Vector2(-10, -6)
		palette.size = Vector2(last.position.x + last.size.x + 20, _tools.size.y + 12))
	_hud.add_child(_tools)
	for color in COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		var sb := StyleBoxFlat.new()
		sb.bg_color = color
		sb.set_corner_radius_all(15) # runde Farbnäpfe
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.6)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("color", color)
		_color_buttons.append(b)
		b.pressed.connect(func() -> void:
			_color = color
			_eraser = false
			_update_tools())
		_tools.add_child(b)
	_tools.add_child(VSeparator.new())
	for i in SIZES.size():
		var b := Button.new()
		b.text = ["S", "M", "L", "XL"][i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(40, 30)
		b.pressed.connect(func() -> void:
			_size_index = i
			_update_tools())
		_tools.add_child(b)
		_size_buttons.append(b)
	_tools.add_child(VSeparator.new())
	_eraser_button = Button.new()
	_eraser_button.text = "Radierer"
	_eraser_button.toggle_mode = true
	_eraser_button.focus_mode = Control.FOCUS_NONE
	_eraser_button.pressed.connect(func() -> void:
		_eraser = not _eraser
		_update_tools())
	_tools.add_child(_eraser_button)
	var clear := Button.new()
	clear.text = "Alles löschen"
	clear.focus_mode = Control.FOCUS_NONE
	clear.pressed.connect(_clear_all)
	_tools.add_child(clear)
	_update_tools()

	# Leinwand-Anzeige
	var frame := Panel.new()
	frame.anchor_left = 0.03
	frame.anchor_right = 0.7
	frame.anchor_top = 0.2
	frame.anchor_bottom = 0.79
	frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_hud.add_child(frame)
	# Staffelei: Holzrahmen genau um die Zeichenfläche (4:3), mit Leiste und Klemme
	var easel := Panel.new()
	easel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wood := PartyTheme.box(Color(0.5, 0.32, 0.19), Color(0.72, 0.5, 0.3), 4, 10)
	wood.shadow_color = Color(0, 0, 0, 0.45)
	wood.shadow_size = 12
	wood.shadow_offset = Vector2(0, 6)
	easel.add_theme_stylebox_override("panel", wood)
	frame.add_child(easel)
	var ledge := Panel.new()
	ledge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ledge.add_theme_stylebox_override("panel", PartyTheme.box(Color(0.42, 0.26, 0.15), Color(0.66, 0.45, 0.27), 3, 6))
	easel.add_child(ledge)
	var clamp := Panel.new()
	clamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clamp.add_theme_stylebox_override("panel", PartyTheme.box(PartyTheme.GOLD, PartyTheme.GOLD.darkened(0.35), 2, 5))
	easel.add_child(clamp)
	var fit := func() -> void:
		var free := frame.size - Vector2(16, 16)
		var paper := Vector2(CANVAS) * minf(free.x / CANVAS.x, free.y / CANVAS.y)
		easel.size = paper + Vector2(24, 24)
		easel.position = (frame.size - easel.size) / 2.0
		ledge.size = Vector2(easel.size.x + 36, 16)
		ledge.position = Vector2(-18, easel.size.y - 8)
		clamp.size = Vector2(64, 15)
		clamp.position = Vector2(easel.size.x / 2.0 - 32, -8)
	frame.resized.connect(fit)
	fit.call()
	_canvas_rect = TextureRect.new()
	_canvas_rect.texture = _viewport.get_texture()
	_canvas_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_canvas_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_canvas_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_rect.offset_left = 8
	_canvas_rect.offset_top = 8
	_canvas_rect.offset_right = -8
	_canvas_rect.offset_bottom = -8
	_canvas_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_rect.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_canvas_rect.gui_input.connect(_canvas_gui_input)
	frame.add_child(_canvas_rect)
	_pad_pointer = Control.new()
	_pad_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad_pointer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad_pointer.visible = false
	_pad_pointer.draw.connect(_draw_pad_pointer)
	_canvas_rect.add_child(_pad_pointer)
	_center_label = _label(40, Color(1, 0.9, 0.45))
	PartyTheme.make_title(_center_label, 42)
	_center_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	frame.add_child(_center_label)

	# Rechts: Punkte und Chat
	var side := PanelContainer.new()
	_side = side
	side.anchor_left = 0.72
	side.anchor_right = 0.97
	side.anchor_top = 0.135
	side.anchor_bottom = 0.79
	var ss := PartyTheme.box(Color(PartyTheme.NIGHT, 0.93), Color(PartyTheme.VIOLET, 0.6), 2, 14, 12, 10)
	side.add_theme_stylebox_override("panel", ss)
	_hud.add_child(side)
	PartyTheme.glow(side, PartyTheme.VIOLET, 0.2)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	side.add_child(box)
	_scores = _rich(14 if _is_crowd() else 18)
	_scores.fit_content = true
	box.add_child(_scores)
	box.add_child(HSeparator.new())
	_chat = _rich(17)
	_chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat.scroll_following = true
	box.add_child(_chat)
	_input = LineEdit.new()
	_input.max_length = 40
	_input.editable = false
	_input.keep_editing_on_text_submit = true # nach Enter gleich weitertippen
	_input.add_theme_font_size_override("font_size", 18)
	_input.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges() != "":
			# Zu schnell hintereinander verwirft der Server den Tipp: Text stehen lassen, nochmal
			# Enter schickt ihn. Etwas Luft, weil Pakete nicht gleichmäßig ankommen.
			var now := Time.get_ticks_msec()
			if now - _last_guess_ms < GUESS_INTERVAL_MS + 100:
				return
			_last_guess_ms = now
			rpc_server(&"_rpc_guess", text)
		_input.clear())
	box.add_child(_input)
	# Nur mit dem Controller zu sehen: Tastatur für die Rater, Knöpfe für den Zeichner
	_typing = PadTyping.make(_input, TYPING_KEY)
	_hud.add_child(_typing)
	_typing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	_typing.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_typing.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_typing.offset_left -= 24.0
	_typing.offset_right -= 24.0
	_typing.offset_top -= 8.0
	_typing.offset_bottom -= 8.0
	_typing.visibility_changed.connect(_make_room)
	_pad_hint = _label(15, Color.WHITE) # eine Zeile ganz unten, über den Füßen der Figuren: weiter oben stehen ihre Namen
	_pad_hint.add_theme_constant_override("outline_size", 0)
	_pad_hint.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.93), Color(PartyTheme.VIOLET, 0.6), 2, 10, 12, 3))
	_pad_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pad_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pad_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pad_hint.offset_top = -6.0
	_pad_hint.offset_bottom = -6.0
	_pad_hint.visible = false
	Loc.raw(_pad_hint)
	_hud.add_child(_pad_hint)
	refill_keys()


func _update_tools() -> void:
	for i in _size_buttons.size():
		_size_buttons[i].button_pressed = i == _size_index
	_eraser_button.button_pressed = _eraser
	# Gewählte Farbe: dicker weißer Rand
	for b in _color_buttons:
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		var chosen: bool = b.get_meta("color") == _color and not _eraser
		sb.set_border_width_all(4 if chosen else 1)
		sb.border_color = Color.WHITE if chosen else Color(1, 1, 1, 0.35)


func _update_word() -> void:
	if _word_tiles == null:
		return
	if _secret != "" and (_drawer == local_id() or _phase == Phase.REVEAL):
		_word_tiles.show_word(_secret, true, "" if _phase == Phase.REVEAL else tr("Zeichne:"))
	else:
		_word_tiles.show_word(_mask)


func _update_scores() -> void:
	var ids: Array = _points.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return _points[a] > _points[b])
	var lines: Array[String] = []
	for id: int in ids:
		if not _characters.has(id):
			continue
		var mark := "▶ " if id == local_id() else ""
		var pen := "  ✎" if id == _drawer and _phase == Phase.DRAW else ""
		# Mit vielen Spielern zwei Spalten, sonst bleibt kein Platz für den Chat
		var shown := get_player_name(id).left(10 if _is_crowd() else 64)
		lines.append("[color=#%s]%s%s  %d[/color]%s" % [_name_color(id).to_html(false), mark, shown, _points[id], pen])
	if _is_crowd():
		_scores.text = "[table=2][cell expand=1]%s[/cell][/table]" % "[/cell][cell expand=1]".join(lines)
	else:
		_scores.text = "\n".join(lines)


func _is_crowd() -> bool:
	return players.size() > 8


func _name_color(id: int) -> Color:
	if is_team_mode() and get_team_of(id) >= 0:
		return Teams.team_color(get_team_of(id)).lightened(0.2)
	return NetworkManager.get_player_color(id).lightened(0.25)


func _add_chat(bbcode: String) -> void:
	if _chat:
		_chat.append_text(bbcode + "\n")


func _show_center(text: String, seconds: float) -> void:
	_center_label.text = text
	if _center_tween:
		_center_tween.kill() # sonst blendet die vorige Meldung diese hier aus
	_center_tween = _center_label.create_tween()
	_center_label.modulate.a = 1.0
	_center_tween.tween_interval(seconds)
	_center_tween.tween_property(_center_label, "modulate:a", 0.0, 0.4)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _rich(font_size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = true
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", font_size)
	r.add_theme_constant_override("outline_size", 4)
	r.add_theme_color_override("font_outline_color", PartyTheme.INK)
	return r


## Malt neue Striche/Löschbefehle einmal in das (nie gelöschte) SubViewport.
class Painter extends Node2D:
	var ops: Array = []
	var canvas_size := Vector2(800, 600)

	func _draw() -> void:
		for op: Array in ops:
			if op[0] == "clear":
				draw_rect(Rect2(Vector2.ZERO, canvas_size), Color.WHITE)
				continue
			var points: PackedVector2Array = op[1]
			var color: Color = op[2]
			var width: float = op[3]
			if points.size() > 1:
				draw_polyline(points, color, width, true)
			for p in points:
				draw_circle(p, width / 2.0, color)
		ops.clear()
