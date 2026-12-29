extends Node3D
## Zauber und Treffer der MOBA-Steuerung, nur Anzeige: Jede Fähigkeit hat ihre eigene Form (Schlüssel = Champion-ID und
## Taste, z. B. „zunder3“ für den Meteor), damit man auch im Gedränge sieht, was gerade passiert. Fähigkeiten ohne
## eigenen Eintrag bekommen einen allgemeinen Ring in ihrer Farbe, neue Champions gehen also sofort.
##
## Lesbarkeit geht vor: Was gefährlich wird, liegt als Fläche am Boden (Gegner rot mit Warnstreifen, eigenes Team ruhig
## in Teamfarbe). Alles andere ist kurz und wird kleiner statt durchsichtig, so bleibt der Blick auf die Figuren frei.
##
## Material: ein Boden-Shader (Ground), eine Schutzhülle, sonst nur beleuchtet oder leuchtend ohne Durchsichtigkeit. Alles
## entsteht in setup(), mitten im Kampf kompiliert nichts.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")
const SharedFx := preload("res://minigames/shared/fx.gd")
const GroundShader := preload("res://minigames/liga_der_mongos/moba/moba_boden.gdshader")
const ShieldShader := preload("res://minigames/liga_der_mongos/moba/moba_schild.gdshader")

## Muster des Boden-Shaders (moba_boden.gdshader, style).
enum Ground { DANGER, ZONE, EMBER, CRACKS, WAVE, CHEVRONS, TEAM, RANGE, VINES }

const HOSTILE := Color(1.0, 0.2, 0.13)
const FIRE := Color(1.0, 0.45, 0.1)
const YELLOW := Color(1.0, 0.85, 0.35)
const ROCK := Color(0.6, 0.55, 0.5)
const HEAL := Color(0.35, 1.0, 0.5)
const VIOLET := Color(0.85, 0.45, 1.0)
const STEEL := Color(0.86, 0.9, 1.0)
const BLOOD := Color(0.95, 0.12, 0.22)
## Mehr Effekte zugleich gibt es nie, der älteste geht dann (nie eine Warnfläche).
const MAX_LIVE := 180

var arena: Node3D
var _live: Array = [] # [Knoten, Alter, Dauer, Schritt(t), bleibt auf jeden Fall]
var _meshes: Dictionary = {}
var _lit: Dictionary = {}
var _bright: Dictionary = {}
var _quad: PlaneMesh
var _fx: Node3D # gemeinsamer Vorrat: Splitter, Staub, Lichtring


func setup(p_arena: Node3D) -> void:
	arena = p_arena
	_fx = SharedFx.of(arena)
	_quad = PlaneMesh.new()
	_quad.size = Vector2(2, 2)
	_build_meshes()
	# Alle Shader-Varianten einmal unter der Karte zeigen, damit sie hinter dem Ladescreen entstehen
	var warm := Node3D.new()
	warm.position.y = -300.0
	add_child(warm)
	for mat: Material in [ground_material(Ground.DANGER, Color.RED, 1.0), shield_material(Color.WHITE), lit(Color.WHITE), bright(Color.WHITE)]:
		var node := MeshInstance3D.new()
		node.mesh = _quad
		node.material_override = mat
		warm.add_child(node)


func _process(delta: float) -> void:
	# Über eine Kopie: Ein Schritt darf selbst neue Effekte starten (Schweif) und damit alte verdrängen
	for fx: Array in _live.duplicate():
		if not is_instance_valid(fx[0]) or fx[0].is_queued_for_deletion(): # ging mit seinem Geschoss weg oder wurde verdrängt
			fx[2] = 0.0
			continue
		fx[1] += delta
		if fx[1] < 0.0:
			continue # beginnt erst noch
		(fx[0] as Node3D).visible = true
		(fx[3] as Callable).call(clampf(fx[1] / fx[2], 0.0, 1.0))
		if fx[1] >= fx[2]:
			fx[0].queue_free()
			fx[2] = 0.0
	_live = _live.filter(func(fx: Array) -> bool: return fx[2] > 0.0)


# --- Baukasten --------------------------------------------------------------------------------------

## Lässt step(t) mit t = 0 … 1 laufen und gibt den Knoten danach frei. delay: erscheint erst dann.
func play(node: Node3D, life: float, step: Callable, delay := 0.0, keep := false) -> Node3D:
	if node.get_parent() == null:
		add_child(node)
	if _live.size() >= MAX_LIVE:
		for i in _live.size():
			if not _live[i][4]:
				if is_instance_valid(_live[i][0]):
					_live[i][0].queue_free()
				_live.remove_at(i)
				break
	_live.append([node, -delay, maxf(life, 0.01), step, keep])
	node.visible = delay <= 0.0
	if delay <= 0.0:
		step.call(0.0)
	return node


func live_count() -> int:
	return _live.size()


## Beleuchtet, einfarbig.
func lit(color: Color) -> StandardMaterial3D:
	if not _lit.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_lit[color] = mat
	return _lit[color]


