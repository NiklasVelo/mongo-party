extends Node3D
## Schauplatz des Oinkspiels: ein Schweinestall mit Bühne. Vorn Kisten, dahinter (ab 7 Spielern) ein Heuboden, an jedem
## Platz ein Schild mit Name und Zahl, daneben der Ferkelturm. Auf Strohballen sitzt das Publikum: dicke Sauen, die
## bei jedem Oink mithüpfen. Über allem leuchtet ein großer Rüssel. Nur Optik, auf dem dedizierten Server leer.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const PINK := Color(0.96, 0.62, 0.66)
const WOOD := Color(0.56, 0.35, 0.2)
const HAY := Color(0.9, 0.73, 0.33)
const MUD := Color(0.34, 0.22, 0.14)
const SPACING := 2.1
const FRONT_HEIGHT := 0.8
const BACK_HEIGHT := 3.3
## Bis zu so vielen stehen alle in einer Reihe.
const ONE_ROW := 6
## So viele Oinks sind ein Ferkel auf dem Turm.
const PER_PIGLET := 8
const MAX_PIGLETS := 13
const PIGLET_SCALE := 0.34
const PIGLET_STEP := 0.25

var _spots: Array[Vector3] = []
var _signs: Array = [] # je Platz { "name": Label3D, "count": Label3D }
var _piglets: MultiMesh
var _stack: Array[int] = [] # Ferkel je Platz
var _age: Array[float] = [] # Sekunden seit dem letzten Ferkel je Platz
var _shake: Array[float] = [] # Wackeln je Platz, 0 bis 1
var _crowd: MultiMesh
var _crowd_spots: Array[Transform3D] = []
var _mood := 0.0
var _time := 0.0
var _nose: Node3D
var _nose_light: OmniLight3D

static var _pig: Mesh
static var _gold: Mesh
static var _face: Mesh


## Wo die Figuren stehen (Füße). Ab 7 Spielern zwei Reihen auf Lücke.
static func spots(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var front := count if count <= ONE_ROW else count / 2
	for i in count:
		var back := i >= front
		var row := count - front if back else front
		var place := i - front if back else i
		var x := (place - (row - 1) / 2.0) * SPACING
		if count > ONE_ROW and count % 2 == 0:
			x += SPACING * (0.25 if back else -0.25)
		result.append(Vector3(x - 0.28, BACK_HEIGHT if back else FRONT_HEIGHT, -1.7 if back else 1.0))
	return result


## Breite, die die Kamera zeigen muss, damit alle Plätze und die Anzeigen darüber und darunter ins Bild passen.
static func view_width(count: int) -> float:
	return 12.6 if count <= ONE_ROW else 17.4


func build(names: Array[String], colors: Array[Color], frames: Array[Color]) -> void:
	_spots = spots(names.size())
	for i in names.size():
		_stack.append(0)
		_age.append(9.0)
		_shake.append(0.0)
	set_process(not NetworkManager.is_dedicated_server())
	if NetworkManager.is_dedicated_server():
		return
	_build_barn(names.size() > ONE_ROW)
	for i in names.size():
		_build_place(i, names[i], frames[i])
	_build_pigs(colors)
	_build_nose(6.1 if names.size() > ONE_ROW else 4.7)


# --- Schweine ------------------------------------------------------------------------------------------

## Ein dickes Schwein, schaut nach +z, steht auf dem Boden, gut 1 m hoch.
static func pig_mesh() -> Mesh:
	if _pig == null:
		_pig = _make_pig(PINK)
	return _pig


## Die Goldene Sau für den Sieger.
static func gold_mesh() -> Mesh:
	if _gold == null:
		_gold = _make_pig(Color(1.0, 0.78, 0.2))
		var shine := StandardMaterial3D.new()
		shine.vertex_color_use_as_albedo = true
		shine.vertex_color_is_srgb = true
		shine.metallic = 0.4
		shine.roughness = 0.28
		shine.emission_enabled = true
		shine.emission = Color(0.55, 0.36, 0.05)
		for i in _gold.get_surface_count():
			_gold.surface_set_material(i, shine)
	return _gold


static func _make_pig(color: Color) -> Mesh:
	var poly := LowPoly.new(11)
	var dark := color.darkened(0.45)
	_ball(poly, Vector3(0.5, 0.45, 0.66), Vector3(0, 0.58, 0), color)
	_ball(poly, Vector3(0.36, 0.34, 0.34), Vector3(0, 0.76, 0.6), color.lightened(0.08))
	poly.cone(0.19, 0.17, 0.2, Vector3(0, 0.7, 0.84), color.darkened(0.12), 9, Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.055, 0.1, 0.02), Vector3(side * 0.07, 0.7, 1.045), dark)
		poly.block(Vector3(0.075, 0.095, 0.03), Vector3(side * 0.17, 0.88, 0.875), Color(0.07, 0.05, 0.07), Vector3(-0.35, side * 0.4, 0))
		poly.cone(0.13, 0.0, 0.26, Vector3(side * 0.2, 1.0, 0.55), color.darkened(0.15), 4, Vector3(0.5, 0, -side * 0.55))
		for z: float in [-0.36, 0.36]:
			poly.cone(0.09, 0.12, 0.3, Vector3(side * 0.24, 0, z), dark if z > 0.0 else dark.lightened(0.1), 6)
	for i in 5: # Ringelschwanz
		poly.block(Vector3.ONE * 0.06, Vector3(cos(i * 1.5) * 0.07, 0.72 + sin(i * 1.5) * 0.07, -0.66 - i * 0.045), color.darkened(0.2))
	return _mesh_of(poly)


