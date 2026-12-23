extends RefCounted
## Emote „Klavier“ (effect "piano"), gehört zum Gesicht „Ludwig van Beethoven“: Die Figur wirft einen
## kleinen Koffer vor sich hin, daraus springt ein Hammerflügel samt Hocker auf, sie setzt sich und spielt
## den Anfang vom 3. Satz der Mondscheinsonate (Presto agitato). Danach packt sich alles wieder ein.
## Nur Optik, keine Kollision, keine Spielwirkung. Jeder Rechner spielt das selbst ab (das Emote kommt
## schon übers Netz), also ohne eigene Nachricht.
## Zeiten passen zu den Haltepunkten in assets/emotes/klavier.json (Dauer 8 s) und zum Ton mondschein
## (tools/mondschein_ton.gd liest die Zeiten von hier): alle drei zusammen ändern.
## Materialien: nur Varianten aus shader_warmup.gd (Vertex-Farbe beleuchtet, unshaded), zur Laufzeit
## ändern sich nur Lage, Größe und Sichtbarkeit.

const SOUND := preload("res://assets/sounds/mondschein.wav")

## Zeitplan in Sekunden ab Start des Emotes
const THROW_AT := 0.3 ## der Koffer fliegt aus den Händen
const LAND_AT := 0.55 ## er landet, der Flügel springt auf
const OPEN_TIME := 0.35
const MUSIC_AT := 1.2 ## erster Schlag
const BEAT := 0.355 ## ein Viertel (Presto, etwa 169 je Minute)
const END_AT := MUSIC_AT + 16.0 * BEAT ## Schlussakkord
const PACK_AT := 7.55 ## einpacken
const PACK_TIME := 0.3
const SOUND_LENGTH := 7.9
## Läuft oder springt die Figur so lange (s), ist das Konzert vorbei: Der Flügel fährt nicht mit.
## Sitzt sie schon (Siegerthron), spielt sie Luftklavier: Arme, Ton und Noten, aber kein Flügel.
const WALK_AWAY := 0.25

## Maße in Figur-Koordinaten (Boden 0, vorn -Z)
const KEY_TOP := 0.72
const KEY_Z := -0.66 ## Mitte der Tasten
const HALF_KEYS := 0.6
const SEAT := 0.4
const FLOOR := Vector3(0, 0, -0.95) ## hier landet der Koffer, von hier aus wächst der Flügel
const IN_HANDS := Vector3(0, 1.0, -0.62)
## Hier steigen die Noten auf (Mitte und halbe Größe), beim Luftklavier über den Händen
const NOTES_AT := Vector3(0, 0.95, -1.15)
const NOTES_BOX := Vector3(0.45, 0.02, 0.2)
const AIR_NOTES_BOX := Vector3(0.3, 0.02, 0.08)

const WOOD := Color("7a3f22")
const WOOD_DARK := Color("4d2614")
const GOLD := Color("d9a441")
const PLATE := Color("c98f3a")
const STRINGS := Color("f0dca0")
const IVORY := Color("f7f0dc")
const EBONY := Color("1d1a1c")
const PAPER := Color("fbf6e6")
const VELVET := Color("a3202c")
const OUTLINE := 0.012

## Name -> [Mesh, Umriss], einmal je Programmlauf gebaut
static var _cache: Dictionary = {}

## Hängt an der Figur; enthält Koffer, Flügel und Hocker
var stage: Node3D
var case_node: Node3D
var piano: Node3D
var stool: Node3D
var player: AudioStreamPlayer3D
var _figure: Node3D
var _notes: CPUParticles3D
var _away := 0.0
var _last := 0.0
var _started := false


## figure: die Spielfigur (Character), notes: die aufsteigenden Noten (das Effekt-Teilchen selbst).
func setup(figure: Node3D, notes: CPUParticles3D) -> void:
	_figure = figure
	_notes = notes
	stage = Node3D.new()
	stage.name = "Klavier"
	figure.add_child(stage)
	case_node = _make("koffer")
	piano = _make("fluegel")
	piano.position = FLOOR
	stool = _make("hocker")
	for node: Node3D in [case_node, piano, stool]:
		stage.add_child(node)
	player = AudioStreamPlayer3D.new()
	player.stream = SOUND
	player.bus = &"Effekte"
	player.unit_size = 7.0
	player.max_db = 0.0
	player.volume_db = -3.0
	stage.add_child(player) # am Flügel: endet mit ihm bei Abbruch
	player.position = FLOOR + Vector3(0, 0.8, 0)
	_place(0.0)
	_play_in_air()


