extends Node3D
## Kulisse der Mongo-Mechs: Kampfplatz auf einem Schrottplatz im Abendlicht. Hinter der Mauer liegt der Titan, der erste Mech
## von allen, halb im Schrott versunken; er schaut zu, seine Augen flammen bei jedem Abschuss auf. Dazu ein Magnetkran, der
## Autowracks trägt, ein Schredder mit Förderband, ein Schmelzofen, Tribünen auf Containern, Fackeln und Scheinwerfer.
## dress() kleidet Mauern und Deckungen ein (ihre Kollision baut mongo_mechs.gd). Nur Optik, feste Saat, auf dem
## dedizierten Server ohne Wirkung.
##
##   build(halbe Kantenlänge)   einmal in setup(), danach dress([[Art, Mitte, Größe, Nummer], …])
##   hit(Stärke)                irgendwo saß ein Treffer        set_tension(0..1)   Stimmung aus dem Spielstand
##   cheer(Stelle)              Abschuss an dieser Stelle       finish(Stelle)      Schluss: alles brennt, der Titan hebt den Daumen

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Beam := preload("res://minigames/shared/light_cone.gdshader")
const FloorShader := preload("res://minigames/mongo_mechs/schrottplatz_boden.gdshader")

const CREAM := Color(0.93, 0.87, 0.75)
const RUST := Color(0.56, 0.34, 0.24)
const RUST_LIGHT := Color(0.72, 0.47, 0.3)
const STEEL := Color(0.46, 0.46, 0.52)
const DARK := Color(0.2, 0.19, 0.24)
const RUBBER := Color(0.17, 0.16, 0.2)
const YELLOW := Color(0.92, 0.69, 0.25)
const TITAN := Color(0.36, 0.53, 0.52)
const GLASS := Color(0.24, 0.3, 0.38)
## Lack der Wracks und Container: gedämpft, damit die Mechs in Spielerfarbe davor auffallen
const PAINTS: Array[Color] = [Color(0.7, 0.33, 0.27), Color(0.32, 0.5, 0.58), Color(0.5, 0.58, 0.42), Color(0.84, 0.64, 0.33),
		Color(0.87, 0.8, 0.68), Color(0.52, 0.42, 0.57)]
const LAMP := Color(1.0, 0.82, 0.5)
const WALL_HEIGHT := 4.0
const FIRE_LIGHTS := 4
const LOAD_REST := 9.0 # so tief hängt der Magnet unter dem Ausleger

var _half := 21.0
var _time := 0.0
var _heat := 0.0 # Aufregung nach einem Abschuss, klingt ab
var _simmer := 0.0 # kleine Aufregung durch Treffer
var _party := false
var _focus := Vector3.ZERO # dorthin schauen Titan und Scheinwerfer
var _focus_left := 0.0
var _crowds: Array[Crowd] = []
## Was an der Mauer und dicht dahinter steht, je Seite (+z, +x, -z, -x wie in mongo_mechs.gd). Steht die Kamera hinter ihrem
## Mech außerhalb der Mauer, verschwindet diese Seite: Sonst schaute man durch Publikum, Titan oder Schrott.
var _sides: Array[Node3D] = []
var _fx: Node3D
var _floor: ShaderMaterial
var _head: Node3D
var _arm: Node3D
var _arm_lift := 0.0
var _eyes: StandardMaterial3D
var _core: StandardMaterial3D
var _flames: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _beams: Array[Node3D] = []
var _jib: Node3D
var _rope: Node3D
var _magnet: Node3D
var _load: Node3D
var _load_tween: Tween
var _drums: Array[Node3D] = []
var _cubes: Array[Node3D] = []
var _belt := [Vector3.ZERO, Vector3.ZERO]


func build(half: float) -> void:
	_half = half
	if NetworkManager.is_dedicated_server():
		set_process(false)
		return
	_fx = Fx.of(get_parent())
	for i in 4:
		var side := Node3D.new()
		side.name = "Seite%d" % i
		add_child(side)
		_sides.append(side)
	_build_floor()
	_build_stands()
	_build_titan()
	_build_crane()
	_build_shredder()
	_build_smelter()
	_build_masts()
	_build_torches()
	_build_heaps()
	_build_horizon()
	_build_haze()


## Mauern und Deckungen einkleiden: [Art, Mitte, Größe, laufende Nummer].
func dress(props: Array) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(12)
	var shade := LowPoly.new(13) # grobe Kästen werfen die Schatten, die vielen kleinen Teile nicht
	for prop: Array in props:
		var center: Vector3 = prop[1]
		var size: Vector3 = prop[2]
		var number: int = prop[3]
		shade.block(size - Vector3.ONE * 0.24, center, DARK)
		match prop[0]:
			&"wall": # jede Seite für sich, damit die Rückseiten wegfallen
				var side := LowPoly.new(40 + number)
				_wall(side, center, size)
				side.commit(_sides[number], false)
			&"middle":
				_press_block(poly, center, size)
			&"container":
				_container(poly, center, size, PAINTS[number % 4])
			&"tires":
				_tires(poly, center, size)
			&"pillar":
				_pillar(poly, center, size)
			&"cage":
				_cage(poly, center, size)
			&"generator":
				_generator(poly, center, size)
	poly.commit(self, false)
	shade.commit(self).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


# --- Reaktionen ----------------------------------------------------------------------------------

func hit(strength := 1.0) -> void:
	_simmer = minf(1.0, _simmer + 0.14 * strength)


func cheer(at: Vector3) -> void:
	if _crowds.is_empty():
		return
	_heat = 1.0
	_focus = at
	_focus_left = 3.2
	for crowd in _crowds:
		crowd.cheer(2.6)
	_drop_load()


func finish(at: Vector3) -> void:
	if _crowds.is_empty():
		return
	_party = true
	_heat = 1.0
	_focus = at
	_focus_left = 60.0
	for crowd in _crowds:
		crowd.cheer(12.0)


## Dort steht der Titan (für die Kamera des Schlussbilds).
func titan_spot() -> Vector3:
	return _head.get_parent_node_3d().global_position if _head else Vector3(0, 0, -_half - 14.0)


## 0 = gerade angefangen, 1 = Endkampf.
func set_tension(share: float) -> void:
	for crowd in _crowds:
		crowd.set_mood(clampf(0.15 + share * 0.45 + _simmer * 0.35, 0.0, 1.0))


