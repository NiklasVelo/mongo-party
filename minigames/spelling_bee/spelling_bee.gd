extends Minigame
## Spelling Bee: Die Spieler stehen auf der Bühne und sind nacheinander dran. Ein Wort ist kurz
## zu sehen, verschwindet und muss richtig eingetippt werden. Falsch oder zu langsam = raus.
## Jede Runde wird schwieriger; nach drei Runden auf der schwierigsten Stufe gewinnen alle, die
## noch dabei sind.
##
## Sind mehr als acht dabei, tippen immer zwei zusammen (Rules.CROWD).
##
## Server: wählt die Wörter, hält Reihenfolge und Zeit ein und prüft die Antwort (Regeln: rules.gd).
## Clients: zeigen das Wort, nehmen Tasten an und schicken den Stand für die Zuschauer mit.
##
## Mutation „Alle gleichzeitig“ (_together): Ein Zug hat alle Lebenden auf einmal (_active). Wer
## falsch liegt, fliegt raus; liegen alle richtig, der Langsamste. Was jemand tippt, bekommen
## nur die geschickt, die nicht mehr mitspielen; die anderen sehen nur, wer fertig ist.
##
## Probe (minigames/shared/practice.gd), nur wenn jemand Spelling Bee noch nicht kennt: ein leichtes Probewort, das alle
## gleichzeitig tippen (Daten des Zugs mit "practice"). Die Regeln (_rules) erfahren davon nichts, niemand scheidet aus.
##
## Wörter und Stimme gehören zur Serversprache (_use_language), die Anzeigen zur Sprache des Spielers. Groß- und
## Kleinschreibung zählt nur auf Deutsch, nur dort schreibt man Nomen groß.

const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Scenery := preload("res://minigames/spelling_bee/bienenstock.gd")
const Rules := preload("res://minigames/spelling_bee/rules.gd")
const WordList := preload("res://minigames/spelling_bee/word_list.gd")
const WordAudio := preload("res://minigames/spelling_bee/word_audio.gd")
const Practice := preload("res://minigames/shared/practice.gd")

## So oft (s) geht der getippte Stand an die Zuschauer.
const TYPING_INTERVAL := 0.1
const TYPING_LIMIT_MS := 40
## Beim Tippenden läuft die Uhr etwas anders als auf dem Server: So knapp (s) vor dem Ende des Vorlesens gilt eine Antwort schon.
const EARLY := 0.3
## Probewort: so viel mehr Zeit zum Tippen, und so lange steht das Ergebnis.
const PRACTICE_EXTRA := 4.0
const PRACTICE_RESULT := 3.0
const SPOT := Vector3(0, 0, 1.3)
const COLOR_GOOD := Color(0.45, 1.0, 0.55)
const COLOR_BAD := Color(1.0, 0.4, 0.35)
const COLOR_GOLD := Color(1.0, 0.87, 0.45)

## Was die Anzeige gerade zeigt bzw. worauf der Server gerade wartet.
enum State { WAITING, LEAD, SHOW, TYPE, RESULT, DONE }

## Reihenfolge, in der getippt wird (auf allen Rechnern gleich).
var _order: Array[int] = []

# Laufender Zug
var _state := State.WAITING
var _turn := 0
## Wer gerade tippt.
var _active: Array[int] = []
var _word := ""
var _data: Dictionary = {}
var _typed: Dictionary = {} # id -> bisher getippt
var _out: Dictionary = {} # id -> true, ausgeschieden oder weg
## Mutation „Alle gleichzeitig“?
var _together := false
var _swabian := false # Mutation „Schwäbisch“
var _symbols := false # Mutation „Zeichensalat“
var _german := true # Serversprache Deutsch?
var _letters := "" # Buchstaben, die es in einer anderen Serversprache zusätzlich gibt
var _symbol_rng := RandomNumberGenerator.new() # nur Server
var _practice: Practice
var _done: Dictionary = {} # id -> true, hat schon abgeschickt (nur mit _together)

# Nur Server
var _rules: Rules
var _server_state := State.WAITING
var _timer := 0.0
var _typing_from := 0 # Wanduhr (ms), wann das Vorlesen beim Tippenden frühestens zu Ende ist
var _groups: Array = []
var _answers: Dictionary = {} # id -> { "text": String, "ok": bool, "entered": bool, "ms": int }
var _last_typing: Dictionary = {} # id -> { "text": String, "ms": int }, letzter gemeldeter Stand

# Anzeige und Eingabe (nur mit Bild)
var _left := 0.0
var _type_total := 1.0
var _submitted := false
var _typing_dirty := false
var _typing_timer := 0.0
var _characters: Dictionary = {}
var _scenery: Scenery
var _status_label: Label
var _alive_label: Label
var _title_label: Label
var _big_label: RichTextLabel
var _big_label_height := 96.0
var _hint_label: Label
var _time_bar: ProgressBar
var _umlauts: HBoxContainer
var _replay: Button
var _voice: AudioStreamPlayer

# Nur Testbots
var _bot_plan := ""
var _bot_timer := 0.0

