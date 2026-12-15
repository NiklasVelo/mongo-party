extends Node3D
## Feindflugzeug aus Code (kein Nachbau eines bestimmten Musters), Nase nach -Z.
##   Bomber: zweimotorig, verglaste Kanzel, Doppelleitwerk, MG-Kuppel oben.
##   Jäger: einmotorig, Tiefdecker mit Kabinenhaube.
## Nachtanstrich: fast schwarz und matt, damit man sie ohne Licht kaum sieht. Im Scheinwerferlicht leuchtet die Haut silbrig auf
## (Emission, beim Bau schon eingeschaltet, später ändert sich nur die Stärke).
## Auspuffflammen glimmen nur ganz schwach (ohne Glow), bei Schaden zieht es Rauch, beim Absturz brennt es.
## Wer an der Flak sitzt, sieht sie ohne Licht noch schlechter (set_flak_view).

const Rules := preload("rules.gd")

var kind := 0
var _skin: StandardMaterial3D
var _belly: StandardMaterial3D
var _glass: StandardMaterial3D
var _props: Array[Node3D] = []
var _exhausts: Array[MeshInstance3D] = []
var _flak_view := false
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _lit := 0.0
var _sound: AudioStreamPlayer3D
var _crashing := false

static var _exhaust_mat: StandardMaterial3D
static var _smoke_mat: StandardMaterial3D
static var _fire_mat: StandardMaterial3D


func build(p_kind: int) -> void:
	kind = p_kind
	_skin = _skin_material(Color(0.045, 0.048, 0.052))
	_belly = _skin_material(Color(0.015, 0.015, 0.018))
	_glass = _skin_material(Color(0.02, 0.025, 0.035))
	_glass.metallic = 0.3
	_glass.roughness = 0.35
	if _exhaust_mat == null:
		_exhaust_mat = StandardMaterial3D.new()
		_exhaust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_exhaust_mat.albedo_color = Color(0.55, 0.22, 0.07)
		_smoke_mat = _particle_material()
		_fire_mat = _particle_material()
	if kind == Rules.Kind.BOMBER:
		_build_bomber()
	else:
		_build_fighter()
	_smoke = _particles(_smoke_mat, 40, 3.0, Vector2(2.0, 5.0))
	_smoke.color_ramp = _ramp([Color(0.25, 0.25, 0.25, 0.7), Color(0.12, 0.12, 0.12, 0.0)])
	_fire = _particles(_fire_mat, 30, 0.7, Vector2(1.5, 3.5))
	_fire.color_ramp = _ramp([Color(2.5, 1.4, 0.4, 0.9), Color(1.2, 0.3, 0.05, 0.6), Color(0.1, 0.08, 0.06, 0.0)])
	if not NetworkManager.is_dedicated_server():
		_sound = Sfx.attach_loop("bomber" if kind == Rules.Kind.BOMBER else "jaeger", self,
				-4.0 if kind == Rules.Kind.BOMBER else -2.0, 140.0)
		if _sound:
			_sound.pitch_scale = randf_range(0.95, 1.05)
			_sound.max_distance = 1400.0


func _skin_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.1
	m.roughness = 0.8
	m.emission_enabled = true
	m.emission = Color(0.78, 0.84, 0.95)
	m.emission_energy_multiplier = 0.0
	return m


func _build_bomber() -> void:
	# Rumpf: vorn rund, hinten verjüngt
	_cyl_z(1.0, 0.95, 7.0, Vector3(0, 0, -1.0), _skin)
	_cyl_z(0.95, 0.3, 7.5, Vector3(0, 0.1, 6.2), _skin)
	_cyl_z(0.95, 0.95, 7.0, Vector3(0, -0.12, -1.0), _belly).scale = Vector3(0.95, 0.9, 1.0)
	var nose := _sphere(1.0, Vector3(0, 0, -4.5), _glass)
	nose.scale = Vector3(1, 1, 1.35)
	for k in 5: # Streben der Kanzel
		var strut := _box(Vector3(0.05, 0.05, 1.3), Vector3(0, 0, -4.7), _skin)
		strut.rotation.z = PI * k / 5.0
		strut.position = Vector3(cos(PI * k / 5.0) * 0.82, sin(PI * k / 5.0) * 0.82, -4.7)
	_sphere(0.45, Vector3(0, 1.0, 1.2), _glass)              # MG-Kuppel oben
	# Tragflächen: Mittelstück und verjüngte Außenflügel
	_box(Vector3(9.0, 0.42, 3.8), Vector3(0, -0.2, -0.6), _skin)
	_box(Vector3(9.0, 0.3, 3.8), Vector3(0, -0.45, -0.6), _belly)
	for side in [-1.0, 1.0]:
		var outer := _box(Vector3(8.2, 0.3, 2.6), Vector3(side * 8.5, -0.1, -0.3), _skin)
		outer.rotation.z = side * 0.05
		outer.rotation.y = side * -0.06
		var tip := _cyl_z(1.3, 1.3, 0.3, Vector3(side * 12.5, 0.1, -0.3), _skin)
		tip.scale = Vector3(1, 0.22, 1)
		tip.rotation = Vector3(0, 0, PI / 2.0)
		# Motorgondel mit Propeller und Auspuff
		var x: float = side * 4.6
		_cyl_z(0.75, 0.62, 4.4, Vector3(x, -0.2, -1.6), _skin)
		_cyl_z(0.62, 0.3, 1.6, Vector3(x, -0.25, 1.4), _belly)
		_cyl_z(0.4, 0.8, 0.6, Vector3(x, -0.2, -4.0), _belly)  # Motorhaube vorn
		_prop(Vector3(x, -0.2, -4.4), 1.8, 3)
		for ex in [-1.0, 1.0]:
			_exhaust(Vector3(x + ex * 0.72, -0.15, -2.6))
	# Leitwerk: Höhenflosse mit zwei Seitenflossen
	_box(Vector3(8.0, 0.22, 2.2), Vector3(0, 0.35, 8.8), _skin)
	for side in [-1.0, 1.0]:
		var fin := _box(Vector3(0.18, 2.8, 2.0), Vector3(side * 3.9, 1.2, 9.0), _skin)
		fin.rotation.x = 0.12


