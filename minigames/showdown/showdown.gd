extends Minigame
## Showdown: Western-Duell im Turnier (K.-o.-System). Immer zwei stehen sich auf der
## Hauptstraße gegenüber, alle anderen sitzen auf der Tribüne und schauen zu.
## Nach 3–10 s (zufällig) kommt das Signal „ZIEH!“: erst ziehen (Leertaste oder
## Rechtsklick), dann zielen und schießen (Linksklick). Wer vor dem Signal zieht, verliert
## (Fehlstart). Trifft niemand innerhalb von FIGHT_TIME, wird das Duell wiederholt.
## Wertung: wer weiter im Turnier kommt, ist besser; Verlierer derselben Runde teilen sich
## den Platz. Nur solo.
##
## Server: Turnierbaum, Zeitpunkte, prüft Schüsse (Strahl gegen Körperbox).
## Clients: Ego-Sicht für die Duellanten, Tribünen-Kamera für alle anderen.
##
## Mutation „Zu Pferd“: Die Duellanten reiten im Kreis (ride.gd). _ride ist nur dann gesetzt;
## wo jemand ist, sagen _body_position, _eye_position und _center_yaw für beide Varianten.

const TournamentBye := preload("res://minigames/shared/tournament_bye.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Ride := preload("ride.gd")
const Horse := preload("horse.gd")
const ServerClock := preload("res://minigames/shared/server_clock.gd")

const INTRO_TIME := 3.0
const WAIT_MIN := 3.0
const WAIT_MAX := 10.0
const FIGHT_TIME := 7.0
const RESULT_TIME := 3.0
const MAX_REPEATS := 5 # so oft wird ein Duell ohne Treffer höchstens wiederholt
const MAX_IDLE := 2 # so oft darf nacheinander keiner von beiden ziehen
# Ab so vielen Spielern geht es zwischen den Schüssen schneller (es sind bis zu elf Duelle)
const CROWD := 9
const CROWD_INTRO_TIME := 2.0
const CROWD_WAIT_MAX := 7.0
const CROWD_RESULT_TIME := 2.5
const DRAW_TIME := 0.25 # so lange dauert das Ziehen, erst dann kann man schießen
const SHOT_COOLDOWN := 0.45
const DUEL_DISTANCE := 7.0 # Abstand jedes Duellanten zur Mitte
const EYE := 1.67
const MAX_LOOK_YAW := 0.9
const MAX_LOOK_PITCH := 0.5
const MOUSE_SENSITIVITY := 0.0022
# Zu Pferd
const RIDE_FIGHT_TIME := 10.0 # statt FIGHT_TIME
const RIDE_SLOWER := 0.2 # so viel langsamer wird es bei jeder Wiederholung
const RIDE_MIN_RATE := 0.4
## Der Server prüft den Schuss gegen den Augenblick, den der Schütze gesehen hat, aber nie
## weiter zurück als so viele Sekunden.
const MAX_REWIND := 0.6

enum State { WAITING, INTRO, READY, FIGHT, RESULT, DONE }

var _state := State.WAITING
var _timer := 0.0
var _duel: Array[int] = [] # die beiden aktuellen Duellanten (Index 0 links, 1 rechts)
var _characters: Dictionary = {} # Peer-ID -> Character
var _guns: Dictionary = {} # Peer-ID -> [Holster-Revolver, Hand-Revolver]
var _seats: Array[Vector3] = []
var _offset := Vector2.ZERO # Blick-Versatz vor dem Ziehen (für beide gleich)

# Server: Turnier
var _bracket: Array[int] = [] # Teilnehmer der laufenden Turnierrunde, paarweise
var _pair_index := 0
var _next_round: Array[int] = []
var _tour_round := 0
var _score: Dictionary = {} # Peer-ID -> erreichte Turnierrunde
var _byes: Dictionary = {} # Peer-ID -> Freilose in diesem Minispiel
var _signal_msec := 0
var _last_shot: Dictionary = {}
var _drawn: Dictionary = {} # Peer-ID -> gezogen (Server)
var _repeats := 0
var _idle := 0 # so oft nacheinander hat in diesem Duell keiner gezogen

# Lokal
var _camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _drawn_local := false
var _draw_left := 0.0
var _cooldown := 0.0
var _viewmodel: Node3D
var _kick := 0.0
var _bot_reaction := -1.0
var _is_bot := false

var _hud: CanvasLayer
var _center_label: Label
var _sub_label: Label
var _hint_label: Label
var _bracket_label: Label
var _flash: ColorRect

# Zu Pferd
var _ride: Ride # null = zu Fuß
var _ride_time := 0.0 # Serverzeit, die gerade zu sehen ist
var _clock := ServerClock.new()
var _clock_left := 0.0
var _horses: Array[Horse] = []
var _fallen := -1 # vom Pferd gefallen (Peer-ID)
var _last_center := 0.0


# --- Lebenszyklus ----------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_build_town()
	_build_tribune()
	for i in p_players.size():
		var id := p_players[i]
		var character: Character = CharacterScene.instantiate()
		add_child(character)
		character.setup_for_player(id)
		_characters[id] = character
		_add_revolvers(id, character)
		_seat(id)
	for id in p_players:
		_score[id] = 0
	if has_mutation("zu_pferd"):
		process_priority = 1 # nach den Figuren, deren Beine die Reithaltung überschreibt
	if NetworkManager.is_dedicated_server():
		return
	if has_mutation("zu_pferd"):
		_build_horses()
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = 400.0
	add_child(_camera)
	_camera.make_current()
	_build_viewmodel()
	_build_hud()
	_tribune_camera()
	_center_label.text = "Showdown"
	_sub_label.text = "Gleich beginnt das Turnier …"


func start() -> void:
	# Halb so laut wie die Rennmusik (-6 dB; der Song ist 7,3 dB leiser abgemischt). Endlos, 10 s Stille dazwischen
	MinigameMusic.play(self, MinigameMusic.SHOWDOWN, 1.3, 10.0)
	if not is_server():
		return
	var order := players.duplicate()
	order.shuffle()
	_bracket.assign(order)
	_tour_round = 1
	_pair_index = 0
	_next_round.clear()
	_next_duel()


func on_player_left(id: int) -> void:
	if not is_server():
		return
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	if _duel.has(id) and _state in [State.INTRO, State.READY, State.FIGHT]:
		var other := _duel[1 - _duel.find(id)]
		_end_duel(other, id, "%s ist weg." % get_player_name(id))
		return
	# Noch nicht gespielt: aus dem Turnier nehmen (Gegner kommt kampflos weiter)
	var index := _bracket.find(id)
	if index >= _pair_index * 2:
		_bracket.remove_at(index)
	_next_round.erase(id)


func force_finish() -> void:
	_finish_tournament()


func _process(delta: float) -> void:
	if is_server() and _state in [State.INTRO, State.READY, State.FIGHT, State.RESULT]:
		_timer -= delta
		if _timer <= 0.0:
			match _state:
				State.INTRO:
					_begin_ready()
				State.READY:
					_signal()
				State.FIGHT:
					_nobody_hit()
				State.RESULT:
					_next_duel()
	if _ride:
		_ride_tick(delta)
	if _camera:
		_local_tick(delta)


# --- Server: Turnier --------------------------------------------------------------------

func _next_duel() -> void:
	if _state == State.DONE:
		return
	# Nur noch Spieler, die noch da sind. Wer schon dran war, bleibt stehen, sonst verrutschen die Paare
	var played := _bracket.slice(0, _pair_index * 2)
	var waiting := _bracket.slice(_pair_index * 2).filter(func(id: int) -> bool: return NetworkManager.players.has(id))
	_bracket.assign(played + waiting)
	while true:
		var a_index := _pair_index * 2
		if a_index >= _bracket.size():
			# Runde fertig
			if _next_round.size() <= 1:
				_finish_tournament()
				return
			_bracket.assign(_next_round)
			_next_round.clear()
			TournamentBye.arrange(_bracket, _byes)
			_pair_index = 0
			_tour_round += 1
			continue
		if a_index + 1 >= _bracket.size():
			# Ungerade: Freilos
			var lucky := _bracket[a_index]
			_next_round.append(lucky)
			_byes[lucky] = int(_byes.get(lucky, 0)) + 1
			_score[lucky] = _tour_round
			_pair_index += 1
			rpc_clients(&"_rpc_message", "%s hat ein Freilos." % get_player_name(lucky))
			_on_message("%s hat ein Freilos." % get_player_name(lucky))
			continue
		_pair_index += 1
		_repeats = 0
		_idle = 0
		_start_duel(_bracket[a_index], _bracket[a_index + 1], "")
		return


## Niemand getroffen: Duell wiederholen. Zieht zweimal nacheinander keiner (beide abwesend) oder nimmt es
## kein Ende, geht es ohne Treffer weiter: Wer als Einziger gezogen hat, gewinnt, sonst entscheidet das Los.
func _nobody_hit() -> void:
	_idle = _idle + 1 if _drawn.is_empty() else 0
	if _idle < MAX_IDLE and _repeats < MAX_REPEATS:
		_repeats += 1
		_start_duel(_duel[0], _duel[1], "Niemand getroffen – noch einmal!")
		return
	var index := randi() % 2
	var text := "Niemand trifft – das Los entscheidet für %s."
	if _drawn.size() == 1:
		index = _duel.find(_drawn.keys()[0])
		text = "Niemand trifft – %s hat als Einziger gezogen."
	_end_duel(_duel[index], _duel[1 - index], text % get_player_name(_duel[index]))


func _start_duel(a: int, b: int, note: String) -> void:
	_state = State.INTRO
	_timer = (CROWD_INTRO_TIME if _is_crowd() else INTRO_TIME) if note == "" else 2.0
	_drawn.clear()
	_last_shot.clear()
	var off := Vector2(randf_range(0.18, 0.32) * (1 if randf() < 0.5 else -1), randf_range(-0.3, -0.18))
	var data := { "a": a, "b": b, "note": note, "round": _tour_round, "offset": off,
			"bracket": _bracket_text() }
	if has_mutation("zu_pferd"):
		var now := _server_time()
		var ride: Ride = Ride.create(now)
		if _ride and _repeats > 0: # Wiederholung: weiterreiten, aber langsamer
			ride = _ride.continued(now, maxf(RIDE_MIN_RATE, 1.0 - RIDE_SLOWER * _repeats))
		data["ride"] = ride.to_data()
	_on_duel(data)
	rpc_clients(&"_rpc_duel", data)


func _is_crowd() -> bool:
	return players.size() >= CROWD


func _begin_ready() -> void:
	_state = State.READY
	_timer = randf_range(WAIT_MIN, CROWD_WAIT_MAX if _is_crowd() else WAIT_MAX)
	_on_ready()
	rpc_clients(&"_rpc_ready")


func _signal() -> void:
	_state = State.FIGHT
	_timer = RIDE_FIGHT_TIME if _ride else FIGHT_TIME
	_signal_msec = Time.get_ticks_msec()
	_on_signal()
	rpc_clients(&"_rpc_signal")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_draw() -> void:
	if not is_server():
		return
	var id := get_sender_id()
	if not _duel.has(id):
		return
	if _state == State.READY:
		var other := _duel[1 - _duel.find(id)]
		_end_duel(other, id, "Fehlstart von %s!" % get_player_name(id))
	elif _state == State.FIGHT and not _drawn.has(id):
		_drawn[id] = Time.get_ticks_msec()
		_on_drawn(id)
		rpc_clients(&"_rpc_drawn", id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot(origin: Vector3, dir: Vector3) -> void:
	if is_server() and _ride == null:
		_shoot(get_sender_id(), origin, dir)


## Zu Pferd: time ist die Serverzeit, die der Schütze beim Abdrücken gesehen hat.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_shoot_mounted(origin: Vector3, dir: Vector3, time: float) -> void:
	if is_server() and _ride and is_finite(time):
		var now := _server_time()
		_shoot(get_sender_id(), origin, dir, clampf(time, now - MAX_REWIND, now + 0.1))


func _shoot(id: int, origin: Vector3, dir: Vector3, time := 0.0) -> void:
	if _state != State.FIGHT or not _duel.has(id) or not _drawn.has(id) \
			or not origin.is_finite() or not dir.is_finite():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_shot.get(id, -100000)) < int((SHOT_COOLDOWN - 0.1) * 1000.0):
		return
	_last_shot[id] = now
	var index := _duel.find(id)
	var other := _duel[1 - index]
	var hit = null
	if _ride:
		var eye: Vector3 = _ride.eye(index, time)
		if origin.distance_to(eye) > 0.5:
			origin = eye
		hit = _ride.hit(1 - index, time, origin, dir.normalized())
	else:
		var own_pos := _duel_position(index)
		if origin.distance_to(own_pos + Vector3.UP * EYE) > 2.0:
			origin = own_pos + Vector3.UP * EYE
		var target := _duel_position(1 - index)
		var box := AABB(target + Vector3(-0.38, 0.0, -0.38), Vector3(0.76, 1.95, 0.76))
		hit = box.intersects_ray(origin, dir.normalized())
	var end: Vector3 = hit if hit != null else origin + dir.normalized() * 60.0
	_on_shot(id, end)
	rpc_clients(&"_rpc_shot", id, end)
	if hit != null:
		var reaction := (now - _signal_msec) / 1000.0
		report_record([id], reaction)
		_end_duel(id, other, "%s trifft nach %.2f s!" % [get_player_name(id), reaction])


func _end_duel(winner: int, loser: int, text: String) -> void:
	if _state == State.RESULT or _state == State.DONE:
		return
	_state = State.RESULT
	_timer = CROWD_RESULT_TIME if _is_crowd() else RESULT_TIME
	_next_round.append(winner)
	_score[winner] = _tour_round
	_score[loser] = _tour_round - 1
	NetworkManager.log_info("Showdown: %s besiegt %s (%s)" % [get_player_name(winner), get_player_name(loser), text])
	_on_result(winner, loser, text)
	rpc_clients(&"_rpc_result", winner, loser, text)


func _finish_tournament() -> void:
	if _state == State.DONE or not is_server():
		return
	_state = State.DONE
	var champion := -1
	if _next_round.size() == 1 and _pair_index * 2 >= _bracket.size():
		champion = _next_round[0]
	if champion >= 0:
		_score[champion] = 1000
	var text := "%s ist der schnellste Revolver im Westen!" % get_player_name(champion) if champion >= 0 else "Turnier vorbei"
	_on_game_over(text, champion)
	rpc_clients(&"_rpc_game_over", text, champion)
	finish(make_ranking(_score))


func _bracket_text() -> String:
	var lines: Array[String] = ["Turnier – Runde %d" % _tour_round]
	for i in range(0, _bracket.size(), 2):
		if i + 1 < _bracket.size():
			lines.append("%s  vs  %s" % [get_player_name(_bracket[i]), get_player_name(_bracket[i + 1])])
		else:
			lines.append("%s  (Freilos)" % get_player_name(_bracket[i]))
	return "\n".join(lines)


# --- Ereignisse (Server direkt, Clients per RPC) -----------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_duel(data: Dictionary) -> void:
	_on_duel(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_ready() -> void:
	_on_ready()


@rpc("authority", "call_remote", "reliable")
func _rpc_drawn(id: int) -> void:
	_on_drawn(id)


## Figur zieht sichtbar: Arm hoch, Revolver in die Hand.
func _on_drawn(id: int) -> void:
	var c: Character = _characters.get(id)
	if c:
		c.anim = "aim"
	_show_gun(id, true)


@rpc("authority", "call_remote", "reliable")
func _rpc_signal() -> void:
	_on_signal()


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(shooter: int, end: Vector3) -> void:
	_on_shot(shooter, end)


@rpc("authority", "call_remote", "reliable")
func _rpc_result(winner: int, loser: int, text: String) -> void:
	_on_result(winner, loser, text)


@rpc("authority", "call_remote", "reliable")
func _rpc_message(text: String) -> void:
	_on_message(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, champion: int) -> void:
	_on_game_over(text, champion)


func _on_duel(data: Dictionary) -> void:
	_state = State.INTRO
	var a: int = data["a"]
	var b: int = data["b"]
	_offset = data["offset"]
	# Vorheriges Duell: alle zurück auf die Tribüne
	for id: int in _characters:
		if id != a and id != b:
			_seat(id)
	_duel.assign([a, b])
	if data.has("ride"):
		_mount(data["ride"])
	for i in 2:
		var c: Character = _characters.get(_duel[i])
		if c == null:
			continue
		c.position = _duel_position(i)
		c.rotation = Vector3(0, -PI / 2.0 if i == 0 else PI / 2.0, 0)
		c.anim = "draw_ready"
		_show_gun(_duel[i], false)
		c.visible = _duel[i] != local_id() # eigene Figur in der Ego-Sicht ausblenden
	if _camera == null:
		return
	_drawn_local = false
	_draw_left = 0.0
	_bot_reaction = -1.0
	var me := _duel.find(local_id())
	if me >= 0:
		_last_center = _center_yaw(me)
		_yaw = _last_center + _offset.x
		_pitch = _offset.y
		if can_capture_mouse() and not _is_bot:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_tribune_camera()
	_viewmodel.visible = me >= 0
	_center_label.text = "%s  gegen  %s" % [get_player_name(a), get_player_name(b)]
	_center_label.modulate = Color.WHITE
	_sub_label.text = data["note"] if data["note"] != "" else "Runde %d" % data["round"]
	_bracket_label.text = data["bracket"]


func _on_ready() -> void:
	_state = State.READY
	if _center_label == null:
		return
	_center_label.text = "Bereit …"
	_sub_label.text = "Nicht zu früh ziehen!"


func _on_signal() -> void:
	_state = State.FIGHT
	if _center_label == null:
		return
	_center_label.text = "ZIEH!"
	_center_label.modulate = Color(1, 0.35, 0.25)
	_sub_label.text = ""
	_flash.color = Color(1, 0.9, 0.6, 0.35)
	if _duel.has(local_id()) and _is_bot:
		_bot_reaction = BotLevel.reaction(randf_range(0.3, 0.7))


func _on_shot(shooter: int, end: Vector3) -> void:
	var c: Character = _characters.get(shooter)
	if c == null or not is_inside_tree() or NetworkManager.is_dedicated_server():
		return
	var muzzle: Vector3 = c.global_position + Vector3.UP * 1.3 + (end - c.global_position).normalized() * 0.9
	if shooter == local_id() and _viewmodel:
		muzzle = _viewmodel.global_position + (-_camera.global_basis.z) * 0.4
	_smoke_puff(muzzle)
	_tracer(muzzle, end)
	Sfx.play_at("revolver", muzzle, 0.0, 25.0)


func _on_result(winner: int, loser: int, text: String) -> void:
	_state = State.RESULT
	var w: Character = _characters.get(winner)
	var l: Character = _characters.get(loser)
	if w:
		w.anim = "cheer"
	if l:
		l.anim = "fall"
		DeathAnimation.flash_red(l)
		var tween := l.create_tween()
		tween.tween_property(l, "rotation:x", PI / 2.0, 0.5) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(l, "position:y", 0.3, 0.5)
		if _ride:
			_fall_off(loser, l, tween)
	if _ride:
		_ride.stopped = _server_time()
	if _center_label == null:
		return
	# Ergebnis von der Tribüne aus zeigen
	if _duel.has(local_id()):
		_tribune_camera()
		_viewmodel.visible = false
		var own: Character = _characters.get(local_id())
		if own:
			own.visible = true
	_center_label.text = "%s gewinnt!" % get_player_name(winner)
	_center_label.modulate = Color(1, 0.85, 0.3)
	_sub_label.text = text


func _on_message(text: String) -> void:
	if _sub_label:
		_sub_label.text = text


func _on_player_left(id: int) -> void:
	var c: Character = _characters.get(id)
	if c:
		c.queue_free()
	_characters.erase(id)


func _on_game_over(text: String, champion: int) -> void:
	_state = State.DONE
	_dismount_all()
	for id: int in _characters:
		_seat(id)
	var c: Character = _characters.get(champion)
	if c:
		c.position = Vector3(0, 0, 0)
		c.rotation = Vector3(0, PI, 0) # Figur blickt nach -Z, Tribüne und Kamera liegen bei +Z
		c.anim = "cheer"
		c.visible = true
		_show_gun(champion, false)
	if _camera == null:
		return
	_viewmodel.visible = false
	_tribune_camera()
	_center_label.text = text
	_center_label.modulate = Color(1, 0.85, 0.3)
	_sub_label.text = ""


# --- Lokal: Eingabe, Kamera, Bots -------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or not _duel.has(local_id()) or _is_bot:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _drawn_local:
			var sens := MOUSE_SENSITIVITY * Settings.mouse("first_person")
			_yaw -= event.relative.x * sens
			_pitch = clampf(_pitch - event.relative.y * sens, -MAX_LOOK_PITCH, MAX_LOOK_PITCH)
			var center := _center_yaw(_duel.find(local_id()))
			_yaw = center + clampf(angle_difference(center, _yaw), -MAX_LOOK_YAW, MAX_LOOK_YAW)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if can_capture_mouse():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
	if event.is_action_pressed("aim") or event.is_action_pressed("jump"):
		_try_draw()
	elif event.is_action_pressed("primary") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_try_shoot()


func _try_draw() -> void:
	if _drawn_local or not _state in [State.READY, State.FIGHT]:
		return
	_drawn_local = true
	_draw_left = DRAW_TIME
	rpc_server(&"_rpc_draw")


func _try_shoot() -> void:
	if not _drawn_local or _draw_left > 0.0 or _cooldown > 0.0 or _state != State.FIGHT:
		return
	_cooldown = SHOT_COOLDOWN
	_kick = 1.0
	if _ride:
		rpc_server(&"_rpc_shoot_mounted", _camera.global_position, -_camera.global_basis.z, _ride_time)
	else:
		rpc_server(&"_rpc_shoot", _camera.global_position, -_camera.global_basis.z)


func _local_tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_draw_left = maxf(0.0, _draw_left - delta)
	_kick = maxf(0.0, _kick - delta * 6.0)
	_flash.color.a = maxf(0.0, _flash.color.a - delta * 0.8)
	var me := _duel.find(local_id())
	if me >= 0 and _state in [State.INTRO, State.READY, State.FIGHT]:
		_camera.global_position = _eye_position(me)
		_bot_tick(delta)
		_camera.rotation = Vector3(_pitch + _kick * 0.08, _yaw, 0)
		# Revolver: im Holster unten, gezogen vorn in der Mitte
		var up := 1.0 - (_draw_left / DRAW_TIME) if _drawn_local else 0.0
		_viewmodel.position = Vector3(0.22, lerpf(-0.75, -0.2, up), lerpf(-0.3, -0.55, up))
		_viewmodel.rotation = Vector3(lerpf(-1.2, 0.0, up) + _kick * 0.35, 0, 0)
	(_hud.get_node("Crosshair") as Control).visible = me >= 0 and _drawn_local \
			and _draw_left <= 0.0 and _state == State.FIGHT
	_update_hint(me)


func _update_hint(me: int) -> void:
	if me < 0:
		_hint_label.text = "Du schaust von der Tribüne zu." if _state != State.DONE else ""
		return
	match _state:
		State.INTRO, State.READY:
			_hint_label.text = Keybinds.fill("Warte auf „ZIEH!“ · dann {jump}/{aim} ziehen · {primary} schießen")
		State.FIGHT:
			_hint_label.text = Keybinds.fill("{primary}: schießen!" if _drawn_local else "{jump} oder {aim}: ziehen!")
		_:
			_hint_label.text = ""


## Testbot: reagiert nach 0,3–0,7 s, zielt mit kleinem Fehler (beides je nach Bot-Stärke).
func _bot_tick(delta: float) -> void:
	if not _is_bot or _state != State.FIGHT or _bot_reaction < 0.0:
		return
	_bot_reaction -= delta
	if _bot_reaction > 0.0:
		return
	if not _drawn_local:
		_try_draw()
		_bot_reaction = DRAW_TIME + BotLevel.reaction(randf_range(0.1, 0.3))
		return
	var me := _duel.find(local_id())
	var target := _body_position(1 - me) + Vector3.UP * 1.2
	var to := target - _eye_position(me)
	_yaw = atan2(-to.x, -to.z) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.05)
	_pitch = atan2(to.y, Vector2(to.x, to.z).length()) + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.08)
	_camera.rotation = Vector3(_pitch, _yaw, 0)
	_try_shoot()
	_bot_reaction = BotLevel.reaction(randf_range(0.5, 0.9))


