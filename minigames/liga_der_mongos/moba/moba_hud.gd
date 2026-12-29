extends Control
## Anzeige der MOBA-Steuerung über der Welt: Namensschilder mit Wappen, Stufe und Leben, Reichweite und Ziel beim Halten
## einer Fähigkeitstaste, normale Angriffe (Hiebspur, Geschoss-Schweif, Trefferblitz), das Angriffsziel (roter Ring),
## Schadenszahlen und große Mitteilungen. Die festen Tafeln (Spielstand, Fähigkeiten, Verlauf, Karte) stehen in
## moba_panels.gd, was am Boden liegt oder an den Figuren hängt, in moba_fx.gd und moba_aura.gd.
## Alles wird gezeichnet (kein Material nötig, keine neuen Shader-Varianten).

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Panels := preload("res://minigames/liga_der_mongos/moba/moba_panels.gd")
const Symbols := preload("res://minigames/liga_der_mongos/moba/moba_symbols.gd")
const Draw := HudKit.Draw

const PLATE_BAR := Vector2(66.0, 9.0)
const NAME_SIZE := 14
const RING_POINTS := 40
const TARGET_COLOR := Color(1.0, 0.25, 0.2)
const SHIELD_COLOR := Color(0.6, 0.88, 1.0)
const FLOAT_TIME := 0.9
## Ab diesem Anteil Leben pulsiert der Bildrand rot.
const LOW_HEALTH := 0.3

var arena: Node3D
## Mitteilung groß in der Mitte (z. B. „Team Sonne gewinnt!“) und wie lange noch.
var big_text := ""
var big_text_left := 0.0
var big_color := Color.WHITE
## Kleine Zeile über dem Spielfeld, solange noch gewählt wird (für Zuschauer), vom Minispiel gesetzt.
var top_text := ""
## Farben je Team (Ringe, Balken).
var team_colors: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
## Feste Tafeln: siehe moba_panels.gd
var kit: HudKit.Layer
var score: Panels.Score
var bar: Panels.Abilities
var feed: Panels.Feed
var chart: Panels.Chart
var sheet: Panels.Sheet

## Größe des Bildes (die des Controls ist unter einem CanvasLayer nicht verlässlich).
var _view := Vector2(1280, 720)
var _trail: Dictionary = {} # Einheit -> gezeigter Lebensanteil, läuft dem echten nach
var _lift: Dictionary = {} # Champion -> so weit ist sein Schild nach oben gerückt
var _taken: Array[Rect2] = [] # in diesem Bild schon belegte Schilder
var _big_age := 0.0
var _delta := 0.016


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Feste Tafeln anlegen (nach setup() der Arena).
func build_panels(host: Node) -> void:
	kit = HudKit.make(host, 2)
	score = kit.add(Panels.Score.new(), HudKit.TOP)
	score.add_to_group(HudKit.TOP_GROUP)
	bar = kit.add(Panels.Abilities.new(), HudKit.BOTTOM)
	feed = kit.add(Panels.Feed.new(), HudKit.TOP_RIGHT)
	chart = kit.add(Panels.Chart.new(), HudKit.BOTTOM_RIGHT)
	sheet = kit.add(Panels.Sheet.new(), HudKit.TOP_LEFT, Vector2(0, 62))
	for panel: Control in [score, bar, feed, chart, sheet]:
		panel.arena = arena
		panel.hud = self


## Große Mitteilung in der Mitte.
func announce(text: String, seconds: float, color := Color.WHITE) -> void:
	big_text = text
	big_text_left = seconds
	big_color = color
	_big_age = 0.0


func _process(delta: float) -> void:
	_delta = delta
	_big_age += delta
	big_text_left = maxf(0.0, big_text_left - delta)
	queue_redraw()


