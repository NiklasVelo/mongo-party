extends RefCounted
## Bergab-Strecken für das Seifenkistenrennen: offene Kurve (Catmull-Rom) mit Gefälle,
## Sprungschanzen und Hindernissen. Liefert Mittellinie, Höhen und Hilfsfunktionen für die
## Fahrphysik und baut die Optik (Gelände, Fahrbahn, Bande, Schanzen, Start, Ziel, Deko).
## Alles deterministisch, also auf allen Rechnern gleich. Welche Strecke (LAYOUTS) drankommt,
## folgt aus GameManager.round_seed (vom Server gewürfelt, an alle verteilt).

const HALF_WIDTH := 5.0
## Strohballen-Begrenzung (seitlicher Abstand zur Mitte)
const LIMIT := HALF_WIDTH + 1.6
const STEP := 2.0
## So breit bleibt das Gelände neben der Bande flach, bevor die Hänge ansteigen. Schmaler
## stoßen die 4 m großen Geländedreiecke am Hangfuß durch den Fahrbahnrand.
const SHOULDER := 3.4
const START_HEIGHT := 0.0 # Höhen werden beim Abtasten berechnet (oben = 0, nach unten negativ)

## Heuwiese (die erste Strecke)
const CONTROL: Array[Vector2] = [
	Vector2(0, 30), Vector2(0, 0), Vector2(0, -40), Vector2(22, -80), Vector2(55, -108),
	Vector2(52, -158), Vector2(15, -188), Vector2(-30, -212), Vector2(-56, -258),
	Vector2(-42, -308), Vector2(0, -334), Vector2(40, -360), Vector2(60, -410),
	Vector2(44, -460), Vector2(4, -488), Vector2(-36, -518), Vector2(-46, -568),
	Vector2(-22, -610), Vector2(8, -650), Vector2(-15, -690), Vector2(-45, -720),
	Vector2(-40, -765), Vector2(-12, -790), Vector2(-6, -830), Vector2(-6, -870),
]
## Sprungschanzen: Anteil der Strecke. Rampe steigt gegenüber der Fahrbahn um
## KICK_HEIGHT auf KICK_LEN Meter; an der Kante hebt die Kiste ab (siehe seifenkiste.gd).
const JUMPS: Array[float] = [0.14, 0.28, 0.42, 0.56, 0.7, 0.84]
## Alle Strecken. control: Stützpunkte (die ersten ~70 m gerade, das ist die Startrampe),
## jumps: Schanzen als Anteil der Strecke, grade: mittleres Gefälle, theme: Optik (THEMES).
const LAYOUTS: Array[Dictionary] = [
	{ "name": "Heuwiese", "theme": "wiese", "control": CONTROL, "jumps": JUMPS, "grade": 0.12, # loc
		"obstacle_seed": 5150, "decor_seed": 7311 },
	{ "name": "Schneehang", "theme": "winter", "grade": 0.13, "obstacle_seed": 6262, "decor_seed": 6263,
		"jumps": [0.12, 0.25, 0.38, 0.5, 0.62, 0.74, 0.86],
		"control": [Vector2(0, 30), Vector2(0, 0), Vector2(0, -40), Vector2(-10, -80), Vector2(-45, -110),
			Vector2(-90, -120), Vector2(-130, -150), Vector2(-140, -195), Vector2(-115, -235),
			Vector2(-70, -250), Vector2(-25, -270), Vector2(-5, -310), Vector2(-20, -355),
			Vector2(-60, -380), Vector2(-100, -410), Vector2(-110, -455), Vector2(-85, -495),
			Vector2(-40, -515), Vector2(5, -540), Vector2(25, -585), Vector2(10, -630),
			Vector2(-30, -660), Vector2(-45, -705), Vector2(-35, -745), Vector2(-35, -790)] },
	{ "name": "Waldweg", "theme": "wald", "grade": 0.12, "obstacle_seed": 7373, "decor_seed": 7374,
		"jumps": [0.16, 0.32, 0.48, 0.64, 0.8],
		"control": [Vector2(0, 30), Vector2(0, 0), Vector2(0, -40), Vector2(15, -75), Vector2(50, -90),
			Vector2(95, -95), Vector2(130, -120), Vector2(140, -165), Vector2(115, -200),
			Vector2(75, -215), Vector2(45, -245), Vector2(45, -290), Vector2(75, -320),
			Vector2(115, -335), Vector2(140, -370), Vector2(130, -415), Vector2(95, -440),
			Vector2(55, -460), Vector2(40, -500), Vector2(55, -545), Vector2(85, -575),
			Vector2(90, -620), Vector2(70, -655), Vector2(65, -695), Vector2(65, -740), Vector2(65, -790)] },
	{ "name": "Wüstencanyon", "theme": "wueste", "grade": 0.125, "obstacle_seed": 8484, "decor_seed": 8485,
		"jumps": [0.15, 0.3, 0.45, 0.6, 0.75, 0.88],
		"control": [Vector2(0, 30), Vector2(0, 0), Vector2(0, -50), Vector2(10, -100), Vector2(45, -130),
			Vector2(90, -135), Vector2(120, -165), Vector2(115, -215), Vector2(80, -245),
			Vector2(40, -275), Vector2(30, -325), Vector2(55, -365), Vector2(95, -385),
			Vector2(115, -430), Vector2(100, -480), Vector2(60, -505), Vector2(20, -530),
			Vector2(10, -580), Vector2(35, -620), Vector2(75, -640), Vector2(95, -680),
			Vector2(85, -725), Vector2(80, -770), Vector2(80, -815)] },
]
## Optik je Thema: Farben, Namen der Hindernisse (Meldung beim Aufprall: [rund, klein]),
## Himmel und Nebel (fog: Faktor auf die Dichte), rise: Höhe der Talhänge.
const THEMES := {
	"wiese": { "terrain": Color(0.4, 0.6, 0.3), "terrain_kind": SurfaceMaterial.Kind.GRASS, # loc
		"road": Color(0.55, 0.47, 0.36), "road_kind": SurfaceMaterial.Kind.DIRT,
		"stripe": Color(0.92, 0.9, 0.82), "border": Color(0.86, 0.72, 0.38), "mud": Color(0.26, 0.17, 0.09),
		"banner": Color(0.85, 0.2, 0.15), "obstacles": ["Strohballen", "Reifen"], "avoid": "Strohballen und Reifen meiden!", "rise": 14.0 },
	"winter": { "terrain": Color(0.9, 0.93, 0.98), "terrain_kind": SurfaceMaterial.Kind.PLASTER,
		"road": Color(0.74, 0.8, 0.88), "road_kind": SurfaceMaterial.Kind.STONE,
		"stripe": Color(0.2, 0.4, 0.95), "border": Color(0.95, 0.97, 1.0), "mud": Color(0.55, 0.62, 0.72),
		"banner": Color(0.15, 0.35, 0.85), "obstacles": ["Schneemann", "Eisblock"], "avoid": "Schneemänner und Eisblöcke meiden!", "rise": 18.0,
		"sky_top": Color(0.45, 0.6, 0.85), "sky_horizon": Color(0.88, 0.91, 0.96), "fog": 1.6 },
	"wald": { "terrain": Color(0.24, 0.42, 0.2), "terrain_kind": SurfaceMaterial.Kind.GRASS,
		"road": Color(0.42, 0.33, 0.24), "road_kind": SurfaceMaterial.Kind.DIRT,
		"stripe": Color(0.85, 0.82, 0.7), "border": Color(0.45, 0.32, 0.2), "mud": Color(0.2, 0.13, 0.07),
		"banner": Color(0.2, 0.5, 0.2), "obstacles": ["Baumstumpf", "Felsbrocken"], "avoid": "Baumstümpfe und Felsbrocken meiden!", "rise": 12.0,
		"sky_top": Color(0.32, 0.52, 0.8), "sky_horizon": Color(0.74, 0.84, 0.78), "fog": 1.3 },
	"wueste": { "terrain": Color(0.88, 0.7, 0.45), "terrain_kind": SurfaceMaterial.Kind.DIRT,
		"road": Color(0.7, 0.52, 0.36), "road_kind": SurfaceMaterial.Kind.STONE,
		"stripe": Color(0.95, 0.92, 0.85), "border": Color(0.78, 0.5, 0.32), "mud": Color(0.8, 0.64, 0.4),
		"banner": Color(0.9, 0.5, 0.1), "obstacles": ["Kaktus", "Felsbrocken"], "avoid": "Kakteen und Felsbrocken meiden!", "rise": 24.0,
		"sky_top": Color(0.3, 0.55, 0.92), "sky_horizon": Color(0.96, 0.88, 0.72), "fog": 0.7 },
}
const KICK_LEN := 7.0
const KICK_HEIGHT := 1.5
## Hindernisse: Strohballen-Inseln und Reifenstapel (rund, Radius; je Thema andere Optik,
## z. B. Schneemann und Eisblock), Schlammpfützen (bremsen) und Boost-Pfeile. Verteilt mit
## fester Saat der Strecke, nicht nahe Start, Ziel und Schanzen.
const HAY_RADIUS := 1.0
const TIRE_RADIUS := 0.75
const MUD_RADIUS := 2.6
const BOOST_RADIUS := 1.5
## Start (Strecke s in Metern) und Ziel (Anteil vor dem Ende)
const START_S := 16.0
const FINISH_BEFORE := 45.0
## So weit vor Anfang bzw. Ende der Mittellinie hält die Bande die Kiste fest (clamp_to_track).
const END_MARGIN := 2.0

