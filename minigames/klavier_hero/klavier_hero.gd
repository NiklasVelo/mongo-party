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
const Hud := preload("res://minigames/klavier_hero/klavier_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const RoadShader := preload("res://minigames/klavier_hero/bahn.gdshader")
const FlashShader := preload("res://minigames/klavier_hero/anschlag.gdshader")

const LANES := Judge.LANES
const KEYS: Array[Key] = [KEY_D, KEY_F, KEY_J, KEY_K]
const ARROWS: Array[Key] = [KEY_LEFT, KEY_DOWN, KEY_UP, KEY_RIGHT]
const KEY_NAMES: Array[String] = ["D", "F", "J", "K"]
## Controller: je Taste ein eigener Finger (LT, LB, RB, RT), so geht jeder Griff. Mit den Daumen: Steuerkreuz links/runter, A, B.
const PAD_LANES := {
	JOY_BUTTON_LEFT_SHOULDER: 1, JOY_BUTTON_RIGHT_SHOULDER: 2,
	JOY_BUTTON_DPAD_LEFT: 0, JOY_BUTTON_DPAD_DOWN: 1, JOY_BUTTON_DPAD_RIGHT: 1, JOY_BUTTON_X: 2, JOY_BUTTON_A: 2, JOY_BUTTON_B: 3,
}
const PAD_TRIGGERS := { JOY_AXIS_TRIGGER_LEFT: 0, JOY_AXIS_TRIGGER_RIGHT: 3 }
const PAD_NAMES: Array[String] = ["LT", "LB", "RB", "RT"]
## Trigger: ab hier angeschlagen, ab hier losgelassen
const TRIGGER_ON := 0.4
const TRIGGER_OFF := 0.3
## Rechter Stick hoch/runter stellt den Ton-Versatz; der nächste Schritt geht erst, wenn er wieder in der Mitte war.
const DELAY_ON := 0.8
const DELAY_OFF := 0.4
const COLORS: Array[Color] = [Color(0.95, 0.25, 0.35), Color(0.95, 0.9, 0.3),
	Color(0.25, 0.85, 0.45), Color(0.3, 0.6, 1.0)]
## Farbe der Serie bei einfachen, doppelten, dreifachen und vierfachen Punkten
const STREAK_COLORS: Array[Color] = [Color(0.8, 0.83, 0.9), Color(0.45, 0.9, 1.0), Color(1.0, 0.65, 0.25),
	Color(1.0, 0.9, 0.3)]
const QUALITY_NAMES: Array[String] = ["Perfekt!", "Gut"] # loc
const QUALITY_COLORS: Array[Color] = [Color(1.0, 0.85, 0.3), Color(0.5, 1.0, 0.6)]

## Vorlauf, bis der Track beginnt (Sekunden).
const LEAD := 3.0
## Danach klingt der Track noch aus, bevor der Sieger feststeht.
const TAIL_MS := 1500
## So lange wartet der Server höchstens auf die letzten Meldungen.
const END_GRACE_MS := 4000
## So lange steht das Schlussbild (finale.gd), danach kommt das Rundenergebnis.
const OUTRO_TIME := 4.0
const REPORT_INTERVAL := 0.1
const SCORE_INTERVAL := 0.25
## Hinkt ein Spieler weiter hinterher (langsam geladen), springt er im Track nach vorn.
const MAX_LAG := 1.5
const DELAY_STEP := 10

## Notenbahn (Meter): Taste 1 m breit, die Noten kommen aus -Z auf die Trefferlinie z = 0 zu.
const SPEED := 13.0
const ROAD_LENGTH := 32.0
const STAGE_Y := -0.6
## Lichtfarbe des Saals ohne Serie
const HALL_LIGHT := Color(1.0, 0.82, 0.5)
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
var _pad_keys: Dictionary = {} # gedrückte Knöpfe -> Taste
var _pad_triggers: Dictionary = {} # durchgedrückte Trigger -> Taste
var _delay_stick := false # rechter Stick steht oben oder unten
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
var _warned: Dictionary = {}

# Anzeige
var _notes: Array[MeshInstance3D] = []
var _first_note := 0
var _next_strike := 0 # nächste Note des Stücks, zu der die Orgel aufleuchtet
var _missed_mat: StandardMaterial3D
var _held_mats: Array[StandardMaterial3D] = []
var _road := ShaderMaterial.new()
var _keys: Array[Node3D] = []
var _key_labels: Array[Label3D] = []
var _flashes: Array[ShaderMaterial] = []
var _flash_power: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _characters: Dictionary = {}
var _stage: Stage
var _finale: Node
var _factor := 1
var _panels: HudKit.Layer
var _board: HudKit.Board
var _sheet: Hud.Sheet
var _points: Hud.Points
var _dial: Hud.Dial
var _verdict: Hud.Verdict
var _center_label: Label
var _mute_label: Label
var _wrong_sound: AudioStreamPlayer


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self, false) # nur die Namen: jeder Anschlag zählt als Ereignis, wie bei der Tastatur (_pad_input)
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
	_finale = Finale.make(self)
	_finale.hide_hud = false # die eigene Auswertung bleibt stehen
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
			_drop_lost_buttons()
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
	if _finale and _finale.finish_now():
		return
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
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_pad_input(event)
		return
	var key := event as InputEventKey
	if key == null or key.echo or _judge == null or _state != State.RUNNING:
		return
	var lane := maxi(KEYS.find(key.physical_keycode), ARROWS.find(key.physical_keycode))
	if not key.pressed: # zählt auch bei offenem Menü, sonst hinge die Taste
		if lane >= 0 and not _is_lane_down(lane):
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


