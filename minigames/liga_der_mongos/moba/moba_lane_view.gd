extends Node3D
## Anzeige der Bahn auf Clients (und im Host-Modus): Vasallen als kleine Krieger ihrer Seite (Sonne: Strahlenhelm und
## Speer, Mond: Sichelhelm und Hellebarde), deren Weg aus den Server-Paketen mit StateBuffer geglättet wird, und die
## Heilpakete. Alle Netze entstehen in setup() und werden geteilt; ein Vasall sind drei Knoten (Körper, Waffe, Ring).

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const MobaFx := preload("res://minigames/liga_der_mongos/moba/moba_fx.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")
const StateBuffer := preload("res://core/state_buffer.gd")

const HEAL := Color(0.35, 1.0, 0.5)
## So lange dauert ein Stoß mit der Waffe.
const LUNGE_TIME := 0.18
const FALL_TIME := 0.35

var team_colors: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
var arena: Node3D

var _bodies: Array[Mesh] = []
var _weapons: Array[Mesh] = []
var _rings: Array[Material] = []
var _pack_nodes: Array[Node3D] = []
var _pack_glow: Array[MeshInstance3D] = []
var _falling: Array = [] # [Knoten, Alter]
var _time := 0.0


func setup(p_arena: Node3D, colors: Array[Color], pack_points: Array[Vector3]) -> void:
	arena = p_arena
	team_colors = colors
	for team in 2:
		_bodies.append(_mesh(func(p: LowPoly) -> void: _body(p, team, colors[team])))
		_weapons.append(_mesh(func(p: LowPoly) -> void: _weapon(p, team)))
		if arena.fx:
			_rings.append(arena.fx.ground_material(MobaFx.Ground.TEAM, colors[team], 0.62))
	for point in pack_points:
		_pack_nodes.append(_make_pack(point))


## Packs ein- und ausblenden.
func set_pack(index: int, active: bool) -> void:
	if index >= 0 and index < _pack_nodes.size():
		_pack_nodes[index].visible = active


func add_minion(unit: MobaUnit) -> void:
	var node := Node3D.new()
	node.name = "Minion_%d" % -unit.id
	add_child(node)
	var body := MeshInstance3D.new()
	body.mesh = _bodies[unit.team]
	node.add_child(body)
	var weapon := MeshInstance3D.new()
	weapon.mesh = _weapons[unit.team]
	weapon.position = Vector3(0.42, 0.75, 0.1)
	weapon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(weapon)
	if arena.fx:
		var ring: MeshInstance3D = arena.fx.ground_quad(MobaFx.Ground.TEAM, team_colors[unit.team], 0.5, Color.WHITE, 0.07)
		ring.material_override = _rings[unit.team] # alle Vasallen einer Seite teilen sich eins
		ring.rotation.y = PI # ihre Vorderseite ist +z
		node.add_child(ring)
	node.position = unit.pos
	node.scale = Vector3.ONE * (0.95 + 0.25 * clampf((unit.max_hp - 170.0) / 170.0, 0.0, 1.0))
	unit.node = node
	unit.buffer.push(StateBuffer.clock(), unit.pos, unit.yaw)


## Fällt um und verschwindet; aus der Liste der Einheiten ist er da schon.
func remove_minion(unit: MobaUnit) -> void:
	if unit.node:
		if unit.node.get_child_count() > 2:
			unit.node.get_child(2).hide()
		_falling.append([unit.node, 0.0])
		unit.node = null


## Neue Zustände vom Server (Absenderuhr stamp).
func push_states(stamp: float, states: Dictionary) -> void:
	for id: int in states:
		var unit: MobaUnit = arena.units.get(id)
		if unit == null or unit.buffer == null:
			continue
		var s: Array = states[id]
		unit.pos = Vector3(s[0], 0.0, s[1])
		unit.yaw = s[2]
		unit.buffer.push(stamp, unit.pos, unit.yaw)


## Stoß beim Angriff.
func lunge(unit: MobaUnit) -> void:
	unit.hit_flash = LUNGE_TIME


func _process(delta: float) -> void:
	_time += delta
	for unit: MobaUnit in arena.units.values():
		if unit.kind != MobaUnit.Kind.MINION or unit.node == null:
			continue
		var shown := unit.buffer.sample()
		if shown.is_empty():
			continue
		var node := unit.node
		var moving: bool = node.position.distance_to(shown[0]) > 0.4 * delta
		node.position = shown[0]
		node.rotation.y = shown[1]
		var body: Node3D = node.get_child(0)
		var weapon: Node3D = node.get_child(1)
		# Watscheln beim Laufen, Stoß mit Körper und Waffe beim Angriff
		var beat := _time * 10.0 + unit.id
		var hit := sin(PI * clampf(unit.hit_flash / LUNGE_TIME, 0.0, 1.0))
		body.position.y = absf(sin(beat)) * (0.1 if moving else 0.02)
		body.rotation = Vector3(0.35 * hit, 0.0, sin(beat) * (0.12 if moving else 0.02))
		weapon.position = Vector3(0.42, 0.75 + body.position.y, 0.1 + 0.6 * hit)
		weapon.rotation.x = 0.12 * sin(beat) if moving else 0.0
	for i in range(_falling.size() - 1, -1, -1):
		var entry: Array = _falling[i]
		entry[1] += delta
		var t := clampf(entry[1] / FALL_TIME, 0.0, 1.0)
		var node: Node3D = entry[0]
		node.rotation.x = -PI * 0.5 * t * t
		node.scale = Vector3.ONE * maxf(0.01, 1.0 - pow(t, 4.0))
		if t >= 1.0:
			node.queue_free()
			_falling.remove_at(i)
	for i in _pack_nodes.size():
		_pack_glow[i].rotation.y += delta * 1.5
		_pack_glow[i].position.y = 0.95 + sin(_time * 3.0) * 0.12


