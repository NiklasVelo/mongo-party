extends "res://minigames/seifenkiste/renn_kulisse.gd"
## Leben rund um die Kartstrecken, nur Bild: Haupttribünen und Boxengasse an der Startgeraden, Fußgängerbrücken über der
## Fahrbahn (7 m frei), Werbebanden, Zuschauer und je Strecke eigene Schauplätze im Innen- und Außenfeld. Bausteine wie
## Windmühle oder Berghütte kommen vom Seifenkistenrennen. Alles liegt hinter der Begrenzung (Track.LIMIT).

const Ring := preload("res://minigames/kartrennen/track.gd")

var _ring: Ring
var _spots: Array = [] # [Mitte, Baufunktion]


## Vor Track.build rufen: reserviert die Plätze, damit dort keine Bäume oder Felsen landen.
func plan(ring: Ring) -> void:
	_ring = ring
	_rng.seed = 1200 + ring.index
	var makers: Array = []
	match ring.index:
		1:
			makers = [_gas_station, _bones, _balanced_rocks, _oil_pump, _saloon, _gas_station, _mine, _balanced_rocks]
		2:
			makers = [_ski_jump, _ice_rink, _chalet, _giant_snowman, _ice_castle, _chalet, _igloos, _chalet]
		_:
			makers = [_pond, _windmill, _balloon, _barn, _sunflowers, _cows, _orchard, _balloon]
	for maker: Callable in makers + makers:
		for attempt in 220:
			var p := Vector2(_rng.randf_range(-130, 135), _rng.randf_range(-105, 125))
			var gap := ring.points[ring.nearest(p)].distance_to(p) - Ring.LIMIT
			if gap < 10.5 or gap > 24.0:
				continue
			if _spots.any(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(p) < 23.0):
				continue
			_spots.append([p, maker])
			ring.reserved.append(Vector3(p.x, p.y, 11.0))
			break


func build_ring() -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	_stands()
	_bridges()
	_trackside()
	for n in _spots.size():
		var p: Vector2 = _spots[n][0]
		var root := Node3D.new()
		root.position = Vector3(p.x, 0.55, p.y)
		var aim := _ring.points[_ring.nearest(p)] - p
		root.rotation.y = atan2(aim.x, aim.y) # +Z schaut zur Strecke
		add_child(root)
		var poly := LowPoly.new(800 + n)
		(_spots[n][1] as Callable).call(poly, root)
		_commit(poly, root)
	if _ring.index == 0:
		_meadow_trees()
	_tents()
	_horizon()
	_crowd.set_mood(0.45)


## Punkt neben der Strecke auf dem Boden.
func _beside(i: int, lat: float) -> Vector3:
	return _ring.world(posmod(i, _ring.count()), lat)


## Frei von allen anderen Streckenteilen?
func _clear(at: Vector3, gap: float) -> bool:
	var p := Vector2(at.x, at.z)
	return _ring.points[_ring.nearest(p)].distance_to(p) > Ring.LIMIT + gap


# --- An der Strecke --------------------------------------------------------------------------