var layout_index := 0
var layout_name := ""
var theme := "wiese"
var _layout: Dictionary
var _theme: Dictionary
var _bounds := Rect2()

var points := PackedVector2Array()
var tangents := PackedVector2Array()
var cum := PackedFloat32Array()
var heights := PackedFloat32Array()
var length := 0.0
var finish_s := 0.0
var jump_s: Array[float] = []
## Feste Hindernisse (Kollision): Position, Radius, Art (0 Strohballen, 1 Reifen)
var hay_spots: Array[Vector2] = []
var hay_radius: Array[float] = []
var hay_kind: Array[int] = []
var mud_spots: Array[Vector2] = []
var boost_spots: Array[Vector2] = []


func _init(p_layout := 0) -> void:
	layout_index = clampi(p_layout, 0, LAYOUTS.size() - 1)
	_layout = LAYOUTS[layout_index]
	layout_name = _layout["name"]
	theme = _layout["theme"]
	_theme = THEMES[theme]
	_sample()


## Strecke einer Runde: aus der gemeinsamen Saat, also auf allen Rechnern dieselbe.
static func pick(round_seed: int) -> int:
	return posmod(round_seed, LAYOUTS.size())


## Name des Hindernisses (Aufprall-Meldung), kind wie hay_kind.
func obstacle_name(kind: int) -> String:
	return _theme["obstacles"][clampi(kind, 0, 1)]


## Warnung vor den Hindernissen dieser Strecke, für den Tastenhinweis.
func avoid_text() -> String:
	return _theme["avoid"]


