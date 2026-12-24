extends Node3D
## Kulisse von Sand Run: ein versunkener Tempel in der Wüste. Um die Sandebenen steht ein Ring aus Säulen und Statuen,
## aus Schalen rieselt Sand in den Treibsand tief unten, dahinter Dünen, Pyramiden, Felsentürme und Palmen. Nur Optik, mit
## fester Saat gebaut (überall gleich).

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Field := preload("res://minigames/sand_run/sand_field.gd")
const Quicksand := preload("res://minigames/sand_run/treibsand.gdshader")
const Sandfall := preload("res://minigames/sand_run/sandfall.gdshader")

## Oberfläche des Treibsands. Wer dort ankommt, ist raus.
const QUICKSAND_Y := -Field.LAYER_SPACING * (Field.LAYERS - 1) - 6.0
const STONE := Color(0.83, 0.64, 0.43)
const DARK_STONE := Color(0.62, 0.42, 0.3)
const BLUE := Color(0.13, 0.5, 0.58)
const GOLD := Color(0.95, 0.72, 0.25)
const DUNE := Color(0.9, 0.67, 0.4)
const PILLARS := 12

var _poly: LowPoly


## half = Halbmesser der Sandebenen (m)
func build(half: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var ring := half + 7.0
	_quicksand(ring + 14.0)
	_poly = LowPoly.new(2965)
	_wall(ring + 9.0)
	for i in PILLARS:
		var a := TAU * (i + 0.5) / PILLARS
		_pillar(Vector3(cos(a), 0, sin(a)) * ring, a, i)
	_poly.commit(self)
	_poly = LowPoly.new(77)
	_desert(ring + 9.0)
	_poly.commit(self, false)


func _quicksand(reach: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * reach * 2.0
	plane.subdivide_width = 40
	plane.subdivide_depth = 40
	var material := ShaderMaterial.new()
	material.shader = Quicksand
	material.set_shader_parameter(&"radius", reach)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = material
	node.position.y = QUICKSAND_Y
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Schachtwand rund um den Treibsand: Quaderreihen, oben ein Sims.
func _wall(radius: float) -> void:
	const SIDES := 28
	var top := 0.5
	var rows := 5
	var tall := (top - QUICKSAND_Y + 2.0) / rows
	for i in SIDES:
		var a := TAU * i / SIDES
		var wide := TAU * radius / SIDES + 0.4
		var turn := Vector3(0, -a + PI / 2.0, 0)
		var out := Vector3(cos(a), 0, sin(a))
		for row in rows:
			var y := top - tall * (row + 0.5)
			var tone := STONE.darkened(0.1 + 0.11 * row + _poly.rng.randf_range(-0.04, 0.04))
			_poly.block(Vector3(wide, tall - 0.12, 2.0), out * (radius + _poly.rng.randf_range(0.0, 0.35)) + Vector3.UP * y, tone, turn)
		_poly.block(Vector3(wide, tall * rows, 1.0), out * (radius + 1.0) + Vector3.UP * (top - tall * rows / 2.0), DARK_STONE.darkened(0.45), turn) # hinter den Fugen
		_poly.block(Vector3(wide, 0.7, 3.0), out * radius + Vector3.UP * (top + 0.35), STONE.lightened(0.06), turn)
		_poly.block(Vector3(wide, 0.28, 0.2), out * (radius - 1.45) + Vector3.UP * (top + 0.35), BLUE if i % 2 else GOLD, turn)


## Säule aus dem Treibsand bis über die oberste Ebene. Jede dritte trägt eine Schale, aus der Sand rieselt, dazwischen
## sitzen Katzenstatuen; ein paar Säulen sind abgebrochen.
func _pillar(at: Vector3, angle: float, index: int) -> void:
	var broken := index % 6 == 4
	var top := 1.8 if broken else 7.0
	var foot := QUICKSAND_Y - 1.0
	var turn := Vector3(0, -angle, 0)
	_poly.cone(1.5, 1.25, top - foot, at + Vector3.UP * foot, STONE.darkened(0.06 * (index % 2)), 10, turn)
	for layer in Field.LAYERS: # Ringe auf Höhe der Ebenen: So sieht man, wie tief man schon ist
		var y := Field.layer_y(layer)
		_poly.cone(1.62, 1.62, 0.5, at + Vector3.UP * (y - 0.3), [GOLD, Color(0.8, 0.32, 0.22), Color(0.48, 0.34, 0.66)][layer], 10, turn)
		_poly.cone(1.5, 1.5, 0.16, at + Vector3.UP * (y + 0.35), BLUE, 10, turn)
	if broken:
		_poly.rock(Vector3(1.2, 0.5, 1.1), at + Vector3.UP * top, STONE.darkened(0.1), 0.35)
		return
	# Kapitell: weitet sich nach oben, blaue und goldene Bänder
	_poly.cone(1.25, 2.1, 1.3, at + Vector3.UP * top, BLUE, 10, turn)
	_poly.cone(2.1, 2.1, 0.3, at + Vector3.UP * (top + 1.3), GOLD, 10, turn)
	_poly.block(Vector3(3.6, 0.6, 3.6), at + Vector3.UP * (top + 1.9), STONE, turn)
	if index % 3 == 0:
		_bowl(at + Vector3.UP * (top + 2.2), angle)
	elif index % 3 == 1:
		_cat(at + Vector3.UP * (top + 2.2), angle)


## Schale mit Sand, der nach innen überläuft.
func _bowl(at: Vector3, angle: float) -> void:
	_poly.cone(0.9, 1.9, 1.0, at, GOLD.darkened(0.12), 10)
	_poly.cone(1.7, 0.2, 0.7, at + Vector3.UP * 1.0, DUNE.lightened(0.1), 10)
	var inward := -Vector3(cos(angle), 0, sin(angle))
	var tall := at.y + 1.0 - QUICKSAND_Y
	for k in 2: # zwei gekreuzte Bahnen, damit der Strahl von überall Breite hat
		var plane := QuadMesh.new()
		plane.size = Vector2(1.5, tall)
		var material := ShaderMaterial.new()
		material.shader = Sandfall
		var fall := MeshInstance3D.new()
		fall.mesh = plane
		fall.material_override = material
		fall.position = at + inward * 2.4 + Vector3.UP * (1.0 - tall / 2.0)
		fall.rotation.y = -angle + PI / 2.0 + k * PI / 2.0
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fall)
	_poly.block(Vector3(1.6, 0.18, 1.3), at + inward * 1.7 + Vector3.UP * 0.95, GOLD.darkened(0.12), Vector3(0, -angle, 0))


## Sitzende Katze aus Stein mit goldenem Halsband, schaut in die Mitte.
func _cat(at: Vector3, angle: float) -> void:
	var place := Transform3D(Basis(Vector3.UP, -angle - PI / 2.0), at) # -z zeigt zur Mitte
	place.basis = Basis.looking_at(-Vector3(cos(angle), 0, sin(angle)))
	var stone := DARK_STONE.darkened(0.25)
	var piece := func(size: Vector3, pos: Vector3, color: Color, tilt := 0.0) -> void:
		_poly.box(size, place * Transform3D(Basis(Vector3.RIGHT, tilt), pos), color)
	piece.call(Vector3(1.5, 1.4, 1.9), Vector3(0, 0.7, 0.35), stone)
	piece.call(Vector3(1.1, 2.0, 1.0), Vector3(0, 1.7, -0.1), stone, 0.2)
	for side: float in [-1.0, 1.0]:
		piece.call(Vector3(0.36, 1.7, 0.4), Vector3(side * 0.38, 0.85, -0.75), stone.lightened(0.06))
		piece.call(Vector3(0.3, 0.6, 0.18), Vector3(side * 0.36, 3.95, -0.35), stone)
		piece.call(Vector3(0.2, 0.16, 0.06), Vector3(side * 0.26, 3.3, -0.98), GOLD.lightened(0.25))
	piece.call(Vector3(1.16, 0.3, 1.1), Vector3(0, 2.65, -0.3), GOLD)
	piece.call(Vector3(1.05, 0.95, 1.1), Vector3(0, 3.2, -0.42), stone.lightened(0.04))
	piece.call(Vector3(0.42, 0.3, 0.25), Vector3(0, 3.02, -1.02), stone.lightened(0.12))


## Wüste rundherum auf Höhe des Schachtrands.
func _desert(inner: float) -> void:
	const SIDES := 40
	var rng := _poly.rng
	# Boden als Ring, nach außen in Dünen gewellt
	var rings: Array = []
	for r in 7:
		var row: Array[Vector3] = []
		var away: float = [0.0, 6.0, 16.0, 32.0, 55.0, 85.0, 130.0][r]
		for i in SIDES:
			var a := TAU * i / SIDES
			var wave := 0.0 if r == 0 else (sin(a * 5.0 + r * 1.3) + sin(a * 9.0 - r * 2.1) * 0.5) * away * 0.055
			row.append(Vector3(cos(a), 0, sin(a)) * (inner + 1.0 + away) + Vector3.UP * (0.6 + wave + away * 0.03))
		rings.append(row)
	for r in 6:
		for i in SIDES:
			var n := (i + 1) % SIDES
			var tone := DUNE.lightened(rng.randf_range(0.0, 0.08)).darkened(0.03 * r)
			_poly.tri(rings[r][i], rings[r + 1][n], rings[r + 1][i], tone)
			_poly.tri(rings[r][i], rings[r][n], rings[r + 1][n], tone.darkened(0.05))
	for i in 3: # Pyramiden
		var a: float = [0.5, 2.7, 4.4][i]
		var wide: float = [26.0, 18.0, 34.0][i]
		var spot := Vector3(cos(a), 0, sin(a)) * (inner + float([62.0, 50.0, 88.0][i]))
		for step in 7:
			var share := 1.0 - step / 7.0
			_poly.block(Vector3(wide * share, wide * 0.1, wide * share), spot + Vector3.UP * (1.0 + wide * 0.1 * (step + 0.5)),
					STONE.darkened(0.04 * (step % 2)), Vector3(0, 0.6 + i, 0))
		_poly.cone(wide * 0.1, 0.0, wide * 0.11, spot + Vector3.UP * (1.0 + wide * 0.7), GOLD, 4, Vector3(0, 0.6 + i, 0))
	for i in 9: # Felsentürme
		var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var spot := Vector3(cos(a), 0, sin(a)) * (inner + rng.randf_range(68.0, 105.0))
		var tall := rng.randf_range(9.0, 21.0)
		for k in 3:
			_poly.rock(Vector3(6.5 - k * 1.1, tall * 0.28, 5.5 - k), spot + Vector3.UP * tall * (0.15 + k * 0.28),
					Color(0.74, 0.4, 0.27).darkened(0.07 * (k % 2)), 0.2, 8)
	for i in 22:
		var a := rng.randf() * TAU
		var spot := Vector3(cos(a), 0, sin(a)) * (inner + rng.randf_range(4.0, 26.0)) + Vector3.UP * 0.6
		if i % 3 == 0:
			_poly.rock(Vector3(1.4, 0.9, 1.2) * rng.randf_range(0.6, 1.5), spot, STONE.darkened(0.12))
		else:
			_palm(spot, rng.randf_range(4.0, 7.0), rng.randf() * TAU)


func _palm(foot: Vector3, tall: float, turn: float) -> void:
	var lean := Vector3(cos(turn), 0, sin(turn)) * 0.3
	var at := foot
	for i in 5:
		_poly.cone(0.24 - i * 0.02, 0.19 - i * 0.02, tall / 5.0 + 0.05, at, Color(0.55, 0.38, 0.24).darkened(0.1 * (i % 2)), 6)
		at += Vector3.UP * tall / 5.0 + lean * (0.3 + i * 0.15)
	for i in 8:
		var out := Vector3(cos(TAU * i / 8.0 + turn), 0, sin(TAU * i / 8.0 + turn))
		var side := Vector3(-out.z, 0, out.x) * 0.42
		var middle := at + out * 1.2 + Vector3.UP * 0.45
		var tip := at + out * 2.6 - Vector3.UP * 0.8
		var green := Color(0.36, 0.55, 0.24).lightened(0.1 * (i % 2))
		for flip: float in [1.0, -1.0]:
			_poly.tri(at, middle - side * flip, middle + side * flip, green)
			_poly.tri(middle - side * flip, tip, middle + side * flip, green.darkened(0.12))
