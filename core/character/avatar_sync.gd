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
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")
const LagFair := preload("res://core/lag_fair.gd")
const MoveGuard := preload("res://core/move_guard.gd")
const SendClock := preload("res://core/send_clock.gd")
const SEND_INTERVAL := 0.05

## Peer-ID -> PlayerAvatar
var avatars: Dictionary = {}
## Die eigene Figur (oder null, wenn man zuschaut).
var local_avatar: PlayerAvatar = null

var _send_timer := 0.0
var _broadcast_timer := 0.0
## Nur Server: letzter Zustand pro Spieler: [Position, Blickrichtung, Animation]
var _latest: Dictionary = {}
## Nur Server: wann (ms) zuletzt ein Zustand je Spieler kam
var _heard_at: Dictionary = {}
## Treffer dort prüfen, wo der Schütze die Figur sieht (use_rewind), sonst null
var lag_fair: LagFair = null
## Nur Server: unmögliche Sprünge ablehnen (limit_movement), sonst null
var move_guard: MoveGuard = null
## Netz-Sync: Messwerte/Geister der fremden Figuren (siehe use_remote_motion)
var _sync_debug: RemoteMotionDebug = null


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


## Neueste gemeldete Position eines Spielers, ungepuffert (die gezeigte Figur hängt etwas
## hinterher). Nur auf dem Server vollständig. Eigene Figur: wo sie gerade ist.
func get_raw_position(id: int) -> Vector3:
	var avatar: PlayerAvatar = avatars.get(id)
	if avatar and avatar.is_local:
		return avatar.global_position
	if _latest.has(id):
		return _latest[id][0]
	return avatar.global_position if avatar else Vector3.ZERO


## Nur Server: letzter Stand eines Spielers, ungepuffert, als [Position, Animation, Zeitstempel]. Der Zeitstempel ändert
## sich mit jeder neuen Meldung (20x/s); vor der ersten ist er -1. Eigene Figur: jeder Physikschritt ist neu.
func get_report(id: int) -> Array:
	var avatar: PlayerAvatar = avatars.get(id)
	if avatar and avatar.is_local:
		return [avatar.global_position, avatar.anim, float(Engine.get_physics_frames())]
	if not _latest.has(id):
		return []
	var latest: Array = _latest[id]
	return [latest[0], latest[2], latest[3] if latest.size() > 3 else -1.0]


## Nur Server: Hat dieser Spieler in den letzten max_ms Millisekunden seine Position gemeldet?
## Sonst steht seine Figur womöglich noch am Startplatz, ohne dass er wirklich dort ist.
func heard_recently(id: int, max_ms := 2000) -> bool:
	return _heard_at.has(id) and Time.get_ticks_msec() - int(_heard_at[id]) <= max_ms


## Netz-Sync (Vorhersage, Ticket 2099): Fremde Figuren über RemoteMotion abspielen; welcher
## Modus gilt, stellt der Spielleiter je Minispiel ein (RemoteMotion.DEFAULT_MODES). Nach spawn()
## aufrufen. Nur auf Clients: Auf dem Server (auch im Host-Modus) bleiben die Figuren beim
## bisherigen Puffer, weil Schießspiele dort Treffer an ihnen prüfen. Vorhergesagt wird also nur,
## was die Spieler sehen; Trefferprüfung und Autorität bleiben, wie sie sind.
func use_remote_motion(game_id: String, teleport := 6.0) -> void:
	if NetworkManager.is_server():
		return
	if _sync_debug == null:
		_sync_debug = RemoteMotionDebug.new(game_id, self)
		add_child(_sync_debug)
	for id: int in avatars:
		var avatar: PlayerAvatar = avatars[id]
		if not avatar.is_local and avatar.remote_motion == null:
			avatar.remote_motion = RemoteMotion.new(game_id, teleport)
			_sync_debug.track(id, avatar.remote_motion)


# --- Faire Treffer trotz Lag (docs/framework.md, „Lag und faire Treffer“) ---------------------------------

