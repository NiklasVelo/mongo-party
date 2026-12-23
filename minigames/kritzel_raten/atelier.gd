extends Node3D
## Kulisse von Kritzel-Raten: ein Maleratelier. Zu sehen sind vor allem der Streifen über der Leinwand, die Ränder
## und unten die Figurenreihe; dort stehen Farbtöpfe, Leinwände und Regale. splash() spritzt Farbe, wenn jemand
## das Wort errät. Nur Optik, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")

const WALL_Z := -1.8
const PAINT: Array[Color] = [Color(0.93, 0.27, 0.3), Color(0.98, 0.62, 0.18), Color(0.98, 0.86, 0.28), Color(0.36, 0.78, 0.42),
	Color(0.25, 0.62, 0.93), Color(0.62, 0.4, 0.9), Color(0.96, 0.52, 0.74)]
const WOOD := Color(0.55, 0.36, 0.22)

var _fx: Fx


func build(game: Node, row_half: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(game)
	_room()
	_top()
	_floor_things(row_half)


## Farbkleckse um eine Figur.
func splash(at: Vector3) -> void:
	if _fx == null:
		return
	_fx.confetti(at + Vector3(0, 2.0, 0.4), PAINT, 40, 1.1)
	_fx.ring(at + Vector3(0, 0.06, 0), PartyTheme.GOLD, 1.6)


func _room() -> void:
	var poly := LowPoly.new(31)
	var rng := poly.rng
	for i in 30: # Dielen
		var x := (i - 14.5) * 1.3
		poly.block(Vector3(1.26, 0.2, 22), Vector3(x, -0.1, 7), WOOD.lightened(rng.randf() * 0.12))
	poly.commit(self, false, SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.WOOD, -10000.0, true))
	var wall := LowPoly.new(32)
	wall.block(Vector3(42, 20, 0.4), Vector3(0, 9, WALL_Z - 0.2), Color(0.22, 0.36, 0.42))
	wall.commit(self, false, SurfaceMaterial.make(Color.WHITE, SurfaceMaterial.Kind.PLASTER, -10000.0, true))
	var trim := LowPoly.new(33)
	trim.block(Vector3(42, 0.5, 0.16), Vector3(0, 0.25, WALL_Z + 0.08), Color(0.9, 0.84, 0.72))
	trim.block(Vector3(42, 0.12, 0.2), Vector3(0, 0.55, WALL_Z + 0.08), Color(0.8, 0.72, 0.58))
	# Kleckse auf dem Boden, flach aufeinander
	for i in 34:
		var spot := Vector3(rng.randf_range(-15, 15), 0.005 + i * 0.0006, rng.randf_range(-1.2, 4.5))
		var tone := PAINT[i % PAINT.size()]
		var size := rng.randf_range(0.2, 0.62)
		trim.cone(size, size, 0.004, spot, tone, 9, Vector3.ZERO)
		for k in 3:
			var a := rng.randf() * TAU
			trim.cone(size * 0.24, size * 0.24, 0.004, spot + Vector3(cos(a), 0, sin(a) * 0.8) * size * rng.randf_range(1.2, 1.7), tone, 7)
	trim.commit(self, false)


