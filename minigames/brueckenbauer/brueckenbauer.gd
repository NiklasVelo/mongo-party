extends Minigame
## Brückenbauer: Jeder hat eine eigene Brücke über dieselbe Schlucht und 60 Sekunden lang
## begrenztes Holz. Bretter und Balken für die Fahrbahn, Balken darunter als Streben oder Pfeiler
## bis zum Grund. Mit drei Sägen darf man die Brücken der anderen ansägen; angesägte Teile tragen
## kaum noch und kosten Holz zum Reparieren. Danach fahren alle Laster gleichzeitig los, mit der
## eigenen Figur am Steuer. Wer am weitesten kommt, gewinnt; bei Gleichstand, wer mehr Holz übrig
## hat. Regeln: bruecken_rules.gd, Aussehen: bruecken_look.gd.
##
## Server: prüft und übernimmt jeden Bauschritt und jede Säge, nagt bei der Mutation „Termiten“
## an allen Brücken, beendet die Bauzeit und schickt alle Raster; die Fahrt ergibt sich daraus
## auf jedem Rechner gleich. Clients: bauen per Maus, zeigen Raster, Belastung und die Fahrt.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Look := preload("res://minigames/brueckenbauer/bruecken_look.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")

enum Phase { WAITING, BUILD, DRIVE, OVER }
enum Kind { BUILD, REMOVE, REPAIR, SAW, TERMITE }

## Fahrt: Start (Mitte des Lasters), Tempo, wie lange ein Sturz dauert, Ziel hinter der Schlucht.
const TRUCK_START_X := -5.0
const TRUCK_SPEED := 3.2
const FALL_TIME := 1.3
const TRUCK_END_X := Rules.COLS * Rules.CELL + 5.0
const DRIVE_TIME := (TRUCK_END_X - TRUCK_START_X) / TRUCK_SPEED + 2.0
## Danach bleibt die Auswertung so lange stehen, bevor das Framework weitermacht.
const END_DELAY := 3.5

var _look := Look.new()
var _camera: Camera3D
var _phase := Phase.WAITING
var _time_left := Rules.BUILD_TIME
var _drive_time := 0.0
var _lane_of: Dictionary = {} # Spieler -> Brücke (Index)
var _grids: Dictionary = {} # Spieler -> PackedInt32Array
var _wood: Dictionary = {}
var _saws: Dictionary = {}
var _gone: Dictionary = {} # Spieler, die gegangen sind
var _lanes: Dictionary = {} # Spieler -> Node3D
var _pieces: Dictionary = {} # Spieler -> { Index -> Node3D }
var _characters: Dictionary = {} # Spieler -> Character
var _trucks: Dictionary = {} # Spieler -> [Laster, Sitz]
var _results: Dictionary = {} # Spieler -> Ergebnis von Rules.drive (dazu "wood")
var _falling: Array = [] # [Knoten, Startzeit, Drehung]
var _view := 0 # gezeigte Brücke (Index in players), in der Fahrt -1 = Überblick
var _hover := Vector2i(-1, -1)
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO

# Nur Server
var _rng := RandomNumberGenerator.new()
var _termite_timer := Rules.TERMITE_INTERVAL
var _final_score: Dictionary = {}
var _ending := false

# Bot (nur auf dem eigenen Rechner)
var _bot_rng := RandomNumberGenerator.new()
var _bot_plan: Array = []
var _bot_timer := 1.0