## Treffer mit seen_by() an der Stelle prüfen, an der der Schütze die Figuren sieht. Auf allen Rechnern aufrufen.
func use_rewind(game_id: String, teleport := 6.0) -> void:
	lag_fair = LagFair.new(game_id, teleport)


## Client: was hier gerade nahe der Schussbahn zu sehen ist; geht mit dem Schuss an den Server.
func view_claims(origin: Vector3, dir: Vector3) -> Array:
	return [] if NetworkManager.is_server() else LagFair.claims(avatars, origin, dir)


## Nur Server: wo der Schütze die anderen sieht: ID -> [Position, Blickrichtung, Animation]. Wer fehlt, ist für diesen Schuss
## nicht zu treffen (das Bild des Schützen war zu alt). claims kommt vom Client und wird geprüft.
func seen_by(shooter: int, claims: Array) -> Dictionary:
	var result := {}
	var parsed := LagFair.parse(claims)
	var ping := NetworkManager.get_ping(shooter)
	var is_host := local_avatar != null and local_avatar.player_id == shooter # sieht die Figuren, wie sie hier stehen
	for id: int in avatars:
		if id == shooter:
			continue
		var shown: Variant = lag_fair.seen(id, parsed.get(id, []), ping) if lag_fair and not is_host else null
		if shown == null:
			var avatar: PlayerAvatar = avatars[id]
			shown = [avatar.global_position, avatar.facing, avatar.character.anim]
		if not shown.is_empty():
			result[id] = shown
	return result


## Nur Server: Schuss von origin nach to gegen Karte und Trefferzonen, die dort stehen, wo der Schütze sie sieht. Ergebnis:
## leer oder { "position", "id" (-1 = Karte), "pose" ([Position, Blickrichtung, Animation] des Getroffenen) }. Nur in der Physik.
## hitboxes: ID -> StaticBody3D (ausgeschaltete zählen nicht), size(id, animation) -> Vector2(Höhe, Radius), skip: geht hindurch.
func cast_shot(shooter: int, origin: Vector3, to: Vector3, claims: Array, hitboxes: Dictionary, size: Callable,
		skip: Array = []) -> Dictionary:
	var seen := seen_by(shooter, claims)
	var bodies := {}
	for id: int in seen:
		if not skip.has(id) and hitboxes.has(id) and (hitboxes[id] as CollisionObject3D).collision_layer != 0:
			var fit: Vector2 = size.call(id, String(seen[id][2]))
			bodies[id] = [seen[id][0], fit.x, fit.y]
	var hit := LagFair.cast(get_world_3d().direct_space_state, origin, to, bodies)
	if int(hit.get("id", -1)) >= 0:
		hit["pose"] = seen[hit["id"]]
	return hit


## Nur Server: Kann der Schütze hier (Füße) stehen? Verglichen wird mit der gezeigten Figur und mit der letzten
## Meldung: Hängt der Schütze, liegen die weit auseinander.
func is_near(id: int, feet: Vector3, distance: float) -> bool:
	return feet.distance_to(avatars[id].global_position) <= distance or feet.distance_to(get_raw_position(id)) <= distance


## Unmögliche Sprünge ablehnen: speed(id) -> größtes Tempo in m/s, extra = Vorrat in Metern für Schübe und Stöße.
## Neueinstieg und neuer Durchgang vorher mit allow_jump() anmelden.
func limit_movement(speed: Callable, extra := 0.0) -> void:
	if NetworkManager.is_server():
		move_guard = MoveGuard.new(speed, extra)


## Nur Server: Der Spieler springt jetzt nach to (Neueinstieg, neuer Durchgang).
func allow_jump(id: int, to: Vector3) -> void:
	if move_guard:
		move_guard.allow_jump(id, to, LagFair.clock())


@rpc("authority", "call_remote", "reliable")
func _rpc_set_back(pos: Vector3) -> void:
	if local_avatar:
		local_avatar.teleport(pos, local_avatar.facing)