## Runder Bauch: Ellipsoid mit gleichmäßigen Flächen, unten dunkler.
static func _ball(poly: LowPoly, radius: Vector3, at: Vector3, color: Color) -> void:
	const RINGS := 6
	const SIDES := 10
	var point := func(ring: int, side: int) -> Vector3:
		var v := PI * ring / RINGS
		var u := TAU * side / SIDES
		return at + Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)) * radius
	for ring in RINGS:
		var shade := color.lightened(0.06).darkened(0.05 * ring)
		for side in SIDES:
			var a: Vector3 = point.call(ring, side)
			var b: Vector3 = point.call(ring, side + 1)
			var c: Vector3 = point.call(ring + 1, side + 1)
			var d: Vector3 = point.call(ring + 1, side)
			if ring > 0:
				poly.tri(a, b, c, shade)
			if ring < RINGS - 1:
				poly.tri(a, c, d, shade)


static func _mesh_of(poly: LowPoly) -> Mesh:
	var holder := Node3D.new()
	var mesh := poly.commit(holder).mesh
	holder.free()
	return mesh


## Rüssel und Ohren für den Kopf einer Spielfigur (deren Gesicht zeigt nach -z).
static func put_face(character: Character) -> void:
	if NetworkManager.is_dedicated_server():
		return
	if _face == null:
		var poly := LowPoly.new(5)
		poly.cone(0.125, 0.115, 0.17, Vector3(0, -0.07, 0.22), PINK, 9, Vector3(PI / 2.0, 0, 0))
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.035, 0.065, 0.02), Vector3(side * 0.045, -0.07, 0.392), PINK.darkened(0.5))
			poly.cone(0.1, 0.0, 0.24, Vector3(side * 0.24, 0.17, 0.03), PINK, 4, Vector3(0.2, 0, -side * 0.85))
		_face = _mesh_of(poly)
	var node := MeshInstance3D.new()
	node.name = "Ruessel"
	node.mesh = _face
	node.rotation.y = PI
	character.get_node("Model/Head").add_child(node)


# --- Stall -----------------------------------------------------------------------------------------------

