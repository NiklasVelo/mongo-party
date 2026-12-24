extends RefCounted
## Baut aus den Bauteilen einer Kosmetik (assets/kosmetik/*.json) fertige Meshes: je
## Kosmetik ein Mesh für alle festen Teile und eines je beweglicher Gruppe, dazu eine dunkle
## Umrisslinie wie bei der Figur. Nur Optik, keine Kollision.
##
## tools/kosmetik_pruefen.py baut dieselben Formen für die Vorschaubilder nach. Wer hier eine
## Form ändert, ändert sie dort auch.
##
## Koordinaten: Kopfmitte = (0, 0, 0), vorn ist -Z, oben +Y. Kopf 0,52 x 0,50 x 0,48 m.
## Bei Autos ist (0, 0, 0) die Wagenmitte am Boden, bei Schuhen der Boden unter dem rechten Bein.

const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticMotion := preload("res://core/cosmetics/cosmetic_motion.gd")

const OUTLINE_WIDTH := 0.012
const OUTLINE_COLOR := Color(0.07, 0.05, 0.1)
## So weit (m) biegt der Rand einer gekämmten Fläche nach innen.
const COMB_EDGE := 0.04
## Meta-Kennzeichen der Umriss-Meshes (Character blendet sie bei Geistern aus).
const OUTLINE_META := &"cosmetic_outline"

## Kennung (bei Autos samt Spielerfarbe) -> [{ "pivot", "swing", "spin", "hang", "profile", "mesh", "outline" }]
static var _cache: Dictionary = {}


## Ein Flächenstück: Punkte und Dreiecke (von außen gesehen gegen den Uhrzeigersinn).
class Patch:
	var points: Array[Vector3] = []
	var tris: Array[Vector3i] = []
	var smooth := false
	## Anteil von color2 je Punkt (leer = nur color)
	var weights: Array[float] = []


