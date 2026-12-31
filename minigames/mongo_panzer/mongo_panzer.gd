extends Minigame
## Mongo-Panzer: kleine Panzer in einer Arena aus Mauern und Holzkisten, von oben gesehen.
## Geschosse prallen zweimal von den Wänden ab (Mutation „Querschläger“: fünfmal), dann sind sie weg. Minen
## sprengen alles in der Nähe (auch Kisten). Ein Treffer reicht: Wer getroffen wird, ist für den
## Durchgang raus. 3 Durchgänge, Punkte nach Platz wie beim Sumo-Ring plus 1 je Abschuss.
## Solo und Team (Teamkameraden treffen sich nicht, die eigenen Geschosse und Minen schon).
##
## Fahren ist client-autoritativ (AvatarSync, fremde Panzer per Netz-Sync vorausgerechnet wie beim
## Sumo-Ring). Geschosse und Minen gehören dem Server: Er prüft jeden Schuss, rechnet Flugbahn und
## Treffer (mit den neuesten gemeldeten Positionen) und schickt Ereignisse an alle. Die Flugbahn
## rechnet jeder Rechner selbst aus denselben Angaben (panzer_rules.gd, exakt an den Zellkanten),
## der eigene Schuss erscheint sofort und wird vom Server bestätigt.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const Rules := preload("res://minigames/mongo_panzer/panzer_rules.gd")
const Look := preload("res://minigames/mongo_panzer/panzer_look.gd")
const Sandbox := preload("res://minigames/mongo_panzer/sandkasten.gd")
const PanzerHud := preload("res://minigames/mongo_panzer/panzer_hud.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Teams := preload("res://core/teams.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Explosion := preload("res://core/explosion.gd")

const DURCHGAENGE := 3
const ROUND_TIME := 60.0
const PREP_TIME := 3.0
const AIM_STICK := 0.5
const END_TIME := 4.0

# Panzer
## Tempo als Faktor der Laufgeschwindigkeit (6,5 m/s -> rund 3,6 m/s)
const TANK_SPEED := 0.55
const TANK_RADIUS := 0.55
## Trefferradius um die Panzermitte (Geschoss zählt als Punkt)
const HIT_RADIUS := 0.62
## Weicher Mindestabstand zwischen zwei Panzern
const BODY_DISTANCE := 1.15
## Abstand Panzermitte -> Mündung
const MUZZLE := 0.95

# Geschosse
const BULLET_SPEED := 8.5
const MAX_BULLETS := 5
const FIRE_COOLDOWN := 0.3
## So lange trifft das eigene Geschoss den Schützen noch nicht (es verlässt gerade das Rohr)
const OWN_GRACE := 0.25
## Farben der Flugbahn-Vorschau (normal, und wenn der Schuss den eigenen Panzer träfe)
const PREVIEW_COLOR := Color(1.0, 1.0, 1.0, 0.45)
const PREVIEW_COLOR_SELF := Color(1.0, 0.15, 0.1, 0.85)
const BULLET_LIFE := 12.0
## Zwei Geschosse, die sich so nahe kommen, löschen sich aus
const BULLET_CLASH := 0.3
## Wie weit die gemeldete Schussposition von der zuletzt bekannten abweichen darf
const SHOT_TOLERANCE := 2.0

# Minen
const MAX_MINES := 2
const MINE_COOLDOWN := 0.8
## Ab dann löst ein Gegner in der Nähe die Mine aus
const MINE_ARM := 1.5
const MINE_TRIGGER := 1.4
## Nach so vielen Sekunden geht sie von selbst hoch
const MINE_FUSE := 10.0
## Ausgelöst: so lange blinkt sie schnell, dann knallt es
const MINE_DELAY := 0.5
const MINE_CHAIN_DELAY := 0.15
const MINE_RADIUS := 2.2
## Ein Geschoss, das so nah an eine Mine kommt, zündet sie sofort
const MINE_SHOT := 0.42

## Bots probieren so viele Schusswinkel durch (1,5° Abstand trifft einen Panzer auch auf 20 m)
const BOT_ANGLES := 240

enum State { WAITING, PREP, FIGHT, END, DONE }

@onready var _avatars: AvatarSync = $Avatars
@onready var _arena_root: Node3D = $Arena
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _state := State.WAITING
var _round := 0
var _rules: Rules
## Spielerzahl beim Start (bestimmt Kartengröße und Startplätze in allen Durchgängen)
var _map_count := 2
var _alive: Array[int] = []
## Gruppe -> Punkte (Gruppe = Spieler-ID solo, Team-Index im Team-Modus)
var _points: Dictionary = {}
## Spieler -> Abschüsse in der ganzen Partie
var _kills: Dictionary = {}
var _time_left := 0.0
var _crates: Dictionary = {} # Zelle -> StaticBody3D
## Startplätze aus setup(); der erste Durchgang behält sie (niemand springt nach dem Intro um)
var _first_spawn: Dictionary = {}

## Geschosse: Kennung -> { "owner", "pos", "dir", "bounces", "age", "node" }.
## Kennungen > 0 vergibt der Server; < 0 sind eigene, noch unbestätigte Schüsse.
var _bullets: Dictionary = {}
## Minen: Kennung -> { "owner", "pos", "age", "trigger" (< 0 = nicht ausgelöst), "node", "light" }
var _mines: Dictionary = {}
## Panzer: Spieler -> Rückgabe von Look.build_tank (dazu "color", "aim", "smoke")
var _tanks: Dictionary = {}
## Turmrichtung je Spieler (gemeldet bzw. eigene)
var _aims: Dictionary = {}
## Zähler der Ereignisse, die alle Rechner gleich sehen müssen (Netztest tools/mongo_panzer_lauf.sh)
var event_counts := { "schuss": 0, "mine": 0, "boom": 0, "kiste": 0 }

# Lokal
var _camera: Camera3D
var _aim := 0.0
var _fire_cooldown := 0.0
var _mine_cooldown := 0.0
var _shot_seq := 0
var _aim_send := 0.0
## Eigene Schüsse (laufende Nummer), die schon vor der Bestätigung an einer Wand endeten
var _ended_shots: Dictionary = {}
var _sandbox: Sandbox
var _last_pos: Dictionary = {} # Spieler -> Ort im letzten Bild (Kettenspuren, Aufziehschlüssel)
var _clock: HudKit.Clock
var _tiles: PanzerHud.Tiles
var _ammo: PanzerHud.Ammo
var _gained: Dictionary = {}
var _center_label: Label
var _hint_label: Label
## Vorschau der eigenen Flugbahn (nur lokal, kein Netzverkehr)
var _preview_mesh: ImmediateMesh
var _preview_node: MeshInstance3D
var _preview_mat: StandardMaterial3D
var _feed: VBoxContainer

# Nur Server
var _timer := 0.0
var _next_id := 1
var _out_order: Array = []
var _round_kills: Dictionary = {} # Gruppe -> Abschüsse im laufenden Durchgang
var _aim_broadcast := 0.0
var _last_shot: Dictionary = {} # Spieler -> Zeitpunkt (ms)

# Nur Testbots
var _bot_think := 0.0
var _bot_path: Array[Vector2i] = []
var _bot_path_timer := 0.0
var _bot_wander := Vector2.ZERO
var _bot_wander_timer := 0.0
var _bot_mine_wait := 3.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_map_count = p_players.size()
	_build_map(_start_seed(p_players))
	_sandbox = Sandbox.new()
	add_child(_sandbox)
	_sandbox.build(_rules.extent())
	_alive = p_players.duplicate()
	for group in _groups():
		_points[group] = 0
	for id in p_players:
		_kills[id] = 0
	var spawn := _choose_spawns(p_players)
	_first_spawn = spawn
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for id in p_players:
		positions.append(spawn[id][0])
		facings.append(spawn[id][1])
	_avatars.spawn(p_players, positions, facings)
	for id in p_players:
		_setup_tank(id, spawn[id][1])
	# Netz-Sync: fremde Panzer beim Spieler vorausrechnen (Standard Extrapolation wie Sumo-Ring);
	# Treffer prüft der Server mit den gemeldeten Positionen
	_avatars.use_remote_motion("mongo_panzer")
	# etwas mehr als Fahrtempo: Panzer schieben sich auseinander
	_avatars.limit_movement(func(_id: int) -> float: return PlayerAvatar.SPEED * TANK_SPEED + 2.0)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = Camera3D.new()
		_camera.fov = 40.0
		add_child(_camera)
		_camera.current = true
		_place_camera()
		_build_hud()


func start() -> void:
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_server():
		_start_round()


func on_player_left(id: int) -> void:
	if _alive.has(id) and _state == State.FIGHT:
		_eliminate(id, -1, Loc.msg("%s hat das Spiel verlassen", [get_player_name(id)]))
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)


