extends Minigame
## Dateinamen-Raten: Alle sehen einen rätselhaften, frei erfundenen Dateinamen. Jeder tippt heimlich eine falsche Erklärung,
## dann stehen alle Bluffs gemischt mit der Wahrheit da, und jeder stimmt ab. Punkte für die Wahrheit und für jeden, der auf den
## eigenen Bluff hereinfällt. Danach öffnet sich die Datei. Drei Runden, die letzte zählt doppelt.
##
## Netz: Den Ablauf führt allein der Server. Er schickt den Dateinamen (_rpc_file), sammelt Erklärungen (_rpc_answer) und mischt sie
## (rules.gd). An die Spieler gehen dann nur die Texte und die Nummer der eigenen Karte (_rpc_options): welche Karte wahr ist, von wem die
## anderen sind und wer wofür gestimmt hat, steht erst in _rpc_reveal. Gemischt wird mit eigenem Zufall des Servers, nie aus round_seed,
## denn den kennen alle Clients.
##
## Sprache: Alle lesen die Dateien in der Serversprache, egal wie ihre Menüs eingestellt sind.

const Rules := preload("res://minigames/dateinamen_raten/rules.gd")
const Desk := preload("res://minigames/dateinamen_raten/desk.gd")
const DesktopHud := preload("res://minigames/dateinamen_raten/desktop_hud.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Stage { WAIT, WRITE, VOTE, REVEAL, DONE }

const WRITE_TIME := 45.0
## Danach wartet der Server noch so lange auf die letzten Entwürfe (Laufzeit im Netz).
const DRAFT_GRACE := 0.5
## Ab so viel Restzeit schickt jeder, was noch ohne Enter im Feld steht (alle DRAFT_INTERVAL s, wenn es neu ist).
const DRAFT_FROM := 3.0
const DRAFT_INTERVAL := 0.25
## Zum Lesen und Abstimmen: ein Grundbetrag und je Karte etwas dazu.
const VOTE_TIME := 12.0
const VOTE_TIME_PER_OPTION := 1.6
## Kurze Pause, wenn alle fertig sind, bevor es weitergeht.
const HURRY_TIME := 0.8
## Auflösung: erst die Stimmen nacheinander, dann die Wahrheit, dann öffnet sich die Datei.
const DOTS_FROM := 0.3
const DOT_STEP := 0.2
const TRUTH_AFTER := 0.6
const OPEN_AFTER := 2.6
const OPEN_TIME := 4.6
const FINALE_TIME := 4.0
## Testbots: Chance (Stärke mittel), dass der Bot die Wahrheit erkennt.
const BOT_KNOWS := 0.4
## Drehung der Figuren zur Kamera: Eine Figur blickt bei 0 nach −Z.
const FACE_CAMERA := PI

@onready var _hud_layer: CanvasLayer = $HUD
@onready var _figures: Node3D = $Figures
@onready var _camera: Camera3D = $Camera

var _hud: DesktopHud
var _desk: Desk
var _finale: Node
var _stage := Stage.WAIT
var _round := 0
var _time_left := 0.0
var _points: Dictionary = {} # Peer-ID -> Punkte (Clients: zuletzt gemeldet)
var _characters: Dictionary = {} # Peer-ID -> Character
var _homes: Dictionary = {} # Peer-ID -> Platz auf der Tastatur
var _hops: Array[Tween] = []
## Serversprache beim Aufbau. Bleibt bis zum Ende, damit benutzte Dateien immer zur selben Liste gehören.
var _language := Languages.ORIGINAL
var _file_name := ""
var _texts: Array = [] # Karten der Abstimmung
var _can_type := false
var _can_vote := false
var _done: Array = [] # wer in dieser Phase schon fertig ist
var _draft_sent := ""
var _draft_wait := 0.0
## Auflösung auf diesem Rechner
var _reveal: Dictionary = {}
var _reveal_time := 0.0
var _reveal_step := 0

# Nur Server
var _active: Array[int] = []
var _used: Array[int] = [] # schon benutzte Dateien, Plätze in Rules.files(_language)
var _typed: Dictionary = {} # Peer-ID -> abgeschickte Erklärung
var _drafts: Dictionary = {}
var _options: Array = []
var _votes: Dictionary = {} # Peer-ID -> Karte
var _found: Array = [] # wer die Wahrheit selbst getippt hat
var _timer := 0.0
var _rng := RandomNumberGenerator.new()

# Nur Testbots
var _bot_timer := -1.0


# --- Lebenszyklus ----------------------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_language = GameManager.server_language
	_active = p_players.duplicate()
	for id in p_players:
		_points[id] = 0
	if is_server():
		_rng.randomize()
	_finale = Finale.make(self)
	_finale.move_camera = false # sonst sucht sie sich den freien Blick hinter der Tastatur, von dort sieht man nur Rücken
	_desk = Desk.new()
	add_child(_desk)
	var homes := Desk.places(p_players.size())
	_desk.build(self, p_players, homes)
	_build_figures(p_players, homes)
	_hud = DesktopHud.new()
	_hud_layer.add_child(_hud)
	_hud.text_submitted.connect(_submit_text)
	_hud.option_pressed.connect(_submit_vote)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	_refresh_scores()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _stage == Stage.WAIT: # sonst kam die erste Nachricht des Servers schon vorher an
		_hud.show_message("Gleich geht's los …")
	if is_server():
		_begin_round(0)


## Bildschirm in der Welt und Anzeige liegen genau übereinander: Bis 16:9 zählt die Höhe, schmaler die Breite (wie im Fenster selbst).
func _fit_camera() -> void:
	var area := get_viewport().get_visible_rect().size
	if area.x / maxf(1.0, area.y) >= 16.0 / 9.0 - 0.001:
		_camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_camera.fov = Desk.FOV
	else:
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(Desk.FOV / 2.0)) * 16.0 / 9.0))


