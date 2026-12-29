extends Node3D
## Was gerade auf einem Champion liegt, direkt an der Figur zu sehen: Teamring mit Blickrichtung, Schutzhülle (bei Brocken
## Steinplatten), Sterne beim Betäuben, Ranken beim Festhalten, Eisring beim Verlangsamen, laufende Winkel bei
## Dauerfeuer und Tempo, rote Tropfen beim Blutdurst. Hängt am Avatar und liest nur die Restzeiten der Einheit.
## Die Teile entstehen beim ersten Gebrauch und werden danach nur noch ein- und ausgeblendet.

const MobaFx := preload("res://minigames/liga_der_mongos/moba/moba_fx.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const RING_RADIUS := 0.85

var unit: MobaUnit
var avatar: PlayerAvatar
var fx: MobaFx
var color := Color.WHITE

var _ring: MeshInstance3D
var _parts: Dictionary = {} # Name -> Node3D
var _until: Dictionary = {} # Name -> Restzeit (Wirkungen, deren Dauer nur gemeldet wird)
var _time := 0.0


func setup(p_unit: MobaUnit, p_avatar: PlayerAvatar, p_fx: MobaFx, p_color: Color, own: bool) -> void:
	unit = p_unit
	avatar = p_avatar
	fx = p_fx
	color = p_color
	_time = unit.id * 0.37
	_ring = fx.ground_quad(MobaFx.Ground.TEAM, color, RING_RADIUS + (0.12 if own else 0.0), Color.WHITE, 0.1)
	_ring.material_override.set_shader_parameter(&"progress", 0.85 if own else 0.0)
	add_child(_ring)


## Angriffstempo, Lebensraub und Heilung über Zeit meldet der Server nur einmal, die Zeit läuft hier.
func start(what: StringName, seconds: float) -> void:
	_until[what] = maxf(_until.get(what, 0.0), seconds)


func is_showing(what: StringName) -> bool:
	return _parts.has(what) and _parts[what].visible


func _process(delta: float) -> void:
	_time += delta
	visible = unit.alive and unit.def != null
	for what: StringName in _until:
		_until[what] = maxf(0.0, _until[what] - delta) if unit.alive else 0.0
	if not visible:
		return
	_ring.rotation.y = avatar.character.rotation.y if avatar.character else avatar.facing
	var stone: bool = unit.def.id == "brocken"
	_show(&"shield", unit.shield_left > 0.0 and unit.shield > 0.0)
	_show(&"plates", stone and unit.shield_left > 0.0 and unit.shield > 0.0)
	_show(&"stars", unit.stun_left > 0.0)
	_show(&"vines", unit.root_left > 0.0)
	_show(&"frost", unit.slow_left > 0.0)
	_show(&"haste", unit.haste_left > 0.0)
	_show(&"rapid", _until.get(&"rapid", 0.0) > 0.0)
	_show(&"blood", _until.get(&"blood", 0.0) > 0.0)
	if is_showing(&"plates"):
		_parts[&"plates"].rotation.y = _time * 1.4
	if is_showing(&"stars"):
		_parts[&"stars"].rotation.y = _time * 5.0
	if is_showing(&"blood"):
		_parts[&"blood"].rotation.y = -_time * 4.0
		_parts[&"blood"].position.y = 0.9 + 0.3 * sin(_time * 3.0)
	if is_showing(&"shield"):
		_parts[&"shield"].scale = Vector3(0.9, 1.2, 0.9) * (1.0 + 0.02 * sin(_time * 5.0))


func _show(what: StringName, on: bool) -> void:
	if not _parts.has(what):
		if not on:
			return
		_parts[what] = _make(what)
		add_child(_parts[what])
	_parts[what].visible = on


func _make(what: StringName) -> Node3D:
	match what:
		&"shield":
			var dome := fx.piece(&"dome", fx.shield_material(Color(0.55, 0.85, 1.0) if unit.def.id != "brocken" else Color(0.95, 0.82, 0.55), 5.0))
			dome.position.y = 0.95
			return dome
		&"plates":
			return _circle(&"slab", fx.lit(Color(0.7, 0.62, 0.5)), 5, 0.95, 0.75, 0.8)
		&"stars":
			return _circle(&"star", fx.bright(MobaFx.YELLOW, 1.8), 4, 0.55, 2.35, 0.26)
		&"blood":
			return _circle(&"drop", fx.bright(MobaFx.BLOOD, 1.5), 5, 0.75, 0.9, 0.2)
		&"vines":
			var ground := fx.ground_quad(MobaFx.Ground.VINES, MobaFx.VIOLET, 1.15, Color.WHITE, 0.12)
			for i in 3: # dazu Ringe um die Beine
				var ring := fx.piece(&"ring", fx.bright(MobaFx.VIOLET, 1.4), 0.5)
				ring.rotation.x = PI / 2.0
				ring.position.y = 0.3 + 0.32 * i
				var holder := Node3D.new()
				holder.scale = Vector3.ONE / ground.scale.x
				holder.scale.y = 1.0
				ground.add_child(holder)
				holder.add_child(ring)
			return ground
		&"frost":
			var ice := fx.ground_quad(MobaFx.Ground.WAVE, Color(0.55, 0.85, 1.0), 1.15, Color.WHITE, 0.11)
			ice.material_override.set_shader_parameter(&"progress", 0.5)
			return ice
		&"haste":
			return fx.ground_quad(MobaFx.Ground.CHEVRONS, Color(0.6, 0.95, 1.0), 1.25, Color.WHITE, 0.12)
	return fx.ground_quad(MobaFx.Ground.CHEVRONS, MobaFx.YELLOW, 1.4, Color.WHITE, 0.13) # rapid


func _circle(mesh: StringName, material: Material, count: int, radius: float, height: float, size: float) -> Node3D:
	var node := Node3D.new()
	node.position.y = height
	for i in count:
		var turn := TAU * i / count
		var part := fx.piece(mesh, material, size)
		part.position = Vector3(sin(turn), 0.0, cos(turn)) * radius
		part.rotation.y = turn
		node.add_child(part)
	return node