@onready var _world: Node3D = $World
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_together = has_mutation(Rules.TOGETHER)
	_swabian = has_mutation(Rules.SWABIAN)
	_symbols = has_mutation(Rules.SYMBOLS_MODE)
	_symbol_rng.randomize()
	_use_language(GameManager.server_language)
	_order = p_players.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.round_seed
	for i in range(_order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var other := _order[i]
		_order[i] = _order[j]
		_order[j] = other
	if is_server():
		_rules = Rules.new(_order, _together)
	_practice = Practice.make(self, "spelling_bee")
	_practice.ended.connect(_on_practice_ended)
	if NetworkManager.is_dedicated_server():
		return
	_build_stage()
	_build_hud()


## Wörter und Aufnahmen der Serversprache. Hat sie keine, wird das Spiel gar nicht ausgelost; kommt es
## trotzdem dran (--minigame), ist es deutsch.
func _use_language(language: String) -> void:
	_german = language == Languages.ORIGINAL or not LanguageContent.available(language, info.id)
	var content := {} if _german else LanguageContent.read(language, info.id)
	_letters = content.get("letters", "")
	WordList.use(content.get("words", {}), _letters)
	WordAudio.use(WordAudio.PATH if _german else LanguageContent.path(language, "spelling_bee.bin"))


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_timer = Rules.START_DELAY


func on_player_left(id: int) -> void:
	_rules.remove(id)
	_on_left(id)
	rpc_clients(&"_rpc_left", id)
	_answers.erase(id)
	if not _server_state in [State.SHOW, State.TYPE]:
		return
	if _active.is_empty() or (_together and _rules.is_decided_early()):
		# Der Zug ist hinfällig, gleich weiter mit dem Nächsten
		_server_state = State.RESULT
		_timer = 0.3
	else:
		_resolve_if_complete()


func force_finish() -> void:
	_practice.stop(false)
	if _server_state != State.DONE:
		_game_over()
	finish(make_ranking(_rules.scores()))


func _process(delta: float) -> void:
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING:
		_server_tick(delta)
	if _big_label:
		_update_display(delta)
		_bot_tick(delta)
		_send_typing(delta)


# --- Server: Ablauf ----------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or is_finished():
		return
	match _server_state:
		State.WAITING, State.RESULT:
			_next_turn()
		State.SHOW:
			_server_state = State.TYPE
			_timer = _type_time(_word) + Rules.GRACE
		State.TYPE:
			_resolve()
		State.DONE:
			finish(make_ranking(_rules.scores()))


func _next_turn() -> void:
	if _server_state == State.WAITING and not _practice.running and _turn == 0 and _practice.wanted():
		_practice_turn()
		return
	if _practice.running: # Das Probewort ist durch
		_practice.stop()
		return
	if _rules.is_decided_early():
		_game_over()
		return
	var group: Array[int] = []
	while group.is_empty():
		if _groups.is_empty():
			if _rules.is_over():
				_game_over()
				return
			_rules.next_round()
			_groups = _rules.turn_groups()
		# Wer inzwischen weg ist, wird übersprungen
		group.assign((_groups.pop_front() as Array).filter(func(id: int) -> bool: return _rules.alive.has(id)))
	_send_turn({
		"turn": _turn + 1, "active": group, "word": _pick_word(_rules.level()),
		"round": _rules.round_no, "rounds": _rules.schedule.size(),
		"level": _rules.level(), "final": _rules.final_round(),
	})


## Probewort für alle zugleich, auf Deutsch mit großem Anfang: Genau daran scheitern Neulinge.
func _practice_turn() -> void:
	var word := _pick_word(1)
	for i in 30:
		if not _german or _symbols or word.left(1) != word.left(1).to_lower():
			break
		word = _pick_word(1)
	var seconds := Rules.LEAD + _speak_time(word) + _type_time(word) + PRACTICE_EXTRA + Rules.GRACE + PRACTICE_RESULT
	_practice.begin(seconds + 1.0) # die letzte Sekunde ist nur Reserve
	_send_turn({ "turn": _turn + 1, "active": _rules.alive.duplicate(), "word": word, "practice": true,
			"round": 0, "rounds": _rules.schedule.size(), "level": 1, "final": 0 })


func _pick_word(level: int) -> String:
	if _swabian:
		return WordList.pick_swabian(level)
	if _symbols:
		return Rules.symbol_salad(level, _symbol_rng, _rules.schedule[0])
	# Wird vorgelesen, keine Wörter mit 3 Buchstaben oder weniger (die Stimme spricht sie schlecht aus)
	return WordList.pick(level, WordList.MIN_SPOKEN_LENGTH if WordAudio.available() else 0)


func _send_turn(data: Dictionary) -> void:
	_answers.clear()
	_last_typing.clear()
	_server_state = State.SHOW
	_timer = Rules.LEAD + _speak_time(data["word"])
	_on_turn(data)
	_typing_from = Time.get_ticks_msec() + int(_timer * 1000.0)
	rpc_clients(&"_rpc_turn", data)


## Ein Spieler schickt sein Wort ab. entered: mit Enter, sonst war die Zeit um.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit(turn: int, text: String, entered := true) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if turn != _turn or not _active.has(id) or _answers.has(id):
		return
	if _server_state != State.TYPE and not (_server_state == State.SHOW and _heard_out()):
		return
	text = Rules.clean(text, _letters)
	var ms := Time.get_ticks_msec()
	if not entered and _last_typing.has(id) and _last_typing[id]["text"] == text:
		ms = _last_typing[id]["ms"] # fertig war er schon, als das Wort zuletzt so dastand
	_answers[id] = { "text": text, "ok": Rules.is_correct(text, _word, _german), "entered": entered, "ms": ms }
	if _together:
		_on_done(id)
		rpc_clients(&"_rpc_done", _turn, id)
	_resolve_if_complete()


## Ist das Vorlesen beim Tippenden zu Ende (bis auf EARLY)? _timer allein reicht nicht: Hängt der Server, verwirft Godot alles
## über 8 Physikschritte (0,13 s) und _timer geht nach, während der Spieler schon tippt. Dann zählt die Wanduhr.
func _heard_out() -> bool:
	return _timer < EARLY or Time.get_ticks_msec() > _typing_from - int(EARLY * 1000.0)


## Zwischenstand beim Tippen, nur für die Anzeige bei den anderen.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_typing(turn: int, text: String) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if turn != _turn or not _active.has(id) or _answers.has(id) or _server_state not in [State.SHOW, State.TYPE]:
		return
	text = Rules.clean(text, _letters)
	_last_typing[id] = { "text": text, "ms": Time.get_ticks_msec() }
	if not NetworkManager.allow_request(id, "spelling", TYPING_LIMIT_MS):
		return
	_on_typed(id, text)
	for peer in _typing_readers():
		if NetworkManager.is_peer_connected(peer):
			_rpc_typed.rpc_id(peer, turn, id, text)


## Wer darf mitlesen? Tippen alle zusammen, nur wer nicht mehr mitspielt; sonst alle, die
## nicht gerade selbst dran sind.
func _typing_readers() -> Array[int]:
	return GameManager.get_viewers().filter(func(id: int) -> bool:
		return not (_rules.alive if _together else _active).has(id))


func _resolve_if_complete() -> void:
	for id in _active:
		if not _answers.has(id):
			return
	_resolve()


func _resolve() -> void:
	var texts := {}
	for id: int in _answers:
		texts[id] = _answers[id]["text"]
	if _practice.running: # zählt nicht
		_server_state = State.RESULT
		_timer = PRACTICE_RESULT
		_on_result(texts, [])
		rpc_clients(&"_rpc_result", texts, [])
		return
	var out := _rules.losers(_active, _answers)
	for id in _active:
		var text: String = _answers[id]["text"] if _answers.has(id) else "(zu langsam)" # noloc
		NetworkManager.log_info("Spelling Bee: Runde %d, Stufe %d: %s soll „%s“ tippen: „%s“ – %s" % [
				_rules.round_no, _rules.level(), get_player_name(id), _word, text,
				"richtig" if not out.has(id) else "raus (als Letzter)" if _answers.has(id) and _answers[id]["ok"] else "raus"])
	for id in out:
		_rules.eliminate(id)
	_server_state = State.RESULT
	_timer = Rules.RESULT_OK if out.is_empty() else Rules.RESULT_OUT
	_on_result(texts, out)
	rpc_clients(&"_rpc_result", texts, out)


func _game_over() -> void:
	var winners := _rules.winners()
	var names := PackedStringArray()
	for id in winners:
		names.append(get_player_name(id))
	var text := winner_message([names[0]]) if names.size() == 1 else Loc.msg("Unentschieden!")
	if players.size() == 1:
		text = Loc.msg("Alle Runden geschafft!") if not _rules.alive.is_empty() else Loc.msg("Runde %d erreicht!", [_rules.round_no])
	elif names.size() > 1:
		text = Loc.msg("%s und %s gewinnen!", [Loc.list(names.slice(0, -1)), names[-1]])
	_server_state = State.DONE
	_timer = Rules.END_TIME
	NetworkManager.log_info("Spelling Bee: nach Runde %d: %s" % [_rules.round_no, Loc.german(text)])
	_on_game_over(text, winners)
	rpc_clients(&"_rpc_game_over", text, winners)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_turn(data: Dictionary) -> void:
	_on_turn(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_typed(turn: int, id: int, text: String) -> void:
	if turn == _turn and id != local_id():
		_on_typed(id, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_done(turn: int, id: int) -> void:
	if turn == _turn:
		_on_done(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_result(texts: Dictionary, out: Array) -> void:
	_on_result(texts, out)


@rpc("authority", "call_remote", "reliable")
func _rpc_left(id: int) -> void:
	_on_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_turn(data: Dictionary) -> void:
	_data = data
	_turn = data["turn"]
	_active.assign(data["active"])
	_word = data["word"]
	_typed.clear()
	_done.clear()
	_submitted = false
	_typing_dirty = false
	_bot_plan = ""
	if _big_label == null:
		return
	_state = State.LEAD
	_left = Rules.LEAD
	var status := tr("Runde %d von %d   ·   Stufe %d von %d") % [data["round"], data["rounds"], data["level"], Rules.LEVELS]
	if data["final"] > 0:
		status = tr("Schwierigste Stufe!   ·   Runde %d von %d") % [data["final"], Rules.FINAL_ROUNDS]
	var practice: bool = data.get("practice", false)
	_status_label.text = tr("Probezeichen" if _symbols else "Probewort") if practice else status
	var mine := _active.has(local_id())
	_title_label.text = "Du bist dran!" if mine else Loc.n("%s ist dran", "%s sind dran", _active.size()) % _names(_active)
	_title_label.add_theme_color_override("font_color", COLOR_GOLD if mine else Color.WHITE)
	_set_big("")
	_hint_label.text = ""
	if mine:
		_hint_label.text = _listen_hint()
	_time_bar.visible = false
	for id: int in _characters:
		if not _out.has(id):
			_place(id, not _together and not practice and _active.has(id))
	if _together or practice:
		_title_label.text = "Alle tippen!" if mine else "Die anderen tippen"
		_show_done()
	if mine:
		Sfx.play("frage", -10.0, 0.0, self)


## Worauf es gleich ankommt, während das Wort vorgelesen oder gezeigt wird.
func _listen_hint() -> String:
	if _symbols:
		return "Merk dir die Zeichen – jedes einzelne!" # loc
	if _german:
		return "Hör gut zu – Nomen schreibt man groß!" if _spoken(_word) else "Merk dir das Wort – auch Groß und klein!" # loc
	return "Hör gut zu – Groß und klein ist egal!" if _spoken(_word) else "Merk dir das Wort – Groß und klein ist egal!" # loc


func _on_typed(id: int, text: String) -> void:
	_typed[id] = text
	if _big_label and _state == State.TYPE and (id == _shown_player() or _watching_all()):
		_show_typed()


## Mutation: Jemand hat abgeschickt. Ob es richtig war, kommt erst mit dem Ergebnis.
func _on_done(id: int) -> void:
	_done[id] = true
	if _big_label:
		_show_done()


func _on_result(texts: Dictionary, out: Array) -> void:
	for id: int in out:
		_out[id] = true
	if _big_label == null:
		return
	_state = State.RESULT
	_time_bar.visible = false
	_umlauts.visible = false
	_replay.visible = false
	if _practice.running:
		_done.clear()
		_show_done()
		_show_practice_result(texts)
	elif _together:
		_done.clear()
		_show_done()
		_show_together_result(texts, out)
	elif _active.size() > 1:
		_show_together_result(texts, out)
	else:
		_show_result(texts, out)
	var first := true
	for other: int in _active:
		if _characters.has(other):
			if out.has(other):
				_drop(other, first)
				first = false
			elif not _practice.running or Rules.is_correct(texts.get(other, ""), _word, _german):
				_characters[other].anim = "cheer"
				_scenery.cheer((_characters[other] as Character).global_position)
	if not out.is_empty():
		_scenery.startle()
	_refresh_alive()


## Probewort vorbei (auch mittendrin, wenn nur einer übrig bleibt): Tafel leer, dann der erste echte Zug.
func _on_practice_ended(real: bool) -> void:
	if not real:
		return
	_server_state = State.WAITING
	_timer = Practice.GO_TIME
	_state = State.WAITING
	_active.clear()
	_answers.clear()
	_typed.clear()
	if _big_label == null:
		return
	_time_bar.visible = false
	_umlauts.visible = false
	_replay.visible = false
	_status_label.text = ""
	_title_label.text = "Gleich geht's los …"
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	_hint_label.text = ""
	_set_big("")
	for id: int in _characters:
		_characters[id].anim = "idle"


## Probewort: Jeder sieht nur, wie es bei ihm war.
func _show_practice_result(texts: Dictionary) -> void:
	var me := local_id()
	_title_label.text = ""
	_hint_label.text = _solution() # nicht in der Titelschrift: Dort sieht man Groß und klein nicht
	if not _active.has(me):
		_set_big("")
		return
	var text: String = texts.get(me, "")
	_set_big(_marked(text, _word) if text != "" else tr("[color=#%s]Zu langsam![/color]") % COLOR_BAD.to_html(false))
	if Rules.is_correct(text, _word, _german):
		var next := "Richtig! Gleich fliegt auch der Langsamste." if _together else "Richtig! Gleich tippt ihr nacheinander." # loc
		if players.size() == 1:
			next = "Richtig! So geht es weiter." # loc
		_practice.verdict(true, next, PRACTICE_RESULT)
	elif _german and Rules.is_case_error(text, _word):
		_practice.verdict(false, "Groß und klein zählt! Ab gleich bist du damit raus.", PRACTICE_RESULT) # loc
	else:
		_practice.verdict(false, "Ab gleich bist du mit einem Fehler raus.", PRACTICE_RESULT) # loc


func _show_result(texts: Dictionary, out: Array) -> void:
	var id := _shown_player()
	var lost := out.has(id)
	if texts.has(id):
		_typed[id] = texts[id]
		_set_big(_marked(texts[id], _word))
	else:
		_set_big(tr("[color=#%s]Zu langsam![/color]") % COLOR_BAD.to_html(false))
	if lost:
		_hint_label.text = _correction(texts.get(id, ""))
		_title_label.text = "Du bist raus!" if id == local_id() else tr("%s ist raus!") % _names(out)
		Sfx.play("falsch", -10.0, 0.0, self)
	else:
		_hint_label.text = "Richtig!"
		Sfx.play("richtig", -12.0, 0.0, self)


func _show_together_result(texts: Dictionary, out: Array) -> void:
	for id: int in texts:
		_typed[id] = texts[id]
	var me := local_id()
	if out.is_empty():
		_title_label.text = "Niemand ist raus!" if _together else "Beide richtig!"
	elif out.has(me):
		_title_label.text = "Du bist raus!"
	elif out.size() > 3:
		_title_label.text = tr("%d Spieler sind raus!") % out.size()
	else:
		_title_label.text = Loc.n("%s ist raus!", "%s sind raus!", out.size()) % _names(out)
	if _watching_all():
		_show_table(true)
		_hint_label.text = _solution()
	elif not texts.has(me):
		_set_big(tr("[color=#%s]Zu langsam![/color]") % COLOR_BAD.to_html(false))
		_hint_label.text = _correction("")
	else:
		_set_big(_marked(texts[me], _word))
		if not Rules.is_correct(texts[me], _word, _german):
			_hint_label.text = _correction(texts[me])
		elif out.has(me):
			_hint_label.text = "Richtig, aber du warst am langsamsten!"
		elif _together and out.is_empty() and _active.size() > 1:
			_hint_label.text = "Richtig! Die Letzten waren gleichzeitig fertig."
		else:
			_hint_label.text = "Richtig!"
	var bad := out.has(me) if _active.has(me) else not out.is_empty()
	Sfx.play("falsch" if bad else "richtig", -10.0 if bad else -12.0, 0.0, self)


func _on_left(id: int) -> void:
	_out[id] = true
	_active.erase(id)
	_done.erase(id)
	if _characters.has(id):
		_characters[id].queue_free()
		_characters.erase(id)
	if _big_label:
		_refresh_alive()
		if _together:
			_show_done()
		if _active.is_empty() and _state in [State.LEAD, State.SHOW, State.TYPE]:
			_state = State.RESULT
			_time_bar.visible = false
			_set_big("")
			_hint_label.text = ""
			_title_label.text = tr("%s ist weg") % get_player_name(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	if _big_label == null:
		return
	_umlauts.visible = false
	_replay.visible = false
	_time_bar.visible = false
	_status_label.text = ""
	_title_label.text = ""
	_hint_label.text = ""
	_set_big("[color=#%s]%s[/color]" % [COLOR_GOLD.to_html(false), _plain(Loc.render(text))], 38)
	Sfx.play("gong", -10.0, 0.0, self)
	for id: int in _characters:
		if winners.has(id):
			_characters[id].anim = "cheer"
			_scenery.cheer((_characters[id] as Character).global_position)


# --- Eingabe -----------------------------------------------------------------------
# Kein Eingabefeld, nur einzelne Tasten: So gibt es kein Einfügen aus der Zwischenablage.

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not _can_type():
		return
	# Strg+V und Ähnliches nicht als Buchstaben nehmen. AltGr meldet Windows als Strg+Alt.
	if key.meta_pressed or (key.ctrl_pressed and not key.alt_pressed):
		return
	if key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if not key.echo:
			_submit()
	elif key.keycode == KEY_SPACE: # Wörter haben kein Leerzeichen, die Taste ist frei
		if not key.echo:
			_say_word()
	elif key.keycode == KEY_BACKSPACE:
		_erase_letter()
	elif key.unicode != 0 and Rules.is_letter(String.chr(key.unicode), _letters):
		if not key.echo:
			_type_letter(String.chr(key.unicode))
	else:
		return
	get_viewport().set_input_as_handled()


## Kann der lokale Spieler gerade tippen?
func _can_type() -> bool:
	return _state == State.TYPE and not _submitted and _active.has(local_id()) and not GameManager.local_menu_open


func _my_text() -> String:
	return _typed.get(local_id(), "")


func _type_letter(letter: String) -> void:
	if not _can_type() or _my_text().length() >= Rules.MAX_LETTERS:
		return
	_typing_dirty = true
	Sfx.play("druck", -16.0, 0.04, self)
	_on_typed(local_id(), _my_text() + letter)


func _erase_letter() -> void:
	if not _can_type() or _my_text() == "":
		return
	_typing_dirty = true
	Sfx.play("druck", -18.0, 0.04, self, 0.8)
	_on_typed(local_id(), _my_text().left(-1))


func _submit(entered := true) -> void:
	if _submitted or not _active.has(local_id()) or _my_text() == "":
		return
	_submitted = true
	_umlauts.visible = false
	_replay.visible = false
	Sfx.play("einloggen", -14.0, 0.0, self)
	if _active.size() > 1:
		_hint_label.text = "Fertig! Warte auf die anderen …"
	rpc_server(&"_rpc_submit", _turn, _my_text(), entered)


func _send_typing(delta: float) -> void:
	_typing_timer -= delta
	if _typing_dirty and not _submitted and _typing_timer <= 0.0:
		_typing_dirty = false
		_typing_timer = TYPING_INTERVAL
		rpc_server(&"_rpc_typing", _turn, _my_text())


# --- Testbots (--bot) ----------------------------------------------------------------

## Legt fest, was der Bot gleich tippt: meistens das richtige Wort, sonst mit einem Fehler.
## --bot-fehler N: so viel Prozent der Wörter sind falsch (Standard 20 bei mittel; die Stärke
## --bot-staerke skaliert den Standard, ein ausdrückliches --bot-fehler gilt unverändert).
func _plan_bot() -> void:
	_bot_plan = _word
	_bot_timer = BotLevel.reaction(randf_range(0.3, 0.7))
	var error_percent := CmdLine.get_value("bot-fehler", "").to_float() if CmdLine.has_flag("bot-fehler") \
			else BotLevel.miss_percent(20.0)
	if randf() * 100.0 >= error_percent:
		return
	var at := randi() % _word.length()
	match randi() % (4 if _german and not _symbols else 3):
		3: # falsche Groß-/Kleinschreibung am Anfang
			var first := _word.left(1)
			first = first.to_lower() if first != first.to_lower() else first.to_upper()
			_bot_plan = first + _word.substr(1)
		0: # ein Buchstabe fehlt
			_bot_plan = _word.erase(at)
		1: # ein falscher Buchstabe
			_bot_plan = _word.left(at) + ("q" if Rules.fold(_word[at]) != "q" else "x") + _word.substr(at + 1)
		2: # zu langsam: tippt gar nichts
			_bot_plan = ""


func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or _bot_plan == "" or not _can_type():
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = randf_range(0.06, 0.16) * BotLevel.REACTION[BotLevel.level()]
	if _my_text().length() < _bot_plan.length():
		_type_letter(_bot_plan[_my_text().length()])
	else:
		_submit()


# --- Sprachausgabe -----------------------------------------------------------------

## Zeit vom Beginn des Vorlesens bis zum Tippen. Ohne Clip wird das Wort wie früher kurz gezeigt.
func _type_time(word: String) -> float:
	return Rules.type_time(word) * (Rules.SYMBOLS_TYPE_FACTOR if _symbols else 1.0) + (PRACTICE_EXTRA if _practice.running else 0.0)


func _speak_time(word: String) -> float:
	if _symbols: # Zeichensalat kann man nicht vorlesen
		return Rules.show_time(word) + Rules.SYMBOLS_EXTRA_SHOW
	if _swabian: # gezeigt, nicht vorgelesen (keine feste Aussprache und Schreibung)
		return Rules.show_time(word) + Rules.SWABIAN_EXTRA_SHOW
	return WordAudio.speak_time(word) if WordAudio.has(word) else Rules.show_time(word)


## Wird das Wort vorgelesen (sonst kurz gezeigt)?
func _spoken(word: String) -> bool:
	return not _swabian and not _symbols and WordAudio.has(word)


## Das Wort (noch einmal) vorlesen. Läuft nur mit Bild und Ton, nicht auf dem Server ohne Anzeige.
func _say_word() -> void:
	if _voice == null or _word == "" or not _spoken(_word):
		return
	var stream := WordAudio.stream_for(_word)
	if stream == null:
		return
	_voice.stream = stream
	_voice.play()


# --- Anzeige -----------------------------------------------------------------------

func _update_display(delta: float) -> void:
	if not _state in [State.LEAD, State.SHOW, State.TYPE]:
		return
	var before := _left
	_left -= delta
	match _state:
		State.LEAD:
			if _left <= 0.0:
				_state = State.SHOW
				_left = _speak_time(_word)
				if _spoken(_word):
					_set_big(tr("[color=#%s]Hör zu …[/color]") % COLOR_GOLD.to_html(false))
					_say_word()
				elif _swabian: # Schwäbisch: Wort zeigen, darunter klein die Bedeutung
					var meaning := WordList.meaning(_word)
					_set_big("[color=#%s]%s[/color]%s" % [COLOR_GOLD.to_html(false), _word,
							"\n[font_size=28](%s)[/font_size]" % meaning if meaning != "" else ""])
				else: # keine Sprachausgabe da: das Wort kurz zeigen
					_set_big("[color=#%s]%s[/color]" % [COLOR_GOLD.to_html(false), _literal(_word)])
		State.SHOW:
			if _left <= 0.0:
				_begin_typing()
		State.TYPE:
			_time_bar.value = maxf(0.0, _left / _type_total)
			if _can_type():
				Sfx.countdown(before, _left, self, 3)
			if _left <= 0.0 and not _submitted:
				_submit(false) # Was jetzt dasteht, zählt


func _begin_typing() -> void:
	_state = State.TYPE
	_type_total = _type_time(_word)
	_left = _type_total
	_time_bar.value = 1.0
	_time_bar.visible = true
	var mine := _active.has(local_id())
	_umlauts.visible = mine
	_replay.visible = mine and _spoken(_word)
	_hint_label.text = "Schau zu, was passiert …"
	if mine:
		_hint_label.text = "Tipp die Zeichen, dann Enter" if _symbols else "Tipp das Wort, dann Enter"
	if mine and _together and _active.size() > 1 and not _practice.running:
		_hint_label.text = "Schnell tippen, dann Enter – der Langsamste fliegt!"
	if mine and CmdLine.has_flag("bot"):
		_plan_bot()
	_show_typed()


## Wessen Text steht auf der Tafel?
func _shown_player() -> int:
	if _active.has(local_id()):
		return local_id()
	return _active[0] if not _active.is_empty() else -1


## Schaut der lokale Spieler zu, während mehrere zusammen tippen?
func _watching_all() -> bool:
	return (_together or _active.size() > 1) and not _active.has(local_id())


func _show_typed() -> void:
	if _watching_all():
		_show_table(false)
		return
	_set_big("%s[color=#888888]_[/color]" % _literal(_typed.get(_shown_player(), "")))


## Text groß auf die Tafel (BBCode).
func _set_big(bbcode: String, font_size := 52) -> void:
	_big_label.add_theme_font_size_override("normal_font_size", font_size)
	_big_label.text = "[center]%s[/center]" % bbcode


## Was alle tippen, auf die Tafel: klein, ein einzelnes Paar groß.
func _show_table(marked: bool) -> void:
	_set_big(_typing_table(marked), 16 if _together else 30)


## Was alle gerade tippen bzw. getippt haben, zwei nebeneinander (viele: drei, ein Paar:
## untereinander).
func _typing_table(marked: bool) -> String:
	var cells := ""
	for id in _active:
		var text: String = _typed.get(id, "")
		cells += "[cell expand=1]%s:  %s[/cell]" % [_plain(get_player_name(id).left(12)), _marked(text, _word) if marked else _literal(text)]
	var columns := 1 if not _together else (2 if _active.size() <= 8 else 3)
	return "[table=%d]%s[/table]" % [columns, cells]


## Über den Köpfen: wer schon fertig ist (nur mit _together).
func _show_done() -> void:
	for id: int in _characters:
		_characters[id].set_display_name(get_player_name(id) + ("\n" + tr("fertig") if _done.has(id) else ""))


## Getipptes Wort: richtige Buchstaben grün, falsche rot.
func _marked(text: String, word: String) -> String:
	var result := ""
	for i in text.length():
		var ok := i < word.length() and Rules.is_correct(text[i], word[i], _german)
		result += "[color=#%s]%s[/color]" % [(COLOR_GOOD if ok else COLOR_BAD).to_html(false), _literal(text[i])]
	return result


## Hinweis nach einer falschen Antwort, mit Extra-Satz, wenn nur Groß/klein falsch war.
func _correction(typed: String) -> String:
	if _german and Rules.is_case_error(typed, _word):
		return tr("Richtig wäre:  %s   (Groß/klein zählt!)") % _word
	return (tr("Richtig wäre:  %s", "Zeichen") if _symbols else tr("Richtig wäre:  %s")) % _word


## Auflösung für alle, die nicht selbst falsch lagen.
func _solution() -> String:
	return (tr("Die Zeichen waren:  %s") if _symbols else tr("Das Wort war:  %s")) % _word


## Getipptes und Zeichensalat genau so zeigen, wie es dasteht: Eine eckige Klammer ist hier kein BBCode.
func _literal(text: String) -> String:
	return text.replace("[", "[lb]")


## Eckige Klammern entschärfen, damit kein Name BBCode einschleust.
func _plain(text: String) -> String:
	return text.replace("[", "(").replace("]", ")")


func _names(ids: Array) -> String:
	return ", ".join(ids.map(func(id: int) -> String: return get_player_name(id)))


func _refresh_alive() -> void:
	var count := 0
	for id in players:
		count += int(not _out.has(id))
	_alive_label.text = tr("Noch dabei: %d von %d") % [count, players.size()]


func _build_hud() -> void:
	_status_label = _label(22, Color(1, 1, 1, 0.9))
	PartyTheme.make_title(_status_label, 20, Color.WHITE)
	_status_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status_label.offset_top = 12
	_status_label.offset_bottom = 44
	_hud.add_child(_status_label)
	_alive_label = _label(20, Color(1.0, 0.92, 0.7))
	_alive_label.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.85), Color(PartyTheme.VIOLET, 0.5), 1, 10, 12.0, 2.0))
	_alive_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_alive_label.offset_left = -236
	_alive_label.offset_right = -16
	_alive_label.offset_top = 12
	_alive_label.offset_bottom = 44
	_hud.add_child(_alive_label)

	# Schultafel
	var board := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.2, 0.15, 0.94)
	style.border_color = Color(0.86, 0.58, 0.2)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 7)
	style.set_border_width_all(8)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(18)
	board.add_theme_stylebox_override("panel", style)
	board.anchor_left = 0.5
	board.anchor_right = 0.5
	board.offset_left = -450
	board.offset_right = 450
	board.offset_top = 56
	board.offset_bottom = 320
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _together:
		_big_label_height = 112.0 # Platz für vier Zeilen beim Zuschauen
	elif _swabian:
		_big_label_height = 118.0 # unter dem Wort steht klein die Bedeutung
	_hud.add_child(board)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(box)
	_title_label = _label(28, Color.WHITE)
	PartyTheme.make_title(_title_label, 30, Color.WHITE)
	_title_label.text = "Gleich geht's los …"
	_title_label.clip_text = true
	box.add_child(_title_label)
	# Das Wort bleibt in der normalen Schrift: In der Titelschrift sehen Groß- und Kleinbuchstaben gleich aus
	_big_label = RichTextLabel.new()
	_big_label.bbcode_enabled = true
	_big_label.scroll_active = false
	_big_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_big_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_big_label.custom_minimum_size = Vector2(0, _big_label_height)
	_big_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_big_label)
	_hint_label = _label(22, Color(0.85, 0.95, 0.88))
	box.add_child(_hint_label)
	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.max_value = 1.0
	_time_bar.step = 0.0
	_time_bar.custom_minimum_size = Vector2(0, 14)
	_time_bar.add_theme_stylebox_override("fill", PartyTheme.box(PartyTheme.GOLD, PartyTheme.GOLD.lightened(0.4), 1, 7))
	_time_bar.add_theme_stylebox_override("background", PartyTheme.box(Color(0.04, 0.1, 0.08), Color(0.3, 0.45, 0.36), 1, 7))
	_time_bar.visible = false
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_time_bar)

	# Für Tastaturen ohne Umlaute bzw. ohne die Buchstaben der Serversprache (Englisch hat keine)
	_umlauts = HBoxContainer.new()
	_umlauts.anchor_left = 0.5
	_umlauts.anchor_right = 0.5
	_umlauts.offset_left = -200
	_umlauts.offset_right = 200
	_umlauts.offset_top = 330
	_umlauts.offset_bottom = 370
	_umlauts.alignment = BoxContainer.ALIGNMENT_CENTER
	_umlauts.visible = false
	_hud.add_child(_umlauts)
	var letters := "äöüßÄÖÜ" if _german else _letters
	if _symbols: # Zeichensalat hat keine Buchstaben
		letters = ""
	for letter: String in letters:
		var button := Button.new()
		button.text = letter
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(44, 36)
		button.pressed.connect(_type_letter.bind(letter))
		_umlauts.add_child(button)
	_replay = Button.new()
	_replay.text = "Nochmal hören  (Leertaste)"
	_replay.focus_mode = Control.FOCUS_NONE
	_replay.anchor_left = 0.5
	_replay.anchor_right = 0.5
	_replay.offset_left = -130
	_replay.offset_right = 130
	_replay.offset_top = 378
	_replay.offset_bottom = 414
	_replay.visible = false
	_replay.pressed.connect(_say_word)
	_hud.add_child(_replay)
	_voice = AudioStreamPlayer.new()
	_voice.bus = Sfx.BUS
	_voice.volume_db = 2.0
	add_child(_voice)
	_refresh_alive()


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# --- Bühne ---------------------------------------------------------------------------