## Wird die Taste noch von irgendwo gehalten (D und Pfeil, Trigger und Steuerkreuz)?
func _is_lane_down(lane: int) -> bool:
	return Input.is_physical_key_pressed(KEYS[lane]) or Input.is_physical_key_pressed(ARROWS[lane]) \
			or _pad_keys.values().has(lane) or _pad_triggers.values().has(lane)


## Controller: jedes Ereignis einzeln und sofort, wie eine Taste. Über die Abfrage je Bild (pad_play.gd) käme der Anschlag bis zu
## ein Bild später, und ein schneller ginge verloren.
func _pad_input(event: InputEvent) -> void:
	if _judge == null or MenuPad.skips(event):
		return
	var button := event as InputEventJoypadButton
	if button:
		if PAD_LANES.has(button.button_index):
			_pad_lane(_pad_keys, button.button_index, PAD_LANES[button.button_index], button.pressed)
		return
	var motion := event as InputEventJoypadMotion
	if PAD_TRIGGERS.has(motion.axis):
		var limit := TRIGGER_OFF if _pad_triggers.has(motion.axis) else TRIGGER_ON
		_pad_lane(_pad_triggers, motion.axis, PAD_TRIGGERS[motion.axis], motion.axis_value > limit)
	elif motion.axis == JOY_AXIS_RIGHT_Y:
		var tilt := absf(motion.axis_value)
		if tilt < DELAY_OFF:
			_delay_stick = false
		elif tilt > DELAY_ON and not _delay_stick:
			_delay_stick = true
			if not _pad_busy():
				_change_delay(DELAY_STEP if motion.axis_value < 0.0 else -DELAY_STEP)


## Noch nicht oder nicht mehr im Stück, Pausenmenü oder Emote-Rad offen: Dann zählt kein Anschlag.
func _pad_busy() -> bool:
	return _state != State.RUNNING or GameManager.local_menu_open or MenuPad.wheel_open


func _pad_lane(down: Dictionary, id: int, lane: int, on: bool) -> void:
	if on == down.has(id):
		return
	if on:
		down[id] = lane
		if not _pad_busy():
			_press(lane)
	else:
		down.erase(id) # Loslassen zählt auch bei offenem Menü
		if _state == State.RUNNING and not _is_lane_down(lane):
			_release(lane)


