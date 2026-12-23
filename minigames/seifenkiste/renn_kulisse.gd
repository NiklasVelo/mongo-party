extends Node3D
## Leben neben den Strecken des Seifenkistenrennens, nur Bild: Zuschauer und Wimpel an der Bande, Bögen über der
## Fahrbahn, Schauplätze je Thema (Bauernhof, Skidorf, Baumhäuser, Goldgräberstadt) und Tribünen am Ziel. Alles steht
## außerhalb der Bande oder mindestens 8 m über der Fahrbahn. Verteilt mit fester Saat, auf jedem Rechner gleich.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Track := preload("res://minigames/seifenkiste/track.gd")

const CREAM := Color(0.97, 0.93, 0.84)
const WOOD := Color(0.6, 0.42, 0.27)
const DARK := Color(0.2, 0.19, 0.24)
const WARM := Color(1.9, 1.35, 0.6)
const FLAGS: Array[Color] = [Color(0.92, 0.34, 0.3), Color(0.98, 0.8, 0.34), Color(0.3, 0.62, 0.86), Color(0.45, 0.72, 0.42), CREAM]
const SIGHT := 340.0 # weiter weg wird nichts mehr gezeichnet

var _track: Track
var _crowd: Crowd
var _rng := RandomNumberGenerator.new()
var _spin: Array = [] # [Knoten, Drehung je Sekunde]
var _drift: Array = [] # [Knoten, Grundhöhe, Takt]
var _time := 0.0


func build(track: Track) -> void:
	_track = track
	_rng.seed = 900 + track.layout_index
	_crowd = Crowd.new()
	add_child(_crowd)
	_sides()
	_arches()
	_finish()
	_start()
	match track.theme:
		"winter":
			_places([_chalet, _ski_lift, _ice_castle, _chalet, _giant_snowman, _igloos], 21.0)
		"wald":
			_places([_tree_house, _mushrooms, _cottage, _camp, _tree_house, _mushrooms], 17.0)
		"wueste":
			_places([_saloon, _bones, _mine, _oil_pump, _balanced_rocks, _saloon], 21.0)
			_mesas()
		_:
			_places([_barn, _windmill, _sunflowers, _cows, _balloon, _orchard], 21.0)
	_crowd.set_mood(0.45)


## Eine Kiste ist im Ziel: Tribüne jubelt.
func cheer() -> void:
	_crowd.cheer(3.5, 1)


func _process(delta: float) -> void:
	_time += delta
	for entry: Array in _spin:
		(entry[0] as Node3D).rotation.z += float(entry[1]) * delta
	for entry: Array in _drift:
		(entry[0] as Node3D).position.y = float(entry[1]) + sin(_time * 0.5 + float(entry[2])) * 1.6


func _commit(poly: LowPoly, parent: Node3D = self) -> void:
	poly.commit(parent).visibility_range_end = SIGHT


## Lage neben der Strecke: Meter s, Abstand lat zur Mitte (Vorzeichen = Seite), auf dem Gelände.
func _spot(s: float, lat: float) -> Vector3:
	var i := _track.index_at(s)
	var p := _track.points[i] + _track.normal(i) * lat
	return Vector3(p.x, _track.terrain_height(p), p.y)


## Weit genug von allen Teilen der Strecke entfernt? (Sie schlängelt sich an sich selbst vorbei.)
func _is_free(at: Vector3, gap: float) -> bool:
	var p := Vector2(at.x, at.z)
	return _track.points[_track._nearest_coarse(p)].distance_to(p) > Track.LIMIT + gap


# --- An der Strecke --------------------------------------------------------------------------

func _sides() -> void:
	var s := 30.0
	var part := LowPoly.new(1)
	var done := 0.0
	while s < _track.finish_s - 30.0:
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var i := _track.index_at(s)
		var center := _track.world(i)
		match _rng.randi() % 3:
			0, 1: # Grüppchen mit Fahnen
				for k in _rng.randi_range(3, 7):
					var at := _spot(s + k * 1.15, side * (Track.LIMIT + 2.1 + 0.8 * (k % 2)))
					var aim := center - at
					aim.y = 0
					_crowd.add_person(Transform3D(Basis.looking_at(aim), at), FLAGS[_rng.randi() % 5], 0)
				var pole := _spot(s + 2.0, side * (Track.LIMIT + 3.4))
				part.cone(0.06, 0.05, 3.6, pole, CREAM, 5)
				for k in 3:
					part.block(Vector3(0.5, 0.9 - 0.12 * k, 0.05), pole + Vector3(0.28 + k * 0.48, 3.1 + 0.07 * sin(k * 1.8), 0.1 * sin(k * 1.5)), FLAGS[(int(done) + k) % 4])
			_: # Wimpelkette von Pfosten zu Pfosten
				var last := Vector3.INF
				for k in 5:
					var foot := _spot(s + k * 4.0, side * (Track.LIMIT + 1.9))
					part.cone(0.08, 0.06, 2.6, foot, WOOD, 5)
					var tip := foot + Vector3(0, 2.5, 0)
					if last != Vector3.INF:
						for n in 6:
							var a := last.lerp(tip, n / 6.0) - Vector3(0, sin(n / 6.0 * PI) * 0.5, 0)
							var b := last.lerp(tip, (n + 1) / 6.0) - Vector3(0, sin((n + 1) / 6.0 * PI) * 0.5, 0)
							var c := (a + b) / 2.0 - Vector3(0, 0.55, 0)
							part.tri(a, b, c, FLAGS[n % 5])
							part.tri(b, a, c, FLAGS[n % 5])
					last = tip
		# Pfeiltafeln in den Kurven, Blumen, Steine
		var ahead := _track.index_at(minf(s + 26.0, _track.length - 4.0))
		var bend := _track.tangents[i].angle_to(_track.tangents[ahead])
		if absf(bend) > 0.45:
			_chevrons(part, s + 20.0, bend)
		for k in 7:
			_tuft(part, _spot(s + _rng.randf_range(0, 14), (1.0 if k % 2 else -1.0) * (Track.LIMIT + _rng.randf_range(1.6, 9.0))))
		s += _rng.randf_range(13.0, 21.0)
		done += 1.0
		if done >= 6.0: # neues Stück, damit nur Sichtbares gezeichnet wird
			_commit(part)
			part = LowPoly.new(int(s))
			done = 0.0
	_commit(part)


