extends Node
## Test der Strecken im Seifenkistenrennen ohne Fenster (als Szene, weil das Spiel die Autoloads
## braucht):
##   godot --headless --path . res://tools/seifenkiste_strecken_test.tscn
## Prüft: jede Strecke ist sauber gebaut (Länge, Kurven, kein Streckenteil zu nah an einem
## anderen, Hindernisse auf der Fahrbahn), die Auswahl folgt der gemeinsamen Rundensaat (also
## auf Server und Clients gleich) und trifft alle Strecken, und niemand fällt oder fliegt heraus:
## wilde Fahrten (Vollgas-Zickzack, Umdrehen bergauf, Schanzen, Bot bis ans Ende) und Kisten
## weit neben der Strecke landen immer wieder innerhalb der Bande. Endet mit 0 (alles gut) oder 1.

const GameScene := preload("res://minigames/seifenkiste/seifenkiste.tscn")
const Track := preload("res://minigames/seifenkiste/track.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	_test_layouts()
	_test_pick()
	for i in Track.LAYOUTS.size():
		_test_no_escape(i)
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Geometrie --------------------------------------------------------------------------

func _test_layouts() -> void:
	_check(Track.LAYOUTS.size() >= 4, "erwartet: Heuwiese und mindestens drei neue Strecken")
	var names := {}
	var themes := {}
	for i in Track.LAYOUTS.size():
		var track := Track.new(i)
		var name := track.layout_name
		names[name] = true
		themes[track.theme] = true
		_check(Track.THEMES.has(track.theme), "%s: Thema fehlt" % name)
		print("%s: %.0f m, Ziel bei %.0f m, %d Schanzen, %d Hindernisse, Höhe %.0f m"
				% [name, track.length, track.finish_s, track.jump_s.size(), track.hay_spots.size(),
				track.heights[0] - track.heights[track.heights.size() - 1]])
		_check(track.length > 950.0 and track.length < 1300.0, "%s: Länge %.0f m" % [name, track.length])
		_check(track.heights[track.index_at(track.finish_s)] < track.heights[0] - 80.0, "%s: zu wenig Gefälle" % name)
		# Startrampe gerade (Startaufstellung bis 3 Spalten)
		for s in range(0, int(Track.START_S + 6.0), 2):
			_check(track.tangents[track.index_at(s)].dot(track.tangents[0]) > 0.995, "%s: Startrampe krumm bei %d m" % [name, s])
		# Kurvenradius: deutlich größer als die halbe Breite, sonst kippen die Normalen
		var min_radius := INF
		for k in range(2, track.count() - 2):
			var a := track.points[k - 2]
			var b := track.points[k]
			var c := track.points[k + 2]
			var cross := absf((b - a).cross(c - a))
			if cross > 0.0001:
				min_radius = minf(min_radius, a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * cross))
		_check(min_radius > 14.0, "%s: Kurve zu eng (Radius %.1f m)" % [name, min_radius])
		# Kein Streckenteil nah an einem späteren: sonst springt die Bande zum falschen Stück
		var min_gap := INF
		for k in range(0, track.count(), 2):
			for m in range(k + 60, track.count(), 2):
				min_gap = minf(min_gap, track.points[k].distance_to(track.points[m]))
		_check(min_gap > Track.LIMIT * 2.0 + 20.0, "%s: Streckenteile nur %.1f m auseinander" % [name, min_gap])
		# Schanzen geordnet, nicht überlappend, vor dem Ziel
		for k in track.jump_s.size():
			_check(track.jump_s[k] > 60.0 and track.jump_s[k] + Track.KICK_LEN < track.finish_s - 20.0, "%s: Schanze %d liegt schlecht" % [name, k])
			if k > 0:
				_check(track.jump_s[k] - track.jump_s[k - 1] > 60.0, "%s: Schanzen %d/%d zu dicht" % [name, k - 1, k])
		_check(track.hay_spots.size() >= 15, "%s: zu wenig Hindernisse" % name)
		for spot in track.hay_spots + track.mud_spots + track.boost_spots:
			var i2 := track.nearest(spot)
			_check(absf(track.lateral(spot, i2)) <= Track.HALF_WIDTH, "%s: Hindernis neben der Fahrbahn" % name)
		_check(track.obstacle_name(0) != "" and track.obstacle_name(1) != "", "%s: Hindernisnamen fehlen" % name)
		# Optik baut ohne Fehler und mit Inhalt
		var root := Node3D.new()
		add_child(root)
		track.build(root)
		_check(root.get_child_count() > 10, "%s: Optik fast leer (%d Knoten)" % [name, root.get_child_count()])
		root.free()
	_check(names.size() == Track.LAYOUTS.size(), "Streckennamen doppelt")
	_check(themes.size() == Track.LAYOUTS.size(), "Themen doppelt")
	# Die erste Strecke bleibt die bisherige (alte Rekorde gelten weiter)
	var old := Track.new()
	_check(old.layout_index == 0 and old.theme == "wiese" and absf(old.length - 1128.0) < 5.0, "Heuwiese verändert: %.0f m" % old.length)


