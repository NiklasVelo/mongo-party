extends Minigame
## Pointen-Battle: Lückentexte mit der lustigsten Pointe füllen. Jede Runde schreibt jeder zwei
## Pointen; jeder Lückentext geht an zwei Spieler, deren Pointen danach anonym im Duell
## gegeneinander antreten. Alle anderen stimmen ab, erst dann sieht man, von wem welche Pointe ist.
## Bis 6 Spieler zwei Runden (die zweite zählt doppelt), darüber eine.
##
## Netz: Den Ablauf führt allein der Server. Er lost die Duelle aus (rules.gd), schickt jedem nur
## seine eigenen Lückentexte (_rpc_prompts), sammelt Pointen (_rpc_answer) und Stimmen (_rpc_vote)
## und schickt Duell (_rpc_duel, ohne Namen) und Auflösung (_rpc_reveal) an alle.
##
## Sprache: Alle lesen die Lückentexte in der Serversprache, egal wie ihre Menüs eingestellt sind. Über das
## Netz geht nur der Platz des Textes in der Liste dieser Sprache (Rules.prompts), jeder schlägt ihn selbst nach.

const Rules := preload("res://minigames/pointen_battle/rules.gd")
const Scenery := preload("res://minigames/pointen_battle/comedy_keller.gd")
const PointenHud := preload("res://minigames/pointen_battle/pointen_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Stage { WAIT, ANSWER, VOTE, REVEAL, DONE }

const ANSWER_TIME := 70.0
## Danach wartet der Server noch so lange auf die letzten Entwürfe (Laufzeit im Netz).
const DRAFT_GRACE := 0.5
## Ab so viel Restzeit schickt jeder, was noch ohne Enter im Feld steht (alle DRAFT_INTERVAL s, wenn es neu ist).
const DRAFT_FROM := 3.0
const DRAFT_INTERVAL := 0.25
const VOTE_TIME := 12.0
const REVEAL_TIME := 5.0
## Kurze Pause, wenn alle fertig sind, bevor es weitergeht.
const HURRY_TIME := 0.8
## Ohne Abstimmende (alle anderen sind weg) wird nur kurz gezeigt.
const NO_VOTERS_TIME := 2.0
const ROW_WIDTH := 11.0
## Hier stehen die beiden Autoren bei der Auflösung.
const MIC_SPOTS: Array[Vector3] = [Vector3(-2.4, 0, 2.2), Vector3(2.4, 0, 2.2)]
## Drehung der Figuren zum Publikum: Eine Figur blickt bei 0 nach −Z (zum Vorhang), die Kamera
## steht aber vorn bei +Z.
const FACE_AUDIENCE := PI

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _figures: Node3D = $Figures
@onready var _spots: Array[SpotLight3D] = [$SpotLeft, $SpotRight]

var _hud: PointenHud
var _scenery: Scenery
var _stage := Stage.WAIT
var _round := 0
var _rounds := 1
var _time_left := 0.0
var _points: Dictionary = {} # Peer-ID -> Punkte (Clients: zuletzt gemeldet)
var _characters: Dictionary = {} # Peer-ID -> Character
var _homes: Dictionary = {} # Peer-ID -> Platz in der Reihe
var _short := false
## Serversprache beim Aufbau. Bleibt bis zum Ende, damit Plätze und benutzte Texte immer zur selben Liste gehören.
var _language := Languages.ORIGINAL
## Eigene Lückentexte dieser Runde, noch offen: [[Duell-Index, Platz des Lückentextes], …]
var _my_prompts: Array = []
var _my_total := 0
var _duel_index := -1
var _can_vote := false
## Duelle dieser Runde mit einer eigenen Pointe (merkt sich jeder selbst beim Abschicken).
var _authored_duels: Array = []
var _draft_sent := "" # zuletzt geschickter Entwurf zum offenen Lückentext
var _draft_wait := 0.0

# Nur Server
var _active: Array[int] = []
var _duels: Array = [] # { "prompt", "a", "b", "answers": [String, String], "drafts": [String, String], "auto": [bool, bool], "votes": {id: Seite} }
var _used: Array = [] # Plätze der schon benutzten Lückentexte in Rules.prompts(_language)
var _timer := 0.0
var _rng := RandomNumberGenerator.new()

# Nur Testbots
var _bot_answer_timer := -1.0
var _bot_vote_timer := -1.0


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self, false) # nur die Namen: getippt wird in pad_typing.gd, gewählt über MenuPad
	_short = has_mutation("kurz_und_knapp")
	_language = GameManager.server_language
	_rounds = Rules.round_count(p_players.size())
	_active = p_players.duplicate()
	for id in p_players:
		_points[id] = 0
	_rng.seed = GameManager.round_seed
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(self, MIC_SPOTS)
	_build_figures(p_players)
	_hud = PointenHud.new()
	_hud_layer.add_child(_hud)
	_hud.answer_submitted.connect(_submit_answer)
	_hud.vote_pressed.connect(_submit_vote)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_refresh_scores()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _stage == Stage.WAIT: # sonst kam die erste Nachricht des Servers schon vorher an
		_hud.show_message("Gleich geht's los …")
	if is_server():
		_begin_round(0)


