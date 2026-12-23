extends Node3D
## Deko im U-Boot: Spanten, Rohre mit Ventilen, Raumfarben, belebte Einrichtung und Wasserstrahlen beim Fluten.
## Jeder Raum hat eine eigene Farbe (COLORS), dieselbe wie auf den Schildern, dem Boden und in der Anzeige. Nur Optik ohne
## Kollision; alles bleibt am Rand oder über Kopfhöhe. Auf dem dedizierten Server ohne Wirkung.

const Rules := preload("res://minigames/uboot_flut/uboot_rules.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const RadarShader := preload("res://minigames/uboot_flut/radar.gdshader")

const COLORS: Array[Color] = [Color(0.95, 0.42, 0.28), Color(0.45, 0.78, 0.42), Color(0.3, 0.66, 0.95), Color(0.98, 0.74, 0.25)]
const BRASS := Color(0.82, 0.6, 0.28)
const STEEL := Color(0.5, 0.54, 0.6)
const DARK := Color(0.2, 0.22, 0.27)

var _jets: Array = [] # je Raum Array[CPUParticles3D]
var _pistons: Array[Node3D] = []
var _needles: Array[Node3D] = []
var _swing: Array[Node3D] = []
var _time := 0.0


func build() -> void:
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	for i in Rules.ROOMS.size():
		_room(i)
		_leaks(i)
	for i in Rules.ROOMS.size() - 1:
		_corridor(i)
	_torpedo(Rules.room_center(0))
	_quarters(Rules.room_center(1))
	_control(Rules.room_center(2))
	_engine(Rules.room_center(3))


## Diese Räume laufen gerade voll (leer = Hähne zu).
func set_flooding(rooms: Array) -> void:
	for i in _jets.size():
		for jet: CPUParticles3D in _jets[i]:
			jet.emitting = rooms.has(i)


func _process(delta: float) -> void:
	_time += delta
	for i in _pistons.size():
		_pistons[i].position.y = 2.32 + 0.13 * sin(_time * 7.0 + i * 1.05)
	for i in _needles.size():
		_needles[i].rotation.z = 0.9 * sin(_time * (0.7 + 0.13 * (i % 5)) + i) + 0.12 * sin(_time * 9.0 + i)
	for i in _swing.size():
		_swing[i].rotation.x = 0.09 * sin(_time * 1.1 + i * 0.4)


func _room(i: int) -> void:
	var c := Rules.room_center(i)
	var half_l := Rules.ROOM_LENGTH / 2.0
	var half_w := Rules.ROOM_WIDTH / 2.0
	var h := Rules.ROOM_HEIGHT
	var tint := COLORS[i]
	var poly := LowPoly.new(60 + i)
	# Spanten: Wand hoch, schräg in die Decke, darüber quer
	for k in 7:
		var x := c.x - half_l + 0.2 + k * (Rules.ROOM_LENGTH - 0.4) / 6.0
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.16, h - 0.9, 0.12), Vector3(x, (h - 0.9) / 2.0, side * (half_w - 0.06)), STEEL.darkened(0.25))
			poly.block(Vector3(0.16, 1.32, 0.12), Vector3(x, h - 0.48, side * (half_w - 0.48)), STEEL.darkened(0.2), Vector3(-side * 0.785, 0, 0))
		poly.block(Vector3(0.16, 0.14, Rules.ROOM_WIDTH - 1.7), Vector3(x, h - 0.07, 0), STEEL.darkened(0.3))
	# Band in der Raumfarbe, ringsum in Augenhöhe
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(Rules.ROOM_LENGTH, 0.22, 0.05), Vector3(c.x, 1.72, side * (half_w - 0.03)), tint.darkened(0.12))
	# Freie Mitte: Gitterrost mit farbigem Rand
	var free := Rules.FREE_HALF_WIDTH
	poly.block(Vector3(Rules.ROOM_LENGTH - 0.3, 0.012, free * 2.0), Vector3(c.x, 0.006, 0), DARK.lightened(0.08))
	for k in 30:
		poly.block(Vector3(0.05, 0.016, free * 2.0 - 0.3), Vector3(c.x - half_l + 0.3 + k * 0.29, 0.012, 0), STEEL.darkened(0.3))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(Rules.ROOM_LENGTH - 0.3, 0.02, 0.14), Vector3(c.x, 0.014, side * free), tint.darkened(0.08))
		poly.block(Vector3(0.14, 0.02, free * 2.0), Vector3(c.x + side * (half_l - 0.2), 0.014, 0), tint.darkened(0.08))
	# Bodenzeichen: Kreis in der Raumfarbe mit der Nummer als Punkte
	poly.cone(1.05, 1.05, 0.024, Vector3(c.x, 0, 0), tint.darkened(0.15), 28)
	poly.cone(0.88, 0.88, 0.03, Vector3(c.x, 0, 0), DARK, 28)
	for k in i + 1:
		poly.cone(0.17, 0.17, 0.036, Vector3(c.x + (k - i / 2.0) * 0.42, 0, 0), tint, 14)
	# Rohrbündel mit Ventilrädern
	for k in 4:
		var x := c.x - half_l + 1.2 + k * 2.2
		var side := -1.0 if k % 2 else 1.0
		poly.cone(0.17, 0.17, 0.12, Vector3(x, h - 0.41, side * 3.1), BRASS, 8, Vector3(0, 0, PI / 2.0))
		_valve(poly, Vector3(x, h - 0.75, side * 3.1), 0.17, Color(0.86, 0.2, 0.16))
	# Lampenkorb
	for a in 6:
		poly.block(Vector3(0.03, 0.36, 0.03), Vector3(c.x + 1.5 + cos(a * PI / 3.0) * 0.27, h - 0.18, sin(a * PI / 3.0) * 0.27), DARK)
	poly.commit(self)