func _build_stage() -> void:
	_scenery = Scenery.new()
	_world.add_child(_scenery)
	_scenery.build(self, SPOT)
	# Bänke an den Seiten für alle, die raus sind
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var seat := _seat(row * _bench_seats() + (_bench_seats() * 2 if side > 0.0 else 0))
			_scenery.bench(Vector3(1.2 * _bench_seats(), 0.42, 0.5),
					Vector3(seat.x + side * 0.6 * (_bench_seats() - 1), seat.y, seat.z))
	for i in _order.size():
		var character: Character = CharacterScene.instantiate()
		character.position = _home(i)
		character.rotation.y = PI # zum Publikum
		_world.add_child(character)
		character.setup_for_player(_order[i])
		_characters[_order[i]] = character
	var camera := Camera3D.new()
	camera.fov = 50.0
	_world.add_child(camera)
	camera.position = Vector3(0, 3.4, 12)
	camera.look_at(Vector3(0, 3.0, 0))
	camera.make_current()


## Platz in der Reihe, in der Reihenfolge, in der getippt wird.
func _home(index: int) -> Vector3:
	# Viele stehen enger, sonst ragt die Reihe in die Bänke
	var gap := 1.2 if _order.size() <= 8 else 0.9
	return Vector3((index - (_order.size() - 1) / 2.0) * gap, 0, -0.8)


