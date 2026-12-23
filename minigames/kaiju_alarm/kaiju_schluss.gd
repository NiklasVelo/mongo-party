extends Node3D
## Schlussbild von „Kaiju-Alarm“: Das Monster fällt der Länge nach um oder brüllt, die Kamera sieht dabei zu.
## Zeit, Name des Siegers und finish() macht minigames/shared/finale.gd; dessen Kamera steht 4 m vor dem Sieger und
## passt nicht zu einem 28-m-Monster, deshalb fährt hier eine eigene. Nur Bild und Ton, auf jedem Rechner für sich.

const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const TRAVEL := 1.0
## Fall: Beginn, Dauer (s). Danach liegt es.
const FALL_AT := 0.5
const FALL_TIME := 1.25
const ROAR_AT := 0.7
const ROAR_TIME := 3.3
## Kippachsen (x nach vorn/hinten, z zur Seite) und die Richtung, in die es dabei fällt
const FALLS := [[Vector2(-1, 0), Vector3.FORWARD], [Vector2(1, 0), Vector3.BACK], [Vector2(0, 1), Vector3.LEFT], [Vector2(0, -1), Vector3.RIGHT]]

var _monster: PlayerAvatar
var _body: Character
var _falls := false
var _tilt := Vector2.ZERO
var _way := Vector3.FORWARD
var _time := 0.0
var _landed := false
var _roared := false
var _shake := 0.0
var _camera: Camera3D
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _from_fov := 70.0
var _dust: Callable


## Beginnt sofort. alive: Lebenspunkte je Haus (Index wie city). dust: func(stelle: Vector3), Staubwolke des Spiels.
static func play(game: Minigame, monster: PlayerAvatar, falls: bool, city: Array[Dictionary], alive: Array[float], dust: Callable) -> Node3D:
	var scene: Node3D = new()
	scene.name = "Schluss"
	scene._monster = monster
	scene._body = monster.character
	scene._falls = falls
	scene._dust = dust
	game.add_child(scene)
	scene._begin(city, alive)
	return scene


func _begin(city: Array[Dictionary], alive: Array[float]) -> void:
	process_priority = 100 # nach der Figur, sie stellt Arme und Beine sonst wieder zurück
	_monster.forced_anim = "fall" if _falls else "idle"
	var at := _monster.global_position
	if _falls:
		# dorthin, wo am wenigsten steht
		var best := INF
		for fall: Array in FALLS:
			var way: Vector3 = (fall[1] as Vector3).rotated(Vector3.UP, _monster.facing)
			var end := at + way * Rules.MONSTER_HEIGHT
			var cost := float(_standing_between(city, alive, at + Vector3.UP * 3.0, end + Vector3.UP * 3.0))
			cost += maxf(0.0, maxf(absf(end.x), absf(end.z)) - Rules.WORLD_HALF)
			if cost < best:
				best = cost
				_tilt = fall[0]
				_way = way
	else:
		_way = Vector3.FORWARD.rotated(Vector3.UP, _monster.facing)
	if DisplayServer.get_name() == "headless" and get_viewport().get_camera_3d() == null:
		return
	_place_camera(city, alive, at)


## Freier Blick auf das ganze Geschehen, möglichst niedrig, damit es riesig wirkt: beim Brüllen von vorn, beim Fall
## von irgendwo, notfalls von oben in die Straße.
func _place_camera(city: Array[Dictionary], alive: Array[float], at: Vector3) -> void:
	var focus := at + (_way * 11.0 + Vector3.UP * 6.0 if _falls else Vector3.UP * 15.0)
	var look: Array[Vector3] = [at + Vector3.UP * 25.0, at + Vector3.UP * 12.0]
	if _falls: # liegend: Füße, Bauch und Kopf, je links und rechts
		look = [at + Vector3.UP * 22.0]
		var side := _way.cross(Vector3.UP) * 3.5
		for far: float in [3.0, 13.0, 23.0]:
			look.append(at + _way * far + side + Vector3.UP * 3.0)
			look.append(at + _way * far - side + Vector3.UP * 3.0)
	var best := INF
	var spot := focus + Vector3(0, 20, 44)
	for k in 16:
		var turn := wrapf(TAU * k / 16.0, -PI, PI) # 0 = Blick von dort, wohin es schaut bzw. fällt
		for up: float in ([14.0, 24.0, 36.0, 48.0] if _falls else [7.0, 18.0, 32.0]):
			var flat := _way.rotated(Vector3.UP, turn) * ((46.0 - up * 0.45) if _falls else 39.0)
			var place := Vector3(focus.x + flat.x, up, focus.z + flat.z)
			var cost := up * 0.04 + (0.0 if _falls else absf(turn) * 0.9)
			for goal in look:
				cost += 2.0 * _standing_between(city, alive, place, goal)
			if Rules.inside_building(city, alive, Vector3(place.x, 1.0, place.z), 3.0) and up < 27.0:
				cost += 6.0
			cost += maxf(0.0, maxf(absf(place.x), absf(place.z)) - Rules.WORLD_HALF - 8.0) * 0.5
			if cost < best:
				best = cost
				spot = place
	_to = Transform3D(Basis.IDENTITY, spot).looking_at(focus)
	_to.basis = _to.basis * Basis(Vector3.RIGHT, -0.17 if _falls else -0.13) # etwas höher ins Bild, unten steht das Band mit dem Namen
	var old := get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.top_level = true
	_from = _to
	if old:
		_from = old.global_transform.orthonormalized()
		_from_fov = old.fov
		_camera.near = old.near
		_camera.far = old.far
		_camera.environment = old.environment
		_camera.attributes = old.attributes
	_camera.fov = _from_fov
	_camera.global_transform = _from
	_camera.make_current()


