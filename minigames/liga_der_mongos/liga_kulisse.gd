extends Node3D
## Kulisse der Liga der Mongos, „Sonne gegen Mond“: eine schwebende Insel über einem Wolkenmeer. Links der Sonnentempel
## (warmer Sandstein, Sonnenblumen, Feuerschalen), rechts der Mondgarten (blauer Stein, Leuchtpilze, Kristalle), hinten je
## eine Tribüne mit Anhängern. Reine Anzeige, alles aus Code; fast alles steckt in wenigen Netzen (low_poly.gd).
##
## Auf den Spielstand reagiert sie über set_lead(-1 … 1) (Licht und Mosaik kippen leicht zum führenden Team) und
## cheer(team). Alles, was hoch ist, steht hinter der Bahn oder ist niedrig: Von schräg oben darf nichts Figuren verdecken.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const GroundShader := preload("res://minigames/liga_der_mongos/liga_boden.gdshader")
const BakeShader := preload("res://minigames/liga_der_mongos/liga_boden_backen.gdshader")
const BakedShader := preload("res://minigames/liga_der_mongos/liga_boden_fertig.gdshader")
const CloudShader := preload("res://minigames/liga_der_mongos/liga_wolken.gdshader")

const SUN_STONE := Color(0.86, 0.72, 0.5)
const MOON_STONE := Color(0.46, 0.53, 0.72)
const GOLD := Color(0.96, 0.72, 0.24)
const SILVER := Color(0.72, 0.84, 0.95)
const FIRE := Color(1.0, 0.62, 0.2)
const SHINE := Color(0.4, 0.95, 1.0)
## Sonnenlicht und Umgebungslicht, wenn die Sonne bzw. der Mond klar führt.
const SUN_LIGHT: Array[Color] = [Color(1.0, 0.86, 0.62), Color(0.84, 0.88, 1.0)]
const AMBIENT: Array[Color] = [Color(0.78, 0.7, 0.72), Color(0.62, 0.68, 0.9)]
## So hoch sind die Ruinen auf dem Spielfeld höchstens (m); die Kollision bleibt höher.
const RUIN_HEIGHT := 1.5

var _ground: ShaderMaterial
var _crowd: Crowd
var _flames: Array[Node3D] = []
var _drifters: Array[Node3D] = []
var _flags: Array[Node3D] = []
var _sun: DirectionalLight3D
var _env: Environment
var _lead := 0.0
var _lead_goal := 0.0
var _time := 0.0


## map: LigaMap (Maße und Blöcke).
func build(map: RefCounted, team_colors: Array[Color]) -> void:
	var half := Vector2(map.HALF_X, map.HALF_Z)
	_floor(half)
	var near := LowPoly.new(3463)
	for rect: Rect2 in map.blocks():
		_ruin(near, rect)
	_parapet(near, half)
	near.commit(self)
	var rim := LowPoly.new(12)
	_cliff(rim, half)
	_gardens(rim, half)
	rim.commit(self, false)
	_stands(half, team_colors)
	_gate(half)
	_islands()
	for x: float in [-1.0, 1.0]:
		for z: float in [-9.5, 9.5]:
			_bowl(Vector3(x * 21.0, RUIN_HEIGHT * 0.9, z), x < 0.0)
	_banners(half, team_colors)


## Sonne und Umgebung der Szene, damit das Licht mit dem Spielstand wandern kann.
func use_light(sun: DirectionalLight3D, env: Environment) -> void:
	_sun = sun
	_env = env
	_apply_light()


## -1 = Team Sonne führt klar, 1 = Team Mond.
func set_lead(value: float) -> void:
	_lead_goal = clampf(value, -1.0, 1.0)


func cheer(team: int, seconds := 2.0) -> void:
	if _crowd:
		_crowd.cheer(seconds, team)


func set_mood(value: float) -> void:
	if _crowd:
		_crowd.set_mood(value)


