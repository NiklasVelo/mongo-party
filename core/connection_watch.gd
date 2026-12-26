extends Node
## Wessen Verbindung ist gerade schlecht? (Knoten NetworkManager/ConnectionWatch, Task 3276)
##
## Während einer Runde schickt jeder Client viermal je Sekunde einen Takt, der Server antwortet. Aus Lücken, Verlust und Ping
## macht der Server eine Liste und schickt sie allen, wenn sie sich ändert. Ist die Leitung ganz weg, merkt es der Client
## selbst: Es kommt keine Antwort mehr. Gezeigt wird das in ui/connection_hint.gd und über dem Namen (character.gd).

signal changed

const BEAT := 0.25
## Ab so vielen Sekunden ohne Takt ist die Verbindung schlecht ...
const SILENT := 0.8
## ... oder ab diesem Anteil verlorener Takte in den letzten WINDOW Sekunden ...
const LOSS := 0.25
const WINDOW := 3.0
## ... oder ab diesem Ping (s).
const PING := 0.25
## So lange muss sie wieder gut sein, bis das Symbol verschwindet (sonst flackert es).
const RECOVER := 3.0

var _bad: Array[int] = [] # vom Server
var _own_silent := false # Client: keine Antwort
var _beats: Dictionary = {} # Server: ID -> [[Nummer, Ankunft], …]
var _bad_at: Dictionary = {} # Server: ID -> wann zuletzt schlecht
var _timer := 0.0
var _number := 0
var _answered := -1.0


func _ready() -> void:
	_connect.call_deferred() # der GameManager kommt als Autoload erst nach dem NetworkManager


func _connect() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	NetworkManager.disconnected.connect(func(_reason: String) -> void: _reset())


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func is_bad(id: int) -> bool:
	return _bad.has(id) or (_own_silent and id == NetworkManager.local_id())


## Spieler mit schlechter Verbindung, der eigene zuerst.
func bad_players() -> Array[int]:
	var result: Array[int] = []
	var own := NetworkManager.local_id()
	if not NetworkManager.is_dedicated_server() and is_bad(own):
		result.append(own)
	for id in _bad:
		if id != own:
			result.append(id)
	return result


func _playing() -> bool:
	return GameManager.phase == GameManager.Phase.PLAYING


## Außerhalb einer Runde wird nicht gemessen: Beim Laden steht jeder Client kurz.
func _on_state_changed() -> void:
	if not _playing():
		_reset()


func _reset() -> void:
	_beats.clear()
	_bad_at.clear()
	_answered = -1.0
	var had := not _bad.is_empty() or _own_silent
	_bad.clear()
	_own_silent = false
	if had:
		changed.emit()


func _process(delta: float) -> void:
	if NetworkManager.mode == NetworkManager.Mode.OFFLINE or not _playing():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = BEAT
	if NetworkManager.is_server():
		_judge(_now())
	elif NetworkManager.is_peer_connected(1):
		_number += 1
		_rpc_beat.rpc_id(1, _number)
		_check_own(_now())


# --- Client -------------------------------------------------------------------------------------------

func _check_own(now: float) -> void:
	var silent := _answered >= 0.0 and now - _answered > SILENT
	if silent != _own_silent:
		_own_silent = silent
		changed.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_answer() -> void:
	_answered = _now()


@rpc("authority", "call_remote", "reliable")
func _rpc_bad(ids: Array) -> void:
	_bad.assign(ids)
	changed.emit()


# --- Server -------------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_beat(number: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not NetworkManager.is_server() or not _playing() or not NetworkManager.players.has(id) \
			or not NetworkManager.allow_request(id, "beat", 20):
		return
	_beat(id, number, _now())
	_rpc_answer.rpc_id(id)


func _beat(id: int, number: int, now: float) -> void:
	if not _beats.has(id):
		_beats[id] = []
	_beats[id].append([number, now])
	if _beats[id].size() > 40:
		_beats[id].pop_front()


## Liste neu bestimmen und verteilen, wenn sie sich geändert hat.
func _judge(now: float) -> void:
	var bad: Array[int] = []
	for id: int in _beats.keys():
		if not NetworkManager.players.has(id):
			_beats.erase(id)
			_bad_at.erase(id)
			continue
		if _is_poor(_beats[id], NetworkManager.get_ping(id), now):
			_bad_at[id] = now
		if _bad_at.has(id) and now - float(_bad_at[id]) < RECOVER:
			bad.append(id)
	if bad == _bad:
		return
	_bad = bad
	NetworkManager.log_info("Schlechte Verbindung: %s" % (", ".join(bad.map(NetworkManager.get_player_name)) if not bad.is_empty() else "niemand"))
	changed.emit()
	NetworkManager.rpc_all(self, &"_rpc_bad", bad)


func _is_poor(beats: Array, ping: float, now: float) -> bool:
	if ping > PING or now - float(beats[-1][1]) > SILENT:
		return true
	while beats.size() > 1 and now - float(beats[0][1]) > WINDOW:
		beats.pop_front()
	var sent := int(beats[-1][0]) - int(beats[0][0]) + 1
	return sent >= 6 and 1.0 - float(beats.size()) / sent > LOSS
