extends Node3D
## Kampf im Battle Royale: Waffen, Geschosse, Granaten, Heilung, Schilde und Inventar.
##
## Server: entscheidet alles. Ein Client schickt nur Wünsche (schießen auf Punkt X, nachladen, Platz
##         wechseln, umsortieren, aufheben, ablegen); geprüft werden Phase, Feuerrate, Munition und Reichweite.
##         Schüsse gehen von der geprüften Position der Figur aus, die Streuung würfelt der Server.
## Clients: Eingaben, Kamera beim Zielen, Anzeige und Effekte.
##
## Schaden läuft immer über _game.server_damage(), dort geht auch der Schild ab.
## Sammelt, was in einem Schritt passiert, und schickt es gebündelt alle SYNC Sekunden.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrFighter := preload("res://minigames/battle_royale/br_fighter.gd")
const BrAvatarSync := preload("res://minigames/battle_royale/br_avatar_sync.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrEffects := preload("res://minigames/battle_royale/br_effects.gd")
const BrHud := preload("res://minigames/battle_royale/br_hud.gd")
const BrIcons := preload("res://minigames/battle_royale/br_icons.gd")
const BrInventory := preload("res://minigames/battle_royale/br_inventory.gd")
const BrThrowPreview := preload("res://minigames/battle_royale/br_throw_preview.gd")
const BrFirstPerson := preload("res://minigames/battle_royale/br_first_person.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")
const ScopeOverlay := preload("res://minigames/scharfschuetzen/scope_overlay.gd")
const Explosion := preload("res://core/explosion.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const MenuPad := preload("res://ui/menu_pad.gd")

const HITBOX_LAYER := 4
const SYNC := 0.05
const MUZZLE := 1.4
const MUZZLE_CROUCH := 0.95
## Ab dieser Höhe über den Füßen ist es ein Kopftreffer.
const HEAD := 1.37
const HEAD_CROUCH := 1.0
## Trefferzone stehend, geduckt, am Boden liegend: [Höhe, Radius]
const HITBOX := [1.9, 0.42]
const HITBOX_CROUCH := [1.5, 0.42]
const HITBOX_DOWN := [1.1, 0.5]
const GRENADE_GRAVITY := 18.0
const FOV_NORMAL := 70.0
const FOV_AIM := 48.0
const FOV_SCOPE := 16.0
## [Sound, Lautstärke, Tonhöhe, Reichweite]
const SOUNDS := {
	"pistol": ["revolver", -4.0, 1.1, 25.0], "smg": ["mg_schuss", -4.0, 1.2, 22.0], "rifle": ["mg_schuss", 0.0, 0.85, 30.0],
	"shotgun": ["gewehr", 0.0, 0.75, 25.0], "sniper": ["gewehr", 2.0, 1.0, 40.0], "rocket": ["boost", 0.0, 0.8, 30.0],
}

## battle_royale.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _game: Variant
var _loot: BrLoot
var _avatars: BrAvatarSync
var _rng := RandomNumberGenerator.new()
var _hitboxes: Dictionary = {}    # Peer-ID -> StaticBody3D
var _holders: Dictionary = {}     # Peer-ID -> Node3D mit der Waffe in der Hand
var _knife_holders: Dictionary = {} # Peer-ID -> Node3D in der rechten Hand (Messer)
var _projectiles: Dictionary = {} # Nummer -> { "kind", "pos", "vel", "fuse", "by", "rarity", "node" }

# Nur Server
var fighters: Dictionary = {}     # Peer-ID -> BrFighter
## Für das Log: abgegebene Schüsse/Würfe/Benutzungen je Art und Trefferschaden.
var stats := { "uses": {}, "damage": 0.0, "taken": 0 }
var _held: Dictionary = {}        # Peer-ID -> [Art, Stufe], zuletzt gemeldet
var _shots: Array = []            # noch zu verteilen: [Schütze, Art, Einschläge]
var _hits: Dictionary = {}        # Schütze -> Schaden seit der letzten Meldung
var _next_projectile := 1
var _sync_timer := 0.0
var _last_request: Dictionary = {} # Peer-ID -> Zeit der letzten Aufheben-Anfrage

# Lokal
## Wunschabstand der Kamera.
var camera_distance := 5.5
var own_slots: Array = []
var own_selected := 0
var _own_reload := -1.0
var _own_use := -1.0
var _fire_wait := 0.0
var _trigger := false
var _clicked := false
var _aiming := false
## Granate: Abzug gehalten (Flugbahn zu sehen), Loslassen wirft. Dazu der Platz, auf dem sie lag.
var _throwing := false
var _throw_slot := 0
var _preview: BrThrowPreview
var _pad_held := 0 # Controller: LB (-1) oder RB (1) schon gedrückt
var _face_time := 0.0
var _target := {}
var effects: BrEffects
var _fx: Fx
var _hud: BrHud
var _first_person: BrFirstPerson # Arme und Gegenstand in der Ich-Sicht
var _shown: Dictionary = {} # Peer-ID -> [Art, Stufe], was die Figur gerade sichtbar trägt
var _inventory: BrInventory
var pad_play: Node # pad_play.gd, nur mit Bild
var _scope: ScopeOverlay
var _camera: ThirdPersonCamera
## Eigene Schüsse in dieser Runde (für die Führung, br_guide.gd)
var own_shots := 0


## Heilt oder trinkt man gerade?
func is_using_now() -> bool:
	return _own_use >= 0.0


func setup(game: Node, loot: BrLoot, avatars: BrAvatarSync) -> void:
	_game = game
	_loot = loot
	_avatars = avatars
	_rng.randomize()
	for id: int in game.players:
		fighters[id] = BrFighter.new()
		_add_hitbox(id, avatars.get_avatar(id))
	if NetworkManager.is_dedicated_server():
		return
	for id: int in game.players:
		var holder := Node3D.new()
		holder.position = Vector3(0.12, 1.18, -0.42)
		avatars.get_avatar(id).character.get_node("Model").add_child(holder)
		_holders[id] = holder
		# Messer in der Faust, Klinge schräg nach vorn unten; schwingt mit dem Arm
		var hand := Node3D.new()
		hand.position = Vector3(0, -0.5, -0.02)
		hand.rotation = Vector3(deg_to_rad(-55.0), 0, 0)
		hand.scale = Vector3.ONE * 1.6 # sonst sieht man es von hinten kaum
		avatars.get_avatar(id).character.get_node("Model/ArmR").add_child(hand)
		_knife_holders[id] = hand
	for i in Rules.SLOTS:
		own_slots.append({})
	own_slots[Rules.KNIFE_SLOT] = Rules.make_item("knife")
	effects = BrEffects.new()
	add_child(effects)
	_fx = Fx.of(game)


## Nur Clients: Anzeige und Kamera.
func setup_view(hud_parent: Control, camera: ThirdPersonCamera) -> void:
	_camera = camera
	_camera.pitch_max = 1.1
	_scope = ScopeOverlay.new()
	_scope.visible = false
	hud_parent.add_child(_scope)
	_hud = BrHud.new()
	hud_parent.add_child(_hud)
	_inventory = BrInventory.new()
	_inventory.moved.connect(_swap)
	_inventory.picked.connect(_select)
	_inventory.dropped.connect(_drop_slot)
	hud_parent.add_child(_inventory)
	BrIcons.prepare(self)
	_preview = BrThrowPreview.new()
	add_child(_preview)


func _add_hitbox(id: int, avatar: PlayerAvatar) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = HITBOX_LAYER
	body.collision_mask = 0
	body.set_meta("player_id", id)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	avatar.add_child(body)
	_hitboxes[id] = body
	_fit_hitbox(id)


func _hitbox_size(id: int, anim: String) -> Vector2:
	var size: Array = HITBOX_DOWN if _game.is_down(id) else (HITBOX_CROUCH if anim.begins_with("crouch") else HITBOX)
	return Vector2(size[0], size[1])


func _fit_hitbox(id: int) -> void:
	var size := _hitbox_size(id, "crouch" if _is_crouching(id) else "")
	var collision: CollisionShape3D = _hitboxes[id].get_child(0)
	# In der Luft geschützt, Schüsse fliegen vorbei (cast_shot prüft die Ebene)
	(_hitboxes[id] as StaticBody3D).collision_layer = HITBOX_LAYER if _game.on_ground(id) else 0
	(collision.shape as CapsuleShape3D).height = size[0]
	(collision.shape as CapsuleShape3D).radius = size[1]
	collision.position.y = size[0] / 2.0


func _is_crouching(id: int) -> bool:
	var avatar := _avatars.get_avatar(id)
	return avatar != null and avatar.character.anim.begins_with("crouch")


func _physics_process(delta: float) -> void:
	if _game == null:
		return
	for id: int in _hitboxes: # geduckt oder am Boden: niedrigere Trefferzone
		_fit_hitbox(id)
	if not _game.is_server():
		for p: Dictionary in _projectiles.values():
			_fly(p, delta)


# --- Server: Wünsche der Clients -------------------------------------------------------------

## Darf dieser Spieler gerade etwas tun?
func _may_act(id: int) -> bool:
	return _game.is_server() and fighters.has(id) and _game.can_fight(id)


## Linksklick: schießen, werfen oder benutzen. point = Ziel des Fadenkreuzes, claims = wo der Schütze die anderen sah.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_primary(point: Vector3, aiming: bool, claims: Array = []) -> void:
	if point.is_finite():
		server_primary(_game.get_sender_id(), _game.metro().to_world(point), aiming, claims)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_reload() -> void:
	var id: int = _game.get_sender_id()
	if _may_act(id):
		fighters[id].start_reload(_game.clock())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_select(slot: int) -> void:
	var id: int = _game.get_sender_id()
	if _may_act(id):
		fighters[id].select(slot)


## Zwei Plätze im Inventar tauschen.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_swap(from: int, to: int) -> void:
	server_swap(_game.get_sender_id(), from, to)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_drop() -> void:
	server_drop(_game.get_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_interact(is_chest: bool, number: int) -> void:
	server_interact(_game.get_sender_id(), is_chest, number)


func server_primary(id: int, point: Vector3, aiming: bool, claims: Array = []) -> bool:
	if not _may_act(id):
		return false
	var fighter: BrFighter = fighters[id]
	var item: Dictionary = fighter.item().duplicate()
	if item.is_empty():
		return false
	var origin := _muzzle(id)
	var dir := (point - origin).normalized()
	if dir.is_zero_approx():
		return false
	var now: float = _game.clock()
	if Rules.is_knife(item):
		if not fighter.try_stab(now):
			return false
		_count_use("knife")
		_server_stab(id, origin, dir)
		return true
	if Rules.is_weapon(item):
		if not fighter.try_fire(now):
			return false
		_count_use(item["kind"])
		if item["kind"] == "rocket":
			_launch("rocket", origin, dir * Rules.ROCKET_SPEED, 6.0, id, item["rarity"])
			_shots.append([id, Rules.KINDS.find("rocket"), PackedVector3Array()])
		else:
			_server_shot(id, item, origin, dir, aiming, claims)
		return true
	if item["kind"] == "grenade":
		if not fighter.try_throw(now):
			return false
		_count_use("grenade")
		_launch("grenade", origin, _throw_velocity(dir), Rules.GRENADE_FUSE, id, -1)
		return true
	return fighter.start_use(now, _game.health_of(id), _game.shield_of(id))


func server_interact(id: int, is_chest: bool, number: int) -> bool:
	if not _may_act(id) or fighters[id].is_using():
		return false
	var now: float = _game.clock()
	if now - float(_last_request.get(id, -1.0)) < 0.15:
		return false
	_last_request[id] = now
	var pos: Vector3 = _avatars.position_of(id)
	if is_chest:
		return _loot.server_open(number, pos)
	var item := _loot.server_take(number, pos, id)
	if item.is_empty():
		return false
	stats["taken"] += 1
	var left: Dictionary = fighters[id].take_in(item)
	if not left.is_empty():
		_loot.spill([left], pos, _facing_angle(id), id)
	return true


func server_swap(id: int, from: int, to: int) -> bool:
	if _may_act(id) and fighters[id].swap(from, to):
		return true
	if fighters.has(id): # der Client hat schon getauscht: seine Anzeige berichtigen
		fighters[id].dirty = true
	return false


func server_drop(id: int) -> void:
	if not _may_act(id):
		return
	var item: Dictionary = fighters[id].drop_selected()
	if not item.is_empty():
		_loot.spill([item], _avatars.position_of(id), _facing_angle(id), id)


## Ausgeschieden oder gegangen: das ganze Inventar liegt da, wo der Spieler war.
func server_out(id: int) -> void:
	if fighters.has(id):
		_loot.spill(fighters[id].drop_all(), _avatars.position_of(id), 0.0)
		fighters.erase(id)


func _facing_angle(id: int) -> float:
	var facing: float = _avatars._latest[id][1]
	return Vector2(-sin(facing), -cos(facing)).angle()


func _muzzle(id: int) -> Vector3:
	return _avatars.position_of(id) + Vector3.UP * (MUZZLE_CROUCH if _is_crouching(id) else MUZZLE)


func _count_use(kind: String) -> void:
	stats["uses"][kind] = int(stats["uses"].get(kind, 0)) + 1


# --- Server: Treffer -------------------------------------------------------------------------

func _server_shot(id: int, item: Dictionary, origin: Vector3, dir: Vector3, aiming: bool, claims: Array = []) -> void:
	var weapon: Dictionary = Rules.WEAPONS[item["kind"]]
	var ends := PackedVector3Array()
	var damages := {}
	for pellet in weapon["pellets"]:
		var way := _spread(dir, weapon["spread_aim"] if aiming else weapon["spread"])
		var to: Vector3 = origin + way * float(weapon["range"])
		var hit := _avatars.cast_shot(id, origin, to, claims, _hitboxes, _hitbox_size)
		if hit.is_empty():
			ends.append(to)
			continue
		ends.append(hit["position"])
		var victim: int = hit["id"]
		if victim >= 0:
			var crouched := String(hit["pose"][2]).begins_with("crouch")
			var head: bool = hit["position"].y - hit["pose"][0].y > (HEAD_CROUCH if crouched else HEAD)
			damages[victim] = float(damages.get(victim, 0.0)) + Rules.damage(item["kind"], item["rarity"], head)
	_shots.append([id, Rules.KINDS.find(item["kind"]), _ends_for(id, ends)])
	for victim: int in damages:
		_hurt(victim, damages[victim], id)


## Messerstich: trifft den nächsten Gegner, dessen Trefferzone (dieselbe Kapsel wie für Schüsse)
## in Reichweite vor der Brust liegt, ohne Wand dazwischen. Teamkollegen nie.
func _server_stab(id: int, origin: Vector3, dir: Vector3) -> void:
	var best := -1
	var best_distance := INF
	var best_point := Vector3.ZERO
	var space := get_world_3d().direct_space_state
	for victim: int in _game.targets():
		if victim == id or _game.same_unit(victim, id) or not _hitboxes.has(victim):
			continue
		var size: Array = HITBOX_DOWN if _game.is_down(victim) else (HITBOX_CROUCH if _is_crouching(victim) else HITBOX)
		var feet: Vector3 = _avatars.position_of(victim)
		var point := Geometry3D.get_closest_point_to_segment(origin,
				feet + Vector3.UP * float(size[1]), feet + Vector3.UP * maxf(size[1], size[0] - size[1]))
		var to := point - origin
		var distance := to.length() - float(size[1])
		if distance > Rules.KNIFE["range"] or distance >= best_distance:
			continue
		if to.length() > 0.5 and rad_to_deg(dir.angle_to(to)) > Rules.KNIFE["cone"]:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, point, 1)).is_empty():
			continue
		best = victim
		best_distance = distance
		best_point = point - to.normalized() * float(size[1])
	var ends := PackedVector3Array()
	if best >= 0:
		ends.append(best_point)
		_hurt(best, Rules.knife_damage(), id)
	_shots.append([id, Rules.KINDS.find("knife"), _ends_for(id, ends)])


## Einschläge für die Anzeige: Wer im Zug schießt, dessen Schüsse sieht jeder Rechner in seinem Wagen (Netzpositionen).
func _ends_for(id: int, ends: PackedVector3Array) -> PackedVector3Array:
	var frame: int = _game.ride_of(id)
	if frame >= 0:
		for i in ends.size():
			ends[i] = _game.metro().to_net(ends[i], frame)
	return ends


func _ray(from: Vector3, to: Vector3, shooter: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | HITBOX_LAYER)
	if _hitboxes.has(shooter):
		query.exclude = [(_hitboxes[shooter] as StaticBody3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _spread(dir: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return dir
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var tilted := dir.rotated(side, deg_to_rad(degrees) * sqrt(_rng.randf()))
	return tilted.rotated(dir, _rng.randf() * TAU).normalized()


## Teamkollegen verletzt man nie, sich selbst (Granate, Rakete) schon.
func _hurt(victim: int, amount: float, by: int) -> void:
	if victim != by and _game.same_unit(victim, by):
		return
	var done: float = _game.server_damage(victim, amount, _game.Cause.PLAYER, by)
	if done > 0.0 and victim != by:
		_hits[by] = float(_hits.get(by, 0.0)) + done
		stats["damage"] += done


## Schaden im Umkreis; Wände schützen.
func explode(pos: Vector3, damage: float, by: int) -> void:
	var space := get_world_3d().direct_space_state
	for id: int in _game.targets():
		var feet: Vector3 = _avatars.position_of(id)
		var factor := Rules.blast_factor(maxf(0.0, pos.distance_to(feet + Vector3.UP * 0.9) - 0.4))
		if factor <= 0.0:
			continue
		for height: float in [0.9, 1.6]:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, feet + Vector3.UP * height, 1)).is_empty():
				_hurt(id, damage * factor, by)
				break


# --- Geschosse (Server rechnet, Clients fliegen dieselbe Bahn mit) --------------------------------

func _launch(kind: String, pos: Vector3, vel: Vector3, fuse: float, by: int, rarity: int) -> void:
	var number := _next_projectile
	_next_projectile += 1
	_on_launched(number, kind, pos, vel)
	_projectiles[number].merge({ "fuse": fuse, "by": by, "rarity": rarity })
	_broadcast(&"_rpc_launched", [number, kind, _game.metro().net_of(pos), vel])


@rpc("authority", "call_remote", "reliable")
func _rpc_launched(number: int, kind: String, pos: Vector3, vel: Vector3) -> void:
	_on_launched(number, kind, _game.metro().to_world(pos), vel)


func _on_launched(number: int, kind: String, pos: Vector3, vel: Vector3) -> void:
	var node: Node3D = null
	if not NetworkManager.is_dedicated_server():
		if kind == "grenade":
			node = Models.make_item("grenade", -1)
		else:
			node = Models.make_mesh_node(Models.mesh("rocket"), Models.material())
			node.scale = Vector3.ONE * 0.6
			node.add_child(Models.make_mesh_node(_spark_mesh(), Models.glow_material(Color(1.0, 0.6, 0.2))))
		add_child(node)
		node.global_position = pos
		if kind == "rocket":
			node.look_at(pos + vel, Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT)
	_projectiles[number] = { "kind": kind, "pos": pos, "vel": vel, "node": node }


func _spark_mesh() -> Mesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh


func _throw_velocity(dir: Vector3) -> Vector3:
	return dir * Rules.GRENADE_SPEED + Vector3.UP * Rules.GRENADE_LIFT


## Ein Schritt Granatenflug, für den echten Wurf und die Flugbahn davor. p: { "pos", "vel" }. Liefert den Aufprall oder {}.
func _grenade_step(p: Dictionary, delta: float) -> Dictionary:
	p["vel"] += Vector3.DOWN * GRENADE_GRAVITY * delta
	var to: Vector3 = p["pos"] + p["vel"] * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p["pos"], to, 1))
	if hit.is_empty():
		p["pos"] = to
		return hit
	p["pos"] = hit["position"] + hit["normal"] * 0.06
	p["vel"] = p["vel"].bounce(hit["normal"]) * 0.42
	if p["vel"].length() < 0.8:
		p["vel"] = Vector3.ZERO
	return hit


