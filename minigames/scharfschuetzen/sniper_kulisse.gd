extends Node3D
## Alles, was jenseits des Kartenrands liegt oder sich bewegt: Licht und Himmel je Karte, Hügel, Berge, Schiff und
## Stadt, Windrad, Schneefall, Vögel. Nur Optik, feste Saat; der dedizierte Server baut nichts davon.

const Karten := preload("res://minigames/scharfschuetzen/sniper_karten.gd")
const Bauernhof := preload("res://minigames/scharfschuetzen/karten/bauernhof.gd")
const Bergdorf := preload("res://minigames/scharfschuetzen/karten/bergdorf.gd")
const Hafen := preload("res://minigames/scharfschuetzen/karten/hafen.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

var _map_id := ""
var _time := 0.0
var _wheel: Node3D
var _snow: CPUParticles3D
var _movers: Array = [] # [Knoten, Mittelpunkt, Radius, Tempo, Phase]
var _blinkers: Array = [] # Knoten, die im Takt blinken
var _ship: Node3D


## Himmel, Sonne und Dunst der Karte. Vor dem ersten Bild aufrufen, VisualStyle verfeinert sie danach.
static func set_light(map: Dictionary, world: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var env := world.environment
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	if sky:
		sky.sky_top_color = map["sky"][0]
		sky.sky_horizon_color = map["sky"][1]
		sky.ground_horizon_color = map["sky"][1]
		sky.ground_bottom_color = (map["sky"][1] as Color).darkened(0.3)
	env.ambient_light_color = map["ambient"]
	env.ambient_light_energy = map["ambient_energy"]
	env.fog_enabled = true
	env.fog_light_color = map["fog"]
	env.fog_density = map["fog_density"]
	env.fog_sky_affect = 0.15
	sun.light_color = map["sun"]
	sun.light_energy = map["sun_energy"]
	sun.rotation = map["sun_turn"]


func build(map_id: String) -> void:
	_map_id = map_id
	set_process(false)
	if NetworkManager.is_dedicated_server():
		return
	match map_id:
		"bauernhof": _farm()
		"bergdorf": _village()
		"hafen": _harbour()
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	if _wheel:
		_wheel.rotate_object_local(Vector3.BACK, delta * (1.1 + 0.4 * sin(_time * 0.3)))
	for mover: Array in _movers:
		var node: Node3D = mover[0]
		var a: float = _time * mover[3] + mover[4]
		node.position = mover[1] + Vector3(cos(a), sin(a * 2.3) * 0.08, sin(a)) * mover[2]
		node.rotation = Vector3(0, -a + (PI if mover[3] > 0.0 else 0.0), sin(_time * 5.0 + mover[4]) * 0.25)
	for i in _blinkers.size():
		(_blinkers[i] as Node3D).visible = fposmod(_time + i * 0.7, 2.4) < 0.5
	if _ship:
		_ship.position.y = sin(_time * 0.5) * 0.12
	if _snow:
		var camera := get_viewport().get_camera_3d()
		if camera:
			_snow.global_position = camera.global_position + Vector3(0, 7.0, 0) - camera.global_basis.z * 6.0


func _farm() -> void:
	var hills := LowPoly.new(31)
	for i in 16:
		var a := TAU * i / 16.0 + hills.rng.randf_range(-0.1, 0.1)
		var far := hills.rng.randf_range(95.0, 135.0)
		var green := Color(0.4, 0.56, 0.28).lerp(Color(0.62, 0.66, 0.34), hills.rng.randf())
		hills.rock(Vector3(hills.rng.randf_range(28, 48), hills.rng.randf_range(9, 22), 30), Vector3(cos(a) * far, -3, sin(a) * far), green, 0.06, 11)
	hills.commit(self, false)
	var woods := LowPoly.new(32)
	for i in 90:
		var a := woods.rng.randf() * TAU
		var far := woods.rng.randf_range(56.0, 84.0)
		var at := Vector3(cos(a) * far, 0, sin(a) * far)
		if maxf(absf(at.x), absf(at.z)) < 50.0:
			continue
		if i % 3 == 0:
			woods.pine(at, woods.rng.randf_range(6, 11))
		else:
			woods.tree(at, woods.rng.randf_range(5, 9), Color(0.34, 0.56, 0.25).lerp(Color(0.6, 0.62, 0.22), woods.rng.randf() * 0.7))
	# Nachbarhof und Felder
	woods.house(Vector3(-64, 0, -40), Vector3(10, 4, 12), Color(0.92, 0.88, 0.78), Color(0.68, 0.28, 0.2), 0.7)
	woods.house(Vector3(58, 0, 52), Vector3(9, 4, 11), Color(0.62, 0.2, 0.16), Color(0.36, 0.3, 0.3), -0.6)
	for field: Array in [[Vector3(-70, 0.05, 20), Color(0.86, 0.74, 0.32)], [Vector3(66, 0.05, -18), Color(0.55, 0.42, 0.28)], [Vector3(10, 0.05, -72), Color(0.86, 0.78, 0.36)], [Vector3(-14, 0.05, 74), Color(0.5, 0.64, 0.28)]]:
		for k in 9:
			woods.block(Vector3(26, 0.1, 2.0), field[0] + Vector3(0, 0, (k - 4) * 2.5), field[1])
	woods.commit(self, false)
	# Rad des Windrads: 14 Blätter, Nabe und Fahne
	_wheel = Node3D.new()
	_wheel.position = Bauernhof.PUMP + Vector3(0, 10.8, -0.9)
	add_child(_wheel)
	var wheel := LowPoly.new(5)
	for i in 14:
		var turn := Basis(Vector3.BACK, TAU * i / 14.0)
		var paint := Color(0.93, 0.92, 0.88) if i % 7 != 0 else Color(0.8, 0.24, 0.18)
		wheel.box(Vector3(0.62, 1.7, 0.05), Transform3D(turn * Basis(Vector3.UP, 0.5), turn * Vector3(0, 1.55, 0)), paint)
		wheel.box(Vector3(0.07, 2.2, 0.07), Transform3D(turn, turn * Vector3(0, 1.1, 0.06)), Color(0.4, 0.4, 0.44))
		wheel.box(Vector3(0.74, 0.06, 0.06), Transform3D(turn, turn * Vector3(0, 1.6, 0.08)), Color(0.4, 0.4, 0.44))
	wheel.cone(0.3, 0.2, 0.4, Vector3(0, 0, 0.1), Color(0.35, 0.35, 0.4), 8, Vector3(-PI / 2.0, 0, 0))
	wheel.commit(_wheel)
	var tail := LowPoly.new(6)
	tail.block(Vector3(0.1, 0.1, 3.0), Bauernhof.PUMP + Vector3(0, 10.8, 0.7), Color(0.4, 0.4, 0.44))
	tail.block(Vector3(0.05, 1.1, 1.5), Bauernhof.PUMP + Vector3(0, 10.9, 2.5), Color(0.8, 0.24, 0.18))
	tail.block(Vector3(0.5, 0.5, 0.7), Bauernhof.PUMP + Vector3(0, 10.75, -0.1), Color(0.4, 0.4, 0.44))
	tail.commit(self)
	_birds(7, Color(0.16, 0.16, 0.2), 26.0, 0.16, 0.6)


func _village() -> void:
	var peaks := LowPoly.new(41)
	for i in 15:
		var a := TAU * i / 15.0 + peaks.rng.randf_range(-0.12, 0.12)
		var far := peaks.rng.randf_range(115.0, 145.0)
		var tall := peaks.rng.randf_range(42.0, 84.0)
		var at := Vector3(cos(a) * far, -4, sin(a) * far)
		peaks.cone(tall * 0.72, tall * 0.2, tall * 0.7, at, Color(0.44, 0.5, 0.62), 7, Vector3(0, a, 0))
		peaks.cone(tall * 0.36, tall * 0.19, tall * 0.26, at + Vector3(0, tall * 0.46, 0), Color(0.84, 0.89, 0.97), 7, Vector3(0, a, 0))
		var ridge := at + Vector3(-sin(a), 0, cos(a)) * tall * 0.5 # Vorberg daneben
		peaks.cone(tall * 0.5, tall * 0.12, tall * 0.42, ridge, Color(0.4, 0.47, 0.58), 6, Vector3(0, a * 2.0, 0))
		peaks.cone(tall * 0.17, 0.0, tall * 0.2, ridge + Vector3(0, tall * 0.38, 0), Color(0.9, 0.93, 0.98), 6, Vector3(0, a * 2.0, 0))
		peaks.cone(tall * 0.21, 0.0, tall * 0.34, at + Vector3(0, tall * 0.69, 0), Color(0.95, 0.97, 1.0), 7, Vector3(0, a, 0))
	peaks.commit(self, false)
	var woods := LowPoly.new(42)
	for i in 110:
		var a := woods.rng.randf() * TAU
		var far := woods.rng.randf_range(60.0, 92.0)
		var at := Vector3(cos(a) * far, 0, sin(a) * far)
		if maxf(absf(at.x), absf(at.z)) > 52.0:
			woods.pine(at, woods.rng.randf_range(8, 15), Color(0.3, 0.44, 0.44).lightened(woods.rng.randf() * 0.12))
	woods.commit(self, false)
	_snow = CPUParticles3D.new()
	_snow.emitting = false
	_snow.amount = 420
	_snow.lifetime = 7.0
	_snow.preprocess = 7.0
	_snow.local_coords = false
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(20, 3, 20)
	_snow.direction = Vector3(0.25, -1, 0.1)
	_snow.spread = 12.0
	_snow.gravity = Vector3.ZERO
	_snow.initial_velocity_min = 1.3
	_snow.initial_velocity_max = 2.2
	_snow.scale_amount_min = 0.6
	_snow.scale_amount_max = 1.4
	var flake := SphereMesh.new()
	flake.radius = 0.025
	flake.height = 0.05
	flake.radial_segments = 5
	flake.rings = 2
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.97, 0.98, 1.0)
	flake.material = white
	_snow.mesh = flake
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_snow)
	_snow.emitting = true
	_birds(4, Color(0.12, 0.12, 0.16), 30.0, 0.12, 0.6)


