extends Minigame
## Plattform-Fallen: Alle stehen auf einem Raster aus Plattformen über einem Abgrund,
## darunter liegen zwei weitere Schichten. Betretene Plattformen wackeln kurz und
## fallen dann weg. Wer durchfällt, landet auf der nächsten Schicht; erst wer unter
## die unterste fällt, ist raus.
## Team-Modus: Das Team, von dem zuletzt noch jemand steht, gewinnt. Ab 45 Sekunden fallen
## zusätzlich zufällige Plattformen, immer schneller. Wer runterfällt, ist raus und
## schaut zu. Der Letzte gewinnt. Nach 90 Sekunden teilen sich alle Überlebenden Platz 1.
## Zwei Durchgänge: Pro Durchgang bekommt jeder einen Punkt für jeden, der vor ihm
## ausgeschieden ist; die Summe entscheidet.
##
## Server: prüft, wer auf welcher Plattform steht, löst Plattformen aus, erkennt
##         Abstürze und beendet das Spiel.
## Clients: steuern ihre eigene Figur und zeigen die Ereignisse des Servers an.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Scenery := preload("res://minigames/plattform_fallen/himmelswerk.gd")
const TileShader := preload("res://minigames/plattform_fallen/platte.gdshader")

## Rastergröße wächst mit der Spielerzahl (siehe _grid_size_for).
const MIN_GRID_SIZE := 5
## Anzahl der Schichten übereinander und ihr Höhenabstand.
const LAYERS := 3
const LAYER_SPACING := 7.0
const TILE_SIZE := 2.0
const TILE_SPACING := 2.2 # Abstand der Mittelpunkte (= Plattform + Spalt)
const TILE_THICKNESS := 0.5
## So lange wackelt eine Plattform, bevor sie fällt.
const SHAKE_TIME := 1.0
const TIME_LIMIT := 90.0
const ROUNDS := 2
## Pause nach einem Durchgang (Sieger jubeln), dann Vorbereitung vor dem nächsten
const ROUND_PAUSE := 3.5
const ROUND_PREP := 2.5
## Ab dann fallen zusätzlich zufällige Plattformen ...
const RANDOM_FALL_START := 45.0
## ... anfangs alle 1,5 s, zum Schluss alle 0,4 s.
const RANDOM_FALL_INTERVAL_START := 1.5
const RANDOM_FALL_INTERVAL_END := 0.4
## Wer tiefer fällt (unter die unterste Schicht), ist raus.
const Teams := preload("res://core/teams.gd")

const ELIMINATION_Y := -LAYER_SPACING * (LAYERS - 1) - 6.0

## Punkte rund um die Füße, die beim Auslösen geprüft werden.
const FOOTPRINT: Array[Vector3] = [
	Vector3.ZERO, Vector3(0.2, 0, 0.2), Vector3(-0.2, 0, 0.2), Vector3(0.2, 0, -0.2), Vector3(-0.2, 0, -0.2),
]

enum TileState { INTACT, SHAKING, FALLEN }

## Schachbrett-Farben pro Schicht (oben blau, Mitte grün, unten lila).
const LAYER_COLORS: Array[Color] = [
	Color(0.45, 0.62, 0.85), Color(0.38, 0.52, 0.75),
	Color(0.45, 0.78, 0.45), Color(0.36, 0.66, 0.38),
	Color(0.68, 0.5, 0.85), Color(0.58, 0.42, 0.75),
]

@onready var _tiles_root: Node3D = $Tiles
@onready var _avatars: AvatarSync = $Avatars
@onready var _status_label: Label = %StatusLabel
@onready var _hint_label: Label = %HintLabel
@onready var _center_label: Label = %CenterLabel
@onready var _feed: VBoxContainer = %Feed

