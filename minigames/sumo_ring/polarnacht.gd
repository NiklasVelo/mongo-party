extends Node3D
## Kulisse des Sumo-Rings: Polarnacht mit Nordlicht, Eisbergen, Laternenbojen und Pinguinen, die auf Schollen
## zuschauen und jubeln. Ab und zu taucht ein Wal auf. Nur Optik, feste Saat, auf dem dedizierten Server ohne
## Wirkung. Alles steht außerhalb der Scholle (Radius radius + 5), damit der Rand klar zu sehen bleibt.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const PenguinShader := preload("res://minigames/sumo_ring/pinguin.gdshader")
const AuroraShader := preload("res://minigames/sumo_ring/nordlicht.gdshader")

const WATER := -0.45
const SNOW := Color(0.86, 0.92, 1.0)
const ICE := Color(0.5, 0.7, 0.86)
const LANTERNS: Array[Color] = [Color(1.0, 0.62, 0.25), Color(1.0, 0.4, 0.45), Color(1.0, 0.82, 0.4)]

var _penguins := ShaderMaterial.new()
var _cheer := 0.0
var _buoys: Array = [] # [Knoten, Versatz]
var _whale: Node3D
var _time := 0.0


func _ready() -> void:
	set_process(_whale != null)


func build(radius: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_sky()
	_bergs()
	_stands(radius)
	_lanterns(radius)
	_camp(radius)
	_build_whale()
	set_process(true)


## Pinguine hüpfen für einige Sekunden (jemand fliegt ins Wasser, Durchgang gewonnen).
func cheer(seconds: float) -> void:
	_cheer = maxf(_cheer, seconds)


func _process(delta: float) -> void:
	_time += delta
	_cheer = maxf(0.0, _cheer - delta)
	_penguins.set_shader_parameter(&"cheer", clampf(_cheer, 0.12, 1.0))
	for buoy: Array in _buoys:
		var node: Node3D = buoy[0]
		node.position.y = WATER + sin(_time * 1.3 + buoy[1]) * 0.1
		node.rotation = Vector3(sin(_time * 1.1 + buoy[1]) * 0.05, 0, cos(_time * 0.9 + buoy[1]) * 0.05)
	# Wal: alle 16 s einmal auf- und abtauchen
	var dive := fposmod(_time, 16.0) / 5.0
	_whale.visible = dive < 1.0
	_whale.position.y = WATER - 7.0 + sin(minf(dive, 1.0) * PI) * 7.5
	_whale.rotation.x = lerpf(-0.7, 0.9, minf(dive, 1.0))


func _sky() -> void:
	var stars := LowPoly.new(1)
	for i in 150:
		var way := Vector3(stars.rng.randfn(), absf(stars.rng.randfn()) * 0.6 + 0.12, stars.rng.randfn()).normalized()
		stars.block(Vector3.ONE * stars.rng.randf_range(0.25, 0.7), way * 230.0, Color(0.8, 0.88, 1.0).darkened(stars.rng.randf() * 0.4),
				Vector3(1, 1, 0), true)
	var moon := Vector3(-0.5, 0.42, -0.8).normalized() * 220.0
	stars.rock(Vector3.ONE * 11.0, moon, Color.WHITE, 0.0, 12)
	var night := StandardMaterial3D.new()
	night.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	night.albedo_color = Color(1.0, 0.98, 0.9)
	night.disable_fog = true
	stars.commit(self, false, night)
	for i in 3: # Nordlicht: gewellte Bänder, der Shader macht die Schleier
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		const STEPS := 48
		for s in STEPS + 1:
			var f := float(s) / STEPS
			var a := lerpf(-1.5, 1.5, f) + i * 2.1
			var away := 150.0 + sin(f * 9.0 + i * 2.0) * 16.0
			for up: float in [0.0, 1.0]:
				strip.set_uv(Vector2(f, up))
				strip.add_vertex(Vector3(sin(a) * away, 24.0 + i * 7.0 + up * 62.0, -cos(a) * away))
		var veil := ShaderMaterial.new()
		veil.shader = AuroraShader
		veil.set_shader_parameter(&"shift", i * 3.7)
		veil.set_shader_parameter(&"low", [Color(0.15, 0.95, 0.55), Color(0.2, 0.85, 0.8), Color(0.3, 0.9, 0.45)][i])
		veil.set_shader_parameter(&"high", [Color(0.45, 0.25, 0.95), Color(0.75, 0.25, 0.8), Color(0.25, 0.4, 1.0)][i])
		_put(strip.commit(), Vector3.ZERO, veil)


func _bergs() -> void:
	var poly := LowPoly.new(2207)
	var rng := poly.rng
	for i in 18:
		var a := TAU * i / 18.0 + rng.randf_range(-0.12, 0.12)
		var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(62.0, 98.0) + Vector3(0, WATER - 1.0, 0)
		var wide := rng.randf_range(7.0, 13.0)
		var tall := rng.randf_range(9.0, 26.0)
		poly.cone(wide * 1.25, wide * 0.95, 2.2, at, ICE.darkened(0.15), 7, Vector3(0, a, 0))
		for k in 3:
			var turn := a + k * 2.1
			poly.cone(wide * (0.8 - k * 0.14), wide * rng.randf_range(0.0, 0.25), tall * (1.0 - k * 0.28),
					at + Vector3(cos(turn), 0, sin(turn)) * wide * 0.4 * float(k > 0) + Vector3(0, 1.6, 0), ICE.lightened(0.1 * k), 6, Vector3(0, turn, 0))
			poly.cone(wide * (0.42 - k * 0.07), 0.0, tall * (0.52 - k * 0.14),
					at + Vector3(cos(turn), 0, sin(turn)) * wide * 0.4 * float(k > 0) + Vector3(0, 1.8 + tall * (0.5 - k * 0.14), 0), SNOW, 6, Vector3(0, turn, 0))
	poly.commit(self, false)


## Schollen ringsum, darauf Pinguine mit Blick zur Mitte.
func _stands(radius: float) -> void:
	var floes := LowPoly.new(12)
	var rng := floes.rng
	var spots: Array[Transform3D] = []
	const FLOES := 13
	for i in FLOES:
		var a := TAU * i / FLOES
		var turn := Basis(Vector3.UP, -a + PI / 2.0) # +z zeigt nach außen
		var middle := Vector3(cos(a), 0, sin(a)) * (radius + 10.5)
		var wide := TAU * (radius + 9.0) / FLOES * 0.42
		floes.cone(wide * 1.02, wide, 0.7, middle + Vector3(0, WATER - 0.25, 0), ICE.lightened(0.12), 8, Vector3(0, -a, 0))
		floes.cone(wide * 0.98, wide * 0.94, 0.14, middle + Vector3(0, WATER + 0.45, 0), SNOW, 8, Vector3(0, -a, 0))
		floes.rock(Vector3(wide * 0.9, 1.5, 1.3), middle + turn * Vector3(0, WATER + 0.7, wide * 0.55), SNOW.darkened(0.08), 0.14, 8)
		if i % 4 == 1:
			continue # hier stehen Zelte und Iglus
		for row in 2:
			var count := 4 + row
			for k in count:
				var x := (k - (count - 1) / 2.0) * wide * 0.36 + rng.randf_range(-0.15, 0.15)
				var at := middle + turn * Vector3(x, WATER + (0.6 if row == 0 else 1.75), -wide * 0.38 + row * wide * 0.85)
				spots.append(Transform3D(Basis(Vector3.UP, -a + PI / 2.0 + rng.randf_range(-0.25, 0.25)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25)), at))
	floes.commit(self, false)
	var bird := LowPoly.new(5)
	_penguin(bird)
	var model := bird.commit(self, false)
	_penguins.shader = PenguinShader
	var flock := MultiMesh.new()
	flock.transform_format = MultiMesh.TRANSFORM_3D
	flock.use_colors = true
	flock.use_custom_data = true
	flock.mesh = model.mesh
	model.queue_free()
	flock.instance_count = spots.size()
	for i in spots.size():
		flock.set_instance_transform(i, spots[i])
		flock.set_instance_color(i, Color.WHITE)
		flock.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = flock
	node.material_override = _penguins
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Pinguin mit Schal, 1,3 m hoch, schaut nach -z. Die Schalfarbe tauscht der Shader je Vogel (reines Rot).
func _penguin(poly: LowPoly) -> void:
	var coat := Color(0.2, 0.25, 0.4)
	var belly := Color(0.96, 0.96, 0.98)
	var beak := Color(1.0, 0.62, 0.15)
	poly.cone(0.36, 0.3, 0.75, Vector3(0, 0.08, 0), coat, 8)
	poly.cone(0.3, 0.2, 0.16, Vector3(0, 0.83, 0), coat, 8)
	poly.rock(Vector3(0.27, 0.27, 0.26), Vector3(0, 1.12, 0), coat, 0.0, 8)
	poly.rock(Vector3(0.28, 0.4, 0.2), Vector3(0, 0.44, -0.25), belly, 0.0, 8)
	poly.rock(Vector3(0.2, 0.17, 0.12), Vector3(0, 1.1, -0.2), belly, 0.0, 6)
	poly.cone(0.37, 0.33, 0.17, Vector3(0, 0.8, 0), Color(1, 0, 0), 8)
	poly.block(Vector3(0.12, 0.34, 0.06), Vector3(0.16, 0.7, -0.42), Color(1, 0, 0))
	poly.cone(0.07, 0.0, 0.22, Vector3(0, 1.08, -0.27), beak, 4, Vector3(-PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.07, 0.07, 0.05), Vector3(side * 0.1, 1.17, -0.27), Color(0.03, 0.03, 0.06))
		poly.block(Vector3(0.07, 0.52, 0.24), Vector3(side * 0.38, 0.55, 0), coat.lightened(0.06), Vector3(0, 0, side * 0.25))
		poly.block(Vector3(0.2, 0.08, 0.32), Vector3(side * 0.16, 0.04, -0.1), beak)


