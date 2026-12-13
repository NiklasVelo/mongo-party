extends Node3D
## Kissenschlacht: geworfene Kissen. Die Flugbahn ist eine feste Formel (position_at), so dass jeder
## Rechner dasselbe Kissen an derselben Stelle sieht, ohne dass während des Flugs etwas übertragen
## wird. Wer getroffen wird, entscheidet nicht diese Datei: Jeder prüft nur die eigene Figur und
## meldet es dem Server (kissenschlacht.gd). Hindernisse auf dem Dach halten Kissen auf.

## Ein Kissen hat ausgedient (Hindernis, Boden oder zu lange unterwegs).
signal ended(key: int, pos: Vector3)

const SPEED := 18.0
const GRAVITY := 6.0
## So lange fliegt ein Kissen höchstens (s).
const LIFETIME := 1.6
## Trefferabstand zur Körperachse der Figur.
const HIT_RADIUS := 0.75
## Kissengröße (Ellipsoid, Halbachsen).
const SIZE := Vector3(0.44, 0.16, 0.32)

## Schlüssel -> { "thrower", "origin", "vel", "age", "prev", "node" }
## Schlüssel: Kennung des Servers; eigene Würfe bis zur Bestätigung -Wurfnummer.
var active: Dictionary = {}
## Hindernisse (AABB in Weltkoordinaten), dazu das Dach: unter roof_y innerhalb von roof_half landet es.
var obstacles: Array[AABB] = []
var roof_half := 10.0
var roof_y := 0.0

var _mesh: Mesh
var _materials: Dictionary = {} # Werfer -> Material
var _free: Array[MeshInstance3D] = []


## Stelle eines Kissens t Sekunden nach dem Wurf (auf allen Rechnern gleich).
static func position_at(origin: Vector3, vel: Vector3, t: float) -> Vector3:
	return origin + vel * t + Vector3(0, -0.5 * GRAVITY * t * t, 0)


## Aussehen vorbereiten (nicht auf dem Server ohne Bild): ein Material je Spielerfarbe.
func prepare(colors: Dictionary) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	_mesh = sphere
	for id: int in colors:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = (colors[id] as Color).lerp(Color.WHITE, 0.55)
		mat.roughness = 0.95
		_materials[id] = mat


func add(key: int, thrower: int, origin: Vector3, vel: Vector3) -> void:
	var node: MeshInstance3D = null
	if _mesh:
		node = _free.pop_back() if not _free.is_empty() else _make_node()
		node.material_override = _materials.get(thrower)
		node.visible = true
		node.position = origin
	active[key] = { "thrower": thrower, "origin": origin, "vel": vel, "age": 0.0, "prev": origin, "node": node }


## Eigener Wurf wurde vom Server bestätigt: unter seiner Kennung und mit seiner Bahn weiterführen
## (der Server darf die Richtung leicht ändern; die Flugzeit seit dem Klick bleibt).
func rekey(old_key: int, new_key: int, origin: Vector3, vel: Vector3) -> void:
	if active.has(old_key) and not active.has(new_key):
		var p: Dictionary = active[old_key]
		active.erase(old_key)
		p["origin"] = origin
		p["vel"] = vel
		active[new_key] = p


func remove(key: int) -> void:
	if not active.has(key):
		return
	_release(active[key]["node"])
	active.erase(key)


func clear() -> void:
	for key: int in active.keys():
		remove(key)


## Alle Kissen weiterbewegen (Physiktakt des Minispiels).
func step(delta: float) -> void:
	for key: int in active.keys():
		var p: Dictionary = active[key]
		p["prev"] = position_at(p["origin"], p["vel"], p["age"])
		p["age"] += delta
		var pos := position_at(p["origin"], p["vel"], p["age"])
		var node: MeshInstance3D = p["node"]
		if node:
			node.position = pos
			var flat := Vector3(p["vel"].x, 0, p["vel"].z)
			if flat.length() > 0.1:
				node.rotation = Vector3(0, atan2(flat.x, flat.z), 0)
			node.rotate_object_local(Vector3.RIGHT, p["age"] * 9.0)
		if blocked(pos) or p["age"] >= LIFETIME:
			remove(key)
			ended.emit(key, pos)


## Steckt ein Kissen hier in einem Hindernis oder im Dach?
func blocked(pos: Vector3) -> bool:
	if pos.y < roof_y + 0.1 and absf(pos.x) < roof_half and absf(pos.z) < roof_half:
		return true
	for box in obstacles:
		if box.grow(0.12).has_point(pos):
			return true
	return false


## Geht das Kissen im letzten Schritt durch diese Figur (Fußpunkt feet)?
static func hits_body(from: Vector3, to: Vector3, feet: Vector3) -> bool:
	var a := feet + Vector3(0, 0.45, 0)
	var b := feet + Vector3(0, 1.5, 0)
	var closest := Geometry3D.get_closest_points_between_segments(from, to, a, b)
	return closest[0].distance_to(closest[1]) <= HIT_RADIUS


func _make_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _mesh
	node.scale = SIZE
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _release(node: MeshInstance3D) -> void:
	if node:
		node.visible = false
		_free.append(node)