func _process(delta: float) -> void:
	_time += delta
	if absf(_lead - _lead_goal) > 0.001:
		_lead = lerpf(_lead, _lead_goal, 1.0 - exp(-0.8 * delta))
		_ground.set_shader_parameter(&"lead", _lead)
		_apply_light()
	for i in _flames.size():
		var flicker := 1.0 + 0.16 * sin(_time * 12.0 + i * 2.1) + 0.1 * sin(_time * 21.0 + i)
		_flames[i].scale = Vector3(2.0 - flicker, flicker, 2.0 - flicker)
	for i in _drifters.size():
		_drifters[i].position.y += sin(_time * 0.5 + i * 1.7) * delta * 0.25
		_drifters[i].rotation.y += delta * 0.02 * (1.0 if i % 2 == 0 else -1.0)
	for i in _flags.size():
		_flags[i].rotation.y = 0.2 * sin(_time * 2.1 + i * 0.9)
		_flags[i].rotation.x = 0.07 * sin(_time * 3.1 + i * 1.7)


func _apply_light() -> void:
	var t := _lead * 0.5 + 0.5
	if _sun:
		_sun.light_color = SUN_LIGHT[0].lerp(SUN_LIGHT[1], t)
	if _env:
		_env.ambient_light_color = AMBIENT[0].lerp(AMBIENT[1], t)


static func _stone(x: float) -> Color:
	return SUN_STONE if x < 0.0 else MOON_STONE


func _shade(poly: LowPoly, color: Color, by := 0.09) -> Color:
	var k := poly.rng.randf_range(-by, by)
	return color.lightened(k) if k > 0.0 else color.darkened(-k)


# --- Boden und Rand -------------------------------------------------------------------------------

func _floor(half: Vector2) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(half.x * 2.0 + 2.4, half.y * 2.0 + 2.4)
	_ground = ShaderMaterial.new()
	_ground.shader = GroundShader
	plane.material = _ground
	var node := MeshInstance3D.new()
	node.name = "Boden"
	node.mesh = plane
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_bake(plane)
	var sea := PlaneMesh.new()
	sea.size = Vector2(320.0, 260.0)
	var clouds := ShaderMaterial.new()
	clouds.shader = CloudShader
	sea.material = clouds
	var below := MeshInstance3D.new()
	below.name = "Wolken"
	below.mesh = sea
	below.position = Vector3(0.0, -15.0, -30.0)
	below.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(below)


## Malt den Boden einmal in ein Bild und nimmt danach das: Er füllt fast den ganzen Bildschirm, das Muster in jedem Bild neu
## zu rechnen kostete ein Drittel der Bildzeit. Passiert in den ersten Bildern hinter dem Ladescreen.
func _bake(plane: PlaneMesh) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var wide := 4096 if Settings.quality > 0 else 2048
	var view := SubViewport.new()
	view.size = Vector2i(wide, roundi(wide * plane.size.y / plane.size.x))
	view.disable_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := ColorRect.new()
	canvas.size = view.size
	var brush := ShaderMaterial.new()
	brush.shader = BakeShader
	brush.set_shader_parameter(&"meters", plane.size)
	canvas.material = brush
	view.add_child(canvas)
	add_child(view)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var image := view.get_texture().get_image()
	view.queue_free()
	if image == null or image.is_empty():
		return # dann bleibt der gerechnete Boden
	image.generate_mipmaps()
	_ground = ShaderMaterial.new()
	_ground.shader = BakedShader
	_ground.set_shader_parameter(&"picture", ImageTexture.create_from_image(image))
	_ground.set_shader_parameter(&"lead", _lead)
	plane.material = _ground


