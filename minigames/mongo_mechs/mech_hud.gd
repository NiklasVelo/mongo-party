extends Node
## Anzeigen der Mongo-Mechs im Kampf, im Stil von PartyTheme: unten links der eigene Mech als Umriss mit Lebenspunkten, unten
## rechts je Teil ein Ring mit Abklingzeit und Taste, oben Uhr und Punkte, links die Abschüsse, über jedem Gegner ein Balken.
## Das Fadenkreuz sitzt dort, wohin die Waffe zeigt; Trefferkreuz und Schadensrichtung (hit_marker.gd) wandern mit.
## Liest alles aus mongo_mechs.gd (game). Nur auf Rechnern mit Bild anlegen.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const HitMarker := preload("res://minigames/shared/hit_marker.gd")
const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")

const FUEL := Color(1.0, 0.62, 0.25)
const COOL := Color(0.45, 0.85, 1.0)

var game # mongo_mechs.gd
var marks: CanvasLayer
var board: HudKit.Board
var hull: Hull
var reticle: Reticle
var _kit: HudKit.Layer
var _clock: HudKit.Clock
var _build_clock: HudKit.Clock
var _rings: Dictionary = {} # Platz ("weapon", "arm", "module") -> HudKit.Ring
var _bars: Bars
var _feed: Feed
var _shown := {} # Ausstattung, für die Umriss und Ringe gerade gelten


static func make(new_game: Node) -> Node:
	var hud: Node = new()
	hud.name = "MechHud"
	hud.game = new_game
	new_game.add_child(hud)
	return hud


func _ready() -> void:
	# Die Balken über den Gegnern liegen unter allen anderen Anzeigen
	var under := HudKit.make(self, 0)
	under.name = "Balken"
	_bars = Bars.new()
	_bars.hud = self
	under.add_child(_bars)
	reticle = Reticle.new()
	under.add_child(reticle)
	_kit = HudKit.make(self)
	_clock = _kit.add(HudKit.Clock.new(" "), HudKit.TOP)
	_clock.add_to_group(HudKit.TOP_GROUP) # „Du schaust zu“ rückt darunter
	_build_clock = _kit.add(HudKit.Clock.new("Bauen"), HudKit.TOP, Vector2(320, 0)) # neben der Auswahl, über dem eigenen Mech # loc
	board = HudKit.Board.new()
	board.title = "Punkte" # loc
	board.width = 264.0
	board.row_height = 28.0
	board.max_height = 400.0
	_kit.add(board, HudKit.TOP_RIGHT)
	hull = _kit.add(Hull.new(), HudKit.BOTTOM_LEFT)
	_rings["module"] = _kit.add(HudKit.Ring.new(&"bolt", &"interact", COOL), HudKit.BOTTOM_RIGHT)
	_rings["arm"] = _kit.add(HudKit.Ring.new(&"bolt", &"aim", PartyTheme.GOLD), HudKit.BOTTOM_RIGHT, Vector2(-88, 0))
	_rings["weapon"] = _kit.add(HudKit.Ring.new(&"bolt", &"primary", FUEL), HudKit.BOTTOM_RIGHT, Vector2(-176, 0))
	_feed = _kit.add(Feed.new(), HudKit.TOP_LEFT, Vector2(0, 4))
	marks = HitMarker.make(self)
	marks.hit_sound = "" # den Trefferton macht mongo_mechs.gd
	marks.arc_radius = 130.0
	update()


## Jedes Bild.
func update() -> void:
	var fight: bool = game._state == game.State.FIGHT
	var own: bool = game._own_alive()
	_build_clock.visible = game._state == game.State.BUILD
	_build_clock.set_time(game._time_left)
	_clock.visible = fight
	_clock.set_time(game._time_left)
	_clock.set_caption(tr("noch %d Mechs") % game._alive.size())
	board.visible = fight or game._state == game.State.END
	hull.visible = own
	for ring: HudKit.Ring in _rings.values():
		ring.visible = own
	reticle.visible = false
	_bars.visible = fight
	if board.visible:
		_update_board()
	if own:
		_update_own()
	else:
		marks.center_offset = Vector2.ZERO


