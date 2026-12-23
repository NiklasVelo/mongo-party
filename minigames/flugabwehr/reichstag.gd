extends Node3D
## Ausgebrannter Reichstag im Maßstab 1:1 (137 x 104 m, Hauptgesims 27 m, Ecktürme 40 m, Kuppelgerippe bis 75 m).
## Ursprung = Mitte des Gebäudes am Boden, Süden (+Z) zeigt zum Flakgelände. Jede Front wird achsweise gebaut:
## Quaderwerk, Hauptgeschoss mit Halbsäulen und Fenstergiebeln, Obergeschoss, Gesims, Balustrade. Dazu Breschen mit
## Blick in die Säle, zugemauerte Fenster, Einschüsse und Ruß. Feste Saat, nur Optik, ohne Hoheitszeichen.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const HX := 52.0
const HZ := 68.5
const FLOORS: Array[float] = [7.0, 12.5, 7.5]
const TOP := 27.0
const SAND := Color(0.5, 0.45, 0.38)
const LIGHT := Color(0.56, 0.51, 0.43)
const SOOT := Color(0.17, 0.155, 0.15)
const CHAR := Color(0.07, 0.062, 0.058)
const BRICK := Color(0.36, 0.22, 0.17)
const STEEL := Color(0.16, 0.13, 0.12)
## Heller und rostiger, damit das Gerippe vor dem Nachthimmel zu sehen ist
const DOME_STEEL := Color(0.4, 0.27, 0.2)
const COPPER := Color(0.2, 0.29, 0.25)
const GLOW := Color(0.95, 0.36, 0.08)
## Breschen je Front (Süd, Ost, Nord, West): Achse -> erstes fehlendes Geschoss
const BREACHES: Array[Dictionary] = [{ 1: 1, 2: 2, 7: 2 }, { 3: 1, 4: 1, 9: 2 }, { 5: 1 }, { 2: 2, 10: 1 }]

var _rng := RandomNumberGenerator.new()
var _poly: LowPoly
var _at := Transform3D.IDENTITY


func build() -> void:
	_rng.seed = 1894
	for side in 4:
		_poly = LowPoly.new(900 + side)
		_front(side)
		_portico(side)
		_at = Transform3D.IDENTITY
		_poly.commit(self)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_poly = LowPoly.new(910)
			_tower(Vector3(sx * (HX - 7.0), 0, sz * (HZ - 7.0)), sx * sz > 0.0)
			_at = Transform3D.IDENTITY
			_poly.commit(self)
	_poly = LowPoly.new(920)
	_dome()
	_roof()
	_poly.commit(self)
	# Widerschein des Brandes im Plenarsaal, von innen an die Rippen
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.45, 0.16)
	fire.light_energy = 6.0
	fire.omni_range = 48.0
	fire.position = Vector3(0, 40, 0)
	add_child(fire)
	_poly = LowPoly.new(930)
	_surroundings()
	_poly.commit(self)


func _side(side: int, away: float) -> Transform3D:
	var turn := Basis(Vector3.UP, side * PI / 2.0)
	return Transform3D(turn, turn * Vector3(0, 0, away))


# --- Fronten -----------------------------------------------------------------------------------

func _front(side: int) -> void:
	var long := side % 2 == 1
	var width := (HZ if long else HX) * 2.0 - 32.0
	var bays := 13 if long else 9
	var w := width / bays
	_at = _side(side, HX if long else HZ)
	for i in bays:
		var x := (i + 0.5) * w - width / 2.0
		var gone: int = BREACHES[side].get(i, 3)
		if gone > 0:
			_ground_floor(x, w)
		if gone > 1:
			_main_floor(x, w, i)
		if gone > 2:
			_upper_floor(x, w)
			_crown(x, w, i)
		_hall(x, w, gone)
		if gone < 3:
			_breach(x, w, gone)
		_scars(x, w, gone)


func _stone(dirt := 0.0) -> Color:
	return SAND.lerp(SOOT, clampf(dirt + _rng.randf_range(0.08, 0.36), 0.0, 0.9))


## Sockelgeschoss: Bossenquader, Segmentbogen mit Schlussstein, vergittert oder zugemauert.
func _ground_floor(x: float, w: float) -> void:
	for s: float in [-1.0, 1.0]:
		_box(Vector3(w * 0.3, 7.0, 1.2), Vector3(x + s * w * 0.35, 3.5, -0.2), _stone(0.15))
		for k in 6:
			var shift := 0.14 if k % 2 else -0.14
			_box(Vector3(w * 0.27 + shift, 0.98, 0.32), Vector3(x + s * (w * 0.355 - shift * 0.5), 0.75 + k * 1.1, 0.5), _stone())
	_box(Vector3(w * 0.42, 1.7, 1.0), Vector3(x, 0.85, -0.2), _stone(0.2))
	_box(Vector3(w * 0.42, 1.2, 1.0), Vector3(x, 6.4, -0.2), _stone(0.2))
	for k in 5: # Keilsteine
		var a := (k - 2) * 0.3
		_box(Vector3(0.62, 1.15 if k != 2 else 1.5, 0.45), Vector3(x + sin(a) * 2.6, 3.25 + cos(a) * 2.7, 0.45), LIGHT.lerp(SOOT, 0.25), Vector3(0, 0, -a))
	_box(Vector3(w * 0.46, 0.26, 0.5), Vector3(x, 1.75, 0.5), LIGHT.lerp(SOOT, 0.2))
	if _rng.randf() < 0.4:
		_bricked(x, 1.8, w * 0.4, 3.9)
	else:
		for k in 5:
			if _rng.randf() < 0.8:
				_box(Vector3(0.07, 3.8, 0.07), Vector3(x + (k - 2) * 0.55, 3.7, 0.2), STEEL, Vector3(0, 0, _rng.randf_range(-0.05, 0.05)))
	_box(Vector3(w, 0.5, 0.9), Vector3(x, 7.0, 0.35), LIGHT.lerp(SOOT, 0.2))