func _tribune_camera() -> void:
	if _camera == null:
		return
	# Zu Pferd höher, sonst verdecken die Zuschauer die vordere Hälfte der Bahn
	_camera.global_position = Vector3(0, 11.0, 15.0) if has_mutation("zu_pferd") else Vector3(0, 7.0, 18.0)
	_camera.look_at(Vector3(0, 1.0, 0))
	_camera.fov = 50.0


func _duel_position(index: int) -> Vector3:
	return Vector3(-DUEL_DISTANCE if index == 0 else DUEL_DISTANCE, 0, 0)


## Füße eines Duellanten, so wie er gerade zu sehen ist.
func _body_position(index: int) -> Vector3:
	return _ride.rider(index, _ride_time) if _ride else _duel_position(index)


func _eye_position(index: int) -> Vector3:
	return _ride.eye(index, _ride_time) if _ride else _duel_position(index) + Vector3.UP * EYE


## Blickrichtung geradeaus; die Maus dreht davon weg.
func _center_yaw(index: int) -> float:
	if _ride:
		return _ride.inward(index, _ride_time)
	return -PI / 2.0 if index == 0 else PI / 2.0


# --- Mutation „Zu Pferd“ ------------------------------------------------------------------

func _server_time() -> float:
	return ServerClock.local() if is_server() else _clock.now(ServerClock.local())


