extends Node3D
## Aussehen der Bodenlava: ein Krater mit drei Höhenstufen, damit man sieht, wie weit man schon ist. Unten schwarzer
## Basalt mit Glutadern und Lavafällen, in der Mitte eine Kristallgrotte, oben ein bewachsener Rand unter freiem
## Himmel; die Blöcke führen noch weit über den Rand hinaus. Hier entstehen nur Bilder: Kollision, Lage und Art der Blöcke kommen aus bodenlava.gd. Auf dem dedizierten
## Server ohne Wirkung.
##
## Blöcke erkennt man in jeder Stufe an derselben Kennung: fest = heller Rand, bewegt = blaue Runen und Pfeile,
## bröckelnd = Glutrisse und ausgefranster Rand.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const FallShader := preload("res://minigames/bodenlava/lavafall.gdshader")

## Höhe, bis zu der eine Stufe reicht
const CRYSTAL_Y := 14.0
const GARDEN_Y := 34.0
const WALL_RADIUS := 24.2
const WALL_TOP := 70.0
const BASALT := Color(0.33, 0.28, 0.32)
const CAVE := Color(0.36, 0.33, 0.56)
const EARTH := Color(0.55, 0.42, 0.32)
const GRASS := Color(0.44, 0.68, 0.32)
const CRYSTALS: Array[Color] = [Color(0.55, 0.35, 1.0), Color(0.25, 0.85, 1.0), Color(1.0, 0.45, 0.85)]
const RUNE := Color(0.35, 1.3, 1.9)

var dark := false # Mutation Blackout: nichts außer der Lava leuchtet hell
var _embers: CPUParticles3D
var _env: Environment
var _birds: Array[Node3D] = []
var _time := 0.0
var _seed := 0 # Saat der Runde: jeder Krater ist etwas anders zerklüftet
var _erupting := false
var _heat := 0.0 # Ausbruch: Himmel und Dunst glühen


func build(p_dark: bool, world_environment: WorldEnvironment, round_seed := 0) -> void:
	dark = p_dark
	_seed = posmod(round_seed, 100000)
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	if not dark:
		# Eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
		_env = world_environment.environment.duplicate()
		world_environment.environment = _env
	_wall()
	_falls()
	_growth()
	_floor()
	_setup_embers()
	for i in 4:
		_birds.append(_bird())


## Jedes Bild: Funken steigen über der Lava auf, der Dunst wird nach oben hin kühler und heller.
func follow(lava_y: float, camera_y: float, delta: float) -> void:
	_time += delta
	_embers.position.y = maxf(lava_y, 0.0) + 0.2
	if _env:
		var up := clampf(camera_y / (GARDEN_Y + 6.0), 0.0, 1.0)
		var haze := Color(0.5, 0.2, 0.12).lerp(Color(0.36, 0.3, 0.56), clampf(camera_y / CRYSTAL_Y, 0.0, 1.0)) \
				.lerp(Color(0.42, 0.55, 0.72), clampf((camera_y - CRYSTAL_Y) / (GARDEN_Y - CRYSTAL_Y), 0.0, 1.0))
		_heat = move_toward(_heat, 1.0 if _erupting else 0.0, delta * 0.5)
		haze = haze.lerp(Color(0.75, 0.25, 0.1), _heat * 0.6)
		_env.fog_light_color = haze
		_env.ambient_light_color = Color(0.82, 0.62, 0.56).lerp(Color(0.72, 0.74, 0.9), up)
	for i in _birds.size():
		var a := _time * (0.22 + 0.03 * i) + i * 1.6
		_birds[i].position = Vector3(cos(a) * (13.0 + i), WALL_TOP - 3.0 + i * 1.6, sin(a) * (13.0 + i))
		_birds[i].rotation = Vector3(0, -a + PI, 0.25)


# --- Blöcke ----------------------------------------------------------------------------------

