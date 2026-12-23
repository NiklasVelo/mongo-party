extends Node3D
## Ankündigung des Laternenstrahls (nur Bild und Ton, auf jedem Rechner gleich aus den Daten des Servers):
## Die Laterne des Monsters glüht auf, eine dünne Linie zeigt den Weg durch die Luft, und am Boden liegt ein
## roter Streifen, wo der Strahl Leute und Panzer trifft. Der helle Kern des Streifens wächst, bis geschossen wird.
## Zielt der Strahl in die Luft (auf Flugzeuge), gibt es nur die Linie. Die Regeln stehen in kaiju_rules.gd.

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const Look := preload("res://minigames/kaiju_alarm/kaiju_look.gd")
const Giants := preload("res://minigames/kaiju_alarm/riesen.gd")

## Knapp über Gehwegen und Rasen (höchstens 0,2 m)
const GROUND_Y := 0.3
## So lange bleibt die Ankündigung höchstens nach der Ladezeit stehen, wenn der Schuss noch unterwegs ist
const LATE := 0.6
const DANGER := Color(1.1, 0.2, 0.08)
const GLOW := Color(0.4, 1.5, 1.4)

var zone := Vector2.ZERO # Streifen am Boden: Anfang und Ende vom Monster aus (m), gleich = keiner

var _time := -1.0 # seit Beginn der Ladung, < 0 = aus
var _head: Node3D
var _ball: MeshInstance3D
var _line: MeshInstance3D
var _wide: MeshInstance3D # ganze Breite (Fahrzeuge)
var _core: MeshInstance3D # wächst auf die Breite für Fußsoldaten
var _sound: AudioStreamPlayer3D


func _init() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	_ball = _part(sphere, Look.flat(Color(1.5, 3.2, 2.8), true))
	var shine := _part(sphere, _glass(Color(GLOW, 0.3)), _ball) # weicher Schein um die Kugel
	shine.scale = Vector3.ONE * 1.6
	shine.visible = true
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 8
	_line = _part(rod, _glass(Color(GLOW, 0.4)))
	var plate := BoxMesh.new()
	plate.size = Vector3(1.0, 0.04, 1.0)
	_wide = _part(plate, _glass(Color(DANGER, 0.28)))
	_core = _part(plate, _glass(Color(DANGER, 0.5)))


func _part(mesh: Mesh, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	parent.add_child(node)
	return node


## Durchscheinend; dieselbe Material-Variante wie der Schein um den Strahl (keine neue im Spiel).
static func _glass(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


## Ladung beginnt: pos = Füße des Monsters, from/to = Weg des Strahls, monster = Figur (oder null).
func charge(pos: Vector3, from: Vector3, to: Vector3, monster: PlayerAvatar) -> void:
	_time = 0.0
	_head = monster.character.get_node_or_null("Model/Head") if monster else null
	_ball.position = from
	_line.visible = true
	var dir := (to - from).normalized()
	_line.position = (from + to) / 2.0
	_line.basis = Basis(Quaternion(Vector3.UP, dir))
	_line.scale = Vector3(0.1, from.distance_to(to), 0.1)
	zone = Rules.beam_ground_zone(pos, from, to)
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	for node: MeshInstance3D in [_wide, _core]:
		node.visible = zone.y > zone.x
		node.position = pos + flat * (zone.x + zone.y) / 2.0
		node.position.y = GROUND_Y if node == _wide else GROUND_Y + 0.04
		node.rotation = Vector3(0, atan2(-flat.x, -flat.z), 0)
		node.scale = Vector3(Rules.BEAM_RADIUS * 2.0, 1.0, maxf(zone.y - zone.x, 0.1))
	_stop_sound()
	_sound = Sfx.play_at("laser_laden", from, 8.0, 120.0)
	_ball.visible = true
	_process(0.0)


## Schuss (oder Ende der Runde): alles weg.
func stop() -> void:
	_time = -1.0
	for node: MeshInstance3D in [_ball, _line, _wide, _core]:
		node.visible = false
	_stop_sound()


func active() -> bool:
	return _time >= 0.0


func _stop_sound() -> void:
	if is_instance_valid(_sound):
		_sound.queue_free()
	_sound = null


func _process(delta: float) -> void:
	if _time < 0.0:
		return
	_time += delta
	if _time > Rules.BEAM_CHARGE + LATE:
		stop()
		return
	var part := clampf(_time / Rules.BEAM_CHARGE, 0.0, 1.0)
	if is_instance_valid(_head):
		_ball.global_position = _head.global_transform * Giants.LANTERN
	_ball.scale = Vector3.ONE * (lerpf(0.7, 2.6, part) + 0.15 * sin(_time * 50.0) * part)
	var thick := lerpf(0.1, 0.45, part)
	_line.scale = Vector3(thick, _line.scale.y, thick)
	_core.scale.x = lerpf(0.4, Rules.BEAM_FOOT_RADIUS * 2.0, part)
