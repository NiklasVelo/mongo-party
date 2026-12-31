extends Minigame
## Kaiju-Alarm: Ein Spieler ist ein riesiges Monster und zertrampelt eine Stadt, alle anderen sind
## die Armee: Soldaten zu Fuß, dazu Panzer, Flugzeuge und ein Mecha zum Einsteigen (je einer allein).
## Das Monster gewinnt, wenn genug von der Stadt kaputt ist, die Armee, wenn es fällt. Bei
## Zeitablauf gewinnt, wer näher dran ist. Nur solo (einer gegen alle).
##
## Fahrzeuge: Panzer sind die Panzer-Vorlage (minigames/shared/tank/, docs/panzer.md: Fahren mit
## Schwung, Turm zielt mit der Maus, Lackierungen), Flugzeuge fliegen wie im Minispiel „Flieger“
## (minigames/shared/plane_flight.gd) und zeigen beim Einsteigen das Flugzeug aus der Kosmetik des
## Spielers (Biplane). Freie Fahrzeuge in Reichweite leuchten grün.
##
## Netz: Laufen, Fahren und Fliegen sind client-autoritativ (AvatarSync: Position und Richtung),
## dazu meldet der Fahrer 10-mal je Sekunde Turm und Rohr bzw. Lage des Flugzeugs (_rpc_pose, nur
## Optik). Alles andere entscheidet der Server: Er prüft jeden Schuss und jeden Angriff (Abklingzeit,
## Einheit, Reichweite, Häuser im Weg) mit den zuletzt gemeldeten Positionen, rechnet Schaden an
## Monster, Häusern und Einheiten und schickt Schüsse, Angriffe, Häuser (gebündelt), Einheiten und
## Fahrzeuge an alle. Die Stadt baut jeder Rechner aus der Rundensaat selbst (kaiju_rules.gd).

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Explosion := preload("res://core/explosion.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Finale := preload("res://minigames/shared/finale.gd")
const Melder := preload("res://minigames/kaiju_alarm/kaiju_melder.gd")
const Schluss := preload("res://minigames/kaiju_alarm/kaiju_schluss.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")
const Beam := preload("res://minigames/kaiju_alarm/kaiju_strahl.gd")
const Look := preload("res://minigames/kaiju_alarm/kaiju_look.gd")
const Ruins := preload("res://minigames/kaiju_alarm/kaiju_schaden.gd")
const TankScene := preload("res://minigames/shared/tank/tank_vehicle.tscn")
const TankVehicle := preload("res://minigames/shared/tank/tank_vehicle.gd")
const TankDrive := preload("res://minigames/shared/tank/tank_drive.gd")
const TankSkins := preload("res://minigames/shared/tank/tank_skins.gd")
const PlaneFlight := preload("res://minigames/shared/plane_flight.gd")

const FOOT := Rules.Unit.FOOT
const TANK := Rules.Unit.TANK
const JET := Rules.Unit.JET
const MECHA := Rules.Unit.MECHA
const DOWN := Rules.Unit.DOWN
## So oft gehen geänderte Häuser an alle (s)
const BUILDING_SYNC := 0.1
## Nach dem Einsteigen oder der Rückkehr so lange unverwundbar (die gemeldete Position hinkt nach)
const PROTECT_TIME := 2.0
## Bots der Armee vor dem Strahl: Anteil, der die Ankündigung bemerkt, Reaktionszeit von bis (s), so weit neben der
## Bahn fühlen sie sich noch bedroht und so weit wollen sie zur Seite (m)
const BOT_DODGE_CHANCE := 0.7
const BOT_DODGE_REACTION := Vector2(0.12, 0.5)
const BOT_DODGE_MARGIN := 1.0
const BOT_DODGE_STEP := 9.0
## So lange nach dem Ein- oder Aussteigen geht der nächste Wechsel nicht (sonst wäre man dauernd geschützt)
const SWITCH_LOCK := 1.5
## Kleine Nachsicht bei Abklingzeiten (Paketlaufzeit schwankt)
const COOLDOWN_SLACK := 0.12
## Wo die Figur im Mecha sitzt (vor der Drehung); im Panzer sitzt sie in der Luke (TankVehicle),
## im Flugzeug sitzt Biplane.character
const MECHA_SEAT := Vector3(0, 7.2, -0.9)
## So oft meldet der Fahrer Turm/Rohr bzw. die Lage des Flugzeugs (s)
const POSE_SYNC := 0.1
## Farbe der geparkten Fahrzeuge, ihrer Schilder (grün: hier einsteigen)
const PARKED_COLOR := Color(0.85, 0.8, 0.2)
const LABEL_COLOR := Color(1, 0.95, 0.6)
const LABEL_BOARD := Color(0.45, 1.0, 0.5)
## Lebensbalken des Monsters: Farbe und Lage (oben in der Mitte)
const HP_COLOR := Color(0.85, 0.15, 0.12)
const HP_BAR_Y := 10.0
## Ein geparktes Flugzeug steht so hoch (Räder am Boden)
const PLANE_GROUND_Y := 1.45
## So lange steht das Schlussbild vor der Ergebnistafel (s). Längste Partie: 200 s bei 12 Spielern, dazu dies:
## bleibt unter max_duration (240 s) in info.tres.
const FINALE_TIME := 4.0

## Nur zum Testen: dieser Spieler wird Monster (sonst entscheidet die Rundensaat)
var forced_monster := -1
## Nur zum Testen: diese Saat für die Stadt (sonst die Rundensaat)
var forced_seed := -1
## Nur für den Netztest: wie oft jedes Ereignis auf diesem Rechner angekommen ist
var event_counts := { "schuss": 0, "treffer": 0, "ladung": 0, "angriff": 0, "haus": 0, "einheit": 0 }

# Alle Rechner: Stadt, Rollen, Einheiten, Fahrzeuge
var _city: Array[Dictionary] = []
var _hp: Array[float] = []
var _monster := -1
var _army: Array[int] = []
var _monster_hp := 0.0
var _monster_max := 0.0
var _unit := {} # Spieler-ID -> Rules.Unit
var _unit_hp := {}
var _damage := {} # Spieler-ID -> Schaden am Monster
var _tanks: Array[Dictionary] = [] # { pos, yaw, driver, ready, hp (nur Server, solange keiner drin sitzt) }
var _jets: Array[Dictionary] = [] # { spot, driver, ready }
var _tank_skin := {} # Spieler-ID -> Lackierung (tank_skins.gd), sonst TankSkins.default_for
var _pose := {} # Spieler-ID -> Vector2: Panzer (Turm relativ, Rohr), Flugzeug (Nase, Rollen)
var _mecha := { "driver": -1, "ready": true }
var _running := false
var _game_over := false
var _monster_won := false
var _elapsed := 0.0
var _time_left := 0.0
var _time_before := 0.0 # Restzeit im vorigen Bild (für das Ticken)
var _time_total := 0.0

# Nur Server
var _srv_hp: Array[float] = []
var _dirty := {}
var _sync_timer := 0.0
var _next_fire := {} # Spieler-ID -> _elapsed
var _next_attack := [0.0, 0.0, 0.0]
var _ready_msec := {} # dasselbe nach der Wanduhr (ms), Schlüssel: Spieler-ID (Schuss) oder "attack0" ... (Angriff)
var _frame_msec := 0 # Wanduhr (ms) beim vorigen _process: Was jetzt ankommt, kann seitdem gewartet haben
var _beam_cooldown := 0.0 # steht mit der Besetzung beim Start fest (überall gleich)
var _beam_shot := {} # Strahl, der gerade lädt: { at (_elapsed), pos, yaw, pitch }, leer = keiner
var _respawn_at := {}
var _protect_until := {}
var _switch_ready := {} # Spieler-ID -> _elapsed, ab wann er wieder ein- oder aussteigen darf
var _switch_msec := {} # dasselbe nach der Wanduhr (ms)
var _fuel := {}
var _vehicle_wait := {} # "tank0", "jet1", "mecha" -> _elapsed, ab wann wieder bereit

# Alle Rechner: Anzeige
var _world: Node3D
var _fx: Node3D
var _building_nodes: Array[Node3D] = []
var _tank_nodes: Array[Node3D] = []
var _jet_nodes: Array[Node3D] = []
var _mecha_node: Node3D
var _parked_labels := {} # "tank0", "jet1", "mecha" -> Label3D
var _board_key := "" # Fahrzeug, in das man gerade einsteigen könnte (leuchtet)
var _vehicle_nodes := {} # Spieler-ID -> Node3D an der Figur
var _tracers: Array[MeshInstance3D] = []
var _tracer_next := 0
var _beam: MeshInstance3D
var _beam_fx: Beam # Ankündigung: Laterne glüht, Linie, Streifen am Boden
var _ring: MeshInstance3D
var _dust: Array[CPUParticles3D] = []
var _ruins: Node3D # Schadensstufen, Brände und Einstürze (kaiju_schaden.gd), nicht auf dem dedizierten Server
var _dust_next := 0
var _camera: ThirdPersonCamera
var _camera_mode := -2
var _local_cd := [0.0, 0.0, 0.0] # Monster: Hieb, Strahl, Stampfen
var _beam_root := 0.0 # eigenes Monster: so lange steht es beim Laden noch still
var _local_fire_cd := 0.0
var _flight: PlaneFlight # eigenes Flugzeug
var _flight_time := 0.0
var _autopilot := false
var _pose_timer := 0.0
## Zuletzt gewählte Lackierung des eigenen Panzers (bleibt für die nächsten Runden)
static var _my_tank_skin := ""
var _finale: Node # Schlussbild vor der Ergebnistafel (finale.gd), ruft finish()
var _help: CanvasLayer
var _melder: Node # Rückmeldung an den eigenen Spieler (kaiju_melder.gd)
var _clock_widget: HudKit.Clock
var _punch: Dictionary = {} # id -> Restzeit des Faustschlags (nur Bild)
var _center_label: Label
var _perk_label: Label
var _hint_label: Label
var _cross: Label
var _hp_fill: ColorRect
var _hp_trail: ColorRect
var _hp_back: ColorRect
var _hp_label: Label
var _hp_flash := 0.0
var _hp_trail_frac := 1.0
var _hp_offsets := Vector4.ZERO # Ränder des Balkens (links, rechts, oben, unten) ohne Wackeln
var _aim_mark: Control
var _city_fill: ColorRect
var _city_label: Label
var _feed: VBoxContainer
var _message_time := 0.0

# Nur Testbots
var _bot_goal := Vector3.INF
var _bot_think := 0.0
var _bot_fire_wait := 0.0
var _bot_target := -1 # Monster: Haus, auf das es zuläuft
var _bot_target_since := 0.0
var _bot_break_until := 0.0
var _bot_seen := {} # Monster: Spieler-ID -> [_elapsed, Position] beim letzten Blick, für den Vorhalt
var _bot_dodge := {} # Armee: { from, until (_elapsed), goal } beim Ausweichen vor dem Strahl
var _bot_wp := Vector3.ZERO
var _bot_wp_goal := Vector3.INF
var _bot_wp_time := 0.0

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_world = $World
	_fx = Node3D.new()
	add_child(_fx)
	var seed_value := forced_seed if forced_seed >= 0 else GameManager.round_seed
	_city = Rules.build_city(seed_value)
	for b in _city:
		_hp.append(float(b["hp"]))
	_srv_hp = _hp.duplicate()
	var monster_index := absi(seed_value) % p_players.size()
	if p_players.has(forced_monster):
		monster_index = p_players.find(forced_monster)
	_monster = p_players[monster_index]
	for id in p_players:
		if id != _monster:
			_army.append(id)
			_unit[id] = FOOT
			_unit_hp[id] = Rules.UNIT_HP[FOOT]
			_damage[id] = 0.0
	_monster_max = Rules.monster_hp(_army.size())
	_monster_hp = _monster_max
	_beam_cooldown = Rules.beam_cooldown(_army.size())
	_time_total = Rules.time_limit(p_players.size())
	_time_left = _time_total
	for i in Rules.tank_count(_army.size()):
		_tanks.append({ "pos": Rules.TANK_SPOTS[i], "yaw": 0.0, "driver": -1, "ready": true,
				"hp": Rules.UNIT_HP[TANK] })
	for spot in Rules.JET_SPOTS:
		_jets.append({ "spot": spot, "driver": -1, "ready": true })
	_build_world()
	var positions := Rules.spawn_points(p_players.size(), monster_index)
	var facings: Array[float] = []
	for pos in positions:
		facings.append(0.0 if pos.z > 0.0 else PI) # alle schauen zur Stadt
	_avatars.spawn(p_players, positions, facings)
	var monster := _avatars.get_avatar(_monster)
	if monster:
		monster.character.scale = Vector3.ONE * Rules.MONSTER_SCALE
		monster.jump_factor = 0.0 # die Sprungtaste stampft
		monster.speed_factor = Rules.MONSTER_SPEED
		monster.step_sound = "schritt_dumpf"
		monster.step_volume_db = 6.0
		Look.dress_monster(monster.character, NetworkManager.get_player_color(_monster))
		# Das Namensschild nicht mitwachsen lassen (sonst füllt es das halbe Bild)
		(monster.character.get_node("Model/NameTag") as Node3D).scale = Vector3.ONE / Rules.MONSTER_SCALE
	var own := _avatars.local_avatar
	if own:
		own.collision_mask = 1 if own.player_id == _monster else 1 | Look.HOUSE_LAYER
		if own.bot:
			own.bot_brain = _bot_brain
	_show_vehicles()
	_finale = Finale.make(self)
	# Die Armee gewinnt gemeinsam, das ist kein Gleichstand. Nur in der letzten Runde zählt jeder für sich (_end)
	_finale.group_name = "" if GameManager.is_last_round() else "Die Armee" # loc
	_help = GameHelp.make(self, "kaiju_alarm")
	_help.step_bottom = 168.0 # über den Tasten der Einheit
	PadPlay.make(self)
	var kit: HudKit.Layer = null
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		add_child(_camera)
		_camera.target = own if own else monster
		_camera.yaw = own.facing if own else 0.0
		_update_camera_mode()
		_camera.snap_to_target()
		kit = _build_hud()
	_melder = Melder.make(self, _help, kit)
	_melder.add_steam(monster)


func start() -> void:
	_running = true
	_set_local_controls()
	if _avatars.local_avatar and can_capture_mouse() and not _avatars.local_avatar.bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.play("schiffshupe", -2.0)
	if local_id() == _monster:
		_help.mode_id = "kaiju_alarm_monster" # beide Rollen erklären sich beim ersten Mal je für sich
		_help.intro("Du bist das MONSTER!", tr("Zerstöre %d %% der Stadt") % roundi(Rules.DESTROY_GOAL * 100.0),
				NetworkManager.get_player_color(_monster),
				["{primary}: Hieb, {aim}: Laternenstrahl (lädt kurz), {jump}: Stampfen", "Lauf mitten durch die Häuser, auch das macht sie kaputt", # loc
				"Die Armee schießt auf dich: Fällst du, hat sie gewonnen"])
	elif is_participant():
		var last := GameManager.is_last_round() # dann ist die Wertung anders (_end); wer das Monster ist, steht auch im Verlauf
		_help.intro("Haltet das Monster auf!", tr("Letzte Runde: Siegt ihr, gewinnt der meiste Schaden am Monster") if last \
				else tr("%s greift die Stadt an") % get_player_name(_monster),
				PartyTheme.GOLD if last else NetworkManager.get_player_color(_monster),
				["Folge dem Pfeil: {interact} steigt in Panzer, Flugzeug oder Mecha", "Schießen mit {primary}, Häuser halten Schüsse auf", # loc
				"Roter Streifen am Boden? Raus da, gleich trifft der Strahl!"])
	_add_feed(tr("%s ist das Monster!") % get_player_name(_monster))


func record_variant() -> String:
	return lineup()


func on_player_left(id: int) -> void:
	if _game_over: # Schlussbild: die Wertung steht, nur die Figur verschwindet
		rpc_clients(&"_rpc_player_left", id)
		_rpc_player_left(id)
		return
	_free_vehicle_of(id)
	_army.erase(id)
	_avatars.remove(id)
	rpc_clients(&"_rpc_player_left", id)
	_player_left(id)
	if id == _monster:
		_end(false)
	elif _army.is_empty():
		_end(true)


func force_finish() -> void:
	_end(_monster_leads())
	_finale.finish_now() # Zeit ist um: kein Schlussbild mehr, bzw. das laufende beenden


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Hat das Monster bei Zeitablauf mehr von seinem Ziel geschafft als die Armee von ihrem?
func _monster_leads() -> bool:
	var city := Rules.destruction(_city, _srv_hp if is_server() else _hp) / Rules.DESTROY_GOAL
	var army := 1.0 - _monster_hp / maxf(_monster_max, 1.0)
	return city > army


func _process(delta: float) -> void:
	_frame_msec = Time.get_ticks_msec()
	if _running and not _game_over:
		_elapsed += delta
		_time_before = _time_left
		_time_left = maxf(0.0, _time_left - delta)
		_local_fire_cd = maxf(0.0, _local_fire_cd - delta)
		for i in 3:
			_local_cd[i] = maxf(0.0, _local_cd[i] - delta)
		if _beam_root > 0.0:
			_beam_root -= delta
			_set_local_controls()
	_update_local(delta)
	_update_vehicle_looks(delta)
	_update_boarding()
	if _camera and not _game_over:
		if _running:
			_melder.tick(_time_before, _time_left)
		_update_camera()
		_update_hud(delta)


func _physics_process(delta: float) -> void:
	_physics_local(delta)
	if not (is_server() and _running and not _game_over):
		return
	if not _beam_shot.is_empty() and _elapsed >= float(_beam_shot["at"]):
		_fire_beam()
	_tick_trample(delta)
	_tick_units(delta)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = BUILDING_SYNC
		_flush_buildings()
	if Rules.destruction(_city, _srv_hp) >= Rules.DESTROY_GOAL:
		_end(true)
	elif _time_left <= 0.0:
		_end(_monster_leads())


## Server: Ist die Abklingzeit um? Dann beginnt sie neu. next: wann nach _elapsed. Das allein reicht nicht: Hängt der Server,
## verwirft Godot alles über 8 Physikschritte (0,13 s) und _elapsed geht nach, während die Spieler weiterschießen. Deshalb gilt auch
## die Wanduhr. Nach ihr zählt eine Meldung ab dem frühesten Augenblick, zu dem sie eingetroffen sein kann (seit dem vorigen Bild),
## sonst wäre nach einem Hänger die nächste zu früh. Mehr als eine je Abklingzeit kommt auch so nie durch.
func _cooled_down(key: Variant, next: float, cooldown: float) -> bool:
	var now := Time.get_ticks_msec()
	var from := int(_ready_msec.get(key, now)) - int(COOLDOWN_SLACK * 1000.0)
	if _elapsed + COOLDOWN_SLACK < next and now < from:
		return false
	_ready_msec[key] = clampi(from, _frame_msec, now) + int(cooldown * 1000.0)
	return true


# --- Server: Monster -----------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_attack(kind: int, yaw: float, pitch: float) -> void:
	_server_attack(get_sender_id(), kind, yaw, pitch)


func _server_attack(id: int, kind: int, yaw: float, pitch: float) -> void:
	if not is_server() or not _running or _game_over or id != _monster or kind < 0 or kind > 2 \
			or not is_finite(yaw) or not is_finite(pitch):
		return
	if kind == Rules.Attack.BEAM and not _beam_shot.is_empty():
		return # lädt noch: nach einem sehr langen Hänger ist die Abklingzeit eher um als die Ladezeit
	var cooldowns := [Rules.SWIPE_COOLDOWN, _beam_cooldown, Rules.STOMP_COOLDOWN]
	if not _cooled_down("attack%d" % kind, _next_attack[kind], cooldowns[kind]):
		return
	_next_attack[kind] = _elapsed + cooldowns[kind]
	pitch = clampf(pitch, -0.8, 0.7)
	var pos := _avatars.get_raw_position(id)
	match kind:
		Rules.Attack.SWIPE:
			for i in _city.size():
				if _srv_hp[i] > 0.0 and Rules.in_swipe(pos, yaw, Rules.building_near_point(_city[i], pos)):
					_damage_building(i, Rules.SWIPE_BUILDING)
			for victim in _army.duplicate():
				if _unit[victim] != JET and _unit[victim] != DOWN and Rules.in_swipe(pos, yaw, _unit_pos(victim)):
					_hurt_unit(victim, Rules.SWIPE_UNIT)
		Rules.Attack.BEAM: # lädt erst: Stelle und Richtung stehen fest, getroffen wird in _fire_beam
			_beam_shot = { "at": _elapsed + Rules.BEAM_CHARGE, "pos": pos, "yaw": yaw, "pitch": pitch }
			rpc_clients(&"_rpc_beam_charge", pos, yaw, pitch)
			_beam_charge(pos, yaw, pitch)
			return
		Rules.Attack.STOMP:
			for i in _city.size():
				var near := Rules.building_near_point(_city[i], pos)
				if _srv_hp[i] > 0.0 and Vector2(near.x - pos.x, near.z - pos.z).length() <= Rules.STOMP_OUTER:
					_damage_building(i, Rules.STOMP_BUILDING)
			for victim in _army.duplicate():
				var u: int = _unit[victim]
				var at := _unit_pos(victim)
				var dist := Vector2(at.x - pos.x, at.z - pos.z).length()
				if u == FOOT and dist <= Rules.STOMP_INNER or (u == TANK or u == MECHA) and dist <= Rules.STOMP_OUTER:
					_hurt_unit(victim, Rules.STOMP_UNIT)
	rpc_clients(&"_rpc_attack_fx", kind, pos, yaw, pitch)
	_attack_fx(kind, pos, yaw, pitch)


## Ladezeit um: Jetzt trifft der Strahl, wer noch in der angekündigten Bahn ist.
func _fire_beam() -> void:
	var shot := _beam_shot
	_beam_shot = {}
	var ends := _beam_ends(shot["pos"], shot["yaw"], shot["pitch"])
	for i in _city.size():
		if _srv_hp[i] > 0.0 and Rules.building_box(_city[i], 1.0).intersects_segment(ends[0], ends[1]) != null:
			_damage_building(i, Rules.BEAM_BUILDING)
	for victim in _army.duplicate():
		if Rules.beam_hits(_unit[victim], _unit_pos(victim), ends[0], ends[1]):
			_hurt_unit(victim, Rules.BEAM_UNIT)
	rpc_clients(&"_rpc_attack_fx", Rules.Attack.BEAM, shot["pos"], shot["yaw"], shot["pitch"])
	_attack_fx(Rules.Attack.BEAM, shot["pos"], shot["yaw"], shot["pitch"])


## Anfang und Ende des Laternenstrahls (endet am Boden).
func _beam_ends(pos: Vector3, yaw: float, pitch: float) -> Array[Vector3]:
	var from := pos + Vector3(0, Rules.MONSTER_HEAD, 0)
	var dir := Rules.aim_dir(yaw, pitch)
	var length := Rules.BEAM_RANGE
	if dir.y < -0.01:
		length = minf(length, from.y / -dir.y)
	return [from, from + dir * length]


## Durch Häuser laufen: Was das Monster berührt, bröckelt.
func _tick_trample(delta: float) -> void:
	var pos := _avatars.get_raw_position(_monster)
	if _avatars.get_avatar(_monster) == null:
		return
	for i in _city.size():
		if _srv_hp[i] > 0.0 and Rules.building_box(_city[i], Rules.TRAMPLE_REACH).has_point(Vector3(pos.x, 1.0, pos.z)):
			_damage_building(i, Rules.TRAMPLE_DPS * delta)


func _damage_building(index: int, amount: float) -> void:
	_srv_hp[index] = maxf(0.0, _srv_hp[index] - amount)
	_dirty[index] = true


## Geänderte Häuser an alle (ganze Lebenspunkte, 0 = eingestürzt) und selbst übernehmen.
func _flush_buildings() -> void:
	if _dirty.is_empty():
		return
	var data := PackedInt32Array()
	for index: int in _dirty:
		data.append(index)
		data.append(ceili(_srv_hp[index]))
	_dirty.clear()
	rpc_clients(&"_rpc_buildings", data)
	_apply_buildings(data)


# --- Server: Armee ---------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(yaw: float, pitch: float) -> void:
	_server_fire(get_sender_id(), yaw, pitch)


func _server_fire(id: int, yaw: float, pitch: float) -> void:
	if not is_server() or not _running or _game_over or not _army.has(id) or not is_finite(yaw) or not is_finite(pitch):
		return
	var u: int = _unit[id]
	if u == DOWN or not _cooled_down(id, _next_fire.get(id, 0.0), Rules.UNIT_COOLDOWN[u]):
		return
	_next_fire[id] = _elapsed + Rules.UNIT_COOLDOWN[u]
	var target := _avatars.get_raw_position(_monster)
	var from := _unit_pos(id) + Vector3(0, _muzzle_height(u), 0)
	var reach: float = Rules.UNIT_RANGE[u]
	var hit := false
	var to := Vector3.ZERO
	var chest := target + Vector3(0, Rules.MONSTER_HEIGHT * 0.5, 0)
	if u == MECHA:
		hit = Vector2(target.x - from.x, target.z - from.z).length() <= reach
		to = chest if hit else from + Rules.aim_dir(yaw, 0.0) * reach
	else:
		var dir := Rules.aim_dir(yaw, pitch)
		if u == JET:
			var to_monster := (chest - from).normalized()
			if Rules.aim_dir(yaw, 0.0).dot(Vector3(to_monster.x, 0, to_monster.z).normalized()) >= Rules.JET_LOCK_COS:
				dir = to_monster # die Rakete sucht sich das Monster
		var t := Rules.ray_monster(from, dir, reach, target)
		to = from + dir * (t if t >= 0.0 else reach)
		if dir.y < -0.01:
			to = from + dir * minf(from.distance_to(to), from.y / -dir.y)
		var wall := Rules.first_block(_city, _srv_hp, from, to)
		if wall >= 0:
			var stop: Variant = Rules.building_box(_city[wall]).intersects_segment(from, to)
			to = stop if stop != null else to
		else:
			hit = t >= 0.0
	var new_hp := maxf(0.0, _monster_hp - Rules.UNIT_DAMAGE[u]) if hit else _monster_hp
	rpc_clients(&"_rpc_shot", id, u, from, to, hit, new_hp)
	_shot(id, u, from, to, hit, new_hp)
	if _monster_hp <= 0.0:
		_end(false)


func _muzzle_height(u: int) -> float:
	match u:
		TANK: return 2.0
		JET: return 1.0
		MECHA: return 8.0
	return Rules.EYE_Y


## Position einer Einheit, wie der Server sie zuletzt gehört hat.
func _unit_pos(id: int) -> Vector3:
	return _avatars.get_raw_position(id)


## Schaden an einer Einheit der Armee; Fußsoldaten und Jets fallen sofort.
func _hurt_unit(id: int, amount: float) -> void:
	if float(_protect_until.get(id, 0.0)) > _elapsed:
		return
	var u: int = _unit[id]
	var hp: float = _unit_hp[id] - amount
	if u == FOOT or u == JET or hp <= 0.0:
		_free_vehicle_of(id, true)
		_respawn_at[id] = _elapsed + Rules.RESPAWN_TIME
		_set_unit_all(id, DOWN, 0.0, false, Vector3.ZERO)
	else:
		_set_unit_all(id, u, hp, false, Vector3.ZERO)


## Server: Einheit setzen und an alle schicken. teleport: der Spieler springt nach pos.
func _set_unit_all(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	if teleport:
		_protect_until[id] = _elapsed + PROTECT_TIME
		_avatars._latest[id] = [pos, 0.0, "idle", 0.0] # bis der Spieler die neue Stelle meldet
	rpc_clients(&"_rpc_unit", id, u, hp, teleport, pos)
	_set_unit(id, u, hp, teleport, pos)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_interact() -> void:
	_server_interact(get_sender_id())


## Einsteigen (Panzer, Flugzeug, Mecha; jeweils allein) oder aussteigen.
func _server_interact(id: int) -> void:
	if not is_server() or not _running or _game_over or not _army.has(id):
		return
	# Hängt der Server, geht _elapsed nach (siehe _cooled_down), dann gilt die Wanduhr. Anders als dort ohne Nachsicht: Sie zählt
	# erst ab dem Wechsel selbst, so ist die Sperre ohne Hänger nie kürzer als vorgesehen.
	if _elapsed < float(_switch_ready.get(id, 0.0)) and Time.get_ticks_msec() < int(_switch_msec.get(id, 0)):
		return
	var pos := _unit_pos(id)
	var before: int = _unit[id]
	match before:
		FOOT:
			var key := _boardable_near(pos)
			if key == "mecha":
				_mecha["driver"] = id
				_send_vehicles()
				_set_unit_all(id, MECHA, Rules.UNIT_HP[MECHA], true, Rules.MECHA_PAD)
			elif key.begins_with("tank"):
				var tank: Dictionary = _tanks[int(key.substr(4))]
				tank["driver"] = id
				_send_vehicles()
				_set_unit_all(id, TANK, tank["hp"], true, tank["pos"])
			elif key.begins_with("jet"):
				var jet: Dictionary = _jets[int(key.substr(3))]
				jet["driver"] = id
				_fuel[id] = Rules.JET_FUEL
				_send_vehicles()
				_set_unit_all(id, JET, Rules.UNIT_HP[JET], true, jet["spot"])
		TANK:
			for tank: Dictionary in _tanks:
				if tank["driver"] == id:
					tank["driver"] = -1
					tank["hp"] = _unit_hp[id] # der Schaden bleibt am Panzer
					tank["pos"] = Vector3(pos.x, 0, pos.z)
					tank["yaw"] = _avatars.get_avatar(id).facing if _avatars.get_avatar(id) else 0.0
			_send_vehicles()
			# Neben dem Panzer aussteigen, nicht in ihm stehen bleiben
			var avatar := _avatars.get_avatar(id)
			var side := Vector3.RIGHT.rotated(Vector3.UP, avatar.facing if avatar else 0.0) * 2.8
			_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, _free_spot(Vector3(pos.x, 0, pos.z) + side))
		JET:
			_land_jet(id)
		MECHA:
			_mecha["driver"] = -1
			_mecha["ready"] = false
			_vehicle_wait["mecha"] = _elapsed + Rules.MECHA_RETURN
			_send_vehicles()
			_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, _free_spot(Vector3(pos.x, 0, pos.z) + Vector3(0, 0, 3.5)))
	if _unit[id] != before:
		_switch_ready[id] = _elapsed + SWITCH_LOCK
		_switch_msec[id] = Time.get_ticks_msec() + int(SWITCH_LOCK * 1000.0)
		if before != FOOT:
			_protect_until.erase(id) # Schutz nur beim Einsteigen und bei der Rückkehr


