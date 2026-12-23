extends Node3D
## Kulisse der Mongo-Börse: Handelssaal bei Nacht mit Säulen, Stadtblick, Laufband und Kurswänden. Vor jedem
## Händler liegt ein Stapel Münzen, der mit seinem Vermögen wächst und schrumpft. Nur Optik; die Kamera steht fest,
## zu sehen ist vor allem der untere Streifen unter dem Bildschirm. Auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const TickerShader := preload("res://minigames/mongo_boerse/laufband.gdshader")

const MARBLE := Color(0.32, 0.3, 0.46)
const WOOD := Color(0.36, 0.2, 0.15)
const COUNTER_Z := 0.9
const MAX_COINS := 14

var _piles: Dictionary = {} # Spieler -> Array der Münzscheiben
var _shown: Dictionary = {} # Spieler -> gezeigte Zahl
var _ticker := ShaderMaterial.new()
var _fx: Fx


func build(game: Node) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(game)
	_hall()
	_counter()
	for x: float in [-6.5, 6.5]:
		var light := OmniLight3D.new()
		light.position = Vector3(x, 3.6, 2.6)
		light.light_color = Color(1.0, 0.8, 0.5)
		light.light_energy = 1.5
		light.omni_range = 9.0
		add_child(light)


## Münzstapel auf dem Tresen vor einem Händler.
func add_pile(id: int, x: float) -> void:
	if _fx == null:
		return
	var coin := CylinderMesh.new()
	coin.top_radius = 0.2
	coin.bottom_radius = 0.2
	coin.height = 0.055
	coin.radial_segments = 12
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.76, 0.24)
	gold.metallic = 0.35
	gold.roughness = 0.35
	coin.material = gold
	var coins: Array = []
	for i in MAX_COINS:
		var node := MeshInstance3D.new()
		node.mesh = coin
		# Zwei Türmchen nebeneinander
		node.position = Vector3(x + (-0.21 if i % 2 == 0 else 0.21) + 0.012 * sin(i * 2.1), 0.98 + (i / 2) * 0.058, COUNTER_Z + 0.1 + 0.012 * cos(i * 1.7))
		add_child(node)
		coins.append(node)
	_piles[id] = coins
	set_worth(id, 1.0, 0.0)


## share: Vermögen im Verhältnis zum Start (1 = 6 Münzen).
func set_worth(id: int, share: float, _delta := 0.0) -> void:
	if not _piles.has(id):
		return
	var count := clampi(roundi(share * 6.0), 1, MAX_COINS)
	if _shown.get(id, -1) == count:
		return
	_shown[id] = count
	for i in MAX_COINS:
		(_piles[id][i] as Node3D).visible = i < count


## Laufband: Farbe und Richtung folgen dem Kurs (-1 fällt, 0 ruhig, 1 steigt).
func set_trend(trend: float) -> void:
	_ticker.set_shader_parameter(&"trend", trend)


func celebrate(at: Vector3) -> void:
	if _fx:
		_fx.confetti(at + Vector3(0, 2.2, 0.4), [PartyTheme.GOLD, Color(1, 1, 0.8), Color(0.5, 1.0, 0.6)], 40)


