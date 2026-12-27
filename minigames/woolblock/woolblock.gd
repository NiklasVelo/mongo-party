extends Minigame
## Woolblock: Alle stehen auf einer großen Plattform aus bunten Wollblöcken. Oben steht eine
## Farbe, ein Countdown läuft. Ist er abgelaufen, verschwinden alle andersfarbigen Blöcke
## gleichzeitig; wer nicht auf der Farbe steht, fällt und ist raus. Dann kommt die Plattform
## neu verteilt zurück, die nächste Farbe wird angesagt, und der Countdown ist kürzer.
## Ist der Countdown am kürzesten, beginnt die Endphase: Jede Runde bleiben weniger Blöcke der
## Farbe stehen, zuletzt nur einer; wer diese Runde übersteht, gewinnt gemeinsam.
## Der Letzte gewinnt. Fallen in einer Runde alle runter, gewinnen alle, die vor dieser
## Runde noch dabei waren. Im Team-Modus gewinnt das letzte Team, aus dem noch jemand steht. Die Regeln (Verteilung, Countdown, Endphase, Sieg) stehen in woolblock_rules.gd.
##
## Server: sagt die Farbe an, löst das Verschwinden aus, erkennt Stürze und beendet das Spiel.
## Clients: steuern ihre Figur und bauen dieselbe Plattform aus der Saat des Servers.
##
## Probe (minigames/shared/practice.gd), nur wenn jemand Woolblock noch nicht kennt: ein Durchgang mit der Nummer 0,
## in dem niemand ausscheidet. Ein Schild zeigt auf die nächste passende Fläche; wer fällt, wird zurückgeholt.

