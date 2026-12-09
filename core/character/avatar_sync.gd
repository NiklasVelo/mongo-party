class_name AvatarSync
extends Node3D
## Erzeugt die PlayerAvatar-Figuren aller Teilnehmer und überträgt ihre
## Bewegungen übers Netzwerk. In eine Minispiel-Szene einhängen und spawn() aufrufen.
##
## Ablauf (Bewegung ist client-autoritativ):
##   Client  --(_rpc_client_state, 20x/s)-->  Server
##   Server  --(_rpc_states, 20x/s, alle Figuren gebündelt)-->  alle Zuschauer/Spieler
## Der Server kennt so jederzeit die Positionen und kann Spielregeln prüfen.

const AvatarScene := preload("res://core/character/player_avatar.tscn")
const SEND_INTERVAL := 0.05

## Peer-ID -> PlayerAvatar
var avatars: Dictionary = {}
## Die eigene Figur (oder null, wenn man zuschaut).
var local_avatar: PlayerAvatar = null

var _send_timer := 0.0
var _broadcast_timer := 0.0
## Nur Server: letzter Zustand pro Spieler: [Position, Blickrichtung, Animation]
var _latest: Dictionary = {}


## Figuren erzeugen. positions/facings haben dieselbe Reihenfolge wie players.
func spawn(players: Array[int], positions: Array[Vector3], facings: Array[float]) -> void:
	for i in players.size():
		var id := players[i]
		var avatar: PlayerAvatar = AvatarScene.instantiate()
		avatar.name = "Avatar_%d" % id
		add_child(avatar)
		avatar.global_position = positions[i]
		var is_local := id == NetworkManager.local_id() and not NetworkManager.is_dedicated_server()
		avatar.setup(id, is_local, facings[i])
		avatars[id] = avatar
		if is_local:
			local_avatar = avatar
		_latest[id] = [positions[i], facings[i], "idle"]


func get_avatar(id: int) -> PlayerAvatar:
	return avatars.get(id)


## Figur entfernen (z. B. Spieler hat das Spiel verlassen).
func remove(id: int) -> void:
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
		_latest.erase(id)
	if local_avatar and local_avatar.player_id == id:
		local_avatar = null


func _physics_process(delta: float) -> void:
	# Nur während das Minispiel läuft übertragen. Danach könnten Pakete noch
	# unterwegs sein, wenn das Minispiel schon entfernt wurde.
	if GameManager.phase != GameManager.Phase.PLAYING:
		return
	# Eigene Position an den Server melden
	if local_avatar:
		_send_timer -= delta
		if _send_timer <= 0.0:
			_send_timer = SEND_INTERVAL
			var a := local_avatar
			if NetworkManager.is_server():
				_store_state(a.player_id, a.global_position, a.facing, a.character.anim)
			else:
				_rpc_client_state.rpc_id(1, a.global_position, a.facing, a.character.anim)

	# Server: alle Positionen gebündelt verteilen
	if NetworkManager.is_server():
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = SEND_INTERVAL
			for peer in GameManager.get_viewers():
				if NetworkManager.is_peer_connected(peer):
					_rpc_states.rpc_id(peer, _latest)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_client_state(pos: Vector3, facing: float, anim: String) -> void:
	if NetworkManager.is_server():
		_store_state(multiplayer.get_remote_sender_id(), pos, facing, anim)


func _store_state(id: int, pos: Vector3, facing: float, anim: String) -> void:
	if not avatars.has(id):
		return
	_latest[id] = [pos, facing, anim]
	var avatar: PlayerAvatar = avatars[id]
	if not avatar.is_local:
		avatar.apply_remote(pos, facing, anim)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary) -> void:
	for id: int in states:
		var avatar: PlayerAvatar = avatars.get(id)
		if avatar and not avatar.is_local:
			var s: Array = states[id]
			avatar.apply_remote(s[0], s[1], s[2])
