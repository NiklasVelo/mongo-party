extends Node3D
## Kulisse von Rocket Mongos: eine Startrampe hoch über den Wolken. Deck, Energiewände mit Luftpolstern, Tore als
## Startschächte, dahinter je eine Rakete, die beim Tor abhebt, Tribünen, Versorgungstürme und Luftschiffe.
## Nur Optik, feste Saat; Maße und Kollision stehen in arena.gd.

const Arena := preload("res://minigames/rocket_mongos/arena.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const FloorShader := preload("res://minigames/rocket_mongos/rampe_boden.gdshader")
const ShieldShader := preload("res://minigames/rocket_mongos/rampe_schild.gdshader")
const CloudShader := preload("res://minigames/rocket_mongos/rampe_wolken.gdshader")
const STEEL := Color(0.36, 0.38, 0.46)
const DARK := Color(0.17, 0.18, 0.24)
const CREAM := Color(0.95, 0.92, 0.86)
const CLOUD_Y := -38.0
const ROCKET_TIME := 3.0

var _arena: RefCounted
var _colors: Array[Color] = []
var _shields: Array[ShaderMaterial] = []
var _crowd: Crowd
var _rockets: Dictionary = {} # Seite (+1 / -1) -> { "node", "flame", "smoke", "home" }
var _tweens: Dictionary = {}
var _ships: Array[Node3D] = []
var _time := 0.0


func build(arena: RefCounted, team_colors: Array[Color]) -> void:
	_arena = arena
	_colors = team_colors
	_build_deck()
	for side: int in [1, -1]:
		var color: Color = _colors[Arena.defender_of_side(side)]
		_build_walls(side, color)
		_build_goal(side, color)
		_build_rocket(side, color)
	_build_stands()
	_build_towers()
	_build_ships()


## Rakete hinter dem Tor auf dieser Seite hebt ab.
func launch(side: int) -> void:
	var rocket: Dictionary = _rockets[side]
	var node: Node3D = rocket["node"]
	(rocket["flame"] as Node3D).visible = true
	(rocket["smoke"] as CPUParticles3D).restart()
	_stop(side)
	var tween := create_tween()
	_tweens[side] = tween
	tween.tween_property(node, "position:y", rocket["home"] + 190.0, ROCKET_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.hide)


## Zum Anstoß stehen beide Raketen wieder da (neue fährt aus dem Schacht).
func reset_rockets() -> void:
	for side: int in _rockets:
		var rocket: Dictionary = _rockets[side]
		var node: Node3D = rocket["node"]
		if is_equal_approx(node.position.y, rocket["home"]):
			continue
		_stop(side)
		(rocket["flame"] as Node3D).visible = false
		node.position.y = rocket["home"] - 34.0
		node.show()
		var tween := create_tween()
		_tweens[side] = tween
		tween.tween_property(node, "position:y", rocket["home"], 2.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Jubel im Block des Teams.
func cheer(team: int) -> void:
	_crowd.cheer(3.0, team)


## Die Wände leuchten dort auf, wo der Ball nahe ist.
func follow_ball(pos: Vector3) -> void:
	for material in _shields:
		material.set_shader_parameter(&"ball", pos)


func _stop(side: int) -> void:
	if _tweens.has(side) and (_tweens[side] as Tween).is_valid():
		(_tweens[side] as Tween).kill()


func _process(delta: float) -> void:
	_time += delta
	for i in _ships.size():
		var a := _time * 0.02 + i * TAU / _ships.size()
		var away: float = _arena.length * 0.5 + 75.0
		_ships[i].position = Vector3(cos(a) * away, 24.0 + i * 7.0 + sin(_time * 0.4 + i) * 1.5, sin(a) * away)
		_ships[i].rotation.y = -a


# --- Aufbau -----------------------------------------------------------------------------------

func _build_deck() -> void:
	var size := Vector2(_arena.width + 64.0, _arena.length + 76.0)
	var top := PlaneMesh.new()
	top.size = size
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = FloorShader
	floor_mat.set_shader_parameter(&"field", Vector2(_arena.width, _arena.length) * 0.5)
	floor_mat.set_shader_parameter(&"chamfer", Arena.CHAMFER)
	floor_mat.set_shader_parameter(&"goal_half", _arena.goal_width * 0.5)
	floor_mat.set_shader_parameter(&"team_a", _colors[0])
	floor_mat.set_shader_parameter(&"team_b", _colors[1])
	_mesh(top, Vector3.ZERO, floor_mat)
	var clouds := PlaneMesh.new()
	clouds.size = Vector2.ONE * 960.0
	var cloud_mat := ShaderMaterial.new()
	cloud_mat.shader = CloudShader
	_mesh(clouds, Vector3(0, CLOUD_Y, 0), cloud_mat)
	# Rumpf der Plattform mit Trägern, die in den Wolken verschwinden
	var hull := LowPoly.new(3)
	hull.block(Vector3(size.x, 3.0, size.y), Vector3(0, -1.6, 0), DARK)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			hull.cone(3.0, 4.5, 40.0, Vector3(sx * size.x * 0.36, -42.0, sz * size.y * 0.36), STEEL, 8)
	hull.commit(self)


func _build_walls(side: int, color: Color) -> void:
	var hw: float = _arena.width * 0.5
	var hl: float = _arena.length * 0.5
	var gw: float = _arena.goal_width * 0.5
	var ch := Arena.CHAMFER
	var shield := ShaderMaterial.new()
	shield.shader = ShieldShader
	shield.set_shader_parameter(&"tint", color.lerp(Color(0.6, 0.85, 1.0), 0.45))
	shield.set_shader_parameter(&"height", Arena.WALL_HEIGHT)
	_shields.append(shield)
	var pad := _glow(color.lerp(Color.WHITE, 0.1), 0.45)
	var poly := LowPoly.new(5)
	for sx: float in [-1.0, 1.0]:
		# Eckpunkte vom Mittelstrich bis zum Pfosten
		var points: Array[Vector3] = [Vector3(sx * hw, 0, 0), Vector3(sx * hw, 0, side * (hl - ch)),
				Vector3(sx * (hw - ch), 0, side * hl), Vector3(sx * gw, 0, side * hl)]
		for i in 3:
			_wall_piece(points[i], points[i + 1], shield)
			_tube(points[i], points[i + 1], pad)
		for i in range(1, 3): # Stützen an den Knicken
			poly.block(Vector3(0.7, Arena.WALL_HEIGHT + 0.6, 0.7), points[i] * 1.012 + Vector3.UP * Arena.WALL_HEIGHT * 0.5, STEEL)
	poly.commit(self)
	# Über dem Tor
	var above := QuadMesh.new()
	above.size = Vector2(gw * 2.0, Arena.WALL_HEIGHT - Arena.GOAL_HEIGHT)
	_mesh(above, Vector3(0, (Arena.WALL_HEIGHT + Arena.GOAL_HEIGHT) * 0.5, side * (hl + 0.1)), shield)


func _wall_piece(a: Vector3, b: Vector3, material: Material) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(a.distance_to(b), Arena.WALL_HEIGHT)
	var node := _mesh(quad, (a + b) * 0.5 + Vector3.UP * Arena.WALL_HEIGHT * 0.5, material)
	node.rotation.y = atan2(-(b - a).z, (b - a).x)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Luftpolster am Fuß der Wand.
func _tube(a: Vector3, b: Vector3, material: Material) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = Arena.CUSHION_RADIUS
	mesh.height = a.distance_to(b) + Arena.CUSHION_RADIUS
	mesh.radial_segments = 12
	mesh.rings = 3
	var node := _mesh(mesh, (a + b) * 0.5 + Vector3.UP * Arena.CUSHION_HEIGHT, material)
	var along := (b - a).normalized()
	node.basis = Basis(along.cross(Vector3.UP), along, Vector3.UP)


## Tor als Startschacht: leuchtender Rahmen, Rippen nach hinten, Netz aus Licht.
func _build_goal(side: int, color: Color) -> void:
	var hl: float = _arena.length * 0.5
	var gw: float = _arena.goal_width * 0.5
	var frame := _glow(color, 1.5)
	for sx: float in [-1.0, 1.0]:
		_bar(Vector3(sx * gw, 0, side * hl), Vector3(sx * gw, Arena.GOAL_HEIGHT, side * hl), Arena.POST_RADIUS, frame)
	_bar(Vector3(-gw, Arena.GOAL_HEIGHT, side * hl), Vector3(gw, Arena.GOAL_HEIGHT, side * hl), Arena.POST_RADIUS, frame)
	var rib := _glow(color.darkened(0.35), 0.6)
	for i in range(1, 4):
		var z: float = side * (hl + Arena.GOAL_DEPTH * i / 3.0)
		for sx: float in [-1.0, 1.0]:
			_bar(Vector3(sx * gw, 0, z), Vector3(sx * gw, Arena.GOAL_HEIGHT, z), 0.13, rib)
		_bar(Vector3(-gw, Arena.GOAL_HEIGHT, z), Vector3(gw, Arena.GOAL_HEIGHT, z), 0.13, rib)
	var net := ShaderMaterial.new()
	net.shader = ShieldShader
	net.set_shader_parameter(&"tint", color)
	_shields.append(net)
	var back := QuadMesh.new()
	back.size = Vector2(gw * 2.0, Arena.GOAL_HEIGHT)
	_mesh(back, Vector3(0, Arena.GOAL_HEIGHT * 0.5, side * (hl + Arena.GOAL_DEPTH)), net)
	for sx: float in [-1.0, 1.0]:
		var wing := QuadMesh.new()
		wing.size = Vector2(Arena.GOAL_DEPTH, Arena.GOAL_HEIGHT)
		_mesh(wing, Vector3(sx * gw, Arena.GOAL_HEIGHT * 0.5, side * (hl + Arena.GOAL_DEPTH * 0.5)), net).rotation.y = PI * 0.5


## Bauchige Rakete mit Bullauge, drei Flossen und Streifen in Teamfarbe.
func _build_rocket(side: int, color: Color) -> void:
	var home := 1.2
	var z: float = side * (_arena.length * 0.5 + Arena.GOAL_DEPTH + 15.0)
	var root := Node3D.new()
	root.position = Vector3(0, home, z)
	add_child(root)
	var poly := LowPoly.new(8)
	var sides := 14
	poly.cone(2.2, 3.0, 2.2, Vector3(0, 0, 0), DARK, sides)
	poly.cone(3.0, 4.3, 5.0, Vector3(0, 2.2, 0), CREAM, sides)
	poly.cone(4.3, 4.5, 4.0, Vector3(0, 7.2, 0), color, sides)
	poly.cone(4.5, 3.9, 6.0, Vector3(0, 11.2, 0), CREAM, sides)
	poly.cone(3.9, 2.3, 5.0, Vector3(0, 17.2, 0), CREAM, sides)
	poly.cone(2.3, 0.15, 4.6, Vector3(0, 22.2, 0), color, sides)
	for i in 3:
		var a := TAU * i / 3.0 + PI / 6.0
		var out := Vector3(cos(a), 0, sin(a))
		poly.block(Vector3(3.6, 5.5, 0.5), out * 4.7 + Vector3.UP * 3.6, color.darkened(0.15), Vector3(0, -a, 0))
		poly.block(Vector3(1.2, 3.4, 0.7), out * 6.5 + Vector3.UP * 1.3, color, Vector3(0, -a, 0))
	poly.commit(root)
	var window := _glow(Color(1.0, 0.92, 0.65), 1.2)
	for i in 2:
		var port := SphereMesh.new()
		port.radius = 1.25 - i * 0.4
		port.height = port.radius * 2.0
		_mesh(port, Vector3(0, 13.6 + i * 4.2, -side * (3.7 - i * 0.35)), window, root).scale.z = 0.35
	var flame := Node3D.new()
	flame.visible = false
	root.add_child(flame)
	for i in 2:
		var cone := CylinderMesh.new()
		cone.top_radius = 2.0 - i * 0.7
		cone.bottom_radius = 0.0
		cone.height = 11.0 - i * 3.0
		_mesh(cone, Vector3(0, -cone.height * 0.5, 0), _glow([Color(1.0, 0.45, 0.12), Color(1.0, 0.9, 0.55)][i], 3.0), flame)
	var smoke := _smoke()
	smoke.position = Vector3(0, 1.0, z)
	add_child(smoke)
	_rockets[side] = { "node": root, "flame": flame, "smoke": smoke, "home": home }


func _smoke() -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.emitting = false
	smoke.one_shot = true
	smoke.amount = 70
	smoke.lifetime = 3.0
	smoke.explosiveness = 0.5
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 2.5
	smoke.direction = Vector3.UP
	smoke.spread = 85.0
	smoke.initial_velocity_min = 7.0
	smoke.initial_velocity_max = 17.0
	smoke.damping_min = 4.0
	smoke.damping_max = 8.0
	smoke.gravity = Vector3(0, 1.0, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 0))
	smoke.scale_amount_curve = curve
	var puff := SphereMesh.new()
	puff.radius = 1.8
	puff.height = 3.6
	puff.radial_segments = 8
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.96, 0.9, 0.88)
	material.roughness = 1.0
	puff.material = material
	smoke.mesh = puff
	return smoke


