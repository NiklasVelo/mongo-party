extends Node3D
## Mongo-Mechs: Aussehen eines Mechs aus einfachen Low-Poly-Teilen (Quader, Zylinder, Kegel).
## Jedes Teil sieht anders aus: Läuferbeine mit Knie nach hinten, vier Spinnenbeine, Ketten mit
## Laufrollen, drei Räder, dicke Stampfer; Schild, Boxhandschuh, Düse, Schraubenschlüssel oder
## Munitionskiste am linken Arm; die Waffe rechts. Der Rumpf trägt die Spielerfarbe, oben sitzt
## die Spielfigur (setzt das Minispiel). Nur Optik, blickt nach -Z.
##
##   var look := MechLook.new()
##   avatar.add_child(look)
##   look.build({ "legs": "spinne", "arm": "schild", "weapon": "mg" }, farbe)
##   look.animate(delta, tempo_0_bis_1)

const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")

var loadout: Dictionary = {}
var _color := Color.WHITE
var _hip := 1.4
var _time := 0.0
var _move := 0.0
## Rückstoß der Waffe (0..1) und Schwung von Hammer/Faust (Sekunden seit Beginn, -1 = keiner)
var _recoil := 0.0
var _swing := -1.0
var _punch := -1.0
var _thrust := 0.0
## Bewegliche Teile (je nach Beinen/Waffe unterschiedlich belegt)
var _legs: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _body: Node3D
var _weapon: Node3D
var _barrels: Node3D
var _arm: Node3D
var _flame: Node3D
var _wrecked := false

static var _mats: Dictionary = {}

const SWING_TIME := 0.45


func build(new_loadout: Dictionary, color: Color) -> void:
	loadout = new_loadout.duplicate()
	_color = color
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_legs.clear()
	_wheels.clear()
	_barrels = null
	_flame = null
	var s := Parts.stats(loadout)
	_hip = s["hip"]
	_build_legs(str(loadout.get("legs", "laeufer")))
	_body = Node3D.new()
	_body.position.y = _hip
	add_child(_body)
	_build_torso()
	_build_arm(str(loadout.get("arm", "schild")))
	_build_weapon(str(loadout.get("weapon", "mg")))


## Ausgebrannt: dunkel, schief, ohne Bewegung.
func set_wrecked(value: bool) -> void:
	_wrecked = value
	if value:
		build(loadout, Color(0.12, 0.12, 0.12))
		_wrecked = true
		rotation.z = 0.12
		if _body:
			_body.rotation.x = 0.25
	else:
		rotation.z = 0.0


func recoil() -> void:
	_recoil = 1.0


func swing() -> void:
	_swing = 0.0


func punch() -> void:
	_punch = 0.0


func thrust() -> void:
	_thrust = 1.0


