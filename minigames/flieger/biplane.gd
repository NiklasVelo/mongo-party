class_name Biplane
extends Node3D
## Doppeldecker im Stil des 1. Weltkriegs, aus einfachen Formen gebaut.
## Vorne ist -Z, oben +Y. Im Cockpit sitzt die Figur des Spielers.
##
## Trefferzonen (StaticBody3D auf HITBOX_LAYER) tragen die Metadaten
## "plane_id" und "part" (engine, pilot, body, wing, tail).
##
## Welches Flugzeug man sieht, bestimmt die Kosmetik des Spielers am Platz "plane"
## (docs/kosmetik.md, „Flugzeuge für Flieger“). Nur Optik: Trefferzonen, MGs, Pilot, Rauch und
## Cockpit sind bei allen Modellen gleich, nur der Aufbau (_frame) und der Propeller wechseln.

const CharacterScene := preload("res://core/character/character.tscn")
const PropellerShader := preload("res://minigames/flieger/propeller.gdshader")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")

const HITBOX_LAYER := 4
## Augenhöhe des Piloten (für die Ego-Kamera)
const EYE := Vector3(0, 0.86, 0.35)
## Position der MG-Mündungen (links/rechts)
const MUZZLES: Array[Vector3] = [Vector3(-0.18, 0.56, -1.55), Vector3(0.18, 0.56, -1.55)]

const WOOD := Color(0.36, 0.25, 0.16)
const METAL := Color(0.35, 0.35, 0.38)
const DARK := Color(0.1, 0.1, 0.11)
const BRASS := Color(0.78, 0.6, 0.3)
## Propellerscheibe des Standard-Doppeldeckers; Flugzeug-Kosmetiks dürfen sie verschieben
## ("propeller": {"pos", "size"}), aber nur in diesem Rahmen
const PROP_POS := Vector3(0, 0, -2.66)
const PROP_SIZE := 2.7
const PROP_SIZE_RANGE := Vector2(1.4, 3.2)
const PROP_BOX := AABB(Vector3(-0.6, -0.6, -3.1), Vector3(1.2, 1.2, 1.0))

var plane_id := 0
var character: Character
## Kennung des gezeigten Flugzeugs ("" = Standard-Doppeldecker)
var model := ""
var _color := Color.WHITE
var _frame: Node3D # Aufbau aus der Kosmetik oder der Standard-Doppeldecker
var _prop: MeshInstance3D
var _prop_mat: ShaderMaterial
var _prop_phase := 0.0
var _smoke: CPUParticles3D
var _smoke_mat: StandardMaterial3D
var _damage_level := 0
var _speed_needle: Node3D
var _alt_needle: Node3D
var _speed_label: Label3D
var _alt_label: Label3D
var _engine: AudioStreamPlayer3D


## Modell bauen. color = Lackfarbe, peer_id = Spieler (für Figur, Name und sein Flugzeug;
## 0 = ohne Spieler, z. B. im Hauptmenü und in der Vorschau).
func build(peer_id: int, color: Color) -> void:
	plane_id = peer_id
	_color = color
	# Zwei MGs auf dem Rumpf (bei allen Modellen gleich: dort kommen die Kugeln heraus)
	for m in MUZZLES:
		_box(Vector3(0.12, 0.14, 0.85), Vector3(m.x, 0.53, -0.95), DARK)
		_cylinder(0.035, 0.035, 0.25, m + Vector3(0, 0, 0.1), DARK)
	# Propeller (Scheibe mit Shader)
	_prop = MeshInstance3D.new()
	_prop.mesh = QuadMesh.new()
	_prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_prop_mat = ShaderMaterial.new()
	_prop_mat.shader = PropellerShader
	_prop.material_override = _prop_mat
	add_child(_prop)
	set_cosmetics(NetworkManager.get_player_cosmetics(peer_id) if peer_id > 0 else {})
	# Pilot
	character = CharacterScene.instantiate()
	character.scale = Vector3.ONE * 0.6
	character.position = Vector3(0, 0.08, 0.35)
	character.anim = "sit"
	add_child(character)
	if peer_id > 0:
		character.setup_for_player(peer_id)
		NetworkManager.players_changed.connect(_on_players_changed)
	_build_smoke()
	_build_hitboxes()


func _on_players_changed() -> void:
	if NetworkManager.players.has(plane_id):
		set_cosmetics(NetworkManager.get_player_cosmetics(plane_id))