# Anzeigen
var _hud: CanvasLayer
var _title_label: Label
var _time_label: Label
var _status_label: Label
var _view_label: Label
var _hint_label: Label
var _result_label: Label
var _feed: VBoxContainer


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_hud = $HUD
	_rng.randomize()
	_bot_rng.randomize()
	_look.build($World, p_players.size())
	for i in p_players.size():
		var id := p_players[i]
		_lane_of[id] = i
		_grids[id] = Rules.empty_grid()
		_wood[id] = Rules.start_wood(has_mutation("termiten"))
		_saws[id] = Rules.SAWS
		_pieces[id] = {}
		var lane := _look.build_lane($World, Rules.lane_z(i, p_players.size()), NetworkManager.get_player_color(id))
		_lanes[id] = lane
		var character: Character = CharacterScene.instantiate()
		lane.add_child(character)
		character.setup_for_player(id)
		character.position = Vector3(-1.1, 0.0, 0.0)
		character.rotation.y = -PI / 2.0
		_characters[id] = character
		var truck: Array = _look.build_truck(NetworkManager.get_player_color(id))
		lane.add_child(truck[0])
		truck[0].position = Vector3(TRUCK_START_X - 2.0, 0.0, 0.0)
		_trucks[id] = truck
	var own := players.find(local_id())
	_view = maxi(own, 0)
	_bot_plan = Rules.bot_plans()[_bot_rng.randi_range(0, Rules.bot_plans().size() - 1)]
	_build_hud()
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 60.0
		add_child(_camera)
		_camera.make_current()
		_place_camera(true)
	_update_hud()


func start() -> void:
	_phase = Phase.BUILD
	_time_left = Rules.BUILD_TIME
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func on_player_left(id: int) -> void:
	_on_player_left(id)
	if _final_score.has(id):
		_final_score[id] = -1
	rpc_clients(&"_rpc_player_left", id)
	if players.all(func(p: int) -> bool: return _gone.has(p)):
		force_finish()


## Zeitlimit des Frameworks: so werten, als führen die Laster jetzt.
func force_finish() -> void:
	if _ending:
		return
	_ending = true
	finish(make_ranking(_scores(_compute_results())))


func _physics_process(delta: float) -> void:
	match _phase:
		Phase.BUILD:
			var before := _time_left
			_time_left = maxf(0.0, _time_left - delta)
			if not NetworkManager.is_dedicated_server():
				Sfx.countdown(before, _time_left, self)
			if is_server() and not _ending:
				_server_build_tick(delta)
			_bot_tick(delta)
		Phase.DRIVE, Phase.OVER:
			_drive_time += delta
			_animate_drive()
			if _phase == Phase.DRIVE and _drive_time > DRIVE_TIME - 0.5:
				_phase = Phase.OVER
				_show_results()
			if is_server() and not _ending and _drive_time >= DRIVE_TIME + END_DELAY:
				_ending = true
				finish(make_ranking(_final_score))
	_update_hover()
	_place_camera(false)
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server() or not can_capture_mouse():
		return
	if event.is_action_pressed("spectate_next") or event.is_action_pressed("spectate_prev"):
		var step := 1 if event.is_action_pressed("spectate_next") else -1
		if _phase == Phase.BUILD:
			_view = posmod(_view + step, players.size())
		else: # in der Fahrt gibt es dazu den Überblick (-1)
			_view = posmod(_view + 1 + step, players.size() + 1) - 1
		return
	if _phase != Phase.BUILD or not is_participant() or _gone.has(local_id()):
		return
	if _hover.x < 0 or _view < 0:
		return
	var owner := players[_view]
	if event.is_action_pressed("primary"):
		if owner == local_id():
			rpc_server(&"_rpc_build", _hover.y, _hover.x)
		else:
			rpc_server(&"_rpc_saw", owner, _hover.y, _hover.x)
	elif event.is_action_pressed("aim") and owner == local_id():
		rpc_server(&"_rpc_remove", _hover.y, _hover.x)


# --- Server: Eingaben prüfen ------------------------------------------------------------