## Plätze je Bank
func _bench_seats() -> int:
	return 2 if _order.size() <= 8 else 3


## Platz auf der Bank: links und rechts je zwei Reihen hintereinander.
func _seat(index: int) -> Vector3:
	var seats := _bench_seats()
	var side := -1.0 if index < seats * 2 else 1.0
	var row := index % (seats * 2) / seats
	return Vector3(side * (5.7 + 1.2 * (index % seats) + 0.4 * row), 0.1 + 0.5 * row, 0.6 - 1.3 * row)


## Figur ans Mikrofon oder zurück in die Reihe.
func _place(id: int, at_spot: bool) -> void:
	var character: Character = _characters[id]
	character.anim = "idle"
	var goal := _home(_order.find(id))
	if at_spot:
		goal = SPOT + Vector3((_active.find(id) - (_active.size() - 1) / 2.0) * 1.2, 0, 0)
	if not character.position.is_equal_approx(goal):
		create_tween().tween_property(character, "position", goal, 0.25)


## Ausgeschieden: fällt durch den Bühnenboden und sitzt danach auf der Bank.
func _drop(id: int, with_sound := true) -> void:
	var character: Character = _characters[id]
	character.anim = "fall"
	if with_sound: # fallen mehrere zugleich, nur einmal
		Sfx.play("runter", -12.0, 0.0, self)
	var tween := character.create_tween()
	tween.tween_property(character, "position:y", -3.5, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		character.position = _seat(_order.find(id)) + Vector3(0, 0.1, 0.1)
		character.anim = "sit")
