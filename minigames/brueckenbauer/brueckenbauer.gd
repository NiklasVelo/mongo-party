extends Minigame
## Brückenbauer: Jeder baut seine eigene Brücke über dieselbe Schlucht (16 Karten, oft mit Höhenunterschied) und
## hat dafür 90 Sekunden und ein festes Budget. Man zieht Straße, Holz, Stahl und Seile frei von Punkt zu Punkt;
## echte Statik entscheidet, was hält. Beim Bauen sieht man live, welches Teil wie stark belastet ist, und kann jederzeit
## eine Probefahrt machen. Danach fährt über jede Brücke dieselbe Kolonne aus immer schwereren
## Fahrzeugen (Rules.CONVOY). Es gewinnt, wer die meisten hinüberbringt; bei Gleichstand, wer weniger ausgegeben hat.
## Die Spieler bauen unabhängig, niemand kann einem anderen etwas kaputt machen.
##
## Regeln und Karten: bruecken_rules.gd, Rechnung: bruecken_statik.gd, Landschaft: bruecken_land.gd, _deko.gd, _biome.gd, _anker.gd,
## Fahrt einer Spur: bruecken_spur.gd, Bauen mit der Maus: bruecken_bau.gd, Anzeigen: bruecken_hud.gd.
##
## Netz: Clients schicken ihren ganzen Bauplan (höchstens zweimal je Sekunde), der Server prüft Regeln und Geld. Nach der
## Bauzeit schickt er alle Baupläne an alle; die Fahrt rechnet jeder selbst, gewertet wird die Rechnung des Servers.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Statik := preload("res://minigames/brueckenbauer/bruecken_statik.gd")
const Land := preload("res://minigames/brueckenbauer/bruecken_land.gd")
const Spur := preload("res://minigames/brueckenbauer/bruecken_spur.gd")
const Bau := preload("res://minigames/brueckenbauer/bruecken_bau.gd")
const Hud := preload("res://minigames/brueckenbauer/bruecken_hud.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const CmdLine := preload("res://core/cmdline.gd")

enum Phase { WAITING, BUILD, DRIVE, OVER }

const GRACE := 0.6 # nach der Bauzeit: letzte Baupläne abwarten
const PREP := 2.5 # Kamera fährt zurück, die Kolonne rollt an
const END_DELAY := 3.5
const FOV := 40.0

var map: Dictionary
var spuren: Dictionary = {} # Spieler -> Spur
var phase := Phase.WAITING
var time_left := Rules.BUILD_TIME
var help: CanvasLayer
var _land := Land.new()
var _bau: Bau = null
var _camera: Camera3D
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _shake := 0.0
var _drive_time := 0.0
var _view := 0 # gezeigte Spur, -1 = Überblick
var _view_chosen := false
var _to_solve: Array[int] = []
var _gone: Dictionary = {}
var _time := 0.0
var _own_done := -1.0
# Server
var _plans: Dictionary = {}
var _scores: Dictionary = {}
var _drive_end := 0.0
var _ending := false
var _title: Label
var _view_label: Label
var _board: Hud.Board
var _convoy: Hud.Convoy


func setup(p_players: Array[int], _p_teams: Array) -> void:
	map = Rules.MAPS[Rules.map_index(GameManager.round_seed, CmdLine.get_value("map"))]
	NetworkManager.log_info("Brücken-Karte: %s" % map["name"])
	# Eigenes Environment: Das der Szene teilen sich alle späteren Runden
	var world_env: WorldEnvironment = $WorldEnvironment
	world_env.environment = world_env.environment.duplicate(true)
	_land.build($World, map, p_players.size())
	_land.light(world_env.environment, $Sun)
	for i in p_players.size():
		var id := p_players[i]
		var spur := Spur.new()
		spur.id = id
		var color := NetworkManager.get_player_color(id)
		spur.setup(map, _land.build_lane($World, Rules.lane_z(i, p_players.size()), color, i), color, _land.fluid_y)
		spur.money = map["budget"]
		var character: Character = CharacterScene.instantiate()
		spur.node.add_child(character)
		character.setup_for_player(id)
		character.position = Vector3(-1.5, 0.0, -1.95)
		character.rotation.y = -PI * 0.72
		spur.character = character
		spur.started.connect(_on_started.bind(id))
		spur.broke.connect(_on_broke.bind(id))
		spur.crashed.connect(_on_crashed.bind(id))
		spur.splashed.connect(_on_splashed.bind(id))
		spur.passed.connect(_on_passed.bind(id))
		spur.jumped.connect(_on_jumped.bind(id))
		spur.landed.connect(_on_landed.bind(id))
		spuren[id] = spur
		_plans[id] = PackedInt32Array()
	_view = maxi(players.find(local_id()), 0)
	PadPlay.make(self)
	help = GameHelp.make(self, "brueckenbauer")
	if NetworkManager.is_dedicated_server():
		return
	_camera = Camera3D.new()
	_camera.fov = FOV
	add_child(_camera)
	_camera.make_current()
	_place_camera(1.0)
	_build_hud()
	if is_participant():
		_bau = Bau.new()
		_bau.setup(self, spuren[local_id()], $HUD)
		add_child(_bau)


func start() -> void:
	phase = Phase.BUILD
	time_left = CmdLine.get_value("bauzeit", str(Rules.BUILD_TIME)).to_float() # kürzer nur zum Testen
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	help.intro("Bau eine Brücke, die die ganze Kolonne trägt!", "", Color.WHITE, [ # loc
		"Unten einen Baustoff wählen (Mausrad oder {spectate_prev} / {spectate_next}), dann mit {primary} von Punkt zu Punkt ziehen. {aim} reißt ab.",
		"Eine Straße allein bricht: Stütz sie mit Dreiecken aus Holz oder Stahl. Grün hält, Rot bricht. Mutige springen über eine Rampe.",
		"{reload}: Probefahrt, so oft du willst. Am Ende zählt, wie viele Fahrzeuge es schaffen, dann das gesparte Geld.",
	] if is_participant() else [])


func record_variant() -> String:
	return Loc.german(record_label())


func record_label() -> Dictionary:
	return Rules.record_label(map)


func termites() -> bool:
	return has_mutation("termiten")


# --- Server -------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_plan(plan: PackedInt32Array) -> void:
	server_plan(get_sender_id(), plan)


func server_plan(id: int, plan: PackedInt32Array) -> void:
	if not is_server() or phase != Phase.BUILD or _ending or not _plans.has(id) or _gone.has(id):
		return
	if plan.size() > Rules.MAX_PARTS * Rules.FIELDS or plan.size() % Rules.FIELDS != 0:
		return
	_plans[id] = Rules.clean(map, plan, termites())


func _server_end_build() -> void:
	var ids: Array = players.duplicate()
	var plans: Array = ids.map(func(id: int) -> PackedInt32Array: return _plans[id])
	_scores = _evaluate()
	_on_drive(ids, plans)
	rpc_clients(&"_rpc_drive", ids, plans)
	_drive_end = 0.0
	for id in players:
		var spur: Spur = spuren[id]
		_drive_end = maxf(_drive_end, spur.duration())
		if spur.result["crossed"] == Rules.CONVOY.size() and not _gone.has(id):
			report_record([id], float(map["budget"] - spur.result["cost"]))
	_log_end()


## Fahrzeuge drüben/Geld übrig/Teile je Spieler; muss auf allen Rechnern gleich sein (tools/brueckenbauer_lauf.sh).
func _log_end() -> void:
	var parts: Array[String] = []
	for id in players:
		var spur: Spur = spuren[id]
		parts.append("%s=%d/%d/%d" % [get_player_name(id), spur.result["crossed"], map["budget"] - spur.result["cost"], Rules.count(spur.plan)])
	NetworkManager.log_info("Brücken-Ende: %s" % ", ".join(parts))


## Alle Baupläne durchrechnen und werten. Die Ergebnisse behält die Spur für die Fahrt.
func _evaluate() -> Dictionary:
	var scores := {}
	for id in players:
		var result: Dictionary = Statik.new().run(map, _plans[id], termites())
		spuren[id].result = result
		scores[id] = -1 if _gone.has(id) else Rules.score(result["crossed"], result["progress"], map["budget"] - result["cost"],
				Rules.count(_plans[id]) > 0)
	return scores


## Gezählt werden die Schlechteren: make_ranking vergleicht relativ, bei Punktzahlen in Millionen fielen wenige Euro
## Unterschied zusammen.
func _make_final_ranking(scores: Dictionary) -> Array:
	var worse := {}
	for id: int in scores:
		worse[id] = scores.values().filter(func(other: int) -> bool: return other < scores[id]).size()
	return make_ranking(worse)


func on_player_left(id: int) -> void:
	_on_player_left(id)
	if _scores.has(id):
		_scores[id] = -1
	rpc_clients(&"_rpc_player_left", id)
	if players.all(func(p: int) -> bool: return _gone.has(p)):
		force_finish()


## Zeitlimit des Frameworks: werten, als führe die Kolonne jetzt.
func force_finish() -> void:
	if _ending:
		return
	_ending = true
	finish(_make_final_ranking(_scores if not _scores.is_empty() else _evaluate()))


# --- Ablauf ---------------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_drive(ids: Array, plans: Array) -> void:
	_on_drive(ids, plans)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


func _on_player_left(id: int) -> void:
	_gone[id] = true
	if spuren.has(id):
		spuren[id].node.visible = false


func _on_drive(ids: Array, plans: Array) -> void:
	phase = Phase.DRIVE
	_drive_time = -PREP
	if _bau:
		_bau.close()
	for i in ids.size():
		if spuren.has(ids[i]):
			var spur: Spur = spuren[ids[i]]
			spur.set_plan(plans[i])
			spur.money = map["budget"] - Rules.cost(plans[i], termites())
			if not is_server(): # der Server hat schon gerechnet
				spur.result = {}
				_to_solve.append(ids[i])
	Sfx.play("schiffshupe", -12.0, 0.0, self)


func _physics_process(delta: float) -> void:
	_time += delta
	match phase:
		Phase.BUILD:
			var before := time_left
			time_left -= delta
			if not NetworkManager.is_dedicated_server():
				Sfx.countdown(before, time_left, self)
			if is_server() and not _ending and time_left <= -GRACE:
				_server_end_build()
		Phase.DRIVE, Phase.OVER:
			_tick_drive(delta)


func _tick_drive(delta: float) -> void:
	# Je Bild eine Brücke rechnen, damit nichts ruckelt; die Uhr wartet notfalls kurz
	if not _to_solve.is_empty():
		var id: int = _to_solve.pop_front()
		spuren[id].result = Statik.new().run(map, spuren[id].plan, termites())
		if _to_solve.is_empty():
			_log_end()
	if _drive_time < 0.0 or _to_solve.is_empty():
		_drive_time += delta
	if not NetworkManager.is_dedicated_server():
		for id: int in spuren:
			if not _gone.has(id):
				spuren[id].animate(_drive_time)
		_follow(delta)
	if is_server() and not _ending and _drive_time >= _drive_end + END_DELAY:
		_ending = true
		finish(_make_final_ranking(_scores))


## Ist die eigene Brücke hin, geht der Blick nach kurzer Zeit zur besten, die noch steht.
func _follow(delta: float) -> void:
	var own: Spur = spuren.get(local_id())
	if own == null or _view_chosen or not own.down:
		return
	_own_done = maxf(_own_done, 0.0) + delta
	if _own_done < 3.0:
		return
	_view_chosen = true
	var best := -1
	for i in players.size():
		var spur: Spur = spuren[players[i]]
		if not spur.down and not _gone.has(players[i]) and (best < 0 or spur.result["crossed"] > spuren[players[best]].result["crossed"]):
			best = i
	if best >= 0:
		_view = best


func _unhandled_input(event: InputEvent) -> void:
	if NetworkManager.is_dedicated_server() or not can_capture_mouse() or phase == Phase.WAITING:
		return
	if phase == Phase.BUILD and is_participant():
		if _bau:
			_bau.input(event)
		return
	var step := int(event.is_action_pressed("spectate_next")) - int(event.is_action_pressed("spectate_prev"))
	if step != 0:
		_view = posmod(_view + 1 + step, players.size() + 1) - 1
		_view_chosen = true


# --- Bild und Ton ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _camera == null:
		return
	_land.deko.animate(_time)
	_shake = maxf(0.0, _shake - delta * 1.6)
	_place_camera(1.0 - exp(-5.0 * delta))
	_update_hud()


func _place_camera(weight: float) -> void:
	var span := Rules.span(map)
	var goal: float = map["goal"] * Rules.STEP_Y
	var high := maxf(goal, 0.0)
	var low := minf(goal, 0.0)
	for a in Rules.anchors(map):
		high = maxf(high, a.y * Rules.STEP_Y)
		low = minf(low, a.y * Rules.STEP_Y)
	var screen := get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(FOV / 2.0))
	var pos: Vector3
	var look: Vector3
	if _view >= 0:
		var z := Rules.lane_z(_view, players.size())
		var room := 0.62 if phase <= Phase.BUILD else 0.8 # Anteil der Höhe zwischen den Anzeigen
		var dist := maxf((span + 4.6) / (2.0 * half * screen.x / screen.y), (high - low + 3.2) / (2.0 * half * room))
		var middle := Vector3(span / 2.0, (high + low) / 2.0 + 0.1, z)
		look = middle
		pos = middle + Vector3(0, dist * 0.13, dist + Rules.ROAD_WIDTH / 2.0)
		if phase > Phase.BUILD: # rechts steht die Tabelle, die Brücke rückt nach links
			look.x += span * 0.12
			pos = middle + Vector3(span * 0.06, dist * 0.13, dist * 1.12 + Rules.ROAD_WIDTH / 2.0)
	else:
		var depth := players.size() * Rules.LANE_GAP
		pos = Vector3(span / 2.0 - 9.0, high + 7.0 + depth * 0.22, Rules.lane_z(players.size() - 1, players.size()) + 13.0 + depth * 0.1)
		look = Vector3(span / 2.0, low * 0.6, -depth * 0.12)
	_cam_pos = _cam_pos.lerp(pos, weight)
	_cam_look = _cam_look.lerp(look, weight)
	var jolt := Vector3(sin(_time * 61.0), sin(_time * 53.0 + 1.0), 0) * _shake * _shake * 0.35
	_camera.position = _cam_pos + jolt
	_camera.look_at(_cam_look + jolt * 0.5)
	# Spuren vor der gezeigten würden sie verdecken
	for i in players.size():
		if not _gone.has(players[i]):
			spuren[players[i]].node.visible = _view < 0 or i <= _view