## Niedrige Brüstung rundum, alle 7 m ein Pfosten mit Leuchtstein.
func _parapet(poly: LowPoly, half: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		var x := -half.x - 0.5
		while x < half.x + 0.4:
			var wide := 1.35
			var tall := 0.75 + poly.rng.randf_range(-0.08, 0.1)
			var middle := x + wide * 0.5
			poly.block(Vector3(wide - 0.05, tall, 0.8), Vector3(middle, tall * 0.5, side * (half.y + 0.5)), _shade(poly, _stone(middle)))
			poly.block(Vector3(wide - 0.12, 0.14, 0.95), Vector3(middle, tall + 0.06, side * (half.y + 0.5)), _shade(poly, _stone(middle).lightened(0.16)))
			x += wide
		var z := -half.y
		while z < half.y - 0.1:
			var tall := 0.75 + poly.rng.randf_range(-0.08, 0.1)
			poly.block(Vector3(0.8, tall, 1.25), Vector3(side * (half.x + 0.5), tall * 0.5, z + 0.65), _shade(poly, _stone(side)))
			poly.block(Vector3(0.95, 0.14, 1.2), Vector3(side * (half.x + 0.5), tall + 0.06, z + 0.65), _shade(poly, _stone(side).lightened(0.16)))
			z += 1.3
		for i in 9:
			var at := Vector3((i - 4) * 7.0, 0.0, side * (half.y + 0.5))
			if i == 4:
				continue
			var stone := _stone(at.x)
			poly.block(Vector3(0.95, 1.25, 1.0), at + Vector3.UP * 0.62, stone.darkened(0.08))
			poly.block(Vector3(1.15, 0.16, 1.2), at + Vector3.UP * 1.3, GOLD if at.x < 0.0 else SILVER)
			poly.cone(0.26, 0.0, 0.5, at + Vector3.UP * 1.38, FIRE.lightened(0.2) if at.x < 0.0 else SHINE, 4, Vector3.ZERO)


## Felsrand der schwebenden Insel: außen herum Brocken, darunter fällt es ab.
func _cliff(poly: LowPoly, half: Vector2) -> void:
	var earth := [Color(0.62, 0.46, 0.33), Color(0.29, 0.31, 0.47)]
	var top := [Color(0.52, 0.6, 0.24), Color(0.17, 0.4, 0.46)]
	for side: float in [-1.0, 1.0]:
		var x := -half.x - 3.0
		while x < half.x + 3.0:
			var side_index := 0 if x < 0.0 else 1
			var wide := poly.rng.randf_range(2.6, 4.2)
			var deep := poly.rng.randf_range(2.0, 3.6)
			var at := Vector3(x + wide * 0.5, 0.0, side * (half.y + 1.0 + deep * 0.5))
			poly.block(Vector3(wide + 0.3, 0.5, deep), at + Vector3(0, -0.3, 0), _shade(poly, top[side_index]), Vector3(0, poly.rng.randf_range(-0.08, 0.08), 0))
			poly.rock(Vector3(wide * 0.62, poly.rng.randf_range(3.0, 6.0), deep * 0.75), at + Vector3(0, -3.4, 0), _shade(poly, earth[side_index]), 0.2)
			x += wide
		for i in 9:
			var side_index := 0 if side < 0.0 else 1
			var deep := poly.rng.randf_range(2.0, 3.8)
			var at := Vector3(side * (half.x + 1.0 + deep * 0.5), 0.0, (i - 4) * 3.4)
			poly.block(Vector3(deep, 0.5, 3.7), at + Vector3(0, -0.3, 0), _shade(poly, top[side_index]))
			poly.rock(Vector3(deep * 0.75, poly.rng.randf_range(3.0, 6.0), 2.4), at + Vector3(0, -3.4, 0), _shade(poly, earth[side_index]), 0.2)


## Bewuchs außerhalb der Brüstung: links Sonnenblumen und Zypressen, rechts Leuchtpilze und Kristalle.
func _gardens(poly: LowPoly, half: Vector2) -> void:
	for i in 46:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(side * poly.rng.randf_range(3.5, half.x + 1.5), -0.05, half.y + poly.rng.randf_range(1.7, 2.7))
		if i % 4 >= 2: # am linken und rechten Rand
			at = Vector3(side * (half.x + poly.rng.randf_range(1.8, 3.0)), -0.05, poly.rng.randf_range(-half.y, half.y))
		if side < 0.0:
			if i % 6 == 0:
				_cypress(poly, at, poly.rng.randf_range(1.6, 2.4))
			else:
				_sunflower(poly, at, poly.rng.randf_range(0.8, 1.2))
		elif i % 6 == 1:
			_crystals(poly, at, poly.rng.randf_range(0.7, 1.1))
		else:
			_mushroom(poly, at, poly.rng.randf_range(0.7, 1.2))


func _sunflower(poly: LowPoly, at: Vector3, size: float) -> void:
	poly.cone(0.06 * size, 0.04 * size, 1.1 * size, at, Color(0.32, 0.5, 0.18), 4)
	var head := at + Vector3(0.0, 1.12 * size, 0.08)
	var tilt := Vector3(0.95, poly.rng.randf_range(-0.5, 0.5), 0.0) # schaut schräg nach oben zur Kamera
	poly.cone(0.42 * size, 0.3 * size, 0.07, head, Color(1.0, 0.78, 0.16), 9, tilt)
	poly.cone(0.2 * size, 0.16 * size, 0.13, head, Color(0.36, 0.2, 0.1), 7, tilt)
	poly.block(Vector3(0.34, 0.04, 0.16) * size, at + Vector3(0.16, 0.5, 0.0) * size, Color(0.38, 0.58, 0.2), Vector3(0, 0, 0.4))


func _cypress(poly: LowPoly, at: Vector3, height: float) -> void:
	poly.cone(0.12, 0.1, 0.4, at, LowPoly.BARK, 5)
	poly.cone(height * 0.2, height * 0.26, height * 0.35, at + Vector3(0, 0.3, 0), Color(0.3, 0.46, 0.2), 7)
	poly.cone(height * 0.26, 0.0, height * 0.75, at + Vector3(0, 0.3 + height * 0.35, 0), Color(0.36, 0.54, 0.23), 7)


func _mushroom(poly: LowPoly, at: Vector3, size: float) -> void:
	var cap := Color(0.5, 0.36, 0.78) if poly.rng.randf() < 0.5 else Color(0.24, 0.62, 0.72)
	poly.cone(0.13 * size, 0.1 * size, 0.7 * size, at, Color(0.86, 0.88, 0.96), 6)
	poly.cone(0.52 * size, 0.24 * size, 0.24 * size, at + Vector3(0, 0.62 * size, 0), cap, 8)
	poly.cone(0.24 * size, 0.0, 0.14 * size, at + Vector3(0, 0.86 * size, 0), cap.lightened(0.1), 8)
	for k in 4:
		var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0 + 0.4) * 0.34 * size
		poly.block(Vector3(0.1, 0.05, 0.1) * size, at + way + Vector3(0, 0.79 * size, 0), SHINE, Vector3.ZERO, true)