## Client fragt nach der Uhr des Servers; sent ist seine eigene Uhr.
@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ask_time(sent: float) -> void:
	var id := get_sender_id()
	if is_server() and GameManager.get_viewers().has(id) and NetworkManager.is_peer_connected(id):
		_rpc_time.rpc_id(id, sent, ServerClock.local())


@rpc("authority", "call_remote", "unreliable")
func _rpc_time(sent: float, server_time: float) -> void:
	_clock.add_sample(sent, server_time, ServerClock.local())


func _build_horses() -> void:
	for coat: Array in [[Color(0.5, 0.29, 0.16), Color(0.17, 0.11, 0.08)], [Color(0.78, 0.72, 0.64), Color(0.42, 0.36, 0.32)]]:
		var horse := Horse.new()
		add_child(horse)
		horse.build(coat[0], coat[1])
		horse.visible = false
		_horses.append(horse)


## Duell beginnt: beide sitzen auf (_duel ist schon gesetzt).
func _mount(data: Array) -> void:
	_ride = Ride.from_data(data)
	_fallen = -1
	if not is_server():
		_clock.guess(_ride.start, ServerClock.local())
	_ride_time = _server_time()
	for i in _horses.size():
		_horses[i].set_blanket(NetworkManager.get_player_color(_duel[i]))
		_horses[i].visible = true