func _build_stands() -> void:
	var hw: float = _arena.width * 0.5
	var half: float = _arena.length * 0.5 - Arena.CHAMFER
	var poly := LowPoly.new(11)
	_crowd = Crowd.new()
	add_child(_crowd)
	for team in 2: # je Team ein Block, auf beiden Längsseiten in der eigenen Hälfte
		var side := 1.0 if team == 0 else -1.0
		for row in 5:
			for sx: float in [-1.0, 1.0]:
				var x := sx * (hw + 6.0 + row * 2.0)
				var height := 1.4 + row * 1.3
				poly.block(Vector3(2.0, height, half - 3.0), Vector3(x, height * 0.5, side * (half * 0.5 + 0.5)), STEEL.darkened(0.12 * (row % 2)))
	# Erst Block 0 (Team 0), dann 1; die gegenüberliegende Seite sind Block 2 und 3
	for sx: float in [1.0, -1.0]:
		for team in 2:
			var side := 1.0 if team == 0 else -1.0
			var from := Vector3(sx * (hw + 6.0), 1.4, side * 3.0)
			var to := Vector3(sx * (hw + 6.0), 1.4, side * (half - 2.0))
			_crowd.add_rows(from, to, 5, Vector3(sx * 2.0, 1.3, 0), _colors[team])
	# Dach über den obersten Reihen
	for sx: float in [-1.0, 1.0]:
		poly.block(Vector3(9.0, 0.4, half * 2.0), Vector3(sx * (hw + 13.0), 13.5, 0), CREAM, Vector3(0, 0, sx * 0.14))
		for i in 6:
			var z := (i - 2.5) * half * 0.36
			poly.block(Vector3(0.6, 13.5, 0.6), Vector3(sx * (hw + 17.0), 6.7, z), DARK)
	poly.commit(self)