func _draw() -> void:
	_view = get_viewport_rect().size
	var camera: Camera3D = arena.camera
	if camera == null or arena.units.is_empty():
		return
	_draw_danger()
	_draw_indicator(camera)
	_draw_target_marks(camera)
	_draw_attacks(camera)
	_taken.clear()
	for unit in arena.units.values():
		if unit.alive and unit.kind != 0:
			_draw_other(camera, unit)
	# Von vorn nach hinten: Wer weiter hinten steht, weicht nach oben aus
	var order: Array = arena.champions().filter(func(u) -> bool: return u.alive and u.def != null)
	order.sort_custom(func(a, b) -> bool: return arena._visual_pos(a.id).z > arena._visual_pos(b.id).z)
	for unit in order:
		_draw_champion(camera, unit)
	_draw_floaters(camera)
	_draw_messages()


func team_color(team: int) -> Color:
	return team_colors[team % team_colors.size()]


# --- Schilder über den Einheiten ----------------------------------------------------------------------

func _draw_champion(camera: Camera3D, unit) -> void:
	var avatar: Node3D = arena.avatars.get_avatar(unit.id)
	if avatar == null or not avatar.visible:
		return
	var head := avatar.global_position + Vector3.UP * 2.6
	if camera.is_position_behind(head):
		return
	var color := team_color(unit.team)
	var own: bool = unit.id == NetworkManager.local_id()
	var at := camera.unproject_position(head)
	var wide := PLATE_BAR.x + 22.0
	var box := Rect2(at - Vector2(wide * 0.5, 14.0), Vector2(wide, 28.0))
	# Ausweichen, wenn dort schon ein Schild steht; weich, damit nichts springt
	var goal := 0.0
	for i in 5:
		var tried := Rect2(box.position - Vector2(0, goal), box.size)
		var hit := false
		for other in _taken:
			if tried.intersects(other):
				goal += tried.end.y - other.position.y + 1.0
				hit = true
				break
		if not hit:
			break
	_taken.append(Rect2(box.position - Vector2(0, goal), box.size))
	var lift: float = lerpf(_lift.get(unit.id, goal), goal, 1.0 - exp(-12.0 * _delta))
	_lift[unit.id] = lift
	at.y -= lift
	var place := Rect2(at + Vector2(-PLATE_BAR.x * 0.5 + 9.0, 0.0), PLATE_BAR)
	_life(place, unit, color, 100.0)
	if own:
		draw_rect(place.grow(2.0), Color.WHITE, false, 1.5)
	# Wappen des Champions, an der Ecke die Stufe
	var badge := Vector2(place.position.x - 11.0, place.get_center().y - 1.0)
	draw_circle(badge, 12.0, PartyTheme.INK)
	draw_circle(badge, 10.5, color if not own else Color.WHITE)
	draw_circle(badge, 9.0, unit.def.color.darkened(0.45))
	Symbols.draw(self, unit.def.id, badge, 6.5, Color.WHITE, false)
	if unit.level > 1:
		draw_circle(badge + Vector2(-8, 9), 7.0, PartyTheme.INK)
		draw_string(PartyTheme.TitleFont, badge + Vector2(-15, 13), str(unit.level), HORIZONTAL_ALIGNMENT_CENTER, 14, 11, PartyTheme.GOLD)
	var label: String = arena.host.get_player_name(unit.id)
	_text(Vector2(place.position.x, place.position.y - 4.0), Draw.fit(label, ThemeDB.fallback_font, NAME_SIZE, 96.0), NAME_SIZE,
			Color.WHITE if own else color.lightened(0.45), false)
	if NetworkManager.connection_watch.is_bad(unit.id): # das Namensschild der Figur ist hier aus, also zeigen wir es selbst
		draw_texture_rect(ConnectionIcon.texture(), Rect2(place.end + Vector2(3, -14), Vector2(16, 16)), false)
	var state := ""
	var tone := PartyTheme.GOLD
	if unit.stun_left > 0.0:
		state = tr("betäubt")
	elif unit.root_left > 0.0:
		state = tr("festgehalten")
		tone = Color(0.9, 0.6, 1.0)
	elif unit.haste_left > 0.0:
		state = tr("schnell")
		tone = Color(0.65, 0.95, 1.0)
	if state != "":
		_text(Vector2(place.get_center().x, place.end.y + 13.0), state, 13, tone, true)
	elif unit.slow_left > 0.0:
		draw_rect(Rect2(place.position + Vector2(0, place.size.y + 2.0), Vector2(place.size.x * clampf(unit.slow_left / 2.0, 0.0, 1.0), 3.0)),
				Color(0.5, 0.8, 1.0))