## Loslassen, das nicht hier ankam (Emote-Rad offen, Controller abgezogen): sonst hinge die Taste.
func _drop_lost_buttons() -> void:
	var pad := MenuPad.pad()
	for id: JoyButton in _pad_keys.keys():
		if pad < 0 or not Input.is_joy_button_pressed(pad, id):
			_pad_lane(_pad_keys, id, _pad_keys[id], false)
	for axis: JoyAxis in _pad_triggers.keys():
		if pad < 0 or Input.get_joy_axis(pad, axis) <= TRIGGER_OFF:
			_pad_lane(_pad_triggers, axis, _pad_triggers[axis], false)


func _press(lane: int) -> void:
	_update_clock() # der Anschlag zählt jetzt, nicht erst im nächsten Bild
	_on_missed(_judge.advance(_song_ms))
	var note := _judge.press(_song_ms, lane)
	_report.append(_song_ms)
	_report.append(lane)
	_keys[lane].rotation.x = 0.13
	if note < 0:
		_flash(lane, 0.35, Color(0.6, 0.6, 0.65))
		_stage.stumble(local_id())
		_verdict.say(tr("Daneben"), HudKit.RED)
		_wrong_sound.pitch_scale = randf_range(0.94, 1.06)
		_wrong_sound.play()
		return
	_flash(lane, 1.0, COLORS[lane])
	_stage.hit(Vector3(_lane_x(lane), 0.06, 0), COLORS[lane], _judge.last_quality == 0)
	_notes[note].visible = _track.lengths[note] > 0 # gehaltene laufen noch durch
	_delta_sum += _judge.last_delta
	_set_melody(true)
	_stage.rock(local_id())
	var hint := ""
	if _judge.last_quality > 0:
		hint = tr("etwas zu spät") if _judge.last_delta > 0 else tr("etwas zu früh")
	_verdict.say(QUALITY_NAMES[_judge.last_quality], QUALITY_COLORS[_judge.last_quality], hint)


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
		_flash(lane, 1.0, COLORS[lane])
		_stage.hit(Vector3(_lane_x(lane), 0.06, 0), COLORS[lane], true)
		_verdict.say(tr("Gehalten!"), QUALITY_COLORS[0])
	else:
		_verdict.say(tr("Zu früh losgelassen") if early else tr("Zu lange gehalten"), Color(0.75, 0.8, 0.9))


func _on_missed(notes: PackedInt32Array) -> void:
	if notes.is_empty():
		return
	for note in notes:
		_notes[note].material_override = _missed_mat
		if _track.lengths[note] > 0:
			(_notes[note].get_child(0) as MeshInstance3D).material_override = _missed_mat
	_set_melody(false)
	_stage.stumble(local_id())
	_verdict.say(tr("Verpasst"), HudKit.RED)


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
	_update_delay_note()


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
		return # das Schlussbild liefert die Rangliste ab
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
	# Immer die eigenen Punkte, auch im Team: die Regeln sind dieselben.
	for id: int in _judges:
		if _judges[id].score <= _judges[id].max_score():
			report_record([id], _judges[id].score)
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)
	_finale.play(_server_ranking(), _winner_note(winners), OUTRO_TIME)
	NetworkManager.log_info("Klavier-Hero: " + ", ".join(_judges.keys().map(func(id: int) -> String:
		var j: Judge = _judges[id]
		return "%s %d Punkte (%d getroffen, %d verpasst, %d daneben, Serie %d)" % [
				get_player_name(id), j.score, j.hits, j.missed, j.wrong, j.best_streak])))