## Leuchtend: Farbe über 1, glüht über das Glow aus VisualStyle.
func bright(color: Color, power := 1.8) -> StandardMaterial3D:
	var key := [color, power]
	if not _bright.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color.r * power, color.g * power, color.b * power)
		_bright[key] = mat
	return _bright[key]


func ground_material(style: Ground, tint: Color, meters: float, second := Color.WHITE) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GroundShader
	mat.set_shader_parameter(&"style", int(style))
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"second", second)
	mat.set_shader_parameter(&"meters", meters)
	return mat


func shield_material(tint: Color, cells := 6.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ShieldShader
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"cells", cells)
	return mat


## Muster am Boden, noch nicht eingehängt. lift hebt es über andere Muster.
func ground_quad(style: Ground, tint: Color, radius: float, second := Color.WHITE, lift := 0.06) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _quad
	node.material_override = ground_material(style, tint, radius + 0.12, second)
	node.scale = Vector3(radius + 0.12, 1.0, radius + 0.12)
	node.position.y = lift
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Muster am Boden, das von selbst abläuft.
func decal(style: Ground, at: Vector3, radius: float, tint: Color, life: float, second := Color.WHITE, delay := 0.0) -> Node3D:
	if style == Ground.WAVE and second == Color.WHITE:
		second = tint.lightened(0.45)
	var node := ground_quad(style, tint, radius, second, 0.05 + 0.002 * (_live.size() % 12))
	node.position += Vector3(at.x, 0.0, at.z)
	var mat: ShaderMaterial = node.material_override
	return play(node, life, func(t: float) -> void: mat.set_shader_parameter(&"progress", t), delay)


func piece(mesh: StringName, material: Material, size := 1.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[mesh]
	if material:
		node.material_override = material
	node.scale = Vector3.ONE * size
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Blitz: kleine Kugel, die aufgeht und wieder verschwindet.
func flash(at: Vector3, size: float, color: Color, life := 0.22) -> void:
	var node := piece(&"ball", bright(color, 2.2))
	node.position = at
	play(node, life, func(t: float) -> void: node.scale = Vector3.ONE * maxf(0.01, size * sin(PI * minf(1.0, t * 0.85 + 0.15))))


## Zacken nach allen Seiten am Ort eines Treffers.
func star(at: Vector3, size: float, color: Color, life := 0.22) -> void:
	var node := piece(&"star", bright(color, 2.0))
	node.position = at
	node.rotation = Vector3(-0.9, 0.0, randf() * TAU)
	play(node, life, func(t: float) -> void: node.scale = Vector3.ONE * maxf(0.01, size * (0.35 + 0.65 * sqrt(t)) * (1.0 - t * t)))


## Lichtbalken von a nach b, wird dünn und verschwindet.
func beam(a: Vector3, b: Vector3, color: Color, width := 0.12, life := 0.22) -> void:
	if a.distance_to(b) < 0.05:
		return
	var node := piece(&"rod", bright(color, 2.0))
	node.position = (a + b) * 0.5
	add_child(node)
	node.look_at_from_position(node.position, b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
	var long := a.distance_to(b)
	play(node, life, func(t: float) -> void: node.scale = Vector3(width * (1.0 - t) + 0.005, width * (1.0 - t) + 0.005, long))


## Kleine Teile steigen auf (Herzen, Noten, Kreuze) und verschwinden.
func rise(mesh: StringName, material: Material, at: Vector3, count: int, reach: float, height := 1.6, life := 0.8, size := 0.3) -> void:
	for i in count:
		var node := piece(mesh, material)
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count + 0.7) * reach * (0.6 + 0.4 * (i % 2))
		play(node, life, func(t: float) -> void:
			node.position = at + way * (0.7 + 0.3 * t) + Vector3.UP * height * (1.0 - pow(1.0 - t, 2.0))
			node.rotation = Vector3(-0.5, 0.35 * sin(t * 7.0 + i), 0.0) # zur Kamera geneigt
			node.scale = Vector3.ONE * maxf(0.01, size * minf(1.0, t * 6.0) * (1.0 - pow(t, 4.0))), 0.05 * i)


## Schweif hinter etwas, das sich bewegt: kleine Stücke bleiben liegen und schrumpfen. Als Schritt für play() gedacht.
func _trail(from: Node3D, mesh: StringName, material: Material, size: float, life: float) -> void:
	var node := piece(mesh, material)
	node.position = from.global_position + Vector3(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12), randf_range(-0.12, 0.12))
	node.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
	play(node, life, func(t: float) -> void: node.scale = Vector3.ONE * maxf(0.01, size * (1.0 - t)))


## Erschütterung der eigenen Kamera, je nach Abstand.
func shake(at: Vector3, power: float) -> void:
	if arena.camera:
		arena.camera.shake(at, power)


# --- Zaubern ------------------------------------------------------------------------------------------

## Beginn einer Fähigkeit bei der Figur (Geschosse und Flächen haben unten ihre eigenen Aufrufe).
func cast(key: String, ability: AbilityDef, origin: Vector3, aim: Vector3) -> void:
	var feet := Vector3(origin.x, 0.0, origin.z)
	var goal := Vector3(aim.x, 0.0, aim.z)
	match key:
		"zunder2": # Funkensprung: Zickzack aus Licht vom Start zum Ziel
			var last := feet + Vector3.UP * 0.9
			for i in 5:
				var next := feet.lerp(goal, (i + 1) / 5.0) + Vector3.UP * 0.9
				if i < 4:
					next += Vector3(randf_range(-0.4, 0.4), randf_range(-0.5, 0.5), randf_range(-0.4, 0.4))
				beam(last, next, ability.color, 0.14, 0.3)
				last = next
			for at: Vector3 in [feet, goal]:
				decal(Ground.WAVE, at, 1.5, ability.color, 0.45)
				beam(at, at + Vector3.UP * 3.2, ability.color, 0.3, 0.3)
			_fx.splinters(goal + Vector3.UP * 0.6, ability.color, 10, 0.8)
		"brocken1": # Steinhaut: Platten fliegen an die Figur (die Hülle selbst zeigt moba_aura.gd)
			for i in 6:
				var turn := TAU * i / 6.0
				var plate := piece(&"slab", lit(ability.color.darkened(0.05 * (i % 3))))
				play(plate, 0.35, func(t: float) -> void:
					var way := Vector3(sin(turn + t * 2.0), 0.0, cos(turn + t * 2.0))
					plate.position = feet + way * lerpf(2.6, 0.75, t * t) + Vector3.UP * (0.25 + 0.75 * t)
					plate.rotation = Vector3(0.0, turn + t * 2.0, 0.0)
					plate.scale = Vector3.ONE * 0.9)
			_fx.dust(feet, 0.8)
		"brocken2": # Stampfer: Risse, Platten springen hoch
			decal(Ground.CRACKS, feet, ability.radius, YELLOW, 0.9, Color(0.16, 0.11, 0.08))
			decal(Ground.WAVE, feet, ability.radius, ability.color, 0.45)
			_slabs(feet, ability.radius * 0.72, 9, ROCK, 0.55)
			_fx.dust(feet, 1.6)
			shake(feet, 0.5)
		"brocken3": # Lawine: Felsen im Bogen hinüber, dann schlägt er ein
			_arc_rocks(feet, goal, ROCK)
			decal(Ground.CRACKS, goal, ability.radius, FIRE, 1.3, Color(0.14, 0.1, 0.08))
			decal(Ground.WAVE, goal, ability.radius, Color.WHITE, 0.5)
			_slabs(goal, ability.radius * 0.8, 12, ROCK, 0.8)
			_fx.splinters(goal, ROCK, 22, 1.4)
			_fx.dust(goal, 1.7)
			shake(goal, 1.0)
		"saebel0": # Wirbel: zwei Klingenbögen drehen sich einmal herum
			for i in 2:
				var blade := piece(&"arc", bright(BLOOD if i == 0 else STEEL, 1.4))
				blade.position = feet + Vector3.UP * (0.75 + 0.25 * i)
				play(blade, 0.42, func(t: float) -> void:
					blade.rotation.y = PI * i - TAU * 1.6 * (1.0 - pow(1.0 - t, 1.6))
					var wide := ability.radius * (0.55 + 0.45 * minf(1.0, t * 3.0))
					blade.scale = Vector3(wide, maxf(0.01, 1.0 - t * t), wide))
			decal(Ground.WAVE, feet, ability.radius, ability.color, 0.4)
		"saebel1": # Blutdurst: rote Tropfen fliegen zur Klinge
			for i in 8:
				var drop := piece(&"drop", bright(BLOOD, 1.5))
				var turn := TAU * i / 8.0
				play(drop, 0.5, func(t: float) -> void:
					var way := Vector3(sin(turn + t * 3.0), 0.0, cos(turn + t * 3.0))
					drop.position = feet + way * lerpf(1.7, 0.2, t * t) + Vector3.UP * (0.2 + 1.5 * t)
					drop.scale = Vector3.ONE * 0.32 * (1.0 - 0.6 * t), 0.02 * i)
			decal(Ground.WAVE, feet, 1.6, BLOOD, 0.4)
		"saebel2": # Satz: Bogen aus Licht, am Ziel ein gekreuzter Hieb
			_arc_light(feet, goal, ability.color)
			decal(Ground.WAVE, goal, ability.radius, ability.color, 0.4)
			for turn: float in [0.7, -0.7]:
				var way := Vector3(cos(turn), 0.0, sin(turn)) * ability.radius * 0.95
				beam(goal - way + Vector3.UP * 0.25, goal + way + Vector3.UP * 0.25, STEEL, 0.2, 0.3)
			_fx.dust(goal, 1.1)
			shake(goal, 0.25)
		"saebel3": # Richtspruch: ein Riesenschwert fällt auf das Ziel
			var sword := piece(&"sword", null, 1.0)
			play(sword, 0.75, func(t: float) -> void:
				var down := minf(1.0, t / 0.22)
				sword.position = goal + Vector3.UP * lerpf(7.5, 0.2, down * down)
				sword.rotation = Vector3(0.0, 0.5, 0.0)
				sword.scale = Vector3.ONE * 1.25 * (1.0 if t < 0.7 else maxf(0.01, (1.0 - t) / 0.3)))
			beam(goal, goal + Vector3.UP * 9.0, YELLOW, 0.5, 0.35)
			decal(Ground.CRACKS, goal, 1.9, YELLOW, 1.0, Color(0.16, 0.1, 0.06), 0.15)
			decal(Ground.WAVE, goal, 2.4, YELLOW, 0.5, Color.WHITE, 0.15)
			shake(goal, 0.6)
		"schleuder1": # Dauerfeuer: Patronengurt aus Kieseln läuft einmal um die Figur
			for i in 10:
				var pebble := piece(&"rock", bright(YELLOW, 1.3))
				play(pebble, 0.55, func(t: float) -> void:
					var turn := TAU * (i / 10.0 + t * 1.2)
					pebble.position = feet + Vector3(sin(turn), 0.0, cos(turn)) * lerpf(1.6, 0.6, t) + Vector3.UP * (0.4 + t)
					pebble.scale = Vector3.ONE * 0.17 * (1.0 - t * 0.7))
			decal(Ground.WAVE, feet, 1.6, YELLOW, 0.4)
		"schleuder2": # Hechtrolle: Staub und Blätter entlang der Rolle
			for i in 5:
				var at := feet.lerp(goal, i / 4.0)
				var puff := piece(&"ball", lit(Color(0.86, 0.8, 0.66)))
				puff.position = at + Vector3.UP * 0.25
				play(puff, 0.4, func(t: float) -> void: puff.scale = Vector3.ONE * maxf(0.01, 0.42 * sin(PI * minf(1.0, 0.2 + t * 0.8))), 0.04 * i)
			_fx.splinters(goal, ability.color, 8, 0.6)
		"pflaster0": # Heilwelle: grünes Band im Bogen, Kreuze steigen auf
			_arc_light(feet + Vector3.UP * 0.6, goal + Vector3.UP * 0.4, HEAL)
			decal(Ground.WAVE, goal, 1.8, HEAL, 0.6)
			rise(&"cross", bright(HEAL, 1.4), goal + Vector3.UP * 0.5, 6, 0.8, 1.9, 0.9, 0.34)
		"pflaster3": # Hymne: goldene Wellen und Noten
			for i in 3:
				decal(Ground.WAVE, feet, ability.radius * (1.0 - 0.2 * i), YELLOW, 0.8, Color.WHITE, 0.16 * i)
			rise(&"note", bright(YELLOW, 1.5), feet + Vector3.UP * 0.6, 9, 2.6, 2.4, 1.2, 0.42)
		_:
			if ability.targeting == AbilityDef.Targeting.SELF:
				decal(Ground.WAVE, feet, maxf(ability.radius, 1.4), ability.color, 0.5)
			elif ability.is_jump():
				_arc_light(feet, goal, ability.color)
				decal(Ground.WAVE, goal, maxf(ability.radius, 1.2), ability.color, 0.45)
			elif ability.targeting == AbilityDef.Targeting.UNIT:
				beam(feet + Vector3.UP * 1.3, goal + Vector3.UP * 1.1, ability.color, 0.2, 0.25)
				decal(Ground.WAVE, goal, 1.4, ability.color, 0.45)