## Läuft jedes Bild, t = Sekunden seit Start des Emotes.
func update(t: float) -> void:
	if stage == null:
		return
	if not _started and stage.is_inside_tree():
		_started = true
		player.play()
	_place(t)
	_play_in_air()
	_notes.emitting = t >= MUSIC_AT and t < END_AT + 0.3
	_away = _away + t - _last if walking_away(_figure) else 0.0
	_last = t
	if _away > WALK_AWAY:
		_figure.call("stop_emote") # räumt über fade_out() alles weg


## Bewegt sich die Figur gerade so, dass sie nicht spielen kann? (Wie Character.EMOTE_FULL_BODY, dazu Sitzen)
static func walking_away(figure: Node3D) -> bool:
	return not figure.get("anim") in ["idle", "cheer", "sit"]


## Luftklavier, solange die Figur sitzt: Koffer, Flügel und Hocker weg, die Noten kommen aus den Händen.
func _play_in_air() -> void:
	var seated: bool = _figure.get("anim") == "sit"
	_notes.position = NOTES_AT
	_notes.emission_box_extents = AIR_NOTES_BOX if seated else NOTES_BOX
	if not seated:
		return
	for node: Node3D in [case_node, piano, stool]:
		node.visible = false
	var hands := Vector3.ZERO
	for arm: String in ["ArmL", "ArmR"]:
		hands += (_figure.get_node("Model/" + arm) as Node3D).transform * Vector3(0, -0.57, 0) / 2.0
	_notes.position = (_figure.get_node("Model") as Node3D).transform * hands + Vector3(0, 0.2, 0)


## Lage und Größe aller Teile zum Zeitpunkt t.
func _place(t: float) -> void:
	case_node.visible = t < LAND_AT or t >= PACK_AT + PACK_TIME
	if t < THROW_AT:
		case_node.position = IN_HANDS
		case_node.scale = Vector3.ONE * maxf(0.01, smoothstep(0.0, 0.15, t))
	elif t < LAND_AT:
		var f := (t - THROW_AT) / (LAND_AT - THROW_AT)
		case_node.position = IN_HANDS.lerp(FLOOR + Vector3(0, 0.17, 0), f) + Vector3(0, 0.6 * f * (1.0 - f), 0)
		case_node.rotation.x = -TAU * f
		case_node.scale = Vector3.ONE
	else:
		case_node.position = FLOOR + Vector3(0, 0.17, 0)
		case_node.rotation.x = 0.0
		case_node.scale = Vector3.ONE * clampf(1.0 - (t - PACK_AT - PACK_TIME) / 0.12, 0.01, 1.0)
	var size := _spring((t - LAND_AT) / OPEN_TIME)
	var seat := _spring((t - LAND_AT - 0.1) / OPEN_TIME)
	if t > PACK_AT:
		size = 1.0 - smoothstep(0.0, 1.0, (t - PACK_AT) / PACK_TIME)
		seat = size
	piano.visible = size > 0.02
	piano.scale = Vector3.ONE * maxf(size, 0.02)
	stool.visible = seat > 0.02
	stool.scale = Vector3.ONE * maxf(seat, 0.02)


