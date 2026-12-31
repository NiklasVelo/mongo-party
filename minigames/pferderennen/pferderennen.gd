extends Minigame
## Pferderennen: Glücksspiel für alle gegen alle. Jeder tippt heimlich auf eines von fünf Pferdemädchen
## (mehrere dürfen dasselbe wählen), dann schaut man gemeinsam einem Rennen von rund 15 Sekunden zu.
## Ein zufälliges Pferd gewinnt; gewertet wird nach dem Platz des eigenen Pferds im Ziel (wer auf
## dasselbe Pferd setzt, teilt sich den Platz). Wer nichts wählt, hat kein Pferd und ist Letzter. Danach wird aufgelöst, wer auf welches gesetzt hat.
##
## Der Server entscheidet alles: Er sammelt die Tipps (und verrät sie niemandem, bis das Rennen
## vorbei ist), würfelt Sieger und Saat des Rennens und schickt nur diese beiden Zahlen. Jeder Rechner
## baut daraus mit race_course.gd dasselbe Rennen. Wer zu spät tippt, geht leer aus.
##
## Phasen: PICK (Tippen) -> LOCKED (kurze Pause) -> RACE -> REVEAL (Auflösung) -> finish().

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const RaceCourse := preload("res://minigames/pferderennen/race_course.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const RaceGirl := preload("res://minigames/pferderennen/race_girl.gd")
const RaceScenery := preload("res://minigames/pferderennen/race_scenery.gd")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum State { WAIT, PICK, LOCKED, RACE, REVEAL, DONE }

## Zeit zum Tippen; sind alle fertig, geht es sofort weiter.
const PICK_TIME := 15.0
## Pause zwischen Wahlschluss und Start.
const LOCK_TIME := 2.0
## So lange bleibt das Ziel nach dem letzten Pferd stehen, bevor aufgelöst wird.
const FINISH_PAUSE := 2.0
const REVEAL_TIME := 7.0
const START_X := 0.0
const TRACK_LENGTH := 70.0
const LANE_WIDTH := 2.2
## So weit im Rennen fährt die Kamera höchstens mit (damit die Tribüne am Ziel im Bild bleibt).
const CAMERA_MAX_X := 73.0
const GIRL_SCALE := 1.35
## So weit laufen sie hinter der Ziellinie aus (m).
const COAST := 4.5
## Dauer des Auslaufens (s) und Versatz je Bahn (m), damit im Ziel keine die andere verdeckt.
const COAST_TIME := 1.8
const COAST_FAN := 1.25

@onready var _horses_root: Node3D = $Horses
@onready var _track_root: Node3D = $Track
@onready var _stand_root: Node3D = $Stand
@onready var _camera: Camera3D = $Camera
@onready var _hud: Control = %Hud

var _state := State.WAIT
var _time_left := PICK_TIME
var _race_time := 0.0
var _course: RefCounted
var _my_pick := -1
## Auf allen Rechnern nach der Auflösung: id -> Pferd (-1 = keins).
var _revealed: Dictionary = {}
## Wer schon getippt hat (nicht, auf wen): id -> true
var _has_picked: Dictionary = {}
var _characters: Dictionary = {} # id -> Character
var _horses: Array[Node3D] = []
var _dust: Array[CPUParticles3D] = [] # nur mit Bildschirm
var _pace: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _scenery: RaceScenery
var _finish_sounded := false
var _bot_delay := 0.0

# Nur Server
var _picks: Dictionary = {} # id -> Pferd, nur hier
var _winner := -1
var _timer := 0.0

# Bedienoberfläche
var _title_label: Label
var _picker: HBoxContainer
var _buttons: Array[Button] = []
var _status_label: Label
var _standings_label: Label
var _banner_label: Label
var _reveal_panel: PanelContainer
var _reveal_box: VBoxContainer


func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_build_track()
	_scenery = RaceScenery.new()
	add_child(_scenery)
	_scenery.build(TRACK_LENGTH, LANE_WIDTH * RaceCourse.COUNT / 2.0)
	_build_horses()
	_build_stand(p_players)
	_build_hud()
	_place_camera(0.0, true)


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_state = State.PICK
	_time_left = PICK_TIME
	_bot_delay = BotLevel.reaction(randf_range(1.0, 6.0))
	for character: Character in _characters.values():
		character.anim = "idle"
	_refresh_ui()


func on_player_left(id: int) -> void:
	_picks.erase(id)
	_has_picked.erase(id)
	if is_server():
		rpc_clients(&"_rpc_picked_list", _has_picked.keys())


func force_finish() -> void:
	# Zeitlimit des Frameworks: mit dem Stand aufhören, den es gibt
	finish(_ranking())


# --- Server --------------------------------------------------------------------------

## Rangliste nach dem Zieleinlauf: Wer auf das erste Pferd getippt hat, steht vorn, dann wer auf das
## zweite getippt hat und so weiter. Wer auf dasselbe Pferd gesetzt hat, teilt sich den Platz; Pferde,
## auf die keiner gesetzt hat, zählen nicht (die Plätze rücken auf, wie bei jedem Minispiel). Wer
## nicht tippt, hat kein Pferd und ist Letzter. Vor dem Rennen (Zeitlimit) teilen sich alle Platz 1.
func _ranking() -> Array:
	if _course == null:
		return [players.duplicate()]
	var ranking: Array = []
	for horse: int in _course.finish_order():
		var group: Array = players.filter(func(id: int) -> bool: return _picks.get(id, -1) == horse)
		if not group.is_empty():
			ranking.append(group)
	var no_horse: Array = players.filter(func(id: int) -> bool: return not _picks.has(id))
	if not no_horse.is_empty():
		ranking.append(no_horse)
	return ranking


func _server_process(delta: float) -> void:
	match _state:
		State.PICK:
			_time_left -= delta
			if _time_left <= 0.0 or _everyone_picked():
				_close_picks()
		State.LOCKED:
			_timer -= delta
			if _timer <= 0.0:
				_winner = randi_range(0, RaceCourse.COUNT - 1)
				var race_seed := randi()
				_begin_race(race_seed, _winner)
				rpc_clients(&"_rpc_race", race_seed, _winner)
		State.RACE:
			if _race_time >= _course.duration() + FINISH_PAUSE:
				_begin_reveal(_picks.duplicate())
				rpc_clients(&"_rpc_reveal", _picks.duplicate())
				_timer = REVEAL_TIME
		State.REVEAL:
			_timer -= delta
			if _timer <= 0.0:
				_state = State.DONE
				finish(_ranking())


func _everyone_picked() -> bool:
	for id in players:
		if NetworkManager.players.has(id) and not _picks.has(id):
			return false
	return true


func _close_picks() -> void:
	_timer = LOCK_TIME
	_begin_lock(_picks.get(local_id(), -1))
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			_rpc_locked.rpc_id(peer, _picks.get(peer, -1))


## Client -> Server: Tipp auf ein Pferd. Gilt nur im Tipp-Zeitraum und nur einmal.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_pick(horse: int) -> void:
	var id := get_sender_id()
	if _state != State.PICK or not players.has(id) or _picks.has(id) \
			or horse < 0 or horse >= RaceCourse.COUNT:
		return
	_picks[id] = horse
	_has_picked[id] = true
	_on_picked_list(_has_picked.keys())
	rpc_clients(&"_rpc_picked_list", _has_picked.keys())


# --- Auf allen Rechnern --------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_picked_list(ids: Array) -> void:
	_on_picked_list(ids)


func _on_picked_list(ids: Array) -> void:
	_has_picked.clear()
	for id in ids:
		_has_picked[id] = true
	_refresh_ui()


## Wahlschluss. my_pick: was der Server für mich eingetragen hat (-1 = keins).
@rpc("authority", "call_remote", "reliable")
func _rpc_locked(my_pick: int) -> void:
	_begin_lock(my_pick)


func _begin_lock(my_pick: int) -> void:
	_state = State.LOCKED
	_my_pick = my_pick
	_time_left = 0.0
	Sfx.play("gong", -10.0, 0.0, self)
	_refresh_ui()


@rpc("authority", "call_remote", "reliable")
func _rpc_race(race_seed: int, winner: int) -> void:
	_begin_race(race_seed, winner)


func _begin_race(race_seed: int, winner: int) -> void:
	_winner = winner
	_course = RaceCourse.create(race_seed, winner)
	_race_time = 0.0
	_state = State.RACE
	_finish_sounded = false
	Sfx.play("gong", -6.0, 0.0, self)
	for character: Character in _characters.values():
		character.anim = "cheer"
	_refresh_ui()


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(picks: Dictionary) -> void:
	_begin_reveal(picks)


func _begin_reveal(picks: Dictionary) -> void:
	_state = State.REVEAL
	_revealed = picks
	var won := false
	for id: int in _characters:
		var pick: int = picks.get(id, -1)
		var character: Character = _characters[id]
		var horse_text := tr(RaceCourse.HORSES[pick]) if pick >= 0 else tr("kein Tipp")
		character.set_display_name("%s\n%s" % [get_player_name(id), horse_text])
		character.anim = "cheer" if pick == _winner else "sit"
		won = won or (id == local_id() and pick == _winner)
	var tips := PackedStringArray()
	for id in players:
		tips.append("%s=%s" % [get_player_name(id), picks.get(id, -1)])
	NetworkManager.log_info("Pferderennen: Sieger %s (%d), Tipps %s" % [RaceCourse.HORSES[_winner], _winner, ", ".join(tips)])
	if is_participant():
		Sfx.play("sieg" if won else "falsch", -6.0, 0.0, self)
	_refresh_ui()


# --- Eingabe -------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or GameManager.local_menu_open:
		return
	var horse: int = key.physical_keycode - KEY_1
	var pad_horse: int = key.physical_keycode - KEY_KP_1
	if horse >= 0 and horse < RaceCourse.COUNT:
		_pick(horse)
	elif pad_horse >= 0 and pad_horse < RaceCourse.COUNT:
		_pick(pad_horse)


func _pick(horse: int) -> void:
	if _state != State.PICK or not is_participant() or _my_pick >= 0:
		return
	_my_pick = horse
	Sfx.play("antwort", -8.0, 0.0, self)
	_refresh_ui()
	rpc_server(&"_rpc_pick", horse)


# --- Ablauf pro Bild -----------------------------------------------------------------

func _process(delta: float) -> void:
	if _state == State.PICK:
		var before := _time_left
		if not is_server():
			_time_left = maxf(0.0, _time_left - delta)
		if _my_pick < 0 and is_participant():
			Sfx.countdown(before, maxf(0.0, _time_left), self)
		_run_bot(delta)
	elif _state == State.RACE:
		_race_time += delta
		if not _finish_sounded and _race_time >= RaceCourse.WINNER_TIME:
			_finish_sounded = true
			Sfx.play("ziel", -4.0, 0.0, self)
			Sfx.play("jubel", -8.0, 0.0, self)
			_scenery.celebrate(Vector3(START_X + TRACK_LENGTH + 1.0, 0.5, 0.0))
	if is_server():
		_server_process(delta)
	_move_horses()
	_update_hud()


## Testbots (--bot) tippen nach einer kleinen Weile (Bot-Stärke) auf ein zufälliges Pferd.
## Quoten gibt es nicht: der Sieger steht vorher fest und ist rein zufällig, ein Bot kann nicht klüger tippen.
func _run_bot(delta: float) -> void:
	if CmdLine.has_flag("bot") and is_participant() and _my_pick < 0:
		_bot_delay -= delta
		if _bot_delay <= 0.0:
			_pick(randi_range(0, RaceCourse.COUNT - 1))


func _horse_progress(horse: int) -> float:
	if _state == State.RACE or _state == State.REVEAL:
		return _course.progress(horse, _race_time) if _state == State.RACE \
				else _course.progress(horse, _course.duration() + 1.0)
	return 0.0


func _move_horses() -> void:
	var delta := get_process_delta_time()
	var lead_x := START_X
	var rear_x := INF
	for i in _horses.size():
		var p := _horse_progress(i)
		var x := START_X + p * TRACK_LENGTH
		lead_x = maxf(lead_x, x)
		rear_x = minf(rear_x, x)
		var girl := _horses[i]
		var after := 0.0
		var running := _state == State.RACE and p < 1.0
		if _state == State.RACE and p >= 1.0:
			# Hinter dem Ziel auslaufen statt auf der Linie einzufrieren
			after = minf((_race_time - float(_course.finish_times[i])) / COAST_TIME, 1.0)
		elif _state == State.REVEAL or _state == State.DONE:
			after = 1.0
		var coast := after * (2.0 - after) * (COAST + (i - 2) * COAST_FAN)
		girl.position.x = x + coast
		if _dust.is_empty():
			continue
		var pace := 1.0 if running else (1.0 - after if after > 0.0 else 0.0)
		_pace[i] = lerpf(_pace[i], pace, 1.0 - exp(-8.0 * delta))
		girl.pose((x + coast) * 1.55 + i * 1.3, _pace[i], delta, after >= 1.0 and i == _winner)
		_dust[i].emitting = running
		if after >= 1.0: # im Ziel zur Kamera drehen
			girl.rotation.y = lerp_angle(girl.rotation.y, PI, 1.0 - exp(-5.0 * delta))
	var wild := 1.0 if _finish_sounded else (0.35 if _state == State.RACE else 0.0)
	_scenery.excitement = lerpf(_scenery.excitement, wild, 1.0 - exp(-3.0 * delta))
	_place_camera((lead_x + rear_x) / 2.0 if rear_x != INF else lead_x, false)


## pack_x: Mitte des Felds (zwischen Spitze und Schlusslicht), damit alle Pferde im Bild bleiben.
func _place_camera(pack_x: float, instant: bool) -> void:
	var focus := 5.0
	if _state == State.RACE or _state == State.REVEAL:
		focus = clampf(pack_x + 3.0, 5.0, CAMERA_MAX_X)
	var goal := Vector3(focus, 4.4, 12.5)
	var delta := get_process_delta_time()
	_camera.position = goal if instant else _camera.position.lerp(goal, 1.0 - exp(-3.0 * delta))
	_camera.look_at(Vector3(_camera.position.x, 1.3, 0.0))


# --- Aufbau der Welt -----------------------------------------------------------------

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, kind: SurfaceMaterial.Kind) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = SurfaceMaterial.make(color, kind)
	mesh.position = pos
	parent.add_child(mesh)
	return mesh