func _valve(poly: LowPoly, at: Vector3, radius: float, color: Color) -> void:
	for k in 10:
		var a := TAU * k / 10.0
		poly.block(Vector3(radius * 0.66, 0.05, 0.05), at + Vector3(cos(a), 0, sin(a)) * radius, color, Vector3(0, -a + PI / 2.0, 0))
	for k in 2:
		poly.block(Vector3(radius * 2.0, 0.035, 0.035), at, color.darkened(0.15), Vector3(0, k * PI / 2.0, 0))
	poly.cone(0.03, 0.03, 0.3, at, STEEL, 6)


## Pfeile auf dem Boden im Gang zeigen in den nächsten Raum, in dessen Farbe.
func _corridor(i: int) -> void:
	var c := Rules.corridor_center(i)
	var poly := LowPoly.new(70 + i)
	for side: float in [-1.0, 1.0]:
		var tint := COLORS[i if side < 0 else i + 1]
		for k in 2:
			var tip := Vector3(c.x + side * (0.45 + k * 0.45), 0.02, 0)
			for z: float in [-1.0, 1.0]:
				poly.block(Vector3(0.42, 0.02, 0.11), tip + Vector3(-side * 0.13, 0, z * 0.15), tint, Vector3(0, z * side * 0.8, 0))
	for k in 5:
		poly.block(Vector3(0.12, 0.022, 0.4), Vector3(c.x, 0.012, -0.8 + k * 0.4), Color(0.95, 0.78, 0.15) if k % 2 else DARK)
	poly.commit(self)


