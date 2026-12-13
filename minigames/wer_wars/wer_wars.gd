extends Minigame
## Wer war's? (Mongo-Gericht): In der Lobby ist etwas passiert, und einer von euch war es. Alle
## stehen zur Gegenüberstellung bereit. Jeder Unschuldige bekommt einen wahren Hinweis über den
## Täter, der Täter drei gefälschte. Im Verhör (HEARING_TIME) wird im Protokoll diskutiert, jeder
## darf einmal einen Hinweis als Beweis vorlegen und dreimal „EINSPRUCH!“ rufen. Danach stimmen
## alle ab. Wer allein die meisten Stimmen hat, ist verurteilt.
##
## Netz: Den Fall würfelt nur der Server (eigene Saat, nicht die der Runde), damit niemand den
## Täter ausrechnen kann. Die Merkmale aller gehen an alle, Rolle und Hinweise nur per rpc_id an
## den jeweiligen Spieler. Clients schicken Aussagen, Beweis-Wahl, Einspruch, „bereit“ und ihre
## Stimme; der Server prüft alles und verteilt das Ergebnis. Wer wen gewählt hat und wer der Täter
## war, erfahren die Clients erst mit dem Urteil.

const CaseFile := preload("res://minigames/wer_wars/case_file.gd")
const CourtHud := preload("res://minigames/wer_wars/court_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

const BRIEFING_TIME := 10.0
const HEARING_TIME := 120.0
const VOTE_TIME := 20.0
const VERDICT_TIME := 9.0
## Sind alle bereit bzw. haben alle abgestimmt, geht es nach so vielen Sekunden weiter.
const HURRY_TIME := 2.0
const OBJECTIONS := 3
const SAY_INTERVAL_MS := 600
const OBJECTION_INTERVAL_MS := 4000
## So lange steht eine Aussage über dem Kopf.
const BUBBLE_TIME := 4.5
## Abstand der Figuren in der Reihe.
const SPACING := 1.1
const BACK_ROW := Vector3(0, 0.45, -1.5)
## Kamera vor der Gegenüberstellung. Bei schmalen Fenstern (4:3) hält sie die Breite fest, sonst
## die Höhe, damit die Reihe immer zwischen die Seitenleisten passt.
const CAMERA_POS := Vector3(0, 3.0, 9.2)
const CAMERA_TARGET := Vector3(0, 1.3, 0)
const CAMERA_FOV := 46.0
const CAMERA_FOV_WIDE := 74.0

enum State { WAITING, BRIEFING, HEARING, VOTE, VERDICT, DONE }

@onready var _court: Node3D = $Court
@onready var _camera: Camera3D = $Camera
@onready var _hud_layer: CanvasLayer = $HUD

var _hud: Control
var _state := State.WAITING
var _time_left := 0.0
var _time_total := 0.0
## Noch verbunden und dabei.
var _active: Array[int] = []
## Öffentlich: Nummer des Verbrechens und Merkmale (Spieler-ID -> [Ort, Gegenstand]).
var _crime := -1
var _traits: Dictionary = {}
## Vorgelegte Beweise: [Vorleger (-1 = anonym), Hinweis]
var _board: Array = []
## Nach dem Urteil: welcher Beweis gefälscht war (-1 = keiner).
var _forged_index := -1
var _presented: Dictionary = {} # wer schon vorgelegt hat (öffentlich, außer bei „anonym“)
var _ready_ids: Dictionary = {}
var _voted: Dictionary = {}
var _verdict: Dictionary = {}
## Eigene Rolle (nur der jeweilige Spieler kennt sie).
var _has_role := false
var _is_culprit := false
var _own_clue: Array = []
var _own_forgeries: Array = []
var _own_presented := false
var _own_ready := false
var _own_vote := -1
var _own_objections := OBJECTIONS
## Zuletzt gezeigte Stimmzettel (nur neu bauen, wenn sich etwas ändert).
var _vote_entries: Array = []
## Spieler-ID -> { "root", "character", "status", "bubble_left", "anim_left", "plate", "prop" }
var _figures: Dictionary = {}

# Nur Server
var _timer := 0.0
var _case: Dictionary = {}
var _real_board: Array = [] # [Vorleger, Hinweis]
var _votes: Dictionary = {}
var _objections_left: Dictionary = {}
var _last_statement: Dictionary = {} # { "by", "shown", "text" }
var _points: Dictionary = {}

# Nur Testbots
var _is_bot := false
var _bot_rng := RandomNumberGenerator.new()
var _bot_plan: Dictionary = {}


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_active = p_players.duplicate()
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_bot_rng.randomize()
	_hud = CourtHud.new()
	_hud_layer.add_child(_hud)
	_hud.said.connect(_say)
	_hud.present_pressed.connect(_present)
	_hud.objection_pressed.connect(_object)
	_hud.ready_pressed.connect(_press_ready)
	_hud.vote_pressed.connect(_vote)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_build_court()
	_build_lineup()
	_camera.position = CAMERA_POS
	_camera.look_at(CAMERA_TARGET)
	_fit_camera()
	_refresh_all()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not is_server():
		return
	_case = CaseFile.make_case(players, randi())
	_votes.clear()
	for id in players:
		_objections_left[id] = OBJECTIONS
	NetworkManager.log_info("Wer war's: Fall „%s“, %d Verdächtige" % [CaseFile.CRIMES[_case["crime"]]["title"], players.size()])
	_on_case(_case["crime"], _case["traits"])
	rpc_clients(&"_rpc_case", _case["crime"], _case["traits"])
	for id in players:
		_send_role(id)
	_enter(State.BRIEFING, BRIEFING_TIME)


func on_player_left(id: int) -> void:
	_active.erase(id)
	_votes.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _state == State.VERDICT or _state == State.DONE or _case.is_empty():
		return
	var innocents := _active.filter(func(other: int) -> bool: return other != _case["culprit"])
	if id == _case["culprit"] or innocents.is_empty():
		_server_verdict()
	else:
		_hurry_if_done()


func force_finish() -> void:
	if _points.is_empty() and not _case.is_empty():
		_points = CaseFile.score(_case["culprit"], _votes, _real_presented(), _active)["points"]
	_state = State.DONE
	finish(make_ranking(_points))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	_time_left = maxf(0.0, _time_left - delta)
	_fit_camera()
	_hud.set_time(_time_left, _time_total)
	_hud.set_phase(_phase_text())
	_animate(delta)
	_bot_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE \
			and _state != State.WAITING:
		_timer -= delta
		if _timer <= 0.0:
			_server_next_step()


# --- Server: Ablauf ----------------------------------------------------------------

func _server_next_step() -> void:
	match _state:
		State.BRIEFING:
			_enter(State.HEARING, HEARING_TIME)
		State.HEARING:
			_enter(State.VOTE, VOTE_TIME)
		State.VOTE:
			_server_verdict()
		State.VERDICT:
			_state = State.DONE
			finish(make_ranking(_points))


func _enter(state: State, time: float) -> void:
	_timer = time
	_on_state(state, time)
	rpc_clients(&"_rpc_state", state, time)


## Rolle und Hinweise gehen nur an den Spieler selbst.
func _send_role(id: int) -> void:
	var culprit: bool = id == _case["culprit"]
	var clue: Array = [] if culprit else _case["clues"].get(id, [])
	var forgeries: Array = _case["forgeries"] if culprit else []
	if id == local_id():
		_on_role(culprit, clue, forgeries)
	elif GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id):
		rpc_id(id, &"_rpc_role", culprit, clue, forgeries)


func _server_verdict() -> void:
	if _state == State.VERDICT or _state == State.DONE:
		return
	var culprit: int = _case["culprit"]
	var result := CaseFile.score(culprit, _votes, _real_presented(), _active)
	_points = result["points"]
	var forged := -1
	for i in _real_board.size():
		if _real_board[i][0] == culprit:
			forged = i
	var verdict := { "culprit": culprit, "convicted": result["convicted"], "counts": result["counts"],
			"votes": _votes.duplicate(), "points": _points.duplicate(), "forged": forged,
			"fled": not _active.has(culprit) }
	NetworkManager.log_info("Wer war's: Urteil, Täter %s, verurteilt %s" % [get_player_name(culprit),
			get_player_name(result["convicted"]) if result["convicted"] >= 0 else "niemand"])
	_timer = VERDICT_TIME
	_on_verdict(verdict)
	rpc_clients(&"_rpc_verdict", verdict)


func _real_presented() -> Dictionary:
	var result := {}
	for card: Array in _real_board:
		result[card[0]] = true
	return result


func _hurry_if_done() -> void:
	if _active.is_empty():
		return
	if _state == State.HEARING and _active.all(func(id: int) -> bool: return _ready_ids.has(id)):
		_timer = minf(_timer, HURRY_TIME)
	elif _state == State.VOTE and _active.all(func(id: int) -> bool: return _votes.has(id)):
		_timer = minf(_timer, HURRY_TIME)


# --- Server: Eingaben --------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_say(text: String) -> void:
	if is_server():
		_server_say(get_sender_id(), text)


func _server_say(id: int, text: String) -> void:
	if not _active.has(id) or _state < State.BRIEFING or _state > State.VOTE:
		return
	text = text.replace("\n", " ").replace("\r", " ").strip_edges()
	if text == "" or text.length() > CourtHud.MAX_CHAT or not NetworkManager.allow_request(id, "wer_wars_say", SAY_INTERVAL_MS):
		return
	_last_statement = { "by": id, "shown": id, "text": text }
	_on_said(id, text)
	rpc_clients(&"_rpc_said", id, text)


## index: Nummer der Fälschung (nur Täter), Unschuldige legen immer ihren Hinweis vor.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_present(index: int) -> void:
	if is_server():
		_server_present(get_sender_id(), index)


func _server_present(id: int, index: int) -> void:
	if _state != State.HEARING or not _active.has(id) or _real_board.any(func(card: Array) -> bool: return card[0] == id):
		return
	var clue: Array
	if id == _case["culprit"]:
		if index < 0 or index >= _case["forgeries"].size():
			return
		clue = _case["forgeries"][index]
	else:
		clue = _case["clues"].get(id, [])
		if clue.is_empty():
			return
	_real_board.append([id, clue])
	var shown := -1 if has_mutation("anonym") else id
	_last_statement = { "by": id, "shown": shown, "text": CaseFile.clue_text(clue, _names()) }
	_on_evidence(shown, clue)
	rpc_clients(&"_rpc_evidence", shown, clue)
	if id == local_id():
		_on_present_ok()
	elif NetworkManager.is_peer_connected(id):
		rpc_id(id, &"_rpc_present_ok")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_object() -> void:
	if is_server():
		_server_object(get_sender_id())


func _server_object(id: int) -> void:
	if _state != State.HEARING or not _active.has(id) or int(_objections_left.get(id, 0)) <= 0:
		return
	if not NetworkManager.allow_request(id, "wer_wars_object", OBJECTION_INTERVAL_MS):
		return
	_objections_left[id] -= 1
	var target := -1
	var quote := ""
	if not _last_statement.is_empty() and _last_statement["by"] != id:
		target = _last_statement["shown"]
		quote = _last_statement["text"]
	_on_objection(id, target, quote, _objections_left[id])
	rpc_clients(&"_rpc_objection", id, target, quote, _objections_left[id])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	if is_server():
		_server_ready(get_sender_id())


func _server_ready(id: int) -> void:
	if _state != State.HEARING or not _active.has(id) or _ready_ids.has(id):
		return
	_on_ready(id)
	rpc_clients(&"_rpc_ready_seen", id)
	_hurry_if_done()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(target: int) -> void:
	if is_server():
		_server_vote(get_sender_id(), target)


func _server_vote(id: int, target: int) -> void:
	if _state != State.VOTE or not _active.has(id) or _votes.has(id) or target == id or not _active.has(target):
		return
	_votes[id] = target
	_on_voted(id)
	rpc_clients(&"_rpc_voted", id)
	_hurry_if_done()


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_case(crime: int, traits: Dictionary) -> void:
	_on_case(crime, traits)


@rpc("authority", "call_remote", "reliable")
func _rpc_role(culprit: bool, clue: Array, forgeries: Array) -> void:
	_on_role(culprit, clue, forgeries)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(state: int, time: float) -> void:
	_on_state(state as State, time)