func _may_act(id: int) -> bool:
	return is_server() and _phase == Phase.BUILD and not _ending and _grids.has(id) and not _gone.has(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_build(row: int, col: int) -> void:
	_server_build(get_sender_id(), row, col)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_remove(row: int, col: int) -> void:
	_server_remove(get_sender_id(), row, col)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_saw(target: int, row: int, col: int) -> void:
	_server_saw(get_sender_id(), target, row, col)


## Bauen, Aufwerten oder Reparieren (ein Klick auf die eigene Brücke).
func _server_build(id: int, row: int, col: int) -> void:
	if not _may_act(id) or not Rules.valid_cell(row, col):
		return
	var grid: PackedInt32Array = _grids[id]
	var step := Rules.build_step(grid, row, col)
	if step.is_empty() or _wood[id] < step[1]:
		return
	var repair := Rules.is_sawn(grid, row, col)
	_server_set(id, row, col, step[0], false, _wood[id] - step[1], Kind.REPAIR if repair else Kind.BUILD, id)


func _server_remove(id: int, row: int, col: int) -> void:
	if not _may_act(id) or not Rules.valid_cell(row, col):
		return
	var grid: PackedInt32Array = _grids[id]
	if Rules.part_at(grid, row, col) == Rules.Part.EMPTY:
		return
	_server_set(id, row, col, Rules.Part.EMPTY, false, _wood[id] + Rules.refund(grid, row, col), Kind.REMOVE, id)


func _server_saw(id: int, target: int, row: int, col: int) -> void:
	if not _may_act(id) or target == id or not _grids.has(target) or not Rules.valid_cell(row, col):
		return
	if _saws[id] <= 0 or _time_left < Rules.SAW_LOCK:
		return
	var grid: PackedInt32Array = _grids[target]
	var part := Rules.part_at(grid, row, col)
	if part == Rules.Part.EMPTY or Rules.is_sawn(grid, row, col):
		return
	_saws[id] -= 1
	NetworkManager.log_info("Brücken-Säge: %s sägt bei %s (%d/%d)" % [get_player_name(id), get_player_name(target), row, col])
	_server_set(target, row, col, part, true, _wood[target], Kind.SAW, id)


func _server_set(owner: int, row: int, col: int, part: int, sawn: bool, wood: int, kind: int, actor: int) -> void:
	_apply_cell(owner, row, col, part, sawn, wood, _saws[actor] if actor > 0 else 0, kind, actor)
	rpc_clients(&"_rpc_cell", owner, row, col, part, sawn, wood, _saws[actor] if actor > 0 else 0, kind, actor)


func _server_build_tick(delta: float) -> void:
	if has_mutation("termiten") and _time_left > Rules.SAW_LOCK:
		_termite_timer -= delta
		if _termite_timer <= 0.0:
			_termite_timer = Rules.TERMITE_INTERVAL
			for id in players:
				if _gone.has(id):
					continue
				var cell := Rules.pick_piece(_grids[id], _rng)
				if not cell.is_empty():
					_server_set(id, cell[0], cell[1], Rules.part_at(_grids[id], cell[0], cell[1]), true, _wood[id], Kind.TERMITE, -1)
	if _time_left <= 0.0:
		_server_end_build()


## Bauzeit vorbei: alle Raster an alle, dann rollen die Laster.
func _server_end_build() -> void:
	var ids: Array = []
	var grids: Array = []
	var woods: Array = []
	for id in players:
		ids.append(id)
		grids.append(_grids[id])
		woods.append(_wood[id])
	_on_drive(ids, grids, woods)
	rpc_clients(&"_rpc_drive", ids, grids, woods)
	for id: int in _results:
		if Rules.arrived(_results[id]):
			report_record([id], float(_results[id]["wood"]))
	_final_score = _scores(_results)


func _compute_results() -> Dictionary:
	var results := {}
	for id in players:
		var result := Rules.drive(_grids[id])
		result["wood"] = _wood[id]
		results[id] = result
	return results


func _scores(results: Dictionary) -> Dictionary:
	var score := {}
	for id in players:
		score[id] = -1 if _gone.has(id) or not results.has(id) else Rules.score(results[id]["reached"], results[id]["wood"])
	return score


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_cell(owner: int, row: int, col: int, part: int, sawn: bool, wood: int, saws: int, kind: int, actor: int) -> void:
	_apply_cell(owner, row, col, part, sawn, wood, saws, kind, actor)


@rpc("authority", "call_remote", "reliable")
func _rpc_drive(ids: Array, grids: Array, woods: Array) -> void:
	_on_drive(ids, grids, woods)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _apply_cell(owner: int, row: int, col: int, part: int, sawn: bool, wood: int, saws: int, kind: int, actor: int) -> void:
	if not _grids.has(owner):
		return
	var grid: PackedInt32Array = _grids[owner]
	Rules.set_cell(grid, row, col, part, sawn)
	_grids[owner] = grid
	_wood[owner] = wood
	if actor > 0 and _saws.has(actor):
		_saws[actor] = saws
	_refresh_bridge(owner)
	var in_view := _view >= 0 and _view < players.size() and players[_view] == owner
	match kind:
		Kind.BUILD, Kind.REPAIR:
			if _characters.has(owner):
				_characters[owner].strike()
			if in_view:
				Sfx.play("landung", -10.0, 0.1, self)
		Kind.REMOVE:
			if in_view:
				Sfx.play("schieben", -14.0, 0.1, self)
		Kind.SAW:
			if owner == local_id():
				_add_feed("%s hat deine Brücke angesägt!" % get_player_name(actor), Color(1.0, 0.5, 0.4))
				Sfx.play("broeckeln", -6.0, 0.05, self)
			elif actor == local_id():
				_add_feed("Angesägt: Brücke von %s" % get_player_name(owner), Color(1.0, 0.85, 0.4))
				Sfx.play("broeckeln", -10.0, 0.05, self)
		Kind.TERMITE:
			if owner == local_id():
				_add_feed("Termiten nagen an deiner Brücke!", Color(1.0, 0.6, 0.3))
				Sfx.play("broeckeln", -10.0, 0.1, self, 1.4)


func _on_player_left(id: int) -> void:
	_gone[id] = true
	if _lanes.has(id):
		_trucks[id][0].visible = false
		_characters[id].visible = false


func _on_drive(ids: Array, grids: Array, woods: Array) -> void:
	_phase = Phase.DRIVE # vor dem Auffrischen: in der Fahrt ist das Holz wieder naturfarben
	for i in ids.size():
		var id: int = ids[i]
		if _grids.has(id):
			_grids[id] = grids[i]
			_wood[id] = woods[i]
			_refresh_bridge(id)
	_results = _compute_results()
	_phase = Phase.DRIVE
	_drive_time = 0.0
	_view = -1
	_look.hover.visible = false
	_look.grid_node.visible = false
	var parts: Array = []
	for id in players:
		parts.append("%s=%d/%d/%d" % [get_player_name(id), _results[id]["reached"], _results[id]["wood"],
				Rules.pieces(_grids[id]).size()])
	NetworkManager.log_info("Brücken-Ende: %s" % ", ".join(parts))
	# Die Figuren steigen in ihre Laster
	for id in players:
		if _gone.has(id):
			continue
		var character: Character = _characters[id]
		var truck: Array = _trucks[id]
		truck[0].position = Vector3(TRUCK_START_X, 0.0, 0.0)
		character.reparent(truck[1], false)
		character.position = Vector3.ZERO
		character.rotation = Vector3(0.0, -PI / 2.0, 0.0)
		character.anim = "sit"
	Sfx.play("kart_gas", -12.0, 0.0, self, 0.7)
	_result_label.text = ""


# --- Darstellung --------------------------------------------------------------------

## Bauteile einer Brücke neu aufbauen und nach Belastung färben.
func _refresh_bridge(id: int) -> void:
	if NetworkManager.is_dedicated_server() or not _lanes.has(id):
		return
	var grid: PackedInt32Array = _grids[id]
	var nodes: Dictionary = _pieces[id]
	for row in Rules.ROWS:
		for col in Rules.COLS:
			var index := Rules.index(row, col)
			var key := grid[index]
			var node: Node3D = nodes.get(index)
			if node and node.get_meta("key", -1) != key:
				node.queue_free()
				nodes.erase(index)
				node = null
			if node == null and Rules.part_at(grid, row, col) != Rules.Part.EMPTY:
				node = _look.make_piece(row, col, Rules.part_at(grid, row, col), Rules.is_sawn(grid, row, col))
				node.set_meta("key", key)
				_lanes[id].add_child(node)
				nodes[index] = node
	# Belastung: Fahrbahn und Streben nach ihrem Feld, Pfeiler sind immer gut
	for index: int in nodes:
		var col := index % Rules.COLS
		var row := index / Rules.COLS
		var stress := 0.0 if row > 0 and Rules.is_pillar(grid, col) else Rules.stress_at(grid, col)
		if row > 0 and not Rules.is_pillar(grid, col) and not Rules.is_brace(grid, col):
			stress = 0.0 # hängt nur da (angesägt oder ohne Strebe darüber)
		_look.tint_piece(nodes[index], stress if _phase == Phase.BUILD else 0.0)


## Laster fahren, stürzen ab oder kommen an (nur aus der Zeit berechnet, überall gleich).
func _animate_drive() -> void:
	if NetworkManager.is_dedicated_server():
		return
	for id in players:
		if _gone.has(id) or not _results.has(id):
			continue
		var result: Dictionary = _results[id]
		var truck: Node3D = _trucks[id][0]
		var stop_x := TRUCK_END_X
		if not Rules.arrived(result):
			stop_x = result["reached"] * Rules.CELL + 0.4 - Look.TRUCK_LENGTH / 2.0
		var stop_time := (stop_x - TRUCK_START_X) / TRUCK_SPEED
		var t := minf(_drive_time, stop_time)
		truck.position = Vector3(TRUCK_START_X + t * TRUCK_SPEED, 0.0, 0.0)
		truck.rotation = Vector3.ZERO
		if _drive_time <= stop_time:
			continue
		var since := _drive_time - stop_time
		if Rules.arrived(result):
			_arrive(id, since)
			continue
		if not truck.has_meta("crashed"):
			truck.set_meta("crashed", true)
			_crash(id, result)
		var p := minf(since / FALL_TIME, 1.0)
		truck.position.x += minf(since, FALL_TIME) * TRUCK_SPEED * 0.6
		truck.position.y = lerpf(0.0, Look.WATER_Y - 0.6, p * p)
		truck.rotation.z = -lerpf(0.0, 1.1, p)
	for entry: Array in _falling:
		var node: Node3D = entry[0]
		if not is_instance_valid(node):
			continue
		var since: float = _drive_time - entry[1]
		if since < 0.0:
			continue
		var p := minf(since / FALL_TIME, 1.0)
		node.position.y = entry[3] + lerpf(0.0, Look.WATER_Y - 0.3 - entry[3], p * p)
		node.rotation.z = entry[2] * p


func _arrive(id: int, since: float) -> void:
	var character: Character = _characters[id]
	if since > 0.4 and character.anim != "cheer":
		character.reparent(_lanes[id], false)
		character.position = Vector3(TRUCK_END_X + 2.4, 0.0, 0.0)
		character.rotation = Vector3(0.0, PI, 0.0)
		character.anim = "cheer"
		if id == local_id():
			Sfx.play("jubel", -6.0, 0.0, self)


## Ein Feld bricht ein bzw. der Laster fällt durchs Loch: Teile fallen in den Fluss.
func _crash(id: int, result: Dictionary) -> void:
	Sfx.play("eis_bricht", -8.0 if id == local_id() else -18.0, 0.1, self)
	Sfx.play("platsch", -8.0 if id == local_id() else -18.0, 0.1, self)
	var grid: PackedInt32Array = _grids[id]
	for col: int in result["collapse"]:
		for row in Rules.ROWS:
			if row > 0 and Rules.is_pillar(grid, col):
				continue
			var node: Node3D = _pieces[id].get(Rules.index(row, col))
			if node:
				_falling.append([node, _drive_time + 0.05 * row + 0.08 * absi(col - result["reached"]),
						_bot_rng.randf_range(-1.2, 1.2), node.position.y])


func _place_camera(snap: bool) -> void:
	if _camera == null:
		return
	var span := Rules.COLS * Rules.CELL
	var target_pos: Vector3
	var target_look: Vector3
	if _view >= 0 and _view < players.size():
		var z := Rules.lane_z(_view, players.size())
		var back := 11.0 if _phase == Phase.BUILD else 15.0
		target_pos = Vector3(span / 2.0, 1.2 if _phase == Phase.BUILD else 1.5, z + back)
		target_look = Vector3(span / 2.0, -1.9 if _phase == Phase.BUILD else -1.0, z)
	else:
		var depth := players.size() * Rules.LANE_GAP
		var last := Rules.lane_z(players.size() - 1, players.size())
		target_pos = Vector3(span / 2.0 - 4.0, 6.0 + depth * 0.2, last + 12.0 + depth * 0.25)
		target_look = Vector3(span / 2.0, -1.5, last - depth * 0.3)
	var weight := 1.0 if snap else 0.12
	_cam_pos = _cam_pos.lerp(target_pos, weight)
	_cam_look = _cam_look.lerp(target_look, weight)
	_camera.position = _cam_pos
	_camera.look_at(_cam_look)
	# Brücken vor der gezeigten (zur Kamera hin) verdecken sie: ausblenden
	var view_z := Rules.lane_z(_view, players.size()) if _view >= 0 else INF
	for id: int in _lanes:
		_lanes[id].visible = _lanes[id].position.z <= view_z + 0.1


## Feld unter der Maus auf der gezeigten Brücke.
func _update_hover() -> void:
	if _camera == null:
		return
	_hover = Vector2i(-1, -1)
	var showing := _phase == Phase.BUILD and _view >= 0 and _view < players.size()
	if showing:
		var z := Rules.lane_z(_view, players.size())
		_look.show_grid(z, true)
		if is_participant() and not _gone.has(local_id()):
			_hover = _cell_from_screen(get_viewport().get_mouse_position(), z)
		var owner := players[_view]
		var bad := owner != local_id()
		if _hover.x >= 0 and bad and Rules.part_at(_grids[owner], _hover.y, _hover.x) == Rules.Part.EMPTY:
			_hover = Vector2i(-1, -1)
		_look.show_hover(z, _hover.y, _hover.x, bad)
	else:
		_look.show_grid(0.0, false)
		_look.show_hover(0.0, -1, -1, false)


## Feld der Brücke bei z unter einem Bildschirmpunkt (Schnitt mit ihrer Vorderseite).
func _cell_from_screen(screen: Vector2, z: float) -> Vector2i:
	var origin := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	if absf(dir.z) < 0.001:
		return Vector2i(-1, -1)
	var point := origin + dir * ((z + Rules.ROAD_WIDTH / 2.0 - origin.z) / dir.z)
	return Rules.cell_at(point.x, point.y)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_title_label = _label(30, Color(1.0, 0.85, 0.4))
	_place(_title_label, 0.5, 0.0, -400, 12, 400, 52)
	_time_label = _label(60, Color.WHITE)
	_place(_time_label, 0.5, 0.0, -120, 50, 120, 128)
	_status_label = _label(24, Color.WHITE)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(_status_label, 0.0, 0.0, 20, 14, 460, 84)
	_view_label = _label(26, Color.WHITE)
	_place(_view_label, 0.5, 1.0, -560, -112, 560, -76)
	_hint_label = _label(19, Color(0.92, 0.92, 0.92))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_hint_label, 0.5, 1.0, -620, -72, 620, -14)
	_result_label = _label(22, Color.WHITE)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.05, 0.06, 0.08, 0.7)
	backing.set_corner_radius_all(10)
	backing.set_content_margin_all(14)
	_result_label.add_theme_stylebox_override("normal", backing)
	_result_label.visible = false
	_place(_result_label, 0.5, 0.5, 0, 0, 0, 0)
	_result_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_feed, 1.0, 0.0, -440, 70, -20, 330)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", maxi(6, size / 5))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Control an einem Ankerpunkt (ax, ay als Anteil des Bildschirms) mit festen Abständen.
