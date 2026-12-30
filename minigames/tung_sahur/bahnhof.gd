extends Node3D
## Kulisse von „Tung Tung Tung Sahur“: der Nachtbahnhof, 3:33 Uhr. Gekachelte Halle mit Stahlbögen und Glasdach, darüber
## Mond und Regen, große Uhren (ihr Zeiger ist die Restzeit), Abfahrtstafel, ein Schlafwagenzug mit Licht und auf den
## Galerien die Reisenden, die seit Stunden warten. Die Halle spielt mit: Trommel, Zug, Treffer und die letzten Sekunden
## lassen Lampen, Himmel, Tauben und Publikum reagieren. Nur Optik, feste Saat; auf dem dedizierten Server ohne Wirkung.
## Maße und Kollision: tung_map.gd. Säulen, Kiosk und Möbel: bahnhof_moebel.gd. Züge: zug_modell.gd.

const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const Moebel := preload("res://minigames/tung_sahur/bahnhof_moebel.gd")
const Zug := preload("res://minigames/tung_sahur/zug_modell.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const TileShader := preload("res://minigames/tung_sahur/fliesen.gdshader")
const GlassShader := preload("res://minigames/tung_sahur/hallenglas.gdshader")
const TitleFont := preload("res://assets/fonts/title_font.tres")

const IRON := Color(0.14, 0.24, 0.29)
const IRON_LIGHT := Color(0.24, 0.39, 0.43)
const BRASS := Color(0.85, 0.62, 0.27)
const PLASTER := Color(0.36, 0.45, 0.48)
const GRAVEL := Color(0.3, 0.31, 0.35)
const NIGHT := Color(0.05, 0.07, 0.1)
const WARM := Color(1.0, 0.76, 0.42)
const RED := Color(1.0, 0.2, 0.12)
const PEOPLE: Array[Color] = [Color(0.46, 0.52, 0.72), Color(0.68, 0.5, 0.52), Color(0.44, 0.62, 0.58)]

## Galerie über der Mauer, dahinter Fenster; darüber wölbt sich das Dach.
const LEDGE := 4.2
const HALL_Z := 18.5
const EAVES := 8.0
const RISE := 7.5
const RIBS := 9
const ARC := 10 # Teile eines Bogens
const CLOCK_AT := Vector3(Map.WALL_X - 0.25, 9.6, 0.0)
const CLOCK_RADIUS := 3.5
const LAMPS := 6
const LAMP_ENERGY := 7.0
## Lampe mit Wackelkontakt, brummt und zuckt die ganze Runde
const BAD_LAMP := 4
const FLIGHT := 4.5 # so lange kreisen die Tauben

var _tiles: ShaderMaterial
var _glass: ShaderMaterial
var _smooth: StandardMaterial3D # Dach und Vorplatz: weit weg, ohne die feine Struktur (SurfaceDetail), das spart Bildzeit
var _windows: ShaderMaterial
var _neon: StandardMaterial3D # alles Leuchtende am Strom der Halle
var _bulb: StandardMaterial3D
var _signal: StandardMaterial3D
var _face: StandardMaterial3D
var _crowd: Crowd
var _fx: Node3D
var _hands: Array[Node3D] = []
var _seconds: Array[Node3D] = []
var _swings: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _alarms: Array[OmniLight3D] = []
var _train_light: OmniLight3D
var _rows: Array[Dictionary] = [] # { "node", "left", "right", "next", "turn" }
var _chime: AudioStreamPlayer
var _pigeons: MultiMeshInstance3D
var _town: Node3D
var _town_left := 0.0 # so lange ist der Vorplatz noch zu sehen
var _nests: Array[Transform3D] = []
var _loose := FLIGHT # Sekunden seit dem Auffliegen
var _rng := RandomNumberGenerator.new()
var _quiet := true
var _time := 0.0
var _left := 60.0
var _power := 1.0
var _flash := 0.0
var _danger := 0.0
var _scare := 0.0
var _wind := 0.0
var _warning := false
var _train_dir := 0.0 # ≠ 0: Der Zug fährt gerade durch
var _final := false
var _over := false
var _steam := 0.0
var _papers := 0.0
var _said := 0.0


func build(game: Node) -> void:
	_quiet = NetworkManager.is_dedicated_server()
	set_process(not _quiet)
	if _quiet:
		return
	_fx = Fx.of(game)
	_make_materials()
	_build_ground()
	_build_walls()
	_build_roof()
	_build_train()
	var poly := LowPoly.new(17)
	Moebel.build(poly)
	_commit(poly)
	_build_posters()
	for side: float in [1.0, -1.0]:
		_build_clock(side)
	_build_board()
	_build_signs()
	_build_lamps()
	_build_people()
	_build_pigeons()
	_build_town()
	if DisplayServer.get_name() != "headless":
		_chime = AudioStreamPlayer.new()
		_chime.stream = _ding_dong()
		_chime.bus = Sfx.BUS
		_chime.volume_db = -9.0
		add_child(_chime)


# --- Reaktionen (ruft tung_sahur.gd) ---------------------------------------------------------------

## Jedes Bild: Restzeit für Uhren und Tafel, Zahl der Gejagten.
func show_time(left: float, alive: int) -> void:
	if _quiet:
		return
	_left = left
	if _rows.size() < 4:
		return
	_write(1, "Nächste Ruhe in", "%d:%02d" % [int(ceilf(left) / 60.0), int(ceilf(left)) % 60])
	if _said <= 0.0 and not _over:
		_write(3, Loc.n("%d Gejagter wach", "%d Gejagte wach", alive) % alive, "")


## „Tung!“: Lampen zucken, Himmel leuchtet, Staub rieselt, Tauben fliegen auf.
func drum() -> void:
	if _quiet:
		return
	_flash = 1.0
	_scare = 1.0
	_wind = maxf(_wind, 0.6)
	_loose = 0.0
	for x: float in [-18.0, 0.0, 18.0]:
		_fx.dust(Vector3(x, 5.4, 0.0), 1.2, Color(0.5, 0.52, 0.5))


## Zug angekündigt: Signale blinken, Tafel klappert um.
func train_warning() -> void:
	if _quiet:
		return
	_warning = true
	_write(2, "DURCHFAHRT", "Gleis 2") # loc


func train_enters(direction: float) -> void:
	if _quiet:
		return
	_train_dir = direction
	_wind = 1.6
	_loose = minf(_loose, 0.0) if _loose >= FLIGHT else _loose


func train_gone() -> void:
	if _quiet or not (_warning or _train_dir != 0.0):
		return
	_warning = false
	_train_dir = 0.0
	_write(2, "Letzter Zug", "verpasst") # loc


## Jemand wurde weggeschlagen.
func hit() -> void:
	if _quiet:
		return
	_scare = 1.0
	_cheer(1.6)


## Der Jäger sitzt fest.
func relief() -> void:
	if not _quiet:
		_cheer(2.6)


## Die letzten Sekunden: Der Strom schwankt, Mond und Uhren werden rot.
func final_begins() -> void:
	if _quiet:
		return
	_final = true
	_crowd.set_mood(0.75)
	_write(2, "SAHUR", "JETZT") # loc


func over(hunter_won: bool) -> void:
	if _quiet:
		return
	_over = true
	_final = false
	_warning = false
	_crowd.set_mood(0.9)
	_cheer(4.0)
	_write(3, "Gute Nacht!" if hunter_won else "Guten Morgen!", "") # loc


## Ansage auf der Tafel, mit Dreiklang.
func announce(text: String) -> void:
	if _quiet:
		return
	_said = 7.0
	_write(3, text, "")
	_scare = maxf(_scare, 0.5)
	if _chime:
		_chime.play()


## Jubel auf den Galerien; der Verkäufer im Kiosk (Block 6) schläft weiter.
func _cheer(seconds: float) -> void:
	for block in 6:
		_crowd.cheer(seconds, block)


## Ist die Stelle außerhalb der Halle? Der Flug der Weggeschlagenen führt durchs Glas.
static func outside(pos: Vector3) -> bool:
	if absf(pos.x) > Map.WALL_X or absf(pos.z) > HALL_Z:
		return true
	return pos.y > EAVES + RISE * sqrt(maxf(0.0, 1.0 - pow(pos.z / HALL_Z, 2.0)))


func shatter(pos: Vector3) -> void:
	if _quiet:
		return
	_town_left = 7.0
	_town.visible = true
	for i in 2:
		_fx.splinters(pos, Color(0.8, 0.95, 1.0), 30, 1.6 + i)
	_fx.ring(pos, Color(0.7, 0.9, 1.0), 4.5, Vector3(signf(pos.x), 0, 0) if absf(pos.x) > Map.WALL_X else Vector3(0, 0.6, signf(pos.z)))
	Sfx.play_at("eis_bricht", pos, 0.0, 45.0)


# --- Ablauf --------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_said -= delta
	if _town.visible:
		_town_left -= delta
		_town.visible = _town_left > 0.0
	_flash = maxf(0.0, _flash - delta * 1.6)
	_scare = maxf(0.0, _scare - delta * 0.35)
	_wind = move_toward(_wind, 1.4 if _train_dir != 0.0 else 0.0, delta * (4.0 if _train_dir != 0.0 else 0.35))
	_danger = move_toward(_danger, 1.0 if _final else (0.35 if _over else 0.0), delta * 0.6)
	_update_power()
	_update_clock()
	_update_board(delta)
	_update_lamps()
	_update_pigeons(delta)
	_update_effects(delta)


## Strom der Halle: ruhig, bei jeder Trommel ein Einbruch, in den letzten Sekunden unruhig (nie ganz dunkel).
func _update_power() -> void:
	var goal := 1.0 - 0.45 * _flash
	if _final:
		var rough := sin(_time * 23.0) * sin(_time * 7.3 + 1.0) + 0.5 * sin(_time * 41.0)
		goal = 0.5 if rough > 0.55 else 1.0 - 0.18 * absf(rough)
	_power = lerpf(_power, goal, 0.5)
	var tint := Color.WHITE.lerp(Color(1.0, 0.62, 0.5), _danger)
	_neon.albedo_color = Color(1.7, 1.7, 1.7) * tint * _power
	_bulb.albedo_color = Color(2.0, 1.55, 0.88) * tint * _power
	_face.albedo_color = Color(1.12, 1.02, 0.8).lerp(Color(1.7, 0.5, 0.34), _danger) * (0.75 + 0.25 * _power)
	_windows.set_shader_parameter(&"power", _power)
	_windows.set_shader_parameter(&"scare", clampf(_scare * 1.6, 0.0, 1.0))
	_glass.set_shader_parameter(&"flash", _flash * (0.6 + 0.4 * sin(_time * 40.0)))
	_glass.set_shader_parameter(&"danger", _danger)
	_train_light.light_energy = 3.0 * _power
	var blink := 1.0 if _warning and fmod(_time, 0.5) < 0.3 else 0.0
	_signal.albedo_color = Color(0.35, 0.07, 0.05).lerp(Color(3.4, 0.42, 0.22), maxf(blink, 1.0 if _train_dir != 0.0 else 0.0))
	for light in _alarms:
		light.visible = _warning or _train_dir != 0.0
		light.light_energy = 3.5 * maxf(blink, 0.4)


## Der lange Zeiger zählt herunter: Steht er oben, ist die Zeit um. Der dünne tickt.
func _update_clock() -> void:
	for hand in _hands:
		hand.rotation.z = _left / 60.0 * TAU
	var beat := fmod(_time, 1.0)
	var tick := floorf(_time) + minf(1.0, beat * 7.0) - 1.0
	for hand in _seconds:
		hand.rotation.z = -tick / 60.0 * TAU


func _write(row: int, left: String, right: String) -> void:
	var entry := _rows[row]
	if entry["next"] == [left, right]:
		return
	var had: Array = entry["next"]
	entry["next"] = [left, right]
	# Nur die Uhrzeit ändert sich laufend, die springt ohne Umklappen
	entry["turn"] = 0.0 if row != 1 or had.is_empty() else 0.5


## Fallblätter: Zeile klappt zu, bekommt den neuen Text und klappt auf.
func _update_board(delta: float) -> void:
	for entry in _rows:
		if entry["turn"] >= 1.0:
			continue
		var before: float = entry["turn"]
		var now := minf(1.0, before + delta * 3.2)
		entry["turn"] = now
		if before <= 0.5 and now >= 0.5:
			(entry["left"] as Label3D).text = entry["next"][0]
			(entry["right"] as Label3D).text = entry["next"][1]
		(entry["node"] as Node3D).scale.y = maxf(0.04, absf(cos(now * PI))) if now < 1.0 else 1.0


func _update_lamps() -> void:
	for i in _swings.size():
		var sway := 0.03 + 0.2 * _wind
		_swings[i].rotation = Vector3(sin(_time * 1.7 + i * 1.3) * sway * 0.6, 0.0, sin(_time * 2.1 + i * 0.8) * sway)
		var power := _power
		if i == BAD_LAMP:
			power *= 0.35 if noise_at(_time * 9.0) > 0.62 else 1.0
		_lights[i].light_energy = LAMP_ENERGY * power
		_lights[i].light_color = WARM.lerp(Color(1.0, 0.4, 0.26), _danger * 0.6)


static func noise_at(t: float) -> float:
	var a := fposmod(sin(floorf(t) * 12.9898) * 43758.5453, 1.0)
	var b := fposmod(sin((floorf(t) + 1.0) * 12.9898) * 43758.5453, 1.0)
	return lerpf(a, b, smoothstep(0.0, 1.0, fposmod(t, 1.0)))


func _update_pigeons(delta: float) -> void:
	if _loose >= FLIGHT:
		return
	_loose = minf(FLIGHT, _loose + delta)
	for i in _nests.size():
		var t := clampf(_loose / (FLIGHT - 0.1 * i), 0.0, 1.0)
		var up := sin(t * PI)
		var turn := t * TAU * (1.0 if i % 2 == 0 else -1.0)
		var home := _nests[i]
		var off := Vector3(sin(turn) * (4.0 + i % 3), up * (1.6 + 0.25 * (i % 4)), (1.0 - cos(turn)) * -signf(home.origin.z) * 2.5)
		var flap := 1.0 + (1.0 + 0.9 * sin(_time * 34.0 + i)) * minf(1.0, up * 4.0)
		var facing := home.basis if t >= 1.0 else Basis(Vector3.UP, turn + i)
		_pigeons.multimesh.set_instance_transform(i, Transform3D(facing * Basis.from_scale(Vector3(flap, 1.0, 1.0)), home.origin + off))


func _update_effects(delta: float) -> void:
	# Die Lok auf Gleis 1 steht unter Dampf
	_steam -= delta
	if _steam <= 0.0:
		_steam = 3.4
		_fx.dust(Vector3(Map.TRAIN_X + 4 * Map.TRAIN_STEP + 3.6, -0.7, -Map.TRACK_Z + 1.5), 1.3, Color(0.7, 0.76, 0.84))
	if _train_dir == 0.0:
		return
	_papers -= delta
	if _papers <= 0.0: # Zeitungen wirbeln hoch
		_papers = 0.45
		_fx.confetti(Vector3(_rng.randf_range(-20.0, 20.0), 0.1, Map.HALF_Z - 0.6), [Color(0.86, 0.84, 0.78), Color(0.7, 0.74, 0.78)], 14, 0.8)


# --- Aufbau ----------------------------------------------------------------------------------------------

func _make_materials() -> void:
	_tiles = ShaderMaterial.new()
	_tiles.shader = TileShader
	_glass = ShaderMaterial.new()
	_glass.shader = GlassShader
	_smooth = StandardMaterial3D.new() # wie LowPoly.material()
	_smooth.vertex_color_use_as_albedo = true
	_smooth.vertex_color_is_srgb = true
	_smooth.roughness = 0.9
	_smooth.set_meta(&"glatt", true)
	_windows = Zug.window_material()
	_neon = LowPoly.glow_material().duplicate()
	_bulb = _light_material(Color(2.6, 1.95, 1.05))
	_signal = _light_material(Color(0.35, 0.07, 0.05))
	_face = _light_material(Color(1.12, 1.02, 0.8))


static func _light_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## Wie LowPoly.commit, nur hängt alles Leuchtende am Strom der Halle.
func _commit(poly: LowPoly, parent: Node3D = self, shadow := true) -> MeshInstance3D:
	var node := poly.commit(parent, shadow)
	for i in node.get_surface_override_material_count():
		if node.mesh.surface_get_material(i) == LowPoly.glow_material():
			node.set_surface_override_material(i, _neon)
	return node


## Viereck a b c d (reihum), dessen Vorderseite nach toward zeigt.
static func _face_quad(poly: LowPoly, a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3, color: Color) -> void:
	if (c - a).cross(b - a).dot(toward) >= 0.0:
		poly.quad(a, b, c, d, color)
	else:
		poly.quad(d, c, b, a, color)


## Dasselbe für die Glasflächen, mit UV in Metern.
static func _pane(tool: SurfaceTool, points: Array[Vector3], uv: Array[Vector2], toward: Vector3) -> void:
	var order: Array = [0, 1, 2, 0, 2, 3]
	if (points[2] - points[0]).cross(points[1] - points[0]).dot(toward) < 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		tool.set_normal(toward.normalized())
		tool.set_uv(uv[i])
		tool.add_vertex(points[i])


func _build_ground() -> void:
	var low := Map.GROUND_Y
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	ground.position.y = low
	ground.material_override = SurfaceMaterial.make(GRAVEL, SurfaceMaterial.Kind.DIRT)
	add_child(ground)
	# Bahnsteig: Deckel und Kanten in Fliesen
	var top := LowPoly.new(2)
	var hx := Map.HALF_X
	var hz := Map.HALF_Z
	top.quad(Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Color.WHITE)
	top.commit(self, false, _tiles)
	var poly := LowPoly.new(3)
	for side: float in [-1.0, 1.0]:
		_face_quad(poly, Vector3(-hx, low, side * hz), Vector3(hx, low, side * hz), Vector3(hx, 0, side * hz), Vector3(-hx, 0, side * hz), Vector3(0, 0, side), PLASTER.darkened(0.25))
		_face_quad(poly, Vector3(side * hx, low, -hz), Vector3(side * hx, low, hz), Vector3(side * hx, 0, hz), Vector3(side * hx, 0, -hz), Vector3(side, 0, 0), PLASTER.darkened(0.25))
		# Kantenstein, Nischen darunter, gelbe Linie, Noppen für den Blindenstock
		poly.block(Vector3(hx * 2.0, 0.16, 0.3), Vector3(0, -0.075, side * (hz - 0.14)), Color(0.72, 0.72, 0.68))
		for i in 21:
			poly.block(Vector3(2.2, 0.62, 0.04), Vector3(-30.0 + i * 3.0, low + 0.44, side * (hz + 0.005)), NIGHT.lightened(0.05))
		poly.block(Vector3(hx * 2.0 - 0.4, 0.03, 0.24), Vector3(0, 0.012, side * (hz - 0.95)), Color(0.98, 0.76, 0.16))
		for i in 63:
			poly.block(Vector3(0.62, 0.03, 0.3), Vector3(-31.0 + i, 0.008, side * (hz - 0.52)), Color(0.8, 0.77, 0.6))
	# Gleise: Schotterbett, Schwellen, Schienen in einem Mesh
	for side: float in [-1.0, 1.0]:
		var z := side * Map.TRACK_Z
		var wide := 2.35
		_face_quad(poly, Vector3(-Map.WALL_X, low + 0.1, z - wide), Vector3(Map.WALL_X, low + 0.1, z - wide), Vector3(Map.WALL_X, low + 0.1, z + wide),
				Vector3(-Map.WALL_X, low + 0.1, z + wide), Vector3.UP, Color(0.33, 0.32, 0.36))
		for edge: float in [-1.0, 1.0]:
			_face_quad(poly, Vector3(-Map.WALL_X, low, z + edge * (wide + 0.25)), Vector3(Map.WALL_X, low, z + edge * (wide + 0.25)),
					Vector3(Map.WALL_X, low + 0.1, z + edge * wide), Vector3(-Map.WALL_X, low + 0.1, z + edge * wide), Vector3(0, 0.6, edge), Color(0.28, 0.27, 0.31))
			poly.block(Vector3(Map.WALL_X * 2.0 + 8.0, 0.13, 0.11), Vector3(0, low + 0.26, z + edge * 0.72), Color(0.66, 0.7, 0.78))
			poly.block(Vector3(Map.WALL_X * 2.0 + 8.0, 0.05, 0.24), Vector3(0, low + 0.2, z + edge * 0.72), Color(0.32, 0.25, 0.22))
		for i in 65:
			poly.block(Vector3(0.42, 0.13, 2.4), Vector3(-35.2 + i * 1.1, low + 0.165, z), Color(0.4, 0.28, 0.2).darkened(poly.rng.randf() * 0.2))
		for i in 160: # Schottersteine zwischen den Schwellen
			var at := Vector3(poly.rng.randf_range(-35.0, 35.0), low + 0.12, z + poly.rng.randf_range(-2.2, 2.2))
			poly.block(Vector3(0.24, 0.14, 0.2) * poly.rng.randf_range(0.7, 1.3), at, Color(0.4, 0.39, 0.44).darkened(poly.rng.randf() * 0.35),
					Vector3(poly.rng.randf(), poly.rng.randf() * 3.0, poly.rng.randf()))
		for i in 36: # Laufweg aus Betonplatten vor der Mauer
			var x := -35.0 + i * 2.0
			poly.block(Vector3(1.94, 0.08, 1.7), Vector3(x, low + 0.03, side * 13.0), PLASTER.darkened(0.18 + 0.14 * poly.rng.randf()))
			if i % 3 == 0:
				poly.block(Vector3(0.5, 0.05, 0.9), Vector3(x, low + 0.06, side * 13.0), NIGHT.lightened(0.08)) # Gully
	for end: float in [-1.0, 1.0]: # Prellböcke vor Gleis 1
		var at := Vector3(end * (Map.WALL_X - 1.5), low, -Map.TRACK_Z)
		poly.block(Vector3(0.8, 0.55, 2.4), at + Vector3(0, 0.72, 0), Color(0.78, 0.2, 0.14))
		for i in 4:
			poly.block(Vector3(0.82, 0.56, 0.26), at + Vector3(0, 0.72, -0.9 + i * 0.6), Color(0.9, 0.86, 0.78))
		for z: float in [-0.8, 0.8]:
			poly.block(Vector3(0.7, 0.5, 0.3), at + Vector3(0, 0.25, z), IRON)
	poly.commit(self, false)


## Höhe des Dachs über z.
static func _arch(z: float) -> float:
	return EAVES + RISE * sqrt(maxf(0.0, 1.0 - pow(z / HALL_Z, 2.0)))


func _build_walls() -> void:
	var low := Map.GROUND_Y
	var wx := Map.WALL_X
	var wz := Map.WALL_Z
	var tiles := LowPoly.new(4)
	var poly := LowPoly.new(5)
	for side: float in [-1.0, 1.0]:
		_face_quad(tiles, Vector3(-wx, low, side * wz), Vector3(wx, low, side * wz), Vector3(wx, LEDGE, side * wz), Vector3(-wx, LEDGE, side * wz), Vector3(0, 0, -side), Color.WHITE)
		# Galerie: Boden, Sims, Geländer, Brüstung unter den Fenstern
		var middle := side * (wz + HALL_Z) / 2.0
		poly.block(Vector3(wx * 2.0, 0.3, HALL_Z - wz + 0.3), Vector3(0, LEDGE - 0.12, middle - side * 0.15), IRON)
		poly.block(Vector3(wx * 2.0, 0.12, 0.2), Vector3(0, LEDGE - 0.2, side * (wz - 0.34)), BRASS)
		for y: float in [0.45, 0.75, 1.05]:
			poly.block(Vector3(wx * 2.0, 0.07 if y > 1.0 else 0.04, 0.07 if y > 1.0 else 0.04), Vector3(0, LEDGE + y, side * (wz - 0.05)), BRASS if y > 1.0 else IRON_LIGHT)
		for i in 49:
			poly.block(Vector3(0.05, 1.05, 0.05), Vector3(-wx + i * 1.5, LEDGE + 0.52, side * (wz - 0.05)), IRON_LIGHT)
		poly.block(Vector3(wx * 2.0, 0.9, 0.3), Vector3(0, LEDGE + 0.45, side * (HALL_Z - 0.1)), PLASTER.darkened(0.2))
		# Pfeiler mit Kachelbild unter jedem Bogen
		for i in RIBS:
			var x := -wx + i * wx * 2.0 / (RIBS - 1)
			poly.block(Vector3(0.9, LEDGE - low, 0.16), Vector3(x, (LEDGE + low) / 2.0, side * (wz - 0.08)), PLASTER)
			poly.block(Vector3(1.15, 0.3, 0.3), Vector3(x, LEDGE - 0.42, side * (wz - 0.15)), BRASS)
			poly.block(Vector3(0.26, 0.42, 0.2), Vector3(x, 2.62, side * (wz - 0.24)), WARM, Vector3.ZERO, true) # Wandlampe
			poly.block(Vector3(0.36, 0.07, 0.3), Vector3(x, 2.87, side * (wz - 0.24)), BRASS)
			poly.block(Vector3(0.62, EAVES - LEDGE, 0.5), Vector3(x, (EAVES + LEDGE) / 2.0, side * (HALL_Z - 0.3)), IRON)
		_build_end(tiles, poly, side)
	tiles.commit(self, false, _tiles)
	_commit(poly, self, false)


## Stirnwand bei x = end · WALL_X: Kacheln mit Tunneltor für Gleis 2, darüber Putz bis zum Dach.
func _build_end(tiles: LowPoly, poly: LowPoly, end: float) -> void:
	var low := Map.GROUND_Y
	var x := end * Map.WALL_X
	var inward := Vector3(-end, 0, 0)
	var hole := Vector2(Map.TRACK_Z - 1.95, Map.TRACK_Z + 1.95)
	const HOLE_TOP := 3.4
	var parts: Array = [[-Map.WALL_Z, hole.x, low, LEDGE], [hole.y, Map.WALL_Z, low, LEDGE], [hole.x, hole.y, HOLE_TOP, LEDGE]]
	for p: Array in parts:
		_face_quad(tiles, Vector3(x, p[2], p[0]), Vector3(x, p[2], p[1]), Vector3(x, p[3], p[1]), Vector3(x, p[3], p[0]), inward, Color.WHITE)
	# Tunnel: dunkle Röhre, sechs Meter tief
	var deep := x + end * 6.0
	var a := Vector2(hole.x, low)
	var b := Vector2(hole.y, HOLE_TOP)
	_face_quad(poly, Vector3(x, a.y, a.x), Vector3(deep, a.y, a.x), Vector3(deep, b.y, a.x), Vector3(x, b.y, a.x), Vector3(0, 0, 1), NIGHT)
	_face_quad(poly, Vector3(x, a.y, b.x), Vector3(deep, a.y, b.x), Vector3(deep, b.y, b.x), Vector3(x, b.y, b.x), Vector3(0, 0, -1), NIGHT)
	_face_quad(poly, Vector3(x, b.y, a.x), Vector3(deep, b.y, a.x), Vector3(deep, b.y, b.x), Vector3(x, b.y, b.x), Vector3.DOWN, NIGHT)
	_face_quad(poly, Vector3(deep, a.y, a.x), Vector3(deep, a.y, b.x), Vector3(deep, b.y, b.x), Vector3(deep, b.y, a.x), inward, Color(0.015, 0.02, 0.03))
	for i in 9: # Steinrahmen des Tors
		var left := i < 3
		var right := i > 5
		var pos := Vector3(x - end * 0.12, low + 0.75 + (i if left else 8 - i) * 1.5, hole.x - 0.2 if left else hole.y + 0.2)
		var size := Vector3(0.34, 1.42, 0.56)
		if not left and not right:
			pos = Vector3(x - end * 0.12, HOLE_TOP + 0.2, Map.TRACK_Z + (i - 4) * 1.32)
			size = Vector3(0.34, 0.6, 1.26)
		poly.block(size, pos, PLASTER.lightened(0.12 if i % 2 == 0 else 0.02))
	# Putzwand mit Bogen, unten ein Messingband
	const STEPS := 16
	for i in STEPS:
		var z0 := lerpf(-HALL_Z, HALL_Z, float(i) / STEPS)
		var z1 := lerpf(-HALL_Z, HALL_Z, float(i + 1) / STEPS)
		_face_quad(poly, Vector3(x, LEDGE, z0), Vector3(x, LEDGE, z1), Vector3(x, _arch(z1), z1), Vector3(x, _arch(z0), z0), inward, PLASTER.darkened(0.12 + 0.05 * (i % 2)))
		_face_quad(poly, Vector3(x + end * 0.3, low, z0), Vector3(x + end * 0.3, low, z1), Vector3(x + end * 0.3, _arch(z1), z1), Vector3(x + end * 0.3, _arch(z0), z0), -inward, Color(0.34, 0.22, 0.2))
	poly.block(Vector3(0.24, 0.3, Map.WALL_Z * 2.0), Vector3(x - end * 0.1, LEDGE - 0.05, 0), BRASS)
	# Hohe Fenster neben Uhr bzw. Tafel (dieselbe Nacht wie im Dach)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var z := side * (7.4 + k * 3.1)
			var top := _arch(absf(z) + 1.2) - 1.0
			if top < 6.0:
				continue
			var gx := x - end * 0.06
			_pane(glass, [Vector3(gx, 5.2, z - 1.2), Vector3(gx, 5.2, z + 1.2), Vector3(gx, top, z + 1.2), Vector3(gx, top, z - 1.2)],
					[Vector2(0, 5.2), Vector2(2.4, 5.2), Vector2(2.4, top), Vector2(0, top)], inward)
			for edge: float in [-1.28, 1.28]:
				poly.block(Vector3(0.24, top - 5.0, 0.18), Vector3(x - end * 0.1, (top + 5.2) / 2.0, z + edge), IRON)
			poly.block(Vector3(0.3, 0.2, 2.9), Vector3(x - end * 0.12, 5.12, z), BRASS)
			poly.block(Vector3(0.24, 0.2, 2.74), Vector3(x - end * 0.1, top + 0.06, z), IRON)
	_add_glass(glass)


func _add_glass(tool: SurfaceTool) -> void:
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _glass
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _build_roof() -> void:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boards := LowPoly.new(6)
	var steel := LowPoly.new(7)
	var wx := Map.WALL_X
	for side: float in [-1.0, 1.0]: # Fenster der Galerien
		var z := side * HALL_Z
		_pane(glass, [Vector3(-wx, LEDGE + 0.9, z), Vector3(wx, LEDGE + 0.9, z), Vector3(wx, EAVES, z), Vector3(-wx, EAVES, z)],
				[Vector2(0, 0), Vector2(wx * 2.0, 0), Vector2(wx * 2.0, EAVES - LEDGE - 0.9), Vector2(0, EAVES - LEDGE - 0.9)], Vector3(0, 0, -side))
	var points: Array[Vector2] = [] # Bogen: (z, y)
	for i in ARC + 1:
		var a := PI * i / ARC
		points.append(Vector2(-cos(a) * HALL_Z, EAVES + sin(a) * RISE))
	var run := 0.0
	for i in ARC:
		var p := points[i]
		var q := points[i + 1]
		var length := p.distance_to(q)
		var inward := Vector3(0, -(p.y + q.y) / 2.0 + EAVES - 2.0, -(p.x + q.x) / 2.0)
		var corners: Array[Vector3] = [Vector3(-wx, p.y, p.x), Vector3(wx, p.y, p.x), Vector3(wx, q.y, q.x), Vector3(-wx, q.y, q.x)]
		if i == 0 or i == ARC - 1: # unten Holzschalung statt Glas
			for k in 24:
				var from := lerpf(-wx, wx, k / 24.0)
				var to := lerpf(-wx, wx, (k + 1) / 24.0)
				_face_quad(boards, Vector3(from, p.y, p.x), Vector3(to, p.y, p.x), Vector3(to, q.y, q.x), Vector3(from, q.y, q.x), inward, Color(0.2, 0.25, 0.3).darkened(0.12 * (k % 2)))
		else:
			_pane(glass, corners, [Vector2(0, run), Vector2(wx * 2.0, run), Vector2(wx * 2.0, run + length), Vector2(0, run + length)], inward)
		run += length
		# Bogenrippen und Pfetten
		var tilt := atan2(q.y - p.y, q.x - p.x)
		var middle := (p + q) / 2.0
		for r in RIBS:
			var x := lerpf(-wx + 0.2, wx - 0.2, float(r) / (RIBS - 1))
			steel.block(Vector3(0.34, 0.5, length + 0.12), Vector3(x, middle.y - cos(tilt) * 0.22, middle.x + sin(tilt) * 0.22), IRON, Vector3(-tilt, 0, 0))
			steel.block(Vector3(0.5, 0.08, length + 0.1), Vector3(x, middle.y - cos(tilt) * 0.5, middle.x + sin(tilt) * 0.5), IRON_LIGHT, Vector3(-tilt, 0, 0))
		steel.block(Vector3(wx * 2.0, 0.16, 0.16), Vector3(0, q.y - 0.12, q.x), IRON_LIGHT)
	for r in range(1, RIBS - 1): # Zugstangen und Hängestäbe
		var x := lerpf(-wx, wx, float(r) / (RIBS - 1))
		steel.block(Vector3(0.09, 0.09, 31.0), Vector3(x, 11.4, 0), IRON_LIGHT)
		for z: float in [-9.0, 0.0, 9.0]:
			var top := _arch(z)
			steel.block(Vector3(0.06, top - 11.4, 0.06), Vector3(x, (top + 11.4) / 2.0, z), IRON_LIGHT)
	_add_glass(glass)
	boards.commit(self, false, _smooth)
	steel.commit(self, false, _smooth)


## Schlafwagenzug auf Gleis 1, die Lok am rechten Ende.
func _build_train() -> void:
	for i in Map.TRAIN_WAGONS:
		var loco := i == Map.TRAIN_WAGONS - 1
		var wagon := Zug.wagon(Color(0.42, 0.13, 0.2) if loco else Color(0.17, 0.33, 0.42), Color(0.88, 0.8, 0.62), loco, _windows, i + 1)
		wagon.position = Vector3(Map.TRAIN_X + i * Map.TRAIN_STEP, 0.0, -Map.TRACK_Z)
		add_child(wagon)
	_train_light = OmniLight3D.new()
	_train_light.position = Vector3(-10.5, 1.8, -6.6)
	_train_light.light_color = Color(1.0, 0.68, 0.36)
	_train_light.omni_range = 13.0
	_train_light.omni_attenuation = 1.2
	add_child(_train_light)


## Riesenuhr an der Stirnwand: helles Blatt, roter Bogen für die letzten zehn Sekunden.
func _build_clock(end: float) -> void:
	var clock := Node3D.new()
	var radius := CLOCK_RADIUS if end > 0.0 else CLOCK_RADIUS * 0.62
	clock.position = Vector3(CLOCK_AT.x * end, CLOCK_AT.y if end > 0.0 else 12.0, 0)
	clock.rotation.y = -end * PI / 2.0
	add_child(clock)
	clock.scale = Vector3.ONE * radius
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.04
	mesh.radial_segments = 40
	mesh.rings = 1
	disc.mesh = mesh
	disc.rotation.x = PI / 2.0
	disc.material_override = _face
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clock.add_child(disc)
	var poly := LowPoly.new(8)
	for i in 40: # Rahmen
		var a := TAU * i / 40.0
		poly.block(Vector3(0.18, 0.12, 0.14), Vector3(sin(a), cos(a), 0.02) * Vector3(1.05, 1.05, 1.0), BRASS if i % 2 == 0 else BRASS.darkened(0.15), Vector3(0, 0, -a))
	for i in 60:
		var a := TAU * i / 60.0
		var big := i % 5 == 0
		var size := Vector3(0.05, 0.17, 0.02) if big else Vector3(0.014, 0.06, 0.02)
		poly.block(size, Vector3(sin(a) * (0.82 if big else 0.88), cos(a) * (0.82 if big else 0.88), 0.03), NIGHT, Vector3(0, 0, -a))
	for i in 10: # die letzten zehn Sekunden vor der Zwölf
		var a := -TAU * (i + 0.5) / 60.0
		poly.block(Vector3(0.104, 0.07, 0.015), Vector3(sin(a) * 0.95, cos(a) * 0.95, 0.03), Color(0.82, 0.1, 0.08), Vector3(0, 0, -a))
	# Verschlafenes Gesicht im Blatt: halb offene Augen und Mund
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(0.2, 0.035, 0.015), Vector3(side * 0.27, 0.22, 0.028), Color(0.45, 0.36, 0.26))
		poly.block(Vector3(0.1, 0.07, 0.012), Vector3(side * 0.27, 0.17, 0.028), Color(0.45, 0.36, 0.26))
	poly.block(Vector3(0.12, 0.12, 0.012), Vector3(0, -0.28, 0.028), Color(0.45, 0.36, 0.26), Vector3(0, 0, PI / 4.0))
	poly.commit(clock, false)
	_hands.append(_hand(clock, 0.8, 0.07, 0.07, NIGHT))
	var hour := _hand(clock, 0.5, 0.09, 0.055, NIGHT) # steht auf halb vier
	hour.rotation.z = -TAU * 3.55 / 12.0
	_seconds.append(_hand(clock, 0.86, 0.025, 0.09, Color(0.75, 0.12, 0.1)))


static func _hand(clock: Node3D, length: float, wide: float, front: float, color: Color) -> Node3D:
	var hand := Node3D.new()
	hand.position.z = front
	clock.add_child(hand)
	var poly := LowPoly.new()
	poly.block(Vector3(wide, length + 0.16, 0.012), Vector3(0, length / 2.0 - 0.08, 0), color)
	poly.block(Vector3(wide * 2.1, wide * 2.1, 0.016), Vector3(0, length * 0.72, 0), color, Vector3(0, 0, PI / 4.0))
	poly.block(Vector3(0.12, 0.12, 0.018), Vector3.ZERO, color, Vector3(0, 0, PI / 4.0))
	poly.commit(hand, false)
	return hand


## Abfahrtstafel mit Fallblättern an der linken Stirnwand.
func _build_board() -> void:
	var board := Node3D.new()
	board.position = Vector3(-Map.WALL_X + 0.35, 7.1, 0.0)
	board.rotation.y = PI / 2.0
	add_child(board)
	var poly := LowPoly.new(9)
	poly.block(Vector3(11.4, 4.3, 0.3), Vector3.ZERO, IRON)
	poly.block(Vector3(11.7, 0.16, 0.42), Vector3(0, 2.2, 0), BRASS)
	poly.block(Vector3(11.7, 0.16, 0.42), Vector3(0, -2.2, 0), BRASS)
	for row in 4:
		var y := 1.55 - row * 1.02
		for k in 22:
			poly.block(Vector3(0.475, 0.84, 0.04), Vector3(-5.25 + k * 0.5, y, 0.17), NIGHT.lightened(0.03 + 0.02 * (k % 2)))
	poly.commit(board, false)
	for row in 4:
		var line := Node3D.new()
		line.position = Vector3(0, 1.55 - row * 1.02, 0.21)
		board.add_child(line)
		var color := Color(1.5, 1.42, 1.2) if row == 0 else Color(1.7, 1.15, 0.36)
		var left := _text("", line, Vector3(-5.2, 0, 0), 0.0, 0.62, color)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var right := _text("", line, Vector3(5.2, 0, 0), 0.0, 0.62, color)
		right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append({ "node": line, "left": left, "right": right, "next": [], "turn": 1.0 })
	_write(0, "ABFAHRT", "3:33") # loc
	_write(1, "Nächste Ruhe in", "") # loc
	_write(2, "Letzter Zug", "verpasst") # loc
	_write(3, "Bitte leise sein", "") # loc
	# Lange Ansagen: kleiner und umbrochen
	var last: Label3D = _rows[3]["left"]
	last.font_size = 60
	last.width = 10.3 / last.pixel_size
	last.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	last.line_spacing = -14.0


func _text(text: String, parent: Node3D, pos: Vector3, yaw: float, height: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = TitleFont
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.outline_size = 0
	label.modulate = color
	label.position = pos
	label.rotation.y = yaw
	label.double_sided = false
	parent.add_child(label)
	return label


## Bahnhofsname, Gleisschilder mit Signallampen, Leuchtschrift am Kiosk.
func _build_signs() -> void:
	var poly := LowPoly.new(10)
	var lamps := LowPoly.new(11)
	for side: float in [-1.0, 1.0]:
		for x: float in [-13.5, 13.5]:
			var at := Vector3(x, 1.75, side * (Map.WALL_Z - 0.1))
			poly.block(Vector3(7.8, 1.4, 0.12), at, Color(0.1, 0.24, 0.42))
			for y: float in [-0.7, 0.7]:
				poly.block(Vector3(7.9, 0.1, 0.18), at + Vector3(0, y, 0), Color(0.88, 0.86, 0.78))
			_text("MONGO-HBF", self, at - Vector3(0, 0, side * 0.09), PI if side > 0.0 else 0.0, 1.1, Color(0.95, 0.93, 0.86))
		for x: float in [-22.5, 4.5, 22.5]:
			var at := Vector3(x, 4.75, side * 3.9)
			for lx: float in [-0.8, 0.8]:
				poly.block(Vector3(0.05, 0.85, 0.05), at + Vector3(lx, 0.72, 0), IRON)
			poly.block(Vector3(2.5, 0.72, 0.16), at, Color(0.1, 0.24, 0.42))
			poly.block(Vector3(2.6, 0.08, 0.2), at + Vector3(0, 0.38, 0), BRASS)
			for face: float in [-1.0, 1.0]:
				_text("Gleis 2" if side > 0.0 else "Gleis 1", self, at + Vector3(0, 0, face * 0.09), 0.0 if face > 0.0 else PI, 0.6, Color(0.95, 0.93, 0.86))
			if side > 0.0: # leuchten, wenn der Zug kommt
				for lx: float in [-1.05, 1.05]:
					lamps.cone(0.12, 0.12, 0.26, at + Vector3(lx * 1.36, -0.13, 0), Color.WHITE, 8)
		var tower := Vector3(side * (Map.WALL_X - 0.5), 0.0, Map.TRACK_Z - 2.75) # Signal am Tunnel
		poly.block(Vector3(0.14, 4.4, 0.14), tower + Vector3(0, 1.1, 0), IRON)
		poly.block(Vector3(0.2, 1.3, 0.56), tower + Vector3(0, 2.7, 0), NIGHT)
		for y: float in [2.35, 3.05]:
			lamps.block(Vector3(0.1, 0.36, 0.36), tower + Vector3(-side * 0.1, y, 0), Color.WHITE)
		var alarm := OmniLight3D.new()
		alarm.position = Vector3(side * 25.0, 2.6, Map.TRACK_Z)
		alarm.light_color = RED
		alarm.omni_range = 15.0
		alarm.visible = false
		add_child(alarm)
		_alarms.append(alarm)
	_commit(poly)
	lamps.commit(self, false).material_override = _signal
	for side: float in [-1.0, 1.0]:
		_text("KIOSK", self, Vector3(Map.KIOSK.x, 2.7, side * 1.53), 0.0 if side > 0.0 else PI, 0.62, Color(1.9, 1.3, 0.55))
	_text("KIOSK", self, Vector3(Map.KIOSK.x - 2.53, 2.7, 0), -PI / 2.0, 0.6, Color(1.9, 1.3, 0.55))


## Kugellampen am Gerüst, sie pendeln; jede mit echtem Licht.
func _build_lamps() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.27
	ball.height = 0.54
	ball.radial_segments = 14
	ball.rings = 7
	for i in LAMPS:
		var swing := Node3D.new()
		swing.position = Vector3(-22.5 + i * 9.0, 6.0, 0.0)
		add_child(swing)
		_swings.append(swing)
		var poly := LowPoly.new()
		poly.block(Vector3(0.05, 0.9, 0.05), Vector3(0, -0.45, 0), IRON)
		poly.block(Vector3(0.05, 0.05, 1.9), Vector3(0, -0.88, 0), IRON)
		for z: float in [-0.95, 0.95]:
			poly.cone(0.34, 0.08, 0.2, Vector3(0, -1.06, z), BRASS, 10)
		poly.commit(swing, false)
		for z: float in [-0.95, 0.95]:
			var bulb := MeshInstance3D.new()
			bulb.mesh = ball
			bulb.material_override = _bulb
			bulb.position = Vector3(0, -1.22, z)
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			swing.add_child(bulb)
		var light := OmniLight3D.new()
		light.position = Vector3(0, -1.6, 0)
		light.light_color = WARM
		light.light_energy = LAMP_ENERGY
		light.omni_range = 13.0
		light.omni_attenuation = 1.0
		swing.add_child(light)
		_lights.append(light)
	# Lange Träger zwischen den Säulenreihen, an denen die Lampen hängen
	var beam := LowPoly.new()
	beam.block(Vector3(54.0, 0.1, 0.12), Vector3(0, 6.0, 0), IRON)
	beam.commit(self)


## Reisende auf den Galerien und der schlafende Verkäufer im Kiosk.
func _build_people() -> void:
	_crowd = Crowd.new()
	add_child(_crowd)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var x := -34.0 + i * 23.0
			_crowd.add_rows(Vector3(x, LEDGE + 0.05, side * (Map.WALL_Z + 0.55)), Vector3(x + 21.5, LEDGE + 0.05, side * (Map.WALL_Z + 0.55)), 2,
					Vector3(0, 0.0, side * 1.1), PEOPLE[(i + (1 if side > 0.0 else 0)) % 3], 0.42)
	_crowd.add_person(Transform3D(Basis(Vector3.RIGHT, -0.35) * Basis(Vector3.UP, PI), Vector3(Map.KIOSK.x + 1.2, 0.72, 0.62)), Color(0.75, 0.62, 0.35), 6)
	_crowd.set_mood(0.08)


## Tauben auf Gerüst und Geländern.
func _build_pigeons() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 333
	for i in 14:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(rng.randf_range(-24.0, 24.0), 6.56, side * Map.COLUMN_Z)
		if i % 3 == 0:
			at = Vector3(rng.randf_range(-30.0, 30.0), LEDGE + 1.09, side * (Map.WALL_Z - 0.05))
		_nests.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at))
	var poly := LowPoly.new(12)
	var gray := Color(0.5, 0.53, 0.62)
	poly.rock(Vector3(0.11, 0.1, 0.2), Vector3(0, 0.13, 0), gray, 0.0, 6)
	poly.rock(Vector3(0.07, 0.08, 0.08), Vector3(0, 0.27, -0.15), Color(0.32, 0.45, 0.45), 0.0, 6)
	poly.block(Vector3(0.03, 0.03, 0.09), Vector3(0, 0.26, -0.25), Color(0.85, 0.6, 0.3))
	poly.block(Vector3(0.25, 0.03, 0.2), Vector3(0, 0.17, 0.02), gray.darkened(0.2))
	poly.block(Vector3(0.12, 0.03, 0.16), Vector3(0, 0.13, 0.24), gray.darkened(0.35))
	var node := poly.commit(self, false)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = node.mesh
	multi.instance_count = _nests.size()
	for i in _nests.size():
		multi.set_instance_transform(i, _nests[i])
	node.queue_free()
	_pigeons = MultiMeshInstance3D.new()
	_pigeons.multimesh = multi
	_pigeons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pigeons.extra_cull_margin = 8.0
	add_child(_pigeons)


## Plakate an den Seitenwänden, gemalt aus Klötzchen.
func _build_posters() -> void:
	var poly := LowPoly.new(14)
	var number := 0
	for side: float in [-1.0, 1.0]:
		for x: float in [-31.5, -22.5, -4.5, 4.5, 22.5, 31.5]:
			var at := Transform3D(Basis(Vector3.UP, PI if side > 0.0 else 0.0), Vector3(x, 1.75, side * (Map.WALL_Z - 0.06)))
			_poster(poly, at, number % 4)
			number += 1
	_commit(poly, self, false)


static func _poster(poly: LowPoly, at: Transform3D, kind: int) -> void:
	var put := func(size: Vector3, pos: Vector3, color: Color, turn := 0.0, glow := false) -> void:
		poly.box(size, at * Transform3D(Basis(Vector3.BACK, turn), pos), color, glow)
	put.call(Vector3(2.5, 3.1, 0.1), Vector3.ZERO, BRASS.darkened(0.2))
	match kind:
		0: # Schlaf gut: Mond, Kissen
			put.call(Vector3(2.3, 2.9, 0.12), Vector3.ZERO, Color(0.2, 0.22, 0.46))
			put.call(Vector3(0.8, 0.8, 0.14), Vector3(0.35, 0.75, 0), Color(0.95, 0.85, 0.5), 0.4)
			put.call(Vector3(0.66, 0.66, 0.15), Vector3(0.58, 0.9, 0), Color(0.2, 0.22, 0.46), 0.4)
			put.call(Vector3(1.7, 0.7, 0.14), Vector3(0, -0.75, 0), Color(0.86, 0.86, 0.9), 0.06)
			put.call(Vector3(1.9, 0.34, 0.16), Vector3(0, -1.12, 0), Color(0.62, 0.3, 0.4))
		1: # Gesucht: der Holzklotz
			put.call(Vector3(2.3, 2.9, 0.12), Vector3.ZERO, Color(0.8, 0.7, 0.5))
			put.call(Vector3(1.0, 1.7, 0.14), Vector3(0, -0.2, 0), Color(0.6, 0.38, 0.18))
			for x: float in [-0.22, 0.22]:
				put.call(Vector3(0.3, 0.34, 0.16), Vector3(x, 0.2, 0), Color(0.95, 0.95, 0.92))
				put.call(Vector3(0.12, 0.16, 0.18), Vector3(x * 0.9, 0.18, 0), NIGHT)
			put.call(Vector3(0.44, 0.08, 0.16), Vector3(0, -0.25, 0), Color(0.24, 0.14, 0.08))
			put.call(Vector3(0.16, 1.5, 0.17), Vector3(0.78, -0.2, 0), Color(0.72, 0.52, 0.28), -0.2)
			put.call(Vector3(1.9, 0.22, 0.14), Vector3(0, 1.15, 0), Color(0.6, 0.12, 0.1))
		2: # Kaffee
			put.call(Vector3(2.3, 2.9, 0.12), Vector3.ZERO, Color(0.62, 0.24, 0.16))
			put.call(Vector3(1.1, 0.9, 0.14), Vector3(-0.1, -0.5, 0), Color(0.92, 0.87, 0.76))
			put.call(Vector3(0.34, 0.5, 0.13), Vector3(0.6, -0.45, 0), Color(0.92, 0.87, 0.76))
			put.call(Vector3(0.14, 0.24, 0.14), Vector3(0.56, -0.45, 0), Color(0.62, 0.24, 0.16))
			for k in 3:
				put.call(Vector3(0.12, 0.7, 0.14), Vector3(-0.45 + k * 0.36, 0.5, 0), Color(0.95, 0.75, 0.5), 0.25 if k % 2 else -0.25)
		_: # Fahr mit: Zug in den Bergen
			put.call(Vector3(2.3, 2.9, 0.12), Vector3.ZERO, Color(0.34, 0.6, 0.66))
			put.call(Vector3(1.2, 1.2, 0.13), Vector3(-0.35, -0.2, 0), Color(0.24, 0.42, 0.42), PI / 4.0)
			put.call(Vector3(0.9, 0.9, 0.135), Vector3(0.5, -0.35, 0), Color(0.3, 0.5, 0.46), PI / 4.0)
			put.call(Vector3(2.3, 0.9, 0.14), Vector3(0, -1.0, 0), Color(0.4, 0.56, 0.32))
			put.call(Vector3(1.6, 0.42, 0.16), Vector3(-0.1, -0.72, 0), Color(0.8, 0.26, 0.18))
			put.call(Vector3(0.6, 0.6, 0.13), Vector3(0.6, 0.9, 0), Color(1.0, 0.85, 0.5), 0.3)


