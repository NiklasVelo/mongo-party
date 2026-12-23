extends Node3D
## Kulisse von Mongo-Taktik: ein Burghof beim Turnier. Gepflasterter Platz um das eigene Brett, Rahmen mit
## goldenen Ecken, Fackeln, hinten Burgmauer mit Tor, Türmen, wehenden Fahnen in den Farben der Banden und
## Publikum, das nach einem Kampf hüpft; dahinter Wald und Berge. Jede Runde ist es später am Tag (MOODS):
## Mittag, Abendrot, Nacht mit Fackelschein.
## Reine Anzeige, alles aus Code; fast alles steckt in wenigen Netzen (bruecken_poly.gd).

const Poly := preload("res://minigames/brueckenbauer/bruecken_poly.gd")
const Rules := preload("res://minigames/mongo_taktik/taktik_rules.gd")
const Battle := preload("res://minigames/mongo_taktik/taktik_battle.gd")

## Stimmung je Runde: Sonnenfarbe, Stärke, Umgebungslicht, Stärke, Himmel, Fackellicht
const MOODS: Array = [
	[Color(1.0, 0.95, 0.86), 1.15, Color(0.62, 0.68, 0.8), 0.8, Color(0.45, 0.68, 0.95), 0.0],
	[Color(1.0, 0.66, 0.4), 1.1, Color(0.72, 0.56, 0.66), 0.75, Color(0.98, 0.6, 0.42), 1.2],
	[Color(0.62, 0.7, 1.0), 0.75, Color(0.46, 0.46, 0.76), 0.85, Color(0.1, 0.1, 0.27), 3.2],
]
const WALL_Z := -17.0
const TORCHES: Array[Vector3] = [Vector3(-6.35, 0.0, -5.5), Vector3(6.35, 0.0, -5.5), Vector3(-6.35, 0.0, 5.4), Vector3(6.35, 0.0, 5.4)]
const CROWD_ROWS := 3
const MOOD_TIME := 1.6

var _sun: DirectionalLight3D
var _env: Environment
var _flames: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _flags: Array[Node3D] = []
var _crowd: Array[Node3D] = []
var _time := 0.0
var _cheer := 0.0
var _mood: Array = MOODS[0].duplicate()
var _goal := 0
var _rng := RandomNumberGenerator.new()


## homes: Mitten aller Bretter (das eigene im Ursprung).
func build(sun: DirectionalLight3D, env: Environment, homes: Array) -> void:
	_sun = sun
	_env = env
	_rng.seed = 2768
	var near := Poly.new()
	_plaza(near)
	for home: Vector3 in homes:
		_frame(near, home, home == Vector3.ZERO)
	_garden(near, homes)
	near.commit(self)
	var far := Poly.new()
	_castle(far)
	_forest(far)
	far.commit(self, false)
	for spot in TORCHES:
		_torch(spot)
	_banners()
	_audience()
	_apply_mood()


func set_round(index: int) -> void:
	_goal = clampi(index, 0, MOODS.size() - 1)


func cheer(seconds := 3.0) -> void:
	_cheer = seconds


func _process(delta: float) -> void:
	_time += delta
	_cheer = maxf(0.0, _cheer - delta)
	var step := minf(1.0, delta / MOOD_TIME * 2.5)
	var goal: Array = MOODS[_goal]
	for i in _mood.size():
		_mood[i] = lerp(_mood[i], goal[i], step)
	_apply_mood()
	for i in _flames.size():
		var flicker := 1.0 + 0.16 * sin(_time * 13.0 + i * 2.1) + 0.1 * sin(_time * 23.0 + i)
		_flames[i].scale = Vector3(2.0 - flicker, flicker, 2.0 - flicker)
		_lights[i].light_energy = _mood[5] * (0.85 + 0.15 * flicker)
	for i in _flags.size():
		_flags[i].rotation.y = 0.16 * sin(_time * 2.2 + i * 0.9)
		_flags[i].rotation.x = 0.06 * sin(_time * 3.1 + i * 1.7)
	for i in _crowd.size():
		var hop := absf(sin(_time * (7.0 if _cheer > 0.0 else 1.6) + i * 1.3))
		_crowd[i].position.y = hop * (0.5 if _cheer > 0.0 else 0.07)