func _leaks(i: int) -> void:
	var c := Rules.room_center(i)
	var list: Array = []
	for side: float in [-1.0, 1.0]:
		for x: float in [-3.1, 0.0, 3.1]:
			var jet := CPUParticles3D.new()
			jet.emitting = false
			jet.amount = 60
			jet.lifetime = 0.85
			jet.local_coords = false
			jet.direction = Vector3(0, 0.1, -side)
			jet.spread = 9.0
			jet.initial_velocity_min = 3.4
			jet.initial_velocity_max = 5.0
			jet.gravity = Vector3(0, -9.0, 0)
			jet.scale_amount_min = 0.6
			jet.scale_amount_max = 1.5
			var drop := SphereMesh.new()
			drop.radius = 0.026
			drop.height = 0.11
			drop.radial_segments = 6
			drop.rings = 3
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(0.72, 0.93, 1.0)
			drop.material = material
			jet.mesh = drop
			add_child(jet)
			jet.position = c + Vector3(x, Rules.ROOM_HEIGHT - 0.55, side * 3.0)
			list.append(jet)
	_jets.append(list)


# --- Räume -----------------------------------------------------------------------------------

func _torpedo(c: Vector3) -> void:
	var poly := LowPoly.new(80)
	var bow := Rules.room_start(0)
	for y: float in [1.3, 2.7]:
		for z: float in [-1.2, 1.2]:
			var at := Vector3(bow + 0.42, y, z)
			for k in 12: # Flansch mit Schrauben
				var a := TAU * k / 12.0
				poly.block(Vector3(0.06, 0.09, 0.09), at + Vector3(0, cos(a), sin(a)) * 0.44, BRASS)
			poly.cone(0.35, 0.33, 0.06, at + Vector3(-0.02, 0, 0), STEEL.darkened(0.1), 14, Vector3(0, 0, -PI / 2.0))
			poly.block(Vector3(0.1, 0.1, 0.62), at + Vector3(0.07, 0, 0), Color(0.86, 0.2, 0.16))
			poly.block(Vector3(0.1, 0.62, 0.1), at + Vector3(0.07, 0, 0), Color(0.86, 0.2, 0.16))
			poly.block(Vector3(0.05, 0.16, 0.16), Vector3(bow + 0.03, y + 0.62, z), Color(0.4, 1.6, 0.6) if y < 2.0 else Color(1.7, 0.4, 0.3), Vector3.ZERO, true)
	# Torpedos: rote Spitze, Bauchbinde und freundliches Gesicht
	for side: float in [-1.0, 1.0]:
		var z := side * 3.1
		for y: float in [0.95, 1.75]:
			var nose := Vector3(c.x + 3.55, y, z)
			poly.cone(0.275, 0.12, 0.3, nose - Vector3(0.05, 0, 0), COLORS[0], 12, Vector3(0, 0, -PI / 2.0))
			for k in 3:
				poly.cone(0.285, 0.285, 0.12, Vector3(c.x - 1.4 + k * 1.7, y, z), [Color(0.95, 0.93, 0.85), COLORS[0], BRASS][k], 14, Vector3(0, 0, -PI / 2.0))
			for eye: float in [0.1, 0.36]:
				poly.block(Vector3(0.12, 0.13, 0.02), Vector3(c.x + 2.75 + eye, y + 0.08, z - side * 0.275), Color.WHITE)
				poly.block(Vector3(0.06, 0.07, 0.03), Vector3(c.x + 2.78 + eye, y + 0.07, z - side * 0.28), Color(0.05, 0.05, 0.1))
			for fin in 4:
				var a := fin * PI / 2.0 + PI / 4.0
				poly.block(Vector3(0.4, 0.05, 0.3), Vector3(c.x - 1.95, y + sin(a) * 0.25, z + cos(a) * 0.25), STEEL.darkened(0.2), Vector3(-a, 0, 0))
		# Kettenzug
		for k in 9:
			poly.block(Vector3(0.05, 0.12, 0.05), Vector3(c.x + 0.8, 4.2 - k * 0.14, side * 2.75), STEEL, Vector3(0, k * PI / 2.0, 0))
		poly.block(Vector3(0.28, 0.2, 0.2), Vector3(c.x + 0.8, 2.92, side * 2.75), Color(0.95, 0.75, 0.15))
	poly.commit(self)


