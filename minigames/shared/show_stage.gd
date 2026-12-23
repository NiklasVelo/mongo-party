extends Node3D
## Showbühne: Samtvorhang, Dielenboden mit Goldkante, Traverse mit schwenkenden Lichtkegeln und ein
## Verfolger-Scheinwerfer. Nach minigames/lampenfieber/theater.gd, für jede Bühnenshow. Nur Optik.
##
##   const ShowStage := preload("res://minigames/shared/show_stage.gd")
##   _stage = ShowStage.new(); add_child(_stage)
##   _stage.build(Vector3(22, 9, 9), Color(0.1, 0.12, 0.4))   # Breite, Höhe, Tiefe; Samt
##   _stage.set_mood(Color.INDIAN_RED)                         # Lichtfarbe, wechselt weich
##   _stage.spot(figur.global_position)                        # Verfolger auf eine Stelle, spot_off() aus
##   _stage.blink()                                            # alle Lichter blitzen auf
##
## Der Ursprung liegt auf dem Boden in der Bühnenmitte, das Publikum sitzt bei +z. Auf dem dedizierten Server ist
## alles folgenlos. Kollision hat die Bühne keine.

const Velvet := preload("res://minigames/shared/velvet.gdshader")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const WARM := Color(1.0, 0.82, 0.5)
const RED_VELVET := Color(0.6, 0.05, 0.13)
const PLANKS := Color(0.5, 0.31, 0.18)

var _curtains: Array[ShaderMaterial] = []
var _beams: Array = [] # [Gelenk, Material, Grundneigung]
var _spot: Node3D
var _spot_material: ShaderMaterial
var _spot_light: SpotLight3D
var _spot_goal := Vector3.ZERO
var _spot_at := Vector3.ZERO
var _spot_on := false
var _spot_power := 0.0
var _size := Vector3(22, 9, 9)
var _color := WARM
var _goal := WARM
var _flash := 0.0
var _time := 0.0
var _built := false


func _ready() -> void:
	set_process(_built)


## size = Breite, Höhe, Tiefe. beams = Zahl der Lichtkegel (0 bis 6).
func build(size := Vector3(22, 9, 9), velvet := RED_VELVET, planks := PLANKS, beams := 4) -> void:
	if _built or NetworkManager.is_dedicated_server():
		return
	_built = true
	set_process(true)
	_size = size
	var back := -size.z / 2.0
	_curtain(Vector3(0, size.y / 2.0, back), Vector2(size.x + 2.0, size.y), velvet.darkened(0.2))
	for side: float in [-1.0, 1.0]: # Seitenflügel
		_curtain(Vector3(side * (size.x / 2.0 - 1.4), size.y / 2.0, back + size.z * 0.42), Vector2(4.4, size.y), velvet)
	_curtain(Vector3(0, size.y - 0.9, back + size.z * 0.5), Vector2(size.x + 2.0, 2.4), velvet, 1.6)
	# Dielen quer zur Rampe, davor die Goldkante
	var floor_poly := LowPoly.new(3)
	var count := maxi(4, roundi(size.x / 0.8))
	var wide := size.x / count
	for i in count:
		var tone := planks.darkened(0.2 * ((i * 7) % 3) / 2.0)
		floor_poly.block(Vector3(wide - 0.03, 0.2, size.z), Vector3((i + 0.5) * wide - size.x / 2.0, -0.1, 0), tone)
	floor_poly.commit(self, false, SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.WOOD, -10000.0, true))
	var trim := LowPoly.new(3)
	trim.block(Vector3(size.x, 0.26, 0.16), Vector3(0, -0.12, size.z / 2.0 + 0.08), Color(0.9, 0.64, 0.2))
	trim.block(Vector3(size.x, 1.4, 0.1), Vector3(0, -0.9, size.z / 2.0), planks.darkened(0.55))
	# Fußlichter an der Rampe
	var lamps := maxi(3, int(size.x / 2.2))
	for i in lamps:
		var x := ((i + 0.5) / lamps - 0.5) * size.x
		trim.block(Vector3(0.5, 0.16, 0.2), Vector3(x, 0.07, size.z / 2.0 + 0.04), Color(0.13, 0.12, 0.16))
		trim.block(Vector3(0.38, 0.1, 0.06), Vector3(x, 0.08, size.z / 2.0 - 0.08), LowPoly.LAMP_LIGHT, Vector3.ZERO, true)
	# Traverse
	var rig := Vector3(0, size.y - 1.5, back + size.z * 0.55)
	for y: float in [0.0, 0.35]:
		trim.block(Vector3(size.x - 2.0, 0.08, 0.08), rig + Vector3(0, y, 0), Color(0.16, 0.16, 0.2))
	for i in int(size.x - 2.0):
		trim.block(Vector3(0.05, 0.48, 0.05), rig + Vector3(i + 1.5 - size.x / 2.0, 0.18, 0), Color(0.16, 0.16, 0.2),
				Vector3(0, 0, 0.75 if i % 2 == 0 else -0.75))
	trim.commit(self, false)
	beams = clampi(beams, 0, 6)
	for i in beams:
		var x := ((i + 0.5) / beams - 0.5) * (size.x - 4.0)
		var lamp := _lamp(rig + Vector3(x, -0.1, 0), 1.6, rig.y + 0.4)
		_beams.append([lamp[0], lamp[1], -x * 0.055])
	var follow := _lamp(rig + Vector3(0, 0.1, 0.4), 1.0, 1.0)
	_spot = follow[0]
	_spot_material = follow[1]
	_spot.visible = false
	_spot_light = SpotLight3D.new()
	_spot_light.position = _spot.position
	_spot_light.spot_range = size.y + size.z
	_spot_light.spot_angle = 11.0
	_spot_light.spot_attenuation = 0.5
	_spot_light.light_energy = 0.0
	_spot_light.visible = false
	add_child(_spot_light)