## Mündungsblitz und Geschoss eines Zaubers. Bewegt wird der zurückgegebene Knoten von der Arena, er fliegt nach -z.
func projectile(key: String, ability: AbilityDef, origin: Vector3, dir: Vector3) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.look_at_from_position(origin, origin + dir)
	flash(origin + dir * 0.5, 0.5, ability.color, 0.14)
	var width := maxf(0.3, ability.radius)
	# Bodenschatten in voller Breite: So sieht man, wen es trifft
	var lane := ground_quad(Ground.ZONE, ability.color, width)
	lane.position.y = -origin.y + 0.07
	lane.material_override.set_shader_parameter(&"progress", 1.0)
	lane.material_override.set_shader_parameter(&"alpha", 0.55)
	node.add_child(lane)
	var body: MeshInstance3D
	var spin := Vector3(0, 0, 6.0)
	var trail := &"ball"
	var trail_material: Material = bright(ability.color, 1.5)
	var trail_size := width * 0.55
	match key:
		"zunder0":
			body = piece(&"ball", bright(Color(1.0, 0.75, 0.3), 2.2), width * 0.75)
			var tail := piece(&"flame", bright(FIRE, 1.7), width * 1.5)
			tail.rotation.x = PI / 2.0 # Flamme zeigt nach hinten
			node.add_child(tail)
		"brocken0":
			body = piece(&"shield", null, 0.95)
			spin = Vector3(0, 14.0, 0)
			trail_material = bright(STEEL, 1.0)
			trail_size = 0.2
		"schleuder0":
			body = piece(&"spike", bright(ability.color.lightened(0.3), 1.6), 1.0)
			spin = Vector3(0, 0, 18.0)
			trail_size = 0.24
		"schleuder3":
			body = piece(&"rock", lit(ROCK.lightened(0.2)), ability.radius * 1.15)
			spin = Vector3(-13.0, 0, 0)
			trail = &"rock"
			trail_material = lit(Color(0.78, 0.7, 0.58))
			trail_size = 0.4
		"pflaster2":
			body = piece(&"ring", bright(VIOLET, 1.7), 0.62)
			spin = Vector3(0, 0, 11.0)
			trail = &"ring"
			trail_material = bright(VIOLET, 1.2)
			trail_size = 0.34
		_:
			body = piece(&"ball", bright(ability.color, 2.0), width * 0.8)
	node.add_child(body)
	var size := body.scale.x
	var clock := [0.0, Time.get_ticks_msec()]
	# Lebt so lange wie das Geschoss: Die Arena gibt node frei, damit verschwindet auch body
	play(body, 6.0, func(t: float) -> void:
		var age := t * 6.0
		body.basis = Basis.from_euler(spin * age) * Basis.from_scale(Vector3.ONE * size)
		if age - clock[0] >= 0.035 and _live.size() < MAX_LIVE - 40:
			clock[0] = age
			_trail(node, trail, trail_material, trail_size, 0.26))
	return node


