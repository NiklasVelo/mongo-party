extends Node3D
## 2-cm-Flak 38 im Sandsackstand, Modell aus Code. Aufbau wie beim Vorbild:
##   Unterlafette: Dreibein mit Stellspindeln und Fußtellern, Drehkranz in der Mitte.
##   Oberlafette (dreht sich, Knoten turret): Lafettenwände, Schutzschild mit Rohrschlitz,
##     Richtschützensitz mit Lehne, Handräder für Seite und Höhe, Fußpedal.
##   Wiege (neigt sich, Knoten cradle): Waffe mit Gehäuse, Rohr mit Mantel und geschlitztem
##     Mündungsfeuerdämpfer, Vorholfeder, Stangenmagazin (20 Schuss) links eingesetzt,
##     Hülsenabweiser rechts und das Schwebekreisvisier: Kreiskorn (zwei Ringe, Fadenkreuz,
##     Mittelpunkt) vorn, Lochkimme direkt vor dem Auge.
## Die Ringe des Visiers: innerer Ring = Vorhalt für einen Bomber, äußerer = für einen Jäger.
## Alles neigt und dreht sich wie beim Vorbild; Kamera und Visier sitzen auf der Wiege.

const Rules := preload("rules.gd")

## Das Modell ist im Maßstab 1:1 gebaut und wird vergrößert, damit es zu den klobigen Figuren passt
## (Rules.GUN_PIVOT_HEIGHT und Rules.MUZZLE sind schon vergrößert).
const SCALE := 1.35
## Abstand Auge -> Kreiskorn und Winkel der Ringe (rad)
const SIGHT_DISTANCE := 0.62
const RING_INNER := 0.06
const RING_OUTER := 0.12

var turret: Node3D
var cradle: Node3D
var barrel: Node3D
var seat: Node3D
## Auge des Richtschützen hinter der Kimme (für die Kamera)
var eye: Node3D
var _wheels: Array[Node3D] = []
var _flash: Node3D
var _flash_light: OmniLight3D
var _flash_left := 0.0
var _recoil := 0.0
var _magazine: Node3D

static var _mats: Dictionary = {}


static func mat(name: String) -> Material:
	if _mats.is_empty():
		_mats["gray"] = _metal(Color(0.33, 0.35, 0.31), 0.45, 0.55)      # Feldgrau
		_mats["dark"] = _metal(Color(0.12, 0.12, 0.12), 0.7, 0.4)         # brünierter Stahl
		_mats["steel"] = _metal(Color(0.55, 0.56, 0.58), 0.9, 0.25)       # blanker Stahl (Visier)
		_mats["wood"] = SurfaceMaterial.make(Color(0.36, 0.25, 0.15), SurfaceMaterial.Kind.WOOD)
		_mats["rubber"] = _metal(Color(0.07, 0.07, 0.07), 0.0, 0.9)
		var flash := StandardMaterial3D.new()
		flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		flash.cull_mode = BaseMaterial3D.CULL_DISABLED
		flash.albedo_color = Color(3.0, 1.9, 0.8)
		flash.albedo_texture = _star_texture()
		_mats["flash"] = flash
	return _mats[name]


static func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


## Sternförmiges Mündungsfeuer
static func _star_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 31.5
			var r := p.length()
			var a := atan2(p.y, p.x)
			var spikes := pow(absf(cos(a * 2.5)), 6.0) * 0.6 + 0.4
			var v := clampf(1.0 - r / spikes, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, v * v))
	return ImageTexture.create_from_image(img)