func _process(delta: float) -> void:
	_time += delta
	_clear_view()
	_simmer = maxf(0.0, _simmer - delta * 0.25)
	_heat = maxf(1.0 if _party else 0.0, _heat - delta * 0.42)
	_focus_left = maxf(0.0, _focus_left - delta)
	var soft := 1.0 - exp(-3.0 * delta)
	_floor.set_shader_parameter(&"heat", _heat * (0.75 + 0.25 * sin(_time * 7.0)))
	# Titan: schaut langsam hin und her, bei einem Abschuss dorthin
	var yaw := sin(_time * 0.23) * 0.5
	var pitch := 0.16 + sin(_time * 0.31) * 0.04
	if _focus_left > 0.0:
		var to := _head.get_parent_node_3d().to_local(_focus) - _head.position
		yaw = clampf(atan2(to.x, to.z), -0.75, 0.75)
		pitch = 0.3
	_head.rotation.y = lerpf(_head.rotation.y, yaw, soft)
	_head.rotation.x = lerpf(_head.rotation.x, pitch, soft)
	var glow := 1.5 + 0.35 * sin(_time * 1.3) + _heat * 2.6 + _simmer * 0.6
	_eyes.albedo_color = Color(1.0, 0.62, 0.2) * glow
	_core.albedo_color = Color(1.0, 0.42, 0.14) * (0.75 + 0.25 * sin(_time * 1.3) + _heat * 1.9)
	_arm_lift = lerpf(_arm_lift, 1.0 if _party else 0.0, 1.0 - exp(-2.2 * delta))
	_arm.rotation.z = lerpf(0.2, 2.75 + 0.07 * sin(_time * 4.0), _arm_lift)
	# Fackeln
	for i in _flames.size():
		var flicker := 0.5 + 0.5 * sin(_time * (9.0 + i * 1.3) + i * 2.1)
		var size := 0.45 + _simmer * 0.35 + _heat * 1.7 + flicker * (0.14 + _heat * 0.35)
		_flames[i].scale = Vector3(0.7 + size * 0.35, size, 0.7 + size * 0.35)
		_flames[i].rotation.y = _time * 1.7 + i
	for i in _lights.size():
		_lights[i].light_energy = _heat * (2.6 + sin(_time * 17.0 + i * 2.0) * 0.5)
		_lights[i].visible = _heat > 0.02
	# Scheinwerfer: wandern über den Platz, bei einem Abschuss alle dorthin
	for i in _beams.size():
		var goal := Vector3(sin(_time * 0.27 + i * 2.1) * _half * 0.55, 0, cos(_time * 0.21 + i * 1.4) * _half * 0.55)
		if _focus_left > 0.0:
			goal = _focus * Vector3(1, 0, 1)
		var now: Vector3 = _beams[i].get_meta(&"goal", goal)
		now = now.lerp(goal, soft)
		_beams[i].set_meta(&"goal", now)
		_beams[i].look_at(now, Vector3.UP)
	# Kran, Schredder, Förderband
	_jib.rotation.y = 0.35 + sin(_time * 0.17) * 0.62
	var hang := -_magnet.position.y
	_rope.scale.y = hang
	_magnet.rotation = Vector3(sin(_time * 0.9) * 0.05, _time * 0.12, sin(_time * 0.7) * 0.06)
	for i in _drums.size():
		_drums[i].rotate_object_local(Vector3.UP, delta * (1.6 if i == 0 else -1.6))
	for i in _cubes.size():
		var t := fposmod(_time * 0.055 + float(i) / _cubes.size(), 1.0)
		var from: Vector3 = _belt[0]
		var to: Vector3 = _belt[1]
		_cubes[i].position = from.lerp(to, minf(t / 0.92, 1.0)) - Vector3(0, maxf(0.0, t - 0.92) * 45.0, 0)


## Blendet die Seite aus, über deren Mauer die Kamera gerade steht.
func _clear_view() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := camera.global_position
	for i in 4:
		var beyond: float = [at.z, at.x, -at.z, -at.x][i] - _half
		var limit := -0.2 if _sides[i].visible else -0.7 # kein Flackern auf der Grenze
		_sides[i].visible = beyond < limit


## Der Magnet lässt sein Wrack fallen und holt sich ein neues.
func _drop_load() -> void:
	if _load_tween and _load_tween.is_valid():
		return
	_load_tween = create_tween()
	_load.top_level = true # fällt gerade, der Kran dreht weiter
	var from := _load.global_position
	_load_tween.tween_property(_load, "global_position:y", 3.0, 0.85).from(from.y).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_load_tween.tween_callback(func() -> void:
		_fx.dust(_load.global_position, 3.2, Color(0.74, 0.6, 0.48))
		_load.hide())
	_load_tween.tween_property(_magnet, "position:y", -19.0, 1.8).set_trans(Tween.TRANS_SINE)
	_load_tween.tween_callback(func() -> void:
		_load.top_level = false
		_load.transform = Transform3D(Basis.IDENTITY, Vector3(0, -1.5, 0))
		_load.show())
	_load_tween.tween_interval(0.3)
	_load_tween.tween_property(_magnet, "position:y", -LOAD_REST, 2.6).set_trans(Tween.TRANS_SINE)


# --- Deckungen -----------------------------------------------------------------------------------

## Mauer aus verschweißten Blechen, Motorhauben und Reifen, oben ein Warnband mit Lampen.
func _wall(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	var along_x := size.x > size.z
	var length := maxf(size.x, size.z)
	var inward := -signf(center.z) if along_x else -signf(center.x)
	# Rahmen: x läuft an der Mauer entlang, +z zeigt in die Arena
	var turn := (0.0 if inward > 0.0 else PI) if along_x else inward * PI / 2.0
	var frame := Transform3D(Basis(Vector3.UP, turn), center * Vector3(1, 0, 1))
	poly.box(size, Transform3D(Basis.IDENTITY, center), DARK.lightened(0.08))
	var rng := poly.rng
	var count := roundi((length - 2.0) / 3.5)
	var wide := (length - 2.0) / count
	for i in count:
		var x := -length / 2.0 + 1.0 + (i + 0.5) * wide
		var tone: Color = [RUST, STEEL, RUST_LIGHT, STEEL.darkened(0.12), RUST.darkened(0.1)][rng.randi() % 5]
		poly.box(Vector3(wide - 0.12, 3.15, 0.1), frame * Transform3D(Basis.IDENTITY, Vector3(x, 1.65, 0.5)), tone)
		var kind := rng.randi() % 5
		if kind <= 1: # Wellblech
			for k in 6:
				poly.box(Vector3(0.16, 3.05, 0.1), frame * Transform3D(Basis.IDENTITY, Vector3(x - wide * 0.4 + k * wide * 0.16, 1.65, 0.56)), tone.lightened(0.09))
		elif kind == 2: # aufgeschweißte Motorhaube
			var hood := PAINTS[rng.randi() % PAINTS.size()]
			var tilt := Basis(Vector3.BACK, rng.randf_range(-0.2, 0.2))
			poly.box(Vector3(2.0, 1.7, 0.12), frame * Transform3D(tilt, Vector3(x, 1.9, 0.58)), hood)
			poly.box(Vector3(1.3, 1.1, 0.06), frame * Transform3D(tilt, Vector3(x, 1.95, 0.65)), hood.lightened(0.1))
		elif kind == 3: # Gitter mit Glut dahinter
			poly.box(Vector3(2.2, 1.2, 0.08), frame * Transform3D(Basis.IDENTITY, Vector3(x, 2.2, 0.55)), DARK)
			for k in 7:
				poly.box(Vector3(0.1, 1.2, 0.08), frame * Transform3D(Basis.IDENTITY, Vector3(x - 0.96 + k * 0.32, 2.2, 0.62)), STEEL.lightened(0.1))
			poly.box(Vector3(2.0, 0.12, 0.03), frame * Transform3D(Basis.IDENTITY, Vector3(x, 1.75, 0.6)), Color(1.0, 0.45, 0.15), true)
		else: # Flicken
			for k in 3:
				poly.box(Vector3(rng.randf_range(0.5, 1.2), rng.randf_range(0.4, 0.9), 0.06), frame * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.3, 0.3)),
						Vector3(x + rng.randf_range(-1.0, 1.0), rng.randf_range(0.7, 2.7), 0.57)), RUST_LIGHT.lerp(CREAM, rng.randf() * 0.5))
		# Pfosten zwischen den Feldern, darauf eine Lampe
		var post := frame * Transform3D(Basis.IDENTITY, Vector3(x - wide / 2.0, 0, 0.52))
		poly.box(Vector3(0.34, 3.9, 0.24), post.translated_local(Vector3(0, 1.95, 0)), STEEL.darkened(0.25))
		if i % 2 == 0:
			poly.box(Vector3(0.24, 0.22, 0.24), post.translated_local(Vector3(0, 4.12, -0.3)), LAMP, true)
			poly.box(Vector3(0.36, 0.08, 0.36), post.translated_local(Vector3(0, 4.27, -0.3)), DARK)
		if rng.randf() < 0.4: # Reifen am Fuß
			for k in 2 + rng.randi() % 2:
				_tube(poly, frame * Transform3D(Basis(Vector3.RIGHT, PI / 2.0 - 0.14), Vector3(x + k * 0.8 - 0.8, 0.42, 0.46)), 0.42, 0.24, RUBBER.lightened(0.05 * k), 9)
	# Warnband aus schrägen Streifen
	var stripes := int(length / 0.9)
	for i in stripes:
		var x0 := -length / 2.0 + i * length / stripes
		var x1 := x0 + length / stripes
		var z := 0.62
		poly.quad(frame * Vector3(x0 - 0.2, 3.35, z), frame * Vector3(x0 + 0.2, 3.85, z), frame * Vector3(x1 + 0.2, 3.85, z), frame * Vector3(x1 - 0.2, 3.35, z),
				YELLOW if i % 2 == 0 else DARK)
	poly.box(Vector3(length, 0.16, 1.3), frame * Transform3D(Basis.IDENTITY, Vector3(0, 3.96, 0.02)), STEEL.lightened(0.05))


## Gepresster Schrottwürfel: Klotz mit eingedrückten Blechen in vielen Farben und Drahtbändern.
func _bale(poly: LowPoly, at: Transform3D, size: Vector3, color := Color.TRANSPARENT) -> void:
	var rng := poly.rng
	var base := color if color.a > 0.5 else PAINTS[rng.randi() % PAINTS.size()]
	poly.box(size * 0.96, at, base.darkened(0.22))
	var h := size / 2.0
	for face in 5: # vier Seiten und oben
		var turn := Basis(Vector3.UP, face * PI / 2.0) if face < 4 else Basis(Vector3.RIGHT, -PI / 2.0)
		var wide := (size.x if face % 2 == 0 else size.z)
		var tall := size.y if face < 4 else size.z
		var out := (h.z if face % 2 == 0 else h.x) if face < 4 else h.y
		for k in 5:
			var tone := base if k < 2 else PAINTS[rng.randi() % PAINTS.size()].lerp(STEEL, 0.3)
			var part := Vector3(wide * rng.randf_range(0.25, 0.55), tall * rng.randf_range(0.16, 0.34), 0.07)
			var spot := Vector3(rng.randf_range(-0.5, 0.5) * (wide - part.x), rng.randf_range(-0.5, 0.5) * (tall - part.y), out - 0.03 + 0.012 * k)
			poly.box(part, at * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.22, 0.22)), spot), tone.darkened(rng.randf() * 0.2))
	for x: float in [-0.27, 0.27]:
		poly.box(Vector3(0.05, size.y + 0.02, size.z + 0.03), at.translated_local(Vector3(x * size.x, 0, 0)), DARK)


## Der Block in der Mitte: acht Schrottwürfel in einem Stahlrahmen, oben die Warnleuchte.
func _press_block(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	var foot := center - Vector3(0, size.y / 2.0, 0)
	for i in 8:
		var at := foot + Vector3((i % 2 - 0.5) * size.x * 0.49, size.y * (0.24 + 0.47 * (i / 4)), ((i / 2) % 2 - 0.5) * size.z * 0.49)
		_bale(poly, Transform3D(Basis.IDENTITY, at), Vector3(size.x * 0.47, size.y * 0.45, size.z * 0.47))
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			poly.block(Vector3(0.24, size.y, 0.24), center + Vector3(x * (size.x - 0.2), 0, z * (size.z - 0.2)), YELLOW.darkened(0.06))
	for y: float in [0.04, 0.96]:
		for i in 4:
			var turn := Basis(Vector3.UP, i * PI / 2.0)
			poly.box(Vector3(size.x, 0.2, 0.2), Transform3D(turn, foot + turn * Vector3(0, y * size.y, size.z / 2.0 - 0.08)), YELLOW.darkened(0.06))
	var top := foot + Vector3(0, size.y, 0)
	poly.cone(0.5, 0.4, 0.3, top, DARK, 8)
	poly.block(Vector3(0.42, 0.42, 0.42), top + Vector3(0, 0.5, 0), Color(1.0, 0.5, 0.16), Vector3(0, 0.6, 0), true)
	poly.cone(0.36, 0.2, 0.12, top + Vector3(0, 0.71, 0), DARK, 8)


## Seecontainer: Sicken, Eckpfosten, Türen mit Gestänge an einem Ende.
func _container(poly: LowPoly, center: Vector3, size: Vector3, color: Color) -> void:
	var long_x := size.x >= size.z
	var turn := Basis.IDENTITY if long_x else Basis(Vector3.UP, PI / 2.0)
	var s := size if long_x else Vector3(size.z, size.y, size.x)
	var at := Transform3D(turn, center)
	poly.box(s - Vector3(0.12, 0.06, 0.12), at, color.darkened(0.1))
	var count := int(s.x / 0.34)
	for i in count:
		var x := -s.x / 2.0 + 0.2 + (i + 0.5) * (s.x - 0.4) / count
		poly.box(Vector3(0.15, s.y - 0.4, s.z), at.translated_local(Vector3(x, 0, 0)), color.lightened(0.05 if i % 2 == 0 else 0.0))
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			poly.box(Vector3(0.2, s.y, 0.2), at.translated_local(Vector3(x * (s.x - 0.16), 0, z * (s.z - 0.16))), color.darkened(0.28))
	for y: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			poly.box(Vector3(s.x, 0.2, 0.18), at.translated_local(Vector3(0, y * (s.y - 0.18), z * (s.z - 0.12))), color.darkened(0.28))
	for z: float in [-0.25, 0.25]:
		poly.box(Vector3(0.05, s.y - 0.5, s.z * 0.44), at.translated_local(Vector3(s.x / 2.0 - 0.01, 0, z * s.z)), color.lightened(0.1))
		poly.box(Vector3(0.06, s.y - 0.5, 0.06), at.translated_local(Vector3(s.x / 2.0 + 0.03, 0, z * s.z * 0.5)), CREAM.darkened(0.2))
	# Aufschrift ohne Worte: heller Streifen mit Rauten
	for z: float in [-1.0, 1.0]:
		for k in 3:
			poly.box(Vector3(0.4, 0.4, 0.04), at * Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(-0.8 + k * 0.8, 0.35, z * (s.z / 2.0 + 0.01))), CREAM.darkened(0.08))
	if poly.rng.randf() < 0.7: # etwas liegt oben drauf
		_tube(poly, at.translated_local(Vector3(poly.rng.randf_range(-1.0, 1.0), s.y / 2.0, 0)), 0.55, 0.28, RUBBER, 10)