## Hauptgeschoss: Halbsäule am linken Rand der Achse, Fenster mit Pilastern, Giebel und Balustrade, darüber Mezzanin.
func _main_floor(x: float, w: float, i: int) -> void:
	var y := 7.0
	for s: float in [-1.0, 1.0]:
		_box(Vector3(w * 0.29, 12.5, 1.0), Vector3(x + s * w * 0.355, y + 6.25, -0.2), _stone())
		_box(Vector3(0.42, 5.6, 0.45), Vector3(x + s * w * 0.235, y + 4.5, 0.55), LIGHT.lerp(SOOT, 0.2)) # Fensterpilaster
		_box(Vector3(0.6, 0.35, 0.55), Vector3(x + s * w * 0.235, y + 7.4, 0.58), LIGHT.lerp(SOOT, 0.12))
	_box(Vector3(w * 0.42, 1.7, 0.7), Vector3(x, y + 0.85, -0.25), _stone())
	for k in 6: # Baluster unter dem Fenster
		if _rng.randf() < 0.8:
			_cone(0.15, 0.1, 1.0, Vector3(x + (k - 2.5) * 0.52, y + 0.45, 0.5), LIGHT.lerp(SOOT, 0.25), 6)
	_box(Vector3(w * 0.46, 0.24, 0.5), Vector3(x, y + 1.55, 0.5), LIGHT.lerp(SOOT, 0.2))
	_box(Vector3(w * 0.42, 1.3, 1.0), Vector3(x, y + 8.2, -0.2), _stone(0.1))
	_box(Vector3(w * 0.58, 0.4, 0.75), Vector3(x, y + 7.75, 0.6), LIGHT.lerp(SOOT, 0.15))
	if i % 2 == 0:
		_pediment(Vector3(x, y + 7.95, 0.6), w * 0.6, 1.25, 0.6)
	else: # Segmentgiebel
		for k in 5:
			var a := (k - 2) * 0.27
			_box(Vector3(w * 0.14, 0.3, 0.65), Vector3(x + sin(a) * w * 0.52, y + 4.75 + cos(a) * w * 0.52, 0.6), LIGHT.lerp(SOOT, 0.2), Vector3(0, 0, -a))
	# Mezzaninfenster
	_box(Vector3(w * 0.42, 1.0, 1.0), Vector3(x, y + 12.0, -0.2), _stone())
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.24, 2.0, 0.3), Vector3(x + s * w * 0.21, y + 10.4, 0.4), LIGHT.lerp(SOOT, 0.25))
	_box(Vector3(w * 0.46, 0.22, 0.4), Vector3(x, y + 9.35, 0.42), LIGHT.lerp(SOOT, 0.25))
	_window(x, y + 1.7, w * 0.42, 5.8)
	_column(Vector3(x - w / 2.0, y, 0.55), 0.72, 12.2, 10)
	_box(Vector3(w, 0.55, 1.1), Vector3(x, y + 12.45, 0.4), LIGHT.lerp(SOOT, 0.18))


func _upper_floor(x: float, w: float) -> void:
	var y := 19.5
	for s: float in [-1.0, 1.0]:
		_box(Vector3(w * 0.3, 7.5, 1.0), Vector3(x + s * w * 0.35, y + 3.75, -0.2), _stone(0.1))
		_box(Vector3(w * 0.11, 5.4, 0.3), Vector3(x + s * w * 0.43, y + 3.2, 0.42), LIGHT.lerp(SOOT, 0.3))
		_box(Vector3(0.3, 3.7, 0.35), Vector3(x + s * w * 0.21, y + 3.1, 0.42), LIGHT.lerp(SOOT, 0.25))
	_box(Vector3(w * 0.42, 1.3, 1.0), Vector3(x, y + 0.65, -0.2), _stone(0.1))
	_box(Vector3(w * 0.42, 2.5, 1.0), Vector3(x, y + 6.25, -0.2), _stone(0.1))
	_box(Vector3(w * 0.5, 0.28, 0.5), Vector3(x, y + 5.05, 0.45), LIGHT.lerp(SOOT, 0.2))
	_box(Vector3(w * 0.5, 0.24, 0.45), Vector3(x, y + 1.25, 0.45), LIGHT.lerp(SOOT, 0.2))
	for k in 3: # Relieftafel im Fries, verwittert
		_rock(Vector3(0.34, 0.3, 0.16), Vector3(x + (k - 1) * 0.8, y + 6.1, 0.35), LIGHT.lerp(SOOT, 0.3))
	_window(x, y + 1.35, w * 0.42, 3.6)