func _dismount_all() -> void:
	_ride = null
	_fallen = -1
	for horse in _horses:
		horse.visible = false


func _ride_tick(delta: float) -> void:
	if not is_server():
		_clock.tick(delta)
		_clock_left -= delta
		if _clock_left <= 0.0:
			_clock_left = 0.3 if not _clock.is_settled() else 2.0
			rpc_server(&"_rpc_ask_time", ServerClock.local())
	_ride_time = _server_time()
	for i in _horses.size():
		_horses[i].position = _ride.ground(i, _ride_time)
		_horses[i].rotation.y = _ride.heading(i, _ride_time)
		_horses[i].pose(_ride.stride(i, _ride_time), _ride.pace(_ride_time), _ride.bob(i, _ride_time))
	for i in 2:
		var c: Character = _characters.get(_duel[i])
		if c and _duel[i] != _fallen:
			c.position = _ride.rider(i, _ride_time)
			c.rotation = Vector3(0, _ride.facing(i, _ride_time), 0)
			_set_legs(c, true, _ride.heading(i, _ride_time) - c.rotation.y)
	# Der Blick schwenkt mit dem Pferd mit, die Maus dreht nur relativ dazu.
	var me := _duel.find(local_id())
	if me >= 0:
		var center := _center_yaw(me)
		_yaw += angle_difference(_last_center, center)
		_last_center = center