func on_player_left(id: int) -> void:
	_active.erase(id)
	_points.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	match _stage:
		Stage.ANSWER:
			if _all_answered():
				_timer = minf(_timer, HURRY_TIME)
		Stage.VOTE:
			if _duels[_duel_index]["votes"].size() >= _voters(_duels[_duel_index]).size():
				_timer = minf(_timer, HURRY_TIME)


func force_finish() -> void:
	_stage = Stage.DONE
	finish(make_ranking(_points))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _stage in [Stage.ANSWER, Stage.VOTE]:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		if (_stage == Stage.ANSWER and not _my_prompts.is_empty()) or (_stage == Stage.VOTE and _can_vote):
			Sfx.countdown(before, _time_left, self)
		if _stage == Stage.ANSWER and _time_left <= DRAFT_FROM:
			_draft_wait -= delta
			if _draft_wait <= 0.0 or (before > 0.0 and _time_left <= 0.0):
				_draft_wait = DRAFT_INTERVAL
				_send_draft()
		_bot_tick(delta)
	_hud.set_time(_time_left, _stage in [Stage.ANSWER, Stage.VOTE])
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _stage not in [Stage.WAIT, Stage.DONE]:
		_timer -= delta
		if _timer <= 0.0:
			_server_next()


# --- Server: Ablauf --------------------------------------------------------------------

func _server_next() -> void:
	match _stage:
		Stage.ANSWER:
			_end_answering()
		Stage.VOTE:
			_reveal()
		Stage.REVEAL:
			if _duel_index + 1 < _duels.size():
				_start_vote(_duel_index + 1)
			elif _round + 1 < _rounds and _active.size() >= 3: # zu zweit könnte keiner mehr abstimmen
				_begin_round(_round + 1)
			else:
				_server_end()


func _begin_round(round_index: int) -> void:
	_duels = Rules.make_duels(_active, _rng, _used, Rules.prompts(_language).size()) # nur wer noch da ist
	for duel: Dictionary in _duels:
		duel["answers"] = ["", ""]
		duel["drafts"] = ["", ""]
		duel["auto"] = [false, false]
		duel["votes"] = {}
	_timer = ANSWER_TIME + DRAFT_GRACE
	NetworkManager.log_info("Pointen-Battle: Runde %d von %d, %d Duelle" % [round_index + 1, _rounds, _duels.size()])
	_on_round(round_index, ANSWER_TIME)
	rpc_clients(&"_rpc_round", round_index, ANSWER_TIME)
	for id in _active:
		var mine: Array = []
		for i in _duels.size():
			if _duels[i]["a"] == id or _duels[i]["b"] == id:
				mine.append([i, _duels[i]["prompt"]])
		_send_private(id, &"_rpc_prompts", round_index, mine)


## Client -> Server: Pointe zum Duell index.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_answer(round_index: int, index: int, text: String) -> void:
	if not is_server():
		return
	_server_answer(get_sender_id(), round_index, index, text)