func force_finish() -> void:
	_finish_game()
	finish_now()


func record_variant() -> String:
	return lineup()


func _process(delta: float) -> void:
	if _state == State.FIGHT:
		_time_left = maxf(0.0, _time_left - delta)
	_update_tanks(delta)
	if _camera:
		_place_camera()
		_update_hud()
	if is_server() and GameManager.phase == GameManager.Phase.PLAYING and _state != State.DONE \
			and _state != State.WAITING:
		_timer -= delta
		if _timer <= 0.0:
			match _state:
				State.PREP:
					_begin_fight()
				State.FIGHT:
					_end_round()
				State.END:
					if _round >= DURCHGAENGE or is_last_party():
						_finish_game()
					else:
						_start_round()


func _physics_process(delta: float) -> void:
	_advance_bullets(delta)
	_advance_mines(delta)
	if is_server() and _state == State.FIGHT:
		_server_fight_tick(delta)
		_aim_broadcast -= delta
		if _aim_broadcast <= 0.0:
			_aim_broadcast = 0.1
			rpc_clients(&"_rpc_aims", _aims)
	_local_tick(delta)
	_update_preview()


# --- Gruppen (Spieler solo, Teams im Team-Modus) -----------------------------------

func _groups() -> Array:
	if is_team_mode():
		return range(teams.size())
	return players.duplicate()


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else id


func _alive_groups() -> Array:
	var result: Array = []
	for id in _alive:
		var group := _group_of(id)
		if not result.has(group):
			result.append(group)
	return result


## Trifft ein Geschoss oder eine Mine von shooter den Spieler victim? Teamkameraden nie, sich
## selbst schon.
func _can_hurt(shooter: int, victim: int) -> bool:
	if shooter == victim or shooter < 0:
		return true
	return not (is_team_mode() and get_team_of(shooter) == get_team_of(victim))


## Neueste Position eines Panzers. Auf dem Server die zuletzt gemeldete (ungepuffert).
func _tank_pos(id: int) -> Vector3:
	return _avatars.get_raw_position(id)


# --- Karte -------------------------------------------------------------------------

func _start_seed(p_players: Array[int]) -> int:
	var value := 7919
	for id in p_players:
		value = (value * 31 + id) % 2147483647
	return value


func _build_map(seed_value: int) -> void:
	for child in _arena_root.get_children():
		child.queue_free()
	_rules = Rules.generate(_map_count, seed_value)
	if has_mutation("querschlaeger"):
		_rules.max_bounces = Rules.WILD_BOUNCES
	_crates = Look.build_arena(_arena_root, _rules)


## Startplätze: Peer-ID -> [Position, Blickrichtung zur Mitte]. Teams stehen nebeneinander.
func _choose_spawns(ids: Array[int]) -> Dictionary:
	var order: Array[int] = []
	if is_team_mode():
		for team: Array in teams:
			for id: int in team:
				if ids.has(id):
					order.append(id)
	else:
		order = ids.duplicate()
		order.shuffle()
	var result := {}
	var count := _rules.spawns.size()
	for i in order.size():
		# Startplätze liegen rund um die Mitte; Teams bekommen benachbarte
		var slot := (i * count) / maxi(1, order.size()) if order.size() < count else i % count
		var pos := _rules.spawn_position(slot)
		result[order[i]] = [pos, atan2(pos.x, pos.z)]
	return result


# --- Server: Ablauf ----------------------------------------------------------------

func _start_round() -> void:
	_round += 1
	_alive.clear()
	for id in players:
		if NetworkManager.players.has(id):
			_alive.append(id)
	_out_order.clear()
	_round_kills.clear()
	var seed_value := _start_seed(players) if _round == 1 else randi()
	if _round > 1:
		_build_map(seed_value)
	var spawn := _first_spawn if _round == 1 and _alive.size() == players.size() else _choose_spawns(_alive)
	var data := { "round": _round, "seed": seed_value, "spawn": spawn, "points": _points.duplicate() }
	_timer = PREP_TIME
	for id: int in spawn:
		_avatars.allow_jump(id, spawn[id][0])
	_on_prepare(data)
	rpc_clients(&"_rpc_prepare", data)


func _begin_fight() -> void:
	_timer = ROUND_TIME
	_on_fight()
	rpc_clients(&"_rpc_fight")


func _server_fight_tick(_delta: float) -> void:
	# Geschoss gegen Geschoss
	var ids: Array = _bullets.keys().filter(func(b: int) -> bool: return b > 0)
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Dictionary = _bullets.get(ids[i], {})
			var b: Dictionary = _bullets.get(ids[j], {})
			if a.is_empty() or b.is_empty():
				continue
			if (a["pos"] as Vector3).distance_to(b["pos"]) < BULLET_CLASH:
				_server_end_bullet(ids[i])
				_server_end_bullet(ids[j])
	# Geschoss gegen Mine und Panzer (Strecke seit dem letzten Schritt)
	for bullet_id: int in _bullets.keys():
		if bullet_id < 0 or not _bullets.has(bullet_id):
			continue
		var bullet: Dictionary = _bullets[bullet_id]
		var from: Vector3 = bullet.get("last", bullet["pos"])
		var to: Vector3 = bullet["pos"]
		for mine_id: int in _mines.keys():
			var mine: Dictionary = _mines[mine_id]
			if Rules.segment_distance(from, to, mine["pos"]) < MINE_SHOT:
				_server_end_bullet(bullet_id)
				_explode_mine(mine_id)
				break
		if not _bullets.has(bullet_id):
			continue
		for id in _alive.duplicate():
			if id == bullet["owner"] and bullet["age"] < OWN_GRACE:
				continue
			if not _can_hurt(bullet["owner"], id):
				continue
			if Rules.segment_distance(from, to, _tank_pos(id)) < HIT_RADIUS:
				_server_end_bullet(bullet_id)
				_eliminate(id, bullet["owner"], "")
				break
	# Minen: scharf machen, auslösen, hochgehen
	for mine_id: int in _mines.keys():
		if not _mines.has(mine_id):
			continue
		var mine: Dictionary = _mines[mine_id]
		if float(mine["trigger"]) >= 0.0:
			if float(mine["trigger"]) <= 0.0:
				_explode_mine(mine_id)
			continue
		var go := float(mine["age"]) >= MINE_FUSE
		if not go and float(mine["age"]) >= MINE_ARM:
			for id in _alive:
				if id != mine["owner"] and _can_hurt(mine["owner"], id) \
						and _flat_distance(_tank_pos(id), mine["pos"]) < MINE_TRIGGER:
					go = true
					break
		if go:
			_trigger_mine(mine_id, MINE_DELAY)
	if (_alive_groups().size() <= 1 and players.size() > 1) or _alive.is_empty():
		_timer = minf(_timer, 1.5)