## Lebensbalken mit hellem Nachlauf, Schild und Kästchen je `step` Leben.
func _life(place: Rect2, unit, color: Color, step: float) -> void:
	life_on(self, place, unit, color, step)


## Dasselbe auf einer anderen Tafel (die Fähigkeitsleiste zeigt das eigene Leben groß).
func life_on(node: CanvasItem, place: Rect2, unit, color: Color, step := 100.0) -> void:
	var share: float = clampf(unit.hp / unit.max_hp, 0.0, 1.0)
	var shown: float = _trail.get(unit.id, share)
	shown = share if share > shown else maxf(share, shown - _delta * maxf(0.25, (shown - share) * 3.0))
	_trail[unit.id] = shown
	node.draw_rect(place.grow(2.0), Color(PartyTheme.INK, 0.9))
	node.draw_rect(place, Color(0.2, 0.16, 0.26))
	node.draw_rect(Rect2(place.position, Vector2(place.size.x * shown, place.size.y)), Color(1.0, 0.95, 0.85))
	node.draw_rect(Rect2(place.position, Vector2(place.size.x * share, place.size.y)), color)
	node.draw_rect(Rect2(place.position, Vector2(place.size.x * share, place.size.y * 0.35)), color.lightened(0.35))
	if unit.shield > 0.0:
		var start: float = minf(place.size.x * share, place.size.x * 0.75)
		var width: float = clampf(place.size.x * unit.shield / unit.max_hp, 3.0, place.size.x - start)
		node.draw_rect(Rect2(place.position + Vector2(start, 0.0), Vector2(width, place.size.y)), SHIELD_COLOR)
		node.draw_rect(place.grow(1.0), SHIELD_COLOR, false, 1.5)
	if step > 0.0:
		var count := int(unit.max_hp / step)
		for i in range(1, count + 1):
			var x: float = place.size.x * i * step / unit.max_hp
			if x < place.size.x - 1.0:
				node.draw_line(place.position + Vector2(x, 1.0), place.position + Vector2(x, place.size.y * 0.6), Color(PartyTheme.INK, 0.6), 1.0)


## Vasallen, Türme und Kerne: Lebensbalken; der Kern zeigt, solange der Turm steht, ein Schloss (Schild) davor.
func _draw_other(camera: Camera3D, unit) -> void:
	var base: Vector3 = arena._visual_pos(unit.id)
	var structure: bool = unit.kind >= 2
	var head := base + Vector3.UP * (6.3 if unit.kind == 2 else (5.3 if unit.kind == 3 else 1.95))
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	if at.x < -80.0 or at.x > _view.x + 80.0 or at.y < -40.0 or at.y > _view.y + 40.0:
		return
	var color := team_color(unit.team)
	if not structure:
		if unit.hp < unit.max_hp: # unverletzte Vasallen brauchen keinen Balken, so bleibt das Bild ruhiger
			_life(Rect2(at - Vector2(17.0, 2.0), Vector2(34.0, 4.0)), unit, color, 0.0)
		return
	var guarded: bool = unit.kind == 3 and not arena.is_targetable(unit)
	var place := Rect2(at - Vector2(50.0, 6.0), Vector2(112.0, 12.0))
	_life(place, unit, color if not guarded else color.lerp(Color(0.62, 0.62, 0.7), 0.7), 200.0)
	var badge := Vector2(place.position.x - 15.0, place.get_center().y)
	draw_circle(badge, 16.0, PartyTheme.INK)
	draw_circle(badge, 14.0, color.darkened(0.35))
	Symbols.draw(self, "turm" if unit.kind == 2 else "kern", badge, 9.0, Color.WHITE, false)
	if guarded:
		_text(Vector2(place.get_center().x, place.position.y - 6.0), tr("geschützt"), 14, Color(0.9, 0.9, 0.97), true)