## Seite des Spielers im Duell index, wenn er dafür gerade schreiben darf, sonst -1.
func _open_side(id: int, round_index: int, index: int) -> int:
	if _stage != Stage.ANSWER or round_index != _round or index < 0 or index >= _duels.size() or not _active.has(id):
		return -1
	var duel: Dictionary = _duels[index]
	var side := 0 if duel["a"] == id else (1 if duel["b"] == id else -1)
	return side if side >= 0 and duel["answers"][side] == "" else -1


func _server_answer(id: int, round_index: int, index: int, text: String) -> void:
	var side := _open_side(id, round_index, index)
	var clean := Rules.clean_answer(text, _short)
	if side < 0 or clean == "":
		return
	_duels[index]["answers"][side] = clean
	var done := _done_count()
	_on_progress(done, _active.size())
	rpc_clients(&"_rpc_progress", done, _active.size())
	if _all_answered():
		_timer = minf(_timer, HURRY_TIME)


## Client -> Server: Was kurz vor Zeitablauf noch ohne Enter im Feld steht. Zählt erst, wenn die Zeit um ist.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_draft(round_index: int, index: int, text: String) -> void:
	if is_server():
		_server_draft(get_sender_id(), round_index, index, text)


func _server_draft(id: int, round_index: int, index: int, text: String) -> void:
	var side := _open_side(id, round_index, index)
	if side >= 0:
		_duels[index]["drafts"][side] = Rules.clean_answer(text, _short)


## Wer schon alle eigenen Pointen abgegeben hat.
func _done_count() -> int:
	var done := 0
	for id in _active:
		var all := true
		for duel: Dictionary in _duels:
			for side in 2:
				if duel["a" if side == 0 else "b"] == id and duel["answers"][side] == "":
					all = false
		done += int(all)
	return done


func _all_answered() -> bool:
	return _done_count() >= _active.size()


func _end_answering() -> void:
	var fallbacks := Rules.fallbacks(_language)
	for duel: Dictionary in _duels:
		for side in 2:
			if duel["answers"][side] == "":
				duel["answers"][side] = duel["drafts"][side]
			if duel["answers"][side] == "":
				duel["answers"][side] = fallbacks[_rng.randi_range(0, fallbacks.size() - 1)]
				duel["auto"][side] = true
				NetworkManager.log_info("Pointen-Battle: Ersatzpointe für " + get_player_name(duel["a" if side == 0 else "b"]))
	_start_vote(0)


func _voters(duel: Dictionary) -> Array[int]:
	var result: Array[int] = []
	result.assign(_active.filter(func(id: int) -> bool: return id != duel["a"] and id != duel["b"]))
	return result


func _start_vote(index: int) -> void:
	_duel_index = index
	var duel: Dictionary = _duels[index]
	var voters := _voters(duel)
	var time := VOTE_TIME if not voters.is_empty() else NO_VOTERS_TIME
	_timer = time
	var answers: Array = duel["answers"]
	_on_duel(index, _duels.size(), duel["prompt"], answers[0], answers[1], time, voters.has(local_id()))
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			rpc_id(peer, &"_rpc_duel", index, _duels.size(), duel["prompt"], answers[0], answers[1], time, voters.has(peer))


## Client -> Server: Stimme im Duell index (Seite 0 = links, 1 = rechts).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(index: int, side: int) -> void:
	if not is_server():
		return
	_server_vote(get_sender_id(), index, side)


func _server_vote(id: int, index: int, side: int) -> void:
	if _stage != Stage.VOTE or index != _duel_index or side < 0 or side > 1:
		return
	var duel: Dictionary = _duels[index]
	var voters := _voters(duel)
	if not voters.has(id) or duel["votes"].has(id):
		return
	duel["votes"][id] = side
	_on_vote_count(duel["votes"].size(), voters.size())
	rpc_clients(&"_rpc_vote_count", duel["votes"].size(), voters.size())
	if duel["votes"].size() >= voters.size():
		_timer = minf(_timer, HURRY_TIME)