func _build_track() -> void:
	var length := TRACK_LENGTH + 60.0
	var middle := START_X + TRACK_LENGTH / 2.0
	_add_box(_track_root, Vector3(length, 0.2, 60.0), Vector3(middle, -0.15, 0.0), Color(0.3, 0.55, 0.28), SurfaceMaterial.Kind.GRASS)
	# Sandbahn und weiße Trennlinien
	_add_box(_track_root, Vector3(TRACK_LENGTH + 14.0, 0.06, LANE_WIDTH * RaceCourse.COUNT + 1.0),
			Vector3(middle, -0.03, 0.0), Color(0.78, 0.65, 0.42), SurfaceMaterial.Kind.DIRT)
	for i in RaceCourse.COUNT + 1:
		var z := (i - RaceCourse.COUNT / 2.0) * LANE_WIDTH
		_add_box(_track_root, Vector3(TRACK_LENGTH + 14.0, 0.02, 0.08), Vector3(middle, 0.02, z),
				Color(0.95, 0.95, 0.92), SurfaceMaterial.Kind.PLASTER)
	# Startbox-Balken und Ziellinie (Schachbrett aus zwei Reihen)
	_add_box(_track_root, Vector3(0.3, 0.05, LANE_WIDTH * RaceCourse.COUNT), Vector3(START_X - 1.2, 0.03, 0.0),
			Color(0.95, 0.95, 0.92), SurfaceMaterial.Kind.PLASTER)
	var finish_x := START_X + TRACK_LENGTH
	for row in 2:
		for cell in RaceCourse.COUNT * 4:
			var dark := (cell + row) % 2 == 0
			_add_box(_track_root, Vector3(0.45, 0.05, LANE_WIDTH * RaceCourse.COUNT / (RaceCourse.COUNT * 4)),
					Vector3(finish_x + row * 0.45, 0.04, -LANE_WIDTH * RaceCourse.COUNT / 2.0 + (cell + 0.5) * LANE_WIDTH / 4.0),
					Color(0.1, 0.1, 0.12) if dark else Color(0.95, 0.95, 0.92), SurfaceMaterial.Kind.PLASTER)
	# Pfosten mit Zielbogen
	for side in [-1.0, 1.0]:
		_add_box(_track_root, Vector3(0.4, 5.0, 0.4), Vector3(finish_x + 0.4, 2.5, side * (LANE_WIDTH * RaceCourse.COUNT / 2.0 + 0.8)),
				Color(0.85, 0.2, 0.2), SurfaceMaterial.Kind.WOOD)
	_add_box(_track_root, Vector3(0.4, 0.8, LANE_WIDTH * RaceCourse.COUNT + 2.0), Vector3(finish_x + 0.4, 5.0, 0.0),
			Color(0.85, 0.2, 0.2), SurfaceMaterial.Kind.WOOD)
	# Zaun an der Kamera-Seite und hinten
	for z in [LANE_WIDTH * RaceCourse.COUNT / 2.0 + 1.3, -(LANE_WIDTH * RaceCourse.COUNT / 2.0 + 1.3)]:
		_add_box(_track_root, Vector3(TRACK_LENGTH + 14.0, 0.15, 0.15), Vector3(middle, 1.0, z),
				Color(0.55, 0.38, 0.22), SurfaceMaterial.Kind.WOOD)
		var post_x := START_X - 6.0
		while post_x < finish_x + 8.0:
			_add_box(_track_root, Vector3(0.15, 1.2, 0.15), Vector3(post_x, 0.55, z), Color(0.5, 0.35, 0.2), SurfaceMaterial.Kind.WOOD)
			post_x += 3.0


