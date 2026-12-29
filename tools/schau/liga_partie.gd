extends Node
## Eine Partie Liga der Mongos mit lauter Bots in einem einzigen Prozess, ohne Netz: Jede Figur bekommt die Bot-Logik des
## Spiels (moba_bot.gd) und läuft in festen Zeitschritten. Damit lassen sich Filme Bild für Bild aufnehmen (tools/liga_film.gd)
## und beliebige Spielzeiten vorspulen, auch auf langsamen Rechnern.
##
##   var partie := Partie.new(); game.add_child(partie); partie.setup(game)
##   partie.skip(40.0)     # 40 Sekunden vorspulen
##   # danach läuft sie im Takt der Physik weiter

const MobaBot := preload("res://minigames/liga_der_mongos/moba/moba_bot.gd")
const MobaMover := preload("res://minigames/liga_der_mongos/moba/moba_mover.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")
const STEP := 1.0 / 30.0

var game: Minigame
var _bodies: Array[Body] = []


func setup(p_game: Minigame) -> void:
	game = p_game
	process_priority = 200 # nach der Anzeige der Vasallen
	game._arena._bot = null
	for unit: MobaUnit in game._arena.champions():
		var body := Body.new()
		body.setup(game._arena, unit.id)
		add_child(body)
		_bodies.append(body)


## Spult seconds Sekunden vor, ohne zu zeichnen. Hört auf, wenn die Runde vorher entschieden ist.
func skip(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		if not game._playing:
			return
		game._time_left -= STEP
		game._arena._server_tick(STEP)
		game._arena._process(STEP)
		game._arena.fx._process(STEP)
		_step(STEP)


## Spult vor, bis done() wahr ist, höchstens limit Sekunden. Gibt zurück, ob es so weit kam.
func skip_until(done: Callable, limit := 170.0) -> bool:
	for i in roundi(limit / 0.5):
		if done.call():
			return true
		skip(0.5)
	return false


func _physics_process(delta: float) -> void:
	if game and game._arena.running:
		_step(delta)
	elif game and game._over_left > 0.0: # wie im Spiel: alle drehen sich fürs Schlussbild zur Kamera
		for body in _bodies:
			body.local_avatar.facing = lerp_angle(body.local_avatar.facing, PI, 1.0 - exp(-5.0 * delta))
			body.local_avatar.character.rotation.y = body.local_avatar.facing
			body.local_avatar.character.anim = "idle"
			body.local_avatar.character.visible = not body.local_avatar.hide_model


func _step(delta: float) -> void:
	for body in _bodies:
		body.step(delta)


## Die Vasallen laufen sonst nach der Uhr des Netzes, hier nach der Spielzeit.
func _process(_delta: float) -> void:
	for unit: MobaUnit in game._arena.units.values():
		if unit.kind == MobaUnit.Kind.MINION and unit.node:
			unit.node.position = unit.pos
			unit.node.rotation.y = unit.yaw


## Eine Figur mit ihrem Bot. Für die Bot-Logik sieht sie aus wie die Arena auf dem Rechner dieses Spielers.
class Body extends Node3D:
	var arena: Node3D
	var id := 0
	var mover: MobaMover
	var local_avatar: PlayerAvatar
	var _bot: MobaBot
	var _target := 0
	var _chase := 0.0

	var units: Dictionary:
		get: return arena.units
	var towers: Dictionary:
		get: return arena.towers
	var cores: Dictionary:
		get: return arena.cores
	var spawns: Dictionary:
		get: return arena.spawns
	var lane:
		get: return arena.lane
	var avatars:
		get: return self

	func setup(p_arena: Node3D, p_id: int) -> void:
		arena = p_arena
		id = p_id
		mover = MobaMover.new(arena.pathing)
		local_avatar = arena.avatars.get_avatar(id)
		local_avatar.set_physics_process(false)
		_bot = MobaBot.new(self, id)

	func pos_of(unit_id: int) -> Vector3:
		return arena.pos_of(unit_id)

	func is_targetable(unit: MobaUnit) -> bool:
		return arena.is_targetable(unit)

	func champions() -> Array:
		return arena.champions()

	func local_move_to(to: Vector3) -> void:
		_target = 0
		mover.move_to(local_avatar.global_position, to)

	func local_attack_unit(unit_id: int) -> void:
		_target = unit_id

	func local_cast(slot: int, at: Vector3) -> void:
		var me: MobaUnit = arena.units[id]
		if me.cd_left[slot] <= 0.05 and not me.is_stunned():
			_face(at)
			arena._server_cast(id, slot, at)

	func _face(at: Vector3) -> void:
		var way := at - local_avatar.global_position
		if Vector2(way.x, way.z).length() > 0.1:
			local_avatar.facing = atan2(-way.x, -way.z)

	func step(delta: float) -> void:
		var me: MobaUnit = arena.units.get(id)
		if me == null or me.def == null:
			return
		var figure := local_avatar.character
		figure.visible = not local_avatar.hide_model
		var jump: Dictionary = arena.avatars._jumps.get(id, {}) # Sprung, Rückstoß, Wiederbelebung
		if not jump.is_empty():
			local_avatar.global_position = jump["to"]
			arena.avatars._jumps.erase(id)
			mover.stop()
		var way := Vector2.ZERO
		if me.alive:
			_bot.think(delta)
			_fight(me, delta)
			if not me.is_rooted():
				way = mover.direction(local_avatar.global_position)
		if way != Vector2.ZERO:
			local_avatar.global_position += Vector3(way.x, 0, way.y) * PlayerAvatar.SPEED * me.speed_factor() * delta
			local_avatar.facing = lerp_angle(local_avatar.facing, atan2(-way.x, -way.y), 1.0 - exp(-12.0 * delta))
		_make_room(delta)
		figure.rotation.y = lerp_angle(figure.rotation.y, local_avatar.facing, 1.0 - exp(-16.0 * delta))
		figure.anim = "run" if way.length() > 0.1 else "idle"
		figure.move_speed = me.speed_factor()
		arena.avatars._latest[id] = [local_avatar.global_position, local_avatar.facing, figure.anim, 0.0]

	func _fight(me: MobaUnit, delta: float) -> void:
		var target: MobaUnit = arena.units.get(_target)
		if target == null or not arena.is_targetable(target):
			_target = 0
			return
		var at := pos_of(_target)
		var gap: float = Vector2(at.x - local_avatar.global_position.x, at.z - local_avatar.global_position.z).length() - target.radius
		if gap > me.def.attack_range - 0.4:
			_chase -= delta
			if _chase <= 0.0:
				_chase = 0.3
				mover.move_to(local_avatar.global_position, at)
			return
		mover.stop()
		_face(at)
		arena._server_attack(id, _target)

	## Figuren stoßen im Spiel aneinander; hier schieben sie sich sanft auseinander.
	func _make_room(delta: float) -> void:
		for other: MobaUnit in arena.champions():
			if other.id == id or not other.alive:
				continue
			var way := local_avatar.global_position - pos_of(other.id)
			way.y = 0.0
			if way.length() < 1.0:
				var next := local_avatar.global_position + (way.normalized() if way.length() > 0.01 else Vector3(0.7, 0, 0.7)) * delta * 2.5
				if not arena.pathing.is_solid_at(next):
					local_avatar.global_position = next