var _grid_size := MIN_GRID_SIZE
var _tiles: Array[StaticBody3D] = []
var _tile_states: Array[int] = []
var _tile_materials: Array[ShaderMaterial] = []
var _scenery: Scenery
var _camera: ThirdPersonCamera
var _running := false
var _game_over := false
var _elapsed := 0.0
## Noch lebende Teilnehmer (auf allen Instanzen gepflegt).
var _alive: Array[int] = []
var _spectate_index := 0

# Nur Server
var _shake_timers: Dictionary = {} # Plattform-Index -> Restzeit
var _random_timer := 0.0
var _elimination_time: Dictionary = {} # Peer-ID -> Zeitpunkt des Ausscheidens
var _totals: Dictionary = {} # Peer-ID -> Punkte aus allen Durchgängen
var _pause_timer := -1.0
## Peer-ID -> [letzte Position, war im Sinkflug] zum Erkennen von Landungen (Dauerspringer)
var _landing: Dictionary = {}

var _round := 1
var _between := false # zwischen zwei Durchgängen
var _spawn: Dictionary = {} # Peer-ID -> [Position, Blickrichtung]
var _tile_tweens: Dictionary = {} # Plattform-Index -> Array[Tween]


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_grid_size = _grid_size_for(p_players.size())
	_build_tiles()
	_scenery = Scenery.new()
	add_child(_scenery)
	_scenery.build(_grid_size * TILE_SPACING / 2.0)
	PartyTheme.make_title(_status_label, 26, Color.WHITE)
	PartyTheme.make_title(_center_label, 56)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # mehrere Sieger mit langen Namen
	_alive = p_players.duplicate()

	var positions := _spawn_positions(p_players.size())
	var facings: Array[float] = []
	for i in p_players.size():
		var to_center := -positions[i]
		facings.append(atan2(-to_center.x, -to_center.z) if to_center.length() > 0.1 else 0.0)
		_spawn[p_players[i]] = [positions[i], facings[i]]
	_avatars.spawn(p_players, positions, facings)
	if _avatars.local_avatar and _avatars.local_avatar.bot:
		_avatars.local_avatar.bot_brain = _bot_brain

	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		# Sonst würde die Kamera auf den unteren Schichten an die oberen stoßen.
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
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id) and not _game_over:
		_eliminate([id])
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)


func force_finish() -> void:
	if _running and not _between and not _game_over:
		_add_round_points() # mitten im Durchgang abgebrochen
	_end_game()
	finish_now()


func _physics_process(delta: float) -> void:
	if _pause_timer >= 0.0 and is_server():
		_pause_timer -= delta
		if _pause_timer < 0.0:
			_round += 1
			_on_new_round(_round)
			rpc_clients(&"_rpc_new_round", _round)
	if _running:
		_elapsed += delta
		if is_server():
			_server_tick(delta)
	_update_camera()
	_update_hud()


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	# Abstürze erkennen und betretene Plattformen auslösen
	var fallen: Array[int] = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var pos := avatar.global_position
		if pos.y < ELIMINATION_Y:
			fallen.append(id)
		elif avatar.anim in ["idle", "run"]:
			_trigger_under(pos)
		# Wer dauernd springt, steht nur ein Physikbild lang auf dem Boden; die Animation kommt
		# nur alle 0,05 s vom Client und zeigt dann fast immer „jump“/„fall“. Deshalb zählt auch
		# der tiefste Punkt jedes Sprungs als Landung.
		var landed := _landing_point(id, pos)
		if landed != Vector3.INF:
			_trigger_under(landed)
	if not fallen.is_empty():
		_eliminate(fallen) # gleichzeitig gefallen = gleicher Platz

	# Wackelnde Plattformen fallen lassen
	for index: int in _shake_timers.keys():
		_shake_timers[index] -= delta
		if _shake_timers[index] <= 0.0:
			_shake_timers.erase(index)
			_drop_tile(index)
			rpc_clients(&"_rpc_drop_tile", index)

	# Ab RANDOM_FALL_START zusätzlich zufällige Plattformen
	if _elapsed >= RANDOM_FALL_START:
		_random_timer -= delta
		if _random_timer <= 0.0:
			_random_timer = random_fall_interval(_elapsed, _grid_size)
			var intact: Array[int] = []
			for i in _tile_states.size():
				if _tile_states[i] == TileState.INTACT:
					intact.append(i)
			if not intact.is_empty():
				_trigger_tile(intact.pick_random())

	# Spielende?
	var solo := players.size() == 1
	var over := _alive.is_empty() if solo else _alive_groups() <= 1
	if over or _elapsed >= TIME_LIMIT:
		_end_round()