## Jedes Bild: Beine/Räder nach Tempo, Rückstoß und Schwünge abklingen lassen.
func animate(delta: float, move: float) -> void:
	if _wrecked:
		return
	_time += delta
	_move = lerpf(_move, clampf(move, 0.0, 1.5), 1.0 - exp(-8.0 * delta))
	var phase := _time * (5.0 + 4.0 * _move)
	var kind := str(loadout.get("legs", ""))
	match kind:
		"laeufer", "stampfer":
			for i in _legs.size():
				var side := 1.0 if i % 2 == 0 else -1.0
				_legs[i].rotation.x = sin(phase) * side * 0.55 * _move
			_body.position.y = _hip + absf(cos(phase)) * 0.08 * _move
		"spinne":
			for i in _legs.size():
				var lift := maxf(0.0, sin(phase * 1.3 + i * PI * 0.5)) * 0.35 * _move
				_legs[i].rotation.z = (-1.0 if _legs[i].position.x < 0.0 else 1.0) * lift
			_body.position.y = _hip + sin(phase * 2.6) * 0.04 * _move
		"ketten", "raeder":
			for wheel in _wheels:
				wheel.rotation.x -= delta * (2.0 + 10.0 * _move)
			_body.position.y = _hip + sin(_time * 30.0) * 0.012 * _move
	_recoil = maxf(0.0, _recoil - delta * 8.0)
	if _weapon:
		_weapon.position.z = 0.05 + _recoil * 0.25
		if _barrels:
			_barrels.rotation.z += delta * (2.0 + 30.0 * _recoil)
	if _swing >= 0.0:
		_swing += delta
		var p := _swing / SWING_TIME
		if _weapon:
			# Ausholen, dann kräftig nach vorn unten
			_weapon.rotation.x = -1.4 * sin(PI * minf(p * 2.0, 1.0)) if p < 0.35 else 1.3 * sin(PI * clampf((p - 0.35) / 0.65, 0.0, 1.0))
		if p >= 1.0:
			_swing = -1.0
			if _weapon:
				_weapon.rotation.x = 0.0
	if _punch >= 0.0:
		_punch += delta
		var q := _punch / 0.35
		if _arm:
			_arm.position.z = -sin(PI * clampf(q, 0.0, 1.0)) * 1.1
		if q >= 1.0:
			_punch = -1.0
	_thrust = maxf(0.0, _thrust - delta * 2.0)
	if _flame:
		_flame.scale = Vector3.ONE * (0.6 + _thrust * 1.6 + sin(_time * 40.0) * 0.08)


# --- Teile ----------------------------------------------------------------------------

func _build_legs(kind: String) -> void:
	var metal := _mat("metal")
	var dark := _mat("dark")
	var paint := _paint()
	match kind:
		"laeufer":
			# Zwei Beine mit Knie nach hinten (wie ein Laufvogel)
			for side: float in [-1.0, 1.0]:
				var hip := _pivot(self, Vector3(side * 0.5, _hip, 0.0))
				_box(hip, Vector3(0.3, 0.75, 0.34), Vector3(0, -0.32, -0.12), paint, Vector3(-0.35, 0, 0))
				_box(hip, Vector3(0.24, 0.8, 0.26), Vector3(0, -0.98, 0.12), metal, Vector3(0.3, 0, 0))
				_box(hip, Vector3(0.42, 0.14, 0.7), Vector3(0, -_hip + 0.07, -0.08), dark)
				_cylinder(hip, 0.14, 0.36, Vector3(0, -0.66, 0.06), dark, Vector3(0, 0, PI / 2.0))
				_legs.append(hip)
		"spinne":
			# Vier dünne Beine, schräg nach außen, mit Gelenk oben
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var base := _pivot(self, Vector3(corner.x * 0.45, _hip, corner.y * 0.4))
				var out := Vector3(corner.x, 0, corner.y).normalized()
				var knee := out * 1.05 + Vector3(0, 0.35, 0)
				var foot := out * 1.35 + Vector3(0, -_hip + 0.05, 0)
				_strut(base, Vector3.ZERO, knee, 0.11, paint)
				_strut(base, knee, foot, 0.08, metal)
				_sphere(base, 0.16, knee, dark)
				_legs.append(base)
		"ketten":
			# Zwei Kettenkästen mit Laufrollen, dazwischen eine Stütze
			for side: float in [-1.0, 1.0]:
				_box(self, Vector3(0.5, 0.55, 1.9), Vector3(side * 0.62, 0.32, 0), dark)
				_box(self, Vector3(0.52, 0.12, 1.7), Vector3(side * 0.62, 0.62, 0), paint)
				for i in 4:
					var wheel := _pivot(self, Vector3(side * 0.62, 0.3, -0.66 + i * 0.44))
					_cylinder(wheel, 0.2, 0.56, Vector3.ZERO, metal, Vector3(0, 0, PI / 2.0))
					_box(wheel, Vector3(0.58, 0.06, 0.3), Vector3.ZERO, dark)
					_wheels.append(wheel)
			_box(self, Vector3(0.6, _hip - 0.5, 0.6), Vector3(0, 0.5 + (_hip - 0.5) / 2.0, 0), metal)
		"raeder":
			# Zwei große Räder an den Seiten, ein kleines Stützrad hinten
			_box(self, Vector3(1.5, 0.22, 0.3), Vector3(0, 0.6, 0), metal)
			for side: float in [-1.0, 1.0]:
				var wheel := _pivot(self, Vector3(side * 0.85, 0.6, 0))
				_cylinder(wheel, 0.6, 0.3, Vector3.ZERO, dark, Vector3(0, 0, PI / 2.0), 10)
				_cylinder(wheel, 0.3, 0.32, Vector3.ZERO, paint, Vector3(0, 0, PI / 2.0), 6)
				_box(wheel, Vector3(0.34, 1.1, 0.12), Vector3.ZERO, metal)
				_wheels.append(wheel)
			var small := _pivot(self, Vector3(0, 0.25, 0.75))
			_cylinder(small, 0.25, 0.2, Vector3.ZERO, dark, Vector3(0, 0, PI / 2.0), 8)
			_wheels.append(small)
			_box(self, Vector3(0.14, 0.5, 0.14), Vector3(0, 0.5, 0.62), metal)
			_box(self, Vector3(0.4, _hip - 0.6, 0.4), Vector3(0, 0.6 + (_hip - 0.6) / 2.0, 0), metal)
		"stampfer":
			# Dicke Säulenbeine mit breiten Füßen
			for side: float in [-1.0, 1.0]:
				var hip := _pivot(self, Vector3(side * 0.55, _hip, 0.0))
				_cylinder(hip, 0.36, _hip * 0.55, Vector3(0, -_hip * 0.28, 0), paint, Vector3.ZERO, 8)
				_cylinder(hip, 0.3, _hip * 0.5, Vector3(0, -_hip * 0.72, 0), metal, Vector3.ZERO, 8)
				_box(hip, Vector3(0.85, 0.2, 1.0), Vector3(0, -_hip + 0.1, -0.05), dark)
				_legs.append(hip)