func _crystals(poly: LowPoly, at: Vector3, size: float) -> void:
	for k in 3:
		var lean := Vector3(0.35 * sin(k * 2.1), k * 1.3, 0.35 * cos(k * 2.1))
		var tall := size * (1.5 if k == 0 else 0.9)
		var foot := at + Vector3(0.3 * sin(k * 2.1), 0.0, 0.3 * cos(k * 2.1)) * size
		poly.cone(0.15 * size, 0.2 * size, tall * 0.7, foot, Color(0.42, 0.66, 0.95), 5, lean)
		poly.cone(0.2 * size, 0.0, tall * 0.4, foot + Basis.from_euler(lean) * Vector3(0, tall * 0.7, 0), Color(0.62, 0.88, 1.0), 5, lean)


# --- Ruinen auf dem Spielfeld ---------------------------------------------------------------------

## Füllt genau die Fläche eines Hindernisses, damit man sieht, wo man nicht laufen kann.
func _ruin(poly: LowPoly, rect: Rect2) -> void:
	var center := rect.get_center()
	if rect.size.x > 6.0:
		_wall(poly, rect)
	elif absf(center.x) < 1.0:
		_shrine(poly, rect)
	else:
		_pedestal(poly, rect)


## Bahnwand: zwei Reihen Quader in drei Lagen, oben unregelmäßig abgebrochen, an den Enden je ein Pfeiler.
func _wall(poly: LowPoly, rect: Rect2) -> void:
	var stone := _stone(rect.get_center().x)
	var trim := GOLD if rect.get_center().x < 0.0 else SILVER
	var count := 7
	var wide := (rect.size.x - 2.2) / count
	poly.block(Vector3(rect.size.x, 0.22, rect.size.y), Vector3(rect.get_center().x, 0.11, rect.get_center().y), stone.darkened(0.22))
	for i in count:
		for row in 2:
			var at := Vector3(rect.position.x + 1.1 + (i + 0.5) * wide, 0.0, rect.position.y + rect.size.y * (0.27 + 0.46 * row))
			var layers := 2 if (i * 3 + row) % 5 == 0 else 3
			for layer in layers:
				var tall := 0.38
				poly.block(Vector3(wide - 0.05, tall - 0.03, rect.size.y * 0.45), at + Vector3(poly.rng.randf_range(-0.03, 0.03), 0.22 + (layer + 0.5) * tall, 0.0),
						_shade(poly, stone.lightened(0.05 * layer)))
			if layers == 2:
				poly.bush(at + Vector3(0, 0.95, 0), 0.42, Color(0.46, 0.58, 0.22) if stone == SUN_STONE else Color(0.2, 0.5, 0.52))
	for end: float in [0.0, 1.0]:
		var at := Vector3(lerpf(rect.position.x + 0.55, rect.end.x - 0.55, end), 0.0, rect.get_center().y)
		poly.block(Vector3(1.1, RUIN_HEIGHT, rect.size.y), at + Vector3.UP * RUIN_HEIGHT * 0.5, stone.darkened(0.05))
		poly.block(Vector3(1.1, 0.16, rect.size.y), at + Vector3.UP * (RUIN_HEIGHT + 0.06), trim)
		poly.block(Vector3(0.62, 0.05, 0.62), at + Vector3.UP * (RUIN_HEIGHT + 0.16), FIRE.lightened(0.25) if stone == SUN_STONE else SHINE, Vector3(0, PI / 4.0, 0), true)


