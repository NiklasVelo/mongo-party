extends RefCounted
## Die beiden Riesen von Kaiju-Alarm, eigene Entwürfe: der Baustellen-Mecha (wandelnde Baumaschine mit Helm,
## Baggerschaufel und Abrissbirne) und das Tiefseeungetüm (Korallen, Seepocken, Laterne an der Stirn).

const LowPoly := preload("res://minigames/shared/low_poly.gd")

const YELLOW := Color(0.98, 0.74, 0.2)
const DARK := Color(0.2, 0.2, 0.26)
const STEEL := Color(0.62, 0.66, 0.74)
## Laterne an der Stirn des Ungetüms, vom Knoten „Head“ aus (Ende der Angel in monster())
const LANTERN := Vector3(0, 0.62, -0.57)
const LAMP := Color(2.6, 2.2, 1.2)


## Höhe rund 12 m bei Maßstab 1, der Pilot sitzt offen in der Brust (0 / 7,2 / -0,9). Die Knoten LegL, LegR,
## ArmL und ArmR schwingen beim Laufen, ArmR schlägt zu.
static func mecha(color: Color) -> Node3D:
	var root := Node3D.new()
	var paint := color.lerp(Color(0.95, 0.92, 0.88), 0.1)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR" # noloc
		leg.position = Vector3(side * 1.6, 5.6, 0)
		root.add_child(leg)
		var poly := LowPoly.new(1)
		poly.rock(Vector3(0.95, 0.95, 0.95), Vector3.ZERO, DARK, 0.0, 10)
		poly.block(Vector3(1.3, 2.3, 1.4), Vector3(0, -1.3, 0), STEEL)
		poly.block(Vector3(1.6, 1.3, 0.5), Vector3(0, -1.0, -0.75), paint)
		poly.cone(0.7, 0.7, 1.7, Vector3(-0.85, -2.65, 0), DARK, 10, Vector3(0, 0, -PI / 2.0))
		poly.block(Vector3(1.6, 2.1, 1.7), Vector3(0, -3.9, 0), YELLOW)
		for k in 3:
			poly.block(Vector3(0.32, 2.12, 0.05), Vector3(-0.55 + k * 0.55, -3.9, -0.87), DARK, Vector3(0, 0, 0.35))
		poly.cone(0.16, 0.16, 2.6, Vector3(0, -4.6, 0.95), STEEL.lightened(0.2), 7) # Hydraulik
		poly.block(Vector3(2.0, 0.75, 3.2), Vector3(0, -5.22, -0.35), DARK) # Kettenschuh
		for k in 5:
			poly.cone(0.34, 0.34, 2.12, Vector3(-1.06, -5.25, -1.5 + k * 0.6), STEEL.darkened(0.2), 8, Vector3(0, 0, -PI / 2.0))
		poly.block(Vector3(1.7, 0.3, 2.6), Vector3(0, -4.78, -0.35), paint)
		poly.commit(leg)
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0.0 else "ArmR" # noloc
		arm.position = Vector3(side * 3.45, 9.4, 0)
		root.add_child(arm)
		var limb := LowPoly.new(2)
		limb.rock(Vector3(1.25, 1.15, 1.3), Vector3(side * 0.15, 0.25, 0), paint, 0.0, 10)
		limb.block(Vector3(1.9, 0.28, 2.2), Vector3(side * 0.2, 0.9, 0), YELLOW)
		limb.block(Vector3(0.95, 2.4, 1.0), Vector3(side * 0.2, -1.4, 0), STEEL)
		limb.cone(0.62, 0.62, 1.4, Vector3(side * 0.2 - 0.7, -2.5, 0), DARK, 9, Vector3(0, 0, -PI / 2.0))
		limb.block(Vector3(1.25, 1.7, 1.3), Vector3(side * 0.2, -3.3, -0.15), paint)
		if side < 0.0: # Baggerschaufel
			limb.block(Vector3(2.4, 0.3, 1.9), Vector3(-0.2, -4.3, -0.4), YELLOW)
			limb.block(Vector3(2.4, 1.7, 0.3), Vector3(-0.2, -5.0, 0.5), YELLOW, Vector3(0.2, 0, 0))
			for x: float in [-1.35, 0.95]:
				limb.block(Vector3(0.2, 1.6, 1.8), Vector3(x, -5.0, -0.35), YELLOW.darkened(0.12))
			limb.block(Vector3(2.4, 0.26, 1.7), Vector3(-0.2, -5.8, -0.3), YELLOW.darkened(0.2))
			for k in 5:
				limb.cone(0.2, 0.05, 0.75, Vector3(-1.2 + k * 0.5, -5.75, -1.1), STEEL.lightened(0.25), 4, Vector3(-PI / 2.0, 0, 0))
		else: # Abrissbirne
			limb.cone(0.3, 0.3, 0.6, Vector3(0.2, -4.6, -0.15), DARK, 8)
			limb.rock(Vector3(1.3, 1.3, 1.3), Vector3(0.2, -5.4, -0.2), Color(0.32, 0.32, 0.4), 0.04, 12)
			limb.cone(1.36, 1.36, 0.3, Vector3(0.2, -5.55, -0.2), YELLOW, 12)
		limb.commit(arm)
	var body := LowPoly.new(3)
	body.cone(1.5, 1.2, 1.1, Vector3(0, 5.3, 0), DARK, 10) # Drehkranz
	body.block(Vector3(3.9, 0.8, 2.6), Vector3(0, 6.2, 0.1), YELLOW)
	for k in 8:
		body.block(Vector3(0.28, 0.82, 0.05), Vector3(-1.7 + k * 0.49, 6.2, -1.23), DARK, Vector3(0, 0, 0.5))
	# Brust: links und rechts der offenen Kanzel
	body.block(Vector3(5.2, 3.4, 1.7), Vector3(0, 8.3, 0.75), paint)
	for side: float in [-1.0, 1.0]:
		body.block(Vector3(1.35, 3.0, 1.7), Vector3(side * 1.95, 8.2, -0.75), paint)
		body.block(Vector3(0.95, 0.7, 0.12), Vector3(side * 1.95, 9.1, -1.64), DARK)
		body.block(Vector3(0.75, 0.5, 0.16), Vector3(side * 1.95, 9.1, -1.66), LAMP, Vector3.ZERO, true)
		for k in 3:
			body.block(Vector3(0.95, 0.12, 0.1), Vector3(side * 1.95, 8.2 - k * 0.32, -1.63), DARK)
		body.block(Vector3(0.16, 2.3, 0.16), Vector3(side * 1.2, 8.7, -1.62), YELLOW) # Überrollbügel
		body.cone(0.36, 0.3, 2.6, Vector3(side * 1.5, 9.4, 1.75), DARK, 9) # Auspuff
		body.cone(0.42, 0.42, 0.2, Vector3(side * 1.5, 12.0, 1.75), STEEL, 9)
	body.block(Vector3(2.56, 0.18, 0.18), Vector3(0, 9.85, -1.62), YELLOW)
	body.block(Vector3(2.5, 0.35, 1.6), Vector3(0, 6.85, -0.85), DARK)
	body.block(Vector3(2.5, 0.75, 0.16), Vector3(0, 7.0, -1.66), YELLOW)
	body.block(Vector3(3.4, 2.4, 1.0), Vector3(0, 8.2, 1.95), DARK) # Motor hinten
	for k in 4:
		body.block(Vector3(3.0, 0.2, 0.12), Vector3(0, 7.4 + k * 0.52, 2.48), YELLOW)
	# Kopf mit Bauhelm und Stirnlampe
	body.cone(0.7, 0.7, 0.5, Vector3(0, 9.95, 0.2), DARK, 9)
	body.block(Vector3(1.9, 1.15, 1.6), Vector3(0, 10.95, 0.1), STEEL)
	for side: float in [-1.0, 1.0]:
		body.cone(0.32, 0.32, 0.16, Vector3(side * 0.46, 10.95, -0.68), DARK, 10, Vector3(-PI / 2.0, 0, 0))
		body.block(Vector3(0.36, 0.36, 0.1), Vector3(side * 0.46, 10.95, -0.86), Color(0.7, 2.0, 2.2), Vector3(0, 0, 0.78), true)
	body.block(Vector3(1.1, 0.14, 0.1), Vector3(0, 10.5, -0.74), DARK)
	body.cone(1.55, 1.5, 0.18, Vector3(0, 11.45, 0), YELLOW, 14)
	body.rock(Vector3(1.22, 0.95, 1.22), Vector3(0, 11.6, 0.05), YELLOW, 0.0, 12)
	body.block(Vector3(0.36, 0.3, 2.3), Vector3(0, 12.42, 0.05), YELLOW.darkened(0.12))
	body.block(Vector3(0.6, 0.5, 0.3), Vector3(0, 12.0, -1.2), DARK)
	body.block(Vector3(0.42, 0.34, 0.2), Vector3(0, 12.0, -1.32), LAMP, Vector3.ZERO, true)
	body.commit(root)
	return root


