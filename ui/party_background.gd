class_name PartyBackground
extends NativeViewport
## Lebendiger Hintergrund für Lobby, Ladescreen und Zwischenstand: eine kleine 3D-Bühne
## in eigenem SubViewport (eigene Welt). Figuren jubeln, hüpfen und laufen, ein Doppeldecker
## fliegt Kurven, Ballons schwanken, Konfetti rieselt, die Plattformen wogen, die Kamera
## schwebt langsam und die Bühnenlichter wechseln die Farbe. Leicht abgedunkelt, damit die
## Panels darauf lesbar bleiben. Ist der Hintergrund unsichtbar, wird nicht gerendert.
## Rendert in echter Bildschirmauflösung (NativeViewport), sonst auf breiten Schirmen unscharf.

const CharacterScene := preload("res://core/character/character.tscn")
const PlayerColors := preload("res://core/player_colors.gd")
const Teams := preload("res://core/teams.gd")

## Die ersten Figuren stehen immer da, die weiteren nur als Mitspieler in der Lobby.
const EXTRAS_FROM := 8

var _viewport: SubViewport
var _camera: Camera3D
var _plane: Biplane
var _lights: Array[OmniLight3D] = []
var _tiles: Array[Node3D] = []
var _tile_base: Array[float] = []
var _balloons: Array[Node3D] = []
var _balloon_base: Array[Vector3] = []
var _hoppers: Array = [] # [Character, Basis-Position, Phase]
## Alle Figuren der Bühne
var _cast: Array[Character] = []
var _runners: Array = [] # [Character, Basis-Position, Phase]
var _time := 0.0
var _rng := RandomNumberGenerator.new()
## Aufstellung (Etappe 7b): Spieler groß nebeneinander vorn, Statisten weg, Kamera ruhig.
var _lineup_mode := false
var _lineup: Array[Character] = []
var _riser: MeshInstance3D
const RISER_HEIGHT := 0.7
var _world: Node3D
var _lineup_root := Node3D.new()
## Wohin die Aufstellung rückt (Hauptmenü: Figur rechts neben dem Menüfeld).
var lineup_offset := Vector3.ZERO
## Auch rechts liegt eine Leiste (Lobby im Team-Modus): Die Kamera geht so weit zurück, dass die Reihe dazwischen passt.
var lineup_narrow := false
## So weit (m) steht der Äußerste der vorderen Reihe von der Mitte
var _reach := 0.0
## Von der Kamera bis zur vorderen Reihe
const LINEUP_DISTANCE := 6.4


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = Color(0.72, 0.72, 0.78)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Eigene Welt und MSAA setzen, bevor die SubViewport in den Baum kommt
	viewport.own_world_3d = true
	# In voller Auflösung reicht 2x-MSAA für den abgedunkelten Hintergrund (spart GPU-Last)
	viewport.msaa_3d = Viewport.MSAA_2X


func _ready() -> void:
	super._ready()
	_viewport = viewport
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rng.seed = 4242
	var world := Node3D.new()
	_viewport.add_child(world)
	_world = world
	world.add_child(_lineup_root)
	_build(world)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0, 3.2, 15.5), Vector3(0, 3.4, 0))


func _process(delta: float) -> void:
	if _viewport == null:
		return
	var shown := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	_time += delta
	var t := _time
	if _lineup_mode: # Kamera fast ruhig vor der Aufstellung
		var back := 0.0
		if lineup_narrow: # in schmalen Bildern noch weiter
			back = maxf(0.0, (_reach + 0.35) * 1.9 * maxf(16.0 / 9.0 * size.y / maxf(size.x, 1.0), 1.0) - LINEUP_DISTANCE)
		_camera.look_at_from_position(Vector3(lineup_offset.x * 0.35 + sin(t * 0.13) * 0.25, 2.5, 9.6 + back),
				Vector3(lineup_offset.x * 0.35, 2.05, 1.2))
	else:
		_camera_float(t)
	_animate(t, delta)


func _camera_float(t: float) -> void:
	_camera.look_at_from_position(Vector3(sin(t * 0.13) * 1.4, 3.2 + sin(t * 0.21) * 0.35, 15.5 + sin(t * 0.09) * 0.6),
			Vector3(sin(t * 0.11) * 0.6, 3.4, 0))


func _animate(t: float, delta: float) -> void:
	# Doppeldecker fliegt eine liegende Acht über die Bühne
	var a := t * 0.22
	var pos := Vector3(sin(a) * 15.0, 9.5 + sin(a * 2.0) * 1.2, -13.0 + sin(a * 2.0) * 4.0)
	var ahead := Vector3(sin(a + 0.05) * 15.0, 9.5 + sin((a + 0.05) * 2.0) * 1.2, -13.0 + sin((a + 0.05) * 2.0) * 4.0)
	_plane.look_at_from_position(pos, ahead)
	_plane.rotate_object_local(Vector3.FORWARD, -cos(a) * 0.5)
	_plane.spin_propeller(delta, 0.9)
	# Ballons schwanken
	for i in _balloons.size():
		var b := _balloons[i]
		b.position = _balloon_base[i] + Vector3(sin(t * 0.7 + i) * 0.18, sin(t * 1.1 + i * 1.7) * 0.3, 0)
		b.rotation.z = sin(t * 0.9 + i * 2.3) * 0.08
	# Plattformen wogen
	for i in _tiles.size():
		var tile := _tiles[i]
		tile.position.y = _tile_base[i] + sin(t * 1.3 + tile.position.x * 0.35 + tile.position.z * 0.25) * 0.07
	# Hüpfer und Läufer
	for h: Array in _hoppers:
		var c: Character = h[0]
		if c.is_emoting(): # landen und stehen bleiben, danach weiterhüpfen
			h[2] = float(h[2]) - delta * 2.4
			c.position.y = move_toward(c.position.y, (h[1] as Vector3).y, delta * 4.0)
			c.anim = "idle"
			continue
		var hop := absf(sin(t * 2.4 + float(h[2])))
		c.position.y = move_toward(c.position.y, (h[1] as Vector3).y + hop * 1.0, delta * 8.0)
		c.anim = "jump" if hop > 0.25 else "cheer"
	for r: Array in _runners:
		var c: Character = r[0]
		var base: Vector3 = r[1]
		if c.is_emoting(): # stehen bleiben und zur Kamera schauen, danach weiterlaufen
			r[2] = float(r[2]) - delta * 0.7
			c.anim = "idle"
			c.rotation.y = lerp_angle(c.rotation.y, PI, 1.0 - exp(-10.0 * delta))
			continue
		c.anim = "run"
		var phase := t * 0.7 + float(r[2])
		c.position = base + Vector3(sin(phase) * 1.6, 0, 0)
		# Figur schaut nach -Z: -PI/2 = Blick nach +X (Laufrichtung)
		c.rotation.y = -PI / 2.0 if cos(phase) > 0.0 else PI / 2.0
	# Bühnenlichter wechseln die Farbe
	for i in _lights.size():
		_lights[i].light_color = Color.from_hsv(fmod(t * 0.05 + i * 0.5, 1.0), 0.55, 1.0)


## Lobby (Etappe 7b): Spieler groß nebeneinander, Name darüber, Spielleiter und „bereit“ markiert.
## Bis 6 eine Reihe, darüber zwei versetzte Reihen (hinten weiter weg). Bei jeder Änderung aufrufen.
func show_lineup(ids: Array[int]) -> void:
	_enter_lineup()
	var leader := NetworkManager.get_leader_id()
	for i in _lineup.size():
		var c := _lineup[i]
		c.visible = i < ids.size()
		if i >= ids.size():
			c.clear_player()
			c.remove_meta(&"peer") # sonst richtet sie ein später hier stehender Spieler nicht neu ein
			continue
		var id := ids[i]
		if c.get_meta(&"peer", 0) != id:
			c.setup_for_player(id)
			c.holds_item = false
			c.set_meta(&"peer", id)
		var info := NetworkManager.get_player(id)
		# Farbe kann sich in der Lobby ändern (Spind); setup_for_player läuft nur bei neuem Spieler
		c.set_color(NetworkManager.get_player_color(id))
		var team := GameManager.get_fixed_team(id) # Team-Modus: Stirnband und Name in Teamfarbe
		if c.get_meta(&"team", -1) != team:
			c.set_meta(&"team", team)
			c.set_team_color(Teams.fixed_color(team) if team >= 0 else Color.TRANSPARENT)
		var ready_now := bool(info.get("ready", false))
		c.anim = "cheer" if ready_now else "idle"
		# Krone und Häkchen direkt am Namen: eigene Zeilen darüber überdecken sich bei zwei Reihen
		c.set_display_name(("♛ " if id == leader else "") + String(info.get("name", "")) + (" ✔" if ready_now else ""))
	_place(ids.size())


## Hauptmenü (Etappe 7b): nur die eigene Figur, mit Wunschfarbe und Getragenem.
func show_self(display_name: String, color: Color, cosmetics: Dictionary) -> void:
	_enter_lineup()
	for i in _lineup.size():
		_lineup[i].visible = i == 0
	var c := _lineup[0]
	c.clear_player()
	c.remove_meta(&"peer")
	c.set_color(color)
	c.set_display_name(display_name)
	c.set_name_visible(display_name != "")
	c.set_cosmetics(cosmetics)
	c.anim = "idle"
	_place(1)


## Die eigene Figur nach show_self (Warten beim Beitritt lässt sie springen).
func own_figure() -> Character:
	return _lineup[0] if not _lineup.is_empty() else null


func _enter_lineup() -> void:
	if _lineup_mode:
		return
	_lineup_mode = true
	modulate = Color.WHITE # nicht mehr abgedunkelt, die Figuren sind jetzt die Hauptsache
	for c in _cast:
		c.visible = false
	_hoppers.clear()
	_runners.clear()
	for i in NetworkManager.MAX_PLAYERS:
		var c: Character = CharacterScene.instantiate()
		_lineup_root.add_child(c)
		c.rotation.y = PI
		c.visible = false
		_lineup.append(c)
	# Podest für die hintere Reihe (ab 7 Spielern)
	_riser = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(11.5, RISER_HEIGHT, 1.8)
	_riser.mesh = box
	_riser.material_override = SurfaceMaterial.make(Color(0.36, 0.24, 0.55), SurfaceMaterial.Kind.WOOD)
	_riser.position = Vector3(0, RISER_HEIGHT / 2.0 + 0.05, 0.8)
	_riser.visible = false
	_lineup_root.add_child(_riser)


func _place(count: int) -> void:
	var back := count / 2 if count > 6 else 0
	var front := count - back
	var spacing := 1.75 if count <= 6 else 1.6
	_reach = (front - 1) / 2.0 * spacing
	_riser.visible = back > 0
	_riser.position.x = lineup_offset.x
	for i in count:
		var in_front := i < front
		var k := i if in_front else i - front
		var n := front if in_front else back
		var x := (k - (n - 1) / 2.0) * spacing
		if not in_front and (front - back) % 2 == 0:
			x += spacing * 0.5 # gleich viele: um eine halbe Lücke versetzt (sonst genau dahinter)
		var c := _lineup[i]
		c.position = lineup_offset + (Vector3(x, 0.1, 3.2) if in_front else Vector3(x, RISER_HEIGHT + 0.1, 0.8))


## Aufstellung zeigen/verstecken (hinter Spind, Shop und Battle Pass stört sie nur).
func set_lineup_visible(on: bool) -> void:
	_lineup_root.visible = on


## Lobby: Die Figuren sind die Mitspieler, mit Farbe, Name und Kosmetik. Übrige Figuren
## bleiben Statisten. Bei jeder Änderung der Spielerliste neu aufrufen.
func show_players(ids: Array[int]) -> void:
	# Hüpfer und Läufer weiter nach außen, sonst verdeckt sie das Lobby-Fenster
	for h: Array in _hoppers:
		h[1] = Vector3(signf(h[1].x) * (6.7 if ids.size() <= EXTRAS_FROM else 8.6), 0.1, 2.2)
		(h[0] as Character).position = h[1]
	for r: Array in _runners:
		r[1] = Vector3(signf(r[1].x) * 9.8, 0.1, 3.4)
	var order: Array[int] = [0, 4, 1, 5, 2, 6, 3, 7, 8, 9, 10, 11] # vorn und gut sichtbar zuerst
	for i in order.size():
		var c := _cast[order[i]]
		c.set_name_visible(i < ids.size())
		if i < ids.size():
			c.visible = true
			c.setup_for_player(ids[i])
			c.holds_item = false # Hände frei für Emotes
		else:
			c.clear_player()
			c.visible = order[i] < EXTRAS_FROM
			c.set_color(PlayerColors.get_color(order[i]))