func _build_fighter() -> void:
	_cyl_z(0.62, 0.62, 4.0, Vector3(0, 0, -1.0), _skin)
	_cyl_z(0.62, 0.18, 4.6, Vector3(0, 0.08, 3.2), _skin)
	_cyl_z(0.4, 0.7, 1.0, Vector3(0, 0, -3.4), _belly)       # Motorhaube
	_prop(Vector3(0, 0, -4.0), 1.4, 3)
	var canopy := _sphere(0.45, Vector3(0, 0.55, 0.2), _glass)
	canopy.scale = Vector3(1.0, 0.9, 2.4)
	_box(Vector3(11.5, 0.25, 2.2), Vector3(0, -0.38, -0.6), _skin)
	_box(Vector3(11.0, 0.12, 2.0), Vector3(0, -0.52, -0.6), _belly)
	_box(Vector3(3.8, 0.14, 1.2), Vector3(0, 0.2, 5.0), _skin)
	var fin := _box(Vector3(0.12, 1.6, 1.4), Vector3(0, 0.9, 5.1), _skin)
	fin.rotation.x = 0.25
	for side in [-1.0, 1.0]:
		_exhaust(Vector3(side * 0.6, 0.05, -2.4))


## Wie hell der Scheinwerfer das Flugzeug gerade anstrahlt (0..1)
func set_lit(amount: float, delta: float) -> void:
	_lit = move_toward(_lit, amount, delta * 5.0)
	var e := _lit * 1.5
	_skin.emission_energy_multiplier = e
	_belly.emission_energy_multiplier = e * 0.8
	_glass.emission_energy_multiplier = e * 1.4


func get_lit() -> float:
	return _lit


## Sicht von der Flak: ohne Licht noch dunkler, ohne Glanz und ohne Auspuffglimmen, also kaum mehr
## als ein schwarzer Fleck vor dem Himmel. Nur Werte ändern, die Material-Features bleiben gleich.
func set_flak_view(value: bool) -> void:
	if value == _flak_view:
		return
	_flak_view = value
	_skin.albedo_color = Color(0.012, 0.013, 0.015) if value else Color(0.045, 0.048, 0.052)
	_belly.albedo_color = Color(0.006, 0.006, 0.008) if value else Color(0.015, 0.015, 0.018)
	_glass.albedo_color = Color(0.008, 0.01, 0.014) if value else Color(0.02, 0.025, 0.035)
	for m: StandardMaterial3D in [_skin, _belly, _glass]:
		m.metallic_specular = 0.05 if value else 0.5
	for e in _exhausts:
		e.visible = not value


func set_damage(hp: int, max_hp: int) -> void:
	_smoke.emitting = hp <= max_hp / 2


func set_crashing(value: bool) -> void:
	if value == _crashing:
		return
	_crashing = value
	_fire.emitting = value
	_smoke.emitting = value or _smoke.emitting
	if value and _sound:
		_sound.pitch_scale *= 1.25


func _process(delta: float) -> void:
	if not visible:
		return
	for p in _props:
		p.rotation.z += delta * 40.0


# --- Bausteine --------------------------------------------------------------------------

func _prop(pos: Vector3, radius: float, blades: int) -> void:
	var hub := Node3D.new()
	hub.position = pos
	add_child(hub)
	_props.append(hub)
	var spinner := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.28
	cone.height = 0.5
	spinner.mesh = cone
	spinner.material_override = _belly
	spinner.rotation.x = -PI / 2.0
	hub.add_child(spinner)
	for k in blades:
		var blade := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.16, radius, 0.04)
		blade.mesh = mesh
		blade.material_override = _belly
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / blades
		hub.add_child(arm)
		blade.position = Vector3(0, radius / 2.0, 0)
		blade.rotation.y = 0.35
		arm.add_child(blade)


func _exhaust(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, 0.5)
	mi.mesh = mesh
	mi.material_override = _exhaust_mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_exhausts.append(mi)


func _particles(material: Material, amount: int, lifetime: float, size: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 0, 1)
	p.spread = 20.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, 0.8, 0)
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = material
	p.mesh = quad
	p.position = Vector3(0, 0, 2.0)
	p.visibility_aabb = AABB(Vector3(-200, -300, -200), Vector3(400, 400, 400))
	add_child(p)
	return p


static func _particle_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	g.gradient = grad
	m.albedo_texture = g
	return m


static func _ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	var offsets := PackedFloat32Array()
	for k in colors.size():
		offsets.append(float(k) / (colors.size() - 1))
	g.offsets = offsets
	return g


func _box(size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	add_child(mi)
	return mi


## Kegelstumpf entlang Z: front (vorn, -Z) und back
func _cyl_z(front: float, back: float, length: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = back
	mesh.bottom_radius = front
	mesh.height = length
	mesh.radial_segments = 14
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation.x = PI / 2.0
	add_child(mi)
	return mi


func _sphere(radius: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	add_child(mi)
	return mi