## Bild eines Blocks in visual (Mitte im Ursprung, Oberseite bei thick / 2). glow = Glutmaterial der Unterseite.
func dress_block(visual: Node3D, b: Dictionary, thick: float, glow: Material) -> void:
	var size: Vector2 = b["size"]
	var y: float = b["pos"].y
	var poly := LowPoly.new(int(b["pos"].x * 100.0) ^ int(b["pos"].z * 77.0))
	var rng := poly.rng
	var top := thick / 2.0
	var kind: String = b["kind"]
	var stage := 0 if y < CRYSTAL_Y else (1 if y < GARDEN_Y else 2)
	var body: Color = [BASALT.lightened(0.12), CAVE.lightened(0.1), EARTH][stage]
	var face: Color = [Color(0.6, 0.5, 0.5), Color(0.62, 0.6, 0.86), GRASS][stage]
	if kind == "move":
		body = Color(0.26, 0.32, 0.46)
		face = Color(0.42, 0.54, 0.74)
	elif kind == "crumble":
		body = Color(0.6, 0.4, 0.28)
		face = Color(0.86, 0.64, 0.42)
	# Körper: oben volle Größe, nach unten schmaler werdende Brocken
	poly.block(Vector3(size.x, thick * 0.42, size.y), Vector3(0, top - thick * 0.29, 0), body)
	poly.block(Vector3(size.x * 0.9, thick * 0.42, size.y * 0.9), Vector3(0, -thick * 0.16, 0), body.darkened(0.14))
	poly.block(Vector3(size.x, thick * 0.1, size.y), Vector3(0, top - thick * 0.05, 0), face.lightened(0.26)) # heller Rand
	poly.block(Vector3(size.x - 0.22, 0.012, size.y - 0.22), Vector3(0, top + 0.002, 0), face)
	var count := maxi(2, int(size.x * size.y * 0.55))
	for i in count: # Zapfen an der Unterseite
		var at := Vector3(rng.randf_range(-0.4, 0.4) * size.x, -thick * 0.3, rng.randf_range(-0.4, 0.4) * size.y)
		var long := rng.randf_range(0.3, 0.9)
		if stage == 1 and kind == "static" and not dark:
			var tint: Color = CRYSTALS[rng.randi() % 3]
			poly.cone(rng.randf_range(0.1, 0.2), 0.0, long, at, tint, 5, Vector3(PI, rng.randf(), rng.randf_range(-0.25, 0.25)))
		else:
			poly.cone(rng.randf_range(0.16, 0.3), 0.03, long * 0.8, at, body.darkened(0.25), 5, Vector3(PI, rng.randf(), 0))
	match kind:
		"static":
			_top_static(poly, size, top, stage, face)
		"move":
			_top_move(poly, size, top, b["axis"])
		"crumble":
			_top_crumble(poly, size, top)
	poly.commit(visual)
	# Glühende Unterseite (von der Lava aufgeheizt), nach oben hin kühler
	if stage < 2 or dark:
		var glow_node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size.x * 0.88, 0.05, size.y * 0.88)
		glow_node.mesh = mesh
		glow_node.position.y = -top - 0.0
		glow_node.material_override = glow
		glow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.add_child(glow_node)


