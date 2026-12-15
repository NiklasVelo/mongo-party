extends Node3D
## Mutation „Flak“ im Flieger: 8,8-cm-Flakgeschütze am Boden schießen auf die Flugzeuge.
##
## Der Server zielt (mit Vorhalt auf den Kurs des Ziels) und stellt den Zünder auf eine Flugzeit:
## Die Granate platzt dann an diesem Punkt, auch wenn er unter oder über dem Flugzeug liegt.
## Wer langsam und geradeaus fliegt, wird leichter erwischt. Schaden nach Abstand zur Sprengwolke
## (eher Störfeuer). Alle sehen Mündungsfeuer, die drehenden Rohre und die schwarzen Sprengwolken.
##
## Auf allen Rechnern gleich: Standorte (aus dem Gelände), Rohr-Drehung und Wolken kommen per
## _rpc_flak von flieger.gd. Nur der Server würfelt die Schüsse aus.

## Standorte (x, z), auf festem Boden außerhalb der Wahrzeichen
const SPOTS: Array[Vector2] = [Vector2(-150, 250), Vector2(250, -240), Vector2(-60, -380)]
## Zeit zwischen zwei Schüssen eines Geschützes (zufällig dazwischen)
const FIRE_MIN := 3.0
const FIRE_MAX := 4.5
## In den ersten Sekunden des Durchgangs schweigen die Geschütze
const QUIET_START := 6.0
const RANGE := 650.0
## Granate in m/s (langsamer als echt, damit Ausweichen geht; 30 % langsamer als früher 300)
const SHELL_SPEED := 210.0
## Streuung des Sprengpunkts: Grundwert plus Anteil des Flugtempos (m)
const SPREAD_BASE := 7.0
const SPREAD_PER_SPEED := 0.3
## Zünder-Fehler in der Höhe (m): platzt auch mal deutlich darunter oder darüber
const FUSE_ERROR := 16.0
## Schaden: höchstens DAMAGE direkt an der Wolke, linear weniger bis RADIUS
const DAMAGE := 21 # 50 % mehr als früher 14
const RADIUS := 24.0
## Feldgrau und dunkles Metall
const GRAY := Color(0.36, 0.38, 0.34)
const DARK := Color(0.18, 0.19, 0.18)

var guns: Array[Vector3] = []
var _cooldown: Array[float] = []
var _rng := RandomNumberGenerator.new()
## je Geschütz: [Drehteil (Gier), Rohr-Wiege (Neigung), Rohr]
var _parts: Array = []
var _flash_material: StandardMaterial3D
var _puff_material: StandardMaterial3D
var _flame_material: StandardMaterial3D


## terrain: Gelände (Höhen). visual: auch Modelle und Effekte bauen (nicht auf dem Server ohne Bild).
func setup(terrain: RefCounted, visual: bool, seed_value: int) -> void:
	_rng.seed = seed_value
	for spot in SPOTS:
		var p := spot
		# Nicht ins Wasser: an Land rücken
		for i in 20:
			if terrain.height(p.x, p.y) > 1.5:
				break
			p += Vector2(25, 0)
		guns.append(Vector3(p.x, terrain.height(p.x, p.y), p.y))
		_cooldown.append(QUIET_START + _rng.randf_range(0.0, FIRE_MAX))
	if visual:
		_build_materials()
		for pos in guns:
			_build_gun(pos)


func reset() -> void:
	for i in _cooldown.size():
		_cooldown[i] = QUIET_START + _rng.randf_range(0.0, FIRE_MAX)


