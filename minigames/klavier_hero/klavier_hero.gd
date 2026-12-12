extends Minigame
## Klavier-Hero: Noten laufen auf vier Klaviertasten zu, alle spielen gleichzeitig denselben
## Track. Punkte gibt es für genaues Treffen, lange Serien vervielfachen sie; ein Fehler
## beendet die Serie. Wer am Ende die meisten Punkte hat, gewinnt; im Team zählt der Durchschnitt.
##
## Zeit: Maßgeblich ist, was gerade aus dem Lautsprecher kommt (_update_clock). Ob ein Anschlag
## trifft, bewertet der Rechner des Spielers sofort; der Ping spielt dabei keine Rolle.
## Server: bekommt zehnmal pro Sekunde die Anschläge mit ihren Zeiten, prüft sie und rechnet die
## Punkte selbst nach (judge.gd). Nur seine Punkte zählen.
##
## Neue Tracks: docs/klavier.md

const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const Judge := preload("res://minigames/klavier_hero/judge.gd")
const Tracks := preload("res://minigames/klavier_hero/tracks.gd")
const Teams := preload("res://core/teams.gd")
const Stage := preload("res://minigames/klavier_hero/stage.gd")

const LANES := Judge.LANES
const KEYS: Array[Key] = [KEY_D, KEY_F, KEY_J, KEY_K]
const ARROWS: Array[Key] = [KEY_LEFT, KEY_DOWN, KEY_UP, KEY_RIGHT]
const KEY_NAMES: Array[String] = ["D", "F", "J", "K"]
const COLORS: Array[Color] = [Color(0.95, 0.25, 0.35), Color(0.95, 0.9, 0.3),
	Color(0.25, 0.85, 0.45), Color(0.3, 0.6, 1.0)]
## Farbe der Serie bei einfachen, doppelten, dreifachen und vierfachen Punkten
const STREAK_COLORS: Array[Color] = [Color(0.8, 0.83, 0.9), Color(0.45, 0.9, 1.0), Color(1.0, 0.65, 0.25),
	Color(1.0, 0.9, 0.3)]
const QUALITY_NAMES: Array[String] = ["Perfekt!", "Gut"]
const QUALITY_COLORS: Array[Color] = [Color(1.0, 0.85, 0.3), Color(0.5, 1.0, 0.6)]

## Vorlauf, bis der Track beginnt (Sekunden).
const LEAD := 3.0
## Danach klingt der Track noch aus, bevor der Sieger feststeht.
const TAIL_MS := 1500
## So lange wartet der Server höchstens auf die letzten Meldungen.
const END_GRACE_MS := 4000
## Sieger zeigen, danach kommt das Rundenergebnis.
const OUTRO_TIME := 3.0
const REPORT_INTERVAL := 0.1
const SCORE_INTERVAL := 0.25
## Hinkt ein Spieler weiter hinterher (langsam geladen), springt er im Track nach vorn.
const MAX_LAG := 1.5
const DELAY_STEP := 10

## Notenbahn (Meter): Taste 1 m breit, die Noten kommen aus -Z auf die Trefferlinie z = 0 zu.
const SPEED := 13.0
const ROAD_LENGTH := 32.0
const STAGE_Y := -0.6
## Ab dieser Serie jubelt die Figur, und jedes Mal, wenn jemand wieder so viele Treffer
## geschafft hat, auch das Publikum.
const CHEER_STREAK := 25

enum State { WAITING, RUNNING, OUTRO }

@onready var _hud: Control = %Hud

var _state := State.WAITING
var _track: Tracks.Track

# Uhr
var _t0_usec := 0 # Zeitpunkt, an dem der Track beginnt
var _song_ms := -1000000
var _music: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _audio_started_usec := 0
var _output_latency := 0.0

# Eigenes Spiel
var _judge: Judge
var _report: PackedInt32Array = []
var _report_timer := 0.0
var _delta_sum := 0
var _bot_plan: Array = []

# Punkte wie vom Server gemeldet: id -> Zahl
var _scores: Dictionary = {}
var _streaks: Dictionary = {}
var _fails: Dictionary = {} # verpasst und daneben
var _left: Array[int] = []

# Nur Server
var _judges: Dictionary = {} # id -> Judge
var _start_usec := 0
var _score_timer := 0.0
var _outro_left := 0.0
var _warned: Dictionary = {}

