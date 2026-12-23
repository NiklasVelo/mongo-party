extends RefCounted
## Arena von Rocket Mongos: Maße, Wände mit abgeschrägten Ecken, zwei Tore, Boostfelder.
## Die Kollision (collide) brauchen Ball und Autos auf allen Rechnern gleich; sie hängt nur von der
## Spielerzahl ab. Keine Autoloads außer beim Bauen der Optik (build).
##
## Mitte der Arena ist der Ursprung, der Boden liegt bei y = 0. Die Tore stehen an den Stirnseiten
## (z = ±length/2): Team 0 verteidigt das Tor bei +z und spielt nach -z, Team 1 umgekehrt.

## Sichtbare Höhe der Glaswände (nur Optik; für Ball und Autos reichen die Wände bis zur Decke).
## Etwas über der Torlatte, damit die Stirnwand das Tor einrahmt.
const WALL_HEIGHT := 12.5
const CEILING := 25.0
const CHAMFER := 10.0
## Luftpolster unten an den Wänden (nur für den Ball): Er rollt nicht an der Wand fest, sondern federt hoch
const CUSHION_RADIUS := 0.7
const CUSHION_HEIGHT := 0.5
const CUSHION_IN := 0.2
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
	width = 48.0 + 3.0 * n
	length = 72.0 + 4.2 * n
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
		for sx in [-1.0, 1.0]:
			pads.append({ "pos": Vector3(sx * width * 0.36, 0, sz * length * 0.13), "big": false })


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
## Berührt die Kugel mehreres zugleich (Ecke, Pfosten und Boden), wird immer erst das Tiefste gelöst und dann
## neu gemessen. So schieben sich Wände nicht gegenseitig doppelt.
func collide(pos: Vector3, vel: Vector3, r: float, bounce: float, friction := 0.0, with_floor := true) -> Array:
	var impact := 0.0
	for attempt in 5:
		var normal := Vector3.ZERO
		var depth := 0.0005
		for c: Array in _contacts(pos, r, with_floor):
			if float(c[1]) > depth:
				normal = c[0]
				depth = c[1]
		if normal == Vector3.ZERO:
			break
		pos += normal * depth
		var vn := vel.dot(normal)
		if vn < 0.0:
			impact = maxf(impact, -vn)
			# Nur der erste Aufprall kostet seitliches Tempo, sonst bremst jede Ecke doppelt
			vel = (vel - normal * vn) * (1.0 - (friction if attempt == 0 else 0.0)) - normal * vn * bounce
	return [pos, vel, impact]


## Alle Berührungen [Normale, Eindringtiefe] einer Kugel.
func _contacts(pos: Vector3, r: float, with_floor: bool) -> Array:
	var hw := width * 0.5
	var hl := length * 0.5
	var gw := goal_width * 0.5
	var contacts: Array = []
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
		var side := Vector3(-signf(pos.x), 0, 0)
		_wall_contact(contacts, side, hw - absf(pos.x), pos.y, r, 1.0 if with_floor else 0.0)
		if absf(pos.x) >= gw or pos.y >= GOAL_HEIGHT:
			# Neben dem Tor läuft das Polster aus, damit es dort keine Kante gibt
			var fade := clampf((absf(pos.x) - gw) / 2.5, 0.0, 1.0) if with_floor else 0.0
			_wall_contact(contacts, Vector3(0, 0, -signf(pos.z)), hl - absf(pos.z), pos.y, r, fade)
		# Abgeschrägte Ecken
		var reach := (hw + hl - CHAMFER - (absf(pos.x) + absf(pos.z))) / sqrt(2.0)
		_wall_contact(contacts, Vector3(-signf(pos.x), 0, -signf(pos.z)).normalized(), reach, pos.y, r, 1.0 if with_floor else 0.0)
	# Pfosten und Latte
	for sz in [-1.0, 1.0]:
		var z: float = sz * hl
		if absf(pos.z - z) > r + POST_RADIUS:
			continue
		for sx in [-1.0, 1.0]:
			_segment_contact(contacts, pos, r, Vector3(sx * gw, 0, z), Vector3(sx * gw, GOAL_HEIGHT, z))
		_segment_contact(contacts, pos, r, Vector3(-gw, GOAL_HEIGHT, z), Vector3(gw, GOAL_HEIGHT, z))
	return contacts


## Wand mit Normale inward (nach innen), Abstand distance, dazu das Luftpolster am Fuß (cushion 0..1).
func _wall_contact(contacts: Array, inward: Vector3, distance: float, height: float, r: float, cushion: float) -> void:
	if distance < r:
		contacts.append([inward, r - distance])
	if cushion <= 0.0 or distance > r + 1.5:
		return
	var off := Vector2(distance - CUSHION_IN, height - CUSHION_HEIGHT)
	var reach := r + CUSHION_RADIUS * cushion
	if off.length() < reach and off.x > 0.0:
		var n := off.normalized()
		contacts.append([inward * n.x + Vector3.UP * n.y, reach - off.length()])


func _segment_contact(contacts: Array, pos: Vector3, r: float, a: Vector3, b: Vector3) -> void:
	var ab := b - a
	var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var off := pos - (a + ab * t)
	var d := off.length()
	var reach := r + POST_RADIUS
	if d < reach and d > 0.001:
		contacts.append([off / d, reach - d])


# --- Optik ---------------------------------------------------------------------------------

## Baut die Boostfelder unter parent; die Kulisse steht in startrampe.gd.
func build(parent: Node3D) -> void:
	_build_pads(parent)


func _build_pads(parent: Node3D) -> void:
	pad_nodes.clear()
	var ring_mat := _glow(Color(0.35, 0.95, 0.75), 1.0)
	var orb_mat := _glow(Color(0.55, 1.0, 0.8), 2.0)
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


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