## Flugzeug aus der Kosmetik { Platz: Kennung } zeigen. Ohne Flugzeug, bei einer unbekannten
## Kennung (andere Version) oder Unsinn bleibt es beim Standard-Doppeldecker.
func set_cosmetics(ids: Dictionary) -> void:
	var id: String = CosmeticRegistry.sanitize(ids).get(Cosmetic.PLANE_SLOT, "")
	if _frame and id == model:
		return
	model = id
	if _frame:
		remove_child(_frame)
		_frame.queue_free()
	_frame = Node3D.new()
	_frame.name = "Frame"
	add_child(_frame)
	var prop_pos := PROP_POS
	var prop_size := PROP_SIZE
	if id == "":
		_build_standard()
	else:
		var cosmetic := CosmeticRegistry.get_cosmetic(id)
		_frame.add_child(CosmeticMesh.make_node({ Cosmetic.PLANE_SLOT: id }, _color))
		var raw_pos: Variant = cosmetic.propeller.get("pos")
		if raw_pos is Array and raw_pos.size() == 3 and (raw_pos as Array).all(func(v: Variant) -> bool: return v is float or v is int):
			prop_pos = Vector3(float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2])) \
					.clamp(PROP_BOX.position, PROP_BOX.end)
		var raw_size: Variant = cosmetic.propeller.get("size")
		if raw_size is float or raw_size is int:
			prop_size = clampf(float(raw_size), PROP_SIZE_RANGE.x, PROP_SIZE_RANGE.y)
	(_prop.mesh as QuadMesh).size = Vector2.ONE * prop_size
	_prop.position = prop_pos


## Der Standard-Doppeldecker in der Lackfarbe.
func _build_standard() -> void:
	var paint := _color
	var light := _color.lightened(0.25)
	# Rumpf (vorn dick, hinten schmal) und Motorhaube
	_box(Vector3(0.95, 0.95, 2.6), Vector3(0, 0, -0.55), paint, _frame)
	_box(Vector3(0.62, 0.62, 2.6), Vector3(0, 0.08, 1.95), paint, _frame)
	_cylinder(0.52, 0.48, 0.7, Vector3(0, 0, -2.15), METAL, _frame)
	_cylinder(0.12, 0.08, 0.25, Vector3(0, 0, -2.6), DARK, _frame) # Nabe
	_box(Vector3(0.62, 0.06, 0.9), Vector3(0, 0.48, 0.3), DARK, _frame) # Cockpit-Öffnung
	# Tragflächen, Streben
	_box(Vector3(8.0, 0.1, 1.3), Vector3(0, -0.45, -0.85), light, _frame)
	# Obere Fläche hoch und weit vorn, damit sie im Cockpit wenig verdeckt
	_box(Vector3(8.6, 0.1, 1.1), Vector3(0, 1.65, -1.6), light, _frame)
	for x in [-2.9, 2.9]:
		for z in [-1.6, -0.8]:
			_box(Vector3(0.07, 2.1, 0.07), Vector3(x, 0.6, z - 0.2), WOOD, _frame)
	for x in [-0.32, 0.32]:
		_box(Vector3(0.035, 1.18, 0.035), Vector3(x, 1.06, -1.7), WOOD, _frame)
	# Leitwerk
	_box(Vector3(2.6, 0.08, 0.85), Vector3(0, 0.1, 2.95), light, _frame)
	_box(Vector3(0.08, 1.05, 0.85), Vector3(0, 0.6, 3.0), paint, _frame)
	# Fahrwerk
	for x in [-0.55, 0.55]:
		_box(Vector3(0.06, 0.7, 0.06), Vector3(x, -0.75, -1.3), WOOD, _frame)
		var wheel := _cylinder(0.33, 0.33, 0.12, Vector3(x, -1.1, -1.3), DARK, _frame)
		wheel.rotation = Vector3(0, 0, PI / 2.0)


## Propeller drehen lassen (throttle 0..1).
func spin_propeller(delta: float, throttle: float) -> void:
	_prop_phase = fmod(_prop_phase + delta * lerpf(25.0, 60.0, throttle), TAU * 100.0)
	_prop_mat.set_shader_parameter("phase", _prop_phase)
	_prop_mat.set_shader_parameter("blur", lerpf(0.6, 1.0, throttle))
	if _engine:
		_engine.pitch_scale = lerpf(0.75, 1.25, throttle)