## Reifenstapel mit einem bemalten Reifen.
func _tires(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	const COUNT := 7
	var tall := size.y / COUNT
	var painted := poly.rng.randi_range(2, 5)
	for i in COUNT:
		var shift := Vector3(poly.rng.randf_range(-0.05, 0.05), (i + 0.5) * tall - size.y / 2.0, poly.rng.randf_range(-0.05, 0.05))
		var tone := CREAM.darkened(0.05) if i == painted else PAINTS[0] if i == painted - 1 else RUBBER.lightened(0.05 * (i % 2))
		_tube(poly, Transform3D(Basis(Vector3.UP, i * 0.4), center + shift - Vector3(0, tall / 2.0, 0)), size.x * 0.57, tall * 0.94, tone, 12)


## Reifen oder Rohrstück: Achse ist y, steht auf at. Abgeschrägte Kanten und ein Loch in der Mitte.
func _tube(poly: LowPoly, at: Transform3D, radius: float, height: float, color: Color, sides := 10) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var p := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		var up := Vector3(0, height, 0)
		var rim := radius * 0.86
		var hole := radius * 0.5
		var bevel := Vector3(0, height * 0.22, 0)
		var shade := color.darkened(0.07 * (i % 2))
		poly.quad(at * (p * radius + bevel), at * (q * radius + bevel), at * (q * radius + up - bevel), at * (p * radius + up - bevel), shade)
		poly.quad(at * (p * radius + up - bevel), at * (q * radius + up - bevel), at * (q * rim + up), at * (p * rim + up), shade.lightened(0.06))
		poly.quad(at * (p * rim), at * (q * rim), at * (q * radius + bevel), at * (p * radius + bevel), shade.darkened(0.15))
		poly.quad(at * (p * rim + up), at * (q * rim + up), at * (q * hole + up), at * (p * hole + up), shade.lightened(0.03))
		poly.quad(at * (q * rim), at * (p * rim), at * (p * hole), at * (q * hole), shade.darkened(0.1))
		poly.tri(at * (p * hole + up * 0.8), at * (q * hole + up * 0.8), at * (up * 0.8), DARK.darkened(0.35))
		poly.tri(at * (q * hole + up * 0.2), at * (p * hole + up * 0.2), at * (up * 0.2), DARK.darkened(0.35))


## Säule aus drei Schrottwürfeln zwischen Stahlträgern.
func _pillar(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	for i in 3:
		_bale(poly, Transform3D(Basis(Vector3.UP, poly.rng.randf_range(-0.05, 0.05)), center + Vector3(0, (i - 1) * size.y / 3.0, 0)),
				Vector3(size.x * 0.9, size.y / 3.0 - 0.03, size.z * 0.9))
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			poly.block(Vector3(0.18, size.y, 0.18), center + Vector3(x * (size.x - 0.1), 0, z * (size.z - 0.1)), STEEL)
	poly.block(Vector3(size.x + 0.04, 0.16, size.z + 0.04), center + Vector3(0, size.y / 2.0 - 0.08, 0), STEEL.lightened(0.08))
	poly.block(Vector3(0.3, 0.26, 0.3), center + Vector3(0, size.y / 2.0 + 0.13, 0), LAMP, Vector3.ZERO, true)


## Gitterbox voller Schrott.
func _cage(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	var foot := center - Vector3(0, size.y / 2.0, 0)
	poly.block(Vector3(size.x * 0.94, size.y * 0.86, size.z * 0.94), foot + Vector3(0, size.y * 0.45, 0), RUST.darkened(0.35))
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2.0)
		var side := Transform3D(turn, foot)
		for k in 9: # Schrott hinter den Stäben
			var tone := PAINTS[poly.rng.randi() % PAINTS.size()].darkened(0.12)
			poly.box(Vector3(poly.rng.randf_range(0.4, 0.9), poly.rng.randf_range(0.25, 0.6), 0.1), side * Transform3D(Basis(Vector3.BACK, poly.rng.randf_range(-0.7, 0.7)),
					Vector3(poly.rng.randf_range(-0.75, 0.75), 0.4 + k * 0.25, size.z * 0.455)), tone)
		for x in 7:
			poly.box(Vector3(0.07, size.y - 0.1, 0.07), side.translated_local(Vector3((x - 3) * size.x * 0.155, size.y / 2.0, size.z / 2.0 - 0.03)), STEEL.lightened(0.06))
		for y in 4:
			poly.box(Vector3(size.x, 0.09, 0.09), side.translated_local(Vector3(0, 0.08 + y * (size.y - 0.16) / 3.0, size.z / 2.0 - 0.03)), YELLOW.darkened(0.1))
	for i in 7:
		_junk(poly, foot + Vector3(poly.rng.randf_range(-0.8, 0.8), size.y * 0.93, poly.rng.randf_range(-0.8, 0.8)), 0.5)


## Stromkasten mit Lüftern, Warnstreifen und Leuchte.
func _generator(poly: LowPoly, center: Vector3, size: Vector3) -> void:
	var foot := center - Vector3(0, size.y / 2.0, 0)
	poly.block(size * Vector3(0.96, 0.92, 0.96), foot + Vector3(0, size.y * 0.46, 0), YELLOW.darkened(0.12))
	poly.block(Vector3(size.x, 0.35, size.z), foot + Vector3(0, 0.175, 0), DARK)
	poly.block(Vector3(size.x, 0.16, size.z), foot + Vector3(0, size.y - 0.2, 0), DARK)
	for i in 4:
		var side := Transform3D(Basis(Vector3.UP, i * PI / 2.0), foot)
		for k in 5:
			poly.box(Vector3(1.3, 0.09, 0.08), side.translated_local(Vector3(0, 1.5 + k * 0.2, size.z / 2.0)), DARK)
		for k in 6:
			var x0 := -0.9 + k * 0.3
			var z := size.z / 2.0 + 0.005
			poly.quad(side * Vector3(x0, 0.6, z), side * Vector3(x0 + 0.2, 1.0, z), side * Vector3(x0 + 0.35, 1.0, z), side * Vector3(x0 + 0.15, 0.6, z), DARK)
	poly.block(Vector3(0.5, 0.18, 0.5), foot + Vector3(0.4, size.y - 0.05, 0.4), LAMP, Vector3.ZERO, true)
	poly.cone(0.14, 0.12, 0.6, foot + Vector3(-0.5, size.y - 0.15, -0.5), DARK, 7)


# --- Schrott -------------------------------------------------------------------------------------

## Autowrack, 4,2 m lang (entlang x), steht auf at.
func _car(poly: LowPoly, at: Transform3D, color: Color) -> void:
	var rng := poly.rng
	var flat := rng.randf_range(0.6, 1.0) # Dach eingedrückt
	var put := func(size: Vector3, pos: Vector3, tone: Color) -> void: poly.box(size, at.translated_local(pos), tone)
	put.call(Vector3(4.2, 0.62, 1.75), Vector3(0, 0.62, 0), color)
	put.call(Vector3(4.3, 0.2, 1.8), Vector3(0, 0.36, 0), color.darkened(0.35))
	put.call(Vector3(2.1, 0.62 * flat, 1.55), Vector3(-0.2, 0.93 + 0.31 * flat, 0), GLASS)
	put.call(Vector3(1.8, 0.12, 1.5), Vector3(-0.2, 0.93 + 0.62 * flat, 0), color.lightened(0.05))
	for x: float in [-1.15, 0.0, 0.8]:
		put.call(Vector3(0.12, 0.62 * flat, 1.6), Vector3(x, 0.93 + 0.31 * flat, 0), color.darkened(0.1))
	for x: float in [-1.0, 1.0]:
		put.call(Vector3(0.06, 0.18, 1.3), Vector3(x * 2.12, 0.68, 0), CREAM if x > 0.0 else PAINTS[0])
		for z: float in [-1.0, 1.0]:
			if rng.randf() < 0.65:
				_tube(poly, at * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x * 1.35, 0.38, z * 0.86 - 0.12)), 0.4, 0.24, RUBBER, 8)
	put.call(Vector3(rng.randf_range(0.5, 1.2), 0.05, 1.0), Vector3(1.4, 0.95, 0.1), RUST_LIGHT)


## Einzelnes Schrottteil: Träger, Rohr, Blech, Zahnrad oder Reifen.
func _junk(poly: LowPoly, at: Vector3, size := 1.0) -> void:
	var rng := poly.rng
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, rng.randf_range(-0.7, 0.7)))
	var frame := Transform3D(turn, at)
	match rng.randi() % 5:
		0:
			for y: float in [-0.2, 0.2]:
				poly.box(Vector3(4.0, 0.1, 0.5) * size, frame.translated_local(Vector3(0, y * size, 0)), RUST_LIGHT)
			poly.box(Vector3(4.0, 0.4, 0.1) * size, frame, RUST)
		1:
			poly.cone(0.3 * size, 0.3 * size, 3.0 * size, at - turn.y * 1.5 * size, STEEL, 7, turn.get_euler())
		2:
			poly.box(Vector3(1.9, 0.08, 1.4) * size, frame, PAINTS[rng.randi() % PAINTS.size()])
		3:
			_tube(poly, frame, 0.95 * size, 0.3 * size, STEEL.lightened(0.05), 10)
			for i in 8:
				poly.box(Vector3(0.34, 0.28, 0.3) * size, frame * Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3.ZERO).translated_local(Vector3(1.0, 0.15, 0) * size), STEEL)
		4:
			_tube(poly, frame, 0.75 * size, 0.42 * size, RUBBER, 10)


## Schrotthaufen: Hügel mit Wracks, Würfeln und Trägern obenauf.
func _heap(poly: LowPoly, at: Vector3, radius: float, height: float, stuff := 12) -> void:
	var rng := poly.rng
	poly.rock(Vector3(radius, height, radius), at, RUST.lerp(Color(0.44, 0.38, 0.4), rng.randf() * 0.7), 0.14, 10)
	for i in stuff:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.88
		var spot := at + Vector3(cos(a) * d * radius, height * sqrt(1.0 - d * d) * 0.95, sin(a) * d * radius)
		var lean := Basis(Vector3(-sin(a), 0, cos(a)), -d * 0.75) * Basis(Vector3.UP, rng.randf() * TAU)
		match i % 4:
			0, 2:
				_car(poly, Transform3D(lean, spot - Vector3(0, 0.25, 0)), PAINTS[rng.randi() % PAINTS.size()])
			1:
				_junk(poly, spot + Vector3(0, 0.3, 0), rng.randf_range(0.9, 1.5))
			3:
				_bale(poly, Transform3D(lean, spot + Vector3(0, 0.4, 0)), Vector3.ONE * rng.randf_range(1.3, 1.9))


