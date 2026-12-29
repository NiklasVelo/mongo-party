extends RefCounted
## Turm und Kern der Liga der Mongos, nur Anzeige. Man sieht ihnen an, wie es ihnen geht:
##   Turm: ab 66 % Risse, ab 33 % Flammen und Rauch, dann stürzt er ein und bleibt als Trümmerhaufen liegen
##   Kern: dreht sich, solange der eigene Turm steht unter einer Schutzkuppel; fällt der Turm, zerspringt sie. Am Ende
##         zerbricht der Kristall.
## Die Sonnenseite trägt eine Strahlenkrone, die Mondseite eine Sichel: Auch ohne Farbe erkennt man, wem was gehört.
##
## watch(einheit) verbindet mit dem Leben (MobaUnit), fall() lässt einstürzen. Die Formen entstehen beim Laden, danach
## werden nur noch Knoten bewegt.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const ShieldShader := preload("res://minigames/liga_der_mongos/moba/moba_schild.gdshader")

const SUN_STONE := Color(0.88, 0.75, 0.54)
const MOON_STONE := Color(0.48, 0.55, 0.75)
const GOLD := Color(0.98, 0.74, 0.25)
const SILVER := Color(0.74, 0.86, 0.96)
const SOOT := Color(0.09, 0.08, 0.1)
const CRACKED := 0.66
const BURNING := 0.33


## Gemeinsames: Trümmer, Risse, Aufblitzen bei Treffern.
class Building extends Node3D:
	const GRAVITY := 20.0
	var team := 0
	var color := Color.WHITE
	var stone := SUN_STONE
	var metal := GOLD
	var unit: RefCounted
	var fallen := false
	var _whole: Node3D # alles, was beim Einsturz verschwindet
	var _cracks: MeshInstance3D
	var _wrecked: MeshInstance3D # bleibt liegen
	var _chunks: Array = [] # [Knoten, Geschwindigkeit, Drehung]
	var _flash := 0.0
	var _last_hp := -1.0
	var _time := 0.0

	func _begin(p_team: int, p_color: Color) -> void:
		team = p_team
		color = p_color
		stone = SUN_STONE if team == 0 else MOON_STONE
		metal = GOLD if team == 0 else SILVER
		_whole = Node3D.new()
		add_child(_whole)

	func watch(p_unit: RefCounted) -> void:
		unit = p_unit

	func share() -> float:
		return clampf(unit.hp / unit.max_hp, 0.0, 1.0) if unit else 1.0

	## Dunkle Zacken knapp vor der Wand, von oben nach unten.
	func _make_cracks(radius: float, from: float, to: float) -> void:
		var poly := LowPoly.new(9)
		for k in 5:
			var turn := TAU * k / 5.0 + 0.3
			var y := to
			while y > from:
				var tall := poly.rng.randf_range(0.28, 0.5)
				turn += poly.rng.randf_range(-0.16, 0.16)
				var way := Vector3(sin(turn), 0, cos(turn))
				poly.block(Vector3(0.09, tall, 0.05), way * (radius + (to - y) * 0.06) + Vector3.UP * (y - tall * 0.5), SOOT,
						Vector3(0, turn, poly.rng.randf_range(-0.6, 0.6)))
				y -= tall * 0.8
		_cracks = poly.commit(_whole, false)
		_cracks.visible = false

	## Vorrat an Brocken; sie fliegen erst beim Einsturz.
	func _make_chunks(count: int, size: float, tones: Array) -> void:
		for i in count:
			var poly := LowPoly.new(20 + i)
			poly.rock(Vector3(0.5, 0.4, 0.45) * size * poly.rng.randf_range(0.7, 1.3), Vector3.ZERO, tones[i % tones.size()], 0.25, 6)
			var node := poly.commit(self)
			node.visible = false
			_chunks.append([node, Vector3.ZERO, Vector3.ZERO, 0.0])

	func _throw_chunks(height: float, power: float) -> void:
		for i in _chunks.size():
			var turn := TAU * i / _chunks.size() + 0.4 * (i % 3)
			var node: Node3D = _chunks[i][0]
			node.visible = true
			node.position = Vector3(sin(turn) * 0.5, height * (0.25 + 0.75 * ((i * 5) % _chunks.size()) / _chunks.size()), cos(turn) * 0.5)
			_chunks[i][1] = Vector3(sin(turn), 0.9 + 0.25 * (i % 4), cos(turn)) * power * (0.7 + 0.12 * (i % 5))
			_chunks[i][2] = Vector3(3.0 + i % 4, 2.0, 4.0 - i % 3)
			_chunks[i][3] = 1.6 + 0.1 * i

	func _move_chunks(delta: float) -> void:
		for chunk: Array in _chunks:
			var node: Node3D = chunk[0]
			if not node.visible:
				continue
			chunk[3] -= delta
			if chunk[3] < 0.0:
				node.scale = Vector3.ONE * maxf(0.01, 1.0 + chunk[3] * 2.0)
				node.visible = chunk[3] > -0.5
			chunk[1].y -= GRAVITY * delta
			node.position += chunk[1] * delta
			node.rotation += chunk[2] * delta
			if node.position.y < 0.15:
				node.position.y = 0.15
				chunk[1] = Vector3(chunk[1].x * 0.5, absf(chunk[1].y) * 0.25, chunk[1].z * 0.5)
				chunk[2] *= 0.5

	## Leben verfolgen: Treffer blitzen kurz auf. Gibt den Anteil zurück.
	func _follow(delta: float) -> float:
		_time += delta
		var now := share()
		if _last_hp >= 0.0 and now < _last_hp - 0.001:
			_flash = 1.0
		_last_hp = now
		_flash = maxf(0.0, _flash - delta * 5.0)
		return now


