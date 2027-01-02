extends "res://tools/royale_ubahn_test.gd"
## Mongo Royale, Bild unter der Erde: Arme in der Ich-Sicht (eigene und beim Zuschauen), Anzeiger in Sekunden, Deko ohne
## Kollision und nie im Weg der Züge, ausgeblendete Haltestellen.
##   godot --headless --path . res://tools/royale_ubahn_bild_test.tscn

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const FirstPerson := preload("res://minigames/battle_royale/br_first_person.gd")


func _ready() -> void:
	await _test_arms()
	await _test_looks()
	_check(_done == ["arms", "looks"], "nicht bis zum Ende gekommen: %s" % [_done])
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# --- Arme ----------------------------------------------------------------------------------------------------

func _frames(game: Minigame, count := 12) -> void:
	for i in count:
		game._local_tick(0.05)
		for id: int in game._avatars.avatars: # wie player_avatar.gd in jedem Schritt
			var avatar: PlayerAvatar = game._avatars.get_avatar(id)
			avatar.character.visible = not avatar.hide_model


func _hold(game: Minigame, kind: String) -> void:
	var fighter = game._combat.fighters[1]
	for slot in range(1, Rules.SLOTS):
		fighter.slots[slot] = {}
	if kind not in ["", "knife"]:
		fighter.take_in(Rules.make_item(kind, 2 if Rules.WEAPONS.has(kind) else -1))
	fighter.select(0 if kind == "knife" else 1)
	game._combat.own_slots = fighter.slots.duplicate(true)
	game._combat.own_selected = fighter.selected