func _quarters(c: Vector3) -> void:
	var poly := LowPoly.new(81)
	var blankets: Array[Color] = [Color(0.82, 0.32, 0.3), Color(0.3, 0.52, 0.82), Color(0.92, 0.72, 0.3), Color(0.5, 0.4, 0.75), Color(0.35, 0.68, 0.5), Color(0.9, 0.5, 0.65)]
	for side: float in [-1.0, 1.0]:
		var z := side * 3.3
		for k in 3:
			var x := c.x - 3.0 + k * 2.4
			var front := z - side * 0.5
			for post: float in [-0.98, 0.98]:
				poly.cone(0.045, 0.045, 2.5, Vector3(x + post, 0, front), BRASS, 7)
			for level in 2:
				var y := 0.78 + level * 1.2
				var color := blankets[(k + level * 2 + (3 if side > 0 else 0)) % 6]
				poly.block(Vector3(1.25, 0.1, 0.98), Vector3(x + 0.32, y, z), color)
				for s in 3:
					poly.block(Vector3(0.1, 0.105, 0.99), Vector3(x - 0.1 + s * 0.42, y + 0.004, z), color.lightened(0.35))
				poly.block(Vector3(1.25, 0.24, 0.03), Vector3(x + 0.32, y - 0.1, front + side * 0.01), color.darkened(0.1))
				poly.block(Vector3(1.96, 0.05, 0.05), Vector3(x, y + 0.26, front), BRASS)
			for step in 4: # Leiter
				poly.block(Vector3(0.36, 0.04, 0.05), Vector3(x + 0.72, 0.35 + step * 0.4, front - side * 0.04), BRASS.darkened(0.1))
			# Bilder an der Wand
			poly.block(Vector3(0.42, 0.32, 0.02), Vector3(x - 0.3, 2.85, side * 3.95), BRASS)
			poly.block(Vector3(0.36, 0.26, 0.03), Vector3(x - 0.3, 2.85, side * 3.945), blankets[(k * 2 + 1) % 6].lightened(0.3))
		# Spind mit Lüftungsschlitzen und Aufkleber
		var locker := Vector3(c.x + 3.9, 0, side * 3.29)
		for s in 4:
			poly.block(Vector3(0.5, 0.035, 0.02), locker + Vector3(0, 1.85 - s * 0.09, 0), DARK)
		poly.cone(0.13, 0.13, 0.02, locker + Vector3(-0.05, 1.2, -side * 0.0), COLORS[1].lightened(0.2), 12, Vector3(-side * PI / 2.0, 0, 0))
		poly.block(Vector3(0.05, 0.2, 0.05), locker + Vector3(0.32, 1.1, -side * 0.02), BRASS)
	poly.commit(self)
	# Wäscheleine quer durch den Raum, über den Köpfen
	var line := LowPoly.new(82)
	var root := Node3D.new()
	root.position = Vector3(c.x + 1.2, 3.72, 0)
	add_child(root)
	line.block(Vector3(0.025, 0.025, 7.0), Vector3.ZERO, Color(0.85, 0.82, 0.7))
	for k in 6:
		var z := -2.5 + k * 1.0
		var color := blankets[k].lightened(0.15)
		match k % 3:
			0: # Hemd
				line.block(Vector3(0.05, 0.5, 0.42), Vector3(0, -0.28, z), color)
				line.block(Vector3(0.05, 0.18, 0.78), Vector3(0, -0.14, z), color)
			1: # Socken
				for s: float in [-0.14, 0.14]:
					line.block(Vector3(0.05, 0.36, 0.13), Vector3(0, -0.2, z + s), color)
					line.block(Vector3(0.05, 0.12, 0.24), Vector3(0, -0.36, z + s + 0.06), color)
			_: # Hose
				line.block(Vector3(0.05, 0.16, 0.4), Vector3(0, -0.1, z), color)
				for s: float in [-0.11, 0.11]:
					line.block(Vector3(0.05, 0.45, 0.16), Vector3(0, -0.36, z + s), color)
	line.commit(root)
	_swing.append(root)


func _control(c: Vector3) -> void:
	var poly := LowPoly.new(83)
	for side: float in [-1.0, 1.0]:
		for x: float in [-3.0, 2.8]:
			var desk := Vector3(c.x + x, 0, side * 3.5)
			var out := -side
			# Schirme auf dem Pult
			for k in 2:
				var at := desk + Vector3(-0.38 + k * 0.76, 1.72, side * 0.12)
				poly.block(Vector3(0.7, 0.6, 0.36), at, DARK)
				poly.block(Vector3(0.62, 0.52, 0.02), at + Vector3(0, 0, out * 0.18), BRASS)
				_screen(at + Vector3(0, 0, out * 0.2), Vector2(0.52, 0.44), side, k if x < 0 else 1 - k)
			# Knöpfe, Regler
			for k in 14:
				var glow: Color = [Color(1.7, 0.4, 0.35), Color(0.4, 1.6, 0.6), Color(1.7, 1.3, 0.4), Color(0.4, 1.0, 1.8)][(k * 3 + int(x)) % 4]
				poly.block(Vector3(0.065, 0.065, 0.03), desk + Vector3(-0.68 + (k % 7) * 0.225, 0.62 - (k / 7) * 0.2, out * 0.42), glow, Vector3.ZERO, true)
			poly.block(Vector3(1.66, 0.08, 0.95), desk + Vector3(0, 1.42, 0), BRASS.darkened(0.15))
	# Uhren mit Zeigern zwischen den Pulten
	for side: float in [-1.0, 1.0]:
		for k in 3:
			_gauge(poly, Vector3(c.x - 1.0 + k * 1.0, 2.75, side * 3.9), side, 0.33 if k == 1 else 0.25)
	# Seekarte mit Kurs und Zirkel
	var chart := Vector3(c.x - 0.5, 1.03, 3.2)
	for k in 6:
		poly.block(Vector3(0.2, 0.012, 0.03), chart + Vector3(-0.65 + k * 0.25, 0, -0.18 + 0.08 * (k % 3)), Color(0.85, 0.2, 0.18), Vector3(0, 0.4 - k * 0.15, 0))
	poly.cone(0.2, 0.2, 0.01, chart + Vector3(0.45, 0, 0.18), Color(0.45, 0.7, 0.6), 9)
	poly.cone(0.13, 0.13, 0.01, chart + Vector3(-0.5, 0, 0.22), Color(0.45, 0.7, 0.6), 7)
	# Sehrohr mit Griffen
	var scope := Vector3(c.x, 1.6, -2.62)
	for x: float in [-0.42, 0.42]:
		poly.block(Vector3(0.36, 0.07, 0.07), scope + Vector3(x, -0.05, 0), DARK)
		poly.block(Vector3(0.14, 0.1, 0.1), scope + Vector3(x * 1.2, -0.05, 0), Color(0.86, 0.2, 0.16))
	poly.cone(0.12, 0.09, 0.14, scope + Vector3(0, 0.04, 0.1), BRASS, 10, Vector3(PI / 2.0, 0, 0))
	for y: float in [0.6, 2.4, 3.5]:
		poly.cone(0.26, 0.26, 0.1, Vector3(c.x, y, -2.9), BRASS, 14)
	# Steuerrad an der hinteren Wand
	poly.commit(self)