## Hauptgesims mit Konsolen und Zahnschnitt, darüber Balustrade mit Postamenten, Vasen und Figurenresten.
func _crown(x: float, w: float, i: int) -> void:
	_box(Vector3(w, 0.5, 1.2), Vector3(x, TOP - 0.55, 0.5), LIGHT.lerp(SOOT, 0.25))
	_box(Vector3(w, 0.45, 2.0), Vector3(x, TOP + 0.05, 0.8), LIGHT.lerp(SOOT, 0.12))
	for k in 6:
		var at := x + (k - 2.5) * w / 6.0
		_box(Vector3(0.42, 0.6, 0.9), Vector3(at, TOP - 0.42, 1.15), LIGHT.lerp(SOOT, 0.3))
		_box(Vector3(0.28, 0.24, 0.3), Vector3(at + w / 12.0, TOP - 0.85, 1.1), LIGHT.lerp(SOOT, 0.2))
	_box(Vector3(1.3, 2.1, 1.1), Vector3(x - w / 2.0, TOP + 1.3, 0.2), _stone())
	var whole := _rng.randf() < 0.68
	if whole:
		_box(Vector3(w - 1.3, 0.28, 0.7), Vector3(x, TOP + 2.0, 0.2), LIGHT.lerp(SOOT, 0.2))
	for k in 8:
		if whole or _rng.randf() < 0.3:
			_cone(0.2, 0.12, 1.45, Vector3(x + (k - 3.5) * (w - 1.8) / 8.0, TOP + 0.4, 0.2), LIGHT.lerp(SOOT, 0.3), 6)
	match i % 4:
		0: _figure(Vector3(x - w / 2.0, TOP + 2.35, 0.2), 3.0)
		2: # Vase
			_cone(0.25, 0.55, 0.8, Vector3(x - w / 2.0, TOP + 2.35, 0.2), LIGHT.lerp(SOOT, 0.25), 8)
			_cone(0.55, 0.3, 0.45, Vector3(x - w / 2.0, TOP + 3.15, 0.2), LIGHT.lerp(SOOT, 0.25), 8)


## Fensteröffnung: zugemauert mit Schießscharte, Rahmenreste oder leer; darüber Ruß, selten Glut dahinter.
func _window(x: float, y: float, w: float, h: float) -> void:
	var pick := _rng.randf()
	if pick < 0.34:
		_bricked(x, y, w, h)
	elif pick < 0.8:
		for s: float in [-0.5, 0.0, 0.5]:
			if _rng.randf() < 0.75:
				var part := h * _rng.randf_range(0.5, 1.0)
				_box(Vector3(0.11, part, 0.11), Vector3(x + s * w * 0.9, y + part / 2.0, -0.1), CHAR, Vector3(0, 0, _rng.randf_range(-0.06, 0.06)))
		for k in 2:
			if _rng.randf() < 0.7:
				_box(Vector3(w * 0.95, 0.1, 0.1), Vector3(x, y + h * (0.38 + 0.32 * k), -0.1), CHAR, Vector3(0, 0, _rng.randf_range(-0.08, 0.08)))
	if pick > 0.34 and _rng.randf() < 0.7: # Rußfahne
		_box(Vector3(w * _rng.randf_range(0.6, 0.95), _rng.randf_range(0.8, 1.7), 0.06), Vector3(x, y + h + 0.6, 0.34), CHAR)
	if pick > 0.9:
		_box(Vector3(w, h * 0.9, 0.1), Vector3(x, y + h * 0.45, -3.0), GLOW, Vector3.ZERO, true)


func _bricked(x: float, y: float, w: float, h: float) -> void:
	var slit := y + h * 0.55
	_box(Vector3(w, h * 0.5, 0.5), Vector3(x, y + h * 0.25, -0.1), BRICK.lerp(SOOT, 0.25))
	_box(Vector3(w, h * 0.38, 0.5), Vector3(x, y + h * 0.81, -0.1), BRICK.lerp(SOOT, 0.35))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(w * 0.4, h * 0.14, 0.5), Vector3(x + s * w * 0.3, slit, -0.1), BRICK.lerp(SOOT, 0.3))
	for k in int(h / 0.55): # Lagerfugen
		_box(Vector3(w * 0.98, 0.05, 0.03), Vector3(x, y + 0.3 + k * 0.55, 0.16), BRICK.darkened(0.45))


## Säle hinter der Front: Zwischendecken und Innenwand, damit man in Räume statt ins Leere sieht.
func _hall(x: float, w: float, gone: int) -> void:
	var tint: Color = [Color(0.34, 0.27, 0.2), Color(0.3, 0.31, 0.26), Color(0.33, 0.24, 0.21)][_rng.randi() % 3]
	_box(Vector3(w, 25.0, 0.4), Vector3(x, 12.5, -8.5), tint.lerp(SOOT, 0.5))
	for y: float in [7.0, 19.5]:
		var deep := 7.6 if gone == 3 else _rng.randf_range(3.5, 6.5)
		_box(Vector3(w, 0.5, deep), Vector3(x, y, -8.4 + deep / 2.0), Color(0.2, 0.17, 0.15), Vector3(0.0 if gone == 3 else 0.08, 0, 0))
	if _rng.randf() < 0.6: # Tür in der Innenwand
		_box(Vector3(1.8, 3.4, 0.1), Vector3(x, 9.0, -8.25), CHAR)
		_box(Vector3(2.3, 0.3, 0.2), Vector3(x, 10.85, -8.2), tint)


