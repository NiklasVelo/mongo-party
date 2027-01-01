extends Node3D
## U-Bahn von Mongo Royale, nur Bild und Ton: Haltestellen, Tunnel, Züge, Anzeigen, Durchsagen, Geräusche. Was fest ist und
## was gilt, steht in br_metro.gd; hier wird es nur gezeigt. Der Server ohne Bild hat diesen Knoten nicht.

const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const BrPlaces := preload("res://minigames/battle_royale/br_places.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")
const MetroShader := preload("res://minigames/battle_royale/br_metro.gdshader")
const Draw := preload("res://minigames/shared/hud_kit.gd").Draw
const Line := BrMetro.Line
const Look := BrMetro.Look
const Step := Line.Step

## Arten der Flächen (br_metro.gdshader)
enum { PLAIN, TILE, CONCRETE, SLABS, BALLAST, GLOW, METAL, STRIPE, BEAM }

const MIND_THE_GAP := "Bitte achten Sie auf den Höhenunterschied zwischen Zug und Bahnsteigkante." # loc
## Kennfarbe je Ort (Fliesenband, Bänke, Schilder)
const COLORS := {
	"town": Color(0.75, 0.16, 0.14), "harbor": Color(0.14, 0.36, 0.66), "mountain": Color(0.48, 0.32, 0.64),
	"lake": Color(0.12, 0.6, 0.66), "forest": Color(0.2, 0.48, 0.24), "western": Color(0.86, 0.5, 0.14),
}
const TILES := Color(0.86, 0.85, 0.8)
const GREY := Color(0.5, 0.5, 0.49)
const TRAIN := Color(0.96, 0.78, 0.2)
const SIGN_BLUE := Color(0.08, 0.2, 0.5)
const LED := Color(1.0, 0.72, 0.2)
const LAMP_EVERY := 12.0
const BRIGHT := 0.92
## Ein Zug quietscht so viele Sekunden, bevor er steht
const SQUEAL := 3.4
## So lange dauert „Zug fährt ein“ bis zum Stillstand (ubahn_einfahrt.wav, mit Rollen und Bremse), kurz davor kommt die Durchsage
const ARRIVAL := 7.5
const CALL := ARRIVAL + 1.2
const ARRIVAL_DB := -2.0

var _metro: BrMetro
var _map_root: Node3D
var _places: Dictionary = {} # Kennung -> Name (deutsch)
var _material: ShaderMaterial
var _root := Node3D.new() # alles Unterirdische außer den Wagen
var _leaves: Array = [] # je Wagen [[Knoten, Seite, Richtung], ...]
var _leds: Array = [] # [[Zug, Label3D], ...]
var _boards: Array = [] # [[Haltestelle, Label3D], ...]
var _rolling: Array = [] # je Zug ein AudioStreamPlayer3D
var _arriving: Array = [] # je Zug der laufende AudioStreamPlayer3D „Zug fährt ein“ oder null
var _called: Array[int] = [] # je Zug die Haltestelle, an der seine Einfahrt schon angesagt ist, oder -1
var _last: Array = [] # je Zug der letzte Stand
var _board_wait := 0.0
var _sun: DirectionalLight3D
var _sun_energy := 1.0
var _panel: PanelContainer
var _panel_text: Label
var _panel_left := 0.0
var _heads: Array[Vector3] = []


func setup(metro: BrMetro, map_root: Node3D, map: BrMap) -> void:
	_metro = metro
	_map_root = map_root
	for place in BrPlaces.PLACES:
		_places[place["id"]] = place["name"]
	_material = ShaderMaterial.new()
	_material.shader = MetroShader
	_material.set_shader_parameter(&"noise_tex", Mesher.noise())
	add_child(_root)
	for stop in Line.STATIONS.size():
		_draw_hall(stop)
	for rings: Array in metro.tunnels:
		_draw_tunnel(rings)
	_draw_entrances(map)
	for frame in metro.frames.size():
		_draw_wagon(frame)
	for train in Line.TRAINS:
		var middle := metro.wagon_node(train * Line.WAGONS + 1)
		_rolling.append(Sfx.attach_loop("ubahn_fahrt", middle, -60.0, 12.0))
		_arriving.append(null)
		_called.append(-1)
	for sun: DirectionalLight3D in get_parent().find_children("*", "DirectionalLight3D", false, false):
		_sun = sun
		_sun_energy = sun.light_energy


## Winzige Probe des Materials für unten: So übersetzt die Grafikkarte den Shader beim Laden, nicht erst auf der Treppe.
func sample() -> Node3D:
	var part := Mesher.Part.new()
	part.block(Vector3.ONE, Vector3.ZERO, Color.WHITE, TILE)
	var node := MeshInstance3D.new()
	node.mesh = part.commit()
	node.material_override = _material
	node.add_child(Models.make_mesh_node(node.mesh, Models.glow_material(Color(0.5, 0.65, 0.75), 0.12)))
	return node


func _name_of(stop: int) -> String:
	return Loc.t(_places[Line.STATIONS[stop]["place"]])


