extends RefCounted
## Anzeigen der Scharfschützen im Stil von PartyTheme: Durchgänge als Punkte mit Zeit, Kopfreihe, fünf Patronen, runde
## Karte mit Zone, Fadenkreuz, Treffer und Meldungen. Liest den Zustand aus scharfschuetzen.gd, entscheidet nichts.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const ScopeOverlay := preload("res://minigames/scharfschuetzen/scope_overlay.gd")
const Teams := preload("res://core/teams.gd")
const Draw := HudKit.Draw

var _game # scharfschuetzen.gd
var scope: Control
var rounds: Rounds
var heads: HudKit.Heads
var board: HudKit.Board
var ammo: Ammo
var radar: Radar
var center: Center
var feed: Feed
var life: HudKit.Bar


func _init(game, under: Control, map_picture: Texture2D) -> void:
	_game = game
	scope = ScopeOverlay.new()
	scope.post_reticle = true
	scope.visible = false
	under.add_child(scope)
	center = Center.new()
	under.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := HudKit.make(game)
	rounds = layer.add(Rounds.new(), HudKit.TOP_LEFT)
	feed = layer.add(Feed.new(), HudKit.TOP_LEFT, Vector2(0, 96))
	heads = HudKit.Heads.new()
	heads.head = 32.0 # darunter steht beim Zuschauen „Du schaust zu“
	layer.add(heads, HudKit.TOP, Vector2(0, -8))
	board = HudKit.Board.new()
	board.title = "Punkte"
	board.width = 270.0
	layer.add(board, HudKit.TOP_RIGHT)
	ammo = layer.add(Ammo.new(), HudKit.BOTTOM_RIGHT)
	radar = layer.add(Radar.new(), HudKit.BOTTOM_LEFT)
	radar.picture = map_picture
	life = HudKit.Bar.new("Leben", HudKit.RED.lightened(0.1), &"heart") # loc
	life.hide()
	layer.add(life, HudKit.BOTTOM, Vector2(-15, -4))


## Jedes Bild mit dem Stand des Spiels.
func refresh(camera: Camera3D) -> void:
	var fighting: bool = _game._state == _game.State.FIGHT
	var alive: bool = _game._own_alive()
	var following: bool = _game._effects_node.is_following()
	var scoped: bool = _game._scoped_view() and not following
	scope.visible = scoped
	scope.offset = _game._viewmodel.scope_offset(scope.size.y)
	rounds.show_time(_game._time_left, maxi(1, _game._round), _game.DURCHGAENGE, _game._round_colors)
	heads.show_players(_game, _game.players.filter(func(id: int) -> bool: return not _game._alive.has(id)))
	# Die Liste steht nur da, wenn sie nichts verdeckt: vor und nach dem Kampf und beim Zuschauen
	board.visible = not following and (not fighting or not alive) and not _game._help.is_card_open()
	ammo.visible = alive and not following
	ammo.show_rounds(_game._bolt.rounds(), _game._bolt.is_loading())
	var own: PlayerAvatar = _game._avatars.local_avatar
	radar.visible = not following and _game._state != _game.State.WAITING
	var at := camera.global_position
	radar.show_place(Vector2(at.x, at.z), -camera.global_rotation.y, _game._zone_center, _game.zone_radius(), _game.ZONE_MIN_RADIUS,
			fighting and _game._fight_time() >= _game.ZONE_START - 5.0)
	var outside: bool = own != null and alive and fighting and _game._fight_time() >= _game.ZONE_START and _game._outside_zone(own.global_position)
	var health := float(_game._health.get(_game.local_id(), _game.MAX_HEALTH))
	life.visible = alive and fighting and (outside or health < _game.MAX_HEALTH)
	life.set_value(health, _game.MAX_HEALTH)
	center.crosshair = alive and fighting and not scoped and not following
	center.film = following
	center.danger = outside
	if outside:
		center.home = Vector2(_game._zone_center.x - at.x, _game._zone_center.z - at.z).angle() + PI / 2.0 + camera.global_rotation.y
	center.queue_redraw()