func _build_horses() -> void:
	for i in RaceCourse.COUNT:
		var girl := RaceGirl.new()
		girl.scale = Vector3.ONE * GIRL_SCALE
		girl.position = Vector3(START_X, 0.0, (i - (RaceCourse.COUNT - 1) / 2.0) * LANE_WIDTH)
		girl.rotation.y = -PI / 2.0 # Blick in Laufrichtung (+X)
		_horses_root.add_child(girl)
		if not NetworkManager.is_dedicated_server():
			girl.build(i)
			_dust.append(_make_dust(girl))
			var tag := Label3D.new()
			tag.text = "%d  %s" % [i + 1, tr(RaceCourse.HORSES[i])]
			tag.font = PartyTheme.TitleFont
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = 72
			tag.pixel_size = 0.0038
			tag.outline_size = 20
			tag.outline_modulate = PartyTheme.INK
			tag.modulate = _lane_color(i).lightened(0.3)
			tag.position = Vector3(0, 2.3 + (RaceCourse.COUNT - 1 - i) * 0.24, 0)
			tag.no_depth_test = true
			girl.add_child(tag)
		_horses.append(girl)


## Staubwolke hinter den Füßen, nur beim Laufen an.
func _make_dust(girl: Node3D) -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.emitting = false
	dust.amount = 18
	dust.lifetime = 0.7
	dust.local_coords = false
	dust.position = Vector3(0, 0.08, 0.3)
	dust.direction = Vector3(0, 0.6, 1)
	dust.spread = 28.0
	dust.initial_velocity_min = 0.6
	dust.initial_velocity_max = 1.8
	dust.gravity = Vector3(0, 0.4, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 0.0))
	dust.scale_amount_curve = curve
	var puff := SphereMesh.new()
	puff.radius = 0.12
	puff.height = 0.24
	puff.radial_segments = 6
	puff.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.74, 0.54)
	material.roughness = 1.0
	puff.material = material
	dust.mesh = puff
	girl.add_child(dust)
	return dust


## Eine Farbe je Bahn für Decke, Name und Knopf.
func _lane_color(i: int) -> Color:
	return [Color(0.9, 0.25, 0.25), Color(0.25, 0.7, 0.95), Color(0.95, 0.85, 0.25),
			Color(0.8, 0.4, 0.9), Color(0.35, 0.85, 0.5)][i]


## Tribüne am Ziel: Alle Teilnehmer sitzen dort, mit Blick zur Bahn.
func _build_stand(p_players: Array[int]) -> void:
	var finish_x := START_X + TRACK_LENGTH
	var back_z := -(LANE_WIDTH * RaceCourse.COUNT / 2.0) - 4.5
	_add_box(_stand_root, Vector3(19.0, 0.6, 2.4), Vector3(finish_x - 8.0, 0.3, back_z), Color(0.5, 0.5, 0.55), SurfaceMaterial.Kind.STONE)
	_add_box(_stand_root, Vector3(19.0, 1.4, 2.4), Vector3(finish_x - 8.0, 0.7, back_z - 2.4), Color(0.5, 0.5, 0.55), SurfaceMaterial.Kind.STONE)
	_add_box(_stand_root, Vector3(19.0, 0.1, 6.0), Vector3(finish_x - 8.0, 4.6, back_z - 1.4), Color(0.8, 0.25, 0.25), SurfaceMaterial.Kind.WOOD)
	for i in p_players.size():
		var id := p_players[i]
		var character: Character = CharacterScene.instantiate()
		_stand_root.add_child(character)
		character.setup_for_player(id)
		var row := i % 2
		var column := i / 2
		character.position = Vector3(finish_x - 16.0 + column * 2.4 + row * 1.2, 0.6 + row * 0.8, back_z - row * 2.4)
		character.rotation.y = PI # Figur blickt nach -Z, Bahn und Kamera liegen bei +Z
		character.anim = "idle"
		_characters[id] = character