## Tribünen mit Dach außen an der Startgeraden, Boxengebäude innen.
func _stands() -> void:
	var root := Node3D.new()
	root.position = _ring.world(0)
	root.rotation.y = _ring.heading(0)
	add_child(root)
	# Außen ist die Seite, die von der Mitte der Strecke wegzeigt
	var middle := Vector2.ZERO
	for p in _ring.points:
		middle += p / _ring.count()
	var side := 1.0 if (root.transform.affine_inverse() * Vector3(middle.x, 0, middle.y)).x < 0.0 else -1.0
	var poly := LowPoly.new(700)
	var seat_side := Basis(Vector3.UP, root.rotation.y) * Basis.looking_at(Vector3(-side, 0, 0))
	for block in 2:
		var z0 := -21.0 + block * 22.0
		var tint: Color = FLAGS[block * 2]
		for row in 6:
			var x := side * (Ring.LIMIT + 3.2 + row * 1.05)
			var h := 0.9 + row * 0.62
			poly.block(Vector3(1.05, h, 19.0), Vector3(x, h / 2.0, z0 + 9.5), tint.darkened(0.12) if row % 2 else CREAM.darkened(0.08))
			for seat in 22:
				if _rng.randf() < 0.88:
					_crowd.add_person(Transform3D(seat_side, root.transform * Vector3(x, h, z0 + 0.8 + seat * 0.84)), FLAGS[_rng.randi() % 5], 1)
		for post in 3:
			poly.block(Vector3(0.3, 8.6, 0.3), Vector3(side * (Ring.LIMIT + 9.8), 4.3, z0 + 0.6 + post * 8.9), CREAM)
		for k in 10: # gestreiftes Dach
			poly.block(Vector3(8.2, 0.2, 1.9), Vector3(side * (Ring.LIMIT + 6.3), 8.5, z0 + 0.95 + k * 1.9), tint if k % 2 else CREAM, Vector3(0, 0, side * 0.12))
	# Boxengasse mit offenen Toren
	for k in 6:
		var at := Vector3(-side * (Ring.LIMIT + 5.6), 0, -17.0 + k * 6.6)
		var tint: Color = FLAGS[k % 4]
		poly.block(Vector3(6.0, 4.4, 6.4), at + Vector3(0, 2.2, 0), Color(0.86, 0.86, 0.9))
		poly.block(Vector3(6.3, 0.9, 6.6), at + Vector3(0, 4.7, 0), tint)
		poly.block(Vector3(0.2, 3.0, 4.6), at + Vector3(side * 3.0, 1.5, 0), DARK)
		for n in 3:
			poly.cone(0.5, 0.5, 0.36, at + Vector3(side * 3.9, n * 0.36, -2.3), DARK, 10)
		poly.block(Vector3(0.9, 0.9, 1.4), at + Vector3(side * 3.8, 0.45, 1.8), tint)
		poly.block(Vector3(0.12, 0.7, 1.7), at + Vector3(side * 3.18, 4.7, 0), CREAM)
		if k % 2 == 0:
			_crowd.add_person(Transform3D(Basis(Vector3.UP, root.rotation.y) * Basis.looking_at(Vector3(side, 0, 0)), root.transform * (at + Vector3(side * 3.9, 0, 0.2))), tint, 2)
	poly.block(Vector3(5.0, 3.0, 7.0), Vector3(-side * (Ring.LIMIT + 5.6), 6.6, -0.5), CREAM) # Rennleitung
	poly.block(Vector3(5.2, 1.3, 7.2), Vector3(-side * (Ring.LIMIT + 5.6), 6.9, -0.5), Color(0.36, 0.55, 0.7))
	_commit(poly, root)


## Fußgängerbrücken, weit weg vom Start.
func _bridges() -> void:
	for share: float in [0.3, 0.68]:
		var i := int(_ring.count() * share)
		# Auf eine möglichst gerade Stelle rücken
		var best := i
		var best_bend := INF
		for k in range(i - 14, i + 15):
			var bend := absf(_ring.tangents[posmod(k - 6, _ring.count())].angle_to(_ring.tangents[posmod(k + 6, _ring.count())]))
			if bend < best_bend:
				best_bend = bend
				best = posmod(k, _ring.count())
		var root := Node3D.new()
		root.position = _ring.world(best)
		root.rotation.y = _ring.heading(best)
		add_child(root)
		var poly := LowPoly.new(710 + best)
		var half := Ring.LIMIT + 2.4
		var tint: Color = _ring.layout["kerb"][0]
		poly.block(Vector3(half * 2.0 + 3.0, 0.5, 3.4), Vector3(0, 7.4, 0), Color(0.7, 0.7, 0.75))
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(2.4, 7.4, 3.0), Vector3(side * (half + 0.6), 3.7, 0), Color(0.78, 0.78, 0.82))
			for step in 9: # Treppe nach außen
				poly.block(Vector3(0.8, 0.84 * (9 - step), 2.6), Vector3(side * (half + 2.2 + step * 0.8), 0.42 * (9 - step), 0), Color(0.66, 0.66, 0.72).lightened(0.05 * (step % 2)))
			poly.block(Vector3(half * 2.0 + 3.0, 1.1, 0.16), Vector3(0, 8.1, side * 1.65), tint)
			for k in 13:
				poly.block(Vector3(0.9, 0.7, 0.05), Vector3(-half + 1.2 + k * (half * 2.0 - 2.4) / 12.0, 8.1, side * 1.76), CREAM if k % 2 else tint.darkened(0.3), Vector3(0, 0, 0.78))
		_commit(poly, root)
		for k in 9:
			var at := root.transform * Vector3(-half + 2.0 + k * 3.0, 7.65, 0.5 - (k % 2))
			_crowd.add_person(Transform3D(Basis(Vector3.UP, root.rotation.y + (PI if k % 2 else 0.0)), at), FLAGS[k % 5], 0)