class Tower extends Building:
	const TOP := 3.9
	const ORB := 5.0
	var _crown: Node3D
	var _orb: MeshInstance3D
	var _orb_material: StandardMaterial3D
	var _fire: Node3D
	var _smoke: CPUParticles3D
	var _recoil := 0.0

	func build(p_team: int, p_color: Color) -> void:
		_begin(p_team, p_color)
		var poly := LowPoly.new(31)
		poly.cone(1.4, 1.35, 0.3, Vector3.ZERO, stone.darkened(0.2), 10)
		poly.cone(1.25, 1.12, 0.4, Vector3(0, 0.3, 0), stone.darkened(0.06), 10)
		for layer in 5: # Schaft aus Steinlagen, jede etwas verdreht
			poly.cone(1.0 - layer * 0.05, 0.96 - layer * 0.05, 0.55, Vector3(0, 0.7 + layer * 0.56, 0),
					stone.lightened(0.05 * (layer % 2)), 8, Vector3(0, layer * 0.2, 0))
		poly.cone(0.84, 0.84, 0.16, Vector3(0, 1.75, 0), metal, 8)
		for k in 4: # Banner in Teamfarbe rundum
			var turn := TAU * k / 4.0
			var way := Vector3(sin(turn), 0, cos(turn))
			poly.block(Vector3(0.52, 1.15, 0.05), way * 0.93 + Vector3(0, 2.55, 0), color.darkened(0.1), Vector3(-0.09, turn, 0))
			poly.block(Vector3(0.52, 0.1, 0.07), way * 0.93 + Vector3(0, 2.2, 0), Color.WHITE.lerp(color, 0.2), Vector3(-0.09, turn, 0))
		poly.commit(_whole)
		_make_cracks(0.98, 0.8, 3.4)
		_crown = Node3D.new()
		_crown.position.y = 3.5
		_whole.add_child(_crown)
		var top := LowPoly.new(32)
		top.cone(0.8, 1.35, 0.45, Vector3.ZERO, stone, 8)
		top.cone(1.4, 1.4, 0.16, Vector3(0, 0.45, 0), metal, 8)
		if team == 0: # Strahlenkrone
			for k in 8:
				var turn := TAU * k / 8.0
				top.cone(0.26, 0.0, 0.95, Vector3(sin(turn), 0, cos(turn)) * 1.12 + Vector3(0, 0.58, 0), metal, 4, Vector3(cos(turn) * 0.42, 0, -sin(turn) * 0.42))
		else: # Mondsichel: zwei Hörner aus Gliedern
			for side: float in [-1.0, 1.0]:
				for k in 6:
					var a := 0.15 + k * 0.28
					var thick := 0.36 - k * 0.05
					top.block(Vector3(thick, 0.42, thick), Vector3(side * sin(a) * 1.15, 1.72 - cos(a) * 1.15, 0), metal, Vector3(0, 0, side * (PI / 2.0 - a) * -1.0))
		top.commit(_crown)
		_orb_material = StandardMaterial3D.new()
		_orb_material.albedo_color = color
		_orb_material.emission_enabled = true
		_orb_material.emission = color
		_orb_material.emission_energy_multiplier = 1.4
		var ball := LowPoly.new(33)
		ball.rock(Vector3.ONE * 0.52, Vector3.ZERO, Color.WHITE, 0.06, 8)
		_orb = ball.commit(_whole, false, _orb_material)
		_orb.position.y = ORB
		# Brand (unter 33 %)
		var blaze := LowPoly.new(34)
		for k in 5:
			var turn := TAU * k / 5.0
			blaze.cone(0.24, 0.0, 0.8 + 0.2 * (k % 2), Vector3(sin(turn), 0, cos(turn)) * 0.95, Color(1.0, 0.55 + 0.1 * (k % 2), 0.15), 5)
		_fire = blaze.commit(_whole, false, LowPoly.glow_material())
		_fire.position.y = 4.0
		_fire.visible = false
		_smoke = _make_smoke()
		_whole.add_child(_smoke)
		# Trümmerhaufen, bleibt nach dem Einsturz stehen (das Hindernis bleibt ja auch)
		var rest := LowPoly.new(35)
		rest.cone(1.4, 1.35, 0.3, Vector3.ZERO, stone.darkened(0.25), 10)
		rest.cone(0.98, 0.7, 0.8, Vector3(0, 0.3, 0), stone.darkened(0.1), 7)
		for k in 7:
			var turn := TAU * k / 7.0
			rest.rock(Vector3(0.42, 0.3, 0.36), Vector3(sin(turn), 0, cos(turn)) * 0.95 + Vector3(0, 0.3, 0), stone.darkened(0.05 * (k % 3)), 0.25, 6)
		rest.block(Vector3(0.9, 0.12, 0.3), Vector3(0.3, 1.1, 0.3), metal.darkened(0.15), Vector3(0.4, 0.7, 0.3))
		_wrecked = rest.commit(self)
		_wrecked.visible = false
		_make_chunks(16, 1.0, [stone, stone.darkened(0.15), metal, color.darkened(0.1)])

	func _make_smoke() -> CPUParticles3D:
		var smoke := CPUParticles3D.new()
		smoke.emitting = false
		smoke.amount = 14
		smoke.lifetime = 2.2
		var puff := SphereMesh.new()
		puff.radius = 0.3
		puff.height = 0.6
		puff.radial_segments = 7
		puff.rings = 4
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		puff.material = mat
		smoke.mesh = puff
		smoke.color = Color(0.2, 0.19, 0.22)
		smoke.direction = Vector3.UP
		smoke.spread = 18.0
		smoke.gravity = Vector3(0.4, 0.7, 0)
		smoke.initial_velocity_min = 0.8
		smoke.initial_velocity_max = 1.6
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.6
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.35))
		grow.add_point(Vector2(0.4, 1))
		grow.add_point(Vector2(1, 0))
		smoke.scale_amount_curve = grow
		smoke.position.y = 4.2
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return smoke

	## Mündung für Geschosse (Weltkoordinaten).
	func muzzle() -> Vector3:
		return global_position + Vector3.UP * ORB

	func shoot() -> void:
		_recoil = 1.0

	func fall() -> void:
		if fallen:
			return
		fallen = true
		_whole.visible = false
		_smoke.emitting = false
		_wrecked.visible = true
		_throw_chunks(4.4, 3.6)

	func _process(delta: float) -> void:
		var now := _follow(delta)
		_move_chunks(delta)
		if fallen:
			return
		_recoil = maxf(0.0, _recoil - delta * 3.5)
		_cracks.visible = now < CRACKED
		var burning := now < BURNING
		if burning != _fire.visible:
			_fire.visible = burning
			_smoke.emitting = burning
			_crown.rotation.z = 0.14 if burning else 0.0
		if burning:
			_fire.scale = Vector3(1.0, 1.0 + 0.25 * sin(_time * 14.0), 1.0)
			_fire.rotation.y = _time * 0.7
		if team == 0:
			_crown.rotation.y = _time * 0.25
		_orb.position.y = ORB + 0.12 * sin(_time * 2.0) - 0.3 * _recoil
		_orb.rotation.y = _time * 1.2
		_orb.scale = Vector3.ONE * (1.0 + 0.45 * _recoil + 0.15 * _flash)
		_orb_material.emission_energy_multiplier = 0.9 + 0.35 * sin(_time * 2.4) + 2.2 * _recoil + 1.5 * _flash