func _server_end_bullet(bullet_id: int) -> void:
	if not _bullets.has(bullet_id):
		return
	var pos: Vector3 = _bullets[bullet_id]["pos"]
	_on_bullet_end(bullet_id, pos)
	rpc_clients(&"_rpc_bullet_end", bullet_id, pos)


func _trigger_mine(mine_id: int, delay: float) -> void:
	var mine: Dictionary = _mines.get(mine_id, {})
	if mine.is_empty() or (float(mine["trigger"]) >= 0.0 and float(mine["trigger"]) <= delay):
		return
	_on_mine_trigger(mine_id, delay)
	rpc_clients(&"_rpc_mine_trigger", mine_id, delay)


func _explode_mine(mine_id: int) -> void:
	if not _mines.has(mine_id):
		return
	var mine: Dictionary = _mines[mine_id]
	var center: Vector3 = mine["pos"]
	var owner: int = mine["owner"]
	# Kisten im Umkreis (Mittelpunkt der Zelle nah genug)
	var crates: Array = []
	var c := _rules.cell_of(center)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var n := c + Vector2i(dx, dz)
			if _rules.get_cell(n) == Rules.Cell.CRATE \
					and _flat_distance(_rules.cell_center(n), center) < MINE_RADIUS + Rules.CELL * 0.35:
				crates.append(_rules.index_of(n))
	_on_mine_boom(mine_id, crates)
	rpc_clients(&"_rpc_mine_boom", mine_id, crates)
	# Geschosse im Umkreis verschwinden, andere Minen gehen gleich mit hoch
	for bullet_id: int in _bullets.keys():
		if bullet_id > 0 and _flat_distance(_bullets[bullet_id]["pos"], center) < MINE_RADIUS:
			_server_end_bullet(bullet_id)
	for other: int in _mines.keys():
		if _flat_distance(_mines[other]["pos"], center) < MINE_RADIUS:
			_trigger_mine(other, MINE_CHAIN_DELAY)
	if _state != State.FIGHT:
		return
	for id in _alive.duplicate():
		if _can_hurt(owner, id) and _flat_distance(_tank_pos(id), center) < MINE_RADIUS:
			_eliminate(id, owner, "")


func _eliminate(victim: int, killer: int, cause: Variant) -> void:
	if not _alive.has(victim):
		return
	var group := _group_of(victim)
	_alive.erase(victim)
	if killer >= 0 and killer != victim and _can_hurt(killer, victim) and players.has(killer):
		_kills[killer] = int(_kills.get(killer, 0)) + 1
		var killer_group := _group_of(killer)
		_round_kills[killer_group] = int(_round_kills.get(killer_group, 0)) + 1
	NetworkManager.log_info("Mongo-Panzer: %s ist raus (%s)" % [get_player_name(victim),
			Loc.german(cause) if Loc.german(cause) != "" else "eigener Schuss" if killer == victim else "von %s" % get_player_name(killer)])
	if not _alive_groups().has(group):
		_out_order.append([group])
	_on_out(victim, killer, cause)
	rpc_clients(&"_rpc_out", victim, killer, cause)


func _end_round() -> void:
	# Plätze: Überlebende gemeinsam vorn, dann umgekehrte Ausscheide-Reihenfolge; dazu je Abschuss 1
	var placing: Array = []
	var alive_groups := _alive_groups()
	if not alive_groups.is_empty():
		placing.append(alive_groups)
	for i in range(_out_order.size() - 1, -1, -1):
		placing.append(_out_order[i])
	var group_count := 0
	for place: Array in placing:
		group_count += place.size()
	var gained := {}
	for index in placing.size():
		for group: int in placing[index]:
			gained[group] = group_count - index
	for group: int in _round_kills:
		gained[group] = int(gained.get(group, 0)) + int(_round_kills[group])
	for group: int in gained:
		_points[group] = int(_points.get(group, 0)) + int(gained[group])
	var winners: Array = placing[0] if not placing.is_empty() else []
	var result := { "round": _round, "winners": winners, "gained": gained, "points": _points.duplicate() }
	_timer = END_TIME
	NetworkManager.log_info("Mongo-Panzer: Durchgang %d – Punkte %s" % [_round, str(gained)])
	_on_round_end(result)
	rpc_clients(&"_rpc_round_end", result)


func _finish_game() -> void:
	if _state == State.DONE or not is_server():
		return
	var ranking: Array
	if is_team_mode():
		var team_scores: Array = []
		for t in teams.size():
			team_scores.append(_points.get(t, 0))
		ranking = make_team_ranking(team_scores)
	else:
		ranking = make_ranking(_points)
	# Rekord: meiste Abschüsse eines Spielers in einer Partie
	var best_kills := 0
	var best_id := -1
	for id: int in _kills:
		if int(_kills[id]) > best_kills:
			best_kills = int(_kills[id])
			best_id = id
	if best_id >= 0 and _kills.values().count(best_kills) == 1:
		report_record([best_id], best_kills)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var text := winner_message(winner_labels(best))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish_after(ranking)


# --- Server: Eingaben ----------------------------------------------------------------

