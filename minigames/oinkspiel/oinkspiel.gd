extends Minigame
## Oinkspiel: Alle oinken in echt ins Mikrofon. Wer in DURATION Sekunden am öftesten oinkt, gewinnt.
##
## Datenschutz: Das Mikrofon hört nur der eigene Rechner ab (oink_mikro.gd), dort zählt oink_zaehler.gd die Oinks, und
## übers Netz geht nur deren Zahl (_rpc_oink). Ton wird nie verschickt und nie gespeichert. Es geht erst in start() an,
## beim ersten Mal auf diesem Rechner erst nach einer Frage, die Leiste unten zeigt es an, und nach dem letzten Oink ist
## es aus (dazu bei jedem Ende der Szene von selbst).
##
## Ablauf (der Server schaltet weiter, _rpc_phase):
##   TUNE   Einpegeln: kurz still (Raumlautstärke), dann zwei Probe-Oinks. Endet, sobald alle bereit sind
##   READY  3-2-1
##   OINK   es zählt
##   STOP   letzte Oinks sind noch unterwegs, dann Schlussbild (finale.gd)
##
## Ohne Mikrofon oder ohne Erlaubnis oinkt man mit der Sprungtaste. Dabei gilt dieselbe Regel wie beim Mikrofon: Zwischen
## zwei Oinks ist Pause. Wer zu früh drückt, verschluckt sich und muss neu Luft holen; Hämmern bringt also nichts.
##
## Solange das Mikrofon an ist, macht das Spiel auf diesem Rechner keinen Ton, sonst zählte es die Oinks der anderen aus
## dem Lautsprecher mit. Tests: tools/oink_zaehler_test.gd (Zähler, Obergrenze) und tools/oinkspiel_test.tscn (Spiel).

