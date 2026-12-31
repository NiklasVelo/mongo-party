extends Node
## Ein Rechner im Netztest der U-Bahn von Mongo Royale, gestartet von tools/royale_ubahn_lauf.sh. Der Server stellt Anna und Ben auf
## den Bahnsteig, dann steigen sie selbst ein, fahren eine Station mit und steigen aus. Jeder misst mit, ob die eigene und die
## fremde Figur dabei an ihrer Stelle im Wagen bleibt.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")
const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")
const Line := BrMetro.Line
const Step := Line.Step

var _game: Node
var _metro: BrMetro
var _stage := 0
var _clock_note := 0.0
var _rode := {}
var _outside := 0
var _seen := 0
var _rest := Vector3.INF
var _drift := 0.0
var _calm := false


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/royale_ubahn_lauf.sh"):
		set_process(false)
		return
	get_tree().root.add_child.call_deferred(MainScene.instantiate()) # der GameManager sucht /root/Main
	process_priority = 100


func _process(delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_metro") == null or game._state != game.State.RUNNING:
		return
	_game = game
	_metro = game._metro
	_clock_note -= delta
	if _clock_note <= 0.0:
		_clock_note = 0.5
		print("ZUGUHR %.3f" % (fmod(Time.get_unix_time_from_system(), 10000.0) - _metro.time))
	if NetworkManager.is_dedicated_server():
		_server()
	elif game.is_participant():
		_rider()


func _server() -> void:
	var ids: Array = _game._alive
	match _stage:
		0: # kurz vor der Einfahrt an einem Seitenbahnhof (ein Ort weiter ist wieder einer)
			if ids.size() < 2 or _game._clock < 3.0:
				return
			var t := 5.0
			while _metro.line.train_at(0, t)["step"] != Step.BRAKE or _metro.line.train_at(0, t)["stop"] != 1:
				t += 0.05
			_game._clock = t
			for id: int in ids:
				_game._server_jump(id)
			_stage = 1
		1:
			if _metro.trains[0]["held"] < 0.0:
				return
			for i in ids.size():
				var at := _metro.frames[1] * Vector3(2.6, 0.05, BrMetro.DOORS_Z[i])
				_game._guard.erase(ids[i])
				_game._avatars.force_position(ids[i], at)
				_game._set_phase(ids[i], _game.Phase.GROUND)
				_game.rpc_id(ids[i], &"_rpc_correct", at)
			print("EINSTIEG")
			_stage = 2
		2:
			if not _calm and _metro.trains[0]["held"] > 0.65:
				_calm = true
				_game._last_log.clear() # sonst schweigt das Log 5 s lang
				print("RUHIG")
			for id: int in ids:
				if _game.ride_of(id) == 1 and _metro.trains[0]["speed"] > 10.0:
					_rode[id] = true
			if _metro.trains[0]["stop"] == 2 and _metro.trains[0]["step"] == Step.WARN:
				var out: bool = ids.all(func(id: int) -> bool: return _game.ride_of(id) < 0 and _metro.hall_at(_game._avatars.position_of(id)) == 2)
				print("FERTIG %s mitgefahren %d, ausgestiegen %s" % ["gut" if out and _rode.size() == 2 else "schlecht", _rode.size(), out])
				_stage = 3


func _rider() -> void:
	var own: PlayerAvatar = _game._avatars.local_avatar
	if not _game.on_ground(NetworkManager.local_id()) or _game._own_air or own.global_position.y > 0.0:
		return
	var state: Dictionary = _metro.trains[0]
	if not own.bot_brain.is_valid() or _stage == 0:
		_stage = 1
		own.bot_brain = _brain
	if _metro.ride >= 0 and state["speed"] > 1.0:
		var here := _metro.frames[_metro.ride].affine_inverse() * own.global_position
		if state["speed"] < 6.0 and _rest == Vector3.INF:
			_rest = here
		if _rest != Vector3.INF:
			_drift = maxf(_drift, here.distance_to(_rest))
		for id: int in _game._avatars.avatars:
			var other: PlayerAvatar = _game._avatars.get_avatar(id)
			if other.is_local or _metro.frame_of(other.net_position) < 0:
				continue
			_seen += 1
			if not BrMetro.is_inside(_metro.frames[_metro.frame_of(other.net_position)].affine_inverse() * other.global_position):
				_outside += 1
	if _stage == 1 and state["stop"] == 2 and state["step"] == Step.WARN:
		_stage = 2
		print("MESSUNG eigene Figur im Wagen verrutscht um %.3f m, Mitfahrer in %d Bildern gesehen, davon %d daneben" % [_drift, _seen, _outside])
		print("%s eigene Fahrt" % ("ok     " if _rest != Vector3.INF and _drift < 0.25 and _metro.ride < 0 else "FEHLER "))
		print("%s Mitfahrer steht im Wagen" % ("ok     " if _seen > 50 and _outside == 0 else "FEHLER "))


## Hinein in die Mitte, stehen bleiben, am nächsten Halt hinaus.
func _brain(pos: Vector3) -> Vector2:
	var state: Dictionary = _metro.trains[0]
	var frame := 1
	var local := _metro.frames[frame].affine_inverse() * pos
	var door := BrMetro.DOORS_Z[0] if local.z < 0.0 else BrMetro.DOORS_Z[1]
	var goal := Vector3(0, 0, door)
	if state["step"] in [Step.OPEN, Step.WARN] and state["stop"] == 2:
		goal.x = 2.8
	elif state["step"] != Step.OPEN:
		return Vector2.ZERO
	var way := _metro.frames[frame] * goal - pos
	return Vector2(way.x, way.z).normalized() if Vector2(way.x, way.z).length() > 0.2 else Vector2.ZERO
