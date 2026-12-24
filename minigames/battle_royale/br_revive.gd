extends Node3D
## Am Boden liegen und Wiederbeleben im Battle Royale (nur im Team).
##
## Wer auf 0 Leben fällt, solange noch ein Mitspieler steht, liegt am Boden: Er kriecht, kann sonst
## nichts und hat DOWN_TIME Sekunden. Ein Mitspieler hält REVIVE_TIME Sekunden lang E, solange steht
## die Uhr. Nach dem Umfallen ist man DOWN_GUARD Sekunden geschützt, danach kostet
## jeder Treffer DOWN_HIT Sekunden, und außerhalb der Zone läuft die Uhr schneller.
## Wer am Boden liegt, gehört weiter zu battle_royale._alive; ob jemand endgültig ausscheidet,
## entscheidet battle_royale._flush_deaths.
##
## Server: entscheidet alles. Ein Client schickt nur, wem er gerade aufhelfen will (0 = niemandem).
## Clients: Taste E, Anzeige, Haltung der Figuren.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrAvatarSync := preload("res://minigames/battle_royale/br_avatar_sync.gd")
const BrLoot := preload("res://minigames/battle_royale/br_loot.gd")
const BrCombat := preload("res://minigames/battle_royale/br_combat.gd")

const SYNC := 0.25
## Solange der Server nicht mitspielt (Aussetzer, kurz zu weit weg), die Hilfe so oft neu anfragen.
const RETRY := 0.4
const DOWN_COLOR := Color(1.0, 0.35, 0.25)
const HELP_COLOR := Color(0.45, 1.0, 0.5)

## battle_royale.gd (ohne Typ, sonst lüden sich die Skripte gegenseitig)
var _game: Variant
var _loot: BrLoot
var _avatars: BrAvatarSync
var _combat: BrCombat

## Wer am Boden liegt: Peer-ID -> { "left": Restzeit, "helper": Peer-ID oder 0, "progress": s,
## "guard": Rest des Schutzes nach dem Umfallen, "cause", "by": wodurch und durch wen }
var downed: Dictionary = {}
var _sync_timer := 0.0

# Lokal
## Wem die eigene Figur gerade aufhelfen könnte / aufhilft (0 = niemandem).
var target := 0
var helping := 0
var _retry := 0.0
var _labels: Dictionary = {} # Peer-ID -> Label3D über Mitspielern am Boden
var _last_left := 0.0
var _bot_hold := false


func setup(game: Node, loot: BrLoot, avatars: BrAvatarSync, combat: BrCombat) -> void:
	_game = game
	_loot = loot
	_avatars = avatars
	_combat = combat


# --- Auskunft -------------------------------------------------------------------------------

func is_down(id: int) -> bool:
	return downed.has(id)


## Eben erst umgefallen und noch geschützt?
func is_guarded(id: int) -> bool:
	return is_down(id) and downed[id]["guard"] > 0.0


## Hilft dieser Spieler gerade jemandem auf?
func is_helping(id: int) -> bool:
	return downed.values().any(func(d: Dictionary) -> bool: return d["helper"] == id)


## Am Boden nimmt der Server nur Kriechen an.
func max_run(id: int, normal: float) -> float:
	return Rules.CRAWL_MAX_RUN if is_down(id) else normal


## Kann helper gerade target aufhelfen? (Server und Anzeige)
func can_revive(helper: int, id: int, reach: float) -> bool:
	if helper == id or not is_down(id) or not _game.stands(helper) or not _game.same_unit(helper, id):
		return false
	var other: int = downed[id]["helper"]
	return (other == 0 or other == helper) and _game.on_ground(id) and _game.on_ground(helper) \
			and _loot.can_reach(_position(helper), _position(id), reach)


func _position(id: int) -> Vector3:
	return _avatars.position_of(id) if _game.is_server() else _avatars.get_avatar(id).global_position


# --- Server ---------------------------------------------------------------------------------