func _build_torso() -> void:
	var paint := _paint()
	var dark := _mat("dark")
	var metal := _mat("metal")
	# Rumpf mit abgeschrägter Front, oben ein offenes Cockpit
	_box(_body, Vector3(1.5, 0.8, 1.2), Vector3(0, 0.4, 0), paint)
	_box(_body, Vector3(1.3, 0.3, 0.35), Vector3(0, 0.55, -0.7), paint, Vector3(-0.5, 0, 0))
	_box(_body, Vector3(1.6, 0.14, 1.3), Vector3(0, 0.84, 0), dark)
	# Cockpitrand (vorn niedrig, damit man die Figur sieht)
	_box(_body, Vector3(1.0, 0.3, 0.1), Vector3(0, 1.0, -0.5), metal)
	_box(_body, Vector3(0.1, 0.3, 1.0), Vector3(-0.5, 1.0, 0), metal)
	_box(_body, Vector3(0.1, 0.3, 1.0), Vector3(0.5, 1.0, 0), metal)
	_box(_body, Vector3(1.0, 0.55, 0.12), Vector3(0, 1.1, 0.5), metal)
	# Scheinwerfer vorn und ein Auspuff hinten
	_box(_body, Vector3(0.22, 0.14, 0.06), Vector3(-0.42, 0.45, -0.62), _mat("light"))
	_box(_body, Vector3(0.22, 0.14, 0.06), Vector3(0.42, 0.45, -0.62), _mat("light"))
	_cylinder(_body, 0.09, 0.6, Vector3(0.5, 1.2, 0.55), dark, Vector3.ZERO, 6)
	# Schulterkugeln
	_sphere(_body, 0.26, Vector3(-0.85, 0.55, 0), metal)
	_sphere(_body, 0.26, Vector3(0.85, 0.55, 0), metal)


