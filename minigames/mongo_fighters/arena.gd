extends Node3D
## Eine Kampfarena von Mongo Fighters: Ring (Boden bei y = 0), dahinter die Zuschauerbank, Publikum und je nach Nummer
## ein eigener Schauplatz (Tempel im Urwald, Hafen bei Nacht, Bambusgarten, Rummelplatz, Dampfwerk, Bergkloster).
## Die Kämpfer bewegen sich auf der Ebene z = 0 zwischen x = -HALF_WIDTH und +HALF_WIDTH. Nur Optik, keine Kollision
## (die Bewegung rechnet fighter_sim.gd). Zu sehen ist immer nur die gezeigte Arena (set_shown).

const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const SkyShader := preload("res://minigames/mongo_fighters/himmel.gdshader")

## Abstand zwischen den Arenen (sie liegen nebeneinander auf der x-Achse).
const SPACING := 40.0
## Zuschauerbank: erhöht hinter dem Ring, damit Zuschauer nicht zwischen den Kämpfern zu stehen scheinen
const BENCH_Z := -5.0
const BENCH_TOP := 1.9
const SEATS := 11
const SEAT_GAP := 1.2
## Im Staffelkampf warten oft nur zwei bis vier: so breit verteilen sie sich, höchstens mit diesem Abstand
const TEAM_BENCH := 7.0
const TEAM_GAP := 2.4
const CREAM := Color(0.96, 0.92, 0.83)
const DARK := Color(0.17, 0.16, 0.22)
const STEEL := Color(0.56, 0.6, 0.68)
## Je Schauplatz: Ringboden, Rand und Pfosten, Akzent (Seile, Lampen), Himmel oben, Himmel unten, Sonne/Mond,
## [Lage u, Lage v, Radius], Sterne, Wolken
const THEMES := [
	[Color(0.86, 0.68, 0.45), Color(0.24, 0.45, 0.36), Color(1.0, 0.76, 0.3), Color(0.35, 0.42, 0.62), Color(1.0, 0.68, 0.42), Color(1.0, 0.88, 0.62), [0.68, 0.52, 0.09], 0.0, 0.45],
	[Color(0.62, 0.66, 0.74), Color(0.2, 0.26, 0.5), Color(0.35, 0.9, 1.0), Color(0.05, 0.06, 0.2), Color(0.32, 0.2, 0.48), Color(0.95, 0.95, 0.85), [0.3, 0.72, 0.05], 1.0, 0.25],
	[Color(0.88, 0.8, 0.62), Color(0.62, 0.2, 0.2), Color(1.0, 0.86, 0.5), Color(0.4, 0.66, 0.74), Color(0.93, 0.93, 0.78), Color(1.0, 0.98, 0.88), [0.5, 0.66, 0.05], 0.0, 0.7],
	[Color(0.8, 0.62, 0.72), Color(0.42, 0.2, 0.5), Color(1.0, 0.5, 0.8), Color(0.1, 0.07, 0.28), Color(0.62, 0.26, 0.5), Color(1.0, 0.9, 0.7), [0.74, 0.76, 0.05], 0.9, 0.2],
	[Color(0.72, 0.66, 0.6), Color(0.36, 0.28, 0.26), Color(1.0, 0.6, 0.25), Color(0.2, 0.14, 0.16), Color(0.75, 0.36, 0.2), Color(1.0, 0.6, 0.3), [0.45, 0.3, 0.05], 0.0, 0.8],
	[Color(0.82, 0.72, 0.6), Color(0.24, 0.42, 0.62), Color(1.0, 0.72, 0.36), Color(0.2, 0.3, 0.6), Color(0.86, 0.78, 0.9), Color(1.0, 0.95, 0.9), [0.35, 0.7, 0.06], 0.35, 0.5],
]

## Licht je Schauplatz: Umgebung, Stärke, Sonne, Stärke
const LIGHTS := [
	[Color(0.62, 0.55, 0.58), 1.0, Color(1.0, 0.82, 0.6), 1.0],
	[Color(0.42, 0.44, 0.74), 1.0, Color(0.72, 0.84, 1.0), 0.62],
	[Color(0.62, 0.7, 0.68), 1.0, Color(1.0, 0.95, 0.84), 0.95],
	[Color(0.58, 0.42, 0.68), 1.0, Color(1.0, 0.8, 0.86), 0.62],
	[Color(0.62, 0.46, 0.42), 0.95, Color(1.0, 0.72, 0.46), 0.8],
	[Color(0.6, 0.66, 0.84), 1.0, Color(1.0, 0.92, 0.86), 0.85],
]

var index := 0
var _ready_shown := false
var _crowd: Crowd
var _spin: Array = [] # [Knoten, Umdrehungen je Sekunde]


static func origin_of(p_index: int) -> Vector3:
	return Vector3(p_index * SPACING, 0.0, 0.0)