func _build(world: Node3D) -> void:
	# Abendhimmel in Lila/Pink (VisualStyle ersetzt ihn durch den Wolkenhimmel)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.12, 0.07, 0.3)
	sky_mat.sky_horizon_color = Color(0.85, 0.4, 0.55)
	sky_mat.ground_horizon_color = Color(0.85, 0.4, 0.55)
	sky_mat.ground_bottom_color = Color(0.1, 0.05, 0.18)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.65)
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.35, 0.55)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	for side in [-1.0, 1.0]:
		var spot := OmniLight3D.new()
		spot.position = Vector3(side * 7.0, 5.0, 4.0)
		spot.light_energy = 2.5
		spot.omni_range = 14.0
		world.add_child(spot)
		_lights.append(spot)

	# Bühne: Schachbrett aus bunten Plattformen, nach hinten abgestuft
	var tile_colors := [Color(0.45, 0.62, 0.85), Color(0.45, 0.78, 0.45), Color(0.68, 0.5, 0.85),
			Color(0.95, 0.75, 0.35), Color(0.9, 0.45, 0.45)]
	var materials := {}
	for x in range(-9, 10):
		for z in range(-6, 6):
			if Vector2(x, minf(z, 0) * 1.4).length() > 10.5:
				continue
			var color: Color = tile_colors[posmod(x * 3 + z * 7, tile_colors.size())]
			if (x + z) % 2 == 0:
				color = color.darkened(0.15)
			if not materials.has(color):
				var mat := StandardMaterial3D.new()
				mat.albedo_color = color
				mat.roughness = 0.7
				materials[color] = mat
			var h := 0.4 + maxf(0.0, -z - 2) * 0.35 + _rng.randf() * 0.1
			var tile := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.9, h, 1.9)
			tile.mesh = box
			tile.material_override = materials[color]
			tile.position = Vector3(x * 2.1, h / 2.0 - 0.4, z * 2.1)
			world.add_child(tile)
			_tiles.append(tile)
			_tile_base.append(tile.position.y)

	# Figuren in allen Spielerfarben, links und rechts (Mitte bleibt ruhiger für die UI)
	var poses := [
		[Vector3(-8.0, 0.1, 0.5), "cheer", 0.5], [Vector3(-5.6, 0.1, -1.2), "hop", 0.3],
		[Vector3(-3.6, 0.1, 2.4), "run", 0.9], [Vector3(-10.2, 0.6, -3.5), "idle", 0.6],
		[Vector3(8.2, 0.1, 0.4), "cheer", -0.5], [Vector3(5.4, 0.1, -1.6), "hop", -0.2],
		[Vector3(3.8, 0.1, 2.6), "run", -0.8], [Vector3(10.0, 0.6, -3.2), "crouch", -1.2],
		# ab hier nur, wenn so viele in der Lobby sind
		[Vector3(-13.0, 0.4, -4.0), "cheer", 0.4], [Vector3(13.0, 0.4, -4.0), "cheer", -0.4],
		[Vector3(-11.6, 0.1, 0.8), "idle", 0.7], [Vector3(11.6, 0.1, 0.8), "idle", -0.7],
	]
	for i in poses.size():
		var c: Character = CharacterScene.instantiate()
		world.add_child(c)
		_cast.append(c)
		c.position = poses[i][0]
		c.rotation.y = PI + poses[i][2] # zur Kamera
		c.set_color(PlayerColors.get_color(i))
		c.set_name_visible(false)
		c.visible = i < EXTRAS_FROM
		match poses[i][1]:
			"hop":
				_hoppers.append([c, c.position, i * 1.3])
			"run":
				c.anim = "run"
				_runners.append([c, c.position, i * 0.9])
			_:
				c.anim = poses[i][1]
		if i == 3:
			c.holds_item = true

	# Ballons (Kugel + Schnur, zusammen beweglich)
	for i in 9:
		var side := -1.0 if i % 2 == 0 else 1.0
		var pos := Vector3(side * _rng.randf_range(5.0, 12.0), _rng.randf_range(4.5, 9.0), _rng.randf_range(-7.0, 0.0))
		var color := PlayerColors.get_color(_rng.randi_range(0, 7))
		var balloon := Node3D.new()
		balloon.position = pos
		world.add_child(balloon)
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.55
		sphere.height = 1.3
		sphere.radial_segments = 10
		sphere.rings = 6
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.3
		sphere.material = mat
		ball.mesh = sphere
		balloon.add_child(ball)
		var string := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.02, 1.6, 0.02)
		string.mesh = sm
		string.position = Vector3(0, -1.4, 0)
		balloon.add_child(string)
		_balloons.append(balloon)
		_balloon_base.append(pos)

	# Doppeldecker
	_plane = Biplane.new()
	world.add_child(_plane)
	_plane.build(0, Color(0.88, 0.2, 0.18))
	_plane.scale = Vector3.ONE * 0.9

	# Konfetti: rieselt von oben, Farben der Spieler
	var confetti := CPUParticles3D.new()
	confetti.amount = 320
	confetti.lifetime = 12.0
	confetti.preprocess = 12.0
	confetti.position = Vector3(0, 13.0, -3.0)
	confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	confetti.emission_box_extents = Vector3(17, 0.5, 9)
	confetti.direction = Vector3.DOWN
	confetti.spread = 20.0
	confetti.initial_velocity_min = 0.3
	confetti.initial_velocity_max = 0.8
	confetti.gravity = Vector3(0.15, -1.0, 0)
	confetti.particle_flag_rotate_y = true
	confetti.angular_velocity_min = -240.0
	confetti.angular_velocity_max = 240.0
	confetti.angle_min = 0.0
	confetti.angle_max = 360.0
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for k in 8:
		offsets.append(k / 8.0)
		colors.append(PlayerColors.get_color(k).lightened(0.15))
	ramp.offsets = offsets
	ramp.colors = colors
	confetti.color_initial_ramp = ramp
	var piece := BoxMesh.new()
	piece.size = Vector3(0.16, 0.02, 0.1)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	piece.material = pmat
	confetti.mesh = piece
	world.add_child(confetti)
