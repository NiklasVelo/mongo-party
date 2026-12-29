extends RefCounted
## Besondere Lagen von „Mongo Royale“ für tools/modus_schau.tscn: Flugbahn der Granate vor dem Wurf, Fallschirm, z. B.:
##   … -- --modus battle_royale --spieler 4 --ohne-bot --lagen granate_frei,granate_haus,granate_wurf --zeiten 0.3
##   granate_frei    auf freiem Feld gehalten
##   granate_haus    in der Kleinstadt auf eine Hauswand gezielt
##   granate_wurf    gerade losgelassen: Die Granate fliegt, die Bahn ist weg
##   schirm          am Fallschirm über der Stadt, mit dem Hinweis auf den Schutz bis zur Landung
## Optik (feste Kameras, ohne Anzeigen, je Bild mit Zeichenaufrufen und Dreiecken im Log, „MESSUNG“):
##   insel           die ganze Insel von oben        ort_KENNUNG   ein Ort (Kennungen: br_places.gd), z. B. ort_harbor
##   haus_giebel, haus_stock, haus_western           Häuser von innen
##   flug            alle auf den Tragflächen        kiste         Kiste, Lootdrop und Waffen aller Stufen am Boden
## Aus Sicht des Spielers, mit Anzeigen:
##   gefecht         Gefecht aller Spieler auf dem Marktplatz (--spieler 12)
##   zone            vor dem Zonenrand               karte         am Schirm, die große Karte
##   menue, menue_turbo  Vorlagen der Menübilder (mit --ohne-text)
##   schluss         Runde entschieden, danach das Schlussbild (--zeiten 1,4)


const Rules := preload("res://minigames/battle_royale/br_rules.gd")

## Feste Kameras: [Standort, Blickpunkt, Höhe über dem Boden statt über null?]
const VIEWS := {
	"insel": [Vector3(0, 178, 112), Vector3(0, -8, 10), false],
	"ort_town": [Vector3(-24, 13, 37), Vector3(3, 3, -4), true],
	"ort_forest": [Vector3(-40, 8, -40), Vector3(-72, 2, -62), true],
	"ort_mountain": [Vector3(44, 12, -34), Vector3(78, 9, -72), true],
	"ort_lake": [Vector3(3, 7, -88), Vector3(30, 1, -108), true],
	"ort_western": [Vector3(-54, 6, 74), Vector3(-82, 2, 74), true],
	"ort_harbor": [Vector3(46, 14, 66), Vector3(84, 1, 100), true],
	"haus_giebel": [Vector3(-11.6, 2.3, -12.0), Vector3(-17.5, 0.7, -18.0), true],
	"haus_stock": [Vector3(15.0, 1.9, -11.4), Vector3(14.6, 1.2, -19.0), true],
	"haus_western": [Vector3(-67.0, 2.2, 67.2), Vector3(-73.0, 0.8, 60.8), true],
	"flug": [Vector3(15, 7, -16), Vector3(0, 0, 1), true],
	"kiste": [Vector3(26, 2.6, -98.2), Vector3(26, 0.5, -104.5), true],
}


static func lage(game: Minigame, name: String) -> void:
	if VIEWS.has(name):
		await _view(game, name)
		return
	if name.begins_with("menue"):
		await _menu_picture(game, name == "menue_turbo")
		return
	if name in ["gefecht", "zone", "karte", "schluss"]:
		await _player_view(game, name)
		return
	var town := name == "granate_haus"
	var at := Vector2(-12.5, -1) if town else Vector2(26, -104)
	for id: int in game.players:
		game._phase[id] = game.Phase.GROUND
		var pos := Vector3(at.x, 0, at.y) + (Vector3.ZERO if id == 1 else Vector3(id * 2.5 - 8.0, 0, -13))
		pos.y = game._map.ground_y(pos.x, pos.z) + 0.05
		game._avatars.force_position(id, pos)
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		avatar.global_position = pos
		if id != 1:
			avatar.remote_motion = null
			avatar._snapshots.clear()
			avatar.apply_remote(pos, 0.0, "idle")
	game._clock = 30.0
	game._own_air = true
	if name == "schirm":
		game._phase[1] = game.Phase.CHUTE
		game._air_time[1] = 5.0
		game._own_chute = true
		var high := Vector3(at.x, 22, at.y)
		game._avatars.force_position(1, high)
		game._avatars.local_avatar.global_position = high
		await _wait(game, 1.5)
		return
	game._land()
	game._combat.fighters[1].take_in(preload("res://minigames/battle_royale/br_rules.gd").make_item("grenade", -1, 3))
	game._camera.yaw = PI if town else 0.15
	game._camera.pitch = 0.1 if town else -0.12 # so weit nach unten, dass man den Aufprall sieht
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(game, 1.5)
	game._camera.snap_to_target()
	Input.action_press(&"primary")
	game._combat._trigger = true
	game._combat._clicked = true
	await _wait(game, 0.3)
	if name == "granate_wurf":
		game._combat._trigger = false