## Werbebanden, Reifenstapel, Zuschauergrüppchen, Kurventafeln.
func _trackside() -> void:
	var poly := LowPoly.new(720)
	var n := _ring.count()
	var i := 16
	var made := 0
	while i < n - 16:
		var ahead := _ring.tangents[i].angle_to(_ring.tangents[posmod(i + 9, n)])
		for side: float in [-1.0, 1.0]:
			var at := _beside(i, side * (Ring.LIMIT + 2.4))
			if not _clear(at, 1.2):
				continue
			var way := _ring.world(i) - at
			var basis := Basis.looking_at(-way.normalized())
			# Außen ist dort, wo die Bahn als Nächstes wegläuft
			var later := _ring.world(posmod(i + 12, n))
			var outer := at.distance_to(later) > _beside(i, -side * (Ring.LIMIT + 2.4)).distance_to(later)
			if absf(ahead) > 0.5 and outer:
				var turn := signf((basis.inverse() * (later - _ring.world(i))).x)
				poly.box(Vector3(4.6, 1.5, 0.14), Transform3D(basis, at + Vector3(0, 1.75, 0)), Color(0.88, 0.25, 0.22))
				for k in 3:
					for up: float in [-1.0, 1.0]:
						poly.box(Vector3(0.75, 0.24, 0.05), Transform3D(basis * Basis(Vector3.BACK, up * turn * -0.75), at + basis * Vector3(turn * (k - 1) * 1.3, 1.75 + up * 0.24, 0.1)), CREAM)
				for x: float in [-1.9, 1.9]:
					poly.box(Vector3(0.16, 1.2, 0.16), Transform3D(basis, at + basis * Vector3(x, 0.6, 0)), DARK)
			elif made % 3 == 0:
				for k in 5: # Grüppchen
					var spot := _beside(i, side * (Ring.LIMIT + 2.6 + 0.8 * (k % 2))) + basis * Vector3((k - 2) * 0.95, 0, 0)
					_crowd.add_person(Transform3D(Basis.looking_at(way.normalized()), spot), FLAGS[_rng.randi() % 5], 0)
			elif made % 3 == 1: # Bande mit Rautenmuster
				var tint: Color = FLAGS[made % 4]
				poly.box(Vector3(6.4, 1.1, 0.14), Transform3D(basis, at + Vector3(0, 1.35, 0)), tint)
				for k in 4:
					poly.box(Vector3(0.6, 0.6, 0.05), Transform3D(basis * Basis(Vector3.BACK, 0.78), at + basis * Vector3(-2.3 + k * 1.55, 1.35, 0.09)), CREAM)
				for x: float in [-2.8, 2.8]:
					poly.box(Vector3(0.16, 0.9, 0.16), Transform3D(basis, at + basis * Vector3(x, 0.45, 0)), DARK)
			else: # Fahnen
				for k in 3:
					var foot := at + basis * Vector3((k - 1) * 2.2, 0, 0)
					poly.cone(0.07, 0.05, 4.6, foot, CREAM, 5)
					for m in 3:
						poly.box(Vector3(0.5, 0.95 - m * 0.14, 0.05), Transform3D(basis, foot + basis * Vector3(0.28 + m * 0.48, 4.0, 0.1 * sin(m * 1.6))), FLAGS[(made + k) % 4])
			made += 1
		i += 6
	_commit(poly)


func _meadow_trees() -> void:
	var polys: Array = []
	for k in 6:
		polys.append(LowPoly.new(740 + k))
	var placed := 0
	for attempt in 900:
		if placed >= 120:
			break
		var p := Vector2(_rng.randf_range(-170, 180), _rng.randf_range(-150, 175))
		if _ring.points[_ring.nearest(p)].distance_to(p) < Ring.LIMIT + 6.0 or _ring.is_reserved(p, 0.0):
			continue
		var poly: LowPoly = polys[(int(p.x > 0.0) * 3 + clampi(int((p.y + 150.0) / 110.0), 0, 2))]
		var at := Vector3(p.x, 0, p.y)
		if placed % 4 == 0:
			poly.pine(at, _rng.randf_range(5.0, 8.0))
		else:
			poly.tree(at, _rng.randf_range(4.5, 7.5), Color(0.44, 0.68, 0.33).lightened(_rng.randf() * 0.14))
		if placed % 3 == 0:
			poly.bush(at + Vector3(2.0, 0, 1.0), 0.9, Color(0.4, 0.62, 0.3))
		placed += 1
	for poly: LowPoly in polys:
		_commit(poly)