func _screen(at: Vector3, size: Vector2, side: float, mode: int) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var material := ShaderMaterial.new()
	material.shader = RadarShader
	material.set_shader_parameter(&"mode", mode)
	material.set_shader_parameter(&"tint", Color(0.3, 1.0, 0.55) if mode == 0 else Color(0.4, 0.8, 1.0))
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material
	node.position = at
	node.rotation.y = 0.0 if side < 0 else PI
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Rundes Instrument an einer Seitenwand; der Zeiger zittert. Reine Deko, deshalb ohne roten Bereich: Es soll nicht nach
## einem Druckmesser aussehen.
func _gauge(poly: LowPoly, at: Vector3, side: float, radius: float) -> void:
	var out := Vector3(0, 0, -side)
	var turn := Vector3(-side * PI / 2.0, 0, 0)
	poly.cone(radius, radius, 0.1, at, BRASS, 18, turn)
	poly.cone(radius * 0.86, radius * 0.86, 0.02, at + out * 0.1, Color(0.95, 0.93, 0.84), 18, turn)
	for k in 7:
		var a := lerpf(-2.0, 2.0, k / 6.0)
		poly.block(Vector3(0.025, radius * 0.18, 0.02), at + out * 0.125 + Vector3(sin(a), cos(a), 0) * radius * 0.7, DARK, Vector3(0, 0, -a))
	var needle := Node3D.new()
	needle.position = at + out * 0.14
	add_child(needle)
	var hand := LowPoly.new(1)
	hand.block(Vector3(0.028, radius * 0.72, 0.015), Vector3(0, radius * 0.3, 0), Color(0.85, 0.15, 0.12))
	hand.cone(0.04, 0.04, 0.03, Vector3.ZERO, DARK, 8, turn)
	hand.commit(needle, false)
	_needles.append(needle)


func _engine(c: Vector3) -> void:
	var poly := LowPoly.new(84)
	for side: float in [-1.0, 1.0]:
		var z := side * 3.0
		var front := z - side * 0.72
		poly.block(Vector3(6.5, 0.12, 1.5), Vector3(c.x, 1.62, z), BRASS.darkened(0.1))
		poly.block(Vector3(6.42, 0.5, 0.03), Vector3(c.x, 0.95, front), COLORS[3].darkened(0.15))
		for k in 6:
			var x := c.x - 2.6 + k * 1.04
			poly.cone(0.27, 0.27, 0.36, Vector3(x, 1.66, z), STEEL.darkened(0.15), 12)
			poly.cone(0.3, 0.3, 0.06, Vector3(x, 1.86, z), BRASS, 12)
			for s: float in [-0.32, 0.32]:
				poly.block(Vector3(0.09, 0.09, 0.06), Vector3(x + s, 1.32, front), DARK)
			poly.block(Vector3(0.3, 0.3, 0.04), Vector3(x, 0.95, front - side * 0.01), DARK)
			poly.block(Vector3(0.2, 0.2, 0.05), Vector3(x, 0.95, front - side * 0.012), Color(1.8, 0.85, 0.3), Vector3.ZERO, true)
			var piston := Node3D.new()
			piston.position = Vector3(x, 2.3, z)
			add_child(piston)
			var rod := LowPoly.new(1)
			rod.cone(0.09, 0.09, 0.5, Vector3(0, -0.45, 0), Color(0.8, 0.82, 0.88), 9)
			rod.cone(0.2, 0.2, 0.2, Vector3.ZERO, Color(0.86, 0.2, 0.16) if k % 2 else COLORS[3], 12)
			rod.commit(piston)
			_pistons.append(piston)
		for k in 3:
			_gauge(poly, Vector3(c.x - 2.2 + k * 2.2, 3.1, side * 3.9), side, 0.28)
	# Warnfass und Werkzeugkasten in der Ecke
	var stern := Rules.room_end(Rules.ROOMS.size() - 1)
	poly.block(Vector3(0.1, 0.5, 0.9), Vector3(stern - 1.02, 1.0, -3.0), DARK)
	for k in 3:
		poly.block(Vector3(0.05, 0.12, 0.12), Vector3(stern - 1.08, 1.05, -3.25 + k * 0.25), [Color(1.7, 0.4, 0.35), Color(1.7, 1.3, 0.4), Color(0.4, 1.6, 0.6)][k], Vector3.ZERO, true)
	for k in 4:
		poly.cone(0.28, 0.28, 0.06, Vector3(stern - 1.9 + k * 0.45, 0.5, 0), BRASS, 14, Vector3(0, 0, -PI / 2.0))
	poly.commit(self)