func show_points(points: Dictionary, gained: Dictionary) -> void:
	var extra := {}
	for id: int in _game.players:
		var group: int = _game._group_of(id)
		if gained.has(group):
			extra[id] = { "marks": [[&"star", PartyTheme.GOLD]] if gained[group] == gained.values().max() else [] }
	if not _game.is_team_mode():
		board.show_scores(_game, points, true, extra)
		return
	# Im Team zählt die Summe des Teams; hinter den Namen steht, wer noch lebt
	var sums: Array = []
	for team: int in points:
		sums.append({ "team": team, "name": Teams.team_name(team), "color": Teams.team_color(team), "value": points[team] })
	sums.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"] if a["value"] != b["value"] else a["team"] < b["team"])
	var rows := HudKit.Scores.rows(_game, {}, true, extra)
	for row: Dictionary in rows:
		row["value"] = ""
		row.erase("place")
	board.set_rows(rows, sums)


# --- Durchgänge und Zeit --------------------------------------------------------------------------------

class Rounds extends HudKit.Widget:
	var _left := 0.0
	var _round := 1
	var _count := 3
	var _colors: Array = []
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(150, 86)

	func show_time(left: float, round_number: int, count: int, colors: Array) -> void:
		if ceili(left) != ceili(_left) or round_number != _round or colors != _colors:
			touch()
		_left = left
		_round = round_number
		_count = count
		_colors = colors.duplicate()

	func _tick(delta: float) -> bool:
		_time += delta
		return true # der laufende Durchgang pulsiert

	func _draw() -> void:
		var hot := _left <= 10.0 and _left > 0.0
		draw_style_box(Draw.panel(Color(HudKit.RED, 0.9) if hot else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		Draw.title(self, Vector2(0, 40), Draw.time_text(_left), 32, HudKit.RED if hot else Color.WHITE, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		for i in _count:
			var at := Vector2(size.x / 2.0 + (i - (_count - 1) / 2.0) * 30.0, 64)
			draw_circle(at, 10.0, PartyTheme.INK)
			if i < _colors.size(): # gewonnen in der Farbe des Siegers
				draw_circle(at, 8.0, _colors[i])
				Draw.symbol(self, &"check", at, 5.0, Color.WHITE)
			elif i == _round - 1:
				draw_circle(at, 5.0 + sin(_time * 4.0), PartyTheme.GOLD)
				draw_arc(at, 9.0, 0, TAU, 24, PartyTheme.GOLD, 2.0, true)
			else:
				draw_arc(at, 8.0, 0, TAU, 24, Color(1, 1, 1, 0.3), 2.0, true)


# --- Patronen --------------------------------------------------------------------------------------------

class Ammo extends HudKit.Widget:
	const COUNT := 5
	var _rounds := COUNT
	var _loading := false
	var _show: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(196, 92)

	func show_rounds(count: int, loading: bool) -> void:
		if count != _rounds or loading != _loading:
			touch()
		_rounds = count
		_loading = loading

	func _tick(delta: float) -> bool:
		var moving := _loading or _rounds <= 1
		_time += delta
		for i in COUNT:
			var goal := 1.0 if i < _rounds else 0.0
			if _show[i] != goal:
				_show[i] = move_toward(_show[i], goal, delta * 5.0)
				moving = true
		return moving

	func _draw() -> void:
		var low := _rounds <= 1 and not _loading
		var border := Color(HudKit.RED, 0.6 + 0.4 * sin(_time * 7.0)) if low else HudKit.PANEL_BORDER
		draw_style_box(Draw.panel(border), Rect2(Vector2.ZERO, size))
		for i in COUNT:
			var x := 26.0 + i * 36.0
			_cartridge(Vector2(x, 50), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.13))
			if _show[i] > 0.0:
				var t := _show[i]
				draw_set_transform(Vector2(0, -(1.0 - t) * 26.0), 0.0)
				_cartridge(Vector2(x, 50), Color(0.93, 0.7, 0.28, t), Color(0.85, 0.45, 0.25, t))
				draw_set_transform(Vector2.ZERO)
		if _loading:
			Draw.text(self, Vector2(0, 86), Loc.t("lädt nach"), 12, PartyTheme.GOLD, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		elif low:
			Draw.text(self, Vector2(0, 86), Keybinds.fill(Loc.t("{reload}: nachladen")), 12, HudKit.RED.lightened(0.2), size.x, HORIZONTAL_ALIGNMENT_CENTER)

	## Eine Patrone im Stil 8×57: Hülse mit Rille und Schulter, Spitzgeschoss.
	func _cartridge(at: Vector2, brass: Color, tip: Color) -> void:
		var dark := Color(PartyTheme.INK, brass.a)
		var case := PackedVector2Array([Vector2(-7, 22), Vector2(7, 22), Vector2(7, -8), Vector2(4, -15), Vector2(-4, -15), Vector2(-7, -8)])
		var point := PackedVector2Array([Vector2(-4, -15), Vector2(4, -15), Vector2(3.4, -24), Vector2(0, -34), Vector2(-3.4, -24)])
		for shape: PackedVector2Array in [case, point]:
			for i in shape.size():
				shape[i] += at
			var edge := shape.duplicate()
			edge.append(shape[0])
			if brass.a > 0.2:
				draw_polyline(edge, dark, 3.0)
			draw_colored_polygon(shape, brass if shape.size() == 6 else tip)
		draw_rect(Rect2(at + Vector2(-8, 22), Vector2(16, 4)), brass.darkened(0.15))
		if brass.a > 0.2:
			draw_line(at + Vector2(-3.5, -6), at + Vector2(-3.5, 20), Color(1, 1, 1, 0.45 * brass.a), 2.0)
			draw_line(at + Vector2(-7, 18.5), at + Vector2(7, 18.5), dark, 1.5)


# --- Runde Karte -------------------------------------------------------------------------------------------

class Radar extends HudKit.Widget:
	const RADIUS := 76.0
	## So viele Meter zeigt der Radius.
	const REACH := 44.0
	var picture: Texture2D
	var _at := Vector2.ZERO
	var _facing := 0.0
	var _zone := Vector2.ZERO
	var _zone_radius := 60.0
	var _next_radius := 8.0
	var _active := false

	func _init() -> void:
		super()
		size = Vector2.ONE * (RADIUS * 2.0 + 8.0)

	func show_place(at: Vector2, facing: float, zone: Vector3, zone_radius: float, next_radius: float, active: bool) -> void:
		if at.distance_to(_at) > 0.1 or absf(facing - _facing) > 0.01 or zone_radius != _zone_radius or active != _active or _zone != Vector2(zone.x, zone.z):
			touch()
			_at = at
			_facing = facing
			_zone = Vector2(zone.x, zone.z)
			_zone_radius = zone_radius
			_next_radius = next_radius
			_active = active

	func _draw() -> void:
		var middle := size / 2.0
		draw_circle(middle, RADIUS + 3.0, PartyTheme.INK)
		if picture:
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			var share := REACH / 84.0 # Bild = 84 m breit
			for i in 48:
				var way := Vector2.from_angle(TAU * i / 48.0)
				points.append(middle + way * RADIUS)
				uvs.append((Vector2.ONE * 0.5 + way * share).clamp(Vector2.ZERO, Vector2.ONE))
			# Die Ecken der Karte liegen außerhalb des Kreises, der Rand innerhalb
			draw_polygon(points, PackedColorArray([Color(1, 1, 1, 0.95)]), uvs, picture)
		_ring(middle, _next_radius, Color(1, 1, 1, 0.95), 2.0, true)
		if _active:
			_ring(middle, _zone_radius, HudKit.RED, 3.0, false)
		var spot := middle + (_at / REACH).limit_length(0.95) * RADIUS
		var arrow := PackedVector2Array()
		for p: Vector2 in [Vector2(0, -9), Vector2(6.5, 7), Vector2(0, 3.5), Vector2(-6.5, 7)]:
			arrow.append(spot + p.rotated(_facing))
		var edge := arrow.duplicate()
		edge.append(arrow[0])
		draw_polyline(edge, PartyTheme.INK, 4.0)
		draw_colored_polygon(arrow, PartyTheme.GOLD)
		draw_arc(middle, RADIUS + 1.0, 0, TAU, 64, Color(HudKit.PANEL_BORDER, 0.9), 3.0, true)
		Draw.title(self, Vector2(middle.x - 10, 15), "N", 13, Color(1, 1, 1, 0.9), 20, HORIZONTAL_ALIGNMENT_CENTER)

	## Kreis der Zone, nur der Teil innerhalb der Karte.
	func _ring(middle: Vector2, radius: float, color: Color, width: float, dashed: bool) -> void:
		var steps := 72
		for i in steps:
			if dashed and i % 6 > 3:
				continue
			var a := middle + (_zone + Vector2.from_angle(TAU * i / steps) * radius) / REACH * RADIUS
			var b := middle + (_zone + Vector2.from_angle(TAU * (i + 1) / steps) * radius) / REACH * RADIUS
			if a.distance_to(middle) < RADIUS and b.distance_to(middle) < RADIUS:
				draw_line(a, b, color, width, true)


# --- Bildmitte: Fadenkreuz, Treffer, Meldung, Warnung ---------------------------------------------------------

class Center extends Control:
	var crosshair := false
	var film := false
	var danger := false
	var home := 0.0 # Richtung zur Zone auf dem Bildschirm, 0 = geradeaus
	var _big := ""
	var _small := ""
	var _color := Color.WHITE
	var _left := 0.0
	var _age := 0.0
	var _hit := 0.0
	var _bars := 0.0
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func say(big: String, small := "", color := Color.WHITE, seconds := 2.0) -> void:
		_big = big
		_small = small
		_color = color
		_left = seconds
		_age = 0.0

	func hush() -> void:
		_left = minf(_left, 0.2)

	func hit() -> void:
		_hit = 1.0

	func _process(delta: float) -> void:
		_time += delta
		_age += delta
		_left -= delta
		_hit = maxf(0.0, _hit - delta / 0.8)
		_bars = move_toward(_bars, 1.0 if film else 0.0, delta * 4.0)

	func _draw() -> void:
		var middle := size / 2.0
		if danger:
			_draw_danger(middle)
		if _bars > 0.0:
			for y: float in [0.0, size.y - 64.0 * _bars]:
				draw_rect(Rect2(0, y, size.x, 64.0 * _bars), Color(PartyTheme.INK, 0.94))
		if crosshair:
			draw_circle(middle, 2.6, PartyTheme.INK)
			draw_circle(middle, 1.6, Color.WHITE)
			for i in 4:
				var way := Vector2.from_angle(PI / 2.0 * i)
				draw_line(middle + way * 8.0, middle + way * 17.0, Color(PartyTheme.INK, 0.8), 4.5)
				draw_line(middle + way * 9.0, middle + way * 16.0, Color(1, 1, 1, 0.95), 2.0)
		if _hit > 0.0: # goldenes Kreuz
			var pop := 1.0 + pow(_hit, 4.0) * 1.1
			for i in 4:
				var way := Vector2.from_angle(PI / 4.0 + PI / 2.0 * i)
				draw_line(middle + way * 9.0 * pop, middle + way * 31.0 * pop, Color(PartyTheme.INK, minf(1.0, _hit * 3.0)), 10.0, true)
				draw_line(middle + way * 11.0 * pop, middle + way * 29.0 * pop, Color(PartyTheme.GOLD, minf(1.0, _hit * 3.0)), 5.5, true)
		if _left > 0.0:
			var alpha := clampf(minf(_left / 0.3, _age / 0.12), 0.0, 1.0)
			var pop := 1.0 + pow(1.0 - minf(_age / 0.25, 1.0), 2.0) * 0.35
			draw_set_transform(Vector2(middle.x, size.y * 0.27), 0.0, Vector2.ONE * pop)
			var wide := size.x - 120.0
			var big := 46
			while big > 24 and PartyTheme.TitleFont.get_string_size(_big, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > wide:
				big -= 2
			Draw.title(self, Vector2(-wide / 2.0, 0), _big, big, Color(_color, alpha), wide, HORIZONTAL_ALIGNMENT_CENTER)
			if _small != "":
				Draw.title(self, Vector2(-wide / 2.0, 36), _small, 22, Color(PartyTheme.SOFT, alpha), wide, HORIZONTAL_ALIGNMENT_CENTER)
			draw_set_transform(Vector2.ZERO)

	## Außerhalb der Zone: roter Rand, Pfeil zurück.
	func _draw_danger(middle: Vector2) -> void:
		var strong := Color(1.0, 0.12, 0.08, 0.5 + 0.15 * sin(_time * 6.0))
		var none := Color(strong, 0.0)
		var deep := 150.0
		for side: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x - deep, deep), Vector2(deep, deep)],
				[Vector2(0, size.y), Vector2(deep, size.y - deep), Vector2(size.x - deep, size.y - deep), size],
				[Vector2.ZERO, Vector2(deep, deep), Vector2(deep, size.y - deep), Vector2(0, size.y)],
				[Vector2(size.x, 0), size, Vector2(size.x - deep, size.y - deep), Vector2(size.x - deep, deep)]]:
			var colors := PackedColorArray()
			for p: Vector2 in side:
				colors.append(strong if p.x == 0.0 or p.y == 0.0 or p.x == size.x or p.y == size.y else none)
			draw_polygon(PackedVector2Array(side), colors)
		var way := Vector2.from_angle(home - PI / 2.0)
		var at := middle + way * (120.0 + 6.0 * sin(_time * 8.0))
		var tip := PackedVector2Array([at + way * 26.0, at + way.orthogonal() * 20.0 - way * 8.0, at, at - way.orthogonal() * 20.0 - way * 8.0])
		var edge := tip.duplicate()
		edge.append(tip[0])
		draw_polyline(edge, PartyTheme.INK, 7.0, true)
		draw_colored_polygon(tip, PartyTheme.GOLD)


# --- Meldungen ------------------------------------------------------------------------------------------------

class Feed extends HudKit.Widget:
	const LIFE := 5.0
	var _lines: Array = [] # { "left", "left_color", "right", "right_color", "zone", "time" }

	func _init() -> void:
		super()
		size = Vector2(330, 150)

	## killer "" = ohne Schützen: zone sagt, ob es die Zone war (sonst hat er das Spiel verlassen).
	func push(killer: String, killer_color: Color, victim: String, victim_color: Color, zone := false) -> void:
		_lines.push_front({ "left": killer, "left_color": killer_color, "right": victim, "right_color": victim_color, "zone": zone, "time": LIFE })
		if _lines.size() > 5:
			_lines.pop_back()
		touch()

	func texts() -> Array:
		return _lines.map(func(line: Dictionary) -> String: return "%s>%s%s" % [line["left"], line["right"], " (Zone)" if line["zone"] else ""])

	func _tick(delta: float) -> bool:
		for i in range(_lines.size() - 1, -1, -1):
			_lines[i]["time"] -= delta
			if _lines[i]["time"] <= 0.0:
				_lines.remove_at(i)
		return not _lines.is_empty()

	func _draw() -> void:
		for i in _lines.size():
			var line: Dictionary = _lines[i]
			var alpha := clampf(line["time"], 0.0, 1.0)
			var slide := pow(1.0 - minf((LIFE - line["time"]) / 0.25, 1.0), 2.0) * -60.0
			var y := i * 29.0
			var font := ThemeDB.fallback_font
			var left := Draw.fit(line["left"], font, 15, 130.0)
			var right := Draw.fit(line["right"], font, 15, 130.0)
			var left_wide := font.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x if left != "" else -8.0
			var right_wide := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_style_box(Draw.flat(Color(HudKit.PANEL_FILL, 0.82 * alpha), 7), Rect2(slide, y, left_wide + right_wide + 72.0, 25))
			if left != "":
				Draw.text(self, Vector2(slide + 10, y + 18), left, 15, Color(line["left_color"].lightened(0.35), alpha))
			_icon(Vector2(slide + left_wide + 31.0, y + 12.5), line, alpha)
			Draw.text(self, Vector2(slide + left_wide + 60.0, y + 18), right, 15, Color(line["right_color"].lightened(0.35), alpha))

	func _icon(at: Vector2, line: Dictionary, alpha: float) -> void:
		if line["left"] != "": # Gewehr
			var color := Color(1, 1, 1, alpha)
			draw_line(at + Vector2(-6, 0), at + Vector2(17, -2), color, 2.0)
			draw_line(at + Vector2(-17, 4), at + Vector2(3, 0), color, 5.0)
			draw_line(at + Vector2(-6, -4), at + Vector2(5, -5), color, 3.0)
		elif line["zone"]:
			draw_arc(at, 8.0, 0, TAU, 20, Color(HudKit.RED, alpha), 3.0, true)
		else:
			Draw.symbol(self, &"cross", at, 8.0, Color(0.7, 0.7, 0.75, alpha))