# --- Umgebung ------------------------------------------------------------------------------------

func _build_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 420.0
	_floor = ShaderMaterial.new()
	_floor.shader = FloorShader
	_floor.set_shader_parameter(&"half_size", _half)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = _floor
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Zwei Tribünen auf Containern (links und rechts vom Titanen) mit Wellblechdach, Wimpeln und Glühbirnen.
func _build_stands() -> void:
	var reach := _half * 0.78
	for side: float in [-1.0, 1.0]:
		var poly := LowPoly.new(60 + int(side))
		var parent := _sides[1 if side > 0.0 else 3]
		var crowd := Crowd.new()
		crowd.rng.seed = 77 + int(side)
		parent.add_child(crowd)
		_crowds.append(crowd)
		var x := side * (_half + 2.6)
		crowd.add_rows(Vector3(x, 3.7, side * reach), Vector3(x, 3.7, -side * reach), 4, Vector3(side * 1.25, 0.85, 0), Color.TRANSPARENT, 0.9,
				STEEL.darkened(0.2))
		# Brüstung und Container darunter
		poly.block(Vector3(0.16, 0.9, reach * 2.0 + 1.6), Vector3(side * (_half + 1.75), 4.2, 0), CREAM.darkened(0.1))
		var count := int(reach * 2.0 / 6.2)
		for i in count:
			var z := (i - (count - 1) / 2.0) * reach * 2.0 / count
			_container(poly, Vector3(side * (_half + 9.4), 1.5, z), Vector3(2.6, 3.0, 5.8), PAINTS[(i + int(side) + 1) % 4])
			_container(poly, Vector3(side * (_half + 9.4), 4.5, z), Vector3(2.6, 3.0, 5.8), PAINTS[(i * 3 + 2) % 4])
			var tint := PAINTS[(i * 2 + 1) % PAINTS.size()]
			for k in 4: # Bahnen im Volant
				poly.block(Vector3(0.1, 0.75, reach * 0.5 / count), Vector3(side * (_half + 1.5), 9.5, z + (k - 1.5) * reach * 0.5 / count), tint if k % 2 == 0 else CREAM)
		# Dach auf Pfosten
		var sheets := int(reach * 2.0 / 2.6)
		for i in sheets + 1:
			var z := -reach - 0.6 + (i + 0.0) * (reach * 2.0 + 1.2) / sheets
			var tone: Color = [RUST_LIGHT, STEEL, CREAM.darkened(0.15), RUST][i % 4]
			poly.block(Vector3(9.6, 0.14, 2.7), Vector3(side * (_half + 6.2), 10.6 + 0.04 * (i % 2), z), tone, Vector3(0, 0, side * 0.16))
			if i % 4 == 0:
				poly.block(Vector3(0.3, 7.2, 0.3), Vector3(side * (_half + 1.6), 6.3, z), DARK)
				poly.block(Vector3(0.4, 12.0, 0.4), Vector3(side * (_half + 10.6), 6.0, z), DARK)
		# Glühbirnen unter der Traufe
		for i in int(reach * 2.0 / 1.5):
			var z := -reach + i * 1.5
			poly.block(Vector3(0.18, 0.22, 0.18), Vector3(side * (_half + 1.45), 8.98 - 0.12 * absf(sin(z * 1.05)), z), LAMP, Vector3.ZERO, true)
		poly.commit(parent, false) # ihr Schatten läge sonst breit über dem Kampfplatz


## Der Titan: 24 bis 30 m hoher Urmech, lehnt hinter der Mauer, eine Hand auf ihrer Krone. Blickt nach +z in die Arena.
func _build_titan() -> void:
	var scale_factor := clampf(0.6 + _half / 55.0, 0.85, 1.25)
	var root := Node3D.new()
	root.name = "Titan"
	root.position = Vector3(0, 0, -_half - 1.0 - 11.6 * scale_factor)
	root.scale = Vector3.ONE * scale_factor
	_sides[2].add_child(root)
	var poly := LowPoly.new(21)
	var worn := TITAN.lerp(RUST, 0.35)
	# Rumpf
	poly.block(Vector3(8.4, 7.0, 6.4), Vector3(0, 3.0, 0), DARK.lightened(0.1))
	for i in 4:
		poly.block(Vector3(9.0, 0.7, 7.0), Vector3(0, 1.6 + i * 1.35, 0), STEEL.darkened(0.12 * (i % 2)))
	poly.block(Vector3(13.4, 6.6, 7.6), Vector3(0, 9.8, 0), TITAN)
	poly.block(Vector3(11.0, 1.8, 6.6), Vector3(0, 13.6, -0.2), TITAN.lightened(0.05))
	poly.cone(2.6, 2.1, 1.6, Vector3(0, 14.2, 0.2), DARK, 10)
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(4.6, 4.7, 0.9), Vector3(side * 4.2, 10.4, 3.9), TITAN.lightened(0.09), Vector3(-0.08, side * 0.12, 0))
		poly.block(Vector3(3.2, 0.5, 0.3), Vector3(side * 4.2, 11.7, 4.45), CREAM.darkened(0.1), Vector3(-0.08, side * 0.12, 0))
		poly.block(Vector3(3.6, 1.0, 1.1), Vector3(side * 4.0, 7.3, 3.8), worn, Vector3(0.18, 0, 0))
		for k in 5: # Nieten
			poly.block(Vector3(0.3, 0.3, 0.3), Vector3(side * (2.4 + k * 0.9), 12.75, 4.1), STEEL.lightened(0.1))
		# Schultern mit Warnring
		poly.rock(Vector3(3.5, 3.2, 3.5), Vector3(side * 8.6, 12.6, 0), worn if side > 0.0 else TITAN, 0.02, 12)
		poly.cone(3.62, 3.62, 0.8, Vector3(side * 8.6, 11.4, 0), YELLOW.darkened(0.12), 12)
	# Rost- und Moosflecken, fehlendes Blech mit Spanten
	for spot: Array in [[Vector3(-5.6, 8.4, 4.42), Vector3(1.6, 1.3, 0.2)], [Vector3(3.2, 12.0, 4.5), Vector3(1.4, 0.8, 0.2)], [Vector3(5.8, 9.2, 4.42), Vector3(1.0, 2.0, 0.2)]]:
		poly.block(spot[1], spot[0], RUST, Vector3(-0.08, 0, 0.2))
	poly.block(Vector3(3.0, 3.6, 0.8), Vector3(0, 9.6, 3.9), DARK.darkened(0.2))
	for i in 5:
		poly.block(Vector3(3.3, 0.24, 0.3), Vector3(0, 8.1 + i * 0.75, 4.5), STEEL)
	for i in 5:
		poly.bush(Vector3(-9.6 + i * 0.8, 15.2 - absf(i - 2.0) * 0.35, 0.8 - i * 0.4), 0.9, Color(0.42, 0.56, 0.33))
	poly.tree(Vector3(-8.2, 15.3, -0.4), 4.6, Color(0.5, 0.6, 0.34))
	# Linker Arm: liegt auf der Mauer
	_limb(poly, Vector3(-9.6, 11.6, 0.6), Vector3(-13.2, 7.4, 4.4), 2.5, TITAN)
	poly.rock(Vector3.ONE * 1.8, Vector3(-13.2, 7.4, 4.4), STEEL, 0.0, 9)
	_limb(poly, Vector3(-13.0, 7.4, 4.8), Vector3(-9.8, 5.6, 10.6), 2.8, worn)
	_limb(poly, Vector3(-11.4, 6.9, 7.8), Vector3(-10.4, 6.3, 9.6), 3.1, YELLOW.darkened(0.12))
	var hand := WALL_HEIGHT / scale_factor # Mauerkrone im Maßstab des Titanen
	var face := 11.6 + 1.0 / scale_factor # Innenseite der Mauer; die Finger greifen kaum darüber
	poly.block(Vector3(4.0, 1.1, 2.6), Vector3(-9.4, hand + 0.65, 11.7), STEEL.darkened(0.1))
	for i in 4:
		poly.block(Vector3(0.78, 0.95, 1.5), Vector3(-10.85 + i * 0.97, hand + 0.6, face - 0.35), STEEL, Vector3(0.18, 0, 0))
		poly.block(Vector3(0.74, 1.7, 0.6), Vector3(-10.85 + i * 0.97, hand - 0.35, face + 0.1), STEEL.lightened(0.05))
	poly.commit(root)
	# Rechter Arm: hängt, am Schluss hebt er den Daumen
	_arm = Node3D.new()
	_arm.position = Vector3(8.9, 12.4, 0.4)
	root.add_child(_arm)
	var limb := LowPoly.new(22)
	_limb(limb, Vector3(1.2, -1.0, 0), Vector3(1.2, -6.2, 0), 2.5, TITAN)
	limb.rock(Vector3.ONE * 1.8, Vector3(1.2, -6.4, 0), STEEL, 0.0, 9)
	_limb(limb, Vector3(1.2, -7.0, 0), Vector3(1.2, -11.6, 0), 3.0, worn)
	limb.block(Vector3(3.3, 0.8, 3.3), Vector3(1.2, -10.8, 0), YELLOW.darkened(0.12))
	limb.block(Vector3(3.6, 3.2, 3.2), Vector3(1.2, -13.2, 0), STEEL.darkened(0.08))
	for i in 4:
		limb.block(Vector3(3.8, 0.64, 1.2), Vector3(1.3, -12.05 - i * 0.74, 1.5), STEEL.lightened(0.05))
	limb.block(Vector3(1.1, 3.0, 1.2), Vector3(-0.2, -15.6, 0.3), STEEL.lightened(0.08))
	limb.commit(_arm)
	# Kopf
	_head = Node3D.new()
	_head.position = Vector3(0, 15.3, 0.6)
	root.add_child(_head)
	var skull := LowPoly.new(23)
	skull.block(Vector3(4.6, 1.7, 4.4), Vector3(0, 0.9, 0.1), STEEL.darkened(0.12))
	skull.block(Vector3(5.4, 3.7, 5.0), Vector3(0, 3.3, 0), TITAN)
	skull.block(Vector3(4.6, 0.8, 4.2), Vector3(0, 5.5, -0.1), TITAN.lightened(0.06))
	skull.block(Vector3(5.9, 0.75, 1.3), Vector3(0, 4.35, 2.4), YELLOW.darkened(0.08), Vector3(0.1, 0, 0))
	skull.block(Vector3(4.7, 1.5, 0.3), Vector3(0, 3.2, 2.45), DARK.darkened(0.3))
	skull.block(Vector3(1.5, 1.3, 0.2), Vector3(1.7, 1.75, 2.5), RUST)
	for i in 6: # Mundgitter
		skull.block(Vector3(0.3, 1.2, 0.3), Vector3(-1.6 + i * 0.64, 0.95, 2.35), CREAM.darkened(0.25))
	for side: float in [-1.0, 1.0]:
		skull.cone(1.15, 0.9, 0.8, Vector3(side * 2.7, 3.3, 0), STEEL, 10, Vector3(0, 0, -side * PI / 2.0))
	skull.cone(0.16, 0.08, 3.4, Vector3(2.0, 5.8, -0.8), STEEL, 5, Vector3(-0.12, 0, -0.2))
	skull.block(Vector3(0.4, 0.4, 0.4), Vector3(2.68, 9.15, -1.2), Color(1.0, 0.4, 0.25), Vector3.ZERO, true)
	skull.cone(0.16, 0.1, 1.3, Vector3(-2.0, 5.8, -0.8), STEEL, 5, Vector3(0.1, 0, 0.5))
	skull.commit(_head)
	_eyes = _light_material(Color(1.5, 0.9, 0.3))
	_core = _light_material(Color(1.0, 0.4, 0.15))
	var eyes := LowPoly.new(1)
	for side: float in [-1.0, 1.0]:
		eyes.cone(0.62, 0.52, 0.2, Vector3(side * 1.2, 3.2, 2.58), Color.WHITE, 12, Vector3(PI / 2.0, 0, 0))
	eyes.commit(_head, false, _eyes)
	var core := LowPoly.new(1)
	for i in 4:
		core.block(Vector3(2.7, 0.42, 0.1), Vector3(0, 8.48 + i * 0.75, 4.34), Color.WHITE)
	core.commit(root, false, _core)


