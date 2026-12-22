extends Node3D
## Vorrat für kurze Effekte: Splitter, Staub, Konfetti und Lichtring. Die Knoten entstehen einmal beim Laden und
## werden wiederverwendet; höchstens MAX Effekte laufen zugleich, danach verdrängt der neue den ältesten. So
## bleibt es auch mit zwölf Spielern auf schwachen Rechnern flüssig. Nur Optik, ohne Ton.
##
##   const Fx := preload("res://minigames/shared/fx.gd")
##   _fx = Fx.of(self)                                    # in setup(); mehrfach gerufen = derselbe Vorrat
##   _fx.splinters(stelle, Color.SADDLE_BROWN)
##   _fx.dust(stelle)
##   _fx.ring(stelle, Color.GOLD, 2.5)
##   _fx.confetti(stelle, [Color.RED, Color.WHITE])
##
## Alle Lagen in Weltkoordinaten. Auf dem dedizierten Server ist alles folgenlos.

const RingShader := preload("res://minigames/shared/fx_ring.gdshader")
const MAX := 12
const RING_TIME := 0.7
const PAPER: Array[Color] = [Color(1.0, 0.82, 0.25), Color(0.95, 0.35, 0.4), Color(0.35, 0.7, 1.0), Color(0.5, 0.9, 0.45),
	Color(0.75, 0.5, 1.0)]

var _slots: Array = [] # { "particles", "ring", "material", "left", "ring_left", "born" }
var _count := 0

static var _meshes: Dictionary = {}
static var _shrink: Curve
static var _puff: Curve


## Der Vorrat eines Minispiels; legt ihn beim ersten Mal an.
static func of(game: Node) -> Node3D:
	var found := game.get_node_or_null(^"Fx")
	if found:
		return found
	var fx: Node3D = new()
	fx.name = "Fx"
	fx.top_level = true # Lagen in der Welt, egal wo das Spiel steht
	game.add_child(fx)
	return fx


func _ready() -> void:
	set_process(false)
	if NetworkManager.is_dedicated_server():
		return
	_make_shared()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	for i in MAX:
		var particles := CPUParticles3D.new()
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 1.0
		particles.mesh = _meshes["splinter"]
		particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(particles)
		var ring_node := MeshInstance3D.new()
		var material := ShaderMaterial.new()
		material.shader = RingShader
		ring_node.mesh = plane
		ring_node.material_override = material
		ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_node.visible = false
		add_child(ring_node)
		_slots.append({ "particles": particles, "ring": ring_node, "material": material, "left": 0.0, "ring_left": 0.0, "born": 0 })


## Eckige Brocken fliegen weg und fallen. power 1 = etwa 2 m weit.
func splinters(at: Vector3, color: Color, amount := 14, power := 1.0) -> void:
	var p := _start("splinter", at, amount, 0.8)
	if p == null:
		return
	p.color = color
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 2.5 * power
	p.initial_velocity_max = 6.0 * power
	p.gravity = Vector3(0, -14, 0)
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.scale_amount_curve = _shrink
	p.restart()


## Staubwolke am Boden. size 1 = etwa 1,5 m breit.
func dust(at: Vector3, size := 1.0, color := Color(0.8, 0.74, 0.64)) -> void:
	var p := _start("puff", at, 10, 0.7)
	if p == null:
		return
	p.color = color
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = 1.2 * size
	p.initial_velocity_max = 2.6 * size
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 2.5 * size
	p.damping_max = 4.0 * size
	p.scale_amount_min = 0.7 * size
	p.scale_amount_max = 1.5 * size
	p.scale_amount_curve = _puff
	p.restart()