func server_down(id: int, cause: int, by: int) -> void:
	if _combat.fighters.has(id):
		_combat.fighters[id].cancel() # Heilen und Nachladen
	_on_down(id, cause, by)
	_broadcast(&"_rpc_down", [id, cause, by])


## Treffer auf jemanden, der schon liegt. Liefert true, wenn er damit erledigt ist.
func server_hit(id: int) -> bool:
	downed[id]["left"] -= Rules.DOWN_HIT
	_sync_timer = 0.0
	return downed[id]["left"] <= 0.0


## Client -> Server: wem will ich aufhelfen? (0 = niemandem mehr)
@rpc("any_peer", "call_remote", "reliable")
func _rpc_help(id: int) -> void:
	server_help(_game.get_sender_id(), id)


func server_help(helper: int, id: int) -> bool:
	if not _game.is_server():
		return false
	for other: int in downed: # immer nur einem
		if other != id and downed[other]["helper"] == helper:
			_set_helper(other, 0)
	if id == 0 or not _game.is_running() or not can_revive(helper, id, Rules.REVIVE_SERVER_REACH):
		return false
	if downed[id]["helper"] != helper:
		_set_helper(id, helper)
		if _combat.fighters.has(helper):
			_combat.fighters[helper].cancel()
	return true


func _set_helper(id: int, helper: int) -> void:
	downed[id]["helper"] = helper
	downed[id]["progress"] = 0.0
	_sync_timer = 0.0


## Uhr am Boden und Aufhelfen. Liefert, wessen Zeit um ist.
func server_tick(delta: float) -> Array[int]:
	var over: Array[int] = []
	for id: int in downed.keys():
		var d: Dictionary = downed[id]
		if _game.is_dying(id):
			continue
		var guarded := is_guarded(id)
		d["guard"] = maxf(0.0, d["guard"] - delta)
		# Weggelaufen, selbst umgefallen, gegangen ...
		if d["helper"] != 0 and not can_revive(d["helper"], id, Rules.REVIVE_SERVER_REACH):
			_set_helper(id, 0)
		if d["helper"] != 0:
			d["progress"] += delta
			if d["progress"] >= Rules.REVIVE_TIME:
				_server_up(id, d["helper"])
			continue
		d["left"] -= delta * (Rules.DOWN_ZONE_SPEED if _game.in_zone_damage(id) and not guarded else 1.0)
		if d["left"] <= 0.0:
			over.append(id)
	_sync_timer -= delta
	if _sync_timer <= 0.0 and not downed.is_empty():
		_sync_timer = SYNC
		var state := {}
		for id: int in downed:
			state[id] = [downed[id]["left"], downed[id]["helper"], downed[id]["progress"]]
		_broadcast(&"_rpc_state", [state])
	return over


func _server_up(id: int, helper: int) -> void:
	_on_up(id, helper)
	_game.server_set_vitals(id, Rules.REVIVE_HEALTH, 0.0)
	if _combat.fighters.has(id):
		_combat.fighters[id].dirty = true # Inventar des Besitzers sicher auf Stand
	_broadcast(&"_rpc_up", [id, helper])


func _broadcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)


# --- Ereignisse -----------------------------------------------------------------------------

## Frischt nur auf, wer laut _rpc_down liegt: Ein verspätetes Paket legt niemanden wieder hin.
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(state: Dictionary) -> void:
	for id: int in state:
		if downed.has(id):
			downed[id]["left"] = state[id][0]
			downed[id]["helper"] = state[id][1]
			downed[id]["progress"] = state[id][2]


@rpc("authority", "call_remote", "reliable")
func _rpc_down(id: int, cause: int, by: int) -> void:
	_on_down(id, cause, by)