# Anzeige
var _notes: Array[MeshInstance3D] = []
var _first_note := 0
var _missed_mat: StandardMaterial3D
var _keys: Array[Node3D] = []
var _flashes: Array[StandardMaterial3D] = []
var _characters: Dictionary = {}
var _stage: Stage
var _rows: Dictionary = {} # id -> { "row", "score", "streak" }
var _team_rows: Array[Dictionary] = [] # je Team { "row", "score" }
var _list: VBoxContainer
var _title_label: Label
var _progress: ProgressBar
var _score_label: Label
var _streak_label: Label
var _factor_label: Label
var _judge_label: Label
var _judge_fade := 0.0
var _center_label: Label
var _delay_label: Label
var _mute_label: Label
var _wrong_sound: AudioStreamPlayer


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	# --track ID erzwingt einen Track (nur zum Testen, für Server und alle Clients angeben)
	_track = Tracks.pick(GameManager.round_seed, CmdLine.get_value("track"))
	for id in p_players:
		_scores[id] = 0
		_streaks[id] = 0
		_fails[id] = 0
		if is_server() and _track:
			_judges[id] = Judge.new(_track.times, _track.lanes, _track.lengths)
	if is_server() and _track:
		NetworkManager.log_info("Klavier-Hero: Track %s" % _track.id)
	if NetworkManager.is_dedicated_server():
		return
	_build_stage()
	_build_characters()
	_build_hud()
	if _track == null:
		return
	_build_notes()
	if is_participant():
		_judge = Judge.new(_track.times, _track.lanes, _track.lengths)
		_wrong_sound = AudioStreamPlayer.new()
		_wrong_sound.bus = Sfx.BUS
		_wrong_sound.volume_db = -10.0
		_wrong_sound.stream = _make_wrong_sound()
		add_child(_wrong_sound)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Musik"
	_music.stream = Tracks.load_music(_track)
	_sync = _music.stream as AudioStreamSynchronized
	add_child(_music)


func start() -> void:
	if _track == null:
		# Kein einziger spielbarer Track: Gleichstand statt Absturz.
		if is_server():
			push_error("Klavier-Hero: kein spielbarer Track in %s" % Tracks.FOLDER)
			finish([players.duplicate()])
		return
	_state = State.RUNNING
	var now := Time.get_ticks_usec()
	_start_usec = now
	# Der Startbefehl war schon eine halbe Paketlaufzeit unterwegs: abziehen, dann beginnt der
	# Track bei allen im selben Moment.
	_t0_usec = now + int((LEAD - _one_way_delay()) * 1e6)
	_output_latency = AudioServer.get_output_latency()
	if CmdLine.has_flag("bot") and _judge:
		_plan_bot()


func _process(delta: float) -> void:
	if _state == State.WAITING:
		return
	if not NetworkManager.is_dedicated_server():
		_update_clock()
		if _judge and _state == State.RUNNING:
			_play_bot()
			_on_missed(_judge.advance(_song_ms))
			_report_timer -= delta
			if _report_timer <= 0.0:
				_send_report()
		_update_view(delta)
	if is_server():
		_server_tick(delta)


func on_player_left(id: int) -> void:
	_judges.erase(id)
	_mark_left(id)
	rpc_clients(&"_rpc_left", id)


## Jedes Stück hat andere Noten, also auch einen eigenen Rekord.
func record_variant() -> String:
	return _track.title if _track else ""


func force_finish() -> void:
	if _track:
		finish(_server_ranking())
	else:
		super()


# --- Uhr -----------------------------------------------------------------------------

## Laufzeit eines Pakets vom Server bis hierher (geschätzt, Sekunden).
func _one_way_delay() -> float:
	if is_server():
		return 0.0
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var server := enet.get_peer(1) if enet else null
	if server == null:
		return 0.0
	return clampf(server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 2000.0, 0.0, 0.5)


