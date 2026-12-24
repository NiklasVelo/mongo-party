extends Node3D
## Schüsse und Zone im Bild: Leuchtspur, Mündungsblitz, Einschlag, die rote Zonenwand und die Kugelkamera, die dem
## letzten Schuss eines Durchgangs folgt. Nur Optik; der dedizierte Server ruft hier nichts auf.

const Fx := preload("res://minigames/shared/fx.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Bau := preload("res://minigames/scharfschuetzen/sniper_bau.gd")

## So lange fliegt die Kugel im Schlussbild, danach steht die Kamera noch kurz beim Ziel. Zusammen kürzer als die
## Pause nach dem Durchgang (1 s Nachwirken + END_TIME).
const FLIGHT := 1.5
const LINGER := 0.7
## Körperteile, in denen die gezeigte Kugel enden darf, und wie tief darin sie steckt (m).
const BODY_PARTS: Array[String] = ["Model/Torso", "Model/Head", "Model/LegL/Mesh", "Model/LegR/Mesh"]
const HIT_DEPTH := 0.06
## Wege der Kamera neben der Kugel [Seite, Nähe], der erste mit freier Sicht gewinnt.
const LANES: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(1, 0.55), Vector2(-1, 0.55), Vector2(1, 0.25), Vector2(-1, 0.25)]

var _fx: Node3D
var _wall: MeshInstance3D
var _wall_mat: StandardMaterial3D
var _bullet: Node3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := -1.0
var _on_hit := Callable()
var _lane := LANES[0]
## Wie weit die Kamera gerade von der Kugel weg darf (0..1), kleiner vor einer Wand
var _reach := 1.0


static func make(game: Node3D) -> Node3D:
	var node: Node3D = new()
	node.name = "Effekte"
	game.add_child(node)
	return node


func _ready() -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(get_parent())
	_build_wall()
	_build_bullet()


# --- Schüsse ------------------------------------------------------------------------------------------

## Leuchtspur eines Schusses, verblasst schnell.
func tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var line := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, length)
	line.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.6, 2.2, 1.1, 0.9) # heller als 1: das Glow lässt die Spur leuchten
	line.material_override = mat
	add_child(line)
	line.add_to_group(&"leuchtspur")
	line.look_at_from_position((from + to) / 2.0, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tween := line.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(line.queue_free)


## Einschlag: Staub und Splitter an einer Wand, bei einem Treffer nichts (das zeigt die Figur selbst).
func impact(at: Vector3, victim: bool, reach: float) -> void:
	if victim or reach > 200.0:
		return
	_fx.dust(at, 0.45, Color(0.82, 0.78, 0.72))
	_fx.splinters(at, Color(0.55, 0.5, 0.45), 7, 0.5)


## Kurzer Mündungsblitz: helle Kugel und ein Licht, das sofort wieder ausgeht.
func muzzle(at: Vector3) -> void:
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.08
	sphere.height = 0.16
	flash.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(4.0, 3.0, 1.4)
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 3.0
	light.omni_range = 4.0
	flash.add_child(light)
	add_child(flash)
	flash.global_position = at
	var tween := flash.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.08)
	tween.parallel().tween_property(flash, "scale", Vector3.ONE * 0.2, 0.08)
	tween.tween_callback(flash.queue_free)


# --- Zone ----------------------------------------------------------------------------------------------

func show_zone(on: bool, center := Vector3.ZERO, radius := 1.0) -> void:
	_wall.visible = on
	if on:
		_wall.global_position = Vector3(center.x, 10.0, center.z)
		_wall.scale = Vector3(radius, 1.0, radius)
		_wall_mat.albedo_color = Color(1.0, 0.25, 0.15, 0.3 + 0.06 * (1.0 + sin(Time.get_ticks_msec() / 250.0)))