func _on_down(id: int, cause: int, by: int) -> void:
	downed[id] = { "left": Rules.DOWN_TIME, "helper": 0, "progress": 0.0, "guard": Rules.DOWN_GUARD, "cause": cause, "by": by }
	_sync_timer = 0.0
	_combat.on_down(id)
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.forced_anim = "crawl"
		if _is_mate(id):
			_add_label(id, avatar)
	if id == _game.local_id():
		_last_left = Rules.DOWN_TIME
	_game.announce_down(id, by)


@rpc("authority", "call_remote", "reliable")
func _rpc_up(id: int, helper: int) -> void:
	_on_up(id, helper)


func _on_up(id: int, helper: int) -> void:
	forget(id)
	var avatar := _avatars.get_avatar(id)
	if avatar:
		avatar.forced_anim = ""
	_combat.on_up(id)
	_game.announce_up(id, helper)


## Liegt nicht mehr: aufgestanden, ausgeschieden oder gegangen.
func forget(id: int) -> void:
	downed.erase(id)
	if _labels.has(id):
		if is_instance_valid(_labels[id]):
			_labels[id].queue_free()
		_labels.erase(id)
	var avatar := _avatars.get_avatar(id)
	if avatar and avatar.is_local:
		avatar.jump_factor = 1.0
		avatar.can_crouch = true


## Spielende: alle stehen auf.
func clear() -> void:
	for id: int in downed.keys():
		forget(id)
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = ""
			avatar.character.position = Vector3.ZERO
	_set_helping(0)


# --- Lokal: Taste E, Anzeige ------------------------------------------------------------------

## Mitspieler der eigenen Figur (nicht sie selbst)?
func _is_mate(id: int) -> bool:
	return _game.is_team_mode() and id != _game.local_id() and _game.is_participant() \
			and _game.same_unit(id, _game.local_id())


## Läuft jedes Bild auf jedem Client, nach br_combat.local_tick.
func local_tick(delta: float) -> void:
	if not _game.is_running():
		return
	if not _game.is_server():
		for d: Dictionary in downed.values(): # bis zum nächsten Paket weiterrechnen
			d["guard"] = maxf(0.0, d["guard"] - delta)
			if d["helper"] != 0:
				d["progress"] = minf(Rules.REVIVE_TIME, d["progress"] + delta)
			else:
				d["left"] = maxf(0.0, d["left"] - delta)
	_update_poses(delta)
	_update_labels()
	var own := _avatars.local_avatar
	if own:
		_update_help(delta, own)
		_update_own(own)


func _update_help(delta: float, own: PlayerAvatar) -> void:
	target = 0
	var best := INF
	for id: int in downed:
		var reach: float = Rules.REVIVE_SERVER_REACH if id == helping else Rules.REVIVE_REACH
		if not can_revive(own.player_id, id, reach):
			continue
		# Wem man gerade aufhilft, der bleibt es
		var distance := -1.0 if id == helping else own.global_position.distance_to(_avatars.get_avatar(id).global_position)
		if distance < best:
			best = distance
			target = id
	var pressed := _bot_hold if own.bot else Input.is_action_pressed("interact") and not GameManager.local_menu_open
	var wanted := target if pressed else 0
	_retry -= delta
	if wanted != helping or (wanted != 0 and _retry <= 0.0 and downed[wanted]["helper"] != own.player_id):
		_set_helping(wanted)
		_retry = RETRY
		_request(wanted)


func _set_helping(id: int) -> void:
	var own := _avatars.local_avatar
	if own and own.forced_anim in ["", "crouch"]:
		own.forced_anim = "crouch" if id != 0 else ""
	helping = id


## Client -> Server; im Host-Modus direkt.
func _request(id: int) -> void:
	if _game.is_server():
		_rpc_help(id)
	else:
		_rpc_help.rpc_id(1, id)