class Core extends Building:
	const HOVER := 2.75
	var _crystal: MeshInstance3D
	var _material: StandardMaterial3D
	var _ring: Node3D
	var _dome: MeshInstance3D
	var _dome_material: ShaderMaterial
	var _open := 0.0
	var _guarded := true

	func build(p_team: int, p_color: Color) -> void:
		_begin(p_team, p_color)
		var poly := LowPoly.new(41)
		poly.cone(2.3, 2.2, 0.28, Vector3.ZERO, stone.darkened(0.2), 12)
		poly.cone(1.9, 1.8, 0.28, Vector3(0, 0.28, 0), stone, 12)
		poly.cone(1.45, 1.25, 0.42, Vector3(0, 0.56, 0), stone.lightened(0.08), 12)
		poly.cone(1.3, 1.3, 0.1, Vector3(0, 0.96, 0), metal, 12)
		for k in 6: # Krallen, die den Kristall halten
			var turn := TAU * k / 6.0
			var way := Vector3(sin(turn), 0, cos(turn))
			poly.block(Vector3(0.22, 0.95, 0.26), way * 1.35 + Vector3(0, 1.3, 0), metal, Vector3(0.28, turn, 0))
			poly.block(Vector3(0.18, 0.5, 0.2), way * 1.28 + Vector3(0, 1.95, 0), metal.lightened(0.1), Vector3(-0.35, turn, 0))
		add_child_mesh(poly)
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.emission_enabled = true
		_material.emission = color
		_material.emission_energy_multiplier = 0.5
		var gem := LowPoly.new(42)
		var light := color.lightened(0.25)
		if team == 0: # Sonnenkristall: kurzer Stern mit Zacken
			gem.cone(0.85, 0.0, 1.1, Vector3(0, 0.0, 0), light, 8)
			gem.cone(0.0, 0.85, 1.1, Vector3(0, -1.1, 0), color, 8)
			for k in 8:
				var turn := TAU * k / 8.0
				gem.cone(0.26, 0.0, 0.7, Vector3(sin(turn), 0, cos(turn)) * 0.72, GOLD.lightened(0.15), 4, Vector3(PI / 2.0 * cos(turn), 0, -PI / 2.0 * sin(turn)))
		else: # Mondkristall: hoher Splitter
			gem.cone(0.72, 0.0, 1.5, Vector3(0, 0.0, 0), light, 6)
			gem.cone(0.0, 0.72, 1.2, Vector3(0, -1.2, 0), color, 6)
			for k in 3:
				var turn := TAU * k / 3.0
				gem.cone(0.2, 0.0, 0.7, Vector3(sin(turn), 0, cos(turn)) * 0.85, light, 5)
				gem.cone(0.0, 0.2, 0.4, Vector3(sin(turn), 0, cos(turn)) * 0.85 + Vector3(0, -0.4, 0), color, 5)
		_crystal = gem.commit(_whole, true, _material)
		_crystal.position.y = HOVER
		_crystal.scale = Vector3.ONE * 1.15
		_ring = Node3D.new()
		_ring.position.y = HOVER
		_whole.add_child(_ring)
		var orbit := LowPoly.new(43)
		for k in 18:
			if k % 6 == 5:
				continue
			var turn := TAU * k / 18.0
			orbit.block(Vector3(0.5, 0.1, 0.16), Vector3(sin(turn), 0, cos(turn)) * 1.62, metal, Vector3(0, turn, 0))
		orbit.commit(_ring, false)
		# Schutzkuppel
		var shell := SphereMesh.new()
		shell.radius = 2.75
		shell.height = 5.5
		shell.radial_segments = 32
		shell.rings = 16
		_dome_material = ShaderMaterial.new()
		_dome_material.shader = ShieldShader
		_dome_material.set_shader_parameter(&"tint", color.lerp(Color.WHITE, 0.25))
		_dome_material.set_shader_parameter(&"cells", 7.0)
		shell.material = _dome_material
		_dome = MeshInstance3D.new()
		_dome.mesh = shell
		_dome.position.y = 1.3
		_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_whole.add_child(_dome)
		_make_chunks(22, 0.85, [color, light, metal, stone])

	func add_child_mesh(poly: LowPoly) -> void:
		poly.commit(self) # der Sockel bleibt auch nach dem Ende stehen

	## Wo der Kristall schwebt (Weltkoordinaten), für Kamera und Geschosse.
	func heart() -> Vector3:
		return global_position + Vector3.UP * HOVER

	## Der eigene Turm ist gefallen: Die Kuppel löst sich auf.
	func unlock() -> void:
		_guarded = false

	func fall() -> void:
		if fallen:
			return
		fallen = true
		_whole.visible = false
		_throw_chunks(3.6, 6.0)

	func _process(delta: float) -> void:
		var now := _follow(delta)
		_move_chunks(delta)
		if fallen:
			return
		if not _guarded and _dome.visible:
			_open = minf(1.0, _open + delta * 1.4)
			_dome_material.set_shader_parameter(&"open", _open)
			_dome.scale = Vector3.ONE * (1.0 + 0.12 * _open)
			_dome.visible = _open < 1.0
		# Je weniger Leben, desto unruhiger
		var panic := 1.0 - now
		_crystal.rotation.y += delta * (0.6 + 3.0 * panic)
		_crystal.position = Vector3(sin(_time * 31.0) * 0.05 * panic, HOVER + 0.14 * sin(_time * 1.7), cos(_time * 27.0) * 0.05 * panic)
		_crystal.scale = Vector3.ONE * (1.15 + 0.12 * _flash)
		_ring.rotation = Vector3(0.18 * sin(_time * 0.8), -_time * 0.8, 0.18 * cos(_time * 0.6))
		_material.emission_energy_multiplier = 0.42 + 0.16 * sin(_time * (2.0 + 7.0 * panic)) + 1.6 * _flash