@rpc("authority", "call_remote", "reliable")
func _rpc_said(id: int, text: String) -> void:
	_on_said(id, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_evidence(shown: int, clue: Array) -> void:
	_on_evidence(shown, clue)


@rpc("authority", "call_remote", "reliable")
func _rpc_present_ok() -> void:
	_on_present_ok()


@rpc("authority", "call_remote", "reliable")
func _rpc_objection(id: int, target: int, quote: String, left: int) -> void:
	_on_objection(id, target, quote, left)


@rpc("authority", "call_remote", "reliable")
func _rpc_ready_seen(id: int) -> void:
	_on_ready(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_voted(id: int) -> void:
	_on_voted(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_verdict(verdict: Dictionary) -> void:
	_on_verdict(verdict)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_active.erase(id)
	_on_player_left(id)


func _on_case(crime: int, traits: Dictionary) -> void:
	if crime < 0 or crime >= CaseFile.CRIMES.size():
		return
	_crime = crime
	_traits = traits.duplicate()
	for id: int in _figures:
		if _traits.has(id):
			_dress_figure(id)
	_add_line("[color=#ffd27a][b]%s[/b][/color] %s" % [_esc(CaseFile.CRIMES[crime]["title"]), _esc(CaseFile.CRIMES[crime]["text"])])
	_refresh_all()


func _on_role(culprit: bool, clue: Array, forgeries: Array) -> void:
	_has_role = true
	_is_culprit = culprit
	_own_clue = clue
	_own_forgeries = forgeries
	NetworkManager.log_info("Wer war's: Rolle %s" % ("Täter" if culprit else "unschuldig"))
	_refresh_all()


func _on_state(state: State, time: float) -> void:
	_state = state
	_time_left = time
	_time_total = time
	match state:
		State.BRIEFING:
			Sfx.play("frage", -10.0, 0.0, self)
		State.HEARING:
			_add_line("[color=#9fd7ff]Das Verhör beginnt! Legt eure Hinweise vor.[/color]")
			Sfx.play("gong", -12.0, 0.0, self)
			_hud.focus_input()
			_bot_plan = { "present": BotLevel.reaction(_bot_rng.randf_range(1.5, 4.0)),
					"object": BotLevel.reaction(_bot_rng.randf_range(5.0, 8.0)), "say": _bot_rng.randf_range(0.5, 2.5) }
			_bot_plan["ready"] = maxf(_bot_plan["present"], _bot_plan["object"]) + _bot_rng.randf_range(4.0, 7.0)
		State.VOTE:
			_add_line("[color=#9fd7ff]Abstimmung! Wer war's?[/color]")
			Sfx.play("gong", -10.0, 0.0, self)
			_bot_plan = { "vote": BotLevel.reaction(_bot_rng.randf_range(1.0, 3.5)) }
			for id: int in _figures:
				_set_status(id, "")
	_refresh_all()


func _on_said(id: int, text: String) -> void:
	_add_line("[color=#%s]%s:[/color] %s" % [_name_color(id).to_html(false), _esc(get_player_name(id)), _esc(text)])
	_bubble(id, "„%s“" % (text if text.length() <= 26 else text.left(24) + "…"))
	if id != local_id():
		Sfx.play("antwort", -24.0, 0.1, self)


func _on_evidence(shown: int, clue: Array) -> void:
	_board.append([shown, clue])
	if shown >= 0:
		_presented[shown] = true
		_bubble(shown, "Beweis!")
		_play_anim(shown, "cheer", 1.0)
	var who := "Anonym" if shown < 0 else get_player_name(shown)
	_add_line("[color=#ffe08a]Beweis von %s:[/color] %s" % [_esc(who), _esc(CaseFile.clue_text(clue, _names()))])
	Sfx.play("druck", -12.0, 0.0, self)
	_refresh_all()


func _on_present_ok() -> void:
	_own_presented = true
	NetworkManager.log_info("Wer war's: Hinweis vorgelegt")
	_refresh_all()


func _on_objection(id: int, target: int, quote: String, left: int) -> void:
	if id == local_id():
		_own_objections = left
	var line := "%s: EINSPRUCH!" % get_player_name(id)
	if quote != "":
		line += " Gegen %s„%s“" % ["" if target < 0 else get_player_name(target) + ": ", quote]
	_add_line("[color=#ff6a50][b]%s[/b][/color]" % _esc(line))
	_hud.show_objection(line)
	_play_anim(id, "aim", CourtHud.OBJECTION_TIME)
	_bubble(id, "EINSPRUCH!")
	Sfx.play("gong", -6.0, 0.0, self)
	Sfx.play("rempler", -8.0, 0.0, self)
	NetworkManager.log_info("Wer war's: Einspruch von %s" % get_player_name(id))
	_refresh_all()


func _on_ready(id: int) -> void:
	_ready_ids[id] = true
	if id == local_id():
		_own_ready = true
	_set_status(id, "will abstimmen")
	_refresh_all()


func _on_voted(id: int) -> void:
	_voted[id] = true
	_set_status(id, "hat abgestimmt")
	if id != local_id():
		Sfx.play("antwort", -20.0, 0.0, self)
	_refresh_all()


func _on_verdict(verdict: Dictionary) -> void:
	_state = State.VERDICT
	_verdict = verdict
	_time_left = VERDICT_TIME
	_time_total = 0.0
	_forged_index = verdict["forged"]
	var culprit: int = verdict["culprit"]
	var convicted: int = verdict["convicted"]
	var counts: Dictionary = verdict["counts"]
	var caught := convicted == culprit
	for id: int in _figures:
		var got: int = counts.get(id, 0)
		_set_status(id, "" if got == 0 else "%d Stimme%s" % [got, "" if got == 1 else "n"])
		if id == culprit:
			_set_status(id, "TÄTER!")
			_play_anim(id, "fall" if caught else "cheer", 99.0)
		elif id == convicted:
			_play_anim(id, "fall", 99.0)
		elif caught:
			_play_anim(id, "cheer", 99.0)
	var title := ""
	var sub := ""
	if verdict["fled"]:
		title = "%s war es und ist geflohen!" % get_player_name(culprit)
	elif caught:
		title = "Schuldig! %s war es!" % get_player_name(culprit)
		sub = "Das Gericht hat richtig entschieden."
	elif convicted >= 0:
		title = "Falsch! %s war unschuldig." % get_player_name(convicted)
		sub = "%s war es und kommt davon!" % get_player_name(culprit)
	else:
		title = "Freispruch mangels Einigkeit!"
		sub = "%s war es und kommt davon!" % get_player_name(culprit)
	_hud.show_big(title, sub, Color(0.5, 1.0, 0.55) if caught else Color(1.0, 0.55, 0.4))
	_add_line("[color=#ffd27a][b]Urteil:[/b] %s %s[/color]" % [_esc(title), _esc(sub)])
	var points: Dictionary = verdict["points"]
	var ids: Array = points.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return points[a] > points[b] or (points[a] == points[b] and a < b))
	for id: int in ids:
		var vote: int = verdict["votes"].get(id, -1)
		_add_line("  %s: %d Punkt%s%s" % [_esc(get_player_name(id)), points[id], "" if points[id] == 1 else "e",
				"" if vote < 0 else " (tippte auf %s)" % _esc(get_player_name(vote))])
	Sfx.play("jubel" if caught else "falsch", -10.0, 0.0, self)
	if _has_role:
		NetworkManager.log_info("Wer war's: Urteil gesehen, Täter %s, %d Beweise, %d Punkte" % [
				get_player_name(culprit), _board.size(), int(points.get(local_id(), 0))])
	_refresh_all()


func _on_player_left(id: int) -> void:
	_ready_ids.erase(id)
	_voted.erase(id)
	if _figures.has(id):
		_play_anim(id, "fall", 99.0)
		_set_status(id, "weg")
	_add_line("[color=#999999]%s hat den Saal verlassen.[/color]" % _esc(get_player_name(id)))
	_refresh_all()


# --- Eingaben (lokal) --------------------------------------------------------------

func _say(text: String) -> void:
	if not _can_talk():
		return
	rpc_server(&"_rpc_say", text.left(CourtHud.MAX_CHAT))


func _present(index: int) -> void:
	if _state != State.HEARING or _own_presented or not _active.has(local_id()) or not _has_role:
		return
	if _is_culprit and (index < 0 or index >= _own_forgeries.size()):
		return
	rpc_server(&"_rpc_present", index)


func _object() -> void:
	if _state != State.HEARING or _own_objections <= 0 or not _active.has(local_id()):
		return
	rpc_server(&"_rpc_object")


func _press_ready() -> void:
	if _state != State.HEARING or _own_ready or not _active.has(local_id()):
		return
	rpc_server(&"_rpc_ready")


func _vote(target: int) -> void:
	if _state != State.VOTE or _own_vote >= 0 or not _active.has(local_id()) or target == local_id() \
			or not _active.has(target):
		return
	_own_vote = target
	_hud.mark_vote(target)
	Sfx.play("einloggen", -12.0, 0.0, self)
	NetworkManager.log_info("Wer war's: Stimme für %s" % get_player_name(target))
	rpc_server(&"_rpc_vote", target)


func _can_talk() -> bool:
	return _active.has(local_id()) and _state >= State.BRIEFING and _state <= State.VOTE


## Nur Testbots (--bot): Hinweis vorlegen, ein paar Sätze, einmal Einspruch, dann bereit; beim
## Abstimmen auf den, zu dem die meisten Beweise passen.
func _bot_tick(delta: float) -> void:
	if not _is_bot or not _active.has(local_id()) or not _has_role or _bot_plan.is_empty():
		return
	for key: String in _bot_plan.keys():
		_bot_plan[key] -= delta
		if _bot_plan[key] > 0.0:
			continue
		_bot_plan.erase(key)
		match key:
			"present":
				_present(_bot_rng.randi_range(0, _own_forgeries.size() - 1) if _is_culprit else -1)
			"object":
				_object()
			"say":
				_say(_bot_line())
				if _state == State.HEARING:
					_bot_plan["say"] = _bot_rng.randf_range(3.0, 6.0)
			"ready":
				_press_ready()
			"vote":
				var target := CaseFile.bot_guess(local_id(), _board, _own_clue, _traits, _bot_rng)
				var others: Array = _active.filter(func(id: int) -> bool: return id != local_id())
				if not BotLevel.hits(0.8) and not others.is_empty(): # verschätzt sich
					target = others[_bot_rng.randi_range(0, others.size() - 1)]
				if target >= 0:
					_vote(target)


func _bot_line() -> String:
	var others: Array = _active.filter(func(id: int) -> bool: return id != local_id())
	var own: Array = _traits.get(local_id(), [0, 0])
	var place: int = _bot_rng.randi_range(0, CaseFile.PLACES.size() - 1) if _is_culprit else own[0]
	var lines: Array[String] = ["Ich war's nicht!", "Ich war %s, ehrlich." % CaseFile.PLACES_IN[place],
			"Das ist doch verdächtig!", "Ich hatte %s dabei, sieht man doch." % CaseFile.ITEMS_A[own[1]]]
	if not others.is_empty():
		lines.append("Wo warst du zur Tatzeit, %s?" % get_player_name(others[_bot_rng.randi_range(0, others.size() - 1)]))
	return lines[_bot_rng.randi_range(0, lines.size() - 1)]


# --- Darstellung -------------------------------------------------------------------

func _phase_text() -> String:
	var seconds := ceili(_time_left)
	match _state:
		State.BRIEFING:
			return "Lies deinen Hinweis! Gleich beginnt das Verhör (%d s)" % seconds
		State.HEARING:
			return "Verhör · noch %d s" % seconds
		State.VOTE:
			return "Abstimmung: Wer war's? · noch %d s" % seconds
		State.VERDICT, State.DONE:
			return "Das Urteil"
	return "Das Gericht tritt zusammen …"


func _refresh_all() -> void:
	if _hud == null:
		return
	if _crime >= 0:
		var crime: Dictionary = CaseFile.CRIMES[_crime]
		_hud.set_case(crime["title"], crime["text"])
	else:
		_hud.set_case("Wer war's?", "Ruhe im Gericht!")
	_refresh_dossier()
	_refresh_evidence()
	_refresh_card()


func _refresh_dossier() -> void:
	var ids: Array = players.duplicate()
	ids.sort()
	var lines: Array[String] = []
	var culprit: int = _verdict.get("culprit", -1)
	for id: int in ids:
		var name := "[color=#%s]%s%s[/color]" % [_name_color(id).to_html(false), "> " if id == local_id() else "",
				_esc(get_player_name(id))]
		var traits := CaseFile.trait_text(_traits[id]) if _traits.has(id) else "…"
		var marks := ""
		if not _active.has(id):
			marks += " (weg)"
		if id == culprit:
			marks += " [color=#ff6a50][b]TÄTER[/b][/color]"
		lines.append("%s  [color=#cfc6b8]%s[/color]%s" % [name, traits, marks])
	_hud.set_dossier("\n".join(lines))


func _refresh_evidence() -> void:
	if _board.is_empty():
		_hud.set_evidence("[color=#999999]Noch keine.[/color]")
		return
	var lines: Array[String] = []
	var names := _names()
	for i in _board.size():
		var card: Array = _board[i]
		var who := "Anonym" if card[0] < 0 else get_player_name(card[0])
		var text := _esc(CaseFile.clue_text(card[1], names))
		if i == _forged_index:
			text = "[s]%s[/s] [color=#ff6a50][b]GEFÄLSCHT[/b][/color]" % text
		lines.append("[b]%d. %s:[/b] %s" % [i + 1, _esc(who), text])
	_hud.set_evidence("\n".join(lines))


func _refresh_card() -> void:
	var playing := _active.has(local_id())
	if not is_participant():
		_hud.set_card("Du schaust zu.", Color(0.85, 0.85, 0.85), "", [])
		_hud.set_present_style(false, true)
		_hud.set_actions(false, false, 0, false, false)
		return
	if not _has_role:
		_hud.set_card("Gleich erfährst du, ob du es warst …", Color(0.9, 0.9, 0.9), "", [])
		_hud.set_present_style(false, false)
		_hud.set_actions(false, false, _own_objections, false, false)
		return
	var names := _names()
	if _is_culprit:
		var texts: Array = _own_forgeries.map(func(clue: Array) -> String: return CaseFile.clue_text(clue, names))
		var note := "Du hast einen gefälschten Hinweis vorgelegt. Bleib cool!" if _own_presented \
				else "Leg im Verhör einen gefälschten Hinweis vor, der dich entlastet:"
		if _state > State.HEARING:
			note = "Jetzt bloß nicht auffallen …"
		_hud.set_card("Du bist der Täter! Niemand darf es merken.", Color(1.0, 0.45, 0.35), note,
				[] if _own_presented or _state > State.HEARING else texts)
	else:
		_hud.set_card("Du bist unschuldig. Finde den Täter!", Color(0.55, 0.95, 0.6),
				"Dein Hinweis: " + CaseFile.clue_text(_own_clue, names), [])
	_hud.set_present_style(_is_culprit, _own_presented)
	_hud.show_actions(_state <= State.HEARING)
	var hearing := _state == State.HEARING and playing
	_hud.set_actions(_can_talk(), hearing and not _own_presented, _own_objections if hearing else 0, hearing, _own_ready)
	if _state == State.VOTE:
		var entries: Array = []
		var ids: Array = players.duplicate()
		ids.sort()
		for id: int in ids:
			if id != local_id() and _active.has(id):
				entries.append([id, get_player_name(id), NetworkManager.get_player_color(id)])
		if _vote_entries != entries:
			_vote_entries = entries
			_hud.show_vote(entries, "Wer war's? Klick den Täter an." if playing else "Du schaust zu.", playing)
			if _own_vote >= 0:
				_hud.mark_vote(_own_vote)
	elif _state == State.VERDICT or _state == State.DONE:
		_hud.hide_card()


func _names() -> Dictionary:
	var result := {}
	for id in players:
		result[id] = get_player_name(id)
	return result


func _name_color(id: int) -> Color:
	return NetworkManager.get_player_color(id).lightened(0.3)


func _add_line(bbcode: String) -> void:
	if _hud:
		_hud.add_line(bbcode)


## Gegen BBCode in Namen und Aussagen.
func _esc(text: String) -> String:
	return text.replace("[", "(").replace("]", ")")


func _set_status(id: int, text: String) -> void:
	if _figures.has(id):
		_figures[id]["status"].text = text
		_figures[id]["bubble_left"] = 0.0


func _bubble(id: int, text: String) -> void:
	if _figures.has(id):
		_figures[id]["status"].text = text
		_figures[id]["bubble_left"] = BUBBLE_TIME


func _play_anim(id: int, anim: String, time: float) -> void:
	if _figures.has(id):
		_figures[id]["character"].anim = anim
		_figures[id]["anim_left"] = time


func _animate(delta: float) -> void:
	for id: int in _figures:
		var figure: Dictionary = _figures[id]
		if figure["bubble_left"] > 0.0:
			figure["bubble_left"] -= delta
			if figure["bubble_left"] <= 0.0:
				figure["status"].text = "will abstimmen" if _ready_ids.has(id) and _state == State.HEARING else ""
		if figure["anim_left"] > 0.0:
			figure["anim_left"] -= delta
			if figure["anim_left"] <= 0.0:
				figure["character"].anim = "idle"


func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	var narrow := size.y > 0.0 and size.x / size.y < 16.0 / 9.0
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if narrow else Camera3D.KEEP_HEIGHT
	_camera.fov = CAMERA_FOV_WIDE if narrow else CAMERA_FOV


## Plätze der Gegenüberstellung: bis 6 in einer Reihe, sonst zwei (hinten auf einer Stufe).
static func lineup_positions(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var front := count if count <= 6 else ceili(count / 2.0)
	var back := count - front
	for i in front:
		result.append(Vector3((i - (front - 1) / 2.0) * SPACING, 0, 0))
	for i in back:
		result.append(BACK_ROW + Vector3((i - (back - 1) / 2.0) * SPACING, 0, 0))
	return result


# --- Aufbau --------------------------------------------------------------------------

func _build_lineup() -> void:
	var ids: Array = players.duplicate()
	ids.sort()
	var spots := lineup_positions(ids.size())
	for i in ids.size():
		var id: int = ids[i]
		var root := Node3D.new()
		root.position = spots[i]
		_court.add_child(root)
		var character: Character = CharacterScene.instantiate()
		character.rotation.y = PI # Blick zur Kamera
		root.add_child(character)
		character.setup_for_player(id)
		var status := Label3D.new()
		status.position = Vector3(0, 2.55, 0)
		status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		status.fixed_size = true
		status.pixel_size = 0.0008
		status.font_size = 30
		status.outline_size = 10
		status.modulate = Color(1.0, 0.92, 0.7)
		status.outline_modulate = Color(0.1, 0.05, 0.0)
		status.width = 300.0
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(status)
		_figures[id] = { "root": root, "character": character, "status": status, "bubble_left": 0.0, "anim_left": 0.0 }


## Bodenplatte in der Farbe des Orts und der Gegenstand neben den Füßen.
func _dress_figure(id: int) -> void:
	var figure: Dictionary = _figures[id]
	for key in ["plate", "prop"]:
		if figure.has(key):
			figure[key].queue_free()
	var own: Array = _traits[id]
	var root: Node3D = figure["root"]
	figure["plate"] = _add_mesh(root, _cylinder(0.95, 0.05), Vector3(0, 0.025, 0), _plain(CaseFile.PLACE_COLORS[own[0]]))
	var prop := Node3D.new()
	prop.position = Vector3(0.25, 0.05, 0.4)
	prop.scale = Vector3.ONE * 1.35
	root.add_child(prop)
	_build_prop(prop, own[1])
	figure["prop"] = prop


func _build_prop(root: Node3D, item: int) -> void:
	match item:
		0: # Regenschirm, aufgespannt
			_add_mesh(root, _cylinder(0.03, 0.75), Vector3(0, 0.37, 0), _plain(Color(0.3, 0.2, 0.15)))
			var cone := CylinderMesh.new()
			cone.top_radius = 0.02
			cone.bottom_radius = 0.32
			cone.height = 0.18
			cone.radial_segments = 8
			_add_mesh(root, cone, Vector3(0, 0.8, 0), _plain(Color(0.85, 0.2, 0.3)))
		1: # Gitarre
			_add_mesh(root, _sphere(0.3, 0.1), Vector3(0, 0.2, 0), _plain(Color(0.75, 0.45, 0.2)))
			_add_mesh(root, _sphere(0.22, 0.1), Vector3(0, 0.4, 0), _plain(Color(0.75, 0.45, 0.2)))
			_add_mesh(root, _box(Vector3(0.05, 0.42, 0.04)), Vector3(0, 0.68, 0), _plain(Color(0.35, 0.22, 0.12)))
		2: # Taschenlampe
			_add_mesh(root, _cylinder(0.08, 0.3), Vector3(0, 0.15, 0), _plain(Color(0.2, 0.2, 0.25)))
			_add_mesh(root, _cylinder(0.12, 0.08), Vector3(0, 0.34, 0), _plain(Color(1.0, 0.95, 0.6)))
		_: # Gummiente
			_add_mesh(root, _sphere(0.26, 0.2), Vector3(0, 0.1, 0), _plain(Color(1.0, 0.85, 0.15)))
			_add_mesh(root, _sphere(0.16, 0.16), Vector3(0, 0.27, 0.05), _plain(Color(1.0, 0.85, 0.15)))
			_add_mesh(root, _box(Vector3(0.07, 0.03, 0.08)), Vector3(0, 0.26, 0.15), _plain(Color(1.0, 0.5, 0.1)))


## Gerichtssaal: Holzboden, Wand, Richterpult mit Richter (nur Formen, keine Spielfigur),
## Stufe für die hintere Reihe und Tafeln mit den Farben der Orte.
func _build_court() -> void:
	var wood := SurfaceMaterial.make(Color(0.42, 0.27, 0.16), SurfaceMaterial.Kind.WOOD)
	var dark_wood := SurfaceMaterial.make(Color(0.3, 0.18, 0.1), SurfaceMaterial.Kind.WOOD)
	var wall := SurfaceMaterial.make(Color(0.72, 0.64, 0.52), SurfaceMaterial.Kind.PLASTER)
	_add_mesh(_court, _box(Vector3(24, 0.2, 18)), Vector3(0, -0.1, -2), wood)
	_add_mesh(_court, _box(Vector3(24, 9, 0.3)), Vector3(0, 4.5, -7), wall)
	_add_mesh(_court, _box(Vector3(24, 1.1, 0.35)), Vector3(0, 0.55, -6.8), dark_wood)
	if players.size() > 6:
		_add_mesh(_court, _box(Vector3(SPACING * 6 + 1.2, 0.45, 1.3)), Vector3(0, 0.225, BACK_ROW.z), dark_wood)
	# Richterpult mit Richter
	_add_mesh(_court, _box(Vector3(5.0, 2.5, 1.2)), Vector3(0, 1.25, -5.2), dark_wood)
	_add_mesh(_court, _box(Vector3(5.3, 0.15, 1.4)), Vector3(0, 2.55, -5.15), wood)
	var judge := Node3D.new()
	judge.position = Vector3(0, 2.3, -5.9)
	_court.add_child(judge)
	_add_mesh(judge, _box(Vector3(0.9, 1.0, 0.5)), Vector3(0, 0.5, 0), _plain(Color(0.08, 0.08, 0.1)))
	_add_mesh(judge, _box(Vector3(0.55, 0.55, 0.5)), Vector3(0, 1.3, 0), _plain(Color(0.96, 0.8, 0.66)))
	var wig := _plain(Color(0.96, 0.96, 0.94))
	for k in 5:
		var x := -0.32 + k * 0.16
		_add_mesh(judge, _sphere(0.2, 0.2), Vector3(x, 1.6, -0.02), wig)
	for side in [-1.0, 1.0]:
		for k in 3:
			_add_mesh(judge, _sphere(0.18, 0.18), Vector3(0.33 * side, 1.45 - k * 0.16, 0), wig)
		_add_mesh(judge, _sphere(0.08, 0.08), Vector3(0.12 * side, 1.36, 0.25), _plain(Color(0.1, 0.1, 0.1)))
	_add_mesh(judge, _box(Vector3(0.12, 0.12, 0.3)), Vector3(0.6, 0.38, 0.5), _plain(Color(0.45, 0.25, 0.1))) # Hammer
	# Wo man zur Tatzeit war: Tafeln in den Farben der Orte an der Wand
	for p in CaseFile.PLACES.size():
		var x: float = [-4.4, -2.5, 2.5, 4.4][p]
		_add_mesh(_court, _box(Vector3(1.75, 0.75, 0.08)), Vector3(x, 3.6, -6.8), _plain(CaseFile.PLACE_COLORS[p]))
		var label := Label3D.new()
		label.text = CaseFile.PLACES[p]
		label.font_size = 48
		label.pixel_size = 0.008
		label.outline_size = 10
		label.position = Vector3(x, 3.6, -6.74)
		_court.add_child(label)


func _add_mesh(root: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	root.add_child(node)
	return node


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _cylinder(diameter: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = diameter / 2.0
	mesh.bottom_radius = diameter / 2.0
	mesh.height = height
	mesh.radial_segments = 20
	return mesh


func _sphere(diameter: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = diameter / 2.0
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


static var _plain_cache: Dictionary = {}


func _plain(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _plain_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.8
		_plain_cache[key] = mat
	return _plain_cache[key]