func camera() -> Camera3D:
	return _camera


func _in_view(id: int) -> bool:
	return _view < 0 or players[_view] == id


func _on_started(index: int, id: int) -> void:
	if Rules.CONVOY[index]["id"] == "fahrrad" and _in_view(id):
		Sfx.play("fahrradklingel", -9.0, 0.04, self)


func _on_broke(at: Vector3, id: int) -> void:
	if _in_view(id):
		Sfx.play("eis_knackt", -8.0, 0.15, self)
		_dust(at, Color(0.85, 0.72, 0.5), 14)
		_shake = maxf(_shake, 0.35)


func _on_crashed(at: Vector3, id: int) -> void:
	var own := id == local_id()
	if phase != Phase.BUILD:
		spuren[id].character.anim = "crouch"
	if _in_view(id):
		Sfx.play("eis_bricht", -5.0 if own else -11.0, 0.1, self)
		_dust(at, Color(0.8, 0.7, 0.55), 34)
		_shake = 1.0


func _on_splashed(at: Vector3, id: int) -> void:
	if _in_view(id):
		Sfx.play(_land.look.get("splash", "platsch"), -6.0, 0.1, self)
		if map["id"] != "himmel":
			_dust(at, _land.look["foam"], 46, 9.0)


func _on_passed(index: int, id: int) -> void:
	if phase == Phase.BUILD:
		Sfx.play("richtig", -12.0, 0.0, self, 1.0 + index * 0.08)
		return
	if index == Rules.CONVOY.size() - 1:
		spuren[id].character.anim = "cheer"
		if id == local_id():
			Sfx.play("jubel", -5.0, 0.0, self)
	elif _in_view(id):
		Sfx.play("ziel", -12.0, 0.0, self, 1.0 + index * 0.08)