func _build_barn(two_rows: bool) -> void:
	var poly := LowPoly.new(23)
	var rng := poly.rng
	# Boden: gestampfte Erde, Stroh, eine Suhle
	poly.quad(Vector3(-16, 0, -5), Vector3(16, 0, -5), Vector3(16, 0, 12), Vector3(-16, 0, 12), Color(0.6, 0.44, 0.27))
	for i in 150:
		poly.block(Vector3(rng.randf_range(0.3, 0.7), 0.02, 0.04), Vector3(rng.randf_range(-12, 12), 0.02, rng.randf_range(-3, 7)),
				HAY.darkened(rng.randf_range(0.0, 0.25)), Vector3(0, rng.randf() * PI, 0))
	for i in 3:
		poly.cone(1.7 - i * 0.35, 1.6 - i * 0.35, 0.03 + i * 0.012, Vector3(-3.4 + i * 3.1, 0.01, 4.3 + (i % 2) * 0.5), MUD.lightened(i * 0.03), 11)
	# Rückwand aus senkrechten Brettern, dahinter Balken und Dach
	for i in 44:
		var x := -11.0 + i * 0.52
		poly.block(Vector3(0.49, 9.0, 0.16), Vector3(x, 4.5, -4.6), WOOD.darkened(rng.randf_range(0.12, 0.4)))
	for y: float in [0.5, 4.4, 8.3]:
		poly.block(Vector3(23, 0.32, 0.2), Vector3(0, y, -4.42), WOOD.darkened(0.5))
	for side: float in [-1.0, 1.0]:
		for i in 20:
			poly.block(Vector3(0.16, 9.0, 0.56), Vector3(side * 11.2, 4.5, -4.3 + i * 0.6), WOOD.darkened(rng.randf_range(0.25, 0.45)))
		poly.block(Vector3(0.5, 9.0, 0.5), Vector3(side * 8.9, 4.5, -4.0), WOOD.darkened(0.45))
		poly.block(Vector3(0.36, 3.2, 0.36), Vector3(side * 7.9, 7.7, -4.0), WOOD.darkened(0.4), Vector3(0, 0, side * 0.8))
		_window(poly, Vector3(side * 6.4, 6.2 if two_rows else 4.7, -4.44))
		_bales(poly, side, two_rows)
		_lantern(poly, Vector3(side * 8.9, 5.2, -3.4))
	poly.block(Vector3(23, 0.5, 0.5), Vector3(0, 8.8, -3.9), WOOD.darkened(0.45))
	# Wimpelkette
	var line := 7.9 if two_rows else 6.0
	for i in 27:
		var x := -8.8 + i * 0.677
		var sag := absf(fposmod(x + 8.8, 5.87) - 2.93) / 2.93
		var at := Vector3(x, line + sag * sag * 0.6, -4.2)
		var color: Color = [Color(0.93, 0.35, 0.4), Color(1.0, 0.85, 0.4), Color(0.45, 0.75, 0.9), PINK][i % 4]
		poly.tri(at + Vector3(-0.22, 0, 0), at + Vector3(0.22, 0, 0), at + Vector3(0, -0.5, 0.03), color)
		poly.block(Vector3(0.7, 0.03, 0.03), at + Vector3(0, 0.01, 0), Color(0.3, 0.22, 0.16))
	# Trog, Milchkanne, Eimer, Mistgabel
	var trough := Vector3(-7.6, 0, 2.6)
	poly.block(Vector3(2.2, 0.12, 0.8), trough + Vector3(0, 0.35, 0), WOOD.darkened(0.3))
	for z: float in [-0.4, 0.4]:
		poly.block(Vector3(2.3, 0.4, 0.1), trough + Vector3(0, 0.52, z), WOOD, Vector3(z * 0.7, 0, 0))
	for i in 9:
		poly.rock(Vector3.ONE * rng.randf_range(0.1, 0.16), trough + Vector3(-0.9 + i * 0.22, 0.6, rng.randf_range(-0.2, 0.2)),
				[Color(0.85, 0.3, 0.2), Color(0.55, 0.75, 0.3), Color(0.95, 0.65, 0.2)][i % 3], 0.1, 6)
	poly.cone(0.34, 0.34, 0.75, Vector3(7.2, 0, 2.7), Color(0.72, 0.75, 0.8), 9)
	poly.cone(0.34, 0.17, 0.2, Vector3(7.2, 0.75, 2.7), Color(0.66, 0.69, 0.75), 9)
	poly.cone(0.2, 0.2, 0.12, Vector3(7.2, 0.95, 2.7), Color(0.8, 0.83, 0.88), 9)
	poly.cone(0.24, 0.32, 0.42, Vector3(8.1, 0, 3.4), Color(0.45, 0.6, 0.72), 9)
	poly.block(Vector3(0.07, 2.2, 0.07), Vector3(-9.4, 1.2, 1.1), WOOD.lightened(0.15), Vector3(0, 0, 0.25))
	for i in 3:
		poly.block(Vector3(0.04, 0.55, 0.04), Vector3(-9.85 + i * 0.14, 2.45, 1.1), Color(0.5, 0.52, 0.56), Vector3(0, 0, 0.25))
	poly.fence(Vector3(-10.8, 0, 4.6), Vector3(-6.4, 0, 5.4), Color(0.8, 0.7, 0.55), 0.9)
	poly.fence(Vector3(6.4, 0, 5.4), Vector3(10.8, 0, 4.6), Color(0.8, 0.7, 0.55), 0.9)
	if two_rows: # Heuboden für die hintere Reihe
		var top := BACK_HEIGHT
		for i in 14:
			poly.block(Vector3(0.97, 0.16, 2.2), Vector3(-6.5 + i, top - 0.08, -2.0), WOOD.darkened(0.08 * (i % 3)))
		poly.block(Vector3(14.1, 0.8, 0.14), Vector3(0, top - 0.5, -0.92), WOOD.darkened(0.3))
		for i in 8:
			poly.block(Vector3(0.26, top - 0.1, 0.26), Vector3(-6.8 + i * 1.943, top / 2.0, -1.1), WOOD.darkened(0.42))
		for i in 34: # Stroh hängt über die Kante
			poly.block(Vector3(0.05, rng.randf_range(0.15, 0.4), 0.03), Vector3(rng.randf_range(-6.9, 6.9), top - rng.randf_range(0.0, 0.14), -0.83),
					HAY.darkened(rng.randf_range(0.0, 0.2)), Vector3(0, 0, rng.randf_range(-0.5, 0.5)))
		for i in 7: # dunkel darunter
			poly.block(Vector3(2.0, top - 0.2, 0.1), Vector3(-6.0 + i * 2.0, top / 2.0, -3.0), WOOD.darkened(0.62))
	poly.commit(self)