func build() -> void:
	scale = Vector3.ONE * SCALE
	var gray := mat("gray")
	var dark := mat("dark")
	# --- Unterlafette: Dreibein ---
	for k in 3:
		var a := TAU * k / 3.0
		var arm := Node3D.new()
		arm.rotation.y = a
		add_child(arm)
		_box(arm, Vector3(0.16, 0.12, 1.55), Vector3(0, 0.22, -0.85), gray)
		_box(arm, Vector3(0.2, 0.04, 1.5), Vector3(0, 0.29, -0.85), gray)  # Gurt oben
		_cyl(arm, 0.2, 0.04, Vector3(0, 0.02, -1.62), dark)                  # Fußteller
		_cyl(arm, 0.035, 0.42, Vector3(0, 0.2, -1.62), dark)                 # Stellspindel
		var wheel := _wheel(arm, 0.09, Vector3(0, 0.36, -1.62), dark, 4)
		wheel.rotation.x = PI / 2.0
	_cyl(self, 0.32, 0.4, Vector3(0, 0.25, 0), gray)
	_cyl(self, 0.42, 0.06, Vector3(0, 0.47, 0), dark)                       # Drehkranz
	# --- Oberlafette ---
	turret = Node3D.new()
	turret.position = Vector3(0, 0.5, 0)
	add_child(turret)
	_box(turret, Vector3(1.0, 0.06, 1.1), Vector3(0, 0.03, 0.1), gray)       # Bodenblech
	for side in [-1.0, 1.0]:
		# Lafettenwand mit Zapfenlager oben
		_box(turret, Vector3(0.05, 0.62, 0.7), Vector3(side * 0.2, 0.37, -0.05), gray)
		_cyl_x(turret, 0.08, 0.1, Vector3(side * 0.24, Rules.GUN_PIVOT_HEIGHT / SCALE - 0.5, 0), dark)
	# Höhenrichtbogen (Zahnbogen) an der linken Wand
	_cyl_x(turret, 0.36, 0.03, Vector3(-0.25, 0.5, 0.05), dark)
	# Schutzschild: zwei Hälften mit Rohrschlitz, Seitenflügel nach hinten geknickt. Links ist er
	# niedriger: Darüber schaut der Richtschütze durchs Visier.
	var shield := Node3D.new()
	shield.position = Vector3(0, 0.25, -0.52)
	shield.rotation.x = -0.12
	turret.add_child(shield)
	for side in [-1.0, 1.0]:
		var high := 1.05 if side > 0.0 else 0.6
		_box(shield, Vector3(0.62, high, 0.03), Vector3(side * 0.42, high / 2.0, 0), gray)
		_box(shield, Vector3(0.64, 0.03, 0.06), Vector3(side * 0.42, high, 0.02), dark)  # gebördelte Kante
		var wing := _box(shield, Vector3(0.32, high * 0.8, 0.03), Vector3(side * 0.85, high * 0.42, 0.1), gray)
		wing.rotation.y = side * 0.55
	_box(shield, Vector3(0.24, 0.42, 0.03), Vector3(0, 0.21, 0), gray)       # unter dem Schlitz
	# Sitz mit Lehne, links hinter der Waffe (hinter dem Visier)
	seat = Node3D.new()
	seat.position = Vector3(-0.3, 0.3, 0.86)
	seat.scale = Vector3.ONE / SCALE # die Figur nicht mitvergrößern
	turret.add_child(seat)
	_box(turret, Vector3(0.06, 0.4, 0.06), Vector3(-0.3, 0.22, 0.82), dark)  # Sitzstütze
	_box(turret, Vector3(0.36, 0.06, 0.32), Vector3(-0.3, 0.44, 0.82), mat("wood"))
	_box(turret, Vector3(0.34, 0.34, 0.05), Vector3(-0.3, 0.68, 1.0), mat("wood"))
	_box(turret, Vector3(0.05, 0.5, 0.05), Vector3(-0.3, 0.5, 1.0), dark)
	# Handräder: links Höhe, rechts Seite (drehen sich beim Richten)
	for spec: Array in [[Vector3(-0.52, 0.36, 0.42)], [Vector3(-0.06, 0.3, 0.48)]]:
		var w := _wheel(turret, 0.13, spec[0], dark, 4)
		_cyl(w, 0.015, 0.12, Vector3(0.1, 0, 0.06), mat("wood")).rotation.x = PI / 2.0  # Kurbelgriff
		_wheels.append(w)
	_box(turret, Vector3(0.05, 0.3, 0.05), Vector3(-0.52, 0.2, 0.36), dark)
	_box(turret, Vector3(0.05, 0.24, 0.05), Vector3(-0.06, 0.16, 0.42), dark)
	_box(turret, Vector3(0.14, 0.03, 0.22), Vector3(-0.15, 0.08, 0.42), dark) # Abzugspedal
	# --- Wiege mit Waffe ---
	cradle = Node3D.new()
	cradle.position = Vector3(0, Rules.GUN_PIVOT_HEIGHT / SCALE - 0.5, 0)
	turret.add_child(cradle)
	_box(cradle, Vector3(0.34, 0.1, 0.5), Vector3(0, -0.09, 0.05), gray)      # Wiegenkörper
	barrel = Node3D.new()
	cradle.add_child(barrel)
	_box(barrel, Vector3(0.15, 0.2, 0.78), Vector3(0, 0.02, 0.22), dark)      # Waffengehäuse
	_box(barrel, Vector3(0.12, 0.08, 0.3), Vector3(0, 0.15, 0.3), dark)       # Verschlussdeckel
	_box(barrel, Vector3(0.05, 0.12, 0.12), Vector3(0.04, -0.12, 0.5), dark)  # Griffstück
	_cyl_z(barrel, 0.06, 0.38, Vector3(0, 0.02, -0.33), dark)                 # Rohrmantel
	_cyl_z(barrel, 0.035, 1.12, Vector3(0, 0.02, -1.0), dark)                 # Rohr
	_cyl_z(barrel, 0.042, 0.08, Vector3(0, 0.02, -0.56), gray)                # Rohrhalter
	_cyl_z(barrel, 0.032, 0.5, Vector3(0, -0.07, -0.42), gray)                # Vorholfeder
	# Mündungsfeuerdämpfer: Trichter mit Schlitzen
	var hider := _cone_z(barrel, 0.045, 0.072, 0.22, Vector3(0, 0.02, -1.66), dark)
	for k in 6:
		var slit := _box(hider, Vector3(0.008, 0.2, 0.012), Vector3(0, 0, 0), mat("rubber"))
		var a := TAU * k / 6.0
		slit.position = Vector3(cos(a) * 0.06, 0, sin(a) * 0.06)
	# Stangenmagazin links (waagerecht eingesetzt) mit Patronen oben sichtbar
	_magazine = Node3D.new()
	_magazine.position = Vector3(-0.08, 0.04, 0.1)
	barrel.add_child(_magazine)
	_box(_magazine, Vector3(0.34, 0.07, 0.17), Vector3(-0.17, 0, 0), gray)
	_cyl(_magazine, 0.035, 0.17, Vector3(-0.34, 0, 0), gray).rotation.x = PI / 2.0
	# Hülsenabweiser rechts
	_box(barrel, Vector3(0.12, 0.05, 0.18), Vector3(0.12, -0.06, 0.2), gray)
	# --- Schwebekreisvisier ---
	_build_sight()
	# Mündungsfeuer: zwei gekreuzte Sterne und ein kurzes Licht
	_flash = Node3D.new()
	_flash.position = Vector3(0, 0.02, -1.95)
	barrel.add_child(_flash)
	for k in 3:
		var q := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(0.55, 0.55) if k < 2 else Vector2(0.4, 0.9)
		q.mesh = mesh
		q.material_override = mat("flash")
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flash.add_child(q)
		if k == 0:
			q.rotation.y = PI / 2.0
		elif k == 2:
			q.rotation.x = PI / 2.0
			q.position.z = -0.25
	_flash.visible = false
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.7, 0.35)
	_flash_light.omni_range = 9.0
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	_flash_light.position = _flash.position
	barrel.add_child(_flash_light)


