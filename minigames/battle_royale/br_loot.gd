extends Node3D
## Beute auf der Karte: Kisten, Lootdrops und herumliegende Gegenstände.
##
## Die Plätze stehen durch die Karte fest und sind überall gleich. Was darin liegt, weiß nur der
## Server: Er schickt beim Start einmal alles, was offen herumliegt (_rpc_snapshot), und danach
## nur noch Änderungen (geöffnet, dazugekommen, weg). Nichts davon geht jeden Frame übers Netz.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")
const Fx := preload("res://minigames/shared/fx.gd")

const SEED := 1940
const FIRST_DROP := 1000
## Kisten in der U-Bahn: zu Beginn in RIDE_START Wagen, danach alle RIDE_EVERY Sekunden eine in einem leeren Wagen
const FIRST_RIDE := 500
const RIDE_START := 2
const RIDE_EVERY := 50.0
const RIDE_SPOT := Vector3(0, 0, 4.7)
const VIEW_RANGE := 90.0
const HUM_RANGE := 14.0
const CHEST_SIZE := Vector3(1.0, 0.7, 0.62)

## Kisten: Index -> { "pos", "open", "node" }. Lootdrops stehen ab FIRST_DROP mit darin und haben
## zusätzlich "land": Spielzeit, zu der sie aufsetzen. Kisten in der U-Bahn: ab FIRST_RIDE (is_ride).
## „pos“ von Kisten und Beute im Zug ist eine Netzposition (br_metro.gd), in der Welt liegt sie bei at(pos).
var chests: Dictionary = {}
## Herumliegendes: Nummer -> { "item", "pos", "node" }
var items: Dictionary = {}
## Nur Server: so viele Kisten gingen auf.
var opened := 0

## battle_royale.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _game: Variant
var _map: BrMap
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _next_drop := FIRST_DROP
var _next_ride := FIRST_RIDE
var _ride_time := 0.0 # nur Server: wann die nächste Kiste in den Zug kommt
var _drop_times: Array[float] = [] # nur Server
var _contents: Dictionary = {}   # nur Server: Kiste -> Array von Gegenständen
var _locks: Dictionary = {}      # nur Server: Gegenstand -> [Spieler, Sperre bis Uhrzeit]; der Ablegende hebt ihn nicht gleich wieder auf
var _own_locks: Dictionary = {}  # eigener Rechner: Gegenstand -> Sperre bis (Sekunden), nur für die Anzeige
var _snapshot_sent: Dictionary = {} # nur Server: wer den Anfangsstand schon hat
var _hum: AudioStreamPlayer3D


# --- Aufbau (überall gleich) ---------------------------------------------------------------

func setup(game: Node, map: BrMap) -> void:
	_game = game
	_map = map
	_rng.randomize()
	var spots := make_spots(map)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = CHEST_SIZE
	for pos: Vector3 in spots["chests"]:
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = pos + Vector3(0, CHEST_SIZE.y / 2.0, 0)
		body.add_child(col)
		_add_chest(chests.size(), pos)
	add_child(body)
	if _game.is_server():
		for i: int in chests:
			_contents[i] = Rules.roll_chest(_rng)
		_drop_times = Rules.roll_drop_times(_rng, map.is_big())
		_ride_time = RIDE_EVERY
		for i in RIDE_START:
			server_ride_chest()
		for pos: Vector3 in spots["ground"]:
			_add_item(_next_id, Rules.roll_ground(_rng), pos)
			_next_id += 1
	if not NetworkManager.is_dedicated_server():
		_make_hum()


## Feste Plätze: { "chests": Array[Vector3], "ground": Array[Vector3] }
static func make_spots(map: BrMap) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var chest_spots: Array[Vector3] = []
	var ground: Array[Vector3] = []
	for house: Array in map.house_spots:
		var c: Vector3 = house[0]
		var w: float = house[1]
		var d: float = house[2]
		if house[3] == 1:
			# Regal steht nordöstlich, Tisch südwestlich, Tür in einer Wandmitte
			chest_spots.append(c + Vector3(-w / 2.0 + 1.1, 0, -d / 2.0 + 0.9))
			ground.append(c + Vector3(w / 4.0, 0, d / 4.0))
		else:
			# Rampen an West- und Ostwand, dazwischen frei; oben Dachterrasse
			chest_spots.append(c + Vector3(0, 0, -d / 2.0 + 0.9))
			chest_spots.append(c + Vector3(0, BrMap.WALL_H + 0.2, d / 2.0 - 1.0))
			ground.append(c + Vector3(0, 0, d / 4.0))
			ground.append(c + Vector3(0, house[3] * (BrMap.WALL_H + 0.2), 0))
			if house[3] > 2: # Hochhaus: weiter oben noch einmal dasselbe
				ground.append(c + Vector3(0, 2.0 * (BrMap.WALL_H + 0.2), d / 4.0))
				chest_spots.append(c + Vector3(0, 3.0 * (BrMap.WALL_H + 0.2), d / 2.0 - 1.0))
	chest_spots.append(Vector3(90, 2.6, 114)) # Deck des Schiffs
	chest_spots.append_array(map.more_chests)
	_scatter(map, rng, chest_spots, map.chest_count, 1.0)
	_scatter(map, rng, ground, map.ground_count, 0.6)
	return { "chests": chest_spots, "ground": ground }