## Aufgerissene Front: Ziegelkern, Eisenträger, herabhängende Decken.
func _breach(x: float, w: float, gone: int) -> void:
	var y := FLOORS[0] if gone == 1 else FLOORS[0] + FLOORS[1]
	for s: float in [-1.0, 1.0]:
		for k in 5:
			var h := _rng.randf_range(0.8, 2.6)
			_box(Vector3(_rng.randf_range(0.5, 1.5), h, 1.0), Vector3(x + s * w * _rng.randf_range(0.36, 0.5), y + k * (TOP - y) / 5.0 + h / 2.0, -0.2),
					BRICK.lerp(SOOT, _rng.randf_range(0.1, 0.5)), Vector3(0, 0, _rng.randf_range(-0.25, 0.25)))
	for k in 6:
		_rock(Vector3(1.1, 0.7, 0.7), Vector3(x + _rng.randf_range(-0.45, 0.45) * w, y + _rng.randf_range(0.0, 0.9), -0.2), [BRICK, SAND][k % 2].lerp(SOOT, 0.3))
	for k in 5:
		var from := Vector3(x + _rng.randf_range(-0.4, 0.4) * w, _rng.randf_range(y, TOP), -6.0)
		_beam(from, from + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-3.0, 0.4), _rng.randf_range(4.5, 8.0)), 0.24, STEEL)


## Einschläge: Krater im Putz bis auf den Ziegel und Garben kleiner Einschüsse.
func _scars(x: float, w: float, gone: int) -> void:
	var top: float = [7.0, 7.0, 19.5, TOP][gone]
	for k in 3:
		var at := Vector3(x + (1.0 if _rng.randf() < 0.5 else -1.0) * w * 0.36, _rng.randf_range(1.0, top - 1.0), 0.34)
		var r := _rng.randf_range(0.35, 0.95)
		_rock(Vector3(r, r * 0.9, 0.12), at, SOOT)
		_rock(Vector3(r * 0.6, r * 0.55, 0.17), at, BRICK.darkened(0.15))
	var from := Vector3(x + _rng.randf_range(-0.45, 0.2) * w, _rng.randf_range(2.0, top - 1.0), 0.0)
	for k in 7:
		_box(Vector3(0.16, 0.16, 0.1), from + Vector3(k * 0.32, sin(k * 1.3) * 0.25, 0.68), CHAR, Vector3(0, 0, 0.7))


# --- Mittelbauten -----------------------------------------------------------------------------------

func _portico(side: int) -> void:
	var west := side == 3
	var middle := 34.0 if west else 24.0
	_at = _side(side, (HX if side % 2 == 1 else HZ) + 3.2)
	_box(Vector3(middle + 3.0, 7.0, 6.4), Vector3(0, 3.5, -0.6), _stone(0.2))
	for k in 5: # Quaderlagen im Sockel
		_box(Vector3(middle + 3.3, 0.1, 6.7), Vector3(0, 1.2 + k * 1.25, -0.6), SOOT)
	for k in 3: # Portale mit Bogen
		var x := (k - 1) * middle * 0.3
		_box(Vector3(3.2, 7.6, 0.3), Vector3(x, 10.8, -2.75), CHAR)
		_arch(Vector3(x, 14.4, -2.5), 1.75, 0.55, 0.5)
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0.5, 7.4, 0.5), Vector3(x + s * 1.85, 10.7, -2.55), LIGHT.lerp(SOOT, 0.3))
	for i in 6:
		var x := (i - 2.5) * middle / 5.4
		if side == 0 and i == 4: # weggeschossen, der Stumpf steht noch
			_cone(1.15, 1.1, 3.1, Vector3(x, 7.0, 1.2), LIGHT.lerp(SOOT, 0.3), 14)
			_rock(Vector3(1.1, 0.6, 1.1), Vector3(x, 10.1, 1.2), LIGHT.lerp(SOOT, 0.2))
		else:
			_column(Vector3(x, 7.0, 1.2), 1.12, 16.5, 16)
	_box(Vector3(middle + 3.4, 1.3, 5.8), Vector3(0, 24.15, -0.5), LIGHT.lerp(SOOT, 0.25))
	_box(Vector3(middle + 3.0, 1.5, 5.4), Vector3(0, 25.5, -0.5), _stone(0.1))
	_box(Vector3(middle + 4.4, 0.5, 6.8), Vector3(0, 26.5, -0.4), LIGHT.lerp(SOOT, 0.12))
	for k in int(middle / 1.2):
		_box(Vector3(0.45, 0.4, 0.5), Vector3((k + 0.5) * 1.2 - middle / 2.0, 26.1, 2.6), LIGHT.lerp(SOOT, 0.3))
	if west:
		_pediment(Vector3(0, 26.8, -0.5), middle + 4.0, 7.2, 5.8)
		for k in 15: # verwitterte Reliefgruppe im Giebelfeld
			var x := (k - 7) * 2.0
			var h := 5.0 * (1.0 - absf(x) / 19.0)
			_rock(Vector3(0.75, h * 0.36, 0.4), Vector3(x, 27.2 + h * 0.36, 2.5), LIGHT.lerp(SOOT, 0.35))
			_rock(Vector3(0.36, 0.42, 0.36), Vector3(x + 0.2, 27.3 + h * 0.78, 2.6), LIGHT.lerp(SOOT, 0.3))
		_west_steps(middle)
	else:
		_box(Vector3(middle + 1.0, 3.2, 4.4), Vector3(0, 28.3, -0.8), _stone(0.1))
		_box(Vector3(middle + 1.8, 0.4, 5.2), Vector3(0, 30.0, -0.8), LIGHT.lerp(SOOT, 0.2))
		for k in 5:
			if (k + side) % 4 != 1:
				_figure(Vector3((k - 2) * middle * 0.23, 30.2, -0.6), 3.6)
		for k in 6:
			_box(Vector3(middle * 0.8, 0.42, 0.9), Vector3(0, 2.4 - k * 0.42, 3.2 + k * 0.85), _stone(0.15)) # Stufen