## Über der Leinwand: Balken, Lichterkette, Bilder an der Wand.
func _top() -> void:
	var poly := LowPoly.new(34)
	poly.block(Vector3(42, 0.9, 0.9), Vector3(0, 16.3, WALL_Z + 0.6), WOOD.darkened(0.25))
	for i in 5:
		poly.block(Vector3(0.7, 4.0, 0.5), Vector3((i - 2) * 9.0, 17.0, WALL_Z + 0.5), WOOD.darkened(0.3))
	# Wimpel aus Papier zwischen den Balken
	for i in 46:
		var x := (i - 22.5) * 0.72
		var y := 15.45 - 0.85 * absf(sin((i % 12) / 12.0 * PI))
		var tone := PAINT[i % PAINT.size()]
		var a := Vector3(x - 0.3, y, WALL_Z + 1.2)
		var b := Vector3(x + 0.3, y, WALL_Z + 1.2)
		var tip := Vector3(x, y - 0.75, WALL_Z + 1.25)
		poly.tri(a, b, tip, tone)
		poly.block(Vector3(0.74, 0.05, 0.05), Vector3(x, y, WALL_Z + 1.2), Color(0.95, 0.92, 0.85))
	# Gemalte Bilder rechts und links am Rand, wo die Leinwand sie nicht verdeckt
	for spot: Array in [[Vector3(-14.4, 9.6, 0), 2.2], [Vector3(-14.5, 5.8, 0), 1.9], [Vector3(14.6, 10.6, 0), 2.0], [Vector3(14.5, 6.4, 0), 2.3]]:
		_picture(poly, spot[0] + Vector3(0, 0, WALL_Z + 0.12), spot[1])
	poly.commit(self, false)
	for x: float in [-11.0, 11.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(x, 5.0, 4.0)
		light.omni_range = 13.0
		light.light_color = Color(1.0, 0.82, 0.58)
		light.light_energy = 1.3
		add_child(light)


func _picture(poly: LowPoly, at: Vector3, size: float) -> void:
	var rng := poly.rng
	poly.block(Vector3(size, size * 1.2, 0.12), at, WOOD.lightened(0.15))
	poly.block(Vector3(size * 0.84, size * 1.04, 0.14), at, Color(0.96, 0.94, 0.88))
	for i in 5:
		var tone := PAINT[rng.randi() % PAINT.size()]
		poly.block(Vector3(size * rng.randf_range(0.2, 0.5), size * rng.randf_range(0.12, 0.35), 0.16 + i * 0.01),
				at + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.3, 0.3), 0) * size, tone, Vector3(0, 0, rng.randf_range(-0.5, 0.5)))


## Hinter und neben der Figurenreihe: Töpfe, Pinselbecher, Leinwände, Staffeleien.
func _floor_things(row_half: float) -> void:
	var poly := LowPoly.new(35)
	var rng := poly.rng
	# Leinwände an der Wand
	for i in 9:
		var x := -14.0 + i * 3.5 + rng.randf_range(-0.4, 0.4)
		var size := rng.randf_range(1.5, 2.3)
		var frame := Transform3D(Basis.from_euler(Vector3(-0.16, rng.randf_range(-0.12, 0.12), 0)), Vector3(x, size * 0.55, WALL_Z + 0.55))
		poly.box(Vector3(size, size * 1.05, 0.1), frame, Color(0.95, 0.93, 0.88))
		poly.box(Vector3(size * 0.96, size * 0.45, 0.12), frame.translated_local(Vector3(0, -size * 0.25, 0)), PAINT[(i * 3) % PAINT.size()].darkened(0.1))
		poly.box(Vector3(size * 0.4, size * 0.4, 0.13), frame.translated_local(Vector3(size * (0.2 if i % 2 else -0.2), size * 0.2, 0)),
				PAINT[(i * 3 + 2) % PAINT.size()], false)
	# Farbeimer an beiden Seiten der Reihe
	var side_x := maxf(row_half + 1.6, 7.0)
	for i in 12:
		var side := -1.0 if i % 2 else 1.0
		var spot := Vector3(side * (side_x + (i / 2) * 1.05 + rng.randf_range(-0.2, 0.2)), 0, rng.randf_range(-0.8, 1.4))
		if absf(spot.x) > 15.0:
			continue
		var tone := PAINT[i % PAINT.size()]
		poly.cone(0.38, 0.42, 0.75, spot, Color(0.72, 0.74, 0.78), 10)
		poly.cone(0.43, 0.43, 0.08, spot + Vector3(0, 0.7, 0), Color(0.85, 0.87, 0.9), 10)
		poly.cone(0.37, 0.37, 0.05, spot + Vector3(0, 0.75, 0), tone, 10)
		poly.block(Vector3(0.14, 0.4, 0.05), spot + Vector3(0.1, 0.52, 0.41), tone)
		poly.cone(0.4, 0.42, 0.3, spot + Vector3(0, 0.2, 0), tone, 10)
		if i % 3 == 0:
			poly.cone(0.05, 0.04, 1.0, spot + Vector3(0, 0.7, 0), WOOD.lightened(0.2), 5, Vector3(0.1, 0, side * 0.4))
	poly.commit(self)