## Flugbahn eines Wurfs von origin auf point, in den Schritten des Servers bis zum ersten Aufprall oder bis der Zünder
## abläuft: { "points": PackedVector3Array, "normal": Richtung der getroffenen Fläche, "hit": Aufprall? }
func throw_path(origin: Vector3, point: Vector3) -> Dictionary:
	var p := { "pos": origin, "vel": _throw_velocity((point - origin).normalized()) }
	var points := PackedVector3Array([origin])
	var delta := 1.0 / Engine.physics_ticks_per_second
	var fuse := Rules.GRENADE_FUSE
	while fuse > 0.0:
		fuse -= delta
		var hit := _grenade_step(p, delta)
		points.append(p["pos"])
		if not hit.is_empty():
			return { "points": points, "normal": hit["normal"], "hit": true }
	return { "points": points, "normal": Vector3.UP, "hit": false }


## Einen Schritt weiter. Granaten prallen an der Karte ab, Raketen fliegen geradeaus.
func _fly(p: Dictionary, delta: float) -> void:
	p["pos"] = _game.metro().carry(p["pos"]) # im Wagen fliegt sie mit
	if p["kind"] == "grenade":
		_grenade_step(p, delta)
	else:
		p["pos"] += p["vel"] * delta
	if p["node"]:
		p["node"].global_position = p["pos"]
		effects.trail(p["node"].get_instance_id(), p["pos"], Color(0.95, 0.9, 0.85) if p["kind"] == "rocket" else Color(1.0, 0.75, 0.35, 0.5))
		if p["kind"] == "grenade":
			p["node"].rotation.x += p["vel"].length() * delta