## Klein unter dem Namen des Siegers.
func _winner_note(winners: Array) -> Dictionary:
	if winners.is_empty():
		return {}
	if is_team_mode():
		return Loc.msg_n("im Schnitt %d Punkte", "im Schnitt %d Punkte", roundi(_team_average(teams[get_team_of(winners[0])])))
	return Loc.msg_n("%d Punkte", "%d Punkte", _judges[winners[0]].score)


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
	_stage.finale(winners)
	create_tween().tween_property(_music, "volume_db", -40.0, OUTRO_TIME - 1.0)
	for panel: Control in [_board, _sheet, _points, _dial, _verdict]:
		panel.hide()
	_mute_label.hide()
	var text := ""
	if _judge:
		text = tr("%d von %d Noten, längste Serie %d") % [_judge.hits, _track.times.size(), _judge.best_streak]
		var average := _average_delta()
		if absi(average) >= 25:
			text += "\n" + Keybinds.fill(tr(PadPlay.text("Du bist im Schnitt %d ms zu spät: Ton-Versatz mit Bild auf ändern" if average > 0
					else "Du bist im Schnitt %d ms zu früh: Ton-Versatz mit Bild ab ändern"))) % absi(average) # loc
	_center_label.text = text
	_center_label.offset_top = 60.0 # unter dem Kinobalken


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
			_flash(_track.lanes[i], 0.65, COLORS[_track.lanes[i]])
			_shorten_held(i, z)
		elif _notes[i].has_meta("held"): # losgelassen
			_notes[i].visible = false
		elif z - _track.lengths[i] / 1000.0 * SPEED > 5.0: # auch der Schweif ist vorbei
			_notes[i].visible = false
	while _next_strike < _notes.size() and _track.times[_next_strike] <= _song_ms:
		_stage.strike(_track.lanes[_next_strike])
		_next_strike += 1
	for lane in LANES:
		_keys[lane].rotation.x = lerpf(_keys[lane].rotation.x, 0.0, 1.0 - exp(-14.0 * delta))
		_flash_power[lane] *= exp(-9.0 * delta)
		_flashes[lane].set_shader_parameter(&"power", _flash_power[lane])
	_road.set_shader_parameter(&"press", Vector4(_flash_power[0], _flash_power[1], _flash_power[2], _flash_power[3]))
	if _state == State.OUTRO:
		return
	_sheet.set_progress(clampf(float(_song_ms) / _track.length_ms(), 0.0, 1.0))
	_mute_label.visible = _is_muted()
	if _judge:
		_points.set_score(_judge.score)
		_dial.set_streak(_judge.streak, _streak_color(_judge.streak))
		_update_mood()
	if _state == State.RUNNING:
		if song < 0.0:
			_center_label.text = Keybinds.fill(tr(PadPlay.text("Finger auf D  F  J  K  oder die Pfeiltasten!"))) if _judge else ""
		else:
			_center_label.text = ""


## Saal und Bahn nehmen die Farbe der eigenen Serie an.
func _update_mood() -> void:
	var factor := _judge.multiplier()
	if factor == _factor:
		return
	var color := _streak_color(_judge.streak)
	var energy := (factor - 1) / 3.0
	_road.set_shader_parameter(&"mood", color)
	_road.set_shader_parameter(&"energy", energy)
	_stage.set_mood(color if factor > 1 else HALL_LIGHT, energy)
	if factor > _factor:
		_stage.level_up(local_id(), color)
	_factor = factor


func _flash(lane: int, power: float, color: Color) -> void:
	_flash_power[lane] = maxf(_flash_power[lane], power)
	_flashes[lane].set_shader_parameter(&"tint", color)


## Was von einer gehaltenen Note schon gespielt ist, verschwindet an der Trefferlinie.
func _shorten_held(i: int, z: float) -> void:
	var length := _track.lengths[i] / 1000.0 * SPEED
	var left := clampf(length - z, 0.01, length)
	if not _notes[i].has_meta("held"):
		_notes[i].set_meta("held", true)
		(_notes[i].get_child(0) as MeshInstance3D).material_override = _held_mats[_track.lanes[i]]
	_notes[i].position.z = minf(z, 0.0)
	var tail: MeshInstance3D = _notes[i].get_child(0)
	tail.scale.z = left / length
	tail.position.z = -left / 2.0


func _is_muted() -> bool:
	return is_participant() and minf(Settings.volume, Settings.music_volume) <= 0.001


