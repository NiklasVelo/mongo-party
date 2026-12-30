extends Node
## Bauen in „Brückenbauer“ (nur auf dem eigenen Rechner): Ziehen von Punkt zu Punkt, Abreißen, Probefahrt, dazu die
## Hilfslinien über dem Bild und die Anzeigen der Bauzeit. Nach jeder Änderung rechnet die Statik im Hintergrund,
## danach sind die Teile nach Belastung gefärbt und die Fahrzeuge oben rechts abgehakt.
## Den fertigen Bauplan prüft der Server (brueckenbauer.gd, server_plan).
## Im Team-Modus bauen mehrere an einem Plan: Jede eigene Änderung ist sofort zu sehen und geht an den Server. Was er zurückschickt,
## gilt (_agreed); die eigenen, noch unbeantworteten Änderungen liegen darüber (_waiting). Dazu sieht man, wo die anderen gerade sind.

const Rules := preload("res://minigames/brueckenbauer/bruecken_rules.gd")
const Statik := preload("res://minigames/brueckenbauer/bruecken_statik.gd")
const Look := preload("res://minigames/brueckenbauer/bruecken_look.gd")
const Hud := preload("res://minigames/brueckenbauer/bruecken_hud.gd")
const CmdLine := preload("res://core/cmdline.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const BotLevel := preload("res://core/bot_level.gd")

const SNAP := 0.8 # so nah (m) muss die Maus an einem Punkt sein
const SEND_EVERY := 0.5
const TEST_SPEED := 1.5
const PAD_SPEED := 900.0 # voll ausgelenkter Stick: Bildpunkte je Sekunde
const POINT_EVERY := 0.12 # so oft (s) geht der eigene Zeiger ans Team
const MATE_TIME := 4.0 # so lange (s) bleibt der Zeiger eines anderen ohne Nachricht stehen
const NONE := Vector2i(-999, -999)

var _game # brueckenbauer.gd
var _spur # bruecken_spur.gd
var _map: Dictionary
var _plan := PackedInt32Array()
var _kind: int = Rules.Kind.ROAD
var _from := NONE # Punkt, an dem der Zug begann
var _pieces: Array = [] # Vorschau: [[a, b, Problem], …]
var _pieces_cost := 0
var _mouse := Vector2.ZERO # Stelle unter der Maus in Metern
var _pad_at := Vector2(-1, -1) # Zeiger am Controller (Bildpunkte)
var _hover := NONE
var _erasing := false
var _job := Statik.Job.new()
var _job_plan := PackedInt32Array()
var _job_running := false
var _checked: Dictionary = {} # letztes Ergebnis zum jetzigen Bauplan
var _test_time := -1.0 # >= 0: Probefahrt läuft
var _dirty := false
var _send_in := 0.0
var _closed := false
var _team := false # mehrere Spieler oder ein Einzelner im Team-Modus
var _agreed := PackedInt32Array() # Bauplan des Servers
var _waiting: Array = [] # eigene Änderungen ohne Antwort: [[Nummer, Änderung], …]
var _edit_number := 0
var _mates: Dictionary = {} # Mitspieler -> { "at", "shown", "from", "kind", "seen" }
var _point_in := 0.0
var _time := 0.0
var _message := ""
var _message_until := 0.0

var _overlay := Control.new()
var _money := Hud.Money.new()
var _tools := Hud.Tools.new()
var _test_button := Button.new()
var _clock: Label
var _cursor: Label
var _hint: Label
var _bot_parts: Array = []
var _bot_in := 1.5
var _bot_at := Vector2.INF # sein Zeiger fürs Team
var _rng := RandomNumberGenerator.new()


func setup(game: Node, spur, hud: CanvasLayer) -> void:
	_game = game
	_spur = spur
	_map = game.map
	_team = game.is_team_mode()
	_rng.randomize()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	hud.add_child(_overlay)
	hud.move_child(_overlay, 0)
	_money.total = _map["budget"]
	_money.left = _map["budget"]
	if _team:
		_money.label = "Geld eures Teams" if game.members(spur.id).size() > 1 else "Geld deines Teams" # loc
	hud.add_child(_money)
	_clock = PartyTheme.title("", 54, Color.WHITE)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_clock.offset_top = 34
	hud.add_child(_clock)
	_tools.termites = game.termites()
	_tools.picked.connect(_pick)
	hud.add_child(_tools)
	_test_button.text = "Probefahrt"
	_test_button.focus_mode = Control.FOCUS_NONE
	_test_button.custom_minimum_size = Vector2(178, 62)
	_test_button.add_theme_font_override("font", PartyTheme.TitleFont)
	_test_button.add_theme_font_size_override("font_size", 24)
	_test_button.pressed.connect(toggle_test)
	PartyTheme.glow(_test_button, PartyTheme.GOLD, 0.45, 10.0)
	hud.add_child(_test_button)
	_hint = PartyTheme.text("", 15)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -30
	hud.add_child(_hint)
	_cursor = PartyTheme.text("", 17, Color.WHITE)
	hud.add_child(_cursor)
	if CmdLine.has_flag("bot"):
		var plan := Rules.bot_plan(_map, _bot_level(), game.termites())
		for i in Rules.count(plan):
			_bot_parts.append(Rules.part(plan, i))


## Bauzeit vorbei: Anzeigen weg, letzten Stand schicken.
func close() -> void:
	_closed = true
	_job.wait()
	for node: Control in [_overlay, _money, _tools, _test_button, _clock, _cursor, _hint]:
		node.visible = false


func _exit_tree() -> void:
	_job.wait()


# --- Eingaben -------------------------------------------------------------------------------

func input(event: InputEvent) -> void:
	if _closed or _game.time_left <= 0.0 or _game.help.is_card_open():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_pick(posmod(_kind + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 4))
	elif event.is_action_pressed("spectate_next") or event.is_action_pressed("spectate_prev"):
		_pick(posmod(_kind + (1 if event.is_action_pressed("spectate_next") else -1), 4))
	elif event.is_action_pressed("reload"):
		toggle_test()
	elif event.is_action_pressed("primary"):
		_stop_test()
		_find_mouse()
		_from = _hover
		if _from == NONE:
			_say(tr("Beginne an einem Anker oder einem Ende deiner Brücke"))
	elif event.is_action_released("primary"):
		_find_mouse()
		_place()
	elif event.is_action_pressed("aim"):
		_stop_test()
		_from = NONE
		_erasing = true
	elif event.is_action_released("aim"):
		_erasing = false


## Zeiger im Bild: die Maus oder, wenn der Controller gilt, ein eigener, den beide Sticks bewegen.
func _pointer() -> Vector2:
	return _pad_at if MenuPad.pad() >= 0 else get_viewport().get_mouse_position()


func _move_pointer(delta: float) -> void:
	var pad := MenuPad.pad()
	if pad < 0:
		return
	if _pad_at.x < 0.0:
		_pad_at = _screen(Rules.world(Rules.start_point()))
	if GameManager.local_menu_open:
		return
	var stick := PadPlay.stick_of(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) if not MenuPad.stick_spent() else Vector2.ZERO
	stick = (stick + PadPlay.stick_of(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)).limit_length(1.0)
	_pad_at = (_pad_at + stick * stick.length() * PAD_SPEED * delta).clamp(Vector2.ZERO, get_viewport().get_visible_rect().size)


func _pick(kind: int) -> void:
	_kind = kind
	_tools.selected = kind


func toggle_test() -> void:
	if _test_time >= 0.0:
		_stop_test()
	elif Rules.count(_plan) > 0 and not _closed and _game.time_left > 0.0:
		_from = NONE
		if _checked.is_empty():
			_job.wait()
			_checked = Statik.new().run(_map, _plan, _game.termites())
		_spur.result = _checked
		_spur.reset()
		_test_time = 0.0
		Sfx.play("kart_gas", -14.0, 0.0, self, 0.8)


func _stop_test() -> void:
	if _test_time < 0.0:
		return
	_test_time = -1.0
	if _spur.plan != _plan: # während der Probefahrt hat jemand weitergebaut
		_spur.set_plan(_plan, true)
	_spur.reset()
	_show_stress()


func _say(text: String) -> void:
	_message = text
	_message_until = _time + 1.6


# --- Ändern -----------------------------------------------------------------------------------

func _place() -> void:
	if _from == NONE:
		return
	_plan_pieces()
	var pieces := _pieces
	var price := _pieces_cost
	_from = NONE
	_pieces = []
	if pieces.is_empty():
		return
	for piece: Array in pieces:
		if piece[2] != "":
			var why := tr(piece[2])
			_say(why[0].to_upper() + why.substr(1))
			Sfx.play("falsch", -14.0, 0.0, self)
			return
	if price > _left():
		_say(tr("Zu wenig Geld"))
		Sfx.play("falsch", -14.0, 0.0, self)
		return
	var next := _plan
	var edit := PackedInt32Array([Rules.ADD])
	for piece: Array in pieces:
		next = Rules.with(next, _kind, piece[0], piece[1])
		edit.append_array(PackedInt32Array([_kind, piece[0].x, piece[0].y, piece[1].x, piece[1].y]))
	if Rules.count(next) > Rules.MAX_PARTS:
		_say(tr("Mehr Teile gehen nicht"))
		return
	_change(next, edit)
	Sfx.play("landung", -9.0, 0.12, self)


## Eigene Änderung: next ist der neue Bauplan, edit im Team-Modus dasselbe als Änderung (Rules.edited).
func _change(next: PackedInt32Array, edit := PackedInt32Array()) -> void:
	_show_plan(next, _game.local_id())
	if _team:
		_edit_number += 1
		_waiting.append([_edit_number, edit])
		_game.rpc_server(&"_rpc_edit", _edit_number, edit)
	else:
		_dirty = true


## by baut: seine Figur schlägt zu. Während der eigenen Probefahrt bleibt die Brücke stehen, wie sie ist (siehe _stop_test).
func _show_plan(next: PackedInt32Array, by: int) -> void:
	_plan = next
	_checked = {}
	if _spur.characters.has(by):
		_spur.characters[by].strike()
	if not _team or _test_time < 0.0:
		_spur.set_plan(_plan, true)


# --- Team ---------------------------------------------------------------------------------------

## Der Server hat eine Änderung von by verarbeitet (number zählt dessen Änderungen) und schickt den ganzen Bauplan.
func receive(plan: PackedInt32Array, by: int, number: int) -> void:
	if _closed:
		return
	_agreed = plan
	if by == _game.local_id():
		while not _waiting.is_empty() and _waiting[0][0] <= number:
			var edit: PackedInt32Array = _waiting.pop_front()[1]
			if edit[0] == Rules.ADD and not _has_parts(plan, edit.slice(1)):
				_reject()
	var next := plan
	for entry: Array in _waiting:
		next = Rules.edited(_map, next, entry[1], _game.termites())
	if next == _plan:
		return
	_show_plan(next, by)
	if by != _game.local_id():
		Sfx.play("landung", -17.0, 0.12, self)
	if _from != NONE and not Rules.joints(_map, _plan).has(_from): # das Stück, an dem man zieht, hat jemand abgerissen
		_from = NONE
		_pieces = []


static func _has_parts(plan: PackedInt32Array, parts: PackedInt32Array) -> bool:
	return range(Rules.count(parts)).all(func(i: int) -> bool:
		var p := Rules.part(parts, i)
		var at := Rules.find(plan, p[1], p[2])
		return at >= 0 and Rules.part(plan, at)[0] == p[0])


## Der Server hat ein eigenes Teil nicht genommen: Jemand anderes war mit dem Geld schneller.
func _reject() -> void:
	_say(tr("Zu wenig Geld"))
	Sfx.play("falsch", -14.0, 0.0, self)


func show_mate(id: int, at: Vector2, from: Vector2i, kind: int) -> void:
	if _closed:
		return
	if not _mates.has(id) or _time - _mates[id]["seen"] > MATE_TIME:
		_mates[id] = { "shown": at }
	_mates[id].merge({ "at": at, "from": from, "kind": kind, "seen": _time }, true)


func forget_mate(id: int) -> void:
	_mates.erase(id)


func _share_pointer(delta: float) -> void:
	if not _team or _game.members(_spur.id).size() < 2:
		return
	for mate: Dictionary in _mates.values():
		mate["shown"] = mate["shown"].lerp(mate["at"], 1.0 - exp(-14.0 * delta))
	_point_in -= delta
	if _point_in <= 0.0:
		_point_in = POINT_EVERY
		_game.rpc_server(&"_rpc_pointer", _mouse if _bot_at == Vector2.INF else _bot_at, _from, _kind)


## Zeiger der anderen: Punkt in Spielerfarbe mit Namen, beim Ziehen dazu die Linie.
func _draw_mates() -> void:
	for id: int in _mates:
		var mate: Dictionary = _mates[id]
		var fade := clampf(MATE_TIME - (_time - float(mate["seen"])), 0.0, 1.0)
		if fade <= 0.0:
			continue
		var at := _screen(mate["shown"])
		var color := Color(NetworkManager.get_player_color(id).lightened(0.15), fade)
		if mate["from"] != NONE:
			_overlay.draw_line(_screen(Rules.world(mate["from"])), at, Color(PartyTheme.INK, 0.5 * fade), 9.0, true)
			_overlay.draw_line(_screen(Rules.world(mate["from"])), at, Color(Look.COLORS[mate["kind"]].lightened(0.35), 0.8 * fade), 5.0, true)
		_overlay.draw_circle(at, 7.5, Color(PartyTheme.INK, fade))
		_overlay.draw_circle(at, 5.5, color)
		var label: String = _game.get_player_name(id)
		_overlay.draw_string_outline(ThemeDB.fallback_font, at + Vector2(12, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(PartyTheme.INK, fade))
		_overlay.draw_string(ThemeDB.fallback_font, at + Vector2(12, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color.lightened(0.3))


func _left() -> int:
	return _map["budget"] - Rules.cost(_plan, _game.termites())


## Den Zug von _from zur Maus in Bauteile zerlegen, mit Preis und Problemen.
func _plan_pieces() -> void:
	_pieces = []
	_pieces_cost = 0
	if _from == NONE:
		return
	var to := _hover if _hover != NONE else Rules.nearest(_mouse)
	if to == _from:
		return
	var after := _plan
	for piece: Array in Rules.chain(_kind, _from, to):
		_pieces.append([piece[0], piece[1], Rules.problem(_map, _kind, piece[0], piece[1])])
		after = Rules.with(after, _kind, piece[0], piece[1])
	_pieces_cost = Rules.cost(after, _game.termites()) - Rules.cost(_plan, _game.termites())


## Stelle unter der Maus auf der Vorderseite der Brücke und der nächste vorhandene Punkt.
func _find_mouse() -> void:
	var camera: Camera3D = _game.camera()
	var screen := _pointer()
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var z: float = _spur.node.position.z + Look.SIDE_Z
	if absf(dir.z) < 0.001:
		return
	var at := origin + dir * ((z - origin.z) / dir.z)
	_mouse = Vector2(at.x, at.y)
	_hover = NONE
	var best := SNAP
	for p in Rules.joints(_map, _plan):
		var d := Rules.world(p).distance_to(_mouse)
		if d < best:
			best = d
			_hover = p


func _erase() -> void:
	var best := -1
	var nearest := 0.38
	for i in Rules.count(_plan):
		var p := Rules.part(_plan, i)
		var close := Geometry2D.get_closest_point_to_segment(_mouse, Rules.world(p[1]), Rules.world(p[2]))
		if close.distance_to(_mouse) < nearest:
			nearest = close.distance_to(_mouse)
			best = i
	if best >= 0:
		var gone := PackedInt32Array([Rules.REMOVE])
		gone.append_array(_plan.slice(best * Rules.FIELDS, (best + 1) * Rules.FIELDS))
		_change(Rules.without(_plan, best), gone)
		Sfx.play("schieben", -13.0, 0.1, self)


# --- Laufend ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _closed:
		return
	_time += delta
	if _game.phase == _game.Phase.BUILD and _game.time_left > 0.0:
		_move_pointer(delta)
		_find_mouse()
		if _erasing:
			_erase()
		_plan_pieces()
		_bot(delta)
		_share_pointer(delta)
	else:
		_from = NONE
		_pieces = []
	_send(delta)
	_check()
	if _test_time >= 0.0:
		_test_time += delta * TEST_SPEED
		_spur.animate(_test_time)
		if _test_time > _spur.duration() + 0.6:
			_stop_test()
	_overlay.queue_redraw()
	_update_hud()


func _send(delta: float) -> void:
	_send_in -= delta
	# Kurz vor Schluss sofort, sonst gebündelt
	if _dirty and (_send_in <= 0.0 or _game.time_left < 0.4) and _game.phase == _game.Phase.BUILD:
		_dirty = false
		_send_in = SEND_EVERY
		_game.rpc_server(&"_rpc_plan", _plan)


func _check() -> void:
	if _job_running and _job.done():
		_job_running = false
		if _job_plan == _plan:
			_checked = _job.result
			if _test_time < 0.0:
				_show_stress()
	if not _job_running and _checked.is_empty() and Rules.count(_plan) > 0:
		_job_plan = _plan.duplicate()
		_job_running = true
		_job.start(_map, _job_plan, _game.termites())


## Farben: größte Belastung unter dem Fahrzeug, an dem es scheitert (oder dem letzten).
func _show_stress() -> void:
	if _checked.is_empty():
		_spur.bridge.tint(PackedFloat32Array())
		return
	var shown := PackedFloat32Array()
	shown.resize(Rules.count(_plan))
	var runs: Array = _checked["runs"]
	if not runs.is_empty():
		for sample: Dictionary in runs[-1]["samples"]:
			var stress: PackedFloat32Array = sample["stress"]
			for i in shown.size():
				shown[i] = maxf(shown[i], stress[i])
		for entry: Array in runs[-1]["breaks"]:
			shown[entry[1]] = 2.0
	for i: int in _checked["broken_first"]:
		shown[i] = 2.0
	_spur.bridge.tint(shown)


func _update_hud() -> void:
	var screen := get_viewport().get_visible_rect().size
	# Das Geld steht unten neben den Baustoffen: Oben links läge es auf den meisten Karten über der eigenen Figur und ihrem Namen
	_money.position = Vector2(16.0, screen.y - _money.size.y - 36.0)
	_tools.position = Vector2(maxf((screen.x - _tools.size.x) / 2.0 - 96.0, _money.position.x + _money.size.x + 18.0), screen.y - _tools.size.y - 36.0)
	_test_button.position = _tools.position + Vector2(_tools.size.x + 22.0, 16.0)
	_test_button.text = "Stopp" if _test_time >= 0.0 else "Probefahrt"
	_test_button.disabled = Rules.count(_plan) == 0
	_money.left = _left()
	_money.preview = maxi(_pieces_cost, 0) if not _pieces.is_empty() else 0
	var left: float = maxf(_game.time_left, 0.0)
	_clock.text = str(ceili(left))
	_clock.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35) if left < 10.0 else Color.WHITE)
	_hint.text = Keybinds.fill(tr("{primary} ziehen: bauen   ·   {aim}: abreißen   ·   {spectate_prev} / {spectate_next}: Baustoff   ·   {reload}: Probefahrt")) \
			if MenuPad.pad() >= 0 else Keybinds.fill(tr("{primary} ziehen: bauen   ·   {aim}: abreißen   ·   Mausrad: Baustoff   ·   {reload}: Probefahrt"))
	var convoy: Hud.Convoy = _game.convoy_bar()
	var text := tr("Zieh eine Straße zur anderen Seite!")
	var color := Color.WHITE
	for i in Rules.CONVOY.size():
		convoy.states[i] = 0
	convoy.active = _spur.crossed if _test_time >= 0.0 and not _spur.down else -1
	if not _checked.is_empty() and Rules.count(_plan) > 0:
		var crossed: int = _checked["crossed"]
		if _checked["jump"] and _checked["broken_first"].is_empty(): # Die Statik sagt nichts über den Flug: kein Haken, kein Kreuz
			text = tr("Rampe: Sprung ohne Garantie!")
			color = PartyTheme.GOLD
		elif _checked["reason"] in ["loch", "sprung"]:
			text = tr("Die Straße ist noch nicht durchgehend")
			color = PartyTheme.GOLD
			if not _checked["broken_first"].is_empty():
				text = tr("Hält sich nicht einmal selbst!")
				color = Hud.RED
		else:
			for i in Rules.CONVOY.size():
				convoy.states[i] = 1 if i < crossed else (2 if i == crossed else 0)
			text = tr("Trägt alles! Jetzt noch sparen") if crossed == Rules.CONVOY.size() else tr("Bricht unter: %s") % tr(Rules.CONVOY[crossed]["name"])
			color = Hud.GREEN if crossed == Rules.CONVOY.size() else Hud.RED
	_money.verdict = text
	_money.verdict_color = color
	_update_cursor()


func _update_cursor() -> void:
	var text := ""
	var color := Color.WHITE
	if _time < _message_until:
		text = _message
		color = Hud.RED
	elif not _pieces.is_empty():
		var problem := ""
		for piece: Array in _pieces:
			if piece[2] != "":
				problem = tr(piece[2])
		text = problem if problem != "" else "%s: %s" % [tr(Rules.NAMES[_kind]), Hud.Draw.euro(maxi(_pieces_cost, 0))]
		color = Hud.RED if problem != "" or _pieces_cost > _left() else PartyTheme.GOLD
	_cursor.text = text
	_cursor.add_theme_color_override("font_color", color)
	_cursor.position = _pointer() + Vector2(20, 12)


# --- Hilfslinien ----------------------------------------------------------------------------------

func _screen(pos: Vector2) -> Vector2:
	var camera: Camera3D = _game.camera()
	return camera.unproject_position(Vector3(pos.x, pos.y, _spur.node.position.z + Look.SIDE_Z))


func _draw_overlay() -> void:
	if _test_time >= 0.0:
		return
	var center := _mouse if _from == NONE else (_mouse + Rules.world(_from)) / 2.0
	# Rasterpunkte nur in der Nähe der Maus, zum Rand hin schwächer
	for x in range(1, int(_map["cols"])):
		for y in range(int(_map["bottom"]) + 1, int(_map["top"]) + 1):
			var point := Vector2i(x, y)
			if Rules.in_blocked(_map, point):
				continue
			var pos := Rules.world(point)
			var near := 1.0 - clampf(pos.distance_to(center) / 4.5, 0.0, 1.0)
			_overlay.draw_circle(_screen(pos), 1.6 + near * 1.6, Color(1, 1, 1, 0.1 + near * 0.55))
	_draw_blocked()
	_draw_takeoff()
	for piece: Array in _pieces:
		var bad: bool = piece[2] != "" or _pieces_cost > _left()
		var tint := Hud.RED if bad else Look.COLORS[_kind].lightened(0.35)
		var a := _screen(Rules.world(piece[0]))
		var b := _screen(Rules.world(piece[1]))
		_overlay.draw_line(a, b, Color(PartyTheme.INK, 0.7), 15.0, true)
		_overlay.draw_line(a, b, Color(tint, 0.9), 9.0 if _kind != Rules.Kind.ROPE else 4.0, true)
		_overlay.draw_circle(b, 6.0, Color.WHITE)
	_draw_mates()
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	var fixed := Rules.anchors(_map)
	for p in Rules.joints(_map, _plan):
		var at := _screen(Rules.world(p))
		if fixed.has(p):
			_overlay.draw_circle(at, 9.0, PartyTheme.INK)
			_overlay.draw_circle(at, 6.5, PartyTheme.GOLD)
			_overlay.draw_arc(at, 12.0 + pulse * 4.0, 0.0, TAU, 24, Color(PartyTheme.GOLD, 0.65 * (1.0 - pulse)), 2.5, true)
		else:
			_overlay.draw_circle(at, 5.5, PartyTheme.INK)
			_overlay.draw_circle(at, 3.6, Color.WHITE)
		if p == _hover or p == _from:
			_overlay.draw_arc(at, 14.0, 0.0, TAU, 28, Color.WHITE, 3.0, true)
	_draw_pointer()


func _draw_pointer() -> void:
	if MenuPad.pad() < 0:
		return
	for width: float in [6.0, 2.5]:
		var tint := PartyTheme.INK if width > 3.0 else Color.WHITE
		_overlay.draw_arc(_pad_at, 10.0, 0.0, TAU, 24, tint, width, true)
		_overlay.draw_circle(_pad_at, width * 0.6, tint)


## Wohin eine Rampe abspringt: nur der Anfang der Flugbahn, die Landung zeigt erst die Probefahrt.
func _draw_takeoff() -> void:
	if not _checked.get("jump", false):
		return
	var flights: Array = _checked["jumps"].duplicate()
	if not _checked["miss"].is_empty():
		flights.append(_checked["miss"])
	for jump: Dictionary in flights:
		for i in 6:
			var d := 0.35 + i * 0.4
			var pos: Vector2 = jump["from"] + Vector2(d, Rules.arc(jump["slope"], d) + 0.15)
			_overlay.draw_circle(_screen(pos), 8.0 - i * 0.5, Color(PartyTheme.INK, 0.85 - i * 0.06))
			_overlay.draw_circle(_screen(pos), 5.8 - i * 0.4, Color(PartyTheme.GOLD, 1.0 - i * 0.08))


## Gesperrte Bereiche schraffiert, mit dem Grund darin.
func _draw_blocked() -> void:
	for r: Array in _map.get("blocked", []):
		var top := Rules.world(Vector2i(r[0], r[3]))
		var low := Rules.world(Vector2i(r[2], r[1]))
		var tint := Color(Hud.RED, 0.55)
		var x := top.x - (top.y - low.y)
		while x < low.x: # Schraffur von links unten nach rechts oben, am Rand beschnitten
			var from := Vector2(maxf(x, top.x), low.y + maxf(top.x - x, 0.0))
			var to := Vector2(minf(x + top.y - low.y, low.x), low.y + minf(low.x - x, top.y - low.y))
			if from.x < to.x:
				_overlay.draw_line(_screen(from), _screen(to), Color(tint, 0.16), 5.0, true)
			x += 0.9
		var a := _screen(top)
		var b := _screen(Vector2(low.x, top.y))
		_overlay.draw_dashed_line(a, b, tint, 3.0, 10.0)
		_overlay.draw_dashed_line(a, _screen(Vector2(top.x, low.y)), tint, 3.0, 10.0)
		_overlay.draw_dashed_line(b, _screen(low), tint, 3.0, 10.0)
		var why := tr(_map["blocked_text"])
		var text := tr("%s: frei lassen!") % (why[0].to_upper() + why.substr(1))
		var at := Vector2(a.x, a.y + 24.0)
		_overlay.draw_string_outline(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, b.x - a.x, 14, 5, PartyTheme.INK)
		_overlay.draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_CENTER, b.x - a.x, 14, Color(1.0, 0.75, 0.7))


