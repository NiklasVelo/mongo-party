extends Control
## Anzeige der MOBA-Steuerung: Lebensbalken und Teamringe über den Einheiten, Warnkreise am
## Boden, Reichweite beim Halten einer Fähigkeitstaste, Fähigkeitsleiste mit Abklingzeiten.
## Alles wird gezeichnet (kein Material nötig, keine neuen Shader-Varianten).

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")

const SLOT_SIZE := 78.0
const SLOT_GAP := 8.0
const BAR_SIZE := Vector2(64.0, 8.0)
const RING_POINTS := 40

var arena: Node3D
## Mitteilung groß in der Mitte (z. B. „Du bist Zunder“) und wie lange noch.
var big_text := ""
var big_text_left := 0.0
## Fähigkeiten des eigenen Champions, solange die Mitteilung steht (eine Zeile je Taste).
var intro_lines: Array[String] = []
## Kopfzeile (Spielstand, Zeit), vom Minispiel gesetzt.
var top_text := ""
## Farben je Team (Ringe, Balken).
var team_colors: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]

var _font: Font
## Größe des Bildes (die des Controls ist unter einem CanvasLayer nicht verlässlich).
var _view := Vector2(1280, 720)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	big_text_left = maxf(0.0, big_text_left - delta)
	queue_redraw()


func _draw() -> void:
	_view = get_viewport_rect().size
	var camera: Camera3D = arena.camera
	if camera == null or arena.units.is_empty():
		return
	_draw_warnings(camera)
	_draw_indicator(camera)
	for unit in arena.units.values():
		_draw_unit(camera, unit)
	for floater: Dictionary in arena.floaters:
		var pos: Vector3 = floater["pos"] + Vector3.UP * floater["age"] * 1.5
		if not camera.is_position_behind(pos):
			var color: Color = floater["color"]
			color.a *= 1.0 - floater["age"] / 0.9
			_text(camera.unproject_position(pos), floater["text"], 22, color, true)
	_draw_bar(camera)
	_draw_messages()


func _draw_unit(camera: Camera3D, unit) -> void:
	if not unit.alive:
		return
	if unit.kind != 0: # kein Champion: Vasall, Turm, Kern
		_draw_other(camera, unit)
		return
	var avatar: Node3D = arena.avatars.get_avatar(unit.id)
	if avatar == null or unit.def == null or not avatar.visible:
		return
	var color := _team_color(unit.team)
	var own: bool = unit.id == NetworkManager.local_id()
	_ring(camera, avatar.global_position + Vector3.UP * 0.05, 0.9, color, 3.0 if own else 2.0)
	var head := avatar.global_position + Vector3.UP * 3.0
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head) - Vector2(BAR_SIZE.x * 0.5, 0.0)
	draw_rect(Rect2(at - Vector2(1, 1), BAR_SIZE + Vector2(2, 2)), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(at, Vector2(BAR_SIZE.x * clampf(unit.hp / unit.max_hp, 0.0, 1.0), BAR_SIZE.y)), color)
	_draw_shield(Rect2(at, BAR_SIZE), unit)
	_text(at + Vector2(-10.0, BAR_SIZE.y), str(unit.level), 14, Color(1.0, 0.9, 0.3), true)
	if unit.stun_left > 0.0 or unit.root_left > 0.0:
		_text(at + Vector2(BAR_SIZE.x * 0.5, -6.0), "betäubt" if unit.stun_left > 0.0 else "festgehalten", 14,
				Color(1.0, 0.9, 0.3) if unit.stun_left > 0.0 else Color(0.85, 0.55, 0.95), true)
	elif unit.haste_left > 0.0:
		_text(at + Vector2(BAR_SIZE.x * 0.5, -6.0), "schnell", 13, Color(0.6, 0.9, 1.0), true)
	if unit.slow_left > 0.0:
		draw_rect(Rect2(at + Vector2(0, BAR_SIZE.y + 2.0), Vector2(BAR_SIZE.x * clampf(unit.slow_left / 2.0, 0.0, 1.0), 3.0)),
				Color(0.5, 0.75, 1.0))


