extends Node3D
## Beute auf der Karte: Kisten und herumliegende Gegenstände.
##
## Die Plätze stehen durch die Karte fest und sind überall gleich. Was darin liegt, weiß nur der
## Server: Er schickt beim Start einmal alles, was offen herumliegt (_rpc_snapshot), und danach
## nur noch Änderungen (geöffnet, dazugekommen, weg). Nichts davon geht jeden Frame übers Netz.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")

const SEED := 1940
const VIEW_RANGE := 90.0
const HUM_RANGE := 14.0
const CHEST_SIZE := Vector3(1.0, 0.7, 0.62)

## Kisten: Index -> { "pos", "open", "node" }
var chests: Dictionary = {}
## Herumliegendes: Nummer -> { "item", "pos", "node" }
var items: Dictionary = {}
## Nur Server: so viele Kisten gingen auf.
var opened := 0

var _game: Minigame
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _contents: Dictionary = {}   # nur Server: Kiste -> Array von Gegenständen
var _snapshot_sent: Dictionary = {} # nur Server: wer den Anfangsstand schon hat
var _hum: AudioStreamPlayer3D


# --- Aufbau (überall gleich) ---------------------------------------------------------------

func setup(game: Minigame, map: BrMap) -> void:
	_game = game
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
			ground.append(c + Vector3(0, 2.0 * (BrMap.WALL_H + 0.2), 0))
	chest_spots.append(Vector3(90, 2.6, 114)) # Deck des Schiffs
	_scatter(map, rng, chest_spots, Rules.CHESTS, 1.0)
	_scatter(map, rng, ground, Rules.GROUND_SPOTS, 0.6)
	return { "chests": chest_spots, "ground": ground }


## Bis count Plätze im Freien ergänzen, gut verteilt.
static func _scatter(map: BrMap, rng: RandomNumberGenerator, spots: Array[Vector3], count: int, margin: float) -> void:
	var gap := 26.0
	while spots.size() < count:
		var x := rng.randf_range(-108.0, 108.0)
		var z := rng.randf_range(-108.0, 100.0)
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
	var band := BoxMesh.new()
	band.size = Vector3(0.5, 0.05, 0.68)
	var glow := Models.make_mesh_node(band, Models.glow_material(Rules.RARITY_COLORS[Rules.Rarity.GOLD]))
	glow.name = "Glow"
	glow.position.y = 0.46
	node.add_child(glow)
	node.position = pos
	add_child(node)
	_limit_view(node)
	chests[index]["node"] = node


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
	_rpc_snapshot.rpc_id(id, _opened_list(), _pack_items(items.keys()))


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


func _broadcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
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
	if chest.is_empty() or chest["open"] or not can_reach(from, chest["pos"], Rules.SERVER_REACH):
		return false
	opened += 1
	_open(index)
	_broadcast(&"_rpc_opened", [index])
	var out: Vector3 = from - chest["pos"]
	spill(_contents.get(index, []), chest["pos"], Vector2(out.x, out.z).angle())
	_contents.erase(index)
	return true


## Gegenstand nehmen. Liefert ihn (und entfernt ihn von der Karte) oder {}.
func server_take(id: int, from: Vector3) -> Dictionary:
	var entry: Dictionary = items.get(id, {})
	if entry.is_empty() or not can_reach(from, entry["pos"], Rules.SERVER_REACH):
		return {}
	server_remove(id)
	return entry["item"]


func server_remove(id: int) -> void:
	_remove_item(id)
	_broadcast(&"_rpc_removed", [id])


## Gegenstände rund um pos auf den Boden legen (Blickwinkel in x/z-Ebene).
func spill(list: Array, pos: Vector3, angle: float) -> void:
	if list.is_empty():
		return
	var ids: Array = []
	for i in list.size():
		var turn := angle + (i - (list.size() - 1) / 2.0) * (TAU / maxi(6, list.size()))
		_add_item(_next_id, list[i], _floor_spot(pos, Vector3(cos(turn), 0, sin(turn)), 1.1))
		ids.append(_next_id)
		_next_id += 1
	_broadcast(&"_rpc_added", _pack_items(ids))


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
func _rpc_snapshot(opened_chests: Array, packed: Array) -> void:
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
		Sfx.play_at("broeckeln", chest["pos"], -4.0, 10.0)
	var node: Node3D = chest["node"]
	if node:
		node.get_node("Glow").visible = false
		(node.get_child(0) as MeshInstance3D).mesh = Models.mesh("chest_open")


func _add_item(id: int, item: Dictionary, pos: Vector3, animate := false) -> void:
	var node: Node3D = null
	if not NetworkManager.is_dedicated_server():
		node = Models.make_pickup(item)
		node.position = pos
		add_child(node)
		_limit_view(node)
		if animate:
			node.scale = Vector3.ONE * 0.1
			node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	items[id] = { "item": item, "pos": pos, "node": node }


func _remove_item(id: int) -> void:
	if items.has(id):
		if items[id]["node"]:
			items[id]["node"].queue_free()
		items.erase(id)


# --- Anzeige ---------------------------------------------------------------------------------

## Was die eigene Figur gerade aufheben oder öffnen kann: { "chest": bool, "id", "text", "color" } oder {}.
func nearest(pos: Vector3) -> Dictionary:
	var best := {}
	var best_distance := Rules.REACH
	for index: int in chests:
		var chest: Dictionary = chests[index]
		if not chest["open"] and _near(pos, chest["pos"]) < best_distance:
			best_distance = _near(pos, chest["pos"])
			best = { "chest": true, "id": index, "text": "Kiste öffnen", "color": Rules.RARITY_COLORS[Rules.Rarity.GOLD], "pos": chest["pos"] }
	for id: int in items:
		var entry: Dictionary = items[id]
		if _near(pos, entry["pos"]) < best_distance:
			best_distance = _near(pos, entry["pos"])
			best = { "chest": false, "id": id, "text": Rules.label(entry["item"]), "color": Rules.color(entry["item"]), "pos": entry["pos"] }
	return best


func _near(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length() if absf(to.y - from.y) < 2.0 else INF


## Sound und Drehung (nur in der Nähe der Kamera).
func update_visuals(delta: float, view: Vector3) -> void:
	for id: int in items:
		var node: Node3D = items[id]["node"]
		if node and node.position.distance_squared_to(view) < 900.0:
			node.get_node("Spin").rotation.y += delta * 1.5
	var closest := HUM_RANGE
	var at := Vector3.INF
	for index: int in chests:
		if not chests[index]["open"] and view.distance_to(chests[index]["pos"]) < closest:
			closest = view.distance_to(chests[index]["pos"])
			at = chests[index]["pos"]
	if _hum:
		if at.is_finite():
			_hum.global_position = at
			if not _hum.playing:
				_hum.play()
		elif _hum.playing:
			_hum.stop()
