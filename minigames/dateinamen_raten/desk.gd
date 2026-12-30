extends Node3D
## Kulisse von Dateinamen-Raten: ein riesiger Schreibtisch bei Nacht. Die Spieler stehen auf den Tasten einer Tastatur,
## hinter ihnen der Bildschirm, auf dem das Spiel läuft (die Anzeige desktop_hud.gd liegt genau in seinem Rahmen).
## Nur Optik, auf dem dedizierten Server ohne Wirkung.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Fx := preload("res://minigames/shared/fx.gd")

## Bildschirm des Monitors im Bild (1280×720). desktop_hud.gd zeichnet hinein, hier entsteht der Rahmen darum herum.
const SCREEN := Rect2(60, 54, 1160, 434)
const CAMERA_AT := Vector3(0, 5.0, 11.7)
const FOV := 50.0
const SCREEN_Z := -2.0
const BEZEL := 0.34

const ROW_WIDTH := 14.0
## Zwei Tastenreihen: Wer in der hinteren steht, ist versetzt und etwas höher, so liegen die Namen nicht aufeinander.
const FRONT := Vector3(0, 0, 0)
const BACK := Vector3(0, 0.12, -1.05)
const DESK_Y := -0.45
## Hier stehen die Sieger im Schlussbild: auf dem Tisch vor der Tastatur.
const WINNERS := Vector3(0, DESK_Y, 2.4)
const KEY := Vector3(0.94, 0.3, 0.86)

const PLASTIC := Color(0.2, 0.18, 0.28)
const CAP := Color(0.34, 0.31, 0.46)
const WOOD := Color(0.46, 0.28, 0.18)
const DONE := Color(0.3, 0.95, 0.5)

var _caps: Dictionary = {} # Peer-ID -> { "node", "material", "home": Vector3, "color": Color }
var _fx: Fx
var _steam: CPUParticles3D


## Plätze der Spieler auf der Tastatur, von links nach rechts.
static func places(count: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var spacing := minf(2.2, ROW_WIDTH / maxf(1.0, count - 1.0))
	for i in count:
		var row := BACK if count > 2 and i % 2 == 1 else FRONT
		result.append(row + Vector3((i - (count - 1) / 2.0) * spacing, 0, 0))
	return result


func build(game: Node, ids: Array[int], homes: Array[Vector3]) -> void:
	if NetworkManager.is_dedicated_server():
		return
	_fx = Fx.of(game)
	_room()
	_monitor()
	_keyboard(homes)
	_mug(Vector3(-9.0, DESK_Y, -0.9))
	_mouse(Vector3(9.0, DESK_Y, -0.3))
	_clutter()
	for i in ids.size():
		_make_cap(ids[i], homes[i])


## Taste leuchtet auf und federt: Der Spieler ist fertig.
func press(id: int) -> void:
	if not _caps.has(id):
		return
	var cap: Dictionary = _caps[id]
	(cap["material"] as StandardMaterial3D).emission = DONE
	(cap["material"] as StandardMaterial3D).albedo_color = DONE.darkened(0.2)
	var node: Node3D = cap["node"]
	var tween := node.create_tween()
	tween.tween_property(node, "position:y", (cap["home"] as Vector3).y - 0.12, 0.07)
	tween.tween_property(node, "position:y", (cap["home"] as Vector3).y, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fx.ring((cap["home"] as Vector3) + Vector3.UP * (KEY.y / 2.0 + 0.05), DONE, 0.9)


## Alle Tasten wieder in der Farbe ihres Spielers.
func calm() -> void:
	for id: int in _caps:
		_set_color(_caps[id])


func remove(id: int) -> void:
	if _caps.has(id):
		_set_color(_caps[id].merged({ "color": CAP }, true))


func celebrate(at: Vector3, color: Color) -> void:
	if _fx:
		_fx.confetti(at + Vector3.UP * 1.9, [color, PartyTheme.GOLD, Color.WHITE], 26, 0.7)


func _set_color(cap: Dictionary) -> void:
	var material: StandardMaterial3D = cap["material"]
	material.albedo_color = (cap["color"] as Color).lerp(CAP, 0.35)
	material.emission = (cap["color"] as Color).darkened(0.72)


func _make_cap(id: int, home: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.roughness = 0.6
	material.emission_enabled = true # von Anfang an, später ändert sich nur die Farbe
	var mesh := BoxMesh.new()
	mesh.size = KEY
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	var at := home - Vector3.UP * (KEY.y / 2.0)
	node.position = at
	add_child(node)
	_caps[id] = { "node": node, "material": material, "home": at, "color": NetworkManager.get_player_color(id) }
	_set_color(_caps[id])


## Pixel im Bild -> Punkt auf der Ebene des Bildschirms.
func _on_screen(pixel: Vector2) -> Vector3:
	var scale_px := 720.0 / (2.0 * tan(deg_to_rad(FOV / 2.0)) * (CAMERA_AT.z - SCREEN_Z))
	return Vector3((pixel.x - 640.0) / scale_px, CAMERA_AT.y - (pixel.y - 360.0) / scale_px, SCREEN_Z)


func _monitor() -> void:
	var a := _on_screen(SCREEN.position)
	var b := _on_screen(SCREEN.end)
	var middle := (a + b) / 2.0
	var size := Vector2(b.x - a.x, a.y - b.y)
	var poly := LowPoly.new(21)
	var frame := PLASTIC.darkened(0.25)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(BEZEL, size.y + BEZEL * 2.0, 0.5), middle + Vector3(side * (size.x + BEZEL) / 2.0, 0, -0.15), frame)
		poly.block(Vector3(size.x, BEZEL, 0.5), middle + Vector3(0, side * (size.y + BEZEL) / 2.0, -0.15), frame)
	poly.block(Vector3(size.x + 0.5, size.y + 0.5, 0.5), middle + Vector3(0, 0, -0.55), frame.darkened(0.3))
	# Fuß und Betriebslämpchen
	poly.block(Vector3(3.0, middle.y - size.y / 2.0 - DESK_Y, 0.5), Vector3(0, (middle.y - size.y / 2.0 + DESK_Y) / 2.0, SCREEN_Z - 0.7), frame.lightened(0.06))
	poly.block(Vector3(6.4, 0.22, 2.0), Vector3(0, DESK_Y + 0.11, SCREEN_Z - 0.6), frame.lightened(0.1))
	poly.block(Vector3(0.3, 0.08, 0.05), Vector3(b.x - 0.5, b.y - BEZEL / 2.0, SCREEN_Z + 0.12), DONE, Vector3.ZERO, true)
	# Notizzettel am Rahmen
	for i in 3:
		var at := Vector3([-9.2, -8.1, 8.6][i], b.y - 0.42, SCREEN_Z + 0.16)
		var paper: Color = [Color(1.0, 0.87, 0.35), Color(1.0, 0.55, 0.65), Color(0.5, 0.9, 0.75)][i]
		var tilt := Vector3(0, 0, [0.1, -0.07, 0.05][i])
		poly.block(Vector3(0.82, 0.82, 0.03), at, paper, tilt)
		for k in 3:
			poly.block(Vector3(0.56 - 0.14 * (k % 2), 0.05, 0.03), at + Vector3(0, 0.2 - k * 0.18, 0.02), paper.darkened(0.55), tilt)
	poly.commit(self)
	# Bildschirmfläche: zu sehen, wenn die Anzeige beim Schlussbild verschwindet
	var glow := LowPoly.new(22)
	var top := Color(0.2, 0.16, 0.42)
	var low := Color(0.32, 0.5, 0.6)
	for i in 12:
		var y := a.y - size.y * i / 12.0
		var deep := y - size.y / 12.0
		glow.quad(Vector3(a.x, y, SCREEN_Z - 0.2), Vector3(b.x, y, SCREEN_Z - 0.2), Vector3(b.x, deep, SCREEN_Z - 0.2),
				Vector3(a.x, deep, SCREEN_Z - 0.2), top.lerp(low, i / 11.0).darkened(0.35), true)
	for i in 5: # Fenster auf dem Schreibtisch
		var at := Vector3([-7.0, -3.2, 0.9, 4.6, 7.8][i], middle.y + [1.4, -0.9, 1.0, -1.2, 1.6][i], SCREEN_Z - 0.12)
		glow.block(Vector3(2.7, 1.8, 0.02), at, Color(0.75, 0.73, 0.68), Vector3.ZERO, true)
		glow.block(Vector3(2.7, 0.3, 0.03), at + Vector3(0, 0.9, 0.01), Color(0.42, 0.28, 0.68), Vector3.ZERO, true)
	glow.commit(self, false)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.4, 1.6)
	light.light_color = Color(0.6, 0.75, 1.0)
	light.light_energy = 1.3
	light.omni_range = 11.0
	add_child(light)


func _room() -> void:
	var poly := LowPoly.new(23)
	for i in 9: # Tischplatte aus Brettern
		var tone := WOOD.darkened(0.05 + 0.1 * (i % 3))
		poly.block(Vector3(44, 0.5, 1.96), Vector3(0, DESK_Y - 0.25, 4.0 - i * 2.0), tone)
	poly.block(Vector3(60, 22, 0.4), Vector3(0, 8, -14.0), Color(0.2, 0.15, 0.33))
	for side: float in [-1.0, 1.0]: # Bücherstapel links und rechts hinter dem Bildschirm
		for i in 5:
			var color: Color = [Color(0.75, 0.3, 0.35), Color(0.3, 0.55, 0.7), Color(0.85, 0.65, 0.3), Color(0.4, 0.6, 0.4), Color(0.55, 0.4, 0.7)][i]
			poly.block(Vector3(3.2 - 0.2 * i, 0.5, 2.2), Vector3(side * (13.4 + 0.12 * (i % 2)), DESK_Y + 0.25 + i * 0.5, -4.5), color.darkened(0.15),
					Vector3(0, side * 0.12 * (i % 3), 0))
	poly.commit(self)


func _keyboard(homes: Array[Vector3]) -> void:
	var width := maxf(12.0, (homes[-1].x - homes[0].x) + 3.4)
	var poly := LowPoly.new(24)
	poly.block(Vector3(width, 0.24, 3.4), Vector3(0, DESK_Y + 0.12, -0.35), PLASTIC)
	poly.block(Vector3(width, 0.3, 1.1), Vector3(0, DESK_Y + 0.2, BACK.z), PLASTIC.lightened(0.04))
	# Freie Tasten: überall, wo kein Spieler steht
	for row: Vector3 in [FRONT, BACK]:
		var x := -width / 2.0 + 0.7
		while x < width / 2.0 - 0.4:
			var free := homes.all(func(home: Vector3) -> bool: return absf(home.z - row.z) > 0.1 or absf(home.x - x) > 0.99)
			if free:
				poly.block(Vector3(0.9, KEY.y - 0.04, KEY.z), Vector3(x, row.y - KEY.y / 2.0 - 0.02, row.z), CAP.darkened(0.12))
			x += 0.25 if not free else 1.0
	poly.commit(self)


func _mug(at: Vector3) -> void:
	var poly := LowPoly.new(25)
	var color := Color(0.95, 0.45, 0.4)
	poly.cone(0.85, 0.95, 1.9, at, color, 14)
	poly.cone(0.84, 0.84, 0.03, at + Vector3.UP * 1.9, Color(0.32, 0.18, 0.12), 14)
	for i in 7: # Henkel
		var angle := -1.2 + 2.4 * i / 6.0
		poly.block(Vector3(0.18, 0.36, 0.2), at + Vector3(-0.85 - cos(angle) * 0.5, 0.95 + sin(angle) * 0.55, 0), color.darkened(0.1), Vector3(0, 0, -angle))
	for side: float in [-0.24, 0.24]: # Gesicht
		poly.rock(Vector3(0.1, 0.13, 0.05), at + Vector3(side, 1.15, 0.9), Color(0.1, 0.06, 0.12), 0.0, 8)
	poly.block(Vector3(0.3, 0.06, 0.05), at + Vector3(0, 0.85, 0.89), Color(0.1, 0.06, 0.12))
	poly.commit(self)
	_steam = CPUParticles3D.new()
	_steam.amount = 10
	_steam.lifetime = 2.6
	_steam.preprocess = 2.6
	_steam.position = at + Vector3.UP * 2.0
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.4
	_steam.direction = Vector3.UP
	_steam.spread = 12.0
	_steam.gravity = Vector3.ZERO
	_steam.initial_velocity_min = 0.35
	_steam.initial_velocity_max = 0.6
	var puff := SphereMesh.new()
	puff.radius = 0.14
	puff.height = 0.28
	puff.radial_segments = 8
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	puff.material = material
	_steam.mesh = puff
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	_steam.color_ramp = ramp
	add_child(_steam)


func _mouse(at: Vector3) -> void:
	var poly := LowPoly.new(26)
	poly.block(Vector3(3.4, 0.05, 3.0), at + Vector3(0, 0.03, 0), Color(0.35, 0.25, 0.55)) # Mauspad
	poly.rock(Vector3(0.85, 0.75, 1.2), at + Vector3(0, 0.25, 0), Color(0.86, 0.85, 0.92), 0.0, 14)
	poly.block(Vector3(0.12, 0.3, 0.4), at + Vector3(0, 0.88, 0.5), PartyTheme.GOLD)
	for i in 6: # Kabel
		poly.block(Vector3(0.1, 0.1, 0.8), at + Vector3(0.1 * sin(i * 1.3), 0.08, -1.3 - i * 0.7), PLASTIC, Vector3(0, 0.25 * cos(i * 1.3), 0))
	poly.commit(self)


func _clutter() -> void:
	var poly := LowPoly.new(27)
	# Bleistift, Radiergummi und Büroklammern zwischen Tastatur und Bildschirm
	poly.block(Vector3(3.6, 0.2, 0.2), Vector3(-5.4, DESK_Y + 0.12, -2.4), Color(0.98, 0.75, 0.25), Vector3(0, 0.12, 0))
	poly.block(Vector3(0.4, 0.21, 0.21), Vector3(-7.35, DESK_Y + 0.12, -2.17), Color(0.95, 0.5, 0.6), Vector3(0, 0.12, 0))
	poly.block(Vector3(1.0, 0.4, 0.6), Vector3(5.2, DESK_Y + 0.2, -2.3), Color(0.92, 0.92, 0.98), Vector3(0, -0.3, 0))
	poly.block(Vector3(0.5, 0.42, 0.62), Vector3(5.55, DESK_Y + 0.2, -2.2), Color(0.35, 0.55, 0.9), Vector3(0, -0.3, 0))
	poly.commit(self)