## Rot-weiße Pfeiltafeln außen in der Kurve.
func _chevrons(poly: LowPoly, s: float, bend: float) -> void:
	for n in 3:
		var i := _track.index_at(s + n * 4.0)
		var center := _track.world(i)
		var best := Vector3.ZERO
		# Außen ist die Seite, die vom weiteren Verlauf wegzeigt
		var ahead := _track.world(_track.index_at(minf(s + n * 4.0 + 20.0, _track.length - 2.0)))
		for side: float in [-1.0, 1.0]:
			var at := _spot(s + n * 4.0, side * (Track.LIMIT + 1.7))
			if best == Vector3.ZERO or at.distance_to(ahead) > best.distance_to(ahead):
				best = at
		var back := _track.world(maxi(0, i - 9)) - best
		back.y = 0
		var basis := Basis.looking_at(-back.normalized())
		poly.box(Vector3(1.9, 1.3, 0.12), Transform3D(basis, best + Vector3(0, 1.6, 0)), Color(0.88, 0.25, 0.22))
		poly.box(Vector3(0.12, 1.2, 0.12), Transform3D(basis, best + Vector3(0, 0.5, 0)), DARK)
		var way := signf((basis.inverse() * (ahead - center)).x)
		for k in 2:
			for up: float in [-1.0, 1.0]:
				poly.box(Vector3(0.62, 0.2, 0.05), Transform3D(basis * Basis(Vector3.BACK, up * way * -0.75), best + basis * Vector3(way * (k * 0.7 - 0.3), 1.6 + up * 0.2, 0.09)), CREAM)


func _tuft(poly: LowPoly, at: Vector3) -> void:
	var kind := _rng.randi() % 3
	match _track.theme:
		"winter":
			poly.rock(Vector3(0.9, 0.4, 0.8) * _rng.randf_range(0.5, 1.2), at, Color(0.95, 0.97, 1.0), 0.15, 7)
		"wueste":
			if kind == 0:
				poly.rock(Vector3(0.6, 0.45, 0.5) * _rng.randf_range(0.5, 1.6), at, Color(0.74, 0.47, 0.32), 0.35, 6)
			else:
				for k in 5:
					poly.cone(0.05, 0.0, 0.7, at, Color(0.72, 0.62, 0.36), 3, Vector3(cos(k * 1.3) * 0.6, 0, sin(k * 1.3) * 0.6))
		"wald":
			if kind == 0:
				poly.cone(0.1, 0.08, 0.4, at, CREAM, 6)
				poly.cone(0.32, 0.05, 0.24, at + Vector3(0, 0.36, 0), Color(0.86, 0.28, 0.22), 8)
			else:
				for k in 6:
					poly.block(Vector3(0.12, 0.04, 0.9), at + Vector3(cos(k * 1.05) * 0.35, 0.35, sin(k * 1.05) * 0.35), Color(0.36, 0.56, 0.26), Vector3(-0.5, -k * 1.05 + PI / 2.0, 0))
		_:
			poly.cone(0.04, 0.03, 0.55, at, Color(0.32, 0.55, 0.24), 3)
			poly.rock(Vector3(0.2, 0.14, 0.2), at + Vector3(0, 0.6, 0), [Color(1, 0.86, 0.34), Color(0.95, 0.42, 0.4), CREAM][kind], 0.0, 6)


# --- Über der Strecke ------------------------------------------------------------------------