func _update_board() -> void:
	var points := {}
	var extra := {}
	for id: int in game.players:
		points[id] = roundi(float(game._score.get(id, 0.0)))
		var stars: Array = []
		for i in mini(3, int(game._kills.get(id, 0))): # je Abschuss ein Stern
			stars.append([&"star", PartyTheme.GOLD])
		extra[id] = { "out": not game._alive.has(id), "marks": stars }
	board.show_scores(game, points, true, extra)


func _update_own() -> void:
	var own: PlayerAvatar = game._avatars.local_avatar
	var id := own.player_id
	var loadout: Dictionary = game._loadouts.get(id, {})
	var stats := Parts.stats(loadout)
	if loadout != _shown:
		_shown = loadout.duplicate()
		_dress_rings(loadout, stats)
		hull.set_mech(loadout, NetworkManager.get_player_color(id))
	hull.set_hp(float(game._hp.get(id, 0.0)), float(game._max_hp.get(id, 1.0)))
	var cooldown: float = float(stats["cooldown"]) / game._modules.fire_factor(id)
	var quick := cooldown < 0.3 # Dauerfeuer: Der Ring bliebe sonst dauernd leer und blitzte
	(_rings["weapon"] as HudKit.Ring).set_cooldown(0.0 if quick else game._fire_cooldown, cooldown)
	var arm_time := Parts.PUNCH_COOLDOWN if stats["action"] == "punch" else Parts.DASH_COOLDOWN
	(_rings["arm"] as HudKit.Ring).set_cooldown(game._arm_cooldown if stats["action"] != "" else 0.0, arm_time)
	var kind: String = game._modules.kind_of(id)
	(_rings["module"] as HudKit.Ring).set_cooldown(game._modules.wait_left(), float(Parts.MODULES.get(kind, {}).get("cooldown", 1.0)))
	# Fadenkreuz: dort, wohin die Waffe gerade zeigt (Mündung + ein Stück voraus)
	marks.center_offset = Vector2.ZERO
	var weapon: Dictionary = stats["weapon"]
	var camera: Camera3D = game._camera.camera
	if camera == null or weapon["melee"]:
		return
	var yaw: float = game._camera.yaw
	var point: Vector3 = game.muzzle(own.global_position, yaw, stats) + Parts.forward(yaw) * minf(18.0, float(weapon["reach"]))
	if camera.is_position_behind(point):
		return
	var at := camera.unproject_position(point)
	reticle.visible = true
	reticle.position = at - reticle.size / 2.0
	reticle.set_state(0.0 if quick else game._fire_cooldown / maxf(cooldown, 0.01), loadout.get("weapon", "") == "schrot")
	marks.center_offset = at - get_viewport().get_visible_rect().size / 2.0


## Symbol, Farbe und Taste je Teil. Arme ohne Taste (Schild, Reparatur, Ladearm) wirken von selbst: Ring ohne Tastenkappe.
func _dress_rings(loadout: Dictionary, stats: Dictionary) -> void:
	for slot: String in _rings:
		var ring: HudKit.Ring = _rings[slot]
		ring.symbol = Icons.of(str(loadout.get(slot, "")))
		if slot == "arm":
			ring.action = &"aim" if stats["action"] != "" else &""
			ring.color = PartyTheme.GOLD if stats["action"] != "" else HudKit.GREEN
		ring.touch()


# --- Ereignisse ------------------------------------------------------------------------------------

func shot() -> void:
	reticle.kick()


## Eigener Treffer mit so viel Schaden.
func hit(dealt: float) -> void:
	marks.hit(false, 0.8 + dealt / 40.0)