## Zelte, Imbisswagen und Zuschauer in der zweiten Reihe.
func _tents() -> void:
	var poly := LowPoly.new(730)
	var n := _ring.count()
	for k in 26:
		var i := int((k + 0.5) / 26.0 * n)
		var side := 1.0 if k % 2 else -1.0
		var at := _beside(i, side * (Ring.LIMIT + 7.0))
		if not _clear(at, 5.5) or _ring.is_reserved(Vector2(at.x, at.z), -4.0) or i < 18 or i > n - 18:
			continue
		var way := _ring.world(i) - at
		var basis := Basis.looking_at(-way.normalized())
		var tint: Color = FLAGS[k % 4]
		if k % 3: # Pavillon
			for x: float in [-1.8, 1.8]:
				for z: float in [-1.6, 1.6]:
					poly.box(Vector3(0.12, 2.8, 0.12), Transform3D(basis, at + basis * Vector3(x, 1.4, z)), CREAM)
			poly.cone(3.0, 0.0, 1.5, at + Vector3(0, 2.7, 0), tint, 4, Vector3(0, basis.get_euler().y + PI / 4.0, 0))
			poly.box(Vector3(2.8, 0.9, 0.8), Transform3D(basis, at + basis * Vector3(0, 0.45, 1.2)), WOOD)
		else: # Imbisswagen
			poly.box(Vector3(4.6, 2.5, 2.2), Transform3D(basis, at + Vector3(0, 1.6, 0)), tint)
			poly.box(Vector3(2.8, 1.0, 0.1), Transform3D(basis, at + basis * Vector3(0, 1.9, 1.12)), WARM * 0.8, true)
			for m in 6:
				poly.box(Vector3(0.55, 0.08, 1.2), Transform3D(basis * Basis(Vector3.RIGHT, 0.35), at + basis * Vector3(-1.4 + m * 0.56, 2.75, 1.6)), CREAM if m % 2 else tint.darkened(0.15))
			for x: float in [-1.5, 1.5]:
				poly.box(Vector3(0.8, 0.8, 2.3), Transform3D(basis, at + basis * Vector3(x, 0.4, 0)), DARK)
		for m in 3:
			var spot := at + basis * Vector3(-1.6 + m * 1.5, 0, 2.6 + 0.4 * (m % 2))
			_crowd.add_person(Transform3D(Basis(Vector3.UP, basis.get_euler().y + (0.0 if m % 2 else PI)), spot), FLAGS[(k + m) % 5], 0)
	_commit(poly)


## Hügel, Tafelberge oder Gipfel hinter allem.
func _horizon() -> void:
	var poly := LowPoly.new(760)
	for i in 34:
		var a := TAU * i / 34.0 + _rng.randf_range(-0.05, 0.05)
		var r := _rng.randf_range(232, 262)
		var at := Vector3(5.0 + cos(a) * r, -3.0, 14.0 + sin(a) * r)
		match _ring.index:
			1:
				var y := 0.0
				var tall := _rng.randf_range(9, 17)
				for k in 3:
					var wide := 30.0 - k * 4.0
					poly.cone(wide, wide * 0.88, tall, at + Vector3(0, y, 0), Color(0.84, 0.54, 0.37).lerp(Color(0.95, 0.77, 0.55), 0.5 * (k % 2)), 9, Vector3(0, i + k * 0.2, 0))
					y += tall
			2:
				var tall := _rng.randf_range(42, 78)
				poly.cone(tall * 0.8, tall * 0.34, tall * 0.56, at, Color(0.5, 0.57, 0.72).lightened(_rng.randf() * 0.08), 7, Vector3(0, i, 0))
				poly.cone(tall * 0.35, 0.0, tall * 0.5, at + Vector3(0, tall * 0.555, 0), Color(0.97, 0.98, 1.0), 7, Vector3(0, i, 0))
			_:
				poly.rock(Vector3(_rng.randf_range(34, 50), _rng.randf_range(16, 34), 32), at, Color(0.46, 0.66, 0.38).lerp(Color(0.56, 0.7, 0.62), _rng.randf()), 0.12, 10)
	poly.commit(self, false)


