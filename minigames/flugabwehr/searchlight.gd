extends Node3D
## Flakscheinwerfer 34 (150 cm) in Feuerstellung, Modell aus Code:
##   Unterbau: Kreuz aus vier Auslegern mit Stellspindeln, Drehsockel.
##   Drehgestell (Knoten turret): runde Bühne, Gabel mit zwei Armen und Zapfenlagern, Handräder für
##     Seite (hinten) und Höhe (rechter Arm), Bedienstand hinten.
##   Trommel (Knoten drum, neigt sich): Gehäuse mit Kühlrippen, Frontring mit Streifenglas,
##     gewölbte Rückseite mit Tür, Lüfterhaube oben, Tragegriffe, Kabelanschluss.
##   Licht: echtes SpotLight3D (beleuchtet die Flugzeuge) und der Lichtkegel (beam.gdshader),
##     dazu ein Blendfleck auf dem Glas, der nur von vorn grell ist.
## Daneben steht der Maschinensatz (Stromerzeuger) mit Kabel zur Lampe.

const Rules := preload("rules.gd")
const Flak38 := preload("flak38.gd")
const BeamShader := preload("beam.gdshader")

const DRUM_RADIUS := 0.95
const DRUM_LENGTH := 1.25

var turret: Node3D
var drum: Node3D
var operator_spot: Node3D
var light: SpotLight3D
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _glass_mat: StandardMaterial3D
var _glare: MeshInstance3D
var _glare_mat: StandardMaterial3D
var _wheels: Array[Node3D] = []
var _power := 0.0
var _on := false

static var _drum_paint: StandardMaterial3D