func _refresh_list() -> void:
	if _board == null:
		return
	var scores := {}
	var extra := {}
	for id in players:
		scores[id] = _rank_value(id)
		var color := _streak_color(_streaks[id])
		# Zwei leere Plätze machen Raum für „27 ×3“
		extra[id] = { "gone": _left.has(id), "marks": [] if _left.has(id) else [[_draw_nothing, color], [_draw_nothing, color],
				[_draw_streak.bind(int(_streaks[id])), color]] }
		if _state == State.RUNNING:
			_characters[id].anim = "cheer" if _streaks[id] >= CHEER_STREAK else "idle"
	_board.set_rows(HudKit.Scores.rows(self, scores, true, extra), _team_rows())


## Teams nach Durchschnitt.
func _team_rows() -> Array:
	var averages := teams.map(_team_average)
	var by_rank := range(teams.size())
	by_rank.sort_custom(func(a: int, b: int) -> bool: return averages[a] > averages[b])
	return by_rank.map(func(i: int) -> Dictionary:
		return { "team": i, "name": Teams.team_name(i), "color": Teams.team_color(i),
				"value": "Ø %d" % roundi(averages[i]) if averages[i] >= 0.0 else tr("weg") })


func _draw_nothing(_node: CanvasItem, _at: Vector2, _radius: float, _color: Color) -> void:
	pass


## Serie und Faktor in der Rangliste, z. B. „27 ×3“
func _draw_streak(node: CanvasItem, at: Vector2, radius: float, color: Color, streak: int) -> void:
	node.draw_string(ThemeDB.fallback_font, at + Vector2(radius - 60.0, radius * 0.75), "%d ×%d" % [streak, Judge.multiplier_for(streak)],
			HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 13, color)


func _streak_color(streak: int) -> Color:
	return STREAK_COLORS[Judge.multiplier_for(streak) - 1]


func _rank_value(id: int) -> int:
	return -1 if _left.has(id) else int(_scores[id])


