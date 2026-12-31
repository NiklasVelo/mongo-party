extends AvatarSync
## AvatarSync mit Prüfung: Der Server nimmt eine gemeldete Position nur an, wenn check sie
## erlaubt. Abgelehnte Meldungen sehen auch die anderen Clients nicht.
##
## In der U-Bahn (metro) gehen Netzpositionen herum, also die Stelle im Wagen (br_metro.gd). position_of() rechnet sie in die Welt um.

const BrMetro := preload("res://minigames/battle_royale/br_metro.gd")

## Nur Server: check(id, Netzposition, Blickrichtung, Animation, Zeit) -> bool
var check: Callable
var metro: BrMetro


## Fremde Figuren stehen dort, wo ihr Wagen auf diesem Rechner gerade ist.
func ride_metro(p_metro: BrMetro) -> void:
	metro = p_metro
	for avatar: PlayerAvatar in avatars.values():
		if not avatar.is_local:
			avatar.from_net = metro.to_world


func _own_position() -> Vector3:
	return metro.to_net(local_avatar.global_position, metro.ride) if metro else local_avatar.global_position


func _store_state(id: int, pos: Vector3, facing: float, anim: String, time: float) -> void:
	if NetworkManager.is_server() and check.is_valid() and not check.call(id, pos, facing, anim, time):
		return
	super._store_state(id, pos, facing, anim, time)


## Zuletzt angenommene Position in der Welt (der Server rechnet damit, nicht mit der geglätteten Figur).
func position_of(id: int) -> Vector3:
	var net := net_position_of(id)
	return metro.to_world(net) if metro else net


func net_position_of(id: int) -> Vector3:
	return _latest[id][0] if _latest.has(id) else Vector3.ZERO


## Nur Server: Position festlegen (Absprung, Korrektur), in der Welt oder als Netzposition.
func force_position(id: int, pos: Vector3) -> void:
	if _latest.has(id):
		_latest[id][0] = pos
		_pending.erase(id)


func view_claims(origin: Vector3, dir: Vector3) -> Array:
	var claims := super.view_claims(origin, dir)
	for claim: Array in claims:
		claim[2] = (avatars[claim[0]] as PlayerAvatar).net_position
	return claims


func seen_by(shooter: int, claims: Array) -> Dictionary:
	var seen := super.seen_by(shooter, claims)
	for id: int in seen:
		seen[id][0] = metro.to_world(seen[id][0]) if metro else seen[id][0]
	return seen