func _build_arm(kind: String) -> void:
	var paint := _paint()
	var dark := _mat("dark")
	var metal := _mat("metal")
	_arm = _pivot(_body, Vector3(-1.0, 0.45, 0))
	_box(_arm, Vector3(0.26, 0.26, 0.9), Vector3(0, 0, -0.3), metal)
	match kind:
		"schild":
			_box(_arm, Vector3(0.14, 1.45, 1.3), Vector3(-0.12, -0.1, -0.55), paint)
			_box(_arm, Vector3(0.16, 1.15, 0.12), Vector3(-0.16, -0.1, -0.55), _mat("accent"))
			_box(_arm, Vector3(0.16, 0.12, 1.0), Vector3(-0.16, -0.1, -0.55), _mat("accent"))
		"faust":
			_box(_arm, Vector3(0.62, 0.62, 0.62), Vector3(0, 0, -0.95), paint)
			_box(_arm, Vector3(0.64, 0.2, 0.3), Vector3(0, 0.2, -1.1), dark)
			_cylinder(_arm, 0.24, 0.2, Vector3(0, 0, -0.62), dark, Vector3(PI / 2.0, 0, 0), 8)
		"duese":
			_cylinder(_arm, 0.3, 0.9, Vector3(0, 0.05, 0.05), paint, Vector3(PI / 2.0, 0, 0), 8)
			_cone(_arm, 0.22, 0.34, 0.3, Vector3(0, 0.05, 0.62), dark, Vector3(PI / 2.0, 0, 0))
			_flame = _pivot(_arm, Vector3(0, 0.05, 0.85))
			_cone(_flame, 0.0, 0.2, 0.6, Vector3(0, 0, 0.3), _mat("flame"), Vector3(-PI / 2.0, 0, 0))
		"reparatur":
			_box(_arm, Vector3(0.18, 0.18, 0.7), Vector3(0, 0, -0.95), metal)
			_box(_arm, Vector3(0.5, 0.14, 0.16), Vector3(0, 0, -1.3), metal)
			_box(_arm, Vector3(0.12, 0.42, 0.42), Vector3(-0.2, 0.25, -0.2), _mat("white"))
			_box(_arm, Vector3(0.13, 0.3, 0.1), Vector3(-0.21, 0.25, -0.2), _mat("green"))
			_box(_arm, Vector3(0.13, 0.1, 0.3), Vector3(-0.21, 0.25, -0.2), _mat("green"))
		"lader":
			_box(_arm, Vector3(0.6, 0.5, 0.7), Vector3(-0.1, -0.05, -0.3), _mat("olive"))
			_box(_arm, Vector3(0.62, 0.1, 0.72), Vector3(-0.1, 0.2, -0.3), dark)
			# Patronengurt hinüber zum Rumpf
			for i in 5:
				_box(_arm, Vector3(0.08, 0.2, 0.08), Vector3(0.25 + i * 0.12, 0.2 - i * 0.02, -0.3), _mat("brass"))