## Geschoss am Ende: getroffen oder verpufft.
func projectile_end(key: String, at: Vector3, color: Color, hit: bool) -> void:
	var chest := Vector3(at.x, 1.0, at.z)
	if not hit:
		_fx.dust(chest, 0.6, color.lightened(0.3))
		return
	star(chest + Vector3.UP * 0.3, 1.3, color)
	decal(Ground.WAVE, at, 1.4, color, 0.4)
	match key:
		"zunder0":
			flash(chest, 1.1, FIRE)
			_fx.splinters(chest, FIRE, 16, 1.0)
			decal(Ground.EMBER, at, 1.1, FIRE, 1.1, Color(0.12, 0.08, 0.07))
		"brocken0":
			_fx.splinters(chest, STEEL, 10, 0.9)
		"schleuder0":
			_fx.splinters(chest, color, 12, 1.0)
		"schleuder3":
			_fx.splinters(chest, ROCK, 26, 1.5)
			_fx.dust(at, 2.0)
			decal(Ground.CRACKS, at, 2.2, YELLOW, 1.0, Color(0.15, 0.1, 0.08))
			shake(at, 0.8)
		"pflaster2":
			for i in 3:
				decal(Ground.WAVE, at, 1.5 - 0.3 * i, VIOLET, 0.4, Color.WHITE, 0.08 * i)


## Fläche, die nach `total` Sekunden wirkt. hostile: Das trifft mich oder mein Team.
func warn(key: String, at: Vector3, radius: float, total: float, color: Color, hostile: bool) -> void:
	var tint := HOSTILE if hostile else color
	var zone := ground_quad(Ground.DANGER if hostile else Ground.ZONE, tint, radius, Color(1.0, 0.92, 0.7), 0.08)
	zone.position += Vector3(at.x, 0.0, at.z)
	var mat: ShaderMaterial = zone.material_override
	play(zone, total + 0.06, func(t: float) -> void: mat.set_shader_parameter(&"progress", t), 0.0, true)
	if key != "zunder3":
		return
	# Meteor: fällt genau so lange, wie gewarnt wird
	var rock := piece(&"meteor", null, 1.0)
	var clock := [0.0]
	play(rock, total, func(t: float) -> void:
		var from := Vector3(at.x - 7.0, 17.0, at.z - 9.0)
		rock.position = from.lerp(Vector3(at.x, 0.8, at.z), t * t)
		rock.rotation = Vector3(t * 5.0, t * 3.0, 0.0)
		rock.scale = Vector3.ONE * radius * 0.4
		if t - clock[0] > 0.03 and t > 0.25:
			clock[0] = t
			_trail(rock, &"ball", bright(FIRE, 1.7), radius * 0.28, 0.4), 0.0, true)