func _window(poly: LowPoly, at: Vector3) -> void:
	poly.block(Vector3(1.9, 1.7, 0.1), at, WOOD.lightened(0.2))
	poly.block(Vector3(1.6, 1.4, 0.14), at, Color(0.62, 0.83, 0.95), Vector3.ZERO, true)
	poly.block(Vector3(0.1, 1.4, 0.2), at, WOOD.lightened(0.2))
	poly.block(Vector3(1.6, 0.1, 0.2), at, WOOD.lightened(0.2))


func _lantern(poly: LowPoly, at: Vector3) -> void:
	poly.block(Vector3(0.06, 0.06, 0.7), at + Vector3(0, 0.42, -0.3), Color(0.2, 0.18, 0.2))
	poly.block(Vector3(0.36, 0.07, 0.36), at + Vector3(0, 0.28, 0), Color(0.2, 0.18, 0.2))
	poly.block(Vector3(0.24, 0.42, 0.24), at, LowPoly.LAMP_LIGHT, Vector3.ZERO, true)
	poly.block(Vector3(0.36, 0.07, 0.36), at - Vector3(0, 0.26, 0), Color(0.2, 0.18, 0.2))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.45)
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.position = at + Vector3(0, 0, 0.5)
	add_child(light)


## Strohballen links und rechts, darauf das Publikum.
func _bales(poly: LowPoly, side: float, two_rows: bool) -> void:
	var inner := 7.7 if two_rows else 5.6
	for step in 3:
		for i in 2:
			var at := Vector3(side * (inner + 1.1 * step + 0.2 * i), 0.4 + 0.8 * step, -0.2 - i * 1.5 - step * 0.4)
			for k in step + 1:
				var bale := Vector3(at.x, 0.4 + 0.8 * k, at.z)
				poly.block(Vector3(1.25, 0.76, 1.4), bale, HAY.darkened(0.06 * ((k + i) % 3)))
				for band: float in [-0.35, 0.35]:
					poly.block(Vector3(0.05, 0.79, 1.43), bale + Vector3(band, 0, 0), Color(0.75, 0.35, 0.3))
			var turn := Basis(Vector3.UP, -side * 0.55 + (i - 0.5) * 0.3)
			_crowd_spots.append(Transform3D(turn.scaled(Vector3.ONE * (0.95 + 0.12 * step)), Vector3(at.x, 0.79 + 0.8 * step, at.z)))