## Laternenbojen im Wasser, zwischen Ring und Schollen.
func _lanterns(radius: float) -> void:
	const COUNT := 12
	for i in COUNT:
		var a := TAU * (i + 0.5) / COUNT
		var poly := LowPoly.new(40 + i)
		var tone := LANTERNS[i % LANTERNS.size()]
		poly.cone(0.5, 0.42, 0.4, Vector3(0, -0.15, 0), Color(0.75, 0.2, 0.22), 8)
		poly.cone(0.44, 0.44, 0.12, Vector3(0, 0.05, 0), Color.WHITE, 8)
		poly.cone(0.05, 0.05, 1.1, Vector3(0, 0.2, 0), Color(0.2, 0.18, 0.24), 5)
		poly.block(Vector3(0.36, 0.44, 0.36), Vector3(0, 1.45, 0), tone, Vector3(0, a, 0), true)
		poly.cone(0.36, 0.0, 0.26, Vector3(0, 1.67, 0), Color(0.2, 0.18, 0.24), 4)
		var node := poly.commit(self, false)
		node.position = Vector3(cos(a), 0, sin(a)) * (radius + 5.2)
		_buoys.append([node, i * 1.7])
		if i % 3 == 0: # echte Lichter nur an vier Stellen
			var light := OmniLight3D.new()
			light.light_color = tone
			light.light_energy = 1.6
			light.omni_range = 9.0
			light.position.y = 1.6
			node.add_child(light)