func _arches() -> void:
	for n in 4:
		var s := _track.finish_s * (0.2 + 0.2 * n) + 14.0
		# Nie über einer Schanze oder kurz dahinter: Dort fliegen die Kisten
		for jump in _track.jump_s:
			if s > jump - 12.0 and s < jump + 45.0:
				s = jump + 46.0
		var i := _track.index_at(s)
		var root := Node3D.new()
		root.position = _track.world(i)
		root.rotation.y = _track.heading(i)
		add_child(root)
		var poly := LowPoly.new(60 + n)
		var half := Track.LIMIT + 2.6
		match _track.theme:
			"winter": # Tor aus Eis
				for k in 13:
					var a := PI * k / 12.0
					poly.rock(Vector3(1.5, 1.4, 1.7), Vector3(cos(a) * half, sin(a) * 9.4 - 0.4, 0), Color(0.66, 0.86, 0.98).lightened(0.2 * (k % 2)), 0.3, 7)
				for k in 9:
					var a := PI * (k + 2) / 12.0
					poly.cone(0.0, 0.24, 1.2, Vector3(cos(a) * (half - 0.9), sin(a) * 8.4 - 1.3, 0), Color(0.82, 0.94, 1.0), 5)
			"wald": # umgestürzter Riesenbaum
				poly.cone(1.5, 1.2, 24.0, Vector3(-12, 9.4, 0), Color(0.46, 0.33, 0.22), 10, Vector3(0, 0, -PI / 2.0 - 0.04))
				for side: float in [-1.0, 1.0]:
					poly.rock(Vector3(2.3, 5.4, 2.4), Vector3(side * (half + 0.8), 3.4, 0), Color(0.5, 0.5, 0.46), 0.35, 8)
				for k in 9:
					poly.rock(Vector3(1.0, 0.4, 1.1), Vector3(-9.0 + k * 2.2, 10.3, 0.2), Color(0.4, 0.62, 0.3), 0.25, 7)
					for m in 3 + k % 3:
						poly.rock(Vector3(0.16, 0.3, 0.14), Vector3(-8.5 + k * 2.1, 8.0 - m * 0.4, 0.9), Color(0.36, 0.58, 0.28), 0.2, 5)
			"wueste": # Felsbogen
				for k in 12:
					var a := PI * k / 11.0
					poly.rock(Vector3(2.4, 2.1, 2.7), Vector3(cos(a) * (half + 1.0), sin(a) * 11.0 - 0.6, 0), Color(0.82, 0.52, 0.34).lerp(Color(0.9, 0.7, 0.46), float(k % 3) / 3.0), 0.35, 8)
			_: # überdachte Holzbrücke
				for side: float in [-1.0, 1.0]:
					for z: float in [-4.0, 0.0, 4.0]:
						poly.block(Vector3(0.5, 8.6, 0.5), Vector3(side * half, 4.0, z), WOOD.darkened(0.15))
					poly.block(Vector3(0.24, 1.0, 9.0), Vector3(side * half, 7.6, 0), WOOD)
				for z in 9:
					poly.block(Vector3(half * 2.0 + 0.6, 0.24, 0.9), Vector3(0, 8.5, -4.0 + z), WOOD.lightened(0.05 * (z % 2)))
				for side: float in [-1.0, 1.0]:
					poly.block(Vector3(half + 2.2, 0.3, 10.4), Vector3(side * half * 0.52, 10.6, 0), Color(0.78, 0.32, 0.27), Vector3(0, 0, side * -0.42))
				for k in 7:
					poly.block(Vector3(0.5, 0.36, 0.3), Vector3(-6.0 + k * 2.0, 8.1, 5.0), WARM, Vector3.ZERO, true)
		_commit(poly, root)


func _start() -> void:
	var i := _track.index_at(Track.START_S + 4.0)
	var root := Node3D.new()
	root.position = _track.world(i)
	root.rotation.y = _track.heading(i)
	add_child(root)
	var poly := LowPoly.new(80)
	for side: float in [-1.0, 1.0]:
		for k in 5: # Boxenzelte an der Startrampe
			var at := Vector3(side * (Track.LIMIT + 4.2), 0.0, -2.0 + k * 4.4)
			for post: Vector2 in [Vector2(-1.7, -1.8), Vector2(1.7, -1.8), Vector2(-1.7, 1.8), Vector2(1.7, 1.8)]:
				poly.cone(0.07, 0.07, 3.4, at + Vector3(post.x, -0.8, post.y), CREAM, 5)
			poly.cone(2.9, 0.0, 1.3, at + Vector3(0, 2.6, 0), FLAGS[k % 4], 4, Vector3(0, PI / 4.0, 0))
			poly.block(Vector3(1.2, 0.8, 2.2), at + Vector3(0, 0.2, 0), WOOD)
			poly.cone(0.42, 0.42, 0.24, at + Vector3(0.2, 0.62, -0.4), DARK, 9)
			poly.cone(0.42, 0.42, 0.24, at + Vector3(0.1, 0.62, 0.6), DARK, 9)
			for n in 2:
				var person := at + Vector3(-side * 1.2, -0.2, -0.8 + n * 1.5)
				_crowd.add_person(Transform3D(Basis(Vector3.UP, root.rotation.y) * Basis.looking_at(Vector3(-side, 0, 0)), root.transform * person), FLAGS[(k + n) % 5], 2)
	_commit(poly, root)


func _finish() -> void:
	var i := _track.index_at(_track.finish_s)
	var root := Node3D.new()
	root.position = _track.world(i)
	root.rotation.y = _track.heading(i)
	add_child(root)
	var poly := LowPoly.new(81)
	for side: float in [-1.0, 1.0]: # Tribünen
		for row in 4:
			var x := side * (Track.LIMIT + 3.0 + row * 1.0)
			poly.block(Vector3(1.0, 1.4 + row * 0.6, 26.0), Vector3(x, (row * 0.6 - 1.0) / 2.0, 4.0), [FLAGS[0], CREAM][row % 2].darkened(0.1))
			for seat in 28:
				if _rng.randf() < 0.86:
					var at := Vector3(x, 0.2 + row * 0.6, -8.4 + seat * 0.92)
					_crowd.add_person(Transform3D(Basis(Vector3.UP, root.rotation.y) * Basis.looking_at(Vector3(-side, 0, 0)), root.transform * at), FLAGS[_rng.randi() % 5], 1)
		for k in 5:
			var foot := Vector3(side * (Track.LIMIT + 7.2), -0.6, -8.0 + k * 6.0)
			poly.cone(0.12, 0.09, 8.6, foot, CREAM, 6)
			poly.block(Vector3(0.06, 1.1, 1.8), foot + Vector3(0, 7.8, 0.95), FLAGS[k % 4])
	# Karierte Fahnen und Siegerpodest im Auslauf
	for side: float in [-1.0, 1.0]:
		for x in 5:
			for y in 4:
				poly.block(Vector3(0.42, 0.42, 0.06), Vector3(side * (Track.LIMIT + 0.9) + side * (x + 0.5) * 0.42, 6.4 + y * 0.42, 0), CREAM if (x + y) % 2 else DARK)
	_commit(poly, root)


# --- Schauplätze -----------------------------------------------------------------------------

func _places(makers: Array, first_gap: float) -> void:
	var count := makers.size() * 3
	for n in count:
		var s := lerpf(55.0, _track.finish_s - 45.0, (n + 0.5) / count)
		var maker: Callable = makers[n % makers.size()]
		for attempt in 4:
			var side := 1.0 if (n + attempt) % 2 else -1.0
			var at := _spot(s, side * (first_gap + 6.0 * (attempt / 2)))
			if not _is_free(at, first_gap - 9.0):
				continue
			var root := Node3D.new()
			root.position = at
			var aim := _track.world(_track.index_at(s)) - at
			root.rotation.y = atan2(aim.x, aim.z) # +Z schaut zur Strecke
			add_child(root)
			var poly := LowPoly.new(500 + n)
			maker.call(poly, root)
			_commit(poly, root)
			break


func _barn(poly: LowPoly, _root: Node3D) -> void:
	poly.house(Vector3(0, -0.6, 0), Vector3(8, 5, 10), Color(0.8, 0.3, 0.26), Color(0.4, 0.34, 0.36))
	poly.block(Vector3(3.2, 3.4, 0.14), Vector3(0, 1.3, 5.08), CREAM)
	for turn: float in [-0.8, 0.8]:
		poly.block(Vector3(0.24, 4.2, 0.2), Vector3(0, 1.3, 5.1), Color(0.8, 0.3, 0.26), Vector3(0, 0, turn))
	poly.cone(1.9, 1.9, 9.0, Vector3(7.4, -0.8, -1.5), Color(0.86, 0.88, 0.9), 12)
	poly.rock(Vector3(1.9, 1.5, 1.9), Vector3(7.4, 8.2, -1.5), Color(0.7, 0.32, 0.28), 0.0, 12)
	for k in 5:
		poly.cone(0.85, 0.85, 1.5, Vector3(-6.4 + (k % 3) * 1.8, 0.7 + (k / 3) * 1.5, 3.6), Color(0.94, 0.78, 0.4), 10, Vector3(PI / 2.0, 0, 0))
	poly.fence(Vector3(-10, -0.3, 8), Vector3(10, -0.3, 8), CREAM, 1.0)


func _windmill(poly: LowPoly, root: Node3D) -> void:
	poly.cone(2.9, 1.9, 9.0, Vector3(0, -1, 0), CREAM, 9)
	poly.cone(2.3, 0.2, 2.2, Vector3(0, 8.0, 0), Color(0.76, 0.34, 0.28), 9)
	poly.block(Vector3(1.3, 2.2, 0.3), Vector3(0, 0.9, 2.7), WOOD)
	poly.block(Vector3(0.8, 0.9, 0.2), Vector3(0, 4.6, 2.32), WARM, Vector3.ZERO, true)
	poly.cone(3.6, 3.6, 0.2, Vector3(0, 2.8, 0), WOOD, 12)
	var hub := Node3D.new()
	hub.position = Vector3(0, 7.7, 2.6)
	root.add_child(hub)
	var sails := LowPoly.new(3)
	for k in 4:
		var turn := PI / 2.0 * k
		var out := Vector3(cos(turn), sin(turn), 0)
		sails.block(Vector3(5.6, 0.2, 0.16), out * 2.9, WOOD, Vector3(0, 0, turn))
		sails.block(Vector3(4.2, 1.1, 0.06), out * 3.4 + Vector3(-out.y, out.x, 0) * 0.62, CREAM if k % 2 else FLAGS[0], Vector3(0, 0, turn))
	sails.cone(0.4, 0.4, 0.5, Vector3(0, 0, -0.2), DARK, 8, Vector3(PI / 2.0, 0, 0))
	_commit(sails, hub)
	_spin.append([hub, 0.7])


func _sunflowers(poly: LowPoly, _root: Node3D) -> void:
	for x in 9:
		for z in 5:
			var at := Vector3(-8.0 + x * 2.0 + poly.rng.randf_range(-0.4, 0.4), -0.6, 3.0 - z * 2.0)
			var tall := poly.rng.randf_range(2.2, 3.0)
			poly.cone(0.07, 0.05, tall, at, Color(0.36, 0.58, 0.26), 4)
			poly.block(Vector3(0.9, 0.05, 0.36), at + Vector3(0.3, tall * 0.5, 0), Color(0.36, 0.58, 0.26), Vector3(0, x, 0.4))
			poly.cone(0.62, 0.55, 0.1, at + Vector3(0, tall, 0), Color(1.0, 0.8, 0.22), 9, Vector3(PI / 2.0 - 0.25, 0, 0))
			poly.cone(0.3, 0.26, 0.18, at + Vector3(0, tall, 0), Color(0.42, 0.27, 0.16), 8, Vector3(PI / 2.0 - 0.25, 0, 0))


func _cows(poly: LowPoly, _root: Node3D) -> void:
	for n in 5:
		var at := Vector3(-7.0 + n * 3.5, 0.6, 1.0 - 3.0 * (n % 2))
		var turn := Basis(Vector3.UP, n * 1.4)
		var coat := CREAM if n % 2 else Color(0.62, 0.4, 0.27)
		var spot := Color(0.24, 0.22, 0.24) if n % 2 else CREAM
		poly.box(Vector3(1.0, 1.0, 2.1), Transform3D(turn, at + Vector3(0, 0.5, 0)), coat)
		poly.box(Vector3(1.04, 0.5, 0.7), Transform3D(turn, at + turn * Vector3(0, 0.6, 0.35)), spot)
		poly.box(Vector3(0.6, 0.62, 0.8), Transform3D(turn, at + turn * Vector3(0, 1.05, -1.3)), coat)
		poly.box(Vector3(0.5, 0.3, 0.2), Transform3D(turn, at + turn * Vector3(0, 0.92, -1.72)), Color(0.95, 0.7, 0.66))
		for leg in 4:
			poly.box(Vector3(0.24, 0.9, 0.24), Transform3D(turn, at + turn * Vector3(0.34 if leg % 2 else -0.34, -0.3, 0.8 if leg / 2 else -0.8)), coat.darkened(0.15))
	poly.fence(Vector3(-10, -0.3, 5), Vector3(10, -0.3, 5), WOOD.lightened(0.2), 1.2)
	poly.tree(Vector3(-9, -0.6, -4), 7.5, Color(0.42, 0.66, 0.32))


func _balloon(poly: LowPoly, root: Node3D) -> void:
	var fly := Node3D.new()
	var up := 19.0 + poly.rng.randf() * 9.0
	root.add_child(fly)
	var ball := LowPoly.new(4)
	for k in 14: # Bahnen der Hülle
		var a0 := TAU * k / 14.0
		var a1 := TAU * (k + 1) / 14.0
		var tint := FLAGS[(k / 2) % 4] if k % 2 else CREAM
		for r in 7:
			var t0 := PI * r / 7.0
			var t1 := PI * (r + 1) / 7.0
			var ring := func(a: float, t: float) -> Vector3:
				var wide := sin(t) * 4.4 * (1.0 if t < PI / 2.0 else 0.86 + 0.14 * sin(t))
				return Vector3(cos(a) * wide, 5.0 + cos(t) * 5.0, sin(a) * wide)
			ball.quad(ring.call(a0, t0), ring.call(a1, t0), ring.call(a1, t1), ring.call(a0, t1), tint)
	ball.block(Vector3(1.7, 1.2, 1.7), Vector3(0, -3.4, 0), WOOD)
	for k in 4:
		ball.block(Vector3(0.06, 3.0, 0.06), Vector3(0.75 if k % 2 else -0.75, -1.5, 0.75 if k / 2 else -0.75), DARK)
	ball.block(Vector3(0.4, 0.7, 0.4), Vector3(0, -1.6, 0), WARM, Vector3.ZERO, true)
	ball.commit(fly, false)
	_drift.append([fly, up, up])
	poly.tree(Vector3(3, -0.6, -2), 6.0, Color(0.42, 0.66, 0.32))


func _orchard(poly: LowPoly, _root: Node3D) -> void:
	for n in 6:
		var at := Vector3(-7.5 + (n % 3) * 7.0, -0.6, 2.0 - (n / 3) * 6.0)
		poly.tree(at, 5.4, Color(0.46, 0.7, 0.34))
		for k in 7:
			poly.rock(Vector3.ONE * 0.2, at + Vector3(cos(k * 2.4) * 1.4, 3.6 + 0.24 * (k % 4), sin(k * 2.4) * 1.4), Color(0.92, 0.26, 0.22), 0.0, 6)
	poly.house(Vector3(0, -0.6, -10), Vector3(5, 3, 6), CREAM, Color(0.76, 0.36, 0.28), true)


func _chalet(poly: LowPoly, _root: Node3D) -> void:
	poly.block(Vector3(9.0, 2.6, 7.0), Vector3(0, 0.6, 0), Color(0.72, 0.7, 0.72))
	poly.block(Vector3(9.6, 3.0, 7.6), Vector3(0, 3.4, 0), WOOD)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(6.6, 0.4, 9.6), Vector3(side * 2.8, 6.4, 0), WOOD.darkened(0.3), Vector3(0, 0, side * -0.55))
		poly.block(Vector3(6.6, 0.6, 9.8), Vector3(side * 2.9, 6.85, 0), Color(0.97, 0.98, 1.0), Vector3(0, 0, side * -0.55))
	poly.tri(Vector3(-4.8, 4.8, 3.8), Vector3(0, 7.6, 3.8), Vector3(4.8, 4.8, 3.8), WOOD.lightened(0.08))
	for k in 3:
		poly.block(Vector3(1.4, 1.3, 0.14), Vector3(-3.0 + k * 3.0, 3.6, 3.84), WARM, Vector3.ZERO, true)
		poly.block(Vector3(1.8, 0.4, 0.4), Vector3(-3.0 + k * 3.0, 2.7, 4.0), FLAGS[k])
	poly.block(Vector3(10.0, 0.24, 1.4), Vector3(0, 2.0, 4.5), WOOD)
	poly.block(Vector3(1.1, 2.6, 1.1), Vector3(2.6, 7.6, -1.6), Color(0.66, 0.62, 0.64))
	for n in 4:
		poly.rock(Vector3(0.7, 0.6, 0.7), Vector3(2.6 + n * 0.5, 9.6 + n * 1.0, -1.6), Color(0.94, 0.94, 0.98), 0.1, 7)
	for n in 4:
		poly.pine(Vector3(-8.0 + n * 5.2, -0.6, -6.0), 6.5, Color(0.2, 0.4, 0.36))


## Skilift: Stützen quer zum Hang, daran Gondeln.
func _ski_lift(poly: LowPoly, _root: Node3D) -> void:
	for n in 3:
		var at := Vector3(0, -2.0, -n * 16.0)
		poly.cone(0.5, 0.36, 15.0, at, Color(0.55, 0.6, 0.7), 8)
		poly.block(Vector3(6.4, 0.5, 0.5), at + Vector3(0, 14.6, 0), Color(0.55, 0.6, 0.7))
	for side: float in [-3.0, 3.0]:
		poly.block(Vector3(0.09, 0.09, 40.0), Vector3(side, 13.0, -14.0), DARK)
		for n in 3:
			var at := Vector3(side, 10.8, -3.0 - n * 12.0 - 3.0 * float(side > 0.0))
			poly.block(Vector3(0.12, 1.6, 0.12), at + Vector3(0, 1.4, 0), DARK)
			poly.block(Vector3(2.0, 2.0, 2.6), at + Vector3(0, -0.2, 0), FLAGS[n])
			poly.block(Vector3(2.06, 0.9, 2.66), at + Vector3(0, 0.1, 0), Color(0.4, 0.58, 0.72))


func _ice_castle(poly: LowPoly, _root: Node3D) -> void:
	var ice := Color(0.66, 0.86, 0.98)
	for n in 5:
		var at := Vector3(-6.0 + n * 3.0, -0.8, -absf(n - 2) * 1.2)
		var tall := 9.5 - absf(n - 2) * 2.2
		poly.cone(1.5, 1.25, tall, at, ice.lightened(0.12 * (n % 2)), 8)
		poly.cone(1.7, 0.0, 3.2, at + Vector3(0, tall, 0), Color(0.44, 0.62, 0.92), 8)
		poly.block(Vector3(0.6, 1.1, 0.2), at + Vector3(0, tall * 0.62, 1.32), Color(0.7, 1.5, 2.0), Vector3.ZERO, true)
	poly.block(Vector3(11.0, 4.0, 1.4), Vector3(0, 1.2, 0.3), ice)
	poly.block(Vector3(2.2, 2.8, 0.3), Vector3(0, 0.7, 1.1), Color(0.3, 0.45, 0.7))


func _giant_snowman(poly: LowPoly, _root: Node3D) -> void:
	var snow := Color(0.97, 0.98, 1.0)
	for part: Array in [[3.4, 2.2], [2.5, 6.6], [1.8, 10.0]]:
		poly.rock(Vector3.ONE * float(part[0]), Vector3(0, part[1], 0), snow, 0.02, 14)
	poly.cone(0.4, 0.0, 2.4, Vector3(0, 10.0, 1.6), Color(1.0, 0.55, 0.2), 7, Vector3(PI / 2.0, 0, 0))
	for side: float in [-1.0, 1.0]:
		poly.rock(Vector3.ONE * 0.28, Vector3(side * 0.7, 10.6, 1.6), DARK, 0.0, 7)
		poly.block(Vector3(4.6, 0.3, 0.3), Vector3(side * 4.2, 7.6, 0), WOOD, Vector3(0, 0, side * 0.45))
	poly.cone(2.0, 2.0, 0.7, Vector3(0, 8.2, 0), FLAGS[0], 14)
	poly.block(Vector3(0.9, 2.6, 0.4), Vector3(1.0, 7.0, 2.1), FLAGS[0], Vector3(0.1, 0, 0.12))
	poly.cone(2.0, 2.0, 0.25, Vector3(0, 11.3, 0), DARK, 12)
	poly.cone(1.3, 1.2, 1.9, Vector3(0, 11.4, 0), DARK, 12)
	for k in 3:
		poly.rock(Vector3.ONE * 0.26, Vector3(0, 5.6 + k * 0.9, 2.45), DARK, 0.0, 7)


func _igloos(poly: LowPoly, _root: Node3D) -> void:
	for n in 3:
		var at := Vector3(-6.0 + n * 6.0, -0.6, -2.0 * (n % 2))
		for ring in 4:
			poly.cone(2.4 * cos(ring * 0.36), 2.4 * cos((ring + 1) * 0.36), 0.62, at + Vector3(0, ring * 0.62, 0), Color(0.93, 0.96, 1.0).darkened(0.05 * (ring % 2)), 12)
		poly.block(Vector3(1.6, 1.5, 1.3), at + Vector3(0, 0.75, 2.5), Color(0.9, 0.94, 1.0))
		poly.block(Vector3(1.0, 1.1, 0.1), at + Vector3(0, 0.6, 3.16), WARM, Vector3.ZERO, true)
	for n in 3:
		poly.pine(Vector3(-8.0 + n * 7.5, -0.6, -6.5), 7.0, Color(0.2, 0.4, 0.36))


func _tree_house(poly: LowPoly, _root: Node3D) -> void:
	poly.cone(1.5, 1.1, 13.0, Vector3(0, -1, 0), Color(0.44, 0.32, 0.22), 9)
	for k in 5:
		poly.rock(Vector3(4.2, 3.0, 4.0), Vector3(cos(k * 1.3) * 3.0, 12.4 + (k % 2) * 1.8, sin(k * 1.3) * 3.0), Color(0.34, 0.54, 0.26).lightened(0.05 * k), 0.2, 9)
	poly.cone(3.6, 3.6, 0.35, Vector3(0, 5.6, 0), WOOD, 12)
	poly.block(Vector3(3.8, 2.8, 3.4), Vector3(0, 7.3, 0.5), WOOD.lightened(0.1))
	poly.cone(3.4, 0.2, 1.9, Vector3(0, 8.7, 0.5), Color(0.66, 0.34, 0.26), 4, Vector3(0, PI / 4.0, 0))
	poly.block(Vector3(1.0, 1.0, 0.12), Vector3(-0.9, 7.6, 2.24), WARM, Vector3.ZERO, true)
	poly.block(Vector3(0.9, 1.9, 0.12), Vector3(0.9, 6.9, 2.24), WOOD.darkened(0.3))
	for k in 10:
		poly.block(Vector3(1.0, 0.12, 0.14), Vector3(2.4, 0.2 + k * 0.55, 2.8), WOOD)
	for k in 9: # Laternen am Rand
		var a := TAU * k / 9.0
		poly.block(Vector3(0.1, 0.9, 0.1), Vector3(cos(a) * 3.4, 6.3, sin(a) * 3.4), WOOD.darkened(0.2))
		if k % 3 == 0:
			poly.block(Vector3.ONE * 0.3, Vector3(cos(a) * 3.4, 6.95, sin(a) * 3.4), WARM, Vector3.ZERO, true)


func _mushrooms(poly: LowPoly, _root: Node3D) -> void:
	for n in 6:
		var size: float = [3.4, 2.0, 1.4, 2.4, 1.1, 1.7][n]
		var at := Vector3([0.0, 4.6, -3.8, -7.0, 2.6, 7.6][n], -0.6, [-2.0, 0.6, 1.8, -2.4, 2.8, -3.0][n])
		var cap: Color = [Color(0.88, 0.28, 0.24), Color(0.9, 0.56, 0.26), Color(0.62, 0.42, 0.78)][n % 3]
		poly.cone(size * 0.4, size * 0.3, size * 1.7, at, CREAM, 9)
		poly.cone(size * 1.25, size * 0.75, size * 0.5, at + Vector3(0, size * 1.6, 0), cap, 12)
		poly.cone(size * 0.75, size * 0.1, size * 0.42, at + Vector3(0, size * 2.1, 0), cap.lightened(0.06), 12)
		for k in 7:
			var a := k * 0.9
			poly.rock(Vector3(0.18, 0.1, 0.18) * size, at + Vector3(cos(a) * size * 0.95, size * 1.93, sin(a) * size * 0.95), CREAM, 0.0, 7)
		if n % 2 == 0:
			poly.block(Vector3(0.24, 0.34, 0.1) * size, at + Vector3(0, size * 0.75, size * 0.36), WARM, Vector3.ZERO, true)


func _cottage(poly: LowPoly, _root: Node3D) -> void:
	poly.house(Vector3(0, -0.6, 0), Vector3(6, 3.4, 7), CREAM, Color(0.46, 0.56, 0.32), true)
	for k in 6:
		poly.bush(Vector3(-5.0 + k * 2.0, -0.4, 5.2), 0.7, Color(0.36, 0.58, 0.28))
	poly.cone(1.1, 1.1, 1.0, Vector3(6.4, -0.5, 2.0), Color(0.6, 0.6, 0.58), 10)
	for side: float in [-0.9, 0.9]:
		poly.block(Vector3(0.18, 2.4, 0.18), Vector3(6.4 + side, 1.4, 2.0), WOOD)
	poly.cone(1.7, 0.0, 0.9, Vector3(6.4, 2.6, 2.0), Color(0.66, 0.34, 0.26), 4, Vector3(0, PI / 4.0, 0))


func _camp(poly: LowPoly, _root: Node3D) -> void:
	for n in 3:
		var at := Vector3(-5.5 + n * 5.5, -0.5, -1.5 * (n % 2))
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(2.9, 0.1, 3.8), at + Vector3(side * 1.05, 1.15, 0), FLAGS[n], Vector3(0, 0, side * -0.95))
		poly.tri(at + Vector3(-1.9, 0, 1.8), at + Vector3(0, 2.4, 1.8), at + Vector3(1.9, 0, 1.8), WARM * 0.7, true)
	for k in 4:
		poly.block(Vector3(0.34, 1.3 - k * 0.2, 0.34), Vector3(cos(k * 1.6) * 0.25, 0.2, 4.4 + sin(k * 1.6) * 0.25), Color(2.0, 0.9 + 0.2 * k, 0.25), Vector3(0.15, k, 0.2), true)
	for k in 6:
		poly.rock(Vector3(0.35, 0.25, 0.35), Vector3(cos(k * 1.05) * 0.9, -0.4, 4.4 + sin(k * 1.05) * 0.9), Color(0.55, 0.55, 0.54), 0.2, 6)


func _saloon(poly: LowPoly, _root: Node3D) -> void:
	for n in 3:
		var at := Vector3(-8.0 + n * 8.0, -0.6, 0)
		var tint: Color = [Color(0.76, 0.46, 0.34), Color(0.5, 0.64, 0.66), Color(0.86, 0.72, 0.46)][n]
		poly.block(Vector3(6.8, 4.4, 6.0), at + Vector3(0, 2.2, -1.0), tint.darkened(0.12))
		poly.block(Vector3(7.2, 6.4 + n % 2, 0.4), at + Vector3(0, 3.2 + (n % 2) * 0.5, 2.1), tint)
		poly.block(Vector3(5.0, 1.1, 0.2), at + Vector3(0, 5.3, 2.4), CREAM)
		for k in 3:
			poly.block(Vector3(1.1, 0.24, 0.24), at + Vector3(-1.5 + k * 1.5, 5.3, 2.5), DARK)
		poly.block(Vector3(7.2, 0.2, 2.4), at + Vector3(0, 3.5, 3.4), WOOD, Vector3(0.16, 0, 0))
		for x: float in [-3.2, 0.0, 3.2]:
			poly.block(Vector3(0.24, 3.4, 0.24), at + Vector3(x, 1.7, 4.4), WOOD)
		poly.block(Vector3(1.6, 2.2, 0.14), at + Vector3(0, 1.3, 2.36), WOOD.darkened(0.3))
		for x: float in [-2.2, 2.2]:
			poly.block(Vector3(1.2, 1.2, 0.14), at + Vector3(x, 1.8, 2.36), WARM, Vector3.ZERO, true)


