extends Node3D
## Ein Kunde des Mongo-Imbiss (nur Bild): kleine Blockfigur mit Beinen, die zu ihrem Platz in der
## Schlange läuft. Der vorderste Kunde zeigt eine Sprechblase mit seiner Bestellung; deren Leiste
## hat die Farbe der Geduld (grün, gelb, rot). Wer geht, läuft zum Rand und verschwindet.

const Stand := preload("res://minigames/mongo_imbiss/imbiss_stand.gd")
const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

const SPEED := 6.5
const BUBBLE_HEIGHT := 1.8
## Die Blase erscheint erst, wenn er (fast) an seinem Platz steht.
const BUBBLE_NEAR := 1.2

## Wohin er gerade läuft.
var target := Vector3.ZERO
## In so vielen Sekunden soll er dort sein (der Server lässt ihn erst dann bedienen).
var arrive_in := 0.0
## Geht er (läuft zum Rand und verschwindet dort)?
var leaving := false
## Seine ganze Bestellung (leer, solange er nicht vorn steht)
var order := PackedInt32Array()
var _legs: Array[Node3D] = []
var _body: Node3D
var _bubble: Node3D
var _bubble_items: Array[Node3D] = []
var _patience_bar: MeshInstance3D
var _patience_mats: Array[StandardMaterial3D] = []
var _carry: Node3D
var _phase := 0.0
var _hop := 0.0
var _order_code := -1
var _wants_bubble := false


## color: Kleidung, hair: Haarfarbe, height: Größe (1 = normal).
func build(color: Color, hair: Color, height: float) -> void:
	_body = Node3D.new()
	_body.scale = Vector3.ONE * height
	add_child(_body)
	var skin := Stand.flat(Color(0.98, 0.84, 0.7))
	var pants := Stand.flat(color.darkened(0.45))
	for side: float in [-0.09, 0.09]:
		var leg := Node3D.new()
		leg.position = Vector3(side, 0.42, 0)
		_body.add_child(leg)
		Stand._static_box(leg, Vector3(0.13, 0.42, 0.14), Vector3(0, -0.21, 0), pants)
		_legs.append(leg)
	Stand._static_box(_body, Vector3(0.36, 0.42, 0.22), Vector3(0, 0.64, 0), Stand.flat(color))
	for side: float in [-0.22, 0.22]:
		Stand._static_box(_body, Vector3(0.08, 0.36, 0.1), Vector3(side, 0.66, 0), Stand.flat(color))
	Stand._static_box(_body, Vector3(0.28, 0.28, 0.26), Vector3(0, 1.0, 0), skin)
	Stand._static_box(_body, Vector3(0.3, 0.08, 0.28), Vector3(0, 1.16, -0.01), Stand.flat(hair))
	for side: float in [-0.06, 0.06]: # Augen
		Stand._static_box(_body, Vector3(0.04, 0.05, 0.01), Vector3(side, 1.02, 0.135), Stand.flat(Color(0.1, 0.1, 0.12)))
	# Sprechblase: weißer Kasten, darin bis zu drei Gerichte, darunter die Geduldsleiste
	_bubble = Node3D.new()
	_bubble.position.y = BUBBLE_HEIGHT
	_bubble.scale = Vector3.ONE * 1.35
	_bubble.visible = false
	add_child(_bubble)
	Stand._static_box(_bubble, Vector3(1.02, 0.46, 0.04), Vector3(0, 0.2, -0.03), Stand.flat(Color(0.97, 0.97, 0.95)))
	Stand._static_box(_bubble, Vector3(0.12, 0.12, 0.04), Vector3(0, -0.06, -0.03), Stand.flat(Color(0.97, 0.97, 0.95)))
	for level in 3:
		_patience_mats.append(Stand.flat(Rules.PATIENCE_COLORS[level]))
	_patience_bar = Stand._static_box(_bubble, Vector3(0.96, 0.07, 0.05), Vector3(0, -0.01, 0), _patience_mats[0])


## Bestellung zeigen (nur beim vordersten Kunden) oder ausblenden (order leer).
func show_order(p_order: PackedInt32Array, done: PackedInt32Array, patience: float) -> void:
	order = p_order
	_wants_bubble = not order.is_empty() and not leaving
	if not _wants_bubble:
		_bubble.visible = false
		return
	var left := PackedInt32Array([order[0] - done[0], order[1] - done[1], order[2] - done[2]])
	var code := Rules.encode(left)
	if code != _order_code:
		_order_code = code
		for node in _bubble_items:
			node.queue_free()
		_bubble_items.clear()
		var items: Array[int] = []
		for item in 3:
			for n in left[item]:
				items.append(item)
		for i in items.size():
			var icon := Stand.make_item(items[i])
			icon.position = Vector3((i - (items.size() - 1) / 2.0) * 0.32, 0.06, 0.0)
			icon.scale = Vector3.ONE * 0.95
			_bubble.add_child(icon)
			_bubble_items.append(icon)
	var fraction := clampf(patience, 0.0, 1.0)
	_patience_bar.scale.x = maxf(0.02, fraction)
	_patience_bar.position.x = -0.48 * (1.0 - fraction)
	_patience_bar.material_override = _patience_mats[Rules.patience_level(fraction)]


## Hat er mit done alles bekommen?
func is_complete(done: PackedInt32Array) -> bool:
	return not order.is_empty() and done == order


## Bedient: kleiner Freudensprung, nimmt ein Gericht mit.
func cheer(item: int) -> void:
	_hop = 1.0
	if _carry == null and item >= 0:
		_carry = Stand.make_item(item)
		_carry.position = Vector3(0.24, 0.55, 0.12)
		_body.add_child(_carry)


## Geht weg (zum Rand des Platzes).
func leave(to: Vector3) -> void:
	leaving = true
	target = to
	_wants_bubble = false
	_bubble.visible = false


func _process(delta: float) -> void:
	var to := target - position
	to.y = 0.0
	var speed := SPEED * (1.25 if leaving else 1.0)
	if not leaving and arrive_in > 0.0:
		speed = maxf(speed, to.length() / maxf(arrive_in, 0.15))
	arrive_in = maxf(0.0, arrive_in - delta)
	var step := speed * delta
	var walking := to.length() > 0.02
	if walking:
		if to.length() <= step:
			position = Vector3(target.x, 0.0, target.z)
			if leaving:
				queue_free()
				return
		else:
			position += to.normalized() * step
			rotation.y = atan2(to.x, to.z)
		_phase += delta * 11.0
	else:
		_phase = 0.0
		_face()
	for i in _legs.size():
		_legs[i].rotation.x = sin(_phase + PI * i) * 0.6 if walking else 0.0
	if _hop > 0.0:
		_hop = maxf(0.0, _hop - delta * 3.0)
	_body.position.y = absf(sin(_hop * PI)) * 0.35 + (absf(sin(_phase)) * 0.05 if walking else 0.0)
	_bubble.visible = _wants_bubble and position.distance_to(Vector3(target.x, 0.0, target.z)) < BUBBLE_NEAR
	if _bubble.visible:
		var camera := get_viewport().get_camera_3d()
		if camera:
			_bubble.global_basis = camera.global_basis


## Im Stehen schaut er hierhin (zur Bude).
var look_at_point := Vector3.ZERO


func _face() -> void:
	if look_at_point == Vector3.ZERO:
		return
	var to := look_at_point - position
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 0.2)