func build(generator_side: float) -> void:
	var gray := Flak38.mat("gray")
	var dark := Flak38.mat("dark")
	if _drum_paint == null:
		_drum_paint = StandardMaterial3D.new()
		_drum_paint.albedo_color = Color(0.3, 0.32, 0.28)
		_drum_paint.metallic = 0.5
		_drum_paint.roughness = 0.45
	# --- Unterbau ---
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.y = PI / 4.0 + k * PI / 2.0
		add_child(arm)
		_box(arm, Vector3(0.2, 0.16, 1.9), Vector3(0, 0.2, -1.0), gray)
		_cyl(arm, 0.22, 0.05, Vector3(0, 0.03, -1.9), dark)
		_cyl(arm, 0.04, 0.4, Vector3(0, 0.22, -1.9), dark)
	_cyl(self, 0.55, 0.32, Vector3(0, 0.3, 0), gray)
	_cyl(self, 0.62, 0.06, Vector3(0, 0.48, 0), dark)
	# --- Drehgestell ---
	turret = Node3D.new()
	turret.position = Vector3(0, 0.5, 0)
	add_child(turret)
	_cyl(turret, 1.05, 0.08, Vector3(0, 0.04, 0), gray)                                   # Bühne
	_box(turret, Vector3(1.2, 0.06, 0.9), Vector3(0, 0.05, 1.25), Flak38.mat("wood"))     # Trittbrett hinten
	var fork_top := Rules.LIGHT_PIVOT_HEIGHT - 0.5
	for side in [-1.0, 1.0]:
		var x: float = side * (DRUM_RADIUS + 0.16)
		_box(turret, Vector3(0.12, fork_top, 0.34), Vector3(x, fork_top / 2.0, 0), gray)   # Gabelarm
		_box(turret, Vector3(0.12, 0.3, 0.5), Vector3(x, 0.25, 0), gray)                    # Fuß des Arms
		_cyl_x(turret, 0.16, 0.18, Vector3(x, fork_top, 0), dark)                           # Zapfenlager
	# Handrad Seite (hinten an der Bühne), Handrad Höhe (rechter Arm)
	var side_wheel := _wheel(turret, 0.2, Vector3(-0.35, 0.95, 1.0), dark)
	_box(turret, Vector3(0.06, 0.85, 0.06), Vector3(-0.35, 0.5, 1.0), dark)
	_wheels.append(side_wheel)
	var up_wheel := _wheel(turret, 0.18, Vector3(DRUM_RADIUS + 0.3, fork_top - 0.45, 0.3), dark)
	up_wheel.rotation.y = PI / 2.0
	_wheels.append(up_wheel)
	# Bedienstand: hinter der Lampe auf dem Trittbrett
	operator_spot = Node3D.new()
	operator_spot.position = Vector3(0.15, 0.08, 1.45)
	turret.add_child(operator_spot)
	# --- Trommel ---
	drum = Node3D.new()
	drum.position = Vector3(0, fork_top, 0)
	turret.add_child(drum)
	_cyl_z(drum, DRUM_RADIUS, DRUM_LENGTH, Vector3(0, 0, 0.05), _drum_paint)
	for k in 5: # Kühlrippen
		_cyl_z(drum, DRUM_RADIUS + 0.025, 0.03, Vector3(0, 0, 0.45 - k * 0.11), dark)
	_cyl_z(drum, DRUM_RADIUS + 0.06, 0.12, Vector3(0, 0, -0.6), gray)                    # Frontring
	_cone_z(drum, DRUM_RADIUS, DRUM_RADIUS * 0.62, 0.38, Vector3(0, 0, 0.86), _drum_paint) # Rückwand
	_cyl_z(drum, DRUM_RADIUS * 0.62, 0.05, Vector3(0, 0, 1.07), dark)
	_box(drum, Vector3(0.5, 0.55, 0.04), Vector3(0.0, 0.0, 1.1), gray)                      # Tür
	_box(drum, Vector3(0.06, 0.12, 0.05), Vector3(0.2, 0.0, 1.14), dark)                    # Türgriff
	# Lüfterhaube und Abzug oben
	_box(drum, Vector3(0.42, 0.22, 0.5), Vector3(0, DRUM_RADIUS + 0.08, 0.3), gray)
	_cyl(drum, 0.11, 0.3, Vector3(0, DRUM_RADIUS + 0.3, 0.42), dark)
	_box(drum, Vector3(0.3, 0.04, 0.3), Vector3(0, DRUM_RADIUS + 0.46, 0.42), dark)         # Regenhut
	for side in [-1.0, 1.0]:
		_cyl_x(drum, 0.2, 0.12, Vector3(side * (DRUM_RADIUS + 0.05), 0, 0), gray)            # Zapfen
		_box(drum, Vector3(0.05, 0.05, 0.6), Vector3(side * 0.55, DRUM_RADIUS + 0.05, -0.1), dark) # Griff
	_cyl_z(drum, 0.07, 0.3, Vector3(0.45, -0.6, 0.85), Flak38.mat("rubber"))               # Kabelanschluss
	# Streifenglas: schmale Scheiben hinter senkrechten Stegen
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.12, 0.13, 0.15)
	_glass_mat.metallic = 0.2
	_glass_mat.roughness = 0.1
	_glass_mat.emission_enabled = true
	_glass_mat.emission = Color(0.85, 0.92, 1.0)
	_glass_mat.emission_energy_multiplier = 0.0
	var glass := _cyl_z(drum, DRUM_RADIUS - 0.02, 0.02, Vector3(0, 0, -0.64), _glass_mat)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 13:
		var x := -DRUM_RADIUS + (k + 0.5) * (2.0 * DRUM_RADIUS / 13.0)
		var h := 2.0 * sqrt(maxf(0.0, DRUM_RADIUS * DRUM_RADIUS - x * x))
		_box(drum, Vector3(0.018, h, 0.03), Vector3(x, 0, -0.66), dark)
	# Blendfleck: nur sichtbar, wenn man in die Lampe schaut
	_glare_mat = StandardMaterial3D.new()
	_glare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glare_mat.albedo_texture = _soft_circle()
	_glare_mat.albedo_color = Color(0, 0, 0, 0)
	_glare_mat.no_depth_test = false
	_glare = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(7.0, 7.0)
	_glare.mesh = quad
	_glare.material_override = _glare_mat
	_glare.position = Vector3(0, 0, -0.9)
	_glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drum.add_child(_glare)
	# Licht für die Flugzeuge: schmal, reicht weit, ohne Abfall mit dem Abstand
	light = SpotLight3D.new()
	light.position = Vector3(0, 0, -0.7)
	light.spot_range = Rules.BEAM_RANGE
	light.spot_angle = rad_to_deg(Rules.BEAM_HALF_ANGLE) * 1.35
	light.spot_attenuation = 0.0
	light.spot_angle_attenuation = 0.6
	light.light_color = Color(0.85, 0.92, 1.0)
	light.light_energy = 0.0
	light.shadow_enabled = false
	drum.add_child(light)
	# Lichtkegel
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = BeamShader
	_beam_mat.set_shader_parameter("beam_length", Rules.BEAM_RANGE)
	_beam_mat.set_shader_parameter("start_radius", Rules.BEAM_START_RADIUS)
	_beam_mat.set_shader_parameter("spread", tan(Rules.BEAM_HALF_ANGLE))
	_beam_mat.set_shader_parameter("intensity", 0.0)
	var cone := CylinderMesh.new()
	# Nur die Hülle: etwas größer als der Kegel und geschlossen, die Form rechnet der Shader
	cone.top_radius = (Rules.BEAM_START_RADIUS + Rules.BEAM_RANGE * tan(Rules.BEAM_HALF_ANGLE)) * 1.15 + 1.0
	cone.bottom_radius = Rules.BEAM_START_RADIUS * 1.3 + 0.3
	cone.height = Rules.BEAM_RANGE + 2.0
	cone.radial_segments = 24
	cone.rings = 1
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.extra_cull_margin = 50.0
	var holder := Node3D.new()
	holder.position = Vector3(0, 0, -0.66)
	holder.rotation.x = -PI / 2.0 # +Y des Kegels zeigt nach vorn (-Z)
	drum.add_child(holder)
	_beam.position = Vector3(0, Rules.BEAM_RANGE / 2.0 - 0.5, 0)
	holder.add_child(_beam)
	_build_generator(generator_side)