func _reveal() -> void:
	var duel: Dictionary = _duels[_duel_index]
	var votes := [0, 0]
	for id: int in duel["votes"]:
		votes[duel["votes"][id]] += 1
	var same: bool = Rules.same_answer(duel["answers"][0], duel["answers"][1]) and not duel["auto"][0] and not duel["auto"][1]
	var result := Rules.score_duel(votes[0], votes[1], _round, duel["auto"][0], duel["auto"][1], same)
	var authors := [duel["a"], duel["b"]]
	for side in 2:
		if _points.has(authors[side]):
			_points[authors[side]] += result[side]
	_timer = REVEAL_TIME
	NetworkManager.log_info("Pointen-Battle: Duell %d: „%s“ (%s, %d) gegen „%s“ (%s, %d)" % [_duel_index + 1,
			duel["answers"][0], get_player_name(authors[0]), votes[0], duel["answers"][1], get_player_name(authors[1]), votes[1]])
	var data := [authors[0], authors[1], votes[0], votes[1], result[0], result[1], result[2], same, duel["auto"][0], duel["auto"][1]]
	_on_reveal(_duel_index, data, _points)
	rpc_clients(&"_rpc_reveal", _duel_index, data, _points)


func _server_end() -> void:
	var text := PackedStringArray()
	for id: int in _points:
		text.append("%s %d" % [get_player_name(id), _points[id]])
	NetworkManager.log_info("Pointen-Battle: Endstand " + ", ".join(text))
	_on_done(_points)
	rpc_clients(&"_rpc_done", _points)
	finish_after(make_ranking(_points))


## Server -> ein Spieler (im Host-Modus direkt).
func _send_private(id: int, method: StringName, ...args: Array) -> void:
	if id == local_id():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


# --- Clients: Empfang ------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round(round_index: int, time: float) -> void:
	_on_round(round_index, time)


func _on_round(round_index: int, time: float) -> void:
	_stage = Stage.ANSWER
	_round = round_index
	_time_left = time
	_duel_index = -1
	_can_vote = false
	_my_prompts.clear()
	_my_total = 0
	_authored_duels.clear()
	_draft_wait = 0.0
	_home_all()
	Sfx.play("frage", -8.0, 0.0, self)
	_hud.set_header(tr("Runde %d von %d · Pointen schreiben") % [round_index + 1, _rounds])
	var sub := tr("Diese Runde zählt doppelt!") if round_index > 0 else tr("Je zwei Pointen treten gegeneinander an, alle anderen stimmen ab.")
	_hud.show_message("Gleich kommen deine Lückentexte …" if is_participant() else "Die Spieler schreiben ihre Pointen …", sub)


@rpc("authority", "call_remote", "reliable")
func _rpc_prompts(round_index: int, mine: Array) -> void:
	if round_index != _round or _stage != Stage.ANSWER:
		return
	_my_prompts = mine.duplicate()
	_my_total = mine.size()
	_show_next_prompt()


## Lückentext an diesem Platz, in der Serversprache.
func _prompt_text(prompt: int) -> String:
	var texts := Rules.prompts(_language)
	return texts[prompt] if prompt >= 0 and prompt < texts.size() else Rules.BLANK


func _show_next_prompt() -> void:
	_draft_sent = ""
	if _my_prompts.is_empty():
		_hud.show_message("Fertig! Warte auf die anderen …")
		return
	_hud.show_answering(_prompt_text(_my_prompts[0][1]), _my_total - _my_prompts.size() + 1, _my_total, _short, not CmdLine.has_flag("bot"))
	if CmdLine.has_flag("bot"):
		_bot_answer_timer = BotLevel.reaction(randf_range(2.0, 7.0))


@rpc("authority", "call_remote", "reliable")
func _rpc_progress(done: int, total: int) -> void:
	_on_progress(done, total)


func _on_progress(done: int, total: int) -> void:
	_hud.set_status(tr("%d von %d sind fertig") % [done, total])


@rpc("authority", "call_remote", "reliable")
func _rpc_duel(index: int, total: int, prompt: int, left: String, right: String, time: float, can_vote: bool) -> void:
	_on_duel(index, total, prompt, left, right, time, can_vote)