# --- Bedienoberfläche ----------------------------------------------------------------

func _build_hud() -> void:
	_title_label = _make_label(34)
	PartyTheme.make_title(_title_label, 34, Color.WHITE)
	_title_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title_label.offset_top = 40
	_status_label = _make_label(22)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_status_label.offset_left = 24
	_status_label.offset_top = HudKit.BELOW_ROUND
	_standings_label = _make_label(24)
	_standings_label.add_theme_stylebox_override("normal", PartyTheme.box(PartyTheme.NIGHT, Color(PartyTheme.VIOLET, 0.4), 2, 14, 16, 10))
	_standings_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_standings_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_standings_label.offset_right = -24
	_standings_label.offset_top = 90
	_standings_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_banner_label = _make_label(64)
	PartyTheme.make_title(_banner_label, 64)
	_banner_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner_label.offset_top = -215
	_banner_label.offset_bottom = -215
	_picker = HBoxContainer.new()
	_picker.add_theme_constant_override("separation", 12)
	_picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_picker)
	_picker.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_picker.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_picker.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_picker.offset_top = -40
	_picker.offset_bottom = -40
	for i in RaceCourse.COUNT:
		var button := Button.new()
		button.text = "%d\n%s" % [i + 1, tr(RaceCourse.HORSES[i])]
		MenuPad.reach(button)
		button.custom_minimum_size = Vector2(190, 84)
		button.add_theme_font_override("font", PartyTheme.TitleFont)
		button.add_theme_font_size_override("font_size", 20)
		button.add_theme_color_override("font_color", Color.WHITE)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_pressed_color", Color.WHITE)
		button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.55))
		button.add_theme_color_override("font_outline_color", Color.BLACK)
		button.add_theme_constant_override("outline_size", 6)
		for style_name in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(14)
			style.set_border_width_all(4)
			var base := _lane_color(i).darkened(0.35)
			style.bg_color = base.lightened(0.15) if style_name == "hover" else base
			style.border_color = _lane_color(i)
			button.add_theme_stylebox_override(style_name, style)
		button.pressed.connect(_pick.bind(i))
		_picker.add_child(button)
		_buttons.append(button)
	_reveal_panel = PanelContainer.new()
	_reveal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_reveal_panel)
	_reveal_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_reveal_panel.offset_left = 24
	_reveal_box = VBoxContainer.new()
	_reveal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_panel.add_child(_reveal_box)
	_reveal_panel.visible = false