## Deckung in der Mitte: ein zerbrochener Bogen, die linke Hälfte Sandstein, die rechte blauer Stein.
func _shrine(poly: LowPoly, rect: Rect2) -> void:
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	for side: float in [-1.0, 1.0]:
		var stone := _stone(side)
		var middle := center + Vector3(side * rect.size.x * 0.25, 0.0, 0.0)
		poly.block(Vector3(rect.size.x * 0.5, 0.3, rect.size.y), middle + Vector3.UP * 0.15, stone.darkened(0.2))
		poly.block(Vector3(rect.size.x * 0.5 - 0.12, 0.55, rect.size.y - 0.3), middle + Vector3.UP * 0.55, stone)
		poly.block(Vector3(0.75, 1.0, 0.75), center + Vector3(side * (rect.size.x * 0.5 - 0.5), 1.2, -0.3), _shade(poly, stone.lightened(0.05)), Vector3(0, 0.1 * side, 0))
		poly.block(Vector3(0.9, 0.18, 0.9), center + Vector3(side * (rect.size.x * 0.5 - 0.5), 1.75, -0.3), GOLD if side < 0.0 else SILVER, Vector3(0, 0.1 * side, 0))
		poly.rock(Vector3(0.4, 0.3, 0.4), center + Vector3(side * 0.5, 0.95, rect.size.y * 0.25), stone.darkened(0.05))
	poly.cone(0.34, 0.0, 0.8, center + Vector3(0, 0.82, -0.3), Color(0.55, 1.0, 0.7), 4)


## Sockel der Feuerschalen in den Ecken der Basis.
func _pedestal(poly: LowPoly, rect: Rect2) -> void:
	var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var stone := _stone(center.x)
	poly.block(Vector3(rect.size.x, 0.3, rect.size.y), center + Vector3.UP * 0.15, stone.darkened(0.2))
	poly.block(Vector3(rect.size.x - 0.5, 0.4, rect.size.y - 0.5), center + Vector3.UP * 0.5, stone)
	poly.cone(0.95, 0.75, 0.55, center + Vector3.UP * 0.68, stone.lightened(0.06), 8)
	poly.cone(0.7, 1.15, 0.36, center + Vector3.UP * 1.2, GOLD if center.x < 0.0 else SILVER, 8)
	for k in 4:
		var way := Vector3(1.0 if k % 2 == 0 else -1.0, 0.0, 1.0 if k < 2 else -1.0) * (rect.size.x * 0.5 - 0.3)
		poly.block(Vector3(0.42, 0.85, 0.42), center + way + Vector3.UP * 0.42, _shade(poly, stone.darkened(0.04)))