## Unbeleuchtet mit Eckfarben; im Spiel ändert sich nur der Farbwert.
func _light_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = LowPoly.glow_material().duplicate()
	material.albedo_color = color
	return material


## Balken von a nach b mit quadratischem Querschnitt.
func _limb(poly: LowPoly, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var way := b - a
	var up := Vector3.RIGHT if absf(way.normalized().y) > 0.9 else Vector3.UP
	poly.box(Vector3(width, width, way.length()), Transform3D(Basis.looking_at(way, up), (a + b) / 2.0), color)


## Turmdrehkran links: Der Ausleger pendelt hinter der Tribüne, am Magneten hängt ein Wrack.
func _build_crane() -> void:
	var base := Vector3(-_half - 25.0, 0, -_half * 0.5)
	var poly := LowPoly.new(31)
	var tall := 25.0
	_lattice(poly, base, base + Vector3(0, tall, 0), 2.2, YELLOW)
	poly.block(Vector3(6.0, 1.6, 6.0), base + Vector3(0, 0.8, 0), STEEL.darkened(0.2))
	poly.commit(self, false)
	_jib = Node3D.new()
	_jib.position = base + Vector3(0, tall, 0)
	add_child(_jib)
	var top := LowPoly.new(32)
	top.cone(1.8, 1.8, 0.8, Vector3.ZERO, DARK, 10)
	top.block(Vector3(2.6, 2.4, 2.4), Vector3(0.4, 1.9, 1.9), YELLOW)
	top.block(Vector3(2.0, 1.2, 0.1), Vector3(0.6, 2.2, 3.12), GLASS)
	top.block(Vector3(0.1, 1.2, 1.6), Vector3(1.72, 2.2, 2.0), LAMP, Vector3.ZERO, true)
	_lattice(top, Vector3(-9.0, 1.8, 0), Vector3(20.0, 1.8, 0), 1.5, YELLOW)
	_lattice(top, Vector3(0, 1.8, 0), Vector3(0, 7.6, 0), 1.2, YELLOW)
	_limb(top, Vector3(0, 7.6, 0), Vector3(16.0, 2.6, 0), 0.14, DARK)
	_limb(top, Vector3(0, 7.6, 0), Vector3(-8.4, 2.6, 0), 0.14, DARK)
	top.block(Vector3(3.0, 3.2, 2.4), Vector3(-8.0, 0.6, 0), STEEL.darkened(0.15))
	top.block(Vector3(1.4, 0.6, 1.4), Vector3(17.0, 0.7, 0), DARK)
	top.block(Vector3(0.4, 0.4, 0.4), Vector3(20.0, 2.9, 0), Color(1.0, 0.35, 0.25), Vector3.ZERO, true)
	top.commit(_jib, false)
	var line := LowPoly.new(33)
	line.block(Vector3(0.14, 1.0, 0.14), Vector3(0, -0.5, 0), DARK)
	_rope = line.commit(_jib, false)
	_rope.position = Vector3(17.0, 0.6, 0)
	_magnet = Node3D.new()
	_magnet.position = Vector3(17.0, -LOAD_REST, 0)
	_jib.add_child(_magnet)
	var plate := LowPoly.new(34)
	plate.cone(1.7, 1.4, 0.7, Vector3(0, -0.2, 0), PAINTS[0], 12)
	plate.cone(1.75, 1.75, 0.2, Vector3(0, -0.3, 0), DARK, 12)
	plate.cone(0.5, 0.1, 1.0, Vector3(0, 0.5, 0), DARK, 6)
	plate.commit(_magnet, false)
	var wreck := LowPoly.new(35)
	_car(wreck, Transform3D(Basis(Vector3.BACK, 0.1), Vector3(0, -0.2, 0)), PAINTS[3])
	_load = wreck.commit(_magnet, false)
	_load.position = Vector3(0, -1.5, 0)


## Gitterträger mit quadratischem Querschnitt.
func _lattice(poly: LowPoly, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var way := (b - a).normalized()
	var u := (Vector3.RIGHT if absf(way.y) > 0.9 else Vector3.UP) * width / 2.0
	var v := way.cross(u.normalized()) * width / 2.0
	var corners: Array[Vector3] = [u + v, v - u, -u - v, u - v]
	for corner in corners:
		_limb(poly, a + corner, b + corner, width * 0.13, color)
	var steps := maxi(2, int(a.distance_to(b) / (width * 1.3)))
	for i in steps:
		var p := a.lerp(b, float(i) / steps)
		var q := a.lerp(b, float(i + 1) / steps)
		for k in 4:
			_limb(poly, p + corners[k], q + corners[(k + 1) % 4], width * 0.08, color.darkened(0.12))


## Schredder gegenüber vom Titanen: Förderband trägt Würfel hoch, zwei Walzen mit Zähnen drehen sich gegeneinander.
func _build_shredder() -> void:
	var z := _half + 12.0
	var poly := LowPoly.new(41)
	var middle := Vector3(4.0, 0, z)
	for x: float in [-1.0, 1.0]:
		poly.block(Vector3(0.9, 12.0, 7.0), middle + Vector3(x * 6.0, 6.0, 0), YELLOW.darkened(0.1))
		poly.block(Vector3(1.0, 1.2, 7.2), middle + Vector3(x * 6.0, 9.4, 0), DARK)
		for k in 3:
			poly.block(Vector3(0.1, 1.2, 0.8), middle + Vector3(x * 6.52, 9.4, -2.0 + k * 2.0), YELLOW, Vector3(0.5, 0, 0))
	# Trichter, schräg nach außen
	for side: float in [-1.0, 1.0]:
		poly.block(Vector3(11.4, 4.0, 0.3), middle + Vector3(0, 11.6, side * 3.9), RUST_LIGHT, Vector3(side * 0.45, 0, 0))
	poly.block(Vector3(11.2, 6.0, 5.0), middle + Vector3(0, 3.0, 0), STEEL.darkened(0.2))
	poly.block(Vector3(8.0, 2.6, 0.2), middle + Vector3(0, 2.6, -2.6), DARK.darkened(0.3))
	poly.block(Vector3(7.6, 0.3, 0.1), middle + Vector3(0, 1.8, -2.72), Color(1.0, 0.45, 0.15), Vector3.ZERO, true)
	for i in 6: # Funkenrost oben
		poly.block(Vector3(0.3, 0.3, 0.3), middle + Vector3(-5.6 + i * 2.24, 12.2, -3.0), LAMP, Vector3.ZERO, true)
	# Förderband von links
	_belt = [middle + Vector3(-27.0, 2.2, 0), middle + Vector3(-4.2, 14.4, 0)]
	_limb(poly, _belt[0], _belt[1], 1.0, DARK)
	var way: Vector3 = _belt[1] - _belt[0]
	var tilt := Basis(Vector3.BACK, atan2(way.y, way.x))
	for side: float in [-1.0, 1.0]:
		poly.box(Vector3(way.length(), 0.5, 0.2), Transform3D(tilt, (_belt[0] + _belt[1]) / 2.0 + Vector3(0, 0.2, side * 1.1)), YELLOW.darkened(0.05))
	poly.box(Vector3(way.length(), 0.3, 2.0), Transform3D(tilt, (_belt[0] + _belt[1]) / 2.0), RUBBER)
	for i in 4:
		var spot: Vector3 = (_belt[0] as Vector3).lerp(_belt[1], 0.12 + i * 0.24)
		_lattice(poly, spot * Vector3(1, 0, 1), spot - Vector3(0, 0.4, 0), 1.4, STEEL)
	poly.commit(_sides[0], false)
	for i in 2:
		var drum := LowPoly.new(43)
		drum.cone(1.1, 1.1, 11.0, Vector3(0, -5.5, 0), STEEL, 10)
		for row in 9:
			for k in 4:
				var turn := Basis(Vector3.UP, TAU * k / 4.0 + row * 0.35)
				drum.box(Vector3(1.0, 0.55, 0.5), Transform3D(turn, turn * Vector3(1.35, 0, 0) + Vector3(0, -4.8 + row * 1.2, 0)), RUST_LIGHT if row % 2 == 0 else STEEL.lightened(0.15))
		var node := drum.commit(_sides[0], false)
		node.position = middle + Vector3(0, 10.4, -1.5 + i * 3.0)
		node.rotation.z = PI / 2.0
		_drums.append(node)
	for i in 6:
		var cube := LowPoly.new(50 + i)
		_bale(cube, Transform3D(tilt, Vector3(0, 1.0, 0)), Vector3.ONE * 1.6)
		_cubes.append(cube.commit(_sides[0], false))


## Schmelzofen rechts: Halle mit glühendem Tor und drei rauchenden Schloten.
func _build_smelter() -> void:
	var at := Vector3(_half + 32.0, 0, -_half * 0.35)
	var poly := LowPoly.new(61)
	poly.block(Vector3(16.0, 13.0, 26.0), at + Vector3(0, 6.5, 0), Color(0.6, 0.38, 0.32))
	for i in 5: # Sheddach
		poly.block(Vector3(16.4, 0.4, 6.0), at + Vector3(0, 14.4, -10.4 + i * 5.2), STEEL.darkened(0.1), Vector3(0.55, 0, 0))
		poly.block(Vector3(16.0, 2.7, 0.2), at + Vector3(0, 14.2, -12.6 + i * 5.2), LAMP.darkened(0.25), Vector3.ZERO, true)
	poly.block(Vector3(0.4, 8.0, 8.0), at + Vector3(-8.0, 4.0, 3.0), DARK)
	poly.block(Vector3(0.3, 7.0, 6.6), at + Vector3(-8.2, 3.6, 3.0), Color(1.0, 0.46, 0.14), Vector3.ZERO, true)
	for i in 5:
		poly.block(Vector3(0.3, 2.4, 1.6), at + Vector3(-8.1, 9.8, -10.0 + i * 5.0), LAMP, Vector3.ZERO, true)
	for i in 3:
		var foot := at + Vector3(4.0, 0, -9.0 + i * 9.0)
		var tall := 27.0 + 4.0 * (i % 2)
		poly.cone(2.3, 1.5, tall, foot, Color(0.66, 0.4, 0.32), 10)
		for k in 2:
			poly.cone(1.86 - k * 0.24, 1.8 - k * 0.24, 1.4, foot + Vector3(0, tall * (0.66 + k * 0.2), 0), CREAM, 10)
		poly.cone(1.7, 1.7, 0.7, foot + Vector3(0, tall - 0.4, 0), DARK, 10)
		if i < 2:
			add_child(_smoke(foot + Vector3(0, tall + 0.8, 0)))
	poly.commit(self, false)


func _smoke(at: Vector3) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.position = at
	smoke.amount = 16
	smoke.lifetime = 8.0
	smoke.preprocess = 8.0
	smoke.direction = Vector3(0.5, 1, -0.2)
	smoke.spread = 9.0
	smoke.gravity = Vector3(0.35, 0.12, -0.15)
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.0
	smoke.angle_max = 360.0
	var curve := Curve.new()
	curve.max_value = 3.0
	curve.add_point(Vector2(0, 0.7))
	curve.add_point(Vector2(0.65, 2.6))
	curve.add_point(Vector2(1, 0))
	smoke.scale_amount_curve = curve
	var puff := SphereMesh.new()
	puff.radius = 1.3
	puff.height = 2.6
	puff.radial_segments = 7
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.86, 0.74, 0.74)
	material.roughness = 1.0
	puff.material = material
	smoke.mesh = puff
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return smoke


## Vier Flutlichtmasten an den Ecken mit wandernden Lichtkegeln, dazwischen Wimpelketten.
func _build_masts() -> void:
	var poly := LowPoly.new(71)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.7
	cone.bottom_radius = 4.6
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var light := ShaderMaterial.new()
	light.shader = Beam
	light.set_shader_parameter(&"tint", Color(1.0, 0.82, 0.55))
	light.set_shader_parameter(&"power", 0.24)
	for i in 4:
		var corner := Vector2(1 if i % 2 == 0 else -1, 1 if i < 2 else -1)
		var foot := Vector3(corner.x * (_half + 4.0), 0, corner.y * (_half + 4.0))
		_lattice(poly, foot, foot + Vector3(0, 15.0, 0), 1.3, STEEL.darkened(0.1))
		poly.block(Vector3(2.4, 1.0, 2.4), foot + Vector3(0, 0.5, 0), DARK)
		var frame := Transform3D(Basis.looking_at(Vector3(corner.x, 0.45, corner.y)), foot + Vector3(0, 16.0, 0)) # +z zur Mitte
		poly.box(Vector3(4.4, 2.8, 0.5), frame, DARK)
		for k in 6:
			poly.box(Vector3(1.1, 1.0, 0.2), frame.translated_local(Vector3((k % 3 - 1) * 1.35, (k / 3 - 0.5) * 1.25, 0.3)), Color(1.0, 0.94, 0.78), true)
		var beam := Node3D.new()
		beam.position = foot + Vector3(-corner.x * 0.4, 16.0, -corner.y * 0.4)
		add_child(beam)
		var node := MeshInstance3D.new()
		node.mesh = cone
		node.material_override = light
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var length := _half * 1.15
		node.scale = Vector3(1, length, 1)
		node.rotation.x = PI / 2.0 # Spitze am Mast, Kegel entlang -z
		node.position.z = -length / 2.0
		beam.add_child(node)
		_beams.append(beam)
		# Wimpel zum nächsten Mast, nur über den Tribünen
		if i >= 2:
			continue
		var from := foot + Vector3(0, 14.0, 0)
		var to := from * Vector3(1, 1, -1)
		var steps := int(from.distance_to(to) / 1.4)
		for k in steps:
			var a := _sag(from, to, float(k) / steps)
			var b := _sag(from, to, float(k + 1) / steps)
			_limb(poly, a, b, 0.05, DARK)
			var tint := PAINTS[(k + i) % PAINTS.size()]
			var tip := (a + b) / 2.0 - Vector3(0, 1.0, 0)
			var c := a.lerp(b, 0.85)
			poly.tri(a, c, tip, tint)
			poly.tri(c, a, tip, tint)
	poly.commit(self, false)


static func _sag(a: Vector3, b: Vector3, t: float) -> Vector3:
	return a.lerp(b, t) - Vector3(0, 9.0 * t * (1.0 - t), 0)


## Gasfackeln auf der Mauer: klein im Kampf, haushoch beim Abschuss. Vier davon werfen dann echtes Licht.
func _build_torches() -> void:
	var flame := LowPoly.new(82)
	for i in 3:
		var tone: Color = [Color(1.0, 0.36, 0.1), Color(1.0, 0.62, 0.18), Color(1.0, 0.92, 0.55)][i]
		for k in 5 - i:
			var a := TAU * k / (5 - i) + i
			flame.cone(0.34 - i * 0.07, 0.0, 1.3 + i * 0.45, Vector3(cos(a), 0, sin(a)) * (0.3 - i * 0.1), tone, 5, Vector3(-sin(a), 0, cos(a)) * 0.14)
	var mesh: Mesh = null
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		var pipes := LowPoly.new(81)
		for x: float in [-0.86, 0.86]:
			var at := turn * Vector3(x * _half, WALL_HEIGHT, _half + 0.6)
			pipes.cone(0.3, 0.24, 1.3, at, DARK, 8)
			pipes.cone(0.42, 0.5, 0.4, at + Vector3(0, 1.2, 0), YELLOW.darkened(0.15), 8)
			var node: MeshInstance3D
			if mesh == null:
				node = flame.commit(_sides[side], false, LowPoly.glow_material())
				mesh = node.mesh
			else:
				node = MeshInstance3D.new()
				node.mesh = mesh
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_sides[side].add_child(node)
			node.position = at + Vector3(0, 1.5, 0)
			_flames.append(node)
		pipes.commit(_sides[side], false)
		if side < FIRE_LIGHTS:
			var lamp := OmniLight3D.new()
			lamp.position = turn * Vector3(0.86 * _half, WALL_HEIGHT + 2.5, _half - 0.5)
			lamp.light_color = Color(1.0, 0.55, 0.22)
			lamp.omni_range = 15.0
			lamp.light_energy = 0.0
			lamp.visible = false
			add_child(lamp)
			_lights.append(lamp)


## Schrottberge ringsum; vor Titan, Schredder und Tribünen nur niedrige.
func _build_heaps() -> void:
	for quarter in 4:
		var poly := LowPoly.new(90 + quarter)
		var close := LowPoly.new(95 + quarter) # dicht an der Mauer
		var rng := poly.rng
		var sx := 1.0 if quarter % 2 == 0 else -1.0
		var sz := 1.0 if quarter < 2 else -1.0
		var h := _half
		_heap(poly, Vector3(sx * (h + 15.0), 0, sz * (h + 17.0)), 11.0, 9.0 + rng.randf() * 3.0, 14)
		_heap(poly, Vector3(sx * (h * 0.62 + 6.0), 0, sz * (h + 19.0)), 9.0, 7.0 + rng.randf() * 3.0, 11)
		_heap(close, Vector3(sx * (h * 0.62 + 2.0), -0.5, sz * (h + 8.0)), 5.0, 5.2, 6)
		_heap(poly, Vector3(sx * (h + 30.0), 0, sz * (h * 0.8 + 8.0)), 13.0, 10.0, 10)
		# Autostapel hinter der Mauer
		for i in 3:
			var x := sx * (h * 0.36 + 7.0 + i * 5.2)
			var levels := 2 + rng.randi() % 3
			for k in levels:
				_car(close, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.12, 0.12) + (PI if rng.randf() < 0.5 else 0.0)), Vector3(x, k * 1.5, sz * (h + 4.2))),
						PAINTS[rng.randi() % PAINTS.size()])
		poly.commit(self, false)
		close.commit(_sides[0 if sz > 0.0 else 2], false)


