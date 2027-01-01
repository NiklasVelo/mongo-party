extends Node3D
## MOBA-Baukasten: Einheiten, Klick-Bewegung, Fähigkeiten mit Zielen und Abklingzeiten,
## Schaden, Tod und Wiederbelebung samt Netzwerk. Ein Minispiel hängt eine MobaArena in seine
## Szene (Name „Arena“), ruft setup() und begin() auf und legt nur Karte und Regeln selbst fest.
##
## Netz (wie die anderen Minispiele): Der Server entscheidet. Clients schicken nur Wünsche
## (_rpc_cast, _rpc_attack); der Server prüft Leben, Abklingzeit und Reichweite, führt die
## Fähigkeit aus und schickt Ereignisse an alle. Die Bewegung der Figuren bleibt
## client-autoritativ (AvatarSync). Alle Spiellogik rechnet in der XZ-Ebene.
##
## Liegt dieser Ordner später in core/moba/, ändern sich nur die preload-Pfade.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const Champions := preload("res://minigames/liga_der_mongos/moba/champions.gd")
const CmdLine := preload("res://core/cmdline.gd")
const StateBuffer := preload("res://core/state_buffer.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const MobaAura := preload("res://minigames/liga_der_mongos/moba/moba_aura.gd")
const MobaFx := preload("res://minigames/liga_der_mongos/moba/moba_fx.gd")
const MobaBot := preload("res://minigames/liga_der_mongos/moba/moba_bot.gd")
const MobaCamera := preload("res://minigames/liga_der_mongos/moba/moba_camera.gd")
const MobaHud := preload("res://minigames/liga_der_mongos/moba/moba_hud.gd")
const MobaLane := preload("res://minigames/liga_der_mongos/moba/moba_lane.gd")
const MobaLaneView := preload("res://minigames/liga_der_mongos/moba/moba_lane_view.gd")
const MobaLevels := preload("res://minigames/liga_der_mongos/moba/moba_levels.gd")
const MobaMover := preload("res://minigames/liga_der_mongos/moba/moba_mover.gd")
const MobaPad := preload("res://minigames/liga_der_mongos/moba/moba_pad.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const MobaPathing := preload("res://minigames/liga_der_mongos/moba/moba_pathing.gd")
const MobaGear := preload("res://minigames/liga_der_mongos/moba/moba_gear.gd")
const MobaPick := preload("res://minigames/liga_der_mongos/moba/moba_pick.gd")
const MobaUnit := preload("res://minigames/liga_der_mongos/moba/moba_unit.gd")

const RESPAWN_TIME := 5.0
## So lange (s) dürfen alle vor der Runde ihren Champion wählen; wer nicht wählt, bekommt einen zufälligen.
const PICK_TIME := 15.0
## Haben alle gewählt, geht es nach höchstens so vielen Sekunden los (Zeit zum Umentscheiden).
const PICK_ALL_DONE := 2.0
## So lange steht nach der Wahl das Blatt mit den eigenen Fähigkeiten links.
const SHEET_TIME := 9.0
## Anzeige der Angriffe: Flugtempo der Geschosse (m/s) und Dauer von Hiebspur und Trefferblitz.
const SHOT_SPEED := 24.0
const SLASH_TIME := 0.24
const IMPACT_TIME := 0.28
const HP_SYNC_INTERVAL := 0.5
## Der Server lässt Angriffe etwas weiter als die Reichweite zu (Verzögerung der Positionen).
const ATTACK_SLACK := 1.2
const CAST_SLACK := 1.5
const ATTACK_REQUEST_INTERVAL := 0.15
## Kein Angriffsziel (IDs von Vasallen und Bauwerken sind negativ, 0 ist nie eine ID).
const NO_TARGET := 0
## Der Turm misst bis zum Rand der Figur: So viel weiter reicht der gezeichnete Kreis.
const CHAMPION_REACH := 0.6
## In diesem Abstand zum gegnerischen Turm (m) sieht man seine Reichweite.
const TOWER_RING_NEAR := 15.0

## Statuseffekte, die der Server an die Clients meldet (_rpc_status).
enum Status { STUN, ROOT, HASTE, SHIELD, ATTACK_SPEED, LIFESTEAL, HOT }

signal unit_died(unit: MobaUnit, killer_id: int)
signal unit_leveled(unit: MobaUnit)
signal unit_respawned(unit: MobaUnit)
## Auf jedem Rechner (Anzeige): Einheit besiegt, der eigene Spieler hat gewirkt bzw. angegriffen.
signal death_shown(unit: MobaUnit, killer_id: int)
signal own_cast(slot: int)
signal own_attack(target: MobaUnit)

var avatars: AvatarSync
var pathing: MobaPathing
var host: Minigame
## Team -> Array[Vector3] (Startplätze und Wiederbelebung)
var spawns: Dictionary = {}
## ID -> MobaUnit: Champions (Spieler-ID), Bauwerke und Vasallen (negative IDs)
var units: Dictionary = {}
## Bauwerk-ID -> Node3D (Anzeige), damit zerstörte Bauwerke verschwinden
var structure_nodes: Dictionary = {}
var lane: MobaLane
var lane_view: MobaLaneView
var team_colors: Array[Color] = [Color(1.0, 0.76, 0.15), Color(0.2, 0.82, 0.86)]
## Team -> Turm / Kern (aus units, beim Aufbau gesucht)
var towers: Dictionary = {}
var cores: Dictionary = {}
var running := false
var camera: MobaCamera
var hud: MobaHud
## Warnkreise am Boden: [{pos, radius, left, total, color, key}]; gemalt werden sie von moba_fx.gd
var warnings: Array = []
## Schwebende Zahlen: [{text, pos, age, color, size}] (size darf fehlen)
var floaters: Array = []
## Restzeit bis zur eigenen Wiederbelebung (Anzeige).
var respawn_left := 0.0
var spectate_index := 0
## Zum Testen und für Botläufe: alle Champions sind dieser (--moba-champion ID); leer = Zufall.
var forced_champion := ""
## Champion-Wahl vor der Runde: läuft sie, wie lange noch (Anzeige), wer hat was gewählt (ID -> Champion-ID).
var picking := false
var pick_left := 0.0
var picks: Dictionary = {}
var pick_panel: Control
## Anzeige der Angriffe für das HUD: Hiebspuren [{pos, dir, reach, age, color}] und
## Trefferblitze [{pos, age, color, size}] (age < 0: erscheint erst später).
var slashes: Array = []
var impacts: Array = []

# Nur Server
var _time := 0.0
## Wie oft wurde gezaubert (für das Protokoll und die Botläufe).
var cast_count := 0
var _next_id := 1
var _projectiles: Array = []
var _areas: Array = []
var _sync_timer := 0.0
var _server_pick_left := 0.0

# Lokal
var mover: MobaMover
var _bot: MobaBot
var _pad: MobaPad
var _attack_target := NO_TARGET
var _chase_timer := 0.0
var _attack_timer := 0.0
var _cast_lock := 0.0
var _move_repeat := 0.0
var _visual_projectiles: Dictionary = {}
## Fliegende Geschosse normaler Angriffe (Anzeige)
var _shots: Array = []
## Zauber und Treffer in der Welt (nur mit Bild)
var fx: MobaFx
var auras: Dictionary = {} # Champion-ID -> MobaAura
var _tower_rings: Dictionary = {} # Team -> Reichweite des Turms am Boden
var _tower_target: Dictionary = {} # Turm-ID -> worauf er zuletzt geschossen hat
var _bot_pick_in := -1.0


## lane_points: Weg der Vasallen (leer = keine Vasallen), pack_points: Heilpakete,
## p_structure_nodes: Anzeige der Bauwerke (nur mit Bild).
func setup(p_host: Minigame, p_avatars: AvatarSync, p_pathing: MobaPathing, p_spawns: Dictionary, p_units: Array,
		lane_points: Array[Vector3] = [], pack_points: Array[Vector3] = [], p_structure_nodes: Dictionary = {}) -> void:
	host = p_host
	avatars = p_avatars
	pathing = p_pathing
	spawns = p_spawns
	structure_nodes = p_structure_nodes
	for unit: MobaUnit in p_units:
		units[unit.id] = unit
	if not lane_points.is_empty():
		lane = MobaLane.new()
		lane.setup(self, lane_points, pack_points)
	for unit: MobaUnit in p_units:
		if unit.kind == MobaUnit.Kind.TOWER:
			towers[unit.team] = unit
		elif unit.kind == MobaUnit.Kind.CORE:
			cores[unit.team] = unit
	MobaActions.register()
	forced_champion = CmdLine.get_value("moba-champion", "")
	var own := avatars.local_avatar
	if own:
		mover = MobaMover.new(pathing)
		_pad = MobaPad.new(self)
		# Variante A: die eigene Figur läuft wie ein Bot entlang des Weges (WASD ist aus)
		if CmdLine.has_flag("bot"):
			_bot = MobaBot.new(self, own.player_id)
		own.bot = true
		own.bot_brain = mover.direction
		own.jump_factor = 0.0
		own.camera_yaw = 0.0
	if not NetworkManager.is_dedicated_server():
		camera = MobaCamera.new()
		camera.name = "MobaCamera"
		add_child(camera)
		camera.make_current()
		hud = MobaHud.new()
		hud.arena = self
		var layer := CanvasLayer.new()
		layer.name = "HudLayer"
		add_child(layer)
		layer.add_child(hud)
		hud.build_panels(self)
		fx = MobaFx.new()
		fx.name = "Zauber"
		add_child(fx)
		fx.setup(self)
		camera.target = own
		if own:
			camera.snap()


## Teamfarben für Anzeige (Lebensbalken, Ringe, Vasallen); nach setup() aufrufen.
func set_team_colors(colors: Array[Color]) -> void:
	team_colors = colors
	if hud:
		hud.team_colors = colors
	if lane and not NetworkManager.is_dedicated_server() and lane_view == null:
		lane_view = MobaLaneView.new()
		lane_view.name = "LaneView"
		add_child(lane_view)
		lane_view.setup(self, colors, lane.pack_points())
	if fx and _tower_rings.is_empty():
		for team: int in towers:
			var tower: MobaUnit = towers[team]
			var ring := fx.ground_quad(MobaFx.Ground.RANGE, colors[team], tower.attack_range + CHAMPION_REACH, Color.WHITE, 0.045)
			ring.position += tower.pos
			ring.visible = false
			add_child(ring)
			_tower_rings[team] = ring


## Start der Runde: Der Server öffnet die Champion-Wahl (PICK_TIME Sekunden). Mit --moba-champion
## (Tests, Botläufe) gibt es keine Wahl, alle bekommen sofort diesen Champion.
func begin() -> void:
	if not NetworkManager.is_server():
		return
	picks.clear()
	if forced_champion != "" and Champions.get_def(forced_champion):
		server_finish_pick()
		return
	picking = true
	_server_pick_left = PICK_TIME
	_bcast(&"_rpc_pick_start", [PICK_TIME])


## Nur Server: Wahl beenden und verteilen. Wer gewählt hat, behält seine Wahl, die anderen bekommen
## zufällig einen Champion, den im Team noch niemand hat (erst wenn alle vergeben sind, doppelt).
func server_finish_pick() -> void:
	picking = false
	var assignment := {}
	for team in spawns.keys():
		var members: Array = champions().filter(func(u: MobaUnit) -> bool: return u.team == team)
		members.sort_custom(func(a: MobaUnit, b: MobaUnit) -> bool: return a.id < b.id)
		var taken := {}
		for unit: MobaUnit in members:
			if picks.has(unit.id) and forced_champion == "":
				assignment[unit.id] = picks[unit.id]
				taken[picks[unit.id]] = taken.get(picks[unit.id], 0) + 1
		var pool := Champions.all()
		pool.shuffle()
		if forced_champion != "" and Champions.get_def(forced_champion):
			pool = [Champions.get_def(forced_champion)]
		for unit: MobaUnit in members:
			if assignment.has(unit.id):
				continue
			var best = pool[0]
			for def in pool:
				if taken.get(def.id, 0) < taken.get(best.id, 0):
					best = def
			assignment[unit.id] = best.id
			taken[best.id] = taken.get(best.id, 0) + 1
	if forced_champion == "":
		NetworkManager.log_info("Liga: Champion-Wahl beendet, %d selbst gewählt, %d zufällig" % [picks.size(), assignment.size() - picks.size()])
	_time = 0.0
	_apply_assignment(assignment)
	_bcast(&"_rpc_assign", [assignment])


## Darf `id` jetzt `champion_id` wählen? Im Team höchstens so oft, wie es gleichmäßig verteilt nötig ist
## (bis fünf Spieler je Team also jeder Champion nur einmal).
func can_pick(id: int, champion_id: String) -> bool:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.kind != MobaUnit.Kind.CHAMPION or unit.left or Champions.get_def(champion_id) == null:
		return false
	var team: Array = champions().filter(func(u: MobaUnit) -> bool: return u.team == unit.team and not u.left)
	var allowed := ceili(float(team.size()) / Champions.all().size())
	var used := 0
	for mate: MobaUnit in team:
		if mate.id != id and picks.get(mate.id, "") == champion_id:
			used += 1
	return used < allowed


## Wer hat `champion_id` im Team von `id` schon gewählt (ohne ihn selbst)? 0 = niemand.
func picked_by_mate(id: int, champion_id: String) -> int:
	for mate_id: int in picks:
		if mate_id != id and picks[mate_id] == champion_id and team_of(mate_id) == team_of(id):
			return mate_id
	return 0


## Eigene Wahl (Klick im Auswahlfenster, Bots von selbst).
func local_pick(champion_id: String) -> void:
	if picking:
		_to_server(&"_rpc_pick", [champion_id])


func _server_pick(id: int, champion_id: String) -> void:
	if not picking or not can_pick(id, champion_id) or picks.get(id, "") == champion_id:
		return
	picks[id] = champion_id
	var waiting := champions().filter(func(u: MobaUnit) -> bool: return not u.left and not picks.has(u.id))
	if waiting.is_empty():
		_server_pick_left = minf(_server_pick_left, PICK_ALL_DONE)
	_bcast(&"_rpc_picks", [picks.duplicate(), _server_pick_left])


func remove_unit(id: int) -> void:
	if NetworkManager.is_server() and units.has(id):
		_apply_left(id)
		_bcast(&"_rpc_unit_left", [id])


## Alle Champions (ohne Bauwerke und Vasallen).
func champions() -> Array:
	return units.values().filter(func(u: MobaUnit) -> bool: return u.kind == MobaUnit.Kind.CHAMPION)


## Kann diese Einheit gerade getroffen werden? Der Kern erst, wenn der eigene Turm gefallen ist.
func is_targetable(unit: MobaUnit) -> bool:
	if not unit.alive or unit.left:
		return false
	if unit.kind == MobaUnit.Kind.CORE:
		var tower: MobaUnit = towers.get(unit.team)
		return tower == null or not tower.alive
	return true


## Position einer Einheit (auf dem Server die zuletzt gemeldete, sonst die gezeigte).
func pos_of(id: int) -> Vector3:
	var unit: MobaUnit = units.get(id)
	if unit and unit.kind != MobaUnit.Kind.CHAMPION:
		return unit.pos
	if NetworkManager.is_server():
		return avatars.get_raw_position(id)
	var avatar := avatars.get_avatar(id)
	return avatar.global_position if avatar else Vector3.ZERO


## Höchster Tempo-Faktor eines Champions (Grundtempo mal Tempo-Schub), für die Bewegungsprüfung.
func max_speed_factor(id: int) -> float:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.def == null:
		return 1.0
	return unit.def.speed() * (unit.haste_factor if unit.haste_until > _time else 1.0)


func local_unit() -> MobaUnit:
	return units.get(NetworkManager.local_id())


func team_of(id: int) -> int:
	return units[id].team if units.has(id) else -1


func is_enemy(a: MobaUnit, b: MobaUnit) -> bool:
	return a.team != b.team


# --- Server: Schaden und Tod ------------------------------------------------------------

## Einzige Stelle, an der Leben abgezogen wird (Rüstung, Tod, Wertung).
## Gibt den Schaden nach Rüstung zurück (0, wenn nichts passiert ist).
func server_damage(target_id: int, amount: float, source_id: int) -> float:
	var unit: MobaUnit = units.get(target_id)
	if unit == null or not is_targetable(unit) or not running or amount <= 0.0:
		return 0.0
	var source: MobaUnit = units.get(source_id)
	if source and source.kind == MobaUnit.Kind.CHAMPION and unit.kind == MobaUnit.Kind.CHAMPION and lane:
		lane.note_champion_attack(source_id, _time)
	var real: float = amount * 100.0 / (100.0 + unit.armor)
	var through := real
	if unit.shield > 0.0 and _time < unit.shield_until:
		var absorbed := minf(unit.shield, real)
		unit.shield -= absorbed
		through = real - absorbed
	unit.hp = maxf(0.0, unit.hp - through)
	_bcast(&"_rpc_damage", [target_id, real, unit.hp, source_id, unit.shield])
	if unit.hp <= 0.0:
		_server_kill(unit, source_id)
	return real


func _server_kill(unit: MobaUnit, killer_id: int) -> void:
	unit.alive = false
	unit.deaths += 1
	var killer: MobaUnit = units.get(killer_id)
	var champion_kill: bool = unit.kind == MobaUnit.Kind.CHAMPION
	if champion_kill:
		unit.respawn_at = _time + RESPAWN_TIME
		unit.clear_status()
		if killer and killer.kind == MobaUnit.Kind.CHAMPION and killer.team != unit.team:
			killer.kills += 1
	var killer_name := _name_of(killer_id)
	_server_award_xp(unit)
	_bcast(&"_rpc_died", [unit.id, killer_id, RESPAWN_TIME if champion_kill else 0.0,
			killer.kills if killer else 0, unit.deaths])
	if champion_kill:
		NetworkManager.log_info("Liga: %s wurde von %s besiegt (%s : %s)" % [host.get_player_name(unit.id),
				killer_name, team_kills(0), team_kills(1)])
	elif unit.is_structure():
		NetworkManager.log_info("Liga: %s von Team %d zerstört (von %s)" % [
				"Turm" if unit.kind == MobaUnit.Kind.TOWER else "Kern", unit.team, killer_name])
	unit_died.emit(unit, killer_id)
	if unit.kind == MobaUnit.Kind.MINION:
		units.erase(unit.id) # auf Clients erledigt es _rpc_died (hier für den dedizierten Server)


func _name_of(id: int) -> String:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return "?"
	match unit.kind:
		MobaUnit.Kind.CHAMPION:
			return host.get_player_name(id)
		MobaUnit.Kind.MINION:
			return "Vasall" # noloc
		MobaUnit.Kind.TOWER:
			return "Turm" # noloc
	return "Kern" # noloc


## Erfahrung für die Champions des Gegners in der Nähe des Besiegten.
func _server_award_xp(dead: MobaUnit) -> void:
	var amount := MobaLevels.XP_MINION
	match dead.kind:
		MobaUnit.Kind.CHAMPION:
			amount = MobaLevels.XP_CHAMPION
		MobaUnit.Kind.TOWER:
			amount = MobaLevels.XP_TOWER
		MobaUnit.Kind.CORE:
			return
	var dead_pos := pos_of(dead.id) if dead.kind == MobaUnit.Kind.CHAMPION else dead.pos
	for unit: MobaUnit in champions():
		if unit.team == dead.team or not unit.alive or unit.left or unit.def == null:
			continue
		if dead.kind != MobaUnit.Kind.TOWER and _flat_distance(pos_of(unit.id), dead_pos) > MobaLevels.SHARE_RADIUS:
			continue
		unit.xp += amount
		while unit.level < MobaLevels.MAX_LEVEL and unit.xp >= MobaLevels.xp_needed(unit.level):
			unit.xp -= MobaLevels.xp_needed(unit.level)
			unit.apply_level(unit.level + 1, MobaLevels.hp_bonus(unit.level + 1), MobaLevels.damage_scale(unit.level + 1))
			_bcast(&"_rpc_level", [unit.id, unit.level, unit.max_hp, unit.hp])
			unit_leveled.emit(unit)


func team_kills(team: int) -> int:
	var total := 0
	for unit: MobaUnit in champions():
		if unit.team == team:
			total += unit.kills
	return total


func _server_apply_slow(unit: MobaUnit, factor: float, duration: float) -> void:
	if factor >= 1.0 or duration <= 0.0:
		return
	_bcast(&"_rpc_slow", [unit.id, factor, duration])


# --- Server: Wünsche der Spieler -------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cast(slot: int, ground: Vector3) -> void:
	if not NetworkManager.is_server() or not ground.is_finite() or ground.length() > 1000.0:
		return
	_server_cast(_sender(), slot, ground)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pick(champion_id: String) -> void:
	if not NetworkManager.is_server():
		return
	_server_pick(_sender(), champion_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_attack(target_id: int) -> void:
	if not NetworkManager.is_server():
		return
	_server_attack(_sender(), target_id)


func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else NetworkManager.local_id()


func _server_cast(id: int, slot: int, ground: Vector3) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.kind != MobaUnit.Kind.CHAMPION or unit.left or not unit.alive or not running or slot < 0 or slot >= 4 or unit.cd_ready[slot] > _time:
		return
	if unit.stun_until > _time:
		return
	var ability: AbilityDef = unit.def.abilities[slot]
	if ability.is_jump() and unit.root_until > _time:
		return # festgehalten: kein Sprung
	var pos := pos_of(id)
	var flat := Vector3(ground.x - pos.x, 0.0, ground.z - pos.z)
	var aim := Vector3.ZERO
	var extra := 0 # Geschoss-ID, bei UNIT die ID des Ziels
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			aim = flat.normalized() if flat.length() > 0.1 else Vector3.RIGHT.rotated(Vector3.UP, avatars.get_avatar(id).facing)
			extra = _next_id
			_next_id += 1
			_projectiles.append({ "id": extra, "owner": id, "team": unit.team, "pos": pos + aim * 0.8,
					"dir": aim, "left": ability.range, "ability": ability, "scale": unit.damage_scale, "hit_ids": [] })
		AbilityDef.Targeting.GROUND:
			aim = _clamp_range(pos, ground, ability.range)
			_areas.append({ "at": _time + ability.delay, "pos": aim, "owner": id, "team": unit.team, "ability": ability,
						"scale": unit.damage_scale })
		AbilityDef.Targeting.BLINK, AbilityDef.Targeting.DASH:
			aim = pathing.nearest_free(_clamp_range(pos, ground, ability.range))
			if avatars.has_method("allow_jump"):
				avatars.allow_jump(id, aim)
		AbilityDef.Targeting.SELF:
			aim = pos
		AbilityDef.Targeting.UNIT:
			var target := _pick_unit_target(unit, ability, pos, ground)
			if target == null:
				return # niemand in Reichweite: die Fähigkeit bleibt bereit
			extra = target.id
			aim = pos_of(target.id)
	unit.cd_ready[slot] = _time + ability.cooldown
	cast_count += 1
	_bcast(&"_rpc_cast_done", [id, slot, pos, aim, extra])
	_server_self_buff(unit, ability)
	match ability.targeting:
		AbilityDef.Targeting.SELF:
			_server_area(ability, unit.team, id, pos, unit.damage_scale, pos)
		AbilityDef.Targeting.BLINK, AbilityDef.Targeting.DASH:
			if ability.radius > 0.0 and (ability.hits_enemies() or ability.helps_allies()):
				_server_area(ability, unit.team, id, aim, unit.damage_scale, aim)
		AbilityDef.Targeting.UNIT:
			var target: MobaUnit = units[extra]
			if ability.target_allies:
				_server_help(target, ability)
			else:
				_server_hit(target, ability, id, unit.damage_scale, pos)


## Die Einheit, die eine UNIT-Fähigkeit trifft: nahe der Maus (ground), höchstens `range` vom
## Champion entfernt. Verbündete: Champions (auch er selbst); Gegner: alles, was getroffen werden kann.
func _pick_unit_target(caster: MobaUnit, ability: AbilityDef, pos: Vector3, ground: Vector3) -> MobaUnit:
	var best: MobaUnit = null
	var best_distance := INF
	for unit: MobaUnit in units.values():
		if ability.target_allies:
			if unit.team != caster.team or unit.kind != MobaUnit.Kind.CHAMPION or not unit.alive or unit.left:
				continue
		elif unit.team == caster.team or not is_targetable(unit):
			continue
		var at := pos_of(unit.id)
		if _flat_distance(pos, at) - unit.radius > ability.range + CAST_SLACK:
			continue
		var distance := _flat_distance(ground, at)
		if distance < best_distance:
			best = unit
			best_distance = distance
	return best


# --- Server: Wirkungen ---------------------------------------------------------------------

## Wirkung einer Fähigkeit auf einen Gegner: Schaden (mit Zusatz bei wenig Leben), Verlangsamung,
## Betäubung, Festhalten und Rückstoß weg von `origin`. Kontrolleffekte treffen nur Champions.
func _server_hit(unit: MobaUnit, ability: AbilityDef, owner_id: int, scale: float, origin: Vector3) -> void:
	var amount := ability.damage * scale
	if ability.execute_below > 0.0 and unit.hp < unit.max_hp * ability.execute_below:
		amount *= 1.0 + ability.execute_bonus
	if amount > 0.0:
		server_damage(unit.id, amount, owner_id)
	if not unit.alive or unit.kind != MobaUnit.Kind.CHAMPION:
		return
	_server_apply_slow(unit, ability.slow_factor, ability.slow_time)
	if ability.stun_time > 0.0:
		_server_status(unit, Status.STUN, 1.0, ability.stun_time)
	if ability.root_time > 0.0:
		_server_status(unit, Status.ROOT, 1.0, ability.root_time)
	if ability.knockback > 0.0:
		_server_knockback(unit, origin, ability.knockback)


## Wirkung einer Fähigkeit auf einen Verbündeten: Heilung, Schild, Tempo, Heilung über Zeit.
func _server_help(unit: MobaUnit, ability: AbilityDef) -> void:
	if ability.heal > 0.0:
		_server_heal(unit, ability.heal)
	if ability.ally_shield > 0.0:
		_server_status(unit, Status.SHIELD, ability.ally_shield, ability.ally_shield_time)
	if ability.haste_time > 0.0:
		_server_status(unit, Status.HASTE, ability.haste_factor, ability.haste_time)
	if ability.hot_time > 0.0:
		_server_status(unit, Status.HOT, ability.hot_per_second, ability.hot_time)


## Wirkung auf den Champion selbst (Schild, Angriffstempo, Lebensraub).
func _server_self_buff(unit: MobaUnit, ability: AbilityDef) -> void:
	if ability.self_shield > 0.0:
		_server_status(unit, Status.SHIELD, unit.max_hp * ability.self_shield, ability.buff_time)
	if ability.self_attack_speed > 1.0:
		_server_status(unit, Status.ATTACK_SPEED, ability.self_attack_speed, ability.buff_time)
	if ability.self_lifesteal > 0.0:
		_server_status(unit, Status.LIFESTEAL, ability.self_lifesteal, ability.buff_time)


## Fläche um `center`: Gegner bekommen die Gegnerwirkung, Verbündete die Hilfswirkung.
func _server_area(ability: AbilityDef, team: int, owner_id: int, center: Vector3, scale: float, origin: Vector3) -> void:
	for unit: MobaUnit in units.values().duplicate():
		var distance := _flat_distance(pos_of(unit.id), center)
		if unit.team != team:
			if ability.hits_enemies() and is_targetable(unit) and distance <= ability.radius + unit.radius * 0.5:
				_server_hit(unit, ability, owner_id, scale, origin)
		elif ability.helps_allies() and unit.kind == MobaUnit.Kind.CHAMPION and unit.alive and not unit.left \
				and distance <= ability.radius:
			_server_help(unit, ability)


func _server_heal(unit: MobaUnit, amount: float) -> void:
	if not unit.alive or unit.left or amount <= 0.0:
		return
	var healed := minf(amount, unit.max_hp - unit.hp)
	if healed <= 0.0:
		return
	unit.hp += healed
	_bcast(&"_rpc_heal", [unit.id, healed, unit.hp])


## Statuseffekt setzen und melden. Wiederholte Wirkung verlängert, ersetzt nie durch Schwächeres.
func _server_status(unit: MobaUnit, kind: int, value: float, duration: float) -> void:
	if not unit.alive or unit.left or duration <= 0.0:
		return
	_set_status(unit, kind, value, duration)
	_bcast(&"_rpc_status", [unit.id, kind, value, duration])


func _set_status(unit: MobaUnit, kind: int, value: float, duration: float) -> void:
	var server := NetworkManager.is_server()
	match kind:
		Status.STUN:
			unit.stun_left = maxf(unit.stun_left, duration)
			if server:
				unit.stun_until = maxf(unit.stun_until, _time + duration)
		Status.ROOT:
			unit.root_left = maxf(unit.root_left, duration)
			if server:
				unit.root_until = maxf(unit.root_until, _time + duration)
		Status.HASTE:
			unit.haste_factor = maxf(value, unit.haste_factor if unit.haste_left > 0.0 else 1.0)
			unit.haste_left = maxf(unit.haste_left, duration)
			if server:
				unit.haste_until = maxf(unit.haste_until, _time + duration)
		Status.SHIELD:
			unit.shield = maxf(value, unit.shield if unit.shield_left > 0.0 else 0.0)
			unit.shield_left = maxf(unit.shield_left, duration)
			if server:
				unit.shield_until = maxf(unit.shield_until, _time + duration)
		Status.ATTACK_SPEED:
			if server:
				unit.attack_speed_factor = value
				unit.attack_speed_until = maxf(unit.attack_speed_until, _time + duration)
		Status.LIFESTEAL:
			if server:
				unit.lifesteal = value
				unit.lifesteal_until = maxf(unit.lifesteal_until, _time + duration)
		Status.HOT:
			if server:
				unit.hot_per_second = value
				unit.hot_next = _time + 1.0
				unit.hot_pulses = roundi(duration)


## Rückstoß: der Champion wird von `origin` weg versetzt (auf freien Boden, Server erlaubt den Sprung).
func _server_knockback(unit: MobaUnit, origin: Vector3, distance: float) -> void:
	var pos := pos_of(unit.id)
	var away := Vector3(pos.x - origin.x, 0.0, pos.z - origin.z)
	if away.length() < 0.05:
		away = Vector3.RIGHT if unit.team == 0 else Vector3.LEFT
	var dest := pathing.nearest_free(pos + away.normalized() * distance)
	if avatars.has_method("allow_jump"):
		avatars.allow_jump(unit.id, dest)
	_bcast(&"_rpc_knock", [unit.id, dest])


func _server_attack(id: int, target_id: int) -> void:
	var unit: MobaUnit = units.get(id)
	var target: MobaUnit = units.get(target_id)
	if unit == null or unit.kind != MobaUnit.Kind.CHAMPION or target == null or not unit.alive or not is_targetable(target) \
			or not running or unit.team == target.team or unit.attack_ready > _time or unit.stun_until > _time:
		return
	if _flat_distance(pos_of(id), pos_of(target_id)) - target.radius > unit.def.attack_range + ATTACK_SLACK:
		return
	var speed := unit.attack_speed_factor if unit.attack_speed_until > _time else 1.0
	unit.attack_ready = _time + unit.def.attack_interval * 0.95 / speed
	_bcast(&"_rpc_attack_done", [id, target_id])
	var dealt := server_damage(target_id, unit.def.attack_damage * unit.damage_scale, id)
	if dealt > 0.0 and unit.lifesteal_until > _time:
		_server_heal(unit, dealt * unit.lifesteal)


## Angriff eines Vasallen oder Turms (die Bahn-Logik prüft Reichweite und Abklingzeit selbst).
func server_unit_attack(attacker: MobaUnit, target: MobaUnit) -> void:
	if not running or not attacker.alive or not is_targetable(target):
		return
	_bcast(&"_rpc_attack_done", [attacker.id, target.id])
	server_damage(target.id, attacker.attack_damage, attacker.id)


## Server: Vasallen sind entstanden (Einträge [id, team, x, z, scale]).
func server_minions_spawned(entries: Array) -> void:
	_bcast(&"_rpc_spawn_minions", [entries])


func server_send_minion_states(states: Dictionary) -> void:
	var stamp := StateBuffer.clock()
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			_rpc_minion_states.rpc_id(peer, stamp, states)
	if not NetworkManager.is_dedicated_server():
		_rpc_minion_states(stamp, states)


func server_pack_changed(index: int, active: bool, taker_id: int) -> void:
	_bcast(&"_rpc_pack", [index, active, taker_id])


func _clamp_range(from: Vector3, to: Vector3, max_range: float) -> Vector3:
	var delta := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if delta.length() > max_range:
		delta = delta.normalized() * max_range
	return Vector3(from.x + delta.x, 0.0, from.z + delta.z)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _physics_process(delta: float) -> void:
	if NetworkManager.is_server():
		_server_tick(delta)


func _server_tick(delta: float) -> void:
	if picking:
		_server_pick_left -= delta
		if _server_pick_left <= 0.0:
			server_finish_pick()
		return
	if not running:
		return
	_time += delta
	_tick_projectiles(delta)
	_tick_areas()
	_tick_status()
	if lane:
		lane.tick(delta, _time)
	for unit: MobaUnit in champions():
		if not unit.alive and unit.respawn_at > 0.0 and _time >= unit.respawn_at:
			unit.respawn_at = 0.0
			var points: Array = spawns[unit.team]
			var ids: Array = champions().filter(func(u: MobaUnit) -> bool: return u.team == unit.team).map(
					func(u: MobaUnit) -> int: return u.id)
			ids.sort()
			unit.hp = unit.max_hp
			unit.alive = true
			var spot: Vector3 = points[maxi(0, ids.find(unit.id)) % points.size()]
			if avatars.has_method("allow_jump"):
				avatars.allow_jump(unit.id, spot)
			_bcast(&"_rpc_respawn", [unit.id, spot, unit.hp])
			unit_respawned.emit(unit)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = HP_SYNC_INTERVAL
		var hp := {}
		for unit: MobaUnit in units.values():
			hp[unit.id] = unit.hp
		for peer in GameManager.get_viewers():
			if NetworkManager.is_peer_connected(peer):
				_rpc_hp_sync.rpc_id(peer, hp)


func _tick_projectiles(delta: float) -> void:
	for p: Dictionary in _projectiles.duplicate():
		var ability: AbilityDef = p["ability"]
		var step := minf(ability.speed * delta, p["left"])
		p["pos"] += p["dir"] * step
		p["left"] -= step
		var hits: Array = []
		for unit: MobaUnit in units.values():
			if unit.team == p["team"] or not is_targetable(unit) or p["hit_ids"].has(unit.id):
				continue
			var distance := _flat_distance(pos_of(unit.id), p["pos"])
			if distance <= ability.radius + unit.radius:
				hits.append([distance, unit])
		hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		if not ability.pierce and hits.size() > 1:
			hits.resize(1) # trifft nur den Ersten
		var done: bool = p["left"] <= 0.0 or pathing.is_solid_at(p["pos"]) or (not ability.pierce and not hits.is_empty())
		for entry: Array in hits:
			var unit: MobaUnit = entry[1]
			p["hit_ids"].append(unit.id)
			_server_hit(unit, ability, p["owner"], p.get("scale", 1.0), p["pos"])
		if done:
			_projectiles.erase(p)
			_bcast(&"_rpc_projectile_end", [p["id"], p["pos"], not hits.is_empty()])


func _tick_areas() -> void:
	for area: Dictionary in _areas.duplicate():
		if _time < area["at"]:
			continue
		_areas.erase(area)
		var ability: AbilityDef = area["ability"]
		_bcast(&"_rpc_area_burst", [area["pos"], ability.radius, ability.color])
		_server_area(ability, area["team"], area["owner"], area["pos"], area.get("scale", 1.0), area["pos"])


## Schild läuft aus, Heilung über Zeit tickt (je Sekunde ein Schub).
func _tick_status() -> void:
	for unit: MobaUnit in champions():
		if unit.shield > 0.0 and _time >= unit.shield_until:
			unit.shield = 0.0
		if unit.alive and unit.hot_pulses > 0 and _time >= unit.hot_next:
			unit.hot_next += 1.0
			unit.hot_pulses -= 1
			_server_heal(unit, unit.hot_per_second)


# --- Ereignisse vom Server (laufen auf Clients, im Host-Modus auch auf dem Server) -----------

@rpc("authority", "call_remote", "reliable")
func _rpc_assign(assignment: Dictionary) -> void:
	_apply_assignment(assignment)


@rpc("authority", "call_remote", "reliable")
func _rpc_pick_start(duration: float) -> void:
	picking = true
	pick_left = duration
	picks.clear()
	if _bot and local_unit():
		_bot_pick_in = randf_range(0.5, 2.5)
	if NetworkManager.is_dedicated_server() or local_unit() == null or avatars.local_avatar == null or pick_panel or hud == null:
		return
	pick_panel = MobaPick.new()
	pick_panel.name = "PickPanel"
	pick_panel.arena = self
	hud.get_parent().add_child(pick_panel)


@rpc("authority", "call_remote", "reliable")
func _rpc_picks(new_picks: Dictionary, time_left: float) -> void:
	picks = new_picks
	pick_left = minf(pick_left, time_left)
	if pick_panel:
		pick_panel.refresh()


## Bot: wählt nach kurzem Zögern einen Champion, den im Team noch niemand hat.
func _bot_pick(delta: float) -> void:
	if _bot_pick_in < 0.0:
		return
	_bot_pick_in -= delta
	if _bot_pick_in > 0.0:
		return
	_bot_pick_in = -1.0
	var options: Array = Champions.all().filter(func(def) -> bool: return can_pick(NetworkManager.local_id(), def.id) \
			and picked_by_mate(NetworkManager.local_id(), def.id) == 0)
	if options.is_empty():
		options = Champions.all().filter(func(def) -> bool: return can_pick(NetworkManager.local_id(), def.id))
	if not options.is_empty():
		local_pick(options.pick_random().id)


func _apply_assignment(assignment: Dictionary) -> void:
	picking = false
	pick_left = 0.0
	if pick_panel:
		pick_panel.queue_free()
		pick_panel = null
	for id: int in assignment:
		var unit: MobaUnit = units.get(id)
		var def = Champions.get_def(assignment[id])
		if unit and def:
			unit.assign(def)
			var avatar := avatars.get_avatar(id)
			if avatar and avatar.character and not NetworkManager.is_dedicated_server():
				MobaGear.attach(avatar.character, def.id, team_colors[unit.team % team_colors.size()])
				avatar.character.set_name_visible(false) # der Name steht im Schild über der Figur (moba_hud.gd)
				_add_aura(unit, avatar)
	running = true
	var own := local_unit()
	if own and own.def and hud:
		hud.sheet.open(SHEET_TIME)


func _add_aura(unit: MobaUnit, avatar: PlayerAvatar) -> void:
	if fx == null or auras.has(unit.id):
		return
	var aura := MobaAura.new()
	aura.name = "Aura"
	avatar.add_child(aura)
	aura.setup(unit, avatar, fx, team_colors[unit.team % team_colors.size()], unit.id == NetworkManager.local_id())
	auras[unit.id] = aura


@rpc("authority", "call_remote", "reliable")
func _rpc_unit_left(id: int) -> void:
	_apply_left(id)


func _apply_left(id: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit:
		unit.alive = false
		unit.left = true
		unit.respawn_at = 0.0
	auras.erase(id) # geht mit der Figur weg
	if avatars.get_avatar(id):
		avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_cast_done(id: int, slot: int, origin: Vector3, aim: Vector3, extra_id: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null or unit.def == null:
		return
	var ability: AbilityDef = unit.def.abilities[slot]
	unit.cd_left[slot] = ability.cooldown
	unit.cd_total[slot] = ability.cooldown
	if id == NetworkManager.local_id():
		_cast_lock = 0.0
		own_cast.emit(slot)
	if NetworkManager.is_dedicated_server():
		return
	_show_cast(unit, slot, ability, origin, aim, extra_id)
	if ability.is_jump() and id == NetworkManager.local_id() and avatars.local_avatar:
		avatars.local_avatar.teleport(aim, avatars.local_avatar.facing)
		mover.stop()
		_attack_target = NO_TARGET


## Töne der Fähigkeiten: [Name aus sfx.gd, Lautstärke, Tonhöhe], Schlüssel wie bei den Effekten (moba_fx.gd).
const CAST_SOUNDS := {
	"zunder0": ["zischen", -9.0, 1.2], "zunder1": ["zuendschnur", -10.0, 1.0], "zunder2": ["laser", -9.0, 1.5], "zunder3": ["faellt", -5.0, 0.7],
	"brocken0": ["wusch", -5.0, 0.8], "brocken1": ["schieben", -8.0, 0.8], "brocken2": ["landung", -2.0, 0.7], "brocken3": ["explosion", -5.0, 0.8],
	"saebel0": ["wusch", -3.0, 1.1], "saebel1": ["item", -9.0, 0.6], "saebel2": ["sprint", -7.0, 1.2], "saebel3": ["gong", -8.0, 1.5],
	"schleuder0": ["wusch", -5.0, 1.5], "schleuder1": ["item", -9.0, 1.4], "schleuder2": ["sprint", -8.0, 1.3], "schleuder3": ["rollen", -3.0, 0.8],
	"pflaster0": ["richtig", -11.0, 1.2], "pflaster1": ["item_da", -8.0, 0.8], "pflaster2": ["wusch", -6.0, 1.3], "pflaster3": ["gong", -8.0, 2.0],
}


## Eine Fähigkeit zeigen: Figur holt aus, Zauber und Ton, Geschoss oder Warnfläche.
func _show_cast(unit: MobaUnit, slot: int, ability: AbilityDef, origin: Vector3, aim: Vector3, extra_id: int) -> void:
	var key := "%s%d" % [unit.def.id, slot]
	var sound: Array = CAST_SOUNDS.get(key, ["item", -9.0, 1.0])
	Sfx.play_at(sound[0], origin, sound[1], 30.0, 0.06, sound[2])
	var avatar := avatars.get_avatar(unit.id)
	if avatar and avatar.character and not ability.is_jump():
		avatar.character.strike()
	if fx == null:
		return
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			_spawn_projectile(extra_id, origin + Vector3.UP * 1.0, aim, ability, key)
		AbilityDef.Targeting.GROUND:
			var me := local_unit()
			var hostile: bool = ability.hits_enemies() and (unit.team == 1 if me == null else unit.team != me.team)
			warnings.append({ "pos": aim, "radius": ability.radius, "left": ability.delay, "total": maxf(ability.delay, 0.2),
					"color": ability.color, "key": key })
			fx.warn(key, aim, ability.radius, maxf(ability.delay, 0.2), ability.color, hostile)
		_:
			fx.cast(key, ability, origin, aim)


@rpc("authority", "call_remote", "reliable")
func _rpc_attack_done(id: int, target_id: int) -> void:
	var attacker: MobaUnit = units.get(id)
	if attacker and attacker.kind == MobaUnit.Kind.MINION:
		attacker.hit_flash = 0.18
	if attacker and attacker.kind == MobaUnit.Kind.TOWER:
		_tower_target[id] = target_id
	if attacker and id == NetworkManager.local_id() and units.has(target_id):
		own_attack.emit(units[target_id])
	if NetworkManager.is_dedicated_server() or attacker == null or not units.has(target_id):
		return
	if attacker.kind == MobaUnit.Kind.MINION:
		return # Nahkampf: der Stoß der Figur genügt
	var from := _visual_pos(id) + Vector3.UP * (1.3 if attacker.kind == MobaUnit.Kind.CHAMPION else 5.0)
	if attacker.kind == MobaUnit.Kind.TOWER and structure_nodes.get(id) and structure_nodes[id].has_method("shoot"):
		structure_nodes[id].shoot()
	var to := _visual_pos(target_id) + Vector3.UP * 1.1
	var color: Color = attacker.def.color if attacker.def else team_colors[attacker.team % team_colors.size()]
	var local := NetworkManager.local_id()
	var involved := id == local or target_id == local
	if attacker.kind == MobaUnit.Kind.CHAMPION:
		var avatar := avatars.get_avatar(id)
		if avatar and avatar.character:
			avatar.character.strike() # Ausholbewegung mit dem rechten Arm (Waffe schwingt mit)
	if attacker.def and attacker.def.attack_range < 4.0:
		# Nahkampf: Hiebspur vor dem Angreifer, wenn der Arm durchzieht, dazu ein Trefferblitz am Ziel
		var delay := Character.STRIKE_TIME * 0.3
		var dir := Vector3(to.x - from.x, 0.0, to.z - from.z)
		slashes.append({ "pos": from + Vector3.DOWN * 0.3, "dir": dir.normalized() if dir.length() > 0.05 else Vector3.RIGHT,
				"reach": clampf(dir.length(), 1.4, attacker.def.attack_range), "age": -delay, "color": color.lightened(0.35) })
		impacts.append({ "pos": to, "age": -delay, "color": color.lightened(0.5), "size": 1.0 })
		if fx:
			fx.play(Node3D.new(), 0.01, func(t: float) -> void:
				if t >= 1.0:
					fx.melee_hit(to, color.lightened(0.4)), delay)
		Sfx.play_at("rempler", from, -6.0 if involved else -12.0, 30.0, 0.15)
		return
	# Fernkampf und Turm: sichtbares Geschoss, das zum Ziel fliegt; dort blitzt es auf
	_spawn_shot(from, target_id, color, attacker.def.id if attacker.def else "turm", involved)
	Sfx.play_at("laser", from, (-10.0 if involved else -16.0) if attacker.kind == MobaUnit.Kind.CHAMPION else -10.0, 30.0, 0.1)


@rpc("authority", "call_remote", "reliable")
func _rpc_projectile_end(projectile_id: int, pos: Vector3, hit: bool) -> void:
	var visual: Dictionary = _visual_projectiles.get(projectile_id, {})
	if visual.has("node"):
		(visual["node"] as Node3D).queue_free()
	_visual_projectiles.erase(projectile_id)
	if fx:
		fx.projectile_end(visual.get("key", ""), pos, visual.get("color", Color.WHITE), hit)
		if hit:
			Sfx.play_at("explosion" if visual.get("key", "") in ["zunder0", "schleuder3"] else "rempler", pos, -11.0, 30.0, 0.1, 1.5)


@rpc("authority", "call_remote", "reliable")
func _rpc_area_burst(pos: Vector3, radius: float, color: Color) -> void:
	var key := ""
	if warnings.size() > 0:
		var best := -1
		for i in warnings.size():
			if (warnings[i]["pos"] as Vector3).distance_to(pos) < 0.1:
				best = i
				break
		if best >= 0:
			key = warnings[best].get("key", "")
			warnings.remove_at(best)
	if NetworkManager.is_dedicated_server():
		return
	if fx:
		fx.area(key, pos, radius, color)
	match key:
		"zunder1":
			Sfx.play_at("zischen", pos, -4.0, 30.0)
		"zunder3":
			Sfx.play_at("explosion", pos, 0.0, 40.0, 0.05, 0.75)
		"pflaster1":
			pass # klingt schon beim Wirken
		_:
			Sfx.play_at("explosion", pos, -6.0, 30.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_slow(id: int, factor: float, duration: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit:
		unit.slow_factor = factor if unit.slow_left <= 0.0 else minf(unit.slow_factor, factor)
		unit.slow_left = maxf(unit.slow_left, duration)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(id: int, amount: float, new_hp: float, source_id: int, new_shield: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.hp = new_hp
	unit.shield = new_shield
	if NetworkManager.is_dedicated_server():
		return
	var local := NetworkManager.local_id()
	var mine := source_id == local or id == local
	# Zahlen über Champions immer; über Vasallen und Bauwerken nur für eigene Treffer
	if unit.kind != MobaUnit.Kind.CHAMPION and source_id != local:
		return
	floaters.append({ "text": str(roundi(amount)), "pos": _visual_pos(id) + Vector3(randf_range(-0.4, 0.4), 2.6 + unit.radius, 0.0),
			"age": 0.0, "color": Color(1.0, 0.42, 0.34) if id == local else (Color(1.0, 0.86, 0.32) if mine else Color(1, 1, 1, 0.7)),
			"size": clampi(15 + roundi(amount / 12.0), 16, 30) if mine else 14 })


@rpc("authority", "call_remote", "reliable")
func _rpc_status(id: int, kind: int, value: float, duration: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	_set_status(unit, kind, value, duration)
	if id == NetworkManager.local_id() and (kind == Status.STUN or kind == Status.ROOT) and mover:
		mover.stop()
		_attack_target = NO_TARGET
	if NetworkManager.is_dedicated_server():
		return
	var aura: MobaAura = auras.get(id)
	if aura and kind == Status.ATTACK_SPEED:
		aura.start(&"rapid", duration)
	elif aura and kind == Status.LIFESTEAL:
		aura.start(&"blood", duration)
	if kind > Status.HASTE or id != NetworkManager.local_id():
		return # bei den anderen sieht man es an der Figur und am Schild, Text hier nur für einen selbst
	var at := _visual_pos(id)
	var labels := ["Betäubt", "Festgehalten", "Tempo"] # loc
	var colors := [Color(1.0, 0.9, 0.3), Color(0.8, 0.5, 0.95), Color(0.6, 0.9, 1.0)]
	floaters.append({ "text": tr(labels[kind]), "pos": at + Vector3(0.0, 3.6, 0.0), "age": 0.0, "color": colors[kind], "size": 17 })


@rpc("authority", "call_remote", "reliable")
func _rpc_heal(id: int, amount: float, new_hp: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.hp = new_hp
	if NetworkManager.is_dedicated_server() or amount < 1.0:
		return
	var at := _visual_pos(id)
	if fx:
		fx.heal(at)
	floaters.append({ "text": "+%d" % roundi(amount), "pos": at + Vector3(randf_range(-0.3, 0.3), 2.8, 0.0), "age": 0.0,
			"color": Color(0.4, 1.0, 0.55) })


## Rückstoß: der Besitzer der Figur setzt sie an den Zielort (die anderen sehen es über die Meldungen).
@rpc("authority", "call_remote", "reliable")
func _rpc_knock(id: int, dest: Vector3) -> void:
	var avatar := avatars.get_avatar(id)
	if avatar and avatar.is_local:
		avatar.teleport(dest, avatar.facing)
		if mover:
			mover.stop()
		if camera:
			camera.snap()
	if fx:
		fx.star(_visual_pos(id) + Vector3.UP * 0.8, 1.2, Color.WHITE)


@rpc("authority", "call_remote", "reliable")
func _rpc_died(id: int, killer_id: int, respawn_in: float, killer_kills: int, victim_deaths: int) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.alive = false
	unit.hp = 0.0
	unit.deaths = victim_deaths
	unit.clear_status()
	if unit.kind != MobaUnit.Kind.CHAMPION:
		_on_other_died(unit)
		if unit.is_structure():
			_show_kill(unit, killer_id)
		death_shown.emit(unit, killer_id)
		return
	var killer: MobaUnit = units.get(killer_id)
	if killer and killer.kind == MobaUnit.Kind.CHAMPION and killer.team != unit.team:
		killer.kills = killer_kills
	var avatar := avatars.get_avatar(id)
	if avatar:
		var killer_avatar: PlayerAvatar = avatars.get_avatar(killer_id)
		DeathAnimation.play_avatar(avatar, true,
				killer_avatar.global_position if killer_avatar else Vector3.INF)
		avatar.hide_model = true
		avatar.controls_enabled = false
		if not NetworkManager.is_dedicated_server():
			Sfx.play_at("runter", avatar.global_position, -8.0, 30.0)
			if fx:
				fx.died(avatar.global_position, team_colors[unit.team % team_colors.size()])
	_show_kill(unit, killer_id)
	death_shown.emit(unit, killer_id)
	if not NetworkManager.is_server():
		NetworkManager.log_info("Liga: %s wurde von %s besiegt (%s : %s)" % [host.get_player_name(id),
				_name_of(killer_id), team_kills(0), team_kills(1)])
	if id == NetworkManager.local_id():
		respawn_left = respawn_in
		_attack_target = NO_TARGET
		if mover:
			mover.stop()


## Zeile im Verlauf rechts oben: wer hat wen (oder welches Bauwerk) besiegt.
func _show_kill(unit: MobaUnit, killer_id: int) -> void:
	if hud == null:
		return
	var local := NetworkManager.local_id()
	var killer: MobaUnit = units.get(killer_id)
	hud.feed.push({ "killer": _shown_name(killer), "killer_key": _symbol_of(killer), "killer_team": killer.team if killer else -1,
			"victim": _shown_name(unit), "victim_key": _symbol_of(unit), "victim_team": unit.team, "own": killer_id == local or unit.id == local })


func _symbol_of(unit: MobaUnit) -> String:
	if unit == null:
		return "star"
	if unit.kind == MobaUnit.Kind.CHAMPION:
		return unit.def.id if unit.def else "star"
	return ["", "vasall", "turm", "kern"][unit.kind]


func _shown_name(unit: MobaUnit) -> String:
	if unit == null:
		return ""
	match unit.kind:
		MobaUnit.Kind.MINION:
			return tr("Vasall")
		MobaUnit.Kind.TOWER:
			return tr("Turm")
		MobaUnit.Kind.CORE:
			return tr("Kern")
	return host.get_player_name(unit.id)


## Vasall, Turm oder Kern ist gefallen (Anzeige; der Server hat den Vasallen schon aus der Liste).
func _on_other_died(unit: MobaUnit) -> void:
	if _attack_target == unit.id:
		_attack_target = NO_TARGET
		if mover:
			mover.stop()
	if not NetworkManager.is_dedicated_server():
		var at := _visual_pos(unit.id)
		var color := team_colors[unit.team % team_colors.size()]
		if unit.kind == MobaUnit.Kind.MINION:
			if fx:
				fx.minion_died(at, color)
		else:
			if fx:
				fx.structure_falls(at, color, unit.kind == MobaUnit.Kind.CORE)
			Sfx.play_at("explosion", at, -2.0, 50.0)
			Sfx.play_at("broeckeln", at, 0.0, 50.0, 0.05, 0.8)
			var node: Node3D = structure_nodes.get(unit.id)
			if node:
				if node.has_method("fall"):
					node.fall()
				else:
					node.visible = false
	if unit.kind == MobaUnit.Kind.MINION:
		if lane_view:
			lane_view.remove_minion(unit)
		units.erase(unit.id)


@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(id: int, pos: Vector3, new_hp: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.alive = true
	unit.hp = new_hp
	unit.clear_status()
	var avatar := avatars.get_avatar(id)
	if avatar:
		avatar.hide_model = false
		if avatar.is_local:
			avatar.teleport(pos, avatar.facing)
			respawn_left = 0.0
			if camera:
				camera.snap()
		elif not NetworkManager.is_dedicated_server():
			avatar.global_position = pos
		if fx:
			fx.respawn(pos, team_colors[unit.team % team_colors.size()])


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_hp_sync(hp: Dictionary) -> void:
	for id: int in hp:
		var unit: MobaUnit = units.get(id)
		if unit and unit.alive:
			unit.hp = hp[id]


func _bcast(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)
	if not NetworkManager.is_dedicated_server():
		callv(method, args)


# --- Lokal: Eingabe ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	for unit: MobaUnit in units.values():
		unit.tick_client(delta)
	respawn_left = maxf(0.0, respawn_left - delta)
	if picking:
		pick_left = maxf(0.0, pick_left - delta)
		_bot_pick(delta)
	_cast_lock = maxf(0.0, _cast_lock - delta)
	_update_effects(delta)
	if NetworkManager.is_dedicated_server():
		return
	_update_tower_rings()
	for i in range(warnings.size() - 1, -1, -1):
		warnings[i]["left"] -= delta
		if warnings[i]["left"] < -0.5:
			warnings.remove_at(i)
	for i in range(floaters.size() - 1, -1, -1):
		floaters[i]["age"] += delta
		if floaters[i]["age"] > MobaHud.FLOAT_TIME:
			floaters.remove_at(i)
	_update_projectiles(delta)
	_local_update(delta)
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if camera and event is InputEventJoypadButton and event.pressed and MobaPad.active() and running \
			and not GameManager.local_menu_open and not MenuPad.wheel_open:
		if event.button_index == JOY_BUTTON_DPAD_UP:
			camera.zoom_by(-0.08)
		elif event.button_index == JOY_BUTTON_DPAD_DOWN:
			camera.zoom_by(0.08)
		return
	if camera == null or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		camera.zoom_by(-0.08)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		camera.zoom_by(0.08)


func _can_act() -> bool:
	var me := local_unit()
	return running and me != null and me.alive and me.def != null and not me.is_stunned() and not GameManager.local_menu_open \
			and GameManager.phase == GameManager.Phase.PLAYING and avatars.local_avatar != null


func _local_update(delta: float) -> void:
	var avatar := avatars.local_avatar
	var me := local_unit()
	if avatar == null or me == null:
		return
	avatar.controls_enabled = _can_act() and not me.is_rooted()
	avatar.speed_factor = me.speed_factor()
	if not _can_act():
		mover.stick = Vector2.ZERO
		return
	if _bot:
		_bot.think(delta)
	else:
		_read_input(delta)
	_attack_update(delta, me, avatar)


func _read_input(delta: float) -> void:
	_move_repeat -= delta
	if MenuPad.wheel_open: # alle Knöpfe gehören dem Emote-Rad, und was es loslässt, wirkt nicht
		mover.stick = Vector2.ZERO
		return
	if MobaPad.active():
		_pad.read()
	elif mover.stick != Vector2.ZERO: # Controller weggelegt
		mover.stick = Vector2.ZERO
	if Input.is_action_just_pressed(MobaActions.MOVE) or (Input.is_action_pressed(MobaActions.MOVE) and _move_repeat <= 0.0):
		_move_repeat = 0.12
		var enemy := unit_at_mouse()
		if enemy and Input.is_action_just_pressed(MobaActions.MOVE):
			local_attack_unit(enemy.id)
			if fx:
				fx.click(_visual_pos(enemy.id), true)
		elif enemy == null or _attack_target == NO_TARGET:
			local_move_to(mouse_ground())
			if Input.is_action_just_pressed(MobaActions.MOVE):
				if fx:
					fx.click(mouse_ground())
	if Input.is_action_just_pressed(MobaActions.STOP):
		local_stop()
	if Input.is_action_just_pressed(MobaActions.CENTER) and camera:
		camera.zoom = 1.0
		camera.snap()
	for slot in 4:
		if Input.is_action_just_released(MobaActions.ABILITIES[slot]):
			local_cast(slot, _pad.ground(slot) if MobaPad.active() else mouse_ground())


## Rechtsklick auf Boden / Befehl „geh dorthin“.
func local_move_to(pos: Vector3) -> void:
	var avatar := avatars.local_avatar
	if avatar == null:
		return
	_attack_target = NO_TARGET
	mover.move_to(avatar.global_position, pos)


func local_attack_unit(id: int) -> void:
	var target: MobaUnit = units.get(id)
	var me := local_unit()
	if target == null or me == null or target.team == me.team or not is_targetable(target):
		return
	_attack_target = id
	_chase_timer = 0.0


func local_stop() -> void:
	_attack_target = NO_TARGET
	if mover:
		mover.stop()


## Fähigkeit slot (0..3) auf Zielpunkt ground, wenn sie bereit ist.
func local_cast(slot: int, ground: Vector3) -> void:
	var me := local_unit()
	var avatar := avatars.local_avatar
	if me == null or avatar == null or not _can_act() or me.cd_left[slot] > 0.05 or _cast_lock > 0.0:
		return
	_cast_lock = 0.25
	var flat := Vector3(ground.x - avatar.global_position.x, 0.0, ground.z - avatar.global_position.z)
	if flat.length() > 0.1:
		avatar.facing = atan2(-flat.x, -flat.z)
	_to_server(&"_rpc_cast", [slot, ground])


func _attack_update(delta: float, me: MobaUnit, avatar: PlayerAvatar) -> void:
	if _attack_target == NO_TARGET:
		return
	var target: MobaUnit = units.get(_attack_target)
	if target == null or not is_targetable(target):
		_attack_target = NO_TARGET
		mover.stop()
		return
	var target_pos := pos_of(_attack_target)
	var distance := _flat_distance(avatar.global_position, target_pos) - target.radius
	if distance > me.def.attack_range - 0.6:
		_chase_timer -= delta
		if _chase_timer <= 0.0 or not mover.is_moving():
			_chase_timer = 0.3
			mover.move_to(avatar.global_position, target_pos)
		return
	mover.stop()
	var flat := Vector3(target_pos.x - avatar.global_position.x, 0.0, target_pos.z - avatar.global_position.z)
	avatar.facing = atan2(-flat.x, -flat.z)
	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = ATTACK_REQUEST_INTERVAL
		_to_server(&"_rpc_attack", [_attack_target])


func _to_server(method: StringName, args: Array) -> void:
	if NetworkManager.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


## Punkt auf dem Boden (y = 0) unter der Maus, am Controller das Ziel der gehaltenen Fähigkeit.
func mouse_ground() -> Vector3:
	if camera == null:
		return Vector3.ZERO
	if _pad and MobaPad.active():
		return _pad.ground(held_slot())
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	if absf(normal.y) < 0.001:
		return Vector3.ZERO
	return origin + normal * (-origin.y / normal.y)


## Das Ziel, das die eigene Figur gerade angreift (NO_TARGET = keins), für die Markierung im HUD.
func attack_target() -> int:
	return _attack_target


## Gegner, den ein Rechtsklick jetzt angreifen würde (für die Markierung im HUD), sonst null.
func hovered_enemy() -> MobaUnit:
	if _bot or not _can_act():
		return null
	return unit_at_mouse()


## Gegner unter der Maus (nach Bildschirmabstand) bzw. der, den A am Controller angreift, sonst null.
func unit_at_mouse() -> MobaUnit:
	var me := local_unit()
	if camera == null or me == null:
		return null
	if _pad and MobaPad.active():
		return _pad.enemy()
	var mouse := get_viewport().get_mouse_position()
	var best: MobaUnit = null
	var best_dist := 48.0
	for unit: MobaUnit in units.values():
		if unit.team == me.team or not is_targetable(unit):
			continue
		if unit.kind == MobaUnit.Kind.CHAMPION and avatars.get_avatar(unit.id) == null:
			continue
		var point := _visual_pos(unit.id) + Vector3.UP * (1.0 if unit.kind != MobaUnit.Kind.TOWER and unit.kind != MobaUnit.Kind.CORE else 2.0)
		if camera.is_position_behind(point):
			continue
		# Bauwerke sind groß: ihr Treffer reicht weiter vom Mittelpunkt
		var dist := camera.unproject_position(point).distance_to(mouse) - (22.0 if unit.is_structure() else 0.0)
		# Champions gehen vor Vasallen
		if unit.kind == MobaUnit.Kind.MINION:
			dist += 10.0
		if dist < best_dist:
			best_dist = dist
			best = unit
	return best


## Welche Fähigkeit hält der Spieler gerade gedrückt (zum Zielen)? -1 = keine.
func held_slot() -> int:
	if not _can_act() or _bot:
		return -1
	for slot in 4:
		if Input.is_action_pressed(MobaActions.ABILITIES[slot]):
			return slot
	return -1


func _update_camera() -> void:
	if camera == null:
		return
	if avatars.local_avatar:
		camera.target = avatars.local_avatar
		return
	# Zuschauer: reihum einem Champion folgen
	var ids: Array = units.keys().filter(func(id: int) -> bool: return avatars.get_avatar(id) != null)
	ids.sort()
	if ids.is_empty():
		return
	if Input.is_action_just_pressed("spectate_next"):
		spectate_index += 1
	if Input.is_action_just_pressed("spectate_prev"):
		spectate_index -= 1
	var id: int = ids[posmod(spectate_index, ids.size())]
	camera.target = avatars.get_avatar(id)
	host.show_spectating(id)


# --- Lokal: Darstellung ------------------------------------------------------------------------

func _spawn_projectile(projectile_id: int, origin: Vector3, dir: Vector3, ability: AbilityDef, key: String) -> void:
	_visual_projectiles[projectile_id] = { "node": fx.projectile(key, ability, origin, dir), "dir": dir, "speed": ability.speed,
			"left": ability.range + 2.0, "color": ability.color, "key": key }


func _update_projectiles(delta: float) -> void:
	for projectile_id: int in _visual_projectiles.keys():
		var visual: Dictionary = _visual_projectiles[projectile_id]
		var step: float = visual["speed"] * delta
		(visual["node"] as Node3D).global_position += visual["dir"] * step
		visual["left"] -= step
		if visual["left"] <= 0.0:
			(visual["node"] as Node3D).queue_free()
			_visual_projectiles.erase(projectile_id)


## Reichweite des gegnerischen Turms, sobald man in seine Nähe kommt; rot, wenn er auf einen selbst schießt.
func _update_tower_rings() -> void:
	var me := local_unit()
	for team: int in _tower_rings:
		var ring: MeshInstance3D = _tower_rings[team]
		var tower: MobaUnit = towers[team]
		ring.visible = running and me != null and me.alive and team != me.team and tower.alive \
				and _flat_distance(_visual_pos(me.id), tower.pos) < TOWER_RING_NEAR
		if ring.visible:
			var aimed: bool = _tower_target.get(tower.id, 0) == me.id
			(ring.material_override as ShaderMaterial).set_shader_parameter(&"tint", MobaFx.HOSTILE if aimed else team_colors[team % team_colors.size()])


## Geschoss eines normalen Angriffs: fliegt dem Ziel nach (Flugzeit nach Abstand), das HUD zeichnet einen Schweif
## dahinter; beim Ankommen ein Trefferblitz. kind: Champion-ID oder „turm“.
func _spawn_shot(from: Vector3, target_id: int, color: Color, kind: String, loud: bool) -> void:
	if fx == null:
		return
	var to := _visual_pos(target_id) + Vector3.UP * 1.1
	var node := fx.shot(kind, color)
	add_child(node)
	node.global_position = from
	var life := clampf(from.distance_to(to) / SHOT_SPEED, 0.12, 0.45)
	_shots.append({ "node": node, "age": 0.0, "life": life, "from": from, "to": to, "target": target_id, "color": color, "loud": loud })


## Schweife der fliegenden Angriffsgeschosse für das HUD: [[Kopf, Ende, Farbe], …]
func shot_trails() -> Array:
	var result: Array = []
	for shot: Dictionary in _shots:
		var head: Vector3 = (shot["node"] as Node3D).global_position
		var back := (shot["from"] as Vector3) - head
		result.append([head, head + back.limit_length(1.8), shot["color"]])
	return result


func _update_effects(delta: float) -> void:
	for i in range(slashes.size() - 1, -1, -1):
		slashes[i]["age"] += delta
		if slashes[i]["age"] > SLASH_TIME:
			slashes.remove_at(i)
	for i in range(impacts.size() - 1, -1, -1):
		impacts[i]["age"] += delta
		if impacts[i]["age"] > IMPACT_TIME:
			impacts.remove_at(i)
	for i in range(_shots.size() - 1, -1, -1):
		var shot: Dictionary = _shots[i]
		shot["age"] += delta
		var t: float = clampf(shot["age"] / shot["life"], 0.0, 1.0)
		var node: Node3D = shot["node"]
		if units.has(shot["target"]):
			shot["to"] = _visual_pos(shot["target"]) + Vector3.UP * 1.1 # folgt dem Ziel
		node.global_position = (shot["from"] as Vector3).lerp(shot["to"], t)
		node.rotation += Vector3(9.0, 4.0, 0.0) * delta
		if t >= 1.0:
			impacts.append({ "pos": shot["to"], "age": 0.0, "color": (shot["color"] as Color).lightened(0.5), "size": 0.8 })
			fx.star(shot["to"], 0.7, shot["color"], 0.18)
			if shot["loud"]:
				Sfx.play_at("laser_treffer", shot["to"], -14.0, 30.0, 0.1)
			node.queue_free()
			_shots.remove_at(i)


# --- Bahn: Vasallen, Heilpakete, Stufen ------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_minions(entries: Array) -> void:
	for entry: Array in entries:
		if units.has(entry[0]):
			continue
		var unit: MobaUnit = MobaUnit.make_minion(entry[0], entry[1], Vector3(entry[2], 0.0, entry[3]), entry[4])
		unit.yaw = PI * 0.5 if entry[1] == 0 else -PI * 0.5
		units[unit.id] = unit
		if lane_view:
			lane_view.add_minion(unit)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_minion_states(stamp: float, states: Dictionary) -> void:
	if lane_view:
		lane_view.push_states(stamp, states)
	else:
		# Ohne Bild (dedizierter Server, Bots ohne Fenster): nur die Orte nachführen
		for id: int in states:
			var unit: MobaUnit = units.get(id)
			if unit and not NetworkManager.is_server():
				unit.pos = Vector3(states[id][0], 0.0, states[id][1])
				unit.yaw = states[id][2]


@rpc("authority", "call_remote", "reliable")
func _rpc_pack(index: int, active: bool, taker_id: int) -> void:
	if lane:
		lane.packs[index]["active"] = active
	if lane_view:
		lane_view.set_pack(index, active)
	if not active and not NetworkManager.is_dedicated_server() and units.has(taker_id):
		var at := _visual_pos(taker_id)
		if fx:
			fx.heal(at, true)
		Sfx.play_at("item", at, -6.0, 30.0)
		floaters.append({ "text": tr("Heilung"), "pos": at + Vector3(0.0, 3.0, 0.0), "age": 0.0, "color": Color(0.4, 1.0, 0.55) })


@rpc("authority", "call_remote", "reliable")
func _rpc_level(id: int, level: int, max_hp: float, hp: float) -> void:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return
	unit.level = level
	unit.damage_scale = MobaLevels.damage_scale(level)
	unit.max_hp = max_hp
	unit.hp = hp
	if NetworkManager.is_dedicated_server():
		return
	var at := _visual_pos(id)
	if fx:
		fx.level_up(at)
	if id == NetworkManager.local_id() and hud:
		floaters.append({ "text": Loc.t("Stufe %d", "Champion") % level, "pos": at + Vector3(0.0, 3.2, 0.0), "age": 0.0, "color": Color(1.0, 0.9, 0.3), "size": 24 })
		Sfx.play("gong", -14.0)


## Server korrigiert eine unmögliche Bewegung: die Figur zurück an die letzte gute Stelle.
@rpc("authority", "call_remote", "reliable")
func _rpc_correct(pos: Vector3) -> void:
	var avatar := avatars.local_avatar
	if avatar and avatar.is_local:
		avatar.teleport(pos, avatar.facing)
		if mover:
			mover.stop()


## Ort, an dem eine Einheit gezeigt wird (Champion: Figur, sonst die geglättete Anzeige).
func _visual_pos(id: int) -> Vector3:
	var unit: MobaUnit = units.get(id)
	if unit == null:
		return Vector3.ZERO
	if unit.kind == MobaUnit.Kind.CHAMPION:
		var avatar := avatars.get_avatar(id)
		return avatar.global_position if avatar else Vector3.ZERO
	if unit.kind == MobaUnit.Kind.MINION and unit.node:
		return unit.node.position
	return unit.pos


func server_correct(peer: int, pos: Vector3) -> void:
	if peer == NetworkManager.local_id():
		_rpc_correct(pos)
	elif NetworkManager.is_peer_connected(peer):
		_rpc_correct.rpc_id(peer, pos)