func _apply_mood() -> void:
	if _sun:
		_sun.light_color = _mood[0]
		_sun.light_energy = _mood[1]
	if _env:
		_env.ambient_light_color = _mood[2]
		_env.ambient_light_energy = _mood[3]
		_env.background_color = _mood[4]


func _shade(color: Color, by := 0.07) -> Color:
	return color.lightened(_rng.randf_range(0.0, by)) if _rng.randf() < 0.5 else color.darkened(_rng.randf_range(0.0, by))


## Pflaster um das eigene Brett und der Weg zum Tor.
func _plaza(poly: Poly) -> void:
	var stone := Color(0.56, 0.53, 0.52)
	for ix in 12:
		for iz in 13:
			var pos := Vector3((ix - 5.5) * 1.5, -0.05, (iz - 5.6) * 1.5)
			var edge := Vector2(pos.x / 9.0, pos.z / 10.5).length()
			if (absf(pos.x) < 5.0 and absf(pos.z) < 4.2) or edge > 1.0 + _rng.randf_range(-0.08, 0.08):
				continue # unter dem Brett bzw. ausgefranster Rand
			poly.block(Vector3(1.42, 0.08, 1.42), pos, _shade(stone), Vector3(0.0, _rng.randf_range(-0.04, 0.04), 0.0))
	for i in 7:
		poly.block(Vector3(3.2, 0.06, 0.95), Vector3(_rng.randf_range(-0.15, 0.15), -0.04, -10.0 - i), _shade(stone.darkened(0.06)))


## Rahmen um ein Brett, beim eigenen mit goldenen Eckpfosten.
func _frame(poly: Poly, at: Vector3, own: bool) -> void:
	var half := Vector2(Rules.COLS, Rules.ROWS * 2) * Battle.CELL * 0.5
	var wood := Color(0.34, 0.2, 0.12)
	for side: float in [-1.0, 1.0]:
		var color := Color(0.25, 0.42, 0.72) if side > 0.0 else Color(0.68, 0.24, 0.24)
		poly.block(Vector3(half.x * 2.0 + 0.7, 0.22, 0.3), at + Vector3(0.0, 0.02, side * (half.y + 0.19)), wood)
		for x: float in [-1.0, 1.0]:
			poly.block(Vector3(0.3, 0.22, half.y), at + Vector3(x * (half.x + 0.19), 0.02, side * half.y * 0.5), color)
			var corner := at + Vector3(x * (half.x + 0.19), 0.0, side * (half.y + 0.19))
			poly.block(Vector3(0.46, 0.32, 0.46), corner + Vector3.UP * 0.06, Color(0.95, 0.72, 0.22) if own else wood.lightened(0.2))
			if own:
				poly.cone(0.17, 0.0, 0.3, corner + Vector3.UP * 0.22, Color(1.0, 0.85, 0.4), 4)
	# Bank: Beine und Lehne vorn
	for x: float in [-1.0, 1.0]:
		poly.block(Vector3(0.22, 0.3, 1.4), at + Vector3(x * (half.x + 0.12), 0.02, 6.3), wood.lightened(0.08))


## Zwischen den Brettern: Hecken, Blumen, Fässer. Nichts dort, wo Spielerfiguren stehen.
func _garden(poly: Poly, homes: Array) -> void:
	for home: Vector3 in homes:
		for i in 26:
			var side := -1.0 if i % 2 == 0 else 1.0
			var at := home + Vector3(side * _rng.randf_range(7.4, 9.4), -0.02, _rng.randf_range(-8.5, 7.5))
			if side < 0.0 and at.z > 1.2 and at.z < 5.6: # Platz der Figur
				continue
			match i % 4:
				0:
					poly.rock(Vector3(0.55, 0.45, 0.5), at + Vector3.UP * 0.2, _shade(Color(0.24, 0.5, 0.24)), _rng, 0.18, 6)
				1:
					poly.cone(0.03, 0.03, 0.32, at, Color(0.3, 0.55, 0.25), 4)
					poly.cone(0.02, 0.15, 0.13, at + Vector3.UP * 0.3, [Color(1, 0.5, 0.7), Color(1, 0.85, 0.3), Color(0.75, 0.6, 1)][i % 3], 5)
				2:
					poly.rock(Vector3(0.3, 0.2, 0.26), at, _shade(Color(0.55, 0.53, 0.52)), _rng)
				3:
					for k in 4:
						poly.cone(0.04, 0.0, 0.42, at, Color(0.3, 0.6, 0.28), 3, Vector3(0.5 * cos(k * 1.57), 0, 0.5 * sin(k * 1.57)))
	for spot: Vector3 in [Vector3(8.3, 0, -3.2), Vector3(9.0, 0, -2.5), Vector3(-8.4, 0, -4.2)]:
		for ring: Array in [[0.36, 0.46, 0.0], [0.46, 0.36, 0.45]]:
			poly.cone(ring[0], ring[1], 0.45, spot + Vector3.UP * ring[2], Color(0.5, 0.32, 0.18), 9)
		poly.cone(0.47, 0.47, 0.08, spot + Vector3.UP * 0.41, Color(0.3, 0.3, 0.34), 9)