## Konfetti schießt hoch und trudelt herunter. colors leer = bunt.
func confetti(at: Vector3, colors: Array = [], amount := 36, power := 1.0) -> void:
	var p := _start("paper", at, amount, 2.6)
	if p == null:
		return
	var tones: Array = PAPER if colors.is_empty() else colors
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	for i in tones.size():
		offsets.append(float(i) / tones.size())
	ramp.offsets = offsets
	ramp.colors = PackedColorArray(tones)
	p.color_initial_ramp = ramp
	p.direction = Vector3.UP
	p.spread = 32.0
	p.initial_velocity_min = 4.0 * power
	p.initial_velocity_max = 8.5 * power
	p.gravity = Vector3(0, -4.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.angular_velocity_min = -350.0
	p.angular_velocity_max = 350.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _shrink
	p.restart()


## Lichtring breitet sich bis radius aus. up = Normale der Fläche (Standard: am Boden).
func ring(at: Vector3, color: Color, radius := 2.0, up := Vector3.UP) -> void:
	var slot := _take()
	if slot.is_empty():
		return
	slot["left"] = RING_TIME
	slot["ring_left"] = RING_TIME
	var node: MeshInstance3D = slot["ring"]
	var normal := up.normalized()
	var side := normal.cross(Vector3.FORWARD if absf(normal.z) < 0.9 else Vector3.RIGHT).normalized()
	node.global_transform = Transform3D(Basis(side, normal, side.cross(normal)) * Basis.from_scale(Vector3(radius, 1, radius)),
			at + normal * 0.05)
	slot["material"].set_shader_parameter(&"tint", color)
	slot["material"].set_shader_parameter(&"progress", 0.0)
	node.visible = true


## Zahl der gerade laufenden Effekte (nie mehr als MAX).
func active_count() -> int:
	return _slots.filter(func(slot: Dictionary) -> bool: return slot["left"] > 0.0).size()


func clear() -> void:
	for slot: Dictionary in _slots:
		_stop(slot)


func _process(delta: float) -> void:
	var busy := false
	for slot: Dictionary in _slots:
		if slot["left"] <= 0.0:
			continue
		slot["left"] -= delta
		if slot["ring_left"] > 0.0:
			slot["ring_left"] -= delta
			slot["material"].set_shader_parameter(&"progress", clampf(1.0 - slot["ring_left"] / RING_TIME, 0.0, 1.0))
		if slot["left"] <= 0.0:
			_stop(slot)
		else:
			busy = true
	set_process(busy)


func _stop(slot: Dictionary) -> void:
	slot["left"] = 0.0
	slot["ring_left"] = 0.0
	slot["ring"].visible = false
	slot["particles"].emitting = false
	slot["particles"].visible = false


## Freier Platz im Vorrat, sonst der am längsten laufende.
func _take() -> Dictionary:
	if _slots.is_empty():
		return {}
	var best: Dictionary = _slots[0]
	for slot: Dictionary in _slots:
		if slot["left"] <= 0.0:
			best = slot
			break
		if slot["born"] < best["born"]:
			best = slot
	_stop(best)
	_count += 1
	best["born"] = _count
	set_process(true)
	return best


## Richtet einen freien Platz ein. Danach die übrigen Werte setzen und ganz zuletzt restart(): Das würfelt alle
## Teilchen sofort aus, spätere Änderungen kämen nicht mehr an.
func _start(mesh: String, at: Vector3, amount: int, lifetime: float) -> CPUParticles3D:
	var slot := _take()
	if slot.is_empty():
		return null
	slot["left"] = lifetime + 0.1
	var p: CPUParticles3D = slot["particles"]
	p.amount = clampi(amount if Settings.quality > 0 else amount / 2, 1, 60)
	p.lifetime = lifetime
	p.mesh = _meshes[mesh]
	p.color = Color.WHITE
	p.color_initial_ramp = null
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.angular_velocity_min = 0.0
	p.angular_velocity_max = 0.0
	p.global_position = at
	p.visible = true
	return p


static func _make_shared() -> void:
	if not _meshes.is_empty():
		return
	# Beleuchtet bzw. unbeleuchtet mit Farben je Teilchen: beide Varianten kennt core/shader_warmup.gd
	var lit := StandardMaterial3D.new()
	lit.vertex_color_use_as_albedo = true
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var chip := BoxMesh.new()
	chip.size = Vector3(0.16, 0.1, 0.12)
	chip.material = lit
	var puff := SphereMesh.new()
	puff.radius = 0.2
	puff.height = 0.4
	puff.radial_segments = 7
	puff.rings = 4
	puff.material = lit
	var paper := BoxMesh.new()
	paper.size = Vector3(0.13, 0.015, 0.09)
	paper.material = plain
	_meshes = { "splinter": chip, "puff": puff, "paper": paper }
	_shrink = Curve.new()
	_shrink.add_point(Vector2(0, 1))
	_shrink.add_point(Vector2(0.65, 1))
	_shrink.add_point(Vector2(1, 0))
	_puff = Curve.new()
	_puff.add_point(Vector2(0, 0.35))
	_puff.add_point(Vector2(0.3, 1))
	_puff.add_point(Vector2(1, 0))