func on_player_left(id: int) -> void:
	_active.erase(id)
	_points.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _stage in [Stage.WAIT, Stage.DONE]:
		return
	if is_last_party():
		_server_end()
	elif _stage == Stage.WRITE and _all_typed() or _stage == Stage.VOTE and _all_voted():
		_timer = minf(_timer, HURRY_TIME)


func force_finish() -> void:
	_stage = Stage.DONE
	if not _finale.finish_now():
		finish(make_ranking(_points))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _stage in [Stage.WRITE, Stage.VOTE]:
		var before := _time_left
		_time_left = maxf(0.0, _time_left - delta)
		if _can_type or _can_vote:
			Sfx.countdown(before, _time_left, self)
		if _can_type and _time_left <= DRAFT_FROM:
			_draft_wait -= delta
			if _draft_wait <= 0.0 or before > 0.0 and _time_left <= 0.0:
				_draft_wait = DRAFT_INTERVAL
				_send_draft()
		_bot_tick(delta)
	elif _stage == Stage.REVEAL:
		_reveal_tick(delta)
	_hud.set_time(_time_left, _stage in [Stage.WRITE, Stage.VOTE])
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _stage not in [Stage.WAIT, Stage.DONE]:
		_timer -= delta
		if _timer <= 0.0:
			_server_next()


# --- Server: Ablauf ----------------------------------------------------------------------------------

func _server_next() -> void:
	match _stage:
		Stage.WRITE:
			_start_vote()
		Stage.VOTE:
			_server_reveal()
		Stage.REVEAL:
			if _round + 1 < Rules.ROUNDS:
				_begin_round(_round + 1)
			else:
				_server_end()