func _castle(poly: Poly) -> void:
	var stone := Color(0.6, 0.57, 0.6)
	var width := 44.0
	for side: float in [-1.0, 1.0]:
		for i in 9: # Mauer aus Blöcken, in der Mitte bleibt das Tor frei
			for row in 3:
				poly.block(Vector3(width / 18.0 - 0.05, 1.3, 1.6), Vector3(side * (3.3 + (i + 0.5) * width / 18.0), 0.65 + row * 1.33, WALL_Z), _shade(stone, 0.05))
			for k in 2:
				poly.block(Vector3(0.75, 0.8, 1.7), Vector3(side * (3.3 + (i + 0.25 + k * 0.5) * width / 18.0), 4.4, WALL_Z), _shade(stone, 0.05))
		for tower: float in [3.6, 26.0]:
			var at := Vector3(side * tower, 0.0, WALL_Z)
			poly.cone(1.75, 1.6, 6.2, at, _shade(stone.darkened(0.04), 0.03), 9)
			poly.cone(2.0, 2.0, 0.6, at + Vector3.UP * 6.2, stone.lightened(0.08), 9)
			poly.cone(2.2, 0.0, 2.8, at + Vector3.UP * 6.8, Color(0.55, 0.24, 0.34), 9)
			poly.block(Vector3(0.4, 0.9, 0.1), at + Vector3(0.0, 4.2, 1.68), Color(1.0, 0.82, 0.4))
	# Torbogen mit halb offenem Fallgitter
	poly.block(Vector3(4.4, 1.7, 1.9), Vector3(0.0, 5.1, WALL_Z), stone.darkened(0.06))
	poly.block(Vector3(4.2, 4.6, 0.3), Vector3(0.0, 2.2, WALL_Z - 0.9), Color(0.16, 0.13, 0.18))
	for i in 6:
		poly.block(Vector3(0.12, 2.2, 0.12), Vector3((i - 2.5) * 0.65, 3.4, WALL_Z + 0.4), Color(0.3, 0.28, 0.33))
	# Tribünen links und rechts vor der Mauer
	for side: float in [-1.0, 1.0]:
		for row in CROWD_ROWS:
			poly.block(Vector3(13.0, 0.55 + row * 0.55, 1.1), Vector3(side * 12.0, (0.55 + row * 0.55) * 0.5, -12.0 - row * 1.1),
					Color(0.52, 0.34, 0.2).darkened(row * 0.05))


func _forest(poly: Poly) -> void:
	for i in 90:
		var x := _rng.randf_range(-62.0, 62.0)
		var at := Vector3(x, -0.1, _rng.randf_range(WALL_Z - 26.0, WALL_Z - 5.0))
		var h := _rng.randf_range(4.5, 8.0)
		var green := Color(0.15, 0.4, 0.24).lerp(Color(0.3, 0.5, 0.2), _rng.randf())
		poly.cone(h * 0.05, h * 0.04, h * 0.3, at, Color(0.4, 0.27, 0.17), 5)
		for k in 3:
			poly.cone(h * (0.27 - k * 0.065), 0.0, h * 0.42, at + Vector3.UP * h * (0.2 + k * 0.2), green.lightened(k * 0.07), 7, Vector3(0, k * 0.6, 0))
	for i in 11:
		var h := _rng.randf_range(16.0, 30.0)
		var at := Vector3(lerpf(-95.0, 95.0, (i + _rng.randf() * 0.6) / 11.0), -4.0, -78.0 - _rng.randf_range(0.0, 14.0))
		poly.cone(h * 0.8, h * 0.22, h * 0.7, at, _shade(Color(0.45, 0.5, 0.62)), 7)
		poly.cone(h * 0.22, 0.0, h * 0.28, at + Vector3.UP * h * 0.7, Color(0.94, 0.96, 1.0), 7)