## _song_ms ist die Stelle im Track, die der Spieler gerade hört. Die Systemuhr liefert den
## gleichmäßigen Gang, die Tonwiedergabe (samt Ausgabeverzögerung) zieht sie laufend nach.
func _update_clock() -> void:
	var now := Time.get_ticks_usec()
	var song := (now - _t0_usec) / 1e6
	if _audio_started_usec == 0:
		# So früh starten, dass der erste Ton genau bei 0 aus dem Lautsprecher kommt.
		var ahead := AudioServer.get_time_to_next_mix() + _output_latency
		if song - _track.offset >= -ahead:
			_audio_started_usec = now
			_music.play(maxf(0.0, song - _track.offset + ahead))
	elif _music.playing and now - _audio_started_usec > 300000:
		var heard := _music.get_playback_position() + AudioServer.get_time_since_last_mix() \
				- _output_latency + _track.offset
		var error := heard - song
		# Kleine Abweichungen sanft, große (Tonausgabe hing) sofort
		song += error if absf(error) > 0.2 else error * 0.05
		_t0_usec = now - int(song * 1e6)
	# Nie rückwärts: Anschlagzeiten müssen aufsteigen.
	_song_ms = maxi(_song_ms, int(song * 1000.0) - Settings.audio_delay_ms)


## Wer zu spät geladen hat, springt dorthin, wo die anderen sind.
func _catch_up(server_ms: int) -> void:
	var lag := server_ms / 1000.0 + _one_way_delay() - (Time.get_ticks_usec() - _t0_usec) / 1e6
	if _state != State.RUNNING or is_server() or lag < MAX_LAG:
		return
	NetworkManager.log_info("Klavier-Hero: %.1f s hinterher, springe nach vorn" % lag)
	_t0_usec -= int(lag * 1e6)
	_audio_started_usec = 0
	_music.stop()


# --- Eigenes Spiel ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or key.echo or _judge == null or _state != State.RUNNING:
		return
	var lane := maxi(KEYS.find(key.physical_keycode), ARROWS.find(key.physical_keycode))
	if not key.pressed: # zählt auch bei offenem Menü, sonst hinge die Taste
		if lane >= 0 and not Input.is_physical_key_pressed(KEYS[lane]) \
				and not Input.is_physical_key_pressed(ARROWS[lane]):
			_release(lane)
		return
	if GameManager.local_menu_open:
		return
	if lane >= 0:
		_press(lane)
	elif key.physical_keycode == KEY_PAGEUP:
		_change_delay(DELAY_STEP)
	elif key.physical_keycode == KEY_PAGEDOWN:
		_change_delay(-DELAY_STEP)
	else:
		return
	get_viewport().set_input_as_handled()


func _press(lane: int) -> void:
	_update_clock() # der Anschlag zählt jetzt, nicht erst im nächsten Bild
	_on_missed(_judge.advance(_song_ms))
	var note := _judge.press(_song_ms, lane)
	_report.append(_song_ms)
	_report.append(lane)
	_keys[lane].rotation.x = 0.13
	if note < 0:
		_flashes[lane].albedo_color = Color(0.6, 0.6, 0.6, 0.35)
		_stage.stumble(local_id())
		_show_judgement("Daneben", Color(1.0, 0.4, 0.35))
		_wrong_sound.pitch_scale = randf_range(0.94, 1.06)
		_wrong_sound.play()
		return
	_flashes[lane].albedo_color = Color(COLORS[lane], 0.9)
	_notes[note].visible = _track.lengths[note] > 0 # gehaltene laufen noch durch
	_delta_sum += _judge.last_delta
	_set_melody(true)
	_stage.rock(local_id())
	var text := QUALITY_NAMES[_judge.last_quality]
	if _judge.last_quality > 0:
		text += "  (zu spät)" if _judge.last_delta > 0 else "  (zu früh)"
	_show_judgement(text, QUALITY_COLORS[_judge.last_quality])


func _release(lane: int) -> void:
	_update_clock()
	_on_missed(_judge.advance(_song_ms))
	var held := _judge.held_note(lane)
	if held < 0:
		return
	var early := _song_ms < _track.times[held] + _track.lengths[held]
	_report.append(_song_ms)
	_report.append(lane + LANES)
	if _judge.release(_song_ms, lane) >= 0:
		_flashes[lane].albedo_color = Color(COLORS[lane], 0.9)
		_show_judgement("Gehalten!", QUALITY_COLORS[0])
	else:
		_show_judgement("Zu früh losgelassen" if early else "Zu lange gehalten", Color(0.75, 0.8, 0.9))


func _on_missed(notes: PackedInt32Array) -> void:
	if notes.is_empty():
		return
	for note in notes:
		_notes[note].material_override = _missed_mat
		if _track.lengths[note] > 0:
			(_notes[note].get_child(0) as MeshInstance3D).material_override = _missed_mat
	_set_melody(false)
	_stage.stumble(local_id())
	_show_judgement("Verpasst", Color(1.0, 0.4, 0.35))