## Stelle zum Aussteigen: p selbst oder die nächste Stelle ringsum, die in keinem Haus und auf der
## Karte liegt (der Mecha läuft durch Häuser, ein Panzer steht vielleicht an einer Wand).
func _free_spot(p: Vector3) -> Vector3:
	for ring in 8:
		for k in 12:
			var spot := p + Vector3(cos(TAU * k / 12.0), 0, sin(TAU * k / 12.0)) * (ring * 2.5)
			spot.x = clampf(spot.x, -Rules.WORLD_HALF + 2.0, Rules.WORLD_HALF - 2.0)
			spot.z = clampf(spot.z, -Rules.WORLD_HALF + 2.0, Rules.WORLD_HALF - 2.0)
			if not Rules.inside_building(_city, _srv_hp if is_server() else _hp, spot, 0.8):
				return spot
			if ring == 0:
				break
	return p


## Freies Fahrzeug, in das man an pos einsteigen kann ("tank0", "jet1", "mecha" oder ""), das
## nächste zuerst. Gilt auf dem Server (Einsteigen) und lokal (Leuchten, Hinweis).
func _boardable_near(pos: Vector3) -> String:
	var best := ""
	var best_d := INF
	for i in _tanks.size():
		var tank: Dictionary = _tanks[i]
		var d := _flat_dist(pos, tank["pos"])
		if tank["ready"] and tank["driver"] < 0 and d <= Rules.BOARD_RANGE and d < best_d:
			best = "tank%d" % i
			best_d = d
	for i in _jets.size():
		var jet: Dictionary = _jets[i]
		var d := _flat_dist(pos, jet["spot"])
		if jet["ready"] and jet["driver"] < 0 and d <= Rules.JET_BOARD_RANGE and d < best_d:
			best = "jet%d" % i
			best_d = d
	var d := _flat_dist(pos, Rules.MECHA_PAD)
	if _mecha["ready"] and _mecha["driver"] < 0 and d <= Rules.MECHA_BOARD_RANGE and d < best_d:
		best = "mecha"
	return best