## Fester Block: Platten, dazu je Stufe Fugen, kleine Kristalle oder Gras am Rand. Nichts davon höher als ein Knöchel.
func _top_static(poly: LowPoly, size: Vector2, top: float, stage: int, face: Color) -> void:
	var rng := poly.rng
	var nx := maxi(1, int(size.x / 1.1))
	var nz := maxi(1, int(size.y / 1.1))
	if stage < 2:
		for x in nx:
			for z in nz:
				var cell := Vector2((size.x - 0.3) / nx, (size.y - 0.3) / nz)
				var at := Vector3(-size.x / 2.0 + 0.15 + (x + 0.5) * cell.x, top + 0.008, -size.y / 2.0 + 0.15 + (z + 0.5) * cell.y)
				poly.block(Vector3(cell.x - 0.07, 0.012, cell.y - 0.07), at, face.lightened(rng.randf() * 0.1).darkened(rng.randf() * 0.1))
	for i in int((size.x + size.y) * (2.6 if stage == 2 else 1.1)):
		var side := rng.randi() % 4
		var along := rng.randf_range(-0.46, 0.46)
		var at := Vector3(along * size.x, top, (0.45 if side == 0 else -0.45) * size.y) if side < 2 else Vector3((0.45 if side == 2 else -0.45) * size.x, top, along * size.y)
		match stage:
			0:
				poly.rock(Vector3.ONE * rng.randf_range(0.05, 0.09), at, BASALT.lightened(0.05), 0.2, 5)
			1:
				if dark:
					poly.rock(Vector3.ONE * 0.07, at, CAVE, 0.2, 5)
				else:
					poly.cone(0.05, 0.0, rng.randf_range(0.1, 0.2), at, CRYSTALS[rng.randi() % 3].lightened(0.15), 4, Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
			_:
				if i % 5 == 0:
					poly.block(Vector3(0.02, 0.16, 0.02), at + Vector3(0, 0.08, 0), GRASS.darkened(0.2))
					poly.rock(Vector3.ONE * 0.055, at + Vector3(0, 0.18, 0), [Color(1, 0.95, 0.9), Color(1.0, 0.8, 0.3), Color(1.0, 0.5, 0.6)][rng.randi() % 3], 0.0, 5)
				else:
					poly.cone(0.035, 0.0, rng.randf_range(0.12, 0.22), at, GRASS.lightened(rng.randf() * 0.2), 3, Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)))
					# überhängendes Gras an der Kante
					if i % 3 == 0:
						poly.block(Vector3(0.16, 0.24, 0.05) if side < 2 else Vector3(0.05, 0.24, 0.16), at * Vector3(1.11, 1, 1.11) - Vector3(0, 0.14, 0), GRASS.darkened(0.08))


## Bewegter Block: leuchtende Runenkante und Pfeile in beide Fahrtrichtungen.
func _top_move(poly: LowPoly, size: Vector2, top: float, axis: Vector3) -> void:
	var rune := RUNE * (0.45 if dark else 1.0)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(size.x - 0.3, 0.02, 0.07), Vector3(0, top + 0.012, side * (size.y / 2.0 - 0.17)), rune, Vector3.ZERO, true)
		poly.block(Vector3(0.07, 0.02, size.y - 0.3), Vector3(side * (size.x / 2.0 - 0.17), top + 0.012, 0), rune, Vector3.ZERO, true)
		for z: float in [-1.0, 1.0]: # Kristallantrieb an den Ecken
			poly.cone(0.13, 0.04, 0.4, Vector3(side * size.x * 0.36, -top * 0.9, z * size.y * 0.36), rune.darkened(0.2), 6, Vector3(PI, 0, 0))
	var yaw := atan2(-axis.z, axis.x)
	var reach := minf(size.x, size.y) * 0.26
	for way: float in [-1.0, 1.0]:
		var tip := axis * way * reach
		for z: float in [-1.0, 1.0]:
			var turn := yaw + (0.0 if way > 0 else PI)
			var offset := Vector3(-0.13, 0, z * 0.13).rotated(Vector3.UP, turn)
			poly.block(Vector3(0.4, 0.022, 0.09), Vector3(tip.x, top + 0.014, tip.z) + offset, rune, Vector3(0, turn + z * 0.75, 0), true)


## Bröckelnder Block: Schollen mit Glutrissen dazwischen, am Rand Stücke herausgebrochen.
func _top_crumble(poly: LowPoly, size: Vector2, top: float) -> void:
	var rng := poly.rng
	var hot := Color(1.9, 0.75, 0.15) * (0.4 if dark else 1.0)
	poly.block(Vector3(size.x - 0.26, 0.012, size.y - 0.26), Vector3(0, top + 0.005, 0), hot, Vector3.ZERO, true)
	var nx := maxi(2, int(size.x / 0.75))
	var nz := maxi(2, int(size.y / 0.75))
	var cell := Vector2((size.x - 0.2) / nx, (size.y - 0.2) / nz)
	for x in nx:
		for z in nz:
			var at := Vector3(-size.x / 2.0 + 0.1 + (x + 0.5) * cell.x, top + 0.014, -size.y / 2.0 + 0.1 + (z + 0.5) * cell.y)
			poly.block(Vector3(cell.x - rng.randf_range(0.08, 0.16), 0.014, cell.y - rng.randf_range(0.08, 0.16)), at,
					Color(0.86, 0.64, 0.42).darkened(rng.randf() * 0.14), Vector3(0, rng.randf_range(-0.1, 0.1), 0))
	for i in 7:
		var side := -1.0 if i % 2 else 1.0
		var at := Vector3(side * size.x * 0.5, 0.05, rng.randf_range(-0.4, 0.4) * size.y) if i < 4 else Vector3(rng.randf_range(-0.4, 0.4) * size.x, 0.05, side * size.y * 0.5)
		poly.rock(Vector3.ONE * rng.randf_range(0.1, 0.18), at, Color(0.5, 0.32, 0.22), 0.3, 5)


