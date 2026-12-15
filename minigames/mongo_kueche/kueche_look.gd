extends RefCounted
## Aussehen der Mongo-Küche: Küchen (Laster, Eisschollen, normale Küche), Stationen, Zutaten,
## Teller und Fortschrittsbalken. Alles aus einfachen Formen; Materialien werden beim Bauen
## angelegt und später nur in ihren Werten geändert.

const R := preload("res://minigames/mongo_kueche/kueche_rules.gd")

const COLORS := {
	"tomate": Color(0.9, 0.18, 0.12), "salat": Color(0.35, 0.78, 0.25), "brot": Color(0.86, 0.6, 0.3),
	"kaese": Color(1.0, 0.82, 0.2), "fleisch": Color(0.88, 0.45, 0.45), "fleisch:b": Color(0.45, 0.25, 0.12),
	"fleisch:v": Color(0.08, 0.07, 0.06), "teller": Color(0.95, 0.95, 0.92),
}

static var _mats: Dictionary = {}


static func mat(color: Color, roughness := 0.7) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), roughness]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_mats[key] = m
	return _mats[key]


## Leuchtendes Material (Herdplatte, Markierung): Emission ist von Anfang an an.
static func glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func box(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = center
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, center: Vector3, radius: float, height: float, material: Material,
		segments := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mi.mesh = mesh
	mi.position = center
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, center: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mi.mesh = mesh
	mi.position = center
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func collider(parent: Node3D, center: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	parent.add_child(col)
	return col


static func label(parent: Node3D, pos: Vector3, text: String, size := 40, color := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = color
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = false
	l.position = pos
	parent.add_child(l)
	return l


# --- Gegenstände ----------------------------------------------------------------------------

## Modell eines Gegenstands (Zutat oder Teller), Unterkante bei y = 0.
static func make_item(item: String) -> Node3D:
	var root := Node3D.new()
	if item == "":
		return root
	if R.is_plate(item):
		cylinder(root, Vector3(0, 0.02, 0), 0.27, 0.04, mat(COLORS["teller"], 0.3), 16)
		cylinder(root, Vector3(0, 0.045, 0), 0.2, 0.012, mat(Color(0.86, 0.88, 0.9), 0.3), 16)
		var y := 0.05
		var parts := R.plate_parts(item)
		# Brötchen unten und oben, dazwischen der Rest
		var order: Array[String] = []
		for p in ["brot:r", "fleisch:b", "kaese:g", "salat:g", "tomate:g"]:
			if parts.has(p):
				order.append(p)
		for p in order:
			var part := _ingredient(p, true)
			part.position.y = y
			part.scale = Vector3.ONE * 0.85
			root.add_child(part)
			y += 0.07
		return root
	root.add_child(_ingredient(item, false))
	return root


static func _ingredient(item: String, on_plate: bool) -> Node3D:
	var root := Node3D.new()
	var ing := R.ingredient_of(item)
	var state := R.state_of(item)
	var color: Color = COLORS.get(item, COLORS.get(ing, Color.MAGENTA))
	match ing:
		"tomate":
			if state == "g":
				for i in 3:
					cylinder(root, Vector3((i - 1) * 0.1, 0.02, 0), 0.08, 0.035, mat(color), 10)
					cylinder(root, Vector3((i - 1) * 0.1, 0.04, 0), 0.05, 0.005, mat(Color(1, 0.55, 0.4)), 8)
			else:
				sphere(root, Vector3(0, 0.15, 0), 0.15, mat(color, 0.35))
				box(root, Vector3(0, 0.31, 0), Vector3(0.08, 0.03, 0.03), mat(Color(0.2, 0.55, 0.15)))
		"salat":
			if state == "g":
				for i in 4:
					var leaf := box(root, Vector3((i % 2 - 0.5) * 0.12, 0.02 + i * 0.012, (i / 2 - 0.5) * 0.12),
							Vector3(0.16, 0.02, 0.12), mat(color.lightened(0.1 * (i % 2))))
					leaf.rotation.y = i * 0.7
			else:
				var head := sphere(root, Vector3(0, 0.16, 0), 0.17, mat(color))
				head.scale = Vector3(1.1, 0.85, 1.1)
				sphere(root, Vector3(0, 0.2, 0), 0.11, mat(color.lightened(0.35)))
		"brot":
			if on_plate:
				var bun := sphere(root, Vector3(0, 0.03, 0), 0.17, mat(color))
				bun.scale = Vector3(1.0, 0.3, 1.0)
			else:
				var bun := sphere(root, Vector3(0, 0.1, 0), 0.18, mat(color))
				bun.scale = Vector3(1.0, 0.6, 1.0)
				for i in 3:
					sphere(root, Vector3((i - 1) * 0.06, 0.2, (i % 2) * 0.04), 0.015, mat(Color(1, 0.95, 0.8)))
		"kaese":
			if state == "g":
				for i in 3:
					box(root, Vector3(0, 0.012 + i * 0.022, 0), Vector3(0.2, 0.018, 0.2), mat(color.darkened(0.05 * i)))
			else:
				box(root, Vector3(0, 0.09, 0), Vector3(0.3, 0.18, 0.22), mat(color))
				for p in [Vector3(0.08, 0.12, 0.111), Vector3(-0.06, 0.06, 0.111)]:
					cylinder(root, p, 0.03, 0.01, mat(color.darkened(0.2)), 8).rotation.x = PI / 2.0
		"fleisch":
			cylinder(root, Vector3(0, 0.035, 0), 0.15, 0.07, mat(color, 0.8), 12)
			if state == "r":
				for i in 4:
					sphere(root, Vector3(cos(i * 1.7) * 0.08, 0.07, sin(i * 1.7) * 0.08), 0.02, mat(Color(1, 0.85, 0.85)))
	return root


# --- Fortschrittsbalken ---------------------------------------------------------------------

## Balken über einer Station: Kind "Fill" wird in x skaliert.
static func make_bar(parent: Node3D, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	box(root, Vector3.ZERO, Vector3(0.8, 0.1, 0.1), mat(Color(0.1, 0.1, 0.1)))
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	pivot.position = Vector3(-0.38, 0, 0)
	root.add_child(pivot)
	var fill := box(pivot, Vector3(0.38, 0, 0.01), Vector3(0.76, 0.08, 0.1), glow_mat(Color(0.3, 1.0, 0.35), 0.6))
	fill.name = "Fill"
	root.visible = false
	return root


static func set_bar(bar: Node3D, value: float, warn := false) -> void:
	bar.visible = value > 0.0
	var pivot: Node3D = bar.get_node("Pivot")
	pivot.scale.x = clampf(value, 0.02, 1.0)
	var fill: MeshInstance3D = pivot.get_node("Fill")
	var m: StandardMaterial3D = fill.material_override
	var c := Color(1.0, 0.25, 0.15) if warn else Color(0.3, 1.0, 0.35)
	m.albedo_color = c
	m.emission = c


# --- Hinweise --------------------------------------------------------------------------------

## Farben der Herdplatte: brät, gar (runter damit!), brennt gleich an.
const HOB_COOKING := Color(1.0, 0.45, 0.1)
const HOB_DONE := Color(0.25, 1.0, 0.3)
const HOB_BURNING := Color(1.0, 0.12, 0.08)
## Rahmen um Stationen, die zu dem passen, was man trägt
const SUGGEST_COLOR := Color(0.35, 0.95, 1.0)


## Schild im Stil der Namen über den Figuren (gleiche Shader-Variante, gleich groß in jeder
## Entfernung, durch Wände sichtbar).
static func tag(parent: Node3D, pos: Vector3, size := 40, pixel := 0.0009) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.position = pos
	parent.add_child(l)
	return l


## Leuchtender Rahmen um die Arbeitsplatte einer Station (vier Leisten), anfangs unsichtbar.
static func make_frame(parent: Node3D, material: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Suggest"
	root.position = Vector3(0, 1.0, 0)
	parent.add_child(root)
	var half := 0.56
	for z in [-half, half]:
		box(root, Vector3(0, 0, z), Vector3(half * 2.0 + 0.08, 0.07, 0.08), material)
	for x in [-half, half]:
		box(root, Vector3(x, 0, 0), Vector3(0.08, 0.07, half * 2.0), material)
	root.visible = false
	return root


## Farbe für das Schild über der Figur: die Zutat, fertige Gerichte grün, Verbranntes grau.
static func hand_color(item: String) -> Color:
	if R.recipe_of(item) >= 0:
		return Color(0.55, 1.0, 0.55)
	if R.is_plate(item):
		return Color(0.95, 0.95, 0.92)
	if R.state_of(item) == "v":
		return Color(0.6, 0.6, 0.6)
	var c: Color = COLORS.get(R.ingredient_of(item), Color.WHITE)
	return c.lightened(0.25)


# --- Stationen ------------------------------------------------------------------------------

## Baut eine Station (Möbel mit Kollision) unter parent. Liefert den Knoten, auf dem der
## Gegenstand liegt (Ablage-Punkt).
static func build_station(parent: Node3D, body: Node3D, station: Dictionary) -> Node3D:
	var pos: Vector3 = station["pos"]
	var type: int = station["type"]
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var wood := mat(Color(0.62, 0.44, 0.28), 0.8)
	var top := mat(Color(0.88, 0.86, 0.8), 0.5)
	var top_y := 1.0
	match type:
		R.Station.CRATE:
			box(root, Vector3(0, 0.45, 0), Vector3(0.96, 0.9, 0.96), wood)
			for z in [-0.49, 0.49]:
				box(root, Vector3(0, 0.45, z), Vector3(0.98, 0.12, 0.02), mat(Color(0.45, 0.3, 0.18)))
			box(root, Vector3(0, 0.92, 0), Vector3(0.9, 0.04, 0.9), mat(Color(0.5, 0.34, 0.2)))
			var icon := make_item(station["extra"] + ":r")
			icon.position = Vector3(0, 0.94, 0)
			icon.scale = Vector3.ONE * 1.4
			root.add_child(icon)
			top_y = 0.94
		R.Station.STOVE:
			box(root, Vector3(0, 0.47, 0), Vector3(0.98, 0.94, 0.98), mat(Color(0.25, 0.27, 0.3), 0.4))
			box(root, Vector3(0, 0.96, 0), Vector3(0.98, 0.04, 0.98), mat(Color(0.08, 0.08, 0.09), 0.3))
			var ring := cylinder(root, Vector3(0, 0.985, 0), 0.4, 0.01, glow_mat(HOB_COOKING, 0.0), 20)
			ring.name = "Hob"
			box(root, Vector3(0, 0.5, 0.495), Vector3(0.6, 0.35, 0.02), mat(Color(0.1, 0.1, 0.12), 0.2))
			# Pfanne
			cylinder(root, Vector3(0, 1.02, 0), 0.28, 0.05, mat(Color(0.15, 0.15, 0.16), 0.35), 16)
			# Leuchtender Pfannenrand (gleiches Material wie die Platte): grün = fertig, rot = brennt an
			cylinder(root, Vector3(0, 1.044, 0), 0.3, 0.008, ring.material_override, 20)
			box(root, Vector3(0.45, 1.03, 0), Vector3(0.3, 0.03, 0.05), mat(Color(0.15, 0.15, 0.16)))
			top_y = 1.05
		R.Station.TRASH:
			cylinder(root, Vector3(0, 0.42, 0), 0.38, 0.84, mat(Color(0.45, 0.48, 0.5), 0.4), 14)
			cylinder(root, Vector3(0, 0.86, 0), 0.41, 0.05, mat(Color(0.3, 0.32, 0.34), 0.4), 14)
			label(root, Vector3(0, 1.4, 0), "Müll", 44, Color(0.8, 0.8, 0.8))
			top_y = 0.9
		R.Station.SERVE:
			box(root, Vector3(0, 0.45, 0), Vector3(0.98, 0.9, 0.98), mat(Color(0.25, 0.6, 0.35), 0.6))
			box(root, Vector3(0, 0.93, 0), Vector3(1.0, 0.06, 1.0), glow_mat(Color(0.4, 1.0, 0.5), 0.35))
			# Klingel
			cylinder(root, Vector3(0.32, 0.98, -0.3), 0.08, 0.04, mat(Color(0.2, 0.2, 0.2)), 10)
			var bell := sphere(root, Vector3(0.32, 1.02, -0.3), 0.07, mat(Color(1.0, 0.8, 0.3), 0.2))
			bell.scale = Vector3(1, 0.7, 1)
			if pos.x < R.HALF_W - 1.0: # ein Schild über beiden Ausgaben
				label(root, Vector3(0.5, 1.5, 0), "Ausgabe", 60, Color(0.6, 1.0, 0.65))
			top_y = 0.96
		_:
			box(root, Vector3(0, 0.45, 0), Vector3(0.98, 0.9, 0.98), wood)
			box(root, Vector3(0, 0.93, 0), Vector3(1.0, 0.06, 1.0), top)
			box(root, Vector3(0, 0.45, 0.492), Vector3(0.8, 0.6, 0.02), mat(Color(0.55, 0.38, 0.24)))
			top_y = 0.96
			if type == R.Station.BOARD:
				box(root, Vector3(0, 0.975, 0), Vector3(0.7, 0.03, 0.5), mat(Color(0.82, 0.66, 0.42)))
				box(root, Vector3(0.36, 0.995, -0.2), Vector3(0.25, 0.01, 0.05), mat(Color(0.85, 0.87, 0.9), 0.2))
				box(root, Vector3(0.36, 0.995, -0.05), Vector3(0.12, 0.02, 0.04), mat(Color(0.2, 0.15, 0.1)))
				top_y = 0.99
			elif type == R.Station.PLATES:
				for i in 4:
					cylinder(root, Vector3(0, 0.98 + i * 0.03, 0), 0.27, 0.025, mat(COLORS["teller"], 0.3), 16)
				top_y = 1.1
	collider(body, pos + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0))
	var slot := Node3D.new()
	slot.name = "Slot"
	slot.position = Vector3(0, top_y, 0)
	root.add_child(slot)
	return root


# --- Küchen ---------------------------------------------------------------------------------

## Boden, Wände und Stationen einer Küche. parts: Körper, an denen Stationen hängen
## (eine Scholle je Seite oder ein Körper für alles). Liefert die Stations-Knoten.
static func build_kitchen_body(body: Node3D, side: int, floor_mat: Material, floe: bool) -> void:
	var w := R.HALF_W + 0.4
	var d := R.HALF_D + 0.4
	var x0 := -w if side <= 0 else 0.0
	var x1 := w if side >= 0 else 0.0
	var cx := (x0 + x1) / 2.0
	var width := x1 - x0
	var thick := 0.7 if floe else 0.3
	box(body, Vector3(cx, -thick / 2.0, 0), Vector3(width, thick, d * 2.0), floor_mat)
	collider(body, Vector3(cx, -thick / 2.0, 0), Vector3(width, thick, d * 2.0))
	# Unsichtbare Wände außen (an der Spaltseite offen)
	var h := 3.5
	collider(body, Vector3(cx, h / 2.0, -d - 0.15), Vector3(width, h, 0.3))
	collider(body, Vector3(cx, h / 2.0, d + 0.15), Vector3(width, h, 0.3))
	if side <= 0:
		collider(body, Vector3(-w - 0.15, h / 2.0, 0), Vector3(0.3, h, d * 2.0))
	if side >= 0:
		collider(body, Vector3(w + 0.15, h / 2.0, 0), Vector3(0.3, h, d * 2.0))


## Fliesen- oder Eisboden als Material.
static func floor_material(kind: int) -> Material:
	match kind:
		R.Kitchen.FLOES:
			return mat(Color(0.86, 0.93, 0.98), 0.25)
		R.Kitchen.TRUCK:
			return mat(Color(0.62, 0.64, 0.66), 0.5)
	return mat(Color(0.93, 0.9, 0.82), 0.6)


## Laster: Ladefläche mit Rädern, Führerhaus vorne (in Fahrtrichtung -x), Bordwände.
static func build_truck(parent: Node3D, color: Color) -> void:
	var paint := mat(color.darkened(0.1), 0.5)
	var dark := mat(Color(0.12, 0.12, 0.13), 0.8)
	var w := R.HALF_W + 0.4
	var d := R.HALF_D + 0.4
	box(parent, Vector3(0, -0.6, 0), Vector3(w * 2.0 + 0.4, 0.4, d * 2.0 + 0.2), dark)
	for x in [-5.5, -3.8, 3.8, 5.5]:
		for z in [-d + 0.4, d - 0.4]:
			cylinder(parent, Vector3(x, -1.05, z), 0.75, 0.5, dark, 14).rotation.x = PI / 2.0
	# Bordwände (niedrig, mit Teamfarbe)
	box(parent, Vector3(0, 0.25, -d - 0.1), Vector3(w * 2.0, 0.5, 0.2), paint)
	box(parent, Vector3(w + 0.1, 0.25, 0), Vector3(0.2, 0.5, d * 2.0), paint)
	# Führerhaus
	var cab := Node3D.new()
	cab.position = Vector3(-w - 2.0, 0, 0)
	parent.add_child(cab)
	box(cab, Vector3(0, 0.6, 0), Vector3(3.4, 3.2, d * 1.6), paint)
	box(cab, Vector3(-1.72, 1.4, 0), Vector3(0.06, 1.2, d * 1.4), mat(Color(0.5, 0.7, 0.85), 0.1))
	box(cab, Vector3(-1.75, -0.4, 0), Vector3(0.1, 0.5, d * 1.6), mat(Color(0.75, 0.75, 0.78), 0.3))
	for z in [-d * 0.6, d * 0.6]:
		box(cab, Vector3(-1.76, 0.1, z), Vector3(0.05, 0.25, 0.6), glow_mat(Color(1.0, 0.95, 0.7), 1.2))
		cylinder(cab, Vector3(0.2, -1.05, z), 0.75, 0.5, dark, 14).rotation.x = PI / 2.0
	label(cab, Vector3(0.0, 2.6, 0), "MONGO-IMBISS", 90, color.lightened(0.4))


## Straße unter dem Laster (Streifen und Pfosten werden zur Fahrt verschoben).
static func build_road(parent: Node3D) -> Node3D:
	var scroll := Node3D.new()
	scroll.name = "Scroll"
	parent.add_child(scroll)
	box(parent, Vector3(0, -1.82, 0), Vector3(400, 0.2, 18), mat(Color(0.22, 0.22, 0.24), 0.9))
	for i in 40:
		box(scroll, Vector3(-100 + i * 5.0, -1.7, 0), Vector3(2.2, 0.02, 0.25), mat(Color(0.95, 0.95, 0.9)))
	for i in 20:
		for z in [-10.0, 10.0]:
			box(scroll, Vector3(-100 + i * 10.0, -1.0, z), Vector3(0.25, 1.6, 0.25), mat(Color(0.9, 0.9, 0.9)))
			box(scroll, Vector3(-100 + i * 10.0, -0.25, z), Vector3(0.28, 0.2, 0.28), glow_mat(Color(1, 0.6, 0.1), 0.8))
	return scroll