const Teams := preload("res://core/teams.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Rules := preload("res://minigames/woolblock/woolblock_rules.gd")

const Scenery := preload("res://minigames/woolblock/naehzimmer.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")

## Mutation „Falsche Farbe“: Das Farbwort steht in einer anderen Farbe da, es gilt das Wort.
const WRONG_COLOR := "falsche_farbe"
const CELL := Rules.CELL
const BLOCK_THICKNESS := 0.8
## Block-Mesh etwas kleiner als der Raster, damit man die Wollblöcke einzeln sieht.
const BLOCK_VISIBLE := CELL - 0.06
## Wer tiefer fällt, ist raus (Plattform liegt auf Höhe 0).
const ELIMINATION_Y := -9.0
## Nach dem Verschwinden: so lange wartet der Server auf Stürze, dann wird gezählt.
const HOLD_TIME := 3.2
## Pause vor der ersten Runde und zwischen den Runden.
const START_DELAY := 2.5
const BETWEEN_DELAY := 2.0
## Nach dem Siegtext: so lange bleibt das Ergebnis stehen, bevor das Framework weitermacht.
const END_DELAY := 2.5
## Probe: Pause davor und Countdown. Danach fallen die Blöcke wie sonst (HOLD_TIME).
const PRACTICE_LEAD := 1.5
const PRACTICE_COUNTDOWN := 7.0

enum Phase { WAITING, COUNTDOWN, FALLING, BETWEEN, OVER }

@onready var _blocks_root: Node3D = $Blocks
@onready var _avatars: AvatarSync = $Avatars
@onready var _color_label: Label = %ColorLabel
@onready var _countdown_label: Label = %CountdownLabel
@onready var _status_label: Label = %StatusLabel
@onready var _hint_label: Label = %HintLabel
@onready var _center_label: Label = %CenterLabel
@onready var _feed: VBoxContainer = %Feed
@onready var _color_panel: PanelContainer = %ColorPanel

var _n := Rules.MIN_GRID
var _bodies: Array[StaticBody3D] = []
var _layout := PackedInt32Array()
var _scenery: Scenery
var _tweens: Dictionary = {} # Blockindex -> Tween
var _camera: ThirdPersonCamera
var _running := false
var _phase := Phase.WAITING
var _round := 0
var _target := -1 # angesagte Farbe (Index in Rules.COLORS)
var _shown_color := 0 # Schriftfarbe der Ansage (Index in Rules.COLORS), nur mit der Mutation eine andere
var _countdown := 0.0
var _countdown_total := 1.0
var _timer := 0.0
## Noch dabei (auf allen Rechnern gepflegt).
var _alive: Array[int] = []
var _spectate_index := 0

# Probe
var _practice: Practice
var _help: GameHelp # nur für den Wegweiser in der Probe
var _home: Array = [] # eigener Startplatz: [Position, Blickrichtung]
var _judged := false # hat der eigene Spieler in der Probe schon Haken oder Kreuz?

# Nur Server
var _alive_before: Array[int] = [] # Wer zu Beginn der laufenden Runde noch dabei war
var _out_round: Dictionary = {} # Spieler-ID -> Runde, in der er rausgeflogen ist
var _rng := RandomNumberGenerator.new()
var _last_color := -1
var _ending := false


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_n = Rules.grid_size_for(p_players.size())
	_layout = Rules.make_layout(_n, _start_seed(p_players))
	_build_blocks()
	_apply_layout(false)
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(_n * CELL / 2.0, Rules.COLORS.map(func(entry: Dictionary) -> Color: return entry["color"]))
	_color_label.add_theme_font_override("font", PartyTheme.TitleFont)
	PartyTheme.make_title(_countdown_label, 72, Color.WHITE)
	PartyTheme.make_title(_status_label, 22, Color.WHITE)
	PartyTheme.make_title(_center_label, 52)
	_alive = p_players.duplicate()
	_rng.randomize()

	# Startpositionen: Kreis um die Mitte, Blick zur Mitte
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	var radius := _n * CELL * 0.3
	for i in p_players.size():
		var pos := Vector3.ZERO
		if p_players.size() > 1:
			var angle := TAU * i / p_players.size()
			pos = Vector3(cos(angle), 0, sin(angle)) * radius
		pos.y = 0.05
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z) if pos.length() > 0.1 else 0.0)
	_avatars.spawn(p_players, positions, facings)
	if is_participant():
		_home = [positions[p_players.find(local_id())], facings[p_players.find(local_id())]]
	PadPlay.make(self)
	_practice = Practice.make(self, "woolblock")
	_practice.ended.connect(_on_practice_ended)
	_help = GameHelp.make(self, "woolblock")
	if _avatars.local_avatar and _avatars.local_avatar.bot:
		_avatars.local_avatar.bot_brain = _bot_brain

	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		add_child(_camera)
		var own := _avatars.local_avatar
		if own:
			_camera.target = own
			_camera.yaw = own.facing
		elif not p_players.is_empty():
			_camera.target = _avatars.get_avatar(p_players[0])
		_camera.snap_to_target()
	_update_hud()


func start() -> void:
	_running = true
	_timer = START_DELAY
	if _practice.wanted():
		_timer = PRACTICE_LEAD
		_practice.begin(PRACTICE_LEAD + PRACTICE_COUNTDOWN + HOLD_TIME + 1.0) # die letzte Sekunde ist nur Reserve
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_eliminate([id])
	_alive_before.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)
	# Laufen gerade Stürze, entscheidet erst die Zählung am Ende der Runde (_finish_round): Sonst gewänne
	# niemand, wenn schon alle gestürzt sind, oder nur, wer als Letzter noch fällt.
	if _phase != Phase.OVER and _phase != Phase.FALLING and _only_one_left():
		_end_game(_alive.duplicate())


## Steht nur noch einer (im Team-Modus: ein Team)? Wer allein angefangen hat, spielt weiter.
func _only_one_left() -> bool:
	if is_team_mode():
		return Rules.standing_teams(teams, _alive).size() <= 1
	return players.size() > 1 and _alive.size() <= 1


