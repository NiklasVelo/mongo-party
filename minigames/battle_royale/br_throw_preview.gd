extends MeshInstance3D
## Flugbahn der Granate vor dem Wurf: gestrichelter Bogen und ein Ring am ersten Aufprall. Nur Optik und nur auf dem
## Rechner des Werfers; die Punkte rechnet br_combat.gd (throw_path) mit derselben Formel wie den echten Wurf.

const COLOR := Color(1.0, 0.82, 0.2, 0.95)
const EDGE := Color(0.05, 0.04, 0.02, 0.6)
## Strich und Lücke in Metern.
const DASH := 0.7
const GAP := 0.35
## So weit vor der Hand beginnt der Bogen, sonst verdeckt er die eigene Figur.
const SKIP := 0.6
## Halbe Breite je Meter Abstand zur Kamera: So bleibt der Bogen auch weit weg gleich gut zu sehen.
const WIDTH := 0.0036
const RING := 0.45
const RING_PARTS := 28

var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 100.0
	var mat := StandardMaterial3D.new() # dieselbe Shader-Variante wie die Leuchtspuren (br_tracers.gd)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat
	visible = false


## path: Ergebnis von br_combat.gd, throw_path().
func show_path(path: Dictionary, eye: Vector3) -> void:
	var points: PackedVector3Array = path["points"]
	visible = points.size() > 1
	_im.clear_surfaces()
	if not visible:
		return
	var dashes := _dashes(points)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for border: bool in [true, false]: # erst der dunkle Rand, dann die Farbe darüber
		for i in range(0, dashes.size(), 2):
			_quad(dashes[i], dashes[i + 1], eye, border)
		_ring(points[-1], path["normal"], eye, border)
	_im.surface_end()


## Bahn in Striche zerlegen, unabhängig von der Länge der Schritte. Liefert Anfang und Ende abwechselnd.
func _dashes(points: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	var along := 0.0 # Weg bis zum Anfang dieses Schritts
	for i in points.size() - 1:
		var length := points[i].distance_to(points[i + 1])
		var at := maxf(0.0, SKIP - along)
		while at < length - 0.001:
			var phase := fmod(along + at - SKIP + 0.0001, DASH + GAP)
			var drawn := phase < DASH
			var end := minf(length, at + (DASH if drawn else DASH + GAP) - phase + 0.0002)
			if drawn:
				result.append(points[i].lerp(points[i + 1], at / length))
				result.append(points[i].lerp(points[i + 1], end / length))
			at = end
		along += length
	return result


func _quad(a: Vector3, b: Vector3, eye: Vector3, border: bool) -> void:
	var side := (b - a).cross(eye - a).normalized() * eye.distance_to(a) * WIDTH * (1.8 if border else 1.0)
	_im.surface_set_color(EDGE if border else COLOR)
	for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
		_im.surface_add_vertex(v)


## Ring mit Punkt in der Mitte, flach auf der getroffenen Fläche (in der Luft: waagrecht).
func _ring(at: Vector3, normal: Vector3, eye: Vector3, border: bool) -> void:
	var x := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP).normalized()
	var y := normal.cross(x)
	var far := eye.distance_to(at)
	var radius := maxf(RING, far * 0.022)
	var half := radius * 0.13
	var grow := far * WIDTH * 0.8 if border else 0.0
	_im.surface_set_color(EDGE if border else COLOR)
	for i in RING_PARTS:
		var a := x * cos(TAU * i / RING_PARTS) + y * sin(TAU * i / RING_PARTS)
		var b := x * cos(TAU * (i + 1) / RING_PARTS) + y * sin(TAU * (i + 1) / RING_PARTS)
		var inner := radius - half - grow
		var outer := radius + half + grow
		var dot := radius * 0.25 + grow
		for v: Vector3 in [a * inner, a * outer, b * outer, a * inner, b * outer, b * inner, Vector3.ZERO, a * dot, b * dot]:
			_im.surface_add_vertex(at + v)