## Lost eine Datei aus, die in dieser Partie noch nicht dran war.
func _begin_round(round_index: int) -> void:
	var files := Rules.files(_language)
	var free: Array[int] = []
	for i in files.size():
		if not _used.has(i):
			free.append(i)
	_used.append(free[_rng.randi_range(0, free.size() - 1)])
	_typed.clear()
	_drafts.clear()
	_votes.clear()
	_found.clear()
	_options.clear()
	_timer = WRITE_TIME + DRAFT_GRACE
	var file_name: String = files[_used[-1]]["name"]
	NetworkManager.log_info("Dateinamen-Raten: Runde %d von %d, %s" % [round_index + 1, Rules.ROUNDS, file_name])
	_on_file(round_index, file_name, WRITE_TIME)
	rpc_clients(&"_rpc_file", round_index, file_name, WRITE_TIME)


func _file() -> Dictionary:
	return Rules.files(_language)[_used[-1]]


## Client -> Server: eigene Erklärung, zählt einmal.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_answer(round_index: int, text: String) -> void:
	if is_server():
		_server_answer(get_sender_id(), round_index, text)


func _may_type(id: int, round_index: int) -> bool:
	return _stage == Stage.WRITE and round_index == _round and _active.has(id) and not _typed.has(id)


func _server_answer(id: int, round_index: int, text: String) -> void:
	var clean := Rules.clean(text)
	if clean == "" or not _may_type(id, round_index):
		return
	_typed[id] = clean
	_on_done(_typed.keys(), _active.size())
	rpc_clients(&"_rpc_done", _typed.keys(), _active.size())
	if _all_typed():
		_timer = minf(_timer, HURRY_TIME)


## Client -> Server: was kurz vor Zeitablauf noch ohne Enter im Feld steht. Zählt erst, wenn die Zeit um ist.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_draft(round_index: int, text: String) -> void:
	if is_server():
		_server_draft(get_sender_id(), round_index, text)


func _server_draft(id: int, round_index: int, text: String) -> void:
	if _may_type(id, round_index):
		_drafts[id] = Rules.clean(text)


func _all_typed() -> bool:
	return _active.all(func(id: int) -> bool: return _typed.has(id))


func _start_vote() -> void:
	for id: int in _drafts:
		if not _typed.has(id) and _drafts[id] != "":
			_typed[id] = _drafts[id]
	# Wer gegangen ist, bekommt keinen Ersatz; was er getippt hat, bleibt dabei
	var writers := players.filter(func(id: int) -> bool: return _active.has(id) or _typed.has(id))
	_options = Rules.build_options(_file(), _typed, writers, Rules.spares(_language), _rng, _found)
	for option in _options:
		if option["auto"] and not option["authors"].is_empty():
			NetworkManager.log_info("Dateinamen-Raten: Ersatz-Bluff für " + get_player_name(option["authors"][0]))
	var texts := _options.map(func(option: Dictionary) -> String: return option["text"])
	var time := VOTE_TIME + VOTE_TIME_PER_OPTION * texts.size()
	_timer = time
	var send := func(peer: int) -> Array:
		var own := Rules.own_option(_options, peer)
		return [_round, texts, own, own >= 0 and _options[own]["auto"], _active.has(peer), time]
	_on_options.callv(send.call(local_id()))
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, &"_rpc_options"] + send.call(peer))


## Client -> Server: Stimme für eine Karte.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(round_index: int, option: int) -> void:
	if is_server():
		_server_vote(get_sender_id(), round_index, option)


func _server_vote(id: int, round_index: int, option: int) -> void:
	if _stage != Stage.VOTE or round_index != _round or option < 0 or option >= _options.size() or not _active.has(id) \
			or _votes.has(id) or _options[option]["authors"].has(id):
		return
	_votes[id] = option
	_on_done(_votes.keys(), _active.size())
	rpc_clients(&"_rpc_done", _votes.keys(), _active.size())
	if _all_voted():
		_timer = minf(_timer, HURRY_TIME)


func _all_voted() -> bool:
	return _active.all(func(id: int) -> bool: return _votes.has(id))