# --- Neue Schauplätze (Boden bei y = -0,55) ---------------------------------------------------

## See mit Steg, Segelbooten und Enten.
func _pond(poly: LowPoly, _root: Node3D) -> void:
	poly.cone(11.6, 11.2, 0.1, Vector3(0, -0.55, 0), Color(0.88, 0.8, 0.58), 18)
	poly.cone(10.2, 10.2, 0.05, Vector3(0, -0.45, 0), Color(0.34, 0.68, 0.84), 18)
	for k in 7:
		poly.block(Vector3(2.0, 0.14, 0.8), Vector3(-2.0, -0.05, 10.0 - k * 0.9), WOOD.lightened(0.06 * (k % 2)))
	for k in 3:
		var at := Vector3(-5.0 + k * 5.0, -0.2, -3.0 + 3.0 * (k % 2))
		poly.block(Vector3(1.1, 0.5, 2.7), at, [Color(0.85, 0.3, 0.27), CREAM, Color(0.3, 0.5, 0.8)][k])
		poly.block(Vector3(0.1, 4.0, 0.1), at + Vector3(0, 2.0, -0.2), WOOD)
		for flip in 2: # Segel von beiden Seiten
			var a := at + Vector3(0, 0.6, 0.0)
			var b := at + Vector3(0, 3.8, -0.1)
			var c := at + Vector3(0, 0.6, 1.5)
			if flip:
				poly.tri(a, b, c, FLAGS[k])
			else:
				poly.tri(b, a, c, FLAGS[k])
	for k in 6:
		var duck := Vector3(cos(k * 1.1) * 6.0, -0.25, 3.0 + sin(k * 1.1) * 3.0)
		poly.rock(Vector3(0.3, 0.22, 0.42), duck, CREAM, 0.0, 7)
		poly.rock(Vector3.ONE * 0.17, duck + Vector3(0, 0.34, -0.3), Color(0.3, 0.55, 0.38), 0.0, 7)
	for k in 12:
		var a := TAU * k / 12.0
		poly.rock(Vector3(0.8, 0.5, 0.7), Vector3(cos(a) * 11.2, -0.4, sin(a) * 11.2), Color(0.62, 0.6, 0.6), 0.3, 7)


func _gas_station(poly: LowPoly, _root: Node3D) -> void:
	var red := Color(0.86, 0.32, 0.28)
	poly.block(Vector3(16.0, 0.1, 13.0), Vector3(0, -0.5, 1.0), Color(0.5, 0.47, 0.46))
	poly.block(Vector3(9.0, 4.2, 5.0), Vector3(-1.5, 1.6, -4.5), CREAM)
	poly.block(Vector3(9.3, 0.7, 5.3), Vector3(-1.5, 3.9, -4.5), Color(0.35, 0.66, 0.7))
	poly.block(Vector3(5.4, 2.0, 0.12), Vector3(-2.6, 1.6, -1.95), WARM * 0.8, Vector3.ZERO, true)
	poly.block(Vector3(1.4, 2.6, 0.14), Vector3(2.0, 0.8, -1.95), DARK)
	for x: float in [-4.5, 4.5]:
		poly.block(Vector3(0.4, 5.2, 0.4), Vector3(x, 2.1, 3.0), CREAM)
	poly.block(Vector3(12.0, 0.7, 6.4), Vector3(0, 4.9, 3.0), red)
	poly.block(Vector3(12.1, 0.22, 6.5), Vector3(0, 4.9, 3.0), CREAM)
	for x: float in [-2.0, 2.0]: # Zapfsäulen
		poly.block(Vector3(1.0, 2.0, 0.7), Vector3(x, 0.5, 3.0), red)
		poly.cone(0.5, 0.5, 0.3, Vector3(x, 1.95, 2.85), CREAM, 12, Vector3(PI / 2.0, 0, 0))
		poly.block(Vector3(0.7, 0.4, 0.06), Vector3(x, 0.95, 3.38), WARM, Vector3.ZERO, true)
	poly.block(Vector3(0.4, 9.0, 0.4), Vector3(7.6, 4.0, 1.0), DARK) # Leuchtschild: Tropfen im Ring
	poly.cone(1.7, 1.7, 0.4, Vector3(7.6, 9.2, 0.8), red, 16, Vector3(PI / 2.0, 0, 0))
	poly.cone(1.35, 1.35, 0.5, Vector3(7.6, 9.2, 0.75), CREAM, 16, Vector3(PI / 2.0, 0, 0))
	poly.block(Vector3(0.75, 0.75, 0.2), Vector3(7.6, 9.0, 1.3), Color(2.0, 0.9, 0.3), Vector3(0, 0, 0.78), true)
	for k in 3:
		poly.cone(0.42, 0.42, 1.1, Vector3(-7.0 + k * 0.95, -0.5, -2.6), FLAGS[k], 9)


