extends RefCounted
## Arena von Rocket Mongos: Maße, Wände mit abgeschrägten Ecken, zwei Tore, Boostfelder und die Optik.
## Die Kollision (collide) brauchen Ball und Autos auf allen Rechnern gleich; sie hängt nur von der
## Spielerzahl ab. Keine Autoloads außer beim Bauen der Optik (build).
##
## Mitte der Arena ist der Ursprung, der Boden liegt bei y = 0. Die Tore stehen an den Stirnseiten
## (z = ±length/2): Team 0 verteidigt das Tor bei +z und spielt nach -z, Team 1 umgekehrt.

## Sichtbare Höhe der Glaswände (nur Optik; für Ball und Autos reichen die Wände bis zur Decke).
## Etwas über der Torlatte, damit die Stirnwand das Tor einrahmt.
const WALL_HEIGHT := 12.5
const CEILING := 22.0
const CHAMFER := 9.0
## Tore groß: 11,5 m hoch, 21,6 + 0,54 m je Spieler breit (bis Dez. 2026: 8,5 m, 16 + 0,4 m)
const GOAL_HEIGHT := 11.5
const GOAL_DEPTH := 6.5
const POST_RADIUS := 0.35
const PAD_RADIUS := 1.6
const BIG_PAD_BOOST := 100.0
const SMALL_PAD_BOOST := 25.0
const BIG_PAD_COOLDOWN := 10.0
const SMALL_PAD_COOLDOWN := 4.0

var width := 50.0
var length := 72.0
var goal_width := 23.0
## Boostfelder: [{ "pos": Vector3, "big": bool }]
var pads: Array[Dictionary] = []
## Leuchtende Kugeln der Felder (nur mit Optik), Index wie pads
var pad_nodes: Array[Node3D] = []


## Größe nach Spielerzahl: Mit vielen ist mehr Platz.
func setup(player_count: int) -> void:
	var n := clampi(player_count, 2, 12)
	width = 42.0 + 2.5 * n
	length = 62.0 + 3.5 * n
	goal_width = 21.6 + 0.54 * n
	pads.clear()
	var hx := width * 0.5 - 4.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			pads.append({ "pos": Vector3(sx * hx, 0, sz * (length * 0.5 - CHAMFER - 4.0)), "big": true })
		pads.append({ "pos": Vector3(sx * hx, 0, 0), "big": true })
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			pads.append({ "pos": Vector3(sx * width * 0.25, 0, sz * length * 0.22), "big": false })
	for sz in [-1.0, 1.0]:
		pads.append({ "pos": Vector3(0, 0, sz * length * 0.4), "big": false })
		pads.append({ "pos": Vector3(sz * width * 0.2, 0, 0), "big": false })


## Welches Team verteidigt das Tor auf dieser Seite (+1 = +z)?
static func defender_of_side(side: int) -> int:
	return 0 if side > 0 else 1


## In welche Richtung (z) spielt das Team?
static func attack_sign(team: int) -> float:
	return -1.0 if team == 0 else 1.0


## Mitte der Torlinie, auf die team schießt.
func target_goal(team: int) -> Vector3:
	return Vector3(0, 0, attack_sign(team) * length * 0.5)


func own_goal(team: int) -> Vector3:
	return Vector3(0, 0, -attack_sign(team) * length * 0.5)


## Ist der Ball (Mitte pos, Radius r) ganz über einer Torlinie? +1 / -1 = Seite des Tors, sonst 0.
func goal_side(pos: Vector3, r: float) -> int:
	if absf(pos.x) < goal_width * 0.5 and pos.y < GOAL_HEIGHT and absf(pos.z) > length * 0.5 + r:
		return 1 if pos.z > 0.0 else -1
	return 0


## Startplätze zum Anstoß: je Team eine Reihe in der eigenen Hälfte, Blick zur Mitte.
## Liefert [[Position, Gier], ...] in der Reihenfolge der Spieler im Team.
func kickoff_spots(team: int, count: int) -> Array:
	var result := []
	var side := -attack_sign(team) # eigene Hälfte
	for i in count:
		var row := i / 6
		var col := i % 6
		var in_row := mini(6, count - row * 6)
		var x := (col - (in_row - 1) * 0.5) * 5.0
		var z := side * (length * 0.27 + row * 4.0 + absf(x) * 0.12)
		result.append([Vector3(x, 0, z), 0.0 if team == 0 else PI])
	return result