## Wer nicht trifft, hört seine Melodie nicht: Nur die Begleitung läuft weiter.
func _set_melody(on: bool) -> void:
	if _sync:
		_sync.set_sync_stream_volume(1, 0.0 if on else -60.0)


func _send_report() -> void:
	_report_timer = REPORT_INTERVAL
	rpc_server(&"_rpc_report", PackedInt32Array([_song_ms]) + _report)
	_report.clear()


func _change_delay(step: int) -> void:
	Settings.audio_delay_ms = clampi(Settings.audio_delay_ms + step,
			Settings.MIN_AUDIO_DELAY, Settings.MAX_AUDIO_DELAY)
	Settings.save()
	_update_delay_label()


## Kurzer Misston: drei schräg nebeneinander liegende Klaviertöne.
func _make_wrong_sound() -> AudioStreamWAV:
	const RATE := 22050
	var data := PackedByteArray()
	data.resize(RATE / 2) # 0,25 s zu je zwei Bytes
	for i in data.size() / 2:
		var t := float(i) / RATE
		var x := 0.0
		for freq: float in [185.0, 196.0, 277.2]:
			x += sin(TAU * freq * t) + 0.5 * sin(TAU * freq * 2.0 * t) + 0.25 * sin(TAU * freq * 3.0 * t)
		x *= minf(t / 0.004, 1.0) * exp(-t * 14.0) * minf((0.25 - t) / 0.02, 1.0)
		data.encode_s16(i * 2, int(clampf(x / 5.25, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


## Nur Testbots (--bot): treffen rund 80 % der Noten (Bot-Stärke: leicht 65 %, schwer 94 %),
## Zeitfehler je nach Stärke.
func _plan_bot() -> void:
	for i in _track.times.size():
		if BotLevel.hits(0.8):
			var time := _track.times[i] + int(randfn(0.0, BotLevel.aim_error(35.0)))
			_bot_plan.append([time, _track.lanes[i]])
			if _track.lengths[i] > 0:
				time = maxi(time + 1, _track.times[i] + _track.lengths[i] + int(randfn(0.0, BotLevel.aim_error(50.0))))
				_bot_plan.append([time, _track.lanes[i] + LANES])
	_bot_plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _play_bot() -> void:
	while not _bot_plan.is_empty() and _bot_plan[0][0] <= _song_ms:
		var code: int = _bot_plan.pop_front()[1]
		if code < LANES:
			_press(code)
		else:
			_release(code - LANES)


# --- Server ---------------------------------------------------------------------------------

func _server_ms() -> int:
	return int((Time.get_ticks_usec() - _start_usec) / 1000) - int(LEAD * 1000.0)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_report(data: PackedInt32Array) -> void:
	if not is_server() or _state != State.RUNNING:
		return
	var id := get_sender_id()
	if not _judges.has(id):
		return
	var error: String = _judges[id].apply_report(data, _server_ms())
	if error != "" and not _warned.has(id): # nur einmal, sonst läuft das Log voll
		_warned[id] = true
		NetworkManager.log_info("Klavier-Hero: Meldung von %s verworfen (%s)" % [get_player_name(id), error])


func _server_tick(delta: float) -> void:
	if _state == State.OUTRO:
		_outro_left -= delta
		if _outro_left <= 0.0:
			# Immer die eigenen Punkte, auch im Team: die Regeln sind dieselben.
			for id: int in _judges:
				if _judges[id].score <= _judges[id].max_score():
					report_record([id], _judges[id].score)
			finish(_server_ranking())
		return
	_score_timer -= delta
	if _score_timer <= 0.0:
		_score_timer = SCORE_INTERVAL
		_broadcast_scores()
	var over := _server_ms() - _track.length_ms() - TAIL_MS
	if over >= END_GRACE_MS or (over >= 0 and _all_done()):
		_server_game_over()


## Haben alle ihre letzten Anschläge gemeldet?
func _all_done() -> bool:
	for judge: Judge in _judges.values():
		if judge.last_ms <= _track.length_ms() + Judge.MAX_WINDOW:
			return false
	return true


func _server_game_over() -> void:
	for judge: Judge in _judges.values():
		judge.advance(_track.length_ms() + Judge.MAX_WINDOW + 1) # nie gemeldet = verpasst
	_broadcast_scores()
	var winners := []
	if not _judges.is_empty():
		for id: int in _server_ranking()[0]:
			if _judges.has(id):
				winners.append(id)
	_outro_left = OUTRO_TIME
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)
	NetworkManager.log_info("Klavier-Hero: " + ", ".join(_judges.keys().map(func(id: int) -> String:
		var j: Judge = _judges[id]
		return "%s %d Punkte (%d getroffen, %d verpasst, %d daneben, Serie %d)" % [
				get_player_name(id), j.score, j.hits, j.missed, j.wrong, j.best_streak])))


## Punkte eines Teams: Durchschnitt derer, die noch da sind (niemand mehr da: -1).
func _team_average(team: Array) -> float:
	var sum := 0
	var count := 0
	for id: int in team:
		if not _left.has(id):
			sum += _judges[id].score if _judges.has(id) else int(_scores[id])
			count += 1
	return float(sum) / count if count > 0 else -1.0


## Wer die Verbindung verloren hat, steht ganz hinten; das Framework wertet ihn ohnehin nicht.
func _server_ranking() -> Array:
	if is_team_mode():
		return make_team_ranking(teams.map(_team_average))
	var by_player := {}
	for id in players:
		by_player[id] = _judges[id].score if _judges.has(id) else -1
	return make_ranking(by_player)


func _broadcast_scores() -> void:
	var ids: Array = _judges.keys()
	var scores: Array = ids.map(func(id: int) -> int: return _judges[id].score)
	var streaks: Array = ids.map(func(id: int) -> int: return _judges[id].streak)
	var fails: Array = ids.map(func(id: int) -> int: return _judges[id].missed + _judges[id].wrong)
	var server_ms := _server_ms()
	rpc_clients(&"_rpc_scores", server_ms, ids, scores, streaks, fails)
	_apply_scores(ids, scores, streaks, fails)


# --- Server -> Clients ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_scores(server_ms: int, ids: Array, scores: Array, streaks: Array, fails: Array) -> void:
	_apply_scores(ids, scores, streaks, fails)
	_catch_up(server_ms)


@rpc("authority", "call_remote", "reliable")
func _rpc_left(id: int) -> void:
	_mark_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


func _apply_scores(ids: Array, scores: Array, streaks: Array, fails: Array) -> void:
	for i in ids.size():
		var id: int = ids[i]
		if _stage and _state == State.RUNNING:
			if streaks[i] / CHEER_STREAK > _streaks[id] / CHEER_STREAK:
				_stage.cheer()
			if id != local_id(): # die eigene Figur reagiert schon beim Anschlag
				if fails[i] > _fails[id]:
					_stage.stumble(id)
				elif scores[i] > _scores[id]:
					_stage.rock(id)
		_scores[id] = scores[i]
		_streaks[id] = streaks[i]
		_fails[id] = fails[i]
	_refresh_list()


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
	for id: int in _characters:
		_characters[id].anim = "cheer" if winners.has(id) else "sit"
	create_tween().tween_property(_music, "volume_db", -40.0, OUTRO_TIME - 0.5)
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	var text := "%s gewinnt!" % names[0] if names.size() == 1 else "%s teilen sich den Sieg!" % " & ".join(names)
	if is_team_mode() and not winners.is_empty():
		names = []
		for i in teams.size():
			if teams[i].any(func(id: int) -> bool: return winners.has(id)):
				names.append(Teams.team_name(i))
		text = "%s gewinnt!" % names[0] if names.size() == 1 else "%s teilen sich den Sieg!" % " & ".join(names)
	if players.size() == 1 and _judge:
		text = "%d Punkte!" % _judge.score
	if _judge:
		text += "\n%d von %d Noten, längste Serie %d" % [_judge.hits, _track.times.size(), _judge.best_streak]
		var average := _average_delta()
		if absi(average) >= 25:
			text += "\nDu bist im Schnitt %d ms zu %s: Ton-Versatz mit Bild %s ändern" % [absi(average),
					"spät" if average > 0 else "früh", "auf" if average > 0 else "ab"]
	_center_label.text = text
	_judge_label.text = ""


func _average_delta() -> int:
	return _delta_sum / _judge.hits if _judge.hits >= 20 else 0


# --- Anzeige ------------------------------------------------------------------------------------

func _update_view(delta: float) -> void:
	var song := _song_ms / 1000.0
	# Nur die Noten in Sichtweite anfassen
	while _first_note < _notes.size() \
			and _track.times[_first_note] + _track.lengths[_first_note] < _song_ms - 400:
		_notes[_first_note].visible = false
		_first_note += 1
	for i in range(_first_note, _notes.size()):
		var z := (song - _track.times[i] / 1000.0) * SPEED
		if z < -ROAD_LENGTH:
			break
		_notes[i].position.z = z
		if not _notes[i].has_meta("shown"): # getroffene bleiben verschwunden
			_notes[i].set_meta("shown", true)
			_notes[i].visible = true
		if _judge and _judge.held_note(_track.lanes[i]) == i: # bleibt auf der Trefferlinie liegen
			_flashes[_track.lanes[i]].albedo_color.a = 0.6
			_shorten_held(i, z)
		elif _notes[i].has_meta("held"): # losgelassen
			_notes[i].visible = false
		elif z - _track.lengths[i] / 1000.0 * SPEED > 5.0: # auch der Schweif ist vorbei
			_notes[i].visible = false
	for lane in LANES:
		_keys[lane].rotation.x = lerpf(_keys[lane].rotation.x, 0.0, 1.0 - exp(-14.0 * delta))
		_flashes[lane].albedo_color.a = lerpf(_flashes[lane].albedo_color.a, 0.0, 1.0 - exp(-9.0 * delta))
	_progress.value = clampf(float(_song_ms) / _track.length_ms(), 0.0, 1.0)
	_mute_label.visible = _is_muted()
	_judge_fade = maxf(0.0, _judge_fade - delta * 1.8)
	_judge_label.modulate.a = minf(1.0, _judge_fade)
	if _judge:
		_score_label.text = str(_judge.score)
		_streak_label.text = "Serie %d" % _judge.streak
		_factor_label.text = "×%d" % _judge.multiplier()
		_streak_label.modulate = _streak_color(_judge.streak)
		_factor_label.modulate = _streak_label.modulate
	if _state == State.RUNNING:
		if song < 0.0:
			_center_label.text = "Finger auf D  F  J  K  oder die Pfeiltasten!" if _judge else ""
		else:
			_center_label.text = ""


## Was von einer gehaltenen Note schon gespielt ist, verschwindet an der Trefferlinie.
func _shorten_held(i: int, z: float) -> void:
	var length := _track.lengths[i] / 1000.0 * SPEED
	var left := clampf(length - z, 0.01, length)
	_notes[i].set_meta("held", true)
	_notes[i].position.z = minf(z, 0.0)
	var tail: MeshInstance3D = _notes[i].get_child(0)
	tail.scale.z = left / length
	tail.position.z = -left / 2.0


func _is_muted() -> bool:
	return is_participant() and minf(Settings.volume, Settings.music_volume) <= 0.001


func _show_judgement(text: String, color: Color) -> void:
	_judge_label.text = text
	_judge_label.add_theme_color_override("font_color", color)
	_judge_fade = 1.3


func _refresh_list() -> void:
	if _list == null:
		return
	var order: Array[int] = players.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return _rank_value(a) > _rank_value(b))
	if is_team_mode():
		_sort_teams(order)
	for id in order:
		var row: Dictionary = _rows[id]
		if not is_team_mode():
			_list.move_child(row["row"], -1)
		row["score"].text = "weg" if _left.has(id) else str(_scores[id])
		row["row"].modulate.a = 0.4 if _left.has(id) else 1.0
		row["streak"].text = _streak_text(_streaks[id])
		row["streak"].add_theme_color_override("font_color", _streak_color(_streaks[id]))
		if _state == State.RUNNING:
			_characters[id].anim = "cheer" if _streaks[id] >= CHEER_STREAK else "idle"


## Teams nach Durchschnitt, darunter ihre Spieler (in der Reihenfolge von order).
func _sort_teams(order: Array[int]) -> void:
	var averages := teams.map(_team_average)
	var by_rank := range(teams.size())
	by_rank.sort_custom(func(a: int, b: int) -> bool: return averages[a] > averages[b])
	for i: int in by_rank:
		_list.move_child(_team_rows[i]["row"], -1)
		_team_rows[i]["score"].text = "Ø %d" % roundi(averages[i]) if averages[i] >= 0.0 else "weg"
		for id in order:
			if teams[i].has(id):
				_list.move_child(_rows[id]["row"], -1)


## Serie und Faktor, z. B. „27 ×3“
func _streak_text(streak: int) -> String:
	return "%d ×%d" % [streak, Judge.multiplier_for(streak)]


func _streak_color(streak: int) -> Color:
	return STREAK_COLORS[Judge.multiplier_for(streak) - 1]


func _rank_value(id: int) -> int:
	return -1 if _left.has(id) else int(_scores[id])


func _build_stage() -> void:
	_add_box(self, Vector3(60, 0.2, 70), Vector3(0, STAGE_Y - 0.1, -20),
			SurfaceMaterial.make(Color(0.3, 0.19, 0.13), SurfaceMaterial.Kind.WOOD))
	_add_box(self, Vector3(60, 26, 0.4), Vector3(0, 12, -44),
			SurfaceMaterial.make(Color(0.42, 0.05, 0.1), SurfaceMaterial.Kind.PLASTER))
	_stage = Stage.new()
	add_child(_stage)
	# Notenbahn mit Trennlinien und Trefferlinie
	_add_box(self, Vector3(LANES + 0.3, 0.2, ROAD_LENGTH), Vector3(0, -0.12, -ROAD_LENGTH / 2.0), _flat(Color(0.07, 0.07, 0.1)))
	for i in LANES + 1:
		_add_box(self, Vector3(0.04, 0.02, ROAD_LENGTH), Vector3(i - LANES / 2.0, 0.0, -ROAD_LENGTH / 2.0),
				_flat(Color(0.35, 0.35, 0.45)))
	_add_box(self, Vector3(LANES + 0.3, 0.05, 0.16), Vector3(0, 0.02, 0), _flat(Color(1, 1, 1), 1.5))
	# Klaviertasten (C D E F), am hinteren Ende gelagert
	for lane in LANES:
		var key := Node3D.new()
		key.position = Vector3(_lane_x(lane), 0, 0.1)
		add_child(key)
		_keys.append(key)
		_add_box(key, Vector3(0.95, 0.3, 1.6), Vector3(0, -0.1, 0.8), _flat(Color(0.95, 0.94, 0.9)))
		_add_box(key, Vector3(0.95, 0.02, 0.35), Vector3(0, 0.06, 0.25), _flat(COLORS[lane], 0.4))
		var label := Label3D.new()
		label.text = KEY_NAMES[lane]
		label.font_size = 80
		label.pixel_size = 0.005
		label.modulate = Color(0.12, 0.12, 0.16)
		label.outline_size = 0
		label.rotation.x = -PI / 2.0
		label.position = Vector3(0, 0.07, 0.95)
		key.add_child(label)
		var flash := StandardMaterial3D.new()
		flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash.albedo_color = Color(COLORS[lane], 0.0)
		_flashes.append(flash)
		_add_box(self, Vector3(0.92, 0.5, 0.7), Vector3(_lane_x(lane), 0.28, 0), flash)
	for gap: int in [0, 1]: # zwischen E und F ist keine schwarze Taste
		_add_box(self, Vector3(0.42, 0.26, 0.5), Vector3(_lane_x(gap) + 0.5, 0.08, 0.36), _flat(Color(0.05, 0.05, 0.06)))
	_missed_mat = _flat(Color(0.3, 0.3, 0.33), 0.0)


func _build_notes() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.84, 0.24, 0.5)
	var mats: Array[StandardMaterial3D] = []
	var tails: Array[StandardMaterial3D] = []
	for lane in LANES:
		mats.append(_flat(COLORS[lane], 0.6))
		tails.append(_flat(COLORS[lane].darkened(0.25), 0.35))
	for i in _track.times.size():
		var note := MeshInstance3D.new()
		note.mesh = mesh
		note.material_override = mats[_track.lanes[i]]
		note.position = Vector3(_lane_x(_track.lanes[i]), 0.14, -ROAD_LENGTH)
		note.visible = false
		add_child(note)
		if _track.lengths[i] > 0: # gehaltene Note: Schweif bis zu ihrem Ende
			var length := _track.lengths[i] / 1000.0 * SPEED
			_add_box(note, Vector3(0.5, 0.14, length), Vector3(0, -0.02, -length / 2.0), tails[_track.lanes[i]])
		_notes.append(note)


