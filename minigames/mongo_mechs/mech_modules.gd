extends Node3D
## Module der Mongo-Mechs: Sonderfähigkeit auf {interact}. Werte in mech_parts.gd (MODULES).
##   kuppel  fängt kurz fast allen Schaden ab        schock  trifft und bremst alle Gegner ringsum
##   drohne  fliegt mit und schießt von selbst        minen   legt Minen (höchstens MINE_MAX)
##   turbo   schneller laufen und schießen
## Der Server entscheidet (Abklingzeit, Treffer, Minen, Drohnenschüsse) und meldet jede Wirkung allen; gebremst und
## beschleunigt wird auf dem Rechner des Betroffenen, dem das Laufen gehört.

const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")
const Explosion := preload("res://core/explosion.gd")
const DomeShader := preload("res://minigames/mongo_mechs/kuppel.gdshader")

var game # mongo_mechs.gd
var _until: Dictionary = {} # Spieler -> Ende der eigenen Wirkung (ms)
var _slow_until: Dictionary = {} # Spieler -> gebremst bis (ms)
var _ready_at := 0 # eigenes Modul wieder bereit (ms)
var _nodes: Dictionary = {} # Spieler -> Bild der Wirkung (Kuppel, Drohne, Flammen)
var _mine_nodes: Dictionary = {} # Nummer -> Node3D
var _time := 0.0
var _bot_wait := 4.0
# Server
var _next: Dictionary = {}
var _drone_next: Dictionary = {}
var _mines: Dictionary = {} # Nummer -> { "owner", "pos", "armed", "until" }
var _mine_id := 0


func _ready() -> void:
	if not NetworkManager.is_dedicated_server(): # Shader der Kuppel schon beim Laden übersetzen
		var probe := _dome()
		probe.scale = Vector3.ONE * 0.001
		probe.position = Vector3(0, -200, 0)
		add_child(probe)


func begin() -> void:
	clear()
	_ready_at = Time.get_ticks_msec() + 2000


func clear() -> void:
	_until.clear()
	_slow_until.clear()
	_mines.clear()
	for node: Node3D in _nodes.values() + _mine_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	_mine_nodes.clear()


## Nur beim Bauen und nur auf dem eigenen Rechner: zeigt einem Neuling, was das Modul macht (ohne Wirkung).
func demo(id: int, kind: String, seconds: float) -> void:
	_remove_node(id)
	_until.erase(id)
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	if avatar == null:
		return
	var at := avatar.global_position
	match kind:
		"kuppel", "turbo", "drohne":
			_until[id] = Time.get_ticks_msec() + int(seconds * 1000.0)
			_show(id, _dome() if kind == "kuppel" else _turbo() if kind == "turbo" else _drone(NetworkManager.get_player_color(id)))
			Sfx.play_at("laser_laden" if kind == "kuppel" else "boost" if kind == "turbo" else "item_da", at, -4.0, 18.0)
		"schock":
			_shockwave(at)
			Sfx.play_at("druck", at, 0.0, 24.0)
		"minen":
			var mine := _mine(NetworkManager.get_player_color(id))
			mine.position = at + Parts.forward(avatar.facing) * 2.4
			_show_demo_mine(mine, seconds)
			Sfx.play_at("landung", at, -4.0, 14.0)


func _show_demo_mine(mine: Node3D, seconds: float) -> void:
	add_child(mine)
	var tween := mine.create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(mine.queue_free)


func on_out(id: int) -> void:
	_until.erase(id)
	_remove_node(id)


# --- Werte ------------------------------------------------------------------------------

func kind_of(id: int) -> String:
	return str(game._loadouts.get(id, {}).get("module", ""))


func title(id: int) -> String:
	return tr(Parts.MODULES.get(kind_of(id), {}).get("name", "Modul"))


func is_active(id: int) -> bool:
	return Time.get_ticks_msec() < int(_until.get(id, 0))


func armor_of(id: int) -> float:
	return Parts.DOME_ARMOR if is_active(id) and kind_of(id) == "kuppel" else 0.0


func fire_factor(id: int) -> float:
	return Parts.TURBO_FIRE if is_active(id) and kind_of(id) == "turbo" else 1.0


func speed_factor(id: int) -> float:
	var factor := Parts.TURBO_SPEED if is_active(id) and kind_of(id) == "turbo" else 1.0
	return factor * (Parts.SHOCK_SLOW if Time.get_ticks_msec() < int(_slow_until.get(id, 0)) else 1.0)


func status_text() -> String:
	if is_active(game.local_id()):
		return tr("läuft")
	var left := (_ready_at - Time.get_ticks_msec()) / 1000.0
	return tr("bereit") if left <= 0.0 else "%.0f s" % ceilf(left)