## Kugel (Mitte pos, Radius r, Tempo vel) gegen Boden, Decke, Wände, Ecken, Torrahmen und Torkasten.
## bounce: Rückprall (0..1), friction: Anteil des seitlichen Tempos, der beim Aufprall verloren geht.
## Liefert [pos, vel, Aufprall-Tempo (m/s, 0 = keine Berührung)].
func collide(pos: Vector3, vel: Vector3, r: float, bounce: float, friction := 0.0, with_floor := true) -> Array:
	var impact := 0.0
	var hw := width * 0.5
	var hl := length * 0.5
	var gw := goal_width * 0.5
	var contacts: Array = [] # [Normale, Eindringtiefe]
	if with_floor and pos.y < r:
		contacts.append([Vector3.UP, r - pos.y])
	var top := (GOAL_HEIGHT if absf(pos.z) > hl else CEILING) - r
	if pos.y > top:
		contacts.append([Vector3.DOWN, pos.y - top])
	if absf(pos.z) > hl:
		# Im Torkasten
		if pos.x > gw - r:
			contacts.append([Vector3.LEFT, pos.x - (gw - r)])
		elif pos.x < -gw + r:
			contacts.append([Vector3.RIGHT, -gw + r - pos.x])
		var back := hl + GOAL_DEPTH - r
		if absf(pos.z) > back:
			contacts.append([Vector3(0, 0, -signf(pos.z)), absf(pos.z) - back])
	else:
		if pos.x > hw - r:
			contacts.append([Vector3.LEFT, pos.x - (hw - r)])
		elif pos.x < -hw + r:
			contacts.append([Vector3.RIGHT, -hw + r - pos.x])
		var in_mouth := absf(pos.x) < gw and pos.y < GOAL_HEIGHT
		if not in_mouth and absf(pos.z) > hl - r:
			contacts.append([Vector3(0, 0, -signf(pos.z)), absf(pos.z) - (hl - r)])
		# Abgeschrägte Ecken
		var reach := (hw + hl - CHAMFER - (absf(pos.x) + absf(pos.z))) / sqrt(2.0)
		if reach < r:
			contacts.append([Vector3(-signf(pos.x), 0, -signf(pos.z)).normalized(), r - reach])
	# Pfosten und Latte
	for sz in [-1.0, 1.0]:
		var z: float = sz * hl
		for sx in [-1.0, 1.0]:
			_segment_contact(contacts, pos, r, Vector3(sx * gw, 0, z), Vector3(sx * gw, GOAL_HEIGHT, z))
		_segment_contact(contacts, pos, r, Vector3(-gw, GOAL_HEIGHT, z), Vector3(gw, GOAL_HEIGHT, z))
	for c: Array in contacts:
		var n: Vector3 = c[0]
		pos += n * float(c[1])
		var vn := vel.dot(n)
		if vn < 0.0:
			impact = maxf(impact, -vn)
			var tangent := vel - n * vn
			vel = tangent * (1.0 - friction) - n * vn * bounce
	return [pos, vel, impact]


func _segment_contact(contacts: Array, pos: Vector3, r: float, a: Vector3, b: Vector3) -> void:
	var ab := b - a
	var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var off := pos - (a + ab * t)
	var d := off.length()
	var reach := r + POST_RADIUS
	if d < reach and d > 0.001:
		contacts.append([off / d, reach - d])


# --- Optik ---------------------------------------------------------------------------------