## Iglus, Fahnen und ein Forschungsschiff mit hellen Fenstern.
func _camp(radius: float) -> void:
	var poly := LowPoly.new(77)
	for i: int in [1, 5, 9]:
		var a := TAU * i / 13.0
		var turn := Basis(Vector3.UP, -a + PI / 2.0)
		var at := Vector3(cos(a), 0, sin(a)) * (radius + 10.5) + Vector3(0, WATER + 0.55, 0)
		poly.rock(Vector3(1.7, 1.6, 1.7), at, SNOW, 0.02, 10)
		poly.box(Vector3(1.0, 1.0, 1.0), Transform3D(turn, at + turn * Vector3(0, 0.45, -1.5)), SNOW.darkened(0.07))
		poly.box(Vector3(0.62, 0.72, 0.1), Transform3D(turn, at + turn * Vector3(0, 0.36, -2.0)), Color(1.0, 0.7, 0.32), true)
		for side: float in [-1.0, 1.0]:
			var mast := at + turn * Vector3(side * 2.2, 0, -0.6)
			poly.cone(0.06, 0.05, 3.2, mast, Color(0.4, 0.3, 0.26), 5)
			poly.box(Vector3(0.9, 0.6, 0.05), Transform3D(turn, mast + turn * Vector3(side * 0.48, 2.85, 0)), LANTERNS[i % 3])
			poly.box(Vector3(0.9, 0.16, 0.06), Transform3D(turn, mast + turn * Vector3(side * 0.48, 2.85, 0)), Color.WHITE)
	# Schiff
	var ship := Transform3D(Basis(Vector3.UP, 0.5), Vector3(26, WATER, -(radius + 34.0)))
	var put := func(size: Vector3, pos: Vector3, color: Color, glow := false) -> void: poly.box(size, ship.translated_local(pos), color, glow)
	put.call(Vector3(24, 3.4, 6.4), Vector3(0, 1.4, 0), Color(0.72, 0.2, 0.18))
	put.call(Vector3(5, 2.6, 4.6), Vector3(13.5, 1.9, 0), Color(0.66, 0.18, 0.16))
	put.call(Vector3(24.2, 0.5, 6.6), Vector3(0, 3.2, 0), SNOW)
	put.call(Vector3(9, 3.2, 5.2), Vector3(-5, 5.0, 0), Color(0.92, 0.93, 0.95))
	put.call(Vector3(6, 2.4, 4.4), Vector3(-4.4, 7.8, 0), Color(0.92, 0.93, 0.95))
	put.call(Vector3(1.8, 2.6, 1.8), Vector3(-8, 9.4, 0), Color(0.95, 0.6, 0.2))
	put.call(Vector3(0.3, 8.0, 0.3), Vector3(5, 7.2, 0), Color(0.9, 0.9, 0.9))
	for z: float in [-1.0, 1.0]:
		for k in 5:
			put.call(Vector3(0.8, 0.8, 0.12), Vector3(-8.4 + k * 1.7, 5.3, z * 2.62), Color(1.0, 0.8, 0.42), true)
		put.call(Vector3(5.0, 0.9, 0.12), Vector3(-4.4, 8.1, z * 2.22), Color(1.0, 0.86, 0.55), true)
	for k in 9:
		put.call(Vector3(0.22, 0.22, 0.22), Vector3(-3.5 + k * 1.05 - 4.5 + 4.0, 10.6 - absf(k - 4.0) * 0.12, 0), LANTERNS[k % 3], true)
	poly.commit(self, false)


func _build_whale() -> void:
	var poly := LowPoly.new(8)
	var skin := Color(0.2, 0.3, 0.44)
	poly.rock(Vector3(2.6, 2.3, 6.5), Vector3.ZERO, skin, 0.05, 9)
	poly.rock(Vector3(2.2, 1.6, 5.4), Vector3(0, -0.9, -0.6), Color(0.78, 0.84, 0.9), 0.05, 9)
	poly.cone(1.5, 0.3, 5.5, Vector3(0, 0, 4.6), skin, 7, Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(2.9, 0.26, 1.5), Vector3(side * 1.5, 0.1, 10.2), skin, Vector3(0, side * 0.45, side * 0.15))
		poly.block(Vector3(2.6, 0.24, 1.3), Vector3(side * 3.0, -1.0, -1.6), skin.darkened(0.1), Vector3(0, side * 0.5, side * -0.4))
		poly.block(Vector3(0.2, 0.3, 0.3), Vector3(side * 2.2, 0.2, -4.0), Color(0.03, 0.03, 0.06))
	_whale = poly.commit(self, false)
	_whale.position = Vector3(-34, WATER - 7.0, -38)
	_whale.rotation.y = 1.1


func _put(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