func _west_steps(middle: float) -> void:
	for k in 16:
		_box(Vector3(middle + 8.0, 0.44, 1.15), Vector3(0, 6.7 - k * 0.42, 3.3 + k * 1.1), _stone(0.12))
	for s: float in [-1.0, 1.0]: # Wangen, Auffahrt und Kandelaber
		_box(Vector3(3.0, 4.6, 19.0), Vector3(s * (middle / 2.0 + 6.0), 2.3, 11.5), _stone(0.15))
		_box(Vector3(3.5, 0.4, 19.5), Vector3(s * (middle / 2.0 + 6.0), 4.75, 11.5), LIGHT.lerp(SOOT, 0.2))
		_box(Vector3(7.0, 0.6, 26.0), Vector3(s * (middle / 2.0 + 12.0), 2.6, 12.0), _stone(0.2), Vector3(0.22, 0, 0))
		_cone(0.5, 0.2, 5.0, Vector3(s * (middle / 2.0 + 6.0), 4.9, 18.0), COPPER, 8)
		_figure(Vector3(s * (middle / 2.0 + 6.0), 4.9, 7.0), 3.6)
	var words := Label3D.new()
	words.text = "DEM DEUTSCHEN VOLKE"
	words.font_size = 96
	words.pixel_size = 0.016
	words.modulate = Color(0.2, 0.17, 0.12)
	words.outline_size = 0
	words.transform = _at * Transform3D(Basis(), Vector3(0, 25.5, 2.25))
	add_child(words)


# --- Ecktürme ----------------------------------------------------------------------------------------

func _tower(center: Vector3, solid: bool) -> void:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		_at = Transform3D(turn, center + turn * Vector3(0, 0, 8.6))
		_ground_floor(0.0, 9.0)
		for s: float in [-1.0, 1.0]:
			_box(Vector3(4.2, 7.0, 1.2), Vector3(s * 6.5, 3.5, -0.2), _stone(0.1))
			_box(Vector3(5.4, 20.0, 1.0), Vector3(s * 5.9, 17.0, -0.2), _stone())
			for k in 6:
				_box(Vector3(3.9, 0.98, 0.32), Vector3(s * 6.6, 0.75 + k * 1.1, 0.5), _stone())
			for x: float in [3.9, 7.3]:
				_column(Vector3(s * x, 7.3, 0.75), 0.68, 14.8, 10)
		# Großes Bogenfenster mit Maßwerkresten
		_box(Vector3(6.6, 1.8, 0.9), Vector3(0, 7.9, -0.2), _stone())
		_box(Vector3(6.6, 5.2, 0.9), Vector3(0, 24.4, -0.2), _stone())
		_arch(Vector3(0, 18.6, 0.35), 3.0, 0.7, 0.6)
		_window(0.0, 8.9, 5.6, 9.4)
		_box(Vector3(6.4, 0.3, 0.8), Vector3(0, 8.85, 0.5), LIGHT.lerp(SOOT, 0.2))
		_box(Vector3(17.6, 0.9, 1.4), Vector3(0, 22.6, 0.6), LIGHT.lerp(SOOT, 0.2))
		_box(Vector3(18.4, 0.6, 2.0), Vector3(0, TOP, 0.7), LIGHT.lerp(SOOT, 0.12))
		_scars(1.0, 16.0, 3)
		if not solid and side in [0, 1]: # oben aufgeschossen
			for k in 7:
				var h := _rng.randf_range(0.6, 6.5)
				_box(Vector3(2.3, h, 1.0), Vector3((k - 3) * 2.45, TOP + h / 2.0, -0.2), [BRICK, SAND][k % 2].lerp(SOOT, 0.35))
			continue
		# Obergeschoss des Turms: drei Öffnungen zwischen Säulen
		for k in 4:
			_box(Vector3(1.9, 9.6, 1.0), Vector3((k - 1.5) * 4.9, 32.0, -0.2), _stone(0.1))
			_column(Vector3((k - 1.5) * 4.9, 28.4, 0.6), 0.5, 7.6, 9)
		for k in 3:
			_arch(Vector3((k - 1) * 4.9, 33.6, 0.3), 1.35, 0.4, 0.5)
			_window((k - 1) * 4.9, 28.2, 2.7, 5.2)
		_box(Vector3(17.2, 1.4, 1.0), Vector3(0, 27.9, -0.2), _stone())
		_box(Vector3(17.2, 1.5, 1.0), Vector3(0, 36.4, -0.2), _stone(0.1))
		_box(Vector3(19.6, 0.7, 2.2), Vector3(0, 37.6, 0.5), LIGHT.lerp(SOOT, 0.12))
		for k in 11:
			_box(Vector3(0.45, 0.6, 0.9), Vector3((k - 5) * 1.7, 37.0, 0.9), LIGHT.lerp(SOOT, 0.3))
		for k in 9:
			if _rng.randf() < 0.6:
				_cone(0.22, 0.14, 1.4, Vector3((k - 4) * 1.6, 38.0, 0.3), LIGHT.lerp(SOOT, 0.3), 6)
	_at = Transform3D(Basis(), center)
	if solid:
		_box(Vector3(16.0, 0.6, 16.0), Vector3(0, 37.6, 0), SOOT)
		_box(Vector3(9.0, 2.4, 9.0), Vector3(0, 39.0, 0), _stone(0.1))
		_beam(Vector3(0, 40.0, 0), Vector3(1.4, 47.0, 0.6), 0.2, STEEL) # Rest des Mastes
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var high := solid or sx + sz < 0.0
			_box(Vector3(2.4, 37.0 if high else 28.0, 2.4), Vector3(sx * 8.4, 18.5 if high else 14.0, sz * 8.4), _stone())
			if high:
				_box(Vector3(2.7, 1.9, 2.7), Vector3(sx * 8.4, 38.7, sz * 8.4), _stone())
				_figure(Vector3(sx * 8.4, 39.7, sz * 8.4), 4.2)