## Vasallen, Türme und Kerne: Ring und Lebensbalken; der Kern zeigt, solange der Turm steht, einen Schild.
func _draw_other(camera: Camera3D, unit) -> void:
	var base: Vector3 = arena.pos_of(unit.id)
	if unit.node and unit.kind == 1:
		base = unit.node.position
	var color := _team_color(unit.team)
	var structure: bool = unit.kind >= 2
	_ring(camera, base + Vector3.UP * 0.05, unit.radius + (0.3 if structure else 0.1), color, 3.0 if structure else 1.5)
	var head := base + Vector3.UP * (6.0 if unit.kind == 2 else (5.2 if unit.kind == 3 else 2.0))
	if camera.is_position_behind(head):
		return
	var size := Vector2(110.0, 12.0) if structure else Vector2(40.0, 5.0)
	var at := camera.unproject_position(head) - Vector2(size.x * 0.5, 0.0)
	draw_rect(Rect2(at - Vector2(1, 1), size + Vector2(2, 2)), Color(0, 0, 0, 0.75))
	var shielded: bool = unit.kind == 3 and not arena.is_targetable(unit)
	draw_rect(Rect2(at, Vector2(size.x * clampf(unit.hp / unit.max_hp, 0.0, 1.0), size.y)),
			Color(0.7, 0.7, 0.75) if shielded else color)
	if shielded:
		_text(at + Vector2(size.x * 0.5, -4.0), "geschützt", 13, Color(0.85, 0.85, 0.9), true)


## Schild als hellblauer Streifen hinter dem Leben (Breite im Verhältnis zum höchsten Leben).
func _draw_shield(bar: Rect2, unit) -> void:
	if unit.shield <= 0.0:
		return
	var start: float = bar.size.x * clampf(unit.hp / unit.max_hp, 0.0, 1.0)
	var width: float = minf(bar.size.x - start, bar.size.x * unit.shield / unit.max_hp)
	if width > 0.0:
		draw_rect(Rect2(bar.position + Vector2(start, 0.0), Vector2(width, bar.size.y)), Color(0.55, 0.85, 1.0))
	draw_rect(bar, Color(0.55, 0.85, 1.0), false, 1.5)


func _draw_warnings(camera: Camera3D) -> void:
	for warning: Dictionary in arena.warnings:
		var progress := clampf(1.0 - warning["left"] / maxf(warning["total"], 0.01), 0.0, 1.0)
		var color: Color = warning["color"]
		_ring(camera, warning["pos"] + Vector3.UP * 0.05, warning["radius"], Color(color.r, color.g, color.b, 0.9), 3.0)
		_ring(camera, warning["pos"] + Vector3.UP * 0.05, warning["radius"] * progress, Color(color.r, color.g, color.b, 0.5), 2.0)


## Reichweite und Ziel, solange eine Fähigkeitstaste gehalten wird.
func _draw_indicator(camera: Camera3D) -> void:
	var slot: int = arena.held_slot()
	var me = arena.local_unit()
	var avatar: Node3D = arena.avatars.local_avatar
	if slot < 0 or me == null or me.def == null or avatar == null:
		return
	var ability: AbilityDef = me.def.abilities[slot]
	var from := avatar.global_position + Vector3.UP * 0.08
	if ability.targeting == AbilityDef.Targeting.SELF:
		if ability.radius > 0.0:
			_ring(camera, from, ability.radius, ability.color, 3.0)
		return
	var mouse: Vector3 = arena.mouse_ground()
	var delta := Vector3(mouse.x - from.x, 0.0, mouse.z - from.z)
	var white := Color(1, 1, 1, 0.55)
	if ability.targeting == AbilityDef.Targeting.DIRECTION:
		var dir := delta.normalized() if delta.length() > 0.1 else Vector3.RIGHT
		var end := from + dir * ability.range
		var side := dir.cross(Vector3.UP) * ability.radius
		for offset: Vector3 in [side, -side]:
			_line(camera, from + offset, end + offset, ability.color)
		return
	_ring(camera, from, ability.range, white, 2.0)
	if delta.length() > ability.range:
		delta = delta.normalized() * ability.range
	var target := from + delta
	if ability.targeting == AbilityDef.Targeting.GROUND or (ability.is_jump() and ability.radius > 0.0):
		_ring(camera, target, ability.radius, ability.color, 3.0)
	else:
		_ring(camera, target, 0.6, ability.color, 3.0)