func hurt(from: Vector3, dealt: float) -> void:
	marks.hurt(from, 0.5 + dealt / 25.0)
	hull.shake()


## Abschuss in die Liste links. attacker -1 = niemand, dann steht text da.
func out(attacker: int, victim: int, text := "") -> void:
	if attacker == game.local_id() and attacker != victim:
		marks.hit(true)
	if text != "":
		_feed.push([text, Color.WHITE], [], victim == game.local_id())
		return
	_feed.push([game.get_player_name(attacker), _name_color(attacker)], [game.get_player_name(victim), _name_color(victim)],
			game.local_id() in [attacker, victim])


static func _name_color(id: int) -> Color:
	return NetworkManager.get_player_color(id).lerp(Color.WHITE, 0.35)


func hide_all() -> void:
	for layer: CanvasLayer in find_children("*", "CanvasLayer", true, false):
		layer.hide()


class Tint:
	## Grün bei voller Gesundheit, über Gelb zu Rot.
	static func of(share: float) -> Color:
		var yellow := Color(1.0, 0.82, 0.28)
		return HudKit.RED.lerp(yellow, clampf(share * 2.0, 0.0, 1.0)) if share < 0.5 else yellow.lerp(HudKit.GREEN, (share - 0.5) * 2.0)


# --- Symbole ---------------------------------------------------------------------------------------