## Bis count Plätze im Freien ergänzen, gut verteilt.
static func _scatter(map: BrMap, rng: RandomNumberGenerator, spots: Array[Vector3], count: int, margin: float) -> void:
	var gap := 26.0
	while spots.size() < count:
		var x := rng.randf_range(map.loot_area.position.x, map.loot_area.end.x)
		var z := rng.randf_range(map.loot_area.position.y, map.loot_area.end.y)
		gap = maxf(4.0, gap - 0.02)
		if not map.is_free(x, z, margin):
			continue
		# Nicht am Steilhang, sonst schwebt eine Ecke
		var y := map.ground_y(x, z)
		if absf(map.ground_y(x + 0.6, z) - y) > 0.35 or absf(map.ground_y(x, z + 0.6) - y) > 0.35:
			continue
		var pos := Vector3(x, y, z)
		if spots.all(func(s: Vector3) -> bool: return s.distance_to(pos) > gap):
			spots.append(pos)


func _add_chest(index: int, pos: Vector3) -> void:
	chests[index] = { "pos": pos, "open": false, "node": null }
	if NetworkManager.is_dedicated_server():
		return
	var node := Node3D.new()
	node.add_child(Models.make_mesh_node(Models.mesh("chest"), Models.material(), true))
	var glow := Models.make_mesh_node(Models.chest_glow(), Models.glow_material(Rules.RARITY_COLORS[Rules.Rarity.GOLD]))
	glow.name = "Glow"
	node.add_child(glow)
	_put(node, pos)
	_limit_view(node)
	chests[index]["node"] = node


## Stelle in der Welt; Beute im Zug fährt mit.
func at(pos: Vector3) -> Vector3:
	return _game.metro().to_world(pos)


## An seinen Platz hängen, im Zug an den Wagen.
func _put(node: Node3D, pos: Vector3) -> void:
	var frame: int = _game.metro().frame_of(pos)
	(_game.metro().wagon_node(frame) if frame >= 0 else self).add_child(node)
	node.position = pos if frame < 0 else _game.metro().inside_of(pos, frame)


func _limit_view(node: Node3D) -> void:
	for mesh: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_end = VIEW_RANGE


func _make_hum() -> void:
	_hum = AudioStreamPlayer3D.new()
	# Eigene Kopie: loop auf dem geteilten Sound würde ihn überall zur Schleife machen
	var stream: AudioStreamOggVorbis = Sfx.SOUNDS["lampe_ton"][0].duplicate()
	stream.loop = true
	_hum.stream = stream
	_hum.bus = Sfx.BUS
	_hum.volume_db = -26.0
	_hum.max_db = -26.0
	_hum.unit_size = 5.0
	_hum.pitch_scale = 0.5
	_hum.max_distance = HUM_RANGE
	add_child(_hum)


# --- Server --------------------------------------------------------------------------------

## Client -> Server: was liegt herum? (einmal beim Start)
func request_snapshot() -> void:
	if not _game.is_server():
		_rpc_request_snapshot.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_snapshot() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _game.is_server() or _snapshot_sent.has(id):
		return
	_snapshot_sent[id] = true
	_rpc_snapshot.rpc_id(id, _drop_list(), _opened_list(), _pack_items(items.keys()), _ride_list())


## Lootdrops als [[Nummer, Position, Landezeit], ...]
func _drop_list() -> Array:
	return chests.keys().filter(is_drop).map(func(i: int) -> Array: return [i, chests[i]["pos"], chests[i]["land"]])


func is_drop(index: int) -> bool:
	return index >= FIRST_DROP


func is_ride(index: int) -> bool:
	return index >= FIRST_RIDE and index < FIRST_DROP and _game.metro().frame_of(chests[index]["pos"]) >= 0


## Kisten im Zug als [[Nummer, Netzposition], ...]
func _ride_list() -> Array:
	return chests.keys().filter(is_ride).map(func(i: int) -> Array: return [i, chests[i]["pos"]])