# --- Wand ------------------------------------------------------------------------------------

static func _stage_color(y: float) -> Color:
	var low := BASALT.lerp(CAVE, smoothstep(CRYSTAL_Y - 3.0, CRYSTAL_Y + 1.5, y))
	return low.lerp(EARTH.lightened(0.05), smoothstep(GARDEN_Y - 2.5, GARDEN_Y + 2.0, y))


## Zerklüftete Kraterwand aus Säulen; oben offen, der Rand ist bewachsen.
func _wall() -> void:
	const SIDES := 64
	const ROWS := 27
	var poly := LowPoly.new(91 + _seed)
	var rng := poly.rng
	var points: Array = []
	for r in ROWS + 1:
		var row: Array[Vector3] = []
		var y := -2.0 + (WALL_TOP + 2.0) * r / ROWS
		for s in SIDES:
			var a := TAU * s / SIDES
			var out := WALL_RADIUS + (0.0 if s % 2 else 0.9) + rng.randf_range(-0.9, 0.9) + 2.2 * smoothstep(GARDEN_Y, WALL_TOP, y)
			var lift := rng.randf_range(-0.7, 0.7) if r > 0 and r < ROWS else rng.randf_range(-1.6, 2.2) * float(r == ROWS)
			row.append(Vector3(cos(a) * out, y + lift, sin(a) * out))
		points.append(row)
	for r in ROWS:
		for s in SIDES:
			var n := (s + 1) % SIDES
			var a: Vector3 = points[r][s]
			var b: Vector3 = points[r][n]
			var c: Vector3 = points[r + 1][n]
			var d: Vector3 = points[r + 1][s]
			var tone := _stage_color((a.y + c.y) / 2.0)
			# Innenseite sichtbar
			poly.tri(a, d, c, tone.lightened(rng.randf() * 0.09).darkened(rng.randf() * 0.12))
			poly.tri(a, c, b, tone.lightened(rng.randf() * 0.09).darkened(rng.randf() * 0.12))
			# Simse mit Gras oben
			if a.y > GARDEN_Y - 1.0 and rng.randf() < 0.32:
				var at := (a + c) / 2.0
				var inward := Vector3(-at.x, 0, -at.z).normalized()
				# Tief in der Wand, damit niemand sie für Blöcke zum Draufspringen hält
				poly.rock(Vector3(1.15, 0.8, 1.15), at + inward * 0.05 - Vector3(0, 0.55, 0), tone.darkened(0.1), 0.25, 7)
				poly.rock(Vector3(1.2, 0.3, 1.2), at + inward * 0.05, GRASS.darkened(rng.randf() * 0.12), 0.2, 7)
	poly.commit(self, false)


func _falls() -> void:
	var material := ShaderMaterial.new()
	material.shader = FallShader
	material.set_shader_parameter(&"dim", 0.55 if dark else 1.0)
	for i in 5:
		var a := TAU * i / 5.0 + 0.5
		var quad := QuadMesh.new()
		var tall: float = [17.0, 11.0, 21.0, 14.0, 24.0][i]
		quad.size = Vector2([3.0, 2.2, 3.6, 2.4, 2.8][i], tall)
		var node := MeshInstance3D.new()
		node.mesh = quad
		node.material_override = material
		node.position = Vector3(cos(a) * (WALL_RADIUS - 1.5), tall / 2.0 - 1.5, sin(a) * (WALL_RADIUS - 1.5))
		node.rotation.y = -a - PI / 2.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		# Felsmaul, aus dem die Glut kommt, und Brocken am Fuß
		var poly := LowPoly.new(95 + i + _seed)
		var out := Vector3(cos(a), 0, sin(a))
		var along := Vector3(-sin(a), 0, cos(a))
		var mouth := out * (WALL_RADIUS - 0.9) + Vector3(0, tall - 1.7, 0)
		var tone := _stage_color(mouth.y).darkened(0.2)
		poly.rock(Vector3(1.3, 0.9, 1.3), mouth + Vector3(0, 0.9, 0), tone, 0.25, 8)
		for side: float in [-1.0, 1.0]:
			poly.rock(Vector3(0.9, 1.2, 0.9), mouth + along * side * quad.size.x * 0.42, tone.lightened(0.05), 0.3, 7)
			poly.rock(Vector3(0.9, 0.7, 0.9), out * (WALL_RADIUS - 1.8) + along * side * quad.size.x * 0.5, BASALT, 0.3, 7)
		poly.commit(self, false)