## Sprungschanze mit Anlaufturm und Zuschauern.
func _ski_jump(poly: LowPoly, _root: Node3D) -> void:
	var snow := Color(0.96, 0.97, 1.0)
	poly.block(Vector3(3.4, 19.0, 3.4), Vector3(0, 8.8, -9.0), Color(0.55, 0.62, 0.75))
	poly.block(Vector3(5.0, 3.0, 5.0), Vector3(0, 19.4, -9.0), CREAM)
	poly.block(Vector3(5.1, 1.2, 5.1), Vector3(0, 19.7, -9.0), Color(0.36, 0.55, 0.72))
	poly.block(Vector3(6.0, 0.6, 6.0), Vector3(0, 21.2, -9.0), FLAGS[0])
	for k in 14: # Anlauf, unten flacher
		var t := k / 13.0
		var y := 17.5 * pow(1.0 - t, 1.7) + 1.8
		var z := -6.5 + t * 17.0
		var slope := atan(17.5 * 1.7 * pow(1.0 - t, 0.7) / 17.0)
		poly.block(Vector3(3.2, 0.4, 1.9 / maxf(0.45, cos(slope))), Vector3(0, y, z), snow, Vector3(slope, 0, 0))
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.2, 0.9, 1.9 / maxf(0.45, cos(slope))), Vector3(side * 1.7, y + 0.4, z), FLAGS[k % 2 * 2], Vector3(slope, 0, 0))
		if k % 3 == 0 and y > 3.0:
			poly.block(Vector3(0.4, y, 0.4), Vector3(0, y / 2.0 - 0.5, z), Color(0.55, 0.62, 0.75))
	for side: float in [-1.0, 1.0]:
		for k in 4:
			poly.pine(Vector3(side * (6.5 + k % 2 * 3.0), -0.55, -7.0 + k * 4.4), 6.5, Color(0.2, 0.4, 0.36))


## Zugefrorener See mit Eisläufern.
func _ice_rink(poly: LowPoly, root: Node3D) -> void:
	poly.cone(11.0, 10.4, 0.5, Vector3(0, -0.6, 0), Color(0.95, 0.97, 1.0), 18)
	poly.cone(9.4, 9.4, 0.04, Vector3(0, -0.06, 0), Color(0.62, 0.84, 0.96), 18)
	for k in 9:
		var a := k * 1.3
		poly.block(Vector3(3.4, 0.01, 0.07), Vector3(cos(a) * 4.6, 0.0, sin(a) * 4.6), CREAM, Vector3(0, a * 1.7, 0))
	for k in 14:
		var a := TAU * k / 14.0
		poly.block(Vector3(0.14, 1.1, 0.14), Vector3(cos(a) * 9.9, 0.3, sin(a) * 9.9), WOOD)
		poly.block(Vector3.ONE * 0.28, Vector3(cos(a) * 9.9, 1.0, sin(a) * 9.9), [WARM, Color(0.7, 1.4, 1.9)][k % 2], Vector3(0.6, 0.6, 0), true)
	for k in 9:
		var a := TAU * k / 9.0
		var at := Vector3(cos(a) * (4.0 + 2.6 * (k % 2)), 0.0, sin(a) * (4.0 + 2.6 * (k % 2)))
		_crowd.add_person(Transform3D(Basis(Vector3.UP, root.rotation.y - a), root.transform * at), FLAGS[k % 5], 3)
	poly.block(Vector3(5.0, 3.0, 3.0), Vector3(0, 1.0, -11.4), FLAGS[2])
	poly.block(Vector3(5.8, 0.4, 4.4), Vector3(0, 2.8, -11.0), Color(0.96, 0.97, 1.0))
	poly.block(Vector3(3.4, 1.0, 0.1), Vector3(0, 1.4, -9.88), WARM, Vector3.ZERO, true)