## Verkleidung an der Riesenfigur (Maße der Figur vor der Vergrößerung). Liefert den Schwanz zum Wedeln.
static func monster(model: Node3D, root: Node3D, color: Color) -> void:
	var skin := color.darkened(0.12)
	var glow := Color(0.7, 2.3, 2.0)
	var corals: Array[Color] = [Color(1.0, 0.5, 0.45), Color(1.0, 0.76, 0.4), Color(0.72, 0.5, 0.92)]
	var back := LowPoly.new(5)
	var rng := back.rng
	for i in 11: # Korallenstöcke auf Rücken und Schultern
		var foot := Vector3(rng.randf_range(-0.26, 0.26), rng.randf_range(0.8, 1.32), 0.2)
		if i < 4:
			foot = Vector3((0.3 + 0.12 * (i % 2)) * (1 if i < 2 else -1), 1.33, 0.0 + 0.1 * (i % 2))
		_coral(back, foot, Vector3(foot.x * 1.6, 0.55, 0.8 if i >= 4 else 0.25).normalized(), rng.randf_range(0.18, 0.32), corals[i % 3])
	for i in 9: # Seepocken
		back.cone(0.05, 0.03, 0.05, Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.72, 1.3), 0.2), Color(0.92, 0.88, 0.8), 6, Vector3(PI / 2.0, 0, 0))
	for i in 5: # Bauchschilde
		back.block(Vector3(0.46 - 0.04 * absf(i - 2), 0.105, 0.05), Vector3(0, 0.74 + i * 0.125, -0.21), Color(0.95, 0.88, 0.72).darkened(0.05 * (i % 2)))
	for side: float in [-1.0, 1.0]: # Leuchtpunkte an den Flanken
		for i in 4:
			back.block(Vector3(0.03, 0.05, 0.05), Vector3(side * 0.315, 0.78 + i * 0.15, 0.0), glow, Vector3(0.78, 0, 0), true)
	back.commit(root)
	# Schwanz mit breiter Flosse
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0, 0.8, 0.2)
	root.add_child(tail)
	var poly := LowPoly.new(6)
	for i in 6:
		var at := Vector3(0, -0.08 * i + 0.012 * i * i, 0.06 + i * 0.17)
		var wide := 0.19 - i * 0.024
		poly.rock(Vector3(wide, wide * 0.85, 0.15), at, skin.darkened(0.05 * (i % 2)), 0.0, 9)
		if i < 5:
			poly.cone(0.045, 0.0, 0.16, at + Vector3(0, wide * 0.7, 0), corals[i % 3], 5, Vector3(0.5, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.36, 0.035, 0.22), Vector3(side * 0.16, -0.17, 1.08), corals[2], Vector3(0, side * 0.75, side * 0.2))
		poly.block(Vector3(0.2, 0.03, 0.16), Vector3(side * 0.3, -0.13, 1.2), corals[0], Vector3(0, side * 0.75, side * 0.2))
	poly.commit(tail)
	# Klauen und Schwimmhäute
	for arm in ["ArmL", "ArmR"]: # noloc
		var holder: Node3D = model.get_node(arm)
		var claw := LowPoly.new(7)
		for k in 3:
			claw.cone(0.04, 0.0, 0.2, Vector3(-0.07 + k * 0.07, -0.53, -0.08), Color(0.97, 0.94, 0.84), 5, Vector3(PI + 0.5, 0, 0))
		claw.block(Vector3(0.03, 0.34, 0.2), Vector3(0, -0.3, 0.16), corals[2], Vector3(0.25, 0, 0))
		claw.commit(holder)
	# Kopf: Glubschaugen, Unterkiefer mit Hauern, Kiemenfächer und Laterne an der Stirn
	var head: Node3D = model.get_node("Head")
	var face := LowPoly.new(8)
	for side: float in [-1.0, 1.0]:
		face.rock(Vector3(0.1, 0.1, 0.07), Vector3(side * 0.14, 0.2, -0.25), Color(1.0, 0.95, 0.7), 0.0, 9)
		face.block(Vector3(0.06, 0.09, 0.03), Vector3(side * 0.13, 0.195, -0.315), Color(1.7, 0.75, 0.2), Vector3.ZERO, true)
		face.block(Vector3(0.24, 0.05, 0.1), Vector3(side * 0.14, 0.3, -0.27), skin.darkened(0.3), Vector3(0, 0, side * 0.3))
		face.cone(0.04, 0.0, 0.16, Vector3(side * 0.17, 0.0, -0.31), Color(0.97, 0.94, 0.84), 5, Vector3(0.15, 0, 0))
		for k in 4: # Kiemenfächer
			face.block(Vector3(0.24, 0.05, 0.03), Vector3(side * 0.34, 0.06 + k * 0.09, 0.04), corals[k % 3], Vector3(0, side * 0.45, side * (-0.35 + k * 0.28)))
	face.block(Vector3(0.44, 0.1, 0.16), Vector3(0, -0.02, -0.26), skin.darkened(0.18))
	for k in 4:
		face.cone(0.025, 0.0, 0.07, Vector3(-0.09 + k * 0.06, 0.03, -0.32), Color(0.97, 0.94, 0.84), 4)
	var last := Vector3(0, 0.42, -0.08)
	for k in 5: # Angel mit Laterne
		var next := last + Vector3(0, 0.12 - k * 0.035, -0.05 - k * 0.022)
		var way := next - last
		face.box(Vector3(0.035, way.length() + 0.01, 0.035), Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), (last + next) / 2.0), skin.darkened(0.25))
		last = next
	face.block(Vector3.ONE * 0.11, last - Vector3(0, 0.05, 0.02), glow, Vector3(0.6, 0.6, 0), true)
	face.commit(head)


## Verzweigter Korallenast.
static func _coral(poly: LowPoly, foot: Vector3, dir: Vector3, long: float, color: Color) -> void:
	var rng := poly.rng
	var turn := Basis(Quaternion(Vector3.UP, dir)).get_euler()
	poly.cone(0.055, 0.035, long, foot, color, 5, turn)
	var tip := foot + dir * long
	for k in 3:
		var aim := (dir + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.2, 0.8), rng.randf_range(-0.5, 0.5))).normalized()
		var from := foot + dir * long * (0.5 + 0.22 * k)
		poly.cone(0.035, 0.014, long * 0.55, from, color.lightened(0.12), 5, Basis(Quaternion(Vector3.UP, aim)).get_euler())
	poly.rock(Vector3.ONE * 0.035, tip, color.lightened(0.3), 0.0, 5)