## Nur Server: Geschütze laden nach und schießen. targets: [{ "pos", "vel" }] der lebenden
## Flugzeuge. Liefert die Schüsse: [Geschütz, Sprengpunkt, Flugzeit].
func server_tick(delta: float, targets: Array) -> Array:
	var shots := []
	for i in guns.size():
		_cooldown[i] -= delta
		if _cooldown[i] > 0.0:
			continue
		_cooldown[i] = _rng.randf_range(FIRE_MIN, FIRE_MAX)
		var gun := guns[i] + Vector3.UP * 3.0
		var in_range := targets.filter(func(t: Dictionary) -> bool:
			return (t["pos"] as Vector3).distance_to(gun) < RANGE)
		if in_range.is_empty():
			continue
		var target: Dictionary = in_range[_rng.randi() % in_range.size()]
		var vel: Vector3 = target["vel"]
		# Vorhalt: wo ist das Flugzeug, wenn die Granate ankommt? (zweimal verfeinert)
		var aim: Vector3 = target["pos"]
		var flight := 0.0
		for k in 3:
			flight = gun.distance_to(aim) / SHELL_SPEED
			aim = (target["pos"] as Vector3) + vel * flight
		var spread := SPREAD_BASE + vel.length() * SPREAD_PER_SPEED
		var miss := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).limit_length(1.0) * spread
		miss.y = _rng.randfn(0.0, FUSE_ERROR * 0.6)
		var burst := aim + miss
		burst.y = maxf(burst.y, guns[i].y + 25.0)
		shots.append([i, burst, gun.distance_to(burst) / SHELL_SPEED])
	return shots


## Schaden einer Sprengwolke in dieser Entfernung (0 = nichts).
static func damage_at(distance: float) -> int:
	if distance >= RADIUS:
		return 0
	return maxi(1, roundi(DAMAGE * (1.0 - distance / RADIUS)))


# --- Optik (alle Rechner mit Bild) -----------------------------------------------------

## Geschütz index schießt: Rohr dreht zum Ziel, Mündungsfeuer und Knall, nach flight Sekunden platzt
## die Granate bei burst.
func show_shot(index: int, burst: Vector3, flight: float) -> void:
	if _parts.is_empty() or index < 0 or index >= _parts.size():
		return
	var part: Array = _parts[index]
	var turret: Node3D = part[0]
	var cradle: Node3D = part[1]
	var barrel: Node3D = part[2]
	var to := burst - turret.global_position
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(turret, "rotation:y", turret.rotation.y + angle_difference(turret.rotation.y, yaw), 0.35)
	tween.parallel().tween_property(cradle, "rotation:x", pitch, 0.35)
	tween.tween_callback(func() -> void:
		var muzzle := barrel.global_position + (-barrel.global_basis.z) * 3.4
		_muzzle_flash(muzzle, -barrel.global_basis.z)
		Sfx.play_at("gewehr", muzzle, 4.0, 260.0, 0.08, 0.38)
		# Rückstoß
		var kick := create_tween()
		kick.tween_property(barrel, "position:z", 0.6, 0.05)
		kick.tween_property(barrel, "position:z", 0.0, 0.5))
	tween.tween_interval(maxf(0.05, flight - 0.35))
	tween.tween_callback(_burst.bind(burst))


func _burst(pos: Vector3) -> void:
	# Grelles Aufblitzen, dann eine dicke schwarze Wolke, die langsam zerfasert
	var flame := _particles(pos, 14, 0.35, _flame_material, 3.0, 6.0, 2.0, 3.5)
	flame.color_ramp = _ramp([Color(1.0, 0.95, 0.6), Color(1.0, 0.45, 0.1), Color(0.3, 0.2, 0.15, 0.0)], [0.0, 0.35, 1.0])
	var smoke := _particles(pos, 26, 5.0, _puff_material, 1.0, 4.5, 3.5, 7.0)
	smoke.explosiveness = 0.97
	smoke.damping_min = 1.5
	smoke.damping_max = 3.0
	smoke.gravity = Vector3(0.6, 0.25, 0.0) # leichter Wind
	smoke.color_ramp = _ramp([Color(0.08, 0.08, 0.08, 0.95), Color(0.14, 0.13, 0.12, 0.8), Color(0.2, 0.2, 0.2, 0.0)], [0.0, 0.5, 1.0])
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.omni_range = 45.0
	light.light_energy = 8.0
	add_child(light)
	light.global_position = pos
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.35)
	fade.tween_callback(light.queue_free)
	Sfx.play_at("explosion", pos, -2.0, 220.0, 0.15, 1.35)