func _server_reveal() -> void:
	var gains := Rules.score(_options, _votes, _round)
	for id: int in gains:
		if _points.has(id):
			_points[id] += gains[id]
	var truth := 0
	for i in _options.size():
		if _options[i]["truth"]:
			truth = i
	var data := {
		"truth": truth, "votes": _votes.duplicate(), "gains": gains, "found": _found.duplicate(), "art": _file()["art"],
		"authors": _options.map(func(option: Dictionary) -> Array: return option["authors"]),
		"auto": _options.map(func(option: Dictionary) -> bool: return option["auto"]),
	}
	_timer = _open_at(_votes.size()) + OPEN_TIME
	var right := _votes.values().count(truth)
	NetworkManager.log_info("Dateinamen-Raten: Auflösung %d: „%s“, %d von %d richtig" % [_round + 1, _options[truth]["text"], right, _votes.size()])
	_on_reveal(_round, data, _points)
	rpc_clients(&"_rpc_reveal", _round, data, _points)


## Wann nach Beginn der Auflösung die Wahrheit erscheint und wann sich die Datei öffnet.
static func _truth_at(votes: int) -> float:
	return DOTS_FROM + DOT_STEP * votes + TRUTH_AFTER


static func _open_at(votes: int) -> float:
	return _truth_at(votes) + OPEN_AFTER


func _server_end() -> void:
	if _stage == Stage.DONE:
		return
	var text := PackedStringArray()
	var best := 0
	for id: int in _points:
		text.append("%s %d" % [get_player_name(id), _points[id]])
		best = maxi(best, _points[id])
	NetworkManager.log_info("Dateinamen-Raten: Endstand " + ", ".join(text))
	_on_end(_points)
	rpc_clients(&"_rpc_end", _points)
	# Wer gegangen ist, steht immer hinten, auch wenn sonst niemand Punkte hat
	var values := _points.duplicate()
	for id in players:
		if not values.has(id):
			values[id] = -1
	_finale.play(make_ranking(values), Loc.msg_n("mit %d Punkt", "mit %d Punkten", best), FINALE_TIME)


# --- Clients: Empfang ----------------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_file(round_index: int, file_name: String, time: float) -> void:
	_on_file(round_index, file_name, time)


func _on_file(round_index: int, file_name: String, time: float) -> void:
	_stage = Stage.WRITE
	_round = round_index
	_file_name = file_name
	_time_left = time
	_can_type = is_participant()
	_can_vote = false
	_draft_sent = ""
	_draft_wait = 0.0
	_done.clear()
	_calm()
	Sfx.play("frage", -8.0, 0.0, self)
	_hud.set_round(tr("Datei %d von %d") % [round_index + 1, Rules.ROUNDS])
	_hud.show_file(file_name, _can_type, not CmdLine.has_flag("bot"))
	if Rules.round_factor(round_index) > 1:
		_hud.set_status(tr("Letzte Datei: Alles zählt doppelt!"))
	else:
		_hud.set_status(tr("Niemand kennt die Datei. Bluff die anderen!") if _can_type else tr("Die Spieler denken sich ihre Bluffs aus …"))
	if CmdLine.has_flag("bot"): # tools/dateinamen_raten_lauf.sh vergleicht, ob alle dasselbe lesen
		NetworkManager.log_info("Dateinamen-Raten: Anzeige %d: %s" % [round_index + 1, file_name])
		_bot_timer = BotLevel.reaction(randf_range(2.0, 7.0))


@rpc("authority", "call_remote", "reliable")
func _rpc_done(ids: Array, total: int) -> void:
	_on_done(ids, total)


## Wer in dieser Phase fertig ist: Seine Taste leuchtet, und die Figur hüpft.
func _on_done(ids: Array, total: int) -> void:
	for id: int in ids:
		if not _done.has(id) and _characters.has(id):
			_desk.press(id)
			_hop(id)
	_done = ids.duplicate()
	if _stage == Stage.WRITE:
		_hud.set_status(tr("%d von %d sind fertig") % [ids.size(), total])
	elif _stage == Stage.VOTE and not _can_vote:
		_hud.set_status(tr("%d von %d haben abgestimmt") % [ids.size(), total])