## Kristalle in der Mitte, Ranken, Farne, Pilze und Ruinen oben.
func _growth() -> void:
	var poly := LowPoly.new(92 + _seed)
	var rng := poly.rng
	for i in 70: # Kristalldrusen
		var a := rng.randf() * TAU
		var y := rng.randf_range(CRYSTAL_Y - 1.5, GARDEN_Y)
		var foot := Vector3(cos(a) * (WALL_RADIUS + 0.4), y, sin(a) * (WALL_RADIUS + 0.4))
		var inward := Vector3(-cos(a), 0, -sin(a))
		var tint: Color = CRYSTALS[i % 3]
		for k in 5:
			var aim := (inward + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.5, 0.8), rng.randf_range(-0.6, 0.6))).normalized()
			var long := rng.randf_range(1.2, 3.8) * (1.0 if k else 1.3)
			var basis := Basis(Quaternion(Vector3.UP, aim))
			var wide := long * 0.13
			var middle := foot + aim * long * 0.4
			var color := tint.lightened(0.12 * k)
			if dark:
				color = tint.darkened(0.7)
			poly.box(Vector3(wide, long, wide), Transform3D(basis * Basis(Vector3.UP, 0.5), middle), color, not dark and k == 0)
			poly.box(Vector3(wide * 0.6, long * 1.16, wide * 0.6), Transform3D(basis * Basis(Vector3.UP, 1.2), middle), color.lightened(0.15))
	for i in 80: # Ranken vom Rand
		var a := rng.randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * (WALL_RADIUS + 0.2)
		var y := rng.randf_range(GARDEN_Y + 4.0, WALL_TOP - 4.0)
		for k in rng.randi_range(4, 11):
			poly.rock(Vector3(0.3, 0.36, 0.2), at + Vector3(rng.randf_range(-0.15, 0.15), y - k * 0.5, rng.randf_range(-0.15, 0.15)), GRASS.darkened(0.1 + rng.randf() * 0.15), 0.2, 5)
	for i in 22: # Bäume auf dem Rand
		var a := TAU * i / 22.0 + rng.randf_range(-0.1, 0.1)
		var at := Vector3(cos(a), 0, sin(a)) * (WALL_RADIUS + 3.4) + Vector3(0, WALL_TOP - 1.0, 0)
		poly.tree(at, rng.randf_range(4.0, 7.0), GRASS.lightened(rng.randf() * 0.1))
	for i in 8: # Säulenreste einer alten Tempelanlage
		var a := TAU * i / 8.0 + 0.3
		var at := Vector3(cos(a), 0, sin(a)) * (WALL_RADIUS - 0.7) + Vector3(0, GARDEN_Y + 1.5 + 9.0 * (i % 3), 0)
		var stone := Color(0.86, 0.8, 0.7)
		poly.block(Vector3(1.6, 0.35, 1.6), at, stone, Vector3(0, -a, 0))
		poly.cone(0.5, 0.45, 3.0 + (i % 3), at + Vector3(0, 0.15, 0), stone.darkened(0.06), 9)
		if i % 2:
			poly.block(Vector3(1.4, 0.3, 1.4), at + Vector3(0, 3.3 + (i % 3), 0), stone, Vector3(0, -a, 0))
	poly.commit(self, false)