func _on_duel(index: int, total: int, prompt: int, left: String, right: String, time: float, can_vote: bool) -> void:
	_stage = Stage.VOTE
	_duel_index = index
	_time_left = time
	_can_vote = can_vote
	_my_prompts.clear()
	_home_all()
	for spot in _spots:
		spot.light_energy = 0.0
	Sfx.play("antwort", -10.0, 0.0, self)
	_hud.set_header(tr("Runde %d von %d · Duell %d von %d") % [_round + 1, _rounds, index + 1, total])
	var status := _vote_hint() if can_vote else \
			(tr("Eine dieser Pointen ist von dir. Die anderen stimmen ab …") if _authored(index) else tr("Die anderen stimmen ab …"))
	_hud.show_duel(_prompt_text(prompt).replace(Rules.BLANK, "…"), left, right, can_vote, status)
	if CmdLine.has_flag("bot"): # tools/pointen_battle_lauf.sh vergleicht, ob alle dasselbe lesen
		NetworkManager.log_info("Pointen-Battle: Anzeige %d.%d: %s" % [_round + 1, index + 1, _hud.shown_prompt()])
	if can_vote and CmdLine.has_flag("bot"):
		_bot_vote_timer = BotLevel.reaction(randf_range(1.0, 4.0))


func _vote_hint() -> String:
	return Keybinds.fill(tr(PadPlay.text("Welche Pointe ist lustiger? Klick sie an!"))) # loc


## Gerät gewechselt (pad_play.gd)
func refill_keys() -> void:
	if _hud and _stage == Stage.VOTE and _can_vote:
		_hud.set_status(_vote_hint())