func _standing_between(city: Array[Dictionary], alive: Array[float], from: Vector3, to: Vector3) -> int:
	var count := 0
	for i in city.size():
		if alive[i] > 0.0 and Rules.building_box(city[i], 0.5).intersects_segment(from, to) != null:
			count += 1
	return count


func _process(delta: float) -> void:
	_time += delta
	_shake = maxf(0.0, _shake - delta * 1.6)
	if is_instance_valid(_body): # das Monster darf mitten im Bild gehen
		if _falls:
			_fall()
		else:
			_roar()
	if _camera:
		var t := smoothstep(0.0, 1.0, minf(_time / TRAVEL, 1.0))
		var view := _from.interpolate_with(_to, t)
		view.origin += view.basis * Vector3(0, 0, -_time * 0.9 * t) # langsam heran
		view.origin += view.basis * Vector3(sin(_time * 53.0), cos(_time * 41.0), 0) * _shake * _shake * 0.7
		_camera.global_transform = view
		_camera.fov = lerpf(_from_fov, 58.0, t)


## Erst wanken, dann immer schneller kippen, kurz nachfedern.
func _fall() -> void:
	var angle := sin(_time * 9.0) * 0.05 * minf(_time / FALL_AT, 1.0)
	if _time > FALL_AT:
		var t := minf((_time - FALL_AT) / FALL_TIME, 1.0)
		angle = lerpf(angle, PI / 2.0, t * t * t)
		if t >= 1.0:
			angle = PI / 2.0 - 0.1 * absf(sin((_time - FALL_AT - FALL_TIME) * 9.0)) * exp(-(_time - FALL_AT - FALL_TIME) * 5.0)
	_body.rotation.x = _tilt.x * angle
	_body.rotation.z = _tilt.y * angle
	# Sein halber Körper ist gut 3 m dick: liegend nicht im Boden versinken
	_body.position.y = 3.0 * sin(angle) * sin(angle)
	if not _landed and _time >= FALL_AT + FALL_TIME:
		_landed = true
		_shake = 1.0
		_monster.forced_anim = "idle"
		var at := _monster.global_position
		for far: float in [4.0, 13.0, 23.0]:
			_dust.call(at + _way * far)
		Sfx.play_at("explosion", at + _way * 14.0, 6.0, 160.0, 0.0, 0.6)
		Sfx.play_at("faellt", at + _way * 14.0, 8.0, 160.0, 0.0, 0.7)


## Arme hoch, Kopf in den Nacken, dazu zwei Staubringe vom Stampfen der Beine.
func _roar() -> void:
	var t := clampf((_time - ROAR_AT) / 0.35, 0.0, 1.0) * (1.0 - smoothstep(ROAR_AT + ROAR_TIME, ROAR_AT + ROAR_TIME + 0.5, _time))
	var tremble := sin(_time * 47.0) * 0.05 * t
	var model := _body.get_node("Model") as Node3D
	model.rotation.x = lerpf(model.rotation.x, 0.22, t)
	(model.get_node("Head") as Node3D).rotation.x = 0.5 * t + tremble
	for side: float in [-1.0, 1.0]:
		var arm := model.get_node("ArmL" if side < 0.0 else "ArmR") as Node3D
		arm.rotation.x = lerpf(arm.rotation.x, 2.3 + tremble, t)
		arm.rotation.z = lerpf(arm.rotation.z, side * 0.75, t)
	if not _roared and _time >= ROAR_AT:
		_roared = true
		_shake = 0.9
		var at := _monster.global_position
		_dust.call(at)
		Sfx.play_at("schiffshupe", at + Vector3.UP * 20.0, 8.0, 200.0, 0.0, 0.5)
		Sfx.play_at("tung_schlag", at, 6.0, 160.0, 0.0, 0.6)


## Ist der Sturz bzw. das Brüllen schon zu sehen gewesen? (für den Test)
func is_done() -> bool:
	return _landed or _roared