## Hält eine Position auf der Strecke: seitlich innerhalb limit, längs zwischen Anfang und
## Ende (Querbanden). Liegt sie weit weg (Sprung, kaputte Rechnung), kommt sie an die nächste
## Stelle der Strecke zurück. Rückgabe [Position, Normale der getroffenen Bande oder ZERO,
## Stützpunkt]. Damit fällt und fliegt niemand heraus, egal wie schnell oder wohin die Kiste
## fährt (auch rückwärts oder in der Luft).
func clamp_to_track(pos: Vector2, hint: int, limit: float) -> Array:
	if not pos.is_finite(): # kaputte Rechnung: zurück auf die Mittellinie
		pos = points[clampi(hint, 0, points.size() - 1)]
	var i := nearest(pos, hint)
	var t := tangents[i]
	var n := normal(i)
	var along := (pos - points[i]).dot(t)
	var lat := (pos - points[i]).dot(n)
	var wall := Vector2.ZERO
	var s := clampf(cum[i] + along, cum[i] - STEP, cum[i] + STEP) # weit weg: an diese Stelle
	if s < END_MARGIN:
		s = END_MARGIN
		wall = -t
	elif s > length - END_MARGIN:
		s = length - END_MARGIN
		wall = t
	if absf(lat) > limit:
		wall = n * signf(lat)
		lat = limit * signf(lat)
	pos = points[i] + t * (s - cum[i]) + n * lat
	return [pos, wall, nearest(pos, i)]


func count() -> int:
	return points.size()


func normal(i: int) -> Vector2:
	var t := tangents[clampi(i, 0, points.size() - 1)]
	return Vector2(t.y, -t.x)


## Nächster Stützpunkt; hint >= 0: nur in der Nähe suchen.
func nearest(pos: Vector2, hint := -1, window := 30) -> int:
	var n := points.size()
	var best := 0
	var best_d := INF
	var from := 0 if hint < 0 else maxi(0, hint - window)
	var to := n if hint < 0 else mini(n, hint + window + 1)
	for i in range(from, to):
		var d := points[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


func lateral(pos: Vector2, i: int) -> float:
	return (pos - points[i]).dot(normal(i))


## Streckenposition s (Meter ab Anfang) eines Punktes nahe Stützpunkt i.
func s_at(pos: Vector2, i: int) -> float:
	return cum[i] + (pos - points[i]).dot(tangents[i])


## Höhe der Mittellinie ohne Schanzen.
func base_height(s: float) -> float:
	var f := clampf(s / STEP, 0.0, heights.size() - 1.001)
	var i := int(f)
	return lerpf(heights[i], heights[i + 1], f - i)


## Höhe der Fahrbahn inklusive Schanzen.
func height(s: float) -> float:
	return base_height(s) + kicker(s)


func kicker(s: float) -> float:
	for js in jump_s:
		if s >= js and s < js + KICK_LEN:
			return (s - js) / KICK_LEN * KICK_HEIGHT
	return 0.0


func world(i: int, side := 0.0) -> Vector3:
	i = clampi(i, 0, points.size() - 1)
	var p := points[i] + normal(i) * side
	return Vector3(p.x, heights[i], p.y)


func heading(i: int) -> float:
	var t := tangents[clampi(i, 0, points.size() - 1)]
	return atan2(-t.x, -t.y)


func index_at(s: float) -> int:
	return clampi(int(s / STEP), 0, points.size() - 1)


func _sample() -> void:
	var dense: Array[Vector2] = []
	var control: Array = _layout["control"]
	var n := control.size()
	for i in n - 1:
		var p0: Vector2 = control[maxi(i - 1, 0)]
		var p1: Vector2 = control[i]
		var p2: Vector2 = control[i + 1]
		var p3: Vector2 = control[mini(i + 2, n - 1)]
		for k in 40:
			var t := k / 40.0
			var t2 := t * t
			var t3 := t2 * t
			dense.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	dense.append(control[n - 1])
	var total := 0.0
	var seg: Array[float] = []
	for i in dense.size() - 1:
		var d := dense[i].distance_to(dense[i + 1])
		seg.append(d)
		total += d
	var count_out := int(total / STEP)
	var j := 0
	var acc := 0.0
	for k in count_out:
		var target := k * STEP
		while j < seg.size() - 1 and acc + seg[j] < target:
			acc += seg[j]
			j += 1
		var f := clampf((target - acc) / seg[j], 0.0, 1.0)
		points.append(dense[j].lerp(dense[j + 1], f))
		cum.append(target)
	length = cum[cum.size() - 1]
	for i in points.size():
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, points.size() - 1)]
		tangents.append((b - a).normalized())
	# Gefälle: steiler Start, dann wellig um 12 %, am Ende Auslauf leicht bergauf
	finish_s = length - FINISH_BEFORE
	var h := 0.0
	for i in points.size():
		heights.append(h)
		var s := cum[i]
		var grade: float = _layout["grade"] + 0.045 * sin(s / 55.0) + 0.02 * sin(s / 17.0)
		if s < 40.0:
			grade = 0.3
		elif s > finish_s + 8.0:
			grade = -0.06
		h -= grade * STEP
	for f: float in _layout["jumps"]:
		jump_s.append(f * length)
	_place_obstacles()