@rpc("any_peer", "call_remote", "reliable")
func _rpc_crash() -> void:
	_server_crash(get_sender_id())


## Der Pilot meldet: Flugzeug ist abgestürzt (Boden, Haus, Monster). Schadet nur ihm selbst.
func _server_crash(id: int) -> void:
	if not is_server() or not _running or _game_over or not _army.has(id) or _unit[id] != JET:
		return
	_protect_until.erase(id)
	_hurt_unit(id, 1000.0)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_pose(a: float, b: float) -> void:
	var id := get_sender_id()
	if not is_server() or not _army.has(id) or not is_finite(a) or not is_finite(b):
		return
	_store_pose(id, a, b)
	for peer in GameManager.get_viewers():
		if peer != id and NetworkManager.is_peer_connected(peer):
			_rpc_pose_of.rpc_id(peer, id, a, b)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_pose_of(id: int, a: float, b: float) -> void:
	if is_finite(a) and is_finite(b):
		_store_pose(id, a, b)


func _store_pose(id: int, a: float, b: float) -> void:
	_pose[id] = Vector2(wrapf(a, -PI, PI), clampf(b, -PI, PI))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_tank_skin(skin: String) -> void:
	_server_tank_skin(get_sender_id(), skin)


## Lackierung des eigenen Panzers wählen (an alle).
func _server_tank_skin(id: int, skin: String) -> void:
	if not is_server() or not _army.has(id) or skin.length() > 16:
		return
	skin = TankSkins.sanitize(skin)
	rpc_clients(&"_rpc_skin", id, skin)
	_apply_skin(id, skin)


@rpc("authority", "call_remote", "reliable")
func _rpc_skin(id: int, skin: String) -> void:
	_apply_skin(id, TankSkins.sanitize(skin))


func _apply_skin(id: int, skin: String) -> void:
	_tank_skin[id] = skin
	var node: Node3D = _vehicle_nodes.get(id)
	if is_instance_valid(node) and node is TankVehicle:
		(node as TankVehicle).set_skin(skin)


func _skin_of(id: int) -> String:
	return _tank_skin.get(id, TankSkins.default_for(id))


## Jet landet wieder auf seinem Platz, der Pilot steigt aus.
func _land_jet(id: int) -> void:
	for i in _jets.size():
		if _jets[i]["driver"] == id:
			_jets[i]["driver"] = -1
			_jets[i]["ready"] = false
			_vehicle_wait["jet%d" % i] = _elapsed + 3.0
			_send_vehicles()
			_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, (_jets[i]["spot"] as Vector3) + Vector3(0, 0, 6))
			return


## Fahrzeug eines Spielers freigeben; destroyed: es ist kaputt und kommt später wieder.
func _free_vehicle_of(id: int, destroyed := false) -> void:
	var changed := false
	for i in _tanks.size():
		if _tanks[i]["driver"] == id:
			_tanks[i]["driver"] = -1
			_tanks[i]["hp"] = _unit_hp[id]
			if destroyed:
				_tanks[i]["hp"] = Rules.UNIT_HP[TANK]
				_tanks[i]["ready"] = false
				_tanks[i]["pos"] = Rules.TANK_SPOTS[i]
				_tanks[i]["yaw"] = 0.0
				_vehicle_wait["tank%d" % i] = _elapsed + Rules.TANK_RESPAWN
			changed = true
	for i in _jets.size():
		if _jets[i]["driver"] == id:
			_jets[i]["driver"] = -1
			_jets[i]["ready"] = false
			_vehicle_wait["jet%d" % i] = _elapsed + (Rules.JET_RESPAWN if destroyed else 3.0)
			changed = true
	if _mecha["driver"] == id:
		_mecha["driver"] = -1
		_mecha["ready"] = false
		_vehicle_wait["mecha"] = _elapsed + Rules.MECHA_RESPAWN
		changed = true
	_fuel.erase(id)
	if changed and is_server():
		_send_vehicles()


## Rückkehr der Erwischten, Treibstoff der Jets, Fahrzeuge wieder bereit.
func _tick_units(delta: float) -> void:
	for id: int in _respawn_at.keys():
		if _elapsed >= float(_respawn_at[id]):
			_respawn_at.erase(id)
			if _army.has(id):
				_set_unit_all(id, FOOT, Rules.UNIT_HP[FOOT], true, Rules.army_spot(_army.find(id)))
	for id: int in _fuel.keys():
		_fuel[id] = float(_fuel[id]) - delta
		if float(_fuel[id]) <= 0.0:
			_land_jet(id)
	var changed := false
	for key: String in _vehicle_wait.keys():
		if _elapsed < float(_vehicle_wait[key]):
			continue
		_vehicle_wait.erase(key)
		if key == "mecha":
			_mecha["ready"] = true
		elif key.begins_with("tank"):
			_tanks[int(key.substr(4))]["ready"] = true
		else:
			_jets[int(key.substr(3))]["ready"] = true
		changed = true
	if changed:
		_send_vehicles()


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _send_vehicles() -> void:
	var state := _vehicle_state()
	rpc_clients(&"_rpc_vehicles", state)
	_apply_vehicles(state)


