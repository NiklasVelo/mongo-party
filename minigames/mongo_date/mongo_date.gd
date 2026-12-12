extends Minigame
## Mongo-Date: Jeder Spieler hat gleichzeitig sein eigenes Date mit einer seltsamen Gestalt
## (ein Toaster, eine Taube mit Lebenskrise …), jeder mit einer anderen. Im Stil einer Visual
## Novel stellt die Figur QUESTIONS_PER_DATE Fragen mit je vier Antworten. Jede Antwort bringt
## feste Herzen (3 beste, 2 gute, 1 mittlere, 0 Troll-Antwort). Die meisten Herzen gewinnen.
##
## Alle Fragen laufen im Gleichtakt: Frage (ANSWER_TIME), dann Reaktion (REACTION_TIME).
## Welche Figur, welche Fragen und welche Reihenfolge der Antworten jeder bekommt, folgt aus der
## Saat der Runde (dates.gd, make_plan) und ist auf allen Rechnern gleich. Clients schicken nur
## die Nummer der angeklickten Antwort; die Herzen rechnet allein der Server aus.

const DateBook := preload("res://minigames/mongo_date/dates.gd")
const DateFigure := preload("res://minigames/mongo_date/date_figure.gd")
const DateHud := preload("res://minigames/mongo_date/date_hud.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const CmdLine := preload("res://core/cmdline.gd")

const GREETING_TIME := 6.0
const ANSWER_TIME := 15.0
const REACTION_TIME := 6.0
const FAREWELL_TIME := 6.0
## Sind alle fertig, geht es nach so vielen Sekunden weiter.
const HURRY_TIME := 0.8
## Abstand der Tische nebeneinander.
const BOOTH_SPACING := 8.0
## Wo die Figur und der Sessel des Spielers am Tisch stehen.
const DATE_POS := Vector3(0, 0, -1.0)
const CHAIR_POS := Vector3(0, 0, 1.05)
## Kamera über der Schulter der eigenen Figur, Blick auf das Date.
const CAMERA_POS := Vector3(1.05, 1.9, 3.3)
const CAMERA_TARGET := Vector3(0, 1.05, -0.9)
const SILENCE := "… Hallo? Bist du eingeschlafen?"

enum State { WAITING, GREETING, QUESTION, REACTION, FAREWELL, DONE }

@onready var _booths_root: Node3D = $Booths
@onready var _camera: Camera3D = $Camera
@onready var _hud_layer: CanvasLayer = $HUD

var _hud: Control
var _state := State.WAITING
## Peer-ID -> Plan (siehe DateBook.make_plan)
var _plan: Dictionary = {}
## Peer-ID -> { "root", "figure", "character", "status" }
var _booths: Dictionary = {}
## Peer-ID -> gesammelte Herzen (Server: maßgeblich, Clients: zuletzt gemeldet)
var _hearts: Dictionary = {}
## Noch verbunden und dabei.
var _active: Array[int] = []
## Nummer der aktuellen Frage (ab 0).
var _number := -1
var _time_left := 0.0
var _time_total := 0.0
## Wessen Date gerade zu sehen ist (eigenes; Zuschauer: das des Führenden).
var _view_id := -1
var _own_choice := -1
var _answered: Array[int] = []
## Letzte Auflösung (Peer-ID -> angeklickte Antwort / Herzen der Frage).
var _last_choices: Dictionary = {}
var _last_points: Dictionary = {}
var _winners: Array = []

# Nur Server
var _timer := 0.0
var _choices: Dictionary = {} # Peer-ID -> angezeigte Antwort (0-3)

# Nur Testbots
var _bot_timer := -1.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_plan = DateBook.make_plan(p_players, GameManager.round_seed)
	_active = p_players.duplicate()
	for id in p_players:
		_hearts[id] = 0
	_hud = DateHud.new()
	_hud_layer.add_child(_hud)
	_hud.choice_made.connect(_choose)
	_hud.visible = false # erst nach dem Countdown, sonst liegt es über dem Intro
	_build_booths()
	_view_id = local_id() if is_participant() else _leader()
	_place_camera()
	_update_scores()


func start() -> void:
	_hud.visible = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_on_greeting()
	if is_server():
		_timer = GREETING_TIME


func on_player_left(id: int) -> void:
	_active.erase(id)
	_choices.erase(id)
	_on_player_left(id)
	rpc_clients(&"_rpc_player_left", id)
	if _state == State.QUESTION:
		_hurry_if_all_answered()


func force_finish() -> void:
	finish(make_ranking(_hearts))


func _process(delta: float) -> void:
	if _hud == null: # vor setup()
		return
	if _state == State.QUESTION:
		_time_left = maxf(0.0, _time_left - delta)
		if _active.has(local_id()) and _own_choice < 0:
			Sfx.countdown(_time_left + delta, _time_left, self)
		_bot_tick(delta)
	elif _state != State.DONE:
		_time_left = maxf(0.0, _time_left - delta)
	_hud.set_time(_time_left, _time_total if _state == State.QUESTION else 0.0)
	if not is_participant() and _view_id >= 0:
		show_spectating(_view_id)
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE:
		_timer -= delta
		if _timer <= 0.0:
			_server_next_step()


# --- Server: Ablauf ----------------------------------------------------------------

func _server_next_step() -> void:
	match _state:
		State.GREETING:
			_ask(0)
		State.QUESTION:
			_reveal()
		State.REACTION:
			if _number + 1 < DateBook.QUESTIONS_PER_DATE:
				_ask(_number + 1)
			else:
				_farewell()
		State.FAREWELL:
			_state = State.DONE
			finish(make_ranking(_hearts))


func _ask(number: int) -> void:
	_choices.clear()
	_timer = ANSWER_TIME
	_on_question(number)
	rpc_clients(&"_rpc_question", number)


## Client -> Server: angeklickte Antwort (0-3) zur Frage number.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_choose(number: int, shown: int) -> void:
	if not is_server():
		return
	_server_choose(get_sender_id(), number, shown)


func _server_choose(id: int, number: int, shown: int) -> void:
	if _state != State.QUESTION or number != _number or not _active.has(id) or _choices.has(id) \
			or shown < 0 or shown > 3:
		return
	_choices[id] = shown
	_on_answered(id)
	rpc_clients(&"_rpc_answered", id)
	_hurry_if_all_answered()


func _hurry_if_all_answered() -> void:
	for id in _active:
		if not _choices.has(id):
			return
	_timer = minf(_timer, HURRY_TIME)


func _reveal() -> void:
	var points := {}
	for id in _active:
		var gained := DateBook.points_for(_plan[id], _number, _choices[id]) if _choices.has(id) else 0
		points[id] = gained
		_hearts[id] += gained
	var result := { "number": _number, "choices": _choices.duplicate(), "points": points, "hearts": _hearts.duplicate() }
	_timer = REACTION_TIME
	_on_reveal(result)
	rpc_clients(&"_rpc_reveal", result)


func _farewell() -> void:
	var best := -1
	for id in _active:
		best = maxi(best, _hearts[id])
	var winners: Array = _active.filter(func(id: int) -> bool: return _hearts[id] == best)
	var names: Array = winners.map(get_player_name)
	var text := ""
	if names.size() == 1:
		text = "%s hat das beste Date!" % names[0]
	elif names.size() > 1:
		text = "%s hatten die besten Dates!" % " & ".join(names)
	_timer = FAREWELL_TIME
	_on_farewell(text, winners, _hearts.duplicate())
	rpc_clients(&"_rpc_farewell", text, winners, _hearts.duplicate())


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_question(number: int) -> void:
	_on_question(number)


@rpc("authority", "call_remote", "reliable")
func _rpc_answered(id: int) -> void:
	_on_answered(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_reveal(result: Dictionary) -> void:
	_on_reveal(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_farewell(text: String, winners: Array, hearts: Dictionary) -> void:
	_on_farewell(text, winners, hearts)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_active.erase(id)
	_on_player_left(id)


func _on_greeting() -> void:
	_state = State.GREETING
	_time_left = GREETING_TIME
	_show_view()
	Sfx.play("frage", -12.0, 0.0, self)


func _on_question(number: int) -> void:
	_state = State.QUESTION
	_number = number
	_time_left = ANSWER_TIME
	_time_total = ANSWER_TIME
	_own_choice = -1
	_answered.clear()
	_last_choices.clear()
	_last_points.clear()
	for id: int in _booths:
		var booth: Dictionary = _booths[id]
		booth["figure"].calm()
		if booth["character"].anim != "fall":
			booth["character"].anim = "sit"
		_set_status(id, "…")
	_show_view()
	Sfx.play("frage", -14.0, 0.0, self)
	if _active.has(local_id()) and CmdLine.has_flag("bot"):
		_bot_timer = randf_range(1.5, 5.0)


func _on_answered(id: int) -> void:
	if not _answered.has(id):
		_answered.append(id)
	if id != local_id():
		Sfx.play("antwort", -22.0, 0.0, self)
	_set_status(id, "fertig")


func _on_reveal(result: Dictionary) -> void:
	_state = State.REACTION
	_bot_timer = -1.0
	_time_left = REACTION_TIME
	_last_choices = result["choices"]
	_last_points = result["points"]
	_hearts = result["hearts"]
	for id: int in _last_points:
		if not _booths.has(id):
			continue
		var gained: int = _last_points[id]
		var booth: Dictionary = _booths[id]
		booth["figure"].react(gained)
		booth["character"].anim = "cheer" if gained >= 3 else "sit"
		_set_status(id, "+%d ♥" % gained)
	if _last_points.has(local_id()):
		var own: int = _last_points[local_id()]
		if _last_choices.has(local_id()):
			NetworkManager.log_info("Mongo-Date: Antwort auf Frage %d: +%d Herzen" % [_number + 1, own])
		Sfx.play("richtig" if own >= 2 else "falsch", -11.0 if own >= 2 else -18.0, 0.0, self)
	if not is_participant():
		_view_id = _leader()
		_place_camera()
	_update_scores()
	_show_view()


func _on_farewell(text: String, winners: Array, hearts: Dictionary) -> void:
	_state = State.FAREWELL
	_bot_timer = -1.0
	_time_left = FAREWELL_TIME
	_hearts = hearts
	_winners = winners
	for id: int in _booths:
		var booth: Dictionary = _booths[id]
		var won := winners.has(id)
		booth["figure"].react(3 if won else 1)
		if booth["character"].anim != "fall":
			booth["character"].anim = "cheer" if won else "sit"
		_set_status(id, "♥ %d" % _hearts.get(id, 0))
	if not is_participant():
		_view_id = _leader()
		_place_camera()
	_update_scores()
	_show_view()
	_hud.show_big(text)
	Sfx.play("gong", -10.0, 0.0, self)


func _on_player_left(id: int) -> void:
	_answered.erase(id)
	if _booths.has(id):
		var booth: Dictionary = _booths[id]
		booth["character"].anim = "fall"
		_set_status(id, "weg")
	if id == _view_id and not is_participant():
		_view_id = _leader()
		_place_camera()
		_show_view()
	_update_scores()


# --- Antworten (lokal) -------------------------------------------------------------

func _choose(index: int) -> void:
	if _state != State.QUESTION or _own_choice >= 0 or not _active.has(local_id()) or index < 0 or index > 3:
		return
	_own_choice = index
	_hud.mark_chosen(index)
	Sfx.play("einloggen", -12.0, 0.0, self)
	rpc_server(&"_rpc_choose", _number, index)


## Nur Testbots (--bot): nach kurzer Zeit irgendeine Antwort.
func _bot_tick(delta: float) -> void:
	if _bot_timer < 0.0:
		return
	_bot_timer -= delta
	if _bot_timer < 0.0:
		_choose(randi() % 4)


# --- Darstellung -------------------------------------------------------------------

## Zeigt im Textfeld, was beim gerade sichtbaren Date passiert.
func _show_view() -> void:
	if not _plan.has(_view_id):
		_hud.set_speaker("", "", Color.WHITE)
		_hud.show_line("Alle Dates sind vorbei.")
		return
	var entry: Dictionary = _plan[_view_id]
	var date: Dictionary = DateBook.get_date(entry["date"])
	var own := _view_id == local_id()
	_hud.set_speaker(date["name"], date["title"], Color.html(date["color"]))
	var whose := "Dein Date" if own else "Date von %s" % get_player_name(_view_id)
	match _state:
		State.GREETING, State.WAITING:
			_hud.set_info("%s mit %s" % [whose, date["name"]])
			_hud.show_line(date["greeting"], "" if own else "Du schaust zu.")
		State.QUESTION:
			_hud.set_info("%s · Frage %d von %d" % [whose, _number + 1, DateBook.QUESTIONS_PER_DATE])
			var answers: Array = []
			for k in 4:
				answers.append(DateBook.shown_answer(entry, _number, k)[0])
			var note := "Klick die Antwort an, die ihr am besten gefällt." if own else "Du schaust zu."
			_hud.show_question(entry["questions"][_number]["q"], answers, own and _active.has(local_id()), note)
			if own and _own_choice >= 0:
				_hud.mark_chosen(_own_choice)
		State.REACTION:
			_hud.set_info("%s · Frage %d von %d" % [whose, _number + 1, DateBook.QUESTIONS_PER_DATE])
			if _last_choices.has(_view_id):
				var shown: int = _last_choices[_view_id]
				var answer := DateBook.shown_answer(entry, _number, shown)
				_hud.show_reaction(answer[2], int(_last_points.get(_view_id, 0)), shown)
			elif _last_points.has(_view_id):
				_hud.show_reaction(SILENCE, 0, -1)
			else:
				_hud.show_line("…")
		State.FAREWELL, State.DONE:
			var hearts: int = _hearts.get(_view_id, 0)
			_hud.set_info("%s · %d ♥" % [whose, hearts])
			var won := _winners.has(_view_id)
			_hud.show_line(DateBook.farewell(date, hearts), "%d Herzen%s" % [hearts, " – bestes Date!" if won else ""],
					Color(1.0, 0.85, 0.4) if won else Color(1.0, 0.75, 0.85))


func _update_scores() -> void:
	var ids: Array = _plan.keys()
	ids.sort_custom(func(a: int, b: int) -> bool:
		return _hearts.get(a, 0) > _hearts.get(b, 0) or (_hearts.get(a, 0) == _hearts.get(b, 0) and a < b))
	var lines: Array[String] = ["Herzen"]
	for id: int in ids:
		var mark := "> " if id == local_id() else "   "
		var gone := "" if _active.has(id) else "  (weg)"
		lines.append("%s♥ %2d  %s%s" % [mark, _hearts.get(id, 0), get_player_name(id), gone])
	_hud.set_scores("\n".join(lines))


## Wer die meisten Herzen hat (bei Gleichstand die kleinste ID); -1, wenn keiner mehr da ist.
func _leader() -> int:
	var best := -1
	var ids: Array = _active.duplicate()
	if ids.is_empty():
		ids = _plan.keys()
	ids.sort()
	for id: int in ids:
		if best < 0 or _hearts.get(id, 0) > _hearts.get(best, 0):
			best = id
	return best


func _place_camera() -> void:
	if not _booths.has(_view_id):
		return
	var origin: Vector3 = _booths[_view_id]["root"].position
	_camera.position = origin + CAMERA_POS
	_camera.look_at(origin + CAMERA_TARGET)


func _set_status(id: int, text: String) -> void:
	if _booths.has(id):
		_booths[id]["status"].text = text


## Für jeden Spieler ein Tisch: Teppich, Tisch mit Kerze, Sessel mit seiner Figur, gegenüber das
## Date vor einem Paravent. Die Tische stehen nebeneinander, Pflanzen trennen sie.
func _build_booths() -> void:
	var ids: Array = _plan.keys()
	ids.sort()
	var count := ids.size()
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(count * BOOTH_SPACING + 12.0, 0.2, 16.0)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	floor_node.material_override = SurfaceMaterial.make(Color(0.45, 0.28, 0.2), SurfaceMaterial.Kind.WOOD)
	floor_node.position = Vector3(0, -0.1, 0)
	_booths_root.add_child(floor_node)
	for i in count:
		var id: int = ids[i]
		var root := Node3D.new()
		root.position = Vector3((i - (count - 1) / 2.0) * BOOTH_SPACING, 0, 0)
		_booths_root.add_child(root)
		_build_booth(root, id)
		if i < count - 1:
			_add_plant(root, Vector3(BOOTH_SPACING / 2.0, 0, -0.8))
	if count > 0:
		_add_plant(_booths[ids[0]]["root"], Vector3(-BOOTH_SPACING / 2.0, 0, -0.8))
		_add_plant(_booths[ids[-1]]["root"], Vector3(BOOTH_SPACING / 2.0, 0, -0.8))


func _build_booth(root: Node3D, id: int) -> void:
	var entry: Dictionary = _plan[id]
	var date: Dictionary = DateBook.get_date(entry["date"])
	var date_color := Color.html(date["color"])

	_add_mesh(root, _cylinder(3.8, 0.02), Vector3(0, 0.01, 0), _plain(Color(0.55, 0.16, 0.3)))
	_add_mesh(root, _cylinder(3.2, 0.025), Vector3(0, 0.015, 0), _plain(Color(0.75, 0.3, 0.45)))
	# Tisch mit Tischdecke, Kerze und Rose
	_add_mesh(root, _cylinder(1.15, 0.05), Vector3(0, 0.75, 0), _plain(Color(0.96, 0.94, 0.92)))
	_add_mesh(root, _cylinder(1.2, 0.12), Vector3(0, 0.69, 0), _plain(Color(0.9, 0.35, 0.5)))
	_add_mesh(root, _cylinder(0.12, 0.7), Vector3(0, 0.35, 0), SurfaceMaterial.make(Color(0.3, 0.2, 0.16), SurfaceMaterial.Kind.WOOD))
	_add_mesh(root, _cylinder(0.6, 0.04), Vector3(0, 0.02, 0), SurfaceMaterial.make(Color(0.3, 0.2, 0.16), SurfaceMaterial.Kind.WOOD))
	_add_mesh(root, _cylinder(0.07, 0.2), Vector3(0.22, 0.88, 0.05), _plain(Color(0.98, 0.95, 0.85)))
	_add_mesh(root, _sphere(0.06, 0.1), Vector3(0.22, 1.02, 0.05), _glow(Color(1.0, 0.7, 0.3), 3.0))
	_add_mesh(root, _cylinder(0.015, 0.3), Vector3(-0.25, 0.92, -0.05), _plain(Color(0.2, 0.5, 0.2)))
	_add_mesh(root, _sphere(0.09, 0.09), Vector3(-0.25, 1.08, -0.05), _plain(Color(0.85, 0.1, 0.2)))
	var candle_light := OmniLight3D.new()
	candle_light.position = Vector3(0.22, 1.2, 0.3)
	candle_light.light_color = Color(1.0, 0.75, 0.5)
	candle_light.light_energy = 1.3
	candle_light.omni_range = 4.5
	root.add_child(candle_light)
	# Paravent hinter dem Date, oben eine Lichterkette
	for k in 3:
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.45, 2.4, 0.06)
		panel.mesh = box
		panel.material_override = _plain(Color(0.98, 0.78, 0.84) if k == 1 else Color(0.93, 0.68, 0.76))
		panel.position = Vector3((k - 1) * 1.4, 1.2, -2.35 + (0.25 if k != 1 else 0.0))
		panel.rotation.y = (k - 1) * -0.35
		root.add_child(panel)
	for k in 7:
		var x := -1.9 + k * 0.63
		_add_mesh(root, _sphere(0.05, 0.05), Vector3(x, 2.45 - 0.08 * sin(k * 0.9) , -2.2),
				_glow(Color(1.0, 0.85, 0.5) if k % 2 == 0 else Color(1.0, 0.5, 0.7), 2.5))
	# Sessel und Figur des Spielers
	var chair: Armchair = ArmchairScene.instantiate()
	chair.position = CHAIR_POS
	root.add_child(chair)
	chair.set_colors(Color(0.35, 0.12, 0.2), NetworkManager.get_player_color(id).lightened(0.15))
	var character: Character = CharacterScene.instantiate()
	character.position = CHAIR_POS + Armchair.SIT_OFFSET
	root.add_child(character)
	character.setup_for_player(id)
	character.anim = "sit"
	# Das Date
	var figure: Node3D = DateFigure.new()
	figure.position = DATE_POS
	root.add_child(figure)
	figure.build(date["figure"])
	var top: float = figure.top_height(date["figure"])
	var name_tag := Label3D.new()
	name_tag.text = date["name"]
	name_tag.modulate = date_color.lightened(0.15)
	name_tag.position = DATE_POS + Vector3(0, top + 0.28, 0)
	_style_tag(name_tag, 40)
	root.add_child(name_tag)
	var status := Label3D.new()
	status.text = ""
	status.modulate = Color(1.0, 0.6, 0.75)
	status.position = DATE_POS + Vector3(0, top + 0.55, 0)
	_style_tag(status, 46)
	root.add_child(status)
	_booths[id] = { "root": root, "figure": figure, "character": character, "status": status, "name_tag": name_tag }


func _add_plant(root: Node3D, pos: Vector3) -> void:
	_add_mesh(root, _cylinder(0.6, 0.6), pos + Vector3(0, 0.3, 0), SurfaceMaterial.make(Color(0.75, 0.42, 0.28), SurfaceMaterial.Kind.PLASTER))
	var leaves := SurfaceMaterial.make(Color(0.25, 0.55, 0.3), SurfaceMaterial.Kind.FOLIAGE)
	_add_mesh(root, _sphere(1.1, 1.3), pos + Vector3(0, 1.2, 0), leaves)
	_add_mesh(root, _sphere(0.8, 0.9), pos + Vector3(0.1, 2.0, 0.05), leaves)


func _style_tag(label: Label3D, size: int) -> void:
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0008
	label.font_size = size
	label.outline_size = 12
	label.outline_modulate = Color(0.15, 0.02, 0.08)


func _add_mesh(root: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	root.add_child(node)
	return node


func _cylinder(diameter: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = diameter / 2.0
	mesh.bottom_radius = diameter / 2.0
	mesh.height = height
	mesh.radial_segments = 28
	return mesh


func _sphere(diameter: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = diameter / 2.0
	mesh.height = height
	return mesh


static var _plain_cache: Dictionary = {}


func _plain(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _plain_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.8
		_plain_cache[key] = mat
	return _plain_cache[key]


## Leuchtendes Material, Emission nur beim Anlegen (keine neue Shader-Variante zur Laufzeit).
func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), energy]
	if not _plain_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
		_plain_cache[key] = mat
	return _plain_cache[key]