## Alle Figuren stehen als Band links und rechts der Bahn, die eigene vorn links. Im Team-Modus
## stehen die Teams abwechselnd, bei zweien also eines links und eines rechts.
func _build_characters() -> void:
	var order: Array[int] = players.duplicate()
	if order.has(local_id()):
		order.erase(local_id())
		order.push_front(local_id())
	if is_team_mode():
		order.clear()
		for k in teams[0].size():
			for team: Array in teams:
				if k < team.size():
					order.append(team[k])
	for i in order.size():
		var id := order[i]
		var character: Character = CharacterScene.instantiate()
		add_child(character)
		character.setup_for_player(id)
		var row := i / 2
		var side := -1.0 if i % 2 == 0 else 1.0
		character.position = Vector3(side * (4.3 + 0.5 * row), STAGE_Y, -3.5 - 3.2 * row)
		character.rotation.y = PI + side * -0.35 # Blick (-Z) nach vorn zum Spieler, leicht zur Mitte
		_characters[id] = character
		_stage.add_member(id, character, i)


func _lane_x(lane: int) -> float:
	return lane - (LANES - 1) / 2.0


## Emission ist immer eingeschaltet, damit es nur eine Shader-Variante gibt.
func _flat(color: Color, glow := 0.05) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow
	return mat


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)