# --- Benutzen ---------------------------------------------------------------------------------

func try_use() -> void:
	var kind := kind_of(game.local_id())
	if not game._own_alive() or not Parts.MODULES.has(kind) or Time.get_ticks_msec() < _ready_at:
		return
	_ready_at = Time.get_ticks_msec() + int(float(Parts.MODULES[kind]["cooldown"]) * 1000.0)
	if NetworkManager.is_server():
		server_use(game.local_id())
	else:
		_rpc_use.rpc_id(1)


## Testbot: benutzt das Modul, sobald ein Gegner in passender Nähe ist.
func bot_tick(delta: float, distance: float) -> void:
	_bot_wait -= delta
	var near := { "schock": Parts.SHOCK_REACH, "drohne": Parts.DRONE_REACH, "kuppel": 16.0, "turbo": 18.0, "minen": 12.0 }
	if _bot_wait <= 0.0 and distance < float(near.get(kind_of(game.local_id()), 0.0)):
		_bot_wait = randf_range(1.0, 4.0)
		try_use()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_use() -> void:
	if NetworkManager.is_server():
		server_use(multiplayer.get_remote_sender_id())


func server_use(id: int) -> void:
	var kind := kind_of(id)
	if game._state != game.State.FIGHT or not game._alive.has(id) or not Parts.MODULES.has(kind):
		return
	var now := Time.get_ticks_msec()
	if now < int(_next.get(id, 0)):
		return
	# Etwas Spielraum für schwankende Laufzeiten
	_next[id] = now + int(float(Parts.MODULES[kind]["cooldown"]) * 900.0)
	var data := {}
	var pos: Vector3 = game._avatars.get_raw_position(id)
	match kind:
		"schock":
			data["hit"] = _enemies_near(id, pos, Parts.SHOCK_REACH)
		"minen":
			var own := _mines.keys().filter(func(key: int) -> bool: return _mines[key]["owner"] == id)
			if own.size() >= Parts.MINE_MAX:
				_remove_mine(own.min(), false)
			_mine_id += 1
			data["key"] = _mine_id
			data["pos"] = Vector3(pos.x, 0.0, pos.z)
			_mines[_mine_id] = { "owner": id, "pos": data["pos"], "armed": now + int(Parts.MINE_ARM * 1000.0),
					"until": now + int(float(Parts.MODULES["minen"]["time"]) * 1000.0) }
		"drohne":
			_drone_next[id] = now + 500
	NetworkManager.log_info("Mongo-Mechs: %s nutzt %s%s" % [game.get_player_name(id), kind, " (%d getroffen)" % data["hit"].size() if data.has("hit") else ""])
	_on_used(id, kind, data)
	_send(&"_rpc_used", [id, kind, data])
	for victim: int in data.get("hit", []):
		game._damage(victim, id, Parts.SHOCK_DAMAGE, Vector3.ZERO)


func _enemies_near(id: int, pos: Vector3, reach: float) -> Array:
	return game._alive.filter(func(other: int) -> bool:
		return other != id and not game._same_team(other, id) and game._avatars.get_raw_position(other).distance_to(pos) < reach)


## Server, jedes Bild im Kampf: Drohnen schießen, Minen gehen hoch.
func server_tick() -> void:
	var now := Time.get_ticks_msec()
	for id: int in game._alive.duplicate():
		if kind_of(id) != "drohne" or not is_active(id) or now < int(_drone_next.get(id, 0)):
			continue
		_drone_next[id] = now + int(Parts.DRONE_EVERY * 1000.0)
		var from: Vector3 = game._avatars.get_raw_position(id)
		var best := -1
		var best_distance := Parts.DRONE_REACH
		for other: int in _enemies_near(id, from, Parts.DRONE_REACH):
			var to: Vector3 = game._avatars.get_raw_position(other) - from
			# Deckung zählt in Höhe der Mechs, sonst schösse die Drohne über alles hinweg
			if to.length() < best_distance and Parts.flight_time(from + Vector3.UP * 2.0, to, to.length(), game._obstacles) >= 0.999:
				best = other
				best_distance = to.length()
		if best >= 0:
			_on_drone_shot(id, best)
			_send(&"_rpc_drone_shot", [id, best])
			game._damage(best, id, Parts.DRONE_DAMAGE, Vector3.ZERO)
	for key: int in _mines.keys():
		var mine: Dictionary = _mines.get(key, {})
		if mine.is_empty():
			continue
		if now > int(mine["until"]):
			_remove_mine(key, false)
		elif now > int(mine["armed"]) and not _enemies_near(mine["owner"], mine["pos"], Parts.MINE_TRIGGER).is_empty():
			_remove_mine(key, true)
			NetworkManager.log_info("Mongo-Mechs: Mine von %s explodiert" % game.get_player_name(mine["owner"]))
			game._splash(mine["owner"], mine["pos"] + Vector3.UP, Parts.MINE_DAMAGE, Parts.MINE_SPLASH, -1)