func _hall() -> void:
	var poly := LowPoly.new(51)
	var rng := poly.rng
	# Schachbrettboden
	for row in 8:
		for column in 20:
			poly.block(Vector3(1.6, 0.2, 1.6), Vector3((column - 9.5) * 1.6, -0.1, 4.4 - row * 1.6), MARBLE.darkened(0.15) if (row + column) % 2 else MARBLE.lightened(0.18))
	# Rückwand mit hohen Fenstern auf die Stadt
	poly.block(Vector3(34, 14, 0.4), Vector3(0, 6, -6.4), Color(0.05, 0.06, 0.16))
	for i in 46: # Häuser mit hellen Fenstern
		var x := rng.randf_range(-16, 16)
		var tall := rng.randf_range(1.5, 6.5)
		var wide := rng.randf_range(0.8, 1.8)
		poly.block(Vector3(wide, tall, 0.1), Vector3(x, tall / 2.0, -6.1 + i * 0.002), Color(0.1, 0.11, 0.26).lightened(rng.randf() * 0.1))
		for k in 5:
			if rng.randf() < 0.75:
				poly.block(Vector3(0.12, 0.14, 0.05), Vector3(x + rng.randf_range(-0.4, 0.4) * wide, rng.randf_range(0.2, 0.95) * tall, -6.0),
						Color(1.0, 0.82, 0.45), Vector3.ZERO, true)
	for i in 9: # Säulen
		var x := (i - 4.0) * 3.4
		poly.cone(0.62, 0.62, 0.4, Vector3(x, 0, -4.6), PartyTheme.GOLD.darkened(0.15), 10)
		poly.cone(0.46, 0.4, 11.0, Vector3(x, 0.4, -4.6), MARBLE.lightened(0.35), 10)
		for ring: float in [1.2, 4.0]:
			poly.cone(0.5, 0.5, 0.12, Vector3(x, ring, -4.6), PartyTheme.GOLD, 10)
	# Sprossen zwischen den Säulen, Brüstung
	poly.block(Vector3(34, 0.9, 0.5), Vector3(0, 0.45, -4.9), MARBLE)
	poly.block(Vector3(34, 0.12, 0.6), Vector3(0, 0.95, -4.9), PartyTheme.GOLD.darkened(0.1))
	for i in 34:
		poly.block(Vector3(0.07, 10, 0.07), Vector3((i - 16.5) * 1.0, 5.5, -5.4), Color(0.16, 0.14, 0.26))
	# Zimmerpflanzen und ein goldenes Sparschwein an den Seiten
	for side: float in [-1.0, 1.0]:
		var pot := Vector3(side * 8.6, 0, -1.0)
		poly.cone(0.42, 0.6, 0.8, pot, Color(0.7, 0.36, 0.28), 8)
		for k in 9:
			var a := k * 2.4
			poly.cone(0.16, 0.0, 1.5 + (k % 3) * 0.35, pot + Vector3(cos(a), 1.6, sin(a)) * 0.45, Color(0.28, 0.58, 0.32), 4, Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
	# Zettel, die auf dem Boden liegen
	for i in 26:
		poly.block(Vector3(0.3, 0.012, 0.2), Vector3(rng.randf_range(-9, 9), 0.02 + i * 0.0005, rng.randf_range(-3.5, 0.2)), Color(0.95, 0.94, 0.9), Vector3(0, rng.randf() * TAU, 0))
	poly.commit(self, false)
	_pig(Vector3(-7.7, 0.94, COUNTER_Z), 1.0)
	_pig(Vector3(7.7, 0.94, COUNTER_Z), -1.0)


func _counter() -> void:
	var poly := LowPoly.new(52)
	poly.block(Vector3(17, 0.9, 0.9), Vector3(0, 0.45, COUNTER_Z), WOOD)
	poly.block(Vector3(17.3, 0.1, 1.15), Vector3(0, 0.9, COUNTER_Z), WOOD.lightened(0.2))
	poly.block(Vector3(17.3, 0.04, 1.2), Vector3(0, 0.85, COUNTER_Z), PartyTheme.GOLD)
	poly.block(Vector3(17.2, 0.1, 1.0), Vector3(0, 0.05, COUNTER_Z), PartyTheme.GOLD.darkened(0.15))
	poly.commit(self)
	var band := QuadMesh.new()
	band.size = Vector2(16.8, 0.5)
	_ticker.shader = TickerShader
	var node := MeshInstance3D.new()
	node.mesh = band
	node.material_override = _ticker
	node.position = Vector3(0, 0.46, COUNTER_Z + 0.47)
	add_child(node)


func _pig(at: Vector3, face: float) -> void:
	var poly := LowPoly.new(53)
	var gold := Color(1.0, 0.74, 0.28)
	poly.rock(Vector3(0.5, 0.38, 0.36), at + Vector3(0, 0.48, 0), gold, 0.0, 10)
	poly.rock(Vector3(0.24, 0.24, 0.24), at + Vector3(face * 0.42, 0.56, 0.02), gold, 0.0, 8)
	poly.cone(0.12, 0.1, 0.12, at + Vector3(face * 0.6, 0.52, 0.02), gold.lightened(0.25), 8, Vector3(0, 0, -face * PI / 2.0))
	poly.block(Vector3(0.24, 0.02, 0.05), at + Vector3(0, 0.86, 0), WOOD.darkened(0.5))
	for z: float in [-1.0, 1.0]:
		poly.cone(0.09, 0.0, 0.16, at + Vector3(face * 0.36, 0.74, z * 0.13), gold.darkened(0.1), 4)
		poly.block(Vector3(0.05, 0.06, 0.03), at + Vector3(face * 0.54, 0.64, z * 0.13 + 0.03), Color(0.1, 0.07, 0.08))
		for x: float in [-1.0, 1.0]:
			poly.cone(0.09, 0.1, 0.2, at + Vector3(x * 0.26, 0, z * 0.18), gold.darkened(0.12), 6)
	poly.commit(self)