## Vier Versorgungstürme mit Auslegern und Flutlicht.
func _build_towers() -> void:
	var poly := LowPoly.new(13)
	var lamp := _glow(Color(1.0, 0.94, 0.8), 2.2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var base := Vector3(sx * (_arena.width * 0.5 + 10.0), 0, sz * (_arena.length * 0.5 + 14.0))
			for cx: float in [-1.6, 1.6]:
				for cz: float in [-1.6, 1.6]:
					poly.block(Vector3(0.45, 34.0, 0.45), base + Vector3(cx, 17.0, cz), Color(0.82, 0.32, 0.24))
			for level in 6:
				var y := 3.0 + level * 5.6
				poly.block(Vector3(3.9, 0.35, 3.9), base + Vector3(0, y, 0), STEEL if level % 2 else CREAM)
				poly.block(Vector3(0.25, 6.4, 0.25), base + Vector3(0, y + 2.8, sz * 1.6), STEEL, Vector3(0, 0, 0.55 if level % 2 else -0.55))
			poly.block(Vector3(12.0, 0.7, 0.9), base + Vector3(-sx * 6.0, 25.0, sz * 4.0), STEEL)
			for i in 3:
				var head := SphereMesh.new()
				head.radius = 0.95
				head.height = 1.9
				head.radial_segments = 10
				head.rings = 5
				_mesh(head, base + Vector3(-sx * 1.4, 34.5, (i - 1) * 2.1), lamp)
	poly.commit(self)


func _build_ships() -> void:
	for i in 3:
		var poly := LowPoly.new(20 + i)
		var hull: Color = [Color(0.93, 0.44, 0.4), Color(0.4, 0.72, 0.75), Color(0.97, 0.8, 0.4)][i]
		var turn := Vector3(PI * 0.5, 0, 0)
		# Hülle längs z aus drei Kegelstümpfen
		poly.cone(1.2, 5.0, 8.0, Vector3(0, 0, -12.0), hull, 12, turn)
		poly.cone(5.0, 5.0, 9.0, Vector3(0, 0, -4.0), CREAM, 12, turn)
		poly.cone(5.0, 0.8, 11.0, Vector3(0, 0, 5.0), hull, 12, turn)
		poly.block(Vector3(2.4, 2.0, 7.0), Vector3(0, -6.0, 0), DARK)
		poly.block(Vector3(0.4, 7.0, 4.0), Vector3(0, 0, 14.0), hull.darkened(0.2))
		poly.block(Vector3(7.0, 0.4, 4.0), Vector3(0, 0, 14.0), hull.darkened(0.2))
		var ship := Node3D.new()
		add_child(ship)
		poly.commit(ship, false)
		_ships.append(ship)


# --- Bausteine -----------------------------------------------------------------------------------

func _bar(a: Vector3, b: Vector3, radius: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 12
	mesh.rings = 1
	var node := _mesh(mesh, (a + b) * 0.5, material)
	if absf(b.x - a.x) > 0.1:
		node.rotation.z = PI * 0.5


func _mesh(mesh: Mesh, at: Vector3, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.roughness = 0.6
	return material