## Baut Rasen, Linien, Wände, Tore, Tribünen und Boostfelder unter parent.
func build(parent: Node3D, team_colors: Array[Color]) -> void:
	var hw := width * 0.5
	var hl := length * 0.5
	# Rasen in Streifen (wie gemäht)
	var stripes := 12
	for i in stripes:
		var z0 := -hl + length * i / stripes
		var green := Color(0.27, 0.55, 0.22) if i % 2 == 0 else Color(0.31, 0.6, 0.25)
		_box(parent, Vector3(width + 2.0, 0.4, length / stripes), Vector3(0, -0.2, z0 + length / stripes * 0.5),
				SurfaceMaterial.make(green, SurfaceMaterial.Kind.GRASS))
	# Umgebung
	_box(parent, Vector3(width + 120, 0.4, length + 120), Vector3(0, -0.45, 0),
			SurfaceMaterial.make(Color(0.42, 0.38, 0.32), SurfaceMaterial.Kind.DIRT))
	# Linien
	var line := _plain(Color(0.95, 0.95, 0.92))
	_box(parent, Vector3(width - 1.0, 0.04, 0.25), Vector3(0, 0.02, 0), line)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 7.6
	torus.outer_radius = 7.9
	torus.rings = 48
	ring.mesh = torus
	ring.scale = Vector3(1, 0.05, 1)
	ring.position.y = 0.02
	ring.material_override = line
	parent.add_child(ring)
	for sz in [-1.0, 1.0]:
		var box_w := goal_width + 8.0
		var box_d := 8.0
		var z: float = sz * (hl - box_d)
		_box(parent, Vector3(box_w, 0.04, 0.25), Vector3(0, 0.02, z), line)
		for sx in [-1.0, 1.0]:
			_box(parent, Vector3(0.25, 0.04, box_d), Vector3(sx * box_w * 0.5, 0.02, sz * (hl - box_d * 0.5)), line)
		# Torlinie in Teamfarbe
		var team := defender_of_side(int(sz))
		_box(parent, Vector3(goal_width, 0.05, 0.35), Vector3(0, 0.03, sz * hl), _glow(team_colors[team], 1.6))
	# Wände: unten fest in Teamfarbe, darüber Glas
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.75, 0.88, 1.0, 0.13)
	glass.roughness = 0.1
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var frame := _plain(Color(0.2, 0.22, 0.26))
	for sz in [-1.0, 1.0]:
		var team := defender_of_side(int(sz))
		var base := _plain(team_colors[team].darkened(0.15))
		for sx in [-1.0, 1.0]:
			# Längsseite (halbe Länge je Team, ohne die Ecke)
			var seg_len := hl - CHAMFER
			var center := Vector3(sx * (hw + 0.25), 0, sz * seg_len * 0.5)
			_box(parent, Vector3(0.5, 1.2, seg_len), center + Vector3(0, 0.6, 0), base)
			_box(parent, Vector3(0.1, WALL_HEIGHT - 1.2, seg_len), center + Vector3(0, 0.6 + WALL_HEIGHT * 0.5, 0), glass)
			_box(parent, Vector3(0.5, 0.25, seg_len), center + Vector3(0, WALL_HEIGHT, 0), frame)
			# Stirnseite neben dem Tor
			var side_len := hw - CHAMFER - goal_width * 0.5
			var mid := Vector3(sx * (goal_width * 0.5 + side_len * 0.5), 0, sz * (hl + 0.25))
			_box(parent, Vector3(side_len, 1.2, 0.5), mid + Vector3(0, 0.6, 0), base)
			_box(parent, Vector3(side_len, WALL_HEIGHT - 1.2, 0.1), mid + Vector3(0, 0.6 + WALL_HEIGHT * 0.5, 0), glass)
			_box(parent, Vector3(side_len, 0.25, 0.5), mid + Vector3(0, WALL_HEIGHT, 0), frame)
			# Abgeschrägte Ecke
			var diag := CHAMFER * sqrt(2.0)
			var holder := Node3D.new()
			holder.position = Vector3(sx * (hw - CHAMFER * 0.5 + 0.18), 0, sz * (hl - CHAMFER * 0.5 + 0.18))
			holder.rotation.y = atan2(sz, sx)
			parent.add_child(holder)
			_box(holder, Vector3(diag, 1.2, 0.5), Vector3(0, 0.6, 0), base)
			_box(holder, Vector3(diag, WALL_HEIGHT - 1.2, 0.1), Vector3(0, 0.6 + WALL_HEIGHT * 0.5, 0), glass)
			_box(holder, Vector3(diag, 0.25, 0.5), Vector3(0, WALL_HEIGHT, 0), frame)
		# Über dem Tor
		_box(parent, Vector3(goal_width, WALL_HEIGHT - GOAL_HEIGHT, 0.1),
				Vector3(0, GOAL_HEIGHT + (WALL_HEIGHT - GOAL_HEIGHT) * 0.5, sz * (hl + 0.25)), glass)
		_build_goal(parent, sz, team_colors[team])
	_build_stands(parent)
	_build_pads(parent)