func _build_wall() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 20.0
	mesh.radial_segments = 64
	mesh.cap_top = false
	mesh.cap_bottom = false
	_wall_mat = StandardMaterial3D.new()
	_wall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall_mat.albedo_color = Color(1.0, 0.3, 0.2, 0.2)
	mesh.material = _wall_mat
	_wall = MeshInstance3D.new()
	_wall.mesh = mesh
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.position = Vector3(0, -50, 0) # erst unsichtbar, aber schon gerendert
	add_child(_wall)


# --- Kugelkamera ------------------------------------------------------------------------------------------

## Kugel aus Messing mit Leuchtspur, beim Laden gebaut (Spitze zeigt nach -z).
func _build_bullet() -> void:
	_bullet = Node3D.new()
	add_child(_bullet)
	var poly := LowPoly.new(9)
	var brass := Color(0.95, 0.66, 0.28)
	poly.cone(0.045, 0.045, 0.12, Vector3(0, 0, 0.1), brass, 12, Vector3(-PI / 2.0, 0, 0))
	poly.cone(0.045, 0.028, 0.06, Vector3(0, 0, -0.02), brass, 12, Vector3(-PI / 2.0, 0, 0))
	poly.cone(0.028, 0.0, 0.07, Vector3(0, 0, -0.08), brass.lightened(0.15), 12, Vector3(-PI / 2.0, 0, 0))
	poly.cone(0.0, 0.03, 1.4, Vector3(0, 0, 1.55), Color(1.0, 0.72, 0.35), 8, Vector3(-PI / 2.0, 0, 0))
	poly.commit(_bullet, false)
	for i in 3:
		var ring := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.09 + i * 0.035
		mesh.outer_radius = 0.1 + i * 0.037
		mesh.rings = 20
		mesh.ring_segments = 5
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1, 1, 1, 0.3 - i * 0.08)
		mesh.material = mat
		ring.mesh = mesh
		ring.position.z = 0.15 + i * 0.28
		ring.rotation.x = PI / 2.0
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bullet.add_child(ring)
	_bullet.position = Vector3(0, -60, 0)


## Der letzte Schuss noch einmal in Zeitlupe, bis in die stehende Figur; on_hit läuft beim Einschlag.
func follow_bullet(from: Vector3, to: Vector3, figure: Character, on_hit: Callable) -> void:
	_from = from
	_to = _into_body(figure, from, to)
	_flight = 0.0
	_on_hit = on_hit
	_lane = _free_lane()
	_reach = 1.0
	for line in get_children(): # die Spur wäre der Kugel voraus
		if line.is_in_group(&"leuchtspur"):
			line.queue_free()


func is_following() -> bool:
	return _flight >= 0.0


func stop_following() -> void:
	if _flight < 0.0:
		return
	_flight = -1.0
	_bullet.position = Vector3(0, -60, 0)
	if _on_hit.is_valid():
		_on_hit.call()
	_on_hit = Callable()


## Wer im Sprung getroffen wurde, fällt auf den Boden statt in der Luft zu liegen.
func drop(corpse: Node3D) -> void:
	var at := corpse.global_position
	var floor_hit := _ray(at + Vector3.UP * 0.3, at + Vector3.DOWN * 30.0, Bau.LEVEL)
	if floor_hit.is_empty():
		return
	var height: float = at.y - floor_hit["position"].y
	if height > 0.05:
		corpse.create_tween().tween_property(corpse, "global_position:y", floor_hit["position"].y, sqrt(2.0 * height / PlayerAvatar.GRAVITY)) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Endpunkt der gezeigten Kugel, immer im sichtbaren Körper. Die Trefferzone ist eine Kapsel und breiter als die Figur:
## Geht der Schuss am Körper vorbei, zählt die nächste Stelle darin, möglichst eine, die nicht hinter Deckung liegt.
func _into_body(figure: Character, from: Vector3, to: Vector3) -> Vector3:
	var way := (to - from).normalized()
	var best := to
	var nearest := INF
	for path in BODY_PARTS: # Schuss geht durch den Körper
		var part: MeshInstance3D = figure.get_node(path)
		var inverse := part.global_transform.affine_inverse()
		var entry: Variant = part.mesh.get_aabb().grow(-HIT_DEPTH).intersects_segment(inverse * from, inverse * (to + way * 1.5))
		if entry != null and from.distance_to(part.global_transform * (entry as Vector3)) < nearest:
			best = part.global_transform * (entry as Vector3)
			nearest = from.distance_to(best)
	if nearest < INF:
		return best
	for path in BODY_PARTS:
		var part: MeshInstance3D = figure.get_node(path)
		var box := part.mesh.get_aabb().grow(-HIT_DEPTH)
		var inverse := part.global_transform.affine_inverse()
		var spot := Vector3.ZERO
		var gap := INF
		for i in 31:
			var p := to + way * (i * 0.05)
			var inside := part.global_transform * (inverse * p).clamp(box.position, box.end)
			if inside.distance_to(p) < gap - 0.001:
				gap = inside.distance_to(p)
				spot = inside
		if not _ray(from, spot, Bau.LEVEL).is_empty():
			gap += 100.0
		if gap < nearest:
			nearest = gap
			best = spot
	return best


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


func _bullet_at(t: float) -> Vector3:
	return _from.lerp(_to, lerpf(t, t * t * (3.0 - 2.0 * t), 0.6))


## Platz der Kamera zum Zeitpunkt t (0..1): neben und hinter der Kugel, gegen Ende weiter weg.
func _eye_at(t: float, lane: Vector2) -> Vector3:
	var way := (_to - _from).normalized()
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.99 else Vector3.RIGHT
	var back := lerpf(0.55, minf(2.6, _from.distance_to(_to) * 0.3), smoothstep(0.55, 1.0, t))
	return _bullet_at(t) - way * back + (side * lane.x * lerpf(0.28, 0.5, t) + Vector3.UP * lerpf(0.1, 0.45, t)) * lane.y


## Weg, auf dem Wände und Mais Kugel und Ziel am seltensten verdecken.
func _free_lane() -> Vector2:
	var best := LANES[0]
	var fewest := INF
	for lane in LANES:
		var blocked := 0
		for i in 17:
			var t := i / 16.0
			var eye := _eye_at(t, lane)
			if not _ray(_bullet_at(t), eye, Bau.LEVEL | Bau.VEIL).is_empty():
				blocked += 1
			if t > 0.7 and not _ray(eye, _to, Bau.LEVEL | Bau.VEIL).is_empty():
				blocked += 3 # der Einschlag ist das Wichtigste
		if blocked < fewest:
			fewest = blocked
			best = lane
	return best


## Kamera ein Stück neben und hinter der Kugel; beim Einschlag bleibt sie zurück und sieht das Ziel fallen.
func bullet_view(delta: float) -> Transform3D:
	_flight += delta
	var t := clampf(_flight / FLIGHT, 0.0, 1.0)
	var way := (_to - _from).normalized()
	var at := _bullet_at(t)
	_bullet.look_at_from_position(at, at + way, Vector3.UP if absf(way.y) < 0.99 else Vector3.RIGHT)
	_bullet.rotate_object_local(Vector3.BACK, _flight * 24.0)
	var eye := _eye_at(t, _lane)
	# Bleibt doch eine Wand dazwischen: davor bleiben und danach langsam wieder zurück
	_reach = minf(1.0, _reach + delta * 1.5)
	var wall := _ray(at, eye, Bau.LEVEL | Bau.VEIL)
	if not wall.is_empty():
		_reach = minf(_reach, at.distance_to(wall["position"]) / at.distance_to(eye) * 0.85)
	eye = at.lerp(eye, _reach)
	if t >= 1.0:
		_bullet.position = Vector3(0, -60, 0)
		if _on_hit.is_valid():
			_on_hit.call()
			_on_hit = Callable()
	if _flight > FLIGHT + LINGER:
		_flight = -1.0
	return Transform3D(Basis.looking_at(at + way * 1.5 - eye, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT), eye)