func _torch(spot: Vector3) -> void:
	var poly := Poly.new()
	poly.cone(0.16, 0.12, 0.2, spot, Color(0.35, 0.33, 0.38), 6)
	poly.cone(0.06, 0.06, 1.5, spot, Color(0.4, 0.26, 0.15), 5)
	poly.cone(0.1, 0.2, 0.28, spot + Vector3.UP * 1.45, Color(0.3, 0.28, 0.32), 6)
	poly.commit(self)
	var flame := Node3D.new()
	flame.position = spot + Vector3.UP * 1.7
	add_child(flame)
	for layer: Array in [[0.17, 0.55, Color(2.6, 0.95, 0.2)], [0.1, 0.36, Color(3.0, 2.1, 0.6)]]:
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = layer[0]
		mesh.top_radius = 0.0
		mesh.height = layer[1]
		mesh.radial_segments = 6
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = layer[2]
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position.y = layer[1] * 0.5
		flame.add_child(node)
	_flames.append(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.28)
	light.omni_range = 9.0
	light.light_energy = 0.0
	light.position = spot + Vector3.UP * 2.1
	add_child(light)
	_lights.append(light)


## Lange Fahnen an der Mauer, je Bande eine Farbe und immer wieder von vorn.
func _banners() -> void:
	for i in 8:
		var x := (3.2 + (i / 2 + 0.5) * 4.6) * (-1.0 if i % 2 == 0 else 1.0)
		var flag := Node3D.new()
		flag.position = Vector3(x, 4.0, WALL_Z + 0.95)
		add_child(flag)
		var color: Color = Rules.Units.BAND_COLORS[Rules.Units.BANDS[(i / 2 + i % 2 * 2) % 4]]
		var poly := Poly.new()
		poly.block(Vector3(1.6, 0.1, 0.1), Vector3.ZERO, Color(0.9, 0.7, 0.25))
		poly.block(Vector3(1.4, 2.0, 0.05), Vector3(0.0, -1.0, 0.0), color.darkened(0.12))
		poly.block(Vector3(0.4, 2.0, 0.07), Vector3(0.0, -1.0, 0.0), color.lightened(0.25))
		for s: float in [-1.0, 1.0]:
			poly.tri(Vector3(s * 0.7, -2.0, 0.03), Vector3(0.0, -2.0, 0.03) if s > 0.0 else Vector3(-0.35, -2.5, 0.03),
					Vector3(0.35, -2.5, 0.03) if s > 0.0 else Vector3(0.0, -2.0, 0.03), color.darkened(0.12))
		poly.commit(flag, false)
		_flags.append(flag)


## Publikum auf den Tribünen: kleine Klotzmongos in sechs Gruppen, die versetzt wippen.
func _audience() -> void:
	var groups: Array[Poly] = []
	for i in 6:
		groups.append(Poly.new())
	for side: float in [-1.0, 1.0]:
		for row in CROWD_ROWS:
			for i in 14:
				if _rng.randf() < 0.12:
					continue
				var at := Vector3(side * (12.0 + (i - 6.5) * 0.9) + _rng.randf_range(-0.12, 0.12), 0.55 + row * 0.55, -12.0 - row * 1.1)
				var color := Color.from_hsv(_rng.randf(), 0.55, 0.88)
				var poly := groups[_rng.randi_range(0, groups.size() - 1)]
				poly.block(Vector3(0.5, 0.62, 0.32), at + Vector3.UP * 0.31, color)
				poly.block(Vector3(0.4, 0.38, 0.38), at + Vector3.UP * 0.84, color.lightened(0.18))
				for eye: float in [-0.1, 0.1]:
					poly.block(Vector3(0.08, 0.1, 0.03), at + Vector3(eye, 0.88, 0.2), Color(0.05, 0.05, 0.08))
				if _rng.randf() < 0.35: # Arme hoch
					for arm: float in [-0.32, 0.32]:
						poly.block(Vector3(0.12, 0.5, 0.12), at + Vector3(arm, 0.85, 0.0), color.darkened(0.1), Vector3(0.0, 0.0, -arm))
	for poly in groups:
		var node := Node3D.new()
		add_child(node)
		poly.commit(node, false)
		_crowd.append(node)