func _build_sight() -> void:
	var steel := mat("steel")
	var dark := mat("dark")
	# Auge links über der Waffe, Visierlinie parallel zum Rohr
	var eye_pos := Vector3(-0.3, 0.26, 0.66)
	eye = Node3D.new()
	eye.position = eye_pos
	cradle.add_child(eye)
	# Visierträger: Arm von der Wiege nach links oben, Schiene nach vorn
	_box(cradle, Vector3(0.22, 0.03, 0.04), Vector3(-0.17, 0.2, 0.0), dark)
	_box(cradle, Vector3(0.016, 0.016, 0.6), Vector3(-0.3, eye_pos.y - 0.17, eye_pos.z - 0.36), dark)
	# Kreiskorn
	var front := Node3D.new()
	front.position = eye_pos + Vector3(0, 0, -SIGHT_DISTANCE)
	cradle.add_child(front)
	var r_in := SIGHT_DISTANCE * tan(RING_INNER)
	var r_out := SIGHT_DISTANCE * tan(RING_OUTER)
	_ring(front, r_out, 0.0028, steel)
	_ring(front, r_in, 0.0022, steel)
	# Fadenkreuz quer durch den äußeren Ring, Speichen zum inneren Ring
	_box(front, Vector3(r_out * 2.0, 0.0016, 0.0016), Vector3.ZERO, steel)
	_box(front, Vector3(0.0016, r_out * 2.0, 0.0016), Vector3.ZERO, steel)
	var dot := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0028
	sphere.height = 0.0056
	dot.mesh = sphere
	dot.material_override = steel
	front.add_child(dot)
	# Halter des Kreiskorns
	_box(front, Vector3(0.005, 0.17 - r_out, 0.005), Vector3(0, -(0.17 + r_out) / 2.0, 0), dark)
	# Lochkimme hinter dem Auge (vor dem Auge wäre sie nur ein unscharfer Fleck im Bild)
	var rear := Node3D.new()
	rear.position = eye_pos + Vector3(0, 0, 0.03)
	cradle.add_child(rear)
	_ring(rear, 0.012, 0.004, dark)
	_box(rear, Vector3(0.008, 0.1, 0.008), Vector3(0, -0.06, 0), dark)