## Beine links und rechts am Pferd, während der Oberkörper zum Gegner schaut. twist: wie weit
## das Pferd dazu verdreht ist.
func _set_legs(c: Character, mounted: bool, twist := 0.0) -> void:
	for side: int in [-1, 1]:
		var leg: Node3D = c.get_node("Model/LegL" if side < 0 else "Model/LegR")
		var hip := Vector3(side * 0.16, 0.65, 0)
		leg.position = hip.rotated(Vector3.UP, twist) if mounted else hip
		leg.rotation = Vector3(0.3, twist, side * 0.5) if mounted else Vector3.ZERO


## Der Verlierer fällt nach innen vom Pferd, damit es nicht über ihn läuft.
func _fall_off(id: int, c: Character, tween: Tween) -> void:
	_fallen = id
	_set_legs(c, false)
	tween.parallel().tween_property(c, "position:x", c.position.x * 0.7, 0.5)
	tween.parallel().tween_property(c, "position:z", c.position.z * 0.7, 0.5)


## Figur auf ihren Tribünenplatz setzen.
func _seat(id: int) -> void:
	var c: Character = _characters.get(id)
	if c == null:
		return
	var index := players.find(id)
	if index < 0 or _seats.is_empty():
		return
	c.position = _seats[index % _seats.size()]
	c.rotation = Vector3.ZERO
	c.anim = "sit"
	c.visible = true
	if has_mutation("zu_pferd"):
		_set_legs(c, false)
	_show_gun(id, false)