## Gezeichnete Symbole der Teile: Icons.of("rakete") gibt eine Funktion für HudKit.Draw.symbol().
class Icons:
	static func of(id: String) -> Variant:
		if id == "schild":
			return &"shield"
		if not SHAPES.has(id):
			return &"bolt"
		return func(node: CanvasItem, at: Vector2, radius: float, color: Color) -> void: draw(node, SHAPES[id], at, radius, color)

	## Je Teil Vielecke im Bereich -1 bis 1; ein führendes Vector2.INF macht daraus eine dunkle Aussparung.
	const SHAPES := {
		"mg": [[Vector2(-1, -0.45), Vector2(0.95, -0.45), Vector2(0.95, -0.2), Vector2(-1, -0.2)], [Vector2(-1, -0.12), Vector2(1, -0.12), Vector2(1, 0.12), Vector2(-1, 0.12)],
				[Vector2(-1, 0.2), Vector2(0.95, 0.2), Vector2(0.95, 0.45), Vector2(-1, 0.45)], [Vector2(-1, -0.65), Vector2(-0.3, -0.65), Vector2(-0.3, 0.65), Vector2(-1, 0.65)]],
		"rakete": [[Vector2(0.95, -0.95), Vector2(0.75, -0.1), Vector2(-0.1, 0.75), Vector2(-0.75, 0.1), Vector2(0.1, -0.75)],
				[Vector2(-0.1, -0.6), Vector2(-0.75, -0.35), Vector2(-0.6, 0.0)], [Vector2(0.6, 0.1), Vector2(0.35, 0.75), Vector2(0.0, 0.6)],
				[Vector2(-0.55, 0.25), Vector2(-0.25, 0.55), Vector2(-0.98, 0.98)]],
		"schrot": [[Vector2(-1, -0.2), Vector2(-0.2, -0.3), Vector2(-0.2, 0.3), Vector2(-1, 0.2)], [Vector2(0.0, -0.12), Vector2(0.26, -0.12), Vector2(0.26, 0.12), Vector2(0.0, 0.12)],
				[Vector2(0.3, -0.5), Vector2(0.56, -0.58), Vector2(0.62, -0.34), Vector2(0.36, -0.26)], [Vector2(0.36, 0.26), Vector2(0.62, 0.34), Vector2(0.56, 0.58), Vector2(0.3, 0.5)],
				[Vector2(0.7, -0.12), Vector2(0.96, -0.12), Vector2(0.96, 0.12), Vector2(0.7, 0.12)], [Vector2(0.66, -0.9), Vector2(0.92, -0.96), Vector2(0.96, -0.7), Vector2(0.72, -0.66)],
				[Vector2(0.72, 0.66), Vector2(0.96, 0.7), Vector2(0.92, 0.96), Vector2(0.66, 0.9)]],
		"plasma": [[Vector2(0, -0.95), Vector2(0.67, -0.67), Vector2(0.95, 0), Vector2(0.67, 0.67), Vector2(0, 0.95), Vector2(-0.67, 0.67), Vector2(-0.95, 0), Vector2(-0.67, -0.67)],
				[Vector2.INF, Vector2(0.15, -0.6), Vector2(-0.45, 0.1), Vector2(-0.05, 0.1), Vector2(-0.15, 0.6), Vector2(0.45, -0.1), Vector2(0.05, -0.1)]],
		"hammer": [[Vector2(-0.95, -0.35), Vector2(-0.35, -0.95), Vector2(0.45, -0.15), Vector2(-0.15, 0.45)], [Vector2(0.1, -0.02), Vector2(0.98, 0.76), Vector2(0.76, 0.98), Vector2(-0.02, 0.1)]],
		"faust": [[Vector2(-0.5, -0.75), Vector2(0.3, -0.9), Vector2(0.85, -0.5), Vector2(0.85, 0.15), Vector2(0.45, 0.45), Vector2(-0.4, 0.45), Vector2(-0.6, 0.0)],
				[Vector2(-0.95, -0.3), Vector2(-0.5, -0.4), Vector2(-0.3, 0.1), Vector2(-0.7, 0.25)], [Vector2(-0.4, 0.55), Vector2(0.45, 0.55), Vector2(0.45, 0.92), Vector2(-0.4, 0.92)]],
		"duese": [[Vector2(-0.45, -0.95), Vector2(0.45, -0.95), Vector2(0.62, 0.05), Vector2(-0.62, 0.05)], [Vector2(-0.5, 0.18), Vector2(0.5, 0.18), Vector2(0.28, 0.6), Vector2(0, 1), Vector2(-0.28, 0.6)]],
		"reparatur": [[Vector2(-0.98, 0.7), Vector2(-0.7, 0.98), Vector2(0.3, 0.1), Vector2(-0.1, -0.3)], [Vector2(-0.1, -0.35), Vector2(0.05, -0.85), Vector2(0.45, -0.98), Vector2(0.25, -0.45),
				Vector2(0.45, -0.25), Vector2(0.98, -0.45), Vector2(0.85, -0.05), Vector2(0.35, 0.1)]],
		"lader": [[Vector2(-0.85, 0.95), Vector2(-0.85, -0.3), Vector2(-0.6, -0.9), Vector2(-0.35, -0.3), Vector2(-0.35, 0.95)], [Vector2(-0.25, 0.95), Vector2(-0.25, -0.3), Vector2(0, -0.9), Vector2(0.25, -0.3), Vector2(0.25, 0.95)],
				[Vector2(0.35, 0.95), Vector2(0.35, -0.3), Vector2(0.6, -0.9), Vector2(0.85, -0.3), Vector2(0.85, 0.95)]],
		"kuppel": [[Vector2(-0.98, 0.45), Vector2(-0.88, -0.1), Vector2(-0.5, -0.62), Vector2(0, -0.8), Vector2(0.5, -0.62), Vector2(0.88, -0.1), Vector2(0.98, 0.45)],
				[Vector2.INF, Vector2(-0.62, 0.45), Vector2(-0.5, 0.0), Vector2(0, -0.38), Vector2(0.5, 0.0), Vector2(0.62, 0.45)], [Vector2(-1, 0.55), Vector2(1, 0.55), Vector2(1, 0.8), Vector2(-1, 0.8)]],
		"schock": [[Vector2(0, -0.98), Vector2(0.24, -0.34), Vector2(0.92, -0.36), Vector2(0.38, 0.06), Vector2(0.6, 0.76), Vector2(0, 0.36), Vector2(-0.6, 0.76), Vector2(-0.38, 0.06), Vector2(-0.92, -0.36), Vector2(-0.24, -0.34)]],
		"drohne": [[Vector2(-0.35, -0.25), Vector2(0.35, -0.25), Vector2(0.45, 0.2), Vector2(0.15, 0.55), Vector2(-0.15, 0.55), Vector2(-0.45, 0.2)], [Vector2(-0.98, -0.62), Vector2(-0.18, -0.62), Vector2(-0.18, -0.4), Vector2(-0.98, -0.4)],
				[Vector2(0.18, -0.62), Vector2(0.98, -0.62), Vector2(0.98, -0.4), Vector2(0.18, -0.4)]],
		"minen": [[Vector2(-0.95, 0.6), Vector2(-0.7, 0.05), Vector2(0.7, 0.05), Vector2(0.95, 0.6)], [Vector2(-0.35, -0.02), Vector2(-0.25, -0.35), Vector2(0.25, -0.35), Vector2(0.35, -0.02)], [Vector2(-0.12, -0.45), Vector2(0.12, -0.45), Vector2(0.12, -0.8), Vector2(-0.12, -0.8)]],
		"turbo": [[Vector2(-0.9, -0.8), Vector2(-0.4, -0.8), Vector2(0.25, 0), Vector2(-0.4, 0.8), Vector2(-0.9, 0.8), Vector2(-0.25, 0)], [Vector2(-0.1, -0.8), Vector2(0.35, -0.8), Vector2(1, 0), Vector2(0.35, 0.8), Vector2(-0.1, 0.8), Vector2(0.55, 0)]],
	}

	static func draw(node: CanvasItem, parts: Array, at: Vector2, radius: float, color: Color) -> void:
		for outline: bool in [true, false]:
			for part: Array in parts:
				var hole: bool = part[0] == Vector2.INF
				var shape := PackedVector2Array()
				for corner: Vector2 in part:
					if corner != Vector2.INF:
						shape.append(at + corner * radius)
				if outline:
					shape.append(shape[0])
					node.draw_polyline(shape, PartyTheme.INK, maxf(2.5, radius * 0.3))
				else:
					node.draw_colored_polygon(shape, PartyTheme.INK if hole else color)