## Schuss: Position der Mündung (wie der Schütze sie sieht), Richtung und laufende Nummer.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(pos: Vector3, yaw: float, seq: int) -> void:
	if not is_server() or _state != State.FIGHT:
		return
	var shooter := get_sender_id()
	if not _alive.has(shooter) or not pos.is_finite() or not is_finite(yaw):
		return
	if _own_bullets(shooter) >= MAX_BULLETS:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_shot.get(shooter, -100000)) < int((FIRE_COOLDOWN - 0.1) * 1000.0):
		return
	if _flat_distance(pos, _tank_pos(shooter)) > SHOT_TOLERANCE:
		return
	pos.y = Rules.BULLET_Y
	var dir := Rules.dir_of(yaw)
	# Mündung in der Wand: kein Schuss (wie bei einem Rohr, das an der Mauer klebt)
	if not _rules.line_of_sight(_tank_pos(shooter), pos):
		return
	_last_shot[shooter] = now
	var bullet_id := _next_id
	_next_id += 1
	_on_shot(bullet_id, shooter, seq, pos, dir)
	rpc_clients(&"_rpc_shot", bullet_id, shooter, seq, pos, dir)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_lay_mine(pos: Vector3) -> void:
	if not is_server() or _state != State.FIGHT:
		return
	var owner := get_sender_id()
	if not _alive.has(owner) or not pos.is_finite() or _flat_distance(pos, _tank_pos(owner)) > SHOT_TOLERANCE:
		return
	if not NetworkManager.allow_request(owner, "mine", int((MINE_COOLDOWN - 0.2) * 1000.0)):
		return
	var count := 0
	for mine: Dictionary in _mines.values():
		if mine["owner"] == owner:
			count += 1
	if count >= MAX_MINES or _rules.is_solid(_rules.cell_of(pos)):
		return
	pos.y = 0.0
	var mine_id := _next_id
	_next_id += 1
	_on_mine_placed(mine_id, owner, pos)
	rpc_clients(&"_rpc_mine_placed", mine_id, owner, pos)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_aim(yaw: float) -> void:
	if is_server() and is_finite(yaw) and players.has(get_sender_id()):
		_aims[get_sender_id()] = wrapf(yaw, -PI, PI)