## Motorgeräusch (nur im Spiel; im Menü-Hintergrund fliegt der Doppeldecker stumm).
func add_engine_sound() -> void:
	_engine = Sfx.attach_loop("propeller", self, -8.0, 15.0)


## Rauch je nach Schaden: 0 keiner, 1 grau, 2 dicht und schwarz.
func set_damage_level(level: int) -> void:
	if level == _damage_level and level > 0:
		return # sonst setzt jeder Treffer den Rauch neu
	_damage_level = level
	if level == 0:
		# Alte Rauchpartikel liegen in Weltkoordinaten und würden sonst stehen bleiben
		_smoke.restart()
	_smoke.emitting = level > 0
	_smoke.amount = 24 if level == 1 else 60
	_smoke_mat.albedo_color = Color(0.7, 0.7, 0.72, 0.5) if level == 1 else Color(0.08, 0.08, 0.08, 0.75)


## Trefferzonen an/aus (z. B. nach dem Abschuss).
func set_hitboxes(active: bool) -> void:
	for child in get_children():
		if child is StaticBody3D:
			child.collision_layer = HITBOX_LAYER if active else 0


## Eigene Ansicht: Instrumentenbrett mit Geschwindigkeit und Höhe.
func add_cockpit() -> void:
	character.visible = false
	# Kleines Brett unten im Blickfeld, Instrumente davor (Pilot schaut nach -Z)
	var board := _box(Vector3(0.5, 0.2, 0.04), Vector3(0, 0.55, -0.22), WOOD)
	board.material_override = SurfaceMaterial.make(Color(0.5, 0.33, 0.19), SurfaceMaterial.Kind.WOOD)
	# Messingnieten in den Ecken
	for x in [-0.23, 0.23]:
		for y in [0.47, 0.63]:
			var rivet := _cylinder(0.008, 0.008, 0.01, Vector3(x, y, -0.198), BRASS)
			rivet.material_override = _brass()
	# Kleiner Kompass zwischen den Instrumenten
	var compass := _cylinder(0.022, 0.022, 0.03, Vector3(0, 0.6, -0.19), BRASS)
	compass.material_override = _brass()
	var card := _box(Vector3(0.004, 0.026, 0.004), Vector3(0, 0.6, -0.174), Color(0.95, 0.9, 0.75))
	card.material_override = _glow_paint()
	_speed_needle = _gauge(Vector3(-0.11, 0.58, -0.195), 0.055)
	_alt_needle = _gauge(Vector3(0.11, 0.58, -0.195), 0.045)
	_speed_label = _label3d(Vector3(-0.11, 0.498, -0.17), 8)
	_alt_label = _label3d(Vector3(0.11, 0.498, -0.17), 8)


## Instrumente stellen: Tempo in km/h (0..260), Höhe über Grund in m (0..400).
func update_gauges(speed_kmh: float, altitude: float) -> void:
	if _speed_needle == null:
		return
	_speed_needle.rotation.z = -lerpf(-2.3, 2.3, clampf(speed_kmh / 260.0, 0.0, 1.0))
	_alt_needle.rotation.z = -lerpf(-2.3, 2.3, clampf(altitude / 400.0, 0.0, 1.0))
	_speed_label.text = "%d km/h" % roundi(speed_kmh)
	_alt_label.text = "%d m" % roundi(altitude)


# --- Bausteine -------------------------------------------------------------------------