## Riesiges Gerippe im Sand.
func _bones(poly: LowPoly, _root: Node3D) -> void:
	for k in 9:
		var x := -8.0 + k * 1.8
		var tall := 3.6 * sin((k + 1.5) / 10.5 * PI)
		poly.rock(Vector3(0.6, 0.45, 0.45), Vector3(x, tall + 0.6, 0), CREAM, 0.15, 7)
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.26, tall * 0.8, 0.26), Vector3(x, tall * 0.62, side * tall * 0.36), CREAM, Vector3(side * 0.5, 0, 0))
			poly.block(Vector3(0.22, tall * 0.55, 0.22), Vector3(x, tall * 0.05, side * tall * 0.42), CREAM.darkened(0.06), Vector3(side * -0.45, 0, 0))
	poly.rock(Vector3(2.3, 1.7, 1.6), Vector3(10.2, 1.8, 0), CREAM, 0.08, 9)
	poly.block(Vector3(2.6, 0.5, 1.7), Vector3(11.2, 0.4, 0), CREAM.darkened(0.05), Vector3(0, 0, -0.12))
	for side: float in [-1.0, 1.0]:
		poly.rock(Vector3(0.5, 0.5, 0.2), Vector3(10.6, 2.3, side * 1.4), DARK, 0.0, 7)
		poly.cone(0.34, 0.0, 2.2, Vector3(9.4, 2.8, side * 1.0), CREAM.darkened(0.1), 6, Vector3(side * 0.6, 0, 0.7))


func _mine(poly: LowPoly, _root: Node3D) -> void:
	for k in 7:
		poly.rock(Vector3(4.4, 4.6, 3.6), Vector3(-9.0 + k * 3.0, 1.4 + 1.6 * sin(k), -3.0), Color(0.8, 0.5, 0.33).lightened(0.04 * (k % 3)), 0.3, 8)
	poly.block(Vector3(3.6, 3.8, 1.2), Vector3(0, 1.4, 0.9), Color(0.12, 0.09, 0.1))
	for x: float in [-2.0, 2.0]:
		poly.block(Vector3(0.5, 4.4, 0.6), Vector3(x, 1.6, 1.6), WOOD)
	poly.block(Vector3(5.2, 0.6, 0.7), Vector3(0, 3.9, 1.6), WOOD)
	poly.block(Vector3(0.4, 0.5, 0.4), Vector3(0, 3.2, 1.7), WARM, Vector3.ZERO, true)
	for k in 6:
		poly.block(Vector3(2.4, 0.12, 0.3), Vector3(0, -0.36, 2.2 + k * 1.1), WOOD.darkened(0.2))
	for x: float in [-0.7, 0.7]:
		poly.block(Vector3(0.12, 0.14, 7.0), Vector3(x, -0.24, 5.0), Color(0.5, 0.52, 0.58))
	poly.block(Vector3(1.9, 1.2, 2.4), Vector3(0, 0.7, 5.6), Color(0.42, 0.44, 0.52))
	for k in 9:
		poly.rock(Vector3.ONE * 0.4, Vector3(-0.6 + (k % 3) * 0.6, 1.4 + 0.1 * (k % 2), 4.9 + (k / 3) * 0.7), Color(1.3, 0.95, 0.3), 0.3, 6)


func _oil_pump(poly: LowPoly, root: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.4, 6.4, 0.4), Vector3(side * 0.9, 2.4, 0.9), Color(0.5, 0.34, 0.28), Vector3(-0.2, 0, side * 0.12))
		poly.block(Vector3(0.4, 6.4, 0.4), Vector3(side * 0.9, 2.4, -0.9), Color(0.5, 0.34, 0.28), Vector3(0.2, 0, side * 0.12))
	poly.block(Vector3(3.4, 1.0, 3.0), Vector3(-3.6, 0, 0), Color(0.62, 0.56, 0.52))
	poly.cone(1.5, 1.5, 3.6, Vector3(6.4, -0.6, -2.0), Color(0.72, 0.42, 0.32), 12)
	poly.cone(1.6, 0.2, 0.9, Vector3(6.4, 3.0, -2.0), Color(0.6, 0.36, 0.28), 12)
	var beam := Node3D.new()
	beam.position = Vector3(0, 5.6, 0)
	root.add_child(beam)
	var arm := LowPoly.new(5)
	arm.block(Vector3(8.6, 0.7, 0.6), Vector3.ZERO, FLAGS[0])
	arm.block(Vector3(1.1, 2.0, 0.8), Vector3(4.4, -0.3, 0), FLAGS[0])
	arm.block(Vector3(1.4, 1.4, 1.4), Vector3(-4.0, -0.5, 0), DARK)
	_commit(arm, beam)
	var swing := beam.create_tween().set_loops()
	swing.tween_property(beam, "rotation:z", 0.24, 1.6).set_trans(Tween.TRANS_SINE)
	swing.tween_property(beam, "rotation:z", -0.24, 1.6).set_trans(Tween.TRANS_SINE)


func _balanced_rocks(poly: LowPoly, _root: Node3D) -> void:
	for n in 3:
		var x := -6.5 + n * 6.5
		var y := -1.0
		for k in 4 + n % 2:
			var wide := 2.5 - k * 0.42 + 0.7 * (k % 2)
			poly.rock(Vector3(wide, 1.3, wide), Vector3(x + 0.3 * sin(k * 2.0 + n), y + 1.0, -n % 2 * 2.0), Color(0.84, 0.53, 0.35).lerp(Color(0.94, 0.76, 0.52), 0.5 * (k % 2)), 0.2, 9)
			y += 2.0


## Tafelberge am Horizont der Wüste.
func _mesas() -> void:
	var poly := LowPoly.new(700)
	for n in 16:
		var a := TAU * n / 16.0
		var i := _track.count() / 2
		var middle := _track.world(i)
		var at := middle + Vector3(cos(a) * _rng.randf_range(330, 420), -40.0, sin(a) * _rng.randf_range(560, 660))
		var y := 0.0
		for k in 4:
			var wide := _rng.randf_range(38, 52) - k * 6.0
			poly.cone(wide, wide * 0.9, 26.0, at + Vector3(0, y, 0), Color(0.82, 0.5, 0.34).lerp(Color(0.95, 0.76, 0.54), 0.5 * (k % 2)), 9, Vector3(0, n + k * 0.1, 0))
			y += 26.0
	poly.commit(self, false)
