extends Minigame
## Mongo Date: Jeder Spieler hat gleichzeitig sein eigenes Date mit einer seltsamen Gestalt
## (ein Toaster, eine Taube mit Lebenskrise …), jeder mit einer anderen. Im Stil einer Visual
## Novel stellt die Figur QUESTIONS_PER_DATE Fragen mit je vier Antworten. Jede Antwort bringt
## feste Herzen (3 beste, 2 gute, 1 mittlere, 0 Troll-Antwort). Die meisten Herzen gewinnen.
##
## Alle Fragen laufen im Gleichtakt: Frage (ANSWER_TIME), dann Reaktion (REACTION_TIME).
## Welche Figur, welche Fragen und welche Reihenfolge der Antworten jeder bekommt, folgt aus der
## Saat der Runde (dates.gd, make_plan) und ist auf allen Rechnern gleich. Clients schicken nur
## die Nummer der angeklickten Antwort; die Herzen rechnet allein der Server aus.
##
## Die Date-Texte liest jeder in seiner Sprache (_text, locale/<Kennung>/content/mongo_date.json), sonst in der
## Serversprache, sonst deutsch. Der Plan enthält immer die deutschen Texte, übersetzt wird erst beim Anzeigen.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const DateBook := preload("res://minigames/mongo_date/dates.gd")
const DateFigure := preload("res://minigames/mongo_date/date_figure.gd")
const Scenery := preload("res://minigames/mongo_date/dachterrasse.gd")
const DateHud := preload("res://minigames/mongo_date/date_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const CmdLine := preload("res://core/cmdline.gd")

const GREETING_TIME := 6.0
const ANSWER_TIME := 15.0
const REACTION_TIME := 6.0
const FAREWELL_TIME := 6.0
## Sind alle fertig, geht es nach so vielen Sekunden weiter.
const HURRY_TIME := 0.8
## Abstand der Tische nebeneinander.
const BOOTH_SPACING := 8.0
## Wo die Figur und der Sessel des Spielers am Tisch stehen.
const DATE_POS := Vector3(0, 0, -1.0)
const CHAIR_POS := Vector3(0, 0, 1.05)
## Kamera über der Schulter der eigenen Figur, Blick auf das Date.
const CAMERA_POS := Vector3(1.55, 1.95, 2.9)
const CAMERA_TARGET := Vector3(-0.25, 0.95, -0.9)
const CONTENT := "mongo_date" # noloc
const SILENCE := "… Hallo? Bist du eingeschlafen?" # loc

enum State { WAITING, GREETING, QUESTION, REACTION, FAREWELL, DONE }

@onready var _booths_root: Node3D = $Booths
@onready var _camera: Camera3D = $Camera
@onready var _hud_layer: CanvasLayer = $HUD

var _hud: Control
var _scenery: Scenery
var _state := State.WAITING
## Peer-ID -> Plan (siehe DateBook.make_plan)
var _plan: Dictionary = {}
## Peer-ID -> { "root", "figure", "character", "status" }
var _booths: Dictionary = {}
## Peer-ID -> gesammelte Herzen (Server: maßgeblich, Clients: zuletzt gemeldet)
var _hearts: Dictionary = {}
## Noch verbunden und dabei.
var _active: Array[int] = []
## Nummer der aktuellen Frage (ab 0).
var _number := -1
var _time_left := 0.0
var _time_total := 0.0
## Wessen Date gerade zu sehen ist (eigenes; Zuschauer: das des Führenden).
var _view_id := -1
var _own_choice := -1
var _answered: Array[int] = []
## Letzte Auflösung (Peer-ID -> angeklickte Antwort / Herzen der Frage).
var _last_choices: Dictionary = {}
var _last_points: Dictionary = {}
var _winners: Array = []

# Nur Server
var _timer := 0.0
var _choices: Dictionary = {} # Peer-ID -> angezeigte Antwort (0-3)

# Nur Testbots
var _bot_timer := -1.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_plan = DateBook.make_plan(p_players, GameManager.round_seed)
	_active = p_players.duplicate()
	for id in p_players:
		_hearts[id] = 0
	_hud = DateHud.new()
	_hud_layer.add_child(_hud)
	_hud.choice_made.connect(_choose)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_build_booths()
	_view_id = local_id() if is_participant() else _leader()
	_place_camera()
	_update_scores()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_on_greeting()
	if _plan.has(local_id()):
		NetworkManager.log_info("Mongo Date: Begrüßung „%s“" % _text(DateBook.get_date(_plan[local_id()]["date"])["greeting"]))
	if is_server():
		_timer = GREETING_TIME


func on_player_left(id: int) -> void:
	_active.erase(id)
	_choices.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _state == State.QUESTION:
		_hurry_if_all_answered()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hud != null:
		for id: int in _booths:
			_booths[id]["name_tag"].text = _text(DateBook.get_date(_plan[id]["date"])["name"])
		_show_view()


func force_finish() -> void:
	finish(make_ranking(_hearts))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _state == State.QUESTION:
		_time_left = maxf(0.0, _time_left - delta)
		if _active.has(local_id()) and _own_choice < 0:
			Sfx.countdown(_time_left + delta, _time_left, self)
		_bot_tick(delta)
	elif _state != State.DONE:
		_time_left = maxf(0.0, _time_left - delta)
	_hud.set_time(_time_left, _time_total if _state == State.QUESTION else 0.0)
	if not is_participant() and _view_id >= 0:
		show_spectating(_view_id)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE:
		_timer -= delta
		if _timer <= 0.0:
			_server_next_step()


# --- Server: Ablauf ----------------------------------------------------------------

func _server_next_step() -> void:
	match _state:
		State.GREETING:
			_ask(0)
		State.QUESTION:
			_reveal()
		State.REACTION:
			if _number + 1 < DateBook.QUESTIONS_PER_DATE:
				_ask(_number + 1)
			else:
				_farewell()
		State.FAREWELL:
			_state = State.DONE
			finish(make_ranking(_hearts))


func _ask(number: int) -> void:
	_choices.clear()
	_timer = ANSWER_TIME
	_on_question(number)
	rpc_clients(&"_rpc_question", number)


## Client -> Server: angeklickte Antwort (0-3) zur Frage number.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_choose(number: int, shown: int) -> void:
	if not is_server():
		return
	_server_choose(get_sender_id(), number, shown)


func _server_choose(id: int, number: int, shown: int) -> void:
	if _state != State.QUESTION or number != _number or not _active.has(id) or _choices.has(id) \
			or shown < 0 or shown > 3:
		return
	_choices[id] = shown
	_on_answered(id)
	rpc_clients(&"_rpc_answered", id)
	_hurry_if_all_answered()


func _hurry_if_all_answered() -> void:
	for id in _active:
		if not _choices.has(id):
			return
	_timer = minf(_timer, HURRY_TIME)


func _reveal() -> void:
	var points := {}
	for id in _active:
		var gained := DateBook.points_for(_plan[id], _number, _choices[id]) if _choices.has(id) else 0
		points[id] = gained
		_hearts[id] += gained
	var result := { "number": _number, "choices": _choices.duplicate(), "points": points, "hearts": _hearts.duplicate() }
	_timer = REACTION_TIME
	_on_reveal(result)
	rpc_clients(&"_rpc_reveal", result)


func _farewell() -> void:
	var best := -1
	for id in _active:
		best = maxi(best, _hearts[id])
	var winners: Array = _active.filter(func(id: int) -> bool: return _hearts[id] == best)
	var names: Array = winners.map(get_player_name)
	var text := {}
	if names.size() == 1:
		text = Loc.msg("%s hat das beste Date!", names)
	elif names.size() > 1:
		text = Loc.msg("%s hatten die besten Dates!", [Loc.list(names, " & ")])
	_timer = FAREWELL_TIME
	_on_farewell(text, winners, _hearts.duplicate())
	rpc_clients(&"_rpc_farewell", text, winners, _hearts.duplicate())


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_question(number: int) -> void:
	_on_question(number)


@rpc("authority", "call_remote", "reliable")
func _rpc_answered(id: int) -> void:
	_on_answered(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(result: Dictionary) -> void:
	_on_reveal(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_farewell(text: Variant, winners: Array, hearts: Dictionary) -> void:
	_on_farewell(text, winners, hearts)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_active.erase(id)
	_on_player_left(id)


func _on_greeting() -> void:
	_state = State.GREETING
	_time_left = GREETING_TIME
	_show_view()
	Sfx.play("frage", -12.0, 0.0, self)


func _on_question(number: int) -> void:
	_state = State.QUESTION
	_number = number
	_time_left = ANSWER_TIME
	_time_total = ANSWER_TIME
	_own_choice = -1
	_answered.clear()
	_last_choices.clear()
	_last_points.clear()
	for id: int in _booths:
		var booth: Dictionary = _booths[id]
		booth["figure"].calm()
		if booth["character"].anim != "fall":
			booth["character"].anim = "sit"
		_set_status(id, "…")
	_show_view()
	Sfx.play("frage", -14.0, 0.0, self)
	if _active.has(local_id()) and CmdLine.has_flag("bot"):
		_bot_timer = randf_range(1.5, 5.0)


func _on_answered(id: int) -> void:
	if not _answered.has(id):
		_answered.append(id)
	if id != local_id():
		Sfx.play("antwort", -22.0, 0.0, self)
	_set_status(id, "fertig")


func _on_reveal(result: Dictionary) -> void:
	_state = State.REACTION
	_bot_timer = -1.0
	_time_left = REACTION_TIME
	_last_choices = result["choices"]
	_last_points = result["points"]
	_hearts = result["hearts"]
	for id: int in _last_points:
		if not _booths.has(id):
			continue
		var gained: int = _last_points[id]
		var booth: Dictionary = _booths[id]
		booth["figure"].react(gained)
		_scenery.react(id, gained)
		booth["character"].anim = "cheer" if gained >= 3 else "sit"
		_set_status(id, "+%d ♥" % gained)
	if _last_points.has(local_id()):
		var own: int = _last_points[local_id()]
		if _last_choices.has(local_id()):
			NetworkManager.log_info("Mongo Date: Antwort auf Frage %d: +%d Herzen" % [_number + 1, own])
		Sfx.play("richtig" if own >= 2 else "falsch", -11.0 if own >= 2 else -18.0, 0.0, self)
	if not is_participant():
		_view_id = _leader()
		_place_camera()
	_update_scores()
	_show_view()


func _on_farewell(text: Variant, winners: Array, hearts: Dictionary) -> void:
	_state = State.FAREWELL
	_bot_timer = -1.0
	_time_left = FAREWELL_TIME
	_hearts = hearts
	_winners = winners
	for id: int in _booths:
		var booth: Dictionary = _booths[id]
		var won := winners.has(id)
		booth["figure"].react(3 if won else 1)
		if won:
			_scenery.celebrate(id)
		if booth["character"].anim != "fall":
			booth["character"].anim = "cheer" if won else "sit"
		_set_status(id, "♥ %d" % _hearts.get(id, 0))
	if not is_participant():
		_view_id = _leader()
		_place_camera()
	_update_scores()
	_show_view()
	if _booths.has(_view_id): # dort steht jetzt die Siegerzeile; Name und Herzen zeigt die Anzeige auch
		_booths[_view_id]["name_tag"].hide()
		_booths[_view_id]["status"].hide()
	_hud.show_big(Loc.render(text))
	Sfx.play("gong", -10.0, 0.0, self)


func _on_player_left(id: int) -> void:
	_answered.erase(id)
	if _booths.has(id):
		var booth: Dictionary = _booths[id]
		booth["character"].anim = "fall"
		_set_status(id, "weg")
	if id == _view_id and not is_participant():
		_view_id = _leader()
		_place_camera()
		_show_view()
	_update_scores()


# --- Antworten (lokal) -------------------------------------------------------------

func _choose(index: int) -> void:
	if _state != State.QUESTION or _own_choice >= 0 or not _active.has(local_id()) or index < 0 or index > 3:
		return
	_own_choice = index
	_hud.mark_chosen(index)
	Sfx.play("einloggen", -12.0, 0.0, self)
	rpc_server(&"_rpc_choose", _number, index)


## Nur Testbots (--bot): nach kurzer Zeit irgendeine Antwort.
func _bot_tick(delta: float) -> void:
	if _bot_timer < 0.0:
		return
	_bot_timer -= delta
	if _bot_timer < 0.0:
		_choose(randi() % 4)


# --- Darstellung -------------------------------------------------------------------

## Ein Text aus dates.gd in der Sprache dieses Rechners.
func _text(german: String) -> String:
	return LanguageContent.text(CONTENT, german, GameManager.server_language)


func _note() -> String:
	return Keybinds.fill(tr(PadPlay.text("Klick die Antwort an, die ihr am besten gefällt."))) if _view_id == local_id() else tr("Du schaust zu.")


## Anderes Eingabegerät (pad_play.gd)
func refill_keys() -> void:
	if _hud and _state == State.QUESTION and _own_choice < 0:
		_hud.set_note(_note())


## Zeigt im Textfeld, was beim gerade sichtbaren Date passiert.
func _show_view() -> void:
	if not _plan.has(_view_id):
		_hud.set_speaker("", "", Color.WHITE)
		_hud.show_line(tr("Alle Dates sind vorbei."))
		return
	var entry: Dictionary = _plan[_view_id]
	var date: Dictionary = DateBook.get_date(entry["date"])
	var own := _view_id == local_id()
	var date_name := _text(date["name"])
	_hud.set_speaker(date_name, _text(date["title"]), Color.html(date["color"]))
	var whose := tr("Dein Date") if own else tr("Date von %s") % get_player_name(_view_id)
	match _state:
		State.GREETING, State.WAITING:
			_hud.set_info(tr("%s mit %s") % [whose, date_name])
			_hud.show_line(_text(date["greeting"]), "" if own else "Du schaust zu.")
		State.QUESTION:
			_hud.set_info(tr("%s · Frage %d von %d") % [whose, _number + 1, DateBook.QUESTIONS_PER_DATE])
			var answers: Array = []
			for k in 4:
				answers.append(_text(DateBook.shown_answer(entry, _number, k)[0]))
			_hud.show_question(_text(entry["questions"][_number]["q"]), answers, own and _active.has(local_id()), _note())
			if own and _own_choice >= 0:
				_hud.mark_chosen(_own_choice)
		State.REACTION:
			_hud.set_info(tr("%s · Frage %d von %d") % [whose, _number + 1, DateBook.QUESTIONS_PER_DATE])
			if _last_choices.has(_view_id):
				var shown: int = _last_choices[_view_id]
				var answer := DateBook.shown_answer(entry, _number, shown)
				_hud.show_reaction(_text(answer[2]), int(_last_points.get(_view_id, 0)), shown)
			elif _last_points.has(_view_id):
				_hud.show_reaction(tr(SILENCE), 0, -1)
			else:
				_hud.show_line("…")
		State.FAREWELL, State.DONE:
			var hearts: int = _hearts.get(_view_id, 0)
			_hud.set_info("%s · %d ♥" % [whose, hearts])
			var won := _winners.has(_view_id)
			_hud.show_line(_text(DateBook.farewell(date, hearts)), (Loc.n("%d Herz – bestes Date!", "%d Herzen – bestes Date!", hearts) if won else Loc.n("%d Herz", "%d Herzen", hearts)) % hearts,
					Color(1.0, 0.85, 0.4) if won else Color(1.0, 0.75, 0.85))


func _update_scores() -> void:
	var ids: Array = _plan.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		return _hearts.get(a, 0) > _hearts.get(b, 0) or (_hearts.get(a, 0) == _hearts.get(b, 0) and a < b))
	var rows: Array = []
	for i in ids.size():
		var id: int = ids[i]
		var hearts: int = _hearts.get(id, 0)
		rows.append({ "id": id, "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "value": hearts, "own": id == local_id(),
				"gone": not _active.has(id), "place": rows[i - 1]["place"] if i > 0 and rows[i - 1]["value"] == hearts else i + 1,
				"marks": [[&"heart", Color(1.0, 0.35, 0.5)]] })
	_hud.set_scores(rows)


## Wer die meisten Herzen hat (bei Gleichstand die kleinste ID); -1, wenn keiner mehr da ist.
func _leader() -> int:
	var best := -1
	var ids: Array = _active.duplicate()
	if ids.is_empty():
		ids = _plan.keys()
	ids.sort()
	for id: int in ids:
		if best < 0 or _hearts.get(id, 0) > _hearts.get(best, 0):
			best = id
	return best


func _place_camera() -> void:
	if not _booths.has(_view_id):
		return
	var origin: Vector3 = _booths[_view_id]["root"].position
	_camera.position = origin + CAMERA_POS
	_camera.look_at(origin + CAMERA_TARGET)
	_scenery.look_from(_camera.position.x)


func _set_status(id: int, text: String) -> void:
	if _booths.has(id):
		_booths[id]["status"].text = text


## Für jeden Spieler ein Tisch auf der Dachterrasse: Sessel mit seiner Figur, gegenüber das Date vor dem
## Rosenbogen. Die Tische stehen nebeneinander.
func _build_booths() -> void:
	var ids: Array = _plan.keys()
	ids.sort()
	var count := ids.size()
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(self, count, BOOTH_SPACING)
	for i in count:
		var root := Node3D.new()
		root.position = Vector3((i - (count - 1) / 2.0) * BOOTH_SPACING, 0, 0)
		_booths_root.add_child(root)
		_build_booth(root, ids[i])


func _build_booth(root: Node3D, id: int) -> void:
	var entry: Dictionary = _plan[id]
	var date: Dictionary = DateBook.get_date(entry["date"])
	var date_color := Color.html(date["color"])
	_scenery.add_booth(root, id)
	# Sessel und Figur des Spielers
	var chair: Armchair = ArmchairScene.instantiate()
	chair.position = CHAIR_POS
	root.add_child(chair)
	chair.set_colors(Color(0.35, 0.12, 0.2), NetworkManager.get_player_color(id).lightened(0.15))
	var character: Character = CharacterScene.instantiate()
	character.position = CHAIR_POS + Armchair.SIT_OFFSET
	root.add_child(character)
	character.setup_for_player(id)
	character.anim = "sit"
	# Das Date
	var figure: Node3D = DateFigure.new()
	figure.position = DATE_POS
	root.add_child(figure)
	figure.build(date["figure"])
	var top: float = figure.top_height(date["figure"])
	var name_tag := Label3D.new()
	Loc.raw(name_tag) # schon übersetzt
	name_tag.text = _text(date["name"])
	name_tag.modulate = date_color.lightened(0.15)
	name_tag.position = DATE_POS + Vector3(0, top + 0.28, 0)
	_style_tag(name_tag, 40)
	root.add_child(name_tag)
	var status := Label3D.new()
	status.text = ""
	status.modulate = Color(1.0, 0.6, 0.75)
	status.position = DATE_POS + Vector3(0, top + 0.55, 0)
	_style_tag(status, 46)
	root.add_child(status)
	_booths[id] = { "root": root, "figure": figure, "character": character, "status": status, "name_tag": name_tag }


func _style_tag(label: Label3D, size: int) -> void:
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0008
	label.font_size = size
	label.outline_size = 12
	label.outline_modulate = Color(0.15, 0.02, 0.08)