func _build_hud() -> void:
	var top := _add_column(Control.PRESET_CENTER_TOP, Vector2(-300, 12), 600)
	_title_label = _make_label(24, Color(1, 0.85, 0.4))
	_title_label.text = "♪  %s  (%s)" % [_track.title, _track.level] if _track else "Kein Track gefunden"
	top.add_child(_title_label)
	if _track and _track.composer != "":
		var composer := _make_label(16, Color(0.85, 0.85, 0.9))
		composer.text = _track.composer
		top.add_child(composer)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.max_value = 1.0
	_progress.step = 0.001
	_progress.custom_minimum_size = Vector2(0, 8)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_progress)

	var left := _add_column(Control.PRESET_TOP_LEFT, Vector2(16, 60), 260)
	_score_label = _make_label(52, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	left.add_child(_score_label)
	_delay_label = _make_label(15, Color(0.75, 0.78, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	left.add_child(_delay_label)
	# Unten, links neben den Klaviertasten: groß die eigene Serie
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.anchor_left = 0.02
	bottom.anchor_right = 0.28
	bottom.offset_top = -190
	bottom.offset_bottom = -24
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(bottom)
	_streak_label = _make_label(54, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	bottom.add_child(_streak_label)
	_factor_label = _make_label(54, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	bottom.add_child(_factor_label)
	if is_participant():
		_update_delay_label()
	else:
		_streak_label.text = "Du schaust zu."

	# Ohne Musik gibt es keinen Takt
	_mute_label = _make_label(24, Color(1.0, 0.55, 0.4))
	_mute_label.text = "Deine Musik ist stumm! Mach sie in den Einstellungen lauter, sonst fehlt dir der Takt."
	_mute_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mute_label.visible = _is_muted()
	top.add_child(_mute_label)

	_judge_label = _make_label(38, Color.WHITE)
	_judge_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_judge_label.position = Vector2(-300, 60)
	_judge_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_judge_label)
	_center_label = _make_label(40, Color(1, 0.85, 0.3))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -120)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)

	# Spielerliste rechts
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.7)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-16 - 270, 60)
	panel.custom_minimum_size = Vector2(270, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(panel)
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_list)
	for id in players:
		_list.add_child(_make_row(id))
	for i in teams.size():
		_list.add_child(_make_team_row(i))
	_refresh_list()


func _make_row(id: int) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(16, 16)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.color = NetworkManager.get_player_color(id)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)
	var name_label := _make_label(18, Color(1, 0.9, 0.5) if id == local_id() else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.text = get_player_name(id)
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var streak := _make_label(16, Color(0.7, 0.75, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(streak)
	var score := _make_label(18, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	score.custom_minimum_size = Vector2(66, 0)
	row.add_child(score)
	_rows[id] = { "row": row, "score": score, "streak": streak }
	return row


func _make_team_row(team: int) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var color := Teams.team_color(team)
	var name_label := _make_label(20, color, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.text = Teams.team_name(team)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var score := _make_label(20, color, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(score)
	_team_rows.append({ "row": row, "score": score })
	return row


func _update_delay_label() -> void:
	_delay_label.text = "Ton-Versatz: %d ms  (Bild auf/ab)" % Settings.audio_delay_ms


func _add_column(preset: Control.LayoutPreset, pos: Vector2, width: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(preset)
	box.position = pos
	box.custom_minimum_size = Vector2(width, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(box)
	return box


func _make_label(font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