## Alle Plattformen unter dem Fußabdruck der Figur auslösen
## (sonst könnte man sich im Spalt zwischen zwei Plattformen verstecken).
func _trigger_under(pos: Vector3) -> void:
	for offset in FOOTPRINT:
		var index := _tile_index_at(pos + offset)
		if index >= 0 and _tile_states[index] == TileState.INTACT:
			_trigger_tile(index)


## Landung erkennen: Hat die Figur bis eben gesunken und sinkt jetzt nicht mehr, ist die
## vorige Position der tiefste Punkt (Vector3.INF sonst). Ob dort eine Plattform ist,
## entscheidet _tile_index_at (Höhe nahe einer Schicht); über Plattformen hinwegspringen
## löst sie also weiter nicht aus.
func _landing_point(id: int, pos: Vector3) -> Vector3:
	var result := Vector3.INF
	var descending := false
	if _landing.has(id):
		var last: Vector3 = _landing[id][0]
		var dy := pos.y - last.y
		if dy < -0.001:
			descending = true
		elif _landing[id][1]:
			result = last
	_landing[id] = [pos, descending]
	return result


## Wie viele Spieler (bzw. Teams im Team-Modus) sind noch im Spiel?
func _alive_groups() -> int:
	if not is_team_mode():
		return _alive.size()
	var alive_teams := {}
	for id in _alive:
		alive_teams[get_team_of(id)] = true
	return alive_teams.size()


func _trigger_tile(index: int) -> void:
	_shake_timers[index] = SHAKE_TIME
	_shake_tile(index)
	rpc_clients(&"_rpc_shake_tile", index)


func _eliminate(ids: Array[int]) -> void:
	for id in ids:
		_elimination_time[id] = _elapsed
		NetworkManager.log_info("Plattform-Fallen: %s ist raus (%.1f s)" % [get_player_name(id), _elapsed])
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


## Durchgang vorbei: Punkte verteilen, dann nächster Durchgang oder Spielende.
func _end_round() -> void:
	if _game_over or _between:
		return
	_add_round_points()
	if _round >= ROUNDS:
		_end_game()
		return
	_on_round_over(_alive.duplicate())
	rpc_clients(&"_rpc_round_over", _alive)
	_pause_timer = ROUND_PAUSE


## Jeder bekommt einen Punkt für jeden, der in diesem Durchgang vor ihm ausgeschieden ist
## (gleichzeitig = gleich viele Punkte). Überlebende zählen als zuletzt ausgeschieden.
func _add_round_points() -> void:
	for id in players:
		var mine: float = _elimination_time.get(id, 1000000.0)
		var points := 0
		for other in players:
			if other != id and float(_elimination_time.get(other, 1000000.0)) < mine:
				points += 1
		_totals[id] = int(_totals.get(id, 0)) + points
		NetworkManager.log_info("Plattform-Fallen: Durchgang %d, %s +%d" % [_round, get_player_name(id), points])