## Maschinensatz mit Kabel
func _build_generator(side: float) -> void:
	var gen := Node3D.new()
	gen.position = Vector3(side * 11.0, 0, 6.0)
	gen.rotation.y = side * 0.3
	add_child(gen)
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.26, 0.29, 0.22)
	green.roughness = 0.7
	_box(gen, Vector3(1.4, 1.1, 2.4), Vector3(0, 0.95, 0), green)          # Gehäuse
	_box(gen, Vector3(1.5, 0.1, 2.6), Vector3(0, 0.38, 0), Flak38.mat("dark")) # Rahmen
	for sx in [-0.6, 0.6]:
		for sz in [-0.8, 0.8]:
			var wheel := _cyl_x(gen, 0.34, 0.2, Vector3(sx * 1.2, 0.34, sz), Flak38.mat("rubber"))
			wheel.scale = Vector3.ONE
	_cyl(gen, 0.06, 0.8, Vector3(0.4, 1.8, 0.8), Flak38.mat("dark"))          # Auspuff
	for k in 6: # Lüftungsschlitze
		_box(gen, Vector3(0.02, 0.5, 0.08), Vector3(0.71, 1.0, -0.8 + k * 0.18), Flak38.mat("dark"))
	# Kabel in sanften Bögen über den Boden
	var cable_mat := Flak38.mat("rubber")
	var a := Vector3(0.45, 0.05, 0.9)
	var b := gen.position + Vector3(-side * 0.7, 0.05, 0.0)
	var prev := a
	for k in range(1, 13):
		var f := k / 12.0
		var p := a.lerp(b, f) + Vector3(sin(f * PI) * 1.5, 0, 0)
		var seg := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.035
		mesh.bottom_radius = 0.035
		mesh.height = prev.distance_to(p)
		mesh.radial_segments = 6
		seg.mesh = mesh
		seg.material_override = cable_mat
		add_child(seg)
		seg.position = (prev + p) / 2.0
		seg.basis = Basis.looking_at(p - prev, Vector3.UP) * Basis(Vector3.RIGHT, PI / 2.0)
		prev = p


func set_aim(yaw: float, pitch: float, yaw_speed: float, pitch_speed: float, delta: float) -> void:
	turret.rotation.y = yaw
	drum.rotation.x = pitch
	_wheels[0].rotation.z += yaw_speed * delta * 8.0
	_wheels[1].rotation.z += pitch_speed * delta * 10.0
	_beam_mat.set_shader_parameter("source_pos", drum.global_position + (-drum.global_basis.z) * 0.66)
	_beam_mat.set_shader_parameter("beam_dir", -drum.global_basis.z)


## Bogenlampe an (zündet mit kurzem Flackern) oder aus
func set_on(value: bool) -> void:
	_on = value


func is_on() -> bool:
	return _on


func _process(delta: float) -> void:
	_power = move_toward(_power, 1.0 if _on else 0.0, delta * (1.6 if _on else 4.0))
	var flicker := 1.0
	if _on and _power < 1.0:
		flicker = 0.6 + 0.4 * randf()
	else:
		flicker = 0.97 + 0.03 * sin(Time.get_ticks_msec() * 0.05)
	var p := _power * flicker
	_beam_mat.set_shader_parameter("intensity", p)
	light.light_energy = p * 14.0
	_glass_mat.emission_energy_multiplier = p * 6.0
	# Blendung: nur wer von vorn in die Lampe schaut
	var cam := get_viewport().get_camera_3d()
	var facing := 0.0
	if cam:
		var to_cam := (cam.global_position - drum.global_position).normalized()
		facing = clampf((to_cam.dot(-drum.global_basis.z) - 0.9) / 0.1, 0.0, 1.0)
	_glare_mat.albedo_color = Color(2.2, 2.3, 2.5, facing * p)


static func _soft_circle() -> Texture2D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.gradient = grad
	g.width = 64
	g.height = 64
	return g


# --- Bausteine --------------------------------------------------------------------------

func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cone(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 28
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	return _cone(parent, radius, radius, height, pos, material)


func _cyl_x(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, height, pos, material)
	mi.rotation.z = PI / 2.0
	return mi


func _cyl_z(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, height, pos, material)
	mi.rotation.x = PI / 2.0
	return mi


## Kegelstumpf entlang Z: front zeigt nach -Z
func _cone_z(parent: Node3D, front: float, back: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cone(parent, back, front, height, pos, material)
	mi.rotation.x = PI / 2.0
	return mi


func _wheel(parent: Node3D, radius: float, pos: Vector3, material: Material) -> Node3D:
	var w := Node3D.new()
	w.position = pos
	parent.add_child(w)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.014
	torus.outer_radius = radius + 0.014
	torus.rings = 24
	torus.ring_segments = 6
	rim.mesh = torus
	rim.material_override = material
	rim.rotation.x = PI / 2.0
	w.add_child(rim)
	for k in 3:
		var s := _box(w, Vector3(radius * 2.0, 0.02, 0.02), Vector3.ZERO, material)
		s.rotation.z = PI * k / 3.0
	var grip := _cyl_z(w, 0.018, 0.14, Vector3(radius * 0.8, 0, 0.07), Flak38.mat("wood"))
	grip.scale = Vector3.ONE
	return w