# --- Ziele und Angriffe ------------------------------------------------------------------------------------

## Rot am Boden: das Ziel, das man gerade angreift (pulsierend, dick), und der Gegner unter der Maus
## (dünn, dazu die eigene Angriffsreichweite), damit klar ist, was ein Rechtsklick tut.
func _draw_target_marks(camera: Camera3D) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 10.0)
	var target_id: int = arena.attack_target()
	if target_id != arena.NO_TARGET and arena.units.has(target_id):
		var target = arena.units[target_id]
		_brackets(camera, _ground_of(target), target.radius + 0.5 + pulse * 0.15, TARGET_COLOR, 4.0)
	var hovered = arena.hovered_enemy()
	if hovered and hovered.id != target_id:
		_brackets(camera, _ground_of(hovered), hovered.radius + 0.5, Color(TARGET_COLOR, 0.85), 2.5)
	var me = arena.local_unit()
	var avatar: Node3D = arena.avatars.local_avatar
	if (hovered or target_id != arena.NO_TARGET) and me and me.def and avatar:
		_ring(camera, avatar.global_position + Vector3.UP * 0.06, me.def.attack_range, Color(1, 1, 1, 0.22), 1.5)


func _ground_of(unit) -> Vector3:
	var base: Vector3 = arena._visual_pos(unit.id)
	return Vector3(base.x, 0.06, base.z)


## Normale Angriffe: Hiebspur (Sichel vor dem Angreifer, die sich in Schlagrichtung aufbaut),
## Schweif hinter den Geschossen und ein Stern am getroffenen Ziel.
func _draw_attacks(camera: Camera3D) -> void:
	for slash: Dictionary in arena.slashes:
		var age: float = slash["age"]
		if age < 0.0:
			continue
		var t := clampf(age / arena.SLASH_TIME, 0.0, 1.0)
		var color: Color = slash["color"]
		var dir: Vector3 = slash["dir"]
		var side := dir.cross(Vector3.UP)
		var reach: float = slash["reach"]
		# Bogen von rechts vorn nach links vorn (wie der Arm durchzieht), zur Klinge hin breiter
		var sweep := clampf(t * 2.5, 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.45, 1.0, t)
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var steps := 12
		for i in steps + 1:
			var f := float(i) / steps
			var a := lerpf(-1.15, 1.15, sweep * f)
			var way := dir * cos(a) - side * sin(a)
			var rise := Vector3.UP * (0.5 - 0.5 * f)
			var out_: Vector3 = slash["pos"] + way * reach * 1.05 + rise
			var in_: Vector3 = slash["pos"] + way * reach * (1.0 - 0.42 * f) + rise
			if camera.is_position_behind(out_) or camera.is_position_behind(in_):
				outer.clear()
				break
			outer.append(camera.unproject_position(out_))
			inner.append(camera.unproject_position(in_))
		for i in outer.size() - 1:
			var f := float(i + 1) / steps
			var quad := PackedVector2Array([outer[i], outer[i + 1], inner[i + 1], inner[i]])
			var edge := Color(1, 1, 1, 0.95 * fade * f)
			var back := Color(color, 0.55 * fade * f)
			_shape(quad, PackedColorArray([edge, edge, back, back]))
		if outer.size() > 1:
			draw_polyline(outer, Color(1, 1, 1, 0.9 * fade), 2.5, true)
	for trail: Array in arena.shot_trails():
		var head: Vector3 = trail[0]
		var tail: Vector3 = trail[1]
		if camera.is_position_behind(head) or camera.is_position_behind(tail):
			continue
		var a := camera.unproject_position(head)
		var b := camera.unproject_position(tail)
		if a.distance_to(b) < 2.0:
			continue
		var color: Color = trail[2]
		var cross := (a - b).orthogonal().normalized()
		var clear := Color(color, 0.0)
		_shape(PackedVector2Array([a + cross * 7.0, a - cross * 7.0, b]), PackedColorArray([Color(color, 0.7), Color(color, 0.7), clear]))
		var core := color.lightened(0.6)
		_shape(PackedVector2Array([a + cross * 2.5, a - cross * 2.5, b]), PackedColorArray([core, core, Color(core, 0.0)]))
	for impact: Dictionary in arena.impacts:
		var age: float = impact["age"]
		if age < 0.0 or camera.is_position_behind(impact["pos"]):
			continue
		var t := clampf(age / arena.IMPACT_TIME, 0.0, 1.0)
		var center := camera.unproject_position(impact["pos"])
		var size: float = impact["size"] * (16.0 + 26.0 * sqrt(t))
		var color: Color = impact["color"]
		for i in 6:
			var way := Vector2.from_angle(TAU * i / 6.0 + 0.4)
			var wide := way.orthogonal() * size * 0.12 * (1.0 - t)
			var tone := Color(color, 1.0 - t)
			_shape(PackedVector2Array([center + way * size * 0.3 + wide, center + way * size * (1.0 if i % 2 == 0 else 0.7), center + way * size * 0.3 - wide]),
					PackedColorArray([tone, tone, tone]))


## Reichweite und Ziel, solange eine Fähigkeitstaste gehalten wird.
func _draw_indicator(camera: Camera3D) -> void:
	var slot: int = arena.held_slot()
	var me = arena.local_unit()
	var avatar: Node3D = arena.avatars.local_avatar
	if slot < 0 or me == null or me.def == null or avatar == null:
		return
	var ability: AbilityDef = me.def.abilities[slot]
	var ready: bool = me.cd_left[slot] <= 0.05
	var color: Color = ability.color if ready else Color(0.6, 0.6, 0.66)
	var from := avatar.global_position + Vector3.UP * 0.08
	if ability.targeting == AbilityDef.Targeting.SELF:
		if ability.radius > 0.0:
			_disc(camera, from, ability.radius, color)
		return
	var mouse: Vector3 = arena.mouse_ground()
	var delta := Vector3(mouse.x - from.x, 0.0, mouse.z - from.z)
	if ability.targeting == AbilityDef.Targeting.DIRECTION:
		_lane(camera, from, delta.normalized() if delta.length() > 0.1 else Vector3.RIGHT, ability.range, ability.radius, color)
		return
	_ring(camera, from, ability.range, Color(1, 1, 1, 0.6), 2.0)
	if delta.length() > ability.range:
		delta = delta.normalized() * ability.range
	var wide: float = ability.radius if ability.targeting == AbilityDef.Targeting.GROUND or (ability.is_jump() and ability.radius > 0.0) else 0.6
	_disc(camera, from + delta, wide, color)
	if ability.is_jump():
		_line(camera, from, from + delta, Color(color, 0.7))


## Flugbahn eines Geschosses: volle Breite, vorn eine Spitze.
func _lane(camera: Camera3D, from: Vector3, dir: Vector3, reach: float, half: float, color: Color) -> void:
	var side := dir.cross(Vector3.UP)
	var end := from + dir * reach
	var shape := PackedVector2Array()
	for point: Vector3 in [from + side * half, end + side * half, end + side * half * 1.9, end + dir * 1.1, end - side * half * 1.9, end - side * half, from - side * half]:
		if camera.is_position_behind(point):
			return
		shape.append(camera.unproject_position(point))
	draw_colored_polygon(shape, Color(color, 0.24))
	shape.append(shape[0])
	draw_polyline(shape, Color(color.lightened(0.2), 0.95), 2.5, true)