func _muzzle_flash(pos: Vector3, dir: Vector3) -> void:
	var flash := _particles(pos, 12, 0.25, _flash_material, 6.0, 18.0, 1.5, 3.0)
	flash.direction = dir
	flash.spread = 18.0
	flash.color_ramp = _ramp([Color(1.0, 0.95, 0.7), Color(1.0, 0.5, 0.15), Color(0.2, 0.2, 0.2, 0.0)], [0.0, 0.4, 1.0])
	var smoke := _particles(pos, 10, 2.5, _puff_material, 2.0, 6.0, 2.0, 4.0)
	smoke.direction = dir
	smoke.spread = 25.0
	smoke.color_ramp = _ramp([Color(0.55, 0.53, 0.5, 0.7), Color(0.6, 0.6, 0.6, 0.0)], [0.0, 1.0])


func _particles(pos: Vector3, amount: int, lifetime: float, mat: Material, speed_min: float,
		speed_max: float, scale_min: float, scale_max: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed_min
	p.initial_velocity_max = speed_max
	p.gravity = Vector3.ZERO
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	mesh.material = mat
	p.mesh = mesh
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	add_child(p)
	p.global_position = pos
	p.emitting = true
	var tween := p.create_tween()
	tween.tween_interval(lifetime + 0.5)
	tween.tween_callback(p.queue_free)
	return p


static func _ramp(colors: Array, offsets: Array) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(offsets)
	return g


## Wie die Explosionen in flieger.gd: Billboard, Vertex-Farbe, weicher Kreis (in core/shader_warmup.gd vorgewärmt).
func _build_materials() -> void:
	for i in 3:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = Biplane.soft_circle()
		match i:
			0: _flash_material = mat
			1: _puff_material = mat
			2: _flame_material = mat


## 8,8-cm-Flak: Kreuzlafette mit Auslegern, Sockel, Schutzschild und langem Rohr.
func _build_gun(pos: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	var metal := _metal(GRAY)
	var dark := _metal(DARK)
	# Kreuzlafette: zwei gekreuzte Holme, an den Enden Stützteller
	for angle in [0.0, PI / 2.0]:
		var beam := _box(root, Vector3(9.0, 0.45, 0.6), Vector3(0, 0.35, 0), metal)
		beam.rotation.y = angle
		for side in [-1.0, 1.0]:
			var pad := _cylinder(root, 0.55, 0.15, Vector3(cos(angle) * side * 4.4, 0.08, -sin(angle) * side * 4.4), dark)
			pad.rotation = Vector3.ZERO
	# Sockel
	_cylinder(root, 0.75, 1.3, Vector3(0, 1.1, 0), metal)
	# Drehteil mit Schild und Rohr-Wiege
	var turret := Node3D.new()
	turret.position = Vector3(0, 1.8, 0)
	root.add_child(turret)
	_box(turret, Vector3(2.2, 0.35, 2.4), Vector3(0, 0, 0), metal)
	var shield := _box(turret, Vector3(2.6, 1.7, 0.12), Vector3(0, 0.9, -0.9), metal)
	shield.rotation.x = -0.15
	var cradle := Node3D.new()
	cradle.position = Vector3(0, 0.75, 0.1)
	turret.add_child(cradle)
	_box(cradle, Vector3(0.7, 0.6, 2.0), Vector3(0, 0, 0.3), dark)
	var barrel := Node3D.new()
	cradle.add_child(barrel)
	var tube := _cylinder(barrel, 0.14, 6.4, Vector3(0, 0, -2.6), metal)
	tube.rotation.x = PI / 2.0
	var brake := _cylinder(barrel, 0.22, 0.5, Vector3(0, 0, -5.8), dark)
	brake.rotation.x = PI / 2.0
	# Ausgleicher (die zwei Zylinder neben dem Rohr)
	for side in [-0.45, 0.45]:
		var spring := _cylinder(cradle, 0.13, 1.6, Vector3(side, 0.15, -0.3), dark)
		spring.rotation.x = PI / 2.0
	cradle.rotation.x = 0.7
	turret.rotation.y = _rng.randf_range(-PI, PI)
	_parts.append([turret, cradle, barrel])
	# Sandsackring
	for k in 10:
		var a := TAU * k / 10.0
		var bag := _box(root, Vector3(1.8, 0.8, 0.8), Vector3(cos(a) * 6.2, 0.4, sin(a) * 6.2),
				SurfaceMaterial.make(Color(0.6, 0.55, 0.4), SurfaceMaterial.Kind.DIRT))
		bag.rotation.y = -a + PI / 2.0


static func _metal(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.35
	mat.roughness = 0.6
	return mat


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