# --- Aufbau: Stadt, Tribüne, Revolver ----------------------------------------------------

func _build_town() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1873
	var sand := Color(0.82, 0.66, 0.44)
	_box(Vector3(0, -0.25, 0), Vector3(220, 0.5, 220), sand, SurfaceMaterial.Kind.DIRT)
	# Hauptstraße etwas dunkler
	_box(Vector3(0, -0.24, 0), Vector3(60, 0.5, 9), sand.darkened(0.12), SurfaceMaterial.Kind.DIRT)
	# Häuser gegenüber der Tribüne (Scheinfassaden)
	var names := ["SALOON", "BANK", "SHERIFF", "HOTEL", "BARBIER", "SCHMIED"]
	var colors := [Color(0.6, 0.36, 0.22), Color(0.72, 0.6, 0.44), Color(0.5, 0.42, 0.34),
			Color(0.66, 0.3, 0.24), Color(0.58, 0.5, 0.36), Color(0.45, 0.33, 0.24)]
	for i in names.size():
		var x := -22.5 + i * 9.0
		_house(Vector3(x, 0, -9.5), colors[i], names[i], rng)
	# Hinter der Tribüne zwei Häuser links und rechts
	_house(Vector3(-20, 0, 11), colors[3], "LADEN", rng, PI)
	_house(Vector3(20, 0, 11), colors[1], "POST", rng, PI)
	# Wasserturm
	var tower := Node3D.new()
	tower.position = Vector3(30, 0, -20)
	add_child(tower)
	for dx in [-1.2, 1.2]:
		for dz in [-1.2, 1.2]:
			_box(Vector3(dx, 3.5, dz), Vector3(0.3, 7, 0.3), Color(0.4, 0.28, 0.18), SurfaceMaterial.Kind.WOOD, tower)
	_cylinder(Vector3(0, 8.5, 0), 2.2, 3.0, Color(0.5, 0.34, 0.22), tower)
	_cylinder(Vector3(0, 10.4, 0), 0.2, 0.8, Color(0.35, 0.22, 0.15), tower, 2.5)
	# Kakteen, Fässer, Felsen, Tafelberge
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(32.0, 70.0)
		_cactus(Vector3(cos(a) * r, 0, sin(a) * r), rng)
	for x in [-12.0, -3.5, 4.5, 13.0]:
		_cylinder(Vector3(x + rng.randf_range(-1, 1), 0.55, -6.2), 0.45, 1.1, Color(0.45, 0.3, 0.18))
	for i in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(90.0, 110.0)
		var h := rng.randf_range(10.0, 22.0)
		var mesa := _box(Vector3(cos(a) * r, h / 2.0, sin(a) * r), Vector3(rng.randf_range(16, 34), h, rng.randf_range(12, 24)),
				Color(0.72, 0.42, 0.28), SurfaceMaterial.Kind.STONE)
		mesa.rotation.y = rng.randf() * TAU
	# Duell-Markierungen
	for i in 2:
		_box(_duel_position(i) + Vector3(0, 0.02, 0), Vector3(0.9, 0.04, 0.9), Color(0.55, 0.4, 0.26))