# --- Auswahl ----------------------------------------------------------------------------

func _test_pick() -> void:
	var seen := {}
	for seed_value in range(-50, 400):
		var i := Track.pick(seed_value)
		_check(i >= 0 and i < Track.LAYOUTS.size(), "Auswahl außerhalb: %d" % i)
		seen[i] = seen.get(i, 0) + 1
	_check(seen.size() == Track.LAYOUTS.size(), "nicht jede Strecke kommt dran: %s" % seen)
	_check(Track.pick(123456789) == Track.pick(123456789), "Auswahl nicht fest")
	# Das Spiel nimmt die Strecke aus der Rundensaat, die der Server an alle Clients schickt
	var saved_seed := GameManager.round_seed
	for seed_value in [0, 1, 2, 3, 977, 2147483647]:
		GameManager.round_seed = seed_value
		var game := _new_game()
		var track: Track = game.get("_track")
		_check(track.layout_index == Track.pick(seed_value), "Saat %d: Strecke %d statt %d" % [seed_value, track.layout_index, Track.pick(seed_value)])
		var variant: String = game.record_variant()
		_check(variant == ("" if track.layout_index == 0 else track.layout_name), "Rekordvariante falsch: %s" % variant)
		# Startplätze für 12 Spieler liegen auf der Strecke
		for k in 12:
			var spot: Array = game._grid_spot(k, 12)
			var p := Vector2(spot[0].x, spot[0].z)
			var idx := track.nearest(p)
			_check(absf(track.lateral(p, idx)) < Track.LIMIT - 1.0 and track.s_at(p, idx) > Track.END_MARGIN,
					"Startplatz %d liegt außerhalb" % k)
		game.free()
	var state: Dictionary = GameManager._get_state()
	_check(state.has("round_seed"), "Rundensaat wird nicht an die Clients geschickt")
	GameManager.round_seed = saved_seed


func _new_game() -> Node:
	var game: Node = GameScene.instantiate()
	var players: Array[int] = [NetworkManager.local_id()]
	game.players = players
	game.set_process(false)
	game.set_physics_process(false)
	add_child(game)
	game.setup(players, [])
	return game


# --- Niemand fällt heraus ---------------------------------------------------------------

func _press(steer: float, tuck: bool, brake: bool) -> void:
	for action: Array in [["move_left", maxf(steer, 0.0)], ["move_right", maxf(-steer, 0.0)],
			["move_forward", 1.0 if tuck else 0.0], ["move_back", 1.0 if brake else 0.0]]:
		if action[1] > 0.0:
			Input.action_press(action[0], action[1])
		else:
			Input.action_release(action[0])


func _inside(game: Node, track: Track, what: String) -> bool:
	var pos: Vector3 = game.get("_pos")
	var p := Vector2(pos.x, pos.z)
	var idx := track.nearest(p)
	var lat := track.lateral(p, idx)
	var s := track.s_at(p, idx)
	var ok := pos.is_finite() and absf(lat) <= Track.LIMIT + 0.01 and s >= Track.END_MARGIN - 0.5 \
			and s <= track.length - Track.END_MARGIN + 0.5 and pos.y >= track.height(s) - 0.3 and pos.y < track.height(s) + 25.0
	if not ok:
		_check(false, "%s: %s außerhalb (seitlich %.1f m, s %.1f von %.0f, Höhe %.1f über Bahn)"
				% [track.layout_name, what, lat, s, track.length, pos.y - track.height(s)])
	return ok