func _place(node: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
	node.anchor_left = ax
	node.anchor_right = ax
	node.anchor_top = ay
	node.anchor_bottom = ay
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom
	_hud.add_child(node)


func _update_hud() -> void:
	if _status_label == null:
		return
	var me := local_id()
	var playing := is_participant() and _grids.has(me) and not _gone.has(me)
	match _phase:
		Phase.WAITING, Phase.BUILD:
			_title_label.text = "Baut eure Brücken!"
			_time_label.text = str(ceili(_time_left))
		Phase.DRIVE:
			_title_label.text = "Die Laster rollen!"
			_time_label.text = ""
		Phase.OVER:
			_title_label.text = ""
			_time_label.text = ""
	_status_label.text = ("Holz: %d von %d\nSägen: %d" % [_wood[me], Rules.start_wood(has_mutation("termiten")), _saws[me]]) \
			if playing else ""
	var owner := players[_view] if _view >= 0 and _view < players.size() else -1
	if _phase != Phase.BUILD:
		_view_label.text = "Brücke von %s" % get_player_name(owner) if owner >= 0 else ""
		_hint_label.text = Keybinds.fill("{spectate_prev} / {spectate_next}: Brücke wechseln") if not _results.is_empty() else ""
		return
	if owner == me:
		_view_label.text = "Deine Brücke"
		_view_label.add_theme_color_override("font_color", Color.WHITE)
		_hint_label.text = Keybinds.fill("{primary}: Brett, Balken oder reparieren · {aim}: abreißen · Pfeiler bis zum Grund tragen, Gelb hält gerade so, Rot bricht · {spectate_prev} / {spectate_next}: fremde Brücken")
	elif owner >= 0:
		_view_label.text = "Brücke von %s" % get_player_name(owner)
		_view_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.6))
		if not playing:
			_hint_label.text = Keybinds.fill("{spectate_prev} / {spectate_next}: Brücke wechseln")
		elif _time_left < Rules.SAW_LOCK:
			_hint_label.text = Keybinds.fill("Sägen geht nicht mehr, jetzt wird repariert! {spectate_prev} / {spectate_next}: Brücke wechseln")
		else:
			_hint_label.text = Keybinds.fill("{primary} auf ein Teil: ansägen (noch %d) · {spectate_prev} / {spectate_next}: Brücke wechseln" % _saws[me])