func _vehicle_state() -> Array:
	var tanks := _tanks.map(func(t: Dictionary) -> Array: return [t["pos"], t["driver"], t["ready"], t["yaw"]])
	var jets := _jets.map(func(j: Dictionary) -> Array: return [j["driver"], j["ready"]])
	return [tanks, jets, [_mecha["driver"], _mecha["ready"]]]


## Ende: Rangliste (Sieger vorn; verliert die Armee, zählt ihr Schaden), Rekord, Anzeige.
## In der letzten Runde zählt der Schaden auch bei einem Sieg der Armee: Sonst teilten sich alle den ersten Platz, und
## niemand könnte noch aufholen.
func _end(monster_won: bool) -> void:
	if _game_over or not is_server():
		return
	_flush_buildings()
	var by_damage := monster_won or GameManager.is_last_round()
	var score := {}
	if by_damage: # wer gegangen ist, wird nicht gewertet und darf auch nicht als Sieger im Schlussbild stehen
		for id in players:
			score[id] = -2.0
	if _monster >= 0:
		score[_monster] = 1000000.0 if monster_won else -1.0
	var best := -1
	for id in _army:
		score[id] = float(_damage.get(id, 0.0)) if by_damage else 1000000.0
		if best < 0 or float(_damage.get(id, 0.0)) > float(_damage.get(best, 0.0)):
			best = id
	if best >= 0 and float(_damage.get(best, 0.0)) > 0.0:
		report_record([best], roundf(float(_damage[best])))
	var destroyed := Rules.destruction(_city, _srv_hp)
	NetworkManager.log_info("Kaiju-Alarm: %s gewinnt (Stadt %.0f %% zerstört, Monster %.0f/%.0f)" % [
			"das Monster" if monster_won else "die Armee", destroyed * 100.0, _monster_hp, _monster_max])
	rpc_clients(&"_rpc_game_over", monster_won)
	_game_over_fx(monster_won)
	var text := Loc.msg("Die Stadt liegt in Trümmern") if destroyed >= Rules.DESTROY_GOAL \
			else Loc.msg("Die Zeit ist um: Das Monster war näher am Ziel")
	if not monster_won:
		text = Loc.msg("Das Monster ist besiegt") if _monster_hp <= 0.0 else Loc.msg("Die Stadt ist gerettet")
		if by_damage and best >= 0:
			text = Loc.msg("%s · meister Schaden: %d", [text, roundi(float(_damage.get(best, 0.0)))])
	elif _army.is_empty():
		text = Loc.msg("Niemand ist mehr da, der es aufhält")
	_finale.play(make_ranking(score), text, FINALE_TIME)