## Platz auf der Bank (in Arena-Koordinaten): Füße der sitzenden Figur.
static func seat(seat_index: int) -> Vector3:
	var i := seat_index % SEATS
	return Vector3((i - (SEATS - 1) / 2.0) * SEAT_GAP, BENCH_TOP - 0.15, BENCH_Z)


## Staffelkampf: count Wartende, mittig und mit so viel Platz dazwischen, wie die Bank hergibt.
static func team_seat(place: int, count: int) -> Vector3:
	var gap := clampf(TEAM_BENCH / count, SEAT_GAP, TEAM_GAP)
	return Vector3((place - (count - 1) / 2.0) * gap, BENCH_TOP - 0.15, BENCH_Z)


func build(p_index: int) -> void:
	index = p_index
	name = "Arena%d" % index
	position = origin_of(index)
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	var theme: Array = THEMES[index % THEMES.size()]
	_ring(theme)
	_sky(theme)
	_crowd = Crowd.new()
	add_child(_crowd)
	_crowd.rng.seed = 40 + index
	_crowd.add_rows(Vector3(-12.5, 1.25, -6.6), Vector3(12.5, 1.25, -6.6), 2, Vector3(0, 0.5, -0.95), Color.TRANSPARENT, 0.9, (theme[1] as Color).darkened(0.35))
	_crowd.set_mood(0.2)
	var poly := LowPoly.new(200 + index)
	match index % THEMES.size():
		0:
			_temple(poly)
		1:
			_harbour(poly)
		2:
			_bamboo(poly)
		3:
			_fair(poly)
		4:
			_steam(poly)
		_:
			_mountain(poly)
	poly.commit(self, false)


func _process(delta: float) -> void:
	for entry: Array in _spin:
		(entry[0] as Node3D).rotation.z += TAU * float(entry[1]) * delta


## Nur die gezeigte Arena wird gezeichnet und bewegt. Liefert true, wenn sich etwas geändert hat.
func set_shown(value: bool) -> bool:
	if visible == value and _ready_shown:
		return false
	_ready_shown = true
	visible = value
	set_process(value)
	return true


## Licht des Schauplatzes; die Kämpfer bleiben überall gut zu sehen.
func set_light(world: WorldEnvironment, sun: DirectionalLight3D) -> void:
	if not world.has_meta(&"eigen"): # eigene Kopie: Das Environment der Szene teilen sich alle späteren Runden
		world.environment = world.environment.duplicate()
		world.set_meta(&"eigen", true)
	var light: Array = LIGHTS[index % LIGHTS.size()]
	world.environment.ambient_light_color = light[0]
	world.environment.ambient_light_energy = light[1]
	world.environment.fog_light_color = (THEMES[index % THEMES.size()][4] as Color).darkened(0.15)
	sun.light_color = light[2]
	sun.light_energy = light[3]


## Publikum jubelt so viele Sekunden.
func cheer(seconds: float) -> void:
	if _crowd:
		_crowd.cheer(seconds)


# --- Ring ------------------------------------------------------------------------------------

func _ring(theme: Array) -> void:
	var poly := LowPoly.new(100 + index)
	var rng := poly.rng
	var half := FighterSim.HALF_WIDTH
	var ground: Color = theme[0]
	var edge: Color = theme[1]
	var accent: Color = theme[2]
	# Dielen längs, in der Mitte ein großes Emblem
	for row in 9:
		var z := -2.0 + row * 0.57
		var x := -half - 1.0
		while x < half + 1.0:
			var long := minf(rng.randf_range(1.8, 3.4), half + 1.0 - x)
			poly.block(Vector3(long - 0.03, 0.1, 0.54), Vector3(x + long / 2.0, -0.05, z), ground.lightened(rng.randf() * 0.07).darkened(rng.randf() * 0.08))
			x += long
	poly.block(Vector3(half * 2.0 + 2.0, 0.5, 5.1), Vector3(0, -0.36, 0.28), edge.darkened(0.45))
	for ring: Array in [[1.6, edge, 0.004], [1.45, ground.lightened(0.14), 0.008], [1.2, edge, 0.012]]:
		poly.cone(ring[0], ring[0], 0.002, Vector3(0, ring[2], 0.3), ring[1], 28)
	for i in 3: # Krone
		var x := (i - 1) * 0.5
		poly.tri(Vector3(x - 0.27, 0.024, 0.55), Vector3(x * 1.35, 0.024, -0.35 - 0.2 * float(i == 1)), Vector3(x + 0.27, 0.024, 0.55), accent.darkened(0.1 * (i % 2)))
	poly.block(Vector3(1.54, 0.004, 0.24), Vector3(0, 0.022, 0.72), accent)
	for side: float in [-1.0, 1.0]: # Startlinien
		poly.block(Vector3(0.12, 0.01, 2.2), Vector3(side * 3.0, 0.004, 0.3), CREAM)
	# Vorderkante mit Lichtern
	poly.block(Vector3(half * 2.0 + 2.2, 0.62, 0.25), Vector3(0, -0.32, 2.88), edge)
	poly.block(Vector3(half * 2.0 + 2.2, 0.08, 0.3), Vector3(0, 0.0, 2.88), accent)
	for i in 15:
		poly.block(Vector3(0.16, 0.16, 0.08), Vector3(-half - 0.35 + i * 1.05, -0.3, 3.02), Color(1.9, 1.5, 0.8), Vector3(0, 0, 0.78), true)
	poly.block(Vector3(SPACING, 0.2, 18.0), Vector3(0, -0.72, -2.0), edge.darkened(0.55))
	# Pfosten und Seile nur hinten: Vorn würden sie den Kampf an der Wand verdecken
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * (half + 0.3), 0, -1.35)
		poly.cone(0.27, 0.22, 2.7, foot, edge, 8)
		poly.cone(0.36, 0.36, 0.16, foot + Vector3(0, 2.68, 0), accent, 8)
		poly.rock(Vector3.ONE * 0.24, foot + Vector3(0, 3.0, 0), Color(1.9, 1.5, 0.8) * Color(accent.lightened(0.5)), 0.0, 8)
		for h: float in [0.8, 1.5, 2.2]:
			poly.block(Vector3(0.3, 0.32, 0.42), foot + Vector3(-side * 0.22, h, 0.12), accent)
		poly.cone(0.27, 0.24, 0.5, Vector3(side * (half + 0.3), 0, 1.8), edge, 8)
	for h: float in [0.8, 1.5, 2.2]:
		poly.block(Vector3(half * 2.0 + 0.5, 0.075, 0.075), Vector3(0, h, -1.35), [CREAM, accent, CREAM][int(h * 1.4) % 3])
	# Zuschauerbank mit Kissen
	poly.block(Vector3(SEATS * SEAT_GAP + 1.0, BENCH_TOP - 0.12, 1.1), Vector3(0, (BENCH_TOP - 0.12) / 2.0, BENCH_Z - 0.1), edge.darkened(0.2))
	for i in SEATS:
		poly.block(Vector3(SEAT_GAP - 0.1, 0.12, 0.8), seat(i) + Vector3(0, 0.09, 0), accent.lerp(edge, 0.25 + 0.3 * (i % 2)))
		poly.block(Vector3(0.9, 0.9, 0.06), Vector3((i - 5) * SEAT_GAP, 0.95, BENCH_Z + 0.47), edge.lightened(0.06 + 0.08 * (i % 2)))
	poly.commit(self)


func _sky(theme: Array) -> void:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(76, 30)
	node.mesh = quad
	node.position = Vector3(0, 11.0, -34.0)
	var material := ShaderMaterial.new()
	material.shader = SkyShader
	material.set_shader_parameter(&"top", theme[3])
	material.set_shader_parameter(&"bottom", theme[4])
	material.set_shader_parameter(&"light", theme[5])
	material.set_shader_parameter(&"light_at", Vector3(theme[6][0], theme[6][1], theme[6][2]))
	material.set_shader_parameter(&"stars", theme[7])
	material.set_shader_parameter(&"clouds", theme[8])
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Lichterkette von a nach b.
static func _bulbs(poly: LowPoly, a: Vector3, b: Vector3, count: int, sag: float, tints: Array) -> void:
	var last := a
	for i in range(1, count + 1):
		var t := float(i) / count
		var at := a.lerp(b, t) - Vector3(0, sin(t * PI) * sag, 0)
		var way := at - last
		poly.box(Vector3(0.03, 0.03, way.length()), Transform3D(Basis.looking_at(way), (at + last) / 2.0), DARK)
		poly.block(Vector3.ONE * 0.17, at - Vector3(0, 0.12, 0), tints[i % tints.size()], Vector3(0.6, 0.6, 0), true)
		last = at


# --- Schauplätze -----------------------------------------------------------------------------

## Überwucherter Tempel im Urwald, Sonne geht unter.
func _temple(poly: LowPoly) -> void:
	var rng := poly.rng
	var stone := Color(0.62, 0.56, 0.5)
	for step in 7: # Stufenpyramide
		poly.block(Vector3(17.0 - step * 2.1, 1.7, 9.0 - step), Vector3(0, 0.8 + step * 1.6, -23), stone.darkened(0.05 * (step % 2)))
		for i in 5 - step / 2:
			poly.rock(Vector3(0.7, 0.4, 0.6), Vector3(rng.randf_range(-7.5, 7.5) * (1.0 - step * 0.12), 1.8 + step * 1.6, -18.6 - step * 0.5), Color(0.32, 0.52, 0.3), 0.25, 7)
	poly.block(Vector3(2.6, 11.0, 5.0), Vector3(0, 5.4, -20.6), stone.lightened(0.12))
	poly.block(Vector3(1.6, 1.9, 0.4), Vector3(0, 12.6, -19.7), Color(1.9, 1.1, 0.4), Vector3.ZERO, true)
	for side: float in [-1.0, 1.0]:
		for k in 2: # Steinerne Wächter
			var at := Vector3(side * (8.2 + k * 5.4), 0, -14.0 - k * 2.0)
			poly.block(Vector3(3.0, 5.4, 2.6), at + Vector3(0, 2.7, 0), stone.lightened(0.05))
			poly.block(Vector3(3.4, 0.7, 3.0), at + Vector3(0, 5.6, 0), stone.darkened(0.12))
			for eye: float in [-0.7, 0.7]:
				poly.block(Vector3(0.75, 0.55, 0.2), at + Vector3(eye, 4.4, 1.3), stone.darkened(0.5))
				poly.block(Vector3(0.3, 0.3, 0.25), at + Vector3(eye, 4.35, 1.34), Color(0.5, 1.8, 1.0), Vector3.ZERO, true)
			poly.block(Vector3(0.7, 1.1, 0.7), at + Vector3(0, 3.6, 1.4), stone.lightened(0.12))
			poly.block(Vector3(1.9, 0.36, 0.2), at + Vector3(0, 2.6, 1.3), stone.darkened(0.45))
	for i in 24:
		var x := rng.randf_range(-24, 24)
		var z := rng.randf_range(-29, -17)
		if absf(x) < 9.5 and z > -28.0:
			x += 11.0 * signf(x + 0.01)
		poly.tree(Vector3(x, 0, z), rng.randf_range(6.0, 11.0), Color(0.24, 0.42, 0.28).lightened(rng.randf() * 0.1))
	for i in 16: # Lianen von oben
		var x := -15.0 + i * 2.0 + rng.randf_range(-0.6, 0.6)
		for k in rng.randi_range(4, 9):
			poly.rock(Vector3(0.16, 0.3, 0.14), Vector3(x + 0.12 * sin(k * 1.2), 10.4 - k * 0.45, -10.6), Color(0.28, 0.5, 0.28).darkened(0.05 * (k % 2)), 0.2, 5)


## Containerhafen bei Nacht mit Kränen, Frachter und Leuchtschrift.
func _harbour(poly: LowPoly) -> void:
	var rng := poly.rng
	var tints: Array[Color] = [Color(0.62, 0.26, 0.3), Color(0.2, 0.42, 0.56), Color(0.7, 0.5, 0.22), Color(0.26, 0.46, 0.4)]
	for x in 9:
		var stack := 2 + (x * 5) % 3
		for y in stack:
			var at := Vector3(-18.0 + x * 4.5, 1.3 + y * 2.3, -13.6 - (x % 2) * 1.6)
			var tint := tints[(x * 3 + y) % 4].darkened(0.12)
			poly.block(Vector3(4.3, 2.2, 2.4), at, tint)
			for k in 7:
				poly.block(Vector3(0.16, 1.9, 0.08), at + Vector3(-1.8 + k * 0.6, 0, 1.22), tint.lightened(0.12))
	for i in 3: # Kräne
		var at := Vector3(-13.0 + i * 13.0, 0, -22.0)
		for x: float in [-2.0, 2.0]:
			poly.block(Vector3(0.6, 13.0, 0.6), at + Vector3(x, 6.5, 0), Color(0.5, 0.34, 0.42))
		poly.block(Vector3(11.0, 0.7, 0.8), at + Vector3(2.0, 12.6, 0), Color(0.5, 0.34, 0.42))
		poly.block(Vector3(0.08, 5.0, 0.08), at + Vector3(5.6, 10.0, 0), DARK)
		poly.block(Vector3(3.4, 1.8, 1.8), at + Vector3(5.6, 6.8, 0), tints[i])
		poly.block(Vector3(0.4, 0.4, 0.4), at + Vector3(-3.2, 13.2, 0), Color(2.4, 0.4, 0.4), Vector3.ZERO, true)
	poly.block(Vector3(30, 5.0, 3.0), Vector3(2, 3.2, -28), Color(0.16, 0.2, 0.34)) # Frachter
	poly.block(Vector3(5.0, 6.0, 2.6), Vector3(12, 8.0, -28), Color(0.5, 0.52, 0.64))
	for i in 12:
		poly.block(Vector3(0.5, 0.4, 0.1), Vector3(10.4 + (i % 4) * 1.0, 6.8 + (i / 4) * 1.3, -26.6), Color(1.8, 1.4, 0.7), Vector3.ZERO, true)
	# Leuchtzeichen: Faust in einem Ring aus Neonröhren
	var center := Vector3(0, 8.6, -12.6)
	for i in 28:
		var a := TAU * i / 28.0
		poly.block(Vector3(0.12, 0.52, 0.12), center + Vector3(cos(a), sin(a), 0) * 2.2, Color(0.5, 1.7, 2.2), Vector3(0, 0, a), true)
	for i in 4:
		poly.block(Vector3(0.42, 0.62, 0.16), center + Vector3(-0.72 + i * 0.48, 0.55, 0), Color(2.2, 0.6, 1.3), Vector3.ZERO, true)
	poly.block(Vector3(1.86, 0.75, 0.16), center + Vector3(0, -0.25, 0), Color(2.2, 0.6, 1.3), Vector3.ZERO, true)
	poly.block(Vector3(1.2, 0.6, 0.16), center + Vector3(0, -1.05, 0), Color(2.2, 0.6, 1.3), Vector3.ZERO, true)
	for x: float in [-10.5, 10.5]: # Flutlicht
		poly.block(Vector3(0.25, 9.0, 0.25), Vector3(x, 4.5, -10.8), STEEL.darkened(0.4))
		for i in 4:
			poly.block(Vector3(0.7, 0.5, 0.2), Vector3(x - 0.4 + (i % 2) * 0.8, 8.6 + (i / 2) * 0.6, -10.6), Color(1.9, 2.0, 2.2), Vector3(0.3, 0, 0), true)
	for i in 30: # Lichter der Stadt am anderen Ufer
		poly.block(Vector3(0.3, 0.3, 0.1), Vector3(rng.randf_range(-26, 26), rng.randf_range(6.0, 7.6), -32.0), [Color(1.7, 1.3, 0.6), Color(0.8, 1.4, 1.9)][i % 2], Vector3.ZERO, true)


## Bambusgarten mit Wasserfall, Brücke und Papierlaternen.
func _bamboo(poly: LowPoly) -> void:
	var rng := poly.rng
	for i in 9: # Felswand
		poly.rock(Vector3(rng.randf_range(3.5, 5.0), rng.randf_range(6.0, 9.5), 3.0), Vector3(-20.0 + i * 5.0, 2.0, -28.0), Color(0.5, 0.56, 0.56).lightened(rng.randf() * 0.1), 0.3, 8)
		poly.rock(Vector3(3.0, 1.2, 2.4), Vector3(-20.0 + i * 5.0, 9.0 + (i % 3), -27.4), Color(0.42, 0.62, 0.38), 0.25, 8)
	for i in 9: # Wasserfall
		poly.block(Vector3(0.46, 11.0, 0.3), Vector3(5.0 + i * 0.44, 5.2, -23.8 + 0.12 * sin(i * 2.0)), Color(0.72, 0.9, 0.95).lightened(0.3 * (i % 2)))
	for i in 9:
		poly.rock(Vector3(0.9, 0.6, 0.8), Vector3(4.4 + i * 0.6, 0.4, -22.8), Color(0.94, 0.98, 1.0), 0.2, 7)
	for i in 46: # Bambus
		var x := rng.randf_range(-20, 20)
		if x > 2.5 and x < 11.0:
			x -= 14.0
		var at := Vector3(x, 0, rng.randf_range(-19.0, -11.5))
		var tone := Color(0.46, 0.64, 0.32).lightened(rng.randf() * 0.14)
		var lean := rng.randf_range(-0.06, 0.06)
		for k in 7:
			poly.cone(0.15, 0.135, 1.62, at + Vector3(-lean * k * 1.65, k * 1.65, 0), tone.darkened(0.08 * (k % 2)), 6, Vector3(0, 0, lean))
			poly.cone(0.18, 0.18, 0.08, at + Vector3(-lean * k * 1.65, k * 1.65, 0), tone.darkened(0.25), 6)
			if k > 2:
				var side := 1.0 if (k + i) % 2 else -1.0
				poly.block(Vector3(1.1, 0.05, 0.24), at + Vector3(side * 0.6, k * 1.65 + 0.2, 0.1), tone.lightened(0.1), Vector3(0, rng.randf(), side * -0.5))
	for i in 13: # Bogenbrücke
		var t := (i - 6) / 6.0
		poly.block(Vector3(0.62, 0.2, 2.0), Vector3(-9.0 + t * 4.0, 4.6 - t * t * 1.6, -11.4), Color(0.74, 0.26, 0.22), Vector3(0, 0, -t * 0.7))
		if i % 2 == 0:
			poly.block(Vector3(0.16, 1.2, 0.16), Vector3(-9.0 + t * 4.0, 5.3 - t * t * 1.6, -10.5), Color(0.6, 0.2, 0.18))
	for i in 7: # Papierlaternen
		var at := Vector3(-9.6 + i * 3.2, 6.5 + 0.35 * (i % 2), -10.4)
		poly.block(Vector3(0.04, 3.0, 0.04), at + Vector3(0, 1.8, 0), DARK)
		poly.rock(Vector3(0.44, 0.5, 0.44), at, Color(1.0, 0.72, 0.42) if i % 2 else CREAM, 0.0, 10)
		poly.block(Vector3(0.34, 0.5, 0.34), at + Vector3(0, 0, 0.26), Color(1.9, 1.3, 0.6), Vector3.ZERO, true)
		for y: float in [-0.52, 0.46]:
			poly.cone(0.24, 0.24, 0.09, at + Vector3(0, y, 0), Color(0.62, 0.2, 0.2), 9)