func _on_jumped(_at: Vector3, id: int) -> void:
	if _in_view(id):
		Sfx.play("wusch", -9.0, 0.08, self)


func _on_landed(at: Vector3, index: int, id: int) -> void:
	if _in_view(id):
		Sfx.play("rempler", -13.0 + index * 1.5, 0.06, self)
		_dust(at, Color(0.85, 0.78, 0.65), 12 + index * 4, 3.0)
		_shake = maxf(_shake, 0.25 + index * 0.08)


## Splitter, Staub oder Spritzer an einer Stelle.
func _dust(at: Vector3, color: Color, amount: int, speed := 4.0) -> void:
	var puff := CPUParticles3D.new()
	puff.emitting = false
	puff.one_shot = true
	puff.explosiveness = 0.95
	puff.amount = amount
	puff.lifetime = 1.1
	puff.position = at
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	puff.emission_box_extents = Vector3(0.7, 0.1, 0.9)
	puff.direction = Vector3.UP
	puff.spread = 40.0
	puff.gravity = Vector3(0, -12, 0)
	puff.initial_velocity_min = speed * 0.4
	puff.initial_velocity_max = speed
	puff.scale_amount_min = 0.5
	puff.scale_amount_max = 1.4
	puff.color = color
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.16
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	puff.mesh = mesh
	add_child(puff)
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


