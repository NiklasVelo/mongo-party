extends Node3D
## Mutation „Schneebälle“: die fallenden Schneebälle mit Schatten am Boden. Hier steht nur, was
## jeder Rechner für sich zeigt; wann und wo einer fällt und wer weggestoßen wird, entscheidet der
## Server (sumo_ring.gd). Alles Sichtbare wird wiederverwendet, im Spiel entsteht kein neues Material.

## Ein Ball schlägt ein.
signal landed(id: int, pos: Vector3, radius: float)

## So lange ist der Schatten vor dem Einschlag zu sehen (s).
const FALL_TIME := 1.4
const FALL_HEIGHT := 24.0
const PUFF_TIME := 0.7
## Vorrat an Bällen; reicht er nicht, kommen welche dazu.
const POOL := 16
## Kugel im Verhältnis zum Schatten, der Schatten ist genau die Trefferfläche.
const BALL_SIZE := 0.6
const SHADOW_COLOR := Color(0.06, 0.08, 0.28, 0.55)
## Violett: nicht zu verwechseln mit den blauen Fugen und dem roten Blinken der Randstücke.
const RING_COLOR := Color(0.5, 0.1, 0.85, 0.95)

## Kennung -> { "pos", "radius", "drift", "age", "slot" }
var active: Dictionary = {}

var _free: Array[Dictionary] = []
var _puffs: Array[Dictionary] = [] # eingeschlagen, der Schnee stiebt noch
var _meshes: Dictionary = {}


## Vorrat anlegen (nicht auf dem Server ohne Bild).
func prepare() -> void:
	if NetworkManager.is_dedicated_server():
		return
	_build_meshes()
	for i in POOL:
		_free.append(_make_slot())
	# Einen gleich zeichnen lassen, unter Wasser: Dann stehen die Shader vor dem Start bereit
	_place(_free[-1], Vector3(0, -40, 0), 1.0, Vector3.ZERO, 0.5)
	_show(_free[-1], true)


func add(id: int, pos: Vector3, radius: float, drift: Vector3) -> void:
	var slot := {}
	if not _meshes.is_empty():
		slot = _make_slot() if _free.is_empty() else _free.pop_back()
		_place(slot, pos, radius, drift, 0.0)
		_show(slot, true)
	active[id] = { "pos": pos, "radius": radius, "drift": drift, "age": 0.0, "slot": slot }


func clear() -> void:
	for ball: Dictionary in active.values():
		_release(ball["slot"])
	active.clear()
	for slot in _puffs:
		_release(slot)
	_puffs.clear()


func _process(delta: float) -> void:
	for slot in _puffs.duplicate():
		slot["rest"] -= delta
		if slot["rest"] <= 0.0:
			_puffs.erase(slot)
			_release(slot)
	for id: int in active.keys():
		if not active.has(id):
			continue # ein Einschlag hat alles weggeräumt
		var ball: Dictionary = active[id]
		ball["age"] += delta
		var slot: Dictionary = ball["slot"]
		if ball["age"] < FALL_TIME:
			if not slot.is_empty():
				_place(slot, ball["pos"], ball["radius"], ball["drift"], ball["age"] / FALL_TIME)
			continue
		active.erase(id)
		if not slot.is_empty():
			_show(slot, false)
			slot["puff"].scale = Vector3.ONE * ball["radius"]
			slot["puff"].restart()
			slot["rest"] = PUFF_TIME + 0.1
			_puffs.append(slot)
		landed.emit(id, ball["pos"], ball["radius"])


## progress: 0 = eben erschienen, 1 = Einschlag.
func _place(slot: Dictionary, pos: Vector3, radius: float, drift: Vector3, progress: float) -> void:
	slot["root"].position = pos
	var height := (1.0 - progress * progress) # wird immer schneller
	slot["ball"].position = drift * height + Vector3(0, FALL_HEIGHT * height + radius * BALL_SIZE * 0.5, 0)
	slot["ball"].scale = Vector3.ONE * radius * BALL_SIZE
	slot["ball"].rotation = Vector3(progress * 5.0, 0, progress * 3.0)
	slot["ring"].scale = Vector3(radius, radius * 0.2, radius)
	var shadow := radius * lerpf(0.15, 1.0, progress)
	slot["shadow"].scale = Vector3(shadow, 1.0, shadow)


func _show(slot: Dictionary, shown: bool) -> void:
	for part: String in ["ball", "ring", "shadow"]:
		slot[part].visible = shown


func _release(slot: Dictionary) -> void:
	if slot.is_empty():
		return
	_show(slot, false)
	slot["puff"].emitting = false
	_free.append(slot)


func _make_slot() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var slot := { "root": root, "rest": 0.0 }
	for part: String in ["ball", "ring", "shadow"]:
		var instance := MeshInstance3D.new()
		instance.mesh = _meshes[part]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position.y = 0.03 if part == "ring" else 0.02
		instance.visible = false
		root.add_child(instance)
		slot[part] = instance
	var puff := CPUParticles3D.new()
	puff.emitting = false
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.amount = 16
	puff.lifetime = PUFF_TIME
	puff.direction = Vector3.UP
	puff.spread = 75.0
	puff.initial_velocity_min = 2.0
	puff.initial_velocity_max = 5.0
	puff.gravity = Vector3(0, -12, 0)
	puff.scale_amount_min = 0.5
	puff.scale_amount_max = 1.2
	puff.position.y = 0.2
	puff.mesh = _meshes["puff"]
	root.add_child(puff)
	slot["puff"] = puff
	return slot


func _build_meshes() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 7
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.97, 0.98, 1.0)
	snow.roughness = 0.9
	ball.material = snow
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 4
	ring.material = _flat(RING_COLOR)
	var shadow := CylinderMesh.new()
	shadow.top_radius = 1.0
	shadow.bottom_radius = 1.0
	shadow.height = 0.01
	shadow.radial_segments = 28
	shadow.rings = 0
	shadow.cap_bottom = false
	shadow.material = _flat(SHADOW_COLOR)
	var puff := BoxMesh.new()
	puff.size = Vector3.ONE * 0.2
	var puff_mat := _flat(Color(0.95, 0.97, 1.0))
	puff.material = puff_mat
	_meshes = { "ball": ball, "ring": ring, "shadow": shadow, "puff": puff }


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat
