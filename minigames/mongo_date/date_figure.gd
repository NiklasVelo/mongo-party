extends Node3D
## Platzhalter-Figur eines Dates, aus einfachen Formen gebaut (Daten in dates.gd, "figure"):
##   parts: [Form, Farbe, Position, Größe, Drehung in Grad (freiwillig), Leuchten (freiwillig)]
##          Form: "box", "sphere", "cyl", "cone" (Spitze nach +Y) oder "torus" (Ring um Y).
##          Größe = Abmessungen (Kugel und Zylinder: Durchmesser x, Höhe y, Durchmesser z).
##   eyes:  [Höhe, Abstand nach vorn (+Z), Augenabstand, Augengröße] – Kulleraugen mit Pupillen.
##   blush: rote Bäckchen unter den Augen.  bob: schwebt und wippt so weit (Meter).
## Die Vorderseite zeigt nach +Z. Materialien werden nur beim Bauen eingestellt (keine neuen
## Shader-Varianten zur Laufzeit), Bewegungen laufen über die Transformation.

enum Mood { IDLE, HAPPY, OKAY, SAD }

var _body: Node3D
var _bob := 0.0
var _time := 0.0
var _mood := Mood.IDLE
var _mood_time := 0.0
var _base_y := 0.0

static var _materials: Dictionary = {}


func build(figure: Dictionary) -> void:
	_body = Node3D.new()
	add_child(_body)
	_bob = float(figure.get("bob", 0.0))
	for part: Array in figure.get("parts", []):
		_body.add_child(_make_part(part))
	var eyes: Array = figure.get("eyes", [])
	if eyes.size() == 4:
		var height: float = eyes[0]
		var front: float = eyes[1]
		var gap: float = eyes[2]
		var size: float = eyes[3]
		for side: float in [-1.0, 1.0]:
			var x := side * gap / 2.0
			_body.add_child(_make_part(["sphere", "#ffffff", [x, height, front], [size, size, size * 0.6]]))
			_body.add_child(_make_part(["sphere", "#16161c", [x, height - size * 0.08, front + size * 0.22],
					[size * 0.5, size * 0.55, size * 0.3]]))
			_body.add_child(_make_part(["sphere", "#ffffff", [x + size * 0.1, height + size * 0.08, front + size * 0.33],
					[size * 0.15, size * 0.15, size * 0.08]]))
			if figure.get("blush", false):
				_body.add_child(_make_part(["sphere", "#ff8aa0", [side * (gap / 2.0 + size * 0.45),
						height - size * 1.0, front - size * 0.15], [size * 0.7, size * 0.4, size * 0.25]]))


## Reaktion auf eine Antwort: hüpfen vor Freude, nicken oder zusammensacken.
func react(points: int) -> void:
	_mood = Mood.HAPPY if points >= 3 else Mood.OKAY if points >= 1 else Mood.SAD
	_mood_time = 0.0


func calm() -> void:
	_mood = Mood.IDLE


func _process(delta: float) -> void:
	if _body == null:
		return
	_time += delta
	_mood_time += delta
	var y := 0.0
	var tilt := 0.0
	var squash := 1.0
	match _mood:
		Mood.IDLE:
			y = sin(_time * 2.0) * 0.015
			tilt = sin(_time * 1.3) * 0.03
		Mood.HAPPY:
			y = absf(sin(_mood_time * 9.0)) * 0.18 * exp(-_mood_time * 0.6)
			tilt = sin(_mood_time * 12.0) * 0.08
		Mood.OKAY:
			y = absf(sin(_mood_time * 6.0)) * 0.05 * exp(-_mood_time)
			tilt = sin(_mood_time * 3.0) * 0.05
		Mood.SAD:
			squash = 1.0 - 0.08 * minf(_mood_time * 3.0, 1.0)
			tilt = sin(_mood_time * 20.0) * 0.06 * exp(-_mood_time * 2.0)
	if _bob > 0.0:
		y += sin(_time * 1.6) * _bob
	_body.position.y = y
	_body.rotation.z = tilt
	_body.scale = Vector3(1.0 + (1.0 - squash) * 0.5, squash, 1.0 + (1.0 - squash) * 0.5)


## Höchster Punkt der Figur (für das Namensschild darüber).
func top_height(figure: Dictionary) -> float:
	var top := 0.0
	for part: Array in figure.get("parts", []):
		top = maxf(top, float(part[2][1]) + float(part[3][1]) / 2.0)
	return top


func _make_part(part: Array) -> MeshInstance3D:
	var form: String = part[0]
	var color := Color.html(part[1])
	var pos: Array = part[2]
	var size: Array = part[3]
	var rot: Array = part[4] if part.size() > 4 else [0, 0, 0]
	var glow: float = part[5] if part.size() > 5 else 0.0
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = _mesh(form)
	mesh_instance.material_override = _material(color, glow)
	mesh_instance.position = Vector3(pos[0], pos[1], pos[2])
	mesh_instance.rotation_degrees = Vector3(rot[0], rot[1], rot[2])
	mesh_instance.scale = Vector3(size[0], size[1], size[2])
	return mesh_instance


static var _meshes: Dictionary = {}


static func _mesh(form: String) -> Mesh:
	if _meshes.has(form):
		return _meshes[form]
	var mesh: Mesh
	match form:
		"box":
			mesh = BoxMesh.new()
		"cyl":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 20
			mesh = cylinder
		"cone":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.5
			cone.height = 1.0
			cone.radial_segments = 16
			mesh = cone
		"torus":
			var torus := TorusMesh.new()
			torus.inner_radius = 0.38
			torus.outer_radius = 0.5
			mesh = torus
		_:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 20
			sphere.rings = 12
			mesh = sphere
	_meshes[form] = mesh
	return mesh


## Ein Material pro Farbe und Leuchtstärke, Emission nur beim Anlegen.
static func _material(color: Color, glow: float) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), glow]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.65
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	_materials[key] = mat
	return mat