# --- Eigener Mech -------------------------------------------------------------------------------------

## Umriss des eigenen Mechs mit Lebenspunkten; Verluste laufen hell nach, bei wenig pocht der Rand rot.
class Hull extends HudKit.Widget:
	const CELLS := 16
	var _loadout: Dictionary = {}
	var _color := Color.WHITE
	var _hp := 1.0
	var _most := 1.0
	var _trail := 1.0
	var _wait := 0.0
	var _shake := 0.0
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(348, 104)

	func set_mech(loadout: Dictionary, color: Color) -> void:
		_loadout = loadout
		_color = color
		_trail = 1.0
		touch()

	func set_hp(hp: float, most: float) -> void:
		if hp == _hp and most == _most:
			return
		if hp < _hp:
			_wait = 0.35
		_hp = hp
		_most = maxf(1.0, most)
		touch()

	func shake() -> void:
		_shake = 1.0
		touch()

	func share() -> float:
		return clampf(_hp / _most, 0.0, 1.0)

	func _tick(delta: float) -> bool:
		_time += delta
		_wait -= delta
		_shake = maxf(0.0, _shake - delta * 3.0)
		var goal := share()
		if _trail < goal:
			_trail = goal
		elif _wait <= 0.0 and _trail > goal:
			_trail = maxf(goal, _trail - delta * 0.8)
		return _shake > 0.0 or _trail > goal or goal < 0.3

	func _draw() -> void:
		var low := share() < 0.3
		var tint := Tint.of(share())
		var pulse := 0.5 + 0.5 * sin(_time * 8.0)
		draw_style_box(HudKit.Draw.panel(Color(HudKit.RED, 0.5 + 0.5 * pulse) if low else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		var shift := Vector2(sin(_time * 70.0), cos(_time * 57.0)) * 4.0 * _shake
		draw_style_box(HudKit.Draw.flat(Color(0.2, 0.14, 0.3, 0.9), 8), Rect2(8, 8, 88, size.y - 16))
		_draw_mech(Vector2(52, 52) + shift, _color.lerp(Color(1.0, 0.25, 0.2), _shake * 0.7 + (0.35 * pulse if low else 0.0)))
		HudKit.Draw.title(self, Vector2(110, 46), str(ceili(_hp)), 36, tint.lerp(Color.WHITE, 0.25 + 0.5 * _shake))
		var wide := PartyTheme.TitleFont.get_string_size(str(ceili(_hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
		HudKit.Draw.title(self, Vector2(118 + wide, 46), "/ %d" % roundi(_most), 18, PartyTheme.SOFT)
		var bar := Rect2(110, 60, size.x - 124, 28)
		draw_style_box(HudKit.Draw.flat(Color(PartyTheme.INK, 0.85), 6), bar.grow(3))
		var step := bar.size.x / CELLS
		for i in CELLS:
			# Zellen schräg wie Panzerplatten; die angebrochene Zelle füllt sich anteilig
			var fill := clampf(share() * CELLS - i, 0.0, 1.0)
			var lost := clampf(_trail * CELLS - i, 0.0, 1.0)
			_cell(bar, i, step, 1.0, Color(0.3, 0.24, 0.42, 0.7))
			if lost > fill:
				_cell(bar, i, step, lost, Color(1.0, 0.93, 0.75))
			if fill > 0.0:
				_cell(bar, i, step, fill, tint)
				_cell(Rect2(bar.position, Vector2(bar.size.x, 8)), i, step, fill, Color(1, 1, 1, 0.3))

	func _cell(bar: Rect2, index: int, step: float, fill: float, color: Color) -> void:
		var left := bar.position.x + index * step + 1.0
		var right := left + (step - 3.0) * fill
		draw_colored_polygon(PackedVector2Array([Vector2(left + 3.0, bar.position.y), Vector2(right + 3.0, bar.position.y), Vector2(right, bar.end.y), Vector2(left, bar.end.y)]), color)

	## Umriss von hinten, wie man seinen Mech sieht: Beine und Waffe nach den gewählten Teilen.
	func _draw_mech(at: Vector2, color: Color) -> void:
		var dark := color.darkened(0.35)
		match str(_loadout.get("legs", "")):
			"ketten":
				for x: float in [-20.0, 8.0]:
					_plate(at + Vector2(x, 14), Vector2(12, 20), dark)
			"raeder":
				for x: float in [-22.0, 22.0]:
					draw_circle(at + Vector2(x * 0.75, 25), 11.0, PartyTheme.INK)
					draw_circle(at + Vector2(x * 0.75, 25), 8.5, dark)
					draw_circle(at + Vector2(x * 0.75, 25), 3.5, color)
			"spinne":
				for side: float in [-1.0, 1.0]:
					for reach: float in [16.0, 27.0]:
						var knee := at + Vector2(side * reach, 8)
						for pass_index in 2:
							draw_polyline(PackedVector2Array([at + Vector2(side * 8, 14), knee, knee + Vector2(side * 4, 26)]), PartyTheme.INK if pass_index == 0 else dark, 8.0 if pass_index == 0 else 4.5)
			"stampfer":
				for x: float in [-19.0, 4.0]:
					_plate(at + Vector2(x, 12), Vector2(15, 24), dark)
			_:
				for x: float in [-15.0, 6.0]:
					_plate(at + Vector2(x, 12), Vector2(9, 18), dark)
					_plate(at + Vector2(x - 2, 29), Vector2(13, 6), color)
		_plate(at + Vector2(-17, -14), Vector2(34, 28), color) # Rumpf
		_plate(at + Vector2(-9, -8), Vector2(18, 14), dark)
		draw_circle(at + Vector2(0, -23), 10.5, PartyTheme.INK) # Pilot
		draw_circle(at + Vector2(0, -23), 8.0, Color(1.0, 0.84, 0.68))
		_plate(at + Vector2(-32, -12), Vector2(11, 26), dark) # Arm links, Waffe rechts
		_plate(at + Vector2(21, -14), Vector2(11, 14), dark)
		if _loadout.get("weapon", "") == "hammer":
			_plate(at + Vector2(24, -34), Vector2(5, 24), dark)
			_plate(at + Vector2(16, -40), Vector2(21, 11), color)
		else:
			_plate(at + Vector2(23.5, -32), Vector2(6, 20), color)

	func _plate(at: Vector2, extent: Vector2, color: Color) -> void:
		draw_rect(Rect2(at, extent).grow(2.0), PartyTheme.INK)
		draw_rect(Rect2(at, extent), color)


# --- Fadenkreuz ------------------------------------------------------------------------------------------

## Punkt mit vier Winkeln, dazu ein Bogen, der sich beim Nachladen füllt. Schrot: weiter offen.
class Reticle extends HudKit.Widget:
	var _reload := 0.0
	var _wide := false
	var _kick := 0.0

	func _init() -> void:
		super()
		size = Vector2(84, 84)

	func set_state(reload: float, wide: bool) -> void:
		reload = clampf(reload, 0.0, 1.0)
		if reload != _reload or wide != _wide:
			_reload = reload
			_wide = wide
			touch()

	func kick() -> void:
		_kick = 1.0
		touch()

	func _tick(delta: float) -> bool:
		if _kick <= 0.0:
			return false
		_kick = maxf(0.0, _kick - delta * 7.0)
		return true

	func _draw() -> void:
		var middle := size / 2.0
		var gap := (19.0 if _wide else 12.0) + 6.0 * _kick
		var ready := _reload <= 0.0
		var tint := Color.WHITE if ready else Color(1, 1, 1, 0.65)
		for pass_index in 2:
			var ink := pass_index == 0
			for i in 4:
				var way := Vector2.from_angle(PI / 4.0 + PI / 2.0 * i)
				var corner := middle + way * gap * 1.41
				var along := Vector2(-signf(way.x), 0) * 8.0
				var down := Vector2(0, -signf(way.y)) * 8.0
				draw_polyline(PackedVector2Array([corner + along, corner, corner + down]), PartyTheme.INK if ink else tint, 5.0 if ink else 2.2)
			draw_circle(middle, 3.6 if ink else 2.0, PartyTheme.INK if ink else tint)
		if not ready:
			draw_arc(middle, gap + 13.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - _reload), 36, PartyTheme.INK, 6.0, true)
			draw_arc(middle, gap + 13.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - _reload), 36, PartyTheme.GOLD, 3.0, true)


# --- Balken über den Gegnern ---------------------------------------------------------------------------------

class Bars extends HudKit.Widget:
	var hud: Node
	var _trail: Dictionary = {} # Spieler -> nachlaufender Anteil

	func _ready() -> void:
		super()
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _tick(delta: float) -> bool:
		for id: int in hud.game._alive:
			var now := _share(id)
			_trail[id] = maxf(now, float(_trail.get(id, now)) - delta * 0.7)
		return true # die Mechs bewegen sich immer

	func _share(id: int) -> float:
		return clampf(float(hud.game._hp.get(id, 0.0)) / maxf(1.0, float(hud.game._max_hp.get(id, 1.0))), 0.0, 1.0)

	func _draw() -> void:
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		var game = hud.game
		for id: int in game._alive:
			if id == game.local_id():
				continue
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			if avatar == null:
				continue
			var head := avatar.global_position + Vector3.UP * (float(Parts.stats(game._loadouts.get(id, {}))["top"]) + 0.2)
			if camera.is_position_behind(head):
				continue
			var near := clampf(18.0 / maxf(1.0, camera.global_position.distance_to(head)), 0.55, 1.0)
			var extent := Vector2(76, 11) * near
			var at := camera.unproject_position(head) + Vector2(-extent.x / 2.0, -34.0)
			var share := _share(id)
			var frame := Rect2(at, extent)
			draw_rect(frame.grow(2.5), PartyTheme.INK)
			if game._same_team(id, game.local_id()):
				draw_rect(frame.grow(3.5), COOL, false, 1.5)
			draw_rect(frame, Color(0.3, 0.24, 0.42))
			draw_rect(Rect2(at, Vector2(extent.x * float(_trail.get(id, share)), extent.y)), Color(1.0, 0.93, 0.75))
			var tint := Tint.of(share)
			draw_rect(Rect2(at, Vector2(extent.x * share, extent.y)), tint)
			draw_rect(Rect2(at, Vector2(extent.x * share, extent.y * 0.35)), Color(1, 1, 1, 0.3))
			for i in range(1, 4):
				var x := at.x + extent.x * i / 4.0
				draw_line(Vector2(x, at.y), Vector2(x, frame.end.y), Color(PartyTheme.INK, 0.8), 1.5)


# --- Abschüsse ------------------------------------------------------------------------------------------------

## Letzte Abschüsse: Schütze, Kreuz, Opfer in Spielerfarben; die eigenen mit hellem Rand.
class Feed extends HudKit.Widget:
	const SHOW := 5.0
	const MOST := 5
	var _rows: Array = [] # { "a", "b": [Text, Farbe] oder leer, "own", "left" }

	func _init() -> void:
		super()
		size = Vector2(340, MOST * 32)

	func push(a: Array, b: Array, own: bool) -> void:
		_rows.append({ "a": a, "b": b, "own": own, "left": SHOW })
		if _rows.size() > MOST:
			_rows.pop_front()
		touch()

	func _tick(delta: float) -> bool:
		if _rows.is_empty():
			return false
		for i in range(_rows.size() - 1, -1, -1):
			_rows[i]["left"] -= delta
			if _rows[i]["left"] <= 0.0:
				_rows.remove_at(i)
		return true

	func _draw() -> void:
		for i in _rows.size():
			var row: Dictionary = _rows[i]
			var fade := clampf(row["left"] / 0.6, 0.0, 1.0)
			var slide := pow(clampf((row["left"] - SHOW + 0.25) / 0.25, 0.0, 1.0), 2.0) * -60.0
			var font := PartyTheme.TitleFont
			var wide_a := minf(140.0 if not row["b"].is_empty() else 310.0, font.get_string_size(row["a"][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 2.0)
			var wide_b := 0.0 if row["b"].is_empty() else minf(140.0, font.get_string_size(row["b"][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 2.0)
			var box := Rect2(slide, i * 32, wide_a + 20.0 + (wide_b + 28.0 if wide_b > 0.0 else 0.0), 28)
			draw_style_box(HudKit.Draw.flat(Color(HudKit.PANEL_FILL, 0.8 * fade), 7, Color(1, 1, 1, 0.75 * fade) if row["own"] else Color.TRANSPARENT, 1 if row["own"] else 0), box)
			HudKit.Draw.title(self, box.position + Vector2(10, 20), row["a"][0], 16, Color(row["a"][1], fade), wide_a)
			if wide_b > 0.0:
				HudKit.Draw.symbol(self, &"cross", box.position + Vector2(24.0 + wide_a, 14), 7.0, Color(HudKit.RED, fade))
				HudKit.Draw.title(self, box.position + Vector2(38.0 + wide_a, 20), row["b"][0], 16, Color(row["b"][1], fade), wide_b)