func _draw_bar(_camera: Camera3D) -> void:
	var me = arena.local_unit()
	if me == null or me.def == null:
		return
	var total := SLOT_SIZE * 4.0 + SLOT_GAP * 3.0
	var origin := Vector2((_view.x - total) * 0.5, _view.y - SLOT_SIZE - 24.0)
	# Leben
	var life := Rect2(origin + Vector2(0, -22.0), Vector2(total, 14.0))
	draw_rect(life.grow(2.0), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(life.position, Vector2(life.size.x * clampf(me.hp / me.max_hp, 0.0, 1.0), life.size.y)), _team_color(me.team))
	_draw_shield(life, me)
	_text(life.get_center() + Vector2(0, 5), "%d / %d" % [ceili(me.hp), roundi(me.max_hp)], 12, Color.WHITE, true)
	for slot in 4:
		var ability: AbilityDef = me.def.abilities[slot]
		var rect := Rect2(origin + Vector2((SLOT_SIZE + SLOT_GAP) * slot, 0.0), Vector2(SLOT_SIZE, SLOT_SIZE))
		draw_rect(rect, Color(0.05, 0.05, 0.08, 0.8))
		draw_rect(Rect2(rect.position, Vector2(SLOT_SIZE, 6.0)), ability.color if me.cd_left[slot] <= 0.0 else ability.color.darkened(0.6))
		var left: float = me.cd_left[slot]
		if left > 0.0:
			var fraction: float = clampf(left / maxf(me.cd_total[slot], 0.01), 0.0, 1.0)
			draw_rect(Rect2(rect.position + Vector2(0, SLOT_SIZE * (1.0 - fraction)), Vector2(SLOT_SIZE, SLOT_SIZE * fraction)),
					Color(0, 0, 0, 0.6))
			_text(rect.get_center() + Vector2(0, 12), "%.1f" % left if left < 10.0 else str(ceili(left)), 24, Color.WHITE, true)
		draw_rect(rect, Color.WHITE if left <= 0.0 else Color(1, 1, 1, 0.3), false, 2.0)
		_text(rect.position + Vector2(SLOT_SIZE * 0.5, 30.0), MobaActions.ABILITY_LABELS[slot], 26, Color.WHITE, true)
		_text(rect.position + Vector2(SLOT_SIZE * 0.5, SLOT_SIZE - 8.0), ability.name, 12, Color(1, 1, 1, 0.9), true)


func _draw_messages() -> void:
	if top_text != "":
		_text(Vector2(_view.x * 0.5, 60.0), top_text, 24, Color.WHITE, true)
	var message := big_text if big_text_left > 0.0 else ""
	if arena.respawn_left > 0.0:
		message = "Gefallen – zurück in %d s" % ceili(arena.respawn_left)
	if message != "":
		_text(Vector2(_view.x * 0.5, _view.y * 0.3), message, 36, Color.WHITE, true)
	if big_text_left > 0.0 and arena.respawn_left <= 0.0:
		for i in intro_lines.size():
			_text(Vector2(_view.x * 0.5, _view.y * 0.3 + 40.0 + i * 26.0), intro_lines[i], 18, Color(1, 1, 1, 0.95), true)


func _team_color(team: int) -> Color:
	return team_colors[team % team_colors.size()]


## Kreis auf dem Boden als Linienzug (perspektivisch richtig).
func _ring(camera: Camera3D, center: Vector3, radius: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in RING_POINTS + 1:
		var angle := TAU * i / RING_POINTS
		var point := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if camera.is_position_behind(point):
			return
		points.append(camera.unproject_position(point))
	draw_polyline(points, color, width, true)


func _line(camera: Camera3D, a: Vector3, b: Vector3, color: Color) -> void:
	if camera.is_position_behind(a) or camera.is_position_behind(b):
		return
	draw_line(camera.unproject_position(a), camera.unproject_position(b), color, 2.0, true)


func _text(at: Vector2, text: String, font_size: int, color: Color, centered: bool) -> void:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(width * 0.5 if centered else 0.0, 0.0)
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0, 0, 0, color.a * 0.8))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