## Rangliste, wenn winners gewonnen haben.
func _ranking_for(winners: Array) -> Array:
	if is_team_mode():
		return make_team_ranking(Rules.team_scores(teams, _out_round, winners))
	return make_ranking(Rules.scores(players, _out_round, winners))


## Zeitlimit des Frameworks: Wer noch steht, gewinnt gemeinsam.
func force_finish() -> void:
	_practice.stop(false)
	# Ohne die Wartezeit von END_DELAY: Tests und das Framework wollen sofort ein Ergebnis.
	if not _ending:
		_ending = true
		finish(_ranking_for(_alive))


func _physics_process(delta: float) -> void:
	if _running and is_server() and not _ending:
		_server_tick(delta)
	if _phase == Phase.COUNTDOWN:
		_countdown = maxf(0.0, _countdown - delta)
	_wobble_warning()
	if _practice.running:
		_practice_tick()
	_update_camera()
	_update_hud()


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	match _phase:
		Phase.WAITING, Phase.BETWEEN:
			_timer -= delta
			if _timer <= 0.0 and _practice.running:
				_begin_practice()
			elif _timer <= 0.0:
				_begin_round()
		Phase.COUNTDOWN:
			if _countdown <= 0.0:
				_phase = Phase.FALLING
				_timer = HOLD_TIME
				_vanish()
				rpc_clients(&"_rpc_vanish")
		Phase.FALLING when _practice.running:
			_timer -= delta
			if _timer <= 0.0:
				_practice.stop()
		Phase.FALLING:
			_eliminate(_fallen_players(ELIMINATION_Y))
			_timer -= delta
			if _timer <= 0.0:
				_eliminate(_fallen_players(-1.0)) # wer unter der Plattform hängt, ist auch raus
				_finish_round()


## Neue Runde: Farbe und Verteilung festlegen und allen mitteilen.
func _begin_round() -> void:
	var seed_value := _start_seed(players) if _round == 0 else _rng.randi()
	var layout := Rules.make_layout(_n, seed_value)
	var color := Rules.pick_color(layout, _last_color, _alive.size(), _rng)
	_last_color = color
	_alive_before.assign(_alive)
	var round_number := _round + 1
	var seconds := Rules.countdown_for(round_number)
	_on_round(round_number, seed_value, color, seconds)
	rpc_clients(&"_rpc_round", round_number, seed_value, color, seconds)


## Probe: ein Durchgang auf der Startplattform, eine beliebige Farbe. Der Zufall der echten Runden bleibt unberührt.
func _begin_practice() -> void:
	var seed_value := _start_seed(players)
	var color := randi() % Rules.COLORS.size()
	_on_round(0, seed_value, color, PRACTICE_COUNTDOWN)
	rpc_clients(&"_rpc_round", 0, seed_value, color, PRACTICE_COUNTDOWN)


## Die Blöcke sind weg und die Stürze gezählt: weiter oder Spielende.
func _finish_round() -> void:
	var final := Rules.is_final_round(_round)
	var result := Rules.resolve_team_round(teams, _alive_before, _alive, final) if is_team_mode() \
			else Rules.resolve_round(_alive_before, _alive, final)
	NetworkManager.log_info("Woolblock: Runde %d (%s, %d Blöcke): %d von %d Spielern übrig" % [
			_round, Rules.COLORS[_target]["name"], Rules.cells_per_color(_layout)[_target], _alive.size(), _alive_before.size()])
	if result["over"]:
		_end_game(result["winners"])
		return
	if not is_team_mode() and players.size() > 1 and _alive.size() == 1:
		_end_game(_alive.duplicate()) # die anderen sind während der Stürze gegangen
		return
	_phase = Phase.BETWEEN
	_timer = BETWEEN_DELAY
	rpc_clients(&"_rpc_between")


## Spieler, deren Figur tiefer als min_y ist.
func _fallen_players(min_y: float) -> Array[int]:
	var fallen: Array[int] = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar != null and avatar.global_position.y < min_y:
			fallen.append(id)
	return fallen