func _house(pos: Vector3, color: Color, sign_text: String, rng: RandomNumberGenerator, yaw := 0.0) -> void:
	var house := Node3D.new()
	house.position = pos
	house.rotation.y = yaw
	add_child(house)
	var w := 8.0
	var h := rng.randf_range(4.5, 6.0)
	_box(Vector3(0, h / 2.0, -2.5), Vector3(w, h, 6.0), color, SurfaceMaterial.Kind.WOOD, house)
	# Scheinfassade, höher als das Haus
	_box(Vector3(0, (h + 2.0) / 2.0, 0.6), Vector3(w + 0.2, h + 2.0, 0.25), color.lightened(0.08), SurfaceMaterial.Kind.WOOD, house)
	# Veranda mit Dach und Pfosten
	_box(Vector3(0, 0.15, 1.8), Vector3(w, 0.3, 2.4), Color(0.45, 0.32, 0.2), SurfaceMaterial.Kind.WOOD, house)
	_box(Vector3(0, 3.0, 1.9), Vector3(w + 0.2, 0.15, 2.6), Color(0.36, 0.25, 0.16), SurfaceMaterial.Kind.WOOD, house)
	for px in [-w / 2.0 + 0.3, 0.0, w / 2.0 - 0.3]:
		_box(Vector3(px, 1.5, 2.95), Vector3(0.18, 3.0, 0.18), Color(0.38, 0.26, 0.16), SurfaceMaterial.Kind.WOOD, house)
	# Tür und Fenster
	_box(Vector3(0, 1.2, 0.75), Vector3(1.3, 2.2, 0.06), Color(0.25, 0.16, 0.1), SurfaceMaterial.Kind.WOOD, house)
	for wx in [-2.6, 2.6]:
		_box(Vector3(wx, 1.6, 0.75), Vector3(1.4, 1.1, 0.06), Color(0.15, 0.18, 0.22), SurfaceMaterial.Kind.STONE, house)
	# Schild
	_box(Vector3(0, h + 0.9, 0.8), Vector3(w * 0.75, 1.0, 0.08), Color(0.9, 0.82, 0.62), SurfaceMaterial.Kind.WOOD, house)
	var label := Label3D.new()
	label.text = sign_text
	label.font_size = 96
	label.pixel_size = 0.008
	label.modulate = Color(0.3, 0.14, 0.08)
	label.outline_size = 0
	label.position = Vector3(0, h + 0.9, 0.86)
	house.add_child(label)