func _update_own(own: PlayerAvatar) -> void:
	var hud := _combat.get_hud()
	hud.down_part = -1.0
	if is_down(own.player_id):
		var d: Dictionary = downed[own.player_id]
		var helped: bool = d["helper"] != 0
		own.speed_factor = 0.0 if helped else Rules.CRAWL_SPEED
		own.jump_factor = 0.0
		own.can_crouch = false
		if d["left"] < _last_left - Rules.DOWN_HIT * 0.6:
			hud.show_hurt()
		Sfx.countdown(_last_left, d["left"], self)
		_last_left = d["left"]
		hud.down_part = d["progress"] / Rules.REVIVE_TIME if helped else d["left"] / Rules.DOWN_TIME
		hud.down_color = HELP_COLOR if helped else DOWN_COLOR
		hud.down_text = tr("%s hilft dir auf") % _game.get_player_name(d["helper"]) if helped \
				else tr("Du liegst am Boden: noch %d s%s") % [ceili(d["left"]), _guard_text(own.player_id)]
	elif helping != 0:
		own.speed_factor = 0.0
		hud.prompt = ""
		hud.progress = downed[helping]["progress"] / Rules.REVIVE_TIME
		hud.progress_text = tr("%s aufhelfen") % _game.get_player_name(helping)
	elif target != 0:
		hud.prompt = tr("%s halten: %s aufhelfen") % [Keybinds.first_label(&"interact"), _game.get_player_name(target)]
		hud.prompt_color = HELP_COLOR


## Liegende Figuren: Die Haltung „crawl“ kippt um die Füße nach vorn; zurückgerückt liegt die Figur
## da, wo man sie trifft.
func _update_poses(delta: float) -> void:
	for id: int in _avatars.avatars:
		var character: Character = _avatars.get_avatar(id).character
		var back := Vector3.ZERO
		if is_down(id) and character.anim == "crawl":
			back = Basis(Vector3.UP, character.rotation.y) * Vector3(0, 0, 0.8)
		character.position = character.position.lerp(back, 1.0 - exp(-12.0 * delta))


func _guard_text(id: int) -> String:
	return tr(" (geschützt)") if is_guarded(id) else ""


func _add_label(id: int, avatar: PlayerAvatar) -> void:
	# Wie das Namensschild (gleiche Shader-Variante)
	var label: Label3D = avatar.character.get_node("Model/NameTag").duplicate()
	label.modulate = DOWN_COLOR
	label.visible = true
	avatar.add_child(label)
	label.position = Vector3(0, 1.7, 0)
	_labels[id] = label


func _update_labels() -> void:
	for id: int in _labels:
		var label: Label3D = _labels[id]
		if not downed.has(id) or not is_instance_valid(label):
			continue
		var d: Dictionary = downed[id]
		label.modulate = HELP_COLOR if d["helper"] != 0 else DOWN_COLOR
		label.text = tr("steht auf: %d %%") % (100.0 * d["progress"] / Rules.REVIVE_TIME) if d["helper"] != 0 \
				else tr("AM BODEN: %d s%s") % [ceili(d["left"]), _guard_text(id)]


# --- Nur Testbots (--bot) ----------------------------------------------------------------------

## Mitspielern aufhelfen. Liefert, wohin der Bot laufen soll (Weltrichtung x/z), oder Vector2.INF.
func bot_think(pos: Vector3) -> Vector2:
	_bot_hold = false
	var own_id: int = _game.local_id()
	if is_down(own_id):
		return Vector2.ZERO
	var best := 0
	for id: int in downed:
		if _is_mate(id) and downed[id]["helper"] in [0, own_id] and (best == 0 \
				or pos.distance_to(_avatars.get_avatar(id).global_position) < pos.distance_to(_avatars.get_avatar(best).global_position)):
			best = id
	if best == 0 or (pos.distance_to(_avatars.get_avatar(best).global_position) > 6.0 and _combat._bot_find_enemy(pos) != 0):
		return Vector2.INF
	_bot_hold = target == best
	var to := _avatars.get_avatar(best).global_position - pos
	return Vector2.ZERO if _bot_hold else Vector2(to.x, to.z).normalized()