## Farbe aller Lichter, wechselt weich.
func set_mood(color: Color) -> void:
	_goal = color


func blink() -> void:
	_flash = 1.0


## Verfolger auf eine Stelle (Weltkoordinaten, Füße der Figur). Darf jedes Bild gerufen werden.
func spot(target: Vector3) -> void:
	if not _built:
		return
	_spot_goal = to_local(target)
	if not _spot_on and _spot_power < 0.02:
		_spot_at = _spot_goal
	_spot_on = true


func spot_off() -> void:
	_spot_on = false


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	_color = _color.lerp(_goal, 1.0 - exp(-4.0 * delta))
	for curtain in _curtains:
		curtain.set_shader_parameter(&"glow", _color * (1.0 + _flash))
	for i in _beams.size():
		(_beams[i][0] as Node3D).rotation = Vector3(sin(_time * 0.45 + i * 2.1) * 0.08 - 0.05, 0,
				_beams[i][2] + sin(_time * 0.6 + i * 1.6) * 0.09)
		(_beams[i][1] as ShaderMaterial).set_shader_parameter(&"tint", _color)
		(_beams[i][1] as ShaderMaterial).set_shader_parameter(&"power", (0.2 + 0.3 * _flash) * (1.0 - 0.45 * _spot_power))
	_spot_power = move_toward(_spot_power, 1.0 if _spot_on else 0.0, delta * 3.0)
	var lit := _spot_power > 0.0
	_spot.visible = lit
	_spot_light.visible = lit
	if lit:
		_spot_at = _spot_at.lerp(_spot_goal, 1.0 - exp(-6.0 * delta))
		var way := _spot_at - _spot.position
		var side := way.cross(Vector3.FORWARD if absf(way.normalized().z) < 0.9 else Vector3.RIGHT).normalized()
		var down := way.normalized()
		var length := way.length() * 1.02
		_spot.basis = Basis(side, -down, side.cross(-down)) * Basis.from_scale(Vector3(1.25, length, 1.25))
		_spot_light.basis = Basis.looking_at(way, Vector3.RIGHT if absf(down.x) < 0.9 else Vector3.UP)
		_spot_material.set_shader_parameter(&"power", 0.42 * _spot_power)
		_spot_light.light_energy = 5.0 * _spot_power


func _curtain(at: Vector3, size: Vector2, velvet: Color, tight := 1.0) -> void:
	var plane := QuadMesh.new()
	plane.size = size
	var folds := size.x * 2.7 * tight
	plane.subdivide_width = int(folds * 1.6)
	var material := ShaderMaterial.new()
	material.shader = Velvet
	material.set_shader_parameter(&"folds", folds)
	material.set_shader_parameter(&"velvet", velvet)
	_curtains.append(material)
	_put(self, plane, at, material)


## Lampe mit Kegel nach unten: [Gelenk, Material des Kegels].
func _lamp(at: Vector3, radius: float, length: float) -> Array:
	var joint := Node3D.new()
	joint.position = at
	add_child(joint)
	if length > 1.0: # der Verfolger wird gestreckt, bei ihm sähe das Gehäuse verzerrt aus
		var can := LowPoly.new()
		can.cone(0.32, 0.2, 0.55, Vector3(0, -0.4, 0), Color(0.13, 0.13, 0.17), 8)
		can.commit(joint, false)
	var cone := CylinderMesh.new()
	cone.top_radius = radius * 0.14
	cone.bottom_radius = radius
	cone.height = length
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 20
	cone.rings = 1
	var light := ShaderMaterial.new()
	light.shader = Beam
	_put(joint, cone, Vector3(0, -length / 2.0, 0), light)
	return [joint, light]


func _put(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