## Tafelberge in zwei Ringen, nach hinten blasser und bläulicher, davor ferne Schlote.
func _build_horizon() -> void:
	var poly := LowPoly.new(101)
	var rng := poly.rng
	for ring in 2:
		for i in 26:
			var a := TAU * i / 26.0 + ring * 0.12 + rng.randf_range(-0.06, 0.06)
			var r := 135.0 + ring * 45.0 + rng.randf_range(-8, 8)
			var tall := rng.randf_range(12, 24) + ring * 18.0
			var tone := Color(0.86, 0.6, 0.44).lerp(Color(0.68, 0.68, 0.84), 0.15 + ring * 0.6)
			for k in 3:
				var low := tall * 1.1 * (1.0 - k * 0.24)
				poly.cone(low, low * 0.8, tall * 0.34, Vector3(cos(a) * r, -2.0 + tall * 0.33 * k, sin(a) * r), tone.lightened(0.05 * k), 8, Vector3(0, i + k * 0.3, 0))
	for i in 9:
		var a := TAU * i / 9.0 + 0.3
		var at := Vector3(cos(a), 0, sin(a)) * rng.randf_range(100.0, 118.0)
		var tone := Color(0.56, 0.42, 0.44)
		poly.block(Vector3(rng.randf_range(10, 18), rng.randf_range(6, 11), 10), at + Vector3(0, 4, 0), tone, Vector3(0, -a, 0))
		poly.cone(1.8, 1.2, rng.randf_range(18, 28), at + Vector3(3, 0, 2), tone.lightened(0.08), 8)
	poly.commit(self, false)


## Staub im Gegenlicht.
func _build_haze() -> void:
	var motes := CPUParticles3D.new()
	motes.amount = 30
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.position.y = 2.2
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(_half, 2.0, _half)
	motes.direction = Vector3(1, 0.2, -0.3)
	motes.spread = 25.0
	motes.gravity = Vector3.ZERO
	motes.initial_velocity_min = 0.3
	motes.initial_velocity_max = 0.9
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0))
	fade.add_point(Vector2(0.5, 1))
	fade.add_point(Vector2(1, 0))
	motes.scale_amount_curve = fade
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.028
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.5, 1.15, 0.7)
	mesh.material = glow
	motes.mesh = mesh
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