const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const TeamColors := preload("res://core/teams.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Saustall := preload("res://minigames/oinkspiel/saustall.gd")
const OinkHud := preload("res://minigames/oinkspiel/oink_hud.gd")
const Zaehler := preload("res://minigames/oinkspiel/oink_zaehler.gd")
const Grenze := preload("res://minigames/oinkspiel/oink_grenze.gd")
const Mikro := preload("res://minigames/oinkspiel/oink_mikro.gd")

enum Phase { WAIT, TUNE, READY, OINK, STOP, DONE }
## Womit der eigene Spieler oinkt: noch gefragt, Mikrofon (still, Probe, fertig) oder Taste.
enum Voice { NONE, ASK, QUIET, PROBE, MIC, KEY }

const TUNE_TIME := 14.0
const TUNE_MIN := 3.0
const READY_TIME := 3.0
const DURATION := 25.0
const STOP_TIME := 0.5
const FINALE_TIME := 4.0
const QUIET_TIME := 2.0
const PROBES := 2
## So lange wartet ein Spieler auf seine Probe-Oinks, dann hält er die anderen nicht mehr auf.
const PROBE_TIME := 5.0
## So kurz vor dem Ende des Einpegelns lohnt es sich nicht mehr, das Mikrofon noch einzuschalten.
const MIC_NEEDS := 3.0
## In dieser Zeit zählt noch keine Antwort auf die Frage: Wer schon auf die Taste hämmert, sagt damit nicht Ja.
const ASK_LOCK := 1.0
const SEND_INTERVAL := 0.1
## Atem für die Taste: eine Spur länger als 1 / Grenze.KEY_RATE, damit der Server nie etwas verwirft.
const BREATH := 0.52
## Gemerkt wird auf diesem Rechner nur, dass man das Mikrofon hier schon einmal erlaubt hat.
const CONSENT := "oinkspiel_mikrofon"
const HOP_TIME := 0.3
const BUBBLE_TIME := 0.55

var _phase := Phase.WAIT
var _left := 0.0
var _age := 0.0 # Sekunden in dieser Phase
var _hud: OinkHud
var _stall: Saustall
var _fx: Node3D
var _finale: Finale
var _spots: Array[Vector3] = []
var _figures: Dictionary = {} # id -> Character
var _places: Dictionary = {} # id -> Platz im Stall
var _bubbles: Dictionary = {} # id -> Label3D
var _hop: Dictionary = {} # id -> Sekunden seit dem letzten Oink
var _counts: Dictionary = {} # id -> Oinks, wie der Server sie zählt
var _gone: Dictionary = {}
var _trophies: Array[Node3D] = []
var _last_sound := 0.0
var _camera_home := Vector3.ZERO
var _camera_to := Transform3D.IDENTITY # Schlussbild
var _camera_time := -1.0
var _kick := 0.0
var _time := 0.0
@onready var _camera: Camera3D = $Camera

# Eigener Spieler
var _voice := Voice.NONE
var _voice_time := 0.0
var _mic: Mikro
var _ears: Zaehler
var _total := 0 # alle eigenen Oinks, auch die zur Probe
var _breath := BREATH
var _choked := false
var _loud := -90.0
var _told_ready := false
var _no_mic := false # versucht, aber es kam nichts
var _bot := false
var _bot_timer := 0.0
var _bot_row := 5

# Nur Server
var _limit: Grenze
var _ready_ids: Dictionary = {}
var _send_timer := 0.0


func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_finale = Finale.make(self)
	_finale.move_camera = false # der Stall hat keine Kollision, die fertige Kamerafahrt landete in der Rückwand
	_fx = Fx.of(self)
	_limit = Grenze.new()
	_bot = CmdLine.has_flag("bot")
	_mic = Mikro.new()
	_mic.name = "Mikro"
	add_child(_mic)
	_mic.lost.connect(_on_mic_lost)
	_spots = Saustall.spots(p_players.size())
	var names: Array[String] = []
	var colors: Array[Color] = []
	var frames: Array[Color] = []
	for i in p_players.size():
		var id := p_players[i]
		names.append(get_player_name(id))
		colors.append(NetworkManager.get_player_color(id))
		frames.append(TeamColors.team_color(get_team_of(id)) if is_team_mode() else colors[i])
		_places[id] = i
	_stall = Saustall.new()
	add_child(_stall)
	_stall.build(names, colors, frames)
	for i in p_players.size():
		var id := p_players[i]
		var figure: Character = CharacterScene.instantiate()
		add_child(figure)
		figure.setup_for_player(id)
		figure.set_name_visible(false) # der Name steht auf dem Schild und verdeckt so niemanden
		figure.position = _spots[i]
		figure.rotation.y = PI - clampf(_spots[i].x * 0.03, -0.25, 0.25)
		figure.anim = "idle"
		Saustall.put_face(figure)
		_figures[id] = figure
		_hop[id] = 9.0
		_counts[id] = 0
		_limit.add_player(id)
		if not NetworkManager.is_dedicated_server():
			_bubbles[id] = _make_bubble(_spots[i])
	_place_camera(p_players.size())
	_hud = OinkHud.new(self)
	_hud.clock.hide()
	_hud.meter.visible = is_participant()
	_refresh_texts()
	_refresh_teams()


func start() -> void:
	if is_server():
		_enter(Phase.TUNE, TUNE_TIME)


func _place_camera(count: int) -> void:
	var width := Saustall.view_width(count)
	var distance := width / 2.0 / tan(deg_to_rad(_camera.fov / 2.0))
	var middle := width * 9.0 / 32.0 - width * 0.118 # unten bleibt Platz für die Leiste
	_camera_home = Vector3(0, middle + 2.4, distance + 1.0)
	_camera.look_at_from_position(_camera_home, Vector3(0, middle, 0))


func _make_bubble(spot: Vector3) -> Label3D:
	var bubble := Label3D.new()
	bubble.font = PartyTheme.TitleFont
	bubble.font_size = 64
	bubble.outline_size = 18
	bubble.pixel_size = 0.0062
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.modulate = Color(1.0, 0.72, 0.78)
	bubble.outline_modulate = PartyTheme.INK
	bubble.text = "OINK!"
	bubble.visible = false
	bubble.position = spot + Vector3(0, 0.8, 0.5)
	add_child(bubble)
	return bubble


# --- Ablauf ---------------------------------------------------------------------------------------------

## Nur Server: nächste Phase für alle.
func _enter(phase: Phase, seconds: float) -> void:
	_on_phase(phase, seconds)
	rpc_clients(&"_rpc_phase", int(phase), seconds)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase(phase: int, seconds: float) -> void:
	_on_phase(phase as Phase, seconds)


func _on_phase(phase: Phase, seconds: float) -> void:
	_phase = phase
	_left = seconds
	_age = 0.0
	match phase:
		Phase.TUNE:
			_begin_voice()
		Phase.READY:
			_settle_voice()
		Phase.OINK:
			_limit.start_counting()
			for id: int in _counts:
				_counts[id] = 0
			_refresh_counts()
		Phase.STOP:
			_mic.close()
			_sound("gong", -8.0)
	_hud.clock.visible = phase == Phase.OINK or phase == Phase.STOP
	_hud.clock.set_time(seconds if phase == Phase.OINK else 0.0)
	_refresh_texts()


func _process(delta: float) -> void:
	_animate(delta)
	if _phase == Phase.WAIT or _phase == Phase.DONE:
		return
	var before := _left
	_left = maxf(0.0, _left - delta)
	_age += delta
	_last_sound += delta
	if is_participant():
		if _bot:
			_tick_bot(delta)
		else:
			_tick_voice(delta)
	if (_phase == Phase.READY or _phase == Phase.OINK) and not _mic.is_open():
		Sfx.countdown(before, _left, self)
	if _phase == Phase.OINK:
		_hud.clock.set_time(_left)
	_refresh_texts()
	if is_server():
		_tick_server(delta)


func _tick_server(delta: float) -> void:
	var fresh := _limit.step(delta)
	if _phase == Phase.TUNE or _phase == Phase.READY:
		if not fresh.is_empty():
			_show_oinks(fresh)
			rpc_clients(&"_rpc_probe", fresh)
	else:
		_send_timer -= delta
		if _send_timer <= 0.0 and _counts != _limit.counts:
			_send_counts()
	if _phase == Phase.TUNE and _age >= TUNE_MIN and _left > 0.8 and _all_ready():
		_left = 0.8
	if _left > 0.0:
		return
	match _phase:
		Phase.TUNE:
			_enter(Phase.READY, READY_TIME)
		Phase.READY:
			_enter(Phase.OINK, DURATION)
		Phase.OINK:
			_enter(Phase.STOP, STOP_TIME)
		Phase.STOP:
			_end_game()


func _all_ready() -> bool:
	return players.all(func(id: int) -> bool: return _ready_ids.has(id) or _gone.has(id))


func _send_counts() -> void:
	_send_timer = SEND_INTERVAL
	var counts := _limit.counts.duplicate()
	_apply_counts(counts)
	rpc_clients(&"_rpc_counts", counts)


func _end_game() -> void:
	if _phase == Phase.DONE or not is_server():
		return
	_send_counts()
	for id: int in _counts:
		if not _gone.has(id):
			report_record([id], _counts[id])
	var ranking := _ranking()
	var winners: Array = ranking[0] if not ranking.is_empty() else []
	_on_over(winners)
	rpc_clients(&"_rpc_over", winners)
	_finale.play(ranking, _result_text(winners), FINALE_TIME)


func force_finish() -> void:
	if _finale.finish_now():
		return
	_on_over([])
	rpc_clients(&"_rpc_over", [])
	finish(_ranking())


## Im Team zählt der Durchschnitt je Kopf, so ist es auch mit ungleich großen Teams fair. Gleiche Werte teilen den Platz.
func _ranking() -> Array:
	return make_team_ranking(teams.map(_team_average)) if is_team_mode() else make_ranking(_limit.counts)


## Wer gegangen ist, zählt nicht mit; ist niemand mehr da: -1.
func _team_average(team: Array) -> float:
	var here := team.filter(func(id: int) -> bool: return not _gone.has(id))
	var sum := 0
	for id: int in here:
		sum += int(_counts.get(id, 0))
	return float(sum) / here.size() if not here.is_empty() else -1.0


func _result_text(winners: Array) -> Dictionary:
	if winners.is_empty():
		return {}
	if not is_team_mode():
		return Loc.msg_n("mit %d Oink", "mit %d Oinks", int(_counts.get(winners[0], 0)))
	var tenths := roundi(maxf(0.0, _team_average(teams[get_team_of(winners[0])])) * 10.0)
	return Loc.msg("im Schnitt %d,%d Oinks je Kopf", [tenths / 10, tenths % 10])


func on_player_left(id: int) -> void:
	_gone[id] = true
	_limit.forget(id)
	_ready_ids.erase(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_over(winners: Array) -> void:
	_on_over(winners)


## Alle Mikrofone sind aus, die Sieger recken die Goldene Sau, die anderen setzen sich.
func _on_over(winners: Array) -> void:
	_phase = Phase.DONE
	_mic.close()
	for display: Control in [_hud.board, _hud.meter, _hud.clock, _hud.teams]:
		if display:
			display.hide()
	_frame_winners(winners)
	for id: int in _figures:
		var figure: Character = _figures[id]
		figure.position = _spots[_places[id]]
		figure.scale = Vector3.ONE
		figure.anim = "cheer" if winners.has(id) else "sit"
		if winners.has(id) and not NetworkManager.is_dedicated_server():
			_give_trophy(figure)
	for bubble: Label3D in _bubbles.values():
		bubble.visible = false
	_stall.applaud()


## Schlussbild: Blick von vorn auf die Sieger, so nah, dass alle samt Goldener Sau zwischen den oberen Rand und das Namensband
## (unteres Drittel) passen.
func _frame_winners(winners: Array) -> void:
	if winners.is_empty() or NetworkManager.is_dedicated_server():
		return
	var low := Vector3.INF
	var high := -Vector3.INF
	for id: int in winners:
		if _places.has(id):
			low = low.min(_spots[_places[id]])
			high = high.max(_spots[_places[id]])
	if not low.is_finite():
		return
	var width := maxf(9.0, maxf(high.x - low.x + 3.4, (high.y - low.y + 2.9) * 3.0)) # Breite des Bildausschnitts in Metern
	var look := Vector3((low.x + high.x) / 2.0 + 0.25, high.y + 3.0 - width * 0.235, high.z)
	var distance := width / 2.0 / tan(deg_to_rad(_camera.fov / 2.0))
	_camera_to = Transform3D(Basis.IDENTITY, look + Vector3(0, distance * 0.14, distance)).looking_at(look)
	_camera_time = 0.0
	# Schilder hinter dem Namensband der Siegeranzeige (finale.gd) werden leer, sonst stünden zwei Texte aufeinander
	var screen := get_viewport().get_visible_rect().size
	var from_world := _camera_to.affine_inverse()
	for place in _spots.size():
		for label: Label3D in _stall.sign_labels(place):
			var at := from_world * label.global_position
			var y := screen.y / 2.0 - at.y / maxf(-at.z, 0.1) / tan(deg_to_rad(_camera.fov / 2.0)) * screen.x / 2.0
			label.visible = absf(y - screen.y * 0.76 - 9.0) > 100.0


func _give_trophy(figure: Character) -> void:
	var trophy := MeshInstance3D.new()
	trophy.mesh = Saustall.gold_mesh()
	trophy.scale = Vector3.ONE * 0.5
	trophy.rotation.y = PI
	figure.add_child(trophy)
	trophy.position = Vector3(0, 5.0, 0)
	trophy.create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT) \
			.tween_property(trophy, "position:y", 2.1, 0.9)
	_trophies.append(trophy)


# --- Oinks ------------------------------------------------------------------------------------------------

## Eigener Oink: sofort zu sehen, der Server zählt.
func _oink(with_key: bool) -> void:
	if _phase == Phase.STOP or _phase == Phase.DONE or _phase == Phase.WAIT or (_phase == Phase.OINK and _left <= 0.0):
		return
	_total += 1
	_react(local_id())
	_hud.meter.flash()
	rpc_server(&"_rpc_oink", _total, with_key)


## Nur die Zahl der bisher gezählten Oinks, nie Ton. Was zu schnell kommt, hält Grenze zurück.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_oink(total: int, with_key: bool) -> void:
	_limit.report(get_sender_id(), total, with_key)


## Eingepegelt oder für die Taste entschieden.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	if _figures.has(get_sender_id()):
		_ready_ids[get_sender_id()] = true


@rpc("authority", "call_remote", "reliable")
func _rpc_probe(fresh: Dictionary) -> void:
	_show_oinks(fresh)


@rpc("authority", "call_remote", "reliable")
func _rpc_counts(counts: Dictionary) -> void:
	_apply_counts(counts)


func _apply_counts(counts: Dictionary) -> void:
	var fresh := {}
	for id: int in counts:
		var more := int(counts[id]) - int(_counts.get(id, 0))
		if more > 0:
			fresh[id] = more
	_counts = counts.duplicate()
	_refresh_counts()
	_show_oinks(fresh)


func _show_oinks(fresh: Dictionary) -> void:
	for id: int in fresh:
		if id != local_id() or not is_participant(): # den eigenen hat man schon gesehen
			_react(id)


func _react(id: int) -> void:
	if not _figures.has(id) or _phase == Phase.DONE:
		return
	_hop[id] = 0.0
	_stall.bump(_places[id])
	if NetworkManager.is_dedicated_server():
		return
	_kick = minf(1.0, _kick + 0.12)
	var figure: Character = _figures[id]
	if int(_counts.get(id, 0)) % 4 == 0: # nicht jedes Mal, der Vorrat reicht für zwölf zugleich
		_fx.dust(_spots[_places[id]] + Vector3(0, 0.05, 0.3), 0.5, Color(0.75, 0.6, 0.4))
	if not _mic.is_open() and (_last_sound > 0.06 or id == local_id()):
		_last_sound = 0.0
		var pitch := 0.82 + 0.04 * int(_places[id]) # jeder hat seine eigene Stimme
		Sfx.play_at("oink", figure.global_position, -7.0 if id == local_id() else -11.0, 16.0, 0.05, pitch)


## Töne des Spiels nur, solange niemand mithört.
func _sound(sound: String, volume_db: float) -> void:
	if not _mic.is_open():
		Sfx.play(sound, volume_db, 0.0, self)


func _animate(delta: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_time += delta
	for trophy in _trophies:
		trophy.rotation.y += delta * 1.6
	_kick = maxf(0.0, _kick - delta * 3.0)
	if _camera_time >= 0.0:
		_camera_time += delta
		_camera.transform = _camera.transform.interpolate_with(_camera_to.translated(Vector3(sin(_camera_time * 0.6) * 0.25, 0, 0)),
				1.0 - exp(-4.0 * delta))
		return
	_camera.position = _camera_home + Vector3(sin(_time * 0.4) * 0.12, _kick * 0.05, -_kick * 0.12)
	if _phase == Phase.DONE:
		return
	for id: int in _figures:
		_hop[id] += delta
		var figure: Character = _figures[id]
		var spot := _spots[_places[id]]
		var t := clampf(_hop[id] / HOP_TIME, 0.0, 1.0)
		figure.position.y = spot.y + 4.0 * t * (1.0 - t) * 0.24
		var stretch := 0.16 * sin(t * TAU) # erst lang, beim Landen platt
		figure.scale = Vector3(1.0 - stretch * 0.6, 1.0 + stretch, 1.0 - stretch * 0.6)
		figure.anim = "cheer" if _hop[id] < 0.4 else "idle"
		var bubble: Label3D = _bubbles[id]
		bubble.visible = _hop[id] < BUBBLE_TIME
		if bubble.visible:
			var age: float = _hop[id] / BUBBLE_TIME
			bubble.position = spot + Vector3(0, 0.8 + 0.45 * age, 0.5) # vor dem Bauch: So verdeckt er kein Schild der hinteren Reihe
			bubble.scale = Vector3.ONE * (0.75 + 0.35 * minf(age * 5.0, 1.0))
			bubble.modulate.a = minf(1.0, (1.0 - age) * 2.5)
			bubble.outline_modulate.a = bubble.modulate.a


# --- Eigene Stimme: Mikrofon oder Taste ------------------------------------------------------------------------

func _begin_voice() -> void:
	if not is_participant():
		return
	if _bot or not Mikro.possible():
		_no_mic = not _bot
		_use_key()
	elif GameHelp.is_new(CONSENT):
		_voice = Voice.ASK
		_voice_time = 0.0
	else:
		_use_mic()


func _use_mic() -> void:
	_no_mic = false
	if not _mic.open():
		_no_mic = true
		_use_key()
		return
	_ears = Zaehler.new(_mic.rate())
	_ears.begin_quiet()
	_voice = Voice.QUIET
	_voice_time = 0.0
	_loud = -90.0


func _use_key() -> void:
	_mic.close()
	_voice = Voice.KEY
	_breath = 0.0
	_choked = false
	_tell_ready()


func _on_mic_lost() -> void:
	_no_mic = true
	if _phase != Phase.DONE and _phase != Phase.STOP:
		_use_key()


func _tell_ready() -> void:
	if not _told_ready:
		_told_ready = true
		rpc_server(&"_rpc_ready")


## Das Einpegeln ist vorbei: Wer noch nicht geantwortet hat, oinkt mit der Taste; halb Eingepegeltes gilt, wie es ist.
func _settle_voice() -> void:
	match _voice:
		Voice.ASK:
			_use_key()
		Voice.QUIET:
			_ears.end_quiet()
			_voice = Voice.MIC
		Voice.PROBE:
			_ears.end_probe()
			_voice = Voice.MIC


func _tick_voice(delta: float) -> void:
	_voice_time += delta
	if _voice == Voice.KEY:
		_breath = minf(BREATH, _breath + delta)
		if _breath >= BREATH:
			_choked = false
	if not _mic.is_open():
		return
	var found := _ears.feed(_mic.read())
	_loud = maxf(_ears.level, _loud - 70.0 * delta)
	for i in found:
		_oink(false)
	if _voice == Voice.QUIET and (_ears.quiet_time() >= QUIET_TIME or _voice_time >= QUIET_TIME * 2.0): # es kommt evtl. erst spät etwas an
		_ears.end_quiet()
		_ears.begin_probe()
		_voice = Voice.PROBE
		_voice_time = 0.0
	elif _voice == Voice.PROBE:
		if _ears.probes >= PROBES:
			_ears.end_probe()
			_voice = Voice.MIC
			_tell_ready()
		elif _voice_time > PROBE_TIME:
			_tell_ready()


func _unhandled_input(event: InputEvent) -> void:
	if not is_participant() or _bot or event.is_echo() or GameManager.local_menu_open:
		return
	if event.is_action_pressed(&"jump"):
		if _voice == Voice.ASK:
			if _voice_time >= ASK_LOCK:
				GameHelp.mark_seen(CONSENT)
				_use_mic()
		elif _voice == Voice.KEY:
			_press()
	elif event.is_action_pressed(&"interact"):
		match _voice:
			Voice.ASK, Voice.QUIET, Voice.PROBE, Voice.MIC:
				_use_key()
			Voice.KEY:
				if _can_take_mic():
					GameHelp.mark_seen(CONSENT)
					_use_mic()


func _can_take_mic() -> bool:
	return _phase == Phase.TUNE and _left > MIC_NEEDS and Mikro.possible()


func _press() -> void:
	if _breath < BREATH:
		_choked = true
		_breath = 0.0
		return
	_breath = 0.0
	_oink(true)


## Bots oinken in Reihen: ein paar schnell hintereinander, dann Luft holen. Zur Probe zweimal.
func _tick_bot(delta: float) -> void:
	if _phase == Phase.READY or (_phase == Phase.TUNE and _total >= PROBES):
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_row -= 1
	_bot_timer = BotLevel.reaction(randf_range(0.34, 0.62))
	if _bot_row <= 0:
		_bot_row = randi_range(4, 9)
		_bot_timer += BotLevel.reaction(randf_range(0.5, 1.1))
	_oink(false)


# --- Anzeigen ---------------------------------------------------------------------------------------------------

func _refresh_counts() -> void:
	if NetworkManager.is_dedicated_server():
		return
	for id: int in _counts:
		if _places.has(id):
			_stall.set_count(_places[id], int(_counts[id]), _phase >= Phase.OINK)
	_refresh_teams()


func _refresh_teams() -> void:
	if _hud.teams == null:
		return
	var rows: Array = []
	for i in teams.size():
		var average := _team_average(teams[i])
		rows.append({ "team": i, "name": TeamColors.team_name(i), "color": TeamColors.team_color(i), "score": average,
				"value": Loc.decimal("%.1f" % average) if average >= 0.0 else tr("weg") })
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["team"] < b["team"] if a["score"] == b["score"] else a["score"] > b["score"])
	_hud.teams.set_rows([], rows)


func _refresh_texts() -> void:
	if NetworkManager.is_dedicated_server() or _hud == null:
		return
	_refresh_board()
	if _hud.teams: # rückt nach, sobald die Tafel weg ist
		_hud.teams.visible = _phase == Phase.OINK and not _hud.board.visible
	if not is_participant():
		return
	var meter := _hud.meter
	meter.on = _mic.is_open()
	if _voice == Voice.NONE or _voice == Voice.ASK:
		meter.status = tr("MIKROFON AUS")
		meter.hint = tr("Der Ton bleibt immer auf deinem Rechner.")
		meter.breath = 0.0
	elif meter.on:
		meter.status = tr("MIKROFON AN: Nur dein Rechner hört zu")
		meter.hint = tr("{interact}: Mikrofon aus, weiter mit Taste") if _voice == Voice.QUIET \
				else tr("Kurz und laut oinken, dazwischen Pause · {interact}: Mikrofon aus, weiter mit Taste")
		meter.level = _loud
		meter.threshold = _ears.threshold if _voice != Voice.QUIET else INF
	else:
		meter.status = tr("MIKROFON AUS: Du oinkst mit {jump}")
		meter.hint = tr("Verschluckt! Erst Luft holen, dann drücken.") if _choked \
				else tr("Balken voll? Dann {jump}! Zu früh gedrückt heißt neu Luft holen.")
		meter.breath = _breath / BREATH
		meter.choked = _choked


func _refresh_board() -> void:
	var board := _hud.board
	match _phase:
		Phase.READY:
			board.show_text(str(maxi(1, ceili(_left))), tr("Das Team mit den meisten Oinks je Kopf gewinnt!") if is_team_mode() \
					else tr("Wer am öftesten oinkt, gewinnt!"))
		Phase.OINK:
			board.show_text(tr("OINKT!") if _age < 1.0 else "")
		Phase.STOP:
			board.show_text(tr("AUS!"))
		Phase.TUNE:
			_show_tuning(board)
		_:
			board.show_text("")


func _show_tuning(board: OinkHud.Banner) -> void:
	if not is_participant():
		board.show_text(tr("Gleich wird geoinkt!"), tr("Alle machen gerade ihre Oink-Probe."))
		return
	match _voice:
		Voice.ASK:
			board.show_text(tr("Darf dein Mikrofon mitoinken?"),
					tr("Gezählt wird auf deinem Rechner. Kein Ton wird verschickt oder gespeichert."),
					[tr("{jump}: Mikrofon an"), tr("{interact}: lieber mit Taste")])
		Voice.QUIET:
			board.show_text(tr("Pssst! Kurz still sein …"), tr("Dein Rechner misst, wie laut es bei dir ist."))
		Voice.PROBE:
			var missing := maxi(1, PROBES - _ears.probes)
			board.show_text(tr("Und jetzt: oink mal!"),
					Loc.n("Noch %d Probe-Oink, kurz und laut", "Noch %d Probe-Oinks, kurz und laut", missing) % missing)
		Voice.MIC:
			board.show_text(tr("Klingt nach Schwein!"), tr("Gleich geht's los. Noch zählt nichts."))
		Voice.KEY:
			var small := tr("Gleich geht's los. Noch zählt nichts.")
			if _no_mic:
				small = tr("Es kommt kein Ton vom Mikrofon, die Taste geht genauso.")
			elif _can_take_mic():
				small = tr("{interact}: doch lieber mit Mikrofon")
			board.show_text(tr("Oink mit {jump}!"), small)
