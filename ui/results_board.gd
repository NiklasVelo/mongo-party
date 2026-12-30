extends Control
## Ergebnis einer Runde und Zwischenstand (Phasen ROUND_RESULTS und STANDINGS). Das Bild dahinter wird
## Milchglas (core/shaders/glass.gdshader), die Zeilen (rank_row.gd) schießen von unten nach oben herein, zuletzt
## der Sieger mit Lichtstoß und Funken. Im Zwischenstand stehen erst die alten Plätze, dann zählen
## die Punkte hoch und die Zeilen tauschen sichtbar die Plätze. Rechts Rekord und Bestenliste.

const GlassShader := preload("res://core/shaders/glass.gdshader")
const RankRow := preload("res://ui/rank_row.gd")
const TeamRow := preload("res://ui/team_row.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const TimeRing := preload("res://ui/time_ring.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const Highscores := preload("res://core/highscores.gd")

const ROW_WIDTH := 640.0
## Team-Modus: eine Zeile je Team mit seinen Mitgliedern, breiter und höher
const TEAM_ROW_WIDTH := 780.0
const MAX_TEAM_ROW := 130.0
const SIDE_WIDTH := 330.0
const TOP := 142.0
const BOTTOM := 34.0
const MAX_ROW := 54.0
const GAP := 7.0
## Ergebnis: Pause zwischen zwei Zeilen. Zwischenstand: Punkte zählen ab COUNT_AT, Plätze tauschen ab SWAP_AT.
const ROW_STEP := 0.09
const COUNT_AT := 0.8
const COUNT_TIME := 0.9
const SWAP_AT := 1.75

var _standings := false
var _still := false # ohne Bewegung: Aufbau nach einer Änderung mitten in der Phase, Tests ohne Bild
var _time := 0.0
var _glass := ShaderMaterial.new()
var _pulse := 0.0
var _rows: Array[RankRow] = []
var _from: Array[int] = [] # je Zeile: Punkte vorher
var _to: Array[int] = []
var _final_order: Array[int] = [] # je Zeile: endgültige Position
var _final_place: Array[int] = []
var _old_order: Array[int] = []
var _best := 1.0
var _title: Label
var _faces := FaceThumbs.new()
var _landed := 0
var _swapped := false
var _last_tick := -1
var _left := 0.0
var _row_width := ROW_WIDTH


static func create(standings: bool, still := false) -> Control:
	var board: Control = load("res://ui/results_board.gd").new()
	board._standings = standings
	board._still = still or DisplayServer.get_name() == "headless"
	return board


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	_glass.shader = GlassShader
	back.material = _glass
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	add_child(_faces)
	var info := GameManager.get_current_info()
	var subtitle := ""
	var tint := PartyTheme.GOLD
	if _standings:
		subtitle = tr("nach Runde %d von %d") % [GameManager.round_index, GameManager.rounds_total]
		tint = Color(0.45, 0.85, 1.0)
	else:
		subtitle = tr(info.title) if info else ""
		if GameManager.is_finale():
			subtitle += tr("  ·  doppelte Punkte!")
			tint = Color(1.0, 0.5, 0.25)
		if GameManager.is_average_round():
			subtitle += tr("  ·  jeder für sich, der Schnitt im Team zählt")
	_glass.set_shader_parameter(&"color_a", tint)
	_title = PartyTheme.title("ZWISCHENSTAND" if _standings else "ERGEBNIS", 58, tint.lightened(0.2))
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 30
	_title.offset_bottom = 92
	add_child(_title)
	var sub := PartyTheme.text(subtitle, 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 92
	sub.offset_bottom = 124
	add_child(sub)
	var ring := TimeRing.new()
	ring.total = GameManager.PHASE_DURATIONS[GameManager.Phase.STANDINGS if _standings else GameManager.Phase.ROUND_RESULTS]
	ring.urgent = 0.0
	add_child(ring)
	var side := null if _standings else _build_side(info)
	_row_width = TEAM_ROW_WIDTH if GameManager.team_match else ROW_WIDTH
	var width := _row_width + (SIDE_WIDTH + 34.0 if side else 0.0)
	_left = (size.x - width) / 2.0
	if side:
		add_child(side)
		side.position = Vector2(_left + _row_width + 34.0, TOP)
	if _standings:
		_build_standings()
	else:
		_build_results()
	if _still:
		for row in _rows:
			row.snap()
		return
	PartyTheme.drop_in(_title)
	_glass.set_shader_parameter(&"shown", 0.0)
	create_tween().tween_method(func(v: float) -> void: _glass.set_shader_parameter(&"shown", v), 0.0, 1.0, 0.35)


func _row_size(count: int) -> Vector2:
	var room := (size.y - TOP - BOTTOM) / maxi(count, 1) - GAP
	return Vector2(_row_width, minf(MAX_TEAM_ROW if GameManager.team_match else MAX_ROW, room))


func _slot(index: int) -> Vector2:
	return Vector2(_left, TOP + index * (_rows[0].size.y + GAP))


func _build_results() -> void:
	var team_match := GameManager.team_match
	var results := GameManager.team_results if team_match else GameManager.round_results
	var row_size := _row_size(results.size())
	for i in results.size():
		var r: Dictionary = results[i]
		var row: RankRow = TeamRow.new() if team_match else RankRow.new()
		if team_match:
			row.setup_team(r["team"], r["members"], row_size, _faces, GameManager.is_average_round())
			if r["average"] >= 0.0:
				row.note_label.text = tr("Schnitt %s") % Loc.decimal("%.1f" % r["average"])
		else:
			row.setup(r["name"], PlayerColors.get_color(r["color"]), row_size, _faces, r["place"] > 0)
		row.place = r["place"]
		row.value_label.text = "+%d" % r["points"]
		add_child(row)
		_rows.append(row)
		if r["place"] == 1:
			PartyTheme.glow(row, PartyTheme.GOLD, 0.7, row_size.y * 0.3)
	for i in _rows.size():
		_rows[i].target_position = _slot(i)
		if not _still:
			_rows[i].position = _slot(i) + Vector2(-_left - _row_width - 80.0, 0)
			_rows[i].target_position = _rows[i].position


func _build_standings() -> void:
	var team_match := GameManager.team_match
	var entries := GameManager.team_standings if team_match else GameManager.standings
	var gained := {} # Name bzw. Team -> Punkte dieser Runde
	for r: Dictionary in GameManager.team_results if team_match else GameManager.round_results:
		gained[r["team"] if team_match else String(r["name"]).to_lower()] = int(r["points"])
	var row_size := _row_size(entries.size())
	for i in entries.size():
		var s: Dictionary = entries[i]
		var row: RankRow = TeamRow.new() if team_match else RankRow.new()
		if team_match:
			row.setup_team(s["team"], s["members"], row_size, _faces)
		else:
			row.setup(String(s["name"]) + ("" if s["connected"] else tr(" (getrennt)")), PlayerColors.get_color(s["color"]), row_size,
					_faces, s["connected"])
		add_child(row)
		_rows.append(row)
		_to.append(int(s["total"]))
		_from.append(int(s["total"]) - int(gained.get(s["team"] if team_match else String(s["name"]).to_lower(), 0)))
		_final_order.append(i)
		_best = maxf(_best, s["total"])
	_final_place = _places(_to)
	# Reihenfolge vor dieser Runde; bei Gleichstand wie jetzt
	var before: Array = range(entries.size())
	before.sort_custom(func(a: int, b: int) -> bool: return _from[a] > _from[b] if _from[a] != _from[b] else a < b)
	_old_order.resize(entries.size())
	for position_index in before.size():
		_old_order[before[position_index]] = position_index
	var old_place := _places(_from)
	for i in _rows.size():
		if _still:
			_rows[i].target_position = _slot(i)
			_rows[i].place = _final_place[i]
			_rows[i].value_label.text = tr("%d Pkt.") % _to[i]
			_rows[i].share = _to[i] / _best
		else:
			_rows[i].target_position = _slot(_old_order[i])
			_rows[i].position = _rows[i].target_position + Vector2(0, size.y * 0.8)
			_rows[i].place = old_place[i]
			_rows[i].value_label.text = "%d" % _from[i]
			_rows[i].share = _from[i] / _best


## Platz je Eintrag bei diesen Punkten (gleiche Punkte = gleicher Platz).
static func _places(points: Array[int]) -> Array[int]:
	var places: Array[int] = []
	for value in points:
		places.append(1 + points.filter(func(other: int) -> bool: return other > value).size())
	return places


func _process(delta: float) -> void:
	_time += delta
	_pulse = maxf(0.0, _pulse - delta * 1.8)
	_glass.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_glass.set_shader_parameter(&"pulse", _pulse)
	if _still or _rows.is_empty():
		return
	if _standings:
		_animate_standings()
	else:
		_animate_results()


## Von hinten nach vorn: Der Sieger kommt zuletzt, nach einer kleinen Pause.
func _animate_results() -> void:
	var count := _rows.size()
	while _landed < count:
		var at := 0.3 + _landed * minf(ROW_STEP, 0.8 / count) + (0.22 if _landed == count - 1 else 0.0)
		if _time < at:
			return
		var index := count - 1 - _landed
		var row := _rows[index]
		row.target_position = _slot(index)
		_landed += 1
		row.value_label.scale = Vector2.ZERO
		row.value_label.create_tween().tween_property(row.value_label, "scale", Vector2.ONE, 0.4).set_delay(0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if index == 0:
			_pulse = 1.0
			if row.place == 1:
				(func() -> void:
					var sparks := PartyTheme.burst(self, _slot(0) + row.size / 2.0, row.size / 2.0, row.color, 70)
					move_child(sparks, row.get_index())).call_deferred()
		else:
			Sfx.play("lampe_tick", -14.0, 0.0, self, 1.0 + _landed * 0.05)


func _animate_standings() -> void:
	var t := clampf((_time - COUNT_AT) / COUNT_TIME, 0.0, 1.0)
	if _time >= COUNT_AT and not _swapped:
		var eased := 1.0 - pow(1.0 - t, 2.0)
		for i in _rows.size():
			var value := roundi(lerpf(_from[i], _to[i], eased))
			_rows[i].value_label.text = "%d" % value
			_rows[i].share = value / _best
		var tick := int(eased * 12.0)
		if tick != _last_tick:
			_last_tick = tick
			Sfx.play("lampe_tick", -16.0, 0.0, self, 0.9 + tick * 0.05)
	if _time < SWAP_AT or _swapped:
		return
	_swapped = true
	_pulse = 0.8
	var changed := false
	for i in _rows.size():
		var row := _rows[i]
		row.target_position = _slot(_final_order[i])
		row.place = _final_place[i]
		row.value_label.text = tr("%d Pkt.") % _to[i]
		var moved := _old_order[i] - _final_order[i]
		if moved != 0:
			changed = true
			row.show_move(moved)
			if moved > 0: # Aufsteiger fahren über die anderen hinweg
				move_child(row, -1)
	if changed:
		Sfx.play("boost", -14.0, 0.0, self)
	if not _rows.is_empty():
		PartyTheme.glow(_rows[0], PartyTheme.GOLD, 0.7, _rows[0].size.y * 0.3)


# --- Rekord und Bestenliste ---------------------------------------------------------

func _build_side(info: MinigameInfo) -> Control:
	var record := GameManager.record
	var board := GameManager.board
	if info == null or (record.is_empty() and board.is_empty()):
		return null
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = SIDE_WIDTH
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	var own_records := GameManager.server_records.headline() # Server der Serverliste: nicht die zentralen Rekorde
	if own_records != "":
		_line(box, own_records, 15, PartyTheme.SOFT)
		Loc.raw(box.get_child(-1))
	var broken: bool = record.get("broken", false)
	# Neuer erster Platz in der Bestenliste
	var board_broken: bool = not board.is_empty() and not (board["entries"] as Array).is_empty() \
			and board["entries"][0].has("new")
	if not record.is_empty():
		var fastest := info.record == MinigameInfo.Record.FASTEST
		var head := PartyTheme.title("NEUER REKORD!" if broken else "Rekord", 28 if broken else 22)
		box.add_child(head)
		var variant := Loc.render(record["variant"])
		if variant != "":
			_line(box, variant, 14, Color(0.75, 0.72, 0.86))
		if not record.has("name"):
			_line(box, "Noch keiner, hol ihn dir!", 17, Color.WHITE)
		else:
			_line(box, Highscores.format_value(record["value"], fastest, info.record_unit), 26, Color.WHITE)
			_line(box, "%s, %s" % [record["name"], Highscores.format_date(record["date"])] if not broken else String(record["name"]),
					16, PartyTheme.SOFT)
			if broken:
				var old: Dictionary = record["old"]
				_line(box, "Der allererste Rekord hier" if old.is_empty() else tr("Vorher: %s von %s") % [
						Highscores.format_value(old["value"], fastest, info.record_unit), old["name"]], 14, Color(0.75, 0.72, 0.86))
	if not board.is_empty():
		if not record.is_empty():
			box.add_child(HSeparator.new())
		if board_broken:
			box.add_child(PartyTheme.title("NEUER REKORD!", 28))
		box.add_child(PartyTheme.title(Loc.render(board["title"]), 20))
		var entries: Array = board["entries"]
		if entries.is_empty():
			_line(box, "Noch kein Eintrag, hol dir Platz 1!", 16, Color.WHITE)
		for i in mini(5, entries.size()):
			var entry: Dictionary = entries[i]
			_line(box, "%d.  %s  %s" % [i + 1, Highscores.format_value(entry["value"], info.board == MinigameInfo.Record.FASTEST,
					info.record_unit), entry["name"]], 15, PartyTheme.GOLD if entry.has("new") else PartyTheme.SOFT)
	PartyTheme.glow(panel, PartyTheme.GOLD if broken or board_broken else PartyTheme.VIOLET, 1.0 if broken or board_broken else 0.15)
	if not _still:
		panel.modulate.a = 0.0
		panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.4).set_delay(0.8)
	return panel


func _line(box: VBoxContainer, content: String, font_size: int, color: Color) -> void:
	var label := PartyTheme.text(content, font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = SIDE_WIDTH - 40.0
	box.add_child(label)