## Die Fläche wirkt.
func area(key: String, at: Vector3, radius: float, color: Color) -> void:
	match key:
		"zunder1": # Glutfeld: der Boden brennt kurz
			decal(Ground.EMBER, at, radius, Color(1.0, 0.5, 0.12), 1.7, Color(0.16, 0.09, 0.07))
			for i in 9:
				var spot := at + Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * radius * 0.88 * sqrt((i + 0.5) / 9.0)
				var flame := piece(&"flame", bright(FIRE if i % 2 == 0 else YELLOW, 1.5))
				flame.position = spot
				play(flame, 0.75, func(t: float) -> void:
					var tall := (0.75 + 0.25 * sin(t * 24.0 + i)) * sin(PI * minf(1.0, 0.12 + t * 0.88))
					flame.scale = Vector3(0.62, maxf(0.01, 1.05 * tall), 0.62), 0.02 * i)
		"zunder3": # Meteor: Einschlag
			flash(at + Vector3.UP * 0.6, radius * 0.36, Color(1.0, 0.8, 0.45), 0.16)
			decal(Ground.CRACKS, at, radius, FIRE, 1.9, Color(0.1, 0.07, 0.06))
			decal(Ground.WAVE, at, radius * 1.05, YELLOW, 0.5)
			_slabs(at, radius * 0.75, 12, ROCK.darkened(0.25), 0.7)
			_fx.splinters(at + Vector3.UP * 0.4, FIRE, 30, 1.9)
			_fx.dust(at, 2.0, Color(0.5, 0.42, 0.38))
			shake(at, 1.3)
		"pflaster1": # Schutzkuppel
			var dome := piece(&"dome", shield_material(color, 9.0))
			var mat: ShaderMaterial = dome.material_override
			dome.position = at
			play(dome, 0.95, func(t: float) -> void:
				dome.scale = Vector3.ONE * radius * (0.4 + 0.6 * minf(1.0, t * 5.0))
				mat.set_shader_parameter(&"hit", maxf(0.0, 0.5 - t * 2.5))
				mat.set_shader_parameter(&"open", maxf(0.0, t * 2.0 - 1.0)))
			decal(Ground.WAVE, at, radius, color, 0.6)
		_:
			decal(Ground.WAVE, at, radius, color, 0.5)
			flash(at + Vector3.UP * 0.5, minf(1.0, radius * 0.3), color)


# --- Grundangriffe, Stufen, Tod ------------------------------------------------------------------------

## Geschoss eines Grundangriffs, jedes Kaliber anders. kind: Champion-ID oder „turm“.
func shot(kind: String, color: Color) -> Node3D:
	match kind:
		"zunder":
			return piece(&"ball", bright(Color(1.0, 0.62, 0.2), 2.0), 0.28)
		"schleuder":
			return piece(&"rock", bright(Color(0.9, 0.95, 0.75), 1.2), 0.26)
		"pflaster":
			return piece(&"note", bright(Color(1.0, 0.72, 0.9), 1.6), 0.5)
		"turm":
			return piece(&"star", bright(color, 2.2), 0.75)
	return piece(&"ball", bright(color, 2.0), 0.26)


func melee_hit(at: Vector3, color: Color) -> void:
	star(at, 0.85, color, 0.2)


func level_up(at: Vector3) -> void:
	var feet := Vector3(at.x, 0.0, at.z)
	decal(Ground.WAVE, feet, 1.9, YELLOW, 0.7)
	beam(feet, feet + Vector3.UP * 4.0, YELLOW, 0.45, 0.45)
	rise(&"arrow", bright(YELLOW, 1.5), feet + Vector3.UP * 0.4, 5, 0.85, 2.0, 0.9, 0.36)


func heal(at: Vector3, big := false) -> void:
	rise(&"cross", bright(HEAL, 1.4), at + Vector3.UP * 0.6, 5 if big else 2, 0.7, 1.7, 0.8, 0.34 if big else 0.24)
	if big:
		decal(Ground.WAVE, at, 1.6, HEAL, 0.5)


func died(at: Vector3, color: Color) -> void:
	var feet := Vector3(at.x, 0.0, at.z)
	decal(Ground.WAVE, feet, 2.0, color, 0.6)
	star(feet + Vector3.UP * 1.0, 1.5, Color.WHITE, 0.25)
	_fx.splinters(feet + Vector3.UP * 0.8, color, 18, 1.1)


func minion_died(at: Vector3, color: Color) -> void:
	_fx.splinters(Vector3(at.x, 0.6, at.z), color, 8, 0.7)


func respawn(at: Vector3, color: Color) -> void:
	var feet := Vector3(at.x, 0.0, at.z)
	beam(feet, feet + Vector3.UP * 7.0, color, 0.9, 0.6)
	decal(Ground.WAVE, feet, 1.8, color, 0.7)


## Klick auf den Boden: Pfeile laufen zusammen.
func click(at: Vector3, attack := false) -> void:
	var color := HOSTILE if attack else HEAL
	var ring := ground_quad(Ground.ZONE, color, 0.55, Color.WHITE, 0.09)
	ring.position += Vector3(at.x, 0.0, at.z)
	var mat: ShaderMaterial = ring.material_override
	play(ring, 0.35, func(t: float) -> void:
		ring.scale = Vector3(1.0, 1.0, 1.0) * (0.75 - 0.5 * t)
		mat.set_shader_parameter(&"alpha", 1.0 - t * t))