# --- Anzeigen der Fahrt ---------------------------------------------------------------------------

func _build_hud() -> void:
	_title = PartyTheme.title(map["name"], 24)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 8
	$HUD.add_child(_title)
	_view_label = PartyTheme.title("", 24, Color.WHITE)
	_view_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_view_label.offset_top = -56
	$HUD.add_child(_view_label)
	_convoy = Hud.Convoy.new()
	$HUD.add_child(_convoy)
	_board = Hud.Board.new()
	_board.visible = false
	$HUD.add_child(_board)


func _update_hud() -> void:
	var screen := get_viewport().get_visible_rect().size
	_convoy.position = Vector2(screen.x - _convoy.size.x - 16.0, 14.0)
	var driving := phase == Phase.DRIVE or phase == Phase.OVER
	_board.visible = driving
	_view_label.visible = driving or not is_participant()
	if not driving:
		return
	_board.position = Vector2(screen.x - _board.size.x - 16.0, 104.0)
	var current := int(maxf(_drive_time, 0.0) / Spur.leg(map))
	_convoy.active = current if current < Rules.CONVOY.size() else -1
	var shown: Spur = spuren[players[_view]] if _view >= 0 else null
	for i in Rules.CONVOY.size():
		_convoy.states[i] = 0 if shown == null else (1 if i < shown.crossed else (2 if shown.down and i == shown.crossed else 0))
	_title.text = "Die Kolonne kommt!" if _drive_time < 0.0 else map["name"]
	if _drive_time < 0.0 and shown and shown.result.get("jump", false):
		_title.text = "Sprungbrücke: keine Garantie!"
	_view_label.text = (tr("Brücke von %s") % get_player_name(players[_view]) if shown else tr("Überblick")) \
			+ "   " + Keybinds.fill(tr("{spectate_prev} / {spectate_next}: wechseln"))
	var rows: Array = []
	for id in players:
		if _gone.has(id):
			continue
		var spur: Spur = spuren[id]
		rows.append({ "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "crossed": spur.crossed,
				"state": 2 if spur.down else 0, "own": id == local_id(), "money": spur.money })
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["crossed"] != b["crossed"]:
			return a["crossed"] > b["crossed"]
		return a["state"] < b["state"] if a["state"] != b["state"] else a["money"] > b["money"])
	_board.rows = rows


func convoy_bar() -> Hud.Convoy:
	return _convoy