## Waagerechter Ring (Ringebene quer zur Blickrichtung)
func _ring(parent: Node3D, radius: float, thick: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - thick
	torus.outer_radius = radius + thick
	torus.rings = 48
	torus.ring_segments = 6
	mi.mesh = torus
	mi.material_override = material
	mi.rotation.x = PI / 2.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Richtung setzen (Rad). yaw_speed/pitch_speed: wie schnell gerade gekurbelt wird (für die Räder).
func set_aim(yaw: float, pitch: float, yaw_speed: float, pitch_speed: float, delta: float) -> void:
	turret.rotation.y = yaw
	cradle.rotation.x = pitch
	if _wheels.size() == 2:
		_wheels[0].rotation.z += pitch_speed * delta * 14.0
		_wheels[1].rotation.z += yaw_speed * delta * 10.0


## Schuss: Mündungsfeuer, Licht, Rückstoß
func fire_fx() -> void:
	_flash_left = 0.045
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash_light.light_energy = 3.5
	_recoil = 1.0


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_flash_light.light_energy = 0.0
	_recoil = maxf(0.0, _recoil - delta * 14.0)
	if barrel:
		barrel.position.z = _recoil * 0.05


func set_magazine_visible(value: bool) -> void:
	if _magazine:
		_magazine.visible = value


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


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	return _cone(parent, radius, radius, height, pos, material)


func _cone(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


## Zylinder entlang X
func _cyl_x(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, height, pos, material)
	mi.rotation.z = PI / 2.0
	return mi


## Zylinder entlang Z
func _cyl_z(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cyl(parent, radius, height, pos, material)
	mi.rotation.x = PI / 2.0
	return mi


## Kegelstumpf entlang Z, top zeigt nach -Z (vorn)
func _cone_z(parent: Node3D, back: float, front: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := _cone(parent, back, front, height, pos, material)
	mi.rotation.x = PI / 2.0
	return mi


## Handrad mit Speichen; Achse entlang Z
func _wheel(parent: Node3D, radius: float, pos: Vector3, material: Material, spokes: int) -> Node3D:
	var w := Node3D.new()
	w.position = pos
	parent.add_child(w)
	var rim := _ring(w, radius, 0.012, material)
	rim.rotation = Vector3.ZERO
	rim.rotation.x = PI / 2.0
	for k in spokes:
		var s := _box(w, Vector3(radius * 2.0, 0.015, 0.015), Vector3.ZERO, material)
		s.rotation.z = PI * k / spokes
	return w