func _server_projectiles(delta: float) -> void:
	for number: int in _projectiles.keys():
		var p: Dictionary = _projectiles[number]
		p["fuse"] -= delta
		var from: Vector3 = p["pos"]
		var boom := false
		if p["kind"] == "rocket":
			var hit := _ray(from, from + p["vel"] * delta, p["by"])
			if not hit.is_empty():
				boom = true
				p["pos"] = hit["position"] - p["vel"].normalized() * 0.15
		if not boom:
			_fly(p, delta)
		if boom or p["fuse"] <= 0.0:
			var damage := Rules.GRENADE_DAMAGE if p["kind"] == "grenade" else Rules.damage("rocket", p["rarity"])
			explode(p["pos"] + Vector3.UP * (0.15 if p["kind"] == "grenade" else 0.0), damage, p["by"])
			_on_exploded(number, p["pos"])
			_broadcast(&"_rpc_exploded", [number, _game.metro().net_of(p["pos"])])


@rpc("authority", "call_remote", "reliable")
func _rpc_exploded(number: int, pos: Vector3) -> void:
	_on_exploded(number, _game.metro().to_world(pos))


func _on_exploded(number: int, pos: Vector3) -> void:
	if _projectiles.has(number):
		if _projectiles[number]["node"]:
			_projectiles[number]["node"].queue_free()
		_projectiles.erase(number)
	if NetworkManager.is_dedicated_server():
		return
	Explosion.spawn(self, pos, 1.3, 45.0)
	_fx.ring(pos + Vector3.UP * 0.1, Color(1.0, 0.62, 0.25), Rules.BLAST_RADIUS) # so weit reicht der Schaden
	_fx.dust(pos, 2.4, Color(0.42, 0.37, 0.33))
	_fx.splinters(pos, Color(0.3, 0.26, 0.23), 18, 1.6)
	if _camera and _camera.global_position.distance_to(pos) < 15.0:
		_camera.kick(0.5)


# --- Server: Schritt und Verteilen -------------------------------------------------------------

func server_tick(delta: float) -> void:
	var now: float = _game.clock()
	_server_projectiles(delta)
	for id: int in fighters:
		var done: String = fighters[id].tick(now)
		if done != "":
			_count_use(done)
			var result := BrFighter.apply_use(done, _game.health_of(id), _game.shield_of(id))
			_game.server_set_vitals(id, result[0], result[1])
	_sync_timer -= delta
	if _sync_timer > 0.0:
		return
	_sync_timer = SYNC
	for id: int in fighters:
		var fighter: BrFighter = fighters[id]
		if not fighter.dirty:
			continue
		fighter.dirty = false
		_send_to(id, &"_rpc_own", [Rules.pack(fighter.slots), fighter.selected,
				fighter.reload_end - now if fighter.reload_end >= 0.0 else -1.0,
				fighter.use_end - now if fighter.use_end >= 0.0 else -1.0])
		var held := [Rules.KINDS.find(fighter.item().get("kind", "")), fighter.item().get("rarity", -1)]
		if _game.is_down(id):
			held = [-1, -1]
		if _held.get(id, [-1, -1]) != held:
			_held[id] = held
			_on_held(id, held[0], held[1])
			_broadcast(&"_rpc_held", [id, held[0], held[1]])
	if not _shots.is_empty():
		_on_shots(_shots)
		_broadcast(&"_rpc_shots", [_shots])
		_shots = []
	for id: int in _hits:
		_send_to(id, &"_rpc_hit", [_hits[id]])
	_hits = {}


func _broadcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)


## An genau einen Spieler (im Host-Modus direkt).
func _send_to(id: int, method: StringName, args: Array) -> void:
	if id == _game.local_id() and not NetworkManager.is_dedicated_server():
		callv(method, args)
	elif NetworkManager.is_peer_connected(id):
		callv("rpc_id", [id, method] + args)


func summary() -> String:
	return "%s, %d Schaden, %d aufgehoben, %d Kisten" % [stats["uses"], stats["damage"], stats["taken"], _loot.opened]


## Der Server nimmt beim Heilen nur langsames Laufen an.
func max_run(id: int, normal: float) -> float:
	return Rules.USE_MAX_RUN if fighters.has(id) and fighters[id].is_using() else normal


# --- Ereignisse ------------------------------------------------------------------------------

## Eigener Stand: Inventar, gewählter Platz, Restzeit von Nachladen und Benutzen (-1 = nein).
@rpc("authority", "call_remote", "reliable")
func _rpc_own(packed: PackedInt32Array, selected: int, reload_left: float, use_left: float) -> void:
	var before := own_slots
	own_slots = Rules.unpack(packed)
	own_selected = selected
	if reload_left >= 0.0 and _own_reload < 0.0:
		Sfx.play("repetieren", -14.0)
	_own_reload = reload_left
	_own_use = use_left
	for i in own_slots.size():
		if not own_slots[i].is_empty() and (i >= before.size() or before[i].get("kind") != own_slots[i]["kind"]):
			Sfx.play("item", -14.0)
			break


@rpc("authority", "call_remote", "reliable")
func _rpc_held(id: int, kind: int, rarity: int) -> void:
	_on_held(id, kind, rarity)


func _on_held(id: int, kind: int, rarity: int) -> void:
	var holder: Node3D = _holders.get(id)
	var hand: Node3D = _knife_holders.get(id)
	var avatar := _avatars.get_avatar(id)
	if holder == null or hand == null or avatar == null:
		return
	for child in holder.get_children() + hand.get_children():
		child.queue_free()
	_shown[id] = [kind, rarity]
	var knife := kind >= 0 and Rules.KINDS[kind] == "knife"
	avatar.character.holds_item = kind >= 0 and not knife # das Messer trägt die rechte Hand allein
	if knife:
		hand.add_child(Models.make_item("knife", rarity))
	elif kind >= 0:
		holder.add_child(Models.make_item(Rules.KINDS[kind], rarity))
		holder.set_meta(&"weapon", Rules.WEAPONS.has(Rules.KINDS[kind]))


## Siegerpose: Beide Arme gehen hoch, also kommt die Waffe von der Brust in die rechte Faust und zeigt zum Himmel.
func raise_weapon(id: int) -> void:
	var holder: Node3D = _holders.get(id)
	var avatar := _avatars.get_avatar(id)
	if holder == null or avatar == null:
		return
	holder.reparent(avatar.character.get_node("Model/ArmR"), false)
	# Waffen am Griff gepackt, Gehäuse und Kolben hinter dem Arm; anderes liegt obenauf
	holder.position = Vector3(0, -0.6, -0.17) if holder.get_meta(&"weapon", false) else Vector3(0, -0.68, 0)
	holder.rotation = Vector3(deg_to_rad(-80.0), 0, 0)


## Unzuverlässig, denn nur Optik: Schüsse der letzten 50 ms.
@rpc("authority", "call_remote", "unreliable")
func _rpc_shots(shots: Array) -> void:
	_on_shots(shots)


func _on_shots(shots: Array) -> void:
	if effects == null:
		return
	for shot: Array in shots:
		var id: int = shot[0]
		var ends := PackedVector3Array()
		for end: Vector3 in shot[2]:
			ends.append(_game.metro().to_world(end))
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		if Rules.KINDS[shot[1]] == "knife":
			if id != _game.local_id(): # den eigenen Schlag zeigt der Klick schon
				_swing(avatar)
			if not ends.is_empty():
				Sfx.play_at("tung_schlag", ends[0], -4.0, 14.0, 0.1, 1.7)
			continue
		var from := _muzzle_view(id)
		if id != _game.local_id(): # den eigenen Schuss hört man schon beim Klick
			_shot_sound(Rules.KINDS[shot[1]], from)
		var kind := Rules.KINDS[shot[1]]
		if ends.is_empty(): # Rakete: nur das Feuer am Rohr
			effects.add_shot(from, from - avatar.character.global_basis.z * 0.4, kind)
		for i in ends.size():
			effects.add_shot(from, ends[i], kind, i == 0, _impact_at(id, from, ends[i], kind))


## Was der Schuss dort getroffen hat, nach dem, was dieser Rechner sieht (nur für den Funken).
func _impact_at(shooter: int, from: Vector3, to: Vector3, kind: String) -> BrEffects.Impact:
	for id: int in _game.targets():
		var avatar := _avatars.get_avatar(id)
		if id != shooter and avatar and absf(to.x - avatar.global_position.x) < 0.75 and absf(to.z - avatar.global_position.z) < 0.75 \
				and to.y > avatar.global_position.y - 0.1 and to.y < avatar.global_position.y + 2.1:
			return BrEffects.Impact.SHIELD if _game.shield_of(id) > 0.0 else BrEffects.Impact.PLAYER
	return BrEffects.Impact.NONE if from.distance_to(to) > float(Rules.WEAPONS[kind]["range"]) - 3.0 else BrEffects.Impact.GROUND


func _muzzle_view(id: int) -> Vector3:
	if id == _game.local_id() and _camera and (_scope.visible or _game.first_person()):
		return _camera.camera.global_transform * Vector3(0.2, -0.2, -0.8)
	var holder: Node3D = _holders.get(id)
	return holder.global_transform * Vector3(0, 0.02, -0.7) if is_instance_valid(holder) else _avatars.get_avatar(id).global_position


## Messerschwung: Armbewegung, Zischen und ein kurzer Bogen aus Licht vor der Figur, der nach
## dem Ausholen von rechts oben nach links unten durchzieht, so wie der Arm.
func _swing(avatar: PlayerAvatar) -> void:
	avatar.character.strike()
	Sfx.play_at("tung_wurf", avatar.global_position + Vector3.UP * 1.3, -6.0, 15.0, 0.1, 1.6)
	var mat := _arc_material()
	mat.albedo_color.a = 0.0
	var arc := Models.make_mesh_node(_arc_mesh(), mat)
	avatar.add_child(arc)
	arc.global_transform = Transform3D(avatar.character.get_node("Model").global_basis,
			avatar.global_position + Vector3.UP * 1.2)
	arc.rotate_object_local(Vector3.FORWARD, deg_to_rad(-35.0))
	arc.rotate_object_local(Vector3.UP, deg_to_rad(-70.0))
	var start := arc.transform
	var swing := create_tween()
	swing.tween_interval(Character.STRIKE_TIME * 0.28)
	swing.tween_method(func(f: float) -> void:
		if is_instance_valid(arc):
			arc.transform = start * Transform3D(Basis(Vector3.UP, deg_to_rad(125.0) * f), Vector3.ZERO)
			mat.albedo_color.a = 0.8 * (1.0 - f * f), 0.0, 1.0, 0.16)
	swing.tween_callback(arc.queue_free)


static var _arc: ArrayMesh


## Sichel aus Dreiecken (beidseitig), flach in der Ebene x/z, Mitte nach -Z.
static func _arc_mesh() -> ArrayMesh:
	if _arc == null:
		var points := PackedVector3Array()
		var steps := 10
		for i in steps:
			var corners: Array[Vector3] = []
			for j in [i, i + 1]:
				var angle := deg_to_rad(-50.0 + 100.0 * j / steps)
				var thick := sin(PI * j / steps) # in der Mitte breit, an den Enden spitz
				var dir := Vector3(sin(angle), 0, -cos(angle))
				corners.append(dir * (1.5 - 0.5 * thick))
				corners.append(dir * 1.55)
			for tri: Array in [[0, 1, 3], [0, 3, 2], [0, 3, 1], [0, 2, 3]]:
				for k: int in tri:
					points.append(corners[k])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		_arc = ArrayMesh.new()
		_arc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _arc


## Eigene Instanz je Bogen (er blendet aus); dieselben Merkmale wie die Lichtsäulen, also keine
## neue Shader-Variante.
static func _arc_material() -> StandardMaterial3D:
	return Models.glow_material(Color(0.85, 0.9, 1.0), 0.75).duplicate()


func _shot_sound(kind: String, pos: Vector3) -> void:
	var s: Array = SOUNDS[kind]
	Sfx.play_at(s[0], pos, s[1], s[3], 0.05, s[2])