func _make_label(size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	_hud.add_child(label)
	return label


## Alles, was sich nur bei einem Phasen- oder Tippwechsel ändert.
func _refresh_ui() -> void:
	if _hud == null or _picker == null:
		return
	var can_pick := _state == State.PICK and is_participant()
	_picker.visible = (_state == State.PICK or _state == State.LOCKED) and is_participant()
	PadPlay.offer(_picker, can_pick and _my_pick < 0)
	for i in _buttons.size():
		_buttons[i].disabled = not can_pick or _my_pick >= 0
		_buttons[i].modulate = Color.WHITE if _my_pick < 0 or _my_pick == i else Color(1, 1, 1, 0.45)
	_standings_label.visible = _state == State.RACE
	_reveal_panel.visible = _state == State.REVEAL
	if _state == State.REVEAL:
		_fill_reveal()
	_update_hud()


func _fill_reveal() -> void:
	for child in _reveal_box.get_children():
		child.queue_free()
	var head := Label.new()
	head.text = tr("Gewonnen hat %s!") % tr(RaceCourse.HORSES[_winner])
	var size := 24 if players.size() <= 8 else 19
	head.add_theme_font_size_override("font_size", size + 4)
	_reveal_box.add_child(head)
	for id in players:
		var pick: int = _revealed.get(id, -1)
		var row := Label.new()
		var result := tr("%d. im Ziel") % (_course.finish_order().find(pick) + 1) if pick >= 0 else tr("letzter Platz")
		row.text = "%s  –  %s  –  %s" % [get_player_name(id), tr(RaceCourse.HORSES[pick]) if pick >= 0 else tr("kein Tipp"), result]
		row.add_theme_font_size_override("font_size", size)
		row.add_theme_color_override("font_color", NetworkManager.get_player_color(id).lightened(0.45) if pick == _winner \
				else Color(0.75, 0.75, 0.78))
		_reveal_box.add_child(row)


func _update_hud() -> void:
	if _title_label == null:
		return
	_banner_label.text = ""
	match _state:
		State.WAIT:
			_title_label.text = ""
		State.PICK:
			if not is_participant():
				_title_label.text = tr("Du schaust zu – %d s") % ceili(_time_left)
			elif _my_pick < 0:
				_title_label.text = Keybinds.fill(tr(PadPlay.text("Auf wen setzt du? (Taste 1–5)   %d s")) % ceili(_time_left)) # loc
			else:
				_title_label.text = tr("Du hast auf %s gesetzt – geheim bis zum Ende!   %d s") % [tr(RaceCourse.HORSES[_my_pick]), ceili(_time_left)]
		State.LOCKED:
			_title_label.text = "Es geht los …" if _my_pick >= 0 or not is_participant() \
					else "Zu spät – du hast auf niemanden gesetzt und verlierst."
		State.RACE:
			_title_label.text = "Das Rennen läuft!"
			if _race_time >= RaceCourse.WINNER_TIME:
				_banner_label.text = tr("%s gewinnt!") % tr(RaceCourse.HORSES[_winner])
			_standings_label.text = _standings_text()
		State.REVEAL:
			_title_label.text = "Auflösung"
			_banner_label.text = tr("%s gewinnt!") % tr(RaceCourse.HORSES[_winner])
		State.DONE:
			_title_label.text = ""
	var picked := _has_picked.size()
	_status_label.text = tr("Getippt: %d von %d") % [picked, players.size()] if _state == State.PICK else ""


func _standings_text() -> String:
	var lines := PackedStringArray()
	var place := 1
	for horse: int in _course.standings(_race_time):
		var mine := "  " + tr("(dein Tipp)") if horse == _my_pick else ""
		lines.append("%d. %s%s" % [place, tr(RaceCourse.HORSES[horse]), mine])
		place += 1
	return "\n".join(lines)