func _show_results() -> void:
	var order := players.duplicate()
	var score := _scores(_results)
	order.sort_custom(func(a: int, b: int) -> bool: return score[a] > score[b])
	var lines: Array[String] = []
	for id: int in order:
		if _gone.has(id):
			continue
		var result: Dictionary = _results[id]
		var how := "kommt an" if Rules.arrived(result) else ("fällt durchs Loch bei Feld %d" % (result["reached"] + 1) \
				if result["hole"] else "Einsturz bei Feld %d" % (result["reached"] + 1))
		lines.append("%s: %s (%d Holz übrig)" % [get_player_name(id), how, result["wood"]])
	_result_label.text = "\n".join(lines)
	_result_label.visible = true


func _add_feed(text: String, color: Color) -> void:
	if _feed == null:
		return
	var label := _label(20, color)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


# --- Testbots (--bot) --------------------------------------------------------------

## Baut eine von drei tragfähigen Bauweisen, repariert danach Angesägtes und sägt ab und zu bei anderen.
func _bot_tick(delta: float) -> void:
	if not CmdLine.has_flag("bot") or not is_participant() or not _grids.has(local_id()) or _gone.has(local_id()):
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = BotLevel.reaction(_bot_rng.randf_range(0.6, 1.5))
	_bot_act()