func _authored(index: int) -> bool:
	return _authored_duels.has(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_vote_count(count: int, total: int) -> void:
	_on_vote_count(count, total)


func _on_vote_count(count: int, total: int) -> void:
	if not _can_vote:
		_hud.set_status(tr("%d von %d haben abgestimmt") % [count, total])


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(index: int, data: Array, points: Dictionary) -> void:
	_on_reveal(index, data, points)


## data: [Autor links, Autor rechts, Stimmen links, rechts, Punkte links, rechts, Abräumer-Seite,
## gleiche Pointe, Ersatzpointe links, rechts]
func _on_reveal(_index: int, data: Array, points: Dictionary) -> void:
	_stage = Stage.REVEAL
	_time_left = 0.0
	_can_vote = false
	_points = points.duplicate()
	var winner := -1
	if data[2] != data[3] and not data[7]:
		winner = 0 if data[2] > data[3] else 1
	var sides: Array = []
	for side in 2:
		var id: int = data[side]
		var note := ""
		if data[8 + side]:
			note = tr("Ersatzpointe vom Spiel, keine Punkte")
		elif data[6] == side:
			note = tr("ABRÄUMER! Alle Stimmen, +%d Bonus") % (Rules.SWEEP_BONUS * Rules.round_factor(_round))
		sides.append({ "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "votes": data[2 + side],
				"points": data[4 + side], "note": note })
		_step_forward(id, side, winner == side, winner == 1 - side or data[7])
	var status := tr("Gleiche Pointe! Keiner bekommt Punkte.") if data[7] else \
			(tr("Unentschieden!") if winner < 0 else tr("%s gewinnt das Duell!") % get_player_name(data[winner]))
	_hud.show_reveal(sides, winner, status)
	var votes := maxf(1.0, data[2] + data[3])
	_scenery.reveal([data[2] / votes, data[3] / votes], data[6] >= 0, MIC_SPOTS[maxi(0, winner)], winner >= 0)
	Sfx.play("falsch" if data[7] else ("jubel" if data[6] >= 0 else "richtig"), -10.0, 0.0, self)
	_refresh_scores()


@rpc("authority", "call_remote", "reliable")
func _rpc_done(points: Dictionary) -> void:
	_on_done(points)


func _on_done(points: Dictionary) -> void:
	_stage = Stage.DONE
	_points = points.duplicate()
	_home_all()
	var best := -1
	for id: int in _points:
		best = maxi(best, _points[id])
	for id: int in _characters:
		var won: bool = _points.has(id) and _points[id] == best
		_characters[id].anim = "cheer" if won else "idle"
		if won:
			_scenery.finale((_characters[id] as Character).global_position)
	Sfx.play("gong", -8.0, 0.0, self)
	_hud.set_header("Schluss!")
	_hud.show_message("Das war das Pointen-Battle!", "Die meisten Punkte gewinnen.")
	_refresh_scores()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_points.erase(id)
	if _characters.has(id):
		_characters[id].queue_free()
		_characters.erase(id)
	_refresh_scores()


# --- Clients: Eingaben -----------------------------------------------------------------

func _submit_answer(text: String) -> void:
	if _stage != Stage.ANSWER or _my_prompts.is_empty() or not is_participant():
		return
	var index: int = _my_prompts.pop_front()[0]
	if not _authored_duels.has(index):
		_authored_duels.append(index)
	Sfx.play("einloggen", -12.0, 0.0, self)
	if CmdLine.has_flag("bot"):
		NetworkManager.log_info("Pointen-Battle: Pointe abgeschickt: " + text)
	rpc_server(&"_rpc_answer", _round, index, text)
	_show_next_prompt()


## Text ohne Enter als Entwurf melden, damit er bei Zeitablauf nicht verloren ist.
func _send_draft() -> void:
	if _my_prompts.is_empty() or not is_participant():
		return
	var text := Rules.clean_answer(_hud.draft(), _short)
	if text == _draft_sent:
		return
	_draft_sent = text
	var index: int = _my_prompts[0][0]
	_authored_duels.erase(index)
	if text != "":
		_authored_duels.append(index)
	rpc_server(&"_rpc_draft", _round, index, text)


func _submit_vote(side: int) -> void:
	if _stage != Stage.VOTE or not _can_vote:
		return
	_can_vote = false
	_hud.mark_vote(side)
	Sfx.play("druck", -12.0, 0.0, self)
	if CmdLine.has_flag("bot"):
		NetworkManager.log_info("Pointen-Battle: Stimme abgegeben")
	rpc_server(&"_rpc_vote", _duel_index, side)


# --- Darstellung -----------------------------------------------------------------------

func _refresh_scores() -> void:
	if _hud == null:
		return
	var entries: Array = []
	for id in players:
		if _points.has(id):
			entries.append([get_player_name(id), _points[id], NetworkManager.get_player_color(id), id == local_id(), id])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	_hud.set_scores(entries)


func _build_figures(ids: Array[int]) -> void:
	var spacing := minf(1.3, ROW_WIDTH / maxf(1.0, ids.size() - 1.0))
	for i in ids.size():
		var character: Character = CharacterScene.instantiate()
		_figures.add_child(character)
		character.setup_for_player(ids[i])
		var home := Vector3((i - (ids.size() - 1) / 2.0) * spacing, 0, 0)
		character.position = home
		character.rotation.y = FACE_AUDIENCE
		_homes[ids[i]] = home
		_characters[ids[i]] = character


## Autor tritt bei der Auflösung ans Mikrofon.
func _step_forward(id: int, side: int, won: bool, lost: bool) -> void:
	_spots[side].light_energy = 6.0
	if not _characters.has(id):
		return
	var character: Character = _characters[id]
	character.position = MIC_SPOTS[side] + Vector3(0, 0, -0.45)
	character.rotation.y = FACE_AUDIENCE
	character.anim = "cheer" if won else ("crouch" if lost else "idle")


func _home_all() -> void:
	_scenery.calm()
	for spot in _spots:
		spot.light_energy = 0.0
	for id: int in _characters:
		_characters[id].position = _homes[id]
		_characters[id].anim = "idle"


# --- Testbots (--bot) ------------------------------------------------------------------

func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant():
		return
	if _stage == Stage.ANSWER and not _my_prompts.is_empty() and _bot_answer_timer >= 0.0:
		_bot_answer_timer -= delta
		if _bot_answer_timer < 0.0:
			_submit_answer(Rules.clean_answer(Rules.bot_answers(_language).pick_random(), _short))
	if _stage == Stage.VOTE and _can_vote and _bot_vote_timer >= 0.0:
		_bot_vote_timer -= delta
		if _bot_vote_timer < 0.0:
			_submit_vote(randi() % 2)