# --- Kuppel und Dach ------------------------------------------------------------------------------------

func _dome() -> void:
	const RINGS := 9
	const RIBS := 24
	for side in 4: # gemauerter Unterbau
		_at = _side(side, 18.0)
		for i in 7:
			var x := (i - 3) * 5.1
			for s: float in [-1.0, 1.0]:
				_box(Vector3(1.4, 9.0, 0.9), Vector3(x + s * 1.85, 31.5, 0), _stone(0.15))
			_box(Vector3(2.4, 1.8, 0.8), Vector3(x, 27.9, 0), _stone(0.15))
			_box(Vector3(2.4, 2.2, 0.8), Vector3(x, 34.9, 0), _stone(0.15))
			_window(x, 28.8, 2.3, 4.6)
			_column(Vector3(x - 2.55, 27.2, 0.7), 0.42, 8.2, 8)
		_box(Vector3(37.6, 0.8, 1.8), Vector3(0, 36.1, 0.4), LIGHT.lerp(SOOT, 0.2))
	_at = Transform3D.IDENTITY
	for sx: float in [-1.0, 1.0]: # Ecktürmchen des Unterbaus
		for sz: float in [-1.0, 1.0]:
			_box(Vector3(3.6, 11.0, 3.6), Vector3(sx * 18.0, 32.5, sz * 18.0), _stone(0.1))
			_cone(2.0, 0.5, 2.6, Vector3(sx * 18.0, 38.0, sz * 18.0), COPPER.lerp(SOOT, 0.3), 8)
	for rib in RIBS:
		var broken := rib in [4, 5, 6, 7]
		for level in RINGS - (4 if broken else 0):
			var a := _dome_point(level, rib, RINGS, RIBS, 0.0)
			var b := _dome_point(level + 1, rib, RINGS, RIBS, 0.0)
			var c := _dome_point(level, rib, RINGS, RIBS, 1.1)
			var d := _dome_point(level + 1, rib, RINGS, RIBS, 1.1)
			_beam(a, b, 0.42, DOME_STEEL) # Fachwerkrippe aus Ober- und Untergurt
			_beam(c, d, 0.26, DOME_STEEL)
			_beam(a, d, 0.15, DOME_STEEL)
			if (rib + level * 3) % 8 != 0:
				var next := _dome_point(level + 1, rib + 1, RINGS, RIBS, 0.0)
				_beam(b, next, 0.26, DOME_STEEL)
				if (rib * 5 + level) % 7 == 0: # Reste der Kupferhaut
					var under := _dome_point(level, rib + 1, RINGS, RIBS, 0.0)
					_poly.quad(a, b, next, under, COPPER.lerp(CHAR, 0.4))
					_poly.quad(under, next, b, a, CHAR)
				elif (rib + level) % 4 == 0: # Sprossen des Glasdachs
					_beam(a.lerp(_dome_point(level, rib + 1, RINGS, RIBS, 0.0), 0.5), b.lerp(next, 0.5), 0.1, DOME_STEEL)
		if broken: # abgeknickte Rippen hängen nach innen
			var tip := _dome_point(RINGS - 4, rib, RINGS, RIBS, 0.0)
			_beam(tip, tip + Vector3(-tip.x * 0.3, -5.0 - rib % 3, -tip.z * 0.3), 0.36, DOME_STEEL)
	for i in 12: # Laterne
		var a := TAU * i / 12.0
		var foot := Vector3(cos(a) * 3.6, 62.8, sin(a) * 3.6)
		_beam(foot, foot + Vector3(0, 6.6, 0), 0.34, DOME_STEEL)
		_beam(foot + Vector3(0, 6.6, 0), Vector3(cos(a) * 1.0, 71.6, sin(a) * 1.0), 0.24, DOME_STEEL)
		var b := TAU * (i + 1) / 12.0
		for y: float in [62.8, 65.2, 69.4]:
			_beam(Vector3(cos(a) * 3.6, y, sin(a) * 3.6), Vector3(cos(b) * 3.6, y, sin(b) * 3.6), 0.24, DOME_STEEL)
	_cone(1.2, 0.5, 1.2, Vector3(0, 71.6, 0), COPPER.lerp(CHAR, 0.4), 10)
	_cone(0.16, 0.05, 2.4, Vector3(0, 72.8, 0), DOME_STEEL, 6)


func _dome_point(level: int, rib: int, rings: int, ribs: int, inner: float) -> Vector3:
	var t := float(level) / rings
	var a := TAU * rib / ribs
	var square := maxf(absf(cos(a)), absf(sin(a)))
	var r := 17.5 * cos(t * 1.32) / lerpf(square, 1.0, t) - inner
	return Vector3(cos(a) * r, 36.4 + 26.6 * sin(t * PI / 2.0) - inner * t * 0.6, sin(a) * r)


## Dachfläche mit eingestürzten Bindern und Oberlichtgerippen, die über die Balustrade ragen.
func _roof() -> void:
	_box(Vector3(84.0, 0.8, 116.0), Vector3(0, 25.4, 0), SOOT)
	for s: float in [-1.0, 1.0]:
		for k in 9:
			var z := s * (25.0 + k * 3.8)
			var lean := _rng.randf_range(-0.6, 0.6)
			if _rng.randf() < 0.25:
				_beam(Vector3(-13, 26, z), Vector3(4, 26.5, z + 2.0), 0.3, STEEL)
				continue
			_beam(Vector3(-15, 25.8, z), Vector3(lean, 32.5, z), 0.3, STEEL)
			_beam(Vector3(15, 25.8, z), Vector3(lean, 32.5, z), 0.3, STEEL)
			_beam(Vector3(-9, 28.6, z), Vector3(9, 28.6, z), 0.2, STEEL)
			if k > 0 and _rng.randf() < 0.7:
				_beam(Vector3(lean, 32.5, z), Vector3(lean, 32.5, z - s * 3.8), 0.18, STEEL)
	for k in 14: # Schornsteine und Lüftungsschächte
		var at := Vector3(_rng.randf_range(-38, 38), 27.2, (1.0 if k % 2 else -1.0) * _rng.randf_range(24, 56))
		_box(Vector3(1.6, _rng.randf_range(3.0, 6.0), 1.2), at, BRICK.lerp(SOOT, 0.4))


# --- Vorfeld ------------------------------------------------------------------------------------------------

## Schutt am Fuß der Mauern, Säulentrommeln, Figurentrümmer, Sandsackstellung und Sperren vor der Südfront.
func _surroundings() -> void:
	_at = Transform3D.IDENTITY
	for side in 4:
		var long := side % 2 == 1
		var away := (HX if long else HZ) + 2.5
		var half := (HZ if long else HX)
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for k in 70 if side == 0 else 40:
			var p := turn * Vector3(_rng.randf_range(-half, half), 0, away + _rng.randf() * _rng.randf() * 9.0)
			var r := _rng.randf_range(0.4, 1.7)
			_rock(Vector3(r, r * 0.6, r * 0.9), p, [BRICK, SAND, LIGHT][k % 3].lerp(SOOT, _rng.randf_range(0.1, 0.45)))
			if k % 6 == 0:
				_box(Vector3(0.28, 0.28, _rng.randf_range(3.0, 7.0)), p + Vector3.UP * r * 0.6, STEEL, Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, 0))
	for bay: float in [-28.0, -20.0]: # Schuttkegel unter der Bresche
		for k in 22:
			var up := _rng.randf()
			_rock(Vector3(1.4, 0.9, 1.2), Vector3(bay + _rng.randf_range(-6, 6) * (1.2 - up), up * 4.2, HZ + 1.5 + (1.0 - up) * 6.0), [BRICK, SAND][k % 2].lerp(SOOT, 0.3))
	for k in 7: # Trommeln der gestürzten Säule
		var at := Vector3(7.0 + k * 1.5, 1.0, HZ + 9.5 + sin(k * 1.9) * 1.6)
		_cone(1.08, 1.06, 1.9, at, LIGHT.lerp(SOOT, 0.2), 14, Vector3(PI / 2.0, k * 0.5, 0))
	_rock(Vector3(1.6, 1.0, 1.2), Vector3(19, 0.8, HZ + 8.5), LIGHT.lerp(SOOT, 0.2)) # Kapitell
	for k in 3: # zerbrochene Figur
		_cone(0.8 - k * 0.12, 0.55, 1.5, Vector3(-6.0 + k * 1.7, 0.7, HZ + 11.0 + k * 0.5), LIGHT.lerp(SOOT, 0.25), 9, Vector3(1.4, 0.8 + k, 0))
	for k in 60: # Sandsackstellung am Südportal
		var a := PI * (k % 20) / 19.0
		_rock(Vector3(0.42, 0.2, 0.26), Vector3(cos(a) * 5.0, 0.2 + (k / 20) * 0.34, HZ + 13.0 + sin(a) * 3.2), Color(0.42, 0.38, 0.28))
	for k in 8: # Panzersperren
		var at := Vector3(-44.0 + k * 5.0, 1.0, HZ + 15.0 + (k % 2) * 1.6)
		for axis: Vector3 in [Vector3(1, 1, 0.2), Vector3(-1, 1, 0.2), Vector3(0.1, 0.9, 1.0)]:
			_beam(at - axis, at + axis, 0.2, Color(0.24, 0.15, 0.1))


# --- Bausteine ------------------------------------------------------------------------------------------------

## Säule: Plinthe, Wulst, Schaft mit Schwellung, Blattkapitell, Deckplatte.
func _column(foot: Vector3, r: float, h: float, sides: int) -> void:
	var c := LIGHT.lerp(SOOT, _rng.randf_range(0.1, 0.35))
	_box(Vector3(r * 2.7, h * 0.03, r * 2.7), foot + Vector3.UP * h * 0.015, c)
	_cone(r * 1.25, r * 1.05, h * 0.03, foot + Vector3.UP * h * 0.03, c, sides)
	_cone(r, r * 0.96, h * 0.38, foot + Vector3.UP * h * 0.06, c, sides)
	_cone(r * 0.96, r * 0.82, h * 0.44, foot + Vector3.UP * h * 0.44, c, sides)
	_cone(r * 0.84, r * 1.25, h * 0.09, foot + Vector3.UP * h * 0.88, c.lightened(0.05), sides)
	for k in 8:
		var a := TAU * k / 8.0
		_box(Vector3(r * 0.3, h * 0.045, r * 0.3), foot + Vector3(cos(a) * r * 1.05, h * 0.925, sin(a) * r * 1.05), c.darkened(0.12), Vector3(0, -a, 0))
	_box(Vector3(r * 2.7, h * 0.03, r * 2.7), foot + Vector3.UP * h * 0.985, c)


## Bogen aus Keilsteinen um die Mitte at.
func _arch(at: Vector3, radius: float, thick: float, depth: float) -> void:
	for k in 9:
		var a := PI * (k + 0.5) / 9.0
		_box(Vector3(radius * 0.42, thick * (1.5 if k == 4 else 1.0), depth), at + Vector3(cos(a), sin(a), 0) * (radius + thick * 0.4),
				LIGHT.lerp(SOOT, 0.2 + 0.1 * (k % 2)), Vector3(0, 0, a - PI / 2.0))


## Dreiecksgiebel mit vorstehenden Schrägen.
func _pediment(at: Vector3, w: float, h: float, depth: float) -> void:
	var dark := SAND.lerp(SOOT, 0.35)
	for z: float in [depth / 2.0 - 0.1, -depth / 2.0 + 0.1]:
		var a := _at * (at + Vector3(-w / 2.0, 0, z))
		var b := _at * (at + Vector3(w / 2.0, 0, z))
		var c := _at * (at + Vector3(0, h, z))
		if z > 0.0:
			_poly.tri(a, c, b, dark)
		else:
			_poly.tri(b, c, a, dark)
	var slope := atan2(h, w / 2.0)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(Vector2(w / 2.0, h).length() + 0.2, h * 0.08 + 0.14, depth + 0.3), at + Vector3(s * w / 4.0, h / 2.0 + 0.1, 0), LIGHT.lerp(SOOT, 0.15), Vector3(0, 0, -s * slope))


## Verwitterte Gewandfigur; jeder dritten fehlt der Kopf, manchen ein Arm.
func _figure(foot: Vector3, h: float) -> void:
	var c := LIGHT.lerp(SOOT, _rng.randf_range(0.2, 0.45))
	_cone(h * 0.19, h * 0.11, h * 0.55, foot, c, 8)
	_rock(Vector3(h * 0.15, h * 0.17, h * 0.11), foot + Vector3.UP * h * 0.66, c)
	if _rng.randf() < 0.67:
		_rock(Vector3(h * 0.07, h * 0.085, h * 0.075), foot + Vector3.UP * h * 0.9, c)
	for s: float in [-1.0, 1.0]:
		if _rng.randf() < 0.65:
			_beam(foot + Vector3(s * h * 0.13, h * 0.74, 0), foot + Vector3(s * h * 0.24, h * _rng.randf_range(0.5, 0.95), h * 0.08), h * 0.06, c)


func _box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, glow := false) -> void:
	_poly.box(size, _at * Transform3D(Basis.from_euler(turn), at), color, glow)


func _cone(bottom: float, top: float, height: float, at: Vector3, color: Color, sides := 8, turn := Vector3.ZERO) -> void:
	_poly.cone(bottom, top, height, _at * at, color, sides, turn)


func _rock(radius: Vector3, at: Vector3, color: Color) -> void:
	# Bei Ost- und Westfront liegen Breite und Tiefe vertauscht
	var r := radius if absf(_at.basis.x.x) > 0.5 else Vector3(radius.z, radius.y, radius.x)
	_poly.rock(r, _at * at, color, 0.3, 6)


func _beam(from: Vector3, to: Vector3, thick: float, color: Color) -> void:
	var a := _at * from
	var b := _at * to
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	_poly.box(Vector3(thick, a.distance_to(b), thick), Transform3D(Basis(side, along, side.cross(along)), (a + b) / 2.0), color)
