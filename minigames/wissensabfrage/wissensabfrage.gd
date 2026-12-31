extends Minigame
## Wissensabfrage: Alle sitzen in Sesseln im Kreis (Teams nebeneinander) und
## beantworten Allgemeinwissensfragen – 4 Antworten oder Schätzfrage per Schieberegler.
##
## Solo: Jeder hat SOLO_LIVES Leben. Wer falsch (oder gar nicht) antwortet, verliert
##       eins; ohne Leben ist man raus und der Sessel versinkt. Liegen alle falsch,
##       verliert niemand ein Leben. Bei Schätzfragen verliert nur, wer am weitesten
##       daneben liegt. Nach SOLO_QUESTIONS Fragen gewinnt, wer die meisten Leben hat.
## Team (2-4 gleich große Teams): TEAM_QUESTIONS Fragen für alle, es gibt Punkte. Auswahlfrage: Anteil richtiger
##       Antworten im Team x 100. Schätzfrage: durchschnittliche Genauigkeit x 100.
##       Die letzte Frage zählt doppelt. Mehr Punkte gewinnt.
##
## Server: wählt Fragen, sammelt Antworten, wertet aus. Die Lösung erfahren die
## Clients erst bei der Auflösung. Über das Netz gehen Kennung und Reihenfolge der Antworten, die Texte
## setzt jeder Rechner in seiner Sprache ein (QuestionBank.localized).

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const QuestionBank := preload("res://minigames/wissensabfrage/question_bank.gd")
const Teams := preload("res://core/teams.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

## Testbots: Wahrscheinlichkeit (Stärke mittel), dass der Bot die Antwort weiß.
const BOT_KNOWS := 0.55
const SOLO_QUESTIONS := 15
const SOLO_LIVES := 3
const TEAM_QUESTIONS := 8
const CHOICE_TIME := 15.0
const ESTIMATE_TIME := 20.0
const REVEAL_TIME := 6.0
## Pause vor der ersten Frage.
const FIRST_QUESTION_DELAY := 1.0
## Schätzfrage im Einzelspiel (nur 1 Spieler): Leben weg, wenn weiter als das daneben
## (Anteil der Reglerbreite).
const SOLO_ESTIMATE_TOLERANCE := 0.1
## Schätzfrage im Team: ab diesem Abstand (Anteil der Reglerbreite) gibt es 0 Punkte.
const ESTIMATE_ZERO_DISTANCE := 0.25
const Studio := preload("res://minigames/wissensabfrage/studio.gd")
const LETTERS: Array[String] = ["A", "B", "C", "D"]

enum State { WAITING, QUESTION, REVEAL, DONE }

@onready var _hud: QuizHud = %Hud
@onready var _seats_root: Node3D = $Seats
@onready var _camera: Camera3D = $Camera
@onready var _symbol: Label3D = $Center/Symbol

var _state := State.WAITING
var _studio: Studio
## Aktuelle Frage, wie die Clients sie kennen (ohne Lösung), mit den Texten in der eigenen Sprache.
var _current: Dictionary = {}
var _time_left := 0.0
## Noch im Spiel (Solo) bzw. noch verbunden (Team).
var _alive: Array[int] = []
var _answered: Array[int] = []
var _team_totals: Array = []
## Solo: Peer-ID -> verbleibende Leben
var _lives: Dictionary = {}
## Peer-ID -> { chair, character, bubble, lamp }
var _seats: Dictionary = {}
var _own_answer = null

# Nur Server
var _questions: Array = []
var _number := 0
var _correct_index := -1
var _answers: Dictionary = {} # Peer-ID -> Wert (Index bzw. Zahl)
var _out_at: Dictionary = {} # Peer-ID -> Nummer der Frage, bei der er raus ist
var _timer := 0.0

# Nur Testbots
var _bot_timer := -1.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_alive = p_players.duplicate()
	for team in teams:
		_team_totals.append(0)
	if not is_team_mode():
		for id in p_players:
			_lives[id] = SOLO_LIVES
	_studio = Studio.new()
	add_child(_studio)
	_studio.build(self)
	_symbol.font = PartyTheme.TitleFont
	_build_circle()
	_hud.answer_submitted.connect(_submit_answer)
	_hud.set_scores(_scores_text())
	_hud.show_waiting("Gleich geht's los …")
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	if is_server():
		_questions = QuestionBank.pick(TEAM_QUESTIONS if is_team_mode() else SOLO_QUESTIONS)


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_timer = FIRST_QUESTION_DELAY


func on_player_left(id: int) -> void:
	_alive.erase(id)
	_answers.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _state == State.QUESTION:
		_hurry_if_all_answered()


func force_finish() -> void:
	_finish_game()
	finish_now()


func _process(delta: float) -> void:
	_symbol.rotate_y(delta * 0.8)
	if _state == State.QUESTION:
		_time_left = maxf(0.0, _time_left - delta)
		if _alive.has(local_id()) and _own_answer == null:
			Sfx.countdown(_time_left + delta, _time_left, self)
		_hud.set_time(_time_left, _current.get("time", 1.0))
		_studio.set_time(_time_left / maxf(_current.get("time", 1.0), 0.01))
		_bot_tick(delta)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE:
		_timer -= delta
		if _timer <= 0.0:
			_server_next_step()


# --- Server: Ablauf ----------------------------------------------------------------

func _server_next_step() -> void:
	match _state:
		State.WAITING:
			_ask_next()
		State.QUESTION:
			_reveal()
		State.REVEAL:
			if _is_over():
				_finish_game()
			else:
				_ask_next()


func _ask_next() -> void:
	if _number >= _questions.size():
		_finish_game()
		return
	var q: Dictionary = _questions[_number]
	_number += 1
	_answers.clear()
	var data := _question_data(q)
	_timer = data["time"]
	_on_question(data)
	rpc_clients(&"_rpc_question", data)


## Was die Clients zur Frage bekommen: Kennung und Reihenfolge statt Texten, und nichts über die Lösung.
func _question_data(q: Dictionary) -> Dictionary:
	var data := {
		"number": _number, "total": _questions.size(), "type": q["type"],
		"id": q["id"], "difficulty": int(q["difficulty"]),
		"double": is_team_mode() and _number == _questions.size(),
	}
	if q["type"] == "choice":
		var order := range(4)
		order.shuffle()
		_correct_index = QuestionBank.correct_index(q, order)
		data["order"] = order
		data["time"] = CHOICE_TIME
	else:
		data["min"] = float(q["min"])
		data["max"] = float(q["max"])
		data["scale"] = q.get("scale", "linear")
		data["time"] = ESTIMATE_TIME
	return data


@rpc("any_peer", "call_remote", "reliable")
func _rpc_answer(number: int, value: float) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if _state != State.QUESTION or number != _number or not _alive.has(id) or _answers.has(id) \
			or not is_finite(value):
		return
	if _current["type"] == "choice":
		value = clampi(int(value), 0, 3)
	_answers[id] = value
	_on_answered(id)
	rpc_clients(&"_rpc_answered", id)
	_hurry_if_all_answered()


func _hurry_if_all_answered() -> void:
	for id in _alive:
		if not _answers.has(id):
			return
	_timer = minf(_timer, 0.8)


func _reveal() -> void:
	var q: Dictionary = _questions[_number - 1]
	var result := { "answers": _answers.duplicate(), "out": [], "lost": [], "team_points": [] }
	var is_choice: bool = q["type"] == "choice"
	result["correct"] = _correct_index if is_choice else float(q["answer"])

	if is_team_mode():
		var factor := 2 if _number == _questions.size() else 1
		for i in teams.size():
			var members: Array = teams[i].filter(func(id: int) -> bool: return _alive.has(id))
			var sum := 0.0
			for id: int in members:
				sum += _points_for(q, _answers.get(id))
			var points := roundi(sum / members.size()) * factor if not members.is_empty() else 0
			_team_totals[i] += points
			result["team_points"].append(points)
		result["team_totals"] = _team_totals.duplicate()
	else:
		result["lost"] = _solo_life_losses(q)
		for id: int in result["lost"]:
			_lives[id] -= 1
			if _lives[id] <= 0:
				result["out"].append(id)
				_out_at[id] = _number
				NetworkManager.log_info("Wissensabfrage: %s ist raus (Frage %d)" % [get_player_name(id), _number])
		result["lives"] = _lives.duplicate()
	_timer = REVEAL_TIME
	_on_reveal(result)
	rpc_clients(&"_rpc_reveal", result)


## Punkte (0..100) eines Spielers für eine Frage im Team-Modus.
func _points_for(q: Dictionary, answer) -> float:
	if answer == null:
		return 0.0
	if q["type"] == "choice":
		return 100.0 if int(answer) == _correct_index else 0.0
	return 100.0 * maxf(0.0, 1.0 - QuestionBank.distance(q, answer, q["answer"]) / ESTIMATE_ZERO_DISTANCE)


## Wer verliert im Solo-Modus bei dieser Frage ein Leben?
func _solo_life_losses(q: Dictionary) -> Array[int]:
	var single := players.size() == 1
	var out: Array[int] = []
	if q["type"] == "choice":
		for id in _alive:
			if _answers.get(id, -1) != _correct_index:
				out.append(id)
	else:
		var distance := {}
		for id in _alive:
			distance[id] = QuestionBank.distance(q, _answers[id], q["answer"]) if _answers.has(id) else INF
		if single:
			for id in _alive:
				if distance[id] > SOLO_ESTIMATE_TOLERANCE:
					out.append(id)
		else:
			var worst := -1.0
			for id in _alive:
				worst = maxf(worst, distance[id])
			for id in _alive:
				if distance[id] == worst or (worst < INF and is_equal_approx(distance[id], worst)):
					out.append(id)
	# Liegen alle falsch, verliert niemand ein Leben (außer man spielt allein).
	if not single and out.size() == _alive.size():
		out.clear()
	return out


func _is_over() -> bool:
	if _number >= _questions.size():
		return true
	if is_team_mode():
		return false
	return _alive.is_empty() if players.size() == 1 else _alive.size() <= 1


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var text := {}
	var ranking: Array
	var winners: Array[int] = []
	if is_team_mode():
		var best: int = _team_totals.max()
		var best_teams: Array = []
		for i in teams.size():
			if _team_totals[i] == best:
				best_teams.append(group_label(i))
				for id: int in teams[i]:
					winners.append(id)
		var totals := " : ".join(_team_totals.map(func(t: int) -> String: return str(t)))
		if best_teams.size() == teams.size():
			text = Loc.msg("Unentschieden!  %s", [totals])
		else:
			text = Loc.msg_n("%s gewinnt!  %s", "%s gewinnen!  %s", best_teams.size(), [Loc.list(best_teams, " & "), totals])
		ranking = make_team_ranking(_team_totals)
	else:
		# Wer später rausfliegt, ist besser; Übrige nach verbleibenden Leben.
		var score := {}
		var most_lives := 0
		for id in players:
			score[id] = _out_at.get(id, 1000 + _lives.get(id, 0))
		for id in _alive:
			most_lives = maxi(most_lives, _lives[id])
		for id in _alive:
			if _lives[id] == most_lives:
				winners.append(id)
		var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
		if names.is_empty():
			text = Loc.msg("Alle sind raus!")
		elif names.size() == 1:
			text = winner_message(names)
		else:
			text = Loc.msg("%s teilen sich den Sieg!", [Loc.list(names, " & ")])
		ranking = make_ranking(score)
	_on_game_over(text, winners)
	rpc_clients(&"_rpc_game_over", text, winners)
	finish_after(ranking)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_question(data: Dictionary) -> void:
	_on_question(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_answered(id: int) -> void:
	_on_answered(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(result: Dictionary) -> void:
	_on_reveal(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_question(data: Dictionary) -> void:
	_state = State.QUESTION
	_current = QuestionBank.localized(data, GameManager.server_language)
	_time_left = data["time"]
	_answered.clear()
	_own_answer = null
	for seat: Dictionary in _seats.values():
		seat["bubble"].visible = false
		_set_lamp(seat, Color(0.25, 0.25, 0.3), false)
		if seat["character"].anim != "fall":
			seat["character"].anim = "sit"
	Sfx.play("frage", -12.0, 0.0, self)
	var can_answer := _alive.has(local_id())
	var note := ""
	if not is_participant():
		note = tr("Du schaust in dieser Runde zu.")
	elif not can_answer:
		note = tr("Du bist raus – schau den anderen zu.")
	_hud.show_question(_current, can_answer, note)
	_hud.set_answered(0, _alive.size())
	_symbol.text = "?"
	_studio.question(data.get("double", false))
	if can_answer and CmdLine.has_flag("bot"):
		_bot_timer = BotLevel.reaction(randf_range(1.0, 4.0))


func _on_answered(id: int) -> void:
	if not _answered.has(id):
		_answered.append(id)
	if id != local_id():
		Sfx.play("antwort", -20.0, 0.0, self)
	if _seats.has(id):
		_set_lamp(_seats[id], Color(1.0, 0.9, 0.4), true)
	_hud.set_answered(_answered.size(), _alive.size())


func _on_reveal(result: Dictionary) -> void:
	_state = State.REVEAL
	_bot_timer = -1.0
	var answers: Dictionary = result["answers"]
	var is_choice: bool = _current["type"] == "choice"
	var correct = result["correct"]
	var own_sound := "einloggen" # wer nur zuschaut
	var right := 0
	for id: int in _seats:
		var seat: Dictionary = _seats[id]
		if not _alive.has(id):
			continue
		var answer = answers.get(id)
		var good := false
		if answer == null:
			seat["bubble"].text = "–"
		elif is_choice:
			seat["bubble"].text = LETTERS[int(answer)]
			good = int(answer) == int(correct)
		else:
			seat["bubble"].text = QuestionBank.format_guess(_current, answer)
			good = QuestionBank.distance(_current, answer, correct) <= SOLO_ESTIMATE_TOLERANCE
		seat["bubble"].visible = id != local_id() # die eigene Antwort steht schon im HUD
		if not is_team_mode() and not is_choice:
			# Schätzung: rot nur, wer ein Leben verliert
			good = not (result["lost"] as Array).has(id)
		if id == local_id():
			own_sound = "richtig" if good else "falsch"
		_set_lamp(seat, Color(0.3, 0.95, 0.4) if good else Color(1.0, 0.3, 0.25), true)
		if good:
			right += 1
			seat["character"].anim = "cheer"
	Sfx.play(own_sound, -20.0 if own_sound == "falsch" else -11.0, 0.0, self)
	_studio.reveal(right > 0 if own_sound == "einloggen" else own_sound == "richtig", float(right) / maxi(1, answers.size()))
	if result.has("lives"):
		_lives = result["lives"]
		_update_hearts()
	var out: Array = result["out"]
	for id: int in out:
		_alive.erase(id)
		if _seats.has(id):
			_set_lamp(_seats[id], Color(1.0, 0.3, 0.25), true)
			_sink_seat(id)
	if result.has("team_totals"):
		_team_totals = result["team_totals"]
	_hud.set_scores(_scores_text())
	_hud.show_reveal(_current, result, _reveal_names(answers), _own_feedback(result))
	_symbol.text = "!"


func _on_player_left(id: int) -> void:
	_answered.erase(id)
	if _seats.has(id):
		_sink_seat(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_bot_timer = -1.0
	_hud.show_game_over(Loc.render(text))
	var spots: Array[Vector3] = []
	for id: int in winners:
		if _seats.has(id):
			spots.append((_seats[id]["seat"] as Node3D).global_position)
	_studio.finish(spots)
	for id: int in _seats:
		var character: Character = _seats[id]["character"]
		if winners.has(id):
			character.anim = "cheer"
		elif character.anim != "fall":
			character.anim = "sit"


# --- Antworten (lokal) -------------------------------------------------------------

func _submit_answer(value: float) -> void:
	if _state != State.QUESTION or _own_answer != null or not _alive.has(local_id()):
		return
	_own_answer = value
	Sfx.play("einloggen", -12.0, 0.0, self)
	rpc_server(&"_rpc_answer", int(_current["number"]), value)


## Nur Testbots (--bot): nach kurzer Zeit antworten. Mit der Trefferquote der Bot-Stärke
## (mittel 55 %) kennt der Bot die Lösung (aus der Fragendatei), sonst rät er.
func _bot_tick(delta: float) -> void:
	if _bot_timer < 0.0:
		return
	_bot_timer -= delta
	if _bot_timer < 0.0:
		var known := QuestionBank.find(_current["id"]) if BotLevel.hits(BOT_KNOWS) else {}
		if _current["type"] == "choice":
			var pick := randi() % 4
			if not known.is_empty():
				pick = QuestionBank.correct_index(known, _current["order"])
			_submit_answer(pick)
		else:
			var t := randf()
			if not known.is_empty():
				# nah an der Lösung, mit kleinem Fehler (leichter Bot streut weiter)
				t = clampf(QuestionBank.to_slider(_current, known["answer"])
						+ randfn(0.0, BotLevel.aim_error(0.03)), 0.0, 1.0)
			_submit_answer(QuestionBank.from_slider(_current, t))


# --- Darstellung -------------------------------------------------------------------

## Sessel im Kreis aufstellen. Teams sitzen nebeneinander, mit je einer Lücke dazwischen.
func _build_circle() -> void:
	var order: Array = [] # Peer-IDs, -1 = Lücke
	if is_team_mode():
		for team: Array in teams:
			order.append_array(team)
			order.append(-1)
	else:
		order.append_array(players)
	var radius := maxf(3.6, order.size() * 1.5 / TAU)
	var own_angle := PI / 2.0
	for i in order.size():
		var id: int = order[i]
		if id < 0:
			continue
		var angle := PI / 2.0 + TAU * i / order.size()
		var pos := Vector3(cos(angle), 0, sin(angle)) * radius
		var seat := Node3D.new()
		seat.position = pos
		seat.rotation.y = atan2(pos.x, pos.z) # Vorderseite (-Z) zeigt zur Mitte
		_seats_root.add_child(seat)

		var chair: Armchair = ArmchairScene.instantiate()
		seat.add_child(chair)
		var team := get_team_of(id)
		var frame := Teams.team_color(team).darkened(0.35) if team >= 0 else Color(0.32, 0.26, 0.24)
		chair.set_colors(frame, NetworkManager.get_player_color(id).lightened(0.15))

		var character: Character = CharacterScene.instantiate()
		character.position = Armchair.SIT_OFFSET
		seat.add_child(character)
		character.setup_for_player(id)
		character.anim = "sit"

		var hearts := Label3D.new()
		hearts.position = Vector3(0, 2.42, 0) # über dem Namen, unter der Antwort
		hearts.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hearts.no_depth_test = true
		hearts.fixed_size = true
		hearts.pixel_size = 0.0007
		hearts.font_size = 40
		hearts.outline_size = 10
		hearts.modulate = Color(1, 0.3, 0.35)
		hearts.visible = not is_team_mode()
		seat.add_child(hearts)

		var bubble := Label3D.new()
		bubble.position = Vector3(0, 2.85, 0)
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.no_depth_test = true
		bubble.fixed_size = true
		bubble.pixel_size = 0.0009
		bubble.font_size = 56
		bubble.outline_size = 14
		bubble.visible = false
		seat.add_child(bubble)

		var lamp := MeshInstance3D.new()
		var lamp_mesh := SphereMesh.new()
		lamp_mesh.radius = 0.12
		lamp_mesh.height = 0.24
		lamp.mesh = lamp_mesh
		lamp.position = Vector3(0, 1.4, 0.35) # auf der Rückenlehne
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.emission_enabled = true # nie erst im Spiel einschalten (neue Shader-Variante)
		lamp.material_override = lamp_mat
		seat.add_child(lamp)

		_seats[id] = { "seat": seat, "chair": chair, "character": character, "bubble": bubble,
				"lamp": lamp, "hearts": hearts }
		_set_lamp(_seats[id], Color(0.25, 0.25, 0.3), false)
		if id == local_id():
			own_angle = angle

	_update_hearts()

	# Kamera hinter dem eigenen Sessel, Blick über die Mitte auf die anderen
	var back := Vector3(cos(own_angle), 0, sin(own_angle))
	if not is_participant():
		back = Vector3(0, 0, 1)
	_camera.position = back * (radius + 3.6) + Vector3(0, 6.0, 0)
	_camera.look_at(-back * 1.2 + Vector3(0, 0.6, 0))


func _set_lamp(seat: Dictionary, color: Color, glow: bool) -> void:
	var mat: StandardMaterial3D = seat["lamp"].material_override
	mat.albedo_color = color
	mat.emission = color
	mat.emission_energy_multiplier = 1.5 if glow else 0.0


## Sessel samt Figur versinkt im Boden.
func _sink_seat(id: int) -> void:
	var seat: Node3D = _seats[id]["seat"]
	var character: Character = _seats[id]["character"]
	character.anim = "fall"
	Sfx.play("versinken", -14.0, 0.0, self)
	var tween := create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(seat, "position:y", -4.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(seat.hide)


## Herzen über allen Spielern aktualisieren (♥ = übrig, ♡ = verloren).
func _update_hearts() -> void:
	for id: int in _seats:
		var lives: int = _lives.get(id, 0)
		_seats[id]["hearts"].text = "♥".repeat(lives) + "♡".repeat(maxi(0, SOLO_LIVES - lives))
		# Die eigenen Leben stehen im HUD (oben rechts)
		_seats[id]["hearts"].visible = not is_team_mode() and id != local_id()


func _scores_text() -> String:
	if not is_team_mode():
		var text := tr("Noch im Spiel: %d von %d") % [_alive.size(), players.size()]
		if _lives.has(local_id()):
			var lives: int = _lives[local_id()]
			text += "\n" + tr("Deine Leben: %s") % ("♥".repeat(lives) + "♡".repeat(maxi(0, SOLO_LIVES - lives)))
		return text
	var lines: Array[String] = []
	for i in teams.size():
		lines.append("%s  %d" % [tr(Teams.team_name(i)), _team_totals[i]])
	return "\n".join(lines)


## Wer hat was geantwortet? Antwortwert -> Namen (für die Anzeige der Auflösung).
func _reveal_names(answers: Dictionary) -> Array:
	var list: Array = []
	for id: int in answers:
		list.append({ "name": get_player_name(id), "value": answers[id],
				"color": NetworkManager.get_player_color(id) if NetworkManager.players.has(id) else Color.WHITE })
	return list


## Rückmeldung für den lokalen Spieler.
func _own_feedback(result: Dictionary) -> String:
	var id := local_id()
	if not is_participant():
		return ""
	if (result["out"] as Array).has(id):
		return tr("Du bist raus!")
	var answer = (result["answers"] as Dictionary).get(id)
	if is_team_mode():
		var team := get_team_of(id)
		var gained: int = result["team_points"][team] if team >= 0 else 0
		var text := tr("%s +%d Punkte (doppelt!)") if _current.get("double", false) else tr("%s +%d Punkte")
		return text % [tr(Teams.team_name(team)), gained]
	if not _alive.has(id):
		return ""
	var lives: int = _lives.get(id, 0)
	var lives_text := tr("noch 1 Leben!") if lives == 1 else tr("noch %d Leben.") % lives
	if (result["lost"] as Array).has(id):
		if _current["type"] == "estimate":
			return tr("Am weitesten daneben – %s") % lives_text
		return (tr("Keine Antwort – %s") if answer == null else tr("Falsch – %s")) % lives_text
	if _current["type"] == "estimate":
		return tr("Nicht am weitesten daneben – weiter!")
	if answer == null or int(answer) != int(result["correct"]):
		return tr("Alle lagen falsch – niemand verliert ein Leben.")
	return tr("Richtig!")