func _cactus(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var green := Color(0.3, 0.52, 0.28)
	var h := rng.randf_range(1.8, 3.4)
	_box(pos + Vector3(0, h / 2.0, 0), Vector3(0.45, h, 0.45), green, SurfaceMaterial.Kind.FOLIAGE)
	for side in [-1, 1]:
		if rng.randf() < 0.7:
			var y := rng.randf_range(0.8, h - 0.6)
			_box(pos + Vector3(side * 0.5, y, 0), Vector3(0.6, 0.35, 0.35), green, SurfaceMaterial.Kind.FOLIAGE)
			_box(pos + Vector3(side * 0.7, y + 0.45, 0), Vector3(0.32, 0.9, 0.32), green, SurfaceMaterial.Kind.FOLIAGE)


## Holztribüne auf der Südseite (z > 0), Blick zur Straße. Legt die Sitzplätze an.
func _build_tribune() -> void:
	var wood := Color(0.52, 0.36, 0.22)
	for row in 3:
		var z := 6.5 + row * 1.4
		var y := 0.45 + row * 0.7
		_box(Vector3(0, y / 2.0, z), Vector3(13, y, 1.4), wood.darkened(0.15 * row), SurfaceMaterial.Kind.WOOD)
		_box(Vector3(0, y + 0.05, z + 0.25), Vector3(13, 0.1, 0.6), wood.lightened(0.1), SurfaceMaterial.Kind.WOOD)
		for i in 5:
			_seats.append(Vector3(-4.8 + i * 2.4 + (row % 2) * 0.6, y + 0.55, z + 0.2))
	# Pfosten und Dach mit Wimpeln
	for x in [-6.4, 6.4]:
		for z in [5.9, 10.1]:
			_box(Vector3(x, 2.5, z), Vector3(0.2, 5.0, 0.2), wood.darkened(0.2), SurfaceMaterial.Kind.WOOD)
	# Querbalken vorn (kein Dach, sonst sieht man von hinten das Duell nicht)
	_box(Vector3(0, 4.95, 5.9), Vector3(13.0, 0.18, 0.18), wood.darkened(0.2), SurfaceMaterial.Kind.WOOD)
	for i in 12:
		var pennant := _box(Vector3(-6.0 + i * 1.1, 4.7, 5.7), Vector3(0.5, 0.5, 0.04),
				[Color(0.85, 0.2, 0.2), Color(0.95, 0.85, 0.3), Color(0.25, 0.45, 0.8)][i % 3])
		pennant.rotation.z = PI / 4.0


func _add_revolvers(id: int, character: Character) -> void:
	var model: Node3D = character.get_node("Model")
	var holster := _revolver()
	holster.position = Vector3(0.42, 0.85, 0.05) # Lauf zeigt nach unten
	model.add_child(holster)
	var hand := _revolver()
	hand.position = Vector3(0, -0.62, -0.05)
	(character.get_node("Model/ArmR") as Node3D).add_child(hand)
	# Hut
	var hat := Node3D.new()
	hat.position = Vector3(0, 1.92, 0)
	model.add_child(hat)
	var brown := Color(0.36, 0.24, 0.14)
	_box(Vector3.ZERO, Vector3(0.8, 0.05, 0.75), brown, SurfaceMaterial.Kind.WOOD, hat)
	_box(Vector3(0, 0.15, 0), Vector3(0.48, 0.28, 0.45), brown.darkened(0.1), SurfaceMaterial.Kind.WOOD, hat)
	_guns[id] = [holster, hand]


func _show_gun(id: int, drawn: bool) -> void:
	var g: Array = _guns.get(id, [])
	if g.is_empty():
		return
	(g[0] as Node3D).visible = not drawn
	(g[1] as Node3D).visible = drawn


## Revolver, Lauf entlang -Y (zeigt bei gestrecktem Arm nach vorn).
func _revolver() -> Node3D:
	var gun := Node3D.new()
	var metal := Color(0.2, 0.2, 0.22)
	_box(Vector3(0, -0.18, 0), Vector3(0.05, 0.3, 0.05), metal, -1, gun)       # Lauf
	_box(Vector3(0, -0.02, 0), Vector3(0.09, 0.12, 0.09), metal.lightened(0.15), -1, gun) # Trommel
	_box(Vector3(0, 0.06, 0.09), Vector3(0.06, 0.08, 0.16), Color(0.45, 0.28, 0.15), -1, gun) # Griff
	return gun


func _build_viewmodel() -> void:
	_viewmodel = Node3D.new()
	_camera.add_child(_viewmodel)
	var gun := _revolver()
	gun.rotation = Vector3(PI / 2.0, 0, 0) # Lauf nach vorn (-Z)
	gun.scale = Vector3.ONE * 1.6
	_viewmodel.add_child(gun)
	_viewmodel.visible = false


# --- Effekte -----------------------------------------------------------------------------

func _smoke_puff(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.amount = 14
	p.lifetime = 0.9
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.5
	p.color = Color(0.9, 0.88, 0.85, 0.7)
	var mesh := SphereMesh.new()
	mesh.radius = 0.15
	mesh.height = 0.3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	p.mesh = mesh
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


func _tracer(from: Vector3, to: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := from.distance_to(to)
	mesh.size = Vector3(0.025, 0.025, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.0, 2.4, 1.2)
	mesh.material = mat
	mi.mesh = mesh
	add_child(mi)
	mi.global_position = (from + to) / 2.0
	if length > 0.01:
		mi.look_at(to)
	get_tree().create_timer(0.08).timeout.connect(mi.queue_free)


# --- HUD -----------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 0.9, 0.6, 0.0)
	_hud.add_child(_flash)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 28)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.position -= Vector2(8, 20)
	crosshair.visible = false
	crosshair.name = "Crosshair"
	_hud.add_child(crosshair)
	_center_label = _label(54)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_center_label.position = Vector2(-600, 90)
	_center_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_center_label)
	_sub_label = _label(26)
	_sub_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_sub_label.position = Vector2(-500, 170)
	_sub_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_sub_label)
	_hint_label = _label(20)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-500, -46)
	_hint_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_hint_label)
	_bracket_label = _label(18)
	_bracket_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bracket_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_bracket_label.position = Vector2(-420, 40)
	_bracket_label.custom_minimum_size = Vector2(400, 0)
	_hud.add_child(_bracket_label)


func _label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# --- Bausteine -----------------------------------------------------------------------

func _box(pos: Vector3, size: Vector3, color: Color, kind := -1, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = SurfaceMaterial.make(color, kind as SurfaceMaterial.Kind) if kind >= 0 else _flat(color)
	(parent if parent else self).add_child(mi)
	return mi


func _cylinder(pos: Vector3, radius: float, height: float, color: Color, parent: Node3D = null, top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = SurfaceMaterial.make(color, SurfaceMaterial.Kind.WOOD)
	(parent if parent else self).add_child(mi)
	return mi


var _flat_cache: Dictionary = {}


func _flat(color: Color) -> StandardMaterial3D:
	if not _flat_cache.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.6
		_flat_cache[color] = mat
	return _flat_cache[color]