func _build_weapon(kind: String) -> void:
	var dark := _mat("dark")
	var metal := _mat("metal")
	var paint := _paint()
	_weapon = _pivot(_body, Vector3(1.0, 0.45, 0.05))
	match kind:
		"mg":
			_box(_weapon, Vector3(0.45, 0.45, 0.7), Vector3(0, 0, 0), paint)
			_barrels = _pivot(_weapon, Vector3(0, 0, -0.35))
			for i in 6:
				var a := TAU * i / 6.0
				_cylinder(_barrels, 0.05, 1.2, Vector3(cos(a) * 0.13, sin(a) * 0.13, -0.6), dark, Vector3(PI / 2.0, 0, 0), 5)
			_cylinder(_barrels, 0.2, 0.08, Vector3(0, 0, -0.9), metal, Vector3(PI / 2.0, 0, 0), 8)
		"rakete":
			# Raketenkasten auf der Schulter mit vier Rohren
			_weapon.position = Vector3(0.95, 1.0, 0.1)
			_box(_weapon, Vector3(0.75, 0.75, 1.1), Vector3.ZERO, paint)
			for x: float in [-0.18, 0.18]:
				for y: float in [-0.18, 0.18]:
					_cylinder(_weapon, 0.13, 0.12, Vector3(x, y, -0.56), dark, Vector3(PI / 2.0, 0, 0), 8)
					_cone(_weapon, 0.0, 0.1, 0.12, Vector3(x, y, -0.5), _mat("red"), Vector3(-PI / 2.0, 0, 0))
		"schrot":
			_box(_weapon, Vector3(0.5, 0.4, 0.6), Vector3.ZERO, paint)
			for x: float in [-0.12, 0.12]:
				_cylinder(_weapon, 0.12, 0.7, Vector3(x, 0, -0.62), dark, Vector3(PI / 2.0, 0, 0), 8)
			_box(_weapon, Vector3(0.55, 0.1, 0.4), Vector3(0, 0.25, -0.1), metal)
		"plasma":
			_box(_weapon, Vector3(0.4, 0.4, 0.6), Vector3.ZERO, paint)
			_cylinder(_weapon, 0.09, 1.5, Vector3(0, 0, -0.9), metal, Vector3(PI / 2.0, 0, 0), 8)
			for i in 3:
				_cylinder(_weapon, 0.17, 0.08, Vector3(0, 0, -0.55 - i * 0.35), _mat("plasma"), Vector3(PI / 2.0, 0, 0), 8)
		"hammer":
			_box(_weapon, Vector3(0.3, 0.3, 0.5), Vector3.ZERO, metal)
			_cylinder(_weapon, 0.08, 1.6, Vector3(0, 0, -0.9), dark, Vector3(PI / 2.0, 0, 0), 6)
			_box(_weapon, Vector3(0.6, 0.9, 0.6), Vector3(0, 0, -1.75), paint)
			_box(_weapon, Vector3(0.64, 0.2, 0.64), Vector3(0, 0.35, -1.75), _mat("accent"))
			_box(_weapon, Vector3(0.64, 0.2, 0.64), Vector3(0, -0.35, -1.75), _mat("accent"))


# --- Bausteine ------------------------------------------------------------------------

func _paint() -> Material:
	return _mat("paint:" + _color.to_html(false))


## Materialien einmal anlegen und teilen (keine Material-Features zur Laufzeit umschalten).
func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.55
	mat.metallic = 0.35
	match key:
		"metal":
			mat.albedo_color = Color(0.55, 0.57, 0.6)
			mat.metallic = 0.6
		"dark":
			mat.albedo_color = Color(0.16, 0.17, 0.19)
		"accent":
			mat.albedo_color = Color(0.95, 0.75, 0.12)
		"white":
			mat.albedo_color = Color(0.92, 0.92, 0.9)
		"green":
			mat.albedo_color = Color(0.2, 0.85, 0.35)
		"olive":
			mat.albedo_color = Color(0.35, 0.4, 0.22)
		"brass":
			mat.albedo_color = Color(0.85, 0.65, 0.25)
			mat.metallic = 0.8
		"red":
			mat.albedo_color = Color(0.9, 0.15, 0.1)
		"light":
			mat.albedo_color = Color(2.2, 2.1, 1.6)
		"plasma":
			mat.albedo_color = Color(0.4, 2.0, 2.4)
		"flame":
			mat.albedo_color = Color(2.5, 1.2, 0.3)
		_:
			var c := Color.html(key.trim_prefix("paint:"))
			mat.albedo_color = c
			mat.metallic = 0.3
	_mats[key] = mat
	return mat


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, mat, rot)


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO,
		sides := 8) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(parent, mesh, pos, mat, rot)


func _cone(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return _add(parent, mesh, pos, mat, rot)


func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return _add(parent, mesh, pos, mat, Vector3.ZERO)


## Stab von a nach b (für Spinnenbeine).
func _strut(parent: Node3D, a: Vector3, b: Vector3, thickness: float, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, a.distance_to(b), thickness)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), (a + b) / 2.0)
	return node


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rot
	parent.add_child(node)
	return node