## Hindernis-Gruppen alle 26–40 m, abwechselnd aus einigen Mustern.
func _place_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _layout["obstacle_seed"]
	var s := 70.0
	var last := -1
	while s < finish_s - 30.0:
		var blocked := false
		for js in jump_s:
			if s > js - 20.0 and s < js + KICK_LEN + 24.0:
				blocked = true
		if blocked:
			s += 6.0
			continue
		var kind := rng.randi_range(0, 5)
		if kind == last:
			kind = (kind + 1) % 6
		last = kind
		match kind:
			0: # einzelner Strohballen
				_add_block(s, rng.randf_range(-3.0, 3.0), 0)
			1: # zwei Strohballen, Lücke in der Mitte
				_add_block(s, -3.3, 0)
				_add_block(s, 3.3, 0)
			2: # Reifen-Schikane
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				_add_block(s, side * 2.6, 1)
				_add_block(s + 11.0, -side * 2.6, 1)
				_add_block(s + 22.0, side * 2.6, 1)
				s += 14.0
			3: # Schlamm
				_add_spot(mud_spots, s, rng.randf_range(-2.5, 2.5))
			4: # Boost-Pfeil, daneben ein Reifenstapel
				var lat := rng.randf_range(-3.0, 3.0)
				_add_spot(boost_spots, s, lat)
				_add_block(s - 9.0, -signf(lat) * 3.0 if lat != 0.0 else 3.0, 1)
			5: # Strohballen-Wand mit einer Lücke
				var gap := rng.randi_range(0, 3)
				var lanes: Array[float] = [-4.2, -1.4, 1.4, 4.2]
				for k in 4:
					if k != gap:
						_add_block(s, lanes[k], 0)
		s += rng.randf_range(26.0, 40.0)


func _add_block(s: float, lat: float, kind: int) -> void:
	var i := index_at(s)
	hay_spots.append(points[i] + normal(i) * lat)
	hay_radius.append(HAY_RADIUS if kind == 0 else TIRE_RADIUS)
	hay_kind.append(kind)


func _add_spot(list: Array[Vector2], s: float, lat: float) -> void:
	var i := index_at(s)
	list.append(points[i] + normal(i) * lat)


# --- Gelände -------------------------------------------------------------------------

## Geländehöhe an einem Punkt: unter der Strecke etwas tiefer, daneben steigen Hänge an
## (die Strecke liegt in einem Tal).
func terrain_height(p: Vector2) -> float:
	var i := _nearest_coarse(p)
	var d := points[i].distance_to(p)
	var base := heights[i] - 0.5
	var edge := LIMIT + SHOULDER
	if d < edge:
		return base
	var noise := sin(p.x * 0.05) * cos(p.y * 0.043) * 2.0 + sin(p.x * 0.013 + p.y * 0.017) * 4.0
	# Sanft ansteigende Hänge, nach oben begrenzt (sonst wirken sie in der Ferne wie Wände)
	var rise: float = _theme["rise"] * (1.0 - exp(-(d - edge) / 30.0))
	return base + rise + noise * clampf((d - edge) / 25.0, 0.0, 1.0)


func _nearest_coarse(p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i in range(0, points.size(), 5):
		var d := points[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	var refined := best
	for i in range(maxi(0, best - 5), mini(points.size(), best + 6)):
		var d := points[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			refined = i
	return refined


# --- Optik -------------------------------------------------------------------------

func build(root: Node3D) -> void:
	_terrain(root)
	_road(root)
	_kickers(root)
	_bales(root)
	_hay_islands(root)
	_gate(root, index_at(START_S + 4.0), "START")
	_gate(root, index_at(finish_s), "ZIEL")
	_finish_line(root)
	match theme:
		"winter":
			_trees(root, Color(0.14, 0.3, 0.22), true)
		"wald":
			_forest(root)
		"wueste":
			_desert(root)
		_:
			_trees(root, Color(0.2, 0.42, 0.24), false)


func _terrain(root: Node3D) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2(90, 90)
	hi += Vector2(90, 90)
	var cell := 4.0
	var nx := int((hi.x - lo.x) / cell) + 1
	var nz := int((hi.y - lo.y) / cell) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for z in nz:
		for x in nx:
			hs[z * nx + x] = terrain_height(lo + Vector2(x, z) * cell)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in nz - 1:
		for x in nx - 1:
			var a := Vector3(lo.x + x * cell, hs[z * nx + x], lo.y + z * cell)
			var b := Vector3(lo.x + (x + 1) * cell, hs[z * nx + x + 1], lo.y + z * cell)
			var c := Vector3(lo.x + (x + 1) * cell, hs[(z + 1) * nx + x + 1], lo.y + (z + 1) * cell)
			var d := Vector3(lo.x + x * cell, hs[(z + 1) * nx + x], lo.y + (z + 1) * cell)
			for v in [a, b, c, a, c, d]: # Vorderseite nach oben, der Shader zeigt keine Rückseiten
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	mi.material_override = SurfaceMaterial.make(_theme["terrain"], _theme["terrain_kind"])
	root.add_child(mi)


func _road(root: Node3D) -> void:
	var n := points.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		var k := i + 1
		var up := Vector3(0, 0.03, 0)
		# Fahrbahn bis unter die Strohballen (Randstreifen = langsamer, siehe HALF_WIDTH)
		var w := LIMIT + 0.9
		var a := world(i, w) + up
		var b := world(i, -w) + up
		var c := world(k, -w) + up
		var d := world(k, w) + up
		_quad_up(st, a, b, c, d)
		# Seitenschürzen nach unten (keine Lücken zum Gelände)
		var down := Vector3(0, -1.2, 0)
		for side in [[d, a], [b, c]]: # beide Schürzen zeigen nach außen
			var p: Vector3 = side[0]
			var q: Vector3 = side[1]
			for v in [p, q, q + down, p, q + down, p + down]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Road"
	mi.mesh = st.commit()
	var mat := SurfaceMaterial.make(_theme["road"], _theme["road_kind"])
	mi.material_override = mat
	root.add_child(mi)
	# Weiße Randstreifen
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		for s in [HALF_WIDTH - 0.1, -HALF_WIDTH + 0.4]:
			var up := Vector3(0, 0.05, 0)
			_quad_up(st, world(i, s) + up, world(i, s - 0.3) + up, world(i + 1, s - 0.3) + up, world(i + 1, s) + up)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = _theme["stripe"]
	paint.roughness = 0.8
	var stripes := MeshInstance3D.new()
	stripes.mesh = st.commit()
	stripes.material_override = paint
	root.add_child(stripes)


## Schanzen: Keil über die ganze Breite, Oberseite gelb-schwarz gestreift.
func _kickers(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for js in jump_s:
		var steps := 7
		for k in steps:
			var s0 := js + KICK_LEN * k / steps
			var s1 := js + KICK_LEN * (k + 1) / steps
			var i0 := index_at(s0)
			var i1 := index_at(s1)
			var y0 := base_height(s0) + kicker(s0) + 0.04
			var y1 := base_height(s1) + (kicker(s1) if k < steps - 1 else KICK_HEIGHT) + 0.04
			var c0 := points[i0] + tangents[i0] * (s0 - cum[i0])
			var c1 := points[i1] + tangents[i1] * (s1 - cum[i1])
			var n0 := normal(i0) * LIMIT
			var n1 := normal(i1) * LIMIT
			st.set_color(Color(1.0, 0.8, 0.1) if k % 2 == 0 else Color(0.12, 0.12, 0.12))
			_quad_up(st, Vector3(c0.x + n0.x, y0, c0.y + n0.y), Vector3(c0.x - n0.x, y0, c0.y - n0.y),
					Vector3(c1.x - n1.x, y1, c1.y - n1.y), Vector3(c1.x + n1.x, y1, c1.y + n1.y))
		# Rückwand
		var se := js + KICK_LEN
		var ie := index_at(se)
		var ce := points[ie] + tangents[ie] * (se - cum[ie])
		var ne := normal(ie) * LIMIT
		var top := base_height(se) + KICK_HEIGHT + 0.04
		var bottom := base_height(se)
		st.set_color(Color(0.45, 0.32, 0.2))
		var p := Vector3(ce.x + ne.x, bottom, ce.y + ne.y)
		var q := Vector3(ce.x - ne.x, bottom, ce.y - ne.y)
		for v in [p, q, q + Vector3(0, top - bottom, 0), p, q + Vector3(0, top - bottom, 0), p + Vector3(0, top - bottom, 0)]:
			st.add_vertex(v)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.7
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


## Bande an beiden Rändern (MultiMesh: ein Draw-Call): Strohballen, Schneeblöcke,
## Baumstämme oder Sandsteinquader. Dazu Querbanden an Anfang und Ende der Strecke.
func _bales(root: Node3D) -> void:
	var transforms: Array[Transform3D] = []
	var logs := theme == "wald"
	var i := 0
	while i < points.size() - 1:
		for side in [LIMIT + 0.45, -LIMIT - 0.45]:
			var p := world(i, side)
			var basis := Basis(Vector3.UP, heading(i))
			if logs:
				basis = basis * Basis(Vector3.RIGHT, PI / 2.0)
			transforms.append(Transform3D(basis, p + Vector3(0, 0.45, 0)))
		i += 1
	# Querbanden: hinter der Startaufstellung und hinter dem Auslauf
	for end in [[0, 1.0], [points.size() - 1, -1.0]]:
		var k: int = end[0]
		var t := tangents[k]
		for lane in range(-3, 4):
			var p := world(k, lane * 2.0) - Vector3(t.x, 0, t.y) * float(end[1]) * 0.6
			var basis := Basis(Vector3.UP, heading(k) + PI / 2.0)
			if logs:
				basis = basis * Basis(Vector3.RIGHT, PI / 2.0)
			transforms.append(Transform3D(basis, p + Vector3(0, 0.45, 0)))
	var mesh: Mesh
	var kind := SurfaceMaterial.Kind.DIRT
	if logs:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.45
		cyl.bottom_radius = 0.45
		cyl.height = 2.05
		cyl.radial_segments = 8
		mesh = cyl
		kind = SurfaceMaterial.Kind.WOOD
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.9, 0.9, 2.0)
		mesh = box
		if theme == "winter":
			kind = SurfaceMaterial.Kind.PLASTER
		elif theme == "wueste":
			kind = SurfaceMaterial.Kind.STONE
	_multimesh(root, mesh, transforms, SurfaceMaterial.make(_theme["border"], kind))


func _hay_islands(root: Node3D) -> void:
	var transforms: Array[Transform3D] = []
	var tires: Array[Transform3D] = []
	for k in hay_spots.size():
		var spot := hay_spots[k]
		var i := nearest(spot)
		var y := heights[i]
		var basis := Basis(Vector3.UP, heading(i))
		if hay_kind[k] == 1:
			if theme == "wiese":
				for level in 3:
					tires.append(Transform3D(Basis(), Vector3(spot.x, y + 0.2 + level * 0.36, spot.y)))
			else:
				tires.append(Transform3D(Basis(Vector3.UP, k * 1.1), Vector3(spot.x, y + 0.5, spot.y)))
			continue
		if theme == "wiese":
			transforms.append(Transform3D(basis, Vector3(spot.x, y + 0.45, spot.y)))
			transforms.append(Transform3D(basis.rotated(Vector3.UP, PI / 2.0), Vector3(spot.x, y + 1.3, spot.y)))
		else:
			transforms.append(Transform3D(basis, Vector3(spot.x, y, spot.y)))
	_mud(root)
	_boosts(root)
	_small_obstacles(root, tires)
	_round_obstacles(root, transforms)
	# Warnfähnchen an den Strohballen
	for k in hay_spots.size():
		if hay_kind[k] != 0 or theme != "wiese":
			continue
		var spot := hay_spots[k]
		var i := nearest(spot)
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.06, 2.4, 0.06)
		pole.mesh = pm
		pole.position = Vector3(spot.x, heights[i] + 1.2, spot.y)
		pole.material_override = _flat(Color(0.9, 0.9, 0.9))
		root.add_child(pole)
		var flag := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.5, 0.35, 0.03)
		flag.mesh = fm
		flag.position = Vector3(spot.x + 0.27, heights[i] + 2.2, spot.y)
		flag.material_override = _flat(Color(1.4, 0.3, 0.15))
		root.add_child(flag)


## Schlammpfützen: flache, dunkle Scheiben mit ein paar Klecksen
func _mud(root: Node3D) -> void:
	var transforms: Array[Transform3D] = []
	for spot in mud_spots:
		var i := nearest(spot)
		transforms.append(Transform3D(Basis(Vector3.UP, i * 0.7), Vector3(spot.x, heights[i] + 0.07, spot.y)))
		for k in 3:
			var off := Vector2(MUD_RADIUS * 0.8, 0).rotated(i * 1.3 + k * 2.1)
			transforms.append(Transform3D(Basis().scaled(Vector3(0.35, 1, 0.35)),
					Vector3(spot.x + off.x, heights[i] + 0.065, spot.y + off.y)))
	var disc := CylinderMesh.new()
	disc.top_radius = MUD_RADIUS
	disc.bottom_radius = MUD_RADIUS
	disc.height = 0.05
	disc.radial_segments = 14
	_multimesh(root, disc, transforms, _flat(_theme["mud"]))


## Boost-Pfeile: drei leuchtende Winkel in Fahrtrichtung
func _boosts(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spot in boost_spots:
		var i := nearest(spot)
		var t := tangents[i]
		var n := normal(i)
		var y := heights[i] + 0.08
		for k in 3:
			var c := spot + t * (k - 1) * 0.9
			var tip := c + t * 0.5
			for side: float in [1.0, -1.0]:
				var outer := c - t * 0.3 + n * side * BOOST_RADIUS * 0.8
				var a := Vector3(tip.x, y, tip.y)
				var b := Vector3(outer.x, y, outer.y)
				var b2 := b - Vector3(t.x, 0, t.y) * 0.45
				var a2 := a - Vector3(t.x, 0, t.y) * 0.45
				_quad_up(st, a, b, b2, a2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _flat(Color(1.6, 1.1, 0.2))
	root.add_child(mi)


func _gate(root: Node3D, i: int, text: String) -> void:
	var gate := Node3D.new()
	gate.position = world(i)
	gate.rotation.y = heading(i)
	root.add_child(gate)
	var wood := SurfaceMaterial.make(Color(0.45, 0.32, 0.2), SurfaceMaterial.Kind.WOOD)
	for x in [-LIMIT - 0.6, LIMIT + 0.6]:
		_box(gate, Vector3(0.4, 5.2, 0.4), Vector3(x, 2.6, 0), wood)
	_box(gate, Vector3(LIMIT * 2 + 1.6, 1.1, 0.3), Vector3(0, 5.0, 0), _flat(_theme["banner"]))
	for side in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 160
		label.pixel_size = 0.006
		label.outline_size = 24
		label.position = Vector3(0, 5.0, side * 0.17)
		label.rotation.y = 0.0 if side > 0 else PI
		gate.add_child(label)


func _finish_line(root: Node3D) -> void:
	var i := index_at(finish_s)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 10
	var t := tangents[i]
	for r in 2:
		for c in cols:
			st.set_color(Color.WHITE if (r + c) % 2 == 0 else Color(0.08, 0.08, 0.08))
			var s0 := lerpf(HALF_WIDTH, -HALF_WIDTH, float(c) / cols)
			var s1 := lerpf(HALF_WIDTH, -HALF_WIDTH, float(c + 1) / cols)
			var off0 := Vector3(t.x, 0, t.y) * (r - 1) * 1.0
			var off1 := Vector3(t.x, 0, t.y) * r * 1.0
			var up := Vector3(0, 0.07, 0)
			_quad_up(st, world(i, s0) + off0 + up, world(i, s1) + off0 + up, world(i, s1) + off1 + up, world(i, s0) + off1 + up)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


## Runde Hindernisse (Kollisionsradius HAY_RADIUS), transforms stehen auf dem Boden
## (Heuwiese: schon fertig gestapelte Strohballen).
func _round_obstacles(root: Node3D, transforms: Array[Transform3D]) -> void:
	match theme:
		"winter": # Schneemann: drei Kugeln, Karottennase
			var parts := [[0.85, 0.7], [0.6, 1.75], [0.42, 2.5]]
			for part in parts:
				var ball := SphereMesh.new()
				ball.radius = part[0]
				ball.height = part[0] * 2.0
				ball.radial_segments = 10
				ball.rings = 6
				_multimesh(root, ball, _lifted(transforms, Vector3(0, part[1], 0)),
						SurfaceMaterial.make(Color(0.97, 0.98, 1.0), SurfaceMaterial.Kind.PLASTER))
			var nose := CylinderMesh.new()
			nose.top_radius = 0.0
			nose.bottom_radius = 0.09
			nose.height = 0.4
			nose.radial_segments = 5
			var noses: Array[Transform3D] = []
			for tr in transforms:
				# Nase zeigt bergauf, den Kisten entgegen (Kiste fährt nach -Z der Basis)
				noses.append(Transform3D(tr.basis * Basis(Vector3.RIGHT, PI / 2.0), tr.origin + tr.basis.z * 0.45 + Vector3(0, 2.55, 0)))
			_multimesh(root, nose, noses, _flat(Color(1.0, 0.45, 0.1)))
		"wald": # Baumstumpf mit hellen Jahresringen oben
			var stump := CylinderMesh.new()
			stump.top_radius = 0.9
			stump.bottom_radius = 1.0
			stump.height = 1.0
			stump.radial_segments = 10
			_multimesh(root, stump, _lifted(transforms, Vector3(0, 0.5, 0)),
					SurfaceMaterial.make(Color(0.4, 0.27, 0.16), SurfaceMaterial.Kind.WOOD))
			var top := CylinderMesh.new()
			top.top_radius = 0.82
			top.bottom_radius = 0.82
			top.height = 0.04
			top.radial_segments = 10
			_multimesh(root, top, _lifted(transforms, Vector3(0, 1.01, 0)), _flat(Color(0.85, 0.7, 0.48)))
		"wueste": # Kaktus mit zwei Armen
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.38
			trunk.bottom_radius = 0.45
			trunk.height = 3.0
			trunk.radial_segments = 8
			var cactus := SurfaceMaterial.make(Color(0.25, 0.55, 0.25), SurfaceMaterial.Kind.FOLIAGE)
			_multimesh(root, trunk, _lifted(transforms, Vector3(0, 1.5, 0)), cactus)
			var arm := CylinderMesh.new()
			arm.top_radius = 0.22
			arm.bottom_radius = 0.26
			arm.height = 1.1
			arm.radial_segments = 6
			var arms: Array[Transform3D] = []
			for tr in transforms:
				arms.append(Transform3D(tr.basis, tr.origin + tr.basis * Vector3(0.75, 1.9, 0)))
				arms.append(Transform3D(tr.basis, tr.origin + tr.basis * Vector3(-0.75, 1.5, 0)))
			_multimesh(root, arm, arms, cactus)
		_:
			var mesh := BoxMesh.new()
			mesh.size = Vector3(1.6, 0.85, 1.0)
			_multimesh(root, mesh, transforms, SurfaceMaterial.make(Color(0.9, 0.76, 0.4), SurfaceMaterial.Kind.DIRT))


## Kleine Hindernisse (Kollisionsradius TIRE_RADIUS): Reifenstapel, Eisblock oder Felsbrocken.
func _small_obstacles(root: Node3D, transforms: Array[Transform3D]) -> void:
	match theme:
		"winter":
			var ice := BoxMesh.new()
			ice.size = Vector3(1.1, 1.0, 1.1)
			_multimesh(root, ice, transforms, SurfaceMaterial.make(Color(0.62, 0.82, 0.98), SurfaceMaterial.Kind.STONE))
		"wald", "wueste":
			var rock := SphereMesh.new()
			rock.radius = 0.85
			rock.height = 1.3
			rock.radial_segments = 7
			rock.rings = 4
			var color := Color(0.5, 0.5, 0.48) if theme == "wald" else Color(0.66, 0.4, 0.26)
			_multimesh(root, rock, _lifted(transforms, Vector3(0, -0.1, 0)), SurfaceMaterial.make(color, SurfaceMaterial.Kind.STONE))
		_:
			var tire := TorusMesh.new()
			tire.inner_radius = 0.32
			tire.outer_radius = TIRE_RADIUS
			tire.rings = 12
			tire.ring_segments = 6
			_multimesh(root, tire, transforms, _flat(Color(0.13, 0.13, 0.14)))


func _lifted(transforms: Array[Transform3D], offset: Vector3) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for tr in transforms:
		out.append(Transform3D(tr.basis, tr.origin + tr.basis * offset))
	return out


## Zufälliger Punkt neben der Strecke (mindestens gap Meter vom Bandenrand), sonst Vector2.INF.
func _decor_spot(rng: RandomNumberGenerator, gap: float, spread := 80.0) -> Vector2:
	if _bounds.size == Vector2.ZERO:
		_bounds = Rect2(points[0], Vector2.ZERO)
		for p in points:
			_bounds = _bounds.expand(p)
	var lo := _bounds.position
	var hi := _bounds.end
	var p := Vector2(rng.randf_range(lo.x - spread, hi.x + spread), rng.randf_range(lo.y - spread, hi.y + spread))
	var i := _nearest_coarse(p)
	if points[i].distance_to(p) < LIMIT + gap:
		return Vector2.INF
	return p


## Nadelbäume (Heuwiese, Schneehang mit Schneekappe).
func _trees(root: Node3D, crown_color: Color, snow: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _layout["decor_seed"]
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in points:
		lo = lo.min(p)
		hi = hi.max(p)
	var tries := 0
	while crowns.size() < 260 and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(lo.x - 80, hi.x + 80), rng.randf_range(lo.y - 80, hi.y + 80))
		var i := _nearest_coarse(p)
		if points[i].distance_to(p) < LIMIT + 4.0:
			continue
		var y := terrain_height(p)
		var s := rng.randf_range(0.8, 1.6)
		trunks.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(p.x, y + 0.9 * s, p.y)))
		crowns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, y + 3.2 * s, p.y)))
	var trunk := BoxMesh.new()
	trunk.size = Vector3(0.4, 1.8, 0.4)
	_multimesh(root, trunk, trunks, SurfaceMaterial.make(Color(0.4, 0.28, 0.18), SurfaceMaterial.Kind.WOOD))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.5
	crown.height = 3.6
	crown.radial_segments = 6
	_multimesh(root, crown, crowns, SurfaceMaterial.make(crown_color, SurfaceMaterial.Kind.FOLIAGE))
	if snow:
		var cap := CylinderMesh.new()
		cap.top_radius = 0.0
		cap.bottom_radius = 0.95
		cap.height = 1.6
		cap.radial_segments = 6
		_multimesh(root, cap, _lifted_scaled(crowns, 1.25), SurfaceMaterial.make(Color(0.96, 0.97, 1.0), SurfaceMaterial.Kind.PLASTER))


## Kopie der Transformationen, um height × Skalierung nach oben versetzt (Schneekappen).
func _lifted_scaled(transforms: Array[Transform3D], height: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for tr in transforms:
		out.append(Transform3D(tr.basis, tr.origin + Vector3(0, height * tr.basis.get_scale().y, 0)))
	return out


## Wald: dichter Mischwald bis nah an die Strecke, Laub- und Nadelbäume, Büsche.
func _forest(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _layout["decor_seed"]
	var trunks: Array[Transform3D] = []
	var firs: Array[Transform3D] = []
	var leafy: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var tries := 0
	while trunks.size() < 620 and tries < 9000:
		tries += 1
		var p := _decor_spot(rng, 2.5, 60.0)
		if p == Vector2.INF:
			continue
		var y := terrain_height(p)
		var s := rng.randf_range(0.9, 1.7)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		if rng.randf() < 0.18:
			bushes.append(Transform3D(basis, Vector3(p.x, y + 0.4 * s, p.y)))
			continue
		trunks.append(Transform3D(Basis().scaled(Vector3(s, s * 1.4, s)), Vector3(p.x, y + 1.26 * s, p.y)))
		if rng.randf() < 0.5:
			firs.append(Transform3D(basis, Vector3(p.x, y + 4.0 * s, p.y)))
		else:
			leafy.append(Transform3D(basis, Vector3(p.x, y + 4.2 * s, p.y)))
	var trunk := BoxMesh.new()
	trunk.size = Vector3(0.45, 1.8, 0.45)
	_multimesh(root, trunk, trunks, SurfaceMaterial.make(Color(0.36, 0.25, 0.16), SurfaceMaterial.Kind.WOOD))
	var fir := CylinderMesh.new()
	fir.top_radius = 0.0
	fir.bottom_radius = 1.6
	fir.height = 4.2
	fir.radial_segments = 6
	_multimesh(root, fir, firs, SurfaceMaterial.make(Color(0.13, 0.33, 0.18), SurfaceMaterial.Kind.FOLIAGE))
	var crown := SphereMesh.new()
	crown.radius = 1.9
	crown.height = 3.4
	crown.radial_segments = 8
	crown.rings = 5
	_multimesh(root, crown, leafy, SurfaceMaterial.make(Color(0.3, 0.5, 0.2), SurfaceMaterial.Kind.FOLIAGE))
	var bush := SphereMesh.new()
	bush.radius = 0.8
	bush.height = 1.1
	bush.radial_segments = 7
	bush.rings = 4
	_multimesh(root, bush, bushes, SurfaceMaterial.make(Color(0.22, 0.42, 0.16), SurfaceMaterial.Kind.FOLIAGE))


## Wüste: Kakteen, Felsbrocken und hohe Tafelberge in der Ferne.
func _desert(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _layout["decor_seed"]
	var cacti: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var mesas: Array[Transform3D] = []
	var tries := 0
	while cacti.size() + rocks.size() < 260 and tries < 6000:
		tries += 1
		var p := _decor_spot(rng, 4.0)
		if p == Vector2.INF:
			continue
		var y := terrain_height(p)
		var s := rng.randf_range(0.8, 1.6)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		if rng.randf() < 0.6:
			cacti.append(Transform3D(basis, Vector3(p.x, y, p.y)))
		else:
			rocks.append(Transform3D(basis.scaled(Vector3(1.4, 0.8, 1.2)), Vector3(p.x, y, p.y)))
	tries = 0
	while mesas.size() < 22 and tries < 2000:
		tries += 1
		var p := _decor_spot(rng, 45.0, 140.0)
		if p == Vector2.INF:
			continue
		var w := rng.randf_range(14.0, 30.0)
		var h := rng.randf_range(18.0, 40.0)
		mesas.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w * rng.randf_range(0.6, 1.2))),
				Vector3(p.x, terrain_height(p) + h * 0.5 - 2.0, p.y)))
	_round_obstacles(root, cacti)
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 1.6
	rock.radial_segments = 7
	rock.rings = 4
	_multimesh(root, rock, rocks, SurfaceMaterial.make(Color(0.68, 0.42, 0.27), SurfaceMaterial.Kind.STONE))
	var mesa := CylinderMesh.new()
	mesa.top_radius = 0.42
	mesa.bottom_radius = 0.5
	mesa.height = 1.0
	mesa.radial_segments = 7
	_multimesh(root, mesa, mesas, SurfaceMaterial.make(Color(0.75, 0.45, 0.28), SurfaceMaterial.Kind.STONE))


# --- Bausteine ------------------------------------------------------------------------

func _multimesh(root: Node3D, mesh: Mesh, transforms: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	root.add_child(mmi)


## Viereck, beide Dreiecke so sortiert, dass sie nach oben zeigen.
func _quad_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri_up(st, a, b, c)
	_tri_up(st, a, c, d)


func _tri_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(a.x, a.z))
	if (b - a).cross(c - a).y < 0.0:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	else:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	return mat