## 0 -> 1 mit kleinem Überschwinger
static func _spring(f: float) -> float:
	var g := clampf(f, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * g * g * g + 1.7 * g * g


## Emote vorbei oder abgebrochen: alles weg (mit Ton).
func clear() -> void:
	if is_instance_valid(stage):
		stage.queue_free()
	stage = null


## Fertig aufgebauter Flügel mit Hocker (Vorschaubilder).
static func build_ready() -> Node3D:
	var root := Node3D.new()
	root.name = "Klavier"
	var grand := _make("fluegel")
	grand.position = FLOOR
	root.add_child(grand)
	root.add_child(_make("hocker"))
	return root


## Eine Achtelnote für die Teilchen (flach, gefärbt vom Teilchen-Material).
static func note_mesh() -> ArrayMesh:
	var b := Builder.new()
	b.box(Vector3.ZERO, Vector3(0.075, 0.055, 0.03), Color.WHITE)
	b.box(Vector3(0.03, 0.09, 0), Vector3(0.016, 0.18, 0.02), Color.WHITE)
	b.box(Vector3(0.058, 0.155, 0), Vector3(0.06, 0.03, 0.02), Color.WHITE)
	return b.mesh()


# --- Modelle -----------------------------------------------------------------------------

static func _make(model: String) -> Node3D:
	if not _cache.has(model):
		var b := Builder.new()
		match model:
			"koffer": _build_case(b)
			"hocker": _build_stool(b)
			_: _build_grand(b)
		_cache[model] = [b.mesh(), b.outline()]
	var root := Node3D.new()
	root.name = model.capitalize()
	var paint := StandardMaterial3D.new()
	paint.set_meta(&"glatt", true) # keine Struktur auf Tasten und Saiten, wie Kosmetik (SurfaceDetail)
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.75
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.07, 0.05, 0.1)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.name = ["Mesh", "Umriss"][i]
		mi.mesh = _cache[model][i]
		mi.material_override = [paint, dark][i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


## Koffer mit Griff und Messingecken, Mitte = Ursprung
static func _build_case(b: Builder) -> void:
	b.box(Vector3.ZERO, Vector3(0.6, 0.34, 0.18), WOOD, true)
	b.box(Vector3.ZERO, Vector3(0.61, 0.02, 0.19), GOLD)
	b.box(Vector3(0, 0.215, 0), Vector3(0.18, 0.03, 0.04), EBONY, true)
	for x: float in [-1, 1]:
		b.box(Vector3(0.08 * x, 0.19, 0), Vector3(0.025, 0.05, 0.03), GOLD)
		for y: float in [-1, 1]:
			b.box(Vector3(0.28 * x, 0.15 * y, 0), Vector3(0.06, 0.06, 0.19), GOLD)


## Runder Klavierhocker, steht unter der sitzenden Figur (Boden = 0)
static func _build_stool(b: Builder) -> void:
	b.prism(_circle(0.2, 14), SEAT - 0.09, SEAT - 0.01, VELVET, true)
	b.prism(_circle(0.215, 14), SEAT - 0.13, SEAT - 0.09, WOOD, true)
	b.prism(_circle(0.045, 8), 0.06, SEAT - 0.13, GOLD, true)
	b.box(Vector3(0, 0.04, 0), Vector3(0.36, 0.05, 0.07), WOOD_DARK, true)
	b.box(Vector3(0, 0.04, 0), Vector3(0.07, 0.05, 0.36), WOOD_DARK, true)


## Hammerflügel ohne Deckel (sonst verdeckt er das Gesicht), Ursprung am Boden, Tasten zur Figur (+Z)
static func _build_grand(b: Builder) -> void:
	# Umriss von oben (x, z): links (Bass) lang, rechts geschwungen
	var back := -0.62
	var front := KEY_Z - FLOOR.z - 0.12 # hintere Kante der Tasten
	var rim := PackedVector2Array([Vector2(-0.7, front), Vector2(-0.7, back + 0.12), Vector2(-0.62, back + 0.02),
		Vector2(-0.46, back), Vector2(-0.28, back + 0.03), Vector2(-0.13, back + 0.13), Vector2(-0.02, back + 0.26),
		Vector2(0.12, back + 0.36), Vector2(0.34, back + 0.41), Vector2(0.56, back + 0.45), Vector2(0.67, back + 0.52),
		Vector2(0.7, back + 0.62), Vector2(0.7, front)])
	var middle := Vector2(-0.12, -0.1)
	var inner := _grow(rim, middle, 0.92)
	b.prism(rim, 0.6, 0.8, WOOD, true)
	b.ring(rim, inner, 0.8, 0.88, WOOD, WOOD_DARK)
	b.ring(_grow(rim, middle, 1.012), rim, 0.64, 0.66, GOLD, GOLD)
	b.prism(inner, 0.795, 0.806, PLATE)
	# Saiten laufen von den Tasten nach hinten, bis kurz vor den Rand
	for i in 15:
		var x := -0.58 + i * 0.083
		var from := front - 0.06
		var to := from
		while Geometry2D.is_point_in_polygon(Vector2(x, to - 0.04), inner):
			to -= 0.02
		if from - to > 0.05:
			b.box(Vector3(x, 0.812, (from + to) / 2.0), Vector3(0.008, 0.008, from - to), STRINGS)
	b.box(Vector3(0, 0.825, front - 0.1), Vector3(1.25, 0.03, 0.035), EBONY)
	# Klaviatur mit Backen und Vorsatzbrett
	var keys := KEY_Z - FLOOR.z
	b.box(Vector3(0, 0.63, keys + 0.01), Vector3(1.4, 0.1, 0.3), WOOD, true)
	for side: float in [-1, 1]:
		b.box(Vector3(0.66 * side, 0.74, keys + 0.01), Vector3(0.08, 0.16, 0.3), WOOD, true)
	b.box(Vector3(0, 0.8, front - 0.01), Vector3(1.25, 0.16, 0.03), WOOD_DARK)
	b.box(Vector3(0, 0.81, front + 0.008), Vector3(0.3, 0.035, 0.01), GOLD)
	var white := 2.0 * HALF_KEYS / 21.0
	for i in 21:
		var x := -HALF_KEYS + (i + 0.5) * white
		b.box(Vector3(x, KEY_TOP - 0.02, keys + 0.005), Vector3(white - 0.007, 0.04, 0.24), IVORY)
		if not i % 7 in [2, 6]: # C D E | F G A H: nach E und H keine Obertaste
			b.box(Vector3(x + white / 2.0, KEY_TOP + 0.01, keys - 0.04), Vector3(0.03, 0.035, 0.14), EBONY)
	# Notenpult mit Blatt, der Figur zugewandt
	b.box(Vector3(0, 0.89, front - 0.15), Vector3(0.5, 0.03, 0.05), WOOD_DARK, true)
	b.tilted(Vector3(0, 0.945, front - 0.2), Vector3(0.42, 0.2, 0.015), PAPER, 0.95)
	for i in 4:
		var up := 0.06 - i * 0.04
		b.tilted(Vector3(0, 0.951 + up * 0.58, front - 0.192 - up * 0.81), Vector3(0.34, 0.008, 0.012), EBONY, 0.95)
	# Drei gedrechselte Beine
	for at: Vector2 in [Vector2(-0.58, 0.2), Vector2(0.58, 0.2), Vector2(-0.45, back + 0.16)]:
		b.prism(_circle(0.06, 8, at), 0.48, 0.6, WOOD_DARK, true)
		b.prism(_circle(0.04, 8, at), 0.08, 0.48, WOOD, true)
		b.prism(_circle(0.052, 8, at), 0.0, 0.08, GOLD, true)


static func _circle(radius: float, sides: int, at := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(at + Vector2.from_angle(TAU * i / sides) * radius)
	return out


static func _grow(polygon: PackedVector2Array, middle: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in polygon:
		out.append(middle + (p - middle) * factor)
	return out


## Sammelt Dreiecke mit Vertex-Farben für ein Mesh und seinen Umriss (umgestülpte, etwas größere Hülle
## wie bei cosmetic_mesh.gd). Godot zeichnet die Seite, von der aus die Punkte im Uhrzeigersinn laufen.
class Builder:
	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _colors := PackedColorArray()
	var _rim := PackedVector3Array()

	func mesh() -> ArrayMesh:
		return _to_mesh(_vertices, _normals, _colors)

	func outline() -> ArrayMesh:
		return _to_mesh(_rim, PackedVector3Array(), PackedColorArray())

	func _to_mesh(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		if not normals.is_empty():
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out

	## Viereck a b c d, das nach normal schaut
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
		_tri(a, b, c, normal, color)
		_tri(a, c, d, normal, color)

	func _tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
		var points := [a, b, c]
		if (b - a).cross(c - a).dot(normal) > 0.0: # gegen den Uhrzeigersinn: umdrehen
			points = [a, c, b]
		var linear := color.srgb_to_linear() # Vertex-Farben liest Godot linear (wie cosmetic_mesh.gd)
		for p: Vector3 in points:
			_vertices.append(p)
			_normals.append(normal)
			_colors.append(linear)

	func box(center: Vector3, size: Vector3, color: Color, rim := false) -> void:
		var h := size / 2.0
		prism(PackedVector2Array([Vector2(center.x - h.x, center.z - h.z), Vector2(center.x + h.x, center.z - h.z),
				Vector2(center.x + h.x, center.z + h.z), Vector2(center.x - h.x, center.z + h.z)]),
				center.y - h.y, center.y + h.y, color, rim)

	## Quader, um die Querachse nach hinten gekippt (Notenblatt)
	func tilted(center: Vector3, size: Vector3, color: Color, angle: float) -> void:
		var from := _vertices.size()
		box(Vector3.ZERO, size, color)
		var turn := Basis(Vector3.RIGHT, -angle)
		for i in range(from, _vertices.size()):
			_vertices[i] = turn * _vertices[i] + center
			_normals[i] = turn * _normals[i]

	## Senkrechte Säule über einem Vieleck (x, z), auch mit Einbuchtungen
	func prism(polygon: PackedVector2Array, low: float, high: float, color: Color, rim := false) -> void:
		if Geometry2D.is_polygon_clockwise(polygon):
			polygon = polygon.duplicate()
			polygon.reverse()
		_walls(polygon, low, high, color, 1.0)
		var tris := Geometry2D.triangulate_polygon(polygon)
		_lids(polygon, tris, low, high, color, 1.0)
		if rim:
			_hull(polygon, tris, low - OUTLINE, high + OUTLINE)

	## Wand zwischen zwei gleich langen Vielecken (Rand des Flügels)
	func ring(outer: PackedVector2Array, inner: PackedVector2Array, low: float, high: float, color: Color, inside: Color) -> void:
		var flip := -1.0 if Geometry2D.is_polygon_clockwise(outer) else 1.0
		_walls(outer, low, high, color, flip)
		_walls(inner, low, high, inside, -flip)
		for i in outer.size():
			var k := (i + 1) % outer.size()
			quad(_at(outer[i], high), _at(outer[k], high), _at(inner[k], high), _at(inner[i], high), Vector3.UP, color)
			quad(_at(outer[i], low), _at(outer[k], low), _at(inner[k], low), _at(inner[i], low), Vector3.DOWN, color)

	## side 1: nach außen gewendet (Vieleck gegen den Uhrzeigersinn), -1: nach innen
	func _walls(polygon: PackedVector2Array, low: float, high: float, color: Color, side: float) -> void:
		for i in polygon.size():
			var a := polygon[i]
			var b := polygon[(i + 1) % polygon.size()]
			var out := Vector2(b.y - a.y, a.x - b.x).normalized() * side
			quad(_at(a, low), _at(b, low), _at(b, high), _at(a, high), Vector3(out.x, 0, out.y), color)

	func _lids(polygon: PackedVector2Array, tris: PackedInt32Array, low: float, high: float, color: Color, side: float) -> void:
		for i in range(0, tris.size(), 3):
			for y: float in [low, high]:
				_tri(_at(polygon[tris[i]], y), _at(polygon[tris[i + 1]], y), _at(polygon[tris[i + 2]], y),
						Vector3.UP * side * (1.0 if y == high else -1.0), color)

	func _hull(polygon: PackedVector2Array, tris: PackedInt32Array, low: float, high: float) -> void:
		var big := PackedVector2Array()
		var n := polygon.size()
		for i in n:
			var before := polygon[i] - polygon[(i + n - 1) % n]
			var after := polygon[(i + 1) % n] - polygon[i]
			var out := (Vector2(before.y, -before.x).normalized() + Vector2(after.y, -after.x).normalized()).normalized()
			big.append(polygon[i] + out * OUTLINE * 1.3)
		var helper := Builder.new()
		helper._walls(big, low, high, Color.WHITE, -1.0)
		helper._lids(big, tris, low, high, Color.WHITE, -1.0)
		_rim.append_array(helper._vertices)

	func _at(p: Vector2, y: float) -> Vector3:
		return Vector3(p.x, y, p.y)