@rpc("authority", "call_remote", "unreliable")
func _rpc_hit(amount: float) -> void:
	if _hud:
		_hud.show_hit(amount)
		Sfx.play("druck", -12.0)


## Überall: Figur ist raus.
func on_out(id: int) -> void:
	if _hitboxes.has(id) and is_instance_valid(_hitboxes[id]):
		(_hitboxes[id] as StaticBody3D).collision_layer = 0
	_on_held(id, -1, -1)
	_held.erase(id)


## Überall: Figur liegt am Boden. Das Inventar behält sie, die Waffe ist nicht mehr zu sehen.
func on_down(id: int) -> void:
	_on_held(id, -1, -1)
	_held.erase(id)
	if _hud and id == _game.local_id():
		_hud.health = 0.0
		_hud.shield = 0.0


## Überall: Figur steht wieder. Der Server meldet gleich, was sie in der Hand hat.
func on_up(id: int) -> void:
	if fighters.has(id):
		fighters[id].dirty = true


func get_hud() -> BrHud:
	return _hud


func inventory_open() -> bool:
	return _inventory != null and _inventory.is_open()


func on_left(id: int) -> void:
	_hitboxes.erase(id)
	_holders.erase(id)
	_knife_holders.erase(id)
	_shown.erase(id)
	fighters.erase(id)
	_held.erase(id)


# --- Lokal: Eingabe, Kamera, Anzeige --------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _hud == null or not _hud.active or _game.is_helping_now():
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event.is_action("primary") and not event.is_echo():
		_trigger = event.is_pressed() and captured
		_clicked = _clicked or _trigger
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed and captured:
			_select(posmod(own_selected + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), Rules.SLOTS))
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		# Tasten 1 bis 5: die Beuteplätze (Platz 0 ist das Messer, es hat seine Taste „melee“)
		if key >= KEY_1 and key < KEY_1 + Rules.SLOTS - 1:
			var over := _inventory.hovered()
			if over >= 0 and not own_slots[over].is_empty():
				_swap(over, key - KEY_1 + 1)
			else:
				_select(key - KEY_1 + 1)
	if event.is_action_pressed("melee") and not event.is_echo():
		_select(Rules.KNIFE_SLOT)
	if event.is_action_pressed("reload"):
		_request(&"_rpc_reload", [])
	if event.is_action_pressed("drop"):
		_request(&"_rpc_drop", [])
	if event.is_action_pressed("interact"):
		# Aufhelfen geht vor (br_revive.gd fragt die Taste selbst ab)
		if not _game.can_help_now():
			_interact()


## Client -> Server; im Host-Modus direkt.
func _request(method: StringName, args: Array) -> void:
	if _game.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


func _select(slot: int) -> void:
	if slot != own_selected:
		own_selected = slot
		_own_reload = -1.0
		_own_use = -1.0
		_request(&"_rpc_select", [slot])


## Plätze tauschen; die Anzeige wartet nicht auf den Server.
func _swap(from: int, to: int) -> void:
	if from == to or own_slots[from].is_empty() or Rules.KNIFE_SLOT in [from, to]:
		return
	own_selected = BrFighter.selected_after_swap(own_slots, own_selected, from, to)
	var item: Dictionary = own_slots[from]
	own_slots[from] = own_slots[to]
	own_slots[to] = item
	_request(&"_rpc_swap", [from, to])


## Einen beliebigen Platz ablegen: erst in die Hand, dann wie mit der Taste.
func _drop_slot(slot: int) -> void:
	_select(slot)
	_request(&"_rpc_drop", [])


func _interact() -> void:
	if not _target.is_empty():
		_request(&"_rpc_interact", [_target["chest"], _target["id"]])


func _own_item() -> Dictionary:
	return own_slots[own_selected] if own_selected < own_slots.size() else {}


## Läuft jedes Bild auf jedem Client. active: eigene Figur steht am Boden und das Spiel läuft.
func local_tick(delta: float, active: bool) -> void:
	_fire_wait = maxf(0.0, _fire_wait - delta)
	_face_time = maxf(0.0, _face_time - delta)
	if _own_reload >= 0.0:
		_own_reload = maxf(0.0, _own_reload - delta)
	if _own_use >= 0.0:
		_own_use = maxf(0.0, _own_use - delta)
	_loot.update_visuals(delta, _camera.camera.global_position)
	var own := _avatars.local_avatar
	var item := _own_item()
	var weapon := Rules.is_weapon(item)
	_hud.active = active
	_scope.visible = false
	_preview.visible = false
	_inventory.can_open = own != null and active and not own.bot and not _game.is_helping_now()
	if pad_play:
		pad_play.window_open = _inventory.is_open()
	if _inventory.is_open(): # ein noch gedrückter Abzug zählt nach dem Schließen nicht weiter
		_trigger = false
		_clicked = false
		_pad_held = _pad_step() # im Fenster gehalten: wechselt danach nicht gleich den Platz
	if own == null or not active:
		_aiming = false
		_trigger = false
		_clicked = false
		_throwing = false
		_show_first_person(delta, {})
		camera_distance = 5.0
		_camera.arm_offset = Vector3.ZERO
		_camera._base_fov = FOV_NORMAL
		_camera.mouse_sensitivity = 0.003
		if own:
			own.hide_model = false
			own.face_camera = false
			own.speed_factor = Rules.RUN_SPEED
		return
	var free: bool = not GameManager.local_menu_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and not _game.is_helping_now()
	_aiming = weapon and _own_use < 0.0 and ((free and Input.is_action_pressed("aim")) or (own.bot and _face_time > 0.0))
	var scoped: bool = _aiming and item["kind"] == "sniper" and not own.bot and _own_reload < 0.0
	if scoped and camera_distance > 0.0:
		Sfx.play("zoom", -12.0)
	_scope.visible = scoped
	camera_distance = 0.0 if scoped else (3.2 if _aiming else 5.0)
	_camera.arm_offset = Vector3.ZERO if scoped else _shoulder(own)
	_camera._base_fov = lerpf(_camera._base_fov, FOV_SCOPE if scoped else (FOV_AIM if _aiming else FOV_NORMAL), 1.0 - exp(-16.0 * delta))
	_camera.mouse_sensitivity = 0.003 * _camera._base_fov / FOV_NORMAL
	own.hide_model = scoped
	var grenade: bool = item.get("kind") == "grenade" and free and not own.bot
	if grenade:
		_update_throw(own)
	else:
		_throwing = false
	own.face_camera = _aiming or _face_time > 0.0 or _preview.visible
	own.speed_factor = Rules.RUN_SPEED * (Rules.USE_SPEED if _own_use >= 0.0 else (Rules.AIM_SPEED if _aiming else 1.0))
	_show_first_person(delta, {} if scoped else {
		"kind": item.get("kind", ""), "rarity": item.get("rarity", -1), "aiming": _aiming, "wait": _fire_wait, "throwing": _throwing,
		"reload": 1.0 - _own_reload / Rules.WEAPONS[item["kind"]]["reload"] if weapon and _own_reload >= 0.0 else -1.0,
		"use": 1.0 - _own_use / maxf(0.1, Rules.ITEMS[item["kind"]]["use"]) if _own_use >= 0.0 and not weapon and Rules.ITEMS.has(item.get("kind", "")) else -1.0,
	})
	_target = _loot.nearest(own.global_position)
	var holds: bool = Rules.is_knife(item) or (weapon and Rules.WEAPONS[item["kind"]]["auto"]) # gedrückt halten geht
	if free and not own.bot and not grenade and (_clicked or (_trigger and holds)):
		if primary(_aim_point()):
			_clicked = false
	if not _trigger:
		_clicked = false
	if free and not own.bot:
		_pad_slots()
	_update_hud(item, weapon, scoped)