@rpc("authority", "call_remote", "reliable")
func _rpc_options(round_index: int, texts: Array, own: int, own_auto: bool, can_vote: bool, time: float) -> void:
	_on_options(round_index, texts, own, own_auto, can_vote, time)


func _on_options(round_index: int, texts: Array, own: int, own_auto: bool, can_vote: bool, time: float) -> void:
	_stage = Stage.VOTE
	_round = round_index
	_texts = texts.duplicate()
	_time_left = time
	_can_type = false
	_can_vote = can_vote
	_done.clear()
	_calm()
	Sfx.play("antwort", -10.0, 0.0, self)
	_hud.show_options(_file_name, texts, own, own_auto, can_vote)
	_hud.set_status(tr("Welche Erklärung stimmt? Klick sie an!") if can_vote else tr("Die anderen stimmen ab …"))
	if CmdLine.has_flag("bot"):
		NetworkManager.log_info("Dateinamen-Raten: Karten %d: %s" % [round_index + 1, " | ".join(texts)])
		_bot_timer = BotLevel.reaction(randf_range(2.0, 6.0))
		_bot_own = own


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(round_index: int, data: Dictionary, points: Dictionary) -> void:
	_on_reveal(round_index, data, points)


## data: { "truth": Karte, "votes": { ID: Karte }, "gains": { ID: Punkte }, "authors": je Karte die IDs, "auto": je Karte,
## "found": IDs, die die Wahrheit getippt haben, "art": Motiv }
func _on_reveal(_round_index: int, data: Dictionary, points: Dictionary) -> void:
	_stage = Stage.REVEAL
	_time_left = 0.0
	_can_vote = false
	_reveal = data
	_reveal["points"] = points.duplicate()
	_reveal_time = 0.0
	_reveal_step = 0
	var voters: Array = []
	for i in _texts.size():
		var colors: Array = []
		for id: int in data["votes"]:
			if data["votes"][id] == i:
				colors.append(NetworkManager.get_player_color(id))
		voters.append(colors)
	_hud.show_voters(voters, DOTS_FROM, DOT_STEP)
	_hud.set_status(tr("Wer ist worauf hereingefallen?"))


func _reveal_tick(delta: float) -> void:
	var before := _reveal_time
	_reveal_time += delta
	var votes: int = _reveal["votes"].size()
	for i in votes:
		var at := DOTS_FROM + DOT_STEP * i
		if before < at and _reveal_time >= at:
			Sfx.play("lampe_tick", -12.0, 0.0, self, 1.0 + 0.04 * i)
	if _reveal_step == 0 and _reveal_time >= _truth_at(votes):
		_reveal_step = 1
		_show_truth()
	elif _reveal_step == 1 and _reveal_time >= _open_at(votes):
		_reveal_step = 2
		_hud.open_file(_file_name, _reveal["art"], _texts[_reveal["truth"]])
		Sfx.play("wusch", -10.0, 0.0, self)
		Sfx.play("lampe_klick", -8.0, 0.0, self)


func _show_truth() -> void:
	var truth: int = _reveal["truth"]
	var votes: Dictionary = _reveal["votes"]
	var gains: Dictionary = _reveal["gains"]
	var authors: Array = []
	var colors: Array = []
	for i in _texts.size():
		var ids: Array = _reveal["authors"][i]
		colors.append(NetworkManager.get_player_color(ids[0]) if not ids.is_empty() and not _reveal["auto"][i] else Color(0.55, 0.52, 0.62))
		var names := " & ".join(ids.map(get_player_name))
		if i == truth:
			authors.append(tr("Die Wahrheit"))
		elif ids.is_empty():
			authors.append(tr("Bluff vom Spiel"))
		else:
			authors.append(tr("Ersatz-Bluff für %s") % names if _reveal["auto"][i] else names)
	_hud.show_reveal(truth, authors, colors)
	_points = _reveal["points"]
	_refresh_scores()
	for id: int in _characters:
		var fooled: bool = votes.has(id) and votes[id] != truth
		_characters[id].anim = "cheer" if gains.has(id) else ("crouch" if fooled else "idle")
		if votes.get(id, -1) == truth:
			_desk.celebrate(_characters[id].global_position, NetworkManager.get_player_color(id))
	var me := local_id()
	var right: bool = votes.get(me, -1) == truth
	Sfx.play("richtig" if right or not votes.has(me) else "falsch", -10.0, 0.0, self)
	_hud.set_status(_result_text(me, truth))