static func _wait(game: Minigame, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await game.get_tree().process_frame
		left -= game.get_process_delta_time()


# --- Optik ----------------------------------------------------------------------------------------

## Figur hinstellen (gelandet), Blick auf to.
static func put(game: Minigame, id: int, at: Vector2, to: Vector2, anim := "idle", lift := 0.0) -> void:
	var pos := Vector3(at.x, game._map.ground_y(at.x, at.y) + 0.05 + lift, at.y)
	var facing := atan2(-(to.x - at.x), -(to.y - at.y))
	game._phase[id] = game.Phase.GROUND
	game._avatars.force_position(id, pos)
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	avatar.global_position = pos
	avatar.facing = facing
	if id == game.local_id():
		game._own_air = false
		avatar.set_physics_process(false)
		avatar.character.rotation.y = facing
		avatar.character.anim = anim
	else:
		avatar.remote_motion = null
		avatar._snapshots.clear()
		avatar.apply_remote(pos, facing, anim)
	avatar.character.rotation.x = 0.0
	avatar.character.anim = anim


static func give(game: Minigame, id: int, kind: String, rarity: int) -> void:
	game._combat.fighters[id].take_in(Rules.make_item(kind, rarity))


static func _view(game: Minigame, name: String) -> void:
	var spot: Array = VIEWS[name]
	var from: Vector3 = spot[0]
	var to: Vector3 = spot[1]
	game._clock = 30.0
	for id: int in game.players: # aus dem Bild
		put(game, id, Vector2(118 - id * 0.8, -118), Vector2.ZERO)
	if name == "flug":
		game._clock = 9.0
		for id: int in game.players:
			game._phase[id] = game.Phase.PLANE
		var frame := Transform3D(Basis(Vector3.UP, game._route_yaw()), game._plane_position(9.0))
		from = frame * from
		to = frame * to
	elif spot[2]:
		from.y += game._map.ground_y(from.x, from.z)
		to.y += game._map.ground_y(to.x, to.z)
	if name == "kiste":
		for i in 5:
			var kinds := ["pistol", "smg", "shotgun", "sniper", "rocket"]
			game._loot.spill([Rules.make_item(kinds[i], i)], Vector3(22.0 + i * 2.0, game._map.ground_y(26, -104), -103.0), PI / 2.0)
		var more := ["grenade", "bandage", "medkit", "shield"]
		for i in 4:
			game._loot.spill([Rules.make_item(more[i], -1)], Vector3(23.0 + i * 2.0, game._map.ground_y(26, -104), -101.4), PI / 2.0)
		var y: float = game._map.ground_y(26, -104)
		game._loot._add_chest(900, Vector3(24.6, y, -105.6))
		game._loot._add_chest(901, Vector3(27.4, y, -105.6))
		game._loot._open(901, false)
		game._loot._on_drop(1000, Vector3(30.5, y, -107.5), 0.0, false)
	var view := Camera3D.new()
	game.add_child(view)
	view.fov = 60.0
	view.far = 900.0
	view.look_at_from_position(from, to)
	view.make_current()
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	_measure(game, name)
	await _wait(game, 0.4)
	if name == "flug":
		game._clock = 9.0


static func _player_view(game: Minigame, name: String) -> void:
	game._zone.centers.assign([Vector2.ZERO, Vector2(6, 4), Vector2(2, 0), Vector2(0, 2), Vector2(0, 2)])
	var kinds := ["rifle", "smg", "shotgun", "rifle", "sniper", "pistol", "rocket", "smg", "rifle", "shotgun", "smg", "rifle"]
	var stage := Stage.new()
	stage.game = game
	match name:
		"gefecht":
			game._clock = 60.0
			var spots := [Vector2(-1, 10.5), Vector2(-9, -9), Vector2(9.5, -9), Vector2(3.4, -14), Vector2(-3.4, 13), Vector2(-4, -11), Vector2(4.2, -3.5),
					Vector2(-5, -3), Vector2(7.5, 3), Vector2(-8.5, 3), Vector2(1.4, -7), Vector2(5.5, -11)]
			for i in game.players.size():
				put(game, game.players[i], spots[i], Vector2(0, -4) if i == 0 else spots[(i + 4) % spots.size()], "aim")
				give(game, game.players[i], kinds[i], [2, 3, 1, 4, 3, 0, 4, 1, 3, 2, 0, 2][i])
			game._camera.yaw = 0.05
			game._camera.pitch = -0.12
			stage.fighting = true
		"zone":
			game._loot._drop_times.clear()
			game._clock = 150.0
			var middle: Vector2 = game._zone.circle(150.0)[0]
			var edge: float = game._zone.circle(150.0)[1]
			for i in game.players.size():
				put(game, game.players[i], middle + Vector2.from_angle(PI - 0.16 + i * 0.03) * (edge - 5.0 + (i % 3) * 5.0), middle, "run")
			put(game, 1, middle + Vector2(-edge + 15.0, -5.0), middle + Vector2(-edge * 2.0, -5.0))
			game._camera.yaw = game._avatars.get_avatar(1).facing
			game._camera.pitch = -0.1
		"karte":
			game._clock = 14.0
			for i in game.players.size():
				put(game, game.players[i], Vector2(-20 + i * 6.0, 30 - (i % 4) * 9.0), Vector2.ZERO, "jump", 21.0 + (i % 3) * 5.0)
				game._phase[game.players[i]] = game.Phase.CHUTE
				game._air_time[game.players[i]] = 5.0
			game._own_air = true
			game._own_chute = true
			game._camera.yaw = 0.3
			game._camera.pitch = -0.5
		"schluss":
			game._loot._drop_times.clear()
			game._clock = 200.0
			for i in game.players.size():
				put(game, game.players[i], Vector2(-2 + (i % 4) * 2.4, 11 + (i / 4) * 2.0), Vector2(0, 40))
			give(game, 1, "rifle", 4)
	game.add_child(stage)
	_measure(game, name)
	await _wait(game, 0.1 if name == "zone" else 1.2)
	game._camera.snap_to_target()
	if name == "schluss":
		for id: int in game._alive.duplicate():
			if not game.same_unit(id, 1):
				game._died[id] = [game.Cause.PLAYER, 1]
		game._flush_deaths()


## Menübild: Marktplatz mit Kampf, Fallschirmen und Flugzeug; Turbo: alle rennen vor der Zone durch die Westernstraße davon.
static func _menu_picture(game: Minigame, turbo: bool) -> void:
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	game._guide = null
	game._loot._drop_times.clear()
	var stage := Stage.new()
	stage.game = game
	var from := Vector3(0.6, 1.25, 14.6)
	var to := Vector3(0.9, 2.75, 0.0)
	if turbo:
		game._zone.centers.assign([Vector2(-106.5, 75), Vector2(-106.5, 75), Vector2(-106.5, 75), Vector2(-106.5, 75), Vector2(-106.5, 75)])
		game._clock = 215.0 # Radius 35: Der Rand steht gleich hinter ihnen
		var spots := [Vector2(-80.6, 74.4), Vector2(-79.0, 76.4), Vector2(-77.2, 73.0), Vector2(-75.6, 75.4), Vector2(-74.4, 72.0), Vector2(-72.6, 77.2), Vector2(-71.0, 74.2)]
		for i in game.players.size():
			put(game, game.players[i], spots[i] if i < spots.size() else Vector2(118 - i, -118), spots[i % spots.size()] + Vector2(-10, 1.2 * (i % 3) - 1.2), "run")
			game._avatars.get_avatar(game.players[i]).character.anim = "run"
		from = Vector3(-84.6, 1.15, 75.4)
		to = Vector3(-74.0, 1.9, 74.4)
	else:
		game._clock = 9.6
		game._zone.centers.assign([Vector2.ZERO, Vector2.ZERO])
		var spots := [Vector2(-1.5, 10.9), Vector2(3.6, 8.9), Vector2(-4.7, 6.4), Vector2(5.4, 3.4), Vector2(-2.6, 3.4), Vector2(2.6, -4.6), Vector2(8.0, -1.0)]
		var goals := [Vector2(3.4, 17.0), Vector2(-3.0, 15.0), Vector2(4.0, 11.0), Vector2(-1.0, 10.0), Vector2(4.6, 6.0), Vector2(-4.0, 6.0), Vector2(1.0, 6.0)]
		var kinds := ["rifle", "shotgun", "smg", "rifle", "pistol", "smg", "sniper"]
		for i in game.players.size():
			if i < spots.size():
				put(game, game.players[i], spots[i], goals[i], "aim")
				give(game, game.players[i], kinds[i], [4, 3, 2, 3, 1, 4, 3][i])
			else: # am Fallschirm
				put(game, game.players[i], Vector2(-9.0 + (i - 7) * 5.2, -6.0 - (i % 3) * 5.0), Vector2(0, 10), "jump", 8.5 + (i * 7 % 4) * 2.2)
				game._phase[game.players[i]] = game.Phase.CHUTE
				game._air_time[game.players[i]] = 5.0
		game._plane.set_process(false)
		stage.fighting = true
		stage.goals = goals
	game.add_child(stage)
	var view := Camera3D.new()
	game.add_child(view)
	view.fov = 58.0
	view.far = 900.0
	var y: float = game._map.ground_y(from.x, from.z)
	view.look_at_from_position(from + Vector3.UP * y, to + Vector3.UP * y)
	view.make_current()
	await _wait(game, 1.0)


## Zeichenaufrufe und Dreiecke dieses Bildes (Bild und Schatten).
static func _measure(game: Minigame, name: String) -> void:
	var port := game.get_viewport().get_viewport_rid()
	var meter := func() -> void:
		if not game.get_tree() or not game.get_tree().paused:
			return
		var part := func(kind: int, what: int) -> int: return RenderingServer.viewport_get_render_info(port, kind, what)
		var line := "MESSUNG %s: Aufrufe %d + %d Schatten, Dreiecke %d + %d Schatten" % [name,
				part.call(0, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), part.call(1, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				part.call(0, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), part.call(1, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)]
		print(line)
	RenderingServer.frame_post_draw.connect(meter)
	game.tree_exiting.connect(func() -> void: RenderingServer.frame_post_draw.disconnect(meter))


## Hält die Lage am Laufen: Alle schießen, niemand stirbt.
class Stage extends Node:
	var game: Minigame
	var fighting := false
	var goals: Array = [] # Menübild: Die Ersten schießen auf diese Stellen, auch die eigene Figur
	var _next := 0
	var _wait := 0.0

	func _physics_process(delta: float) -> void:
		if not goals.is_empty(): # Standbild: ständig Feuer, reihum
			_next = (_next + 1) % goals.size()
			for i: int in [_next, (_next + 3) % goals.size()]:
				var who: int = game.players[i]
				var muzzle: Vector3 = game._combat._muzzle_view(who)
				var at := Vector3(goals[i].x, muzzle.y + 0.15, goals[i].y)
				game._combat.effects.add_shot(muzzle, at, game._combat.fighters[who].item()["kind"], true)
			return
		if not fighting:
			return
		for id: int in game._alive:
			game._health[id] = 64.0 if id == 1 else 100.0
			game._shield[id] = 100.0 if id != 1 else 50.0
			game._combat.fighters[id].item()["ammo"] = 5
		_wait -= delta
		if _wait > 0.0:
			return
		_wait = 0.06
		_next = (_next + 1) % game.players.size()
		var id: int = game.players[_next]
		var goal: int = game.players[(_next + 4) % game.players.size()]
		if goal != 1 and _next != 0 and _next != 6 and _next != 4 and game._combat.fighters[id].item().get("kind") != "sniper" and game._combat.fighters[id].item().get("kind") != "rocket":
			game._combat.server_primary(id, game._avatars.position_of(goal) + Vector3.UP * 1.1 + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)), true)