func structure_falls(at: Vector3, color: Color, core: bool) -> void:
	var feet := Vector3(at.x, 0.0, at.z)
	flash(feet + Vector3.UP * 2.4, 2.6 if core else 1.4, color.lightened(0.4), 0.35)
	for i in (3 if core else 2):
		decal(Ground.WAVE, feet, (9.0 if core else 5.0) - 1.6 * i, color, 0.9, Color.WHITE, 0.14 * i)
	_fx.dust(feet, 2.2 if core else 1.8, Color(0.72, 0.68, 0.72))
	_fx.splinters(feet + Vector3.UP * 2.0, color, 36, 2.4 if core else 1.7)
	if core:
		beam(feet, feet + Vector3.UP * 24.0, color.lightened(0.3), 2.2, 0.9)
		decal(Ground.CRACKS, feet, 5.5, color, 3.5, Color(0.1, 0.08, 0.1))
	shake(at, 2.0 if core else 1.4)


# --- Bausteine der Zauber --------------------------------------------------------------------------------

## Steinplatten springen ringsum aus dem Boden und sinken zurück.
func _slabs(at: Vector3, radius: float, count: int, color: Color, life: float) -> void:
	for i in count:
		var turn := TAU * i / count + 0.2 * (i % 2)
		var way := Vector3(sin(turn), 0.0, cos(turn))
		var slab := piece(&"slab", lit(color.lightened(0.06 * (i % 3))))
		slab.rotation = Vector3(0.5, turn, 0.0)
		play(slab, life, func(t: float) -> void:
			var up := sin(PI * minf(1.0, sqrt(t)))
			slab.position = at + way * radius * (0.8 + 0.25 * t) + Vector3.UP * (up * 0.55 - 0.35)
			slab.scale = Vector3(0.9, 1.0 + 0.3 * (i % 2), 0.9) * maxf(0.01, 1.0 - pow(t, 5.0)))


func _arc_rocks(from: Vector3, to: Vector3, color: Color) -> void:
	for i in 6:
		var rock := piece(&"rock", lit(color.darkened(0.06 * (i % 3))))
		play(rock, 0.34, func(t: float) -> void:
			var k := clampf(t * 1.2 - 0.04 * i, 0.0, 1.0)
			rock.position = from.lerp(to, k) + Vector3.UP * (sin(PI * k) * 2.6 + 0.3) + Vector3(0.0, 0.0, 0.25 * (i - 2.5))
			rock.rotation = Vector3(t * 9.0, i, 0.0)
			rock.scale = Vector3.ONE * (0.26 + 0.08 * (i % 3)))


func _arc_light(from: Vector3, to: Vector3, color: Color) -> void:
	var last := from
	for i in 7:
		var k := (i + 1) / 7.0
		var next := from.lerp(to, k) + Vector3.UP * sin(PI * k) * 1.6
		beam(last, next, color, 0.1 + 0.12 * k, 0.24 + 0.03 * i)
		last = next