## Torrahmen leuchtend in der Farbe des verteidigenden Teams, Netz halb durchsichtig.
func _build_goal(parent: Node3D, sz: float, color: Color) -> void:
	var hl := length * 0.5
	var gw := goal_width * 0.5
	var post := _glow(color, 1.8)
	for sx in [-1.0, 1.0]:
		var p := _cyl(parent, POST_RADIUS, GOAL_HEIGHT, Vector3(sx * gw, GOAL_HEIGHT * 0.5, sz * hl), post)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var bar := _cyl(parent, POST_RADIUS, goal_width, Vector3(0, GOAL_HEIGHT, sz * hl), post)
	bar.rotation.z = PI * 0.5
	var net := StandardMaterial3D.new()
	net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net.albedo_color = Color(1, 1, 1, 0.28)
	net.cull_mode = BaseMaterial3D.CULL_DISABLED
	var back: float = sz * (hl + GOAL_DEPTH)
	_box(parent, Vector3(goal_width, GOAL_HEIGHT, 0.05), Vector3(0, GOAL_HEIGHT * 0.5, back), net)
	_box(parent, Vector3(goal_width, 0.05, GOAL_DEPTH), Vector3(0, GOAL_HEIGHT, sz * (hl + GOAL_DEPTH * 0.5)), net)
	for sx in [-1.0, 1.0]:
		_box(parent, Vector3(0.05, GOAL_HEIGHT, GOAL_DEPTH), Vector3(sx * gw, GOAL_HEIGHT * 0.5, sz * (hl + GOAL_DEPTH * 0.5)), net)
	_box(parent, Vector3(goal_width, 0.06, GOAL_DEPTH), Vector3(0, 0.0, sz * (hl + GOAL_DEPTH * 0.5)),
			_plain(color.darkened(0.55)))


## Tribünen an den Längsseiten und Flutlichtmasten (ohne Zuschauerfiguren).
func _build_stands(parent: Node3D) -> void:
	var hw := width * 0.5
	var concrete := SurfaceMaterial.make(Color(0.62, 0.62, 0.66), SurfaceMaterial.Kind.STONE)
	var seats := [_plain(Color(0.85, 0.3, 0.25)), _plain(Color(0.25, 0.45, 0.85)), _plain(Color(0.95, 0.8, 0.25))]
	for sx in [-1.0, 1.0]:
		for step in 6:
			var x: float = sx * (hw + 4.0 + step * 2.2)
			_box(parent, Vector3(2.2, 1.0 + step * 1.4, length * 0.8), Vector3(x, (1.0 + step * 1.4) * 0.5, 0), concrete)
			_box(parent, Vector3(1.2, 0.35, length * 0.78), Vector3(x - sx * 0.3, 1.0 + step * 1.4 + 0.17, 0), seats[step % 3])
	var lamp := _glow(Color(1.0, 0.97, 0.85), 3.0)
	var pole := _plain(Color(0.3, 0.3, 0.33))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var base := Vector3(sx * (hw + 18.0), 0, sz * (length * 0.5 + 4.0))
			_cyl(parent, 0.4, 26.0, base + Vector3(0, 13.0, 0), pole)
			var head := _box(parent, Vector3(4.0, 2.2, 0.6), base + Vector3(0, 26.0, 0), lamp)
			head.rotation.y = atan2(sx, sz)


func _build_pads(parent: Node3D) -> void:
	pad_nodes.clear()
	var ring_mat := _glow(Color(1.0, 0.6, 0.15), 1.2)
	var orb_mat := _glow(Color(1.0, 0.75, 0.2), 2.5)
	for pad in pads:
		var holder := Node3D.new()
		holder.position = pad["pos"]
		parent.add_child(holder)
		var r := PAD_RADIUS * (1.0 if pad["big"] else 0.6)
		var disc := _cyl(holder, r, 0.08, Vector3(0, 0.04, 0), ring_mat)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.55 if pad["big"] else 0.3
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 12
		sphere.rings = 6
		orb.mesh = sphere
		orb.material_override = orb_mat
		orb.position.y = 0.9 if pad["big"] else 0.5
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(orb)
		pad_nodes.append(orb)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	return mat


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