func _build_place(i: int, player_name: String, frame: Color) -> void:
	var spot := _spots[i] + Vector3(0.28, 0, 0) # Mitte des Platzes
	var back := spot.y > 2.0
	var poly := LowPoly.new(40 + i)
	if not back: # Kiste
		var tall := spot.y - 0.08
		poly.block(Vector3(1.7, tall, 1.15), Vector3(spot.x, tall / 2.0, spot.z), WOOD.darkened(0.22))
		for k in 4:
			poly.block(Vector3(1.78, 0.1, 0.28), Vector3(spot.x, spot.y - 0.05, spot.z - 0.45 + k * 0.3), WOOD.lightened(0.06 * (k % 2)))
	var board := Vector3(spot.x, spot.y - 0.42, spot.z + (0.88 if back else 0.68))
	poly.block(Vector3(1.8, 0.8, 0.06), board, frame)
	poly.block(Vector3(1.68, 0.68, 0.08), board, Color(0.98, 0.93, 0.8))
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3.ONE * 0.05, board + Vector3(side * 0.77, 0.28, 0.04), Color(0.35, 0.3, 0.3))
	poly.commit(self)
	var name_label := _sign_text(board + Vector3(0, 0.2, 0.055), 40, Color(0.3, 0.18, 0.12))
	Loc.raw(name_label)
	name_label.text = player_name
	var wide := name_label.font.get_string_size(player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x * name_label.pixel_size
	name_label.pixel_size *= minf(1.0, 1.52 / maxf(wide, 0.01))
	var count := _sign_text(board + Vector3(0, -0.12, 0.055), 84, frame.darkened(0.6 if frame.get_luminance() > 0.6 else 0.45))
	Loc.raw(count)
	count.text = "–"
	_signs.append({ "name": name_label, "count": count })


func _sign_text(at: Vector3, font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = PartyTheme.TitleFont
	label.font_size = font_size
	label.pixel_size = 0.0054
	label.outline_size = 0
	label.modulate = color
	label.position = at
	add_child(label)
	return label


func _build_pigs(colors: Array[Color]) -> void:
	_piglets = _multi(pig_mesh(), colors.size() * MAX_PIGLETS)
	for i in colors.size():
		for k in MAX_PIGLETS:
			_piglets.set_instance_color(i * MAX_PIGLETS + k, Color.WHITE.lerp(colors[i], 0.25))
	_crowd = _multi(pig_mesh(), _crowd_spots.size())
	for i in _crowd_spots.size():
		_crowd.set_instance_color(i, Color.WHITE.lerp([Color(1, 0.85, 0.8), Color(0.75, 0.6, 0.55), Color.WHITE][i % 3], 0.6))
	_move_pigs()


func _multi(mesh: Mesh, count: int) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)
	return multi


## Der große Rüssel an der Wand: hüpft und leuchtet mit jedem Oink.
func _build_nose(height: float) -> void:
	var poly := LowPoly.new(3)
	var flat := Vector3(PI / 2.0, 0, 0)
	poly.cone(1.12, 1.12, 0.12, Vector3(0, 0, -0.1), WOOD.darkened(0.55), 18, flat)
	poly.cone(1.0, 0.94, 0.3, Vector3.ZERO, PINK, 18, flat)
	poly.cone(0.62, 0.56, 0.22, Vector3(0, -0.14, 0.28), PINK.lightened(0.12), 16, flat)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.15, 0.3, 0.05), Vector3(side * 0.2, -0.14, 0.5), PINK.darkened(0.55))
		poly.block(Vector3(0.24, 0.3, 0.05), Vector3(side * 0.46, 0.55, 0.3), Color(0.08, 0.05, 0.08))
		poly.block(Vector3(0.09, 0.11, 0.05), Vector3(side * 0.46 + 0.05, 0.62, 0.32), Color.WHITE)
		poly.cone(0.4, 0.0, 0.75, Vector3(side * 0.72, 0.62, 0.02), PINK.darkened(0.1), 4, Vector3(0, 0, -side * 0.6))
	_nose = Node3D.new()
	_nose.position = Vector3(0, height, -4.1)
	add_child(_nose)
	poly.commit(_nose)
	_nose_light = OmniLight3D.new()
	_nose_light.light_color = Color(1.0, 0.6, 0.65)
	_nose_light.light_energy = 0.8
	_nose_light.omni_range = 6.0
	_nose_light.position = Vector3(0, 0, 1.4)
	_nose.add_child(_nose_light)