func _gauge(pos: Vector3, radius: float) -> Node3D:
	var face := _cylinder(radius, radius, 0.02, pos, Color(0.92, 0.9, 0.82))
	var rim := _cylinder(radius + 0.012, radius + 0.012, 0.015, pos + Vector3(0, 0, -0.008), DARK)
	rim.rotation.x = PI / 2.0
	# Messingring vorn und eine leicht spiegelnde Glasscheibe
	var bezel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.002
	torus.outer_radius = radius + 0.014
	torus.rings = 24
	torus.ring_segments = 6
	bezel.mesh = torus
	bezel.position = pos + Vector3(0, 0, 0.012)
	bezel.rotation.x = PI / 2.0
	bezel.material_override = _brass()
	add_child(bezel)
	var glass := _cylinder(radius, radius, 0.002, pos + Vector3(0, 0, 0.02), Color.WHITE)
	glass.rotation.x = PI / 2.0
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.85, 0.92, 1.0, 0.08)
	glass_mat.roughness = 0.05
	glass_mat.metallic_specular = 1.0
	glass_mat.rim_enabled = true
	glass_mat.rim = 0.6
	glass.material_override = glass_mat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.rotation.x = PI / 2.0
	for i in 9:
		var a := lerpf(-2.3, 2.3, i / 8.0)
		var tick := _box(Vector3(0.006, 0.018, 0.004), pos + Vector3(sin(a), cos(a), 0) * radius * 0.8 + Vector3(0, 0, 0.012), DARK)
		tick.rotation.z = -a
	var pivot := Node3D.new()
	pivot.position = pos + Vector3(0, 0, 0.014)
	add_child(pivot)
	var needle := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.008, radius * 0.85, 0.004)
	needle.mesh = mesh
	needle.position.y = radius * 0.4
	needle.material_override = _material(Color(0.8, 0.1, 0.1))
	pivot.add_child(needle)
	# Leuchtfarbe an der Zeigerspitze (alte Radium-Instrumente)
	var tip := MeshInstance3D.new()
	var tip_mesh := BoxMesh.new()
	tip_mesh.size = Vector3(0.01, radius * 0.18, 0.005)
	tip.mesh = tip_mesh
	tip.position.y = radius * 0.75
	tip.material_override = _glow_paint()
	pivot.add_child(tip)
	return pivot


func _label3d(pos: Vector3, size: int) -> Label3D:
	var label := Label3D.new()
	label.position = pos
	label.font_size = size * 4
	label.pixel_size = 0.0005
	label.modulate = Color(0.95, 0.9, 0.75)
	label.outline_size = 0
	add_child(label)
	return label


func _build_smoke() -> void:
	_smoke = CPUParticles3D.new()
	_smoke.position = Vector3(0, 0.3, -1.6)
	_smoke.local_coords = false
	_smoke.emitting = false
	_smoke.lifetime = 2.5
	_smoke.amount = 24
	_smoke.direction = Vector3(0, 1, 0)
	_smoke.spread = 25.0
	_smoke.gravity = Vector3(0, 1.5, 0)
	_smoke.initial_velocity_min = 0.5
	_smoke.initial_velocity_max = 1.5
	_smoke.scale_amount_min = 1.2
	_smoke.scale_amount_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.5))
	_smoke.scale_amount_curve = curve
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.2, 1.2)
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke_mat.albedo_texture = soft_circle()
	mesh.material = _smoke_mat
	_smoke.mesh = mesh
	add_child(_smoke)


## Weicher, runder Fleck (für Rauch und Feuer).
static func soft_circle() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


func _build_hitboxes() -> void:
	_hitbox("engine", Vector3(1.1, 1.1, 0.9), Vector3(0, 0, -2.2))
	_hitbox("pilot", Vector3(0.62, 0.7, 0.8), Vector3(0, 0.75, 0.3))
	_hitbox("body", Vector3(0.95, 0.95, 4.5), Vector3(0, 0, 0.6))
	_hitbox("wing", Vector3(8.0, 0.3, 1.3), Vector3(0, -0.45, -0.85))
	_hitbox("wing", Vector3(8.6, 0.3, 1.1), Vector3(0, 1.65, -1.6))
	_hitbox("tail", Vector3(2.6, 1.2, 0.9), Vector3(0, 0.4, 2.95))


func _hitbox(part: String, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = HITBOX_LAYER
	body.collision_mask = 0
	body.position = pos
	body.set_meta("plane_id", plane_id)
	body.set_meta("part", part)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(mesh, pos, color, parent)


func _cylinder(top: float, bottom: float, length: float, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = length
	mesh.radial_segments = 10
	mesh.rings = 1
	var instance := _mesh(mesh, pos, color, parent)
	instance.rotation.x = PI / 2.0 # entlang Z
	return instance


func _mesh(mesh: Mesh, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = _material(color)
	(parent if parent else self).add_child(instance)
	return instance


func _brass() -> StandardMaterial3D:
	var mat := _material(BRASS)
	mat.metallic = 0.85
	mat.roughness = 0.3
	return mat


## Schwach leuchtende Farbe (Leuchtziffern), hell genug fürs Glow.
func _glow_paint() -> StandardMaterial3D:
	var mat := _material(Color(0.85, 1.0, 0.75))
	mat.emission_enabled = true
	mat.emission = Color(0.7, 1.0, 0.6)
	mat.emission_energy_multiplier = 1.6
	return mat


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat
