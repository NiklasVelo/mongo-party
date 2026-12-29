extends MeshInstance3D
## Leuchtspuren, Mündungsfeuer, Einschläge und die Bänder hinter den Fallschirmen, alles in einem einzigen Netz: Bei Dauerfeuer
## von zwölf Spielern entstehen so keine Hunderte Knoten je Sekunde. Nur Optik; was getroffen wurde, sagt der Server.
##
##   _effects.add_shot(von, nach, "rifle", erster, Effects.Impact.GROUND)
##   _effects.trail(schluessel, stelle, farbe)      # jedes Bild, solange das Band wachsen soll

enum Impact { NONE, GROUND, PLAYER, SHIELD }

const MAX_SHOTS := 140
const FLASH_LIFE := 0.06
const IMPACT_LIFE := 0.34
const TRAIL_LIFE := 1.5
const TRAIL_STEP := 0.08
## Je Waffe: [Lebensdauer der Spur, halbe Breite, Farbe, Größe des Mündungsfeuers]
const LOOKS := {
	"pistol": [0.1, 0.022, Color(1.0, 0.84, 0.45), 0.2], "smg": [0.08, 0.018, Color(1.0, 0.84, 0.45), 0.18],
	"rifle": [0.11, 0.024, Color(1.0, 0.8, 0.38), 0.25], "shotgun": [0.09, 0.016, Color(1.0, 0.7, 0.35), 0.36],
	"sniper": [0.42, 0.034, Color(0.75, 0.9, 1.0), 0.34], "rocket": [0.0, 0.0, Color(1.0, 0.7, 0.3), 0.5],
}
const DUST := Color(0.72, 0.62, 0.48)

var _shots: Array = [] # [von, nach, Alter, Waffe, Mündungsfeuer?, Einschlag, Zufall]
var _trails: Dictionary = {} # Schlüssel -> { "points": [[Stelle, Alter], ...], "color" }
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 500.0
	material_override = preload("res://minigames/battle_royale/br_models.gd").halo_material()


func add_shot(from: Vector3, to: Vector3, kind: String, flash := true, impact := Impact.NONE) -> void:
	if _shots.size() < MAX_SHOTS:
		_shots.append([from, to, 0.0, kind, flash, impact, randf() * TAU])


## Band an dieser Stelle weiterführen (z. B. Kante eines Fallschirms). Hört man auf zu rufen, verblasst es.
func trail(key: Variant, at: Vector3, color: Color) -> void:
	if not _trails.has(key):
		_trails[key] = { "points": [], "color": color }
	var points: Array = _trails[key]["points"]
	if points.is_empty() or points[-1][1] >= TRAIL_STEP:
		points.append([at, 0.0])


func shot_count() -> int:
	return _shots.size()


func _process(delta: float) -> void:
	if _im.get_surface_count() > 0:
		_im.clear_surfaces()
	for shot: Array in _shots:
		shot[2] += delta
	_shots = _shots.filter(func(s: Array) -> bool: return s[2] < maxf(LOOKS[s[3]][0], IMPACT_LIFE if s[5] != Impact.NONE else FLASH_LIFE))
	for key: Variant in _trails.keys():
		var points: Array = _trails[key]["points"]
		for point: Array in points:
			point[1] += delta
		while not points.is_empty() and points[0][1] > TRAIL_LIFE:
			points.pop_front()
		if points.is_empty():
			_trails.erase(key)
	var camera := get_viewport().get_camera_3d()
	if camera == null or (_shots.is_empty() and not _trails.values().any(func(t: Dictionary) -> bool: return t["points"].size() > 1)):
		return
	var eye := camera.global_position
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for shot: Array in _shots:
		_draw_shot(shot, eye)
	for band: Dictionary in _trails.values():
		var points: Array = band["points"]
		for i in points.size() - 1:
			var a: Array = points[i]
			var b: Array = points[i + 1]
			_quad(a[0], b[0], eye, 0.05 + 0.1 * a[1], 0.05 + 0.1 * b[1], Color(band["color"], 0.6 * (1.0 - a[1] / TRAIL_LIFE)),
					Color(band["color"], 0.6 * (1.0 - b[1] / TRAIL_LIFE)))
	_im.surface_end()