func _is_possible(id: int, pos: Vector3) -> bool:
	var now := LagFair.clock()
	var back := move_guard.check(id, _latest[id][0], pos, now)
	if back.is_empty():
		return true
	_latest[id] = [back[0]] + (_latest[id] as Array).slice(1)
	if move_guard.may_correct(id, now):
		NetworkManager.log_info("%s wird zurückgesetzt, %.1f m sind zu weit" % [NetworkManager.get_player_name(id), pos.distance_to(back[0])])
		if NetworkManager.is_peer_connected(id):
			_rpc_set_back.rpc_id(id, back[0])
	return false


## Figur entfernen (z. B. Spieler hat das Spiel verlassen).
func remove(id: int) -> void:
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
		_latest.erase(id)
		_heard_at.erase(id)
		_pending.erase(id)
		if lag_fair:
			lag_fair.forget(id)
		if move_guard:
			move_guard.forget(id)
	if _sync_debug:
		_sync_debug.untrack(id)
	if local_avatar and local_avatar.player_id == id:
		local_avatar = null


## Simulationszeit dieser Instanz (Summe der Physikschritte, Haken nachgetragen) als Zeitstempel der Zustände
var _send_clock := SendClock.new()
var _last_step := 0.0 # Server: Uhrzeit des letzten Physikschritts
## Server: noch nicht verteilte Zustände je Spieler (alle, nicht nur der letzte)
var _pending: Dictionary = {}


func _physics_process(delta: float) -> void:
	_send_clock.step(delta)
	if move_guard:
		var now := LagFair.clock()
		if _last_step > 0.0 and now - _last_step > 0.25: # der Server hing, nicht die Spieler
			move_guard.forgive(now - _last_step)
		_last_step = now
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
				_store_state(a.player_id, _own_position(), a.facing, a.character.anim, _send_clock.time)
			else:
				_rpc_client_state.rpc_id(1, _own_position(), a.facing, a.character.anim, _send_clock.time)

	# Server: alle Positionen gebündelt verteilen
	if NetworkManager.is_server():
		if lag_fair:
			lag_fair.step(delta)
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = SEND_INTERVAL
			if _pending.is_empty():
				return
			for peer in GameManager.get_viewers():
				if NetworkManager.is_peer_connected(peer):
					_rpc_states.rpc_id(peer, _pending)
			_pending = {}


## Was über das Netz geht (Mongo Royale meldet in der U-Bahn die Stelle im Wagen, siehe PlayerAvatar.from_net).
func _own_position() -> Vector3:
	return local_avatar.global_position


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_client_state(pos: Vector3, facing: float, anim: String, time: float) -> void:
	if not NetworkManager.is_server():
		return
	# Nur plausible Werte übernehmen (kein NaN/Unendlich)
	if not pos.is_finite() or pos.length() > 10000.0 or not is_finite(facing) or not is_finite(time) \
			or anim.length() > 16:
		return
	_store_state(multiplayer.get_remote_sender_id(), pos, facing, anim, time)


func _store_state(id: int, pos: Vector3, facing: float, anim: String, time: float) -> void:
	if not avatars.has(id):
		return
	_heard_at[id] = Time.get_ticks_msec()
	if move_guard and not avatars[id].is_local and not _is_possible(id, pos):
		return
	_latest[id] = [pos, facing, anim, time]
	if lag_fair and NetworkManager.is_server():
		lag_fair.push(id, time, pos, facing, anim)
	if not _pending.has(id):
		_pending[id] = []
	_pending[id].append(_latest[id])
	if _pending[id].size() > 20:
		_pending[id].pop_front()
	var avatar: PlayerAvatar = avatars[id]
	if not avatar.is_local:
		avatar.apply_remote(pos, facing, anim, time)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_states(states: Dictionary) -> void:
	# Je Spieler alle Zustände seit dem letzten Paket, in Reihenfolge
	for id: int in states:
		var avatar: PlayerAvatar = avatars.get(id)
		if avatar and not avatar.is_local:
			for s: Array in states[id]:
				avatar.apply_remote(s[0], s[1], s[2], s[3])