## Rummelplatz bei Nacht: Riesenrad, Zelte, Buden.
func _fair(poly: LowPoly) -> void:
	var tints: Array[Color] = [Color(0.92, 0.34, 0.42), Color(0.98, 0.76, 0.34), Color(0.4, 0.72, 0.86), Color(0.68, 0.5, 0.88)]
	var glows := [Color(2.0, 1.4, 0.5), Color(2.0, 0.6, 1.0), Color(0.6, 1.6, 2.0), Color(1.0, 2.0, 0.8)]
	var wheel := Node3D.new()
	wheel.position = Vector3(-7.5, 8.6, -23)
	add_child(wheel)
	_spin.append([wheel, 0.02])
	var rim := LowPoly.new(1)
	for i in 36:
		var a := TAU * i / 36.0
		rim.block(Vector3(0.22, 1.3, 0.3), Vector3(cos(a), sin(a), 0) * 7.0, STEEL.darkened(0.2), Vector3(0, 0, a))
		rim.block(Vector3(0.26, 0.26, 0.2), Vector3(cos(a), sin(a), 0) * 7.0 + Vector3(0, 0, 0.3), glows[i % 4], Vector3.ZERO, true)
		if i % 3 == 0:
			rim.block(Vector3(0.14, 7.0, 0.14), Vector3(cos(a), sin(a), 0) * 3.5, STEEL.darkened(0.3), Vector3(0, 0, a - PI / 2.0))
			rim.rock(Vector3(0.9, 0.9, 0.7), Vector3(cos(a), sin(a), 0) * 7.7, tints[(i / 3) % 4], 0.0, 8)
	rim.commit(wheel, false)
	for x: float in [-3.4, 3.4]:
		poly.block(Vector3(0.5, 10.0, 0.5), Vector3(-7.5 + x * 0.5, 4.2, -23.6), STEEL.darkened(0.3), Vector3(0, 0, x * 0.1))
	for i in 3: # Zirkuszelte
		var at := Vector3([5.0, 13.5, -18.0][i], 0, [-20.0, -16.5, -16.0][i])
		var size: float = [1.25, 0.9, 0.85][i]
		for k in 12:
			var a0 := TAU * k / 12.0
			var a1 := TAU * (k + 1) / 12.0
			var tint := tints[i] if k % 2 else CREAM.darkened(0.08)
			var p0 := at + Vector3(cos(a0) * 4.6, 3.6, sin(a0) * 4.6) * Vector3(size, size, size)
			var p1 := at + Vector3(cos(a1) * 4.6, 3.6, sin(a1) * 4.6) * Vector3(size, size, size)
			var foot := Vector3(0, -3.6 * size, 0)
			poly.quad(p1, p0, p0 + foot, p1 + foot, tint)
			poly.tri(p0, p1, at + Vector3(0, 8.4 * size, 0), tint)
		poly.cone(0.1, 0.05, 1.6, at + Vector3(0, 8.3 * size, 0), CREAM, 5)
		poly.block(Vector3(1.1, 0.6, 0.06), at + Vector3(0.6, 8.3 * size + 1.3, 0), tints[(i + 1) % 4])
	for i in 6: # Buden
		var at := Vector3(-15.0 + i * 6.0, 0, -12.4)
		poly.block(Vector3(4.2, 4.6, 1.8), at + Vector3(0, 2.3, 0), tints[(i + 1) % 4].darkened(0.35))
		for k in 7:
			poly.block(Vector3(0.6, 0.1, 1.5), at + Vector3(-1.8 + k * 0.6, 5.0, 1.2), tints[i % 4] if k % 2 else CREAM, Vector3(0.45, 0, 0))
		poly.block(Vector3(3.2, 0.9, 0.1), at + Vector3(0, 4.0, 0.95), Color(1.5, 1.1, 0.55), Vector3.ZERO, true)
	_bulbs(poly, Vector3(-16, 8.6, -10.8), Vector3(0, 8.2, -10.8), 18, 1.5, glows)
	_bulbs(poly, Vector3(0, 8.2, -10.8), Vector3(16, 8.6, -10.8), 18, 1.5, glows)