func _floor() -> void:
	var poly := LowPoly.new(93 + _seed)
	var rng := poly.rng
	for i in 110:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 23.0
		var at := Vector3(cos(a) * r, 0.006, sin(a) * r)
		poly.cone(rng.randf_range(0.7, 1.7), rng.randf_range(0.6, 1.5), 0.012, at, BASALT.lightened(rng.randf_range(0.02, 0.16)), 6, Vector3(0, rng.randf() * TAU, 0))
	for i in 26: # Glutadern
		var a := rng.randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, 19.0) + Vector3(0, 0.02, 0)
		var turn := rng.randf() * TAU
		for k in 5:
			var way := Vector3(cos(turn), 0, sin(turn))
			poly.block(Vector3(0.95, 0.014, 0.09), at + way * 0.45, Color(1.9, 0.7, 0.15) * (0.4 if dark else 1.0), Vector3(0, -turn, 0), true)
			at += way * 0.9
			turn += rng.randf_range(-0.8, 0.8)
	for i in 40: # Basaltsäulen am Rand
		var a := TAU * i / 40.0
		var r := rng.randf_range(20.8, 22.6)
		poly.cone(0.75, 0.7, rng.randf_range(0.6, 3.4), Vector3(cos(a) * r, 0, sin(a) * r), BASALT.lightened(rng.randf() * 0.1), 6, Vector3(0, rng.randf(), 0))
	poly.commit(self, false)


func _setup_embers() -> void:
	_embers = CPUParticles3D.new()
	_embers.amount = 70
	_embers.lifetime = 4.5
	_embers.preprocess = 4.0
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(17, 0.1, 17)
	_embers.direction = Vector3.UP
	_embers.spread = 25.0
	_embers.gravity = Vector3(0, 0.6, 0)
	_embers.initial_velocity_min = 0.8
	_embers.initial_velocity_max = 2.4
	_embers.scale_amount_min = 0.4
	_embers.scale_amount_max = 1.2
	_embers.local_coords = false
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.07
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(2.2, 0.95, 0.25)
	mesh.material = material
	_embers.mesh = mesh
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.2, 1))
	curve.add_point(Vector2(1, 0))
	_embers.scale_amount_curve = curve
	add_child(_embers)


func _bird() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var poly := LowPoly.new(1)
	poly.rock(Vector3(0.16, 0.13, 0.42), Vector3.ZERO, Color(0.95, 0.95, 1.0), 0.0, 6)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.8, 0.03, 0.28), Vector3(side * 0.45, 0.07, 0), Color(0.85, 0.88, 1.0), Vector3(0, 0, side * 0.3))
	poly.commit(root, false)
	return root


# --- Brocken, Geysir, Ausbruch -------------------------------------------------------------------
# Alles aus denselben zwei Materialien wie die Blöcke, damit mitten im Spiel kein neuer Shader entsteht.

## Glutrisse auf einem Block, der gleich bricht. Entstehen beim ersten Mal und bleiben dann versteckt liegen.
func show_cracks(visual: Node3D, b: Dictionary, on: bool) -> void:
	var cracks := visual.get_node_or_null(^"Risse") as Node3D
	if cracks == null:
		if not on:
			return
		cracks = Node3D.new()
		cracks.name = "Risse"
		visual.add_child(cracks)
		var poly := LowPoly.new(int(b["pos"].x * 31.0) ^ int(b["pos"].z * 57.0))
		var rng := poly.rng
		var size: Vector2 = b["size"]
		for arm in 7: # von der Mitte zackig nach außen
			var turn := TAU * arm / 7.0 + rng.randf_range(-0.3, 0.3)
			var at := Vector2.ZERO
			for k in 5:
				var next := at + Vector2.from_angle(turn + rng.randf_range(-0.6, 0.6)) * minf(size.x, size.y) * 0.17
				if absf(next.x) > size.x / 2.0 - 0.05 or absf(next.y) > size.y / 2.0 - 0.05:
					break
				var middle := (at + next) / 2.0
				poly.block(Vector3(at.distance_to(next) + 0.04, 0.02, 0.1 - k * 0.012), Vector3(middle.x, 0.325, middle.y), Color(1.9, 0.6, 0.12),
						Vector3(0, -(next - at).angle(), 0), true)
				at = next
		poly.commit(cracks, false)
	cracks.visible = on