## Ich-Sicht (U-Bahn): Die gezeigte Figur ist ausgeblendet, also hängen ihre Arme mit dem, was sie in der Hand hat, vor der
## Kamera. state kommt von der eigenen Figur; leer (am Boden, Zielfernrohr) oder beim Zuschauen zählt, was alle sehen.
func _show_first_person(delta: float, state: Dictionary) -> void:
	var avatar: PlayerAvatar = _game.first_person_avatar()
	if _first_person == null:
		if avatar == null:
			return
		_first_person = BrFirstPerson.new()
		_camera.camera.add_child(_first_person)
	if avatar == null or _scope.visible or _camera._arm.spring_length > 0.8: # die Kamera ist noch nicht im Kopf
		_first_person.show_state(delta, null, {})
		return
	if state.is_empty():
		var seen: Array = _shown.get(avatar.player_id, [-1, -1])
		state = { "kind": Rules.KINDS[seen[0]] if seen[0] >= 0 else "", "rarity": seen[1], "aiming": avatar.character.anim == "aim", "down": _game.is_down(avatar.player_id) }
	elif _game.is_helping_now():
		state["helping"] = true
	_first_person.show_state(delta, avatar, state)


## Granate in der Hand: Gedrückt halten (oder zielen) zeigt die Flugbahn, Loslassen wirft; ein kurzer Druck wirft also gleich.
## Platzwechsel, Inventar und Menü brechen ab, ohne zu werfen.
func _update_throw(own: PlayerAvatar) -> void:
	_throwing = _throwing and own_selected == _throw_slot
	if _fire_wait > 0.0:
		return
	if _clicked:
		_clicked = false
		_throwing = true
		_throw_slot = own_selected
	if _throwing and not _trigger:
		_throwing = false
		primary(_aim_point())
	elif _throwing or Input.is_action_pressed("aim"):
		var origin := own.global_position + Vector3.UP * (MUZZLE_CROUCH if _is_crouching(own.player_id) else MUZZLE)
		_preview.show_path(throw_path(origin, _aim_point()), _camera.camera.global_position)


func _pad_step() -> int:
	var pad := MenuPad.pad()
	return int(MenuPad.is_down(pad, JOY_BUTTON_RIGHT_SHOULDER)) - int(MenuPad.is_down(pad, JOY_BUTTON_LEFT_SHOULDER))


## Controller: LB und RB wechseln den Platz wie das Mausrad.
func _pad_slots() -> void:
	var step := _pad_step()
	if step != 0 and step != _pad_held:
		_select(posmod(own_selected + step, Rules.SLOTS))
	_pad_held = step


## Was man in der Hand hat, abfeuern, werfen oder benutzen (Linksklick, bei der Granate das Loslassen).
func primary(point: Vector3) -> bool:
	var item := _own_item()
	if item.is_empty() or _fire_wait > 0.0 or _own_use >= 0.0:
		return false
	var own := _avatars.local_avatar
	_fire_wait = 0.4
	if Rules.is_knife(item):
		_fire_wait = Rules.KNIFE["cooldown"]
		_face_time = 0.5
		_swing(own)
	elif Rules.is_weapon(item):
		if _own_reload >= 0.0:
			return false
		if item["ammo"] <= 0:
			_request(&"_rpc_reload", [])
			return false
		_fire_wait = Rules.WEAPONS[item["kind"]]["cooldown"]
		own_shots += 1
		item["ammo"] -= 1 # der Server berichtigt es
		_face_time = 0.7
		_shot_sound(item["kind"], own.global_position + Vector3.UP * 1.4)
		_camera.kick(0.06 if Rules.WEAPONS[item["kind"]]["auto"] else 0.25)
		_camera.pitch = minf(_camera.pitch + (0.004 if Rules.WEAPONS[item["kind"]]["auto"] else 0.02), _camera.pitch_max)
	elif item["kind"] == "grenade":
		_fire_wait = Rules.GRENADE_COOLDOWN
		_face_time = 0.7
	var eye := own.global_position + Vector3.UP * MUZZLE
	_request(&"_rpc_primary", [_game.metro().to_net(point, _game.ride_of(own.player_id)), _aiming, _avatars.view_claims(eye, (point - eye).normalized())])
	return true


## Blick über die rechte Schulter; an einer Wand rückt er heran, sonst sähe man hindurch.
func _shoulder(own: PlayerAvatar) -> Vector3:
	var head := own.global_position + Vector3.UP * _camera.height
	var side := Basis(Vector3.UP, _camera.yaw) * Vector3.RIGHT
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + side * 1.0, 1))
	var room := 0.75 if hit.is_empty() else maxf(0.0, head.distance_to(hit["position"]) - 0.25)
	return Vector3(room, 0.35, 0)


## Punkt unter dem Fadenkreuz: Strahl ab der Figur, nicht schon ab der Kamera dahinter.
func _aim_point() -> Vector3:
	var view := _camera.camera.global_transform
	var dir := -view.basis.z
	var from := view.origin + dir * _camera._arm.get_hit_length()
	var hit := _ray(from, from + dir * 300.0, _game.local_id())
	return hit["position"] if not hit.is_empty() else from + dir * 300.0