func _eliminate(ids: Array[int]) -> void:
	if ids.is_empty():
		return
	for id in ids:
		_out_round[id] = _round
		NetworkManager.log_info("Woolblock: %s ist raus (Runde %d)" % [get_player_name(id), _round])
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game(winners: Array[int]) -> void:
	if _ending:
		return
	_ending = true
	_practice.stop(false)
	var present: Array[int] = []
	for id in winners:
		if NetworkManager.players.has(id):
			present.append(id)
	_on_game_over(present)
	rpc_clients(&"_rpc_game_over", present)
	var ranking := _ranking_for(present)
	get_tree().create_timer(END_DELAY).timeout.connect(func() -> void:
		finish(ranking))


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round(round_number: int, seed_value: int, color: int, seconds: float) -> void:
	_on_round(round_number, seed_value, color, seconds)


@rpc("authority", "call_remote", "reliable")
func _rpc_vanish() -> void:
	_phase = Phase.FALLING
	_vanish()


@rpc("authority", "call_remote", "reliable")
func _rpc_between() -> void:
	_phase = Phase.BETWEEN


@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_round(round_number: int, seed_value: int, color: int, seconds: float) -> void:
	_round = round_number
	_target = color
	_shown_color = color
	if has_mutation(WRONG_COLOR):
		# Aus der Saat der Runde, damit alle dasselbe sehen
		_shown_color = (color + 1 + absi(seed_value) % (Rules.COLORS.size() - 1)) % Rules.COLORS.size()
	_countdown = seconds
	_countdown_total = seconds
	_phase = Phase.COUNTDOWN
	_layout = round_layout(round_number, seed_value, color)
	_apply_layout(round_number > 1)
	_center_label.text = ""
	if round_number == Rules.endgame_start_round():
		_add_feed("Endphase: Jede Runde bleiben weniger Blöcke stehen, nahe der Mitte!")
	elif Rules.is_final_round(round_number):
		_add_feed("Letzte Runde: nur noch ein Block!")
	if _practice.running and _avatars.local_avatar:
		var goal := _bodies[_nearest_target(_avatars.local_avatar.global_position)]
		_help.add_marker(goal, "▼", Rules.COLORS[color]["color"], 2.6, true, 3.0)
	Sfx.play("gong", -14.0, 0.0, self)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		_add_feed(tr("%s ist raus!") % get_player_name(id), Teams.team_color(get_team_of(id)) if is_team_mode() else Color.WHITE)
		Sfx.play("runter", -18.0 if id == local_id() else -25.0, 0.05, self)
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.is_local:
			avatar.controls_enabled = false


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_ending = true
	_phase = Phase.OVER
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	if is_team_mode() and not winners.is_empty():
		var text := Loc.render(winner_message(winner_labels(winners)))
		_center_label.text = tr("Alle sind runtergefallen!\n%s") % text if _alive.is_empty() else text
	elif names.is_empty():
		_center_label.text = "Alle sind runtergefallen!"
	elif names.size() == 1:
		_center_label.text = tr("%s gewinnt!") % names[0]
	elif _alive.is_empty():
		_center_label.text = tr("Alle sind runtergefallen!\nEs gewinnen alle aus der letzten Runde:\n%s") % ", ".join(names)
	else:
		_center_label.text = tr("%s gewinnen gemeinsam") % ", ".join(names)


# --- Probe ------------------------------------------------------------------------

## Jeder prüft nur sich selbst: Wer fällt, bekommt ein Kreuz und steht gleich wieder auf einem Block der Farbe.
func _practice_tick() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	if _phase == Phase.FALLING and not _judged:
		if own.global_position.y < -1.5:
			_judged = true
			_practice.verdict(false, "Runtergefallen! Ab gleich bist du damit raus.") # loc
		elif _falling_since() > 1.0:
			_judged = true
			_practice.verdict(true, "Genau so: rechtzeitig auf die Farbe!") # loc
	if own.global_position.y < -7.0:
		own.teleport(_cell_center(_nearest_target(Vector3.ZERO)) + Vector3.UP * 0.6, own.facing)