# --- Ereignisse (Server ruft direkt auf, Clients per RPC) -----------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_prepare(data: Dictionary) -> void:
	if int(data["round"]) > 1 or _rules == null or _rules.seed_value != int(data["seed"]):
		_build_map(int(data["seed"]))
	_on_prepare(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_fight() -> void:
	_on_fight()


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(bullet_id: int, owner: int, seq: int, pos: Vector3, dir: Vector3) -> void:
	_on_shot(bullet_id, owner, seq, pos, dir)


@rpc("authority", "call_remote", "reliable")
func _rpc_bullet_end(bullet_id: int, pos: Vector3) -> void:
	_on_bullet_end(bullet_id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_placed(mine_id: int, owner: int, pos: Vector3) -> void:
	_on_mine_placed(mine_id, owner, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_trigger(mine_id: int, delay: float) -> void:
	_on_mine_trigger(mine_id, delay)


@rpc("authority", "call_remote", "reliable")
func _rpc_mine_boom(mine_id: int, crates: Array) -> void:
	_on_mine_boom(mine_id, crates)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_aims(aims: Dictionary) -> void:
	for id: int in aims:
		var own := _avatars.local_avatar
		if own == null or id != own.player_id:
			_aims[id] = float(aims[id])


@rpc("authority", "call_remote", "reliable")
func _rpc_out(victim: int, killer: int, cause: Variant) -> void:
	_alive.erase(victim)
	_on_out(victim, killer, cause)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(result: Dictionary) -> void:
	_on_round_end(result)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: Variant, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_prepare(data: Dictionary) -> void:
	_state = State.PREP
	_round = data["round"]
	_gained = {}
	_sandbox.clear_tracks()
	_last_pos.clear()
	_clear_projectiles()
	var spawn: Dictionary = data["spawn"]
	_alive.clear()
	for id: int in spawn:
		_alive.append(id)
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		avatar.visible = true
		avatar.hide_model = false
		avatar.controls_enabled = false
		_set_wrecked(id, false)
		_aims[id] = float(spawn[id][1])
		if avatar.is_local:
			avatar.teleport(spawn[id][0], spawn[id][1])
			_aim = spawn[id][1]
	_fire_cooldown = 0.0
	_mine_cooldown = 0.0
	_bot_think = randf_range(0.4, 1.0)
	_bot_path.clear()
	_bot_mine_wait = randf_range(3.0, 6.0)
	_time_left = ROUND_TIME
	if _center_label:
		_center_label.text = tr("Durchgang %d / %d") % [_round, DURCHGAENGE]
		_update_scores(data.get("points", _points))


func _on_fight() -> void:
	_state = State.FIGHT
	_time_left = ROUND_TIME
	var own := _avatars.local_avatar
	if own and _alive.has(own.player_id):
		own.controls_enabled = true
	if _center_label:
		_center_label.text = "Los!"
		_after(1.0, func() -> void:
			if _state == State.FIGHT and _center_label.text == "Los!":
				_center_label.text = "")


func _on_shot(bullet_id: int, owner: int, seq: int, pos: Vector3, dir: Vector3) -> void:
	if _state != State.FIGHT:
		return
	event_counts["schuss"] += 1
	var own := _avatars.local_avatar
	if own and owner == own.player_id and _ended_shots.has(seq):
		_ended_shots.erase(seq)
		return
	if own and owner == own.player_id and _bullets.has(-seq):
		# Eigener Schuss ist schon unterwegs: nur die Kennung des Servers übernehmen
		var bullet: Dictionary = _bullets[-seq]
		_bullets.erase(-seq)
		_bullets[bullet_id] = bullet
		return
	_spawn_bullet(bullet_id, owner, pos, dir)


func _spawn_bullet(bullet_id: int, owner: int, pos: Vector3, dir: Vector3) -> void:
	var bullet := { "owner": owner, "pos": pos, "dir": dir.normalized(), "bounces": 0, "age": 0.0, "node": null }
	_bullets[bullet_id] = bullet
	if NetworkManager.is_dedicated_server():
		return
	var node := Look.make_bullet()
	_effects.add_child(node)
	node.global_position = pos
	node.rotation.y = Rules.yaw_of(dir)
	bullet["node"] = node
	Sfx.play_at("mg_schuss", pos, -6.0, 18.0, 0.1, 0.7)
	Look.burst(_effects, pos, Color(1.0, 0.8, 0.4), 8, 2.5, 0.08, 0.25)
	var tank: Dictionary = _tanks.get(owner, {})
	if not tank.is_empty():
		# Rückstoß des Turms
		var turret: Node3D = tank["turret"]
		var tween := create_tween()
		tween.tween_property(turret, "scale", Vector3(1.0, 1.0, 0.85), 0.05)
		tween.tween_property(turret, "scale", Vector3.ONE, 0.15)


func _on_bullet_end(bullet_id: int, pos: Vector3) -> void:
	var bullet: Dictionary = _bullets.get(bullet_id, {})
	if bullet.is_empty():
		return
	_bullets.erase(bullet_id)
	_free_bullet_node(bullet)
	if bullet_id < 0:
		_ended_shots[-bullet_id] = true
	if not NetworkManager.is_dedicated_server():
		Look.burst(_effects, pos, Color(1.0, 0.85, 0.5), 10, 3.0, 0.08, 0.35)
		Sfx.play_at("landung", pos, -10.0, 12.0, 0.1, 1.6)


func _free_bullet_node(bullet: Dictionary) -> void:
	var node: Node3D = bullet.get("node")
	if node == null or not is_instance_valid(node):
		return
	# Rauchspur noch kurz stehen lassen
	var trail: CPUParticles3D = node.get_node_or_null("Trail")
	if trail:
		trail.emitting = false
		node.get_child(0).visible = false
		_after(0.6, node.queue_free)
	else:
		node.queue_free()


func _on_mine_placed(mine_id: int, owner: int, pos: Vector3) -> void:
	if _state != State.FIGHT:
		return
	event_counts["mine"] += 1
	var mine := { "owner": owner, "pos": pos, "age": 0.0, "trigger": -1.0, "node": null, "light": null }
	_mines[mine_id] = mine
	if NetworkManager.is_dedicated_server():
		return
	var look := Look.make_mine()
	_effects.add_child(look["root"])
	(look["root"] as Node3D).global_position = pos
	mine["node"] = look["root"]
	mine["light"] = look["light"]
	Sfx.play_at("druck", pos, -6.0, 12.0)


func _on_mine_trigger(mine_id: int, delay: float) -> void:
	var mine: Dictionary = _mines.get(mine_id, {})
	if mine.is_empty():
		return
	mine["trigger"] = delay
	if not NetworkManager.is_dedicated_server():
		Sfx.play_at("pieps", mine["pos"], -4.0, 14.0, 0.0, 1.4)


func _on_mine_boom(mine_id: int, crates: Array) -> void:
	var mine: Dictionary = _mines.get(mine_id, {})
	if not mine.is_empty():
		event_counts["boom"] += 1
		_mines.erase(mine_id)
		var node: Node3D = mine.get("node")
		if node and is_instance_valid(node):
			node.queue_free()
		if not NetworkManager.is_dedicated_server():
			Explosion.spawn(_effects, (mine["pos"] as Vector3) + Vector3(0, 0.4, 0), 0.8, 30.0)
			_flash_ring(mine["pos"])
	for index: int in crates:
		var c := Vector2i(index % _rules.width, index / _rules.width)
		if _rules.destroy_crate(c):
			event_counts["kiste"] += 1
			var body: StaticBody3D = _crates.get(c)
			_crates.erase(c)
			if body and is_instance_valid(body):
				if not NetworkManager.is_dedicated_server():
					Look.burst(_effects, body.global_position + Vector3(0, 0.6, 0), Look.CRATE_COLOR, 18, 5.0, 0.16, 0.9)
				body.queue_free()


func _on_out(victim: int, killer: int, cause: Variant) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		avatar.controls_enabled = false
		avatar.hide_model = true
		_set_wrecked(victim, true)
		if not NetworkManager.is_dedicated_server():
			Explosion.spawn(_effects, avatar.global_position + Vector3(0, 0.6, 0), 0.6, 30.0)
	if _feed == null:
		return
	if Loc.render(cause) != "":
		_add_feed(Loc.render(cause))
	elif killer == victim:
		_add_feed(tr("%s hat sich selbst erwischt") % get_player_name(victim))
	elif killer >= 0:
		_add_feed("%s  →  %s" % [get_player_name(killer), get_player_name(victim)])
	else:
		_add_feed(tr("%s ist raus") % get_player_name(victim))
	if victim == local_id():
		_center_label.text = "Getroffen! Du bist raus." if killer != victim else "Autsch, dein eigener Schuss!"
		_after(2.0, func() -> void:
			if _center_label.text.begins_with("Getroffen") or _center_label.text.begins_with("Autsch"): # noloc
				_center_label.text = "")
	elif killer == local_id():
		var shot := tr("Abschuss: %s!") % get_player_name(victim)
		_center_label.text = shot
		_after(1.5, func() -> void:
			if _center_label.text == shot:
				_center_label.text = "")


func _on_round_end(result: Dictionary) -> void:
	_state = State.END
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	_points = result["points"]
	var winners: Array = result["winners"]
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar and winners.has(_group_of(id)):
			avatar.forced_anim = "cheer"
			_after(END_TIME - 0.5, func() -> void:
				if is_instance_valid(avatar):
					avatar.forced_anim = "sit")
	if _center_label == null:
		return
	var names: Array = winners.map(func(g: int) -> String: return Loc.render(group_label(g)))
	if names.is_empty():
		_center_label.text = tr("Durchgang %d: keiner übrig!") % result["round"]
	elif names.size() == 1:
		_center_label.text = tr("%s gewinnt Durchgang %d!") % [names[0], result["round"]]
	else:
		_center_label.text = tr("Zeit um! Unentschieden zwischen %s") % ", ".join(names)
	_update_scores(result["points"], result["gained"])


func _on_player_left(id: int) -> void:
	var tank: Dictionary = _tanks.get(id, {})
	_tanks.erase(id)
	if not tank.is_empty() and is_instance_valid(tank["root"]):
		(tank["root"] as Node3D).queue_free()
	_avatars.remove(id)


func _on_game_over(text: Variant, winners: Array) -> void:
	_state = State.DONE
	_clear_projectiles()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		if winners.has(avatar.player_id):
			avatar.hide_model = false
			avatar.forced_anim = "cheer"
	if _center_label:
		_center_label.text = Loc.render(text)


func _clear_projectiles() -> void:
	for bullet: Dictionary in _bullets.values():
		_free_bullet_node(bullet)
	_bullets.clear()
	for mine: Dictionary in _mines.values():
		var node: Node3D = mine.get("node")
		if node and is_instance_valid(node):
			node.queue_free()
	_mines.clear()


# --- Geschosse und Minen bewegen (alle Rechner) --------------------------------------

func _advance_bullets(delta: float) -> void:
	for bullet_id: int in _bullets.keys():
		var bullet: Dictionary = _bullets[bullet_id]
		bullet["age"] = float(bullet["age"]) + delta
		bullet["last"] = bullet["pos"]
		if float(bullet["age"]) > BULLET_LIFE or (bullet_id < 0 and float(bullet["age"]) > 1.5):
			# Zu alt oder eigener Schuss, den der Server nie bestätigt hat
			_bullets.erase(bullet_id)
			_free_bullet_node(bullet)
			continue
		var res := _rules.trace(bullet["pos"], bullet["dir"], BULLET_SPEED * delta,
				_rules.max_bounces - int(bullet["bounces"]))
		bullet["pos"] = res["pos"]
		bullet["dir"] = res["dir"]
		bullet["bounces"] = int(bullet["bounces"]) + int(res["bounces"])
		var node: Node3D = bullet.get("node")
		if node and is_instance_valid(node):
			node.global_position = res["pos"]
			node.rotation.y = Rules.yaw_of(res["dir"])
			if int(res["bounces"]) > 0 and not res["dead"]:
				Sfx.play_at("pieps", res["pos"], -16.0, 10.0, 0.1, 2.2)
				Look.burst(_effects, res["pos"], Color(1.0, 0.9, 0.6), 5, 2.0, 0.06, 0.2)
		if res["dead"]:
			# Ein Wandkontakt zu viel: auf allen Rechnern gleich gerechnet, der Server meldet es trotzdem
			if is_server() and bullet_id > 0:
				_server_end_bullet(bullet_id)
			else:
				_on_bullet_end(bullet_id, res["pos"])


func _advance_mines(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for mine: Dictionary in _mines.values():
		mine["age"] = float(mine["age"]) + delta
		if float(mine["trigger"]) >= 0.0:
			mine["trigger"] = maxf(0.0, float(mine["trigger"]) - delta)
		var light: StandardMaterial3D = mine.get("light")
		if light == null:
			continue
		var energy := 0.0
		if float(mine["trigger"]) >= 0.0:
			energy = 6.0 if fmod(t, 0.12) < 0.06 else 0.5
		elif float(mine["age"]) >= MINE_ARM:
			# Je näher am Selbstzünden, desto schneller
			var period := lerpf(1.0, 0.25, clampf(float(mine["age"]) / MINE_FUSE, 0.0, 1.0))
			energy = 4.0 if fmod(t, period) < 0.12 else 0.3
		light.emission_energy_multiplier = energy


func _own_bullets(owner: int) -> int:
	var count := 0
	for bullet: Dictionary in _bullets.values():
		if bullet["owner"] == owner:
			count += 1
	return count


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Panzer --------------------------------------------------------------------------

func _setup_tank(id: int, facing: float) -> void:
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	avatar.speed_factor = TANK_SPEED
	avatar.jump_factor = 0.0
	avatar.forced_anim = "sit"
	# Runde Kollision so groß wie der Panzer (statt der Kapsel der Figur)
	var col: CollisionShape3D = avatar.get_node_or_null("Collision")
	if col:
		var shape := CylinderShape3D.new()
		shape.radius = TANK_RADIUS
		shape.height = 1.0
		col.shape = shape
		col.position = Vector3(0, 0.5, 0)
	# Figur sitzt in der Luke
	avatar.character.scale = Vector3.ONE * 0.55
	avatar.character.position = Vector3(0, 0.86, 0.04)
	var team_color := Color(0, 0, 0, 0)
	if is_team_mode():
		team_color = Teams.team_color(get_team_of(id))
	var color := NetworkManager.get_player_color(id)
	var tank := Look.build_tank(color, team_color)
	tank["color"] = color
	avatar.add_child(tank["root"])
	_tanks[id] = tank
	_aims[id] = facing


## Wanne folgt der Fahrtrichtung, Turm und Figur dem Ziel; Wracks rauchen.
func _update_tanks(delta: float) -> void:
	var own := _avatars.local_avatar
	for id: int in _tanks:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var tank: Dictionary = _tanks[id]
		(tank["hull"] as Node3D).rotation.y = avatar.facing
		var at := avatar.global_position
		var moved: float = at.distance_to(_last_pos.get(id, at))
		_last_pos[id] = at
		if moved > 0.0005 and moved < 1.0 and _alive.has(id):
			(tank["key"] as Node3D).rotation.z += moved * 3.5
			_sandbox.track(id, at, avatar.facing)
		var target: float = _aim if own and id == own.player_id else float(_aims.get(id, avatar.facing))
		var turret: Node3D = tank["turret"]
		if own and id == own.player_id:
			turret.rotation.y = target
		else:
			turret.rotation.y = lerp_angle(turret.rotation.y, target, 1.0 - exp(-14.0 * delta))
		avatar.character.position = Vector3(0, 0.86, 0.04).rotated(Vector3.UP, turret.rotation.y)
		avatar.character.rotation.y = turret.rotation.y


func _set_wrecked(id: int, wrecked: bool) -> void:
	var tank: Dictionary = _tanks.get(id, {})
	if tank.is_empty():
		return
	Look.set_wrecked(tank, tank["color"], wrecked)
	var smoke: CPUParticles3D = tank.get("smoke")
	if wrecked and smoke == null and not NetworkManager.is_dedicated_server():
		smoke = Look.make_smoke()
		(tank["root"] as Node3D).add_child(smoke)
		tank["smoke"] = smoke
	if smoke:
		smoke.emitting = wrecked


# --- Lokal: Zielen, Schießen, Minen --------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if GameManager.local_menu_open or not _own_alive():
		return
	var own := _avatars.local_avatar
	if own.bot:
		return
	if event.is_action_pressed("primary"):
		_try_fire()
	elif event.is_action_pressed("aim") or event.is_action_pressed("jump"):
		_try_mine()


func _own_alive() -> bool:
	var own := _avatars.local_avatar
	return own != null and _alive.has(own.player_id)


## Mündung des eigenen Panzers bei Turmrichtung yaw
func _muzzle(yaw: float) -> Vector3:
	var own := _avatars.local_avatar
	var pos := own.global_position + Rules.dir_of(yaw) * MUZZLE
	pos.y = Rules.BULLET_Y
	return pos


func _try_fire() -> bool:
	var own := _avatars.local_avatar
	if own == null or _state != State.FIGHT or not _own_alive() or _fire_cooldown > 0.0:
		return false
	if _own_bullets(own.player_id) >= MAX_BULLETS:
		return false
	var pos := _muzzle(_aim)
	if not _rules.line_of_sight(own.global_position, pos):
		Sfx.play_at("daneben", pos, -10.0, 8.0)
		return false
	_fire_cooldown = FIRE_COOLDOWN
	_shot_seq += 1
	if not is_server():
		_spawn_bullet(-_shot_seq, own.player_id, pos, Rules.dir_of(_aim))
	rpc_server(&"_rpc_fire", pos, _aim, _shot_seq)
	return true


## Zielhilfe: Linie der Flugbahn samt Abprallern; rot, wenn der Schuss den eigenen Panzer träfe.
func _update_preview() -> void:
	var own := _avatars.local_avatar if _avatars else null
	var show := own != null and not own.bot and _state == State.FIGHT and _own_alive() \
			and _camera != null and not GameManager.local_menu_open
	var start := Vector3.ZERO
	if show:
		start = _muzzle(_aim)
		show = _rules.line_of_sight(own.global_position, start)
	if not show:
		if _preview_node:
			_preview_node.visible = false
		return
	if _preview_node == null:
		_preview_mesh = ImmediateMesh.new()
		_preview_mat = StandardMaterial3D.new()
		_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_preview_mat.no_depth_test = true
		_preview_mat.albedo_color = PREVIEW_COLOR
		_preview_node = MeshInstance3D.new()
		_preview_node.mesh = _preview_mesh
		_preview_node.material_override = _preview_mat
		_preview_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview_node.top_level = true
		_effects.add_child(_preview_node)
	var res := _rules.preview(start, Rules.dir_of(_aim), BULLET_SPEED * BULLET_LIFE,
			own.global_position, HIT_RADIUS, OWN_GRACE * BULLET_SPEED)
	_preview_mat.albedo_color = PREVIEW_COLOR_SELF if res["hits_self"] else PREVIEW_COLOR
	_preview_mesh.clear_surfaces()
	_preview_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point: Vector3 in res["points"]:
		_preview_mesh.surface_add_vertex(point)
	_preview_mesh.surface_end()
	_preview_node.global_transform = Transform3D.IDENTITY
	_preview_node.visible = true


func _try_mine() -> bool:
	var own := _avatars.local_avatar
	if own == null or _state != State.FIGHT or not _own_alive() or _mine_cooldown > 0.0:
		return false
	var count := 0
	for mine: Dictionary in _mines.values():
		if mine["owner"] == own.player_id:
			count += 1
	if count >= MAX_MINES:
		return false
	_mine_cooldown = MINE_COOLDOWN
	rpc_server(&"_rpc_lay_mine", own.global_position)
	return true


func _local_tick(delta: float) -> void:
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_mine_cooldown = maxf(0.0, _mine_cooldown - delta)
	var own := _avatars.local_avatar
	if own == null or not _alive.has(own.player_id) or _state == State.DONE:
		return
	if own.bot:
		if _state == State.FIGHT:
			_bot_tick(delta)
	elif _camera and not GameManager.local_menu_open and _state != State.END:
		var target := _mouse_on_ground() if MenuPad.pad() < 0 else _stick_target(own.global_position)
		if target.is_finite():
			var flat := Vector3(target.x - own.global_position.x, 0, target.z - own.global_position.z)
			if flat.length() > 0.2:
				_aim = Rules.yaw_of(flat)
	_aims[own.player_id] = _aim
	_aim_send -= delta
	if _aim_send <= 0.0 and not is_server():
		_aim_send = 0.066
		rpc_server(&"_rpc_aim", _aim)
	if _state != State.FIGHT:
		return
	# Weicher Abstand zu anderen Panzern (fremde Figuren haben keine Kollision)
	var pos := own.global_position
	for id in _alive:
		if id == own.player_id:
			continue
		var other := _avatars.get_avatar(id)
		if other == null:
			continue
		var offset := pos - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < BODY_DISTANCE and distance > 0.01:
			var push := offset / distance * (BODY_DISTANCE - distance)
			own.global_position += push * 0.5
			own.velocity += push * 4.0
	# Wracks sind Hindernisse wie die anderen auch
	for id in players:
		if _alive.has(id) or id == own.player_id:
			continue
		var wreck := _avatars.get_avatar(id)
		if wreck == null:
			continue
		var offset := pos - wreck.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < BODY_DISTANCE and distance > 0.01:
			own.global_position += offset / distance * (BODY_DISTANCE - distance) * 0.5


## Controller: Punkt in der Richtung des rechten Sticks (INF = losgelassen, dann bleibt der Turm stehen). Erst ab halbem
## Ausschlag, sonst verreißt der zurückfedernde Stick das Ziel. Die Kamera ist nie gedreht: rechts ist +X, unten +Z.
func _stick_target(from: Vector3) -> Vector3:
	var stick := PadPlay.stick_of(MenuPad.pad(), JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	return from + Vector3(stick.x, 0.0, stick.y) if stick.length() >= AIM_STICK else Vector3.INF


## Punkt auf Höhe der Geschosse unter dem Mauszeiger (INF, wenn keiner)
func _mouse_on_ground() -> Vector3:
	var mouse := get_viewport().get_mouse_position()
	var origin := _camera.project_ray_origin(mouse)
	var normal := _camera.project_ray_normal(mouse)
	if absf(normal.y) < 0.01:
		return Vector3.INF
	var t := (Rules.BULLET_Y - origin.y) / normal.y
	return origin + normal * t if t > 0.0 else Vector3.INF


## Kamera schräg von oben, so weit weg, dass die ganze Arena ins Bild passt.
func _place_camera() -> void:
	var extent := _rules.extent()
	var pitch := deg_to_rad(62.0)
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(1.0, size.y)
	var half_v := deg_to_rad(_camera.fov) / 2.0
	var half_h := atan(tan(half_v) * aspect)
	var need_v := (extent.y / 2.0 * sin(pitch) + Look.WALL_HEIGHT * cos(pitch)) / tan(half_v)
	var need_h := (extent.x / 2.0 + 0.5) / tan(half_h)
	var distance := maxf(need_v, need_h) * 1.1 + extent.y * 0.12
	var center := Vector3(0, 0, 0.6)
	_camera.position = center + Vector3(0, sin(pitch), cos(pitch)) * distance
	_camera.rotation = Vector3(-pitch, 0, 0)


# --- Testbots ----------------------------------------------------------------------

## Fahrtrichtung: Geschossen und Minen ausweichen, sonst über das Raster zum nächsten Gegner,
## aber nicht zu nah heran.
func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	if own == null:
		return Vector2.ZERO
	var flat := Vector2(pos.x, pos.z)
	# Geschossen ausweichen: seitlich weg von der Flugbahn der nächsten 0,8 s
	for bullet: Dictionary in _bullets.values():
		var bpos: Vector3 = bullet["pos"]
		var bdir: Vector3 = bullet["dir"]
		if bullet["owner"] == own.player_id and float(bullet["age"]) < 0.4:
			continue
		var ahead := bpos + bdir * BULLET_SPEED * 0.8
		if Rules.segment_distance(bpos, ahead, pos) < 1.3:
			var side := Vector2(-bdir.z, bdir.x)
			var rel := flat - Vector2(bpos.x, bpos.z)
			if side.dot(rel) < 0.0:
				side = -side
			if _bot_free(pos, side):
				return side
			if _bot_free(pos, -side):
				return -side
	# Minen meiden (auch die eigenen)
	for mine: Dictionary in _mines.values():
		var away := flat - Vector2(mine["pos"].x, mine["pos"].z)
		if away.length() < MINE_RADIUS + 0.8:
			return away.normalized() if away.length() > 0.05 else Vector2.RIGHT
	var target := _bot_target(pos)
	if target < 0:
		return Vector2.ZERO
	var target_pos := _avatars.get_avatar(target).global_position
	var to := Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
	var sight := _rules.line_of_sight(pos, target_pos)
	if sight and to.length() < 4.5:
		var back := -to.normalized()
		return back if _bot_free(pos, back) else back.orthogonal()
	if sight and to.length() < 10.0:
		# Seitlich pendeln, damit er kein leichtes Ziel ist
		_bot_wander_timer -= get_physics_process_delta_time()
		if _bot_wander_timer <= 0.0:
			_bot_wander_timer = randf_range(0.6, 1.4)
			_bot_wander = to.normalized().orthogonal() * (1.0 if randf() < 0.5 else -1.0)
		return _bot_wander if _bot_free(pos, _bot_wander) else -_bot_wander
	# Über das Raster hinfahren
	_bot_path_timer -= get_physics_process_delta_time()
	var here := _rules.cell_of(pos)
	if _bot_path_timer <= 0.0 or _bot_path.is_empty():
		_bot_path_timer = 0.4
		_bot_path = _rules.find_path(here, _rules.cell_of(target_pos))
	while not _bot_path.is_empty() and _bot_path[0] == here:
		_bot_path.pop_front()
	if _bot_path.is_empty():
		return to.normalized()
	var next := _rules.cell_center(_bot_path[0])
	var dir := Vector2(next.x - pos.x, next.z - pos.z)
	return dir.normalized() if dir.length() > 0.05 else Vector2.ZERO


## Ist in dieser Richtung (1 m weit) Platz?
func _bot_free(pos: Vector3, dir: Vector2) -> bool:
	var probe := pos + Vector3(dir.x, 0, dir.y).normalized() * (TANK_RADIUS + 0.5)
	return not _rules.is_solid(_rules.cell_of(probe))


func _bot_target(pos: Vector3) -> int:
	var own := _avatars.local_avatar
	var best := -1
	var best_distance := INF
	for id in _alive:
		if id == own.player_id or not _can_hurt(own.player_id, id):
			continue
		var other := _avatars.get_avatar(id)
		if other and other.global_position.distance_to(pos) < best_distance:
			best_distance = other.global_position.distance_to(pos)
			best = id
	return best


## Zielen und Schießen: direkt, sonst über eine oder zwei Banden. Nie, wenn der Schuss ihn
## selbst oder einen Teamkameraden zuerst träfe. Dazu ab und zu eine Mine neben Gegnern.
func _bot_tick(delta: float) -> void:
	var own := _avatars.local_avatar
	_bot_think -= delta
	_bot_mine_wait -= delta
	var target := _bot_target(own.global_position)
	if target >= 0:
		var target_pos := _avatars.get_avatar(target).global_position
		var to := target_pos - own.global_position
		to.y = 0.0
		if _bot_mine_wait <= 0.0 and to.length() < 4.5:
			_bot_mine_wait = randf_range(4.0, 8.0)
			_try_mine()
		elif _fire_cooldown <= 0.0:
			_aim = lerp_angle(_aim, Rules.yaw_of(to), 1.0 - exp(-4.0 * delta))
	if _bot_think > 0.0:
		return
	_bot_think = BotLevel.reaction(randf_range(0.35, 0.7))
	var yaw := _bot_find_shot()
	if is_nan(yaw):
		return
	_aim = yaw + randf_range(-1.0, 1.0) * BotLevel.aim_error(0.05)
	if _bot_shot_safe(_aim):
		_try_fire()


## Bester Schusswinkel oder NAN: erst direkt, sonst BOT_ANGLES Winkel mit Banden durchprobieren.
func _bot_find_shot() -> float:
	var own := _avatars.local_avatar
	var pos := own.global_position
	var target := _bot_target(pos)
	if target < 0:
		return NAN
	var target_pos := _avatars.get_avatar(target).global_position
	var direct := Vector3(target_pos.x - pos.x, 0, target_pos.z - pos.z)
	if _rules.line_of_sight(pos, target_pos) and direct.length() < 22.0:
		return Rules.yaw_of(direct)
	var best := NAN
	var best_length := INF
	for i in BOT_ANGLES:
		var yaw := TAU * i / BOT_ANGLES
		var hit := _bot_path_hits(yaw)
		if hit > 0.0 and hit < best_length:
			best_length = hit
			best = yaw
	return best


## Wie weit fliegt ein Schuss bei yaw, bis er einen Gegner trifft? 0 = trifft keinen oder zuerst
## einen selbst bzw. einen aus dem eigenen Team.
func _bot_path_hits(yaw: float) -> float:
	var own := _avatars.local_avatar
	var start := _muzzle(yaw)
	if not _rules.line_of_sight(own.global_position, start):
		return 0.0
	var res := _rules.trace(start, Rules.dir_of(yaw), 24.0, _rules.max_bounces)
	var points: Array = res["points"]
	var travelled := 0.0
	for k in points.size() - 1:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var best_id := -1
		var best_t := INF
		for id in _alive:
			var other := _avatars.get_avatar(id)
			if other == null:
				continue
			var p := other.global_position
			var radius := HIT_RADIUS + (0.3 if id == own.player_id or not _can_hurt(own.player_id, id) else -0.1)
			if id == own.player_id and k == 0:
				continue # aus dem Rohr heraus trifft er sich nicht
			if Rules.segment_distance(a, b, p) < radius:
				var t := Vector2(p.x - a.x, p.z - a.z).length()
				if t < best_t:
					best_t = t
					best_id = id
		if best_id >= 0:
			if best_id == own.player_id or not _can_hurt(own.player_id, best_id):
				return 0.0
			return travelled + best_t
		travelled += a.distance_to(b)
	return 0.0


func _bot_shot_safe(yaw: float) -> bool:
	return _bot_path_hits(yaw) > 0.0


# --- Effekte ---------------------------------------------------------------------------

## Kurzer Ring auf dem Boden zeigt, wie weit die Mine reicht.
func _flash_ring(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = MINE_RADIUS - 0.12
	mesh.outer_radius = MINE_RADIUS
	mesh.rings = 24
	mesh.ring_segments = 4
	ring.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.6, 0.7, 0.2, 0.9)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effects.add_child(ring)
	ring.global_position = pos + Vector3(0, 0.08, 0)
	var tween := create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tween.tween_callback(ring.queue_free)


## callback nach seconds Sekunden aufrufen – nur solange das Minispiel existiert.
func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	var kit := HudKit.make(self)
	_tiles = PanzerHud.Tiles.new()
	kit.add(_tiles, HudKit.TOP, Vector2(0, -10))
	_clock = HudKit.Clock.new(tr("Durchgang %d/%d") % [1, DURCHGAENGE])
	kit.add(_clock, HudKit.TOP, Vector2(0, -10))
	_ammo = PanzerHud.Ammo.new()
	kit.add(_ammo, HudKit.BOTTOM_RIGHT, Vector2(6, 8))
	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	PartyTheme.make_title(_center_label, 38)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_hint_label = _make_label(16, Color(0.9, 0.9, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.position = Vector2(16, 132) # unter den Feldern der Spieler
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_scores(_points)


func _update_hud() -> void:
	_clock.set_caption(tr("Durchgang %d/%d") % [maxi(1, _round), DURCHGAENGE])
	_clock.set_time(_time_left)
	_show_tiles()
	_ammo.visible = _own_alive()
	if not _own_alive():
		if _avatars.local_avatar and _state == State.FIGHT:
			_hint_label.text = "Du bist raus – du schaust zu."
		elif _avatars.local_avatar == null:
			_hint_label.text = "Du schaust zu."
		else:
			_hint_label.text = ""
		return
	var own_id := _avatars.local_avatar.player_id
	var shots := MAX_BULLETS - _own_bullets(own_id)
	var mines := MAX_MINES
	for mine: Dictionary in _mines.values():
		if mine["owner"] == own_id:
			mines -= 1
	_ammo.set_ammo(shots, MAX_BULLETS, mines, MAX_MINES)
	if _state == State.PREP:
		_hint_label.text = Keybinds.fill(tr("{move} fahren  ·  {look} zielen  ·  {primary} schießen  ·  {aim} / {jump} Mine legen"))
	else:
		_hint_label.text = ""


## Neue Punkte zeigen; gained = Zugewinn im letzten Durchgang.
func _update_scores(points: Dictionary, gained: Dictionary = {}) -> void:
	_points = points
	_gained = gained
	if _tiles:
		_show_tiles()


## Ein Feld je Gruppe, immer in derselben Reihenfolge.
func _show_tiles() -> void:
	var list: Array = []
	for group: int in _groups():
		var members: Array = players.filter(func(id: int) -> bool: return _group_of(id) == group)
		var dots: Array = members.map(func(id: int) -> bool: return _alive.has(id)) if is_team_mode() else []
		var color: Color = Teams.team_color(group) if is_team_mode() else NetworkManager.get_player_color(group)
		list.append({ "name": Loc.render(group_label(group)), "color": color, "points": int(_points.get(group, 0)),
				"out": not members.any(func(id: int) -> bool: return _alive.has(id)), "own": members.has(local_id()), "dots": dots,
				"gain": " +%d" % int(_gained[group]) if int(_gained.get(group, 0)) > 0 else "" })
	_tiles.set_tiles(list)


func _add_feed(text: String) -> void:
	var label := _make_label(20, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