func _update_hud(item: Dictionary, weapon: bool, scoped: bool) -> void:
	_hud.slots = own_slots
	_hud.selected = own_selected
	_inventory.slots = own_slots
	_inventory.selected = own_selected
	_hud.lift = 80.0 if _inventory.is_open() else 0.0
	var own := _avatars.local_avatar
	var health: float = _game.health_of(own.player_id)
	var shield: float = _game.shield_of(own.player_id)
	if health + shield < _hud.health + _hud.shield - 0.01:
		_hud.show_hurt()
	_hud.health = health
	_hud.shield = shield
	_hud.kills = _game.kills_of(own.player_id)
	_hud.crosshair = not item.is_empty() and not scoped
	var spread: float = Rules.WEAPONS[item["kind"]]["spread_aim" if _aiming else "spread"] if weapon else 1.0
	_hud.crosshair_gap = 4.0 + spread * (4.6 if _aiming else 3.2)
	_hud.progress = -1.0
	if _own_use >= 0.0 and not item.is_empty() and not weapon:
		_hud.progress = 1.0 - _own_use / maxf(0.1, Rules.ITEMS[item["kind"]]["use"])
		_hud.progress_text = Rules.title(item["kind"])
	elif _own_reload >= 0.0 and weapon:
		_hud.progress = 1.0 - _own_reload / Rules.WEAPONS[item["kind"]]["reload"]
		_hud.progress_text = tr("Nachladen")
	_hud.hint = Keybinds.fill(Loc.t("{primary.1} halten: Flugbahn · loslassen: werfen")) if item.get("kind") == "grenade" else ""
	_hud.prompt = ""
	if not _target.is_empty():
		_hud.prompt = Keybinds.first_label(&"interact") + ": " + _target["text"]
		_hud.prompt_color = (_target["color"] as Color).lightened(0.15)


# --- Nur Testbots (--bot) --------------------------------------------------------------------------

var _bot_enemy := 0
var _bot_look := 0.0
var _bot_swap := 0.0
var _bot_grab := 0.0
var _bot_loot := {}
var _bot_loot_time := 0.0
var _bot_avoid: Dictionary = {}


## Kämpfen, plündern, heilen. Liefert, wohin der Bot laufen soll (Weltrichtung x/z), oder Vector2.INF.
func bot_think(delta: float, pos: Vector3, zone: Array) -> Vector2:
	_bot_look -= delta
	_bot_swap -= delta
	_bot_grab -= delta
	_bot_loot_time -= delta
	if _hud == null or not _hud.active or _own_use >= 0.0:
		return Vector2.INF
	if _bot_look <= 0.0:
		_bot_look = 0.4
		_bot_enemy = _bot_find_enemy(pos)
	if _bot_grab <= 0.0 and not _target.is_empty() and _bot_wants(_target):
		_bot_grab = 0.6
		_interact()
	var own := _avatars.local_avatar
	var armed: Array = range(own_slots.size()).filter(func(i: int) -> bool:
		return Rules.is_weapon(own_slots[i]) or own_slots[i].get("kind") == "grenade")
	var foe := _avatars.get_avatar(_bot_enemy) if _bot_enemy != 0 else null
	var close := pos.distance_to(foe.global_position) if foe else INF
	# Messer: ohne Schusswaffe gegen Nahe, mit Waffe nur, wenn der Gegner direkt davor steht
	if foe and ((armed.is_empty() and close < 12.0) or close < 2.2):
		_select(Rules.KNIFE_SLOT)
		var to_foe := foe.global_position - pos
		_camera.yaw = atan2(-to_foe.x, -to_foe.z)
		_face_time = 0.7
		if close < 2.0:
			primary(foe.global_position + Vector3.UP * 1.0)
		return Vector2(to_foe.x, to_foe.z).normalized() if close > 1.2 else Vector2.ZERO
	if _bot_enemy == 0:
		for i in own_slots.size(): # in Ruhe heilen
			var kind: String = own_slots[i].get("kind", "")
			var hurt: bool = _game.health_of(own.player_id) < 70.0
			if (kind in ["bandage", "medkit"] and hurt) or (kind == "shield" and _game.shield_of(own.player_id) < 50.0):
				_select(i)
				primary(pos + Vector3.FORWARD)
				return Vector2.ZERO
	elif not armed.is_empty():
		if _bot_swap <= 0.0 or own_selected == Rules.KNIFE_SLOT: # alle Waffen einmal benutzen
			_bot_swap = randf_range(2.0, 4.0)
			_select(armed.pick_random())
		var enemy := _avatars.get_avatar(_bot_enemy)
		if enemy == null:
			return Vector2.INF
		var to := enemy.global_position - pos
		_camera.yaw = atan2(-to.x, -to.z)
		_face_time = 0.7
		var miss := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.3 + to.length() * 0.02)
		primary(enemy.global_position + Vector3.UP * 1.0 + miss)
		var ahead := Vector2(to.x, to.z).normalized()
		return ahead if to.length() > 18.0 else ahead.orthogonal() * (1.0 if Time.get_ticks_msec() / 1500 % 2 == 0 else -1.0)
	return _bot_walk_to_loot(pos, zone)


func _bot_find_enemy(pos: Vector3) -> int:
	var best := 0
	var best_distance := 70.0
	for id: int in _game.targets():
		var avatar := _avatars.get_avatar(id)
		if avatar == null or id == _game.local_id() or _game.same_unit(id, _game.local_id()):
			continue
		var distance := pos.distance_to(avatar.global_position)
		if _game.is_down(id): # erst die, die noch stehen
			distance += 40.0
		if distance < best_distance and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				pos + Vector3.UP * 1.4, avatar.global_position + Vector3.UP * 1.2, 1)).is_empty():
			best = id
			best_distance = distance
	return best


func _bot_wants(target: Dictionary) -> bool:
	if target["chest"]:
		return true
	return _loot.items.has(target["id"]) and own_slots.has({})


func _bot_walk_to_loot(pos: Vector3, zone: Array) -> Vector2:
	if not own_slots.has({}):
		return Vector2.INF
	var gone: bool = not _bot_loot.is_empty() and (_loot.chests[_bot_loot["id"]]["open"] if _bot_loot["chest"] else not _loot.items.has(_bot_loot["id"]))
	if _bot_loot.is_empty() or gone or _bot_loot_time <= 0.0:
		if not _bot_loot.is_empty() and not gone:
			_bot_avoid[[_bot_loot["chest"], _bot_loot["id"]]] = true # kam nicht hin
		_bot_loot = _bot_pick_loot(pos, zone)
		_bot_loot_time = 12.0
	if _bot_loot.is_empty():
		return Vector2.INF
	var to: Vector3 = _bot_loot["pos"] - pos
	return Vector2(to.x, to.z).normalized()


func _bot_pick_loot(pos: Vector3, zone: Array) -> Dictionary:
	var best := {}
	var best_distance := 60.0
	for is_chest: bool in [true, false]:
		var list := _loot.chests if is_chest else _loot.items
		for id: int in list:
			var at: Vector3 = list[id]["pos"]
			if at.y < -3.0: # in der U-Bahn: Bots bleiben oben
				continue
			if _bot_avoid.has([is_chest, id]) or (is_chest and not _loot.is_ready(id)) \
					or Vector2(at.x, at.z).distance_to(zone[0]) > zone[1]:
				continue
			if pos.distance_to(at) < best_distance:
				best_distance = pos.distance_to(at)
				best = { "chest": is_chest, "id": id, "pos": at }
	return best