## Alle sichtbaren Ecken der Arme und der Waffe aus Sicht der Kamera
func _corners(game: Minigame, rig: Node3D) -> PackedVector3Array:
	var result := PackedVector3Array()
	var eye: Transform3D = game._camera.camera.global_transform.affine_inverse()
	for node: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree():
			for surface in node.mesh.get_surface_count():
				result.append_array(eye * node.global_transform * (node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	return result


func _test_arms() -> void:
	var game := await _start([1, 2])
	var own: PlayerAvatar = game._avatars.local_avatar
	own.bot = false
	_hold(game, "rifle")
	_frames(game)
	_check(game.first_person_avatar() == null and (game._combat._first_person == null or not game._combat._first_person.visible) and own.character.visible,
			"oben: Arme vor der Kamera oder Figur weg")
	_place(game, 1, _in_hall(3, 1.0, -12.0, Line.PLATFORM))
	game._camera.snap_to_target()
	_frames(game, 30)
	var rig: FirstPerson = game._combat._first_person
	_check(rig != null and rig.visible and not own.character.visible, "unten: keine Arme oder Figur doppelt zu sehen")
	if rig == null:
		return
	_check(rig.find_children("*", "CollisionObject3D", true, false).is_empty(), "Arme haben eine Kollision")
	for side: Array in [[rig.arm_r, rig.hand_r], [rig.arm_l, rig.hand_l]]:
		var arm: MeshInstance3D = side[0].get_child(0)
		_check((arm.material_override as StandardMaterial3D).albedo_color.is_equal_approx(NetworkManager.get_player_color(1)), "Arm hat nicht die Farbe der Figur")
		_check(side[1].get_child_count() > 0, "Hand fehlt")
	var near: float = game._camera.camera.near
	for kind: String in Rules.KINDS + [""]:
		_hold(game, kind)
		_frames(game, 30)
		_check(rig.visible and rig.held[0] == kind and (rig._item.get_child_count() > 0) == (kind != ""), "%s: falscher Gegenstand in der Hand: %s" % [kind, rig.held])
		for state: String in ["ruhig", "laden", "zielen"]:
			if state != "ruhig" and not Rules.WEAPONS.has(kind):
				continue
			for step in 11:
				var view := { "kind": kind, "rarity": 2, "aiming": state == "zielen", "reload": step / 10.0 if state == "laden" else -1.0 }
				for i in 8 if step == 0 else 1:
					rig.show_state(0.05, own, view)
				var cut := 0
				var middle := 0
				for p in _corners(game, rig):
					var tall := tan(deg_to_rad(35.0)) * -p.z
					if absf(p.y) < tall and absf(p.x) < tall * 16.0 / 9.0 and p.z > -near * 1.2:
						cut += 1
					if p.z < 0.0 and Vector2(p.x, p.y).length() < -p.z * 0.05:
						middle += 1
				_check(cut == 0 and middle == 0, "%s (%s): %d Ecken ragen in die Kamera, %d liegen im Fadenkreuz" % [kind, state, cut, middle])
		if kind != "":
			var grip: Array = FirstPerson.GRIPS[kind]
			rig.show_state(0.05, own, { "kind": kind, "rarity": 2 })
			_check(rig.hand_r.position.distance_to(rig._item.transform * (grip[0] as Vector3)) < 0.01, "%s: rechte Hand ist nicht am Griff" % kind)
	# Nachladen: Die linke Hand lässt den Schaft los, holt ein Magazin und kommt zurück
	_hold(game, "rifle")
	_frames(game, 20)
	var rest := rig.hand_l.position
	game._combat._own_reload = Rules.WEAPONS["rifle"]["reload"] * 0.5
	game._local_tick(0.0)
	_check(rig.hand_l.position.distance_to(rest) > 0.2 and rig._magazine.visible, "Nachladen: linke Hand bleibt am Schaft")
	game._combat._own_reload = -1.0
	_frames(game, 3)
	_check(rig.hand_l.position.distance_to(rest) < 0.05 and not rig._magazine.visible, "Nachladen: linke Hand kommt nicht zurück")
	# Im Wagen genauso, und oben wieder wie immer
	_set_time(game, _find(game, Step.OPEN) + 0.5)
	_place(game, 1, game._metro.frames[1] * Vector3(0, 0.02, 0))
	game._metro.ride = 1
	_frames(game, 20)
	_check(rig.visible and not own.character.visible, "im Zug: keine Arme")
	game._metro.ride = -1
	_place(game, 1, Vector3(20, game._map.ground_y(20, -112) + 0.02, -112))
	_frames(game, 20)
	_check(not rig.visible and own.character.visible, "wieder oben: Arme bleiben vor der Kamera")
	# Zuschauen: die Arme des anderen mit dessen Waffe und Farbe
	_place(game, 2, _in_hall(3, 1.0, -12.0, Line.PLATFORM))
	game._avatars.get_avatar(2).net_position = _in_hall(3, 1.0, -12.0, Line.PLATFORM)
	game._combat._on_held(2, Rules.KINDS.find("shotgun"), 1)
	game._alive.erase(1)
	_frames(game, 40)
	_check(rig.visible and rig.held == ["shotgun", 1] and not game._avatars.get_avatar(2).character.visible, "beim Zuschauen fehlen Arme oder Waffe: %s" % [rig.held])
	_check((rig.arm_l.get_child(0) as MeshInstance3D).material_override.albedo_color.is_equal_approx(NetworkManager.get_player_color(2)), "beim Zuschauen falsche Farbe")
	await _stop()
	_done.append("arms")


# --- Deko und Anzeiger ---------------------------------------------------------------------------------------

func _test_looks() -> void:
	var game := await _start([1, 2])
	var metro: BrMetro = game._metro
	var view = game._metro_view
	_check(view.find_children("*", "CollisionObject3D", true, false).is_empty(), "Deko der U-Bahn hat Kollision")
	for frame in metro.frames.size():
		_check(metro.wagon_node(frame).find_children("*", "CollisionObject3D", true, false).is_empty(), "Deko im Wagen hat Kollision")
	# Kein Teil von Halle und Tunnel ragt in den Weg eines Zuges
	var cells := {}
	for node: MeshInstance3D in view._root.find_children("*", "MeshInstance3D", true, false):
		for p: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if p.y > Line.PLATFORM + 0.1 and p.y < Line.PLATFORM + 2.6:
				var cell := Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))
				if not cells.has(cell):
					cells[cell] = PackedVector3Array()
				cells[cell].append(p)
	var hits := {}
	for train in Line.TRAINS:
		for k in range(0, int(metro.line.length), 2):
			var at := metro.line.wagon_transform(train, 1, k)
			var inverse := at.affine_inverse()
			var middle := Vector2i(floori(at.origin.x / 4.0), floori(at.origin.z / 4.0))
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for p: Vector3 in inverse * (cells.get(middle + Vector2i(dx, dz), PackedVector3Array()) as PackedVector3Array):
						if absf(p.x) < BrMetro.INSIDE.x + 0.08 and absf(p.z) < 4.0:
							hits[(at * p).snappedf(0.5)] = true
	_check(hits.is_empty(), "Deko im Weg der Züge an %d Stellen: %s" % [hits.size(), hits.keys().slice(0, 6)])
	# Sieht man durch einen Tunnel, ist die nächste Haltestelle nicht ausgeblendet
	_check(view._open.has(true) and view._open.has(false), "Sicht durch die Tunnel: %s" % [view._open])
	for i in metro.tunnels.size():
		view.update(0.5, _in_hall(i, 2.0, 0.0, Line.PLATFORM + 1.6), -1)
		_check(view._halls[(i + 1) % 6].visible == view._open[i] or view._open[posmod(i - 1, 6)], "Haltestelle hinter Tunnel %d" % i)
		if view._open[i]:
			_check(view._halls[(i + 1) % 6].visible, "Haltestelle hinter dem offenen Tunnel %d fehlt" % i)
		var ring: Array = metro.tunnels[i][metro.tunnels[i].size() / 2]
		view.update(0.5, Vector3(ring[1].x, Line.BED + 1.6, ring[1].y), -1)
		_check(view._tubes[i].visible and view._halls[i].visible and view._halls[(i + 1) % 6].visible, "im Tunnel %d fehlt etwas" % i)
	for stop in Line.STATIONS.size():
		var eye := _in_hall(stop, 5.0 if Line.STATIONS[stop]["kind"] == Line.Kind.SIDE else 2.4, 2.0, Line.PLATFORM + 1.6)
		view.update(0.5, eye, -1)
		_check(view._halls[stop].is_visible_in_tree() and view._tubes[stop].is_visible_in_tree() and view._tubes[posmod(stop - 1, 6)].is_visible_in_tree(), "Haltestelle %d: falsche Teile zu sehen" % stop)
		# Anzeiger: an jedem Bahnsteig einer, in Sekunden, auf die Sekunde richtig
		for platform: Array in Line.PLATFORMS[Line.STATIONS[stop]["kind"]]:
			var near: Array = view._boards.filter(func(entry: Array) -> bool:
				var at: Vector3 = entry[2].global_position
				return entry[0] == stop and Line.local(stop, Vector2(at.x, at.z)).x > platform[0] and Line.local(stop, Vector2(at.x, at.z)).x < platform[1])
			_check(near.size() >= 2, "Haltestelle %d: kein Anzeiger am Bahnsteig %s" % [stop, platform])
		for t: float in [50.0, 91.3]:
			_set_time(game, t)
			view._board_wait = 0.0
			view.update(0.5, eye, -1)
			var read := 0
			for entry: Array in view._boards:
				if entry[0] != stop or not entry[3].visible:
					continue
				read += 1
				var rows: PackedStringArray = entry[3].text.split("\n")
				for i in rows.size():
					var wait: float = metro.line.wait_for(entry[1][i], stop, metro.time)
					_check(rows[i] == ("%d s" % ceili(wait) if wait > 0.0 else Loc.t("jetzt")), "Anzeiger sagt „%s“, der Zug kommt in %.1f s" % [rows[i], wait])
					# Der angesagte Zug hält wirklich auf dieser Seite
					var board := Line.local(stop, Vector2(entry[3].global_position.x, entry[3].global_position.z))
					if rows.size() == 1:
						var stands := metro.line.wagon_transform(entry[1][0], 1, metro.line.stops[stop]).origin
						_check(signf(Line.local(stop, Vector2(stands.x, stands.z)).x) == signf(board.x), "Anzeiger nennt den Zug vom anderen Gleis")
			_check(read > 0, "Haltestelle %d: keine Anzeige zu lesen" % stop)
	_check(view.wait_text(83.2) == "84 s" and view.wait_text(0.0) == Loc.t("jetzt"), "Wartezeit nicht in Sekunden")
	await _stop()
	_done.append("looks")