func _build_stage() -> void:
	_stage = Stage.new()
	add_child(_stage)
	_stage.build(self, COLORS)
	# Notenbahn: Sockel aus schwarzem Klavierlack, darauf die leuchtende Fläche
	var poly := LowPoly.new()
	var ebony := Color(0.09, 0.07, 0.11)
	var gold := Color(0.93, 0.66, 0.24)
	poly.block(Vector3(LANES + 0.36, 0.55, ROAD_LENGTH + 0.4), Vector3(0, -0.31, -ROAD_LENGTH / 2.0), ebony)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.08, 0.07, ROAD_LENGTH + 0.4), Vector3(side * (LANES / 2.0 + 0.2), -0.13, -ROAD_LENGTH / 2.0), gold.darkened(0.1))
		for i in 11: # Lampen am Sockel
			poly.block(Vector3(0.05, 0.1, 0.1), Vector3(side * (LANES / 2.0 + 0.2), -0.32, -1.5 - i * 3.0), Color(1.0, 0.78, 0.45), Vector3.ZERO, true)
		# Wangen des Klaviers neben den Tasten
		poly.block(Vector3(0.42, 0.62, 2.3), Vector3(side * (LANES / 2.0 + 0.23), -0.14, 0.95), ebony)
		poly.block(Vector3(0.3, 0.1, 2.2), Vector3(side * (LANES / 2.0 + 0.23), 0.21, 0.95), ebony.lightened(0.1))
		poly.block(Vector3(0.06, 0.05, 2.2), Vector3(side * (LANES / 2.0 + 0.05), 0.19, 0.95), gold)
	poly.block(Vector3(LANES, 0.3, 0.1), Vector3(0, -0.12, 0.1), Color(0.5, 0.05, 0.12)) # Filz hinter den Tasten
	poly.commit(self, false)
	var plane := PlaneMesh.new()
	plane.size = Vector2(LANES + 0.3, ROAD_LENGTH)
	_road.shader = RoadShader
	_road.set_shader_parameter(&"lane_colors", PackedColorArray(COLORS))
	_road.set_shader_parameter(&"width", LANES + 0.3)
	_road.set_shader_parameter(&"reach", ROAD_LENGTH)
	_add_mesh(self, plane, Vector3(0, -0.015, -ROAD_LENGTH / 2.0), _road)
	_add_box(self, Vector3(LANES + 0.1, 0.05, 0.13), Vector3(0, 0.02, 0), _bright(Color(1.35, 1.35, 1.35)))
	# Klaviertasten (C D E F), am hinteren Ende gelagert
	var glow := QuadMesh.new()
	glow.size = Vector2(0.94, 0.62)
	var ivory_mat := _note_material(0.92)
	for lane in LANES:
		var key := Node3D.new()
		key.position = Vector3(_lane_x(lane), 0, 0.1)
		add_child(key)
		_keys.append(key)
		var ivory := Color(0.97, 0.95, 0.89)
		var shape := LowPoly.new()
		shape.block(Vector3(0.95, 0.24, 1.6), Vector3(0, -0.13, 0.8), ivory.darkened(0.12))
		shape.block(Vector3(0.89, 0.06, 1.56), Vector3(0, 0.02, 0.79), ivory)
		shape.block(Vector3(0.95, 0.05, 0.1), Vector3(0, -0.01, 1.6), ivory.lightened(0.3))
		shape.block(Vector3(0.89, 0.03, 0.4), Vector3(0, 0.05, 0.23), COLORS[lane])
		shape.block(Vector3(0.6, 0.02, 0.06), Vector3(0, 0.055, 1.32), COLORS[lane])
		shape.commit(key, false, ivory_mat)
		var label := Label3D.new()
		Loc.raw(label)
		_key_labels.append(label)
		label.font = PartyTheme.TitleFont
		label.font_size = 80
		label.pixel_size = 0.0055
		label.modulate = Color(0.16, 0.1, 0.24)
		label.outline_size = 0
		label.rotation.x = -PI / 2.0
		label.position = Vector3(0, 0.06, 0.86)
		key.add_child(label)
		var flash := ShaderMaterial.new()
		flash.shader = FlashShader
		flash.set_shader_parameter(&"tint", COLORS[lane])
		_flashes.append(flash)
		_add_mesh(self, glow, Vector3(_lane_x(lane), 0.33, 0.02), flash)
	for gap: int in [0, 1]: # zwischen E und F ist keine schwarze Taste
		var black := LowPoly.new()
		black.block(Vector3(0.42, 0.2, 0.52), Vector3(0, 0, 0), Color(0.07, 0.06, 0.09))
		black.block(Vector3(0.32, 0.07, 0.44), Vector3(0, 0.12, -0.02), Color(0.2, 0.18, 0.26))
		black.commit(self, false).position = Vector3(_lane_x(gap) + 0.5, 0.1, 0.38)
	_missed_mat = _bright(Color(0.24, 0.23, 0.29))
	refill_keys()