## Was die Auflösung für einen selbst bedeutet, in einer Zeile.
func _result_text(me: int, truth: int) -> String:
	var votes: Dictionary = _reveal["votes"]
	var gain: int = _reveal["gains"].get(me, 0)
	if not is_participant():
		var right := votes.values().count(truth)
		return tr("%d von %d lagen richtig") % [right, votes.size()]
	if not votes.has(me):
		return tr("Nicht abgestimmt. Dein Bluff bringt dir %d Punkte!") % gain if gain > 0 else tr("Nicht abgestimmt!")
	if votes[me] == truth:
		if _reveal["found"].has(me):
			return tr("Du hattest die Wahrheit sogar selbst getippt! +%d") % gain
		return tr("Richtig! +%d") % gain
	var ids: Array = _reveal["authors"][votes[me]]
	var fooled := tr("Reingefallen, der Bluff war vom Spiel!") if ids.is_empty() or _reveal["auto"][votes[me]] \
			else tr("Reingefallen auf %s!") % " & ".join(ids.map(get_player_name))
	return tr("%s Dein Bluff bringt dir +%d") % [fooled, gain] if gain > 0 else fooled


@rpc("authority", "call_remote", "reliable")
func _rpc_end(points: Dictionary) -> void:
	_on_end(points)


func _on_end(points: Dictionary) -> void:
	_stage = Stage.DONE
	_points = points.duplicate()
	_time_left = 0.0
	_can_type = false
	_can_vote = false
	_desk.calm()
	_hud.visible = false # das Schlussbild gehört den Siegern
	_step_forward()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_points.erase(id)
	if _reveal.has("points"):
		_reveal["points"].erase(id)
	if _characters.has(id):
		_characters[id].queue_free()
		_characters.erase(id)
	_desk.remove(id)
	_refresh_scores()


# --- Clients: Eingaben -----------------------------------------------------------------------------------

func _submit_text(text: String) -> void:
	if _stage != Stage.WRITE or not _can_type:
		return
	_can_type = false
	_hud.show_submitted(text)
	Sfx.play("einloggen", -12.0, 0.0, self)
	if CmdLine.has_flag("bot"):
		NetworkManager.log_info("Dateinamen-Raten: Bluff abgeschickt: " + text)
	rpc_server(&"_rpc_answer", _round, text)


## Text ohne Enter als Entwurf melden, damit er bei Zeitablauf nicht verloren ist.
func _send_draft() -> void:
	var text := Rules.clean(_hud.draft())
	if text != _draft_sent:
		_draft_sent = text
		rpc_server(&"_rpc_draft", _round, text)


func _submit_vote(option: int) -> void:
	if _stage != Stage.VOTE or not _can_vote:
		return
	_can_vote = false
	Sfx.play("druck", -12.0, 0.0, self)
	if CmdLine.has_flag("bot"):
		NetworkManager.log_info("Dateinamen-Raten: Stimme abgegeben")
	rpc_server(&"_rpc_vote", _round, option)


# --- Darstellung -------------------------------------------------------------------------------------------

func _refresh_scores() -> void:
	if _hud == null:
		return
	var entries: Array = []
	for id in players:
		if _points.has(id):
			entries.append([get_player_name(id), _points[id], NetworkManager.get_player_color(id), id == local_id(), id])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	_hud.set_scores(entries)