# --- Im Spiel ---------------------------------------------------------------------------------------------

## Stand eines Platzes auf Schild und Ferkelturm. Vor der Wertung (counting = false) steht ein Strich da.
func set_count(place: int, count: int, counting := true) -> void:
	if place >= _signs.size():
		return
	_signs[place]["count"].text = str(count) if counting else "–"
	var piglets := mini(MAX_PIGLETS, count / PER_PIGLET)
	if piglets > _stack[place]:
		_age[place] = 0.0
	_stack[place] = piglets


## Jemand hat geoinkt: Sein Turm wackelt, das Publikum und der große Rüssel hüpfen mit.
func bump(place: int) -> void:
	if place < _shake.size():
		_shake[place] = 1.0
	_mood = minf(1.0, _mood + 0.2)


## Applaus am Ende.
func applaud() -> void:
	_mood = 6.0


func sign_labels(place: int) -> Array:
	return _signs[place].values()


func piglets_of(place: int) -> int:
	return _stack[place]


func _process(delta: float) -> void:
	_time += delta
	_mood = maxf(0.0, _mood - delta * 1.1)
	for i in _age.size():
		_age[i] += delta
		_shake[i] = maxf(0.0, _shake[i] - delta * 3.0)
	if _piglets:
		_move_pigs()
	if _nose:
		var beat := minf(_mood, 1.0)
		_nose.scale = Vector3.ONE * (1.0 + beat * 0.1 * (0.6 + 0.4 * sin(_time * 22.0)))
		_nose.rotation.z = sin(_time * 9.0) * 0.07 * beat
		_nose_light.light_energy = 0.8 + 2.6 * beat


func _move_pigs() -> void:
	for i in _spots.size():
		for k in MAX_PIGLETS:
			_piglets.set_instance_transform(i * MAX_PIGLETS + k, piglet_pose(i, k))
	for i in _crowd_spots.size():
		_crowd.set_instance_transform(i, crowd_pose(i))


## Lage des k-ten Ferkels auf dem Turm eines Platzes; was noch nicht da ist, hat keine Größe.
func piglet_pose(place: int, k: int) -> Transform3D:
	var foot := _spots[place] + Vector3(0.88, 0, 0.05)
	if k >= _stack[place]:
		return Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), foot)
	var lean := sin(_time * 11.0 + place) * 0.03 * _shake[place] * k + sin(_time * 1.3 + place) * 0.006 * k
	var fall := 0.0
	var squash := 1.0
	if k == _stack[place] - 1: # das neueste fällt von oben auf den Turm
		var t := minf(_age[place] / 0.35, 1.0)
		fall = (1.0 - t * t) * 2.2
		squash = 1.0 - 0.3 * sin(clampf((_age[place] - 0.35) / 0.3, 0.0, 1.0) * PI)
	var turn := Basis(Vector3.UP, sin(k * 2.4 + place) * 0.55) * Basis(Vector3.BACK, -lean * 2.0)
	return Transform3D(turn.scaled(Vector3(1.0, squash, 1.0) * PIGLET_SCALE), foot + Vector3(lean, k * PIGLET_STEP + fall, 0))


func crowd_pose(i: int) -> Transform3D:
	var at := _crowd_spots[i]
	var hop := absf(sin(_time * (7.0 + i % 3) + i * 1.7)) * 0.28 * minf(_mood, 1.0)
	var breath := 1.0 + 0.02 * sin(_time * 2.0 + i)
	return Transform3D(at.basis * Basis.from_scale(Vector3(1.0, breath, 1.0)), at.origin + Vector3(0, hop, 0))