## Losgetretener Brocken im Flug
func boulder(at: Vector3) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.global_position = at
	var poly := LowPoly.new(randi())
	poly.rock(Vector3(0.75, 0.65, 0.7), Vector3.ZERO, Color(0.42, 0.33, 0.32), 0.3, 8)
	for i in 6:
		poly.rock(Vector3.ONE * 0.16, Vector3(cos(i * 2.4), sin(i * 1.7), sin(i * 2.4)).normalized() * 0.6, Color(1.9, 0.65, 0.15), 0.2, 5)
	poly.commit(node)
	return node


## Glühender Ring, wo gleich ein Brocken einschlägt
func marker(at: Vector3, radius: float) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.global_position = at + Vector3(0, 0.12, 0)
	var poly := LowPoly.new(5)
	const PARTS := 20
	for i in PARTS:
		var a := TAU * i / PARTS
		if i % 5 != 4:
			poly.block(Vector3(0.14, 0.06, TAU * radius / PARTS * 1.05), Vector3(cos(a) * radius, 0, sin(a) * radius), Color(1.0, 0.16, 0.08), Vector3(0, -a, 0), true)
	for turn: float in [PI / 4.0, -PI / 4.0]:
		poly.block(Vector3(0.9, 0.06, 0.16), Vector3.ZERO, Color(1.0, 0.16, 0.08), Vector3(0, turn, 0), true)
	poly.commit(node, false)
	return node


## Angekündigter Geysir: brodelnde Öffnung auf dem Block und eine Lichtsäule, die man von weitem sieht
func vent(at: Vector3, size: Vector2) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.global_position = at
	var poly := LowPoly.new(6)
	var radius := minf(size.x, size.y) * 0.42
	for i in 12:
		var a := TAU * i / 12.0
		poly.block(Vector3(0.12, 0.06, TAU * radius / 12.0), Vector3(cos(a) * radius, 0.06, sin(a) * radius), Color(1.0, 0.75, 0.2), Vector3(0, -a, 0), true)
	for k in 3: # Pfeile nach oben über der Mitte
		for side: float in [-1.0, 1.0]:
			for turn: float in [0.0, PI / 2.0]:
				var arm := Vector3(side * 0.22, 0, 0).rotated(Vector3.UP, turn)
				poly.block(Vector3(0.6, 0.13, 0.13), arm + Vector3(0, 2.6 + k * 0.55, 0), Color(1.0, 0.75, 0.2), Vector3(0, turn, -side * 0.75), true)
	poly.commit(node, false)
	var bubbles := _spray(26, 0.7, 3.0, 5.0, 14.0, false)
	bubbles.name = "Blasen"
	node.add_child(bubbles)
	bubbles.emitting = true
	return node


## Die Pfeile hüpfen immer schneller, je näher der Ausbruch ist
func simmer(node: Node3D, progress: float) -> void:
	var mesh := node.get_child(0) as Node3D
	if mesh:
		mesh.scale.y = 1.0 + 0.12 * sin(_time * lerpf(6.0, 24.0, progress))


## Ausbruch eines Geysirs: Säule aus Glut
func fountain(at: Vector3, height: float) -> void:
	var speed := sqrt(2.0 * 14.0 * (height + 1.0))
	var spray := _spray(60, 1.3, speed * 0.6, speed, 6.0, true)
	add_child(spray)
	spray.global_position = at
	spray.emitting = true
	var tween := create_tween()
	tween.tween_interval(2.0)
	tween.tween_callback(spray.queue_free)


func _spray(amount: int, lifetime: float, slow: float, fast: float, spread: float, once: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.one_shot = once
	p.explosiveness = 0.7 if once else 0.0
	p.amount = amount
	p.lifetime = lifetime
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = slow
	p.initial_velocity_max = fast
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0 if once else 2.6
	p.mesh = _embers.mesh
	p.scale_amount_curve = _embers.scale_amount_curve
	return p


## Der Vulkan bricht aus: Funkenregen und glühender Dunst bis zum Ende der Runde
func erupt() -> void:
	_erupting = true
	_embers.speed_scale = 2.2
	_embers.initial_velocity_max = 5.0
