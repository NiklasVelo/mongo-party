extends Node3D
## Effekte von Mongo Fighters: Funken und Zahl beim Treffer, Lichtring bei schweren Treffern und K.o., Staub bei der
## Landung, Bodenwelle und der Farbschweif an Faust, Fuß und Klinge. Nur Optik und Ton, kennt keine Regeln.
## Gibt es nur auf Rechnern mit Bild.

const Fx := preload("res://minigames/shared/fx.gd")
const FighterView := preload("res://minigames/mongo_fighters/fighter_view.gd")
const TagScene := preload("res://core/character/character.tscn")

## So lange steht das Bild beider Kämpfer nach einem Treffer still (die Rechnung läuft weiter).
const HOLD_BLOCK := 0.03
const HOLD_LIGHT := 0.05
const HOLD_HEAVY := 0.1
const HOLD_KO := 0.25
## Unter diesem Tempo (m/s nach unten) staubt eine Landung nicht.
const DUST_FALL := 3.0

var _pool: Node3D
var _tag: Label3D


func _init() -> void:
	name = "FighterFx"


func setup(game: Node, views: Array) -> void:
	_pool = Fx.of(game)
	var figure := TagScene.instantiate()
	_tag = figure.get_node("Model/NameTag").duplicate()
	figure.free()
	for view: FighterView in views:
		var trail := Trail.new()
		trail.view = view
		add_child(trail)


func _exit_tree() -> void:
	if _tag:
		_tag.free()
		_tag = null


static func hold_time(blocked: bool, heavy: bool, ko: bool) -> float:
	if ko:
		return HOLD_KO
	if blocked:
		return HOLD_BLOCK
	return HOLD_HEAVY if heavy else HOLD_LIGHT


## Treffer an der Stelle at. watched = in der gezeigten Arena (nur dort Ringe, der Vorrat ist klein).
func hit(at: Vector3, damage: float, blocked: bool, heavy: bool, ko: bool, watched: bool) -> void:
	spark(at, Color(0.5, 0.8, 1.0) if blocked else Color(1.0, 0.85, 0.3), 0.6 if blocked else (1.4 if heavy or ko else 1.0))
	_number(at, damage, blocked)
	if watched and (ko or (heavy and not blocked)):
		_pool.ring(at, Color(PartyTheme.GOLD, 0.7) if ko else Color(1.0, 0.95, 0.8, 0.8), 1.5 if ko else 1.0, Vector3.BACK)


## Figur ist gelandet (Signal der FighterView).
func landing(view: FighterView, fall: float, ko: bool) -> void:
	if fall < DUST_FALL and not ko:
		return
	var at := view.global_position + Vector3(0, 0.08, 0.25)
	_pool.dust(at, 1.3 if ko else clampf(fall / 11.0, 0.45, 0.9))
	Sfx.play("landung", -4.0 if ko else -14.0, 0.1, null, 0.8 if ko else 1.1)


func spark(pos: Vector3, color: Color, size: float) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = 14
	particles.lifetime = 0.35
	particles.explosiveness = 1.0
	particles.direction = Vector3(0, 1, 0)
	particles.spread = 180.0
	particles.initial_velocity_min = 3.0 * size
	particles.initial_velocity_max = 7.0 * size
	particles.gravity = Vector3(0, -6, 0)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14) * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	particles.mesh = quad
	particles.color = color
	add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


func _number(pos: Vector3, damage: float, blocked: bool) -> void:
	var tag: Label3D = _tag.duplicate()
	tag.text = ("%d" % roundi(damage)) if damage >= 1.0 else ""
	tag.modulate = Color(0.6, 0.85, 1.0) if blocked else Color(1.0, 0.9, 0.3)
	tag.font_size = 64
	add_child(tag)
	tag.global_position = pos + Vector3(0, 0.4, 0)
	var tween := tag.create_tween()
	tween.tween_property(tag, "global_position", pos + Vector3(0, 1.4, 0), 0.7)
	tween.parallel().tween_property(tag, "modulate:a", 0.0, 0.7)
	tween.tween_callback(tag.queue_free)


## Bodenwelle des Erdbebens.
func wave(pos: Vector3, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 0.08
	ring.mesh = cylinder
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.lightened(0.3), 0.7)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3(0.3, 1.0, 0.3)
	var tween := ring.create_tween()
	tween.set_parallel()
	tween.tween_property(ring, "scale", Vector3(3.6, 1.0, 1.6), 0.35)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ring.queue_free)


## Farbschweif eines Kämpfers: merkt sich, wo Faust, Fuß oder Klinge eben waren, und spannt dazwischen ein Band in
## der Farbe des Helden. In einer Trefferpause bleibt er mit stehen.
class Trail extends MeshInstance3D:
	const LIFE := 0.13
	const SMOOTH := 4 # Zwischenstücke je Bild, sonst wird ein schneller Schwung eckig

	var view: FighterView
	var _lines: Dictionary = {} # Glied -> Array von [innen, außen, Alter]
	var _surface := ImmediateMesh.new()
	var _probe := 3 # die ersten Bilder ein winziges Dreieck, damit der Shader beim Laden übersetzt wird

	func _init() -> void:
		mesh = _surface
		top_level = true
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		process_priority = 20 # nach der FighterView
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.4, 1.4, 1.4) # über 1: glüht
		material_override = mat

	func _process(delta: float) -> void:
		_surface.clear_surfaces()
		if _probe > 0:
			_probe -= 1
			_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			for corner: Vector3 in [Vector3.ZERO, Vector3(0.002, 0, 0), Vector3(0, 0.002, 0)]:
				_surface.surface_set_color(Color(1, 1, 1, 0.01))
				_surface.surface_add_vertex(view.global_position + Vector3(0, 1, 0) + corner)
			_surface.surface_end()
		if not view.is_held():
			for limb: String in _lines.keys():
				var old: Array = _lines[limb]
				for point: Array in old:
					point[2] += delta
				while not old.is_empty() and old[0][2] > LIFE:
					old.pop_front()
				if old.is_empty():
					_lines.erase(limb)
			for limb: String in view.swinging_limbs():
				var edge := view.limb_edge(limb)
				(_lines.get_or_add(limb, []) as Array).append([edge[0], edge[1], 0.0])
		var special := view.move_key == "special"
		var strength := 0.62 if special or view.move_key == "heavy" else 0.45
		var color: Color = view.hero.accent
		for points: Array in _lines.values():
			if points.size() > 1:
				_ribbon(points, color, strength)

	func _ribbon(points: Array, color: Color, strength: float) -> void:
		_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in points.size() - 1:
			var before: Array = points[maxi(i - 1, 0)]
			var a: Array = points[i]
			var b: Array = points[i + 1]
			var after: Array = points[mini(i + 2, points.size() - 1)]
			for step in SMOOTH + (1 if i == points.size() - 2 else 0):
				var f := float(step) / SMOOTH
				var fade := strength * pow(1.0 - clampf(lerpf(a[2], b[2], f) / LIFE, 0.0, 1.0), 1.3)
				_surface.surface_set_color(Color(color, 0.0))
				_surface.surface_add_vertex((a[0] as Vector3).cubic_interpolate(b[0], before[0], after[0], f))
				_surface.surface_set_color(Color(color.lightened(0.2), fade))
				_surface.surface_add_vertex((a[1] as Vector3).cubic_interpolate(b[1], before[1], after[1], f))
		_surface.surface_end()