## Alle Formen einmal bauen; danach teilen sich alle Zauber diese Netze.
func _build_meshes() -> void:
	_meshes[&"ball"] = _poly(func(p: LowPoly) -> void: p.rock(Vector3.ONE, Vector3.ZERO, Color.WHITE, 0.0, 9))
	_meshes[&"rock"] = _poly(func(p: LowPoly) -> void: p.rock(Vector3(1.0, 0.85, 0.95), Vector3.ZERO, Color.WHITE, 0.24, 7))
	_meshes[&"flame"] = _poly(func(p: LowPoly) -> void:
		p.cone(0.42, 0.0, 1.2, Vector3.ZERO, Color.WHITE, 6)
		p.cone(0.26, 0.0, 0.8, Vector3(0.24, 0, 0.1), Color.WHITE, 5, Vector3(0.1, 0, -0.25)))
	_meshes[&"drop"] = _poly(func(p: LowPoly) -> void:
		p.cone(0.0, 0.42, 0.4, Vector3(0, -0.4, 0), Color.WHITE, 6)
		p.cone(0.42, 0.0, 0.9, Vector3.ZERO, Color.WHITE, 6))
	_meshes[&"slab"] = _poly(func(p: LowPoly) -> void:
		p.block(Vector3(0.62, 0.9, 0.2), Vector3.ZERO, Color.WHITE)
		p.block(Vector3(0.4, 0.3, 0.18), Vector3(0.05, 0.55, 0), Color(0.93, 0.93, 0.93), Vector3(0, 0, 0.3)))
	_meshes[&"rod"] = _poly(func(p: LowPoly) -> void: p.block(Vector3.ONE, Vector3.ZERO, Color.WHITE))
	_meshes[&"spike"] = _poly(func(p: LowPoly) -> void: # fliegt nach -z
		p.cone(0.24, 0.0, 0.7, Vector3(0, 0, -0.2), Color.WHITE, 5, Vector3(-PI / 2.0, 0, 0))
		p.cone(0.24, 0.0, 1.5, Vector3(0, 0, -0.2), Color.WHITE, 5, Vector3(PI / 2.0, 0, 0)))
	_meshes[&"star"] = _poly(func(p: LowPoly) -> void:
		for i in 8:
			var a := TAU * i / 8.0
			p.cone(0.13, 0.0, 1.0 if i % 2 == 0 else 0.6, Vector3.ZERO, Color.WHITE, 4, Vector3(0, 0, a))
		p.rock(Vector3.ONE * 0.26, Vector3.ZERO, Color.WHITE, 0.0, 6))
	_meshes[&"ring"] = _poly(func(p: LowPoly) -> void:
		for i in 14:
			var a := TAU * i / 14.0
			p.block(Vector3(0.48, 0.14, 0.14), Vector3(cos(a), sin(a), 0), Color.WHITE, Vector3(0, 0, a + PI / 2.0)))
	_meshes[&"arc"] = _poly(func(p: LowPoly) -> void: # liegender Klingenbogen mit Radius 1, hinten spitz
		for i in 12:
			var a := PI * 0.95 * i / 12.0
			var b := PI * 0.95 * (i + 1) / 12.0
			var wide_a := 0.02 + 0.2 * i / 12.0
			var wide_b := 0.02 + 0.2 * (i + 1) / 12.0
			var out_a := Vector3(cos(a), 0, sin(a))
			var out_b := Vector3(cos(b), 0, sin(b))
			p.quad(out_a * (1.0 - wide_a), out_a, out_b, out_b * (1.0 - wide_b), Color.WHITE)
			p.quad(out_b * (1.0 - wide_b), out_b, out_a, out_a * (1.0 - wide_a), Color.WHITE))
	_meshes[&"cross"] = _poly(func(p: LowPoly) -> void:
		p.block(Vector3(0.34, 1.0, 0.26), Vector3.ZERO, Color.WHITE)
		p.block(Vector3(1.0, 0.34, 0.26), Vector3.ZERO, Color.WHITE))
	_meshes[&"note"] = _poly(func(p: LowPoly) -> void:
		p.rock(Vector3(0.26, 0.2, 0.12), Vector3(-0.3, -0.45, 0), Color.WHITE, 0.0, 7)
		p.rock(Vector3(0.26, 0.2, 0.12), Vector3(0.35, -0.35, 0), Color.WHITE, 0.0, 7)
		p.block(Vector3(0.09, 0.95, 0.09), Vector3(-0.09, 0.02, 0), Color.WHITE)
		p.block(Vector3(0.09, 0.95, 0.09), Vector3(0.56, 0.12, 0), Color.WHITE)
		p.block(Vector3(0.76, 0.2, 0.1), Vector3(0.23, 0.52, 0), Color.WHITE, Vector3(0, 0, 0.15)))
	_meshes[&"arrow"] = _poly(func(p: LowPoly) -> void:
		p.block(Vector3(0.72, 0.24, 0.2), Vector3(-0.2, 0.0, 0), Color.WHITE, Vector3(0, 0, 0.75))
		p.block(Vector3(0.72, 0.24, 0.2), Vector3(0.2, 0.0, 0), Color.WHITE, Vector3(0, 0, -0.75)))
	_meshes[&"shield"] = _poly(func(p: LowPoly) -> void:
		p.cone(0.75, 0.62, 0.12, Vector3(0, -0.06, 0), Color(0.55, 0.62, 0.74), 10)
		p.cone(0.8, 0.8, 0.07, Vector3(0, -0.09, 0), Color(0.95, 0.75, 0.28), 10)
		p.cone(0.22, 0.12, 0.14, Vector3(0, 0.05, 0), Color(0.95, 0.75, 0.28), 8))
	_meshes[&"sword"] = _poly(func(p: LowPoly) -> void: # Spitze unten im Ursprung
		p.cone(0.0, 0.36, 0.6, Vector3.ZERO, Color(1.0, 0.95, 0.75), 4)
		p.block(Vector3(0.5, 2.3, 0.16), Vector3(0, 1.7, 0), Color(1.0, 0.93, 0.7))
		p.block(Vector3(0.14, 2.3, 0.22), Vector3(0, 1.7, 0), Color(1.0, 0.8, 0.35))
		p.block(Vector3(1.4, 0.24, 0.3), Vector3(0, 2.95, 0), Color(0.95, 0.68, 0.2))
		p.block(Vector3(0.2, 0.8, 0.2), Vector3(0, 3.4, 0), Color(0.5, 0.2, 0.18))
		p.rock(Vector3.ONE * 0.22, Vector3(0, 3.9, 0), Color(0.95, 0.68, 0.2), 0.0, 6))
	_meshes[&"meteor"] = _poly(func(p: LowPoly) -> void:
		p.rock(Vector3.ONE, Vector3.ZERO, Color(0.3, 0.2, 0.18), 0.22, 8)
		for i in 7:
			var way := Vector3(sin(i * 2.4), cos(i * 1.7), cos(i * 2.4)).normalized()
			p.rock(Vector3.ONE * 0.34, way * 0.78, Color(1.0, 0.45, 0.12), 0.1, 5))
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	dome.radial_segments = 28
	dome.rings = 14
	_meshes[&"dome"] = dome


func _poly(build: Callable) -> Mesh:
	var poly := LowPoly.new(17)
	build.call(poly)
	var holder := Node3D.new() # nie im Baum: gebraucht wird nur das Netz
	var mesh := poly.commit(holder, false).mesh
	holder.free()
	return mesh