## Kann man sie öffnen? (zu, und als Lootdrop schon unten)
func is_ready(index: int) -> bool:
	var chest: Dictionary = chests.get(index, {})
	return not chest.is_empty() and not chest["open"] and _game.clock() >= float(chest.get("land", 0.0))


func _opened_list() -> Array:
	return chests.keys().filter(func(i: int) -> bool: return chests[i]["open"])


## [Nummern, gepackte Gegenstände, Positionen]
func _pack_items(ids: Array) -> Array:
	var positions := PackedVector3Array()
	var list: Array = []
	for id: int in ids:
		positions.append(items[id]["pos"])
		list.append(items[id]["item"])
	return [PackedInt32Array(ids), Rules.pack(list), positions]


## Nur an Clients, die den Anfangsstand schon haben: Vorher steht das Minispiel dort vielleicht noch nicht („Node not
## found“, schon die Kisten im Zug kommen beim Aufbau dazu), und was bis dahin geschieht, steht ohnehin im Anfangsstand.
func _broadcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if _snapshot_sent.has(peer) and NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)


## Steht der Spieler nah genug, ohne Wand dazwischen?
func can_reach(from: Vector3, to: Vector3, reach: float) -> bool:
	if Vector2(to.x - from.x, to.z - from.z).length() > reach or absf(to.y - from.y) > 2.5:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.2, to + Vector3.UP * 0.95, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Kiste öffnen: Der Inhalt springt vor den Spieler.
func server_open(index: int, from: Vector3) -> bool:
	var chest: Dictionary = chests.get(index, {})
	if not is_ready(index) or not can_reach(from, at(chest["pos"]), Rules.SERVER_REACH):
		return false
	opened += 1
	_open(index)
	_broadcast(&"_rpc_opened", [index])
	var out: Vector3 = from - at(chest["pos"])
	spill(_contents.get(index, []), at(chest["pos"]), Vector2(out.x, out.z).angle())
	_contents.erase(index)
	return true


## Fällige Lootdrops abwerfen.
func server_tick() -> void:
	if _game.clock() >= _ride_time:
		_ride_time += RIDE_EVERY
		server_ride_chest()
	if _drop_times.is_empty() or _game.clock() < _drop_times[0]:
		return
	_drop_times.pop_front()
	server_drop(_game.drop_circle())


## Eine Kiste in einen Wagen stellen, in dem gerade niemand und noch keine volle Kiste ist.
func server_ride_chest() -> void:
	var free: Array[int] = []
	for frame: int in _game.metro().frames.size():
		var full := chests.values().any(func(c: Dictionary) -> bool: return not c["open"] and _game.metro().frame_of(c["pos"]) == frame)
		if not full and not _game.players.any(func(id: int) -> bool: return _game.ride_of(id) == frame):
			free.append(frame)
	if free.is_empty():
		return
	var frame: int = free[_rng.randi() % free.size()]
	var pos: Vector3 = RIDE_SPOT - Vector3(0, _game.metro().FRAME * (frame + 1), 0)
	_contents[_next_ride] = Rules.roll_chest(_rng)
	_on_ride_chest(_next_ride, pos)
	_broadcast(&"_rpc_ride_chest", [_next_ride, pos])
	_next_ride += 1


@rpc("authority", "call_remote", "reliable")
func _rpc_ride_chest(number: int, pos: Vector3) -> void:
	_on_ride_chest(number, pos)


## Die leere Kiste vom letzten Mal macht Platz.
func _on_ride_chest(number: int, pos: Vector3) -> void:
	if chests.has(number):
		return
	for old: int in chests.keys():
		if is_ride(old) and chests[old]["pos"].is_equal_approx(pos):
			if chests[old]["node"]:
				chests[old]["node"].queue_free()
			chests.erase(old)
	_add_chest(number, pos)


## Lootdrop in diesen Kreis ([Mitte, Radius]) abwerfen.
func server_drop(circle: Array) -> void:
	var number := _next_drop
	_next_drop += 1
	var pos := _drop_spot(circle)
	var land: float = _game.clock() + Rules.DROP_HEIGHT / Rules.DROP_SPEED
	_contents[number] = Rules.roll_drop(_rng)
	_on_drop(number, pos, land)
	_broadcast(&"_rpc_drop", [number, pos, land])


## Freie Stelle an Land im Kreis, sonst möglichst nah an der Mitte.
func _drop_spot(circle: Array) -> Vector3:
	var center: Vector2 = circle[0]
	for attempt in 80:
		var p := center + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * float(circle[1]) * 0.85
		if _map.area().grow(-10.0).has_point(p) and _map.is_free(p.x, p.y, 1.0):
			return Vector3(p.x, _map.ground_y(p.x, p.y), p.y)
	# Kein freier Fleck: obendrauf (Dach, Fels ...)
	var top := Vector3(center.x, 60.0, center.y)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 80.0, 1))
	return hit["position"] if not hit.is_empty() else Vector3(center.x, _map.ground_y(center.x, center.y), center.y)


## Gegenstand nehmen. Liefert ihn (und entfernt ihn von der Karte) oder {}.
func server_take(id: int, from: Vector3, taker := -1) -> Dictionary:
	var entry: Dictionary = items.get(id, {})
	if entry.is_empty() or not can_reach(from, at(entry["pos"]), Rules.SERVER_REACH):
		return {}
	if _locks.has(id) and _locks[id][0] == taker and _game.clock() < _locks[id][1]:
		return {}
	server_remove(id)
	return entry["item"]


func server_remove(id: int) -> void:
	_remove_item(id)
	_broadcast(&"_rpc_removed", [id])


## Gegenstände rund um pos auf den Boden legen (Blickwinkel in x/z-Ebene).
func spill(list: Array, pos: Vector3, angle: float, owner := -1) -> void:
	if list.is_empty():
		return
	var ids: Array = []
	for i in list.size():
		var turn := angle + (i - (list.size() - 1) / 2.0) * (TAU / maxi(6, list.size()))
		_add_item(_next_id, list[i], _game.metro().net_of(_floor_spot(pos, Vector3(cos(turn), 0, sin(turn)), 1.1)))
		ids.append(_next_id)
		_next_id += 1
	_broadcast(&"_rpc_added", _pack_items(ids))
	if owner >= 0:
		_lock_for(owner, ids)


## Der Spieler hat das selbst abgelegt: er hebt es PICKUP_LOCK Sekunden lang nicht auf (der Server
## prüft, der Rechner des Spielers bietet es in der Zeit nicht an).
func _lock_for(owner: int, ids: Array) -> void:
	for id: int in ids:
		_locks[id] = [owner, _game.clock() + Rules.PICKUP_LOCK]
	if not NetworkManager.is_dedicated_server() and owner == NetworkManager.local_id():
		_rpc_lock(PackedInt32Array(ids))
	elif NetworkManager.is_peer_connected(owner):
		_rpc_lock.rpc_id(owner, PackedInt32Array(ids))


@rpc("authority", "call_remote", "reliable")
func _rpc_lock(ids: PackedInt32Array) -> void:
	var until := Time.get_ticks_msec() / 1000.0 + Rules.PICKUP_LOCK
	for id in ids:
		_own_locks[id] = until


## Bietet dieser Rechner den Gegenstand gerade nicht an (selbst abgelegt)?
func is_locked_here(id: int) -> bool:
	return _own_locks.has(id) and Time.get_ticks_msec() / 1000.0 < _own_locks[id]


## Punkt auf dem Boden neben pos, nicht hinter einer Wand.
func _floor_spot(pos: Vector3, dir: Vector3, distance: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var start := pos + Vector3.UP * 0.9
	var side := PhysicsRayQueryParameters3D.create(start, start + dir * (distance + 0.3), 1)
	var hit := space.intersect_ray(side)
	if not hit.is_empty():
		distance = maxf(0.0, start.distance_to(hit["position"]) - 0.3)
	var above := start + dir * distance
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 60.0, 1))
	return down["position"] if not down.is_empty() else pos


# --- Ereignisse ------------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(drops: Array, opened_chests: Array, packed: Array, rides: Array) -> void:
	for chest: Array in rides:
		_on_ride_chest(chest[0], chest[1])
	for drop: Array in drops:
		_on_drop(drop[0], drop[1], drop[2], false)
	for index: int in opened_chests:
		_open(index, false)
	_rpc_added(packed[0], packed[1], packed[2], false)


@rpc("authority", "call_remote", "reliable")
func _rpc_added(ids: PackedInt32Array, packed: PackedInt32Array, positions: PackedVector3Array, animate := true) -> void:
	var list := Rules.unpack(packed)
	for i in ids.size():
		if not items.has(ids[i]) and not list[i].is_empty():
			_add_item(ids[i], list[i], positions[i], animate)


@rpc("authority", "call_remote", "reliable")
func _rpc_drop(number: int, pos: Vector3, land: float) -> void:
	_on_drop(number, pos, land)