## Sammelt fertige Dreiecke für zwei Meshes (Oberfläche und Umriss).
class Buffer:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var rim := PackedVector3Array()

	func to_mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	func to_outline() -> ArrayMesh:
		if rim.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = rim
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Knoten mit allen Kosmetiks { Platz: Kennung }, zum Einhängen unter "Model/Head" (Autos: unter
## das Kart, Flugzeuge: unter den Flieger, Schuhe: unter das Bein). paint ist die Spielerfarbe für
## Teile mit der Farbe "spieler" (nur Autos und Flugzeuge). flip spiegelt alles nach links (der linke Schuh).
static func make_node(ids: Dictionary, paint := Color.WHITE, flip := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Cosmetics"
	for id: String in ids.values():
		var cosmetic := CosmeticRegistry.get_cosmetic(id)
		if cosmetic == null:
			continue
		_add_pieces(root, _pieces(cosmetic, paint, flip))
	return root


## Ärmel einer Kleidung für einen Arm (null: keine). Zum Einhängen unter das Arm-Mesh, Ursprung ist
## das Schultergelenk; gebaut ist der rechte Arm, flip spiegelt ihn nach links.
static func make_sleeve(id: String, flip := false) -> Node3D:
	var cosmetic := CosmeticRegistry.get_cosmetic(id)
	if cosmetic == null or cosmetic.sleeves.is_empty():
		return null
	var key := id + "#aermel" + ("#links" if flip else "")
	if not _cache.has(key):
		var pieces: Array = []
		_add_piece(pieces, cosmetic.sleeves, Vector3.ZERO, {}, flip, Color.WHITE)
		_cache[key] = pieces
	var root := Node3D.new()
	root.name = "Sleeves"
	_add_pieces(root, _cache[key])
	return root


static func _add_pieces(root: Node3D, pieces: Array) -> void:
	for piece: Dictionary in pieces:
		var holder: Node3D
		if piece["swing"] != 0.0 or piece["spin"] != 0.0 or piece["hang"] > 0.0:
			var motion := CosmeticMotion.new()
			motion.swing = piece["swing"]
			motion.spin = piece["spin"]
			motion.hang = piece["hang"]
			motion.profile = piece["profile"]
			holder = motion
		else:
			holder = Node3D.new()
		holder.position = piece["pivot"]
		root.add_child(holder)
		# Jede Figur braucht eigene Materialien: Character.set_ghost() ändert sie.
		var mat := StandardMaterial3D.new()
		mat.set_meta(&"glatt", true) # wie die Figur (SurfaceDetail)
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.75
		_add_mesh(holder, piece["mesh"], mat)
		if piece["outline"] != null:
			var dark := StandardMaterial3D.new()
			dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dark.albedo_color = OUTLINE_COLOR
			var outline := _add_mesh(holder, piece["outline"], dark)
			outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			outline.set_meta(OUTLINE_META, true)


static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	parent.add_child(instance)
	return instance


static func _pieces(cosmetic: Cosmetic, paint: Color, flip := false) -> Array:
	var key := cosmetic.id
	if cosmetic.slot in Cosmetic.VEHICLE_SLOTS:
		key += "#" + paint.to_html(false)
	if flip:
		key += "#links"
	if _cache.has(key):
		return _cache[key]
	var pieces: Array = []
	_add_piece(pieces, cosmetic.parts, Vector3.ZERO, {}, flip, paint)
	for group: Variant in cosmetic.groups:
		if not group is Dictionary or not group.get("parts") is Array:
			continue
		var pivot := _vec(group, "pivot", Vector3.ZERO)
		_add_piece(pieces, group["parts"], pivot, group, flip, paint)
		if group.get("mirror", false):
			_add_piece(pieces, group["parts"], pivot, group, not flip, paint)
	_cache[key] = pieces
	return pieces


## Teile stehen in Kopf-Koordinaten, das Mesh relativ zum Drehpunkt. motion: swing, spin und hang der Gruppe.
static func _add_piece(pieces: Array, parts: Array, pivot: Vector3, motion: Dictionary, flip: bool,
		paint: Color) -> void:
	var buffer := Buffer.new()
	for part: Variant in parts:
		if part is Dictionary:
			_add_part(buffer, part, pivot, flip, paint)
	if buffer.vertices.is_empty():
		return
	var at := Vector3(-pivot.x, pivot.y, pivot.z) if flip else pivot
	var hang := _num(motion, "hang", 0.0)
	pieces.append({
		"pivot": at,
		"swing": _num(motion, "swing", 0.0),
		"spin": _num(motion, "spin", 0.0),
		"hang": hang,
		"profile": CosmeticMotion.make_profile(buffer.vertices, at) if hang > 0.0 else {},
		"mesh": buffer.to_mesh(),
		"outline": buffer.to_outline(),
	})


static func _add_part(buffer: Buffer, part: Dictionary, pivot: Vector3, flip: bool, paint: Color) -> void:
	var patches := _make_patches(part)
	var rot := _vec(part, "rot", Vector3.ZERO)
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
	var pos := _vec(part, "pos", Vector3.ZERO)
	var scale := _vec(part, "scale", Vector3.ONE)
	var color := _color(part, "color", paint)
	var color2 := color
	if part.has("color2"):
		color2 = _color(part, "color2", paint)
	var with_rim: bool = part.get("outline", true) != false
	_emit(buffer, patches, basis, pos, scale, pivot, flip, color, color2, with_rim)
	if part.get("mirror", false):
		_emit(buffer, patches, basis, pos, scale, pivot, not flip, color, color2, with_rim)


static func _emit(buffer: Buffer, patches: Array[Patch], basis: Basis, pos: Vector3, scale: Vector3,
		pivot: Vector3, flip: bool, color: Color, color2: Color, with_rim: bool) -> void:
	# Umriss: Richtung nach außen je Ort, über alle Flächen des Teils gemittelt (ohne Lücken)
	var hull := {}
	var all_points: Array = []
	var all_normals: Array = []
	for patch: Patch in patches:
		var points: Array[Vector3] = []
		var sums: Array[Vector3] = []
		for p in patch.points:
			var q := basis * (p * scale) + pos - pivot
			if flip:
				q.x = -q.x
			points.append(q)
			sums.append(Vector3.ZERO)
		for tri in patch.tris:
			var face := _face(points, tri, flip)
			if face.length_squared() < 1e-14:
				continue
			for i: int in [tri.x, tri.y, tri.z]:
				sums[i] += face
				var key := _key(points[i])
				hull[key] = hull.get(key, Vector3.ZERO) + face.normalized()
		all_points.append(points)
		all_normals.append(sums)
	for n in patches.size():
		var patch: Patch = patches[n]
		var points: Array[Vector3] = all_points[n]
		var sums: Array[Vector3] = all_normals[n]
		for tri in patch.tris:
			var face := _face(points, tri, flip)
			if face.length_squared() < 1e-14:
				continue
			# Godot zeichnet Vorderseiten im Uhrzeigersinn, also andersherum als gespeichert.
			# Gespiegelt stimmt die gespeicherte Reihenfolge schon.
			var order: Array[int] = [tri.x, tri.z, tri.y]
			if flip:
				order = [tri.x, tri.y, tri.z]
			for i in order:
				buffer.vertices.append(points[i])
				buffer.normals.append((sums[i] if patch.smooth else face).normalized())
				buffer.colors.append(color if patch.weights.is_empty() else color.lerp(color2, patch.weights[i]))
			if with_rim:
				# Rückseiten zeigen nach außen: nur der Rand rund um das Teil ist zu sehen
				for k: int in [2, 1, 0]:
					var p := points[order[k]]
					buffer.rim.append(p + (hull[_key(p)] as Vector3).normalized() * OUTLINE_WIDTH)


## Nach außen zeigende Flächennormale (nicht normiert).
static func _face(points: Array[Vector3], tri: Vector3i, flip: bool) -> Vector3:
	var face := (points[tri.y] - points[tri.x]).cross(points[tri.z] - points[tri.x])
	return -face if flip else face


static func _key(p: Vector3) -> Vector3:
	return p.snapped(Vector3.ONE * 0.0001)


# --- Formen ----------------------------------------------------------------------

static func _make_patches(part: Dictionary) -> Array[Patch]:
	var result: Array[Patch] = []
	match str(part.get("shape", "")):
		"box":
			_box(result, part)
		"ball":
			_ball(result, part)
		"cylinder":
			_cylinder(result, part)
		"ring":
			_ring(result, part)
		"tube":
			_tube(result, part)
		"drill":
			_drill(result, part)
		"coil":
			_coil(result, part)
		"comb":
			_comb(result, part)
		"brim":
			_brim(result, part)
	return result


static func _box(result: Array[Patch], part: Dictionary) -> void:
	var h := _vec(part, "size", Vector3.ONE * 0.1) / 2.0
	var t := _num(part, "taper", 1.0)
	var c: Array[Vector3] = [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x * t, h.y, -h.z * t), Vector3(h.x * t, h.y, -h.z * t),
		Vector3(h.x * t, h.y, h.z * t), Vector3(-h.x * t, h.y, h.z * t),
	]
	for side: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [2, 6, 7, 3], [1, 5, 6, 2], [3, 7, 4, 0]]:
		var patch := Patch.new()
		for i: int in side:
			patch.points.append(c[i])
		patch.tris = [Vector3i(0, 1, 2), Vector3i(0, 2, 3)]
		result.append(patch)


static func _ball(result: Array[Patch], part: Dictionary) -> void:
	var h := _vec(part, "size", Vector3.ONE * 0.1) / 2.0
	var half: bool = part.get("half", false)
	var sides := _sides(part, 14)
	var rings := 5 if half else 8
	var end := PI / 2.0 if half else PI
	var rows: Array = []
	for i in rings + 1:
		var a := end * i / rings
		var row: Array[Vector3] = []
		for p in _circle(sin(a), 0.0, sides):
			row.append(Vector3(p.x * h.x, cos(a) * h.y, p.z * h.z))
		rows.append(row)
	result.append(_grid(rows, true))
	if half:
		result.append(_cap(rows.back(), false))


static func _cylinder(result: Array[Patch], part: Dictionary) -> void:
	var h := _num(part, "height", 0.1) / 2.0
	var sides := _sides(part, 14)
	var bottom := _num(part, "radius", 0.1)
	var top := _num(part, "top_radius", bottom)
	var rows: Array = [_circle(top, h, sides), _circle(bottom, -h, sides)]
	result.append(_grid(rows, sides > 8))
	if top > 0.002:
		result.append(_cap(rows[0], true))
	result.append(_cap(rows[1], false))


static func _ring(result: Array[Patch], part: Dictionary) -> void:
	var sides := _sides(part, 16)
	var radius := _num(part, "radius", 0.1)
	var thickness := _num(part, "thickness", 0.02)
	var rows: Array = []
	for j in 6:
		var a := -TAU * j / 6.0
		rows.append(_circle(radius + cos(a) * thickness, sin(a) * thickness, sides))
	result.append(_grid(rows, true, true))


static func _tube(result: Array[Patch], part: Dictionary) -> void:
	var points: Array = part.get("points", [])
	var radii: Array = part.get("radii", [])
	if points.size() < 2 or radii.size() != points.size():
		return
	# Weiche Kurve durch alle Punkte (Catmull-Rom, 4 Schritte je Abschnitt)
	var path: Array[Vector3] = []
	var widths: Array[float] = []
	var last := points.size() - 1
	for i in last:
		var before := maxi(i - 1, 0)
		var after := mini(i + 2, last)
		for s in 4:
			var t := s / 4.0
			path.append(_to_vec(points[i]).cubic_interpolate(_to_vec(points[i + 1]),
					_to_vec(points[before]), _to_vec(points[after]), t))
			widths.append(cubic_interpolate(float(radii[i]), float(radii[i + 1]),
					float(radii[before]), float(radii[after]), t))
	path.append(_to_vec(points[last]))
	widths.append(float(radii[last]))

	var sides := _sides(part, 8)
	var squash := _num(part, "flat", 1.0)
	var rows: Array = []
	var weights: Array[float] = []
	var n := Vector3.ZERO
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i == 0:
			n = Vector3.RIGHT if absf(tangent.x) < 0.9 else Vector3.BACK
		n = (n - tangent * n.dot(tangent)).normalized()
		var b := tangent.cross(n)
		var r := maxf(widths[i], 0.001)
		var row: Array[Vector3] = []
		for k in sides:
			var a := TAU * k / sides
			row.append(path[i] + n * cos(a) * r + b * sin(a) * r * squash)
			weights.append(float(i) / (path.size() - 1))
		rows.append(row)
	var body := _grid(rows, true)
	body.weights = weights
	result.append(body)
	var start := _cap(rows[0], true)
	var end := _cap(rows.back(), false)
	for i in sides + 1:
		start.weights.append(0.0)
		end.weights.append(1.0)
	result.append(start)
	result.append(end)


## Bohrer: Kegel nach unten mit umlaufender Rille.
static func _drill(result: Array[Patch], part: Dictionary) -> void:
	var sides := _sides(part, 14)
	var turns := clampf(_num(part, "turns", 4.0), 1.0, 8.0)
	var ridge := _num(part, "ridge", 0.35)
	var radius := _num(part, "radius", 0.15)
	var tip := _num(part, "tip_radius", 0.02)
	var length := _num(part, "length", 0.6)
	var n := maxi(2, roundi(turns * 8.0))
	var rows: Array = []
	var weights: Array[float] = []
	for j in n + 1:
		var t := float(j) / n
		var base := lerpf(radius, tip, t) * minf(1.0, 0.6 + t * 4.0)
		var row: Array[Vector3] = []
		for k in sides:
			var groove := absf(2.0 * fposmod(turns * t + float(k) / sides, 1.0) - 1.0) # 1 = Rille
			var r := base * (1.0 - ridge * groove)
			var a := TAU * k / sides
			row.append(Vector3(cos(a) * r, -length * t, sin(a) * r))
			weights.append(groove)
		rows.append(row)
	var body := _grid(rows, true)
	body.weights = weights
	result.append(body)
	for top: bool in [true, false]:
		result.append(_cap(rows[0] if top else rows.back(), top))


## Offene Locke: ein flaches Band, das sich um eine leere Mitte nach unten windet und spitz zuläuft.
## Der obere Rand liegt anfangs waagerecht, dann senkt sich das Band; zwischen den Windungen bleibt
## eine Lücke. Es beginnt bei +X mit einer Kante (mit rot zum Kopf drehen). Das Band hat eine echte Dicke, also ist es von außen und innen zu sehen.
static func _coil(result: Array[Patch], part: Dictionary) -> void:
	var turns := clampf(_num(part, "turns", 4.0), 1.5, 8.0)
	var radius := _num(part, "radius", 0.18)
	var tip := _num(part, "tip_radius", 0.02)
	var length := _num(part, "length", 0.5)
	var band := clampf(_num(part, "band", 0.7), 0.1, 1.0)
	var thick := _num(part, "thickness", 0.016)
	var n := roundi(turns * _sides(part, 16))
	# Querschnitt des Bandes: außen oben, Mitte, unten, dann innen unten, Mitte, oben
	var lines: Array = [[], [], [], [], [], []]
	for i in n + 1:
		var s := turns * i / n
		var top := -length * _coil_depth((s - 0.6) / turns)
		var height := (top + length * _coil_depth((s + 0.4) / turns)) * band * minf(1.0, (turns - s) / 0.9)
		height = maxf(height, 0.004)
		var r := lerpf(radius, tip, s / turns)
		var bulge := minf(height * 0.12, r * 0.3)
		var wall := minf(thick, r * 0.5)
		var out := Vector3(cos(TAU * s), 0.0, sin(TAU * s))
		for k in 3:
			var p := out * (r + (bulge if k == 1 else 0.0)) + Vector3(0.0, top - height * k / 2.0, 0.0)
			lines[k].append(p)
			lines[5 - k].append(p - out * wall)
	result.append(_strip([lines[0], lines[1], lines[2]], [0.0, 0.0, 0.3]))
	result.append(_strip([lines[2], lines[3]], [0.3, 0.3]))
	result.append(_strip([lines[3], lines[4], lines[5]], [1.0, 1.0, 1.0]))
	result.append(_strip([lines[5], lines[0]], [0.0, 0.0]))
	# Enden schließen, sonst sieht man in das Band hinein
	for start: bool in [true, false]:
		var end := _cap(lines.map(func(line: Array) -> Vector3: return line[0 if start else -1]), not start)
		end.weights.resize(7)
		end.weights.fill(0.0)
		result.append(end)


## Wie tief (0 bis 1) die Locke nach dem Anteil u ihrer Windungen hängt: unten enger gewickelt.
static func _coil_depth(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 1.3)


## Gekämmtes Haar: eine glatte Fläche durch die Führungslinien ("lines"), jede läuft vom Scheitel oder Haaransatz
## zum Haarhalter. Reihenfolge für rechts hinten: Oberkopf, Nacken, Seite (sonst zeigt die Fläche nach innen).
## Darauf laufen "strands" Strähnen, die sich am Halter treffen, dazwischen Rillen in color2. Der Rand biegt nach
## innen, damit man nicht unter die Fläche sieht.
static func _comb(result: Array[Patch], part: Dictionary) -> void:
	var lines: Array = part.get("lines", [])
	if lines.size() < 2 or lines[0].size() < 2 or lines.any(func(l: Array) -> bool: return l.size() != lines[0].size()):
		return
	var strands := clampi(int(_num(part, "strands", 5)), 1, 12)
	var ridge := _num(part, "ridge", 0.012)
	var along: int = (lines[0].size() - 1) * 3
	var across := strands * 3
	var base: Array = []
	for r in across + 1:
		var guide: Array[Vector3] = []
		for k in lines[0].size():
			guide.append(_on_curve(lines.map(func(l: Array) -> Vector3: return _to_vec(l[k])), float(r) / across))
		var row: Array[Vector3] = []
		for c in along + 1:
			row.append(_on_curve(guide, float(c) / along))
		base.append(row)
	var patch := Patch.new()
	patch.smooth = true
	for i in across + 3:
		for j in along + 3:
			var r := clampi(i - 1, 0, across)
			var c := clampi(j - 1, 0, along)
			var down: Vector3 = base[mini(r + 1, across)][c] - base[maxi(r - 1, 0)][c]
			var side: Vector3 = base[r][mini(c + 1, along)] - base[r][maxi(c - 1, 0)]
			var edge := i == 0 or j == 0 or i == across + 2 or j == along + 2
			var height := -COMB_EDGE if edge else ridge * sin(PI * (r % 3) / 3.0)
			patch.points.append(base[r][c] + down.cross(side).normalized() * height)
			patch.weights.append(1.0 if edge or r % 3 == 0 else 0.0)
	var n := along + 3
	for i in across + 2:
		for a in range(i * n, i * n + n - 1):
			patch.tris.append(Vector3i(a, a + n, a + 1))
			patch.tris.append(Vector3i(a + 1, a + n, a + n + 1))
	result.append(patch)


## Hutkrempe: Scheibe mit Loch ("radius" bis "outer"), deren Rand an "folds" Seiten um "lift" hochgeschlagen ist, die erste
## bei +X (Cowboyhut: 2 Seiten, Dreispitz: 3). "pull" zieht den Rand dort nach innen (steiler), "dip" senkt ihn dazwischen.
## Der äußerste Rand hat color2 (Borte).
static func _brim(result: Array[Patch], part: Dictionary) -> void:
	var inner := _num(part, "radius", 0.28)
	var outer := _num(part, "outer", 0.45)
	var thick := _num(part, "thickness", 0.03) / 2.0
	var folds := roundi(_num(part, "folds", 2))
	var steps: Array[float] = [0.0, 0.25, 0.5, 0.75, 0.93, 1.0]
	var sides := _sides(part, 24) * 2
	var tops: Array = []
	var bottoms: Array = []
	for t in steps:
		var top: Array[Vector3] = []
		var bottom: Array[Vector3] = []
		for k in sides:
			var a := TAU * k / sides
			var fold := 0.5 + 0.5 * cos(folds * a) if folds > 0 else 0.0
			var reach := outer - _num(part, "pull", 0.0) * fold - inner
			var lift := _num(part, "lift", 0.0) * fold
			var dip := _num(part, "dip", 0.0) * (1.0 - fold)
			var slope := Vector2(reach, 1.6 * lift * pow(t, 0.6) - 2.0 * dip * t).normalized() * thick
			var r := inner + reach * t
			var y := lift * pow(t, 1.6) - dip * t * t
			top.append(Vector3(cos(a) * (r - slope.y), y + slope.x, sin(a) * (r - slope.y)))
			bottom.append(Vector3(cos(a) * (r + slope.y), y - slope.x, sin(a) * (r + slope.y)))
		tops.append(top)
		bottoms.push_front(bottom)
	result.append(_grid(tops.slice(0, 5), true))
	var edge := _grid([tops[4], tops[5], bottoms[0], bottoms[1]], true)
	edge.weights.resize(edge.points.size())
	edge.weights.fill(1.0)
	result.append(edge)
	result.append(_grid(bottoms.slice(1) + [tops[0]], true))


## Punkt bei t (0 bis 1) auf der weichen Kurve durch alle Punkte (Catmull-Rom).
static func _on_curve(points: Array, t: float) -> Vector3:
	var last := points.size() - 1
	var i := mini(int(t * last), last - 1)
	return (points[i] as Vector3).cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], t * last - i)


## Offener Streifen aus Reihen (wie _grid, aber ohne die Enden zu verbinden), weights je Reihe.
static func _strip(rows: Array, weights: Array[float]) -> Patch:
	var patch := Patch.new()
	patch.smooth = true
	var n: int = rows[0].size()
	for r in rows.size():
		for p: Vector3 in rows[r]:
			patch.points.append(p)
			patch.weights.append(weights[r])
	for r in rows.size() - 1:
		for c in n - 1:
			var a := r * n + c
			patch.tris.append(Vector3i(a, a + 1, a + n))
			patch.tris.append(Vector3i(a + 1, a + n + 1, a + n))
	return patch


## Rohr aus Ringen (von oben nach unten, im Ring von +X nach +Z).
static func _grid(rows: Array, smooth: bool, wrap_rows := false) -> Patch:
	var patch := Patch.new()
	patch.smooth = smooth
	var m := rows.size()
	var n: int = rows[0].size()
	for row: Array in rows:
		for p: Vector3 in row:
			patch.points.append(p)
	for r in (m if wrap_rows else m - 1):
		var r2 := (r + 1) % m
		for c in n:
			var c2 := (c + 1) % n
			var d := r2 * n + c
			var b := r * n + c2
			patch.tris.append(Vector3i(r * n + c, b, d))
			patch.tris.append(Vector3i(b, r2 * n + c2, d))
	return patch


static func _cap(ring: Array, top: bool) -> Patch:
	var patch := Patch.new()
	var center := Vector3.ZERO
	for p: Vector3 in ring:
		center += p
	patch.points.append(center / ring.size())
	for p: Vector3 in ring:
		patch.points.append(p)
	for c in ring.size():
		var a := 1 + c
		var b := 1 + (c + 1) % ring.size()
		patch.tris.append(Vector3i(0, b, a) if top else Vector3i(0, a, b))
	return patch


static func _circle(radius: float, y: float, sides: int) -> Array[Vector3]:
	var ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * i / sides
		ring.append(Vector3(cos(a) * radius, y, sin(a) * radius))
	return ring


# --- Werte lesen -------------------------------------------------------------------

static func _num(data: Dictionary, key: String, default: float) -> float:
	var value: Variant = data.get(key)
	return float(value) if value is float or value is int else default


static func _color(part: Dictionary, key: String, paint: Color) -> Color:
	var color: Color
	match str(part.get(key, "#ffffff")):
		"spieler":
			color = paint
		"spieler_hell":
			color = paint.lightened(0.3)
		"spieler_dunkel":
			color = paint.darkened(0.35)
		var text:
			color = Color.from_string(text, Color.WHITE)
	# Vertex-Farben rechnet Godot linear, die Werte in der Datei sind wie im Malprogramm (sRGB)
	return color.srgb_to_linear()


static func _sides(part: Dictionary, default: int) -> int:
	return clampi(int(_num(part, "sides", default)), 3, 24)


static func _vec(data: Dictionary, key: String, default: Vector3) -> Vector3:
	return _to_vec(data[key]) if data.get(key) is Array and data[key].size() == 3 else default


static func _to_vec(list: Array) -> Vector3:
	return Vector3(float(list[0]), float(list[1]), float(list[2]))