func _build_figures(ids: Array[int], homes: Array[Vector3]) -> void:
	for i in ids.size():
		var character: Character = CharacterScene.instantiate()
		_figures.add_child(character)
		character.setup_for_player(ids[i])
		character.position = homes[i]
		character.rotation.y = FACE_CAMERA
		if ids.size() > 2: # sonst stoßen lange Namen aneinander
			(character.get_node("Model/NameTag") as Label3D).pixel_size *= 0.8
		_homes[ids[i]] = homes[i]
		_characters[ids[i]] = character


func _hop(id: int) -> void:
	var character: Character = _characters[id]
	var home: Vector3 = _homes[id]
	character.anim = "cheer"
	var tween := character.create_tween()
	_hops.append(tween)
	tween.tween_property(character, "position:y", home.y + 0.45, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(character, "position:y", home.y, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(0.25)
	tween.tween_callback(func() -> void:
		if _stage in [Stage.WRITE, Stage.VOTE]:
			character.anim = "idle")


func _stop_hops() -> void:
	for tween in _hops:
		tween.kill()
	_hops.clear()


## Schlussbild: Die Sieger treten vor die Tastatur, und die Kamera fährt vor sie. Sind es zu viele, bleiben alle stehen.
func _step_forward() -> void:
	var best := -1
	for id: int in _points:
		best = maxi(best, _points[id])
	var winners := _characters.keys().filter(func(id: int) -> bool: return _points.get(id, -1) == best)
	var front := winners.size() <= 4
	_stop_hops() # wer gerade noch hüpft, landete sonst wieder auf seiner Taste
	for id: int in _characters:
		_characters[id].anim = "cheer" if winners.has(id) else "idle"
		_characters[id].position = _homes[id]
	if front:
		for i in winners.size():
			_characters[winners[i]].position = Desk.WINNERS + Vector3((i - (winners.size() - 1) / 2.0) * 1.5, 0, 0)
	if NetworkManager.is_dedicated_server():
		return
	var there := Desk.WINNERS + Vector3(0, 1.9, 4.2 + 0.5 * winners.size()) if front else Vector3(0, 3.4, 11.0)
	var look := Transform3D(Basis.IDENTITY, there).looking_at((Desk.WINNERS if front else Vector3.ZERO) + Vector3.UP * 0.75)
	var tween := _camera.create_tween()
	tween.tween_property(_camera, "transform", look, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _calm() -> void:
	_desk.calm()
	_stop_hops()
	for id: int in _characters:
		_characters[id].anim = "idle"
		_characters[id].position = _homes[id]


# --- Testbots (--bot) ---------------------------------------------------------------------------------------

var _bot_own := -1


## Nimmt einen vorbereiteten Bluff der Datei (jeder Bot nach seinem Platz einen anderen) und erkennt die Wahrheit nur manchmal. Beides
## schlägt er in den eigenen Spieldateien nach, der Server verrät ihm nichts.
func _bot_tick(delta: float) -> void:
	if _bot_timer < 0.0 or not CmdLine.has_flag("bot") or not (_can_type or _can_vote):
		return
	_bot_timer -= delta
	if _bot_timer >= 0.0:
		return
	var known := Rules.files(_language).filter(func(file: Dictionary) -> bool: return file["name"] == _file_name)
	if _can_type:
		var bluffs: Array = known[0]["bluffs"] if not known.is_empty() else Rules.spares(_language)
		_submit_text(Rules.clean(bluffs[(players.find(local_id()) + _round) % bluffs.size()]))
		return
	var pick := _texts.find(known[0]["truth"]) if not known.is_empty() and BotLevel.hits(BOT_KNOWS) else -1
	if pick < 0:
		var others := range(_texts.size()).filter(func(i: int) -> bool: return i != _bot_own)
		pick = others.pick_random()
	_hud.mark_vote(pick)
	_submit_vote(pick)