## Ein Schritt des Bots: reparieren, sonst weiterbauen, sonst vielleicht sägen.
func _bot_act() -> void:
	var me := local_id()
	var grid: PackedInt32Array = _grids[me]
	# Erst fertig bauen (sonst reicht das Holz nicht), dann Angesägtes reparieren
	for step: Array in _bot_plan:
		var part := Rules.part_at(grid, step[0], step[1])
		if part != step[2] and not Rules.is_sawn(grid, step[0], step[1]):
			var next := Rules.build_step(grid, step[0], step[1])
			if not next.is_empty() and _wood[me] >= next[1]:
				rpc_server(&"_rpc_build", step[0], step[1])
				return
	for cell: Array in Rules.pieces(grid):
		if Rules.is_sawn(grid, cell[0], cell[1]) and _wood[me] >= Rules.REPAIR_COST:
			rpc_server(&"_rpc_build", cell[0], cell[1])
			return
	if _saws[me] > 0 and _time_left > Rules.SAW_LOCK + 1.0 and _time_left < Rules.BUILD_TIME - 15.0 \
			and _bot_rng.randf() < 0.3:
		var others := players.filter(func(id: int) -> bool: return id != me and not _gone.has(id))
		if others.is_empty():
			return
		var target: int = others[_bot_rng.randi_range(0, others.size() - 1)]
		var cell := Rules.pick_piece(_grids[target], _bot_rng)
		if not cell.is_empty():
			rpc_server(&"_rpc_saw", target, cell[0], cell[1])