## Dampfwerk: Kessel, Rohre, drehende Zahnräder, Glut.
func _steam(poly: LowPoly) -> void:
	var copper := Color(0.72, 0.42, 0.28)
	var iron := Color(0.34, 0.33, 0.38)
	poly.block(Vector3(50, 15.0, 1.0), Vector3(0, 6.5, -24), Color(0.36, 0.25, 0.24))
	for x in 26:
		for y in 9:
			if (x * 7 + y * 3) % 4 == 0:
				poly.block(Vector3(1.5, 0.6, 0.1), Vector3(-19.5 + x * 1.6 + (y % 2) * 0.8, 1.0 + y * 1.4, -23.46), Color(0.44, 0.3, 0.27))
	for i in 5: # Bogenfenster mit Glut dahinter
		var at := Vector3(-16.0 + i * 8.0, 7.2, -23.3)
		poly.block(Vector3(3.0, 4.6, 0.2), at, Color(1.7, 0.75, 0.3), Vector3.ZERO, true)
		poly.cone(1.5, 1.5, 0.2, at + Vector3(0, 2.3, -0.1), Color(1.0, 0.55, 0.25), 14, Vector3(PI / 2.0, 0, 0))
		for k in 3:
			poly.block(Vector3(0.16, 6.2, 0.2), at + Vector3(-1.0 + k, 0.4, 0.14), iron)
		for k in 3:
			poly.block(Vector3(3.2, 0.16, 0.2), at + Vector3(0, -1.6 + k * 1.6, 0.14), iron)
	for i in 4: # Kessel
		var at := Vector3(-14.5 + i * 9.6, 0, -15.5)
		poly.cone(2.1, 2.1, 6.0, at, copper, 14)
		poly.rock(Vector3(2.1, 1.4, 2.1), at + Vector3(0, 6.0, 0), copper.lightened(0.08), 0.0, 14)
		for y: float in [1.0, 3.2, 5.4]:
			poly.cone(2.2, 2.2, 0.26, at + Vector3(0, y, 0), iron, 14)
		poly.cone(0.75, 0.75, 0.3, at + Vector3(0, 4.3, 2.0), CREAM, 12, Vector3(PI / 2.0, 0, 0))
		poly.block(Vector3(0.09, 0.6, 0.06), at + Vector3(0.14, 4.5, 2.36), Color(0.8, 0.2, 0.15), Vector3(0, 0, -0.6 + i * 0.4))
		poly.cone(0.5, 0.5, 6.0, at + Vector3(0, 7.0, 0), iron, 9)
	for i in 4: # Rohre quer
		poly.cone(0.34, 0.34, 40.0, Vector3(-20, 8.0 + i * 0.95, -13.0 - i * 0.5), [copper, iron, copper.darkened(0.2), STEEL.darkened(0.3)][i], 9, Vector3(0, 0, -PI / 2.0))
	for i in 5:
		var gear := Node3D.new()
		var big: float = [2.3, 1.5, 1.9, 1.3, 2.1][i]
		gear.position = Vector3([-9.7, -6.1, 0.2, 9.4, 12.6][i], [5.3, 6.9, 7.0, 7.3, 5.4][i], -12.4)
		add_child(gear)
		_spin.append([gear, (0.09 if i % 2 else -0.09) * 2.0 / big])
		var teeth := LowPoly.new(i)
		var tone: Color = [Color(0.8, 0.6, 0.3), iron.lightened(0.1), copper][i % 3]
		teeth.cone(big * 0.86, big * 0.86, 0.36, Vector3(0, 0, -0.18), tone, 20, Vector3(PI / 2.0, 0, 0))
		teeth.cone(big * 0.6, big * 0.6, 0.42, Vector3(0, 0, -0.2), tone.darkened(0.25), 16, Vector3(PI / 2.0, 0, 0))
		teeth.cone(big * 0.22, big * 0.22, 0.6, Vector3(0, 0, -0.26), iron, 10, Vector3(PI / 2.0, 0, 0))
		for k in 12:
			var a := TAU * k / 12.0
			teeth.block(Vector3(big * 0.3, big * 0.24, 0.34), Vector3(cos(a), sin(a), 0) * big * 0.93, tone, Vector3(0, 0, a))
			if k % 3 == 0:
				teeth.block(Vector3(big * 0.75, big * 0.13, 0.5), Vector3(cos(a), sin(a), 0) * big * 0.42, tone, Vector3(0, 0, a))
		teeth.commit(gear, false)
	for x: float in [-3.2, 6.4]: # Dampf
		var steam := CPUParticles3D.new()
		steam.position = Vector3(x, 7.2, -14.0)
		steam.amount = 14
		steam.lifetime = 3.0
		steam.preprocess = 3.0
		steam.direction = Vector3.UP
		steam.spread = 14.0
		steam.gravity = Vector3(0.3, 0.4, 0)
		steam.initial_velocity_min = 0.9
		steam.initial_velocity_max = 1.6
		var mesh := SphereMesh.new()
		mesh.radius = 0.4
		mesh.height = 0.8
		mesh.radial_segments = 7
		mesh.rings = 4
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.9, 0.82, 0.78, 0.32)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material = material
		steam.mesh = mesh
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(0.6, 1.0))
		curve.add_point(Vector2(1, 0))
		steam.scale_amount_curve = curve
		steam.scale_amount_max = 1.8
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(steam)


## Bergkloster im Schnee mit Glocke, Fahnenschnüren und Gipfeln.
func _mountain(poly: LowPoly) -> void:
	var rng := poly.rng
	for i in 9:
		var at := Vector3(-28.0 + i * 7.0, -1.0, -30.0 + (i % 2) * 2.0)
		var tall := rng.randf_range(8.0, 13.5)
		var tone := Color(0.42, 0.46, 0.64).lightened(rng.randf() * 0.08)
		poly.cone(tall * 0.7, tall * 0.26, tall * 0.62, at, tone, 7, Vector3(0, i, 0))
		poly.cone(tall * 0.27, 0.0, tall * 0.42, at + Vector3(0, tall * 0.61, 0), Color(0.96, 0.96, 1.0), 7, Vector3(0, i, 0))
	for side: float in [-1.0, 1.0]: # Klostergebäude
		for k in 3:
			var wide := 8.6 - k * 2.0
			var at := Vector3(side * 13.0, 0.9 + k * 3.3, -18.5)
			poly.block(Vector3(wide, 3.0, 5.0 - k), at + Vector3(0, 0.8, 0), Color(0.86, 0.8, 0.74) if k % 2 == 0 else Color(0.66, 0.32, 0.28))
			poly.block(Vector3(wide + 1.8, 0.36, 6.2 - k), at + Vector3(0, 2.5, 0), Color(0.3, 0.36, 0.5))
			poly.block(Vector3(wide + 1.9, 0.18, 6.3 - k), at + Vector3(0, 2.75, 0), Color(0.96, 0.97, 1.0))
			for tip: float in [-1.0, 1.0]:
				poly.block(Vector3(1.0, 0.3, 0.7), at + Vector3(tip * (wide / 2.0 + 1.1), 2.8, 2.7 - k * 0.5), Color(0.3, 0.36, 0.5), Vector3(0, 0, tip * 0.5))
			for n in 3 - k / 2:
				poly.block(Vector3(0.8, 1.3, 0.1), at + Vector3((n - 1) * 2.0, 0.9, 2.52 - k * 0.5), Color(1.9, 1.2, 0.5), Vector3.ZERO, true)
	for x: float in [-3.0, 3.0]: # Glockentor
		poly.cone(0.42, 0.36, 8.4, Vector3(x, 0, -14.5), Color(0.66, 0.28, 0.25), 9)
	poly.block(Vector3(9.4, 0.6, 0.9), Vector3(0, 8.5, -14.5), Color(0.66, 0.28, 0.25))
	poly.block(Vector3(10.4, 0.36, 1.3), Vector3(0, 9.0, -14.5), Color(0.3, 0.36, 0.5))
	poly.block(Vector3(10.5, 0.2, 1.35), Vector3(0, 9.26, -14.5), Color(0.96, 0.97, 1.0))
	poly.cone(1.25, 0.8, 1.9, Vector3(0, 5.6, -14.5), Color(0.82, 0.62, 0.3), 12)
	poly.cone(1.4, 1.3, 0.25, Vector3(0, 5.5, -14.5), Color(0.9, 0.7, 0.36), 12)
	poly.block(Vector3(0.14, 1.0, 0.14), Vector3(0, 7.9, -14.5), DARK)
	var flags: Array[Color] = [Color(0.9, 0.32, 0.3), Color(0.98, 0.8, 0.36), Color(0.36, 0.66, 0.5), Color(0.34, 0.54, 0.86), CREAM]
	for line in 3:
		var from := Vector3([-15.0, 0.0, -11.0][line], [9.6, 9.0, 7.0][line], -11.6 - line * 0.5)
		var to := Vector3([0.0, 15.0, 11.0][line], [9.0, 9.6, 7.0][line], -11.6 - line * 0.5)
		for i in 15:
			var t := (i + 0.5) / 15.0
			var at := from.lerp(to, t) - Vector3(0, sin(t * PI) * 1.2, 0)
			poly.block(Vector3(0.62, 0.72, 0.05), at - Vector3(0, 0.36, 0), flags[(i + line) % 5], Vector3(0.12 * sin(i * 1.7), 0, 0.1 * cos(i)))
	for i in 12:
		poly.pine(Vector3(rng.randf_range(-22, 22), 0, -21.5), rng.randf_range(4.0, 7.0), Color(0.24, 0.4, 0.42))
	var snow := CPUParticles3D.new()
	snow.position = Vector3(0, 9.0, -6.0)
	snow.amount = 90
	snow.lifetime = 8.0
	snow.preprocess = 8.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(14, 0.5, 5)
	snow.direction = Vector3(0.3, -1, 0)
	snow.spread = 20.0
	snow.gravity = Vector3.ZERO
	snow.initial_velocity_min = 0.8
	snow.initial_velocity_max = 1.5
	var flake := BoxMesh.new()
	flake.size = Vector3.ONE * 0.07
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(1.0, 1.0, 1.0)
	flake.material = white
	snow.mesh = flake
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(snow)