## Sekunden, seit die Blöcke fallen (aus der Restzeit der Probe, gilt auf allen Rechnern).
func _falling_since() -> float:
	return HOLD_TIME + 1.0 - _practice.left


## Nächster Block der angesagten Farbe, am liebsten mitten in einer Fläche.
func _nearest_target(pos: Vector3) -> int:
	var best := -1
	var best_cost := INF
	for cell in _layout.size():
		if _layout[cell] == _target:
			var cost := _cell_center(cell).distance_to(Vector3(pos.x, 0, pos.z)) + (0.0 if _is_interior(cell) else 4.0)
			if cost < best_cost:
				best_cost = cost
				best = cell
	return maxi(best, 0)


## Probe vorbei: alles wie vor dem Start, die echte Runde 1 beginnt nach der üblichen Pause.
func _on_practice_ended(real: bool) -> void:
	_help.clear()
	if not real:
		return
	_round = 0
	_target = -1
	_countdown = 0.0
	_phase = Phase.WAITING
	_timer = START_DELAY
	_judged = false
	_layout = Rules.make_layout(_n, _start_seed(players))
	_apply_layout(true)
	var own := _avatars.local_avatar
	if own:
		own.teleport(_home[0], _home[1])
	if is_server() and _only_one_left():
		_end_game(_alive.duplicate()) # die anderen sind während der Probe gegangen


# --- Blöcke ------------------------------------------------------------------------

## Verteilung einer Runde, in der Endphase mit weniger Blöcken der angesagten Farbe.
func round_layout(round_number: int, seed_value: int, color: int) -> PackedInt32Array:
	return Rules.thin_out(Rules.make_layout(_n, seed_value), _n, color, Rules.tiles_for(round_number), seed_value)


func _start_seed(p_players: Array[int]) -> int:
	var value := 17
	for id in p_players:
		value = (value * 31 + id) % 2147483647
	return value


## Mittelpunkt der Oberseite eines Blocks.
func _cell_center(cell: int) -> Vector3:
	var half := (_n - 1) / 2.0
	return Vector3((cell % _n - half) * CELL, 0.0, (cell / _n - half) * CELL)


## Block unter einer Position oder -1 (außerhalb der Plattform).
func _cell_at(pos: Vector3) -> int:
	var x := floori(pos.x / CELL + _n / 2.0)
	var z := floori(pos.z / CELL + _n / 2.0)
	if x < 0 or z < 0 or x >= _n or z >= _n:
		return -1
	return z * _n + x


func _build_blocks() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(BLOCK_VISIBLE, BLOCK_THICKNESS, BLOCK_VISIBLE)
	var shape := BoxShape3D.new()
	shape.size = Vector3(CELL, BLOCK_THICKNESS, CELL)
	for cell in _n * _n:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = _cell_center(cell) + Vector3(0, -BLOCK_THICKNESS / 2.0, 0)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		body.add_child(mesh_instance)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		_blocks_root.add_child(body)
		_bodies.append(body)


## Farben der Verteilung auf die Blöcke legen. restore: auch alle verschwundenen Blöcke wieder
## einsetzen (sie fahren kurz von unten hoch, tragen aber sofort).
func _apply_layout(restore: bool) -> void:
	for cell in _bodies.size():
		var body := _bodies[cell]
		(body.get_child(0) as MeshInstance3D).material_override = Scenery.knit(
				Rules.COLORS[_layout[cell]]["color"], BLOCK_VISIBLE / 2.0)
		if restore and not body.visible:
			_restore_block(cell)


func _restore_block(cell: int) -> void:
	_kill_tween(cell)
	var body := _bodies[cell]
	var home := _cell_center(cell) + Vector3(0, -BLOCK_THICKNESS / 2.0, 0)
	# Nur das Aussehen fährt hoch: Der Countdown läuft schon, also muss der Block sofort tragen
	var mesh := body.get_child(0) as Node3D
	mesh.position.y = -4.0
	body.position = home
	body.collision_layer = 1
	body.visible = true
	var tween := create_tween()
	_tweens[cell] = tween
	tween.tween_property(mesh, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: _tweens.erase(cell))


## Alle Blöcke, die nicht die angesagte Farbe haben, fallen gleichzeitig weg.
func _vanish() -> void:
	_help.clear()
	Sfx.play("faellt", -10.0, 0.05, self)
	if _scenery:
		_scenery.puff()
	for cell in _bodies.size():
		if _layout[cell] == _target:
			_bodies[cell].position = _cell_center(cell) + Vector3(0, -BLOCK_THICKNESS / 2.0, 0)
			continue
		var body := _bodies[cell]
		_kill_tween(cell)
		body.collision_layer = 0 # sofort nicht mehr begehbar
		var tween := create_tween()
		_tweens[cell] = tween
		tween.tween_property(body, "position:y", body.position.y - 40.0, 1.8) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(body.hide)


func _kill_tween(cell: int) -> void:
	if _tweens.has(cell):
		var tween: Tween = _tweens[cell]
		if tween.is_valid():
			tween.kill()
		_tweens.erase(cell)


## In der letzten Sekunde zittern die Blöcke, die gleich verschwinden.
func _wobble_warning() -> void:
	if _bodies.is_empty():
		return
	var warn := _phase == Phase.COUNTDOWN and _countdown < 1.0
	var shake := sin(Time.get_ticks_msec() * 0.05) * 0.05
	for cell in _bodies.size():
		if _bodies[cell].visible and _bodies[cell].collision_layer == 1 and not _tweens.has(cell):
			var mesh := _bodies[cell].get_child(0) as Node3D
			mesh.position.y = shake if warn and _layout[cell] != _target else 0.0


# --- Kamera und HUD ----------------------------------------------------------------

func _update_camera() -> void:
	if _camera == null:
		return
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.camera_yaw = _camera.yaw
		_camera.target = own
		return
	# Zuschauer: einem lebenden Spieler folgen, Q/E wechselt
	if _alive.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var watched := _alive[posmod(_spectate_index, _alive.size())]
	var target := _avatars.get_avatar(watched)
	show_spectating(watched)
	if target and _camera.target != target:
		_camera.target = target
		if own == null or own.global_position.y < ELIMINATION_Y - 10.0:
			_camera.snap_to_target()


func _update_hud() -> void:
	var show_color := _target >= 0 and _phase != Phase.OVER
	_color_panel.visible = show_color
	if show_color:
		var entry: Dictionary = Rules.COLORS[_target]
		_color_label.text = entry["name"]
		_color_label.add_theme_color_override("font_color", Rules.COLORS[_shown_color]["color"])
	_countdown_label.text = str(ceili(_countdown)) if _phase == Phase.COUNTDOWN else ""
	_status_label.text = tr("Runde %d   ·   %d von %d übrig") % [maxi(_round, 1), _alive.size(), players.size()]
	if is_team_mode():
		_status_label.text = tr("Runde %d") % maxi(_round, 1) + "\n" + _teams_text()
	if _practice.running:
		_status_label.text = "Probedurchgang"
	if Rules.tiles_for(_round) > 0 and _target >= 0 and _phase != Phase.OVER:
		var tiles := Rules.cells_per_color(_layout)[_target]
		# Eigene Zeile, sonst reicht sie bis an die Farbe
		_status_label.text += "\n%s" % (tr("letzter Block!") if tiles == 1 else tr("nur noch %d Blöcke") % tiles)
	var own := _avatars.local_avatar
	var spectating := own == null or not _alive.has(own.player_id)
	# Unter „Du schaust zu“, und mit Mutation reicht die Rundenanzeige links bis an die Tafel
	_color_panel.position.y = 108.0 if spectating else (14.0 if mutation == "" else HudKit.BELOW_ROUND)
	_countdown_label.position.y = _color_panel.position.y + 146.0
	if _phase == Phase.OVER:
		_hint_label.text = ""
	elif spectating and not _alive.is_empty():
		var watched := get_player_name(_alive[posmod(_spectate_index, _alive.size())])
		var prefix := tr("Du bist raus!") if own else tr("Du schaust zu.")
		if own and is_team_mode() and Rules.standing_teams(teams, _alive).has(get_team_of(own.player_id)):
			prefix = tr("Du bist raus, dein Team ist noch dabei!")
		_hint_label.text = tr("%s Du siehst %s zu  –  %s") % [prefix, watched, Keybinds.fill(tr("{spectate_prev} / {spectate_next}: wechseln"))]
	elif not _running or _phase == Phase.WAITING or _practice.running:
		_hint_label.text = "Stell dich auf die angesagte Farbe, bevor der Countdown abläuft!"
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um die Kamera mit der Maus zu steuern"
	elif has_mutation(WRONG_COLOR) and _phase == Phase.COUNTDOWN:
		_hint_label.text = "Es gilt das WORT, nicht die Schriftfarbe!"
	else:
		_hint_label.text = ""


## Je Team eine Zeile: wie viele noch stehen, das eigene mit Pfeil.
func _teams_text() -> String:
	var own := get_team_of(local_id())
	var lines: Array = range(teams.size()).map(func(i: int) -> String:
		var standing := (teams[i] as Array).filter(func(id: int) -> bool: return _alive.has(id)).size()
		return "%s%s: %d" % ["▸ " if i == own else "", tr(Teams.team_name(i)), standing])
	return "\n".join(lines)


func _add_feed(text: String, color := Color.WHITE) -> void:
	var label := Label.new()
	label.modulate = color
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


# --- Testbots (--bot) --------------------------------------------------------------

## Läuft während des Countdowns zum nächsten Block der angesagten Farbe (bevorzugt einer
## mitten in einer Fläche, in der Endphase einer, auf dem noch niemand steht) und bleibt dort stehen.
func _bot_brain(pos: Vector3) -> Vector2:
	if _phase != Phase.COUNTDOWN or _target < 0:
		return Vector2.ZERO
	var here := _cell_at(pos)
	if here >= 0 and _layout[here] == _target and _is_interior(here):
		return Vector2.ZERO
	var best := -1
	var best_cost := INF
	for cell in _layout.size():
		if _layout[cell] != _target:
			continue
		var center := _cell_center(cell)
		var cost := Vector2(center.x - pos.x, center.z - pos.z).length() + (0.0 if _is_interior(cell) else 4.0)
		if Rules.tiles_for(_round) > 0 and _occupied_by_other(cell, pos):
			cost += 8.0
		if cost < best_cost:
			best_cost = cost
			best = cell
	if best < 0:
		return Vector2.ZERO
	var to_target := Vector2(_cell_center(best).x - pos.x, _cell_center(best).z - pos.z)
	if to_target.length() < 0.5:
		return Vector2.ZERO
	return to_target.normalized()


## Steht schon eine andere lebende Figur auf dem Block? (Bots verteilen sich in der Endphase)
func _occupied_by_other(cell: int, own_pos: Vector3) -> bool:
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar == null or avatar.global_position.distance_to(own_pos) < 0.3:
			continue
		if _cell_at(avatar.global_position) == cell:
			return true
	return false


## Haben alle vier Nachbarn des Blocks dieselbe Farbe? (dann ist man weit weg vom Rand)
func _is_interior(cell: int) -> bool:
	var x := cell % _n
	var z := cell / _n
	if x == 0 or z == 0 or x == _n - 1 or z == _n - 1:
		return false
	var color := _layout[cell]
	return _layout[cell - 1] == color and _layout[cell + 1] == color \
			and _layout[cell - _n] == color and _layout[cell + _n] == color