# --- Formen ------------------------------------------------------------------------------------------------

func _mesh(build: Callable) -> Mesh:
	var poly := LowPoly.new(6)
	build.call(poly)
	var holder := Node3D.new() # nie im Baum: gebraucht wird nur das Netz
	var mesh := poly.commit(holder, false).mesh
	holder.free()
	return mesh


## Kleiner Krieger, Blick nach +z, gut 1,3 m hoch.
func _body(p: LowPoly, team: int, color: Color) -> void:
	var metal := Color(0.98, 0.76, 0.3) if team == 0 else Color(0.78, 0.88, 0.98)
	var cloth := color.darkened(0.12)
	for x: float in [-0.15, 0.15]: # Stiefel
		p.block(Vector3(0.2, 0.26, 0.3), Vector3(x, 0.13, 0.04), Color(0.26, 0.2, 0.2))
	p.cone(0.36, 0.26, 0.55, Vector3(0, 0.2, 0), cloth, 8)
	p.cone(0.38, 0.38, 0.09, Vector3(0, 0.3, 0), metal.darkened(0.1), 8)
	p.rock(Vector3(0.29, 0.27, 0.27), Vector3(0, 0.94, 0), Color(0.96, 0.82, 0.68) if team == 0 else Color(0.72, 0.8, 0.95), 0.0, 8)
	for x: float in [-0.1, 0.1]:
		p.block(Vector3(0.07, 0.1, 0.05), Vector3(x, 0.94, 0.25), Color(0.08, 0.06, 0.1))
	p.cone(0.33, 0.16, 0.24, Vector3(0, 1.02, 0), metal, 8) # Helm
	if team == 0: # Strahlen
		for i in 5:
			var a := PI * (i + 0.5) / 5.0
			p.cone(0.08, 0.0, 0.3, Vector3(cos(a) * 0.17, 1.14 + sin(a) * 0.1, 0), metal.lightened(0.15), 4, Vector3(0, 0, a - PI / 2.0))
	else: # Sichel
		for i in 7:
			var a := lerpf(-0.35, PI + 0.35, i / 6.0)
			p.block(Vector3(0.13, 0.09, 0.09), Vector3(cos(a) * 0.24, 1.46 - sin(a) * 0.22, 0), metal.lightened(0.15), Vector3(0, 0, -a + PI / 2.0))
	# Rundschild am linken Arm
	p.cone(0.27, 0.22, 0.09, Vector3(-0.38, 0.58, 0.16), color, 8, Vector3(PI / 2.0, 0, 0))
	p.cone(0.1, 0.05, 0.08, Vector3(-0.38, 0.58, 0.25), metal, 6, Vector3(PI / 2.0, 0, 0))


## Speer bzw. Hellebarde, zeigt nach +z.
func _weapon(p: LowPoly, team: int) -> void:
	var metal := Color(0.98, 0.8, 0.4) if team == 0 else Color(0.8, 0.9, 1.0)
	p.block(Vector3(0.07, 0.07, 1.25), Vector3(0, 0, 0.2), Color(0.42, 0.28, 0.2))
	p.cone(0.12, 0.0, 0.36, Vector3(0, 0, 0.8), metal, 4, Vector3(PI / 2.0, 0, 0))
	if team == 1:
		p.block(Vector3(0.05, 0.3, 0.2), Vector3(0, 0.14, 0.72), metal)


## Heilpaket: leuchtendes Kreuz über einem kleinen Steinbecken.
func _make_pack(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "Heilpaket"
	add_child(node)
	node.position = Vector3(at.x, 0.0, at.z)
	var cross := LowPoly.new(3)
	for size: Vector3 in [Vector3(0.95, 0.32, 0.3), Vector3(0.32, 0.95, 0.3)]:
		cross.block(size, Vector3.ZERO, HEAL)
	var glow := cross.commit(node, false, LowPoly.glow_material())
	_pack_glow.append(glow)
	if arena.fx:
		node.add_child(arena.fx.ground_quad(MobaFx.Ground.CHEVRONS, HEAL, 1.25, Color.WHITE, 0.07))
	return node