## Feuer (Sonne) oder kaltes Licht (Mond) in einer Schale; den Schein auf dem Boden malt der Boden-Shader.
func _bowl(at: Vector3, sun: bool) -> void:
	var poly := LowPoly.new(5)
	var color := FIRE if sun else SHINE
	if sun:
		poly.cone(0.55, 0.0, 1.1, Vector3.ZERO, color, 6, Vector3.ZERO)
		poly.cone(0.3, 0.0, 0.8, Vector3(0.25, 0, 0.1), Color(1.0, 0.85, 0.4), 5, Vector3(0.1, 0, -0.2))
	else:
		poly.rock(Vector3(0.5, 0.5, 0.5), Vector3(0, 0.55, 0), Color(0.75, 0.97, 1.0), 0.08)
	var flame := poly.commit(self, false, LowPoly.glow_material())
	flame.position = at
	_flames.append(flame)


# --- Umgebung ----------------------------------------------------------------------------------------

func _stands(half: Vector2, team_colors: Array[Color]) -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	for team in 2:
		var side := -1.0 if team == 0 else 1.0
		_crowd.add_rows(Vector3(side * 16.0 - 9.0, 0.35, -half.y - 3.0), Vector3(side * 16.0 + 9.0, 0.35, -half.y - 3.0), 4, Vector3(0, 0.6, -1.15),
				team_colors[team].lerp(Color.WHITE, 0.08), 0.86, _stone(side).darkened(0.12))


## Tor zwischen den Tribünen: große Scheibe, links Sonne, rechts Mond.
func _gate(half: Vector2) -> void:
	var poly := LowPoly.new(8)
	var at := Vector3(0.0, 0.0, -half.y - 3.4)
	for side: float in [-1.0, 1.0]:
		var stone := _stone(side)
		poly.block(Vector3(2.0, 0.5, 2.6), at + Vector3(side * 2.6, 0.1, 0), stone.darkened(0.15))
		poly.block(Vector3(1.3, 4.6, 1.4), at + Vector3(side * 2.8, 2.5, 0), stone)
		poly.block(Vector3(1.7, 0.35, 1.8), at + Vector3(side * 2.8, 4.9, 0), GOLD if side < 0.0 else SILVER)
	var middle := at + Vector3(0, 4.2, 0.2)
	for i in 28: # Ring aus Steinen, dahinter die Scheibe
		var a := TAU * i / 28.0
		var spot := middle + Vector3(cos(a) * 2.1, sin(a) * 2.1, 0)
		poly.block(Vector3(0.5, 0.42, 0.5), spot, (GOLD if cos(a) < 0.0 else SILVER).darkened(0.05 * (i % 2)), Vector3(0, 0, a + PI / 2.0))
	for i in 14: # linke Hälfte: Sonnenscheibe mit Strahlen
		var a := PI / 2.0 + PI * i / 14.0
		var b := PI / 2.0 + PI * (i + 1) / 14.0
		poly.tri(middle, middle + Vector3(cos(b), sin(b), 0) * 1.7, middle + Vector3(cos(a), sin(a), 0) * 1.7, Color(1.0, 0.8, 0.3), true)
		var far_a := middle + Vector3(cos((a + b) * 0.5), sin((a + b) * 0.5), 0) * 3.3
		if i % 2 == 0:
			poly.tri(middle + Vector3(cos(a), sin(a), 0) * 2.4, far_a, middle + Vector3(cos(b), sin(b), 0) * 2.4, GOLD, true)
			poly.tri(middle + Vector3(cos(b), sin(b), 0) * 2.4, far_a, middle + Vector3(cos(a), sin(a), 0) * 2.4, GOLD, true)
	for i in 14: # rechte Hälfte: Mondsichel
		var a := -PI / 2.0 + PI * i / 14.0
		var b := -PI / 2.0 + PI * (i + 1) / 14.0
		var outer_a := middle + Vector3(cos(a), sin(a), 0) * 1.7
		var outer_b := middle + Vector3(cos(b), sin(b), 0) * 1.7
		var inner_a := middle + Vector3(cos(a) * 0.75, sin(a) * 1.7, 0)
		var inner_b := middle + Vector3(cos(b) * 0.75, sin(b) * 1.7, 0)
		poly.tri(inner_a, inner_b, outer_b, Color(0.7, 0.95, 1.0), true)
		poly.tri(inner_a, outer_b, outer_a, Color(0.7, 0.95, 1.0), true)
	poly.commit(self)