func _test_no_escape(layout: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + layout
	var game := _new_game()
	var track := Track.new(layout)
	game.set("_track", track)
	var start: Array = game._grid_spot(0, 1)
	game.set("_pos", start[0])
	game.set("_heading", start[1])
	game.set("_hint", track.nearest(Vector2(start[0].x, start[0].z)))
	game.set("_running", true)
	game.set("_time", 5.0)
	game.set("_rolling", true)
	game.set("_speed", 12.0)
	var ok := true
	var max_air := 0.0
	# 1) Wildes Fahren: zufällig lange voll einlenken, ducken, bremsen, dazwischen Boost-Stöße
	for k in 60 * 90:
		if k % 50 == 0:
			_press(rng.randf_range(-1.0, 1.0) if rng.randf() < 0.5 else (1.0 if rng.randf() < 0.5 else -1.0),
					rng.randf() < 0.5, rng.randf() < 0.1)
		if k % 400 == 0:
			game.set("_speed", float(game.get("_speed")) + 25.0) # weit über dem Höchsttempo
		game.call("_drive", STEP)
		max_air = maxf(max_air, 1.0 if game.get("_airborne") else 0.0)
		if not _inside(game, track, "Zickzack (Schritt %d)" % k):
			ok = false
			break
	# 2) Umdrehen und mit viel Tempo bergauf gegen den Start: die Querbande hält
	if ok:
		var idx := track.index_at(60.0)
		game.set("_pos", track.world(idx, 1.5))
		game.set("_hint", idx)
		game.set("_airborne", false)
		_press(0.0, true, false)
		for k in 60 * 6:
			game.set("_heading", track.heading(int(game.get("_hint"))) + PI)
			game.set("_speed", 30.0)
			game.set("_vel", -track.tangents[int(game.get("_hint"))] * 30.0)
			game.call("_drive", STEP)
			if not _inside(game, track, "bergauf (Schritt %d)" % k):
				ok = false
				break
		var pos: Vector3 = game.get("_pos")
		var p := Vector2(pos.x, pos.z)
		_check(track.s_at(p, track.nearest(p)) < Track.END_MARGIN + 0.5, "%s: bergauf nicht an der Startbande (s %.1f)"
				% [track.layout_name, track.s_at(p, track.nearest(p))])
	# 3) Bot fährt bis ans Ende der Strecke und darüber hinaus (gegen die Querbande am Ende)
	if ok:
		_press(0.0, false, false)
		game.set("_is_bot", true)
		game.set("_speed", 20.0)
		for k in 60 * 200:
			game.call("_drive", STEP)
			if k % 300 == 0:
				game.set("_speed", 35.0)
			if not _inside(game, track, "Bot (Schritt %d)" % k):
				ok = false
				break
		var pos: Vector3 = game.get("_pos")
		var p := Vector2(pos.x, pos.z)
		var s := track.s_at(p, track.nearest(p))
		_check(s > track.length - 15.0, "%s: Bot kam nicht bis ans Streckenende (s %.0f von %.0f)" % [track.layout_name, s, track.length])
		game.set("_is_bot", false)
	# 4) Kiste weit neben der Strecke, unterwegs in der Luft: nach einem Schritt wieder drin
	if ok:
		for k in 40:
			var idx := rng.randi_range(0, track.count() - 1)
			var side := rng.randf_range(15.0, 200.0) * (1.0 if rng.randf() < 0.5 else -1.0)
			var far := track.world(idx, side) + Vector3(0, rng.randf_range(0.0, 15.0), 0)
			game.set("_pos", far)
			game.set("_vel", Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60)))
			game.set("_airborne", rng.randf() < 0.5)
			game.set("_vy", 8.0)
			game.set("_hint", idx)
			game.call("_drive", STEP)
			if not _inside(game, track, "nach Versatz %d" % k):
				ok = false
				break
	# 5) Kaputte Werte (NaN) setzen die Kiste auf die Strecke zurück
	if ok:
		game.set("_pos", Vector3(NAN, 0.0, NAN))
		game.set("_vel", Vector2(NAN, NAN))
		game.set("_airborne", false)
		game.call("_drive", STEP)
		var pos: Vector3 = game.get("_pos")
		_check(Vector2(pos.x, pos.z).is_finite(), "%s: NaN-Position nicht zurückgesetzt" % track.layout_name)
	_press(0.0, false, false)
	_check(max_air > 0.0, "%s: keine Schanze erwischt" % track.layout_name)
	print("%s: Fahrten ohne Herausfallen %s" % [track.layout_name, "ok" if ok else "FEHLER"])
	game.free()