# --- Ereignisse (auf allen Rechnern) -----------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_buildings(data: PackedInt32Array) -> void:
	_apply_buildings(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_beam_charge(pos: Vector3, yaw: float, pitch: float) -> void:
	_beam_charge(pos, yaw, pitch)


@rpc("authority", "call_remote", "reliable")
func _rpc_attack_fx(kind: int, pos: Vector3, yaw: float, pitch: float) -> void:
	_attack_fx(kind, pos, yaw, pitch)


@rpc("authority", "call_remote", "reliable")
func _rpc_shot(id: int, u: int, from: Vector3, to: Vector3, hit: bool, new_hp: float) -> void:
	_shot(id, u, from, to, hit, new_hp)


@rpc("authority", "call_remote", "reliable")
func _rpc_unit(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	_set_unit(id, u, hp, teleport, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_vehicles(state: Array) -> void:
	_apply_vehicles(state)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_army.erase(id)
	_avatars.remove(id)
	_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(monster_won: bool) -> void:
	_game_over_fx(monster_won)


func _player_left(id: int) -> void:
	_vehicle_nodes.erase(id)
	_add_feed(tr("%s ist weg.") % get_player_name(id))


func _apply_buildings(data: PackedInt32Array) -> void:
	for k in range(0, data.size() - 1, 2):
		var index := data[k]
		if index < 0 or index >= _hp.size():
			continue
		var was := _hp[index]
		_hp[index] = float(data[k + 1])
		if was > 0.0 and _hp[index] <= 0.0:
			event_counts["haus"] += 1
			_collapse(index)
		elif _hp[index] < was:
			_shake_building(index)
		if _ruins:
			_ruins.set_hp(index, _hp[index])
	if _ruins:
		_ruins.refresh()


func _shot(id: int, u: int, from: Vector3, to: Vector3, hit: bool, new_hp: float) -> void:
	event_counts["schuss"] += 1
	if hit:
		event_counts["treffer"] += 1
		_damage[id] = float(_damage.get(id, 0.0)) + _monster_hp - new_hp
		_hp_flash = 1.0
	_monster_hp = new_hp
	if NetworkManager.is_dedicated_server():
		return
	_melder.shot(id, u, from, hit, new_hp)
	var vehicle: Node3D = _vehicle_nodes.get(id)
	if u == TANK and is_instance_valid(vehicle) and vehicle is TankVehicle:
		(vehicle as TankVehicle).fire_fx()
		from = (vehicle as TankVehicle).muzzle_position()
	var colors := { FOOT: Color(3.0, 2.6, 1.2), TANK: Color(3.0, 1.6, 0.4), JET: Color(3.0, 1.2, 0.5), MECHA: Color(1.5, 2.2, 3.0) }
	if u != MECHA:
		_tracer(from, to, colors.get(u, Color.WHITE), 0.35 if u == FOOT else 0.7)
	match u:
		FOOT: Sfx.play_at("gewehr", from, -10.0, 30.0)
		TANK: Sfx.play_at("revolver", from, 0.0, 60.0)
		JET: Sfx.play_at("boost", from, -2.0, 60.0)
		MECHA: Sfx.play_at("tung_schlag", to, 4.0, 80.0)
	if hit and u != FOOT:
		Explosion.spawn(_fx, to, 1.2 if u == TANK else 0.9, 60.0)
	elif not hit and u == TANK:
		Explosion.spawn(_fx, to, 0.6, 40.0)
	var avatar := _avatars.get_avatar(id)
	if avatar and u == MECHA:
		avatar.character.strike()
		_punch[id] = 0.45


## Der Strahl lädt: überall dieselbe Ankündigung. Wer in der Bahn steht, wird gewarnt; Bots überlegen, ob sie ausweichen.
func _beam_charge(pos: Vector3, yaw: float, pitch: float) -> void:
	event_counts["ladung"] += 1
	if NetworkManager.is_dedicated_server():
		return
	var ends := _beam_ends(pos, yaw, pitch)
	_beam_fx.charge(pos, ends[0], ends[1], _avatars.get_avatar(_monster))
	var own := _avatars.local_avatar
	if own == null or _game_over:
		return
	if own.player_id == _monster:
		_beam_root = Rules.BEAM_CHARGE # bis der Schuss da ist
		_set_local_controls()
	elif own.bot:
		_bot_notice_beam(own, ends[0], ends[1])
	elif Rules.beam_hits(_unit.get(own.player_id, DOWN), own.global_position, ends[0], ends[1]):
		_show_message("Der Strahl zielt auf dich!\nWeg da!", Rules.BEAM_CHARGE + 0.2)


func _attack_fx(kind: int, pos: Vector3, yaw: float, pitch: float) -> void:
	event_counts["angriff"] += 1
	if NetworkManager.is_dedicated_server():
		return
	var monster := _avatars.get_avatar(_monster)
	match kind:
		Rules.Attack.SWIPE:
			if monster:
				monster.character.strike()
			Sfx.play_at("tung_schlag", pos + Vector3(0, 10, 0), 6.0, 90.0)
		Rules.Attack.BEAM:
			var ends := _beam_ends(pos, yaw, pitch)
			_beam_fx.stop()
			_show_beam(ends[0], ends[1])
			Sfx.play_at("laser", ends[0], 8.0, 120.0)
			Sfx.play_at("explosion", ends[1], 0.0, 60.0)
		Rules.Attack.STOMP:
			_show_ring(pos)
			Sfx.play_at("faellt", pos, 8.0, 120.0)
	if _camera and _camera.target and _camera.target.global_position.distance_to(pos) < 45.0:
		_camera.kick(0.6 if kind == Rules.Attack.STOMP else 0.3, 4.0)


## Einheit wechseln: Fahrzeug an die Figur, Tempo, Kollision, Rückkehr.
func _set_unit(id: int, u: int, hp: float, teleport: bool, pos: Vector3) -> void:
	event_counts["einheit"] += 1
	var old: int = _unit.get(id, FOOT)
	var lost := float(_unit_hp.get(id, 0.0)) - hp
	_unit[id] = u
	_unit_hp[id] = hp
	if id == local_id() and lost > 0.0 and (u == old or u == DOWN):
		_melder.unit_hurt(lost, u == DOWN, old == JET and _flight_time < 0.0)
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	if u != old:
		if u == DOWN and old == FOOT:
			DeathAnimation.play_avatar(avatar, true) # Wiedereinstieg in der Basis
		_attach_vehicle(id, avatar, u)
		if u == DOWN:
			_add_feed(tr("%s wurde erwischt!") % get_player_name(id) if old == FOOT else
					tr("%s: %s zerstört!") % [get_player_name(id), tr(Rules.UNIT_NAMES[old])])
			if not NetworkManager.is_dedicated_server():
				Explosion.spawn(_fx, avatar.global_position + Vector3(0, 1, 0), 0.5 if old == FOOT else 1.4, 50.0)
			if id == local_id():
				_show_message(tr("Erwischt! Zurück in die Basis in %d s.") % roundi(Rules.RESPAWN_TIME), 3.0)
		elif u == MECHA:
			_add_feed(tr("Der Mecha ist gestartet! Pilot: %s") % get_player_name(id))
			Sfx.play("verwandeln", -2.0)
			if id == local_id():
				_show_message("Du steuerst den Mecha!\nHau das Monster!", 3.0)
		elif u == JET and id == local_id():
			_show_message(Keybinds.fill(tr("Abheben! {look} zeigt, wohin du fliegst.")), 2.5)
		elif u == TANK and id == local_id():
			_show_message(Keybinds.fill(tr("Panzer! {move} fahren, {look} dreht den Turm")), 2.5)
	var facing := avatar.facing
	if u == TANK:
		for tank: Dictionary in _tanks:
			if tank["driver"] == id:
				facing = float(tank["yaw"])
	elif u == JET:
		facing = -PI / 2.0 # das Flugfeld liegt im Westen: Start nach Osten
	if avatar.is_local:
		if teleport:
			avatar.teleport(pos, facing)
		avatar.set_physics_process(u != JET and u != TANK)
		avatar.collision_mask = 1 if u == MECHA else 1 | Look.HOUSE_LAYER
		avatar.speed_factor = float(Rules.UNIT_SPEED.get(u, 1.0))
		avatar.face_camera = u == FOOT and not avatar.bot
		var hull := avatar.get_node_or_null(^"TankHull")
		if hull and u != TANK:
			avatar.remove_child(hull)
			hull.queue_free()
		elif hull == null and u == TANK:
			avatar.add_child(TankVehicle.make_collision_shape())
		if u == TANK:
			var tank := _vehicle_nodes.get(id) as TankVehicle
			if tank:
				tank.drive.hull_yaw = facing
				tank.drive.speed = 0.0
				tank.drive.turret_yaw = 0.0
			if _my_tank_skin != "" and _my_tank_skin != _skin_of(id):
				rpc_server(&"_rpc_tank_skin", _my_tank_skin)
		elif u == JET:
			_start_flight(avatar)
		if u != JET:
			avatar.character.rotation = Vector3(0, avatar.facing, 0)
		_set_local_controls()
	elif teleport and is_server():
		avatar.apply_remote(pos, facing, "idle")


func _apply_vehicles(state: Array) -> void:
	var tanks: Array = state[0]
	for i in mini(tanks.size(), _tanks.size()):
		_tanks[i]["pos"] = tanks[i][0]
		_tanks[i]["driver"] = tanks[i][1]
		_tanks[i]["ready"] = tanks[i][2]
		_tanks[i]["yaw"] = float(tanks[i][3]) if tanks[i].size() > 3 else 0.0
	var jets: Array = state[1]
	for i in mini(jets.size(), _jets.size()):
		_jets[i]["driver"] = jets[i][0]
		_jets[i]["ready"] = jets[i][1]
	_mecha["driver"] = state[2][0]
	_mecha["ready"] = state[2][1]
	_show_vehicles()


func _game_over_fx(monster_won: bool) -> void:
	_running = false
	_game_over = true
	_monster_won = monster_won
	_beam_shot = {} # ein ladender Strahl verpufft
	if _beam_fx:
		_beam_fx.stop()
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	var winners: Array[int] = []
	if monster_won:
		winners.append(_monster)
	else:
		winners.assign(_army)
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar and _unit.get(id, FOOT) != DOWN:
			avatar.forced_anim = "cheer"
	_melder.stop()
	var monster := _avatars.get_avatar(_monster)
	_finale.move_camera = monster == null # nur wenn das Monster weg ist, zeigt der Baustein die Soldaten
	_finale.figure_of = func(id: int) -> Node3D:
		var avatar := _avatars.get_avatar(id)
		return avatar.character if monster == null and avatar and _unit.get(id, DOWN) == FOOT else null
	Sfx.play("gong", -4.0)
	if _camera == null:
		return
	for layer: CanvasLayer in find_children("*", "CanvasLayer", true, false):
		layer.hide()
	if monster:
		Schluss.play(self, monster, not monster_won, _city, _hp, _puff_dust)


# --- Optik --------------------------------------------------------------------------------

func _build_world() -> void:
	Look.build_ground(_world, _city)
	for b in _city:
		var node := Look.make_building(b)
		_world.add_child(node)
		_building_nodes.append(node)
	for i in _tanks.size():
		var tank: TankVehicle = TankScene.instantiate()
		tank.build(PARKED_COLOR, "standard") # noloc
		_world.add_child(tank)
		_tank_nodes.append(tank)
		_parked_labels["tank%d" % i] = _vehicle_label("Panzer", tank, 4.2)
	for i in _jets.size():
		# Geparkt der Standard-Doppeldecker; wer einsteigt, fliegt sein eigenes Flugzeug (Kosmetik)
		var jet := Biplane.new()
		_world.add_child(jet)
		jet.build(0, Color(0.85, 0.2, 0.2))
		jet.set_hitboxes(false)
		jet.character.visible = false
		jet.position = (_jets[i]["spot"] as Vector3) + Vector3(0, PLANE_GROUND_Y, 0)
		jet.rotation.y = -PI / 2.0
		_jet_nodes.append(jet)
		_parked_labels["jet%d" % i] = _vehicle_label("Flugzeug", jet, 3.4)
	_mecha_node = Look.make_mecha(PARKED_COLOR)
	_world.add_child(_mecha_node)
	_mecha_node.position = Rules.MECHA_PAD
	_parked_labels["mecha"] = _vehicle_label("Mecha", _mecha_node, 14.0)
	if NetworkManager.is_dedicated_server():
		return
	_ruins = Ruins.make(self, _city, _building_nodes)
	# Effekte einmal beim Laden anlegen (keine neuen Material-Varianten im Spiel)
	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.12, 0.12, 1.0)
	for i in 28:
		var tracer := MeshInstance3D.new()
		tracer.mesh = tracer_mesh
		tracer.material_override = Look.flat(Color(3.0, 2.6, 1.2), true).duplicate()
		tracer.visible = false
		_fx.add_child(tracer)
		_tracers.append(tracer)
	_beam = MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 1.0
	beam_mesh.bottom_radius = 1.0
	beam_mesh.height = 1.0
	beam_mesh.radial_segments = 10
	_beam.mesh = beam_mesh
	_beam.material_override = Look.flat(Color(1.5, 3.2, 2.8), true)
	_beam.visible = false
	var halo := MeshInstance3D.new() # weicher Schein um den Strahl
	halo.mesh = beam_mesh
	halo.scale = Vector3(1.7, 0.995, 1.7)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(0.4, 1.5, 1.4, 0.35)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.add_child(halo)
	_fx.add_child(_beam)
	_beam_fx = Beam.new()
	_fx.add_child(_beam_fx)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.material_override = Look.flat(Color(1.0, 0.9, 0.7), true)
	_ring.visible = false
	_fx.add_child(_ring)
	for i in 6:
		var dust := _make_dust()
		_fx.add_child(dust)
		_dust.append(dust)


## Schild über einem geparkten Fahrzeug (wird grün mit Tastenhinweis, wenn man einsteigen kann).
func _vehicle_label(text: String, parent: Node3D, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.set_meta(&"title", text)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.font_size = 40
	label.outline_size = 10
	label.no_depth_test = true
	label.position = Vector3(0, height, 0)
	label.modulate = LABEL_COLOR
	parent.add_child(label)
	return label


func _make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.8
	p.amount = 40
	p.lifetime = 2.2
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.5, 2.0, 3.5)
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -2.0, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 1.4
	mesh.material = SurfaceMaterial.make(Color(0.7, 0.66, 0.6), SurfaceMaterial.Kind.STONE)
	p.mesh = mesh
	return p


## Haus stürzt ein (Bild und Ton: kaiju_schaden.gd). Kollision sofort weg.
func _collapse(index: int) -> void:
	var node := _building_nodes[index]
	var body := node.get_node_or_null("Body") as StaticBody3D
	if body:
		body.collision_layer = 0
	if NetworkManager.is_dedicated_server():
		node.visible = false
	elif _camera and _camera.target and _camera.target.global_position.distance_to(node.position) < 40.0:
		_camera.kick(0.25)


func _shake_building(index: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var node := _building_nodes[index]
	var damage := 1.0 - _hp[index] / float(_city[index]["hp"])
	node.rotation.z = (0.05 if index % 2 == 0 else -0.05) * damage
	node.rotation.x = (0.04 if index % 3 == 0 else -0.04) * damage


func _tracer(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	if _tracers.is_empty() or from.distance_to(to) < 0.5:
		return
	var tracer := _tracers[_tracer_next % _tracers.size()]
	_tracer_next += 1
	(tracer.material_override as StandardMaterial3D).albedo_color = color
	tracer.visible = true
	tracer.global_position = (from + to) / 2.0
	tracer.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	tracer.scale = Vector3(width / 0.12, width / 0.12, from.distance_to(to))
	var tween := tracer.create_tween()
	tween.tween_property(tracer, "scale:x", 0.01, 0.15)
	tween.parallel().tween_property(tracer, "scale:y", 0.01, 0.15)
	tween.tween_callback(tracer.hide)


func _show_beam(from: Vector3, to: Vector3) -> void:
	if _beam == null:
		return
	_beam.visible = true
	_beam.global_position = (from + to) / 2.0
	_beam.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	_beam.rotate_object_local(Vector3.RIGHT, PI / 2.0) # Zylinder liegt längs -Z
	var length := from.distance_to(to)
	_beam.scale = Vector3(Rules.BEAM_RADIUS * 0.6, length, Rules.BEAM_RADIUS * 0.6)
	var tween := _beam.create_tween()
	tween.tween_interval(0.4)
	tween.tween_property(_beam, "scale:x", 0.01, 0.35)
	tween.parallel().tween_property(_beam, "scale:z", 0.01, 0.35)
	tween.tween_callback(_beam.hide)


## Staubwolke aus dem Vorrat.
func _puff_dust(pos: Vector3) -> void:
	var dust := _dust[_dust_next % _dust.size()]
	_dust_next += 1
	dust.global_position = pos + Vector3(0, 0.5, 0)
	dust.restart()


func _show_ring(pos: Vector3) -> void:
	if _ring == null:
		return
	_ring.visible = true
	_ring.global_position = pos + Vector3(0, 0.4, 0)
	_ring.scale = Vector3.ONE
	var tween := _ring.create_tween()
	tween.tween_property(_ring, "scale", Vector3(Rules.STOMP_OUTER, 2.0, Rules.STOMP_OUTER), 0.45).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_ring.hide)
	_puff_dust(pos)


## Fahrzeug (oder nichts) an die Figur hängen; Figur sitzt dann darin. Panzer: Panzer-Vorlage in der
## Lackierung des Spielers; Flugzeug: Biplane mit der Flugzeug-Kosmetik des Spielers (sein Skin), der
## Pilot darin ist dann die Figur (die eigentliche wird versteckt).
func _attach_vehicle(id: int, avatar: PlayerAvatar, u: int) -> void:
	var old: Node3D = _vehicle_nodes.get(id)
	if old and is_instance_valid(old):
		old.queue_free()
	_vehicle_nodes.erase(id)
	_pose.erase(id)
	avatar.hide_model = u == DOWN or u == JET
	avatar.character.visible = not avatar.hide_model
	avatar.forced_anim = "sit" if u == TANK or u == JET or u == MECHA else ""
	avatar.character.position = Vector3.ZERO
	avatar.character.rotation = Vector3(0, avatar.facing, 0)
	if u == DOWN or u == FOOT:
		return
	var color := NetworkManager.get_player_color(id)
	var node: Node3D
	match u:
		TANK:
			var tank: TankVehicle = TankScene.instantiate()
			tank.build(color, _skin_of(id))
			tank.drive.max_forward = Rules.TANK_MAX_SPEED
			tank.drive.max_reverse = Rules.TANK_REVERSE_SPEED
			node = tank
		JET:
			var plane := Biplane.new()
			node = plane
		MECHA:
			node = Look.make_mecha(color)
	node.name = Look.NODE_VEHICLE
	avatar.add_child(node)
	if node is Biplane:
		var plane := node as Biplane
		plane.build(id, color)
		plane.set_hitboxes(false) # dieselbe Ebene wie die Häuser
		if not NetworkManager.is_dedicated_server():
			plane.add_engine_sound()
			Sfx.play_at("verwandeln", avatar.global_position, -4.0, 40.0)
	elif node is TankVehicle:
		(node as TankVehicle).add_engine_sound()
	_vehicle_nodes[id] = node


## Fahrzeuge drehen sich mit der Figur, die Figur sitzt darin, das Monster wedelt mit dem Schwanz. Panzer: Turm und Rohr (eigener aus dem
## Fahrmodell, fremde aus _pose), Ketten aus der Bewegung. Flugzeuge: Lage (eigenes aus dem
## Flugmodell, fremde aus _pose), Propeller.
func _update_vehicle_looks(delta: float) -> void:
	var beast := _avatars.get_avatar(_monster)
	var tail := beast.character.get_node_or_null("Model/%s/Tail" % Look.NODE_MONSTER) as Node3D if beast else null
	if tail:
		tail.rotation = Vector3(sin(_elapsed * 1.3) * 0.1, sin(_elapsed * 1.9) * 0.45, 0)
	for id: int in _vehicle_nodes:
		var node: Node3D = _vehicle_nodes[id]
		var avatar := _avatars.get_avatar(id)
		if avatar == null or not is_instance_valid(node):
			continue
		var u: int = _unit.get(id, FOOT)
		var pose: Vector2 = _pose.get(id, Vector2.ZERO)
		if u == TANK and node is TankVehicle:
			var tank := node as TankVehicle
			node.rotation.y = avatar.facing
			if not avatar.is_local:
				tank.set_aim(pose.x, pose.y)
			tank.animate(delta)
			avatar.character.position = tank.seat_position().rotated(Vector3.UP, avatar.facing)
			avatar.character.rotation.y = avatar.facing + tank.drive.turret_yaw
		elif u == JET and node is Biplane:
			var plane := node as Biplane
			if avatar.is_local and _flight:
				node.global_basis = _flight.basis
			else:
				node.basis = Basis.from_euler(Vector3(pose.x, avatar.facing, pose.y))
			plane.spin_propeller(delta, _flight.throttle if avatar.is_local and _flight else 0.8)
		elif u == MECHA:
			node.rotation.y = avatar.facing
			avatar.character.position = MECHA_SEAT.rotated(Vector3.UP, avatar.facing)
			var swing := sin(_elapsed * 5.0) * 0.4 if avatar.anim == "run" or avatar.velocity.length() > 0.5 else 0.0
			(node.get_node("LegL") as Node3D).rotation.x = swing
			(node.get_node("LegR") as Node3D).rotation.x = -swing
			(node.get_node("ArmL") as Node3D).rotation.x = -swing * 0.7
			# Faustschlag: kurz ausholen, dann nach vorn
			var hit: float = _punch.get(id, 0.0)
			_punch[id] = maxf(0.0, hit - delta)
			(node.get_node("ArmR") as Node3D).rotation.x = swing * 0.7 + sin((1.0 - hit / 0.45) * PI) * 1.9 * float(hit > 0.0)


## Geparkte Fahrzeuge zeigen, wenn sie frei und bereit sind.
func _show_vehicles() -> void:
	for i in mini(_tank_nodes.size(), _tanks.size()):
		_tank_nodes[i].visible = _tanks[i]["ready"] and _tanks[i]["driver"] < 0
		_tank_nodes[i].position = _tanks[i]["pos"]
		_tank_nodes[i].rotation.y = float(_tanks[i]["yaw"])
	for i in mini(_jet_nodes.size(), _jets.size()):
		_jet_nodes[i].visible = _jets[i]["ready"] and _jets[i]["driver"] < 0
	if _mecha_node:
		_mecha_node.visible = _mecha["ready"] and _mecha["driver"] < 0


## Freies Fahrzeug in Reichweite des eigenen Soldaten leuchtet grün, sein Schild zeigt die Taste.
func _update_boarding() -> void:
	if NetworkManager.is_dedicated_server():
		return
	var own := _avatars.local_avatar
	var key := ""
	if own and _running and not _game_over and own.player_id != _monster and _unit.get(own.player_id, FOOT) == FOOT:
		key = _boardable_near(own.global_position)
	if key != "":
		TankVehicle.pulse_glow(_elapsed)
	if key == _board_key:
		return
	for old_key in [_board_key, key]:
		var node := _parked_node(old_key)
		var lit: bool = old_key == key and key != ""
		if node:
			TankVehicle.highlight(node, lit)
		var label: Label3D = _parked_labels.get(old_key)
		if label:
			label.modulate = LABEL_BOARD if lit else LABEL_COLOR
			label.text = Keybinds.fill(tr("{interact}: einsteigen")) if lit else str(label.get_meta(&"title"))
	_board_key = key
	if key != "":
		Sfx.play("pieps", -12.0)


func _parked_node(key: String) -> Node3D:
	if key == "mecha":
		return _mecha_node
	if key.begins_with("tank") and int(key.substr(4)) < _tank_nodes.size():
		return _tank_nodes[int(key.substr(4))]
	if key.begins_with("jet") and int(key.substr(3)) < _jet_nodes.size():
		return _jet_nodes[int(key.substr(3))]
	return null


# --- Lokal: Eingabe, Figur, Jets, Kamera ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or _game_over or not _running:
		return
	var own := _avatars.local_avatar
	if own == null or own.bot or GameManager.local_menu_open:
		return
	if own.player_id == _monster:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		if event.is_action_pressed(&"primary"):
			_try_attack(Rules.Attack.SWIPE, _camera.yaw, 0.0)
		elif event.is_action_pressed(&"aim"):
			_try_attack(Rules.Attack.BEAM, _camera.yaw, _camera.pitch + 0.25)
		elif event.is_action_pressed(&"jump") and not event.is_echo():
			_try_attack(Rules.Attack.STOMP, _camera.yaw, 0.0)
	elif event.is_action_pressed(&"interact") and not event.is_echo():
		rpc_server(&"_rpc_interact")
	elif event.is_action_pressed(&"reload") and not event.is_echo() and _unit.get(own.player_id, FOOT) == TANK:
		# Panzer umlackieren (die Wahl bleibt für die nächsten Runden)
		_my_tank_skin = TankSkins.next(_skin_of(own.player_id))
		rpc_server(&"_rpc_tank_skin", _my_tank_skin)
		_show_message(tr("Lackierung: %s") % TankSkins.display_name(_my_tank_skin), 1.2)


func _try_attack(kind: int, yaw: float, pitch: float) -> void:
	if _local_cd[kind] > 0.0 or not _running or _game_over:
		return
	var loading := _beam_root > 0.0
	if kind == Rules.Attack.BEAM: # beim Laden läuft das Monster nicht, hauen und stampfen kann es
		_beam_root = Rules.BEAM_CHARGE
		_set_local_controls()
	_local_cd[kind] = [Rules.SWIPE_COOLDOWN, _beam_cooldown, Rules.STOMP_COOLDOWN][kind]
	var own := _avatars.local_avatar
	if own and not loading: # der Blick bleibt in der Richtung des Strahls
		own.facing = yaw
	rpc_server(&"_rpc_attack", kind, yaw, pitch)


func _try_fire(yaw: float, pitch: float) -> void:
	var u: int = _unit.get(local_id(), DOWN)
	if _local_fire_cd > 0.0 or u == DOWN or not _running or _game_over:
		return
	_local_fire_cd = Rules.UNIT_COOLDOWN[u]
	rpc_server(&"_rpc_fire", yaw, pitch)


func _set_local_controls() -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	own.controls_enabled = _running and not _game_over and _unit.get(own.player_id, FOOT) != DOWN and _beam_root <= 0.0


func _update_local(_delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	if _camera:
		own.camera_yaw = _camera.yaw
	if not _running or _game_over:
		return
	var id := own.player_id
	var u: int = _unit.get(id, FOOT)
	if own.bot:
		if id == _monster:
			_bot_monster(own, _delta)
		else:
			_bot_army(own, _delta)
	elif id != _monster and u != DOWN and _camera and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and not GameManager.local_menu_open and Input.is_action_pressed(&"primary"):
		var angles := _aim_angles(own)
		_try_fire(angles.x, angles.y)


## Eigene Fahrzeuge im Physiktakt: Panzer fahren, Flugzeug fliegen, Lage melden.
func _physics_local(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null or not (_running or _game_over):
		return
	var u: int = _unit.get(own.player_id, FOOT)
	if _game_over and u != JET: # im Schlussbild fliegen nur die Flugzeuge weiter
		return
	if u == TANK:
		_drive_tank(own, delta)
	elif u == JET:
		_fly_plane(own, delta)
	else:
		return
	_pose_timer -= delta
	if _pose_timer <= 0.0:
		_pose_timer = POSE_SYNC
		var pose := _local_pose(own, u)
		rpc_server(&"_rpc_pose", pose.x, pose.y)


## Was der Fahrer an Lage meldet: Panzer (Turm relativ, Rohr), Flugzeug (Nase, Rollen).
func _local_pose(own: PlayerAvatar, u: int) -> Vector2:
	if u == TANK:
		var tank := _vehicle_nodes.get(own.player_id) as TankVehicle
		return Vector2(tank.drive.turret_yaw, tank.drive.barrel_pitch) if tank else Vector2.ZERO
	if _flight:
		var euler := _flight.basis.get_euler()
		return Vector2(euler.x, euler.z)
	return Vector2.ZERO


## Eigener Panzer (Panzer-Vorlage): W/S Gas, A/D lenken, der Turm folgt der Maus.
func _drive_tank(own: PlayerAvatar, delta: float) -> void:
	var tank := _vehicle_nodes.get(own.player_id) as TankVehicle
	if tank == null:
		return
	var input := Vector2.ZERO
	var aim := Vector2(tank.drive.turret_world_yaw(), tank.drive.barrel_pitch)
	if own.bot:
		var dir: Vector2 = _bot_brain(own.global_position)
		input = TankDrive.input_towards(tank.drive.hull_yaw, dir)
		var monster := _avatars.get_avatar(_monster)
		if monster:
			aim = Rules.aim_angles(tank.muzzle_position(), monster.global_position + Vector3(0, Rules.MONSTER_HEIGHT * 0.45, 0))
	elif own.controls_enabled and not GameManager.local_menu_open:
		input = Vector2(Input.get_axis(&"move_back", &"move_forward"), Input.get_axis(&"move_left", &"move_right"))
		if _camera:
			aim = Rules.aim_angles(tank.muzzle_position(), _camera_point(250.0))
	elif not own.controls_enabled:
		input = Vector2.ZERO
	tank.drive.hull_yaw = own.facing
	tank.drive_body(own, delta, input.x, input.y, aim.x, aim.y)
	own.facing = tank.drive.hull_yaw
	own.anim = "sit"
	own.character.anim = "sit"


## Punkt, auf den die Kamera zeigt: das Monster, wenn der Blick es trifft, sonst weit weg.
func _camera_point(far: float) -> Vector3:
	var cam := _camera.camera.global_transform
	var dir := -cam.basis.z
	var point := cam.origin + dir * far
	var monster := _avatars.get_avatar(_monster)
	if monster:
		var t := Rules.ray_monster(cam.origin, dir, far, monster.global_position)
		if t >= 0.0:
			point = cam.origin + dir * t
	return point


## Abheben: Flugmodell aus „Flieger“ mit dem Tempo dieser kleinen Karte, Nase leicht hoch.
func _start_flight(own: PlayerAvatar) -> void:
	_flight = PlaneFlight.new()
	_flight.min_speed = Rules.PLANE_MIN_SPEED
	_flight.max_speed = Rules.PLANE_MAX_SPEED
	_flight.climb_drag = 10.0
	_flight.speed = Rules.PLANE_MIN_SPEED + 4.0
	_flight.throttle = 0.75
	_flight.basis = Basis(Vector3.UP, -PI / 2.0) * Basis(Vector3.RIGHT, 0.32)
	_flight_time = 0.0
	_autopilot = false
	own.global_position.y = maxf(own.global_position.y, PLANE_GROUND_Y + 0.6)
	own.velocity = Vector3.ZERO
	if _camera and not own.bot:
		_camera.yaw = -PI / 2.0
		_camera.pitch = 0.05


## Eigenes Flugzeug: Maus zeigt das Ziel (Kamerablick), W/S Gas, A/D rollen. Absturz an Boden,
## Häusern und am Monster meldet der Pilot selbst. Außerhalb der Karte fliegt der Autopilot zurück.
func _fly_plane(own: PlayerAvatar, delta: float) -> void:
	if _flight == null:
		_start_flight(own)
	_flight_time += delta
	var pos := own.global_position
	var aim := -_flight.basis.z
	var throttle_axis := 0.0
	var roll_axis := 0.0
	if _game_over:
		aim = Vector3(aim.x, 0.25, aim.z) # Schlussbild: über die Dächer davon
	elif own.bot:
		aim = _bot_plane_aim(pos)
	elif _camera and own.controls_enabled and not GameManager.local_menu_open:
		aim = _camera_point(220.0) - pos
		throttle_axis = Input.get_axis(&"move_back", &"move_forward")
		roll_axis = Input.get_axis(&"move_left", &"move_right")
	var outside := absf(pos.x) > Rules.WORLD_HALF - 6.0 or absf(pos.z) > Rules.WORLD_HALF - 6.0 \
			or pos.y > Rules.PLANE_CEILING
	if outside:
		_autopilot = true
	elif _autopilot and Vector2(pos.x, pos.z).length() < Rules.WORLD_HALF - 40.0 and pos.y < Rules.PLANE_CEILING - 15.0:
		_autopilot = false
	if _autopilot:
		aim = Vector3(0, Rules.JET_Y, 0) - pos
		roll_axis = 0.0
	if _flight_time < Rules.TAKEOFF_GRACE:
		aim.y = maxf(aim.y, aim.length() * 0.3) # erst einmal steigen
	pos += _flight.step(delta, aim, throttle_axis, roll_axis)
	if _flight_time < Rules.TAKEOFF_GRACE:
		pos.y = maxf(pos.y, PLANE_GROUND_Y + 0.6)
	own.global_position = pos
	own.velocity = Vector3.ZERO
	own.facing = _flight.heading()
	own.anim = "sit"
	own.character.anim = "sit"
	var monster := _avatars.get_avatar(_monster)
	var mpos := monster.global_position if monster else Vector3(0, -1000, 0)
	if not _game_over and _flight_time >= Rules.TAKEOFF_GRACE and Rules.plane_crashes(_city, _hp, pos, mpos):
		_flight_time = -1000.0 # nur einmal melden
		rpc_server(&"_rpc_crash")


## Zielwinkel des eigenen Schusses: Soldat vom Lauf zum Kamerapunkt, Panzer wohin das Rohr zeigt,
## Flugzeug wohin die Nase zeigt, Mecha in Kamerarichtung.
func _aim_angles(own: PlayerAvatar) -> Vector2:
	var u: int = _unit.get(own.player_id, FOOT)
	match u:
		TANK:
			var tank := _vehicle_nodes.get(own.player_id) as TankVehicle
			if tank:
				return Vector2(tank.drive.turret_world_yaw(), tank.drive.barrel_pitch)
		JET:
			if _flight:
				return Vector2(_flight.heading(), _flight.nose_pitch())
			return Vector2(own.facing, 0.0)
		MECHA:
			return Vector2(_camera.yaw, 0.0)
	var from := own.global_position + Vector3(0, _muzzle_height(u), 0)
	return Rules.aim_angles(from, _camera_point(150.0))


func _update_camera_mode() -> void:
	var own := _avatars.local_avatar
	var mode: int = -1 if own == null or own.player_id == _monster else _unit.get(own.player_id, FOOT)
	if mode == _camera_mode:
		return
	_camera_mode = mode
	match mode:
		-1:
			_camera.distance = 46.0
			_camera.height = 21.0
			_camera.pitch_max = 0.5
			_camera.arm_offset = Vector3.ZERO
		FOOT, DOWN:
			_camera.distance = 6.0
			_camera.height = 2.0
			_camera.pitch_max = 0.9
			_camera.arm_offset = Vector3(0.9, 0, 0)
		TANK:
			_camera.distance = 11.0
			_camera.height = 3.6
			_camera.pitch_max = 0.7
			_camera.arm_offset = Vector3.ZERO
		JET:
			# Maus-Zielen: Die Kamera zeigt, wohin das Flugzeug will, auch steil nach oben
			_camera.distance = 15.0
			_camera.height = 2.5
			_camera.pitch_max = 1.2
			_camera.arm_offset = Vector3.ZERO
		MECHA:
			_camera.distance = 22.0
			_camera.height = 11.0
			_camera.pitch_max = 0.6
			_camera.arm_offset = Vector3.ZERO
	if _camera._arm:
		_camera._arm.spring_length = _camera.distance
		# Soldaten: die Kamera rückt auch vor Häusern näher
		_camera._arm.collision_mask = 1 | Look.HOUSE_LAYER if mode == FOOT or mode == DOWN or mode == TANK else 1


func _update_camera() -> void:
	_update_camera_mode()
	var own := _avatars.local_avatar
	if own == null:
		var monster := _avatars.get_avatar(_monster)
		if monster and _camera.target != monster:
			_camera.target = monster
		show_spectating(_monster)


# --- Bots ---------------------------------------------------------------------------------

func _bot_brain(pos: Vector3) -> Vector2:
	if _bot_goal == Vector3.INF:
		return Vector2.ZERO
	var u: int = _unit.get(local_id(), FOOT)
	var next := _bot_goal
	if local_id() != _monster and u != MECHA:
		# Wegpunkt nur ab und zu neu suchen (kostet viele Strahltests)
		_bot_wp_time -= get_physics_process_delta_time()
		if _bot_wp_time <= 0.0 or _bot_wp_goal != _bot_goal or _flat_dist(pos, _bot_wp) < 1.5:
			_bot_wp_time = 0.25
			_bot_wp_goal = _bot_goal
			_bot_wp = Rules.waypoint(_city, _hp, pos, _bot_goal)
		next = _bot_wp
	var flat := Vector2(next.x - pos.x, next.z - pos.z)
	if flat.length() < 1.2:
		return Vector2.ZERO
	return flat.normalized()


## Monster-Bot: läuft zum nächsten großen Haus und haut drauf, stampft, wenn Armee nah ist, und
## brennt mit dem Strahl Häuserreihen oder Fahrzeuge weg.
func _bot_monster(own: PlayerAvatar, delta: float) -> void:
	var pos := own.global_position
	_bot_think -= delta
	if _bot_target < 0 or _hp[_bot_target] <= 0.0 or _elapsed - _bot_target_since > 12.0:
		_bot_target = _bot_pick_building(pos)
		_bot_target_since = _elapsed
	if _bot_target >= 0:
		var near := Rules.building_near_point(_city[_bot_target], pos)
		_bot_goal = pos if _flat_dist(near, pos) < Rules.SWIPE_RANGE - 4.0 else near
	if _bot_think > 0.0:
		return
	_bot_think = BotLevel.reaction(0.25)
	# Armee in der Nähe: stampfen oder hauen
	var foot_near := 0
	var closest := -1
	var closest_d := INF
	for id in _army:
		var u: int = _unit.get(id, FOOT)
		var avatar := _avatars.get_avatar(id)
		if avatar == null or u == DOWN or u == JET:
			continue
		var d := _flat_dist(avatar.global_position, pos)
		if u == FOOT and d < Rules.STOMP_INNER - 1.0 or u != FOOT and d < Rules.STOMP_OUTER - 2.0:
			foot_near += 1
		if d < closest_d:
			closest_d = d
			closest = id
	if foot_near > 0 and _local_cd[Rules.Attack.STOMP] <= 0.0:
		_try_attack(Rules.Attack.STOMP, own.facing, 0.0)
		return
	if closest >= 0 and closest_d < Rules.SWIPE_RANGE - 2.0 and _local_cd[Rules.Attack.SWIPE] <= 0.0:
		var at := _avatars.get_avatar(closest).global_position
		_try_attack(Rules.Attack.SWIPE, atan2(-(at.x - pos.x), -(at.z - pos.z)) + randf_range(-1, 1) * BotLevel.aim_error(0.1), 0.0)
		return
	if _local_cd[Rules.Attack.BEAM] <= 0.0:
		var shot := _bot_beam_aim(pos)
		if shot != Vector2.INF:
			_try_attack(Rules.Attack.BEAM, shot.x + randf_range(-1, 1) * BotLevel.aim_error(0.05), shot.y)
			return
	_bot_look()
	if _bot_target >= 0 and _local_cd[Rules.Attack.SWIPE] <= 0.0:
		var near := Rules.building_near_point(_city[_bot_target], pos)
		if _flat_dist(near, pos) < Rules.SWIPE_RANGE - 1.0:
			var center: Vector3 = _city[_bot_target]["pos"]
			_try_attack(Rules.Attack.SWIPE, atan2(-(center.x - pos.x), -(center.z - pos.z)), 0.0)


## Nächstes Haus mit viel Lebenspunkten (näher ist besser).
func _bot_pick_building(pos: Vector3) -> int:
	var best := -1
	var best_score := INF
	for i in _city.size():
		if _hp[i] <= 0.0:
			continue
		var score := _flat_dist(_city[i]["pos"], pos) - _hp[i] * 0.15
		if score < best_score:
			best_score = score
			best = i
	return best


## Wohin mit dem Strahl? Zuerst Jets und Mecha, sonst eine Richtung mit mindestens drei Häusern.
func _bot_beam_aim(pos: Vector3) -> Vector2:
	var head := pos + Vector3(0, Rules.MONSTER_HEAD, 0)
	for id in _army:
		var u: int = _unit.get(id, FOOT)
		var avatar := _avatars.get_avatar(id)
		if avatar and (u == JET or u == MECHA or u == TANK) and head.distance_to(avatar.global_position) < Rules.BEAM_RANGE - 5.0:
			# Vorhalt: dorthin, wo das Ziel nach der Ladezeit ist
			var speed := Vector3.ZERO
			var seen: Array = _bot_seen.get(id, [])
			if not seen.is_empty() and _elapsed - float(seen[0]) > 0.1 and _elapsed - float(seen[0]) < 1.5:
				speed = ((avatar.global_position - (seen[1] as Vector3)) / (_elapsed - float(seen[0]))).limit_length(
						Rules.PLANE_MAX_SPEED if u == JET else Rules.TANK_MAX_SPEED)
			var at := avatar.global_position + speed * Rules.BEAM_CHARGE
			return Rules.aim_angles(head, at + Vector3(0, 6.0 if u == MECHA else 1.0, 0))
	var best := Vector2.INF
	var best_count := 2
	for k in 12:
		var yaw := TAU * k / 12.0
		var ends := _beam_ends(pos, yaw, -0.26)
		var count := 0
		for i in _city.size():
			if _hp[i] > 0.0 and Rules.building_box(_city[i], 1.0).intersects_segment(ends[0], ends[1]) != null:
				count += 1
		if count > best_count:
			best_count = count
			best = Vector2(yaw, -0.26)
	return best


## Monster-Bot merkt sich, wo die Armee gerade ist (daraus schätzt er beim nächsten Blick ihr Tempo).
func _bot_look() -> void:
	for id in _army:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			_bot_seen[id] = [_elapsed, avatar.global_position]


## Der Strahl lädt: Steht der Bot in der Bahn, bemerkt er es meistens (nicht immer) und läuft nach seiner
## eigenen Reaktionszeit zur Seite, also nie alle zugleich. Der Mecha ist dafür zu träge.
func _bot_notice_beam(own: PlayerAvatar, from: Vector3, to: Vector3) -> void:
	_bot_dodge = {}
	var u: int = _unit.get(own.player_id, FOOT)
	var pos := own.global_position
	if u == MECHA or not Rules.beam_hits(u, pos, from, to, BOT_DODGE_MARGIN) or not BotLevel.hits(BOT_DODGE_CHANCE):
		return
	var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	var side := flat.cross(Vector3.UP)
	if side.dot(pos - from) < 0.0:
		side = -side # auf der Seite hinaus, die näher ist
	for way: Vector3 in [side, -side]:
		var goal := pos + way * BOT_DODGE_STEP
		var free: bool = u == JET or not Rules.inside_building(_city, _hp, pos + way * 4.0, 0.9)
		if free and absf(goal.x) < Rules.WORLD_HALF and absf(goal.z) < Rules.WORLD_HALF:
			_bot_dodge = { "from": _elapsed + BotLevel.reaction(randf_range(BOT_DODGE_REACTION.x, BOT_DODGE_REACTION.y)),
					"until": _elapsed + Rules.BEAM_CHARGE + 0.1, "goal": goal }
			return


## Weicht der Bot gerade aus?
func _bot_dodging() -> bool:
	return not _bot_dodge.is_empty() and _elapsed >= float(_bot_dodge["from"]) and _elapsed < float(_bot_dodge["until"])


## Armee-Bot: Mecha starten, in Panzer oder Jet steigen, sonst mit Abstand und freier Sicht schießen.
func _bot_army(own: PlayerAvatar, delta: float) -> void:
	var id := own.player_id
	var u: int = _unit.get(id, FOOT)
	var monster := _avatars.get_avatar(_monster)
	if u == DOWN or monster == null:
		_bot_goal = Vector3.INF
		return
	var pos := own.global_position
	var mpos := monster.global_position
	_bot_think -= delta
	if _bot_dodging():
		_bot_goal = _bot_dodge["goal"]
		_bot_think = 0.0 # danach gleich neu überlegen
	elif _bot_think <= 0.0:
		_bot_think = 0.4
		_bot_plan(own, u, pos, mpos)

	# Schießen: freie Sicht, in Reichweite, nach kurzer Reaktionszeit
	_bot_fire_wait -= delta
	var chest := mpos + Vector3(0, Rules.MONSTER_HEIGHT * 0.45, 0)
	var from := pos + Vector3(0, _muzzle_height(u), 0)
	var reach: float = Rules.UNIT_RANGE[u]
	if u == MECHA:
		own.facing = atan2(-(mpos.x - pos.x), -(mpos.z - pos.z))
		if _flat_dist(pos, mpos) < reach - 2.0:
			_try_fire(own.facing, 0.0)
		return
	if u == JET:
		var to := (chest - from)
		var heading := _flight.heading() if _flight else own.facing
		if Rules.aim_dir(heading, 0.0).dot(Vector3(to.x, 0, to.z).normalized()) > Rules.JET_LOCK_COS + 0.02 and to.length() < reach:
			_try_fire(heading, 0.0)
		return
	if from.distance_to(chest) > reach - 3.0 or Rules.blocked(_city, _hp, from, chest):
		_bot_fire_wait = BotLevel.reaction(0.3)
		return
	if _bot_fire_wait > 0.0:
		return
	if u == TANK:
		# Erst schießen, wenn der Turm herumgeschwenkt ist
		var tank := _vehicle_nodes.get(id) as TankVehicle
		if tank:
			var want := Rules.aim_angles(tank.muzzle_position(), chest)
			if tank.drive.aimed_at(want.x, want.y, 0.08):
				_try_fire(tank.drive.turret_world_yaw(), tank.drive.barrel_pitch)
		return
	var angles := Rules.aim_angles(from, chest)
	var err := BotLevel.aim_error(0.035)
	_try_fire(angles.x + randf_range(-err, err), angles.y + randf_range(-err, err) * 0.5)
	if u == FOOT:
		own.facing = angles.x


func _bot_plan(own: PlayerAvatar, u: int, pos: Vector3, mpos: Vector3) -> void:
	var dist := _flat_dist(pos, mpos)
	if u == MECHA:
		_bot_goal = mpos
		return
	if u == JET:
		_bot_goal = Vector3.INF
		return
	# Zu nah am Monster: weg da
	if dist < 16.0:
		var away := Vector3(pos.x - mpos.x, 0, pos.z - mpos.z).normalized()
		_bot_goal = pos + away * 20.0
		return
	if u == FOOT:
		# Mecha (allein) entern, wenn er frei ist, nah genug und das Monster nicht daneben steht
		if _mecha["ready"] and _mecha["driver"] < 0 and _flat_dist(mpos, Rules.MECHA_PAD) > 30.0 \
				and _flat_dist(pos, Rules.MECHA_PAD) < 50.0:
			_bot_goal = Rules.MECHA_PAD
			if _flat_dist(pos, Rules.MECHA_PAD) < Rules.MECHA_BOARD_RANGE - 1.0:
				rpc_server(&"_rpc_interact")
			return
		# Freies Fahrzeug in der Nähe: einsteigen
		for tank: Dictionary in _tanks:
			if tank["ready"] and tank["driver"] < 0 and _flat_dist(pos, tank["pos"]) < 40.0:
				_bot_goal = tank["pos"]
				if _flat_dist(pos, tank["pos"]) < Rules.BOARD_RANGE - 1.0:
					rpc_server(&"_rpc_interact")
				return
		for jet: Dictionary in _jets:
			if jet["ready"] and jet["driver"] < 0 and _flat_dist(pos, jet["spot"]) < 90.0 and _flat_dist(mpos, jet["spot"]) > 30.0:
				_bot_goal = jet["spot"]
				if _flat_dist(pos, jet["spot"]) < Rules.JET_BOARD_RANGE - 1.0:
					rpc_server(&"_rpc_interact")
				return
	var radius := 40.0 if u == TANK else 30.0
	var chest := mpos + Vector3(0, Rules.MONSTER_HEIGHT * 0.45, 0)
	# Schon freie Sicht und in Reichweite: stehen bleiben und schießen
	if dist < Rules.UNIT_RANGE[u] - 12.0 and not Rules.blocked(_city, _hp, pos + Vector3(0, Rules.EYE_Y, 0), chest):
		_bot_goal = pos
		return
	# Bisheriger Kampfplatz taugt noch: dabei bleiben (sonst pendelt der Bot)
	if _bot_goal != Vector3.INF and absf(_flat_dist(_bot_goal, mpos) - radius) < 12.0 \
			and not Rules.blocked(_city, _hp, _bot_goal + Vector3(0, Rules.EYE_Y, 0), chest):
		return
	# Neuer Kampfplatz: im Ring um das Monster, mit freier Sicht, nah am Bot, nicht bei den anderen
	var best := Vector3.INF
	var best_d := INF
	for k in 24:
		var angle := TAU * k / 24.0
		var spot := mpos + Vector3(cos(angle), 0, sin(angle)) * (radius + float(own.player_id % 4) * 3.0)
		spot.y = 0.0
		if absf(spot.x) > Rules.WORLD_HALF - 4.0 or absf(spot.z) > Rules.WORLD_HALF - 4.0:
			continue
		if Rules.inside_building(_city, _hp, spot, 1.0) or Rules.blocked(_city, _hp, spot + Vector3(0, Rules.EYE_Y, 0), chest):
			continue
		var d := _flat_dist(spot, pos)
		for id in _army:
			var mate := _avatars.get_avatar(id)
			if id != own.player_id and mate and _flat_dist(mate.global_position, spot) < 8.0:
				d += 25.0
		if d < best_d:
			best_d = d
			best = spot
	_bot_goal = best if best != Vector3.INF else mpos


## Flugzeug-Bot: fliegt in Reisehöhe auf das Monster zu (Raketen suchen es selbst), dreht kurz vor
## ihm ab und setzt zum nächsten Anflug an. Nie tiefer als die Häuser.
func _bot_plane_aim(pos: Vector3) -> Vector3:
	var monster := _avatars.get_avatar(_monster)
	if monster == null:
		return Vector3(0, Rules.JET_Y, 0) - pos
	var mpos := monster.global_position
	var flat := Vector2(mpos.x - pos.x, mpos.z - pos.z)
	if _elapsed >= _bot_break_until and flat.length() < 26.0:
		_bot_break_until = _elapsed + 3.0 # abdrehen
	var goal := Vector3(mpos.x, Rules.JET_Y, mpos.z)
	if _elapsed < _bot_break_until:
		var away := Vector3(-flat.x, 0, -flat.y).normalized()
		goal = Vector3(pos.x, Rules.JET_Y + 6.0, pos.z) + away.rotated(Vector3.UP, 0.6) * 60.0
	if _bot_dodging():
		goal = _bot_dodge["goal"]
	var aim := goal - pos
	if pos.y < Rules.JET_Y - 6.0:
		aim.y = maxf(aim.y, Vector2(aim.x, aim.z).length() * 0.5)
	return aim


# --- Anzeige ---------------------------------------------------------------------------------

func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _fmt_time(seconds: float) -> String:
	var s := ceili(seconds)
	return "%d:%02d" % [int(s / 60.0), s % 60]


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and not _game_over:
		_center_label.text = ""
	var destroyed := Rules.destruction(_city, _hp)
	_clock_widget.set_time(_time_left)
	# Lebensbalken des Monsters: blitzt bei Treffern auf, ein heller Rest zeigt den letzten Schaden
	var frac := clampf(_monster_hp / maxf(_monster_max, 1.0), 0.0, 1.0)
	_hp_trail_frac = frac if _hp_trail_frac < frac else move_toward(_hp_trail_frac, frac, delta * (0.04 if _hp_flash > 0.3 else 0.25))
	_hp_flash = maxf(0.0, _hp_flash - delta * 3.0)
	_hp_fill.size.x = 480.0 * frac
	_hp_trail.size.x = 480.0 * _hp_trail_frac
	_hp_fill.color = HP_COLOR.lerp(Color(1.6, 1.5, 1.3), _hp_flash)
	_hp_back.color = Color(0, 0, 0, 0.55).lerp(Color(1.0, 0.85, 0.3, 0.8), _hp_flash * 0.8)
	var shake := Vector2(sin(_elapsed * 61.0), cos(_elapsed * 47.0)) * _hp_flash * _hp_flash * 4.0
	_hp_back.offset_left = _hp_offsets.x + shake.x
	_hp_back.offset_right = _hp_offsets.y + shake.x
	_hp_back.offset_top = _hp_offsets.z + shake.y
	_hp_back.offset_bottom = _hp_offsets.w + shake.y
	_hp_label.text = tr("Monster: %d / %d") % [ceili(_monster_hp), roundi(_monster_max)]
	_city_fill.size.x = 480.0 * clampf(destroyed / Rules.DESTROY_GOAL, 0.0, 1.0)
	_city_label.text = tr("Stadt zerstört: %d %% von %d %%") % [floori(destroyed * 100.0), roundi(Rules.DESTROY_GOAL * 100.0)]
	var own := _avatars.local_avatar
	_cross.visible = false
	_perk_label.visible = not _game_over and own != null
	if _game_over or own == null:
		_perk_label.text = ""
		_hint_label.text = ""
		return
	var id := own.player_id
	if id == _monster:
		_perk_label.text = Keybinds.fill(tr("{primary}: Prankenhieb %s   ·   {aim}: Laternenstrahl %s   ·   {jump}: Stampfen %s")) % [
				_cd_text(_local_cd[0]), tr("lädt") if _beam_root > 0.0 else _cd_text(_local_cd[1]), _cd_text(_local_cd[2])]
		_hint_label.text = "Lauf durch die Häuser und hau sie um! Die Armee will dich aufhalten." if _elapsed < 12.0 else ""
		return
	var u: int = _unit.get(id, FOOT)
	_cross.visible = u == FOOT or u == TANK or u == JET
	_update_aim_mark(own, u)
	match u:
		DOWN:
			_perk_label.text = "Erwischt – gleich geht es in der Basis weiter"
			_hint_label.text = ""
		FOOT:
			_perk_label.text = Keybinds.fill(tr("{primary}: schießen   ·   {interact}: in Panzer, Flugzeug oder Mecha steigen"))
			_hint_label.text = _foot_hint()
		TANK:
			_perk_label.text = Keybinds.fill(tr("Panzer %d/%d   ·   {move}: fahren   ·   {primary}: Kanone %s   ·   {reload}: Lack (%s)   ·   {interact}: aussteigen")) % [
					ceili(_unit_hp[id]), roundi(Rules.UNIT_HP[TANK]), _cd_text(_local_fire_cd), TankSkins.display_name(_skin_of(id))]
			_hint_label.text = "Der Turm dreht sich zur Bildmitte, der Kreis zeigt, wohin das Rohr gerade zielt." if _elapsed < 25.0 else ""
		JET:
			_perk_label.text = Keybinds.fill(tr("Flugzeug: {look} zeigt den Kurs   ·   {move}: Gas und Rollen   ·   {primary}: Raketen   ·   {interact}: landen"))
			_hint_label.text = tr("Treibstoff: %d s   ·   Raketen finden das Monster, wenn es vor dir ist") % ceili(maxf(0.0, Rules.JET_FUEL - _flight_time)) \
					if _flight_time >= 0.0 else ""
		MECHA:
			_perk_label.text = Keybinds.fill(tr("Mecha %d/%d   ·   {primary}: Faustschlag (aus der Nähe)   ·   {interact}: aussteigen")) % [
					ceili(_unit_hp[id]), roundi(Rules.UNIT_HP[MECHA])]
			_hint_label.text = "Lauf zum Monster und hau zu!"


func _foot_hint() -> String:
	if _board_key != "":
		if _board_key == "mecha":
			return Keybinds.fill(tr("{interact}: in den Mecha einsteigen"))
		return Keybinds.fill(tr("{interact}: in den Panzer einsteigen") if _board_key.begins_with("tank") else tr("{interact}: in das Flugzeug einsteigen"))
	if _elapsed < 15.0 and not _melder.guiding:
		return tr("Panzer stehen in der Basis, Flugzeuge auf dem Flugfeld im Westen, der Mecha auf seiner Plattform. Jeder kann allein einsteigen.")
	return ""


## Zweites Zielzeichen: wohin Rohr (Panzer) bzw. Nase (Flugzeug) gerade wirklich zeigen.
func _update_aim_mark(own: PlayerAvatar, u: int) -> void:
	var dir := Vector3.ZERO
	var from := own.global_position
	if u == TANK:
		var tank := _vehicle_nodes.get(own.player_id) as TankVehicle
		if tank:
			dir = tank.drive.barrel_direction()
			from = tank.muzzle_position()
	elif u == JET and _flight:
		dir = -_flight.basis.z
	var cam := _camera.camera
	var point := from + dir * 60.0
	_aim_mark.visible = dir != Vector3.ZERO and not cam.is_position_behind(point)
	if _aim_mark.visible:
		_aim_mark.position = cam.unproject_position(point) - _aim_mark.size * 0.5


func _cd_text(cd: float) -> String:
	return tr("bereit") if cd <= 0.05 else "%d s" % ceili(cd)


func _build_hud() -> HudKit.Layer:
	var kit := HudKit.make(self)
	_clock_widget = HudKit.Clock.new("Alarm") # loc
	kit.add(_clock_widget, HudKit.TOP, Vector2(-340, 0))
	var board := Panel.new() # Tafel hinter beiden Balken
	board.size = Vector2(512, 78)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_theme_stylebox_override("panel", HudKit.Draw.panel())
	kit.add(board, HudKit.TOP, Vector2(0, -8))
	var bars := [[HP_COLOR, HP_BAR_Y], [Color(0.95, 0.6, 0.15), HP_BAR_Y + 31.0]]
	for k in 2:
		var back := ColorRect.new()
		back.color = Color(0, 0, 0, 0.55)
		back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		back.position = Vector2(-244, bars[k][1])
		back.size = Vector2(488, 26)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.add_child(back)
		if k == 0:
			_hp_back = back
			_hp_offsets = Vector4(back.offset_left, back.offset_right, back.offset_top, back.offset_bottom)
			_hp_trail = ColorRect.new()
			_hp_trail.color = Color(1.0, 0.92, 0.75, 0.85)
			_hp_trail.position = Vector2(4, 4)
			_hp_trail.size = Vector2(480, 18)
			_hp_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
			back.add_child(_hp_trail)
		var fill := ColorRect.new()
		fill.color = bars[k][0]
		fill.position = Vector2(4, 4)
		fill.size = Vector2(480, 18)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(fill)
		var text := _label(17, Color.WHITE)
		text.position = Vector2(0, 1)
		text.size = Vector2(488, 24)
		back.add_child(text)
		if k == 0:
			_hp_fill = fill
			_hp_label = text
		else:
			_city_fill = fill
			_city_label = text
	_center_label = _label(44, Color(1, 0.85, 0.4))
	PartyTheme.make_title(_center_label, 40)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -190)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_perk_label = _label(19, Color(1, 0.95, 0.7))
	_perk_label.add_theme_stylebox_override("normal", PartyTheme.box(Color(PartyTheme.NIGHT, 0.85), PartyTheme.VIOLET, 2, 12, 14.0, 5.0))
	_perk_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_perk_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_perk_label.offset_top = -92.0
	_perk_label.offset_bottom = -54.0
	_hud.add_child(_perk_label)
	_hint_label = _label(18, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-610, -50)
	_hint_label.custom_minimum_size = Vector2(1220, 0)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_hint_label)
	_cross = _label(30, Color(1, 1, 1, 0.85))
	_cross.text = "+"
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cross.position = Vector2(-20, -22)
	_cross.custom_minimum_size = Vector2(40, 0)
	_cross.visible = false
	_hud.add_child(_cross)
	_aim_mark = Control.new()
	_aim_mark.size = Vector2(36, 36)
	_aim_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_mark.visible = false
	_aim_mark.draw.connect(func() -> void:
		_aim_mark.draw_arc(Vector2(18, 18), 14.0, 0.0, TAU, 28, Color(0, 0, 0, 0.6), 5.0, true)
		_aim_mark.draw_arc(Vector2(18, 18), 14.0, 0.0, TAU, 28, Color(0.6, 1.0, 0.65, 0.95), 2.5, true))
	_hud.add_child(_aim_mark)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-430, 130)
	_feed.custom_minimum_size = Vector2(410, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	return kit


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(19, Color(1, 0.85, 0.6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(410, 0)
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).free()
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