func _end_game() -> void:
	if _game_over:
		return
	var score := {}
	for id in players:
		score[id] = float(_totals.get(id, 0))
	# Sieger: höchste Gesamtpunktzahl
	var top_total := -1.0
	for id in players:
		if NetworkManager.players.has(id):
			top_total = maxf(top_total, score[id])
	var winners: Array[int] = []
	for id in players:
		if score[id] == top_total and NetworkManager.players.has(id):
			winners.append(id)
	_on_game_over(winners)
	rpc_clients(&"_rpc_game_over", winners)
	if is_team_mode():
		# Ein Team ist so gut wie sein Mitglied, das am längsten durchhält.
		var team_scores: Array = []
		for team: Array in teams:
			var best := 0.0
			for id: int in team:
				best = maxf(best, score[id])
			team_scores.append(best)
		finish_after(make_team_ranking(team_scores))
	else:
		finish_after(make_ranking(score))


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_shake_tile(index: int) -> void:
	_shake_tile(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_drop_tile(index: int) -> void:
	_drop_tile(index)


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
func _rpc_round_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_round_over(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_new_round(round_number: int) -> void:
	_on_new_round(round_number)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		_add_feed(tr("%s ist raus!") % get_player_name(id))
		Sfx.play("runter", -18.0 if id == local_id() else -25.0, 0.05, self)
		var avatar := _avatars.get_avatar(id)
		if avatar and avatar.is_local:
			avatar.controls_enabled = false


func _on_round_over(winners: Array[int]) -> void:
	_running = false
	_between = true
	_show_winners(winners)
	_center_label.text += tr("\nGleich: Durchgang %d / %d") % [_round + 1, ROUNDS]


## Neuer Durchgang: Plattformen zurücksetzen, alle zurück an den Start, kurz warten.
func _on_new_round(round_number: int) -> void:
	_round = round_number
	_between = false
	_elapsed = 0.0
	_random_timer = 0.0
	_shake_timers.clear()
	_landing.clear()
	_elimination_time.clear()
	_bot_target = -1
	_reset_tiles()
	_alive.clear()
	for id in players:
		if _avatars.get_avatar(id):
			_alive.append(id)
		else:
			_elimination_time[id] = -1.0 # schon gegangen: zählt als Erster raus, nicht als Überlebender
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.forced_anim = ""
		avatar.controls_enabled = false
		if avatar.is_local and _spawn.has(avatar.player_id):
			var sp: Array = _spawn[avatar.player_id]
			avatar.teleport(sp[0], sp[1])
			if _camera:
				_camera.yaw = sp[1]
	if _camera and _avatars.local_avatar:
		_camera.target = _avatars.local_avatar
		_camera.snap_to_target()
	_center_label.text = tr("Durchgang %d / %d") % [_round, ROUNDS]
	get_tree().create_timer(ROUND_PREP).timeout.connect(func() -> void:
		if _game_over or not is_inside_tree():
			return
		_center_label.text = ""
		_running = true
		var own := _avatars.local_avatar
		if own and _alive.has(own.player_id):
			own.controls_enabled = true)


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_game_over = true
	_show_winners(winners)
	if ROUNDS > 1 and not is_team_mode() and not winners.is_empty():
		var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
		_center_label.text = tr("%s gewinnt insgesamt!") % " & ".join(names) if names.size() == 1 \
				else tr("%s teilen sich den Gesamtsieg!") % " & ".join(names)


func _show_winners(winners: Array[int]) -> void:
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	var names: Array = winners.map(func(id: int) -> String: return get_player_name(id))
	var winning_teams := {}
	for id in winners:
		winning_teams[get_team_of(id)] = true
	if is_team_mode() and winning_teams.size() == 1:
		_center_label.text = Loc.render(winner_message(winner_labels(winners)))
	elif names.is_empty():
		_center_label.text = "Alle sind runtergefallen!"
	elif _elapsed >= TIME_LIMIT and names.size() > 1:
		_center_label.text = tr("Zeit um!\n%s teilen sich den Sieg") % ", ".join(names)
	else:
		_center_label.text = Loc.render(winner_message(names))


# --- Plattformen -------------------------------------------------------------------

func _build_tiles() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(TILE_SIZE, TILE_THICKNESS, TILE_SIZE)
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	var per_layer := _grid_size * _grid_size
	for i in per_layer * LAYERS:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = _tile_center(i) + Vector3(0, -TILE_THICKNESS / 2.0, 0)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		var material := ShaderMaterial.new()
		material.shader = TileShader
		var local := i % per_layer
		var checker := (local % _grid_size + local / _grid_size) % 2
		material.set_shader_parameter(&"tint", LAYER_COLORS[(i / per_layer) * 2 + checker])
		material.set_shader_parameter(&"layer", i / per_layer)
		material.set_shader_parameter(&"seed", fposmod(i * 0.618, 1.0))
		mesh_instance.material_override = material
		body.add_child(mesh_instance)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		_tiles_root.add_child(body)
		_tiles.append(body)
		_tile_states.append(TileState.INTACT)
		_tile_materials.append(material)


## Kantenlänge des Rasters: 6x6 bei 1-2 Spielern, dann +1 je Spieler bis 12x12 bei 8. Darüber
## bleibt die Fläche je Spieler gleich (15x15 bei 12). Hängt nur von der Spielerliste ab, die alle
## Rechner gleich kennen, also bauen alle dasselbe Feld.
static func _grid_size_for(player_count: int) -> int:
	if player_count > 8:
		return roundi(sqrt(18.0 * player_count))
	return clampi(4 + player_count, MIN_GRID_SIZE + 1, 12)


## Abstand der zufälligen Abstürze (nach RANDOM_FALL_START). Die Werte gelten für 12x12; auf
## kleineren Feldern fallen entsprechend seltener, auf größeren öfter Plattformen, sodass in
## jeder Größe derselbe Anteil des Felds zufällig wegfällt.
static func random_fall_interval(elapsed: float, grid_size: int) -> float:
	var progress := clampf((elapsed - RANDOM_FALL_START) / (TIME_LIMIT - RANDOM_FALL_START), 0.0, 1.0)
	return lerpf(RANDOM_FALL_INTERVAL_START, RANDOM_FALL_INTERVAL_END, progress) \
			* 144.0 / (grid_size * grid_size)


## Startpositionen: Kreis um die Mitte auf Plattformen der obersten Schicht, ein einzelner
## Spieler steht in der Mitte (bei gerader Kantenlänge auf einer der vier mittleren Plattformen,
## nicht im Spalt). Der Radius wächst mit dem Feld, bleibt aber eine Reihe vom Rand weg.
func _spawn_positions(count: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for i in count:
		var spot := Vector3.ZERO
		if count > 1:
			var angle := TAU * i / count
			var radius := TILE_SPACING * (_grid_size / 2.0 - 1.5)
			spot = Vector3(cos(angle), 0, sin(angle)) * radius
		var pos := _tile_center(_nearest_tile(spot))
		pos.y = 0.05
		positions.append(pos)
	return positions


## Höhe der Oberseite einer Schicht.
func _layer_y(layer: int) -> float:
	return -LAYER_SPACING * layer


## Schicht, auf deren Oberseite eine Figur in dieser Höhe steht, oder -1.
func _layer_at_height(y: float) -> int:
	for layer in LAYERS:
		if y > _layer_y(layer) - 0.5 and y < _layer_y(layer) + 0.8:
			return layer
	return -1


## Mittelpunkt der Oberseite einer Plattform. Index = Schicht * n² + Zeile * n + Spalte.
func _tile_center(index: int) -> Vector3:
	var per_layer := _grid_size * _grid_size
	var local := index % per_layer
	var half := (_grid_size - 1) / 2.0
	var x := local % _grid_size
	var z := local / _grid_size
	return Vector3((x - half) * TILE_SPACING, _layer_y(index / per_layer), (z - half) * TILE_SPACING)


## Index der nächstgelegenen Plattform (ohne Prüfung auf Spalt oder Rand).
func _nearest_tile(pos: Vector3) -> int:
	var half := (_grid_size - 1) / 2.0
	var layer := clampi(roundi(-pos.y / LAYER_SPACING), 0, LAYERS - 1)
	var x := clampi(roundi(pos.x / TILE_SPACING + half), 0, _grid_size - 1)
	var z := clampi(roundi(pos.z / TILE_SPACING + half), 0, _grid_size - 1)
	return layer * _grid_size * _grid_size + z * _grid_size + x


## Index der Plattform direkt unter einer Position oder -1 (Spalt, außerhalb,
## oder nicht auf Höhe einer Schicht).
func _tile_index_at(pos: Vector3) -> int:
	var layer := _layer_at_height(pos.y)
	if layer < 0:
		return -1
	var half := (_grid_size - 1) / 2.0
	var x := roundi(pos.x / TILE_SPACING + half)
	var z := roundi(pos.z / TILE_SPACING + half)
	if x < 0 or z < 0 or x >= _grid_size or z >= _grid_size:
		return -1
	var index := layer * _grid_size * _grid_size + z * _grid_size + x
	# Im Spalt zwischen zwei Plattformen zählt keine
	var center := _tile_center(index)
	if absf(pos.x - center.x) > TILE_SIZE / 2.0 or absf(pos.z - center.z) > TILE_SIZE / 2.0:
		return -1
	return index


func _shake_tile(index: int) -> void:
	if _tile_states[index] != TileState.INTACT:
		return
	_tile_states[index] = TileState.SHAKING
	Sfx.play_at("wackeln", _tiles[index].global_position, -14.0, 4.0, 0.1)
	_tile_materials[index].set_shader_parameter(&"heat", 0.55) # sofort deutlich, dann heller
	_remember_tween(index, _heat_up(index))
	var mesh_instance: Node3D = _tiles[index].get_child(0)
	var tween := create_tween().set_loops(int(SHAKE_TIME / 0.1))
	_remember_tween(index, tween)
	tween.tween_property(mesh_instance, "position", Vector3(0.06, 0, 0.04), 0.05)
	tween.tween_property(mesh_instance, "position", Vector3(-0.06, 0, -0.04), 0.05)


func _drop_tile(index: int) -> void:
	if _tile_states[index] == TileState.FALLEN:
		return
	_tile_states[index] = TileState.FALLEN
	var body := _tiles[index]
	body.collision_layer = 0 # sofort nicht mehr begehbar
	Sfx.play_at("faellt", body.global_position, -14.0, 5.0, 0.1)
	_tile_materials[index].set_shader_parameter(&"heat", 1.0)
	if _scenery:
		_scenery.crumble(body.global_position, LAYER_COLORS[index / (_grid_size * _grid_size) * 2])
	var tween := create_tween()
	_remember_tween(index, tween)
	tween.tween_property(body, "position:y", body.position.y - 40.0, 2.0) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(body.hide)


func _heat_up(index: int) -> Tween:
	var tween := create_tween()
	tween.tween_property(_tile_materials[index], "shader_parameter/heat", 1.0, SHAKE_TIME).from(0.55)
	return tween


func _remember_tween(index: int, tween: Tween) -> void:
	if not _tile_tweens.has(index):
		_tile_tweens[index] = []
	_tile_tweens[index].append(tween)


func _reset_tiles() -> void:
	for index: int in _tile_tweens:
		for tween: Tween in _tile_tweens[index]:
			if tween.is_valid():
				tween.kill()
	_tile_tweens.clear()
	for i in _tiles.size():
		var body := _tiles[i]
		body.position = _tile_center(i) + Vector3(0, -TILE_THICKNESS / 2.0, 0)
		body.visible = true
		body.collision_layer = 1
		(body.get_child(0) as Node3D).position = Vector3.ZERO
		_tile_materials[i].set_shader_parameter(&"heat", 0.0)
		_tile_states[i] = TileState.INTACT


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
	var target := _avatars.get_avatar(_alive[posmod(_spectate_index, _alive.size())])
	show_spectating(_alive[posmod(_spectate_index, _alive.size())])
	if target and _camera.target != target:
		_camera.target = target
		# Wenn man selbst gerade gefallen ist, nicht sofort umspringen.
		if own == null or own.global_position.y < ELIMINATION_Y - 10.0:
			_camera.snap_to_target()


func _update_hud() -> void:
	var remaining := maxf(0.0, TIME_LIMIT - _elapsed)
	if is_team_mode():
		var parts: Array[String] = [tr("Durchgang %d/%d") % [_round, ROUNDS], "%d s" % ceili(remaining)]
		for i in teams.size():
			var count := 0
			for id in _alive:
				if get_team_of(id) == i:
					count += 1
			parts.append("%s: %d" % [tr(Teams.team_name(i)), count])
		_status_label.text = "   ·   ".join(parts)
	else:
		_status_label.text = tr("Durchgang %d/%d   ·   %d s   ·   %d von %d übrig") % [
				_round, ROUNDS, ceili(remaining), _alive.size(), players.size()]
	var own := _avatars.local_avatar
	var spectating := own == null or not _alive.has(own.player_id)
	if _game_over or _between:
		_hint_label.text = ""
	elif spectating and not _alive.is_empty():
		var watched := get_player_name(_alive[posmod(_spectate_index, _alive.size())])
		var prefix := tr("Du bist raus!") if own else tr("Du schaust zu.")
		_hint_label.text = tr("%s Du siehst %s zu  –  %s") % [prefix, watched, Keybinds.fill(tr("{spectate_prev} / {spectate_next}: wechseln"))]
	elif not _running:
		_hint_label.text = Keybinds.fill(tr("{move} laufen  ·  {jump} springen  ·  {look}: Kamera"))
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_hint_label.text = "Klicken, um die Kamera mit der Maus zu steuern"
	else:
		_hint_label.text = ""


func _add_feed(text: String) -> void:
	var label := Label.new()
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


## Nur für Testbots (--bot): wie ein geschickter Spieler auf einer Plattform
## stehen bleiben, bis sie wackelt, dann auf eine intakte Nachbar-Plattform wechseln.
var _bot_target := -1


func _bot_brain(pos: Vector3) -> Vector2:
	var current := _tile_index_at(pos)
	if _bot_target < 0 or _tile_states[_bot_target] != TileState.INTACT:
		_bot_target = _bot_pick_target(pos, current)
	if _bot_target < 0:
		return Vector2.ZERO
	var target := _tile_center(_bot_target)
	var to_target := Vector2(target.x - pos.x, target.z - pos.z)
	if to_target.length() < 0.4:
		return Vector2.ZERO # angekommen: stehen bleiben, bis die Plattform wackelt
	# Liegt direkt voraus ein Loch, darüber springen.
	var ahead := _tile_index_at(pos + Vector3(to_target.x, 0, to_target.y).normalized() * 0.8)
	if ahead != current and (ahead < 0 or _tile_states[ahead] == TileState.FALLEN):
		_avatars.local_avatar.bot_wants_jump = true
	return to_target.normalized()


func _bot_pick_target(pos: Vector3, current: int) -> int:
	var from := current if current >= 0 else _nearest_tile(pos)
	var per_layer := _grid_size * _grid_size
	var layer_start := (from / per_layer) * per_layer
	var fx := (from % per_layer) % _grid_size
	var fz := (from % per_layer) / _grid_size
	# Erst direkte Nachbarn (gerade), dann diagonale, sonst die nächste intakte
	# Plattform derselben Schicht
	for neighbors in [[Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)],
			[Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]]:
		neighbors.shuffle()
		for d: Vector2i in neighbors:
			var x := fx + d.x
			var z := fz + d.y
			if x >= 0 and z >= 0 and x < _grid_size and z < _grid_size \
					and _tile_states[layer_start + z * _grid_size + x] == TileState.INTACT:
				return layer_start + z * _grid_size + x
	var best := -1
	var best_distance := INF
	for i in range(layer_start, layer_start + per_layer):
		if _tile_states[i] == TileState.INTACT and i != current:
			var distance := pos.distance_to(_tile_center(i))
			if distance < best_distance:
				best_distance = distance
				best = i
	return best
