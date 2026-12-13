extends RefCounted
## Objekte für das Versteckspiel: Hofkram, in den man sich verwandeln kann.
## Jede Art hat eine Hüllbox (size, Unterkante bei y = 0) und Bauteile für die Optik.
## Bauteil: [Form ("box" / "cyl" / "ball"), Größe, Mittelpunkt, Farbe]
## Optional dahinter: Art der Oberfläche (SurfaceMaterial.Kind), sonst schlichte Farbe.
## Bei "cyl" ist Größe = (Radius, Höhe, -), bei "ball" = (Radius, Höhe, -).

const KINDS: Array[Dictionary] = [
	{ "name": "Kiste", "size": Vector3(1.0, 1.0, 1.0), "parts": [
		["box", Vector3(1.0, 1.0, 1.0), Vector3(0, 0.5, 0), Color(0.62, 0.43, 0.24)],
		["box", Vector3(1.04, 0.12, 1.04), Vector3(0, 0.9, 0), Color(0.45, 0.3, 0.16)],
		["box", Vector3(1.04, 0.12, 1.04), Vector3(0, 0.1, 0), Color(0.45, 0.3, 0.16)],
	] },
	{ "name": "Fass", "size": Vector3(0.9, 1.1, 0.9), "parts": [
		["cyl", Vector3(0.45, 1.1, 0), Vector3(0, 0.55, 0), Color(0.55, 0.32, 0.18)],
		["cyl", Vector3(0.47, 0.08, 0), Vector3(0, 0.85, 0), Color(0.3, 0.3, 0.32)],
		["cyl", Vector3(0.47, 0.08, 0), Vector3(0, 0.25, 0), Color(0.3, 0.3, 0.32)],
	] },
	{ "name": "Heuballen", "size": Vector3(1.5, 0.9, 1.0), "parts": [
		["box", Vector3(1.5, 0.9, 1.0), Vector3(0, 0.45, 0), Color(0.88, 0.76, 0.36)],
		["box", Vector3(0.06, 0.92, 1.02), Vector3(-0.4, 0.45, 0), Color(0.6, 0.45, 0.2)],
		["box", Vector3(0.06, 0.92, 1.02), Vector3(0.4, 0.45, 0), Color(0.6, 0.45, 0.2)],
	] },
	{ "name": "Kürbis", "size": Vector3(0.8, 0.75, 0.8), "parts": [
		["ball", Vector3(0.4, 0.62, 0), Vector3(0, 0.31, 0), Color(0.95, 0.5, 0.1)],
		["box", Vector3(0.08, 0.16, 0.08), Vector3(0, 0.68, 0), Color(0.3, 0.45, 0.15)],
	] },
	{ "name": "Sack", "size": Vector3(0.6, 0.8, 0.5), "parts": [
		["box", Vector3(0.6, 0.68, 0.5), Vector3(0, 0.34, 0), Color(0.82, 0.74, 0.58)],
		["box", Vector3(0.3, 0.14, 0.26), Vector3(0, 0.74, 0), Color(0.72, 0.64, 0.48)],
	] },
	{ "name": "Eimer", "size": Vector3(0.6, 0.5, 0.6), "parts": [
		["cyl", Vector3(0.3, 0.5, 0), Vector3(0, 0.25, 0), Color(0.62, 0.66, 0.7)],
		["cyl", Vector3(0.24, 0.04, 0), Vector3(0, 0.49, 0), Color(0.25, 0.4, 0.6)],
	] },
	{ "name": "Busch", "size": Vector3(1.3, 1.1, 1.3), "parts": [
		["ball", Vector3(0.65, 1.0, 0), Vector3(0, 0.5, 0), Color(0.3, 0.58, 0.25)],
		["ball", Vector3(0.4, 0.6, 0), Vector3(0.3, 0.75, 0.15), Color(0.36, 0.66, 0.3)],
	] },
	{ "name": "Milchkanne", "size": Vector3(0.5, 0.9, 0.5), "parts": [
		["cyl", Vector3(0.25, 0.65, 0), Vector3(0, 0.33, 0), Color(0.8, 0.82, 0.85)],
		["cyl", Vector3(0.13, 0.2, 0), Vector3(0, 0.75, 0), Color(0.8, 0.82, 0.85)],
		["cyl", Vector3(0.16, 0.06, 0), Vector3(0, 0.87, 0), Color(0.55, 0.58, 0.62)],
	] },
	{ "name": "Holzstapel", "size": Vector3(1.3, 0.7, 0.8), "parts": [
		["box", Vector3(1.3, 0.22, 0.8), Vector3(0, 0.11, 0), Color(0.5, 0.34, 0.2)],
		["box", Vector3(1.25, 0.22, 0.7), Vector3(0.02, 0.34, 0), Color(0.58, 0.4, 0.24)],
		["box", Vector3(1.2, 0.22, 0.6), Vector3(-0.03, 0.57, 0), Color(0.5, 0.34, 0.2)],
	] },
	{ "name": "Gießkanne", "size": Vector3(0.6, 0.45, 0.35), "parts": [
		["cyl", Vector3(0.17, 0.35, 0), Vector3(0, 0.18, 0), Color(0.3, 0.6, 0.35)],
		["box", Vector3(0.32, 0.06, 0.06), Vector3(0.25, 0.3, 0), Color(0.3, 0.6, 0.35)],
		["box", Vector3(0.06, 0.12, 0.25), Vector3(0, 0.4, 0), Color(0.25, 0.5, 0.3)],
	] },
	{ "name": "Reifen", "size": Vector3(1.0, 0.4, 1.0), "parts": [
		["cyl", Vector3(0.5, 0.4, 0), Vector3(0, 0.2, 0), Color(0.13, 0.13, 0.14)],
		["cyl", Vector3(0.28, 0.42, 0), Vector3(0, 0.2, 0), Color(0.35, 0.35, 0.38)],
	] },
	{ "name": "Rundballen", "size": Vector3(1.2, 1.1, 1.2), "parts": [
		["cyl", Vector3(0.6, 1.1, 0), Vector3(0, 0.55, 0), Color(0.86, 0.74, 0.38)],
		["cyl", Vector3(0.62, 0.08, 0), Vector3(0, 0.55, 0), Color(0.7, 0.55, 0.25)],
	] },
	{ "name": "Kohlkopf", "size": Vector3(0.6, 0.5, 0.6), "parts": [
		["ball", Vector3(0.3, 0.5, 0), Vector3(0, 0.25, 0), Color(0.55, 0.75, 0.4)],
		["ball", Vector3(0.2, 0.35, 0), Vector3(0, 0.3, 0), Color(0.7, 0.85, 0.5)],
	] },
	{ "name": "Hundehütte", "size": Vector3(1.0, 1.0, 1.2), "parts": [
		["box", Vector3(0.9, 0.7, 1.1), Vector3(0, 0.35, 0), Color(0.7, 0.45, 0.28)],
		["box", Vector3(1.0, 0.2, 1.2), Vector3(0, 0.8, 0), Color(0.6, 0.2, 0.18)],
		["box", Vector3(0.7, 0.15, 1.0), Vector3(0, 0.95, 0), Color(0.6, 0.2, 0.18)],
		["box", Vector3(0.35, 0.4, 0.05), Vector3(0, 0.25, 0.55), Color(0.15, 0.1, 0.08)],
	] },
	# Am Ende: Bäume (und der Hühnerstall) stehen an festen Plätzen und werden nicht mit verteilt (SCATTERED).
	# "top": zweite Hüllbox [Mitte, Größe] für die Krone, sonst könnte man auf dem Stamm stehen.
	{ "name": "Baum", "size": Vector3(0.5, 2.4, 0.5),
		"top": [Vector3(0, 3.0, 0), Vector3(2.4, 1.8, 2.4)], "parts": [
		["box", Vector3(0.5, 2.4, 0.5), Vector3(0, 1.2, 0), Color(0.42, 0.3, 0.2), SurfaceMaterial.Kind.WOOD],
		["box", Vector3(2.4, 1.8, 2.4), Vector3(0, 3.0, 0), Color(0.28, 0.55, 0.25), SurfaceMaterial.Kind.FOLIAGE],
	] },
	# Der Hühnerstall, das kleinste Haus auf dem Hof: steht genau einmal (fest, ungedreht) und sieht
	# aus wie die übrigen Gebäude (verstecken.gd, _building). "top" ist das Dach.
	{ "name": "Hühnerstall", "size": Vector3(4.0, 2.2, 3.0),
		"top": [Vector3(0, 2.7, 0), Vector3(4.6, 1.0, 3.6)], "parts": [
		["box", Vector3(4.0, 2.2, 3.0), Vector3(0, 1.1, 0), Color(0.85, 0.75, 0.55), SurfaceMaterial.Kind.PLASTER],
		["box", Vector3(4.6, 0.5, 3.6), Vector3(0, 2.45, 0), Color(0.5, 0.3, 0.22)],
		["box", Vector3(2.8, 0.5, 1.5), Vector3(0, 2.95, 0), Color(0.5, 0.3, 0.22)],
		["box", Vector3(1.2, 2.0, 0.05), Vector3(0, 1.0, 1.52), Color(0.3, 0.2, 0.14)],
		["box", Vector3(0.9, 0.8, 0.05), Vector3(-4.0 / 3.0, 1.32, 1.52), Color(0.55, 0.75, 0.9)],
		["box", Vector3(0.9, 0.8, 0.05), Vector3(4.0 / 3.0, 1.32, 1.52), Color(0.55, 0.75, 0.9)],
	] },
]
## So viele Arten (von vorn) liegen zufällig verteilt auf dem Hof.
const SCATTERED := 14
const TREE := 14
const HUT := 15

static var _materials: Dictionary = {}


## Optik einer Objektart (ohne Kollision).
static func build_visual(kind: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	for part: Array in KINDS[kind]["parts"]:
		var mi := MeshInstance3D.new()
		var size: Vector3 = part[1]
		match part[0]:
			"box":
				var mesh := BoxMesh.new()
				mesh.size = size
				mi.mesh = mesh
			"cyl":
				var mesh := CylinderMesh.new()
				mesh.top_radius = size.x
				mesh.bottom_radius = size.x
				mesh.height = size.y
				mesh.radial_segments = 12
				mesh.rings = 0
				mi.mesh = mesh
			"ball":
				var mesh := SphereMesh.new()
				mesh.radius = size.x
				mesh.height = size.y
				mesh.radial_segments = 12
				mesh.rings = 6
				mi.mesh = mesh
		mi.position = part[2]
		mi.material_override = SurfaceMaterial.make(part[3], part[4], 0.0) if part.size() > 4 else material(part[3])
		root.add_child(mi)
	return root


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		_materials[color] = mat
	return _materials[color]