func _node(part: Mesher.Part, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = part.commit()
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _lit(color: Color, bright: float) -> Color:
	return Color(color, bright)


# --- Haltestellen ------------------------------------------------------------------------------------------

func _draw_hall(stop: int) -> void:
	var part := Mesher.Part.new()
	var station: Dictionary = Line.STATIONS[stop]
	var tone: Color = COLORS[station["place"]]
	for entry: Array in _metro.boxes:
		if entry[0] != stop:
			continue
		var box: AABB = entry[1]
		var at := Transform3D(Basis.IDENTITY, box.get_center())
		match entry[2]:
			Look.PLATFORM:
				part.box(at, box.size, _lit(Color(0.62, 0.6, 0.57), BRIGHT), SLABS)
			Look.WALL:
				part.box(at, box.size, _lit(TILES, BRIGHT * 0.95), TILE)
			Look.CEILING:
				part.box(at, box.size, _lit(Color(0.72, 0.72, 0.7), BRIGHT * 0.8), CONCRETE)
			Look.BED:
				part.box(at, box.size, _lit(Color(0.3, 0.27, 0.25), BRIGHT * 0.6), BALLAST)
			Look.STUB:
				part.box(at, box.size, _lit(Color(0.34, 0.33, 0.32), 0.07), CONCRETE)
			Look.PILLAR:
				part.box(at, box.size, _lit(tone, BRIGHT), TILE)
				part.box(at, Vector3(box.size.x + 0.1, 0.25, box.size.z + 0.1), _lit(Color(0.9, 0.88, 0.8), BRIGHT), PLAIN)
			Look.BENCH:
				part.box(at, box.size, _lit(tone.darkened(0.1), BRIGHT), PLAIN)
			Look.BUFFER:
				part.box(at.translated(Vector3.UP * 0.25), Vector3(box.size.x, 0.5, box.size.z), _lit(Color(0.75, 0.12, 0.1), 0.35), PLAIN)
				part.box(at.translated(Vector3.DOWN * 0.25), Vector3(box.size.x * 0.7, 0.6, box.size.z), _lit(GREY, 0.2), METAL)
	var kind: Line.Kind = station["kind"]
	var wide: float = Line.HALL_WIDE[kind]
	var bar := func(u: float, v: float, y: float, size: Vector3, color: Color, look: int) -> void: # size: quer, hoch, längs
		var p := Line.place(stop, u, v)
		part.box(Transform3D(Basis.IDENTITY, Vector3(p.x, y, p.y)), size if station["axis"] == 1 else Vector3(size.z, size.y, size.x), color, look)
	# Bahnsteigkanten: Leitstreifen und helle Kante
	for platform: Array in Line.PLATFORMS[kind]:
		for edge: float in platform:
			if absf(edge) > wide - 0.1:
				continue
			var inward: float = signf((platform[0] + platform[1]) / 2.0 - edge)
			bar.call(edge + inward * 0.12, 0.0, Line.PLATFORM + 0.004, Vector3(0.24, 0.012, 36.0), _lit(Color(0.95, 0.94, 0.9), BRIGHT), PLAIN)
			bar.call(edge + inward * 0.6, 0.0, Line.PLATFORM + 0.004, Vector3(0.3, 0.012, 36.0), _lit(Color(0.95, 0.78, 0.18), BRIGHT), STRIPE)
	# Farbband, Schilder und Lampen
	for s: float in [-1.0, 1.0]:
		bar.call(s * (wide - 0.01), 0.0, -3.2, Vector3(0.04, 0.5, 36.0), _lit(tone, BRIGHT), TILE)
		for v: float in [-13.0, -4.5, 4.5, 13.0]:
			bar.call(s * (wide - 0.03), v, -3.95, Vector3(0.06, 0.62, 4.4), _lit(SIGN_BLUE, BRIGHT), PLAIN)
			_wall_name(stop, s * (wide - 0.075), v, -3.95, -s, 0.36, 4.1)
	var lamps := [-6.2, 6.2] if kind == Line.Kind.SIDE else [-2.45, 2.45]
	if kind == Line.Kind.MAIN:
		lamps.append_array([-7.0, 7.0, -12.5, 12.5])
	for u: float in lamps:
		for i in 6:
			var v := -15.0 + i * 6.0
			if _metro.stairs_at(_at(stop, u, v, 0.0), 0.5) < 0 or kind != Line.Kind.SIDE:
				bar.call(u, v, Line.CEILING - 0.08, Vector3(0.22, 0.1, 3.4), _lit(Color(1.0, 0.96, 0.86), 1.0), GLOW)
	_draw_tracks(part, stop, bar)
	_draw_stairs(part, stop)
	_node(part, _root)
	# Zugzielanzeiger
	for s: float in [-1.0, 1.0]:
		for u: float in ([-5.0, 5.0] if kind == Line.Kind.SIDE else [0.0]):
			var v := s * (4.5 if kind != Line.Kind.MAIN else 0.35)
			if kind == Line.Kind.SIDE:
				v = -float(station["stairs"][0][1]) * 3.0 + s * 0.14
			elif kind == Line.Kind.ISLAND:
				v = -float(station["stairs"][0][1]) * 5.0 + s * 0.14
			else:
				v = s * 0.14
			if s > 0.0:
				bar.call(u, v - s * 0.14, -2.75, Vector3(2.7, 0.75, 0.2), _lit(Color(0.05, 0.05, 0.07), BRIGHT), PLAIN)
				bar.call(u, v - s * 0.14, -2.0, Vector3(0.08, 0.8, 0.08), _lit(GREY, BRIGHT), METAL)
			var label := _label(28, LED, 0.0062)
			label.position = _at(stop, u, v, -2.75)
			label.rotation.y = _facing(stop, Vector2(0, s))
			_root.add_child(label)
			_boards.append([stop, label])


static func _at(stop: int, u: float, v: float, y: float) -> Vector3:
	var p := Line.place(stop, u, v)
	return Vector3(p.x, y, p.y)


## Drehung, damit ein Schild in die Richtung (u, v) zeigt.
static func _facing(stop: int, way: Vector2) -> float:
	var d := Line.place(stop, way.x, way.y) - Line.place(stop, 0, 0)
	return atan2(d.x, d.y)


func _label(size: int, color: Color, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.font = PartyTheme.TitleFont
	label.font_size = size * 2
	label.pixel_size = pixel / 2.0
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	label.shaded = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # die Texte sind schon übersetzt
	label.visibility_range_end = 45.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return label


## Name der Haltestelle an der Wand, so groß, wie er auf die Tafel passt.
func _wall_name(stop: int, u: float, v: float, y: float, way: float, tall: float, wide: float) -> void:
	var label := _label(48, Color.WHITE, tall / 48.0)
	label.text = _name_of(stop)
	var long := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
	label.pixel_size *= minf(1.0, wide / maxf(long, 0.1))
	label.position = _at(stop, u, v, y)
	label.rotation.y = _facing(stop, Vector2(way, 0))
	_root.add_child(label)


## Gleise in der Halle; im Hauptbahnhof auch die, die ins Nichts führen.
func _draw_tracks(part: Mesher.Part, stop: int, bar: Callable) -> void:
	var kind: Line.Kind = Line.STATIONS[stop]["kind"]
	var tracks: Array = [[Line.TRACK if kind == Line.Kind.SIDE else Line.TRACK_ISLAND, Line.HALF_HALL]]
	if kind == Line.Kind.MAIN:
		for u in Line.DEAD_TRACKS:
			tracks.append([u, Line.HALF_HALL + Line.STUB - 4.0])
	for track: Array in tracks:
		for s: float in [-1.0, 1.0]:
			var reach: float = track[1]
			for i in int(reach * 2.0 / 0.9):
				var v := -reach + 0.45 + i * 0.9
				bar.call(s * track[0], v, Line.BED + 0.04, Vector3(2.3, 0.1, 0.24), _lit(Color(0.34, 0.25, 0.18), BRIGHT * 0.6 if absf(v) < 18.0 else 0.08), CONCRETE)
			for side: float in [-0.72, 0.72]:
				bar.call(s * track[0] + side, 0.0, Line.BED + 0.15, Vector3(0.08, 0.13, 36.0), _lit(Color(0.72, 0.7, 0.68), BRIGHT * 0.8), METAL)
				if reach > 20.0:
					for end: float in [-1.0, 1.0]:
						bar.call(s * track[0] + side, end * (18.0 + reach) / 2.0, Line.BED + 0.15, Vector3(0.08, 0.13, reach - 18.0), _lit(Color(0.6, 0.55, 0.5), 0.1), METAL)


## Stufen auf dem Keil, Wangen und Handlauf. Nach oben kommt Tageslicht dazu.
func _draw_stairs(part: Mesher.Part, stop: int) -> void:
	for index in Line.stairs().size():
		var stair: Array = Line.stairs()[index]
		if stair[0] != stop:
			continue
		var level := _metro.levels[index]
		var count := 40
		var rise := (level - Line.PLATFORM) / count
		var run: float = (stair[4] - stair[3]) / count
		var half := Line.STAIR_WIDE / 2.0
		var turn := _facing(stop, Vector2(0, -stair[2]))
		for i in count:
			var light := lerpf(BRIGHT, 1.15, smoothstep(0.4, 1.0, float(i) / count))
			var center := _at(stop, stair[1], stair[3] + run * (i + 0.5), Line.PLATFORM + rise * (i + 1) - 0.16)
			part.box(Transform3D(Basis(Vector3.UP, turn), center), Vector3(half * 2.0, 0.3, absf(run) + 0.01), _lit(Color(0.6, 0.59, 0.57), light), CONCRETE)
			part.box(Transform3D(Basis(Vector3.UP, turn), center + Vector3(0, 0.152, 0) - Basis(Vector3.UP, turn) * Vector3(0, 0, -absf(run) * 0.42)), Vector3(half * 2.0, 0.012, 0.05), _lit(Color(0.95, 0.8, 0.25), light), PLAIN)
		for side: float in [-1.0, 1.0]: # Wangen: Dreiecke unter der Treppe
			var u: float = stair[1] + side * half
			var a := _at(stop, u, stair[3], Line.PLATFORM)
			var b := _at(stop, u, stair[4], Line.PLATFORM)
			var c := _at(stop, u, stair[4], level)
			var inside := _at(stop, stair[1], (stair[3] + stair[4]) / 2.0, Line.PLATFORM + 1.0)
			part.tri_out(a, b, c, inside, _lit(TILES, BRIGHT * 0.9), TILE)
			# Handlauf
			var from := _at(stop, stair[1] + side * (half - 0.08), stair[3], Line.PLATFORM + 0.95)
			var to := _at(stop, stair[1] + side * (half - 0.08), stair[4], level + 0.95)
			var rail := Transform3D(Basis.looking_at(to - from), (from + to) / 2.0)
			part.box(rail, Vector3(0.06, 0.06, from.distance_to(to)), _lit(Color(0.75, 0.76, 0.78), 1.0), METAL)
			for k in 7:
				var foot := from.lerp(to, (k + 0.5) / 7.0)
				part.box(Transform3D(Basis.IDENTITY, foot + Vector3.DOWN * 0.45), Vector3(0.05, 0.9, 0.05), _lit(Color(0.6, 0.6, 0.62), 1.0), METAL)
		# Schacht von innen: Kacheln bis zum Gelände
		var low: float = stair[4] - stair[2] * Line.HOLE_LONG
		for side: float in [-1.0, 1.0]:
			_panel_quad(part, stop, [stair[1] + side * (half - 0.005), low], [stair[1] + side * (half - 0.005), stair[4]], Line.CEILING, level, Vector2(-side, 0))
		_panel_quad(part, stop, [stair[1] - half, low + stair[2] * 0.405], [stair[1] + half, low + stair[2] * 0.405], Line.CEILING, level, Vector2(0, stair[2]))


func _panel_quad(part: Mesher.Part, stop: int, from: Array, to: Array, low: float, high: float, way: Vector2) -> void:
	var a := _at(stop, from[0], from[1], low)
	var b := _at(stop, to[0], to[1], low)
	var c := b + Vector3.UP * (high - low)
	var d := a + Vector3.UP * (high - low)
	var behind := (a + c) / 2.0 - (_at(stop, way.x, way.y, 0) - _at(stop, 0, 0, 0))
	part.tri_out(a, b, c, behind, _lit(TILES, 1.0), TILE)
	part.tri_out(a, c, d, behind, _lit(TILES, 1.0), TILE)


# --- Tunnel ----------------------------------------------------------------------------------------------------

## Lampe alle LAMP_EVERY Meter: so hell ist es an dieser Stelle.
static func _tunnel_light(s: float) -> float:
	var off := absf(fposmod(s, LAMP_EVERY) - LAMP_EVERY / 2.0) # 0 unter der Lampe
	return 0.035 + 0.17 * exp(-off * off / 5.0)


func _draw_tunnel(rings: Array) -> void:
	var part := Mesher.Part.new()
	var wall := Color(0.46, 0.44, 0.42)
	for k in rings.size() - 1:
		var a := BrMetro.ring_corners(rings[k])
		var b := BrMetro.ring_corners(rings[k + 1])
		var s0: float = rings[k][0]
		var s1: float = rings[k + 1][0]
		var ends := minf(k, rings.size() - 2 - k) * BrMetro.TUNNEL_STEP
		var extra := 0.35 * exp(-ends * 0.4) # Licht aus der Haltestelle
		var la := _lit(wall, _tunnel_light(s0) + extra)
		var lb := _lit(wall, _tunnel_light(s1) + extra)
		var inside := (a[0] + a[2] + b[0] + b[2]) / 4.0
		for side in 4:
			var next := (side + 1) % 4
			var floor_ := side == 0
			_strip(part, a[side], b[side], b[next], a[next], la if not floor_ else _lit(Color(0.3, 0.27, 0.25), la.a), lb if not floor_ else _lit(Color(0.3, 0.27, 0.25), lb.a), inside, BALLAST if floor_ else CONCRETE, s0, s1)
		# Gleise
		var at: Array = [_metro.line.at(s0), _metro.line.at(s1)]
		for way: int in [-1, 1]:
			var ends_at: Array[Vector2] = [_metro.line.on_track(s0, way), _metro.line.on_track(s1, way)]
			var side_way := Vector2(-sin(at[0][1]), cos(at[0][1]))
			for rail: float in [-0.72, 0.72]:
				var p := ends_at[0] + side_way * rail
				var q := ends_at[1] + Vector2(-sin(at[1][1]), cos(at[1][1])) * rail
				var from := Vector3(p.x, Line.BED + 0.15, p.y)
				var to := Vector3(q.x, Line.BED + 0.15, q.y)
				part.box(Transform3D(Basis.looking_at(to - from), (from + to) / 2.0), Vector3(0.08, 0.13, from.distance_to(to) + 0.02), _lit(Color(0.72, 0.7, 0.68), la.a + 0.06), METAL, INF, 2 | 4 | 8)
			for i in 2:
				var p := ends_at[0].lerp(ends_at[1], 0.25 + 0.5 * i)
				part.box(Transform3D(Basis(Vector3.UP, atan2(-side_way.y, side_way.x)), Vector3(p.x, Line.BED + 0.04, p.y)), Vector3(2.3, 0.1, 0.26), _lit(Color(0.36, 0.27, 0.2), la.a), CONCRETE, INF, 2)
		# Lampen und Kabel an der Wand
		if floori(s0 / LAMP_EVERY + 0.5) != floori(s1 / LAMP_EVERY + 0.5):
			var left := (a[3] + b[3]) / 2.0
			var right := (a[2] + b[2]) / 2.0
			for spot: Array in [[left, right], [right, left]]:
				var p: Vector3 = spot[0] + (spot[1] - spot[0]).normalized() * 0.08 + Vector3.DOWN * 0.7
				part.box(Transform3D(Basis.looking_at((b[0] - a[0]).normalized()), p), Vector3(0.12, 0.16, 0.7), _lit(Color(1.0, 0.86, 0.6), 1.0), GLOW)
	var node := _node(part, _root)
	node.name = "Tunnel"


func _strip(part: Mesher.Part, a: Vector3, b: Vector3, c: Vector3, d: Vector3, first: Color, second: Color, inside: Vector3, kind: int, s0: float, s1: float) -> void:
	# tri_out zeigt vom Punkt weg; hier soll die Fläche nach innen zeigen, also liegt der Punkt gespiegelt dahinter
	var behind := (a + c) - inside
	var wide := a.distance_to(d)
	for corner: Array in [[a, b, c, first, second, second, Vector2(s0, 0), Vector2(s1, 0), Vector2(s1, wide)], [a, c, d, first, second, first, Vector2(s0, 0), Vector2(s1, wide), Vector2(s0, wide)]]:
		var from := part.colors.size()
		part.tri_out(corner[0], corner[1], corner[2], behind, corner[3], kind)
		var swapped: bool = part.verts[from + 1] != corner[1]
		part.colors[from + 1].a = (corner[5] if swapped else corner[4]).a
		part.colors[from + 2].a = (corner[4] if swapped else corner[5]).a
		part.uvs[from] = corner[6]
		part.uvs[from + 1] = corner[8] if swapped else corner[7]
		part.uvs[from + 2] = corner[7] if swapped else corner[8]


# --- Eingänge an der Oberfläche ------------------------------------------------------------------------------------

## Brüstung, Dach und das U-Schild. Hängen an der Insel, damit sie auch auf dem Foto für die Karte sind.
func _draw_entrances(map: BrMap) -> void:
	var part := Mesher.Part.new()
	var kinds := Mesher.Kind
	for entry: Array in _metro.boxes:
		var box: AABB = entry[1]
		var at := Transform3D(Basis.IDENTITY, box.get_center())
		var tone: Color = COLORS[Line.STATIONS[entry[0]]["place"]]
		if entry[2] == Look.RIM:
			var post := box.size.x < 0.25 and box.size.z < 0.25
			part.box(at, box.size, Color(0.3, 0.32, 0.36) if post else Color(0.72, 0.7, 0.66), kinds.METAL if post else kinds.PLASTER, box.end.y - 1.4)
			if not post:
				part.box(Transform3D(Basis.IDENTITY, Vector3(box.get_center().x, box.end.y + 0.03, box.get_center().z)), Vector3(box.size.x + 0.06, 0.08, box.size.z + 0.06), tone, kinds.PLAIN, -9.0)
		elif entry[2] == Look.ROOF:
			part.box(at, box.size, Color(0.24, 0.27, 0.32), kinds.METAL, -9.0)
			part.box(at, Vector3(box.size.x + 0.08, 0.09, box.size.z + 0.08), tone, kinds.PLAIN, -9.0)
	for index in map.entrances.size():
		var stair: Array = map.entrances[index][0]
		var level: float = map.entrances[index][1]
		var foot := _at(stair[0], stair[1], stair[4] - stair[2] * 0.2, level + 3.15)
		part.block(Vector3(0.14, 0.5, 0.14), foot + Vector3.UP * 0.25, Color(0.3, 0.32, 0.36), kinds.METAL, Vector3.ZERO, -9.0)
		part.block(Vector3(1.1, 1.1, 1.1), foot + Vector3.UP * 1.05, SIGN_BLUE.lightened(0.1), kinds.PLAIN, Vector3.ZERO, -9.0)
		for i in 4:
			var letter := _label(96, Color.WHITE, 0.0105)
			letter.text = "U"
			letter.visibility_range_end = 120.0
			letter.rotation.y = i * PI / 2.0
			letter.position = foot + Vector3.UP * 1.05 + Basis(Vector3.UP, i * PI / 2.0) * Vector3(0, 0, 0.56)
			_map_root.add_child(letter)
		# Tafel über dem Eingang
		var stop: int = stair[0]
		var way := Vector2(0, stair[2])
		part.box(Transform3D(Basis(Vector3.UP, _facing(stop, way)), _at(stop, stair[1], stair[4] + stair[2] * 0.22, level + 2.7)), Vector3(3.6, 0.55, 0.08), SIGN_BLUE, kinds.PLAIN, -9.0)
		var name_ := _label(48, Color.WHITE, 0.34 / 48.0)
		name_.text = _name_of(stop)
		var long := name_.font.get_string_size(name_.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_.font_size).x * name_.pixel_size
		name_.pixel_size *= minf(1.0, 3.3 / maxf(long, 0.1))
		name_.position = _at(stop, stair[1], stair[4] + stair[2] * 0.28, level + 2.7)
		name_.rotation.y = _facing(stop, way)
		_map_root.add_child(name_)
	_map_root.add_child(part.node())


# --- Wagen ---------------------------------------------------------------------------------------------------------

func _draw_wagon(frame: int) -> void:
	var node := _metro.wagon_node(frame)
	var wagon := frame % Line.WAGONS
	var part := Mesher.Part.new()
	var x := BrMetro.INSIDE.x
	var y := BrMetro.INSIDE.y
	var z := BrMetro.INSIDE.z - 0.12 # kleine Fuge zwischen den Wagen
	var white := _lit(Color(0.93, 0.92, 0.88), 0.9)
	var yellow := _lit(TRAIN, 0.95)
	var dark := _lit(Color(0.16, 0.17, 0.2), 0.8)
	var seat := _lit(Color(0.16, 0.34, 0.62), 0.95)
	part.block(Vector3(x * 2.0, 0.2, z * 2.0), Vector3(0, -0.1, 0), _lit(Color(0.36, 0.38, 0.42), 0.95), SLABS)
	part.block(Vector3(2.3, 0.55, z * 2.0 - 0.6), Vector3(0, -0.45, 0), dark, METAL)
	for s: float in [-1.0, 1.0]: # Drehgestelle
		part.block(Vector3(1.9, 0.5, 2.0), Vector3(0, -0.72, s * Line.BOGIE), dark, METAL)
	part.block(Vector3(x * 2.0, 0.15, z * 2.0), Vector3(0, y + 0.075, 0), white, METAL)
	for s: float in [-1.0, 1.0]:
		var wall := s * (x - 0.05)
		var spans: Array = [[-z, -3.4], [-1.8, 1.8], [3.4, z]]
		for span: Array in spans:
			var middle: float = (span[0] + span[1]) / 2.0
			var long: float = span[1] - span[0]
			part.block(Vector3(0.1, 0.95, long), Vector3(wall, 0.475, middle), yellow, METAL)
			part.block(Vector3(0.1, y - 1.9, long), Vector3(wall, (y + 1.9) / 2.0, middle), white, METAL)
			for end: float in [span[0] + 0.07, span[1] - 0.07]:
				part.block(Vector3(0.1, 0.95, 0.14), Vector3(wall, 1.425, end), white, METAL)
			part.block(Vector3(0.112, 0.1, long), Vector3(wall, 0.93, middle), dark, METAL)
		for door in BrMetro.DOORS_Z:
			part.block(Vector3(0.1, y - BrMetro.DOOR_HIGH, BrMetro.DOOR_WIDE), Vector3(wall, (y + BrMetro.DOOR_HIGH) / 2.0, door), white, METAL)
			for pole: float in [-0.95, 0.95]:
				part.block(Vector3(0.05, y, 0.05), Vector3(s * 0.98, y / 2.0, door + pole), _lit(Color(0.95, 0.8, 0.25), 1.0), METAL)
		part.block(Vector3(0.5, 0.12, 3.2), Vector3(s * (x - 0.35), 0.4, 0), seat, PLAIN)
		part.block(Vector3(0.4, 0.34, 3.2), Vector3(s * (x - 0.33), 0.17, 0), dark, METAL)
		part.block(Vector3(0.08, 0.5, 3.2), Vector3(s * (x - 0.14), 0.7, 0), seat, PLAIN)
		part.block(Vector3(0.14, 0.05, z * 2.0 - 0.6), Vector3(s * 0.55, y - 0.03, 0), _lit(Color(1.0, 0.97, 0.9), 1.0), GLOW)
		part.block(Vector3(0.04, 0.04, z * 2.0 - 1.0), Vector3(s * 0.8, 1.98, 0), _lit(Color(0.8, 0.8, 0.82), 1.0), METAL)
		# Stirnwände
		var front := wagon == 0 and s < 0.0
		var rear := wagon == Line.WAGONS - 1 and s > 0.0
		var end := s * (z - 0.05)
		var face := yellow if front or rear else white
		part.block(Vector3(x * 2.0, 1.05, 0.12), Vector3(0, 0.525, end), face, METAL)
		part.block(Vector3(x * 2.0, y - 2.0, 0.12), Vector3(0, (y + 2.0) / 2.0, end), face, METAL)
		for side: float in [-1.0, 1.0]:
			part.block(Vector3(0.3, 0.95, 0.12), Vector3(side * (x - 0.15), 1.525, end), face, METAL)
			if front or rear:
				part.block(Vector3(0.34, 0.2, 0.1), Vector3(side * 0.95, 0.45, end + s * 0.05), _lit(Color(1.0, 0.95, 0.8) if front else Color(1.0, 0.08, 0.05), 1.0), BEAM if front else GLOW)
		if not front:
			var led := _label(26, LED, 0.0058)
			led.position = Vector3(0, y - 0.24, end - s * 0.075)
			led.rotation.y = PI if s > 0.0 else 0.0
			node.add_child(led)
			_leds.append([frame / Line.WAGONS, led])
			part.block(Vector3(2.1, 0.3, 0.02), Vector3(0, y - 0.24, end - s * 0.063), _lit(Color(0.05, 0.05, 0.07), 1.0), PLAIN)
	_node(part, node)
	# Scheiben
	var glass := Mesher.Part.new()
	for s: float in [-1.0, 1.0]:
		for span: Array in [[-z, -3.4], [-1.8, 1.8], [3.4, z]]:
			glass.block(Vector3(0.02, 0.95, span[1] - span[0]), Vector3(s * (x - 0.05), 1.42, (span[0] + span[1]) / 2.0), Color.WHITE, PLAIN)
		glass.block(Vector3(x * 2.0 - 0.6, 0.95, 0.02), Vector3(0, 1.52, s * (z - 0.05)), Color.WHITE, PLAIN)
	node.add_child(Models.make_mesh_node(glass.commit(), Models.glow_material(Color(0.5, 0.65, 0.75), 0.12)))
	# Türflügel, je Seite und Richtung ein Netz
	var leaves: Array = []
	for side in 2:
		for way: float in [-1.0, 1.0]:
			var leaf := Mesher.Part.new()
			var at := (float(side) * 2.0 - 1.0) * (x - 0.05)
			for door in BrMetro.DOORS_Z:
				var middle: float = door + way * 0.4
				leaf.block(Vector3(0.06, 0.95, 0.79), Vector3(at, 0.475, middle), yellow, METAL)
				leaf.block(Vector3(0.06, 0.25, 0.79), Vector3(at, 1.975, middle), white, METAL)
				for end: float in [-0.34, 0.34]:
					leaf.block(Vector3(0.06, 0.9, 0.11), Vector3(at, 1.4, middle + end), dark if signf(end) == -way else white, METAL)
			var leaf_node := _node(leaf, node)
			var pane := Mesher.Part.new()
			for door in BrMetro.DOORS_Z:
				pane.block(Vector3(0.02, 0.9, 0.58), Vector3(at, 1.4, door + way * 0.4), Color.WHITE, PLAIN)
			leaf_node.add_child(Models.make_mesh_node(pane.commit(), Models.glow_material(Color(0.5, 0.65, 0.75), 0.12)))
			leaves.append([leaf_node, side, way])
	_leaves.append(leaves)


# --- Jedes Bild -----------------------------------------------------------------------------------------------------

## eye: Standort der Kamera; ride: Wagen, in dem die gezeigte Figur mitfährt, oder -1.
func update(delta: float, eye: Vector3, ride: int) -> void:
	var below := ride >= 0 or _metro.is_below(eye)
	var stair_near := INF
	for stair: Array in Line.stairs():
		stair_near = minf(stair_near, Line.hole(stair).get_center().distance_to(Vector2(eye.x, eye.z)))
	_root.visible = below or stair_near < 45.0
	_metro.visible = _root.visible
	_map_root.visible = not below or stair_near < 26.0
	if _sun: # unter der Erde scheint keine Sonne, die Figuren sollen aber zu sehen sein
		_sun.light_energy = move_toward(_sun.light_energy, _sun_energy * (0.35 if below else 1.0), delta * 2.5)
		_sun.shadow_opacity = 0.0 if below else 1.0 # die Häuser oben werfen hier keine; nicht abschalten, das wäre eine neue Shader-Variante
	_heads.clear()
	var ways: Array[Vector3] = []
	for train in Line.TRAINS:
		var front := _metro.frames[train * Line.WAGONS]
		_heads.append(front * Vector3(0, 0.45, -BrMetro.INSIDE.z - 0.3))
		ways.append(-front.basis.z)
	_material.set_shader_parameter(&"lamp_at", PackedVector3Array(_heads))
	_material.set_shader_parameter(&"lamp_way", PackedVector3Array(ways))
	for frame in _leaves.size():
		var state: Dictionary = _metro.trains[frame / Line.WAGONS]
		var sides := Line.door_sides(state["stop"])
		for leaf: Array in _leaves[frame]:
			var open: float = smoothstep(0.0, 1.0, state["door"]) * sides[leaf[1]]
			(leaf[0] as Node3D).position.z = leaf[2] * 0.76 * open
	for train in Line.TRAINS:
		_sounds(train, below)
		_events(train, eye, ride)
	_board_wait -= delta
	if _board_wait <= 0.0:
		_board_wait = 0.4
		_write_boards(eye)
	_panel_left -= delta
	if _panel:
		_panel.modulate.a = clampf(_panel_left * 2.0, 0.0, 1.0)
		_panel.visible = _panel_left > 0.0


func _sounds(train: int, below: bool) -> void:
	var share: float = _metro.trains[train]["speed"] / Line.SPEED
	var away := 0.0 if below else -16.0 # durch die Erde
	# In „Zug fährt ein“ steckt das Rollen schon drin
	var arriving := _arriving[train] != null and is_instance_valid(_arriving[train])
	if arriving:
		_set_loud(_arriving[train], ARRIVAL_DB + away)
	var player: AudioStreamPlayer3D = _rolling[train]
	if player == null:
		return
	_set_loud(player, lerpf(-34.0, 0.0, sqrt(share)) + away if share > 0.01 and not arriving else -60.0)
	player.pitch_scale = lerpf(0.72, 1.04, share)


static func _set_loud(player: AudioStreamPlayer3D, loud: float) -> void:
	player.volume_db = loud
	player.max_db = loud


## Was sich seit dem letzten Bild getan hat: Bremsen, Türen, Durchsagen.
func _events(train: int, eye: Vector3, ride: int) -> void:
	var now: Dictionary = _metro.trains[train]
	if _last.size() <= train:
		_last.append(now)
		return
	var old: Dictionary = _last[train]
	_last[train] = now
	if old["stop"] != now["stop"] and now["step"] != Step.DRIVE:
		return # gesprungen (später dazugekommen)
	var aboard: bool = ride >= 0 and ride / Line.WAGONS == train
	var waiting: bool = ride < 0 and _metro.hall_at(eye) == now["stop"]
	if now["held"] >= 0.0:
		_called[train] = -1
	elif waiting:
		_call_arrival(train, now, eye)
	if now["held"] < 0.0 and old["eta"] > SQUEAL and now["eta"] <= SQUEAL and not is_instance_valid(_arriving[train]):
		# Wer mitfährt, hört die Bremse des eigenen Wagens
		Sfx.play_on("ubahn_bremse", _metro.wagon_node(ride if aboard else train * Line.WAGONS), -5.0, 9.0)
	if old["step"] == now["step"]:
		if now["step"] == Step.DRIVE and aboard and _since_start(old) < 1.2 and _since_start(now) >= 1.2:
			_announce(tr("Nächster Halt: %s") % _name_of(now["stop"]), eye)
		return
	match now["step"]:
		Step.BRAKE:
			if aboard:
				_announce("%s\n%s" % [_name_of(now["stop"]), Loc.t(MIND_THE_GAP)], eye)
		Step.OPEN:
			for wagon in Line.WAGONS:
				Sfx.play_on("ubahn_tuer_auf", _metro.wagon_node(train * Line.WAGONS + wagon), -7.0, 5.0)
		Step.WARN:
			for wagon in Line.WAGONS:
				Sfx.play_on("ubahn_tuer_zu", _metro.wagon_node(train * Line.WAGONS + wagon), -7.0, 5.0)


## Für Wartende am Bahnsteig: Durchsage, dann fährt der Zug ein. Wer erst mittendrin die Treppe herunterkommt, hört den Rest.
func _call_arrival(train: int, now: Dictionary, eye: Vector3) -> void:
	var eta: float = now["eta"]
	if eta <= CALL and eta > 2.0 and _called[train] != now["stop"]:
		_called[train] = now["stop"]
		var next := posmod(int(now["stop"]) + Line.way_of(train), Line.STATIONS.size())
		_announce("%s\n%s" % [tr("Zug Richtung %s fährt ein.") % _name_of(next), Loc.t(MIND_THE_GAP)], eye)
	if eta <= ARRIVAL and eta > SQUEAL and not is_instance_valid(_arriving[train]):
		# Das Näherkommen steckt in der Aufnahme, deshalb weit zu hören; am Zug hängt sie nur für die Richtung
		_arriving[train] = Sfx.play_on("ubahn_einfahrt", _metro.wagon_node(train * Line.WAGONS), ARRIVAL_DB, 45.0, ARRIVAL - eta)


## Sekunden seit der Abfahrt, aus dem Tempo (nur beim Anfahren richtig, danach groß genug)
static func _since_start(state: Dictionary) -> float:
	return state["speed"] / Line.ACCEL


func _write_boards(eye: Vector3) -> void:
	for entry: Array in _leds:
		var state: Dictionary = _metro.trains[entry[0]]
		var label: Label3D = entry[1]
		label.text = _name_of(state["stop"])
		var long := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
		label.pixel_size = minf(0.0029, 1.95 / maxf(long, 1.0))
	for entry: Array in _boards:
		var label: Label3D = entry[1]
		if label.global_position.distance_to(eye) > 45.0:
			continue
		var lines := PackedStringArray()
		for train in Line.TRAINS:
			var next := posmod(int(entry[0]) + Line.way_of(train), Line.STATIONS.size())
			var wait := ceili(_metro.line.wait_for(train, entry[0], _metro.time))
			lines.append("%s   %s" % [_name_of(next), "%d:%02d" % [wait / 60, wait % 60] if wait > 0 else Loc.t("jetzt")])
		label.text = "\n".join(lines)
		var widest := 0.0
		for text in lines:
			widest = maxf(widest, label.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x)
		label.pixel_size = minf(0.0036, 2.5 / maxf(widest, 1.0))


# --- Durchsage und Karte ---------------------------------------------------------------------------------------------------

func setup_board(hud: Control) -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", Draw.flat(Color(0.03, 0.04, 0.08, 0.82), 8, Color(LED, 0.6), 1))
	_panel_text = Label.new()
	_panel_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_panel_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_text.custom_minimum_size = Vector2(560, 0)
	_panel_text.add_theme_font_size_override("font_size", 19)
	_panel_text.add_theme_color_override("font_color", LED.lightened(0.25))
	_panel_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_panel_text)
	hud.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = 124.0
	_panel.visible = false


## Die Durchsage weicht der großen Karte nach links aus; free_right: so weit rechts (Pixel) darf sie reichen.
func make_room(free_right: float) -> void:
	if _panel == null:
		return
	var half := maxf(_panel.get_combined_minimum_size().x, _panel_text.custom_minimum_size.x) / 2.0
	var shift := minf(0.0, free_right - _panel.get_viewport_rect().size.x / 2.0 - half)
	_panel.offset_left = shift - half
	_panel.offset_right = shift + half


func _announce(text: String, at: Vector3) -> void:
	if _panel == null:
		return
	_panel_text.text = text
	_panel_left = 5.5
	Sfx.play_at("ubahn_gong", at, -4.0, 20.0, 0.0)


## Linie und Haltestellen für die Karte (x/z in Metern)
func map_line() -> PackedVector2Array:
	var points := PackedVector2Array()
	var count := ceili(_metro.line.length / 4.0)
	for i in count + 1:
		points.append(_metro.line.at(_metro.line.length * i / count)[0])
	return points


func map_stops() -> PackedVector2Array:
	var points := PackedVector2Array()
	for station in Line.STATIONS:
		points.append(station["at"])
	return points


## Je Zug die Stelle seines mittleren Wagens
func train_marks() -> PackedVector2Array:
	var points := PackedVector2Array()
	for train in Line.TRAINS:
		var at := _metro.frames[train * Line.WAGONS + 1].origin
		points.append(Vector2(at.x, at.z))
	return points