# --- Zahlen und Mitteilungen ----------------------------------------------------------------------------------

func _draw_floaters(camera: Camera3D) -> void:
	for floater: Dictionary in arena.floaters:
		var age: float = floater["age"]
		var pos: Vector3 = floater["pos"] + Vector3.UP * (1.6 * sqrt(age / FLOAT_TIME))
		if camera.is_position_behind(pos):
			continue
		var color: Color = floater["color"]
		color.a *= 1.0 - smoothstep(0.6, 1.0, age / FLOAT_TIME)
		var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - age / 0.12)
		var at := camera.unproject_position(pos)
		var size := roundi(float(floater.get("size", 20)) * pop)
		Draw.title(self, at - Vector2(100, 0), floater["text"], size, color, 200, HORIZONTAL_ALIGNMENT_CENTER)


## Wenig Leben: roter Rand, der im Takt des Herzens pulsiert.
func _draw_danger() -> void:
	var me = arena.local_unit()
	if me == null or not me.alive or me.def == null or not arena.running:
		return
	var low: float = 1.0 - clampf(me.hp / me.max_hp / LOW_HEALTH, 0.0, 1.0)
	if low <= 0.0:
		return
	var red := Color(0.95, 0.06, 0.08, (0.2 + 0.4 * low) * (0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 7.0)))
	var clear := Color(red, 0.0)
	var deep := 110.0
	var s := _view
	for edge: Array in [[Vector2.ZERO, Vector2(s.x, 0), Vector2(0, deep)], [Vector2(0, s.y), s, Vector2(0, -deep)], [Vector2.ZERO, Vector2(0, s.y), Vector2(deep, 0)],
			[Vector2(s.x, 0), s, Vector2(-deep, 0)]]:
		_shape(PackedVector2Array([edge[0], edge[1], edge[1] + edge[2], edge[0] + edge[2]]), PackedColorArray([red, red, clear, clear]))


func _draw_messages() -> void:
	if top_text != "":
		_text(Vector2(_view.x * 0.5, 84.0), top_text, 24, Color.WHITE, true)
	if arena.respawn_left > 0.0 and arena.running:
		_draw_waiting()
	elif big_text_left > 0.0 and big_text != "":
		var fade := minf(1.0, big_text_left * 3.0)
		var middle := _view.y * 0.27
		var grow := 1.0 - pow(1.0 - clampf(_big_age / 0.3, 0.0, 1.0), 3.0)
		_band(middle, 74.0, _view.x * 0.4 * grow, big_color, fade)
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - _big_age / 0.22)
		draw_set_transform(Vector2(_view.x * 0.5, middle + 14.0), 0.0, Vector2.ONE * pop)
		Draw.title(self, Vector2(-_view.x * 0.45, 0), big_text, 38, Color(big_color.lightened(0.25), fade), _view.x * 0.9, HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO)


## Gefallen: Ring, der sich bis zur Rückkehr füllt.
func _draw_waiting() -> void:
	var center := Vector2(_view.x * 0.5, _view.y * 0.3)
	_band(center.y, 96.0, _view.x * 0.34, Color(1.0, 0.4, 0.36), 1.0)
	var ring := center - Vector2(190.0, 0.0)
	var share := clampf(1.0 - arena.respawn_left / arena.RESPAWN_TIME, 0.0, 1.0)
	draw_circle(ring, 31.0, PartyTheme.INK)
	draw_arc(ring, 26.0, 0.0, TAU, 40, Color(1, 1, 1, 0.16), 7.0, true)
	draw_arc(ring, 26.0, -PI / 2.0, -PI / 2.0 + TAU * share, 40, PartyTheme.GOLD, 7.0, true)
	Draw.title(self, ring + Vector2(-26, 9), str(ceili(arena.respawn_left)), 26, Color.WHITE, 52, HORIZONTAL_ALIGNMENT_CENTER)
	Draw.title(self, center + Vector2(-145, 11), tr("Gefallen – zurück in %d s") % ceili(arena.respawn_left), 29, Color.WHITE, 420)