func _draw_shot(shot: Array, eye: Vector3) -> void:
	var from: Vector3 = shot[0]
	var to: Vector3 = shot[1]
	var age: float = shot[2]
	var look: Array = LOOKS[shot[3]]
	var way := to - from
	if look[0] > 0.0 and age < look[0] and way.length() > 0.5:
		var t: float = age / look[0]
		var color: Color = look[2] * 2.3
		# Der Kopf rast voraus, der Schweif verblasst; bei der Sniper bleibt ein Streifen in der Luft
		var tail := from + way * (0.0 if shot[3] == "sniper" else clampf(t * 0.8, 0.0, 0.85))
		_quad(tail, to, eye, look[1] * (0.35 if shot[3] != "sniper" else 1.0), look[1], Color(color, 0.12 * (1.0 - t)), Color(color, 0.95 * (1.0 - t)))
	if shot[4] and age < FLASH_LIFE:
		_flash(from, way.normalized(), eye, look[3], shot[6])
	if shot[5] != Impact.NONE and age < IMPACT_LIFE:
		_impact(to, way.normalized(), eye, age / IMPACT_LIFE, shot[5], shot[6])


## Stern aus Zacken quer zur Kamera und eine Zunge nach vorn.
func _flash(at: Vector3, way: Vector3, eye: Vector3, size: float, turn: float) -> void:
	var look := (eye - at).normalized()
	var x := look.cross(Vector3.UP).normalized()
	var y := x.cross(look)
	var hot := Color(2.6, 2.2, 1.3, 0.95)
	var edge := Color(2.4, 1.1, 0.25, 0.0)
	for i in 6:
		var a := turn + TAU * i / 6.0
		var tip := at + (x * cos(a) + y * sin(a)) * size * (1.0 if i % 2 == 0 else 0.6)
		var side := (x * cos(a + 1.57) + y * sin(a + 1.57)) * size * 0.16
		_tri(at - side, at + side, tip, hot, hot, edge)
	_quad(at, at + way * size * 2.2, eye, size * 0.22, 0.01, hot, edge)


## Boden und Wand: Staub und ein paar Funken. Spieler: heller Stern, am Schild blau.
func _impact(at: Vector3, way: Vector3, eye: Vector3, t: float, kind: Impact, turn: float) -> void:
	var look := (eye - at).normalized()
	var x := look.cross(Vector3.UP).normalized()
	var y := x.cross(look)
	var far := clampf(eye.distance_to(at) / 22.0, 1.0, 2.2) # auch weit weg noch zu sehen
	if kind == Impact.GROUND:
		var spot := at - way * 0.08 + Vector3.UP * t * 0.35
		var size := (0.1 + 0.26 * sqrt(t)) * far
		var tone := Color(DUST, 0.62 * (1.0 - t))
		for i in 7:
			var a := turn + TAU * i / 7.0
			var b := turn + TAU * (i + 1) / 7.0
			_tri(spot, spot + (x * cos(a) + y * sin(a)) * size, spot + (x * cos(b) + y * sin(b)) * size, tone, Color(tone, 0.0), Color(tone, 0.0))
	var tone := { Impact.GROUND: Color(2.2, 1.5, 0.7), Impact.PLAYER: Color(2.4, 2.1, 1.9), Impact.SHIELD: Color(0.7, 1.5, 2.6) }[kind] as Color
	var count := 4 if kind == Impact.GROUND else 8
	var reach := (0.4 if kind == Impact.GROUND else 0.62) * far
	for i in count:
		var a := turn * 1.7 + TAU * i / count + sin(turn * 3.0 + i * 2.0) * 0.4
		var dir := (x * cos(a) + y * sin(a) - way * 0.4).normalized()
		var tip := at + dir * reach * (0.25 + 0.75 * sqrt(t)) + Vector3.DOWN * t * t * 0.3
		_quad(at + dir * reach * t * 0.7, tip, eye, 0.012 * far, 0.03 * far * (1.0 - t), Color(tone, 0.0), Color(tone, 1.0 - t))
	if kind != Impact.GROUND:
		for i in 14: # Ring, der aufspringt
			var a := TAU * i / 14.0
			var b := TAU * (i + 1) / 14.0
			var r := (0.12 + 0.34 * sqrt(t)) * far
			var inner := r * 0.8
			var da := x * cos(a) + y * sin(a)
			var db := x * cos(b) + y * sin(b)
			var c := Color(tone, 0.85 * (1.0 - t))
			_tri(at + da * inner, at + da * r, at + db * r, c, c, c)
			_tri(at + da * inner, at + db * r, at + db * inner, c, c, c)


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_im.surface_set_color(ca)
	_im.surface_add_vertex(a)
	_im.surface_set_color(cb)
	_im.surface_add_vertex(b)
	_im.surface_set_color(cc)
	_im.surface_add_vertex(c)


## Streifen von a nach b, zur Kamera gedreht, an beiden Enden eigene halbe Breite und Farbe.
func _quad(a: Vector3, b: Vector3, eye: Vector3, half_a: float, half_b: float, ca: Color, cb: Color) -> void:
	var side := (b - a).cross(eye - a).normalized()
	_tri(a - side * half_a, a + side * half_a, b + side * half_b, ca, ca, cb)
	_tri(a - side * half_a, b + side * half_b, b - side * half_b, ca, cb, cb)