func _on_drop(number: int, pos: Vector3, land: float, loud := true) -> void:
	if chests.has(number):
		return
	chests[number] = { "pos": pos, "open": false, "node": null, "land": land }
	if NetworkManager.is_dedicated_server():
		return
	chests[number]["node"] = Models.make_drop()
	add_child(chests[number]["node"])
	chests[number]["node"].position = pos
	if loud:
		_game.announce_drop(pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_removed(id: int) -> void:
	_remove_item(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_opened(index: int) -> void:
	_open(index)


func _open(index: int, loud := true) -> void:
	var chest: Dictionary = chests.get(index, {})
	if chest.is_empty() or chest["open"]:
		return
	chest["open"] = true
	if loud:
		Sfx.play_at("broeckeln", at(chest["pos"]), -4.0, 10.0)
	var node: Node3D = chest["node"]
	if node:
		node.get_node("Glow").visible = false
		if is_drop(index):
			node.get_node("Smoke").emitting = false
		else:
			(node.get_child(0) as MeshInstance3D).mesh = Models.mesh("chest_open")
		if loud:
			var fx := Fx.of(_game)
			fx.ring(at(chest["pos"]) + Vector3.UP * 0.05, Models.GOLD, 1.7)
			fx.confetti(at(chest["pos"]) + Vector3.UP * 0.6, [Models.GOLD, Color(1.0, 0.95, 0.75)], 16, 0.55)


func _add_item(id: int, item: Dictionary, pos: Vector3, animate := false) -> void:
	var node: Node3D = null
	if not NetworkManager.is_dedicated_server():
		node = Models.make_pickup(item)
		_put(node, pos)
		if animate:
			node.scale = Vector3.ONE * 0.1
			node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	items[id] = { "item": item, "pos": pos, "node": node }


func _remove_item(id: int) -> void:
	_locks.erase(id)
	_own_locks.erase(id)
	if items.has(id):
		if items[id]["node"]:
			items[id]["node"].queue_free()
		items.erase(id)


# --- Anzeige ---------------------------------------------------------------------------------

## Was die eigene Figur gerade aufheben oder öffnen kann (nicht durch Wände): { "chest": bool, "id", "text", "color" } oder {}.
func nearest(pos: Vector3) -> Dictionary:
	var best := {}
	var best_distance := Rules.REACH
	for index: int in chests:
		var chest: Dictionary = chests[index]
		var spot := at(chest["pos"])
		if is_ready(index) and _near(pos, spot) < best_distance and can_reach(pos, spot, Rules.REACH):
			best_distance = _near(pos, spot)
			best = { "chest": true, "id": index, "text": tr("Lootdrop öffnen") if is_drop(index) else tr("Kiste öffnen"), "color": Rules.RARITY_COLORS[Rules.Rarity.GOLD], "pos": chest["pos"] }
	for id: int in items:
		var entry: Dictionary = items[id]
		if is_locked_here(id):
			continue
		var spot := at(entry["pos"])
		if _near(pos, spot) < best_distance and can_reach(pos, spot, Rules.REACH):
			best_distance = _near(pos, spot)
			best = { "chest": false, "id": id, "text": Rules.label(entry["item"]), "color": Rules.color(entry["item"]), "pos": entry["pos"] }
	return best


func _near(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length() if absf(to.y - from.y) < 2.0 else INF


## Wo noch ungeöffnete Lootdrops liegen (für die Minikarte).
func open_drops() -> Array:
	return chests.keys().filter(func(i: int) -> bool: return is_drop(i) and not chests[i]["open"]).map(
			func(i: int) -> Vector2: return Vector2(chests[i]["pos"].x, chests[i]["pos"].z))


## Sound und Drehung (nur in der Nähe der Kamera).
func update_visuals(delta: float, view: Vector3) -> void:
	for id: int in items:
		var node: Node3D = items[id]["node"]
		if node and node.global_position.distance_squared_to(view) < 900.0:
			node.get_node("Spin").rotation.y += delta * 1.5
	for index: int in chests:
		if is_drop(index):
			var height := maxf(0.0, chests[index]["land"] - _game.clock()) * Rules.DROP_SPEED
			var falling: Node3D = chests[index]["node"].get_node("Falling")
			falling.position.y = height
			falling.get_node("Chute").visible = height > 0.0
	var closest := HUM_RANGE
	var nearest_spot := Vector3.INF
	for index: int in chests:
		var spot := at(chests[index]["pos"])
		if not chests[index]["open"] and view.distance_to(spot) < closest:
			closest = view.distance_to(spot)
			nearest_spot = spot
	if _hum:
		if nearest_spot.is_finite():
			_hum.global_position = nearest_spot
			if not _hum.playing:
				_hum.play()
		elif _hum.playing:
			_hum.stop()