# --- Testbot ----------------------------------------------------------------------------------------

## Im Team bauen alle Bots dieselbe Brücke, sonst passten ihre Teile nicht zusammen.
func _bot_level() -> int:
	return posmod(GameManager.round_seed + _spur.id, 3) if _team else _rng.randi_range(0, 2)


func _bot(delta: float) -> void:
	if _bot_parts.is_empty():
		return
	_bot_in -= delta
	if _bot_in > 0.0:
		return
	_bot_in = BotLevel.reaction(_rng.randf_range(0.5, 1.4))
	if _team: # was schon steht, hat ein anderer gebaut; jeder nimmt ein anderes der nächsten Teile
		_bot_parts = _bot_parts.filter(func(part: Array) -> bool: return Rules.find(_plan, part[1], part[2]) < 0)
		if _bot_parts.is_empty():
			return
	var p: Array = _bot_parts.pop_at(_game.members(_spur.id).find(_game.local_id()) % _bot_parts.size() if _team else 0)
	var edit := PackedInt32Array([Rules.ADD, p[0], p[1].x, p[1].y, p[2].x, p[2].y])
	if not _team:
		_change(Rules.with(_plan, p[0], p[1], p[2]))
	elif Rules.edited(_map, _plan, edit, _game.termites()) != _plan:
		_stop_test()
		_bot_at = Rules.world(p[2])
		_change(Rules.edited(_map, _plan, edit, _game.termites()), edit)
	if _bot_parts.is_empty():
		toggle_test()


## Für Tests: Bauplan setzen, als hätte man ihn gezogen.
func use_plan(plan: PackedInt32Array) -> void:
	_change(plan, PackedInt32Array([Rules.ADD]) + plan)


func current_plan() -> PackedInt32Array:
	return _plan
