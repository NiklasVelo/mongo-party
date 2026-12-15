extends RefCounted
## Objekte für das Versteckspiel: Hof-, Wald- und Stadtkram, in den man sich verwandeln kann.
## Jede Art hat eine Hüllbox (size, Unterkante bei y = 0) und Bauteile für die Optik.
## Bauteil: [Form ("box" / "cyl" / "ball"), Größe, Mittelpunkt, Farbe]
## Optional dahinter: Art der Oberfläche (SurfaceMaterial.Kind), sonst schlichte Farbe.
## Bei "cyl" ist Größe = (Radius, Höhe, -), bei "ball" = (Radius, Höhe, -),
## bei "cone" = (Radius unten, Höhe, Radius oben).
## Optional "boxes": Liste [Mitte, Größe] als Kollision statt der Hüllbox (große Hindernisse).
##
## Große Hindernisse (Gebäude, Silo, Felsbrocken …) baut die Karte selbst und meldet sie beim
## Bauen mit add_extra als weitere Arten an (Nummern ab KINDS.size()). Jeder Rechner baut
## dieselbe Karte, die Nummern sind also überall gleich. Zugriff immer über info() und count().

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
	# --- Wald (maps.gd, Karte „Wald“) ---
	# Tanne: steht wie der Baum an festen Plätzen, Krone als zweite Hüllbox.
	{ "name": "Tanne", "size": Vector3(0.4, 1.4, 0.4),
		"top": [Vector3(0, 2.8, 0), Vector3(2.4, 2.8, 2.4)], "parts": [
		["box", Vector3(0.4, 1.4, 0.4), Vector3(0, 0.7, 0), Color(0.38, 0.27, 0.18), SurfaceMaterial.Kind.WOOD],
		["cyl", Vector3(1.2, 1.0, 0), Vector3(0, 1.9, 0), Color(0.16, 0.38, 0.22), SurfaceMaterial.Kind.FOLIAGE],
		["cyl", Vector3(0.85, 1.0, 0), Vector3(0, 2.8, 0), Color(0.18, 0.42, 0.24), SurfaceMaterial.Kind.FOLIAGE],
		["cyl", Vector3(0.45, 1.0, 0), Vector3(0, 3.7, 0), Color(0.2, 0.46, 0.26), SurfaceMaterial.Kind.FOLIAGE],
	] },
	{ "name": "Baumstumpf", "size": Vector3(0.8, 0.6, 0.8), "parts": [
		["cyl", Vector3(0.4, 0.55, 0), Vector3(0, 0.275, 0), Color(0.45, 0.32, 0.2)],
		["cyl", Vector3(0.33, 0.06, 0), Vector3(0, 0.57, 0), Color(0.82, 0.68, 0.46)],
	] },
	{ "name": "Felsen", "size": Vector3(1.4, 0.9, 1.4), "parts": [
		["ball", Vector3(0.7, 0.9, 0), Vector3(0, 0.45, 0), Color(0.55, 0.55, 0.53)],
		["ball", Vector3(0.38, 0.5, 0), Vector3(0.35, 0.5, -0.2), Color(0.62, 0.62, 0.6)],
	] },
	{ "name": "Pilz", "size": Vector3(0.7, 0.8, 0.7), "parts": [
		["cyl", Vector3(0.12, 0.55, 0), Vector3(0, 0.275, 0), Color(0.94, 0.92, 0.85)],
		["ball", Vector3(0.35, 0.4, 0), Vector3(0, 0.6, 0), Color(0.85, 0.15, 0.12)],
		["ball", Vector3(0.06, 0.06, 0), Vector3(0.14, 0.76, 0.1), Color(1, 1, 1)],
		["ball", Vector3(0.06, 0.06, 0), Vector3(-0.12, 0.75, -0.12), Color(1, 1, 1)],
	] },
	{ "name": "Farn", "size": Vector3(1.1, 0.7, 1.1), "parts": [
		["ball", Vector3(0.55, 0.5, 0), Vector3(0, 0.25, 0), Color(0.26, 0.52, 0.22)],
		["ball", Vector3(0.3, 0.5, 0), Vector3(0.15, 0.45, -0.1), Color(0.32, 0.6, 0.26)],
	] },
	{ "name": "Laubhaufen", "size": Vector3(1.3, 0.6, 1.3), "parts": [
		["ball", Vector3(0.65, 0.6, 0), Vector3(0, 0.3, 0), Color(0.78, 0.45, 0.16)],
		["ball", Vector3(0.35, 0.35, 0), Vector3(-0.25, 0.42, 0.2), Color(0.86, 0.6, 0.2)],
	] },
	# --- Stadt (maps.gd, Karte „Stadt“) ---
	{ "name": "Mülltonne", "size": Vector3(0.7, 1.1, 0.7), "parts": [
		["box", Vector3(0.65, 1.0, 0.65), Vector3(0, 0.5, 0), Color(0.2, 0.32, 0.24)],
		["box", Vector3(0.7, 0.1, 0.7), Vector3(0, 1.05, 0), Color(0.15, 0.24, 0.18)],
	] },
	{ "name": "Hydrant", "size": Vector3(0.45, 0.8, 0.45), "parts": [
		["cyl", Vector3(0.17, 0.65, 0), Vector3(0, 0.325, 0), Color(0.85, 0.12, 0.1)],
		["ball", Vector3(0.19, 0.24, 0), Vector3(0, 0.66, 0), Color(0.85, 0.12, 0.1)],
		["box", Vector3(0.45, 0.1, 0.1), Vector3(0, 0.45, 0), Color(0.7, 0.7, 0.72)],
	] },
	{ "name": "Briefkasten", "size": Vector3(0.5, 1.2, 0.4), "parts": [
		["box", Vector3(0.1, 0.6, 0.1), Vector3(0, 0.3, 0), Color(0.3, 0.3, 0.32)],
		["box", Vector3(0.5, 0.6, 0.4), Vector3(0, 0.9, 0), Color(0.98, 0.78, 0.1)],
		["box", Vector3(0.3, 0.04, 0.02), Vector3(0, 1.05, 0.21), Color(0.1, 0.1, 0.1)],
	] },
	{ "name": "Parkbank", "size": Vector3(1.8, 0.9, 0.6), "parts": [
		["box", Vector3(1.8, 0.08, 0.5), Vector3(0, 0.45, 0), Color(0.6, 0.4, 0.22)],
		["box", Vector3(1.8, 0.4, 0.08), Vector3(0, 0.7, -0.24), Color(0.6, 0.4, 0.22)],
		["box", Vector3(0.08, 0.45, 0.5), Vector3(-0.8, 0.22, 0), Color(0.2, 0.2, 0.22)],
		["box", Vector3(0.08, 0.45, 0.5), Vector3(0.8, 0.22, 0), Color(0.2, 0.2, 0.22)],
	] },
	{ "name": "Verkehrshütchen", "size": Vector3(0.5, 0.75, 0.5), "parts": [
		["box", Vector3(0.5, 0.05, 0.5), Vector3(0, 0.025, 0), Color(0.95, 0.4, 0.05)],
		["cyl", Vector3(0.18, 0.3, 0), Vector3(0, 0.2, 0), Color(0.95, 0.4, 0.05)],
		["cyl", Vector3(0.13, 0.15, 0), Vector3(0, 0.42, 0), Color(0.95, 0.95, 0.95)],
		["cyl", Vector3(0.08, 0.25, 0), Vector3(0, 0.62, 0), Color(0.95, 0.4, 0.05)],
	] },
	{ "name": "Müllcontainer", "size": Vector3(2.0, 1.4, 1.2), "parts": [
		["box", Vector3(2.0, 1.25, 1.2), Vector3(0, 0.625, 0), Color(0.2, 0.36, 0.6)],
		["box", Vector3(2.05, 0.12, 1.25), Vector3(0, 1.31, 0), Color(0.15, 0.27, 0.45)],
		["box", Vector3(0.12, 0.5, 1.22), Vector3(-0.7, 0.7, 0), Color(0.15, 0.27, 0.45)],
		["box", Vector3(0.12, 0.5, 1.22), Vector3(0.7, 0.7, 0), Color(0.15, 0.27, 0.45)],
	] },
	{ "name": "Auto", "size": Vector3(3.6, 1.5, 1.8), "parts": [
		["box", Vector3(3.6, 0.7, 1.7), Vector3(0, 0.55, 0), Color(0.75, 0.18, 0.16)],
		["box", Vector3(2.0, 0.6, 1.55), Vector3(-0.2, 1.2, 0), Color(0.75, 0.18, 0.16)],
		["box", Vector3(2.04, 0.42, 1.58), Vector3(-0.2, 1.2, 0), Color(0.45, 0.62, 0.75)],
		["box", Vector3(0.6, 0.6, 1.8), Vector3(-1.15, 0.3, 0), Color(0.12, 0.12, 0.13)],
		["box", Vector3(0.6, 0.6, 1.8), Vector3(1.15, 0.3, 0), Color(0.12, 0.12, 0.13)],
		["box", Vector3(0.05, 0.16, 1.2), Vector3(1.8, 0.65, 0), Color(1.0, 0.95, 0.75)],
	] },
	{ "name": "Litfaßsäule", "size": Vector3(1.2, 2.8, 1.2), "parts": [
		["cyl", Vector3(0.6, 2.5, 0), Vector3(0, 1.25, 0), Color(0.92, 0.88, 0.76)],
		["cyl", Vector3(0.61, 0.9, 0), Vector3(0, 1.5, 0), Color(0.3, 0.55, 0.85)],
		["cyl", Vector3(0.68, 0.3, 0), Vector3(0, 2.65, 0), Color(0.2, 0.36, 0.25)],
	] },
	{ "name": "Blumenkübel", "size": Vector3(0.9, 0.95, 0.9), "parts": [
		["box", Vector3(0.9, 0.5, 0.9), Vector3(0, 0.25, 0), Color(0.62, 0.6, 0.56), SurfaceMaterial.Kind.STONE],
		["ball", Vector3(0.42, 0.55, 0), Vector3(0, 0.68, 0), Color(0.32, 0.6, 0.3)],
		["ball", Vector3(0.1, 0.1, 0), Vector3(0.2, 0.85, 0.15), Color(0.95, 0.3, 0.5)],
	] },
]
## So viele Arten (von vorn) liegen zufällig verteilt auf dem Hof.
const SCATTERED := 14
const TREE := 14
const HUT := 15
const FIR := 16
const STUMP := 17
const ROCK := 18
const MUSHROOM := 19
const FERN := 20
const LEAVES := 21
const BIN := 22
const HYDRANT := 23
const MAILBOX := 24
const BENCH := 25
const CONE := 26
const SKIP := 27
const CAR := 28
const COLUMN := 29
const PLANTER := 30

static var _materials: Dictionary = {}
## Von der aktuellen Karte angemeldete große Hindernisse (Nummer = KINDS.size() + Index)
static var _extra: Array[Dictionary] = []


static func info(kind: int) -> Dictionary:
	return KINDS[kind] if kind < KINDS.size() else _extra[kind - KINDS.size()]


static func count() -> int:
	return KINDS.size() + _extra.size()


## Vor dem Bau einer Karte: Hindernisse der vorigen Karte vergessen.
static func clear_extra() -> void:
	_extra.clear()


## Meldet ein großes Hindernis als Objektart an, Ergebnis ist seine Nummer.
static func add_extra(def: Dictionary) -> int:
	_extra.append(def)
	return count() - 1


## Optik einer Objektart (ohne Kollision).
static func build_visual(kind: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	for part: Array in info(kind)["parts"]:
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
			"cone":
				var mesh := CylinderMesh.new()
				mesh.bottom_radius = size.x
				mesh.top_radius = size.z
				mesh.height = size.y
				mesh.radial_segments = 16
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