func _harbour() -> void:
	var basin := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(340, 160)
	var sea := ShaderMaterial.new()
	sea.shader = preload("res://minigames/scharfschuetzen/hafenwasser.gdshader")
	plane.material = sea
	basin.mesh = plane
	basin.position = Vector3(0, -1.6, -122.0)
	basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(basin)
	var quay := LowPoly.new(51)
	quay.block(Vector3(320, 3.0, 0.5), Vector3(0, -1.55, -42.6), Color(0.36, 0.36, 0.4))
	quay.block(Vector3(320, 0.35, 0.9), Vector3(0, -0.12, -42.5), Color(0.5, 0.5, 0.53))
	for i in 22:
		quay.cone(0.45, 0.45, 1.4, Vector3(-60 + i * 5.6, -1.6, -43.2), Color(0.12, 0.12, 0.14), 8)
	quay.commit(self, false)
	# Frachter am Kai
	_ship = Node3D.new()
	add_child(_ship)
	var ship := LowPoly.new(52)
	var at := Vector3(16, 0, -58)
	var red := Color(0.55, 0.16, 0.15)
	ship.block(Vector3(74, 7.0, 15), at + Vector3(0, 1.4, 0), Color(0.14, 0.17, 0.26))
	ship.block(Vector3(74.2, 1.2, 15.2), at + Vector3(0, -1.6, 0), red)
	ship.block(Vector3(74.4, 0.4, 15.4), at + Vector3(0, 4.6, 0), Color(0.9, 0.9, 0.92))
	ship.cone(8.6, 10.2, 6.2, at + Vector3(-37, -1.4, 0), Color(0.14, 0.17, 0.26), 4)
	for i in 5:
		for k in 5:
			for level in 1 + ship.rng.randi() % 4:
				ship.block(Vector3(11.2, 2.5, 2.4), at + Vector3(-27 + i * 11.8, 6.1 + level * 2.6, -5.4 + k * 2.7), Hafen.COLORS[ship.rng.randi() % 6].darkened(0.12))
	ship.block(Vector3(8, 15, 13), at + Vector3(31.5, 12, 0), Color(0.86, 0.87, 0.9))
	ship.block(Vector3(6, 3, 17), at + Vector3(31, 20.5, 0), Color(0.86, 0.87, 0.9))
	ship.block(Vector3(3.4, 5, 3.4), at + Vector3(33, 24, 0), red)
	for level in 4:
		for k in 6:
			ship.block(Vector3(0.9, 0.9, 0.15), at + Vector3(28.4 + (k % 4) * 2.0, 7.5 + level * 3.1, 6.55), Color(1.0, 0.8, 0.46), Vector3.ZERO, true)
			ship.block(Vector3(0.15, 0.9, 1.0), at + Vector3(27.45, 7.5 + level * 3.1, -5.0 + k * 2.0), Color(1.0, 0.8, 0.46), Vector3.ZERO, true)
	ship.block(Vector3(0.15, 1.3, 15.5), at + Vector3(27.95, 20.8, 0), Color(1.0, 0.86, 0.6), Vector3.ZERO, true)
	ship.commit(_ship, false)
	# Stadt und Kräne am anderen Ufer, Hallen auf der Landseite
	var town := LowPoly.new(53)
	for i in 60:
		var x := -150.0 + i * 5.2
		var tall := town.rng.randf_range(8, 34) * (1.0 + 0.6 * exp(-pow((x - 30.0) / 34.0, 2.0)))
		var foot := Vector3(x, -2, -186 + town.rng.randf_range(-8, 8))
		town.block(Vector3(town.rng.randf_range(5, 9), tall, 8), foot + Vector3(0, tall / 2.0, 0), Color(0.24, 0.2, 0.38).lightened(town.rng.randf() * 0.06))
		for k in int(tall / 3.0):
			if town.rng.randf() < 0.65:
				town.block(Vector3(town.rng.randf_range(0.8, 3.0), 0.8, 0.2), foot + Vector3(town.rng.randf_range(-1.6, 1.6), 2.0 + k * 2.8, 4.1), Color(1.0, 0.76, 0.42), Vector3.ZERO, true)
	for i in 14:
		var a := PI * i / 13.0
		town.block(Vector3(24, town.rng.randf_range(8, 20), 16), Vector3(cos(a) * 88.0, 5, 12 + sin(a) * 78.0), Color(0.3, 0.26, 0.4), Vector3(0, -a + PI / 2.0, 0))
	for x: float in [-58.0, 74.0]: # weitere Kräne
		for s: float in [-5.0, 5.0]:
			town.block(Vector3(0.8, 22, 0.8), Vector3(x + s, 11, -36), Hafen.YELLOW.darkened(0.2))
			town.block(Vector3(0.8, 22, 0.8), Vector3(x + s, 11, -26), Hafen.YELLOW.darkened(0.2))
		town.block(Vector3(11, 1.4, 12), Vector3(x, 22, -31), Hafen.YELLOW.darkened(0.2))
		town.block(Vector3(1.6, 1.4, 52), Vector3(x, 24, -48), Hafen.YELLOW.darkened(0.2), Vector3(0.35 if x < 0.0 else 0.0, 0, 0))
	town.commit(self, false)
	# Bojen blinken, Möwen kreisen
	for i in 4:
		var buoy := LowPoly.new(60 + i)
		var spot := Vector3(-70 + i * 40, -1.6, -96 - (i % 2) * 22)
		buoy.cone(1.3, 0.5, 3.0, spot, red if i % 2 == 0 else Color(0.2, 0.5, 0.35), 8)
		buoy.commit(self, false)
		var lamp := LowPoly.new(70 + i)
		lamp.block(Vector3(0.9, 0.9, 0.9), spot + Vector3(0, 3.5, 0), Color(1.0, 0.3, 0.2) if i % 2 == 0 else Color(0.4, 1.0, 0.6), Vector3.ZERO, true)
		_blinkers.append(lamp.commit(self, false))
	_birds(8, Color(0.95, 0.95, 0.97), 17.0, -0.22, 0.8)


## Vögel kreisen über der Karte, -z ist vorn.
func _birds(count: int, color: Color, height: float, speed: float, size: float) -> void:
	for i in count:
		var bird := LowPoly.new(80 + i)
		for side: float in [-1.0, 1.0]:
			bird.block(Vector3(0.9, 0.05, 0.34) * size, Vector3(side * 0.5, 0.08, 0) * size, color, Vector3(0, side * 0.25, side * 0.3))
		bird.block(Vector3(0.18, 0.14, 0.8) * size, Vector3.ZERO, color)
		var node := bird.commit(self, false)
		_movers.append([node, Vector3(bird.rng.randf_range(-18, 18), height + bird.rng.randf_range(-4, 5), bird.rng.randf_range(-18, 18)),
				bird.rng.randf_range(10, 22), speed * bird.rng.randf_range(0.8, 1.2), bird.rng.randf() * TAU])