## Dunkles Band, das zu den Seiten ausläuft, mit farbigen Kanten.
func _band(middle: float, height: float, reach: float, color: Color, fade: float) -> void:
	var fill := Color(PartyTheme.NIGHT, 0.82 * fade)
	var clear := Color(fill, 0.0)
	var x := _view.x * 0.5
	var top := middle - height * 0.5
	for side: float in [-1.0, 1.0]:
		var out_ := x + side * maxf(1.0, reach)
		_shape(PackedVector2Array([Vector2(x, top), Vector2(out_, top), Vector2(out_, top + height), Vector2(x, top + height)]),
				PackedColorArray([fill, clear, clear, fill]))
		for y: float in [top, top + height - 3.0]:
			_shape(PackedVector2Array([Vector2(x, y), Vector2(out_, y), Vector2(out_, y + 3.0), Vector2(x, y + 3.0)]),
					PackedColorArray([Color(color, fade), Color(color, 0.0), Color(color, 0.0), Color(color, fade)]))


# --- Zeichenhilfen ---------------------------------------------------------------------------------------------

## Dreieck oder Viereck mit Farbe je Ecke. Anders als draw_polygon meldet das keinen Fehler, wenn es ganz schmal wird
## (Hiebspur von der Seite gesehen).
func _shape(points: PackedVector2Array, colors: PackedColorArray) -> void:
	draw_primitive(points, colors, PackedVector2Array())


func _circle_points(camera: Camera3D, center: Vector3, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in RING_POINTS:
		var angle := TAU * i / RING_POINTS
		var point := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if camera.is_position_behind(point):
			return PackedVector2Array()
		points.append(camera.unproject_position(point))
	return points


## Kreis auf dem Boden als Linienzug (perspektivisch richtig).
func _ring(camera: Camera3D, center: Vector3, radius: float, color: Color, width: float) -> void:
	var points := _circle_points(camera, center, radius)
	if points.is_empty():
		return
	points.append(points[0])
	draw_polyline(points, color, width, true)


## Gefüllter Kreis auf dem Boden mit kräftigem Rand.
func _disc(camera: Camera3D, center: Vector3, radius: float, color: Color) -> void:
	var points := _circle_points(camera, center, radius)
	if points.is_empty():
		return
	draw_colored_polygon(points, Color(color, 0.22))
	points.append(points[0])
	draw_polyline(points, Color(color.lightened(0.2), 0.95), 3.0, true)


## Vier Bögen um ein Ziel, drehen sich langsam.
func _brackets(camera: Camera3D, center: Vector3, radius: float, color: Color, width: float) -> void:
	var spin := Time.get_ticks_msec() / 1000.0 * 1.2
	for k in 4:
		var points := PackedVector2Array()
		for i in 7:
			var angle := spin + TAU * k / 4.0 + i * 0.16
			var point := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
			if camera.is_position_behind(point):
				return
			points.append(camera.unproject_position(point))
		draw_polyline(points, Color(PartyTheme.INK, color.a * 0.7), width + 3.0, true)
		draw_polyline(points, color, width, true)


func _line(camera: Camera3D, a: Vector3, b: Vector3, color: Color) -> void:
	if camera.is_position_behind(a) or camera.is_position_behind(b):
		return
	draw_line(camera.unproject_position(a), camera.unproject_position(b), color, 2.0, true)


func _text(at: Vector2, text: String, font_size: int, color: Color, centered: bool) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(width * 0.5 if centered else 0.0, 0.0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(PartyTheme.INK, color.a * 0.9))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