## Schwebende Inseln weiter weg: links mit Tempelsäulen, rechts mit Pilzen und Kristallen.
func _islands() -> void:
	var spots := [Vector3(-24, -3.0, -30), Vector3(-9, -6.0, -36), Vector3(10, -5.0, -34), Vector3(26, -2.5, -31), Vector3(-41, -4.0, -12),
			Vector3(42, -4.5, -14), Vector3(-40, -6.0, 10), Vector3(41, -5.5, 12)]
	for i in spots.size():
		var at: Vector3 = spots[i]
		var poly := LowPoly.new(40 + i)
		var size := 3.4 + 1.5 * poly.rng.randf()
		var sun := at.x < 0.0
		poly.cone(size, size * 1.04, 0.5, Vector3(0, -0.5, 0), Color(0.56, 0.62, 0.25) if sun else Color(0.18, 0.42, 0.48), 9)
		poly.cone(0.25, size, size * 1.3, Vector3(0, -0.5 - size * 1.3, 0), Color(0.6, 0.45, 0.34) if sun else Color(0.3, 0.32, 0.5), 9)
		for k in 4:
			var spot := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0 + i) * size * 0.6
			if sun and k % 2 == 0:
				var tall := 1.6 + poly.rng.randf() * 1.6
				poly.cone(0.34, 0.3, tall, spot, SUN_STONE, 8)
				poly.block(Vector3(0.85, 0.22, 0.85), spot + Vector3.UP * (tall + 0.1), GOLD)
			elif sun:
				_cypress(poly, spot, 2.4)
			elif k % 2 == 0:
				_mushroom(poly, spot, 2.2)
			else:
				_crystals(poly, spot, 1.5)
		var node := poly.commit(self, false)
		node.position = at
		_drifters.append(node)


## Fahnen in Teamfarbe an den Tribünen, sie wehen.
func _banners(half: Vector2, team_colors: Array[Color]) -> void:
	for i in 6:
		var team := 0 if i < 3 else 1
		var x := [-26.5, -16.0, -5.6, 5.6, 16.0, 26.5][i] as float
		var poly := LowPoly.new(60)
		poly.cone(0.09, 0.07, 4.6, Vector3.ZERO, Color(0.4, 0.28, 0.2), 5)
		poly.rock(Vector3.ONE * 0.2, Vector3(0, 4.7, 0), GOLD if team == 0 else SILVER, 0.0, 6)
		var pole := poly.commit(self)
		pole.position = Vector3(x, 0.0 if i % 3 != 1 else 2.6, -half.y - (2.0 if i % 3 != 1 else 7.6))
		var cloth := LowPoly.new(61)
		var color := team_colors[team].darkened(0.12)
		cloth.block(Vector3(1.5, 2.2, 0.05), Vector3(0.8, -1.1, 0), color)
		cloth.block(Vector3(1.5, 0.16, 0.07), Vector3(0.8, -0.2, 0), Color.WHITE.lerp(color, 0.15))
		for part: float in [-1.0, 1.0]:
			cloth.block(Vector3(0.75, 0.4, 0.05), Vector3(0.8 + part * 0.38, -2.3, 0), color, Vector3(0, 0, part * 0.35))
		if team == 0:
			cloth.cone(0.36, 0.36, 0.05, Vector3(0.8, -1.2, 0.03), Color(1.0, 0.93, 0.7), 10, Vector3(PI / 2.0, 0, 0))
		else:
			for k in 7:
				var a := lerpf(0.9, TAU - 0.9, k / 6.0)
				cloth.block(Vector3(0.18, 0.15, 0.06), Vector3(0.8 + cos(a) * 0.32, -1.2 + sin(a) * 0.32, 0.03), Color(0.9, 0.98, 1.0), Vector3(0, 0, a))
		var flag := cloth.commit(pole, false)
		flag.position.y = 4.4
		_flags.append(flag)