## Vorplatz: Häuser und Laternen. Wird nur gezeichnet, solange gerade jemand durchs Glas hinausfliegt.
func _build_town() -> void:
	_town = Node3D.new()
	_town.visible = false
	add_child(_town)
	for side: float in [-1.0, 1.0]:
		var poly := LowPoly.new(40 + int(side))
		for i in 9:
			var wall := Color(0.42, 0.42, 0.52).lerp(Color(0.5, 0.36, 0.36), poly.rng.randf())
			poly.house(Vector3(-52.0 + i * 13.0, Map.GROUND_Y, side * poly.rng.randf_range(52.0, 60.0)), Vector3(poly.rng.randf_range(7.0, 10.0), poly.rng.randf_range(6.0, 11.0), 8.0),
					wall, Color(0.26, 0.2, 0.28), 0.0 if side < 0.0 else PI)
			poly.lamp(Vector3(-46.0 + i * 11.5, Map.GROUND_Y, side * 40.0), 4.2)
		for z: float in [-26.0, -8.0, 10.0, 28.0]:
			poly.house(Vector3(side * 62.0, Map.GROUND_Y, z), Vector3(9.0, 8.0, 9.0), Color(0.4, 0.42, 0.52), Color(0.26, 0.2, 0.28), -side * PI / 2.0)
		# Außenmauer unter den Fenstern
		_face_quad(poly, Vector3(-Map.WALL_X, Map.GROUND_Y, side * HALL_Z), Vector3(Map.WALL_X, Map.GROUND_Y, side * HALL_Z), Vector3(Map.WALL_X, LEDGE + 0.9, side * HALL_Z),
				Vector3(-Map.WALL_X, LEDGE + 0.9, side * HALL_Z), Vector3(0, 0, side), Color(0.34, 0.22, 0.2))
		poly.commit(_town, false, _smooth)


## „Ding-dang-dong“ vor einer Durchsage: drei weiche Töne.
static func _ding_dong() -> AudioStreamWAV:
	const RATE := 22050
	var data := PackedFloat32Array()
	data.resize(int(RATE * 1.9))
	for note: Array in [[0.0, 659.3], [0.32, 523.3], [0.64, 392.0]]:
		var start := int(float(note[0]) * RATE)
		for i in int(1.2 * RATE):
			if start + i >= data.size():
				break
			var t := float(i) / RATE
			var tone := sin(TAU * float(note[1]) * t) + 0.35 * sin(TAU * 2.0 * float(note[1]) * t) * exp(-t * 5.0)
			data[start + i] += tone * minf(t / 0.006, 1.0) * exp(-t * 3.6) * clampf((1.2 - t) / 0.1, 0.0, 1.0) * 0.4
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 28000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