func _remove_mine(key: int, blast: bool) -> void:
	_mines.erase(key)
	_on_mine_gone(key, blast)
	_send(&"_rpc_mine_gone", [key, blast])


func _send(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv(&"rpc_id", [peer, method] + args)


@rpc("authority", "call_remote", "reliable")
func _rpc_used(id: int, kind: String, data: Dictionary) -> void:
	_on_used(id, kind, data)


@rpc("authority", "call_remote", "unreliable")
func _rpc_drone_shot(id: int, target: int) -> void:
	_on_drone_shot(id, target)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_gone(key: int, blast: bool) -> void:
	_on_mine_gone(key, blast)


# --- Wirkung und Bild (überall) ------------------------------------------------------------------

func _on_used(id: int, kind: String, data: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var time: float = Parts.MODULES[kind]["time"]
	if kind in ["kuppel", "drohne", "turbo"]:
		_until[id] = now + int(time * 1000.0)
	for victim: int in data.get("hit", []):
		_slow_until[victim] = now + int(time * 1000.0)
	if NetworkManager.is_dedicated_server():
		return
	var avatar: PlayerAvatar = game._avatars.get_avatar(id)
	if avatar == null:
		return
	var at := avatar.global_position
	match kind:
		"kuppel":
			_show(id, _dome())
			Sfx.play_at("laser_laden", at, -2.0, 18.0)
		"turbo":
			_show(id, _turbo())
			Sfx.play_at("boost", at, -2.0, 18.0)
		"drohne":
			_show(id, _drone(NetworkManager.get_player_color(id)))
			Sfx.play_at("item_da", at, -4.0, 18.0)
		"schock":
			_shockwave(at)
			Sfx.play_at("druck", at, 2.0, 24.0)
			for victim: int in data["hit"]:
				var other: PlayerAvatar = game._avatars.get_avatar(victim)
				if other:
					game._spawn_sparks(other.global_position + Vector3.UP * 2.0, Color(0.6, 1.6, 2.6), 18)
		"minen":
			var mine := _mine(NetworkManager.get_player_color(id))
			mine.position = data["pos"]
			add_child(mine)
			_mine_nodes[data["key"]] = mine
			Sfx.play_at("landung", at, -4.0, 14.0)


func _on_drone_shot(id: int, target: int) -> void:
	var victim: PlayerAvatar = game._avatars.get_avatar(target)
	if NetworkManager.is_dedicated_server() or victim == null or not _nodes.has(id) or not is_instance_valid(_nodes[id]):
		return
	var from: Vector3 = _nodes[id].global_position
	var to := victim.global_position + Vector3.UP * 2.0
	var beam := _part(_cylinder(0.035, from.distance_to(to)), _glow(Color(2.4, 1.5, 0.4)), Vector3.ZERO)
	add_child(beam)
	beam.look_at_from_position((from + to) / 2.0, to, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	beam.create_tween().tween_property(beam, "scale", Vector3(0.05, 1, 0.05), 0.12)
	get_tree().create_timer(0.13).timeout.connect(beam.queue_free)
	Sfx.play_at("mg_schuss", from, -14.0, 14.0, 0.1, 1.5)


func _on_mine_gone(key: int, blast: bool) -> void:
	var node: Node3D = _mine_nodes.get(key)
	_mine_nodes.erase(key)
	if node == null or not is_instance_valid(node):
		return
	if blast:
		Explosion.spawn(game._effects, node.global_position + Vector3.UP * 0.6, 0.9, 34.0)
	node.queue_free()


func _show(id: int, node: Node3D) -> void:
	_remove_node(id)
	_nodes[id] = node
	add_child(node)


func _remove_node(id: int) -> void:
	var node: Node3D = _nodes.get(id)
	_nodes.erase(id)
	if node and is_instance_valid(node):
		node.queue_free()


func _process(delta: float) -> void:
	_time += delta
	for id: int in _nodes.keys():
		var avatar: PlayerAvatar = game._avatars.get_avatar(id)
		if avatar == null or not is_active(id):
			_remove_node(id)
			continue
		var node: Node3D = _nodes[id]
		node.position = avatar.global_position
		if kind_of(id) == "drohne":
			node.position += Vector3(cos(_time * 1.6) * 1.9, Parts.DRONE_HEIGHT + sin(_time * 3.0) * 0.2, sin(_time * 1.6) * 1.9)
			node.rotation.y = -_time * 1.6
			for i in 4:
				node.get_child(i).rotation.y += delta * 40.0
	for node: Node3D in _mine_nodes.values(): # Lämpchen blinkt
		(node.get_child(0) as Node3D).visible = fposmod(_time * 2.5, 1.0) < 0.5


# --- Modelle -----------------------------------------------------------------------------------------

func _dome() -> Node3D:
	var root := Node3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 3.1
	mesh.height = 6.2
	mesh.radial_segments = 24
	mesh.rings = 12
	var material := ShaderMaterial.new()
	material.shader = DomeShader
	root.add_child(_part(mesh, material, Vector3(0, 1.7, 0)))
	return root


func _turbo() -> Node3D:
	var root := Node3D.new()
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.5
	fire.position.y = 0.4
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	fire.emission_ring_axis = Vector3.UP
	fire.emission_ring_radius = 1.5
	fire.emission_ring_inner_radius = 0.9
	fire.emission_ring_height = 0.2
	fire.direction = Vector3.UP
	fire.spread = 12.0
	fire.gravity = Vector3(0, 6, 0)
	fire.initial_velocity_min = 2.0
	fire.initial_velocity_max = 5.0
	fire.scale_amount_min = 0.4
	fire.scale_amount_max = 1.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.34, 0.16)
	mesh.material = _glow(Color(2.6, 1.1, 0.25))
	fire.mesh = mesh
	root.add_child(fire)
	return root


func _drone(color: Color) -> Node3D:
	var root := Node3D.new()
	var dark := _plain(Color(0.16, 0.17, 0.2))
	for i in 4: # Rotoren zuerst: _process dreht die ersten vier
		var at := Vector3(0.55 if i & 1 else -0.55, 0.16, 0.55 if i & 2 else -0.55)
		var rotor := _part(_box(Vector3(0.62, 0.02, 0.08)), dark, at)
		root.add_child(rotor)
	for i in 4:
		var at := Vector3(0.55 if i & 1 else -0.55, 0.05, 0.55 if i & 2 else -0.55)
		root.add_child(_part(_cylinder(0.09, 0.2), dark, at))
		var strut := _part(_box(Vector3(0.7, 0.07, 0.09)), dark, at * Vector3(0.5, 1, 0.5))
		strut.rotation.y = -atan2(at.z, at.x)
		root.add_child(strut)
	root.add_child(_part(_box(Vector3(0.6, 0.28, 0.6)), _plain(color), Vector3.ZERO))
	root.add_child(_part(_box(Vector3(0.3, 0.12, 0.1)), _glow(Color(2.2, 0.4, 0.3)), Vector3(0, 0, -0.32)))
	var gun := _part(_cylinder(0.06, 0.5), dark, Vector3(0, -0.2, -0.2))
	gun.rotation.x = PI / 2.0
	root.add_child(gun)
	return root


func _mine(color: Color) -> Node3D:
	var root := Node3D.new()
	var lamp := _part(_box(Vector3(0.16, 0.12, 0.16)), _glow(Color(2.6, 0.3, 0.2)), Vector3(0, 0.34, 0))
	root.add_child(lamp)
	root.add_child(_part(_cylinder(0.55, 0.16), _plain(Color(0.2, 0.2, 0.23)), Vector3(0, 0.08, 0)))
	root.add_child(_part(_cylinder(0.38, 0.14), _plain(color), Vector3(0, 0.22, 0)))
	for i in 6:
		var a := TAU * i / 6.0
		root.add_child(_part(_box(Vector3(0.12, 0.2, 0.12)), _plain(Color(0.95, 0.75, 0.12)), Vector3(cos(a) * 0.5, 0.12, sin(a) * 0.5)))
	return root


func _shockwave(at: Vector3) -> void:
	for i in 3:
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.9
		mesh.outer_radius = 1.0
		mesh.rings = 32
		mesh.ring_segments = 6
		var ring := _part(mesh, _glow(Color(0.5, 1.5, 2.6)), at + Vector3.UP * (0.4 + i * 0.9))
		ring.scale = Vector3(0.6, 1.5, 0.6)
		add_child(ring)
		var tween := ring.create_tween()
		tween.tween_interval(i * 0.06)
		tween.tween_property(ring, "scale", Vector3(Parts.SHOCK_REACH, 0.4, Parts.SHOCK_REACH), 0.45) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_callback(ring.queue_free)


static func _part(mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	return node


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return mesh


static func _plain(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	return material


static func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