## Noten leuchten selbst, sind also in jedem Licht gleich gut zu sehen. Die helle Linie in der Mitte liegt genau auf der
## Anschlagzeit: Fällt sie mit der Trefferlinie zusammen, ist es perfekt.
func _build_notes() -> void:
	var meshes: Array[ArrayMesh] = []
	var tails: Array[StandardMaterial3D] = []
	for lane in LANES:
		var color := COLORS[lane]
		var poly := LowPoly.new()
		poly.block(Vector3(0.86, 0.12, 0.54), Vector3(0, -0.07, 0), color.darkened(0.38))
		poly.block(Vector3(0.8, 0.12, 0.46), Vector3(0, 0.04, 0), color)
		poly.block(Vector3(0.66, 0.03, 0.3), Vector3(0, 0.11, 0), color.lightened(0.22))
		poly.block(Vector3(0.6, 0.02, 0.08), Vector3(0, 0.13, 0), Color.WHITE)
		var sample := poly.commit(self, false, _note_material())
		meshes.append(sample.mesh)
		sample.queue_free()
		tails.append(_bright(color.darkened(0.28)))
		_held_mats.append(_bright(color.lightened(0.3) * 1.25))
	for i in _track.times.size():
		var note := MeshInstance3D.new()
		note.mesh = meshes[_track.lanes[i]]
		note.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		note.position = Vector3(_lane_x(_track.lanes[i]), 0.14, -ROAD_LENGTH)
		note.visible = false
		add_child(note)
		if _track.lengths[i] > 0: # gehaltene Note: Schweif bis zu ihrem Ende
			var length := _track.lengths[i] / 1000.0 * SPEED
			_add_box(note, Vector3(0.46, 0.1, length), Vector3(0, -0.04, -length / 2.0), tails[_track.lanes[i]])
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
		for k in players.size(): # Teams können ungleich groß sein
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
		# versetzt, damit sich Figuren und Namen nicht verdecken
		character.position = Vector3(side * (4.2 if row % 2 == 0 else 6.2), STAGE_Y, -3.6 - 2.9 * row)
		character.rotation.y = PI + side * -0.35 # Blick (-Z) nach vorn zum Spieler, leicht zur Mitte
		_characters[id] = character
		_stage.add_member(id, character, i)


func _lane_x(lane: int) -> float:
	return lane - (LANES - 1) / 2.0


## Unbeleuchtet: überall gleich hell.
func _bright(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


func _note_material(light := 1.12) -> StandardMaterial3D:
	var mat := _bright(Color(light, light, light))
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(parent, mesh, pos, mat)


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _build_hud() -> void:
	_panels = HudKit.make(self)
	_sheet = _panels.add(Hud.Sheet.new(), HudKit.TOP)
	if _track:
		_sheet.title = _track.title
		_sheet.composer = _track.composer
		_sheet.level = _track.level
	else:
		_sheet.title = tr("Kein Track gefunden")
	_board = _panels.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
	_board.title = "Punkte"
	_board.width = 290.0
	_board.max_height = 360.0
	_points = _panels.add(Hud.Points.new(), HudKit.TOP_LEFT)
	# Links und rechts neben den Klaviertasten, die immer in der Mitte liegen
	_dial = _panels.add(Hud.Dial.new(), HudKit.BOTTOM, Vector2(-375, 0))
	_verdict = _panels.add(Hud.Verdict.new(), HudKit.BOTTOM, Vector2(410, -62))
	for panel: Control in [_points, _dial, _verdict]:
		panel.visible = is_participant()
	_update_delay_note()

	_center_label = _add_line(30, PartyTheme.GOLD, 118)
	if not is_participant():
		_center_label.text = "Du schaust zu."
	# Ohne Musik gibt es keinen Takt
	_mute_label = _add_line(20, Color(1.0, 0.55, 0.4), 160)
	_mute_label.text = "Deine Musik ist stumm! Mach sie in den Einstellungen lauter, sonst fehlt dir der Takt."
	_mute_label.visible = _is_muted()
	_refresh_list()


## Gerät gewechselt (pad_play.gd): Auf den Tasten und unter den Punkten stehen jetzt dessen Namen.
func refill_keys() -> void:
	for lane in _key_labels.size():
		_key_labels[lane].text = PadPlay.button_name(PAD_NAMES[lane]) if MenuPad.pad() >= 0 else KEY_NAMES[lane]
	_update_delay_note()


func _update_delay_note() -> void:
	if _points:
		_points.set_note(Keybinds.fill(tr(PadPlay.text("Ton-Versatz: %d ms  (Bild auf/ab)"))) % Settings.audio_delay_ms) # loc


## Zeile in der Titelschrift, oben in der Mitte.
func _add_line(font_size: int, color: Color, top: float) -> Label:
	var label := PartyTheme.title("", font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.offset_left = -420.0
	label.offset_right = 420.0
	label.offset_top = top
	_hud.add_child(label)
	return label
